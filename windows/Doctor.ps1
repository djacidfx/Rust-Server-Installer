# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2023-2026 WildCat Studio
# Server Doctor and support report. Read only: nothing is changed, stopped or sent anywhere.
# Check texts are fixed wording with numbers, so the support report can repeat them.

function New-Check([string]$Status,[string]$Name,[string]$Detail,[string]$Next = '') {
    return [pscustomobject]@{Status=$Status; Name=$Name; Detail=$Detail; Next=$Next}
}

# A check that cannot run says so instead of stopping the others.
function Invoke-Check([string]$Name,[scriptblock]$Check) {
    try { & $Check }
    catch { New-Check 'WARN' $Name 'This could not be checked from this account.' 'Run doctor again. If it repeats, send a support report.' }
}

function Get-DoctorChecks([string]$Root,[string]$Manager) {
    # Get-ServerProcess and Test-Listening read these names.
    $c = $null
    $exe = Join-Path $Root 'game\RustDedicated.exe'
    Invoke-Check 'Disk' {
        $free = [Math]::Floor([IO.DriveInfo]::new([IO.Path]::GetPathRoot($Root)).AvailableFreeSpace/1GB)
        if ($free -lt 5) { New-Check 'FAIL' 'Disk' "$free GiB free. Saves and backups may fail." 'Free space now. cleanup deletes old version copies.' }
        elseif ($free -lt 20) { New-Check 'WARN' 'Disk' "$free GiB free. Updates need 20 GiB." 'Free space before the next update. See cleanup.' }
        else { New-Check 'PASS' 'Disk' "$free GiB free." }
    }
    Invoke-Check 'Memory' {
        $total = [Math]::Round((Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory/1GB)
        if ($total -lt 8) { New-Check 'FAIL' 'Memory' "$total GiB installed. That is too little for a Rust server." 'Use a PC with 12 GiB or more.' }
        elseif ($total -lt 12) { New-Check 'WARN' 'Memory' "$total GiB installed." 'Keep the world at 3000 or smaller and close other programs.' }
        else { New-Check 'PASS' 'Memory' "$total GiB installed." }
    }
    try {
        $file = Join-Path $Root 'server-config.json'
        Assert-Private $file
        $loaded = Read-ServerConfig $file
        Require ($loaded.InstallRoot -eq $Root) 'other folder'
        $c = $loaded
    } catch {}
    if (-not $c) {
        if (Test-Path -LiteralPath (Join-Path $Root 'uninstalled-server.json')) {
            New-Check 'FAIL' 'Settings' 'This server was uninstalled. Its world and backups were kept.' 'To remove the data too, open Start-Installer.bat, choose Manage and enter this folder name.'
        } elseif (Test-Path -LiteralPath (Join-Path $Root 'clone-unfinished.json')) {
            New-Check 'FAIL' 'Settings' 'A clone into this folder did not finish.' 'Run uninstall for this folder to remove it, then clone again.'
        } else { New-Check 'FAIL' 'Settings' 'server-config.json is missing, unreadable or has a value that is not allowed.' 'Run config to restore an earlier configuration.' }
        return
    }
    New-Check 'PASS' 'Settings' 'The settings are valid.'
    if (Test-SwitchInterrupted $Root) { New-Check 'FAIL' 'Version switch' 'An update or rollback was interrupted and the game folder is missing.' 'Run rollback to put the earlier installation back.' }
    if (Get-WipeRecord $Root) { New-Check 'FAIL' 'Wipe' 'A wipe was interrupted and the world folder is missing.' 'Run wipe to put back the world from before it.' }
    $gameDir = Join-Path $Root 'game'
    $identityDir = Join-Path $gameDir "server/$($c.Identity)"
    Invoke-Check 'Files' {
        $missing = @(foreach ($name in @('game/RustDedicated.exe','steamcmd/steamcmd.exe',"game/server/$($c.Identity)/cfg/server.cfg",'management/Manage-RustServer.ps1')) {
            if (-not (Test-Path -LiteralPath (Join-Path $Root $name) -PathType Leaf)) { ($name -split '/')[-1] } })
        if ($missing.Count) { New-Check 'FAIL' 'Files' "Missing: $($missing -join ', ')." 'update restores game files; launchers restores the management copy.' }
        else { New-Check 'PASS' 'Files' 'The server program, SteamCMD, settings file and management copy are present.' }
    }
    Invoke-Check 'Launchers' {
        $gone = @((Get-LauncherActions).Keys | Where-Object { -not (Test-Path -LiteralPath (Join-Path $Root "$_.bat")) })
        if ($gone.Count) { New-Check 'WARN' 'Launchers' "$($gone.Count) launcher files are missing." 'Run launchers.' }
        else { New-Check 'PASS' 'Launchers' 'All launcher files are present.' }
    }
    Invoke-Check 'Private files' {
        try {
            foreach ($path in @($Root,$gameDir,$identityDir,(Join-Path $identityDir 'cfg'),(Join-Path $identityDir 'cfg/server.cfg'))) {
                if (Test-Path -LiteralPath $path) { Assert-Private $path }
            }
            New-Check 'PASS' 'Private files' 'Only your account and Windows can use the private files.'
        } catch { New-Check 'FAIL' 'Private files' 'A private file or folder is a link or can be used by another account.' 'Review its Security tab. Management refuses it until then.' }
    }
    Invoke-Check 'Server credential' {
        $secret = Join-Path $identityDir 'cfg/server.cfg'
        if ((Get-Content -Raw -LiteralPath $secret) -cmatch '\Arcon\.password "[a-f0-9]{64}"\r?\n\z') { New-Check 'PASS' 'Server credential' 'server.cfg is as setup made it.' }
        else { New-Check 'FAIL' 'Server credential' 'server.cfg was changed. Management actions will refuse to run.' 'Remove the added lines; put settings in serverauto.cfg instead.' }
    }
    Invoke-Check 'Management copy' {
        if (Test-ManagementCurrent $Root $Manager) { New-Check 'PASS' 'Management copy' 'The installed scripts match the ones running this check.' }
        else { New-Check 'WARN' 'Management copy' 'The installed scripts differ from this package.' 'Stop the server, then run upgrade from the newer package.' }
    }
    $process = $null
    $known = $true
    try { $process = Get-ServerProcess } catch { $known = $false }
    Invoke-Check 'Server' {
        if (-not $known) { New-Check 'WARN' 'Server' 'Whether the server runs could not be confirmed.' 'Check Task Manager.' }
        elseif (-not $process) { New-Check 'PASS' 'Server' 'Stopped.' }
        elseif (Test-Listening $process) { New-Check 'PASS' 'Server' 'Running with its game ports open.' }
        else { New-Check 'WARN' 'Server' 'Running, but the game ports are not open yet.' 'World generation takes minutes. If it stays so, read server.log.' }
    }
    Invoke-Check 'Ports' {
        $problems = @(Get-PortReport $c $process | Where-Object { $_ -like '*PROBLEM*' })
        $others = @(Get-Installations (Split-Path $Root) | Where-Object { $_.Root -ne $Root })
        $mine = @([int]$c.GamePort,[int]$c.QueryPort,[int]$c.RconPort)
        $shared = @($others | Where-Object { @(@($_.GamePort,$_.QueryPort,$_.RconPort) | Where-Object { $_ -in $mine }).Count })
        if ($problems.Count) { New-Check 'FAIL' 'Ports' "$($problems.Count) port problem(s) with UDP $($c.GamePort), UDP $($c.QueryPort) or TCP $($c.RconPort)." 'Run network for details.' }
        elseif ($shared.Count) { New-Check 'WARN' 'Ports' 'Another server on this account uses the same ports.' 'Only one of them can run at a time. See list.' }
        else { New-Check 'PASS' 'Ports' "No conflict on UDP $($c.GamePort), UDP $($c.QueryPort) or TCP $($c.RconPort)." }
    }
    Invoke-Check 'Firewall' {
        if ($c.Bind -eq '127.0.0.1') { return New-Check 'PASS' 'Firewall' 'Only this computer can join, so no rule is needed.' }
        $rules = @(Get-InboundRules $exe)
        if (@($rules | Where-Object { "$($_.Action)" -eq 'Block' }).Count) { New-Check 'FAIL' 'Firewall' 'An inbound rule blocks the server program.' 'Ask an administrator to remove the Block rule. See network.' }
        elseif (-not $rules.Count) { New-Check 'WARN' 'Firewall' 'No inbound rule names this server.' 'For LAN or internet play, run network for the rule to add.' }
        else { New-Check 'PASS' 'Firewall' 'An inbound rule allows the server program. Reachability from outside is not tested.' }
    }
    Invoke-Check 'Scheduled tasks' {
        $tasks = @(Get-ServerTasks $Root)
        if (-not $tasks.Count) { return New-Check 'PASS' 'Scheduled tasks' 'None set up. Nothing runs by itself.' }
        foreach ($entry in $tasks) {
            $label = "Task $($entry.Operation)"
            if (-not (Test-OwnTask $Root $entry)) { New-Check 'FAIL' $label 'The task is not as this manager made it.' 'Review it in Task Scheduler and create it again.'; continue }
            if (-not (Test-Path -LiteralPath $entry.Task.Actions[0].Execute)) { New-Check 'FAIL' $label 'The PowerShell it starts is no longer installed.' 'Remove it and create it again.'; continue }
            if ("$($entry.Task.State)" -eq 'Disabled') { New-Check 'WARN' $label 'The task is disabled.' 'Enable it in Task Scheduler, or remove it.'; continue }
            $result = [long](Get-ScheduledTaskInfo -InputObject $entry.Task -ErrorAction Stop).LastTaskResult
            # 267009 is still running, 267011 has not run yet.
            if ($result -notin @(0,267009,267011)) { New-Check 'WARN' $label "Its last run ended with code $result." 'Check Task Scheduler. A running server blocks the offline backup.' }
            else { New-Check 'PASS' $label 'Set up. It runs only while you are signed in.' }
        }
    }
    Invoke-Check 'Backup' {
        $folder = Join-Path $Root 'backups'
        $names = @(if (Test-Path -LiteralPath $folder) { Get-ChildItem -LiteralPath $folder -Directory |
            Where-Object Name -CMatch '\A[0-9]{8}-[0-9]{6}-[0-9]{3}\z' | Sort-Object Name -Descending | ForEach-Object Name })
        if (-not $names.Count) { return New-Check 'WARN' 'Backup' 'There is no backup.' 'Stop the server and run backup.' }
        try { $null = Test-Snapshot $folder $names[0] }
        catch { return New-Check 'FAIL' 'Backup' 'The newest backup does not verify.' 'Stop the server and run backup.' }
        $age = [Math]::Floor(((Get-Date) - [datetime]::ParseExact($names[0].Substring(0,15),'yyyyMMdd-HHmmss',[cultureinfo]::InvariantCulture)).TotalDays)
        if ($age -gt 7) { New-Check 'WARN' 'Backup' "The newest backup is $age days old." 'Stop the server and run backup.' }
        else { New-Check 'PASS' 'Backup' "The newest backup verifies and is $age days old." }
    }
    Invoke-Check 'Last stop' {
        if (-not (Test-Path -LiteralPath (Get-SessionMarker $Root))) { New-Check 'PASS' 'Last stop' 'No unconfirmed run.' }
        elseif ($process) { New-Check 'PASS' 'Last stop' 'Running now; the save is checked when you stop it.' }
        elseif (-not $known) { New-Check 'WARN' 'Last stop' 'The last run has no confirmed save yet.' 'Check whether the server runs.' }
        else { New-Check 'FAIL' 'Last stop' 'The last run ended without a verified save.' 'Check the world and server.log, then run confirm.' }
    }
    Invoke-Check 'Updates' {
        $manifest = Get-Content -Raw -LiteralPath (Join-Path $gameDir 'steamapps/appmanifest_258550.acf')
        Require ($manifest -match '"buildid"\s+"([0-9]+)"') 'no build'
        $note = Get-UpdateNote $Root $Matches[1]
        if ($note -like 'latest*') { New-Check 'PASS' 'Updates' "Installed $($note)." }
        else { New-Check 'WARN' 'Updates' "Update state: $note." 'Run check, and update when a newer build is shown.' }
    }
    Invoke-Check 'Framework' {
        try {
            $name = Get-InstalledFramework $gameDir
            New-Check 'PASS' 'Framework' $(if ($name -eq 'none') { 'Vanilla server.' } else { "Installed: $name. Compatibility with this build is not checked." })
        } catch { New-Check 'WARN' 'Framework' 'Framework files were added by hand, so updates are refused.' 'See the Windows guide before updating.' }
    }
    Invoke-Check 'Crash restart' {
        if (-not (Test-CrashRestart $c)) { New-Check 'PASS' 'Crash restart' 'Off. A crashed server stays stopped.' }
        elseif ($process -and -not (Test-CrashWatching $Root)) { New-Check 'WARN' 'Crash restart' 'On, but nothing is watching the running server.' 'Restart the server, or turn crash-restart off and on again.' }
        elseif (@(Get-RecentRestarts $Root).Count -ge $CrashLimit) { New-Check 'WARN' 'Crash restart' 'On, and the restart limit was just reached.' 'Read server.log before starting again.' }
        else { New-Check 'PASS' 'Crash restart' 'On, while you stay signed in.' }
    }
    if (Test-Path -LiteralPath (Join-Path $Root 'auto-update-pending.json')) {
        New-Check 'WARN' 'Automatic update' 'An automatic update did not finish.' 'The next scheduled run or sign-in deals with it. Any command you give the server takes over instead.'
    }
    Invoke-Check 'Restore' {
        if (Test-Path -LiteralPath (Join-Path $Root 'restore-pending.json')) {
            New-Check 'FAIL' 'Restore' 'A restore did not finish.' 'Run restore undo to put the earlier files back.'
        }
    }
    Invoke-Check 'Unfinished work' {
        $folder = Join-Path $Root 'backups'
        $clones = @(Get-ChildItem -LiteralPath (Split-Path $Root) -Directory -Force -ErrorAction SilentlyContinue |
            Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'clone-unfinished.json') })
        if ($clones.Count) { New-Check 'WARN' 'Unfinished clone' "$($clones.Count) clone did not finish, or is still being made." 'See list, then run uninstall for that folder.' }
        $partial = @(if (Test-Path -LiteralPath $folder) { Get-ChildItem -LiteralPath $folder -Directory | Where-Object Name -Like '*.partial' })
        if ($partial.Count) { New-Check 'WARN' 'Unfinished work' "$($partial.Count) backup copy did not finish. It is not used." 'Delete the .partial folder in backups after a new backup.' }
        else { New-Check 'PASS' 'Unfinished work' 'No unfinished backup copies.' }
    }
    Invoke-Check 'Script setting' {
        $chosen = @(Get-ExecutionPolicy -List | Where-Object { "$($_.Scope)" -ne 'Process' -and "$($_.ExecutionPolicy)" -ne 'Undefined' })
        if ($chosen.Count -and "$($chosen[0].ExecutionPolicy)" -in @('Restricted','AllSigned')) {
            New-Check 'WARN' 'Script setting' "The script setting is $($chosen[0].ExecutionPolicy), so launchers and tasks are refused." 'See Scripts are blocked in the Windows guide.'
        } else { New-Check 'PASS' 'Script setting' 'Windows allows the launchers to run.' }
    }
}

