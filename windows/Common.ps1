# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2023-2026 WildCat Studio
. "$PSScriptRoot/Notify.ps1"
function Require([bool]$Condition,[string]$Message) {
    if (-not $Condition) { throw $Message }
}

# Present from start until a verified stop. Survives crashes, window closes and reboots.
function Get-SessionMarker([string]$Root) { return Join-Path $Root 'unverified-session.txt' }

function Assert-CleanStop([string]$Root) {
    Require (-not (Test-Path -LiteralPath (Get-SessionMarker $Root))) 'The last run ended without a verified save. Check the world, then run confirm.'
}

function Confirm-Save([string]$Root,[string]$Identity) {
    $marker = Get-SessionMarker $Root
    if (-not (Test-Path -LiteralPath $marker)) { Write-Host 'Nothing to confirm.'; return }
    Write-Host 'No save was verified for the last run. Recent progress may be missing from disk.'
    Write-Host 'Check server.log and the world save time, or start the server and inspect the world.'
    Require ((Read-Host "Type CONFIRM SAVE $Identity") -ceq "CONFIRM SAVE $Identity") 'Cancelled.'
    Remove-Item -LiteralPath $marker
}

# Asks again after a mistyped answer, so that one slip does not lose the answers already given.
function Read-Answer([string]$Message,[string]$Default,[scriptblock]$Test,[string]$Help) {
    for ($attempt = 1; $attempt -le 5; $attempt++) {
        $answer = "$(Read-Host "$Message [$Default]")".Trim()
        if (-not $answer) { $answer = $Default }
        if (& $Test $answer) { return $answer }
        Write-Warning $Help
    }
    throw 'Too many answers that could not be used. Run the installer again.'
}

function Test-Whole([string]$Value,[long]$Minimum,[long]$Maximum) {
    return $Value -cmatch '\A[1-9][0-9]{0,9}\z' -and [long]$Value -ge $Minimum -and [long]$Value -le $Maximum
}

function Test-Steam64([string]$Value) {
    return $Value -cmatch '\A[0-9]{17}\z' -and [long]$Value -ge 76561197960265729 -and [long]$Value -le 76561202255233023
}

function ValidPort([string]$Value) {
    return $Value -cmatch '\A[1-9][0-9]{3,4}\z' -and [int]$Value -ge 1024 -and [int]$Value -le 65535
}

function Get-MapUrl($Config) {
    if ($Config -is [Collections.IDictionary]) { return [string]$Config['MapUrl'] }
    if ($Config.PSObject.Properties['MapUrl']) { return [string]$Config.MapUrl }
    return ''
}

# Game settings passed to the game only once chosen: launch variable and allowed values, as on Ubuntu.
$GameOptions = [ordered]@{
    GameMode = @('server.gamemode', 'vanilla|softcore|hardcore')
    Pve = @('server.pve', 'true|false')
    Website = @('server.url', 'https://[A-Za-z0-9.-]+(:[0-9]{2,5})?(/[A-Za-z0-9._~%/-]*)?(\?[A-Za-z0-9=&_.-]*)?')
    HeaderImage = @('server.headerimage', 'https://[A-Za-z0-9.-]+(:[0-9]{2,5})?/[A-Za-z0-9._~%/-]*\.(png|jpg|jpeg)(\?[A-Za-z0-9=&_.-]*)?')
    Radiation = @('server.radiation', 'true|false')
    Stability = @('server.stability', 'true|false')
    DecayScale = @('decay.scale', '[0-9](\.[0-9]{1,2})?')
}

function Get-GameOption($Config,[string]$Name) {
    if ($Config -is [Collections.IDictionary]) { return $Config[$Name] }
    if ($Config.PSObject.Properties[$Name]) { return $Config.$Name }
}

function Test-GameOption([string]$Name,$Value) {
    return $Value -is [string] -and $Value.Length -le 200 -and $Value -cmatch ('\A(?:' + $GameOptions[$Name][1] + ')\z')
}

function Assert-Settings($Config) {
    foreach ($value in @($Config.Identity,$Config.Hostname,$Config.Branch)) {
        Require ($value -is [string]) 'Expected a text setting.'
    }
    Require ($Config.Identity -cmatch '\A[A-Za-z0-9][A-Za-z0-9_-]{0,31}\z' -and
        $Config.Identity -notmatch '^(CON|PRN|AUX|NUL|COM[0-9]|LPT[0-9])$') 'Invalid identity.'
    Require ($Config.Hostname -cmatch '\A[\w][\w .,!()-]{0,79}\z') 'Invalid server name.'
    Require ($Config.Description -is [string] -and $Config.Description -cmatch '\A[\w][\w .,!()-]{0,119}\z') 'Use a short description without quotes or commands.'
    Require ($Config.Bind -is [string] -and $Config.Bind -in @('127.0.0.1','0.0.0.0')) 'Invalid game address.'
    Require ($Config.Branch -cin @('stable','staging')) 'Invalid branch.'
    $map = Get-MapUrl $Config
    if ($map) { Assert-MapUrl $map }
    foreach ($name in $GameOptions.get_Keys()) {
        $value = Get-GameOption $Config $name
        Require ($null -eq $value -or "$value" -eq '' -or (Test-GameOption $name $value)) "Invalid $name setting."
    }
    foreach ($item in @(
        @{Value=$Config.Seed; Min=1; Max=2147483647}
        @{Value=$Config.WorldSize; Min=1000; Max=6000}
        @{Value=$Config.MaxPlayers; Min=1; Max=500}
    )) {
        Require ([string]$item.Value -cmatch '\A[1-9][0-9]{0,9}\z' -and
            [long]$item.Value -ge $item.Min -and [long]$item.Value -le $item.Max) 'Invalid map or player settings.'
    }
    $ports = @($Config.GamePort,$Config.QueryPort,$Config.RconPort)
    foreach ($port in $ports) { Require (ValidPort $port) 'Invalid port.' }
    Require (@($ports | Sort-Object -Unique).Count -eq 3) 'Ports must differ.'
    $keep = if ($Config -is [Collections.IDictionary]) { $Config['BackupKeep'] }
        elseif ($Config.PSObject.Properties['BackupKeep']) { $Config.BackupKeep }
    if ($null -ne $keep) {
        Require ([string]$keep -cmatch '\A(0|[3-9]|[1-9][0-9]{1,2})\z') 'Keep 0 for every backup, or between 3 and 999.'
    }
}

# Older installations lack the settings added later.
function Read-ServerConfig([string]$File) {
    $data = Get-Content -LiteralPath $File -Raw | ConvertFrom-Json
    foreach ($entry in @(@('Bind','127.0.0.1'),@('MapUrl',''),@('BackupKeep',0),@('Description','Welcome'),@('CrashRestart',$false))) {
        if (-not $data.PSObject.Properties[$entry[0]]) { $data | Add-Member NoteProperty $entry[0] $entry[1] }
    }
    Assert-Settings $data
    return $data
}

# Written beside the file and swapped in, so an interruption leaves the old or the new one.
function Write-JsonFile([string]$File,$Value) {
    $temp = $File + '.' + [guid]::NewGuid().ToString()
    $Value | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath $temp -Encoding UTF8
    if (Test-Path -LiteralPath $File) { [IO.File]::Replace($temp,$File,"$temp.old") }
    else { [IO.File]::Move($temp,$File) }
}

