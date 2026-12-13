@echo off
setlocal DisableDelayedExpansion
echo WildCat Studio - Rust Server Installer
echo Free development preview. Use an ordinary Windows account.
echo Existing batch installations are never imported or changed automatically.
echo Read docs\MIGRATION.md before moving an existing server.
if not exist "%~dp0Install-RustServer.ps1" goto incomplete
if not exist "%~dp0windows\Common.ps1" goto incomplete
if not exist "%~dp0Manage-RustServer.ps1" goto incomplete
if exist "%ProgramFiles%\PowerShell\7\pwsh.exe" goto modern
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -File "%~dp0Install-RustServer.ps1"
goto result
:modern
"%ProgramFiles%\PowerShell\7\pwsh.exe" -NoProfile -File "%~dp0Install-RustServer.ps1"
:result
if errorlevel 1 goto failed
exit /b 0
:incomplete
echo This launcher needs the complete Windows installer folder.
echo Read README.md at https://github.com/djacidfx/Rust-Server-Installer
exit /b 2
:failed
echo Setup stopped. Read windows\README.md for troubleshooting.
echo If scripts are restricted, contact your administrator. Keep security protections enabled.
exit /b 1
