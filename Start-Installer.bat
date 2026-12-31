@echo off
rem SPDX-License-Identifier: GPL-3.0-only
rem Copyright (C) 2023-2026 WildCat Studio
setlocal DisableDelayedExpansion
set "PSModulePath="
echo WildCat Studio - Rust Server Installer 2.1.0-alpha.2
echo Free software, unpublished development version. Use an ordinary Windows account.
echo Existing batch installations are never imported or changed automatically.
echo Read docs\MIGRATION.md before moving an existing server.
if not exist "%~dp0Install-RustServer.ps1" goto incomplete
if not exist "%~dp0windows\Common.ps1" goto incomplete
if not exist "%~dp0Manage-RustServer.ps1" goto incomplete
set "ps=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if exist "%ProgramFiles%\PowerShell\7\pwsh.exe" set "ps=%ProgramFiles%\PowerShell\7\pwsh.exe"
REM A new PC refuses scripts until a policy is chosen. Allow them for this window only, and never override a chosen policy.
set "policy="
"%ps%" -NoProfile -NonInteractive -Command "$ErrorActionPreference='Stop'; $c=@(Get-ExecutionPolicy -List | Where-Object { $_.ExecutionPolicy -ne 'Undefined' }); if (-not $c.Count) { exit 0 }; if ($c[0].ExecutionPolicy -in @('Restricted','AllSigned')) { exit 3 }; exit 1" >nul 2>nul
set "check=%errorlevel%"
if "%check%"=="0" set "policy=-ExecutionPolicy RemoteSigned"
if "%check%"=="0" echo Windows has no script setting yet, so it would refuse the installer. Its own scripts will be allowed for this window only. Nothing on your PC is changed. To cancel, close this window.
if "%check%"=="0" pause
if "%check%"=="3" echo A script setting on this PC blocks the installer, and it is left in charge. See "Scripts are blocked" in windows\README.md, or ask your administrator.
"%ps%" -NoProfile %policy% -File "%~dp0Install-RustServer.ps1"
if errorlevel 1 goto failed
pause
exit /b 0
:incomplete
echo This launcher needs the complete Windows installer folder.
echo Read README.md at https://github.com/djacidfx/Rust-Server-Installer
pause
exit /b 2
:failed
echo Setup stopped. Read windows\README.md for troubleshooting.
echo If Windows says a script is not digitally signed, unblock the downloaded ZIP in its Properties and extract it again.
echo If scripts are restricted, contact your administrator. Keep security protections enabled.
pause
exit /b 1
