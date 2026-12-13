@echo off
REM Rust Server Installer
mode 130,25 & color 02

:intro
title Rust Server Installer
echo This script will install a Rust Server on your computer.
echo.
pause
cls

:steamcmd
title Installing SteamCMD...
set steamcmd=C:\SteamCMD
echo Enter the location you want SteamCMD installed (Default: C:\SteamCMD)
echo.
set /p steamcmd="Location: "
echo.
md "%steamcmd%"
curl -SL -A "Mozilla/5.0" https://steamcdn-a.akamaihd.net/client/installer/steamcmd.zip --output "%steamcmd%"\SteamCMD.zip
cd /d "%steamcmd%"
powershell -command "Expand-Archive -Force SteamCMD.zip ./"
del SteamCMD.zip
cls
echo SteamCMD installed!
echo -------------------

:branch
title Setting Up Your Server
echo.
echo Pick Your Server Branch
echo.
echo 1: Main Branch Server
echo 2: Staging Branch Server
echo.
echo Note: There is no direct Oxide support for the Staging Branch. You will have to manually install it.
echo.
set /p choice="Enter 1 or 2: "
if not '%choice%'=='' set choice=%choice:~0,1%
cls
if '%choice%' == '1' goto rustmain
if '%choice%' == '2' goto ruststaging
echo Please Enter 1 or 2.
goto branch

:rustmain
set forceinstall=C:\RustServer
echo WARNING: Be sure there is not an existing Rust Server installation in this directory.
echo The folder should either be empty or non-existent.
echo.
echo Enter the location you want the Rust Server installed (Default: C:\RustServer)
echo.
set /p forceinstall="Location: "
md "%forceinstall%"
cd /d "%forceinstall%"
title Installing Rust Server...
"%steamcmd%"\steamcmd.exe +force_install_dir "%forceinstall%" +login anonymous +app_update 258550 +quit
REM Creating Update File (Release Server)
(
	echo @echo off
	echo REM UpdateServer.bat
	echo mode 110,20
	echo color 02
	echo title Updating Server...
	echo "%steamcmd%"\steamcmd.exe +force_install_dir "%forceinstall%" +login anonymous +app_update 258550 +quit
	echo echo.
	echo echo Rust Updated!
	echo echo.
	echo choice /c yn /m "Do you want to run your server now?: "
	echo IF ERRORLEVEL 2 exit
	echo IF ERRORLEVEL 1 goto serverstart
	echo :serverstart
	echo mode 120,30
	echo title %comspec%
	echo StartServer.bat
)>UpdateServer.bat
cls
echo Rust Server Installed!
echo ----------------------
echo.
goto modchoice

:ruststaging
set forceinstall=C:\RustStagingServer
echo WARNING: Be sure there is not an existing Rust Server installation in this directory.
echo The folder should either be empty or non-existent.
echo.
echo Enter the location you want the Rust Staging Branch Server installed (Default: C:\RustStagingServer)
echo.
set /p forceinstall="Location: "
echo.
md "%forceinstall%"
cd /d "%forceinstall%"
title Installing Rust Staging Server...
"%steamcmd%"\steamcmd.exe +force_install_dir "%forceinstall%" +login anonymous +app_update 258550 -beta staging +quit
REM Creating Update File (Staging Server)
(
	echo @echo off
	echo REM UpdateServer.bat
	echo mode 110,20
	echo color 02
	echo title Updating Server...
	echo "%steamcmd%"\steamcmd.exe +force_install_dir "%forceinstall%" +login anonymous +app_update 258550 -beta staging +quit
	echo echo.
	echo echo Rust Staging Updated!
	echo echo.
	echo choice /c yn /m "Do you want to run your server now?: "
	echo IF ERRORLEVEL 2 exit
	echo IF ERRORLEVEL 1 goto serverstart
	echo :serverstart
	echo mode 120,30
	echo title %comspec%
	echo StartServer.bat
)>UpdateServer.bat
cls
echo Rust Staging Server Installed!
echo ------------------------------
echo.
goto modchoicestaging

:modchoice
title Setting Up Your Server

echo 1: Oxide
echo 2: Carbon
echo 3: Vanilla (No Mods)
echo.
set /p mod="Would you like to install Oxide or Carbon?: "
echo.
if not '%mod%'=='' set mod=%mod:~0,1%
cls
if '%mod%' == '1' goto oxideinstall
if '%mod%' == '2' goto carboninstall
if '%mod%' == '3' goto mapchoice
echo Please Enter 1, 2, or 3.
echo.
goto modchoice