function Show-Doctor([string]$Root,[string]$Manager) {
    Write-Host 'Read only. Nothing is changed.'
    $checks = @(Get-DoctorChecks $Root $Manager)
    foreach ($check in $checks) {
        $role = switch ($check.Status) { 'PASS' { 'good' } 'WARN' { 'amber' } default { 'danger' } }
        Write-Ui "[$($check.Status)] $($check.Name): $($check.Detail)" $role
        if ($check.Next) { Write-Ui "       Next: $($check.Next)" 'quiet' }
    }
    $fail = @($checks | Where-Object Status -EQ 'FAIL').Count
    $warn = @($checks | Where-Object Status -EQ 'WARN').Count
    Write-Host "$($checks.Count) checks: $fail to fix, $warn to look at."
}

# The report is built from the listed facts only. This removes names and identifiers that should
# never have reached it, in case a later change lets one through.
function Protect-ReportLine([string]$Line,[string]$Root) {
    foreach ($path in @($Root,$env:LOCALAPPDATA,$env:USERPROFILE)) {
        if ($path) { $Line = $Line -replace [regex]::Escape($path),'(folder)' }
    }
    foreach ($name in @($env:USERNAME,$env:COMPUTERNAME)) {
        if ($name -and $name.Length -ge 3) { $Line = $Line -replace ('(?<![\w])' + [regex]::Escape($name) + '(?![\w])'),'(name)' }
    }
    $Line = $Line -replace '(?<![0-9])7656119[0-9]{10}(?![0-9])','(id)' -replace '(?i)[a-f0-9]{32,}','(hidden)'
    $octet = '(25[0-5]|2[0-4][0-9]|1?[0-9]?[0-9])'
    return $Line -replace "(?<![0-9.])(?!127\.0\.0\.1|0\.0\.0\.0)$octet(\.$octet){3}(?![0-9.])",'(address)'
}

