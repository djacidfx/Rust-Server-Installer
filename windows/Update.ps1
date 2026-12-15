# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2026 WildCat Studio
. "$PSScriptRoot/Theme.ps1"
function Invoke-Steam([string]$Program,[string[]]$Arguments,[string]$Log) {
    # The waiting indicator is optional; a console that cannot run it must not stop the download.
    $report = $null
    try { $report = Start-DownloadReport } catch { Write-Host 'Downloading without a waiting indicator.' }
    try {
        & $Program @Arguments | Out-File -LiteralPath $Log
        return $LASTEXITCODE
    } finally { Stop-DownloadReport $report }
}

function Install-Game([string]$InstallRoot,[string]$gameDir,$Config) {
    $steamDir = Join-Path $InstallRoot 'steamcmd'
    $steamExe = Join-Path $steamDir 'steamcmd.exe'
    $gameExe = Join-Path $gameDir 'RustDedicated.exe'
    Assert-Private $steamDir
    Assert-Private $steamExe
    $steamArgs = @('+force_install_dir', $gameDir, '+login','anonymous','+app_update','258550')
    if ($Config.Branch -eq 'staging') { $steamArgs += @('-beta','staging') }
    $steamArgs += @('validate','+quit')
    Write-Host 'Installing Rust Dedicated Server; this can take considerable time.'
    Show-Quip -Download
    $installLog = Join-Path $InstallRoot 'install.log'
    $code = Use-SteamLock $steamDir {
        Push-Location -LiteralPath $steamDir
        try {
            $result = Invoke-Steam $steamExe $steamArgs $installLog
            # A new SteamCMD can report 7 on its first run even after installing. Check the files once more.
            if ($result -eq 7) {
                Write-Host 'SteamCMD asked to be run again. Checking the download once more.'
                $result = Invoke-Steam $steamExe $steamArgs $installLog
            }
            $result
        } finally { Pop-Location }
    }
    Require ($code -eq 0) "SteamCMD failed with exit code $code"
    Require (Test-Path -LiteralPath $gameExe) 'RustDedicated.exe missing after SteamCMD completed.'
    Require (Select-String -LiteralPath $installLog -Quiet -Pattern "Success! App '258550' (fully installed|already up to date)") 'Check install.log for Steam errors.'
    Assert-Private $gameExe
    $file = [IO.File]::OpenRead($gameExe)
    try {
        Require ($file.ReadByte() -eq 77 -and $file.ReadByte() -eq 90) 'Invalid Windows executable header.'
    } finally { $file.Dispose() }
    Require (-not (Test-Path -LiteralPath (Join-Path $gameDir 'server'))) 'Unexpected existing data.'
}

function Assert-UpdateSpace([string]$Root) {
    $free = [IO.DriveInfo]::new([IO.Path]::GetPathRoot($Root)).AvailableFreeSpace
    Require ($free -ge 20GB) "Free at least 20 GiB before updating ($([Math]::Floor($free/1GB)) GiB free). The cleanup action deletes old version copies."
}

# Folders that wipes, restores and stopped updates leave behind. Only a folder with a known layout is listed.
function Get-LeftoverCopies([string]$Root) {
    foreach ($place in @($Root,(Join-Path $Root 'backups'))) {
        foreach ($folder in Get-ChildItem -LiteralPath $place -Directory -Force -ErrorAction SilentlyContinue |
            Where-Object Name -CMatch '\A[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}\z') {
            $holds = @('candidate','previous','staged' | Where-Object { Test-Path -LiteralPath (Join-Path $folder.FullName $_) })
            if (-not $holds.Count) { continue }
            $kind = if ('candidate' -in $holds) { 'unfinished update' } elseif ($place -ne $Root) { 'files from before a restore' } else { 'world from before a wipe' }
            [pscustomobject]@{FullName=$folder.FullName; Kind=$kind}
        }
    }
}

