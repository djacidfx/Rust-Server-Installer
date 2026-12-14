# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2026 WildCat Studio
# Settings editor with preview and history, presets, saved configurations, seeds, maps and wipe rotation.
# Only server settings are stored here. The RCON password stays in server.cfg and is never read or copied.

# Key, label, what it means, what is allowed. Numbers in the editor follow this order.
$SettingRows = @(
    'Hostname|Server name|The name players see in the server list.|Letters, numbers, spaces and . , ! ( ) - up to 80 characters'
    'Description|Description|A short welcome line shown with the server.|Letters, numbers, spaces and . , ! ( ) - up to 120 characters'
    'MaxPlayers|Maximum players|How many can be connected at once. More players need more memory and processor.|A number from 1 to 500'
    'Bind|Who can join|This PC only is safe for trying things out. Network lets other computers connect.|1 for this PC only, 2 for the network'
    'WorldSize|World size|How big the procedural map is. Changing it starts a new world.|A number from 1000 to 6000'
    'Seed|World seed|The number that decides the terrain. Changing it starts a new world.|A number from 1 to 2147483647'
    'BackupKeep|Backups kept|Older backups are deleted after a new one once there are more than this.|0 to keep all, or 3 to 999'
    'BackupBeforeStart|Backup before start|Makes a verified backup every time the server is started by the manager.|y or n'
    'GamePort|Game port|The UDP port players connect to.|A number from 1024 to 65535'
    'QueryPort|Server list port|The UDP port the server list asks.|A number from 1024 to 65535'
)
# A custom map link is changed with the map command, but it is previewed, recorded and saved like the rest.
$SettingKeys = @($SettingRows | ForEach-Object { ($_ -split '\|')[0] }) + 'MapUrl'
# A named configuration can be applied later without taking over ports.
$NamedKeys = @($SettingKeys | Where-Object { $_ -notin @('GamePort','QueryPort') })

function Get-SettingFields {
    foreach ($row in $SettingRows) {
        $part = $row -split '\|'
        [pscustomobject]@{Key=$part[0]; Label=$part[1]; Help=$part[2]; Allowed=$part[3]}
    }
}

function Get-SettingLabel([string]$Key) {
    if ($Key -eq 'MapUrl') { return 'World map' }
    return @(Get-SettingFields | Where-Object Key -EQ $Key)[0].Label
}

# A copy that can be changed freely, with every editable setting present.
function Copy-Settings($Config) {
    $copy = $Config | ConvertTo-Json -Depth 20 | ConvertFrom-Json
    foreach ($entry in @(@('MapUrl',''),@('BackupKeep',0),@('BackupBeforeStart',$false))) {
        if (-not $copy.PSObject.Properties[$entry[0]]) { $copy | Add-Member NoteProperty $entry[0] $entry[1] }
    }
    return $copy
}

function Format-Setting([string]$Key,$Value) {
    if ($Key -eq 'Bind') { if ($Value -eq '0.0.0.0') { return 'network' }; return 'this PC only' }
    if ($Key -eq 'BackupKeep' -and "$Value" -eq '0') { return 'all' }
    if ($Key -eq 'BackupBeforeStart') { if ($Value -eq $true) { return 'yes' }; return 'no' }
    if ($Key -eq 'MapUrl' -and -not $Value) { return 'procedural' }
    return "$Value"
}

function Format-World($Config) {
    if (Get-MapUrl $Config) { return "custom map $(Get-MapUrl $Config)" }
    return "seed $($Config.Seed), size $($Config.WorldSize)"
}

function Get-SettingChanges($Old,$New) {
    $before = Copy-Settings $Old
    $after = Copy-Settings $New
    foreach ($key in $SettingKeys) {
        if ("$($before.$key)" -cne "$($after.$key)") {
            [pscustomobject]@{Key=$key; Label=(Get-SettingLabel $key); Old=(Format-Setting $key $before.$key); New=(Format-Setting $key $after.$key)}
        }
    }
}

# Seed and size mean nothing while a custom map is in use.
function Test-WorldChange($Old,$New) {
    $was = Get-MapUrl $Old
    $now = Get-MapUrl $New
    if ($was -cne $now) { return $true }
    return (-not $now -and ("$($Old.Seed)" -ne "$($New.Seed)" -or "$($Old.WorldSize)" -ne "$($New.WorldSize)"))
}

# Saves are named after the map they belong to.
function Get-WorldSavePattern($Config) {
    $url = Get-MapUrl $Config
    if ($url) {
        $level = [Uri]::UnescapeDataString([IO.Path]::GetFileNameWithoutExtension(([Uri]$url).AbsolutePath))
        return '(?i)^' + [regex]::Escape($level) + '(\.[0-9]+)+\.sav(\.[0-9]+)?\z'
    }
    return '^proceduralmap\.' + $Config.WorldSize + '\.' + $Config.Seed + '\.[0-9]+\.sav(\.[0-9]+)?\z'
}

