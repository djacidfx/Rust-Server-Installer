# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2023-2026 WildCat Studio
. "$PSScriptRoot/Console.ps1"
. "$PSScriptRoot/Monitor.ps1"
# Seconds to wait for a process that is leaving, and for one that only cannot be read at this moment.
$ExitPatience = 180
$VerifyPatience = 5

# The running server of this folder, or nothing. Windows keeps listing a process for a while after it
# ends, without its path: Rust takes long to leave memory. That is not a server that cannot be verified.
function Get-ServerProcess {
    $waiting = [Diagnostics.Stopwatch]::StartNew()
    while ($true) {
        $unsure = $null
        $matchesHere = @()
        foreach ($entry in @(Get-CimInstance Win32_Process -Filter "Name='RustDedicated.exe'")) {
            if ($entry.ExecutablePath -and $entry.ExecutablePath -ne $exe) { continue }
            $process = Get-Process -Id $entry.ProcessId -ErrorAction SilentlyContinue
            # Gone, or ended and only still listed. Neither is running, whoever still holds a handle to it.
            if (-not $process -or ($process.PSObject.Properties['HasExited'] -and $process.HasExited)) { continue }
            if (-not $entry.ExecutablePath -or -not $process.Path) { $unsure = $entry; continue }
            Require ($process.Path -eq $exe) 'Process changed. Try again.'
            $matchesHere += $process
        }
        if (-not $unsure) { break }
        # A process with no handles left is on its way out and is waited for. One that still has them is
        # running, and after a moment's grace it is refused.
        $patience = if ($unsure.PSObject.Properties['HandleCount'] -and $unsure.HandleCount -eq 0) { $ExitPatience } else { $VerifyPatience }
        Require ($waiting.Elapsed.TotalSeconds -lt $patience) 'Cannot verify a running server. Check Task Manager.'
        [Threading.Thread]::Sleep(250)
    }
    Require ($matchesHere.Count -le 1) 'Multiple servers detected in this folder.'
    if ($matchesHere.Count) { return $matchesHere[0] }
}

function Test-Listening($Process) {
    $tcp = @(Get-NetTCPConnection -State Listen | Where-Object {
        $_.OwningProcess -eq $Process.Id -and $_.LocalPort -eq $c.RconPort
    })
    foreach ($listener in $tcp) {
        Require ($listener.LocalAddress -eq '127.0.0.1') 'Unexpected RCON address. Shut down at the console.'
    }
    $udp = @(Get-NetUDPEndpoint | Where-Object { $_.OwningProcess -eq $Process.Id } |
        Select-Object -ExpandProperty LocalPort)
    return ($tcp.Count -le 1 -and $c.GamePort -in $udp -and $c.QueryPort -in $udp)
}

function Start-ServerWindow([string]$Line) {
    $shell = (Get-Process -Id $PID).Path
    $env:WILDCAT_LAUNCH_LINE = $Line
    try {
        & $shell -NoProfile -NonInteractive -File (Join-Path $PSScriptRoot 'ServerLaunch.ps1') -Exe $exe -WorkingDirectory $gameDir
        Require ($LASTEXITCODE -eq 0) 'The server could not be started.'
    } finally { $env:WILDCAT_LAUNCH_LINE = $null }
}

function Wait-ServerProcess {
    for ($attempt=0; $attempt -lt 20; $attempt++) {
        $found = Get-ServerProcess
        if ($found) { return $found }
        Start-Sleep -Milliseconds 500
    }
    throw 'Exited during startup. Inspect server.log privately.'
}

# The game overwrites its log at each start, so the last few are kept under a dated name.
function Backup-ServerLog([string]$Path,[int]$Keep = 5) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return }
    Assert-Private $Path
    $folder = Split-Path $Path
    [IO.File]::Copy($Path,(Join-Path $folder ('server-' + (Get-Date -Format 'yyyyMMdd-HHmmss-fff') + '.log')),$false)
    $old = @(Get-ChildItem -LiteralPath $folder -File | Where-Object Name -CMatch '\Aserver-[0-9]{8}-[0-9]{6}-[0-9]{3}\.log\z' |
        Sort-Object Name -Descending | Select-Object -Skip $Keep)
    foreach ($file in $old) { Remove-Item -LiteralPath $file.FullName -Force }
}