:modchoicestaging
title Setting Up Your Server

echo 1: Carbon
echo 2: Vanilla (No Mods)
echo.
set /p mod="Would you like to install Carbon?: "
echo.
if not '%mod%'=='' set mod=%mod:~0,1%
cls
if '%mod%' == '1' goto carboninstallstaging
if '%mod%' == '2' goto mapchoice
echo Please Enter 1 or 2.
echo.
goto modchoicestaging


:oxideinstall
title Installing Oxide...
curl -SL -A "Mozilla/5.0" "https://umod.org/games/rust/download" --output "%forceinstall%"\OxideMod.zip
cd /d "%forceinstall%"
powershell -command "Expand-Archive -Force OxideMod.zip ./"
del OxideMod.zip
REM Creating Update File (Oxide)
(
	echo @echo off
	echo REM UpdateServer.bat
	echo mode 110,20
	echo color 02
	echo title Updating Server...
	echo "%steamcmd%"\steamcmd.exe +force_install_dir "%forceinstall%" +login anonymous +app_update 258550 +quit
	echo echo.
	echo echo Rust Updated!
	echo pause
	echo curl -SL -A "Mozilla/5.0" "https://umod.org/games/rust/download" --output "%forceinstall%"\OxideMod.zip
	echo cd /d "%forceinstall%"
	echo powershell -command "Expand-Archive -Force OxideMod.zip ./"
	echo del OxideMod.zip
	echo echo.
	echo echo Oxide Updated!
	echo echo.
	echo choice /c yn /m "Do you want to run your server now?: "
	echo IF ERRORLEVEL 2 exit
	echo IF ERRORLEVEL 1 goto serverstart
	echo :serverstart
	echo mode 120,30
	echo title %comspec%
	echo StartServer.bat
)>UpdateServer.bat
cls
echo Oxide installed!
echo ----------------
echo.
goto mapchoice

:carboninstall
title Installing Carbon...
curl -SL -A "Mozilla/5.0" "https://github.com/CarbonCommunity/Carbon.Core/releases/download/production_build/Carbon.Windows.Release.zip" --output "%forceinstall%"\CarbonMod.zip
cd /d "%forceinstall%"
powershell -command "Expand-Archive -Force CarbonMod.zip ./"
del CarbonMod.zip
REM Creating Update File (Carbon)
(
	echo @echo off
	echo REM UpdateServer.bat
	echo mode 110,20
	echo color 02
	echo title Updating Server...
	echo "%steamcmd%"\steamcmd.exe +force_install_dir "%forceinstall%" +login anonymous +app_update 258550 +quit
	echo echo.
	echo echo Rust Updated!
	echo pause
	echo echo.
	echo choice /c yn /m "Do you want to update Carbon now?: "
	echo IF ERRORLEVEL 2 goto start
	echo IF ERRORLEVEL 1 goto carbonupdate
	echo :carbonupdate
	echo curl -SL -A "Mozilla/5.0" "https://github.com/CarbonCommunity/Carbon.Core/releases/download/production_build/Carbon.Windows.Release.zip" --output "%forceinstall%"\CarbonMod.zip
	echo cd /d "%forceinstall%"
	echo powershell -command "Expand-Archive -Force CarbonMod.zip ./"
	echo del CarbonMod.zip
	echo echo.
	echo echo Carbon Updated!
	echo :start
	echo echo.
	echo choice /c yn /m "Do you want to run your server now?: "
	echo IF ERRORLEVEL 2 exit
	echo IF ERRORLEVEL 1 goto serverstart
	echo :serverstart
	echo mode 120,30
	echo title %comspec%
	echo StartServer.bat
)>UpdateServer.bat
cls
echo Carbon installed!
echo ----------------
echo.
goto mapchoice

