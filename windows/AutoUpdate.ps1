# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2026 WildCat Studio
# Opt-in automatic updates from a daily Task Scheduler task. It acts only on a running server, inside
# the chosen hours, when something newer exists, and by default only when nobody is connected. The
# update itself is the manual one: confirmed save, verified backup, new copy, rollback on failure.

function Get-AutoUpdateFile([string]$Root) { return Join-Path $Root 'auto-update.json' }

function Read-AutoUpdate([string]$Root) {
    $file = Get-AutoUpdateFile $Root
    if (-not (Test-Path -LiteralPath $file)) { return }
    Assert-Private $file
    $plan = Get-Content -Raw -LiteralPath $file | ConvertFrom-Json
    Require ($plan.Start -cmatch '\A([01][0-9]|2[0-3]):[0-5][0-9]\z' -and $plan.End -cmatch '\A([01][0-9]|2[0-3]):[0-5][0-9]\z' -and
        $plan.Start -cne $plan.End -and $plan.WithPlayers -is [bool]) 'The automatic update settings are damaged. Turn auto-update off and on again.'
    return $plan
}

# The window may pass midnight.
function Test-UpdateWindow($Plan,[datetime]$Now) {
    $time = $Now.ToString('HH:mm',[cultureinfo]::InvariantCulture)
    if ($Plan.Start -lt $Plan.End) { return ($time -ge $Plan.Start -and $time -lt $Plan.End) }
    return ($time -ge $Plan.Start -or $time -lt $Plan.End)
}

# Never throws: a full disk must not stop the steps that bring the server back.
function Write-UpdateLog([string]$Root,[string]$Text) {
    try { Write-BoundedLog (Join-Path $Root 'auto-update.log') $Text } catch {}
}

# Written before the server is stopped and removed once it is back. While it exists the next run,
# also the one at sign-in, finishes the job after a power cut or a killed task.
function Get-UpdatePendingFile([string]$Root) { return Join-Path $Root 'auto-update-pending.json' }

function Clear-UpdatePending([string]$Root) {
    $file = Get-UpdatePendingFile $Root
    if (Test-Path -LiteralPath $file) { Remove-Item -LiteralPath $file -Force }
}

# Tells whether the installation was switched.
function Get-InstalledState([string]$Root) {
    $game = Join-Path $Root 'game'
    $build = ''
    $hash = ''
    try {
        if ((Get-Content -Raw -LiteralPath (Join-Path $game 'steamapps/appmanifest_258550.acf')) -match '"buildid"\s+"([0-9]+)"') { $build = $Matches[1] }
        $record = Join-Path $game $FrameworkState
        if (Test-Path -LiteralPath $record) { $hash = [string](Get-Content -Raw -LiteralPath $record | ConvertFrom-Json).Hash }
    } catch {}
    return "$build $hash".Trim()
}

# Nothing when current. Key names what was found, so a release that failed to start is not retried daily.
function Get-UpdateNeed($Config,[string]$Root) {
    $game = Join-Path $Root 'game'
    $build = Get-BuildState $Config.Branch $game (Join-Path $Root 'steamcmd')
    $framework = Get-InstalledFramework $game
    $reasons = @()
    $hash = ''
    $release = $null
    if ($build.Installed -ne $build.Latest) { $reasons += "game build $($build.Latest)" }
    if ($framework -ne 'none') {
        $release = Get-FrameworkRelease $framework
        $record = Get-Content -Raw -LiteralPath (Join-Path $game $FrameworkState) | ConvertFrom-Json
        $hash = $release.Hash
        if (-not $record.PSObject.Properties['Hash'] -or $record.Hash -ne $release.Hash) { $reasons += "$framework $($release.Version)" }
    }
    if (-not $reasons.Count) { return }
    # A framework made before the new game build would likely leave plugins broken.
    $waiting = $false
    if ($release -and $build.Installed -ne $build.Latest -and $build.Updated) {
        $published = [datetimeoffset]::Parse($release.Published,[cultureinfo]::InvariantCulture)
        $waiting = $published.ToUnixTimeSeconds() -lt [long]$build.Updated
    }
    return [pscustomobject]@{What=($reasons -join ' and '); Key="$($build.Latest) $hash".Trim(); Waiting=$waiting; Framework=$framework}
}

