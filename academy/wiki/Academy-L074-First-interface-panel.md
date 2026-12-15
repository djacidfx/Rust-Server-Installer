[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L074 First interface panel

| | |
| --- | --- |
| Module | 9 · Custom user interfaces |
| Level | Intermediate |
| Time | About 40 minutes |
| Framework | Oxide |

**What you will learn**

- Build a panel with a label and a button using CuiElementContainer
- Send the panel to one player with CuiHelper.AddUi and remove it with CuiHelper.DestroyUi
- Choose a parent layer and a unique element name
- Remove the panel for every player when the plugin unloads

**Before you start**

- [L073 Rust CUI fundamentals](Academy-L073-Rust-CUI-fundamentals)
- [L028 First chat command](Academy-L028-First-chat-command)
- [L037 Plugin and server lifecycle](Academy-L037-Plugin-and-server-lifecycle)


## In plain English

In [L073](Academy-L073-Rust-CUI-fundamentals) you built a description of an interface and printed it as text. This lesson sends one to a real player. You will make a small dark box in the middle of the screen with a line of text and a close button, shown when a player types `/firstpanel`.

Three ideas carry the whole lesson.

**First, a panel is just a rectangle.** In the CUI a `CuiPanel` is a coloured rectangle placed relative to its parent. Everything else (text, buttons) is placed inside it by giving those things the panel's name as their parent. If you move the panel, the things inside move with it. You decide where a rectangle goes with two corners given as fractions: `AnchorMin` is the lower-left corner and `AnchorMax` the upper-right, both written as two numbers in a string such as `"0.3 0.3"`. Zero means the left or bottom edge of the parent, one means the right or top edge.

**Second, a name is a handle.** Every element has a name. When you add the panel you choose it (here, `FirstPanel_Root`). Later you pass that exact name to `CuiHelper.DestroyUi(player, name)` to take the panel away. If you let the system generate a random name you can never find the element again, so name everything you need to remove.

**Third, anything you show, you must also clean up.** The interface lives on the player's computer. If your plugin is unloaded or reloaded (which happens every time you save the file while developing), the server forgets everything about the panel, but the player's screen still shows it. The player can be left staring at a panel with a dead button. So a plugin that shows an interface also destroys it in `Unload()`, the method Oxide calls when the plugin is removed, and it forgets players who leave. This lesson does that in the simplest possible way. [L078](Academy-L078-Interface-updates-and-cleanup) turns it into a complete practice.

The panel also needs the **cursor**. Rust normally hides the mouse pointer while you play, so a button cannot be clicked. Setting `CursorEnabled = true` on the panel asks the client to show a pointer for as long as the panel exists. That is why the close button has to destroy the panel: otherwise the player would be stuck with a pointer and no way back.

## Compatibility and framework notes

This lesson targets Oxide and works the same way on Carbon, because Carbon provides its own copy of `CuiHelper` in the namespace `Oxide.Game.Rust.Cui` with the same `AddUi` and `DestroyUi` methods.

- **Same on both:** `CuiElementContainer`, `CuiPanel`, `CuiLabel`, `CuiButton`, the component classes, `CuiHelper.AddUi`, `CuiHelper.DestroyUi`, the `[ChatCommand]` and `[ConsoleCommand]` attributes, and the hooks `Unload` and `OnPlayerDisconnected`.
- **Carbon only:** `CuiHelper.GetActivePanelList(player)` and `DestroyActivePanelList(player, except)` track panels for you. Their exact behaviour was not checked for this course. This lesson does not use them, because Oxide does not have them.
- **Plugin folders:** Oxide `oxide/plugins`, Carbon `carbon/plugins`. Reload commands: Oxide `oxide.reload FirstPanel`, Carbon `c.reload FirstPanel`.

> **Carbon note:** The `Carbon.Components.CUI` struct (a pooled builder with methods such as `CreatePanel` and `CreateText`) exists only on Carbon. If you meet Carbon plugins that use it, they will not load on Oxide. See [L088](Academy-L088-Carbon-specific-features-and-compatibility).

> **Unverified:** Game members such as `BasePlayer`, `BasePlayer.activePlayerList`, `player.UserIDString` and `ConsoleSystem.Arg` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies. In particular `arg.Player()` is the usual way to find who ran a console command, but its exact behaviour was not checked for this course.

> **Unverified:** What the client does when two elements with the same name are added was not checked for this course. The example destroys any old copy before adding a new one so it never has to find out. The exact effect of `CursorEnabled` was also not fully checked; the guide describes the cursor component as the thing that lets players click buttons.

> **Unverified:** Whether destroying a parent element also removes its children is client behaviour that was not checked in source for this course. The examples in this module rely on the common behaviour that children go with their parent. If a child remains on your client, destroy it by name as well.

## Step by step

1. Create the file `FirstPanel.cs` (capital F and capital P; the file name equals the class name).
2. Paste in the complete example below and save.
3. Copy it into the plugin folder.

   Windows (PowerShell):

   ```powershell
   Copy-Item .\FirstPanel.cs C:\rustserver\oxide\plugins\
   ```

   Ubuntu (bash):

   ```bash
   cp ./FirstPanel.cs ~/rustserver/oxide/plugins/
   ```

   For Carbon, use the `carbon/plugins` folder.
4. Confirm in the server console that the plugin loaded without errors.
5. Give yourself the permission. Oxide: `oxide.grant user YourName firstpanel.use`. Carbon: `c.grant user YourName firstpanel.use`.
6. Join the server and type `/firstpanel` in chat. A panel should appear with a pointer.
7. Press the close button. The panel should disappear and the pointer should go away.
8. Open the panel again, then reload the plugin from the server console. The panel should disappear by itself, because `Unload()` removes it.

## Complete example

Oxide-style plugin; it should also load on Carbon.

**FirstPanel.cs** (complete file)

```csharp
using System.Collections.Generic;
using Oxide.Game.Rust.Cui;
using UnityEngine;

namespace Oxide.Plugins
{
    [Info("FirstPanel", "WildCat Studio", "1.0.0")]
    [Description("Shows one small panel with a label and a close button")]
    public class FirstPanel : RustPlugin
    {
        private const string PermUse = "firstpanel.use";
        private const string PanelName = "FirstPanel_Root";

        // Ids of players who currently have the panel open.
        private readonly HashSet<string> openFor = new HashSet<string>();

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
        }

        void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            openFor.Remove(player.UserIDString);
        }

        [ChatCommand("firstpanel")]
        void CmdFirstPanel(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, PermUse))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            ShowPanel(player);
        }

        [ConsoleCommand("firstpanel_close")]
        void CmdClose(ConsoleSystem.Arg arg)
        {
            BasePlayer player = arg.Player();
            if (player == null)
            {
                return;
            }

            // The button's Close setting already removed the panel on the client.
            // This only updates the server's own record.
            openFor.Remove(player.UserIDString);
        }

        private void ShowPanel(BasePlayer player)
        {
            // Never add a second copy under the same name.
            CuiHelper.DestroyUi(player, PanelName);

            CuiElementContainer container = new CuiElementContainer();

            container.Add(new CuiPanel
            {
                Image = new CuiImageComponent { Color = "0.1 0.1 0.1 0.9" },
                RectTransform = new CuiRectTransformComponent
                {
                    AnchorMin = "0.3 0.3",
                    AnchorMax = "0.7 0.7"
                },
                CursorEnabled = true
            }, "Overlay", PanelName);

            container.Add(new CuiLabel
            {
                Text = new CuiTextComponent
                {
                    Text = "Hello, " + player.displayName + "!",
                    FontSize = 22,
                    Align = TextAnchor.MiddleCenter,
                    Color = "1 1 1 1"
                },
                RectTransform = new CuiRectTransformComponent
                {
                    AnchorMin = "0.05 0.45",
                    AnchorMax = "0.95 0.9"
                }
            }, PanelName);

            container.Add(new CuiButton
            {
                Button = new CuiButtonComponent
                {
                    Command = "firstpanel_close",
                    Close = PanelName,
                    Color = "0.6 0.15 0.15 1"
                },
                RectTransform = new CuiRectTransformComponent
                {
                    AnchorMin = "0.35 0.08",
                    AnchorMax = "0.65 0.28"
                },
                Text = new CuiTextComponent
                {
                    Text = "Close",
                    FontSize = 16,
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

- **Fields.** `PermUse` and `PanelName` are constants, values that never change. Using a constant for the panel name means the name is typed once, so `AddUi` and `DestroyUi` can never disagree through a typing slip. `openFor` is a `HashSet<string>`, a collection that holds each value at most once; it remembers which players have the panel open.
- **`Init()`** registers the permission, as in [L045](Academy-L045-Permission-registration).
- **`Unload()`** is the hook Oxide calls when the plugin is removed, after it has stopped routing other hooks to the plugin. The loop goes through every connected player (`BasePlayer.activePlayerList`) and removes the panel from those who have it open. Then `Clear()` empties the record.
- **`OnPlayerDisconnected`** runs when a player leaves. The player's client is gone, so there is nothing to destroy; the plugin only forgets the player so the set does not grow for ever.
- **`CmdFirstPanel`** is the chat command. It checks permission before doing anything, then calls `ShowPanel`.
- **`CmdClose`** is a console command the button runs. `arg.Player()` is how the plugin finds out who pressed the button. It returns nothing useful if the command came from somewhere without a player, such as the server console, so the code checks for `null` (no value) first. This particular callback only updates a record and grants nothing, so it is safe with little checking. [L076](Academy-L076-Buttons-and-callbacks) shows what to do when a callback does something valuable.
- **`ShowPanel`** first destroys any old copy, then builds a container. The panel is added with parent `"Overlay"`, a built-in layer drawn in front of most of the game's own interface, and the name `PanelName`. `CursorEnabled = true` asks for a pointer.
- **The label** is added with the panel's name as its parent, so its anchors `0.05 0.45` to `0.95 0.9` are fractions of the panel, not of the screen. It prints the player's own display name. That text comes from the player, so keep it short and see Security below.
- **The button** has a `Command` (the console command it runs) and a `Close` value (the name of an element the client removes when the button is pressed). Using both gives an instant client-side close and a server-side notice. Its text is set through the button's own `Text` property; the container makes a second, child element for it.
- **`CuiHelper.AddUi`** returns `true` when the interface was sent. Only then does the plugin record the player as having the panel open.

## Expected behavior

If the plugin loads, a player with the permission who types `/firstpanel` should see a dark rectangle centred on the screen showing their name, a Close button and a mouse pointer. Pressing Close should remove the rectangle and the pointer. A player without the permission should see a refusal message in chat.

If you reload or unload the plugin while the panel is open, the panel should disappear. If two players have it open and one leaves, the other should be unaffected.

> **Unverified:** None of this has been run. If something looks different on your server (position, sizes, colours), the code is the reference; adjust the numbers.

## Common mistakes

- **No cursor.** Without `CursorEnabled = true` the panel is drawn but the player cannot click the button.
- **A cursor with no way out.** If you enable the cursor and give the player no close button, they have a pointer they cannot get rid of. Always provide a way to close.
- **Adding twice.** Calling `AddUi` twice with the same name stacks or conflicts. Destroy first.
- **Wrong parent name.** A label whose parent is misspelt is not shown inside the panel. Use the constant, not a retyped string.
- **Forgetting `Unload()`.** The panel stays on screen after a reload. This is the most common beginner bug in interface plugins.
- **Anchors out of order.** `AnchorMin` must be smaller than `AnchorMax` in both numbers, or the rectangle collapses.
- **Using commas in numbers or colours.** Strings need spaces: `"0.3 0.3"`.
- **Command name with capitals or spaces.** Use lower case with underscores, such as `firstpanel_close`.

## Troubleshooting

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Nothing appears | Permission missing, plugin failed to compile, or `AddUi` returned false | Check console for compile errors; grant permission; check the player is connected |
| Panel appears but clicks do nothing | `CursorEnabled` missing, or another panel is on top | Set `CursorEnabled = true` on the panel |
| Panel stays after reload | `Unload()` missing or not destroying | Add the loop in `Unload()` |
| Console error in the close handler | Used `arg.Player()` result without a null check | Add the null check shown above |
| Panel text shows a very long name | The player name is long | Truncate before displaying |

## Security considerations

Even a first panel has a callback, and callbacks are the part of a CUI that players can attack.

**Naive version.** Suppose the close handler also updated server state using a value from the command:

*Fragment, not a complete file:*

```csharp
[ConsoleCommand("firstpanel_close")]
void CmdCloseNaive(ConsoleSystem.Arg arg)
{
    BasePlayer player = arg.Player();
    openFor.Remove(player.UserIDString);   // crashes if player is null
}
```

If the command is run from the server console, `player` is empty and the next line throws an error. More importantly, anyone can type `firstpanel_close` in the F1 console at any time, whether or not the panel is open. For a handler that does nothing powerful that is only a nuisance. The same shape in a handler that grants something would be a vulnerability.

**Safer version.** The complete example handles a missing player and only changes the caller's own record. It does not read arguments, so there is nothing to forge. The habit to build is: start every callback by identifying the caller, then decide what you trust. Nothing arriving from the client is trusted automatically.

Text shown on the interface can also be a problem. `player.displayName` is chosen by the player. Display it, but keep it short (for example, cut it to 20 characters) so a very long name cannot break your layout. It is not known from the sources used here whether the client interprets markup in text, so do not rely on a name being plain.

## Performance considerations

A single panel is cheap. The habits that keep a bigger plugin cheap start here.

- The container is rebuilt each time `/firstpanel` is typed. For a panel that never changes you could build the JSON once and keep it; for one that depends on the player, rebuild per request. Do not rebuild it on a timer unless the content changes.
- `Unload()` loops over all online players. That is fine on a normal server, but loop only when you must: the example checks the `openFor` set so it does not send a destroy message to players who never had the panel.
- Keep the record small. Removing a player on disconnect stops a set growing across a long session.
- Do not store `BasePlayer` objects for ever; store the id string, as the example does, and look up the player when you need one.

## Practice exercises

1. Change the panel colour and size, reload the plugin and look at the result.
2. Add a second label under the first that shows how many players are online (`BasePlayer.activePlayerList.Count`).
3. Make the panel move to the top-left corner of the screen by changing only the anchors.
4. Remove the `Close` property from the button and keep only the `Command`. Change `CmdClose` so that it removes the panel itself using `CuiHelper.DestroyUi`. Explain which version you prefer and why.
5. Add a command `/firstpanel_off` for administrators (a second permission) that closes the panel for every player who has it open. Which collection do you loop over?

## Exercise solutions

<details>
<summary>Solution 1</summary>

Edit `Color` (four numbers from 0 to 1) and the anchor numbers. For example `AnchorMin = "0.2 0.2"` and `AnchorMax = "0.8 0.8"` makes it larger. Reload with `oxide.reload FirstPanel` (Carbon: `c.reload FirstPanel`) or just save the file.

</details>


<details>
<summary>Solution 2</summary>

Add another `CuiLabel` to the container with the panel as parent, anchors such as `0.05 0.3` to `0.95 0.45`, and the text `"Players online: " + BasePlayer.activePlayerList.Count`. Add it before the `AddUi` call.

</details>


<details>
<summary>Solution 3</summary>

Use small values for the left and large for the top: `AnchorMin = "0.02 0.7"` and `AnchorMax = "0.3 0.98"`. Everything inside moves with it, because the label and button use the panel as parent.

</details>


<details>
<summary>Solution 4</summary>

Delete `Close = PanelName,` and replace the body of `CmdClose` with:

*Fragment, not a complete file:*

```csharp
BasePlayer player = arg.Player();
if (player == null)
{
    return;
}
CuiHelper.DestroyUi(player, PanelName);
openFor.Remove(player.UserIDString);
```

The server-side version keeps the record and the screen in step because there is one place that closes the panel. The cost is that the close needs a round trip to the server, so it can feel slower. The client-side `Close` is instant but means the server only finds out through the second command. Either choice is reasonable; what matters is that you chose it deliberately.

</details>


<details>
<summary>Solution 5</summary>

Register `firstpanel.admin` in `Init()`. In the new `[ChatCommand]` handler check that permission, then loop over `BasePlayer.activePlayerList`. For each player in `openFor`, call `CuiHelper.DestroyUi(player, PanelName)`. Finish with `openFor.Clear()`. You loop over the connected players and consult the set, exactly as `Unload()` does.

</details>


## Knowledge check

**Question:** What does `CuiHelper.DestroyUi(player, name)` need to find the panel?

- The panel's colour
- The plugin's file name
- The exact name given when the element was added
- The position of the panel

<details>
<summary>Show the answer</summary>

**Answer:** The exact name given when the element was added

A name is the handle for an element. A generated GUID name is nearly impossible to use later.

</details>


**Question:** Why does the example call `DestroyUi` inside `Unload()`?

- To make the plugin compile
- Because the player's screen would keep the panel after the plugin is gone
- To save the player's data
- Because Oxide requires it

<details>
<summary>Show the answer</summary>

**Answer:** Because the player's screen would keep the panel after the plugin is gone

The interface lives on the client. Unloading the plugin does not remove it by itself.

</details>


**Question:** What does `CursorEnabled = true` on the panel let the player do?

- Move the panel with the keyboard
- See a pointer so they can click the button
- Hide other players' interfaces
- Run console commands without permission

<details>
<summary>Show the answer</summary>

**Answer:** See a pointer so they can click the button

The pointer is hidden during normal play; the panel asks for it so buttons can be pressed.

</details>


**Question:** What does `AnchorMax = "0.7 0.7"` mean?

- The panel is 0.7 pixels wide
- The upper-right corner is 70 percent of the way across and up the parent
- The panel is at most 70 characters
- The panel fades out after 0.7 seconds

<details>
<summary>Show the answer</summary>

**Answer:** The upper-right corner is 70 percent of the way across and up the parent

Anchors are fractions of the parent, from 0 (left or bottom) to 1 (right or top).

</details>


## Further reading

- [Oxide basic CUI guide](https://github.com/OxideMod/Oxide.Docs/tree/main/docs/guides/developers/basic-cui/basic-cui.md): the official first example, including the `Overlay` parent.
- [RustCui.cs in Oxide.Rust](https://github.com/OxideMod/Oxide.Rust/blob/develop/src/RustCui.cs): the members of `CuiPanel`, `CuiLabel`, `CuiButton` and `CuiHelper`.
- [Carbon CuiHelper.cs](https://github.com/CarbonCommunity/Carbon/tree/main/src/Carbon.Components/Carbon.Common/src/Oxide/CUI/CuiHelper.cs): Carbon's version of the helper, with its extra panel-tracking methods.
- [Oxide hooks index](https://docs.oxidemod.com/hooks/index): where to look up `Unload` and `OnPlayerDisconnected`.
- [Oxide attributes guide](https://docs.oxidemod.com/guides/developers/attributes): `[ChatCommand]` and `[ConsoleCommand]`.


---

← [L073 Rust CUI fundamentals](Academy-L073-Rust-CUI-fundamentals) | [L075 Labels, colors and typography](Academy-L075-Labels-colors-and-typography) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
