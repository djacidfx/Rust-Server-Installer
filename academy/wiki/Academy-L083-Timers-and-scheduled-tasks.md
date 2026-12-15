[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L083 Timers and scheduled tasks

| | |
| --- | --- |
| Module | 10 · Advanced development |
| Level | Intermediate |
| Time | About 40 minutes |
| Framework | Oxide |

**What you will learn**

- Choose between timer.Once, timer.Every and timer.Repeat
- Keep timer handles in fields and destroy them when they are no longer needed
- Write timer callbacks that look players up by ID instead of holding player objects
- Limit how many timers a player can create

**Before you start**

- [L015 Methods, parameters and return values](Academy-L015-Methods-parameters-and-return-values)
- [L033 Timed announcements](Academy-L033-Timed-announcements)
- [L102 Lambdas, delegates and LINQ basics](Academy-L102-Lambdas-delegates-and-LINQ-basics)


## In plain English

A **timer** is an instruction to the server: "run this piece of code later" or "run this piece of code again and again". You have used one in [Timed announcements](Academy-L033-Timed-announcements). This lesson goes further, because timers are where many plugin bugs hide. A timer that was never stopped keeps running after the thing it was for has gone. A timer that holds on to a player keeps pointing at someone who has left. A hundred players each starting their own timer can add up to a hundred jobs the server must run.

Three timer styles cover nearly everything:

- **`timer.Once(seconds, action)`** runs the action one time after the delay. Think of an oven timer.
- **`timer.Repeat(interval, repeats, action)`** runs the action a fixed number of times, waiting the interval between runs. Think of a countdown: ten ticks, one second apart.
- **`timer.Every(interval, action)`** runs the action forever, until you destroy the timer or the plugin unloads. Think of a lighthouse.

The *action* is a piece of code you hand over, usually a *lambda* (a small unnamed method, written `() => { ... }`, see [Lambdas, delegates and LINQ basics](Academy-L102-Lambdas-delegates-and-LINQ-basics)) or the name of an existing method with no parameters.

Every one of these calls returns a **timer handle**, an object that stands for the scheduled job. If you keep the handle in a variable you can cancel the job later with `handle.Destroy()`. If you throw the handle away you can no longer cancel that job by hand.

The server runs timer callbacks on its **main thread**, the single thread that also runs the game's hooks. Nothing else runs while your callback runs, so a slow callback delays everything: shots, movement and chat. The source review documents that web request callbacks and coroutines run on the main thread; that timer callbacks do too is an inference from how the library is used, so treat the rule "keep callbacks short" as the safe assumption.

There is also a tiny cousin of the timer: **`NextFrame(action)`** and **`NextTick(action)`**. They run the action as soon as the server next gets to it, with no delay you can choose. You use them to say "after the current event finishes, do this". Lesson [Coroutines and asynchronous operations](Academy-L084-Coroutines-and-asynchronous-operations) uses them to split large jobs.

## Compatibility and framework notes

This lesson targets Oxide and notes where Carbon is different.

- Confirmed for Oxide: inside a plugin, `timer` offers `Once(float seconds, Action)`, `In(float, Action)` (an alias of `Once`), `Every(float interval, Action)`, `Repeat(float interval, int repeats, Action)` and `Destroy(ref Timer timer)`. The handle type is `Oxide.Plugins.Timer` with `Destroy()`, `DestroyToPool()`, `Destroyed`, `Reset(...)`, `Repetitions`, `Delay`, `Callback` and `Owner`. A timer that has an owner (every timer made through the plugin's `timer` field does) is destroyed when that plugin unloads. The documentation says `Every` runs "until destroyed or the plugin unloads" and that `NextFrame` and `NextTick` both call the same method.
- Confirmed for Carbon: its `Timer` library offers `In`, `Once`, `Every`, `Repeat`, `Destroy(ref TimerInstance)`, `DestroyAll()` and `Clear()`; its documentation shows `timer.Every`, `timer.Repeat` and `Destroy()`, and says `NextFrame` and `NextTick` are the same thing, kept for Oxide compatibility. Carbon adds `timer.In` as a primary name (Oxide has it as an alias).
- Differs: in Carbon the handle type in the library is called `TimerInstance`, not `Timer`.

> **Unverified:** Whether Carbon destroys a plugin's timers when the plugin unloads was not located in the Carbon source, and `Once` may return null when the plugin is not valid. Always destroy timers yourself in `Unload()` if the plugin must also run on Carbon, and never assume a handle is non-null.

> **Unverified:** The example declares its handles with the Oxide type name `Timer`. Whether `Timer` as a field type compiles unchanged on Carbon (where the library type is `TimerInstance`) was not confirmed. If you target both, test it on Carbon or confirm the type name in your IDE.

> **Unverified:** The Oxide documentation says `Repeat` with 0 repetitions behaves like a continuous timer, but the core library code was not read. Prefer `Every` for a repeating job and a positive number for `Repeat`.

> **Unverified:** Game members such as `BasePlayer.activePlayerList` and `player.UserIDString` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

## Step by step

1. Create `EventCountdown.cs`. The file name must equal the class name.
2. Paste the complete example below and save.
3. Copy it into `oxide/plugins` (Carbon: `carbon/plugins`).

   Windows (PowerShell):

   ```powershell
   Copy-Item .\EventCountdown.cs C:\rustserver\oxide\plugins\EventCountdown.cs
   ```

   Ubuntu (bash):

   ```bash
   cp ./EventCountdown.cs ~/rustserver/oxide/plugins/EventCountdown.cs
   ```

4. Grant yourself the administrator permission, on Oxide with `oxide.grant user <your Steam ID> eventcountdown.admin` (Carbon: `c.grant user <your Steam ID> eventcountdown.admin`).
5. In game type `/countdown 15`. You should see a countdown in chat. Type `/cancelcountdown` during a countdown to stop it.
6. Type `/remindme 10` as a normal player. After ten seconds you should receive a reminder. Type it twice quickly to see the one-reminder-per-player rule.
7. Reload the plugin with `oxide.reload EventCountdown` (Carbon: `c.reload EventCountdown`) in the middle of a countdown and confirm that the countdown does not continue after the reload.
8. Read the console: every ten minutes the plugin prints a status line from the `Every` timer.

## Complete example

**EventCountdown.cs** (complete file)

```csharp
using System.Collections.Generic;

namespace Oxide.Plugins
{
    [Info("EventCountdown", "WildCat Studio", "1.0.0")]
    [Description("Admin countdowns, personal reminders and a periodic status line, all with clean timer handling.")]
    public class EventCountdown : RustPlugin
    {
        private const string AdminPermission = "eventcountdown.admin";
        private const int MinSeconds = 5;
        private const int MaxCountdownSeconds = 600;
        private const int MaxReminderSeconds = 300;

        private Timer countdownTimer;
        private Timer statusTimer;
        private int secondsLeft;

        // One reminder per player, keyed by the player's ID text, never by the player object.
        private readonly Dictionary<string, Timer> reminders = new Dictionary<string, Timer>();

        private void Init()
        {
            permission.RegisterPermission(AdminPermission, this);
        }

        private void OnServerInitialized()
        {
            statusTimer = timer.Every(600f, LogStatus);
        }

        private void Unload()
        {
            DestroyTimer(ref countdownTimer);
            DestroyTimer(ref statusTimer);

            foreach (Timer reminder in reminders.Values)
            {
                if (reminder != null)
                {
                    reminder.Destroy();
                }
            }

            reminders.Clear();
        }

        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            CancelReminder(player.UserIDString);
        }

        [ChatCommand("countdown")]
        private void CmdCountdown(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, AdminPermission))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            int seconds;
            if (args.Length != 1 || !int.TryParse(args[0], out seconds) || seconds < MinSeconds || seconds > MaxCountdownSeconds)
            {
                player.ChatMessage("Usage: /countdown <" + MinSeconds + "-" + MaxCountdownSeconds + " seconds>");
                return;
            }

            if (countdownTimer != null)
            {
                player.ChatMessage("A countdown is already running. Use /cancelcountdown first.");
                return;
            }

            secondsLeft = seconds;
            Announce("Event starts in " + secondsLeft + " seconds.");
            countdownTimer = timer.Repeat(1f, seconds, CountdownTick);
        }

        [ChatCommand("cancelcountdown")]
        private void CmdCancelCountdown(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, AdminPermission))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            if (countdownTimer == null)
            {
                player.ChatMessage("No countdown is running.");
                return;
            }

            DestroyTimer(ref countdownTimer);
            Announce("The countdown was cancelled.");
        }

        [ChatCommand("remindme")]
        private void CmdRemindMe(BasePlayer player, string command, string[] args)
        {
            int seconds;
            if (args.Length != 1 || !int.TryParse(args[0], out seconds) || seconds < MinSeconds || seconds > MaxReminderSeconds)
            {
                player.ChatMessage("Usage: /remindme <" + MinSeconds + "-" + MaxReminderSeconds + " seconds>");
                return;
            }

            string userId = player.UserIDString;
            if (reminders.ContainsKey(userId))
            {
                player.ChatMessage("You already have a reminder. Wait for it or leave and rejoin to clear it.");
                return;
            }

            // The lambda captures only the ID text, not the player object.
            reminders[userId] = timer.Once(seconds, () =>
            {
                reminders.Remove(userId);
                BasePlayer target = FindOnlinePlayer(userId);
                if (target != null)
                {
                    target.ChatMessage("Reminder: your " + seconds + " seconds are up.");
                }
            });

            player.ChatMessage("Reminder set for " + seconds + " seconds.");
        }

        private void CountdownTick()
        {
            secondsLeft--;

            if (secondsLeft <= 0)
            {
                Announce("The event starts now!");
                countdownTimer = null;
                return;
            }

            if (secondsLeft <= 5 || secondsLeft % 10 == 0)
            {
                Announce("Event starts in " + secondsLeft + " seconds.");
            }
        }

        private void LogStatus()
        {
            Puts("Status: countdown running = " + (countdownTimer != null) + ", pending reminders = " + reminders.Count + ".");
        }

        private void CancelReminder(string userId)
        {
            Timer reminder;
            if (reminders.TryGetValue(userId, out reminder))
            {
                if (reminder != null)
                {
                    reminder.Destroy();
                }

                reminders.Remove(userId);
            }
        }

        private void DestroyTimer(ref Timer handle)
        {
            if (handle != null)
            {
                handle.Destroy();
                handle = null;
            }
        }

        private void Announce(string message)
        {
            foreach (BasePlayer online in BasePlayer.activePlayerList)
            {
                online.ChatMessage(message);
            }
        }

        private BasePlayer FindOnlinePlayer(string userId)
        {
            foreach (BasePlayer candidate in BasePlayer.activePlayerList)
            {
                if (candidate.UserIDString == userId)
                {
                    return candidate;
                }
            }

            return null;
        }
    }
}
```

## How the code works

**The fields.** `countdownTimer` and `statusTimer` are timer handles. A *field* is a variable that belongs to the whole plugin and keeps its value between method calls. A handle that is `null` means "no job scheduled". `reminders` is a dictionary from player ID text to a handle, so each player has at most one reminder.

**`Init()`** registers the permission with the plugin's lower-case name as a prefix.

**`OnServerInitialized()`** starts `timer.Every(600f, LogStatus)`, a job that repeats every ten minutes until the plugin unloads. The handle is stored so `Unload()` can destroy it. The method `LogStatus` is passed by name (a *method group*); it must take no parameters and return nothing.

**`Unload()`** destroys every timer by hand. For Oxide, timers owned by the plugin are destroyed on unload anyway, but the source review could not confirm that for Carbon, and the habit costs almost nothing. `DestroyTimer(ref Timer handle)` takes the field *by reference* (the keyword `ref` means the method can change the caller's variable) so it can set the field to `null` after destroying the timer. Oxide's `timer.Destroy(ref t)` does the same for you; the helper here is written out so you can see what happens.

**`OnPlayerDisconnected`** is the hook for a player leaving. It cancels that player's reminder, so no reminder is left waiting for someone who is gone.

**`CmdCountdown`** first checks the permission, then validates the argument with `int.TryParse` and a range, then refuses to start a second countdown while one is running. It sets `secondsLeft` and starts `timer.Repeat(1f, seconds, CountdownTick)`: one call to `CountdownTick` per second, `seconds` times.

**`CountdownTick`** lowers the counter, and says the count at the last five seconds and at every ten. When the counter reaches zero it announces the start and sets `countdownTimer = null`, because the finished timer needs no further cleaning.

**`CmdCancelCountdown`** destroys the handle and tells everyone.

**`CmdRemindMe`** accepts a number from 5 to 300 and refuses a second reminder from the same player. The lambda `() => { ... }` is the action. It remembers `userId` (a piece of text) and `seconds`. It does **not** remember the `player` variable. When the timer fires, it calls `FindOnlinePlayer` to see who is online *now*. If the player has left, nothing is sent and nothing fails.

**`Announce`** and **`FindOnlinePlayer`** loop over the connected players with `BasePlayer.activePlayerList`.

## Expected behavior

If the plugin loads, `/countdown 15` from a permitted player should print "Event starts in 15 seconds.", then lines at 10, 5, 4, 3, 2 and 1, then "The event starts now!". `/cancelcountdown` during a countdown should stop further lines and print "The countdown was cancelled." A second `/countdown` while one runs should be refused.

`/remindme 10` should answer "Reminder set for 10 seconds." and, ten seconds later, send the reminder. A second `/remindme` before then should be refused. If the player disconnects first, no message is sent. Every ten minutes the console should show a status line. After `oxide.reload EventCountdown` no old countdown lines should continue. These are expectations from reading the source; the example has not been compiled or run.

## Common mistakes

- **Not keeping the handle.** `timer.Every(60f, Save);` without storing the result gives you no way to stop that job early. Store the handle in a field when you may need to cancel.
- **Starting a timer on every command call.** If `/remindme` created a timer each time, a player could schedule hundreds. Allow one, or a small number, per player.
- **Capturing the `BasePlayer`.** `timer.Once(30f, () => player.ChatMessage("Hi"))` holds the object from the moment the command ran. If the player has disconnected by then, you may be using a player who is no longer connected. Capture the ID text and look the player up inside the callback.
- **Forgetting to null a destroyed handle.** After `Destroy()` the field still points at a dead timer, and `if (countdownTimer != null)` says "running". Set it to `null`, or use `timer.Destroy(ref t)` which does that.
- **Putting heavy work in the callback.** A timer that scans every entity each second stalls the server. See the performance section.
- **A wrong interval.** The times are in seconds, as `float` numbers. `timer.Every(5, ...)` is five seconds, not five minutes. Write `300f` for five minutes.
- **Trusting `Every` to stop.** It runs "until destroyed or the plugin unloads". If you stop needing it, destroy it.
- **Relying on a timer for exact time.** A timer fires when the server gets to it, not at an exact moment. Use it for approximate scheduling and compute elapsed time from a stored start time when accuracy matters.

## Troubleshooting

| Symptom | Likely cause | What to do |
| --- | --- | --- |
| Compiler error about a method group or conversion | The action passed to the timer takes parameters or returns a value | Use a method with no parameters that returns `void`, or a lambda `() => ...` |
| Countdown lines repeat twice after a reload on Carbon | The old plugin's timers were not destroyed on unload (unconfirmed for Carbon) | Keep the explicit `Unload()` cleanup |
| `NullReferenceException` in a timer callback | The callback uses a field that `Unload()` cleared, or a player that left | Check for null at the top of the callback |
| The reminder arrives to the wrong player | The lambda captured a loop variable | Copy the value into a new local variable (`string userId = ...`) before the lambda |
| `/countdown` says one is already running after it finished | The field was not set to `null` at the end | Set the handle to `null` when the job completes |
| Nothing happens | The permission was not granted or the interval is far larger than expected | Check `oxide.show user <id>` and the interval in seconds |

## Security considerations

Players cannot touch your timers directly, but they can influence them through commands. Unlimited creation is the danger.

The naive version:

*Fragment, not a complete file:*

```csharp
[ChatCommand("remindme")]
private void CmdRemindMe(BasePlayer player, string command, string[] args)
{
    float seconds = float.Parse(args[0]);
    timer.Once(seconds, () => player.ChatMessage("Reminder!"));
}
```

This has four problems. `float.Parse` throws on text or on missing arguments, so a player can fill the log with exceptions. A negative or huge value is accepted; a huge delay keeps a job in memory for the whole session. Nothing stops a player typing the command ten thousand times, which creates ten thousand scheduled jobs and a memory and processing cost that grows with each. And the lambda keeps the `player` object alive after they disconnect.

The safe version is the one in the example: `TryParse` with a range, one reminder per player, a handle stored in a dictionary, cancellation on disconnect, and a callback that works with an ID text. Also remember:

- Only users with the permission can start the global countdown, and the maximum length is limited.
- Do not run an administrator action from a timer without re-checking that it is still allowed when it fires; a permission can be revoked during the delay.
- Do not write secrets into chat messages produced by timers.

## Performance considerations

- Each active timer is a small object the server must track and check. Hundreds of per-player timers are acceptable; hundreds of thousands are not. Limit the count per player and cancel on disconnect.
- Keep callbacks tiny. A callback that loops through all players once per second is fine on a small server; a callback that finds and scans every entity in the world is not. If a job is large, split it (see [Coroutines and asynchronous operations](Academy-L084-Coroutines-and-asynchronous-operations)).
- Use one shared repeating timer for many similar jobs instead of one timer per item. For example, one `Every(1f, ...)` that checks a list of deadlines is cheaper than a timer per player when the number of players is large.
- Choose long intervals for housekeeping. Saving data every two minutes is enough for most plugins; saving every second is not.
- Reuse and release: Oxide documents that `Destroy()` does not return the timer object to the pool, while `DestroyToPool()` and `timer.Destroy(ref t)` do. Prefer `timer.Destroy(ref t)` in code that creates timers often.
- Avoid string building in `Every` callbacks that run very often. Build text only when a message will actually be sent.

## Practice exercises

1. **Warm-up.** Change the status timer to run every 300 seconds and print the number of players currently online.
2. **Validation.** Make `/remindme` accept an optional second argument, a word of up to 20 characters, to include in the reminder. Reject longer text.
3. **Cleanup.** Replace `DestroyTimer` by Oxide's `timer.Destroy(ref countdownTimer)` and explain what changes for pooling.
4. **Pause.** Add `/pausecountdown` that stores the remaining seconds and destroys the timer, and `/resumecountdown` that starts a new `Repeat` for the remaining seconds.
5. **Review.** Write a list of every moment in the plugin's life when a timer could outlive what it was for, and the line that deals with each.

## Exercise solutions

<details>
<summary>Solution 1</summary>

Change the constant to `timer.Every(300f, LogStatus);` and in `LogStatus` add `BasePlayer.activePlayerList.Count`. The list type was not confirmed to expose `Count`, so check your IDE; if it does not, count with a `foreach` loop and an integer counter.

</details>


<details>
<summary>Solution 2</summary>

Read `args.Length` (1 or 2). If it is 2, check `args[1].Length <= 20`, and use it in the message. Keep the reminder text out of any command or file path. Truncate or reject, never trust length.

</details>


<details>
<summary>Solution 3</summary>

Use `timer.Destroy(ref countdownTimer);`. According to the Oxide documentation this also returns the timer to the pool and sets the variable to `null`, so the object can be reused. `Destroy()` alone does not return it to the pool. Check for `null` first, because the handle may already be gone.

</details>


<details>
<summary>Solution 4</summary>

Keep the remaining seconds in `secondsLeft` (it is already updated each tick). Pause: `DestroyTimer(ref countdownTimer);`. Resume: if `secondsLeft > 0` and `countdownTimer == null`, start `countdownTimer = timer.Repeat(1f, secondsLeft, CountdownTick);`. Check permission in both commands.

</details>


<details>
<summary>Solution 5</summary>

Plugin unload: `Unload()` destroys the countdown, status and reminder timers. Player disconnects: `OnPlayerDisconnected` destroys the reminder. Countdown finished: `CountdownTick` sets the handle to `null`. Admin cancels: `CmdCancelCountdown` destroys and nulls it. Reminder fires: the callback removes the entry from the dictionary.

</details>


## Knowledge check

**Question:** Which call runs an action once after a delay?

- `timer.Once(seconds, action)`
- `timer.Every(seconds, action)`
- `timer.Repeat(seconds, 0, action)`
- `NextFrame(action)`

<details>
<summary>Show the answer</summary>

**Answer:** `timer.Once(seconds, action)`

`Once` runs one time after the delay; `Every` repeats until destroyed; `NextFrame` has no chosen delay.

</details>


**Question:** Why does the reminder callback look the player up by ID instead of using the `player` variable from the command?

- The command variable is too slow
- The player may have disconnected before the timer fires, so a stored player object could be stale
- Lambdas cannot use variables
- IDs are faster to print

<details>
<summary>Show the answer</summary>

**Answer:** The player may have disconnected before the timer fires, so a stored player object could be stale

Looking up by ID text at the moment of use reflects who is online now.

</details>


**Question:** What is the benefit of storing a timer handle in a field?

- The timer runs faster
- You can destroy that timer later
- It makes the timer repeat
- It saves the timer to disk

<details>
<summary>Show the answer</summary>

**Answer:** You can destroy that timer later

Only a stored handle lets you cancel the job when its reason has gone.

</details>


**Question:** What does `timer.Every` do when the plugin unloads on Oxide?

- It keeps running forever
- It is destroyed, because timers owned by the plugin are cleaned up
- It runs once more and crashes
- It is moved to another plugin

<details>
<summary>Show the answer</summary>

**Answer:** It is destroyed, because timers owned by the plugin are cleaned up

Oxide documents that `Every` runs until destroyed or the plugin unloads, and timers with an owner are destroyed when the owner is removed.

</details>


## Further reading

- [Oxide timers guide](https://docs.oxidemod.com/guides/developers/timers): the documented behaviour of `Once`, `Every`, `Repeat`, `NextFrame` and `NextTick`.
- [Oxide PluginTimers source](https://github.com/OxideMod/Oxide.CSharp/blob/develop/src/PluginTimers.cs): the per-plugin timer wrapper and the `Destroy(ref Timer)` method.
- [Oxide core Timer source](https://github.com/OxideMod/Oxide.Core/blob/develop/src/Libraries/Timer.cs): where owned timers are destroyed when the owner unloads.
- [Carbon timers documentation](https://github.com/CarbonCommunity/Carbon.Documentation/tree/main/docs/devs/features/timers.md): Carbon's timer calls and its notes on `NextFrame` and `NextTick`.


---

← [L082 Reusable plugin APIs](Academy-L082-Reusable-plugin-APIs) | [L084 Coroutines and asynchronous operations](Academy-L084-Coroutines-and-asynchronous-operations) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
