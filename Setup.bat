@echo off
setlocal DisableDelayedExpansion
set "PSModulePath="
echo WildCat Studio - Rust Server Installer
echo Free development preview. Use an ordinary Windows account.
echo Existing batch installations are never imported or changed automatically.
echo Read docs\MIGRATION.md before moving an existing server.
if not exist "%~dp0Install-RustServer.ps1" goto incomplete
if not exist "%~dp0windows\Common.ps1" goto incomplete
if not exist "%~dp0Manage-RustServer.ps1" goto incomplete
set "ps=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if exist "%ProgramFiles%\PowerShell\7\pwsh.exe" set "ps=%ProgramFiles%\PowerShell\7\pwsh.exe"
REM A new PC refuses scripts until a policy is chosen. Allow them for this window only, and never override a chosen policy.
set "policy="
"%ps%" -NoProfile -NonInteractive -Command "$ErrorActionPreference='Stop'; exit @(Get-ExecutionPolicy -List | Where-Object { $_.ExecutionPolicy -ne 'Undefined' }).Count" >nul 2>nul && set "policy=-ExecutionPolicy RemoteSigned"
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
