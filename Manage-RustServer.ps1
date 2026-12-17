#Requires -Version 5.1
# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2023-2026 WildCat Studio
[CmdletBinding()]
param(
    [Parameter(Position=0)]
    [ValidateSet('start','stop','restart','status','backup','restore','update','rollback','logs','admin','menu','verify','snapshots','wipe','admins','remove','check','edit','schedule','startup','launchers','wipes','due','confirm','list','export','import','framework','map','diagnose','upgrade','dashboard','appearance','about','cleanup','crash-restart','watch','uninstall','rename','clone','archive','doctor','support-report','network','plugins','config','presets','seeds','maps','players','say','kick','ban','unban','console','history','auto-update','notify','observe','update-center')]
    [string]$Action = 'menu',
    # What follows a command, for example: config set maxplayers 20, or say Restart at nine
    [Parameter(Position=1,ValueFromRemainingArguments=$true)]
    [object[]]$Words,
    [string]$Scope,
    [string]$Role,
    [string]$SteamId,
    [string]$Snapshot,
    [switch]$UseConsole,
    [string]$Destination,
    [string]$Framework,
    [string]$NewName,
    [switch]$WithWorld,
    [string]$Enable,
    [string]$Disable,
    [string]$InstallRoot = "$env:LOCALAPPDATA\WildCatRustServer"
)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
if ($InstallRoot.EndsWith('\.')) { $InstallRoot = $InstallRoot.Substring(0,$InstallRoot.Length-2) }
# The Update Center stamps a server before it changes any of its scripts, forwards or back. A stamp that
# moves while this process loads or waits for the lock means its functions may come from two versions.
function Get-UpdateGeneration {
    try { return [IO.File]::ReadAllText([IO.Path]::Combine($InstallRoot,'management','update','generation')) } catch { return '' }
}
function Assert-UpdateGeneration {
    if ($Action -notin @('stop','update-center','doctor','support-report') -and (Get-UpdateGeneration) -cne $generation) {
        throw 'The management scripts of this server were updated while this was starting, so nothing was done. Run it again.'
    }
}
$generation = Get-UpdateGeneration
# An Update Center change that was cut off is undone before anything else is loaded. The code that does it
# comes from beside this script, never from the folder named by InstallRoot, and checks that folder first.
# The Update Center does this itself for every server.
$recoveryFailed = $false
if ($Action -notin @('update-center','doctor','support-report') -and $InstallRoot -and
    [IO.File]::Exists([IO.Path]::Combine($InstallRoot,'management','update','journal.json'))) {
    try { & ([IO.Path]::Combine($PSScriptRoot,'windows','UpdateRecover.ps1')) $InstallRoot }
    catch {
        # Stopping the game with its save check must not depend on the repair.
        if ($Action -ne 'stop') { throw }
        $recoveryFailed = $true
        Write-Warning "An interrupted update of the management scripts could not be undone: $($_.Exception.Message) Only stopping the server is attempted."
    }
    $generation = Get-UpdateGeneration
}
. "$PSScriptRoot/windows/Common.ps1"
. "$PSScriptRoot/windows/Interface.ps1"
. "$PSScriptRoot/windows/Maintenance.ps1"
. "$PSScriptRoot/windows/Frameworks.ps1"
. "$PSScriptRoot/windows/Plugins.ps1"
. "$PSScriptRoot/windows/Diagnostics.ps1"
. "$PSScriptRoot/windows/Lifecycle.ps1"
. "$PSScriptRoot/windows/Update.ps1"
. "$PSScriptRoot/windows/Instances.ps1"
. "$PSScriptRoot/windows/Doctor.ps1"
. "$PSScriptRoot/windows/Players.ps1"
. "$PSScriptRoot/windows/AutoUpdate.ps1"
. "$PSScriptRoot/windows/UpdateCenter.ps1"
Assert-UpdateGeneration
# A scheduled wipe and a start at sign-in run unseen, so anything that stops them is announced.
trap {
    if ($Action -eq 'due') { Send-MissedWipeNotice $InstallRoot }
    if ($Action -eq 'start' -and [Environment]::GetCommandLineArgs() -contains '-NonInteractive') { Send-Notice $InstallRoot 'start-failed' }
    break
}
# PowerShell splits an unquoted comma into a list, which would otherwise lose the comma.
Require (-not @($Words | Where-Object { $_ -is [array] }).Count) 'Put quotes around a value that contains commas.'
$Words = [string[]]@($Words | Where-Object { $null -ne $_ })
Require (-not $Words.Count -or $Action -in @('config','presets','map','maps','seeds','say','kick','ban','unban','console',
    'history','auto-update','notify','update-center') -or ($Action -eq 'uninstall' -and $Words.Count -eq 1 -and $Words[0] -ceq 'all') -or
    ($Action -eq 'restore' -and $Words.Count -eq 1 -and $Words[0] -ceq 'undo')) "$Action takes no further words."