:carboninstallstaging
title Installing Carbon...
curl -SL -A "Mozilla/5.0" "https://github.com/CarbonCommunity/Carbon.Core/releases/download/production_build/Carbon.Windows.Release.zip" --output "%forceinstall%"\CarbonMod.zip
cd /d "%forceinstall%"
powershell -command "Expand-Archive -Force CarbonMod.zip ./"
del CarbonMod.zip
REM Creating Update File (Carbon Staging)
(
	echo @echo off
	echo REM UpdateServer.bat
	echo mode 110,20
	echo color 02
	echo title Updating Server...
	echo "%steamcmd%"\steamcmd.exe +force_install_dir "%forceinstall%" +login anonymous +app_update 258550 -beta staging +quit
	echo echo.
	echo echo Rust Staging Updated!
	echo echo.
	echo choice /c yn /m "Do you want to update Carbon now?: "
	echo IF ERRORLEVEL 2 goto start
	echo IF ERRORLEVEL 1 goto carbonupdate
	echo :carbonupdate
	echo curl -SL -A "Mozilla/5.0" "https://github.com/CarbonCommunity/Carbon.Core/releases/download/production_build/Carbon.Windows.Release.zip" --output "%forceinstall%"\CarbonMod.zip
	echo cd /d "%forceinstall%"
	echo powershell -command "Expand-Archive -Force CarbonMod.zip ./"
	echo del CarbonMod.zip
	echo echo.
	echo echo Carbon Updated!
	echo :start
	echo echo.
	echo choice /c yn /m "Do you want to run your server now?: "
	echo IF ERRORLEVEL 2 exit
	echo IF ERRORLEVEL 1 goto serverstart
	echo :serverstart
	echo mode 120,30
	echo title %comspec%
	echo StartServer.bat
)>UpdateServer.bat
cls
echo Carbon installed!
echo ----------------
echo.
goto mapchoice

:mapchoice
title Setting Up Your Server
choice /c yn /m "Are you using a custom map file? (For normal/first time installs, you likely aren't): "
cls
IF ERRORLEVEL 2 goto startproc
IF ERRORLEVEL 1 goto startcustom

:startproc
cd /d "%forceinstall%"
title Creating Your Startup File...
set serverport=28015
set /p serverport="Enter your server port (Default: 28015): "
echo.
set rconport=28016
set /p rconport="Enter your RCON port (Default: 28016): "
echo.
set queryport=28017
set /p queryport="Enter your server query port (Default: 28017): "
echo.
set identity=RustServer
echo Don't have any spaces in the identity name!
set /p identity="Enter your server identity (Default: RustServer): "
echo.
set seed=1337
set /p seed="Enter your map seed (Default: 1337): "
echo.
set worldsize=4500
set /p worldsize="Enter your world size (Default: 4500): "
echo.
set maxplayers=150
set /p maxplayers="Enter the max players (Default: 150): "
echo.
set hostname=A Simple Rust Server
set /p hostname="Enter your server's hostname (How it appears on the server browser): "
echo.
set description=An unconfigured Rust server.
set /p description="Enter your server's description: "
echo.
echo Remote console credentials are not configured by this legacy installer.
echo.
set /p serverurl="Enter your Server URL (Ex: Your Discord invite link. Can be blank if you don't have one): "
echo.
echo Reminder: Your Header Image link MUST contain ONLY the picture, at 1024x512 size
set /p headerimage="Enter your Server Header Image (Can be blank if you don't have one): "

REM Creating Start File (Procedural Map)
(
	echo @echo off
	echo RustDedicated.exe -batchmode ^^
	echo -logFile "%identity%_logs.txt" ^^
	echo +server.queryport %queryport% ^^
	echo +server.port %serverport% ^^
	echo +server.level "Procedural Map" ^^
	echo +server.seed %seed% ^^
	echo +server.worldsize %worldsize% ^^
	echo +server.maxplayers %maxplayers% ^^
	echo +server.hostname "%hostname%" ^^
	echo +server.description "%description%" ^^
	echo +server.headerimage "%headerimage%" ^^
	echo +server.url "%serverurl%" ^^
	echo +server.identity "%identity%" ^^
	echo +rcon.port %rconport% ^^
	echo +rcon.ip 127.0.0.1 ^^
	echo +rcon.web 1
)>StartServer.bat

REM Creating server.cfg (Procedural Map)
md "%forceinstall%"\server\%identity%\cfg
cd /d "%forceinstall%"\server\%identity%\cfg
(
	echo fps.limit "60"
)>server.cfg