function Assert-ServerCredential([string]$File) {
    Require ((Get-Content -Raw -LiteralPath $File) -cmatch '\Arcon\.password "[a-f0-9]{64}"\r?\n\z') 'Check private server.cfg.'
}

function Assert-Root([string]$Path) {
    Require ([Environment]::OSVersion.Platform -eq [PlatformID]::Win32NT) 'Requires Windows.'
    $user = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
    Require (-not $user.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) 'Use a regular, non-elevated PowerShell window.'
    $base = [Environment]::GetFolderPath('LocalApplicationData')
    Require ($Path -match '\A[A-Z]:\\[\w .()\\-]+\z' -and
        [IO.Path]::GetDirectoryName($Path) -eq $base -and
        [IO.Path]::GetFileName($Path) -match '\A[\w][\w -]{0,49}\z' -and
        -not $Path.EndsWith(' ')) 'Choose a new folder directly inside LocalAppData.'
    Require ([IO.Path]::GetFileName($Path) -notmatch '^(CON|NUL|PRN|AUX|COM[0-9]|LPT[0-9])$') 'Reserved folder name.'
    $drive = [IO.DriveInfo]::new([IO.Path]::GetPathRoot($Path))
    Require ($drive.DriveFormat -eq 'NTFS' -and $drive.DriveType -eq 'Fixed') 'A local NTFS disk is required.'
}

function Assert-Private([string]$Path) {
    $item = Get-Item -LiteralPath $Path -Force
    Require (-not ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) 'Unexpected file link.'
    $acl = Get-Acl -LiteralPath $Path
    $sid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    $allowed = @($sid,'S-1-5-18')
    foreach ($rule in $acl.GetAccessRules($true,$true,[Security.Principal.SecurityIdentifier])) {
        Require ($rule.IdentityReference.Value -in $allowed) 'Unexpected permissions on private files.'
    }
}

function New-PrivateRoot([string]$Path) {
    $null = New-Item -ItemType Directory -Path $Path -ErrorAction Stop
    $acl = [Security.AccessControl.DirectorySecurity]::new()
    $acl.SetAccessRuleProtection($true,$false)
    foreach ($sid in @([Security.Principal.WindowsIdentity]::GetCurrent().User,
                       [Security.Principal.SecurityIdentifier]::new('S-1-5-18'))) {
        $acl.AddAccessRule([Security.AccessControl.FileSystemAccessRule]::new(
            $sid,'FullControl','ContainerInherit,ObjectInherit','None','Allow'))
    }
    Set-Acl -LiteralPath $Path -AclObject $acl
    Assert-Private $Path
}

# A passing network fault should not end setup. What arrives is still checked against the pinned hash.
function Get-SteamArchive([string]$Archive,[int]$Wait = 10) {
    for ($attempt = 1; ; $attempt++) {
        try {
            Invoke-WebRequest -Uri 'https://steamcdn-a.akamaihd.net/client/installer/steamcmd.zip' -OutFile $Archive -UseBasicParsing -MaximumRedirection 0 -TimeoutSec 120
            return
        } catch {
            if (Test-Path -LiteralPath $Archive) { Remove-Item -LiteralPath $Archive }
            if ($attempt -ge 3) { throw }
            Write-Warning "SteamCMD did not download. Trying again in $Wait seconds."
            Start-Sleep -Seconds $Wait
        }
    }
}

function Expand-Steam([string]$Archive,[string]$Target) {
    # Pin observed from the Valve CDN. Review upstream changes before replacing.
    $hash = '7669b170dee42db8ee2273775ed7dfb2d173bdba1b849f70d2c7b379290bce13'
    Require ((Get-FileHash -LiteralPath $Archive -Algorithm SHA256).Hash -eq $hash) 'SteamCMD archive checksum mismatch.'
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $zip = [IO.Compression.ZipFile]::OpenRead($Archive)
    try {
        Require ($zip.Entries.Count -eq 1 -and $zip.Entries[0].FullName -ceq 'steamcmd.exe' -and
            $zip.Entries[0].Length -eq 1687464) 'Unexpected SteamCMD package.'
        [IO.Compression.ZipFileExtensions]::ExtractToFile($zip.Entries[0],$Target,$false)
    } finally { $zip.Dispose() }
}

function Get-LaunchLine($Config,[string]$Log) {
    Assert-Settings $Config
    Require ($Log -notmatch '["\r\n]') 'Invalid log path.'
    $map = Get-MapUrl $Config
    $world = if ($map) { @('+server.levelurl',$map) }
        else { @('+server.level','Procedural Map','+server.seed',$Config.Seed,'+server.worldsize',$Config.WorldSize) }
    $parts = @('-batchmode','-nographics','-logfile',$Log,
        '+server.ip',$Config.Bind,'+app.port','1-','+server.saveinterval','60',
        '+server.description',$Config.Description,'+server.port',$Config.GamePort,'+server.queryport',$Config.QueryPort,
        '+server.maxplayers',$Config.MaxPlayers,
        '+server.hostname',$Config.Hostname,'+server.identity',$Config.Identity,
        '+rcon.ip','127.0.0.1','+rcon.port',$Config.RconPort,'+rcon.web','1') + $world
    foreach ($name in $GameOptions.get_Keys()) {
        $value = Get-GameOption $Config $name
        if ($value) { $parts += @(('+' + $GameOptions[$name][0]),$value) }
    }
    return (($parts | ForEach-Object { '"' + $_ + '"' }) -join ' ')
}

function Get-SnapshotManifest([string]$Directory) {
    $root = Get-Item -Force -LiteralPath $Directory
    Require ($root.PSIsContainer -and -not ($root.Attributes -band [IO.FileAttributes]::ReparsePoint)) 'Invalid backup directory.'
    $manifest = [ordered]@{}
    foreach ($entry in (Get-ChildItem -Force -LiteralPath $Directory | Sort-Object Name)) {
        Require (-not ($entry.Attributes -band [IO.FileAttributes]::ReparsePoint)) "Cannot copy file links: $($entry.FullName)"
        if ($entry.PSIsContainer) {
            $manifest[$entry.Name] = Get-SnapshotManifest $entry.FullName
        } else {
            $manifest[$entry.Name] = (Get-FileHash -LiteralPath $entry.FullName -Algorithm SHA256).Hash
        }
    }
    return $manifest
}

# Folders Carbon ships as program files. Everything else under oxide or carbon belongs to the administrator.
$CarbonProgramFolders = @('managed','native','tools','temp')
# Inside a backup: which framework's folder held the newest plugin files.
$SnapshotFramework = 'framework.txt'

function Get-AddedExtensions([string]$Root) {
    $managed = Join-Path $Root 'game/RustDedicated_Data/Managed'
    if (Test-Path -LiteralPath $managed) { Get-ChildItem -LiteralPath $managed -Filter 'Oxide.Ext.*.dll' -File }
}