# Writes the backup, keeps the old log and launches. Returns the running process.
function Start-Launch([bool]$Unverified,[bool]$SkipBackup) {
    if ($c.BackupBeforeStart -eq $true -and -not $SkipBackup) {
        $made = Get-Date -Format 'yyyyMMdd-HHmmss-fff'
        New-IdentityBackup $InstallRoot $identityDir $made
        # Get-Member rather than indexing, because settings arrive as an object.
        $keep = if ($c.PSObject.Properties['BackupKeep']) { $c.BackupKeep } else { 0 }
        if ($keep -and -not $Unverified) { Remove-OldSnapshots (Join-Path $InstallRoot 'backups') $keep $made }
    }
    # Keeping old logs is a convenience; it never stops a start.
    try { Backup-ServerLog $logFile } catch { Write-Warning "The previous log was not kept: $($_.Exception.Message)" }
    # Checked at every start, because a restore or an edit can turn it back on.
    Disable-CarbonUpdates $gameDir
    $line = Get-LaunchLine $c $logFile
    Start-ServerWindow $line
    Set-Content -LiteralPath (Get-SessionMarker $InstallRoot) -Value "$($c.Identity) $([datetime]::UtcNow.ToString('o'))" -Encoding ASCII
    return (Wait-ServerProcess)
}

function Start-Game([switch]$SkipBackup,[switch]$Unattended) {
    Require ($null -eq (Get-ServerProcess)) 'Already running.'
    $marker = Get-SessionMarker $InstallRoot
    $unverified = Test-Path -LiteralPath $marker
    if ($unverified) {
        Write-Warning 'The last run ended without a verified save. Starting loads the last save on disk.'
        # Unattended is used only to bring back a server that an automatic update had taken down.
        Require ($Unattended -or (Read-Host "Type START $($c.Identity) to continue") -ceq "START $($c.Identity)") 'Cancelled.'
    }
    # An earlier watch has to be gone first, so that it can neither take the new one's place nor cancel it.
    Stop-CrashWatch $InstallRoot
    $p = Start-Launch $unverified $SkipBackup.IsPresent
    # Held from the start, so the exit code can still be read if it ends during startup.
    try { $null = $p.Handle } catch {}
    if (Test-CrashRestart $c) {
        try {
            Start-ConfirmedWatch $InstallRoot
            Write-Host 'Crash restart is on. Its watch runs in a minimized window; closing that window turns it off for this run.'
        } catch { Write-Warning "The server started, but crash restart is not watching it: $($_.Exception.Message)" }
    }
    Start-Observer $InstallRoot
    for ($attempt=0; $attempt -lt 180; $attempt++) {
        Start-Sleep -Seconds 5
        # An automatic update tells a closed window from a failed start by this.
        if ($p.HasExited) { try { $script:StartExitCode = $p.ExitCode } catch {} }
        Require (-not $p.HasExited) 'Exited during startup. Inspect server.log privately.'
        if (Test-Listening $p) {
            Write-Host "Listening. Try client.connect 127.0.0.1:$($c.GamePort) from Rust on this PC."
            return
        }
    }
    throw 'Startup unconfirmed. Check status and logs. The process may still be running.'
}

function Open-ServerLog {
    Assert-Private $logFile
    return [IO.File]::Open($logFile,'Open','Read','ReadWrite, Delete')
}

