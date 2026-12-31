# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2023-2026 WildCat Studio
# Maintain Rust servers that live somewhere else: SSH hosts and Pterodactyl panels. The same profiles,
# checks and limits as remote/rustremote.py. See docs/REMOTE.md. Nothing here installs software on the
# server, uses RCON, or relaxes the host key or TLS checks.

$RemoteTypes = @('ssh-linux','ssh-windows','pterodactyl','sftp','amp')
$RemoteReserved = @('list','add','remove','key','setup','menu')
$SshActions = @('status','start','stop','restart','logs','backup','snapshots','verify','check','update','doctor','network',
    'players','cleanup','wipe','restore','config','map','plugins','framework')
$RemoteCapabilities = @{
    'ssh-linux' = $SshActions; 'ssh-windows' = $SshActions
    'pterodactyl' = @('status','start','stop','restart','console','backups','backup','plugins','plugin-put','plugin-delete','files','download','upload','backup-download','backup-restore')
    'sftp' = @('files','download','upload','plugins','plugin-put','plugin-delete')
    'amp' = @('status','start','stop','restart','console','backup','backups')
}
# Every profile can also be asked what it can do, and what became of a change whose outcome is unknown.
$RemoteLooks = @('capabilities','recheck')
foreach ($type in @($RemoteCapabilities.Keys)) { $RemoteCapabilities[$type] = @($RemoteCapabilities[$type]) + $RemoteLooks }
# The other computer is never handed this computer's SSH keys or screen.
$NoForwarding = @('-o','ForwardAgent=no','-o','ForwardX11=no')
$OddAnswer = 'The panel answered in a form not understood.'
# AMP's state numbers, as published for its API. Any other number is shown as it is.
$AmpStates = @{0='Stopped'; 5='Pre-start'; 7='Configuring'; 10='Starting'; 20='Ready'; 30='Restarting'; 40='Stopping'; 45='Preparing for sleep'; 50='Sleeping'; 60='Waiting'; 70='Installing'; 75='Updating'; 80='Awaiting input'; 100='Failed'; 200='Suspended'; 250='Maintenance'; 999='Indeterminate'}
$PluginFolders = @{oxide='/oxide/plugins'; carbon='/carbon/plugins'}
$PluginLimit = 1MB
$FileLimit = 64MB; $PanelUploadLimit = 1MB
$BackupLimit = 4GB
$BackupId = '\A[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}\z'
$RemoteChanges = @('upload','start','stop','restart','backup','console','update','wipe','restore','cleanup','config','map','plugins','framework','plugin-put','plugin-delete','backup-restore')

function Assert-Remote([bool]$Ok,[string]$Message) { if (-not $Ok) { throw $Message } }
function Get-RemoteHome { if ($env:RUST_REMOTE_HOME) { $env:RUST_REMOTE_HOME } else { Join-Path $env:LOCALAPPDATA 'WildCatRustRemote' } }

# Text from the other side, fit to print.
function Get-Printable($Text) { return ([string]$Text -replace '[^\x20-\x7e]','') }
function Get-Field($Object,[string]$Name) { if ($Object) { $property = $Object.PSObject.Properties[$Name]; if ($property) { return $property.Value } } }
# A count from a panel, or a refusal.
function Get-Number($Value) {
    Assert-Remote (($Value -is [int] -or $Value -is [long] -or $Value -is [decimal]) -and $Value -ge 0 -and $Value -le [long]::MaxValue) $OddAnswer
    return [long]$Value
}
# The attribute records of a panel listing, or a refusal.
function Get-Listed($Value) {
    Assert-Remote ($Value -is [Management.Automation.PSCustomObject]) $OddAnswer
    if (-not $Value.PSObject.Properties['data']) { return }
    Assert-Remote ($Value.data -is [array]) $OddAnswer
    foreach ($row in $Value.data) {
        $attributes = Get-Field $row 'attributes'
        Assert-Remote ($attributes -is [Management.Automation.PSCustomObject]) $OddAnswer
        $attributes
    }
}

# A change is noted before it is sent and the note is dropped when its outcome is known. An IOException, an
# interruption or a killed client leaves it: the change may have happened. Anything else thrown is a definite refusal.
function Read-RemotePending {
    $file = Join-Path (Get-RemoteHome) 'remote-pending.json'
    $all = [ordered]@{}
    if (Test-Path -LiteralPath $file) {
        $data = Get-Content -LiteralPath $file -Raw -Encoding UTF8 | ConvertFrom-Json
        foreach ($property in $data.PSObject.Properties) { $all[$property.Name] = $property.Value }
    }
    return $all
}
function Get-RemotePending([string]$Name) { $all = Read-RemotePending; if ($all.Contains($Name)) { return $all[$Name] } }
function Set-RemotePending([string]$Name,$Record) {
    $all = Read-RemotePending
    if ($null -eq $Record -and -not $all.Contains($Name)) { return }
    $all.Remove($Name)
    if ($null -ne $Record) { $all[$Name] = $Record }
    $place = Get-RemoteHome
    $null = New-Item -ItemType Directory -Path $place -Force
    [IO.File]::WriteAllText((Join-Path $place 'remote-pending.json'),($all | ConvertTo-Json -Depth 5),(New-Object Text.UTF8Encoding $false))
}
function Get-Now { return [long][Math]::Floor(([DateTime]::UtcNow - [DateTime]'1970-01-01').TotalSeconds) }
function Invoke-Change([string]$Name,[string]$Action,[hashtable]$Detail,[scriptblock]$Do) {
    $earlier = Get-RemotePending $Name
    $record = [ordered]@{action=$Action; time=(Get-Now)}
    foreach ($field in $Detail.Keys) { $record[$field] = $Detail[$field] }
    Set-RemotePending $Name $record
    try { $null = & $Do }
    catch { if ($_.Exception -isnot [IO.IOException]) { Set-RemotePending $Name $earlier }; throw }
    Set-RemotePending $Name $null
}

# Stops a program this client started, together with the ssh it started itself, and nothing else.
function Stop-OwnProcess($Process) {
    try {
        if ($Process.HasExited) { return }
        # PowerShell 7 can do this itself.
        if ($Process.GetType().GetMethod('Kill',[type[]]@([bool]))) { $Process.Kill($true) }
        else {
            # Windows PowerShell 5.1: find the children while their parent still holds its number. A process
            # started before its supposed parent only has an old, reused number and is left alone.
            $found = @(); $queue = @([pscustomobject]@{Id=$Process.Id; Started=$Process.StartTime})
            while ($queue.Count) {
                $parent = $queue[0]; $queue = @($queue | Select-Object -Skip 1)
                foreach ($child in @(Get-CimInstance Win32_Process -Filter "ParentProcessId=$($parent.Id)" -ErrorAction SilentlyContinue)) {
                    if ($child.CreationDate -lt $parent.Started) { continue }
                    $entry = [pscustomobject]@{Id=[int]$child.ProcessId; Started=$child.CreationDate}
                    $found += $entry; $queue += $entry
                }
            }
            $Process.Kill()
            foreach ($entry in $found) {
                $child = Get-Process -Id $entry.Id -ErrorAction SilentlyContinue
                if ($child -and [Math]::Abs(($child.StartTime - $entry.Started).TotalSeconds) -lt 1) { Stop-Process -InputObject $child -Force -ErrorAction SilentlyContinue }
            }
        }
        $null = $Process.WaitForExit(10000)
    } catch { Write-Warning "A program started for the connection may still be running: $($_.Exception.Message)" }
}

function Test-RemoteName([string]$Name) { return $Name -cmatch '\A[a-z]([a-z0-9-]{0,22}[a-z0-9])?\z' }

# Checked copy of what the user typed. Only these fields are ever kept.
function Get-PanelAddress([string]$Url) {
    $uri = $null
    Assert-Remote ([Uri]::TryCreate($Url,[UriKind]::Absolute,[ref]$uri) -and $uri.Scheme -eq 'https' -and $uri.Host -cmatch '\A[A-Za-z0-9][A-Za-z0-9.-]{0,252}\z' -and
        -not $uri.UserInfo -and $uri.AbsolutePath -eq '/' -and -not $uri.Query -and -not $uri.Fragment) 'The panel address must be a plain https address such as https://panel.example.com'
    if ($uri.IsDefaultPort) { return "https://$($uri.Host)" } else { return "https://$($uri.Host):$($uri.Port)" }
}

