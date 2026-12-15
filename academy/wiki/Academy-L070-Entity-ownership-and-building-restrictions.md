[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L070 Entity ownership and building restrictions

| | |
| --- | --- |
| Module | 8 · Gameplay modifications |
| Level | Intermediate |
| Time | About 45 minutes |
| Framework | Oxide |

**What you will learn**

- Explain what an entity is and what ownership means for a placed object
- Use CanBuild to refuse a placement and OnEntityBuilt to record one, with the correct return values
- Persist per-player counters in a data file, save them at safe moments and recover from a broken file
- Add a permission bypass and a reset command, and explain the limits of a placement counter

**Before you start**

- [L042 Building and entity events](Academy-L042-Building-and-entity-events)
- [L044 Hook return values and plugin conflicts](Academy-L044-Hook-return-values-and-plugin-conflicts)
- [L045 Permission registration](Academy-L045-Permission-registration)
- [L059 Persistent player data](Academy-L059-Persistent-player-data)
- [L060 Data across server restarts](Academy-L060-Data-across-server-restarts)


## In plain English

In Rust almost everything you can see in the world that is not terrain is an **entity**: a wall, a door, a campfire, a storage box, a barrel, an animal, even a player. When a player places a wall with the building plan, the game creates a new entity for it and links it to the player who placed it. That link is the idea of **ownership**: the game remembers who made an entity, which is how code can later answer questions such as "whose box is this?" or "how many things has this player built?".

Servers limit building for practical reasons. A large base of thousands of entities makes the server work harder (every entity costs memory and network effort). A fair-play server may want a cap so one group does not cover the whole map. A testing server may want to stop a mistaken script from placing thousands of objects.

This lesson teaches the two hooks that sit around placement:

- `CanBuild` is asked **before** something is placed. If your plugin gives a non-null answer, the placement is cancelled.
- `OnEntityBuilt` is called **after** something has been placed. It is a notification and returns nothing.

Combine them and you get a simple placement limit: count in `OnEntityBuilt`, check in `CanBuild`, refuse when the count has reached the cap. The example plugin, BuildingLimits, does exactly that, keeps the counts in a data file so they survive restarts, resets them when a new map is created, lets chosen players bypass the limit by permission, and gives administrators a command to clear one player's count. It is the starting point for project [BuildingLimits](Academy-P18-Building-restrictions).

We will also be direct about the weaknesses of this design. A counter of *placements* is not the same as a count of things *currently standing*, and the lesson shows where that difference matters.

## Compatibility and framework notes

This lesson targets Oxide-style plugins (block namespace `Oxide.Plugins`, base class `RustPlugin`). Carbon loads Oxide-style source plugins, so the same file is expected to load on Carbon. Nothing has been compiled or run; the example is source-reviewed only.

Same on both: plugin skeleton, `[ChatCommand]`, `permission` and the data file API. Different: data files live in `oxide/data` on Oxide and `carbon/data` on Carbon, configuration in `oxide/config` or `carbon/configs`, and reload commands are `oxide.reload BuildingLimits` or `c.reload BuildingLimits`. Carbon also offers its own `[Permission]` and `[Cooldown]` attributes on commands, which do not exist on Oxide; this lesson does not use them.

The hook details come from Oxide's hook data. That data does not mark any hook as having a Carbon equivalent and Carbon's own hook list was not compared, so Carbon support for `CanBuild`, `OnEntityBuilt`, `OnServerSave` and `OnNewSave` is unverified.

> **Unverified:** Game members such as `Planner`, `Construction`, `BaseEntity`, `BasePlayer` and the way to find the player behind a `Planner` (the example uses `planner.GetOwnerPlayer()`) come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

> **Unverified:** The commonly used `OwnerID` field of an entity (the id of the player who placed it) is not confirmed by the sources used for this course. The example does not need it. If you use it in exercises, confirm it in your IDE first.

> **Unverified:** When `OnNewSave` fires relative to plugin loading at server start was not confirmed. The example therefore also provides an administrator reset command.

## Step by step

1. **Create the file** named exactly `BuildingLimits.cs` and paste the complete example from the next section.
2. **Copy it into the plugins folder** using the commands after this list. On Carbon use `carbon/plugins`.
3. **Check the console** for a loaded message and for any compiler error.
4. **Open the configuration file** `oxide/config/BuildingLimits.json` (Carbon: `carbon/configs`). It holds the placement limit and the length of the pause between "limit reached" messages.
5. **Set a small limit** such as `3` for the test, save, and run `oxide.reload BuildingLimits` (Carbon: `c.reload BuildingLimits`).
6. **Grant yourself the bypass permission only when you want to test it**: `oxide.grant user <steamid> buildinglimits.bypass` (Carbon: `c.grant user <steamid> buildinglimits.bypass`). Remove it with `oxide.revoke` (Carbon: `c.revoke`).
7. **Place four objects** as a normal player. The fourth should be refused with a chat message. Type `/buildcount` to see your counter.
8. **Clear the counter** as an administrator who holds `buildinglimits.admin`: `/buildlimit_reset <steamid>`.
9. **Look at the data file** `oxide/data/BuildingLimits.json` (Carbon: `carbon/data`) after a save or an unload to see the stored counts.

On Windows (PowerShell), from the folder that holds the file:

```powershell
Copy-Item .\BuildingLimits.cs "C:\rustserver\oxide\plugins\BuildingLimits.cs"
```

On Ubuntu (bash):

```bash
cp ./BuildingLimits.cs ~/rustserver/oxide/plugins/BuildingLimits.cs
```

## Complete example

An original example for Oxide (and in principle Carbon). Source-reviewed only: not compiled, not executed, not runtime-qualified.

**BuildingLimits.cs** (complete file)

```csharp
using System;
using System.Collections.Generic;
using Newtonsoft.Json;
using Oxide.Core;
using UnityEngine;

namespace Oxide.Plugins
{
    [Info("BuildingLimits", "WildCat Studio", "1.0.0")]
    [Description("Limits how many things each player may place, with a permission bypass.")]
    public class BuildingLimits : RustPlugin
    {
        private const string PermBypass = "buildinglimits.bypass";
        private const string PermAdmin = "buildinglimits.admin";
        private const string DataName = "BuildingLimits";

        private PluginConfig _config;
        private StoredData _data;
        private bool _dirty;
        private readonly Dictionary<string, DateTime> _lastNotice = new Dictionary<string, DateTime>();

        private class PluginConfig
        {
            [JsonProperty("Maximum placements per player (0 means no limit)")]
            public int MaxPlacements = 200;

            [JsonProperty("Seconds between 'limit reached' messages to one player")]
            public int NoticeSeconds = 5;
        }

        private class StoredData
        {
            public Dictionary<string, int> Counts = new Dictionary<string, int>();
        }

        protected override void LoadDefaultConfig()
        {
            _config = new PluginConfig();
        }

        protected override void SaveConfig()
        {
            if (_config != null)
            {
                Config.WriteObject(_config, true);
            }
        }

        private void Init()
        {
            permission.RegisterPermission(PermBypass, this);
            permission.RegisterPermission(PermAdmin, this);
        }

        private void Loaded()
        {
            try
            {
                _config = Config.ReadObject<PluginConfig>();
                if (_config == null)
                {
                    throw new InvalidOperationException("The configuration file was empty.");
                }
            }
            catch (Exception ex)
            {
                PrintWarning("Could not read the configuration, using defaults: " + ex.GetType().Name);
                PrintWarning("To fix it: check the plugin configuration file with a JSON validator (look for a missing comma, quote or bracket), then reload the plugin.");
                LoadDefaultConfig();
                SaveConfig();
            }

            if (_config.MaxPlacements < 0)
            {
                _config.MaxPlacements = 0;
            }

            if (_config.NoticeSeconds < 1)
            {
                _config.NoticeSeconds = 1;
            }

            try
            {
                _data = Interface.Oxide.DataFileSystem.ReadObject<StoredData>(DataName);
            }
            catch (Exception ex)
            {
                PrintWarning("Could not read the data file, starting with empty counts: " + ex.GetType().Name);
                _data = null;
            }

            if (_data == null || _data.Counts == null)
            {
                _data = new StoredData();
            }
        }

        private void Unload()
        {
            SaveData();
        }

        private void OnServerSave()
        {
            SaveData();
        }

        // A new map means a new wipe, so start every count again.
        private void OnNewSave(string strFilename)
        {
            if (_data == null)
            {
                _data = new StoredData();
            }

            _data.Counts.Clear();
            _dirty = true;
            SaveData();
        }

        // Asked before placement. Any non-null return cancels it silently.
        private object CanBuild(Planner planner, Construction construction, Construction.Target target)
        {
            if (_config.MaxPlacements <= 0 || planner == null)
            {
                return null;
            }

            BasePlayer player = planner.GetOwnerPlayer();
            if (player == null)
            {
                return null;
            }

            if (GetCount(player.UserIDString) < _config.MaxPlacements)
            {
                return null;
            }

            if (permission.UserHasPermission(player.UserIDString, PermBypass))
            {
                return null;
            }

            Notify(player);
            return false;
        }

        // Notification after placement. Nothing is returned.
        private void OnEntityBuilt(Planner planner, GameObject gameObject)
        {
            if (planner == null || gameObject == null)
            {
                return;
            }

            BasePlayer player = planner.GetOwnerPlayer();
            if (player == null)
            {
                return;
            }

            BaseEntity entity = gameObject.ToBaseEntity();
            if (entity == null)
            {
                return;
            }

            string id = player.UserIDString;
            _data.Counts[id] = GetCount(id) + 1;
            _dirty = true;
        }

        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            if (player != null)
            {
                _lastNotice.Remove(player.UserIDString);
            }
        }

        [ChatCommand("buildcount")]
        private void CmdBuildCount(BasePlayer player, string command, string[] args)
        {
            int used = GetCount(player.UserIDString);
            string limit = _config.MaxPlacements > 0 ? _config.MaxPlacements.ToString() : "no limit";
            player.ChatMessage("Placements used: " + used + " of " + limit + ".");
        }

        [ChatCommand("buildlimit_reset")]
        private void CmdReset(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, PermAdmin))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            ulong parsed;
            if (args.Length != 1 || !ulong.TryParse(args[0], out parsed))
            {
                player.ChatMessage("Usage: /buildlimit_reset <steamid>");
                return;
            }

            string id = parsed.ToString();
            if (_data.Counts.Remove(id))
            {
                _dirty = true;
                SaveData();
                player.ChatMessage("Count cleared for " + id + ".");
            }
            else
            {
                player.ChatMessage("No count was stored for " + id + ".");
            }
        }

        private int GetCount(string id)
        {
            int value;
            return _data.Counts.TryGetValue(id, out value) ? value : 0;
        }

        private void Notify(BasePlayer player)
        {
            DateTime last;
            DateTime now = DateTime.UtcNow;
            if (_lastNotice.TryGetValue(player.UserIDString, out last) && (now - last).TotalSeconds < _config.NoticeSeconds)
            {
                return;
            }

            _lastNotice[player.UserIDString] = now;
            player.ChatMessage("You have reached the placement limit of " + _config.MaxPlacements + ".");
        }

        private void SaveData()
        {
            if (!_dirty || _data == null)
            {
                return;
            }

            Interface.Oxide.DataFileSystem.WriteObject(DataName, _data);
            _dirty = false;
        }
    }
}
```

This fragment is not part of the file. It shows another placement-related hook, the cupboard (the tool cupboard, Rust's building privilege object) being authorized. Authorizing means a player adds themselves to the list allowed to build in that area. A non-null return cancels it:

*Fragment, not a complete file:*

```csharp
private object OnCupboardAuthorize(BuildingPrivlidge privlidge, BasePlayer player)
{
    // Class name is spelled "BuildingPrivlidge" in the game code.
    if (permission.UserHasPermission(player.UserIDString, "buildinglimits.authorize"))
    {
        return null;
    }

    return false; // cancels the authorize
}
```

## How the code works

**Constants.** The three `const` strings name the two permissions and the data file. Permission names start with the lowercase plugin name and a dot, the convention that avoids a "Missing plugin name prefix" warning.

**Fields.** `_config` holds settings, `_data` holds the stored counts, `_dirty` is a flag meaning "something changed since the last save", and `_lastNotice` remembers when each player was last told about the limit. `readonly` means the dictionary variable itself never changes (its contents do).

**Config and data classes.** `PluginConfig` has two settings with defaults. `StoredData` has one dictionary mapping the player's id as text to a whole-number count. We use text ids (`UserIDString`) because they are a safe key in JSON.

**`Init`.** Registers both permissions. Hook order is Init, then Loaded, then OnServerInitialized.

**`Loaded`.** Reads the configuration as in earlier lessons and clamps odd values. Then it reads the data file. Reading a data file throws an error if the JSON is malformed, so it sits in a `try`/`catch`: the plugin warns and starts with empty counts instead of failing to load. (Starting empty and later overwriting the damaged file loses the counts; a careful plugin would copy the bad file aside first, as discussed in [Malformed configuration recovery](Academy-L058-Malformed-configuration-recovery).)

**Saving.** `SaveData` writes only when `_dirty` is true. It is called on unload, on `OnServerSave` (called at the start of an automated server save), after an administrator reset, and on `OnNewSave`. Counts are not written on every placement: file writes on the main thread are slow and placements can be frequent.

**`OnNewSave`.** Called when the game creates a new save file (a new map). We clear all counts. The null check covers the case where the hook runs before `Loaded` has read the data file. See the Unverified note about timing; the reset command is the fallback.

**`CanBuild`.** The decision tree is ordered cheapest first: no limit configured means no opinion; no planner means no opinion; no player behind the planner means no opinion. Then compare the count with the limit; below it, return `null`. Only when the player is at the limit do we check the bypass permission (so the permission lookup is not done for every placement) and then tell the player and return `false`. Because the game cancels *silently*, the plugin sends its own message, and `Notify` throttles it.

**`OnEntityBuilt`.** After placement, find the player the same way, convert the placed game object into a `BaseEntity` with the `ToBaseEntity()` helper that Oxide's data documents for this hook, and add one to the player's count. The method returns nothing.

**`OnPlayerDisconnected`.** Forgets the throttle entry so the dictionary does not grow.

**Commands.** `/buildcount` tells the player their counter. `/buildlimit_reset` is for administrators: it checks the permission first, validates that exactly one argument was given and that it is a valid number with `ulong.TryParse` (so letters or an empty value cannot do harm), then removes the stored count.

## Expected behavior

If the plugin loads you should see a loaded message, a configuration file with a limit of 200, and (after a save or unload) a data file. With the limit lowered to 3, you should expect the first three placements by a player to succeed, and the fourth to be refused with a chat line saying the limit was reached. `/buildcount` should print the used count. A player with the bypass permission should not be refused. After `/buildlimit_reset <steamid>` the player should be able to place again.

Because the plugin counts placements and never subtracts, picking up or destroying an object does **not** give the slot back. That is a design limit, not a bug in the example; see the Security section and the exercises.

## Common mistakes

- **Returning `true` from `CanBuild` to mean "allowed".** Any non-null return cancels placement. Returning `true` blocks everyone from building. Return `null` to allow.
- **Expecting a message from the game.** `CanBuild` cancels silently; send your own message and throttle it.
- **Not checking for null.** `planner.GetOwnerPlayer()` can give no player (for example an automated placement). Calling members on a missing object throws an error every time the hook fires.
- **Wrong signature.** `OnEntityBuilt(Planner instance, GameObject gameObject)` returns nothing; `CanBuild(Planner, Construction, Construction.Target)` returns an object. A method that differs in types is never called.
- **Writing the data file on every placement.** That is disk work on the main thread. Save at safe moments.
- **Using player names as keys.** Names change and repeat. Use the id.
- **Giving the bypass to everyone.** Use `oxide.grant` on a group (lesson [Permission groups and roles](Academy-L047-Permission-groups-and-roles)), not on `default`.
- **Treating the counter as "things standing now".** It is placements since the last reset.

## Troubleshooting

| Symptom | Likely cause | What to do |
| --- | --- | --- |
| Nobody can build at all | A bug returns a non-null value from `CanBuild` for everyone (for example `return true`) | Unload the plugin with `oxide.unload BuildingLimits`, fix the returns, reload. |
| Limit never triggers | `planner.GetOwnerPlayer()` gives no player, or the limit is `0` | Add a `Puts` in `CanBuild` to see which branch is taken. Confirm the member name in your IDE. |
| Counts vanish after restart | Plugin was killed before saving, or the file was malformed | Check the console for the data warning. Counts are saved on unload and on `OnServerSave`. |
| Console warning about data | The JSON file is damaged | Fix or delete `oxide/data/BuildingLimits.json` and reload. |
| `/buildlimit_reset` says no permission | The admin permission is not granted | `oxide.grant user <steamid> buildinglimits.admin` (Carbon: `c.grant`). |
| Counts reset at wipe unexpectedly | `OnNewSave` fired | Expected; see the Unverified note. |

## Security considerations

**The naive version.** Here is a limit that looks fine:

*Fragment, not a complete file:*

```csharp
private object CanBuild(Planner planner, Construction construction, Construction.Target target)
{
    BasePlayer player = planner.GetOwnerPlayer();
    if (_data.Counts[player.UserIDString] > 200)
    {
        return false;
    }

    return true; // "building is allowed"
}
```

**Why it is unsafe.** Four problems. First, `return true` is not "allowed": any non-null value cancels the placement, so this plugin stops *everyone* from building. Second, `planner` and `player` are used without checks, so an automated placement throws an error on every call. Third, `Counts[...]` throws if the player has no entry, which is true for every new player. Fourth, there is no bypass, so an administrator cannot fix a stuck server by building. Each of these is a mistake rather than an attack, but on a live server the effect is the same as an attack: players cannot play.

**The safer version** is the complete example. It returns `null` unless it means to refuse, checks every object it uses, reads counts through `TryGetValue`, validates command arguments, and requires permissions for the reset command.

Further safeguards:

- **Do not trust a counter blindly.** A counter that only increases will drift from reality (players pick things up and destroy them). If the limit matters, provide a way to recompute it (see the exercises) and an admin reset.
- **Protect admin commands with permissions**, never by checking a name typed in chat.
- **Do not trust text a player types.** `ulong.TryParse` and the argument count check stop malformed input.
- **Avoid publishing other players' counts** to everyone; `/buildcount` shows only the caller's own.
- **Beware game balance.** A placement limit changes how the game plays; tell your players the rule.

## Performance considerations

`CanBuild` is rated medium in the hook data: it runs when a player tries to place something, which is much less often than damage or inventory hooks, but it can run repeatedly during one build session. The example keeps it cheap: integer comparisons, one dictionary lookup, and a permission lookup only for players already at the limit.

`OnEntityBuilt` runs once per placement. The work is one dictionary write and setting a flag. Writing to disk is deliberately kept out of it.

Saving is batched: `SaveData` runs at server save and unload, and only if something changed. If the file grows very large (many thousands of players), a JSON file written on the main thread becomes slow; that is the point where a database is the better tool (lesson [Database integration](Academy-L087-Database-integration)).

Be careful about hooks that look attractive but are very busy. If you wanted to *decrease* counts when something is destroyed, `OnEntityKill` fires for everything including already-dying objects and is rated hot; `OnEntitySpawned` fires for every entity including each one loaded at server start. Keep any method on those hooks to a type check and an early return.

## Practice exercises

1. **Change the numbers.** Set the limit to `10` and the notice interval to `15`. Predict how often a player at the limit sees a message if they keep trying. (Beginner.)
2. **Another command.** Add `/buildleft`, which tells a player how many placements they have left. Handle the "no limit" case. (Beginner.)
3. **Bypass for a group.** Create a group with `oxide.group add builders`, grant it `buildinglimits.bypass`, and add yourself. Write the commands and explain how you would check it worked. (Intermediate.)
4. **Give slots back.** Describe how you could subtract from a player's count when one of their placed objects is removed. Name the hook, say why it is expensive, which ownership information you need, and what you would confirm in your IDE. Do not write the plugin code. (Advanced.)
5. **Authorize rule.** Take the cupboard fragment and write a complete file `AuthorizeGate.cs` that cancels cupboard authorization for players lacking a permission, with a throttled message. Mark which game members you could not confirm. (Advanced.)

## Exercise solutions

<details>
<summary>Solution 1</summary>

Edit `oxide/config/BuildingLimits.json` so that the limit is `10` and the notice interval is `15`, then reload. A player who keeps pressing the place button at the limit should be refused each time, but should see a chat line at most once every 15 seconds.

</details>


<details>
<summary>Solution 2</summary>

*Fragment, not a complete file:*

```csharp
[ChatCommand("buildleft")]
private void CmdBuildLeft(BasePlayer player, string command, string[] args)
{
    if (_config.MaxPlacements <= 0)
    {
        player.ChatMessage("There is no placement limit.");
        return;
    }

    int left = _config.MaxPlacements - GetCount(player.UserIDString);
    player.ChatMessage("Placements left: " + (left < 0 ? 0 : left) + ".");
}
```
The clamp to zero covers a player who is over a limit that was lowered after they built.

</details>


<details>
<summary>Solution 3</summary>

```bash
oxide.group add builders
oxide.grant group builders buildinglimits.bypass
oxide.usergroup add <steamid> builders
```
The exact words after `oxide.group` and `oxide.usergroup` (such as `add`) were not confirmed for this course, so treat the three lines above as **UNVERIFIED** syntax; type the command name alone, or check the Oxide commands page, to see what your version expects. On Carbon use `c.grant` for the grant (check Carbon's own documentation for the group commands). To verify, place more objects than the limit as that player, and use `oxide.show` (Carbon: `c.show`) to inspect permissions.

</details>


<details>
<summary>Solution 4</summary>

The hook is `OnEntityKill(BaseNetworkable instance)`: non-null cancels removal, so return `null`. It fires for everything, including objects already dying, so the method must begin with a quick type test and return at once for anything you do not track. You need to know who placed the entity; the commonly used `OwnerID` field is the usual place, but this course did not confirm it, so confirm it in your IDE (F12 on `BaseEntity`). You also need to ensure you subtract only for things the plugin counted, otherwise counts drift below the truth. Test on a private server.

</details>


<details>
<summary>Solution 5</summary>

Use the fragment's method, add `Init` to register `buildinglimits.authorize` (or a new name starting with `authorizegate.`), a dictionary and time check for throttling like `Notify` above, and a message through `player.ChatMessage`. Unverified items: the exact members of `BuildingPrivlidge`, and the fact that the cupboard class is spelled with that unusual name in the game code. Return `null` for allowed players and `false` otherwise.

</details>


## Knowledge check

**Question:** A plugin's `CanBuild` ends with `return true;` to mean "allow". What happens?

- Building is allowed for everyone
- Placement is cancelled for everyone, because any non-null return cancels it
- Only administrators are blocked
- The game ignores the value

<details>
<summary>Show the answer</summary>

**Answer:** Placement is cancelled for everyone, because any non-null return cancels it

In the hook data `CanBuild` cancels on any non-null value. To allow, return `null`.

</details>


**Question:** Why does the example save the data file in `OnServerSave` and `Unload` rather than inside `OnEntityBuilt`?

- The file format forbids frequent writes
- File writing on the main thread is slow, so it is batched at safe moments
- `OnEntityBuilt` cannot access data
- Oxide only allows one write per hour

<details>
<summary>Show the answer</summary>

**Answer:** File writing on the main thread is slow, so it is batched at safe moments

Hooks run on the main thread, so disk work inside a frequent hook delays the whole game.

</details>


**Question:** What does the placement counter in the example actually measure?

- The number of entities currently standing
- The number of placements since the last reset or wipe, which does not go down when things are removed
- The number of players online
- The number of doors

<details>
<summary>Show the answer</summary>

**Answer:** The number of placements since the last reset or wipe, which does not go down when things are removed

Nothing subtracts from the counter, which is why the lesson calls it a placement budget and suggests an admin reset.

</details>


**Question:** Which is the right way to read a number typed by an administrator in a chat command?

- Use `Convert.ToUInt64(args[0])` without checking
- Trust it, because only administrators can run the command
- Check the argument count and use `ulong.TryParse`, then act only if it succeeded
- Ignore the argument

<details>
<summary>Show the answer</summary>

**Answer:** Check the argument count and use `ulong.TryParse`, then act only if it succeeded

Even trusted users mistype. Checking input prevents exceptions and surprising actions.

</details>


## Further reading

- [Oxide hook index](https://docs.oxidemod.com/hooks/index): find `CanBuild`, `OnEntityBuilt`, `OnCupboardAuthorize`, `OnServerSave` and `OnNewSave` and check their current signatures.
- [Facepunch wiki: Hooks](https://wiki.facepunch.com/rust/Hooks): the official explanation that a hook may block an action or run after it.
- [Oxide permissions guide](https://docs.oxidemod.com/guides/developers/permissions): registering permissions and the lowercase plugin-name prefix.
- [Oxide data storage guide](https://docs.oxidemod.com/guides/developers/data-storage): where data files live and how they are read and written.
- [Oxide.Core DataFileSystem source](https://github.com/OxideMod/Oxide.Core/blob/develop/src/DataFileSystem.cs): shows that `ReadObject` writes a default when the file is missing.


---

← [L069 Spawn and respawn behavior](Academy-L069-Spawn-and-respawn-behavior) | [L071 PvE protection](Academy-L071-PvE-protection) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