# Proof of a save is a new log line and a rewritten world file, both after the stop request.
# Autosaves count, so the exit check also limits how old that save may be.
function Test-SaveEvidence([long]$Offset,[datetime]$Since,[datetime]$ExitedAt=[datetime]::MinValue) {
    $stream = Open-ServerLog
    try {
        Require ($stream.Length -ge $Offset) 'The server log was replaced during shutdown. Save unverified.'
        $null = $stream.Seek($Offset,'Begin')
        $added = [IO.StreamReader]::new($stream).ReadToEnd()
    } finally { $stream.Dispose() }
    if ($added -cnotmatch '(?m)^Saving complete\r?$') { return $false }
    # Custom map saves are named after the map. Each identity folder serves one server.
    $world = if (Get-MapUrl $c) { '\.[0-9]+\.sav\z' }
        else { '^proceduralmap\.' + $c.WorldSize + '\.' + $c.Seed + '\.[0-9]+\.sav\z' }
    $oldest = $Since
    if ($ExitedAt -ne [datetime]::MinValue -and $ExitedAt.AddSeconds(-30) -gt $oldest) { $oldest = $ExitedAt.AddSeconds(-30) }
    return @(Get-ChildItem -LiteralPath $identityDir -File |
        Where-Object { $_.Name -cmatch $world -and $_.LastWriteTimeUtc -ge $oldest }).Count -gt 0
}

function Send-ServerCommand($Process,[ValidateSet('server.save','quit')][string]$Command) {
    Use-ConsoleLock $InstallRoot {
        $shell = (Get-Process -Id $PID).Path
        & $shell -NoProfile -NonInteractive -File (Join-Path $PSScriptRoot 'ConsoleCommand.ps1') -ProcessId $Process.Id -Command $Command -ExpectedPath $exe
        Require ($LASTEXITCODE -eq 0) "Could not type $Command into the server console. Nothing was forced."
    }
}

function Stop-Game([switch]$UseConsole) {
    # Asked to stop: a pending or later crash restart is cancelled first, even if this stop fails.
    Disable-CrashWatch $InstallRoot
    $p = Get-ServerProcess
    $marker = Get-SessionMarker $InstallRoot
    if (-not $p) {
        if (Test-Path -LiteralPath $marker) {
            Write-Warning 'The last run ended without a verified save. Check the world, then run confirm.'
        } else { Write-Host 'Already stopped.' }
        return
    }
    # Keeping a handle open is what makes the exit code readable for a process started elsewhere.
    $null = $p.Handle
    Set-Content -LiteralPath $marker -Value "$($c.Identity) stop requested" -Encoding ASCII
    $stream = Open-ServerLog
    try { $offset = $stream.Length } finally { $stream.Dispose() }
    $since = [datetime]::UtcNow
    if ($UseConsole) {
        Send-ServerCommand $p 'server.save'
        $saved = $false
        for ($attempt=0; $attempt -lt 75 -and -not $saved; $attempt++) {
            Start-Sleep -Seconds 2
            Require (-not $p.HasExited) 'The server exited before a save was confirmed.'
            $saved = Test-SaveEvidence $offset $since
        }
        Require $saved 'No new save confirmed. The server is still running. Use its console.'
        # An automatic update tells its own quit apart from one the administrator typed.
        $script:QuitTyped = $true
        Send-ServerCommand $p 'quit'
        Set-Content -LiteralPath $marker -Value "$($c.Identity) quit sent" -Encoding ASCII
    } else {
        Write-Host 'In the Rust server window enter server.save, wait for Saving complete, then enter quit within 30 seconds.'
    }
    Require ($p.WaitForExit(300000)) 'Still running. No forced shutdown attempted.'
    # Rust ends quit by killing its own process, which Windows reports as -1. The save check below still applies.
    Require ($p.ExitCode -in @(0,-1)) 'Abnormal exit. Check the save, then run confirm.'
    Require (Test-SaveEvidence $offset $since $p.ExitTime.ToUniversalTime()) 'No world save within 30 seconds of exit. Check the world, then run confirm.'
    Remove-Item -LiteralPath $marker
    Write-Host 'Stopped. A new world save is confirmed on disk.'
}

