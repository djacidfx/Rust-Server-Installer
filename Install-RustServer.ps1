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
. "$PSScriptRoot/windows/Frameworks.ps1"
. "$PSScriptRoot/windows/Prerequisites.ps1"
. "$PSScriptRoot/windows/Update.ps1"
. "$PSScriptRoot/windows/Interface.ps1"
Show-Banner
Write-Host "$Product | $([Environment]::OSVersion.VersionString) | $StudioSite"
Write-Host 'Free software. Allow several GiB for the download and extra space for worlds and backups.'
Require ([Environment]::OSVersion.Platform -eq 'Win32NT' -and [Environment]::Is64BitProcess -and
    $env:PROCESSOR_ARCHITECTURE -eq 'AMD64') 'Use 64-bit PowerShell on Windows x64.'
$manager = Join-Path $PSScriptRoot 'Manage-RustServer.ps1'
Write-Host ' [1] Install a server    [2] Manage a server    [3] Help'
Write-Host ' [4] Exit                [5] Open Administrator Handbook'
$choice = Ask 'Choose a number' '1'
if ($choice -eq '5') { Open-Handbook; return }
if ($choice -eq '4') { return }
if ($choice -eq '3') { Write-Host 'Read windows/README.md. Use a regular PowerShell window and LocalAppData.'; return }
Require ($choice -in @('1','2')) 'Choose an option from 1 to 5.'
if (-not $PSBoundParameters.ContainsKey('InstallRoot')) {
    $folder = Ask 'Folder under your private LocalAppData directory' 'WildCatRustServer'
    Require ($folder -cmatch '\A[\w][\w -]{0,49}\z') 'Enter only a folder name.'
    $InstallRoot = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) $folder
}
Assert-Root $InstallRoot
if ($choice -eq '2' -or (Test-Path -LiteralPath $InstallRoot)) {
    if (Test-Path -LiteralPath (Join-Path $InstallRoot 'server-config.json')) {
        Write-Host 'Opening your existing installation. No files will be replaced.'
        & $manager -InstallRoot $InstallRoot
        return
    }
    throw 'No managed configuration found. Preserve partial files and choose a new folder.'
}
$space = [IO.DriveInfo]::new([IO.Path]::GetPathRoot($InstallRoot)).AvailableFreeSpace
$mem = (Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory
Write-Host "Free disk $([math]::Floor($space/1GB)) GiB. Memory $([math]::Floor($mem/1GB)) GiB."
Require ($space -ge 20GB) 'Free at least 20 GiB.'
if ($mem -lt 12GB) { Write-Warning 'Use a smaller map and fewer players on low memory machines.' }
$base = [Environment]::GetFolderPath('LocalApplicationData')
$installed = @(Get-Installations $base)
if ($installed.Count) { Write-Host 'Servers already on this account:'; Show-Installations $installed }
$free = Get-FreeDefaults $installed
$advanced = AskYes 'Use advanced settings? Press Enter for a local Quick Start'
$identity = $free.Identity
$seed = '1337'
$world = '3500'
$players = '50'
$gamePort = $free.GamePort
$queryPort = $free.QueryPort
$rconPort = $free.RconPort
$branch = 'stable'
$bind = '127.0.0.1'
$hostname = Ask 'Name shown in the game' 'My Rust Server'
$description = Ask 'Short description for players' 'Welcome to our Rust server'
if ($advanced) {
    $identity = Ask 'Save folder name, letters or digits first' $identity
    $seed = Ask 'World seed, a number that determines the terrain' $seed
    $world = Ask 'World size 1000-6000. Larger maps use more memory' $world
    $players = Ask 'Maximum players 1-500' $players
    $gamePort = Ask 'Game UDP port for players' $gamePort
    $queryPort = Ask 'Query UDP port for server listings' $queryPort
    $rconPort = Ask 'Reserved local administration port. RCON disabled' $rconPort
    $branch = Ask 'Build, stable or experimental staging' $branch
    if (AskYes 'Allow network play on all interfaces? Review firewall rules first') { $bind = '0.0.0.0' }
}
foreach ($number in @($seed,$world,$players,$gamePort,$queryPort,$rconPort)) {
    Require ($number -cmatch '\A[1-9][0-9]{0,9}\z') 'Use positive whole numbers without leading zeros.'
}
$config = [ordered]@{
  Bind=$bind; Description=$description; InstallRoot=$InstallRoot; Identity=$identity; Hostname=$hostname; Seed=[int64]$seed
  WorldSize=[int]$world; MaxPlayers=[int]$players; GamePort=[int]$gamePort
  QueryPort=[int]$queryPort; RconPort=[int]$rconPort; Branch=$branch
}
$config.BackupBeforeStart = AskYes 'Verify a local backup before each managed start? Copies accumulate until manually archived.'
Assert-Settings $config
Assert-Isolated $config $installed
$owner = (Read-Host 'Owner Steam64 ID (optional)').Trim()
Require (-not $owner -or (Test-Steam64 $owner)) 'Invalid Steam64 ID.'
if ($owner) { Write-Host "Owner ID $owner. An owner has full control of the server." }
else { Write-Host 'No owner added. You can add one later with admin in server management.' }
Write-Host 'Remote console access (RCON) is not available in this preview.'
Write-Host "Description $description. Game address $bind. Query may listen on all interfaces."
Write-Host "Backup before launch $($config.BackupBeforeStart). Microsoft runtime present $(Test-Runtime)."
Write-Host 'SteamCMD is installed in this folder only. Firewall settings stay unchanged.'
foreach ($endpoint in [Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveUdpListeners()) {
    Require ($endpoint.Port -notin @($config.GamePort,$config.QueryPort)) 'A selected UDP port is busy.'
}
$launch = AskYes 'Start after setup? World generation may take several minutes.'
$steamDir = Join-Path $InstallRoot 'steamcmd'
$gameDir = Join-Path $InstallRoot 'game'
$steamExe = Join-Path $steamDir 'steamcmd.exe'
Write-Host ""
Write-Host "Server: $hostname | Identity: $identity | Branch: $branch"
Write-Host "Install: $InstallRoot | Players: $players | Map: $world / $seed"
Write-Host "Game port: $gamePort (UDP) | Server list port: $queryPort (UDP) | Reserved, not used: $rconPort"
if (-not (AskYes 'Download SteamCMD and Rust Dedicated Server, then configure this server?')) { Write-Host 'Cancelled.'; exit 0 }
Install-Runtime
# Check again and reserve under one lock so two setups cannot take the same ports.
$gate = [Threading.Mutex]::new($false,'Local\WildCatRustSetup')
try {
    Require ($gate.WaitOne(30000)) 'Another setup is busy. Try again.'
    try {
        Assert-Isolated $config @(Get-Installations $base)
        New-PrivateRoot $InstallRoot
        [ordered]@{InstallRoot=$InstallRoot; Identity=$identity; GamePort=$config.GamePort
            QueryPort=$config.QueryPort; RconPort=$config.RconPort} |
            ConvertTo-Json | Set-Content -LiteralPath (Join-Path $InstallRoot 'reservation.json') -Encoding UTF8
    } finally { $gate.ReleaseMutex() }
} finally { $gate.Dispose() }
New-Item -ItemType Directory -Path $steamDir,$gameDir | Out-Null
$archive = Join-Path $steamDir 'steamcmd.zip'
try {
  Invoke-WebRequest -Uri 'https://steamcdn-a.akamaihd.net/client/installer/steamcmd.zip' -OutFile $archive -UseBasicParsing -MaximumRedirection 0 -TimeoutSec 120
  Expand-Steam $archive $steamExe
} finally {
  if (Test-Path -LiteralPath $archive) { Remove-Item -LiteralPath $archive }
}
Show-Quip
Install-Game $InstallRoot $gameDir $config
Require (-not (Test-Path -LiteralPath (Join-Path $gameDir 'server'))) 'Unexpected server data. Preserving files.'
$cfg = Join-Path $gameDir "server\$identity\cfg"
New-Item -ItemType Directory -Path $cfg | Out-Null
Assert-Private $cfg
$secretPath = Join-Path $cfg 'server.cfg'
New-LocalConfig $secretPath
Assert-Private $secretPath
if ($owner) { Add-ServerAdmin $cfg 'ownerid' $owner }
$configPath = Join-Path $InstallRoot 'server-config.json'
$config | ConvertTo-Json | Set-Content -LiteralPath $configPath -Encoding UTF8
& $manager launchers -InstallRoot $InstallRoot
$manager = Join-Path $InstallRoot 'management/Manage-RustServer.ps1'
Write-Host 'Manual start is the default. Sign-in startup does not restart after crashes.'
if (AskYes 'Configure startup when you sign in') { & $manager startup -InstallRoot $InstallRoot }
if (AskYes 'Configure daily 04:00 backups while signed in and server stopped') { & $manager schedule -InstallRoot $InstallRoot }
if (AskYes 'Would you like to configure automatic server wipes?') { & $manager wipes -InstallRoot $InstallRoot }
Show-Screen 'INSTALLATION COMPLETE'
& $manager status -InstallRoot $InstallRoot
Write-Host "Owner added: $([bool]$owner). Backup before launch: $($config.BackupBeforeStart). Check wipes for plan details."
Write-Host "Use StartServer.bat or OpenServerManager.bat in $InstallRoot."
Write-Host "For LAN play check bind settings, game UDP $gamePort and query UDP $queryPort in Windows Firewall."
Write-Host "RCON disabled. On this PC use Rust F1 then client.connect 127.0.0.1:$gamePort"
if ($launch -or (AskYes 'Start now')) { & $manager start -InstallRoot $InstallRoot }
Show-Support $true ([Environment]::UserInteractive -and -not [Console]::IsInputRedirected -and -not [Console]::IsOutputRedirected)
