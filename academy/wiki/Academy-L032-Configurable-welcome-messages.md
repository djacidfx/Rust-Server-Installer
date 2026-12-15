[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L032 Configurable welcome messages

| | |
| --- | --- |
| Module | 4 · Your first plugins |
| Level | Beginner |
| Time | About 45 minutes |
| Framework | Oxide |

**What you will learn**

- Describe what a configuration file is and where Oxide and Carbon store it
- Write a configuration class and override LoadDefaultConfig, LoadConfig and SaveConfig
- Use the OnPlayerConnected hook with a short timer to send a welcome message
- Validate configuration values and fall back to defaults when the file is damaged

**Before you start**

- [L028 First chat command](Academy-L028-First-chat-command)
- [L030 Individual player messages](Academy-L030-Individual-player-messages)
- [L016 Classes, objects and inheritance](Academy-L016-Classes-objects-and-inheritance)
- [L017 Null values and exception handling](Academy-L017-Null-values-and-exception-handling)


## In plain English

Until now every sentence your plugin says was typed into the C# file. To change it, an administrator must edit code and reload. A **configuration file** moves such choices out of the code and into a separate text file the owner can edit without touching C#. For Oxide, that file is written in **JSON**, a plain-text format made of names and values, for example `"Enabled": true`.

The plugin creates the file by itself the first time it loads, filled with sensible defaults. The owner changes a value, reloads the plugin with a console command, and the new text is used.

In this lesson the changeable text is a welcome message. When a player connects, the plugin waits a few seconds and sends them a line such as `Welcome to My Rust Server, Alex!`. The words, the server name and the delay all come from the file. Along the way you meet:

- a **configuration class**: a C# class whose fields match the names in the JSON file,
- **placeholders**: small markers like `{player}` inside the message that the plugin replaces with real values,
- the **hook** `OnPlayerConnected`: a method the server calls when a player has joined,
- a **timer** used once, to wait a few seconds before speaking.

This lesson builds [project P03, Welcome messages](Academy-P03-Welcome-messages). Configuration is studied in depth in [lesson L054](Academy-L054-Configuration-classes) and the lessons after it.

## Compatibility and framework notes

This lesson targets **Oxide-style plugins** (`RustPlugin`). The same file is expected to load on **Carbon**, which provides Oxide-compatible `Config`, `LoadDefaultConfig`, `timer` and the `OnPlayerConnected` hook, with one important difference in location.

| Item | Oxide | Carbon |
| --- | --- | --- |
| Configuration file | `oxide/config/WelcomeMessages.json` | `carbon/configs/WelcomeMessages.json` |
| Reload after editing | `oxide.reload WelcomeMessages` | `c.reload WelcomeMessages` |

The sources confirm the Oxide side: `LoadDefaultConfig` and `SaveConfig` are overridable, `Config` is a `DynamicConfigFile`, the official tutorial reads and writes a typed class with `Config.ReadObject<Configuration>()` and `Config.WriteObject(...)`, and a load exception is caught and reported by Oxide. On Carbon, the sources show a community hook named `LoadDefaultConfig` and the `DynamicConfigFile` class, but Carbon's own documentation pages for plugin configuration were not found. So the Carbon behaviour of this exact pattern is **inferred**, not confirmed.

`OnPlayerConnected(BasePlayer player)` is documented by Oxide, with the warning from the sources that the player may still be loading when the hook fires. This is why the plugin waits before speaking.

> **Unverified:** Everything here is source-reviewed only: not compiled, not executed, not runtime-qualified. Game members such as `BasePlayer`, `player.displayName`, `player.IsConnected` and `player.ChatMessage(...)` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

> **Unverified:** Carbon's handling of `LoadDefaultConfig`, `Config` and the `Newtonsoft.Json` attributes in plugin configuration was inferred from the shared Oxide class names, not read in a Carbon page.

## Step by step

### 1. Design the configuration

Write down what an owner may want to change. We choose four settings: whether the welcome is enabled, the message text, the server name, and how many seconds to wait after the player joins.

### 2. Create the file

Create `WelcomeMessages.cs`. The class will be `WelcomeMessages`, and the file name must match.

### 3. Copy the complete example

Type it from the next section. The structure has four parts: the configuration class, the configuration methods, the hook and a helper.

### 4. Copy to the plugins folder

Windows (PowerShell):

```powershell
Copy-Item .\WelcomeMessages.cs "C:\RustServer\oxide\plugins\WelcomeMessages.cs"
```

Ubuntu (bash):

```bash
cp ./WelcomeMessages.cs /home/rust/server/oxide/plugins/WelcomeMessages.cs
```

Carbon users copy to `carbon/plugins`.

### 5. Find the generated configuration file

After the plugin loads, open `oxide/config` (Carbon: `carbon/configs`). You should find `WelcomeMessages.json`. Open it in an editor. It looks like this:

```json
{
  "Enabled": true,
  "Welcome message": "Welcome to {server}, {player}!",
  "Server name": "My Rust Server",
  "Seconds to wait after joining": 5.0
}
```

The names in quotes come from the C# attributes in the example. The value after each colon is the default.

### 6. Edit the file and reload

Change `"Server name"` to your own server's name. Save the JSON file. Then reload the plugin:

```text
oxide.reload WelcomeMessages
```

Carbon: `c.reload WelcomeMessages`. The Oxide docs describe a watcher for the config folder as well, but the explicit reload makes the moment clear.

### 7. Join the server

Disconnect and reconnect. A few seconds after you arrive, the welcome line should appear in your chat with your name and the server name filled in.

### 8. Break the file on purpose

Remove a comma or a quote in the JSON so it becomes invalid, then reload. A good plugin reports the problem in the console and uses defaults instead of stopping. Oxide's own loading code may also print an error about the file; that is expected, and the example's warning follows it. Fix the file afterwards, or delete it to get a fresh copy.

## Complete example

**WelcomeMessages.cs** (complete file)

```csharp
using System;
using Newtonsoft.Json;

namespace Oxide.Plugins
{
    [Info("Welcome Messages", "YourName", "1.0.0")]
    [Description("Greets players when they join, using text from a configuration file.")]
    public class WelcomeMessages : RustPlugin
    {
        private Configuration config;

        // The shape of the JSON file.
        private class Configuration
        {
            [JsonProperty("Enabled")]
            public bool Enabled = true;

            [JsonProperty("Welcome message")]
            public string WelcomeMessage = "Welcome to {server}, {player}!";

            [JsonProperty("Server name")]
            public string ServerName = "My Rust Server";

            [JsonProperty("Seconds to wait after joining")]
            public float DelaySeconds = 5f;
        }

        // Called by Oxide when no configuration file exists yet.
        protected override void LoadDefaultConfig()
        {
            config = new Configuration();
            PrintWarning("Creating a new configuration file with default values.");
        }

        // Reads the file, and recovers if it is damaged.
        protected override void LoadConfig()
        {
            base.LoadConfig();

            try
            {
                config = Config.ReadObject<Configuration>();
                if (config == null)
                {
                    throw new Exception("the file was empty");
                }
            }
            catch (Exception ex)
            {
                PrintWarning("Could not read the configuration (" + ex.GetType().Name + "). Using defaults.");
                PrintWarning("To fix it: check the plugin configuration file with a JSON validator (look for a missing comma, quote or bracket), then reload the plugin.");
                LoadDefaultConfig();
                SaveConfig();
            }

            Validate();
        }

        protected override void SaveConfig()
        {
            Config.WriteObject(config, true);
        }

        // Fixes values that would cause trouble, and writes the fix back.
        private void Validate()
        {
            bool changed = false;

            if (string.IsNullOrEmpty(config.WelcomeMessage))
            {
                config.WelcomeMessage = "Welcome to {server}, {player}!";
                changed = true;
            }

            if (string.IsNullOrEmpty(config.ServerName))
            {
                config.ServerName = "My Rust Server";
                changed = true;
            }

            if (config.DelaySeconds < 0f || config.DelaySeconds > 60f)
            {
                config.DelaySeconds = 5f;
                changed = true;
            }

            if (changed)
            {
                PrintWarning("Some configuration values were invalid and have been reset.");
                SaveConfig();
            }
        }

        // The server calls this when a player has connected.
        private void OnPlayerConnected(BasePlayer player)
        {
            if (config == null || !config.Enabled || player == null)
            {
                return;
            }

            // The player may still be loading, so wait before speaking.
            timer.Once(config.DelaySeconds, () =>
            {
                if (player != null && player.IsConnected)
                {
                    player.ChatMessage(BuildMessage(player));
                }
            });
        }

        // Replaces the placeholders with real values.
        private string BuildMessage(BasePlayer player)
        {
            string safeName = player.displayName.Replace("<", string.Empty).Replace(">", string.Empty);

            return config.WelcomeMessage
                .Replace("{player}", safeName)
                .Replace("{server}", config.ServerName);
        }
    }
}
```

## How the code works

`using System;` is for `Exception`. `using Newtonsoft.Json;` brings in the JSON library that Oxide itself uses; it supplies `JsonProperty`.

`private Configuration config;` is a field that holds the current settings in memory.

`private class Configuration` is a **nested class**: a class declared inside another class. It lists each setting as a field with a default value after the `=` sign. The `[JsonProperty("...")]` attribute names the entry in the JSON file, so the owner sees `"Welcome message"` and not a code-style name. If you leave the attribute out, the C# field name is used.

`protected override void LoadDefaultConfig()` replaces the base class's method of the same name. `override` means "use my version instead". Oxide calls it when no file exists. Our version just creates a new `Configuration` with the default values. After it returns, Oxide's own code calls `SaveConfig()` and so writes the file. The Oxide source also tells us that `HasConfig` becomes true because we define this method, which is how Oxide knows this plugin has a configuration.

`LoadConfig()` is also overridden. `base.LoadConfig()` first runs Oxide's own loading (create the file if missing, then read it). Then we read the file into our typed class with `Config.ReadObject<Configuration>()`. `Config` is the plugin's configuration file object. We wrap it in `try` and `catch` because malformed JSON raises an error; the Oxide source shows `ReadObject` has no protection of its own. If anything goes wrong, we log a warning, call `LoadDefaultConfig()` and `SaveConfig()` to restore defaults, and carry on. The last line calls `Validate()`.

`SaveConfig()` writes the in-memory settings back with `Config.WriteObject(config, true)`. The second argument `true` asks for the write to happen at once.

`Validate()` checks each setting: an empty message or server name is replaced by the default, and a delay outside 0 to 60 seconds is reset to 5. If anything changed, we warn the administrator and save the corrected file. This protects the plugin from mistakes made while editing JSON.

`OnPlayerConnected(BasePlayer player)` is the hook. The server calls it by name. The first line exits if the settings are missing, the feature is switched off, or the player is `null`.

`timer.Once(config.DelaySeconds, () => { ... });` schedules the code in braces to run once after that many seconds. The `() => { ... }` part is a **lambda**: a small unnamed method written in place. Inside it we check again that the player is still there and connected, because several seconds have passed.

`BuildMessage` builds the final text. It removes angle brackets from the player's display name (a player can choose any name, including formatting tags), then replaces the two placeholders in the owner's text with `Replace`. `Replace("{player}", safeName)` swaps every occurrence of the marker with the value.

## Expected behavior

If the plugin loads for the first time, you should see a warning that a new configuration file is being created and the file `WelcomeMessages.json` should appear in `oxide/config` (Carbon: `carbon/configs`), containing the four settings shown in step 5.

When a player connects, you should see the welcome line in their chat after about the configured delay, such as `Welcome to My Rust Server, Alex!`. With `"Enabled": false` you should see nothing. After you break the JSON and reload, you should see a warning that the configuration could not be read, and the defaults should be used; the file is then rewritten with defaults.

## Common mistakes

- **Reading the configuration in `Init`.** The sources say config and language files load in the background and should be read in `Loaded()` or later. Here we read it through `LoadConfig`, which Oxide calls in the right place, so the plugin does not read it by hand in `Init`.
- **Changing the file but not reloading.** The plugin keeps the old values in memory. Reload after each edit.
- **Invalid JSON.** A missing comma, a trailing comma, single quotes or comments will break the file. Use an editor that checks JSON.
- **Different names in the file and the class.** If the JSON says `"Server Name"` but the attribute says `"Server name"`, the value is ignored and the default stays. Names must match exactly.
- **Forgetting `override`.** Without `override` your `LoadDefaultConfig` hides the base one and Oxide never calls it.
- **Not checking the player again inside the timer.** After 5 seconds the player may be gone.
- **Calling `ChatMessage` immediately.** Right at connection the player may be loading and may not see the line.

## Troubleshooting

**No configuration file appears.** Check that `LoadDefaultConfig` is spelled correctly and has `override`. Check the console for errors; a compile error means the plugin never loaded.

**The welcome appears as `Welcome to {server}, {player}!` with the braces.** The placeholder text in the file differs from the one in code, for example `{Player}` with a capital. `Replace` is exact.

**Defaults keep returning.** The JSON is damaged or has wrong names, so the plugin resets it. Delete the file, reload to get a fresh copy, and edit that copy carefully.

**The message arrives before the player sees the game.** Increase `"Seconds to wait after joining"`.

**An old name stays in the file.** If you rename a setting in code, the old line stays in the file unused until you delete it.

**On Carbon the file is somewhere else.** Carbon uses `carbon/configs`. If you migrated from Oxide, remember that its `config` folder became `configs`.

## Security considerations

A configuration file is input to your plugin, even if only the owner edits it. And the plugin also inserts *player data* into text. Both need care.

**Naive version.**

*Fragment, not a complete file:*

```csharp
string message = config.WelcomeMessage.Replace("{player}", player.displayName);
player.ChatMessage(message);
// ... and an unchecked delay:
timer.Once(config.DelaySeconds, () => player.ChatMessage(message));
```

**Why it is unsafe.** A player chooses their own display name, so they can pick one that contains formatting tags and make the line look like something else, such as a fake staff notice. A delay of `-1` or a very large value from a mistyped file can behave unexpectedly. If the plugin crashes on an empty message, one edited line disables the feature. And if the callback does not re-check the player, a player who left after 5 seconds can still be messaged, causing errors.

**Safer version** (the example): strip the angle brackets from the name; validate and clamp every number and every text; recover from a damaged file instead of failing; and re-check the player in the callback.

Do not put secrets, such as web hook addresses, passwords or tokens, in this file unless you must; the file sits in a normal folder that administrators and backup tools can read. If a later plugin needs one, keep that file out of version control and explain this in the plugin's notes.

> **Security:** Treat configuration as untrusted until validated, and treat player names as untrusted always.

## Performance considerations

`OnPlayerConnected` fires once per join, so the work is small. The timer holds a reference to the player until it fires; with a 5-second delay that is harmless, but a delay of many minutes on a server with many joins would keep many small timers alive. The validation clamps the delay to 60 seconds for this reason. The `timer` object belongs to the plugin; whether pending timers are cancelled when the plugin unloads is not confirmed for Carbon in the sources used here, which is one more reason to keep delays short and to re-check the player (and `config`) inside the callback.

Configuration is read when the plugin loads, not on each join. Keep it that way. Reading a file in a hook that fires often would add disk work on the main thread.

Building the message does a couple of text replacements; that is trivial per join. If you had many placeholders, you could build the text with a `StringBuilder`.

## Practice exercises

1. Add a new setting `"Also log joins to the console"` (a `bool`, default `false`) and write a `Puts` line when it is `true`.
2. Change the default welcome text to mention the `/rules` command, then delete the config file, reload, and confirm the new default appears.
3. Add a placeholder `{players}` that shows how many players are online, by counting `BasePlayer.activePlayerList` with a loop, and use it in the message.
4. Add validation that cuts the welcome message to 200 characters.
5. Break the JSON in three different ways (missing quote, trailing comma, wrong value type such as text for `Enabled`) and note what the plugin logs each time.

## Exercise solutions

<details>
<summary>Solution 1</summary>

Add to `Configuration`:

*Fragment, not a complete file:*

```csharp
[JsonProperty("Also log joins to the console")]
public bool LogJoins = false;
```

In the delayed callback (or at the top of `OnPlayerConnected`) add `if (config.LogJoins) { Puts("Player joined: " + player.displayName); }`. Delete the old JSON file and reload to see the new line appear in the file. Existing files without the setting simply use the default.

</details>


<details>
<summary>Solution 2</summary>

Change the default text in the field initialiser and also the text used in `Validate`. Delete `WelcomeMessages.json`, run `oxide.reload WelcomeMessages` and open the new file. If you do not delete the old file, it keeps its old text because the file wins over the code default.

</details>


<details>
<summary>Solution 3</summary>

In `BuildMessage`, count with a loop: `int online = 0; foreach (BasePlayer other in BasePlayer.activePlayerList) { online++; }` and add `.Replace("{players}", online.ToString())` to the chain. Put `{players}` into the message in the JSON file to use it.

</details>


<details>
<summary>Solution 4</summary>

In `Validate`, add: `if (config.WelcomeMessage.Length > 200) { config.WelcomeMessage = config.WelcomeMessage.Substring(0, 200); changed = true; }`. Place it after the empty-text check so the length is read from valid text.

</details>


<details>
<summary>Solution 5</summary>

A missing quote or a trailing comma makes the JSON invalid; the warning should show the exception type and a line telling you what to check, and the plugin should use defaults. Text where a true/false value is expected also fails to read into a `bool`, producing a read error. In each case the plugin must keep running. If one case crashed it, wrap the read in the `try` block as shown.

</details>


## Knowledge check

**Question:** Where does Oxide store the configuration file for a plugin named WelcomeMessages?

- oxide/plugins/WelcomeMessages.json
- oxide/config/WelcomeMessages.json
- oxide/data/Config.json
- RustDedicated_Data/WelcomeMessages.json

<details>
<summary>Show the answer</summary>

**Answer:** oxide/config/WelcomeMessages.json

Admin-editable plugin configuration lives in oxide/config; on Carbon it is carbon/configs.

</details>


**Question:** Why does the plugin wait a few seconds before sending the message?

- To save memory
- Because the player may still be loading when OnPlayerConnected fires
- Because ChatMessage needs a timer
- Because Oxide requires a delay

<details>
<summary>Show the answer</summary>

**Answer:** Because the player may still be loading when OnPlayerConnected fires

The hook is called as the connection is established, so an immediate message may be missed.

</details>


**Question:** What does the override keyword do on LoadDefaultConfig?

- Makes the method private
- Deletes the old file
- Replaces the base class method with this version so Oxide calls it
- Marks the method as a hook

<details>
<summary>Show the answer</summary>

**Answer:** Replaces the base class method with this version so Oxide calls it

Without override you create a new method that hides the base one, and Oxide never uses it.

</details>


**Question:** Why are angle brackets removed from the player's display name?

- They break JSON
- A player can pick a name containing formatting tags that disguise the message
- Rust names cannot contain them
- They slow the timer

<details>
<summary>Show the answer</summary>

**Answer:** A player can pick a name containing formatting tags that disguise the message

Display names are chosen by players, so they are untrusted text.

</details>


**Question:** What should the plugin do when the JSON file is damaged?

- Stop and refuse to load forever
- Ignore the problem silently
- Log a warning, use defaults and keep running
- Delete the plugin file

<details>
<summary>Show the answer</summary>

**Answer:** Log a warning, use defaults and keep running

Recovering keeps the server working and tells the administrator what to fix.

</details>


## Further reading

- [Oxide: your first plugin](https://docs.oxidemod.com/guides/developers/my-first-plugin) - the official tutorial reads and writes a typed configuration class.
- [Oxide data storage](https://docs.oxidemod.com/guides/developers/data-storage) - JsonProperty names, config and data locations, and ObjectCreationHandling for lists.
- [Oxide plugin base source (Plugin.cs)](https://github.com/OxideMod/Oxide.Core/blob/develop/src/Plugins/Plugin.cs) - the code behind LoadConfig, LoadDefaultConfig and SaveConfig.
- [Oxide hook: OnPlayerConnected](https://docs.oxidemod.com/hooks/player/OnPlayerConnected) - the official hook page used in this lesson.
- [Oxide timers](https://docs.oxidemod.com/guides/developers/timers) - Once, Every and Repeat.


---

← [L031 Server broadcasts](Academy-L031-Server-broadcasts) | [L033 Timed announcements](Academy-L033-Timed-announcements) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
