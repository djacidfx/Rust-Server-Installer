[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L067 Resource multipliers

| | |
| --- | --- |
| Module | 8 · Gameplay modifications |
| Level | Intermediate |
| Time | About 40 minutes |
| Framework | Oxide |

**What you will learn**

- Explain what a resource dispenser is and when OnDispenserGather and OnDispenserBonus are called
- State the verified signature and return rule of each hook and why the safe pattern is to change the amount and return null
- Build a configurable multiplier plugin with a default, a permission tier and hard limits
- Clamp a multiplier so a typing mistake cannot create enormous stacks
- Explain why OnCollectiblePickup and OnGrowableGather cancel a pickup and do not scale it

**Before you start**

- [L043 Gathering and crafting events](Academy-L043-Gathering-and-crafting-events)
- [L054 Configuration classes](Academy-L054-Configuration-classes)
- [L057 Configuration validation](Academy-L057-Configuration-validation)
- [L065 Item creation and distribution](Academy-L065-Item-creation-and-distribution)


## In plain English

When a player hits a tree with a hatchet, the tree gives wood. When they hit a rock with a pickaxe, it gives stone, metal ore or sulphur ore. In the game's code, the thing being hit is a **resource dispenser**: an object attached to a tree, a rock or an ore node that decides what and how much to hand out each time it is struck. Each strike produces an **item** (a stack of, say, 12 wood), and by default that item goes into the player's inventory.

Servers often change how much a strike gives. A "2x" server doubles the numbers, a "10x" server multiplies them by ten. A plugin does this by listening to two **hooks**, which are methods with a special name that the server calls at a particular moment:

- `OnDispenserGather(ResourceDispenser dispenser, BasePlayer player, Item item)` is called when a hit produces the main resource.
- `OnDispenserBonus(ResourceDispenser dispenser, BasePlayer player, Item item)` is called when a hit produces a bonus item (the extra reward for hitting a weak spot, for example).

Both receive the item that was created. A multiplier plugin changes the number inside that item. That sounds trivial, and the arithmetic is, but there are three decisions that make the difference between a safe plugin and a server wrecker:

1. **What to return from the hook.** Hooks decide the outcome by their return value, and the rule differs per hook.
2. **How big a multiplier you allow.** A multiplier of 1000 that was typed by mistake gives players millions of items per hit.
3. **Who gets which multiplier.** A permission can give a donor group a different value, which means the plugin must read the permission safely and quickly.

This lesson builds `ResourceMultipliers`, the foundation of project [P16](Academy-P16-Resource-multipliers), and teaches each decision.

## Compatibility and framework notes

This lesson targets **Oxide** in the Oxide-style dialect and is expected to load on **Carbon** as well. Everything here is source-reviewed only: not compiled, not executed, not runtime-qualified.

Oxide's hook data says:

| Hook | Signature | Return rule |
| --- | --- | --- |
| `OnDispenserGather` | `object (ResourceDispenser dispenser, BasePlayer player, Item item)` | A non-null return stops the default giving and ownership step. The item is already created, so a plugin that returns non-null must hand the item out itself. |
| `OnDispenserBonus` | `object (ResourceDispenser dispenser, BasePlayer player, Item item)` | Return an `Item` to replace the bonus item. |
| `OnCollectiblePickup` | `object (CollectibleEntity entity, BasePlayer player, bool eat)` | A non-null return cancels the pickup. In older documentation a form with an `Item` existed; the current data has this form. |
| `OnGrowableGather` | `object (GrowableEntity plant, BasePlayer player, bool eat)` | A non-null return cancels the picking. (`OnCropGather` does not exist.) |

The conclusion for this lesson is the **safe pattern**: change the amount stored in the item that the hook gives you, and **return null**, which means "no opinion". The game then carries on with its normal handling of that same item. That reading of the stock handling is the inference this lesson relies on: the hook data says a non-null return stops the default step, which implies that a null return lets it run with the item as you left it, but the surrounding game code was not examined. Treat it as **unverified until you test it** on a development server: hit a tree with a multiplier of 2 and confirm you receive double.

- Folders: Oxide `oxide/plugins` and `oxide/config`, Carbon `carbon/plugins` and `carbon/configs`.
- Whether each hook exists in Carbon with the same signature is **unverified**; Oxide's documentation does not mark Carbon equivalents. Check Carbon's own hook reference.

> **Unverified:** Game members such as `ResourceDispenser`, `Item`, `BasePlayer` and the item's `amount` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

> **Unverified:** The `amount` member of `Item` is used here as the commonly known number of items in a stack. No source used for this course lists it. Confirm its name, type (this lesson assumes a whole number, `int`) and that it can be set, in your editor. Likewise, the definition of the item (the member that holds its shortname) is not used in the complete example because it was not confirmed; a labelled fragment shows how you would filter by resource once you confirm it.

> **Note:** This lesson multiplies what a hit gives. It does not change the game's own rules for gather rates, which Rust servers can also set with their own settings. Check the server owner documentation if you want to change them without a plugin.

## Step by step

### Part A: install the plugin

1. Create `ResourceMultipliers.cs` (exact capitalisation) and paste in the code from "Complete example".
2. Copy it into your plugin folder.

   Windows (PowerShell), Oxide:

   ```powershell
   Copy-Item .\ResourceMultipliers.cs "C:\rustserver\oxide\plugins\ResourceMultipliers.cs"
   ```

   Ubuntu (bash), Oxide:

   ```bash
   cp ./ResourceMultipliers.cs ~/rustserver/oxide/plugins/ResourceMultipliers.cs
   ```

   On Carbon use `carbon/plugins`.
3. After the first load open the generated file `oxide/config/ResourceMultipliers.json` (Carbon: `carbon/configs/ResourceMultipliers.json`). You should see `GatherMultiplier`, `BonusMultiplier`, `VipMultiplier` and `MaxAmountPerHit`.

### Part B: try it

4. Join the server on a development account and hit a tree. Note how much wood you receive.
5. Change `GatherMultiplier` to `2.0` in the configuration file and reload with `oxide.reload ResourceMultipliers` (Carbon: `c.reload ResourceMultipliers`). Hit a tree again; you should receive roughly twice as much for a comparable hit.
6. Set `GatherMultiplier` to `5000` and reload. Look at the console: the plugin should print a warning that the value was reduced to the hard limit.
7. Grant the VIP permission to yourself and hit a tree again:

   ```text
   oxide.grant user 76561198000000000 resourcemultipliers.vip
   ```

   On Carbon use `c.grant`. Replace the id with your SteamID64.

### Part C: inspect the members

8. In your editor, with your server's assemblies referenced, type `item.` inside the hook method and read the member list. Find the member that holds the number of items and the member that links to the item's definition. Write both names down as "unverified until tested". Do not copy the assemblies or decompiled text anywhere public.

## Complete example

**ResourceMultipliers.cs** (complete file)

```csharp
using System;

namespace Oxide.Plugins
{
    [Info("Resource Multipliers", "WildCat Studio", "1.0.0")]
    [Description("Configurable, clamped gather and bonus multipliers with a VIP tier.")]
    public class ResourceMultipliers : RustPlugin
    {
        private const string PermVip = "resourcemultipliers.vip";

        // Hard limits. A configuration file cannot exceed these.
        private const float MinMultiplier = 0.1f;
        private const float MaxMultiplier = 20f;
        private const int AbsoluteMaxPerHit = 5000;

        private Settings settings = new Settings();

        private class Settings
        {
            public float GatherMultiplier = 2f;
            public float BonusMultiplier = 2f;
            public float VipMultiplier = 3f;
            public int MaxAmountPerHit = 1000;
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
            permission.RegisterPermission(PermVip, this);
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

            settings.GatherMultiplier = Clamp(settings.GatherMultiplier, "GatherMultiplier");
            settings.BonusMultiplier = Clamp(settings.BonusMultiplier, "BonusMultiplier");
            settings.VipMultiplier = Clamp(settings.VipMultiplier, "VipMultiplier");

            if (settings.MaxAmountPerHit < 1 || settings.MaxAmountPerHit > AbsoluteMaxPerHit)
            {
                PrintWarning("MaxAmountPerHit must be between 1 and " + AbsoluteMaxPerHit + ". Using the limit.");
                settings.MaxAmountPerHit = Math.Max(1, Math.Min(settings.MaxAmountPerHit, AbsoluteMaxPerHit));
            }
        }

        private float Clamp(float value, string name)
        {
            if (float.IsNaN(value) || float.IsInfinity(value))
            {
                PrintWarning(name + " is not a valid number. Using 1.");
                return 1f;
            }

            if (value < MinMultiplier || value > MaxMultiplier)
            {
                float fixedValue = Math.Max(MinMultiplier, Math.Min(value, MaxMultiplier));
                PrintWarning(name + " was " + value + " and was changed to " + fixedValue + " (allowed range " + MinMultiplier + " to " + MaxMultiplier + ").");
                return fixedValue;
            }

            return value;
        }

        // Returning null means "no opinion": the game continues with the item we adjusted.
        private object OnDispenserGather(ResourceDispenser dispenser, BasePlayer player, Item item)
        {
            if (item == null || player == null) return null;
            Scale(item, player, settings.GatherMultiplier);
            return null;
        }

        private object OnDispenserBonus(ResourceDispenser dispenser, BasePlayer player, Item item)
        {
            if (item == null || player == null) return null;
            Scale(item, player, settings.BonusMultiplier);
            return null;
        }

        private void Scale(Item item, BasePlayer player, float baseMultiplier)
        {
            float multiplier = baseMultiplier;

            if (settings.VipMultiplier > multiplier
                && permission.UserHasPermission(player.UserIDString, PermVip))
            {
                multiplier = settings.VipMultiplier;
            }

            int original = item.amount;
            if (original < 1) return;

            // Use a 64-bit number for the arithmetic so large values cannot wrap around.
            long scaled = (long)Math.Round((double)original * multiplier);
            if (scaled < 1) scaled = 1;
            if (scaled > settings.MaxAmountPerHit) scaled = settings.MaxAmountPerHit;

            item.amount = (int)scaled;
        }
    }
}
```

The next fragments show decisions you can add once you have confirmed the needed members. They are not complete files.

*Fragment, not a complete file:*

```csharp
// UNVERIFIED: how to read an item's shortname is not confirmed by the sources used for this course.
// Confirm the member in your IDE, then filter inside Scale(), for example:
//   string shortname = <the member you found on the item's definition>;
//   if (!settings.PerResource.TryGetValue(shortname, out multiplier)) multiplier = baseMultiplier;
// PerResource would be a Dictionary<string, float> in Settings, clamped like the others.
```

*Fragment, not a complete file:*

```csharp
// Confirmed signature and return rule: any non-null cancels the pickup. It does NOT scale it,
// because this form of the hook receives no Item.
private object OnCollectiblePickup(CollectibleEntity entity, BasePlayer player, bool eat)
{
    return null; // null lets the pickup happen normally
}
```

## How the code works

### Limits first

Three constants at the top fix the limits that the configuration file cannot exceed: a minimum multiplier of 0.1, a maximum of 20, and an absolute maximum of 5,000 items from one hit. The configuration can choose any value inside those limits. Putting limits in code, away from the file, is a defence against a typing mistake (`200` instead of `2.0`) or a malicious edit.

### The `Settings` class and loading

`Settings` holds four numbers: the gather multiplier, the bonus multiplier, the VIP multiplier and the largest stack one hit may produce. They have defaults so that a fresh server works. `LoadDefaultConfig` stores a fresh default `Settings` object and the `SaveConfig` override writes it to disk (the pattern from [L055](Academy-L055-Default-configuration-generation)). `Loaded` reads the file (inside `try`/`catch` for a damaged file, as in [L058](Academy-L058-Malformed-configuration-recovery)), then runs every multiplier through `Clamp`.

`Clamp` first rejects values that are not real numbers: `float.IsNaN` is true for "not a number" and `float.IsInfinity` for infinity, and either would poison every later calculation. It then forces the number into the allowed range and prints a warning that says what was changed. A warning is important: an administrator who typed `5000` should learn why the server behaves differently, not be left guessing.

### The two hooks

Both hooks have the verified parameter lists from the hook table. Their private methods return `object`, because the hook's return type is `object`: a method that always returns `null` still needs a return type that can hold a value. Each begins with `if (item == null || player == null) return null;`, which skips events where either is missing, for example a dispenser hit by something that is not a player. Each calls `Scale` and returns `null`.

Returning `null` is the key decision. The hook data says a non-null return from `OnDispenserGather` stops the default giving; if the plugin returned `true`, the player would receive nothing unless the plugin handed out the item itself. If two plugins both return non-null, Oxide would also log a conflict. With `null` the plugin only adjusts a number and lets the game finish its normal work, which is the most compatible behaviour with other plugins.

### `Scale`

`Scale` chooses the multiplier: the plain value, or the VIP multiplier when the player has the permission and the VIP value is higher. Checking the VIP value first (`settings.VipMultiplier > multiplier`) avoids the permission lookup when the VIP value would not help anyone.

It reads the original amount and returns if it is below 1. It then does the arithmetic in a `long`, a 64-bit whole number, so that even a large item amount multiplied by a large multiplier cannot **overflow** (wrap around to a wrong, possibly negative, number). `Math.Round` rounds to the nearest whole number, and the result is forced to at least 1 and at most `MaxAmountPerHit`, so one hit can never produce more than the administrator's limit. Finally it assigns the result back to `item.amount`.

### The fragments

The per-resource fragment shows how you would give wood and stone different multipliers: look the item's shortname up in a dictionary. Because the member to read the shortname is unconfirmed, it is only a comment-level sketch.

`OnCollectiblePickup` and `OnGrowableGather` exist so that you can **cancel** the pickup of small world items (mushrooms, hemp) or crops. In their current form they receive no item, so they cannot multiply what you get. A plugin that wants to multiply those must use another approach, which this lesson does not cover.

## Expected behavior

If the plugin loads, the console should show the plugin name and, on first load, a line saying it created the default configuration, and a file `ResourceMultipliers.json` should appear. With the default configuration (gather 2.0, bonus 2.0, VIP 3.0, maximum per hit 1000) a player without the permission is expected to receive about twice the usual amount of wood or ore per strike, and a player with `resourcemultipliers.vip` about three times. If a hit would produce more than `MaxAmountPerHit`, the player is expected to receive exactly that maximum.

A configuration value outside the allowed range is expected to cause a console warning and use the nearest allowed value. A damaged JSON file is expected to cause a warning and the default values.

Whether multiplying the item in place gives the player the larger amount depends on the unverified behaviour described in the framework notes. If you see the original amount instead, the null-return approach does not apply on your build, and you should read the hook's page and test again.

## Common mistakes

| Mistake | Symptom | Fix |
| --- | --- | --- |
| Returning `true` from `OnDispenserGather` after changing the item | Players receive nothing | Return null; non-null stops default giving |
| Writing `item.amount *= 2.5` | Compile error converting double to int | Calculate in `long`, round, assign `(int)` |
| Using `GatherMultiplier` as a whole number in JSON (`2`) and a float elsewhere | Usually fine, but confusion when editing | Use `2.0` in JSON for clarity |
| Class declared on two lines or file named differently | Plugin does not load | `public class ResourceMultipliers : RustPlugin` on one line, file `ResourceMultipliers.cs` |
| Config read in `Init` | Default values used even though the file has settings | Read in `Loaded` |
| Multiplying twice (a second plugin also changes `amount`) | Gather rates are the product of both multipliers | Run only one multiplier plugin; check `oxide.plugins` |
| Forgetting to grant the VIP permission to the group | VIP players get the normal rate | `oxide.grant group vip resourcemultipliers.vip` (Carbon: `c.grant`) |
| Expecting `OnCollectiblePickup` to scale mushrooms | Rates unchanged | That hook cancels or allows; it cannot scale |

## Troubleshooting

- **No change in gathered amounts.** Check that the plugin is loaded (`oxide.plugins`), that the file compiled without errors, that the settings are not 1.0, and that no other plugin overrides the amount. Test on a development server with multiplier 2. If the numbers do not change, the in-place approach does not apply to your game build; read the hook page again.
- **Warnings at every load.** A value in the configuration is outside the allowed range. Change the value or accept the clamped one.
- **Players receive far too much.** Check `MaxAmountPerHit`, check for a second multiplier plugin, check that the VIP permission is not granted to the default group by accident.
- **Compile error on `item.amount`.** Confirm the member name, type and that it is writable in your editor.
- **Hook never called.** The method name or parameters do not match the verified signature. Copy them exactly.

## Security considerations

### The naive version

*Fragment, not a complete file:*

```csharp
// UNSAFE: do not use.
private object OnDispenserGather(ResourceDispenser dispenser, BasePlayer player, Item item)
{
    item.amount = (int)(item.amount * Config["Multiplier"]);
    return true;
}
```

This is unsafe and wrong for several reasons:

- The multiplier is read from the file without a range check. A value such as `1000` or `-1` is accepted, giving enormous or negative amounts.
- There is no cap on the result, so a stack can reach any size and the server economy collapses within minutes.
- The arithmetic is in a 32-bit `int` after a cast. A large number can wrap around and become negative.
- `return true` stops the default giving, so unless the plugin hands out the item by itself the player gets nothing.
- There is no `null` check for `item`.
- There is no log or warning when a bad value is used.

### The safer version

`ResourceMultipliers` clamps every multiplier on load, rejects NaN and infinity, applies a hard cap per hit, does its arithmetic in a wider number type, returns null, and warns administrators when it changes a value.

More points:

- **Permissions are the only thing separating tiers.** The VIP multiplier is only as safe as the permission. Do not grant `resourcemultipliers.vip` to the default group, and never read the tier from something a player controls, such as their name or a chat message.
- **Inflation is an attack on your own server.** Very high rates can end a wipe in a day and encourage resource-farming scripts. Keep the hard maximum low and tell players the rates.
- **Double application.** Two plugins that both scale the same item multiply each other. If another plugin returns non-null from the same hook, Oxide logs a conflict between the plugins; read such warnings.
- **Do not trust numbers from other plugins.** If you add an API that lets another plugin set a multiplier, clamp it in your plugin as well.
- **Never let a client message set a rate.** A chat command or console command that changes multipliers needs a permission, validation and logging, as in [L048](Academy-L048-Administrative-commands).

## Performance considerations

- `OnDispenserGather` runs once for each hit on a resource, for every player who is gathering. On a busy server that is many times per second. The example is cheap: two null checks, one comparison, usually one permission lookup, and arithmetic. Keep it that way.
- The permission lookup happens only when the VIP value is higher than the plain one. If you measure it as costly, cache each player's tier in a dictionary keyed by `userID` when they connect and refresh it with the permission hooks `OnUserPermissionGranted` and `OnUserPermissionRevoked` (their signatures are in the hook data). Remember to remove entries on disconnect.
- Do not log inside the hooks. A line per hit would flood the console and cost time on the main thread.
- Do not allocate in the hook: no new lists, no string building, no LINQ.
- Oxide warns in the console when a hook takes noticeable time. If `OnDispenserGather` appears in such a warning, look at what you added to it.

## Practice exercises

1. Change the default `GatherMultiplier` to 1.5 in the code, delete the configuration file, reload, and confirm in the new file that the default was written. (You are practising the configuration cycle, not changing game balance.)
2. Add a second tier `resourcemultipliers.elite` with its own multiplier, clamped like the others. Decide how the plugin picks the highest tier a player holds.
3. Add a console warning at load time that lists the effective multipliers (plain, VIP) so an administrator can see them in one line.
4. Add a `PerResource` setting as a dictionary from shortname to multiplier. Write the code in a way that falls back to the plain multiplier when the shortname is missing. Because the shortname member is unconfirmed, write the lookup in your editor against the real member and label your finding unverified until tested.
5. Write, in prose, how you would test the plugin on a development server so that you are sure a multiplier of 2 doubles a hit and that the cap of 1000 holds. List at least three test cases including a bad configuration value.

## Exercise solutions

<details>
<summary>Solution 1</summary>

Change `public float GatherMultiplier = 2f;` to `1.5f`, delete `oxide/config/ResourceMultipliers.json` (Carbon: `carbon/configs/`), then run `oxide.reload ResourceMultipliers`. Oxide finds no file, calls `LoadDefaultConfig`, and the new file contains `1.5`. Existing files are never rewritten automatically, so changing a default in code does not change servers that already have a file.

</details>


<details>
<summary>Solution 2</summary>

Add `public float EliteMultiplier = 5f;` to `Settings`, clamp it in `Loaded`, register `resourcemultipliers.elite` in `Init`, and in `Scale` test the higher tier first: if the player has elite and the elite value is higher than the current multiplier, use it; otherwise test VIP. Checking from the highest tier down means a player who has both gets the better rate, and the permission lookups stop as early as possible.

</details>


<details>
<summary>Solution 3</summary>

At the end of `Loaded`, add `Puts("Gather x" + settings.GatherMultiplier + ", bonus x" + settings.BonusMultiplier + ", VIP x" + settings.VipMultiplier + ", cap " + settings.MaxAmountPerHit);`. This runs once, not per hit, so logging here is fine.

</details>


<details>
<summary>Solution 4</summary>

Add `public Dictionary<string, float> PerResource = new Dictionary<string, float>();` to `Settings` (and `using System.Collections.Generic;`). In `Loaded`, clamp each value using the same `Clamp` helper. In `Scale`, obtain the shortname through the member you confirmed in your editor, call `TryGetValue`, and use the result as `baseMultiplier` when present. Keep the VIP comparison after it. Label the shortname member "unverified until tested".

</details>


<details>
<summary>Solution 5</summary>

Three cases: (1) multiplier 2: hit a tree and compare the amount with the unmodified server; (2) multiplier 5000 in the file: expect a console warning and a value of 20; (3) a cap case: set `MaxAmountPerHit` to 5 and expect never more than 5 from one hit. Add a fourth: damaged JSON (remove a comma) and expect a warning and default values. Record the results in your own notes; do not describe them as verified for other servers.

</details>


## Knowledge check

**Question:** What should `OnDispenserGather` return in the safe pattern of this lesson?

- `true`
- `false`
- `null`
- The item

<details>
<summary>Show the answer</summary>

**Answer:** `null`

A non-null return stops the default giving and the item is already created; null lets the game carry on with the item you adjusted.

</details>


**Question:** Why is the multiplication done with a `long` and then clamped?

- Because `long` is faster
- So a large amount times a large multiplier cannot overflow and wrap to a wrong number, and the result stays within the cap
- Because Oxide requires `long`
- Because items cannot be `int`

<details>
<summary>Show the answer</summary>

**Answer:** So a large amount times a large multiplier cannot overflow and wrap to a wrong number, and the result stays within the cap

Overflow can turn a big number into a negative one; clamping keeps the result sensible.

</details>


**Question:** What does `OnCollectiblePickup(CollectibleEntity entity, BasePlayer player, bool eat)` let you do?

- Multiply what the player receives
- Cancel the pickup by returning a non-null value
- Replace the item with another
- Count the pickup after it happens

<details>
<summary>Show the answer</summary>

**Answer:** Cancel the pickup by returning a non-null value

In its current form the hook receives no item, so it can cancel or allow, not scale.

</details>


**Question:** Why are limits defined as constants in code as well as configuration values?

- To make the file shorter
- So a typing mistake or malicious edit in the configuration cannot create enormous amounts
- Because JSON cannot store numbers
- Because hooks require them

<details>
<summary>Show the answer</summary>

**Answer:** So a typing mistake or malicious edit in the configuration cannot create enormous amounts

The code is the last line of defence; a file can contain any value.

</details>


## Further reading

- [Oxide hook index](https://docs.oxidemod.com/hooks/index): find the Resource category and read the pages for `OnDispenserGather`, `OnDispenserBonus`, `OnCollectiblePickup` and `OnGrowableGather`.
- [Facepunch wiki: Hooks](https://wiki.facepunch.com/rust/Hooks): why some hooks cancel an action and others replace a value.
- [Oxide plugin guidelines](https://docs.oxidemod.com/guides/developers/plugin-guidelines): permission naming and configuration conventions.
- [Oxide plugin best practices](https://docs.oxidemod.com/guides/developers/best-practices): validate input and protect data.
- [Oxide development environment guide](https://docs.oxidemod.com/guides/developers/development-environment): referencing the server's assemblies so your editor shows the real members of `Item`.


---

← [L066 Inventory management](Academy-L066-Inventory-management) | [L068 Crafting adjustments](Academy-L068-Crafting-adjustments) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
