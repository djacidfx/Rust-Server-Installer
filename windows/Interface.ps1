# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2023-2026 WildCat Studio
. "$PSScriptRoot/Theme.ps1"
$StudioSite = 'https://wildcatstudio.us/'
$SupportSite = $StudioSite + 'support/'
$Product = 'WildCat Studio | Rust Server Installer | 2.1.0-alpha.2'

function Open-StudioPage([switch]$Website) {
    $url = if ($Website) { $StudioSite } else { $SupportSite }
    Write-Host $url
    try {
        if ([Environment]::UserInteractive -and [Environment]::OSVersion.Platform -eq 'Win32NT') {
            Start-Process -FilePath $url -ErrorAction Stop
        }
    } catch {
        Write-Host 'Open the link above from another browser or device.'
    }
}

function Show-Support([bool]$Success,[bool]$Interactive) {
    if (-not ($Success -and $Interactive)) { return }
    Write-Host 'Thank you for installing Rust Server Installer by WildCat Studio.'
    Write-Host 'All features are free. Voluntary contributions support maintenance and compatibility.'
    Write-Host '[1] Support WildCat Studio  [2] Visit website  [3] Continue without donating'
    try {
        switch (Read-Host 'Select [3]') {
            '1' { Open-StudioPage }
            '2' { Open-StudioPage -Website }
        }
    } catch { Write-Host 'Continuing.' }
}

# Group, action, common (shown in the beginner view) and one-line help. Numbers follow this order in every view.
function Get-MenuItems {
    foreach ($row in @(
        'SERVER|start|1|Start the server in its own window',
        'SERVER|stop|1|Stop it and confirm a new world save on disk',
        'SERVER|restart|1|Stop with a confirmed save, then start again',
        'SERVER|status|1|Running state, ports, disk space and scheduled tasks',
        'SERVER|logs|1|Show recent server log lines, with an optional search word',
        'SERVER|confirm|0|Record that you checked the world after a run that ended badly',
        'SERVER|players|1|List who is connected, with Steam64 IDs',
        'SERVER|say|1|Send an announcement to everyone on the server',
        'SERVER|history|0|Player count and server FPS over time, without names',
        'ADMIN|kick|0|Disconnect a player, who can join again',
        'ADMIN|ban|0|Block a Steam64 ID from joining, also while stopped',
        'ADMIN|unban|0|Let a banned Steam64 ID join again, also while stopped',
        'ADMIN|console|0|Type one command into the running server',
        'ADMIN|notify|0|Opt in to chat notices of crashes, updates, backups and wipes',
        'ADMIN|admins|0|List owners and moderators',
        'ADMIN|admin|1|Add an owner (full control) or moderator',
        'ADMIN|remove|0|Remove an owner or moderator',
        'ADMIN|config|1|Change settings with explanations, a preview, history and undo',
        'ADMIN|presets|1|Ready-made settings for group size and rules',
        'ADMIN|startup|0|Start the server when you sign in',
        'ADMIN|schedule|0|Back up daily while the server is stopped',
        'ADMIN|framework|0|Switch between vanilla, Oxide/uMod and Carbon',
        'ADMIN|plugins|0|List plugins, or disable and enable one without deleting anything',
        'ADMIN|map|1|Saved maps, a new or custom map, and rotation at wipes',
        'ADMIN|launchers|0|Create the double-click launchers again',
        'ADMIN|list|0|Show every server installed for this account',
        'ADMIN|crash-restart|0|Opt in to restarting the server after a crash, with limits',
        'ADMIN|rename|0|Give this server folder a new name. World and backups move with it',
        'ADMIN|clone|0|Make a second server from this one, with its own ports and save folder',
        'ADMIN|archive|0|Save a verified copy elsewhere, then optionally uninstall',
        'ADMIN|uninstall|0|Remove this server program. World and backups are kept. Destructive',
        'MAINTENANCE|backup|1|Make a verified copy of this server''s saves and settings',
        'MAINTENANCE|snapshots|0|List backups by date and time',
        'MAINTENANCE|verify|0|Check that a backup is complete and undamaged',
        'MAINTENANCE|restore|1|Replace the current world with a backup. Destructive',
        'MAINTENANCE|export|0|Copy a backup to another folder or drive',
        'MAINTENANCE|import|0|Bring an exported backup back into this server',
        'MAINTENANCE|check|0|Compare the installed build with Steam',
        'MAINTENANCE|update|1|Download and switch to the current build. Saves are backed up first',
        'MAINTENANCE|auto-update|0|Opt in to updating daily in chosen hours, after a verified backup',
        'MAINTENANCE|rollback|0|Return to the previous installation and its older saves. Destructive',
        'MAINTENANCE|wipe|1|Reset the world, learned blueprints or both. Destructive',
        'MAINTENANCE|wipes|1|Plan automatic wipes',
        'MAINTENANCE|cleanup|0|Delete old copies kept by updates, wipes and restores. Destructive',
        'MAINTENANCE|upgrade|0|Install newer management scripts from a newer package',
        'MAINTENANCE|update-center|1|Check for signed updates of this installer itself, install them or roll them back',
        'INFORMATION|doctor|1|Read-only health check with the next step for each problem',
        'INFORMATION|support-report|0|Write a text file without private details to ask for help',
        'INFORMATION|network|0|Read-only network report of ports, addresses and firewall rules',
        'INFORMATION|appearance|1|Choose display mode, beginner view, arrow keys and humour',
        'INFORMATION|about|1|Version, copyright, licence and donations',
        'INFORMATION|Help|1|What to do first, and where to read more',
        'INFORMATION|Open Administrator Handbook|1|Open the offline handbook',
        'INFORMATION|Support WildCat Studio|1|Optional donation. Every feature stays free'
    )) {
        $part = $row -split '\|'
        [pscustomobject]@{Group=$part[0]; Name=$part[1]; Common=($part[2] -eq '1'); Help=$part[3]}
    }
}

