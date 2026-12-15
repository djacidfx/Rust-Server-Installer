[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L051 Cooldowns and rate limiting

| | |
| --- | --- |
| Module | 6 · Permissions and commands |
| Level | Intermediate |
| Time | About 40 minutes |
| Framework | Oxide |

**What you will learn**

- Explain the difference between a cooldown and a rate limit
- Store per-player timing data in a dictionary keyed by a stable player id
- Implement a cooldown and a sliding-window rate limit with DateTime.UtcNow
- Clean up stored entries without letting players reset a cooldown by reconnecting
- Recognise the Carbon Cooldown attribute and what it does not do for you

**Before you start**

- [L048 Administrative commands](Academy-L048-Administrative-commands)
- [L050 Arguments and input validation](Academy-L050-Arguments-and-input-validation)
- [L038 Player connections and disconnections](Academy-L038-Player-connections-and-disconnections)


## In plain English

Some commands must not be usable as often as a player likes. Imagine a `/rescue` command that heals a player. If it works every half second, nobody needs food or medicine. Imagine a `/support` command that notifies staff. If it works every half second, one player can fill every staff member's chat.

There are two related tools:

- A **cooldown** is a waiting time after a successful use. "You can use `/rescue` once every 60 seconds." After the command works, the plugin remembers the moment when it may be used again, and refuses until then.
- A **rate limit** allows a number of uses inside a period. "You can send at most three `/support` messages in five minutes." The plugin remembers the times of recent uses and refuses when too many are inside the window. A **sliding window** means the period always ends *now*: the oldest use drops out of the count as time passes, instead of everything resetting at a fixed moment.

Both need **state**: information the plugin keeps between commands. The usual structure is a **dictionary**, a collection of pairs that maps a key to a value, here from a player's id to a time. You look up the player's entry when the command arrives, compare it with the clock and decide.

Four design decisions decide whether the limit actually works:

1. **The key.** Use something a player cannot change. A SteamID (`player.userID`, a 64-bit whole number called `ulong`) identifies the account. A display name can be changed in seconds, so a cooldown keyed by name is no cooldown.
2. **The clock.** This lesson uses `DateTime.UtcNow`, the current date and time in UTC (the world standard time zone, with no daylight-saving shifts). It is plain .NET, needs no game library and compares easily with subtraction. Unity also provides game-time values such as `Time.realtimeSinceStartup` (seconds since the application started, as a single-precision number), which the sources used for this course confirm in Unity's documentation. This lesson does not use them, because UTC dates are simpler for beginners and need no extra namespace. A trade-off: if someone changes the server's system clock, the next cooldown can end early or late.
3. **When to start the cooldown.** Start it after the command succeeds. A command that was refused (for bad input) should not cost the player a wait. Decide this deliberately for each command.
4. **Cleanup.** The dictionary must not grow forever, and cleanup must not hand players a free reset.

## Compatibility and framework notes

- **Targets:** Oxide-style `RustPlugin` source, also loaded by Carbon. Source-reviewed only: not compiled, not executed, not runtime-qualified.
- **Same on both:** `[ChatCommand]`, `permission.*`, `timer.Every(seconds, action)`, `OnPlayerDisconnected(BasePlayer, string)`, `Unload()`.
- **Timers:** On Oxide, a timer created through the plugin's `timer` field is destroyed automatically when the plugin unloads (the Oxide source read subscribes the timer to the owner's removal). For Carbon, the sources used for this course found timers tracked per plugin but did not locate the code that destroys them on unload, so the example also destroys its timer by hand in `Unload()`.
- **Carbon-only:** the `[Cooldown(milliseconds)]` attribute on a command method (per player). Carbon's configuration has a `Permissions` section with a `BypassAdminCooldowns` key. It does not exist on Oxide. The attribute is described in a labelled section below.
- **Covalence (a different API surface):** the same logic applies in a `[Command]` handler; the key is `player.Id` of the `IPlayer`, which is a string. Do not mix the two key types in one dictionary.
- **Game members:** `BasePlayer`, `player.userID`, `player.health` and `MaxHealth()` come from the game's assemblies.

> **Unverified:** Game members such as `BasePlayer.userID`, `health`, `MaxHealth()` and `BasePlayer.activePlayerList` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

