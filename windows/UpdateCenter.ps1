# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2026 WildCat Studio
# The Update Center: signed updates of this installer's own management scripts. See docs/UPDATER.md.
# It never touches the game, worlds, settings, plugins or backups, and never stops a server unless a
# release says it needs that and the administrator agrees.
. "$PSScriptRoot/UpdateRecover.ps1"

$UpdateChannels = @('stable','recommended','beta','alpha')
$UpdateVersionPattern = '\A(0|[1-9][0-9]{0,5})\.(0|[1-9][0-9]{0,5})\.(0|[1-9][0-9]{0,5})(-[0-9A-Za-z]+([.-][0-9A-Za-z]+)*)?\z'

# Where things live. Only tests replace these.
function Get-UpdateStateRoot { return Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'WildCat Studio\RustServerUpdates' }
function Get-UpdateServerBase { return [Environment]::GetFolderPath('LocalApplicationData') }
function Get-UpdateTrustFile { return Join-Path $PSScriptRoot 'update-trust.json' }
function Get-UpdateNow { return [datetime]::UtcNow }
function Get-UpdateFreeBytes([string]$Path) { return [IO.DriveInfo]::new([IO.Path]::GetPathRoot($Path)).AvailableFreeSpace }
function Get-UpdateAccountName { return [Security.Principal.WindowsIdentity]::GetCurrent().Name }

# 1, 0 or -1, with prereleases before their release, as in Semantic Versioning.
function Compare-UpdateVersion([string]$Left,[string]$Right) {
    Require ($Left -cmatch $UpdateVersionPattern) "Not a version: $Left"
    Require ($Right -cmatch $UpdateVersionPattern) "Not a version: $Right"
    $a = $Left -split '-',2
    $b = $Right -split '-',2
    $x = $a[0] -split '\.'
    $y = $b[0] -split '\.'
    for ($i = 0; $i -lt 3; $i++) {
        if ([int]$x[$i] -ne [int]$y[$i]) { return [Math]::Sign([int]$x[$i] - [int]$y[$i]) }
    }
    if ($a.Count -eq 1 -or $b.Count -eq 1) { return [Math]::Sign($b.Count - $a.Count) }
    $x = $a[1] -split '\.'
    $y = $b[1] -split '\.'
    for ($i = 0; $i -lt [Math]::Min($x.Count,$y.Count); $i++) {
        $p = $x[$i]; $q = $y[$i]
        $pn = $p -cmatch '\A[0-9]+\z'; $qn = $q -cmatch '\A[0-9]+\z'
        # Numeric identifiers of any length: no leading zeros, then the longer is larger, then ordinal. No numeric cast.
        $order = if ($pn -and $qn) { $pt = $p.TrimStart('0'); $qt = $q.TrimStart('0'); if ($pt.Length -ne $qt.Length) { [Math]::Sign($pt.Length - $qt.Length) } else { [Math]::Sign([string]::CompareOrdinal($pt,$qt)) } }
            elseif ($pn) { -1 } elseif ($qn) { 1 } else { [Math]::Sign([string]::CompareOrdinal($p,$q)) }
        if ($order) { return $order }
    }
    return [Math]::Sign($x.Count - $y.Count)
}

# Version and revision of a management folder or an extracted package, read without running it.
function Get-UpdateCodeInfo([string]$Folder) {
    $interface = Join-Path $Folder 'windows\Interface.ps1'
    $common = Join-Path $Folder 'windows\Common.ps1'
    if (-not [IO.File]::Exists($interface) -or -not [IO.File]::Exists($common)) { return }
    $product = [regex]::Match([IO.File]::ReadAllText($interface),"(?m)^\`$Product = '[^'|]*\|[^'|]*\| ([^']+)'")
    $revision = [regex]::Match([IO.File]::ReadAllText($common),'(?m)^\$ManagementRevision = ([0-9]{1,9})\s*$')
    if (-not $product.Success -or -not $revision.Success -or $product.Groups[1].Value -cnotmatch $UpdateVersionPattern) { return }
    return [pscustomobject]@{Version=$product.Groups[1].Value; Revision=[int]$revision.Groups[1].Value}
}

