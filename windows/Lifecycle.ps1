# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2026 WildCat Studio
function Get-ServerProcess {
    $matchesHere = @(Get-CimInstance Win32_Process -Filter "Name='RustDedicated.exe'" | Where-Object {
        Require (-not [string]::IsNullOrEmpty($_.ExecutablePath)) 'Cannot verify a running server. Check Task Manager.'
        $_.ExecutablePath -eq $exe
    })
    Require ($matchesHere.Count -le 1) 'Multiple servers detected in this folder.'
    if ($matchesHere.Count) {
        $process = Get-Process -Id $matchesHere[0].ProcessId
        Require ($process.Path -eq $exe) 'Process changed. Try again.'
        return $process
    }
}

function Test-Listening($Process) {
    $tcp = @(Get-NetTCPConnection -State Listen | Where-Object {
        $_.OwningProcess -eq $Process.Id -and $_.LocalPort -eq $c.RconPort
    })
    foreach ($listener in $tcp) {
        Require ($listener.LocalAddress -eq '127.0.0.1') 'Unexpected RCON address. Shut down at the console.'
    }
    $udp = @(Get-NetUDPEndpoint | Where-Object { $_.OwningProcess -eq $Process.Id } |
        Select-Object -ExpandProperty LocalPort)
    return ($tcp.Count -le 1 -and $c.GamePort -in $udp -and $c.QueryPort -in $udp)
}

function Start-ServerWindow([string]$Line) {
    $shell = (Get-Process -Id $PID).Path
    $env:WILDCAT_LAUNCH_LINE = $Line
    try {
        & $shell -NoProfile -NonInteractive -File (Join-Path $PSScriptRoot 'ServerLaunch.ps1') -Exe $exe -WorkingDirectory $gameDir
        Require ($LASTEXITCODE -eq 0) 'The server could not be started.'
    } finally { $env:WILDCAT_LAUNCH_LINE = $null }
}

function Wait-ServerProcess {
    for ($attempt=0; $attempt -lt 20; $attempt++) {
        $found = Get-ServerProcess
        if ($found) { return $found }
        Start-Sleep -Milliseconds 500
    }
    throw 'Exited during startup. Inspect server.log privately.'
}

# The game overwrites its log at each start, so the last few are kept under a dated name.
function Backup-ServerLog([string]$Path,[int]$Keep = 5) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return }
    Assert-Private $Path
    $folder = Split-Path $Path
    [IO.File]::Copy($Path,(Join-Path $folder ('server-' + (Get-Date -Format 'yyyyMMdd-HHmmss-fff') + '.log')),$false)
    $old = @(Get-ChildItem -LiteralPath $folder -File | Where-Object Name -CMatch '\Aserver-[0-9]{8}-[0-9]{6}-[0-9]{3}\.log\z' |
        Sort-Object Name -Descending | Select-Object -Skip $Keep)
    foreach ($file in $old) { Remove-Item -LiteralPath $file.FullName -Force }
}

function Start-Game {
    Require ($null -eq (Get-ServerProcess)) 'Already running.'
    $marker = Get-SessionMarker $InstallRoot
    $unverified = Test-Path -LiteralPath $marker
    if ($unverified) {
        Write-Warning 'The last run ended without a verified save. Starting loads the last save on disk.'
        Require ((Read-Host "Type START $($c.Identity) to continue") -ceq "START $($c.Identity)") 'Cancelled.'
    }
    if ($c.BackupBeforeStart -eq $true) {
        New-IdentityBackup $InstallRoot $identityDir
        # Get-Member rather than indexing, because settings arrive as an object.
        $keep = if ($c.PSObject.Properties['BackupKeep']) { $c.BackupKeep } else { 0 }
        if ($keep -and -not $unverified) { Remove-OldSnapshots (Join-Path $InstallRoot 'backups') $keep }
    }
    # Keeping old logs is a convenience; it never stops a start.
    try { Backup-ServerLog $logFile } catch { Write-Warning "The previous log was not kept: $($_.Exception.Message)" }
    $line = Get-LaunchLine $c $logFile
    Start-ServerWindow $line
    Set-Content -LiteralPath $marker -Value "$($c.Identity) $([datetime]::UtcNow.ToString('o'))" -Encoding ASCII
    $p = Wait-ServerProcess
    for ($attempt=0; $attempt -lt 180; $attempt++) {
        Start-Sleep -Seconds 5
        Require (-not $p.HasExited) 'Exited during startup. Inspect server.log privately.'
        if (Test-Listening $p) {
            Write-Host "Listening. Try client.connect 127.0.0.1:$($c.GamePort) from Rust on this PC."
            return
        }
    }
    throw 'Startup unconfirmed. Check status and logs. The process may still be running.'
}

