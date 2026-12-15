[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L034 Complete beginner utility plugin

| | |
| --- | --- |
| Module | 4 · Your first plugins |
| Level | Beginner |
| Time | About 60 minutes |
| Framework | Oxide |

**What you will learn**

- Combine configuration, a hook, chat commands and a timer in one plugin file
- Organise a plugin into small methods with one job each
- Apply input checks, a permission, a rate limit and timer cleanup together
- Review a finished plugin against a checklist before copying it to a server

**Before you start**

- [L026 Creating an empty plugin](Academy-L026-Creating-an-empty-plugin)
- [L027 Metadata and naming conventions](Academy-L027-Metadata-and-naming-conventions)
- [L028 First chat command](Academy-L028-First-chat-command)
- [L029 Console logging](Academy-L029-Console-logging)
- [L030 Individual player messages](Academy-L030-Individual-player-messages)
- [L031 Server broadcasts](Academy-L031-Server-broadcasts)
- [L032 Configurable welcome messages](Academy-L032-Configurable-welcome-messages)
- [L033 Timed announcements](Academy-L033-Timed-announcements)


## In plain English

You now know every piece of a small server utility: the file layout, the `Info` label, chat commands, logging, private messages, broadcasts, a configuration file and a repeating timer. This lesson puts them together into one plugin that a real server owner could use.

The plugin, called `BeginnerUtility`, does three jobs:

1. **Welcome.** When a player joins, it sends them a greeting.
2. **Rules.** A player can type `/rules` at any time to see the server rules.
3. **Announcements.** Every few minutes it sends a rotating tip to everybody. A staff member with a permission can also trigger the next tip at once with `/announce_now`.

Everything the owner would want to change, the texts, the delay, the interval and the rules, lives in a JSON configuration file. The plugin checks each value it reads and replaces unusable ones with safe defaults, so a typing mistake in the file should not break it.

Putting several features into one file creates a new problem: the file becomes long and hard to read. The skill this lesson teaches is **structure**: small methods with one job each and clear names, grouped in the same order every time (settings, load and save, start-up, features, clean-up). That is the habit of [writing readable code](Academy-L108-Writing-readable-code-naming-comments-and-structure).

The same ideas appear in the course projects [Server information (P02)](Academy-P02-Server-information) and [Server rules (P04)](Academy-P04-Server-rules), which are good places to practise.

## Compatibility and framework notes

This lesson targets **Oxide-style plugins** (`RustPlugin`), expected to load on **Carbon**. Each feature was explained in an earlier lesson, so here are only the differences to remember:

| Item | Oxide | Carbon |
| --- | --- | --- |
| Folder for the plugin | `oxide/plugins` | `carbon/plugins` |
| Configuration file | `oxide/config/BeginnerUtility.json` | `carbon/configs/BeginnerUtility.json` |
| Reload | `oxide.reload BeginnerUtility` | `c.reload BeginnerUtility` |
| Grant the permission | `oxide.grant user <id> beginnerutility.admin` | `c.grant user <id> beginnerutility.admin` |

Carbon-only attributes such as `[Permission]` and `[Cooldown]` are not used, so the file stays portable. The permission check is written by hand with `permission.UserHasPermission`, which exists on both. Carbon's behaviour for plugin configuration and timer cleanup on unload is inferred or unconfirmed in the sources used for this course, as explained in lessons L032 and L033; the code protects itself by cleaning up explicitly.

> **Unverified:** Everything here is source-reviewed only: not compiled, not executed, not runtime-qualified. Game members such as `BasePlayer`, `player.displayName`, `player.IsConnected`, `player.userID`, `player.ChatMessage(...)` and `BasePlayer.activePlayerList` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

> **Unverified:** Carbon's configuration pattern (`LoadDefaultConfig`, `Config.ReadObject`) and whether it destroys timers on unload are not confirmed by the sources used for this course. Test on Carbon before relying on them.

## Step by step

### 1. Make a plan

Before typing, write the plan in plain words. Features: welcome, rules, announcements, admin trigger. Settings: for each feature, an on/off switch and its texts. Commands: `/rules` and `/announce_now`. Permission: `beginnerutility.admin`. Things that run on their own: one timer. This is the same planning habit as [lesson L006](Academy-L006-Planning-your-first-plugin).

### 2. Create the file

Create `BeginnerUtility.cs`. The class is `BeginnerUtility`.

### 3. Type the example in sections

Type the complete example from the next section in this order, and keep it saved and loadable after each part: attributes and fields, configuration, load and save, the hook, the commands, the timer, `Unload`. If you reload after each part, an error points at the section you just wrote.

### 4. Copy to the server

Windows (PowerShell):

```powershell
Copy-Item .\BeginnerUtility.cs "C:\RustServer\oxide\plugins\BeginnerUtility.cs"
```

Ubuntu (bash):

```bash
cp ./BeginnerUtility.cs /home/rust/server/oxide/plugins/BeginnerUtility.cs
```

Carbon users copy to `carbon/plugins`.

### 5. Read the first load

Check the console for the load line and for the warning that a configuration file was created. Open the new JSON file and read every setting.

### 6. Grant the admin permission

Oxide:

```text
oxide.grant user YourSteamId beginnerutility.admin
```

Carbon: `c.grant user YourSteamId beginnerutility.admin`.

### 7. Run the test list

Work through this checklist on a development server:

- Join: the welcome line arrives after the delay.
- `/rules`: the numbered rules appear; a second `/rules` immediately is refused politely.
- `/announce_now` as staff: everyone sees an announcement; as a normal player: refusal.
- Wait one interval: an announcement arrives by itself.
- Reload five times: still only one announcement per interval.
- Break the JSON, reload: warning, defaults, plugin still works.
- Set the interval to `1`: warning and a 30 second rhythm.

### 8. Review before using it

Read your own file once from top to bottom with the "Security considerations" and "Performance considerations" lists beside it.

## Complete example

**BeginnerUtility.cs** (complete file)

```csharp
using System;
using System.Collections.Generic;
using System.Text;
using Newtonsoft.Json;
using UnityEngine;

namespace Oxide.Plugins
{
    [Info("Beginner Utility", "YourName", "1.0.0")]
    [Description("Welcome message, /rules command and timed announcements in one plugin.")]
    public class BeginnerUtility : RustPlugin
    {
        // ---------- constants ----------
        private const string AdminPermission = "beginnerutility.admin";
        private const string Prefix = "<color=#55aaff>[Server]</color> ";
        private const float MinimumInterval = 30f;
        private const float RulesDelaySeconds = 5f;

        // ---------- state ----------
        private Configuration config;
        private Timer announceTimer;
        private int nextIndex;
        private readonly Dictionary<ulong, float> lastRules = new Dictionary<ulong, float>();

        // ---------- configuration ----------
        private class Configuration
        {
            [JsonProperty("Welcome enabled")]
            public bool WelcomeEnabled = true;

            [JsonProperty("Welcome message")]
            public string WelcomeMessage = "Welcome to {server}, {player}! Type /rules to read the rules.";

            [JsonProperty("Server name")]
            public string ServerName = "My Rust Server";

            [JsonProperty("Welcome delay seconds")]
            public float WelcomeDelay = 5f;

            [JsonProperty("Rules", ObjectCreationHandling = ObjectCreationHandling.Replace)]
            public List<string> Rules = new List<string>
            {
                "Be respectful to other players.",
                "No cheating or exploiting bugs.",
                "Listen to the staff."
            };

            [JsonProperty("Announcements enabled")]
            public bool AnnouncementsEnabled = true;

            [JsonProperty("Seconds between announcements")]
            public float AnnouncementInterval = 300f;

            [JsonProperty("Announcements", ObjectCreationHandling = ObjectCreationHandling.Replace)]
            public List<string> Announcements = new List<string>
            {
                "Type /rules to read the server rules.",
                "Ask an administrator if you need help."
            };
        }

        protected override void LoadDefaultConfig()
        {
            config = new Configuration();
            PrintWarning("Creating a new configuration file with default values.");
        }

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

            if (config.WelcomeDelay < 0f || config.WelcomeDelay > 60f)
            {
                config.WelcomeDelay = 5f;
                changed = true;
            }

            if (config.Rules == null)
            {
                config.Rules = new List<string>();
                changed = true;
            }

            if (config.Announcements == null)
            {
                config.Announcements = new List<string>();
                changed = true;
            }

            if (config.AnnouncementInterval < MinimumInterval)
            {
                PrintWarning("The announcement interval is below " + MinimumInterval + " seconds. Using " + MinimumInterval + ".");
                config.AnnouncementInterval = MinimumInterval;
                changed = true;
            }

            if (changed)
            {
                SaveConfig();
            }
        }

        // ---------- start-up ----------
        private void Init()
        {
            permission.RegisterPermission(AdminPermission, this);
        }

        private void OnServerInitialized()
        {
            StartAnnouncements();
        }

        // ---------- welcome ----------
        private void OnPlayerConnected(BasePlayer player)
        {
            if (!config.WelcomeEnabled || player == null)
            {
                return;
            }

            timer.Once(config.WelcomeDelay, () =>
            {
                if (player != null && player.IsConnected)
                {
                    player.ChatMessage(Prefix + BuildWelcome(player));
                }
            });
        }

        private string BuildWelcome(BasePlayer player)
        {
            return config.WelcomeMessage
                .Replace("{player}", RemoveTags(player.displayName))
                .Replace("{server}", config.ServerName);
        }

        // ---------- rules ----------
        [ChatCommand("rules")]
        private void RulesCommand(BasePlayer player, string command, string[] args)
        {
            float now = Time.realtimeSinceStartup;
            float last;
            if (lastRules.TryGetValue(player.userID, out last) && now - last < RulesDelaySeconds)
            {
                player.ChatMessage(Prefix + "Please wait a moment before asking again.");
                return;
            }

            lastRules[player.userID] = now;

            if (config.Rules.Count == 0)
            {
                player.ChatMessage(Prefix + "No rules have been set.");
                return;
            }

            player.ChatMessage(Prefix + "Server rules:");
            for (int i = 0; i < config.Rules.Count; i++)
            {
                player.ChatMessage((i + 1) + ". " + config.Rules[i]);
            }
        }

        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            lastRules.Remove(player.userID);
        }

        // ---------- announcements ----------
        private void StartAnnouncements()
        {
            StopAnnouncements();

            if (!config.AnnouncementsEnabled)
            {
                return;
            }

            if (config.Announcements.Count == 0)
            {
                PrintWarning("There are no announcements. The timer was not started.");
                return;
            }

            nextIndex = 0;
            announceTimer = timer.Every(config.AnnouncementInterval, SendNextAnnouncement);
        }

        private void StopAnnouncements()
        {
            if (announceTimer != null)
            {
                announceTimer.Destroy();
                announceTimer = null;
            }
        }

        private void SendNextAnnouncement()
        {
            if (config.Announcements.Count == 0)
            {
                return;
            }

            if (nextIndex >= config.Announcements.Count)
            {
                nextIndex = 0;
            }

            string text = config.Announcements[nextIndex];
            nextIndex++;
            BroadcastToAll(text);
        }

        [ChatCommand("announce_now")]
        private void AnnounceNowCommand(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, AdminPermission))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            if (config.Announcements.Count == 0)
            {
                player.ChatMessage("There are no announcements to send.");
                return;
            }

            SendNextAnnouncement();
            Puts("Announcement triggered by " + RemoveTags(player.displayName));
        }

        // ---------- helpers ----------
        private void BroadcastToAll(string message)
        {
            foreach (BasePlayer target in BasePlayer.activePlayerList)
            {
                if (target != null && target.IsConnected)
                {
                    target.ChatMessage(Prefix + message);
                }
            }
        }

        private string RemoveTags(string text)
        {
            if (string.IsNullOrEmpty(text))
            {
                return string.Empty;
            }

            StringBuilder builder = new StringBuilder();
            foreach (char letter in text)
            {
                if (letter != '<' && letter != '>' && !char.IsControl(letter))
                {
                    builder.Append(letter);
                }
            }

            return builder.ToString();
        }

        // ---------- clean-up ----------
        private void Unload()
        {
            StopAnnouncements();
        }
    }
}
```

## How the code works

The file is arranged in labelled blocks. Comments such as `// ---------- welcome ----------` are only for readers, but they make a long file easy to scan.

**Constants and state.** The permission, label, minimum interval and rules delay are constants. State is the settings (`config`), the announcement timer, the rotation index and a dictionary of when each player last asked for the rules.

**Configuration.** One `Configuration` class holds every setting, grouped by name: welcome, rules and announcements. The two lists use `ObjectCreationHandling.Replace` so the file replaces the defaults. `LoadDefaultConfig`, `LoadConfig` and `SaveConfig` are the same as in [lesson L032](Academy-L032-Configurable-welcome-messages): create defaults, read inside `try`, recover from a damaged file, then `Validate`. `Validate` makes each value safe: texts are never empty, the welcome delay is between 0 and 60, the lists are never `null`, and the interval is at least 30 seconds.

**Start-up.** `Init` registers `beginnerutility.admin`, with the plugin name as prefix. `OnServerInitialized` starts the announcement timer; it runs after a reload on a running server too.

**Welcome.** `OnPlayerConnected` returns early when the feature is off. Otherwise it uses `timer.Once` and, inside the callback, checks the player again. `BuildWelcome` replaces `{player}` with the player's display name (with angle brackets removed) and `{server}` with the configured server name. The method is a chain of two `Replace` calls written on separate lines for readability.

**Rules.** `/rules` first applies a small per-player delay: if the last request was less than 5 seconds ago the player is told to wait. The time is recorded before anything else is sent. If the list is empty a clear sentence is shown. Otherwise a header line is followed by one line per rule. The `for` loop counts `i` from 0 up to the number of rules; `(i + 1) + ". " + rule` produces `1. Be respectful...`. `OnPlayerDisconnected` removes the leaver from the dictionary.

**Announcements.** `StartAnnouncements` stops any existing timer first, returns when disabled or empty, resets the index and stores the timer returned by `timer.Every`. `SendNextAnnouncement` wraps the index, takes the text and sends it with `BroadcastToAll`. `/announce_now` checks the permission first, calls the same method (so the staff trigger and the timer share one path and one rotation), and logs who did it.

**Helpers.** `BroadcastToAll` is the loop from [lesson L031](Academy-L031-Server-broadcasts). `RemoveTags` removes angle brackets and control characters, and is used for every piece of player-controlled text we insert.

**Clean-up.** `Unload` stops the timer.

## Expected behavior

If the plugin loads you should see its load line and, the first time, a warning that a configuration file was created at `oxide/config/BeginnerUtility.json` (Carbon: `carbon/configs/BeginnerUtility.json`). That file should list the welcome settings, the three default rules and the two default announcements.

In game you should see: a welcome line a few seconds after joining; a numbered list of rules for `/rules`; a polite refusal for a second `/rules` within five seconds; one announcement per interval to every player, rotating through the list; and for `/announce_now` a refusal for players without the permission and an immediate announcement for staff, which also moves the rotation forward by one. After reloads there should still be only one announcement per interval. A damaged configuration should produce a warning and defaults, not a stopped plugin.

## Common mistakes

- **Writing the whole file before testing anything.** One typo then hides many errors. Build and load in small steps.
- **Two features sharing one setting by accident.** If the welcome and the announcements both read the same name, editing one changes the other. Give each setting its own clear name.
- **Doing the same job in two places.** The staff trigger and the timer both call `SendNextAnnouncement`; copying that logic into the command would let the two drift apart.
- **Forgetting the permission registration.** Register every permission in `Init`, as the plugin guidelines expect, so the name exists and can be granted and listed.
- **Not cleaning in `Unload`.** Duplicate announcements after reloads.
- **Editing the file and forgetting to reload.** The plugin uses the values it read at load.
- **Giving the admin permission to the default group.** Then everyone is staff.

## Troubleshooting

**The plugin does not load.** Read the first compile error. A missing `using` line is common: `Dictionary` needs `System.Collections.Generic`, `StringBuilder` needs `System.Text`, `Time` needs `UnityEngine`, `JsonProperty` needs `Newtonsoft.Json`.

**The configuration file is not created.** `LoadDefaultConfig` must be spelled exactly and marked `override`; the plugin must have loaded without errors.

**`/rules` shows no rules.** The `"Rules"` list in the file is empty. Fill it in or delete the file to restore defaults.

**`/announce_now` always refuses.** The permission was not granted to your player id, or is misspelled. Check `oxide.show user YourSteamId`.

**Announcements double after a reload.** Compare `StartAnnouncements` and `Unload` with the example; the old timer must be destroyed.

**Welcome text still shows `{player}`.** The placeholder in the file does not exactly match the code: `{player}` and `{server}` in lower case.

## Security considerations

Walk through the plugin as an attacker, then as a careless administrator.

**What a player controls:** the display name (shown in welcome text and logs), the timing of `/rules` and `/announce_now`, and who is online. **What an administrator controls:** the JSON file.

**Naive version of the rules command and welcome:**

*Fragment, not a complete file:*

```csharp
[ChatCommand("rules")]
private void RulesCommand(BasePlayer player, string command, string[] args)
{
    foreach (string rule in config.Rules)
    {
        player.ChatMessage(rule);
    }
}

private void OnPlayerConnected(BasePlayer player)
{
    player.ChatMessage(config.WelcomeMessage.Replace("{player}", player.displayName));
}
```

**Why it is unsafe.** Anyone can call `/rules` hundreds of times and the plugin answers each one with a full list, so one player can generate steady server work. A display name with formatting tags changes how the welcome looks. A `null` list from a damaged file raises an error inside the command. A welcome sent the instant the hook fires can be missed. And with no permission around the staff trigger, any player could force announcements.

**Safer version:** the example limits `/rules` per player, strips tags from names, validates the lists, waits before welcoming, rechecks the player in the callback, requires a permission for `/announce_now`, and logs who used it. The remaining trust is in the owner's file: formatting tags there are the owner's decision, and the file should be writable only by people you trust.

> **Security:** Review a finished plugin by listing every input (player text, names, timing, configuration), then confirm each one is checked, limited or cleaned before use.

Keep secrets out of this plugin. It has none; if you later add a web hook (a link that posts into a chat channel), keep the address in a separate configuration value, never print it, and treat it like a password.

## Performance considerations

Count the work. Joins cause one timer and one chat message each. `/rules` causes a handful of chat messages, and the delay caps how often one player can do that. The announcement timer wakes once per interval and sends one message per online player. The dictionary holds one small entry per player who asked for rules, and entries are removed on disconnect.

Nothing runs on every frame or every tick, and no hot hooks are used: `OnPlayerConnected` and `OnPlayerDisconnected` fire once per join and leave. That is the right design for a utility plugin. Do not add per-tick work. Configuration is read once at load, not per command.

The welcome uses a short `timer.Once` that the plugin does not store; its callback re-checks the player, and the delay is capped at 60 seconds, so a late callback is harmless. The most important performance habit is the cleanup you already did: one timer, destroyed before replacement and on unload. A forgotten timer is a slow leak that only shows after days of reloads.

## Practice exercises

1. Add a third default rule and a third default announcement; delete the config, reload, and confirm both appear.
2. Add a setting `"Log welcomes"` that writes a console line for each welcome. Keep it `false` by default.
3. Add a staff command `/rules_reload` (permission `beginnerutility.admin`) that re-reads the configuration with `LoadConfig()` and restarts the timer. Explain what must be called after loading.
4. Add a `{count}` placeholder to the welcome text that shows the number of players online.
5. Review the finished file with the security checklist: list every input to the plugin and write one sentence on how each is checked. Add one more check you think is missing.

## Exercise solutions

<details>
<summary>Solution 1</summary>

Add strings to the two list initialisers in `Configuration`. Delete `BeginnerUtility.json` so the plugin writes a fresh file from the new defaults, then reload. Without deleting the file, the old lists in the file keep winning.

</details>


<details>
<summary>Solution 2</summary>

Add `[JsonProperty("Log welcomes")] public bool LogWelcomes = false;` to `Configuration`. In the timer callback, after sending, add `if (config.LogWelcomes) { Puts("Welcomed " + RemoveTags(player.displayName)); }`. Delete the old config file or edit it by hand so the new key appears.

</details>


<details>
<summary>Solution 3</summary>

Write a `[ChatCommand("rules_reload")]` method with the usual three parameters, check `permission.UserHasPermission(player.UserIDString, AdminPermission)` first, then call `LoadConfig();` and `StartAnnouncements();`. Loading changes the settings, but the running timer still uses the old interval, so the timer must be restarted; `StartAnnouncements` does that because it stops the old timer first. Reply with a short confirmation.

</details>


<details>
<summary>Solution 4</summary>

In `BuildWelcome` count players: `int online = 0; foreach (BasePlayer other in BasePlayer.activePlayerList) { online++; }`, and add `.Replace("{count}", online.ToString())` to the chain. Then put `{count}` into the message text in the JSON file.

</details>


<details>
<summary>Solution 5</summary>

Inputs: display name (tags removed); `/rules` timing (5 second delay per player); `/announce_now` (permission); configuration texts (empty check); configuration lists (null check, empty check); interval (minimum 30); welcome delay (0 to 60). A reasonable extra check: limit the number of rules or the length of each line when reading the file, so a huge list cannot send a hundred lines per `/rules`.

</details>


## Knowledge check

**Question:** Why do both the timer and /announce_now call SendNextAnnouncement?

- Because commands cannot use timers
- So both use one piece of logic and one rotation, which cannot drift apart
- To save memory
- Because Oxide requires it

<details>
<summary>Show the answer</summary>

**Answer:** So both use one piece of logic and one rotation, which cannot drift apart

Reusing one method avoids duplicated code and keeps behaviour consistent.

</details>


**Question:** Which of these is player-controlled text in this plugin?

- The configured rules
- The server name from the file
- The display name inserted into the welcome message
- The permission name

<details>
<summary>Show the answer</summary>

**Answer:** The display name inserted into the welcome message

Players choose their display names, so the plugin removes angle brackets before inserting them.

</details>


**Question:** What must happen to the old timer before StartAnnouncements creates a new one?

- Nothing
- It must be destroyed
- It must be renamed
- It must be saved to the config

<details>
<summary>Show the answer</summary>

**Answer:** It must be destroyed

Otherwise two timers run and announcements are duplicated.

</details>


**Question:** Why is the staff permission given to a group other than default?

- Default cannot hold permissions
- Everyone is in the default group, so granting it there would make every player staff
- Permissions only work for groups
- It makes the command faster

<details>
<summary>Show the answer</summary>

**Answer:** Everyone is in the default group, so granting it there would make every player staff

The default group contains all players.

</details>


## Further reading

- [Oxide: your first plugin](https://docs.oxidemod.com/guides/developers/my-first-plugin) - the official tutorial that combines a hook, a command, permission and configuration.
- [Oxide plugin guidelines](https://docs.oxidemod.com/guides/developers/plugin-guidelines) - the checklist behind the review step: naming, logging, input validation, performance.
- [Oxide best practices](https://docs.oxidemod.com/guides/developers/best-practices) - source control, testing and security habits for plugin authors.
- [Oxide data storage](https://docs.oxidemod.com/guides/developers/data-storage) - configuration and data file locations and JSON settings.
- [Oxide timers](https://docs.oxidemod.com/guides/developers/timers) - repeating timers and destroying them.
- [Carbon: creating your first plugin](https://carbonmod.gg/devs/creating-your-first-plugin) - how the same kind of plugin looks on Carbon.


---

← [L033 Timed announcements](Academy-L033-Timed-announcements) | [L035 Event-driven programming](Academy-L035-Event-driven-programming) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