REM Creating Wipe File (Procedural Map)
cd /d "%forceinstall%"
(
	echo @echo off
	echo REM WipeServer.bat
	echo mode 110,20
	echo color 02
	echo echo This file will allow you to wipe your server. Be sure you want to continue.
	echo echo.
	echo pause
	echo echo.
	echo choice /c yn /m "Do you want to wipe Blueprints?: "
	echo IF ERRORLEVEL 2 goto wipemap
	echo IF ERRORLEVEL 1 goto wipebp
	echo :wipebp
	echo echo.
	echo echo WARNING: THIS WILL WIPE YOUR SERVER'S MAP, PLAYER, AND BLUEPRINT DATA. BE SURE YOU WANT TO CONTINUE.
	echo pause
	echo echo.
	echo cd /d server/%identity%
	echo del *.sav
	echo del *.sav.*
	echo del *.map
	echo del *.db
	echo del *.db-journal
	echo del *.db-wal
	echo goto finishbp
	echo :wipemap
	echo echo.
	echo echo WARNING: THIS WILL WIPE YOUR SERVER'S MAP AND PLAYER DATA. BE SURE YOU WANT TO CONTINUE.
	echo pause
	echo echo.
	echo cd /d server/%identity%
	echo del *.sav
	echo del *.sav.*
	echo del *.map
	echo del player.deaths.*
	echo del player.identities.*
	echo del player.states.*
	echo del player.tokens.*
	echo del sv.files.*
	echo goto finishmap
	echo :finishbp
	echo echo.
	echo echo Server has been Map and BP Wiped!
	echo echo.
	echo echo Be sure to change your map seed in your startup batch file!
	echo echo Don't forget to delete any necessary plugin data!
	echo echo.
	echo pause
	echo exit
	echo :finishmap
	echo echo.
	echo echo Server has been Map Wiped!
	echo echo.
	echo echo Be sure to change your map seed in your startup batch file!
	echo echo Don't forget to delete any necessary plugin data!
	echo echo.
	echo pause
)>WipeServer.bat

REM Admin Check
cls
choice /c yn /m "Do you want to add yourself as an admin on the server now?: "
cls
IF ERRORLEVEL 2 goto finish
IF ERRORLEVEL 1 goto admin

:startcustom
cd /d "%forceinstall%"
title Creating Your Startup File (Custom Map)...
set serverport=28015
set /p serverport="Enter your server port (Default: 28015): "
echo.
set rconport=28016
set /p rconport="Enter your RCON port (Default: 28016): "
echo.
set queryport=28017
set /p queryport="Enter your server query port (Default: 28017): "
echo.
set identity=RustServer
echo Don't have any spaces in the identity name!
set /p identity="Enter your server identity (Default: RustServer): "
echo.
echo Use only a trusted public HTTPS .map file. RustEdit is not installed.
echo Press Enter to return to procedural setup.
set "levelurl="
set /p levelurl="Public HTTPS direct .map URL without a query string: "
if not defined levelurl goto startproc
powershell.exe -NoProfile -NonInteractive -Command "if ($env:levelurl -cnotmatch '\Ahttps://[a-zA-Z0-9][a-zA-Z0-9.-]+[.][a-zA-Z]{2,63}/[a-zA-Z0-9_./-]+[.]map\z' -or $env:levelurl.Contains('..') -or -not [Uri]::IsWellFormedUriString($env:levelurl, [UriKind]::Absolute)) { exit 1 }"
if errorlevel 1 (
    echo Invalid map URL. Use a public HTTPS .map path or press Enter.
    goto startcustom
)
set maxplayers=150
set /p maxplayers="Enter the max players (Default: 150): "
echo.
set hostname=A Simple Rust Server
set /p hostname="Enter your server's hostname (How it appears on the server browser): "
echo.
set description=An unconfigured Rust server.
set /p description="Enter your server's description: "
echo.
echo Remote console credentials are not configured by this legacy installer.
echo.
set /p serverurl="Enter your Server URL (Ex: Your Discord invite link. Can be blank if you don't have one): "
echo.
echo Reminder: Your Header Image link MUST contain ONLY the picture, at 1024x512 size
set /p headerimage="Enter your Server Header Image (Can be blank if you don't have one): "

REM Creating Start File (Custom Map)
(
	echo @echo off
	echo RustDedicated.exe -batchmode ^^
	echo -logFile "%identity%_logs.txt" ^^
	echo +server.levelurl "%levelurl%" ^^
	echo +server.queryport %queryport% ^^
	echo +server.port %serverport% ^^
	echo +server.maxplayers %maxplayers% ^^
	echo +server.hostname "%hostname%" ^^
	echo +server.description "%description%" ^^
	echo +server.headerimage "%headerimage%" ^^
	echo +server.url "%serverurl%" ^^
	echo +server.identity "%identity%" ^^
	echo +rcon.port %rconport% ^^
	echo +rcon.ip 127.0.0.1 ^^
	echo +rcon.web 1
)>StartServer.bat