function Get-TimeStamp { return (Get-Date -Format 'yyyyMMdd-HHmmss-fff') }

function Get-StoreFolder([string]$Root,[string]$Name) {
    $folder = Join-Path $Root $Name
    if (-not (Test-Path -LiteralPath $folder)) { New-Item -ItemType Directory -Path $folder | Out-Null }
    Assert-Private $folder
    return $folder
}

function Read-StoreFile([string]$File) {
    Assert-Private $File
    return (Get-Content -LiteralPath $File -Raw | ConvertFrom-Json)
}

function Write-StoreFile([string]$File,$Value) {
    $temp = $File + '.' + [guid]::NewGuid().ToString()
    $Value | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath $temp -Encoding UTF8
    if (Test-Path -LiteralPath $File) {
        [IO.File]::Replace($temp,$File,"$temp.old")
        Remove-Item -LiteralPath "$temp.old" -Force
    } else { [IO.File]::Move($temp,$File) }
}

# Every settings change keeps what was there before it.
function Add-ConfigHistory([string]$Root,$Old,[string]$Change) {
    $folder = Get-StoreFolder $Root 'config-history'
    $file = Join-Path $folder ((Get-TimeStamp) + '.json')
    while (Test-Path -LiteralPath $file) { Start-Sleep -Milliseconds 2; $file = Join-Path $folder ((Get-TimeStamp) + '.json') }
    Write-StoreFile $file ([ordered]@{Saved=(Get-Date -Format 'yyyy-MM-dd HH:mm'); Change=$Change; Settings=$Old})
    Require ((Read-StoreFile $file).Settings.Identity -ceq $Old.Identity) 'The earlier settings could not be kept. Nothing was changed.'
}

# Newest first. A damaged entry is left in place and skipped.
function Get-ConfigHistory([string]$Root) {
    $folder = Join-Path $Root 'config-history'
    if (-not (Test-Path -LiteralPath $folder)) { return }
    foreach ($file in Get-ChildItem -LiteralPath $folder -File | Where-Object Name -CMatch '\A[0-9]{8}-[0-9]{6}-[0-9]{3}\.json\z' | Sort-Object Name -Descending) {
        try {
            $entry = Read-StoreFile $file.FullName
            $null = $entry.Settings.Identity
            [pscustomobject]@{Saved=[string]$entry.Saved; Change=[string]$entry.Change; Settings=$entry.Settings}
        } catch { Write-Warning "An earlier configuration cannot be read and was skipped: $($file.Name)" }
    }
}

# The one way settings are changed: stopped server, preview, confirmation, history, then an atomic swap.
function Publish-Settings([string]$Root,[string]$File,$Old,$New) {
    Require ($null -eq (Get-ServerProcess)) 'Stop the server first.'
    $changes = @(Get-SettingChanges $Old $New)
    if (-not $changes.Count) { Write-Host 'Nothing would change.'; return }
    Assert-Settings $New
    $ports = @($changes | Where-Object { $_.Key -in @('GamePort','QueryPort') })
    if ($ports.Count) {
        Assert-Isolated $New @(Get-Installations (Split-Path $Root))
        $busy = @(Get-NetUDPEndpoint | ForEach-Object LocalPort)
        foreach ($port in $ports) { Require ([int]$port.New -notin $busy) "UDP port $($port.New) is busy. Close what uses it or pick another." }
    }
    $world = Test-WorldChange $Old $New
    if ($world) { Assert-CleanStop $Root }
    Write-Host 'Preview of the changes:'
    foreach ($change in $changes) { Write-Host "  $($change.Label): $($change.Old) -> $($change.New)" }
    Write-Host 'They take effect the next time the server starts.'
    if (@($changes | Where-Object { $_.Key -eq 'Bind' -and $_.New -eq 'network' }).Count) {
        Write-Warning 'Other computers will be able to reach the game. Review your firewall rules first.'
    }
    if ($ports.Count) { Write-Warning 'Firewall rules and the join address that name the old port need changing too.' }
    if (@($changes | Where-Object Key -EQ 'BackupKeep').Count -and "$($New.BackupKeep)" -ne '0') {
        Write-Warning "After the next backup, only the newest $($New.BackupKeep) are kept."
    }
    $phrase = 'APPLY'
    if ($world) {
        Write-Warning "This changes the world: $(Format-World $Old) -> $(Format-World $New). Players will not see the current world."
        Write-Host 'A verified backup is made first. The current world save stays in the server folder.'
        if (Test-Path -LiteralPath (Join-Path $Root 'wipe.json')) {
            Write-Warning 'The saved wipe plan is for the current world and stops working. Use wipes to disable it and create it again.'
        }
        $phrase = "NEW WORLD $($Old.Identity)"
    }
    Require ("$(Read-Host "Type $phrase to apply")" -ceq $phrase) 'Cancelled. Nothing was changed.'
    if ($world) { New-IdentityBackup $Root (Join-Path $Root "game/server/$($Old.Identity)") }
    Require ($null -eq (Get-ServerProcess)) 'Stop the server first.'
    Add-ConfigHistory $Root $Old (@($changes | ForEach-Object Label) -join ', ')
    Write-StoreFile $File $New
    Write-Host 'Settings applied. To go back, open config and choose h for history.'
}