# Indexes of the entries to show. A search word looks at every entry, whatever the view.
function Get-MenuSelection($Items,[string]$View,[string]$Filter) {
    for ($i=0; $i -lt $Items.Count; $i++) {
        $item = $Items[$i]
        if ($Filter) {
            if ("$($item.Name) $($item.Help)".IndexOf($Filter,[StringComparison]::OrdinalIgnoreCase) -ge 0) { $i }
        } elseif ($View -eq 'all' -or $item.Common) { $i }
    }
}

# A compact grid keeps the status summary on screen. ?number shows what an item does.
function Show-Menu($Items,[int]$Width,[int[]]$Visible = @(0..($Items.Count-1)),[int]$Selected = -1) {
    $short = @{'Help'='help'; 'Open Administrator Handbook'='handbook'; 'Support WildCat Studio'='support'}
    $columns = [Math]::Max(1,[int][Math]::Floor(($Width - 13) / 20))
    $script:MenuRows = 0
    foreach ($group in @($Items | ForEach-Object Group | Select-Object -Unique)) {
        $cells = @()
        foreach ($i in $Visible) {
            if ($Items[$i].Group -ne $group) { continue }
            $name = if ($short.ContainsKey($Items[$i].Name)) { $short[$Items[$i].Name] } else { $Items[$i].Name }
            $mark = if ($i -eq $Selected) { '>' } else { ' ' }
            $cells += ('{0}[{1,2}] {2,-14}' -f $mark,($i+1),$name)
        }
        for ($start=0; $start -lt $cells.Count; $start += $columns) {
            $title = if ($start -eq 0) { $group } else { '' }
            $row = $cells[$start..([Math]::Min($start + $columns,$cells.Count) - 1)] -join ''
            Write-Ui ('{0,-12}{1}' -f $title,$row.TrimEnd()) 'text'
            $script:MenuRows++
        }
    }
}

# Pure key handling for the optional arrow mode. Returns the new position, or a finished choice.
function Step-MenuKey([int[]]$Visible,[int]$Position,[string]$Typed,[string]$Key,[char]$Char) {
    $result = @{Position=$Position; Typed=$Typed; Choice=$null}
    if ($Key -eq 'UpArrow') { $result.Position = if ($Position -le 0) { $Visible.Count - 1 } else { $Position - 1 }; $result.Typed = '' }
    elseif ($Key -eq 'DownArrow') { $result.Position = ($Position + 1) % $Visible.Count; $result.Typed = '' }
    elseif ($Key -eq 'Escape') { $result.Choice = '' }
    elseif ($Key -eq 'Enter') { $result.Choice = if ($Typed) { $Typed } elseif ($Position -lt 0) { '' } else { [string]($Visible[$Position] + 1) } }
    elseif ($Key -eq 'Backspace') { if ($Typed) { $result.Typed = $Typed.Substring(0,$Typed.Length-1) } }
    elseif ([char]::IsDigit($Char)) { $result.Typed = $Typed + $Char }
    elseif ($Char -in @('a','b','q')) { $result.Choice = [string]$Char }
    elseif ($Char -in @('?','/')) { $result.Choice = "prompt:$Char" }
    return $result
}

# Returns what the user would have typed. Falls back to the numbered prompt if keys cannot be read.
function Read-MenuChoice($Items,[int[]]$Visible,[string]$View,[bool]$Keys) {
    $prompt = if ($View -eq 'all') { 'Number, ?number help, /word search, b basics, Enter exits' }
        else { 'Number, ?number help, /word search, a all, Enter exits' }
    $interactive = $false
    # Redrawing in place needs rows that do not wrap.
    try { $interactive = $Keys -and -not (Test-UiPlain) -and -not [Console]::IsInputRedirected -and $Visible.Count -and (Get-UiWidth) -ge 64 } catch {}
    if ($interactive) {
        try {
            $position = -1
            $typed = ''
            $height = 0
            while ($true) {
                # Move back over the previous menu only, so the dashboard above stays on screen.
                if ($height) { [Console]::SetCursorPosition(0,[Math]::Max(0,[Console]::CursorTop - $height)) }
                Show-Menu $Items (Get-UiWidth) $Visible $(if ($position -lt 0) { -1 } else { $Visible[$position] })
                Write-Host ("Arrows and Enter, or type a number. Esc exits. $typed".PadRight(62))
                $height = $script:MenuRows + 1
                $pressed = [Console]::ReadKey($true)
                $step = Step-MenuKey $Visible $position $typed ([string]$pressed.Key) $pressed.KeyChar
                $position = $step.Position
                $typed = $step.Typed
                if ($null -eq $step.Choice) { continue }
                if ($step.Choice -like 'prompt:*') {
                    $start = $step.Choice.Substring(7)
                    return $start + (Read-Host $start)
                }
                return $step.Choice
            }
        } catch { Write-Caution 'Arrow keys are not available here. Using numbers.' }
    }
    Show-Menu $Items (Get-UiWidth) $Visible
    return [string](Read-Host $prompt)
}

