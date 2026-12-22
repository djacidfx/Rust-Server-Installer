[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L025 Plugin directories and deployment

| | |
| --- | --- |
| Module | 3 · Development environment |
| Level | Beginner |
| Time | About 30 minutes |
| Framework | Oxide and Carbon |

**What you will learn**

- Name the plugin, config, data and language folders for Oxide and Carbon
- Deploy a .cs file to the plugin folder on Windows and on Ubuntu
- Reload, unload and disable a plugin with the framework's and the installer's commands
- Check a file name and class declaration before copying

**Before you start**

- [L019 Creating a development server using Rust Server Installer](Academy-L019-Creating-a-development-server-using-Rust-Server-Installer)
- [L020 Windows development setup](Academy-L020-Windows-development-setup)
- [L021 Ubuntu development setup](Academy-L021-Ubuntu-development-setup)
- [L024 Git and version control](Academy-L024-Git-and-version-control)


## In plain English

**Deployment** means getting your finished file to the place where the server will use it. For a Rust plugin that place is a folder, and the file is a single text file ending in `.cs`. There is no installer and no build step on your side: the framework notices the file, compiles it, and starts it. This is why a plugin's file name has to be exact, why the folder name has to be right, and why a half-written file in that folder causes trouble.

Each framework keeps its files in one top-level folder inside the server: `oxide` or `carbon`. Inside are subfolders with different jobs: one for the plugin source, one for each plugin's settings, one for the information the plugin saves, one for translations, and one for logs. A plugin author needs to know which is which, because the plugin's code will read and write some of them and you will inspect them while developing.

A **hot reload** is when the framework reloads a plugin without restarting the server. It watches the plugin folder and reloads a plugin when its file changes. This makes the edit, save, copy, check loop fast, and it is also why a deployment script should be careful about *when* a file lands in the folder.

## Compatibility and framework notes

This lesson targets both Oxide and Carbon. The routes are the same; the folder names differ.

| Purpose | Oxide | Carbon |
| --- | --- | --- |
| Plugin source | `oxide/plugins` (on some installations `umod/plugins`) | `carbon/plugins` |
| Plugin settings (JSON) | `oxide/config` | `carbon/configs` (note the extra s) |
| Saved data (JSON) | `oxide/data` | `carbon/data` |
| Translations | `oxide/lang/<code>/<Plugin>.json` | `carbon/lang` (name taken from Carbon's source) |
| Logs | `oxide/logs` | `carbon/logs` (name taken from Carbon's source) |
| Extensions (compiled DLLs) | in the Oxide extension directory (name not confirmed) | `carbon/extensions` |
| Reload one plugin | `oxide.reload Name` | `c.reload Name` |
| Load, unload | `oxide.load`, `oxide.unload` | `c.load`, `c.unload` |
| Plugin list | not confirmed here (use the installer's `plugins` command) | `c.plugins` |
| Version | `oxide.version` | `c.version` |

- **Oxide hot reload.** A file watcher reloads a plugin when its file changes, controlled by the `PluginWatchers` option (default on). Dropping a `.cs` file in the folder compiles and loads it.
- **Carbon hot reload.** The `ScriptWatchers` option (default true in the `Watchers` section of `config.json`) recompiles scripts when they change. With it off you reload with `c.reload`. Carbon also loads `.cszip` packages from the same folder; Oxide has no equivalent.
- **Carbon sub-folders.** Besides `plugins`, Carbon's source defines `plugins/backups`, `plugins/debug` and `plugins/cszip_dev`. Do not put your own files in them.
- **Commands.** `o.` commands do not exist in Carbon. Carbon commands start with `c.`.
- **The installer.** Its Windows folders are `game\oxide\plugins` and `game\carbon\plugins` inside your installation folder. On Ubuntu they are `/opt/rustserver/game/oxide/plugins` and `/opt/rustserver/game/carbon/plugins`. The installer's `plugins` command lists, disables and enables plugins. On Windows a disabled plugin is moved to `disabled-plugins` beside the plugin folder; on Ubuntu it is moved to `plugins-disabled`.
- **Honest status.** The installer's framework and plugin features were only limitedly tested in the superseded 2.0.0-rc.1 (Windows only, one small test plugin). For 2.0.0, framework installation and plugin management were tried on real servers, but not with real players or third-party plugins (`docs/EXTENSIONS.md`). Expect rough edges and keep a verified backup.

> **Unverified:** This lesson could not confirm the on-disk name of Oxide's extension folder, or that every log line is written to `oxide/logs` (the documentation names it for errors). Carbon's folder names come from its source code, not from a documentation page. Look at your own server's folders to see what exists.

> **Unverified:** Whether a file watcher reacts safely to a file that is only partly copied has not been confirmed. The deploy scripts below copy in one step and the lesson advises that you save only complete files.

## Step by step

1. **Decide the target.** One development server, one framework. Know whether you are using `oxide` or `carbon`.

2. **Find the plugin folder.** Windows:

   ```powershell
   Get-ChildItem "$env:LOCALAPPDATA\WildCatRustServer\game\oxide" | Select-Object Name
   ```

   Ubuntu:

   ```bash
   sudo ls /opt/rustserver/game/oxide
   ```

   You should see `plugins`, and usually `config` or `configs`, `data`, `lang` and `logs` once plugins have run. Replace `oxide` with `carbon` and `WildCatRustServer` or `/opt/rustserver` with your own names.

3. **Check the source file.** Before you copy, make sure of three things: the file name equals the class name (`DeployProbe.cs` holds `DeployProbe`), the class declaration is on one line ending with a base type whose name ends in `Plugin`, and the namespace is `Oxide.Plugins`, never `uMod.Plugins`. The scripts below check these for you.

4. **Copy the file.** Use the script from the Complete example, or do it by hand.

   Windows:

   ```powershell
   Copy-Item .\plugins\DeployProbe.cs "$env:LOCALAPPDATA\WildCatRustServer\game\oxide\plugins\" -Force
   ```

   Ubuntu, with the owner and mode the installer's guide uses:

   ```bash
   sudo install -o rustserver -g rustserver -m 600 plugins/DeployProbe.cs /opt/rustserver/game/oxide/plugins/
   ```

5. **Watch the console.** If the server is running with its file watcher on, the framework should compile and load the plugin on its own. Lesson [Reading logs and the console while developing](Academy-L103-Reading-logs-and-the-console-while-developing) shows how to read the result.

6. **Reload on purpose.** After each new copy, ask the framework to reload. Oxide: `oxide.reload DeployProbe`. Carbon: `c.reload DeployProbe`. Type it in the server console window, in the Rust client's <kbd>F1</kbd> console if you are an owner, or through the installer's `console COMMAND` command (Windows `./Manage-RustServer.ps1 console COMMAND`, Ubuntu `sudo rustctl console COMMAND`). The installer says that command is reported as sent, not confirmed, and refuses commands that would end the server.

7. **Raise the version number each time.** Change the `[Info]` version and the version printed by the plugin, then redeploy. Seeing the new number in the console proves the new file is the one running.

8. **Unload without deleting.** For a quick pause, use `oxide.unload DeployProbe` or `c.unload DeployProbe`. To keep a plugin out for a longer time, stop the server and use the installer's `plugins` command: Windows `./Manage-RustServer.ps1 plugins -Disable DeployProbe`, Ubuntu `sudo rustctl plugins disable DeployProbe`. Enable again with `-Enable` or `plugins enable`. The installer moves the file and leaves the plugin's settings and data where they are.

9. **Clean up when done.** Remove only your own test files. Settings and data a plugin created (`config`, `data`) may be needed again, so keep them until you are sure.

## Complete example

First the plugin. It prints its version when it starts and when it unloads, so you can see each deployment arrive.

**DeployProbe.cs** (complete file)

```csharp
namespace Oxide.Plugins
{
    [Info("DeployProbe", "YourName", "1.0.0")]
    [Description("Prints its version when it loads and when it unloads, to show that a deployment reached the server.")]
    public class DeployProbe : RustPlugin
    {
        private const string PluginVersion = "1.0.0";

        private void OnServerInitialized()
        {
            Puts("DeployProbe " + PluginVersion + " is running.");
        }

        private void Unload()
        {
            Puts("DeployProbe " + PluginVersion + " is unloading.");
        }
    }
}
```

This is source-reviewed only: not compiled, not executed, not runtime-qualified.

A PowerShell deploy script, `Deploy-Plugin.ps1`. It checks the file, then copies it. It never deletes anything.

```powershell
param(
    [Parameter(Mandatory = $true)][string]$Plugin,
    [ValidateSet('oxide', 'carbon')][string]$Framework = 'oxide',
    [string]$InstallFolder = (Join-Path $env:LOCALAPPDATA 'WildCatRustServer')
)
$ErrorActionPreference = 'Stop'

$file = Get-Item -LiteralPath $Plugin
if ($file.Extension -ne '.cs') { throw 'A plugin must be a .cs file.' }

$name = $file.BaseName
if ($name -notmatch '^[A-Za-z_][A-Za-z0-9_]*$') { throw "File name '$name' is not a valid class name." }

$source = Get-Content -LiteralPath $file.FullName -Raw
if ($source -match 'namespace\s+uMod\.Plugins') { throw 'This is a uMod-framework file. Oxide and Carbon plugins use namespace Oxide.Plugins.' }

$declaration = '(?im)^\s*(?:public|private|protected|internal)?\s*class\s+' + $name + '\s+:\s+\S+Plugin\s*$'
if ($source -notmatch $declaration) {
    throw "No one-line declaration 'class $name : SomethingPlugin' found. The file name must equal the class name."
}

$target = Join-Path $InstallFolder "game\$Framework\plugins"
if (-not (Test-Path -LiteralPath $target)) { throw "Plugin folder not found: $target" }

Copy-Item -LiteralPath $file.FullName -Destination (Join-Path $target $file.Name) -Force
Write-Host "Copied $($file.Name) to $target"
Write-Host "Now reload it in the server console, for example: $(if ($Framework -eq 'oxide') { 'oxide.reload' } else { 'c.reload' }) $name"
```

The Ubuntu version, `deploy-plugin.sh`:

```bash
#!/usr/bin/env bash
# Usage: bash deploy-plugin.sh plugins/DeployProbe.cs [oxide|carbon]
set -euo pipefail

plugin="${1:?Give the path of a .cs file}"
framework="${2:-oxide}"
root="${RUST_SERVER_ROOT:-/opt/rustserver}"

case "$framework" in oxide|carbon) ;; *) echo "Framework must be oxide or carbon." >&2; exit 1 ;; esac
[ "${plugin##*.}" = "cs" ] || { echo "A plugin must be a .cs file." >&2; exit 1; }

[ -f "$plugin" ] || { echo "File not found: $plugin" >&2; exit 1; }

name="$(basename "$plugin" .cs)"
[[ "$name" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || { echo "File name '$name' is not a valid class name." >&2; exit 1; }

if tr -d '\r' < "$plugin" | grep -Eq 'namespace[[:space:]]+uMod\.Plugins'; then
    echo "This is a uMod-framework file. Use namespace Oxide.Plugins." >&2; exit 1
fi
if ! tr -d '\r' < "$plugin" | grep -Eiq "^[[:space:]]*(public|private|protected|internal)?[[:space:]]*class[[:space:]]+${name}[[:space:]]+:[[:space:]]+[^[:space:]]*Plugin[[:space:]]*$"; then
    echo "No one-line declaration 'class $name : SomethingPlugin' found." >&2; exit 1
fi

target="$root/game/$framework/plugins"
[ -d "$target" ] || sudo test -d "$target" || { echo "Plugin folder not found: $target" >&2; exit 1; }

sudo install -o rustserver -g rustserver -m 600 "$plugin" "$target/"
echo "Copied $name.cs to $target"
if [ "$framework" = "oxide" ]; then echo "Reload: oxide.reload $name"; else echo "Reload: c.reload $name"; fi
```

Both scripts are source-reviewed only: they have not been run by the Academy.

## How the code works

**`DeployProbe.cs`.** The plugin has two hooks, methods the framework calls at set moments. `OnServerInitialized` runs when the server has finished starting (and also when the plugin is loaded on an already running server). `Unload` runs when the plugin is unloaded or reloaded. `Puts` prints a line to the console. `const` marks a value that never changes. Keep `PluginVersion` equal to the version in `[Info]`.

**The PowerShell script.**

- `param(...)` declares the inputs. `Mandatory` forces you to name the file. `ValidateSet` allows only `oxide` or `carbon`.
- `$ErrorActionPreference = 'Stop'` makes any error end the script instead of continuing.
- The `.cs` and name checks reject files that would fail Oxide's loader anyway. Oxide requires the file name to equal the class name and uses a pattern for the class declaration: one line, an optional access word, `class`, the name, a colon and a base type whose name ends in `Plugin`. The script copies that rule.
- The `uMod.Plugins` check mirrors Oxide's loader, which rejects such files with the message that the file "is a uMod plugin, not an Oxide plugin".
- `Join-Path` builds the target folder, `Test-Path` confirms it, and `Copy-Item -Force` copies, overwriting the older version. The last line prints the reload command for the chosen framework.

**The bash script.** `set -euo pipefail` makes bash stop on errors and unset variables. `${1:?message}` demands an argument. `tr -d '\r'` removes Windows line endings before `grep` looks for the declaration. `sudo install ... -m 600` copies with the owner and mode from the installer's guide. `RUST_SERVER_ROOT` lets you override the default `/opt/rustserver` for an added server.

## Expected behavior

If the plugin loads, you should see, in order: the framework announcing it is loading `DeployProbe` (Oxide's documentation shows a line of the form `Loading plugin ...`), then the plugin's own `Puts` line `DeployProbe 1.0.0 is running.` after the server has initialised or immediately if the server is already running. Reloading should print the `is unloading` line first and then the `is running` line again. After you raise the version, the new number should appear.

If the file name and class do not match, or the class has a constructor, or the declaration spans two lines, the loader should report an error and the plugin should not load. That error text is explained in lesson [Reading logs and the console while developing](Academy-L103-Reading-logs-and-the-console-while-developing).

## Common mistakes

- **Wrong folder.** A plugin in `oxide/plugins` on a Carbon server (or the reverse) is not read by the framework that is running. Carbon copies Oxide's folders only once, on its first start after install, so a file you add later is not picked up.
- **Wrong file name.** `deployprobe.cs` or `DeployProbe (1).cs` (a browser's duplicate naming) does not match the class. The loader logs that the file name must match the main class.
- **Class declaration over two lines**, or a constructor, or `namespace uMod.Plugins`.
- **Copying a half-saved file.** An editor with autosave can trigger a reload on every few characters.
- **Deploying the build output** (`.dll`) instead of the `.cs`.
- **Wrong owner on Ubuntu.** A file the server account cannot read is not loaded. Use `sudo install -o rustserver ...`.
- **Using `o.reload` on Carbon.** Carbon does not recognise `o.` commands.
- **Moving a plugin to a different framework without its settings.** Oxide's `config` becomes Carbon's `configs`.

## Troubleshooting

| Symptom | Likely cause and fix |
| --- | --- |
| Nothing happens after copying | The watcher may be off, or the server is stopped. Reload by hand, or restart. Check the framework is installed (`oxide.version` or `c.version`). |
| "Plugin filename X.cs must match the main class" | Rename the file or the class so they are identical. |
| "Main plugin class should not have a constructor defined" | Remove the constructor and do start-up work in `Init` or `OnServerInitialized`. |
| "is a uMod plugin, not an Oxide plugin" | Change `namespace uMod.Plugins` to `namespace Oxide.Plugins`, and do not use the uMod framework's APIs. |
| Old behaviour continues | The reload did not run, or an older copy exists in the disabled plugins folder. Check the version line. |
| Permission denied on Ubuntu | Use `sudo install` from your own folder. |
| Plugin compiles on Oxide but not Carbon | Namespace or API differences (lesson [Carbon-specific features and compatibility](Academy-L088-Carbon-specific-features-and-compatibility)). |

## Security considerations

**Naive version.** You set up an editor task that copies every saved file straight into the live server's plugin folder, you give the plugin folder world-write permission so the task never fails, and you keep the server's password in the task.

**Why that is unsafe.** A plugin is code that runs with the server account's access. Anything that can write to the plugin folder can run its own code on your server. A world-writable folder lets any account and any program do that. Automatic deployment of unfinished code to a live server loads a half-typed mistake or a debug command into the game, and a password in a task file is copied wherever the file goes.

**Safer version.**

- Deploy only to your development server. Move code to a live server by a deliberate step after review (lesson [Backups, rollback and safe updates](Academy-L095-Backups-rollback-and-safe-updates)).
- Keep the plugin folder's permissions as the installer made them. Use `sudo install` with the server account as owner and mode `600`.
- Read a file before you copy it. Never copy a `.cs` file you did not write or review into any plugin folder.
- Keep passwords out of scripts. This lesson's scripts need none.
- Back up before you change anything (the installer's backup includes plugins, settings and data).
- Remember that a deployed plugin can read your configuration and data folders. Do not let a test plugin share a server with real player data.

## Performance considerations

Every reload makes the framework compile the file again. Oxide compiles in a separate program and, by default, shuts that program down after 60 idle seconds (`IdleTimeout`), so the first compile after a quiet period is slower. Loading several plugins at the same time multiplies the work. An editor that saves automatically every second, combined with a watcher, can cause a reload loop: turn autosave off or set a long delay while a watcher is on. In plugin code, hooks and timers run on the server's main thread, so work done in `OnServerInitialized` delays server start. Leave heavy work out of start-up hooks, and clean up any timer in `Unload` (lesson [Timers and scheduled tasks](Academy-L083-Timers-and-scheduled-tasks)).

## Practice exercises

1. Write down the full plugin, config and data folder paths for your server and framework.
2. Save `DeployProbe.cs` and deploy it by hand to your development server. Reload it.
3. Change the version to `1.0.1` in both places, redeploy with the script and confirm the new number appears.
4. Use the installer's `plugins` command to disable and enable the plugin. What happened to the file?
5. Break the file name on purpose (`DeployProbe2.cs`) and run the script. What does it say, and what would the server say?

## Exercise solutions

<details>
<summary>Solution 1</summary>

Oxide on Windows: `...\WildCatRustServer\game\oxide\plugins`, `...\oxide\config`, `...\oxide\data`. Carbon: replace `oxide` with `carbon` and `config` with `configs`. On Ubuntu the same under `/opt/rustserver/game`.

</details>


<details>
<summary>Solution 2</summary>

After the copy the framework should compile and load the plugin; the `Puts` line proves it. If it does not, check the console text and the framework folder name first.

</details>


<details>
<summary>Solution 3</summary>

The `is running` line should change from `1.0.0` to `1.0.1`. If the old number still shows, the reload did not run or the file landed in the wrong folder.

</details>


<details>
<summary>Solution 4</summary>

Disabling (with the server stopped, as the installer requires) moves the `.cs` file to the installer's disabled folder (`disabled-plugins` on Windows, `plugins-disabled` on Ubuntu). Nothing is deleted, and settings and data stay. Enabling moves the file back.

</details>


<details>
<summary>Solution 5</summary>

The script throws "No one-line declaration 'class DeployProbe2 : ...' found" and copies nothing. The server's loader would report that the plugin filename must match the main class.

</details>


## Knowledge check

**Question:** Where do Carbon plugin settings live?

- carbon/config
- carbon/configs
- carbon/plugins

<details>
<summary>Show the answer</summary>

**Answer:** carbon/configs

Oxide's folder is `config`; Carbon's is `configs`.

</details>


**Question:** Which command reloads a plugin called DeployProbe on Carbon?

- oxide.reload DeployProbe
- c.reload DeployProbe
- carbon.restart DeployProbe

<details>
<summary>Show the answer</summary>

**Answer:** c.reload DeployProbe

Carbon commands use the c. prefix and o. commands are not recognised.

</details>


**Question:** What must be true of a plugin's file name in Oxide?

- It must equal the main class name
- It must end in .dll
- It must contain the version

<details>
<summary>Show the answer</summary>

**Answer:** It must equal the main class name

Oxide's loader reports an error when the file name does not equal the class name.

</details>


**Question:** What do you deploy to the server?

- The built .dll
- The .cs source file
- The .csproj

<details>
<summary>Show the answer</summary>

**Answer:** The .cs source file

The server compiles plugin source itself.

</details>


## Further reading

- [Oxide docs: installing plugins](https://docs.oxidemod.com/guides/owners/install-plugins) for where plugin files go and the compile-on-drop behaviour.
- [Oxide docs: plugin lifecycle](https://docs.oxidemod.com/guides/developers/plugin-lifecycle) for the order `Init`, `Loaded`, `OnServerInitialized`, `Unload` and for hot reload.
- [Oxide docs: owner commands](https://docs.oxidemod.com/guides/owners/commands) for `oxide.load`, `oxide.unload` and `oxide.reload`.
- [Carbon: configuring Carbon](https://github.com/CarbonCommunity/Carbon.Documentation/blob/main/docs/owners/configuring-carbon.md) for the `Watchers` settings and the `configs` folder.
- [Carbon: porting from Oxide](https://github.com/CarbonCommunity/Carbon.Documentation/blob/main/docs/owners/oxide-porting.md) for `c.` commands and folder differences.


---

← [L024 Git and version control](Academy-L024-Git-and-version-control) | [L103 Reading logs and the console while developing](Academy-L103-Reading-logs-and-the-console-while-developing) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