function Get-SupportReport([string]$Root,[string]$Manager) {
    $lines = New-Object 'Collections.Generic.List[string]'
    $add = { param($Name,[scriptblock]$Read)
        try { $value = & $Read } catch { $value = 'unknown' }
        $lines.Add("$Name`: $value") }
    $lines.Add('Rust Server Installer support report (Windows)')
    $lines.Add('Contains no passwords, settings files, Steam IDs, addresses, names, paths or logs. Nothing was uploaded.')
    & $add 'Date' { Get-Date -Format 'yyyy-MM-dd' }
    & $add 'Installer' { "$Product (scripts revision $ManagementRevision)" }
    & $add 'Windows' { $v = [Environment]::OSVersion.Version; "$($v.Major).$($v.Minor) build $($v.Build)" }
    & $add 'PowerShell' { "$($PSVersionTable.PSEdition) $($PSVersionTable.PSVersion.Major).$($PSVersionTable.PSVersion.Minor)" }
    & $add 'Script settings' { @(Get-ExecutionPolicy -List | ForEach-Object { "$($_.Scope)=$($_.ExecutionPolicy)" }) -join ', ' }
    $c = $null
    try { $c = Read-ServerConfig (Join-Path $Root 'server-config.json') } catch {}
    if ($c) {
        $game = Join-Path $Root 'game'
        & $add 'Branch' { $c.Branch }
        & $add 'Build' { if ((Get-Content -Raw -LiteralPath (Join-Path $game 'steamapps/appmanifest_258550.acf')) -match '"buildid"\s+"([0-9]+)"') { $Matches[1] } else { 'unknown' } }
        & $add 'Framework' {
            $name = Get-InstalledFramework $game
            if ($name -eq 'none') { return 'vanilla' }
            $version = [string](Get-Content -LiteralPath (Join-Path $game $FrameworkState) -Raw | ConvertFrom-Json).Version
            if ($version -cmatch '\A[\w.-]{1,40}\z') { "$name $version" } else { $name }
        }
        & $add 'Map' { if (Get-MapUrl $c) { 'custom map link' } else { "procedural, size $($c.WorldSize), seed $($c.Seed)" } }
        & $add 'Player limit' { $c.MaxPlayers }
        & $add 'Ports' { "game $($c.GamePort)/UDP, query $($c.QueryPort)/UDP, reserved $($c.RconPort)/TCP, listening address setting $($c.Bind)" }
        & $add 'Crash restart' { if (Test-CrashRestart $c) { 'on' } else { 'off' } }
        & $add 'History recording' { if (Test-HistoryEnabled $Root) { 'on' } else { 'off' } }
        & $add 'Notifications' { if (Test-NotifyEnabled $Root) { 'on' } else { 'off' } }
        & $add 'Automatic updates' { if (Test-Path -LiteralPath (Join-Path $Root 'auto-update.json')) { 'on' } else { 'off' } }
        & $add 'Backups kept' { "$($c.BackupKeep) (0 keeps all), before each start: $($c.PSObject.Properties['BackupBeforeStart'] -and $c.BackupBeforeStart -eq $true)" }
        & $add 'Backups' {
            $names = @(Get-ChildItem -LiteralPath (Join-Path $Root 'backups') -Directory -ErrorAction SilentlyContinue |
                Where-Object Name -CMatch '\A[0-9]{8}-[0-9]{6}-[0-9]{3}\z' | Sort-Object Name | ForEach-Object Name)
            if ($names.Count) { "$($names.Count), newest $($names[-1].Substring(0,8))" } else { 'none' }
        }
        & $add 'Plugin files' { $found = @(Get-Plugins $game); "$(@($found | Where-Object Enabled).Count), disabled: $(@($found | Where-Object { -not $_.Enabled }).Count)" }
    }
    $lines.Add('')
    $lines.Add('Server Doctor')
    foreach ($check in @(Get-DoctorChecks $Root $Manager)) { $lines.Add("[$($check.Status)] $($check.Name): $($check.Detail)") }
    foreach ($line in $lines) { Protect-ReportLine $line $Root }
}

function Save-SupportReport([string]$Root,[string]$Manager,[string]$Destination) {
    if (-not $Destination) { $Destination = $Root }
    Require (Test-Path -LiteralPath $Destination -PathType Container) 'Choose an existing folder for the report.'
    $text = @(Get-SupportReport $Root $Manager)
    $file = Join-Path (Get-Item -LiteralPath $Destination -Force).FullName ('support-report-' + (Get-Date -Format 'yyyyMMdd-HHmmss-fff') + '.txt')
    $stream = [IO.File]::Open($file,'CreateNew','Write','None')
    try {
        $bytes = [Text.UTF8Encoding]::new($false).GetBytes(($text -join "`r`n") + "`r`n")
        $stream.Write($bytes,0,$bytes.Length)
    } finally { $stream.Dispose() }
    $text | ForEach-Object { Write-Host $_ }
    Write-Host ''
    Write-Good "Report saved to $file"
    Write-Host 'Read it before you share it. Nothing was sent anywhere.'
}
