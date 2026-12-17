# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2023-2026 WildCat Studio
# Settings editor, history, presets, saved configurations, saved maps and map rotation.
# Command names, setting names, preset values and typed phrases match the Ubuntu manager.
# Only server settings are stored here. The RCON password stays in server.cfg and is never read or copied.

# Group, name typed at the command line, stored property, label, explanation. The editor numbers follow this order.
$SettingRows = @(
    'What players see|hostname|Hostname|Server name|Shown in the server list. Letters, digits, spaces and . , ! ( ) -'
    'What players see|description|Description|Description|Shown when a player looks at your server.'
    'What players see|website|Website|Website link|An https address shown with your server.'
    'What players see|headerimage|HeaderImage|Header image link|An https link to a .png or .jpg picture.'
    'Players and rules|maxplayers|MaxPlayers|Player limit|From 1 to 500. More players need more memory.'
    'Players and rules|gamemode|GameMode|Game mode|vanilla, softcore or hardcore.'
    'Players and rules|pve|Pve|PvE|true stops players from hurting each other. false is normal Rust.'
    'World|seed|Seed|Map seed|From 1 to 2147483647. A different number is a different map.'
    'World|worldsize|WorldSize|Map size|From 1000 to 6000. Bigger maps need more memory and disk space.'
    'Network|ip|Bind|Who can join|127.0.0.1 is this computer only. 0.0.0.0 allows other computers.'
    'Network|port|GamePort|Game port (UDP)|From 1024 to 65535. Firewall and router rules must match.'
    'Network|queryport|QueryPort|Server list port (UDP)|From 1024 to 65535. Firewall and router rules must match.'
    'Network|rcon|RconPort|Reserved local port|Kept for local administration. It is not opened to anyone.'
    'Backups|backupkeep|BackupKeep|Backups kept|0 keeps all, or 3 to 999. Older ones go after a new backup.'
    'Backups|backupbeforestart|BackupBeforeStart|Backup before start|true makes a verified backup at every managed start.'
    'Game rules|radiation|Radiation|Radiation|false turns radiation off everywhere. true is normal Rust.'
    'Game rules|stability|Stability|Building stability|false lets buildings stand without support. true is normal Rust.'
    'Game rules|decayscale|DecayScale|Decay speed|0 stops buildings decaying, 1 is normal Rust, up to 9.99.'
)
# What a saved configuration holds: nothing that ties it to one server or its network.
$PortableKeys = @('Hostname','Description','MaxPlayers','Seed','WorldSize','MapUrl') + @($GameOptions.get_Keys())
$RestorableKeys = $PortableKeys + @('Bind','GamePort','QueryPort','RconPort','BackupKeep','BackupBeforeStart')
# $null returns a game setting to the game's own default.
$Presets = [ordered]@{
    'small' = @('A few friends on a compact map', @{MaxPlayers=10; WorldSize=2500})
    'medium' = @('Up to 25 players', @{MaxPlayers=25; WorldSize=3000})
    'standard' = @('Up to 50 players, the usual starting point', @{MaxPlayers=50; WorldSize=3500})
    'large' = @('Up to 100 players on a big map. Needs much more memory', @{MaxPlayers=100; WorldSize=4250})
    'normal-rules' = @('Ordinary Rust rules', @{GameMode=$null; Pve=$null})
    'peaceful' = @('Players cannot hurt each other (PvE)', @{Pve='true'})
    'softcore' = @('Softcore game mode, gentler on death', @{GameMode='softcore'})
    'hardcore' = @('Hardcore game mode, fewer helps', @{GameMode='hardcore'})
}

function Get-SettingFields {
    foreach ($row in $SettingRows) {
        $part = $row -split '\|'
        [pscustomobject]@{Group=$part[0]; Name=$part[1]; Key=$part[2]; Label=$part[3]; Help=$part[4]}
    }
}

function Get-SettingLabel([string]$Key) {
    if ($Key -eq 'MapUrl') { return 'Custom map' }
    return @(Get-SettingFields | Where-Object Key -EQ $Key)[0].Label
}

# A setting's value, or $null when it is left to the default.
function Get-Setting($Config,[string]$Key) {
    $value = if ($Config -is [Collections.IDictionary]) { $Config[$Key] }
        elseif ($Config.PSObject.Properties[$Key]) { $Config.$Key }
    if ($null -eq $value -or "$value" -eq '') { return $null }
    return $value
}

function Set-Setting($Config,[string]$Key,$Value) {
    if ($null -eq $Value -and $GameOptions.Contains($Key)) { $Config.PSObject.Properties.Remove($Key); return }
    if ($null -eq $Value) { $Value = '' }
    $Config | Add-Member NoteProperty $Key $Value -Force
}

# A copy that can be changed freely, with every optional setting present.
function Copy-Settings($Config) {
    $copy = $Config | ConvertTo-Json -Depth 20 | ConvertFrom-Json
    foreach ($entry in @(@('MapUrl',''),@('BackupKeep',0),@('BackupBeforeStart',$false))) {
        if (-not $copy.PSObject.Properties[$entry[0]]) { $copy | Add-Member NoteProperty $entry[0] $entry[1] }
    }
    return $copy
}

function Format-Setting([string]$Key,$Value) {
    if ($null -eq $Value -or "$Value" -eq '') {
        if ($Key -eq 'MapUrl') { return 'none' }
        return 'game default'
    }
    if ($Key -eq 'BackupKeep' -and "$Value" -eq '0') { return 'all' }
    if ($Key -eq 'BackupBeforeStart') { if ($Value -eq $true) { return 'true' }; return 'false' }
    return "$Value"
}

function Format-World($Config) {
    if (Get-MapUrl $Config) { return "custom map $(Get-MapUrl $Config)" }
    return "procedural, seed $($Config.Seed), size $($Config.WorldSize)"
}

