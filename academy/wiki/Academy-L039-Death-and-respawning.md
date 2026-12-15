[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L039 Death and respawning

| | |
| --- | --- |
| Module | 5 · Hooks and game events |
| Level | Intermediate |
| Time | About 40 minutes |
| Framework | Oxide |

**What you will learn**

- Tell wounding, death and respawning apart and name the hook for each
- State what a non-null return does in OnPlayerDeath and why a notification plugin should return null
- Write a throttled death notice and a per-player respawn notice
- Explain why OnPlayerWounded is not a hook and what to use instead

**Before you start**

- [L036 Finding and interpreting hook documentation](Academy-L036-Finding-and-interpreting-hook-documentation)
- [L038 Player connections and disconnections](Academy-L038-Player-connections-and-disconnections)


## In plain English

When a player's health reaches zero in Rust, several things can happen, and each has a hook. Depending on server settings, the player may first be **wounded**: knocked down and crawling, with a chance to recover or be revived. If they are not wounded, or they bleed out, they **die**: a corpse (a lootable body) appears and the player sees the death screen. After they choose where to come back, they **respawn**: the game creates them again at a spawn point or at a sleeping bag.

Plugins hook into those steps for many reasons. A server might announce kills in chat, count deaths for a scoreboard (see the related project [Kill and death tracking](Academy-P15-Kill-and-death-tracking)), show a short tip after respawn, or move players to a custom spawn. This lesson builds the first and the third: a throttled death notice and a respawn notice.

Two ideas matter before any code:

- **Before and after.** Some hooks fire before the game acts and let you cancel; others fire after and only inform you. Death has both. `OnPlayerDeath` fires before the game finishes the death and treats any non-null return as "cancel". `OnPlayerRespawned` fires after the player is back and returns nothing.
- **Being a good neighbour.** A plugin that only wants to announce a death has no reason to change it. It must return `null` from `OnPlayerDeath`. If it returned a value such as `true` or `false`, it would cancel the death for everybody and break the game for that player and for every other plugin that cares about the event.

## Compatibility and framework notes

This lesson targets **Oxide**. All hooks named here appear in the Oxide hook data. The Oxide documentation does not mark Carbon equivalents, so check the [Carbon hook reference](https://carbonmod.gg/references/hooks/) before you rely on them there.

Names to avoid: `OnPlayerWounded` does not exist. The hook is `OnPlayerWound`. Docs that mention the former are out of date.

Hook signatures used in this lesson, as recorded from the Oxide hook data:

| Hook | Signature | What a return value does |
| --- | --- | --- |
| `OnPlayerDeath` | `object OnPlayerDeath(BasePlayer instance, HitInfo info)` | Any non-null value cancels the death processing: the base death code and the sleeping-bag handler do not run, so no corpse is created. Return `null` to allow. |
| `OnPlayerWound` | `object OnPlayerWound(BasePlayer instance, HitInfo info)` | Any non-null value cancels wounding. Skipped if the player is already wounded. |
| `CanBeWounded` | `object CanBeWounded(BasePlayer instance, HitInfo info)` | Only a `bool` is read: `true` means eligible, `false` means not; other types are ignored. |
| `OnPlayerRecover` | `object OnPlayerRecover(BasePlayer instance)` | Any non-null value prevents recovery. |
| `OnPlayerRecovered` | `void OnPlayerRecovered(BasePlayer instance)` | None. |
| `OnPlayerRespawn` | `(BasePlayer instance, BasePlayer.SpawnPoint spawnPoint)` and `(BasePlayer player, SleepingBag sleepingBag2)` | Return a `BasePlayer.SpawnPoint` or `SleepingBag` of the matching overload to replace where the player spawns; any other value is ignored. |
| `OnPlayerRespawned` | `void OnPlayerRespawned(BasePlayer instance)` | None. |
| `OnEntityDeath` | `void OnEntityDeath(BaseCombatEntity instance, HitInfo info)` | None. Fires after health is zero and the state is dead; it cannot cancel. |

`OnPlayerDeath` is placed after the active-item drop and after the wound check. If the player is wounded instead of killed, `OnPlayerDeath` does not fire at that moment: `OnPlayerWound` does.

> **Unverified:** Game members such as `BasePlayer`, `HitInfo`, `HitInfo.InitiatorPlayer` and `BasePlayer.ChatMessage` come from the game's own assemblies, not from Oxide or Carbon documentation. `InitiatorPlayer` is not listed in the sources used for this course, so confirm that it exists, and what it holds, in your IDE after referencing your server's assemblies.

> **Unverified:** `PrintToChat(text)` comes from the plugin base class and is used in the official Oxide tutorial, but its overloads and exact behaviour were not read for this course. Confirm the signature in your IDE; the safe alternative is the loop with `ChatMessage` from [lesson L031](Academy-L031-Server-broadcasts).

> **Unverified:** The sources used for this course do not say whether `OnPlayerDeath` also fires for non-human players such as scientists or bots, and do not record what happens to a wounded player who later dies. This lesson filters with `player.IsConnected`, an Academy choice, and you should observe your own server before relying on it.

## Step by step

### Step 1: Decide what the plugin may do

Write the rules before the code. This plugin may: print one console line for every death, broadcast a chat line at most once every three seconds, and send each respawning player a private message that includes how many times they died this session. It may not: cancel a death, move a player, or keep data after a player leaves.

### Step 2: Create the file

Create `DeathNotices.cs` in `oxide/plugins` (Carbon: `carbon/plugins`). On Windows (PowerShell):

```powershell
Set-Location "C:\RustServer\oxide\plugins"
New-Item -ItemType File -Name "DeathNotices.cs"
```

On Ubuntu (bash):

```bash
cd ~/rustserver/oxide/plugins
touch DeathNotices.cs
```

### Step 3: Paste and save the example

Paste the code from the next section. The server compiles it when the file is saved.

### Step 4: Cause a death and a respawn

Use a development server and a spare account. Die by any means (a fall is fine) and respawn. Read the console and the chat. Try dying twice within three seconds with two accounts to see the throttle.

### Step 5: Experiment with wounding

If the server has wounding enabled, die and note whether you are wounded first. The first knock-down fires `OnPlayerWound`, not `OnPlayerDeath`. Add a `Puts` line to an `OnPlayerWound` handler (see the fragment below) and compare.

## Complete example

`DeathNotices` is source-reviewed only: not compiled, not executed, not runtime-qualified.

**DeathNotices.cs** (complete file)

```csharp
using System.Collections.Generic;

namespace Oxide.Plugins
{
    [Info("Death Notices", "YourName", "1.0.0")]
    [Description("Announces deaths in chat (throttled) and tells players how many times they died when they respawn.")]
    public class DeathNotices : RustPlugin
    {
        private const float BroadcastCooldownSeconds = 3f;
        private const int MaxNameLength = 24;

        private readonly Dictionary<ulong, int> deathCounts = new Dictionary<ulong, int>();
        private float lastBroadcast = -1000f;

        private object OnPlayerDeath(BasePlayer player, HitInfo info)
        {
            if (player == null || !player.IsConnected)
            {
                return null;
            }

            int count;
            deathCounts.TryGetValue(player.userID, out count);
            deathCounts[player.userID] = count + 1;

            string victim = ShortName(player.displayName);
            BasePlayer killer = info != null ? info.InitiatorPlayer : null;
            string message;

            if (killer != null && killer != player)
            {
                message = $"{victim} was killed by {ShortName(killer.displayName)}.";
            }
            else
            {
                message = $"{victim} died.";
            }

            Puts(message);

            float now = UnityEngine.Time.realtimeSinceStartup;
            if (now - lastBroadcast >= BroadcastCooldownSeconds)
            {
                lastBroadcast = now;
                PrintToChat(message);
            }

            return null;
        }

        private void OnPlayerRespawned(BasePlayer player)
        {
            if (player == null || !player.IsConnected)
            {
                return;
            }

            int count;
            deathCounts.TryGetValue(player.userID, out count);
            player.ChatMessage($"You have respawned. Deaths this session: {count}.");
        }

        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            if (player != null)
            {
                deathCounts.Remove(player.userID);
            }
        }

        private void Unload()
        {
            deathCounts.Clear();
        }

        private static string ShortName(string name)
        {
            if (string.IsNullOrEmpty(name))
            {
                return "someone";
            }

            // Remove angle brackets so the name cannot carry formatting tags.
            string cleaned = name.Replace("<", string.Empty).Replace(">", string.Empty).Trim();

            if (cleaned.Length == 0)
            {
                return "someone";
            }

            return cleaned.Length <= MaxNameLength ? cleaned : cleaned.Substring(0, MaxNameLength);
        }
    }
}
```

The wounding hook is not part of the complete file. A handler for it looks like this (a fragment; `OnPlayerWounded` would be wrong):

*Fragment, not a complete file:*

```csharp
private object OnPlayerWound(BasePlayer player, HitInfo info)
{
    if (player != null)
    {
        Puts($"{player.displayName} was knocked down.");
    }

    // null means: do not interfere. Any other value would cancel the wounding.
    return null;
}
```

## How the code works

**Fields.** `deathCounts` is a **dictionary**, a collection that stores a value for each key; here the key is the player's `userID` (a large whole number named `ulong`) and the value is how many times they died. `lastBroadcast` remembers when the last chat line was sent, starting far in the past so the first death always passes the throttle.

**`OnPlayerDeath(BasePlayer player, HitInfo info)`.** The documented signature has `instance` where this code says `player`; the name is free. The method returns `object` because the hook may return a decision. The first line leaves early when the player is null or not connected; `IsConnected` is also expected to skip computer-controlled characters because they have no network connection (that effect is not documented, see the callout). The next lines increase the player's death count: `TryGetValue` fills `count` with the stored number, or zero if there is none, and the next line stores `count + 1`.

`info.InitiatorPlayer` is the player who caused the damage, if any. `HitInfo` describes one hit. The test `info != null ? info.InitiatorPlayer : null` is the **conditional operator**: use the value after `?` if the test is true, otherwise the value after `:`. Both a null `HitInfo` and a null attacker are handled, because a death by falling or starvation has no attacking player. The message is chosen by whether a different player killed the victim.

**Throttling.** `UnityEngine.Time.realtimeSinceStartup` is the number of seconds since the game started. If at least three seconds have passed since the last broadcast, the code sends `PrintToChat(message)` to everyone and records the time. The console line is always written, so no death is lost from the record. This gives administrators a complete log and players a readable chat.

**`return null;`** is the most important line. It means "I have no opinion; carry on". The death continues, the corpse spawns and every other plugin runs.

**`OnPlayerRespawned(BasePlayer player)`.** Called after the player is back. It tells only that player how many times they died, with `player.ChatMessage(...)`. It returns nothing because the hook has no return behaviour.

**`OnPlayerDisconnected`.** Removes the player's entry so the dictionary does not keep every player who has ever joined. The counts are therefore per session, as the message says.

**`Unload`.** Clears the dictionary so nothing lingers.

**`ShortName`.** Cleans a name before it goes into the chat. It removes the angle brackets `<` and `>` (so a name cannot carry formatting tags), trims spaces at the ends, falls back to "someone" if nothing is left, and cuts the result to 24 characters. A player controls their name, and a very long or tagged one could flood or disguise the chat. It does not remove line breaks or other control characters; [lesson L038](Academy-L038-Player-connections-and-disconnections) shows a `Clean` method that does.

## Expected behavior

If the plugin loads, a death should produce a console line such as "Alex died." or "Alex was killed by Sam." and, if three seconds have passed since the last chat announcement, the same line in chat. After respawning, the player should see a private message with the number of deaths this session. If two deaths occur within three seconds, the second should appear in the console but not in chat. A player who disconnects and returns should see their count start again from zero. Nothing about death itself should change: corpses should still appear and other plugins should still receive the event.

If a death by a hit shows "died" instead of "was killed by", the hit information may not hold the attacker for that kind of damage; check on your server and see Exercise 4.

## Common mistakes

- **Returning `true` or `false` from `OnPlayerDeath`.** Any non-null value cancels the death processing, so no corpse is created. A notification plugin must return `null`.
- **Using `OnPlayerWounded`.** The hook is `OnPlayerWound`. A handler with the wrong name is never called.
- **Expecting `OnPlayerDeath` for a wounded player.** The first knock-down fires `OnPlayerWound`; a message for "players going down" belongs there.
- **No `null` checks.** `info` can be null and `info.InitiatorPlayer` can be null (falls, hunger, bleeding). Always guard before using `killer.displayName`.
- **Sending a private message to a disconnected player.** The `IsConnected` check avoids it.
- **Broadcasting every death.** On a busy server this floods chat. Throttle or batch.
- **Storing dictionary entries forever.** Remove them on disconnect or use a bounded cache.
- **Mixing up the two respawn hooks.** `OnPlayerRespawn` (present tense) fires before and can replace the spawn point; `OnPlayerRespawned` fires after. Choose according to whether you want to change the outcome.

## Troubleshooting

| Symptom | Likely cause | What to do |
| --- | --- | --- |
| No death lines | Hook name or parameter types wrong, or the player was wounded, not killed | Compare with the hook page; test with wounding off |
| No corpse after a death | Another plugin (or yours) returned a non-null value from `OnPlayerDeath` | Check the console for a conflict message; make your plugin return `null` |
| Always "died", never "was killed by" | `InitiatorPlayer` is not what you expect for that damage | Print the hit information while debugging; see the unverified callout |
| Chat shows only some deaths | The three-second throttle at work | Lower `BroadcastCooldownSeconds` or read the console |
| Respawn message missing | The player was not connected at that moment | Check `IsConnected`; test with a real client |
| "conflict between the following plugins" in the console | Two plugins return different non-null values for the same death | Remove the competing return, or see lesson L044 |

## Security considerations

Death handling touches two sensitive things: the outcome of a fight and the text you broadcast to everybody. Both can be abused if written carelessly.

The naive version trusts every name and sends every message:

*Fragment, not a complete file:*

```csharp
private object OnPlayerDeath(BasePlayer player, HitInfo info)
{
    // Naive: unfiltered, unthrottled and returns a non-null value.
    PrintToChat(player.displayName + " was killed by " + info.InitiatorPlayer.displayName);
    return true;
}
```

This is unsafe for four precise reasons. First, `info` or the attacker may be null, so the line throws an exception on a fall death and the hook fails. Second, a player-chosen name is broadcast unfiltered and unlimited, so a long name floods everyone's chat and a name with formatting tags can disguise the message. Third, there is no throttle, so a mass death (for example an explosion) produces a burst of messages. Fourth, `return true` cancels the death for everyone, which is a gameplay-changing decision hidden inside what looks like a message plugin; no corpse would appear and other plugins would not see the death. The safer version in the example guards nulls, shortens names, throttles chat and returns `null`.

If you ever do cancel a death on purpose (for example in a PvE event), make it a documented, configurable feature protected by a permission, log when it fires, and remember that it affects every player. Never use death or respawn hooks to give out rewards without limits: awarding something per death lets a player farm it by dying repeatedly, so combine rewards with cooldowns and per-player limits.

## Performance considerations

`OnPlayerDeath` and `OnPlayerRespawned` fire rarely compared with damage or movement hooks, so the example is cheap. The work it does is a dictionary lookup, string building and, at most once every three seconds, a broadcast to all players. Keep it that way. Do not use the hooks near them that fire constantly to track "is the player alive": `OnPlayerHealthChange` fires on every health change, `OnPlayerTick` and `OnPlayerInput` fire many times per second per player, and `OnEntityDeath` fires for every kind of entity that dies, including barrels and animals. If you need to know about players only, `OnPlayerDeath` is the narrow choice.

String building creates garbage (small objects that the system must later clean up). That is acceptable for a rare event, but do not build strings inside a hook that fires per hit. Finally, remember that everything runs on the main thread: do not write to disk on every death; collect counts and save them on `OnServerSave` and `Unload`, as in lesson L038.

## Practice exercises

1. Change `BroadcastCooldownSeconds` to ten and describe the effect on a ten-player fight.
2. Make the respawn message say "first death" when the count is one and "deaths this session: N" otherwise.
3. Add an `OnPlayerWound` handler (it must return `null`) that prints a console line when a player is knocked down.
4. Find out what else `HitInfo` can tell you about a death. The sources used for this course record only the type name, so open the game's assemblies in your IDE, write down three members of `HitInfo` that you see, pick one you can confirm exists, and print it in the console line.
5. Design (no code needed) how you would count kills per player without listening to any hot hook, and say where you would save the counts.

## Exercise solutions

<details>
<summary>Solution 1</summary>

With a ten-second cooldown at most one death per ten seconds reaches chat, so in a large fight most deaths are missing from chat while the console still has all of them. Players see fewer messages but may think the plugin missed deaths. A better design for large fights is to batch: collect names for a few seconds and send one combined line.

</details>


<details>
<summary>Solution 2</summary>

*Fragment, not a complete file:*

```csharp
string text = count <= 1
    ? "You have respawned. This is your first death this session."
    : $"You have respawned. Deaths this session: {count}.";
player.ChatMessage(text);
```
A count of zero can still appear, for example if the hook also fires for a player's first spawn after joining (the sources used here do not say), so `<= 1` covers both cases. Treat the "first death" wording as a guess to check on your server.

</details>


<details>
<summary>Solution 3</summary>

Use the fragment shown after the complete example. The key points: the name is `OnPlayerWound`, the return type is `object`, and the handler returns `null`. Any other return value cancels the wounding.

</details>


<details>
<summary>Solution 4</summary>

A good answer names a member that you saw in your IDE, states that you confirmed it compiles against your server's assemblies, and does not assume it exists on other Rust versions. The sources used for this course record only `HitInfo` as a parameter type; every member of it is unconfirmed here. The safe method is to open the game's assemblies in your IDE after referencing them (lesson L023), search for `HitInfo` and read its members.

</details>


<details>
<summary>Solution 5</summary>

Do not count in `OnEntityTakeDamage`, which fires on every hit. Count in `OnPlayerDeath`, which fires once per death, and use the attacker when it is a player. Keep counts in a dictionary keyed by `userID`, write them to a data file on `OnServerSave` and `Unload`, and decide on `OnNewSave` whether the counts reset at a wipe. Wounding may add a second path; check whether you want to count knocks as well.

</details>


## Knowledge check

**Question:** What must a plugin that only announces deaths return from `OnPlayerDeath`?

- `true`
- `false`
- `null`
- The killer

<details>
<summary>Show the answer</summary>

**Answer:** `null`

Any non-null value cancels the death processing, so an announcer must return null.

</details>


**Question:** Which is the correct hook for a player being knocked down (wounded)?

- `OnPlayerWounded`
- `OnPlayerWound`
- `OnPlayerKnocked`
- `OnPlayerDeath`

<details>
<summary>Show the answer</summary>

**Answer:** `OnPlayerWound`

`OnPlayerWounded` does not exist. `OnPlayerWound` fires when the player is wounded.

</details>


**Question:** `OnPlayerRespawned` differs from `OnPlayerRespawn` because:

- They are the same hook
- `OnPlayerRespawned` fires after the respawn and returns nothing, while `OnPlayerRespawn` can replace the spawn point
- `OnPlayerRespawned` cancels deaths
- `OnPlayerRespawn` is internal

<details>
<summary>Show the answer</summary>

**Answer:** `OnPlayerRespawned` fires after the respawn and returns nothing, while `OnPlayerRespawn` can replace the spawn point

Past tense means after and informational; the present-tense hook can replace the spawn.

</details>


**Question:** Why does the example throttle the chat broadcast?

- Chat is limited to three messages per day
- A burst of deaths could flood chat, and the console still keeps every death
- `PrintToChat` requires a delay
- Throttling cancels deaths

<details>
<summary>Show the answer</summary>

**Answer:** A burst of deaths could flood chat, and the console still keeps every death

Throttling limits visible noise while keeping a complete record in the console.

</details>


## Further reading

- [Oxide hook index](https://docs.oxidemod.com/hooks/index): look up `OnPlayerDeath`, `OnPlayerWound`, `OnPlayerRespawn` and `OnPlayerRespawned` and read each page.
- [Facepunch wiki: Hooks](https://wiki.facepunch.com/rust/Hooks): the principle that some hooks block, some run after, and some do both.
- [Oxide hook page for OnPlayerConnected](https://docs.oxidemod.com/hooks/player/OnPlayerConnected): an example page with no return behaviour, a contrast to OnPlayerDeath.
- [Oxide plugin guidelines](https://docs.oxidemod.com/guides/developers/plugin-guidelines): guidance on limiting chat output and handling errors.
- [Carbon hook reference](https://carbonmod.gg/references/hooks/): check hooks against Carbon before claiming compatibility.


---

← [L038 Player connections and disconnections](Academy-L038-Player-connections-and-disconnections) | [L040 Damage and combat events](Academy-L040-Damage-and-combat-events) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
