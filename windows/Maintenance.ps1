# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2023-2026 WildCat Studio
. "$PSScriptRoot/Config.ps1"
function Get-Roles([string]$Directory,[string]$Remove) {
    $users = Join-Path $Directory 'users.cfg'
    if (-not (Test-Path -LiteralPath $users)) { Write-Host 'No role file yet.'; return }
    Assert-Private $users
    $encoding = [Text.UTF8Encoding]::new($false,$true)
    $lines = [regex]::Split($encoding.GetString([IO.File]::ReadAllBytes($users)), '(?<=\n)')
    $found = $false
    $remaining = foreach ($line in $lines) {
        if ($line.TrimStart([char]0xfeff) -match '^\s*(ownerid|moderatorid)\s+"?([0-9]{17})"?(\s|$)') {
            Write-Host "$($Matches[1]) $($Matches[2])"
            if ($Matches[2] -eq $Remove) { $found = $true; continue }
        }
        $line
    }
    if (-not $Remove) { return }
    Require $found 'No matching role.'
    Require ((Read-Host "Type REMOVE $Remove") -ceq "REMOVE $Remove") 'Cancelled.'
    New-IdentityBackup $InstallRoot $identityDir
    $tmp = Join-Path $Directory ([guid]::NewGuid().ToString())
    [IO.File]::WriteAllText($tmp,($remaining -join ''),$encoding)
    [IO.File]::Replace($tmp,$users,($tmp+'.previous'))
}

function Reset-World($Config,[string]$Live,[string]$Root,[string]$Kind,[switch]$Scheduled,$NextWorld) {
    Assert-Settings $Config
    Assert-CleanStop $Root
    Require ($Kind -cin @('map','blueprints','both')) 'Choose map, blueprints or both.'
    $id = $Config.Identity
    Require ($Live -eq (Join-Path $Root "game/server/$id")) 'Wrong identity.'
    $before = Get-SnapshotManifest $Live
    # Only saves named after the current map, and after the world a rotation moves to, so that one
    # starts fresh too. Saves from other worlds stay.
    # A blueprint wipe touches no world save, so it needs no save name.
    $maps = @()
    if ($Kind -ne 'blueprints') {
        $maps = @(Get-WorldSavePattern $Config)
        if ($NextWorld) { $maps += Get-WorldSavePattern $NextWorld }
    }
    $bp = '^player\.blueprints\.[0-9]+\.db(-wal|-shm|-journal)?\z'
    $names = @($before.Keys | Where-Object {
        $file = $_
        $before[$file] -is [string] -and (($Kind -ne 'blueprints' -and @($maps | Where-Object { $file -cmatch $_ }).Count) -or
            ($Kind -ne 'map' -and $file -cmatch $bp))
    })
    Require ($names.Count -gt 0 -or $NextWorld) 'No matching saves.'
    Write-Host 'Reset world entities and/or learned blueprints. Terrain, other data and roles stay.'
    foreach ($name in $names) { Write-Host (Join-Path $Live $name) }
    if ($NextWorld) {
        Write-Host "Map rotation: after this wipe the server uses $(Format-World $NextWorld)."
        Write-Host 'Any saves of that map are deleted too, so it starts fresh. They are in the list above and in the backup.'
    }
    Require ($Scheduled -or (Read-Host "Type WIPE $Kind $id") -ceq "WIPE $Kind $id") 'Cancelled.'
    New-IdentityBackup $Root $Live
    $work = Join-Path $Root ([guid]::NewGuid().ToString())
    New-Item -ItemType Directory -Path $work | Out-Null
    $stage = Join-Path $work 'staged'
    $old = Join-Path $work 'previous'
    Copy-Item -LiteralPath $Live -Destination $stage -Recurse -Force
    $original = $before | ConvertTo-Json -Depth 100 -Compress
    Require ((Get-SnapshotManifest $stage | ConvertTo-Json -Depth 100 -Compress) -ceq $original) 'Staging failed.'
    foreach ($name in $names) {
        Remove-Item -LiteralPath (Join-Path $stage $name) -Force
        $before.Remove($name)
    }
    $expected = $before | ConvertTo-Json -Depth 100 -Compress
    Require ((Get-SnapshotManifest $stage | ConvertTo-Json -Depth 100 -Compress) -ceq $expected) 'Reset failed.'
    Require ((Get-SnapshotManifest $Live | ConvertTo-Json -Depth 100 -Compress) -ceq $original) 'Live data changed.'
    Require ($null -eq (Get-ServerProcess)) 'Stop the server first.'
    $record = Join-Path $Root 'wipe-pending.json'
    Write-JsonFile $record ([ordered]@{Identity=$id; Work=(Split-Path $work -Leaf)})
    [IO.Directory]::Move($Live,$old)
    try { [IO.Directory]::Move($stage,$Live) }
    catch { [IO.Directory]::Move($old,$Live); Remove-Item -LiteralPath $record -Force; throw }
    Remove-Item -LiteralPath $record -Force
    Write-Host "Reset verified. Prior data retained at $old"
}

