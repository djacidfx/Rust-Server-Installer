[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L073 Rust CUI fundamentals

| | |
| --- | --- |
| Module | 9 · Custom user interfaces |
| Level | Intermediate |
| Time | About 40 minutes |
| Framework | Oxide |

**What you will learn**

- Explain what the Rust CUI is and how a plugin sends an interface to one player
- Name the main CUI building blocks (container, element, panel, label, button, component)
- Read the JSON a container produces
- Explain why every interface action must be treated as untrusted input

**Before you start**

- [L028 First chat command](Academy-L028-First-chat-command)
- [L049 Console commands and command contexts](Academy-L049-Console-commands-and-command-contexts)
- [L045 Permission registration](Academy-L045-Permission-registration)


## In plain English

When you play Rust you look at an interface all the time: the health bars, the inventory, the map. Some of that interface is drawn by the game itself. A server plugin can also ask a player's game client to draw something extra: a welcome screen, a help menu, a small status box. The part of Oxide that makes this possible is called the **CUI** (custom user interface). In this course "CUI" always means the classes in the namespace `Oxide.Game.Rust.Cui`. (A **namespace** is a named group of classes. You tell C# you want to use one with a `using` line at the top of the file.)

The important idea is a division of labour. The server does not draw anything. It builds a **description** of what it wants shown: "a dark rectangle in the middle of the screen, with the words Welcome in it". It sends that description to one player. The player's game client reads the description and draws it. The server keeps no picture of the result, and it does not learn when the player looks away.

The description is made of **elements**. An element has a **name** (so you can remove it later), a **parent** (the thing it sits inside) and a list of **components**. A component is one property of the element: a colour, a piece of text, a position, a button action. Put several elements in a list and you have a **container**. Sending a container to a player is a single call: `CuiHelper.AddUi(player, container)`. Removing an element again is `CuiHelper.DestroyUi(player, name)`.

You will not build elements by hand one component at a time very often. The CUI offers shortcuts: `CuiPanel` (a rectangle, optionally with colour or image), `CuiLabel` (text) and `CuiButton` (a clickable rectangle with text). Add one of those to a container and the container turns it into the right elements for you.

The second big idea matters even more than the first. When a player presses a button, the client does not send the server a polite request that you can trust. It runs a **console command**, an ordinary text command like the ones in the F1 console, and a player can type the same text by hand without ever seeing your button. So everything that arrives from an interface is untrusted input, exactly like a chat command argument. Hiding a button is decoration; checking permission in the code that runs is the lock. Lessons [L076](Academy-L076-Buttons-and-callbacks) and [L079](Academy-L079-Complete-interactive-player-menu) show how.

This lesson is the map. You will build a tiny plugin that creates a container and prints its description as text, without showing anything to a player, so you can see what a CUI actually is before you send one. The next lesson, [L074](Academy-L074-First-interface-panel), puts a real panel on a screen.

## Compatibility and framework notes

This lesson targets Oxide and Carbon. The CUI classes live in the Oxide Rust extension, in a file called `RustCui.cs`, under the namespace `Oxide.Game.Rust.Cui`. Carbon ships its own copy of `CuiHelper` in the same namespace with the same methods for adding, destroying and converting, so a plugin written against these classes is expected to compile on both frameworks.

- **Same on both:** `CuiElementContainer`, `CuiElement`, `CuiPanel`, `CuiLabel`, `CuiButton`, the component classes, `CuiHelper.AddUi`, `CuiHelper.DestroyUi` and `CuiHelper.ToJson`.
- **Carbon only (labelled where used):** a second, pooled builder called `Carbon.Components.CUI`, a lightweight builder called LUI, and `CuiHelper` extras such as `GetActivePanelList(player)` and `DestroyActivePanelList(player)`. None of these exist on Oxide. Carbon notes appear in a clearly marked callout in each lesson, and the complete examples avoid them.
- **Oxide plugin folder:** `oxide/plugins`. **Carbon plugin folder:** `carbon/plugins`.

> **Unverified:** Game members such as `BasePlayer`, `player.UserIDString` and `player.ChatMessage` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

> **Unverified:** The CUI source files and the Oxide basic-CUI guide were read for this course; no server was run. All code here is source-reviewed only: not compiled, not executed, not runtime-qualified. Facepunch changes the client and the game between monthly updates, so a layout that looks right today can need adjusting later.

## Step by step

This lesson's plugin does not need a player to be on the server: it writes to the server console. You still need a developer server from [L019](Academy-L019-Creating-a-development-server-using-Rust-Server-Installer) and the plugin folder from [L025](Academy-L025-Plugin-directories-and-deployment).

1. Create a new file named exactly `CuiInspector.cs`. The file name must equal the class name, including capital letters.
2. Copy the complete example below into it and save.
3. Copy the file into the plugin folder of your development server.

   On Windows (PowerShell), with your own server folder in place of `C:\rustserver`:

   ```powershell
   Copy-Item .\CuiInspector.cs C:\rustserver\oxide\plugins\
   ```

   On Ubuntu (bash):

   ```bash
   cp ./CuiInspector.cs ~/rustserver/oxide/plugins/
   ```

   On Carbon replace `oxide/plugins` with `carbon/plugins`.
4. Watch the server console. The plugin should compile and load without errors. If it does not, read [L089](Academy-L089-Compiler-errors).
5. Grant yourself the permission. Oxide: `oxide.grant user YourName cuiinspector.use`. Carbon: `c.grant user YourName cuiinspector.use`.
6. In game, type `/cuidump` in chat. Then look at the **server console** (not the in-game F1 console).

## Complete example

This is an Oxide-style plugin (it also loads on Carbon). It builds a container with one panel and one label, prints it as indented JSON text and sends nothing to any player.

**CuiInspector.cs** (complete file)

```csharp
using Oxide.Game.Rust.Cui;
using UnityEngine;

namespace Oxide.Plugins
{
    [Info("CuiInspector", "WildCat Studio", "1.0.0")]
    [Description("Builds a small interface description and prints it to the server console")]
    public class CuiInspector : RustPlugin
    {
        private const string PermUse = "cuiinspector.use";
        private const string PanelName = "CuiInspector_Panel";

        void Init()
        {
            permission.RegisterPermission(PermUse, this);
        }

        private CuiElementContainer BuildContainer()
        {
            CuiElementContainer container = new CuiElementContainer();

            container.Add(new CuiPanel
            {
                Image = new CuiImageComponent { Color = "0 0 0 0.8" },
                RectTransform = new CuiRectTransformComponent
                {
                    AnchorMin = "0.35 0.4",
                    AnchorMax = "0.65 0.6"
                }
            }, "Overlay", PanelName);

            container.Add(new CuiLabel
            {
                Text = new CuiTextComponent
                {
                    Text = "Hello from the CUI",
                    FontSize = 18,
                    Align = TextAnchor.MiddleCenter,
                    Color = "1 1 1 1"
                },
                RectTransform = new CuiRectTransformComponent
                {
                    AnchorMin = "0 0",
                    AnchorMax = "1 1"
                }
            }, PanelName);

            return container;
        }

        [ChatCommand("cuidump")]
        void CmdDump(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, PermUse))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            CuiElementContainer container = BuildContainer();
            string json = CuiHelper.ToJson(container, true);

            Puts("Interface description with " + container.Count + " elements:");
            Puts(json);
            player.ChatMessage("The interface description was written to the server console.");
        }
    }
}
```

## How the code works

- **`using Oxide.Game.Rust.Cui;`** makes the CUI classes available by their short names. **`using UnityEngine;`** is needed only for `TextAnchor`, the list of text alignments (Unity is the game engine Rust is built on).
- **`namespace Oxide.Plugins`** with braces, and the one-line class declaration `public class CuiInspector : RustPlugin`, follow the rules from [L026](Academy-L026-Creating-an-empty-plugin). The file name matches the class name.
- **`PermUse` and `Init()`** register the permission `cuiinspector.use`. The plugin name in lower case, a dot, then a word: that is the naming convention from [L045](Academy-L045-Permission-registration).
- **`BuildContainer()`** creates an empty `CuiElementContainer`. The container is a list of `CuiElement` objects, which is why it has a `Count`.
- **The first `container.Add(...)`** adds a panel. `Image` holds the look (a colour given as four numbers: red, green, blue and alpha, each from 0 to 1, where alpha is how opaque it is). `RectTransform` holds the position. `AnchorMin` and `AnchorMax` are strings of two numbers, the lower-left and upper-right corners as fractions of the parent. [L077](Academy-L077-Anchors-offsets-and-screen-scaling) explains them fully. The second argument `"Overlay"` is the **parent**, one of the client's built-in layers. The third argument `PanelName` is the **name** you can use later to remove it.
- **The second `container.Add(...)`** adds a label as a child of the panel (the parent is `PanelName`). Because no name is given, one is generated as a GUID, a long random identifier. The label's rectangle spans `0 0` to `1 1`, meaning the whole panel.
- **`CuiHelper.ToJson(container, true)`** converts the container into JSON text. **JSON** is a plain-text way of writing structured data with braces, names and values. The `true` asks for indented output. This is the very text that `CuiHelper.AddUi(player, container)` would deliver to a player; the plugin prints it instead.
- **`player.ChatMessage(...)`** tells the player where to look.

## Expected behavior

If the plugin loads, then after you grant yourself the permission and type `/cuidump`, you should see a confirmation in chat and, in the server console, a line stating the element count followed by the JSON. You should expect the JSON to contain one entry per element, each with a name and a parent. The panel entry should list its parent as `Overlay`, and the label entry should list the panel's name as its parent. The components should be listed with type names such as `RectTransform` and `UnityEngine.UI.Text` (these type strings appear in the CUI source), together with your values such as the anchors and the text.

A player without the permission should see the refusal message and nothing should be written to the console. Nothing should appear on any screen: this plugin never calls `AddUi`.

> **Unverified:** The exact spelling and ordering of the JSON keys was not checked for this course. Compare your own output with what you read here instead of expecting a particular layout.

## Common mistakes

- **File name differs from class name.** `cuiinspector.cs` or `CuiInspector.cs.txt` will not load. The loader expects `CuiInspector.cs` for `class CuiInspector`.
- **Missing `using Oxide.Game.Rust.Cui;`.** The compiler reports that `CuiHelper` or `CuiPanel` could not be found.
- **Forgetting `using UnityEngine;`.** `TextAnchor` is then unknown.
- **Writing colours with commas.** A colour is `"1 1 1 1"`, four numbers separated by spaces, not `"1,1,1,1"`.
- **Using `namespace uMod.Plugins`.** Oxide rejects it. Use `namespace Oxide.Plugins`.
- **Looking in the wrong console.** `Puts` writes to the server console and log file, not to the player's F1 console.
- **Thinking the container is already on the screen.** Building a container only creates a description in memory. Nothing is displayed until `AddUi` is called.

## Troubleshooting

| Symptom | Likely cause | What to do |
| --- | --- | --- |
| Plugin does not appear in the loaded list | Compile error | Read the console for the error and the line number; see [L089](Academy-L089-Compiler-errors) |
| `/cuidump` says nothing at all | Command not registered, or you typed it in F1 | Type it in the chat box with the slash; check the plugin loaded |
| Refusal message appears | Permission not granted | Run the grant command for your own name, then try again |
| Console shows "Missing plugin name prefix" | Permission name does not start with the plugin name | Keep `cuiinspector.use` in lower case with the prefix |
| Output looks different from what you expect | JSON layout details are version-sensitive | Read the output on your own server; do not rely on this lesson for exact text |

## Security considerations

Everything in an interface is a way for a player to ask the server to do something. Before the safe approach, here is the unsafe mental model.

**Naive thinking:** "Only players with the VIP permission are shown the Give Kit button, so only VIPs can get a kit." This is unsafe because the button is only a text command attached to a rectangle. The command is run by the client as a console command, and a player can type the same command by hand in the F1 console whether the button was shown to them or not. (This is an inference from how buttons are built, not a statement in the Oxide documentation; Carbon's documentation states that console commands work from the F1 console.)

**Safe thinking:** the button is a convenience; the permission check lives inside the command handler that runs on the server. Every handler starts the same way: work out who is calling, check permission, validate every argument, check that the request makes sense at this moment, and rate-limit it. [L076](Academy-L076-Buttons-and-callbacks) implements that checklist and [L092](Academy-L092-Secure-commands-and-permissions) generalises it.

Two smaller risks apply even to this lesson. First, the `/cuidump` command writes data to the log; if you ever dump an interface that contains player names or messages, the log now holds them (see [L093](Academy-L093-Credentials-and-player-privacy)). Second, the plugin hooks `CanUseUI` and `OnDestroyUI` exist, so other plugins can intercept what you send; do not put secrets into interface text.

## Performance considerations

An interface costs three things: building the description on the server, sending it over the network, and drawing it on the client.

- Build containers when something changes, not on every tick of the server. A container built inside a hook that runs many times a second wastes memory because each build creates many small objects.
- Send only to the players who need it. `AddUi` is a per-player call; looping over every online player to show a panel to people who did not ask for it multiplies cost and annoys players.
- Keep element counts modest. A button with text produces two elements, so a menu of 40 buttons is about 80 elements, and it is sent as one text message. Large JSON strings are costly to send repeatedly.
- Everything here runs on the main thread of the server, the single thread that also simulates the game. Code that builds big interfaces slowly delays everything else.

## Practice exercises

1. **Warm-up.** Change the label text and the panel colour. Reload the plugin (`oxide.reload CuiInspector`, Carbon: `c.reload CuiInspector`) and compare the new JSON.
2. **Count elements.** Add a third element: a `CuiButton` with the text `Close` (give it a command string such as `cuiinspector_close`; it will not do anything yet). Predict how many elements the container will have before you run it, then check. Remember that a button with text becomes two elements.
3. **Name your elements.** Give the label an explicit name by passing a third argument to `Add`. Compare the JSON with the earlier output and explain what changed.
4. **Second permission.** Add a second command `/cuidump2` that is allowed only for a different permission, `cuiinspector.admin`, and prints the container in compact form (pass `false` instead of `true`).
5. **Think like an attacker.** Without writing code, list three console commands a button might carry (for example granting an item) and, for each one, write down the checks its handler needs before doing anything.

## Exercise solutions

<details>
<summary>Solution 1</summary>

Edit the strings, for example `Color = "0.1 0.2 0.4 0.9"` and `Text = "Hello admins"`, save the file, and reload. Oxide reloads automatically when the file is saved, and the reload command is an extra. The new JSON should show your new colour and text.

</details>


<details>
<summary>Solution 2</summary>

Add this before `return container;`:

*Fragment, not a complete file:*

```csharp
container.Add(new CuiButton
{
    Button = new CuiButtonComponent { Command = "cuiinspector_close", Color = "0.5 0.1 0.1 1" },
    RectTransform = new CuiRectTransformComponent { AnchorMin = "0.7 0.05", AnchorMax = "0.95 0.3" },
    Text = new CuiTextComponent { Text = "Close", FontSize = 14, Align = TextAnchor.MiddleCenter }
}, PanelName);
```

The container should now report 4 elements: panel, label, button and the button's text element. The CUI source gives a button that has text a second, child element for the text. Because the structure is version-sensitive, trust the number your own server prints.

</details>


<details>
<summary>Solution 3</summary>

Pass a name: `container.Add(label, PanelName, "CuiInspector_Label");`. The element's name in the JSON should now be your text instead of a long random string. Names matter because `DestroyUi(player, name)` needs one.

</details>


<details>
<summary>Solution 4</summary>

Register the second permission in `Init()` with `permission.RegisterPermission("cuiinspector.admin", this);`. In the new handler check `permission.UserHasPermission(player.UserIDString, "cuiinspector.admin")`, then call `CuiHelper.ToJson(container)` or pass `false` as the second argument for compact output.

</details>


<details>
<summary>Solution 5</summary>

For a command that grants an item, the handler needs: (1) find the calling player and stop if there is none; (2) check the permission by name; (3) read the arguments and stop if they are missing or malformed; (4) accept only values from a fixed allow-list, not whatever text arrived; (5) enforce a limit on how often the command may be used. A command that teleports needs the same list plus checks on where and whether the player is allowed to be moved now.

</details>


## Knowledge check

**Question:** Who draws the interface that a CUI describes?

- The server, which sends a finished picture
- The player's game client, from a description the server sends
- The Oxide compiler
- The operating system of the server

<details>
<summary>Show the answer</summary>

**Answer:** The player's game client, from a description the server sends

The server sends a description (elements and components as JSON); the client turns it into pixels.

</details>


**Question:** Which call sends a container to one player?

- `CuiHelper.ToJson(container)`
- `CuiHelper.AddUi(player, container)`
- `container.Show(player)`
- `CuiHelper.GetGuid()`

<details>
<summary>Show the answer</summary>

**Answer:** `CuiHelper.AddUi(player, container)`

`AddUi` delivers the elements to a player. `ToJson` only converts them to text.

</details>


**Question:** A button is hidden from players without the VIP permission. Why is that not enough to protect the action?

- Hidden buttons cannot be hidden in Rust
- Buttons are always visible to everyone
- The button's command is a console command that a player can type by hand
- Permissions only work in chat commands

<details>
<summary>Show the answer</summary>

**Answer:** The button's command is a console command that a player can type by hand

Access control must be checked in the code the command runs, not in the decision about whether to draw a button.

</details>


**Question:** Which namespace holds the Oxide CUI classes?

- `uMod.Plugins`
- `System.Windows.Forms`
- `Oxide.Game.Rust.Cui`
- `Carbon.Plugins.Cui`

<details>
<summary>Show the answer</summary>

**Answer:** `Oxide.Game.Rust.Cui`

The CUI source file declares `Oxide.Game.Rust.Cui`, and Carbon's copy of `CuiHelper` declares the same namespace.

</details>


## Further reading

- [RustCui.cs in Oxide.Rust](https://github.com/OxideMod/Oxide.Rust/blob/develop/src/RustCui.cs): the source of every class named in this lesson. Reading a few dozen lines shows which properties exist.
- [Oxide basic CUI guide](https://github.com/OxideMod/Oxide.Docs/tree/main/docs/guides/developers/basic-cui/basic-cui.md): the official walkthrough, including the `Overlay` parent and the button command example.
- [Carbon CuiHelper.cs](https://github.com/CarbonCommunity/Carbon/tree/main/src/Carbon.Components/Carbon.Common/src/Oxide/CUI/CuiHelper.cs): shows that Carbon reuses the same namespace and adds helpers.
- [Oxide attributes guide](https://docs.oxidemod.com/guides/developers/attributes): where `[ChatCommand]` and `[ConsoleCommand]` are described.
- [Oxide permissions guide](https://docs.oxidemod.com/guides/developers/permissions): the permission calls used in the example.


---

← [L072 Configurable reward systems](Academy-L072-Configurable-reward-systems) | [L074 First interface panel](Academy-L074-First-interface-panel) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