# Plugins, their settings and data, Harmony mods and added extensions, with the place each has in a backup.
function Get-ModParts([string]$Root) {
    foreach ($name in @('oxide','carbon','HarmonyMods','HarmonyConfig','kept-extensions')) {
        $path = if ($name -eq 'kept-extensions') { Join-Path $Root $name } else { Join-Path $Root "game/$name" }
        if (-not (Test-Path -LiteralPath $path)) { continue }
        $folder = Get-Item -LiteralPath $path -Force
        Require ($folder.PSIsContainer -and -not ($folder.Attributes -band [IO.FileAttributes]::ReparsePoint)) "Cannot copy file links: $path"
        if ($name -notin @('oxide','carbon')) { [pscustomobject]@{Name=$name; Path=$path}; continue }
        foreach ($child in Get-ChildItem -LiteralPath $path -Force) {
            if ($name -eq 'carbon' -and $child.Name -in $CarbonProgramFolders) { continue }
            [pscustomobject]@{Name="$name/$($child.Name)"; Path=$child.FullName}
        }
    }
    foreach ($file in @(Get-AddedExtensions $Root)) { [pscustomobject]@{Name="extensions/$($file.Name)"; Path=$file.FullName} }
}

# Copies a file or folder that holds no links, then compares every hash.
function Copy-Verified([string]$Source,[string]$Target) {
    $item = Get-Item -LiteralPath $Source -Force
    Require (-not ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) "Cannot copy file links: $Source"
    if ($item.PSIsContainer) {
        $before = Get-SnapshotManifest $Source | ConvertTo-Json -Depth 100 -Compress
        Copy-Item -LiteralPath $Source -Destination $Target -Recurse -Force
        $same = (Get-SnapshotManifest $Target | ConvertTo-Json -Depth 100 -Compress) -ceq $before
    } else {
        Copy-Item -LiteralPath $Source -Destination $Target -Force
        $same = (Get-FileHash -LiteralPath $Source).Hash -eq (Get-FileHash -LiteralPath $Target).Hash
    }
    Require $same "The copy of $Source could not be verified."
}

function Get-ItemSize([string]$Path) {
    $size = 0L
    foreach ($file in Get-ChildItem -LiteralPath $Path -Recurse -File -Force) { $size += $file.Length }
    return $size
}