# Asks Steam for the published build and records the answer for the dashboard.
function Get-BuildState([string]$Branch,[string]$Game,[string]$Steam) {
    $manifest = Join-Path $Game 'steamapps/appmanifest_258550.acf'
    Assert-Private $manifest
    $local = [regex]::Match((Get-Content -Raw -LiteralPath $manifest),'"buildid"\s+"([0-9]+)"').Groups[1].Value
    Require ($local.Length -gt 0) 'Cannot identify the installed Steam build.'
    Assert-Private $Steam
    $program = Join-Path $Steam 'steamcmd.exe'
    Assert-Private $program
    $data = Use-SteamLock $Steam {
        Push-Location -LiteralPath $Steam
        try {
            $text = & $program '+login' 'anonymous' '+app_info_update' '1' '+app_info_print' '258550' '+quit' | Out-String
            Require ($LASTEXITCODE -eq 0) 'Steam metadata unavailable.'
            $text
        } finally { Pop-Location }
    }
    $key = if ($Branch -eq 'stable') { 'public' } else { 'staging' }
    $remote = [regex]::Match($data,('"' + $key + '"\s*\{[^{}]*?"buildid"\s*"([0-9]+)"')).Groups[1].Value
    Require ($remote.Length -gt 0) 'No published build information for this branch.'
    $updated = [regex]::Match($data,('"' + $key + '"\s*\{[^{}]*?"timeupdated"\s*"([0-9]+)"')).Groups[1].Value
    # The dashboard shows this result with its date instead of asking Steam on every screen.
    $note = Join-Path (Split-Path $Game) 'update-check.json'
    if (Test-Path -LiteralPath $note) { Assert-Private $note }
    [ordered]@{Checked=(Get-Date -Format 'yyyy-MM-dd'); Installed=$local; Latest=$remote} |
        ConvertTo-Json | Set-Content -LiteralPath $note -Encoding ASCII
    return [pscustomobject]@{Installed=$local; Latest=$remote; Updated=$updated}
}

function Show-Build([string]$Branch,[string]$Game,[string]$Steam) {
    $state = Get-BuildState $Branch $Game $Steam
    $local = $state.Installed
    $remote = $state.Latest
    Write-Host "Installed build $local. Steam $Branch build $remote."
    if ($local -eq $remote) { Write-Host 'Build IDs match.' } else { Write-Host 'Builds differ. Review before updating.' }
}

function Set-CustomMap($Current,[string]$File,[string]$WorkFolder,[string]$Url) {
    Require ($null -eq (Get-ServerProcess)) 'Stop the server first.'
    Write-Host "Current map: $(Format-World $Current)"
    if (-not $Url) { $Url = "$(Read-Host 'Direct https .map link, the word procedural, or Enter to cancel')".Trim() }
    if (-not $url) { return }
    $new = Copy-Settings $Current
    if ($url -eq 'procedural') {
        Require ([bool](Get-MapUrl $Current)) 'The server already uses a procedural map.'
        $new.MapUrl = ''
    } else {
        Assert-MapUrl $url
        Assert-OwnSaveName $url
        $digest = Read-Host 'Expected SHA-256 from the map author, or Enter to skip'
        Require ($null -ne $digest) 'Cancelled.'
        $expected = $digest.Trim().ToLowerInvariant()
        $digest = Get-MapDigest $url $WorkFolder
        Require (-not $expected -or $expected -ceq $digest) 'The map does not match the expected digest.'
        Write-Host "Map downloaded. SHA-256 $digest"
        $before = Get-MapFingerprint $WorkFolder $url
        if ($before -and $before -cne $digest) { Write-Warning 'The file at this link differs from the one accepted before. Confirming accepts the new one.' }
        Write-Warning 'Players download this link too, so keep it online and unchanged. Maps built for the RustEdit extension need it, and this installer does not provide it.'
        $new.MapUrl = $url
    }
    Publish-Settings $WorkFolder $File $Current $new $(if ($new.MapUrl) { 'custom map' } else { 'procedural map' }) 'MAP'
    if ($new.MapUrl) { Set-MapFingerprint $WorkFolder $new.MapUrl $digest }
}

