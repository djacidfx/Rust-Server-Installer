[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L098 Packaging and documentation

| | |
| --- | --- |
| Module | 12 · Publishing and maintenance |
| Level | Intermediate |
| Time | About 35 minutes |
| Framework | General |

**What you will learn**

- Choose what goes into a plugin release and what must stay out
- Write a README that documents features, commands, permissions, configuration and data files
- Declare dependencies so a missing plugin is reported clearly
- Add an in-game help command that stays in step with the README
- Build a .gitignore that keeps game assemblies and build output out of the repository

**Before you start**

- [L096 Semantic versioning and changelogs](Academy-L096-Semantic-versioning-and-changelogs)
- [L097 Licensing and intellectual property](Academy-L097-Licensing-and-intellectual-property)


## In plain English

**Packaging** means getting your plugin into a form another person can install without asking you questions. For a Rust server plugin that is usually very small: one `.cs` file that the server owner drops into the plugins folder. Packaging is therefore less about compression and more about three things: what is inside the file, what travels with it, and what is written down.

**Documentation** is the written explanation. Owners read it before they install (what does it do, is it safe, what must I configure?) and after (how do I grant the permission, what does this setting mean?). Players read part of it in game (what commands exist?). If your documentation is missing or wrong, you will answer the same questions many times, and owners will uninstall rather than guess.

Think of a release as a small box with four contents:

1. **The plugin file**, with an accurate `[Info]` version and a one-sentence `[Description]`.
2. **A README** that explains the plugin in the order an owner needs it.
3. **A changelog and a licence** (covered in the two previous lessons: [Semantic versioning and changelogs](Academy-L096-Semantic-versioning-and-changelogs) and [Licensing and intellectual property](Academy-L097-Licensing-and-intellectual-property)).
4. **Nothing else**: no game assemblies, no compiled leftovers, no secrets.

> **Note:** Folder names in this lesson such as `oxide/plugins` and `carbon/plugins` are the ones given in the Oxide and Carbon documentation. The release folder layout in the second half is a suggestion for your own downloads, not a format that Oxide, uMod or Carbon requires.

## Compatibility and framework notes

This lesson targets **both** Oxide and Carbon, using the Oxide-style dialect that Carbon also loads.

What is the same:

- A plugin is a single `.cs` file placed in `oxide/plugins` on Oxide or `carbon/plugins` on Carbon. The file name must equal the main class name.
- Configuration files are written by the framework on first load: `oxide/config/<PluginName>.json` on Oxide, and in Carbon's `configs` folder (note the final `s`) under `carbon/`.
- Data files live in `oxide/data` or `carbon/data`. Language files live under `oxide/lang/<code>/<PluginName>.json`.
- A plugin that needs another plugin declares it with a line `// Requires: OtherPlugin` on its own line, near the top of the file. On Oxide the plugin then refuses to start if the other plugin is missing.

What differs:

- **uMod's approval guide** asks for dependencies to be declared on the plugin page as well as in the `// Requires:` comment, for documentation covering features, permissions and commands, for configuration of values that differ between servers, for player-facing messages through the Lang API with English as the default, and for no use of `System.Reflection`. The README structure below is built to satisfy the documentation rule.
- **Carbon** can also run a plugin packaged as a `.cszip`: a zip of several `.cs` files in one namespace that share a `partial class`, with the main file carrying `[Info]`. This format is Carbon-only. It does not exist on Oxide. Use it only if you are publishing for Carbon.
- Oxide's source also supports `// Reference:` lines for extra assemblies, but you rarely need them, and an unneeded reference only adds a point of failure.

> **Unverified:** Carbon's handling of `// Requires:` comments was not confirmed by the sources the Academy read, and Carbon's implicit `using` list for plugins was not read directly. For a plugin meant for both frameworks, write explicit `using` lines and test the dependency behaviour on both.

> **Unverified:** Game members such as `BasePlayer` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

## Step by step

1. **Clean the plugin file.** Remove debugging `Puts` lines you no longer need, commented-out experiments and any test values. Check that the class declaration is on one line, the class has no constructor and the file name matches the class name.
2. **Move anything that differs between servers into configuration.** uMod's guide asks that values that vary between servers are not hard-coded. In the example below the greeting text and its length limit are configuration, not constants.
3. **Register every permission with the plugin's lower-case name as a prefix**, such as `packagedgreeter.use`. Write each one in the README.
4. **Write the in-game help.** Add one chat command that lists the commands the caller may use. Keep it generated from the same constants you use in the code so the two cannot drift apart.
5. **Create the repository layout.** In your project folder:
   - `PackagedGreeter.cs` (the plugin)
   - `README.md`
   - `CHANGELOG.md`
   - `LICENSE`
   - `.gitignore`
6. **Create the `.gitignore`.** Oxide's best-practices page suggests ignoring `*.dll`, `*.pdb` and `obj/`. That list keeps game assemblies, which you must not redistribute, out of the repository. The commands are just after this list.
7. **Write the README** from the skeleton below. Fill in every heading; delete none, because an owner who sees "Permissions: none" knows you thought about it.
8. **Build the download.** Create a folder `PackagedGreeter-1.0.0` containing the five files. Compress it with the tool you prefer (Windows File Explorer or `Compress-Archive` in PowerShell; `zip -r` on Ubuntu). Name the archive after the plugin and version, so owners can see what they have.
9. **Read your own README as a stranger.** On a spare test server, follow only what the README says. Fix every place where you had to guess.

Commands for step 6. On Windows (PowerShell):

```powershell
Set-Content -Path .gitignore -Value @("*.dll", "*.pdb", "bin/", "obj/") -Encoding ascii
```

On Ubuntu (bash):

```bash
printf '%s\n' '*.dll' '*.pdb' 'bin/' 'obj/' > .gitignore
```

The README skeleton:

```text
# PackagedGreeter

One sentence: greets players with a message the owner chooses.

> Unofficial plugin. Not made, endorsed or supported by Facepunch Studios,
> Oxide, uMod or Carbon.

## Requirements

- Rust dedicated server with Oxide or Carbon (name the versions you tested).
- No other plugins. (Or: // Requires: PluginName, with a link.)

## Installation

1. You do not need to restart the server: it loads new plugin files on its own.
2. Copy PackagedGreeter.cs into oxide/plugins (Oxide) or carbon/plugins (Carbon).
3. Check the console for the loading line.
4. Edit the generated config file, then reload the plugin.

## Commands

| Command | Who | What it does |
| --- | --- | --- |
| /greeter | Players with packagedgreeter.use | Shows the greeting |
| /greeter_help | Everyone | Lists the commands |

## Permissions

| Permission | Purpose |
| --- | --- |
| packagedgreeter.use | Allows /greeter |

Grant with: oxide.grant group default packagedgreeter.use
On Carbon:  c.grant group default packagedgreeter.use

## Configuration

File: oxide/config/PackagedGreeter.json (Carbon: carbon/configs/PackagedGreeter.json)

| Key | Default | Meaning |
| --- | --- | --- |
| Greeting text | Welcome to the server! | Text shown by /greeter |
| Maximum greeting length | 120 | Longer text is shortened |

## Data

This plugin stores no player data.

## Privacy

This plugin does not contact any web server and collects no personal data.

## Support

Where to report problems and what to include (version numbers, console lines, steps to repeat).

## Licence

MIT. See LICENSE. Documentation is CC-BY-4.0.
```

## Complete example

This original plugin has a typed configuration, a permission, one command that does real work and one help command. It uses Oxide-style syntax and is meant to run on Carbon too. It is source-reviewed only: not compiled, not executed, not runtime-qualified. Save it as `PackagedGreeter.cs` in `oxide/plugins` or `carbon/plugins`.

**PackagedGreeter.cs** (complete file)

```csharp
using System;
using Newtonsoft.Json;

namespace Oxide.Plugins
{
    [Info("PackagedGreeter", "WildCat Studio", "1.0.0")]
    [Description("Greets players with a message the owner chooses and lists its own commands.")]
    public class PackagedGreeter : RustPlugin
    {
        private const string PermissionUse = "packagedgreeter.use";

        private Configuration config;

        private class Configuration
        {
            [JsonProperty("Greeting text")]
            public string GreetingText = "Welcome to the server!";

            [JsonProperty("Maximum greeting length")]
            public int MaxLength = 120;
        }

        protected override void LoadDefaultConfig()
        {
            config = new Configuration();
        }

        protected override void LoadConfig()
        {
            base.LoadConfig();
            try
            {
                config = Config.ReadObject<Configuration>();
                if (config == null)
                {
                    throw new Exception("Configuration is empty.");
                }
            }
            catch (Exception)
            {
                PrintWarning("The configuration file could not be read. Using defaults.");
                LoadDefaultConfig();
            }

            if (config.MaxLength < 1)
            {
                PrintWarning("Maximum greeting length must be at least 1. Using 120.");
                config.MaxLength = 120;
            }

            SaveConfig();
        }

        protected override void SaveConfig()
        {
            Config.WriteObject(config, true);
        }

        private void Init()
        {
            permission.RegisterPermission(PermissionUse, this);
        }

        [ChatCommand("greeter")]
        private void CommandGreeter(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, PermissionUse))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            string text = config.GreetingText ?? string.Empty;
            if (text.Length > config.MaxLength)
            {
                text = text.Substring(0, config.MaxLength);
            }

            player.ChatMessage(text);
        }

        [ChatCommand("greeter_help")]
        private void CommandGreeterHelp(BasePlayer player, string command, string[] args)
        {
            player.ChatMessage("/greeter - show the greeting (needs " + PermissionUse + ")");
            player.ChatMessage("/greeter_help - show this list");
        }
    }
}
```

> **Note:** Player-facing text here is plain strings to keep the example short. uMod's approval guide asks for player messages through the Lang API with English as the default. For a plugin you submit to uMod, move these strings into `LoadDefaultMessages` as shown in the localisation lessons.

## How the code works

- **`using System;`** lets us write `Exception` without its full name. **`using Newtonsoft.Json;`** gives us `JsonProperty`. Newtonsoft.Json is the library Oxide uses to read and write JSON (a text format of named values in braces) for config and data files.
- **`Configuration`** is a nested class, a small container holding the settings. Each public field is one setting with a default after the equals sign. `[JsonProperty("Greeting text")]` makes the setting appear in the file under that readable name.
- **`LoadDefaultConfig()`** is called when no config file exists. It builds a fresh `Configuration` with the defaults.
- **`LoadConfig()`** first calls `base.LoadConfig()`, which creates the file from defaults if it is missing. Then we read it into our object. If the file is damaged JSON, reading throws an exception (an error value), the `catch` block logs a warning with `PrintWarning` and falls back to defaults, so a typo in the file does not stop the plugin. Be aware of one side effect: `LoadConfig()` ends by calling `SaveConfig()`, so after a fallback the defaults are written over the damaged file and the owner's edits are lost. Copy a config file before you experiment with it.
- **The `MaxLength` check** is *input validation*: the config file is edited by hand, so we do not trust it. A value below 1 is replaced and reported.
- **`SaveConfig()`** writes the current settings back to the file. `WriteObject(config, true)` writes them immediately.
- **`Init()`** registers the permission. The prefix `packagedgreeter.` matches the lower-case plugin name.
- **`/greeter`** checks the permission, then takes the configured text (`?? string.Empty` replaces a missing value with empty text), cuts it to `MaxLength` characters with `Substring`, and sends it.
- **`/greeter_help`** has no permission check: it only names the commands, and it builds the permission text from the constant, so renaming the permission updates the help text too.

## Expected behavior

If the plugin loads, the console should show the loading line. On first load the framework should create a JSON configuration file for the plugin: on Oxide in `oxide/config`, on Carbon in the `configs` folder under `carbon`. It should contain the two keys `Greeting text` and `Maximum greeting length` with their defaults.

A player in a group holding `packagedgreeter.use` who types `/greeter` should see "Welcome to the server!" in chat. Anyone can type `/greeter_help` and should see two lines. After you edit the greeting in the config file and reload the plugin (`oxide.reload PackagedGreeter` or `c.reload PackagedGreeter`), `/greeter` should show the new text.

If you break the JSON on purpose (delete a closing brace) and reload, you should see the warning from the plugin and the defaults in use, and the plugin should stay loaded. The framework may also log its own error about the damaged file. Because the plugin then saves the defaults, the file you broke is replaced.

## Common mistakes

- **Shipping `Assembly-CSharp.dll` or other game files "to help".** They are Facepunch's property. Fix: ignore `*.dll` and tell owners nothing needs to be added.
- **A README that never mentions permissions.** Owners then install, find the command silently refused and uninstall. Fix: list every permission and show the grant command for Oxide and for Carbon (`oxide.grant` and `c.grant`).
- **Documenting `oxide/config` only.** Carbon owners have `carbon/configs`. Fix: name both.
- **Config keys renamed between releases without telling anyone.** Old settings are silently ignored. Fix: list renames under **Changed** in the changelog and bump the MAJOR version (see [Semantic versioning and changelogs](Academy-L096-Semantic-versioning-and-changelogs)).
- **Hard-coding values that differ between servers**, such as a Discord address or a message. Fix: configuration.
- **A help command that lists commands that no longer exist.** Fix: build the text from constants, and add "help text matches commands" to your release checklist.
- **Writing `// Requires:` with extra words on the same line.** The loader matches the line as a pattern, so extra words can stop it working. Put it alone on a line.
- **Forgetting the unofficial statement** in the README and on the download page.

## Troubleshooting

- **No config file appears.** On first load the framework calls `LoadDefaultConfig()` and then `SaveConfig()` when the file is missing. Check that the plugin loaded without compile errors, that the method is spelt exactly and that you looked in the right folder (`oxide/config` or `carbon/configs`).
- **Your edits to the config file do not take effect.** Reload the plugin after saving the file (`oxide.reload PackagedGreeter` or `c.reload PackagedGreeter`). The config watcher may also reload it, depending on the framework settings.
- **"Missing plugin name prefix" warning (Oxide).** The permission does not start with the lower-case plugin name and a dot. Rename it.
- **The plugin refuses to load because another plugin is missing.** A `// Requires:` line names a plugin that is not in the plugins folder. Install it, or remove the line if you do not need it.
- **Config values appear duplicated or doubled after reload.** Lists in a config can be re-added when defaults are merged with the file. Oxide's data-storage guide mentions `ObjectCreationHandling.Replace` for this; if you use lists, read that guide.
- **The plugin fails to compile with an unknown type `JsonProperty`.** The `using Newtonsoft.Json;` line is missing.

## Security considerations

The configuration file is edited by a person, so it is **input**. The README is also read by people who will copy commands from it.

**Naive version.** A plugin reads a number from the config and uses it directly, and the README tells owners to paste an address into the file:

*Fragment, not a complete file:*

```csharp
// Naive: no validation, and secrets in plain documentation.
int length = config.MaxLength;
string text = config.GreetingText.Substring(0, length);
```

This is unsafe for two reasons. If `MaxLength` is larger than the text, `Substring` throws an exception on every command until someone fixes the file. If it is negative, the same happens. A plugin that fails on a typo in a config file is easy to break, and the failure appears to players as a dead command. The text could also contain very long content that floods chat.

**Safer version.** Validate on load (as the example does with `MaxLength`), cut by the smaller of the two lengths, and treat a missing value as empty. The example does the check once at load, and the cut at the command; for even more safety, use the smaller of `text.Length` and `MaxLength` in the `Substring` call.

Documentation has its own risks:

- Never put real webhook addresses, keys or server passwords in a README or example config. A Discord webhook address is a credential: anyone holding it can post to the channel. Use a placeholder such as `PUT-YOUR-WEBHOOK-HERE` and tell owners to keep the real one out of screenshots and bug reports.
- Tell owners which permissions are powerful. A permission that allows item giving or teleporting should be called out with a warning, and should not be granted to the default group.
- Do not tell owners to turn off security features, such as the permission system or any other protection, to make your plugin work.

## Performance considerations

- Read configuration once at load into a typed object, as the example does. Do not call `Config[...]` in a frequently called hook such as a damage or movement hook, because every lookup searches the loaded settings.
- Keep large tables of data out of the plugin source. A big embedded list makes the file harder to read and has to be compiled on every change. Put bulk data in a data file instead.
- Split a `.cszip` plugin into files for readability, not for speed.
- Keep the in-game help short; each `ChatMessage` call is a separate message to the player.
- Do not save the configuration on every command. The example saves in `LoadConfig` and nowhere else.

## Practice exercises

1. **Write the README.** Take a plugin of your own and fill in every heading of the README skeleton. Include a permissions table.
2. **Add a config setting.** Add `"Show greeting to everyone"` (a true/false setting, default false) to the example configuration. Describe what you must change in the plugin, the README table and the changelog.
3. **Fix the cut.** Rewrite the `Substring` part of `/greeter` so it can never throw, even if the config file is edited to an unexpected value after load.
4. **Document a dependency.** Your plugin calls another plugin called `Economics` when it is present. Write the lines you would add to the code header and the README, and say what happens if the other plugin is missing.
5. **Review a stranger's README.** Find a plugin README (your own earlier work is fine) and list five questions an owner would have that it does not answer.

## Exercise solutions

<details>
<summary>Solution 1</summary>

Check that you wrote Requirements, Installation, Commands, Permissions, Configuration, Data, Privacy, Support and Licence. Each permission should show the grant command for both frameworks: `oxide.grant group default <permission>` and `c.grant group default <permission>`. A good test is whether a stranger could install the plugin without asking you anything.

</details>


<details>
<summary>Solution 2</summary>

Code: add a `public bool ShowToEveryone = false;` field with `[JsonProperty("Show greeting to everyone")]` to `Configuration`, and use it in the command. README: a new row in the Configuration table with the default and meaning. Changelog: **Added** entry under a new MINOR version, because existing setups keep working with the default `false`. Existing config files will gain the new key when `SaveConfig` runs at load.

</details>


<details>
<summary>Solution 3</summary>

*Fragment, not a complete file:*

```csharp
int length = Math.Min(text.Length, Math.Max(config.MaxLength, 0));
string shown = text.Substring(0, length);
player.ChatMessage(shown);
```
`Math.Min` and `Math.Max` keep the length between zero and the text length, so `Substring` cannot receive an out-of-range value. `Math` lives in the `System` namespace, which the file already imports.

</details>


<details>
<summary>Solution 4</summary>

Code header: a line containing exactly `// Requires: Economics` if the plugin cannot work without it. If the other plugin is optional, do not use `Requires`; use a `[PluginReference]` field named `Economics` and check for `null` before each call, as the earlier lesson on plugin references describes. README: list Economics under Requirements (or Optional integrations), with the minimum version you tested. If it is required and missing, Oxide should refuse to start your plugin and tell the owner why.

</details>


<details>
<summary>Solution 5</summary>

Typical gaps: which Rust and framework versions it supports; how to grant the permission; where the config file is on Carbon; what data it saves; whether it contacts the internet; where to report bugs; the licence; whether it is official. Any five of these are correct answers.

</details>


## Knowledge check

**Question:** Which line declares that your plugin needs another plugin in order to start (Oxide)?

- `[Requires("Economics")]`
- `// Requires: Economics` on a line of its own
- `using Economics;`
- `// Needs: Economics`

<details>
<summary>Show the answer</summary>

**Answer:** `// Requires: Economics` on a line of its own

Oxide's loader scans the source for a comment line in the form `// Requires: PluginName`, and the plugin refuses to start if that plugin is not present.

</details>


**Question:** Which should you keep out of a release download?

- The README
- The changelog
- `Assembly-CSharp.dll` copied from your server
- The licence file

<details>
<summary>Show the answer</summary>

**Answer:** `Assembly-CSharp.dll` copied from your server

Game assemblies belong to Facepunch, and the modding guidelines allow you to distribute your own mod but not the game or other Facepunch property.

</details>


**Question:** Where does Carbon write plugin configuration files, compared with Oxide?

- Both use `config`
- Oxide uses `oxide/config` and Carbon uses `carbon/configs`
- Both use `data`
- Carbon does not write configuration files

<details>
<summary>Show the answer</summary>

**Answer:** Oxide uses `oxide/config` and Carbon uses `carbon/configs`

Carbon's folder is named `configs`, and its docs note this difference when porting from Oxide.

</details>


**Question:** What does uMod's approval guide say about documentation?

- No documentation is needed if the code is clear
- Documentation must cover features, permissions and commands
- Documentation must be in a separate PDF
- Only commands need to be documented

<details>
<summary>Show the answer</summary>

**Answer:** Documentation must cover features, permissions and commands

The approval guide asks for documentation of all three, and for dependencies to be declared on the plugin page.

</details>


## Further reading

- [uMod approval guide](https://umod.org/guides/development/approval-guide): the documentation, dependency, configuration and Lang API rules for submissions.
- [Oxide plugin guidelines](https://docs.oxidemod.com/guides/developers/plugin-guidelines): naming, permissions, input validation and the request for a `CHANGELOG.md`.
- [Oxide best practices](https://docs.oxidemod.com/guides/developers/best-practices): source control and `.gitignore` advice, including `*.dll`.
- [Oxide attributes](https://docs.oxidemod.com/guides/developers/attributes): `Info`, `Description` and `// Requires:` as Oxide documents them.
- [Keep a Changelog 1.1.0](https://keepachangelog.com/en/1.1.0/): the changelog layout to ship with every release.


---

← [L097 Licensing and intellectual property](Academy-L097-Licensing-and-intellectual-property) | [L099 Publishing free and commercial plugins](Academy-L099-Publishing-free-and-commercial-plugins) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
