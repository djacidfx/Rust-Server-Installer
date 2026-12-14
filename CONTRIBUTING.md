# Contributing

Start with the [issue tracker](https://github.com/djacidfx/Rust-Server-Installer/issues). Check ownership and current pull request bases. Use a task-specific branch in an isolated checkout. Keep changes focused, respect the GPL license and include regression tests. Do not commit downloaded binaries, local configuration or private trial data.

From the repository root run the checks appropriate to your changes.

```sh
bash -n ubuntu-install.sh
shellcheck ubuntu-install.sh tests/vm/*.sh
python3 -B -m unittest discover -s tests -v
pwsh -NoProfile -File tests/windows.ps1
pwsh -NoProfile -File tests/legacy.ps1
```

While hosted Actions jobs cannot run, `tools/checks.ps1` stands in for them. On Windows with WSL Ubuntu 24.04, PowerShell 7, Python 3 and ShellCheck it runs both workflows on one commit, and `-Post` records the results as the `local/windows` and `local/ubuntu` statuses on that commit. Record which Windows and Ubuntu versions ran. These checks do not waive independent review and are not release qualification.

Unlike a hosted runner, the script runs the commit's code under your own Windows and WSL accounts, where your GitHub sign-in is available. Run it only on code you have reviewed, or inside an isolated guest. The WSL user must not be root.

```powershell
powershell -ExecutionPolicy Bypass -File tools\checks.ps1 -Commit HEAD -Post
```

Read tests/vm/README.md in the source tree for the disposable Ubuntu test. Run native PowerShell and cmd.exe checks in an isolated Windows guest. Include the exact commit, OS, commands, observed failures, retest outcomes and limitations. Distinguish a test double from a real server. Apart from the stand-in above, local checks do not waive required hosted checks, and nothing waives independent review.

Build the release archives with `python3 tools/package.py OUTPUT_DIRECTORY [COMMIT]`. The output directory must be new; the same commit gives byte-identical archives. The version is set in `tools/package.py`, `ubuntu/rustctl.py`, `windows/Interface.ps1` and `Setup.bat`. Test from the extracted archives and keep their checksums. Do not publish without approval.

## Qualification beyond the automated tests

Simulated tests do not qualify a release. On disposable machines, with Steam consent and disposable data, also check: a clean real installation from the release archive (stable and staging), paths with spaces and Unicode, a standard Windows account and a second user's denied access, cancelled elevation, the server lifecycle and console save, a real player join locally and over a LAN, owner and moderator rights in game, persistence after restore, update and rollback, scheduled execution, interrupted setup and recovery, low disk space, and upgrade from the previous release. Do not change the firewall of the test computer without permission. Record observed results in [platforms and known limitations](docs/PLATFORMS.md).