function Set-Maintenance([string]$Root,[string]$Script,[string]$Operation) {
    Require ($Operation -cin @('backup','start')) 'Unknown task.'
    Require ($Script -notmatch '["\r\n%]') 'Move the manager to a local path without quotes or percent signs.'
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $task = 'WildCat Rust ' + $identity.User.Value + ' ' + [IO.Path]::GetFileName($Root) + ' ' + $Operation
    $program = (Get-Process -Id $PID).Path
    $tail = '-File "' + $Script + '" ' + $Operation + ' -InstallRoot "' + $Root + '"'
    $arguments = '-NoProfile -NonInteractive ' + (Get-PolicyArgument) + $tail
    $existing = @(Get-ScheduledTask | Where-Object { $_.TaskName -eq $task })
    if ($existing.Count) {
        Require ($existing.Count -eq 1 -and $existing[0].Actions.Count -eq 1 -and
            $existing[0].Actions[0].Execute -in @(Get-KnownTaskPrograms) -and $existing[0].Actions[0].Arguments -cin @(Get-KnownTaskArguments $tail)) 'A different task already uses that name.'
        Show-TaskPolicyWarning $existing[0].Actions[0].Arguments
        Show-TaskProgramWarning $existing[0].Actions[0].Execute
        if ((Read-Host "Type REMOVE to unregister $task") -ceq 'REMOVE') {
            Unregister-ScheduledTask -InputObject $existing[0] -Confirm:$false
        }
        return
    }
    if ($Operation -eq 'backup') {
        Write-Host 'Daily at 04:00 while signed in. A running server blocks the backup. Copies accumulate.'
        $trigger = New-ScheduledTaskTrigger -Daily -At '04:00'
    } else {
        Write-Host 'Start Rust when this Windows account signs in.'
        $trigger = New-ScheduledTaskTrigger -AtLogOn -User $identity.Name
    }
    Write-Host "Keep your trusted installer folder in place. Task $task"
    Show-TaskPolicyNotice
    if ((Read-Host 'Type ENABLE to register this task') -cne 'ENABLE') { return }
    $principal = New-ScheduledTaskPrincipal -UserId $identity.Name -LogonType Interactive -RunLevel Limited
    $action = New-ScheduledTaskAction -Execute $program -Argument $arguments
    $settings = New-ScheduledTaskSettingsSet -MultipleInstances IgnoreNew -ExecutionTimeLimit ([TimeSpan]::Zero)
    Register-ScheduledTask -TaskName $task -Action $action -Principal $principal -Trigger $trigger -Settings $settings | Out-Null
}

function Test-WipeDay($Plan,[datetime]$Day) {
    $start = [datetime]::ParseExact($Plan.First,'yyyy-MM-dd',[cultureinfo]::InvariantCulture)
    $elapsed = ($Day.Date - $start).Days
    if ($elapsed -lt 0 -or $Day.ToString('yyyy-MM-dd',[cultureinfo]::InvariantCulture) -le $Plan.Last) { return $false }
    if ($Plan.Days -eq 0) { return $Day.Day -eq $start.Day }
    return ($elapsed % $Plan.Days) -eq 0
}

