# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2023-2026 WildCat Studio
# Uninstall, rename, clone and archive one server. Nothing here follows a link, stops a server,
# or changes another installation.

# Links are looked for one level at a time, so nothing behind one is ever visited.
function Assert-NoLinks([string]$Path) {
    $item = Get-Item -LiteralPath $Path -Force
    Require (-not ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) "A link was found at $($item.FullName). Nothing was changed. Remove the link and try again."
    if ($item.PSIsContainer) {
        foreach ($child in Get-ChildItem -LiteralPath $item.FullName -Force) { Assert-NoLinks $child.FullName }
    }
}

function Get-FolderSize([string]$Path) {
    $size = 0L
    foreach ($file in Get-ChildItem -LiteralPath $Path -Recurse -Force -File) { $size += $file.Length }
    return $size
}

function Assert-FreeSpace([string]$Path,[long]$Needed) {
    # Windows does not report free space for a network path this way; the copy itself then fails if it is full.
    if ($Path.StartsWith('\\')) { return }
    $drive = [IO.DriveInfo]::new([IO.Path]::GetPathRoot($Path))
    Require ($drive.AvailableFreeSpace -gt $Needed) "Not enough free space. About $([Math]::Ceiling($Needed/1GB)) GiB is needed."
}

function Assert-ServerIdle([string]$Root) {
    Require ($null -eq (Get-ServerProcess)) 'Stop the server first.'
    $inside = $Root + [IO.Path]::DirectorySeparatorChar
    $busy = @(Get-CimInstance Win32_Process | Where-Object {
        $_.PSObject.Properties['ExecutablePath'] -and "$($_.ExecutablePath)".StartsWith($inside,[StringComparison]::OrdinalIgnoreCase) })
    Require (-not $busy.Count) 'A program from this server folder is still running. Close it or wait, then try again.'
}

# Removing or moving the folder the scripts run from, or one an open launcher reads, would break midway.
function Assert-FolderChangeAllowed([string]$Root,[string]$Source) {
    $inside = [IO.Path]::GetFullPath($Root) + [IO.Path]::DirectorySeparatorChar
    Require (-not ([IO.Path]::GetFullPath($Source) + [IO.Path]::DirectorySeparatorChar).StartsWith($inside,[StringComparison]::OrdinalIgnoreCase)) 'Run this from the installer folder, not from the server folder. Open Start-Installer.bat there, choose Manage and enter the folder name.'
    $installed = Join-Path $Root 'management/windows/Common.ps1'
    if ((Test-Path -LiteralPath $installed) -and
        [IO.File]::ReadAllText($installed) -match '(?m)^\$ManagementRevision = (\d+)') {
        Require ([int]$Matches[1] -le $ManagementRevision) 'This server has newer management scripts than this package. Use the newer package.'
    }
    Require (-not @(Get-OpenLaunchers).Count) 'Close every server management window first, including any waiting for a key press.'
    Assert-ServerIdle $Root
}

function Get-TaskPrefix([string]$Root) {
    return 'WildCat Rust ' + [Security.Principal.WindowsIdentity]::GetCurrent().User.Value + ' ' + [IO.Path]::GetFileName($Root) + ' '
}

function Get-ServerTasks([string]$Root) {
    $prefix = Get-TaskPrefix $Root
    $all = @(Get-ScheduledTask -ErrorAction Stop)
    foreach ($operation in @('start','backup','due','autoupdate')) {
        foreach ($task in @($all | Where-Object { $_.TaskName -eq ($prefix + $operation) })) {
            [pscustomobject]@{Operation=$operation; Task=$task}
        }
    }
}

# True only for a task exactly as this manager registers it for this folder.
function Test-OwnTask([string]$Root,$Entry) {
    $script = Join-Path $Root 'management/Manage-RustServer.ps1'
    $command = if ($Entry.Operation -eq 'autoupdate') { 'auto-update run' } else { $Entry.Operation }
    $tail = '-File "' + $script + '" ' + $command + ' -InstallRoot "' + $Root + '"'
    $actions = @($Entry.Task.Actions)
    return ($actions.Count -eq 1 -and $actions[0].Execute -in @(Get-KnownTaskPrograms) -and
        $actions[0].Arguments -in @(Get-KnownTaskArguments $tail))
}

