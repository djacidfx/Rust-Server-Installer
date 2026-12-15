[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L104 Wipes and data lifetime

| | |
| --- | --- |
| Module | 7 · Configuration and data storage |
| Level | Intermediate |
| Time | About 30 minutes |
| Framework | Oxide |

**What you will learn**

- Classify plugin data as per-session, per-wipe or lifetime and say which events it survives
- Use the OnNewSave hook to start a new wipe period and archive the old one
- Provide a permission-protected manual fallback for the wipe reset
- Explain why a Rust update or a damaged item reference can break old data and how to guard against it

**Before you start**

- [L059 Persistent player data](Academy-L059-Persistent-player-data)
- [L060 Data across server restarts](Academy-L060-Data-across-server-restarts)
- [L037 Plugin and server lifecycle](Academy-L037-Plugin-and-server-lifecycle)


## In plain English

Rust servers are **wiped** on a schedule. A *map wipe* deletes the world: buildings, items on the ground, and the map itself are replaced by a fresh one. Facepunch, the company that makes Rust, also releases a game update on a regular monthly cycle, and for many servers that monthly update acts as a forced wipe. Players expect their bases to vanish on wipe day. They do not expect every number your plugin keeps to behave the same way.

That is the key question of this lesson: **how long should each piece of data live?** Some data should disappear at a wipe (for example "kills this wipe"). Some should survive (for example "how many wipes has this player joined" or a donor's permission to use a feature). Some should disappear when the plugin reloads (a cached lookup). If you do not decide, the default is whatever your code happens to do, and that gives wrong results: a leaderboard that never resets, or a reward balance that is deleted by accident.

Think of three lifetimes:

- **Per session.** Lives in memory only. Gone when the player disconnects or the plugin reloads. Example: when the player's current session began.
- **Per wipe.** Saved in a data file but cleared when the map is wiped. Example: statistics for the current wipe.
- **Lifetime.** Saved in a data file and kept across wipes. Example: the number of wipes a player has taken part in, or opt-in and opt-out choices.

A *hook* is a method with a special name that the framework calls when something happens. For wipes Oxide offers the hook `OnNewSave`, which is called when the server finds that there is no save file for the map and therefore starts a new one. You will use it to start a new wipe period, but you will also build a safety net, because a hook that does not fire (or fires at an unexpected time) must not corrupt your data.

This lesson has a worked **retention plan** (what lives how long and why) and one complete plugin that implements it. If you have not stored player data before, read [Persistent player data](Academy-L059-Persistent-player-data) first; this lesson reuses its load and save pattern. To see what happens when the server stops or crashes, read [Data across server restarts](Academy-L060-Data-across-server-restarts).

## Compatibility and framework notes

This lesson targets **Oxide** and is expected to apply to **Carbon**.

| Item | Oxide | Carbon |
| --- | --- | --- |
| Hook `OnNewSave(string strFilename)` | Documented; fires when the save file does not exist (a wipe or a new map) | Not confirmed |
| Data folder | `oxide/data` | `carbon/data` |
| Permission grant | `oxide.grant user <name> wipereset.admin` | `c.grant user <name> wipereset.admin` |

> **Unverified:** The exact moment `OnNewSave` fires relative to your plugin's load is not documented in the sources read. On a normal boot plugins are loaded before the server finishes starting, so a plugin that is installed should see the hook, but you must not depend on it. That is why the example has a manual command as a fallback.

> **Unverified:** How an administrator performs a wipe (which files in the server's identity folder are deleted) is Rust server administration and is not covered by this course. Follow Facepunch's server documentation and your host's instructions. The plugin only reacts to the result.

> **Unverified:** The documentation reviewed for this course does not list which game updates change items, prefabs or entity names, so it cannot say what will break after a particular update. The advice below is defensive and general.

> **Unverified:** Game members such as `BasePlayer` and `player.UserIDString` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

Every code example here is **source-reviewed only: not compiled, not executed, not runtime-qualified**.

## Step by step

Start with a retention plan on paper. This is the real design work.

1. List every piece of data your plugin will keep.
2. For each item write the lifetime (session, wipe, lifetime) and the reason. Use this worked plan for the example plugin:

   | Data | Lifetime | Why |
   | --- | --- | --- |
   | Joins during the current wipe, per player | Per wipe | A statistic for the current wipe only; resets when the map resets |
   | Number of wipes the player took part in | Lifetime | Meaningful only if it survives wipes |
   | Current wipe number | Lifetime (counter) | Needed to name archives and to know where we are |
   | Time of the last wipe start | Lifetime | Protects against a hook firing twice |
   | Archive of the previous wipe | Kept until an administrator deletes it | Lets staff answer disputes ("my score was wrong") |
   | Which player is online right now | Per session (memory only) | Meaningless after a restart |

3. Mark each item that is personal data (anything linked to a SteamID). Decide for each how long you may reasonably keep it. Archives of old wipes are the part people forget; give them an owner and an expiry.
4. Create `WipeReset.cs` in `oxide/plugins` (Carbon: `carbon/plugins`) and paste the complete example below.
5. Register the administrator permission by loading the plugin, then grant it. In the server console on Oxide:

   ```text
   oxide.grant user <your name or id> wipereset.admin
   ```

   On Carbon use `c.grant user <your name or id> wipereset.admin`.
6. Join the server and type `/wipeinfo` to see the current wipe number and your counters.
7. Rehearse a wipe on a test server. Either wipe the test map as your hosting guide describes, or use the manual fallback. Type `/wipe_archive` (it will ask for confirmation), then `/wipe_archive confirm`.
8. Look at the files. On Windows (PowerShell) from the server folder:

   ```powershell
   Get-ChildItem .\oxide\data\WipeReset*
   ```

   On Ubuntu (bash):

   ```bash
   ls oxide/data/WipeReset*
   ```

   You should see the live file `WipeReset.json` and an archive file named for the wipe that ended.

## Complete example

Save this as `WipeReset.cs`.

**WipeReset.cs** (complete file)

```csharp
using System;
using System.Collections.Generic;
using Oxide.Core;

namespace Oxide.Plugins
{
    [Info("Wipe Reset", "WildCat Studio", "1.0.0")]
    [Description("Keeps per-wipe and lifetime player counters and archives the old wipe's data when a new wipe starts.")]
    public class WipeReset : RustPlugin
    {
        private const string DataName = "WipeReset";
        private const string AdminPermission = "wipereset.admin";
        private const double MinMinutesBetweenWipes = 10;

        private StoredData data;
        private string saveName = DataName;
        private bool dirty;

        private class StoredData
        {
            public int SchemaVersion = 1;
            public int WipeNumber = 1;
            public string WipeStartedUtc = "";
            public Dictionary<string, LifetimeStats> Lifetime = new Dictionary<string, LifetimeStats>();
            public Dictionary<string, WipeStats> ThisWipe = new Dictionary<string, WipeStats>();
        }

        private class LifetimeStats
        {
            public int WipesPlayed;
        }

        private class WipeStats
        {
            public int Joins;
        }

        private void Init()
        {
            permission.RegisterPermission(AdminPermission, this);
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

        private void OnNewSave(string strFilename)
        {
            if (data == null) return;

            Puts("OnNewSave received for '" + strFilename + "'.");
            StartNewWipe(false);
        }

        private void OnPlayerConnected(BasePlayer player)
        {
            if (data == null || player == null) return;

            string id = player.UserIDString;

            WipeStats stats;
            if (!data.ThisWipe.TryGetValue(id, out stats))
            {
                stats = new WipeStats();
                data.ThisWipe[id] = stats;
                GetLifetime(id).WipesPlayed++;
            }

            stats.Joins++;
            dirty = true;
        }

        [ChatCommand("wipeinfo")]
        private void CmdWipeInfo(BasePlayer player, string command, string[] args)
        {
            if (data == null)
            {
                player.ChatMessage("Data is not loaded yet.");
                return;
            }

            int joins = 0;
            WipeStats stats;
            if (data.ThisWipe.TryGetValue(player.UserIDString, out stats)) joins = stats.Joins;

            int wipes = 0;
            LifetimeStats lifetime;
            if (data.Lifetime.TryGetValue(player.UserIDString, out lifetime)) wipes = lifetime.WipesPlayed;

            player.ChatMessage("Wipe number " + data.WipeNumber + ". Joins this wipe: " + joins + ". Wipes you have played: " + wipes + ".");
        }

        [ChatCommand("wipe_archive")]
        private void CmdWipeArchive(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, AdminPermission))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            if (args.Length != 1 || args[0] != "confirm")
            {
                player.ChatMessage("This archives this wipe's data and clears it. Type /wipe_archive confirm to continue.");
                return;
            }

            if (data == null) return;

            StartNewWipe(true);
            player.ChatMessage("A new wipe period has started. Wipe number: " + data.WipeNumber);
        }

        private void StartNewWipe(bool forced)
        {
            DateTime now = DateTime.UtcNow;
            DateTime last;
            bool hasLast = DateTime.TryParse(data.WipeStartedUtc, null, System.Globalization.DateTimeStyles.RoundtripKind, out last);

            if (!forced && hasLast && (now - last).TotalMinutes < MinMinutesBetweenWipes)
            {
                PrintWarning("Ignored a second new-wipe signal within " + MinMinutesBetweenWipes + " minutes.");
                return;
            }

            if (data.ThisWipe.Count > 0)
            {
                string archiveName = DataName + "_archive_" + data.WipeNumber;
                Interface.Oxide.DataFileSystem.WriteObject(archiveName, data);
                Puts("Archived wipe " + data.WipeNumber + " to '" + archiveName + "'.");
            }

            data.ThisWipe = new Dictionary<string, WipeStats>();
            data.WipeNumber++;
            data.WipeStartedUtc = now.ToString("o");
            dirty = true;
            SaveData();
        }

        private LifetimeStats GetLifetime(string id)
        {
            LifetimeStats stats;
            if (!data.Lifetime.TryGetValue(id, out stats))
            {
                stats = new LifetimeStats();
                data.Lifetime[id] = stats;
            }
            return stats;
        }

        private void LoadData()
        {
            if (!Interface.Oxide.DataFileSystem.ExistsDatafile(DataName))
            {
                data = new StoredData();
                return;
            }

            try
            {
                data = Interface.Oxide.DataFileSystem.ReadObject<StoredData>(DataName);
            }
            catch (Exception ex)
            {
                data = null;
                PrintError("Data file '" + DataName + "' could not be read: " + ex.GetType().Name);
            }

            if (data == null)
            {
                saveName = DataName + "_recovered";
                data = new StoredData();
                PrintWarning("Starting empty. New data goes to '" + saveName + "'; the damaged file was left alone.");
                return;
            }

            if (data.Lifetime == null) data.Lifetime = new Dictionary<string, LifetimeStats>();
            if (data.ThisWipe == null) data.ThisWipe = new Dictionary<string, WipeStats>();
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

**Three dictionaries, three lifetimes.** `Lifetime` maps a player id to counters that survive wipes. `ThisWipe` maps a player id to counters that are cleared at a wipe. Anything with no file at all (not present in this plugin) would be per session. Putting the two lifetimes in separate dictionaries makes the reset a single line, `data.ThisWipe = new Dictionary<string, WipeStats>();`, and makes it hard to clear the wrong thing.

**`Init`.** It registers the permission `wipereset.admin`. The name starts with the lower-case plugin name and a dot, which is the convention that avoids a "Missing plugin name prefix" warning on Oxide. See [Permission registration](Academy-L045-Permission-registration).

**`OnNewSave`.** Oxide calls it with the name of the save file that was not found. The method only logs and calls `StartNewWipe(false)`. The argument `false` means "this came from the hook, so apply the duplicate guard".

**`OnPlayerConnected`.** On a player's first join in the current wipe there is no entry in `ThisWipe`, so the plugin creates one and also increments the lifetime counter `WipesPlayed`. That counter increases once per wipe and not once per join.

**`StartNewWipe`.** This is the heart of the lesson:

1. It reads the time the current wipe period began. If the signal came from the hook (not forced) and the last wipe started less than ten minutes ago, the signal is ignored with a warning. This protects against the hook firing twice in a single boot, or against both a hook and an administrator triggering a reset.
2. If there is any wipe-scoped data, it writes the **entire** current data to an archive file named `WipeReset_archive_<number>`. Archive before clearing: if something goes wrong later, the old figures still exist.
3. It replaces `ThisWipe` with an empty dictionary, increases the wipe number, records the new start time, and saves immediately. A wipe reset is rare and important, so an immediate write is appropriate (compare [Data across server restarts](Academy-L060-Data-across-server-restarts)).

**`/wipe_archive confirm`.** The manual fallback does the same as the hook, but forced. It requires the permission, and it requires the word `confirm`, so a mistyped command does not wipe anything.

## Expected behavior

If the plugin loads, the console should show the usual load message. When a player joins, `/wipeinfo` should report wipe number 1, one join this wipe and one wipe played. After the administrator types `/wipe_archive` the player-facing answer should be a request to confirm; after `/wipe_archive confirm` a message should announce the new wipe number. A file named like `WipeReset_archive_1.json` should appear next to `WipeReset.json` in the data folder, and `/wipeinfo` should show zero joins for the new wipe but the lifetime counter unchanged until the player joins again, at which point it increases. If a real map wipe is performed and the hook fires, the console should log "OnNewSave received", and the same file changes should occur.

## Common mistakes

- **Putting wipe-scoped and lifetime data in the same dictionary.** The reset then needs to loop and decide, and one mistake clears everything.
- **Clearing without archiving.** If the hook fires by accident (for example, an administrator deleted the save file by mistake), data is lost for good.
- **Relying on the hook alone.** If your plugin was not loaded at that moment, you never learn of the wipe. Keep the manual command and log clearly.
- **Treating `OnNewSave` as "map wiped on schedule".** The documented meaning is "the save file does not exist". That includes a brand-new server. Your code must be safe on a first run (the example is: it archives only when there is data).
- **Letting any player run the reset.** Without a permission, a player could clear everyone's statistics.
- **Forgetting that archives are personal data too.** They contain SteamIDs. Decide how long to keep them.
- **Hard-coding item or entity names in saved data and never validating them.** After a game update an old name may no longer exist.

## Troubleshooting

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| The wipe happened but counters did not reset | The plugin was not loaded when `OnNewSave` fired, or the hook did not run | Check the console log for "OnNewSave received"; use `/wipe_archive confirm` and read the log |
| Counters reset twice | Hook and manual command both ran | The duplicate guard covers the hook only; the manual command is forced by design, so do not run both |
| "Ignored a second new-wipe signal" warning | The hook fired again within ten minutes | Expected protection; check why two signals arrived |
| `/wipe_archive` says no permission | The permission was not granted | `oxide.grant user <name> wipereset.admin` (Carbon `c.grant`) |
| No archive file after a reset | There was no wipe-scoped data to archive | Expected on a fresh server; join first, then reset |
| Data lost after editing `WipeReset.json` by hand | The plugin overwrote your edit at its next save | Unload the plugin, edit, then load it |

## Security considerations

**Naive version: a reset command with no permission and no confirmation.**

*Fragment, not a complete file:*

```csharp
[ChatCommand("wipe_archive")]
private void CmdWipeArchive(BasePlayer player, string command, string[] args)
{
    data.ThisWipe.Clear();
    data.WipeNumber++;
}
```

This is unsafe for four reasons. Any player can type it and erase everyone's per-wipe statistics (a destructive action open to everyone). A mistyped or accidental run cannot be undone because nothing was archived. It does not check that `data` is loaded, so it can throw. And it saves nothing, so after a reload the state is a surprise.

The safer version in the complete example checks a permission first, asks for an explicit `confirm` argument, archives before clearing, guards against a missing data object, and saves. The duplicate-signal guard also stops a stuck or repeated hook from resetting the data over and over.

**Data minimisation across wipes.** Lifetime counters accumulate indefinitely and tie a SteamID to a history spanning months or years. Per-wipe data is easier to justify because it expires. Ask for each lifetime item whether the feature really needs it, and keep archives only as long as they serve a purpose. A SteamID is a persistent identifier tied to a profile, so a file of them is treated as personal data in many jurisdictions. This is general information, not legal advice; see [Persistent player data](Academy-L059-Persistent-player-data) and [Credentials and player privacy](Academy-L093-Credentials-and-player-privacy).

**Data written by the previous version of the game.** After a Rust update, an item name stored in a file may refer to something removed. Treat all values read from a data file as untrusted: if a stored item cannot be looked up, skip it and log it; never assume it exists.

## Performance considerations

- `StartNewWipe` runs once per wipe, so its cost (two file writes) is irrelevant. What matters is keeping the per-join work small: `OnPlayerConnected` does a few dictionary lookups.
- Archives grow disk use by one full copy per wipe. A server wiped monthly adds twelve files a year; with large files, delete or compress old archives.
- Do not scan every archive at start-up. Load an archive only when an administrator asks for it.
- `OnNewSave` is not a hot hook: it fires at wipe time, not during play.
- Replacing a dictionary with a new empty one lets the old one be freed by the garbage collector (the runtime's automatic memory cleaner). That is cheaper than removing items one by one.

## Practice exercises

1. **Classify.** For a plugin that stores (a) the last chat message a player sent, (b) a donor's purchased title, (c) a base-raid score for this wipe, (d) a cached player name, say the lifetime of each and why.
2. **Show the previous wipe.** Add `/wipe_last` that reads `WipeReset_archive_<WipeNumber - 1>` if it exists and shows the player's joins in that archive.
3. **Retention.** Add a console-free cleanup that removes lifetime entries for players not seen for a year. Decide which field you need to add to know that.
4. **Defence against damaged references.** A plugin stores a list of item shortnames for each player. Write the loop that drops entries that fail a validity check and logs each dropped entry once.
5. **Design review.** Explain in one paragraph why `OnNewSave` should not be the only trigger for a reset and what alternatives exist.

## Exercise solutions

<details>
<summary>Solution 1</summary>

(a) The last chat message: per session. It is personal, short-lived and not needed after a restart, so keep it in memory only (or do not keep it at all). (b) A purchased title: lifetime, because the player paid and expects it to last; it should not be cleared at a wipe. (c) The raid score for this wipe: per wipe, saved so that a restart does not lose it, cleared at the wipe. (d) A cached name: per session, because it is derived data that can be fetched again. The reason in each case is the same question: if this disappeared now, would the player or the administrator be upset?

</details>


<details>
<summary>Solution 2</summary>

*Fragment, not a complete file:*

```csharp
[ChatCommand("wipe_last")]
private void CmdWipeLast(BasePlayer player, string command, string[] args)
{
    if (data == null) return;

    string name = DataName + "_archive_" + (data.WipeNumber - 1);
    if (!Interface.Oxide.DataFileSystem.ExistsDatafile(name))
    {
        player.ChatMessage("There is no archive for the previous wipe.");
        return;
    }

    try
    {
        StoredData old = Interface.Oxide.DataFileSystem.ReadObject<StoredData>(name);
        WipeStats stats;
        int joins = (old != null && old.ThisWipe != null && old.ThisWipe.TryGetValue(player.UserIDString, out stats)) ? stats.Joins : 0;
        player.ChatMessage("Joins in the previous wipe: " + joins);
    }
    catch (Exception ex)
    {
        PrintError("Could not read archive '" + name + "': " + ex.GetType().Name);
        player.ChatMessage("The archive could not be read.");
    }
}
```
The `ExistsDatafile` check avoids creating an empty archive by accident, and the `try`/`catch` keeps a damaged archive from breaking the command.

</details>


<details>
<summary>Solution 3</summary>

Add `public string LastSeenUtc = "";` to `LifetimeStats`, set it in `OnPlayerConnected` each time (`GetLifetime(id).LastSeenUtc = DateTime.UtcNow.ToString("o"); dirty = true;`), and in `LoadData` collect keys whose parsed time is older than 365 days into a separate list, then remove them after the loop (do not remove while looping). Entries that cannot be parsed should be kept, because deleting what you cannot understand is the riskier choice.

</details>


<details>
<summary>Solution 4</summary>

*Fragment, not a complete file:*

```csharp
List<string> valid = new List<string>();
foreach (string shortname in stored)
{
    if (string.IsNullOrEmpty(shortname) || shortname.Length > 64)
    {
        PrintWarning("Dropped a malformed item entry.");
        continue;
    }

    // Replace this check with a lookup you have confirmed in your own IDE,
    // for example through the game's item manager.
    if (!IsKnownItem(shortname))
    {
        PrintWarning("Dropped unknown item '" + shortname + "'.");
        continue;
    }

    valid.Add(shortname);
}
```
`IsKnownItem` is your own method; how to look up an item definition is game-assembly API that this lesson does not assert, so check it in your IDE. The length limit and the null check protect against hand-edited or damaged files.

</details>


<details>
<summary>Solution 5</summary>

The hook means "the save file does not exist". It is not a calendar. If the plugin was not loaded then, the signal is missed. If an administrator deletes the save file for another reason, the hook fires and data is cleared when nobody wanted that. Alternatives: a permission-protected manual command (as in the example), a stored identifier of the map that is compared with the current one at start-up (needs a value you have confirmed, for example from the server's own settings), or a check run by the administrator as part of the wipe checklist. Combining the hook with a manual fallback and an archive gives resilience against a missed or surprising signal.

</details>


## Knowledge check

**Question:** Which statement about `OnNewSave` is documented for Oxide?

- It fires every day at midnight
- It fires when a player's base is destroyed
- It fires when the save file does not exist, which includes a wipe or a new map
- It fires when a plugin is reloaded

<details>
<summary>Show the answer</summary>

**Answer:** It fires when the save file does not exist, which includes a wipe or a new map

The hook is described as firing when the save file is missing; a plugin reload does not touch it.

</details>


**Question:** Why does the example archive the data before clearing the wipe-scoped dictionary?

- To make the server faster
- So that a mistaken or accidental reset can be investigated and undone
- Because `WriteObject` cannot run after a clear
- To hide the data from administrators

<details>
<summary>Show the answer</summary>

**Answer:** So that a mistaken or accidental reset can be investigated and undone

Destructive resets should leave a recoverable copy.

</details>


**Question:** What does the ten-minute guard in `StartNewWipe` protect against?

- A player reconnecting
- A damaged data file
- The hook firing twice, or two signals arriving for the same wipe
- A permission being revoked

<details>
<summary>Show the answer</summary>

**Answer:** The hook firing twice, or two signals arriving for the same wipe

Without it, a repeated signal would clear and increase the wipe number repeatedly.

</details>


**Question:** A counter of "wipes this player has taken part in" should have which lifetime?

- Per session
- Per wipe
- Lifetime

<details>
<summary>Show the answer</summary>

**Answer:** Lifetime

It only has meaning if it survives wipes; clearing it at each wipe would make it always 0 or 1.

</details>


## Further reading

- [Oxide documentation: plugin lifecycle](https://docs.oxidemod.com/guides/developers/plugin-lifecycle) for when plugins load relative to the server.
- [Oxide documentation: server lifecycle](https://docs.oxidemod.com/guides/developers/server-lifecycle) for start-up and shutdown order.
- [Oxide documentation: data storage](https://docs.oxidemod.com/guides/developers/data-storage) for the data-file API used by the archive.
- [Oxide.Core DataFileSystem source](https://github.com/OxideMod/Oxide.Core/blob/develop/src/DataFileSystem.cs) for how names map to files.
- [European Commission: what is personal data](https://commission.europa.eu/law/law-topic/data-protection/reform/what-personal-data_en) for a general definition (not legal advice).


---

← [L060 Data across server restarts](Academy-L060-Data-across-server-restarts) | [L061 Configuration and data migrations](Academy-L061-Configuration-and-data-migrations) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
