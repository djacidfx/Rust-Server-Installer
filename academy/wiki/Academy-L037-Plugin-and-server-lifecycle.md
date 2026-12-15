[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L037 Plugin and server lifecycle

| | |
| --- | --- |
| Module | 5 · Hooks and game events |
| Level | Intermediate |
| Time | About 40 minutes |
| Framework | Oxide |

**What you will learn**

- Order the plugin lifecycle hooks from compile to unload
- Choose the right hook for set-up, for reading data and for cleaning up
- Explain why OnServerInitialized runs again when a plugin is reloaded on a running server
- Start a repeating timer safely and stop it when the plugin unloads

**Before you start**

- [L026 Creating an empty plugin](Academy-L026-Creating-an-empty-plugin)
- [L035 Event-driven programming](Academy-L035-Event-driven-programming)


## In plain English

A plugin is not a program that starts and stops once. It is born when its file is compiled, lives while the server runs, may be reloaded many times while the server stays up, and dies when the server shuts down or an admin unloads it. The sequence of those moments is the **lifecycle**. The framework announces most of them with **lifecycle hooks**: hooks that tell your plugin "you are being created", "you are fully loaded", "the server is ready" and "you are being removed".

Why does this matter? Because a plugin that does the right work at the wrong moment fails in confusing ways. If you try to read another plugin's data too early, it is not there yet. If you start a repeating timer and never stop it, it can keep running after you thought the plugin was gone. If you keep a list of players and the plugin is reloaded, the list is wiped unless you saved it first.

The official Oxide plugin lifecycle guide describes this order: the plugin source is compiled and validated, then `Init()` runs (the earliest moment, when other plugins are not available yet), then `Loaded()` (the recommended place to read configuration and language files, which load in the background), then `OnServerInitialized()`, and finally `Unload()` when the plugin is removed. Each of these is a method you write with that exact name, in the same way as any other hook.

There are also **server lifecycle hooks**, which are not about your plugin but about the server: `OnServerInitialized` (the server is ready), `OnServerSave` (an automatic save is starting), `OnNewSave` (a new save file, after a wipe) and `OnServerShutdown` (the server is shutting down). Together they give you reliable places to set up, save and clean up.

## Compatibility and framework notes

This lesson targets **Oxide**. The lifecycle guide and the hook list it relies on are Oxide documentation.

- **Same on Carbon (expected):** `Init`, `Loaded`, `Unload`, `OnServerInitialized` are the common names Oxide-style plugins use, and Carbon loads Oxide-style source plugins. Carbon's own documentation was not compared line by line.
- **Unverified for Carbon:** whether `OnServerSave` is called, whether Carbon destroys a plugin's timers on unload (this lesson destroys the timer explicitly so it does not matter), and the exact order relative to config loading.

> **Unverified:** The lifecycle guide mentions an `OnConfigChanged` hook and a `Shutdown` hook, but neither is in the Oxide hook index, so this lesson does not use them. Treat the guide as unreliable on those two points.

> **Unverified:** Game members such as `BasePlayer.activePlayerList` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

> **Note:** It is documented that config and language files load in the background, so read them in `Loaded()` or `OnServerInitialized()`, not in `Init()`. The Oxide source also loads config while the plugin is being set up. The precise ordering relative to `Init` is not settled in the sources used for this course, which is one more reason to follow the documented advice.

## Step by step

### Step 1: Draw the timeline

Before writing code, copy this timeline onto paper. It is the map for the whole lesson.

| Moment | Hook you write | What it is for |
| --- | --- | --- |
| The file is compiled and validated | none | Compile errors appear in the console |
| Plugin object created | `Init()` | Register permissions and commands, set variables. Other plugins are not available yet. An error here aborts the load. |
| Plugin registered | `Loaded()` | Read config, language and data files. An error here rolls the load back. |
| Server ready (or plugin loaded into a running server) | `OnServerInitialized(bool)` | Start timers, find other plugins, process players already online |
| Automatic save begins | `OnServerSave()` | Save your own data |
| A new save is created (wipe) | `OnNewSave(string)` | Reset data that should not survive a wipe |
| Server is stopping | `OnServerShutdown()` | Last chance to flush data |
| Plugin removed or reloaded | `Unload()` | Stop timers, release references, save data |

### Step 2: Create the file

Create `LifecycleLog.cs` in `oxide/plugins` (Carbon: `carbon/plugins`). On Windows (PowerShell):

```powershell
Set-Location "C:\RustServer\oxide\plugins"
New-Item -ItemType File -Name "LifecycleLog.cs"
```

On Ubuntu (bash):

```bash
cd ~/rustserver/oxide/plugins
touch LifecycleLog.cs
```

Paste the code from the next section and save it.

### Step 3: Load, then reload

The server compiles the file when it appears. Watch the console. Then run `oxide.reload LifecycleLog` (Carbon: `c.reload LifecycleLog`) and watch the order again.

### Step 4: Trigger a save

If you want to see `OnServerSave`, run the server's save command in the console while testing, or wait for the automatic save. The sources used for this course say the hook fires at the start of an automated save, so an admin save command may not trigger it; observe rather than assume.

### Step 5: Unload

Run `oxide.unload LifecycleLog` and read the `Unload` line. Then load it again with `oxide.load LifecycleLog`. On Carbon, use `c.unload LifecycleLog` and `c.load LifecycleLog`; check the exact spelling with Carbon's own command list on your server.

## Complete example

`LifecycleLog` prints a line at each moment and runs a heartbeat timer that is created in `OnServerInitialized` and destroyed in `Unload`. It is source-reviewed only: not compiled, not executed, not runtime-qualified.

**LifecycleLog.cs** (complete file)

```csharp
namespace Oxide.Plugins
{
    [Info("Lifecycle Log", "YourName", "1.0.0")]
    [Description("Prints a line at each stage of the plugin and server lifecycle.")]
    public class LifecycleLog : RustPlugin
    {
        private const float HeartbeatSeconds = 60f;

        private Timer heartbeat;
        private int heartbeatCount;

        private void Init()
        {
            Puts("Init: set up variables here. Other plugins are not available yet.");
        }

        private void Loaded()
        {
            Puts("Loaded: read configuration and data files here.");
        }

        private void OnServerInitialized(bool serverInitialized)
        {
            Puts($"OnServerInitialized: the server is ready (value passed in: {serverInitialized}). Players online: {BasePlayer.activePlayerList.Count}.");

            heartbeat = timer.Every(HeartbeatSeconds, () =>
            {
                heartbeatCount++;
                Puts($"Heartbeat {heartbeatCount}: {BasePlayer.activePlayerList.Count} players online.");
            });
        }

        private void OnServerSave()
        {
            Puts("OnServerSave: an automatic save is starting. Save plugin data here.");
        }

        private void OnNewSave(string strFilename)
        {
            Puts($"OnNewSave: a new save was created ({strFilename}). Reset wipe-only data here.");
        }

        private void OnServerShutdown()
        {
            Puts("OnServerShutdown: the server is shutting down.");
        }

        private void Unload()
        {
            if (heartbeat != null)
            {
                heartbeat.Destroy();
                heartbeat = null;
            }

            Puts($"Unload: the plugin is being removed after {heartbeatCount} heartbeats.");
        }
    }
}
```

## How the code works

**The fields.** `HeartbeatSeconds` is a **constant** (`const`): a value that is fixed when the code is written and cannot change. Putting a number into a named constant means that the only place to edit it is one line, and the name explains its meaning. `Timer heartbeat` is a field that will hold a reference to the repeating timer so you can stop it later. `heartbeatCount` counts the beats.

**`Init()`.** Called first. It only prints in this example. In real plugins this is where you register permissions with `permission.RegisterPermission(...)` and set simple variables. Do not look up other plugins here; the lifecycle guide says dependencies are not available yet.

**`Loaded()`.** Called right after `Init` and just before the plugin is registered, with no parameters. This is the recommended place to read configuration, language and data files. If this method throws an exception, the plugin load is rolled back and an error appears.

**`OnServerInitialized(bool serverInitialized)`.** The documented signature has the `bool`. The sources used for this course explain that for a plugin loaded after the server has booted, Oxide calls the hook with `false`, so the value tells you whether this is a fresh server start or a late load. A parameterless `OnServerInitialized()` is also expected to be accepted, because Oxide matches arguments by count; that point is inferred. The method prints the number of players using `BasePlayer.activePlayerList`, the list of connected players. It then starts a timer.

**`timer.Every(HeartbeatSeconds, () => { ... })`.** `timer` is a ready-made field your plugin has. `Every` calls the code in the **lambda** (a small unnamed method written as `() => { ... }`) every 60 seconds until the timer is destroyed. It returns a `Timer` object that you keep in `heartbeat`. Timers created through a plugin's `timer` field are tied to the plugin, and the sources used for this course say Oxide destroys such a timer when the plugin unloads. This example still destroys it itself, which is a good habit and also works on frameworks where that behaviour is not confirmed.

**`OnServerSave()`.** Called at the start of an automated save. It takes no parameters and its return is ignored. This is a convention for saving your own data; the Oxide documentation was not confirmed to mention this convention, so treat it as practice, not rule.

**`OnNewSave(string strFilename)`.** Called when the save file does not exist, which is what happens on a wipe or a new map. Use it for data that must reset on wipe.

**`OnServerShutdown()`.** Announces that the server is stopping.

**`Unload()`.** Stops the timer. The `if (heartbeat != null)` test protects against the case where the server never became initialised (so the timer was never created). Setting `heartbeat = null` removes your reference so the object can be cleaned up.

## Expected behavior

If the plugin loads, you should see the `Init` line, then the `Loaded` line, then the `OnServerInitialized` line, in that order. The first line after compile should be `Init`. After 60 seconds a "Heartbeat 1" line should appear, and one more each minute. After `oxide.reload LifecycleLog` you should see the `Unload` line from the old copy, then the three set-up lines again from the new copy, and the heartbeat count should start again from 1. After `oxide.unload LifecycleLog` the heartbeat lines should stop. On a map wipe, `OnNewSave` should print once.

The value passed to `OnServerInitialized` on a late load, and the exact moment of the save hook relative to a manual save command, are details to observe rather than assume.

## Common mistakes

- **Doing everything in `Init`.** Reading a config value there can give you an empty or default value because config loads in the background. Move the read to `Loaded()`.
- **Looking up another plugin in `Init`.** The reference is not set yet. Do dependency checks in `OnServerInitialized` or later (the uMod approval guide asks for this too).
- **Forgetting to stop timers.** A repeating timer that survives an unload keeps calling code in a dead plugin object. Destroy it in `Unload`.
- **Assuming `OnServerInitialized` runs once.** It also runs on a runtime reload when the server is already up, so code that must run only at server boot should check the value of the parameter.
- **Writing a constructor.** The loader fails with "Main plugin class should not have a constructor defined". Use `Init`.
- **Using the hooks from the guide that are not in the index.** `OnConfigChanged` and `Shutdown` are mentioned in the guide only.
- **Misspelling `OnServerSave`.** A near miss silently never fires.
- **Saving only in `OnServerSave`.** If the plugin is unloaded between saves, data changed in the meantime is lost. Save in `Unload` too.

## Troubleshooting

| Symptom | Likely cause | What to do |
| --- | --- | --- |
| Config values are empty in `Init` | Config is still loading | Read them in `Loaded()` or `OnServerInitialized()` |
| `NullReferenceException` for a plugin reference | You used it in `Init` | Move that code to `OnServerInitialized` |
| Heartbeat continues after unload | Your plugin did not stop the timer, or the timer was not created through the plugin's own `timer` field | Create timers with `timer` and destroy them in `Unload` |
| `OnServerSave` never prints | Save command used instead of the automatic save, or the name is wrong | Wait for an automatic save and re-check the spelling |
| Two heartbeat lines per minute after reload | The old copy's timer was not destroyed | Destroy and null the timer in `Unload` |
| The plugin loads then disappears | An exception in `Init` or `Loaded` rolled the load back | Read the error in the console and the log files |

## Security considerations

Lifecycle hooks run with the plugin's full authority and often at a time nobody is watching: at server start, during a save and at shutdown. That makes them a poor place to do anything a player can influence without checks.

The naive pattern is to trust whatever a data file contains when the plugin loads:

*Fragment, not a complete file:*

```csharp
private void Loaded()
{
    // Naive: if the file is damaged or edited by mistake, this throws and the whole plugin fails to load.
    data = Interface.Oxide.DataFileSystem.ReadObject<StoredData>("LifecycleLog");
}
```

This is unsafe because the sources used for this course record that `ReadObject` throws on malformed JSON, and an exception in `Loaded` rolls the whole load back. Anyone who can write the file (a careless administrator or a bug in another tool) can stop your plugin from starting. The safer pattern wraps the read in `try`/`catch`, warns with `PrintWarning`, and falls back to an empty object. (Both fragments assume a `StoredData` class that you define yourself, and `using Oxide.Core;` at the top of the file for `Interface`; confirm the namespace in your IDE. [Lesson L059](Academy-L059-Persistent-player-data) teaches saved data files properly.)

*Fragment, not a complete file:*

```csharp
private void Loaded()
{
    try
    {
        data = Interface.Oxide.DataFileSystem.ReadObject<StoredData>("LifecycleLog");
    }
    catch (System.Exception ex)
    {
        PrintWarning($"Could not read the data file, starting empty: {ex.GetType().Name}");
        data = new StoredData();
    }
}
```

Other rules: never print secrets such as webhook addresses or passwords in a lifecycle line, because the console is also written to log files; and do not grant permissions or items in `OnServerInitialized` for every player already online unless you also guard against giving them twice on every reload.

## Performance considerations

Lifecycle hooks run rarely, so their cost is small, but the work you start from them continues. A repeating timer adds a small cost every time it fires; keep a timer's callback short and use the longest interval that does the job. Everything runs on the main thread, so a heartbeat that reads a large file every minute causes a visible hiccup every minute.

Do not do heavy work in `OnServerSave`. The save is already one of the busiest moments of the server, and a slow handler lengthens it. Keep data you need on save small, and write to disk once rather than once per player. Remember that `OnTick` and `OnFrame` are also in the server hook list, but they fire constantly and are not lifecycle hooks; do not use them for a task a 60-second timer can do.

## Practice exercises

1. Change the heartbeat so that it prints only when at least one player is online.
2. Add a field `loadedAt` of type `System.DateTime`, set it in `Loaded()`, and print how long the plugin has been loaded in each heartbeat.
3. Use the `bool serverInitialized` parameter to print "fresh server start" or "plugin loaded later" and explain how you decided which value means which.
4. Move the timer creation from `OnServerInitialized` to `Init`. Reload the plugin and describe what you expect to go wrong or right, then check the console.
5. Write a plan (no code needed) for a plugin that stores a kill counter and must keep it across restarts but reset it on a wipe. Name the hooks you would use to load, save and reset it.

## Exercise solutions

<details>
<summary>Solution 1</summary>

Test the count before printing:

*Fragment, not a complete file:*

```csharp
heartbeat = timer.Every(HeartbeatSeconds, () =>
{
    int online = BasePlayer.activePlayerList.Count;
    if (online == 0)
    {
        return;
    }

    heartbeatCount++;
    Puts($"Heartbeat {heartbeatCount}: {online} players online.");
});
```
`return;` inside the lambda ends only that one run of the callback.

</details>


<details>
<summary>Solution 2</summary>

*Fragment, not a complete file:*

```csharp
private System.DateTime loadedAt;

private void Loaded()
{
    loadedAt = System.DateTime.UtcNow;
}

// inside the heartbeat lambda
System.TimeSpan age = System.DateTime.UtcNow - loadedAt;
Puts($"Heartbeat {heartbeatCount}: loaded for {age.TotalMinutes:F0} minutes.");
```
Subtracting two dates gives a `TimeSpan`; `TotalMinutes` is a number and `:F0` formats it with no decimals.

</details>


<details>
<summary>Solution 3</summary>

The sources used for this course say that a plugin loaded after boot receives `false`; a normal start passes the value the server provides. The hook list does not promise that `true` means a fresh start, so print the raw value and compare it against what you see: restart the server and note the value, then reload the plugin and note the value. Base your text on what you observe. Example:

*Fragment, not a complete file:*

```csharp
private void OnServerInitialized(bool serverInitialized)
{
    Puts(serverInitialized ? "OnServerInitialized: server start." : "OnServerInitialized: plugin loaded into a running server.");
}
```
This interpretation of the parameter is inferred, which is why it is worth confirming on a development server.

</details>


<details>
<summary>Solution 4</summary>

At the moment `Init` runs the server may not be initialised, so a timer created there can begin counting before players can be online; the line that reads `BasePlayer.activePlayerList` may also run before the list is ready. Creating the timer in `OnServerInitialized` makes sure it starts when the server is ready, and it also starts on a reload into a running server. Observe your own console before trusting this answer.

</details>


<details>
<summary>Solution 5</summary>

Load in `Loaded()` (wrap the read in `try`/`catch`), save in `OnServerSave()` and `Unload()`, and reset the counter in `OnNewSave(string strFilename)`, which fires when a new save file is created. Because `OnServerShutdown()` is also available, you could flush there too. State clearly that saving in `Unload` protects you from losing data on a reload between saves.

</details>


## Knowledge check

**Question:** In what order are the main plugin lifecycle hooks called when a plugin loads?

- `OnServerInitialized`, `Loaded`, `Init`
- `Init`, `Loaded`, `OnServerInitialized`
- `Loaded`, `Init`, `Unload`
- `Unload`, `Init`, `Loaded`

<details>
<summary>Show the answer</summary>

**Answer:** `Init`, `Loaded`, `OnServerInitialized`

The lifecycle guide lists Init, then Loaded, then OnServerInitialized.

</details>


**Question:** Where should a plugin read its configuration according to the guide?

- In `Init()`, because it is the earliest hook
- In `Loaded()` or `OnServerInitialized()`, because config and language files load in the background
- In `Unload()`
- In `OnServerSave()`

<details>
<summary>Show the answer</summary>

**Answer:** In `Loaded()` or `OnServerInitialized()`, because config and language files load in the background

Reading in Init can see data that is not loaded yet.

</details>


**Question:** You reload a plugin on a running server. Which statement is correct?

- `OnServerInitialized` does not run because the server is already initialised
- `OnServerInitialized` runs on the new copy, so set-up code there also runs on reloads
- `Init` is skipped
- `OnNewSave` runs

<details>
<summary>Show the answer</summary>

**Answer:** `OnServerInitialized` runs on the new copy, so set-up code there also runs on reloads

The guide says OnServerInitialized is also called on a runtime reload if the server is already booted.

</details>


**Question:** Why do you destroy your timer in `Unload`?

- Because timers are illegal
- Because C# requires it
- So a repeating callback does not keep running after the plugin is gone, and so it does not depend on framework behaviour you have not confirmed
- To make the timer faster

<details>
<summary>Show the answer</summary>

**Answer:** So a repeating callback does not keep running after the plugin is gone, and so it does not depend on framework behaviour you have not confirmed

A leftover timer can keep calling code in a removed plugin; stopping it explicitly is safe on every framework.

</details>


## Further reading

- [Oxide plugin lifecycle guide](https://docs.oxidemod.com/guides/developers/plugin-lifecycle): the official order of Init, Loaded, OnServerInitialized and Unload.
- [Oxide server lifecycle guide](https://docs.oxidemod.com/guides/developers/server-lifecycle): what happens at server start and shutdown, and the connection hooks.
- [Oxide hook index](https://docs.oxidemod.com/hooks/index): confirm each server hook (OnServerSave, OnNewSave, OnServerShutdown) before using it.
- [Oxide timers guide](https://docs.oxidemod.com/guides/developers/timers): how once, repeating and destroyed timers behave.
- [Oxide plugin guidelines](https://docs.oxidemod.com/guides/developers/plugin-guidelines): the guidance on cleanup, logging and avoiding blocking work.


---

← [L036 Finding and interpreting hook documentation](Academy-L036-Finding-and-interpreting-hook-documentation) | [L038 Player connections and disconnections](Academy-L038-Player-connections-and-disconnections) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
