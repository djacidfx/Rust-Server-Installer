# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2026 WildCat Studio
# Update Center tests. Everything happens in a temporary folder: servers, state, trust and downloads are
# stand-ins, the signing key is made for this run, and no real task, process or server is touched.
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$repo = Split-Path $PSScriptRoot
$work = Join-Path ([IO.Path]::GetTempPath()) ('rsiuc-' + [guid]::NewGuid().ToString('N').Substring(0,8))
$null = [IO.Directory]::CreateDirectory($work)

# The stand-ins, shared with the child processes that are killed part way through an update.
$harness = @'
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
. "__REPO__\windows\Common.ps1"
. "__REPO__\windows\Interface.ps1"
. "__REPO__\windows\Update.ps1"
. "__REPO__\windows\Maintenance.ps1"
. "__REPO__\windows\UpdateCenter.ps1"
$work = '__WORK__'
$base = Join-Path $work 'servers'
$state = Join-Path $work 'state'
$script:web = @{}
$script:requests = [Collections.Generic.List[string]]::new()
$script:cutAfter = -1
$script:ignoreRange = $false
$script:running = @()
$script:cmdLines = @()
$script:free = 100GB
$script:now = [datetime]::UtcNow
$script:answers = $null
$script:managerCalls = [Collections.Generic.List[string]]::new()
$script:processCalls = [Collections.Generic.List[string]]::new()
$script:notices = [Collections.Generic.List[string]]::new()
$script:tasks = @()
$script:realHealth = $false
$script:failActivated = $false
$script:beforeLocks = $null
$script:dieOnStart = $false
$script:failStart = $false
$script:clockNow = 0.0
$script:clockJump = 0.0

function Get-UpdateClock { $script:clockNow }
function Assert-Private($Path) {}
# Off Windows there is no account identity to name the scheduled task after.
if ([Environment]::OSVersion.Platform -ne [PlatformID]::Win32NT) {
    function Get-UpdateTaskName { 'WildCat Rust S-1-5-21-0 update-center' }
    function Get-UpdateAccountName { 'TEST\user' }
}
function New-PrivateRoot([string]$Path) { $null = [IO.Directory]::CreateDirectory($Path) }
function Get-UpdateStateRoot { $state }
function Get-UpdateServerBase { $base }
function Get-UpdateTrustFile { Join-Path $work 'trust.json' }
function Get-UpdateNow { $script:now }
function Get-UpdateFreeBytes([string]$Path) { $script:free }
function Get-UpdateCommandLines { $script:cmdLines }
function Get-CimInstance {
    param($ClassName,$Filter)
    foreach ($path in $script:running) { [pscustomobject]@{ExecutablePath=$path} }
}
function Stop-Process { $script:processCalls.Add('stop') }
function Start-Process { $script:processCalls.Add('start') }
function Invoke-UpdateServerManager([string]$Root,[string]$Action) {
    $script:managerCalls.Add("$Action $(Split-Path $Root -Leaf)")
    if ($Action -eq 'start' -and $script:dieOnStart) { throw 'simulated power loss before the start' }
    if ($Action -eq 'start' -and $script:failStart) { return $false }
    if ($Action -eq 'stop') { $script:running = @($script:running | Where-Object { $_ -ne (Join-Path $Root 'game\RustDedicated.exe') }) }
    return $true
}
function Send-Notice([string]$Root,[string]$Kind) { $script:notices.Add("$Kind $(Split-Path $Root -Leaf)") }
function Read-Host {
    param($Prompt)
    if ($script:answers -and $script:answers.Count) { return $script:answers.Dequeue() }
    if ("$Prompt" -cmatch '\AType (UPDATE [^ ]+)\z') { return $Matches[1] }
    throw "Unexpected question: $Prompt"
}
function Get-ScheduledTask { param($ErrorAction) $script:tasks }
function New-ScheduledTaskTrigger { param([switch]$Daily,[switch]$Once,$At) "$(if ($Once) { 'once' } else { 'daily' }) $At" }
function New-ScheduledTaskPrincipal { param($UserId,$LogonType,$RunLevel) "$LogonType $RunLevel" }
function New-ScheduledTaskAction { param($Execute,$Argument) [pscustomobject]@{Execute=$Execute; Arguments=$Argument} }
function New-ScheduledTaskSettingsSet { param($MultipleInstances,$ExecutionTimeLimit) 'settings' }
function Register-ScheduledTask {
    param($TaskName,$Action,$Principal,$Trigger,$Settings)
    $script:tasks = @($script:tasks) + @([pscustomobject]@{TaskName=$TaskName; Actions=@($Action); Trigger=$Trigger; State='Ready'})
}
function Unregister-ScheduledTask { param($InputObject,[switch]$Confirm) $script:tasks = @($script:tasks | Where-Object { $_.TaskName -ne $InputObject.TaskName }) }

function Open-UpdateHttp([string]$Url,[long]$Offset) {
    $script:requests.Add("$Url $Offset")
    $script:clockNow += $script:clockJump
    if (-not $script:web.ContainsKey($Url)) { return [pscustomobject]@{Status=404; Location=$null; ContentRange=$null; Stream=[IO.MemoryStream]::new()} }
    $item = $script:web[$Url]
    if ($item -is [string]) { return [pscustomobject]@{Status=302; Location=$item; ContentRange=$null; Stream=[IO.MemoryStream]::new()} }
    $from = if ($script:ignoreRange) { 0 } else { [int]$Offset }
    $rest = New-Object byte[] ($item.Length - $from)
    [Array]::Copy($item,$from,$rest,0,$rest.Length)
    $stream = [IO.MemoryStream]::new($rest)
    if ($script:cutAfter -ge 0 -and $Url -like '*.zip') {
        $inner = [IO.MemoryStream]::new($rest,0,$script:cutAfter)
        $script:cutAfter = -1
        $stream = [pscustomobject]@{Inner=$inner}
        $stream | Add-Member ScriptMethod Read { param($Buffer,$At,$Count)
            $read = $this.Inner.Read($Buffer,$At,$Count)
            if ($read -le 0) { throw [IO.IOException]::new('connection reset') }
            $read }
    }
    if ($from -gt 0) { return [pscustomobject]@{Status=206; Location=$null; ContentRange="bytes $from-$($item.Length-1)/$($item.Length)"; Stream=$stream} }
    return [pscustomobject]@{Status=200; Location=$null; ContentRange=$null; Stream=$stream}
}

# In-process stand-in for the child health check; a few tests switch the real one on.
$realHealthCheck = ${function:Invoke-UpdateHealth}
function Invoke-UpdateHealth([string]$Folder,[string]$Root) {
    if ($script:realHealth) { return (& $realHealthCheck $Folder $Root) }
    if ($script:beforeLocks -and $Folder -ne (Join-Path $Root 'management')) { & $script:beforeLocks $Root }
    if ($script:failActivated -and $Folder -eq (Join-Path $Root 'management')) { throw 'The health check of the new scripts failed. Simulated.' }
    $info = Get-UpdateCodeInfo $Folder
    $launchers = [ordered]@{}
    $common = [IO.File]::ReadAllText((Join-Path $Folder 'windows\Interface.ps1'))
    $mark = if ($common.Contains('# launcher-change')) { "rem changed`r`n" } else { '' }
    foreach ($entry in (Get-LauncherActions).GetEnumerator()) { $launchers[$entry.Key + '.bat'] = (Get-LauncherContent $entry.Value) + $mark }
    return ([ordered]@{version=$info.Version; revision=$info.Revision; schema=1; launchers=$launchers} | ConvertTo-Json -Depth 5 | ConvertFrom-Json)
}
'@
$harness = $harness.Replace('__REPO__',$repo.Replace("'","''")).Replace('__WORK__',$work.Replace("'","''"))
$harnessFile = Join-Path $work 'harness.ps1'
[IO.File]::WriteAllText($harnessFile,$harness)
. $harnessFile

# Some checks need Windows file sharing rules or Windows accounts. Elsewhere they are listed as skipped.
$onWindows = [Environment]::OSVersion.Platform -eq [PlatformID]::Win32NT
$skipped = [Collections.Generic.List[string]]::new()

function Reject([scriptblock]$Check,[string]$Contains = '') {
    try { $null = & $Check } catch {
        Require (-not $Contains -or $_.Exception.Message.Contains($Contains)) "Expected a refusal saying '$Contains', got: $($_.Exception.Message)"
        return
    }
    throw "Expected rejection ($Contains)."
}

# A signing key that exists only during this run.
$key = if ($PSVersionTable.PSVersion.Major -ge 6) { [Security.Cryptography.RSA]::Create(3072) } else { New-Object Security.Cryptography.RSACng 3072 }
$otherKey = if ($PSVersionTable.PSVersion.Major -ge 6) { [Security.Cryptography.RSA]::Create(3072) } else { New-Object Security.Cryptography.RSACng 3072 }
function Get-TrustText($Rsa) {
    $public = $Rsa.ExportParameters($false)
    $hex = [BitConverter]::ToString($public.Modulus).Replace('-','').ToLowerInvariant()
    return '{"format":1,"keys":[{"id":"test","n":"' + $hex + '","e":65537}],"sources":["https://updates.test/v1/update-index.json"]}'
}
$trustText = Get-TrustText $key
$trustFile = Join-Path $work 'trust.json'
[IO.File]::WriteAllText($trustFile,$trustText)
$indexUrl = 'https://updates.test/v1/update-index.json'

function Get-Sha([byte[]]$Bytes) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return [BitConverter]::ToString($sha.ComputeHash($Bytes)).Replace('-','').ToLowerInvariant() } finally { $sha.Dispose() }
}

# Management files as a release or an installed server holds them, with a chosen version and revision.
$utf8 = [Text.UTF8Encoding]::new($false)
function Get-CodeFiles([string]$Version,[int]$Revision) {
    $files = [ordered]@{}
    foreach ($name in Get-ManagementFiles $repo) {
        if ($name -eq 'Rust_Server_Administrator_Handbook.html') { $files[$name] = $utf8.GetBytes("handbook $Version"); continue }
        $files[$name] = [IO.File]::ReadAllBytes((Join-Path $repo $name))
    }
    $text = $utf8.GetString($files['windows/Interface.ps1']) -replace "(?m)^(\`$Product = '[^'|]*\|[^'|]*\| )[^']+'","`${1}$Version'"
    $files['windows/Interface.ps1'] = $utf8.GetBytes($text)
    $text = $utf8.GetString($files['windows/Common.ps1']) -replace '(?m)^\$ManagementRevision = [0-9]+',('$$ManagementRevision = ' + $Revision)
    $files['windows/Common.ps1'] = $utf8.GetBytes($text)
    $files['windows/update-trust.json'] = $utf8.GetBytes($trustText)
    return $files
}

function New-ZipBytes([object[]]$Entries) {
    Add-Type -AssemblyName System.IO.Compression
    $memory = [IO.MemoryStream]::new()
    $zip = [IO.Compression.ZipArchive]::new($memory,[IO.Compression.ZipArchiveMode]::Create,$true)
    foreach ($item in $Entries) {
        $entry = $zip.CreateEntry($item.Name)
        if ($item.ContainsKey('Attributes')) { $entry.ExternalAttributes = $item.Attributes }
        $stream = $entry.Open()
        try { $stream.Write($item.Bytes,0,$item.Bytes.Length) } finally { $stream.Dispose() }
    }
    $zip.Dispose()
    return ,$memory.ToArray()
}

function New-ReleaseZip([string]$Version,[int]$Revision,[scriptblock]$Change,[string]$SourceVersion = $Version,[object[]]$Extra = @()) {
    $files = Get-CodeFiles $Version $Revision
    $files['README.md'] = $utf8.GetBytes('not a management file')
    $files['SOURCE.txt'] = $utf8.GetBytes("Version $SourceVersion`nCommit 0000`n")
    if ($Change) { & $Change $files }
    $lines = foreach ($name in $files.Keys) { "$(Get-Sha $files[$name])  $name" }
    $files['MANIFEST.sha256'] = $utf8.GetBytes(($lines -join "`n") + "`n")
    $entries = @(foreach ($name in $files.Keys) { @{Name="Release-$Version/$name"; Bytes=$files[$name]} }) + $Extra
    return ,(New-ZipBytes $entries)
}

function New-Release([string]$Version,[int]$Revision,[byte[]]$Zip,[bool]$Restart = $false,[int]$Schema = 1) {
    $url = "https://updates.test/assets/$Version.zip"
    $script:web[$url] = $Zip
    return [ordered]@{version=$Version; revision=$Revision; config_schema=$Schema; notes="Notes for $Version"; notes_url='https://updates.test/notes'
        assets=[ordered]@{windows=[ordered]@{url=$url; size=$Zip.Length; sha256=(Get-Sha $Zip); restart_required=$Restart; restart_reason=$(if ($Restart) { 'The console helper changed.' } else { '' })}}}
}

function Get-IndexText([object[]]$Releases,$Channels,[long]$Sequence = 1,[string]$Expires = '2999-01-01T00:00:00Z',$Next = $null) {
    $all = [ordered]@{stable=$null; recommended=$null; beta=$null; alpha=$null}
    foreach ($name in $Channels.Keys) { $all[$name] = $Channels[$name] }
    return ([ordered]@{format=1; product='wildcat-rust-server-installer'; sequence=$Sequence; published='2026-01-01T00:00:00Z'; expires=$Expires
        channels=$all; next_source=$Next; releases=@($Releases)} | ConvertTo-Json -Depth 8)
}

function Get-Signature([byte[]]$Data,$Rsa = $key) {
    $signature = $Rsa.SignData($Data,[Security.Cryptography.HashAlgorithmName]::SHA256,[Security.Cryptography.RSASignaturePadding]::Pkcs1)
    return ,[Text.Encoding]::ASCII.GetBytes([Convert]::ToBase64String($signature) + "`n")
}

function Publish-Index([object[]]$Releases,$Channels,[long]$Sequence = 1,[string]$Expires = '2999-01-01T00:00:00Z',$Next = $null,[string]$Url = $indexUrl) {
    $data = $utf8.GetBytes((Get-IndexText $Releases $Channels $Sequence $Expires $Next))
    $script:web[$Url] = $data
    $script:web["$Url.sig"] = Get-Signature $data
}

# A set of installed servers on 2.0.0-rc.3, revision 11, each with data that must never change.
function Reset-World([string[]]$Names = @('Alpha')) {
    foreach ($folder in @($base,$state)) { if ([IO.Directory]::Exists($folder)) { [IO.Directory]::Delete($folder,$true) } }
    $null = [IO.Directory]::CreateDirectory($base)
    $script:web = @{}
    $script:requests.Clear(); $script:managerCalls.Clear(); $script:processCalls.Clear(); $script:notices.Clear()
    $script:running = @(); $script:cmdLines = @(); $script:free = 100GB; $script:now = [datetime]::UtcNow
    $script:answers = $null; $script:tasks = @(); $script:realHealth = $false; $script:failActivated = $false
    $script:cutAfter = -1; $script:ignoreRange = $false; $script:beforeLocks = $null; $script:failStart = $false; $script:clockNow = 0.0; $script:clockJump = 0.0
    [IO.File]::WriteAllText($trustFile,$trustText)
    $port = 28015
    foreach ($name in $Names) {
        $root = Join-Path $base $name
        $files = Get-CodeFiles '2.0.0-rc.3' 11
        foreach ($file in $files.Keys) {
            $path = Join-Path $root "management\$($file.Replace('/','\'))"
            $null = [IO.Directory]::CreateDirectory((Split-Path $path))
            [IO.File]::WriteAllBytes($path,$files[$file])
        }
        foreach ($entry in (Get-LauncherActions).GetEnumerator()) {
            [IO.File]::WriteAllText((Join-Path $root ($entry.Key + '.bat')),(Get-LauncherContent $entry.Value))
        }
        $config = [ordered]@{Bind='127.0.0.1'; Description='Welcome'; InstallRoot=$root; Identity=$name.ToLower(); Hostname=$name; Seed=1337
            WorldSize=3000; MaxPlayers=10; GamePort=$port; QueryPort=($port+2); RconPort=($port+1); Branch='stable'; BackupBeforeStart=$false}
        [IO.File]::WriteAllText((Join-Path $root 'server-config.json'),($config | ConvertTo-Json))
        foreach ($data in @("game/server/$($name.ToLower())/proceduralmap.3000.1337.sav","game/server/$($name.ToLower())/cfg/server.cfg",
            "game/server/$($name.ToLower())/cfg/users.cfg",'game/server/player.blueprints.db','game/oxide/plugins/Example.cs','game/oxide/data/Example.json',
            'backups/20260101-000000-000/manifest.json','notify.json','history.csv','auto-update.json','crash-restart.armed','wipe-history.log')) {
            $path = Join-Path $root $data
            $null = [IO.Directory]::CreateDirectory((Split-Path $path))
            [IO.File]::WriteAllText($path,"private data of $name : $data")
        }
        $port += 10
    }
}

