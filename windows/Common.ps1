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

function Test-Steam64([string]$Value) {
    return $Value -cmatch '\A[0-9]{17}\z' -and [long]$Value -ge 76561197960265729 -and [long]$Value -le 76561202255233023
}

function ValidPort([string]$Value) {
    return $Value -cmatch '\A[1-9][0-9]{3,4}\z' -and [int]$Value -ge 1024 -and [int]$Value -le 65535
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
    $parts = @('-batchmode','-nographics','-logfile',$Log,
        '+server.ip',$Config.Bind,'+app.port','1-','+server.saveinterval','60',
        '+server.description',$Config.Description,'+server.port',$Config.GamePort,'+server.queryport',$Config.QueryPort,
        '+server.level','Procedural Map','+server.seed',$Config.Seed,
        '+server.worldsize',$Config.WorldSize,'+server.maxplayers',$Config.MaxPlayers,
        '+server.hostname',$Config.Hostname,'+server.identity',$Config.Identity,
        '+rcon.ip','127.0.0.1','+rcon.port',$Config.RconPort,'+rcon.web','1')
    return (($parts | ForEach-Object { '"' + $_ + '"' }) -join ' ')
}

function Get-SnapshotManifest([string]$Directory) {
    $root = Get-Item -Force -LiteralPath $Directory
    Require ($root.PSIsContainer -and -not ($root.Attributes -band [IO.FileAttributes]::ReparsePoint)) 'Invalid backup directory.'
    $manifest = [ordered]@{}
    foreach ($entry in (Get-ChildItem -Force -LiteralPath $Directory | Sort-Object Name)) {
        Require (-not ($entry.Attributes -band [IO.FileAttributes]::ReparsePoint)) 'Cannot copy file links.'
        if ($entry.PSIsContainer) {
            $manifest[$entry.Name] = Get-SnapshotManifest $entry.FullName
        } else {
            $manifest[$entry.Name] = (Get-FileHash -LiteralPath $entry.FullName -Algorithm SHA256).Hash
        }
    }
    return $manifest
}

function Save-Snapshot([string]$Source,[string]$Destination) {
    $size = 0L
    $before = Get-SnapshotManifest $Source | ConvertTo-Json -Depth 100 -Compress
    foreach ($file in Get-ChildItem -LiteralPath $Source -Recurse -File -Force) { $size += $file.Length }
    $drive = [IO.DriveInfo]::new([IO.Path]::GetPathRoot($Destination))
    Require ($drive.AvailableFreeSpace -gt ($size + 1GB)) 'Insufficient space for a verified backup.'
    $partial = "$Destination.partial"
    Require (-not (Test-Path -LiteralPath $Destination)) 'Snapshot already exists.'
    New-Item -ItemType Directory -Path $partial | Out-Null
    $copy = Join-Path $partial 'data'
    Copy-Item -LiteralPath $Source -Destination $copy -Recurse -Force
    foreach ($dir in @($copy,$Source)) {
        $after = Get-SnapshotManifest $dir | ConvertTo-Json -Depth 100 -Compress
        Require ($after -ceq $before) 'Snapshot verification failed.'
    }
    Set-Content -LiteralPath (Join-Path $partial 'manifest.json') -Value $before -Encoding UTF8
    [IO.Directory]::Move($partial,$Destination)
}

function Test-Snapshot([string]$Folder,[string]$Name) {
    Require ($Name -cmatch '\A[0-9]{8}-[0-9]{6}-[0-9]{3}\z') 'Use the timestamp shown by backup.'
    $snapshot = Join-Path $Folder $Name
    $data = Join-Path $snapshot 'data'
    $manifest = Join-Path $snapshot 'manifest.json'
    foreach ($path in @($Folder,$snapshot,$manifest,$data)) { Assert-Private $path }
    $expected = (Get-Content -Raw -LiteralPath $manifest).Trim()
    Require ((Get-SnapshotManifest $data | ConvertTo-Json -Depth 100 -Compress) -ceq $expected) 'Damaged snapshot.'
    $savedConfig = Join-Path $data 'cfg/server.cfg'
    Assert-Private $savedConfig
    Require ((Get-Content -Raw -LiteralPath $savedConfig) -cmatch '\Arcon\.password "[a-f0-9]{64}"\r?\n\z') 'Invalid snapshot configuration.'
    return $expected
}

function Restore-Snapshot([string]$Live,[string]$Folder,[string]$Name,[string]$Identity) {
    $expected = Test-Snapshot $Folder $Name
    $data = Join-Path (Join-Path $Folder $Name) 'data'
    $safety = Join-Path $Folder (Get-Date -Format 'yyyyMMdd-HHmmss-fff')
    Save-Snapshot $Live $safety
    Write-Host "Safety snapshot $safety. Replace all files under $Live including admins and credentials with $Name."
    Require ((Read-Host "Type RESTORE $Identity") -ceq "RESTORE $Identity") 'Cancelled.'
    $work = Join-Path $Folder ([guid]::NewGuid().ToString())
    New-Item -ItemType Directory -Path $work | Out-Null
    $stage = Join-Path $work 'staged'
    $old = Join-Path $work 'previous'
    Copy-Item -LiteralPath $data -Destination $stage -Recurse -Force
    Require ((Get-SnapshotManifest $stage | ConvertTo-Json -Depth 100 -Compress) -ceq $expected) 'Staging failed.'
    Require ($null -eq (Get-ServerProcess)) 'Server running.'
    [IO.Directory]::Move($Live,$old)
    try {
        [IO.Directory]::Move($stage,$Live)
    } catch {
        [IO.Directory]::Move($old,$Live)
        throw
    }
    if ((Get-SnapshotManifest $Live | ConvertTo-Json -Depth 100 -Compress) -cne $expected) {
        [IO.Directory]::Move($Live,$stage)
        [IO.Directory]::Move($old,$Live)
        throw 'Restoration could not be verified. Original data restored.'
    }
    Write-Host "Restored. Previous data retained at $old"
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

function New-IdentityBackup([string]$Root,[string]$Source) {
    $folder = Join-Path $Root 'backups'
    if (-not (Test-Path -LiteralPath $folder)) { New-Item -ItemType Directory -Path $folder | Out-Null }
    Assert-Private $folder
    $dest = Join-Path $folder (Get-Date -Format 'yyyyMMdd-HHmmss-fff')
    Save-Snapshot $Source $dest
    Write-Host "Verified private identity backup in $dest"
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