function Test-UpdateAllowed($Config,$Plan) {
    if ($Plan.WithPlayers) { return $true }
    # An unknown count is treated as players being connected.
    return "$(Get-PlayerCount $Config.Bind $Config.QueryPort)" -cmatch '\A0/'
}

function Resume-AfterRefusedStop([string]$Root,$Config) {
    if (-not (Get-ServerProcess)) { return }
    if (Test-CrashRestart $Config) { try { Start-ConfirmedWatch $Root } catch { Write-UpdateLog $Root 'Crash restart is not watching this run any more.' } }
    Start-Observer $Root
}

# True when the server is back with its ports open. Never throws.
function Start-AfterUpdate([string]$Root) {
    try { Start-Game -SkipBackup -Unattended; return $true }
    catch { Write-UpdateLog $Root "The server did not start: $($_.Exception.Message)"; return $false }
}

# The new version did not start. The previous one goes back without copying anything, so free space
# cannot refuse it, and is started.
function Undo-Update([string]$Root,[string]$Key) {
    try { Set-AutoUpdateFailed $Root $Key } catch { Write-UpdateLog $Root 'The failed release could not be recorded.' }
    Send-Notice $Root 'update-failed'
    try { Stop-CrashWatch $Root } catch { Write-UpdateLog $Root $_.Exception.Message }
    if (Get-ServerProcess) {
        Write-UpdateLog $Root 'The new version is still running without open ports. Nothing was forced. Stop it by hand, then use rollback.'
        return
    }
    try {
        Restore-PreviousGame $Root
        # The saves are those from before the update, so the failed run leaves nothing to confirm.
        $marker = Get-SessionMarker $Root
        if (Test-Path -LiteralPath $marker) { Remove-Item -LiteralPath $marker -Force }
        Write-UpdateLog $Root 'Rolled back to the previous version. Players with a newer game may not be able to join it.'
    } catch { Write-UpdateLog $Root "Rollback failed: $($_.Exception.Message)" }
    if (Start-AfterUpdate $Root) { Clear-UpdatePending $Root; Write-UpdateLog $Root 'The server is running again.' }
    else { Write-UpdateLog $Root 'The server is stopped and needs attention.' }
}

# Called with the manager lock held and the server running.
function Invoke-LockedUpdate([string]$Root,$Config,$Need) {
    # Everything that can be checked is checked before the server is stopped.
    Assert-UpdateSpace $Root
    Assert-StartIsolated $Config @(Get-Installations (Split-Path $Root))
    Write-UpdateLog $Root "Updating to $($Need.What). Saving and stopping the server."
    Write-JsonFile (Get-UpdatePendingFile $Root) ([ordered]@{From=(Get-InstalledState $Root); Key=$Need.Key; Attempts=0})
    try { Stop-Game -UseConsole }
    catch {
        Write-UpdateLog $Root "Not updated: the stop was not confirmed. $($_.Exception.Message)"
        Send-Notice $Root 'update-failed'
        # A quit already typed may still take effect.
        $process = Get-ServerProcess
        if ($process) { $null = $process.WaitForExit(300000) }
        if (Get-ServerProcess) {
            Clear-UpdatePending $Root
            Resume-AfterRefusedStop $Root $Config
        } elseif (Start-AfterUpdate $Root) {
            Clear-UpdatePending $Root
            Write-UpdateLog $Root 'The server was started again. Check the world, then stop it normally to confirm a save.'
        }
        return
    }
    try { Switch-Game $Root $Config 'UPDATE' -Approved }
    catch {
        Write-UpdateLog $Root "Not updated: $($_.Exception.Message) Starting the server again."
        Send-Notice $Root 'update-failed'
        if (Test-SwitchInterrupted $Root) { Restore-PreviousGame $Root }
        if (Start-AfterUpdate $Root) { Clear-UpdatePending $Root; Write-UpdateLog $Root 'The previous version is running again.' }
        return
    }
    if (Start-AfterUpdate $Root) {
        Clear-UpdatePending $Root
        Write-UpdateLog $Root "Updated to $($Need.What). The game ports are open. Plugins are not checked."
        Send-Notice $Root 'update-done'
        return
    }
    Undo-Update $Root $Need.Key
}

