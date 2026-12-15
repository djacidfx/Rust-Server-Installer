[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L071 PvE protection

| | |
| --- | --- |
| Module | 8 · Gameplay modifications |
| Level | Advanced |
| Time | About 50 minutes |
| Framework | Oxide |

**What you will learn**

- Explain what PvE and PvP mean and why cancelling damage changes game balance
- Write an OnEntityTakeDamage hook that is configurable, switchable by an authorised administrator and cheap on the hot path
- Return the right value to block damage and null to let it through, and explain how conflicts between plugins arise
- Identify the unverified game members involved and describe how to confirm them in an IDE

**Before you start**

- [L040 Damage and combat events](Academy-L040-Damage-and-combat-events)
- [L044 Hook return values and plugin conflicts](Academy-L044-Hook-return-values-and-plugin-conflicts)
- [L045 Permission registration](Academy-L045-Permission-registration)
- [L056 Reading and saving settings](Academy-L056-Reading-and-saving-settings)
- [L069 Spawn and respawn behavior](Academy-L069-Spawn-and-respawn-behavior)


## In plain English

Rust has two broad styles of play. **PvP** (player versus player) means players can hurt and kill each other. **PvE** (player versus environment) means the danger comes from the world (animals, non-player characters, hunger and cold) and players cannot hurt each other. Many servers want a PvE or mixed experience, so they use a plugin that cancels damage between players.

In Rust plugins the place to do this is a hook called `OnEntityTakeDamage`. The game calls it every time something that can take damage is about to be hurt. The hook receives the thing being hurt and a `HitInfo`, which is an object describing the hit (who or what caused it, what kind of damage, how much). If your plugin returns a non-null value, the damage is cancelled. If it returns `null`, the game carries on as usual.

That sounds simple, and it is. The care is in three other areas, and this lesson spends most of its time on them:

1. **Balance.** Cancelling damage changes how the game plays. Players who assumed they could fight, raid or defend will find they cannot. A PvE rule is a *policy* decision, so it must be configurable and visible. It must be possible to switch it off without deleting the plugin, and players should be told it exists.
2. **Cost.** `OnEntityTakeDamage` is one of the busiest hooks in the game. It runs for every hit on every damageable thing in the world. A slow method here slows the whole server. The rule must be cheap.
3. **Scope.** "No player-versus-player damage" is not the same as "invulnerable". Fall damage, animals, non-player characters and starvation should still work if you want a survival game.

The example plugin, PveShield, blocks damage from one real player to another, can be turned on and off from the configuration or by an administrator command, lets event staff with a permission hit other players, and tells blocked attackers why (with a throttle so it cannot spam). It is the basis of project [PveShield](Academy-P21-PvE-protection).

## Compatibility and framework notes

This lesson targets Oxide-style plugins (block namespace `Oxide.Plugins`, base class `RustPlugin`). Carbon loads Oxide-style source plugins, so the same file is expected to load there. Nothing has been compiled or run; the example is source-reviewed only.

The hook `OnEntityTakeDamage` is the one hook shown in the Facepunch wiki's own hooks page, with the example signature `object OnEntityTakeDamage(BaseCombatEntity hitEntity, HitInfo info)`; returning `null` allows damage and `false` blocks it. The Oxide documentation lists a separate form whose first parameter is a `BasePlayer`, used when the target is a player. This lesson uses the player form.

Carbon notes: the configuration folder is `carbon/configs`, reload is `c.reload PveShield`, and the Carbon hook reference is at the address in Further reading. The Oxide docs do not mark any hook as having a Carbon equivalent, so treat Carbon support for this hook as unverified until you have checked it.

> **Unverified:** Game members such as `HitInfo`, `BasePlayer.IsConnected` and the way to get the attacking player out of a `HitInfo` (the example uses `info.InitiatorPlayer`) come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

> **Unverified:** Whether non-player characters (scientists, for example) are instances of `BasePlayer` in the current game build was not confirmed. The Oxide hook data says the player form of the hook skips non-player characters as *targets*, but says nothing about them as *attackers*. The example treats an attacker without a network connection as not a real player, which is the course's inference; confirm it on a private server before relying on it.

## Step by step

1. **Create the file** named exactly `PveShield.cs` and paste the complete example from the next section.
2. **Copy it into the plugins folder** with the commands after this list. On Carbon use `carbon/plugins`.
3. **Check the console** for the loaded message and any compiler error.
4. **Open the configuration** `oxide/config/PveShield.json` (Carbon: `carbon/configs`) and read the three settings.
5. **Test on a private server with two accounts.** Hit the second player with a melee weapon. You should expect no damage and a chat line to the attacker.
6. **Grant yourself the admin permission** from the server console: `oxide.grant user <steamid> pveshield.admin` (Carbon: `c.grant user <steamid> pveshield.admin`).
7. **Turn the rule off** by typing `/pve` in chat as that player. The command toggles the rule. Hit again; damage should now apply.
8. **Test the bypass** by granting `pveshield.bypass` to the attacker, then reload and try again.
9. **Check other damage:** confirm that animals and falling still hurt a player, since the rule should only affect other players.

On Windows (PowerShell), from the folder that holds the file:

```powershell
Copy-Item .\PveShield.cs "C:\rustserver\oxide\plugins\PveShield.cs"
```

On Ubuntu (bash):

```bash
cp ./PveShield.cs ~/rustserver/oxide/plugins/PveShield.cs
```

## Complete example

An original example for Oxide (and in principle Carbon). Source-reviewed only: not compiled, not executed, not runtime-qualified.

**PveShield.cs** (complete file)

```csharp
using System;
using System.Collections.Generic;
using Newtonsoft.Json;

namespace Oxide.Plugins
{
    [Info("PveShield", "WildCat Studio", "1.0.0")]
    [Description("Blocks player-versus-player damage with a switch, a bypass permission and a throttled notice.")]
    public class PveShield : RustPlugin
    {
        private const string PermAdmin = "pveshield.admin";
        private const string PermBypass = "pveshield.bypass";

        private PluginConfig _config;
        private bool _enabled;
        private readonly Dictionary<ulong, DateTime> _lastNotice = new Dictionary<ulong, DateTime>();

        private class PluginConfig
        {
            [JsonProperty("Block damage between players")]
            public bool Enabled = true;

            [JsonProperty("Tell the attacker why the hit did nothing")]
            public bool ShowNotice = true;

            [JsonProperty("Seconds between notices to the same attacker")]
            public int NoticeSeconds = 10;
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
            permission.RegisterPermission(PermAdmin, this);
            permission.RegisterPermission(PermBypass, this);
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

            if (_config.NoticeSeconds < 1)
            {
                _config.NoticeSeconds = 1;
            }

            _enabled = _config.Enabled;
        }

        private void Unload()
        {
            _lastNotice.Clear();
        }

        // Called for damage to a player. Non-null blocks it, null lets it through.
        private object OnEntityTakeDamage(BasePlayer victim, HitInfo info)
        {
            // Cheapest test first: is the rule even on?
            if (!_enabled)
            {
                return null;
            }

            if (victim == null || info == null)
            {
                return null;
            }

            BasePlayer attacker = info.InitiatorPlayer;

            // Not caused by a player (animals, falling, cold): never our business.
            if (attacker == null || attacker == victim)
            {
                return null;
            }

            // Only real, connected players count as PvP attackers.
            if (!attacker.IsConnected)
            {
                return null;
            }

            // The permission lookup happens only for hits we would block.
            if (permission.UserHasPermission(attacker.UserIDString, PermBypass))
            {
                return null;
            }

            Notify(attacker);
            return false;
        }

        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            if (player != null)
            {
                _lastNotice.Remove(player.userID);
            }
        }

        [ChatCommand("pve")]
        private void CmdPve(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, PermAdmin))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            _enabled = !_enabled;
            _config.Enabled = _enabled;
            SaveConfig();
            player.ChatMessage("PvE protection is now " + (_enabled ? "ON" : "OFF") + ".");
            Puts("PvE protection set to " + _enabled + " by " + player.displayName + ".");
        }

        private void Notify(BasePlayer attacker)
        {
            if (!_config.ShowNotice)
            {
                return;
            }

            DateTime last;
            DateTime now = DateTime.UtcNow;
            if (_lastNotice.TryGetValue(attacker.userID, out last) && (now - last).TotalSeconds < _config.NoticeSeconds)
            {
                return;
            }

            _lastNotice[attacker.userID] = now;
            attacker.ChatMessage("This server blocks damage between players.");
        }
    }
}
```

## How the code works

**Constants and fields.** Two `const` strings name the permissions. `_enabled` is a plain `bool` (true or false value) that mirrors the setting in the configuration. We keep a separate field because the hook reads it on every hit: reading a field on the plugin object is cheaper than reaching into another object each time. `_lastNotice` remembers when each attacker last saw the message.

**Configuration.** `PluginConfig` has three settings: the master switch, whether to show a notice, and the pause between notices. As in earlier lessons, `Loaded` tries to read the file and falls back to defaults on a malformed file, then clamps the notice interval to at least one second and copies the switch into `_enabled`.

**`Init`.** Registers the two permissions. `pveshield.admin` may toggle the rule, `pveshield.bypass` lets a holder damage other players (useful for staff-run events).

**`OnEntityTakeDamage`.** Read it as a list of exits, ordered from cheapest to most expensive:

1. If the rule is off, return `null` at once. When an administrator disables the rule the hook costs almost nothing.
2. If the victim or the hit information is missing, return `null`. Never assume the objects exist.
3. Find the attacker with `info.InitiatorPlayer`. If there is no attacking player (damage from an animal, a fall, the cold) or the player hurt themselves, return `null`. Most hits in a PvE game end here.
4. If the attacker is not connected, treat it as a non-player and return `null`.
5. Only now do we look up the permission, because this is the only case where it could change the answer.
6. Notify (throttled) and return `false`, which blocks the damage.

**Why `false`?** The Facepunch wiki example returns `false` to block damage. Any non-null value blocks it. What matters is that every path that does not want to block returns `null`.

**`OnPlayerDisconnected`.** Cleans the notice table.

**`/pve` command.** Checks the admin permission first, then flips the switch, writes the configuration so the choice survives a reload, tells the administrator, and logs who did it. Logging the change gives you an audit trail of a policy decision.

**`Notify`.** Sends one chat line to the attacker, at most once per configured interval. Without the throttle, someone swinging a weapon ten times a second would receive ten messages a second.

## Expected behavior

If the plugin loads you should see a loaded message and a configuration file with the rule on. When one player hits another, you should expect the hit to do no damage and the attacker to see a single chat line, then none for ten seconds. Animals, falls and other non-player damage should behave as before. A player holding `pveshield.bypass` should be able to damage others.

When an administrator types `/pve`, you should see a chat reply saying ON or OFF and a console line with the change. A player without the permission should see a refusal. After a reload, the setting should be the one last saved in the configuration.

Because a player target still gets a damage indicator unless the hook returns non-null, and we do return non-null, the game is expected to show no hit effect to the victim for blocked hits; how the attacker's client displays a blocked hit was not confirmed.

## Common mistakes

- **Returning `true` to "allow".** A non-null value blocks the damage; `true` blocks it as well. To allow, return `null`.
- **Blocking everything.** A method such as `return false;` with no conditions makes every player immortal to all damage the hook sees, including animals. Keep the conditions.
- **Declaring the wrong overload.** The player form (`BasePlayer victim, HitInfo info`) and the non-player form (`BaseCombatEntity entity, HitInfo hitInfo`) are separate. Which one receives which target matters for performance and meaning. If you declare both, make sure they do not contradict each other.
- **Not handling missing objects.** Calling `info.InitiatorPlayer` when `info` is missing throws an error on every hit.
- **Doing the permission lookup first.** It would run for every hit of every kind.
- **Forgetting about other plugins.** If two plugins return different non-null values for the same hit, Oxide logs a conflict warning. If the values are equal (both `false`), there is no warning.
- **Not telling players.** An invisible rule feels like a bug. Show a notice, put the rule in your server description and rules.
- **Editing the JSON and expecting instant effect.** Reload after editing, or use `/pve`.

## Troubleshooting

| Symptom | Likely cause | What to do |
| --- | --- | --- |
| Players still take damage from each other | Rule off, attacker holds bypass, another plugin or the hit is not covered by this hook | Check `/pve`, check permissions with `oxide.show`, add a temporary `Puts` line at each exit of the hook. |
| Nobody takes any damage | Conditions removed or `attacker` check wrong | Compare with the example; every path except the block must return `null`. |
| Console warning "conflict between the following plugins" | Another plugin also answers this hook with a different value | Align the return values or choose which plugin should handle damage. |
| Compile error on `InitiatorPlayer` or `IsConnected` | Game update renamed a member | Look the member up in your IDE (F12 on `HitInfo`) and change the code. |
| Non-player characters cannot hurt players | They are being treated as players | Confirm how to tell a real player from a non-player character; the connection test is the course's inference. |
| Notice appears every hit | `NoticeSeconds` is too small or the throttle is bypassed | Set a larger value and reload. |

## Security considerations

**The naive version.** The shortest PvE plugin is this:

*Fragment, not a complete file:*

```csharp
private object OnEntityTakeDamage(BasePlayer victim, HitInfo info)
{
    Puts("Damage to " + victim.displayName + " from " + info.Initiator);
    foreach (BasePlayer p in BasePlayer.activePlayerList)
    {
        if (p.displayName == victim.displayName && p.IsAdmin)
        {
            return null;
        }
    }

    return false;
}

[ChatCommand("pve")]
private void CmdPve(BasePlayer player, string command, string[] args)
{
    _enabled = !_enabled;
}
```

**Why it is unsafe.** Several different weaknesses are packed in here. The method returns `false` for almost every hit, so players cannot be hurt by animals or falls either: that silently changes the whole game. It logs on every hit, which floods the console and slows the main thread. It loops over every connected player for every hit. It compares display names, which a player can change to match an administrator's (a name is not an identity; the numeric id is). And the `/pve` command has no permission check at all, so *any* player can switch the server's damage rules. Finally, nothing is saved, so the choice is lost on reload.

**The safer version** is the complete example: damage that does not come from another real player is never touched; there is no logging per hit; there is no loop; identification is by numeric id and by permission; the toggle command requires `pveshield.admin`; changes are saved and logged with the administrator's name.

Further points:

- **Make the policy visible and reversible.** A configuration switch and an admin command let you correct a mistake quickly.
- **Do not let the bypass leak.** Grant `pveshield.bypass` to a small group, not to `default`, and revoke it after the event.
- **Treat everything in `HitInfo` as data about a hit, not as proof of identity.** Use the player's numeric id for lookups.
- **Do not use the plugin as a cheat or an anti-cheat evasion.** This course teaches server rules, not ways to avoid detection.

## Performance considerations

`OnEntityTakeDamage` is rated hot in the Oxide hook data: it runs for every hit on anything that takes damage, which on a busy server can be many times per second. Practical rules for this hook:

- **Subscribe only if you need it.** Oxide calls hooks only for plugins that implement them. A plugin that does not declare `OnEntityTakeDamage` adds no cost here.
- **Order the tests by cost.** A bool field first, then null checks, then the attacker, and only then a permission lookup. The example exits before the permission lookup for almost every hit in a PvE game.
- **No logging, no string building, no LINQ, no searching lists** on the normal path. The only strings are built on the blocked path, and the notice is throttled.
- **No file work, no web requests.** Hooks run on the main thread, which is also the game simulation thread.
- **Keep per-player tables small and clean them.** `_lastNotice` is cleared on disconnect and unload.
- **Choose the right hook.** `OnPlayerAttack` is also hot; a non-null return cancels the attack processing, but it is called for attacks in general, not only attacks on players (this is inferred from where the hook is injected). For a simple "players cannot hurt players" rule, the player form of `OnEntityTakeDamage` only runs when a player is the target, so it is the narrower choice.
- **Modifying instead of cancelling.** The Oxide documentation says you may change the hit information instead of blocking, including reducing damage to zero. If you return `null` after zeroing the damage, a player target still receives a damage indicator; returning non-null avoids that. The members for changing a hit were not confirmed, so this course does not use them.

## Practice exercises

1. **Switch off from the file.** Set `Block damage between players` to `false`, reload, and confirm that damage applies. Then set it to `true` again. (Beginner.)
2. **Custom notice.** Add a configuration setting for the notice text and use it in `Notify`. Remember the default must be written to the file. (Beginner.)
3. **Log the toggle for the audit.** Change the toggle command so that it also records the time. Where should the record go so a restart does not lose it, and why not inside the damage hook? (Intermediate.)
4. **Zone rule.** Design (on paper) a rule that blocks player damage only in a safe zone. List which values you need (a position, a radius), where in the hook they would be tested, and why the check must come after the cheap exits. (Advanced.)
5. **Cache the bypass.** Describe a cache of players who hold `pveshield.bypass`, how you would fill it, and which hooks (from the permission category, such as `OnUserPermissionGranted` and `OnUserPermissionRevoked`) you would use to keep it current. Explain the risk of a stale cache. (Advanced.)

## Exercise solutions

<details>
<summary>Solution 1</summary>

Edit `oxide/config/PveShield.json`, set the first value to `false`, save, and run `oxide.reload PveShield` (Carbon: `c.reload PveShield`). `Loaded` copies the value into `_enabled`, so the hook returns `null` at the first test and damage applies. Set it back to `true` and reload to restore the rule.

</details>


<details>
<summary>Solution 2</summary>

Add `[JsonProperty("Notice text")] public string NoticeText = "This server blocks damage between players.";` to `PluginConfig`, and use `attacker.ChatMessage(_config.NoticeText);` in `Notify`. Delete the old configuration file or edit it, then reload; otherwise the old file will not contain the new key and the field keeps its default in memory (the file is only rewritten when the plugin saves).

</details>


<details>
<summary>Solution 3</summary>

Keep the audit record outside the hook. The `/pve` command already runs rarely, so adding a line to the console log is fine there. For a durable record write to a data file or the server log from the command handler, never from `OnEntityTakeDamage`, because the damage hook runs for every hit and file work on the main thread would slow the game. Use `DateTime.UtcNow` for the timestamp so it does not depend on the server's local time zone.

</details>


<details>
<summary>Solution 4</summary>

You would need the zone's centre (a position), a radius (a number), and the victim's position (a game member you must confirm in your IDE). After the early exits (rule off, no attacker, bypass) compute the squared distance to the centre and compare it with the squared radius; squared distances avoid a square root. The check must come after the cheap exits so the work is done only for hits that are candidates for blocking.

</details>


<details>
<summary>Solution 5</summary>

A `HashSet<string>` of ids is kept in step through `OnUserPermissionGranted(string playerId, string permission)` and a matching revoke hook, adding or removing the id when the permission name matches. **UNVERIFIED:** this course confirmed the granted hook but not the revoked hook's name or the permission-library call that lists current holders, so look both up in the hook index and in your IDE before using them. Group changes also matter (a player may hold the permission through a group), which the user hooks do not report; so the cache can become stale. A stale cache could let a former event admin keep hitting people, or block a new one. For that reason the example uses the permission system directly, only for blocked hits.

</details>


## Knowledge check

**Question:** What does `OnEntityTakeDamage` do when your plugin returns `null`?

- It cancels the damage
- It lets the game handle the damage as usual
- It doubles the damage
- It crashes the plugin

<details>
<summary>Show the answer</summary>

**Answer:** It lets the game handle the damage as usual

Per the Facepunch wiki and Oxide data, `null` allows the damage and a non-null value blocks it.

</details>


**Question:** Why does the example check the permission last?

- Permissions only work at the end of a method
- The permission lookup is the most expensive step, and the hook runs for every hit, so it is done only for hits that would otherwise be blocked
- The permission system is not available earlier
- Oxide requires permission checks to be the last line

<details>
<summary>Show the answer</summary>

**Answer:** The permission lookup is the most expensive step, and the hook runs for every hit, so it is done only for hits that would otherwise be blocked

Early exits keep the hot path cheap. Most hits end before the lookup.

</details>


**Question:** What is the main risk of a PvE plugin from the server owner's point of view?

- It makes the console louder
- It changes game balance, so players must be told and the rule must be switchable
- It deletes the map
- It requires a restart every hour

<details>
<summary>Show the answer</summary>

**Answer:** It changes game balance, so players must be told and the rule must be switchable

Cancelling damage is a policy decision that affects how players play. Making it configurable and visible lets you adjust it.

</details>


**Question:** Which of these is a sign that the plugin trusts the wrong thing?

- Identifying an attacker by numeric id
- Requiring a permission for `/pve`
- Treating a player's display name as proof they are an administrator
- Throttling a chat message

<details>
<summary>Show the answer</summary>

**Answer:** Treating a player's display name as proof they are an administrator

Display names can be changed or copied. Permissions and numeric ids identify players reliably.

</details>


## Further reading

- [Oxide hook: OnEntityTakeDamage](https://docs.oxidemod.com/hooks/entity/OnEntityTakeDamage): the documented parameter forms and the return rule.
- [Facepunch wiki: Hooks](https://wiki.facepunch.com/rust/Hooks): the official page whose only example is blocking damage by returning `false`.
- [Oxide hook index](https://docs.oxidemod.com/hooks/index): find `OnPlayerAttack`, `OnPlayerWound` and the permission hooks.
- [Oxide plugin guidelines](https://docs.oxidemod.com/guides/developers/plugin-guidelines): the guideline asking plugins to minimise expensive operations.
- [Oxide permissions guide](https://docs.oxidemod.com/guides/developers/permissions): registering and checking permissions.


---

← [L070 Entity ownership and building restrictions](Academy-L070-Entity-ownership-and-building-restrictions) | [L072 Configurable reward systems](Academy-L072-Configurable-reward-systems) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