> **Unverified:** Whether Carbon destroys a plugin's timers on unload, and what exactly `BypassAdminCooldowns` bypasses, is not confirmed in the sources used for this course. Do not rely on either; clean up your own timer and keep your own bypass permission.

### Carbon section: the Cooldown attribute

Carbon-native plugins (`namespace Carbon.Plugins`, `CarbonPlugin`) can add a cooldown with an attribute. The value is in **milliseconds** (so 60 seconds is `60_000`), and Carbon's documentation says it applies per player:

*Fragment, not a complete file:*

```csharp
namespace Carbon.Plugins
{
    [Info("RescueCarbon", "WildCat Studio", "1.0.0")]
    public class RescueCarbon : CarbonPlugin
    {
        // Registration is still needed; the attribute only performs the check.
        private void Init()
        {
            permission.RegisterPermission("rescuecarbon.use", this);
        }

        [ChatCommand("rescue"), Permission("rescuecarbon.use"), Cooldown(60_000)]
        private void CmdRescue(BasePlayer player, string command, string[] args)
        {
            player.health = player.MaxHealth();
        }
    }
}
```

This is shorter, but it only helps on Carbon, you do not control the reply text, and it cannot express a sliding window or "start the cooldown only when the action succeeded". The hand-written version below works on both frameworks and shows how the idea is built.

## Step by step

1. Create `CommandCooldowns.cs` and paste in the complete example.
2. Copy it into `oxide/plugins` (Carbon: `carbon/plugins`). Confirm the load line in the console.
3. Grant yourself the permissions from the server console. Oxide:

```text
oxide.grant user 76561198000000000 commandcooldowns.rescue
oxide.grant user 76561198000000000 commandcooldowns.support
oxide.grant user 76561198000000000 commandcooldowns.staff
```

On Carbon use `c.grant` in place of `oxide.grant`. Replace the number with your SteamID.

4. In game, type `/rescue` twice quickly. The second try should be refused and tell you how many seconds remain.
5. Type `/support Need help at the cave` four times quickly. The fourth should be refused by the rate limit.
6. Disconnect and reconnect inside the cooldown period, then type `/rescue` again. It should still be refused. This proves that cleanup on disconnect does not erase an active cooldown.
7. Grant `commandcooldowns.bypass` to a test account and confirm that account is not limited. Revoke it afterwards (`oxide.revoke user <id> commandcooldowns.bypass`, Carbon `c.revoke`).
8. Change `RescueCooldownSeconds` to `10`, save the file and repeat step 4. The plugin reloads when the file changes, which also clears all stored cooldowns.

## Complete example

**CommandCooldowns.cs** (complete file)