if ($InstallRoot.EndsWith('\.')) { $InstallRoot = $InstallRoot.Substring(0,$InstallRoot.Length-2) }
# The Update Center works for every server of this account, so it needs no server folder of its own.
if ($Action -eq 'update-center') { Invoke-UpdateCenter $Words $PSScriptRoot $InstallRoot; return }
Assert-Root $InstallRoot
# Every server under the same parent folder, one at a time through its own uninstall. The named folder itself
# need not exist.
if ($Action -eq 'uninstall' -and $Words.Count) { Uninstall-EveryServer (Split-Path $InstallRoot) $PSCommandPath; return }
Assert-Private $InstallRoot
# The Update Center may have moved this server past the package these scripts came from. Its own
# scripts then do the work. Removing or moving the folder stays with the package.
if ($Action -notin @('doctor','support-report','uninstall','rename','archive','upgrade') -and
    (Test-InstalledManagementNewer $InstallRoot $PSScriptRoot)) {
    $installedManager = Join-Path $InstallRoot 'management/Manage-RustServer.ps1'
    # Everything that runs with it must be as private as it is.
    $installedScripts = Join-Path $InstallRoot 'management/windows'
    foreach ($path in @((Join-Path $InstallRoot 'management'),$installedScripts,$installedManager)) { Assert-Private $path }
    foreach ($script in @(Get-ChildItem -LiteralPath $installedScripts -Filter '*.ps1' -File -Force)) { Assert-Private $script.FullName }
    Write-Host 'This server has newer management scripts than this package, so they are used.'
    & $installedManager @PSBoundParameters
    return
}
# Both work on a damaged or half-removed server, so they come before the checks below.
if ($Action -eq 'doctor') { Show-Screen 'SERVER DOCTOR' -Art 'tower'; Show-Doctor $InstallRoot $PSCommandPath; return }
if ($Action -eq 'support-report') { Save-SupportReport $InstallRoot $PSCommandPath $Destination; return }
$cfgPath = Join-Path $InstallRoot 'server-config.json'
Complete-PendingRename $InstallRoot
# Get-ServerProcess compares against this, also where no settings are left to read.
$exe = Join-Path (Join-Path $InstallRoot 'game') 'RustDedicated.exe'
if (Test-Path -LiteralPath (Join-Path $InstallRoot 'clone-unfinished.json')) {
    Require ($Action -eq 'uninstall') 'This clone did not finish, or is still being made. Run uninstall for this folder to remove the unfinished copy.'
    Remove-UnfinishedClone $InstallRoot $PSScriptRoot
    return
}
if (-not (Test-Path -LiteralPath $cfgPath) -and (Test-Path -LiteralPath (Join-Path $InstallRoot 'uninstalled-server.json'))) {
    Require ($Action -eq 'uninstall') 'This server was uninstalled. Its world and backups are still in this folder. Run uninstall again to remove them.'
    Remove-UninstalledData $InstallRoot $Destination
    return
}
# A restore that stopped part way may have moved the world or plugin folders aside.
$interrupted = Get-RestoreNotice $InstallRoot
$undoing = $Action -eq 'restore' -and @($Words).Count -eq 1 -and "$($Words[0])" -ceq 'undo'
if ($interrupted -and -not $undoing -and $Action -notin @('menu','dashboard','list','logs','about','appearance','history','notify','observe')) { throw $interrupted }
# So may an update or rollback that lost power between its two moves. rollback recovers from that.
$switching = Get-SwitchNotice $InstallRoot
if ($switching) {
    # The scheduled update run recovers a switch of its own.
    $recovering = $Action -eq 'auto-update' -and $Words.Count -eq 1 -and $Words[0] -eq 'run'
    if (-not $recovering -and $Action -notin @('rollback','menu','dashboard','list','logs','about','appearance','history','notify','observe')) { throw $switching }
    # The files under the game folder are not there to be checked until it is recovered.
    $interrupted = $switching
}
# And so may a wipe. wipe recovers from that.
$wiping = Get-WipeNotice $InstallRoot
if ($wiping) {
    if ($Action -notin @('wipe','menu','dashboard','list','logs','about','appearance','history','notify','observe')) { throw $wiping }
    $interrupted = $wiping
}
# A damaged settings file is repaired from the recorded history, never by hand.
try {
    Assert-Private $cfgPath
    $c = Read-ServerConfig $cfgPath
} catch {
    if ($Action -eq 'edit' -or ($Action -eq 'config' -and (-not $Words.Count -or $Words[0] -eq 'repair'))) {
        Repair-Settings $InstallRoot $cfgPath
        return
    }
    throw "The settings of this server cannot be used: $($_.Exception.Message) Open ConfigureServer.bat, or run config repair, to restore an earlier configuration."
}
Require ($c.InstallRoot -eq $InstallRoot) 'Configuration belongs to another folder.'
$gameDir = Join-Path $InstallRoot 'game'
$server = Join-Path $gameDir 'server'
$identityDir = Join-Path $server $c.Identity
$cfg = Join-Path $identityDir 'cfg'
$secret = Join-Path $cfg 'server.cfg'
$logFile = Join-Path $InstallRoot 'server.log'
# An interrupted uninstall has already removed some of these. It must be able to finish, also from the menu.
foreach ($path in @($gameDir,$exe,$server,$identityDir,$cfg,$secret)) {
    if (($Action -notin @('uninstall','menu') -and -not $interrupted) -or (Test-Path -LiteralPath $path)) { Assert-Private $path }
}

