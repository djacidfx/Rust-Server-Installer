[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# JSON and plugin configuration


**Applies to:** Oxide (verified from source and docs) and Carbon (file names verified; usage inferred to match Oxide because Carbon ships Oxide's `DynamicConfigFile`). Source-reviewed only.

Lessons: [JSON fundamentals](Academy-L053-JSON-fundamentals), [Configuration classes](Academy-L054-Configuration-classes), [Default configuration generation](Academy-L055-Default-configuration-generation), [Reading and saving settings](Academy-L056-Reading-and-saving-settings), [Validation](Academy-L057-Configuration-validation), [Malformed configuration recovery](Academy-L058-Malformed-configuration-recovery), [Migrations](Academy-L061-Configuration-and-data-migrations), [Localization](Academy-L062-Localization).

## File locations

| Item | Oxide | Carbon | Confidence |
| --- | --- | --- | --- |
| Plugin config | `oxide/config/<PluginName>.json` | `carbon/configs/<PluginName>.json` (folder is `configs`, not `config`) | verified (Oxide); verified (Carbon folder from `Defines.cs`) |
| Framework config | `oxide.config.json` | `carbon/config.json` | verified |
| Lang files | `oxide/lang/<code>/<PluginName>.json` | `carbon/lang` (folder name inferred) | verified (Oxide); inferred (Carbon) |

Files must be valid JSON. Apply a config edit with `oxide.reload <Plugin>` (Carbon: `c.reload <plugin>`), or let the file watcher reload the plugin when its `.cs` file is saved (Oxide `PluginWatchers`; Carbon `Watchers` config). Oxide's owner guide applies config edits with an explicit reload.

## Config lifecycle (Oxide, from source)

1. The plugin declares or overrides `LoadDefaultConfig()`; `HasConfig` becomes true.
2. `LoadConfig()` creates `Config` at `<ConfigPath>/<Name>.json`.
3. If the file is absent, `LoadDefaultConfig()` runs and then `SaveConfig()`.
4. `Config.Load()` reads the file. An exception is caught and reported as a failed config load.
5. The plugin reads its values (read in `Loaded()` or `OnServerInitialized()`, not `Init()`, per the lifecycle docs).

Exact ordering relative to `Init()` is inferred; the docs and source differ (see [Plugin lifecycle](Academy-L037-Plugin-and-server-lifecycle)).

## Members

| Member | Signature | Confidence |
| --- | --- | --- |
| `Config` | `DynamicConfigFile Config { get; private set; }` | verified |
| `LoadConfig` | `protected virtual void LoadConfig()` | verified |
| `LoadDefaultConfig` | `protected virtual void LoadDefaultConfig()` (override it) | verified |
| `SaveConfig` | `protected virtual void SaveConfig()`; catches and reports errors | verified |
| `DynamicConfigFile.ReadObject<T>` | `T ReadObject<T>(string filename = null)` | verified |
| `DynamicConfigFile.WriteObject<T>` | `void WriteObject<T>(T config, bool sync = false, string filename = null)` | verified |
| Others | `Load`, `Save`, `Exists`, `Delete`, `Clear`, `Remove(key)`, `Get<T>(params string[] path)`, `Set(params object[])`, `Settings` (`JsonSerializerSettings`), `SanitizeName` | verified |
| Hook | `OnConfigChanged` can override change handling | verified (docs) |

## A typed configuration

*Fragment, not a complete file:*

```csharp
// Oxide RustPlugin. Typed config class with readable key names.
private class PluginConfig
{
    [JsonProperty("Reward amount")]
    public int RewardAmount = 10;

    [JsonProperty("Allowed ranks")]
    public List<string> AllowedRanks = new List<string> { "default" };
}

private PluginConfig _config;

protected override void LoadDefaultConfig()
{
    _config = new PluginConfig();
    SaveConfig();
}

protected override void LoadConfig()
{
    base.LoadConfig();
    try { _config = Config.ReadObject<PluginConfig>(); }
    catch { _config = null; }
    if (_config == null)
    {
        PrintWarning("Configuration could not be read; using defaults.");
        LoadDefaultConfig();
    }
}

protected override void SaveConfig() => Config.WriteObject(_config, true);
```

Uses the pattern from the Oxide tutorial (override the three members, `Config.ReadObject` and `Config.WriteObject` with a typed class). The `try`/`catch` recovery is Academy guidance. Typed classes need `using Newtonsoft.Json;` and `using System.Collections.Generic;`.

## Newtonsoft attributes and settings

| Item | Use | Confidence |
| --- | --- | --- |
| `[JsonProperty("Name")]` or `[JsonProperty(PropertyName = "Name")]` | Readable key names in the file | verified (docs) |
| `[JsonIgnore]` | Field is not saved | verified (docs) |
| `ObjectCreationHandling.Replace` on list defaults | Stops defaults being appended on every load | verified (docs) |
| `[JsonConverter(typeof(Vault.Protected))]` | Carbon only: resolves `{factory:id}` values from `carbon.vault` | verified (Carbon docs) |

## Data-file API (shared with persistent data)

| Member | Notes |
| --- | --- |
| `Interface.Oxide.DataFileSystem.ReadObject<T>(string name)` | Creates `Activator.CreateInstance<T>()` and writes it when the file is missing; needs a parameterless constructor. Throws on malformed JSON. |
| `WriteObject<T>(string name, T Object, bool sync = false)` | |
| `ExistsDatafile(string name)` | |

See [Persistent data](Academy-Reference-Persistent-data) for the full table.

## Failure behaviour

| Situation | Behaviour | Confidence |
| --- | --- | --- |
| Config file missing | Defaults generated and saved | verified |
| Config file malformed | Oxide reports a failed config load; code that calls `Config.ReadObject` directly sees the exception | verified |
| Data file malformed | `ReadObject<T>` throws; docs example wraps it in `try`/`catch` and falls back | verified |
| Key missing from an old file | Typed deserialisation keeps the field's initial value; add a migration or a version field | inferred (standard Newtonsoft behaviour, not in notes) |

## Security and hygiene

| Rule | Reason |
| --- | --- |
| Do not store a webhook URL or API key anywhere except config; never log it, never put it in chat or a published example | A Discord webhook token is the only credential (inferred) |
| Validate values after loading (range, empty strings, negative counts) | Admins edit files by hand |
| Carbon admins can keep secrets in the Vault | verified (Carbon docs); no Oxide equivalent was confirmed |
| Do not add keys that change game balance without a documented default | Support and review |

Sources: https://docs.oxidemod.com/guides/developers/data-storage, https://docs.oxidemod.com/guides/developers/my-first-plugin, https://docs.oxidemod.com/guides/owners/data-files, https://github.com/OxideMod/Oxide.Core/blob/develop/src/Plugins/Plugin.cs, https://github.com/OxideMod/Oxide.Core/blob/develop/src/Configuration/DynamicConfigFile.cs, https://github.com/OxideMod/Oxide.Core/blob/develop/src/DataFileSystem.cs, https://github.com/CarbonCommunity/Carbon.Documentation/blob/main/docs/owners/configuring-carbon.md, https://www.newtonsoft.com/json/help/html/JsonPropertyName.htm.


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