```csharp
using System;
using System.Collections.Generic;

namespace Oxide.Plugins
{
    [Info("CommandCooldowns", "WildCat Studio", "1.0.0")]
    [Description("A per-player cooldown for /rescue and a sliding-window rate limit for /support.")]
    public class CommandCooldowns : RustPlugin
    {
        private const string PermRescue = "commandcooldowns.rescue";
        private const string PermSupport = "commandcooldowns.support";
        private const string PermStaff = "commandcooldowns.staff";
        private const string PermBypass = "commandcooldowns.bypass";

        private const double RescueCooldownSeconds = 60;
        private const float RescueHealAmount = 25f;

        private const int SupportMaxCalls = 3;
        private const double SupportWindowSeconds = 300;
        private const int SupportMaxLength = 120;

        private const float PruneIntervalSeconds = 120f;

        private readonly Dictionary<ulong, DateTime> rescueReadyAt = new Dictionary<ulong, DateTime>();
        private readonly Dictionary<ulong, Queue<DateTime>> supportCalls = new Dictionary<ulong, Queue<DateTime>>();

        private Timer pruneTimer;

        private void Init()
        {
            permission.RegisterPermission(PermRescue, this);
            permission.RegisterPermission(PermSupport, this);
            permission.RegisterPermission(PermStaff, this);
            permission.RegisterPermission(PermBypass, this);
        }

        private void OnServerInitialized()
        {
            pruneTimer = timer.Every(PruneIntervalSeconds, PruneExpired);
        }

        private void Unload()
        {
            if (pruneTimer != null)
            {
                pruneTimer.Destroy();
                pruneTimer = null;
            }
            rescueReadyAt.Clear();
            supportCalls.Clear();
        }

        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            // Remove only entries that have already expired. An active cooldown must survive
            // a reconnect, otherwise leaving and rejoining would reset it.
            if (player == null)
            {
                return;
            }

            RemoveIfExpired(player.userID, DateTime.UtcNow);
        }

        [ChatCommand("rescue")]
        private void CmdRescue(BasePlayer player, string command, string[] args)
        {
            string id = player.UserIDString;
            if (!permission.UserHasPermission(id, PermRescue))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            bool bypass = permission.UserHasPermission(id, PermBypass);
            DateTime now = DateTime.UtcNow;

            DateTime readyAt;
            if (!bypass && rescueReadyAt.TryGetValue(player.userID, out readyAt) && readyAt > now)
            {
                int wait = (int)Math.Ceiling((readyAt - now).TotalSeconds);
                player.ChatMessage("Rescue is not ready. Try again in " + wait + " seconds.");
                return;
            }

            float healed = Math.Min(player.health + RescueHealAmount, player.MaxHealth());
            player.health = healed;
            player.ChatMessage("You feel better.");

            // Start the cooldown only after the action succeeded.
            rescueReadyAt[player.userID] = now.AddSeconds(RescueCooldownSeconds);
        }

        [ChatCommand("support")]
        private void CmdSupport(BasePlayer player, string command, string[] args)
        {
            string id = player.UserIDString;
            if (!permission.UserHasPermission(id, PermSupport))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            if (args == null || args.Length == 0)
            {
                player.ChatMessage("Usage: /support <message>");
                return;
            }

            string text = string.Join(" ", args).Replace("<", string.Empty).Trim();
            if (text.Length == 0 || text.Length > SupportMaxLength)
            {
                player.ChatMessage("Your message must be 1 to " + SupportMaxLength + " characters.");
                return;
            }

            bool bypass = permission.UserHasPermission(id, PermBypass);
            if (!bypass && !TakeSupportSlot(player.userID))
            {
                player.ChatMessage("You are sending too many messages. Please wait a few minutes.");
                return;
            }

            int notified = 0;
            foreach (BasePlayer other in BasePlayer.activePlayerList)
            {
                if (permission.UserHasPermission(other.UserIDString, PermStaff))
                {
                    other.ChatMessage("[support] " + id + ": " + text);
                    notified++;
                }
            }

            player.ChatMessage(notified > 0 ? "Staff were notified." : "No staff are online right now.");
            Puts("AUDIT support request from " + id + " (" + text.Length + " characters)");
        }

        private bool TakeSupportSlot(ulong playerId)
        {
            Queue<DateTime> calls;
            if (!supportCalls.TryGetValue(playerId, out calls))
            {
                calls = new Queue<DateTime>();
                supportCalls[playerId] = calls;
            }

            DateTime now = DateTime.UtcNow;
            while (calls.Count > 0 && (now - calls.Peek()).TotalSeconds > SupportWindowSeconds)
            {
                calls.Dequeue();
            }

            if (calls.Count >= SupportMaxCalls)
            {
                return false;
            }

            calls.Enqueue(now);
            return true;
        }

        private void PruneExpired()
        {
            DateTime now = DateTime.UtcNow;
            List<ulong> ids = new List<ulong>(rescueReadyAt.Keys);
            foreach (ulong id in supportCalls.Keys)
            {
                if (!ids.Contains(id))
                {
                    ids.Add(id);
                }
            }

            foreach (ulong id in ids)
            {
                RemoveIfExpired(id, now);
            }
        }

        private void RemoveIfExpired(ulong id, DateTime now)
        {
            DateTime readyAt;
            if (rescueReadyAt.TryGetValue(id, out readyAt) && readyAt <= now)
            {
                rescueReadyAt.Remove(id);
            }

            Queue<DateTime> calls;
            if (supportCalls.TryGetValue(id, out calls))
            {
                while (calls.Count > 0 && (now - calls.Peek()).TotalSeconds > SupportWindowSeconds)
                {
                    calls.Dequeue();
                }
                if (calls.Count == 0)
                {
                    supportCalls.Remove(id);
                }
            }
        }
    }
}
```