function Assert-WipePlan($Plan,$Config) {
    Require ($Plan.Identity -ceq $Config.Identity -and $Plan.Seed -eq $Config.Seed -and
        $Plan.WorldSize -eq $Config.WorldSize -and $Plan.Branch -ceq $Config.Branch -and
        $Plan.Root -ceq $Config.InstallRoot -and
        $(if ($Plan.PSObject.Properties['Map']) { [string]$Plan.Map } else { '' }) -ceq (Get-MapUrl $Config) -and $Plan.Zone -ceq [TimeZoneInfo]::Local.Id -and
        $Plan.Scope -cin @('map','blueprints','both') -and $Plan.Enabled -is [bool] -and
        $Plan.Days -is [ValueType] -and "$($Plan.Days)" -cmatch '\A[0-9]{1,3}\z' -and
        $Plan.Days -le 365 -and $Plan.Time -cmatch '\A([01][0-9]|2[0-3]):[0-5][0-9]\z') 'Schedule mismatch. Check world, time zone and settings.'
    $null = [datetime]::ParseExact($Plan.First,'yyyy-MM-dd',[cultureinfo]::InvariantCulture)
    if ($Plan.Last) { $null = [datetime]::ParseExact($Plan.Last,'yyyy-MM-dd',[cultureinfo]::InvariantCulture) }
}

function Save-WipePlan($Plan,[string]$Path) {
    $temp = $Path + '.' + [guid]::NewGuid().ToString()
    [IO.File]::WriteAllText($temp,($Plan | ConvertTo-Json))
    Assert-Private $temp
    if (Test-Path -LiteralPath $Path) {
        Assert-Private $Path
        [IO.File]::Replace($temp,$Path,"$temp.previous")
    } else { [IO.File]::Move($temp,$Path) }
}

function Invoke-DueWipe($Config,[string]$Live,[datetime]$Now) {
    $root = $Config.InstallRoot
    $path = Join-Path $root 'wipe.json'
    Assert-Private $path
    $plan = Get-Content -Raw -LiteralPath $path | ConvertFrom-Json
    Assert-WipePlan $plan $Config
    if (-not $plan.Enabled -or $plan.Time -cne $Now.ToString('HH:mm',[cultureinfo]::InvariantCulture) -or
        -not (Test-WipeDay $plan $Now)) { return }
    $plan.Last = $Now.ToString('yyyy-MM-dd',[cultureinfo]::InvariantCulture)
    Save-WipePlan $plan $path
    $history = Join-Path $root 'wipe-history.log'
    if (Test-Path -LiteralPath $history) { Assert-Private $history }
    $record = "$($plan.Last) $($plan.Time) $($plan.Zone) $($plan.Identity) $($plan.Scope)"
    Add-Content -LiteralPath $history -Value "$record started"
    try {
        Require ($null -eq (Get-ServerProcess)) 'Skipped. Stop the server before scheduled maintenance.'
        Invoke-Wipe $Config $Live $root $plan.Scope -Scheduled
    } catch {
        Add-Content -LiteralPath $history -Value "$record stopped or skipped"
        throw
    }
    Add-Content -LiteralPath $history -Value "$record completed"
}

# The guided recovery for an interrupted wipe.
function Repair-Wipe([string]$Root,[string]$Identity) {
    $record = Get-WipeRecord $Root
    Require ($null -ne $record) 'No interrupted wipe to recover.'
    Assert-Private $record.Old
    Write-Host 'A wipe was interrupted. The world folder from before it, with its saves, can go back to'
    Write-Host "$($record.Live). The wipe then has not happened; run it again if you still want it."
    Require ("$(Read-Host "Type RECOVER $Identity")" -ceq "RECOVER $Identity") 'Cancelled.'
    [IO.Directory]::Move($record.Old,$record.Live)
    Remove-Item -LiteralPath $record.File -Force
    Write-Good 'Recovered. Start the server and check the world.'
}

# True when a scheduled wipe belongs to this day. Unreadable settings count as due.
function Test-WipeDueOn([string]$Root,[datetime]$Now = (Get-Date)) {
    $path = Join-Path $Root 'wipe.json'
    if (-not (Test-Path -LiteralPath $path)) { return $false }
    try {
        $plan = Get-Content -Raw -LiteralPath $path | ConvertFrom-Json
        # The attempt records its date before it can fail, so that is not what decides here.
        $plan.Last = ''
        return [bool]($plan.Enabled -and (Test-WipeDay $plan $Now))
    } catch { return $true }
}

