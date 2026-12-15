[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L076 Buttons and callbacks

| | |
| --- | --- |
| Module | 9 · Custom user interfaces |
| Level | Intermediate |
| Time | About 45 minutes |
| Framework | Oxide |

**What you will learn**

- Create a CuiButton whose Command runs a console command
- Write a ConsoleCommand callback that finds the caller from the argument object
- Re-check permission, validate arguments, check state and rate-limit inside the callback
- Explain why a button command is the same as a command a player can type by hand

**Before you start**

- [L074 First interface panel](Academy-L074-First-interface-panel)
- [L049 Console commands and command contexts](Academy-L049-Console-commands-and-command-contexts)
- [L050 Arguments and input validation](Academy-L050-Arguments-and-input-validation)
- [L051 Cooldowns and rate limiting](Academy-L051-Cooldowns-and-rate-limiting)


## In plain English

A button in the Rust CUI is a rectangle with a command attached. The command is a piece of text, such as `buttondemo_claim 0`. When a player clicks the button, the player's game runs that text as a **console command**, exactly as if the player had opened the F1 console and typed it. The server plugin that registered a console command with that name then runs. That plugin method is called a **callback**: code you wrote, called back when something happens.

You register the callback with the `[ConsoleCommand("name")]` attribute (an **attribute** is a label in square brackets above a method that tells Oxide how to treat it). The method takes one parameter, `ConsoleSystem.Arg arg`, an object that carries everything about the call: who ran it and which words came after the command name.

Everything about security in this lesson follows from one fact: **the command is only text, and anyone can type text.** The button is a convenience for people who are playing honestly. A player who wants to cheat does not click your button; they type your command into the console, with whatever words they like, whether or not you ever showed them the button. This is an inference from how buttons are built (the Oxide documentation does not state it), and Carbon's documentation states that a `[ConsoleCommand]` works from the F1 console. So every callback must behave as though it was called by a stranger. That gives a checklist you will use in every interface plugin:

1. **Who is calling?** Find the player. If there is none (the command came from the server console), stop.
2. **Are they allowed?** Check the permission again, inside the callback, even though only permitted players were shown the button.
3. **Is the request well formed?** Check that arguments exist and are the number and kind you expect.
4. **Is every value acceptable?** Use the argument only to choose from a list that the server owns. Never use it as the item, the amount, the player or the price itself.
5. **Does it make sense right now?** Is the player in the state in which this button is meaningful (for example, the menu is open)?
6. **Is it too often?** Rate-limit each player.
7. **Only then do the thing.**

This lesson builds a small plugin with three buttons that each give a fixed pack of resources, and shows an unsafe version beside the safe one so you can see exactly what each check prevents.

## Compatibility and framework notes

This lesson targets Oxide and Carbon. `CuiButton`, `CuiButtonComponent` and `[ConsoleCommand]` are common to both, and Carbon's console command attribute works from the player's F1 console and the server console.

- **Oxide:** `[ConsoleCommand("name")]` with `void Handler(ConsoleSystem.Arg arg)`.
- **Carbon:** the same attribute works. Carbon additionally offers `[ProtectedCommand]`, which gives the command a randomised client-callable name for use with CUI buttons, and the `[Cooldown]` attribute (milliseconds). These are Carbon-only and not used in the example.

> **Carbon note:** `Carbon.Components.CUI` has `CreateButton` and `CreateProtectedButton` with the same parameters, and what the protected variant protects was not checked for this course. Treat a randomised command name as obscurity, not authorisation: a callback must still re-check permission and validate everything, on Carbon as on Oxide.

> **Unverified:** Game members such as `BasePlayer`, `player.UserIDString`, `ItemManager.CreateByName` and `player.GiveItem` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

> **Unverified:** `arg.Args` (the words after the command name, expected to be `null` or a string array) and `arg.Player()` (the calling player) are expected to exist but were not confirmed against the game's `ConsoleSystem.Arg`. The example null-checks both. Confirm them in your IDE before using them in production.

## Step by step

1. Create `ButtonDemo.cs` (file name equals class name).
2. Paste in the complete example and save.
3. Copy it into the plugin folder.

   Windows (PowerShell):

   ```powershell
   Copy-Item .\ButtonDemo.cs C:\rustserver\oxide\plugins\
   ```

   Ubuntu (bash):

   ```bash
   cp ./ButtonDemo.cs ~/rustserver/oxide/plugins/
   ```

   Carbon: use `carbon/plugins`.
4. Grant the permission. Oxide: `oxide.grant user YourName buttondemo.use`. Carbon: `c.grant user YourName buttondemo.use`.
5. In game type `/buttondemo` and press one of the three buttons. You should receive the pack and a chat message.
6. Press the same button again at once. You should be told to wait.
7. Open the F1 console and type `buttondemo_claim 99`. You should receive nothing. Type `buttondemo_claim wood 5000` and `buttondemo_claim` with no words. You should receive nothing from either.
8. Remove the permission (`oxide.revoke user YourName buttondemo.use`; Carbon `c.revoke ...`) and type `buttondemo_claim 0` in the console while the panel is still open. You should be refused, because the callback checks again.

## Complete example

Oxide-style plugin; it should also load on Carbon.

**ButtonDemo.cs** (complete file)

```csharp
using System;
using System.Collections.Generic;
using System.Globalization;
using Oxide.Game.Rust.Cui;
using UnityEngine;

namespace Oxide.Plugins
{
    [Info("ButtonDemo", "WildCat Studio", "1.0.0")]
    [Description("Three buttons, each with a safe server-side callback")]
    public class ButtonDemo : RustPlugin
    {
        private const string PermUse = "buttondemo.use";
        private const string PanelName = "ButtonDemo_Root";
        private const double MinSecondsBetweenClaims = 5.0;

        private class Pack
        {
            public string Label;
            public string Shortname;
            public int Amount;
        }

        // The server owns this table. The client can only ask for a position in it.
        private readonly List<Pack> packs = new List<Pack>
        {
            new Pack { Label = "Wood x100", Shortname = "wood", Amount = 100 },
            new Pack { Label = "Stone x100", Shortname = "stone", Amount = 100 },
            new Pack { Label = "Cloth x50", Shortname = "cloth", Amount = 50 }
        };

        private readonly HashSet<string> openFor = new HashSet<string>();
        private readonly Dictionary<string, DateTime> lastClaim = new Dictionary<string, DateTime>();

        void Init()
        {
            permission.RegisterPermission(PermUse, this);
        }

        void Unload()
        {
            foreach (BasePlayer player in BasePlayer.activePlayerList)
            {
                if (openFor.Contains(player.UserIDString))
                {
                    CuiHelper.DestroyUi(player, PanelName);
                }
            }
            openFor.Clear();
            lastClaim.Clear();
        }

        void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            openFor.Remove(player.UserIDString);
            lastClaim.Remove(player.UserIDString);
        }

        [ChatCommand("buttondemo")]
        void CmdOpen(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, PermUse))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }
            ShowPanel(player);
        }

        [ConsoleCommand("buttondemo_close")]
        void CmdClose(ConsoleSystem.Arg arg)
        {
            BasePlayer player = arg.Player();
            if (player == null)
            {
                return;
            }
            openFor.Remove(player.UserIDString);
        }

        [ConsoleCommand("buttondemo_claim")]
        void CmdClaim(ConsoleSystem.Arg arg)
        {
            // 1. Who is calling?
            BasePlayer player = arg.Player();
            if (player == null)
            {
                return;
            }

            // 2. Are they allowed? Checked again, even though the button was only shown to permitted players.
            if (!permission.UserHasPermission(player.UserIDString, PermUse))
            {
                player.ChatMessage("You do not have permission to use this.");
                return;
            }

            // 3. Is the request well formed? Exactly one word.
            string[] words = arg.Args;
            if (words == null || words.Length != 1)
            {
                return;
            }

            // 4. Is the value acceptable? A plain whole number that points into our own table.
            int index;
            if (!int.TryParse(words[0], NumberStyles.None, CultureInfo.InvariantCulture, out index))
            {
                return;
            }
            if (index < 0 || index >= packs.Count)
            {
                return;
            }

            // 5. Does it make sense now? The player must have opened the panel through the chat command.
            if (!openFor.Contains(player.UserIDString))
            {
                return;
            }

            // 6. Is it too often?
            DateTime now = DateTime.UtcNow;
            DateTime last;
            if (lastClaim.TryGetValue(player.UserIDString, out last)
                && (now - last).TotalSeconds < MinSecondsBetweenClaims)
            {
                player.ChatMessage("Please wait a few seconds before claiming again.");
                return;
            }
            lastClaim[player.UserIDString] = now;

            // 7. Do the thing, using data from our table, never data from the command.
            Pack pack = packs[index];
            var item = ItemManager.CreateByName(pack.Shortname, pack.Amount);
            if (item == null)
            {
                PrintWarning("Could not create item '" + pack.Shortname + "'. Check the short name.");
                return;
            }

            player.GiveItem(item);
            player.ChatMessage("You received " + pack.Label + ".");
        }

        private static string Fmt(float value)
        {
            return value.ToString("0.###", CultureInfo.InvariantCulture);
        }

        private void ShowPanel(BasePlayer player)
        {
            CuiHelper.DestroyUi(player, PanelName);

            CuiElementContainer container = new CuiElementContainer();

            container.Add(new CuiPanel
            {
                Image = new CuiImageComponent { Color = "0.1 0.1 0.12 0.92" },
                RectTransform = new CuiRectTransformComponent { AnchorMin = "0.35 0.3", AnchorMax = "0.65 0.7" },
                CursorEnabled = true
            }, "Overlay", PanelName);

            for (int i = 0; i < packs.Count; i++)
            {
                float top = 0.9f - i * 0.2f;
                container.Add(new CuiButton
                {
                    Button = new CuiButtonComponent
                    {
                        Command = "buttondemo_claim " + i,
                        Color = "0.2 0.4 0.2 1"
                    },
                    RectTransform = new CuiRectTransformComponent
                    {
                        AnchorMin = "0.1 " + Fmt(top - 0.15f),
                        AnchorMax = "0.9 " + Fmt(top)
                    },
                    Text = new CuiTextComponent
                    {
                        Text = packs[i].Label,
                        FontSize = 16,
                        Align = TextAnchor.MiddleCenter,
                        Color = "1 1 1 1"
                    }
                }, PanelName);
            }

            container.Add(new CuiButton
            {
                Button = new CuiButtonComponent
                {
                    Command = "buttondemo_close",
                    Close = PanelName,
                    Color = "0.6 0.15 0.15 1"
                },
                RectTransform = new CuiRectTransformComponent { AnchorMin = "0.3 0.03", AnchorMax = "0.7 0.15" },
                Text = new CuiTextComponent
                {
                    Text = "Close",
                    FontSize = 14,
                    Align = TextAnchor.MiddleCenter,
                    Color = "1 1 1 1"
                }
            }, PanelName);

            if (CuiHelper.AddUi(player, container))
            {
                openFor.Add(player.UserIDString);
            }
        }
    }
}
```

## How the code works

- **The `Pack` table.** `Pack` is a small class that groups a label, an item short name and an amount. The list `packs` is the only place these numbers exist. The button never carries a short name or an amount; it carries a position in the list (`0`, `1` or `2`). This is the central design choice: the client may only choose from what the server offers.
- **`openFor` and `lastClaim`.** One records which players have the panel open; the other records the time of each player's last claim. Both are cleared in `Unload()` and trimmed in `OnPlayerDisconnected`, so they cannot grow without bound.
- **The button.** `Command = "buttondemo_claim " + i` makes the text `buttondemo_claim 0`, `buttondemo_claim 1` and so on. The `Fmt` helper writes decimal numbers with a full stop whatever the server's regional settings are, as in [L075](Academy-L075-Labels-colors-and-typography). The button's rectangle is calculated in a loop: each button sits 0.2 of the panel's height below the previous one.
- **The callback, step by step.** `CmdClaim` is a numbered checklist:
  1. `arg.Player()` returns the caller. If it is `null` the command did not come from a player.
  2. `permission.UserHasPermission` is called again.
  3. `arg.Args` is the list of words after the command name. It must exist and contain exactly one word.
  4. `int.TryParse` tries to turn the word into a whole number and tells you whether it worked. `NumberStyles.None` accepts only digits, so signs, spaces and decimal points are rejected, and `InvariantCulture` removes regional effects. Then the number is checked against the list size.
  5. The player must be in the open set. This catches commands typed by a player who never opened the panel.
  6. The time since the last claim is compared with the limit; `DateTime.UtcNow` is the current clock time in UTC.
  7. Only then is the item created from the table and given to the player. `ItemManager.CreateByName` returns nothing when the short name is wrong, so the result is checked.
- **Why `return` with no message in steps 3 to 5.** A malformed request is not an honest mistake from a button, since the button always sends valid text. Silently ignoring it gives an attacker no information.

## Expected behavior

If the plugin loads, a permitted player typing `/buttondemo` should see three green buttons and a Close button. Pressing a green button should give the displayed pack and print a confirmation. A second press within five seconds should show the wait message. Typing `buttondemo_claim 99`, `buttondemo_claim -1`, `buttondemo_claim wood`, `buttondemo_claim 1 2` or `buttondemo_claim` in the console should give nothing. After the permission is revoked, pressing a button should show the refusal message instead of giving items.

If the inventory is full, what happens to the item depends on how the game handles `GiveItem`. This course did not check it, so test it yourself.

## Common mistakes

- **Trusting a number or name from the button.** Putting `wood 100` into the command and reading the item and amount from the arguments lets any player ask for anything.
- **Skipping the permission check in the callback** because "only admins see the button".
- **No null checks.** `arg.Args[0]` when `Args` is `null` throws an error.
- **`int.Parse` instead of `TryParse`.** `int.Parse` throws an exception (an error that interrupts the code) when the text is not a number.
- **Giving the player something before the rate limit is updated.** Set the time before the slow work, as the example does.
- **Forgetting disconnect cleanup.** The dictionary of times grows with each new player.
- **Using the same command name in two plugins.** Use a unique prefix such as `buttondemo_`. See [L105](Academy-L105-Designing-commands-names-help-text-and-conflicts).
- **Command names in capitals.** Use lower case with underscores.

## Troubleshooting

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Pressing a button does nothing | Callback returned early | Add temporary `Puts` calls after each check to see which step stopped it |
| "Unknown command" in the console | Typo in `Command` or in `[ConsoleCommand]` | Make both strings identical and lower case |
| Everything works except giving items | Wrong short name | Check the log for the warning from `PrintWarning` |
| Works for you but not for a tester | Permission not granted | Grant it to the tester or their group |
| Rate limit never lets anyone claim | Time stored before a failed step, or clock confusion | Check the order of the steps and use `DateTime.UtcNow` for both values |

## Security considerations

**Naive version.** This is what many first interface plugins look like:

*Fragment, not a complete file:*

```csharp
[ConsoleCommand("buttondemo_give")]
void CmdGiveNaive(ConsoleSystem.Arg arg)
{
    BasePlayer player = arg.Player();
    string shortname = arg.Args[0];
    int amount = int.Parse(arg.Args[1]);
    player.GiveItem(ItemManager.CreateByName(shortname, amount));
}
```

The button would send `buttondemo_give wood 100`. It is unsafe for every item on the checklist.

- **No permission check.** Anyone, including players who were never shown the button, can type the command.
- **Arguments from the client are used as the item and the amount.** A player types `buttondemo_give scrap 500000` and receives half a million scrap. The server trusts a value it does not own. Negative or enormous amounts are also possible.
- **No null or format checks.** Without arguments, `arg.Args[0]` throws; with a non-number, `int.Parse` throws. Repeated errors fill the log and can hide real problems.
- **No state check.** The command works at any time, from any place, including a server console without a player (`player` is empty, so the next line fails).
- **No rate limit.** A script bound to a key can call it a hundred times a second.
- **No audit trail.** Nothing records that an item was given.

**Safer version.** The complete example fixes each of these. It also names what it does not do: because the client may still pick any valid index, an honest or dishonest player can claim each pack as often as the rate limit allows. A real plugin would also limit total claims, for example once per wipe or per hour, using persistent data from [L059](Academy-L059-Persistent-player-data). The state check in step 5 is not a lock: a player who opened the panel once can keep sending the command until the close command arrives. Permission, a closed list of values and the rate limit are the real protections; state is a sanity check. Because `OnPlayerDisconnected` forgets the claim time, a player who reconnects can claim again at once; keep the times in persistent data if that matters. Consider logging claims with `Puts`; if you log player identifiers, read [L093](Academy-L093-Credentials-and-player-privacy) on privacy.

## Performance considerations

- A callback runs on the main server thread when a client sends the command. Keep it short: a few comparisons and one item creation. Do not read files, call web services or loop over all players inside it.
- Validation order matters. Cheap checks (null, count, range) come before expensive ones (creating items). This also means a flood of invalid commands costs the server very little.
- Each player adds one `HashSet` entry and one `Dictionary` entry. Clean both on disconnect so a long-running server does not collect old entries.
- Do not rebuild the container on every click. Build once per open; if a click changes what is displayed, update only the part that changed ([L078](Academy-L078-Interface-updates-and-cleanup)).

## Practice exercises

1. Change the rate limit to 2 seconds and the Wood pack to 250. What do you need to edit and what does not change?
2. Add a fourth pack of your choice and check that the button appears and the callback accepts index 3.
3. Add a second permission `buttondemo.vip` that doubles the amount for permitted players. Where does the check belong: when drawing the button, in the callback or both?
4. Add a daily limit of 20 claims per player held in a dictionary of counts, reset when the plugin reloads. Explain what is weak about "reset on reload".
5. Write down every way a hostile player could call `buttondemo_claim` with a bad value, and for each name the line of the checklist that stops it.

## Exercise solutions

<details>
<summary>Solution 1</summary>

Change `MinSecondsBetweenClaims = 2.0` and the `Amount` for Wood to `250` (and the label text to match, since the label is a separate string). Nothing in the callback changes, because it reads the table and the constant.

</details>


<details>
<summary>Solution 2</summary>

Add `new Pack { Label = "Metal ore x50", Shortname = "metal.ore", Amount = 50 }` to the list. The loop draws four buttons, but the spacing is set for three: the fourth button would sit directly against the Close button with no gap. Reduce the spacing from `0.2f` to `0.17f` and the button height from `0.15f` to `0.14f`. Confirm the short name in your server's item list.

</details>


<details>
<summary>Solution 3</summary>

Both. The button may show a larger label for VIPs, but the callback decides the real amount by checking `permission.UserHasPermission(player.UserIDString, "buttondemo.vip")` when it creates the item. Drawing a label changes only what the player reads; the callback changes what the player receives.

</details>


<details>
<summary>Solution 4</summary>

Keep `Dictionary<string, int> claimCount`. Before giving the item, check `claimCount.TryGetValue(...)` and refuse at 20, then increment. Resetting on reload is weak because an administrator, or a crash, restarts the count, and a player might provoke a reload. Persistent data survives reloads ([L059](Academy-L059-Persistent-player-data)).

</details>


<details>
<summary>Solution 5</summary>

No arguments or more than one word (such as `1 2`): step 3. A non-number such as `wood` or `1.5`, a negative number such as `-1` or a sign: step 4's `TryParse` with `NumberStyles.None`. A number out of range such as `99`: step 4's range check. Called from the server console: step 1. Called without permission: step 2. Called without opening the panel: step 5. Called too quickly: step 6.

</details>


## Knowledge check

**Question:** What does a button's `Command` string do when the button is pressed?

- Calls a C# method directly on the server
- Runs a console command on the client, which reaches the matching callback
- Sends a chat message to everyone
- Reloads the plugin

<details>
<summary>Show the answer</summary>

**Answer:** Runs a console command on the client, which reaches the matching callback

The button carries text that is run as a console command. A plugin receives it through a `[ConsoleCommand]` handler.

</details>


**Question:** Why must a callback check permission even if only permitted players see the button?

- Permissions can expire every minute
- The client hides buttons unreliably
- A player can type the same command by hand without ever seeing the button
- Oxide requires two checks

<details>
<summary>Show the answer</summary>

**Answer:** A player can type the same command by hand without ever seeing the button

Hiding a button is not access control. The handler is the lock.

</details>


**Question:** Which is the safest way to decide which item to give?

- Read the short name from `arg.Args[0]`
- Read the short name and check it contains no spaces
- Read a position and use it to pick a pack from a table the server owns
- Build the item name from the player's name

<details>
<summary>Show the answer</summary>

**Answer:** Read a position and use it to pick a pack from a table the server owns

Values from the client are choices among server-owned options, never the data themselves.

</details>


**Question:** Why use `int.TryParse` rather than `int.Parse` on `arg.Args[0]`?

- `TryParse` is faster at everything
- `TryParse` reports failure without throwing an error when the text is not a number
- `Parse` does not exist on Oxide
- `TryParse` checks the permission

<details>
<summary>Show the answer</summary>

**Answer:** `TryParse` reports failure without throwing an error when the text is not a number

Players can send any text; the callback must handle that calmly.

</details>


## Further reading

- [Oxide basic CUI guide](https://github.com/OxideMod/Oxide.Docs/tree/main/docs/guides/developers/basic-cui/basic-cui.md): the official example of a button command.
- [RustCui.cs in Oxide.Rust](https://github.com/OxideMod/Oxide.Rust/blob/develop/src/RustCui.cs): the members of `CuiButton` and `CuiButtonComponent`, including `Command` and `Close`.
- [Oxide attributes guide](https://docs.oxidemod.com/guides/developers/attributes): `[ConsoleCommand]` and the handler signature.
- [Oxide permissions guide](https://docs.oxidemod.com/guides/developers/permissions): `UserHasPermission` and permission naming.
- [Carbon CUI.cs](https://github.com/CarbonCommunity/Carbon/tree/main/src/Carbon.Components/Carbon.Common/src/Carbon/Components/CUI.cs): Carbon's `CreateButton` and `CreateProtectedButton` signatures (Carbon only).


---

← [L075 Labels, colors and typography](Academy-L075-Labels-colors-and-typography) | [L077 Anchors, offsets and screen scaling](Academy-L077-Anchors-offsets-and-screen-scaling) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