Source-reviewed only: not compiled, not executed, not runtime-qualified.

## How the code works

**State.** `rescueReadyAt` maps a player's `ulong` id to the time the cooldown ends. `supportCalls` maps the id to a **queue** (a first-in first-out line) of the times of that player's recent `/support` uses. `readonly` means the field always refers to the same dictionary; the contents still change.

**`Init()` and `OnServerInitialized()`.** `Init()` registers four permissions. `OnServerInitialized()` starts a repeating timer: `timer.Every(120f, PruneExpired)` calls `PruneExpired` every two minutes until the timer is destroyed. A **timer** is a way to ask the server to run a method later or repeatedly.

**`Unload()`.** The server calls it when the plugin is removed or reloaded. The code destroys the timer by hand and clears both dictionaries. Holding on to data after unload is a leak; destroying the timer yourself does not depend on a framework detail you cannot verify.

**`OnPlayerDisconnected`.** This is a hook, a method the server calls when a player leaves. The code calls `RemoveIfExpired`, which deletes an entry **only when it has already expired**. An active cooldown stays, so disconnecting and reconnecting does not erase it. Deleting the entry unconditionally on disconnect is a tempting "cleanup" that quietly defeats the cooldown.

**`/rescue`.** After the permission check, `bypass` records whether the caller holds `commandcooldowns.bypass`. Then the cooldown test: if there is an entry and `readyAt > now`, the command is refused and the remaining seconds are rounded up with `Math.Ceiling` so the message never says 0 seconds. Only then does the heal run: `Math.Min(player.health + 25, player.MaxHealth())` stops health exceeding the maximum. The new `readyAt` is written **last**.

**`/support`.** After the permission check it validates the text (non-empty, `<` removed, at most 120 characters) **before** it spends one of the caller's rate-limit slots, so typos do not use up the allowance. `TakeSupportSlot` is the sliding window: it fetches or creates the player's queue, drops times older than 300 seconds from the front, refuses if three remain, and otherwise records the current time. Staff (players holding `commandcooldowns.staff`) receive the message with the sender's SteamID. The reply to the sender says whether anyone was told.

**`PruneExpired` and `RemoveIfExpired`.** The timer calls `PruneExpired`, which collects every id that appears in either dictionary into a list (so the dictionaries are not modified while being looped over, which would cause an error) and calls `RemoveIfExpired` for each. Expired cooldowns and empty queues are removed; live ones stay.

**Logging.** The support audit line records the sender and the message length, not the text, so personal details a player types are not copied into the log.

## Expected behavior

If the plugin loads and you hold the permissions, you should expect:

- `/rescue` heals up to 25 health points and answers "You feel better."; a second try within 60 seconds is refused with a countdown.
- Disconnecting and reconnecting does not shorten the wait.
- `/support text` notifies online staff for the first three uses in any five-minute window; the fourth is refused until the oldest use is more than five minutes old.
- Players holding `commandcooldowns.bypass` are not limited.
- Reloading the plugin clears all timers and stored times, so limits start fresh.

These are expectations from reading the code, not results from a running server.

## Common mistakes

- **Keying by display name.** Players can rename themselves. Use the numeric id.
- **Mixing id types.** `player.userID` is `ulong` and `player.UserIDString` is `string`. A dictionary keyed by one cannot be looked up with the other.
- **Starting the cooldown before the action succeeds**, so refused commands cost players a wait.
- **Removing the entry on disconnect unconditionally**, which makes reconnecting a cooldown reset.
- **Looping over a dictionary while removing from it.** This throws an error. Collect keys first.
- **Never cleaning up.** Entries from players who never return stay in memory until reload.
- **Comparing local time.** `DateTime.Now` changes with daylight saving; use `UtcNow`.
- **Forgetting that reload resets everything.** For limits that matter (daily rewards, purchases), store the times on disk (the configuration and data lessons show how).
- **Forgetting the `Unload()` cleanup.**