# Finishes an update that was cut off. Called with the manager lock held.
function Complete-PendingUpdate([string]$Root) {
    $file = Get-UpdatePendingFile $Root
    if (-not (Test-Path -LiteralPath $file)) { return }
    Assert-Private $file
    $pending = Get-Content -Raw -LiteralPath $file | ConvertFrom-Json
    $process = Get-ServerProcess
    if ($process) {
        if (Test-Listening $process) { Clear-UpdatePending $Root; Write-UpdateLog $Root 'An unfinished update: the server is running.' }
        return
    }
    if ([int]$pending.Attempts -ge 3) {
        Clear-UpdatePending $Root
        Write-UpdateLog $Root 'Gave up bringing the server back after an unfinished update. It needs attention.'
        Send-Notice $Root 'update-failed'
        return
    }
    $pending.Attempts = [int]$pending.Attempts + 1
    Write-JsonFile $file $pending
    Write-UpdateLog $Root 'An automatic update did not finish. Bringing the server back.'
    if (Test-SwitchInterrupted $Root) { Restore-PreviousGame $Root }
    # The same checks as any unattended start: files may have changed since the update began.
    $config = Read-ServerConfig (Join-Path $Root 'server-config.json')
    Assert-ServerCredential (Join-Path $Root "game/server/$($config.Identity)/cfg/server.cfg")
    Assert-StartIsolated $config @(Get-Installations (Split-Path $Root))
    $switched = (Get-InstalledState $Root) -cne [string]$pending.From
    if (Start-AfterUpdate $Root) {
        Clear-UpdatePending $Root
        Write-UpdateLog $Root 'The server is running again.'
        Send-Notice $Root $(if ($switched) { 'update-done' } else { 'update-failed' })
        return
    }
    if ($switched) { Undo-Update $Root ([string]$pending.Key) } else { Send-Notice $Root 'update-failed' }
}

function Set-AutoUpdateFailed([string]$Root,[string]$Key) {
    $plan = Read-AutoUpdate $Root
    if (-not $plan) { return }
    $plan | Add-Member NoteProperty Failed $Key -Force
    Write-JsonFile (Get-AutoUpdateFile $Root) $plan
}

