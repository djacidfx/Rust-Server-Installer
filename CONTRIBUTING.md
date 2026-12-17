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

### Local checks are the standing method

Hosted Actions jobs do not currently start for this repository, so by the owner's standing decision of 2026-12-14 the checks run locally, without paid usage. The workflows in `.github/workflows` are kept and run only when started by hand. Do not register a self-hosted runner: it would let a public pull request run code on a maintainer's computer.

`tools/checks.ps1` runs both workflows' steps on one commit. It needs Windows with WSL Ubuntu 24.04, PowerShell 7, Python 3 and ShellCheck. A missing tool stops the run instead of skipping a step.

1. Push the branch and open the pull request.
2. Get an independent review of its exact head.
3. Run the checks on that head. `-Post` records the `local/windows` and `local/ubuntu` statuses on the commit, and `-PullRequest` adds a comment with the commit, versions and each step's result.

```powershell
powershell -ExecutionPolicy Bypass -File tools\checks.ps1 -Commit FULL_SHA -Post -PullRequest NUMBER
```

4. Merge only with both statuses green on the head being merged and an approval of that head. A new commit needs both again.

The script runs the commit's code under your own Windows and WSL accounts, where your GitHub sign-in is available. Run it only on code you have read, never on an unreviewed fork, or use an isolated guest. The WSL user must not be root. Run one check at a time; it removes its temporary clones when it ends.

A hosted job that was never started, with no runner, no steps and an account or billing message, says nothing about the code. Any failure with steps is real until shown otherwise. Local checks use newer Windows than the hosted image and a WSL kernel, not a full Ubuntu system, so they are not release qualification and do not waive independent review.

Read tests/vm/README.md in the source tree for the disposable Ubuntu test. Run native PowerShell and cmd.exe checks in an isolated Windows guest. Include the exact commit, OS, commands, observed failures, retest outcomes and limitations. Distinguish a test double from a real server. Nothing waives independent review.

Build the release archives with `python3 tools/package.py OUTPUT_DIRECTORY [COMMIT]`. The output directory must be new; the same commit gives byte-identical archives. The version is set in three places, which must agree: `VERSION` in `tools/package.py` (archive names and `SOURCE.txt`), `PRODUCT` in `ubuntu/rustctl.py` and `$Product` in `windows/Interface.ps1`. A release that changes the management scripts also raises the revision, kept equal on both platforms: `MANAGER_REVISION` in `ubuntu/rustctl.py` and `$ManagementRevision` in `windows/Common.ps1`. `Start-Installer.bat` prints the version in its first line as plain text; change that line to match. Test from the extracted archives and keep their checksums. Do not publish without approval.

## Qualification beyond the automated tests

Simulated tests do not qualify a release. The full procedure, with commands and expected results, is in [real-system qualification](docs/QUALIFICATION.md). On disposable machines, with Steam consent and disposable data, also check: a clean real installation from the release archive (stable and staging), paths with spaces and Unicode, a standard Windows account and a second user's denied access, cancelled elevation, the server lifecycle and console save, a real player join locally and over a LAN, owner and moderator rights in game, persistence after restore, update and rollback, scheduled execution, interrupted setup and recovery, low disk space, and upgrade from the previous release. Do not change the firewall of the test computer without permission. Record observed results in [platforms and known limitations](docs/PLATFORMS.md).
