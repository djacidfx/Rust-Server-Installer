[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L054 Configuration classes

| | |
| --- | --- |
| Module | 7 · Configuration and data storage |
| Level | Intermediate |
| Time | About 40 minutes |
| Framework | Oxide |

**What you will learn**

- Explain why settings are stored in a typed class instead of loose values
- Write a nested configuration class with default values for text, number, true/false and list settings
- Group related settings in a nested class and rename JSON keys with JsonProperty
- Use the loaded configuration object inside a hook without reading the file again

**Before you start**

- [L053 JSON fundamentals](Academy-L053-JSON-fundamentals)
- [L016 Classes, objects and inheritance](Academy-L016-Classes-objects-and-inheritance)
- [L018 Attributes, namespaces and access modifiers](Academy-L018-Attributes-namespaces-and-access-modifiers)
- [L033 Timed announcements](Academy-L033-Timed-announcements)
- [L038 Player connections and disconnections](Academy-L038-Player-connections-and-disconnections)
- [L037 Plugin and server lifecycle](Academy-L037-Plugin-and-server-lifecycle)


## In plain English

A plugin's **configuration** (often shortened to *config*) is the set of settings that an administrator can change without touching the plugin's code: the welcome text, whether the greeting is on, how long to wait. The plugin's code stays the same on every server; the config file is where each server owner makes it behave the way they want.

To work with settings in C#, you describe them once in a **class**. A class is a blueprint: it lists the pieces of information an object holds (its *fields*) and what kind each piece is (text, whole number, true/false and so on). A **configuration class** is simply a class whose only job is to hold settings. When the plugin starts, the library fills one object built from that blueprint with the values from the JSON file, and the rest of your code reads `config.DelaySeconds` instead of fishing numbers out of text.

This has three big advantages over loose, untyped values:

1. **The compiler helps you.** If you misspell `config.DelaySecnds`, the compiler tells you immediately. With loose text keys, the mistake only appears when a player triggers it.
2. **Every setting has a type and a default in one place.** You can read the class and know the whole file.
3. **Saving and loading are almost free.** The JSON library from [JSON fundamentals](Academy-L053-JSON-fundamentals) turns the object into a file and back.

In this lesson you build the class only, plus the smallest amount of loading code needed to use it. The following lessons add creating the default file ([Default configuration generation](Academy-L055-Default-configuration-generation)), saving ([Reading and saving settings](Academy-L056-Reading-and-saving-settings)), checking values ([Configuration validation](Academy-L057-Configuration-validation)) and surviving a broken file ([Malformed configuration recovery](Academy-L058-Malformed-configuration-recovery)).

## Compatibility and framework notes

This lesson targets **Oxide-style plugins** (`namespace Oxide.Plugins`, `RustPlugin`), which Carbon also loads.

What Oxide's source and documentation confirm: `Plugin` has a property `public DynamicConfigFile Config`, and the virtual methods `LoadConfig()`, `LoadDefaultConfig()` and `SaveConfig()` that a plugin can override. The Oxide tutorial reads a typed class with `Config.ReadObject<Configuration>()` and writes it with `Config.WriteObject(...)`. Config files live at `oxide/config/<PluginName>.json`. Oxide's documentation recommends the Newtonsoft attributes `[JsonProperty(PropertyName = "...")]` for readable keys, `[JsonIgnore]` for fields that should not be saved, and `ObjectCreationHandling.Replace` on list defaults.

Carbon: the config folder is named `carbon/configs` (Oxide calls it `config`). Carbon's repository contains its own `DynamicConfigFile` and `DataFileSystem` classes with the Oxide names, and a community hook file called `LoadDefaultConfig`.

> **Unverified:** Carbon's documentation pages for plugin configuration were not found among the sources used for this course, so that an Oxide-style config class behaves identically on Carbon is an expectation based on the matching class names, not a confirmed statement. Test on a Carbon development server before relying on it.

> **Unverified:** Game members such as `BasePlayer`, `player.displayName`, `player.IsConnected` and `player.ChatMessage(...)` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

> **Unverified:** Config loading in the source happens during plugin load before `Init()`, while Oxide's lifecycle page recommends reading config in `Loaded()`. This ordering is an open question. The example avoids the problem by reading `config` only inside a hook that runs after the server is up.

> **Note:** Every example is source-reviewed only: not compiled, not executed, not runtime-qualified.

## Step by step

1. Decide what an administrator will want to change. Write the list on paper before any code. For a greeting plugin: the message text, an on/off switch, a delay, and a list of words that must not appear in a player's name.
2. Choose a *type* for each setting.
   - Text: `string`.
   - Whole number: `int`. Number with a fraction: `float`.
   - Yes/no: `bool`.
   - A list: `List<string>` (see [Arrays, lists and collections](Academy-L013-Arrays-lists-and-collections)).
   - A group of related settings: your own small class.
3. Choose a *default value* for each setting: the value that should be used when the administrator has not chosen one. Give it directly in the class, `public int DelaySeconds = 3;`.
4. Decide the *key name* that will appear in the JSON file. It can differ from the C# name. Administrators read this file, so plain words with spaces, like `"Message delay in seconds"`, are friendlier than `DelaySeconds`. Use the `[JsonProperty("...")]` attribute to set it.
5. Create the plugin file. The file name must equal the class name: `GreetingConfigDemo.cs`. Put it in `oxide/plugins` (Oxide) or `carbon/plugins` (Carbon).
6. Paste the complete example below, save, and watch the console. On the first load the server should create a file named `GreetingConfigDemo.json` in `oxide/config` (or `carbon/configs`).
7. Open that file in a plain text editor. Compare each key with the class. Change the delay to `10`, save the file, and reload the plugin: `oxide.reload GreetingConfigDemo` on Oxide, `c.reload GreetingConfigDemo` on Carbon.

## Complete example

An Oxide-style plugin whose settings are described by a nested class. The class contains plain settings, one group of settings in its own nested class, and one list.

**GreetingConfigDemo.cs** (complete file)

```csharp
using System.Collections.Generic;
using Newtonsoft.Json;

namespace Oxide.Plugins
{
    [Info("GreetingConfigDemo", "WildCat Studio", "1.0.0")]
    [Description("Greets players using settings from a typed configuration class.")]
    public class GreetingConfigDemo : RustPlugin
    {
        private Configuration config;

        private class Configuration
        {
            [JsonProperty("Welcome message ({player} is replaced by the name)")]
            public string WelcomeMessage = "Welcome to the server, {player}!";

            [JsonProperty("Show message when a player connects")]
            public bool ShowOnConnect = true;

            [JsonProperty("Message delay in seconds")]
            public float DelaySeconds = 3f;

            [JsonProperty("Rules reminder")]
            public RulesReminder Rules = new RulesReminder();

            [JsonProperty("Names that are not greeted", ObjectCreationHandling = ObjectCreationHandling.Replace)]
            public List<string> IgnoredNames = new List<string> { "test", "bot" };
        }

        private class RulesReminder
        {
            [JsonProperty("Enabled")]
            public bool Enabled = true;

            [JsonProperty("Text")]
            public string Text = "Be kind. Read the rules with /rules.";
        }

        protected override void LoadDefaultConfig()
        {
            config = new Configuration();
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

        private void OnPlayerConnected(BasePlayer player)
        {
            if (!config.ShowOnConnect)
            {
                return;
            }

            timer.Once(config.DelaySeconds, () => Greet(player));
        }

        private void Greet(BasePlayer player)
        {
            if (player == null || !player.IsConnected)
            {
                return;
            }

            foreach (string word in config.IgnoredNames)
            {
                if (!string.IsNullOrEmpty(word) && player.displayName.ToLower().Contains(word.ToLower()))
                {
                    return;
                }
            }

            player.ChatMessage(config.WelcomeMessage.Replace("{player}", player.displayName));

            if (config.Rules.Enabled)
            {
                player.ChatMessage(config.Rules.Text);
            }
        }
    }
}
```

## How the code works

- **The two `using` lines** make `List<string>` and the Newtonsoft attributes available by short names.
- **`private Configuration config;`** is a *field*: a variable that belongs to the plugin and lives as long as the plugin is loaded. It holds the one settings object. Every hook reads from it.
- **`private class Configuration`** is the nested config class. "Nested" means it is declared inside the plugin class, so it belongs to this plugin and cannot clash with another plugin's class of the same name. The text after `=` on each line is the default value.
- **`[JsonProperty("...")]`** is an attribute. It tells Newtonsoft to use that text as the key in the file instead of the C# field name. Renaming the C# field later does not break existing files, because the file key is separate.
- **`RulesReminder`** is the group of related settings. In the file it becomes an object inside the main object: `"Rules reminder": { "Enabled": true, "Text": "..." }`. Grouping keeps a long file tidy.
- **`ObjectCreationHandling.Replace`** on the list follows the Oxide documentation's advice. Without it, the library may start from the default list and *add* the file's entries on top, so each load can duplicate the defaults. With `Replace`, the list from the file replaces the default list entirely.
- **`LoadDefaultConfig()`** is overridden to create a fresh `Configuration` with every default. Oxide calls it when no file exists yet. The next lesson explains this in detail.
- **`LoadConfig()`** first calls `base.LoadConfig()`, which is Oxide's own loading (create the file object, create defaults if the file is missing, otherwise read it). Then `Config.ReadObject<Configuration>()` turns the file into a typed object. The `if (config == null)` line makes sure the plugin never carries on with nothing in the field.
- **`SaveConfig()`** writes the object back with `Config.WriteObject(config)`.
- **`OnPlayerConnected(BasePlayer player)`** is the hook for a player joining. It reads two settings: the on/off switch and the delay. `timer.Once(seconds, action)` runs the greeting once after that many seconds. The `() => Greet(player)` part is a *lambda*: a tiny anonymous method (see [Lambdas, delegates and LINQ basics](Academy-L102-Lambdas-delegates-and-LINQ-basics)).
- **`Greet`** re-checks that the player still exists and is still connected, because several seconds have passed and the player may have left. It skips names that contain an ignored word, replaces the `{player}` marker with the player's display name, and sends messages with `player.ChatMessage(...)`.

## Expected behavior

If the plugin loads you should see, on the first load, a new file `GreetingConfigDemo.json` in the config folder. It should look roughly like this, with the keys exactly as you typed them in the attributes:

```json
{
  "Welcome message ({player} is replaced by the name)": "Welcome to the server, {player}!",
  "Show message when a player connects": true,
  "Message delay in seconds": 3.0,
  "Rules reminder": {
    "Enabled": true,
    "Text": "Be kind. Read the rules with /rules."
  },
  "Names that are not greeted": [
    "test",
    "bot"
  ]
}
```

When a player connects, after about three seconds they should receive the welcome line and then the rules line in chat. Setting `"Show message when a player connects"` to `false` and reloading the plugin should stop both messages. A player whose name contains "bot" should not be greeted.

## Common mistakes

- **Default list gets longer on every reload.** Missing `ObjectCreationHandling.Replace` on a list. Add it as shown.
- **A setting is ignored.** The key in the file does not match the `[JsonProperty]` text exactly, including spaces and capital letters. A key the class does not know is ignored without complaint, and the field keeps its default.
- **Using a property without a setter.** `public int Delay { get; }` cannot be filled by the library. Use plain fields as in the example, or `{ get; set; }`.
- **Putting the class outside the namespace or splitting the class declaration over two lines.** The loader needs `public class GreetingConfigDemo : RustPlugin` on one line.
- **A constructor in the plugin class.** The Oxide loader requires the main class to have no constructor. Defaults go into field initialisers, as shown.
- **Different file and class name.** `GreetingConfigDemo.cs` must hold `class GreetingConfigDemo`.
- **Reading `config` in `Init()`.** The exact timing is not confirmed. Prefer hooks that fire later, such as `OnServerInitialized()`, when you need settings at startup.
- **Using uMod-framework code.** `namespace uMod.Plugins` is rejected by Oxide. Do not copy examples from the uMod framework guides, which are for a different framework.

## Troubleshooting

| Symptom | Likely cause | What to do |
| --- | --- | --- |
| No file appears in the config folder | The plugin failed to compile or load | Look in the console and `oxide/logs` for the compile error; fix and reload |
| File appears but with unexpected key names | `[JsonProperty]` missing on that field | Add the attribute; delete the old file so it is regenerated (see the next lesson) |
| `NullReferenceException` in a hook | `config` was used before it was loaded, or the file held `null` | Check the `null` handling in `LoadConfig`; read config only in hooks that run after loading |
| Changes to the file have no effect | Plugin not reloaded, or file saved in a different folder | Run `oxide.reload` / `c.reload` and check the path for your framework |
| The file is rewritten without your comments | JSON has no comments | Remove comments from the file; put help text into key names |
| Text shows `{player}` literally | The marker in the file does not match the `Replace` call exactly | Keep the same spelling and lower case |

## Security considerations

An administrator writes the config file, so it is less hostile than player input, but it is not trustworthy either. People paste values from forums, edit by hand, and copy old files between servers. Design the class so that a mistake cannot become a hole.

A tempting but unsafe design makes the config control *what the server does*:

*Fragment, not a complete file:*

```csharp
// Naive: the file decides which console command runs.
public string OnConnectCommand = "say Welcome";
// ...later, something like: RunConsoleLine(config.OnConnectCommand);
```

This is unsafe because whoever can edit the file (or a plugin that writes the file, or a stolen panel account) can make the server run *any* console command at every player join: kick, ban, change settings, or worse. Even with a trusted admin, a typo can wreck a server. The safer design offers a **fixed list of choices** that the code understands, and never passes file text to a command runner:

*Fragment, not a complete file:*

```csharp
// Safer: the file only chooses between actions the code already contains.
public bool SendRulesReminder = true;
public string GreetingStyle = "chat"; // code accepts only "chat" or "none"
```

More rules for config classes:

- **Never store secrets such as webhook addresses or passwords carelessly.** Do not print the whole config object into the console or logs. See [Credentials and player privacy](Academy-L093-Credentials-and-player-privacy).
- **Do not make a setting "type any code".** No settings that hold C# code, file paths to run, or command lines.
- **Treat text from the file as text only.** The example uses `Replace` for the `{player}` marker instead of `string.Format`, because a message containing `{0}` or `{1}` would make `string.Format` throw an error and break the greeting for everyone.
- **Do not let player input write directly into the config class.** Anything that changes it at runtime must be checked first (see [Reading and saving settings](Academy-L056-Reading-and-saving-settings)).

## Performance considerations

Reading a field from the already-loaded `config` object is as cheap as reading any variable, so using settings inside hooks is fine. What to avoid:

- Do **not** call `Config.ReadObject` inside a hook. Reading and parsing a file is slow compared with a variable read, and hooks run on the server's main thread, so every player would feel the delay. Load once at start and again only when you reload.
- `OnPlayerConnected` fires once per join, so a timer there is cheap. A hook that fires many times per second (such as damage hooks) should do only a quick check on a setting and return early.
- The example creates one timer per join. Timers that belong to a plugin are cleaned up when the plugin unloads (Oxide's timer source shows this for timers created from the plugin's own `timer` field), but keep delays modest so many queued callbacks do not pile up.
- Case conversion with `ToLower()` allocates new strings. For a short list of ignored names run once per join it is acceptable; in a frequently called hook, prepare lower-case lists once.
- Keep the config class small and flat. A settings file with thousands of entries belongs in a data file or database (see [Persistent player data](Academy-L059-Persistent-player-data)).

## Practice exercises

1. **Add a setting.** Add a `bool` called `GreetNewPlayersOnly` with default `false`, using a readable key name, and decide where in the class it belongs.
2. **Group settings.** Create a nested class `SoundSettings` with a bool `Enabled` and an int `Volume`, add it to `Configuration`, and write by hand the JSON it should produce.
3. **Rename safely.** Rename the C# field `DelaySeconds` to `GreetingDelay` without changing the JSON key, so existing files still work. Explain how.
4. **Predict.** A file contains `"Message delay in seconds": "soon"`. What happens at load? Write your prediction, then read [Malformed configuration recovery](Academy-L058-Malformed-configuration-recovery).
5. **Design.** A server owner wants a config to hold three reward tiers, each with an item shortname and an amount. Sketch the class and the JSON, using a list of a small nested class.

## Exercise solutions

<details>
<summary>Solution 1</summary>

Add this inside `Configuration`:

*Fragment, not a complete file:*

```csharp
[JsonProperty("Only greet players who are new to the server")]
public bool GreetNewPlayersOnly = false;
```

Order does not matter to the library; place it next to related settings so the file reads well.

</details>


<details>
<summary>Solution 2</summary>

Class and field:

*Fragment, not a complete file:*

```csharp
private class SoundSettings
{
    [JsonProperty("Enabled")]
    public bool Enabled = true;

    [JsonProperty("Volume (0 to 100)")]
    public int Volume = 50;
}
```

Inside `Configuration`: `[JsonProperty("Sound")] public SoundSettings Sound = new SoundSettings();`. The JSON is `"Sound": { "Enabled": true, "Volume (0 to 100)": 50 }`.

</details>


<details>
<summary>Solution 3</summary>

Keep the attribute and change only the C# name:

*Fragment, not a complete file:*

```csharp
[JsonProperty("Message delay in seconds")]
public float GreetingDelay = 3f;
```

The key in the file is set by the attribute, not the field name, so existing files keep working. Remember to change every place that used `DelaySeconds`; the compiler will list them.

</details>


<details>
<summary>Solution 4</summary>

A string where a number is expected is not valid for a `float`, so reading the file is expected to throw an exception. Oxide reports a failed config load, and `Config.ReadObject` itself throws on malformed data. The example above does not catch that exception; L058 shows how.

</details>


<details>
<summary>Solution 5</summary>

One possible design:

*Fragment, not a complete file:*

```csharp
private class RewardTier
{
    [JsonProperty("Item shortname")]
    public string ItemShortname = "wood";

    [JsonProperty("Amount")]
    public int Amount = 100;
}
```

In `Configuration`: `public List<RewardTier> Tiers = new List<RewardTier> { new RewardTier() };`, with `ObjectCreationHandling.Replace` on the attribute. The JSON is an array of three objects, each with `"Item shortname"` and `"Amount"`.

</details>


## Knowledge check

**Question:** What is a configuration class?

- A class that runs console commands
- A class whose fields hold a plugin's settings with default values
- A file that holds player data
- A hook the server calls on startup

<details>
<summary>Show the answer</summary>

**Answer:** A class whose fields hold a plugin's settings with default values

The class is the blueprint for the settings object that the JSON file fills in.

</details>


**Question:** What does `[JsonProperty("Message delay in seconds")]` change?

- The type of the field
- The default value
- The key name used in the JSON file
- The permission needed to edit the file

<details>
<summary>Show the answer</summary>

**Answer:** The key name used in the JSON file

The attribute only sets the name of the key; type and default come from the field.

</details>


**Question:** Why add `ObjectCreationHandling.Replace` to a list setting?

- To make the list read-only
- So the list in the file replaces the default list instead of being added to it
- To sort the list alphabetically
- To hide the list from the file

<details>
<summary>Show the answer</summary>

**Answer:** So the list in the file replaces the default list instead of being added to it

Oxide's documentation recommends it so the defaults are not appended again on every load.

</details>


**Question:** Why is a setting that holds a console command line to run at every join unsafe?

- Console commands are slow
- Anyone who can edit the file could make the server run any command
- JSON cannot store text
- Players cannot see console commands

<details>
<summary>Show the answer</summary>

**Answer:** Anyone who can edit the file could make the server run any command

Letting file text drive a command runner turns a typo or a stolen edit into server control.

</details>


**Question:** Where should a hook read settings from?

- By reading the file again each time
- From the already-loaded `config` field
- From a new `Configuration` created in each call
- From the player's chat

<details>
<summary>Show the answer</summary>

**Answer:** From the already-loaded `config` field

Reading the loaded object is cheap; parsing a file in a hook stalls the main thread.

</details>


## Further reading

- [Oxide data storage guide](https://docs.oxidemod.com/guides/developers/data-storage): the documentation for `JsonProperty`, `JsonIgnore` and `ObjectCreationHandling.Replace`.
- [Oxide Plugin.cs source](https://github.com/OxideMod/Oxide.Core/blob/develop/src/Plugins/Plugin.cs): where `Config`, `LoadConfig`, `LoadDefaultConfig` and `SaveConfig` are defined.
- [Oxide DynamicConfigFile source](https://github.com/OxideMod/Oxide.Core/blob/develop/src/Configuration/DynamicConfigFile.cs): the type behind `Config`, with `ReadObject` and `WriteObject`.
- [Newtonsoft.Json: JsonProperty name](https://www.newtonsoft.com/json/help/html/JsonPropertyName.htm): the attribute that renames a key.
- [Carbon owner guide: configuring Carbon](https://github.com/CarbonCommunity/Carbon.Documentation/blob/main/docs/owners/configuring-carbon.md): Carbon's own configuration, useful to see how Carbon's folders are named.


---

← [L053 JSON fundamentals](Academy-L053-JSON-fundamentals) | [L055 Default configuration generation](Academy-L055-Default-configuration-generation) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