# The scheduled run. Holds the manager lock only while it looks or works, never while waiting.
function Invoke-AutoUpdate([string]$Root,[string]$Manager) {
    $plan = Read-AutoUpdate $Root
    if (-not $plan) { Write-Host 'Automatic updates are off.'; return }
    # An unfinished update is dealt with at once, whatever the hour.
    if (Test-Path -LiteralPath (Get-UpdatePendingFile $Root)) {
        Assert-TaskPolicy
        $held = $null
        for ($attempt=0; $attempt -lt 60 -and -not $held; $attempt++) {
            try { $held = [IO.File]::Open((Join-Path $Root 'manager.lock'),'OpenOrCreate','ReadWrite','None') }
            catch [IO.IOException] { Start-Sleep -Seconds 30 }
        }
        if (-not $held) { Write-UpdateLog $Root 'An unfinished update waits: other maintenance is running.'; return }
        try {
            Require (Test-ManagementCurrent $Root $Manager) 'The installed management scripts differ. Run upgrade.'
            Complete-PendingUpdate $Root
        } catch {
            Write-UpdateLog $Root "Recovery failed: $($_.Exception.Message)"
            Send-Notice $Root 'update-failed'
        } finally { $held.Dispose() }
        return
    }
    if (-not (Test-UpdateWindow $plan (Get-Date))) { Write-Host 'Outside the update hours.'; return }
    Assert-TaskPolicy
    $waited = ''
    while (Test-UpdateWindow $plan (Get-Date)) {
        $held = $null
        try { $held = [IO.File]::Open((Join-Path $Root 'manager.lock'),'OpenOrCreate','ReadWrite','None') }
        catch [IO.IOException] { $waited = 'other maintenance was running' }
        if ($held) {
            try {
                $plan = Read-AutoUpdate $Root
                if (-not $plan) { return }
                # A stopped server stays stopped: the administrator, or a failure, left it that way.
                if (-not (Get-ServerProcess)) { Write-UpdateLog $Root 'Nothing done: the server is not running.'; return }
                $config = Read-ServerConfig (Join-Path $Root 'server-config.json')
                Require (-not (Get-RestoreNotice $Root)) 'A restore did not finish.'
                Require (Test-ManagementCurrent $Root $Manager) 'The installed management scripts differ. Run upgrade.'
                Assert-ServerCredential (Join-Path $Root "game/server/$($config.Identity)/cfg/server.cfg")
                $need = Get-UpdateNeed $config $Root
                if (-not $need) { Write-UpdateLog $Root 'Nothing done: no newer build or framework release.'; return }
                if ($plan.PSObject.Properties['Failed'] -and $plan.Failed -ceq $need.Key) {
                    Write-UpdateLog $Root "Nothing done: $($need.What) failed to start before. Update by hand."
                    return
                }
                if ($need.Waiting) { Write-UpdateLog $Root "Nothing done: waiting for a $($need.Framework) release made after the new game build."; return }
                if (Test-UpdateAllowed $config $plan) { Invoke-LockedUpdate $Root $config $need; return }
                $waited = 'players were connected, or their number could not be read'
            } catch {
                Write-UpdateLog $Root "Automatic update failed: $($_.Exception.Message)"
                Send-Notice $Root 'update-failed'
                # Whatever failed, a server this run took down is brought back.
                try { Complete-PendingUpdate $Root } catch { Write-UpdateLog $Root "Recovery failed: $($_.Exception.Message)" }
                return
            } finally { $held.Dispose() }
        }
        Write-Host "Waiting: $waited."
        Start-Sleep -Seconds 300
    }
    Write-UpdateLog $Root "Not updated today: $waited until the update hours ended."
}

function Get-AutoUpdateTask([string]$Root) {
    $sid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    $name = 'WildCat Rust ' + $sid + ' ' + [IO.Path]::GetFileName($Root) + ' autoupdate'
    @(Get-ScheduledTask | Where-Object { $_.TaskName -eq $name })
}

