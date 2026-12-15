[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L033 Timed announcements

| | |
| --- | --- |
| Module | 4 · Your first plugins |
| Level | Beginner |
| Time | About 40 minutes |
| Framework | Oxide |

**What you will learn**

- Start a repeating timer with timer.Every and keep the Timer object
- Rotate through a list of messages with an index that wraps around
- Destroy the timer in Unload and before starting a new one
- Keep the interval and the messages in configuration and validate them

**Before you start**

- [L031 Server broadcasts](Academy-L031-Server-broadcasts)
- [L032 Configurable welcome messages](Academy-L032-Configurable-welcome-messages)
- [L012 Loops](Academy-L012-Loops)
- [L013 Arrays, lists and collections](Academy-L013-Arrays-lists-and-collections)


## In plain English

An **announcement system** says something useful every few minutes: "Join our Discord", "Type /rules to read the rules", "Wipe is on Thursday". Nobody types a command. The plugin does it by itself, on a schedule.

The tool for schedules is the **timer**. A timer is a promise to the server: "run this piece of code after this many seconds". Oxide plugins have a ready-made helper called `timer`. Two calls matter here:

- `timer.Once(seconds, action)` runs the code one time, later.
- `timer.Every(seconds, action)` runs the code again and again, every so many seconds, until the timer is stopped.

The code you give a timer is an **action**: a small piece of code you pass around like a value. In C# you write it as a **lambda**, `() => { ... }`: empty parentheses (no inputs), an arrow, and the code in braces.

A repeating timer that nobody stops is like a tap left running. So the second half of this lesson is about **cleanup**: keeping the timer in a variable, stopping it when the plugin unloads, and stopping the old one before starting a new one. Forgetting that is the classic way to get an announcement that appears twice, three times, then ten times after a few reloads.

This lesson builds [project P06, Automatic announcements](Academy-P06-Automatic-announcements). It reuses the configuration pattern from [lesson L032](Academy-L032-Configurable-welcome-messages) and the broadcast loop from [lesson L031](Academy-L031-Server-broadcasts).

## Compatibility and framework notes

This lesson targets **Oxide-style plugins** (`RustPlugin`), expected to load on **Carbon**.

What the sources confirm for Oxide: the plugin's `timer` field is a per-plugin wrapper with `Once`, `In` (an alias of `Once`), `Every`, `Repeat` and `Destroy(ref Timer)`. A `Timer` object has `Destroy()` and `Reset(...)`. `Every` is implemented as a repeat with no end. Every timer created through the plugin's field passes the plugin as its owner, and the core library destroys an owner's timers when the owner is unloaded. Callbacks run on the main thread (inferred for timers; confirmed for coroutines and web request callbacks).

Carbon documents `timer.Every(60f, ...)`, `timer.Repeat(10f, 5, ...)` and `Destroy()` in its timers page. Where Carbon differs: its `Once` and `In` can return `null` when the timer is invalid, and no source used for this course locates the code that destroys a plugin's timers when it unloads. So on Carbon, do your own cleanup, as this lesson does on both frameworks.

> **Compatibility:** Always test that the stored timer exists before you call `Destroy()` on it, as `StopAnnouncements` does with `if (announceTimer != null)`. The short form `announceTimer?.Destroy();` does the same: `?.` means "only if it exists". This also protects you if a timer call returned nothing.

> **Unverified:** Everything here is source-reviewed only: not compiled, not executed, not runtime-qualified. Game members such as `BasePlayer`, `BasePlayer.activePlayerList` and `player.ChatMessage(...)` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

> **Unverified:** Whether Carbon destroys a plugin's timers when the plugin unloads is not confirmed by the sources used for this course. The explicit `Destroy` in this lesson makes the plugin safe either way.

## Step by step

### 1. Design the settings

Three settings: whether announcements are on, how many seconds between them, and the list of messages. A label (prefix) is added to each message in code.

### 2. Create the file

Create `AutoAnnouncements.cs`.

### 3. Copy the complete example

Type it from the next section. Find the three places where the timer is stopped.

### 4. Copy to the plugins folder

Windows (PowerShell):

```powershell
Copy-Item .\AutoAnnouncements.cs "C:\RustServer\oxide\plugins\AutoAnnouncements.cs"
```

Ubuntu (bash):

```bash
cp ./AutoAnnouncements.cs /home/rust/server/oxide/plugins/AutoAnnouncements.cs
```

Carbon users copy to `carbon/plugins`.

### 5. Shorten the interval to test

The default interval is 300 seconds, which is long for a test. Load the plugin once so the file `oxide/config/AutoAnnouncements.json` (Carbon: `carbon/configs/AutoAnnouncements.json`) is created. Edit it and change the interval to `30` seconds. Save and reload:

```text
oxide.reload AutoAnnouncements
```

Carbon: `c.reload AutoAnnouncements`.

### 6. Watch two or three announcements

Join the server and wait. You should see the messages arrive in order, one every 30 seconds, then start again from the first.

### 7. Test reloads

Reload the plugin five times in a row and wait. You should still see only one announcement per interval. If you see two or more at the same moment, an old timer is still running. Compare your `Unload` and your start method with the example.

### 8. Test bad values

Set the interval to `0`, then `-5`, then `1`, and reload each time. The plugin should log a warning and use a safe minimum. Set the message list to empty and reload; the plugin should log a warning and not start the timer.

## Complete example

**AutoAnnouncements.cs** (complete file)

```csharp
using System;
using System.Collections.Generic;
using Newtonsoft.Json;

namespace Oxide.Plugins
{
    [Info("Auto Announcements", "YourName", "1.0.0")]
    [Description("Sends rotating announcements to all players on a timer.")]
    public class AutoAnnouncements : RustPlugin
    {
        private const float MinimumInterval = 30f;
        private const string Prefix = "<color=#55aaff>[Server]</color> ";

        private Configuration config;
        private Timer announceTimer;
        private int nextIndex;

        private class Configuration
        {
            [JsonProperty("Enabled")]
            public bool Enabled = true;

            [JsonProperty("Seconds between announcements")]
            public float IntervalSeconds = 300f;

            [JsonProperty("Messages", ObjectCreationHandling = ObjectCreationHandling.Replace)]
            public List<string> Messages = new List<string>
            {
                "Type /rules to read the server rules.",
                "Be kind to other players.",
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

            if (config.Messages == null)
            {
                config.Messages = new List<string>();
                changed = true;
            }

            if (config.IntervalSeconds < MinimumInterval)
            {
                PrintWarning("The interval is below " + MinimumInterval + " seconds. Using " + MinimumInterval + ".");
                config.IntervalSeconds = MinimumInterval;
                changed = true;
            }

            if (changed)
            {
                SaveConfig();
            }
        }

        // Runs when the server is ready and also after a reload on a running server.
        private void OnServerInitialized()
        {
            StartAnnouncements();
        }

        private void StartAnnouncements()
        {
            // Always stop any older timer first, so we never have two.
            StopAnnouncements();

            if (!config.Enabled)
            {
                return;
            }

            if (config.Messages.Count == 0)
            {
                PrintWarning("There are no messages to announce. The timer was not started.");
                return;
            }

            nextIndex = 0;
            announceTimer = timer.Every(config.IntervalSeconds, SendNextAnnouncement);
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
            // The list might have become empty; check every time.
            if (config.Messages.Count == 0)
            {
                return;
            }

            if (nextIndex >= config.Messages.Count)
            {
                nextIndex = 0;
            }

            string text = config.Messages[nextIndex];
            nextIndex++;

            foreach (BasePlayer target in BasePlayer.activePlayerList)
            {
                if (target != null && target.IsConnected)
                {
                    target.ChatMessage(Prefix + text);
                }
            }
        }

        // Runs when the plugin is unloaded or reloaded.
        private void Unload()
        {
            StopAnnouncements();
        }
    }
}
```

## How the code works

Imports first: `System` for `Exception`, `System.Collections.Generic` for `List`, and `Newtonsoft.Json` for the `JsonProperty` attribute.

`MinimumInterval` is a floor for the delay: no owner can make the plugin spam every second. `Prefix` is the label put in front of each announcement.

Three fields hold state: `config` (the settings), `announceTimer` (the running timer, or `null` if none) and `nextIndex` (which message comes next). `Timer` here is Oxide's own timer type for plugins.

The `Configuration` class has three settings. The `Messages` list has `ObjectCreationHandling = ObjectCreationHandling.Replace`. This setting comes from the Oxide data-storage guide: when the file is read, the list from the file **replaces** the default list. Without it, the library may add the file's items to the defaults, so every reload would add more copies of the default messages.

`LoadDefaultConfig`, `LoadConfig` and `SaveConfig` follow the same pattern as in the last lesson: defaults on first run, a guarded read, and a write. `Validate` guards two things: a missing list (someone wrote `null` in the file) is replaced by an empty list, and an interval below 30 seconds is raised to 30 with a warning.

`OnServerInitialized` calls `StartAnnouncements`. We start here, and not in `Init`, because the framework calls this hook when the server is ready and also right after a reload on a running server, and by then the configuration is loaded.

`StartAnnouncements` first calls `StopAnnouncements`. This one line is the cleanup rule: **stop the old timer before you start a new one**. Then it returns early if the feature is disabled or the list is empty. It resets `nextIndex` to 0 and starts the timer: `timer.Every(config.IntervalSeconds, SendNextAnnouncement)`. The second argument is the name of a method used as the action. Because `SendNextAnnouncement` takes no inputs and returns nothing, it fits. The result of `Every` is saved in `announceTimer`, which is what makes later cleanup possible.

`StopAnnouncements` calls `announceTimer.Destroy()` when a timer exists, then sets the field to `null`. Destroying stops all future runs.

`SendNextAnnouncement` is what runs every interval. It re-checks that the list still has items, wraps `nextIndex` back to 0 when it reaches the end (this is the rotation), reads the message, adds 1 to the index, and uses the same loop as [lesson L031](Academy-L031-Server-broadcasts) to send it to every connected player.

`Unload` calls `StopAnnouncements`. This is the third place the timer is stopped, and the one that people forget. The sources say Oxide itself destroys timers owned by an unloaded plugin, but explicit cleanup is clearer, works for Carbon too, and is required for timers you replace while the plugin is running.

## Expected behavior

If the plugin loads you should see a warning that a configuration file was created (the first time only) and no errors. After the interval, every connected player should receive the first message with a blue `[Server]` label, then the second after another interval, then the third, then the first again.

After reloads you should still see exactly one message per interval. With an interval below 30 seconds in the file, you should see a warning and a 30 second rhythm. With an empty list you should see the warning "There are no messages to announce" and no announcements at all. If nobody is online nothing is sent, but the rotation keeps moving, so the next announcement may be a later one in the list.

## Common mistakes

- **Not keeping the timer.** Writing `timer.Every(60f, Send);` without saving the result means you cannot stop it later.
- **Starting a new timer without stopping the old one.** Each reload or restart then adds another repeating timer, and messages multiply.
- **Not cleaning in `Unload`.** On frameworks where the timer is not automatically destroyed this leaves running code that points to a dead plugin.
- **An interval of zero or negative.** It can flood players or behave unpredictably. Clamp it.
- **Indexing past the end.** `config.Messages[nextIndex]` with an index equal to the count raises an error. Wrap the index as the example does.
- **Forgetting that the list can change.** If the configuration is reloaded and the list shrinks, a stored index may now be too large; the example re-checks each time.
- **Starting the timer in `Init`.** The configuration and server may not be ready. Use `OnServerInitialized`.

## Troubleshooting

**Announcements appear twice.** Two timers are running. Check that `StartAnnouncements` calls `StopAnnouncements` first and that `announceTimer` is set to the new timer.

**Nothing is announced.** Check `"Enabled"`, that the list has messages, and look for the empty-list warning. Make sure players are connected, and wait a full interval.

**The interval does not change after editing.** Reload the plugin; the timer was created with the old value.

**The list grows with duplicate default messages.** `ObjectCreationHandling.Replace` is missing from the `JsonProperty` of the list.

**An error about `Timer` being ambiguous.** A using line such as `using System.Threading;` or `using System.Timers;` brings in other types named `Timer`. Remove it, or write `Oxide.Plugins.Timer` in full.

**Messages come in a different order after a reload.** `nextIndex` is reset to 0 on each start; this is by design.

## Security considerations

Timers run code with no player present to check, so nobody can be asked for permission. Make sure the code is safe by design.

**Naive version.**

*Fragment, not a complete file:*

```csharp
private void OnServerInitialized()
{
    timer.Every(config.IntervalSeconds, () =>
    {
        foreach (BasePlayer target in BasePlayer.activePlayerList)
        {
            target.ChatMessage(config.Messages[nextIndex++]);
        }
    });
}
```

**Why it is unsafe.** The timer is never stored, so it cannot be stopped; every reload adds one more and the server is flooded. The interval comes straight from a file, so `0` or a negative number makes a flood. The list can be empty or the index can run past the end, which raises an error inside every tick, filling the log, and the index even moves once per player. It does not check for `null` players. In short, a small mistake in a text file becomes a denial of service that you cannot switch off without unloading the plugin.

**Safer version** (the example): a floor on the interval, the timer stored and destroyed, the list and index checked on every run, and nothing in the message coming from players. Because announcement text comes from the owner's configuration, not from players, formatting tags there are the owner's choice. If you ever let a player-written line enter an announcement (for example a "message of the day" a player can set), clean it as in [lesson L031](Academy-L031-Server-broadcasts).

> **Security:** Any repeating action needs a minimum interval, a way to stop it, and checks inside the callback, because it runs without anyone watching.

## Performance considerations

A repeating timer is cheap: the work happens once per interval, not on every frame. The cost of one announcement is one chat message per online player. At one announcement every five minutes that is negligible even with hundreds of players.

The real performance risks are leaks. A timer you never stop keeps running and keeps the plugin object alive. Reload ten times without cleanup and ten timers fire together. That is why the plugin destroys the old timer before creating a new one, and in `Unload`.

Timer callbacks run on the main thread, the same thread as the game, so keep them short. Do not read files or do web requests inside the callback without care. Avoid very short intervals; the minimum of 30 seconds in this plugin is also a performance guard.

## Practice exercises

1. Change the default interval to 120 seconds and the minimum to 60. What happens to a file that says 90?
2. Add a fourth default message and delete the config file to see it appear.
3. Add a setting `"Random order"` (default `false`). When `true`, pick a random message instead of the next one, using `UnityEngine.Random.Range(0, config.Messages.Count)`.
4. Add a command `/announce_next` that sends the next message immediately without waiting. Think about whether it needs a permission and why.
5. Use `timer.Once` to send a one-off message 20 seconds after the plugin starts, and make sure it is stopped in `Unload` too.

## Exercise solutions

<details>
<summary>Solution 1</summary>

Change the field default to `300f` to `120f` and the constant `MinimumInterval` to `60f`. A file value of 90 is above the new minimum, so it is accepted and used as is. A file value of 45 would be raised to 60 with a warning. Existing files keep their old value until edited, because a file wins over the code default.

</details>


<details>
<summary>Solution 2</summary>

Add a string to the list in the field initialiser. The old file still has the old list, so delete it (or edit it by hand) and reload to see the new list written.

</details>


<details>
<summary>Solution 3</summary>

Add `[JsonProperty("Random order")] public bool RandomOrder = false;`. In `SendNextAnnouncement`, replace the index choice with `int index = config.RandomOrder ? UnityEngine.Random.Range(0, config.Messages.Count) : nextIndex;`. `Random.Range` with whole numbers excludes the upper end, which suits list counts. Only advance `nextIndex` in the ordered case. Write the full name `UnityEngine.Random` to avoid a clash with `System.Random`.

</details>


<details>
<summary>Solution 4</summary>

Add a `[ChatCommand("announce_next")]` method with the usual three parameters. Check a permission first (register `autoannouncements.admin` in `Init` and test it with `permission.UserHasPermission`), then call `SendNextAnnouncement();`. It needs a permission because otherwise any player can make the server broadcast and skip ahead in the rotation.

</details>


<details>
<summary>Solution 5</summary>

Store the result in a second field, `private Timer welcomeTimer;`, in `OnServerInitialized` call `welcomeTimer = timer.Once(20f, () => Puts("Announcements are running."));` and in `Unload` call `welcomeTimer?.Destroy();`. Setting a field to the result of a timer is what lets you cancel it.

</details>


## Knowledge check

**Question:** What is the main risk of starting timer.Every without keeping the returned Timer?

- The timer never runs
- You cannot stop it, so reloads can leave several timers running
- It only runs once
- The server refuses the plugin

<details>
<summary>Show the answer</summary>

**Answer:** You cannot stop it, so reloads can leave several timers running

Destroy is called on the Timer object, so you must store it.

</details>


**Question:** Where should the old timer be stopped?

- Only in Init
- Before starting a new one, and in Unload
- Never, Oxide always handles it
- Only when a player leaves

<details>
<summary>Show the answer</summary>

**Answer:** Before starting a new one, and in Unload

Stopping before restarting prevents duplicates; Unload cleans up when the plugin ends, which matters on every framework.

</details>


**Question:** What does ObjectCreationHandling.Replace do for the message list?

- Makes the list in the file replace the default list instead of adding to it
- Deletes the file
- Sorts the list
- Sends the list to players

<details>
<summary>Show the answer</summary>

**Answer:** Makes the list in the file replace the default list instead of adding to it

Without it the defaults and the file's items can be combined, repeating defaults on each load.

</details>


**Question:** Why does the plugin enforce a minimum interval?

- Timers cannot be shorter than 30 seconds
- A tiny or zero value from a file would flood players and waste server time
- The minimum is required by Oxide
- To save the config file

<details>
<summary>Show the answer</summary>

**Answer:** A tiny or zero value from a file would flood players and waste server time

Configuration is input; an unreasonable value must not become a spam loop.

</details>


## Further reading

- [Oxide timers guide](https://docs.oxidemod.com/guides/developers/timers) - Every, Once, Repeat and when timers are destroyed.
- [Oxide plugin timers source](https://github.com/OxideMod/Oxide.CSharp/blob/develop/src/PluginTimers.cs) - the wrapper that passes your plugin as the owner.
- [Carbon timers](https://carbonmod.gg/devs/features/timers) - Carbon's version, including Every and Destroy.
- [Oxide data storage](https://docs.oxidemod.com/guides/developers/data-storage) - JsonProperty and ObjectCreationHandling for list defaults.
- [Oxide plugin lifecycle](https://docs.oxidemod.com/guides/developers/plugin-lifecycle) - why OnServerInitialized also runs after a reload.


---

← [L032 Configurable welcome messages](Academy-L032-Configurable-welcome-messages) | [L034 Complete beginner utility plugin](Academy-L034-Complete-beginner-utility-plugin) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
