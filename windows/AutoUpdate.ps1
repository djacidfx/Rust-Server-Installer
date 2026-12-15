# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2023-2026 WildCat Studio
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
        $plan.Start -cne $plan.End -and $plan.WithPlayers -is [bool] -and
        (-not $plan.PSObject.Properties['Warn'] -or ($plan.Warn -is [ValueType] -and "$($plan.Warn)" -cmatch '\A[0-9]{1,2}\z' -and $plan.Warn -le 30))) 'The automatic update settings are damaged. Turn auto-update off and on again.'
    return $plan
}

# Minutes of warning before players are disconnected; 0 where the plan has none (made by an earlier version).
function Get-UpdateWarn($Plan) {
    if ($Plan.PSObject.Properties['Warn'] -and $Plan.WithPlayers) { return [int]$Plan.Warn }
    return 0
}

# A wipe due soon, or just now: an update holding the server then would make it miss its only minute.
function Test-WipeClose([string]$Root,[datetime]$Now = (Get-Date),[int]$Hours = 3) {
    $path = Join-Path $Root 'wipe.json'
    if (-not (Test-Path -LiteralPath $path)) { return $false }
    try {
        $plan = Get-Content -Raw -LiteralPath $path | ConvertFrom-Json
        if ($plan.Enabled -ne $true) { return $false }
        $time = [datetime]::ParseExact($plan.Time,'HH:mm',[cultureinfo]::InvariantCulture).TimeOfDay
        foreach ($offset in 0,1) {
            $day = $Now.Date.AddDays($offset)
            if (-not (Test-WipeDay $plan $day)) { continue }
            $left = $day.Add($time) - $Now
            if ($left -ge [TimeSpan]::FromMinutes(-5) -and $left -lt [TimeSpan]::FromHours($Hours)) { return $true }
        }
    } catch { }
    return $false
}

