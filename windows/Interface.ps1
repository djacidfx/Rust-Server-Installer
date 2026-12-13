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

function Show-Management([string]$Root,[string]$Manager) {
    $options = @('start','stop','restart','status','logs','backup','snapshots','verify','restore',
                 'update','rollback','admins','admin','remove','wipe','check','Support WildCat Studio','Help','schedule','startup','edit','launchers','Open Administrator Handbook','wipes','confirm','list','export','import','framework','map','diagnose','upgrade')
    while ($true) {
        Write-Host "$Product | $Root"
        for ($i=0; $i -lt $options.Count; $i++) {
            Write-Host "[$($i+1)] $($options[$i])"
        }
        $pick = Read-Host 'Number or Enter to exit'
        if ([string]::IsNullOrWhiteSpace($pick)) { return }
        if ($pick -notmatch '^[1-9][0-9]?$' -or [int]$pick -gt $options.Count) { continue }
        $op = $options[[int]$pick-1]
        $params = @{InstallRoot=$Root; Action=$op}
        try {
            if ($op -eq 'Support WildCat Studio') { Open-StudioPage; continue }
            if ($op -eq 'Open Administrator Handbook') { Open-Handbook; continue }
            if ($op -eq 'Help') {
                Write-Host 'Stop before maintenance. See windows/README.md. Check your backups regularly.'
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
        'windows/ConsoleCommand.ps1','windows/ServerLaunch.ps1','windows/Frameworks.ps1','windows/Diagnostics.ps1')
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
