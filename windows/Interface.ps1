. "$PSScriptRoot/Theme.ps1"
$StudioSite = 'https://wildcatstudio.us/'
$SupportSite = $StudioSite + 'support/'
$Product = 'WildCat Studio | Rust Server Installer | Development preview 1'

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

# Group, action and one-line help. The menu numbers follow this order.
function Get-MenuItems {
    foreach ($row in @(
        'SERVER|start|Start the server in its own window',
        'SERVER|stop|Stop it and confirm a new world save on disk',
        'SERVER|restart|Stop with a confirmed save, then start again',
        'SERVER|status|Running state, ports, disk space and scheduled tasks',
        'SERVER|logs|Follow the server log. Ctrl+C returns',
        'SERVER|confirm|Record that you checked the world after a run that ended badly',
        'BACKUPS|backup|Make a verified copy of this server''s saves and settings',
        'BACKUPS|snapshots|List backups by date and time',
        'BACKUPS|verify|Check that a backup is complete and undamaged',
        'BACKUPS|restore|Replace the current world with a backup. Destructive',
        'BACKUPS|export|Copy a backup to another folder or drive',
        'BACKUPS|import|Bring an exported backup back into this server',
        'UPDATES|check|Compare the installed build with Steam',
        'UPDATES|update|Download and switch to the current build. Saves are backed up first',
        'UPDATES|rollback|Return to the previous installation and its older saves. Destructive',
        'UPDATES|wipe|Reset the world, learned blueprints or both. Destructive',
        'UPDATES|wipes|Plan automatic wipes',
        'UPDATES|framework|Switch between vanilla, Oxide/uMod and Carbon',
        'UPDATES|map|Use a custom map link or return to a procedural map',
        'PLAYERS|admins|List owners and moderators',
        'PLAYERS|admin|Add an owner (full control) or moderator',
        'PLAYERS|remove|Remove an owner or moderator',
        'PLAYERS|edit|Change name, description, players, address and backups kept',
        'PLAYERS|startup|Start the server when you sign in',
        'PLAYERS|schedule|Back up daily while the server is stopped',
        'TOOLS|list|Show every server installed for this account',
        'TOOLS|diagnose|Read-only report of ports, addresses and firewall rules',
        'TOOLS|launchers|Create the double-click launchers again',
        'TOOLS|upgrade|Install newer management scripts from a newer package',
        'HELP|Help|What to do first, and where to read more',
        'HELP|Open Administrator Handbook|Open the offline handbook',
        'HELP|Support WildCat Studio|Optional donation. Every feature stays free'
    )) {
        $part = $row -split '\|'
        [pscustomobject]@{Group=$part[0]; Name=$part[1]; Help=$part[2]}
    }
}

# A compact grid keeps the status summary on screen. ?number shows what an item does.
function Show-Menu($Items,[int]$Width) {
    $short = @{'Help'='help'; 'Open Administrator Handbook'='handbook'; 'Support WildCat Studio'='support'}
    $columns = [Math]::Max(1,[int][Math]::Floor(($Width - 10) / 18))
    foreach ($group in @($Items | ForEach-Object Group | Select-Object -Unique)) {
        $cells = @()
        for ($i=0; $i -lt $Items.Count; $i++) {
            if ($Items[$i].Group -ne $group) { continue }
            $name = if ($short.ContainsKey($Items[$i].Name)) { $short[$Items[$i].Name] } else { $Items[$i].Name }
            $cells += ('[{0,2}] {1,-13}' -f ($i+1),$name)
        }
        for ($start=0; $start -lt $cells.Count; $start += $columns) {
            $title = if ($start -eq 0) { $group } else { '' }
            $row = $cells[$start..([Math]::Min($start + $columns,$cells.Count) - 1)] -join ''
            Write-Host ('{0,-10}{1}' -f $title,$row.TrimEnd())
        }
    }
}

function Show-Management([string]$Root,[string]$Manager) {
    $items = @(Get-MenuItems)
    Show-Banner
    while ($true) {
        Write-Host "$Product | $Root"
        if (Test-Path -LiteralPath $Manager) {
            try { & $Manager dashboard -InstallRoot $Root } catch { Write-Warning 'The status summary could not be read.' }
        }
        Show-Menu $items (Get-UiWidth)
        $pick = Read-Host 'Number, ?number for help, or Enter to exit'
        if ([string]::IsNullOrWhiteSpace($pick)) { return }
        if ($pick -notmatch '^\??[1-9][0-9]?$' -or [int]$pick.TrimStart('?') -gt $items.Count) { continue }
        $item = $items[[int]$pick.TrimStart('?')-1]
        $op = $item.Name
        if ($pick.StartsWith('?')) { Write-Info "${op}: $($item.Help)."; continue }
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
            if ($op -eq 'wipe') { $params.Scope = Read-Host 'Reset map, blueprints or both' }
            & $Manager @params
        } catch { Write-Warning $_.Exception.Message }
    }
}

# Every value is read from this installation when shown. Anything unreadable says unknown.
function Get-DashboardValue([scriptblock]$Read) {
    try { $value = & $Read } catch { $value = $null }
    if ([string]::IsNullOrWhiteSpace([string]$value)) { return 'unknown' }
    return [string]$value
}

