---
id: P12
title: Daily rewards
summary: Let permitted players claim configured items once per interval, saving the claim time before the items are granted.
level: i
framework: Oxide RustPlugin (Carbon runs Oxide-style plugins; not verified by this project)
commands:
  - /daily
  - /dailyreset
permissions:
  - dailyrewards.use
  - dailyrewards.admin
dependencies:
  - None
lessons:
  - L028
  - L045
  - L050
  - L054
  - L056
  - L059
  - L060
  - L065
  - L066
---

## Overview

DailyRewards lets a player type `/daily` to receive a list of items from the configuration. A player can claim again only after the configured interval (24 hours by default). The claim time is stored in a data file, so it survives restarts and reloads.

The key lesson is ordering: the plugin writes the new claim time to disk first and only then creates the items. If the server stops between the two steps the player loses one reward, never gains two. If no item can be given the claim is handed back.

## Features

- Rewards read from the configuration; item shortnames and amounts are validated at start-up and invalid entries are skipped with a warning.
- Claim interval in hours, limited to between one minute and one year.
- Inventory-space check before the claim is consumed.
- `/daily status` shows the remaining time without claiming.
- If the data file cannot be read the plugin pauses claims instead of risking duplicates.
- English messages through the Lang API.

## Commands

| Command | Who can use it | What it does |
| --- | --- | --- |
| `/daily` | Players with `dailyrewards.use` | Claims the reward if the interval has passed. |
| `/daily status` | Players with `dailyrewards.use` | Shows whether the reward is ready and how long is left. |
| `/dailyreset <SteamID>` | Players with `dailyrewards.admin` | Clears that player's timer so they can claim again. |

## Permissions

| Permission | Purpose |
| --- | --- |
| `dailyrewards.use` | Allows claiming and checking status. |
| `dailyrewards.admin` | Allows `/dailyreset`. |

## Configuration

File: `oxide/config/DailyRewards.json` (Carbon: `carbon/configs/DailyRewards.json`). Generated defaults:

```json
{
  "Claim interval (hours)": 24.0,
  "Rewards": [
    { "Item shortname": "scrap", "Amount": 100 },
    { "Item shortname": "wood", "Amount": 500 }
  ]
}
```

| Setting | Meaning |
| --- | --- |
| `Claim interval (hours)` | Time between claims. Decimals are allowed (`0.5` is 30 minutes). Values below one minute are raised to one minute and values above 8760 (one year) are lowered to 8760. |
| `Rewards` | List of items. Each needs `Item shortname` (for example `scrap`) and `Amount` (1 to 100000). Shortnames are lower-cased and checked against the game's item list when the plugin starts. |

Data file: `oxide/data/DailyRewards.json` (Carbon: `carbon/data/`). See `DailyRewards.data.example.json`.

## Dependencies

None.

## Installation

1. Copy `DailyRewards.cs` to `oxide/plugins` (Carbon: `carbon/plugins`). Windows example: `C:\rustserver\oxide\plugins`; Ubuntu example: `/home/rust/server/oxide/plugins`.
2. Wait for the automatic load or run `oxide.reload DailyRewards` (Carbon: `c.reload DailyRewards`).
3. Edit `oxide/config/DailyRewards.json` and reload again to apply changes.
4. Grant permissions: `oxide.grant group default dailyrewards.use` and `oxide.grant user <SteamID> dailyrewards.admin` (Carbon: `c.grant ...`).
5. In game, type `/daily`.

## Customization

- Change what is given and how much in `Rewards`.
- Change the interval to a weekly reward with `168`.
- Give VIP groups a shorter interval: copy the plugin, rename the class and file, and change the permission prefix.
- Add a streak bonus by storing a streak counter in `ClaimRecord` and scaling `Amount`.
- Use `/dailyreset` from the server console by adding a `[ConsoleCommand]` wrapper.

## Expected behavior

If the plugin loads you should see warnings only for invalid reward entries. A permitted player typing `/daily` with free slots should receive each valid item and a confirmation message. A second `/daily` should say how long remains. After a server restart the timer should still apply. A player with a full inventory should be told how many slots are needed and keep their claim.

## Known limitations

- Free-slot checking counts main and belt slots only and assumes every reward needs its own slot; it can be stricter than necessary when items would stack.
- If another plugin fills the inventory between the check and the grant, what happens to the surplus items is not confirmed.
- The timer is measured against the server clock in UTC; a clock change can shorten or lengthen one interval (a backwards change is capped at one interval).
- Partial failure (some items granted, some not) keeps the claim consumed.
- There is no wipe handling; use `/dailyreset` or delete the data file after a wipe.
- Item skins and condition are not set.

## Qualification status

Source-reviewed only. Not compiled. Not executed on a Rust server. Oxide status: source-level compatible in intent, not run. Carbon status: not run.

Unverified assumptions that matter here (all isolated in the region `Game-member isolation` of the code):

- `ItemManager.FindItemDefinition(string)` exists with a string overload and returns `null` for unknown names.
- `ItemManager.CreateByName(string, int)` and `BasePlayer.GiveItem(Item)` exist; behaviour of `GiveItem` on a full inventory is unknown.
- `ItemContainer.capacity` and `ItemContainer.itemList` exist as used.
- `BasePlayer.IsAlive()`, `IsSleeping()`, `IsConnected`, `ChatMessage` come from the game assemblies.
- Carbon behaviour of all of the above is not verified.
