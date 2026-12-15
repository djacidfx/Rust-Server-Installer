[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L069 Spawn and respawn behavior

| | |
| --- | --- |
| Module | 8 · Gameplay modifications |
| Level | Intermediate |
| Time | About 40 minutes |
| Framework | Oxide |

**What you will learn**

- Tell apart OnPlayerRespawn (before, can replace the spawn) and OnPlayerRespawned (after, notification)
- Keep per-player state with an expiry time and clean it up so it cannot grow forever
- Block damage during a short grace period with OnEntityTakeDamage and return the right kind of value
- Explain the abuse risks of respawn protection and how a time limit and a configured range reduce them

**Before you start**

- [L038 Player connections and disconnections](Academy-L038-Player-connections-and-disconnections)
- [L039 Death and respawning](Academy-L039-Death-and-respawning)
- [L040 Damage and combat events](Academy-L040-Damage-and-combat-events)
- [L044 Hook return values and plugin conflicts](Academy-L044-Hook-return-values-and-plugin-conflicts)
- [L056 Reading and saving settings](Academy-L056-Reading-and-saving-settings)


## In plain English

When a player dies in Rust, the game shows a respawn screen. The player picks a place to come back: a sleeping bag or bed they placed earlier, or a random spot on the map. The moment they appear again is called a **respawn**. A **spawn point** is the location (and facing direction) where a player appears.

Server owners care about respawns for three reasons. First, a respawn is a natural moment to do something: greet the player, give a small starter item, or write a line in a log. Second, respawn spots can be abused: if players are killed again within seconds of appearing, the server feels unfair. Third, owners sometimes want to control *where* players appear, for example away from a monument during an event.

This lesson shows two different kinds of hook for the same event:

- `OnPlayerRespawn` runs **before** the player appears. It can replace the spawn point by returning a replacement value of the right type.
- `OnPlayerRespawned` runs **after** the player has appeared. It only notifies; whatever you return does nothing.

The example plugin, RespawnGrace, uses the "after" hook. When a player respawns it notes the time, and for a short configurable number of seconds it stops damage to that player. Think of it as a few seconds of protection so someone is not shot the instant they appear. It also sends the player a short chat message. The plugin keeps a small table in memory (a **dictionary**: a collection of key and value pairs, here "player id" and "protected until this time") and removes entries so the table cannot grow forever.

Respawn protection changes game balance, so it must be short, configurable and off if the owner wants it off. [PvE protection](Academy-L071-PvE-protection) builds on the same damage hook for a bigger rule set.

## Compatibility and framework notes

This lesson targets Oxide-style plugins (block namespace `Oxide.Plugins`, base class `RustPlugin`). The same source is expected to load on Carbon, which loads Oxide-style plugins. Nothing here has been compiled or run; the example is source-reviewed only.

The same on both: the plugin skeleton, `Config`, and the hook names. Different: the configuration file is `oxide/config/RespawnGrace.json` on Oxide and under `carbon/configs` on Carbon, and the reload command is `oxide.reload RespawnGrace` or `c.reload RespawnGrace`.

The hooks come from Oxide's hook data. That data does not mark any hook as available in Carbon, and Carbon's hook list was not compared hook by hook, so treat Carbon support for each hook here as unverified until you check Carbon's hook reference.

> **Unverified:** Game members such as `BasePlayer.userID`, `BasePlayer.UserIDString`, `BasePlayer.ChatMessage`, `BasePlayer.SpawnPoint`, `SleepingBag` and `HitInfo` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

> **Unverified:** When exactly `OnPlayerRespawned` fires relative to a player joining the server for the first time, or relative to waking at a sleeping bag, was not confirmed. Oxide's hook data says only that it is injected in the game's respawn routine. Test on a private server before you rely on it for anything other than a notification.

## Step by step

1. **Create the file** named exactly `RespawnGrace.cs` and paste the complete example from the next section into it.
2. **Copy it into the plugins folder** with the commands shown after this list. Replace the server path with your own. On Carbon use `carbon/plugins`.
3. **Check the console.** Oxide and Carbon compile a saved file automatically. Look for a loaded message for RespawnGrace and for compiler errors.
4. **Open the generated configuration** `oxide/config/RespawnGrace.json` (Carbon: `carbon/configs`). It contains a grace length in seconds, whether to send a chat message, and the message text.
5. **Test with two accounts or a test character.** Die (or use a test method you trust on a private server), respawn, and try to take damage during the first seconds.
6. **Change the grace length**, save the JSON, and run `oxide.reload RespawnGrace` (Carbon: `c.reload RespawnGrace`). The new value applies to respawns after the reload.
7. **Set the grace length to `0`** and reload to confirm the rule can be switched off without removing the plugin.

On Windows (PowerShell), from the folder that holds the file:

```powershell
Copy-Item .\RespawnGrace.cs "C:\rustserver\oxide\plugins\RespawnGrace.cs"
```

On Ubuntu (bash):

```bash
cp ./RespawnGrace.cs ~/rustserver/oxide/plugins/RespawnGrace.cs
```

## Complete example

An original example for Oxide (and in principle Carbon). Source-reviewed only: not compiled, not executed, not runtime-qualified.

**RespawnGrace.cs** (complete file)

```csharp
using System;
using System.Collections.Generic;
using Newtonsoft.Json;

namespace Oxide.Plugins
{
    [Info("RespawnGrace", "WildCat Studio", "1.0.0")]
    [Description("Gives a player a few seconds without damage after respawning.")]
    public class RespawnGrace : RustPlugin
    {
        private const int MaxGraceSeconds = 60;

        private PluginConfig _config;
        private readonly Dictionary<ulong, DateTime> _graceUntil = new Dictionary<ulong, DateTime>();

        private class PluginConfig
        {
            [JsonProperty("Grace period in seconds (0 turns it off, maximum 60)")]
            public int GraceSeconds = 5;

            [JsonProperty("Send a chat message when the grace period starts")]
            public bool SendMessage = true;

            [JsonProperty("Message text")]
            public string MessageText = "You are protected from damage for a few seconds.";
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

            if (_config.GraceSeconds < 0)
            {
                _config.GraceSeconds = 0;
            }

            if (_config.GraceSeconds > MaxGraceSeconds)
            {
                PrintWarning("Grace period is above " + MaxGraceSeconds + " seconds; using " + MaxGraceSeconds + ".");
                _config.GraceSeconds = MaxGraceSeconds;
            }
        }

        private void Unload()
        {
            _graceUntil.Clear();
        }

        // Notification after a player has appeared again. Nothing is returned.
        private void OnPlayerRespawned(BasePlayer player)
        {
            if (player == null || _config.GraceSeconds <= 0)
            {
                return;
            }

            _graceUntil[player.userID] = DateTime.UtcNow.AddSeconds(_config.GraceSeconds);

            if (_config.SendMessage)
            {
                player.ChatMessage(_config.MessageText);
            }
        }

        // Called for damage to a player. Any non-null return blocks the damage.
        private object OnEntityTakeDamage(BasePlayer player, HitInfo info)
        {
            if (_graceUntil.Count == 0 || player == null)
            {
                return null;
            }

            DateTime until;
            if (!_graceUntil.TryGetValue(player.userID, out until))
            {
                return null;
            }

            if (DateTime.UtcNow >= until)
            {
                _graceUntil.Remove(player.userID);
                return null;
            }

            return false;
        }

        // Clean up so a player who left cannot keep an entry forever.
        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            if (player != null)
            {
                _graceUntil.Remove(player.userID);
            }
        }
    }
}
```

The next fragment is not part of the file. It shows the *other* respawn hook, which runs before the player appears. It only observes and returns `null`, which leaves the spawn untouched:

*Fragment, not a complete file:*

```csharp
private object OnPlayerRespawn(BasePlayer player, BasePlayer.SpawnPoint spawnPoint)
{
    Puts("Player is about to respawn.");
    return null; // returning a BasePlayer.SpawnPoint would replace where they appear
}
```

## How the code works

**Constants and fields.** `MaxGraceSeconds` is a `const`, a value that can never change while the plugin runs; it is the upper bound for the configured grace period. `_graceUntil` is a dictionary from a player's numeric id (`userID`, a 64-bit unsigned whole number called `ulong`) to a `DateTime`, the moment protection ends. It is `readonly`, meaning the variable always points at the same dictionary object, although its contents change.

**The configuration class and loading.** The setup is the same pattern as in [Crafting adjustments](Academy-L068-Crafting-adjustments): a small class with default values, `LoadDefaultConfig` and `SaveConfig` overrides, and a `try`/`catch` in `Loaded` that falls back to defaults instead of crashing on bad JSON. After loading, the plugin forces the value into the range 0 to 60. A typo such as `99999` therefore cannot create near-permanent invulnerability.

**`OnPlayerRespawned`.** Runs after the player has appeared. If the player value is missing or the grace length is zero, the method exits at once. Otherwise it stores "now plus N seconds" for that player and optionally sends the chat message. We use `DateTime.UtcNow` (the current clock time in UTC, the world standard) rather than a game timer, so the code needs no extra Unity members.

**`OnEntityTakeDamage`.** Oxide documents this hook with several parameter forms. The form with a `BasePlayer` first is the one used when the target is a player, so the method does not run for barrels, walls or animals. (The Facepunch wiki shows the general signature `OnEntityTakeDamage(BaseCombatEntity hitEntity, HitInfo info)`; the player-specific form comes from Oxide's hook data, so confirm it in the hook index for your Oxide or Carbon version.) The first line returns `null` immediately when no one is protected, which is the common case and costs almost nothing. If the player has no entry, return `null`. If the entry has expired we remove it ("lazy cleanup": we tidy up when we notice) and return `null`. Only while the entry is still valid do we return `false`, a non-null value, which blocks the damage.

**Why `false` and not `true`?** For this hook any non-null return blocks the damage; the Facepunch wiki example uses `false`. `true` would also block it. The important rule is "non-null means block", and `null` means "carry on".

**`OnPlayerDisconnected`.** Removes the entry when a player leaves, so the dictionary cannot fill with players who are gone.

**`Unload`.** Clears the dictionary so nothing stale is left if the plugin is reloaded.

**The fragment.** `OnPlayerRespawn` receives the same player and a `SpawnPoint` describing where they will appear. If a plugin returns a `SpawnPoint` value, the game uses it instead. Any other value is ignored. This example returns `null` because building a valid replacement needs members of `SpawnPoint` that were not confirmed for this course.

## Expected behavior

If the plugin loads you should see a loaded message and a configuration file with a grace length of 5 seconds. When a player respawns you should see a short chat message, and for about five seconds you should expect damage to that player to be blocked (the Oxide hook documentation says a player still gets a damage indicator unless a non-null value is returned, and this plugin does return one). After the time passes, damage should be applied normally.

Setting the grace length to `0` and reloading should switch the protection off. Setting it to a number above 60 should print a warning and use 60. A player who disconnects during the grace period should not leave an entry behind.

## Common mistakes

- **Using `OnPlayerRespawned` to change the spawn.** It runs after the player is already in the world; the return value does nothing. To change where a player appears, use `OnPlayerRespawn` and return a value of the matching spawn type.
- **Returning the wrong type from `OnPlayerRespawn`.** Only a `BasePlayer.SpawnPoint` (for the general respawn) or a `SleepingBag` (for the respawn at a bag) replaces the spawn; other values are ignored. There are two documented forms of the hook, so make sure your parameter types match the one you mean.
- **Forgetting that two plugins can answer the same hook.** If two plugins both return a spawn point, the last non-null answer wins and Oxide logs a conflict warning when the values differ (lesson [Hook return values and plugin conflicts](Academy-L044-Hook-return-values-and-plugin-conflicts)).
- **Never cleaning up the dictionary.** A table that gains an entry per respawn and never loses one is a memory leak. The example removes entries on expiry and on disconnect.
- **Storing the time with `Time.time` or similar and comparing after a restart.** Timers that start at zero on every boot make comparisons meaningless across restarts. A clock time such as UTC is simple and survives reloads of the plugin only if you also save it; here it is intentionally held in memory only.
- **Using the wrong damage overload.** The `BaseCombatEntity` form of `OnEntityTakeDamage` is for non-player targets. If you declare only that form, whether a player target reaches it was not confirmed. Use the player form for player rules.
- **Editing the file name.** `RespawnGrace.cs` must match the class `RespawnGrace`.

## Troubleshooting

| Symptom | Likely cause | What to do |
| --- | --- | --- |
| No chat message on respawn | `SendMessage` is `false`, grace is `0`, or the hook did not fire for that kind of respawn | Check the JSON, then add a `Puts` line in `OnPlayerRespawned` to see whether it runs. |
| Player still takes damage during grace | Another plugin or the game applies damage another way; or the grace expired | Check for other damage plugins. Add a `Puts` in the damage hook to see the time left. |
| Compile error about `ChatMessage` or `userID` | Member renamed by a game update | Look the member up in your IDE and update the call. |
| "Calling hook OnEntityTakeDamage resulted in a conflict" | Another plugin returns a different non-null value | Make the two plugins agree, or remove one of the rules. |
| Protection never ends | Dictionary entry not removed because the clock was changed | Restart the plugin; check the server clock. |

## Security considerations

**The naive version.** A tempting shortcut is to give protection whenever a player connects, and never to remove it:

*Fragment, not a complete file:*

```csharp
private void OnPlayerConnected(BasePlayer player)
{
    _graceUntil[player.userID] = DateTime.MaxValue; // "protect them while they load in"
}
```

**Why it is unsafe.** `DateTime.MaxValue` never expires, so every player who connects becomes permanently immune and nothing ever clears the entry; the dictionary also grows with every new visitor. Even with a sensible time, tying protection to *connecting* lets a player reconnect again and again to re-earn it. Protection tied to *respawning* is limited by the fact that a player must die first. Even so, a very long grace period turns respawn into a way to fight without risk, which is an exploit, not a feature.

**The safer version** is the complete example: protection starts only on respawn, has a short length forced into a safe range from the configuration, expires on its own, and is removed on disconnect. It also protects only the player in the hook, never a value supplied by a chat command.

Other safeguards you should consider:

- Keep the cap (`MaxGraceSeconds`) in code rather than trusting only the file, so a wrong edit cannot create a permanent shield.
- Tell players the rule exists (the chat message). Hidden invulnerability looks like cheating when someone notices it.
- Do not add a chat command that lets players grant themselves protection. If you add an admin command, protect it with a permission (lesson [Permission registration](Academy-L045-Permission-registration)).
- Consider ending protection when the protected player attacks, so it cannot be used as a shield while shooting. That needs an attack hook; see the performance section for its cost.

## Performance considerations

`OnEntityTakeDamage` is one of the hottest hooks in the game: it is called for every hit on anything that takes damage. The first lines of the example are written for that. The early `return null` when the dictionary is empty means that on a server where nobody has just respawned, the hook costs a method call and one comparison. The player overload also means the method is not even a candidate for hits on barrels and structures (Oxide calls a plugin method only if the parameter types match what the game passes; the hook data lists a separate non-player form).

Avoid in this hook: building strings, logging, searching lists with LINQ, reading files, or calling other plugins. Each of those would run for every single hit by every player.

`OnPlayerRespawned` and `OnPlayerDisconnected` fire rarely and may do slightly more work. The dictionary holds only players who respawned in the last few seconds, so it stays tiny.

Hooks run on the main thread, which is also the game's simulation thread. A slow hook delays everyone's frame. Do not start background threads from these hooks; do not use Unity objects from other threads.

## Practice exercises

1. **Message text.** Change the message in the JSON file and reload. Then describe, without writing code, which hook you would need to know *where* a player respawned (for example at a sleeping bag) if you wanted a different message for that case. (Beginner.)
2. **Log respawns.** Add a counter of respawns and print it in `Unload`. Keep `OnPlayerRespawned` cheap. (Beginner.)
3. **Grace for admins only.** Add a permission `respawngrace.use` and give the grace only to players who hold it. Decide where the check belongs so the damage hook stays cheap. (Intermediate.)
4. **End on attack.** Describe how you would end a player's grace when they attack someone, which hook you would subscribe, why that hook is expensive, and a cheaper alternative. (Advanced.)
5. **Observe the spawn hook.** On a private server, add the `OnPlayerRespawn` fragment to a copy of the plugin and watch the console. Write down, for several respawn types, whether the line appears, and keep the result as notes: what you learn is not covered by the course's sources. (Advanced.)

## Exercise solutions

<details>
<summary>Solution 1</summary>

Open `oxide/config/RespawnGrace.json`, edit the `Message text` value, save and run `oxide.reload RespawnGrace`. For the second part: `OnPlayerRespawn` has a second documented form, `(BasePlayer player, SleepingBag sleepingBag2)`, called when respawning at a bag. A plugin that declares it can tell the bag case apart from the general case. The exact flow between the two forms is not confirmed, so you would test both on a private server.

</details>


<details>
<summary>Solution 2</summary>

Add `private int _respawnCount;` and `_respawnCount++;` inside `OnPlayerRespawned`, then in `Unload` add `Puts("Respawns seen: " + _respawnCount);`. An integer increment is as cheap as an operation gets, so it does not affect performance.

</details>


<details>
<summary>Solution 3</summary>

Register the permission in `Init` (`permission.RegisterPermission("respawngrace.use", this);`) and check it in `OnPlayerRespawned`, not in the damage hook:

*Fragment, not a complete file:*

```csharp
if (!permission.UserHasPermission(player.UserIDString, "respawngrace.use"))
{
    return;
}
```

A player without the permission never gets an entry, so the damage hook finds no entry and returns `null` straight away. The permission lookup runs once per respawn, which is rare, rather than once per hit, which is very frequent.

</details>


<details>
<summary>Solution 4</summary>

You would subscribe `OnPlayerAttack(BasePlayer attacker, HitInfo info)`; a non-null return cancels the attack, so return `null` and just remove the attacker's dictionary entry. This hook is marked hot because it runs on every attack, so the method must return immediately when `_graceUntil.Count == 0`. A cheaper alternative is to keep the grace very short, or to check the attacker only inside `OnEntityTakeDamage` after you already know a protected player was hit. Whether `HitInfo` exposes the attacker as a convenient member must be confirmed in your IDE.

</details>


<details>
<summary>Solution 5</summary>

There is no single correct answer. A good note lists the respawn type (new character, respawn at a bag, respawn at a random spot), whether the console line appeared, and whether two lines appeared. Record the framework and server build, because hook behaviour can change with updates.

</details>


## Knowledge check

**Question:** Which hook can replace where a player spawns?

- `OnPlayerRespawned`, by returning a position
- `OnPlayerRespawn`, by returning a spawn point or sleeping bag of the matching type
- `OnPlayerConnected`, by returning true
- `OnEntityTakeDamage`, by returning null

<details>
<summary>Show the answer</summary>

**Answer:** `OnPlayerRespawn`, by returning a spawn point or sleeping bag of the matching type

`OnPlayerRespawn` runs before the player appears and honours a returned replacement of the right type. `OnPlayerRespawned` only notifies.

</details>


**Question:** What does returning a non-null value from `OnEntityTakeDamage` do?

- It doubles the damage
- It blocks the damage
- It tells the game the plugin crashed
- It does nothing unless the value is `true`

<details>
<summary>Show the answer</summary>

**Answer:** It blocks the damage

The Facepunch wiki and Oxide data say a non-null return blocks the damage and `null` lets it proceed.

</details>


**Question:** Why does the example clamp the grace period to at most 60 seconds in code?

- Because chat messages cannot be longer
- Because dictionaries hold only 60 entries
- So a mistaken or malicious configuration value cannot create near-permanent invulnerability
- Because the game ignores larger numbers

<details>
<summary>Show the answer</summary>

**Answer:** So a mistaken or malicious configuration value cannot create near-permanent invulnerability

Configuration is edited by people. A cap in code is a safety net against a typo or an abusive value.

</details>


**Question:** Why does the damage hook return `null` first when the dictionary is empty?

- The hook runs for every hit, so the common case must cost almost nothing
- An empty dictionary raises an error otherwise
- It is required by Oxide
- It makes the plugin load faster

<details>
<summary>Show the answer</summary>

**Answer:** The hook runs for every hit, so the common case must cost almost nothing

`OnEntityTakeDamage` is hot (every hit), so early exits keep the server smooth.

</details>


## Further reading

- [Oxide hook index](https://docs.oxidemod.com/hooks/index): where `OnPlayerRespawn`, `OnPlayerRespawned` and `OnEntityTakeDamage` are documented.
- [Oxide hook: OnEntityTakeDamage](https://docs.oxidemod.com/hooks/entity/OnEntityTakeDamage): the documented parameter forms and the rule that a non-null return overrides default handling.
- [Facepunch wiki: Hooks](https://wiki.facepunch.com/rust/Hooks): the official short explanation, with the damage hook as its only example.
- [Oxide hook: OnPlayerConnected](https://docs.oxidemod.com/hooks/player/OnPlayerConnected): a notification hook to compare with respawn.
- [Carbon hook reference](https://carbonmod.gg/references/hooks/): check hook availability on Carbon before assuming parity.


---

← [L068 Crafting adjustments](Academy-L068-Crafting-adjustments) | [L070 Entity ownership and building restrictions](Academy-L070-Entity-ownership-and-building-restrictions) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
