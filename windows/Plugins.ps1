# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2023-2026 WildCat Studio
# Plugin list, enable and disable by moving a file aside, and carrying plugin files between Oxide and Carbon.
# Nothing here deletes a plugin, its settings or its data.

$DisabledPlugins = 'disabled-plugins'
# The same things under the two names each framework uses.
$PluginFolderNames = @(
    @{oxide='plugins'; carbon='plugins'}
    @{oxide=$DisabledPlugins; carbon=$DisabledPlugins}
    @{oxide='config'; carbon='configs'}
    @{oxide='data'; carbon='data'}
    @{oxide='lang'; carbon='lang'}
)

# The framework whose plugin folder is in use, or was last in use on a vanilla server.
function Get-PluginFramework([string]$Game) {
    $name = Get-InstalledFramework $Game
    if ($name -ne 'none') { return $name }
    $file = Join-Path $Game $FrameworkState
    if (-not (Test-Path -LiteralPath $file)) { return 'none' }
    $data = Get-Content -LiteralPath $file -Raw | ConvertFrom-Json
    if ($data.PSObject.Properties['Last'] -and $FrameworkSources.ContainsKey([string]$data.Last)) { return [string]$data.Last }
    return 'none'
}

# After a restore onto a vanilla server: records whose folder is current, taken from the backup. Without a
# record a restored plugin folder would look added by hand.
function Set-PreservedFramework([string]$Game,[string]$Made) {
    $present = @('oxide','carbon' | Where-Object { Test-Path -LiteralPath (Join-Path $Game $_) })
    if (-not $present.Count) { return }
    if (-not $FrameworkSources.ContainsKey($Made)) {
        if (Test-Path -LiteralPath (Join-Path $Game $FrameworkState)) { return }
        $Made = $present[0]
    }
    Write-JsonFile (Join-Path $Game $FrameworkState) ([ordered]@{Name='none'; Last=$Made})
}

function Get-Plugins([string]$Game) {
    $framework = Get-PluginFramework $Game
    if ($framework -eq 'none') { return }
    $base = Join-Path $Game $framework
    $settings = if ($framework -eq 'oxide') { 'config' } else { 'configs' }
    foreach ($entry in @(@('plugins',$true),@($DisabledPlugins,$false))) {
        $folder = Join-Path $base $entry[0]
        if (-not (Test-Path -LiteralPath $folder)) { continue }
        foreach ($file in Get-ChildItem -LiteralPath $folder -Filter '*.cs' -File -Force | Sort-Object Name) {
            $name = $file.BaseName
            [pscustomobject]@{
                Name=$name; Enabled=$entry[1]; Path=$file.FullName; Framework=$framework
                Settings=(Test-Path -LiteralPath (Join-Path $base "$settings/$name.json"))
                Data=((Test-Path -LiteralPath (Join-Path $base "data/$name.json")) -or (Test-Path -LiteralPath (Join-Path $base "data/$name")))
            }
        }
    }
}

function Show-Plugins([string]$Game) {
    $installed = Get-InstalledFramework $Game
    $framework = Get-PluginFramework $Game
    if ($framework -eq 'none') { Write-Host 'This is a vanilla server with no plugin folder. Use framework to install Oxide or Carbon.'; return }
    if ($installed -eq 'none') { Write-Caution "The server is vanilla now, so nothing is loaded. These $framework files are kept for a later framework." }
    else { Write-Host "Framework: $installed" }
    $plugins = @(Get-Plugins $Game)
    if (-not $plugins.Count) { Write-Host "No .cs plugins in $(Join-Path $Game "$framework/plugins")." }
    foreach ($plugin in $plugins) {
        Write-Host ('  {0,-9} {1} | settings {2} | data {3}' -f $(if ($plugin.Enabled) { 'enabled' } else { 'disabled' }),
            $plugin.Name,$(if ($plugin.Settings) { 'yes' } else { 'no' }),$(if ($plugin.Data) { 'yes' } else { 'no' }))
    }
    Write-Host 'Settings and data are matched by the plugin name; a plugin may use other names. Backups include all of them.'
}