# Returns the value to store. Throws a plain explanation for anything else.
function ConvertTo-SettingValue($Field,[string]$Text) {
    $wrong = "That is not allowed here. Use: $($Field.Allowed)."
    switch ($Field.Key) {
        { $_ -in @('Hostname','Description') } {
            $limit = if ($Field.Key -eq 'Hostname') { 79 } else { 119 }
            Require ($Text -cmatch ('\A[\w][\w .,!()-]{0,' + $limit + '}\z')) $wrong
            return $Text
        }
        'Bind' {
            Require ($Text -in @('1','2')) $wrong
            if ($Text -eq '2') { return '0.0.0.0' }
            return '127.0.0.1'
        }
        'BackupBeforeStart' {
            Require ($Text -in @('y','yes','n','no')) $wrong
            return ($Text -in @('y','yes'))
        }
        'BackupKeep' {
            Require ($Text -cmatch '\A(0|[3-9]|[1-9][0-9]{1,2})\z') $wrong
            return [int]$Text
        }
        default {
            $range = @{MaxPlayers=@(1,500); WorldSize=@(1000,6000); Seed=@(1,2147483647); GamePort=@(1024,65535); QueryPort=@(1024,65535)}[$Field.Key]
            Require ($Text -cmatch '\A[1-9][0-9]{0,9}\z' -and [long]$Text -ge $range[0] -and [long]$Text -le $range[1]) $wrong
            return [int]$Text
        }
    }
}

