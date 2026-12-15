[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L061 Configuration and data migrations

| | |
| --- | --- |
| Module | 7 · Configuration and data storage |
| Level | Advanced |
| Time | About 45 minutes |
| Framework | Oxide |

**What you will learn**

- Add a schema version to a data class and read it before reading the rest
- Write small stepwise upgrade functions from one version to the next
- Take a backup before migrating and refuse to save when a migration fails
- Handle a file written by a newer plugin version without destroying it

**Before you start**

- [L059 Persistent player data](Academy-L059-Persistent-player-data)
- [L058 Malformed configuration recovery](Academy-L058-Malformed-configuration-recovery)
- [L054 Configuration classes](Academy-L054-Configuration-classes)


## In plain English

Your plugin will change. In version 1.0 you stored a plain visit count for each player. In version 1.1 you want the time of the last visit too. In version 1.2 you want the time of the first visit as well. The files that servers have already saved were written by the older versions, and the new code expects the newer layout. Something has to turn old files into new ones without losing anything. That work is called a **migration**: converting stored data from an older layout to the current layout.

If you do nothing, one of three things happens. The new code may ignore the old fields and show empty values, silently losing history. It may throw an exception because the shape is different. Or it may succeed in a half-correct way that you only notice weeks later. A professional plugin plans for this from the first release.

The method in this lesson has four parts:

1. **A schema version.** A *schema* is the layout of a file: which fields exist and what they mean. Put a number named `SchemaVersion` in every data and configuration file. Files from before you added the number read as 0 (the default for a missing number).
2. **A probe.** Before reading the whole file, read only the version number, so you know which layout you are looking at.
3. **Stepwise upgrades.** Write one small function per step: version 1 to 2, then 2 to 3. A file at version 1 passes through both. You never write a direct 1-to-3 function, which keeps each step easy to read and to check.
4. **A backup first.** Before changing anything, write a copy of the old data under a different name. If the migration has a bug, the original information still exists.

You will also learn the rule that is easiest to forget: **when anything goes wrong, do not save**. A plugin that cannot understand a file must not replace it with an empty one.

Related reading: [Persistent player data](Academy-L059-Persistent-player-data) introduces the data class and the damaged-file handling reused here; [Malformed configuration recovery](Academy-L058-Malformed-configuration-recovery) covers the same ideas for configuration files; [Configuration classes](Academy-L054-Configuration-classes) explains typed configuration.

## Compatibility and framework notes

This lesson targets **Oxide** and is expected to apply to **Carbon**.

| Item | Oxide | Carbon |
| --- | --- | --- |
| Data files | `oxide/data/<name>.json` via `Interface.Oxide.DataFileSystem` | `carbon/data/<name>.json`, same methods |
| Configuration file | `oxide/config/<PluginName>.json` | `carbon/configs/<PluginName>.json` (note: `configs`, not `config`) |
| `LoadConfig`, `LoadDefaultConfig`, `SaveConfig` | Overridable on the plugin base class | Config usage was not found in Carbon's own pages; the repository has a `LoadDefaultConfig` community hook. Treat Oxide-style config code as expected to work, not confirmed |

> **Unverified:** Oxide's source shows that `ReadObject<T>` throws on malformed JSON and creates a default file when the file is missing. It does not show whether unknown fields in a JSON file are ignored when reading into a class. This lesson relies on the commonly documented behaviour of the Newtonsoft JSON library, which the data system uses, that unknown properties are skipped by default. Test this with your own files before relying on it.

> **Unverified:** Whether `WriteObject` replaces a file atomically is not documented in the sources read. A crash during a write can in principle leave a damaged file, which is a further reason to back up before migrating.

> **Unverified:** Game members such as `BasePlayer` and `player.UserIDString` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

Every code example here is **source-reviewed only: not compiled, not executed, not runtime-qualified**. The migration code especially needs real files from real older versions before you trust it.

## Step by step

1. **Plan the versions.** Write a table of every version of your file layout:

   | Version | Layout | Reason for change |
   | --- | --- | --- |
   | 1 | `Visits`: table of id to count | First release |
   | 2 | `Players`: table of id to record with `Visits` and `LastSeenUtc` | Wanted the last visit time |
   | 3 | Record also has `FirstSeenUtc` | Wanted the first visit time |

2. **Keep a class for every old layout.** For each old version keep a small class that describes it exactly, named `StoredDataV1`, `StoredDataV2`. The current layout is the normal class `StoredData`. Old classes never change.
3. **Write one upgrade function per step**, each taking the old class and returning the next one: `UpgradeV1ToV2`, `UpgradeV2ToV3`.
4. **Write the loader**: check the file exists, read the version with a probe class, refuse a version newer than the code knows, read the matching old class, write a backup, run the chain of upgrades, mark the data as changed.
5. **Make failure safe.** If anything throws, set a flag that blocks saving, so the original file stays as it was.
6. **Test with real old files.** Create a version 1 file by hand. Save this as `VisitLedger.json` in `oxide/data` (Carbon: `carbon/data`) before the plugin first loads:

   ```json
   {
     "Visits": {
       "76561198000000001": 7,
       "76561198000000002": 2
     }
   }
   ```

   There is no `SchemaVersion`, so the probe reads 0, which the plugin treats as version 1.
7. Create `VisitLedger.cs` in `oxide/plugins` (Carbon: `carbon/plugins`) with the complete example below.
8. Watch the console. You should see a line saying that the data was migrated and a backup written. On Windows (PowerShell) from the server folder:

   ```powershell
   Get-ChildItem .\oxide\data\VisitLedger*
   Get-Content .\oxide\data\VisitLedger.json
   ```

   On Ubuntu (bash):

   ```bash
   ls oxide/data/VisitLedger*
   cat oxide/data/VisitLedger.json
   ```

9. Repeat step 6 with a version 2 file and with a file whose `SchemaVersion` is 99 to rehearse the other paths.

## Complete example

Save this as `VisitLedger.cs`.

**VisitLedger.cs** (complete file)

```csharp
using System;
using System.Collections.Generic;
using Oxide.Core;

namespace Oxide.Plugins
{
    [Info("Visit Ledger", "WildCat Studio", "3.0.0")]
    public class VisitLedger : RustPlugin
    {
        private const string DataName = "VisitLedger";
        private const int CurrentVersion = 3;

        private StoredData data;
        private bool dirty;
        private bool locked;

        // Current layout (version 3).
        private class StoredData
        {
            public int SchemaVersion = CurrentVersion;
            public Dictionary<string, PlayerRecord> Players = new Dictionary<string, PlayerRecord>();
        }

        private class PlayerRecord
        {
            public int Visits;
            public string FirstSeenUtc = "";
            public string LastSeenUtc = "";
        }

        // Version 1: a table of id to count. Never change these classes.
        private class StoredDataV1
        {
            public int SchemaVersion = 1;
            public Dictionary<string, int> Visits = new Dictionary<string, int>();
        }

        // Version 2: records with a last-seen time.
        private class StoredDataV2
        {
            public int SchemaVersion = 2;
            public Dictionary<string, RecordV2> Players = new Dictionary<string, RecordV2>();
        }

        private class RecordV2
        {
            public int Visits;
            public string LastSeenUtc = "";
        }

        // Reads only the version number.
        private class VersionProbe
        {
            public int SchemaVersion;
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
            string now = DateTime.UtcNow.ToString("o");
            if (!data.Players.TryGetValue(player.UserIDString, out record))
            {
                record = new PlayerRecord();
                record.FirstSeenUtc = now;
                data.Players[player.UserIDString] = record;
            }

            record.Visits++;
            record.LastSeenUtc = now;
            dirty = true;
        }

        [ChatCommand("visits")]
        private void CmdVisits(BasePlayer player, string command, string[] args)
        {
            PlayerRecord record;
            if (data == null || !data.Players.TryGetValue(player.UserIDString, out record))
            {
                player.ChatMessage("There is no record for you yet.");
                return;
            }

            player.ChatMessage("Visits: " + record.Visits + ". First seen (UTC): " + record.FirstSeenUtc);
        }

        private void LoadData()
        {
            if (!Interface.Oxide.DataFileSystem.ExistsDatafile(DataName))
            {
                data = new StoredData();
                return;
            }

            int version;
            try
            {
                version = Interface.Oxide.DataFileSystem.ReadObject<VersionProbe>(DataName).SchemaVersion;
            }
            catch (Exception ex)
            {
                Lock("The data file could not be read: " + ex.GetType().Name);
                return;
            }

            if (version > CurrentVersion)
            {
                Lock("The data file has version " + version + " but this plugin only understands up to " + CurrentVersion + ". Update the plugin.");
                return;
            }

            try
            {
                data = Migrate(version);
            }
            catch (Exception ex)
            {
                Lock("Migration failed (" + ex.GetType().Name + "). Check the upgrade function and any hand-edited values in the data file.");
            }
        }

        private StoredData Migrate(int version)
        {
            StoredDataV1 v1 = null;
            StoredDataV2 v2 = null;

            if (version <= 1)
            {
                v1 = Interface.Oxide.DataFileSystem.ReadObject<StoredDataV1>(DataName);
                Backup(1, v1);
                v2 = UpgradeV1ToV2(v1);
            }
            else if (version == 2)
            {
                v2 = Interface.Oxide.DataFileSystem.ReadObject<StoredDataV2>(DataName);
                Backup(2, v2);
            }

            if (v2 != null)
            {
                StoredData upgraded = UpgradeV2ToV3(v2);
                dirty = true;
                Puts("Migrated data from version " + version + " to " + CurrentVersion + ".");
                return upgraded;
            }

            StoredData current = Interface.Oxide.DataFileSystem.ReadObject<StoredData>(DataName);
            if (current == null) throw new InvalidOperationException("The file is empty.");
            if (current.Players == null) current.Players = new Dictionary<string, PlayerRecord>();
            return current;
        }

        private StoredDataV2 UpgradeV1ToV2(StoredDataV1 old)
        {
            StoredDataV2 result = new StoredDataV2();
            if (old == null || old.Visits == null) return result;

            foreach (KeyValuePair<string, int> pair in old.Visits)
            {
                RecordV2 record = new RecordV2();
                record.Visits = Math.Max(0, pair.Value);
                result.Players[pair.Key] = record;
            }
            return result;
        }

        private StoredData UpgradeV2ToV3(StoredDataV2 old)
        {
            StoredData result = new StoredData();
            if (old == null || old.Players == null) return result;

            foreach (KeyValuePair<string, RecordV2> pair in old.Players)
            {
                if (pair.Value == null) continue;

                PlayerRecord record = new PlayerRecord();
                record.Visits = Math.Max(0, pair.Value.Visits);
                record.LastSeenUtc = pair.Value.LastSeenUtc ?? "";
                record.FirstSeenUtc = record.LastSeenUtc;
                result.Players[pair.Key] = record;
            }
            return result;
        }

        private void Backup<T>(int fromVersion, T oldData)
        {
            string name = DataName + "_backup_v" + fromVersion;
            if (Interface.Oxide.DataFileSystem.ExistsDatafile(name))
            {
                name = name + "_" + DateTime.UtcNow.ToString("yyyyMMddHHmmss");
            }

            Interface.Oxide.DataFileSystem.WriteObject(name, oldData);
            Puts("Backup written to '" + name + "'.");
        }

        private void Lock(string reason)
        {
            locked = true;
            data = new StoredData();
            PrintError(reason + " The data file will not be changed.");
        }

        private void SaveData()
        {
            if (locked || data == null || !dirty) return;

            Interface.Oxide.DataFileSystem.WriteObject(DataName, data);
            dirty = false;
        }
    }
}
```

The same idea applies to the **configuration file**. This fragment shows the shape of a versioned configuration (the pattern follows the official tutorial's use of `LoadConfig`, `LoadDefaultConfig`, `SaveConfig`, `Config.ReadObject` and `Config.WriteObject`):

*Fragment, not a complete file:*

```csharp
private const int CurrentConfigVersion = 2;

private class ConfigData
{
    public int ConfigVersion;          // 0 means: the file was written before versions existed
    public int MaxHomes = 3;
    public int CooldownSeconds = 60;   // added in version 2
}

private ConfigData configData;

protected override void LoadConfig()
{
    base.LoadConfig();
    try
    {
        configData = Config.ReadObject<ConfigData>();
        if (configData == null) throw new Exception("empty configuration");
    }
    catch (Exception ex)
    {
        PrintError("Configuration is invalid: " + ex.GetType().Name + ". Using defaults; the file is left as it is.");
        PrintWarning("To fix it: check the plugin configuration file with a JSON validator (look for a missing comma, quote or bracket), then reload the plugin.");
        configData = new ConfigData();
        return;
    }

    if (configData.ConfigVersion < CurrentConfigVersion)
    {
        configData.CooldownSeconds = 60;
        configData.ConfigVersion = CurrentConfigVersion;
        SaveConfig();
    }
}

protected override void LoadDefaultConfig()
{
    configData = new ConfigData();
    configData.ConfigVersion = CurrentConfigVersion;
}

protected override void SaveConfig()
{
    Config.WriteObject(configData);
}
```

Notice that `ConfigVersion` has no starting value in the class, so a file written before versions existed (no such key) reads as 0 and is upgraded. `LoadDefaultConfig` stamps a brand-new file with the current version. If the field started at 2, an old file without the key would look like version 2 and the upgrade would never run.

## How the code works

**Old classes as frozen descriptions.** `StoredDataV1` and `StoredDataV2` describe the old file layouts exactly. They are never edited. They exist only so that old files can be read faithfully and backed up completely. A tempting shortcut, reading an old file straight into the new class, loses the old fields silently, because the new class has no place for them.

**The probe.** `VersionProbe` has one field. Reading the file into it gives the version without needing to know the rest. Before this step the code calls `ExistsDatafile`, because `ReadObject<T>` creates a default file when the file does not exist.

**Version checks in `LoadData`.** Three outcomes exist besides success. The file cannot be read: the plugin locks. The version is newer than `CurrentVersion`: the plugin locks too, because a file written by a newer plugin version has fields that this code does not understand, and saving would erase them. Migration throws: lock. *Locking* means `locked` is set, `data` is an empty object so that the plugin keeps running, and `SaveData` refuses to write. The console explains why. The original file stays exactly as it was.

**`Migrate`.** For a version 0 or 1 file it reads the old layout, backs it up, and upgrades twice. For a version 2 file it starts at the second step. For a file at the current version it reads the current class directly. This is the *chain*: each step only knows its neighbour.

Notice that the backup is written from the freshly read old object using the old class. Because the old class describes the old layout completely, the backup contains the whole old file's information. A backup of the half-migrated new object would be worth much less.

**The upgrade functions.** `UpgradeV1ToV2` copies each count into a record and uses `Math.Max(0, ...)` so that a hand-edited negative number does not carry through. `UpgradeV2ToV3` sets `FirstSeenUtc` to the best information available, the last-seen time, because the true first visit is not known. Choose such defaults deliberately, and write them down in your changelog.

**`Backup<T>`.** The `<T>` makes the method *generic*: it works for any class, so the same method backs up the version 1 and version 2 objects. If a backup with the same name exists, a time stamp is added so an earlier backup is never overwritten.

**Saving.** Migration marks the data `dirty`, so the next `OnServerSave` or `Unload` writes the file in the new layout. The file on disk then says `"SchemaVersion": 3`, and the next load goes straight through the current-version branch.

## Expected behavior

With the version 1 sample file in place, the console should show a backup line (`Backup written to 'VisitLedger_backup_v1'`) and a line saying the data was migrated from version 1 to 3. After the next save (for example by reloading the plugin) `VisitLedger.json` should contain `"SchemaVersion": 3` and a `Players` table with the counts 7 and 2 carried over, and `VisitLedger_backup_v1.json` should contain the old layout. With a file whose `SchemaVersion` is 99 you should see an error that the file is newer than the plugin, and the file should remain unchanged. If you give the plugin a broken file, you should see an error and an unchanged file, and chat commands should answer as if there were no records.

## Common mistakes

- **No version in the first release.** You can still migrate: a missing number reads as 0, which you treat as version 1. This is why the code uses `version <= 1`.
- **Reading an old file into the new class and saving.** Fields that the new class lacks are lost without any error.
- **Migrating without a backup.** A bug in your upgrade function then destroys the only copy.
- **Changing an old class.** If `StoredDataV2` is edited later, old files stop reading correctly. Old classes are frozen.
- **Treating "newer than I know" as "older".** Overwriting a newer file erases data that the newer plugin wrote. Refuse and tell the administrator.
- **Saving after a failed migration.** It replaces the real file with an empty one. Use a lock flag.
- **Forgetting to raise the number.** If you change the layout and keep the same `SchemaVersion`, later code cannot tell which layout a file has.
- **A direct 1-to-3 function.** It works until version 4 appears; then you need three such functions, each with its own chance for mistakes.

## Troubleshooting

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| "Migration failed" error in the console | An upgrade function threw, often on a null value in a hand-edited file | Note the exception type, then check the upgrade function and any hand-edited values; the original is untouched |
| Counts are all zero after migrating | The old field name does not match the old class | Compare the JSON field names with the old class exactly, including capital letters |
| Migration runs on every start | The data was never saved after migrating, or `SchemaVersion` was not updated | Check that `dirty` is set and that the new class writes `CurrentVersion` |
| "newer than this plugin understands" error | A newer version of the plugin wrote the file, or someone edited the number | Install the newer plugin or restore an older file; do not edit the number to silence the error |
| Backup file missing | `WriteObject` failed or the name had a typo | Check the console for exceptions; check the data folder path for your framework |
| Config changes disappear | `SaveConfig` was not called after the config migration | Call it after raising `ConfigVersion` |

## Security considerations

**Naive version: migrate in place, no backup, and always save.**

*Fragment, not a complete file:*

```csharp
private void LoadData()
{
    data = Interface.Oxide.DataFileSystem.ReadObject<StoredData>(DataName);
    if (data.SchemaVersion < 3)
    {
        // Convert the old fields here...
        data.SchemaVersion = 3;
    }
    Interface.Oxide.DataFileSystem.WriteObject(DataName, data);
}
```

This code is unsafe in several ways. It reads into the new class, so fields the new class lacks vanish at the first save. It has no `try`/`catch`, so a damaged file throws and stops the plugin from loading. It writes straight away, with no backup, so a mistake in the converting code permanently destroys the player history. And it never checks for a version newer than 3, so a file from a newer plugin loses its new fields.

The version in this lesson reads the correct old class, backs up first, migrates stepwise, refuses unknown versions, locks on error and saves only when everything succeeded.

**Treat file contents as untrusted input.** Data files can be hand-edited, restored from an old backup, copied from another server, or damaged. Values that are impossible (negative counts, null records, huge dictionaries) should be corrected or rejected during migration, not trusted. This is the same rule as for any input that you do not control; see [Arguments and input validation](Academy-L050-Arguments-and-input-validation).

**Backups contain personal data.** A backup file holds the same SteamIDs as the original, so apply the same retention rules: SteamIDs are personal data in many jurisdictions, and keeping copies indefinitely works against data minimisation. This is general information, not legal advice. Delete backups once the migration has been confirmed good, and keep them out of public bug reports. See [Persistent player data](Academy-L059-Persistent-player-data).

**Never let a player trigger a migration.** In this design migration happens only at load time. Do not add a chat command that migrates, because a player could call it repeatedly and cause repeated file writes.

## Performance considerations

- A migration reads the file and writes up to two files once, at load time. For a large file this is a noticeable pause at plugin start but only once, because the next load finds the current version.
- The loader reads the file twice on the migration path (probe and full read). This is a deliberate trade for simplicity; for files of tens of megabytes consider whether you can avoid the probe by adding a version file next to the data.
- The upgrade functions allocate new dictionaries and records. That is garbage that the runtime will clean up; do not worry about it for a once-only migration.
- Do not run a migration inside a frequently called hook. Load, migrate and mark dirty in `Loaded`, then rely on normal saves.
- Keep old classes small: they exist only for reading.

## Practice exercises

1. **Add version 4.** Add a `Language` string to `PlayerRecord`, default `"en"`. Write `UpgradeV3ToV4` and explain what must change in `StoredData`, `Migrate` and `CurrentVersion`.
2. **Reject impossible values.** In `UpgradeV2ToV3`, treat a `Visits` above 1,000,000 as damaged and set it to 0, logging one warning.
3. **Delete old backups.** Add a console-free routine that removes `VisitLedger_backup_v1` when the plugin has loaded at the current version five times in a row. Say what you need to store.
4. **Config migration.** Using the fragment, add a version 3 configuration that renames `CooldownSeconds` to `CooldownMinutes` and converts the value.
5. **Test plan.** Write a manual test plan with five sample files (missing, empty `{}`, version 1, version 2 with a null record, version 99) and the result you expect for each.

## Exercise solutions

<details>
<summary>Solution 1</summary>

Add the field to `PlayerRecord`, raise `CurrentVersion` to 4, rename the current layout so that version 3 becomes a frozen class: copy the old `StoredData` and `PlayerRecord` into `StoredDataV3` and `RecordV3`, and make the new `StoredData` the version 4 layout. Add `UpgradeV3ToV4` that copies each `RecordV3` into a new `PlayerRecord` with `Language = "en"`. In `Migrate` add a branch `else if (version == 3)` that reads `StoredDataV3`, backs it up with `Backup(3, v3)` and sets a `v3` variable; then upgrade `v3` to the current class. Also let `v2` upgrade to `v3` first, then to 4, so that every older file passes through every step.

</details>


<details>
<summary>Solution 2</summary>

*Fragment, not a complete file:*

```csharp
int visits = Math.Max(0, pair.Value.Visits);
if (visits > 1000000)
{
    PrintWarning("Visit count for an entry looked damaged and was reset to 0.");
    visits = 0;
}
record.Visits = visits;
```
One warning per damaged entry may flood the console if many are damaged. A counter and one summary line is kinder.

</details>


<details>
<summary>Solution 3</summary>

Add `public int CleanLoads;` to `StoredData` (and raise the version, because this is a layout change). In `LoadData`, after a load at the current version, increment it and mark `dirty`. When it reaches 5 and the file `VisitLedger_backup_v1` exists, delete it with `Interface.Oxide.DataFileSystem.DeleteDataFile("VisitLedger_backup_v1")`. The method `DeleteDataFile` exists on the data system according to Oxide's source, but it deletes permanently, so check the name carefully and only delete files your plugin created.

</details>


<details>
<summary>Solution 4</summary>

Raise `ConfigVersion` to 3 and replace `CooldownSeconds` with `CooldownMinutes`. Keep a reading class for the old version so you can read the old number, for example `ConfigDataV2` with `CooldownSeconds`. In `LoadConfig`, if the probe says version 2, read `ConfigDataV2`, set `CooldownMinutes = Math.Max(1, old.CooldownSeconds / 60)`, set the version to 3 and call `SaveConfig()`. Round up, or you may turn 30 seconds into 0 minutes, which means no cooldown at all.

</details>


<details>
<summary>Solution 5</summary>

| File | Expected result |
| --- | --- |
| Missing | Starts with empty current-version data; no backup; no error |
| `{}` | Probe reads 0, treated as version 1; migration produces an empty table and writes a backup of an empty old file |
| Version 1 sample | Counts carried over; backup `_v1` written; console reports the migration |
| Version 2 with a `null` record | The null record is skipped; the others are carried over; backup `_v2` written |
| Version 99 | Error that the file is newer; the plugin runs with empty data and does not save; the file is unchanged |

Run each case once, then check the file and the console.

</details>


## Knowledge check

**Question:** Why does the loader read the file into a small `VersionProbe` first?

- To make the file smaller
- To find out which layout the file has before choosing the class to read it with
- Because `ReadObject` only works with one field
- To delete the old fields

<details>
<summary>Show the answer</summary>

**Answer:** To find out which layout the file has before choosing the class to read it with

Reading an old file straight into the new class loses fields; the probe tells you which old class to use.

</details>


**Question:** What should the plugin do when the file's `SchemaVersion` is greater than the plugin's `CurrentVersion`?

- Migrate it downwards
- Overwrite it with an empty file
- Refuse to change it, report the problem and stay locked
- Ignore the version and save as normal

<details>
<summary>Show the answer</summary>

**Answer:** Refuse to change it, report the problem and stay locked

A newer plugin wrote that file; saving would erase fields this code does not know.

</details>


**Question:** Why are old layout classes such as `StoredDataV1` never edited?

- Because they must describe the old files exactly so that old files read and back up correctly
- Because C# forbids editing classes
- Because they are shared with other plugins
- Because they are stored in the Oxide folder

<details>
<summary>Show the answer</summary>

**Answer:** Because they must describe the old files exactly so that old files read and back up correctly

Changing them would change how old files are interpreted and could silently corrupt migrations.

</details>


**Question:** What is the reason for stepwise upgrade functions (1 to 2, then 2 to 3)?

- They run faster
- Each step stays small and a file at any older version can reach the current layout by passing through the chain
- Oxide requires exactly two steps
- They avoid needing a backup

<details>
<summary>Show the answer</summary>

**Answer:** Each step stays small and a file at any older version can reach the current layout by passing through the chain

Direct jumps multiply as versions grow, and each is another place for mistakes.

</details>


## Further reading

- [Oxide documentation: data storage](https://docs.oxidemod.com/guides/developers/data-storage) for `ReadObject`, `WriteObject` and JSON attribute guidance.
- [Oxide.Core DynamicConfigFile source](https://github.com/OxideMod/Oxide.Core/blob/develop/src/Configuration/DynamicConfigFile.cs) to see that malformed JSON throws to the caller.
- [Oxide.Core DataFileSystem source](https://github.com/OxideMod/Oxide.Core/blob/develop/src/DataFileSystem.cs) for `ExistsDatafile`, `DeleteDataFile` and the default-on-missing behaviour.
- [Oxide documentation: plugin lifecycle](https://docs.oxidemod.com/guides/developers/plugin-lifecycle) for when configuration and data are loaded.
- [GDPR overview (informational site)](https://gdpr.eu/what-is-gdpr/) for data minimisation, relevant to how long backups are kept (general information, not legal advice).


---

← [L104 Wipes and data lifetime](Academy-L104-Wipes-and-data-lifetime) | [L062 Localization](Academy-L062-Localization) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