# A destination for a copy that must survive whatever later happens to this installation.
function Resolve-OutsideFolder([string]$Destination,[string]$Root) {
    Require (-not [string]::IsNullOrWhiteSpace($Destination) -and
        (Test-Path -LiteralPath $Destination -PathType Container)) 'Choose an existing destination folder.'
    $full = (Get-Item -LiteralPath $Destination -Force).FullName
    $refusal = 'Choose a plain folder outside this server and outside LocalAppData, for example on another drive.'
    $separator = [IO.Path]::DirectorySeparatorChar
    $base = [IO.Path]::GetFullPath((Split-Path $Root)).TrimEnd($separator) + $separator
    Require (-not ([IO.Path]::GetFullPath($full).TrimEnd($separator) + $separator).StartsWith($base,[StringComparison]::OrdinalIgnoreCase)) $refusal
    # A marker inside the installation exposes another spelling of the same place, such as a mapped letter.
    $probe = 'probe-' + [guid]::NewGuid().ToString()
    Set-Content -LiteralPath (Join-Path $Root $probe) -Value '' -Encoding ASCII
    try {
        for ($folder=[IO.DirectoryInfo]::new($full); $folder; $folder=$folder.Parent) {
            Require (-not ($folder.Attributes -band [IO.FileAttributes]::ReparsePoint)) 'The destination cannot be a link or inside one.'
            Require (-not (Test-Path -LiteralPath (Join-Path $folder.FullName $probe))) $refusal
        }
    } finally { Remove-Item -LiteralPath (Join-Path $Root $probe) -Force }
    return $full
}

# The command that runs this same package again for a folder, ready to paste into PowerShell.
function Get-UninstallCommand([string]$Root) {
    $script = Join-Path (Split-Path $PSScriptRoot) 'Manage-RustServer.ps1'
    # PowerShell also ends a single-quoted string at a typographic apostrophe, so its own escaping is used.
    $quoted = @((Get-Process -Id $PID).Path,$script,$Root | ForEach-Object {
        "'" + [Management.Automation.Language.CodeGeneration]::EscapeSingleQuotedStringContent($_) + "'" })
    return "& $($quoted[0]) -NoProfile $(Get-PolicyArgument)-File $($quoted[1]) uninstall -InstallRoot $($quoted[2])"
}

# A world only loads on a server with the same save folder, seed and size.
function Write-RecoveryNote($Config) {
    $map = if (Get-MapUrl $Config) { "the custom map link $(Get-MapUrl $Config)" } else { "world seed $($Config.Seed) and world size $($Config.WorldSize)" }
    Write-Host "To bring this world back you need a server with save folder name $($Config.Identity), $map,"
    Write-Host 'and the same framework, installed with framework. Then import a backup and restore it.'
    Write-Host 'The restore brings back the plugin files, settings and data the backup holds.'
}

# A new verified backup, with plugin files, copied outside. Returns the new folder.
function Export-Server([string]$Root,$Config,[string]$Destination) {
    $live = Join-Path $Root "game/server/$($Config.Identity)"
    Require (Test-Path -LiteralPath $live -PathType Container) 'There is no world folder to copy.'
    $to = Resolve-OutsideFolder $Destination $Root
    Assert-NoLinks $live
    $size = Get-FolderSize $live
    foreach ($part in @(Get-ModParts $Root)) { Assert-NoLinks $part.Path; $size += Get-ItemSize $part.Path }
    Assert-FreeSpace $to ($size + 1GB)
    $name = Get-Date -Format 'yyyyMMdd-HHmmss-fff'
    New-IdentityBackup $Root $live $name
    $folder = Join-Path $Root 'backups'
    $expected = Test-Snapshot $folder $name
    $target = Join-Path $to "$($Config.Identity)-$name"
    Copy-Snapshot (Join-Path $folder $name) $target $expected
    Write-Good "Verified copy in $target"
    Write-Caution 'The copy contains private credentials and player data. Keep it somewhere only you can read.'
    return $target
}