## Troubleshooting

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Cooldown never applies | Test account holds the bypass permission | Revoke `commandcooldowns.bypass` or test with another account |
| "Rescue is not ready" shows 0 seconds | Rounding down | Use `Math.Ceiling` as in the example |
| Cooldown resets by itself | Plugin reloaded (file saved, or `oxide.reload`) | Expected: state lives in memory only |
| Error while pruning ("Collection was modified") | Removing from the dictionary inside a loop over it | Copy keys to a list first |
| Timer errors after reload | Old timer still running | Destroy the timer in `Unload()` |
| Staff never receive messages | No one holds `commandcooldowns.staff` | Grant it to a group of staff |
| Compile error on `Timer` | Another namespace brings a different `Timer` type | Do not import `System.Threading`; or write `Oxide.Plugins.Timer` |

## Security considerations

### The naive version

*Fragment, not a complete file:*

```csharp
private Dictionary<string, DateTime> lastUse = new Dictionary<string, DateTime>();

[ChatCommand("rescue")]
private void CmdRescue(BasePlayer player, string command, string[] args)
{
    if (lastUse.ContainsKey(player.displayName) &&
        (DateTime.Now - lastUse[player.displayName]).TotalSeconds < 60) return;
    lastUse[player.displayName] = DateTime.Now;
    player.health = 100;
}

private void OnPlayerDisconnected(BasePlayer player, string reason)
{
    lastUse.Remove(player.displayName);
}
```

Why this fails, point by point:

- **Keyed by name.** A player renames and gets a fresh entry; two players with the same name share one.
- **Reset on disconnect.** Reconnecting removes the entry, so the cooldown is a minor speed bump.
- **`DateTime.Now`.** Local time can jump by an hour at a daylight-saving change.
- **Cooldown set before the action** and no message to the player, so refusals are invisible and confusing.
- **No permission check, no bypass for staff and no cleanup on unload.**
- **Silent failures** encourage players to repeat the command in the hope it works, which is the very load you wanted to limit.

### The safer version

`CommandCooldowns` uses the numeric id, UTC time, removes only expired entries, starts the cooldown after success, validates before spending a rate-limit slot and clears everything on unload.

### More points

- **A cooldown is not authorisation.** A permission decides who may use the command; a cooldown decides how often. You need both.
- **Rate limits protect people too.** Without one, a single account can spam staff with messages. Limit commands that notify, broadcast, send web requests or write to disk.
- **Do not key by anything the player supplies in the command.** A dictionary keyed by typed text grows without bound if an attacker sends many different strings.
- **A limit that lives only in memory resets on reload.** If a reset would give players an exploit (free rewards), persist the times.
- **Do not log message bodies.** Support text may contain personal information.
- **Do not trust the client to wait.** A "please wait" shown in an on-screen interface is only a courtesy; enforce the wait in the handler. Console commands can be sent without the interface.

## Performance considerations

- Each command does a few dictionary lookups, which are close to constant time. This is cheap enough that a cooldown is a net saving compared with letting spam through.
- The prune timer runs every two minutes on the main thread and builds a list of ids. With a few hundred entries this is trivial. A timer firing every second over thousands of entries would not be.
- Entries exist only for players who used the command in the last minutes, and are pruned, so memory stays small. A dictionary that is never pruned grows with every distinct player who ever used the command.
- `OnPlayerDisconnected` runs once per disconnect; its work is two lookups.
- Do not allocate a new `Queue` per command call; create it once per player and reuse it.
- Do not use per-frame hooks for cooldowns: you only need to compare timestamps when the command arrives.

## Practice exercises

1. **Easy.** Change the rescue cooldown to 30 seconds and the heal amount to 50. List every line you touched. How many should there be?
2. **Easy.** Make the support limit 2 messages in 10 minutes by editing constants only.
3. **Medium.** Add a global cooldown: no `/support` message may be accepted from anyone within 5 seconds of the previous one (a single `DateTime` field). Decide where in the handler the check belongs.
4. **Medium.** Make `/rescue` tell the player when the cooldown ends in UTC time, in addition to the seconds remaining.
5. **Hard.** Move the cooldown state so it survives plugin reloads. Describe which data you would save, when you would save it, and what you would do when the saved file is damaged.

## Exercise solutions

<details>
<summary>Solution 1</summary>

