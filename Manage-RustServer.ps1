#Requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory=$true,Position=0)]
    [ValidateSet('start','stop','restart','status','backup','restore','update','rollback','logs')]
    [string]$Action,
    [string]$Snapshot,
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

. "$PSScriptRoot/windows/Lifecycle.ps1"
. "$PSScriptRoot/windows/Update.ps1"

if ($Action -eq 'logs') {
    Assert-Private $logFile
    Get-Content -LiteralPath $logFile -Tail 100 -Wait | ForEach-Object {
        if ($_ -notmatch 'password|[a-f0-9]{64}') { $_ }
    }
    return
}
$lock = [IO.File]::Open((Join-Path $InstallRoot 'manager.lock'),'OpenOrCreate','ReadWrite','None')
try {
    Require ((Get-Content -Raw -LiteralPath $secret) -cmatch '\Arcon\.password "[a-f0-9]{64}"\r?\n\z') 'Check private server.cfg.'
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
        'restore' {
            Require ($null -eq (Get-ServerProcess)) 'Stop the server first.'
            Restore-Snapshot $identityDir (Join-Path $InstallRoot 'backups') $Snapshot $c.Identity
        }
        'update' { Switch-Game $InstallRoot $c 'UPDATE' }
        'rollback' { Switch-Game $InstallRoot $c 'ROLLBACK' }
    }
} finally { $lock.Dispose() }