# For the scheduled run: whatever stopped it, a wipe due today that did not happen is announced.
function Send-MissedWipeNotice([string]$Root,[datetime]$Now = (Get-Date)) {
    if (Test-WipeDueOn $Root $Now) { Send-Notice $Root 'wipe-failed' }
}

function Get-NextWipeTime($Plan,[datetime]$Now) {
    $time = [datetime]::ParseExact($Plan.Time,'HH:mm',[cultureinfo]::InvariantCulture).TimeOfDay
    $day = $Now.Date.Add($time)
    for ($i=0; $i -lt 732; $i++) {
        if ($day -gt $Now -and -not [TimeZoneInfo]::Local.IsInvalidTime($day) -and (Test-WipeDay $Plan $day)) { return $day }
        $day = $day.AddDays(1)
    }
}

function Test-DueTask([string]$Root) {
    $sid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    $name = 'WildCat Rust ' + $sid + ' ' + [IO.Path]::GetFileName($Root) + ' due'
    return [bool]@(Get-ScheduledTask -ErrorAction Stop | Where-Object { $_.TaskName -eq $name }).Count
}

function Set-WipeSchedule($Config,[string]$Manager) {
    $root = $Config.InstallRoot
    $path = Join-Path $root 'wipe.json'
    $zone = [TimeZoneInfo]::Local
    $now = Get-Date
    $plan = $null
    if (Test-Path -LiteralPath $path) {
        Assert-Private $path
        $plan = Get-Content -Raw -LiteralPath $path | ConvertFrom-Json
        Write-Host ($plan | ConvertTo-Json)
        Write-Host 'Disable before replacing an existing plan.'
    }
    Write-Host "Only while signed in and stopped. Host time zone $($zone.Id). Missed times skipped. Restart manually."
    Write-Host 'Map resets entities. Blueprints reset learned recipes. Warn players and keep independent backups.'
    Write-Host 'Rust updates can force a separate world reset. Every scheduled wipe requires a verified backup.'
    $sid = [Security.Principal.WindowsIdentity]::GetCurrent()
    $name = 'WildCat Rust ' + $sid.User.Value + ' ' + [IO.Path]::GetFileName($root) + ' due'
    $program = (Get-Process -Id $PID).Path
    $tail = '-File "' + $Manager + '" due -InstallRoot "' + $root + '"'
    $arguments = '-NoProfile -NonInteractive ' + (Get-PolicyArgument) + $tail
    $existing = @(Get-ScheduledTask | Where-Object { $_.TaskName -eq $name })
    if ($existing.Count) {
        Require ($existing.Count -eq 1 -and $existing[0].Actions.Count -eq 1 -and
            $existing[0].Actions[0].Execute -in @(Get-KnownTaskPrograms) -and $existing[0].Actions[0].Arguments -cin @(Get-KnownTaskArguments $tail)) 'Different task. Review Task Scheduler.'
        Show-TaskPolicyWarning $existing[0].Actions[0].Arguments
        Show-TaskProgramWarning $existing[0].Actions[0].Execute
        Write-Host "Daily check task $($existing[0].State)"
    }
    $choice = Read-Host 'new, pause, resume, disable, history, next or Enter to cancel'
    if ($choice -eq 'history') {
        $history = Join-Path $root 'wipe-history.log'
        if (Test-Path -LiteralPath $history) { Assert-Private $history; Get-Content -LiteralPath $history -Tail 50 }
        return
    }
    if ($choice -in @('pause','disable') -and $plan) {
        if ((Read-Host "Type $($choice.ToUpperInvariant()) to confirm") -cne $choice.ToUpperInvariant()) { return }
        $plan.Enabled = $false
        Save-WipePlan $plan $path
        if ($choice -eq 'disable') {
            if ($existing.Count) { Unregister-ScheduledTask -InputObject $existing[0] -Confirm:$false }
            [IO.File]::Move($path,$path + '.disabled-' + [guid]::NewGuid().ToString())
        }
        return
    }
    if ($choice -eq 'new') {
        Require (-not $plan -and -not $existing.Count) 'Disable the previous plan first.'
        $interval = Read-Host 'weekly, biweekly, monthly or number of days (1-365)'
        $days = @{weekly=7;biweekly=14;monthly=0}[$interval]
        if ($null -eq $days) {
            Require ($interval -cmatch '\A[1-9][0-9]{0,2}\z') 'Invalid interval.'
            $days = [int]$interval
        }
        $plan = [pscustomobject]@{First=(Read-Host 'First date YYYY-MM-DD sets weekday or day of month')
            Time=(Read-Host 'Local time HH:MM'); Scope=(Read-Host 'map, blueprints or both'); Days=$days
            Last=''; Enabled=$false; Zone=$zone.Id; Identity=$Config.Identity; WorldSize=$Config.WorldSize
            Seed=$Config.Seed; Root=$root; Branch=$Config.Branch; Map=(Get-MapUrl $Config)}
        $first = [datetime]::ParseExact($plan.First,'yyyy-MM-dd',[cultureinfo]::InvariantCulture)
        Require ($first -ge $now.Date -and $first -le $now.Date.AddDays(365)) 'Choose a date in the next year.'
    } elseif ($choice -notin @('next','resume') -or -not $plan) { return }
    Assert-WipePlan $plan $Config
    $rotation = @((Read-MapBook $root).Rotation)
    if ($plan.Scope -ne 'blueprints' -and $rotation.Count) {
        Write-Host "Map rotation is on: each map wipe moves to the next of $($rotation -join ', ')."
        Write-Host 'Each of those wipes also deletes the saves of the map being switched to, so that it starts fresh.'
    }
    $time = [datetime]::ParseExact($plan.Time,'HH:mm',[cultureinfo]::InvariantCulture).TimeOfDay
    $day = Get-NextWipeTime $plan $now
    Require ($null -ne $day) 'No valid date in two years.'
    Write-Host "Next eligible time $day $($zone.Id) | $root | $($plan.Scope) | interval $($plan.Days) days (0 means monthly)"
    if ($choice -eq 'next') { return }
    $phrase = "SCHEDULE $($plan.Scope) $($plan.Identity)"
    if (-not $existing.Count) { Show-TaskPolicyNotice }
    if ((Read-Host "Type $phrase to approve recurring wipes") -cne $phrase) { return }
    if (-not $existing.Count) {
        $trigger = New-ScheduledTaskTrigger -Daily -At ($now.Date.Add($time))
        $principal = New-ScheduledTaskPrincipal -UserId $sid.Name -LogonType Interactive -RunLevel Limited
        $action = New-ScheduledTaskAction -Execute $program -Argument $arguments
        $settings = New-ScheduledTaskSettingsSet -MultipleInstances IgnoreNew -ExecutionTimeLimit ([TimeSpan]::Zero)
        Save-WipePlan $plan $path
        Register-ScheduledTask -TaskName $name -Action $action -Principal $principal -Trigger $trigger -Settings $settings | Out-Null
    }
    $plan.Enabled = $true
    Save-WipePlan $plan $path
}