# Crash restart is opt-in. A small watch process waits for the server to end and starts it again,
# at most three times in ten minutes. A manager stop, any maintenance, a quit typed in the server
# window, closing that window and signing out all leave the server stopped.
$CrashLimit = 3
$CrashWindowMinutes = 10
$CrashDelays = @(10,30,90)
# 0 and -1: quit (Rust ends itself with -1). Then: window closed, and Windows ending the session.
$DeliberateExitCodes = @(0,-1,-1073741510,1073807364)
# Only a person ends it with these: the window closed, or Windows ending the session.
$ClosedExitCodes = @(-1073741510,1073807364)

function Test-CrashRestart($Config) {
    if ($Config -is [Collections.IDictionary]) { return $Config['CrashRestart'] -eq $true }
    return [bool]($Config.PSObject.Properties['CrashRestart'] -and $Config.CrashRestart -eq $true)
}

# The watch acts only while this file exists and still holds the value it saw.
# Thread sleeps, because another process holds these files only for an instant.
function Invoke-SharedFile([scriptblock]$Use) {
    for ($attempt=1; ; $attempt++) {
        try { return (& $Use) }
        catch [IO.IOException] { if ($attempt -ge 40) { throw }; [Threading.Thread]::Sleep(50) }
    }
}

function Read-SharedText([string]$File) {
    if (-not (Test-Path -LiteralPath $File)) { return '' }
    return (Invoke-SharedFile { if (Test-Path -LiteralPath $File) { "$([IO.File]::ReadAllText($File))".Trim() } else { '' } })
}

function Get-ArmedToken([string]$Root) { return (Read-SharedText (Join-Path $Root 'crash-restart.armed')) }

function Enable-CrashWatch([string]$Root) {
    $history = Join-Path $Root 'crash-restart.history'
    if (Test-Path -LiteralPath $history) { Remove-Item -LiteralPath $history -Force }
    foreach ($name in 'crash-restart.backup','crash-restart.hung') {
        $path = Join-Path $Root $name
        if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path -Force }
    }
    $file = Join-Path $Root 'crash-restart.armed'
    $token = [guid]::NewGuid().ToString()
    Invoke-SharedFile { [IO.File]::WriteAllText($file,$token) }
}

# A manager action disarms whatever is armed. A watch passes its own token and can cancel only that,
# so an old watch never cancels one armed after it.
function Disable-CrashWatch([string]$Root,[string]$Token) {
    $file = Join-Path $Root 'crash-restart.armed'
    if (-not (Test-Path -LiteralPath $file)) { return }
    if (-not $Token) { Invoke-SharedFile { [IO.File]::Delete($file) }; return }
    Invoke-SharedFile {
        # Compared and emptied while no one else can write it.
        if (-not (Test-Path -LiteralPath $file)) { return }
        $stream = [IO.File]::Open($file,'Open','ReadWrite','None')
        try {
            $reader = [IO.StreamReader]::new($stream)
            if ($reader.ReadToEnd().Trim() -ceq $Token) { $stream.SetLength(0) }
        } finally { $stream.Dispose() }
    }
}

function Test-WatchProcess([string]$Root) {
    $path = Join-Path $Root 'watch.lock'
    if (-not (Test-Path -LiteralPath $path)) { return $false }
    try { [IO.File]::Open($path,'Open','ReadWrite','None').Dispose(); return $false }
    catch [IO.IOException] { return $true }
}

# True only when a running watch has taken up what is armed now.
function Test-CrashWatching([string]$Root) {
    $token = Get-ArmedToken $Root
    if (-not $token) { return $false }
    if ((Read-SharedText (Join-Path $Root 'crash-restart.watching')) -cne $token) { return $false }
    return (Test-WatchProcess $Root)
}