function Get-SnapshotNames([string]$Root) {
    $folder = Join-Path $Root 'backups'
    if (-not (Test-Path -LiteralPath $folder)) { Write-Host 'No backups yet.'; return }
    Assert-Private $folder
    Get-ChildItem -Directory -LiteralPath $folder | Where-Object Name -Match '^[0-9]{8}-[0-9]{6}-[0-9]{3}$' |
        Sort-Object Name -Descending | Select-Object -ExpandProperty Name
}

if ($undoing) {
    Require (Test-Path -LiteralPath (Join-Path $InstallRoot 'restore-pending.json')) 'No restore is waiting to be undone.'
    $lock = [IO.File]::Open((Join-Path $InstallRoot 'manager.lock'),'OpenOrCreate','ReadWrite','None')
    try {
        Assert-UpdateGeneration
        Require ($null -eq (Get-ServerProcess)) 'Stop the server first.'
        Resolve-UpdatePending $InstallRoot
        Write-Host 'This puts back the files an unfinished restore moved aside. Nothing is deleted.'
        Require ((Read-Host "Type UNDO RESTORE $($c.Identity) to continue") -ceq "UNDO RESTORE $($c.Identity)") 'Cancelled.'
        Undo-Restore $InstallRoot
    }
    finally { $lock.Dispose() }
    return
}
if ($switching -and $Action -eq 'rollback') {
    $lock = [IO.File]::Open((Join-Path $InstallRoot 'manager.lock'),'OpenOrCreate','ReadWrite','None')
    try {
        Assert-UpdateGeneration
        Require ($null -eq (Get-ServerProcess)) 'Stop the server first.'
        Resolve-UpdatePending $InstallRoot
        Repair-Switch $InstallRoot $c.Identity
    }
    finally { $lock.Dispose() }
    return
}
if ($wiping -and $Action -eq 'wipe') {
    $lock = [IO.File]::Open((Join-Path $InstallRoot 'manager.lock'),'OpenOrCreate','ReadWrite','None')
    try {
        Assert-UpdateGeneration
        Require ($null -eq (Get-ServerProcess)) 'Stop the server first.'
        Resolve-UpdatePending $InstallRoot
        Repair-Wipe $InstallRoot $c.Identity
    }
    finally { $lock.Dispose() }
    return
}