# Moves one .cs file between the plugin folder and the folder beside it that the framework does not read.
function Set-Plugin([string]$Root,[string]$Name,[bool]$Enable) {
    Require ($null -eq (Get-ServerProcess)) 'Stop the server first.'
    $game = Join-Path $Root 'game'
    $found = @(Get-Plugins $game | Where-Object Name -EQ $Name)
    Require ($found.Count -gt 0) "No plugin named $Name. Run plugins to see the list."
    Require ($found.Count -eq 1) "$Name is in both the plugin folder and $DisabledPlugins. Keep one of the two files yourself."
    $plugin = $found[0]
    $word = if ($Enable) { 'ENABLE' } else { 'DISABLE' }
    if ($plugin.Enabled -eq $Enable) { Write-Host "$($plugin.Name) is already $($word.ToLowerInvariant())d."; return }
    $folder = Join-Path (Join-Path $game $plugin.Framework) $(if ($Enable) { 'plugins' } else { $DisabledPlugins })
    foreach ($path in @((Split-Path $folder),(Split-Path $plugin.Path),$plugin.Path,$folder)) {
        if (Test-Path -LiteralPath $path) {
            Require (-not ((Get-Item -LiteralPath $path -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) "A link was found at $path. Nothing was changed."
        }
    }
    Require ("$(Read-Host "Type $word $($plugin.Name)")" -ceq "$word $($plugin.Name)") 'Cancelled.'
    Require ($null -eq (Get-ServerProcess)) 'Stop the server first.'
    Disable-CrashWatch $Root
    $null = [IO.Directory]::CreateDirectory($folder)
    [IO.File]::Move($plugin.Path,(Join-Path $folder (Split-Path $plugin.Path -Leaf)))
    Write-Good "$($plugin.Name) $($word.ToLowerInvariant())d. Its settings and data were not touched."
}

function Invoke-PluginCommand([string]$Root,[string]$Enable,[string]$Disable) {
    Require (-not ($Enable -and $Disable)) 'Choose -Enable or -Disable, not both.'
    if (-not $Enable -and -not $Disable) {
        Show-Plugins (Join-Path $Root 'game')
        if (-not @(Get-Plugins (Join-Path $Root 'game')).Count) { return }
        $answer = "$(Read-Host 'Type disable NAME or enable NAME, or press Enter to leave')".Trim()
        if (-not $answer) { return }
        Require ($answer -match '\A(enable|disable)\s+(\S+)\z') 'Type disable or enable, a space and the plugin name.'
        if ($Matches[1] -eq 'enable') { $Enable = $Matches[2] } else { $Disable = $Matches[2] }
    }
    if ($Enable) { Set-Plugin $Root $Enable $true } else { Set-Plugin $Root $Disable $false }
}

# Moves a file that is about to be replaced into a dated folder, keeping its relative place.
function Move-Replaced([string]$Base,[string]$File,[string]$Aside) {
    $target = Join-Path $Aside $File.Substring($Base.Length+1)
    $null = [IO.Directory]::CreateDirectory((Split-Path $target))
    [IO.File]::Move($File,$target)
}

# Copies the framework in use into the other one's folders. The framework in use is the newer state, so
# its files win; whatever they replace is kept, and the originals stay where they were.
function Copy-PluginFiles([string]$Game,[string]$From,[string]$To) {
    $source = Join-Path $Game $From
    $base = Join-Path $Game $To
    if (-not (Test-Path -LiteralPath $source)) { return }
    Require (-not @(Get-ChildItem -LiteralPath $source -Recurse -Force -Attributes ReparsePoint).Count) "A link was found in $source. Nothing was changed."
    $aside = Join-Path $base ('replaced-' + (Get-Date -Format 'yyyyMMdd-HHmmss-fff'))
    $copied = 0
    $replaced = 0
    foreach ($names in $PluginFolderNames) {
        $folder = Join-Path $source $names[$From]
        if (-not (Test-Path -LiteralPath $folder)) { continue }
        $folder = (Get-Item -LiteralPath $folder -Force).FullName
        foreach ($file in @(Get-ChildItem -LiteralPath $folder -Recurse -File -Force)) {
            $target = Join-Path (Join-Path $base $names[$To]) $file.FullName.Substring($folder.Length+1)
            if (Test-Path -LiteralPath $target) {
                if ((Get-FileHash -LiteralPath $target).Hash -eq (Get-FileHash -LiteralPath $file.FullName).Hash) { continue }
                Move-Replaced (Get-Item -LiteralPath $base -Force).FullName (Get-Item -LiteralPath $target -Force).FullName $aside
                $replaced++
            }
            $null = [IO.Directory]::CreateDirectory((Split-Path $target))
            Copy-Verified $file.FullName $target
            $copied++
        }
    }
    # A plugin removed or disabled since the last move must not come back to life. A source with no plugin
    # at all says nothing about that, for example after a restore, so the target's plugins then stay.
    $active = Join-Path $base 'plugins'
    $known = @('plugins',$DisabledPlugins | ForEach-Object { Join-Path $source $_ } | Where-Object { Test-Path -LiteralPath $_ } |
        ForEach-Object { Get-ChildItem -LiteralPath $_ -Filter '*.cs' -File -Force }).Count
    if ($known -and (Test-Path -LiteralPath $active)) {
        foreach ($file in @(Get-ChildItem -LiteralPath $active -Filter '*.cs' -File -Force)) {
            if (Test-Path -LiteralPath (Join-Path $source "plugins/$($file.Name)")) { continue }
            Move-Replaced (Get-Item -LiteralPath $base -Force).FullName $file.FullName $aside
            $replaced++
        }
    }
    Write-Host "Copied $copied plugin, settings and data files from $From to $To. The $From originals are kept."
    if ($replaced) { Write-Warning "$replaced older $To files were moved aside into $aside" }
}

# Fills a new installation with the administrator's files before the framework is unpacked over it.
function Copy-ModFolders([string]$Live,[string]$Stage,[string]$Current,[string]$Framework) {
    foreach ($name in @('oxide','carbon','HarmonyMods','HarmonyConfig')) {
        $source = Join-Path $Live $name
        if (-not (Test-Path -LiteralPath $source)) { continue }
        Require (-not ((Get-Item -LiteralPath $source -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) -and
            -not @(Get-ChildItem -LiteralPath $source -Recurse -Force -Attributes ReparsePoint).Count) "A link was found in $source. Nothing was changed."
        $target = Join-Path $Stage $name
        # Program files of a framework that is not being reinstalled stay behind.
        if ($name -eq 'carbon' -and -not ($Current -eq 'carbon' -and $Framework -eq 'carbon')) {
            New-Item -ItemType Directory -Path $target | Out-Null
            foreach ($child in Get-ChildItem -LiteralPath $source -Force | Where-Object Name -NotIn $CarbonProgramFolders) {
                Copy-Verified $child.FullName (Join-Path $target $child.Name)
            }
        } else { Copy-Verified $source $target }
    }
}