# Deletes only set-aside and left-over copies. Live saves, backups and the rollback copy stay.
function Remove-OldVersionCopies([string]$Root,[string]$Identity) {
    Require ($null -eq (Get-ServerProcess)) 'Stop the server first.'
    Require ($null -eq (Get-WipeRecord $Root)) 'A wipe was interrupted. Run wipe to put the world back first. Nothing was deleted.'
    Require (-not (Test-Path -LiteralPath (Join-Path $Root 'restore-pending.json'))) 'A restore did not finish. Run status and finish it first. Nothing was deleted.'
    $versions = @(Get-OldVersionCopies $Root | ForEach-Object { [pscustomobject]@{FullName=$_.FullName; Kind=''} })
    $copies = @($versions) + @(Get-LeftoverCopies $Root)
    if (-not $copies.Count) { Write-Host 'No old copies to delete.'; return }
    # Without previous, one of these may be the only way back.
    Require (-not $versions.Count -or (Test-Path -LiteralPath (Join-Path $Root 'previous'))) 'The rollback copy named previous is missing. Nothing was deleted.'
    foreach ($copy in $copies) {
        Assert-Private $copy.FullName
        # A link inside a copy could lead the deletion elsewhere.
        $links = @(Get-ChildItem -LiteralPath $copy.FullName -Recurse -Force -Attributes ReparsePoint)
        Require (-not $links.Count) "A link was found in $($copy.FullName). Nothing was deleted."
        $size = [long]0
        foreach ($file in Get-ChildItem -LiteralPath $copy.FullName -Recurse -Force -File) { $size += $file.Length }
        $mods = @('oxide','carbon' | Where-Object { Test-Path -LiteralPath (Join-Path $copy.FullName "game/$_") })
        $note = if ($copy.Kind) { "  $($copy.Kind)" } else { '' }
        if ($mods.Count) { $note += "  holds $($mods -join ' and ') plugin data" }
        if (Test-Path -LiteralPath (Join-Path $copy.FullName 'previous-mods')) { $note += '  holds replaced plugin files' }
        Write-Host ('{0,6:0.0} GiB  {1}{2}' -f ($size/1GB),$copy.FullName,$note)
    }
    Write-Danger 'These older copies of the game or world, with their saves, plugins, plugin data and added files, are removed for good.'
    Write-Danger 'previous (rollback) and backups stay. Backups made by older manager versions hold no plugins.'
    Require ((Read-Host "Type DELETE COPIES $Identity") -ceq "DELETE COPIES $Identity") 'Cancelled.'
    foreach ($copy in $copies) { Remove-Item -LiteralPath $copy.FullName -Recurse -Force }
    Write-Good "Deleted $($copies.Count) old copies."
}

# A stopped update or rollback leaves only copies, so they are removed at once. cleanup lists any that stay.
function Remove-UnusedWork([string]$Work) {
    try {
        if (@(Get-ChildItem -LiteralPath $Work -Recurse -Force -Attributes ReparsePoint).Count) { return }
        Remove-Item -LiteralPath $Work -Recurse -Force
    } catch { Write-Warning "The unfinished copy is still in $Work. See cleanup." }
}

# The installation from before the last switch goes back by renaming folders, so it needs no free space.
# Whatever is installed or half installed now is kept as an old version copy.
function Restore-PreviousGame([string]$Root) {
    $previous = Join-Path $Root 'previous'
    $old = Join-Path $previous 'game'
    $manifest = Join-Path $previous 'manifest.json'
    foreach ($path in @($previous,$old,$manifest)) { Assert-Private $path }
    Require (Test-ManifestMatch (Get-Content -Raw -LiteralPath $manifest).Trim() (Get-SnapshotManifest $old)) "$old does not match its record, so nothing was moved. Keep the folder and get help."
    $game = Join-Path $Root 'game'
    foreach ($current in @($game,(Join-Path $previous 'candidate'))) {
        if (-not (Test-Path -LiteralPath $current)) { continue }
        $copy = Join-Path $Root ('retained-' + [guid]::NewGuid().ToString())
        $null = New-Item -ItemType Directory -Path $copy
        [IO.Directory]::Move($current,(Join-Path $copy 'game'))
    }
    [IO.Directory]::Move($old,$game)
    Remove-Item -LiteralPath $manifest -Force
    if (-not @(Get-ChildItem -LiteralPath $previous -Force).Count) { Remove-Item -LiteralPath $previous -Force }
}