function Show-Management([string]$Root,[string]$Manager) {
    $items = @(Get-MenuItems)
    $preference = Get-UiPreference
    $view = $preference.view
    $filter = ''
    Show-Banner
    while ($true) {
        Write-Ui "$Product | $Root" 'quiet'
        if (Test-Path -LiteralPath $Manager) {
            try { & $Manager dashboard -InstallRoot $Root } catch { Write-Warning 'The status summary could not be read.' }
        }
        $visible = @(Get-MenuSelection $items $view $filter)
        if ($filter -and -not $visible.Count) { Write-Info "Nothing matches '$filter'."; $filter = ''; $visible = @(Get-MenuSelection $items $view '') }
        # At the end of redirected input there is nothing to read: leave the menu.
        $pick = ([string](Read-MenuChoice $items $visible $view ($preference.arrows -eq 'on'))).Trim()
        $filter = ''
        if ($pick -eq '' -or $pick -in @('0','q')) { return }
        if ($pick -eq 'a') { $view = 'all'; continue }
        if ($pick -eq 'b') { $view = 'beginner'; continue }
        if ($pick.StartsWith('/')) { $filter = $pick.Substring(1).Trim(); continue }
        if ($pick -eq '?') {
            foreach ($i in 0..($items.Count-1)) { Write-Host ('  [{0,2}] {1}: {2}' -f ($i+1),$items[$i].Name,$items[$i].Help) }
            if (Test-UiHold) { $null = Read-Host 'Press Enter to return to the menu' }
            continue
        }
        if ($pick -notmatch '^\??[1-9][0-9]?$' -or [int]$pick.TrimStart('?') -gt $items.Count) { continue }
        $item = $items[[int]$pick.TrimStart('?')-1]
        $op = $item.Name
        # The dashboard and menu are drawn again below, so wait until the result has been read.
        $hold = Test-UiHold
        if ($pick.StartsWith('?')) {
            Write-Info "${op}: $($item.Help)."
            if ($hold) { $null = Read-Host 'Press Enter to return to the menu' }
            continue
        }
        Write-Host "`nMain menu > $op"
        $params = @{InstallRoot=$Root; Action=$op}
        try {
            if ($op -eq 'Support WildCat Studio') { Open-StudioPage; continue }
            if ($op -eq 'Open Administrator Handbook') { Open-Handbook; continue }
            if ($op -eq 'Help') {
                Write-Info 'First time: start, wait for the window to say startup is complete, then join from Rust.'
                Write-Info 'Stop before maintenance. Check your backups regularly. Type ?number for one item.'
                Write-Info "Guide: windows/README.md in the installer folder, or $StudioSite"
                continue
            }
            if ($op -in @('verify','restore','export')) {
                & $Manager snapshots -InstallRoot $Root
                $params.Snapshot = Read-Host 'Backup timestamp'
            }
            if ($op -eq 'admin') { $params.Role = Read-Host 'Full control (ownerid) or limited (moderatorid)' }
            if ($op -in @('admin','remove')) { $params.SteamId = Read-Host 'Steam64 ID' }
            if ($op -eq 'wipe' -and -not (Get-WipeRecord $Root)) { $params.Scope = Read-Host 'Reset map, blueprints or both' }
            $env:WILDCAT_FROM_MENU = '1'
            try { & $Manager @params } finally { $env:WILDCAT_FROM_MENU = $null }
            if ($op -eq 'appearance') { $preference = Get-UiPreference; $view = $preference.view }
        } catch { Write-Warning $_.Exception.Message }
        finally { if ($hold) { $null = Read-Host 'Press Enter to return to the menu' } }
        # After a rename or uninstall this folder is no longer a server.
        if ($op -in @('rename','archive','uninstall') -and -not (Test-Path -LiteralPath (Join-Path $Root 'server-config.json'))) {
            Write-Info 'This menu belonged to a folder that is no longer a server. Open Start-Installer.bat again to manage another.'
            return
        }
    }
}

# Every value is read from this installation when shown. Anything unreadable says unknown.
function Get-DashboardValue([scriptblock]$Read) {
    try { $value = & $Read } catch { $value = $null }
    if ([string]::IsNullOrWhiteSpace([string]$value)) { return 'unknown' }
    return [string]$value
}

