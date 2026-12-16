# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2023-2026 WildCat Studio
# Runs both workflows in .github/workflows on one commit from a Windows computer with WSL Ubuntu 24.04.
# Keep the steps here and there the same. -Post records the results as commit statuses with gh.
# -PullRequest also writes the commit, environment and each step's result as a comment on that pull request.
[CmdletBinding()]
param(
    [string]$Commit = 'HEAD',
    [switch]$Post,
    [int]$PullRequest = 0,
    [string]$Pwsh = 'pwsh',
    [string]$Python = 'python',
    [string]$ShellCheck = 'shellcheck',
    [string]$Distribution = 'Ubuntu-24.04'
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/limited.ps1"

$repository = Split-Path $PSScriptRoot
$sha = (& git -C $repository rev-parse --verify "$Commit^{commit}")
if ($LASTEXITCODE -ne 0) { throw "Unknown commit: $Commit" }
# A missing tool stops the run, so that no step is skipped and reported as passed.
foreach ($tool in @($Pwsh, $Python, $ShellCheck, 'wsl.exe')) { $null = Get-Command $tool }
# The tests start batch files by name, which this variable forbids.
$env:NoDefaultCurrentDirectoryInExePath = $null

# The computer stays awake until the run ends. Windows would otherwise sleep it, with every step frozen.
Enable-KeepAwake
$work = Join-Path ([IO.Path]::GetTempPath()) ('checks-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$failed = @{ windows = @(); ubuntu = @() }
$results = [Collections.Generic.List[string]]::new()

# Each step is a program with a time limit, so that a step that stops cannot hold the run for ever.
function Invoke-Step([string]$Platform, [string]$Name, [string]$Program, [string[]]$Arguments, [int]$Minutes = 40) {
    Write-Host "=== $Platform`: $Name ($(Get-Date -Format 'HH:mm:ss'), limit $Minutes min)"
    $run = Invoke-Limited $Program $Arguments ($Minutes * 60)
    $output = $run.Lines
    $exit = $run.ExitCode
    Write-Host "=== done in $($run.Seconds) s"
    $counts = @($output | ForEach-Object { "$_" } | Where-Object { $_ -cmatch '\A(Ran [0-9]+ tests? in [0-9.]+s|OK( \([a-z0-9 =,]+\))?|FAILED \([a-z0-9 =,]+\))\z' }) -join '; '
    $outcome = 'passed'
    if ($run.TimedOut) { $exit = 'timed out'; $outcome = "FAILED (stopped after the $Minutes minute limit)" }
    elseif ($exit -ne 0) { $exit = "exit $exit"; $outcome = "FAILED ($exit)" }
    if ($outcome -ne 'passed') { $failed[$Platform] += $Name; Write-Host "--- FAILED: $Name ($exit)" }
    $results.Add("| $Platform | $Name | $outcome$(if ($counts) { ": $counts" }) |")
}

# Checked before the run, and again before anything is recorded.
function Assert-PullRequestHead {
    Push-Location -LiteralPath $repository
    try { $head = (& gh pr view $PullRequest --json headRefOid --jq .headRefOid) } finally { Pop-Location }
    if ($LASTEXITCODE -ne 0 -or $head -cne $sha) { throw "Pull request $PullRequest is not at $sha, so nothing was recorded." }
}
if ($PullRequest) { Assert-PullRequestHead }

try {
    & git clone -q --no-hardlinks $repository $work
    if ($LASTEXITCODE -ne 0) { throw 'Clone failed.' }
    & git -C $work -c advice.detachedHead=false checkout -q $sha
    if ($LASTEXITCODE -ne 0) { throw 'Checkout failed.' }
    Push-Location -LiteralPath $work
    try {
        # Step names go into a public status, so they never carry a path. The exit line matches the hosted runner.
        $shells = [ordered]@{ 'Windows PowerShell' = 'powershell'; 'PowerShell 7' = $Pwsh }
        foreach ($label in $shells.Keys) {
            foreach ($test in @('windows', 'windows-update', 'legacy')) {
                Invoke-Step windows "$test.ps1 ($label)" $shells[$label] @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-Command',
                    "`$ErrorActionPreference = 'Stop'; & './tests/$test.ps1'; exit `$LASTEXITCODE")
            }
        }
        Invoke-Step windows 'packaging tests' $Python @('-B', '-m', 'unittest', 'tests.test_package') 20
        Invoke-Step ubuntu 'shellcheck' $ShellCheck @('ubuntu-install.sh') 5
        # A second clone inside Ubuntu, for Linux line endings and file permissions.
        $source = (& wsl.exe -d $Distribution -- wslpath -a ($work -replace '\\', '/'))
        if ($LASTEXITCODE -ne 0) { throw "WSL distribution $Distribution is not available." }
        $linux = @'
set -u
[ "$(id -u)" -ne 0 ] || { echo 'Run as an ordinary WSL user: root skips tests.' >&2; exit 1; }
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
git -c safe.directory='*' clone -q --no-hardlinks "$1" "$work/repo" || exit 1
cd "$work/repo" && git -c advice.detachedHead=false checkout -q "$2" || exit 1
status=0
bash -n ubuntu-install.sh || status=1
python3 -B -m unittest discover -s tests 2>&1 || status=1
sed "s|/usr/local/bin/rustctl|$PWD/ubuntu/rustctl.py|" ubuntu/rust-dedicated.service > "$work/rust-dedicated.service"
systemd-analyze verify "$work/rust-dedicated.service" || status=1
exit $status
'@
        $script = Join-Path $work '.checks.sh'
        [IO.File]::WriteAllText($script, $linux.Replace("`r`n", "`n"))
        Invoke-Step ubuntu 'bash -n, unit tests, systemd-analyze' 'wsl.exe' @('-d', $Distribution, '--', 'bash', "$source/.checks.sh", $source, $sha) 30
    } finally { Pop-Location }
} finally {
    Disable-KeepAwake
    if (Test-Path -LiteralPath $work) {
        try { Remove-Item -LiteralPath $work -Recurse -Force } catch { Write-Warning "Could not remove $work" }
    }
}

# gh takes the repository from the current folder.
Push-Location -LiteralPath $repository
if ($PullRequest) { Assert-PullRequestHead }
foreach ($platform in @('windows', 'ubuntu')) {
    $state = 'success'; $text = 'Passed on a maintainer computer'
    if ($failed[$platform].Count) { $state = 'failure'; $text = 'Failed: ' + ($failed[$platform] -join ', ') }
    if ($text.Length -gt 140) { $text = $text.Substring(0, 140) }
    Write-Host "$platform`: $text ($sha)"
    if ($Post) {
        & gh api "repos/{owner}/{repo}/statuses/$sha" -f "state=$state" -f "context=local/$platform" -f "description=$text" --silent
        if ($LASTEXITCODE -ne 0) { throw 'The status was not recorded. Push the commit first.' }
    }
}
if ($PullRequest) {
    # Versions only: no paths, account or computer name, because the comment is public.
    $inside = (& wsl.exe -d $Distribution -e bash -c '. /etc/os-release; echo $PRETTY_NAME, $(python3 --version)')
    $comment = @("Local checks of $sha with ``tools/checks.ps1``. They stand in for the hosted workflows and are not release qualification.", '',
        "Environment: Windows $([Environment]::OSVersion.Version), Windows PowerShell $(& powershell -NoProfile -Command '$PSVersionTable.PSVersion.ToString()'), PowerShell $(& $Pwsh -NoProfile -Command '$PSVersionTable.PSVersion.ToString()'), $(& $Python --version), ShellCheck $(@(& $ShellCheck --version) -match '^version:' -replace '^version: '); WSL: $inside.", '',
        '| Platform | Step | Result |', '|---|---|---|') + $results
    $file = [IO.Path]::GetTempFileName()
    try {
        [IO.File]::WriteAllText($file, ($comment -join "`n"))
        & gh pr comment $PullRequest --body-file $file | Out-Null
        if ($LASTEXITCODE -ne 0) { throw 'The comment was not recorded.' }
    } finally { Remove-Item -LiteralPath $file }
}
Pop-Location
Disable-KeepAwake
if ($failed.windows.Count -or $failed.ubuntu.Count) { exit 1 }
exit 0