function Get-RemoteProfile([string]$Type,[hashtable]$Fields) {
    Assert-Remote ($Type -cin $RemoteTypes) "The type must be one of: $($RemoteTypes -join ', ')."
    if ($Type -eq 'amp') {
        $shown = Get-PanelAddress ([string]$Fields['url'])
        Assert-Remote ([string]$Fields['user'] -cmatch '\A[A-Za-z0-9_][A-Za-z0-9_.@-]{0,63}\z') 'Give the AMP account name to sign in as.'
        $instance = [string]$Fields['instance']
        Assert-Remote (-not $instance -or $instance -cmatch '\A[A-Za-z0-9][A-Za-z0-9-]{0,63}\z') 'The instance is the id AMP shows for the server, letters, digits and hyphens. Leave it empty for a panel of one server.'
        return [ordered]@{type=$Type; url=$shown.ToLowerInvariant(); user=[string]$Fields['user']; instance=$instance}
    }
    if ($Type -eq 'pterodactyl') {
        Assert-Remote ([string]$Fields['server'] -cmatch '\A[a-z0-9]{8}\z') 'The server ID is the 8 letters and digits in the panel address.'
        $shown = Get-PanelAddress ([string]$Fields['url'])
        $framework = if ($Fields['framework']) { [string]$Fields['framework'] } else { 'oxide' }
        Assert-Remote ($framework -cin @('oxide','carbon')) 'The framework is oxide or carbon.'
        return [ordered]@{type=$Type; url=$shown.ToLowerInvariant(); server=[string]$Fields['server']; framework=$framework}
    }
    Assert-Remote ([string]$Fields['host'] -cmatch '\A[A-Za-z0-9][A-Za-z0-9.-]{0,252}\z') 'Give the host name or address, without spaces.'
    $pattern = if ($Type -eq 'ssh-windows') { '\A[A-Za-z0-9_][A-Za-z0-9_.@\\-]{0,63}\z' } elseif ($Type -eq 'sftp') { '\A[A-Za-z0-9_][A-Za-z0-9_.-]{0,63}\z' } else { '\A[a-z_][a-z0-9_-]{0,31}\z' }
    Assert-Remote ([string]$Fields['user'] -cmatch $pattern) 'Give the account name to sign in as.'
    $port = if ($Fields['port']) { [string]$Fields['port'] } else { '22' }
    Assert-Remote ($port -cmatch '\A[0-9]{1,5}\z' -and [int]$port -ge 1 -and [int]$port -le 65535) 'The port must be from 1 to 65535.'
    $out = [ordered]@{type=$Type; host=[string]$Fields['host']; user=[string]$Fields['user']; port=[int]$port}
    if ($Type -eq 'sftp') {
        $out['root'] = if ($Fields['root']) { Get-RemotePath ([string]$Fields['root']) } else { '/' }
        $framework = if ($Fields['framework']) { [string]$Fields['framework'] } else { 'oxide' }
        Assert-Remote ($framework -cin @('oxide','carbon')) 'The framework is oxide or carbon.'
        $out['framework'] = $framework
    } elseif ($Type -eq 'ssh-linux') {
        $instance = if ($Fields['instance']) { [string]$Fields['instance'] } else { 'default' }
        Assert-Remote ($instance -ceq 'default' -or (Test-RemoteName $instance)) 'The instance is default, or the name given to an added server.'
        $out['instance'] = $instance
    } else {
        $root = [string]$Fields['root']
        Assert-Remote ($root -cmatch '\A[A-Za-z]:(\\[A-Za-z0-9_.-]([A-Za-z0-9 _.-]{0,100}[A-Za-z0-9_.-])?){1,10}\z' -and
            -not @($root.Split('\')[1..($root.Split('\').Count-1)] | Where-Object { $_ -in @('.','..') }).Count) 'Give the server folder, such as C:\Users\you\AppData\Local\RustServer'
        $out['root'] = $root
    }
    return $out
}

function Read-RemoteProfiles {
    $file = Join-Path (Get-RemoteHome) 'remote.json'
    $all = [ordered]@{}
    if (Test-Path -LiteralPath $file) {
        $data = Get-Content -LiteralPath $file -Raw -Encoding UTF8 | ConvertFrom-Json
        foreach ($property in $data.PSObject.Properties) {
            $entry = [ordered]@{}
            foreach ($field in $property.Value.PSObject.Properties) { $entry[$field.Name] = $field.Value }
            $all[$property.Name] = $entry
        }
    }
    return $all
}

function Write-RemoteProfiles($Profiles) {
    $place = Get-RemoteHome
    $null = New-Item -ItemType Directory -Path $place -Force
    $file = Join-Path $place 'remote.json'
    $temporary = "$file.$PID.tmp"
    try {
        [IO.File]::WriteAllText($temporary,($Profiles | ConvertTo-Json -Depth 5),(New-Object Text.UTF8Encoding $false))
        Move-Item -LiteralPath $temporary -Destination $file -Force
    } finally { if (Test-Path -LiteralPath $temporary) { Remove-Item -LiteralPath $temporary } }
}

function Add-RemoteProfile([string]$Name,[string]$Type,[hashtable]$Fields) {
    Assert-Remote ((Test-RemoteName $Name) -and $Name -cnotin $RemoteReserved) 'A profile name is lowercase letters, digits and hyphens, starting with a letter. list, add, remove, key and setup are taken.'
    $profiles = Read-RemoteProfiles
    Assert-Remote (-not $profiles.Contains($Name)) "A profile named $Name already exists."
    $profiles[$Name] = Get-RemoteProfile $Type $Fields
    Write-RemoteProfiles $profiles
}

function Remove-RemoteProfile([string]$Name) {
    $profiles = Read-RemoteProfiles
    Assert-Remote ($profiles.Contains($Name)) "No profile named $Name."
    $profiles.Remove($Name)
    Write-RemoteProfiles $profiles
    $key = Join-Path (Join-Path (Get-RemoteHome) 'keys') $Name
    if (Test-Path -LiteralPath $key) { Remove-Item -LiteralPath $key }
    Set-RemotePending $Name $null
}

# The key is encrypted for this Windows account (DPAPI), so another account cannot use the file.
function Protect-RemoteKey([string]$Key) { return ConvertFrom-SecureString (ConvertTo-SecureString $Key -AsPlainText -Force) }
function Unprotect-RemoteKey([string]$Text) {
    $secure = ConvertTo-SecureString $Text
    $pointer = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
    try { return [Runtime.InteropServices.Marshal]::PtrToStringBSTR($pointer) } finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($pointer) }
}

function Set-RemoteKey([string]$Name,[string]$Key) {
    $profiles = Read-RemoteProfiles
    Assert-Remote ($profiles.Contains($Name) -and $profiles[$Name].type -ceq 'pterodactyl') "Add a panel profile named $Name first."
    Assert-Remote ($Key -cmatch '\Aptlc_[A-Za-z0-9]{20,80}\z') 'That does not look like a panel client key. It starts with ptlc_.'
    $folder = Join-Path (Get-RemoteHome) 'keys'
    $null = New-Item -ItemType Directory -Path $folder -Force
    [IO.File]::WriteAllText((Join-Path $folder $Name),(Protect-RemoteKey $Key),[Text.Encoding]::ASCII)
}

function Get-RemoteKey([string]$Name) {
    $file = Join-Path (Join-Path (Get-RemoteHome) 'keys') $Name
    Assert-Remote (Test-Path -LiteralPath $file) "No key is stored for $Name. Run: key $Name"
    $key = Unprotect-RemoteKey ([IO.File]::ReadAllText($file).Trim())
    Assert-Remote ($key -cmatch '\Aptlc_[A-Za-z0-9]{20,80}\z') 'The stored key is damaged. Store it again.'
    return $key
}

function Write-RemoteAudit([string]$Name,[string]$Action,[string]$Outcome) {
    $place = Get-RemoteHome
    $null = New-Item -ItemType Directory -Path $place -Force
    $line = [ordered]@{time=(Get-Date).ToString('yyyy-MM-ddTHH:mm:sszzz',[Globalization.CultureInfo]::InvariantCulture); profile=$Name; action=$Action; outcome=$Outcome} | ConvertTo-Json -Compress
    [IO.File]::AppendAllText((Join-Path $place 'remote-audit.log'),$line + [Environment]::NewLine,(New-Object Text.UTF8Encoding $false))
}

# The command line to run over there, from checked pieces only.
function Get-RemoteWords($Profile,[string[]]$Words) {
    foreach ($word in $Words) {
        Assert-Remote ($word -cmatch '\A[A-Za-z0-9][A-Za-z0-9._-]{0,63}\z' -or ($Profile.type -ceq 'ssh-windows' -and $word -cmatch '\A-[A-Za-z]{2,20}\z')) "Unexpected word: $word"
    }
    if ($Profile.type -ceq 'ssh-linux') {
        $head = @('sudo','rustctl') + $(if ($Profile.instance -cne 'default') { @('--instance',$Profile.instance) })
        return (@($head) + @($Words)) -join ' '
    }
    $manager = $Profile.root + '\management\Manage-RustServer.ps1'
    return "powershell.exe -NoProfile -ExecutionPolicy Bypass -File `"$manager`" $($Words[0]) -InstallRoot `"$($Profile.root)`"" +
        (@($Words | Select-Object -Skip 1 | ForEach-Object { " $_" }) -join '')
}

function Get-SshArguments($Profile,[string[]]$Words) {
    return @('-t') + $NoForwarding + @('-o','ConnectTimeout=15','-p',[string]$Profile.port,'-l',$Profile.user,'--',$Profile.host,(Get-RemoteWords $Profile $Words))
}

# One argument for a Windows command line: quoted, with inner quotes escaped.
function ConvertTo-ArgumentLine([string[]]$Arguments) {
    return (@($Arguments | ForEach-Object { if ($_ -match '[\s"]' -or $_ -eq '') { '"' + $_.Replace('"','\"') + '"' } else { $_ } }) -join ' ')
}

# What the other computer prints, without what could drive this window beyond drawing text. Newlines, tabs,
# carriage returns, backspaces, colours, cursor movement and erasing stay (a Windows host draws with them);
# titles, clipboard writes, questions the terminal would answer and other control characters go.
# $State.Held keeps a sequence that was cut between two reads.
function Get-ScreenText([string]$Text,[hashtable]$State) {
    $Text = [string]$State.Held + $Text; $State.Held = ''
    $cut = [regex]::Match($Text,'\x1b(\[[0-?]*[ -/]*|[\]P^_X][^\x07\x1b\n]*\x1b?|[ -/]*)?\z')
    # A title or other string that never ends must not hold back what follows: it ends at a newline, and a long one is not waited for.
    if ($cut.Success -and $cut.Length -le 256) { $State.Held = $cut.Value; $Text = $Text.Substring(0,$cut.Index) }
    $safe = '\x1b\[(?:[0-9;]*[A-HJKXdfmsu]|\?25[hl])'
    $Text = [regex]::Replace($Text,'\x1b(\[[0-?]*[ -/]*[@-~]|[\]P^_X][^\x07\x1b\n]*(?:\x07|\x1b\\)|[ -/]+[0-~]|[^\[\]P^_X\r\n])',
        [Text.RegularExpressions.MatchEvaluator]{ param($m) if ($m.Value -cmatch "\A$safe\z") { $m.Value } else { '' } })
    return [regex]::Replace($Text,'\x1b(?!' + $safe.Substring(4) + ')|[\x00-\x07\x0b\x0c\x0e-\x1a\x1c-\x1f\x7f-\x9f\u200e\u200f\u202a-\u202e\u2066-\u2069]','')
}

function Get-SshProgram([string]$Program) {
    $command = Get-Command $Program -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    Assert-Remote ([bool]$command) 'The OpenSSH client (ssh.exe) is not installed. Add it in Windows optional features.'
    return $command.Source
}

function Test-WindowsSystem { return [Environment]::OSVersion.Platform -eq [PlatformID]::Win32NT }

# The keyboard and error messages stay with this window, so prompts work, and PowerShell does not capture the
# output. Elsewhere than Windows what the other side prints passes through Get-ScreenText as it arrives. On
# Windows ssh keeps the console itself: it takes the window size from its output, which a relay would hide.
function Invoke-Ssh([string[]]$Arguments,[string]$Program = 'ssh.exe') {
    if (Test-WindowsSystem) {
        Write-Host 'Note: on Windows, what the other computer prints is shown as it is, without filtering.'
        $process = Start-Process -FilePath (Get-SshProgram $Program) -ArgumentList (ConvertTo-ArgumentLine $Arguments) -NoNewWindow -Wait -PassThru
        return [int]$process.ExitCode
    }
    $info = New-Object Diagnostics.ProcessStartInfo
    $info.FileName = Get-SshProgram $Program
    $info.Arguments = ConvertTo-ArgumentLine $Arguments
    $info.UseShellExecute = $false; $info.RedirectStandardOutput = $true; $info.StandardOutputEncoding = New-Object Text.UTF8Encoding($false)
    $process = [Diagnostics.Process]::Start($info)
    try {
        $buffer = New-Object char[] 4096; $state = @{Held=''}
        while (($read = $process.StandardOutput.Read($buffer,0,$buffer.Length)) -gt 0) { [Console]::Write((Get-ScreenText (New-Object string($buffer,0,$read)) $state)) }
        $process.WaitForExit()
        return [int]$process.ExitCode
    } finally { Stop-OwnProcess $process; $process.Dispose() }
}

# One read-only command, with nothing typed: its exit code and what it printed. Code -1 is a time-out.
function Invoke-SshRead([string[]]$Arguments,[string]$Program = 'ssh.exe') {
    $info = New-Object Diagnostics.ProcessStartInfo
    $info.FileName = Get-SshProgram $Program
    $info.Arguments = ConvertTo-ArgumentLine $Arguments
    $info.UseShellExecute = $false; $info.RedirectStandardInput = $true; $info.RedirectStandardOutput = $true; $info.RedirectStandardError = $true
    $process = [Diagnostics.Process]::Start($info)
    try {
        $outTask = $process.StandardOutput.ReadToEndAsync(); $errTask = $process.StandardError.ReadToEndAsync()
        $process.StandardInput.Close()
        if (-not $process.WaitForExit(60000)) { return [pscustomobject]@{Code=-1; Out=''; Err=''} }
        return [pscustomobject]@{Code=[int]$process.ExitCode; Out=[string]$outTask.Result; Err=[string]$errTask.Result}
    } finally { Stop-OwnProcess $process; $process.Dispose() }
}

# Pterodactyl client API over https. The key is sent only to the profile's own address, and redirects are refused.
function Invoke-PanelRequest($Profile,[string]$Name,[string]$Method,[string]$Path,$Body,[byte[]]$Raw) {
    $key = Get-RemoteKey $Name
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        $arguments = @{Uri=($Profile.url + '/api/client' + $Path); Method=$Method; MaximumRedirection=0; TimeoutSec=30
            Headers=@{Authorization="Bearer $key"; Accept='Application/vnd.pterodactyl.v1+json'}; UseBasicParsing=$true}
        if ($null -ne $Raw) { $arguments.Body = $Raw; $arguments.ContentType = 'text/plain' }
        elseif ($null -ne $Body) { $arguments.Body = ($Body | ConvertTo-Json -Compress); $arguments.ContentType = 'application/json' }
        return Invoke-RestMethod @arguments
    } catch {
        $response = $_.Exception.PSObject.Properties['Response']
        $code = if ($response -and $response.Value) { [int]$response.Value.StatusCode } else { 0 }
        $change = if ($Method -ne 'GET') { ' The change may still have happened. Check status.' } else { '' }
        if ($code -in 301,302,303,307,308 -or $_.FullyQualifiedErrorId -like 'MaximumRedirectExceeded*') {
            $message = 'The panel redirected the request. Nothing was sent on.'
            if ($change) { throw (New-Object IO.IOException($message)) }
            throw $message
        }
        if ($code -in 401,403) { throw "The panel answered $code. Check the key and its rights." }
        if ($code -eq 404) { throw 'The panel answered 404. Nothing was changed.' }
        if ($code -and ($code -ge 500 -or $code -eq 408) -and $change) { throw (New-Object IO.IOException("The panel answered $code.$change")) }
        if ($code) { throw "The panel answered $code." }
        if ($change) { throw (New-Object IO.IOException("The panel could not be reached.$change")) }
        throw 'The panel could not be reached.'
    } finally { $key = $null }
}

# One ordinary UTF-8 .cs file of up to 1 MiB, read once: its bytes, SHA-256 and plain name.
function Get-CheckedPluginFile([string[]]$Words) {
    Assert-Remote ($Words.Count -eq 1) 'Usage: plugin-put FILE.cs'
    $file = $Words[0]
    Assert-Remote ((Split-Path -Leaf $file) -cmatch '\A[A-Za-z0-9_][A-Za-z0-9_-]{0,63}\.cs\z') 'A plugin file has a plain name ending in .cs, for example MyPlugin.cs'
    $item = Get-Item -LiteralPath $file -Force -ErrorAction SilentlyContinue
    Assert-Remote ($item -and -not $item.PSIsContainer -and -not $item.LinkType -and $item.Length -gt 0 -and $item.Length -le $PluginLimit) 'Give an ordinary file of up to 1 MiB.'
    $data = [IO.File]::ReadAllBytes($item.FullName)
    Assert-Remote ($data.Length -eq $item.Length) 'The file changed while it was read. Try again.'
    try { $null = [Text.UTF8Encoding]::new($false,$true).GetString($data) } catch { throw 'A plugin file is plain text in UTF-8.' }
    $hash = [BitConverter]::ToString([Security.Cryptography.SHA256]::Create().ComputeHash($data)).Replace('-','').ToLowerInvariant()
    return [pscustomobject]@{Data=$data; Hash=$hash; Name=(Split-Path -Leaf $file)}
}

# Plugin files in the one folder of the chosen framework. Only .cs files with plain names are ever touched.
function Invoke-PanelPlugins($Profile,[string]$Name,[string]$Action,[string[]]$Words) {
    $server = "/servers/$($Profile.server)"
    $framework = 'oxide'
    if ($Profile -is [Collections.IDictionary]) { if ($Profile.Contains('framework')) { $framework = $Profile['framework'] } }
    elseif ($Profile.PSObject.Properties['framework']) { $framework = $Profile.framework }
    $folder = $PluginFolders[[string]$framework]
    Assert-Remote ([bool]$folder) 'The framework is oxide or carbon.'
    $plain = '\A[A-Za-z0-9_][A-Za-z0-9_-]{0,63}\.cs\z'
    if ($Action -ceq 'plugins') {
        Assert-Remote ($Words.Count -eq 0) 'Usage: plugins'
        $value = Invoke-PanelRequest $Profile $Name 'GET' "$server/files/list?directory=$([Uri]::EscapeDataString($folder))" $null
        $rows = @(Get-Listed $value | Where-Object { (Get-Field $_ 'is_file') -and ([string](Get-Field $_ 'name')) -cmatch $plain })
        if (-not $rows.Count) { return "No plugin files in $folder." }
        return (@($rows | ForEach-Object { '{0} | {1} bytes' -f $_.name,(Get-Number (Get-Field $_ 'size')) }) -join [Environment]::NewLine)
    }
    if ($Action -ceq 'plugin-delete') {
        Assert-Remote ($Words.Count -eq 1 -and $Words[0] -cmatch $plain) 'Usage: plugin-delete NAME.cs'
        Invoke-Change $Name $Action @{path="$folder/$($Words[0])"} { Invoke-PanelRequest $Profile $Name 'POST' "$server/files/delete" @{root=$folder; files=@($Words[0])} }
        return "Asked the panel to delete $($Words[0]) from $folder. Check with: plugins"
    }
    $plugin = Get-CheckedPluginFile $Words
    Invoke-Change $Name $Action @{path="$folder/$($plugin.Name)"; size=$plugin.Data.Length; sha256=$plugin.Hash} {
        Invoke-PanelRequest $Profile $Name 'POST' "$server/files/write?file=$([Uri]::EscapeDataString("$folder/$($plugin.Name)"))" $null $plugin.Data }
    return "Sent $($plugin.Name), $($plugin.Data.Length) bytes, SHA-256 $($plugin.Hash), to $folder. A plugin is a program that runs inside the game server: only use ones you trust. Check with: plugins"
}

# A folder or file on the server: absolute, plain parts, no dots-only parts.
function Get-RemotePath([string]$Text) {
    Assert-Remote ($Text.Length -le 300 -and $Text.StartsWith('/') -and -not $Text.EndsWith('//')) 'Give a path that starts with /, for example /server/rust/cfg'
    $parts = @($Text.Split('/') | Where-Object { $_ -ne '' })
    foreach ($part in $parts) { Assert-Remote ($part -cmatch '\A[A-Za-z0-9._-]{1,100}\z' -and $part -ne '.' -and $part -ne '..') 'A path has plain parts of letters, digits, . _ and - only, and no .. part.' }
    return '/' + ($parts -join '/')
}

# Saves what a one-time https address returns: never overwrites, never follows a redirect, never sends the key.
function Receive-SignedFile([string]$Url,[long]$Limit,[string]$Folder,[string]$FileName) {
    $uri = $null
    Assert-Remote ([Uri]::TryCreate($Url,[UriKind]::Absolute,[ref]$uri) -and $uri.Scheme -eq 'https' -and $uri.Host -and -not $uri.UserInfo) 'The panel gave a download address that is not plain https. Nothing was fetched.'
    $null = New-Item -ItemType Directory -Path $Folder -Force
    # A name no other download can share, so cleanup can only ever remove a file this call created.
    $target = Join-Path $Folder ((Get-Date).ToString('yyyyMMdd-HHmmss-',[Globalization.CultureInfo]::InvariantCulture) + [guid]::NewGuid().ToString('N').Substring(0,6) + '-' + $FileName)
    $request = [Net.HttpWebRequest]::Create($uri)
    $request.AllowAutoRedirect = $false; $request.Timeout = 60000; $request.ReadWriteTimeout = 60000; $request.UserAgent = 'rust-server-installer-remote'
    $length = [long]-1
    $size = [long]0; $sha = [Security.Cryptography.SHA256]::Create(); $stream = $null; $response = $null; $done = $false; $created = $false
    try {
        try { $response = $request.GetResponse() } catch { throw "The download failed: $($_.Exception.Message -replace '[^\x20-\x7e]',''). Nothing was kept." }
        Assert-Remote ([int]$response.StatusCode -eq 200) 'The host did not answer with the file. Nothing was kept.'
        Assert-Remote ($response.ContentLength -lt 0 -or $response.ContentLength -le $Limit) 'The file is larger than this client takes. Nothing was saved.'
        $length = [long]$response.ContentLength
        $source = $response.GetResponseStream()
        $stream = [IO.File]::Open($target,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
        $created = $true
        $buffer = New-Object byte[] 1MB
        while (($read = $source.Read($buffer,0,$buffer.Length)) -gt 0) {
            $size += $read
            Assert-Remote ($size -le $Limit) 'The file is larger than this client takes. Nothing was saved.'
            $null = $sha.TransformBlock($buffer,0,$read,$null,0)
            $stream.Write($buffer,0,$read)
        }
        # A connection that drops early can end the reading without an error.
        Assert-Remote ($response.ContentLength -lt 0 -or $size -eq $response.ContentLength) 'The download stopped early. Nothing was kept.'
        $null = $sha.TransformFinalBlock([byte[]]::new(0),0,0)
        $stream.Flush($true)
        $done = $true
    } finally {
        if ($stream) { $stream.Dispose() }
        if ($response) { $response.Dispose() }
        if ($created -and -not $done -and (Test-Path -LiteralPath $target)) { Remove-Item -LiteralPath $target -Force }
    }
    return [pscustomobject]@{Path=$target; Size=$size; Hash=([BitConverter]::ToString($sha.Hash).Replace('-','').ToLowerInvariant()); Checked=($length -ge 0)}
}

# What upload LOCAL-FILE /remote/path sends. The local file is read once.
function Get-CheckedUpload([string[]]$Words,[long]$Limit) {
    Assert-Remote ($Words.Count -eq 2) 'Usage: upload LOCAL-FILE /remote/path/name'
    $path = Get-RemotePath $Words[1]
    $last = $path.Substring($path.LastIndexOf('/') + 1)
    Assert-Remote ($last -ne '' -and -not $last.StartsWith('.') -and -not $last.StartsWith('-') -and -not $last.EndsWith('.') -and -not $last.EndsWith(' ') -and -not $Words[1].EndsWith('/')) 'Name the file to write. Names that start with a dot or a hyphen, or end with a dot, are not written.'
    Assert-Remote (Test-Path -LiteralPath $Words[0] -PathType Leaf) 'That file cannot be read.'
    $item = Get-Item -LiteralPath $Words[0] -Force
    Assert-Remote (-not ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -and $item.Length -gt 0 -and $item.Length -le $Limit) "Give an ordinary file, not empty, of up to $($Limit / 1MB) MiB."
    $data = [IO.File]::ReadAllBytes($item.FullName)
    Assert-Remote ($data.Length -eq $item.Length) 'The file changed while it was read. Try again.'
    $hash = [BitConverter]::ToString([Security.Cryptography.SHA256]::Create().ComputeHash($data)).Replace('-','').ToLowerInvariant()
    return [pscustomobject]@{Data=$data; Hash=$hash; Path=$path; Name=$last; Parent=$(if ($path.LastIndexOf('/') -eq 0) { '/' } else { $path.Substring(0,$path.LastIndexOf('/')) })}
}

function Get-UploadedMessage($Upload,[string]$Saved) {
    $before = if ($Saved) { "The file that was there is saved as $Saved$([Environment]::NewLine)To put it back: upload that file $($Upload.Path)" } else { 'There was no file of that name before.' }
    return (@("Sent $($Upload.Data.Length) bytes, SHA-256 $($Upload.Hash), to $($Upload.Path).", $before, 'A running server may not read the change until it restarts, and may write over it.') -join [Environment]::NewLine)
}

function Get-UncheckedNote($Saved) {
    if ($Saved.PSObject.Properties['Checked'] -and $Saved.Checked) { return '' }
    return "$([Environment]::NewLine)The host did not say how long the file is, so whether it is complete could not be checked."
}

# Look at files and backups on the host, fetch them here, send one file or restore a backup.
function Invoke-PanelFiles($Profile,[string]$Name,[string]$Action,[string[]]$Words) {
    $server = "/servers/$($Profile.server)"
    $folder = Join-Path (Join-Path (Get-RemoteHome) 'downloads') $Name
    if ($Action -ceq 'files') {
        Assert-Remote ($Words.Count -le 1) 'Usage: files [FOLDER]'
        $directory = if ($Words.Count) { Get-RemotePath $Words[0] } else { '/' }
        $value = Invoke-PanelRequest $Profile $Name 'GET' "$server/files/list?directory=$([Uri]::EscapeDataString($directory))" $null
        $rows = @(Get-Listed $value)
        if (-not $rows.Count) { return "Nothing in $directory." }
        return (@($rows | ForEach-Object { '{0}{1} | {2} bytes' -f (Get-Printable (Get-Field $_ 'name')),$(if (Get-Field $_ 'is_file') { '' } else { '/' }),(Get-Number (Get-Field $_ 'size')) }) -join [Environment]::NewLine)
    }
    if ($Action -ceq 'download') {
        Assert-Remote ($Words.Count -eq 1) 'Usage: download FILE'
        $path = Get-RemotePath $Words[0]
        Assert-Remote ($path -ne '/') 'Name a file, not the top folder.'
        $link = Invoke-PanelRequest $Profile $Name 'GET' "$server/files/download?file=$([Uri]::EscapeDataString($path))" $null
        $saved = Receive-SignedFile $link.attributes.url $FileLimit $folder $path.Substring($path.LastIndexOf('/') + 1)
        return "Saved $($saved.Size) bytes to $($saved.Path)$([Environment]::NewLine)SHA-256 $($saved.Hash)$(Get-UncheckedNote $saved)"
    }
    if ($Action -ceq 'upload') {
        $upload = Get-CheckedUpload $Words $PanelUploadLimit
        $value = Invoke-PanelRequest $Profile $Name 'GET' "$server/files/list?directory=$([Uri]::EscapeDataString($upload.Parent))" $null
        $found = @(Get-Listed $value | Where-Object { (Get-Field $_ 'name') -ceq $upload.Name })
        $saved = ''
        if ($found.Count) {
            Assert-Remote ((Get-Field $found[0] 'is_file') -and -not (Get-Field $found[0] 'is_symlink')) 'That is not an ordinary file. Nothing was sent.'
            $expected = Get-Number (Get-Field $found[0] 'size')
            Assert-Remote ($expected -le $FileLimit) 'The file there is too large to keep a copy of, so it is not replaced.'
            $link = Invoke-PanelRequest $Profile $Name 'GET' "$server/files/download?file=$([Uri]::EscapeDataString($upload.Path))" $null
            $copy = Receive-SignedFile $link.attributes.url $FileLimit $folder $upload.Name
            $saved = $copy.Path
            Assert-Remote ($copy.Size -eq $expected) "The copy in $saved is not the size the panel lists. Nothing was sent."
        }
        try {
            Invoke-Change $Name $Action @{path=$upload.Path; size=$upload.Data.Length; sha256=$upload.Hash; saved=$saved} {
                Invoke-PanelRequest $Profile $Name 'POST' "$server/files/write?file=$([Uri]::EscapeDataString($upload.Path))" $null $upload.Data }
        }
        catch { if (-not $saved) { throw }; throw "$($_.Exception.Message) The file that was there is saved as $saved" }
        return (Get-UploadedMessage $upload $saved)
    }
    Assert-Remote ($Words.Count -eq 1 -and $Words[0] -cmatch $BackupId) "Usage: $Action BACKUP-ID (the long id shown by: backups)"
    if ($Action -ceq 'backup-download') {
        $link = Invoke-PanelRequest $Profile $Name 'GET' "$server/backups/$($Words[0])/download" $null
        $saved = Receive-SignedFile $link.attributes.url $BackupLimit $folder "backup-$($Words[0]).tar.gz"
        return "Saved $($saved.Size) bytes to $($saved.Path)$([Environment]::NewLine)SHA-256 $($saved.Hash)$([Environment]::NewLine)A backup copy on this computer is only as private as this folder.$(Get-UncheckedNote $saved)"
    }
    # Never asks the panel to delete the existing files first; files not in the backup stay.
    Invoke-Change $Name $Action @{id=$Words[0]} { Invoke-PanelRequest $Profile $Name 'POST' "$server/backups/$($Words[0])/restore" @{truncate=$false} }
    return "Restore requested. The panel needs the server stopped, replaces files with the backup's versions and keeps files that are not in it. Watch the result with: status"
}

# File commands over OpenSSH's sftp: a key, a known host key, and a batch made only by this program.
function Invoke-Sftp($Profile,[string[]]$Commands,[string]$Folder) {
    $program = Get-Command 'sftp.exe' -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    Assert-Remote ([bool]$program) 'The OpenSSH client (sftp.exe) is not installed. Add it in Windows optional features.'
    $info = New-Object Diagnostics.ProcessStartInfo
    $info.FileName = $program.Source
    $info.Arguments = ConvertTo-ArgumentLine (@('-b','-','-P',[string]$Profile.port,'-o','StrictHostKeyChecking=yes','-o','ConnectTimeout=20') + $NoForwarding + @('--',"$($Profile.user)@$($Profile.host)"))
    $info.UseShellExecute = $false; $info.RedirectStandardInput = $true; $info.RedirectStandardOutput = $true; $info.RedirectStandardError = $true
    if ($Folder) { $info.WorkingDirectory = $Folder }
    $process = [Diagnostics.Process]::Start($info)
    try {
        $outTask = $process.StandardOutput.ReadToEndAsync(); $errTask = $process.StandardError.ReadToEndAsync()
        $writer = New-Object IO.StreamWriter($process.StandardInput.BaseStream, (New-Object Text.UTF8Encoding($false)))
        $writer.Write((($Commands | ForEach-Object { "$_`n" }) -join '')); $writer.Flush(); $writer.Close()
        # A download is stopped as soon as it grows past the limit, not only checked afterwards.
        $target = $null
        if ($Commands.Count -eq 1 -and $Commands[0] -cmatch '\Aget "[^"]*" "([^"]*)"\z') { $target = Join-Path $Folder $Matches[1] }
        $clock = [Diagnostics.Stopwatch]::StartNew()
        while (-not $process.WaitForExit(200)) {
            if ($target -and (Test-Path -LiteralPath $target) -and (Get-Item -LiteralPath $target -Force).Length -gt $FileLimit) {
                Stop-OwnProcess $process
                throw 'The file is larger than this client takes. Nothing was saved.'
            }
            if ($clock.Elapsed.TotalSeconds -gt 300) { Stop-OwnProcess $process; throw (New-Object IO.IOException('The host did not finish in time. What happened there is not known.')) }
        }
        $out = $outTask.Result; $err = $errTask.Result
        if ($process.ExitCode -ne 0) {
            $detail = (@("$err".Trim() -split "`n" | Where-Object { $_ }) | Select-Object -Last 1) -replace '[^\x20-\x7e]',''
            throw (New-Object IO.IOException("The file connection failed or was refused$(if ($detail) { ": $detail" }). Connect once by hand with sftp so that the host key is known, and use an SSH key."))
        }
        return [string]$out
    } finally { Stop-OwnProcess $process; $process.Dispose() }
}

function Get-SftpEntries([string]$Text) {
    foreach ($line in ($Text -split "`r?`n")) {
        if ($line -cmatch '\A([-dl])\S{9}[+.@]?\s+(?:\d+|\?)\s+\S+\s+\S+\s+(\d+)\s+\w{3}\s+\d+\s+[\d:]+\s+(.*)\z') { [pscustomobject]@{Kind=$Matches[1]; Size=[long]$Matches[2]; Name=$Matches[3]} }
    }
}

# Copies one checked remote file into the folder, never over an existing one.
function Get-SftpCopy($Profile,[string]$Path,[string]$Folder) {
    $null = New-Item -ItemType Directory -Path $Folder -Force
    $local = (Get-Date).ToString('yyyyMMdd-HHmmss-',[Globalization.CultureInfo]::InvariantCulture) + $Path.Substring($Path.LastIndexOf('/') + 1)
    $target = Join-Path $Folder $local
    Assert-Remote (-not (Test-Path -LiteralPath $target)) 'A file with that name was just saved. Try again in a moment.'
    $remote = $(if ($Profile.root -ceq '/') { '' } else { $Profile.root }) + $Path
    $done = $false
    try {
        $null = Invoke-Sftp $Profile @("get `"$remote`" `"$local`"") $Folder
        $item = Get-Item -LiteralPath $target -Force
        Assert-Remote (-not $item.PSIsContainer -and $item.Length -le $FileLimit) 'The file is larger than this client takes. Nothing was saved.'
        $data = [IO.File]::ReadAllBytes($target)
        $done = $true
    } finally { if (-not $done -and (Test-Path -LiteralPath $target)) { Remove-Item -LiteralPath $target -Force } }
    $hash = [BitConverter]::ToString([Security.Cryptography.SHA256]::Create().ComputeHash($data)).Replace('-','').ToLowerInvariant()
    return [pscustomobject]@{Path=$target; Size=$data.Length; Hash=$hash}
}

# Sends bytes already read and checked, through a staging folder of this call's own.
function Send-SftpFile($Profile,[byte[]]$Data,[string]$Remote) {
    $stage = Join-Path (Join-Path (Get-RemoteHome) 'sftp-stage') ([guid]::NewGuid().ToString('N'))
    $null = New-Item -ItemType Directory -Path $stage -Force
    $staged = Join-Path $stage 'payload'
    try {
        [IO.File]::WriteAllBytes($staged,$Data)
        $null = Invoke-Sftp $Profile @("put `"payload`" `"$Remote`"") $stage
    } finally {
        if (Test-Path -LiteralPath $staged) { Remove-Item -LiteralPath $staged -Force }
        Remove-Item -LiteralPath $stage -Force
    }
}

# The lines of a listing, without sftp's echo of the command.
function Get-ListingLines([string]$Text) { $Text -split "`r?`n" | Where-Object { $_.Trim() -and -not $_.StartsWith('sftp> ') } }

function Get-UnreadNote([string]$Text,$Rows) {
    $unread = @(Get-ListingLines $Text).Count - @($Rows).Count
    if ($unread -gt 0) { "$([Environment]::NewLine)$unread line(s) of the listing were not understood and are not shown." } else { '' }
}

# The size of the ordinary file that upload would replace, or nothing when the host says nothing is there.
# Anything that cannot be told for certain is refused, so that a file is never replaced without a copy.
function Get-SftpExistingSize($Profile,$Upload) {
    $root = $(if ($Profile.root -ceq '/') { '' } else { $Profile.root })
    $listing = Invoke-Sftp $Profile @("ls -l `"$($root + $Upload.Parent)`"") $null
    $rows = @(Get-SftpEntries $listing)
    Assert-Remote ($rows.Count -eq @(Get-ListingLines $listing).Count) 'The host lists that folder in a form not understood. Nothing was sent.'
    $names = @($rows | ForEach-Object {
        $text = $_.Name
        if ($_.Kind -ceq 'l') { $text = ($text -split ' -> ')[0] }
        [pscustomobject]@{Kind=$_.Kind; Size=$_.Size; Name=$text.Substring($text.LastIndexOf('/') + 1)}
    })
    # Some hosts treat names that differ in case, or by a dot or space at the end, as the same file.
    $near = @($names | Where-Object { $_.Name.TrimEnd(' .') -ieq $Upload.Name })
    Assert-Remote ($near.Count -le 1 -and @($near | Where-Object { $_.Name -cne $Upload.Name }).Count -eq 0) 'The folder has a name that differs from yours only in case or at the end. Use the exact name. Nothing was sent.'
    $full = $root + $Upload.Path
    try { $probe = Invoke-Sftp $Profile @("ls -l `"$full`"") $null }
    catch {
        if (-not $near.Count -and $_.Exception.Message.Contains("`"$full`" not found")) { return $null }
        throw "$($_.Exception.Message) Nothing was sent."
    }
    $exact = @(Get-SftpEntries $probe)
    Assert-Remote ($near.Count -eq 1 -and $near[0].Kind -ceq '-' -and @(Get-ListingLines $probe).Count -eq 1 -and $exact.Count -eq 1 -and $exact[0].Kind -ceq '-') 'What is at that path is not an ordinary file, or cannot be read. Nothing was sent.'
    return [Math]::Max($near[0].Size,$exact[0].Size)
}

# Files on a host that offers only SFTP. Paths are under the profile's folder, in plain parts, and nothing else is run.
function Invoke-PanelSftp($Profile,[string]$Name,[string]$Action,[string[]]$Words) {
    $join = { param($Path) $(if ($Profile.root -ceq '/') { '' } else { $Profile.root }) + $Path }
    $quote = { param($Text) '"' + $Text + '"' }
    $folder = Join-Path (Join-Path (Get-RemoteHome) 'downloads') $Name
    $short = { param($Entry) ($Entry.Name.Substring($Entry.Name.LastIndexOf('/') + 1) -replace '[^\x20-\x7e]','') }
    if ($Action -ceq 'files') {
        Assert-Remote ($Words.Count -le 1) 'Usage: files [FOLDER]'
        $directory = if ($Words.Count) { Get-RemotePath $Words[0] } else { '/' }
        $text = Invoke-Sftp $Profile @("ls -l $(& $quote (& $join $directory))") $null
        $rows = @(Get-SftpEntries $text)
        if (-not $rows.Count) { return "Nothing in $directory.$(Get-UnreadNote $text $rows)" }
        return ((@($rows | ForEach-Object { '{0}{1} | {2} bytes' -f (& $short $_),$(if ($_.Kind -ceq 'd') { '/' } else { '' }),$_.Size }) -join [Environment]::NewLine) + (Get-UnreadNote $text $rows))
    }
    if ($Action -ceq 'download') {
        Assert-Remote ($Words.Count -eq 1) 'Usage: download FILE'
        $path = Get-RemotePath $Words[0]
        Assert-Remote ($path -ne '/') 'Name a file, not the top folder.'
        $rows = @(Get-SftpEntries (Invoke-Sftp $Profile @("ls -l $(& $quote (& $join $path))") $null))
        Assert-Remote ($rows.Count -eq 1 -and $rows[0].Kind -ceq '-') 'That is not an ordinary file.'
        Assert-Remote ($rows[0].Size -le $FileLimit) 'The file is larger than this client takes. Nothing was saved.'
        $saved = Get-SftpCopy $Profile $path $folder
        return "Saved $($saved.Size) bytes to $($saved.Path)$([Environment]::NewLine)SHA-256 $($saved.Hash)"
    }
    if ($Action -ceq 'upload') {
        $upload = Get-CheckedUpload $Words $FileLimit
        $size = Get-SftpExistingSize $Profile $upload
        $saved = ''
        if ($null -ne $size) {
            Assert-Remote ($size -le $FileLimit) 'The file there is too large to keep a copy of, so it is not replaced.'
            $copy = Get-SftpCopy $Profile $upload.Path $folder
            $saved = $copy.Path
            Assert-Remote ($copy.Size -eq $size) "The copy in $saved is not the size the host lists. Nothing was sent."
        }
        try {
            Invoke-Change $Name $Action @{path=$upload.Path; size=$upload.Data.Length; sha256=$upload.Hash; saved=$saved} { Send-SftpFile $Profile $upload.Data (& $join $upload.Path) }
        }
        catch { if (-not $saved) { throw }; throw "$($_.Exception.Message) The file that was there is saved as $saved" }
        return (Get-UploadedMessage $upload $saved)
    }
    $pluginFolder = $PluginFolders[[string]$Profile.framework]
    $plugins = & $join $pluginFolder
    if ($Action -ceq 'plugins') {
        Assert-Remote ($Words.Count -eq 0) 'Usage: plugins'
        $text = Invoke-Sftp $Profile @("ls -l $(& $quote $plugins)") $null
        $all = @(Get-SftpEntries $text)
        $rows = @($all | Where-Object { $_.Kind -ceq '-' -and (& $short $_) -cmatch '\A[A-Za-z0-9_][A-Za-z0-9_-]{0,63}\.cs\z' })
        if (-not $rows.Count) { return "No plugin files in $pluginFolder.$(Get-UnreadNote $text $all)" }
        return ((@($rows | ForEach-Object { '{0} | {1} bytes' -f (& $short $_),$_.Size }) -join [Environment]::NewLine) + (Get-UnreadNote $text $all))
    }
    if ($Action -ceq 'plugin-delete') {
        Assert-Remote ($Words.Count -eq 1 -and $Words[0] -cmatch '\A[A-Za-z0-9_][A-Za-z0-9_-]{0,63}\.cs\z') 'Usage: plugin-delete NAME.cs'
        Invoke-Change $Name $Action @{path="$pluginFolder/$($Words[0])"} { Invoke-Sftp $Profile @("rm $(& $quote "$plugins/$($Words[0])")") $null }
        return "Deleted $($Words[0]) from $pluginFolder. Check with: plugins"
    }
    $plugin = Get-CheckedPluginFile $Words
    Invoke-Change $Name $Action @{path="$pluginFolder/$($plugin.Name)"; size=$plugin.Data.Length; sha256=$plugin.Hash} { Send-SftpFile $Profile $plugin.Data "$plugins/$($plugin.Name)" }
    return "Sent $($plugin.Name), $($plugin.Data.Length) bytes, SHA-256 $($plugin.Hash), to $pluginFolder. A plugin is a program that runs inside the game server: only use ones you trust. Check with: plugins"
}

# One AMP API call over https. Redirects are refused and nothing but the answer is kept.
function Invoke-AmpCall($Profile,[string]$Path,$Body) {
    $base = if ($Profile.instance -and $Path -cne 'Core/Login') { "$($Profile.url)/API/ADSModule/Servers/$($Profile.instance)/API" } else { "$($Profile.url)/API" }
    $changes = $Path -cnotin @('Core/Login','Core/GetStatus','Core/Logout','LocalFileBackupPlugin/GetBackups')
    $maybe = if ($changes) { ' The change may still have happened. Check status.' } else { '' }
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        $value = Invoke-RestMethod -Uri "$base/$Path" -Method Post -Body ([Text.Encoding]::UTF8.GetBytes(($Body | ConvertTo-Json -Compress))) -ContentType 'application/json; charset=utf-8' -Headers @{Accept='text/javascript'} -MaximumRedirection 0 -TimeoutSec 30 -UseBasicParsing
    } catch {
        $response = $_.Exception.PSObject.Properties['Response']
        $code = if ($response -and $response.Value) { [int]$response.Value.StatusCode } else { 0 }
        if ($code -and ($code -lt 500 -and $code -ne 408 -or -not $changes)) { throw "AMP answered $code." }
        $message = if ($code) { "AMP answered $code.$maybe" } else { "AMP could not be reached.$maybe" }
        if ($changes) { throw (New-Object IO.IOException($message)) }
        throw $message
    }
    if ($value -and $value.PSObject.Properties['Status'] -and $value.Status -eq $false) { throw ('AMP refused: ' + (("$($value.Title)$($value.Message)") -replace '[^\x20-\x7e]','')) }
    return $value
}

function Read-AmpPassword([string]$User) {
    $secure = Read-Host "AMP password for $User (hidden, never stored)" -AsSecureString
    $pointer = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
    try { return [Runtime.InteropServices.Marshal]::PtrToStringBSTR($pointer) }
    finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($pointer) }
}

# Status and the basic controls of one AMP server. The password signs in once and is never stored.
function Invoke-Amp($Profile,[string]$Name,[string]$Action,[string[]]$Words,[string]$Password) {
    $login = Invoke-AmpCall $Profile 'Core/Login' ([ordered]@{username=$Profile.user; password=$Password; token=''; rememberMe=$false})
    $session = if ($login -and $login.PSObject.Properties['success'] -and $login.success) { [string]$login.sessionID } else { '' }
    Assert-Remote ($session -cmatch '\A[A-Za-z0-9-]{8,128}\z') 'AMP did not accept the account name and password.'
    try {
        if ($Action -ceq 'capabilities') { return (Get-AmpCapabilities $Profile $Name $session) }
        if ($Action -ceq 'status') {
            $value = Invoke-AmpCall $Profile 'Core/GetStatus' @{SESSIONID=$session}
            $state = if ($value.PSObject.Properties['State'] -and $value.State -is [ValueType]) { [int]$value.State } else { $null }
            $parts = @($(if ($null -ne $state -and $AmpStates.ContainsKey($state)) { $AmpStates[$state] } elseif ($null -ne $state) { "$state" } else { 'unknown' }))
            if ($value.PSObject.Properties['Metrics'] -and $value.Metrics) {
                foreach ($label in 'CPU Usage','Memory Usage','Active Users') {
                    $metric = $value.Metrics.PSObject.Properties[$label]
                    if ($metric -and $metric.Value -and $metric.Value.PSObject.Properties['RawValue'] -and $metric.Value.RawValue -is [ValueType]) { $parts += "$($label.ToLowerInvariant()) $($metric.Value.RawValue.ToString([Globalization.CultureInfo]::InvariantCulture))" }
                }
            }
            return ($parts -join ' | ')
        }
        if ($Action -cin 'start','stop','restart') {
            Invoke-Change $Name $Action @{} { Invoke-AmpCall $Profile "Core/$($Action.Substring(0,1).ToUpperInvariant() + $Action.Substring(1))" @{SESSIONID=$session} }
            return "Sent $Action. AMP carries it out; check status. Whether the game saved first is not reported."
        }
        if ($Action -ceq 'console') {
            Assert-Remote ($Words.Count -ge 1) 'Usage: console LINE'
            $line = $Words -join ' '
            Assert-Remote ($line.Length -le 200 -and $line -cmatch '\A[\x20-\x7e]+\z') 'A console line is up to 200 plain characters.'
            Invoke-Change $Name $Action @{} { Invoke-AmpCall $Profile 'Core/SendConsoleMessage' @{SESSIONID=$session; message=$line} }
            return 'Sent. The console output is not read back here.'
        }
        if ($Action -ceq 'backup') {
            Assert-Remote ($Words.Count -eq 0) 'Usage: backup'
            $title = 'Remote backup ' + (Get-Date).ToString('yyyy-MM-dd HH:mm:ss',[Globalization.CultureInfo]::InvariantCulture)
            Invoke-Change $Name $Action @{title=$title} { Invoke-AmpCall $Profile 'LocalFileBackupPlugin/TakeBackup' ([ordered]@{SESSIONID=$session; Title=$title; Description='Taken by the remote client'; Sticky=$false}) }
            return 'Backup requested. Check with: backups'
        }
        Assert-Remote ($Action -ceq 'backups' -and $Words.Count -eq 0) 'Usage: backups'
        $value = Invoke-AmpCall $Profile 'LocalFileBackupPlugin/GetBackups' @{SESSIONID=$session}
        $rows = @($(if ($value -and $value.PSObject.Properties['result']) { $value.result } else { $value }))
        $shown = @($rows | Where-Object { $_ -and $_.PSObject.Properties['Title'] } | ForEach-Object { "$($_.Title -replace '[^\x20-\x7e]','') | $("$($_.Id)" -replace '[^\x20-\x7e]','')" })
        if (-not $shown.Count) { return 'No backups.' }
        return ($shown -join [Environment]::NewLine)
    } finally {
        try { $null = Invoke-AmpCall $Profile 'Core/Logout' @{SESSIONID=$session} } catch { }
    }
}

function Invoke-PanelAction($Profile,[string]$Name,[string]$Action,[string[]]$Words) {
    $server = "/servers/$($Profile.server)"
    switch ($Action) {
        'status' {
            $value = (Invoke-PanelRequest $Profile $Name 'GET' "$server/resources" $null).attributes
            $resources = Get-Field $value 'resources'
            return ('{0} | memory {1} MiB | disk {2} MiB | uptime {3} s' -f (Get-Printable (Get-Field $value 'current_state')),
                [long]((Get-Number (Get-Field $resources 'memory_bytes'))/1MB),[long]((Get-Number (Get-Field $resources 'disk_bytes'))/1MB),[long]((Get-Number (Get-Field $resources 'uptime'))/1000))
        }
        { $_ -in 'start','stop','restart' } {
            Invoke-Change $Name $Action @{} { Invoke-PanelRequest $Profile $Name 'POST' "$server/power" @{signal=$Action} }
            return "Sent $Action. The panel carries it out; check status. Whether the game saved first is not reported."
        }
        'console' {
            Assert-Remote ($Words.Count -ge 1) 'Usage: console LINE'
            $line = $Words -join ' '
            Assert-Remote ($line.Length -le 200 -and $line -cmatch '\A[\x20-\x7e]+\z') 'A console line is up to 200 plain characters.'
            Invoke-Change $Name $Action @{} { Invoke-PanelRequest $Profile $Name 'POST' "$server/command" @{command=$line} }
            return 'Sent. The server does not report whether it understood.'
        }
        'backup' {
            Invoke-Change $Name $Action @{} { Invoke-PanelRequest $Profile $Name 'POST' "$server/backups" @{} }
            return 'Backup requested. It is made on the host; list it with: backups'
        }
        { $_ -in 'plugins','plugin-put','plugin-delete' } { return (Invoke-PanelPlugins $Profile $Name $Action $Words) }
        { $_ -in 'files','download','upload','backup-download','backup-restore' } { return (Invoke-PanelFiles $Profile $Name $Action $Words) }
        default {
            $rows = @(Get-Listed (Invoke-PanelRequest $Profile $Name 'GET' "$server/backups" $null))
            if (-not $rows.Count) { return 'No backups.' }
            return (@($rows | ForEach-Object { '{0} | {1} | {2} MiB | {3}' -f (Get-Printable (Get-Field $_ 'uuid')),(Get-Printable (Get-Field $_ 'name')),[long]((Get-Number (Get-Field $_ 'bytes'))/1MB),$(if (Get-Field $_ 'completed_at') { 'done' } else { 'running' }) }) -join [Environment]::NewLine)
        }
    }
}

# What a profile can really do, found by reading only. Anything that could only be learned by doing it is unknown.
function Get-CapabilityReport([string]$Name,[string]$Kind,[string[]]$Facts,$Found) {
    $lines = @("Checked $Name ($Kind). Nothing was changed.") + $Facts
    foreach ($state in @(@('yes','Available'),@('no','Not available'),@('unknown','Unknown'))) {
        $groups = [ordered]@{}
        foreach ($action in @($Found.Keys | Sort-Object)) {
            if ($Found[$action][0] -cne $state[0]) { continue }
            $why = [string]$Found[$action][1]
            if (-not $groups.Contains($why)) { $groups[$why] = @() }
            $groups[$why] += $action
        }
        foreach ($why in $groups.Keys) { $lines += "$($state[1]): $($groups[$why] -join ', ')$(if ($why) { " - $why" })" }
    }
    if ($Kind -cin @('pterodactyl','sftp','amp')) { $lines += Get-RemoteHint $Kind }
    return ($lines -join [Environment]::NewLine)
}

function Get-EveryAction([string]$Kind,[string]$State,[string]$Why) {
    $found = @{}
    foreach ($action in $RemoteCapabilities[$Kind]) { if ($action -cnotin $RemoteLooks) { $found[$action] = @($State,$Why) } }
    return $found
}

function Get-RemoteHint([string]$Kind) {
    switch ($Kind) {
        'pterodactyl' { "The panel decides what can be done here. Use your host's control panel for the rest." }
        'amp' { 'AMP is used here only for status, start, stop, restart, console, backup and backups. Use AMP itself for the rest.' }
        'sftp' { 'A host that only gives file access cannot start, stop or run anything. Use its own control panel for that.' }
        default { 'That is not a command of the manager on the server.' }
    }
}

# Fixed read-only commands. The Linux one has no quotes inside, so it survives the sign-in shell as one word.
$LinuxProbe = "sh -c 'if test -r /usr/local/bin/rustctl; then echo manager=present; grep -m1 ^PRODUCT /usr/local/bin/rustctl; grep -m1 ^MANAGER_REVISION /usr/local/bin/rustctl; elif test -e /usr/local/bin/rustctl; then echo manager=unreadable; else echo manager=absent; fi; if sudo -n /usr/local/bin/rustctl about >/dev/null 2>&1; then echo sudo=ok; else echo sudo=ask; fi'"

function Get-WindowsProbe([string]$Root) {
    # Root is a checked Windows folder, which cannot hold a quote.
    $script = @(
        "`$ProgressPreference='SilentlyContinue'"
        "`$m='$Root\management'"
        'if (Test-Path -LiteralPath "$m\Manage-RustServer.ps1") { ''manager=present'' } else { ''manager=absent'' }'
        'foreach ($pair in @(@(''Interface.ps1'',''^\$Product = ''),@(''Common.ps1'',''^\$ManagementRevision = ''))) {'
        '  $file = "$m\windows\$($pair[0])"'
        '  if (Test-Path -LiteralPath $file) { Get-Content -LiteralPath $file | Where-Object { $_ -match $pair[1] } | Select-Object -First 1 }'
        '}') -join "`n"
    return 'powershell.exe -NoProfile -NonInteractive -EncodedCommand ' + [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($script))
}

function Get-SshCapabilities($Profile,[string]$Name) {
    $kind = $Profile.type
    $remote = if ($kind -ceq 'ssh-linux') { $LinuxProbe } else { Get-WindowsProbe $Profile.root }
    $done = Invoke-SshRead ($NoForwarding + @('-o','BatchMode=yes','-o','StrictHostKeyChecking=yes','-o','ConnectTimeout=15','-p',[string]$Profile.port,'-l',$Profile.user,'--',$Profile.host,$remote))
    if ($done.Code -eq -1) { return (Get-CapabilityReport $Name $kind @('The host did not answer in time.') (Get-EveryAction $kind 'unknown' 'the host did not answer in time')) }
    $present = [regex]::Match($done.Out,'(?m)^manager=(present|absent|unreadable)\r?$')
    if ($done.Code -eq 255 -or -not $present.Success) {
        $last = Get-Printable (@("$($done.Err)".Trim() -split "`n") | Select-Object -Last 1)
        if (-not $last) { $last = "exit $($done.Code)" }
        return (Get-CapabilityReport $Name $kind @("The check could not run there: $last",'This check never asks for a password or accepts a new host key. Connect once by hand with ssh, and use an SSH key.') (Get-EveryAction $kind 'unknown' 'the check could not run'))
    }
    $there = $present.Groups[1].Value
    if ($there -cne 'present') {
        $why = if ($there -ceq 'absent') { 'the manager of this project is not there' } else { 'the manager there cannot be read by this account' }
        return (Get-CapabilityReport $Name $kind @($why.Substring(0,1).ToUpperInvariant() + $why.Substring(1) + '.') (Get-EveryAction $kind $(if ($there -ceq 'absent') { 'no' } else { 'unknown' }) $why))
    }
    $version = [regex]::Match($done.Out,"(?m)^\`$?(?:PRODUCT|Product) = '[^'|]*\|[^'|]*\| ([^'|]+)'")
    $revision = [regex]::Match($done.Out,'(?m)^\$?(?:MANAGER_REVISION|ManagementRevision) = (\d{1,9})')
    $facts = @("Manager found, version $(if ($version.Success) { Get-Printable $version.Groups[1].Value } else { 'unknown' }), revision $(if ($revision.Success) { $revision.Groups[1].Value } else { 'unknown' }). An older manager may not have every command.")
    $state = 'yes'; $why = 'the manager asks its own questions'
    if ($kind -ceq 'ssh-linux') {
        if ($done.Out -cmatch '(?m)^sudo=ok\r?$') { $facts += 'sudo runs the manager without a password.' }
        else { $facts += 'sudo would not run the manager without a password.'; $state = 'unknown'; $why = 'sudo may ask for a password, or may not allow this account' }
        if ($Profile.instance -cne 'default') { $facts += "Whether the server named $($Profile.instance) exists there was not checked." }
    }
    return (Get-CapabilityReport $Name $kind $facts (Get-EveryAction $kind $state $why))
}

# The permission the panel's own client API asks for, from the public Pterodactyl panel source.
$PanelPermission = @{'status'=@(); 'start'=@('control.start'); 'stop'=@('control.stop'); 'restart'=@('control.restart'); 'console'=@('control.console')
    'backups'=@('backup.read'); 'backup'=@('backup.create'); 'backup-download'=@('backup.download'); 'backup-restore'=@('backup.restore'); 'files'=@('file.read')
    'download'=@('file.read-content'); 'upload'=@('file.read','file.read-content','file.create'); 'plugins'=@('file.read'); 'plugin-put'=@('file.create'); 'plugin-delete'=@('file.delete')}

function Get-PanelCapabilities($Profile,[string]$Name) {
    $server = "/servers/$($Profile.server)"
    try {
        $value = Invoke-PanelRequest $Profile $Name 'GET' $server $null
        $attributes = Get-Field $value 'attributes'
        Assert-Remote ($attributes -is [Management.Automation.PSCustomObject]) $OddAnswer
    } catch { return (Get-CapabilityReport $Name 'pterodactyl' @("The panel did not describe the server: $($_.Exception.Message)") (Get-EveryAction 'pterodactyl' 'unknown' 'the server could not be read')) }
    $meta = Get-Field $value 'meta'
    $listedRights = Get-Field $meta 'user_permissions'
    $known = $listedRights -is [array]
    $granted = @($listedRights)
    $owner = (Get-Field $meta 'is_server_owner') -eq $true
    $facts = @($(if ($owner) { 'The key belongs to the owner of this server.' } elseif (-not $known) { 'The panel did not say what this key may do.' } else { 'The panel listed what this key may do.' }))
    $blocked = ''
    foreach ($flag in @(@('is_suspended','the server is suspended'),@('is_installing','the server is installing'),@('is_transferring','the server is being moved'),@('is_node_under_maintenance',"the panel's node is under maintenance"))) {
        if ((Get-Field $attributes $flag[0]) -eq $true) { $blocked = $flag[1]; break }
    }
    $found = @{}
    foreach ($action in $PanelPermission.Keys) {
        $needed = @($PanelPermission[$action])
        $missing = @(if (-not $owner -and $known -and '*' -cnotin $granted) { $needed | Where-Object { $_ -cnotin $granted } })
        if ($missing.Count) { $found[$action] = @('no',"the key lacks $($missing -join ', ')") }
        elseif ($needed.Count -and -not $known -and -not $owner) { $found[$action] = @('unknown','the panel did not list permissions') }
        else { $found[$action] = @('yes','') }
    }
    $backupLimit = Get-Field (Get-Field $attributes 'feature_limits') 'backups'
    if ($null -ne $backupLimit -and "$backupLimit" -ceq '0') { $found['backup'] = @('no','the panel allows this server no backups') }
    $folder = $PluginFolders[[string]$Profile.framework]
    $reads = @(
        @{Path='/resources'; Actions=@('status'); What='the panel did not answer for the status'}
        @{Path='/files/list?directory=%2F'; Actions=@('files','download','upload'); What='the top folder could not be listed'}
        @{Path=('/files/list?directory=' + [Uri]::EscapeDataString($folder)); Actions=@('plugins','plugin-put','plugin-delete'); What="$folder could not be listed"}
        @{Path='/backups'; Actions=@('backups','backup-download','backup-restore'); What='the backups could not be listed'})
    foreach ($read in $reads) {
        if ($found[$read.Actions[0]][0] -ceq 'no') { continue }
        try {
            $listing = Invoke-PanelRequest $Profile $Name 'GET' "$server$($read.Path)" $null
            if ($read.Path -cne '/resources') { $null = @(Get-Listed $listing) }
        } catch {
            foreach ($action in $read.Actions) { if ($found[$action][0] -ceq 'yes') { $found[$action] = @('unknown',"$($read.What): $($_.Exception.Message)") } }
        }
    }
    if ($blocked) {
        $facts += $blocked.Substring(0,1).ToUpperInvariant() + $blocked.Substring(1) + '.'
        foreach ($action in @($found.Keys)) { if ($action -cne 'status') { $found[$action] = @('no',$blocked) } }
    }
    $facts += 'A permission listed by the panel is not a promise that the action succeeds.'
    return (Get-CapabilityReport $Name 'pterodactyl' $facts $found)
}

# Whether the path is a folder there: yes, no or unknown, and why. cd changes nothing.
function Get-SftpFolder($Profile,[string]$Path) {
    try { $null = Invoke-Sftp $Profile @("cd `"$Path`"") $null }
    catch {
        $text = $_.Exception.Message
        if ($text.Contains("`"$Path`" not found") -or $text.Contains('No such file') -or $text.Contains('is not a directory')) { return @('no',"there is no folder $Path") }
        return @('unknown',$text)
    }
    return @('yes','')
}

function Get-SftpCapabilities($Profile,[string]$Name) {
    $root = [string]$Profile.root
    $top = Get-SftpFolder $Profile $root
    if ($top[0] -cne 'yes') { return (Get-CapabilityReport $Name 'sftp' @("The server folder could not be opened: $($top[1])") (Get-EveryAction 'sftp' $top[0] $top[1])) }
    $folder = $(if ($root -ceq '/') { '' } else { $root }) + $PluginFolders[[string]$Profile.framework]
    $plugins = Get-SftpFolder $Profile $folder
    $write = @('unknown','nothing is written by this check, so the right to write is not known')
    $change = if ($plugins[0] -ceq 'yes') { $write } else { $plugins }
    $found = @{'files'=$top; 'download'=$top; 'upload'=$write; 'plugins'=$plugins; 'plugin-put'=$change; 'plugin-delete'=$change}
    return (Get-CapabilityReport $Name 'sftp' @("The server folder $root is there.",$(if ($plugins[0] -ceq 'yes') { "The plugin folder $folder is there." } else { "Plugin folder: $($plugins[1])" })) $found)
}

function Get-AmpCapabilities($Profile,[string]$Name,[string]$Session) {
    $found = Get-EveryAction 'amp' 'unknown' 'only doing it would show whether AMP allows it'
    foreach ($check in @(@('status','Core/GetStatus'),@('backups','LocalFileBackupPlugin/GetBackups'))) {
        try {
            $value = Invoke-AmpCall $Profile $check[1] @{SESSIONID=$Session}
            $good = if ($check[0] -ceq 'status') { [bool]($value -and $value.PSObject.Properties['State']) }
                else { $value -is [array] -or (Get-Field $value 'result') -is [array] }
            $found[$check[0]] = if ($good) { @('yes','') } else { @('unknown',"AMP's answer was not in the expected form") }
        } catch { $found[$check[0]] = @('unknown',$_.Exception.Message) }
    }
    return (Get-CapabilityReport $Name 'amp' @('AMP accepted the sign-in.') $found)
}

# What became of a change whose outcome is unknown.
function Get-PendingLine($Record) {
    $what = @(foreach ($field in 'action','path','id') { $text = Get-Printable (Get-Field $Record $field); if ($text) { $text } }) -join ' '
    $when = ([DateTime]'1970-01-01').AddSeconds([double](Get-Field $Record 'time')).ToString('yyyy-MM-dd HH:mm:ss',[Globalization.CultureInfo]::InvariantCulture)
    return "An earlier change has no known outcome: $what, sent $when UTC."
}

# The state of a file that was to be written or deleted, and whether that settles it. Only reads.
function Get-FileState($Profile,[string]$Name,$Record) {
    $path = Get-RemotePath ([string]$Record.path)
    $last = $path.Substring($path.LastIndexOf('/') + 1)
    $parent = if ($path.LastIndexOf('/') -eq 0) { '/' } else { $path.Substring(0,$path.LastIndexOf('/')) }
    $say = { param($Text,$Settled) [pscustomobject]@{Text=$Text; Settled=$Settled} }
    $size = $null
    if ($Profile.type -ceq 'sftp') { $size = Get-SftpExistingSize $Profile ([pscustomobject]@{Path=$path; Name=$last; Parent=$parent}) }
    else {
        $server = "/servers/$($Profile.server)"
        $value = Invoke-PanelRequest $Profile $Name 'GET' "$server/files/list?directory=$([Uri]::EscapeDataString($parent))" $null
        $row = @(Get-Listed $value | Where-Object { (Get-Field $_ 'name') -ceq $last }) | Select-Object -First 1
        if ($row) { $size = Get-Number (Get-Field $row 'size') }
    }
    if ($Record.action -ceq 'plugin-delete') {
        if ($null -eq $size) { return (& $say "$path is not there: the delete happened." $true) }
        return (& $say "$path is still there." $false)
    }
    if ($null -eq $size) { return (& $say "$path is not there: the file has not been written." $false) }
    if ($size -ne $Record.size) { return (& $say "$path has $size bytes, not the $($Record.size) that were sent: it is not your file. It may be the old one or only part of the new one." $false) }
    $stage = Join-Path (Join-Path (Get-RemoteHome) 'recheck') ([guid]::NewGuid().ToString('N'))
    $null = New-Item -ItemType Directory -Path $stage -Force
    try {
        if ($Profile.type -ceq 'sftp') { $digest = (Get-SftpCopy $Profile $path $stage).Hash }
        else {
            $link = Invoke-PanelRequest $Profile $Name 'GET' "$server/files/download?file=$([Uri]::EscapeDataString($path))" $null
            $digest = (Receive-SignedFile $link.attributes.url $FileLimit $stage $last).Hash
        }
    } finally { Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction SilentlyContinue }
    if ($digest -ceq $Record.sha256) { return (& $say "$path is exactly what was sent: the change happened." $true) }
    return (& $say "$path has the size of your file but other content: it is not your file." $false)
}

# Reads what can be read about the noted change and says it. True when that settles it.
function Invoke-Recheck($Profile,[string]$Name,[string]$Password) {
    $record = Get-RemotePending $Name
    if (-not $record) { Write-Host "Nothing is waiting to be checked for $Name."; return $true }
    Write-Host (Get-PendingLine $record)
    $kind = $Profile.type; $action = [string]$record.action; $settled = $false; $line = [Environment]::NewLine
    try {
        if ($kind -clike 'ssh-*') {
            Write-Host 'Its status now, from the manager there:'
            Assert-Remote ((Invoke-Ssh (Get-SshArguments $Profile @('status'))) -ne 255) 'The connection failed.'
            $text = "The status does not say by itself whether $(Get-Printable $action) finished."
        } elseif ($kind -ceq 'amp') {
            $text = 'Server now: ' + (Invoke-Amp $Profile $Name 'status' @() $Password)
            if ($action -ceq 'backup') { $text += "$($line)Backups:$line" + (Invoke-Amp $Profile $Name 'backups' @() $Password) + "$($line)Look for: $(Get-Printable (Get-Field $record 'title'))" }
            elseif ($action -ceq 'console') { $text += "$($line)Whether the console line arrived cannot be read here." }
        } elseif (Get-Field $record 'path') {
            $state = Get-FileState $Profile $Name $record
            $text = $state.Text; $settled = $state.Settled
            if (Get-Field $record 'saved') { $text += "$($line)The copy of what was there before the change is saved as $($record.saved)" }
        } elseif ($action -ceq 'backup') {
            $text = "Backups:$line" + (Invoke-PanelAction $Profile $Name 'backups' @()) + "$($line)Look for one made since the request."
        } else {
            $text = 'Server now: ' + (Invoke-PanelAction $Profile $Name 'status' @())
            if ($action -ceq 'backup-restore') { $text += "$($line)Which files the restore replaced cannot be read here." }
            elseif ($action -ceq 'console') { $text += "$($line)Whether the console line arrived cannot be read here." }
            else { $text += "$($line)The request was sent $([Math]::Max(0,(Get-Now) - [long]$record.time)) s ago." }
        }
    } catch { $text = "The state could not be read: $($_.Exception.Message)" }
    Write-Host $text
    if ($settled) { Set-RemotePending $Name $null }
    return $settled
}

# The key is typed hidden and never echoed.
function Read-PanelKey {
    $secure = Read-Host 'Panel client key (hidden)' -AsSecureString
    $pointer = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
    try { return [Runtime.InteropServices.Marshal]::PtrToStringBSTR($pointer).Trim() }
    finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($pointer) }
}

# Questions in plain words, then the same checked profile as `add`.
function Start-RemoteSetup {
    Write-Host 'Which kind of server is it?'
    Write-Host '  1  A rented Linux computer (VPS or dedicated server), reached over SSH'
    Write-Host '  2  A rented Windows computer, reached over SSH'
    Write-Host '  3  A game host with a Pterodactyl control panel'
    Write-Host '  4  A host that only gives file access over SFTP (needs an SSH key)'
    Write-Host '  5  A server run by AMP (the panel asks for your AMP password each time)'
    $kind = @{'1'='ssh-linux'; '2'='ssh-windows'; '3'='pterodactyl'; '4'='sftp'; '5'='amp'}["$(Read-Host 'Number')".Trim()]
    Assert-Remote ([bool]$kind) 'Choose 1, 2, 3, 4 or 5. Nothing was saved.'
    $name = "$(Read-Host 'A short name for it (lowercase letters, digits and hyphens)')".Trim()
    $fields = @{}
    if ($kind -ceq 'amp') {
        $fields['url'] = "$(Read-Host 'AMP address, such as https://amp.example.com:8080')".Trim()
        $fields['user'] = "$(Read-Host 'AMP account name')".Trim()
        $fields['instance'] = "$(Read-Host 'Instance id of the server (empty if this AMP runs only one)')".Trim()
    } elseif ($kind -ceq 'pterodactyl') {
        $fields['url'] = "$(Read-Host 'Panel address, such as https://panel.example.com')".Trim()
        $fields['server'] = "$(Read-Host 'Server ID (the 8 letters and digits in the panel address)')".Trim()
        $fields['framework'] = "$(Read-Host 'Plugin framework, oxide or carbon [oxide]')".Trim()
    } else {
        $fields['host'] = "$(Read-Host 'Host name or address of the computer')".Trim()
        $fields['user'] = "$(Read-Host 'Account to sign in as')".Trim()
        $fields['port'] = "$(Read-Host 'SSH port [22]')".Trim()
        if ($kind -ceq 'sftp') {
            $fields['root'] = "$(Read-Host 'Server folder there, such as /home/you/server [/]')".Trim()
            $fields['framework'] = "$(Read-Host 'Plugin framework, oxide or carbon [oxide]')".Trim()
        }
        elseif ($kind -ceq 'ssh-linux') { $fields['instance'] = "$(Read-Host 'Name of the server there [default]')".Trim() }
        else { $fields['root'] = "$(Read-Host 'Folder of the server there, such as C:\Users\you\AppData\Local\RustServer')".Trim() }
    }
    foreach ($field in @($fields.Keys)) { if (-not $fields[$field]) { $fields.Remove($field) } }
    Add-RemoteProfile $name $kind $fields
    Write-Host "Saved $name."
    if ($kind -ceq 'pterodactyl') {
        try { Set-RemoteKey $name (Read-PanelKey) }
        catch { throw "$($_.Exception.Message) The profile $name was saved without a key. Run: key $name" }
        Write-Host "Key stored for this Windows account only. Every change through the panel will ask you to type CHANGE $name."
    } elseif ($kind -ceq 'amp') {
        Write-Host "Your AMP password is asked for each time and never stored. Every change through AMP will ask you to type CHANGE $name."
    } else {
        $port = if ($fields['port']) { $fields['port'] } else { '22' }
        $tool = if ($kind -ceq 'sftp') { "sftp -P $port" } else { "ssh -p $port" }
        Write-Host "Connect once by hand so that your computer learns the server's host key, and check that it is the right one: $tool $($fields['user'])@$($fields['host'])"
    }
    if ("$(Read-Host "Look at $(if ($kind -ceq 'sftp') { 'its files' } else { 'its status' }) now? [Y/n]")".Trim() -match '\A(|y|yes)\z') { return (Invoke-RemoteAction $name $(if ($kind -ceq 'sftp') { 'files' } else { 'status' }) @()) }
    return 0
}

# What the menu shows for each action: a plain description and, when the action needs more, what to type.
$RemoteActionText = @{
    'capabilities'=@('Check what can be done here (changes nothing)',''); 'recheck'=@('Look at a change whose outcome is unknown','')
    'status'=@('Show whether the server is running',''); 'logs'=@('Show recent log lines',''); 'start'=@('Start the server',''); 'stop'=@('Stop the server',''); 'restart'=@('Restart the server','')
    'backup'=@('Make a backup now',''); 'backups'=@('List the backups',''); 'snapshots'=@('List the saved snapshots',''); 'verify'=@('Verify the server files',''); 'check'=@("Run the manager's checks",'')
    'doctor'=@('Look for problems',''); 'network'=@('Check ports and the firewall',''); 'players'=@('Show who is playing',''); 'update'=@('Update the server',''); 'cleanup'=@('Remove leftovers of failed changes','')
    'wipe'=@('Wipe the map',''); 'restore'=@('Restore a snapshot',''); 'config'=@('Show or change settings','Words after config, for example: show'); 'map'=@('Show or change the map','Words after map, or leave empty')
    'plugins'=@('List plugin files',''); 'framework'=@('Show or change the plugin framework','Words after framework, or leave empty'); 'console'=@('Send one console line','The line to send')
    'files'=@('List a folder','Folder such as /server, or leave empty'); 'download'=@('Download one file','File such as /server/cfg/users.cfg'); 'plugin-put'=@('Send a plugin file','Path of the .cs file here')
    'upload'=@('Put a file on the server (keeps a copy of the old one)','File here, then the path there, such as server.cfg /server/cfg/server.cfg')
    'plugin-delete'=@('Delete a plugin file','Plugin file name such as MyPlugin.cs'); 'backup-download'=@('Download a backup','Backup id (shown by: list the backups)'); 'backup-restore'=@('Restore a backup','Backup id (shown by: list the backups)')
}

# Pick a server, then something to do with it. Every choice goes through Invoke-RemoteAction, with all its checks and phrases.
function Show-RemoteMenu {
    while ($true) {
        $profiles = Read-RemoteProfiles
        $names = @($profiles.Keys | Sort-Object)
        Write-Host ''; Write-Host 'Remote servers'
        for ($i = 0; $i -lt $names.Count; $i++) { Write-Host ("  {0}  {1} ({2})" -f ($i + 1),$names[$i],$profiles[$names[$i]].type) }
        Write-Host '  S  Set up a new server'; Write-Host '  Q  Quit'
        $choice = "$(Read-Host 'Choose')".Trim().ToLowerInvariant()
        if ($choice -in @('','q','quit')) { return 0 }
        if ($choice -ceq 's') { $null = Start-RemoteSetup; continue }
        if ($choice -cnotmatch '\A[0-9]{1,3}\z' -or [int]$choice -lt 1 -or [int]$choice -gt $names.Count) { Write-Host 'Choose one of the numbers, S or Q.'; continue }
        $name = $names[[int]$choice - 1]
        $kind = $profiles[$name].type
        $changes = if ($kind -cin @('pterodactyl','sftp','amp')) { @($RemoteChanges | Where-Object { $_ -cne 'plugins' }) } else { $RemoteChanges }
        $actions = @($RemoteCapabilities[$kind] | Sort-Object @{Expression={ $_ -cin $changes }}, @{Expression={ $_ -cin $RemoteLooks }}, @{Expression={ $_ }})
        while ($true) {
            Write-Host ''; Write-Host $name
            for ($i = 0; $i -lt $actions.Count; $i++) {
                $text = if ($RemoteActionText.ContainsKey($actions[$i])) { $RemoteActionText[$actions[$i]][0] } else { $actions[$i] }
                Write-Host ("  {0,2}  {1}{2}" -f ($i + 1),$text,$(if ($actions[$i] -cin $changes) { '  (asks you to confirm)' } else { '' }))
            }
            Write-Host '   B  Back'
            $pick = "$(Read-Host 'Choose')".Trim().ToLowerInvariant()
            if ($pick -in @('','b','back')) { break }
            if ($pick -cnotmatch '\A[0-9]{1,3}\z' -or [int]$pick -lt 1 -or [int]$pick -gt $actions.Count) { Write-Host 'Choose one of the numbers or B.'; continue }
            $action = $actions[[int]$pick - 1]
            $prompt = if ($RemoteActionText.ContainsKey($action)) { $RemoteActionText[$action][1] } else { '' }
            try {
                $words = if ($prompt) { @("$(Read-Host $prompt)".Split(' ',[StringSplitOptions]::RemoveEmptyEntries)) } else { @() }
                $null = Invoke-RemoteAction $name $action $words
            } catch { Write-Host "Stopped: $($_.Exception.Message)" }
            $null = Read-Host 'Press Enter to go on'
        }
    }
}

function Invoke-RemoteAction([string]$Name,[string]$Action,[string[]]$Words) {
    $profiles = Read-RemoteProfiles
    Assert-Remote ($profiles.Contains($Name)) "No profile named $Name. Run: list"
    $profile = $profiles[$Name]
    Assert-Remote ($Action -cin $RemoteCapabilities[$profile.type]) "$($profile.type) servers cannot do `"$Action`" from here. $(Get-RemoteHint $profile.type)"
    Assert-Remote ($Action -cnotin $RemoteLooks -or -not @($Words).Count) "Usage: $Action"
    $noShell = $profile.type -cin @('pterodactyl','sftp','amp')
    $changes = if ($noShell) { @($RemoteChanges | Where-Object { $_ -cne 'plugins' }) } else { $RemoteChanges }
    $restore = $profile.type -ceq 'pterodactyl' -and $Action -ceq 'backup-restore'
    if ($restore) { Assert-Remote ($Words.Count -eq 1 -and $Words[0] -cmatch $BackupId) 'Usage: backup-restore BACKUP-ID (the long id shown by: backups)' }
    $password = ''
    # Before anything is changed again, say what can be read about a change whose outcome is unknown.
    if ($Action -cin $changes -and (Get-RemotePending $Name)) {
        if ($profile.type -ceq 'amp') { $password = Read-AmpPassword $profile.user }
        if (-not (Invoke-Recheck $profile $Name $password) -and -not $noShell) {
            Assert-Remote ("$(Read-Host "Type RETRY $Name to go on")".Trim() -ceq "RETRY $Name") 'Cancelled. Nothing was changed.'
        }
    }
    if ($restore) {
        Assert-Remote ("$(Read-Host "Type RESTORE $($Words[0]) to go on")".Trim() -ceq "RESTORE $($Words[0])") 'Cancelled. Nothing was changed.'
    } elseif ($noShell -and $Action -cin $changes) {
        Assert-Remote ("$(Read-Host "Type CHANGE $Name to go on")".Trim() -ceq "CHANGE $Name") 'Cancelled. Nothing was changed.'
    }
    Write-RemoteAudit $Name $Action 'started'
    $outcome = 'interrupted'
    try {
        $code = 0
        if ($Action -ceq 'recheck') {
            if ($profile.type -ceq 'amp' -and (Get-RemotePending $Name)) { $password = Read-AmpPassword $profile.user }
            $null = Invoke-Recheck $profile $Name $password
        }
        elseif ($profile.type -ceq 'pterodactyl') { Write-Host $(if ($Action -ceq 'capabilities') { Get-PanelCapabilities $profile $Name } else { Invoke-PanelAction $profile $Name $Action $Words }) }
        elseif ($profile.type -ceq 'sftp') { Write-Host $(if ($Action -ceq 'capabilities') { Get-SftpCapabilities $profile $Name } else { Invoke-PanelSftp $profile $Name $Action $Words }) }
        elseif ($profile.type -ceq 'amp') {
            if (-not $password) { $password = Read-AmpPassword $profile.user }
            Write-Host (Invoke-Amp $profile $Name $Action $Words $password)
        }
        elseif ($Action -ceq 'capabilities') { Write-Host (Get-SshCapabilities $profile $Name) }
        else {
            $arguments = Get-SshArguments $profile (@($Action) + @($Words))
            $earlier = Get-RemotePending $Name
            # These forms may only have looked, so they never replace or drop an earlier note.
            $first = [string](@($Words) | Select-Object -First 1)
            $looking = ($Action -cin @('plugins','framework') -and -not $first) -or ($Action -ceq 'config' -and $first -cin @('','show','history','saved')) -or ($Action -ceq 'map' -and $first -cin @('','list'))
            $noting = $Action -cin $changes -and -not ($looking -and $earlier)
            if ($noting) { Set-RemotePending $Name ([ordered]@{action=$Action; time=(Get-Now)}) }
            try { $code = Invoke-Ssh $arguments }
            catch { if ($noting) { Set-RemotePending $Name $earlier }; throw }
            Assert-Remote ($code -ne 255) "The connection failed or broke off. What happened on the server is not known: look at it with: $Name status$(if ($Action -cin $changes) { ", or: $Name recheck" })"
            if ($noting) { Set-RemotePending $Name $null }
        }
        $outcome = if ($code -eq 0) { 'finished' } else { "exit $code" }
        return $code
    } catch {
        $outcome = if ($Action -cin $changes) { 'outcome unknown or failed' } else { 'failed' }
        throw
    } finally { Write-RemoteAudit $Name $Action $outcome }
}