# Read only, so it needs no lock and works while another window runs an operation.
if ($Action -eq 'dashboard') {
    Show-Dashboard $c $InstallRoot
    return
}
if ($Action -eq 'menu') {
    Show-Management $InstallRoot $PSCommandPath
    return
}
# The watch takes the manager lock only while it restarts the server.
if ($Action -eq 'watch') {
    $Host.UI.RawUI.WindowTitle = "Crash restart watch - $($c.Identity)"
    Write-Host 'Watching the server. Closing this window turns crash restart off for this run.'
    Invoke-CrashWatch $InstallRoot
    return
}
if ($Action -eq 'observe') {
    $Host.UI.RawUI.WindowTitle = "Server monitor - $($c.Identity)"
    Write-Host 'Recording history and watching for an unexpected stop. Closing this window turns both off for this run.'
    Invoke-Observer $InstallRoot
    return
}
# History and notifications change only their own small files, so they need no lock.
if ($Action -eq 'history') { Invoke-HistoryCommand $InstallRoot $Words (Test-ManagementCurrent $InstallRoot $PSCommandPath); return }
if ($Action -eq 'notify') {
    Invoke-NotifyCommand $InstallRoot $Words
    if ((Test-NotifyEnabled $InstallRoot) -and (Get-ServerProcess) -and -not (Test-ObserverProcess $InstallRoot) -and
        (Test-ManagementCurrent $InstallRoot $PSCommandPath)) { Start-Observer $InstallRoot }
    return
}
# The scheduled run takes the manager lock only while it looks or works.
if ($Action -eq 'auto-update' -and $Words.Count -eq 1 -and $Words[0] -eq 'run') { Invoke-AutoUpdate $InstallRoot $PSCommandPath; return }
# Cancelling a countdown must not wait for the lock that the countdown holds.
if ($Action -eq 'auto-update' -and $Words.Count -eq 1 -and $Words[0] -ceq 'cancel') { Invoke-AutoUpdateCommand $c (Join-Path $InstallRoot 'management/Manage-RustServer.ps1') $Words; return }
if ($Action -eq 'about') { Show-About $PSScriptRoot; return }
if ($Action -eq 'appearance') { Set-UiAppearance; return }
if ($Action -eq 'logs') {
    Assert-Private $logFile
    $hidden = 'password|token|[a-f0-9]{64}'
    # From the menu, show recent lines and come back: Ctrl+C would close the whole menu.
    if ($env:WILDCAT_FROM_MENU) {
        $word = "$(Read-Host 'Search word, or Enter for the latest lines')".Trim()
        $lines = @(Get-Content -LiteralPath $logFile | Where-Object { $_ -notmatch $hidden -and
            (-not $word -or $_.IndexOf($word,[StringComparison]::OrdinalIgnoreCase) -ge 0) } | Select-Object -Last 100)
        if ($lines.Count) { $lines } else { Write-Host 'No matching lines.' }
        return
    }
    Get-Content -LiteralPath $logFile -Tail 100 -Wait | ForEach-Object {
        if ($_ -notmatch $hidden) { $_ }
    }
    return
}
# A status screen may be looking at the lock at this instant, so try a few times.
for ($attempt = 1; ; $attempt++) {
    try { $lock = [IO.File]::Open((Join-Path $InstallRoot 'manager.lock'),'OpenOrCreate','ReadWrite','None'); break }
    catch [IO.IOException] { if ($attempt -ge 5) { throw 'Another management operation is running for this server.' }; Start-Sleep -Milliseconds 200 }
}
try {
    Assert-UpdateGeneration
    if ($Action -ne 'uninstall') {
        Assert-ServerCredential $secret
    }
    # Uninstall compares script revisions instead, so that it can finish after being interrupted.
    if (-not $recoveryFailed -and $Action -notin @('upgrade','status','snapshots','verify','admins','check','list','diagnose','network','uninstall')) {
        Require (Test-ManagementCurrent $InstallRoot $PSCommandPath) 'The installed management scripts differ from this package. Run upgrade first.'
    }
    if ($Action -in @('start','backup','due')) { Assert-TaskPolicy }
    if ($Action -in @('start','restart')) {
        Assert-StartIsolated $c @(Get-Installations (Split-Path $InstallRoot))
    }
    # From here the administrator has the server: an unfinished automatic update is neither resumed nor
    # undone. The startup and backup tasks run unattended and do not count.
    $unattended = [Environment]::GetCommandLineArgs() -contains '-NonInteractive'
    if ((Test-TakesOver $Action $Words) -and -not ($unattended -and $Action -in @('start','backup'))) { Resolve-UpdatePending $InstallRoot }
    # Maintenance on a stopped server cancels a pending crash restart. Settings and maps can be
    # only looked at, so they cancel it when something is saved.
    if ($Action -in @('backup','restore','confirm','wipe','admin','remove','update','rollback','framework',
            'upgrade','cleanup','import','uninstall','rename','clone','archive','ban','unban') -and $null -eq (Get-ServerProcess)) {
        Disable-CrashWatch $InstallRoot
    }
    # Uninstall and rename must let go of the lock file before the folder itself changes.
    $release = { $lock.Dispose() }
    switch ($Action) {
        'crash-restart' { Set-CrashRestart $c $cfgPath $InstallRoot }
        'uninstall' { Uninstall-Server $c $PSScriptRoot $Destination $release }
        'rename' { Rename-Server $c $PSScriptRoot $NewName $release }
        'clone' { Copy-Server $c $PSCommandPath $NewName $WithWorld.IsPresent }
        'archive' { Export-Archive $c $PSScriptRoot $Destination $release }
        'upgrade' {
            Update-Management $InstallRoot $PSCommandPath $c.Identity
            if ($null -eq (Get-ServerProcess)) { Disable-CarbonUpdates $gameDir }
        }
        'list' { Show-Installations @(Get-Installations (Split-Path $InstallRoot)) }
        'export' {
            if (-not $Snapshot) { Get-SnapshotNames $InstallRoot; $Snapshot = Read-Host 'Backup timestamp' }
            if (-not $Destination) { $Destination = Read-Host 'Destination folder' }
            Export-Snapshot $InstallRoot $c.Identity $Snapshot $Destination
        }
        'import' {
            if (-not $Destination) { $Destination = Read-Host 'Exported backup folder' }
            Import-Snapshot $InstallRoot $c.Identity $Destination
        }
        'due' {
            # Undoing an update after a wipe would undo the wipe too. No one is watching, so say it was left.
            if (Test-WipeDueOn $InstallRoot) { Resolve-UpdatePending $InstallRoot -Notify }
            Invoke-DueWipe $c $identityDir (Get-Date)
        }
        'wipes' { Set-WipeSchedule $c (Join-Path $InstallRoot 'management/Manage-RustServer.ps1') }
        'launchers' { Install-Launchers $InstallRoot $PSCommandPath }
        'edit' { Open-ConfigEditor $InstallRoot $cfgPath }
        'config' { Invoke-ConfigCommand $InstallRoot $cfgPath $Words }
        'presets' { Invoke-PresetCommand $InstallRoot $cfgPath $Words }
        { $_ -in @('map','maps','seeds') } { Invoke-MapCommand $InstallRoot $cfgPath $Words }
        'schedule' { Set-Maintenance $InstallRoot (Join-Path $InstallRoot 'management/Manage-RustServer.ps1') 'backup' }
        'startup' { Set-Maintenance $InstallRoot (Join-Path $InstallRoot 'management/Manage-RustServer.ps1') 'start' }
        'check' { Show-Build $c.Branch $gameDir (Join-Path $InstallRoot 'steamcmd') }
        'snapshots' {
            Get-SnapshotNames $InstallRoot
        }
        'verify' {
            if (-not $Snapshot) { Get-SnapshotNames $InstallRoot; $Snapshot = Read-Host 'Backup timestamp' }
            $null = Test-Snapshot (Join-Path $InstallRoot 'backups') $Snapshot
            Write-Host 'Snapshot verified.'
        }
        'wipe' {
            Require ($null -eq (Get-ServerProcess)) 'Stop the server first.'
            Show-Screen 'WORLD WIPE' -Danger
            Write-Danger 'Players lose what this wipe resets. A verified backup is made before anything changes.'
            Show-Art 'warning'
            Write-Host "$($c.Hostname) | $($c.Identity) | $InstallRoot"
            if (-not $Scope) { $Scope = Read-Host 'Reset map, blueprints or both' }
            Invoke-Wipe $c $identityDir $InstallRoot $Scope
        }
        'admins' { Get-Roles $cfg }
        'remove' {
            Require ($null -eq (Get-ServerProcess)) 'Stop the server first.'
            Require (Test-Steam64 $SteamId) 'Invalid Steam64 ID.'
            Get-Roles $cfg $SteamId
        }
        'status' {
            Show-TaskStatus $InstallRoot
            Write-Host "$($c.Hostname) | $($c.Identity) | $gameDir | UDP $($c.GamePort), $($c.QueryPort)"
            Write-Host "Free disk $([math]::Floor([IO.DriveInfo]::new([IO.Path]::GetPathRoot($InstallRoot)).AvailableFreeSpace/1GB)) GiB"
            Write-Host "Crash restart $(Get-CrashRestartState $c $InstallRoot ([bool](Get-ServerProcess)))"

            $p = Get-ServerProcess
            if ($p) { Write-Host "Started $($p.StartTime) | RAM $([math]::Floor($p.WorkingSet64/1MB)) MiB | CPU seconds $($p.CPU) | Running PID $($p.Id), ports ready = $(Test-Listening $p)" }
            else { Write-Host 'Stopped' }
        }
        'start' { Show-Screen 'SERVER START'; Show-Quip; Start-Game }
        'stop' { Stop-Game -UseConsole:$UseConsole }
        'restart' { Stop-Game -UseConsole:$UseConsole; Show-Screen 'SERVER START'; Start-Game }
        'confirm' {
            Require ($null -eq (Get-ServerProcess)) 'Stop the server first.'
            Confirm-Save $InstallRoot $c.Identity
        }
        'backup' {
            # Only the scheduled task runs without prompts; its skipped backup is worth a notice.
            if ((Get-ServerProcess) -and [Environment]::GetCommandLineArgs() -contains '-NonInteractive') { Send-Notice $InstallRoot 'backup-failed' }
            Require ($null -eq (Get-ServerProcess)) 'Stop the server first.'
            Show-Screen 'BACKUP' -Art 'cache'
            $made = Get-Date -Format 'yyyyMMdd-HHmmss-fff'
            New-IdentityBackup $InstallRoot $identityDir $made
            if (-not (Test-Path -LiteralPath (Get-SessionMarker $InstallRoot))) {
                Remove-OldSnapshots (Join-Path $InstallRoot 'backups') $c.BackupKeep $made
            }
        }
        'admin' {
            Require ($null -eq (Get-ServerProcess)) 'Stop the server first.'
            Add-ServerAdmin $cfg $Role $SteamId
        }
        'restore' {
            Require ($null -eq (Get-ServerProcess)) 'Stop the server first.'
            Show-Screen 'RESTORE A BACKUP' -Danger -Art 'cache'
            Write-Danger 'The current world, settings and admin list are replaced by the chosen backup.'
            Write-Host "$($c.Hostname) | $($c.Identity) | $InstallRoot"
            if (-not $Snapshot) {
                Get-SnapshotNames $InstallRoot
                $Snapshot = Read-Host 'Backup timestamp'
            }
            Restore-Snapshot $identityDir (Join-Path $InstallRoot 'backups') $Snapshot $c.Identity $InstallRoot
        }
        'update' {
            Show-Screen 'UPDATE' -Art 'bench'
            try { Switch-Game $InstallRoot $c 'UPDATE' }
            catch {
                if ($_.Exception.Message -notin @('Cancelled.','Stop the server first.')) { Send-Notice $InstallRoot 'update-failed' }
                throw
            }
            Send-Notice $InstallRoot 'update-done'
        }
        'auto-update' { Invoke-AutoUpdateCommand $c (Join-Path $InstallRoot 'management/Manage-RustServer.ps1') $Words }
        'players' { Show-Players $c }
        'say' { Send-Announcement $Words }
        { $_ -in @('kick','ban','unban') } { Invoke-Moderation $_ $cfg $Words }
        'console' { Invoke-ConsoleCommandLine $Words }
        'cleanup' { Show-Screen 'OLD VERSION COPIES' -Danger -Art 'bench'; Remove-OldVersionCopies $InstallRoot $c.Identity }
        'framework' {
            if (-not $Framework) { $Framework = Read-Host "Installed: $(Get-InstalledFramework $gameDir). Choose none, oxide or carbon" }
            Switch-Game $InstallRoot $c 'UPDATE' $Framework
        }
        'plugins' { Invoke-PluginCommand $InstallRoot $Enable $Disable }
        { $_ -in @('network','diagnose') } { Show-Screen 'NETWORK REPORT' -Art 'tower'; Show-Diagnostics $c (Get-ServerProcess) $exe }
        'rollback' {
            Show-Screen 'ROLLBACK' -Danger -Art 'bench'
            Write-Danger 'Saves return to their state at the previous installation.'
            Switch-Game $InstallRoot $c 'ROLLBACK'
        }
    }
    # A startup task that got the server running has settled an unfinished update too.
    if ($Action -eq 'start') { Clear-UpdatePending $InstallRoot }
} finally { $lock.Dispose() }
