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

Read tests/vm/README.md in the source tree for the disposable Ubuntu test. Run native PowerShell and cmd.exe checks in an isolated Windows guest. Include the exact commit, OS, commands, observed failures, retest outcomes and limitations. Distinguish a test double from a real server. Local checks do not waive required hosted checks or independent review.

Build the release archives with `python3 tools/package.py OUTPUT_DIRECTORY [COMMIT]`. The output directory must be new; the same commit gives byte-identical archives. The version is set in `tools/package.py`, `ubuntu/rustctl.py`, `windows/Interface.ps1` and `Setup.bat`. Test from the extracted archives and keep their checksums. Do not publish without approval.
