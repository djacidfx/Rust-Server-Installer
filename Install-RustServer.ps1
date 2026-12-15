#Requires -Version 5.1
# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2023-2026 WildCat Studio
<#
WildCat Studio Rust Dedicated Server - Windows first-run wizard.
Run in PowerShell: powershell -NoProfile -File .\Install-RustServer.ps1
See windows/README.md, and docs/PLATFORMS.md for what has been tested.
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
Write-Host ' [6] Manage a remote server (rented machine, game host, panel or AMP)'
$choice = Ask 'Choose a number' '1'
if ($choice -eq '6') { & (Join-Path $PSScriptRoot 'Remote-RustServer.ps1') menu; return }
if ($choice -eq '5') { Open-Handbook; return }
if ($choice -eq '4') { return }
if ($choice -eq '3') { Write-Host 'Read windows/README.md. Use a regular PowerShell window and LocalAppData.'; return }
Require ($choice -in @('1','2')) 'Choose an option from 1 to 6.'
if (-not $PSBoundParameters.ContainsKey('InstallRoot')) {
    $folder = Ask 'Folder under your private LocalAppData directory' 'WildCatRustServer'
    Require ($folder -cmatch '\A[\w][\w -]{0,49}\z') 'Enter only a folder name.'
    $InstallRoot = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) $folder
}
Assert-Root $InstallRoot
$resume = $null
$setupLock = $null
if ($choice -eq '2' -or (Test-Path -LiteralPath $InstallRoot)) {
    # An uninstalled server or an unfinished clone can only be removed.
    foreach ($left in @('uninstalled-server.json','clone-unfinished.json')) {
        if (-not (Test-Path -LiteralPath (Join-Path $InstallRoot $left))) { continue }
        Require ($choice -eq '2') 'That folder holds an uninstalled server or an unfinished clone. Choose 2 to remove it, or a new folder name.'
        & $manager uninstall -InstallRoot $InstallRoot
        return
    }
    if (Test-Path -LiteralPath (Join-Path $InstallRoot 'server-config.json')) {
        Write-Host 'Opening your existing installation. No files will be replaced.'
        & $manager -InstallRoot $InstallRoot
        return
    }
    if (Test-Path -LiteralPath $InstallRoot) {
        $resume = Get-PendingSetup $InstallRoot
    }
    if (-not $resume) { throw 'No managed configuration found. Preserve partial files and choose a new folder.' }
}
$base = [Environment]::GetFolderPath('LocalApplicationData')
if ($resume) {
    $config = $resume.Config
    $owner = $resume.Owner
    $installed = @(Get-Installations $base)
    Show-Screen 'UNFINISHED SETUP'
    Write-Host "$($config.Hostname) | $($config.Identity) | $InstallRoot"
    Write-Host 'No world or settings were saved yet. The same choices are used and files already downloaded are checked.'
    Require ((Read-Host "Type RESUME $($config.Identity) to finish it") -ceq "RESUME $($config.Identity)") 'Cancelled.'
    Require ([IO.DriveInfo]::new([IO.Path]::GetPathRoot($InstallRoot)).AvailableFreeSpace -ge 10GB) 'Free at least 10 GiB.'
} else {
    $space = [IO.DriveInfo]::new([IO.Path]::GetPathRoot($InstallRoot)).AvailableFreeSpace
    $mem = (Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory
    Write-Host "Free disk $([math]::Floor($space/1GB)) GiB. Memory $([math]::Floor($mem/1GB)) GiB."
    Require ($space -ge 20GB) 'Free at least 20 GiB.'
    $installed = @(Get-Installations $base)
    if ($installed.Count) { Write-Host 'Servers already on this account:'; Show-Installations $installed }
    $free = Get-FreeDefaults $installed
    $advanced = AskYes 'Use advanced settings? Press Enter for a local Quick Start'
    $identity = $free.Identity
    $seed = '1337'
    $suggested = Get-RecommendedSettings $mem
    $world = $suggested.WorldSize
    $players = $suggested.MaxPlayers
    Write-Host "Suggested for this PC: world size $world, up to $players players. A starting point, not a guarantee."
    $gamePort = $free.GamePort
    $queryPort = $free.QueryPort
    $rconPort = $free.RconPort
    $branch = 'stable'
    $bind = '127.0.0.1'
    $hostname = Read-Answer 'Name shown in the game' 'My Rust Server' { param($v) $v -cmatch '\A[\w][\w .,!()-]{0,79}\z' } 'Use letters, digits, spaces and . , ! ( ) - only, up to 80.'
    $description = Read-Answer 'Short description for players' 'Welcome to our Rust server' { param($v) $v -cmatch '\A[\w][\w .,!()-]{0,119}\z' } 'Use letters, digits, spaces and . , ! ( ) - only, up to 120.'
    if ($advanced) {
        $identity = Read-Answer 'Save folder name, letters or digits first' $identity { param($v) $v -cmatch '\A[A-Za-z0-9][A-Za-z0-9_-]{0,31}\z' -and $v -notmatch '^(CON|PRN|AUX|NUL|COM[0-9]|LPT[0-9])$' } 'Use up to 32 letters, digits, - or _, starting with a letter or digit.'
        $seed = Read-Answer 'World seed, a number that determines the terrain' $seed { param($v) Test-Whole $v 1 2147483647 } 'Choose a number from 1 to 2147483647.'
        $world = Read-Answer 'World size 1000-6000. Larger maps use more memory' $world { param($v) Test-Whole $v 1000 6000 } 'Choose a number from 1000 to 6000.'
        $players = Read-Answer 'Maximum players 1-500' $players { param($v) Test-Whole $v 1 500 } 'Choose a number from 1 to 500.'
        $gamePort = Read-Answer 'Game UDP port for players' $gamePort { param($v) ValidPort $v } 'Choose a port from 1024 to 65535.'
        $queryPort = Read-Answer 'Query UDP port for server listings' $queryPort { param($v) (ValidPort $v) -and [int]$v -ne [int]$gamePort } 'Choose a port from 1024 to 65535, different from the game port.'
        $rconPort = Read-Answer 'Reserved local administration port. RCON disabled' $rconPort { param($v) (ValidPort $v) -and [int]$v -notin @([int]$gamePort,[int]$queryPort) } 'Choose a port from 1024 to 65535, different from the other two.'
        $branch = Read-Answer 'Build, stable or experimental staging' $branch { param($v) $v -cin @('stable','staging') } 'Type stable or staging.'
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
    $owner = "$(Read-Host 'Owner Steam64 ID (optional)')".Trim()
    Require (-not $owner -or (Test-Steam64 $owner)) 'Invalid Steam64 ID.'
    if ($owner) { Write-Host "Owner ID $owner. An owner has full control of the server." }
    else { Write-Host 'No owner added. You can add one later with admin in server management.' }
    Write-Host 'Remote console access (RCON) is not offered by this installer.'
    Write-Host "Description $description. Game address $bind. Query may listen on all interfaces."
    Write-Host "Backup before launch $($config.BackupBeforeStart). Microsoft runtime present $(Test-Runtime)."
    Write-Host 'SteamCMD is installed in this folder only. Firewall settings stay unchanged.'
}
foreach ($endpoint in [Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveUdpListeners()) {
    Require ($endpoint.Port -notin @($config.GamePort,$config.QueryPort)) 'A selected UDP port is busy.'
}
$launch = AskYes 'Start after setup? World generation may take several minutes.'
$steamDir = Join-Path $InstallRoot 'steamcmd'
$gameDir = Join-Path $InstallRoot 'game'
$steamExe = Join-Path $steamDir 'steamcmd.exe'
$identity = $config.Identity
$gamePort = $config.GamePort
$queryPort = $config.QueryPort
if (-not $resume) {
    Show-Screen 'REVIEW BEFORE INSTALLING'
    Write-Host "Server: $($config.Hostname) | Identity: $identity | Branch: $($config.Branch)"
    Write-Host "Install: $InstallRoot | Players: $($config.MaxPlayers) | Map: $($config.WorldSize) / $($config.Seed)"
    Write-Host "Game port: $gamePort (UDP) | Server list port: $queryPort (UDP) | Reserved, not used: $($config.RconPort)"
    if (-not (AskYes 'Download SteamCMD and Rust Dedicated Server, then configure this server?')) { Write-Host 'Cancelled.'; exit 0 }
}
try {
# Held only inside this try, so an early stop never leaves it behind in an open window.
if ($resume) {
    $setupLock = Open-SetupLock $InstallRoot
    Require ($null -ne (Get-PendingSetup $InstallRoot)) 'This setup is no longer unfinished. Run the installer again.'
}
Start-Stage 1 5 'Microsoft runtime'
Install-Runtime
Complete-Stage
if (-not $resume) {
    # Check again and reserve under one lock so two setups cannot take the same ports.
    $gate = [Threading.Mutex]::new($false,'Local\WildCatRustSetup')
    try {
        Require ($gate.WaitOne(30000)) 'Another setup is busy. Try again.'
        try {
            Assert-Isolated $config @(Get-Installations $base)
            New-PrivateRoot $InstallRoot
            $setupLock = Open-SetupLock $InstallRoot
            # The choices are kept here so an interrupted setup can be finished.
            [ordered]@{InstallRoot=$InstallRoot; Identity=$identity; GamePort=$config.GamePort
                QueryPort=$config.QueryPort; RconPort=$config.RconPort; Settings=$config; Owner=$owner} |
                ConvertTo-Json -Depth 4 | Set-Content -LiteralPath (Join-Path $InstallRoot 'reservation.json') -Encoding UTF8
        } finally { $gate.ReleaseMutex() }
    } finally { $gate.Dispose() }
} else { Assert-Isolated $config @(Get-Installations $base) }
Start-Stage 2 5 'SteamCMD from Valve'
foreach ($dir in @($steamDir,$gameDir)) {
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir | Out-Null }
    Assert-Private $dir
}
$archive = Join-Path $steamDir 'steamcmd.zip'
if (-not (Test-Path -LiteralPath $steamExe)) {
    if (Test-Path -LiteralPath $archive) { Remove-Item -LiteralPath $archive }
    try {
        Get-SteamArchive $archive
        Expand-Steam $archive $steamExe
    } finally {
        if (Test-Path -LiteralPath $archive) { Remove-Item -LiteralPath $archive }
    }
}
Complete-Stage
Start-Stage 3 5 'Rust Dedicated Server download'
Install-Game $InstallRoot $gameDir $config
Complete-Stage
Start-Stage 4 5 'Settings and administrator'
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
Complete-Stage
Start-Stage 5 5 'Management launchers'
& $manager launchers -InstallRoot $InstallRoot
Complete-Stage
} catch {
    Complete-Stage -Failed
    $pending = $null
    try { $pending = Get-PendingSetup $InstallRoot } catch {}
    if ($pending) { Write-Host 'Run this installer again with the same folder name to finish the setup.' }
    elseif ((Test-Path -LiteralPath $InstallRoot) -and -not (Test-Path -LiteralPath (Join-Path $InstallRoot 'server-config.json'))) {
        Write-Host 'This setup cannot be resumed. Keep the folder and choose a new folder name.'
    }
    throw
} finally { if ($setupLock) { $setupLock.Dispose() } }
$manager = Join-Path $InstallRoot 'management/Manage-RustServer.ps1'
Write-Host 'Manual start is the default. Sign-in startup does not restart after crashes.'
if (AskYes 'Configure startup when you sign in') { & $manager startup -InstallRoot $InstallRoot }
if (AskYes 'Configure daily 04:00 backups while signed in and server stopped') { & $manager schedule -InstallRoot $InstallRoot }
if (AskYes 'Would you like to configure automatic server wipes?') { & $manager wipes -InstallRoot $InstallRoot }
Show-Screen 'INSTALLATION COMPLETE'
Write-Good "Server program present: $(Join-Path $gameDir 'RustDedicated.exe')"
Write-Good 'Settings and launchers written.'
if ($owner) { Write-Good 'Owner added.' } else { Write-Info 'No owner yet. Add one with admin in server management.' }
& $manager status -InstallRoot $InstallRoot
Write-Info "Backup before launch: $($config.BackupBeforeStart). The server is not ready until status reports it listening."
Write-Info "Next: StartServer.bat or OpenServerManager.bat in $InstallRoot."
Write-Info "On this PC open Rust, press F1 and use client.connect 127.0.0.1:$gamePort"
Write-Info "For LAN play check bind settings, game UDP $gamePort and query UDP $queryPort in Windows Firewall."
Write-Info 'Remote console (RCON) is disabled.'
if ($launch -or (AskYes 'Start now')) { & $manager start -InstallRoot $InstallRoot }
Show-Support $true ([Environment]::UserInteractive -and -not [Console]::IsInputRedirected -and -not [Console]::IsOutputRedirected)