# Cancels any pending restart and waits for the watch to leave, so its folder can be changed.
function Stop-CrashWatch([string]$Root) {
    Disable-CrashWatch $Root
    for ($attempt=0; $attempt -lt 30; $attempt++) {
        if (-not (Test-WatchProcess $Root)) { return }
        Start-Sleep -Milliseconds 500
    }
    throw 'The crash restart watch is still running. Close its window, then try again.'
}

# Arms, starts the watch and waits until it holds the running server. Otherwise nothing stays armed.
function Start-ConfirmedWatch([string]$Root) {
    Stop-CrashWatch $Root
    try {
        Enable-CrashWatch $Root
        Start-CrashWatch $Root
        for ($attempt=0; $attempt -lt 60; $attempt++) {
            if (Test-CrashWatching $Root) { return }
            Require ([bool](Get-ArmedToken $Root)) 'The server ended before the watch could take it up.'
            Start-Sleep -Milliseconds 500
        }
        throw 'The watch did not start within 30 seconds.'
    } catch { Disable-CrashWatch $Root; throw }
}

function Get-CrashRestartState($Config,[string]$Root,[bool]$Running) {
    if (-not (Test-CrashRestart $Config)) { return 'off' }
    if (Test-CrashWatching $Root) { return 'on, watching' }
    if ($Running) { return 'on, but NOT watching this run' }
    return 'on, from the next start'
}

function Write-CrashLog([string]$Root,[string]$Text) { Write-BoundedLog (Join-Path $Root 'crash-restart.log') $Text }

