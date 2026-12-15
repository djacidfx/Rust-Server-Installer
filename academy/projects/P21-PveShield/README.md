---
id: P21
title: PvE protection
summary: Blocks player-versus-player damage with configurable exceptions for sleepers, explosions, self damage and admins.
level: a
framework: Oxide RustPlugin (Carbon runs Oxide-style plugins; not verified by this project)
commands:
  - /pveshield
permissions:
  - pveshield.admin
dependencies:
  - None
lessons:
  - L040
  - L044
  - L045
  - L071
  - L094
---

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

```json file=PveShield.config.json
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
- The hook is a hot path; other plugins that also return values from it can conflict (see [Hook return values and plugin conflicts](lesson:L044)). The last non-null return wins.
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
