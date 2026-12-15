[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L065 Item creation and distribution

| | |
| --- | --- |
| Module | 8 · Gameplay modifications |
| Level | Intermediate |
| Time | About 45 minutes |
| Framework | Oxide |

**What you will learn**

- Explain what an item shortname is and how ItemManager.CreateByName and GiveItem are used together
- Build an administrator grant command with a permission, an allow-list and an amount limit
- Build a once-per-player starter pack whose claim is recorded before items are given
- Handle an unknown shortname, a missing target, a dead or disconnected player and a full inventory
- Describe how item duplication, unlimited grants and over-large stacks happen and how to prevent them

**Before you start**

- [L054 Configuration classes](Academy-L054-Configuration-classes)
- [L059 Persistent player data](Academy-L059-Persistent-player-data)
- [L063 Player objects](Academy-L063-Player-objects)
- [L050 Arguments and input validation](Academy-L050-Arguments-and-input-validation)


## In plain English

Everything a player carries in Rust is an **item**: a rock, a pistol, 200 wood, a bandage. The game describes each kind of item with a **definition**: a record that says what the item is called, how many fit in one stack, what it looks like and so on. Every definition has a short code name called a **shortname**, written in lower case, such as `wood`, `stones` or `rifle.ak`. Shortnames are how plugins and configuration files refer to item types, because they are easy to type and do not change when the in-game display name is translated.

Creating an item happens in two steps. First the plugin asks the game to **create** an item of a given type and amount. At that point the item exists in the game's memory but is not in anyone's hands. Second, the plugin **places** it somewhere, usually in a player's inventory. In this lesson that is `ItemManager.CreateByName(shortname, amount)` followed by `player.GiveItem(item)`. Both names are widely used in published plugins, but, as with every game member, you confirm them in your own editor.

Giving items is the most exploited feature in any server plugin. A command that creates items from nothing is a printing press: if a player can influence the type, the amount, how often it runs or who receives it, they can flood the server with free items. This lesson teaches a pair of small commands built around that fact:

- `/grant <player> <shortname> [amount]` for administrators, with an allow-list of item types and a maximum per item.
- `/starterpack` for players, which can be claimed once per player and is read from a configuration file.

You will also meet the three failures that cause most trouble: giving to someone who is gone, ignoring a full inventory, and recording the claim in the wrong order so that an error lets the same reward be claimed twice.

## Compatibility and framework notes

This lesson targets **Oxide** (Oxide-style dialect) and is expected to work on **Carbon** as well, source-reviewed only: nothing here was compiled, executed or tested on a server.

- Oxide plugin folder `oxide/plugins`, configuration `oxide/config/ItemGrants.json`, data file `oxide/data/ItemGrants.json`. Carbon: `carbon/plugins`, `carbon/configs`, `carbon/data`.
- The data file uses `Interface.Oxide.DataFileSystem` (`ReadObject<T>`, `WriteObject`, `ExistsDatafile`), which is documented in the Oxide data storage guide. Carbon's source shows a matching file system, but details beyond the shared method names were not compared and are **unverified**.
- Item creation uses `ItemManager.CreateByName` and `BasePlayer.GiveItem`, which are widely used in published plugins. They do not appear in the published plugin used as a source for the other item expressions below, so they are not independently confirmed here.

> **Unverified:** Game members such as `ItemManager.CreateByName`, `BasePlayer.GiveItem`, `Item` and `BasePlayer.activePlayerList` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

> **Unverified:** What `CreateByName` returns for an unknown shortname (the lesson assumes `null`), what `GiveItem` returns, and what it does when the inventory is full, are not confirmed by the sources used for this course. The lesson therefore checks for `null`, and shows a full-inventory fallback only as a labelled fragment.

> **Note:** A published plugin (linked under Further reading) uses these item-related expressions: `ItemManager.CreateByItemID(itemId, amount, skin)`, `ItemManager.FindItemDefinition(...)`, `item.MoveToContainer(container, position, allowStack)`, `inventory.GetAmount(id)`, `inventory.Take(null, id, amount)` and `item.Drop(player.GetDropPosition(), player.GetDropVelocity())`. [L066](Academy-L066-Inventory-management) uses several of them.

## Step by step

### Part A: install the plugin

1. Create `ItemGrants.cs` (exact capitalisation) and paste in the code from the "Complete example" section.
2. Copy it into the plugin folder.

   Windows (PowerShell), Oxide:

   ```powershell
   Copy-Item .\ItemGrants.cs "C:\rustserver\oxide\plugins\ItemGrants.cs"
   ```

   Ubuntu (bash), Oxide:

   ```bash
   cp ./ItemGrants.cs ~/rustserver/oxide/plugins/ItemGrants.cs
   ```

   On Carbon use `carbon/plugins`.
3. Watch the console for the load line or a compile error.
4. Open the generated configuration file `oxide/config/ItemGrants.json` (Carbon: `carbon/configs/ItemGrants.json`). It lists the allowed shortnames with a maximum amount each, and the starter pack.

### Part B: grant permissions

5. Give yourself the administrator permission and, for testing, the starter permission:

   ```text
   oxide.grant user 76561198000000000 itemgrants.admin
   oxide.grant user 76561198000000000 itemgrants.starter
   ```

   On Carbon use `c.grant`. Replace the id with your SteamID64. In production, give `itemgrants.starter` to a group ([L047](Academy-L047-Permission-groups-and-roles)) and `itemgrants.admin` only to people you trust.

### Part C: try it

6. Join the server. Type `/grant wild wood 100`. Replace `wild` with part of your own name. You should receive 100 wood.
7. Type `/grant wild wood 999999`. The command should refuse because the amount is above the allowed maximum.
8. Type `/grant wild nonexistentitem 1`. The command should refuse because the item is not on the allow-list.
9. Type `/starterpack` and then `/starterpack` again. The second use should be refused.
10. To let a player claim again (for example after a wipe, see [L104](Academy-L104-Wipes-and-data-lifetime)), delete the file `oxide/data/ItemGrants.json` while the server is stopped, or empty its list, and reload the plugin.

### Part D: confirm the game members

11. In your editor, with your server's assemblies referenced, type `ItemManager.` and read the list offered. Look at `CreateByName`: note its parameters and return type. Type `player.GiveItem(` and read its signature. Use "Go to definition" on both. Do not copy the assemblies or the decompiled text into a repository or share them.

## Complete example

**ItemGrants.cs** (complete file)

```csharp
using System;
using System.Collections.Generic;
using Newtonsoft.Json;
using Oxide.Core;

namespace Oxide.Plugins
{
    [Info("Item Grants", "WildCat Studio", "1.0.0")]
    [Description("Safe item grants: an admin command and a once-per-player starter pack.")]
    public class ItemGrants : RustPlugin
    {
        private const string PermAdmin = "itemgrants.admin";
        private const string PermStarter = "itemgrants.starter";
        private const string DataName = "ItemGrants";
        private const int HardMaxAmount = 10000;

        private Settings settings = new Settings();
        private StoredData data = new StoredData();

        private class StarterEntry
        {
            public string Shortname = "wood";
            public int Amount = 100;
        }

        private class Settings
        {
            // shortname -> largest amount an admin may grant in one command
            [JsonProperty(ObjectCreationHandling = ObjectCreationHandling.Replace)]
            public Dictionary<string, int> AllowedItems = new Dictionary<string, int>
            {
                { "wood", 5000 },
                { "stones", 5000 },
                { "bandage", 20 }
            };

            [JsonProperty(ObjectCreationHandling = ObjectCreationHandling.Replace)]
            public List<StarterEntry> StarterPack = new List<StarterEntry>
            {
                new StarterEntry { Shortname = "wood", Amount = 100 },
                new StarterEntry { Shortname = "bandage", Amount = 2 }
            };
        }

        private class StoredData
        {
            public List<ulong> StarterClaimed = new List<ulong>();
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
            permission.RegisterPermission(PermAdmin, this);
            permission.RegisterPermission(PermStarter, this);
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
            if (settings.AllowedItems == null) settings.AllowedItems = new Dictionary<string, int>();
            if (settings.StarterPack == null) settings.StarterPack = new List<StarterEntry>();

            // Clamp every amount an administrator could mistype.
            var keys = new List<string>(settings.AllowedItems.Keys);
            foreach (string key in keys)
            {
                int limit = settings.AllowedItems[key];
                if (limit < 1) limit = 1;
                if (limit > HardMaxAmount) limit = HardMaxAmount;
                settings.AllowedItems[key] = limit;
            }

            foreach (StarterEntry entry in settings.StarterPack)
            {
                if (entry == null) continue;
                if (entry.Amount < 1) entry.Amount = 1;
                if (entry.Amount > HardMaxAmount) entry.Amount = HardMaxAmount;
            }

            try
            {
                data = Interface.Oxide.DataFileSystem.ReadObject<StoredData>(DataName);
            }
            catch (Exception ex)
            {
                PrintWarning("Data file could not be read, starting empty: " + ex.GetType().Name);
                data = new StoredData();
            }

            if (data == null) data = new StoredData();
            if (data.StarterClaimed == null) data.StarterClaimed = new List<ulong>();
        }

        private void SaveData()
        {
            Interface.Oxide.DataFileSystem.WriteObject(DataName, data);
        }

        [ChatCommand("grant")]
        private void CmdGrant(BasePlayer admin, string command, string[] args)
        {
            if (admin == null) return;

            if (!permission.UserHasPermission(admin.UserIDString, PermAdmin))
            {
                admin.ChatMessage("You do not have permission to use /grant.");
                return;
            }

            if (args == null || args.Length < 2)
            {
                admin.ChatMessage("Usage: /grant <player name or id> <shortname> [amount]");
                return;
            }

            string shortname = args[1].ToLowerInvariant();

            int limit;
            if (!settings.AllowedItems.TryGetValue(shortname, out limit))
            {
                admin.ChatMessage("That item is not on the allow-list.");
                return;
            }

            int amount = 1;
            if (args.Length >= 3 && !int.TryParse(args[2], out amount))
            {
                admin.ChatMessage("The amount must be a whole number.");
                return;
            }

            if (amount < 1 || amount > limit)
            {
                admin.ChatMessage("The amount must be between 1 and " + limit + " for this item.");
                return;
            }

            BasePlayer target = FindSingleOnline(args[0]);
            if (target == null)
            {
                admin.ChatMessage("Exactly one online player must match '" + args[0] + "'.");
                return;
            }

            if (!CanReceive(target))
            {
                admin.ChatMessage("That player cannot receive items right now.");
                return;
            }

            if (!Give(target, shortname, amount))
            {
                admin.ChatMessage("The item could not be created.");
                return;
            }

            Puts(admin.displayName + " (" + admin.UserIDString + ") granted " + amount + " x " + shortname + " to " + target.displayName + " (" + target.UserIDString + ")");
            admin.ChatMessage("Gave " + amount + " x " + shortname + " to " + target.displayName + ".");
        }

        [ChatCommand("starterpack")]
        private void CmdStarterPack(BasePlayer player, string command, string[] args)
        {
            if (player == null) return;

            if (!permission.UserHasPermission(player.UserIDString, PermStarter))
            {
                player.ChatMessage("You do not have permission to claim the starter pack.");
                return;
            }

            if (!CanReceive(player))
            {
                player.ChatMessage("You cannot claim the pack right now.");
                return;
            }

            if (data.StarterClaimed.Contains(player.userID))
            {
                player.ChatMessage("You have already claimed the starter pack.");
                return;
            }

            // Record the claim and save BEFORE giving anything.
            data.StarterClaimed.Add(player.userID);
            SaveData();

            int given = 0;
            foreach (StarterEntry entry in settings.StarterPack)
            {
                if (entry == null || string.IsNullOrEmpty(entry.Shortname)) continue;
                if (Give(player, entry.Shortname.ToLowerInvariant(), entry.Amount)) given++;
            }

            Puts(player.displayName + " (" + player.UserIDString + ") claimed the starter pack (" + given + " item types)");
            player.ChatMessage("Starter pack claimed.");
        }

        private bool CanReceive(BasePlayer target)
        {
            if (target == null) return false;
            if (!target.IsConnected) return false;
            if (!target.IsAlive()) return false;
            if (target.IsSleeping()) return false;
            return true;
        }

        private bool Give(BasePlayer target, string shortname, int amount)
        {
            if (amount < 1 || amount > HardMaxAmount) return false;

            Item item = ItemManager.CreateByName(shortname, amount);
            if (item == null)
            {
                PrintWarning("Unknown item shortname in grant or config: " + shortname);
                return false;
            }

            target.GiveItem(item);
            return true;
        }

        private BasePlayer FindSingleOnline(string search)
        {
            if (string.IsNullOrWhiteSpace(search) || search.Length > 64) return null;

            BasePlayer found = null;
            foreach (BasePlayer candidate in BasePlayer.activePlayerList)
            {
                if (candidate == null) continue;

                if (candidate.UserIDString == search) return candidate;

                string name = candidate.displayName;
                if (name != null && name.IndexOf(search, StringComparison.OrdinalIgnoreCase) >= 0)
                {
                    if (found != null) return null; // more than one match
                    found = candidate;
                }
            }

            return found;
        }
    }
}
```

The next fragment shows one way to handle a full inventory. The exact behaviour of `GiveItem` is not confirmed by the sources used for this course, so treat it as an idea to check in your editor.

*Fragment, not a complete file:*

```csharp
// UNVERIFIED: depends on what GiveItem returns and does when the inventory is full.
// Check its signature and behaviour in your own IDE first.
Item item = ItemManager.CreateByName(shortname, amount);
if (item != null && !target.GiveItem(item))
{
    // The drop expression below is confirmed from a published plugin.
    item.Drop(target.GetDropPosition(), target.GetDropVelocity());
}
```

## How the code works

### Structure of the file

The class holds three things. `Settings` is the configuration: an **allow-list** (a dictionary from shortname to the largest amount an administrator may grant) and a starter pack list. `StoredData` is the saved state: a list of ids that have already claimed the starter pack. The constants `PermAdmin`, `PermStarter` and `HardMaxAmount` are values the code never changes. `HardMaxAmount` of 10,000 is an upper limit that even a mistyped configuration cannot exceed. Both collections in `Settings` carry `[JsonProperty(ObjectCreationHandling = ObjectCreationHandling.Replace)]`. Without it, Newtonsoft starts from the default list or dictionary and adds the file's entries on top, so the starter pack would double at every load and an item an administrator removed from the allow-list would come back (see [Configuration classes](Academy-L054-Configuration-classes)).

### Loading and clamping

On the first load Oxide calls `LoadDefaultConfig` (which stores a default `Settings` object) and then `SaveConfig` (which writes it to the file), as in [Default configuration generation](Academy-L055-Default-configuration-generation). `Loaded()` then reads the configuration inside a `try`/`catch`, so a damaged JSON file does not stop the plugin. It then repairs missing parts (`null` lists), forces every limit into the range 1 to `HardMaxAmount`, and reads the data file the same way. Copying the keys into a new list before changing the dictionary avoids an error that C# raises when you change a collection while looping over it.

### `/grant`

The method checks, in this order: caller exists, permission, number of arguments, shortname on the allow-list, amount parses, amount within the limit for that item, exactly one matching target, target able to receive, item created. Each check ends with a short message and a `return`. Only when every check passes does the plugin create an item.

`int.TryParse` converts text to a number without throwing an error; it returns `false` for text such as `ten` or an empty value. Using `ToLowerInvariant()` on the shortname makes `/grant x WOOD 5` behave like `wood`.

The allow-list approach means unknown or dangerous items cannot be handed out even by a mistaken administrator command, and the per-item limit stops a typo such as an extra zero. After the item is given, the plugin writes one console line with both ids, the item and the amount.

### `/starterpack`

After the permission and state checks, the plugin looks for the player's id in the claimed list. If the id is there, the claim is refused. If it is not, the code adds the id and calls `SaveData()` **before** creating any item. If an error happened halfway through giving, the player would still count as having claimed. This is deliberate: the safer failure is "an administrator must repair one player's pack", not "a player can claim twice by triggering an error".

The loop reads the pack from the configuration and calls `Give` for each entry, skipping empty entries.

### `CanReceive`, `Give` and `FindSingleOnline`

`CanReceive` is the guard against giving to someone who is gone: it requires the object to exist, to be connected, alive and not sleeping. A **sleeper** is a player's body that stays in the world after they log out, and it should not receive items.

`Give` is the only place that creates items. It enforces the amount limit again (a second check costs almost nothing and protects against a mistake in a caller), creates the item with `ItemManager.CreateByName`, checks for `null` in case the shortname is unknown, and calls `GiveItem`. Having one function that creates items means one place to audit and one place to fix.

`FindSingleOnline` returns a player only when exactly one matches, or when the text is an exact id. If two players match the name it returns `null`, so the command refuses instead of guessing.

## Expected behavior

If the plugin loads, you should see it listed by `oxide.plugins` and a configuration file with the allow-list and the starter pack appear. An administrator typing `/grant <name> wood 100` is expected to see a confirmation and the target should receive 100 wood, and the server console is expected to show one line with both ids. An amount above the limit, an item not on the allow-list, a non-numeric amount, no matching player or several matching players are each expected to produce a refusal message and no item.

`/starterpack` is expected to give the configured items once. The second attempt is expected to be refused. The claim is expected to survive a plugin reload or a server restart because it is saved in the data file.

When the target's inventory is full, the plugin as written does not handle that case itself; what you see depends on what `GiveItem` does in your build of the game. This is why the lesson labels it unverified and asks you to confirm it.

## Common mistakes

| Mistake | Symptom | Fix |
| --- | --- | --- |
| Shortname with capital letters or a display name such as `Wood` or `Assault Rifle` | The item is not created; the console warns about an unknown shortname | Use the lower-case shortname; the code lower-cases command input |
| Shortname typo in the configuration file | The pack gives fewer items than listed | Read the console warning; correct the name |
| Creating an item and never placing it | Nothing appears in the inventory | Call `GiveItem` (or another placement) on the created item |
| Recording the claim after giving the items | An error halfway lets a player claim again | Record and save first, then give |
| Keeping the claim list only in memory | Everyone can claim again after a reload | Save to a data file |
| Reading the configuration in `Init` | Empty settings on first load | Read it in `Loaded` |
| Forgetting to register the permissions | Commands refuse everyone | Register in `Init`; grant with `oxide.grant` |
| Editing the data file while the server runs | The change is overwritten at the next save | Stop the server or unload the plugin first |

## Troubleshooting

- **"That item is not on the allow-list."** Add the shortname to `AllowedItems` in the configuration file, then run `oxide.reload ItemGrants` (Carbon: `c.reload ItemGrants`).
- **"Unknown item shortname" in the console.** The name is wrong for this game version. Look the correct shortname up in your editor or on a community item list, and remember it can change.
- **`/starterpack` always says already claimed.** The id is in `oxide/data/ItemGrants.json`. For testing, stop the server or unload the plugin and remove the id.
- **The plugin uses default settings although my file says otherwise.** The file contained invalid JSON; the plugin fell back to defaults in memory and warned in the console (the file itself is not rewritten). Repair the JSON ([L058](Academy-L058-Malformed-configuration-recovery)).
- **Items vanish or do not appear for a full inventory.** This depends on `GiveItem` behaviour that this course did not confirm. Test in your editor and on a development server.
- **Compile error on `CreateByName` or `GiveItem`.** A game update may have changed the parameters. Read the current signature in your editor.

## Security considerations

### The naive version

*Fragment, not a complete file:*

```csharp
// UNSAFE: do not use.
[ChatCommand("give")]
private void CmdGive(BasePlayer player, string command, string[] args)
{
    Item item = ItemManager.CreateByName(args[0], int.Parse(args[1]));
    player.GiveItem(item);
}
```

Why it is unsafe:

- **No permission check.** Every player can create any item.
- **`args[0]` and `args[1]` are used without checking they exist.** An empty command throws an error.
- **`int.Parse` on raw text.** Text that is not a number throws an error. A negative or enormous number is accepted.
- **No allow-list.** Players can request items you never meant to give.
- **No `null` check on the item.** An unknown name produces `null` and the next line fails.
- **No log and no cooldown.**

### Duplication and unlimited grants

Most "item duplication" bugs in plugins are not the game being cheated; they are plugin logic that creates items twice. Typical causes:

- **Reward before record.** The reward is given, then the claim is recorded, and an error between the two lets the claim repeat.
- **Two code paths.** A button and a command both give the same reward and neither checks a shared "already claimed" list.
- **Creating items inside a hook that fires when items change.** A hook such as `OnItemAddedToContainer` runs when any item is added, including items your own plugin added. Creating an item in response to it can start a loop.
- **Trusting a repeated callback.** A client or network can deliver the same request twice. A reward needs a one-time check on the server, not only a hidden button.

### The safer version

`ItemGrants` keeps a permission on each command, an allow-list with per-item limits, a hard global cap, a single `Give` function, claim-first ordering, a persistent claim list, a unique-target lookup, a check that the target can receive, and a console audit line. Further habits:

- **Stacking beyond limits.** A single stack larger than the game's normal maximum can cause odd behaviour. Keep per-item limits inside what is sensible for that item, and test an item before putting it in the allow-list. Whether the game splits an oversized amount for you when you call `GiveItem` was not confirmed here.
- **Giving to disconnected or dead players.** Always check the target immediately before giving, because a player may have left between the command and the reward.
- **Full inventory.** Decide what happens: refuse the command (so the reward is not consumed), or drop the item at the player's feet. Never assume success.
- **Official paid items.** Facepunch's server guidelines say operators must not give paid Facepunch DLC to players who do not own it. Do not add such items to a free starter pack without reading the guidelines yourself; this is not legal advice.
- **Never accept a free-form amount or item from an untrusted source** such as a web request or a chat message sent by a non-admin.

## Performance considerations

- Creating and giving a handful of items is cheap when a human triggers it. Do not create items every tick or in a loop over all players without a reason.
- `FindSingleOnline` loops over all online players once per command. Fine for a command; avoid it in hot hooks.
- `SaveData()` writes a small file. Call it when something changes (a claim), not on a timer every second. For a long list or many writes, save on `OnServerSave` and in `Unload` instead and accept a small risk of losing the last few claims after a crash. That is a trade-off to choose on purpose.
- Do not subscribe to `OnItemAddedToContainer` unless you need it; it runs for every item added anywhere, including items your own plugin creates.
- Keep the configuration object in memory. Do not re-read the file for every command.

## Practice exercises

1. Add `rock` and `torch` to the allow-list with sensible limits, reload the plugin and grant each to yourself.
2. Make `/grant` refuse to give an item to the administrator who typed the command unless a configuration setting `AllowSelfGrant` is true.
3. Add a `/starterreset <player>` administrator command that removes one player's id from the claimed list and saves the data file, with its own permission and a log line.
4. Change the starter pack so that it is given only if the inventory has room, and otherwise tells the player to make space and does not record the claim. Describe in a comment which game member you would need to count free slots, and mark it unverified.
5. Write down, in plain text, three ways an error could let a player claim a reward twice in your own plugin idea, and how you would prevent each.

## Exercise solutions

<details>
<summary>Solution 1</summary>

Add two lines to the dictionary initialiser in `Settings`, for example `{ "rock", 5 }` and `{ "torch", 10 }`. Because the configuration file already exists, change the file itself, or delete it and let the plugin create a new one, then reload. Shortnames are lower case.

</details>


<details>
<summary>Solution 2</summary>

Add `public bool AllowSelfGrant = false;` to `Settings`. In `CmdGrant`, after the target is found, add `if (target == admin && !settings.AllowSelfGrant) { admin.ChatMessage("Self-grants are disabled."); return; }`. This is a small example of making a risky behaviour opt-in.

</details>


<details>
<summary>Solution 3</summary>

Create a permission `itemgrants.reset`, register it in `Init`, and add a chat command that checks it, finds the target with `FindSingleOnline`, calls `data.StarterClaimed.Remove(target.userID)`, calls `SaveData()` and writes a `Puts` line with both ids. Resetting a claim is as sensitive as giving items, so it needs its own permission and a log.

</details>


<details>
<summary>Solution 4</summary>

You would need to know how many free slots the main and belt containers have. No member for that is confirmed; you would look for a capacity member and a list of items on the container type in your IDE. Until you have confirmed them, keep the comment and the plain `GiveItem` call. The claim should be recorded only after the room check passes, since refusing the pack means no reward was given.

</details>


<details>
<summary>Solution 5</summary>

Example answers: (1) an exception between recording and giving, so record first and accept manual repair; (2) two commands that give the same reward, so share one claimed list and one `Give` function; (3) the plugin reloads before the list is saved, so save immediately after recording. Add a fourth if you thought of one.

</details>


## Knowledge check

**Question:** Why does `/starterpack` save the claim before giving the items?

- Because saving is faster than giving
- So that an error during giving cannot let the same player claim again
- Because `GiveItem` requires a saved file
- Because Oxide forbids giving items first

<details>
<summary>Show the answer</summary>

**Answer:** So that an error during giving cannot let the same player claim again

Recording first makes the safe failure "a missing item" rather than "a duplicate reward".

</details>


**Question:** What does `ItemManager.CreateByName(shortname, amount)` do in this lesson, and what must you check afterwards?

- It adds the item to the inventory; nothing to check
- It creates an item that is not yet placed anywhere; check that the result is not null, then place it with `GiveItem`
- It deletes an item
- It looks up a player by name

<details>
<summary>Show the answer</summary>

**Answer:** It creates an item that is not yet placed anywhere; check that the result is not null, then place it with `GiveItem`

Creating and placing are two steps, and an unknown shortname may give no item.

</details>


**Question:** Why does the plugin use an allow-list of shortnames with a maximum per item?

- A mistaken or malicious command cannot hand out unintended items or huge amounts
- Because the game cannot create other items
- To make the configuration shorter
- Because Oxide requires lists

<details>
<summary>Show the answer</summary>

**Answer:** A mistaken or malicious command cannot hand out unintended items or huge amounts

Limits turn a printing press into a controlled tool.

</details>


**Question:** Before giving an item to a target, which check protects against rewarding someone who has left?

- Checking the item name
- Checking the command was typed in lower case
- Checking the target is not null, connected, alive and not sleeping, immediately before giving
- Checking the server name

<details>
<summary>Show the answer</summary>

**Answer:** Checking the target is not null, connected, alive and not sleeping, immediately before giving

The player's state can change between the command and the reward.

</details>


## Further reading

- [Oxide data storage guide](https://docs.oxidemod.com/guides/developers/data-storage): how `ReadObject` and `WriteObject` store plugin data files.
- [Oxide plugin guidelines](https://docs.oxidemod.com/guides/developers/plugin-guidelines): naming and permission conventions that this lesson follows.
- [Oxide plugin best practices](https://docs.oxidemod.com/guides/developers/best-practices): validate input and protect data.
- [Oxide hook index](https://docs.oxidemod.com/hooks/index): where to read the item-related hooks such as `OnItemAddedToContainer`.
- [Published Kits plugin on uMod](https://umod.org/plugins/Kits.cs): a real plugin where the item creation and container expressions used in this lesson and the next appear. Read it for ideas; do not copy it.
- [Facepunch server guidelines](https://facepunch.com/legal/servers): the rules on giving paid items; read them yourself.


---

← [L064 Health, hunger and hydration](Academy-L064-Health-hunger-and-hydration) | [L066 Inventory management](Academy-L066-Inventory-management) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