function Show-TaskStatus([string]$Root) {
    try {
        $sid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
        $prefix = 'WildCat Rust ' + $sid + ' ' + [IO.Path]::GetFileName($Root) + ' '
        $tasks = @(Get-ScheduledTask -ErrorAction Stop)
        foreach ($operation in @('start','backup','due','autoupdate')) {
            $matchesForTask = @($tasks | Where-Object { $_.TaskName -eq ($prefix + $operation) })
            if (-not $matchesForTask.Count) { Write-Host "$operation task off"; continue }
            foreach ($task in $matchesForTask) {
                $info = Get-ScheduledTaskInfo -InputObject $task -ErrorAction Stop
                Write-Host "$operation task $($task.State) | next check $($info.NextRunTime) | last result $($info.LastTaskResult)"
            }
        }
        $path = Join-Path $Root 'wipe.json'
        if (Test-Path -LiteralPath $path) {
            Assert-Private $path
            $plan = Get-Content -LiteralPath $path -Raw | ConvertFrom-Json
            Write-Host "Wipe enabled $($plan.Enabled) | $($plan.Scope) | $($plan.Time) $($plan.Zone) | see wipes for next eligible date."
        }
    } catch { Write-Warning 'Could not verify maintenance. Check Task Scheduler and the wipes menu.' }
}