# True when the copy that a server's launchers and tasks run is newer than the package these scripts came from.
function Test-InstalledManagementNewer([string]$Root,[string]$Source) {
    $tools = Join-Path $Root 'management'
    if ([IO.Path]::GetFullPath($Source).TrimEnd('\') -eq [IO.Path]::GetFullPath($tools).TrimEnd('\')) { return $false }
    $installed = Get-UpdateCodeInfo $tools
    $package = Get-UpdateCodeInfo $Source
    if (-not $installed -or -not $package) { return $false }
    if ($installed.Revision -ne $package.Revision) { return $installed.Revision -gt $package.Revision }
    return (Compare-UpdateVersion $installed.Version $package.Version) -gt 0
}

# ---- Trust and signature

function ConvertFrom-UpdateHex([string]$Hex) {
    $bytes = New-Object byte[] ($Hex.Length / 2)
    for ($i = 0; $i -lt $bytes.Length; $i++) { $bytes[$i] = [Convert]::ToByte($Hex.Substring(2*$i,2),16) }
    return ,$bytes
}

function Test-UpdateProperty($Object,[string]$Name) {
    return $Object -is [pscustomobject] -and [bool]$Object.PSObject.Properties[$Name]
}

function Test-UpdateWhole($Value,[long]$Minimum,[long]$Maximum) {
    return ($Value -is [int] -or $Value -is [long]) -and $Value -ge $Minimum -and $Value -le $Maximum
}

function Test-UpdateUrl($Value) {
    if ($Value -isnot [string] -or $Value.Length -gt 2000 -or $Value -cnotmatch '\Ahttps://[^\s"<>\\]+\z') { return $false }
    $uri = $null
    return [Uri]::TryCreate($Value,[UriKind]::Absolute,[ref]$uri) -and $uri.Scheme -ceq 'https' -and $uri.Host -and -not $uri.UserInfo
}

# All the addresses of one archive together may take this long when there are fallback addresses. A single
# address keeps its earlier behaviour, bounded only by the per-read timeouts of Open-UpdateHttp.
$UpdateDownloadSeconds = 30 * 60
function Get-UpdateClock { return [Diagnostics.Stopwatch]::GetTimestamp() / [double][Diagnostics.Stopwatch]::Frequency }

# Text from a server that is safe to show: no control codes, at most 200 characters.
function Get-UpdateSafeText([string]$Text) {
    $clean = $Text -replace '\x1b\[[0-?]*[ -/]*[@-~]','' -replace '\p{C}',''
    if ($clean.Length -gt 200) { $clean = $clean.Substring(0,200) }
    return $clean
}

# An asset's optional fallback addresses: at most four https addresses, none repeated and none the main one.
function Test-UpdateMirrors([string]$Url,$Mirrors) {
    if ($Mirrors -isnot [array] -or $Mirrors.Count -gt 4) { return $false }
    $seen = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $null = $seen.Add($Url)
    foreach ($mirror in $Mirrors) {
        if (-not (Test-UpdateUrl $mirror) -or $mirror.Contains('#') -or -not $seen.Add($mirror)) { return $false }
    }
    return $true
}

function ConvertFrom-UpdateTrust([string]$Text) {
    try { $trust = $Text | ConvertFrom-Json } catch { throw 'update-trust.json cannot be read.' }
    Require ((Test-UpdateProperty $trust 'format') -and (Test-UpdateWhole $trust.format 1 1) -and
        (Test-UpdateProperty $trust 'keys') -and (Test-UpdateProperty $trust 'sources')) 'update-trust.json has an unknown format.'
    $keys = @(foreach ($key in @($trust.keys)) {
        if ($null -eq $key) { continue }
        Require ((Test-UpdateProperty $key 'id') -and $key.id -is [string] -and $key.id.Length -gt 0 -and
            (Test-UpdateProperty $key 'n') -and $key.n -is [string] -and $key.n -match '\A[0-9a-fA-F]+\z' -and $key.n.Length % 2 -eq 0 -and
            (Test-UpdateProperty $key 'e') -and (Test-UpdateWhole $key.e 3 2147483647) -and ($key.e % 2) -eq 1) 'update-trust.json holds a damaged key.'
        $modulus = $key.n -replace '\A(00)+',''
        $bits = $modulus.Length * 4
        if ($modulus.Length) { $top = [Convert]::ToInt32($modulus.Substring(0,2),16); while ($top -and $top -lt 128) { $bits--; $top *= 2 } }
        Require ($bits -ge 3072) "The key $($key.id) in update-trust.json is shorter than 3072 bits."
        [pscustomobject]@{id=$key.id; n=$modulus; e=[long]$key.e}
    })
    $sources = @(@($trust.sources) | Where-Object { $null -ne $_ })
    foreach ($source in $sources) { Require (Test-UpdateUrl $source) 'update-trust.json names a source that is not an https address.' }
    return [pscustomobject]@{Keys=$keys; Sources=$sources}
}

# The keys in force: those of the highest revision among this copy, the keys the Update Center recorded
# and the copy each server of this account runs. Keys arrive with a release and are remembered with its
# revision, so that an older package, a rolled-back copy or a scheduled copy that was left behind cannot
# bring revoked keys back. A copy without keys never wins. Returns the revision and the text, or nothing.
function Get-UpdateTrustInForce {
    $file = Get-UpdateTrustFile
    $best = $null
    $own = Get-UpdateTrustRevision (Split-Path (Split-Path $file))
    if ($null -ne $own -and (Test-UpdateTrustKeyed $file)) { $best = [pscustomobject]@{Revision=$own; Text=[IO.File]::ReadAllText($file)} }
    $rotated = Join-Path (Get-UpdateStateRoot) 'trust.json'
    if ([IO.File]::Exists($rotated)) {
        $saved = Read-UpdateJson $rotated
        if (-not $best -or $saved.revision -ge $best.Revision) { $best = [pscustomobject]@{Revision=[long]$saved.revision; Text=[string]$saved.trust} }
    }
    foreach ($server in @(Get-UpdateServers)) {
        $found = Get-UpdateServerTrust $server.Root
        if ($found -and (-not $best -or $found.Revision -gt $best.Revision)) { $best = $found }
    }
    return $best
}

function Read-UpdateTrust {
    $best = Get-UpdateTrustInForce
    if ($best) { return (ConvertFrom-UpdateTrust $best.Text) }
    $file = Get-UpdateTrustFile
    Require ([IO.File]::Exists($file)) 'This copy of the manager has no update-trust.json, so it cannot check updates.'
    return (ConvertFrom-UpdateTrust ([IO.File]::ReadAllText($file)))
}

# The revision that the keys of a management folder count with. Keys count with the revision of the release
# they arrived with, never with that of code they were later placed beside. Usually that is the code's own
# revision. Where keys are carried over to newer code (a manual upgrade from a package without keys, or the
# scheduled copy keeping its keys across a refresh), update-trust.revision beside them names the revision they
# came with and the checksum of the trust file it speaks for. The lower of the two counts, so a copy of a lower
# revision never wins over newer keys, wherever it ends up. A mark for other keys, left behind when a release
# replaced them, does not apply to them. A damaged mark counts as revision 0, so those keys never win.
# Nothing when the folder holds no recognisable scripts.
function Get-UpdateTrustRevision([string]$Folder) {
    $info = Get-UpdateCodeInfo $Folder
    if (-not $info) { return }
    $revision = [long]$info.Revision
    $mark = Join-Path $Folder 'windows\update-trust.revision'
    $copy = Join-Path $Folder 'windows\update-trust.json'
    if ([IO.File]::Exists($mark) -and [IO.File]::Exists($copy)) {
        $text = [IO.File]::ReadAllText($mark).Trim()
        if ($text -cnotmatch '\A([0-9]{1,9}) ([0-9a-f]{64})\z') { return [long]0 }
        if ($Matches[2] -ceq (Get-UpdateFileHash $copy)) { $revision = [Math]::Min($revision,[long]$Matches[1]) }
    }
    return $revision
}

# Puts keys that came with an earlier release beside other code, with the revision they came with. The mark
# is written first: cut off in between, it speaks for nothing and the keys are not yet there.
function Set-UpdateTrustCopy([string]$Folder,[byte[]]$Bytes,[long]$Revision) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try { $hash = [BitConverter]::ToString($sha.ComputeHash($Bytes)).Replace('-','').ToLowerInvariant() } finally { $sha.Dispose() }
    Set-UpdateContent (Join-Path $Folder 'windows\update-trust.revision') ([Text.Encoding]::ASCII.GetBytes("$Revision $hash"))
    Set-UpdateContent (Join-Path $Folder 'windows\update-trust.json') $Bytes
}

# The keys and revision of the scripts one server runs, or nothing. A manual upgrade or a new install puts
# them there without the Update Center. Only a folder private to this account counts, and not while an
# interrupted update of it waits to be put right: its files may then be half old and half new.
# With -Strict, an interrupted update or files that are not private are errors rather than nothing to read.
function Get-UpdateServerTrust([string]$Root,[switch]$Strict) {
    $tools = Join-Path $Root 'management'
    $copy = Join-Path $tools 'windows\update-trust.json'
    $mark = Join-Path $tools 'windows\update-trust.revision'
    try {
        if ([IO.File]::Exists((Get-UpdateJournalFile $Root))) {
            if ($Strict) { throw 'An interrupted update is waiting to be undone.' }
            return
        }
        # A server on a release without keys has nothing to record, and its files may not all exist.
        # Parse a single snapshot. Strict callers must see the first read error
        # even if a concurrent install completes the file immediately afterwards.
        try { $text = [IO.File]::ReadAllText($copy) }
        catch [IO.FileNotFoundException], [IO.DirectoryNotFoundException] { return }
        $parsed = ConvertFrom-UpdateTrust $text
        if (-not @($parsed.Keys).Count) { return }
        foreach ($path in @($Root,$tools,(Join-Path $tools 'windows'),$copy,(Join-Path $tools 'windows\Common.ps1'),(Join-Path $tools 'windows\Interface.ps1'))) { Assert-Private $path }
        if ([IO.File]::Exists($mark)) { Assert-Private $mark }
        $revision = Get-UpdateTrustRevision $tools
        if ($null -eq $revision) {
            if ($Strict) { throw 'Cannot determine the management revision.' }
            return
        }
        return [pscustomobject]@{Revision=$revision; Text=$text}
    } catch {
        if ($Strict) { throw }
        return
    }
}

function Test-UpdateTrustKeyed([string]$File) {
    try { return [IO.File]::Exists($File) -and @((ConvertFrom-UpdateTrust ([IO.File]::ReadAllText($File))).Keys).Count -gt 0 } catch { return $false }
}

function Save-UpdateTrust([string]$Tree,[long]$Revision,[string]$VerifiedText) {
    $rotated = Join-Path (Get-UpdateStateRoot) 'trust.json'
    if ([IO.File]::Exists($rotated) -and (Read-UpdateJson $rotated).revision -gt $Revision) { return }
    if (-not $VerifiedText) { $VerifiedText = [IO.File]::ReadAllText((Join-Path $Tree 'windows\update-trust.json')) }
    Write-UpdateJson $rotated ([ordered]@{revision=$Revision; trust=$VerifiedText})
}

# A manual upgrade, a new install and a clone put scripts and keys in place without the Update Center.
# When those keys came with a newer release than the keys the Update Center recorded, they are recorded, and
# the copy that the scheduled task runs is refreshed when its code is older, so unattended runs stop trusting
# keys the release removed. This changes the Update Center's own files, so it waits briefly for any other
# Update Center operation. If that one is still running, the next Update Center command does it instead.
function Register-UpdateInstall([string]$Folder) {
    try {
        $info = Get-UpdateCodeInfo $Folder
        if (-not $info -or -not (Test-UpdateTrustKeyed (Join-Path $Folder 'windows\update-trust.json'))) { return }
        # Nothing is recorded yet where the Update Center has never been used. It reads the servers' own copies.
        if (-not [IO.Directory]::Exists((Get-UpdateStateRoot))) { return }
        $held = $null
        for ($try = 1; -not $held; $try++) {
            try { $held = Open-UpdateLock }
            catch {
                $busy = $_.Exception.Message -ceq (Get-UpdateLockBusyText)
                if (-not $busy -or $try -ge (Get-UpdateLockTries)) {
                    $problem = $_.Exception.Message
                    try { Set-UpdateContent (Get-UpdateRecordFile) ([Text.Encoding]::ASCII.GetBytes("pending $([guid]::NewGuid())")) }
                    catch { $problem += " The note for the next Update Center command could not be written either: $($_.Exception.Message)" }
                    if ($busy) { Write-Warning 'Another Update Center operation is running, so the signing keys of these scripts are recorded by the next Update Center command, such as update-center status.' }
                    else { Write-Warning "The Update Center could not record the signing keys of these scripts now: $problem The next Update Center command, such as update-center status, tries again." }
                    return
                }
                Start-Sleep -Milliseconds 500
            }
        }
        try { Sync-UpdateInstall $Folder } finally { $held.Dispose() }
    } catch { Write-Warning "The Update Center could not record the signing keys of these scripts: $($_.Exception.Message) Run upgrade again, or set update-center schedule again." }
}

function Get-UpdateLockTries { return 10 }
function Get-UpdateRecordFile { return Join-Path (Get-UpdateStateRoot) 'record-pending' }

# Called with the update lock held.
function Sync-UpdateInstall([string]$Folder,$Verified) {
    $info = Get-UpdateCodeInfo $Folder
    $revision = Get-UpdateTrustRevision $Folder
    $copy = Join-Path $Folder 'windows\update-trust.json'
    $text = $null
    if ($Verified) {
        Require ($info -and $null -ne $revision -and $revision -eq $Verified.Revision -and
            [IO.File]::ReadAllText($copy) -ceq $Verified.Text) 'The installed signing metadata changed during recording.'
        $text = $Verified.Text
    } elseif (-not $info -or $null -eq $revision -or -not (Test-UpdateTrustKeyed $copy)) { return }
    $null = Initialize-UpdateState
    $rotated = Join-Path (Get-UpdateStateRoot) 'trust.json'
    if (-not [IO.File]::Exists($rotated) -or (Read-UpdateJson $rotated).revision -lt $revision) {
        Save-UpdateTrust $Folder $revision $text
        Add-UpdateHistory 'keys' "recorded from $($info.Version) (keys of revision $revision), installed outside the Update Center"
    }
    $runner = Get-UpdateRunnerFolder
    $scheduled = if ($runner) { Get-UpdateCodeInfo $runner }
    if ($runner -and (-not $scheduled -or $scheduled.Revision -lt $info.Revision)) { Update-UpdateRunner $Folder }
}

# What a manual upgrade could not record while another Update Center operation was running. Called with the
# update lock held, by the next Update Center command.
# The marker stays when any server could not be read or recorded, so the next command tries again, and when
# a manual upgrade wrote it again meanwhile, so that upgrade is not lost.
function Sync-UpdateServerInstalls {
    $pending = Get-UpdateRecordFile
    if (-not [IO.File]::Exists($pending)) { return }
    $seen = Get-UpdateRecordMark $pending
    $complete = $true
    foreach ($server in @(Get-UpdateServers)) {
        try {
            $verified = Get-UpdateServerTrust $server.Root -Strict
            if (-not $verified) { continue }
            $tools = Join-Path $server.Root 'management'
            foreach ($path in @(Get-UpdateTreeFiles $tools)) { Assert-Private (Join-Path $server.Root $path) }
            Sync-UpdateInstall $tools $verified
        } catch {
            $complete = $false
            Write-Warning "$($server.Name): the signing keys of its scripts could not be recorded, so the next Update Center command tries again: $($_.Exception.Message)"
        }
    }
    if ($complete -and $null -ne $seen -and (Get-UpdateRecordMark $pending) -ceq $seen) { Remove-UpdateItem $pending }
}

# The content and time of the pending marker, an empty text when it is gone, or $null when it cannot be read,
# so an unreadable marker is never taken as unchanged and removed.
function Get-UpdateRecordMark([string]$Path) {
    try {
        $info = New-Object IO.FileInfo $Path
        if (-not $info.Exists) { return '' }
        return "$($info.LastWriteTimeUtc.Ticks) $([IO.File]::ReadAllText($Path))"
    } catch { return $null }
}

function Assert-UpdateKeys($Trust) {
    Require (@($Trust.Keys).Count -gt 0) ('This build of the installer has no update signing key, so the Update Center cannot verify any update and installs nothing. ' +
        'To get a newer version, download the package from the project page, extract it and run upgrade from there.')
}

# The id of the trusted key that made the signature, or nothing.
function Get-UpdateSigner([byte[]]$Data,[byte[]]$Signature,$Keys) {
    foreach ($key in @($Keys)) {
        $exponent = [BitConverter]::GetBytes([long]$key.e)
        [Array]::Reverse($exponent)
        $first = 0
        while ($first -lt 7 -and $exponent[$first] -eq 0) { $first++ }
        $parameters = New-Object Security.Cryptography.RSAParameters
        $parameters.Modulus = ConvertFrom-UpdateHex $key.n
        $parameters.Exponent = [byte[]]$exponent[$first..7]
        $rsa = [Security.Cryptography.RSA]::Create()
        try {
            $rsa.ImportParameters($parameters)
            if ($rsa.VerifyData($Data,$Signature,[Security.Cryptography.HashAlgorithmName]::SHA256,[Security.Cryptography.RSASignaturePadding]::Pkcs1)) { return $key.id }
        } catch [Security.Cryptography.CryptographicException] {}
        finally { $rsa.Dispose() }
    }
}

# ---- Index

function ConvertFrom-UpdateTime($Value,[string]$Name) {
    # PowerShell 7 before 7.5 turns date-like text into DateTime while parsing. Only what the exact text
    # form allows is accepted: whole seconds in UTC. A time without Z or with an offset is refused.
    if ($Value -is [datetime]) {
        Require ($Value.Kind -eq [DateTimeKind]::Utc -and $Value.Ticks % [TimeSpan]::TicksPerSecond -eq 0) "The update index has no valid $Name time."
        return $Value
    }
    Require ($Value -is [string] -and $Value -cmatch '\A[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z\z') "The update index has no valid $Name time."
    return [datetime]::ParseExact($Value,"yyyy-MM-dd'T'HH:mm:ss'Z'",[cultureinfo]::InvariantCulture,[Globalization.DateTimeStyles]'AssumeUniversal, AdjustToUniversal')
}

# Checks the signature over the raw bytes first, and only then parses them.
function ConvertFrom-UpdateIndex([byte[]]$Data,[byte[]]$SignatureFile,$Trust) {
    Require ($Data.Length -le 1MB) 'The update index is larger than allowed.'
    Require ($SignatureFile.Length -le 4KB) 'The update signature is larger than allowed.'
    $text = [Text.Encoding]::ASCII.GetString($SignatureFile).Trim()
    Require ($text -cmatch '\A[A-Za-z0-9+/\s]+={0,2}\z') 'The update signature is not valid.'
    try { $signature = [Convert]::FromBase64String(($text -replace '\s','')) } catch { throw 'The update signature is not valid.' }
    $signer = Get-UpdateSigner $Data $signature $Trust.Keys
    Require ([bool]$signer) 'The update index is not signed by a key this installation trusts. Nothing was downloaded or changed.'
    # Text stays text where PowerShell can be told so (7.5 and later), as in Windows PowerShell 5.1.
    $json = @{}
    if ((Get-Command ConvertFrom-Json).Parameters.ContainsKey('DateKind')) { $json.DateKind = 'String' }
    try { $index = [Text.UTF8Encoding]::new($false,$true).GetString($Data) | ConvertFrom-Json @json } catch { throw 'The update index cannot be read.' }
    $bad = 'The update index is not valid: '
    foreach ($name in @('format','product','sequence','published','expires','channels','next_source','releases')) {
        Require (Test-UpdateProperty $index $name) "$bad$name is missing."
    }
    Require (Test-UpdateWhole $index.format 1 1) "${bad}this manager does not know its format."
    Require ($index.product -is [string] -and $index.product -ceq 'wildcat-rust-server-installer') "${bad}it is for another product."
    Require (Test-UpdateWhole $index.sequence 1 ([long]::MaxValue)) "${bad}sequence."
    $null = ConvertFrom-UpdateTime $index.published 'published'
    $expires = ConvertFrom-UpdateTime $index.expires 'expiry'
    Require ($null -eq $index.next_source -or (Test-UpdateUrl $index.next_source)) "${bad}next_source is not an https address."
    Require ($index.releases -is [array]) "${bad}releases."
    $seen = @{}
    foreach ($release in $index.releases) {
        foreach ($name in @('version','revision','config_schema','notes','notes_url','assets')) {
            Require (Test-UpdateProperty $release $name) "${bad}a release has no $name."
        }
        Require ($release.version -is [string] -and $release.version -cmatch $UpdateVersionPattern) "${bad}a release version."
        Require (-not $seen.ContainsKey($release.version)) "${bad}$($release.version) is listed twice."
        $seen[$release.version] = $true
        Require (Test-UpdateWhole $release.revision 1 999999999) "${bad}revision of $($release.version)."
        Require (Test-UpdateWhole $release.config_schema 1 999999999) "${bad}config_schema of $($release.version)."
        Require ($release.notes -is [string] -and $release.notes.Length -le 4000) "${bad}notes of $($release.version)."
        Require (Test-UpdateUrl $release.notes_url) "${bad}notes_url of $($release.version) is not an https address."
        Require ($release.assets -is [pscustomobject]) "${bad}assets of $($release.version)."
        foreach ($platform in @('windows','ubuntu')) {
            if (-not (Test-UpdateProperty $release.assets $platform)) { continue }
            $asset = $release.assets.$platform
            foreach ($name in @('url','size','sha256','restart_required','restart_reason')) {
                Require (Test-UpdateProperty $asset $name) "${bad}the $platform asset of $($release.version) has no $name."
            }
            Require (Test-UpdateUrl $asset.url) "${bad}the $platform download of $($release.version) is not an https address."
            Require (-not @($asset.PSObject.Properties | Where-Object { $_.Name -ieq 'mirrors' -and $_.Name -cne 'mirrors' }).Count) "${bad}the $platform asset of $($release.version) names mirrors with capitals. Use small letters only."
            if (Test-UpdateProperty $asset 'mirrors') {
                Require (Test-UpdateMirrors $asset.url $asset.mirrors) "${bad}the $platform mirrors of $($release.version) are not at most four different https addresses."
            }
            Require (Test-UpdateWhole $asset.size 1 512MB) "${bad}the $platform size of $($release.version)."
            Require ($asset.sha256 -is [string] -and $asset.sha256 -cmatch '\A[0-9a-f]{64}\z') "${bad}the $platform checksum of $($release.version)."
            Require ($asset.restart_required -is [bool] -and $asset.restart_reason -is [string] -and $asset.restart_reason.Length -le 1000) "${bad}the $platform restart fields of $($release.version)."
        }
    }
    Require ($index.channels -is [pscustomobject]) "${bad}channels."
    foreach ($channel in $UpdateChannels) {
        Require (Test-UpdateProperty $index.channels $channel) "${bad}channel $channel is missing."
        $value = $index.channels.$channel
        Require ($null -eq $value -or ($value -is [string] -and $seen.ContainsKey($value))) "${bad}channel $channel names a version that is not listed."
    }
    return [pscustomobject]@{Index=$index; Sequence=[long]$index.sequence; Expires=$expires; Signer=$signer}
}

# ---- Settings, history and the per-user lock

function Initialize-UpdateState {
    $state = Get-UpdateStateRoot
    if (-not [IO.Directory]::Exists($state)) {
        $null = [IO.Directory]::CreateDirectory((Split-Path $state))
        New-PrivateRoot $state
    }
    Assert-Private $state
    return $state
}

function Read-UpdateSettings {
    $settings = [ordered]@{channel='recommended'; sequence=0L; source=''; notifications=$false; auto=$false; schedule=''; notified=''; held=''}
    $file = Join-Path (Get-UpdateStateRoot) 'settings.json'
    if ([IO.File]::Exists($file)) {
        try { $saved = Read-UpdateJson $file } catch { throw "The Update Center settings in $file cannot be read." }
        foreach ($name in @($settings.Keys)) {
            if (Test-UpdateProperty $saved $name) { $settings[$name] = $saved.$name }
        }
        Require ($settings.channel -cin $UpdateChannels -and (Test-UpdateWhole $settings.sequence 0 ([long]::MaxValue)) -and
            ($settings.source -eq '' -or (Test-UpdateUrl $settings.source)) -and $settings.notifications -is [bool] -and $settings.auto -is [bool] -and
            "$($settings.schedule)" -cmatch '\A(([01][0-9]|2[0-3]):[0-5][0-9])?\z') "The Update Center settings in $file are damaged."
    }
    return $settings
}

function Save-UpdateSettings($Settings) {
    Write-UpdateJson (Join-Path (Initialize-UpdateState) 'settings.json') $Settings
}

function Add-UpdateHistory([string]$Event,[string]$Detail) {
    try {
        $file = Join-Path (Initialize-UpdateState) 'history.log'
        $lines = @()
        if ([IO.File]::Exists($file)) { $lines = @([IO.File]::ReadAllLines($file) | Select-Object -Last 999) }
        $lines += '{0} {1} {2}' -f (Get-UpdateNow).ToString('yyyy-MM-dd HH:mm:ss',[cultureinfo]::InvariantCulture),$Event,($Detail -replace '[\r\n]+',' ')
        [IO.File]::WriteAllLines($file,[string[]]$lines)
    } catch { Write-Warning "The update history could not be written: $($_.Exception.Message)" }
}

# A scheduled run that leaves a server alone says why in the history, but not again every day for the
# same reason.
function Add-UpdateHistoryOnce([string]$Event,[string]$Detail) {
    $entry = "$Event $($Detail -replace '[\r\n]+',' ')"
    try {
        $file = Join-Path (Get-UpdateStateRoot) 'history.log'
        if ([IO.File]::Exists($file) -and @([IO.File]::ReadAllLines($file) | Select-Object -Last 100 | Where-Object { $_.Length -gt 20 -and $_.Substring(20) -ceq $entry }).Count) { return }
    } catch {}
    Add-UpdateHistory $Event $Detail
}

# Only a lock that another process holds is reported as busy. Any other error, such as a state folder that is
# not private, says what is wrong.
function Open-UpdateLock {
    $file = Join-Path (Initialize-UpdateState) 'update.lock'
    try { return [IO.File]::Open($file,'OpenOrCreate','ReadWrite','None') }
    catch {
        if (Test-UpdateLockBusy $_.Exception) { throw (Get-UpdateLockBusyText) }
        throw
    }
}

function Get-UpdateLockBusyText { return 'Another Update Center operation is running for this Windows account. Wait for it to finish.' }

# A sharing or lock violation (Windows 32 and 33, EAGAIN 11 elsewhere) on the lock file itself.
function Test-UpdateLockBusy([Exception]$Exception) {
    while ($Exception -and $Exception -isnot [IO.IOException] -and $Exception.InnerException) { $Exception = $Exception.InnerException }
    return ($Exception -and $Exception.GetType() -eq [IO.IOException] -and ($Exception.HResult -band 0xFFFF) -in @(11,32,33))
}

# ---- Network. HTTPS only, including every redirect.

function Open-UpdateHttp([string]$Url,[long]$Offset) {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $request = [Net.HttpWebRequest]::Create($Url)
    $request.AllowAutoRedirect = $false
    $request.UserAgent = 'RustServerInstaller-UpdateCenter'
    $request.Timeout = 30000
    $request.ReadWriteTimeout = 60000
    if ($Offset -gt 0) { $request.AddRange($Offset) }
    try { $response = $request.GetResponse() }
    catch {
        $cause = $_.Exception
        while ($cause -and $cause -isnot [Net.WebException]) { $cause = $cause.InnerException }
        if (-not $cause -or -not $cause.Response) { throw "The update server could not be reached: $($_.Exception.Message)" }
        $response = $cause.Response
    }
    return [pscustomobject]@{Status=[int]$response.StatusCode; Location=$response.Headers['Location']
        ContentRange=$response.Headers['Content-Range']; Stream=$response.GetResponseStream(); Response=$response}
}

function Close-UpdateResponse($Response) {
    if ($Response.PSObject.Properties['Response'] -and $Response.Response) { $Response.Response.Close() }
}

function Get-UpdateResponse([string]$Url,[long]$Offset) {
    for ($hop = 0; $hop -le 5; $hop++) {
        Require (Test-UpdateUrl $Url) 'The update server answered with an address that is not https. Nothing was downloaded.'
        $response = Open-UpdateHttp $Url $Offset
        if ($response.Status -notin @(301,302,303,307,308)) { return $response }
        Close-UpdateResponse $response
        Require ([bool]$response.Location) 'The update server sent a redirect without an address.'
        $Url = [Uri]::new([Uri]$Url,[string]$response.Location).AbsoluteUri
    }
    throw 'The update server redirected too many times.'
}

function Get-UpdateBytes([string]$Url,[int]$Limit) {
    $response = Get-UpdateResponse $Url 0
    try {
        Require ($response.Status -eq 200) "The update server answered $($response.Status) for $Url"
        $buffer = New-Object byte[] 65536
        $data = [IO.MemoryStream]::new()
        while (($read = $response.Stream.Read($buffer,0,$buffer.Length)) -gt 0) {
            Require ($data.Length + $read -le $Limit) 'The update server sent more than allowed.'
            $data.Write($buffer,0,$read)
        }
        return ,$data.ToArray()
    } finally { Close-UpdateResponse $response }
}

# Downloads the archive from the main address or else from the first fallback address that delivers it, and
# returns that address. Only the signed size and checksum decide whether bytes are accepted, so no address needs
# to be trusted. Each fallback address starts from zero: what an earlier address left is never reused.
function Save-UpdateDownload($Asset,[string]$Path) {
    if ([IO.File]::Exists($Path)) {
        if ([IO.FileInfo]::new($Path).Length -eq $Asset.size -and (Get-UpdateFileHash $Path) -ceq $Asset.sha256) { return 'a verified copy kept from an earlier download' }
        Remove-UpdateItem $Path
    }
    $addresses = @([string]$Asset.url)
    if (Test-UpdateProperty $Asset 'mirrors') { $addresses += @($Asset.mirrors | ForEach-Object { [string]$_ }) }
    $partial = "$Path.partial"
    $failures = @()
    $deadline = if ($addresses.Count -gt 1) { (Get-UpdateClock) + $UpdateDownloadSeconds } else { 0.0 }
    for ($number = 0; $number -lt $addresses.Count; $number++) {
        if ($deadline -gt 0 -and (Get-UpdateClock) -gt $deadline) {
            $failures += "$($addresses[$number]) : not tried, the $($UpdateDownloadSeconds / 60) minutes allowed for this archive had run out."
            continue
        }
        if ($number) {
            if ([IO.File]::Exists($partial)) { Remove-UpdateItem $partial }
            Write-Host "Trying the next address: $($addresses[$number])"
        }
        try {
            $null = Save-UpdateFetch $Asset $addresses[$number] $Path ($addresses.Count -eq 1) $deadline
            return $addresses[$number]
        } catch {
            if ($addresses.Count -eq 1) { throw }
            $reason = Get-UpdateSafeText $_.Exception.Message
            $failures += "$($addresses[$number]) : $reason"
            Add-UpdateHistory 'mirror' "The download from $($addresses[$number]) failed: $reason"
        }
    }
    if ([IO.File]::Exists($partial)) { Remove-UpdateItem $partial }
    throw ('The archive could not be downloaded from any of its signed addresses. Nothing was changed.' + [Environment]::NewLine + ($failures -join [Environment]::NewLine))
}

# One attempt at one address. Gives the file its name only once its size and checksum match the signed index.
function Save-UpdateFetch($Asset,[string]$Address,[string]$Path,[bool]$Resumable,[double]$Deadline = 0.0) {
    $partial = "$Path.partial"
    $have = 0L
    if ([IO.File]::Exists($partial)) {
        $have = [IO.FileInfo]::new($partial).Length
        if ($have -gt $Asset.size) { Remove-UpdateItem $partial; $have = 0L }
    }
    if ($have -lt $Asset.size) {
        $response = Get-UpdateResponse $Address $have
        if ($have -gt 0 -and ($response.Status -eq 416 -or ($response.Status -eq 206 -and "$($response.ContentRange)" -cnotmatch "\Abytes $have-"))) {
            Close-UpdateResponse $response
            Remove-UpdateItem $partial
            $have = 0L
            $response = Get-UpdateResponse $Address 0
        }
        try {
            if ($response.Status -eq 200) { $have = 0L }
            else { Require ($response.Status -eq 206 -and $have -gt 0) "The update server answered $($response.Status) for the download." }
            $out = [IO.File]::Open($partial,$(if ($have) { 'Append' } else { 'Create' }),'Write','None')
            $tooLarge = $false
            try {
                $buffer = New-Object byte[] 65536
                while ($true) {
                    try { $read = $response.Stream.Read($buffer,0,$buffer.Length) }
                    catch { throw ('The download was interrupted.' + $(if ($Resumable) { ' Run the same command again to continue it.' } else { '' })) }
                    if ($read -le 0) { break }
                    if ($Deadline -gt 0 -and (Get-UpdateClock) -gt $Deadline) { throw "The $($UpdateDownloadSeconds / 60) minutes allowed for this archive ran out." }
                    if ($have + $read -gt $Asset.size) { $tooLarge = $true; break }
                    $out.Write($buffer,0,$read)
                    $have += $read
                }
                $out.Flush($true)
            } finally { $out.Dispose() }
            if ($tooLarge) {
                Remove-UpdateItem $partial
                throw 'The download is larger than the signed size. It was discarded.'
            }
        } finally { Close-UpdateResponse $response }
        Require ($have -eq $Asset.size) ('The download is incomplete.' + $(if ($Resumable) { ' Run the same command again to continue it.' } else { '' }))
    }
    if ((Get-UpdateFileHash $partial) -cne $Asset.sha256) {
        Remove-UpdateItem $partial
        throw 'The downloaded file does not match the signed checksum. It was discarded and nothing was changed.'
    }
    [IO.File]::Move($partial,$Path)
}

# Fetches and verifies the index, enforces replay and expiry rules and records what it says. A source
# named by an earlier index is tried first. Whatever is wrong with one source, the next is tried, down
# to the ones this installation was built with.
function Get-UpdateIndex($Trust,[string]$File) {
    Assert-UpdateKeys $Trust
    $settings = Read-UpdateSettings
    $sources = @(if ($File) { '' } else {
        if ($settings.source) { [string]$settings.source }
        foreach ($source in @($Trust.Sources)) { if ($source -cne $settings.source) { [string]$source } }
    })
    Require ($sources.Count -gt 0) 'update-trust.json names no update source.'
    $verified = $null
    $expired = $false
    $failures = @()
    foreach ($url in $sources) {
        try {
            if ($File) {
                $indexFile = Join-Path (Split-Path $File) 'update-index.json'
                Require ([IO.File]::Exists($indexFile) -and [IO.File]::Exists("$indexFile.sig")) 'Put update-index.json and update-index.json.sig in the same folder as the archive.'
                Require ([IO.FileInfo]::new($indexFile).Length -le 1MB -and [IO.FileInfo]::new("$indexFile.sig").Length -le 4KB) 'The update index or its signature is larger than allowed.'
                $data = [IO.File]::ReadAllBytes($indexFile)
                $signature = [IO.File]::ReadAllBytes("$indexFile.sig")
            } else {
                $data = Get-UpdateBytes $url 1MB
                $signature = Get-UpdateBytes "$url.sig" 4KB
            }
            $candidate = ConvertFrom-UpdateIndex $data $signature $Trust
            Require ($candidate.Sequence -ge $settings.sequence) "This update index (number $($candidate.Sequence)) is older than one already seen here (number $($settings.sequence)), so it was refused."
            $expired = $candidate.Expires -le (Get-UpdateNow)
            if ($expired) {
                Require ([bool]$File) "This update index expired on $($candidate.Expires.ToString('yyyy-MM-dd')) and was refused. Check the date on this PC and try again later."
                Write-Warning "This update index expired on $($candidate.Expires.ToString('yyyy-MM-dd')). A newer release may exist. It is used only because you named the file."
            }
            $verified = $candidate
            break
        } catch {
            if ($File) { throw }
            $failures += "$url : $($_.Exception.Message)"
        }
    }
    if (-not $verified) { throw ($failures -join [Environment]::NewLine) }
    foreach ($failure in $failures) { Write-Warning "An update source was skipped. $failure" }
    $changed = $verified.Sequence -gt $settings.sequence
    $settings.sequence = $verified.Sequence
    $next = $verified.Index.next_source
    if ($next -and -not $expired -and $next -cne $settings.source) {
        $settings.source = [string]$next
        $changed = $true
        Add-UpdateHistory 'source' "Later checks use $next"
    }
    if ($changed) { Save-UpdateSettings $settings }
    return $verified.Index
}

# ---- Archive

# Links and special files in an archive are recognised by ExternalAttributes, which .NET Framework has
# only from 4.7.2. Without it no archive can be checked, so nothing is downloaded or opened.
function Assert-UpdateZipSupport([type]$Entry) {
    Add-Type -AssemblyName System.IO.Compression
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    if (-not $Entry) { $Entry = [IO.Compression.ZipArchiveEntry] }
    Require ($null -ne $Entry.GetProperty('ExternalAttributes')) ('The Update Center needs .NET Framework 4.7.2 or later to check update archives, and this PC has an older one. ' +
        'Install .NET Framework 4.8 from Microsoft or through Windows Update, restart the PC and try again. Nothing was downloaded or changed.')
}

# Verifies every entry against MANIFEST.sha256 and writes only the management files below Destination.
function Expand-UpdateArchive([string]$Archive,[string]$Version,[string]$Destination) {
    Assert-UpdateZipSupport
    $bad = 'The update archive is not safe and was refused: '
    try { $zip = [IO.Compression.ZipFile]::OpenRead($Archive) } catch { throw 'The update archive is damaged and was refused.' }
    try {
        try { $entries = @($zip.Entries) } catch { throw 'The update archive is damaged and was refused.' }
        Require ($entries.Count -gt 0 -and $entries.Count -le 5000) "${bad}it has too many entries, or none."
        $names = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
        $folders = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
        $files = [ordered]@{}
        $top = $null
        $total = 0L
        foreach ($entry in $entries) {
            $name = $entry.FullName
            Require ($name -notmatch '[\\:<>"|?*\x00-\x1f]') "${bad}a name contains a backslash, drive letter or other unsafe character."
            Require (-not $name.StartsWith('/')) "${bad}a name is an absolute path."
            $kind = ($entry.ExternalAttributes -shr 16) -band 0xF000
            Require ($kind -in @(0,0x8000,0x4000) -and -not ($entry.ExternalAttributes -band 0x400)) "${bad}$name is a link or special file."
            $isFolder = $name.EndsWith('/')
            $parts = @($name.TrimEnd('/') -split '/')
            foreach ($part in $parts) {
                Require ($part -ne '' -and $part -ne '.' -and $part -ne '..' -and $part -notmatch '[. ]\z' -and
                    $part -notmatch '\A(CON|PRN|AUX|NUL|COM[0-9]|LPT[0-9])(\..*)?\z') "${bad}$name is not a plain relative path."
            }
            if ($null -eq $top) { $top = $parts[0] }
            Require ($parts[0] -ceq $top) "${bad}it must contain exactly one top folder."
            for ($i = 0; $i -lt $parts.Count - 1; $i++) { $null = $folders.Add(($parts[0..$i] -join '/')) }
            if ($isFolder) { $null = $folders.Add($parts -join '/'); continue }
            Require ($parts.Count -ge 2) "${bad}it must contain exactly one top folder."
            Require ($names.Add($name)) "${bad}two entries share the name $name."
            $total += $entry.Length
            Require ($total -le 512MB) "${bad}it expands to more than 512 MiB."
            $files[($parts[1..($parts.Count-1)] -join '/')] = $entry
        }
        $spelled = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        foreach ($folder in $folders) {
            Require (-not $names.Contains($folder)) "${bad}$folder is both a file and a folder."
        }
        foreach ($entry in $entries) {
            $parts = @($entry.FullName.TrimEnd('/') -split '/')
            $last = if ($entry.FullName.EndsWith('/')) { $parts.Count - 1 } else { $parts.Count - 2 }
            for ($i = 0; $i -le $last; $i++) { $null = $spelled.Add(($parts[0..$i] -join '/')) }
        }
        Require ($spelled.Count -eq $folders.Count) "${bad}two folder names differ only in capitals."

        Require ($files.Contains('MANIFEST.sha256') -and $files.Contains('SOURCE.txt')) "${bad}MANIFEST.sha256 or SOURCE.txt is missing."
        Require ($files['MANIFEST.sha256'].Length -le 4MB) "${bad}MANIFEST.sha256 is too large."
        $reader = [IO.StreamReader]::new($files['MANIFEST.sha256'].Open(),[Text.UTF8Encoding]::new($false,$true))
        try { $listing = $reader.ReadToEnd() } catch { throw "${bad}MANIFEST.sha256 cannot be read." } finally { $reader.Dispose() }
        $manifest = [Collections.Generic.Dictionary[string,string]]::new([StringComparer]::Ordinal)
        foreach ($line in ($listing -split '\r?\n')) {
            if (-not $line) { continue }
            Require ($line -cmatch '\A([0-9a-f]{64})  (.+)\z') "${bad}MANIFEST.sha256 is malformed."
            Require (-not $manifest.ContainsKey($Matches[2])) "${bad}MANIFEST.sha256 lists a file twice."
            $manifest[$Matches[2]] = $Matches[1]
        }
        Require ($manifest.Count -eq $files.Count - 1) "${bad}its files are not the ones MANIFEST.sha256 lists."
        $sha = [Security.Cryptography.SHA256]::Create()
        $expanded = 0L
        try {
            foreach ($relative in @($files.Keys)) {
                if ($relative -ceq 'MANIFEST.sha256') { continue }
                Require ($manifest.ContainsKey($relative)) "${bad}$relative is not listed in MANIFEST.sha256."
                $keep = $relative -cmatch '\A(Manage-RustServer\.ps1|windows/[A-Za-z0-9][A-Za-z0-9._-]*\.(ps1|json)|Rust_Server_Administrator_Handbook\.html|LICENSE|THIRD_PARTY\.md|SOURCE\.txt)\z'
                $out = $null
                if ($keep) {
                    $target = Join-Path $Destination $relative.Replace('/','\')
                    $null = [IO.Directory]::CreateDirectory((Split-Path $target))
                    $out = [IO.File]::Open($target,'CreateNew','Write','None')
                }
                $sha.Initialize()
                $length = 0L
                try {
                    $stream = $files[$relative].Open()
                    try {
                        $buffer = New-Object byte[] 65536
                        while ($true) {
                            try { $read = $stream.Read($buffer,0,$buffer.Length) } catch { throw 'The update archive is damaged and was refused.' }
                            if ($read -le 0) { break }
                            $length += $read
                            $expanded += $read
                            Require ($expanded -le 512MB) "${bad}it expands to more than 512 MiB."
                            $null = $sha.TransformBlock($buffer,0,$read,$null,0)
                            if ($out) { $out.Write($buffer,0,$read) }
                        }
                    } finally { $stream.Dispose() }
                    $null = $sha.TransformFinalBlock((New-Object byte[] 0),0,0)
                } finally { if ($out) { $out.Dispose() } }
                Require ($length -eq $files[$relative].Length -and
                    [BitConverter]::ToString($sha.Hash).Replace('-','').ToLowerInvariant() -ceq $manifest[$relative]) "${bad}$relative does not match MANIFEST.sha256."
            }
        } finally { $sha.Dispose() }
        $first = @([IO.File]::ReadAllLines((Join-Path $Destination 'SOURCE.txt')))[0]
        Require ($first -ceq "Version $Version") "${bad}SOURCE.txt does not name version $Version."
    } finally { $zip.Dispose() }
    foreach ($needed in @('Manage-RustServer.ps1','windows\Common.ps1','windows\Interface.ps1','windows\UpdateCenter.ps1','windows\UpdateRecover.ps1','windows\update-trust.json')) {
        Require ([IO.File]::Exists((Join-Path $Destination $needed))) "The update archive has no $needed, so it was refused."
    }
    $trust = ConvertFrom-UpdateTrust ([IO.File]::ReadAllText((Join-Path $Destination 'windows\update-trust.json')))
    Require (@($trust.Keys).Count -gt 0) 'This release carries no update signing key and would leave the Update Center unable to update again, so it was refused.'
}

# The management files of an extracted release, as paths below a server folder. The recovery code is
# first and the manager that calls it second, so both are in place before anything else changes.
function Get-UpdateTreeFiles([string]$Tree) {
    if ([IO.File]::Exists((Join-Path $Tree 'windows\UpdateRecover.ps1'))) { 'management/windows/UpdateRecover.ps1' }
    'management/Manage-RustServer.ps1'
    foreach ($file in @(Get-ChildItem -LiteralPath (Join-Path $Tree 'windows') -File | Sort-Object Name)) {
        if ($file.Name -eq 'UpdateRecover.ps1') { continue }
        if ($file.Name -cmatch '\A[A-Za-z0-9][A-Za-z0-9._-]*\.(ps1|json)\z') { "management/windows/$($file.Name)" }
    }
    foreach ($name in @('Rust_Server_Administrator_Handbook.html','LICENSE','THIRD_PARTY.md')) {
        if ([IO.File]::Exists((Join-Path $Tree $name))) { "management/$name" }
    }
}

# ---- Health check

# Runs in the child process: parses the scripts it belongs to and reads the server's settings.
function Write-UpdateHealth([string]$Folder,[string]$Root) {
    $scripts = @((Join-Path $Folder 'Manage-RustServer.ps1')) + @(Get-ChildItem -LiteralPath (Join-Path $Folder 'windows') -Filter '*.ps1' -File | ForEach-Object FullName)
    foreach ($script in $scripts) {
        $tokens = $null
        $errors = $null
        $null = [Management.Automation.Language.Parser]::ParseFile($script,[ref]$tokens,[ref]$errors)
        if (@($errors).Count) { throw "$script does not parse: $(@($errors)[0].Message)" }
    }
    $info = Get-UpdateCodeInfo $Folder
    Require ($null -ne $info) 'The version of these scripts cannot be read.'
    $settings = Join-Path $Root 'server-config.json'
    if ([IO.File]::Exists($settings)) { $null = Read-ServerConfig $settings }
    $launchers = [ordered]@{}
    foreach ($entry in (Get-LauncherActions).GetEnumerator()) { $launchers[$entry.Key + '.bat'] = Get-LauncherContent $entry.Value }
    $answer = [ordered]@{version=$info.Version; revision=$info.Revision; schema=$ConfigSchema; launchers=$launchers}
    Write-Output ('WILDCAT-HEALTH ' + [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes((ConvertTo-Json -InputObject $answer -Depth 5 -Compress))))
}

# Runs one script in its own process, without a window, with a time limit. Returns its output.
function Invoke-UpdateChild([string]$File,[string]$Arguments,[int]$Seconds) {
    $start = [Diagnostics.ProcessStartInfo]::new()
    $start.FileName = (Get-Process -Id $PID).Path
    $start.Arguments = '-NoProfile -NonInteractive ' + (Get-PolicyArgument) + '-File "' + $File + '" ' + $Arguments
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    $start.WorkingDirectory = [IO.Path]::GetTempPath()
    $process = [Diagnostics.Process]::Start($start)
    try {
        $output = $process.StandardOutput.ReadToEndAsync()
        $errors = $process.StandardError.ReadToEndAsync()
        if (-not $process.WaitForExit($Seconds * 1000)) {
            $process.Kill()
            throw "It did not answer within $Seconds seconds."
        }
        $process.WaitForExit()
        return [pscustomobject]@{ExitCode=$process.ExitCode; Output=$output.Result; Errors=$errors.Result}
    } finally { $process.Dispose() }
}

function Invoke-UpdateHealth([string]$Folder,[string]$Root) {
    $result = Invoke-UpdateChild (Join-Path $Folder 'Manage-RustServer.ps1') ('update-center health -InstallRoot "' + $Root + '"') 45
    $match = [regex]::Match([string]$result.Output,'WILDCAT-HEALTH ([A-Za-z0-9+/=]+)')
    if ($result.ExitCode -ne 0 -or -not $match.Success) {
        $reason = (([string]$result.Errors + ' ' + [string]$result.Output) -replace '\s+',' ').Trim()
        if ($reason.Length -gt 400) { $reason = $reason.Substring(0,400) }
        throw "The health check of the new scripts failed. $reason"
    }
    return ([Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($match.Groups[1].Value)) | ConvertFrom-Json)
}

# ---- Servers

function Get-UpdateServers {
    foreach ($folder in @(Get-ChildItem -LiteralPath (Get-UpdateServerBase) -Directory -Force -ErrorAction SilentlyContinue)) {
        $root = $folder.FullName
        $manager = [IO.File]::Exists((Join-Path $root 'management\Manage-RustServer.ps1'))
        if (-not $manager -and -not [IO.File]::Exists((Get-UpdateJournalFile $root))) { continue }
        if (-not [IO.File]::Exists((Join-Path $root 'server-config.json'))) { continue }
        [pscustomobject]@{Root=$root; Name=$folder.Name}
    }
}

# True when this folder's game may be running. A process that cannot be identified counts.
function Test-UpdateServerRunning([string]$Root) {
    $exe = Join-Path $Root 'game\RustDedicated.exe'
    foreach ($entry in @(Get-CimInstance Win32_Process -Filter "Name='RustDedicated.exe'")) {
        if (-not $entry.ExecutablePath -or $entry.ExecutablePath -eq $exe) { return $true }
    }
    return $false
}

function Get-UpdateCommandLines {
    @(Get-CimInstance Win32_Process -Filter "Name='cmd.exe'" | ForEach-Object { [string]$_.CommandLine })
}

# cmd reads a batch file while running it, so a launcher must not change under an open window.
function Test-UpdateLauncherOpen([string]$Root,[string[]]$Names) {
    foreach ($line in @(Get-UpdateCommandLines)) {
        foreach ($name in $Names) {
            if ($line.IndexOf((Join-Path $Root $name),[StringComparison]::OrdinalIgnoreCase) -ge 0) { return $true }
            # Started from inside the folder, the command line has no path to compare.
            if ($line -match ('(\A|[\s"&])' + [regex]::Escape($name))) { return $true }
        }
    }
    return $false
}

function Get-UpdateSettingsSchema([string]$Root) {
    $data = Read-UpdateJson (Join-Path $Root 'server-config.json')
    if (Test-UpdateProperty $data 'ConfigSchema') {
        Require (Test-UpdateWhole $data.ConfigSchema 1 999999999) 'The settings schema of this server cannot be read.'
        return [long]$data.ConfigSchema
    }
    return 1L
}

# Why this server must be left alone for the moment, or nothing.
function Get-UpdateBusyReason([string]$Root,[int]$WipeMinutes = 10) {
    foreach ($entry in @(
        @('clone-unfinished.json','it is an unfinished clone'),
        @('rename-pending.json','a rename of it did not finish'),
        @('restore-pending.json','a restore of it did not finish'),
        @('auto-update-pending.json','a game update of it is unfinished'))) {
        if ([IO.File]::Exists((Join-Path $Root $entry[0]))) { return $entry[1] }
    }
    if (Get-WipeRecord $Root) { return 'a wipe of it was interrupted' }
    if (Test-SwitchInterrupted $Root) { return 'a game update or rollback of it was interrupted' }
    $wipe = Join-Path $Root 'wipe.json'
    if ([IO.File]::Exists($wipe)) {
        # A scheduled wipe gives up when the manager lock is taken at its minute.
        try {
            $plan = Read-UpdateJson $wipe
            $now = (Get-UpdateNow).ToLocalTime()
            $due = [datetime]::ParseExact($now.ToString('yyyy-MM-dd') + ' ' + $plan.Time,'yyyy-MM-dd HH:mm',[cultureinfo]::InvariantCulture)
            if ($plan.Enabled -and (Test-WipeDueOn $Root $now) -and ($due - $now).TotalMinutes -gt -2 -and ($due - $now).TotalMinutes -lt $WipeMinutes) { return 'a scheduled wipe of it is due soon' }
        } catch {}
    }
}

# What an update to this release means for one server: eligible, current or refused, with words for people.
function Get-UpdateVerdict([string]$Root,$Release) {
    try { $installed = Invoke-UpdateRetry { Get-UpdateCodeInfo (Join-Path $Root 'management') } }
    catch { return [pscustomobject]@{State='refused'; Installed=$null; Detail='another program is holding its management scripts open. Close it and try again'} }
    if (-not $installed) { return [pscustomobject]@{State='refused'; Installed=$null; Detail='the version of its management scripts cannot be read'} }
    $order = Compare-UpdateVersion $Release.version $installed.Version
    $revision = [Math]::Sign([int]$Release.revision - [int]$installed.Revision)
    $state = 'eligible'
    $relation = 'newer'
    $detail = "$($installed.Version) to $($Release.version)"
    # One rule on both platforms: offered only when the version is newer and the revision is higher.
    if ($order -eq 0 -and $revision -eq 0) { $state = 'current'; $relation = 'current'; $detail = "already on $($installed.Version)" }
    elseif ($order -lt 0) {
        $state = 'refused'; $relation = 'older'
        $detail = "has $($installed.Version) (revision $($installed.Revision)), and $($Release.version) (revision $($Release.revision)) would be a downgrade. Only rollback returns to an earlier version"
    } elseif ($revision -lt 0) {
        $state = 'refused'; $relation = 'older'
        $detail = "has $($installed.Version) (revision $($installed.Revision)), and $($Release.version) is not newer: its manager revision $($Release.revision) is not above the installed $($installed.Revision). Only rollback returns to an earlier release"
    } elseif ($order -le 0 -or $revision -le 0) {
        $state = 'refused'; $relation = 'inconsistent'
        $detail = "has $($installed.Version) (revision $($installed.Revision)), and $($Release.version) (revision $($Release.revision)) is not newer in both version and revision, so it is not offered"
    } else {
        try {
            $schema = Get-UpdateSettingsSchema $Root
            if ($Release.config_schema -lt $schema) {
                $state = 'refused'
                $detail = "its settings use schema $schema, newer than $($Release.version) understands"
            }
        } catch { $state = 'refused'; $detail = 'its settings cannot be read' }
    }
    return [pscustomobject]@{State=$state; Relation=$relation; Installed=$installed; Detail=$detail}
}

function New-UpdateResult([string]$Name,[string]$Outcome,[string]$Detail) {
    return [pscustomobject]@{Name=$Name; Outcome=$Outcome; Detail=$Detail}
}

# Holds the manager lock and the console lock of one server. Watchers start the server, type into it
# and run its management scripts only while holding one of the two.
function Open-UpdateServerLocks([string]$Root) {
    $held = @()
    foreach ($name in @('manager.lock','console.lock')) {
        $stream = $null
        for ($attempt = 1; -not $stream -and $attempt -le 10; $attempt++) {
            try { $stream = [IO.File]::Open((Join-Path $Root $name),'OpenOrCreate','ReadWrite','None') }
            catch { [Threading.Thread]::Sleep(300) }
        }
        if (-not $stream) {
            foreach ($open in $held) { $open.Dispose() }
            return
        }
        $held += $stream
    }
    return [pscustomobject]@{Streams=$held}
}

function Close-UpdateServerLocks($Locks) {
    foreach ($stream in $Locks.Streams) { $stream.Dispose() }
}

# Something that keeps a file open without sharing it would stop the change half way, so it is looked for first.
function Get-UpdateLockedFile([string]$Root,[string[]]$Paths) {
    foreach ($path in $Paths) {
        $live = Join-Path $Root $path
        if (-not [IO.File]::Exists($live)) { continue }
        try { Invoke-UpdateRetry { [IO.File]::Open($live,'Open','ReadWrite','Read, Delete').Dispose() } }
        catch { return $path }
    }
}

# Performs one journaled change: Plan holds the files in the order they are applied, each with its new bytes,
# or none for a file that is to be removed. Check runs on the changed files before the commit.
function Invoke-UpdateChange([string]$Root,[string]$Kind,$From,$To,[object[]]$Plan,[scriptblock]$Check) {
    $work = Get-UpdateWorkFolder $Root
    $null = [IO.Directory]::CreateDirectory($work)
    foreach ($name in @('incoming','saving')) { Remove-UpdateItem (Join-Path $work $name) }
    $files = @()
    foreach ($entry in $Plan) {
        Assert-UpdateJournalPath $entry.Path
        $live = Join-Path $Root $entry.Path
        $existed = [IO.File]::Exists($live)
        if ($existed) {
            $saved = Join-Path (Join-Path $work 'saving') $entry.Path
            Set-UpdateContent $saved ([IO.File]::ReadAllBytes($live))
        }
        if ($null -ne $entry.Bytes) { Set-UpdateContent (Join-Path (Join-Path $work 'incoming') $entry.Path) $entry.Bytes }
        $files += [ordered]@{path=$entry.Path; existed=$existed}
    }
    $null = [IO.Directory]::CreateDirectory((Join-Path $work 'saving'))
    $journal = [ordered]@{format=1; kind=$Kind; phase='applying'; from=$From; to=$To; files=$files}
    Write-UpdateJson (Get-UpdateJournalFile $Root) $journal
    Set-UpdateGeneration $Root
    Invoke-UpdateCheckpoint 'journal'
    try {
        foreach ($entry in $Plan) {
            $live = Join-Path $Root $entry.Path
            if ($null -eq $entry.Bytes) { if ([IO.File]::Exists($live)) { Remove-UpdateItem $live } }
            else {
                $staged = Join-Path (Join-Path $work 'incoming') $entry.Path
                Invoke-UpdateRetry {
                    if ([IO.File]::Exists($live)) { [IO.File]::Replace($staged,$live,[NullString]::Value) }
                    else {
                        $null = [IO.Directory]::CreateDirectory((Split-Path $live))
                        [IO.File]::Move($staged,$live)
                    }
                }
            }
            Invoke-UpdateCheckpoint "applied:$($entry.Path)"
        }
        if ($Check) { & $Check }
        Invoke-UpdateCheckpoint 'healthy'
    } catch {
        $cause = $_.Exception.Message
        try { $null = Resolve-UpdateJournal $Root }
        catch { throw "$cause The previous files could not all be put back yet: $($_.Exception.Message) This is finished automatically the next time this server's manager or the Update Center runs." }
        throw "$cause The previous files are back."
    }
    # What a migration left, so that a rollback can tell whether the settings were edited since.
    if ($Kind -ceq 'update' -and @($Plan | Where-Object { $_.Path -ceq 'server-config.json' }).Count) {
        $journal.settings = Get-UpdateFileHash (Join-Path $Root 'server-config.json')
    }
    $journal.phase = 'committed'
    Write-UpdateJson (Get-UpdateJournalFile $Root) $journal
    Invoke-UpdateCheckpoint 'committed'
    try { $null = Resolve-UpdateJournal $Root }
    catch { Write-Warning "The change is in place. Tidying up will be finished later: $($_.Exception.Message)" }
}

# With Preflight, everything that could leave this server unchanged is looked at and nothing is changed: a server
# is stopped for a release that needs a restart only once this answers ready. Expected is that answer's
# health report of the new scripts, which is not asked for twice.
function Update-OneServer($Server,$Release,[string]$Tree,[int]$WipeMinutes,[switch]$Preflight,$Expected) {
    $root = $Server.Root
    $name = $Server.Name
    $asset = $Release.assets.windows
    try {
        foreach ($path in @($root,(Join-Path $root 'management'),(Join-Path $root 'management\windows'))) { Assert-Private $path }
    } catch { return (New-UpdateResult $name 'skipped' "its folder is not private to this account: $($_.Exception.Message)") }
    # The slow look at the new scripts happens before any lock is taken.
    $expected = $Expected
    if (-not $expected) {
        try {
            $expected = Invoke-UpdateHealth $Tree $root
            Require ($expected.version -ceq $Release.version -and $expected.revision -eq $Release.revision) "The archive holds $($expected.version) revision $($expected.revision), not what the signed index says."
        } catch { return (New-UpdateResult $name 'failed' "$($_.Exception.Message) Nothing was changed.") }
    }
    $locks = Open-UpdateServerLocks $root
    if (-not $locks) { return (New-UpdateResult $name 'skipped' 'other maintenance is running for it. Try again when that has finished') }
    try {
        try { $null = Resolve-UpdateJournal $root }
        catch { return (New-UpdateResult $name 'failed' "an earlier interrupted update could not be undone yet: $($_.Exception.Message)") }
        $busy = Get-UpdateBusyReason $root $WipeMinutes
        if ($busy) { return (New-UpdateResult $name 'skipped' $busy) }
        $verdict = Get-UpdateVerdict $root $Release
        if ($verdict.State -ne 'eligible') { return (New-UpdateResult $name $(if ($verdict.State -eq 'current') { 'current' } else { 'skipped' }) $verdict.Detail) }
        if ($asset.restart_required -and -not $Preflight -and (Test-UpdateServerRunning $root)) {
            return (New-UpdateResult $name 'skipped' 'this release needs a restart and the server is running')
        }
        $schema = Get-UpdateSettingsSchema $root
        $migrate = $Release.config_schema -gt $schema
        if ($migrate -and $Release.config_schema -gt $ConfigSchema -and -not [IO.File]::Exists((Join-Path $Tree 'windows\Migrate.ps1'))) {
            return (New-UpdateResult $name 'skipped' "$($Release.version) uses settings schema $($Release.config_schema) but ships no migration for it")
        }
        $migrate = $migrate -and [IO.File]::Exists((Join-Path $Tree 'windows\Migrate.ps1'))
        $plan = @()
        foreach ($path in @(Get-UpdateTreeFiles $Tree)) {
            $bytes = [IO.File]::ReadAllBytes((Join-Path $Tree $path.Substring(11).Replace('/','\')))
            $live = Join-Path $root $path
            # The manager is always first: the new one knows how to undo the rest after a kill.
            if ($path -cne 'management/Manage-RustServer.ps1' -and [IO.File]::Exists($live) -and
                [Convert]::ToBase64String([IO.File]::ReadAllBytes($live)) -ceq [Convert]::ToBase64String($bytes)) { continue }
            $plan += [pscustomobject]@{Path=$path; Bytes=$bytes}
        }
        $launchers = @()
        $kept = @()
        foreach ($property in $expected.launchers.PSObject.Properties) {
            $file = $property.Name
            if ($file -cnotmatch '\A[A-Za-z]+\.bat\z') { return (New-UpdateResult $name 'failed' 'the new scripts name an unexpected launcher') }
            $live = Join-Path $root $file
            $bytes = [Text.Encoding]::ASCII.GetBytes([string]$property.Value)
            if ([IO.File]::Exists($live)) {
                $text = [IO.File]::ReadAllText($live)
                if ($text -ceq [string]$property.Value) { continue }
                # A launcher someone rewrote for another purpose stays.
                if (-not $text.Contains('"%~dp0management\Manage-RustServer.ps1"')) { $kept += $file; continue }
            }
            $launchers += [pscustomobject]@{Path=$file; Bytes=$bytes}
        }
        if ($launchers.Count -and (Test-UpdateLauncherOpen $root @($launchers | ForEach-Object Path))) {
            return (New-UpdateResult $name 'skipped' 'this release changes its launchers and one of them is open. Close the server management windows and run update-center install from the installer folder')
        }
        $plan += $launchers
        if ($migrate) {
            $plan += [pscustomobject]@{Path='server-config.json'; Bytes=[IO.File]::ReadAllBytes((Join-Path $root 'server-config.json'))}
        }
        $locked = Get-UpdateLockedFile $root @($plan | ForEach-Object Path)
        if ($locked) { return (New-UpdateResult $name 'skipped' "another program is holding $locked open. Close it and try again") }
        if ($Preflight) { return [pscustomobject]@{Name=$name; Outcome='ready'; Detail=$verdict.Detail; Expected=$expected} }
        $tools = Join-Path $root 'management'
        $check = {
            if ($migrate) {
                $ran = Invoke-UpdateChild (Join-Path $tools 'windows\Migrate.ps1') ('-InstallRoot "' + $root + '"') 30
                Require ($ran.ExitCode -eq 0) "The settings migration failed. $($ran.Errors)"
            }
            $health = Invoke-UpdateHealth $tools $root
            Require ($health.version -ceq $Release.version -and $health.revision -eq $Release.revision) 'The activated scripts do not report the expected version.'
        }
        $from = [ordered]@{version=$verdict.Installed.Version; revision=$verdict.Installed.Revision}
        $to = [ordered]@{version=$Release.version; revision=[int]$Release.revision}
        try { Invoke-UpdateChange $root 'update' $from $to $plan $check }
        catch { return (New-UpdateResult $name 'failed' $_.Exception.Message) }
        $detail = $verdict.Detail
        if ($kept.Count) { $detail += ". Launchers you changed were left alone: $($kept -join ', ')" }
        return (New-UpdateResult $name 'updated' $detail)
    } catch {
        return (New-UpdateResult $name 'failed' $_.Exception.Message)
    } finally { Close-UpdateServerLocks $locks }
}

# Finishes or undoes what an interrupted update left in any server. Called with the update lock held.
function Repair-UpdateServers {
    foreach ($server in @(Get-UpdateServers)) {
        if (-not [IO.File]::Exists((Get-UpdateJournalFile $server.Root))) { continue }
        $locks = Open-UpdateServerLocks $server.Root
        if (-not $locks) { Write-Warning "$($server.Name) has an interrupted update and is busy now. It is recovered the next time."; continue }
        try {
            foreach ($path in @($server.Root,(Get-UpdateWorkFolder $server.Root),(Get-UpdateJournalFile $server.Root))) { Assert-Private $path }
            $outcome = Resolve-UpdateJournal $server.Root
            if ($outcome -eq 'undone') {
                Write-Host "$($server.Name): an interrupted update was undone. The previous scripts are back."
                Add-UpdateHistory 'recovered' "$($server.Name): interrupted change undone"
            } elseif ($outcome -eq 'completed') {
                Write-Host "$($server.Name): an update that had finished was tidied up."
            }
        } catch { Write-Warning "$($server.Name): the interrupted update could not be undone yet: $($_.Exception.Message)" }
        finally { Close-UpdateServerLocks $locks }
    }
}

# Stops or starts one server with its own installed manager, so the save check is the usual one.
function Invoke-UpdateServerManager([string]$Root,[string]$Action) {
    $manager = Join-Path $Root 'management\Manage-RustServer.ps1'
    $shell = (Get-Process -Id $PID).Path
    $policy = @((Get-PolicyArgument).Trim() -split ' ' | Where-Object { $_ })
    $more = @(if ($Action -eq 'stop') { '-UseConsole' })
    & $shell -NoProfile @policy -File $manager $Action -InstallRoot $Root @more | Out-Host
    return ($LASTEXITCODE -eq 0)
}

# ---- Commands

function Get-UpdateRelease($Index,[string]$Version) {
    $release = @($Index.releases | Where-Object { $_.version -ceq $Version })
    Require ($release.Count -eq 1) "Version $Version is not listed in the update index."
    Require (Test-UpdateProperty $release[0].assets 'windows') "Version $Version has no Windows download."
    return $release[0]
}

# Approved is the checksum of the one download for which the administrator scheduled a restart.
function Invoke-UpdateInstall([string]$Version,[string]$File,[switch]$Unattended,[string]$Approved) {
    $trust = Read-UpdateTrust
    $index = Get-UpdateIndex $trust $File
    $settings = Read-UpdateSettings
    if ($File) {
        Require ([IO.File]::Exists($File)) "There is no file $File"
        $hash = Get-UpdateFileHash $File
        $matching = @($index.releases | Where-Object { (Test-UpdateProperty $_.assets 'windows') -and $_.assets.windows.sha256 -ceq $hash -and [IO.FileInfo]::new($File).Length -eq $_.assets.windows.size })
        Require ($matching.Count -eq 1) 'This file does not match the size and checksum of any Windows download in the signed index. It was not opened.'
        $release = $matching[0]
    } else {
        if (-not $Version) {
            $Version = $index.channels.($settings.channel)
            if (-not $Version) { Write-Host "The $($settings.channel) channel has no version at the moment. Nothing to do."; return }
        }
        $release = Get-UpdateRelease $index $Version
    }
    $version = $release.version
    $asset = $release.assets.windows
    if ($Approved) { Require ($asset.sha256 -ceq $Approved) "The download for $version is not the one the restart was approved for. Nothing was changed." }
    if ($Unattended -and $version -cin @("$($settings.held)" -split ' ')) {
        Write-Host "$version was rolled back on this PC, so it is not installed automatically. Install it by hand if you want it again."
        Add-UpdateHistoryOnce 'held' "$version was rolled back on this PC, so it is not installed automatically"
        return
    }
    $servers = @(Get-UpdateServers)
    if (-not $servers.Count) { Write-Host 'No installed servers were found for this Windows account. Nothing to do.'; return }
    $eligible = @()
    $results = @()
    foreach ($server in $servers) {
        $verdict = Get-UpdateVerdict $server.Root $release
        if ($verdict.State -eq 'eligible') { $eligible += $server }
        else { $results += New-UpdateResult $server.Name $(if ($verdict.State -eq 'current') { 'current' } else { 'skipped' }) $verdict.Detail }
    }
    if (-not $eligible.Count) {
        foreach ($result in $results) {
            Write-Host "  $($result.Name): $($result.Detail)"
            if ($Unattended -and $result.Outcome -eq 'skipped') { Add-UpdateHistoryOnce 'skipped' "$($result.Name): $version, $($result.Detail)" }
        }
        Write-Host "No server can or needs to move to $version. Nothing was changed."
        return
    }
    $stop = @()
    if ($asset.restart_required) {
        $running = @($eligible | Where-Object { Test-UpdateServerRunning $_.Root })
        if ($running.Count) {
            Write-Host "Version $version needs the servers to be restarted: $($asset.restart_reason)"
            Write-Host "Running now: $(@($running | ForEach-Object Name) -join ', ')"
            $agreed = [bool]$Approved
            if (-not $Unattended) {
                $agreed = "$(Read-Host "Type RESTART to save, stop, update and start them again, or press Enter to leave them for later")" -ceq 'RESTART'
            }
            if ($agreed) { $stop = $running }
            else {
                foreach ($server in $running) { $results += New-UpdateResult $server.Name 'skipped' 'it is running and this release needs a restart. Nothing was stopped. Run the update again while it is stopped' }
                $eligible = @($eligible | Where-Object { $_.Name -notin @($running | ForEach-Object Name) })
            }
        }
    }
    if ($eligible.Count) {
        if (-not $Unattended) {
            Write-Host "Version $version for: $(@($eligible | ForEach-Object Name) -join ', ')"
            if (-not $asset.restart_required) { Write-Host 'Game servers keep running. Worlds, settings, plugins and backups are not touched.' }
            Write-Host 'The current management scripts are kept, and rollback returns to them.'
            Require ("$(Read-Host "Type UPDATE $version")" -ceq "UPDATE $version") 'Cancelled.'
        }
        Assert-UpdateZipSupport
        $state = Initialize-UpdateState
        $staging = Join-Path $state 'staging'
        $null = [IO.Directory]::CreateDirectory($staging)
        foreach ($left in @(Get-ChildItem -LiteralPath $staging -Force | Where-Object { $_.PSIsContainer -or ($_.Name -notlike "$($asset.sha256).zip*") })) { Remove-UpdateItem $left.FullName }
        $archive = Join-Path $staging "$($asset.sha256).zip"
        $have = if ([IO.File]::Exists("$archive.partial")) { [IO.FileInfo]::new("$archive.partial").Length } else { 0 }
        Require ((Get-UpdateFreeBytes $state) -gt ($asset.size - $have) + 256MB) 'There is not enough free disk space for this update. Free some space and try again. Nothing was changed.'
        if ($File) {
            [IO.File]::Copy($File,"$archive.partial",$true)
            if ((Get-UpdateFileHash "$archive.partial") -cne $asset.sha256) { Remove-UpdateItem "$archive.partial"; throw 'The file changed while it was being copied. Nothing was changed.' }
            if ([IO.File]::Exists($archive)) { Remove-UpdateItem $archive }
            [IO.File]::Move("$archive.partial",$archive)
            $supplier = 'a local file'
        } else {
            Write-Host "Downloading $version ($([Math]::Ceiling($asset.size / 1MB)) MiB)..."
            $supplier = [string](Save-UpdateDownload $asset $archive)
        }
        Add-UpdateHistory 'download' "$version archive came from $supplier"
        $tree = Join-Path $staging ('x-' + [guid]::NewGuid().ToString('N').Substring(0,8))
        New-PrivateRoot $tree
        try {
            Expand-UpdateArchive $archive $version $tree
            foreach ($server in $eligible) {
                $restart = $server.Name -in @($stop | ForEach-Object Name)
                $wipeMinutes = if ($Unattended) { 60 } else { 10 }
                $ready = $null
                if ($restart) {
                    # Nothing is stopped for an update that would then be skipped or refused.
                    $ready = Update-OneServer $server $release $tree $wipeMinutes -Preflight
                    if ($ready.Outcome -ne 'ready') { $results += $ready; continue }
                    Write-Host "$($server.Name): saving and stopping..."
                    if (-not (Invoke-UpdateServerManager $server.Root 'stop') -or (Test-UpdateServerRunning $server.Root)) {
                        $results += New-UpdateResult $server.Name 'skipped' 'a save-checked stop was not confirmed, so it was left as it is'
                        continue
                    }
                    $result = Update-OneServer $server $release $tree $wipeMinutes -Expected $ready.Expected
                } else { $result = Update-OneServer $server $release $tree $wipeMinutes }
                if ($restart) {
                    if (Invoke-UpdateServerManager $server.Root 'start') {
                        if ($result.Outcome -eq 'updated') { $result.Outcome = 'restarted' }
                        else {
                            # Something changed while it stopped. Say that it was restarted for nothing.
                            $result.Outcome = $(if ($result.Outcome -eq 'failed') { 'failed-restarted' } else { 'restarted-unchanged' })
                            $result.Detail += '. The server was stopped for this update and started again without it'
                        }
                    } elseif ($result.Outcome -eq 'updated') {
                        $result.Outcome = 'stopped'
                        $result.Detail += '. The server did not start again. Start it from its manager and check it'
                    } else {
                        $result.Outcome = 'failed-stopped'
                        $result.Detail += '. The server was stopped for this update and did not start again. Start it from its manager and check it'
                    }
                }
                $results += $result
            }
            if (@($results | Where-Object Outcome -in 'updated','restarted','stopped').Count) {
                Save-UpdateTrust $tree $release.revision
                Update-UpdateRunner $tree
                if (-not $Unattended) {
                    $settings = Read-UpdateSettings
                    $held = @("$($settings.held)" -split ' ' | Where-Object { $_ -and $_ -cne $version }) -join ' '
                    if ($held -cne $settings.held) { $settings.held = $held; Save-UpdateSettings $settings }
                }
            }
        } finally {
            try { Remove-UpdateItem $tree } catch {}
        }
        try { Remove-UpdateItem $archive } catch {}
    }
    foreach ($result in $results) {
        $label = @{updated='updated'; restarted='updated'; stopped='updated, but the server is STOPPED'; current='up to date'
            skipped='left unchanged'; failed='FAILED'; 'failed-stopped'='FAILED, and the server is STOPPED'
            'restarted-unchanged'='restarted, but NOT updated'; 'failed-restarted'='FAILED, and the server was restarted'}[$result.Outcome]
        Write-Host "  $($result.Name): $label. $($result.Detail)"
        if ($result.Outcome -notin @('current','skipped') -or ($result.Outcome -eq 'skipped' -and -not $Unattended)) { Add-UpdateHistory $result.Outcome "$($result.Name): $version, $($result.Detail)" }
        elseif ($result.Outcome -eq 'skipped') { Add-UpdateHistoryOnce 'skipped' "$($result.Name): $version, $($result.Detail)" }
        $notice = @{updated='manager-update-done'; restarted='manager-update-restarted'; failed='manager-update-failed'
            stopped='manager-update-stopped'; 'failed-stopped'='manager-update-failed-stopped'
            'restarted-unchanged'='manager-update-restarted-unchanged'; 'failed-restarted'='manager-update-restarted-unchanged'}[[string]$result.Outcome]
        # A server left stopped is announced whether or not update notices are on.
        if ($Unattended -and $notice -and ($settings.notifications -or $result.Outcome -like '*stopped')) {
            Send-Notice (Join-Path (Get-UpdateServerBase) $result.Name) $notice
        }
    }
    if (@($results | Where-Object Outcome -in 'updated','restarted','stopped').Count) { Write-Host 'Close and reopen any open server menu to use the new version.' }
}

function Invoke-UpdateRollback {
    $candidates = @()
    foreach ($server in @(Get-UpdateServers)) {
        $file = Join-Path (Get-UpdateWorkFolder $server.Root) 'previous.json'
        if (-not [IO.File]::Exists($file)) { continue }
        $record = Read-UpdateJson $file
        $installed = Get-UpdateCodeInfo (Join-Path $server.Root 'management')
        if (-not $installed -or $installed.Version -cne [string]$record.to.version -or $installed.Revision -ne $record.to.revision) {
            Write-Host "  $($server.Name): its scripts were changed after the last update, so it is not rolled back."
            continue
        }
        Write-Host "  $($server.Name): $($record.to.version) back to $($record.from.version)"
        $candidates += $server
    }
    if (-not $candidates.Count) { Write-Host 'No server has an update to roll back.'; return }
    Write-Host 'Only management scripts and launchers go back. Worlds and player data are never restored by this. Game servers keep running.'
    Require ("$(Read-Host 'Type ROLLBACK to continue')" -ceq 'ROLLBACK') 'Cancelled.'
    # An approval given before this decision must not bring the version back later.
    if ([IO.File]::Exists((Get-UpdateRestartFile))) {
        try { Remove-UpdateRestartSchedule } catch { Remove-UpdateItem (Get-UpdateRestartFile) }
        Add-UpdateHistory 'restart-schedule' 'cancelled by rollback'
        Write-Host 'The scheduled update with a restart was cancelled.'
    }
    $agreed = @{}
    $going = @()
    # Versions this run put on hold, and whether a rollback from them went through.
    $holding = @{}
    foreach ($server in $candidates) {
        $record = Read-UpdateJson (Join-Path (Get-UpdateWorkFolder $server.Root) 'previous.json')
        if (@($record.files | Where-Object { $_.path -ceq 'server-config.json' }).Count) {
            $now = Get-UpdateFileHash (Join-Path $server.Root 'server-config.json')
            if (-not (Test-UpdateProperty $record 'settings') -or $now -cne [string]$record.settings) {
                Write-Host "$($server.Name): its settings were changed after the update. Rolling back replaces them with the settings from before the update, and those changes are lost."
                if ("$(Read-Host "Type REPLACE SETTINGS $($server.Name) to roll it back, or press Enter to leave it as it is")" -cne "REPLACE SETTINGS $($server.Name)") {
                    Write-Host "  $($server.Name): left unchanged."
                    continue
                }
                $agreed[$server.Name] = $now
            }
        }
        $going += $server
    }
    foreach ($server in $going) {
        $root = $server.Root
        $locks = Open-UpdateServerLocks $root
        if (-not $locks) { Write-Host "  $($server.Name): left unchanged. Other maintenance is running for it."; continue }
        try {
            $null = Resolve-UpdateJournal $root
            $work = Get-UpdateWorkFolder $root
            $file = Join-Path $work 'previous.json'
            if (-not [IO.File]::Exists($file)) { Write-Host "  $($server.Name): nothing to roll back."; continue }
            $record = Read-UpdateJson $file
            $busy = Get-UpdateBusyReason $root
            if ($busy) { Write-Host "  $($server.Name): left unchanged, $busy."; continue }
            if (@($record.files | Where-Object { $_.path -ceq 'server-config.json' }).Count) {
                $now = Get-UpdateFileHash (Join-Path $root 'server-config.json')
                $known = @($agreed[$server.Name]) + @(if (Test-UpdateProperty $record 'settings') { [string]$record.settings })
                if ($now -cnotin $known) { Write-Host "  $($server.Name): left unchanged. Its settings changed just now. Run rollback again."; continue }
            }
            # Last applied first, so the manager that can undo a kill is the last file to go back.
            # Signing keys do not go back: a key revoked by the newer release stays revoked.
            $entries = @(@($record.files) | Where-Object { $_.path -cne 'management/windows/update-trust.json' })
            [Array]::Reverse($entries)
            $plan = @()
            foreach ($entry in $entries) {
                Assert-UpdateJournalPath ([string]$entry.path)
                $bytes = $null
                if ($entry.existed) {
                    $saved = Join-Path (Join-Path $work 'previous') $entry.path
                    Require ([IO.File]::Exists($saved)) "the kept copy of $($entry.path) is missing."
                    $bytes = [IO.File]::ReadAllBytes($saved)
                    if ($entry.path -like '*.ps1') {
                        $tokens = $null; $errors = $null
                        $null = [Management.Automation.Language.Parser]::ParseFile($saved,[ref]$tokens,[ref]$errors)
                        Require (-not @($errors).Count) "the kept copy of $($entry.path) is damaged."
                    }
                }
                $plan += [pscustomobject]@{Path=[string]$entry.path; Bytes=$bytes}
            }
            $names = @($plan | Where-Object { $_.Path -like '*.bat' } | ForEach-Object Path)
            if ($names.Count -and (Test-UpdateLauncherOpen $root $names)) { Write-Host "  $($server.Name): left unchanged. Close its open management windows and try again."; continue }
            $locked = Get-UpdateLockedFile $root @($plan | ForEach-Object Path)
            if ($locked) { Write-Host "  $($server.Name): left unchanged. Another program is holding $locked open."; continue }
            $check = {
                $back = Get-UpdateCodeInfo (Join-Path $root 'management')
                Require ($back -and $back.Version -ceq [string]$record.from.version -and $back.Revision -eq $record.from.revision) 'The restored scripts do not report the previous version.'
            }
            # Recorded first: even if this is cut off after its commit, the schedule must not reinstall it.
            # A rollback that does not go through takes the hold off again below.
            $settings = Read-UpdateSettings
            $version = [string]$record.to.version
            if ($version -cnotin @("$($settings.held)" -split ' ')) {
                $settings.held = "$($settings.held) $version".Trim()
                Save-UpdateSettings $settings
                if (-not $holding.ContainsKey($version)) { $holding[$version] = $false }
            }
            Invoke-UpdateChange $root 'rollback' $record.to $record.from $plan $check
            if ($holding.ContainsKey($version)) { $holding[$version] = $true }
            Write-Host "  $($server.Name): back on $($record.from.version)."
            Add-UpdateHistory 'rollback' "$($server.Name): $($record.to.version) back to $($record.from.version)"
        } catch {
            Write-Host "  $($server.Name): FAILED. $($_.Exception.Message)"
            Add-UpdateHistory 'rollback-failed' "$($server.Name): $($_.Exception.Message)"
        } finally { Close-UpdateServerLocks $locks }
    }
    $released = @($holding.Keys | Where-Object { -not $holding[$_] })
    if ($released.Count) {
        $settings = Read-UpdateSettings
        $settings.held = @("$($settings.held)" -split ' ' | Where-Object { $_ -and $_ -cnotin $released }) -join ' '
        Save-UpdateSettings $settings
    }
    Write-Host 'Close and reopen any open server menu.'
}

function Show-UpdateStatus {
    $settings = Read-UpdateSettings
    Write-Host "Channel: $($settings.channel)"
    Write-Host "Scheduled check: $(if ($settings.schedule) { "daily at $($settings.schedule), while you are signed in" } else { 'off' })"
    Write-Host "Automatic installation: $(if ($settings.auto) { 'on' } else { 'off' })"
    Write-Host "Notifications: $(if ($settings.notifications) { 'on' } else { 'off' })"
    $servers = @(Get-UpdateServers)
    if (-not $servers.Count) { Write-Host 'No installed servers were found for this Windows account.' }
    foreach ($server in $servers) {
        $info = Get-UpdateCodeInfo (Join-Path $server.Root 'management')
        $text = if ($info) { "$($info.Version) (revision $($info.Revision))" } else { 'version unknown' }
        if ([IO.File]::Exists((Get-UpdateJournalFile $server.Root))) { $text += ', an interrupted update is waiting to be undone' }
        elseif ([IO.File]::Exists((Join-Path (Get-UpdateWorkFolder $server.Root) 'previous.json'))) { $text += ', rollback available' }
        Write-Host "  $($server.Name): $text"
    }
}

function Show-UpdateCheck {
    $index = Get-UpdateIndex (Read-UpdateTrust) ''
    $settings = Read-UpdateSettings
    $version = $index.channels.($settings.channel)
    if (-not $version) { Write-Host "The $($settings.channel) channel has no version at the moment."; return }
    $release = Get-UpdateRelease $index $version
    Write-Host "The $($settings.channel) channel is at $version."
    $newer = 0
    foreach ($server in @(Get-UpdateServers)) {
        $verdict = Get-UpdateVerdict $server.Root $release
        if ($verdict.State -eq 'eligible') { $newer++; Write-Host "  $($server.Name): update available, $($verdict.Detail)" }
        elseif ($verdict.State -eq 'current') { Write-Host "  $($server.Name): up to date" }
        elseif ($verdict.Installed -and (Compare-UpdateVersion $version $verdict.Installed.Version) -lt 0) { Write-Host "  $($server.Name): has $($verdict.Installed.Version), which is newer. Nothing to do" }
        else { Write-Host "  $($server.Name): $($verdict.Detail)" }
    }
    if ($newer) { Write-Host 'Read the changes with update-center notes, and install with update-center install.' }
}

function Show-UpdateNotes([string]$Version) {
    $index = Get-UpdateIndex (Read-UpdateTrust) ''
    if (-not $Version) {
        $settings = Read-UpdateSettings
        $Version = $index.channels.($settings.channel)
        if (-not $Version) { Write-Host "The $($settings.channel) channel has no version at the moment."; return }
    }
    $release = @($index.releases | Where-Object { $_.version -ceq $Version })
    Require ($release.Count -eq 1) "Version $Version is not listed in the update index."
    Write-Host "Version $Version"
    Write-Host (([string]$release[0].notes) -replace '[\x00-\x08\x0b-\x1f\x7f]','')
    Write-Host "More: $($release[0].notes_url)"
}

function Set-UpdateChannel([string]$Name) {
    $settings = Read-UpdateSettings
    if (-not $Name) {
        Write-Host "Channel: $($settings.channel). Choices: $($UpdateChannels -join ', ')."
        return
    }
    Require ($Name -cin $UpdateChannels) "Choose one of: $($UpdateChannels -join ', ')."
    $settings.channel = $Name
    Save-UpdateSettings $settings
    Add-UpdateHistory 'channel' $Name
    Write-Host "The channel is now $Name."
}

function Set-UpdateSwitch([string]$Name,[string]$Label,[string]$Value) {
    $settings = Read-UpdateSettings
    if (-not $Value) { Write-Host "$Label is $(if ($settings[$Name]) { 'on' } else { 'off' })."; return }
    Require ($Value -cin @('on','off')) "Use on or off."
    if ($Value -eq 'on') {
        Assert-UpdateKeys (Read-UpdateTrust)
        if ($Name -eq 'auto') {
            Write-Host 'At the scheduled time a newer version on your channel is downloaded, verified and installed without asking.'
            Write-Host 'It never stops a game server. A release that needs a restart waits until the server is stopped.'
        } else {
            Write-Host 'At the scheduled time the Update Center looks for a newer version and tells the servers that have notify set up.'
        }
        if (-not $settings.schedule) { Write-Host 'Nothing happens until you also choose a time with update-center schedule HH:MM.' }
    }
    $settings[$Name] = $Value -eq 'on'
    Save-UpdateSettings $settings
    Add-UpdateHistory $Name $Value
    Write-Host "$Label is now $Value."
}

# The scheduled task runs its own copy of the scripts, so it does not depend on any one server folder.
# The task's file is a small fixed script that runs the copy current.txt names.
function Get-UpdateRunnerFolder {
    $runner = Join-Path (Get-UpdateStateRoot) 'runner'
    $pointer = Join-Path $runner 'current.txt'
    if (-not [IO.File]::Exists($pointer)) { return }
    $name = [IO.File]::ReadAllText($pointer).Trim()
    if ($name -cmatch '\A[0-9a-f]{32}\z') { return (Join-Path $runner $name) }
}

function Get-UpdateRunnerScript {
    @'
# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2026 WildCat Studio
# Runs the current copy of the Update Center for its scheduled tasks.
param(
    [Parameter(Position=0)][string]$Action,
    [Parameter(Position=1,ValueFromRemainingArguments=$true)][string[]]$Words
)
$ErrorActionPreference = 'Stop'
$name = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'current.txt')).Trim()
if ($name -cnotmatch '\A[0-9a-f]{32}\z') { throw 'The Update Center copy for scheduled tasks is damaged. Set the schedule again.' }
& (Join-Path (Join-Path $PSScriptRoot $name) 'Manage-RustServer.ps1') $Action @Words
'@
}

# The new copy is complete in its own folder before one rename of current.txt puts it in use. Code older
# than the copy in use never replaces it. Of the two sets of keys, those that came with the newer release
# stay, and they keep the revision they came with (see Get-UpdateTrustRevision).
function Update-UpdateRunner([string]$Tree,[switch]$Create) {
    $runner = Join-Path (Get-UpdateStateRoot) 'runner'
    if (-not $Create -and -not [IO.Directory]::Exists($runner)) { return }
    try {
        $old = Get-UpdateRunnerFolder
        $keys = $Tree
        if ($old) {
            $have = Get-UpdateCodeInfo $old
            $offered = Get-UpdateCodeInfo $Tree
            # Older code would also read its own older keys as current, so the copy stays as it is.
            if ($have -and (-not $offered -or $offered.Revision -lt $have.Revision)) {
                if ($Create) { Write-Host "The scheduled task keeps its copy of the Update Center from $($have.Version), which is newer than these scripts." }
                return
            }
            # Older keys must not come back, and a package without keys must not remove them. A copy
            # without keys has nothing to protect and takes whatever this package brings.
            if ((Test-UpdateTrustKeyed (Join-Path $old 'windows\update-trust.json')) -and
                (-not (Test-UpdateTrustKeyed (Join-Path $Tree 'windows\update-trust.json')) -or
                 (Get-UpdateTrustRevision $Tree) -le (Get-UpdateTrustRevision $old))) { $keys = $old }
        }
        $name = [guid]::NewGuid().ToString('N')
        $stage = Join-Path $runner $name
        foreach ($path in @(Get-UpdateTreeFiles $Tree)) {
            $relative = $path.Substring(11).Replace('/','\')
            if ($relative -eq 'windows\update-trust.json') { continue }
            Set-UpdateContent (Join-Path $stage $relative) ([IO.File]::ReadAllBytes((Join-Path $Tree $relative)))
            Invoke-UpdateCheckpoint "runner:$relative"
        }
        $trust = Join-Path $keys 'windows\update-trust.json'
        if ([IO.File]::Exists($trust)) {
            $revision = Get-UpdateTrustRevision $keys
            if ($null -eq $revision) { $revision = 0 }
            Set-UpdateTrustCopy $stage ([IO.File]::ReadAllBytes($trust)) $revision
            Invoke-UpdateCheckpoint 'runner:windows\update-trust.json'
        }
        Set-UpdateContent (Join-Path $runner 'Manage-RustServer.ps1') ([Text.Encoding]::ASCII.GetBytes((Get-UpdateRunnerScript)))
        Set-UpdateContent (Join-Path $runner 'current.txt') ([Text.Encoding]::ASCII.GetBytes($name))
        # The copy before this one stays, for a run that is still using it.
        $spare = if ($old) { Split-Path $old -Leaf }
        foreach ($folder in @(Get-ChildItem -LiteralPath $runner -Directory -Force)) {
            if ($folder.Name -cmatch '\A[0-9a-f]{32}\z' -and $folder.Name -cnotin @($name,$spare)) {
                try { Remove-UpdateItem $folder.FullName } catch {}
            }
        }
    } catch {
        if ($Create) { throw }
        Write-Warning "The copy that the scheduled Update Center task runs could not be refreshed: $($_.Exception.Message)"
    }
}

function Get-UpdateTaskName {
    return 'WildCat Rust ' + [Security.Principal.WindowsIdentity]::GetCurrent().User.Value + ' update-center'
}

function Set-UpdateSchedule([string]$Value,[string]$Source) {
    $settings = Read-UpdateSettings
    if (-not $Value) {
        Write-Host $(if ($settings.schedule) { "The Update Center checks daily at $($settings.schedule)." } else { 'The Update Center has no schedule.' })
        return
    }
    Require ($Value -ceq 'off' -or $Value -cmatch '\A([01][0-9]|2[0-3]):[0-5][0-9]\z') 'Use update-center schedule HH:MM, or update-center schedule off.'
    $name = Get-UpdateTaskName
    $manager = Join-Path (Get-UpdateStateRoot) 'runner\Manage-RustServer.ps1'
    $tail = '-File "' + $manager + '" update-center run'
    $existing = @(Get-ScheduledTask | Where-Object { $_.TaskName -eq $name })
    if ($existing.Count) {
        Require ($existing.Count -eq 1 -and @($existing[0].Actions).Count -eq 1 -and
            @($existing[0].Actions)[0].Execute -in @(Get-KnownTaskPrograms) -and @($existing[0].Actions)[0].Arguments -cin @(Get-KnownTaskArguments $tail)) 'A different task already uses that name. Review it in Task Scheduler.'
        Unregister-ScheduledTask -InputObject $existing[0] -Confirm:$false
    }
    if ($Value -ceq 'off') {
        $settings.schedule = ''
        Save-UpdateSettings $settings
        Add-UpdateHistory 'schedule' 'off'
        Write-Host 'The Update Center schedule is off.'
        return
    }
    Require ($manager -notmatch '["\r\n%]') 'The account folder name contains characters a scheduled task cannot use.'
    $null = Initialize-UpdateState
    Update-UpdateRunner $Source -Create
    Show-TaskPolicyNotice
    $trigger = New-ScheduledTaskTrigger -Daily -At $Value
    $principal = New-ScheduledTaskPrincipal -UserId (Get-UpdateAccountName) -LogonType Interactive -RunLevel Limited
    $action = New-ScheduledTaskAction -Execute (Get-Process -Id $PID).Path -Argument ('-NoProfile -NonInteractive ' + (Get-PolicyArgument) + $tail)
    $limits = New-ScheduledTaskSettingsSet -MultipleInstances IgnoreNew -ExecutionTimeLimit ([TimeSpan]::FromHours(2))
    Register-ScheduledTask -TaskName $name -Action $action -Principal $principal -Trigger $trigger -Settings $limits | Out-Null
    $settings.schedule = $Value
    Save-UpdateSettings $settings
    Add-UpdateHistory 'schedule' $Value
    Write-Host "The Update Center checks daily at $Value while you are signed in."
    if (-not $settings.auto -and -not $settings.notifications) { Write-Host 'It contacts nothing until you also turn on update-center notifications or update-center auto.' }
}

function Get-UpdateRestartFile { return Join-Path (Get-UpdateStateRoot) 'scheduled-restart.json' }

function Remove-UpdateRestartSchedule {
    $name = (Get-UpdateTaskName) + '-restart'
    $tail = '-File "' + (Join-Path (Get-UpdateStateRoot) 'runner\Manage-RustServer.ps1') + '" update-center run-restart'
    foreach ($task in @(Get-ScheduledTask | Where-Object { $_.TaskName -eq $name })) {
        Require (@($task.Actions).Count -eq 1 -and @($task.Actions)[0].Execute -in @(Get-KnownTaskPrograms) -and
            @($task.Actions)[0].Arguments -cin @(Get-KnownTaskArguments $tail)) 'A different task already uses that name. Review it in Task Scheduler.'
        Unregister-ScheduledTask -InputObject $task -Confirm:$false
    }
    Remove-UpdateItem (Get-UpdateRestartFile)
}

# One approved run, at one time, for one signed download. Nothing else unattended may stop a server.
function Set-UpdateRestartSchedule([string]$Version,[string]$Time,[string]$Source) {
    if ($Version -ceq 'off' -and -not $Time) {
        Remove-UpdateRestartSchedule
        Add-UpdateHistory 'restart-schedule' 'cancelled'
        Write-Host 'No update with a restart is scheduled.'
        return
    }
    if (-not $Version) {
        $file = Get-UpdateRestartFile
        if ([IO.File]::Exists($file)) {
            $plan = Read-UpdateJson $file
            Write-Host "Version $($plan.version) is approved to restart servers at $(([datetime]::new([long]$plan.at,[DateTimeKind]::Utc)).ToLocalTime().ToString('yyyy-MM-dd HH:mm')). Cancel with update-center schedule-restart off."
        } else { Write-Host 'No update with a restart is scheduled.' }
        return
    }
    Require ($Time -cmatch '\A([01][0-9]|2[0-3]):[0-5][0-9]\z') 'Use update-center schedule-restart VERSION HH:MM, or update-center schedule-restart off.'
    $release = Get-UpdateRelease (Get-UpdateIndex (Read-UpdateTrust) '') $Version
    $asset = $release.assets.windows
    Require $asset.restart_required "Version $Version needs no restart. Use update-center install $Version."
    $now = (Get-UpdateNow).ToLocalTime()
    $at = [datetime]::ParseExact($now.ToString('yyyy-MM-dd') + ' ' + $Time,'yyyy-MM-dd HH:mm',[cultureinfo]::InvariantCulture,[Globalization.DateTimeStyles]'AssumeLocal')
    if ($at -le $now) { $at = $at.AddDays(1) }
    Write-Host "Version $Version needs the servers to be restarted: $($asset.restart_reason)"
    Write-Host "On $($at.ToString('yyyy-MM-dd')) at $Time, once, while you are signed in: each running server is saved, stopped with the usual save check,"
    Write-Host 'updated and started again. A server whose save cannot be confirmed is left running. If the time is missed by more than an hour, nothing happens.'
    $phrase = "RESTART $Version AT $Time"
    Require ("$(Read-Host "Type $phrase")" -ceq $phrase) 'Cancelled.'
    $manager = Join-Path (Get-UpdateStateRoot) 'runner\Manage-RustServer.ps1'
    Require ($manager -notmatch '["\r\n%]') 'The account folder name contains characters a scheduled task cannot use.'
    Remove-UpdateRestartSchedule
    $null = Initialize-UpdateState
    Update-UpdateRunner $Source -Create
    Show-TaskPolicyNotice
    Write-UpdateJson (Get-UpdateRestartFile) ([ordered]@{version=$Version; sha256=$asset.sha256; at=$at.ToUniversalTime().Ticks})
    $trigger = New-ScheduledTaskTrigger -Once -At $at
    $principal = New-ScheduledTaskPrincipal -UserId (Get-UpdateAccountName) -LogonType Interactive -RunLevel Limited
    $action = New-ScheduledTaskAction -Execute (Get-Process -Id $PID).Path -Argument ('-NoProfile -NonInteractive ' + (Get-PolicyArgument) + '-File "' + $manager + '" update-center run-restart')
    $limits = New-ScheduledTaskSettingsSet -MultipleInstances IgnoreNew -ExecutionTimeLimit ([TimeSpan]::FromHours(3))
    try { Register-ScheduledTask -TaskName ((Get-UpdateTaskName) + '-restart') -Action $action -Principal $principal -Trigger $trigger -Settings $limits | Out-Null }
    catch { Remove-UpdateItem (Get-UpdateRestartFile); throw }
    Add-UpdateHistory 'restart-schedule' "$Version at $($at.ToString('yyyy-MM-dd HH:mm'))"
    Write-Host 'Scheduled. Cancel it with update-center schedule-restart off.'
}

# An approval whose time passed without its run is used up, so it is not shown or kept as if still pending.
function Clear-UpdateMissedRestart {
    $file = Get-UpdateRestartFile
    if (-not [IO.File]::Exists($file)) { return }
    try {
        $plan = Read-UpdateJson $file
        if (((Get-UpdateNow) - [datetime]::new([long]$plan.at,[DateTimeKind]::Utc)).TotalMinutes -le 60) { return }
        try { Remove-UpdateRestartSchedule }
        catch {
            # The approval is used up even where its task cannot be removed, so this is not said on every command.
            Remove-UpdateItem $file
            Write-Warning "The scheduled task of the expired approval was left in place: $($_.Exception.Message)"
        }
        Add-UpdateHistory 'restart-schedule' "$($plan.version): the approved time passed without the run. The approval expired and nothing was stopped"
        Write-Host "The approved restart for $($plan.version) did not run at its time and has expired. Nothing was stopped or changed."
    } catch { Write-Warning "An approved restart that did not run could not be cleared: $($_.Exception.Message)" }
}

function Invoke-UpdateApprovedRestart {
    Assert-TaskPolicy
    $file = Get-UpdateRestartFile
    if (-not [IO.File]::Exists($file)) { Write-Host 'No update with a restart is scheduled.'; return }
    $plan = Read-UpdateJson $file
    # Used up before anything happens, so no later run can stop a server with it.
    Remove-UpdateRestartSchedule
    $late = ((Get-UpdateNow) - [datetime]::new([long]$plan.at,[DateTimeKind]::Utc)).TotalMinutes
    if ($late -lt -5 -or $late -gt 60) {
        Add-UpdateHistory 'restart-schedule' "$($plan.version): the approved time had passed or not come yet. Nothing was stopped"
        Write-Host 'The approved time for this restart has passed or has not come. Nothing was stopped or changed.'
        return
    }
    try { Invoke-UpdateInstall ([string]$plan.version) '' -Unattended -Approved ([string]$plan.sha256) }
    catch {
        Add-UpdateHistory 'restart-schedule' "$($plan.version): $($_.Exception.Message)"
        throw
    }
}

# The scheduled run. Without notifications or automatic installation it does not contact anything.
function Invoke-UpdateScheduledRun {
    Assert-TaskPolicy
    $settings = Read-UpdateSettings
    if (-not $settings.auto -and -not $settings.notifications) { Write-Host 'Notifications and automatic installation are off. Nothing to do.'; return }
    try {
        if ($settings.notifications) {
            $index = Get-UpdateIndex (Read-UpdateTrust) ''
            $version = $index.channels.($settings.channel)
            if ($version -and $version -cne $settings.notified) {
                $release = Get-UpdateRelease $index $version
                $waiting = @(Get-UpdateServers | Where-Object { (Get-UpdateVerdict $_.Root $release).State -eq 'eligible' })
                if ($waiting.Count) {
                    foreach ($server in $waiting) { Send-Notice $server.Root 'manager-update' }
                    $settings = Read-UpdateSettings
                    $settings.notified = $version
                    Save-UpdateSettings $settings
                    Add-UpdateHistory 'available' $version
                }
            }
        }
        if ($settings.auto) { Invoke-UpdateInstall '' '' -Unattended }
    } catch {
        Add-UpdateHistory 'check-failed' $_.Exception.Message
        throw
    }
}

function Show-UpdateDiagnosis {
    $state = Get-UpdateStateRoot
    Write-Host "State folder: $state"
    try {
        $trust = Read-UpdateTrust
        if (@($trust.Keys).Count) { Write-Host "Trusted keys: $(@($trust.Keys | ForEach-Object id) -join ', ')" }
        else { Write-Host 'Trusted keys: none. This build verifies and installs no updates.' }
    } catch { Write-Host "Trust file: $($_.Exception.Message)" }
    try {
        $settings = Read-UpdateSettings
        $listed = @(if ($settings.source) { [string]$settings.source })
        foreach ($url in @($trust.Sources)) { if ($url -cnotin $listed) { $listed += [string]$url } }
        Write-Host 'Index sources, in the order they are tried:'
        $number = 0
        foreach ($url in $listed) { $number++; Write-Host "  $number. $url" }
        Write-Host "Highest index number seen: $($settings.sequence)"
    } catch { Write-Host $_.Exception.Message }
    if ([IO.Directory]::Exists($state)) { Write-Host "Free disk: $([Math]::Floor((Get-UpdateFreeBytes $state) / 1MB)) MiB" }
    $name = Get-UpdateTaskName
    try {
        $task = @(Get-ScheduledTask -ErrorAction Stop | Where-Object { $_.TaskName -eq $name })
        Write-Host "Scheduled task: $(if ($task.Count) { $task[0].State } else { 'none' })"
    } catch { Write-Host 'Scheduled task: could not be read' }
    Show-UpdateStatus
}

function Show-UpdateHistory {
    $file = Join-Path (Get-UpdateStateRoot) 'history.log'
    if (-not [IO.File]::Exists($file)) { Write-Host 'No Update Center history yet.'; return }
    [IO.File]::ReadAllLines($file) | Select-Object -Last 50 | ForEach-Object { Write-Host $_ }
}

function Invoke-UpdateCenterCommand([string[]]$Words,[string]$Source) {
    $usage = 'Use update-center check, status, notes [VERSION], install [VERSION], from FILE.zip, channel [NAME], schedule [HH:MM|off], schedule-restart [VERSION HH:MM|off], auto [on|off], notifications [on|off], rollback, history or diagnose.'
    $word = [string]$Words[0]
    $value = if ($Words.Count -gt 1) { [string]$Words[1] } else { '' }
    $time = if ($Words.Count -gt 2) { [string]$Words[2] } else { '' }
    Require ($Words.Count -le $(if ($word -eq 'schedule-restart') { 3 } else { 2 })) $usage
    if ($value) { Require ($word -in @('notes','install','from','channel','schedule','schedule-restart','auto','notifications')) $usage }
    $held = Open-UpdateLock
    try {
        Repair-UpdateServers
        Sync-UpdateServerInstalls
        # The approved run itself says why it does nothing when it comes late.
        if ($word -cne 'run-restart') { Clear-UpdateMissedRestart }
        switch ($word) {
            'check' { Show-UpdateCheck }
            'status' { Show-UpdateStatus }
            'notes' { Show-UpdateNotes $value }
            'install' { Invoke-UpdateInstall $value '' }
            'from' {
                Require ([bool]$value) 'Name the archive: update-center from FILE.zip'
                Invoke-UpdateInstall '' ($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($value))
            }
            'channel' { Set-UpdateChannel $value }
            'schedule' { Set-UpdateSchedule $value $Source }
            'schedule-restart' { Set-UpdateRestartSchedule $value $time $Source }
            'run-restart' { Invoke-UpdateApprovedRestart }
            'auto' { Set-UpdateSwitch 'auto' 'Automatic installation' $value }
            'notifications' { Set-UpdateSwitch 'notifications' 'Update notifications' $value }
            'rollback' { Invoke-UpdateRollback }
            'history' { Show-UpdateHistory }
            'diagnose' { Show-UpdateDiagnosis }
            'run' { Invoke-UpdateScheduledRun }
            default { throw $usage }
        }
    } finally { $held.Dispose() }
}

function Show-UpdateCenterMenu([string]$Source) {
    $items = @(
        @('check','Look for a newer version on your channel'),
        @('notes','Read what changed'),
        @('install','Download, verify and install the newer version for every server'),
        @('from','Install from a .zip file you already have, with its signed index beside it'),
        @('status','Versions of your servers and the current choices'),
        @('channel','Choose stable, recommended, beta or alpha'),
        @('schedule','Check daily at a time you choose, or off'),
        @('schedule-restart','Plan the one time a release that needs a restart may restart your servers'),
        @('notifications','Be told when a newer version appears'),
        @('auto','Install newer versions at the scheduled time'),
        @('rollback','Return to the scripts from before the last update'),
        @('history','What the Update Center did'),
        @('diagnose','Details for troubleshooting'))
    while ($true) {
        Write-Host ''
        Write-Host 'Update Center: updates this installer''s management scripts. The Rust game is updated with update.'
        Write-Host 'New here? Choose 1. Nothing is installed until you type the confirmation it asks for.'
        for ($i = 0; $i -lt $items.Count; $i++) { Write-Host ('  [{0,2}] {1,-17}{2}' -f ($i+1),$items[$i][0],$items[$i][1]) }
        $pick = "$(Read-Host 'Number, or Enter to return')".Trim()
        if ($pick -notmatch '\A[1-9][0-9]?\z' -or [int]$pick -gt $items.Count) { return }
        $words = @($items[[int]$pick - 1][0])
        $more = switch ($words[0]) {
            'channel' { "$(Read-Host 'Channel (stable, recommended, beta, alpha), or Enter to see it')".Trim() }
            'schedule' { "$(Read-Host 'Time as HH:MM, off, or Enter to see it')".Trim() }
            'notifications' { "$(Read-Host 'on, off, or Enter to see it')".Trim() }
            'auto' { "$(Read-Host 'on, off, or Enter to see it')".Trim() }
            'install' { "$(Read-Host 'Version, or Enter for the newest on your channel')".Trim() }
            'from' { "$(Read-Host 'Full path of the .zip file, or Enter to return')".Trim().Trim('"') }
        }
        if ($words[0] -eq 'schedule-restart') {
            $more = "$(Read-Host 'Version, off, or Enter to see it')".Trim()
            if ($more -and $more -ne 'off') { $words += $more; $more = "$(Read-Host 'Time as HH:MM')".Trim() }
        }
        if ($words[0] -eq 'from' -and -not $more) { continue }
        if ($more) { $words += $more }
        try { Invoke-UpdateCenterCommand $words $Source } catch { Write-Warning $_.Exception.Message }
    }
}

# The entry point of the update-center action.
function Invoke-UpdateCenter([string[]]$Words,[string]$Source,[string]$Root) {
    if ($Words.Count -eq 1 -and $Words[0] -ceq 'health') { Write-UpdateHealth $Source $Root; return }
    Assert-UpdateAccount
    if (-not $Words.Count) { Show-UpdateCenterMenu $Source; return }
    Invoke-UpdateCenterCommand $Words $Source
}

function Assert-UpdateAccount {
    Require ([Environment]::OSVersion.Platform -eq [PlatformID]::Win32NT) 'Requires Windows.'
    $user = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
    Require (-not $user.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) 'Use a regular, non-elevated PowerShell window.'
}
