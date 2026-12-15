[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L040 Damage and combat events

| | |
| --- | --- |
| Module | 5 · Hooks and game events |
| Level | Intermediate |
| Time | About 45 minutes |
| Framework | Oxide |

**What you will learn**

- State when OnEntityTakeDamage fires and what a non-null return does
- Write a damage handler that returns early, allocates nothing per hit and throttles its output
- Explain why OnEntityTakeDamage and OnPlayerAttack are hot hooks
- Describe the gameplay and fairness consequences of cancelling or changing damage

**Before you start**

- [L036 Finding and interpreting hook documentation](Academy-L036-Finding-and-interpreting-hook-documentation)
- [L039 Death and respawning](Academy-L039-Death-and-respawning)


## In plain English

Every time something in Rust is hit, whether a player by a rifle, a wall by a pickaxe, a boat by a rocket or a barrel by a fall, the game creates a record of the hit called a **hit info** and applies it to the thing that was hit. The framework announces that moment with a hook before the damage is applied, so plugins can look at the hit and, if they choose, change the result.

The main hook is `OnEntityTakeDamage`. An **entity** is any object in the game world that has a presence: a player, an animal, a wall, a crate. A `BaseCombatEntity` is an entity that can be damaged. The hook is called with the entity that was hit and the `HitInfo` that describes the hit. Because it fires for every hit on every damageable thing, it is one of the busiest hooks on the server.

That is why this lesson is about restraint. Damage code runs hundreds of times a second in a large fight, so a plugin that does anything expensive here slows the whole server. It is also why the lesson separates two questions people mix up:

- **Observing damage** (logging or counting it) is a technical question. Do it cheaply and with limits.
- **Changing damage** (cancelling a hit, reducing it, protecting someone) is a **gameplay decision**. It changes who can win a fight, who is safe, and what the server's rules mean. A server owner should choose it deliberately, document it, and never let it happen as a side effect of a plugin that was meant to count hits.

## Compatibility and framework notes

This lesson targets **Oxide**. The Oxide hook data lists several variants of the hook; one has a `BaseCombatEntity` first parameter and another a `BasePlayer` first parameter. The Facepunch wiki shows `object OnEntityTakeDamage(BaseCombatEntity hitEntity, HitInfo info)`. Oxide does not mark which hooks Carbon provides, so check the [Carbon hook reference](https://carbonmod.gg/references/hooks/) before using the hook there.

Facts from the sources used for this course that matter for this lesson:

| Item | Detail |
| --- | --- |
| Signature (non-players) | `object OnEntityTakeDamage(BaseCombatEntity entity, HitInfo hitInfo)`, called through an internal wrapper that excludes players and livestock animals; extra direct overloads exist for some entity types |
| Signature (players) | A variant with a `BasePlayer` first parameter, called from internal player-attack and player-hurt paths |
| Return value | Any non-null value blocks the damage. The wiki example returns `false` to block damage to boats. `null` lets damage proceed. |
| Docs note | You may instead change the `HitInfo` to alter damage, and zero damage is fine; but if you do not return non-null, the client still shows a damage indicator for players |
| Player path | Called only after the server has initialised, skips dead players and NPC players |
| `OnEntityDeath` | `void OnEntityDeath(BaseCombatEntity instance, HitInfo info)`: fires after health is zero, no return, cannot cancel |
| `OnPlayerAttack` | `object OnPlayerAttack(BasePlayer attacker, HitInfo info)`: any non-null cancels the attack processing. The page lists a melee object first for melee attacks, but the real call passes the owning player. |

> **Unverified:** Game members such as `BaseCombatEntity`, `HitInfo`, `HitInfo.InitiatorPlayer` and `HitInfo.damageTypes.Total()` come from the game's own assemblies, not from Oxide or Carbon documentation. `InitiatorPlayer` and `damageTypes.Total()` are not recorded in the sources used for this course. Confirm names and signatures in your IDE after referencing your server's assemblies.

> **Unverified:** Whether a plugin method declared with a `BaseCombatEntity` first parameter is also called when the target is a player is inferred from the wiki's example and from the way the framework matches arguments by type; the sources list the player variant separately. If your log shows no player hits, test the `BasePlayer` variant instead (declare only one of them).

## Step by step

### Step 1: Decide what to record

Write the rule first: "Record player-versus-player damage, at most one line per victim every five seconds, with the total damage and the number of hits since the last line." This rule protects the console and the CPU at the same time.

### Step 2: Create the file

Create `DamageLog.cs` in `oxide/plugins` (Carbon: `carbon/plugins`). On Windows (PowerShell):

```powershell
Set-Location "C:\RustServer\oxide\plugins"
New-Item -ItemType File -Name "DamageLog.cs"
```

On Ubuntu (bash):

```bash
cd ~/rustserver/oxide/plugins
touch DamageLog.cs
```

### Step 3: Paste and save

Paste the code from the next section and save. Watch the console for a compile message.

### Step 4: Create hits safely

On a development server use two spare accounts. Hit one with a harmless tool such as a rock. Hit repeatedly and observe that the console prints a line, then waits about five seconds before the next summary.

### Step 5: Count the cost

If your console starts printing messages that begin "Calling 'OnEntityTakeDamage' on 'DamageLog v1.0.0' took", the hook is slow on your server. Read the numbers; they are a measurement, unlike the Academy's estimate that the hook is hot.

## Complete example

`DamageLog` ignores everything except player-versus-player damage, summarises hits per victim and clears its state when players leave. It never returns a value other than `null`, so it cannot change any fight. It is source-reviewed only: not compiled, not executed, not runtime-qualified. It supports the related project [Kill and death tracking](Academy-P15-Kill-and-death-tracking).

**DamageLog.cs** (complete file)

```csharp
using System.Collections.Generic;
using System.Text;

namespace Oxide.Plugins
{
    [Info("Damage Log", "YourName", "1.0.0")]
    [Description("Logs player-versus-player damage as throttled summaries. It never changes or cancels damage.")]
    public class DamageLog : RustPlugin
    {
        private const float LogIntervalSeconds = 5f;
        private const int MaxTrackedVictims = 500;

        private class Pending
        {
            public float Total;
            public int Hits;
            public float LastLogged;
        }

        private readonly Dictionary<ulong, Pending> pending = new Dictionary<ulong, Pending>();

        private object OnEntityTakeDamage(BaseCombatEntity entity, HitInfo hitInfo)
        {
            if (hitInfo == null)
            {
                return null;
            }

            BasePlayer victim = entity as BasePlayer;
            if (victim == null)
            {
                return null;
            }

            BasePlayer attacker = hitInfo.InitiatorPlayer;
            if (attacker == null || attacker == victim)
            {
                return null;
            }

            float now = UnityEngine.Time.realtimeSinceStartup;

            Pending state;
            if (!pending.TryGetValue(victim.userID, out state))
            {
                if (pending.Count >= MaxTrackedVictims)
                {
                    pending.Clear();
                }

                state = new Pending { LastLogged = now - LogIntervalSeconds };
                pending[victim.userID] = state;
            }

            state.Total += hitInfo.damageTypes.Total();
            state.Hits++;

            if (now - state.LastLogged >= LogIntervalSeconds)
            {
                Puts($"{Safe(attacker.displayName)} damaged {Safe(victim.displayName)}: {state.Total:F1} damage in {state.Hits} hit(s).");
                state.Total = 0f;
                state.Hits = 0;
                state.LastLogged = now;
            }

            return null;
        }

        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            if (player != null)
            {
                pending.Remove(player.userID);
            }
        }

        private void Unload()
        {
            pending.Clear();
        }

        // Player names are chosen by players: drop control characters and cap the length.
        private static string Safe(string text)
        {
            if (string.IsNullOrEmpty(text))
            {
                return string.Empty;
            }

            StringBuilder builder = new StringBuilder();
            foreach (char c in text)
            {
                if (builder.Length >= 32)
                {
                    break;
                }

                if (!char.IsControl(c))
                {
                    builder.Append(c);
                }
            }

            return builder.ToString();
        }
    }
}
```

## How the code works

**The class `Pending`.** It holds three numbers per victim: the damage added up since the last line, the number of hits, and the time of the last line. `private class` keeps it inside this plugin.

**The dictionary.** `pending` maps a victim's `userID` to its `Pending` record. A dictionary lookup takes about the same time no matter how many players are stored, which is what you want in a hot hook.

**Early returns.** Look at the order of the first three tests, because the order is the performance design. The cheapest and most common rejections come first: no hit information, then a target that is not a player (every barrel, animal and wall that is hit leaves here), then a hit without a player attacker or a self-hit (falls, fire, starvation and explosions without an owner leave here). The hook is called for every hit on everything, but only player-versus-player hits reach the rest of the code. `entity as BasePlayer` is a **safe cast**: it gives the object as a `BasePlayer` if it is one, and null if it is not.

**No logging, no allocation per hit.** The code creates a new `Pending` object only the first time a victim is seen. For every later hit it only adds numbers. It prints at most once per victim every five seconds (the first hit prints immediately because `LastLogged` starts a full interval in the past).

**The bound.** `MaxTrackedVictims` stops the dictionary from growing without limit. If it ever holds 500 victims, it is cleared. For this beginner plugin that is simple and safe; a more careful plugin would remove only the oldest entries.

**`return null;`** at every exit. The plugin observes. It never blocks and never changes a hit.

**`OnPlayerDisconnected` and `Unload`.** Remove entries when a player leaves or the plugin is unloaded, so nothing is left behind.

**`Safe`.** Names are chosen by players, so the log line passes each name through this small method, which drops control characters such as line breaks and cuts the name to 32 characters. It runs only on the rare path that actually prints, not on every hit.

## Expected behavior

If the plugin loads, a hit from one player on another should print a line such as "Sam damaged Alex: 12.0 damage in 1 hit(s)." immediately, and then a later line no sooner than five seconds afterward, summarising the hits in between. Hitting animals, walls, barrels and yourself should print nothing. Fall damage and other damage with no attacker should print nothing. A fight between two players should not be changed by the plugin: damage should be applied exactly as without it, and the usual damage indicator should appear.

If nothing prints for player hits, the declared parameter type may not match the player variant on your server; see the callout in the compatibility section. That is an expectation to check, not a tested result.

## Common mistakes

- **Cancelling damage when you meant to log it.** Writing `return false;` in a logging hook makes the target invulnerable to everything that reaches your code. In `OnEntityTakeDamage` any non-null value blocks the hit; `false` is not a polite "no comment".
- **Doing expensive work first.** Loops, LINQ, string building and file writes before the cheap tests slow every hit on the server.
- **Printing every hit.** A fight produces hundreds of hits; unthrottled printing floods the console and the log files.
- **Forgetting null checks.** `hitInfo` can be missing and the attacker can be missing (falls, fire).
- **Holding objects after the hit.** Storing `BasePlayer` references in a list keeps destroyed objects alive and causes errors; store `userID` numbers.
- **Unbounded dictionaries.** Without removal on disconnect or a size cap, memory grows with every new victim.
- **Assuming the page and the call agree.** For `OnPlayerAttack` the page lists a melee object, but plugins receive the owning player first.
- **Mixing hooks.** `OnEntityDeath` cannot cancel anything. Use it only for after-the-fact reactions.

## Troubleshooting

| Symptom | Likely cause | What to do |
| --- | --- | --- |
| No lines for player hits | The parameter type does not match the call that fires for players | Check the hook page variants; test one declaration at a time |
| Lines for every hit | The throttle check is missing or the dictionary was cleared on each call | Re-read the `now - state.LastLogged` test |
| Players cannot be hurt | Some plugin returns non-null from the hook | Search your plugins for `OnEntityTakeDamage`; read console conflict messages |
| Console warnings that the hook "took" many milliseconds | Work is done on every hit | Move work behind earlier returns or onto a timer |
| Compile error about `Total` or `InitiatorPlayer` | A member name differs in your game version | Check the type in your IDE; see the unverified callout |
| Damage indicator still shows after you changed damage | Documented behaviour: without a non-null return the client still gets one | Decide whether that matters; do not cancel just to hide it |

## Security considerations

Damage hooks sit in the middle of PvP, so what a plugin does here changes fairness. There are two separate risks: abuse of the plugin's output, and abuse of the plugin's power.

**The naive logger.** This version writes a line for every hit, with the names exactly as typed:

*Fragment, not a complete file:*

```csharp
private object OnEntityTakeDamage(BaseCombatEntity entity, HitInfo hitInfo)
{
    // Naive: logs every hit on every entity, with unfiltered player-controlled names.
    Puts("Damage to " + entity + " by " + hitInfo.InitiatorPlayer.displayName);
    return null;
}
```

It is unsafe in specific ways. It throws an exception when `InitiatorPlayer` is null (a fall), and each exception is itself written to the log. A player who wants to bury the log (or fill the disk) can cause thousands of hits per minute, for example by firing a fast weapon at a wall, and every one becomes a log line. Names are player-controlled, so line breaks in a name can fake log lines. The safer version filters early, summarises, throttles and bounds its state.

**The power to cancel.** Returning any non-null value from `OnEntityTakeDamage` blocks the damage. That power is useful for legitimate server rules such as a PvE server, a new-player grace period or protecting an event NPC. It also has consequences you must think through before using it:

*Fragment, not a complete file:*

```csharp
private object OnEntityTakeDamage(BaseCombatEntity entity, HitInfo hitInfo)
{
    BasePlayer victim = entity as BasePlayer;
    if (victim != null && protectedIds.Contains(victim.userID))
    {
        // Gameplay decision: this player cannot be hurt at all.
        return true;
    }

    return null;
}
```

In a PvP game this makes the protected player impossible to kill. Ask: who is on the list, who can change the list, can the protection be used to attack others from safety, does it expire, and do other players know the rule? The check is cheap, but the decision is not. Treat such rules as server policy, put them behind a permission or a configuration the owner controls, state them in the plugin description, and log each time the rule fires. Do not hide protection in a plugin that claims to be a logger.

Changing the amount of damage works the same way: it is a rule change for every fight. The Oxide docs say you may modify the `HitInfo`; the sources used for this course do not list which members to change, so this lesson does not teach it.

Finally, the Academy teaches how hooks work so you can build fair server features. It does not teach using hooks or damage data to gain an unfair advantage in play, to hide actions from administrators, or to bypass a server's protections.

## Performance considerations

`OnEntityTakeDamage` is one of the hottest hooks in the game. The Academy estimates that it fires for every hit on every damageable entity, which in a base raid or a large fight can be many per second, and the hook list marks it hot. `OnPlayerAttack` fires per attack, `OnWeaponFired` per shot and `OnEntityKill` for every removal, so combine none of them casually. The documentation itself carries no performance advice; this ranking is the Academy's reading of where the hooks are injected.

Practical rules, all used in the example:

1. **Return as early as possible**, using the cheapest test first.
2. **Allocate nothing per hit.** No new lists, strings or closures on the common path. The example allocates only once per victim.
3. **Do not log per hit.** Writing a console line has a real cost and each line is also written to a file.
4. **Keep state small and bounded**, keyed by numbers rather than objects, and remove it on disconnect.
5. **No LINQ, no searching through all players, no file or web calls** in the hook. Hand heavy work to a timer or to a later save point.
6. **Do not implement the hook unless you need it.** Oxide calls only hooks that your plugin declares, so not declaring it costs nothing.

If the hook has to do something heavier, record the event in a small structure and process it on a timer. Remember that hooks and timers share the main thread, so a heavy timer is still heavy.

## Practice exercises

1. Change `LogIntervalSeconds` to two and describe in one sentence what a player sees in the console during a long fight.
2. Add the victim's current health to the summary line, using a member you confirm in your IDE.
3. Add an `OnEntityDeath(BaseCombatEntity entity, HitInfo info)` handler that prints a line only when the entity is a player. Make sure it returns nothing.
4. Rewrite the naive logger from the Security section in four small steps, naming what each step prevents.
5. A server owner asks for a plugin that makes new players immune to damage for ten minutes. List at least five questions you would ask before writing it, and explain which of them are gameplay decisions rather than technical ones.

## Exercise solutions

<details>
<summary>Solution 1</summary>

Each victim produces at most one summary every two seconds, so during a long fight the console receives more lines but each one summarises fewer hits. The cost per hit is unchanged; only the number of lines changes. A lower interval gives more detail and more noise.

</details>


<details>
<summary>Solution 2</summary>

Add one value to the log line after confirming the member's exact name in your IDE. A typical answer reads the victim's `health` (treated as a standard member in this course) and formats it with `:F0`:

*Fragment, not a complete file:*

```csharp
Puts($"{attacker.displayName} damaged {victim.displayName}: {state.Total:F1} damage in {state.Hits} hit(s). Health now {victim.health:F0}.");
```
At the moment the hook runs the damage has not been applied yet, so the number shown is the health before the hit. Say this in your own description.

</details>


<details>
<summary>Solution 3</summary>

*Fragment, not a complete file:*

```csharp
private void OnEntityDeath(BaseCombatEntity entity, HitInfo info)
{
    BasePlayer victim = entity as BasePlayer;
    if (victim == null)
    {
        return;
    }

    Puts($"{victim.displayName} died (entity death hook).");
}
```
The hook has no return behaviour, so it is `void`. It fires for every entity that dies, so the player test must come first.

</details>


<details>
<summary>Solution 4</summary>

Step 1: guard `hitInfo` and the attacker so a fall cannot throw. Step 2: return when the target is not a player, so barrels and walls cost almost nothing. Step 3: keep one record per victim and summarise instead of printing every hit, which stops log flooding. Step 4: bound the dictionary and clear it on disconnect, which stops unlimited memory use. The final method looks like the complete example.

</details>


<details>
<summary>Solution 5</summary>

Some questions: Does immunity end when the player attacks someone? Does it apply to fall damage, fire and explosions, or only to other players? What happens to the timer on disconnect and reconnect? Can the player use immunity to attack others safely? Does immunity need to be announced to others? Who may grant or remove it? How is it logged? Technical questions are about timers, storage and cost. Gameplay decisions are all questions about who is protected from what, for how long, and whether attacking ends it, because they decide whether a fight is fair. The owner must decide these, not the plugin author alone.

</details>


## Knowledge check

**Question:** What does returning a non-null value from `OnEntityTakeDamage` do?

- Doubles the damage
- Nothing; it is ignored
- Blocks the damage (the wiki example returns false to block)
- Heals the entity

<details>
<summary>Show the answer</summary>

**Answer:** Blocks the damage (the wiki example returns false to block)

For this hook any non-null value blocks the damage; null lets it proceed.

</details>


**Question:** Why must the first lines of an `OnEntityTakeDamage` handler be cheap rejections?

- To make the code look short
- The hook fires for every hit on every damageable entity, so most calls must leave immediately
- Because the compiler requires it
- Because players read the code

<details>
<summary>Show the answer</summary>

**Answer:** The hook fires for every hit on every damageable entity, so most calls must leave immediately

The hook is hot; work done on every call multiplies by the number of hits.

</details>


**Question:** Which statement about cancelling damage is correct?

- It is a purely technical choice with no effect on players
- It is a gameplay decision that changes who can win fights and should be documented and controlled
- It is always allowed on every server rule set
- It only affects the console

<details>
<summary>Show the answer</summary>

**Answer:** It is a gameplay decision that changes who can win fights and should be documented and controlled

Blocking damage changes PvP fairness, so the server owner should decide it deliberately.

</details>


**Question:** `OnEntityDeath` returns `void`. What does that tell you?

- It can cancel the death
- It only notifies; it cannot cancel or change the death
- It fires before damage
- It only fires for players

<details>
<summary>Show the answer</summary>

**Answer:** It only notifies; it cannot cancel or change the death

The hook fires after health is zero, with no return behaviour.

</details>


## Further reading

- [OnEntityTakeDamage hook page](https://docs.oxidemod.com/hooks/entity/OnEntityTakeDamage): the variants, the return rule and the note about the damage indicator.
- [Facepunch wiki: Hooks](https://wiki.facepunch.com/rust/Hooks): the publisher's example of this hook returning `false` to block damage to boats.
- [Oxide hook index](https://docs.oxidemod.com/hooks/index): find `OnEntityDeath`, `OnPlayerAttack` and the other combat hooks.
- [Oxide plugin guidelines](https://docs.oxidemod.com/guides/developers/plugin-guidelines): guidance on minimising expensive operations and avoiding blocking work.
- [Carbon hook reference](https://carbonmod.gg/references/hooks/): confirm the hook and its signature on Carbon.


---

← [L039 Death and respawning](Academy-L039-Death-and-respawning) | [L041 Items and inventory events](Academy-L041-Items-and-inventory-events) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
