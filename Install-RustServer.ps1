#Requires -Version 5.1
<#
WildCat Studio Rust Dedicated Server - Windows first-run wizard.
Run in PowerShell: powershell -NoProfile -ExecutionPolicy Bypass -File .\Install-RustServer.ps1
This is a development candidate; see draft PR qualification requirements.
#>
[CmdletBinding()]
param([string]$InstallRoot = "$env:ProgramData\WildCatRustServer")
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
function Require([bool]$Condition,[string]$Message) {
  if (-not $Condition) { throw $Message }
}
function ValidPort([string]$Value) {
  $port = 0
  return [int]::TryParse($Value,[ref]$port) -and $port -ge 1024 -and $port -le 65535
}
function Download([string]$Url,[string]$Destination) {
  Write-Host "Downloading $Url"
  Invoke-WebRequest -Uri $Url -OutFile $Destination -UseBasicParsing -MaximumRedirection 5
  Require ((Test-Path -LiteralPath $Destination) -and ((Get-Item -LiteralPath $Destination).Length -gt 1000)) "Download missing or unexpectedly small: $Destination"
}
Write-Host '=== Rust Dedicated Server - Windows first-run wizard ==='
Require ([Environment]::Is64BitOperatingSystem) 'A 64-bit Windows installation is required.'
Require ([Environment]::OSVersion.Platform -eq [PlatformID]::Win32NT) 'Windows is required.'
$mem = (Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory
if ($mem -lt 12GB) { Write-Warning 'Less than 12 GB RAM detected. Large worlds or player counts may be unstable.' }
Require (-not (Test-Path -LiteralPath (Join-Path $InstallRoot 'server-config.json'))) 'An existing installation was detected. This wizard will not overwrite it.'
$identity = Ask 'Server identity (letters, numbers, dash, underscore)' 'rustserver'
Require ($identity -cmatch '^[A-Za-z0-9_-]{1,32}$') 'Invalid server identity.'
$hostname = Ask 'Server name shown to players' 'My Rust Server'
Require ($hostname.Length -le 100 -and $hostname -notmatch '[\x00-\x1f"\\]') 'Invalid server name.'
$seed = Ask 'Map seed (number)' '1337'
Require ($seed -match '^\d{1,10}$') 'Map seed must be numeric.'
$world = Ask 'Map size (1000-6000)' '3500'
Require ($world -match '^\d{4}$' -and [int]$world -ge 1000 -and [int]$world -le 6000) 'Invalid map size.'
$players = Ask 'Maximum players (1-500)' '50'
Require ($players -match '^\d{1,3}$' -and [int]$players -ge 1 -and [int]$players -le 500) 'Invalid player count.'
$gamePort = Ask 'Game UDP port' '28015'
$queryPort = Ask 'Query UDP port' '28017'
$rconPort = Ask 'RCON TCP port (localhost only)' '28016'
foreach ($p in @($gamePort,$queryPort,$rconPort)) { Require (ValidPort $p) "Invalid port: $p" }
Require (@($gamePort,$queryPort,$rconPort | Select-Object -Unique).Count -eq 3) 'Ports must be distinct.'
$branch = Ask 'Branch: stable or staging' 'stable'
Require ($branch -in @('stable','staging')) 'Choose stable or staging.'
$steamDir = Join-Path $InstallRoot 'steamcmd'
$gameDir = Join-Path $InstallRoot 'game'
$steamExe = Join-Path $steamDir 'steamcmd.exe'
$gameExe = Join-Path $gameDir 'RustDedicated.exe'
Write-Host ""
Write-Host "Server: $hostname | Identity: $identity | Branch: $branch"
Write-Host "Install: $InstallRoot | Players: $players | Map: $world / $seed"
Write-Host "UDP ports: $gamePort, $queryPort | Local RCON TCP: $rconPort"
if (-not (AskYes 'Download SteamCMD and Rust Dedicated Server, then configure this server?')) { Write-Host 'Cancelled.'; exit 0 }
New-Item -ItemType Directory -Force -Path $steamDir,$gameDir | Out-Null
$drive = (Get-Item -LiteralPath $InstallRoot).PSDrive
if ($drive -and $drive.Free -lt 15GB) { Write-Warning 'Less than 15 GB available; installation may fail.' }
$archive = Join-Path $steamDir 'steamcmd.zip'
Download 'https://steamcdn-a.akamaihd.net/client/installer/steamcmd.zip' $archive
try {
  Expand-Archive -LiteralPath $archive -DestinationPath $steamDir -Force
} finally { Remove-Item -LiteralPath $archive -Force -ErrorAction SilentlyContinue }
Require (Test-Path -LiteralPath $steamExe) 'SteamCMD extraction did not produce steamcmd.exe.'
$steamArgs = @('+force_install_dir', $gameDir, '+login','anonymous','+app_update','258550')
if ($branch -eq 'staging') { $steamArgs += @('-beta','staging') }
$steamArgs += @('validate','+quit')
Write-Host 'Installing Rust Dedicated Server; this can take considerable time.'
& $steamExe @steamArgs
Require ($LASTEXITCODE -eq 0) "SteamCMD failed with exit code $LASTEXITCODE"
Require (Test-Path -LiteralPath $gameExe) 'RustDedicated.exe missing after SteamCMD completed.'
$bytes = New-Object byte[] 32
$rng = [Security.Cryptography.RandomNumberGenerator]::Create()
try { $rng.GetBytes($bytes) } finally { $rng.Dispose() }
$password = [BitConverter]::ToString($bytes).Replace('-','').ToLowerInvariant()
$config = [ordered]@{
  InstallRoot=$InstallRoot; Identity=$identity; Hostname=$hostname; Seed=[int64]$seed
  WorldSize=[int]$world; MaxPlayers=[int]$players; GamePort=[int]$gamePort
  QueryPort=[int]$queryPort; RconPort=[int]$rconPort; Branch=$branch
}
$configPath = Join-Path $InstallRoot 'server-config.json'
$config | ConvertTo-Json | Set-Content -LiteralPath $configPath -Encoding UTF8
$secretPath = Join-Path $InstallRoot 'rcon-secret.txt'
Set-Content -LiteralPath $secretPath -Value $password -Encoding ASCII
# Restrict credential access to administrators and SYSTEM; account context must be checked before launch.
& icacls.exe $secretPath /inheritance:r /grant:r '*S-1-5-32-544:F' '*S-1-5-18:F' | Out-Null
Require ($LASTEXITCODE -eq 0) 'Could not secure RCON secret; do not start server.'
Write-Host 'Server installed. RCON binds to 127.0.0.1 and is not opened in the firewall.'
if (AskYes 'Open the two UDP game/query ports in Windows Firewall? (requires administrator)') {
  $principal = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
  Require ($principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) 'Run PowerShell as administrator to configure firewall.'
  foreach ($p in @($gamePort,$queryPort)) {
    New-NetFirewallRule -DisplayName "WildCat Rust Server UDP $p" -Direction Inbound -Protocol UDP -LocalPort ([int]$p) -Action Allow -ErrorAction Stop | Out-Null
  }
}
Write-Host 'NEXT: Run Manage-RustServer.ps1 start to launch the server.'
Write-Host 'To manage it later: Manage-RustServer.ps1 status | stop | update | backup'
Write-Host "Configuration: $configPath"
Write-Host 'Router port forwarding and public reachability require separate setup.'
