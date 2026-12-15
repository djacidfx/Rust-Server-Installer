[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L055 Default configuration generation

| | |
| --- | --- |
| Module | 7 · Configuration and data storage |
| Level | Intermediate |
| Time | About 35 minutes |
| Framework | Oxide |

**What you will learn**

- Describe what Oxide does when a plugin's configuration file does not exist yet
- Override LoadDefaultConfig to build a complete default settings object
- Build list defaults in code with a small helper instead of long initialisers
- Regenerate defaults on purpose, with a permission check and a log line

**Before you start**

- [L054 Configuration classes](Academy-L054-Configuration-classes)
- [L037 Plugin and server lifecycle](Academy-L037-Plugin-and-server-lifecycle)
- [L045 Permission registration](Academy-L045-Permission-registration)


## In plain English

Imagine you install a plugin and nothing in its folder tells you what you may change. You would have to read the source code, or guess. Good plugins avoid this: the first time they load, they **write their own settings file**, already filled with sensible values, so the administrator can open it, see every option, and change what they want.

This is called **default configuration generation**. "Default" means "the value used when nobody has chosen another one". "Generation" means that the plugin creates the file by itself. The plugin does it in a method named `LoadDefaultConfig()`. Oxide calls that method when it looks for the plugin's config file and does not find one.

Why does this matter for you as a plugin author?

- **The file documents itself.** The keys you chose in [Configuration classes](Academy-L054-Configuration-classes) become the administrator's menu of options.
- **The plugin works out of the box.** A server owner who never opens the file still gets a plugin that behaves reasonably.
- **There is a way back.** If the owner damages the file, deleting it makes the plugin write a fresh one on the next load.

You will also learn the part that is easy to get wrong: what must **not** happen. A plugin must never wipe an existing settings file just because it wants defaults. Generation is for a file that does not exist, or for a deliberate reset that an administrator asked for and that leaves a record.

## Compatibility and framework notes

This lesson targets **Oxide-style plugins**, which Carbon also loads.

Confirmed from Oxide's source (`Plugin.cs`): `LoadConfig()` opens `oxide/config/<PluginName>.json`. If that file does not exist, it calls `LoadDefaultConfig()` and then `SaveConfig()`; otherwise it calls `Config.Load()`. `LoadDefaultConfig()` and `SaveConfig()` are `protected virtual` methods, which means a plugin may replace them with `protected override`. The default `LoadDefaultConfig()` calls a hook of the same name. `Config` is a `DynamicConfigFile`.

Carbon: the config files go in `carbon/configs` (Oxide's folder is called `config`, without the s). Carbon's repository lists a community hook named `LoadDefaultConfig` and its own `DynamicConfigFile`, so the pattern is expected to be the same.

> **Unverified:** Carbon's own plugin-configuration documentation was not found among the sources used for this course. That Carbon calls `LoadDefaultConfig()` and `SaveConfig()` in the order described for Oxide is an expectation, not a confirmed fact. Test on a Carbon development server.

> **Unverified:** Game members such as `BasePlayer`, `player.displayName`, `player.UserIDString` and `player.ChatMessage(...)` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

> **Unverified:** Whether Oxide's file watcher reloads a plugin when the plugin itself writes its own config file is not covered by the sources used for this course. If you see a plugin reload itself right after saving, that is the likely reason.

> **Note:** Every example is source-reviewed only: not compiled, not executed, not runtime-qualified.

## Step by step

1. Start from the configuration class of the previous lesson. Every field already has a default, so `new Configuration()` is a complete default settings object.
2. Override `LoadDefaultConfig()` so that it creates that object and stores it in the plugin's `config` field. Keep it short and free of side effects: no messages to players, no file reads.
3. Override `SaveConfig()` so that it writes `config` with `Config.WriteObject(config)`.
4. Override `LoadConfig()`: call `base.LoadConfig()` first, then read the typed object with `Config.ReadObject<Configuration>()`.
5. For list defaults, build them in a helper method such as `CreateDefaults()` and call that from `LoadDefaultConfig()`. This keeps the class tidy when the default list is long.
6. Register a permission in `Init()`, and write the optional reset command so an administrator can regenerate defaults without deleting files by hand.
7. Save the file as `DefaultConfigDemo.cs` in `oxide/plugins` (Oxide) or `carbon/plugins` (Carbon).
8. Delete any old `DefaultConfigDemo.json` from the config folder so you can watch the first-load behaviour. On Windows (PowerShell), from the server folder:

```powershell
Remove-Item .\oxide\config\DefaultConfigDemo.json -ErrorAction SilentlyContinue
```

On Ubuntu (bash), from the server folder:

```bash
rm -f oxide/config/DefaultConfigDemo.json
```

Carbon servers use `carbon/configs` instead of `oxide/config`.

9. Load the plugin (it loads on its own when the file is saved; otherwise `oxide.reload DefaultConfigDemo` or `c.reload DefaultConfigDemo`) and open the new file.
10. Grant yourself the reset permission so you can try the command. On Oxide: `oxide.grant user <your name or id> defaultconfigdemo.reset`. On Carbon: `c.grant user <your name or id> defaultconfigdemo.reset`.

## Complete example

A "server information" plugin. It builds its default settings in a helper method, shows them with `/serverinfo`, and lets an authorised administrator regenerate the defaults with `/resetserverinfo`.

**DefaultConfigDemo.cs** (complete file)

```csharp
using System.Collections.Generic;
using Newtonsoft.Json;

namespace Oxide.Plugins
{
    [Info("DefaultConfigDemo", "WildCat Studio", "1.0.0")]
    [Description("Creates its own settings file on first load and can reset it on request.")]
    public class DefaultConfigDemo : RustPlugin
    {
        private const string ResetPermission = "defaultconfigdemo.reset";
        private const int MaxLinesShown = 10;

        private Configuration config;

        private class Configuration
        {
            [JsonProperty("Server name shown in the header")]
            public string ServerName = "My Rust Server";

            [JsonProperty("Information lines", ObjectCreationHandling = ObjectCreationHandling.Replace)]
            public List<string> InformationLines = new List<string>();

            [JsonProperty("Show header")]
            public bool ShowHeader = true;
        }

        private static Configuration CreateDefaults()
        {
            Configuration defaults = new Configuration();
            defaults.InformationLines.Add("Wipe is on the first Thursday of the month.");
            defaults.InformationLines.Add("Be respectful to other players.");
            defaults.InformationLines.Add("Ask an admin if you need help.");
            return defaults;
        }

        private void Init()
        {
            permission.RegisterPermission(ResetPermission, this);
        }

        protected override void LoadDefaultConfig()
        {
            config = CreateDefaults();
        }

        protected override void LoadConfig()
        {
            base.LoadConfig();
            config = Config.ReadObject<Configuration>();
            if (config == null)
            {
                LoadDefaultConfig();
            }
        }

        protected override void SaveConfig()
        {
            Config.WriteObject(config);
        }

        [ChatCommand("serverinfo")]
        private void ServerInfoCommand(BasePlayer player, string command, string[] args)
        {
            if (config.ShowHeader)
            {
                player.ChatMessage(config.ServerName);
            }

            int shown = 0;
            foreach (string line in config.InformationLines)
            {
                if (shown >= MaxLinesShown)
                {
                    break;
                }
                player.ChatMessage(line);
                shown++;
            }
        }

        [ChatCommand("resetserverinfo")]
        private void ResetCommand(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, ResetPermission))
            {
                player.ChatMessage("You do not have permission to do that.");
                return;
            }

            LoadDefaultConfig();
            SaveConfig();

            Puts("Settings were reset to defaults by " + player.displayName + " (" + player.UserIDString + ").");
            player.ChatMessage("Settings were reset to the defaults.");
        }
    }
}
```

## How the code works

- **Constants.** `private const string ResetPermission` holds the permission name once, so the registration and the check can never disagree. The name starts with the lower-case plugin name and a dot, as the convention requires (Oxide only logs a warning if the prefix is missing, but the convention is worth following). `MaxLinesShown` is a fixed upper limit, explained under Security.
- **`Configuration`** has three settings. The list starts empty, because the real defaults come from `CreateDefaults()`.
- **`CreateDefaults()`** is a `static` method: it belongs to the class rather than to a particular loaded plugin and needs no plugin state. It builds a new `Configuration` and adds three lines to the list. Putting this in a method rather than in the field initialiser makes it easy to read and change.
- **`Init()`** is the plugin's start-up method. Here it registers the permission with `permission.RegisterPermission(name, this)`, where `this` means "this plugin".
- **`LoadDefaultConfig()`** assigns `config = CreateDefaults();`. That is all. Oxide calls it, then calls `SaveConfig()`, so the object becomes a file.
- **`LoadConfig()`** calls `base.LoadConfig()` first (so the first-load behaviour above happens) and then reads the typed object. If the file contained the JSON word `null` or was empty, `ReadObject` can return nothing, so the code falls back to defaults rather than carrying on with an empty field.
- **`SaveConfig()`** writes the current object to the file.
- **`[ChatCommand("serverinfo")]`** registers a chat command (typed as `/serverinfo`). The method receives the player who typed it, the command name and the words after the command. The handler sends the header if enabled and then up to ten lines, using `player.ChatMessage(...)`.
- **`[ChatCommand("resetserverinfo")]`** is the reset command. It checks `permission.UserHasPermission(player.UserIDString, ResetPermission)` before doing anything, and stops with a message if the player is not allowed. It then calls `LoadDefaultConfig()` and `SaveConfig()` and writes a line with `Puts` naming who did it. That line is the record that keeps the reset from being silent.

## Expected behavior

If the plugin loads and no `DefaultConfigDemo.json` existed, you should see that file appear in `oxide/config` (or `carbon/configs`) with the three keys, the server name, three information lines and the header switch set to `true`.

- Typing `/serverinfo` in chat as any player should show the server name and the three lines.
- If you edit a line in the file and reload the plugin (`oxide.reload DefaultConfigDemo` / `c.reload DefaultConfigDemo`), `/serverinfo` should show your new text.
- If you delete the file and reload, a fresh file with the defaults should appear.
- `/resetserverinfo` as a player without the permission should answer "You do not have permission to do that." and change nothing. With the permission, it should restore the defaults and the console should show a line naming you.

## Common mistakes

- **Forgetting `SaveConfig()` override or its call.** If `LoadDefaultConfig()` runs but nothing writes the object, there is no file. Oxide's `LoadConfig` calls `SaveConfig()` itself on first load, so the override must write `config`.
- **Doing too much in `LoadDefaultConfig()`.** Sending messages, reading other files or looking up players there is a mistake: it can run before the server is ready.
- **Leaving `config` empty.** If your `LoadConfig` override never assigns `config` when `ReadObject` fails, the next hook throws a `NullReferenceException`. Keep the fallback.
- **Defaults in two places.** A default in the class and a different default in `CreateDefaults()` confuse administrators. Pick one place per setting.
- **Appended list defaults.** A list without `ObjectCreationHandling.Replace` may gain duplicates on every load.
- **Wrong permission name.** `ServerInfoReset` or `reset` without the plugin-name prefix works but logs a warning on Oxide and is harder to find in `oxide.show perms`.
- **Not granting the permission.** The reset command appears broken, but it is working: it says "You do not have permission". Grant it with `oxide.grant` / `c.grant`.
- **Editing the file while a different copy is open.** Some editors keep an old copy and overwrite your changes. Close and reopen the file after the plugin regenerates it.

## Troubleshooting

| Symptom | Likely cause | What to do |
| --- | --- | --- |
| No config file is created | The plugin did not compile or load | Read the console for a compile error; check the file name equals the class name |
| The file exists but has the wrong keys | An old file from an earlier version of the plugin | Delete it, or use the reset command, and reload |
| New options added in an update are not in the file | The old file is read as it is; missing keys keep their default values in memory | Delete the file to regenerate, or see [Configuration and data migrations](Academy-L061-Configuration-and-data-migrations) |
| `/resetserverinfo` always refuses | Permission not granted, or granted to a different name | Run `oxide.show perms` / `c.show perms` and grant `defaultconfigdemo.reset` |
| The plugin reloads itself after the reset | The server's file watcher noticed the saved file | Expected possibility; see the Unverified note above |
| Console warns about a missing plugin name prefix | The permission name does not start with `defaultconfigdemo.` | Rename the permission |

## Security considerations

A reset command is powerful: it replaces settings that someone may have tuned for hours. If any player could run it, a griefer could wipe your configuration. The naive version forgets to ask who is calling:

*Fragment, not a complete file:*

```csharp
// Naive: anyone who types /resetserverinfo resets the settings.
[ChatCommand("resetserverinfo")]
private void ResetCommand(BasePlayer player, string command, string[] args)
{
    LoadDefaultConfig();
    SaveConfig();
}
```

This is unsafe because chat commands are available to **every connected player**, not only to administrators. Hiding a command's name does not protect it, since players can type any command they like. The safer version, used in the complete example, checks `permission.UserHasPermission(...)` first, refuses politely, and **writes a log line with the caller's name and ID** so there is always a record of who reset what.

Other points:

- **Generation is not a licence to overwrite.** Only write defaults when the file is missing, or when an authorised person asked. Never write defaults over a file that exists but could not be read; that destroys the administrator's work. [Malformed configuration recovery](Academy-L058-Malformed-configuration-recovery) shows the safe way: back up first.
- **Do not generate secrets as defaults.** A default Discord webhook address, API key or password should be an empty string, never a real-looking value. A copy-pasted default can end up in public files.
- **Limit what the file can make the plugin do.** The example caps output at ten lines with `MaxLinesShown`, so a file holding thousands of lines cannot flood players' chat. Validation of values in general is the topic of [Configuration validation](Academy-L057-Configuration-validation).
- **Keep the default file free of private data.** Do not put your own name, server address or file paths into defaults you publish.

## Performance considerations

Default generation happens once at load, so its own cost is negligible. Consider these details:

- **Do not write defaults repeatedly.** Calling `SaveConfig()` inside a hook, such as every time a player connects, writes the file again and again from the main thread. Save when something actually changed.
- **Large defaults.** A default list of thousands of entries takes time to build and write; keep config for settings, and use data files for large content (see [Persistent player data](Academy-L059-Persistent-player-data)).
- **Static helper.** `CreateDefaults()` does not hold state, so calling it from the reset command allocates one new object and the old one is released. That is fine for a command that runs rarely.
- **Chat output.** `player.ChatMessage` per line is cheap for ten lines. If you grow the list into a long text, send one combined message rather than hundreds.
- **Reload churn.** If saving the config triggers a reload of the plugin (see the Unverified note), a plugin that saves inside `LoadConfig` could reload in a loop. Save during load only when a file is created or fixed.

## Practice exercises

1. **Trace the first load.** Write the order in which these happen the first time the plugin loads with no file: `base.LoadConfig()`, `LoadDefaultConfig()`, `SaveConfig()`, `ReadObject`.
2. **Add a default.** Add a setting `Maximum lines shown` with default `10`, replace the constant `MaxLinesShown` with it, and note what you must do about its range (see the next lesson).
3. **Log the reset better.** Change the reset command so that it also tells the player how many information lines the defaults contain.
4. **Reset on the console.** Describe in words why a reset available only from the server console would need no permission check, and what you would still log.
5. **Design review.** A friend's plugin writes a default webhook URL pointing at their own Discord channel. List two things that can go wrong, and fix it.

## Exercise solutions

<details>
<summary>Solution 1</summary>

With no file: `base.LoadConfig()` starts; it finds no file, so it calls `LoadDefaultConfig()` (which creates the object), then `SaveConfig()` (which writes it); then it loads the file. When `base.LoadConfig()` returns, your override calls `Config.ReadObject<Configuration>()` and gets the object back from the file just written. So the order is: `base.LoadConfig()` begins, `LoadDefaultConfig()`, `SaveConfig()`, `base.LoadConfig()` ends, `ReadObject`.

</details>


<details>
<summary>Solution 2</summary>

Add `[JsonProperty("Maximum lines shown")] public int MaxLinesShown = 10;` inside `Configuration`, remove the constant, and loop with `shown >= config.MaxLinesShown`. The range matters: a value of `-5` shows nothing and `1000000` removes the protection against flooding chat, so clamp it to a sensible range such as 1 to 20 in the validation step.

</details>


<details>
<summary>Solution 3</summary>

After `SaveConfig();` add a line such as:

*Fragment, not a complete file:*

```csharp
player.ChatMessage("Defaults restored: " + config.InformationLines.Count + " information lines.");
```

</details>


<details>
<summary>Solution 4</summary>

The server console is controlled by whoever has access to the machine or the remote console, who is already trusted to change files, so a permission check adds little. The plugin should still log that a reset happened and when, so the history is complete.

</details>


<details>
<summary>Solution 5</summary>

Two problems: anyone who installs the plugin without reading will post messages into the author's channel (and the webhook address is a secret, since anyone holding it can post), and the real address is now public and cannot be made private again. The fix is to use an empty string as the default, and check at use time that the value is set before sending anything.

</details>


## Knowledge check

**Question:** When does Oxide call `LoadDefaultConfig()`?

- Every time a player joins
- When the plugin's configuration file does not exist
- Every time the file is saved
- Only when an administrator types a command

<details>
<summary>Show the answer</summary>

**Answer:** When the plugin's configuration file does not exist

Oxide's `LoadConfig` calls it, followed by `SaveConfig()`, when the config file is missing.

</details>


**Question:** What should an override of `LoadDefaultConfig()` do?

- Send a message to all players
- Delete the old file
- Create the default settings object and store it in the plugin's config field
- Reload every plugin

<details>
<summary>Show the answer</summary>

**Answer:** Create the default settings object and store it in the plugin's config field

Its job is to build defaults; the writing is done by `SaveConfig()`.

</details>


**Question:** Why must the reset command check a permission?

- Because chat commands are slow
- Because every connected player can type any chat command
- Because permissions make the file smaller
- Because Oxide requires it for all commands

<details>
<summary>Show the answer</summary>

**Answer:** Because every connected player can type any chat command

Without a check, any player could wipe the settings; the log line records who did it.

</details>


**Question:** What is the safest default for a Discord webhook address in a published plugin?

- The author's own webhook address
- A random-looking fake address
- An empty string, with a check that it is set before use
- The server's IP address

<details>
<summary>Show the answer</summary>

**Answer:** An empty string, with a check that it is set before use

A webhook address is a secret credential and must not be shipped inside a default file.

</details>


**Question:** A player deletes the config file while the server is running. What is the safest way to get a fresh one?

- Restart the computer
- Reload the plugin so that the missing file triggers default generation
- Edit the plugin source
- Ask each player to rejoin

<details>
<summary>Show the answer</summary>

**Answer:** Reload the plugin so that the missing file triggers default generation

A missing file makes `LoadConfig` call `LoadDefaultConfig()` and `SaveConfig()` again on the next load.

</details>


## Further reading

- [Oxide Plugin.cs source](https://github.com/OxideMod/Oxide.Core/blob/develop/src/Plugins/Plugin.cs): the `LoadConfig`, `LoadDefaultConfig` and `SaveConfig` methods and their order.
- [Oxide data storage guide](https://docs.oxidemod.com/guides/developers/data-storage): the official page on config and data file locations and `JsonProperty` usage.
- [Oxide DynamicConfigFile source](https://github.com/OxideMod/Oxide.Core/blob/develop/src/Configuration/DynamicConfigFile.cs): what `Config.WriteObject` and `Config.ReadObject` do.
- [Oxide plugin lifecycle guide](https://docs.oxidemod.com/guides/developers/plugin-lifecycle): the order of loading, `Init`, `Loaded` and `OnServerInitialized`, plus the file watcher.
- [Oxide owner guide: install plugins](https://docs.oxidemod.com/guides/owners/install-plugins): where plugins and their config files go for server owners.


---

← [L054 Configuration classes](Academy-L054-Configuration-classes) | [L056 Reading and saving settings](Academy-L056-Reading-and-saving-settings) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
