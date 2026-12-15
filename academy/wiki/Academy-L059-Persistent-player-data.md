[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L059 Persistent player data

| | |
| --- | --- |
| Module | 7 · Configuration and data storage |
| Level | Intermediate |
| Time | About 45 minutes |
| Framework | Oxide |

**What you will learn**

- Design a small data class that holds one record per player, keyed by the player's id string
- Load the data when the plugin starts and survive a missing or corrupt data file
- Save on OnServerSave, on Unload and after important changes, and explain the trade-off
- Explain why a SteamID is personal data and apply data minimisation

**Before you start**

- [L056 Reading and saving settings](Academy-L056-Reading-and-saving-settings)
- [L058 Malformed configuration recovery](Academy-L058-Malformed-configuration-recovery)
- [L038 Player connections and disconnections](Academy-L038-Player-connections-and-disconnections)


## In plain English

A plugin forgets everything when it stops. The numbers it kept in its variables live in the computer's memory (RAM), and memory is emptied whenever the plugin is reloaded, the server restarts or the machine loses power. If your plugin counts how many times each player has joined, that count must be written to a file on disk, and read back the next time the plugin starts. Information that survives like this is called **persistent** data.

In this lesson you will build a small plugin that remembers, for every player, how many times they have joined and when they were last seen. Along the way you will meet four ideas that every data-keeping plugin needs:

- **A data class.** A *class* is a named blueprint that groups related values together. Your data class describes what the file holds: a table of player records, and inside each record a visit count and a timestamp.
- **A key.** The table is looked up by a *key*, a value that identifies one player. You will use the player's SteamID written as text (`player.UserIDString`).
- **Loading and saving.** *Loading* reads the file into memory when the plugin starts. *Saving* writes memory back to the file. Doing both at the right moments is most of the craft.
- **Failure handling.** Files go missing and files get damaged (a crash in the middle of a write, an administrator's typing mistake). A professional plugin expects both and does not lose players' data because of them.

The data is stored as **JSON** (JavaScript Object Notation), a plain-text format of named values in curly braces. If JSON is new to you, read [JSON fundamentals](Academy-L053-JSON-fundamentals) first. You will also reuse ideas from [Reading and saving settings](Academy-L056-Reading-and-saving-settings) and [Malformed configuration recovery](Academy-L058-Malformed-configuration-recovery); data files follow the same pattern as configuration files but change constantly while the server runs.

One more idea runs through the whole lesson: **store only what you need**. A SteamID is a number that points to a real person's Steam account, so a file full of SteamIDs is a file about real people. You will learn what that means in the Security section and design the example so that a player can delete their own record.

## Compatibility and framework notes

This lesson targets **Oxide** first (the framework whose plugins live in `oxide/plugins`) and works the same way on **Carbon**, which provides an Oxide-compatible data API.

| Item | Oxide | Carbon |
| --- | --- | --- |
| Plugin folder | `oxide/plugins` | `carbon/plugins` |
| Data folder | `oxide/data` | `carbon/data` |
| Data API | `Interface.Oxide.DataFileSystem` | The same name; Carbon implements `GetFile`, `ExistsDatafile`, `ReadObject<T>` and `WriteObject<T>` with the same shape |
| Reload command | `oxide.reload PlayerVisits` | `c.reload PlayerVisits` |

What is the same: the file name you pass is relative to the data folder and you leave off `.json`. A name such as `PlayerVisits` becomes `oxide/data/PlayerVisits.json`. Names may include a subfolder, for example `PlayerVisits/records`, and are sanitised by the data system.

What is not confirmed for Carbon:

> **Unverified:** Carbon's source shows that its `DataFileSystem` exposes the same methods as Oxide's, but it is not confirmed that the `OnServerSave` hook fires on Carbon in the same way. Treat saving on `OnServerSave` as an Oxide convention and also save after important changes and in `Unload`, which keeps your data safe either way.

> **Unverified:** Saving plugin data on `OnServerSave` and `Unload` is a community convention. Oxide's documentation does not state it as a rule. The hook `OnServerSave` itself is a documented Oxide hook that fires at the start of the server's automatic save.

> **Unverified:** Game members such as `BasePlayer`, `player.UserIDString` and `player.ChatMessage(...)` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

Every code example in this lesson is **source-reviewed only: not compiled, not executed, not runtime-qualified**.

## Step by step

You will create the plugin, understand its file, and then inspect the data it writes.

1. Open your server folder. On a server with Oxide, go to `oxide/plugins`. On Carbon, go to `carbon/plugins`.
2. Create a new text file named exactly `PlayerVisits.cs`. The file name must equal the class name inside it, including capital letters.
3. Copy the complete example from the next section into the file and save it. Both frameworks watch the plugin folder and compile a new or changed file by themselves.
4. Watch the server console for a line that says the plugin loaded. If it printed a compile error instead, read the message: it names the line. See [Reading logs and the console while developing](Academy-L103-Reading-logs-and-the-console-while-developing).
5. Join the server as a player (or have a test player join). The plugin records the visit in memory.
6. Make the plugin write the data. The quickest way is to reload it, because `Unload` saves. On Oxide type this in the server console:

   ```text
   oxide.reload PlayerVisits
   ```

   On Carbon type `c.reload PlayerVisits`.
7. Open the data file and read it. On Windows (PowerShell), from the server folder:

   ```powershell
   Get-Content .\oxide\data\PlayerVisits.json
   ```

   On Ubuntu (bash), from the server folder:

   ```bash
   cat oxide/data/PlayerVisits.json
   ```

   For Carbon replace `oxide` with `carbon`.
8. In the game chat type `/visits`. The plugin answers with your own record. Type `/visits_forget` to delete your record.

## Complete example

Save this as `PlayerVisits.cs`.

**PlayerVisits.cs** (complete file)

```csharp
using System;
using System.Collections.Generic;
using Oxide.Core;

namespace Oxide.Plugins
{
    [Info("Player Visits", "WildCat Studio", "1.0.0")]
    public class PlayerVisits : RustPlugin
    {
        private const string DataName = "PlayerVisits";
        private const string BackupName = "PlayerVisits_backup";

        private StoredData data;
        private string saveName = DataName;
        private bool dirty;

        private class StoredData
        {
            public int SchemaVersion = 1;
            public Dictionary<string, PlayerRecord> Players = new Dictionary<string, PlayerRecord>();
        }

        private class PlayerRecord
        {
            public int Visits;
            public string LastSeenUtc = "";
        }

        private void Loaded()
        {
            LoadData();
        }

        private void OnServerSave()
        {
            SaveData();
        }

        private void Unload()
        {
            SaveData();
        }

        private void OnPlayerConnected(BasePlayer player)
        {
            if (data == null || player == null) return;

            PlayerRecord record;
            if (!data.Players.TryGetValue(player.UserIDString, out record))
            {
                record = new PlayerRecord();
                data.Players[player.UserIDString] = record;
            }

            record.Visits++;
            record.LastSeenUtc = DateTime.UtcNow.ToString("o");
            dirty = true;
        }

        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            if (data == null || player == null) return;

            PlayerRecord record;
            if (data.Players.TryGetValue(player.UserIDString, out record))
            {
                record.LastSeenUtc = DateTime.UtcNow.ToString("o");
                dirty = true;
            }
        }

        [ChatCommand("visits")]
        private void CmdVisits(BasePlayer player, string command, string[] args)
        {
            PlayerRecord record;
            if (data == null || !data.Players.TryGetValue(player.UserIDString, out record))
            {
                player.ChatMessage("There is no visit record for you yet.");
                return;
            }

            player.ChatMessage("You have joined " + record.Visits + " time(s). Last seen (UTC): " + record.LastSeenUtc);
        }

        [ChatCommand("visits_forget")]
        private void CmdForget(BasePlayer player, string command, string[] args)
        {
            bool removed = data != null && data.Players.Remove(player.UserIDString);
            if (removed)
            {
                dirty = true;
                SaveData();
                player.ChatMessage("Your visit record has been deleted.");
            }
            else
            {
                player.ChatMessage("There was no record to delete.");
            }
        }

        private void LoadData()
        {
            if (!Interface.Oxide.DataFileSystem.ExistsDatafile(DataName))
            {
                data = new StoredData();
                return;
            }

            data = TryRead(DataName);
            if (data != null)
            {
                Interface.Oxide.DataFileSystem.WriteObject(BackupName, data);
                return;
            }

            // The main file exists but could not be read. Never overwrite it:
            // keep it for the administrator and save to a different name.
            saveName = DataName + "_recovered";
            PrintError("The data file '" + DataName + "' is damaged. It will not be overwritten. New data goes to '" + saveName + "'.");

            // Data saved by an earlier run after the same failure comes first,
            // then the snapshot taken at the last good start-up.
            data = TryRead(saveName);
            if (data != null)
            {
                PrintWarning("Continuing with the data in '" + saveName + "'.");
                return;
            }

            data = TryRead(BackupName);
            if (data != null)
            {
                PrintWarning("Recovered the data from '" + BackupName + "'.");
                dirty = true;
                return;
            }

            data = new StoredData();
            PrintWarning("No usable backup was found. Starting with empty data.");
        }

        private StoredData TryRead(string name)
        {
            if (!Interface.Oxide.DataFileSystem.ExistsDatafile(name)) return null;

            try
            {
                StoredData loaded = Interface.Oxide.DataFileSystem.ReadObject<StoredData>(name);
                if (loaded != null && loaded.Players == null)
                {
                    loaded.Players = new Dictionary<string, PlayerRecord>();
                }
                return loaded;
            }
            catch (Exception ex)
            {
                PrintError("Could not read data file '" + name + "': " + ex.GetType().Name);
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

**The `using` lines.** A `using` line lets you write short names. `System` provides `DateTime` and `Exception`, `System.Collections.Generic` provides `Dictionary`, and `Oxide.Core` provides `Interface`, the doorway to Oxide's own services.

**The namespace and class line.** `namespace Oxide.Plugins` is the folder-like grouping Oxide expects. The class declaration `public class PlayerVisits : RustPlugin` sits on one line, and the file name matches the class name. There is no constructor.

**Fields.** `data` holds the loaded records while the server runs. `saveName` is the file name used for saving; it normally equals `DataName`. `dirty` is a flag meaning "memory has changes that the file does not have yet". It lets `SaveData` do nothing when nothing changed, which avoids pointless disk writes.

**The data classes.** `StoredData` is the whole file. `SchemaVersion` records the layout of the file so that a future version of your plugin can upgrade old files; [Configuration and data migrations](Academy-L061-Configuration-and-data-migrations) uses it. `Players` is a `Dictionary<string, PlayerRecord>`: a table that maps a text key (the player id) to a record. Each `PlayerRecord` holds a visit count and a last-seen time. The time is stored as text in the round-trip format (`"o"`) so that the file is easy to read and carries no time-zone ambiguity (`UTC` means the world-wide reference time).

The data system creates an empty `StoredData` itself when it needs a default, which is why the class has no constructor with parameters.

**The hooks.** A *hook* is a method with a special name that Oxide calls when something happens. `Loaded()` runs once after the plugin starts, so it is a safe place to read data. `OnServerSave()` runs when the server saves its world. `Unload()` runs when the plugin is stopped or reloaded. `OnPlayerConnected` and `OnPlayerDisconnected` update the record in memory and set `dirty`.

**`LoadData`.** It checks `ExistsDatafile` first. This matters because `ReadObject` creates and writes a default file when the file is missing, so calling it blindly on a first run would write an empty file you did not ask for. If the file exists, `TryRead` reads it inside `try`/`catch`. A `try` block runs code that may fail; if it throws an *exception* (an error object), the `catch` block handles it instead of crashing the plugin.

After a successful read, the plugin writes a second file, `PlayerVisits_backup`, holding exactly what it read. That copy is a known-good snapshot taken at start-up. If the main file is damaged on a later start, the backup is the fallback.

If the main file exists but is unreadable, the plugin does two careful things. It switches `saveName` to `PlayerVisits_recovered` so the damaged file is left untouched for an administrator to repair, and it looks for data to continue with: first `PlayerVisits_recovered` (written by an earlier run after the same failure, so that run's changes are not lost at the next restart), then the backup. Only when both are missing or unreadable does it start empty, and it says so loudly in the console.

**`TryRead`.** It returns `null` (the value meaning "nothing") when the file is missing or unreadable. The extra check on `Players` guards against a file that contains `"Players": null`.

**`SaveData`.** It writes only when `dirty` is true and then clears the flag.

**The commands.** `[ChatCommand("visits")]` turns the method below it into the chat command `/visits`. The method receives the `BasePlayer` who typed it, the command name and the arguments. It reads only the caller's own record. `/visits_forget` removes the caller's own record and saves at once, because deleting is an important change that the player expects to be final.

## Expected behavior

If the plugin loads, you should see a load message in the console and no compile errors. When a player joins, nothing appears in chat, but the record is created in memory. After you reload the plugin (or when the server's automatic save runs), a file `oxide/data/PlayerVisits.json` (or `carbon/data/PlayerVisits.json`) should exist, and a second file `PlayerVisits_backup.json` should appear after the next start.

The main file should look similar to this, with your own SteamID in place of the sample one:

```json
{
  "SchemaVersion": 1,
  "Players": {
    "76561198000000000": {
      "Visits": 3,
      "LastSeenUtc": "2026-12-15T18:04:11.2650000Z"
    }
  }
}
```

In chat, `/visits` should answer with the count and the last-seen time, and `/visits_forget` should confirm deletion. After `/visits_forget`, the file should no longer contain your id. If you deliberately damage the file (delete a closing brace) and reload, you should see an error in the console saying the file is damaged and a warning that data was recovered from the backup.

## Common mistakes

- **Keying by display name.** Names change, repeat and can be copied. Key by `UserIDString`.
- **Calling `ReadObject` without `ExistsDatafile` on a first run.** It writes an empty default file. That is harmless here but surprising, and it hides the difference between "first run" and "file was deleted".
- **A data class with a constructor that needs parameters.** `ReadObject<T>` must be able to create an empty `T`. Give data classes a parameterless form.
- **Forgetting to save.** If you only mutate memory, a crash or a reload loses the changes. Check that `Unload` and `OnServerSave` call `SaveData`.
- **Saving in `Unload` but not clearing state.** After a reload the new plugin instance loads fresh from disk; do not rely on static variables carrying over.
- **Using `.json` in the name.** `WriteObject("PlayerVisits.json", ...)` is not the documented form. Pass `PlayerVisits`.
- **Editing the file while the plugin runs.** The plugin overwrites your edit at the next save. Unload the plugin first (`oxide.unload PlayerVisits`), edit, then load it.
- **Class declaration split over two lines or file name different from the class name.** The loader will not find the plugin.

## Troubleshooting

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| No data file appears | Nothing marked the data `dirty`, or the plugin never unloaded or saved | Join the server, then reload the plugin; check the console for errors |
| Console says the data file is damaged | Invalid JSON (missing comma, brace or quote) | Open the file in an editor that checks JSON, repair it, copy it over `PlayerVisits.json` while the plugin is unloaded, then load the plugin |
| Visits always show 1 | The file is being replaced each start, or each load fails and starts empty | Read the console for the error line on load; confirm the backup exists |
| `/visits` does nothing | The plugin did not compile, or another plugin uses the same command | Look for compile errors; see [Designing commands](Academy-L105-Designing-commands-names-help-text-and-conflicts) |
| Data appears in `PlayerVisits_recovered.json` | The main file was damaged at load time | This is intentional, and the plugin reads this file again at the next start, so nothing is lost. Repair the main file, merge the two by hand, and reload |

Always read the console first. Oxide reports compile errors with the file and line, and `PrintError` lines from your own code appear there too.

## Security considerations

**Log the exception type, not its message.** When a data file cannot be read, the examples log `ex.GetType().Name`. A parser's message can quote part of the file, including a SteamID or other player data, and the console log may be copied into bug reports. See [Malformed configuration recovery](Academy-L058-Malformed-configuration-recovery).

**Naive version: keying by name and exposing other players' records.** Imagine this version:

*Fragment, not a complete file:*

```csharp
[ChatCommand("visits")]
private void CmdVisits(BasePlayer player, string command, string[] args)
{
    string who = args.Length > 0 ? args[0] : player.displayName;
    player.ChatMessage(who + ": " + data.Players[who].Visits);
}
```

It is unsafe for several reasons. A player can name themselves like someone else and read or confuse that person's record. `args[0]` is text typed by the player, so any name can be requested, and `data.Players[who]` throws an exception when the key is missing, which a player can trigger at will. And it lets every player look up when any other player was last online, which is information about people's habits.

The safer version, as in the complete example, keys by `UserIDString`, lets a player see only their own record and uses `TryGetValue`, which reports "not found" instead of failing. If you add an administrator view later, protect it with a permission as in [Permission registration](Academy-L045-Permission-registration).

**SteamIDs are personal data.** In many jurisdictions, including the European Union, *personal data* means any information relating to an identifiable person. The European Commission lists examples such as IP addresses and cookie identifiers. A SteamID is a permanent identifier that leads to a public profile, so treating a file of SteamIDs as personal data is the cautious reading. This is general information, not legal advice; whether and how rules apply to your server depends on where you and your players are and on what you do with the data.

Practical habits that follow from the principle of *data minimisation* (collect only what your purpose requires):

- Store the smallest set of fields that gives the feature. This plugin stores a count and a time, not names, not IP addresses.
- Do not log SteamIDs more widely than needed.
- Give players a way to delete their record, as `/visits_forget` does. Rules in some places grant a right to erasure.
- Delete old records you no longer need (Exercise 3).
- Keep data files out of public places. Never post them in bug reports; remove or replace the ids first.
- If you publish a plugin that stores personal data, say so in its description. [Credentials and player privacy](Academy-L093-Credentials-and-player-privacy) covers this in depth.

**A damaged file is a risk too.** If your plugin overwrote a damaged file with an empty one, one typing mistake by an administrator would erase every player's history. The plugin therefore never overwrites a file it could not read.

## Performance considerations

- `WriteObject` turns the entire object into text and writes it. With thousands of players that is real work done on the main thread (the single thread that also runs the game), so do not call it on hot hooks that fire many times per second. This plugin sets a flag in `OnPlayerConnected` and writes later.
- The dirty flag keeps `OnServerSave` cheap on a quiet server: no change, no write.
- `OnServerSave` fires at each automatic world save. The hook itself is cheap (it fires once per automatic save), but your own work inside it is your responsibility.
- A dictionary lookup by key is fast. Searching through a list for a player on every event is not; prefer dictionaries.
- Large files take longer to load at start-up. Prune old records.
- The backup write at load time doubles the start-up write once per load, not per save.

## Practice exercises

1. **Add a field.** Add `FirstSeenUtc` to `PlayerRecord`, set it when the record is created and show it in `/visits`.
2. **Safer output.** In `CmdVisits`, make the message read "joined once" when `Visits` is 1 and "joined N times" otherwise.
3. **Retention.** Add a console-less cleanup: in `Loaded`, after loading, remove every record whose `LastSeenUtc` is older than 180 days. Parse with `DateTime.TryParse` and skip records that fail to parse.
4. **Save after N changes.** Change the plugin so that it also saves immediately once 20 records have changed since the last save. Explain what you gain and what you pay.
5. **Admin lookup.** Add `/visits_of <steamid>` that requires a permission `playervisits.admin`, registered in `Init()`. It must reject ids that are not 17 digits long and must never throw on bad input.

## Exercise solutions

<details>
<summary>Solution 1</summary>

Add `public string FirstSeenUtc = "";` to `PlayerRecord`. In `OnPlayerConnected`, inside the branch that creates a new record, set `record.FirstSeenUtc = DateTime.UtcNow.ToString("o");`. Old files that lack the field load with the default empty string, which is why the field has an initial value. Show it by adding `" First seen: " + record.FirstSeenUtc` to the chat message. Because the layout changed, a careful author would raise `SchemaVersion`; see [Configuration and data migrations](Academy-L061-Configuration-and-data-migrations).

</details>


<details>
<summary>Solution 2</summary>

*Fragment, not a complete file:*

```csharp
string times = record.Visits == 1 ? "once" : record.Visits + " times";
player.ChatMessage("You have joined " + times + ". Last seen (UTC): " + record.LastSeenUtc);
```
The `?:` operator picks one of two values depending on a condition. Hard-coded English text like this is what [Localization](Academy-L062-Localization) later replaces.

</details>


<details>
<summary>Solution 3</summary>

*Fragment, not a complete file:*

```csharp
private void PruneOldRecords()
{
    List<string> old = new List<string>();
    foreach (KeyValuePair<string, PlayerRecord> pair in data.Players)
    {
        DateTime seen;
        if (!DateTime.TryParse(pair.Value.LastSeenUtc, null, System.Globalization.DateTimeStyles.RoundtripKind, out seen)) continue;
        if ((DateTime.UtcNow - seen).TotalDays > 180) old.Add(pair.Key);
    }

    foreach (string key in old) data.Players.Remove(key);
    if (old.Count > 0) dirty = true;
}
```
Call `PruneOldRecords()` at the end of `Loaded()` after `LoadData()`. The two-step form (collect keys first, remove afterwards) is needed because removing from a dictionary while looping over it throws an exception. Records that cannot be parsed are kept, which is the safe choice.

</details>


<details>
<summary>Solution 4</summary>

Keep a counter `changesSinceSave`. Increase it wherever you set `dirty = true`; in `SaveData` reset it to 0. After increasing it, `if (changesSinceSave >= 20) SaveData();`. You gain a smaller window of lost data after a crash. You pay more disk writes on a busy server, each of which serialises the whole file. A timer-based save (see [Data across server restarts](Academy-L060-Data-across-server-restarts)) gives a similar benefit with more predictable cost.

</details>


<details>
<summary>Solution 5</summary>

Register the permission in `Init()`: `permission.RegisterPermission("playervisits.admin", this);`. In the command, first check `permission.UserHasPermission(player.UserIDString, "playervisits.admin")` and return a refusal message if false. Then check `args.Length == 1 && args[0].Length == 17`, check that every character is a digit with `char.IsDigit`, and use `TryGetValue` to look up the record. Because every step returns early on bad input, no path throws. Grant the permission with `oxide.grant user <name> playervisits.admin` (Carbon: `c.grant`).

</details>


## Knowledge check

**Question:** Why does the example call `ExistsDatafile` before `ReadObject`?

- Because `ReadObject` cannot read files that exist
- Because `ReadObject` writes a default file when the file is missing, which would hide a first run
- Because `ExistsDatafile` is faster than `try`/`catch`
- Because `ReadObject` deletes the file after reading

<details>
<summary>Show the answer</summary>

**Answer:** Because `ReadObject` writes a default file when the file is missing, which would hide a first run

Oxide's `ReadObject<T>` creates a default object and writes it to disk when the file is absent or deserialises to nothing.

</details>


**Question:** Which key is the safest way to identify a player in a data file?

- `player.displayName`
- The player's position in `BasePlayer.activePlayerList`
- `player.UserIDString`
- A random number created at each join

<details>
<summary>Show the answer</summary>

**Answer:** `player.UserIDString`

The SteamID text stays the same across sessions and cannot be chosen freely by another player, unlike a display name.

</details>


**Question:** What does the damaged-file branch of `LoadData` do with the unreadable main file?

- Deletes it and starts again
- Overwrites it with an empty file
- Leaves it untouched and saves new data under another name
- Renames it to `.bak` automatically

<details>
<summary>Show the answer</summary>

**Answer:** Leaves it untouched and saves new data under another name

Overwriting would turn one typing error into permanent loss; keeping the file lets an administrator repair it.

</details>


**Question:** Why is a SteamID treated as personal data by this course?

- Because Oxide marks it private
- Because it is a permanent identifier that leads to a real person's profile, so a file of them is information about identifiable people
- Because it is secret and cannot be shown in chat
- Because it contains the player's real name

<details>
<summary>Show the answer</summary>

**Answer:** Because it is a permanent identifier that leads to a real person's profile, so a file of them is information about identifiable people

The definition of personal data is information relating to an identifiable person; treating SteamIDs this way is the cautious, general reading and not legal advice.

</details>


## Further reading

- [Oxide documentation: data storage](https://docs.oxidemod.com/guides/developers/data-storage) for the official `ReadObject` and `WriteObject` guidance.
- [Oxide.Core DataFileSystem source](https://github.com/OxideMod/Oxide.Core/blob/develop/src/DataFileSystem.cs) to see that a missing file produces a default object.
- [Oxide.Core DynamicConfigFile source](https://github.com/OxideMod/Oxide.Core/blob/develop/src/Configuration/DynamicConfigFile.cs) to see that malformed JSON throws.
- [Oxide documentation: plugin lifecycle](https://docs.oxidemod.com/guides/developers/plugin-lifecycle) for when `Loaded` and `Unload` run.
- [European Commission: what is personal data](https://commission.europa.eu/law/law-topic/data-protection/reform/what-personal-data_en) for a general definition, not legal advice.
- [GDPR overview (informational site)](https://gdpr.eu/what-is-gdpr/) for data minimisation and related principles.


---

← [L058 Malformed configuration recovery](Academy-L058-Malformed-configuration-recovery) | [L060 Data across server restarts](Academy-L060-Data-across-server-restarts) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
