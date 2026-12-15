[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L068 Crafting adjustments

| | |
| --- | --- |
| Module | 8 · Gameplay modifications |
| Level | Intermediate |
| Time | About 40 minutes |
| Framework | Oxide |

**What you will learn**

- Explain what CanCraft, OnItemCraft, OnItemCraftFinished and OnItemCraftCancelled each receive and return
- Deny a craft correctly by returning false from CanCraft, and avoid the true-forces-allow trap
- Read a list of blocked items and a per-order cap from a configuration file
- Describe honestly what a crafting speed plugin needs and which parts must be confirmed in your IDE

**Before you start**

- [L043 Gathering and crafting events](Academy-L043-Gathering-and-crafting-events)
- [L044 Hook return values and plugin conflicts](Academy-L044-Hook-return-values-and-plugin-conflicts)
- [L054 Configuration classes](Academy-L054-Configuration-classes)
- [L056 Reading and saving settings](Academy-L056-Reading-and-saving-settings)


## In plain English

Crafting is the part of Rust where a player opens the inventory, picks a recipe such as a bandage or a tool, and waits while a progress bar fills. The server keeps a queue of these orders for each player. A **crafting adjustment** is a plugin rule that changes what happens to those orders: it can refuse some items entirely, limit how many a player may order at once, or react when an order finishes.

Server owners ask for crafting adjustments for ordinary reasons. A roleplay server may want rocket launchers to be findable only, never craftable. A low-population server may want crafting to be quicker. A competitive server may want to stop players from queuing a hundred items and walking away. All of these start from the same idea: the game announces "this player wants to craft X", and a plugin gets a chance to say "no" or to take note.

In earlier lessons you met the word **hook**: a named method that the game framework (Oxide or Carbon) calls when something happens, if your plugin has a method with that exact name and parameters. This lesson uses four crafting hooks:

- `CanCraft` is a question asked before an order is accepted. Your answer can forbid it.
- `OnItemCraft` is called when an order starts. Treat it as a notification until you have read the details below.
- `OnItemCraftFinished` is called after the item has been made.
- `OnItemCraftCancelled` is called when a queued order is cancelled.

You will also learn the single most important rule of this lesson: what a hook returns means something different for every hook, and for `CanCraft` the value `true` does **not** mean "fine, carry on". It means "force this craft to be allowed", which can undo the rules of other plugins. A plugin that has no objection returns `null`, which means "no opinion".

The example plugin, CraftingRules, reads a list of blocked item shortnames (the short internal names Rust uses, such as `rocket.launcher`) and an optional maximum amount per order from a configuration file. It is the starting point for project [CraftSpeedControl](Academy-P17-Crafting-speed-control). Changing the *speed* of crafting is a harder problem, and this lesson is honest about why: the sources used for this course did not confirm the game members you would need, so we describe how to find them rather than guess.

## Compatibility and framework notes

This lesson targets Oxide-style plugins (block namespace `Oxide.Plugins`, base class `RustPlugin`). Carbon loads Oxide-style source plugins, so the same file is expected to load on Carbon, but nothing here has been compiled or run on either framework; the example is source-reviewed only.

What is the same on both: the plugin skeleton, the configuration approach through `Config`, and the hook names. What differs: the configuration file lives in `oxide/config/CraftingRules.json` on Oxide and under `carbon/configs` on Carbon, and the reload command is `oxide.reload CraftingRules` on Oxide and `c.reload CraftingRules` on Carbon.

Hook semantics in this lesson come from the Oxide hook data (see the hook index linked under Further reading). The Oxide documentation does not mark any hook as having a Carbon equivalent, and the Carbon hook list was not compared hook by hook. Treat Carbon hook parity as unverified and check Carbon's own hook reference before relying on it.

> **Unverified:** The crafting hooks listed here were read from Oxide's hook data. For `OnItemCraft`, the player-craft patch checks whether the returned value is a `bool`, but the exact difference between returning `true` and `false` was not read. Do not use `OnItemCraft` to cancel crafts; use `CanCraft`, whose bool behaviour is documented.

> **Unverified:** Game members such as `ItemBlueprint.targetItem`, `ItemDefinition.shortname` and the owner of an `ItemCrafter` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

## Step by step

This lesson has one plugin file to create. You need a development server with Oxide or Carbon installed (see the setup lessons) and a text editor.

1. **Create the file.** Make a new file named exactly `CraftingRules.cs`. The file name must equal the class name, including capital letters.
2. **Paste the example.** Copy the complete example from the next section into the file and save it.
3. **Copy it into the plugins folder.** Use the commands shown after this list. Replace the server path with your own. On Carbon, copy it into `carbon/plugins` instead.
4. **Let the framework load it.** Oxide and Carbon watch the plugins folder and compile a saved file automatically. Watch the server console for a loaded message. If you prefer to be explicit, type `oxide.reload CraftingRules` (Carbon: `c.reload CraftingRules`).
5. **Open the generated configuration file.** On the first load the plugin writes `oxide/config/CraftingRules.json` (Carbon: `carbon/configs`). Open it. You should see the three settings explained below.
6. **Edit and reload.** Change the blocked list or the maximum amount, save the file, then reload the plugin so it reads the new values.
7. **Try a craft.** Join the server as a normal player, try to craft a blocked item, and watch the server console. The plugin prints a line each time it refuses a craft.
8. **Unload and read the summary.** Type `oxide.unload CraftingRules` (Carbon: `c.unload CraftingRules`). The `Unload` method prints how many crafts finished and how many were refused while the plugin was running.

Commands for step 3. On Windows (PowerShell), from the folder that holds the file:

```powershell
Copy-Item .\CraftingRules.cs "C:\rustserver\oxide\plugins\CraftingRules.cs"
```

On Ubuntu (bash):

```bash
cp ./CraftingRules.cs ~/rustserver/oxide/plugins/CraftingRules.cs
```

## Complete example

This file is an original example for Oxide (and, in principle, Carbon). It is source-reviewed only: not compiled, not executed, not runtime-qualified.

**CraftingRules.cs** (complete file)

```csharp
using System;
using System.Collections.Generic;
using Newtonsoft.Json;

namespace Oxide.Plugins
{
    [Info("CraftingRules", "WildCat Studio", "1.0.0")]
    [Description("Blocks chosen items from being crafted and limits the amount per craft order.")]
    public class CraftingRules : RustPlugin
    {
        private PluginConfig _config;
        private HashSet<string> _blocked = new HashSet<string>();
        private int _finishedCrafts;
        private int _deniedCrafts;

        private class PluginConfig
        {
            [JsonProperty("Blocked item shortnames", ObjectCreationHandling = ObjectCreationHandling.Replace)]
            public List<string> BlockedShortnames = new List<string> { "rocket.launcher" };

            [JsonProperty("Maximum amount per craft order (0 means no limit)")]
            public int MaxAmountPerOrder = 0;

            [JsonProperty("Log every denied craft to the console")]
            public bool LogDenied = true;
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

            if (_config.MaxAmountPerOrder < 0)
            {
                _config.MaxAmountPerOrder = 0;
            }

            _blocked.Clear();
            foreach (string name in _config.BlockedShortnames)
            {
                if (!string.IsNullOrWhiteSpace(name))
                {
                    _blocked.Add(name.Trim().ToLowerInvariant());
                }
            }
        }

        private void Unload()
        {
            Puts("CraftingRules unloading. Crafts finished: " + _finishedCrafts + ", crafts denied: " + _deniedCrafts + ".");
        }

        // Question asked before a craft order is accepted (crafter, blueprint, amount, free).
        // Return false to deny. Return null for "no opinion". Never return true here.
        private object CanCraft(ItemCrafter crafter, ItemBlueprint bp, int amount, bool free)
        {
            if (_config.MaxAmountPerOrder > 0 && amount > _config.MaxAmountPerOrder)
            {
                return Deny("order of " + amount + " is above the limit of " + _config.MaxAmountPerOrder);
            }

            if (_blocked.Count == 0 || bp == null || bp.targetItem == null)
            {
                return null;
            }

            if (_blocked.Contains(bp.targetItem.shortname))
            {
                return Deny(bp.targetItem.shortname + " is blocked");
            }

            return null;
        }

        // Second documented form of the same hook (blueprints, item definition, skin id).
        private object CanCraft(PlayerBlueprints blueprints, ItemDefinition definition, int skinItemId)
        {
            if (_blocked.Count == 0 || definition == null)
            {
                return null;
            }

            if (_blocked.Contains(definition.shortname))
            {
                return Deny(definition.shortname + " is blocked");
            }

            return null;
        }

        // Notification after an order has produced its item.
        private void OnItemCraftFinished(ItemCraftTask task, Item item, ItemCrafter crafter)
        {
            _finishedCrafts++;
        }

        private object Deny(string reason)
        {
            _deniedCrafts++;
            if (_config.LogDenied)
            {
                Puts("Craft denied: " + reason + ".");
            }

            return false;
        }
    }
}
```

## How the code works

**The `using` lines.** `using System;` gives access to basic types such as `Exception`. `using System.Collections.Generic;` gives `List<T>` and `HashSet<T>`, two kinds of collection: a list keeps items in order, a set answers "is this value in here?" very quickly. `using Newtonsoft.Json;` gives the `JsonProperty` attribute used to name settings in the configuration file.

**The class declaration.** `public class CraftingRules : RustPlugin` is on one line and the file is named `CraftingRules.cs`. The class has no constructor (a constructor is special startup code inside a class); Oxide builds the plugin itself and would reject one.

**The configuration class.** `PluginConfig` is a small nested class that describes the settings. Each field has a default value. `BlockedShortnames` is a list of strings; the `ObjectCreationHandling.Replace` setting makes the loader replace the default list with the file's list instead of adding file entries onto the default (this is the documented advice for list defaults). The three `JsonProperty` names are the labels you see in the JSON file.

**`LoadDefaultConfig` and `SaveConfig`.** When no configuration file exists, Oxide calls `LoadDefaultConfig()` and then `SaveConfig()`. We override both so that our own settings object is the thing being written. `SaveConfig` checks that `_config` exists first, because the framework may call it before we have loaded anything.

**`Loaded`.** This hook runs once after the plugin is set up. We read the file into `_config`. If reading fails (for example a typo in the JSON), the `catch` block reports a warning and falls back to defaults instead of crashing. Note that falling back and saving would overwrite the broken file; lesson [Malformed configuration recovery](Academy-L058-Malformed-configuration-recovery) shows a gentler approach that keeps a copy. After reading, we clamp a negative maximum to zero and copy the names into a `HashSet`, lower-cased and trimmed, so the hot path never loops over a list.

**`CanCraft`, first form.** The hook receives the crafter (the object that holds a player's queue), the blueprint (the recipe), the amount ordered, and whether the order is free. We first test the amount cap. Then we make sure the blueprint and its `targetItem` (the item the recipe makes) exist, and finally look up the shortname in the set. A refusal returns `false` through the `Deny` helper. In every other case we return `null`.

**`CanCraft`, second form.** Oxide's data lists a second version of the hook with different parameters. The plugin implements both so a blocked item is refused whichever path the game uses. Which path fires for which kind of craft is not stated in the sources used here, so having both is the careful choice.

**`OnItemCraftFinished`.** A notification: nothing to return. We add one to a counter. We do not touch the item, so we need no game members at all in this method.

**`Deny`.** One place that counts the refusal, optionally logs it, and returns `false`.

**`Unload`.** Prints the two counters when the plugin stops.

## Expected behavior

If the plugin loads you should see a loaded message for CraftingRules in the server console, and a new file `oxide/config/CraftingRules.json` (Carbon: `carbon/configs`) containing the blocked list with `rocket.launcher`, a maximum of `0`, and `LogDenied` set to `true`.

When a player tries to craft a blocked item, you should see no new item in their queue and a console line such as `Craft denied: rocket.launcher is blocked.` The player is not told why, because this example sends no message (see Common mistakes for the reason). When `Maximum amount per craft order` is set to, say, `5`, an order of 10 should be refused and an order of 5 accepted. Unblocked items should craft as before. On unload you should see the summary line with both counters.

If the game changed a member name, the plugin may fail to compile instead; the console error will name the member.

## Common mistakes

- **Returning `true` from `CanCraft`.** Many beginners think `true` means "allowed, carry on". For `CanCraft` a bool return *overrides* the game's own decision, so `true` forces the craft to be allowed even if the player lacks materials or another plugin said no. Return `null` when you have no objection.
- **Returning a non-bool to deny.** For `CanCraft` only a bool is honoured; returning a string or a number is ignored and the craft proceeds. Return `false`.
- **Wrong parameter list.** A hook method runs only if its name and parameter types match. `CanCraft(ItemBlueprint bp, int amount)` is silently never called. Copy the signatures exactly, or check them in the hook documentation (lesson [Finding and interpreting hook documentation](Academy-L036-Finding-and-interpreting-hook-documentation)).
- **File name differs from the class name.** `craftingrules.cs` or `CraftingRule.cs` will fail to load. They must match, including capital letters.
- **Splitting the class declaration over two lines.** The line `public class CraftingRules : RustPlugin` must stay on one line.
- **Editing the JSON and expecting instant effect.** The configuration is read in `Loaded`. After editing, reload the plugin.
- **Listing display names instead of shortnames.** `Rocket Launcher` will never match; the plugin compares shortnames such as `rocket.launcher`. Find shortnames in your server's item list or with the tools covered in [Item creation and distribution](Academy-L065-Item-creation-and-distribution).
- **Forgetting that some free or special crafts exist.** The hook has a `free` parameter. This example denies regardless of it. If you want admins or free crafts to bypass the rules, test `free` or a permission first.

## Troubleshooting

| Symptom | Likely cause | What to do |
| --- | --- | --- |
| Plugin does not appear as loaded | Compiler error, often a missing semicolon or brace | Read the console error; it names the line. Fix and save again. |
| "is not an Oxide plugin" or similar namespace error | Wrong namespace or base class copied from another source | Use `namespace Oxide.Plugins` and `RustPlugin`. Never `uMod.Plugins`. |
| Compiler error naming `targetItem` or `shortname` | The game renamed a member | Open the type in your IDE (F12 on the name), find the current member, update the code. |
| Blocked item still crafts | The shortname is misspelled, or the craft went through a path with no matching hook | Check the spelling in the JSON; check the console for the denied line. |
| Everything is refused | `_blocked` contains something unexpected, or the limit is lower than normal orders | Open the JSON file and look. |
| Console warning "Could not read the configuration" | Malformed JSON, usually a trailing comma or missing quote | Fix the file or delete it so a fresh default is written. |

## Security considerations

**The naive version.** The simplest crafting rule you could write is this fragment:

*Fragment, not a complete file:*

```csharp
private object CanCraft(ItemCrafter crafter, ItemBlueprint bp, int amount, bool free)
{
    if (bp.targetItem.shortname == "rocket.launcher")
    {
        return false;
    }

    return true; // "everything else is fine"
}
```

**Why it is unsafe.** The final `return true` tells the game to force-allow every other craft. That can override another plugin that correctly denied something (for example a plugin that blocks crafting inside a safe zone), and may override the game's own check. Your plugin then silently opens a hole it was never meant to touch. There is also no null check: if a recipe has no `targetItem`, the method throws an error on every craft attempt, and an error inside a hook that fires for every craft is both noisy and annoying for players.

**The safer version** is the complete example: return `false` only to deny, return `null` otherwise, and guard against missing objects.

Other points a mistake or a player can reach:

- **Unlimited orders.** Without a maximum amount a player can queue enormous orders to overload the queue. The cap in the example bounds that. Pick the value from your server's needs.
- **Configuration is trusted input from the owner, not from players.** Still, validate it: the example clamps a negative maximum and ignores blank names.
- **Admin bypass.** If you add one, check a permission (see [Permission registration](Academy-L045-Permission-registration)) rather than testing a player's name, which can be changed.
- **Do not log secrets or player data you do not need.** The example logs only the item and the reason.

## Performance considerations

`CanCraft` fires once per craft request, which is far less often than damage or inventory hooks, so it is not a hot hook. Even so, the habits are the same: do the cheap tests first (an integer comparison before a set lookup), return `null` early when nothing applies, and avoid creating objects. The example turns the blocked list into a `HashSet<string>` once in `Loaded`, so each craft costs one set lookup instead of scanning a list. It builds its log string only when logging is on.

Do not write to the configuration file or the data folder from inside a crafting hook. Hooks run on the main thread, the same thread that runs the whole game, so slow file work freezes everyone. Keep counters in memory and report them on unload, as the example does.

`OnItemCraftFinished` runs for every completed craft; the example only increments an integer. A method that did a database call or built a long chat message there would be felt on busy servers.

**A note on crafting speed.** To make crafting faster or slower, a plugin must change something about each order, probably its remaining time. The Oxide hook data for this course confirms the hooks `OnItemCraft` (`object OnItemCraft(ItemCraftTask task, BasePlayer owner, Item fromTempBlueprint)`) and `OnItemCraftFinished`, but it does not confirm any member of `ItemCraftTask` that holds a duration, nor how the client displays a changed time.

> **Unverified:** How to change the time an order takes is not confirmed. To investigate, reference your server's assemblies in your IDE, put the cursor on `ItemCraftTask`, press F12 to read its fields, and look for time-related members. Test on a copy of your server and expect the progress bar shown to the player may disagree with the real time. Do not publish a speed plugin until you have confirmed the members yourself.

## Practice exercises

1. **Change the list.** Add two more shortnames to the blocked list in the JSON file and reload. Predict what you will see in the console when a player tries each. (Beginner.)
2. **Admin exemption.** Register a permission `craftingrules.bypass` in `Init`, and make `CanCraft` return `null` straight away when the crafting player has it. You will need to work out how to find the player from the crafter; say in a comment which part you had to confirm in your IDE. (Intermediate.)
3. **Count by item.** Replace the single finished counter with a `Dictionary<string, int>` that counts finished crafts per shortname, and print the top entries on unload. Keep game members to a minimum and mark any you use. (Intermediate.)
4. **A named reason for the player.** Design (on paper) how you would tell the player why their craft was refused: which message function to use, how to get the player from the crafter, and why you must not send a message on every single attempt. Write three sentences. (Intermediate.)
5. **Investigate speed.** Using your IDE, list every field of `ItemCraftTask`. Write down which one you think holds the time, and describe an experiment on a private test server that would prove or disprove it. Do not change the example plugin. (Advanced.)

## Exercise solutions

<details>
<summary>Solution 1</summary>

Open `oxide/config/CraftingRules.json` (Carbon: `carbon/configs`), add the names inside the list, for example `"Blocked item shortnames": ["rocket.launcher", "explosive.timed"]`, keep the commas and quotation marks correct, then run `oxide.reload CraftingRules`. Each attempt to craft a listed item should print `Craft denied: <shortname> is blocked.` Names you mistype will simply never match, so no line appears.

</details>


<details>
<summary>Solution 2</summary>

Register the permission, then test it at the top of `CanCraft`:

*Fragment, not a complete file:*

```csharp
private void Init()
{
    permission.RegisterPermission("craftingrules.bypass", this);
}

private bool HasBypass(BasePlayer player)
{
    return player != null && permission.UserHasPermission(player.UserIDString, "craftingrules.bypass");
}
```

The hard part is getting the `BasePlayer` out of `ItemCrafter`. No member for that was confirmed for this course, so open `ItemCrafter` in your IDE (F12) and look for a field or property that refers to the owning player. Only after confirming it, call `HasBypass(thatPlayer)` and `return null;` when it is true. Because `CanCraft` is not an extremely hot hook, one permission lookup per craft is acceptable.

</details>


<details>
<summary>Solution 3</summary>

Add a field `private Dictionary<string, int> _byItem = new Dictionary<string, int>();`. In `OnItemCraftFinished`, read the item's shortname through your confirmed member (for example `item.info.shortname`; confirm it in your IDE first), then:

*Fragment, not a complete file:*

```csharp
int current;
_byItem.TryGetValue(name, out current);
_byItem[name] = current + 1;
```

In `Unload`, loop over `_byItem` and `Puts` each pair. `TryGetValue` avoids an exception when the key is new. The method stays cheap: one dictionary lookup and one write.

</details>


<details>
<summary>Solution 4</summary>

Use a chat message function on the player (`player.ChatMessage(...)` is a commonly used member; confirm it in your IDE). Get the player from the crafter through the member you confirmed in your IDE, because `CanCraft` itself receives an `ItemCrafter`, not a player. Never message on every attempt: a player who holds a button or whose client retries could trigger hundreds of messages. Remember the time of the last message per player and only message again after a few seconds, the same technique as in [Cooldowns and rate limiting](Academy-L051-Cooldowns-and-rate-limiting).

</details>


<details>
<summary>Solution 5</summary>

A reasonable answer lists the fields you find, such as numeric fields for the blueprint, the amount, and any time or duration value, and picks the one whose name or usage suggests the order's end time. The experiment: on a private test server with a single plugin loaded, craft one slow item, print the field in `OnItemCraft` and again in `OnItemCraftFinished`, and compare with a stopwatch. If the printed values match the real wait, the field holds the time. Then try changing it in `OnItemCraft` and observe both the real duration and what the progress bar shows. Record your findings; the changed value may not be what the client displays.

</details>


## Knowledge check

**Question:** What should `CanCraft` return when your plugin has no objection to a craft?

- `true`
- `false`
- `null`
- The amount as an integer

<details>
<summary>Show the answer</summary>

**Answer:** `null`

For `CanCraft` a bool overrides the game's decision, so `true` forces the craft and `false` denies it. `null` means "no opinion" and lets the game and other plugins decide.

</details>


**Question:** Which statement about hook parameters is correct?

- Oxide calls the method if the name matches, whatever the parameters are
- The method is called only when its name and parameter types match a hook the framework fires
- Parameters are optional and can be left out
- The parameter names must match, but the types do not matter

<details>
<summary>Show the answer</summary>

**Answer:** The method is called only when its name and parameter types match a hook the framework fires

The Facepunch wiki describes a plugin method as running only if its name and parameters match, which is why copying signatures exactly matters.

</details>


**Question:** Why does the example turn the blocked list into a `HashSet<string>`?

- A set answers "is this name blocked?" with one quick lookup instead of scanning a list on every craft
- Sets are saved in the configuration file automatically
- Lists cannot hold strings
- Sets sort the names alphabetically for the player

<details>
<summary>Show the answer</summary>

**Answer:** A set answers "is this name blocked?" with one quick lookup instead of scanning a list on every craft

The check runs on every craft request on the main thread, so a constant-time lookup keeps the hook cheap.

</details>


**Question:** What does this course say about changing crafting speed?

- It is done by returning a number from `OnItemCraftFinished`
- The members needed to change an order's time are not confirmed by the sources used for this course, so you must confirm them in your IDE and test on a private server
- It cannot be done by any plugin
- It is done by returning `true` from `CanCraft`

<details>
<summary>Show the answer</summary>

**Answer:** The members needed to change an order's time are not confirmed by the sources used for this course, so you must confirm them in your IDE and test on a private server

The hook data confirms the hook names and signatures but no field of `ItemCraftTask` that holds a duration, so the lesson marks the topic unverified.

</details>


## Further reading

- [Oxide hook index](https://docs.oxidemod.com/hooks/index): the list of all Oxide hooks grouped by category, where `CanCraft` and the item craft hooks are documented.
- [Facepunch wiki: Hooks](https://wiki.facepunch.com/rust/Hooks): the short official explanation of what a hook is and that a method runs only when name and parameters match.
- [Carbon hook reference](https://carbonmod.gg/references/hooks/): Carbon's own list, which you should check before assuming a hook exists there.
- [Oxide data storage guide](https://docs.oxidemod.com/guides/developers/data-storage): how configuration and data files are read and written.
- [Oxide plugin guidelines](https://docs.oxidemod.com/guides/developers/plugin-guidelines): the guideline asking plugins to minimise expensive work such as file input and output.


---

← [L067 Resource multipliers](Academy-L067-Resource-multipliers) | [L069 Spawn and respawn behavior](Academy-L069-Spawn-and-respawn-behavior) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