# The world and settings go into data. With a server folder given, plugin files go into mods beside it.
function Save-Snapshot([string]$Source,[string]$Destination,[string]$Root) {
    $before = Get-SnapshotManifest $Source | ConvertTo-Json -Depth 100 -Compress
    $size = Get-ItemSize $Source
    $parts = @(if ($Root) { Get-ModParts $Root })
    foreach ($part in $parts) {
        # Refuses links before anything is measured or copied.
        Require (-not ((Get-Item -LiteralPath $part.Path -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) "Cannot copy file links: $($part.Path)"
        if (Test-Path -LiteralPath $part.Path -PathType Container) { $null = Get-SnapshotManifest $part.Path }
        $size += Get-ItemSize $part.Path
    }
    $drive = [IO.DriveInfo]::new([IO.Path]::GetPathRoot($Destination))
    Require ($drive.AvailableFreeSpace -gt ($size + 1GB)) 'Insufficient space for a verified backup.'
    $partial = "$Destination.partial"
    Require (-not (Test-Path -LiteralPath $Destination)) 'Snapshot already exists.'
    New-Item -ItemType Directory -Path $partial | Out-Null
    try {
        $copy = Join-Path $partial 'data'
        Copy-Item -LiteralPath $Source -Destination $copy -Recurse -Force
        foreach ($dir in @($copy,$Source)) {
            $after = Get-SnapshotManifest $dir | ConvertTo-Json -Depth 100 -Compress
            Require ($after -ceq $before) 'Snapshot verification failed.'
        }
        Set-Content -LiteralPath (Join-Path $partial 'manifest.json') -Value $before -Encoding UTF8
        # Recorded even without plugin files, so a restore knows what was there and for which framework.
        if ($Root -and (Test-Path -LiteralPath (Join-Path $Root 'game'))) {
            $mods = Join-Path $partial 'mods'
            New-Item -ItemType Directory -Path $mods | Out-Null
            foreach ($part in $parts) {
                $target = Join-Path $mods $part.Name
                $null = [IO.Directory]::CreateDirectory((Split-Path $target))
                Copy-Verified $part.Path $target
            }
            $framework = try { Get-PluginFramework (Join-Path $Root 'game') } catch { 'unknown' }
            Set-Content -LiteralPath (Join-Path $mods $SnapshotFramework) -Value $framework -Encoding ASCII
            Set-Content -LiteralPath (Join-Path $partial 'mods-manifest.json') -Value (Get-SnapshotManifest $mods | ConvertTo-Json -Depth 100 -Compress) -Encoding UTF8
        }
        [IO.Directory]::Move($partial,$Destination)
    } catch {
        # Only the folder made above. It holds copies and no links.
        if (Test-Path -LiteralPath $partial) { Remove-Item -LiteralPath $partial -Recurse -Force -ErrorAction SilentlyContinue }
        throw
    }
}

# Names of the plugin files and folders a backup holds, without the framework record.
function Get-SnapshotModNames([string]$Snapshot) {
    $mods = Join-Path $Snapshot 'mods'
    if (Test-Path -LiteralPath $mods) {
        Get-ChildItem -LiteralPath $mods -Force | Where-Object Name -NE $SnapshotFramework | Sort-Object Name | ForEach-Object Name
    }
}

# Plugin files in a backup are optional, but when present they must match their own list.
function Assert-SnapshotMods([string]$Snapshot) {
    $mods = Join-Path $Snapshot 'mods'
    $list = Join-Path $Snapshot 'mods-manifest.json'
    if (-not (Test-Path -LiteralPath $mods) -and -not (Test-Path -LiteralPath $list)) { return }
    Require ((Test-Path -LiteralPath $mods) -and (Test-Path -LiteralPath $list) -and
        (Test-ManifestMatch (Get-Content -Raw -LiteralPath $list).Trim() (Get-SnapshotManifest $mods))) 'Damaged plugin files in the backup.'
}

function Test-Snapshot([string]$Folder,[string]$Name) {
    Require ($Name -cmatch '\A[0-9]{8}-[0-9]{6}-[0-9]{3}\z') 'Use the timestamp shown by backup.'
    $snapshot = Join-Path $Folder $Name
    $data = Join-Path $snapshot 'data'
    $manifest = Join-Path $snapshot 'manifest.json'
    foreach ($path in @($Folder,$snapshot,$manifest,$data)) { Assert-Private $path }
    $expected = (Get-Content -Raw -LiteralPath $manifest).Trim()
    Require (Test-ManifestMatch $expected (Get-SnapshotManifest $data)) 'Damaged snapshot.'
    foreach ($name in @('mods','mods-manifest.json')) {
        if (Test-Path -LiteralPath (Join-Path $snapshot $name)) { Assert-Private (Join-Path $snapshot $name) }
    }
    Assert-SnapshotMods $snapshot
    $savedConfig = Join-Path $data 'cfg/server.cfg'
    Assert-Private $savedConfig
    Require ((Get-Content -Raw -LiteralPath $savedConfig) -cmatch '\Arcon\.password "[a-f0-9]{64}"\r?\n\z') 'Invalid snapshot configuration.'
    return $expected
}

# A plain rename. Move-Item can fall back to copying and deleting a folder that is in use.
function Move-Path([string]$From,[string]$To) {
    if (Test-Path -LiteralPath $From -PathType Container) { [IO.Directory]::Move($From,$To) } else { [IO.File]::Move($From,$To) }
}

# Each step moves what is there out of the way, then moves the replacement in. A failure undoes them all.
# While the marker exists the moves are unfinished. It goes once they are done or fully undone.
function Invoke-Swaps([object[]]$Swaps,[scriptblock]$Check,[string]$Marker) {
    $done = [Collections.Generic.Stack[object]]::new()
    try {
        foreach ($swap in $Swaps) {
            if (Test-Path -LiteralPath $swap.Live) {
                $null = [IO.Directory]::CreateDirectory((Split-Path $swap.Old))
                Move-Path $swap.Live $swap.Old
                $done.Push(@($swap.Old,$swap.Live))
            }
            if ($swap.Staged) {
                $null = [IO.Directory]::CreateDirectory((Split-Path $swap.Live))
                Move-Path $swap.Staged $swap.Live
                $done.Push(@($swap.Live,$swap.Staged))
            }
        }
        if ($Check) { & $Check }
    } catch {
        while ($done.Count) { $move = $done.Pop(); Move-Path $move[0] $move[1] }
        if ($Marker) { Remove-Item -LiteralPath $Marker -Force }
        throw
    }
    if ($Marker) { Remove-Item -LiteralPath $Marker -Force }
}

# What to tell the administrator when a restore was cut off, or nothing.
function Get-RestoreNotice([string]$Root) {
    $file = Join-Path $Root 'restore-pending.json'
    if (-not (Test-Path -LiteralPath $file)) { return }
    $lock = Join-Path $Root 'manager.lock'
    if (Test-Path -LiteralPath $lock) {
        try { [IO.File]::Open($lock,'Open','ReadWrite','None').Dispose() }
        catch [IO.IOException] { return 'Another management operation is running for this server.' }
    }
    $plan = Get-Content -LiteralPath $file -Raw | ConvertFrom-Json
    $lines = @("A restore of backup $($plan.Snapshot) was interrupted, so this server may be half restored. Nothing is lost.",
        "Your files from before it are in $(Join-Path $plan.Work 'previous') and $(Join-Path $plan.Work 'previous-mods'),",
        "and in the safety backup $($plan.Safety). To put them back, run restore undo and type its phrase.",
        'To do it by hand instead, move each of these to the place after the arrow, first moving aside anything already there:')
    foreach ($move in @($plan.Moves)) {
        if (Test-Path -LiteralPath $move.Old) { $lines += "  $($move.Old) -> $($move.Live)" }
    }
    $lines += "Then delete $file."
    return $lines -join [Environment]::NewLine
}

# Puts back what an unfinished restore moved. Nothing is deleted: what the restore had put in place is set aside
# beside the earlier files. Safe to run again after any interruption.
function Undo-Restore([string]$Root) {
    $file = Join-Path $Root 'restore-pending.json'
    $plan = Get-Content -LiteralPath $file -Raw | ConvertFrom-Json
    $base = [IO.Path]::GetFullPath($Root).TrimEnd('\') + '\'
    $inside = {
        param($Path)
        $full = if ($Path -is [string] -and $Path -and [IO.Path]::IsPathRooted($Path)) { [IO.Path]::GetFullPath($Path) }
        $full -and $full.StartsWith($base,[StringComparison]::OrdinalIgnoreCase) -and $full.Length -gt $base.Length
    }
    $moves = @($plan.Moves)
    Require ((& $inside $plan.Work) -and $moves.Count -gt 0 -and -not @($moves | Where-Object {
        -not ((& $inside $_.Live) -and (& $inside $_.Old)) })) 'The note about the unfinished restore cannot be read.'
    $aside = Join-Path $plan.Work 'undone'
    $number = 0
    for ($i = $moves.Count - 1; $i -ge 0; $i--) {
        $move = $moves[$i]
        $number++
        $made = $move.PSObject.Properties['Existed'] -and $move.Existed -is [bool] -and -not $move.Existed
        $back = Test-Path -LiteralPath $move.Old
        if (($back -or $made) -and (Test-Path -LiteralPath $move.Live)) {
            $null = [IO.Directory]::CreateDirectory($aside)
            Move-Path $move.Live (Join-Path $aside ('{0}-{1}' -f $number,(Split-Path $move.Live -Leaf)))
        }
        if ($back) {
            $null = [IO.Directory]::CreateDirectory((Split-Path $move.Live))
            Move-Path $move.Old $move.Live
        }
    }
    Remove-Item -LiteralPath $file -Force
    Write-Host "Your files from before restoring backup $($plan.Snapshot) are back. What the restore had put in place is set aside in $aside."
}

# Two SteamCMD runs in one folder disturb each other. The update check runs without the manager lock,
# so whoever uses SteamCMD waits its turn here.
function Use-SteamLock([string]$Steam,[scriptblock]$Use) {
    $held = $null
    for ($attempt=1; -not $held; $attempt++) {
        try { $held = [IO.File]::Open((Join-Path $Steam 'wildcat.lock'),'OpenOrCreate','ReadWrite','None') }
        catch [IO.IOException] { if ($attempt -ge 1800) { throw 'SteamCMD is busy. Try again.' }; [Threading.Thread]::Sleep(1000) }
    }
    try { & $Use } finally { $held.Dispose() }
}

# Reset-World swaps the world folder with two moves, noted here. A power cut between them leaves no
# world folder. Nothing is lost: the one from before the wipe is complete beside the new one.
function Get-WipeRecord([string]$Root) {
    $file = Join-Path $Root 'wipe-pending.json'
    if (-not (Test-Path -LiteralPath $file)) { return }
    try {
        $record = Get-Content -Raw -LiteralPath $file | ConvertFrom-Json
        if ($record.Identity -cnotmatch '\A[A-Za-z0-9][A-Za-z0-9_-]{0,31}\z' -or $record.Work -cnotmatch '\A[0-9a-f-]{36}\z') { return }
        $live = Join-Path $Root "game/server/$($record.Identity)"
        $old = Join-Path $Root "$($record.Work)/previous"
        if ((Test-Path -LiteralPath $live) -or -not (Test-Path -LiteralPath $old)) { return }
        return [pscustomobject]@{File=$file; Live=$live; Old=$old}
    } catch {}
}

function Get-WipeNotice([string]$Root) {
    if (-not (Get-WipeRecord $Root)) { return }
    $lock = Join-Path $Root 'manager.lock'
    if (Test-Path -LiteralPath $lock) {
        try { [IO.File]::Open($lock,'Open','ReadWrite','None').Dispose() }
        catch [IO.IOException] { return 'Another management operation is running for this server.' }
    }
    return 'A wipe was interrupted, so the world folder is missing. Nothing is lost. Run wipe to put back the world from before it.'
}

# Switch-Game moves the old installation into previous and then the new one into place. A power cut
# between the two leaves no game folder. Nothing is lost: the old one is complete in previous.
function Test-SwitchInterrupted([string]$Root) {
    return (-not (Test-Path -LiteralPath (Join-Path $Root 'game'))) -and (Test-Path -LiteralPath (Join-Path $Root 'previous/game'))
}

function Get-SwitchNotice([string]$Root) {
    if (-not (Test-SwitchInterrupted $Root)) { return }
    $lock = Join-Path $Root 'manager.lock'
    if (Test-Path -LiteralPath $lock) {
        try { [IO.File]::Open($lock,'Open','ReadWrite','None').Dispose() }
        catch [IO.IOException] { return 'Another management operation is running for this server.' }
    }
    return 'An update or rollback was interrupted, so the game folder is missing. Nothing is lost. Run rollback to put the installation from before it back.'
}

# What has to move so that the plugin files match the backup. An oxide or carbon folder the backup lacks is
# left alone; Harmony mods and extensions added since are set aside.
function Get-ModSwaps([string]$Root,[string]$Staged,[string]$Old) {
    $game = Join-Path $Root 'game'
    foreach ($name in @('oxide','carbon')) {
        $source = Join-Path $Staged $name
        if (-not (Test-Path -LiteralPath $source)) { continue }
        $live = Join-Path $game $name
        $names = @(foreach ($folder in @($source,$live)) {
            if (Test-Path -LiteralPath $folder) { Get-ChildItem -LiteralPath $folder -Force | ForEach-Object Name } }) | Sort-Object -Unique
        foreach ($child in $names) {
            # Program files are never written from a backup.
            if ($name -eq 'carbon' -and $child -in $CarbonProgramFolders) { continue }
            $from = Join-Path $source $child
            [pscustomobject]@{Live=(Join-Path $live $child); Staged=$(if (Test-Path -LiteralPath $from) { $from }); Old=(Join-Path $Old "$name/$child")}
        }
    }
    foreach ($name in @('HarmonyMods','HarmonyConfig')) {
        $source = Join-Path $Staged $name
        [pscustomobject]@{Live=(Join-Path $game $name); Staged=$(if (Test-Path -LiteralPath $source) { $source }); Old=(Join-Path $Old $name)}
    }
    # Extensions go beside Oxide when it is installed, and are set aside safely when it is not.
    $extensions = @{}
    foreach ($name in @('kept-extensions','extensions')) {
        $source = Join-Path $Staged $name
        if (Test-Path -LiteralPath $source) { foreach ($file in Get-ChildItem -LiteralPath $source -File -Force) { $extensions[$file.Name] = $file.FullName } }
    }
    $managed = Join-Path $game 'RustDedicated_Data/Managed'
    $oxide = (Test-Path -LiteralPath (Join-Path $managed 'Oxide.Rust.dll'))
    $target = if ($oxide) { $managed } else { Join-Path $Root 'kept-extensions' }
    $present = @(if ($oxide) { Get-AddedExtensions $Root }
        elseif (Test-Path -LiteralPath $target) { Get-ChildItem -LiteralPath $target -Filter 'Oxide.Ext.*.dll' -File })
    foreach ($file in $present) {
        if (-not $extensions.ContainsKey($file.Name)) { [pscustomobject]@{Live=$file.FullName; Staged=$null; Old=(Join-Path $Old "extensions/$($file.Name)")} }
    }
    foreach ($name in $extensions.Keys) {
        if ($name -notmatch '\AOxide\.Ext\.[\w.-]+\.dll\z') { continue }
        [pscustomobject]@{Live=(Join-Path $target $name); Staged=$extensions[$name]; Old=(Join-Path $Old "extensions/$name")}
    }
}

function Restore-Snapshot([string]$Live,[string]$Folder,[string]$Name,[string]$Identity,[string]$Root) {
    $expected = Test-Snapshot $Folder $Name
    $data = Join-Path (Join-Path $Folder $Name) 'data'
    $mods = Join-Path (Join-Path $Folder $Name) 'mods'
    $safety = Join-Path $Folder (Get-Date -Format 'yyyyMMdd-HHmmss-fff')
    Save-Snapshot $Live $safety $Root
    Write-Host "Safety snapshot $safety. Replace all files under $Live including admins and credentials with $Name."
    $withMods = $false
    $offer = $false
    $made = 'unknown'
    $installed = 'none'
    if ($Root -and (Test-Path -LiteralPath $mods)) {
        $offer = [bool](@(Get-SnapshotModNames (Join-Path $Folder $Name)).Count -or @(Get-ModParts $Root).Count)
        $record = Join-Path $mods $SnapshotFramework
        if (Test-Path -LiteralPath $record) { $made = "$(Get-Content -LiteralPath $record)".Trim() }
        try { $installed = Get-InstalledFramework (Join-Path $Root 'game') } catch { $installed = 'by hand' }
    }
    # Plugin files go only where the manager knows what would load them.
    $refusal = if ($installed -eq 'by hand') { 'A framework was added to this server by hand, so plugin files are not restored over it.' }
        elseif ($offer -and $installed -ne 'none' -and $made -in @('oxide','carbon') -and $made -ne $installed) {
            "This backup's plugin files were made with $made and this server runs $installed. To get them, run framework $made first, then restore again." }
    if ($offer -and $refusal) {
        Write-Warning $refusal
        Require ((Read-Host "Type RESTORE WORLD $Identity to restore the world and settings only") -ceq "RESTORE WORLD $Identity") 'Cancelled.'
    } elseif ($offer) {
        Write-Host 'This backup records the plugin files, settings and data of its time. Restoring them replaces the current ones.'
        Write-Host 'Harmony mods and extensions added since are set aside.'
        $answer = "$(Read-Host "Type RESTORE $Identity for everything, or RESTORE WORLD $Identity to keep the current plugins")"
        Require ($answer -ceq "RESTORE $Identity" -or $answer -ceq "RESTORE WORLD $Identity") 'Cancelled.'
        $withMods = $answer -ceq "RESTORE $Identity"
    } else {
        if ($Root -and -not (Test-Path -LiteralPath $mods)) { Write-Host 'This backup holds no plugin files. The current plugin folders stay as they are.' }
        Require ((Read-Host "Type RESTORE $Identity") -ceq "RESTORE $Identity") 'Cancelled.'
    }
    $work = Join-Path $Folder ([guid]::NewGuid().ToString())
    New-Item -ItemType Directory -Path $work | Out-Null
    $stage = Join-Path $work 'staged'
    $old = Join-Path $work 'previous'
    Copy-Item -LiteralPath $data -Destination $stage -Recurse -Force
    Require (Test-ManifestMatch $expected (Get-SnapshotManifest $stage)) 'Staging failed.'
    $swaps = @([pscustomobject]@{Live=$Live; Staged=$stage; Old=$old})
    if ($withMods) {
        $stagedMods = Join-Path $work 'staged-mods'
        Copy-Verified $mods $stagedMods
        $swaps += @(Get-ModSwaps $Root $stagedMods (Join-Path $work 'previous-mods'))
    }
    Require ($null -eq (Get-ServerProcess)) 'Server running.'
    $marker = $null
    if ($Root) {
        $marker = Join-Path $Root 'restore-pending.json'
        Write-JsonFile $marker ([ordered]@{Snapshot=$Name; Safety=$safety; Work=$work
            Moves=@($swaps | ForEach-Object { [ordered]@{Live=$_.Live; Old=$_.Old; Existed=(Test-Path -LiteralPath $_.Live)} })})
    }
    Invoke-Swaps $swaps { Require (Test-ManifestMatch $expected (Get-SnapshotManifest $Live)) 'Restoration could not be verified. Original data restored.' } $marker
    if ($withMods -and $installed -eq 'none') { Set-PreservedFramework (Join-Path $Root 'game') $made }
    Write-Host "Restored. Previous data retained in $work"
}

function Add-ServerAdmin([string]$Directory,[string]$Role,[string]$SteamId) {
    Require ($Role -cin @('ownerid','moderatorid')) 'Choose ownerid or moderatorid.'
    Require (Test-Steam64 $SteamId) 'Invalid Steam64 ID.'
    $users = Join-Path $Directory 'users.cfg'
    $exists = Test-Path -LiteralPath $users
    $text = ''
    $encoding = [Text.UTF8Encoding]::new($false,$true)
    if ($exists) {
        Assert-Private $users
        $text = $encoding.GetString([IO.File]::ReadAllBytes($users))
        foreach ($line in ($text.TrimStart([char]0xfeff) -split '\r?\n')) {
            if ($line -match ('^\s*(ownerid|moderatorid)\s+"?' + $SteamId + '"?(\s|$)')) {
                Require ($Matches[1] -eq $Role) 'Already assigned another role.'
                return
            }
        }
        if ($text.Length -and -not $text.EndsWith("`n")) { $text += "`r`n" }
    }
    $temp = Join-Path $Directory ([guid]::NewGuid().ToString())
    $text += $Role + ' ' + $SteamId + ' "" ""' + "`r`n"
    [IO.File]::WriteAllText($temp,$text,$encoding)
    if ($exists) { [IO.File]::Replace($temp,$users,($temp + '.previous')) }
    else { [IO.File]::Move($temp,$users) }
}

function New-IdentityBackup([string]$Root,[string]$Source,[string]$Name = (Get-Date -Format 'yyyyMMdd-HHmmss-fff')) {
    $folder = Join-Path $Root 'backups'
    if (-not (Test-Path -LiteralPath $folder)) { New-Item -ItemType Directory -Path $folder | Out-Null }
    $dest = Join-Path $folder $Name
    try {
        Assert-Private $folder
        Save-Snapshot $Source $dest $Root
        $settings = Join-Path $Root 'server-config.json'
        if (-not (Test-Path -LiteralPath $settings)) { $settings = Join-Path $Root 'uninstalled-server.json' }
        if (Test-Path -LiteralPath $settings) { Copy-Item -LiteralPath $settings -Destination (Join-Path $dest 'settings.json') }
    } catch {
        Send-Notice $Root 'backup-failed'
        throw
    }
    Write-Host "Verified private identity backup in $dest"
    $names = @(Get-SnapshotModNames $dest)
    if ($names.Count) { Write-Host "It includes plugin files, settings and data: $($names -join ', ')." }
    else { Write-Host 'This server has no plugin files, so the backup holds none.' }
}

# Runs only after a new backup, named by New, which is never removed. Damaged and unfinished copies are kept, as
# are backups dated after the new one: the clock was ahead, or they came from a computer that is.
# Another backup goes only when enough are newer by both the name and the file list's time: copying changes
# file times, and local time repeats or steps back.
function Remove-OldSnapshots([string]$Folder,[int]$Keep,[Parameter(Mandatory=$true)][string]$New) {
    if ($Keep -eq 0) { return }
    Require ($Keep -ge 3) 'Retention keeps at least three backups.'
    Assert-Private $Folder
    $made = (Get-Item -LiteralPath (Join-Path (Join-Path $Folder $New) 'manifest.json') -Force).LastWriteTimeUtc
    $sound = @(foreach ($item in (Get-ChildItem -LiteralPath $Folder -Directory | Sort-Object Name -Descending)) {
        if ($item.Name -match '\.partial\z') { Write-Warning "Unfinished backup kept: $($item.Name)" }
        if ($item.Name -cnotmatch '\A[0-9]{8}-[0-9]{6}-[0-9]{3}\z' -or $item.Name -ceq $New) { continue }
        try { $null = Test-Snapshot $Folder $item.Name }
        catch { Write-Warning "Backup $($item.Name) did not verify and was kept."; continue }
        $written = (Get-Item -LiteralPath (Join-Path $item.FullName 'manifest.json') -Force).LastWriteTimeUtc
        if ($item.Name -cgt $New -or $written -gt $made) { Write-Warning "Backup $($item.Name) is dated after the new one and was kept."; continue }
        [pscustomobject]@{Name=$item.Name; Path=$item.FullName; Written=$written}
    })
    $old = @(foreach ($backup in $sound) {
        # The new backup counts as one of those kept.
        $newer = 1 + @($sound | Where-Object { $_.Name -cgt $backup.Name -and $_.Written -gt $backup.Written }).Count
        if ($newer -ge $Keep) { $backup }
    })
    foreach ($backup in $old) {
        Remove-Item -LiteralPath $backup.Path -Recurse -Force
        Write-Host "Removed old backup $($backup.Name)"
    }
}

function Copy-Snapshot([string]$From,[string]$To,[string]$Expected) {
    Require (-not (Test-Path -LiteralPath $To)) 'That backup already exists at the destination.'
    $partial = "$To.partial"
    Require (-not (Test-Path -LiteralPath $partial)) "An earlier copy did not finish. Check and remove $partial, then try again."
    Assert-SnapshotMods $From
    New-Item -ItemType Directory -Path $partial -ErrorAction Stop | Out-Null
    Copy-Item -LiteralPath (Join-Path $From 'data') -Destination (Join-Path $partial 'data') -Recurse -Force
    foreach ($file in @('manifest.json','settings.json')) {
        $source = Join-Path $From $file
        if (Test-Path -LiteralPath $source) { Copy-Item -LiteralPath $source -Destination (Join-Path $partial $file) }
    }
    Require (Test-ManifestMatch $Expected (Get-SnapshotManifest (Join-Path $partial 'data'))) 'The copy could not be verified.'
    $mods = Join-Path $From 'mods'
    if (Test-Path -LiteralPath $mods) {
        Copy-Verified $mods (Join-Path $partial 'mods')
        Copy-Item -LiteralPath (Join-Path $From 'mods-manifest.json') -Destination (Join-Path $partial 'mods-manifest.json')
        Assert-SnapshotMods $partial
    }
    [IO.Directory]::Move($partial,$To)
}

function Export-Snapshot([string]$Root,[string]$Identity,[string]$Name,[string]$Destination) {
    $folder = Join-Path $Root 'backups'
    $expected = Test-Snapshot $folder $Name
    Require (-not [string]::IsNullOrWhiteSpace($Destination) -and
        (Test-Path -LiteralPath $Destination -PathType Container)) 'Choose an existing destination folder.'
    $target = Get-Item -LiteralPath $Destination -Force
    Require (-not ($target.Attributes -band [IO.FileAttributes]::ReparsePoint)) 'The destination cannot be a link.'
    $inside = [IO.Path]::GetFullPath($Root).TrimEnd('\','/') + [IO.Path]::DirectorySeparatorChar
    Require (-not ([IO.Path]::GetFullPath($target.FullName) + [IO.Path]::DirectorySeparatorChar).StartsWith(
        $inside,[StringComparison]::OrdinalIgnoreCase)) 'Choose a destination outside this installation.'
    Write-Warning 'The copy contains private credentials and player data. Removable drives may not restrict access.'
    Require ((Read-Host "Type EXPORT $Name") -ceq "EXPORT $Name") 'Cancelled.'
    $to = Join-Path $target.FullName "$Identity-$Name"
    Copy-Snapshot (Join-Path $folder $Name) $to $expected
    Write-Host "Verified export in $to"
}

function Import-Snapshot([string]$Root,[string]$Identity,[string]$Source) {
    Require (-not [string]::IsNullOrWhiteSpace($Source) -and
        (Test-Path -LiteralPath $Source -PathType Container)) 'Choose an exported backup folder.'
    $item = Get-Item -LiteralPath $Source -Force
    Require (-not ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) 'The source cannot be a link.'
    $named = $item.Name -cmatch ('\A' + [regex]::Escape($Identity) + '-[0-9]{8}-[0-9]{6}-[0-9]{3}\z')
    # A backup folder, for example from an uninstalled server, records its identity in its settings.
    $saved = Join-Path $item.FullName 'settings.json'
    if (-not $named -and $item.Name -cmatch '\A[0-9]{8}-[0-9]{6}-[0-9]{3}\z' -and (Test-Path -LiteralPath $saved)) {
        $data = Get-Content -Raw -LiteralPath $saved | ConvertFrom-Json
        $named = [bool]($data.PSObject.Properties['Identity'] -and [string]$data.Identity -ceq $Identity)
    }
    Require $named 'That export belongs to another server or was renamed.'
    # Named by import time so retention does not treat a recovered copy as the oldest.
    $name = Get-Date -Format 'yyyyMMdd-HHmmss-fff'
    $data = Join-Path $item.FullName 'data'
    $expected = (Get-Content -Raw -LiteralPath (Join-Path $item.FullName 'manifest.json')).Trim()
    Require (Test-ManifestMatch $expected (Get-SnapshotManifest $data)) 'Damaged export.'
    Require ((Get-Content -Raw -LiteralPath (Join-Path $data 'cfg/server.cfg')) -cmatch '\Arcon\.password "[a-f0-9]{64}"\r?\n\z') 'Invalid exported configuration.'
    $folder = Join-Path $Root 'backups'
    if (-not (Test-Path -LiteralPath $folder)) { New-Item -ItemType Directory -Path $folder | Out-Null }
    Assert-Private $folder
    Copy-Snapshot $item.FullName (Join-Path $folder $name) $expected
    # The copy keeps the export's file times; retention must count it as made now.
    (Get-Item -LiteralPath (Join-Path (Join-Path $folder $name) 'manifest.json') -Force).LastWriteTimeUtc = [datetime]::UtcNow
    Write-Host "Imported backup $name. Use restore to apply it."
    if (@(Get-SnapshotModNames (Join-Path $folder $name)).Count) {
        Write-Warning "It holds plugin files, which run with your Windows account's access. Restore them only from a source you trust."
    }
}

# Every installation is a folder directly under one base, so this list is complete.
# A reservation holds the identity and ports of a setup that has not finished.
function Get-Installations([string]$Base,[string]$Skip,[switch]$SkipDamaged) {
    foreach ($dir in Get-ChildItem -LiteralPath $Base -Directory -Force -ErrorAction SilentlyContinue) {
        # A server whose own damaged settings are being repaired is left out.
        if ($dir.FullName -eq $Skip) { continue }
        $file = Join-Path $dir.FullName 'server-config.json'
        $complete = Test-Path -LiteralPath $file
        if (-not $complete) { $file = Join-Path $dir.FullName 'reservation.json' }
        if (-not (Test-Path -LiteralPath $file)) { continue }
        $managed = (Test-Path -LiteralPath (Join-Path $dir.FullName 'management')) -or
            (Test-Path -LiteralPath (Join-Path $dir.FullName 'steamcmd'))
        try { $data = Get-Content -LiteralPath $file -Raw | ConvertFrom-Json }
        catch {
            if ($SkipDamaged) { Write-Warning "Cannot read the settings in $($dir.FullName), so its ports were not compared." }
            else { Require (-not $managed) "Cannot read the settings in $($dir.FullName). Repair them first." }
            continue
        }
        $names = if ($data -is [pscustomobject]) { @($data.PSObject.Properties | ForEach-Object Name) } else { @() }
        if (@('InstallRoot','Identity','GamePort','QueryPort','RconPort' | Where-Object { $_ -notin $names }).Count) {
            if ($SkipDamaged) { Write-Warning "Incomplete settings in $($dir.FullName), so its ports were not compared." }
            else { Require (-not $managed) "Incomplete settings in $($dir.FullName). Repair them first." }
            continue
        }
        [pscustomobject]@{
            Root=$dir.FullName; Identity=[string]$data.Identity; Complete=$complete
            Name=if ('Hostname' -in $names) { [string]$data.Hostname } else { '(setup unfinished)' }
            GamePort=[int]$data.GamePort; QueryPort=[int]$data.QueryPort; RconPort=[int]$data.RconPort
        }
    }
}

# Starting values from the memory Windows reports. A starting point, not a guarantee of performance.
function Get-RecommendedSettings([long]$MemoryBytes) {
    if ($MemoryBytes -lt 12GB) { return [pscustomobject]@{WorldSize='3000'; MaxPlayers='25'} }
    return [pscustomobject]@{WorldSize='3500'; MaxPlayers='50'}
}

# Held for the whole setup, so a second window cannot resume one that is still running.
function Open-SetupLock([string]$Root) {
    try { return [IO.File]::Open((Join-Path $Root 'setup.lock'),'OpenOrCreate','ReadWrite','None') }
    catch [IO.IOException] { throw 'Setup is already running for this folder in another window.' }
}

# A first setup that stopped part way can be finished when no world or settings exist yet.
function Get-PendingSetup([string]$Root) {
    $file = Join-Path $Root 'reservation.json'
    if ((Test-Path -LiteralPath (Join-Path $Root 'server-config.json')) -or -not (Test-Path -LiteralPath $file) -or
        (Test-Path -LiteralPath (Join-Path $Root 'game/server'))) { return }
    Assert-Private $Root
    Assert-Private $file
    $data = Get-Content -Raw -LiteralPath $file | ConvertFrom-Json
    if (-not $data.PSObject.Properties['Settings']) { return }
    Assert-Settings $data.Settings
    Require ($data.Settings.InstallRoot -eq $Root) 'The unfinished setup belongs to another folder.'
    return [pscustomobject]@{Config=$data.Settings; Owner=[string]$data.Owner}
}

function Assert-Isolated($Config,[object[]]$Installations) {
    $mine = @([int]$Config.GamePort,[int]$Config.QueryPort,[int]$Config.RconPort)
    foreach ($other in $Installations) {
        if (-not $other -or $other.Root -eq $Config.InstallRoot) { continue }
        Require ($other.Identity -ne $Config.Identity) "Save folder name already used by $($other.Root)"
        foreach ($port in @($other.GamePort,$other.QueryPort,$other.RconPort)) {
            Require ($port -notin $mine) "Port $port is reserved by $($other.Root)"
        }
    }
}

# Older setups gave every folder the same defaults, so starting refuses only a live clash.
function Assert-StartIsolated($Config,[object[]]$Installations) {
    $mine = @([int]$Config.GamePort,[int]$Config.QueryPort,[int]$Config.RconPort)
    $running = @(Get-CimInstance Win32_Process -Filter "Name='RustDedicated.exe'" | ForEach-Object ExecutablePath)
    foreach ($other in $Installations) {
        if (-not $other -or $other.Root -eq $Config.InstallRoot) { continue }
        if (-not @(@($other.GamePort,$other.QueryPort,$other.RconPort) | Where-Object { $_ -in $mine }).Count) { continue }
        Require ((Join-Path $other.Root 'game\RustDedicated.exe') -notin $running) "Stop the server in $($other.Root) first. It uses the same ports."
        Write-Warning "The server in $($other.Root) uses the same ports. Only one of them can run at a time."
    }
}

function Get-FreeDefaults([object[]]$Installations) {
    $others = @($Installations | Where-Object { $_ })
    $used = @($others | ForEach-Object { $_.GamePort; $_.QueryPort; $_.RconPort })
    $base = 28015
    while (@(@($base,($base+1),($base+2)) | Where-Object { $_ -in $used }).Count) { $base += 10 }
    $identity = 'rustserver'
    for ($n=2; $identity -in @($others | ForEach-Object Identity); $n++) { $identity = "rustserver$n" }
    return @{Identity=$identity; GamePort="$base"; RconPort="$($base+1)"; QueryPort="$($base+2)"}
}

function Show-Installations([object[]]$Installations) {
    $running = @(Get-CimInstance Win32_Process -Filter "Name='RustDedicated.exe'" | ForEach-Object ExecutablePath)
    foreach ($item in @($Installations | Where-Object { $_ })) {
        $state = if (Test-Path -LiteralPath (Join-Path $item.Root 'clone-unfinished.json')) { 'unfinished clone (uninstall removes it)' }
            elseif (-not $item.Complete) { 'setup unfinished' }
            elseif ((Join-Path $item.Root 'game\RustDedicated.exe') -in $running) { 'running' }
            elseif (Test-Path -LiteralPath (Get-SessionMarker $item.Root)) { 'stopped, save unverified' }
            else { 'stopped' }
        Write-Host "$($item.Name) | $($item.Identity) | $state | UDP $($item.GamePort), $($item.QueryPort) | $($item.Root)"
    }
}

function New-LocalConfig([string]$File) {
    $bytes = New-Object byte[] 32
    $rng = [Security.Cryptography.RandomNumberGenerator]::Create()
    try { $rng.GetBytes($bytes) } finally { $rng.Dispose() }
    $password = [BitConverter]::ToString($bytes).Replace('-','').ToLowerInvariant()
    $stream = [IO.File]::Open($File,'CreateNew','Write','None')
    try {
        $content = [Text.Encoding]::ASCII.GetBytes('rcon.password "' + $password + '"' + [Environment]::NewLine)
        $stream.Write($content,0,$content.Length)
    } finally { $stream.Dispose() }
}

# Scheduled tasks start without a launcher. The Process scope is ignored: it is what our own launcher set.
function Get-PolicyArgument {
    $chosen = @(Get-ExecutionPolicy -List | Where-Object { "$($_.Scope)" -ne 'Process' -and "$($_.ExecutionPolicy)" -ne 'Undefined' })
    if ($chosen.Count) { return '' }
    return '-ExecutionPolicy RemoteSigned '
}

# Accept either form, so a later policy change never strands an existing task.
function Get-KnownTaskArguments([string]$Tail) {
    "-NoProfile -NonInteractive $Tail"
    "-NoProfile -NonInteractive -ExecutionPolicy RemoteSigned $Tail"
}

# A scheduled task keeps the setting it was created with. Stop if a refusing policy was chosen since.
function Assert-TaskPolicy([string[]]$CommandLine = [Environment]::GetCommandLineArgs()) {
    if ($env:PSExecutionPolicyPreference -ne 'RemoteSigned' -or $CommandLine -notcontains '-NonInteractive') { return }
    $chosen = @(Get-ExecutionPolicy -List | Where-Object { "$($_.Scope)" -ne 'Process' -and "$($_.ExecutionPolicy)" -ne 'Undefined' })
    if (-not $chosen.Count) { return }
    Require ("$($chosen[0].ExecutionPolicy)" -notin @('Restricted','AllSigned')) 'A script policy now refuses these scripts. Remove this scheduled task.'
}

function Show-TaskPolicyWarning([string]$Arguments) {
    if ((Get-PolicyArgument) -and $Arguments -cnotmatch '-ExecutionPolicy ') {
        Write-Warning 'Windows will refuse to run this scheduled task. Remove it and create it again.'
    }
}

# A task may have been created by either PowerShell; accept both so it can still be managed.
function Get-KnownTaskPrograms {
    (Get-Process -Id $PID).Path
    if ($env:SystemRoot) { Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe' }
    if ($env:ProgramFiles) { Join-Path $env:ProgramFiles 'PowerShell\7\pwsh.exe' }
}

function Show-TaskProgramWarning([string]$Program) {
    if (-not (Test-Path -LiteralPath $Program)) {
        Write-Warning 'The PowerShell this task starts is no longer installed. Remove the task and create it again.'
    }
}

function Show-TaskPolicyNotice {
    if (Get-PolicyArgument) {
        Write-Host 'Windows has no script setting yet. The task allows these installer scripts for its own run only; no setting is changed.'
    }
}

# Raise this whenever the management scripts change, so an older package cannot replace a newer copy.
$ManagementRevision = 12
# The settings schema these scripts understand. A release that raises it ships windows/Migrate.ps1.
$ConfigSchema = 1

function Get-ManifestEntries($Node,[string]$Prefix) {
    # get_Keys, because a file named Keys would otherwise answer for the property.
    $table = $Node -is [Collections.IDictionary]
    $names = if ($table) { $Node.get_Keys() } else { $Node.PSObject.Properties | ForEach-Object Name }
    foreach ($name in $names) {
        $value = if ($table) { $Node[$name] } else { $Node.PSObject.Properties[$name].Value }
        if ($value -is [string]) { "$Prefix$name|$value" }
        else { "$Prefix$name/"; Get-ManifestEntries $value "$Prefix$name/" }
    }
}

# Windows PowerShell 5.1 and PowerShell 7 sort names and escape text differently.
function Test-ManifestMatch([string]$Expected,$Actual) {
    $left = [string[]]@(Get-ManifestEntries (ConvertFrom-Json $Expected) '')
    $right = [string[]]@(Get-ManifestEntries $Actual '')
    [Array]::Sort($left,[StringComparer]::Ordinal)
    [Array]::Sort($right,[StringComparer]::Ordinal)
    return ($left -join "`n") -ceq ($right -join "`n")
}
