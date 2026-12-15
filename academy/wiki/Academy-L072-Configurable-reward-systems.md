[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L072 Configurable reward systems

| | |
| --- | --- |
| Module | 8 · Gameplay modifications |
| Level | Advanced |
| Time | About 50 minutes |
| Framework | Oxide |

**What you will learn**

- Describe three ways a naive reward command can be exploited (no cooldown, double claim, trusting counters)
- Store claim timestamps in a data file and compute remaining time from them
- Record the claim before granting the reward, and undo it if nothing could be granted
- Validate configured reward amounts and handle a damaged data file without handing out free claims
- Explain how to keep an economy consistent when more than one plugin pays the same player

**Before you start**

- [L045 Permission registration](Academy-L045-Permission-registration)
- [L050 Arguments and input validation](Academy-L050-Arguments-and-input-validation)
- [L051 Cooldowns and rate limiting](Academy-L051-Cooldowns-and-rate-limiting)
- [L056 Reading and saving settings](Academy-L056-Reading-and-saving-settings)
- [L059 Persistent player data](Academy-L059-Persistent-player-data)
- [L065 Item creation and distribution](Academy-L065-Item-creation-and-distribution)


## In plain English

A **reward system** gives players something for a behaviour the server owner wants to encourage: logging in each day, playing for an hour, finishing an event. The simplest kind is a daily reward: a player types a chat command such as `/reward`, and once every 24 hours receives a few items. Servers like this because it brings players back, and a daily streak (claiming several days in a row for a larger reward) is a common refinement.

Rewards are different from most plugin features because **they create value**. A player who receives wood, scrap or currency gains something other players had to work for. Any mistake that lets a player claim twice, or claim without waiting, is a small hole in the server's economy. A hole that is cheap to use (typing a command) will be found and used, often by many people, within hours. So a reward plugin has to be built with more care than a welcome message.

Three questions drive the whole design:

1. **When did this player last claim?** That must be stored on disk with a real timestamp, not guessed from a counter held in memory.
2. **Can two claims overlap?** If the plugin checks "has enough time passed?" and then does something slow before it records the claim, a second command can slip in between. The cure is to check and record in one uninterrupted step, *before* anything is granted.
3. **What if something goes wrong halfway?** The plugin must fail in the direction that costs the server least: a player who loses one reward is better than a player who gets two.

The example plugin, DailyRewards, is configured by a file: which items to give, how long the cooldown is, and a streak bonus. It stores each player's last claim time and streak in a data file, validates every number it reads, and refuses claims if its saved data was unreadable, instead of silently giving everyone a free claim. It is the basis of project [DailyRewards](Academy-P12-Daily-rewards).

## Compatibility and framework notes

This lesson targets Oxide-style plugins (block namespace `Oxide.Plugins`, base class `RustPlugin`). Carbon loads Oxide-style source plugins, so the same file is expected to load there, though nothing has been compiled or run (the example is source-reviewed only).

Same on both: the plugin skeleton, `[ChatCommand]`, `permission`, `Config` and the data file API. Different: data files live in `oxide/data` on Oxide and in `carbon/data` on Carbon; configuration in `oxide/config` or `carbon/configs`. Carbon has its own `[Cooldown]` attribute (milliseconds), which does not exist on Oxide and which would be a per-command rate limit, not a once-a-day rule; this lesson does not use it. Reload with `oxide.reload DailyRewards` or `c.reload DailyRewards`.

> **Unverified:** Game members such as `ItemManager.CreateByName`, `BasePlayer.GiveItem`, `BasePlayer.UserIDString` and `BasePlayer.ChatMessage` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies. In particular, what `GiveItem` does when the player's inventory is full is not confirmed; test it on a private server.

> **Unverified:** The Economics plugin on uMod lists the method names `Balance`, `Deposit`, `SetBalance`, `Transfer` and `Withdraw`. Their parameter types were not read. The fragment in this lesson that calls `Deposit` is a sketch; confirm the arguments on the plugin's own page before using it.

## Step by step

1. **Create the file** named exactly `DailyRewards.cs` and paste the complete example from the next section.
2. **Copy it into the plugins folder** with the commands after this list. On Carbon use `carbon/plugins`.
3. **Check the console** for a loaded message and compiler errors.
4. **Open the configuration** `oxide/config/DailyRewards.json` (Carbon: `carbon/configs`). You should see the cooldown, the streak settings and the list of reward items.
5. **Grant the claim permission to everyone** who should be able to claim, using the default group: `oxide.grant group default dailyrewards.use` (Carbon: `c.grant group default dailyrewards.use`).
6. **Grant yourself the admin permission** for testing the reset: `oxide.grant user <steamid> dailyrewards.admin` (Carbon: `c.grant user <steamid> dailyrewards.admin`).
7. **Claim once** by typing `/reward` in chat. You should receive the configured items and a message.
8. **Claim again immediately.** You should be refused with a time remaining.
9. **Look at the data file** `oxide/data/DailyRewards.json` (Carbon: `carbon/data`) to see your id, the claim time (seconds since 1970, a standard way to write a moment as one number) and your streak.
10. **Reset your own claim** with `/reward_reset <your steamid>` to test again.

On Windows (PowerShell), from the folder that holds the file:

```powershell
Copy-Item .\DailyRewards.cs "C:\rustserver\oxide\plugins\DailyRewards.cs"
```

On Ubuntu (bash):

```bash
cp ./DailyRewards.cs ~/rustserver/oxide/plugins/DailyRewards.cs
```

## Complete example

An original example for Oxide (and in principle Carbon). Source-reviewed only: not compiled, not executed, not runtime-qualified.

**DailyRewards.cs** (complete file)

```csharp
using System;
using System.Collections.Generic;
using Newtonsoft.Json;
using Oxide.Core;

namespace Oxide.Plugins
{
    [Info("DailyRewards", "WildCat Studio", "1.0.0")]
    [Description("Daily item reward with a saved cooldown, a streak bonus and a safe claim order.")]
    public class DailyRewards : RustPlugin
    {
        private const string PermUse = "dailyrewards.use";
        private const string PermAdmin = "dailyrewards.admin";
        private const string DataName = "DailyRewards";
        private const int HardMaxAmount = 10000;

        private PluginConfig _config;
        private StoredData _data;
        private bool _ready;

        private class RewardItem
        {
            [JsonProperty("Item shortname")]
            public string Shortname = "wood";

            [JsonProperty("Amount")]
            public int Amount = 500;
        }

        private class PluginConfig
        {
            [JsonProperty("Cooldown in hours (1 to 720)")]
            public int CooldownHours = 24;

            [JsonProperty("Streak continues if the next claim is within this many hours")]
            public int StreakWindowHours = 48;

            [JsonProperty("Extra percent per streak day")]
            public int BonusPercentPerDay = 10;

            [JsonProperty("Maximum streak days that count for the bonus")]
            public int MaxBonusDays = 6;

            [JsonProperty("Reward items", ObjectCreationHandling = ObjectCreationHandling.Replace)]
            public List<RewardItem> Items = new List<RewardItem>
            {
                new RewardItem { Shortname = "wood", Amount = 500 },
                new RewardItem { Shortname = "scrap", Amount = 20 }
            };
        }

        private class PlayerClaim
        {
            public long LastClaimUnix;
            public int Streak;
            public int TotalClaims;
        }

        private class StoredData
        {
            public Dictionary<string, PlayerClaim> Players = new Dictionary<string, PlayerClaim>();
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
            permission.RegisterPermission(PermUse, this);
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

            ValidateConfig();

            try
            {
                _data = Interface.Oxide.DataFileSystem.ReadObject<StoredData>(DataName);
                _ready = _data != null && _data.Players != null;
            }
            catch (Exception ex)
            {
                // Do NOT start with empty data: that would give every player a free claim.
                PrintError("Claim data could not be read, claims are disabled until it is fixed: " + ex.GetType().Name);
                _ready = false;
            }
        }

        private void ValidateConfig()
        {
            _config.CooldownHours = Math.Max(1, Math.Min(720, _config.CooldownHours));
            _config.StreakWindowHours = Math.Max(_config.CooldownHours, _config.StreakWindowHours);
            _config.BonusPercentPerDay = Math.Max(0, Math.Min(100, _config.BonusPercentPerDay));
            _config.MaxBonusDays = Math.Max(0, Math.Min(30, _config.MaxBonusDays));

            if (_config.Items == null)
            {
                _config.Items = new List<RewardItem>();
            }

            foreach (RewardItem item in _config.Items)
            {
                if (item.Amount < 0)
                {
                    item.Amount = 0;
                }

                if (item.Amount > HardMaxAmount)
                {
                    PrintWarning("Amount for " + item.Shortname + " was above " + HardMaxAmount + "; using " + HardMaxAmount + ".");
                    item.Amount = HardMaxAmount;
                }
            }
        }

        [ChatCommand("reward")]
        private void CmdReward(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, PermUse))
            {
                player.ChatMessage("You do not have permission to claim a reward.");
                return;
            }

            if (!_ready)
            {
                player.ChatMessage("Rewards are temporarily unavailable. Please tell an administrator.");
                return;
            }

            string id = player.UserIDString;
            long now = UnixNow();
            long cooldown = _config.CooldownHours * 3600L;

            PlayerClaim claim;
            bool known = _data.Players.TryGetValue(id, out claim);
            if (!known)
            {
                claim = new PlayerClaim();
            }

            long elapsed = now - claim.LastClaimUnix;
            if (known && elapsed < cooldown)
            {
                // A negative value means the saved time is in the future (the clock moved back).
                long remaining = elapsed < 0 ? cooldown : cooldown - elapsed;
                player.ChatMessage("You can claim again in " + FormatSpan(remaining) + ".");
                return;
            }

            // --- Check and record in one uninterrupted step, BEFORE granting. ---
            PlayerClaim previous = known
                ? new PlayerClaim { LastClaimUnix = claim.LastClaimUnix, Streak = claim.Streak, TotalClaims = claim.TotalClaims }
                : null;

            bool continuesStreak = known && elapsed <= _config.StreakWindowHours * 3600L;
            claim.Streak = continuesStreak ? claim.Streak + 1 : 1;
            claim.TotalClaims++;
            claim.LastClaimUnix = now;
            _data.Players[id] = claim;
            SaveData();

            int granted = GrantRewards(player, claim.Streak);
            if (granted == 0)
            {
                // Nothing could be given: undo the record so the player loses nothing.
                if (previous == null)
                {
                    _data.Players.Remove(id);
                }
                else
                {
                    _data.Players[id] = previous;
                }

                SaveData();
                PrintWarning("No reward item could be created for " + id + ". Check the item shortnames in the configuration.");
                player.ChatMessage("The reward could not be given. Your claim was not used.");
                return;
            }

            Puts("Reward granted to " + id + " (streak " + claim.Streak + ", " + granted + " item types).");
            player.ChatMessage("Reward claimed! Streak: " + claim.Streak + " day(s).");
        }

        [ChatCommand("reward_reset")]
        private void CmdRewardReset(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, PermAdmin))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            ulong parsed;
            if (!_ready || args.Length != 1 || !ulong.TryParse(args[0], out parsed))
            {
                player.ChatMessage("Usage: /reward_reset <steamid>");
                return;
            }

            string id = parsed.ToString();
            if (_data.Players.Remove(id))
            {
                SaveData();
                Puts(player.displayName + " reset the reward record of " + id + ".");
                player.ChatMessage("Reward record cleared for " + id + ".");
            }
            else
            {
                player.ChatMessage("No record was stored for " + id + ".");
            }
        }

        private int GrantRewards(BasePlayer player, int streak)
        {
            int bonusDays = Math.Min(Math.Max(streak - 1, 0), _config.MaxBonusDays);
            int percent = 100 + bonusDays * _config.BonusPercentPerDay;
            int granted = 0;

            foreach (RewardItem entry in _config.Items)
            {
                if (entry == null || string.IsNullOrWhiteSpace(entry.Shortname) || entry.Amount <= 0)
                {
                    continue;
                }

                long scaled = (long)entry.Amount * percent / 100;
                int amount = (int)Math.Min(scaled, HardMaxAmount);

                Item item = ItemManager.CreateByName(entry.Shortname.Trim(), amount);
                if (item == null)
                {
                    PrintWarning("Unknown item shortname in configuration: " + entry.Shortname);
                    continue;
                }

                player.GiveItem(item);
                granted++;
            }

            return granted;
        }

        private void SaveData()
        {
            Interface.Oxide.DataFileSystem.WriteObject(DataName, _data, true);
        }

        private static long UnixNow()
        {
            return (long)(DateTime.UtcNow - new DateTime(1970, 1, 1, 0, 0, 0, DateTimeKind.Utc)).TotalSeconds;
        }

        private static string FormatSpan(long seconds)
        {
            TimeSpan span = TimeSpan.FromSeconds(seconds);
            return (int)span.TotalHours + "h " + span.Minutes + "m";
        }
    }
}
```

The next fragment is not part of the file. It sketches paying a currency through another plugin, the Economics plugin from uMod. The `[PluginReference]` attribute makes Oxide fill the field with that plugin if it is loaded, and `null` otherwise:

*Fragment, not a complete file:*

```csharp
[PluginReference]
private Plugin Economics;

private void PayCurrency(BasePlayer player, double amount)
{
    if (Economics == null || amount <= 0)
    {
        return;
    }

    // Method name from the plugin's page; argument types are NOT confirmed.
    Economics.Call("Deposit", player.UserIDString, amount);
}
```

## How the code works

**Constants and flags.** `HardMaxAmount` is a ceiling in code that the configuration can never exceed. `_ready` is a `bool` saying "the saved claim data was read successfully". Every claim checks it first.

**Nested classes.** `RewardItem` is one line of the reward table (shortname and amount). `PluginConfig` holds the settings and a list of reward items. `PlayerClaim` records one player's last claim time (as a `long`, a large whole number, of seconds since 1970), their streak and total claims. `StoredData` maps a player's id text to a `PlayerClaim`.

**`Loaded`.** Reads the configuration as in earlier lessons. Then it reads the claim data inside a `try`/`catch`. If reading fails, the plugin does **not** start with an empty table; it prints an error and sets `_ready` to `false`. Starting empty would make every stored cooldown vanish, and every player could claim again. A temporary "reward unavailable" is far cheaper than a free claim for everyone.

**`ValidateConfig`.** Forces each number into a safe range: cooldown 1 to 720 hours, bonus percent 0 to 100, streak cap 0 to 30, amounts never negative and never above the hard maximum. The `Math.Max(a, Math.Min(b, x))` pattern means "x, but no lower than a and no higher than b". It also makes the streak window at least as long as the cooldown; otherwise a streak could never continue.

**`CmdReward`, step by step.**

1. Permission check: the caller needs `dailyrewards.use`.
2. `_ready` check: refuse politely if the data was unreadable.
3. Load the player's record, or create a blank one.
4. Compute `elapsed` (seconds since the last claim). If the player has claimed before and the cooldown has not passed, tell them how long remains and stop. If `elapsed` is negative, the saved time is in the future, meaning the server clock was moved backwards; the plugin treats this as "full cooldown remaining" instead of letting it become a free claim.
5. **Record first.** A copy of the old record (`previous`) is kept, then the streak, total and timestamp are updated, the table is changed and the file is written with `SaveData`. All of this is straight-line code with no waiting in between, so no other command can run between the check in step 4 and the update here.
6. **Grant second.** `GrantRewards` creates and gives each item and returns how many item types were given.
7. If nothing was given (for example every shortname was wrong), the plugin restores the old record and saves it again so the player is not charged for a claim they did not receive, then tells them.
8. Otherwise it logs the grant and thanks the player.

**`CmdRewardReset`.** An administrator-only command. It checks the permission, requires exactly one argument and parses it with `ulong.TryParse`, then removes the record, saves and logs who did it.

**`GrantRewards`.** Works out the streak bonus: days beyond the first, capped by `MaxBonusDays`, times the percent per day. It computes the scaled amount in a `long` (to avoid overflow), caps it at the hard maximum, then calls `ItemManager.CreateByName` and `player.GiveItem`. A missing item (a wrong shortname) is skipped with a warning.

**`SaveData`, `UnixNow`, `FormatSpan`.** `SaveData` writes with `sync` set to true, meaning the call waits until the file has been written. `UnixNow` turns the current UTC time into a count of seconds since 1970. `FormatSpan` writes a remaining time as hours and minutes.

## Expected behavior

If the plugin loads you should see a loaded message and a configuration file with a 24-hour cooldown and two reward lines. A player with `dailyrewards.use` who types `/reward` should receive the items and a message with a streak of 1. A second `/reward` should be refused, with a time like `23h 59m`. After the cooldown, a claim within the streak window should show a streak of 2 and slightly larger amounts (10 percent more with the defaults).

If the data file is broken, you should see an error in the console and players should be told that rewards are unavailable. If every configured shortname is invalid, a claim should fail with a message, and the player's cooldown should not start.

What happens when a player's inventory is full is not confirmed; test it on a private server.

## Common mistakes

- **Recording the claim after granting.** If the grant succeeds and the save fails (a crash, a full disk), the player can claim again. The example records first and undoes the record if nothing was granted.
- **Check, wait, then record.** Any step that waits (a timer, a web request, a callback) between the check and the record opens a gap that a second command can use. Keep the check and the record in one straight run of code.
- **Using `Time.realtimeSinceStartup` or a counter for cooldowns.** Those restart at zero when the server restarts, so cooldowns would disappear. Store a real clock time.
- **Using local time.** Use UTC (`DateTime.UtcNow`), which does not change with time zones or daylight saving.
- **Starting empty after a damaged data file.** Gives everyone a free claim. The example disables claims instead.
- **Using display names as keys.** Names change and can be copied. Use the numeric id.
- **Forgetting to grant the permission.** Players see the "no permission" message. Grant `dailyrewards.use` to the `default` group.
- **Unvalidated amounts.** A typo of `5000000` in the file would hand out five million items. The example clamps it.
- **Wrong shortnames.** Reward items must use real shortnames; unknown names are skipped with a warning.

## Troubleshooting

| Symptom | Likely cause | What to do |
| --- | --- | --- |
| "You do not have permission" | `dailyrewards.use` not granted | `oxide.grant group default dailyrewards.use` (Carbon: `c.grant ...`). |
| "Rewards are temporarily unavailable" | The data file could not be read | Read the console error, repair or delete `oxide/data/DailyRewards.json`, reload. |
| Claim works but no items appear | Wrong shortnames, or inventory full | Check the console for "Unknown item shortname". Test with an empty inventory. |
| Cooldown shows a full day after a clock change | Saved time is in the future | Expected: use `/reward_reset <steamid>` after fixing the server clock. |
| Streak never grows | Streak window shorter than the time between claims | Increase the window; it is forced to be at least the cooldown. |
| Compile error on `CreateByName` or `GiveItem` | Game update renamed a member | Look it up in your IDE and update. |

## Security considerations

**The naive version.** This is the claim command written the way a first attempt often looks:

*Fragment, not a complete file:*

```csharp
private readonly Dictionary<ulong, int> _claimsToday = new Dictionary<ulong, int>();
private readonly Dictionary<ulong, float> _lastClaim = new Dictionary<ulong, float>();

[ChatCommand("reward")]
private void CmdReward(BasePlayer player, string command, string[] args)
{
    float now = UnityEngine.Time.realtimeSinceStartup;
    if (_lastClaim.ContainsKey(player.userID) && now - _lastClaim[player.userID] < 86400f)
    {
        player.ChatMessage("Too early.");
        return;
    }

    timer.Once(1f, () =>
    {
        player.GiveItem(ItemManager.CreateByName("scrap", int.Parse(args[0])));
        _lastClaim[player.userID] = now;
        _claimsToday[player.userID]++;
    });
}
```

**Why it is unsafe.** Each line is a different weakness:

- **Double-claim race.** The check happens now, but the record is written one second later in the timer. A player who sends two or three `/reward` commands within that second passes the check every time, because nothing has been recorded yet. This is the classic *check-then-act* gap.
- **Cooldown not persisted.** `Time.realtimeSinceStartup` and in-memory dictionaries restart with the server or a plugin reload, so restarting resets everyone's cooldown. Players learn to claim after every restart.
- **Trusting a counter.** `_claimsToday` is a counter nobody ever resets and is not read anywhere; a counter held in memory is not a record. Even a saved counter proves nothing about *when* a claim happened.
- **Trusting player input.** `int.Parse(args[0])` takes the amount from what the player typed: a player can claim as much as they type, or crash the command by typing letters or nothing.
- **No permission check, no configuration.** Anyone can use it, and the reward is hard-coded.
- **No error handling.** An unknown item gives `null` to `GiveItem`.

**The safer version** is the complete example: the amount comes only from validated configuration, the time comes from a saved UTC timestamp, the check and the record happen in one step before granting, unreadable data disables claims rather than resets them, and failures roll back the record.

**Economy consistency.** If the plugin can also pay a currency, follow these rules:

- **One source of truth.** The claim record decides whether a claim happened. Pay *after* the record exists, never before, and never pay twice from the same record.
- **Prefer whole numbers for currency.** Floating-point numbers can accumulate rounding errors. If a currency plugin accepts only floats, round before sending.
- **Do not let two plugins pay for the same event.** If a rewards plugin and another plugin both pay for "daily login", players are paid twice. Decide which one owns the event.
- **Keep an audit line.** The example logs each grant with the player id and streak, so an administrator can reconcile the data file with the log after a crash.
- **Expect partial failure.** Calling another plugin may fail or do nothing if that plugin is not loaded. Check for `null` and log the failure rather than assuming it worked. Whether `Deposit` reports failure at all is unconfirmed.

Also remember that Facepunch's server guidelines allow a server-specific currency, but say operators must not restrict Facepunch DLC that a player owns or give it to players who do not; rewards in this plugin are ordinary items. Read the server guidelines linked below before you give away or sell anything with real-world value.

## Performance considerations

A claim is a rare event, so the cost per claim is not a concern. What matters:

- **The write.** `SaveData` writes the whole file synchronously on the main thread. That is fine for hundreds of players. With very many players the file grows, and every claim rewrites all of it; at that point switch to a database (lesson [Database integration](Academy-L087-Database-integration)) or write less often with a strict recovery plan. A dedicated plugin that batches writes accepts a small risk of losing recent claims after a crash; this example chooses safety over speed.
- **Memory.** One small record per claimant. Remove records for players who have not claimed in a long time if the table grows large (an exercise).
- **No hot hooks.** The plugin uses no per-frame or per-damage hook; chat commands are not performance-critical.
- **Timers.** The example uses none. If you add a timer (for example to announce rewards), keep the handle and destroy it in `Unload`; Oxide destroys timers owned by a plugin when it unloads, but destroying them yourself is clear and safe.
- **Command spam.** A repeated command does one dictionary lookup and one chat message, which is cheap.

## Practice exercises

1. **Change the cooldown.** Set the cooldown to 12 hours, reload, and confirm that a claim is refused after 6 hours but accepted after 12. Explain how you would test it without waiting. (Beginner.)
2. **New reward line.** Add a third item to the configuration, reload, and claim. What should the console show if you misspell the shortname? (Beginner.)
3. **Show status.** Add a `/reward_status` command that tells a player their streak and the time until the next claim without changing anything. (Intermediate.)
4. **Prune old records.** Write a method that removes records not claimed for more than 90 days and call it from `Loaded`. Explain the risk of choosing a window shorter than the streak window. (Intermediate.)
5. **Break the naive version.** Take the naive fragment and list, in order, every attack or mistake that works against it, then rewrite it as a short plan using three fixes from this lesson. (Advanced.)

## Exercise solutions

<details>
<summary>Solution 1</summary>

Edit `oxide/config/DailyRewards.json` so `Cooldown in hours` is `12`, then `oxide.reload DailyRewards`. To test without waiting, open `oxide/data/DailyRewards.json` and subtract 6 hours (21600) from `LastClaimUnix` for your id, or make the configured cooldown small while testing (the minimum is 1 hour). You can also use `/reward_reset <your steamid>` between tests. Return the settings to normal afterwards.

</details>


<details>
<summary>Solution 2</summary>

Add `{ "Item shortname": "stones", "Amount": 100 }` to the `Reward items` list in the configuration (keeping the commas correct). A misspelled shortname prints `Unknown item shortname in configuration: <name>` in the console and that line is skipped. If it is the only line, the claim is rolled back and the player is told the reward could not be given.

</details>


<details>
<summary>Solution 3</summary>

*Fragment, not a complete file:*

```csharp
[ChatCommand("reward_status")]
private void CmdRewardStatus(BasePlayer player, string command, string[] args)
{
    PlayerClaim claim;
    if (!_ready || !_data.Players.TryGetValue(player.UserIDString, out claim))
    {
        player.ChatMessage("You have not claimed a reward yet.");
        return;
    }

    long remaining = _config.CooldownHours * 3600L - (UnixNow() - claim.LastClaimUnix);
    string text = remaining > 0 ? "Next claim in " + FormatSpan(remaining) + "." : "You can claim now.";
    player.ChatMessage("Streak: " + claim.Streak + ". " + text);
}
```
It only reads data, so there is no race to worry about.

</details>


<details>
<summary>Solution 4</summary>

Loop over a copy of the keys (you must not remove from a dictionary while looping over it), compare `now - LastClaimUnix` with 90 days in seconds, remove old entries, and call `SaveData()` if anything changed. If the window were shorter than the streak window, a player whose streak is still valid could lose their record and start again at streak 1, so keep the pruning window comfortably larger than the streak window.

</details>


<details>
<summary>Solution 5</summary>

Weaknesses in order: the timer gap (double claim), the in-memory cooldown lost on restart, the unchecked `args[0]` (player-controlled amount, crash on bad input), the unused counter, no permission, no null handling, hard-coded values. A plan: (1) save a UTC timestamp and read it back from a data file, (2) check and record in one step before granting, and read the amount from validated configuration, (3) require a permission and handle a null item. Everything else follows from those three.

</details>


## Knowledge check

**Question:** Why does the example record the claim before granting the items?

- Because items cannot be created without a record
- So that a crash or a second command cannot lead to a second grant from one claim; a lost reward is cheaper than a duplicate
- Because the data file is faster than the inventory
- Because Oxide requires it

<details>
<summary>Show the answer</summary>

**Answer:** So that a crash or a second command cannot lead to a second grant from one claim; a lost reward is cheaper than a duplicate

Recording first closes the check-then-act gap and fails in the direction that costs the server least.

</details>


**Question:** What does the plugin do if the claim data file cannot be read?

- Starts with an empty table so claims keep working
- Disables claims and logs an error until the file is fixed
- Deletes the file
- Gives every player a reward

<details>
<summary>Show the answer</summary>

**Answer:** Disables claims and logs an error until the file is fixed

An empty table would erase every cooldown and give every player a free claim.

</details>


**Question:** Why is `Time.realtimeSinceStartup` a poor basis for a daily cooldown?

- It restarts when the server restarts, so cooldowns would vanish
- It is always negative
- It is measured in days
- It cannot be compared

<details>
<summary>Show the answer</summary>

**Answer:** It restarts when the server restarts, so cooldowns would vanish

A daily cooldown has to survive restarts, so store a real clock time (UTC) in a data file.

</details>


**Question:** Where should the reward amount come from?

- From an argument the player types after the command
- From validated configuration the administrator controls, capped in code
- From the player's display name
- From a random number each time

<details>
<summary>Show the answer</summary>

**Answer:** From validated configuration the administrator controls, capped in code

Anything a player can type can be abused. The configured, clamped amount is the only trusted source.

</details>


## Further reading

- [Oxide data storage guide](https://docs.oxidemod.com/guides/developers/data-storage): where data files live and how they are read and written.
- [Oxide.Core DataFileSystem source](https://github.com/OxideMod/Oxide.Core/blob/develop/src/DataFileSystem.cs): `ReadObject` and `WriteObject`, including the `sync` argument and the default-on-missing behaviour.
- [Economics on uMod](https://umod.org/plugins/economics): a basic economy API plugin, with the method names `Balance`, `Deposit`, `SetBalance`, `Transfer` and `Withdraw`.
- [Server Rewards on uMod](https://umod.org/plugins/server-rewards): an existing reward points and store plugin, useful to see what owners expect before you build your own.
- [Oxide permissions guide](https://docs.oxidemod.com/guides/developers/permissions): registering permissions and the lowercase plugin-name prefix.
- [Facepunch community server guidelines](https://facepunch.com/legal/servers): what operators may and may not do when monetising or restricting content.


---

← [L071 PvE protection](Academy-L071-PvE-protection) | [L073 Rust CUI fundamentals](Academy-L073-Rust-CUI-fundamentals) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
