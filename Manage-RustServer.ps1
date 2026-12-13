#Requires -Version 5.1
[CmdletBinding()]
param(
  [Parameter(Mandatory=$true,Position=0)]
  [ValidateSet('start','stop','status','backup','update','logs')]
  [string]$Action,
  [string]$InstallRoot = "$env:ProgramData\WildCatRustServer"
)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$cfgPath = Join-Path $InstallRoot 'server-config.json'
if (-not (Test-Path -LiteralPath $cfgPath)) { throw "No installation found at $InstallRoot" }
$c = Get-Content -LiteralPath $cfgPath -Raw | ConvertFrom-Json
$gameDir=Join-Path $InstallRoot 'game'
$exe=Join-Path $gameDir 'RustDedicated.exe'
$secret=Join-Path $InstallRoot 'rcon-secret.txt'
$pidFile=Join-Path $InstallRoot 'rust-server.pid'
$logFile=Join-Path $InstallRoot 'server.log'
function Get-ServerProcess {
  if (-not (Test-Path -LiteralPath $pidFile)) { return $null }
  $serverPid = 0
  if (-not [int]::TryParse((Get-Content -LiteralPath $pidFile -Raw).Trim(),[ref]$serverPid)) { return $null }
  $p=Get-Process -Id $serverPid -ErrorAction SilentlyContinue
  if ($null -eq $p -or $p.ProcessName -ne 'RustDedicated') { return $null }
  return $p
}
switch ($Action) {
  'status' {
    $p=Get-ServerProcess
    if ($p) { Write-Host "Running PID $($p.Id)" } else { Write-Host 'Not running' }
  }
  'logs' {
    if (Test-Path -LiteralPath $logFile) { Get-Content -LiteralPath $logFile -Tail 100 -Wait } else { Write-Host 'No log file yet.' }
  }
  'start' {
    if (Get-ServerProcess) { throw 'Server already running.' }
    if (-not (Test-Path -LiteralPath $exe)) { throw 'RustDedicated.exe is missing.' }
    if (-not (Test-Path -LiteralPath $secret)) { throw 'RCON credential is missing.' }
    $password=(Get-Content -LiteralPath $secret -Raw).Trim()
    $args=@('-batchmode','-nographics','-logfile', $logFile,
      '+server.port',[string]$c.GamePort,'+server.queryport',[string]$c.QueryPort,
      '+server.level','Procedural Map','+server.seed',[string]$c.Seed,
      '+server.worldsize',[string]$c.WorldSize,'+server.maxplayers',[string]$c.MaxPlayers,
      '+server.hostname',[string]$c.Hostname,'+server.identity',[string]$c.Identity,
      '+rcon.ip','127.0.0.1','+rcon.port',[string]$c.RconPort,
      '+rcon.password',$password,'+rcon.web','1')
    # Note: RCON password is passed in process arguments; do not allow untrusted local users.
    $p=Start-Process -FilePath $exe -WorkingDirectory $gameDir -ArgumentList $args -PassThru
    Set-Content -LiteralPath $pidFile -Value $p.Id -Encoding ASCII
    Start-Sleep -Seconds 5
    if ($p.HasExited) { throw "Server exited early ($($p.ExitCode)); inspect $logFile" }
    Write-Host "Started PID $($p.Id). Startup and world generation can take several minutes."
  }
  'stop' {
    $p=Get-ServerProcess
    if (-not $p) { Write-Host 'Already stopped.'; break }
    Write-Warning 'Graceful RCON save/quit is not yet implemented. Do not use forced stop for a production server.'
    throw 'Safe stop is not yet implemented. Use the server console to save and quit.'
  }
  'backup' {
    if (Get-ServerProcess) { throw 'Stop the server gracefully before backing up.' }
    $source=Join-Path $gameDir 'server'
    if (-not (Test-Path -LiteralPath $source)) { throw 'No server data directory found.' }
    $dest=Join-Path $InstallRoot ('backups\'+(Get-Date -Format 'yyyyMMdd-HHmmss'))
    New-Item -ItemType Directory -Force -Path $dest | Out-Null
    Copy-Item -LiteralPath $source -Destination $dest -Recurse -Force
    Copy-Item -LiteralPath $cfgPath -Destination $dest
    Write-Host "Backup created at $dest. Verify it before relying on it."
  }
  'update' {
    if (Get-ServerProcess) { throw 'Stop the server gracefully before updating.' }
    throw 'Automated update requires verified backup/rollback and is not yet implemented.'
  }
}