# Hashes of everything in a server folder that is not a management script, launcher or lock.
function Get-DataState([string]$Name,[switch]$WithoutSettings) {
    $root = Join-Path $base $Name
    $lines = foreach ($file in Get-ChildItem -LiteralPath $root -Recurse -File -Force) {
        $relative = $file.FullName.Substring($root.Length + 1).Replace('/','\')
        if ($relative -like 'management\*' -or $relative -like '*.bat' -or $relative -in @('manager.lock','console.lock')) { continue }
        if ($WithoutSettings -and $relative -eq 'server-config.json') { continue }
        "$relative $(Get-UpdateFileHash $file.FullName)"
    }
    return (@($lines) | Sort-Object) -join "`n"
}

# Hashes of the management scripts and launchers, without the Update Center's own folder.
function Get-CodeState([string]$Name) {
    $root = Join-Path $base $Name
    $lines = foreach ($file in Get-ChildItem -LiteralPath $root -Recurse -File -Force) {
        $relative = $file.FullName.Substring($root.Length + 1).Replace('/','\')
        if (($relative -notlike 'management\*' -and $relative -notlike '*.bat') -or $relative -like 'management\update\*') { continue }
        "$relative $(Get-UpdateFileHash $file.FullName)"
    }
    return (@($lines) | Sort-Object) -join "`n"
}

function Get-Version([string]$Name) { (Get-UpdateCodeInfo (Join-Path $base "$Name\management")).Version }
function Run([string[]]$Words) { return (Invoke-UpdateCenterCommand $Words $repo 6>&1 3>&1 | Out-String -Width 4096) }
function Test-NoJournal([string]$Name) { -not [IO.File]::Exists((Get-UpdateJournalFile (Join-Path $base $Name))) }

try {
    # ---- Versions
    foreach ($case in @(@('2.0.0-rc.3','2.0.0-rc.2',1),@('2.0.0','2.0.0-rc.9',1),@('2.0.0-rc.10','2.0.0-rc.9',1),@('2.0.0-beta.1','2.0.0-rc.1',-1),
        @('2.1.0-alpha.2','2.0.1',1),@('1.9.9','2.0.0-alpha.1',-1),@('2.0.0','2.0.0',0),@('2.0.0-rc','2.0.0-rc.1',-1),@('2.0.0-1','2.0.0-rc',-1),
        @('2.0.0-rc.99999999999999999999999999999999999','2.0.0-rc.99999999999999999999999999999999998',1),
        @('2.0.0-rc.99999999999999999999999999999999998','2.0.0-rc.99999999999999999999999999999999999',-1),
        @('2.0.0-rc.099999999999999999999999999999999999','2.0.0-rc.99999999999999999999999999999999999',0),
        @('2.0.0-rc.000','2.0.0-rc.0',0))) {
        Require ((Compare-UpdateVersion $case[0] $case[1]) -eq $case[2]) "Wrong order for $($case[0]) and $($case[1])."
    }
    Reject { Compare-UpdateVersion '2.0' '2.0.0' }
    Write-Host 'Version order tests passed.'

    # ---- One rule for offering an update, from the table the Ubuntu tests read too
    $ruleCases = @((Get-Content -LiteralPath (Join-Path $repo 'tests\fixtures\update-rule-cases.json') -Raw | ConvertFrom-Json).cases)
    Require ($ruleCases.Count -ge 20) 'The update rule table is missing cases.'
    & {
        function Get-UpdateCodeInfo([string]$Folder) { return [pscustomobject]@{Version=$script:ruleInstalled[0]; Revision=[int]$script:ruleInstalled[1]} }
        function Get-UpdateSettingsSchema([string]$Root) { return 1 }
        foreach ($case in $ruleCases) {
            $script:ruleInstalled = @($case.installed)
            $release = [pscustomobject]@{version=$case.candidate[0]; revision=[int]$case.candidate[1]; config_schema=1}
            $verdict = Get-UpdateVerdict 'rule-test-root' $release
            $state = $verdict.Relation
            Require ($state -ceq $case.state) "Installed $($case.installed -join ' r'), candidate $($case.candidate -join ' r'): expected $($case.state), got $state ($($verdict.Detail))."
        }
    }
    Write-Host 'Update rule table passed.'

    # ---- Public verification keys, then the upgrade path from a keyless build
    $published = ConvertFrom-UpdateTrust ([IO.File]::ReadAllText((Join-Path $repo 'windows\update-trust.json')))
    Require (@($published.Keys).Count -eq 2) 'Expected the primary and spare verification keys.'
    Require (@($published.Sources).Count -eq 2 -and $published.Sources[0] -ceq 'https://raw.githubusercontent.com/djacidfx/Rust-Server-Installer/update-index/v1/update-index.json' -and $published.Sources[1] -ceq 'https://wildcatstudio.us/rust-server-installer/update/v1/update-index.json') 'Unexpected update sources.'
    $fingerprints = @(
        '4e4b081f740c0b84b148796d3eafb747a0b24344065a96d1ececeb5b944f1c6a'
        'e1411fe6b9385fe5f422a60cc9cd8556d330c870f7922b79ee4bb02ccfe264bb'
    )
    for ($i = 0; $i -lt 2; $i++) {
        $publicKey = $published.Keys[$i]
        Require ($publicKey.id -ceq "wildcat-$($i+1)" -and $publicKey.e -eq 65537 -and
            (Get-Sha (ConvertFrom-UpdateHex $publicKey.n)) -ceq $fingerprints[$i]) 'Unexpected verification key.'
    }
    Reset-World
    $emptyTrust = '{"format":1,"keys":[],"sources":["https://updates.test/v1/update-index.json"]}'
    [IO.File]::WriteAllText($trustFile,$emptyTrust)
    [IO.File]::WriteAllText((Join-Path $base 'Alpha\management\windows\update-trust.json'),$emptyTrust)
    Require (@((Read-UpdateTrust).Keys).Count -eq 0) 'The keyless installation unexpectedly has keys.'
    foreach ($words in @(@('check'),@('install'),@('notes'),@('from',(Join-Path $work 'none.zip')),@('auto','on'),@('notifications','on'))) {
        Reject { Run $words } 'no update signing key'
    }
    Require ($script:requests.Count -eq 0) 'Something was fetched without a key.'
    Require ((Run @('status')).Contains('Alpha: 2.0.0-rc.3 (revision 11)')) 'Status needs a key.'
    Require ((Run @('diagnose')).Contains('Trusted keys: none')) 'Diagnosis hides the missing key.'
    Require ('windows/update-trust.json' -in @(Get-ManagementFiles $repo)) 'The trust file is not installed with the manager.'
    Require ('update-center' -in @(Get-MenuItems | ForEach-Object Name)) 'update-center is not in the menu.'
    [IO.File]::WriteAllText($trustFile,$trustText)
    Write-Host 'Empty key tests passed.'

    # ---- Signature
    $trust = Read-UpdateTrust
    $plain = New-ReleaseZip '2.0.0-rc.4' 12
    $release = New-Release '2.0.0-rc.4' 12 $plain
    $data = $utf8.GetBytes((Get-IndexText @($release) @{recommended='2.0.0-rc.4'}))
    Reject { ConvertFrom-UpdateIndex $data (Get-Signature $data) $published } 'not signed by a key'
    $verified = ConvertFrom-UpdateIndex $data (Get-Signature $data) $trust
    Require ($verified.Signer -ceq 'test' -and $verified.Sequence -eq 1) 'A valid index was not accepted.'
    $changed = [byte[]]$data.Clone(); $changed[$changed.Length - 3] = 32
    Reject { ConvertFrom-UpdateIndex $changed (Get-Signature $data) $trust } 'not signed by a key'
    Reject { ConvertFrom-UpdateIndex $data (Get-Signature $data $otherKey) $trust } 'not signed by a key'
    Reject { ConvertFrom-UpdateIndex $data ([Text.Encoding]::ASCII.GetBytes('not base64 !!')) $trust } 'signature is not valid'
    Reject { ConvertFrom-UpdateIndex $data (New-Object byte[] 5000) $trust } 'larger than allowed'
    Reject { ConvertFrom-UpdateIndex (New-Object byte[] (1MB + 1)) (Get-Signature $data) $trust } 'larger than allowed'
    $garbage = $utf8.GetBytes('{ this is not json')
    Reject { ConvertFrom-UpdateIndex $garbage (Get-Signature $garbage $otherKey) $trust } 'not signed by a key'
    Reject { ConvertFrom-UpdateIndex $garbage (Get-Signature $garbage) $trust } 'cannot be read'
    Reject { ConvertFrom-UpdateTrust '{"format":1,"keys":[{"id":"small","n":"c3ab","e":65537}],"sources":[]}' } 'shorter than 3072'
    Reject { ConvertFrom-UpdateTrust ($trustText.Replace('https://','http://')) } 'not an https'
    Write-Host 'Signature tests passed.'

    # ---- Index schema
    $good = Get-IndexText @($release) @{recommended='2.0.0-rc.4'}
    $cases = @(
        $good.Replace('"product":','"other":'),
        $good.Replace('wildcat-rust-server-installer','something-else'),
        ($good -replace '"format":\s*1','"format": 2'),
        ($good -replace '"sequence":\s*1','"sequence": "1"'),
        $good.Replace('2999-01-01T00:00:00Z','tomorrow'),
        $good.Replace('https://updates.test/assets','http://updates.test/assets'),
        $good.Replace('https://updates.test/notes','file:///c:/notes'),
        ($good -replace '"next_source":\s*null','"next_source": "http://elsewhere.test/i.json"'),
        ($good -replace '"recommended":\s*"2.0.0-rc.4"','"recommended": "9.9.9"'),
        ($good -replace '"revision":\s*12','"revision": "12"'),
        ($good -replace '"restart_required":\s*false','"restart_required": "false"'),
        ($good -replace '"sha256":\s*"[0-9a-f]{64}"','"sha256": "abc"'),
        ($good -replace '"size":\s*\d+','"size": 0'),
        $good.Replace('"notes":','"note":'),
        (Get-IndexText @($release,$release) @{recommended='2.0.0-rc.4'})
    )
    foreach ($case in $cases) {
        Require ($case -cne $good) 'A schema case changed nothing.'
        $bytes = $utf8.GetBytes($case)
        Reject { ConvertFrom-UpdateIndex $bytes (Get-Signature $bytes) $trust } 'update index'
    }
    Write-Host 'Index schema tests passed.'

    # ---- Times read the same in Windows PowerShell 5.1 and PowerShell 7
    $noZone = $good.Replace('2999-01-01T00:00:00Z','2999-01-01T00:00:00')
    $offset = $good.Replace('2999-01-01T00:00:00Z','2999-01-01T00:00:00+05:00')
    foreach ($case in @($noZone,$offset)) {
        $bytes = $utf8.GetBytes($case)
        Reject { ConvertFrom-UpdateIndex $bytes (Get-Signature $bytes) $trust } 'no valid expiry time'
    }
    # PowerShell 7 before 7.5 cannot keep such text as text, and refuses the index instead.
    if ($PSVersionTable.PSVersion.Major -lt 6 -or (Get-Command ConvertFrom-Json).Parameters.ContainsKey('DateKind')) {
        $dated = $utf8.GetBytes($good.Replace('Notes for 2.0.0-rc.4','2026-01-01T00:00:00Z'))
        Require ((ConvertFrom-UpdateIndex $dated (Get-Signature $dated) $trust).Expires -eq [datetime]::new(2999,1,1,0,0,0,[DateTimeKind]::Utc)) 'Notes that look like a time were refused.'
    }
    Require ((ConvertFrom-UpdateTime ([datetime]::new(2030,5,6,7,8,9,[DateTimeKind]::Utc)) 'expiry') -eq [datetime]::new(2030,5,6,7,8,9,[DateTimeKind]::Utc)) 'A UTC time was not accepted.'
    foreach ($bad in @([datetime]::new(2030,5,6,7,8,9,[DateTimeKind]::Unspecified),[datetime]::new(2030,5,6,7,8,9,[DateTimeKind]::Local),[datetime]::new(2030,5,6,7,8,9,500,[DateTimeKind]::Utc))) {
        Reject { ConvertFrom-UpdateTime $bad 'expiry' } 'no valid expiry time'
    }
    Write-Host 'Index time tests passed.'

    # ---- Replay, expiry and next_source
    Reset-World
    $release = New-Release '2.0.0-rc.4' 12 $plain
    Publish-Index @($release) @{recommended='2.0.0-rc.4'} 5
    Require ((Run @('check')).Contains('Alpha: update available, 2.0.0-rc.3 to 2.0.0-rc.4')) 'Check did not offer the update.'
    Require ((Read-UpdateSettings).sequence -eq 5) 'The sequence was not remembered.'
    Require ((Run @('notes')).Contains('Notes for 2.0.0-rc.4')) 'Notes are missing.'
    Publish-Index @($release) @{recommended='2.0.0-rc.4'} 4
    Reject { Run @('check') } 'older than one already seen'
    Reject { Run @('install') } 'older than one already seen'
    Require ((Get-Version 'Alpha') -ceq '2.0.0-rc.3') 'A replayed index changed a server.'
    Publish-Index @($release) @{recommended='2.0.0-rc.4'} 6 '2020-01-01T00:00:00Z'
    Reject { Run @('check') } 'expired'
    Require ((Read-UpdateSettings).sequence -eq 5) 'An expired index raised the sequence.'
    Publish-Index @($release) @{recommended='2.0.0-rc.4'} 6 '2999-01-01T00:00:00Z' 'https://moved.test/index.json'
    $null = Run @('check')
    Require ((Read-UpdateSettings).source -ceq 'https://moved.test/index.json') 'next_source was not adopted.'
    Require ((Run @('history')).Contains('https://moved.test/index.json')) 'The source change is not in the history.'
    $script:web.Remove($indexUrl)
    Publish-Index @($release) @{recommended='2.0.0-rc.4'} 7 '2999-01-01T00:00:00Z' $null 'https://moved.test/index.json'
    $script:requests.Clear()
    $null = Run @('check')
    Require ($script:requests[0] -ceq 'https://moved.test/index.json 0') 'Later checks did not use the new source.'
    Write-Host 'Replay, expiry and source migration tests passed.'

    # ---- Success on two running servers, with the real health check in a child process
    Reset-World @('Alpha','Beta')
    $script:running = @((Join-Path $base 'Alpha\game\RustDedicated.exe'),(Join-Path $base 'Beta\game\RustDedicated.exe'))
    $release = New-Release '2.0.0-rc.4' 12 $plain
    Publish-Index @($release) @{recommended='2.0.0-rc.4'}
    $dataBefore = @{Alpha=(Get-DataState 'Alpha'); Beta=(Get-DataState 'Beta')}
    $codeBefore = @{Alpha=(Get-CodeState 'Alpha'); Beta=(Get-CodeState 'Beta')}
    $script:realHealth = $true
    $said = Run @('install')
    $script:realHealth = $false
    Require ($said.Contains('Alpha: updated.') -and $said.Contains('Beta: updated.')) "Both servers were not updated: $said"
    foreach ($name in 'Alpha','Beta') {
        Require ((Get-Version $name) -ceq '2.0.0-rc.4') "$name does not report the new version."
        Require ((Get-UpdateCodeInfo (Join-Path $base "$name\management")).Revision -eq 12) "$name does not report the new revision."
        Require ((Get-DataState $name) -ceq $dataBefore[$name]) "Data of $name changed."
        Require (Test-NoJournal $name) "$name kept a journal."
        Require ([IO.File]::Exists((Join-Path $base "$name\management\update\previous.json"))) "$name has no rollback record."
        Require (-not [IO.File]::Exists((Join-Path $base "$name\management\README.md"))) 'A file outside the management list was installed.'
    }
    Require ($script:managerCalls.Count -eq 0 -and $script:processCalls.Count -eq 0 -and $script:running.Count -eq 2) 'A server or process was stopped or started.'
    Require (-not @(Get-ChildItem -LiteralPath (Join-Path $state 'staging') -Force).Count) 'Staging was not cleaned.'
    Require ((Run @('install')).Contains('No server can or needs to move')) 'A second install was not a no-op.'
    Require ((Run @('status')).Contains('rollback available')) 'Status does not offer rollback.'
    Write-Host 'Update of running servers passed.'

    # ---- Rollback, keeping data written since the update
    [IO.File]::WriteAllText((Join-Path $base 'Alpha\history.csv'),'written after the update')
    $dataAfter = Get-DataState 'Alpha'
    $script:answers = [Collections.Generic.Queue[string]]::new([string[]]@('no'))
    Reject { Run @('rollback') } 'Cancelled'
    Require ((Get-Version 'Alpha') -ceq '2.0.0-rc.4') 'Rolled back without confirmation.'
    $script:answers = [Collections.Generic.Queue[string]]::new([string[]]@('ROLLBACK'))
    $said = Run @('rollback')
    foreach ($name in 'Alpha','Beta') {
        Require ((Get-CodeState $name) -ceq $codeBefore[$name]) "Rollback did not restore the scripts of $name exactly: $said"
        Require (Test-NoJournal $name) 'Rollback kept a journal.'
    }
    Require ((Get-DataState 'Alpha') -ceq $dataAfter) 'Rollback touched data.'
    Require ((Get-DataState 'Beta') -ceq $dataBefore.Beta) 'Rollback touched data of Beta.'
    Require ((Run @('rollback')).Contains('No server has an update to roll back')) 'A second rollback was offered.'
    Require ($script:managerCalls.Count -eq 0 -and $script:processCalls.Count -eq 0) 'Rollback stopped or started something.'
    Write-Host 'Rollback tests passed.'

    # ---- Failures leave the previous scripts and all data as they were
    Reset-World
    $broken = New-ReleaseZip '2.0.0-rc.4' 12 { param($files) $files['windows/Doctor.ps1'] = $utf8.GetBytes('function {') }
    Publish-Index @(New-Release '2.0.0-rc.4' 12 $broken) @{recommended='2.0.0-rc.4'}
    $code = Get-CodeState 'Alpha'; $dataBefore = Get-DataState 'Alpha'
    $script:realHealth = $true
    $said = Run @('install')
    $script:realHealth = $false
    Require ($said.Contains('FAILED') -and $said.Contains('health check') -and $said.Contains('Nothing was changed')) "A release that does not parse was not refused: $said"
    Require ((Get-CodeState 'Alpha') -ceq $code -and (Get-DataState 'Alpha') -ceq $dataBefore) 'A refused release changed files.'

    Reset-World
    Publish-Index @(New-Release '2.0.0-rc.4' 12 $plain) @{recommended='2.0.0-rc.4'}
    $code = Get-CodeState 'Alpha'; $dataBefore = Get-DataState 'Alpha'
    $script:failActivated = $true
    $said = Run @('install')
    Require ($said.Contains('FAILED') -and $said.Contains('The previous files are back')) "A failed health check after activation was not undone: $said"
    Require ((Get-CodeState 'Alpha') -ceq $code -and (Get-DataState 'Alpha') -ceq $dataBefore -and (Test-NoJournal 'Alpha')) 'Automatic rollback was not exact.'
    Require ((Run @('history')).Contains('failed Alpha')) 'The failure is not in the history.'

    $wrong = New-ReleaseZip '2.0.0-rc.4' 13
    Reset-World
    Publish-Index @(New-Release '2.0.0-rc.4' 12 $wrong) @{recommended='2.0.0-rc.4'}
    $code = Get-CodeState 'Alpha'
    Require ((Run @('install')).Contains('not what the signed index says')) 'A revision that differs from the index was installed.'
    Require ((Get-CodeState 'Alpha') -ceq $code) 'A mismatching revision changed files.'
    Write-Host 'Health check and automatic rollback tests passed.'

    # ---- Signature and checksum failures end to end
    Reset-World
    Publish-Index @(New-Release '2.0.0-rc.4' 12 $plain) @{recommended='2.0.0-rc.4'}
    $script:web["$indexUrl.sig"] = Get-Signature $script:web[$indexUrl] $otherKey
    $code = Get-CodeState 'Alpha'
    Reject { Run @('install') } 'not signed by a key'
    Require (-not @($script:requests | Where-Object { $_ -like '*.zip*' }).Count) 'An archive was requested for an unsigned index.'

    Publish-Index @(New-Release '2.0.0-rc.4' 12 $plain) @{recommended='2.0.0-rc.4'}
    $flipped = [byte[]]$plain.Clone(); $flipped[100] = $flipped[100] -bxor 255
    $script:web['https://updates.test/assets/2.0.0-rc.4.zip'] = $flipped
    Reject { Run @('install') } 'does not match the signed checksum'
    Require (-not @(Get-ChildItem -LiteralPath (Join-Path $state 'staging') -Force).Count) 'A file with a bad checksum was kept.'
    $longer = New-Object byte[] ($plain.Length + 10); [Array]::Copy($plain,$longer,$plain.Length)
    $script:web['https://updates.test/assets/2.0.0-rc.4.zip'] = $longer
    Reject { Run @('install') } 'larger than the signed size'
    Require ((Get-CodeState 'Alpha') -ceq $code) 'A bad download changed files.'
    Write-Host 'Bad signature and checksum tests passed.'

    # ---- Damaged and hostile archives
    function Test-Archive([byte[]]$Bytes,[string]$Says) {
        $file = Join-Path $work 'case.zip'
        $target = Join-Path $work ('case-' + [guid]::NewGuid().ToString('N').Substring(0,6))
        [IO.File]::WriteAllBytes($file,$Bytes)
        $null = [IO.Directory]::CreateDirectory($target)
        try { Reject { Expand-UpdateArchive $file '2.0.0-rc.4' $target } $Says }
        finally { [IO.Directory]::Delete($target,$true) }
        Require (-not (Test-Path -LiteralPath (Join-Path $work 'escaped.txt'))) 'An archive wrote outside its folder.'
    }
    $evil = $utf8.GetBytes('evil')
    Test-Archive ($utf8.GetBytes('this is not a zip file at all')) 'damaged'
    Test-Archive ([byte[]]$plain[0..([int]($plain.Length/2))]) 'damaged'
    Test-Archive (New-ReleaseZip '2.0.0-rc.4' 12 -Extra @(@{Name='Release-2.0.0-rc.4/../../escaped.txt'; Bytes=$evil})) 'plain relative path'
    Test-Archive (New-ReleaseZip '2.0.0-rc.4' 12 -Extra @(@{Name='Release-2.0.0-rc.4/windows\escaped.txt'; Bytes=$evil})) 'backslash'
    Test-Archive (New-ReleaseZip '2.0.0-rc.4' 12 -Extra @(@{Name='/escaped.txt'; Bytes=$evil})) 'absolute'
    Test-Archive (New-ReleaseZip '2.0.0-rc.4' 12 -Extra @(@{Name='C:/escaped.txt'; Bytes=$evil})) 'drive letter'
    Test-Archive (New-ReleaseZip '2.0.0-rc.4' 12 -Extra @(@{Name='Release-2.0.0-rc.4/link'; Bytes=$evil; Attributes=(0xA1FF -shl 16)})) 'link'
    Test-Archive (New-ReleaseZip '2.0.0-rc.4' 12 -Extra @(@{Name='Release-2.0.0-rc.4/readme.MD'; Bytes=$evil})) 'share the name'
    Test-Archive (New-ReleaseZip '2.0.0-rc.4' 12 -Extra @(@{Name='Release-2.0.0-rc.4/README.md'; Bytes=$evil})) 'share the name'
    Test-Archive (New-ReleaseZip '2.0.0-rc.4' 12 -Extra @(@{Name='Release-2.0.0-rc.4/WINDOWS/other.txt'; Bytes=$evil})) 'capitals'
    Test-Archive (New-ReleaseZip '2.0.0-rc.4' 12 -Extra @(@{Name='Release-2.0.0-rc.4/LICENSE/inside.txt'; Bytes=$evil})) 'both a file and a folder'
    Test-Archive (New-ReleaseZip '2.0.0-rc.4' 12 -Extra @(@{Name='Second/file.txt'; Bytes=$evil})) 'one top folder'
    Test-Archive (New-ReleaseZip '2.0.0-rc.4' 12 -Extra @(@{Name='Release-2.0.0-rc.4/windows/CON.ps1'; Bytes=$evil})) 'plain relative path'
    Test-Archive (New-ReleaseZip '2.0.0-rc.4' 12 -Extra @(@{Name='Release-2.0.0-rc.4/windows/Extra.ps1'; Bytes=$evil})) 'MANIFEST'
    Test-Archive (New-ReleaseZip '2.0.0-rc.4' 12 -SourceVersion '2.0.0-rc.5') 'SOURCE.txt does not name'
    Test-Archive (New-ReleaseZip '2.0.0-rc.4' 12 { param($files) $files.Remove('windows/UpdateCenter.ps1') }) 'has no windows\UpdateCenter.ps1'
    Test-Archive (New-ReleaseZip '2.0.0-rc.4' 12 { param($files) $files['windows/update-trust.json'] = $utf8.GetBytes($emptyTrust) }) 'no update signing key'
    # One file altered after the manifest was made.
    $files = Get-CodeFiles '2.0.0-rc.4' 12
    $files['SOURCE.txt'] = $utf8.GetBytes("Version 2.0.0-rc.4`n")
    $lines = @(foreach ($name in $files.Keys) { "$(Get-Sha $files[$name])  $name" })
    $files['windows/Common.ps1'] = $evil
    $files['MANIFEST.sha256'] = $utf8.GetBytes($lines -join "`n")
    Test-Archive (New-ZipBytes @(foreach ($name in $files.Keys) { @{Name="R/$name"; Bytes=$files[$name]} })) 'does not match MANIFEST'
    $many = @(for ($i = 0; $i -lt 5001; $i++) { @{Name="R/f$i"; Bytes=(New-Object byte[] 0)} })
    Test-Archive (New-ZipBytes $many) 'too many entries'
    Reset-World
    Publish-Index @(New-Release '2.0.0-rc.4' 12 (New-ReleaseZip '2.0.0-rc.4' 12 -Extra @(@{Name='Release-2.0.0-rc.4/../../escaped.txt'; Bytes=$evil}))) @{recommended='2.0.0-rc.4'}
    $code = Get-CodeState 'Alpha'
    Reject { Run @('install') } 'not safe and was refused'
    Require ((Get-CodeState 'Alpha') -ceq $code) 'A hostile archive changed files.'
    Write-Host 'Damaged and hostile archive tests passed.'

    # ---- A .NET Framework without ZipArchiveEntry.ExternalAttributes is named, not met with a vague error
    Assert-UpdateZipSupport
    Reject { Assert-UpdateZipSupport ([IO.Compression.ZipArchive]) } '.NET Framework 4.7.2 or later'
    Write-Host 'Archive support tests passed.'

    # ---- Interrupted download, resume, and redirects
    Reset-World
    $release = New-Release '2.0.0-rc.4' 12 $plain
    Publish-Index @($release) @{recommended='2.0.0-rc.4'}
    $script:cutAfter = 4000
    Reject { Run @('install') } 'interrupted'
    $partial = Join-Path $state "staging\$($release.assets.windows.sha256).zip.partial"
    Require ([IO.File]::Exists($partial) -and [IO.FileInfo]::new($partial).Length -eq 4000) 'The partial download was not kept.'
    Require ((Get-Version 'Alpha') -ceq '2.0.0-rc.3') 'An interrupted download changed a server.'
    $script:requests.Clear()
    Require ((Run @('install')).Contains('Alpha: updated.')) 'The resumed download did not install.'
    Require ("$($release.assets.windows.url) 4000" -in $script:requests) 'The download did not continue from where it stopped.'

    Reset-World
    $release = New-Release '2.0.0-rc.4' 12 $plain
    Publish-Index @($release) @{recommended='2.0.0-rc.4'}
    $script:cutAfter = 4000
    Reject { Run @('install') } 'interrupted'
    $script:ignoreRange = $true
    Require ((Run @('install')).Contains('Alpha: updated.')) 'A server that ignores ranges broke the resume.'

    Reset-World
    Publish-Index @(New-Release '2.0.0-rc.4' 12 $plain) @{recommended='2.0.0-rc.4'}
    $script:web['https://updates.test/assets/2.0.0-rc.4.zip'] = 'http://plain.test/a.zip'
    $script:web['http://plain.test/a.zip'] = $plain
    Reject { Run @('install') } 'not https'
    Require (-not @($script:requests | Where-Object { $_ -like 'http://*' }).Count) 'A request was made without https.'
    $script:web['https://updates.test/assets/2.0.0-rc.4.zip'] = 'https://cdn.test/a.zip'
    $script:web['https://cdn.test/a.zip'] = $plain
    Require ((Run @('install')).Contains('Alpha: updated.')) 'An https redirect was not followed.'
    Write-Host 'Download and resume tests passed.'

    # ---- Fallback download addresses (mirrors): the signed size and checksum are the only authority
    $primaryUrl = 'https://updates.test/assets/2.0.0-rc.4.zip'
    $mirrorOne = 'https://mirror.test/one/2.0.0-rc.4.zip'
    $mirrorTwo = 'https://mirror.test/two/2.0.0-rc.4.zip'
    function Publish-WithMirrors($Mirrors) {
        $release = New-Release '2.0.0-rc.4' 12 $plain
        $release.assets.windows['mirrors'] = $Mirrors
        Publish-Index @($release) @{recommended='2.0.0-rc.4'}
        return $release
    }
    # The primary works: no mirror is asked, and the history names the address that supplied the archive.
    Reset-World
    $null = Publish-WithMirrors @($mirrorOne,$mirrorTwo)
    $script:web[$mirrorOne] = $plain
    Require ((Run @('install')).Contains('Alpha: updated.')) 'An index with mirrors did not install from the primary.'
    Require (-not @($script:requests | Where-Object { $_ -like 'https://mirror.test/*' }).Count) 'A mirror was asked although the primary worked.'
    Require ((Run @('history')).Contains("archive came from $primaryUrl")) 'The history does not name the address that supplied the archive.'
    # The primary fails to answer, then the mirror delivers.
    Reset-World
    $null = Publish-WithMirrors @($mirrorOne,$mirrorTwo)
    $script:web.Remove($primaryUrl)
    $script:web[$mirrorOne] = $plain
    $said = Run @('install')
    Require ($said.Contains('Alpha: updated.')) "The mirror did not deliver after the primary failed: $said"
    Require (-not @($script:requests | Where-Object { $_ -like 'https://mirror.test/two/*' }).Count) 'A later mirror was asked although an earlier one worked.'
    $history = Run @('history')
    Require ($history.Contains("archive came from $mirrorOne") -and $history.Contains("The download from $primaryUrl failed")) "The history does not record the switch: $history"
    # The primary delivers wrong bytes, then the first mirror delivers wrong size, the second is right.
    Reset-World
    $null = Publish-WithMirrors @($mirrorOne,$mirrorTwo)
    $flipped = [byte[]]$plain.Clone(); $flipped[100] = $flipped[100] -bxor 255
    $longer = New-Object byte[] ($plain.Length + 10); [Array]::Copy($plain,$longer,$plain.Length)
    $script:web[$primaryUrl] = $flipped
    $script:web[$mirrorOne] = $longer
    $script:web[$mirrorTwo] = $plain
    Require ((Run @('install')).Contains('Alpha: updated.')) 'Wrong bytes from earlier addresses stopped the install.'
    Require ((Run @('history')).Contains("archive came from $mirrorTwo")) 'The history does not name the second mirror.'
    # A download that breaks off at the primary is never continued from a mirror.
    Reset-World
    $null = Publish-WithMirrors @($mirrorOne)
    $script:web[$mirrorOne] = $plain
    $script:cutAfter = 4000
    Require ((Run @('install')).Contains('Alpha: updated.')) 'A broken-off primary did not fall back to the mirror.'
    Require ("$mirrorOne 0" -in $script:requests -and -not @($script:requests | Where-Object { $_ -like "$mirrorOne *" -and $_ -ne "$mirrorOne 0" }).Count) 'A mirror was asked to continue what another address had started.'
    Require (-not @(Get-ChildItem -LiteralPath (Join-Path $state 'staging') -Force).Count) 'Staging was not left empty.'
    # Every address fails: each one is reported, nothing is installed, and nothing is left half-way.
    Reset-World
    $release = Publish-WithMirrors @($mirrorOne,$mirrorTwo)
    $script:web[$primaryUrl] = $flipped
    $script:web[$mirrorOne] = $longer
    $code = Get-CodeState 'Alpha'; $dataBefore = Get-DataState 'Alpha'
    $script:cutAfter = -1
    $caught = ''
    try { $null = Run @('install') } catch { $caught = $_.Exception.Message }
    foreach ($address in @($primaryUrl,$mirrorOne,$mirrorTwo)) { Require ($caught.Contains($address)) "The failure does not name $address : $caught" }
    Require ($caught.Contains('does not match the signed checksum') -and $caught.Contains('larger than the signed size') -and $caught.Contains('404')) "The failure does not say what went wrong at each address: $caught"
    Require ((Get-CodeState 'Alpha') -ceq $code -and (Get-DataState 'Alpha') -ceq $dataBefore -and (Test-NoJournal 'Alpha')) 'A failed download changed files.'
    Require (-not @(Get-ChildItem -LiteralPath (Join-Path $state 'staging') -Force).Count) 'A failed download left files in staging.'
    # A mirror cannot override the signed size or checksum: a validly shaped archive that is not the signed one is refused.
    Reset-World
    $null = Publish-WithMirrors @($mirrorOne)
    $script:web.Remove($primaryUrl)
    $script:web[$mirrorOne] = New-ReleaseZip '2.0.0-rc.4' 12 { param($f) $f['README.md'] = $utf8.GetBytes('another archive') }
    $code = Get-CodeState 'Alpha'
    Reject { Run @('install') } 'any of its signed addresses'
    Require ((Get-CodeState 'Alpha') -ceq $code) 'A mirror changed files with an unsigned archive.'
    # The same size with other content is caught by the checksum.
    $sameSize = [byte[]]$plain.Clone(); $sameSize[200] = $sameSize[200] -bxor 1
    $script:web[$mirrorOne] = $sameSize
    Reject { Run @('install') } 'does not match the signed checksum'
    Require ((Get-CodeState 'Alpha') -ceq $code) 'A mirror changed files with content of the signed size.'
    # A bad mirrors field makes the whole index unusable, so no archive is requested from any address.
    $tooLong = 'https://mirror.test/' + ('a' * 1990)
    $mirrorCases = (Get-Content -LiteralPath (Join-Path $repo 'tests\fixtures\update-mirror-cases.json') -Raw).Replace('@PRIMARY@',$primaryUrl) | ConvertFrom-Json
    $invalid = @($mirrorCases.invalid.PSObject.Properties | ForEach-Object { @{Name=$_.Name; Value=$_.Value} })
    Require ($invalid.Count -ge 15) 'The shared invalid mirror cases are missing.'
    foreach ($bad in $invalid) {
        Reset-World
        $null = Publish-WithMirrors $bad.Value
        $script:web[$mirrorOne] = $plain
        $code = Get-CodeState 'Alpha'
        try { $null = Run @('install'); throw "Mirrors that are $($bad.Name) were accepted." } catch { Require ($_.Exception.Message.Contains('mirrors')) "Mirrors that are $($bad.Name): $($_.Exception.Message)" }
        Require (-not @($script:requests | Where-Object { $_ -like '*.zip*' }).Count) "An archive was requested for an index with mirrors that are $($bad.Name)."
        Require ((Get-CodeState 'Alpha') -ceq $code) "An index with mirrors that are $($bad.Name) changed files."
    }
    # Capitals in the field name are refused, as on Ubuntu and by the signing tool.
    foreach ($spelling in @($mirrorCases.capitals)) {
        Reset-World
        $release = New-Release '2.0.0-rc.4' 12 $plain
        $release.assets.windows[$spelling] = @($mirrorOne)
        Publish-Index @($release) @{recommended='2.0.0-rc.4'}
        try { $null = Run @('install'); throw "The field $spelling was accepted." } catch { Require ($_.Exception.Message.Contains('small letters')) "The field ${spelling}: $($_.Exception.Message)" }
    }
    # Valid lists of the shared cases are accepted.
    foreach ($good in @($mirrorCases.valid)) {
        Reset-World
        $null = Publish-WithMirrors @($good)
        Require ((Run @('install')).Contains('Alpha: updated.')) 'A valid mirrors list was refused.'
    }
    # All addresses together have a time limit; a single address has none.
    Reset-World
    $null = Publish-WithMirrors @($mirrorOne)
    $script:web[$mirrorOne] = $plain
    $script:clockJump = 2000.0
    $caught = ''
    try { $null = Run @('install') } catch { $caught = $_.Exception.Message }
    Require ($caught.Contains('ran out') -and $caught.Contains("$mirrorOne : not tried")) "The time limit was not applied: $caught"
    Require (-not @($script:requests | Where-Object { $_ -like "$mirrorOne *" }).Count) 'A mirror was asked after the time ran out.'
    Require (-not @(Get-ChildItem -LiteralPath (Join-Path $state 'staging') -Force).Count) 'A timed-out download left files.'
    Reset-World
    Publish-Index @(New-Release '2.0.0-rc.4' 12 $plain) @{recommended='2.0.0-rc.4'}
    $script:clockJump = 1000000.0
    Require ((Run @('install')).Contains('Alpha: updated.')) 'A single address was held to an overall time limit.'
    # Control characters from a server never reach the message or the history.
    Require ((Get-UpdateSafeText ("down$([char]27)[31m$([char]7)red" + ('x' * 300))).Length -le 200) 'Server text was not shortened.'
    Require (-not ((Get-UpdateSafeText "a$([char]27)[31mb$([char]7)c") -match '[\x00-\x1f]')) 'Control characters were not removed.'
    # The diagnosis lists every index source in order, a saved next_source first.
    Reset-World
    $secondIndex = 'https://second.test/v1/update-index.json'
    $twoSources = $trustText.Replace('"sources":["https://updates.test/v1/update-index.json"]','"sources":["https://updates.test/v1/update-index.json","' + $secondIndex + '"]')
    [IO.File]::WriteAllText($trustFile,$twoSources)
    [IO.File]::WriteAllText((Join-Path $base 'Alpha\management\windows\update-trust.json'),$twoSources)
    $said = Run @('diagnose')
    Require ($said -match '1\. https://updates\.test/v1/update-index\.json\s+2\. https://second\.test/v1/update-index\.json') "The diagnosis does not list both sources: $said"
    $null = Initialize-UpdateState
    $settings = Read-UpdateSettings; $settings.source = 'https://moved.test/i.json'; Save-UpdateSettings $settings
    $said = Run @('diagnose')
    Require ($said -match '1\. https://moved\.test/i\.json\s+2\. https://updates\.test/v1/update-index\.json\s+3\. https://second\.test') "A saved source is not listed first: $said"
    # An empty list, and no field at all, behave like an index without mirrors.
    Reset-World
    $null = Publish-WithMirrors @()
    Require ((Run @('install')).Contains('Alpha: updated.')) 'An empty mirrors list was refused.'
    Write-Host 'Mirror tests passed.'

    # ---- Low disk space and a concurrent attempt
    Reset-World
    Publish-Index @(New-Release '2.0.0-rc.4' 12 $plain) @{recommended='2.0.0-rc.4'}
    $script:free = 10MB
    Reject { Run @('install') } 'not enough free disk space'
    Require (-not @($script:requests | Where-Object { $_ -like '*.zip*' }).Count) 'Downloaded despite low disk space.'
    $script:free = 100GB
    $other = [IO.File]::Open((Join-Path $state 'update.lock'),'OpenOrCreate','ReadWrite','None')
    try {
        Reject { Run @('install') } 'Another Update Center operation is running'
        Reject { Run @('rollback') } 'Another Update Center operation is running'
    } finally { $other.Dispose() }
    Require ((Get-Version 'Alpha') -ceq '2.0.0-rc.3') 'A refused attempt changed a server.'
    Write-Host 'Disk space and concurrency tests passed.'

    # ---- One busy server is left alone while the others are updated
    Reset-World @('Alpha','Beta','Gamma')
    Publish-Index @(New-Release '2.0.0-rc.4' 12 $plain) @{recommended='2.0.0-rc.4'}
    [IO.File]::WriteAllText((Join-Path $base 'Gamma\auto-update-pending.json'),'{}')
    $code = Get-CodeState 'Beta'
    $maintenance = [IO.File]::Open((Join-Path $base 'Beta\manager.lock'),'OpenOrCreate','ReadWrite','None')
    try { $said = Run @('install') } finally { $maintenance.Dispose() }
    Require ($said.Contains('Alpha: updated.') -and $said.Contains('Beta: left unchanged. other maintenance') -and $said.Contains('Gamma: left unchanged. a game update of it is unfinished')) "Busy servers were not handled: $said"
    Require ((Get-CodeState 'Beta') -ceq $code -and (Get-Version 'Gamma') -ceq '2.0.0-rc.3') 'A busy server was changed.'
    $typing = [IO.File]::Open((Join-Path $base 'Beta\console.lock'),'OpenOrCreate','ReadWrite','None')
    try { Require ((Run @('install')).Contains('Beta: left unchanged. other maintenance')) 'The console lock was ignored.' } finally { $typing.Dispose() }
    Require ((Run @('install')).Contains('Beta: updated.')) 'The server was not updated once it was free.'
    Write-Host 'Busy server tests passed.'

    # ---- File locks and launchers
    Reset-World
    Publish-Index @(New-Release '2.0.0-rc.4' 12 $plain) @{recommended='2.0.0-rc.4'}
    $code = Get-CodeState 'Alpha'
    $editor = [IO.File]::Open((Join-Path $base 'Alpha\management\windows\Interface.ps1'),'Open','Read','None')
    try {
        $said = Invoke-UpdateCenterCommand @('install') $repo 6>&1 3>&1 | Out-String -Width 4096
    } finally { $editor.Dispose() }
    Require (-not $said.Contains('Alpha: updated.')) "A held file did not stop the update: $said"
    Require ((Get-CodeState 'Alpha') -ceq $code -and (Test-NoJournal 'Alpha')) 'A held file left a half state.'
    # A file that can be read but not replaced is found before anything changes.
    if ($onWindows) {
        $reader = [IO.File]::Open((Join-Path $base 'Alpha\management\windows\Common.ps1'),'Open','Read','Read')
        try { $said = Run @('install') } finally { $reader.Dispose() }
        Require ($said.Contains('left unchanged. another program is holding management/windows/Common.ps1 open')) "A held file was not reported: $said"
        Require ((Get-CodeState 'Alpha') -ceq $code -and (Test-NoJournal 'Alpha')) 'A held file left a half state.'
    } else { $skipped.Add('a file shared for reading only is reported before anything changes') }
    # A program working in the folder does not stop file by file activation.
    Push-Location -LiteralPath (Join-Path $base 'Alpha\management')
    $here = [Environment]::CurrentDirectory
    [Environment]::CurrentDirectory = Join-Path $base 'Alpha\management'
    try { $said = Run @('install') } finally { [Environment]::CurrentDirectory = $here; Pop-Location }
    Require ($said.Contains('Alpha: updated.')) "A working directory inside the folder stopped the update: $said"

    Reset-World
    $launcherZip = New-ReleaseZip '2.0.0-rc.4' 12 { param($files) $files['windows/Interface.ps1'] = $files['windows/Interface.ps1'] + $utf8.GetBytes("`n# launcher-change`n") }
    Publish-Index @(New-Release '2.0.0-rc.4' 12 $launcherZip) @{recommended='2.0.0-rc.4'}
    $code = Get-CodeState 'Alpha'
    $script:cmdLines = @('C:\Windows\system32\cmd.exe /c ""' + (Join-Path $base 'Alpha\OpenServerManager.bat') + '" "')
    $said = Run @('install')
    Require ($said.Contains('changes its launchers and one of them is open') -and (Get-CodeState 'Alpha') -ceq $code) "A running launcher was replaced: $said"
    $script:cmdLines = @()
    [IO.File]::WriteAllText((Join-Path $base 'Alpha\BackupServer.bat'),'echo my own script')
    $said = Run @('install')
    Require ($said.Contains('Alpha: updated.') -and $said.Contains('BackupServer.bat')) "Launchers were not handled: $said"
    Require ([IO.File]::ReadAllText((Join-Path $base 'Alpha\StartServer.bat')).Contains('rem changed')) 'A changed launcher was not installed.'
    Require ([IO.File]::ReadAllText((Join-Path $base 'Alpha\BackupServer.bat')) -ceq 'echo my own script') 'A launcher of the administrator was replaced.'

    Reset-World
    Publish-Index @(New-Release '2.0.0-rc.4' 12 $plain) @{recommended='2.0.0-rc.4'}
    $script:cmdLines = @('C:\Windows\system32\cmd.exe /c ""' + (Join-Path $base 'Alpha\OpenServerManager.bat') + '" "')
    Require ((Run @('install')).Contains('Alpha: updated.')) 'An open launcher that does not change blocked the update.'
    Write-Host 'File lock and launcher tests passed.'

    # ---- Channels, version skipping and downgrades
    Reset-World
    $rc4 = New-Release '2.0.0-rc.4' 12 $plain
    $final = New-Release '2.0.0' 14 (New-ReleaseZip '2.0.0' 14)
    $beta = New-Release '2.0.1-beta.2' 15 (New-ReleaseZip '2.0.1-beta.2' 15)
    Publish-Index @($rc4,$final,$beta) @{recommended='2.0.0'; beta='2.0.1-beta.2'}
    Require ((Read-UpdateSettings).channel -ceq 'recommended') 'The default channel is not recommended.'
    $null = Run @('channel','stable')
    Require ((Run @('install')).Contains('The stable channel has no version')) 'An empty channel did something.'
    Require ((Get-Version 'Alpha') -ceq '2.0.0-rc.3') 'An empty channel changed a server.'
    Reject { Run @('channel','nightly') } 'Choose one of'
    $null = Run @('channel','recommended')
    Require ((Run @('install')).Contains('Alpha: updated. 2.0.0-rc.3 to 2.0.0')) 'Skipping versions did not work.'
    $code = Get-CodeState 'Alpha'
    $said = Run @('install','2.0.0-rc.4')
    Require ($said.Contains('would be a downgrade') -and (Get-CodeState 'Alpha') -ceq $code) "A downgrade was not refused: $said"
    Reject { Run @('install','3.0.0') } 'not listed'
    $null = Run @('channel','beta')
    Require ((Run @('check')).Contains('The beta channel is at 2.0.1-beta.2')) 'The beta channel was not used.'
    Require ((Read-UpdateSettings).channel -ceq 'beta') 'The channel changed by itself.'
    Require ((Run @('install')).Contains('Alpha: updated. 2.0.0 to 2.0.1-beta.2')) 'The beta install did not work.'
    $null = Run @('channel','recommended')
    Require ((Run @('check')).Contains('Alpha: has 2.0.1-beta.2, which is newer')) 'A channel that is not newer was not reported.'
    Write-Host 'Channel, version skipping and downgrade tests passed.'

    # ---- Releases that need a restart
    Reset-World @('Alpha','Beta')
    $script:running = @(Join-Path $base 'Alpha\game\RustDedicated.exe')
    Publish-Index @(New-Release '2.0.0-rc.4' 12 $plain $true) @{recommended='2.0.0-rc.4'}
    $script:answers = [Collections.Generic.Queue[string]]::new([string[]]@('','UPDATE 2.0.0-rc.4'))
    $said = Run @('install')
    Require ($said.Contains('The console helper changed.') -and $said.Contains('Alpha: left unchanged. it is running') -and $said.Contains('Beta: updated.')) "A declined restart was not handled: $said"
    Require ($script:managerCalls.Count -eq 0 -and (Get-Version 'Alpha') -ceq '2.0.0-rc.3') 'A server was stopped or changed without agreement.'
    $script:answers = [Collections.Generic.Queue[string]]::new([string[]]@('RESTART','UPDATE 2.0.0-rc.4'))
    $said = Run @('install')
    Require ($said.Contains('Alpha: updated.')) "A confirmed restart did not update: $said"
    Require (($script:managerCalls -join ',') -ceq 'stop Alpha,start Alpha') "Expected a save-checked stop and a start, got: $($script:managerCalls -join ',')"
    Write-Host 'Restart-required tests passed.'

    # ---- A server is stopped for a restart only once nothing else would leave it unchanged
    $restartLaunchers = New-ReleaseZip '2.0.0-rc.4' 12 { param($files) $files['windows/Interface.ps1'] = $files['windows/Interface.ps1'] + $utf8.GetBytes("`n# launcher-change`n") }
    $openLauncher = { $script:cmdLines = @('C:\Windows\system32\cmd.exe /c ""' + (Join-Path $base 'Alpha\StartServer.bat') + '" "') }
    $notPrivate = { function Assert-Private($Path) { if ("$Path" -eq (Join-Path $base 'Alpha')) { throw "Unexpected permissions: $Path" } } }
    foreach ($case in @(@('launcher',$restartLaunchers,$openLauncher,'one of them is open'),@('private',$plain,$notPrivate,'not private'))) {
        Reset-World
        $script:running = @(Join-Path $base 'Alpha\game\RustDedicated.exe')
        Publish-Index @(New-Release '2.0.0-rc.4' 12 $case[1] $true) @{recommended='2.0.0-rc.4'}
        $code = Get-CodeState 'Alpha'
        $script:answers = [Collections.Generic.Queue[string]]::new([string[]]@('RESTART','UPDATE 2.0.0-rc.4'))
        $said = & { . $case[2]; Run @('install') }
        Require ($said.Contains('Alpha: left unchanged.') -and $said.Contains($case[3])) "The $($case[0]) check did not leave the server alone: $said"
        Require ($script:managerCalls.Count -eq 0 -and $script:running.Count -eq 1) "A server was stopped although the $($case[0]) check refused the update: $($script:managerCalls -join ',')"
        Require ((Get-CodeState 'Alpha') -ceq $code) "The $($case[0]) check changed files."
    }
    # Something that changes while the server stops is reported as a restart without the update.
    foreach ($unattended in $false,$true) {
        Reset-World
        $script:running = @(Join-Path $base 'Alpha\game\RustDedicated.exe')
        Publish-Index @(New-Release '2.0.0-rc.4' 12 $restartLaunchers $true) @{recommended='2.0.0-rc.4'}
        $null = Initialize-UpdateState
        $null = Run @('notifications','on')
        $said = & {
            function Invoke-UpdateServerManager([string]$Root,[string]$Action) {
                $script:managerCalls.Add("$Action $(Split-Path $Root -Leaf)")
                if ($Action -eq 'stop') { $script:running = @(); & $openLauncher }
                return $true
            }
            if ($unattended) {
                Write-UpdateJson (Get-UpdateRestartFile) ([ordered]@{version='2.0.0-rc.4'; sha256=(Get-Sha $restartLaunchers); at=$script:now.Ticks})
                Run @('run-restart')
            } else {
                $script:answers = [Collections.Generic.Queue[string]]::new([string[]]@('RESTART','UPDATE 2.0.0-rc.4'))
                Run @('install')
            }
        }
        Require ($said.Contains('Alpha: restarted, but NOT updated.') -and $said.Contains('started again without it')) "A restart without the update was not reported as one: $said"
        Require (($script:managerCalls -join ',') -ceq 'stop Alpha,start Alpha' -and (Get-Version 'Alpha') -ceq '2.0.0-rc.3') 'The restart without the update did the wrong thing.'
        Require ((Run @('history')).Contains('restarted-unchanged Alpha')) 'The restart without the update is not in the history.'
        if ($unattended) { Require (($script:notices -join ',') -ceq 'manager-update-restarted-unchanged Alpha') "Wrong notice: $($script:notices -join ',')" }
        $script:cmdLines = @()
    }
    Write-Host 'Restart preflight tests passed.'

    # ---- Settings schema
    Reset-World
    Publish-Index @(New-Release '2.0.0-rc.4' 12 $plain $false 2) @{recommended='2.0.0-rc.4'}
    $code = Get-CodeState 'Alpha'
    Require ((Run @('install')).Contains('ships no migration') -and (Get-CodeState 'Alpha') -ceq $code) 'A newer schema without a migration was installed.'
    $migration = New-ReleaseZip '2.0.0-rc.4' 12 { param($files) $files['windows/Migrate.ps1'] = $utf8.GetBytes(
        'param([string]$InstallRoot) $f = Join-Path $InstallRoot ''server-config.json''; $d = [IO.File]::ReadAllText($f) | ConvertFrom-Json; $d | Add-Member NoteProperty ConfigSchema 2; [IO.File]::WriteAllText($f,($d | ConvertTo-Json)); exit 0') }
    Reset-World
    $settingsBefore = [IO.File]::ReadAllText((Join-Path $base 'Alpha\server-config.json'))
    $dataBefore = Get-DataState 'Alpha' -WithoutSettings
    Publish-Index @(New-Release '2.0.0-rc.4' 12 $migration $false 2) @{recommended='2.0.0-rc.4'}
    $script:failActivated = $true
    Require ((Run @('install')).Contains('FAILED')) 'The simulated failure after a migration did not fail.'
    Require ([IO.File]::ReadAllText((Join-Path $base 'Alpha\server-config.json')) -ceq $settingsBefore) 'A failed update left migrated settings behind.'
    $script:failActivated = $false
    Require ((Run @('install')).Contains('Alpha: updated.')) 'The migrating update did not install.'
    Require ((Get-UpdateSettingsSchema (Join-Path $base 'Alpha')) -eq 2) 'The migration did not run.'
    Require ((Get-DataState 'Alpha' -WithoutSettings) -ceq $dataBefore) 'The migration touched other data.'
    Publish-Index @(New-Release '2.0.0-rc.5' 13 (New-ReleaseZip '2.0.0-rc.5' 13) $false 1) @{recommended='2.0.0-rc.5'} 2
    Require ((Run @('install')).Contains('its settings use schema 2, newer than 2.0.0-rc.5 understands')) 'An older schema was accepted.'
    $script:answers = [Collections.Generic.Queue[string]]::new([string[]]@('ROLLBACK'))
    $null = Run @('rollback')
    Require ([IO.File]::ReadAllText((Join-Path $base 'Alpha\server-config.json')) -ceq $settingsBefore) 'Rollback did not reverse the settings migration.'
    Write-Host 'Settings schema tests passed.'

    # ---- Offline install from a file
    Reset-World
    $folder = Join-Path $work 'offline'
    $null = [IO.Directory]::CreateDirectory($folder)
    $release = New-Release '2.0.0-rc.4' 12 $plain
    $script:web = @{}
    $file = Join-Path $folder 'package.zip'
    [IO.File]::WriteAllBytes($file,$plain)
    Reject { Run @('from',$file) } 'in the same folder'
    $data = $utf8.GetBytes((Get-IndexText @($release) @{} 3 '2020-01-01T00:00:00Z'))
    [IO.File]::WriteAllBytes((Join-Path $folder 'update-index.json'),$data)
    [IO.File]::WriteAllBytes((Join-Path $folder 'update-index.json.sig'),(Get-Signature $data $otherKey))
    Reject { Run @('from',$file) } 'not signed by a key'
    [IO.File]::WriteAllBytes((Join-Path $folder 'update-index.json.sig'),(Get-Signature $data))
    [IO.File]::WriteAllBytes((Join-Path $folder 'other.zip'),$utf8.GetBytes('something else'))
    Reject { Run @('from',(Join-Path $folder 'other.zip')) } 'does not match the size and checksum'
    $said = Run @('from',$file)
    Require ($said.Contains('expired on 2020-01-01') -and $said.Contains('Alpha: updated.')) "The offline install failed: $said"
    Require ($script:requests.Count -eq 0) 'The offline install used the network.'
    Require ([IO.File]::Exists($file)) 'The offline archive was removed.'
    Write-Host 'Offline install tests passed.'

    # ---- Schedule, notifications and automatic installation
    Reset-World @('Alpha','Beta')
    Publish-Index @(New-Release '2.0.0-rc.4' 12 $plain) @{recommended='2.0.0-rc.4'}
    $null = Run @('run')
    Require ($script:requests.Count -eq 0) 'A scheduled run contacted the network while everything is off.'
    $settings = Read-UpdateSettings
    Require (-not $settings.auto -and -not $settings.notifications -and -not $settings.schedule) 'Something is on by default.'
    $null = Run @('schedule','03:30')
    Require ($script:tasks.Count -eq 1 -and $script:tasks[0].TaskName -ceq (Get-UpdateTaskName)) 'The scheduled task was not registered.'
    Require ($script:tasks[0].Actions[0].Arguments.EndsWith('-File "' + (Join-Path $state 'runner\Manage-RustServer.ps1') + '" update-center run')) 'The task runs the wrong command.'
    Require ([IO.File]::Exists((Join-Path (Get-UpdateRunnerFolder) 'windows\UpdateCenter.ps1'))) 'The task has no scripts to run.'
    $ran = Invoke-UpdateChild (Join-Path $state 'runner\Manage-RustServer.ps1') 'update-center health' 120
    Require ($ran.ExitCode -eq 0 -and $ran.Output.Contains('WILDCAT-HEALTH')) "The task's script does not reach the current copy. $($ran.Output) $($ran.Errors)"
    Require ($script:requests.Count -eq 0) 'Scheduling contacted the network.'
    $null = Run @('notifications','on')
    $null = Run @('run')
    Require (($script:notices -join ',') -ceq 'manager-update Alpha,manager-update Beta') "Wrong notices: $($script:notices -join ',')"
    $script:notices.Clear()
    $null = Run @('run')
    Require ($script:notices.Count -eq 0) 'The same version was announced twice.'
    Require ((Get-Version 'Alpha') -ceq '2.0.0-rc.3') 'Notifications alone installed an update.'
    $null = Run @('auto','on')
    $script:running = @(Join-Path $base 'Alpha\game\RustDedicated.exe')
    Publish-Index @(New-Release '2.0.0-rc.4' 12 $plain $true) @{recommended='2.0.0-rc.4'}
    $script:answers = [Collections.Generic.Queue[string]]::new([string[]]@('RESTART'))
    $null = Run @('run')
    Require ($script:answers.Count -eq 1) 'An unattended run asked a question.'
    Require ($script:managerCalls.Count -eq 0 -and $script:processCalls.Count -eq 0) 'An unattended run stopped a server.'
    Require ((Get-Version 'Alpha') -ceq '2.0.0-rc.3' -and (Get-Version 'Beta') -ceq '2.0.0-rc.4') 'An unattended restart-required run did the wrong thing.'
    $script:answers = $null
    Publish-Index @(New-Release '2.0.0-rc.4' 12 $plain) @{recommended='2.0.0-rc.4'} 2
    $null = Run @('run')
    Require ((Get-Version 'Alpha') -ceq '2.0.0-rc.4') 'Automatic installation did not update a running server.'
    Require ('manager-update-done Alpha' -in $script:notices) 'The finished update was not announced.'
    $null = Run @('schedule','off')
    Require ($script:tasks.Count -eq 0 -and -not (Read-UpdateSettings).schedule) 'The schedule was not removed.'
    $script:tasks = @([pscustomobject]@{TaskName=(Get-UpdateTaskName); Actions=@([pscustomobject]@{Execute='C:\other.exe'; Arguments='x'}); State='Ready'})
    Reject { Run @('schedule','04:00') } 'A different task already uses that name'
    Reject { Run @('schedule','25:99') } 'Use update-center schedule'
    # What a scheduled run leaves alone is in the history once, not once a day.
    Reset-World
    $script:running = @(Join-Path $base 'Alpha\game\RustDedicated.exe')
    Publish-Index @(New-Release '2.0.0-rc.4' 12 $plain $true) @{recommended='2.0.0-rc.4'}
    $null = Run @('auto','on')
    foreach ($day in 1,2,3) { $null = Run @('run') }
    $lines = @([IO.File]::ReadAllLines((Join-Path $state 'history.log')) | Where-Object { $_ -like '*skipped Alpha: 2.0.0-rc.4, it is running*' })
    Require ($lines.Count -eq 1) "An unattended skip was not recorded once: $($lines.Count) lines."
    Require ((Get-Version 'Alpha') -ceq '2.0.0-rc.3' -and $script:managerCalls.Count -eq 0) 'The unattended runs changed the server.'
    Write-Host 'Schedule, notification and automatic installation tests passed.'

    # ---- A rolled-back version is not reinstalled by the schedule
    Reset-World
    Publish-Index @(New-Release '2.0.0-rc.4' 12 $plain) @{recommended='2.0.0-rc.4'}
    $null = Run @('auto','on')
    $null = Run @('run')
    Require ((Get-Version 'Alpha') -ceq '2.0.0-rc.4') 'Automatic installation did not run.'
    $script:answers = [Collections.Generic.Queue[string]]::new([string[]]@('ROLLBACK'))
    $null = Run @('rollback')
    $script:answers = $null
    Require ((Run @('run')).Contains('was rolled back on this PC') -and (Get-Version 'Alpha') -ceq '2.0.0-rc.3') 'The schedule reinstalled a rolled-back version.'
    $null = Run @('run')
    Require (@([IO.File]::ReadAllLines((Join-Path $state 'history.log')) | Where-Object { $_ -like '*held 2.0.0-rc.4 was rolled back*' }).Count -eq 1) 'A held version skipped by the schedule is not in the history once.'
    Publish-Index @((New-Release '2.0.0-rc.4' 12 $plain),(New-Release '2.0.0-rc.5' 13 (New-ReleaseZip '2.0.0-rc.5' 13))) @{recommended='2.0.0-rc.5'} 2
    $null = Run @('run')
    Require ((Get-Version 'Alpha') -ceq '2.0.0-rc.5') 'A later version was held back too.'
    # A rollback that does not go through does not hold the version back.
    Reset-World
    Publish-Index @(New-Release '2.0.0-rc.4' 12 $plain) @{recommended='2.0.0-rc.4'}
    $null = Run @('install')
    $script:answers = [Collections.Generic.Queue[string]]::new([string[]]@('ROLLBACK'))
    $said = & {
        function Invoke-UpdateCheckpoint([string]$Name) { if ($Name -ceq 'healthy') { throw 'Simulated failure.' } }
        Run @('rollback')
    }
    Require ($said.Contains('Alpha: FAILED.') -and (Get-Version 'Alpha') -ceq '2.0.0-rc.4') "The rollback did not fail as planned: $said"
    Require ('2.0.0-rc.4' -cnotin @("$((Read-UpdateSettings).held)" -split ' ')) 'A rollback that failed held the version back.'
    $script:answers = [Collections.Generic.Queue[string]]::new([string[]]@('ROLLBACK'))
    $null = Run @('rollback')
    Require ((Get-Version 'Alpha') -ceq '2.0.0-rc.3' -and '2.0.0-rc.4' -cin @("$((Read-UpdateSettings).held)" -split ' ')) 'A rollback that went through did not hold the version back.'
    $script:answers = $null
    Write-Host 'Rolled-back version hold tests passed.'

    # ---- Rotated keys stay after rollback; an uncommitted update leaves the old ones
    $rotatedText = Get-TrustText $otherKey
    $rotating = New-ReleaseZip '2.0.0-rc.4' 12 { param($files) $files['windows/update-trust.json'] = $utf8.GetBytes($rotatedText) }
    Reset-World
    $trustPath = Join-Path $base 'Alpha\management\windows\update-trust.json'
    Publish-Index @(New-Release '2.0.0-rc.4' 12 $rotating) @{recommended='2.0.0-rc.4'}
    $script:failActivated = $true
    Require ((Run @('install')).Contains('FAILED')) 'The simulated failure did not fail.'
    Require ([IO.File]::ReadAllText($trustPath) -ceq $trustText -and -not [IO.File]::Exists((Join-Path $state 'trust.json'))) 'An uncommitted update changed the keys.'
    $script:failActivated = $false
    Require ((Run @('install')).Contains('Alpha: updated.')) 'The release with new keys did not install.'
    Require ([IO.File]::ReadAllText($trustPath) -ceq $rotatedText) 'The new keys were not installed.'
    $script:answers = [Collections.Generic.Queue[string]]::new([string[]]@('ROLLBACK'))
    $null = Run @('rollback')
    $script:answers = $null
    Require ((Get-Version 'Alpha') -ceq '2.0.0-rc.3') 'The release with new keys was not rolled back.'
    Require ([IO.File]::ReadAllText($trustPath) -ceq $rotatedText) 'Rollback brought revoked keys back.'
    # The trust file of this run is still the old one, like an older package's. It must not count.
    Require ([IO.File]::ReadAllText($trustFile) -ceq $trustText) 'Test setup.'
    Reject { Run @('check') } 'not signed by a key'
    $data = $script:web[$indexUrl]
    $script:web["$indexUrl.sig"] = Get-Signature $data $otherKey
    Require ((Run @('check')).Contains('update available')) 'An index signed with the rotated key was refused.'
    Write-Host 'Key rotation tests passed.'

    # ---- A broken or stale next_source falls through to the built-in source
    Reset-World
    $release = New-Release '2.0.0-rc.4' 12 $plain
    Publish-Index @($release) @{recommended='2.0.0-rc.4'} 1 '2999-01-01T00:00:00Z' 'https://moved.test/index.json'
    $null = Run @('check')
    Publish-Index @($release) @{recommended='2.0.0-rc.4'} 2
    $script:web['https://moved.test/index.json'] = $utf8.GetBytes('<html>parked domain</html>')
    $script:web['https://moved.test/index.json.sig'] = $utf8.GetBytes('garbage!')
    Require ((Run @('check')).Contains('update available')) 'Garbage from next_source blocked the check.'
    Publish-Index @($release) @{recommended='2.0.0-rc.4'} 3 '2020-01-01T00:00:00Z' $null 'https://moved.test/index.json'
    Require ((Run @('check')).Contains('update available')) 'An expired index from next_source blocked the check.'
    $script:web.Remove('https://moved.test/index.json')
    Require ((Run @('install')).Contains('Alpha: updated.')) 'A missing next_source blocked the update.'
    Write-Host 'Source fallback tests passed.'

    # ---- The two shipped addresses: a 404 on the first falls through to the second
    $shipped = @((ConvertFrom-UpdateTrust ([IO.File]::ReadAllText((Join-Path $repo 'windows\update-trust.json')))).Sources)
    $two = ConvertFrom-UpdateTrust ($trustText -replace '"sources":\[[^\]]*\]',('"sources":["' + ($shipped -join '","') + '"]'))
    Require (@($two.Sources).Count -eq 2 -and $two.Sources[0] -ceq $shipped[0] -and $two.Sources[1] -ceq $shipped[1]) 'Test setup: two sources.'
    Reset-World
    $release = New-Release '2.0.0-rc.4' 12 $plain
    Publish-Index @($release) @{recommended='2.0.0-rc.4'} 4 '2999-01-01T00:00:00Z' $null $shipped[1]
    $said = Get-UpdateIndex $two '' 3>&1 | Out-String -Width 4096
    Require ($script:requests.Count -ge 2 -and $script:requests[0] -ceq "$($shipped[0]) 0" -and $script:requests -contains "$($shipped[1]) 0") 'The second address was not tried after the first.'
    Require ($said.Contains('An update source was skipped') -and $said.Contains($shipped[0])) "The failure of the first address was not reported: $said"
    Require ((Read-UpdateSettings).sequence -eq 4) 'The index of the second address was not recorded.'
    $script:web.Remove($shipped[1]); $script:web.Remove("$($shipped[1]).sig")
    $failed = ''
    try { $null = Get-UpdateIndex $two '' } catch { $failed = $_.Exception.Message }
    Require ($failed.Contains($shipped[0]) -and $failed.Contains($shipped[1])) "With no index at either address, both were not listed: $failed"
    Write-Host 'Two-source tests passed.'

    # ---- Revision and schema are checked again once the locks are held
    Reset-World @('Alpha','Beta')
    Publish-Index @(New-Release '2.0.0-rc.4' 12 $plain) @{recommended='2.0.0-rc.4'}
    $script:beforeLocks = { param($Root)
        if ((Split-Path $Root -Leaf) -eq 'Alpha') {
            $file = Join-Path $Root 'management\windows\Common.ps1'
            [IO.File]::WriteAllText($file,([IO.File]::ReadAllText($file) -replace '(?m)^\$ManagementRevision = [0-9]+','$$ManagementRevision = 99'))
        } else {
            $file = Join-Path $Root 'server-config.json'
            $settings = [IO.File]::ReadAllText($file) | ConvertFrom-Json
            $settings | Add-Member NoteProperty ConfigSchema 3 -Force
            [IO.File]::WriteAllText($file,($settings | ConvertTo-Json))
        }
    }
    $said = Run @('install')
    Require ($said.Contains('Alpha: left unchanged.') -and $said.Contains('revision 99') -and $said.Contains('Beta: left unchanged. its settings use schema 3')) "Changes made before the locks were missed: $said"
    Require ((Get-Version 'Alpha') -ceq '2.0.0-rc.3' -and (Get-Version 'Beta') -ceq '2.0.0-rc.3') 'A server was updated on a stale preflight.'
    Write-Host 'Preflight under lock tests passed.'

    # ---- An unattended update waits when a scheduled wipe is near
    Reset-World
    Publish-Index @(New-Release '2.0.0-rc.4' 12 $plain) @{recommended='2.0.0-rc.4'}
    $script:now = [datetime]::new(2026,6,10,12,0,0,[DateTimeKind]::Local).ToUniversalTime()
    [IO.File]::WriteAllText((Join-Path $base 'Alpha\wipe.json'),'{"Enabled":true,"Time":"12:40","First":"2026-06-10","Last":"","Days":7}')
    $null = Run @('auto','on')
    $null = Run @('run')
    Require ((Get-Version 'Alpha') -ceq '2.0.0-rc.3') 'An unattended update ran shortly before a scheduled wipe.'
    Require ((Run @('install')).Contains('Alpha: updated.')) 'An attended update 40 minutes before a wipe was refused.'
    Write-Host 'Wipe deferral tests passed.'

    # ---- One approved, scheduled restart
    Reset-World
    $exePath = Join-Path $base 'Alpha\game\RustDedicated.exe'
    $script:running = @($exePath)
    $release = New-Release '2.0.0-rc.4' 12 $plain $true
    Publish-Index @($release) @{recommended='2.0.0-rc.4'}
    $script:now = [datetime]::new(2026,6,10,12,0,0,[DateTimeKind]::Local).ToUniversalTime()
    $script:answers = [Collections.Generic.Queue[string]]::new([string[]]@('no'))
    Reject { Run @('schedule-restart','2.0.0-rc.4','14:00') } 'Cancelled'
    Require ($script:tasks.Count -eq 0) 'A restart was scheduled without approval.'
    function Approve-Restart {
        $script:answers = [Collections.Generic.Queue[string]]::new([string[]]@('RESTART 2.0.0-rc.4 AT 14:00'))
        $null = Run @('schedule-restart','2.0.0-rc.4','14:00')
        $script:answers = $null
    }
    Approve-Restart
    Require ($script:tasks.Count -eq 1 -and $script:tasks[0].Trigger -like 'once *' -and $script:tasks[0].Actions[0].Arguments.EndsWith('update-center run-restart')) 'The one-time task was not registered.'
    $null = Run @('auto','on')
    $null = Run @('run')
    Require ($script:managerCalls.Count -eq 0 -and (Get-Version 'Alpha') -ceq '2.0.0-rc.3') 'The daily run used the restart approval.'
    $null = Run @('schedule-restart','off')
    Require ($script:tasks.Count -eq 0 -and -not [IO.File]::Exists((Get-UpdateRestartFile))) 'The scheduled restart was not cancelled.'
    $null = Run @('run-restart')
    Require ($script:managerCalls.Count -eq 0) 'A cancelled approval stopped a server.'
    Approve-Restart
    $script:now = $script:now.AddHours(5)
    Require ((Run @('run-restart')).Contains('has passed or has not come') -and $script:managerCalls.Count -eq 0) 'An expired approval stopped a server.'
    $script:now = [datetime]::new(2026,6,10,12,0,0,[DateTimeKind]::Local).ToUniversalTime()
    Approve-Restart
    Publish-Index @(New-Release '2.0.0-rc.4' 12 (New-ReleaseZip '2.0.0-rc.4' 12 { param($files) $files['LICENSE'] = $utf8.GetBytes('another archive') }) $true) @{recommended='2.0.0-rc.4'} 2
    $script:now = $script:now.AddHours(2).AddMinutes(1)
    Reject { Run @('run-restart') } 'not the one the restart was approved for'
    Require ($script:managerCalls.Count -eq 0) 'A replaced download was installed with a restart.'
    Publish-Index @(New-Release '2.0.0-rc.4' 12 $plain $true) @{recommended='2.0.0-rc.4'} 3
    $script:now = [datetime]::new(2026,6,10,12,0,0,[DateTimeKind]::Local).ToUniversalTime()
    Approve-Restart
    $script:now = $script:now.AddHours(2).AddMinutes(1)
    $said = Run @('run-restart')
    Require ($said.Contains('Alpha: updated.') -and ($script:managerCalls -join ',') -ceq 'stop Alpha,start Alpha') "The approved run did not stop, update and start: $said $($script:managerCalls -join ',')"
    Require ($script:tasks.Count -eq 0 -and -not [IO.File]::Exists((Get-UpdateRestartFile))) 'The approval was not used up.'
    $script:managerCalls.Clear()
    $script:running = @($exePath)
    $null = Run @('run-restart')
    Require ($script:managerCalls.Count -eq 0) 'The approval worked twice.'
    # An approval whose run never came (the PC was off, nobody was signed in) expires at the next command.
    $script:now = [datetime]::new(2026,6,10,12,0,0,[DateTimeKind]::Local).ToUniversalTime()
    Approve-Restart
    $script:now = $script:now.AddHours(2).AddMinutes(30)
    $null = Run @('status')
    Require ($script:tasks.Count -eq 1 -and [IO.File]::Exists((Get-UpdateRestartFile))) 'An approval still within its hour was removed.'
    $script:now = $script:now.AddHours(1)
    $said = Run @('status')
    Require ($said.Contains('did not run at its time and has expired') -and $script:tasks.Count -eq 0 -and -not [IO.File]::Exists((Get-UpdateRestartFile))) "A missed approval was kept: $said"
    Require ((Run @('schedule-restart')).Contains('No update with a restart is scheduled')) 'A missed approval is still shown.'
    Require ((Run @('history')).Contains('The approval expired')) 'The expired approval is not in the history.'
    Require ($script:managerCalls.Count -eq 0) 'An expired approval stopped a server.'
    # A task of another program under the same name stays, but the expired approval is still used up.
    $script:now = [datetime]::new(2026,6,10,12,0,0,[DateTimeKind]::Local).ToUniversalTime()
    Approve-Restart
    $foreign = [pscustomobject]@{TaskName=$script:tasks[0].TaskName; Actions=@([pscustomobject]@{Execute='C:\Other\tool.exe'; Arguments='run'}); Trigger='once'; State='Ready'}
    $script:tasks = @($foreign)
    $script:now = $script:now.AddHours(3).AddMinutes(30)
    $said = Run @('status')
    Require ($said.Contains('left in place') -and $said.Contains('has expired') -and -not [IO.File]::Exists((Get-UpdateRestartFile))) "An expired approval whose task could not be removed was kept: $said"
    Require ($script:tasks.Count -eq 1 -and $script:tasks[0].Actions[0].Execute -ceq 'C:\Other\tool.exe') 'A task of another program was removed.'
    Require (-not (Run @('status')).Contains('expired')) 'The expired approval was reported again.'
    $script:tasks = @()
    # Cut off between the stop and the start: nothing is remembered that could start the server later.
    Reset-World
    $script:running = @($exePath)
    Publish-Index @(New-Release '2.0.0-rc.4' 12 $plain $true) @{recommended='2.0.0-rc.4'}
    $script:dieOnStart = $true
    $script:answers = [Collections.Generic.Queue[string]]::new([string[]]@('RESTART','UPDATE 2.0.0-rc.4'))
    Reject { Run @('install') } 'simulated power loss'
    $script:dieOnStart = $false; $script:answers = $null
    $script:managerCalls.Clear()
    $null = Run @('auto','on')
    foreach ($later in @('status','run','run-restart','check')) { $null = Run @($later) }
    Require ($script:managerCalls.Count -eq 0) "A later command acted on the server by itself: $($script:managerCalls -join ',')"
    Write-Host 'Scheduled restart tests passed.'

    # ---- A received folder gets nothing executed or changed
    Reset-World
    $root = Join-Path $base 'Alpha'
    $marker = Join-Path $work 'executed.txt'
    $trapText = "[IO.File]::WriteAllText('$marker','ran')"
    $null = [IO.Directory]::CreateDirectory((Join-Path $root 'management\update'))
    [IO.File]::WriteAllText((Join-Path $root 'management\update\recover.ps1'),$trapText)
    [IO.File]::WriteAllText((Join-Path $root 'management\windows\UpdateRecover.ps1'),$trapText)
    [IO.File]::WriteAllText((Get-UpdateJournalFile $root),'{"format":1,"kind":"update","phase":"applying","files":[{"path":"StartServer.bat","existed":false}]}')
    $before = Get-CodeState 'Alpha'
    foreach ($action in 'status','stop') {
        $ran = Invoke-UpdateChild (Join-Path $repo 'Manage-RustServer.ps1') ($action + ' -InstallRoot "' + $root + '"') 120
        Require ($ran.ExitCode -ne 0) "A folder outside LocalAppData was accepted for $action."
        Require (-not [IO.File]::Exists($marker)) "A script from the server folder was executed by $action."
        Require ((Get-CodeState 'Alpha') -ceq $before -and -not (Test-NoJournal 'Alpha')) "A journal in a folder outside LocalAppData was acted on by $action."
    }
    if ($onWindows) {
        $safeBase = Join-Path $work 'safe'
        $null = [IO.Directory]::CreateDirectory($safeBase)
        $safe = Join-Path $safeBase 'Server'
        $null = [IO.Directory]::CreateDirectory($safe)
        $acl = [Security.AccessControl.DirectorySecurity]::new()
        $acl.SetAccessRuleProtection($true,$false)
        foreach ($sid in @([Security.Principal.WindowsIdentity]::GetCurrent().User,[Security.Principal.SecurityIdentifier]::new('S-1-5-18'))) {
            $acl.AddAccessRule([Security.AccessControl.FileSystemAccessRule]::new($sid,'FullControl','ContainerInherit,ObjectInherit','None','Allow'))
        }
        Set-Acl -LiteralPath $safe -AclObject $acl
        $null = [IO.Directory]::CreateDirectory((Join-Path $safe 'management\update\saving'))
        $safeJournal = Join-Path $safe 'management\update\journal.json'
        [IO.File]::WriteAllText($safeJournal,'{}')
        Assert-UpdateRecoverSafe $safe $safeBase
        Reject { Assert-UpdateRecoverSafe $safe $work } 'LocalAppData'
        $outside = Join-Path $work 'outside'
        $null = [IO.Directory]::CreateDirectory($outside)
        $link = Join-Path $safe 'management\update\saving\linked'
        $null = New-Item -ItemType Junction -Path $link -Target $outside
        Reject { Assert-UpdateRecoverSafe $safe $safeBase } 'file link'
        [IO.Directory]::Delete($link)
        $open = Get-Acl -LiteralPath $safeJournal
        $open.AddAccessRule([Security.AccessControl.FileSystemAccessRule]::new([Security.Principal.SecurityIdentifier]::new('S-1-1-0'),'Modify','Allow'))
        Set-Acl -LiteralPath $safeJournal -AclObject $open
        Reject { Assert-UpdateRecoverSafe $safe $safeBase } 'Unexpected permissions'
    } else { $skipped.Add('the recovery refuses a folder with foreign permissions or a junction (Windows ACLs)') }
    Write-Host 'Untrusted folder tests passed.'

    # ---- Rollback cancels an approved restart, and an approval cannot install a held version
    Reset-World
    $exePath = Join-Path $base 'Alpha\game\RustDedicated.exe'
    Publish-Index @(New-Release '2.0.0-rc.4' 12 $plain) @{recommended='2.0.0-rc.4'}
    $null = Run @('install')
    $restartZip = New-ReleaseZip '2.0.0-rc.5' 13
    Publish-Index @((New-Release '2.0.0-rc.4' 12 $plain),(New-Release '2.0.0-rc.5' 13 $restartZip $true)) @{recommended='2.0.0-rc.5'} 2
    $script:now = [datetime]::new(2026,6,10,12,0,0,[DateTimeKind]::Local).ToUniversalTime()
    $script:answers = [Collections.Generic.Queue[string]]::new([string[]]@('RESTART 2.0.0-rc.5 AT 14:00'))
    $null = Run @('schedule-restart','2.0.0-rc.5','14:00')
    Require ($script:tasks.Count -eq 1) 'Test setup: no approval.'
    $script:answers = [Collections.Generic.Queue[string]]::new([string[]]@('ROLLBACK'))
    Require ((Run @('rollback')).Contains('scheduled update with a restart was cancelled')) 'Rollback kept a pending approval.'
    Require ($script:tasks.Count -eq 0 -and -not [IO.File]::Exists((Get-UpdateRestartFile))) 'Rollback left the approval or its task behind.'
    $settings = Read-UpdateSettings
    $settings.held = '2.0.0-rc.5'
    Save-UpdateSettings $settings
    Write-UpdateJson (Get-UpdateRestartFile) ([ordered]@{version='2.0.0-rc.5'; sha256=(Get-Sha $restartZip); at=$script:now.Ticks})
    $script:running = @($exePath)
    $script:answers = $null
    Require ((Run @('run-restart')).Contains('was rolled back on this PC')) 'An approved run did not refuse a held version.'
    Require ($script:managerCalls.Count -eq 0 -and (Get-Version 'Alpha') -ceq '2.0.0-rc.3') 'An approved run touched a server for a held version.'
    Write-Host 'Approval and rollback tests passed.'

    # ---- A server that does not start again is reported as stopped
    foreach ($unattended in $false,$true) {
        Reset-World
        $script:running = @($exePath)
        $zip = New-ReleaseZip '2.0.0-rc.4' 12
        Publish-Index @(New-Release '2.0.0-rc.4' 12 $zip $true) @{recommended='2.0.0-rc.4'}
        $script:failStart = $true
        if ($unattended) {
            $null = Initialize-UpdateState
            Write-UpdateJson (Get-UpdateRestartFile) ([ordered]@{version='2.0.0-rc.4'; sha256=(Get-Sha $zip); at=$script:now.Ticks})
            $said = Run @('run-restart')
            Require (($script:notices -join ',') -ceq 'manager-update-stopped Alpha') "Wrong notice for a server left stopped: $($script:notices -join ',')"
        } else {
            $script:answers = [Collections.Generic.Queue[string]]::new([string[]]@('RESTART','UPDATE 2.0.0-rc.4'))
            $said = Run @('install')
        }
        Require ($said.Contains('Alpha: updated, but the server is STOPPED.') -and -not $said.Contains('Alpha: updated.')) "A failed start was reported as success: $said"
        Require ((Run @('history')).Contains('stopped Alpha: 2.0.0-rc.4')) 'The failed start is not in the history.'
    }
    Require (-not $NoticeTexts['manager-update-stopped'].Contains('was not stopped')) 'The notice says the server was not stopped.'
    Write-Host 'Failed start tests passed.'

    # ---- Rollback asks before it replaces settings edited after a migration
    $migrating = New-ReleaseZip '2.0.0-rc.4' 12 { param($files)
        $files['windows/Migrate.ps1'] = $utf8.GetBytes('param([string]$InstallRoot) $f = Join-Path $InstallRoot ''server-config.json''; $c = [IO.File]::ReadAllText($f) | ConvertFrom-Json; $c | Add-Member NoteProperty ConfigSchema 2 -Force; [IO.File]::WriteAllText($f,($c | ConvertTo-Json))') }
    foreach ($edited in $false,$true) {
        Reset-World
        $settingsFile = Join-Path $base 'Alpha\server-config.json'
        $original = [IO.File]::ReadAllText($settingsFile)
        Publish-Index @(New-Release '2.0.0-rc.4' 12 $migrating $false 2) @{recommended='2.0.0-rc.4'}
        $said = Run @('install')
        Require ($said.Contains('Alpha: updated.') -and [IO.File]::ReadAllText($settingsFile) -cne $original) "The migration did not run: $said"
        if ($edited) {
            $mine = [IO.File]::ReadAllText($settingsFile).Replace('"Welcome"','"My own words"')
            [IO.File]::WriteAllText($settingsFile,$mine)
            $script:answers = [Collections.Generic.Queue[string]]::new([string[]]@('ROLLBACK',''))
            $null = Run @('rollback')
            Require ([IO.File]::ReadAllText($settingsFile) -ceq $mine -and (Get-Version 'Alpha') -ceq '2.0.0-rc.4') 'Edited settings were replaced without confirmation.'
            $script:answers = [Collections.Generic.Queue[string]]::new([string[]]@('ROLLBACK','REPLACE SETTINGS Alpha'))
        } else {
            $script:answers = [Collections.Generic.Queue[string]]::new([string[]]@('ROLLBACK'))
        }
        $null = Run @('rollback')
        Require ([IO.File]::ReadAllText($settingsFile) -ceq $original -and (Get-Version 'Alpha') -ceq '2.0.0-rc.3') 'Rollback after a migration did not restore the settings.'
        Require ($script:answers.Count -eq 0) 'Rollback asked the wrong questions.'
    }
    $script:answers = $null
    Write-Host 'Migrated settings rollback tests passed.'

    # ---- The copy for scheduled tasks: keys, and a kill while it is refreshed
    Reset-World
    $null = Initialize-UpdateState
    function New-Tree([string]$Name,[int]$Revision,[string]$Trust) {
        $tree = Join-Path $work "tree-$Name"
        $files = Get-CodeFiles '2.0.0-rc.4' $Revision
        $files['windows/update-trust.json'] = $utf8.GetBytes($Trust)
        foreach ($file in $files.Keys) {
            $path = Join-Path $tree $file.Replace('/','\')
            $null = [IO.Directory]::CreateDirectory((Split-Path $path))
            [IO.File]::WriteAllBytes($path,$files[$file])
        }
        return $tree
    }
    $keysA = $trustText
    $keysB = Get-TrustText $otherKey
    $none = '{"format":1,"keys":[],"sources":[]}'
    function Get-RunnerTrust { [IO.File]::ReadAllText((Join-Path (Get-UpdateRunnerFolder) 'windows\update-trust.json')) }
    Update-UpdateRunner (New-Tree 'a11' 11 $keysA) -Create
    Require ((Get-RunnerTrust) -ceq $keysA) 'The first copy has the wrong keys.'
    Update-UpdateRunner (New-Tree 'b11' 11 $keysB) -Create
    Require ((Get-RunnerTrust) -ceq $keysA) 'A package of the same revision replaced the keys.'
    $said = Update-UpdateRunner (New-Tree 'b10' 10 $keysB) -Create 6>&1 | Out-String
    Require ($said.Contains('keeps its copy of the Update Center')) 'Scheduling from an older package did not say that the newer copy was kept.'
    Require ((Get-RunnerTrust) -ceq $keysA) 'An older package replaced the keys.'
    Update-UpdateRunner (New-Tree 'b12' 12 $keysB) -Create
    Require ((Get-RunnerTrust) -ceq $keysB) 'A newer package left revoked keys with the scheduled task.'
    Update-UpdateRunner (New-Tree 'n13' 13 $none) -Create
    Require ((Get-RunnerTrust) -ceq $keysB) 'A package without keys removed the keys of the scheduled task.'
    # A scheduled copy without keys takes them from a package of the same revision.
    Remove-UpdateItem (Join-Path $state 'runner')
    Update-UpdateRunner (New-Tree 'none12' 12 $none) -Create
    Update-UpdateRunner (New-Tree 'keyed12' 12 $keysB) -Create
    Require ((Get-RunnerTrust) -ceq $keysB) 'The scheduled copy stayed without keys.'
    Update-UpdateRunner (New-Tree 'n13b' 13 $none) -Create
    # An older package scheduling again changes nothing, so revoked keys cannot become current again.
    Write-UpdateJson (Join-Path $state 'trust.json') ([ordered]@{revision=12; trust=$keysB})
    $pointer = [IO.File]::ReadAllText((Join-Path $state 'runner\current.txt'))
    $folder = Get-UpdateRunnerFolder
    foreach ($older in @((New-Tree 'a11' 11 $keysA),(New-Tree 'a12' 12 $keysA))) {
        Update-UpdateRunner $older -Create
        Require ([IO.File]::ReadAllText((Join-Path $state 'runner\current.txt')) -ceq $pointer -and (Get-UpdateRunnerFolder) -ceq $folder) 'A package older than the scheduled copy replaced it.'
        $selected = & {
            function Get-UpdateTrustFile { Join-Path (Get-UpdateRunnerFolder) 'windows\update-trust.json' }
            (Read-UpdateTrust).Keys[0].n
        }
        Require ($selected -ceq (ConvertFrom-UpdateTrust $keysB).Keys[0].n) 'Scheduling from an older package made a revoked key current.'
    }
    $current = Get-UpdateRunnerFolder
    function Get-RunnerState {
        $folder = Get-UpdateRunnerFolder
        return (@(Get-ChildItem -LiteralPath $folder -Recurse -File | ForEach-Object { "$($_.FullName) $(Get-UpdateFileHash $_.FullName)" }) | Sort-Object) -join "`n"
    }
    $before = Get-RunnerState
    $next = New-Tree 'b14' 14 $keysB
    $runnerKiller = Join-Path $work 'kill-runner.ps1'
    [IO.File]::WriteAllText($runnerKiller,(@'
function Invoke-UpdateCheckpoint([string]$Name) {
    if ($Name -ceq 'runner:windows\Interface.ps1') { [Diagnostics.Process]::GetCurrentProcess().Kill(); [Threading.Thread]::Sleep(60000) }
}
. '__HARNESS__'
Update-UpdateRunner '__TREE__'
'@).Replace('__HARNESS__',$harnessFile.Replace("'","''")).Replace('__TREE__',$next.Replace("'","''")))
    $ran = Invoke-UpdateChild $runnerKiller '' 120
    Require ($ran.ExitCode -ne 0) 'The refresh was not killed.'
    Require ((Get-UpdateRunnerFolder) -ceq $current -and (Get-RunnerState) -ceq $before) 'A kill during the refresh changed the copy the task runs.'
    Update-UpdateRunner $next
    Require ((Get-UpdateCodeInfo (Get-UpdateRunnerFolder)).Revision -eq 14) 'The refresh after a kill did not complete.'
    Require (@(Get-ChildItem -LiteralPath (Join-Path $state 'runner') -Directory).Count -eq 2) 'Old or half-made copies were not cleaned up.'
    Write-Host 'Scheduled copy tests passed.'

    # ---- A manager that loaded while scripts changed refuses; stop works although recovery fails
    Reset-World
    $root = Join-Path $base 'Alpha'
    $fake = Join-Path $work 'fakemanager'
    foreach ($name in (Get-ManagementFiles $repo)) {
        $path = Join-Path $fake $name.Replace('/','\')
        $null = [IO.Directory]::CreateDirectory((Split-Path $path))
        [IO.File]::Copy((Join-Path $repo $name),$path,$true)
    }
    Add-Content -LiteralPath (Join-Path $fake 'windows\UpdateCenter.ps1') -Value @'

function Assert-Root([string]$Path) {}
function Assert-Private($Path) {
    if ($env:RSI_TEST_STAMP -and $Path -eq $InstallRoot) { Set-UpdateGeneration $InstallRoot }
}
function Assert-ServerCredential($File) {}
function Test-InstalledManagementNewer { $false }
function Test-ManagementCurrent { $false }
function Get-ServerProcess {}
function Resolve-UpdatePending {}
function Get-Roles { [IO.File]::WriteAllText((Join-Path $InstallRoot 'acted.txt'),'admins') }
function Stop-Game { [IO.File]::WriteAllText((Join-Path $InstallRoot 'acted.txt'),'stop') }
function Get-Installations { @() }
function Get-EarlierSettings { [IO.File]::WriteAllText((Join-Path $InstallRoot 'acted.txt'),'repair') }
function Get-RestoreNotice([string]$Root) {}
function Undo-Restore([string]$Root) { [IO.File]::WriteAllText((Join-Path $Root 'acted.txt'),'undo') }
function Read-Host([string]$Prompt) {
    if ($Prompt -clike 'Type UNDO RESTORE * to continue') { return $Prompt.Substring(5,$Prompt.Length - 17) }
    Microsoft.PowerShell.Utility\Read-Host $Prompt
}
'@
    $null = [IO.Directory]::CreateDirectory((Join-Path $root 'management\update'))
    $acted = Join-Path $root 'acted.txt'
    $wrapper = Join-Path $work 'manager.ps1'
    function Invoke-Fake([string]$Action,[string]$Stamp) {
        [IO.File]::WriteAllText($wrapper,"function Assert-UpdateRecoverSafe(`$Root) {}`n`$env:RSI_TEST_STAMP = '$Stamp'`n& '$(Join-Path $fake 'Manage-RustServer.ps1')' $Action -InstallRoot '$root'")
        if ([IO.File]::Exists($acted)) { [IO.File]::Delete($acted) }
        return (Invoke-UpdateChild $wrapper '' 120)
    }
    $ran = Invoke-Fake 'admins' ''
    Require ([IO.File]::Exists($acted)) "Test setup: the stand-in manager does not act. $($ran.Output) $($ran.Errors)"
    $ran = Invoke-Fake 'admins' '1'
    Require (-not [IO.File]::Exists($acted) -and ("$($ran.Errors)$($ran.Output)" -replace '[\s|]','').Contains('wereupdatedwhilethiswas')) "A manager acted although the scripts changed before it had the lock. $($ran.Output) $($ran.Errors)"
    # Repairing damaged settings takes the manager lock on its own path, and checks the same.
    $settingsFile = Join-Path $root 'server-config.json'
    $settingsText = [IO.File]::ReadAllText($settingsFile)
    [IO.File]::WriteAllText($settingsFile,'{ damaged')
    $ran = Invoke-Fake 'edit' ''
    Require ([IO.File]::Exists($acted) -and [IO.File]::ReadAllText($acted) -ceq 'repair') "Test setup: the settings repair did not run. $($ran.Output) $($ran.Errors)"
    $ran = Invoke-Fake 'edit' '1'
    Require (-not [IO.File]::Exists($acted) -and ("$($ran.Errors)$($ran.Output)" -replace '[\s|]','').Contains('wereupdatedwhilethiswas')) "A settings repair acted although the scripts changed before it had the lock. $($ran.Output) $($ran.Errors)"
    [IO.File]::WriteAllText($settingsFile,$settingsText)
    # Undoing a cut-off restore takes the manager lock on its own path too.
    $pendingRestore = Join-Path $root 'restore-pending.json'
    [IO.File]::WriteAllText($pendingRestore,'{}')
    $ran = Invoke-Fake 'restore undo' ''
    Require ([IO.File]::Exists($acted) -and [IO.File]::ReadAllText($acted) -ceq 'undo') "Test setup: the restore undo did not run. $($ran.Output) $($ran.Errors)"
    $ran = Invoke-Fake 'restore undo' '1'
    Require (-not [IO.File]::Exists($acted) -and ("$($ran.Errors)$($ran.Output)" -replace '[\s|]','').Contains('wereupdatedwhilethiswas')) "A restore undo acted although the scripts changed before it had the lock. $($ran.Output) $($ran.Errors)"
    [IO.File]::Delete($pendingRestore)
    [IO.File]::WriteAllText((Get-UpdateJournalFile $root),'{"format":1,"kind":"update","phase":"applying","files":[{"path":"management/windows/Doctor.ps1","existed":true}]}')
    $ran = Invoke-Fake 'admins' ''
    Require (-not [IO.File]::Exists($acted) -and $ran.ExitCode -ne 0) 'An action ran although recovery failed.'
    $ran = Invoke-Fake 'stop' ''
    Require ([IO.File]::Exists($acted) -and [IO.File]::ReadAllText($acted) -ceq 'stop') "Stop did not work while recovery fails. $($ran.Output) $($ran.Errors)"
    Require (-not (Test-NoJournal 'Alpha')) 'A journal that could not be undone was removed.'
    Write-Host 'Generation and stop tests passed.'

    # ---- A kill at every step, then recovery
    $killer = Join-Path $work 'kill.ps1'
    [IO.File]::WriteAllText($killer,(@'
param([string]$At,[string]$Command)
function Invoke-UpdateCheckpoint([string]$Name) {
    if ($Name -ceq $At) { [Diagnostics.Process]::GetCurrentProcess().Kill(); [Threading.Thread]::Sleep(60000) }
}
. '__HARNESS__'
$key = $null
$script:web['https://updates.test/v1/update-index.json'] = [IO.File]::ReadAllBytes((Join-Path $work 'kill-index.json'))
$script:web['https://updates.test/v1/update-index.json.sig'] = [IO.File]::ReadAllBytes((Join-Path $work 'kill-index.json.sig'))
$script:web['https://updates.test/assets/2.0.0-rc.4.zip'] = [IO.File]::ReadAllBytes((Join-Path $work 'kill.zip'))
if ($Command -eq 'rollback') {
    $script:answers = [Collections.Generic.Queue[string]]::new([string[]]@('ROLLBACK'))
}
Invoke-UpdateCenterCommand @($Command) '__REPO__'
'@).Replace('__HARNESS__',$harnessFile.Replace("'","''")).Replace('__REPO__',$repo.Replace("'","''")))
    [IO.File]::WriteAllBytes((Join-Path $work 'kill.zip'),$plain)
    $killIndex = $utf8.GetBytes((Get-IndexText @(New-Release '2.0.0-rc.4' 12 $plain) @{recommended='2.0.0-rc.4'}))
    [IO.File]::WriteAllBytes((Join-Path $work 'kill-index.json'),$killIndex)
    [IO.File]::WriteAllBytes((Join-Path $work 'kill-index.json.sig'),(Get-Signature $killIndex))
    $shell = (Get-Process -Id $PID).Path
    function Invoke-Killed([string]$At,[string]$Command = 'install') {
        $start = [Diagnostics.ProcessStartInfo]::new()
        $start.FileName = $shell
        $start.Arguments = '-NoProfile -NonInteractive -ExecutionPolicy Bypass -File "' + $killer + '" "' + $At + '" ' + $Command
        $start.UseShellExecute = $false
        $start.CreateNoWindow = $true
        $start.RedirectStandardOutput = $true
        $start.RedirectStandardError = $true
        $process = [Diagnostics.Process]::Start($start)
        $out = $process.StandardOutput.ReadToEndAsync()
        $err = $process.StandardError.ReadToEndAsync()
        Require ($process.WaitForExit(180000)) "The process for $At did not end."
        Require ($process.ExitCode -ne 0) "The process was not killed at $At. $($out.Result) $($err.Result)"
    }
    function Assert-Recovered([string]$At,[string]$Code,[string]$Data) {
        $null = Run @('status')
        Require ((Get-CodeState 'Alpha') -ceq $Code) "After a kill at $At the scripts are neither as before nor complete."
        Require ((Get-DataState 'Alpha') -ceq $Data) "After a kill at $At data had changed."
        Require (Test-NoJournal 'Alpha') "After a kill at $At the journal is still there."
        foreach ($left in 'incoming','saving','recover.ps1') {
            Require (-not (Test-Path -LiteralPath (Join-Path $base "Alpha\management\update\$left"))) "After a kill at $At, $left was left behind."
        }
    }
    Reset-World
    $old = Get-CodeState 'Alpha'; $data = Get-DataState 'Alpha'
    Publish-Index @(New-Release '2.0.0-rc.4' 12 $plain) @{recommended='2.0.0-rc.4'}
    $null = Run @('install')
    $new = Get-CodeState 'Alpha'
    Require ($new -cne $old) 'The reference update changed nothing.'
    $planned = @((Read-UpdateJson (Join-Path $base 'Alpha\management\update\previous.json')).files | ForEach-Object path)
    Require ($planned[0] -ceq 'management/Manage-RustServer.ps1') 'The manager is not the first file to change.'
    Require ($planned.Count -ge 3) 'Too few files change for this test to mean anything.'

    $points = @('journal') + @($planned | ForEach-Object { "applied:$_" }) + @('healthy')
    foreach ($at in $points) {
        Reset-World
        Invoke-Killed $at
        Require (-not (Test-NoJournal 'Alpha')) "No journal was present after a kill at $at."
        Assert-Recovered $at $old $data
    }
    Reset-World
    Invoke-Killed 'committed'
    Assert-Recovered 'committed' $new $data
    Require ([IO.File]::Exists((Join-Path $base 'Alpha\management\update\previous.json'))) 'A committed update lost its rollback record.'

    # Between removing the older previous copy and renaming the new one into its place.
    Reset-World
    $null = [IO.Directory]::CreateDirectory((Join-Path $base 'Alpha\management\update\previous'))
    [IO.File]::WriteAllText((Join-Path $base 'Alpha\management\update\previous.json'),'{}')
    Invoke-Killed 'finalize'
    Require (-not (Test-Path -LiteralPath (Join-Path $base 'Alpha\management\update\previous'))) 'The kill was not between the two folder operations.'
    Assert-Recovered 'finalize' $new $data
    $script:answers = [Collections.Generic.Queue[string]]::new([string[]]@('ROLLBACK'))
    $null = Run @('rollback')
    Require ((Get-CodeState 'Alpha') -ceq $old) 'Rollback after a recovered finalize was not exact.'

    # A kill during the recovery itself.
    Reset-World
    Invoke-Killed "applied:$($planned[-1])"
    $script:web = @{}
    $killUndo = "undone:$($planned[-1])"
    Invoke-Killed $killUndo 'status'
    Assert-Recovered $killUndo $old $data

    # A kill during a rollback leaves the updated scripts, and the rollback can be repeated.
    Reset-World
    Publish-Index @(New-Release '2.0.0-rc.4' 12 $plain) @{recommended='2.0.0-rc.4'}
    $null = Run @('install')
    Invoke-Killed "applied:$($planned[-1])" 'rollback'
    Assert-Recovered 'rollback' $new $data
    $script:answers = [Collections.Generic.Queue[string]]::new([string[]]@('ROLLBACK'))
    $null = Run @('rollback')
    Require ((Get-CodeState 'Alpha') -ceq $old) 'A rollback repeated after a kill was not exact.'

    # The server's own manager undoes a half-applied update before it loads anything else.
    Reset-World
    Invoke-Killed "applied:$($planned[1])"
    $root = Join-Path $base 'Alpha'
    Require ((Get-CodeState 'Alpha') -cne $old) 'Nothing was half applied.'
    # due is what the scheduled wipe task runs; nobody has opened the Update Center.
    $wrapper = Join-Path $work 'due.ps1'
    # The folder is a stand-in outside LocalAppData, so its safety check is replaced here.
    [IO.File]::WriteAllText($wrapper,"function Assert-UpdateRecoverSafe(`$Root) {}`n& '$(Join-Path $root 'management\Manage-RustServer.ps1')' due -InstallRoot '$root'")
    $ran = Invoke-UpdateChild $wrapper '' 120
    Require ((Get-CodeState 'Alpha') -ceq $old -and (Test-NoJournal 'Alpha')) "The manager did not undo the interrupted update. $($ran.Output) $($ran.Errors)"
    Write-Host 'Interruption and recovery tests passed.'

    # ---- A package older than what the Update Center installed hands over and cannot downgrade
    Reset-World
    $root = Join-Path $base 'Alpha'
    $package = Join-Path $work 'oldpackage'
    foreach ($name in (Get-ManagementFiles $repo)) {
        $path = Join-Path $package $name.Replace('/','\')
        $null = [IO.Directory]::CreateDirectory((Split-Path $path))
        [IO.File]::Copy((Join-Path $repo $name),$path,$true)
    }
    $files = Get-CodeFiles '2.0.0-rc.3' 11
    foreach ($name in 'windows/Interface.ps1','windows/Common.ps1') { [IO.File]::WriteAllBytes((Join-Path $package $name.Replace('/','\')),$files[$name]) }
    Require (-not (Test-InstalledManagementNewer $root $package)) 'Equal versions counted as newer.'
    $newer = Get-CodeFiles '2.0.0-rc.4' 11
    [IO.File]::WriteAllBytes((Join-Path $root 'management\windows\Interface.ps1'),$newer['windows/Interface.ps1'])
    Require (Test-InstalledManagementNewer $root $package) 'A newer version with the same revision was not recognised.'
    Require (-not (Test-InstalledManagementNewer $root (Join-Path $root 'management'))) 'The installed scripts counted as newer than themselves.'
    & {
        function Test-ManagementCurrent { $false }
        Reject { Update-Management $root (Join-Path $package 'Manage-RustServer.ps1') 'alpha' } 'newer than this package'
    }
    [IO.File]::WriteAllText((Join-Path $root 'management\Manage-RustServer.ps1'),'param([Parameter(Position=0)]$Action,[string]$InstallRoot) Set-Content -LiteralPath (Join-Path $InstallRoot ''delegated.txt'') -Value $Action')
    Add-Content -LiteralPath (Join-Path $package 'windows\UpdateCenter.ps1') -Value "`nfunction Assert-Root([string]`$Path) {}`nfunction Assert-Private(`$Path) { if (`$env:RSI_TEST_REFUSE -and `"`$Path`".EndsWith(`$env:RSI_TEST_REFUSE)) { throw `"Unexpected permissions: `$Path`" } }"
    $null = & (Join-Path $package 'Manage-RustServer.ps1') status -InstallRoot $root 6>$null
    Require ([IO.File]::Exists((Join-Path $root 'delegated.txt')) -and ([IO.File]::ReadAllText((Join-Path $root 'delegated.txt'))).Trim() -ceq 'status') 'An older package did not hand over to the newer installed scripts.'
    $null = & (Join-Path $package 'Manage-RustServer.ps1') clone -InstallRoot $root 6>$null
    Require (([IO.File]::ReadAllText((Join-Path $root 'delegated.txt'))).Trim() -ceq 'clone') 'An older package would clone with its own older scripts.'
    foreach ($unsafe in @('\management',('management'+[char]92+'windows'),'Common.ps1','UpdateCenter.ps1')) {
        [IO.File]::Delete((Join-Path $root 'delegated.txt'))
        $env:RSI_TEST_REFUSE = $unsafe.Replace([char]92,[IO.Path]::DirectorySeparatorChar)
        try { Reject { & (Join-Path $package 'Manage-RustServer.ps1') status -InstallRoot $root 6>$null } 'Unexpected permissions' }
        finally { $env:RSI_TEST_REFUSE = $null }
        Require (-not [IO.File]::Exists((Join-Path $root 'delegated.txt'))) "Delegated although $unsafe is not private."
        [IO.File]::WriteAllText((Join-Path $root 'delegated.txt'),'clone')
    }
    Reject { Install-Launchers $root (Join-Path $package 'Manage-RustServer.ps1') } 'newer than this package'
    Reset-World
    $root = Join-Path $base 'Alpha'
    $null = [IO.Directory]::CreateDirectory((Join-Path $root 'management\update'))
    [IO.File]::WriteAllText((Get-UpdateJournalFile $root),'{}')
    Reject { Install-Launchers $root (Join-Path $package 'Manage-RustServer.ps1') } 'was interrupted'
    Write-Host 'Older package tests passed.'

    # ---- A manual upgrade from a package of the same revision keeps rotated keys; a newer package brings its own
    foreach ($case in @(@(11,$true,$false),@(12,$false,$false),@(12,$true,$true))) {
        Reset-World
        $root = Join-Path $base 'Alpha'
        $rotatedKeys = Get-TrustText $otherKey
        [IO.File]::WriteAllText((Join-Path $root 'management\windows\update-trust.json'),$rotatedKeys)
        $from = Join-Path $work "package$($case[0])"
        $files = Get-CodeFiles '2.0.0-rc.4' $case[0]
        if ($case[2]) { $files['windows/update-trust.json'] = $utf8.GetBytes('{"format":1,"keys":[],"sources":[]}') }
        foreach ($name in $files.Keys) {
            $path = Join-Path $from $name.Replace('/','\')
            $null = [IO.Directory]::CreateDirectory((Split-Path $path))
            [IO.File]::WriteAllBytes($path,$files[$name])
        }
        & {
            function Get-ServerProcess {}
            function Get-OpenLaunchers {}
            function Read-Host { param($Prompt) 'UPGRADE alpha' }
            Update-Management $root (Join-Path $from 'Manage-RustServer.ps1') 'alpha' 6>$null
        }
        $kept = [IO.File]::ReadAllText((Join-Path $root 'management\windows\update-trust.json'))
        Require (($kept -ceq $rotatedKeys) -eq $case[1]) "A package of revision $($case[0]) handled the installed keys wrongly."
        Require (Test-ManagementCurrent $root (Join-Path $from 'Manage-RustServer.ps1')) 'Different keys made the same scripts look different.'
    }
    # ---- An installation that has no keys takes them from a package of the same revision, even if nothing else differs
    Reset-World
    $root = Join-Path $base 'Alpha'
    $from = Join-Path $work 'package-first-keys'
    [IO.File]::WriteAllText((Join-Path $root 'management\windows\update-trust.json'),'{"format":1,"keys":[],"sources":[]}')
    $files = Get-CodeFiles '2.0.0-rc.4' 11
    $files['windows/update-trust.json'] = $utf8.GetBytes('{"format":1,"keys":[],"sources":[]}')
    foreach ($name in $files.Keys) {
        $path = Join-Path $from $name.Replace('/','\')
        $null = [IO.Directory]::CreateDirectory((Split-Path $path))
        [IO.File]::WriteAllBytes($path,$files[$name])
    }
    foreach ($pass in 1,2) {
        & {
            function Get-ServerProcess {}
            function Get-OpenLaunchers {}
            function Read-Host { param($Prompt) 'UPGRADE alpha' }
            Update-Management $root (Join-Path $from 'Manage-RustServer.ps1') 'alpha' 6>$null
        }
        $kept = Join-Path $root 'management\windows\update-trust.json'
        if ($pass -eq 1) {
            Require (-not (Test-UpdateTrustKeyed $kept)) 'The keyless package did not leave a keyless installation.'
            Require (Test-ManagementCurrent $root (Join-Path $from 'Manage-RustServer.ps1')) 'A keyless package looked different from itself.'
            [IO.File]::WriteAllText((Join-Path $from 'windows\update-trust.json'),$trustText)
            Require (-not (Test-ManagementCurrent $root (Join-Path $from 'Manage-RustServer.ps1'))) 'A package that brings the first signing keys was called nothing to upgrade.'
            Start-Sleep -Milliseconds 20
        } else {
            Require ([IO.File]::ReadAllText($kept) -ceq $trustText) 'An installation without keys did not take the keys of a same-revision package.'
        }
    }
    Write-Host 'Manual upgrade key tests passed.'

    # ---- The keys in force are those of the highest revision, wherever that copy is
    Reset-World
    $null = Initialize-UpdateState
    $alphaTools = Join-Path $base 'Alpha\management'
    function Get-TrustKey([string]$Text) { (ConvertFrom-UpdateTrust $Text).Keys[0].n }
    function Read-TrustAs([string]$Tree) {
        & {
            function Get-UpdateTrustFile { Join-Path $Tree 'windows\update-trust.json' }
            (Read-UpdateTrust).Keys[0].n
        }
    }
    function Set-ServerCode([int]$Revision,[string]$Trust) {
        $files = Get-CodeFiles '2.0.0-rc.4' $Revision
        foreach ($name in 'windows/Common.ps1','windows/Interface.ps1') { [IO.File]::WriteAllBytes((Join-Path $alphaTools $name.Replace('/','\')),$files[$name]) }
        [IO.File]::WriteAllText((Join-Path $alphaTools 'windows\update-trust.json'),$Trust)
    }
    $rotated = Join-Path $state 'trust.json'
    Write-UpdateJson $rotated ([ordered]@{revision=11; trust=$keysA})
    Require ((Read-TrustAs (New-Tree 'own12' 12 $keysB)) -ceq (Get-TrustKey $keysB)) 'A newer copy did not use its own keys.'
    # A copy left behind, such as the scheduled one, while a server was upgraded by hand.
    Set-ServerCode 12 $keysB
    Require ((Read-TrustAs (New-Tree 'own11' 11 $keysA)) -ceq (Get-TrustKey $keysB)) 'A server upgraded by hand did not bring its newer keys into force.'
    Write-UpdateJson $rotated ([ordered]@{revision=13; trust=$keysB})
    Set-ServerCode 12 $keysA
    Require ((Read-TrustAs (New-Tree 'own11b' 11 $keysA)) -ceq (Get-TrustKey $keysB)) 'A server copy of a lower revision than the recorded keys won.'
    Set-ServerCode 14 $none
    Require ((Read-TrustAs (New-Tree 'own11c' 11 $keysA)) -ceq (Get-TrustKey $keysB)) 'A newer copy without keys removed the keys in force.'
    Set-ServerCode 14 $keysA
    $notPrivate = & {
        function Assert-Private($Path) { if ("$Path".StartsWith((Join-Path $base 'Alpha'))) { throw "Unexpected permissions: $Path" } }
        Read-TrustAs (New-Tree 'own11d' 11 $keysA)
    }
    Require ($notPrivate -ceq (Get-TrustKey $keysB)) 'The keys of a server folder that is not private were used.'
    Require ((Read-TrustAs (New-Tree 'own11e' 11 $keysA)) -ceq (Get-TrustKey $keysA)) 'The newest server copy did not win.'
    # A copy with an interrupted update waiting to be put right may be half old and half new, so it is not read.
    $null = [IO.Directory]::CreateDirectory((Join-Path $alphaTools 'update'))
    [IO.File]::WriteAllText((Get-UpdateJournalFile (Join-Path $base 'Alpha')),'{}')
    Require ((Read-TrustAs (New-Tree 'own11f' 11 $keysA)) -ceq (Get-TrustKey $keysB)) 'The keys of a server copy with an interrupted update were used.'
    Remove-UpdateItem (Join-Path $alphaTools 'update')
    Write-Host 'Highest-revision key tests passed.'

    # ---- A manual upgrade to a newer revision records its keys and refreshes the scheduled copy
    Reset-World
    $null = Initialize-UpdateState
    $root = Join-Path $base 'Alpha'
    Update-UpdateRunner (New-Tree 'run11' 11 $keysA) -Create
    Write-UpdateJson (Join-Path $state 'trust.json') ([ordered]@{revision=11; trust=$keysA})
    # The newer package no longer trusts the first key, as after a theft of it.
    $from = New-Tree 'revoke12' 12 $keysB
    & {
        function Get-ServerProcess {}
        function Get-OpenLaunchers {}
        function Read-Host { param($Prompt) 'UPGRADE alpha' }
        Update-Management $root (Join-Path $from 'Manage-RustServer.ps1') 'alpha' 6>$null 3>$null
    }
    $recorded = Read-UpdateJson (Join-Path $state 'trust.json')
    Require ($recorded.revision -eq 12 -and [string]$recorded.trust -ceq $keysB) 'A manual upgrade to a newer revision did not record its keys.'
    Require ((Get-UpdateCodeInfo (Get-UpdateRunnerFolder)).Revision -eq 12 -and (Get-RunnerTrust) -ceq $keysB) 'The scheduled copy kept the old code and keys after a manual upgrade.'
    Require ((Read-TrustAs (Get-UpdateRunnerFolder)) -ceq (Get-TrustKey $keysB)) 'The scheduled copy still trusts the revoked key.'
    Require ((Run @('history')).Contains('installed outside the Update Center')) 'Recording the keys is not in the history.'
    # Installing launchers again from an older package records nothing and leaves the scheduled copy.
    $pointer = [IO.File]::ReadAllText((Join-Path $state 'runner\current.txt'))
    Register-UpdateInstall (New-Tree 'back11' 11 $keysA)
    Require ([IO.File]::ReadAllText((Join-Path $state 'runner\current.txt')) -ceq $pointer -and (Read-UpdateJson (Join-Path $state 'trust.json')).revision -eq 12) 'An older copy changed the recorded keys or the scheduled copy.'
    # Where the Update Center was never used, a new install creates nothing.
    Remove-UpdateItem $state
    Register-UpdateInstall (New-Tree 'fresh13' 13 $keysB)
    Require (-not [IO.Directory]::Exists($state)) 'A new install created Update Center state.'
    Write-Host 'Manual upgrade recording tests passed.'

    # ---- Keys carried over to newer code keep the revision they came with
    # A server left on revision 11 with the first key, after release 12 replaced that key (as after a theft),
    # is upgraded by hand from a package of revision 13 that has no keys. The first key must not come back.
    Reset-World
    $null = Initialize-UpdateState
    $root = Join-Path $base 'Alpha'
    Update-UpdateRunner (New-Tree 'rv-run12' 12 $keysB) -Create
    Write-UpdateJson (Join-Path $state 'trust.json') ([ordered]@{revision=12; trust=$keysB})
    $from = New-Tree 'rv-keyless13' 13 $none
    & {
        function Get-ServerProcess {}
        function Get-OpenLaunchers {}
        function Read-Host { param($Prompt) 'UPGRADE alpha' }
        Update-Management $root (Join-Path $from 'Manage-RustServer.ps1') 'alpha' 6>$null 3>$null
    }
    Require ((Get-UpdateCodeInfo (Join-Path $root 'management')).Revision -eq 13) 'The manual upgrade did not install the newer code.'
    $recorded = Read-UpdateJson (Join-Path $state 'trust.json')
    Require ($recorded.revision -eq 12 -and [string]$recorded.trust -ceq $keysB) 'Keys carried over to newer code were recorded as keys of that code.'
    Require ((Get-RunnerTrust) -ceq $keysB) 'The scheduled copy took keys that a newer release had replaced.'
    Require ((Read-TrustAs (Get-UpdateRunnerFolder)) -ceq (Get-TrustKey $keysB)) 'The scheduled copy trusts a key that a newer release had replaced.'
    Require ((Read-TrustAs (Join-Path $root 'management')) -ceq (Get-TrustKey $keysB)) 'The upgraded server trusts a key that a newer release had replaced.'
    Require ([IO.File]::ReadAllText((Join-Path $root 'management\windows\update-trust.json')) -ceq $keysB) 'The upgrade did not carry over the keys in force.'
    Require ((Get-UpdateTrustRevision (Join-Path $root 'management')) -eq 12) 'Carried-over keys do not count with the revision they came with.'
    Require ((Get-UpdateTrustRevision (Get-UpdateRunnerFolder)) -eq 12) 'The scheduled copy credits its keys with the revision of its code.'
    # Where nothing else is recorded, the server's own keys are carried over, still with their own revision,
    # so a copy of release 12 installed later on another server wins over them.
    Reset-World @('Alpha','Bravo')
    $from = New-Tree 'rv-keyless13b' 13 $none
    & {
        function Get-ServerProcess {}
        function Get-OpenLaunchers {}
        function Read-Host { param($Prompt) 'UPGRADE alpha' }
        Update-Management $root (Join-Path $from 'Manage-RustServer.ps1') 'alpha' 6>$null 3>$null
    }
    Require ([IO.File]::ReadAllText((Join-Path $root 'management\windows\update-trust.json')) -ceq $keysA) 'The upgrade did not keep the installed keys.'
    Require ((Get-UpdateTrustRevision (Join-Path $root 'management')) -eq 11) 'Keys kept from revision 11 count with a newer revision.'
    # Copying those scripts to another server (clone, launchers, or an upgrade from this server's copy) keeps
    # the revision the keys came with.
    $copyRoot = Join-Path $base 'Copied'
    [IO.Directory]::CreateDirectory($copyRoot) | Out-Null
    Install-Launchers $copyRoot (Join-Path $root 'management\Manage-RustServer.ps1') 6>$null 3>$null
    Require ([IO.File]::ReadAllText((Join-Path $copyRoot 'management\windows\update-trust.json')) -ceq $keysA) 'Copied scripts did not keep their keys.'
    Require ((Get-UpdateTrustRevision (Join-Path $copyRoot 'management')) -eq 11) 'Keys copied from another server count with the revision of the code beside them.'
    Remove-UpdateItem $copyRoot
    $bravoTools = Join-Path $base 'Bravo\management'
    $files = Get-CodeFiles '2.0.0-rc.4' 12
    foreach ($name in 'windows/Common.ps1','windows/Interface.ps1') { [IO.File]::WriteAllBytes((Join-Path $bravoTools $name.Replace('/','\')),$files[$name]) }
    [IO.File]::WriteAllText((Join-Path $bravoTools 'windows\update-trust.json'),$keysB)
    Require ((Read-TrustAs (Join-Path $root 'management')) -ceq (Get-TrustKey $keysB)) 'Keys carried over from revision 11 won over the keys of revision 12.'
    # A mark that speaks for other keys does not apply to them, and a damaged mark never lets keys win.
    [IO.File]::WriteAllText((Join-Path $root 'management\windows\update-trust.json'),$keysB)
    Require ((Get-UpdateTrustRevision (Join-Path $root 'management')) -eq 13) 'A mark left for other keys lowered the revision of new keys.'
    [IO.File]::WriteAllText((Join-Path $root 'management\windows\update-trust.revision'),'twelve')
    Require ((Get-UpdateTrustRevision (Join-Path $root 'management')) -eq 0) 'A damaged mark did not stop the keys from winning.'
    # The scheduled copy refreshed from a package without keys keeps its keys with their own revision, so a
    # server copy of the newer code with its own keys wins over them.
    Reset-World
    $null = Initialize-UpdateState
    Update-UpdateRunner (New-Tree 'rv-run12b' 12 $keysB) -Create
    Update-UpdateRunner (New-Tree 'rv-none13' 13 $none) -Create
    Require ((Get-UpdateCodeInfo (Get-UpdateRunnerFolder)).Revision -eq 13 -and (Get-RunnerTrust) -ceq $keysB) 'The scheduled copy lost its keys to a package without keys.'
    $files = Get-CodeFiles '2.0.0-rc.4' 13
    foreach ($name in 'windows/Common.ps1','windows/Interface.ps1') { [IO.File]::WriteAllBytes((Join-Path $alphaTools $name.Replace('/','\')),$files[$name]) }
    Require ((Read-TrustAs (Get-UpdateRunnerFolder)) -ceq (Get-TrustKey $keysA)) 'Keys kept from revision 12 won over the keys of revision 13.'
    Write-Host 'Carried-over key revision tests passed.'

    # ---- Recording a manual upgrade waits for another Update Center operation, or leaves it to the next one
    Reset-World
    $null = Initialize-UpdateState
    $root = Join-Path $base 'Alpha'
    Update-UpdateRunner (New-Tree 'lk-run11' 11 $keysA) -Create
    Write-UpdateJson (Join-Path $state 'trust.json') ([ordered]@{revision=11; trust=$keysA})
    $from = New-Tree 'lk-12' 12 $keysB
    $other = [IO.File]::Open((Join-Path $state 'update.lock'),'OpenOrCreate','ReadWrite','None')
    try {
        $said = & {
            function Get-ServerProcess {}
            function Get-OpenLaunchers {}
            function Get-UpdateLockTries { 1 }
            function Read-Host { param($Prompt) 'UPGRADE alpha' }
            Update-Management $root (Join-Path $from 'Manage-RustServer.ps1') 'alpha' 6>&1 3>&1 | Out-String -Width 4096
        }
    } finally { $other.Dispose() }
    Require ($said.Contains('recorded by the next Update Center command')) "A busy Update Center was not reported: $said"
    Require ((Read-UpdateJson (Join-Path $state 'trust.json')).revision -eq 11 -and (Get-UpdateCodeInfo (Get-UpdateRunnerFolder)).Revision -eq 11) 'Keys were recorded while another Update Center operation was running.'
    $null = Run @('status')
    $recorded = Read-UpdateJson (Join-Path $state 'trust.json')
    Require ($recorded.revision -eq 12 -and [string]$recorded.trust -ceq $keysB) 'The next Update Center command did not record the keys of the manual upgrade.'
    Require ((Get-UpdateCodeInfo (Get-UpdateRunnerFolder)).Revision -eq 12 -and (Get-RunnerTrust) -ceq $keysB) 'The next Update Center command did not refresh the scheduled copy.'
    Require (-not [IO.File]::Exists((Join-Path $state 'record-pending'))) 'The pending recording was left behind.'
    # The marker stays while a server is skipped or fails, or when a manual upgrade writes it again meanwhile.
    $marker = Join-Path $state 'record-pending'
    $journal = Get-UpdateJournalFile $root
    [IO.File]::WriteAllText($marker,'pending first')
    [IO.Directory]::CreateDirectory((Split-Path $journal)) | Out-Null
    [IO.File]::WriteAllText($journal,'{}')
    $said = Sync-UpdateServerInstalls 3>&1 | Out-String -Width 4096
    Require ([IO.File]::Exists($marker)) 'The pending recording was removed while a server had an interrupted update.'
    Require ($said.Contains('next Update Center command tries again')) "A skipped server was not reported: $said"
    [IO.File]::Delete($journal)
    $said = & { function Sync-UpdateInstall { throw 'disk full' }; Sync-UpdateServerInstalls 3>&1 | Out-String -Width 4096 }
    Require ([IO.File]::Exists($marker) -and $said.Contains('disk full')) "The pending recording was removed after a server failed: $said"
    & { function Sync-UpdateInstall { [IO.File]::WriteAllText((Join-Path $state 'record-pending'),'pending second') }; Sync-UpdateServerInstalls 3>$null }
    Require ([IO.File]::Exists($marker) -and [IO.File]::ReadAllText($marker) -ceq 'pending second') 'A marker written again during the recording was removed.'
    Sync-UpdateServerInstalls 3>$null
    Require (-not [IO.File]::Exists($marker)) 'The pending recording was left behind after every server was recorded.'
    # A server on a release without keys does not hold the marker back, even where the permission check
    # needs each file to exist.
    $bare = Join-Path $base 'Bare'
    [IO.Directory]::CreateDirectory((Join-Path $bare 'management\windows')) | Out-Null
    [IO.File]::WriteAllText($marker,'pending bare')
    $said = & {
        function Get-UpdateServers { [pscustomobject]@{Name='bare'; Root=$bare} }
        function Assert-Private($Path) { $null = Get-Item -LiteralPath $Path -ErrorAction Stop }
        Sync-UpdateServerInstalls 3>&1 | Out-String -Width 4096
    }
    Require (-not [IO.File]::Exists($marker)) "A server without keys held back the pending recording: $said"
    # A copy that is there but cannot be read is not taken as one without keys: the marker stays.
    [IO.File]::WriteAllText((Join-Path $bare 'management\windows\update-trust.json'),'{"format":1,"keys":[{"id":')
    [IO.File]::WriteAllText($marker,'pending damaged')
    $said = & {
        function Get-UpdateServers { [pscustomobject]@{Name='bare'; Root=$bare} }
        Sync-UpdateServerInstalls 3>&1 | Out-String -Width 4096
    }
    Require ([IO.File]::Exists($marker) -and $said.Contains('cannot be read')) "A damaged key file was taken as one without keys: $said"
    # A concurrent repair must not hide a failed first read and clear the pending marker.
    $said = & {
        $script:attempts = 0
        function Get-UpdateServers { [pscustomobject]@{Name='bare'; Root=$bare} }
        function ConvertFrom-UpdateTrust([string]$Text) {
            $script:attempts++
            if ($script:attempts -eq 1) { throw 'temporary trust read failure' }
            [pscustomobject]@{Keys=@('new')}
        }
        Sync-UpdateServerInstalls 3>&1 | Out-String -Width 4096
    }
    Require ($script:attempts -eq 1 -and [IO.File]::Exists($marker) -and $said.Contains('temporary trust read failure')) 'A second read hid an earlier trust error.'
    # A second failure between the server scan and registration must also keep the marker.
    $said = & {
        function Get-UpdateServers { [pscustomobject]@{Name='alpha'; Root=$root} }
        function Get-UpdateTreeFiles($Folder) { throw 'temporary tree read failure' }
        Sync-UpdateServerInstalls 3>&1 | Out-String -Width 4096
    }
    Require ([IO.File]::Exists($marker) -and $said.Contains('temporary tree read failure')) 'An incomplete registration cleared the pending marker.'
    # Never record different content under the checked revision.
    $said = & {
        function Get-UpdateServers { [pscustomobject]@{Name='alpha'; Root=$root} }
        function Get-UpdateServerTrust([string]$Root,[switch]$Strict) {
            [pscustomobject]@{Revision=12; Text='changed before recording'}
        }
        Sync-UpdateServerInstalls 3>&1 | Out-String -Width 4096
    }
    Require ([IO.File]::Exists($marker) -and $said.Contains('metadata changed')) 'A changed key file lost its pending marker.'
    # A copy that is complete and simply has no keys still lets the marker go.
    [IO.File]::WriteAllText((Join-Path $bare 'management\windows\update-trust.json'),'{"format":1,"keys":[],"sources":[]}')
    & { function Get-UpdateServers { [pscustomobject]@{Name='bare'; Root=$bare} }; Sync-UpdateServerInstalls 3>$null }
    Require (-not [IO.File]::Exists($marker)) 'A key file without keys held back the pending recording.'
    # A marker that cannot be read is kept rather than taken as unchanged.
    [IO.File]::WriteAllText($marker,'pending unreadable')
    & { function Get-UpdateRecordMark { $null }; Sync-UpdateServerInstalls 3>$null }
    Require ([IO.File]::Exists($marker)) 'An unreadable pending marker was removed.'
    Sync-UpdateServerInstalls 3>$null
    Require (-not [IO.File]::Exists($marker)) 'The pending recording was left behind after a readable pass.'
    # A lock that cannot be opened for another reason is reported as it is, not as a busy Update Center.
    $script:slept = 0
    $said = & {
        function Initialize-UpdateState { throw 'Unexpected permissions on private files.' }
        function Start-Sleep { $script:slept++ }
        Register-UpdateInstall (Join-Path $root 'management') 3>&1 | Out-String -Width 4096
    }
    Require ($said.Contains('Unexpected permissions on private files.') -and -not $said.Contains('Another Update Center operation')) "A lock error was reported as a busy Update Center: $said"
    Require ($script:slept -eq 0) 'A lock error that is not a busy lock was retried.'
    Require ([IO.File]::Exists($marker)) 'A lock error did not leave the recording to the next Update Center command.'
    Remove-UpdateItem $marker
    Write-Host 'Manual upgrade recording lock tests passed.'

    # ---- An install that needs no restart never moves the scheduled copy back
    Reset-World
    $null = Initialize-UpdateState
    Update-UpdateRunner (New-Tree 'ahead14' 14 $keysB) -Create
    $pointer = [IO.File]::ReadAllText((Join-Path $state 'runner\current.txt'))
    Update-UpdateRunner (New-Tree 'older12' 12 $keysA)
    Require ([IO.File]::ReadAllText((Join-Path $state 'runner\current.txt')) -ceq $pointer -and (Get-RunnerTrust) -ceq $keysB) 'An older release replaced the scheduled copy.'
    Update-UpdateRunner (New-Tree 'same14' 14 $keysA)
    Require ((Get-UpdateCodeInfo (Get-UpdateRunnerFolder)).Revision -eq 14 -and (Get-RunnerTrust) -ceq $keysB) 'A release of the same revision replaced the keys of the scheduled copy.'
    Publish-Index @(New-Release '2.0.0-rc.4' 12 $plain) @{recommended='2.0.0-rc.4'}
    $said = Run @('install')
    Require ($said.Contains('Alpha: updated.')) "The install did not run: $said"
    Require ((Get-UpdateCodeInfo (Get-UpdateRunnerFolder)).Revision -eq 14 -and (Get-RunnerTrust) -ceq $keysB) 'An install moved the scheduled copy back to older code and keys.'
    Write-Host 'Scheduled copy downgrade tests passed.'
} finally {
    $key.Dispose()
    $otherKey.Dispose()
    try { [IO.Directory]::Delete($work,$true) } catch { Write-Warning "Could not remove $work" }
}
foreach ($check in $skipped) { Write-Host "Skipped on this platform: $check" }
Write-Host 'Update Center tests passed.'
