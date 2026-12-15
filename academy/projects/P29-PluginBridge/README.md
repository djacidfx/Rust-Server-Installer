---
id: P29
title: Plugin interoperability
summary: Two cooperating plugins in one folder: PointsProvider exposes a small API and PluginBridge consumes it with null checks and load handling.
level: a
framework: Oxide RustPlugin (Carbon runs Oxide-style plugins; not verified by this project)
commands:
  - /points
  - pointsprovider_give
  - /mypoints
  - /perk
permissions:
  - pointsprovider.admin
  - pluginbridge.use
dependencies:
  - PluginBridge needs PointsProvider for its points features (soft dependency; it keeps running without it)
lessons:
  - L045
  - L059
  - L080
  - L081
  - L082
  - L083
---

## Overview

This project is a pair of plugins that cooperate. `PointsProvider.cs` is a small ledger of points per player with a public API. `PluginBridge.cs` uses that API to award points for playtime, show a balance and sell a "perk". The point is the contract between them: the provider validates everything it receives, the consumer assumes the provider can disappear at any moment. Read [lesson L080](lesson:L080), [lesson L081](lesson:L081) and [lesson L082](lesson:L082) first.

Both files are complete plugins with their own class and file name. Install both, or install only the provider to see it work alone, or only the bridge to see it cope without a provider.

## Features

- Provider: `GetPoints`, `AddPoints`, `TakePoints`, `ApiVersion`, with validation of the id and the amounts, a maximum balance and a maximum per call.
- Provider: balances stored in a data file, written only when something changed, and on unload.
- Bridge: `[PluginReference]` field that can be null; every call goes through small wrapper methods that return "unknown" (-1) or false when the provider is missing.
- Bridge: checks the provider's API version before using it.
- Bridge: reacts to the provider being loaded or unloaded, and re-checks the provider on demand, so it recovers even if those hooks never fire.
- Bridge: timer-based playtime award and a purchase that takes points before giving anything.

## Commands

| Command | Who can use it | What it does |
| --- | --- | --- |
| `/points` | Any player | PointsProvider: shows your own balance. |
| `pointsprovider_give <steamid> <amount>` | Players with `pointsprovider.admin` only; an unidentified caller (server console, RCON) is always refused | PointsProvider: adds points to a 17-digit Steam id. |
| `/mypoints` | `pluginbridge.use` | PluginBridge: shows your balance, or says the system is unavailable. |
| `/perk` | `pluginbridge.use` | PluginBridge: takes the configured cost and, if that worked, gives the perk message. |

## Permissions

| Permission | Plugin | Purpose |
| --- | --- | --- |
| `pointsprovider.admin` | PointsProvider | Use the give command as a player. |
| `pluginbridge.use` | PluginBridge | Use `/mypoints` and `/perk`. |

## Configuration

PointsProvider writes `oxide/config/PointsProvider.json` (Carbon: `carbon/configs/`):

```json
{
  "Maximum balance": 100000,
  "Maximum amount per call": 1000,
  "Seconds between saves when something changed": 60.0
}
```

PluginBridge writes `oxide/config/PluginBridge.json`:

```json
{
  "Points per award": 5,
  "Minutes between awards": 10.0,
  "Perk cost": 10,
  "Perk message": "Thank you for playing! Your perk is active."
}
```

| Setting | Meaning |
| --- | --- |
| `Maximum balance` | Highest balance a player can hold (1 to 100,000,000). |
| `Maximum amount per call` | Largest single add or take, never more than the maximum balance. |
| `Seconds between saves...` | 10 to 3600. The data file is written at most this often, and only if changed. |
| `Points per award` | Points added each award (1 to 1000). |
| `Minutes between awards` | 1 to 1440. |
| `Perk cost` | Price of `/perk` (1 to 1000). |
| `Perk message` | Sent to the player after a successful purchase. |

The provider's data file is `oxide/data/PointsProvider.json` (Carbon: `carbon/data/`); a sample is in `PointsProvider.data.example.json`. It stores Steam ids, which is personal data: see [lesson L093](lesson:L093).

## Dependencies

PluginBridge needs PointsProvider for its points features but loads without it. To make it a hard dependency add `// Requires: PointsProvider` at the top of `PluginBridge.cs` (documented for Oxide; whether Carbon reads that comment is not verified). The provider needs nothing.

## Installation

1. Copy `PointsProvider.cs` and `PluginBridge.cs` into the plugins folder. Oxide: `oxide/plugins` (Windows `<server>\oxide\plugins`, Ubuntu `<server>/oxide/plugins`). Carbon: `carbon/plugins` (Windows `<server>\carbon\plugins`, Ubuntu `<server>/carbon/plugins`).
2. Watch the console. The bridge should say whether it found the provider.
3. Grant permissions. Oxide: `oxide.grant group default pluginbridge.use` and `oxide.grant user <name or id> pointsprovider.admin`. Carbon: the same with `c.grant`.
4. Reload after editing a configuration. Oxide: `oxide.reload PointsProvider` and `oxide.reload PluginBridge`. Carbon: `c.reload PointsProvider` and `c.reload PluginBridge`.
5. Try the experiment: run `oxide.unload PointsProvider`, then `/mypoints` in game, then `oxide.load PointsProvider`. (These are Oxide commands; Carbon equivalents were not checked here, so use `c.reload` or restart there.)

## Customization

- Add a new API method to the provider (public, validated) and a matching wrapper in the bridge.
- Change `ExpectedApi` when you change the API, so old consumers refuse to use the new provider.
- Replace the perk message with a real reward (see the item lessons) while keeping the take-first, give-second order.
- Replace the playtime award with a reward for another event.

## Expected behavior

If both plugins load, the bridge should print that the provider was found. After the first award interval connected players should receive a chat line and `/mypoints` should show the increased balance. `/perk` with too few points should refuse and leave the balance unchanged. If the provider is unloaded, `/mypoints` should say the system is unavailable and no errors should appear; loading it again should re-enable the features.

## Known limitations

- A hard unload and reload of the provider during a playtime award is not specially handled beyond null checks.
- The balance is not cleaned up for players who never return, and the data file survives wipes unless you delete it.
- Calls through `Call` use method names as text, so a typo fails silently with a null result; the wrapper methods in the bridge turn that into "unavailable".
- Amounts are limited per call but the provider does not limit how often a caller may call.
- The bridge's `OnPluginLoaded` and `OnPluginUnloaded` methods may never be called by the framework (see below); `ProviderReady` is therefore the real protection.
- `/points` in the provider needs no permission by design.
- Both `PointsProvider` and the economy plugin in [P23](project:P23) register the chat command `/points`. Do not install both on one server.
- If the provider's data file contains malformed JSON the provider logs an error, refuses to add or take points and does not overwrite the file; fix or move the file and reload.

## Qualification status

Source-reviewed only. Not compiled. Not executed on a Rust server. Oxide status: source-level compatible in intent, not run. Carbon status: not run.

Unverified assumptions that matter here:

- `OnPluginLoaded` and `OnPluginUnloaded` as hooks that a plugin may declare (Oxide's published source shows them only as internal subscriptions). The bridge does not depend on them: `ProviderReady` re-checks the field itself.
- That `Plugin.Call` reaches public methods of another plugin by name and returns their value as `object` (members confirmed; behaviour when a method is absent is not read).
- `[PluginReference]` field naming and null-on-unload are described for Oxide in its published source; Carbon behaviour is not run.
- `arg.Player()`, `arg.Args` and `arg.ReplyWith(...)` in the provider's console command (not confirmed by the Oxide or Carbon documentation).
- Carbon behaviour of unloading one plugin while another references it.
