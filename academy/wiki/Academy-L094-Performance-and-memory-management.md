[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L094 Performance and memory management

| | |
| --- | --- |
| Module | 11 · Security and troubleshooting |
| Level | Advanced |
| Time | About 50 minutes |
| Framework | Oxide |

**What you will learn**

- Explain why a slow hook slows every player and which hooks run most often
- Write a hot hook that allocates nothing and returns early
- Find memory leaks caused by dictionaries, timers, event handlers and components that are never cleaned up
- Use an Unload cleanup checklist
- Measure a plugin with hook-time warnings, a stopwatch and Carbon's profiler

**Before you start**

- [L035 Event-driven programming](Academy-L035-Event-driven-programming)
- [L037 Plugin and server lifecycle](Academy-L037-Plugin-and-server-lifecycle)
- [L044 Hook return values and plugin conflicts](Academy-L044-Hook-return-values-and-plugin-conflicts)
- [L083 Timers and scheduled tasks](Academy-L083-Timers-and-scheduled-tasks)
- [L091 Hook debugging and plugin conflicts](Academy-L091-Hook-debugging-and-plugin-conflicts)
- [L092 Secure commands and permissions](Academy-L092-Secure-commands-and-permissions)


## In plain English

A Rust server repeats its work many times per second. Each repetition is called a **tick**. During a tick the server moves players, applies damage, updates animals and sends news to every connected player. Plugins add their own work to that cycle. Most plugin code runs on the **main thread**, the one worker that also runs the game. If your code takes 20 milliseconds in a place that runs a hundred times a second, the server loses two full seconds of work every second, and players feel it as lag.

So performance is not a decoration. It is part of being correct. A plugin that gives the right answer slowly is a broken plugin on a busy server.

Three ideas run through this lesson.

**Hot hooks.** A **hook** is a method in your plugin that the framework calls when something happens. A **hot** hook is one that happens very often, for example every time anything takes damage, or every time an item moves in an inventory. The cost of your method is multiplied by how often it is called.

**Allocation.** To **allocate** is to ask the computer for a new piece of memory, which happens whenever you build a text with `$"..."`, create a list, or use certain collection tricks. Memory that nobody uses any more is cleaned up by the **garbage collector**, a background process that sometimes pauses the program while it works. Many small allocations in a hot hook make those pauses more frequent, and a pause shows up as a stutter.

**Leaks.** A **memory leak** is memory that is kept although nobody needs it. In a plugin the usual cause is a collection (a list or dictionary) that only ever grows, or a timer, event or component that is created and never removed. A leak does no harm in the first hour and takes the server down on day nine.

The cure for all three is the same loop: write the plan, measure, change one thing, measure again. Do not guess.

## Compatibility and framework notes

This lesson targets Oxide, and it also applies to Carbon, with differences listed here. The example is source-reviewed only: not compiled, not executed, not runtime-qualified.

- Both frameworks run hooks and timer callbacks on the main thread. Oxide's documentation says so for coroutines and for web request callbacks, and the Academy infers it for timers.
- Oxide runs a method only if your plugin declares it, so a hook you never write costs nothing. The Oxide documentation the Academy read carries no per-hook performance warnings; the "hot" list below is the Academy's reading of where each hook is placed in the game, which is an inference.
- Carbon describes its own approach as patching only the hooks that loaded plugins use, compared with Oxide's roughly 800 hooks. That is Carbon's own statement and has not been measured independently.
- Oxide timers belong to the plugin and are destroyed when it unloads. For Carbon, timers are tracked per plugin and there is a `DestroyAll()` method, but the code path that calls it on unload was not found, so the Academy tells you to destroy your own timers on both.
- Oxide logs a warning when a hook takes noticeable time, in the form "Calling 'hook' on 'Name vX' took Nms". The thresholds were not read. Carbon has a built-in profiler (the Carbon documentation sidebar lists "Profiler (Mono)", and the configuration has a `Profiler` section and a `config.profiler.json` file). Its commands were not confirmed by the sources the Academy read, so this lesson names none. Read Carbon's own page.
- `UnityEngine.Time.realtimeSinceStartup`, `System.Diagnostics.Stopwatch` and pooling (`Pool.Get<T>()`, `Pool.FreeUnmanaged`) are not Oxide or Carbon API. Pooling is a game-assembly feature and `Pool.GetList` is not documented, so this lesson does not use it.

> **Unverified:** Game members such as `BaseCombatEntity`, `HitInfo`, `BasePlayer` and `player.userID` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies. The `OnEntityTakeDamage` signature used below matches the Oxide hook data and the Facepunch wiki.

## Step by step

1. Create `LeanStats.cs` in `oxide/plugins` (Carbon: `carbon/plugins`). The file name must equal the class name.
2. Paste the complete example below and save. The framework compiles it.
3. Read the console. You should see the plugin load with no warnings.
4. Wait about a minute. Every 60 seconds the plugin prints one line, but only when someone took damage.
5. Join the server, then cause damage to yourself in a safe way (for example, fall from a short height on a development server). Wait for the next report line.
6. Disconnect and reconnect. The plugin forgets your count when you disconnect.
7. Reload the plugin with `oxide.reload LeanStats` (Carbon: `c.reload LeanStats`). The timer should be recreated once, not twice. If you saw two report lines per minute after a reload, a timer was not destroyed (see Common mistakes).
8. Practise the measure loop. Note any "took ... ms" warnings in the console before you add the plugin, add the plugin, play for ten minutes with a few people if you can, and compare. Change one thing at a time.
9. To find out which log files exist, list the log folder. On Windows in the server folder:

```powershell
Get-ChildItem .\oxide\logs
```

and on Ubuntu:

```bash
ls -lh oxide/logs
```

On Carbon replace `oxide` with `carbon`; the `logs` folder name is inferred from Carbon's source.

## Complete example

`LeanStats` counts how many times each player was hit in the last minute and prints one summary line. It is built to be cheap: the hot hook does a type test, a dictionary lookup and an assignment, and nothing else.

**LeanStats.cs** (complete file)

```csharp
using System;
using System.Collections.Generic;
using System.Diagnostics;
using Oxide.Core;

namespace Oxide.Plugins
{
    [Info("LeanStats", "WildCat Studio", "1.0.0")]
    [Description("Teaching example: a cheap hot hook, bounded memory and a clean Unload")]
    public class LeanStats : RustPlugin
    {
        private const float FlushSeconds = 60f;
        private const double WarnMilliseconds = 5.0;

        private readonly Dictionary<ulong, int> hitsTaken = new Dictionary<ulong, int>();
        private Timer flushTimer;

        private void Loaded()
        {
            flushTimer = timer.Every(FlushSeconds, Flush);
        }

        private void Unload()
        {
            timer.Destroy(ref flushTimer);
            hitsTaken.Clear();
        }

        // HOT: called for every hit on anything. Keep it tiny.
        private object OnEntityTakeDamage(BaseCombatEntity entity, HitInfo info)
        {
            BasePlayer victim = entity as BasePlayer;
            if (victim == null)
            {
                return null;            // most hits are not on players: leave at once
            }

            ulong id = victim.userID;
            int count;
            hitsTaken.TryGetValue(id, out count);
            hitsTaken[id] = count + 1;
            return null;                // null means "no opinion": never block the damage
        }

        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            if (player != null)
            {
                hitsTaken.Remove(player.userID);
            }
        }

        private void Flush()
        {
            if (hitsTaken.Count == 0)
            {
                return;
            }

            Stopwatch watch = Stopwatch.StartNew();
            int totalHits = 0;
            int players = 0;
            foreach (KeyValuePair<ulong, int> pair in hitsTaken)
            {
                totalHits += pair.Value;
                players++;
            }
            hitsTaken.Clear();
            watch.Stop();

            Puts($"LeanStats: {totalHits} hit(s) on {players} player(s) in the last {FlushSeconds} seconds.");
            if (watch.Elapsed.TotalMilliseconds > WarnMilliseconds)
            {
                PrintWarning($"The report took {watch.Elapsed.TotalMilliseconds:F1} ms.");
            }
        }
    }
}
```

## How the code works

**Fields.** `hitsTaken` maps a player's number (`ulong`, a 64-bit whole number that holds a Steam number) to a count. It is `readonly`, which means the variable always points at the same dictionary; the dictionary's contents still change. `flushTimer` is the handle that lets the plugin stop its own timer.

**`Loaded()`.** Creates the repeating timer once. In Oxide, `timer.Every(seconds, callback)` runs until it is destroyed or the plugin unloads.

**`Unload()`.** Destroys the timer and empties the dictionary. `timer.Destroy(ref flushTimer)` destroys the timer and sets the variable to null. The explicit cleanup is a habit: it costs nothing, and it keeps the plugin correct if a framework version handles unload differently.

**`OnEntityTakeDamage`.** This is the hot hook. It receives the thing that was hit and a `HitInfo` (information about the hit). The body does the cheapest test first: `entity as BasePlayer` produces null when the target is not a player, and the method returns immediately. For a player it increments a number in the dictionary. It builds no text, creates no object, and calls no search. It returns `null`. For this hook, a non-null return blocks the damage (the Oxide hook documentation and the Facepunch wiki example both show that), so an accidental `return true;` would make everything immune.

**`OnPlayerDisconnected`.** Removes the player's entry. Without this, entries for players who left would stay until the next flush; here the flush also clears everything, so the dictionary cannot grow beyond the number of players hit in one minute.

**`Flush()`.** Runs once a minute. It loops with `foreach` over the dictionary, which does not allocate for a `Dictionary`, adds up the numbers, clears the dictionary and prints one line. The `Stopwatch` measures the flush itself, and the plugin warns if it exceeds 5 milliseconds. It is a tiny example of **self-measurement**: a plugin that tells you when it is slow.

## Expected behavior

If the plugin loads you should see no warnings at load. When players are hit, you should see at most one report line per minute, such as "LeanStats: 7 hit(s) on 2 player(s) in the last 60 seconds." If nobody took damage, there should be no line. After a reload there should be one report per minute, not two. Hook-time warnings from the framework about `OnEntityTakeDamage` should not appear for this plugin on a lightly loaded server. The exact numbers depend on your machine and on the other plugins you load. A hit from a fall should count if the game raises `OnEntityTakeDamage` for it; this was not tested.

## Common mistakes

- **Allocating on every call.** Text built with `$"..."` or `string.Format` inside a hot hook creates garbage for every hit. Build text only when you actually output it.
- **Doing searches in a hot hook.** Looping over all players, all entities or a whole list for each hit multiplies cost.
- **LINQ in hot paths.** LINQ (queries such as `.Where(...).ToList()`) creates temporary lists and objects on each call. The uMod approval guide lists heavy LINQ and frequent allocations among the things to avoid.
- **Printing a log line per event.** One line per hit floods the console and the disk.
- **A timer started in `OnPlayerConnected` and never stopped.** Each connection adds another repeating timer.
- **`timer.Every` started twice.** If `Loaded()` can run again without `Unload()` clearing the handle, you get two timers. Destroy before you create.
- **Static collections.** A `static Dictionary` outlives the plugin if the class is reloaded. The uMod approval guide asks you to clear static state in `Unload`.
- **Caching without invalidation.** A cached permission list that is never refreshed keeps trusting a player whose permission was revoked.
- **Holding on to player objects.** A list of `BasePlayer` references prevents their memory from being released after the player leaves, and the objects can become invalid. Store ids and look the player up again when needed.
- **Optimising without measuring.** A change that "feels faster" may not be.

## Troubleshooting

| Symptom | Likely cause and fix |
| --- | --- |
| "Calling 'OnEntityTakeDamage' on 'X vY' took Nms" | A slow hook body in plugin X. Look for searches, file reads, logging and web calls in that hook. |
| Server stutters every few seconds | Many small allocations in a hot hook, or one large job in a timer. Spread large jobs over several ticks. |
| Server memory grows for hours | A collection that only grows, a timer per event, or components left on players. Check each in the Unload checklist below. |
| Two reports per minute after a reload | The old timer survived. Destroy the previous timer before creating a new one. |
| Plugin is fast alone, slow with others | Several plugins subscribe to the same hot hook; the costs add up. See [Hook debugging and plugin conflicts](Academy-L091-Hook-debugging-and-plugin-conflicts). |

## Security considerations

Performance problems are also a way to harm a server. Anything a player can trigger repeatedly is a lever on your server's speed.

**Unbounded growth.** Naive:

*Fragment, not a complete file:*

```csharp
private readonly List<string> chatHistory = new List<string>();

private void OnPlayerChat(BasePlayer player, string message, Chat.ChatChannel channel)
{
    chatHistory.Add(message);       // grows without limit: a player can fill memory by typing
}
```

Unsafe because the size is controlled by players. Safe: a cap, so that old entries leave when new ones arrive.

*Fragment, not a complete file:*

```csharp
private readonly Queue<string> chatHistory = new Queue<string>();
private const int MaxHistory = 200;

private void Remember(string message)
{
    if (message.Length > 200) message = message.Substring(0, 200);   // cap each entry too
    chatHistory.Enqueue(message);
    while (chatHistory.Count > MaxHistory) chatHistory.Dequeue();
}
```

**Unbounded work.** A command that loops over every entity, every player or a number the player supplied is a weapon aimed at the main thread. Limit loop counts with fixed maximums, validate numbers as in [Secure commands and permissions](Academy-L092-Secure-commands-and-permissions), and add a cooldown.

**Unbounded loops.** `while (true)` or a loop whose exit depends on data a player controls can freeze the server. Give each loop a hard upper limit.

**Cache poisoning and stale permission.** Naive: caching "this player may use /kit" for an hour. If an administrator revokes the right, the player keeps it. Safe: invalidate the cache from the permission hooks (the Oxide hook list has `OnUserPermissionGranted` and `OnUserPermissionRevoked`, each with a player id and a permission name), or do not cache a check that is already cheap. A permission lookup is cheap enough that a cache is rarely worth the risk.

*Fragment, not a complete file:*

```csharp
private readonly Dictionary<string, bool> canUseCache = new Dictionary<string, bool>();

private void OnUserPermissionRevoked(string playerId, string permissionName)
{
    canUseCache.Remove(playerId);      // forget the answer when the answer may have changed
}
```

**Parsing untrusted JSON.** Reading a very large or malformed file on the main thread, especially one a player can influence, is a slow call. Wrap it in `try`/`catch`, and keep such files small.

## Performance considerations

### Which hooks are hot

The Academy's review of where Oxide places its hooks suggests that the ones below run per tick, per hit, per item operation or per entity. This list is inferred, since the documentation has no performance column. Treat these as hot:

| Group | Hooks |
| --- | --- |
| Every tick or frame | `OnTick`, `OnFrame`, `OnPlayerTick`, `OnPlayerInput` |
| Network | `CanNetworkTo` (once per entity per player, the most expensive), `OnEntitySaved` |
| Combat | `OnEntityTakeDamage`, `OnPlayerAttack`, `OnWeaponFired`, `OnPlayerHealthChange` |
| Player body | `OnRunPlayerMetabolism`, `OnPlayerMetabolize`, `OnLoseCondition` |
| Items | `OnMaxStackable`, `CanAcceptItem`, `CanMoveItem`, `OnItemAddedToContainer`, `OnItemRemovedFromContainer` |
| Entities | `OnEntitySpawned` (at world load, for each entity), `OnEntityKill`, `OnEntityDeath` |

Rules for these hooks: return early, allocate nothing, log nothing, avoid LINQ, avoid searching, and do not declare the hook unless you need it. The uMod approval guide also asks authors to avoid frequently called hooks, or to subscribe to them only while needed. The method names for switching a hook on and off were not confirmed by the sources the Academy read, so look them up in the Oxide documentation before you use them.

### Caching

Cache something when it is expensive to compute, costs little to store, changes rarely, and you know exactly when it changes. Examples that fit: a text message built from configuration (build it once in `Loaded()`), a set of allowed item names, a lookup from a text id to a settings object. Examples that do not: anything that depends on who the player is or what they hold at this moment.

### Timers

A timer callback also runs on the main thread. Keep each callback short, and prefer one timer that handles many things to many timers that each handle one. For big jobs, do part of the work per call (for example, 50 entries per tick) and continue on the next call. [Timers and scheduled tasks](Academy-L083-Timers-and-scheduled-tasks) shows the timer API in full, and the coroutine guide in [Coroutines and asynchronous operations](Academy-L084-Coroutines-and-asynchronous-operations) covers spreading work over frames.

### Pooling

The game provides pooled lists for code that allocates in hot paths: the Oxide documentation shows `Pool.Get<List<T>>()` and `Pool.FreeUnmanaged(ref list)` in a `try`/`finally`. It is a game-assembly API. The call `Pool.GetList` is not documented in the Oxide guide, so this lesson does not use it. For a first plugin, a reusable list kept in a field and cleared before use is simpler and carries less risk.

*Fragment, not a complete file:*

```csharp
private readonly List<ulong> scratch = new List<ulong>();    // reused every call

private void CollectOld()
{
    scratch.Clear();                    // start empty
    // ... fill scratch ...
    // ... use scratch ...
    scratch.Clear();                    // do not hold on to data between calls
}
```

### The Unload cleanup checklist

Before you publish, answer each line for your plugin:

1. Every timer I create is stored in a field and destroyed in `Unload`.
2. Every collection that holds players, entities or ids is cleared in `Unload`.
3. Every static field is reset or cleared.
4. Every interface panel I showed is destroyed for every player who still has it. Oxide's `CuiHelper.DestroyUi(player, name)` does this per player and name.
5. Every component I added to a player or object (`AddComponent`) is destroyed with `UnityEngine.Object.Destroy`.
6. Every event I subscribed to on another object is unsubscribed (`-=`), in the same number as the subscriptions (`+=`).
7. Every change I made to the world (spawned entities, changed settings) is reverted where feasible, as the uMod approval guide asks.
8. Data that should be kept is saved before the above, and no code uses the fields after they are cleared.
9. Web requests in flight are safe to abandon: Oxide aborts them when the plugin unloads and does not call the callback, so nothing may depend on that callback to finish a job.
10. After reloading the plugin three times, the number of timers, panels and entries is the same as after the first load.

### Measuring

Measure in this order.

1. **Look at the framework's own warnings first.** On Oxide, hook-time warnings of the form "Calling 'hook' on 'Name vX' took Nms" appear in the console and in the log files. They name the plugin and the hook, which is usually all you need.
2. **Time your own code with a stopwatch**, as `Flush` does. A stopwatch measures real elapsed time, so occasional pauses from other work will show up as outliers. Take several measurements.
3. **Count calls.** A hook's cost is the time per call multiplied by the calls per second. Add a counter and report it once a minute.
4. **On Carbon, use the built-in profiler.** Read Carbon's own documentation page for how to switch it on and read it. This lesson names no commands, because they were not confirmed.
5. **Change one thing, then measure again.** A single measurement proves nothing.
6. **Test with realistic load.** A development server with one player hides problems that appear with eighty.

## Practice exercises

1. Easy: find the single line in `LeanStats` that makes the dictionary stop growing after each report, and explain what would happen without it.
2. Easy: make the report interval a named constant that is 120 seconds instead of 60, and say which line outputs the interval to the console.
3. Medium: rewrite this hot hook so it does less work: `object OnEntityTakeDamage(BaseCombatEntity e, HitInfo i) { Puts($"{e.ShortPrefabName} was hit"); return null; }` (assume `ShortPrefabName` exists).
4. Medium: add a configuration-free cap so that `hitsTaken` never holds more than 500 players, and decide what to do when it is full.
5. Hard: write an Unload checklist for a plugin that shows a button for every player, starts a timer per player and adds a component to each player. Include what must happen on `OnPlayerDisconnected` as well.

## Exercise solutions

<details>
<summary>Solution 1</summary>

`hitsTaken.Clear();` in `Flush()`. Without it, the dictionary would keep every player that was ever hit. It would grow slowly, and the report would show lifetime totals instead of last-minute totals. `OnPlayerDisconnected` also removes entries for players who leave.

</details>


<details>
<summary>Solution 2</summary>

Change `FlushSeconds` to `120f`. The text printed by `Puts` uses `{FlushSeconds}` in its message, so the report line automatically says 120 seconds. Keeping the number in one named constant prevents a mismatch between the timer and the message.

</details>


<details>
<summary>Solution 3</summary>

Remove the logging entirely. One line per hit is a heavy cost: it builds a string, writes to the console and the log file, and floods both. If you need information, count hits in a dictionary and print a summary on a timer, as `LeanStats` does. Also test `entity` for the type you care about and return at once for everything else.

</details>


<details>
<summary>Solution 4</summary>

In `OnEntityTakeDamage`, before adding: `if (!hitsTaken.ContainsKey(id) && hitsTaken.Count >= 500) return null;`. When full, ignore new players until the next flush rather than growing. State this limit in a comment. A cap protects memory at the price of dropping some counts, which is a choice you make on purpose.

</details>


<details>
<summary>Solution 5</summary>

Checklist: in `Unload`, destroy the button for every connected player (`CuiHelper.DestroyUi` with the panel name), destroy every per-player timer stored in a dictionary and clear the dictionary, call `UnityEngine.Object.Destroy` on every added component, and clear every collection. In `OnPlayerDisconnected`, destroy that player's timer, remove their dictionary entries and destroy their component, so that nothing waits for a player who is gone. Test by reloading three times and checking that counts do not grow.

</details>


## Knowledge check

**Question:** Why is `OnEntityTakeDamage` called a hot hook?

- It is declared in a special file
- It runs for every hit on every entity, so its cost is multiplied by a high call rate
- It always blocks damage
- It runs only once at startup

<details>
<summary>Show the answer</summary>

**Answer:** It runs for every hit on every entity, so its cost is multiplied by a high call rate

The cost of a hook is the time per call multiplied by how often it is called, and a hit-based hook can run many times a second.

</details>


**Question:** What should the `OnEntityTakeDamage` hook in `LeanStats` return, and why?

- `true`, to confirm the damage
- `false`, to count the hit
- `null`, because any non-null return cancels the damage

<details>
<summary>Show the answer</summary>

**Answer:** `null`, because any non-null return cancels the damage

For this hook a non-null return blocks the damage; `null` means "no opinion", so the plugin only observes.

</details>

**Question:** Which of these is most likely to be a memory leak?

- A readonly field that holds a dictionary
- A dictionary of player objects that is added to when players connect and never emptied
- A method that returns null
- A constant number

<details>
<summary>Show the answer</summary>

**Answer:** A dictionary of player objects that is added to when players connect and never emptied

The collection grows without a limit and keeps objects alive that are no longer needed.

</details>


**Question:** What should you do before you "optimise" a plugin?

- Rewrite everything in a different style
- Add more timers
- Measure where the time goes, change one thing, and measure again
- Remove all checks

<details>
<summary>Show the answer</summary>

**Answer:** Measure where the time goes, change one thing, and measure again

Without measurement you may speed up code that was not slow, and you cannot know whether a change helped.

</details>


## Further reading

- [Oxide plugin guidelines](https://github.com/OxideMod/Oxide.Docs/tree/main/docs/guides/developers/plugin-guidelines.md): the guideline to minimise expensive operations such as heavy computation and file input and output.
- [Oxide timers guide](https://github.com/OxideMod/Oxide.Docs/tree/main/docs/guides/developers/timers.md): how `Every`, `Once` and `Destroy` behave and when timers end.
- [Oxide pooling guide](https://github.com/OxideMod/Oxide.Docs/tree/main/docs/guides/developers/pooling.md): the documented pooling calls and the advice to free in `try`/`finally`.
- [uMod approval guide](https://umod.org/guides/development/approval-guide): reviewer rules on allocations, LINQ, frequently called hooks and clearing state on unload.
- [Oxide hook index](https://docs.oxidemod.com/hooks/index): the list of hooks, with parameters, to check how often a hook is likely to run.
- [Carbon Oxide porting guide](https://carbonmod.gg/owners/oxide-porting): Carbon's description of its dynamic hook patching and built-in profiler.


---

← [L093 Credentials and player privacy](Academy-L093-Credentials-and-player-privacy) | [L095 Backups, rollback and safe updates](Academy-L095-Backups-rollback-and-safe-updates) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
