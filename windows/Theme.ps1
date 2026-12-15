# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2023-2026 WildCat Studio
# Presentation only. Nothing here decides what the manager does or claims a result it did not get.
# The source stays ASCII; box characters are built from their code points.

# Role = 24-bit colour for the enhanced mode, console colour for the classic mode.
$UiPalette = @{
    rust    = @('206;66;43','DarkRed')
    burnt   = @('184;92;56','DarkYellow')
    olive   = @('116;123;70','DarkGreen')
    amber   = @('229;185;75','Yellow')
    good    = @('101;184;106','Green')
    danger  = @('224;82;82','Red')
    text    = @('216;213;205','Gray')
    quiet   = @('140;140;140','DarkGray')
}

function Get-UiPreferencePath {
    if ([string]::IsNullOrWhiteSpace($env:LOCALAPPDATA)) { return $null }
    return (Join-Path $env:LOCALAPPDATA 'WildCatRustInterface.json')
}

# A missing or damaged file means the defaults. It never stops an operation.
function Get-UiPreference {
    $allowed = @{mode=@('auto','enhanced','classic','plain'); view=@('beginner','all'); arrows=@('off','on'); quips=@('on','off')}
    $result = @{mode='auto'; view='beginner'; arrows='off'; quips='on'}
    try {
        $path = Get-UiPreferencePath
        if ($path -and (Test-Path -LiteralPath $path -PathType Leaf) -and (Get-Item -LiteralPath $path -Force).Length -lt 4KB) {
            $saved = Get-Content -Raw -LiteralPath $path | ConvertFrom-Json
            foreach ($name in @($allowed.Keys)) {
                $property = $saved.PSObject.Properties[$name]
                if ($property -and [string]$property.Value -cin $allowed[$name]) { $result[$name] = [string]$property.Value }
            }
        }
    } catch {}
    return $result
}

function Save-UiPreference([hashtable]$Preference) {
    $path = Get-UiPreferencePath
    if (-not $path) { throw 'No private folder is available for preferences.' }
    $Preference | ConvertTo-Json | Set-Content -LiteralPath $path -Encoding ASCII
}

function Test-UiRedirected {
    try { return [bool][Console]::IsOutputRedirected } catch { return $true }
}

# Box characters and 24-bit colour need a terminal that takes both.
function Test-UiCapable {
    try {
        if (-not $Host.UI.SupportsVirtualTerminal) { return $false }
        $encoding = [Console]::OutputEncoding
        $sample = [string][char]0x2550
        return ($encoding.GetString($encoding.GetBytes($sample)) -ceq $sample)
    } catch { return $false }
}

function Get-UiMode {
    if ($env:WILDCAT_PLAIN -or $env:TERM -eq 'dumb' -or (Test-UiRedirected)) { return 'plain' }
    $mode = (Get-UiPreference).mode
    # A saved enhanced choice must not print raw codes on a console that cannot show them.
    if ($mode -eq 'enhanced' -and -not (Test-UiCapable)) { return 'classic' }
    if ($mode -ne 'auto') { return $mode }
    if (Test-UiCapable) { return 'enhanced' }
    return 'classic'
}

function Test-UiPlain { return (Get-UiMode) -eq 'plain' }

# Waiting for Enter only makes sense when a person is there to read the screen.
function Test-UiHold {
    try { return -not ((Test-UiRedirected) -or [Console]::IsInputRedirected) } catch { return $false }
}

# Words are never split unless one is longer than the line.
function Split-UiText([string]$Text,[int]$Width) {
    $line = ''
    foreach ($word in ($Text -split ' ')) {
        while ($word.Length -gt $Width) {
            if ($line) { $line; $line = '' }
            $word.Substring(0,$Width); $word = $word.Substring($Width)
        }
        if (-not $line) { $line = $word }
        elseif ($line.Length + 1 + $word.Length -le $Width) { $line = "$line $word" }
        else { $line; $line = $word }
    }
    $line
}

function Get-UiWidth {
    try { $width = [Console]::WindowWidth } catch { $width = 0 }
    if ($width -lt 20) { return 80 }
    return $width
}

# Colour is extra: every message also carries a word. NO_COLOR or plain mode turns it off.
function Write-Ui([string]$Text,[string]$Role) {
    $mode = Get-UiMode
    if (-not $Role -or $env:NO_COLOR -or $mode -eq 'plain') { Write-Host $Text; return }
    if ($mode -eq 'enhanced') {
        $escape = [string][char]27
        Write-Host "$escape[38;2;$($UiPalette[$Role][0])m$Text$escape[0m"
    } else { Write-Host $Text -ForegroundColor $UiPalette[$Role][1] }
}

function Write-Info([string]$Text) { Write-Ui "[INFO] $Text" 'text' }
function Write-Good([string]$Text) { Write-Ui "[ OK ] $Text" 'good' }
function Write-Caution([string]$Text) { Write-Ui "[WARN] $Text" 'amber' }
function Write-Danger([string]$Text) { Write-Ui "[DANGER] $Text" 'danger' }

function Get-UiRule([int]$Length) {
    if ((Get-UiMode) -eq 'enhanced') { return ([string][char]0x2550) * $Length }
    return '=' * $Length
}