# The last 200 entries of a small log of this manager's own.
function Write-BoundedLog([string]$file,[string]$Text) {
    Write-Host $Text
    $lines = @()
    if (Test-Path -LiteralPath $file) { $lines = @(Get-Content -LiteralPath $file | Select-Object -Last 199) }
    $lines += (Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + ' ' + $Text
    Set-Content -LiteralPath $file -Value $lines -Encoding UTF8
}

# Restart times inside the window, as UTC ticks.
function Get-RecentRestarts([string]$Root) {
    $file = Join-Path $Root 'crash-restart.history'
    if (-not (Test-Path -LiteralPath $file)) { return }
    $oldest = [datetime]::UtcNow.AddMinutes(-$CrashWindowMinutes).Ticks
    Get-Content -LiteralPath $file | Where-Object { $_ -cmatch '\A[0-9]{1,19}\z' -and [long]$_ -ge $oldest }
}

function Start-CrashWatch([string]$Root) {
    $manager = Join-Path $Root 'management/Manage-RustServer.ps1'
    Require (Test-Path -LiteralPath $manager) 'The management copy is missing. Run launchers.'
    $arguments = '-NoProfile -NonInteractive ' + (Get-PolicyArgument) + '-File "' + $manager + '" watch -InstallRoot "' + $Root + '"'
    # A working folder outside the installation, so the watch never holds it open.
    Start-Process -FilePath (Get-Process -Id $PID).Path -ArgumentList $arguments -WindowStyle Minimized -WorkingDirectory (Split-Path $Root)
}

function Get-FreeBytes([string]$Path) { return [IO.DriveInfo]::new([IO.Path]::GetPathRoot($Path)).AvailableFreeSpace }

# Restarts must not fill the disk with copies: one for a run of restarts, and none when space is short.
# Nothing is said to be backed up unless a backup was really made.
function Save-RestartBackup([string]$Root,[string]$Live) {
    $record = Join-Path $Root 'crash-restart.backup'
    if (@(Get-RecentRestarts $Root).Count -gt 1 -and (Test-Path -LiteralPath $record)) {
        $earlier = "$(Get-Content -LiteralPath $record)".Trim()
        if ($earlier -and (Test-Path -LiteralPath (Join-Path $Root "backups/$earlier"))) {
            Write-CrashLog $Root "No new backup: $earlier was made earlier in this run of restarts."
            return
        }
    }
    $size = Get-ItemSize $Live
    foreach ($part in @(Get-ModParts $Root)) { $size += Get-ItemSize $part.Path }
    if ((Get-FreeBytes $Root) -lt (20GB + $size)) {
        Write-CrashLog $Root 'No backup before this restart: less than 20 GiB would stay free.'
        return
    }
    $name = Get-Date -Format 'yyyyMMdd-HHmmss-fff'
    New-IdentityBackup $Root $Live $name
    Set-Content -LiteralPath $record -Value $name -Encoding ASCII
    Write-CrashLog $Root "Backed up as $name before this restart."
}

# One restart attempt under the manager lock. Returns the new process, or nothing.
function Invoke-CrashRestart([string]$Root,[string]$Token) {
    $held = $null
    for ($attempt=0; $attempt -lt 30 -and -not $held; $attempt++) {
        if ((Get-ArmedToken $Root) -cne $Token) { return }
        try { $held = [IO.File]::Open((Join-Path $Root 'manager.lock'),'OpenOrCreate','ReadWrite','None') }
        catch [IO.IOException] { Start-Sleep -Seconds 2 }
    }
    if (-not $held) {
        Write-CrashLog $Root 'Not restarted: another management operation is running.'
        Disable-CrashWatch $Root $Token
        Send-Notice $Root 'restart-limit'
        return
    }
    try {
        if ((Get-ArmedToken $Root) -cne $Token) { return }
        $running = Get-ServerProcess
        if ($running) { return $running }
        # Read and checked again, because files may have changed since the watch started.
        $c = Read-ServerConfig (Join-Path $Root 'server-config.json')
        if (-not (Test-CrashRestart $c) -or $c.InstallRoot -ne $Root) { Disable-CrashWatch $Root $Token; return }
        $game = Join-Path $Root 'game'
        $live = Join-Path $game "server/$($c.Identity)"
        $secret = Join-Path $live 'cfg/server.cfg'
        foreach ($path in @($Root,$game,(Join-Path $game 'RustDedicated.exe'),$live,(Join-Path $live 'cfg'),$secret)) { Assert-Private $path }
        Assert-ServerCredential $secret
        Assert-StartIsolated $c @(Get-Installations (Split-Path $Root))
        if ($c.BackupBeforeStart -eq $true) { Save-RestartBackup $Root $live }
        $process = Start-Launch $true $true
        Write-CrashLog $Root 'Server started again. The last save stays unconfirmed until a confirmed stop.'
        Start-Observer $Root
        return $process
    } catch {
        Write-CrashLog $Root "Restart failed: $($_.Exception.Message)"
    } finally { $held.Dispose() }
}

function Invoke-CrashWatch([string]$Root) {
    $own = $null
    for ($attempt=0; $attempt -lt 20 -and -not $own; $attempt++) {
        try { $own = [IO.File]::Open((Join-Path $Root 'watch.lock'),'OpenOrCreate','ReadWrite','None') }
        catch [IO.IOException] { Start-Sleep -Milliseconds 500 }
    }
    if (-not $own) { return }
    try {
        $process = Get-ServerProcess
        $first = $true
        while ($true) {
            $token = Get-ArmedToken $Root
            if (-not $token) { return }
            if ($process) {
                # Opened now, so the exit code can still be read after the process ends.
                $null = $process.Handle
                # Tells whoever started this watch that the server is now in hand.
                Invoke-SharedFile { [IO.File]::WriteAllText((Join-Path $Root 'crash-restart.watching'),$token) }
                while (-not $process.WaitForExit(2000)) { if ((Get-ArmedToken $Root) -cne $token) { break } }
                if ((Get-ArmedToken $Root) -cne $token) { $process = Get-ServerProcess; continue }
                $code = $process.ExitCode
                # The monitor ends a frozen server; its exit code alone would look like a quit.
                $mark = Join-Path $Root 'crash-restart.hung'
                $hung = (Read-SharedText $mark) -ceq "$($process.Id)"
                if (Test-Path -LiteralPath $mark) { Remove-Item -LiteralPath $mark -Force }
                if (-not $hung -and $code -in $DeliberateExitCodes) {
                    Write-CrashLog $Root "The server was closed on purpose or ended normally (code $code). Not restarted."
                    Disable-CrashWatch $Root $token
                    return
                }
                if (-not $hung) {
                    Write-CrashLog $Root "The server ended unexpectedly (code $code)."
                    Send-Notice $Root 'crash'
                }
            } elseif ($first) {
                # Without having seen it run there is no telling why it ended.
                Write-CrashLog $Root 'The server was not running when the watch began. Not restarted.'
                Disable-CrashWatch $Root $token
                return
            }
            $first = $false
            $recent = @(Get-RecentRestarts $Root)
            if ($recent.Count -ge $CrashLimit) {
                Write-CrashLog $Root "Gave up after $CrashLimit restarts in $CrashWindowMinutes minutes. Check server.log, then start by hand."
                Disable-CrashWatch $Root $token
                Send-Notice $Root 'restart-limit'
                return
            }
            $delay = $CrashDelays[$recent.Count]
            Write-CrashLog $Root "Restart $($recent.Count + 1) of $CrashLimit in $delay seconds."
            for ($second=0; $second -lt $delay -and (Get-ArmedToken $Root) -ceq $token; $second++) { Start-Sleep -Seconds 1 }
            if ((Get-ArmedToken $Root) -cne $token) { $process = Get-ServerProcess; continue }
            # Counted before trying, so an attempt that fails in any way still uses up the limit.
            Add-Content -LiteralPath (Join-Path $Root 'crash-restart.history') -Value ([datetime]::UtcNow.Ticks) -Encoding ASCII
            $process = Invoke-CrashRestart $Root $token
        }
    } finally { $own.Dispose() }
}

function Set-CrashRestart($Current,[string]$File,[string]$Root) {
    $on = Test-CrashRestart $Current
    Write-Host "Crash restart is $(if ($on) { 'on' } else { 'off' })."
    Write-Host "If the server ends unexpectedly it is started again, at most $CrashLimit times in $CrashWindowMinutes minutes, waiting longer each time."
    Write-Host 'It never restarts after a manager stop, a quit typed in the server window, closing that window, or during maintenance.'
    Write-Host 'It works only while you stay signed in. A frozen server is handled only if you also choose that below.'
    Write-Host 'A restart loads the last save on disk without asking.'
    $log = Join-Path $Root 'crash-restart.log'
    if (Test-Path -LiteralPath $log) { Get-Content -LiteralPath $log -Tail 10 | ForEach-Object { Write-Host "  $_" } }
    $word = if ($on) { 'DISABLE' } else { 'ENABLE' }
    Require ((Read-Host "Type $word $($Current.Identity) to change it") -ceq "$word $($Current.Identity)") 'Cancelled.'
    if (-not $Current.PSObject.Properties['CrashRestart']) { $Current | Add-Member NoteProperty CrashRestart $false }
    $Current.CrashRestart = -not $on
    $hang = $false
    if (-not $on) {
        Write-Host 'A frozen server: no reply to the status query and no new log line for about five minutes, after it had been answering.'
        $hang = "$(Read-Host 'Also close a frozen server and start it again? Progress since its last save is lost [y/N]')" -match '\A(y|yes)\z'
    }
    if (-not $Current.PSObject.Properties['HangRestart']) { $Current | Add-Member NoteProperty HangRestart $false }
    $Current.HangRestart = [bool]$hang
    Write-JsonFile $File $Current
    Disable-CrashWatch $Root
    if ($on) { Write-Host 'Crash restart is now off.'; return }
    if (-not (Get-ServerProcess)) { Write-Host 'Crash restart is now on. The watch starts with the next start.'; return }
    try {
        Start-ConfirmedWatch $Root
        Write-Host 'Crash restart is now on and watching the running server.'
        Start-Observer $Root
    } catch { Write-Warning "Crash restart is on in the settings, but nothing is watching the running server: $($_.Exception.Message) Restart the server." }
}
