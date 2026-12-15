# Academy qualification

This folder holds the repeatable procedure for qualifying the Academy's C# examples. Until it has been run, every example is **source-reviewed only**: read and checked against sources, never compiled or run on a Rust server.

## Tiers

| Tier | Meaning | How it is earned |
|---|---|---|
| source-reviewed | Read by a person against the cited sources. | The state of every example today. |
| compile-qualified | Compiles without errors against real reference assemblies. | `qualify.py compile` reports `compiled`. |
| load-tested | Loads, reloads and unloads on a disposable server with no forbidden log lines. | `qualify.py runtime` reports `load-tested` for every target the file supports. |
| runtime-qualified | Load-tested, and every scenario row below behaved as documented. | A person confirms the rows, then runs `qualify.py report --scenarios-done`. |

A page changes its wording only after a person reads `report.md` and updates `academy/licence.json` and the lessons. The driver never edits public text. `static` runs `build.py check` and `verify`, which only read and compare; they regenerate nothing.

## What is covered

- 141 C# files: 99 lesson examples, 31 project files, 11 templates; 108 lessons and 30 projects; the browser generator's Oxide and Carbon output.
- Oxide targets (139 files) and Carbon targets (all 141: Oxide-style files through Carbon's compatibility layer, and the 2 Carbon-native files).
- Windows and Ubuntu, with the installer creating each disposable server.

## Procedure

1. `python academy/qualification/qualify.py manifest` lists every example with its tags and checks the counts. Cheap; safe anywhere.
2. `python academy/qualification/qualify.py selftest` checks the logging detector, then `python academy/qualification/qualify.py static` fails on unsafe exception logging and runs the Academy check, confirms the committed editions match a fresh build, and checks each example's licence line. Cheap; safe anywhere.
3. `python academy/qualification/qualify.py plan` writes `plan.json`: one scenario list per example and target (about 1,800 runs).
4. On the test computer, with the .NET SDK installed: `qualify.py compile --references <folder> [--carbon]`. The folder holds the assemblies your own installer downloaded (the server's managed files, plus Oxide or Carbon files). The driver never fetches or copies them anywhere public.
5. On the test computer: create a profile file (below), then `qualify.py runtime --i-am-on-the-test-computer --profile profile.json --target oxide` (and again with `carbon`, using that framework's profile). It installs one plugin at a time into the disposable server's plugin folder, runs load, reload and unload, scans the server log for the forbidden strings, removes the plugin, and records the result.
6. `qualify.py report` merges everything into `report.md` with the tier of each example.
7. Run the same steps on Windows and on Ubuntu. Copy the results folders somewhere durable, then delete the disposable servers.

### Runtime profile

```json
{
  "server_log": "path to the server's log file",
  "plugin_dirs": {"oxide": "…/oxide/plugins", "carbon": "…/carbon/plugins"},
  "console": {
    "load": "command that loads {plugin}",
    "reload": "command that reloads {plugin}",
    "unload": "command that unloads {plugin}"
  },
  "settle_seconds": 8
}
```

Each console entry is a command line that sends the console command to the running server (for example through the installer's console helper or RCON). The exact commands for Oxide and Carbon are the documented separate commands: `oxide.load`, `oxide.reload`, `oxide.unload` and `c.load`, `c.reload`, `c.unload`. Oxide and Carbon need different servers, so there is one profile per framework and one run per `--target`. The driver refuses to start if a file with the same name is already in the plugin folder, and removes only the file it copied.

### Scenario rows

`plan.json` selects scenarios from each file's tags. Load, reload and unload are scripted. The rest are listed with the expected result; script them where practical and mark the remainder manual:

| Scenario | Applies to | Pass when |
|---|---|---|
| chat-command-denied / allowed | files using permissions | refusal without the permission; documented result with it |
| console-unidentified-caller | files with console commands | privileged actions are refused when the caller is unidentified |
| config-regenerates / config-corrupt | files with a config | fresh defaults; a logged warning and a safe fallback, no crash |
| data-corrupt / data-persists | files with a data file | no crash, no silent overwrite of a damaged file; state restored after reload |
| log-no-secrets-config / data / request | files with a config, a data file or web requests | the plugin logs the failed operation and exception type or status, and no planted canary, address or absolute path |
| timer-cleanup | files with timers | no output from the plugin after unload |
| web-request-failure | files with web requests | logged failure, no crash |
| dependency-missing | files calling other plugins | graceful message |
| ui-open-close | files with an interface | no leftover elements, also after a disconnect |

Also check: lessons without a complete file (9 of the 108) have their code snippets pasted into a scratch plugin and compiled; the generator's output compiles for both frameworks with its default and with unusual valid inputs; the Wiki, offline and website editions match (`static` step 2 covers the first two; the website archive check covers the third).

## Known items for review before qualification

- Examples log the failed operation and the exception type, never the exception message. `static` fails if an example or the generator output reintroduces one, and `selftest` checks that detector. The `log-no-secrets-*` scenarios confirm the same thing on a running server; framework-generated log lines are outside a plugin's control and are recorded separately.
- Carbon-native examples need Carbon references and a Carbon server; they stay GPL-3.0-only (see `academy/registers/licence-register.md`).

Results folders are never committed (`.gitignore`).