# Tells the players, then waits out the minutes. False when the administrator cancels, the server stops or the
# plan changes meanwhile. The caller holds the manager lock, so no wipe, backup or manual maintenance runs at the same time.
$UpdateCountdownCancel = 'countdown-cancel'
function Invoke-UpdateCountdown([string]$Root,$Plan) {
    $cancel = Join-Path $Root $UpdateCountdownCancel
    Remove-Item -LiteralPath $cancel -Force -ErrorAction Ignore
    Write-UpdateLog $Root 'Warning the players of an update.'
    $saved = $Plan | ConvertTo-Json -Compress
    try {
        for ($left = Get-UpdateWarn $Plan; $left -ge 1; $left--) {
            if ($left -in @((Get-UpdateWarn $Plan),5,1)) {
                try {
                    $process = Get-ServerProcess
                    if ($process) { Send-ConsoleLine $process "say `"The server restarts for an update in $left minute$(if ($left -ne 1) { 's' }).`"" }
                } catch { Write-UpdateLog $Root "A warning could not be sent: $($_.Exception.Message)" }
            }
            for ($i = 0; $i -lt 12; $i++) {
                Start-Sleep -Seconds 5
                if (Test-Path -LiteralPath $cancel) { return $false }
            }
            $now = Read-AutoUpdate $Root
            if (-not $now -or ($now | ConvertTo-Json -Compress) -cne $saved -or -not (Get-ServerProcess)) { return $false }
        }
        return $true
    } finally { Remove-Item -LiteralPath $cancel -Force -ErrorAction Ignore }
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

# Written before the server is stopped and removed once the run has settled the server. It is left over
# only when a run was cut off (power cut, killed task) or a quit has not taken effect yet.
$UpdateRecoveryHours = 12

function Get-UpdatePendingFile([string]$Root) { return Join-Path $Root 'auto-update-pending.json' }

function Clear-UpdatePending([string]$Root) {
    $file = Get-UpdatePendingFile $Root
    if (Test-Path -LiteralPath $file) { Remove-Item -LiteralPath $file -Force }
}

function Write-UpdatePending([string]$Root,[string]$From,[string]$Key,[string]$Phase,[int]$Attempts,[long]$Written) {
    Write-JsonFile (Get-UpdatePendingFile $Root) ([ordered]@{From=$From; Key=$Key; Phase=$Phase; Attempts=$Attempts; Written=$Written})
}

# A damaged record is removed and reported once, so it cannot fail every later run.
function Read-UpdatePending([string]$Root) {
    $file = Get-UpdatePendingFile $Root
    if (-not (Test-Path -LiteralPath $file)) { return }
    Assert-Private $file
    try {
        $pending = Get-Content -Raw -LiteralPath $file | ConvertFrom-Json
        Require ($pending.From -is [string] -and $pending.Key -is [string] -and $pending.Phase -cin @('stop','start') -and
            "$($pending.Attempts)" -cmatch '\A[0-9]\z' -and "$($pending.Written)" -cmatch '\A[0-9]{1,19}\z') 'Damaged.'
        return $pending
    } catch {
        Clear-UpdatePending $Root
        Write-UpdateLog $Root 'The record of an unfinished update was damaged and has been removed. Check the server.'
        Send-Notice $Root 'update-failed'
    }
}

# The administrator has taken the server in hand: nothing of an unfinished update is started or undone.
function Resolve-UpdatePending([string]$Root,[switch]$Notify) {
    $file = Get-UpdatePendingFile $Root
    if (-not (Test-Path -LiteralPath $file)) { return }
    $unchecked = $false
    try {
        $pending = Get-Content -Raw -LiteralPath $file | ConvertFrom-Json
        $unchecked = $pending.Phase -ceq 'start' -and (Get-InstalledState $Root) -cne [string]$pending.From
    } catch {}
    Clear-UpdatePending $Root
    Write-UpdateLog $Root ('An unfinished automatic update is now left to you.' + $(if ($unchecked) { ' Its new version was installed but not checked. rollback returns to the previous one. If the last run has no verified save, run confirm first.' }))
    if ($Notify) { Send-Notice $Root 'update-failed' }
}

# Which commands mean that the administrator has taken over. Reading does not.
function Test-TakesOver([string]$Action,[string[]]$Words) {
    $first = if ($Words -and $Words.Count) { $Words[0] } else { '' }
    if ($Action -eq 'config' -and $first -cin @('show','history','saved')) { return $false }
    if ($Action -in @('map','maps','seeds') -and $first -ceq 'list') { return $false }
    if ($Action -in @('map','maps') -and $first -ceq 'cache' -and $Words.Count -eq 1) { return $false }
    return $Action -in @('start','stop','restart','update','rollback','framework','restore','backup','confirm','wipe',
        'admin','remove','edit','config','presets','map','maps','seeds','plugins','import','cleanup','upgrade',
        'crash-restart','uninstall','rename','clone','archive','say','kick','ban','unban','console')
}

function Get-BootTime { return (Get-CimInstance Win32_OperatingSystem).LastBootUpTime.ToUniversalTime() }

# Why an unfinished update must not start the server now, or nothing when it may.
function Get-LeaveReason([string]$Root,$Pending) {
    if ([datetime]::UtcNow.Ticks - [long]$Pending.Written -gt [TimeSpan]::FromHours($UpdateRecoveryHours).Ticks) {
        return "it is more than $UpdateRecoveryHours hours old."
    }
    $marker = Get-SessionMarker $Root
    if (-not (Test-Path -LiteralPath $marker)) { return }
    # A restart of the PC since the last step ended the run, not the administrator.
    if ((Get-BootTime).Ticks -gt [long]$Pending.Written) { return }
    # The update's own quit can take effect after the run has gone.
    if ($Pending.Phase -ceq 'stop' -and "$(Get-Content -Raw -LiteralPath $marker)" -match ' quit sent\s*\Z') { return }
    return 'the server has ended since without a confirmed save.'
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
    try {
        $pending = Read-UpdatePending $Root
        if ($pending) { Write-UpdatePending $Root $pending.From $pending.Key 'start' $pending.Attempts ([datetime]::UtcNow.Ticks) }
        $script:StartExitCode = $null
        Start-Game -SkipBackup -Unattended
        return $true
    } catch { Write-UpdateLog $Root "The server did not start: $($_.Exception.Message)"; return $false }
}

# True when the last start ended because someone closed its window or signed out.
function Test-StartClosed { return $script:StartExitCode -in $ClosedExitCodes }

# Starts the server as the last step: whether it works or not, nothing is left to resume.
function Restart-AfterUpdate([string]$Root,[string]$Said) {
    $started = Start-AfterUpdate $Root
    Clear-UpdatePending $Root
    if ($started) { Write-UpdateLog $Root $Said }
    elseif (Get-ServerProcess) { Write-UpdateLog $Root 'The server is running but its game ports are not confirmed. Check its window.' }
    elseif (Test-StartClosed) { Write-UpdateLog $Root 'The server was closed while it was starting. It is left stopped.' }
    else { Write-UpdateLog $Root 'The server is stopped and needs attention.' }
}

# Closing the new version is not a fault of the release: nothing is rolled back or marked as failed.
function Skip-ClosedUpdate([string]$Root) {
    Clear-UpdatePending $Root
    Write-UpdateLog $Root 'The new version was closed while it was starting. It stays installed and stopped, unchecked. Start it. To go back instead, run confirm, then rollback.'
    Send-Notice $Root 'update-failed'
}

# The new version did not start. The previous one goes back without copying anything, so free space
# cannot refuse it, and is started.
function Undo-Update([string]$Root,[string]$Key) {
    try { Set-AutoUpdateFailed $Root $Key } catch { Write-UpdateLog $Root 'The failed release could not be recorded.' }
    Send-Notice $Root 'update-failed'
    try { Stop-CrashWatch $Root } catch { Write-UpdateLog $Root $_.Exception.Message }
    if (Get-ServerProcess) {
        # Seen running, so no later run may undo what may still be starting.
        Clear-UpdatePending $Root
        Write-UpdateLog $Root 'The new version is still running without open ports. Nothing was forced. Stop it, then use rollback. If it ends without a verified save, run confirm before rollback.'
        return
    }
    try {
        Restore-PreviousGame $Root
        # The saves are those from before the update, so the failed run leaves nothing to confirm.
        $marker = Get-SessionMarker $Root
        if (Test-Path -LiteralPath $marker) { Remove-Item -LiteralPath $marker -Force }
        Write-UpdateLog $Root 'Rolled back to the previous version. Players with a newer game may not be able to join it.'
    } catch { Write-UpdateLog $Root "Rollback failed: $($_.Exception.Message)" }
    Restart-AfterUpdate $Root 'The server is running again.'
}

# Called with the manager lock held and the server running.
function Invoke-LockedUpdate([string]$Root,$Config,$Need) {
    # Start-Game, Stop-Game and their checks read these settings, not those of when the task began.
    $c = $Config
    # Everything that can be checked is checked before the server is stopped.
    Assert-UpdateSpace $Root
    Assert-StartIsolated $Config @(Get-Installations (Split-Path $Root))
    # Looked at again: closed since the run last looked is the administrator's choice.
    $running = Get-ServerProcess
    if (-not $running) { Write-UpdateLog $Root 'Nothing done: the server is not running.'; return }
    $null = $running.Handle
    Write-UpdateLog $Root "Updating to $($Need.What). Saving and stopping the server."
    Write-UpdatePending $Root (Get-InstalledState $Root) $Need.Key 'stop' 0 ([datetime]::UtcNow.Ticks)
    $script:QuitTyped = $false
    try {
        Stop-Game -UseConsole
        if (-not $script:QuitTyped) {
            Clear-UpdatePending $Root
            Write-UpdateLog $Root 'The server was closed before the update could stop it. It is left stopped.'
            return
        }
    } catch {
        Write-UpdateLog $Root "Not updated: the stop was not confirmed. $($_.Exception.Message)"
        Send-Notice $Root 'update-failed'
        # A quit already typed may still take effect.
        if ($script:QuitTyped -and -not $running.HasExited) { $null = $running.WaitForExit(300000) }
        if (-not $running.HasExited) {
            # Kept when the quit is still on its way, so that the server is started again after it.
            if ($script:QuitTyped) { $script:LateQuit = $running } else { Clear-UpdatePending $Root }
            Resume-AfterRefusedStop $Root $Config
        } elseif ($running.ExitCode -in $ClosedExitCodes -or (-not $script:QuitTyped -and $running.ExitCode -in $DeliberateExitCodes)) {
            Clear-UpdatePending $Root
            Write-UpdateLog $Root 'The server was closed while it was being saved. It is left stopped.'
        } else {
            Restart-AfterUpdate $Root 'The server was started again. Check the world, then stop it normally to confirm a save.'
        }
        return
    }
    try { Switch-Game $Root $Config 'UPDATE' -Approved }
    catch {
        Write-UpdateLog $Root "Not updated: $($_.Exception.Message) Starting the server again."
        Send-Notice $Root 'update-failed'
        if (Test-SwitchInterrupted $Root) { Restore-PreviousGame $Root }
        Restart-AfterUpdate $Root 'The previous version is running again.'
        return
    }
    if (Start-AfterUpdate $Root) {
        Clear-UpdatePending $Root
        Write-UpdateLog $Root "Updated to $($Need.What). The game ports are open. Plugins are not checked."
        Send-Notice $Root 'update-done'
        return
    }
    if (Test-StartClosed) { Skip-ClosedUpdate $Root; return }
    Undo-Update $Root $Need.Key
}

# Finishes an update that was cut off. Called with the manager lock held.
function Complete-PendingUpdate([string]$Root) {
    $pending = Read-UpdatePending $Root
    if (-not $pending) { return }
    # Seen running: whatever the update still had to do is over.
    if (Get-ServerProcess) { Clear-UpdatePending $Root; Write-UpdateLog $Root 'An unfinished update: the server is running.'; return }
    $reason = Get-LeaveReason $Root $pending
    if (-not $reason -and [int]$pending.Attempts -ge 3) { $reason = 'bringing the server back failed three times.' }
    if ($reason) {
        Clear-UpdatePending $Root
        Write-UpdateLog $Root "An unfinished automatic update is left to you: $reason"
        Send-Notice $Root 'update-failed'
        return
    }
    Write-UpdatePending $Root $pending.From $pending.Key $pending.Phase ([int]$pending.Attempts + 1) $pending.Written
    Write-UpdateLog $Root 'An automatic update did not finish. Bringing the server back.'
    if (Test-SwitchInterrupted $Root) { Restore-PreviousGame $Root }
    # The same checks as any unattended start: files may have changed since the update began.
    $c = Read-ServerConfig (Join-Path $Root 'server-config.json')
    Assert-ServerCredential (Join-Path $Root "game/server/$($c.Identity)/cfg/server.cfg")
    Assert-StartIsolated $c @(Get-Installations (Split-Path $Root))
    $switched = (Get-InstalledState $Root) -cne [string]$pending.From
    if (Start-AfterUpdate $Root) {
        Clear-UpdatePending $Root
        Write-UpdateLog $Root 'The server is running again.'
        Send-Notice $Root $(if ($switched) { 'update-done' } else { 'update-failed' })
        return
    }
    if ($switched -and (Test-StartClosed)) { Skip-ClosedUpdate $Root; return }
    if ($switched -and -not (Get-ServerProcess)) { Undo-Update $Root ([string]$pending.Key); return }
    Clear-UpdatePending $Root
    Write-UpdateLog $Root 'The server could not be brought back. It needs attention.'
    Send-Notice $Root 'update-failed'
}

# The manager lock, or nothing while other maintenance holds it.
function Open-ManagerLock([string]$Root,[int]$Attempts = 1) {
    for ($attempt=1; $attempt -le $Attempts; $attempt++) {
        try { return [IO.File]::Open((Join-Path $Root 'manager.lock'),'OpenOrCreate','ReadWrite','None') }
        catch [IO.IOException] { if ($attempt -lt $Attempts) { Start-Sleep -Seconds 30 } }
    }
}

# A quit that was typed but has not taken effect: wait for it without holding the server, then start
# it again, unless the administrator has taken over meanwhile.
function Wait-LateQuit([string]$Root,$Process) {
    Write-UpdateLog $Root 'Waiting for the typed quit to take effect.'
    $ended = $Process.WaitForExit(3600000)
    $held = Open-ManagerLock $Root 60
    if (-not $held) { Write-UpdateLog $Root 'An unfinished update waits: other maintenance is running.'; return }
    try {
        # The typed quit ends with -1. A closed window or a sign-out was the administrator, not the quit.
        if ($ended -and $Process.ExitCode -in $ClosedExitCodes) {
            if (Test-Path -LiteralPath (Get-UpdatePendingFile $Root)) {
                Clear-UpdatePending $Root
                Write-UpdateLog $Root 'The server was closed before the typed quit took effect. It is left stopped.'
            }
        }
        elseif ($ended) { Complete-PendingUpdate $Root }
        elseif (Test-Path -LiteralPath (Get-UpdatePendingFile $Root)) {
            Clear-UpdatePending $Root
            Write-UpdateLog $Root 'The server is still running. It was left alone.'
        }
    } finally { $held.Dispose() }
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
        $held = Open-ManagerLock $Root 60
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
    $script:LateQuit = $null
    $waited = ''
    $postponed = $false
    $attempted = $false
    while (Test-UpdateWindow $plan (Get-Date)) {
        try {
            $held = Open-ManagerLock $Root
            if ($held) {
                $held.Dispose()
                # A stopped server stays stopped: the administrator, or a failure, left it that way.
                if (-not (Get-ServerProcess)) { Write-UpdateLog $Root 'Nothing done: the server is not running.'; return }
                # Asking Steam takes a while, so it is done without holding up a wipe or crash restart.
                $config = Read-ServerConfig (Join-Path $Root 'server-config.json')
                $seen = Get-InstalledState $Root
                $need = Get-UpdateNeed $config $Root
                if (-not $need) { Write-UpdateLog $Root 'Nothing done: no newer build or framework release.'; return }
                if ($plan.PSObject.Properties['Failed'] -and $plan.Failed -ceq $need.Key) {
                    Write-UpdateLog $Root "Nothing done: $($need.What) failed to start before. Update by hand."
                    return
                }
                if ($need.Waiting) { Write-UpdateLog $Root "Nothing done: waiting for a $($need.Framework) release made after the new game build."; return }
                if (Test-WipeClose $Root) { $held = $null; $postponed = $true; $waited = 'a scheduled wipe is less than three hours away' }
                else { $held = Open-ManagerLock $Root }
            }
            if (-not $held) { if (-not $postponed) { $waited = 'other maintenance was running' }; $postponed = $false }
            else {
                try {
                    $plan = Read-AutoUpdate $Root
                    if (-not $plan) { return }
                    if (-not (Get-ServerProcess)) { Write-UpdateLog $Root 'Nothing done: the server is not running.'; return }
                    $config = Read-ServerConfig (Join-Path $Root 'server-config.json')
                    Require (-not (Get-RestoreNotice $Root)) 'A restore did not finish.'
                    Require (Test-ManagementCurrent $Root $Manager) 'The installed management scripts differ. Run upgrade.'
                    Assert-ServerCredential (Join-Path $Root "game/server/$($config.Identity)/cfg/server.cfg")
                    # Maintenance in between changes what is installed; the next round looks again.
                    if ((Get-InstalledState $Root) -cne $seen) { $waited = 'other maintenance was running' }
                    elseif (Test-WipeClose $Root) { $waited = 'a scheduled wipe is less than three hours away' }
                    elseif (Test-UpdateAllowed $config $plan) {
                        # Players are warned first, then it is checked again that the server and the plan are as they were.
                        if ((Get-UpdateWarn $plan) -and "$(Get-PlayerCount $config.Bind $config.QueryPort)" -cnotmatch '\A0/') {
                            if (-not (Invoke-UpdateCountdown $Root $plan)) {
                                Write-UpdateLog $Root 'Not updated: the update was cancelled, or the server or the plan changed during the countdown.'
                                return
                            }
                            if (-not (Get-ServerProcess)) { Write-UpdateLog $Root 'Nothing done: the server is not running.'; return }
                        }
                        $attempted = $true
                        Invoke-LockedUpdate $Root $config $need
                        break
                    } else { $waited = 'players were connected, or their number could not be read' }
                } finally { $held.Dispose() }
            }
        } catch {
            Write-UpdateLog $Root "Automatic update failed: $($_.Exception.Message)"
            Send-Notice $Root 'update-failed'
            # Whatever failed, a server this run took down is brought back.
            if (Test-Path -LiteralPath (Get-UpdatePendingFile $Root)) {
                $held = Open-ManagerLock $Root 60
                if ($held) {
                    try { Complete-PendingUpdate $Root } catch { Write-UpdateLog $Root "Recovery failed: $($_.Exception.Message)" }
                    finally { $held.Dispose() }
                }
            }
            return
        }
        Write-Host "Waiting: $waited."
        Start-Sleep -Seconds 300
    }
    if ($attempted) { if ($script:LateQuit) { Wait-LateQuit $Root $script:LateQuit } }
    else { Write-UpdateLog $Root "Not updated today: $waited until the update hours ended." }
}

function Get-AutoUpdateTask([string]$Root) {
    $sid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    $name = 'WildCat Rust ' + $sid + ' ' + [IO.Path]::GetFileName($Root) + ' autoupdate'
    @(Get-ScheduledTask | Where-Object { $_.TaskName -eq $name })
}

function Invoke-AutoUpdateCommand($Config,[string]$Manager,[string[]]$Words) {
    $root = $Config.InstallRoot
    Require ($Words.Count -le 1) 'Use auto-update, auto-update on, auto-update off or auto-update cancel.'
    $word = if ($Words.Count) { $Words[0] } else { '' }
    if ($word -ceq 'cancel') {
        $held = Open-ManagerLock $root
        if ($held) { $held.Dispose(); Write-Host 'No update countdown is running.'; return }
        Write-JsonFile (Join-Path $root $UpdateCountdownCancel) ([ordered]@{Cancel=$true})
        Write-Host 'Asked the update countdown to end, if one is running. The server is left as it is.'
        return
    }
    if (-not $word -or $word -eq 'status') {
        $plan = Read-AutoUpdate $root
        if ($plan) { Write-Host "Automatic updates are on, daily from $($plan.Start) to $($plan.End), $(if (Get-UpdateWarn $plan) { "also with players connected, warned $(Get-UpdateWarn $plan) minutes ahead" } elseif ($plan.WithPlayers) { 'also with players connected, without warning' } else { 'only with nobody connected' })." }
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
    $players = "$(Read-Host 'Also update while players are connected? [y/N]')" -match '\A(y|yes)\z'
    $warn = 0
    if ($players) {
        $text = "$(Read-Host 'Minutes of warning to the players before the restart, 1 to 30, or 0 for none [5]')".Trim()
        if (-not $text) { $text = '5' }
        Require ($text -cmatch '\A[0-9]{1,2}\z' -and [int]$text -le 30) 'Type a number from 0 to 30.'
        $warn = [int]$text
    }
    Show-TaskPolicyNotice
    $phrase = "AUTO UPDATE $($Config.Identity)"
    Require ("$(Read-Host "Type $phrase")" -ceq $phrase) 'Cancelled.'
    # The sign-in run finishes an update that a power cut interrupted; otherwise it only checks the hour.
    $trigger = @((New-ScheduledTaskTrigger -Daily -At $start), (New-ScheduledTaskTrigger -AtLogOn -User $identity.Name))
    $principal = New-ScheduledTaskPrincipal -UserId $identity.Name -LogonType Interactive -RunLevel Limited
    $arguments = '-NoProfile -NonInteractive ' + (Get-PolicyArgument) + $tail
    $action = New-ScheduledTaskAction -Execute (Get-Process -Id $PID).Path -Argument $arguments
    $settings = New-ScheduledTaskSettingsSet -MultipleInstances IgnoreNew -ExecutionTimeLimit ([TimeSpan]::Zero)
    Write-JsonFile (Get-AutoUpdateFile $root) ([ordered]@{Start=$start; End=$end; WithPlayers=[bool]$players; Warn=$warn})
    try { Register-ScheduledTask -TaskName $name -Action $action -Principal $principal -Trigger $trigger -Settings $settings | Out-Null }
    catch { Remove-Item -LiteralPath (Get-AutoUpdateFile $root) -Force; throw }
    Write-Good 'Automatic updates are on.'
}
