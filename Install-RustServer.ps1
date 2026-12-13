#Requires -Version 5.1
<#
WildCat Studio Rust Dedicated Server - Windows first-run wizard.
Run in PowerShell: powershell -NoProfile -File .\Install-RustServer.ps1
This is a development candidate; see draft PR qualification requirements.
#>
[CmdletBinding()]
param([string]$InstallRoot = "$env:LOCALAPPDATA\WildCatRustServer")
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
function Ask([string]$Message,[string]$Default) {
  $answer = Read-Host "$Message [$Default]"
  if ([string]::IsNullOrWhiteSpace($answer)) { return $Default }
  return $answer.Trim()
}
function AskYes([string]$Message) {
  return (Read-Host "$Message [y/N]") -match '^(y|yes)$'
}
. "$PSScriptRoot/windows/Common.ps1"
Assert-Root $InstallRoot
Require (-not (Test-Path -LiteralPath $InstallRoot)) 'Preserving existing directory. Use the manager or a new folder.'
Require ([IO.DriveInfo]::new([IO.Path]::GetPathRoot($InstallRoot)).AvailableFreeSpace -ge 20GB) 'Free at least 20 GB.'
Write-Host '=== Rust Dedicated Server - Windows first-run wizard ==='
Require ([Environment]::Is64BitOperatingSystem) 'A 64-bit Windows installation is required.'
$mem = (Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory
if ($mem -lt 12GB) { Write-Warning 'Less than 12 GB RAM detected. Large worlds or player counts may be unstable.' }
$identity = Ask 'Server identity (letters, numbers, dash, underscore)' 'rustserver'
Require ($identity -cmatch '^[A-Za-z0-9_-]{1,32}$') 'Invalid server identity.'
$hostname = Ask 'Server name shown to players' 'My Rust Server'
Require ($hostname.Length -le 100 -and $hostname -notmatch '[\x00-\x1f"\\]') 'Invalid server name.'
$seed = Ask 'Map seed (number)' '1337'
Require ($seed -match '^[1-9][0-9]{0,9}$') 'Map seed must be numeric.'
$world = Ask 'Map size (1000-6000)' '3500'
Require ($world -match '^\d{4}$' -and [int]$world -ge 1000 -and [int]$world -le 6000) 'Invalid map size.'
$players = Ask 'Maximum players (1-500)' '50'
Require ($players -match '^[1-9][0-9]{0,2}$' -and [int]$players -ge 1 -and [int]$players -le 500) 'Invalid player count.'
$gamePort = Ask 'Game UDP port' '28015'
$queryPort = Ask 'Query UDP port' '28017'
$rconPort = Ask 'RCON TCP port (localhost only)' '28016'
foreach ($p in @($gamePort,$queryPort,$rconPort)) { Require (ValidPort $p) "Invalid port: $p" }
Require (@($gamePort,$queryPort,$rconPort | Select-Object -Unique).Count -eq 3) 'Ports must be distinct.'
$branch = Ask 'Branch: stable or staging' 'stable'
Require ($branch -in @('stable','staging')) 'Choose stable or staging.'
$config = [ordered]@{
  InstallRoot=$InstallRoot; Identity=$identity; Hostname=$hostname; Seed=[int64]$seed
  WorldSize=[int]$world; MaxPlayers=[int]$players; GamePort=[int]$gamePort
  QueryPort=[int]$queryPort; RconPort=[int]$rconPort; Branch=$branch
}
Assert-Settings $config
$owner = (Read-Host 'Owner Steam64 ID (optional)').Trim()
Require ($owner -cmatch '\A(7656119[0-9]{10})?\z') 'Invalid Steam64 ID.'
Write-Host "Owner ID: $owner"
$steamDir = Join-Path $InstallRoot 'steamcmd'
$gameDir = Join-Path $InstallRoot 'game'
$steamExe = Join-Path $steamDir 'steamcmd.exe'
$gameExe = Join-Path $gameDir 'RustDedicated.exe'
Write-Host ""
Write-Host "Server: $hostname | Identity: $identity | Branch: $branch"
Write-Host "Install: $InstallRoot | Players: $players | Map: $world / $seed"
Write-Host "UDP ports: $gamePort, $queryPort | Local RCON TCP: $rconPort"
if (-not (AskYes 'Download SteamCMD and Rust Dedicated Server, then configure this server?')) { Write-Host 'Cancelled.'; exit 0 }
New-PrivateRoot $InstallRoot
New-Item -ItemType Directory -Path $steamDir,$gameDir | Out-Null
$archive = Join-Path $steamDir 'steamcmd.zip'
try {
  Invoke-WebRequest -Uri 'https://steamcdn-a.akamaihd.net/client/installer/steamcmd.zip' -OutFile $archive -UseBasicParsing -MaximumRedirection 0 -TimeoutSec 120
  Expand-Steam $archive $steamExe
} finally {
  if (Test-Path -LiteralPath $archive) { Remove-Item -LiteralPath $archive }
}
$steamArgs = @('+force_install_dir', $gameDir, '+login','anonymous','+app_update','258550')
if ($branch -eq 'staging') { $steamArgs += @('-beta','staging') }
$steamArgs += @('validate','+quit')
Write-Host 'Installing Rust Dedicated Server; this can take considerable time.'
$installLog = Join-Path $InstallRoot 'install.log'
Push-Location -LiteralPath $steamDir
try { & $steamExe @steamArgs | Out-File -LiteralPath $installLog } finally { Pop-Location }
Require ($LASTEXITCODE -eq 0) "SteamCMD failed with exit code $LASTEXITCODE"
Require (Test-Path -LiteralPath $gameExe) 'RustDedicated.exe missing after SteamCMD completed.'
Require (Select-String -LiteralPath $installLog -Quiet -Pattern "Success! App '258550' (fully installed|already up to date)") 'Check install.log for Steam errors.'
Assert-Private $gameExe
Require ((Get-Item -LiteralPath $gameExe).Length -gt 0) 'Empty server executable.'
$bytes = New-Object byte[] 32
$rng = [Security.Cryptography.RandomNumberGenerator]::Create()
try { $rng.GetBytes($bytes) } finally { $rng.Dispose() }
$password = [BitConverter]::ToString($bytes).Replace('-','').ToLowerInvariant()
Require (-not (Test-Path -LiteralPath (Join-Path $gameDir 'server'))) 'Unexpected server data. Preserving files.'
$cfg = Join-Path $gameDir "server\$identity\cfg"
New-Item -ItemType Directory -Path $cfg | Out-Null
Assert-Private $cfg
$secretPath = Join-Path $cfg 'server.cfg'
Set-Content -LiteralPath $secretPath -Value ('rcon.password "' + $password + '"') -Encoding ASCII
Assert-Private $secretPath
if ($owner) {
  Set-Content -LiteralPath (Join-Path $cfg 'users.cfg') -Value ('ownerid ' + $owner + ' "" ""') -Encoding ASCII
}
$configPath = Join-Path $InstallRoot 'server-config.json'
$config | ConvertTo-Json | Set-Content -LiteralPath $configPath -Encoding UTF8
Write-Host 'Installed. Start with .\Manage-RustServer.ps1 start in this window.'
Write-Host "For LAN play allow only game UDP $gamePort and query UDP $queryPort in Windows Firewall."
Write-Host 'Keep RCON local. See windows/README.md for verification and troubleshooting.'
