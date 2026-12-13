#Requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory=$true,Position=0)]
    [ValidateSet('start','stop','restart','status','backup','update','logs')]
    [string]$Action,
    [string]$InstallRoot = "$env:LOCALAPPDATA\WildCatRustServer"
)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/windows/Common.ps1"
Assert-Root $InstallRoot
Assert-Private $InstallRoot
$cfgPath = Join-Path $InstallRoot 'server-config.json'
Assert-Private $cfgPath
$c = Get-Content -LiteralPath $cfgPath -Raw | ConvertFrom-Json
Assert-Settings $c
Require ($c.InstallRoot -eq $InstallRoot) 'Configuration belongs to another folder.'
$gameDir = Join-Path $InstallRoot 'game'
$exe = Join-Path $gameDir 'RustDedicated.exe'
$server = Join-Path $gameDir 'server'
$identityDir = Join-Path $server $c.Identity
$cfg = Join-Path $identityDir 'cfg'
$secret = Join-Path $cfg 'server.cfg'
$logFile = Join-Path $InstallRoot 'server.log'
foreach ($path in @($gameDir,$exe,$server,$identityDir,$cfg,$secret)) { Assert-Private $path }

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
    return ($tcp.Count -eq 1 -and $c.GamePort -in $udp -and $c.QueryPort -in $udp)
}

function Start-Game {
    Require ($null -eq (Get-ServerProcess)) 'Already running.'
    $line = Get-LaunchLine $c $logFile
    $p = Start-Process -FilePath $exe -WorkingDirectory $gameDir -ArgumentList $line -PassThru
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

function Stop-Game {
    $p = Get-ServerProcess
    if (-not $p) { Write-Host 'Already stopped.'; return }
    Write-Host 'In the Rust server console enter server.save, wait for confirmation, then enter quit.'
    Require ($p.WaitForExit(300000)) 'Still running. No forced shutdown attempted.'
    Require ($p.ExitCode -eq 0) 'Abnormal exit. Check the save before restarting.'
}

if ($Action -eq 'logs') {
    Assert-Private $logFile
    Get-Content -LiteralPath $logFile -Tail 100 -Wait
    return
}
$lock = [IO.File]::Open((Join-Path $InstallRoot 'manager.lock'),'OpenOrCreate','ReadWrite','None')
try {
    Require ((Get-Content -Raw -LiteralPath $secret) -cmatch '\Arcon.password "[a-f0-9]{64}"\r?\n\z') 'Check private server.cfg.'
    switch ($Action) {
        'status' {
            $p = Get-ServerProcess
            if ($p) { Write-Host "Running PID $($p.Id), ports ready = $(Test-Listening $p)" }
            else { Write-Host 'Stopped' }
        }
        'start' { Start-Game }
        'stop' { Stop-Game }
        'restart' { Stop-Game; Start-Game }
        'backup' {
            Require ($null -eq (Get-ServerProcess)) 'Stop the server first.'
            $folder = Join-Path $InstallRoot 'backups'
            if (-not (Test-Path -LiteralPath $folder)) { New-Item -ItemType Directory -Path $folder | Out-Null }
            Assert-Private $folder
            $dest = Join-Path $folder (Get-Date -Format 'yyyyMMdd-HHmmss-fff')
            Save-Snapshot $identityDir $dest
            Write-Host "Verified private identity backup in $dest"
        }
        'update' { throw 'Updates disabled pending verified rollback.' }
    }
} finally { $lock.Dispose() }