# Original drawings. Each stays at six lines or fewer.
function Get-UiArt([string]$Name) {
    switch ($Name) {
        'cache' { return @(
            '      ______________',
            '     /  SUPPLY     \     what you bank today',
            '    /___CACHE_______\    survives tonight',
            '    |  [==]   [==]  |',
            '    |_______________|') }
        'tower' { return @(
            '        ((( o )))',
            '           /|\         signal tower',
            '          /-|-\',
            '         /--|--\',
            '        /___|___\') }
        'bench' { return @(
            '    _[]__/\__==__o_      maintenance bench',
            '   |_______________|',
            '     ||         ||') }
        'warning' { return @(
            '   /!\  /!\  /!\  /!\  /!\  /!\  /!\',
            '   !!   WORLD DATA WILL BE ERASED   !!',
            '   \!/  \!/  \!/  \!/  \!/  \!/  \!/') }
    }
}

function Show-Art([string]$Name) {
    if (-not $Name -or (Test-UiPlain) -or (Get-UiWidth) -lt 64) { return }
    $role = if ($Name -eq 'warning') { 'danger' } else { 'burnt' }
    foreach ($line in Get-UiArt $Name) { Write-Ui $line $role }
}

function Show-Banner {
    if ((Test-UiPlain) -or (Get-UiWidth) -lt 64) { return }
    $enhanced = (Get-UiMode) -eq 'enhanced'
    $inner = @(
        '    /\_/\      W I L D C A T   S T U D I O',
        '   ( x.o )     R U S T   S E R V E R   C R E W',
        '    > ^ <      salvaged, bolted down, kept running'
    )
    if ($enhanced) {
        Write-Ui (([string][char]0x2554) + (Get-UiRule 59) + [char]0x2557) 'rust'
        foreach ($line in $inner) { Write-Ui (([string][char]0x2551) + $line.PadRight(59) + [char]0x2551) 'rust' }
        Write-Ui (([string][char]0x255A) + (Get-UiRule 59) + [char]0x255D) 'rust'
        return
    }
    Write-Ui (' ' + ('_' * 61)) 'burnt'
    foreach ($line in $inner) { Write-Ui ('|#|' + $line.PadRight(55) + '|#|') 'burnt' }
    Write-Ui ('|#|' + ('_' * 55) + '|#|') 'burnt'
}

function Show-Screen([string]$Title,[switch]$Danger,[string]$Art) {
    if (Test-UiPlain) { Write-Host "== $Title =="; return }
    $role = if ($Danger) { 'danger' } else { 'amber' }
    $rule = Get-UiRule ([Math]::Min(63,(Get-UiWidth) - 1))
    Write-Ui $rule $role
    Write-Ui "  $Title" $role
    Write-Ui $rule $role
    Show-Art $Art
}

# Flavour text for long waits. It never states progress or success, and never appears in a warning.
function Get-UiQuips([switch]$Download) {
    if ($Download) { return @(
        'Rebuilding civilization, one gigabyte at a time.',
        'Large download ahead. Good time to argue about which monument is best.',
        'Gathering resources. No rock required.') }
    return @(
        'Somewhere a naked survivor is already planning to raid this box.',
        'No helicopters were provoked in the making of this step.',
        'If this were a furnace you would have metal fragments by now.',
        'Your future players have not yet lost a single door. Enjoy it.',
        'Rocks first, sulfur later, patience always.')
}

function Show-Quip([switch]$Download) {
    if ((Test-UiPlain) -or (Get-UiPreference).quips -ne 'on') { return }
    Write-Ui ('  ' + (Get-UiQuips -Download:$Download | Get-Random)) 'quiet'
}

# Numbered installation stages with the time each took.
function Start-Stage([int]$Number,[int]$Total,[string]$Label) {
    $script:Stage = @{Label="[$Number/$Total] $Label"; Clock=[Diagnostics.Stopwatch]::StartNew()}
    Write-Ui "$($script:Stage.Label) ..." 'amber'
}

function Complete-Stage([switch]$Failed) {
    if (-not $script:Stage) { return }
    $took = '{0:mm\:ss}' -f $script:Stage.Clock.Elapsed
    if ($Failed) { Write-Ui "[FAIL] $($script:Stage.Label) after $took" 'danger' }
    else { Write-Good "$($script:Stage.Label) ($took)" }
    $script:Stage = $null
}

# SteamCMD holds its piped output until it exits and reserves disk space up front, so neither shows how far
# along a download is. Show only that it is still running and for how long.
function Get-WaitStatus([timespan]$Elapsed) {
    return ('{0:0} min {1:00} s elapsed. SteamCMD reports no usable percentage until it finishes.' -f [Math]::Floor($Elapsed.TotalMinutes),$Elapsed.Seconds)
}

# Runs beside the download. Returns nothing when output is plain or redirected.
function Start-DownloadReport {
    if (Test-UiPlain) { return }
    $report = [powershell]::Create()
    [void]$report.AddScript({
        param($Ui,$Describe)
        $status = [scriptblock]::Create($Describe)
        $clock = [Diagnostics.Stopwatch]::StartNew()
        while ($true) {
            Start-Sleep -Seconds 3
            $Ui.WriteProgress(1,[Management.Automation.ProgressRecord]::new(1,'SteamCMD is working',(& $status $clock.Elapsed)))
        }
    }).AddArgument($Host.UI).AddArgument(${function:Get-WaitStatus}.ToString())
    [void]$report.BeginInvoke()
    return $report
}

function Stop-DownloadReport($Report) {
    if (-not $Report) { return }
    try {
        $Report.Stop()
        $record = [Management.Automation.ProgressRecord]::new(1,'SteamCMD is working','done')
        $record.RecordType = 'Completed'
        $Host.UI.WriteProgress(1,$record)
    } catch {} finally { $Report.Dispose() }
}
