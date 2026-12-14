# Distribution and dependency notes

The installer source is distributed under the included GNU GPL version 3 license. Rust and Steam are third-party products subject to their own terms. No game client, dedicated server, SteamCMD executable, runtime installer, map, framework or plugin is included in this source package.

- [SteamCMD](https://developer.valvesoftware.com/wiki/SteamCMD) installs app 258550 by anonymous login. Review [Steam terms](https://store.steampowered.com/subscriber_agreement/) and the applicable package license. Ubuntu uses its configured signed apt repositories, including multiverse and i386. Windows fetches Valve's bootstrap ZIP over HTTPS and accepts one fixed member after checksum verification.
- [Microsoft Visual C++ runtime](https://learn.microsoft.com/en-us/cpp/windows/latest-supported-vc-redist/) is fetched only with consent when required on Windows. Its installer must pass SHA-256 and publisher verification. Review the Microsoft dialog yourself.
- [Oxide/uMod](https://github.com/OxideMod/Oxide.Rust) and [Carbon](https://github.com/CarbonCommunity/Carbon) are downloaded from their official GitHub releases only when an administrator chooses one (in 2.0.0-rc.1, on Windows only). They remain subject to their own licenses.
- The platform scripts use their operating system's utilities, Python 3 or PowerShell. New packages installed by the operating system remain subject to their respective terms.

## Updating download pins

A changed file must stop installation. A maintainer should compare the new URL against the official distributor page, fetch over HTTPS into a disposable machine, check publisher signatures or independently published digests where available and inspect file type, expected size and exact archive entries. Valve's observed bootstrap digest is a pin, not a publisher signature. Record the source, date, digest and review evidence. Change the constants and expected archive metadata together in windows/Common.ps1 or windows/Prerequisites.ps1. Run positive, corrupted package and native signature tests. Require independent review and a clean install before publishing. Never accept a fresh digest automatically at runtime.