function Get-SettingChanges($Old,$New) {
    $before = Copy-Settings $Old
    $after = Copy-Settings $New
    foreach ($key in $RestorableKeys) {
        $was = Get-Setting $before $key
        $now = Get-Setting $after $key
        if ("$was" -cne "$now") {
            [pscustomobject]@{Key=$key; Label=(Get-SettingLabel $key); Old=(Format-Setting $key $was); New=(Format-Setting $key $now)}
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

function Get-MapStem([string]$Url) {
    return [Uri]::UnescapeDataString([IO.Path]::GetFileNameWithoutExtension(([Uri]$Url).AbsolutePath))
}

# A custom map saved under the procedural name would share, and lose, procedural worlds' saves on a wipe.
function Assert-OwnSaveName([string]$Url) {
    if (-not $Url) { return }
    Require ((Get-MapStem $Url) -notmatch '\Aproceduralmap(\.[0-9]+)*\z') 'A custom map file cannot be named proceduralmap, because its saves would be mistaken for procedural worlds. Use a link with another file name, or map procedural.'
}

# Names of the world save files of the map these settings describe.
function Get-WorldSavePattern($Config) {
    $url = Get-MapUrl $Config
    if ($url) {
        Assert-OwnSaveName $url
        return '(?i)^' + [regex]::Escape((Get-MapStem $url)) + '(\.[0-9]+)+\.sav(\.[0-9]+)?\z'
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

# Written before the settings are, so no applied change is ever missing from the history.
function Add-ConfigHistory([string]$Root,$Before,$After,[string]$Reason) {
    $folder = Get-StoreFolder $Root 'config-history'
    $name = Get-TimeStamp
    # Sorts in the order the changes were made, even after the clock has been set back.
    $latest = Get-ChildItem -LiteralPath $folder -File | Where-Object Name -CMatch '\A[0-9]{8}-[0-9]{6}-[0-9]{3}\.json\z' | ForEach-Object BaseName | Sort-Object | Select-Object -Last 1
    if ($latest -and [string]::CompareOrdinal($name,$latest) -le 0) {
        $next = ([long]($latest -replace '-','') + 1).ToString('D17')
        $name = '{0}-{1}-{2}' -f $next.Substring(0,8),$next.Substring(8,6),$next.Substring(14)
    }
    $file = Join-Path $folder ($name + '.json')
    Write-StoreFile $file ([ordered]@{format=1; time=(Get-Date -Format 'yyyy-MM-dd HH:mm:ss'); reason=$Reason; before=$Before; after=$After})
    Require ((Read-StoreFile $file).before.Identity -ceq $Before.Identity) 'The earlier settings could not be kept. Nothing was changed.'
}

# Newest first. Anything unreadable is left alone and not listed.
function Get-ConfigHistory([string]$Root) {
    $folder = Join-Path $Root 'config-history'
    if (-not (Test-Path -LiteralPath $folder)) { return }
    foreach ($file in Get-ChildItem -LiteralPath $folder -File | Where-Object Name -CMatch '\A[0-9]{8}-[0-9]{6}-[0-9]{3}\.json\z' | Sort-Object Name -Descending) {
        try {
            $entry = Read-StoreFile $file.FullName
            $null = $entry.before.Identity
            $null = $entry.after.Identity
            [pscustomobject]@{Id=$file.BaseName; Time=[string]$entry.time; Reason=[string]$entry.reason; Before=$entry.before; After=$entry.after}
        } catch { Write-Warning "A recorded change cannot be read and was skipped: $($file.Name)" }
    }
}

function Show-ConfigHistory([string]$Root) {
    $entries = @(Get-ConfigHistory $Root)
    if (-not $entries.Count) { Write-Host 'No recorded changes yet.'; return }
    foreach ($entry in @($entries | Select-Object -First 30)) {
        Write-Host "$($entry.Id)  $($entry.Time)  $($entry.Reason)"
        foreach ($change in @(Get-SettingChanges $entry.Before $entry.After)) { Write-Host "  $($change.Label): $($change.Old) -> $($change.New)" }
    }
    if ($entries.Count -gt 30) { Write-Host "$($entries.Count - 30) older changes are kept in $(Join-Path $Root 'config-history')." }
}

function Get-MemoryBytes {
    try { return [long](Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory } catch { return 0L }
}

function Show-MemoryWarning($Config) {
    $memory = Get-MemoryBytes
    if ($memory -and $memory -lt 12GB -and ([int]$Config.WorldSize -gt 3000 -or [int]$Config.MaxPlayers -gt 25)) {
        Write-Warning ('This computer has {0:0.0} GiB of memory, which may be too little for this map size or player limit.' -f ($memory/1GB))
    }
}

# Keeps a wipe plan that was valid before a change valid after it.
function Update-WipePlan([string]$Root,$Old,$New) {
    $file = Join-Path $Root 'wipe.json'
    if (-not (Test-Path -LiteralPath $file)) { return }
    if ("$($Old.Seed)" -eq "$($New.Seed)" -and "$($Old.WorldSize)" -eq "$($New.WorldSize)" -and (Get-MapUrl $Old) -ceq (Get-MapUrl $New)) { return }
    try { $plan = Read-StoreFile $file; Assert-WipePlan $plan $Old } catch { return }
    $plan.Seed = $New.Seed
    $plan.WorldSize = $New.WorldSize
    $plan | Add-Member NoteProperty Map (Get-MapUrl $New) -Force
    Save-WipePlan $plan $file
}

# The one way settings are changed: stopped server, preview, typed phrase, history, then an atomic swap.
function Publish-Settings([string]$Root,[string]$File,$Old,$New,[string]$Reason,[string]$Phrase) {
    $changes = @(Get-SettingChanges $Old $New)
    if (-not $changes.Count) { Write-Host 'Nothing to change.'; return }
    Require ($null -eq (Get-ServerProcess)) 'Stop the server first.'
    Assert-Settings $New
    # A map already in use, set up by an earlier version, does not block other changes.
    if ((Get-MapUrl $Old) -cne (Get-MapUrl $New)) { Assert-OwnSaveName (Get-MapUrl $New) }
    $ports = @($changes | Where-Object { $_.Key -in @('GamePort','QueryPort','RconPort') })
    if ($ports.Count) {
        Assert-Isolated $New @(Get-Installations (Split-Path $Root))
        $busy = @(Get-NetUDPEndpoint | ForEach-Object LocalPort)
        foreach ($port in @($ports | Where-Object Key -NE 'RconPort')) {
            Require ([int]$port.New -notin $busy) "UDP port $($port.New) is busy. Close what uses it or pick another."
        }
    }
    $world = Test-WorldChange $Old $New
    if ($world) { Assert-CleanStop $Root }
    Write-Host 'Changes:'
    foreach ($change in $changes) { Write-Host "  $($change.Label): $($change.Old) -> $($change.New)" }
    Write-Host 'They take effect the next time the server starts.'
    Show-MemoryWarning $New
    if (@($changes | Where-Object { $_.Key -in @('Bind','GamePort','QueryPort','RconPort') }).Count) {
        Write-Host 'The network settings change. Check firewall and router rules with network.'
    }
    if (@($changes | Where-Object Key -EQ 'BackupKeep').Count -and "$($New.BackupKeep)" -ne '0') {
        Write-Warning "After the next backup, only the newest $($New.BackupKeep) are kept."
    }
    $word = 'APPLY'
    if ($world) {
        Write-Host 'A different map or size starts a new world. The current saves are kept and a checked backup is made first.'
        $word = 'NEW WORLD'
    }
    if ($Phrase) { $word = $Phrase }
    Require ("$(Read-Host "Type $word $($Old.Identity)")" -ceq "$word $($Old.Identity)") 'Cancelled. Nothing was changed.'
    Require ($null -eq (Get-ServerProcess)) 'Stop the server first.'
    if ($world) { New-IdentityBackup $Root (Join-Path $Root "game/server/$($Old.Identity)") }
    Add-ConfigHistory $Root $Old $New $Reason
    Disable-CrashWatch $Root
    Write-StoreFile $File $New
    # A custom map server can change its unused seed or size. The approval still covers the same world.
    if (-not $world) { Update-WipePlan $Root $Old $New }
    elseif (Test-Path -LiteralPath (Join-Path $Root 'wipe.json')) { Write-Warning 'The wipe schedule was approved for the old map. Set it up again with wipes.' }
    Write-Host 'Saved. To undo: config history, then config restore ID.'
}

# Returns the value to store. Throws a plain explanation for anything else.
function ConvertTo-SettingValue($Field,[string]$Text) {
    $wrong = "Not a valid value for $($Field.Label.ToLowerInvariant()): $($Field.Help)"
    switch ($Field.Key) {
        { $_ -in @('Hostname','Description') } {
            $limit = if ($Field.Key -eq 'Hostname') { 79 } else { 119 }
            Require ($Text -cmatch ('\A[\w][\w .,!()-]{0,' + $limit + '}\z')) $wrong
            return $Text
        }
        { $GameOptions.Contains($_) } {
            Require (Test-GameOption $Field.Key $Text) $wrong
            return $Text
        }
        'Bind' {
            Require ($Text -in @('127.0.0.1','0.0.0.0')) $wrong
            return $Text
        }
        'BackupBeforeStart' {
            Require ($Text -in @('true','false','yes','no','y','n')) $wrong
            return ($Text -in @('true','yes','y'))
        }
        'BackupKeep' {
            Require ($Text -cmatch '\A(0|[3-9]|[1-9][0-9]{1,2})\z') $wrong
            return [int]$Text
        }
        default {
            $range = @{MaxPlayers=@(1,500); WorldSize=@(1000,6000); Seed=@(1,2147483647); GamePort=@(1024,65535)
                QueryPort=@(1024,65535); RconPort=@(1024,65535)}[$Field.Key]
            Require ($Text -cmatch '\A[1-9][0-9]{0,9}\z' -and [long]$Text -ge $range[0] -and [long]$Text -le $range[1]) $wrong
            return [int]$Text
        }
    }
}

function Get-SettingDefault([string]$Key) {
    return @{Hostname='My Rust Server'; Description='Welcome to our Rust server'; MaxPlayers='50'; Bind='127.0.0.1'
        WorldSize='3500'; Seed='1337'; BackupKeep='0'; BackupBeforeStart='false'}[$Key]
}

# One setting changed on a copy. $null as the text means the default.
function Get-ChangedSettings($Config,[string]$Name,$Text) {
    $fields = @(Get-SettingFields)
    $found = @($fields | Where-Object Name -EQ $Name)
    Require ($found.Count -eq 1) "Settings that can be changed: $(@($fields | ForEach-Object Name) -join ', ')"
    $field = $found[0]
    $new = Copy-Settings $Config
    if ($null -eq $Text) {
        if ($GameOptions.Contains($field.Key)) { Set-Setting $new $field.Key $null; return $new }
        $Text = Get-SettingDefault $field.Key
        Require ($null -ne $Text) 'A port has no single default. Type the number you want.'
    }
    Set-Setting $new $field.Key (ConvertTo-SettingValue $field $Text)
    return $new
}

function Show-Config($Config,$Changed) {
    if (-not $Changed) { $Changed = $Config }
    $fields = @(Get-SettingFields)
    $group = ''
    for ($i=0; $i -lt $fields.Count; $i++) {
        $field = $fields[$i]
        if ($field.Group -cne $group) { $group = $field.Group; Write-Host $group }
        $value = Get-Setting $Changed $field.Key
        $mark = if ("$(Get-Setting $Config $field.Key)" -cne "$value") { '  (changed, not saved yet)' } else { '' }
        Write-Host ('  [{0,2}] {1}: {2}{3}' -f ($i+1),$field.Label,(Format-Setting $field.Key $value),$mark)
    }
    Write-Host "Fixed after installation: save folder $($Config.Identity), build $($Config.Branch)."
    if (Get-MapUrl $Changed) { Write-Host 'A custom map is in use, so seed and size have no effect. See map.' }
}

# The settings whose group, name, label or explanation hold every word typed.
function Search-Settings([string]$Term) {
    $words = @(($Term -replace '[^\x20-\x7e]','').ToLowerInvariant() -split '\s+' | Where-Object { $_ })
    $fields = @(Get-SettingFields)
    $found = 0
    for ($i = 0; $i -lt $fields.Count -and $words.Count; $i++) {
        $text = ($fields[$i].Group,$fields[$i].Name,$fields[$i].Label,$fields[$i].Help -join ' ').ToLowerInvariant()
        if (@($words | Where-Object { -not $text.Contains($_) }).Count) { continue }
        $found++
        Write-Host ('  [{0,2}] {1} ({2}): {3}' -f ($i+1),$fields[$i].Label,$fields[$i].Group,$fields[$i].Help)
    }
    if (-not $found) { Write-Host 'Nothing matches. Try one word, such as port, map, players or backup.' }
}

function Edit-OneSetting($Draft,[int]$Number) {
    $field = @(Get-SettingFields)[$Number-1]
    Write-Host "$($field.Label). $($field.Help)"
    $default = Get-SettingDefault $field.Key
    if ($GameOptions.Contains($field.Key)) { $default = 'game default' }
    elseif ($null -eq $default) { $default = 'no single default' }
    Write-Host "Now: $(Format-Setting $field.Key (Get-Setting $Draft $field.Key)). Default: $default."
    while ($true) {
        $answer = "$(Read-Host 'New value, - for the default, or Enter to keep')".Trim()
        if (-not $answer) { return $Draft }
        $text = $answer
        if ($answer -in @('-','default')) { $text = $null }
        try { return (Get-ChangedSettings $Draft $field.Name $text) }
        catch { Write-Warning $_.Exception.Message }
    }
}

function Open-ConfigEditor([string]$Root,[string]$File) {
    $count = @(Get-SettingFields).Count
    $draft = Copy-Settings (Read-ServerConfig $File)
    Show-Screen 'SERVER SETTINGS'
    if (Get-ServerProcess) { Write-Host 'You can look and try values now. To save them, stop the server first.' }
    $listed = $true
    while ($true) {
        $current = Read-ServerConfig $File
        if ($listed) { Show-Config $current $draft }
        $listed = $true
        $pick = "$(Read-Host 'Number to change, / word to search, h history, u undo to an earlier one, s save as a named configuration, l load one, or Enter when done')".Trim()
        if (-not $pick) { break }
        try {
            if ($pick.StartsWith('/')) { Search-Settings $pick.Substring(1); $listed = $false; continue }
            if ($pick -match '\A[1-9][0-9]?\z' -and [int]$pick -le $count) { $draft = Edit-OneSetting $draft ([int]$pick) }
            elseif ($pick -eq 'h') { Show-ConfigHistory $Root }
            elseif ($pick -eq 's') { Save-NamedConfiguration $Root $current "$(Read-Host 'Name for the settings now saved (lowercase letters, digits, hyphens)')".Trim() }
            elseif ($pick -in @('u','l')) {
                if (@(Get-SettingChanges $current $draft).Count) { Write-Host 'Save or give up your changes first (Enter).'; continue }
                if ($pick -eq 'u') { Restore-Configuration $Root $File '' }
                else {
                    Show-NamedConfigurations $Root
                    $name = "$(Read-Host 'Name to load, or Enter to cancel')".Trim()
                    if ($name) { Import-NamedConfiguration $Root $File $name }
                }
                return
            }
        } catch { Write-Warning $_.Exception.Message }
    }
    $current = Read-ServerConfig $File
    if (@(Get-SettingChanges $current $draft).Count) { Publish-Settings $Root $File $current $draft 'settings editor' }
}

function Restore-Configuration([string]$Root,[string]$File,[string]$Id) {
    if (-not $Id) {
        Show-ConfigHistory $Root
        if (-not @(Get-ConfigHistory $Root).Count) { return }
        $Id = "$(Read-Host 'ID of the change to undo (brings back the settings from before it), or Enter to cancel')".Trim()
        if (-not $Id) { return }
    }
    $entry = @(Get-ConfigHistory $Root | Where-Object Id -CEQ $Id)
    Require ($entry.Count -eq 1) 'No recorded change with that ID. See config history.'
    $current = Read-ServerConfig $File
    $new = Copy-Settings $current
    foreach ($key in @('MapUrl') + @($GameOptions.get_Keys())) { Set-Setting $new $key $null }
    foreach ($key in $RestorableKeys) {
        if ($entry[0].Before.PSObject.Properties[$key]) { Set-Setting $new $key $entry[0].Before.$key }
    }
    Write-Host "Brings back the settings from before change $Id."
    Assert-MapUnchanged $Root $current $new
    Publish-Settings $Root $File $current $new 'restored an earlier configuration'
}

# Saved copies of this server's settings, newest first. A backup can be imported from anywhere, so it
# decides neither the build, the retention count nor anything outside the listed settings.
function Get-EarlierSettings([string]$Root) {
    foreach ($entry in @(Get-ConfigHistory $Root)) { [pscustomobject]@{Source="change $($entry.Id)"; FromBackup=$false; Settings=$entry.After} }
    $folder = Join-Path $Root 'backups'
    if (-not (Test-Path -LiteralPath $folder)) { return }
    foreach ($backup in Get-ChildItem -LiteralPath $folder -Directory | Where-Object Name -CMatch '\A[0-9]{8}-[0-9]{6}-[0-9]{3}\z' | Sort-Object Name -Descending) {
        try {
            $found = Read-StoreFile (Join-Path $backup.FullName 'settings.json')
            $settings = [pscustomobject]@{}
            foreach ($key in @('Identity','BackupBeforeStart') + $RestorableKeys) {
                if ($key -ne 'BackupKeep' -and $found.PSObject.Properties[$key]) { $settings | Add-Member NoteProperty $key $found.$key -Force }
            }
            $settings | Add-Member NoteProperty Branch 'stable' -Force
            [pscustomobject]@{Source="backup $($backup.Name)"; FromBackup=$true; Settings=$settings}
        } catch {}
    }
}

# For a settings file that can no longer be read: put back the newest usable copy.
function Repair-Settings([string]$Root,[string]$File) {
    Require ($null -eq (Get-ServerProcess)) 'Stop the server first.'
    $lock = [IO.File]::Open((Join-Path $Root 'manager.lock'),'OpenOrCreate','ReadWrite','None')
    try {
        # As on every other locked path: scripts that changed while this loaded are not used.
        if (Get-Command Assert-UpdateGeneration -ErrorAction Ignore) { Assert-UpdateGeneration }
        # Another server with damaged settings must not stop this one from being repaired.
        $others = @(Get-Installations (Split-Path $Root) $Root -SkipDamaged)
        $source = $null
        foreach ($copy in @(Get-EarlierSettings $Root)) {
            try {
                $new = Copy-Settings $copy.Settings
                $new | Add-Member NoteProperty InstallRoot $Root -Force
                $new | Add-Member NoteProperty CrashRestart $false -Force
                Assert-Settings $new
                Require (Test-Path -LiteralPath (Join-Path $Root "game/server/$($new.Identity)/cfg/server.cfg")) 'Not for this server.'
                Assert-Isolated $new $others
            } catch { continue }
            $source = $copy
            break
        }
        Require ($null -ne $source) 'No usable earlier copy of the settings was found. Nothing was changed.'
        Write-Warning "The settings cannot be read. The newest usable copy is from $($source.Source)."
        if ($source.FromBackup) {
            Write-Host 'A backup can come from another place, so check every line. Owners and moderators are not changed.'
            $branch = "$(Read-Host 'Which build does this server use, stable or staging? [stable]')".Trim()
            if ($branch) { Require ($branch -cin @('stable','staging')) 'Type stable or staging. Nothing was changed.'; $new.Branch = $branch }
        }
        Show-Config $new $new
        Write-Host "  World: $(Format-World $new)"
        Require ("$(Read-Host "Type REPAIR $($new.Identity)")" -ceq "REPAIR $($new.Identity)") 'Cancelled. Nothing was changed.'
        if (Test-Path -LiteralPath $File) { [IO.File]::Copy($File,"$File.damaged-$(Get-TimeStamp)",$false) }
        Disable-CrashWatch $Root
        Write-StoreFile $File $new
        if (Test-Path -LiteralPath (Join-Path $Root 'wipe.json')) { Write-Host 'Check the wipe schedule with wipes.' }
        Write-Host 'Repaired. Check the settings with config show before starting.'
    } finally { $lock.Dispose() }
}

# The same names as Ubuntu instances: lowercase, digits and inner hyphens.
function Test-StoreName([string]$Name) {
    return $Name -cmatch '\A[a-z]([a-z0-9-]{0,22}[a-z0-9])?\z' -and $Name -notmatch '\A(default|rustserver|con|prn|aux|nul|com[0-9]|lpt[0-9])\z'
}

function Assert-StoreName([string]$Name) {
    Require (Test-StoreName $Name) 'Use 1-24 lowercase letters, digits or inner hyphens, starting with a letter.'
}

# Shared by every server of this account, and private like a server folder.
function Get-ConfigurationFolder([string]$Root) { return Join-Path (Split-Path $Root) 'WildCatRustConfigurations' }

function Read-NamedConfiguration([string]$Root,[string]$Name) {
    Assert-StoreName $Name
    $folder = Get-ConfigurationFolder $Root
    $file = Join-Path $folder "$Name.json"
    Require (Test-Path -LiteralPath $file) "No saved configuration named $Name."
    Assert-Private $folder
    $data = Read-StoreFile $file
    $names = @($data.settings.PSObject.Properties | ForEach-Object Name)
    Require ($data.format -eq 1 -and $names.Count -and -not @($names | Where-Object { $_ -cnotin $PortableKeys }).Count) "The saved configuration $Name is damaged."
    return $data.settings
}

function Show-NamedConfigurations([string]$Root) {
    $folder = Get-ConfigurationFolder $Root
    $names = @(if (Test-Path -LiteralPath $folder) {
        Get-ChildItem -LiteralPath $folder -File | Where-Object { $_.Extension -eq '.json' -and (Test-StoreName $_.BaseName) } | Sort-Object Name | ForEach-Object BaseName })
    if (-not $names.Count) { Write-Host 'No saved configurations. Make one with config save NAME.' }
    foreach ($name in $names) {
        try {
            $saved = Read-NamedConfiguration $Root $name
            Write-Host "$name`: $($saved.Hostname), $($saved.MaxPlayers) players, $(Format-World $saved)"
        } catch { Write-Host "$name`: damaged" }
    }
}

function Save-NamedConfiguration([string]$Root,$Config,[string]$Name) {
    if (-not $Name) { return }
    Assert-StoreName $Name
    $folder = Get-ConfigurationFolder $Root
    if (-not (Test-Path -LiteralPath $folder)) { New-PrivateRoot $folder }
    Assert-Private $folder
    $file = Join-Path $folder "$Name.json"
    if (Test-Path -LiteralPath $file) {
        Write-Host "A saved configuration named $Name already exists and would be replaced."
        Require ("$(Read-Host "Type REPLACE $Name")" -ceq "REPLACE $Name") 'Cancelled.'
    }
    $settings = [ordered]@{}
    foreach ($key in $PortableKeys) {
        $value = Get-Setting $Config $key
        if ($null -ne $value) { $settings[$key] = $value }
    }
    Write-StoreFile $file ([ordered]@{format=1; name=$Name; saved=(Get-Date -Format 'yyyy-MM-dd HH:mm:ss'); settings=$settings})
    Write-Host "Saved as $Name. It can be loaded on any server of this account: config load $Name"
}

function Import-NamedConfiguration([string]$Root,[string]$File,[string]$Name) {
    $saved = Read-NamedConfiguration $Root $Name
    $current = Read-ServerConfig $File
    $new = Copy-Settings $current
    foreach ($key in @('MapUrl') + @($GameOptions.get_Keys())) { Set-Setting $new $key $null }
    foreach ($property in $saved.PSObject.Properties) { Set-Setting $new $property.Name $property.Value }
    Assert-MapUnchanged $Root $current $new
    Publish-Settings $Root $File $current $new "loaded configuration $Name"
}

function Remove-NamedConfiguration([string]$Root,[string]$Name) {
    $null = Read-NamedConfiguration $Root $Name
    Require ("$(Read-Host "Type DELETE $Name")" -ceq "DELETE $Name") 'Cancelled.'
    Remove-Item -LiteralPath (Join-Path (Get-ConfigurationFolder $Root) "$Name.json") -Force
    Write-Host "Deleted the saved configuration $Name"
}

function Invoke-ConfigCommand([string]$Root,[string]$File,[string[]]$Words) {
    $all = @($Words | Where-Object { $null -ne $_ })
    if (-not $all.Count) { Open-ConfigEditor $Root $File; return }
    $action = $all[0]
    $rest = @($all | Select-Object -Skip 1)
    if ($action -eq 'show' -and -not $rest.Count) { $c = Read-ServerConfig $File; Show-Config $c $c }
    elseif ($action -eq 'history' -and -not $rest.Count) { Show-ConfigHistory $Root }
    elseif ($action -eq 'restore' -and $rest.Count -le 1) { Restore-Configuration $Root $File "$($rest | Select-Object -First 1)" }
    elseif ($action -eq 'repair' -and -not $rest.Count) { throw 'The settings are readable. Nothing to repair. To undo a change, use config restore.' }
    elseif ($action -eq 'saved' -and -not $rest.Count) { Show-NamedConfigurations $Root }
    elseif ($action -eq 'save' -and $rest.Count -eq 1) { Save-NamedConfiguration $Root (Read-ServerConfig $File) $rest[0] }
    elseif ($action -eq 'load' -and $rest.Count -eq 1) { Import-NamedConfiguration $Root $File $rest[0] }
    elseif ($action -eq 'delete' -and $rest.Count -eq 1) { Remove-NamedConfiguration $Root $rest[0] }
    elseif (($action -eq 'set' -and $rest.Count -ge 2) -or ($action -eq 'reset' -and $rest.Count -eq 1)) {
        $text = $null
        if ($action -eq 'set') {
            $text = @($rest | Select-Object -Skip 1) -join ' '
            if ($text -eq '-') { $text = $null }
        }
        $current = Read-ServerConfig $File
        Publish-Settings $Root $File $current (Get-ChangedSettings $current $rest[0] $text) "config $action $($rest[0])"
    }
    else { throw 'Usage: config | config show | config set NAME VALUE | config reset NAME | config history | config restore [ID] | config repair | config save NAME | config load NAME | config saved | config delete NAME' }
}

function Invoke-PresetCommand([string]$Root,[string]$File,[string[]]$Words) {
    $all = @($Words | Where-Object { $null -ne $_ })
    Require ($all.Count -le 1) 'Usage: presets | presets NAME'
    $names = @($Presets.get_Keys())
    $name = "$($all | Select-Object -First 1)"
    if (-not $name) {
        Show-Screen 'PRESETS'
        for ($i=0; $i -lt $names.Count; $i++) { Write-Host "[$($i+1)] $($names[$i]): $($Presets[$names[$i]][0])." }
        Write-Host 'A preset changes only the settings it shows you, and asks before saving.'
        $name = "$(Read-Host 'Number or name, or Enter to cancel')".Trim()
        if (-not $name) { return }
        if ($name -match '\A[1-9]\z' -and [int]$name -le $names.Count) { $name = $names[[int]$name-1] }
    }
    Require ($name -in $names) "Presets: $($names -join ', ')"
    $current = Read-ServerConfig $File
    $new = Copy-Settings $current
    foreach ($change in $Presets[$name][1].GetEnumerator()) { Set-Setting $new $change.Key $change.Value }
    Publish-Settings $Root $File $current $new "preset $($name.ToLowerInvariant())"
}

# Saved maps and rotation, per server: {format, maps: {name: map}, rotation: [name, ...]}.
# A map is {Seed, WorldSize} or {MapUrl, Sha256}.
function Read-MapBook([string]$Root) {
    $book = [pscustomobject]@{Maps=[ordered]@{}; Rotation=@()}
    $file = Join-Path $Root 'maps.json'
    if (-not (Test-Path -LiteralPath $file)) { return $book }
    $damaged = "The saved map list is damaged: $file"
    $data = Read-StoreFile $file
    Require ($data.PSObject.Properties['maps'] -and $data.PSObject.Properties['rotation'] -and $data.format -eq 1) $damaged
    foreach ($property in $data.maps.PSObject.Properties) {
        Require (Test-StoreName $property.Name) $damaged
        $map = $property.Value
        Require ($map -is [pscustomobject]) $damaged
        if (-not ($map.PSObject.Properties['MapUrl'] -and $map.MapUrl)) {
            Require ($map.PSObject.Properties['Seed'] -and "$($map.Seed)" -cmatch '\A[0-9]{1,10}\z' -and
                $map.PSObject.Properties['WorldSize'] -and "$($map.WorldSize)" -cmatch '\A[0-9]{4}\z') $damaged
        }
        $book.Maps[$property.Name] = $map
    }
    $book.Rotation = @(@($data.rotation) | Where-Object { $_ })
    Require (-not @($book.Rotation | Where-Object { -not $book.Maps.Contains([string]$_) }).Count) $damaged
    return $book
}

function Write-MapBook([string]$Root,$Book) {
    Write-StoreFile (Join-Path $Root 'maps.json') ([ordered]@{format=1; maps=$Book.Maps; rotation=@($Book.Rotation)})
}

# The settings a saved map would give.
function Get-MapSettings($Config,$Map) {
    $new = Copy-Settings $Config
    if ($Map.PSObject.Properties['MapUrl'] -and $Map.MapUrl) { $new.MapUrl = [string]$Map.MapUrl }
    else {
        $new.MapUrl = ''
        $new.Seed = $Map.Seed
        $new.WorldSize = $Map.WorldSize
    }
    Assert-Settings $new
    return $new
}

# Worlds that have a save in this server folder.
function Get-MapInventory([string]$Live) {
    if (-not (Test-Path -LiteralPath $Live -PathType Container)) { return }
    $worlds = [ordered]@{}
    foreach ($file in Get-ChildItem -LiteralPath $Live -File | Sort-Object Name) {
        if ($file.Name -cmatch '\Aproceduralmap\.([0-9]+)\.([0-9]+)\.[0-9]+\.sav(\.[0-9]+)?\z') { $name = "procedural, seed $($Matches[2]), size $($Matches[1])" }
        elseif ($file.Name -match '\A(.+?)(\.[0-9]+)+\.sav(\.[0-9]+)?\z') { $name = "custom map $($Matches[1])" }
        else { continue }
        if (-not $worlds.Contains($name)) { $worlds[$name] = [pscustomobject]@{Name=$name; Changed=$file.LastWriteTime; Bytes=0L} }
        $world = $worlds[$name]
        $world.Bytes += $file.Length
        if ($file.LastWriteTime -gt $world.Changed) { $world.Changed = $file.LastWriteTime }
    }
    foreach ($world in $worlds.get_Values()) { $world }
}

# The saved map after the one in use, or the first. Nothing when there is no rotation.
function Get-NextMapName($Config,$Book) {
    $names = @($Book.Rotation)
    if (-not $names.Count) { return }
    $at = -1
    for ($i=0; $i -lt $names.Count; $i++) {
        if (-not (Test-WorldChange $Config (Get-MapSettings $Config $Book.Maps[$names[$i]]))) { $at = $i; break }
    }
    return $names[($at + 1) % $names.Count]
}

# What the next wipe changes to, checked before anything is removed. Nothing for a blueprint wipe.
function Get-RotationStep([string]$Root,$Config,[string]$Kind) {
    if ($Kind -cnotin @('map','both')) { return }
    $book = Read-MapBook $Root
    $name = Get-NextMapName $Config $book
    if (-not $name) { return }
    $map = $book.Maps[$name]
    $new = Get-MapSettings $Config $map
    Assert-OwnSaveName (Get-MapUrl $new)
    if ((Get-MapUrl $new) -and (Test-WorldChange $Config $new)) {
        # A dead or changed link would leave a wiped server that cannot start.
        $digest = Get-MapDigest (Get-MapUrl $new) $Root
        $expected = Get-MapFingerprint $Root (Get-MapUrl $new)
        if (-not $expected -and $map.PSObject.Properties['Sha256']) { $expected = [string]$map.Sha256 }
        Require (-not $expected -or $expected -ceq $digest) 'The next map in the rotation changed since it was saved. Nothing was wiped. Review map.'
    }
    return [pscustomobject]@{Name=$name; Settings=$new}
}

# After a successful wipe: make the next map current and keep an approved schedule valid for it.
function Complete-RotationStep([string]$Root,$Config,$Step) {
    if (-not (Test-WorldChange $Config $Step.Settings)) { return }
    $before = Copy-Settings $Config
    Add-ConfigHistory $Root $before $Step.Settings "map rotation to $($Step.Name)"
    Write-StoreFile (Join-Path $Root 'server-config.json') $Step.Settings
    Update-WipePlan $Root $before $Step.Settings
    Write-Host "Map rotation: the next start uses $($Step.Name) ($(Format-World $Step.Settings))."
}

function Invoke-Wipe($Config,[string]$Live,[string]$Root,[string]$Kind,[switch]$Scheduled) {
    $step = Get-RotationStep $Root $Config $Kind
    if ($step) {
        Reset-World $Config $Live $Root $Kind -Scheduled:$Scheduled -NextWorld $step.Settings
        Complete-RotationStep $Root $Config $step
    } else { Reset-World $Config $Live $Root $Kind -Scheduled:$Scheduled }
    Send-Notice $Root 'wipe-done'
}

function Show-Maps([string]$Root,[string]$File) {
    $current = Read-ServerConfig $File
    $book = Read-MapBook $Root
    Write-Host "Current map: $(Format-World $current)"
    $names = @($book.Maps.get_Keys() | Sort-Object)
    Write-Host $(if ($names.Count) { 'Saved maps:' } else { 'Saved maps: none.' })
    foreach ($name in $names) {
        $saved = Get-MapSettings $current $book.Maps[$name]
        $mark = if (Test-WorldChange $current $saved) { '' } else { '  (current)' }
        Write-Host "  $name`: $(Format-World $saved)$mark"
    }
    if (@($book.Rotation).Count) {
        Write-Host "Rotation at each map wipe: $(@($book.Rotation) -join ' -> ') -> and round again"
        Write-Host "Next map wipe switches to: $(Get-NextMapName $current $book)"
    } else { Write-Host 'Rotation: off. A map wipe keeps the same map.' }
    $worlds = @(Get-MapInventory (Join-Path $Root "game/server/$($current.Identity)") | Sort-Object Changed -Descending)
    Write-Host $(if ($worlds.Count) { 'Worlds with saves in this server:' } else { 'No world saves yet.' })
    foreach ($world in $worlds) { Write-Host ('  {0}: last saved {1:yyyy-MM-dd HH:mm}, {2:0.0} MiB' -f $world.Name,$world.Changed,($world.Bytes/1MB)) }
}

# A rotation may not hold the same world twice, or the next one could never be told.
function Assert-RotationWorlds($Config,$Book,[object[]]$Names) {
    $worlds = @(foreach ($name in $Names) {
        $settings = Get-MapSettings $Config $Book.Maps[$name]
        if (Get-MapUrl $settings) { Get-MapUrl $settings } else { "$($settings.Seed) $($settings.WorldSize)" } })
    Require (@($worlds | Sort-Object -Unique -CaseSensitive).Count -eq $worlds.Count) 'That map is already in the rotation under another name.'
}

function Save-Map([string]$Root,[string]$File,[string]$Name,[string[]]$Source) {
    Assert-StoreName $Name
    $current = Read-ServerConfig $File
    $from = @($Source | Where-Object { $null -ne $_ })
    if (-not $from.Count) {
        $map = if (Get-MapUrl $current) { [pscustomobject]@{MapUrl=(Get-MapUrl $current); Sha256=''} }
            else { [pscustomobject]@{Seed=$current.Seed; WorldSize=$current.WorldSize} }
    } elseif ($from.Count -eq 2) {
        $fields = @(Get-SettingFields)
        $map = [pscustomobject]@{Seed=(ConvertTo-SettingValue @($fields | Where-Object Key -EQ 'Seed')[0] $from[0])
            WorldSize=(ConvertTo-SettingValue @($fields | Where-Object Key -EQ 'WorldSize')[0] $from[1])}
    } else {
        Require ($from.Count -eq 1) 'Give SEED SIZE, or a direct https link to a .map file.'
        Assert-MapUrl $from[0]
        Assert-OwnSaveName $from[0]
        Write-Host 'Downloading the map once to check it.'
        $digest = Get-MapDigest $from[0] $Root
        Write-Host "Map downloaded. SHA-256 $digest"
        $map = [pscustomobject]@{MapUrl=$from[0]; Sha256=$digest}
    }
    Assert-OwnSaveName (Get-MapUrl $map)
    $book = Read-MapBook $Root
    if ($book.Maps.Contains($Name) -and ($book.Maps[$Name] | ConvertTo-Json -Compress) -cne ($map | ConvertTo-Json -Compress)) {
        Write-Host "A saved map named $Name already exists and would be replaced."
        Require ("$(Read-Host "Type REPLACE $Name")" -ceq "REPLACE $Name") 'Cancelled.'
    }
    $book.Maps[$Name] = $map
    Assert-RotationWorlds $current $book @($book.Rotation)
    Write-MapBook $Root $book
    if ($map.PSObject.Properties['Sha256'] -and $map.Sha256) { Set-MapFingerprint $Root $map.MapUrl $map.Sha256 }
    Write-Host "Saved map $Name`: $(Format-World (Get-MapSettings $current $map))."
}

function Remove-Map([string]$Root,[string]$Name) {
    $book = Read-MapBook $Root
    Require ($book.Maps.Contains($Name)) "No saved map named $Name."
    if ($Name -in @($book.Rotation)) { Write-Host 'It is also removed from the rotation.' }
    Write-Host 'World saves and backups are not touched.'
    Require ("$(Read-Host "Type FORGET $Name")" -ceq "FORGET $Name") 'Cancelled.'
    $book.Maps.Remove($Name)
    $book.Rotation = @($book.Rotation | Where-Object { $_ -ne $Name })
    Write-MapBook $Root $book
    Write-Host "Forgotten: $Name"
}

function Use-Map([string]$Root,[string]$File,[string]$Name) {
    $book = Read-MapBook $Root
    Require ($book.Maps.Contains($Name)) "No saved map named $Name."
    $current = Read-ServerConfig $File
    $map = $book.Maps[$Name]
    $new = Get-MapSettings $current $map
    $expected = if ($map.PSObject.Properties['Sha256']) { [string]$map.Sha256 } else { '' }
    Assert-MapUnchanged $Root $current $new $expected
    Publish-Settings $Root $File $current $new "saved map $Name"
}

function Use-RandomMap([string]$Root,[string]$File,[string]$Size) {
    $current = Read-ServerConfig $File
    $new = Copy-Settings $current
    if ($Size) { $new = Get-ChangedSettings $new 'worldsize' $Size }
    $new.Seed = Get-Random -Minimum 1 -Maximum 2147483647
    $new.MapUrl = ''
    Publish-Settings $Root $File $current $new 'random map'
    Write-Host 'To keep the map now in use for later: map save NAME'
}

function Set-Rotation([string]$Root,[string]$File,[string[]]$Names) {
    $current = Read-ServerConfig $File
    $book = Read-MapBook $Root
    $chosen = @($Names | Where-Object { $_ })
    if ($chosen.Count -eq 1 -and $chosen[0] -eq 'off') { $chosen = @() }
    else {
        $missing = @($chosen | Where-Object { -not $book.Maps.Contains($_) })
        Require (-not $missing.Count) "Save these maps first: $($missing -join ', ')"
        Require (@($chosen | Sort-Object -Unique).Count -eq $chosen.Count) 'Name each map only once.'
        Assert-RotationWorlds $current $book $chosen
        foreach ($name in $chosen) { Assert-OwnSaveName (Get-MapUrl $book.Maps[$name]) }
    }
    Require ($null -eq (Get-ServerProcess)) 'Stop the server first.'
    if ($chosen.Count) {
        Write-Host "Every map wipe, by hand or scheduled, then switches to the next map: $($chosen -join ' -> ')"
        Write-Host 'Each of those wipes also deletes the saves of the map being switched to, so that it starts fresh. A checked backup is made first.'
        Write-Host 'A blueprint-only wipe keeps the map. A scheduled wipe you already approved includes this.'
    } else { Write-Host 'A map wipe will keep the same map.' }
    Require ("$(Read-Host "Type ROTATE $($current.Identity)")" -ceq "ROTATE $($current.Identity)") 'Cancelled.'
    $book.Rotation = $chosen
    Disable-CrashWatch $Root
    Write-MapBook $Root $book
    Write-Host $(if ($chosen.Count) { 'Rotation saved.' } else { 'Rotation is off.' })
}

function Open-MapMenu([string]$Root,[string]$File) {
    Show-Screen 'MAPS'
    Show-Maps $Root $File
    Write-Host ''
    foreach ($line in '[1] Save the current map under a name','[2] Switch to a saved map','[3] Start a new random map',
        '[4] Use a custom map link','[5] Return to a procedural map','[6] Choose the rotation for map wipes','[7] Forget a saved map') { Write-Host $line }
    switch ("$(Read-Host 'Number, or Enter to leave')".Trim()) {
        '1' { $name = "$(Read-Host 'Name (lowercase letters, digits, hyphens)')".Trim(); if ($name) { Save-Map $Root $File $name } }
        '2' { $name = "$(Read-Host 'Saved map name')".Trim(); if ($name) { Use-Map $Root $File $name } }
        '3' { Use-RandomMap $Root $File "$(Read-Host 'Map size, or Enter to keep the current size')".Trim() }
        '4' { Set-CustomMap (Read-ServerConfig $File) $File $Root }
        '5' { Set-CustomMap (Read-ServerConfig $File) $File $Root 'procedural' }
        '6' { $answer = "$(Read-Host 'Saved map names in order, separated by spaces, or off')".Trim(); if ($answer) { Set-Rotation $Root $File ($answer -split '\s+') } }
        '7' { $name = "$(Read-Host 'Saved map name')".Trim(); if ($name) { Remove-Map $Root $name } }
    }
}

function Invoke-MapCommand([string]$Root,[string]$File,[string[]]$Words) {
    $all = @($Words | Where-Object { $null -ne $_ })
    if (-not $all.Count) { Open-MapMenu $Root $File; return }
    $word = $all[0]
    $rest = @($all | Select-Object -Skip 1)
    $usage = 'Usage: map | map list | map LINK | map procedural | map save NAME [SEED SIZE | LINK] | map use NAME | map random [SIZE] | map rotation [NAME ... | off] | map forget NAME | map cache [clear]'
    if ($word -eq 'list' -and -not $rest.Count) { Show-Maps $Root $File }
    elseif ($word -eq 'cache' -and $rest.Count -le 1) { Show-MapCache $Root "$($rest | Select-Object -First 1)" }
    elseif ($word -eq 'save' -and $rest.Count -ge 1 -and $rest.Count -le 3) { Save-Map $Root $File $rest[0] @($rest | Select-Object -Skip 1) }
    elseif ($word -eq 'use' -and $rest.Count -eq 1) { Use-Map $Root $File $rest[0] }
    elseif ($word -eq 'forget' -and $rest.Count -eq 1) { Remove-Map $Root $rest[0] }
    elseif ($word -eq 'random' -and $rest.Count -le 1) { Use-RandomMap $Root $File "$($rest | Select-Object -First 1)" }
    elseif ($word -eq 'rotation') { if ($rest.Count) { Set-Rotation $Root $File $rest } else { Show-Maps $Root $File } }
    else {
        Require (-not $rest.Count) $usage
        Set-CustomMap (Read-ServerConfig $File) $File $Root $word
    }
}
