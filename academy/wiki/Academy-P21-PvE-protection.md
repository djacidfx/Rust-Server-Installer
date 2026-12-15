[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# P21 PvE protection

Level: Advanced · Framework: Oxide RustPlugin (Carbon runs Oxide-style plugins; not verified by this project)


## Overview

PveShield turns a server into a player-versus-environment (PvE) server by cancelling damage that one player deals to another. It uses the `OnEntityTakeDamage` hook, which Oxide documents with the signature `object OnEntityTakeDamage(BaseCombatEntity entity, HitInfo hitInfo)`. Returning a non-null value blocks the damage; returning `null` lets everything continue.

Because this hook runs for every hit in the world, the plugin is written so that most hits leave after one or two cheap checks.

## Features

- Master switch in the config and an in-game `/pveshield on|off|status` command.
- Optional protection of sleeping players.
- Raid exception: a setting that lets explosion damage through.
- Admin exception: holders of `pveshield.admin` can damage players (for events or moderation).
- Self-damage setting, so a player is not blocked from hurting themselves with their own explosives.
- A rate-limited chat notice that tells the attacker why nothing happened.
- Damage from animals, hunger, falls and other non-player sources is never touched.

## Commands

| Command | Who can use it | What it does |
| --- | --- | --- |
| `/pveshield` or `/pveshield status` | Players with `pveshield.admin` | Shows whether the shield is on and the main exceptions. |
| `/pveshield on` | Players with `pveshield.admin` | Turns the shield on and saves the config. |
| `/pveshield off` | Players with `pveshield.admin` | Turns the shield off and saves the config. |

## Permissions

| Permission | Purpose |
| --- | --- |
| `pveshield.admin` | Use `/pveshield`, and (if the config allows it) deal damage to players while the shield is on. Treat it as a staff permission. |

## Configuration

The file `oxide/config/PveShield.json` (Carbon: `carbon/configs/PveShield.json`) is created on first load.

| Setting | Meaning |
| --- | --- |
| `Shield enabled` | Master switch. When false the hook returns immediately. |
| `Protect sleeping players` | When false, sleeping players can be damaged. |
| `Allow explosion damage to players (raid exception)` | When true, damage that includes explosion damage is not blocked. |
| `Allow damage from players with the admin permission` | When true, `pveshield.admin` holders bypass the shield. |
| `Allow self damage` | When true, a player can damage themselves. |
| `Seconds between protected notices (0 = never)` | Minimum gap between chat notices to the same attacker (0 to 600). |

Default file:

**PveShield.config.json** (complete file)

```json
{
  "Shield enabled": true,
  "Protect sleeping players": true,
  "Allow explosion damage to players (raid exception)": false,
  "Allow damage from players with the admin permission": true,
  "Allow self damage": true,
  "Seconds between protected notices (0 = never)": 5
}
```

## Dependencies

None.

## Installation

1. Copy `PveShield.cs` into the plugin folder (plugins hot-load; no restart is needed).
   - Oxide, Windows: `<server>\oxide\plugins\`
   - Oxide, Ubuntu: `<server>/oxide/plugins/`
   - Carbon, Windows: `<server>\carbon\plugins\`
   - Carbon, Ubuntu: `<server>/carbon/plugins/`
2. Before relying on it, read the two methods in the section "Game-member helpers" and confirm the member names in your IDE (see Qualification status). If the server reports a compile error there, fix only those methods.
3. Grant the staff permission. Oxide: `oxide.grant group admin pveshield.admin`. Carbon: `c.grant group admin pveshield.admin`.
4. Reload after code or config edits: Oxide `oxide.reload PveShield`, Carbon `c.reload PveShield`.

## Customization

- Turn on the raid exception to allow explosives while still blocking bullets and melee.
- Turn off `Protect sleeping players` if you want offline raiding of players but not of bases.
- Set the notice interval to 0 to silence the chat message.
- Extend `OnEntityTakeDamage` with extra rules (for example a time window) but keep the cheap checks first and the permission lookup last.
- Add buildings or vehicles by checking the entity type after the player check (needs confirmed game types; not included).

## Expected behavior

If the plugin loads and the shield is enabled, a player who hits another player should deal no damage and, at most once per notice interval, see "This player is protected...". Fall damage, animals and starvation should still hurt. With the raid exception on, explosions should still hurt players. A player holding `pveshield.admin` should be able to damage players while the admin exception is on.

## Known limitations

- Gameplay impact: this removes all player-versus-player combat, including duels, events and consensual fights. Any other plugin that relies on damage (arena, duel, boss or kill-reward plugins) will not see damage while PveShield is active.
- Only the player entity type is protected. Bases, vehicles and deployables are not covered, so a griefer can still destroy a player's base unless you add rules or another plugin.
- Damage that has no player attacker (for example a trap or a fire started by a player) may count as environmental and pass through. How the game attributes such damage is not covered by the Oxide or Carbon documentation, so it has not been checked.
- The hook is a hot path; other plugins that also return values from it can conflict (see [Hook return values and plugin conflicts](Academy-L044-Hook-return-values-and-plugin-conflicts)). The last non-null return wins.
- Config changes made by editing the file need `oxide.reload PveShield` to apply.

## Qualification status

Source-reviewed only. Not compiled. Not executed on a Rust server. Oxide status: source-level compatible in intent, not run. Carbon status: not run.

Unverified assumptions that matter here:

- `HitInfo.InitiatorPlayer` (attacker) and `HitInfo.damageTypes.Has(Rust.DamageType.Explosion)` are not confirmed by the Oxide or Carbon documentation. They are isolated in `AttackerOf` and `IsExplosion`; confirm the names in your IDE.
- `player.ChatMessage(...)` is not confirmed by the Oxide or Carbon documentation.
- `IsSleeping()` and `IsConnected` come from the game assemblies.
- The `OnEntityTakeDamage` signature and the "non-null blocks damage" rule are from Oxide's hook documentation; Carbon behaviour for this hook is not verified here.
- Whether the game still shows a damage indicator to the victim when the hook returns non-null is documented as depending on the return value; behaviour was not observed.

> **Unverified:** Game members such as `BasePlayer` and `HitInfo` members come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.


## Source files

### PveShield.config.example.json

```json
{
  "Shield enabled": true,
  "Protect sleeping players": true,
  "Allow explosion damage to players (raid exception)": false,
  "Allow damage from players with the admin permission": true,
  "Allow self damage": true,
  "Seconds between protected notices (0 = never)": 5
}
```

### PveShield.cs

```csharp
// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
// PveShield - configurable protection from player-versus-player damage.
// Framework: Oxide RustPlugin style (Carbon loads Oxide-style plugins; not verified by this project).
// Status: source-reviewed only. Not compiled, not executed on a Rust server.
// WildCat Studio is unofficial and is not affiliated with Facepunch, Oxide or Carbon.
using System;
using System.Collections.Generic;
using Newtonsoft.Json;
using UnityEngine;

namespace Oxide.Plugins
{
    [Info("PveShield", "WildCat Studio", "1.0.0")]
    [Description("Blocks damage that one player deals to another, with admin and explosion exceptions.")]
    public class PveShield : RustPlugin
    {
        #region Constants and state

        // Players with this permission may damage other players (for admin tools or events).
        private const string PermAdmin = "pveshield.admin";

        private ConfigData _config;

        // Attacker id -> time the last "protected" notice was shown (limits chat spam).
        private readonly Dictionary<ulong, float> _lastNotice = new Dictionary<ulong, float>();

        #endregion

        #region Configuration

        private class ConfigData
        {
            // CUSTOMIZE: master switch. Can also be flipped in game with /pveshield on|off.
            [JsonProperty("Shield enabled")]
            public bool Enabled = true;

            // CUSTOMIZE: protect players who are logged out and lying asleep.
            [JsonProperty("Protect sleeping players")]
            public bool ProtectSleepers = true;

            // CUSTOMIZE: raid exception. When true, explosion damage is NOT blocked.
            [JsonProperty("Allow explosion damage to players (raid exception)")]
            public bool AllowExplosions = false;

            // CUSTOMIZE: when true, holders of pveshield.admin can damage players.
            [JsonProperty("Allow damage from players with the admin permission")]
            public bool AllowAdminDamage = true;

            // CUSTOMIZE: when true, a player can still hurt themselves (their own explosives).
            [JsonProperty("Allow self damage")]
            public bool AllowSelfDamage = true;

            // CUSTOMIZE: tell the attacker why nothing happened (0 turns the notice off).
            [JsonProperty("Seconds between protected notices (0 = never)")]
            public int NoticeSeconds = 5;
        }

        protected override void LoadDefaultConfig()
        {
            _config = new ConfigData();
        }

        protected override void SaveConfig()
        {
            Config.WriteObject(_config, true);
        }

        private void LoadSettings()
        {
            bool parsed = true;
            try
            {
                _config = Config.ReadObject<ConfigData>();
            }
            catch (Exception ex)
            {
                parsed = false;
                _config = null;
                PrintWarning("Could not read the config file: " + ex.GetType().Name);
                PrintWarning("To fix it: check the plugin configuration file with a JSON validator (look for a missing comma, quote or bracket), then reload the plugin.");
            }
            if (_config == null)
            {
                _config = new ConfigData();
                parsed = false;
            }
            _config.NoticeSeconds = Mathf.Clamp(_config.NoticeSeconds, 0, 600);
            if (parsed) SaveConfig(); // do not overwrite a file we could not read
        }

        #endregion

        #region Localization

        protected override void LoadDefaultMessages()
        {
            lang.RegisterMessages(new Dictionary<string, string>
            {
                ["Protected"] = "This player is protected from player damage on this server.",
                ["NoPermission"] = "You do not have permission to use this command.",
                ["Status"] = "PveShield is {0}. Sleepers protected: {1}. Explosions allowed: {2}.",
                ["On"] = "enabled",
                ["Off"] = "disabled",
                ["Yes"] = "yes",
                ["No"] = "no",
                ["Usage"] = "Usage: /pveshield [on|off|status]"
            }, this, "en");
        }

        private string Msg(BasePlayer player, string key, params object[] args)
        {
            string text = lang.GetMessage(key, this, player != null ? player.UserIDString : null);
            return args != null && args.Length > 0 ? string.Format(text, args) : text;
        }

        #endregion

        #region Lifecycle

        private void Init()
        {
            permission.RegisterPermission(PermAdmin, this);
        }

        private void Loaded()
        {
            LoadSettings();
        }

        private void Unload()
        {
            _lastNotice.Clear();
        }

        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            if (player != null) _lastNotice.Remove(player.userID);
        }

        #endregion

        #region Hooks

        // Hook signature (documented for Oxide): object OnEntityTakeDamage(BaseCombatEntity entity, HitInfo hitInfo)
        // Returning non-null blocks the damage (the Facepunch wiki example returns false).
        // Returning null lets other plugins and the game continue as normal.
        // This hook runs for EVERY hit in the world, so the checks are ordered cheapest first and
        // the function leaves as early as it can.
        private object OnEntityTakeDamage(BaseCombatEntity entity, HitInfo info)
        {
            // 1. Cheapest checks: configuration and type.
            if (_config == null || !_config.Enabled) return null;
            BasePlayer victim = entity as BasePlayer;
            if (victim == null) return null;           // animals, buildings, vehicles: not our business
            if (info == null) return null;

            // 2. Is the damage from another player? (Falls, hunger, animals have no player attacker.)
            BasePlayer attacker = AttackerOf(info);
            if (attacker == null) return null;

            // 3. Configuration exceptions that need no permission lookup.
            if (attacker.userID == victim.userID) return _config.AllowSelfDamage ? null : Block(attacker);
            if (!_config.ProtectSleepers && victim.IsSleeping()) return null;
            if (_config.AllowExplosions && IsExplosion(info)) return null;

            // 4. The permission lookup is last because it is the most expensive check.
            if (_config.AllowAdminDamage && permission.UserHasPermission(attacker.UserIDString, PermAdmin)) return null;

            return Block(attacker);
        }

        // Returns false (non-null) to block the damage and optionally tells the attacker.
        private object Block(BasePlayer attacker)
        {
            if (_config.NoticeSeconds > 0 && attacker.IsConnected)
            {
                float now = Time.realtimeSinceStartup;
                float last;
                if (!_lastNotice.TryGetValue(attacker.userID, out last) || now - last >= _config.NoticeSeconds)
                {
                    _lastNotice[attacker.userID] = now;
                    attacker.ChatMessage(Msg(attacker, "Protected"));
                }
            }
            return false;
        }

        #endregion

        #region Game-member helpers (confirm these in your IDE)

        // UNVERIFIED: HitInfo.InitiatorPlayer is a commonly used member that gives the player who
        // caused the damage (or null). It is not confirmed by the Oxide or Carbon documentation. Confirm the name in
        // your IDE. If it differs, only this method needs to change.
        private BasePlayer AttackerOf(HitInfo info)
        {
            return info.InitiatorPlayer;
        }

        // UNVERIFIED: this assumes HitInfo.damageTypes exposes Has(Rust.DamageType.Explosion).
        // Confirm the member names in your IDE. A wrong guess here would break compilation, so
        // this is the single place to adjust. Returning false means "treat as not an explosion".
        private bool IsExplosion(HitInfo info)
        {
            return info.damageTypes != null && info.damageTypes.Has(Rust.DamageType.Explosion);
        }

        #endregion

        #region Commands

        // CUSTOMIZE: command name. Console commands and chat commands are separate registrations.
        [ChatCommand("pveshield")]
        private void CmdShield(BasePlayer player, string command, string[] args)
        {
            if (player == null) return;
            if (!permission.UserHasPermission(player.UserIDString, PermAdmin))
            {
                player.ChatMessage(Msg(player, "NoPermission"));
                return;
            }

            string action = args != null && args.Length > 0 ? args[0].ToLowerInvariant() : "status";
            if (args != null && args.Length > 1)
            {
                player.ChatMessage(Msg(player, "Usage"));
                return;
            }

            switch (action)
            {
                case "on":
                    _config.Enabled = true;
                    SaveConfig();
                    break;
                case "off":
                    _config.Enabled = false;
                    SaveConfig();
                    break;
                case "status":
                    break;
                default:
                    player.ChatMessage(Msg(player, "Usage"));
                    return;
            }

            player.ChatMessage(Msg(player, "Status",
                Msg(player, _config.Enabled ? "On" : "Off"),
                Msg(player, _config.ProtectSleepers ? "Yes" : "No"),
                Msg(player, _config.AllowExplosions ? "Yes" : "No")));
        }

        #endregion
    }
}
```

Repository folder: [academy/projects/P21-PveShield](https://github.com/djacidfx/Rust-Server-Installer/blob/main/academy/projects/P21-PveShield)


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