# Reads a Steam server information reply. Returns "players/capacity" or nothing.
function ConvertFrom-ServerInfo([byte[]]$Data) {
    if ($Data.Length -lt 6 -or $Data[0] -ne 255 -or $Data[4] -ne 0x49) { return }
    $at = 6
    foreach ($field in 1..4) { while ($at -lt $Data.Length -and $Data[$at] -ne 0) { $at++ }; $at++ }
    $at += 2
    if ($at + 1 -ge $Data.Length) { return }
    $players = [int]$Data[$at]
    $capacity = [int]$Data[$at+1]
    # Skip bots, type, system, visibility, anti-cheat and the version text.
    $at += 7
    while ($at -lt $Data.Length -and $Data[$at] -ne 0) { $at++ }
    $at++
    if ($at -lt $Data.Length) {
        $flags = $Data[$at]
        $at++
        if ($flags -band 0x80) { $at += 2 }
        if ($flags -band 0x10) { $at += 8 }
        if ($flags -band 0x40) { $at += 2; while ($at -lt $Data.Length -and $Data[$at] -ne 0) { $at++ }; $at++ }
        if (($flags -band 0x20) -and $at -lt $Data.Length) {
            $length = [Array]::IndexOf($Data,[byte]0,$at) - $at
            if ($length -gt 0) {
                $words = [Text.Encoding]::UTF8.GetString($Data,$at,$length)
                # Rust reports counts above 255 here.
                if ($words -match '(?:^|,)cp([0-9]+)') { $players = [int]$Matches[1] }
                if ($words -match '(?:^|,)mp([0-9]+)') { $capacity = [int]$Matches[1] }
            }
        }
    }
    return "$players/$capacity"
}

# Asks the local server over its query port, the same request a server browser sends. No password involved.
function Get-PlayerCount([string]$Address,[int]$Port) {
    if ($Address -eq '0.0.0.0' -or -not $Address) { $Address = '127.0.0.1' }
    $client = [Net.Sockets.UdpClient]::new()
    try {
        $client.Client.ReceiveTimeout = 1000
        $client.Connect($Address,$Port)
        $request = [byte[]](@(255,255,255,255,0x54) + [Text.Encoding]::ASCII.GetBytes('Source Engine Query') + @(0))
        $null = $client.Send($request,$request.Length)
        $from = [Net.IPEndPoint]::new([Net.IPAddress]::Any,0)
        $reply = $client.Receive([ref]$from)
        if ($reply.Length -ge 9 -and $reply[4] -eq 0x41) {
            $request = [byte[]](@($request) + @($reply[5..8]))
            $null = $client.Send($request,$request.Length)
            $reply = $client.Receive([ref]$from)
        }
        return (ConvertFrom-ServerInfo $reply)
    } catch { return }
    finally { $client.Close() }
}

# True while another window or scheduled task holds the manager lock.
function Test-MaintenanceRunning([string]$Root) {
    $path = Join-Path $Root 'manager.lock'
    if (-not (Test-Path -LiteralPath $path)) { return $false }
    try { [IO.File]::Open($path,'Open','Read','ReadWrite').Dispose(); return $false }
    catch [IO.IOException] { return $true }
}

function Get-LastBackup([string]$Root) {
    $folder = Join-Path $Root 'backups'
    if (-not (Test-Path -LiteralPath $folder)) { return 'none' }
    $newest = Get-ChildItem -Directory -LiteralPath $folder | Where-Object Name -Match '^[0-9]{8}-[0-9]{6}-[0-9]{3}$' |
        Sort-Object Name -Descending | Select-Object -First 1
    if (-not $newest) { return 'none' }
    $when = [datetime]::ParseExact($newest.Name.Substring(0,15),'yyyyMMdd-HHmmss',[cultureinfo]::InvariantCulture)
    return "$($when.ToString('yyyy-MM-dd HH:mm')) (verified when made)"
}

function Get-UpdateNote([string]$Root,[string]$Installed) {
    $path = Join-Path $Root 'update-check.json'
    if (-not (Test-Path -LiteralPath $path)) { return 'not checked (use check)' }
    $seen = Get-Content -Raw -LiteralPath $path | ConvertFrom-Json
    $when = ([datetime]$seen.Checked).ToString('yyyy-MM-dd')
    if ($seen.Latest -eq $Installed) { return "latest build as of $when" }
    if ([long]$seen.Latest -gt [long]$Installed) { return "build $($seen.Latest) seen $when; run update" }
    return 'changed since the last check (use check)'
}

