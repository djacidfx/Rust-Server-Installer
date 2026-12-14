# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2026 WildCat Studio
# Oxide/uMod and Carbon from their official GitHub releases, and custom map checks.
# The digest is the one GitHub records for the release asset. It detects a damaged or
# substituted download. It is not a publisher signature.
$FrameworkSources = @{
    oxide  = @{Repo='OxideMod/Oxide.Rust'; Query='releases/latest'; Asset='Oxide.Rust.zip'
                Data='oxide'; Marker='RustDedicated_Data/Managed/Oxide.Rust.dll'}
    carbon = @{Repo='CarbonCommunity/Carbon'; Query='releases/tags/production_build'; Asset='Carbon.Windows.Release.zip'
                Data='carbon'; Marker='carbon/managed/'}
}
$FrameworkState = 'installer-framework.json'

function Get-FrameworkRelease([string]$Name) {
    $source = $FrameworkSources[$Name]
    $release = Invoke-RestMethod -Uri "https://api.github.com/repos/$($source.Repo)/$($source.Query)" -UseBasicParsing -TimeoutSec 60 -Headers @{'User-Agent'='rust-server-installer'}
    $asset = @($release.assets | Where-Object { $_.name -ceq $source.Asset })
    Require ($asset.Count -eq 1) "The official release does not contain $($source.Asset)."
    Require ([string]$asset[0].digest -cmatch '\Asha256:[a-f0-9]{64}\z') 'The release has no SHA-256 digest. Nothing was installed.'
    Require (([string]$asset[0].browser_download_url).StartsWith("https://github.com/$($source.Repo)/releases/download/",[StringComparison]::Ordinal)) 'Unexpected download address.'
    return [pscustomobject]@{Name=$Name; Version=[string]$release.tag_name; Url=[string]$asset[0].browser_download_url
        Hash=([string]$asset[0].digest).Substring(7); Published=[string]$asset[0].updated_at}
}

function Save-Download([string]$Url,[string]$Path) {
    Invoke-WebRequest -Uri $Url -OutFile $Path -UseBasicParsing -TimeoutSec 600
}

