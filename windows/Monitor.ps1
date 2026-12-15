# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2023-2026 WildCat Studio
# Player count and server FPS history, and notice of an unexpected stop. Both are opt-in. A small
# monitor runs beside one run of the server. History holds times and numbers only.

$SampleSeconds = 300
# 30 days of samples at one every five minutes.
$HistoryLimit = 8640
# A server that answered before is called unresponsive only after this many checks, a minute apart,
# with no reply to the status query and nothing new in its log.
$HealthSeconds = 60
$HangChecks = 5

function Test-HistoryEnabled([string]$Root) { return Test-Path -LiteralPath (Join-Path $Root 'history.on') }
function Test-ObserverWanted([string]$Root) { return (Test-HistoryEnabled $Root) -or (Test-NotifyEnabled $Root) -or (Test-HangRestartChosen $Root) }

function Test-HangRestart($Config) {
    return (Test-CrashRestart $Config) -and [bool]($Config.PSObject.Properties['HangRestart'] -and $Config.HangRestart -eq $true)
}

function Test-HangRestartChosen([string]$Root) {
    try { return Test-HangRestart (Get-Content -Raw -LiteralPath (Join-Path $Root 'server-config.json') | ConvertFrom-Json) }
    catch { return $false }
}

# True from the check that reaches the limit until the server answers or writes again. Loading a world
# never counts: it has to have answered first.
function Test-ServerHung($State,[bool]$Answered,[long]$LogLength) {
    $grew = $LogLength -ne $State.LogLength
    $State.LogLength = $LogLength
    if ($Answered) { $State.Answered = $true; $State.Misses = 0; return $false }
    if (-not $State.Answered) { return $false }
    if ($grew) { $State.Misses = 0; return $false }
    $State.Misses++
    return $State.Misses -ge $HangChecks
}

# Ends a frozen server so that the crash restart watch starts it again, inside the watch's own limits.
# Returns false, and leaves the process alone, unless every condition holds.
function Stop-HungServer([string]$Root,$Process,[switch]$Quiet) {
    if (-not (Test-HangRestartChosen $Root) -or -not (Test-CrashWatching $Root)) { return $false }
    if (@(Get-RecentRestarts $Root).Count -ge $CrashLimit) {
        if (-not $Quiet) { Write-CrashLog $Root 'The server is not answering. Not closed: the restart limit is reached.' }
        return $false
    }
    $held = $null
    # Maintenance, including a stop, holds this lock and is left to finish.
    try { $held = [IO.File]::Open((Join-Path $Root 'manager.lock'),'OpenOrCreate','ReadWrite','None') }
    catch [IO.IOException] { return $false }
    try {
        if ($Process.HasExited) { return $false }
        Write-CrashLog $Root 'The server stopped answering. Closing it so that crash restart can start it again.'
        # Tells the watch that this end was not chosen by the administrator.
        Set-Content -LiteralPath (Join-Path $Root 'crash-restart.hung') -Value $Process.Id -Encoding ASCII
        $Process.Kill()
        return $true
    } finally { $held.Dispose() }
}