function Get-MemoryBytes {
    try { return [long](Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory } catch { return 0L }
}

function Get-SettingDefaults([string]$Root) {
    $memory = Get-MemoryBytes
    if (-not $memory) { $memory = 8GB }
    $suggested = Get-RecommendedSettings $memory
    # Another server with damaged settings must not stop this one being edited.
    $others = @()
    try { $others = @(Get-Installations (Split-Path $Root) $Root) } catch { Write-Warning $_.Exception.Message }
    $free = Get-FreeDefaults $others
    return @{Hostname='My Rust Server'; Description='Welcome to our Rust server'; MaxPlayers=$suggested.MaxPlayers; Bind='1'
        WorldSize=$suggested.WorldSize; Seed='1337'; BackupKeep='0'; BackupBeforeStart='n'; GamePort=$free.GamePort; QueryPort=$free.QueryPort}
}

# Asks until the answer is allowed. Enter keeps the value.
function Read-SettingChange($Draft,$Field,[string]$Default) {
    Write-Host "$($Field.Label): $($Field.Help)"
    Write-Host "Allowed: $($Field.Allowed). Suggested default: $Default."
    while ($true) {
        $answer = "$(Read-Host "$($Field.Label) (now $(Format-Setting $Field.Key $Draft.($Field.Key))). New value, the word default, or Enter to keep")".Trim()
        if (-not $answer) { return }
        if ($answer -eq 'default') { $answer = $Default }
        try { $Draft.($Field.Key) = ConvertTo-SettingValue $Field $answer; return }
        catch { Write-Warning $_.Exception.Message }
    }
}

# The given settings laid over the current ones. Anything it does not hold stays.
function Merge-Settings($Current,$Saved,[string[]]$Keys) {
    $new = Copy-Settings $Current
    foreach ($key in $Keys) {
        if ($Saved.PSObject.Properties[$key]) { $new.$key = $Saved.$key }
    }
    return $new
}

function Show-ConfigHistory([string]$Root,[string]$File) {
    $current = Read-ServerConfig $File
    $entries = @(Get-ConfigHistory $Root | Select-Object -First 20)
    if (-not $entries.Count) { Write-Host 'No earlier configuration yet. One is kept every time settings are applied.'; return }
    Write-Host 'Earlier configurations, newest first. 1 undoes the last change.'
    for ($i=0; $i -lt $entries.Count; $i++) {
        Write-Host ('  [{0,2}] as it was before {1} changed: {2}' -f ($i+1),$entries[$i].Saved,$entries[$i].Change)
    }
    $pick = "$(Read-Host 'Number to restore, or Enter to go back')".Trim()
    if ($pick -notmatch '\A[1-9][0-9]?\z' -or [int]$pick -gt $entries.Count) { return }
    Publish-Settings $Root $File $current (Merge-Settings $current $entries[[int]$pick-1].Settings $SettingKeys)
}

function Open-ConfigEditor([string]$Root,[string]$File) {
    Require ($null -eq (Get-ServerProcess)) 'Stop the server first.'
    $fields = @(Get-SettingFields)
    $draft = Copy-Settings (Read-ServerConfig $File)
    while ($true) {
        $current = Read-ServerConfig $File
        Show-Screen 'SERVER SETTINGS'
        for ($i=0; $i -lt $fields.Count; $i++) {
            $key = $fields[$i].Key
            $mark = if ("$($draft.$key)" -cne "$($current.$key)") { '*' } else { ' ' }
            Write-Host ('{0}[{1,2}] {2,-20} {3}' -f $mark,($i+1),$fields[$i].Label,(Format-Setting $key $draft.$key))
        }
        Write-Host "      World map            $(Format-Setting 'MapUrl' (Get-MapUrl $draft)) (change with map)"
        $pending = @(Get-SettingChanges $current $draft).Count
        if ($pending) { Write-Host "* $pending change(s) not applied yet." }
        $pick = "$(Read-Host 'Number to change, s preview and apply, h history and undo, d discard changes, Enter leaves')".Trim()
        if (-not $pick) {
            if ($pending) { Write-Host 'Left without applying. Nothing was changed.' }
            return
        }
        try {
            if ($pick -eq 'd') { $draft = Copy-Settings $current }
            elseif ($pick -eq 's') { Publish-Settings $Root $File $current $draft; $draft = Copy-Settings (Read-ServerConfig $File) }
            elseif ($pick -eq 'h') {
                if ($pending) { Write-Host 'Apply or discard the waiting changes first.'; continue }
                Show-ConfigHistory $Root $File
                $draft = Copy-Settings (Read-ServerConfig $File)
            }
            elseif ($pick -match '\A[1-9][0-9]?\z' -and [int]$pick -le $fields.Count) {
                $field = $fields[[int]$pick-1]
                Read-SettingChange $draft $field (Get-SettingDefaults $Root)[$field.Key]
            }
        } catch { Write-Warning $_.Exception.Message }
    }
}

# Every backup also holds the settings of its time.
function Get-BackupSettings([string]$Root) {
    $folder = Join-Path $Root 'backups'
    if (-not (Test-Path -LiteralPath $folder)) { return }
    foreach ($backup in Get-ChildItem -LiteralPath $folder -Directory | Where-Object Name -CMatch '\A[0-9]{8}-[0-9]{6}-[0-9]{3}\z' | Sort-Object Name -Descending) {
        try {
            $settings = Read-StoreFile (Join-Path $backup.FullName 'settings.json')
            $null = $settings.Identity
            [pscustomobject]@{Saved="in backup $($backup.Name)"; Change=''; Settings=$settings}
        } catch {}
    }
}

# For a settings file that can no longer be read: put back a recorded one, keeping the damaged file.
function Repair-Settings([string]$Root,[string]$File) {
    Require ($null -eq (Get-ServerProcess)) 'Stop the server first.'
    $lock = [IO.File]::Open((Join-Path $Root 'manager.lock'),'OpenOrCreate','ReadWrite','None')
    try {
        Write-Warning 'The settings file of this server is missing or damaged.'
        $entries = @(@(Get-ConfigHistory $Root | Select-Object -First 10) + @(Get-BackupSettings $Root | Select-Object -First 10))
        Require ($entries.Count -gt 0) 'No earlier configuration or backup is recorded. Keep the folder and ask for help with a support report.'
        for ($i=0; $i -lt $entries.Count; $i++) {
            Write-Host ('  [{0,2}] {1}: {2}, {3}' -f ($i+1),$entries[$i].Saved,$entries[$i].Settings.Hostname,(Format-World $entries[$i].Settings))
        }
        $pick = "$(Read-Host 'Number to restore, or Enter to cancel')".Trim()
        Require ($pick -match '\A[1-9][0-9]?\z' -and [int]$pick -le $entries.Count) 'Cancelled.'
        $new = Copy-Settings $entries[[int]$pick-1].Settings
        $new.InstallRoot = $Root
        Assert-Settings $new
        Require (Test-Path -LiteralPath (Join-Path $Root "game/server/$($new.Identity)/cfg/server.cfg")) 'That configuration names a save folder this server does not have.'
        Assert-Isolated $new @(Get-Installations (Split-Path $Root) $Root)
        Require ("$(Read-Host "Type RESTORE SETTINGS $($new.Identity)")" -ceq "RESTORE SETTINGS $($new.Identity)") 'Cancelled. Nothing was changed.'
        if (Test-Path -LiteralPath $File) { [IO.File]::Copy($File,"$File.damaged-$(Get-TimeStamp)",$false) }
        Write-StoreFile $File $new
        Write-Host 'Settings restored. The damaged file was kept beside them.'
    } finally { $lock.Dispose() }
}

function Get-BuiltInPresets {
    [pscustomobject]@{Name='Friends'; MaxPlayers=10; WorldSize=3000; MemoryGB=8; Note='a few people, smallest download of memory'}
    [pscustomobject]@{Name='Community'; MaxPlayers=50; WorldSize=3500; MemoryGB=12; Note='a public server of ordinary size'}
    [pscustomobject]@{Name='Large'; MaxPlayers=100; WorldSize=4500; MemoryGB=24; Note='a busy server; needs a strong PC'}
}

function Test-StoreName([string]$Name) {
    return $Name -cmatch '\A[A-Za-z0-9]([A-Za-z0-9 _-]{0,38}[A-Za-z0-9_-])?\z' -and $Name -notmatch '\A(CON|PRN|AUX|NUL|COM[0-9]|LPT[0-9])\z'
}

function Get-NamedConfigurations([string]$Root) {
    $folder = Join-Path $Root 'saved-configs'
    if (-not (Test-Path -LiteralPath $folder)) { return }
    foreach ($file in Get-ChildItem -LiteralPath $folder -File | Where-Object Extension -EQ '.json' | Sort-Object Name) {
        if (Test-StoreName $file.BaseName) { [pscustomobject]@{Name=$file.BaseName; File=$file.FullName} }
    }
}

function Save-NamedConfiguration([string]$Root,$Config) {
    $name = "$(Read-Host 'Name for the current settings, for example Weekend')".Trim()
    if (-not $name) { return }
    Require (Test-StoreName $name) 'Use up to 40 letters, numbers, spaces, - or _.'
    $file = Join-Path (Get-StoreFolder $Root 'saved-configs') "$name.json"
    if (Test-Path -LiteralPath $file) {
        Require ("$(Read-Host "A configuration with that name exists. Type REPLACE $name")" -ceq "REPLACE $name") 'Cancelled.'
    }
    $source = Copy-Settings $Config
    $saved = [ordered]@{}
    foreach ($key in $NamedKeys) { $saved[$key] = $source.$key }
    Write-StoreFile $file $saved
    Write-Host "Saved as $name."
}

function Open-Presets([string]$Root,[string]$File) {
    while ($true) {
        $current = Read-ServerConfig $File
        $memory = Get-MemoryBytes
        $presets = @(Get-BuiltInPresets)
        $saved = @(Get-NamedConfigurations $Root)
        Show-Screen 'PRESETS AND SAVED CONFIGURATIONS'
        Write-Host "Now: $($current.MaxPlayers) players, $(Format-World $current)"
        Write-Host 'Ready-made starting points (players and world size only; a suggestion, not a performance promise):'
        for ($i=0; $i -lt $presets.Count; $i++) {
            $preset = $presets[$i]
            Write-Host ('  [{0,2}] {1,-10} {2} players, world {3}: {4}' -f ($i+1),$preset.Name,$preset.MaxPlayers,$preset.WorldSize,$preset.Note)
        }
        Write-Host 'Your saved configurations:'
        if (-not $saved.Count) { Write-Host '  none yet' }
        for ($i=0; $i -lt $saved.Count; $i++) { Write-Host ('  [{0,2}] {1}' -f ($presets.Count+$i+1),$saved[$i].Name) }
        $pick = "$(Read-Host 'Number to use, s save current settings, d delete a saved one, Enter leaves')".Trim()
        if (-not $pick) { return }
        try {
            if ($pick -eq 's') { Save-NamedConfiguration $Root $current }
            elseif ($pick -eq 'd') {
                $name = "$(Read-Host 'Name of the saved configuration to delete')".Trim()
                $found = @($saved | Where-Object Name -EQ $name)
                Require ($found.Count -eq 1) 'No saved configuration has that name.'
                Require ("$(Read-Host "Type DELETE $($found[0].Name)")" -ceq "DELETE $($found[0].Name)") 'Cancelled.'
                Remove-Item -LiteralPath $found[0].File -Force
                Write-Host 'Deleted.'
            }
            elseif ($pick -match '\A[1-9][0-9]{0,2}\z' -and [int]$pick -le ($presets.Count + $saved.Count)) {
                if ([int]$pick -le $presets.Count) {
                    $preset = $presets[[int]$pick-1]
                    if ($memory -and $memory -lt ($preset.MemoryGB - 1) * 1GB) {
                        Write-Warning "This preset is meant for a PC with $($preset.MemoryGB) GiB of memory or more. This one has less."
                    }
                    $new = Merge-Settings $current $preset @('MaxPlayers','WorldSize')
                    if (Get-MapUrl $current) { Write-Host 'A custom map is in use, so the world size has no effect until you return to a procedural map.' }
                } else {
                    $new = Merge-Settings $current (Read-StoreFile $saved[[int]$pick-$presets.Count-1].File) $NamedKeys
                }
                Publish-Settings $Root $File $current $new
            }
        } catch { Write-Warning $_.Exception.Message }
    }
}

function Get-SavedSeeds([string]$Root) {
    $file = Join-Path $Root 'saved-seeds.json'
    if (-not (Test-Path -LiteralPath $file)) { return }
    foreach ($entry in @((Read-StoreFile $file).Seeds)) { if ($entry) { $entry } }
}

function Save-SavedSeeds([string]$Root,[object[]]$Seeds) {
    Write-StoreFile (Join-Path $Root 'saved-seeds.json') ([ordered]@{Seeds=@($Seeds)})
}

# Asks for a seed and a size. Returns nothing when cancelled.
function Read-World($Current) {
    $fields = @(Get-SettingFields)
    $values = @{}
    foreach ($key in @('Seed','WorldSize')) {
        $field = @($fields | Where-Object Key -EQ $key)[0]
        $answer = "$(Read-Host "$($field.Label), $($field.Allowed). Enter for $($Current.$key)")".Trim()
        if (-not $answer) { $answer = "$($Current.$key)" }
        $values[$key] = ConvertTo-SettingValue $field $answer
    }
    return [pscustomobject]@{Seed=$values.Seed; WorldSize=$values.WorldSize}
}

function Open-Seeds([string]$Root,[string]$File) {
    while ($true) {
        $current = Read-ServerConfig $File
        $seeds = @(Get-SavedSeeds $Root)
        Show-Screen 'SAVED SEEDS'
        Write-Host "Now: $(Format-World $current)"
        if (-not $seeds.Count) { Write-Host '  No saved seeds yet.' }
        for ($i=0; $i -lt $seeds.Count; $i++) {
            Write-Host ('  [{0,2}] {1,-24} seed {2}, size {3}' -f ($i+1),$seeds[$i].Name,$seeds[$i].Seed,$seeds[$i].WorldSize)
        }
        $pick = "$(Read-Host 'Number to use, a save the current seed, n add another seed, d delete, Enter leaves')".Trim()
        if (-not $pick) { return }
        try {
            if ($pick -in @('a','n')) {
                $world = if ($pick -eq 'n') { Read-World $current } else { [pscustomobject]@{Seed=$current.Seed; WorldSize=$current.WorldSize} }
                $name = "$(Read-Host 'Name for this seed')".Trim()
                if (-not $name) { continue }
                Require (Test-StoreName $name) 'Use up to 40 letters, numbers, spaces, - or _.'
                Require (-not @($seeds | Where-Object { $_.Name -eq $name }).Count) 'A seed with that name is already saved.'
                Save-SavedSeeds $Root (@($seeds) + [pscustomobject]@{Name=$name; Seed=$world.Seed; WorldSize=$world.WorldSize})
                Write-Host "Saved $name."
            }
            elseif ($pick -eq 'd') {
                $number = "$(Read-Host 'Number to delete')".Trim()
                Require ($number -match '\A[1-9][0-9]{0,2}\z' -and [int]$number -le $seeds.Count) 'No seed has that number.'
                $gone = $seeds[[int]$number-1]
                Require ("$(Read-Host "Type DELETE $($gone.Name)")" -ceq "DELETE $($gone.Name)") 'Cancelled.'
                Save-SavedSeeds $Root @($seeds | Where-Object { $_.Name -cne $gone.Name })
            }
            elseif ($pick -match '\A[1-9][0-9]{0,2}\z' -and [int]$pick -le $seeds.Count) {
                $new = Merge-Settings $current $seeds[[int]$pick-1] @('Seed','WorldSize')
                if (Get-MapUrl $new) { $new.MapUrl = ''; Write-Host 'Using a seed returns to a procedural map.' }
                Publish-Settings $Root $File $current $new
            }
        } catch { Write-Warning $_.Exception.Message }
    }
}

# Worlds that have a save in this server folder, and whether each is the one that starts now.
function Get-MapInventory([string]$Live,$Config) {
    if (-not (Test-Path -LiteralPath $Live -PathType Container)) { return }
    $current = Get-WorldSavePattern $Config
    $worlds = [ordered]@{}
    foreach ($file in Get-ChildItem -LiteralPath $Live -File | Sort-Object Name) {
        if ($file.Name -cmatch '\Aproceduralmap\.([0-9]+)\.([0-9]+)\.[0-9]+\.sav(\.[0-9]+)?\z') { $name = "procedural seed $($Matches[2]), size $($Matches[1])" }
        elseif ($file.Name -match '\A(.+?)(\.[0-9]+)+\.sav(\.[0-9]+)?\z') { $name = "custom map $($Matches[1])" }
        else { continue }
        if (-not $worlds.Contains($name)) { $worlds[$name] = [pscustomobject]@{Name=$name; Changed=$file.LastWriteTime; Bytes=0L; Current=$false} }
        $world = $worlds[$name]
        $world.Bytes += $file.Length
        if ($file.LastWriteTime -gt $world.Changed) { $world.Changed = $file.LastWriteTime }
        if ($file.Name -cmatch $current) { $world.Current = $true }
    }
    foreach ($world in $worlds.Values) { $world }
}

function Get-Rotation([string]$Root) {
    $file = Join-Path $Root 'map-rotation.json'
    $rotation = [pscustomobject]@{Next=0; Entries=@()}
    if (Test-Path -LiteralPath $file) {
        $data = Read-StoreFile $file
        $rotation.Entries = @(@($data.Entries) | Where-Object { $_ })
        $rotation.Next = [int]$data.Next
        if ($rotation.Next -lt 0 -or $rotation.Next -ge @($rotation.Entries).Count) { $rotation.Next = 0 }
    }
    return $rotation
}

function Save-Rotation([string]$Root,$Rotation) {
    Write-StoreFile (Join-Path $Root 'map-rotation.json') ([ordered]@{Next=$Rotation.Next; Entries=@($Rotation.Entries)})
}

# The settings a rotation entry would give.
function Get-RotationSettings($Config,$Entry) {
    $new = Copy-Settings $Config
    if ($Entry.PSObject.Properties['MapUrl'] -and $Entry.MapUrl) { $new.MapUrl = [string]$Entry.MapUrl }
    else {
        $new.MapUrl = ''
        $new.Seed = $Entry.Seed
        $new.WorldSize = $Entry.WorldSize
    }
    Assert-Settings $new
    return $new
}

function Show-Rotation($Config,$Rotation) {
    $entries = @($Rotation.Entries)
    if (-not $entries.Count) { Write-Host 'Map rotation is off: a wipe keeps the same world settings.'; return }
    Write-Host 'Map rotation. Each map wipe moves to the next one; > is next.'
    for ($i=0; $i -lt $entries.Count; $i++) {
        $mark = if ($i -eq $Rotation.Next) { '>' } else { ' ' }
        Write-Host ('{0}[{1,2}] {2}' -f $mark,($i+1),(Format-World (Get-RotationSettings $Config $entries[$i])))
    }
}

function Edit-Rotation([string]$Root,$Config) {
    while ($true) {
        $rotation = Get-Rotation $Root
        $entries = @($rotation.Entries)
        Show-Rotation $Config $rotation
        $pick = "$(Read-Host 'a add the current world, n add a seed, m add a custom map link, r remove, x turn rotation off, Enter goes back')".Trim()
        if (-not $pick) { return }
        try {
            $added = $null
            if ($pick -eq 'a') {
                $added = if (Get-MapUrl $Config) { [pscustomobject]@{MapUrl=(Get-MapUrl $Config); Sha256=''} }
                    else { [pscustomobject]@{Seed=$Config.Seed; WorldSize=$Config.WorldSize} }
            }
            elseif ($pick -eq 'n') { $added = Read-World $Config }
            elseif ($pick -eq 'm') {
                $url = "$(Read-Host 'Direct https .map link')".Trim()
                if (-not $url) { continue }
                Assert-MapUrl $url
                $digest = Get-MapDigest $url $Root
                Write-Host "Map downloaded. SHA-256 $digest. A wipe is refused if the file behind the link changes."
                $added = [pscustomobject]@{MapUrl=$url; Sha256=$digest}
            }
            elseif ($pick -eq 'r') {
                $number = "$(Read-Host 'Number to remove')".Trim()
                Require ($number -match '\A[1-9][0-9]?\z' -and [int]$number -le $entries.Count) 'No entry has that number.'
                $index = [int]$number - 1
                $rotation.Entries = @(for ($i=0; $i -lt $entries.Count; $i++) { if ($i -ne $index) { $entries[$i] } })
                if ($index -lt $rotation.Next) { $rotation.Next-- }
                if ($rotation.Next -ge @($rotation.Entries).Count) { $rotation.Next = 0 }
                Save-Rotation $Root $rotation
            }
            elseif ($pick -eq 'x' -and $entries.Count) {
                Require ("$(Read-Host 'Type CLEAR ROTATION')" -ceq 'CLEAR ROTATION') 'Cancelled.'
                Save-Rotation $Root ([pscustomobject]@{Next=0; Entries=@()})
            }
            if ($added) {
                Require ($entries.Count -lt 20) 'A rotation holds at most 20 worlds.'
                $rotation.Entries = @($entries) + $added
                Save-Rotation $Root $rotation
            }
        } catch { Write-Warning $_.Exception.Message }
    }
}

function Open-Maps([string]$Root,[string]$File) {
    while ($true) {
        $current = Read-ServerConfig $File
        Show-Screen 'MAPS AND ROTATION'
        Write-Host "Starts now: $(Format-World $current)"
        Write-Host 'World saves in this server folder:'
        $worlds = @(Get-MapInventory (Join-Path $Root "game/server/$($current.Identity)") $current)
        if (-not $worlds.Count) { Write-Host '  none yet; the first start makes one' }
        foreach ($world in $worlds) {
            $mark = if ($world.Current) { '>' } else { ' ' }
            Write-Host ('{0} {1}, {2:0.0} MiB, last saved {3:yyyy-MM-dd HH:mm}' -f $mark,$world.Name,($world.Bytes/1MB),$world.Changed)
        }
        Write-Host "Saved seeds: $(@(Get-SavedSeeds $Root).Count) (open seeds). Custom map link: use map."
        Show-Rotation $current (Get-Rotation $Root)
        if ("$(Read-Host 'r edit the rotation, Enter leaves')".Trim() -ne 'r') { return }
        Edit-Rotation $Root $current
    }
}

# What the next wipe changes to, checked before anything is removed. Nothing for a blueprint wipe.
function Get-RotationStep([string]$Root,$Config,[string]$Kind) {
    if ($Kind -eq 'blueprints') { return }
    $rotation = Get-Rotation $Root
    $entries = @($rotation.Entries)
    if (-not $entries.Count) { return }
    $entry = $entries[$rotation.Next]
    $new = Get-RotationSettings $Config $entry
    $url = Get-MapUrl $new
    if ($url) {
        # A dead or changed link would leave a wiped server that cannot start.
        $digest = Get-MapDigest $url $Root
        $expected = if ($entry.PSObject.Properties['Sha256']) { [string]$entry.Sha256 } else { '' }
        Require (-not $expected -or $expected -ceq $digest) 'The next map in the rotation changed since it was added. Nothing was wiped. Review maps.'
    }
    $rotation.Next = ($rotation.Next + 1) % $entries.Count
    return [pscustomobject]@{Settings=$new; Rotation=$rotation}
}

# After a successful wipe: apply the next world and keep a matching wipe plan valid.
function Complete-RotationStep([string]$Root,$Config,$Step) {
    $planFile = Join-Path $Root 'wipe.json'
    $plan = $null
    if (Test-Path -LiteralPath $planFile) {
        try { $plan = Read-StoreFile $planFile; Assert-WipePlan $plan $Config } catch { $plan = $null }
    }
    if (@(Get-SettingChanges $Config $Step.Settings).Count) {
        Add-ConfigHistory $Root (Copy-Settings $Config) 'map rotation at wipe'
        Write-StoreFile (Join-Path $Root 'server-config.json') $Step.Settings
        if ($plan) {
            $plan.Seed = $Step.Settings.Seed
            $plan.WorldSize = $Step.Settings.WorldSize
            $plan | Add-Member NoteProperty Map (Get-MapUrl $Step.Settings) -Force
            Save-WipePlan $plan $planFile
        }
    }
    Save-Rotation $Root $Step.Rotation
    Write-Host "Map rotation: the next start loads $(Format-World $Step.Settings)."
}

function Invoke-Wipe($Config,[string]$Live,[string]$Root,[string]$Kind,[switch]$Scheduled) {
    $step = Get-RotationStep $Root $Config $Kind
    if ($step) {
        Write-Host "Map rotation: after this wipe the next world is $(Format-World $step.Settings)."
        Reset-World $Config $Live $Root $Kind -Scheduled:$Scheduled -NextWorld $step.Settings
        Complete-RotationStep $Root $Config $step
    } else { Reset-World $Config $Live $Root $Kind -Scheduled:$Scheduled }
}