function Expand-Framework([string]$Archive,[string]$Target,[string]$Marker) {
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $zip = [IO.Compression.ZipFile]::OpenRead($Archive)
    try {
        $total = 0L
        $found = $false
        $files = foreach ($entry in $zip.Entries) {
            $name = $entry.FullName.Replace('\','/')
            $parts = @($name.TrimEnd('/').Split('/'))
            Require (-not $name.StartsWith('/') -and $name -notmatch '[:*?"<>|\x00-\x1f]' -and
                @($parts | Where-Object { $_ -in @('','.','..') -or $_ -match '[. ]\z' }).Count -eq 0) "Unsafe path in the archive: $name"
            Require ($parts[0] -notin @('server','steamapps','RustDedicated.exe',$FrameworkState)) "The archive would replace protected data: $name"
            $total += $entry.Length
            if ($name.StartsWith($Marker,[StringComparison]::OrdinalIgnoreCase)) { $found = $true }
            if (-not $name.EndsWith('/')) { [pscustomobject]@{Entry=$entry; Path=$name} }
        }
        Require ($total -le 1GB) 'The archive is unexpectedly large.'
        Require $found 'The archive does not look like this framework.'
        foreach ($file in $files) {
            $path = Join-Path $Target $file.Path
            $null = [IO.Directory]::CreateDirectory((Split-Path $path))
            [IO.Compression.ZipFileExtensions]::ExtractToFile($file.Entry,$path,$true)
        }
    } finally { $zip.Dispose() }
}

# Carbon otherwise replaces its own program files at each start, from the internet and unverified.
function Disable-CarbonUpdates([string]$Game) {
    $folder = Join-Path $Game 'carbon'
    if (-not (Test-Path -LiteralPath (Join-Path $folder 'managed'))) { return }
    $file = Join-Path $folder 'config.json'
    foreach ($path in @($folder,$file)) {
        if (Test-Path -LiteralPath $path) {
            Require (-not ((Get-Item -LiteralPath $path -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) "Unexpected link at $path."
        }
    }
    $unreadable = "$file cannot be read, so Carbon's self-update cannot be switched off. Correct or move that file."
    $config = [pscustomobject]@{}
    if (Test-Path -LiteralPath $file) {
        $text = "$([IO.File]::ReadAllText($file))".Trim()
        if ($text) {
            Require ($text.StartsWith('{')) $unreadable
            try { $config = $text | ConvertFrom-Json } catch { throw $unreadable }
        }
    }
    if (-not $config.PSObject.Properties['SelfUpdating'] -or $null -eq $config.SelfUpdating) {
        $config | Add-Member NoteProperty SelfUpdating ([pscustomobject]@{}) -Force
    }
    $updates = $config.SelfUpdating
    Require ($updates -is [pscustomobject]) $unreadable
    $changed = $false
    foreach ($name in @('Enabled','HookUpdates')) {
        $property = $updates.PSObject.Properties[$name]
        if ($property -and $property.Value -is [bool] -and -not $property.Value) { continue }
        $updates | Add-Member NoteProperty $name $false -Force
        $changed = $true
    }
    if (-not $changed) { return }
    $temp = "$file.$([guid]::NewGuid())"
    [IO.File]::WriteAllText($temp,($config | ConvertTo-Json -Depth 100),[Text.UTF8Encoding]::new($false))
    if (Test-Path -LiteralPath $file) {
        [IO.File]::Replace($temp,$file,"$temp.old")
        Remove-Item -LiteralPath "$temp.old" -Force
    } else { [IO.File]::Move($temp,$file) }
}

function Install-Framework([string]$Stage,[string]$WorkFolder,$Release) {
    $archive = Join-Path $WorkFolder "$($Release.Name).zip"
    try {
        Save-Download $Release.Url $archive
        Require ((Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash -eq $Release.Hash) 'Framework download does not match its published digest.'
        Expand-Framework $archive $Stage $FrameworkSources[$Release.Name].Marker
        if ($Release.Name -eq 'carbon') { Disable-CarbonUpdates $Stage }
    } finally { if (Test-Path -LiteralPath $archive) { Remove-Item -LiteralPath $archive } }
    $Release | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $Stage $FrameworkState) -Encoding UTF8
}

function Get-InstalledFramework([string]$Game) {
    $file = Join-Path $Game $FrameworkState
    if (Test-Path -LiteralPath $file) {
        $name = [string](Get-Content -LiteralPath $file -Raw | ConvertFrom-Json).Name
        # A vanilla server that keeps plugin files records that too.
        Require ($name -ceq 'none' -or $FrameworkSources.ContainsKey($name)) 'Unknown framework record.'
        return $name
    }
    foreach ($mod in @('carbon','oxide')) {
        Require (-not (Test-Path -LiteralPath (Join-Path $Game $mod))) 'A framework was added by hand. Management cannot update it safely.'
    }
    return 'none'
}

function Assert-MapUrl([string]$Url) {
    Require ($Url.Length -le 500 -and $Url -cmatch '\Ahttps://[A-Za-z0-9.-]+(:[0-9]{2,5})?/[A-Za-z0-9._~%/-]*\.map(\?[A-Za-z0-9=&_.-]*)?\z') 'Use a direct https link to a .map file, without spaces or quotes.'
}

# Downloads once to prove the link serves a file. The game downloads it again itself.
function Get-MapDigest([string]$Url,[string]$WorkFolder) {
    Assert-MapUrl $Url
    $file = Join-Path $WorkFolder ([guid]::NewGuid().ToString() + '.map')
    try {
        Save-Download $Url $file
        $length = (Get-Item -LiteralPath $file).Length
        Require ($length -ge 1KB -and $length -le 1GB) 'The map file has an implausible size.'
        $stream = [IO.File]::OpenRead($file)
        try { $first = $stream.ReadByte() } finally { $stream.Dispose() }
        Require ($first -ne 60) 'The link returned a web page instead of a map. Use a direct download link.'
        return (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash.ToLowerInvariant()
    } finally { if (Test-Path -LiteralPath $file) { Remove-Item -LiteralPath $file } }
}