Edit `RescueCooldownSeconds` to `30` and `RescueHealAmount` to `50f`: two lines. The command logic and messages need no change because they use the constants (the message prints the computed remaining time, not a fixed number).

</details>


<details>
<summary>Solution 2</summary>

Set `SupportMaxCalls = 2` and `SupportWindowSeconds = 600`. Because the check is `calls.Count >= SupportMaxCalls` and old times are dropped using `SupportWindowSeconds`, both rules follow the constants.

</details>


<details>
<summary>Solution 3</summary>

Add `private DateTime lastSupport = DateTime.MinValue;`. After validation and the per-player check (so a refused caller does not move the global timer), test `(DateTime.UtcNow - lastSupport).TotalSeconds < 5`; if true, refuse; otherwise set `lastSupport = DateTime.UtcNow` when the message is accepted. A global limit protects staff from many accounts at once; the per-player limit protects from one account.

</details>


<details>
<summary>Solution 4</summary>

Compute `readyAt` as in the example and format it: `readyAt.ToString("HH:mm:ss") + " UTC"`. Include it in the message next to the seconds. Always state the time zone; otherwise players may read it as their local time.

</details>


<details>
<summary>Solution 5</summary>

Save the dictionary entries that have not expired (id as text and the UTC ready time) to a data file when the plugin unloads and every few minutes, and load them in `Loaded()` or `OnServerInitialized()`. Wrap the read in `try`/`catch` because malformed JSON in a data file throws an error; if reading fails, start with empty state and write a warning. Drop entries that expired while the plugin was away. The data lessons later in the course cover reading and writing files in detail.

</details>


## Knowledge check

**Question:** What is the main difference between a cooldown and a rate limit?

- A cooldown applies only to admins
- A cooldown waits after a use; a rate limit allows a number of uses within a period
- A rate limit applies only to console commands
- There is no difference

<details>
<summary>Show the answer</summary>

**Answer:** A cooldown waits after a use; a rate limit allows a number of uses within a period

A cooldown is one wait after a success; a rate limit counts several recent uses inside a window.

</details>


**Question:** Why key a cooldown dictionary by `userID` instead of `displayName`?

- It is shorter
- A player cannot change their SteamID but can change their name
- Names cannot be used as dictionary keys
- SteamIDs are faster to read

<details>
<summary>Show the answer</summary>

**Answer:** A player cannot change their SteamID but can change their name

A limit that disappears when someone renames is not a limit.

</details>


**Question:** Why does `OnPlayerDisconnected` remove only expired entries?

- To save a few bytes
- Deleting an active cooldown would let a player reset it by reconnecting
- The hook cannot remove entries
- Expired entries are harmful

<details>
<summary>Show the answer</summary>

**Answer:** Deleting an active cooldown would let a player reset it by reconnecting

Cleanup must reduce memory without changing the rules.

</details>


**Question:** What does a plugin reload do to cooldowns stored only in memory?

- Nothing
- It doubles them
- It clears them, because the plugin object is replaced
- It saves them to disk automatically

<details>
<summary>Show the answer</summary>

**Answer:** It clears them, because the plugin object is replaced

In-memory state disappears on unload; persist anything whose loss would give players an advantage.

</details>


## Further reading

- [Oxide timers](https://docs.oxidemod.com/guides/developers/timers): `timer.Every`, `timer.Once` and `Destroy()`.
- [Oxide plugin lifecycle](https://docs.oxidemod.com/guides/developers/plugin-lifecycle): what happens at `Init`, `OnServerInitialized` and `Unload`.
- [Carbon commands](https://carbonmod.gg/devs/features/commands): the `[Cooldown]` attribute in milliseconds, with `[Permission]` and `[AuthLevel]`.
- [Carbon timers](https://carbonmod.gg/devs/features/timers): `timer.Every` and `Destroy()` on Carbon.
- [Oxide plugin guidelines](https://docs.oxidemod.com/guides/developers/plugin-guidelines): advice on minimising expensive work and avoiding blocking the main thread.


---

← [L105 Designing commands: names, help text and conflicts](Academy-L105-Designing-commands-names-help-text-and-conflicts) | [L052 Complete permission-controlled administration plugin](Academy-L052-Complete-permission-controlled-administration-plugin) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
