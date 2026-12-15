[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L060 Data across server restarts

| | |
| --- | --- |
| Module | 7 · Configuration and data storage |
| Level | Intermediate |
| Time | About 40 minutes |
| Framework | Oxide |

**What you will learn**

- Separate data that must persist from state that only lives in memory
- Describe what happens to plugin data on a clean restart, a plugin reload and a crash
- Use OnServerSave, OnServerShutdown, Unload and a repeating timer to limit data loss
- Rebuild in-memory state for players who are already online after a reload

**Before you start**

- [L059 Persistent player data](Academy-L059-Persistent-player-data)
- [L037 Plugin and server lifecycle](Academy-L037-Plugin-and-server-lifecycle)
- [L033 Timed announcements](Academy-L033-Timed-announcements)


## In plain English

A server does not run forever. An administrator restarts it to apply an update, it is stopped for maintenance, a plugin is reloaded after you edit it, or in the worst case the process crashes or the computer loses power. Each of these events ends the running program, and everything a plugin kept only in memory disappears with it. Only what has been **written to a file** can be found again afterwards.

This lesson is about the gap between "my plugin knows it" and "my plugin has saved it". In [Persistent player data](Academy-L059-Persistent-player-data) you stored a visit count. That was easy because a count changes only when a player joins. Now consider a playtime counter: the value grows every second a player is online. If you save only when the player disconnects, a crash while the player is online loses the whole session. You will learn to keep a small amount of in-memory bookkeeping and to **checkpoint** it, which means to move the elapsed time into the saved total at regular intervals, so that a crash costs at most a few minutes.

You will also meet three kinds of "ending":

- **Clean shutdown.** The server announces it is shutting down and plugins are unloaded in an orderly way. You get a chance to save.
- **Plugin reload.** Only your plugin is stopped and started again. The server and the other players keep going. Your plugin must pick up where it left off, including for players who are online at that moment.
- **Crash or power loss.** No warning and no chance to save. Only what was already on disk survives.

A good data plugin treats the third case as the design target. If you survive a crash, the other two follow.

New words in this lesson: a **checkpoint** is a deliberate save of progress part-way through something long; a **timer** is an Oxide tool that runs a piece of your code after a delay or repeatedly; a **hook** is a method with a special name that the framework calls when something happens.

## Compatibility and framework notes

This lesson targets **Oxide** and also applies to **Carbon**, which loads Oxide-style plugins.

| Item | Oxide | Carbon |
| --- | --- | --- |
| Data folder | `oxide/data` | `carbon/data` |
| Repeating timer | `timer.Every(seconds, action)` | `timer.Every(seconds, action)`; Carbon also offers `timer.In` |
| Timers when the plugin unloads | Destroyed automatically for timers created from the plugin's own `timer` field | Not confirmed; destroy your timer yourself in `Unload` |
| `OnServerSave` | Documented hook, fired at the start of the automatic save | Not confirmed |
| Reload command | `oxide.reload PlaytimeJournal` | `c.reload PlaytimeJournal` |

> **Unverified:** Whether Carbon destroys a plugin's timers on unload, and whether `OnServerSave` fires on Carbon, are not confirmed. The example destroys its timer in `Unload` and also saves from several other places so that it does not depend on either.

> **Unverified:** Whether `WriteObject` replaces the file atomically (all or nothing) is not stated in the sources read. Assume that a crash in the middle of a write can leave a damaged file. That is why [Persistent player data](Academy-L059-Persistent-player-data) keeps a backup.

> **Unverified:** Game members such as `BasePlayer.activePlayerList`, `player.UserIDString` and `player.ChatMessage(...)` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

Every code example here is **source-reviewed only: not compiled, not executed, not runtime-qualified**.

## Step by step

Begin by classifying your data, because this decides everything else.

1. Write down every value your plugin keeps. For a playtime plugin: total seconds per player, when the current session started, a flag meaning "something changed".
2. For each value ask: "If the server restarted right now, would players be upset to lose this?" Total seconds: yes, so it is **persistent**. Session start time: no, it is meaningless after a restart because the player is no longer connected, so it stays **in memory only**. The change flag: no.
3. Decide how much loss you accept. Playtime tolerates five minutes. A purchase balance tolerates none and would be saved immediately after every change.
4. Create `PlaytimeJournal.cs` in `oxide/plugins` (Carbon: `carbon/plugins`) and paste the complete example from the next section.
5. Start the server, join, and play for a minute. Then run `/playtime` in chat.
6. Rehearse a **reload**. In the server console type:

   ```text
   oxide.reload PlaytimeJournal
   ```

   On Carbon type `c.reload PlaytimeJournal`. Run `/playtime` again. The total should include the time before the reload, and the current session should continue.
7. Rehearse a **clean restart** of the server. Check the saved file afterwards. On Windows (PowerShell), from the server folder:

   ```powershell
   Get-Content .\oxide\data\PlaytimeJournal.json
   ```

   On Ubuntu (bash):

   ```bash
   cat oxide/data/PlaytimeJournal.json
   ```

8. Rehearse a **crash** on a test server only. Join, wait past one autosave interval (five minutes in the example), then stop the server process abruptly with your operating system's task manager or `kill`. On the next start, the total should include everything up to the last checkpoint, and at most five minutes are missing. Never practise this on a live server.

## Complete example

Save this as `PlaytimeJournal.cs`.

**PlaytimeJournal.cs** (complete file)

```csharp
using System;
using System.Collections.Generic;
using Oxide.Core;

namespace Oxide.Plugins
{
    [Info("Playtime Journal", "WildCat Studio", "1.0.0")]
    public class PlaytimeJournal : RustPlugin
    {
        private const string DataName = "PlaytimeJournal";
        private const float CheckpointSeconds = 300f;

        private StoredData data;
        private string saveName = DataName;
        private bool dirty;
        private Timer checkpointTimer;

        // In memory only: never written to disk.
        private readonly Dictionary<string, DateTime> sessionStart = new Dictionary<string, DateTime>();

        private class StoredData
        {
            public int SchemaVersion = 1;
            public Dictionary<string, PlayTime> Players = new Dictionary<string, PlayTime>();
        }

        private class PlayTime
        {
            public double TotalSeconds;
            public int Sessions;
        }

        private void Loaded()
        {
            LoadData();
        }

        private void OnServerInitialized()
        {
            // Also runs after a reload, when players are already online.
            foreach (BasePlayer player in BasePlayer.activePlayerList)
            {
                StartSession(player);
            }

            checkpointTimer = timer.Every(CheckpointSeconds, () =>
            {
                Checkpoint();
                SaveData();
            });
        }

        private void OnServerSave()
        {
            Checkpoint();
            SaveData();
        }

        private void OnServerShutdown()
        {
            Checkpoint();
            SaveData();
        }

        private void Unload()
        {
            if (checkpointTimer != null) checkpointTimer.Destroy();
            Checkpoint();
            SaveData();
        }

        private void OnPlayerConnected(BasePlayer player)
        {
            StartSession(player);
        }

        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            if (player == null) return;

            CloseSession(player.UserIDString);
        }

        [ChatCommand("playtime")]
        private void CmdPlaytime(BasePlayer player, string command, string[] args)
        {
            double total = 0;
            PlayTime record;
            if (data != null && data.Players.TryGetValue(player.UserIDString, out record))
            {
                total = record.TotalSeconds;
            }

            DateTime started;
            if (sessionStart.TryGetValue(player.UserIDString, out started))
            {
                total += Elapsed(started, DateTime.UtcNow);
            }

            player.ChatMessage("Your total playtime: " + FormatHours(total));
        }

        private void StartSession(BasePlayer player)
        {
            if (data == null || player == null) return;

            string id = player.UserIDString;
            if (sessionStart.ContainsKey(id)) return;

            sessionStart[id] = DateTime.UtcNow;
            GetRecord(id).Sessions++;
            dirty = true;
        }

        private void CloseSession(string id)
        {
            DateTime started;
            if (data == null || !sessionStart.TryGetValue(id, out started)) return;

            GetRecord(id).TotalSeconds += Elapsed(started, DateTime.UtcNow);
            sessionStart.Remove(id);
            dirty = true;
        }

        // Moves elapsed time of every open session into the saved totals.
        private void Checkpoint()
        {
            if (data == null) return;

            DateTime now = DateTime.UtcNow;
            List<string> ids = new List<string>(sessionStart.Keys);
            foreach (string id in ids)
            {
                GetRecord(id).TotalSeconds += Elapsed(sessionStart[id], now);
                sessionStart[id] = now;
                dirty = true;
            }
        }

        private PlayTime GetRecord(string id)
        {
            PlayTime record;
            if (!data.Players.TryGetValue(id, out record))
            {
                record = new PlayTime();
                data.Players[id] = record;
            }
            return record;
        }

        private static double Elapsed(DateTime from, DateTime to)
        {
            // A clock that moved backwards must never subtract time.
            return Math.Max(0, (to - from).TotalSeconds);
        }

        private static string FormatHours(double seconds)
        {
            return Math.Floor(seconds / 3600) + "h " + Math.Floor((seconds % 3600) / 60) + "m";
        }

        private void LoadData()
        {
            if (!Interface.Oxide.DataFileSystem.ExistsDatafile(DataName))
            {
                data = new StoredData();
                return;
            }

            data = TryRead(DataName);
            if (data == null)
            {
                // The main file could not be read. Never overwrite it: save under another name.
                saveName = DataName + "_recovered";
                PrintWarning("The data file '" + DataName + "' is damaged and was left alone. New data goes to '" + saveName + "'.");

                // Data saved by an earlier run after the same failure is read first.
                data = TryRead(saveName);
                if (data == null)
                {
                    data = new StoredData();
                }
            }
        }

        private StoredData TryRead(string name)
        {
            if (!Interface.Oxide.DataFileSystem.ExistsDatafile(name)) return null;

            try
            {
                StoredData loaded = Interface.Oxide.DataFileSystem.ReadObject<StoredData>(name);
                if (loaded != null && loaded.Players == null)
                {
                    loaded.Players = new Dictionary<string, PlayTime>();
                }
                return loaded;
            }
            catch (Exception ex)
            {
                PrintError("Data file '" + name + "' could not be read: " + ex.GetType().Name);
                return null;
            }
        }

        private void SaveData()
        {
            if (data == null || !dirty) return;

            Interface.Oxide.DataFileSystem.WriteObject(saveName, data);
            dirty = false;
        }
    }
}
```

## How the code works

**What is persistent and what is not.** Two fields describe the whole design. `data` is persistent: it is loaded from and saved to the file. `sessionStart` is declared `readonly` (assigned once, never replaced) and is never written to disk. It records the moment each online player's current session began. After a restart nobody is online, so an empty dictionary is the correct state.

**`Loaded`.** It reads the file. The file name constant `DataName` is the name without `.json`. The `LoadData` method uses the same defensive pattern as in [Persistent player data](Academy-L059-Persistent-player-data) in a shorter form: no file means start empty, a read error is caught and reported (`TryRead` returns `null` instead of crashing), and a damaged file is never overwritten because `saveName` switches to a recovery name. The next start reads that `_recovered` file first, so data saved after a failure is not thrown away. This shorter form has no start-up backup copy; [Persistent player data](Academy-L059-Persistent-player-data) shows the fuller version.

**`OnServerInitialized`.** This hook runs once the server has finished starting. Oxide also calls it when you reload a plugin on a running server. That is exactly why the example loops over `BasePlayer.activePlayerList` (the list of players currently connected) and calls `StartSession` for each: after a reload, `OnPlayerConnected` will not fire again for people who are already online, so without this loop their time would not be counted until they reconnect. `StartSession` ignores a player who already has a session, so calling it twice is harmless.

The same method creates the **repeating timer**. `timer.Every(300f, ...)` runs the code in the lambda (a short unnamed method written as `() => { ... }`) every 300 seconds. The timer object is kept in `checkpointTimer` so that `Unload` can destroy it.

**`Checkpoint`.** For every open session it adds the elapsed seconds to the persistent total and moves the session start to "now". Afterwards the persisted total is up to date, and the session continues from a fresh start. Notice that `Checkpoint` copies the keys into a new list before looping. Changing a dictionary while looping over it is an error in C#, and the new list avoids it.

**`Elapsed`.** It uses `Math.Max(0, ...)`. If an administrator or the operating system moves the clock backwards, a naive subtraction would give a negative time and quietly reduce a player's total. The maximum with zero prevents that.

**The save hooks.** `OnServerSave`, `OnServerShutdown`, `Unload` and the timer all call `Checkpoint()` then `SaveData()`. That is deliberate redundancy. Different stop paths exist (automatic save, orderly shutdown, plugin reload, timer), and each one gives your data a chance to reach disk. Because `SaveData` returns immediately when `dirty` is false, the redundancy costs nothing on a quiet server.

**`OnPlayerDisconnected`.** It closes the session, which adds the final elapsed time. It does not save to disk. The next checkpoint or save hook will, and the reason is explained in the Security section.

**`/playtime`.** It shows the saved total plus the elapsed time of the current open session, so the number is accurate between checkpoints.

## Expected behavior

If the plugin loads, you should see a normal load message and no errors. After you join and wait, `/playtime` should answer with a line such as `Your total playtime: 0h 7m`. After `oxide.reload PlaytimeJournal`, your total should be at least what it was before the reload and should keep increasing, because `OnServerInitialized` restarts your session. After a clean restart the file `oxide/data/PlaytimeJournal.json` (Carbon: `carbon/data/PlaytimeJournal.json`) should contain your id with a `TotalSeconds` value and a `Sessions` count. After a simulated crash on a test server, you should be missing at most about five minutes (the checkpoint interval) of playtime.

## Common mistakes

- **Saving only in `Unload`.** A crash never calls it. Save on a schedule as well.
- **Storing the session start in the saved data.** After a restart it would say "started three hours ago" for a player who is not even online and would add three hours of playtime.
- **Forgetting the reload case.** Initialising per-player state only in `OnPlayerConnected` leaves players who are already online with no session after a reload. Loop over the active players in `OnServerInitialized`.
- **Leaving the timer running after reload.** On Oxide a timer made from the plugin's `timer` field is destroyed when the plugin unloads; destroy it yourself anyway so that the code does not depend on this and so that Carbon behaviour is not a question.
- **Changing a dictionary while looping over it.** The runtime throws an exception. Copy the keys first as `Checkpoint` does.
- **Saving on every tiny change.** On a busy server this makes the disk the bottleneck.
- **Assuming `OnServerSave` always runs.** It is a convention to use it, not a guarantee. Keep the timer.

## Troubleshooting

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Total resets to zero after every reload | The data file is never written, or the load fails and starts empty | Look for `PrintError` lines; confirm `SaveData` runs by checking that `dirty` is set |
| Time doubles after reload | Two sessions are counted for the same player | Make `StartSession` ignore a player with an open session |
| Total jumps by hours after a restart | Session start was saved and reloaded | Keep session data out of the saved class |
| `/playtime` shows time but the file does not change | The plugin has not reached a save point yet | Wait for the checkpoint, reload the plugin, or check the file after `Unload` |
| Nothing is saved after a hard stop | Expected: only the last checkpoint is on disk | Shorten `CheckpointSeconds`, accept the loss or save more often for critical data |
| Console error mentions the data file | The JSON is damaged | Repair as in [Malformed configuration recovery](Academy-L058-Malformed-configuration-recovery); the damaged file is not overwritten |

## Security considerations

**Log the exception type, not its message.** When a data file cannot be read, the examples log `ex.GetType().Name`. A parser's message can quote part of the file, including a SteamID or other player data, and the console log may be copied into bug reports. See [Malformed configuration recovery](Academy-L058-Malformed-configuration-recovery).

**Naive version: save to disk on every disconnect.** A common first draft looks like this:

*Fragment, not a complete file:*

```csharp
private void OnPlayerDisconnected(BasePlayer player, string reason)
{
    CloseSession(player.UserIDString);
    Interface.Oxide.DataFileSystem.WriteObject("PlaytimeJournal", data);
}
```

It is unsafe because the number of disconnects is controlled by players. Anyone can join and leave repeatedly (or run a script that does), and every disconnect now rewrites the entire file on the server's main thread. With a large file that is enough to make the whole server stutter, which is a cheap way to disturb other players. The safer version in the example marks the data as changed (`dirty`) and lets the timer, the save hooks and `Unload` do the writing, so the number of writes depends on the clock and not on player behaviour.

**Do not trust the clock blindly.** A negative time difference must not reduce a total (`Elapsed` clamps it). Also consider an upper limit: a corrupted start time must not add a year of play in one step.

**Rewriting a file you could not read.** If the file is damaged and your code treats "could not read" as "empty" and then saves, one typing error erases all history. The example never overwrites an unreadable file.

**Personal data.** Playtime per SteamID is data about identifiable people; see [Persistent player data](Academy-L059-Persistent-player-data) and [Credentials and player privacy](Academy-L093-Credentials-and-player-privacy). Keep only the totals, not a log of every connect time, unless you need the log. This is general information, not legal advice.

## Performance considerations

- A checkpoint loops over every online player and does a few additions; with 200 players that is negligible. The cost to watch is the write: `WriteObject` serialises the whole file. The five-minute timer limits it to twelve writes an hour.
- `OnServerSave` and the timer may fire close together. Because `SaveData` clears the `dirty` flag, the second call does nothing.
- `OnPlayerConnected` and `OnPlayerDisconnected` fire per event and are not hot; there is no per-frame or per-tick work in this plugin. Do not move playtime counting into `OnTick` or `OnFrame`, which run constantly. Counting with timestamps removes the need for a per-second timer.
- A very short `CheckpointSeconds` such as 5 seconds on a large file turns the disk into a bottleneck. Choose the interval from the amount you can afford to lose.
- All of this runs on the main thread, so keep each step short.

## Practice exercises

1. **Change the interval.** Make the checkpoint interval 60 seconds and describe in one sentence the trade-off against 300 seconds.
2. **Show the session.** Extend `/playtime` to also print the length of the current session separately.
3. **Server uptime marker.** Add a field `LastCleanShutdownUtc` to `StoredData`, set it in `OnServerShutdown`, and on load log a warning when the field is empty but the file already holds players. Explain what that situation suggests.
4. **Critical change.** Add a command `/playtime_reset` that sets the caller's total to zero and saves immediately. Say why this change is saved at once but ordinary playtime is not.
5. **Idle protection.** Cap a single `Elapsed` result at six hours. Explain which failure that protects against.

## Exercise solutions

<details>
<summary>Solution 1</summary>

Change `CheckpointSeconds` to `60f`. A shorter interval loses less after a crash (at most about one minute) but serialises and writes the whole file five times as often, so disk work and main-thread time grow. For a small file that is fine; for a file with many thousands of players it is not.

</details>


<details>
<summary>Solution 2</summary>

*Fragment, not a complete file:*

```csharp
DateTime started;
double sessionSeconds = 0;
if (sessionStart.TryGetValue(player.UserIDString, out started))
{
    sessionSeconds = Elapsed(started, DateTime.UtcNow);
}
player.ChatMessage("Total: " + FormatHours(total) + ", this session: " + FormatHours(sessionSeconds));
```
Compute `sessionSeconds` before you add it to `total`, or keep two variables so the numbers do not mix.

</details>


<details>
<summary>Solution 3</summary>

Add `public string LastCleanShutdownUtc = "";` to `StoredData`. In `OnServerShutdown`, set it to `DateTime.UtcNow.ToString("o")`, set `dirty = true`, then save as before. At the end of `LoadData`, `if (string.IsNullOrEmpty(data.LastCleanShutdownUtc) && data.Players.Count > 0) PrintWarning("The last stop may not have been clean.");`. You will also need to clear the field after loading (set it to an empty string and mark `dirty`), otherwise a later crash would still show the old value. An empty value with existing players suggests the previous run ended without `OnServerShutdown`, for example after a crash. It is a hint, not proof, because the hook may also not fire in every situation.

</details>


<details>
<summary>Solution 4</summary>

*Fragment, not a complete file:*

```csharp
[ChatCommand("playtime_reset")]
private void CmdReset(BasePlayer player, string command, string[] args)
{
    PlayTime record = GetRecord(player.UserIDString);
    record.TotalSeconds = 0;
    sessionStart[player.UserIDString] = DateTime.UtcNow;
    dirty = true;
    SaveData();
    player.ChatMessage("Your playtime has been reset.");
}
```
Resetting is an explicit decision by a person who expects it to be final, and it happens rarely, so one immediate write is cheap and removes the risk that a crash brings the old value back. Ordinary playtime changes constantly and only needs to be near correct.

</details>


<details>
<summary>Solution 5</summary>

Change `Elapsed` to `return Math.Min(21600, Math.Max(0, (to - from).TotalSeconds));`. This protects against a wrong or corrupted start time (for example after a clock jump or an edited file) adding days to a total in one step. It does not replace checkpoints; the cap matters mostly when a checkpoint was missed for a long time.

</details>


## Knowledge check

**Question:** Which value in the example should NOT be saved to the data file?

- The total seconds for each player
- The time the current session started
- The count of sessions
- The schema version

<details>
<summary>Show the answer</summary>

**Answer:** The time the current session started

After a restart nobody is connected, so a stale session start would add time that never happened.

</details>


**Question:** Why does `OnServerInitialized` loop over the active players?

- After a plugin reload `OnPlayerConnected` does not fire again for players who are already online
- Because players must be kicked before saving
- Because the hook only runs on Carbon
- Because the loop saves the data file

<details>
<summary>Show the answer</summary>

**Answer:** After a plugin reload `OnPlayerConnected` does not fire again for players who are already online

A reload restarts your plugin but not the players' connections, so you must rebuild per-player state yourself.

</details>


**Question:** What is the main reason for a repeating timer that calls `Checkpoint` and `SaveData`?

- It makes the server faster
- It replaces the need for `Unload`
- It limits how much is lost when the server crashes and no save hook runs
- It stops players from reconnecting

<details>
<summary>Show the answer</summary>

**Answer:** It limits how much is lost when the server crashes and no save hook runs

Crashes give no warning; only data written before the crash survives, so regular checkpoints bound the loss.

</details>


**Question:** Why is saving on every disconnect a security and performance problem?

- Disconnects cannot be detected
- Players control how often they disconnect, so they can force many full-file writes on the main thread
- `WriteObject` only works once per hour
- It makes the file larger

<details>
<summary>Show the answer</summary>

**Answer:** Players control how often they disconnect, so they can force many full-file writes on the main thread

Work triggered by player behaviour must be bounded; a flag plus a timer ties the write rate to the clock.

</details>


## Further reading

- [Oxide documentation: plugin lifecycle](https://docs.oxidemod.com/guides/developers/plugin-lifecycle) for the order of `Init`, `Loaded`, `OnServerInitialized` and `Unload`.
- [Oxide documentation: server lifecycle](https://docs.oxidemod.com/guides/developers/server-lifecycle) for what the server does at start-up and shutdown.
- [Oxide documentation: data storage](https://docs.oxidemod.com/guides/developers/data-storage) for the data-file API used here.
- [Oxide.Core Timer source](https://github.com/OxideMod/Oxide.Core/blob/develop/src/Libraries/Timer.cs) for how timers are removed when their owner unloads.
- [Oxide.Core DataFileSystem source](https://github.com/OxideMod/Oxide.Core/blob/develop/src/DataFileSystem.cs) for the exact behaviour of `ReadObject` and `WriteObject`.


---

← [L059 Persistent player data](Academy-L059-Persistent-player-data) | [L104 Wipes and data lifetime](Academy-L104-Wipes-and-data-lifetime) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