# The guided recovery for an interrupted switch.
function Repair-Switch([string]$Root,[string]$Identity) {
    Require (Test-SwitchInterrupted $Root) 'No interrupted update or rollback to recover.'
    Write-Host 'An update or rollback was interrupted. The installation from before it, with its saves,'
    Write-Host "can go back to $(Join-Path $Root 'game'). It is checked first, which takes a minute or two."
    Require ("$(Read-Host "Type RECOVER $Identity")" -ceq "RECOVER $Identity") 'Cancelled.'
    Restore-PreviousGame $Root
    Write-Good 'Recovered. Rollback is available again after the next update. Start the server and check the world.'
}

function Switch-Game([string]$Root,$Config,[ValidateSet('UPDATE','ROLLBACK')][string]$Mode,[string]$Framework,[switch]$Approved) {
    Require ($null -eq (Get-ServerProcess)) 'Stop the server first.'
    Assert-CleanStop $Root
    $live = Join-Path $Root 'game'
    $previous = Join-Path $Root 'previous'
    $identity = $Config.Identity
    $data = Join-Path $live 'server'
    $target = Join-Path $data $identity
    Assert-Private $target
    Require (@(Get-ChildItem -Force -LiteralPath $data).Count -eq 1) 'Only one managed identity is supported.'
    if ($Mode -eq 'UPDATE') { Assert-UpdateSpace $Root }
    $release = $null
    $current = 'none'
    if ($Mode -eq 'UPDATE') {
        $current = Get-InstalledFramework $live
        if (-not $Framework) { $Framework = $current }
        $source = Get-PluginFramework $live
        Require ($Framework -cin @('none','oxide','carbon')) 'Choose none, oxide or carbon.'
        if ($Framework -ne 'none') {
            Require ($Config.Branch -eq 'stable') 'Frameworks are supported on the stable build only.'
            $release = Get-FrameworkRelease $Framework
            Write-Host "$Framework $($release.Version) from $($release.Url)"
            Write-Host "SHA-256 $($release.Hash)"
            Write-Warning 'Plugins run with full access to your Windows account files. Install only plugins you trust. Compatibility with the newest game build is not guaranteed.'
        }
    }
    if ($Mode -eq 'ROLLBACK') {
        $prior = Join-Path $previous 'game'
        Assert-Private $previous
        Assert-Private $prior
        $expected = (Get-Content -Raw -LiteralPath (Join-Path $previous 'manifest.json')).Trim()
        Require (Test-ManifestMatch $expected (Get-SnapshotManifest $prior)) 'Damaged previous installation.'
    }
    Write-Host "$Mode replaces the entire $live directory. Rollback also returns saves to their earlier state."
    if ($Mode -eq 'UPDATE' -and ($source -ne 'none' -or $Framework -ne 'none')) {
        Write-Host 'Plugin files, their settings and data are carried into the new installation.'
        if ($Framework -eq 'none') { Write-Host 'A vanilla server does not load them; they stay for a later framework.' }
        elseif ($source -ne 'none' -and $source -ne $Framework) {
            Write-Host "They are also copied into the $Framework folders. Not every plugin works on both frameworks; check each one."
            if ($source -eq 'oxide') { Write-Host 'Oxide extensions are set aside in kept-extensions until Oxide returns.' }
        }
    }
    # Approved is used only by automatic updates, which were approved when they were turned on.
    Require ($Approved -or (Read-Host "Type $Mode $identity") -ceq "$Mode $identity") 'Cancelled.'
    $folder = Join-Path $Root 'backups'
    if (-not (Test-Path -LiteralPath $folder)) { New-Item -ItemType Directory -Path $folder | Out-Null }
    Assert-Private $folder
    $backup = Join-Path $folder (Get-Date -Format 'yyyyMMdd-HHmmss-fff')
    Save-Snapshot $target $backup $Root
    Write-Host "Verified safety snapshot $backup"
    $before = Get-SnapshotManifest $live | ConvertTo-Json -Depth 100 -Compress
    $work = Join-Path $Root ([guid]::NewGuid().ToString())
    $stage = Join-Path $work 'candidate'
    New-Item -ItemType Directory -Path $work | Out-Null
    $switching = $false
    try {
        if ($Mode -eq 'ROLLBACK') {
            Copy-Item -LiteralPath $prior -Destination $stage -Force -Recurse
            Require (Test-ManifestMatch $expected (Get-SnapshotManifest $stage)) 'Rollback staging failed.'
        } else {
            New-Item -ItemType Directory -Path $stage | Out-Null
            Install-Game $Root $stage $Config
            Write-Host 'Download finished. Copying saves and checking the old installation; this takes a minute or two.'
            $copy = Join-Path $stage 'server'
            Copy-Item -LiteralPath $data -Destination $copy -Force -Recurse
            Require ((Get-SnapshotManifest $copy | ConvertTo-Json -Depth 100 -Compress) -ceq
                (Get-SnapshotManifest $data | ConvertTo-Json -Depth 100 -Compress)) 'Save verification failed.'
            Copy-ModFolders $live $stage $current $Framework
            if ($release -and $source -ne 'none' -and $source -ne $Framework) { Copy-PluginFiles $stage $source $Framework }
            if ($release) { Install-Framework $stage $work $release }
            elseif ($source -ne 'none') { Write-JsonFile (Join-Path $stage $FrameworkState) ([ordered]@{Name='none'; Last=$source}) }
            # Extensions the administrator added sit beside the framework's own files.
            $managed = 'RustDedicated_Data/Managed'
            $kept = Join-Path $Root 'kept-extensions'
            $extensions = @(if ($current -eq 'oxide') { Get-AddedExtensions $Root }
                elseif (Test-Path -LiteralPath $kept) { Get-ChildItem -LiteralPath $kept -Filter 'Oxide.Ext.*.dll' -File })
            foreach ($extension in $extensions) {
                if ($Framework -eq 'oxide') {
                    $target_file = Join-Path (Join-Path $stage $managed) $extension.Name
                    if (Test-Path -LiteralPath $target_file) { continue }
                    Copy-Verified $extension.FullName $target_file
                    Write-Warning "Carried your extension $($extension.Name). Check that it supports the new build."
                } elseif ($current -eq 'oxide') {
                    $null = [IO.Directory]::CreateDirectory($kept)
                    Copy-Verified $extension.FullName (Join-Path $kept $extension.Name)
                    Write-Host "Kept your extension $($extension.Name) in $kept"
                }
            }
        }
        Require ((Get-SnapshotManifest $live | ConvertTo-Json -Depth 100 -Compress) -ceq $before) 'Installation changed.'
        Set-Content -LiteralPath (Join-Path $work 'manifest.json') -Value $before -Encoding UTF8
        Require ($null -eq (Get-ServerProcess)) 'Server running.'
        if (Test-Path -LiteralPath $previous) {
            Assert-Private $previous
            [IO.Directory]::Move($previous,(Join-Path $Root ('retained-' + [guid]::NewGuid().ToString())))
        }
        $switching = $true
    } finally {
        # Runs on errors and on Ctrl+C alike.
        if (-not $switching) { Remove-UnusedWork $work }
    }
    [IO.Directory]::Move($work,$previous)
    $old = Join-Path $previous 'game'
    [IO.Directory]::Move($live,$old)
    try {
        [IO.Directory]::Move((Join-Path $previous 'candidate'),$live)
    } catch {
        [IO.Directory]::Move($old,$live)
        throw
    }
    Write-Host 'Version switched. Run start and verify the world before inviting players.'
}
