[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L064 Health, hunger and hydration

| | |
| --- | --- |
| Module | 8 · Gameplay modifications |
| Level | Intermediate |
| Time | About 40 minutes |
| Framework | Oxide |

**What you will learn**

- Read a player's current and maximum health and restore health in a bounded, cooldown-protected way
- Explain what the metabolism hooks OnRunPlayerMetabolism and OnPlayerMetabolize do and why they are performance-sensitive
- Explain what OnPlayerHealthChange returns and why cancelling it is risky
- Recognise which hunger and hydration members are unverified and how to confirm them in your own IDE
- Add configuration limits and a cooldown so a healing command cannot be abused

**Before you start**

- [L054 Configuration classes](Academy-L054-Configuration-classes)
- [L063 Player objects](Academy-L063-Player-objects)
- [L045 Permission registration](Academy-L045-Permission-registration)


## In plain English

A Rust player has several numbers that describe their body. **Health** is how much damage they can still take: at zero they die. **Hunger** and **hydration** are two more numbers that the game lowers over time as the character gets hungry and thirsty, and raises when the player eats and drinks. Together with other values such as temperature and bleeding, the game groups them as the player's **metabolism**, meaning the system that updates these body values as time passes.

Plugins that touch these numbers are very common on servers. Examples: a `/heal` command that a donor rank may use once a minute, a starter kit that fills the player's food bars, a "safe zone" that stops hunger, or an event that restores everyone's health at the end of a round. They are also some of the easiest plugins to turn into an exploit, because a number that a player can influence (an amount typed after a command, a value from a configuration file) can be negative, enormous, or typed at a fast rate.

This lesson teaches the principle first: **read the value, decide what the allowed change is, apply a bounded change, and rate-limit the command**. It then shows what the sources behind this course confirm about Rust's health and metabolism features, and is open about what they do not confirm. For health the confirmed members are `health`, `MaxHealth()`, `Heal(float)`, `Hurt(float)` and `IsAlive()`. For hunger and hydration the exact member names are **not** confirmed by those sources, so those parts are labelled unverified, and you will learn how to look the names up in your own editor instead of trusting a lesson (or a forum post) that may be out of date.

A **float** in C# is a number that can have a decimal part, for example `62.5`. Health is a float, so a player can have 62.5 health. A **method** such as `Heal(20f)` is a named action you call, with its input in brackets. The `f` after the number tells C# the number is a float.

## Compatibility and framework notes

This lesson targets **Oxide** in the Oxide-style dialect and is expected to load on Carbon as well, source-reviewed only. Nothing here was compiled or run.

- Hooks used or described: `OnRunPlayerMetabolism(PlayerMetabolism instance, BaseCombatEntity ownerEntity, float delta)`, `OnPlayerMetabolize(PlayerMetabolism instance, BaseCombatEntity ownerEntity, float delta)` and `OnPlayerHealthChange(BasePlayer instance, float oldvalue, float newvalue)`. The signatures and return rules come from the Oxide hook data (see the Oxide hook index). Whether each exists, with the same parameters, in Carbon is **unverified**; Oxide's documentation does not mark Carbon equivalents.
- Return rules differ per hook. For `OnRunPlayerMetabolism`, any non-null return skips the game's own metabolism update for that call. For `OnPlayerHealthChange`, any non-null return skips the game's base handling of the health change. For `OnPlayerMetabolize`, nothing you return matters (it runs after the update).
- Commands, permissions and configuration use the same Oxide API as earlier lessons. On Carbon the administrator commands are `c.grant` and `c.reload`.

> **Unverified:** Game members such as `BasePlayer.health`, `MaxHealth()`, `Heal(float)`, `Hurt(float)`, `IsAlive()` and the members of `PlayerMetabolism` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

> **Unverified:** The names of the hunger, hydration, temperature and bleeding values inside `PlayerMetabolism` are not confirmed by the sources used for this course. This lesson therefore shows them only in clearly labelled fragments, never in the complete example.

> **Note:** The behaviour of `Heal(float)` at the maximum (does it clamp, ignore, or exceed?) was not confirmed either. The complete example never asks for more than the missing health so that its result does not depend on that answer.

## Step by step

### Part A: install and try the example

1. Create `SafeHeal.cs` with exactly that capitalisation and paste in the code from the "Complete example" section.
2. Copy it into your plugin folder.

   Windows (PowerShell), Oxide:

   ```powershell
   Copy-Item .\SafeHeal.cs "C:\rustserver\oxide\plugins\SafeHeal.cs"
   ```

   Ubuntu (bash), Oxide:

   ```bash
   cp ./SafeHeal.cs ~/rustserver/oxide/plugins/SafeHeal.cs
   ```

   Use `carbon/plugins` instead on Carbon.
3. Oxide creates a configuration file the first time the plugin loads: `oxide/config/SafeHeal.json` (Carbon: `carbon/configs/SafeHeal.json`). Open it and look at the three settings.
4. Grant the permission to yourself in the server console (replace the id with your SteamID64):

   ```text
   oxide.grant user 76561198000000000 safeheal.use
   ```

   On Carbon: `c.grant user 76561198000000000 safeheal.use`.
5. Join the server, take a little damage (a fall from a small height is enough), and type `/heal`. Type it again at once to see the cooldown message.
6. Change `MaxHealPerUse` in the configuration file to `5`, then reload the plugin with `oxide.reload SafeHeal` (Carbon: `c.reload SafeHeal`) and heal again.

### Part B: explore the metabolism type in your editor

7. With your server's assemblies referenced (see [L023](Academy-L023-Assemblies-and-project-references)), create a scratch file outside the server folder and type `PlayerMetabolism` inside a class. Your editor should offer the type. Use "Go to definition" and read the member list.
8. Write down the exact names and types for the values you care about (hunger, hydration, temperature, bleeding). Treat your notes as valid for this Rust build only. They can change at any monthly update.
9. Never copy the assembly files or the decompiled text into a repository or a support message. Browse them locally and write your own notes.

## Complete example

**SafeHeal.cs** (complete file)

```csharp
using System;
using System.Collections.Generic;

namespace Oxide.Plugins
{
    [Info("Safe Heal", "WildCat Studio", "1.0.0")]
    [Description("A bounded, cooldown-protected /heal command that teaches safe health changes.")]
    public class SafeHeal : RustPlugin
    {
        private const string PermUse = "safeheal.use";

        private Settings settings = new Settings();
        private readonly Dictionary<ulong, DateTime> lastUse = new Dictionary<ulong, DateTime>();

        private class Settings
        {
            public float MaxHealPerUse = 25f;
            public int CooldownSeconds = 60;
            public bool AllowWhenAlreadyFull = false;
        }

        protected override void LoadDefaultConfig()
        {
            settings = new Settings();
            PrintWarning("Created default configuration.");
        }

        protected override void SaveConfig()
        {
            Config.WriteObject(settings);
        }

        private void Init()
        {
            permission.RegisterPermission(PermUse, this);
        }

        private void Loaded()
        {
            try
            {
                settings = Config.ReadObject<Settings>();
            }
            catch (Exception ex)
            {
                PrintWarning("Configuration could not be read, using defaults: " + ex.GetType().Name);
                PrintWarning("To fix it: check the plugin configuration file with a JSON validator (look for a missing comma, quote or bracket), then reload the plugin.");
                settings = new Settings();
            }

            if (settings == null) settings = new Settings();

            // Clamp every value an administrator could mistype.
            if (settings.MaxHealPerUse < 1f) settings.MaxHealPerUse = 1f;
            if (settings.MaxHealPerUse > 100f) settings.MaxHealPerUse = 100f;
            if (settings.CooldownSeconds < 5) settings.CooldownSeconds = 5;
            if (settings.CooldownSeconds > 3600) settings.CooldownSeconds = 3600;
        }

        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            if (player == null) return;
            lastUse.Remove(player.userID);
        }

        private void Unload()
        {
            lastUse.Clear();
        }

        [ChatCommand("heal")]
        private void CmdHeal(BasePlayer player, string command, string[] args)
        {
            if (player == null) return;

            if (!permission.UserHasPermission(player.UserIDString, PermUse))
            {
                player.ChatMessage("You do not have permission to use /heal.");
                return;
            }

            if (!player.IsAlive())
            {
                player.ChatMessage("You cannot heal right now.");
                return;
            }

            DateTime last;
            if (lastUse.TryGetValue(player.userID, out last))
            {
                double waited = (DateTime.UtcNow - last).TotalSeconds;
                if (waited < settings.CooldownSeconds)
                {
                    int remaining = (int)Math.Ceiling(settings.CooldownSeconds - waited);
                    player.ChatMessage("Please wait " + remaining + " more second(s).");
                    return;
                }
            }

            float current = player.health;
            float maximum = player.MaxHealth();
            float missing = maximum - current;

            if (missing <= 0f && !settings.AllowWhenAlreadyFull)
            {
                player.ChatMessage("You are already at full health.");
                return;
            }

            // The amount is decided by us, never by the player's input.
            float amount = Math.Min(missing, settings.MaxHealPerUse);
            if (amount <= 0f) amount = 0f;

            // Record the use before changing anything, so an error cannot allow a second free heal.
            lastUse[player.userID] = DateTime.UtcNow;

            player.Heal(amount);
            player.ChatMessage("Healed by " + amount.ToString("0") + ". Health: " + player.health.ToString("0") + " / " + maximum.ToString("0"));
            Puts(player.displayName + " (" + player.UserIDString + ") used /heal for " + amount.ToString("0"));
        }

        [ChatCommand("vitals")]
        private void CmdVitals(BasePlayer player, string command, string[] args)
        {
            if (player == null) return;
            player.ChatMessage("Health: " + player.health.ToString("0") + " / " + player.MaxHealth().ToString("0"));
        }
    }
}
```

The complete example deliberately does not touch hunger or hydration, because their member names are unconfirmed here. The next fragments show how a plugin would react to those systems, in the form the hook data confirms.

*Fragment, not a complete file:*

```csharp
// Signature confirmed from the Oxide hook data.
// Returning null (or nothing) lets the game's own metabolism update run.
private object OnRunPlayerMetabolism(PlayerMetabolism instance, BaseCombatEntity ownerEntity, float delta)
{
    // This hook runs very often. Keep the body tiny. Do not log here.
    return null;
}
```

*Fragment, not a complete file:*

```csharp
// UNVERIFIED: this course did not confirm the hunger and hydration member names,
// so no member names are written below. Confirm them in your own IDE first.
private void OnPlayerMetabolize(PlayerMetabolism instance, BaseCombatEntity ownerEntity, float delta)
{
    // Example of the idea only: read a value from `instance`, compare it with a limit,
    // and set a corrected value. The names of those values must be confirmed first.
}
```

## How the code works

### The settings class and configuration

`Settings` is a small class that holds the three values an administrator may tune: the largest heal in one use, the cooldown in seconds and whether the command may run at full health. A **class** groups related values under one name. The line `private Settings settings = new Settings();` creates one with the default values written in the class (25 health, 60 seconds, false).

`LoadDefaultConfig` is a method Oxide calls when the plugin has no configuration file yet; here it stores a fresh default `Settings` object. Oxide then calls `SaveConfig`, which the plugin overrides to write that object to disk, so an administrator has a file to edit (the pattern from [L055](Academy-L055-Default-configuration-generation)). `Loaded` reads the file back with `Config.ReadObject<Settings>()`. That call can fail if the JSON file is damaged, so it sits inside `try { ... } catch (Exception ex) { ... }`: if reading fails the plugin warns and falls back to defaults rather than refusing to load. A damaged file is described in [L058](Academy-L058-Malformed-configuration-recovery).

Then the code **clamps** the values: it forces each number into an allowed range. A cooldown of `0` or `-5` becomes `5`, a heal of `100000` becomes `100`. Clamping is the habit this lesson most wants you to take away: never trust a number from a file, an argument or another plugin.

### The command

`CmdHeal` follows a fixed order. It checks the caller exists, checks the permission, checks the player is alive, checks the cooldown, and only then calculates the heal.

The cooldown uses a dictionary from player id to the last time they used the command. `DateTime.UtcNow` is the current clock time in a form that does not depend on the server's time zone. `TryGetValue` looks the id up without throwing if it is missing. If less than `CooldownSeconds` have passed, the player is told how long to wait and the method returns.

Health arithmetic comes next. `player.health` is the current value, `player.MaxHealth()` is the highest the player may have, and their difference is how much is missing. `Math.Min(missing, settings.MaxHealPerUse)` takes the smaller of the two numbers, so the heal can never exceed either the missing amount or the limit set by the administrator. Because the amount never exceeds what is missing, the code does not depend on what `Heal` does when asked for too much.

The line that records the time comes **before** `player.Heal(amount)`. If anything went wrong after the heal, the cooldown would still be set. This ordering, "mark first, then reward", is the simplest defence against free repeats.

The final lines send a message and write a console log line. Logging every use gives you an audit trail if a player complains or an exploit is suspected.

### Cleanup

`OnPlayerDisconnected` removes the player's cooldown entry so the dictionary does not grow forever, and `Unload` clears it. A side effect: reloading the plugin resets everyone's cooldown. That is acceptable for a short cooldown. For long cooldowns, save the times to a data file ([L059](Academy-L059-Persistent-player-data)).

### The two hook fragments

`OnRunPlayerMetabolism` runs before the game's own update of the player's body values, and returning any value other than null skips that update. This is powerful, and this is why it is dangerous: a plugin that returns non-null for every player would stop hunger, thirst and other body processes from updating at all, including processes the plugin author did not think about. If you only want to change one value, change that value and return null.

`OnPlayerMetabolize` runs after the update and its return value is ignored, which makes it the safer place to correct a value.

Both are called repeatedly for every player. Even an empty method has a small cost, because Oxide must call it each time.

## Expected behavior

If the plugin loads you should see the plugin name in the server console, and `oxide/config/SafeHeal.json` is expected to appear with the three settings. A player with the `safeheal.use` permission who types `/heal` while hurt is expected to see "Healed by N" where N is at most `MaxHealPerUse`, followed by their new health. Typing `/heal` again within the cooldown is expected to answer "Please wait N more second(s)". At full health with the default setting the command is expected to answer "You are already at full health" and not start the cooldown. A player without the permission is expected to be refused. Each successful use is expected to add one console line with the player's name and id.

`/vitals` is expected to print current and maximum health for any player.

## Common mistakes

| Mistake | Symptom | Fix |
| --- | --- | --- |
| Letting the player type the amount (`/heal 99999`) | A single command restores or kills far beyond what you intended | Decide the amount in code and clamp it |
| Using `Hurt` with a value from player input | A negative number may heal, or a huge number may kill | Never pass unvalidated numbers to `Hurt` |
| Returning `false` from `OnRunPlayerMetabolism` believing it means "no change" | Hunger, thirst and other updates stop for every player | Return null to leave the game alone; only non-null skips the update |
| Cancelling `OnPlayerHealthChange` for everyone | Health no longer updates correctly, with side effects that are hard to trace | Return null unless you have a precise, tested reason |
| Writing `0.5` where a float is expected without `f` in some places | Compile error about converting double to float | Write `0.5f` for float values |
| Forgetting to register the permission | The command works for nobody or the log shows a missing registration warning | Call `permission.RegisterPermission` in `Init` |
| Reading config in `Init` | Values missing because the file has not finished loading | Read it in `Loaded` or `OnServerInitialized` |
| Treating community member names as certain | Compile error after a Rust update | Confirm every game member in your own IDE |

## Troubleshooting

- **`/heal` says I lack permission.** Run `oxide.grant user <id> safeheal.use` (Carbon: `c.grant`). Permissions are checked as lower-case text.
- **`/heal` always says "already at full health".** The player's health equals the maximum. Take damage first, or set `AllowWhenAlreadyFull` to `true` in the configuration file and reload.
- **The cooldown seems longer than the file says.** The code raises small values: `CooldownSeconds` is forced to at least 5 and at most 3600.
- **The configuration file is not where I expected.** Oxide writes `oxide/config/SafeHeal.json`; Carbon uses `carbon/configs/`.
- **Compile error on `Heal` or `MaxHealth`.** A Rust update may have changed the member. Check the current type in your editor.
- **Metabolism fragment will not compile.** The fragments are not complete files. The second one in particular contains no confirmed member names on purpose.

## Security considerations

### The naive version

*Fragment, not a complete file:*

```csharp
// UNSAFE: do not use.
[ChatCommand("sethealth")]
private void CmdSetHealth(BasePlayer player, string command, string[] args)
{
    player.health = float.Parse(args[0]);
}
```

Why this is unsafe:

- **No permission check.** Any player can make themselves immortal, or kill themselves or, with a variation, other players.
- **`float.Parse` on raw text.** An empty command throws an error; the text `NaN` or `Infinity` may parse into values that break later arithmetic; `-5` could kill instantly; a huge value may exceed any sensible maximum.
- **No cooldown.** A script on the player's side can send the command many times per second.
- **No log.** You cannot tell afterwards who did what.

### The safer version

`SafeHeal` decides the amount itself, caps it by an administrator-controlled setting, clamps that setting when loaded, requires a permission, records a cooldown before applying the change and logs each use. If you need a command that takes a number from an administrator, use `float.TryParse`, reject `NaN` and infinities with `float.IsNaN` and `float.IsInfinity`, and clamp the result to a documented range, as described in [L050](Academy-L050-Arguments-and-input-validation).

Further rules:

- **Do not cancel hooks you do not need to cancel.** Returning a non-null value from `OnPlayerHealthChange` or `OnRunPlayerMetabolism` removes the game's own processing for that call. A bug in your condition then affects every player.
- **Do not give unlimited sustain to everyone by accident.** A hook that sets hunger or health to maximum on every call is, for the player, an invincibility cheat even if you wrote it as a convenience. Make such effects opt-in through a permission and consider where players can use them (for example only in a safe area).
- **Protect donor perks from copying.** If `/heal` is a paid perk, a permission is the only thing separating a paying player from everyone. Check it in every code path.

## Performance considerations

- `OnRunPlayerMetabolism`, `OnPlayerMetabolize` and `OnPlayerHealthChange` are among the hottest hooks: they run repeatedly for every player. Subscribe to them only when you need them. Oxide calls hooks only for plugins that implement them, so an unused hook method costs you nothing, while an unnecessary one costs on every call.
- Inside such a hook do no logging, no string building, no LINQ, no dictionary creation and no file access. Compare numbers and return.
- The `delta` parameter is probably the elapsed time of the update (its exact meaning is not confirmed here, so read the hook page). If you scale a value, scale it by that delta so behaviour does not depend on how often the hook fires.
- A command like `/heal` is not hot: it runs when a human types. Reading the permission and a dictionary entry there is cheap.
- Do not keep per-player state in a hot hook unless you must. If you do, clean it on disconnect.

## Practice exercises

1. Change `SafeHeal` so the cooldown message says how many minutes and seconds remain, for example "1 minute 5 seconds".
2. Add a second permission, `safeheal.vip`, that doubles the allowed `MaxHealPerUse` while still respecting the 100 cap.
3. Add a `/healother <name>` command for administrators only. It needs a permission, a unique-name lookup as in [L063](Academy-L063-Player-objects), and a check that the target is connected and alive.
4. Write, as a plain-text plan and not code, how you would stop hunger inside a safe zone. List which hook you would use, what you would return, who it applies to, and how you would find the correct member names in your IDE.
5. Open `PlayerMetabolism` in your editor and write down the names of two members that look related to hunger and hydration. State their types. Label them "unverified until tested".

## Exercise solutions

<details>
<summary>Solution 1</summary>

Compute minutes and seconds from `remaining`:

*Fragment, not a complete file:*

```csharp
int minutes = remaining / 60;
int seconds = remaining % 60;
string text = minutes > 0 ? minutes + " minute(s) " + seconds + " second(s)" : seconds + " second(s)";
player.ChatMessage("Please wait " + text + ".");
```

`/` on two whole numbers divides without a decimal part, and `%` gives the remainder.

</details>


<details>
<summary>Solution 2</summary>

Add `public float VipMultiplier = 2f;` to `Settings`, clamp it between 1 and 3 in `Loaded`, register `safeheal.vip`, and compute `float cap = settings.MaxHealPerUse; if (permission.UserHasPermission(player.UserIDString, PermVip)) cap = Math.Min(cap * settings.VipMultiplier, 100f);`. Use `cap` instead of `settings.MaxHealPerUse` in `Math.Min`. The final `Math.Min(..., 100f)` is the guard that keeps a bad multiplier from breaking the limit.

</details>


<details>
<summary>Solution 3</summary>

The handler checks `safeheal.admin`, joins `args` into a search text, finds exactly one connected player (refuse zero or several), checks `target.IsAlive()`, computes the amount with the same `Math.Min` rule, calls `target.Heal(amount)` and logs both the admin and the target ids. The administrator command should not use the target's cooldown dictionary, so that helping someone does not block the player's own heal.

</details>


<details>
<summary>Solution 4</summary>

A reasonable plan: use `OnPlayerMetabolize` (it runs after the update and its result is ignored, so a mistake is less harmful than skipping the update); first check whether the player is inside the zone using a cheap test such as a distance check; if not, return at once. For players inside, set the hunger value back to a floor you choose. Find the name and type of the hunger member in `PlayerMetabolism` through your IDE. Apply the effect only when the player has a permission or when the zone setting is on, log nothing inside the hook, and test on a development server first.

</details>


<details>
<summary>Solution 5</summary>

Write the exact name your editor shows, its type, and "unverified until tested". Do not assume their types: confirm them in your editor before relying on them.

</details>


## Knowledge check

**Question:** In the `/heal` command, why is the cooldown time recorded before `player.Heal(amount)` is called?

- Because `Heal` needs the time as an argument
- So that an error after the change cannot leave the player able to heal again immediately
- Because Oxide requires it
- To make the command faster

<details>
<summary>Show the answer</summary>

**Answer:** So that an error after the change cannot leave the player able to heal again immediately

Marking first prevents a half-finished command from allowing a free repeat.

</details>


**Question:** What does returning a non-null value from `OnRunPlayerMetabolism` do?

- It tells the game to heal the player
- It skips the game's own metabolism run for that call
- It is ignored
- It saves the player's data

<details>
<summary>Show the answer</summary>

**Answer:** It skips the game's own metabolism run for that call

For this hook any non-null return cancels the stock update, which is why it should usually return null.

</details>


**Question:** Which is a safe way to decide the heal amount in a chat command?

- Parse the number the player typed and pass it to `Heal`
- Use `Hurt` with a negative number
- Calculate it in code from the missing health and an administrator-set cap
- Read it from another player's message

<details>
<summary>Show the answer</summary>

**Answer:** Calculate it in code from the missing health and an administrator-set cap

Anything a player can type is untrusted, so the plugin must decide the number.

</details>


**Question:** This course did not confirm the member names for hunger and hydration. What should you do before using them?

- Copy a name from a forum post
- Confirm them in your own IDE against your server's assemblies and mark them unverified until tested
- Guess; the compiler will correct you
- Skip validation

<details>
<summary>Show the answer</summary>

**Answer:** Confirm them in your own IDE against your server's assemblies and mark them unverified until tested

Game members come from decompiled game code and can change with any Rust update.

</details>


## Further reading

- [Oxide hook index](https://docs.oxidemod.com/hooks/index): find `OnRunPlayerMetabolism`, `OnPlayerMetabolize` and `OnPlayerHealthChange` and read their pages.
- [Facepunch wiki: Hooks](https://wiki.facepunch.com/rust/Hooks): explains that some hooks block an action and some run after it.
- [Oxide development environment guide](https://docs.oxidemod.com/guides/developers/development-environment): referencing assemblies so that your IDE lists `PlayerMetabolism` members.
- [Oxide publicizer guide](https://docs.oxidemod.com/guides/developers/publicizer): why game members that are not public may still be reachable by plugins, and what to be careful about.
- [Oxide plugin best practices](https://docs.oxidemod.com/guides/developers/best-practices): validate input and protect secrets.


---

← [L063 Player objects](Academy-L063-Player-objects) | [L065 Item creation and distribution](Academy-L065-Item-creation-and-distribution) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