# Everything that SteamCMD or this installer put there. Worlds, plugin folders, backups and logs are not listed.
function Get-ProgramItems([string]$Root) {
    $games = @((Join-Path $Root 'game'), (Join-Path $Root 'previous/game'))
    $copies = @(Get-OldVersionCopies $Root)
    foreach ($copy in $copies) { $games += Join-Path $copy.FullName 'game' }
    foreach ($game in $games) {
        if (-not (Test-Path -LiteralPath $game)) { continue }
        Get-ChildItem -LiteralPath $game -Force |
            Where-Object { $_.Name -notin @('server','oxide','carbon','HarmonyMods','HarmonyConfig') } | ForEach-Object FullName
    }
    # The webhook address and the opt-ins go; history numbers and logs stay with the world.
    $others = @('steamcmd','management','install.log','update-check.json','previous/manifest.json',
        'notify.json','history.on','auto-update.json','auto-update-pending.json','wipe-pending.json')
    $others += @($copies | ForEach-Object { "$($_.Name)/manifest.json" })
    $others += @(Get-ChildItem -LiteralPath $Root -Directory -Force |
        Where-Object Name -CMatch '\Amanagement-previous-[0-9]{8}-[0-9]{6}-[0-9]{3}(-incomplete)?\z' | ForEach-Object Name)
    foreach ($name in $others) {
        $path = Join-Path $Root $name
        if (Test-Path -LiteralPath $path) { $path }
    }
    # A launcher someone rewrote for another purpose stays.
    foreach ($name in (Get-LauncherActions).Keys) {
        $path = Join-Path $Root "$name.bat"
        if ((Test-Path -LiteralPath $path) -and
            [IO.File]::ReadAllText($path).Contains('"%~dp0management\Manage-RustServer.ps1"')) { $path }
    }
}

function Uninstall-Server($Config,[string]$Source,[string]$Destination,[scriptblock]$Release) {
    $root = $Config.InstallRoot
    $identity = $Config.Identity
    Assert-FolderChangeAllowed $root $Source
    $live = Join-Path $root "game/server/$identity"
    Require (Test-Path -LiteralPath $live -PathType Container) 'The world folder is missing, so no verified backup can be made. Nothing was changed.'
    Assert-NoLinks $root
    $tasks = @(Get-ServerTasks $root)
    foreach ($entry in $tasks) {
        Require (Test-OwnTask $root $entry) "The task '$($entry.Task.TaskName)' is not as this manager made it. Review it in Task Scheduler. Nothing was changed."
    }
    Show-Screen 'UNINSTALL' -Danger
    Write-Host "$($Config.Hostname) | $identity | $root"
    Write-Host 'Removes: the game program files, SteamCMD, management scripts, launchers, old version copies of the program'
    foreach ($entry in $tasks) { Write-Host "Removes: scheduled task $($entry.Task.TaskName)" }
    Write-Host "Keeps: the world in $live"
    Write-Host "Keeps: backups, server logs and plugin folders under $root"
    Write-Host 'Windows firewall rules, if any were added, stay. An administrator can remove them.'
    Write-Host 'A new verified backup is made first. No other server is touched.'
    if (Test-Path -LiteralPath (Get-SessionMarker $root)) { Write-Caution 'The last run ended without a verified save. The files are kept exactly as they are.' }
    Require ("$(Read-Host "Type UNINSTALL $identity")" -ceq "UNINSTALL $identity") 'Cancelled.'
    $setup = if (Test-Path -LiteralPath (Join-Path $root 'setup.lock')) { Open-SetupLock $root }
    try {
        Stop-CrashWatch $root
        Stop-Observer $root
        Assert-ServerIdle $root
        # Looked for again: a link may have been made while the question above was waiting.
        Assert-NoLinks $root
        New-IdentityBackup $root $live
        foreach ($entry in $tasks) {
            Unregister-ScheduledTask -InputObject $entry.Task -Confirm:$false
            Write-Host "Removed scheduled task $($entry.Task.TaskName)"
        }
        $wipe = Join-Path $root 'wipe.json'
        if (Test-Path -LiteralPath $wipe) { [IO.File]::Move($wipe,$wipe + '.disabled-' + [guid]::NewGuid().ToString()) }
        $extensions = @(Get-AddedExtensions $root)
        if ($extensions.Count) {
            $keep = Join-Path $root 'kept-extensions'
            if (-not (Test-Path -LiteralPath $keep)) { New-Item -ItemType Directory -Path $keep | Out-Null }
            foreach ($file in $extensions) { Copy-Verified $file.FullName (Join-Path $keep $file.Name) }
        }
        foreach ($item in @(Get-ProgramItems $root)) { Remove-Item -LiteralPath $item -Recurse -Force }
        # Last, so that an interrupted uninstall can simply be run again. Without these names the
        # folder no longer counts as a server and its ports are free.
        $reservation = Join-Path $root 'reservation.json'
        if (Test-Path -LiteralPath $reservation) { [IO.File]::Move($reservation,(Join-Path $root 'uninstalled-reservation.json')) }
        [IO.File]::Move((Join-Path $root 'server-config.json'),(Join-Path $root 'uninstalled-server.json'))
    } finally { if ($setup) { $setup.Dispose() } }
    Write-Good 'Uninstalled. The world and backups were kept.'
    Write-Host "Still in $root`:"
    foreach ($item in Get-ChildItem -LiteralPath $root -Force | Sort-Object Name) { Write-Host "  $($item.Name)" }
    Write-RecoveryNote $Config
    Write-Host "Backups to import are in $(Join-Path $root 'backups')."
    Remove-UninstalledData $root $Destination $Release
}