# An unknown value stays empty. Nothing is filled in or estimated.
function Add-HistorySample([string]$Root,$Players,$Fps) {
    $file = Join-Path $Root 'history.csv'
    $lines = @()
    if (Test-Path -LiteralPath $file) { $lines = @(Get-Content -LiteralPath $file | Select-Object -Last ($HistoryLimit - 1)) }
    $invariant = [cultureinfo]::InvariantCulture
    $lines += '{0},{1},{2}' -f [datetime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ',$invariant),
        $(if ($null -ne $Players) { ([int]$Players).ToString($invariant) }),
        $(if ($null -ne $Fps) { ([double]$Fps).ToString('0.#',$invariant) })
    $temp = "$file.new"
    Set-Content -LiteralPath $temp -Value $lines -Encoding ASCII
    if (Test-Path -LiteralPath $file) { [IO.File]::Replace($temp,$file,"$file.previous") } else { [IO.File]::Move($temp,$file) }
}

function Get-HistorySamples([string]$Root) {
    $file = Join-Path $Root 'history.csv'
    if (-not (Test-Path -LiteralPath $file)) { return }
    $invariant = [cultureinfo]::InvariantCulture
    foreach ($line in Get-Content -LiteralPath $file) {
        if ($line -cnotmatch '\A([0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z),([0-9]{0,4}),([0-9]{0,6}(\.[0-9])?)\z') { continue }
        $time = $Matches[1]; $players = $Matches[2]; $fps = $Matches[3]
        [pscustomobject]@{
            Time=[datetime]::ParseExact($time,'yyyy-MM-ddTHH:mm:ssZ',$invariant,[Globalization.DateTimeStyles]'AssumeUniversal')
            Players=$(if ($players) { [int]$players })
            Fps=$(if ($fps) { [double]::Parse($fps,$invariant) })
        }
    }
}

function Show-History([string]$Root) {
    Write-Host "History recording is $(if (Test-HistoryEnabled $Root) { 'on' } else { 'off' }). Numbers only: no names or IDs."
    $samples = @(Get-HistorySamples $Root)
    if (-not $samples.Count) { Write-Host 'No samples recorded yet.'; return }
    Write-Host ''
    Write-Host ('{0,-12}{1,8}{2,14}{3,14}' -f 'Day','Samples','Players avg/max','FPS avg/low')
    foreach ($day in @($samples | Group-Object { $_.Time.ToString('yyyy-MM-dd') } | Sort-Object Name | Select-Object -Last 30)) {
        $players = @($day.Group | Where-Object { $null -ne $_.Players } | ForEach-Object Players)
        $fps = @($day.Group | Where-Object { $null -ne $_.Fps } | ForEach-Object Fps)
        $p = if ($players.Count) { $m = $players | Measure-Object -Average -Maximum; '{0:0.#}/{1}' -f $m.Average,$m.Maximum } else { '-' }
        $f = if ($fps.Count) { $m = $fps | Measure-Object -Average -Minimum; '{0:0.#}/{1:0.#}' -f $m.Average,$m.Minimum } else { '-' }
        Write-Host ('{0,-12}{1,8}{2,14}{3,14}' -f $day.Name,$day.Count,$p,$f)
    }
    Write-Host ''
    Write-Host 'Latest samples (- means it could not be read):'
    foreach ($sample in @($samples | Select-Object -Last 12)) {
        Write-Host ('  {0:yyyy-MM-dd HH:mm}  players {1,-5} FPS {2}' -f $sample.Time,
            $(if ($null -ne $sample.Players) { $sample.Players } else { '-' }),$(if ($null -ne $sample.Fps) { $sample.Fps } else { '-' }))
    }
}

# Records one sample of a server that is ready. FPS needs serverinfo typed into the window; after three
# replies that could not be read back it stops typing for the rest of this run.
function Save-HistorySample([string]$Root,$Config,$Process,$State) {
    if (-not (Test-Listening $Process)) { return }
    $players = $null
    $fps = $null
    if ("$(Get-PlayerCount $Config.Bind $Config.QueryPort)" -match '\A([0-9]{1,4})/') { $players = [int]$Matches[1] }
    if ($State.FpsMisses -lt 3) {
        try {
            $reply = Invoke-ConsoleQuery $Process 'serverinfo' { param($Text) Find-ConsoleJson $Text 'serverinfo' }
            $number = 0.0
            if ($null -ne $reply.Value -and [double]::TryParse(([string]$reply.Value.Items[0].Framerate),[Globalization.NumberStyles]::Float,[cultureinfo]::InvariantCulture,[ref]$number) -and
                $number -ge 0 -and $number -lt 100000) { $fps = $number }
        } catch {}
        if ($null -eq $fps) { $State.FpsMisses++ } else { $State.FpsMisses = 0 }
    }
    if ($null -ne $players -or $null -ne $fps) { Add-HistorySample $Root $players $fps }
}

function Disable-Observer([string]$Root) {
    $file = Join-Path $Root 'observer.armed'
    if (Test-Path -LiteralPath $file) { Invoke-SharedFile { [IO.File]::Delete($file) } }
}

function Test-ObserverProcess([string]$Root) {
    $path = Join-Path $Root 'observer.lock'
    if (-not (Test-Path -LiteralPath $path)) { return $false }
    try { [IO.File]::Open($path,'Open','ReadWrite','None').Dispose(); return $false }
    catch [IO.IOException] { return $true }
}

# Asks the monitor to leave and waits, so its folder can be changed.
function Stop-Observer([string]$Root) {
    Disable-Observer $Root
    for ($attempt=0; $attempt -lt 60; $attempt++) {
        if (-not (Test-ObserverProcess $Root)) { return }
        Start-Sleep -Milliseconds 500
    }
    throw 'The server monitor is still running. Close its window, then try again.'
}

# Never stops a start: without the monitor only history and the unexpected stop notice are missing.
function Start-Observer([string]$Root) {
    try {
        if (-not (Test-ObserverWanted $Root)) { return }
        $manager = Join-Path $Root 'management/Manage-RustServer.ps1'
        Require (Test-Path -LiteralPath $manager) 'The management copy is missing. Run launchers.'
        # A new value retires an earlier monitor; the new one waits for it to leave.
        $file = Join-Path $Root 'observer.armed'
        $token = [guid]::NewGuid().ToString()
        Invoke-SharedFile { [IO.File]::WriteAllText($file,$token) }
        $arguments = '-NoProfile -NonInteractive ' + (Get-PolicyArgument) + '-File "' + $manager + '" observe -InstallRoot "' + $Root + '"'
        Start-Process -FilePath (Get-Process -Id $PID).Path -ArgumentList $arguments -WindowStyle Minimized -WorkingDirectory (Split-Path $Root)
    } catch { Write-Warning "History and stop notices are not active for this run: $($_.Exception.Message)" }
}

# Follows one run of the server. A manager stop or a quit ends with a normal code and is not reported.
function Invoke-Observer([string]$Root) {
    $own = $null
    for ($attempt=0; $attempt -lt 60 -and -not $own; $attempt++) {
        try { $own = [IO.File]::Open((Join-Path $Root 'observer.lock'),'OpenOrCreate','ReadWrite','None') }
        catch [IO.IOException] { Start-Sleep -Milliseconds 500 }
    }
    if (-not $own) { return }
    try {
        $armed = Join-Path $Root 'observer.armed'
        $token = Read-SharedText $armed
        $process = Get-ServerProcess
        if (-not $token -or -not $process) { return }
        $null = $process.Handle
        $state = @{FpsMisses=0; Answered=$false; Misses=0; LogLength=-1L; Told=$false}
        $restarting = $false
        $next = [datetime]::UtcNow.AddSeconds(60)
        $check = [datetime]::UtcNow.AddSeconds($HealthSeconds)
        while (-not $process.WaitForExit(2000)) {
            if ((Read-SharedText $armed) -cne $token -or -not (Test-ObserverWanted $Root)) { return }
            # The crash restart watch reports the stop itself.
            $restarting = Test-CrashWatching $Root
            if ([datetime]::UtcNow -ge $check) {
                $check = [datetime]::UtcNow.AddSeconds($HealthSeconds)
                try {
                    $config = Read-ServerConfig (Join-Path $Root 'server-config.json')
                    if (Test-ServerHung $state ([bool](Get-PlayerCount $config.Bind $config.QueryPort)) (Get-LogLength)) {
                        # Reported once; closing it is tried again at each check until it can be.
                        $told = $state.Told
                        $state.Told = $true
                        if (-not $told) { Send-Notice $Root 'hang' }
                        if (-not (Stop-HungServer $Root $process -Quiet:$told) -and -not $told) {
                            Write-Host 'The server is not answering. It was left running; check its window.'
                        }
                    } elseif ($state.Misses -eq 0) { $state.Told = $false }
                } catch { Write-Host "No health check this time: $($_.Exception.Message)" }
            }
            if ([datetime]::UtcNow -lt $next) { continue }
            $next = [datetime]::UtcNow.AddSeconds($SampleSeconds)
            if (-not (Test-HistoryEnabled $Root)) { continue }
            try { Save-HistorySample $Root (Read-ServerConfig (Join-Path $Root 'server-config.json')) $process $state }
            catch { Write-Host "No sample this time: $($_.Exception.Message)" }
        }
        if ((Read-SharedText $armed) -ceq $token -and -not $restarting -and $process.ExitCode -notin $DeliberateExitCodes) {
            Send-Notice $Root 'crash'
        }
    } finally { $own.Dispose() }
}

function Invoke-HistoryCommand([string]$Root,[string[]]$Words,[bool]$Current) {
    Require ($Words.Count -le 1) 'Use history, history on, history off or history clear.'
    $word = if ($Words.Count) { $Words[0] } else { '' }
    if (-not $word -or $word -eq 'show') {
        Show-History $Root
        if (-not $word -and $env:WILDCAT_FROM_MENU) { $word = "$(Read-Host 'on, off, clear, or Enter to return')".Trim() }
        if (-not $word -or $word -eq 'show') { return }
    }
    Require ($word -in @('on','off','clear')) 'Use history, history on, history off or history clear.'
    $flag = Join-Path $Root 'history.on'
    if ($word -eq 'off') {
        if (Test-Path -LiteralPath $flag) { Remove-Item -LiteralPath $flag -Force }
        Write-Host 'History recording is off. Recorded samples are kept.'
        return
    }
    if ($word -eq 'clear') {
        Require ("$(Read-Host 'Type CLEAR to delete the recorded samples')" -ceq 'CLEAR') 'Cancelled.'
        foreach ($name in 'history.csv','history.csv.previous') {
            $path = Join-Path $Root $name
            if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path -Force }
        }
        Write-Host 'History cleared.'
        return
    }
    Set-Content -LiteralPath $flag -Value 'on' -Encoding ASCII
    Write-Host 'History recording is on: a sample every five minutes while the server runs and you stay signed in.'
    Write-Host 'For server FPS it types serverinfo into the server window. If the reply cannot be read back, FPS stays empty.'
    if (-not (Get-ServerProcess)) { return }
    if ($Current) { Start-Observer $Root } else { Write-Host 'Recording starts after upgrade and the next start.' }
}
