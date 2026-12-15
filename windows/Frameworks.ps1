# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2023-2026 WildCat Studio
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
# A copy of each checked map is kept, so that it can be uploaded again if its link stops working.
# Keeping it is a convenience: a failure never fails the check.
function Save-MapCopy([string]$Root,[string]$File,[string]$Digest) {
    try {
        if ((Get-PSDrive -Name ([IO.Path]::GetPathRoot($Root).Substring(0,1))).Free -lt 5GB) { return }
        $place = Join-Path $Root 'map-cache'
        $null = [IO.Directory]::CreateDirectory($place)
        Assert-Private $place
        Move-Item -LiteralPath $File -Destination (Join-Path $place "$Digest.map") -Force
        (Get-Item -LiteralPath (Join-Path $place "$Digest.map")).LastWriteTimeUtc = [datetime]::UtcNow
        Get-ChildItem -LiteralPath $place -Filter '*.map' -File | Sort-Object LastWriteTimeUtc -Descending |
            Select-Object -Skip 3 | ForEach-Object { Remove-Item -LiteralPath $_.FullName }
    } catch { Write-Warning "A copy of the map was not kept: $($_.Exception.Message)" }
}

# Link to SHA-256, as last accepted on this server.
function Get-MapFingerprint([string]$Root,[string]$Url) {
    $file = Join-Path $Root 'map-fingerprints.json'
    if (-not (Test-Path -LiteralPath $file)) { return '' }
    try {
        foreach ($entry in @((Read-StoreFile $file).maps)) {
            if ([string]$entry.url -ceq $Url -and [string]$entry.sha256 -cmatch '\A[a-f0-9]{64}\z') { return [string]$entry.sha256 }
        }
    } catch { Write-Warning 'The record of checked maps cannot be read.' }
    return ''
}

function Set-MapFingerprint([string]$Root,[string]$Url,[string]$Digest) {
    $file = Join-Path $Root 'map-fingerprints.json'
    $kept = @()
    try { if (Test-Path -LiteralPath $file) { $kept = @((Read-StoreFile $file).maps | Where-Object { $_ -and [string]$_.url -cne $Url }) } } catch {}
    Write-StoreFile $file ([ordered]@{format=1; maps=@($kept) + [ordered]@{url=$Url; sha256=$Digest}})
}

# Before settings move to another custom map: refuse a file that changed since it was last accepted.
function Assert-MapUnchanged([string]$Root,$Current,$New,[string]$Expected) {
    $url = Get-MapUrl $New
    if (-not $url -or $url -ceq (Get-MapUrl $Current)) { return }
    # The last accepted file counts, which may be newer than the one noted when the map was saved.
    $known = Get-MapFingerprint $Root $url
    if ($known) { $Expected = $known }
    Write-Host 'Checking the map file.'
    try { $digest = Get-MapDigest $url $Root }
    catch [Net.WebException] {
        # The game may still hold the file, so an unreachable link is reported and the choice stays yours.
        Write-Warning 'The map link could not be checked. If it no longer works, the server may not start.'
        return
    }
    Require (-not $Expected -or $Expected -ceq $digest) 'The map at this link changed since it was last checked. Nothing was changed. To accept the new file, set the link again with map LINK.'
    if (-not $Expected) { Set-MapFingerprint $Root $url $digest }
}

function Show-MapCache([string]$Root,[string]$Choice) {
    $place = Join-Path $Root 'map-cache'
    $copies = @(Get-ChildItem -LiteralPath $place -Filter '*.map' -File -ErrorAction SilentlyContinue)
    if ($Choice) {
        Require ($Choice -ceq 'clear') 'Use map cache, or map cache clear.'
        Require ("$(Read-Host 'Type CLEAR MAPS')" -ceq 'CLEAR MAPS') 'Cancelled.'
        foreach ($copy in $copies) { Remove-Item -LiteralPath $copy.FullName }
        Write-Host 'Deleted the kept map copies.'
        return
    }
    if (-not $copies.Count) { Write-Host 'No kept map copies.'; return }
    foreach ($copy in $copies) { Write-Host ('{0:0.0} MiB  {1}' -f ($copy.Length/1MB),$copy.FullName) }
}

function Get-MapDigest([string]$Url,[string]$WorkFolder) {
    Assert-MapUrl $Url
    $file = Join-Path $WorkFolder ([guid]::NewGuid().ToString() + '.map')
    try {
        # An unreadable address is told apart from one that serves something else than a map.
        try { Save-Download $Url $file } catch { throw [Net.WebException]::new($_.Exception.Message) }
        $length = (Get-Item -LiteralPath $file).Length
        Require ($length -ge 1KB -and $length -le 1GB) 'The map file has an implausible size.'
        $stream = [IO.File]::OpenRead($file)
        try { $first = $stream.ReadByte() } finally { $stream.Dispose() }
        Require ($first -ne 60) 'The link returned a web page instead of a map. Use a direct download link.'
        $digest = (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash.ToLowerInvariant()
        Save-MapCopy $WorkFolder $file $digest
        return $digest
    } finally { if (Test-Path -LiteralPath $file) { Remove-Item -LiteralPath $file } }
}