function Open-ServerLog {
    Assert-Private $logFile
    return [IO.File]::Open($logFile,'Open','Read','ReadWrite, Delete')
}

# Proof of a save is a new log line and a rewritten world file, both after the stop request.
# Autosaves count, so the exit check also limits how old that save may be.
function Test-SaveEvidence([long]$Offset,[datetime]$Since,[datetime]$ExitedAt=[datetime]::MinValue) {
    $stream = Open-ServerLog
    try {
        Require ($stream.Length -ge $Offset) 'The server log was replaced during shutdown. Save unverified.'
        $null = $stream.Seek($Offset,'Begin')
        $added = [IO.StreamReader]::new($stream).ReadToEnd()
    } finally { $stream.Dispose() }
    if ($added -cnotmatch '(?m)^Saving complete\r?$') { return $false }
    # Custom map saves are named after the map. Each identity folder serves one server.
    $world = if (Get-MapUrl $c) { '\.[0-9]+\.sav\z' }
        else { '^proceduralmap\.' + $c.WorldSize + '\.' + $c.Seed + '\.[0-9]+\.sav\z' }
    $oldest = $Since
    if ($ExitedAt -ne [datetime]::MinValue -and $ExitedAt.AddSeconds(-30) -gt $oldest) { $oldest = $ExitedAt.AddSeconds(-30) }
    return @(Get-ChildItem -LiteralPath $identityDir -File |
        Where-Object { $_.Name -cmatch $world -and $_.LastWriteTimeUtc -ge $oldest }).Count -gt 0
}

function Send-ServerCommand($Process,[ValidateSet('server.save','quit')][string]$Command) {
    $shell = (Get-Process -Id $PID).Path
    & $shell -NoProfile -NonInteractive -File (Join-Path $PSScriptRoot 'ConsoleCommand.ps1') -ProcessId $Process.Id -Command $Command -ExpectedPath $exe
    Require ($LASTEXITCODE -eq 0) "Could not type $Command into the server console. Nothing was forced."
}

function Stop-Game([switch]$UseConsole) {
    $p = Get-ServerProcess
    $marker = Get-SessionMarker $InstallRoot
    if (-not $p) {
        if (Test-Path -LiteralPath $marker) {
            Write-Warning 'The last run ended without a verified save. Check the world, then run confirm.'
        } else { Write-Host 'Already stopped.' }
        return
    }
    # Keeping a handle open is what makes the exit code readable for a process started elsewhere.
    $null = $p.Handle
    Set-Content -LiteralPath $marker -Value "$($c.Identity) stop requested" -Encoding ASCII
    $stream = Open-ServerLog
    try { $offset = $stream.Length } finally { $stream.Dispose() }
    $since = [datetime]::UtcNow
    if ($UseConsole) {
        Send-ServerCommand $p 'server.save'
        $saved = $false
        for ($attempt=0; $attempt -lt 75 -and -not $saved; $attempt++) {
            Start-Sleep -Seconds 2
            Require (-not $p.HasExited) 'The server exited before a save was confirmed.'
            $saved = Test-SaveEvidence $offset $since
        }
        Require $saved 'No new save confirmed. The server is still running. Use its console.'
        Send-ServerCommand $p 'quit'
    } else {
        Write-Host 'In the Rust server window enter server.save, wait for Saving complete, then enter quit within 30 seconds.'
    }
    Require ($p.WaitForExit(300000)) 'Still running. No forced shutdown attempted.'
    # Rust ends quit by killing its own process, which Windows reports as -1. The save check below still applies.
    Require ($p.ExitCode -in @(0,-1)) 'Abnormal exit. Check the save, then run confirm.'
    Require (Test-SaveEvidence $offset $since $p.ExitTime.ToUniversalTime()) 'No world save within 30 seconds of exit. Check the world, then run confirm.'
    Remove-Item -LiteralPath $marker
    Write-Host 'Stopped. A new world save is confirmed on disk.'
}
