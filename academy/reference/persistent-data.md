---
id: persistent-data
title: Persistent data
summary: Lookup for data files, the DataFileSystem API, folders, save and unload patterns, error handling, wipe lifetime and when to use a database on Oxide and Carbon.
---

**Applies to:** Oxide (verified from source) and Carbon (verified that the same classes exist under `Oxide/Configuration`; usage inferred equivalent). Source-reviewed only.

Lessons: [Persistent player data](lesson:L059), [Data across restarts](lesson:L060), [Wipes and data lifetime](lesson:L104), [Migrations](lesson:L061), [Database integration](lesson:L087), [Backups and rollback](lesson:L095).

## Folders

| Content | Oxide | Carbon | Confidence |
| --- | --- | --- | --- |
| Plugin data (JSON, subfolders allowed) | `oxide/data/` | `carbon/data/` | verified |
| Plugin config | `oxide/config/` | `carbon/configs/` | verified |
| Lang | `oxide/lang/<code>/` | `carbon/lang` (inferred) | verified / inferred |
| SQLite databases from the plugin library | `oxide/data/` (docs) | not confirmed | verified (Oxide) |
| Permissions | `oxide.users`, `oxide.groups` | protobuf or `carbon.perms.db` | verified |

## DataFileSystem (Oxide, `Interface.Oxide.DataFileSystem`)

| Member | Signature | Confidence |
| --- | --- | --- |
| `GetFile` | `DynamicConfigFile GetFile(string name)`; file at `Directory/name.json` | verified |
| `ExistsDatafile` | `bool ExistsDatafile(string name)` | verified |
| `ReadObject<T>` | `T ReadObject<T>(string name)`; writes a new `T` if the file is missing or deserialises to null | verified |
| `WriteObject<T>` | `void WriteObject<T>(string name, T Object, bool sync = false)` | verified |
| `DeleteDataFile` | `void DeleteDataFile(string name)` | verified |
| `GetFiles` | `string[] GetFiles(string path = "", string searchPattern = "*")` | verified |
| `GetDatafile`, `SaveDatafile`, `ForEachObject<T>` | names confirmed from source | verified (names) |

Names are sanitised; a name may include subfolders (for example `MyPlugin/players`). Carbon's `DataFileSystem` is rooted at `carbon/data` and has `GetFile`, `ExistsDatafile`, `GetDatafile`, `GetFiles`, `SaveDatafile`, `DeleteDataFile`, `ReadObject<T>`, `WriteObject<T>(name, obj, bool sync = false)` and `ForEachObject<T>`.

## Pattern: load, change, save

```csharp fragment
// Oxide RustPlugin. Data class with a parameterless constructor.
private class StoredData
{
    public Dictionary<string, int> Claims = new Dictionary<string, int>();
}

private StoredData _data;
private const string DataName = "MyPluginName";   // CUSTOMIZE: file name under oxide/data

private void LoadData()
{
    try { _data = Interface.Oxide.DataFileSystem.ReadObject<StoredData>(DataName); }
    catch (Exception ex)
    {
        PrintWarning("Data file unreadable, starting empty: " + ex.GetType().Name);
        PrintWarning("Check the data file with a JSON validator and keep a copy of it before changing anything.");
        _data = new StoredData();
    }
}

private void SaveData()
{
    if (_data == null) return;   // nothing loaded yet, so nothing to save
    Interface.Oxide.DataFileSystem.WriteObject(DataName, _data);
}

private void OnServerInitialized() => LoadData();
private void Unload() => SaveData();
```

The `try`/`catch` follows the docs example. `Interface` needs `using Oxide.Core;` and `Exception` needs `using System;`.

## When to save

| Trigger | Status |
| --- | --- |
| `Unload()` | Standard and safe; hook exists in the lifecycle |
| After a change that must not be lost | Fine, but writing on every hook can stall the main thread; batch it |
| `OnServerSave` | Convention only. The hook is in Oxide's hook list, but this use is unconfirmed in the docs reviewed and unverified on Carbon |
| Timer (`timer.Every`) | Fine; destroy it in `Unload` (see [Timers](ref:timers-scheduling)) |

## Errors and keys

| Topic | Behaviour | Confidence |
| --- | --- | --- |
| Malformed JSON | `DynamicConfigFile.ReadObject<T>` has no try/catch, so the exception reaches your code | verified |
| Missing file | Default `T` created and written | verified |
| Keys | Use `player.UserIDString` as a dictionary key; JSON object keys are strings | inferred |
| Non-parameterless data class | Fails `Activator.CreateInstance` | verified |
| Wipe | Data files persist across a wipe unless the plugin clears them; use `OnNewSave` (in Oxide's hook list) to detect a map wipe | verified (hook name); the clearing policy is yours |

## Choosing storage

| Need | Choice | Confidence |
| --- | --- | --- |
| Small per-plugin state, per-player flags | JSON data file | inferred (rule); verified (docs show JSON) |
| Shared, large or relational data | A database (SQLite or MySQL libraries) | inferred |
| Anything secret | Config, never data you publish or log | inferred |

Database API (Oxide docs): `Interface.Oxide.GetLibrary<Core.MySql.Libraries.MySql>()`, `OpenDb(host, port, dbName, user, password, plugin)`; SQLite `Oxide.Core.SQLite.Libraries.SQLite`, `OpenDb(name, plugin)`; `Sql.Builder.Append(string sql, params object[] args)` with `@0`, `@1` placeholders; `Query`, `Insert`, `Update`, `Delete`, `ExecuteNonQuery`, `CloseDb`. Never concatenate player input into SQL (inferred rule). Whether the database extensions ship in the default Oxide.Rust or Carbon bundle is unverified.

## Privacy

Player ids and names are personal data. Store the minimum, never log tokens, and provide a way to delete a player's record (Academy guidance; see [Credentials and privacy](lesson:L093)).

Sources: https://github.com/OxideMod/Oxide.Core/blob/develop/src/DataFileSystem.cs, https://github.com/OxideMod/Oxide.Core/blob/develop/src/Configuration/DynamicConfigFile.cs, https://docs.oxidemod.com/guides/developers/data-storage, https://docs.oxidemod.com/guides/owners/data-files, https://github.com/OxideMod/Oxide.Docs/tree/main/docs/guides/developers/database.md, https://github.com/CarbonCommunity/Carbon/tree/main/src/Carbon.Components/Carbon.Common/src/Oxide/Configuration/DataFileSystem.cs, https://github.com/CarbonCommunity/Carbon/blob/main/src/Carbon.Components/Carbon.Common/src/Oxide/OxideMod.cs.