function Show-Dashboard($Config,[string]$Root) {
    $game = Join-Path $Root 'game'
    $process = $null
    $state = Get-DashboardValue {
        $script:DashboardProcess = Get-ServerProcess
        if ($script:DashboardProcess) {
            if (Test-Listening $script:DashboardProcess) { 'Ready (game port open)' } else { 'Starting (process running, not ready yet)' }
        }
        elseif (Test-Path -LiteralPath (Get-SessionMarker $Root)) { 'Stopped, last save not confirmed' }
        else { 'Stopped' }
    }
    $process = Get-Variable -Name DashboardProcess -Scope Script -ValueOnly -ErrorAction SilentlyContinue
    $script:DashboardProcess = $null
    $build = Get-DashboardValue {
        $manifest = Get-Content -Raw -LiteralPath (Join-Path $game 'steamapps/appmanifest_258550.acf')
        if ($manifest -match '"buildid"\s+"([0-9]+)"') { $Matches[1] }
    }
    $free = Get-DashboardValue { [Math]::Floor([IO.DriveInfo]::new([IO.Path]::GetPathRoot($Root)).AvailableFreeSpace/1GB) }
    $rows = [ordered]@{
        Server = "$($Config.Hostname) ($($Config.Identity))"
        State = $state
        'Crash restart' = if ($Config.PSObject.Properties['CrashRestart'] -and $Config.CrashRestart -eq $true) { Get-DashboardValue { Get-CrashRestartState $Config $Root ([bool]$process) } } else { 'off' }
        Players = if ($process) { $count = Get-DashboardValue { Get-PlayerCount $Config.Bind $Config.QueryPort }; if ($count -eq 'unknown') { 'unavailable' } else { $count } } else { "0/$(Get-DashboardValue { $Config.MaxPlayers }) (server stopped)" }
        Uptime = if ($process) { Get-DashboardValue { $up = (Get-Date) - $process.StartTime; '{0}d {1:00}h {2:00}m' -f $up.Days,$up.Hours,$up.Minutes } } else { '-' }
        Framework = Get-DashboardValue { $name = Get-InstalledFramework $game; if ($name -eq 'none') { 'vanilla' } else { $name } }
        Build = "$build ($($Config.Branch))"
        Update = Get-DashboardValue { Get-UpdateNote $Root $build }
        World = Get-DashboardValue { if (Get-MapUrl $Config) { 'custom map link' } else { "procedural, seed $($Config.Seed), size $($Config.WorldSize)" } }
        Ports = "game $($Config.GamePort)/UDP, query $($Config.QueryPort)/UDP, address $($Config.Bind)"
        'Server use' = if ($process) { Get-DashboardValue {
                $before = $process.TotalProcessorTime.TotalMilliseconds
                Start-Sleep -Milliseconds 500
                $process.Refresh()
                $cpu = ($process.TotalProcessorTime.TotalMilliseconds - $before) / 5 / [Environment]::ProcessorCount
                $all = (Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory
                'CPU {0:0}%, RAM {1:0.0} of {2:0} GiB' -f $cpu,($process.WorkingSet64/1GB),($all/1GB)
            } } else { '-' }
        'Free disk' = "$free GiB"
        'Last backup' = Get-DashboardValue { Get-LastBackup $Root }
        'Next wipe' = Get-DashboardValue {
            $path = Join-Path $Root 'wipe.json'
            if (-not (Test-Path -LiteralPath $path)) { return 'off' }
            $plan = Get-Content -Raw -LiteralPath $path | ConvertFrom-Json
            if (-not $plan.Enabled) { return 'paused' }
            Assert-WipePlan $plan $Config
            if (-not (Test-DueTask $Root)) { return 'plan saved, but no scheduled task (see wipes)' }
            $next = Get-NextWipeTime $plan (Get-Date)
            if ($next) { "$($plan.Scope) on $($next.ToString('yyyy-MM-dd HH:mm')) local time" }
        }
    }
    # On a console a long value or warning wraps under its own column.
    $width = if (Test-UiRedirected) { [int]::MaxValue } else { (Get-UiWidth) - 1 }
    $cautions = [Collections.Generic.List[string]]::new()
    foreach ($entry in $rows.GetEnumerator()) {
        $label = $entry.Key
        foreach ($line in @(Split-UiText "$($entry.Value)" ([Math]::Max(20,$width - 16)))) { Write-Host ('  {0,-14}{1}' -f $label,$line); $label = '' }
    }
    if ((Test-Path -LiteralPath (Join-Path $Root 'previous/game')) -and -not (Test-Path -LiteralPath $game)) { $cautions.Add('An update or rollback was interrupted. Run rollback to recover.') }
    if (Test-Path -LiteralPath (Join-Path $Root 'restore-pending.json')) { $cautions.Add('A restore did not finish. Run restore undo to put the earlier files back.') }
    if (Get-WipeRecord $Root) { $cautions.Add('A wipe was interrupted and the world folder is missing. Run wipe to put it back.') }
    if ($rows['Crash restart'] -like '*NOT watching*') { $cautions.Add('Crash restart is on but nothing is watching. Restart the server, or turn crash-restart off and on.') }
    try { if (Test-MaintenanceRunning $Root) { $cautions.Add('Maintenance is running in another window or task. Wait for it to finish.') } } catch {}
    if ($free -ne 'unknown' -and [int]$free -lt 20) { $cautions.Add('Under 20 GiB free. Updates need that much. See cleanup.') }
    if ($state -like '*not confirmed*') { $cautions.Add('The last run ended without a verified save. Check the world, then use confirm.') }
    try {
        $copies = @(Get-OldVersionCopies $Root).Count
        if ($copies) { $cautions.Add("$copies old version copies kept from earlier updates. See cleanup.") }
    } catch {}
    foreach ($caution in $cautions) {
        $lines = @(Split-UiText $caution ([Math]::Max(20,$width - 7)))
        Write-Caution $lines[0]
        foreach ($line in $lines | Select-Object -Skip 1) { Write-Ui "       $line" 'amber' }
    }
}

# Folders that updates set aside. The current rollback copy, named previous, is never listed.
function Get-OldVersionCopies([string]$Root) {
    Get-ChildItem -LiteralPath $Root -Directory -Force -ErrorAction SilentlyContinue |
        Where-Object Name -CMatch '\Aretained-[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}\z'
}

function Show-About([string]$Source) {
    Show-Screen 'ABOUT'
    Write-Host $Product
    Write-Host 'Copyright (C) 2023-2026 WildCat Studio'
    Write-Host 'Licensed under the GNU General Public License version 3 only (GPL-3.0-only).'
    Write-Host 'There is no warranty. You may use, share and change this software under that licence.'
    foreach ($name in @('LICENSE','THIRD_PARTY.md')) {
        $file = Join-Path $Source $name
        if (Test-Path -LiteralPath $file) { Write-Host "$name`: $file" }
    }
    Write-Host 'Original project: https://github.com/djacidfx/Rust-Server-Installer'
    Write-Host "Website: $StudioSite"
    Write-Host "Donations are optional and unlock nothing: $SupportSite"
    Write-Host 'Independent community utility. Not affiliated with or endorsed by Facepunch Studios or Valve.'
}

function Set-UiAppearance {
    $preference = Get-UiPreference
    $choices = [ordered]@{
        mode = @('Display mode',@('auto','enhanced','classic','plain'))
        view = @('Menu view',@('beginner','all'))
        arrows = @('Arrow-key menu',@('off','on'))
        quips = @('Humour on long waits',@('on','off'))
    }
    foreach ($name in $choices.Keys) {
        $label,$values = $choices[$name]
        $list = (0..($values.Count-1) | ForEach-Object { "[$($_+1)] $($values[$_])" }) -join '  '
        $answer = "$(Read-Host "$label (now $($preference[$name])): $list, Enter keeps")".Trim()
        if (-not $answer) { continue }
        if ($answer -notmatch '^[1-9]$' -or [int]$answer -gt $values.Count) { Write-Caution "Not a choice. Keeping $($preference[$name])."; continue }
        $preference[$name] = $values[[int]$answer-1]
    }
    Save-UiPreference $preference
    Write-Good 'Saved for this Windows account. Redirected output and WILDCAT_PLAIN stay plain.'
}

function Open-Handbook {
    $book = Join-Path (Split-Path $PSScriptRoot) 'Rust_Server_Administrator_Handbook.html'
    Require (Test-Path -LiteralPath $book -PathType Leaf) 'Open the handbook in the complete installer package.'
    Write-Host "Open this file in a browser on your computer: $book"
    if ([Environment]::UserInteractive -and -not [Console]::IsInputRedirected) {
        Start-Process -FilePath $book
    }
}

function Get-ManagementFiles([string]$Source) {
    $files = @('Manage-RustServer.ps1','windows/Common.ps1','windows/Interface.ps1',
        'windows/Maintenance.ps1','windows/Lifecycle.ps1','windows/Update.ps1',
        'windows/ConsoleCommand.ps1','windows/ServerLaunch.ps1','windows/Theme.ps1','windows/Frameworks.ps1','windows/Plugins.ps1','windows/Diagnostics.ps1',
        'windows/Instances.ps1','windows/Doctor.ps1','windows/Config.ps1','windows/Console.ps1','windows/Players.ps1',
        'windows/Monitor.ps1','windows/Notify.ps1','windows/AutoUpdate.ps1',
        'windows/UpdateCenter.ps1','windows/UpdateRecover.ps1')
    foreach ($extra in @('windows/update-trust.json','Rust_Server_Administrator_Handbook.html','LICENSE','THIRD_PARTY.md')) {
        if (Test-Path -LiteralPath (Join-Path $Source $extra)) { $files += $extra }
    }
    return $files
}

# False when this package is newer or different from the copy the launchers and tasks run.
function Test-ManagementCurrent([string]$Root,[string]$Manager) {
    $source = Split-Path $Manager
    $tools = Join-Path $Root 'management'
    if (-not (Test-Path -LiteralPath $tools) -or
        [IO.Path]::GetFullPath($source) -eq [IO.Path]::GetFullPath($tools)) { return $true }
    foreach ($file in Get-ManagementFiles $source) {
        # Signing keys change through updates and do not make two copies of a version different,
        # except for the first ones: an installation without keys cannot receive signed updates.
        if ($file -eq 'windows/update-trust.json') {
            if ((Get-Command Test-UpdateTrustKeyed -ErrorAction Ignore) -and (Test-UpdateTrustKeyed (Join-Path $Source $file)) -and
                -not (Test-UpdateTrustKeyed (Join-Path $tools $file))) { return $false }
            continue
        }
        $installed = Join-Path $tools $file
        if (-not (Test-Path -LiteralPath $installed) -or
            (Get-FileHash -LiteralPath $installed).Hash -ne (Get-FileHash -LiteralPath (Join-Path $source $file)).Hash) { return $false }
    }
    return $true
}

function Update-Management([string]$Root,[string]$Manager,[string]$Identity) {
    if (Test-ManagementCurrent $Root $Manager) {
        Write-Host 'Nothing to upgrade. Run this from the newer installer package.'
        return
    }
    $installed = Join-Path $Root 'management/windows/Common.ps1'
    if ((Test-Path -LiteralPath $installed) -and
        [IO.File]::ReadAllText($installed) -match '(?m)^\$ManagementRevision = (\d+)') {
        Require ([int]$Matches[1] -le $ManagementRevision) 'The installed management scripts are newer than this package. Use the newer package.'
    }
    # With the same revision the version decides, for scripts the Update Center installed.
    if (Get-Command Test-InstalledManagementNewer -ErrorAction Ignore) {
        Require (-not (Test-InstalledManagementNewer $Root (Split-Path $Manager))) 'The installed management scripts are newer than this package. Use the newer package.'
    }
    Require ($null -eq (Get-ServerProcess)) 'Stop the server first.'
    Write-Host 'Replaces the management scripts that launchers and scheduled tasks run. The old copy is kept.'
    Require ((Read-Host "Type UPGRADE $Identity") -ceq "UPGRADE $Identity") 'Cancelled.'
    Require (-not @(Get-OpenLaunchers).Count) 'Close every server management window first, including any waiting for a key press.'
    $tools = Join-Path $Root 'management'
    $previous = Join-Path $Root ('management-previous-' + (Get-Date -Format 'yyyyMMdd-HHmmss-fff'))
    [IO.Directory]::Move($tools,$previous)
    $moved = @()
    $absent = @((Get-LauncherActions).Keys | Where-Object { -not (Test-Path -LiteralPath (Join-Path $Root "$_.bat")) })
    try {
        # A package brings newer signing keys only when it is itself newer. Otherwise keys are carried over:
        # the keys in force (Get-UpdateTrustInForce) or the installed ones, whichever came with the newer
        # release. They keep that release's revision, so the newer code beside them never lends them its own.
        $keys = Join-Path $previous 'windows/update-trust.json'
        if ((Test-Path -LiteralPath $keys) -and (Get-Command Get-UpdateTrustRevision -ErrorAction Ignore)) {
            $old = Get-UpdateCodeInfo $previous
            $new = Get-UpdateCodeInfo (Split-Path $Manager)
            $keyless = (Test-UpdateTrustKeyed $keys) -and -not (Test-UpdateTrustKeyed (Join-Path (Split-Path $Manager) 'windows/update-trust.json'))
            if ($keyless -or ((Test-UpdateTrustKeyed $keys) -and $old -and $new -and $new.Revision -le $old.Revision)) {
                $carry = [pscustomobject]@{Revision=[long](Get-UpdateTrustRevision $previous); Bytes=[IO.File]::ReadAllBytes($keys)}
                try { $force = Get-UpdateTrustInForce } catch { $force = $null }
                if ($force -and $force.Revision -gt $carry.Revision) {
                    $carry = [pscustomobject]@{Revision=$force.Revision; Bytes=[Text.UTF8Encoding]::new($false).GetBytes($force.Text)}
                }
                Set-UpdateTrustCopy $tools $carry.Bytes $carry.Revision
            }
        }
        # Launchers change between versions, so keep the old ones beside the old scripts.
        foreach ($name in (Get-LauncherActions).Keys) {
            $path = Join-Path $Root "$name.bat"
            if (Test-Path -LiteralPath $path) {
                Assert-Private $path
                [IO.File]::Move($path,(Join-Path $previous "$name.bat"))
                $moved += $name
            }
        }
        Install-Launchers $Root $Manager
    }
    catch {
        foreach ($name in @($moved) + @($absent)) {
            $path = Join-Path $Root "$name.bat"
            if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path -Force }
        }
        foreach ($name in $moved) { [IO.File]::Move((Join-Path $previous "$name.bat"),(Join-Path $Root "$name.bat")) }
        if (Test-Path -LiteralPath $tools) { [IO.Directory]::Move($tools,"$previous-incomplete") }
        [IO.Directory]::Move($previous,$tools)
        throw
    }
    Write-Host "Upgraded. Previous scripts are in $previous"
}

