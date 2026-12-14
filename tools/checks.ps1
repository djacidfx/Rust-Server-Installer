# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2026 WildCat Studio
# Runs both workflows in .github/workflows on one commit from a Windows computer with WSL Ubuntu 24.04.
# Keep the steps here and there the same. -Post records the results as commit statuses with gh.
[CmdletBinding()]
param(
    [string]$Commit = 'HEAD',
    [switch]$Post,
    [string]$Pwsh = 'pwsh',
    [string]$Python = 'python',
    [string]$ShellCheck = 'shellcheck',
    [string]$Distribution = 'Ubuntu-24.04'
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$repository = Split-Path $PSScriptRoot
$sha = (& git -C $repository rev-parse --verify "$Commit^{commit}")
if ($LASTEXITCODE -ne 0) { throw "Unknown commit: $Commit" }
# A missing tool stops the run, so that no step is skipped and reported as passed.
foreach ($tool in @($Pwsh, $Python, $ShellCheck, 'wsl.exe')) { $null = Get-Command $tool }
# The tests start batch files by name, which this variable forbids.
$env:NoDefaultCurrentDirectoryInExePath = $null

$work = Join-Path ([IO.Path]::GetTempPath()) ('checks-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$failed = @{ windows = @(); ubuntu = @() }

function Invoke-Step([string]$Platform, [string]$Name, [scriptblock]$Run) {
    Write-Host "=== $Platform`: $Name"
    $global:LASTEXITCODE = 0
    # A program that writes to stderr is not a failure by itself; the exit code decides.
    $ErrorActionPreference = 'Continue'
    & $Run | Out-Host
    if ($LASTEXITCODE -ne 0) { $failed[$Platform] += $Name; Write-Host "--- FAILED: $Name (exit $LASTEXITCODE)" }
}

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
            foreach ($test in @('windows', 'legacy')) {
                Invoke-Step windows "$test.ps1 ($label)" {
                    & $shells[$label] -NoProfile -ExecutionPolicy Bypass -Command "`$ErrorActionPreference = 'Stop'; & './tests/$test.ps1'; exit `$LASTEXITCODE"
                }
            }
        }
        Invoke-Step windows 'packaging tests' { & $Python -B -m unittest tests.test_package }
        Invoke-Step ubuntu 'shellcheck' { & $ShellCheck ubuntu-install.sh }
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
python3 -B -m unittest discover -s tests || status=1
sed "s|/usr/local/bin/rustctl|$PWD/ubuntu/rustctl.py|" ubuntu/rust-dedicated.service > "$work/rust-dedicated.service"
systemd-analyze verify "$work/rust-dedicated.service" || status=1
exit $status
'@
        $script = Join-Path $work '.checks.sh'
        [IO.File]::WriteAllText($script, $linux.Replace("`r`n", "`n"))
        Invoke-Step ubuntu 'bash -n, unit tests, systemd-analyze' { & wsl.exe -d $Distribution -- bash "$source/.checks.sh" $source $sha }
    } finally { Pop-Location }
} finally {
    if (Test-Path -LiteralPath $work) {
        try { Remove-Item -LiteralPath $work -Recurse -Force } catch { Write-Warning "Could not remove $work" }
    }
}

# gh takes the repository from the current folder.
Push-Location -LiteralPath $repository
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
Pop-Location
if ($failed.windows.Count -or $failed.ubuntu.Count) { exit 1 }
exit 0
