[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L091 Hook debugging and plugin conflicts

| | |
| --- | --- |
| Module | 11 · Security and troubleshooting |
| Level | Advanced |
| Time | About 45 minutes |
| Framework | Oxide |

**What you will learn**

- Explain what the Oxide message "resulted in a conflict" means and when it is and is not logged
- Isolate a conflicting or slow plugin by unloading and reloading one plugin at a time
- Read the hook timing warning and decide what to do about it
- Add temporary, privacy-safe tracing to a hook and remove it afterwards
- State what is and is not known about the Carbon profiler

**Before you start**

- [L044 Hook return values and plugin conflicts](Academy-L044-Hook-return-values-and-plugin-conflicts)
- [L090 Runtime exceptions](Academy-L090-Runtime-exceptions)
- [L106 Manual test plans and bug reports](Academy-L106-Manual-test-plans-and-bug-reports)


## In plain English

A **hook** is a named method that Oxide or Carbon calls when something happens in the game, such as a player connecting or an entity taking damage. Any number of plugins can implement the same hook. When the game reaches that event, the framework calls every plugin that has a matching method, one after another. Most of the time this works quietly. Two things go wrong often enough that every plugin author should know how to handle them:

1. **Conflicts.** Two plugins disagree. One returns "block this" and another returns "allow this" for the same event. Only one answer can win.
2. **Slowness.** A hook method takes too long. Hooks run on the server's main thread, the same thread that moves players and runs the game, so a slow hook makes everything wait.

**Debugging** means finding the cause of a fault by looking at evidence and removing possibilities. This lesson teaches a method, not luck: read the warning, find which plugins are involved, take them out of the picture one at a time (this is sometimes called **bisecting**, meaning halving the possibilities until one is left), and confirm the fix.

Two words to fix in your mind:

- **Return value:** the result a method hands back to whoever called it. For many hooks the return value is the plugin's vote on what should happen.
- **Null:** the value meaning "no answer". Returning nothing from a hook (`null`, or having a `void` method) means "I have no opinion".

[Hook return values and plugin conflicts](Academy-L044-Hook-return-values-and-plugin-conflicts) explained the rules; this lesson shows how to debug them when they bite.

## Compatibility and framework notes

This lesson targets Oxide mainly, with Carbon notes where the sources say something.

**What Oxide does (from the Oxide.Core source on `develop`):**

- A hook call runs the method in every subscribed plugin, in order. It does not stop at the first plugin that returns something. The call's result is the value from the **last** plugin that returned non-null.
- If two or more plugins returned non-null for the same call and the values differ, Oxide logs a warning with this shape: `Calling hook {hook} resulted in a conflict between the following plugins: {Plugin - value (TypeName), ...}`. The braces here are the placeholders in the source; the real message shows the hook name and each plugin's name, value and type. The losing plugins are listed and the winning (last) plugin comes at the end with its value.
- Two plugins that both return `false` do **not** conflict, because the values are equal. A conflict is logged only when at least two plugins returned non-null.
- What a returned value *does* depends on the hook. Some hooks cancel on any non-null value. Some honour only a `bool`. Some replace a value. Never assume "false blocks and true allows"; read the row for your hook in the hook documentation and in the Academy's hook reference.
- The core also logs a timing warning when a plugin's hook takes noticeable time. Its shape is `Calling 'hook' on 'Name vX' took Nms`, and it includes averages. The threshold was not confirmed.

**Carbon:** Carbon is described as fully compatible with Oxide plugins, but Carbon's own docs and source were not checked for a conflict warning or timing warning. Carbon fires only the hooks plugins use (dynamic patching), can fetch hook updates at boot, and has a built-in profiler (see below).

> **Unverified:** whether Carbon logs a hook-conflict message like Oxide's, or a hook timing warning, was not confirmed. Do not assume Carbon prints either. Verify on your build.

> **Unverified:** the hook names in the examples (`OnPlayerConnected`, `OnPlayerDisconnected`, `CanWearItem`) are taken from the Academy's hook reference. Game members such as `BasePlayer`, `Item` and `PlayerInventory` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

## Step by step

### A. When a feature stops working and you suspect a conflict

1. **Check the console and log for the warning text.** Search for the words `resulted in a conflict`. The line names the hook and the plugins involved. Write down the hook name and every plugin listed.

   Windows (PowerShell), from the server folder:

   ```powershell
   Select-String -Path .\oxide\logs\* -Pattern "resulted in a conflict"
   ```

   Ubuntu (bash), from the server folder:

   ```bash
   grep -rn "resulted in a conflict" oxide/logs/
   ```

   On Carbon search `carbon/logs` instead; remember that Carbon may not print this message.

2. **Look up the hook.** In the hook documentation find the hook's row and read what a non-null return does. If the hook cancels on any non-null value, then a plugin returning `true` can block the action just as much as one returning `false`.

3. **Read the plugins' code or descriptions** to see which of them implement that hook and what they return. If you wrote one of them, check every `return` in the method. A stray `return true;` where you meant `return null;` is a very common cause.

4. **Bisect the plugins.** Take the suspect plugins out one at a time and retest. Unload one plugin:

   - Oxide: `oxide.unload PluginName`
   - Carbon: the documented commands include `c.unload PluginName`, `c.load PluginName`, `c.reload PluginName` and `c.plugins`. Use `c.unload` to remove one plugin for the test. If you prefer to keep the plugin out across restarts, move its file out of `carbon/plugins` (step 5 shows how); with `ScriptWatchers` on, Carbon notices the file has gone.

   Retest the failing action. If the problem vanishes, that plugin is part of the cause. Load it again with `oxide.load PluginName` (on Carbon, move the file back) and try another.

5. **If many plugins are involved, halve the list.** Move half of the plugin files out of the plugins folder, restart or let the watcher unload them, test, and then either restore them or move the other half. After four or five rounds you narrow dozens of plugins to one or two.

   Windows (PowerShell):

   ```powershell
   New-Item -ItemType Directory -Force .\plugins-disabled | Out-Null
   Move-Item .\oxide\plugins\PluginA.cs .\plugins-disabled\
   Move-Item .\oxide\plugins\PluginB.cs .\plugins-disabled\
   ```

   Ubuntu (bash):

   ```bash
   mkdir -p plugins-disabled
   mv oxide/plugins/PluginA.cs plugins-disabled/
   mv oxide/plugins/PluginB.cs plugins-disabled/
   ```

   Use `carbon/plugins` on Carbon. Move files back the same way to restore them.

6. **Reload one plugin at a time after any change.** Use `oxide.reload PluginName` (or `c.reload PluginName`) on just the plugin you edited. Reloading everything at once hides which change helped.

7. **Decide on the fix.** For your own plugin, change what it returns so that it does not vote when it has no opinion. For someone else's plugin, report the conflict to its author with a bug report ([Manual test plans and bug reports](Academy-L106-Manual-test-plans-and-bug-reports)), or choose which plugin you want to keep. You cannot choose a winner by file name: the winner is the last plugin that returned non-null, and no source promises a stable order.

### B. When a hook is slow

1. **Read the timing warning.** It names the plugin and its version, the hook and how many milliseconds it took. Find that hook in the plugin.
2. **Add temporary measurement** with the example plugin below, or log time with `System.Diagnostics.Stopwatch` inside the hook.
3. **Look for the usual causes:** a loop over every player or entity inside a hook that fires often, reading or writing a file, building strings in a tight loop, and calling another plugin in a loop.
4. **Fix, retest and remove the tracing.**

## Complete example

`HookTrace.cs` is a small diagnostic plugin for Oxide-style plugins (also loadable by Carbon). It registers one permission, lets a permitted player switch tracing on and off with a chat command, and measures how long its own `OnPlayerConnected` and `OnPlayerDisconnected` handlers take. It deliberately logs no player names or ids. It is source-reviewed only: not compiled, not executed, not runtime-qualified.

**HookTrace.cs** (complete file)

```csharp
using System.Diagnostics;

namespace Oxide.Plugins
{
    [Info("HookTrace", "WildCat Studio", "1.0.0")]
    [Description("Temporary tracing for hook debugging. Remove when finished.")]
    public class HookTrace : RustPlugin
    {
        private const string UsePermission = "hooktrace.use";
        private const long SlowMilliseconds = 5;

        private bool verbose;
        private int connectCount;
        private int disconnectCount;

        private void Init()
        {
            permission.RegisterPermission(UsePermission, this);
        }

        private void OnServerInitialized()
        {
            Puts("HookTrace ready. Verbose logging is off.");
        }

        private void OnPlayerConnected(BasePlayer player)
        {
            Stopwatch watch = Stopwatch.StartNew();

            connectCount++;
            if (verbose)
            {
                Puts("OnPlayerConnected called. Connects so far: {0}", connectCount);
            }

            watch.Stop();
            ReportIfSlow("OnPlayerConnected", watch.ElapsedMilliseconds);
        }

        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            Stopwatch watch = Stopwatch.StartNew();

            disconnectCount++;
            if (verbose)
            {
                Puts("OnPlayerDisconnected called. Disconnects so far: {0}", disconnectCount);
            }

            watch.Stop();
            ReportIfSlow("OnPlayerDisconnected", watch.ElapsedMilliseconds);
        }

        private void ReportIfSlow(string hookName, long milliseconds)
        {
            if (milliseconds >= SlowMilliseconds)
            {
                PrintWarning("HookTrace: " + hookName + " handler took " + milliseconds + " ms");
            }
        }

        [ChatCommand("hooktrace")]
        private void CmdHookTrace(BasePlayer player, string command, string[] args)
        {
            if (player == null)
            {
                return;
            }

            if (!permission.UserHasPermission(player.UserIDString, UsePermission))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            if (args == null || args.Length < 1)
            {
                player.ChatMessage("Usage: /hooktrace <on|off|status>");
                return;
            }

            string option = args[0].ToLowerInvariant();

            if (option == "on")
            {
                verbose = true;
                player.ChatMessage("HookTrace verbose logging is on.");
            }
            else if (option == "off")
            {
                verbose = false;
                player.ChatMessage("HookTrace verbose logging is off.");
            }
            else if (option == "status")
            {
                player.ChatMessage("Verbose: " + verbose + ". Connects: " + connectCount + ". Disconnects: " + disconnectCount + ".");
            }
            else
            {
                player.ChatMessage("Usage: /hooktrace <on|off|status>");
            }
        }
    }
}
```

The next fragment shows the shape of a conflict. It is not a file to save. Two different plugins subscribe to the same hook that honours a `bool` result (the hook reference lists `CanWearItem` as one of these):

*Fragment, not a complete file:*

```csharp
// In plugin A: a plugin that forbids a rule-breaking item.
private object CanWearItem(PlayerInventory inventory, Item item, int targetSlot, BasePlayer player)
{
    if (IsRestricted(item))
    {
        return false;   // vote: deny
    }
    return null;        // no opinion
}

// In plugin B: a plugin that wants to allow everything for VIPs.
private object CanWearItem(PlayerInventory inventory, Item item, int targetSlot, BasePlayer player)
{
    if (IsVip(player))
    {
        return true;    // vote: allow
    }
    return null;
}
```

If both plugins return non-null for the same call (a VIP wears a restricted item), Oxide logs a conflict, and the last plugin to answer wins. If plugin B had returned `true` for everyone on every call, it would drown out plugin A's votes whenever it ran later. Returning `null` when you have no opinion is the habit that prevents most conflicts.

## How the code works

- **`using System.Diagnostics;`** gives access to `Stopwatch`, a built-in timer for measuring short intervals.
- **`Init()`** registers the permission `hooktrace.use`. The name starts with the lower-case plugin name and a dot, as Oxide expects; otherwise Oxide logs a "Missing plugin name prefix" warning.
- **`OnServerInitialized()`** runs once the server is up and prints a ready message with `Puts`.
- **`OnPlayerConnected` and `OnPlayerDisconnected`** are hooks. The first receives the `BasePlayer` who connected; the second also receives a text reason. Both return nothing (`void`), so they cast no vote and cannot cause a conflict. Each starts a `Stopwatch`, counts the event, optionally prints a line, stops the stopwatch and reports if it took five milliseconds or more.
- **`ReportIfSlow`** writes a warning with `PrintWarning` only when the handler was slow, so the console is quiet in normal use.
- **`/hooktrace`** is a chat command. It first checks that the player has the permission with `permission.UserHasPermission`, then checks that an argument exists, then compares it case-insensitively with `on`, `off` or `status`. Anything else prints the usage line.
- The plugin deliberately never prints `player.displayName` or `player.UserIDString`, so a log copied into a bug report does not expose players.

## Expected behavior

If the plugin loads, you should see a ready message in the console. After granting the permission, for example with `oxide.grant user <name> hooktrace.use` (Carbon: `c.grant user <name> hooktrace.use`), the player should be able to type `/hooktrace on`, then connect and disconnect with another account, and see counted lines in the console. `/hooktrace status` should show the current switch and the counts. A player without the permission should be refused. With normal use you should not see the slow warning, because the handlers do almost nothing; if you add heavy work inside them, the warning should appear.

If two plugins return different non-null values for a hook, you should see Oxide's conflict warning naming the hook and plugins. If you reproduce a conflict on Carbon and no such message appears, that is an open question in this lesson and worth recording.

## Common mistakes

- **Returning `true` or `false` from every call.** A plugin that returns a value even when it has no opinion overrides plugins that load before it. Return `null` unless you mean to decide.
- **Believing `false` always means "block".** For some hooks any non-null value cancels the action, including `true`. For others only a `bool` counts. Read the hook's row.
- **Declaring the wrong parameters.** A hook method runs only if its name and parameters match what the framework calls. A typo in the name or an extra parameter means the hook silently never fires. The documented parameter lists can differ from what is really passed for a few hooks (for example `OnPlayerAttack` and `OnLootEntity`), so check a mature plugin or the injected code when something does not arrive.
- **Using a hook name that does not exist.** Examples noted as non-existent: `OnPlayerWounded` (use `OnPlayerWound`), `OnCropGather`, `OnBuildingBlockUpgrade` and `OnTeamInvite` (use `OnTeamMemberInvite`). Names beginning with `I` such as `IOnServerShutdown` are internal hooks and are not called in plugins.
- **Changing many plugins at once while debugging.** You learn nothing from a fix you cannot attribute.
- **Leaving tracing code in a release.** `HookTrace` is for a development server. Per-call logging in a busy hook costs time and fills logs.
- **Assuming two plugins that both return `false` conflict.** Equal values do not trigger the warning; the warning is for different values.
- **Ignoring warnings because the server runs.** A conflict or slow hook warning is an early signal. Fix it before it becomes a player complaint.

## Troubleshooting

| Symptom | Likely cause | What to try |
| --- | --- | --- |
| Feature works with one plugin but not both | The two plugins vote differently on one hook | Search for the conflict text; unload one at a time |
| No conflict message, but the result is still wrong | Both plugins returned the same value, or only one returned non-null, or the hook takes a different path than you think | Add temporary `Puts` lines, or use `HookTrace`-style tracing in the suspect hook; read the hook's return rules |
| Hook never fires | Name or parameters do not match what the framework calls, or (on Carbon, which patches hooks dynamically) the hook is missing or differs on your build | Compare the signature with the hook docs and check the plugin loaded without errors |
| Console shows "took N ms" warnings for one plugin | That plugin's handler does expensive work | Profile the handler; move heavy work off hot paths; see the performance section |
| Behaviour changed after a boot with no plugin change | On Carbon, hook updates can be fetched at boot; on both, a Rust update may change a hook's patch point | Note the Carbon and Rust build in your bug report; re-read the hook entry |
| Reloading one plugin fixes the problem temporarily | State inside a plugin or in another plugin is out of date | Use `oxide.reload` on the plugin that holds the stale state; consider whether `Unload` clears its state properly |

Two more helpers: Oxide's `OnPluginLoaded(Plugin plugin)` hook tells you when any plugin loads, which helps when a conflict starts only when a certain plugin is added. Carbon lists a core command set that includes `c.plugins`, `c.plugininfo` and `c.plugincmds`; run them without arguments to see what they print on your build.

### Carbon's profiler

Carbon describes a built-in profiler. What is known is limited: Carbon's documentation has a Profiler topic marked "Mono"; its distribution includes a `Carbon.Profiler.dll`; its configuration has a `Profiler` section and a separate `config.profiler.json` file in the `carbon` folder; and the release notes mention a profiler build that works on vanilla and Oxide servers. The Facepunch wiki also lists a Profiler page for Rust modding.

> **Unverified:** the profiler's commands, its output, how to start or stop it, or its performance overhead were not confirmed. Read Carbon's Profiler documentation page before relying on it, and do not assume it can measure a single plugin's hook cost until you have confirmed that on your build.

## Security considerations

Hook debugging touches security because hooks decide what players may do.

**Naive version:** a plugin adds a debugging hook that returns a value to "make it work" and ships it.

*Fragment, not a complete file:*

```csharp
private object CanWearItem(PlayerInventory inventory, Item item, int targetSlot, BasePlayer player)
{
    return true;   // "temporary fix" left in the released plugin
}
```

**Why it is unsafe:** for a hook that honours a `bool`, `true` forces the action to be allowed. Because the winner is the last plugin that returns non-null, this plugin could override another plugin whose job is to forbid items. A rule that protects your server (a restriction, a PvE guard) silently stops working, and the conflict warning may be buried in a log nobody reads.

**Safer version:** return `null` unless the plugin truly means to decide, and decide only for the cases it is responsible for. If a debug aid must return something, gate it behind a permission and a development-only switch, and never ship it.

Further points:

- **Gate debug commands behind a permission**, as `/hooktrace` does. A debug command open to everyone lets any player turn on logging and flood the console.
- **Do not log player names, ids or addresses** in trace output. Logs get pasted into support threads. The example logs only counts.
- **Treat another plugin's return value as untrusted when you call it.** If you use `Call` on another plugin and trust its answer for a security decision, a faulty or malicious plugin controls your decision.
- **Do not unload security plugins to "test"** on a live server; restrictions disappear while it is unloaded.

## Performance considerations

- **Hooks run on the main thread.** A slow hook delays the whole server tick, so ten milliseconds in a hook that runs every hit or every player tick is a visible stutter.
- **Know the hot hooks.** The [hook reference](Academy-Reference-Hooks) marks some as running per tick, per hit, per entity or per item operation, including `OnPlayerInput`, `OnEntityTakeDamage`, `OnPlayerAttack`, `CanNetworkTo`, `OnEntitySpawned`, `OnItemAddedToContainer` and `OnMaxStackable`. Keep their bodies tiny: return early, avoid allocation, avoid logging and avoid LINQ. Do not trace them with per-call `Puts`.
- **Subscribe only to hooks you need.** On Oxide, a plugin is called only for hooks it implements, but implementing a hot hook has a real cost across the whole server.
- **Measure, then change.** `Stopwatch` costs very little, but taking a time reading in a very hot hook is itself a cost. Use it briefly.
- **Do not log inside loops.** One line per item can mean thousands of lines in one tick.
- **Remove tracing afterwards.** Leftover counters and `Puts` calls add up across many plugins.
- **Carbon's claim of firing only needed hooks** is Carbon's own description, and no independent measurement was found. Do not rely on it for planning.

## Practice exercises

1. Save `HookTrace.cs` on a development server, grant yourself `hooktrace.use`, and use `/hooktrace on` and `/hooktrace status` while a second account joins and leaves. Write down what you see.
2. Change `SlowMilliseconds` to `0`, reload, and connect again. Explain what you see and why this setting is only for experiments.
3. Write the conflict-causing pair from the fragment as two complete plugins (invent the helper methods) and explain which one wins when a VIP wears a restricted item.
4. Describe how you would bisect eight plugins to find the one causing a problem. State the number of test rounds you would expect.
5. Open the hook documentation for a hook you use. Write down what a `null`, a `true` and a `false` return each do, using only what the documentation or the Academy's hook reference says.

## Exercise solutions

<details>
<summary>Solution 1</summary>

With verbose on you should see counted lines when the second account connects and disconnects, and `/hooktrace status` should print the switch and the counts. The numbers rise with each event. If nothing prints, check that you granted the permission and that the plugin loaded without error.

</details>


<details>
<summary>Solution 2</summary>

Every call takes at least zero milliseconds, so the `>=` test is always true and every connection prints a warning. The setting shows the warning path works but is unsuitable for normal use because it would flood the console.

</details>


<details>
<summary>Solution 3</summary>

Create two files, each with the usual `Info` attribute, a unique class name equal to the file name, one-line class declaration, and the matching `CanWearItem` method from the fragment (one in `PluginA`, one in `PluginB`). Replace the helper methods with real checks of your own. When both return a value for the same call, the one that answered last wins and Oxide logs a conflict; which one that is depends on call order, which you should not rely on. The robust design is for neither plugin to vote unless it is responsible for the case.

</details>


<details>
<summary>Solution 4</summary>

Halve the list. Move four plugins out and test: if the problem is gone, it is among those four; if not, it is among the other four. Repeat on the group that holds the problem. With eight plugins you need at most three rounds to find one culprit. If the problem needs two plugins together, test pairs after the halving rounds.

</details>


<details>
<summary>Solution 5</summary>

Your answer must come from the hook's row. For some hooks `null` allows and any non-null cancels; for others only `bool` counts and `true` forces allow while `false` forces deny; some replace a value. If the documentation does not state it, record that as unknown and read the hook's behaviour in a mature plugin or the decompiled code before relying on it.

</details>


## Knowledge check

**Question:** When does Oxide log "resulted in a conflict" for a hook?

- Whenever two plugins implement the same hook
- Whenever a plugin returns false
- When two or more plugins return non-null values that differ for the same call
- Only when a plugin throws an exception

<details>
<summary>Show the answer</summary>

**Answer:** When two or more plugins return non-null values that differ for the same call

Equal values do not conflict, and plugins that return null or nothing cast no vote.

</details>


**Question:** Two plugins both return `false` from the same hook call. What does Oxide log?

- A conflict warning
- No conflict warning, because the values are equal
- An exception
- A timing warning

<details>
<summary>Show the answer</summary>

**Answer:** No conflict warning, because the values are equal

A conflict needs at least two non-null results that differ.

</details>


**Question:** Which plugin's value is the call's result when several plugins return non-null?

- The first plugin that returned
- The plugin with the highest version
- The last plugin that returned non-null
- The plugin with the shortest name

<details>
<summary>Show the answer</summary>

**Answer:** The last plugin that returned non-null

Every subscribed plugin runs, and the last non-null value is what the game patch sees.

</details>


**Question:** What is the best way to find which of twelve plugins causes a problem?

- Delete all of them and reinstall
- Edit every plugin at once
- Take plugins out in halves, retest, and narrow down
- Wait for a Rust update

<details>
<summary>Show the answer</summary>

**Answer:** Take plugins out in halves, retest, and narrow down

Halving reduces the number of rounds sharply and keeps each change attributable.

</details>


**Question:** What is confirmed about the Carbon profiler?

- It has a documented command list
- Carbon has a built-in profiler, but its commands and output are unconfirmed, so you should read its page before relying on it
- It is the same as the Oxide conflict warning
- It only works on vanilla servers

<details>
<summary>Show the answer</summary>

**Answer:** Carbon has a built-in profiler, but its commands and output are unconfirmed, so you should read its page before relying on it

Its existence and files are documented, but its details are unverified.

</details>


## Further reading

- [Oxide hooks index](https://docs.oxidemod.com/hooks/): the generated list of Oxide hooks with parameters and return notes.
- [Facepunch wiki: Hooks](https://wiki.facepunch.com/rust/Hooks): a short introduction to how hooks run mod code.
- [Oxide.Core Plugin.cs](https://github.com/OxideMod/Oxide.Core/blob/develop/src/Plugins/Plugin.cs): the source where hook call timing is measured.
- [Oxide plugin lifecycle](https://docs.oxidemod.com/guides/developers/plugin-lifecycle): the order in which hooks such as `Init`, `Loaded` and `OnServerInitialized` run.
- [Oxide plugin guidelines](https://docs.oxidemod.com/guides/developers/plugin-guidelines): advice on avoiding blocking the main thread and limiting output.
- [Facepunch wiki: Carbon](https://wiki.facepunch.com/rust/Carbon): the Carbon overview page, to read alongside Carbon's own documentation.

Return to [Hook return values and plugin conflicts](Academy-L044-Hook-return-values-and-plugin-conflicts) if the rules need refreshing, or continue to [Secure commands and permissions](Academy-L092-Secure-commands-and-permissions).


---

← [L106 Manual test plans and bug reports](Academy-L106-Manual-test-plans-and-bug-reports) | [L092 Secure commands and permissions](Academy-L092-Secure-commands-and-permissions) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