REM Creating server.cfg (Custom Map)
md "%forceinstall%"\server\%identity%\cfg
cd /d "%forceinstall%"\server\%identity%\cfg
(
	echo fps.limit "60"
)>server.cfg

REM Creating Wipe File (Custom Map)
cd /d "%forceinstall%"
(
	echo @echo off
	echo REM WipeServer.bat
	echo mode 110,20
	echo color 02
	echo echo This file will allow you to wipe your server. Be sure you want to continue.
	echo echo.
	echo pause
	echo echo.
	echo choice /c yn /m "Do you want to wipe Blueprints?: "
	echo IF ERRORLEVEL 2 goto wipemap
	echo IF ERRORLEVEL 1 goto wipebp
	echo :wipebp
	echo echo.
	echo echo WARNING: THIS WILL WIPE YOUR SERVER'S MAP, PLAYER, AND BLUEPRINT DATA. BE SURE YOU WANT TO CONTINUE.
	echo pause
	echo echo.
	echo cd /d server/%identity%
	echo del *.sav
	echo del *.sav.*
	echo del *.map
	echo del *.db
	echo del *.db-journal
	echo del *.db-wal
	echo goto finishbp
	echo :wipemap
	echo echo.
	echo echo WARNING: THIS WILL WIPE YOUR SERVER'S MAP AND PLAYER DATA. BE SURE YOU WANT TO CONTINUE.
	echo pause
	echo echo.
	echo cd /d server/%identity%
	echo del *.sav
	echo del *.sav.*
	echo del *.map
	echo del player.deaths.*
	echo del player.identities.*
	echo del player.states.*
	echo del player.tokens.*
	echo del sv.files.*
	echo goto finishmap
	echo :finishbp
	echo echo.
	echo echo Server has been Map and BP Wiped!
	echo echo.
	echo echo Be sure to check your custom map link in your startup batch file!
	echo echo Don't forget to delete any necessary plugin data!
	echo echo.
	echo pause
	echo exit
	echo :finishmap
	echo echo.
	echo echo Server has been Map Wiped!
	echo echo.
	echo echo Be sure to check your custom map link in your startup batch file!
	echo echo Don't forget to delete any necessary plugin data!
	echo echo.
	echo pause
)>WipeServer.bat

REM Admin Check
cls
choice /c yn /m "Do you want to add yourself as an admin on the server now?: "
cls
IF ERRORLEVEL 2 goto finish
IF ERRORLEVEL 1 goto admin

:admin
set "steamid="
set /p steamid="Enter your Steam64 ID: "
powershell.exe -NoProfile -NonInteractive -Command "if ($env:steamid -cnotmatch '\A7656119[0-9]{10}\z' -or $env:identity -cnotmatch '\A[A-Za-z0-9][A-Za-z0-9_-]{0,31}\z') { exit 1 }; $cfg = Join-Path $env:forceinstall ('server\' + $env:identity + '\cfg\users.cfg'); if (Test-Path -LiteralPath $cfg) { Write-Host 'Existing users.cfg preserved. Use the server console to add an owner.'; exit 0 }; $ErrorActionPreference = 'Stop'; $out = [IO.File]::Open($cfg, 'CreateNew', 'Write'); try { $bytes = [Text.Encoding]::ASCII.GetBytes('ownerid ' + $env:steamid + [Environment]::NewLine); $out.Write($bytes,0,$bytes.Length) } finally { $out.Dispose() }"
if errorlevel 1 (
    echo Owner was not added. Check the Steam64 ID and folder permissions.
    exit /b 1
)
goto finish

:finish
echo All finished! You will see three batch files in %forceinstall%:
echo.
echo StartServer.bat is to launch your server.
echo UpdateServer.bat is to update your server (and Oxide if it was installed) come force wipe.
echo WipeServer.bat is to wipe your server. You will be given the choice of just a map or a full blueprint wipe.
echo.
choice /c yn /m "Do you want to run your new server now?: "
echo.
IF ERRORLEVEL 2 exit
IF ERRORLEVEL 1 goto serverstart

:serverstart
cd /d "%forceinstall%"
mode 120,30
title %comspec%
StartServer.bat
