# Your first private server

Use the archive for your platform, downloaded from the [2.0.0-rc.1 pre-release](https://github.com/djacidfx/Rust-Server-Installer/releases/tag/v2.0.0-rc.1). The [online Administrator Handbook](https://wildcatstudio.us/rust-server-installer/handbook/) shows each step with pictures. Check its SHA-256 against the `SHA256SUMS` file of the same release. Use Get-FileHash in PowerShell or sha256sum in Ubuntu. If they differ, stop. Extract to a new directory you control.

1. Choose [Windows](../windows/README.md) or [Ubuntu](../ubuntu/README.md). Follow the copy of that guide inside your download, with a new test installation; the copy on the main branch also describes what is coming in 2.0.0. Read the changes before approving them. Windows uses an ordinary account. Ubuntu uses sudo for machine setup and a dedicated account for the game.
2. Select Quick Start. The **name** is what players see. The **identity** keeps one world's files together. Use the default identity for your first trial. The **seed** changes the terrain. Keep the initial map small.
3. Leave owner blank if you do not know your own 17-digit Steam64 account number. Never copy a stranger's ID. Quick Start uses the stable build. Review the choices and allow setup. SteamCMD downloads the dedicated server. The Rust game client is a separate product.
4. Start the server. A first world can take several minutes. If the optional support screen appears, Enter skips it. You can revisit Support WildCat Studio from management.
5. For local play on the same computer open Rust, press F1 and type `client.connect 127.0.0.1:28015`. Change 28015 if you chose another game port. A different PC needs a LAN configuration. See [networking](OPERATIONS.md).
6. Have everyone leave. Use Stop in management. Create a backup. Record the snapshot name and select Verify. Start again and check that your world returns. Do this with test data before trusting any new setup.

If a required installer file is missing, stop and re-extract the full package. Never substitute an old StartServer.bat, UpdateServer.bat or WipeServer.bat.