function Show-Dashboard($Config,[string]$Root) {
    $game = Join-Path $Root 'game'
    $rows = [ordered]@{
        Server = "$($Config.Hostname) ($($Config.Identity))"
        State = Get-DashboardValue {
            $p = Get-ServerProcess
            if ($p) { "running, PID $($p.Id), started $($p.StartTime.ToString('yyyy-MM-dd HH:mm'))" }
            elseif (Test-Path -LiteralPath (Get-SessionMarker $Root)) { 'stopped, last save not confirmed' }
            else { 'stopped' }
        }
        World = Get-DashboardValue { if (Get-MapUrl $Config) { 'custom map link' } else { "procedural, seed $($Config.Seed), size $($Config.WorldSize)" } }
        Build = Get-DashboardValue {
            $manifest = Get-Content -Raw -LiteralPath (Join-Path $game 'steamapps/appmanifest_258550.acf')
            if ($manifest -match '"buildid"\s+"([0-9]+)"') { "$($Matches[1]) ($($Config.Branch))" }
        }
        Mods = Get-DashboardValue { Get-InstalledFramework $game }
        Ports = "game $($Config.GamePort)/UDP, query $($Config.QueryPort)/UDP, address $($Config.Bind)"
        'Last backup' = Get-DashboardValue {
            $folder = Join-Path $Root 'backups'
            if (-not (Test-Path -LiteralPath $folder)) { return 'none' }
            $newest = Get-ChildItem -Directory -LiteralPath $folder | Where-Object Name -Match '^[0-9]{8}-[0-9]{6}-[0-9]{3}$' |
                Sort-Object Name -Descending | Select-Object -First 1
            if (-not $newest) { 'none' } else { [datetime]::ParseExact($newest.Name.Substring(0,15),'yyyyMMdd-HHmmss',[cultureinfo]::InvariantCulture).ToString('yyyy-MM-dd HH:mm') }
        }
        'Free disk' = Get-DashboardValue { "$([math]::Floor([IO.DriveInfo]::new([IO.Path]::GetPathRoot($Root)).AvailableFreeSpace/1GB)) GiB" }
        'Auto wipe' = Get-DashboardValue {
            $path = Join-Path $Root 'wipe.json'
            if (-not (Test-Path -LiteralPath $path)) { return 'off' }
            $plan = Get-Content -Raw -LiteralPath $path | ConvertFrom-Json
            if ($plan.Enabled) { "$($plan.Scope) at $($plan.Time), every $(if ($plan.Days -eq 0) { 'month' } else { "$($plan.Days) days" })" } else { 'paused' }
        }
    }
    foreach ($entry in $rows.GetEnumerator()) { Write-Host ('  {0,-12}{1}' -f $entry.Key,$entry.Value) }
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
        'windows/ConsoleCommand.ps1','windows/ServerLaunch.ps1','windows/Theme.ps1','windows/Frameworks.ps1','windows/Diagnostics.ps1')
    $book = 'Rust_Server_Administrator_Handbook.html'
    if (Test-Path -LiteralPath (Join-Path $Source $book)) { $files += $book }
    return $files
}

# False when this package is newer or different from the copy the launchers and tasks run.
function Test-ManagementCurrent([string]$Root,[string]$Manager) {
    $source = Split-Path $Manager
    $tools = Join-Path $Root 'management'
    if (-not (Test-Path -LiteralPath $tools) -or
        [IO.Path]::GetFullPath($source) -eq [IO.Path]::GetFullPath($tools)) { return $true }
    foreach ($file in Get-ManagementFiles $source) {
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

function Install-Launchers([string]$Root,[string]$Manager) {
    $source = Split-Path $Manager
    $tools = Join-Path $Root 'management'
    foreach ($dir in @($tools,(Join-Path $tools 'windows'))) {
        if (-not (Test-Path -LiteralPath $dir)) { [IO.Directory]::CreateDirectory($dir) | Out-Null }
        Assert-Private $dir
    }
    foreach ($file in Get-ManagementFiles $source) {
        $src = Join-Path $source $file
        $dest = Join-Path $tools $file
        if (-not (Test-Path -LiteralPath $dest)) { [IO.File]::Copy($src,$dest,$false) }
        Assert-Private $dest
        Require ((Get-FileHash -LiteralPath $src).Hash -eq (Get-FileHash -LiteralPath $dest).Hash) "Preserving different file $dest"
    }
    $actions = Get-LauncherActions
    foreach ($entry in $actions.GetEnumerator()) {
        $path = Join-Path $Root ($entry.Key + '.bat')
        $lines = @('@echo off','setlocal DisableDelayedExpansion','set "PSModulePath="',
            'set "ps=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"',
            'if exist "%ProgramFiles%\PowerShell\7\pwsh.exe" set "ps=%ProgramFiles%\PowerShell\7\pwsh.exe"',
            'set "policy="',
            ('"%ps%" -NoProfile -NonInteractive -Command "' + (Get-PolicyProbe) + '" >nul 2>nul'),
            'set "check=%errorlevel%"',
            'if "%check%"=="0" set "policy=-ExecutionPolicy RemoteSigned"',
            'if "%check%"=="0" echo Windows has no script setting yet. These installer scripts are allowed for this window only. Nothing on your PC is changed.',
            'if "%check%"=="3" echo A script setting on this PC blocks these scripts, and it is left in charge. See Scripts are blocked in windows\README.md of the installer folder, or ask your administrator.',
            ('"%ps%" -NoProfile %policy% -File "%~dp0management\Manage-RustServer.ps1" ' + $entry.Value + ' -InstallRoot "%~dp0."'),
            'set "result=%errorlevel%"','pause','exit /b %result%')
        $content = ($lines -join "`r`n") + "`r`n"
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
    Write-Host "Management launchers ready in $Root"
}
