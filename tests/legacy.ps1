# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2023-2026 WildCat Studio
$ErrorActionPreference = 'Stop'
$bat = Join-Path $PSScriptRoot '../Start-Installer.bat'
$source = Get-Content -LiteralPath $bat -Raw
if ($source -match '(?im)\b(curl|del|erase|rmdir|steamcmd|expand-archive|invoke-webrequest|bypass)\b|%\*|%[1-9]|set /p|rcon\.password|users\.cfg|goto start') {
    throw 'Launcher must never download, expand input, write settings or run maintenance.'
}
if ($source -notmatch 'DisableDelayedExpansion' -or
    [regex]::Matches($source,'"%ps%" -NoProfile %policy% -File "%~dp0Install-RustServer.ps1"').Count -ne 1) {
    throw 'Expected a fixed, quoted launcher target.'
}
$launcher = Get-Content -LiteralPath (Join-Path (Split-Path $PSScriptRoot) 'Start-Installer.bat') -Raw
if (-not $launcher.Contains('if (-not $c.Count) { exit 0 }') -or
    $launcher -notmatch '(?m)^if "%check%"=="0" set "policy=-ExecutionPolicy RemoteSigned"\r?$') { throw 'Setup must only act on the untouched default.' }
if ($launcher -notmatch '(?m)^if "%check%"=="0" pause\r?$') { throw 'Setup must not change the policy silently.' }
if ([regex]::Matches($launcher,'(?m)^pause\r?$').Count -ne 3) { throw 'Messages must stay on screen.' }
if ($launcher -match 'Bypass|Unrestricted|Set-ExecutionPolicy') { throw 'Setup weakens script policy.' }
Write-Host 'Legacy launcher static checks passed.'
if ([Environment]::OSVersion.Platform -ne 'Win32NT') { return }
$dir = Join-Path $PSScriptRoot ('Test & map ! ' + [char]0xe3 + [guid]::NewGuid())
try {
    New-Item -Type Directory -Path $dir | Out-Null
    Copy-Item -LiteralPath $bat -Destination $dir
    Push-Location -LiteralPath $dir
    try {
        & $env:ComSpec /d /c 'Start-Installer.bat "invalid&argument" <nul'
        if ($LASTEXITCODE -ne 2) { throw 'Incomplete folder must fail closed.' }
        New-Item -Type Directory -Path windows | Out-Null
        New-Item -Type File -Path windows/Common.ps1,Manage-RustServer.ps1 | Out-Null
        Set-Content -LiteralPath Install-RustServer.ps1 -Value 'if ($args.Count) { exit 3 }; exit 0' -Encoding ASCII
        & $env:ComSpec /d /c 'Start-Installer.bat "invalid&argument" <nul'
        if ($LASTEXITCODE -ne 0) { throw 'Quoted or argument-free wizard launch failed.' }
        Set-Content -LiteralPath Install-RustServer.ps1 -Value 'exit 5' -Encoding ASCII
        & $env:ComSpec /d /c 'Start-Installer.bat <nul'
        if ($LASTEXITCODE -ne 1) { throw 'Wizard failure was ignored.' }
        # Hosted runners exit with the last native code; this refusal was expected.
        $global:LASTEXITCODE = 0
    } finally { Pop-Location }
} finally { Remove-Item -LiteralPath $dir -Recurse -Force }
Write-Host 'Native cmd.exe launcher tests passed with a simulated wizard.'