function Get-LauncherActions {
    @{StartServer='start'; StopServer='stop'; RestartServer='restart'; UpdateServer='update'
        WipeServer='wipe'; BackupServer='backup'; RestoreServer='restore'; ConfigureServer='edit'; OpenServerManager='menu'}
}

# Exit 0: nobody has set a policy, so Windows 11 refuses scripts. Exit 3: a chosen policy blocks them. Exit 1: neither.
function Get-PolicyProbe {
    "`$ErrorActionPreference='Stop'; `$c=@(Get-ExecutionPolicy -List | Where-Object { `$_.ExecutionPolicy -ne 'Undefined' }); if (-not `$c.Count) { exit 0 }; if (`$c[0].ExecutionPolicy -in @('Restricted','AllSigned')) { exit 3 }; exit 1"
}

# cmd reads a batch file as it runs it, so replacing one under an open window can repeat its action.
function Get-OpenLaunchers {
    $names = (Get-LauncherActions).Keys -join '|'
    @(Get-CimInstance Win32_Process -Filter "Name='cmd.exe'" | Where-Object { $_.CommandLine -match "\b($names)\.bat" })
}

function Get-LauncherContent([string]$Action) {
    $lines = @('@echo off','setlocal DisableDelayedExpansion','set "PSModulePath="',
        'set "ps=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"',
        'if exist "%ProgramFiles%\PowerShell\7\pwsh.exe" set "ps=%ProgramFiles%\PowerShell\7\pwsh.exe"',
        'set "policy="',
        ('"%ps%" -NoProfile -NonInteractive -Command "' + (Get-PolicyProbe) + '" >nul 2>nul'),
        'set "check=%errorlevel%"',
        'if "%check%"=="0" set "policy=-ExecutionPolicy RemoteSigned"',
        'if "%check%"=="0" echo Windows has no script setting yet. These installer scripts are allowed for this window only. Nothing on your PC is changed.',
        'if "%check%"=="3" echo A script setting on this PC blocks these scripts, and it is left in charge. See Scripts are blocked in windows\README.md of the installer folder, or ask your administrator.',
        ('"%ps%" -NoProfile %policy% -File "%~dp0management\Manage-RustServer.ps1" ' + $Action + ' -InstallRoot "%~dp0."'),
        'set "result=%errorlevel%"','pause','exit /b %result%')
    return ($lines -join "`r`n") + "`r`n"
}

