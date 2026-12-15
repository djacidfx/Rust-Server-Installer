[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L084 Coroutines and asynchronous operations

| | |
| --- | --- |
| Module | 10 · Advanced development |
| Level | Advanced |
| Time | About 50 minutes |
| Framework | Oxide |

**What you will learn**

- Explain why a plugin must not run a long loop in one go
- Split a large job into small batches with NextFrame and a queue
- Describe what a coroutine is and which parts of the coroutine API are unconfirmed
- Cancel scheduled work safely when a plugin unloads

**Before you start**

- [L012 Loops](Academy-L012-Loops)
- [L013 Arrays, lists and collections](Academy-L013-Arrays-lists-and-collections)
- [L083 Timers and scheduled tasks](Academy-L083-Timers-and-scheduled-tasks)


## In plain English

A game server is a loop that repeats many times a second. Each repetition is a **frame** (or tick): the server moves players, applies damage, sends updates, and calls your plugin's hooks. All of it happens on one **thread**, a single line of work that does one thing at a time. This single line is the **main thread**. If your plugin spends a whole second inside one loop, that second is taken from every player: movement stutters, shots register late, and the server may log a warning that a hook took long.

Imagine a single cashier serving a long queue. One customer arrives with a trolley of two thousand items. Everyone behind waits. The fix is not to hire a second cashier (you cannot add a main thread); the fix is to ask the customer to put a few items through, step aside, let the queue move, and return for the next few. That is **batching**, and it is the most useful technique in this lesson.

**Asynchronous** means "started now, finished later, without waiting". A web request, covered in [HTTP requests and external APIs](Academy-L085-HTTP-requests-and-external-APIs), is asynchronous: you send it, carry on, and a callback runs when the answer arrives. The source review confirms that Oxide runs web request callbacks on the main thread. So asynchronous does not mean "on another thread that you manage". For plugin authors it mostly means "split the work into steps with gaps in between".

Three tools give you gaps:

- **`timer.Once` and `timer.Every`** (see [Timers and scheduled tasks](Academy-L083-Timers-and-scheduled-tasks)): "do the next step in 0.1 seconds".
- **`NextFrame(action)` and `NextTick(action)`**: "do this the next time the server gets to it". The Oxide documentation says both call the same method, so they are equivalent.
- **A coroutine**: a method that can pause itself with `yield return` and be resumed later by the engine. Think of a bookmark in a book: the engine remembers where you stopped and continues from there on the next frame (or after a delay). Coroutines come from Unity, the engine under Rust. The Oxide documentation says they are not threads and run on the main thread, which is why a coroutine that never yields still freezes the server.

This lesson teaches batching with `NextFrame` completely, because the source review confirms those calls. It explains coroutines as a concept and marks clearly what could not be confirmed.

## Compatibility and framework notes

This lesson targets Oxide. Carbon provides the same `NextFrame` and `NextTick` names.

- Confirmed for Oxide: `NextFrame(Action)` and `NextTick(Action)` exist on the base plugin class and both call `Interface.Oxide.NextTick(callback)`. The coroutine documentation lists the yield forms `yield return null` (next frame), `WaitForSeconds`, `WaitForSecondsRealtime`, `WaitForEndOfFrame`, `WaitForFixedUpdate`, `WaitUntil` and `WaitWhile`, and the calls `StopCoroutine` and `StopAllCoroutines`. Its example uses a private `MonoBehaviour` helper that calls its own `StartCoroutine`.
- Confirmed for Carbon: the plugin base has `NextTick(Action)` and `NextFrame(Action)`, and the Carbon timer documentation says they are the same thing, kept for Oxide compatibility.
- Same: batching with `NextFrame` is expected to behave the same on both. Carbon also has `EnqueueAsync` in its web request library; it is Carbon-only.
- Differs: nothing in the complete example uses a Carbon-only feature.

> **Unverified:** `ServerMgr.Instance.StartCoroutine(...)` and `InvokeRepeating` are used by some plugin authors, but the Oxide documentation read does not mention either, so this lesson does not teach them. To confirm that a way to start a coroutine exists in your build, follow the check list in the section on coroutines below.

> **Unverified:** Whether a `NextFrame` callback that was queued before a plugin unloaded still runs afterwards was not read in the source. The example therefore uses an `unloading` flag and ignores any late callback.

> **Unverified:** The rule "do not touch game objects from another thread" is general Unity guidance and the Academy's safe assumption. It is not stated in the Oxide or Carbon pages read. The example never leaves the main thread.

> **Unverified:** Game members such as `BasePlayer.activePlayerList`, `player.IsConnected` and `player.health` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

## Step by step

You will write `HealthScan`, an administrator tool that counts how many online players are below half health, five players per frame, so even a huge player list cannot freeze the server.

1. Create `HealthScan.cs` (file name equals class name).
2. Paste the complete example and save.
3. Copy the file into `oxide/plugins` (Carbon: `carbon/plugins`).

   Windows (PowerShell):

   ```powershell
   Copy-Item .\HealthScan.cs C:\rustserver\oxide\plugins\HealthScan.cs
   ```

   Ubuntu (bash):

   ```bash
   cp ./HealthScan.cs ~/rustserver/oxide/plugins/HealthScan.cs
   ```

4. Grant the permission: Oxide `oxide.grant user <your Steam ID> healthscan.admin` (Carbon: `c.grant user <your Steam ID> healthscan.admin`).
5. In game, type `/healthscan`. You should see a start message, and shortly after a result line in chat and in the console.
6. Type `/healthscan` again straight away. You should see a refusal because of the cooldown.
7. Change `BatchSize` to `1`, save, wait for the automatic reload, and run it again with a few players online. The result should be the same but it takes more frames.
8. With a few players online, type `/healthscan` and, while it runs, reload the plugin with `oxide.reload HealthScan` (Carbon: `c.reload HealthScan`). A reload unloads the old copy first, so this tests the `Unload()` code. Confirm that no errors appear afterwards. A scan over only a few players finishes within a frame or two, so you may need to set `BatchSize` to `1` and have several players online to catch it in the middle.

## Complete example

**HealthScan.cs** (complete file)

```csharp
using System;
using System.Collections.Generic;

namespace Oxide.Plugins
{
    [Info("HealthScan", "WildCat Studio", "1.0.0")]
    [Description("Counts low-health players in small batches so a large scan cannot stall the server.")]
    public class HealthScan : RustPlugin
    {
        private const string AdminPermission = "healthscan.admin";
        private const int BatchSize = 5;
        private const float LowHealth = 50f;
        private const int CooldownSeconds = 30;

        private List<BasePlayer> queue;
        private int nextIndex;
        private int lowCount;
        private bool running;
        private bool unloading;
        private string requesterId;
        private DateTime lastStart = DateTime.MinValue;

        private void Init()
        {
            permission.RegisterPermission(AdminPermission, this);
        }

        private void Unload()
        {
            unloading = true;
            running = false;
            queue = null;
        }

        [ChatCommand("healthscan")]
        private void CmdHealthScan(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, AdminPermission))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            if (running)
            {
                player.ChatMessage("A scan is already running.");
                return;
            }

            double waited = (DateTime.UtcNow - lastStart).TotalSeconds;
            if (waited < CooldownSeconds)
            {
                player.ChatMessage("Please wait " + (CooldownSeconds - (int)waited) + " more seconds.");
                return;
            }

            // Take a snapshot of who is online right now.
            queue = new List<BasePlayer>();
            foreach (BasePlayer online in BasePlayer.activePlayerList)
            {
                queue.Add(online);
            }

            nextIndex = 0;
            lowCount = 0;
            running = true;
            requesterId = player.UserIDString;
            lastStart = DateTime.UtcNow;

            player.ChatMessage("Scanning " + queue.Count + " players in batches of " + BatchSize + "...");
            NextFrame(ProcessBatch);
        }

        private void ProcessBatch()
        {
            if (unloading || !running || queue == null)
            {
                return;
            }

            int end = nextIndex + BatchSize;
            if (end > queue.Count)
            {
                end = queue.Count;
            }

            while (nextIndex < end)
            {
                BasePlayer candidate = queue[nextIndex];
                nextIndex++;

                // The player may have left since the snapshot was taken.
                if (candidate == null || !candidate.IsConnected)
                {
                    continue;
                }

                if (candidate.health < LowHealth)
                {
                    lowCount++;
                }
            }

            if (nextIndex < queue.Count)
            {
                NextFrame(ProcessBatch);
                return;
            }

            Finish();
        }

        private void Finish()
        {
            string summary = "Scan finished: " + lowCount + " of " + queue.Count + " players are below " + LowHealth + " health.";
            Puts(summary);

            foreach (BasePlayer online in BasePlayer.activePlayerList)
            {
                if (online.UserIDString == requesterId)
                {
                    online.ChatMessage(summary);
                    break;
                }
            }

            queue = null;
            running = false;
        }
    }
}
```

## How the code works

**The state fields.** A scan lasts several frames, so the plugin has to remember where it was between frames. `queue` is the snapshot list of players to check, `nextIndex` is the position of the next unchecked player, `lowCount` is the running total, and `running` says whether a scan is active. This is the same idea as a bookmark: the fields are the bookmark.

**`Init()`** registers the permission. **`Unload()`** sets `unloading`, clears `running` and drops the list. The flag is there because the source review could not confirm whether a callback queued with `NextFrame` still runs after the plugin is gone, so every callback checks the flag first.

**`CmdHealthScan`** is the entry point. It checks the permission, then `running` (only one scan at a time), then a cooldown: it subtracts the last start time from the current time and compares the seconds. Only then does it take the snapshot with a `foreach` loop over `BasePlayer.activePlayerList`, sets the state, tells the administrator, and calls `NextFrame(ProcessBatch)`. The command itself finishes immediately; the heavy part comes later.

**`ProcessBatch`** is one step. It leaves at once if the plugin is unloading or no scan is running. It computes `end`, the last index for this step, as `nextIndex + BatchSize` but never past the end of the list. The `while` loop then looks at at most `BatchSize` players, advancing `nextIndex` each time. For each player it checks that the object is not null and `IsConnected` is true, because someone may have left during the earlier frames, then compares `health` with the low-health limit. After the loop, if players remain it calls `NextFrame(ProcessBatch)` again, which schedules the next step for the next frame, and returns. When none remain, it calls `Finish`.

**`Finish`** writes the summary to the console with `Puts`, looks up the administrator who asked (by ID text, not by a stored object) and sends the summary to them if they are still online, then clears the state.

The key design points:

- The work per frame is bounded by `BatchSize`, no matter how large the list is.
- State lives in fields; every step starts by checking that the world still matches (flag, null, connection).
- The list holds `BasePlayer` objects only for the few frames the scan lasts, and each step re-validates every player before use. Lesson [Timers and scheduled tasks](Academy-L083-Timers-and-scheduled-tasks) warned against holding players for long; the difference here is the short life and the check on every use.

### What a coroutine looks like

A coroutine is a method that returns `IEnumerator` and pauses with `yield return`. This is an illustration only, not a complete plugin file:

*Fragment, not a complete file:*

```csharp
// Illustration of the shape of a coroutine. Starting it is deliberately not shown.
private System.Collections.IEnumerator ScanSlowly(List<BasePlayer> players)
{
    for (int i = 0; i < players.Count; i++)
    {
        // ... check players[i] ...

        if (i % 5 == 4)
        {
            yield return null;   // pause until the next frame, then continue the loop
        }
    }
}
```

This does the same job as `ProcessBatch`, but the loop variable `i` is kept for you by the engine instead of by you in a field. The yield forms the Oxide documentation lists are `yield return null` (continue next frame), `WaitForSeconds`, `WaitForSecondsRealtime`, `WaitForEndOfFrame`, `WaitForFixedUpdate`, `WaitUntil` and `WaitWhile`.

The part the source review could not settle is **how a plugin starts one**. The Oxide documentation example creates a small private helper class that derives from the Unity type `MonoBehaviour` and calls its own `StartCoroutine`; it does not use `ServerMgr.Instance.StartCoroutine`. To decide for yourself on your server:

1. Read the official coroutine page (linked under Further reading) and follow its example, not an old forum post.
2. Reference your server's assemblies in your editor (see [Assemblies and project references](Academy-L023-Assemblies-and-project-references)) and check in the IDE that the members you plan to use exist, such as `StartCoroutine`, `StopCoroutine` and `StopAllCoroutines`.
3. Test on a development server (not on a live one), with a plugin whose coroutine only prints a few lines, and read the console.
4. Make sure the coroutine is stopped in `Unload()` and any helper object is destroyed.

Until you have done that, prefer the `NextFrame` batching pattern in the complete example.

## Expected behavior

If the plugin loads, a permitted player typing `/healthscan` should see "Scanning N players in batches of 5..." and, a moment later, a line such as "Scan finished: 2 of 14 players are below 50 health." The same text should appear in the console. A second command within thirty seconds should be refused with a wait message, and a command during a scan should say a scan is running. Unloading the plugin mid-scan should end the scan silently.

With no one online except the administrator the scan should finish after one step. These are expectations from reading the source; the example has not been compiled or run.

## Common mistakes

- **One big loop.** `foreach (var entity in everything) { ... }` in a command handler runs in a single frame. Split it into batches.
- **A batch size that is too large.** `BatchSize = 5000` is the same as no batching. Start small, measure, then increase.
- **Forgetting to schedule the next step.** If `ProcessBatch` never calls `NextFrame` again, the scan stops halfway and `running` stays true. Every path must either reschedule or finish.
- **Not re-checking the world.** Players disconnect and entities are destroyed between frames. Check for null and connection state at the start of each step.
- **No guard against double starts.** Without `running`, two overlapping scans corrupt each other's counters.
- **Using a coroutine without a way to stop it.** A coroutine that was never stopped can continue after the plugin has been unloaded.
- **Treating `NextFrame` as a delay.** It gives no time delay. For a delay use `timer.Once`.
- **Assuming a callback runs on another thread.** Web request callbacks run on the main thread in Oxide; do not add locks around plugin data.
- **Using `async` and `await` for game logic.** This course recommends avoiding it (conservative C# for Unity Mono), because game objects must be touched on the main thread.

## Troubleshooting

| Symptom | Likely cause | What to do |
| --- | --- | --- |
| "A scan is already running" forever | A step returned without rescheduling or finishing | Check every return path in `ProcessBatch`; reload the plugin to reset |
| Console warning that a hook took a long time | The work in one step is still too large | Lower `BatchSize` or move expensive work out of the loop |
| `NullReferenceException` in `Finish` | `queue` was cleared by `Unload` while the step was running | Check `queue == null` at the start of every step (the example does) |
| Result is lower than expected | Players left or the list was a snapshot | Remember the snapshot is taken once at the start |
| Compiler error on `yield return` | The method does not return `IEnumerator` | Use `System.Collections.IEnumerator` as the return type |
| Compiler cannot find `NextFrame` | The class does not derive from a plugin base class | Make sure the class derives from `RustPlugin` |

## Security considerations

Batching is an availability tool, and availability is a security property: a player who can make the server do unlimited work can freeze it for everybody.

The naive version:

*Fragment, not a complete file:*

```csharp
[ChatCommand("scan")]
private void CmdScan(BasePlayer player, string command, string[] args)
{
    int rounds = int.Parse(args[0]);
    for (int i = 0; i < rounds; i++)
    {
        // heavy work on every player
    }
}
```

This is unsafe because the player chooses the amount of work. A value such as 100000000 runs the whole loop in one frame, freezing the server; `int.Parse` throws on bad text; and there is no permission check, so every player can do it. The same applies to a queue that grows without limit.

The safer version bounds everything: a permission check, a fixed batch size, a snapshot taken by the server not described by the player, one job at a time, and a cooldown. If a queue can be filled by player actions, cap its length and refuse new work when it is full. If you accept a number from the player, validate it against a range as in [Arguments and input validation](Academy-L050-Arguments-and-input-validation).

Never run scheduled work with more authority than the person who started it. Re-check the permission inside the final step if the job takes a long time and has a significant effect.

## Performance considerations

- The budget is the frame. At an example rate of 30 frames per second a frame lasts about 33 milliseconds, and every hook, timer and plugin shares it. Keep one step to a small fraction of that.
- Prefer a fixed number of items per step over a fixed time. Measure a step with a stopwatch in a development server if in doubt.
- Snapshot once, then iterate. Do not call `BasePlayer.activePlayerList` and copy it in every step.
- `NextFrame` callbacks queue immediately; a very long job takes many frames. If the job is not urgent, use `timer.Once(0.1f, ProcessBatch)` between steps to give the server breathing room.
- Avoid allocating in the loop (creating new lists or strings for each item). Build the result string once at the end.
- Do not poll in `OnTick` or `OnFrame` when a timer or a `NextFrame` chain does the job; those hooks run constantly and are expensive to subscribe to.

## Practice exercises

1. **Warm-up.** Change `LowHealth` to 25 and the output message to include the percentage of low-health players.
2. **Pacing.** Replace `NextFrame(ProcessBatch)` between steps with `timer.Once(0.2f, ProcessBatch)`. Explain how this changes the number of steps per second.
3. **Cancel.** Add `/cancelscan` (permission protected) that stops a running scan and says how many players were checked.
4. **Progress.** Send the administrator a message after every 20 checked players using one chat message per milestone, not one per player.
5. **Design.** Describe how you would write the same scan as a coroutine, and which three facts you would need to confirm before shipping it.

## Exercise solutions

<details>
<summary>Solution 1</summary>

Change the constant to `25f`. For the percentage, compute `lowCount * 100 / queue.Count` only when `queue.Count > 0` to avoid dividing by zero, and append it to the summary.

</details>


<details>
<summary>Solution 2</summary>

`timer.Once(0.2f, ProcessBatch)` gives about five steps per second regardless of the frame rate, so a list of 100 players with a batch of 5 takes about four seconds. `NextFrame` gives one step per frame, which is much faster but uses more of each frame. Store the handle if you want to cancel it, and destroy it in `Unload()`.

</details>


<details>
<summary>Solution 3</summary>

Add a command that checks the permission, then sets `running = false`, and replies with `nextIndex` as the number checked. Because `ProcessBatch` exits when `running` is false, the next scheduled step ends the scan. Set `queue = null` after replying only if you also guard `Finish` against null.

</details>


<details>
<summary>Solution 4</summary>

Inside the `while` loop, after incrementing, test `nextIndex % 20 == 0` and then send a single chat message to the requester, found once per step by ID. Find the requester at most once per step, outside the loop.

</details>


<details>
<summary>Solution 5</summary>

Use a method that returns `IEnumerator`, with `yield return null` every five players. Confirm: (1) how your build of Oxide or Carbon lets a plugin start a coroutine (the documented `MonoBehaviour` helper approach); (2) how to stop it in `Unload()`; (3) that the members you call exist in your server's assemblies. Until then the `NextFrame` pattern is the confirmed one.

</details>


## Knowledge check

**Question:** Why does a long loop in a hook cause lag for all players?

- Loops use the network
- The hook runs on the main thread, so nothing else can run until it finishes
- Oxide pauses all plugins
- Loops delete players

<details>
<summary>Show the answer</summary>

**Answer:** The hook runs on the main thread, so nothing else can run until it finishes

The server's work, including every other player's actions, shares one main thread.

</details>


**Question:** What does `NextFrame(action)` do?

- Waits one second
- Runs the action on another thread
- Runs the action the next time the server processes queued work, on the main thread
- Cancels the action

<details>
<summary>Show the answer</summary>

**Answer:** Runs the action the next time the server processes queued work, on the main thread

The documentation says `NextFrame` and `NextTick` both call the same queue method. There is no delay you can choose.

</details>


**Question:** What is the purpose of the `unloading` flag?

- To speed up the scan
- To make a callback queued before unload do nothing if it runs afterwards
- To save the data file
- To hide the plugin

<details>
<summary>Show the answer</summary>

**Answer:** To make a callback queued before unload do nothing if it runs afterwards

The source review could not confirm whether queued callbacks run after unload, so the code defends itself.

</details>


**Question:** Which statement about coroutines is confirmed by the Oxide documentation?

- They run on a separate thread
- They run on the main thread and are not threads
- They are started by `ServerMgr.Instance.StartCoroutine` in every build
- They never need stopping

<details>
<summary>Show the answer</summary>

**Answer:** They run on the main thread and are not threads

The Oxide documentation says coroutines run on the main thread; the other claims are false or unconfirmed.

</details>


## Further reading

- [Oxide coroutines guide](https://github.com/OxideMod/Oxide.Docs/tree/main/docs/guides/developers/coroutines.md): the documented yield forms and the `MonoBehaviour` helper example.
- [Oxide timers guide](https://docs.oxidemod.com/guides/developers/timers): `NextFrame`, `NextTick` and the timer calls.
- [Oxide CSharpPlugin source](https://github.com/OxideMod/Oxide.CSharp/blob/develop/src/CSharpPlugin.cs): where `NextFrame` and `NextTick` are defined.
- [Carbon timers documentation](https://github.com/CarbonCommunity/Carbon.Documentation/tree/main/docs/devs/features/timers.md): Carbon's statement that `NextFrame` and `NextTick` are the same.


---

← [L083 Timers and scheduled tasks](Academy-L083-Timers-and-scheduled-tasks) | [L085 HTTP requests and external APIs](Academy-L085-HTTP-requests-and-external-APIs) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
