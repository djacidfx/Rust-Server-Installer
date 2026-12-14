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

# Writes the backup, keeps the old log and launches. Returns the running process.
function Start-Launch([bool]$Unverified) {
    if ($c.BackupBeforeStart -eq $true) {
        New-IdentityBackup $InstallRoot $identityDir
        # Get-Member rather than indexing, because settings arrive as an object.
        $keep = if ($c.PSObject.Properties['BackupKeep']) { $c.BackupKeep } else { 0 }
        if ($keep -and -not $Unverified) { Remove-OldSnapshots (Join-Path $InstallRoot 'backups') $keep }
    }
    # Keeping old logs is a convenience; it never stops a start.
    try { Backup-ServerLog $logFile } catch { Write-Warning "The previous log was not kept: $($_.Exception.Message)" }
    $line = Get-LaunchLine $c $logFile
    Start-ServerWindow $line
    Set-Content -LiteralPath (Get-SessionMarker $InstallRoot) -Value "$($c.Identity) $([datetime]::UtcNow.ToString('o'))" -Encoding ASCII
    return (Wait-ServerProcess)
}

function Start-Game {
    Require ($null -eq (Get-ServerProcess)) 'Already running.'
    $marker = Get-SessionMarker $InstallRoot
    $unverified = Test-Path -LiteralPath $marker
    if ($unverified) {
        Write-Warning 'The last run ended without a verified save. Starting loads the last save on disk.'
        Require ((Read-Host "Type START $($c.Identity) to continue") -ceq "START $($c.Identity)") 'Cancelled.'
    }
    Disable-CrashWatch $InstallRoot
    $p = Start-Launch $unverified
    if (Test-CrashRestart $c) {
        try {
            Enable-CrashWatch $InstallRoot
            Start-CrashWatch $InstallRoot
            Write-Host 'Crash restart is on. Its watch runs in a minimized window; closing that window turns it off for this run.'
        } catch {
            Disable-CrashWatch $InstallRoot
            Write-Warning "The server started, but crash restart is not watching it: $($_.Exception.Message)"
        }
    }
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
    # Asked to stop: a pending or later crash restart is cancelled first, even if this stop fails.
    Disable-CrashWatch $InstallRoot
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

# Crash restart is opt-in. A small watch process waits for the server to end and starts it again,
# at most three times in ten minutes. A manager stop, any maintenance, a quit typed in the server
# window, closing that window and signing out all leave the server stopped.
$CrashLimit = 3
$CrashWindowMinutes = 10
$CrashDelays = @(10,30,90)
# 0 and -1: quit (Rust ends itself with -1). Then: window closed, and Windows ending the session.
$DeliberateExitCodes = @(0,-1,-1073741510,1073807364)

function Test-CrashRestart($Config) {
    if ($Config -is [Collections.IDictionary]) { return $Config['CrashRestart'] -eq $true }
    return [bool]($Config.PSObject.Properties['CrashRestart'] -and $Config.CrashRestart -eq $true)
}

# The watch acts only while this file exists and still holds the value it saw.
function Get-ArmedToken([string]$Root) {
    $file = Join-Path $Root 'crash-restart.armed'
    if (-not (Test-Path -LiteralPath $file)) { return '' }
    return "$(Get-Content -LiteralPath $file -Raw -ErrorAction SilentlyContinue)".Trim()
}

function Enable-CrashWatch([string]$Root) {
    $history = Join-Path $Root 'crash-restart.history'
    if (Test-Path -LiteralPath $history) { Remove-Item -LiteralPath $history -Force }
    Set-Content -LiteralPath (Join-Path $Root 'crash-restart.armed') -Value ([guid]::NewGuid().ToString()) -Encoding ASCII
}

function Disable-CrashWatch([string]$Root) {
    $file = Join-Path $Root 'crash-restart.armed'
    if (Test-Path -LiteralPath $file) { Remove-Item -LiteralPath $file -Force }
}

# Cancels any pending restart and waits for the watch to leave, so its folder can be changed.
function Stop-CrashWatch([string]$Root) {
    Disable-CrashWatch $Root
    $path = Join-Path $Root 'watch.lock'
    if (-not (Test-Path -LiteralPath $path)) { return }
    for ($attempt=0; $attempt -lt 30; $attempt++) {
        try { [IO.File]::Open($path,'Open','ReadWrite','None').Dispose(); return }
        catch [IO.IOException] { Start-Sleep -Milliseconds 500 }
    }
    throw 'The crash restart watch is still running. Close its window, then try again.'
}

function Write-CrashLog([string]$Root,[string]$Text) {
    Write-Host $Text
    $file = Join-Path $Root 'crash-restart.log'
    $lines = @()
    if (Test-Path -LiteralPath $file) { $lines = @(Get-Content -LiteralPath $file | Select-Object -Last 199) }
    $lines += (Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + ' ' + $Text
    Set-Content -LiteralPath $file -Value $lines -Encoding UTF8
}

# Restart times inside the window, as UTC ticks.
function Get-RecentRestarts([string]$Root) {
    $file = Join-Path $Root 'crash-restart.history'
    if (-not (Test-Path -LiteralPath $file)) { return }
    $oldest = [datetime]::UtcNow.AddMinutes(-$CrashWindowMinutes).Ticks
    Get-Content -LiteralPath $file | Where-Object { $_ -cmatch '\A[0-9]{1,19}\z' -and [long]$_ -ge $oldest }
}

function Start-CrashWatch([string]$Root) {
    $manager = Join-Path $Root 'management/Manage-RustServer.ps1'
    Require (Test-Path -LiteralPath $manager) 'The management copy is missing. Run launchers.'
    $arguments = '-NoProfile -NonInteractive ' + (Get-PolicyArgument) + '-File "' + $manager + '" watch -InstallRoot "' + $Root + '"'
    # A working folder outside the installation, so the watch never holds it open.
    Start-Process -FilePath (Get-Process -Id $PID).Path -ArgumentList $arguments -WindowStyle Minimized -WorkingDirectory (Split-Path $Root)
}

# One restart attempt under the manager lock. Returns the new process, or nothing.
function Invoke-CrashRestart([string]$Root,[string]$Token) {
    $held = $null
    for ($attempt=0; $attempt -lt 30 -and -not $held; $attempt++) {
        try { $held = [IO.File]::Open((Join-Path $Root 'manager.lock'),'OpenOrCreate','ReadWrite','None') }
        catch [IO.IOException] { Start-Sleep -Seconds 2 }
    }
    if (-not $held) {
        Write-CrashLog $Root 'Not restarted: another management operation is running.'
        Disable-CrashWatch $Root
        return
    }
    try {
        if ((Get-ArmedToken $Root) -cne $Token) { return }
        $running = Get-ServerProcess
        if ($running) { return $running }
        # Read again, because settings may have changed since the watch started.
        $c = Read-ServerConfig (Join-Path $Root 'server-config.json')
        if (-not (Test-CrashRestart $c) -or $c.InstallRoot -ne $Root) { Disable-CrashWatch $Root; return }
        Assert-StartIsolated $c @(Get-Installations (Split-Path $Root))
        $process = Start-Launch $true
        Write-CrashLog $Root 'Server started again. The last save stays unconfirmed until a confirmed stop.'
        return $process
    } catch {
        Write-CrashLog $Root "Restart failed: $($_.Exception.Message)"
    } finally { $held.Dispose() }
}

function Invoke-CrashWatch([string]$Root) {
    $own = $null
    for ($attempt=0; $attempt -lt 20 -and -not $own; $attempt++) {
        try { $own = [IO.File]::Open((Join-Path $Root 'watch.lock'),'OpenOrCreate','ReadWrite','None') }
        catch [IO.IOException] { Start-Sleep -Milliseconds 500 }
    }
    if (-not $own) { return }
    try {
        $process = Get-ServerProcess
        $first = $true
        while ($true) {
            $token = Get-ArmedToken $Root
            if (-not $token) { return }
            if ($process) {
                # Opened now, so the exit code can still be read after the process ends.
                $null = $process.Handle
                while (-not $process.WaitForExit(2000)) { if ((Get-ArmedToken $Root) -cne $token) { break } }
                if ((Get-ArmedToken $Root) -cne $token) { $process = Get-ServerProcess; continue }
                $code = $process.ExitCode
                if ($code -in $DeliberateExitCodes) {
                    Write-CrashLog $Root "The server was closed on purpose or ended normally (code $code). Not restarted."
                    Disable-CrashWatch $Root
                    return
                }
                Write-CrashLog $Root "The server ended unexpectedly (code $code)."
            } elseif ($first) {
                # Without having seen it run there is no telling why it ended.
                Write-CrashLog $Root 'The server was not running when the watch began. Not restarted.'
                Disable-CrashWatch $Root
                return
            }
            $first = $false
            $recent = @(Get-RecentRestarts $Root)
            if ($recent.Count -ge $CrashLimit) {
                Write-CrashLog $Root "Gave up after $CrashLimit restarts in $CrashWindowMinutes minutes. Check server.log, then start by hand."
                Disable-CrashWatch $Root
                return
            }
            $delay = $CrashDelays[$recent.Count]
            Write-CrashLog $Root "Restart $($recent.Count + 1) of $CrashLimit in $delay seconds."
            for ($second=0; $second -lt $delay -and (Get-ArmedToken $Root) -ceq $token; $second++) { Start-Sleep -Seconds 1 }
            if ((Get-ArmedToken $Root) -cne $token) { $process = Get-ServerProcess; continue }
            # Counted before trying, so an attempt that fails in any way still uses up the limit.
            Add-Content -LiteralPath (Join-Path $Root 'crash-restart.history') -Value ([datetime]::UtcNow.Ticks) -Encoding ASCII
            $process = Invoke-CrashRestart $Root $token
        }
    } finally { $own.Dispose() }
}

function Set-CrashRestart($Current,[string]$File,[string]$Root) {
    $on = Test-CrashRestart $Current
    Write-Host "Crash restart is $(if ($on) { 'on' } else { 'off' })."
    Write-Host "If the server ends unexpectedly it is started again, at most $CrashLimit times in $CrashWindowMinutes minutes, waiting longer each time."
    Write-Host 'It never restarts after a manager stop, a quit typed in the server window, closing that window, or during maintenance.'
    Write-Host 'It works only while you stay signed in, and it cannot see a server that freezes without ending.'
    Write-Host 'A restart loads the last save on disk without asking.'
    $log = Join-Path $Root 'crash-restart.log'
    if (Test-Path -LiteralPath $log) { Get-Content -LiteralPath $log -Tail 10 | ForEach-Object { Write-Host "  $_" } }
    $word = if ($on) { 'DISABLE' } else { 'ENABLE' }
    Require ((Read-Host "Type $word $($Current.Identity) to change it") -ceq "$word $($Current.Identity)") 'Cancelled.'
    if (-not $Current.PSObject.Properties['CrashRestart']) { $Current | Add-Member NoteProperty CrashRestart $false }
    $Current.CrashRestart = -not $on
    Write-JsonFile $File $Current
    Disable-CrashWatch $Root
    if (-not $on -and (Get-ServerProcess)) {
        Enable-CrashWatch $Root
        Start-CrashWatch $Root
    }
    Write-Host "Crash restart is now $(if ($on) { 'off' } else { 'on' })."
}