function Install-Launchers([string]$Root,[string]$Manager) {
    $source = Split-Path $Manager
    $tools = Join-Path $Root 'management'
    Require (-not (Test-Path -LiteralPath (Join-Path $tools 'update/journal.json'))) 'An update of these management scripts was interrupted. Run update-center status first; it puts them right.'
    if (Get-Command Test-InstalledManagementNewer -ErrorAction Ignore) {
        Require (-not (Test-InstalledManagementNewer $Root $source)) 'The installed management scripts are newer than this package. Use the newer package.'
    }
    foreach ($dir in @($tools,(Join-Path $tools 'windows'))) {
        if (-not (Test-Path -LiteralPath $dir)) { [IO.Directory]::CreateDirectory($dir) | Out-Null }
        Assert-Private $dir
    }
    foreach ($file in Get-ManagementFiles $source) {
        $src = Join-Path $source $file
        $dest = Join-Path $tools $file
        if (-not (Test-Path -LiteralPath $dest)) {
            # Keys carried over to newer code keep the revision they came with wherever the scripts are
            # copied from (clone, launchers, an upgrade from another server's copy), so the mark goes with them.
            $credit = $null
            if ($file -eq 'windows/update-trust.json' -and (Get-Command Get-UpdateTrustRevision -ErrorAction Ignore)) {
                $info = Get-UpdateCodeInfo $source
                $credit = Get-UpdateTrustRevision $source
                if (-not $info -or $null -eq $credit -or $credit -ge [long]$info.Revision) { $credit = $null }
            }
            if ($null -ne $credit) {
                Set-UpdateTrustCopy $tools ([IO.File]::ReadAllBytes($src)) $credit
                Assert-Private (Join-Path $tools 'windows\update-trust.revision')
            } else { [IO.File]::Copy($src,$dest,$false) }
        }
        Assert-Private $dest
        if ($file -eq 'windows/update-trust.json') { continue }
        Require ((Get-FileHash -LiteralPath $src).Hash -eq (Get-FileHash -LiteralPath $dest).Hash) "Preserving different file $dest"
    }
    $actions = Get-LauncherActions
    foreach ($entry in $actions.GetEnumerator()) {
        $path = Join-Path $Root ($entry.Key + '.bat')
        $content = Get-LauncherContent $entry.Value
        if (-not (Test-Path -LiteralPath $path)) {
            $stream = [IO.File]::Open($path,'CreateNew','Write','None')
            try {
                $bytes = [Text.Encoding]::ASCII.GetBytes($content)
                $stream.Write($bytes,0,$bytes.Length)
            } finally { $stream.Dispose() }
        }
        Assert-Private $path
        Require ([IO.File]::ReadAllText($path) -ceq $content) "Preserving different launcher $path"
    }
    # Newer keys installed here must also reach the Update Center's records and its scheduled copy.
    if (Get-Command Register-UpdateInstall -ErrorAction Ignore) { Register-UpdateInstall $tools }
    Write-Host "Management launchers ready in $Root"
}