function Invoke-AutoUpdateCommand($Config,[string]$Manager,[string[]]$Words) {
    $root = $Config.InstallRoot
    Require ($Words.Count -le 1) 'Use auto-update, auto-update on or auto-update off.'
    $word = if ($Words.Count) { $Words[0] } else { '' }
    if (-not $word -or $word -eq 'status') {
        $plan = Read-AutoUpdate $root
        if ($plan) { Write-Host "Automatic updates are on, daily from $($plan.Start) to $($plan.End), $(if ($plan.WithPlayers) { 'also with players connected' } else { 'only with nobody connected' })." }
        else { Write-Host 'Automatic updates are off.' }
        $log = Join-Path $root 'auto-update.log'
        if (Test-Path -LiteralPath $log) { Get-Content -LiteralPath $log -Tail 10 | ForEach-Object { Write-Host "  $_" } }
        if (-not $word -and $env:WILDCAT_FROM_MENU) { $word = "$(Read-Host 'on, off, or Enter to return')".Trim() }
        if (-not $word -or $word -eq 'status') { return }
    }
    Require ($word -in @('on','off')) 'Use auto-update on or auto-update off.'
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $name = 'WildCat Rust ' + $identity.User.Value + ' ' + [IO.Path]::GetFileName($root) + ' autoupdate'
    $tail = '-File "' + $Manager + '" auto-update run -InstallRoot "' + $root + '"'
    $existing = @(Get-AutoUpdateTask $root)
    if ($existing.Count) {
        Require ($existing.Count -eq 1 -and $existing[0].Actions.Count -eq 1 -and
            $existing[0].Actions[0].Execute -in @(Get-KnownTaskPrograms) -and $existing[0].Actions[0].Arguments -cin @(Get-KnownTaskArguments $tail)) 'A different task already uses that name.'
    }
    if ($word -eq 'off') {
        Require ("$(Read-Host 'Type DISABLE to turn automatic updates off')" -ceq 'DISABLE') 'Cancelled.'
        if ($existing.Count) { Unregister-ScheduledTask -InputObject $existing[0] -Confirm:$false }
        $file = Get-AutoUpdateFile $root
        if (Test-Path -LiteralPath $file) { Remove-Item -LiteralPath $file -Force }
        Clear-UpdatePending $root
        Write-Host 'Automatic updates are off.'
        return
    }
    Require (-not $existing.Count) 'Automatic updates are already set up. Turn them off first to change the hours.'
    Require ($Manager -notmatch '["\r\n%]') 'Move the manager to a local path without quotes or percent signs.'
    Write-Host 'Once a day, at the start time, while you are signed in: if a newer game build or framework release exists and'
    Write-Host 'the server is running, it is saved, stopped, backed up, updated and started again. If the new version does'
    Write-Host 'not start, the previous one is restored. A stopped server is left alone. Missed days are skipped.'
    Write-Host 'If an update is cut off, the next run, also at sign-in, brings the server back.'
    Write-Host 'The stop types server.save and quit into the server window, which has not been confirmed on a real server.'
    Write-Host 'Each update keeps the older game copy, so watch free disk space and use cleanup.'
    $start = "$(Read-Host 'Start time HH:MM [04:00]')".Trim()
    if (-not $start) { $start = '04:00' }
    $end = "$(Read-Host 'No later than HH:MM [06:00]')".Trim()
    if (-not $end) { $end = '06:00' }
    Require ($start -cmatch '\A([01][0-9]|2[0-3]):[0-5][0-9]\z' -and $end -cmatch '\A([01][0-9]|2[0-3]):[0-5][0-9]\z' -and $start -cne $end) 'Give two different times as HH:MM.'
    $players = "$(Read-Host 'Also update while players are connected? They are disconnected without warning [y/N]')" -match '\A(y|yes)\z'
    Show-TaskPolicyNotice
    $phrase = "AUTO UPDATE $($Config.Identity)"
    Require ("$(Read-Host "Type $phrase")" -ceq $phrase) 'Cancelled.'
    # The sign-in run finishes an update that a power cut interrupted; otherwise it only checks the hour.
    $trigger = @((New-ScheduledTaskTrigger -Daily -At $start), (New-ScheduledTaskTrigger -AtLogOn -User $identity.Name))
    $principal = New-ScheduledTaskPrincipal -UserId $identity.Name -LogonType Interactive -RunLevel Limited
    $arguments = '-NoProfile -NonInteractive ' + (Get-PolicyArgument) + $tail
    $action = New-ScheduledTaskAction -Execute (Get-Process -Id $PID).Path -Argument $arguments
    $settings = New-ScheduledTaskSettingsSet -MultipleInstances IgnoreNew -ExecutionTimeLimit ([TimeSpan]::Zero)
    Write-JsonFile (Get-AutoUpdateFile $root) ([ordered]@{Start=$start; End=$end; WithPlayers=[bool]$players})
    try { Register-ScheduledTask -TaskName $name -Action $action -Principal $principal -Trigger $trigger -Settings $settings | Out-Null }
    catch { Remove-Item -LiteralPath (Get-AutoUpdateFile $root) -Force; throw }
    Write-Good 'Automatic updates are on.'
}