# Runs one server's uninstall in its own process, so that its questions and checks are exactly the usual ones.
# The process shares this window: its screens and prompts must not be captured by PowerShell.
function Invoke-ServerUninstall([string]$Manager,[string]$Root) {
    $words = "-NoProfile -ExecutionPolicy Bypass -File `"$Manager`" uninstall -InstallRoot `"$Root`""
    $process = Start-Process -FilePath (Get-Process -Id $PID).Path -ArgumentList $words -NoNewWindow -Wait -PassThru
    return $process.ExitCode
}

function Test-ServerPresent([string]$Root) {
    return (Test-Path -LiteralPath (Join-Path $Root 'server-config.json')) -or
        (Test-Path -LiteralPath (Join-Path $Root 'clone-unfinished.json'))
}

function Uninstall-EveryServer([string]$Base,[string]$Manager) {
    $found = @(Get-Installations $Base -SkipDamaged)
    $ready = @($found | Where-Object { $_.Complete -or (Test-Path -LiteralPath (Join-Path $_.Root 'clone-unfinished.json')) } |
        Sort-Object Complete, Root)
    Require ($ready.Count) 'No installed server was found.'
    $from = [IO.Path]::GetFullPath($Manager)
    foreach ($server in $ready) {
        Require (-not $from.StartsWith($server.Root + [IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase)) 'Run this from the installer folder, not from a server folder.'
    }
    # Unfinished setups and folders whose settings cannot be read are not touched, and are named.
    $taken = @($ready | ForEach-Object Root)
    $left = @(Get-ChildItem -LiteralPath $Base -Directory -Force -ErrorAction SilentlyContinue | Where-Object {
        $_.FullName -notin $taken -and
        ((Test-Path -LiteralPath (Join-Path $_.FullName 'server-config.json')) -or (Test-Path -LiteralPath (Join-Path $_.FullName 'reservation.json'))) -and
        ((Test-Path -LiteralPath (Join-Path $_.FullName 'management')) -or (Test-Path -LiteralPath (Join-Path $_.FullName 'steamcmd')))
    } | ForEach-Object FullName)
    Show-Screen 'UNINSTALL EVERY SERVER' -Danger
    Show-Installations $ready
    foreach ($folder in $left) { Write-Caution "Left alone, because its setup is unfinished or its settings cannot be read: $folder" }
    Write-Host 'Each one asks for its own typed phrase and keeps its world and backups unless you choose to delete them.'
    Require ("$(Read-Host 'Type UNINSTALL ALL')" -ceq 'UNINSTALL ALL') 'Cancelled.'
    for ($n = 0; $n -lt $ready.Count; $n++) {
        $code = Invoke-ServerUninstall $Manager $ready[$n].Root
        if ($code -eq 0) { continue }
        # The uninstall can succeed and the optional deletion of its data fail afterwards.
        Require (-not (Test-ServerPresent $ready[$n].Root)) "This stopped. Still installed: $(@($ready[$n..($ready.Count-1)] | ForEach-Object Root) -join ', '). Deal with the message above, then run uninstall all again."
        Write-Caution "$($ready[$n].Root) is uninstalled, but its data was not deleted. See the message above."
    }
    if ($left.Count) { Write-Good "Uninstalled. Still on this computer: $($left -join ', ')" } else { Write-Good 'Every server is uninstalled.' }
}

# The separate step that deletes worlds and backups. A verified copy must exist outside first.
function Remove-UninstalledData([string]$Root,[string]$Destination,[scriptblock]$Release) {
    $file = Join-Path $Root 'uninstalled-server.json'
    Assert-Private $file
    $config = Read-ServerConfig $file
    Require ($config.InstallRoot -eq $Root) 'These settings belong to another folder.'
    Assert-ServerIdle $Root
    Write-Host ''
    Write-Host "The world, backups and logs of $($config.Identity) are still in $Root."
    if (-not $Destination) {
        $Destination = "$(Read-Host 'To delete them, enter a folder for one last verified copy, or press Enter to keep everything')".Trim()
    }
    if (-not $Destination) {
        Write-Host "Everything is kept. To delete it later, open Start-Installer.bat, choose 2 and enter $([IO.Path]::GetFileName($Root)),"
        Write-Host 'or paste this into PowerShell:'
        Write-Host (Get-UninstallCommand $Root)
        return
    }
    Assert-NoLinks $Root
    $copy = Export-Server $Root $config $Destination
    $backups = @(Get-ChildItem -LiteralPath (Join-Path $Root 'backups') -Directory | Where-Object Name -CMatch '\A[0-9]{8}-[0-9]{6}-[0-9]{3}\z')
    Write-Danger "Deletes the whole folder $Root, including all $($backups.Count) backups in it and any files you added there."
    Write-Danger 'Older copies of the game kept by updates, with their worlds and plugin data, are deleted and are not in that copy.'
    Write-Danger "Only the copy in $copy remains. This cannot be undone."
    $phrase = "DELETE DATA $($config.Identity)"
    Require ("$(Read-Host "Type $phrase")" -ceq $phrase) 'Cancelled. Everything is kept.'
    Assert-ServerIdle $Root
    Assert-NoLinks $Root
    if ($Release) { & $Release }
    Remove-Item -LiteralPath $Root -Recurse -Force
    Write-Good "Deleted $Root. The verified copy is in $copy"
}

function Export-Archive($Config,[string]$Source,[string]$Destination,[scriptblock]$Release) {
    $root = $Config.InstallRoot
    Require ($null -eq (Get-ServerProcess)) 'Stop the server first.'
    Show-Screen 'ARCHIVE' -Art 'cache'
    Write-Host "$($Config.Hostname) | $($Config.Identity) | $root"
    if (-not $Destination) { $Destination = "$(Read-Host 'Folder to archive into, outside LocalAppData')".Trim() }
    if (Test-Path -LiteralPath (Get-SessionMarker $root)) { Write-Caution 'The last run ended without a verified save. The archive holds the last save on disk.' }
    $phrase = "ARCHIVE $($Config.Identity)"
    Require ("$(Read-Host "Type $phrase")" -ceq $phrase) 'Cancelled.'
    $copy = Export-Server $root $Config $Destination
    Write-RecoveryNote $Config
    if ("$(Read-Host 'Uninstall this server now? The world and backups are kept unless you choose otherwise [y/N]')" -match '^(y|yes)$') {
        Uninstall-Server $Config $Source '' $Release
    }
}

# A rename writes its plan first, so that an interruption can be finished from either name.
function Complete-PendingRename([string]$Root) {
    $file = Join-Path $Root 'rename-pending.json'
    if (-not (Test-Path -LiteralPath $file)) { return }
    Assert-Private $file
    $plan = Get-Content -LiteralPath $file -Raw | ConvertFrom-Json
    # Still under the old name: the folder has not moved, possibly because another window is about to move it.
    if ($plan.To -ne $Root) { return }
    Require (-not (Test-Path -LiteralPath $plan.From)) "Both $($plan.From) and $Root exist. Check them before going on."
    foreach ($name in @('server-config.json','reservation.json','wipe.json')) {
        $path = Join-Path $Root $name
        if (-not (Test-Path -LiteralPath $path)) { continue }
        Assert-Private $path
        $data = Get-Content -LiteralPath $path -Raw | ConvertFrom-Json
        $holders = @($data)
        if ($data.PSObject.Properties['Settings']) { $holders += $data.Settings }
        foreach ($holder in $holders) {
            foreach ($key in @('InstallRoot','Root')) {
                if ($holder.PSObject.Properties[$key] -and $holder.$key -eq $plan.From) { $holder.$key = $Root }
            }
        }
        Write-JsonFile $path $data
    }
    Remove-Item -LiteralPath $file -Force
}

# The new folder must be free, and no leftover task may already point at its name.
function Get-NewServerRoot([string]$Root,[string]$Name) {
    Require ($Name -cmatch '\A[\w][\w -]{0,49}\z') 'Enter only a folder name.'
    $target = Join-Path (Split-Path $Root) $Name
    Assert-Root $target
    Require (-not (Test-Path -LiteralPath (Join-Path $target 'clone-unfinished.json'))) "An unfinished clone is there. Remove it first: $(Get-UninstallCommand $target)"
    Require (-not (Test-Path -LiteralPath $target)) 'Something already exists with that name. Choose another.'
    Require (-not @(Get-ServerTasks $target).Count) 'Scheduled tasks already use that name. Remove them in Task Scheduler or choose another.'
    return $target
}

function Rename-Server($Config,[string]$Source,[string]$NewName,[scriptblock]$Release) {
    $root = $Config.InstallRoot
    Assert-FolderChangeAllowed $root $Source
    Show-Screen 'RENAME SERVER FOLDER'
    $old = [IO.Path]::GetFileName($root)
    Write-Host "$($Config.Hostname) | $($Config.Identity) | $root"
    Write-Host 'The world, backups, ports, save folder name and the name players see stay the same.'
    $tasks = @(Get-ServerTasks $root)
    Require (-not $tasks.Count) 'This server has scheduled tasks that point at the old name. Turn them off with startup, schedule, wipes and auto-update, rename, then create them again.'
    if (-not $NewName) { $NewName = "$(Read-Host "New folder name (now $old)")".Trim() }
    $target = Get-NewServerRoot $root $NewName
    $phrase = "RENAME $($Config.Identity) TO $NewName"
    Require ("$(Read-Host "Type $phrase")" -ceq $phrase) 'Cancelled.'
    Stop-CrashWatch $root
    Stop-Observer $root
    Assert-ServerIdle $root
    Write-JsonFile (Join-Path $root 'rename-pending.json') ([ordered]@{From=$root; To=$target})
    # Windows will not rename a folder while a file in it is open.
    & $Release
    try { [IO.Directory]::Move($root,$target) }
    catch {
        Remove-Item -LiteralPath (Join-Path $root 'rename-pending.json') -Force
        throw "The folder could not be renamed. Close windows and programs that use it, then try again. $($_.Exception.Message)"
    }
    Complete-PendingRename $target
    Write-Good "Renamed to $target"
    Write-Host 'The launchers moved with it. Shortcuts you made elsewhere still point at the old name.'
}

function Copy-Server($Config,[string]$Manager,[string]$NewName,[bool]$WithWorld) {
    $root = $Config.InstallRoot
    Assert-ServerIdle $root
    Show-Screen 'CLONE SERVER'
    Write-Host "From $($Config.Hostname) | $($Config.Identity) | $root"
    Write-Host 'The new server gets its own folder, save folder, ports and credential. The two never share data.'
    $base = Split-Path $root
    foreach ($left in Get-ChildItem -LiteralPath $base -Directory -Force -ErrorAction SilentlyContinue) {
        if (Test-Path -LiteralPath (Join-Path $left.FullName 'clone-unfinished.json')) {
            Write-Warning "A clone in $($left.FullName) did not finish. To remove it: $(Get-UninstallCommand $left.FullName)"
        }
    }
    if (-not $NewName) { $NewName = "$(Read-Host 'Folder name for the new server')".Trim() }
    $target = Get-NewServerRoot $root $NewName
    $installed = @(Get-Installations $base)
    $free = Get-FreeDefaults $installed
    $identity = "$(Read-Host "Save folder name [$($free.Identity)]")".Trim()
    if (-not $identity) { $identity = $free.Identity }
    $default = "$($Config.Hostname) copy"
    if ($default.Length -gt 80) { $default = $Config.Hostname }
    $hostname = "$(Read-Host "Name shown in the game [$default]")".Trim()
    if (-not $hostname) { $hostname = $default }
    if (-not $WithWorld) { $WithWorld = "$(Read-Host 'Copy the world and player data too? [y/N]')" -match '^(y|yes)$' }
    if ($WithWorld) { Assert-CleanStop $root }
    $new = $Config | ConvertTo-Json -Depth 20 | ConvertFrom-Json
    $new.InstallRoot = $target
    $new.Identity = $identity
    $new.Hostname = $hostname
    $new.GamePort = [int]$free.GamePort
    $new.QueryPort = [int]$free.QueryPort
    $new.RconPort = [int]$free.RconPort
    if (-not $new.PSObject.Properties['CrashRestart']) { $new | Add-Member NoteProperty CrashRestart $false }
    $new.CrashRestart = $false
    Assert-Settings $new
    Assert-Isolated $new $installed
    foreach ($endpoint in @(Get-NetUDPEndpoint)) {
        Require ($endpoint.LocalPort -notin @($new.GamePort,$new.QueryPort)) "UDP port $($endpoint.LocalPort) is busy. Close what uses it and try again."
    }
    $game = Join-Path $root 'game'
    $steam = Join-Path $root 'steamcmd'
    $live = Join-Path $game "server/$($Config.Identity)"
    Write-Host 'Checking the files to copy; this takes a minute or two.'
    foreach ($path in @($game,$steam)) { Assert-NoLinks $path }
    $size = (Get-FolderSize $game) + (Get-FolderSize $steam)
    Assert-FreeSpace $base ($size + 5GB)
    Write-Host "New server: $target | $identity | UDP $($new.GamePort), $($new.QueryPort)"
    Write-Host "World and player data: $(if ($WithWorld) { 'copied' } else { 'not copied, a new world is made' }). Settings, owners, moderators, plugins and their configuration are copied."
    if ($WithWorld) { Write-Host 'Plugin data is copied with the world.' }
    $phrase = "CLONE $($Config.Identity)"
    Require ("$(Read-Host "Type $phrase")" -ceq $phrase) 'Cancelled.'
    # The same gate setup uses, so two of them cannot take the same ports.
    $gate = [Threading.Mutex]::new($false,'Local\WildCatRustSetup')
    $marker = Join-Path $target 'clone-unfinished.json'
    $making = $null
    try {
        Require ($gate.WaitOne(30000)) 'Another setup is busy. Try again.'
        try {
            Assert-Isolated $new @(Get-Installations $base)
            New-PrivateRoot $target
            # Held while copying. The marker stays if this window is closed, until the copy is removed.
            $making = [IO.File]::Open((Join-Path $target 'clone.lock'),'CreateNew','ReadWrite','None')
            Write-JsonFile $marker ([ordered]@{Source=$root})
            Write-JsonFile (Join-Path $target 'reservation.json') ([ordered]@{InstallRoot=$target; Identity=$identity
                GamePort=$new.GamePort; QueryPort=$new.QueryPort; RconPort=$new.RconPort})
        } finally { $gate.ReleaseMutex() }
    } finally { $gate.Dispose() }
    try {
        Copy-Verified $steam (Join-Path $target 'steamcmd')
        $kept = Join-Path $root 'kept-extensions'
        if (Test-Path -LiteralPath $kept) { Assert-NoLinks $kept; Copy-Verified $kept (Join-Path $target 'kept-extensions') }
        $newGame = Join-Path $target 'game'
        New-Item -ItemType Directory -Path $newGame | Out-Null
        foreach ($item in Get-ChildItem -LiteralPath $game -Force | Where-Object Name -NE 'server') {
            $to = Join-Path $newGame $item.Name
            if (-not $WithWorld -and $item.Name -in @('oxide','carbon')) {
                New-Item -ItemType Directory -Path $to | Out-Null
                foreach ($child in Get-ChildItem -LiteralPath $item.FullName -Force | Where-Object { $_.Name -notin @('data','logs') -and $_.Name -notlike 'replaced-*' }) {
                    Copy-Verified $child.FullName (Join-Path $to $child.Name)
                }
            } else { Copy-Verified $item.FullName $to }
        }
        $newLive = Join-Path $newGame "server/$identity"
        $newCfg = Join-Path $newLive 'cfg'
        New-Item -ItemType Directory -Path $newCfg | Out-Null
        foreach ($file in Get-ChildItem -LiteralPath (Join-Path $live 'cfg') -Force) {
            if ($file.Name -eq 'server.cfg' -or (-not $WithWorld -and $file.Extension -ne '.cfg')) { continue }
            Copy-Verified $file.FullName (Join-Path $newCfg $file.Name)
        }
        if ($WithWorld) {
            foreach ($item in Get-ChildItem -LiteralPath $live -Force | Where-Object Name -NE 'cfg') {
                Copy-Verified $item.FullName (Join-Path $newLive $item.Name)
            }
        }
        New-LocalConfig (Join-Path $newCfg 'server.cfg')
        Write-JsonFile (Join-Path $target 'server-config.json') $new
        Install-Launchers $target $Manager
        Remove-Item -LiteralPath $marker -Force
        $making.Dispose()
        Remove-Item -LiteralPath (Join-Path $target 'clone.lock') -Force
    } catch {
        $making.Dispose()
        # Only the folder created above, which holds nothing but these copies.
        try { Assert-NoLinks $target; Remove-Item -LiteralPath $target -Recurse -Force }
        catch { Write-Warning "The unfinished copy was left in $target. Delete it before trying again." }
        throw
    }
    Write-Good "Cloned into $target"
    Write-Host 'No scheduled tasks, wipe plan, backups, crash restart, history or notification address were copied. Manage it with -InstallRoot or its own launchers.'
}

# What a clone leaves behind when its window is closed. It holds only copies; the source is untouched.
function Remove-UnfinishedClone([string]$Root,[string]$Source) {
    Assert-FolderChangeAllowed $Root $Source
    $lockFile = Join-Path $Root 'clone.lock'
    $own = $null
    if (Test-Path -LiteralPath $lockFile) {
        try { $own = [IO.File]::Open($lockFile,'Open','ReadWrite','None') }
        catch [IO.IOException] { throw 'This clone is still being made in another window.' }
    }
    try {
        Assert-NoLinks $Root
        Write-Host "An unfinished clone: $Root"
        Write-Host 'It holds only copies made from another server, which was not changed.'
        $phrase = "DELETE UNFINISHED $([IO.Path]::GetFileName($Root))"
        Require ("$(Read-Host "Type $phrase")" -ceq $phrase) 'Cancelled.'
    } finally { if ($own) { $own.Dispose() } }
    Assert-NoLinks $Root
    Remove-Item -LiteralPath $Root -Recurse -Force
    Write-Good "Deleted $Root"
}
