[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L077 Anchors, offsets and screen scaling

| | |
| --- | --- |
| Module | 9 · Custom user interfaces |
| Level | Intermediate |
| Time | About 40 minutes |
| Framework | Oxide |

**What you will learn**

- Explain normalized anchors (0 to 1) and pixel offsets
- Pin an element to a corner, an edge or the centre
- Compute a grid of equal cards with fixed gaps
- Choose a parent layer and clamp any player-influenced count

**Before you start**

- [L074 First interface panel](Academy-L074-First-interface-panel)
- [L075 Labels, colors and typography](Academy-L075-Labels-colors-and-typography)
- [L010 Mathematical and comparison operators](Academy-L010-Mathematical-and-comparison-operators)


## In plain English

Every element you put on the screen needs a position and a size. The CUI describes both with one component, `CuiRectTransformComponent`, which carries four strings (plus a `Pivot` and a `Rotation` that you will not need yet): `AnchorMin`, `AnchorMax`, `OffsetMin` and `OffsetMax`. Each of the four strings holds two numbers separated by a space: an x value (left to right) and a y value (bottom to top). They are strings, not pairs of decimal numbers.

Read the two pairs as two separate ideas.

**Anchors are fractions of the parent.** `AnchorMin` is the lower-left corner of a rectangle and `AnchorMax` is the upper-right corner, measured as a fraction of the **parent**, the element this one sits inside. `0 0` is the parent's lower-left corner, `1 1` is its upper-right corner and `0.5 0.5` is the middle. So `AnchorMin = "0.25 0.25"` with `AnchorMax = "0.75 0.75"` is a rectangle covering the middle half of the parent in both directions. Because a fraction does not care how many pixels the parent has, this shape scales when the screen size changes. This is what "normalized" means: the numbers are all between 0 and 1.

**Offsets are pixel nudges.** `OffsetMin` moves the lower-left corner by a number of pixels, and `OffsetMax` moves the upper-right corner. Positive x moves right and positive y moves up. So `OffsetMin = "10 10"` pushes the lower-left corner 10 pixels to the right and 10 up (inwards), and `OffsetMax = "-10 -10"` pushes the upper-right corner 10 pixels left and 10 down (also inwards). Together they make a 10-pixel margin. Offsets do not scale with the parent.

The two together give you the two layout styles you will use constantly.

1. **Stretching layouts** use different `AnchorMin` and `AnchorMax` values and small offsets for margins. The element grows and shrinks with its parent.
2. **Fixed-size layouts** use the same point for both anchors (for example `"0.5 0.5"` and `"0.5 0.5"`) and let the offsets define the size. A box with `OffsetMin = "-300 -200"` and `OffsetMax = "300 200"` and both anchors at the centre is always 600 by 400 pixels and always in the middle. A header pinned to the top edge uses `AnchorMin = "0 1"`, `AnchorMax = "1 1"` (a line along the top edge), `OffsetMin = "0 -40"` and `OffsetMax = "0 0"`: full width, 40 pixels tall.

A **worked layout** follows. Suppose the root box is 600 by 400 pixels, centred as above. All sizes below are inside that box; the close button is measured inside the header, which is 40 pixels tall.

| Element | AnchorMin | AnchorMax | OffsetMin | OffsetMax | Result |
| --- | --- | --- | --- | --- | --- |
| Header | `0 1` | `1 1` | `0 -40` | `0 0` | 600 wide, 40 tall, at the top |
| Footer | `0 0` | `1 0` | `0 0` | `0 36` | 600 wide, 36 tall, at the bottom |
| Body | `0 0` | `1 1` | `10 44` | `-10 -50` | Fills the middle with margins: 580 wide, 306 tall |
| Close button (a child of the header) | `1 0` | `1 1` | `-80 6` | `-6 -6` | Pinned to the right end of the header, 74 wide, 28 tall |
| Card column 2 of 3 | `0.333 0` | `0.667 1` | `4 4` | `-4 -4` | One third of the body, with an 8-pixel gap to its neighbours |

The body is 306 tall because the root is 400, minus 44 at the bottom and 50 at the top. Each of the three columns is one third of 580, about 193 pixels wide, minus 4 pixels at each side. This kind of arithmetic is the whole skill: choose fractions for the proportions and offsets for the margins.

**Screen scaling.** Players run Rust at many resolutions, window shapes and interface scales. The CUI offers several **parent layers**, built-in elements you attach yours to. The Oxide guide lists `Overlay` as the top layer, in front of most of the game's interface, and `OverlayNonScaled` as scaling with the resolution but not with the client's interface-scale setting. The default parent in the code is `Hud`. Fractions adapt to the shape of the screen; pixel offsets adapt only as far as the layer scales pixels. A wide screen makes a `0.3`-to-`0.7` panel wider, while a fixed 600 by 400 box stays the same shape, so decide which you want.

## Compatibility and framework notes

This lesson targets Oxide and Carbon, using the shared `CuiRectTransformComponent`, `CuiPanel`, `CuiLabel` and `CuiButton`.

- **Carbon only:** the `Carbon.Components.CUI` builder takes anchors and offsets as separate numbers (`xMin`, `xMax`, `yMin`, `yMax`, `OxMin`, `OxMax`, `OyMin`, `OyMax` in the `CreateButton` signature) and has a `ClientPanels` enum listing the layers: `Overall`, `Overlay`, `OverlayNonScaled`, `Hud`, `HudMenu`, `Under`, `UnderNonScaled`, `Inventory`, `TechTree`, `Crafting`, `Contacts`, `Clans`, `Map`. This comes from Carbon's source. On Oxide you pass the layer name as a string.

> **Carbon note:** Carbon's builder splits the four strings into eight numbers. The idea is identical: fractions first, pixel offsets after.

> **Unverified:** Game members such as `BasePlayer` and `player.UserIDString` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

> **Unverified:** The CUI source shows that the four fields are strings of space-separated numbers, but the sources used here do not describe pixel units. The explanation of offsets in this lesson follows Unity's rectangle behaviour, on which the game's interface is built. They also do not say whether a parent layer other than `Overlay` or `OverlayNonScaled` behaves as you would expect, so test other layers yourself. Test on at least two resolutions and two interface-scale settings.

> **Unverified:** Whether destroying a parent element also removes its children is client behaviour that was not checked in source for this course. The examples rely on the common behaviour (children go with their parent). If a child remains on your client, destroy it by name as well.

## Step by step

1. Create `LayoutDemo.cs` (the file name equals the class name).
2. Paste in the complete example and save.
3. Copy it into the plugin folder.

   Windows (PowerShell):

   ```powershell
   Copy-Item .\LayoutDemo.cs C:\rustserver\oxide\plugins\
   ```

   Ubuntu (bash):

   ```bash
   cp ./LayoutDemo.cs ~/rustserver/oxide/plugins/
   ```

   Carbon: use `carbon/plugins`.
4. Grant yourself the permission. Oxide: `oxide.grant user YourName layoutdemo.use`. Carbon: `c.grant user YourName layoutdemo.use`.
5. In game type `/layoutdemo` for six cards, `/layoutdemo 9` for nine, and `/layoutdemo 4 unscaled` to use the non-scaled layer.
6. Change the game's window size or interface scale (in the Rust options) and run the command again. Watch which parts stay the same size and which stretch.
7. Try `/layoutdemo 500`. The plugin should draw twelve cards, not five hundred.

## Complete example

Oxide-style plugin; it should also load on Carbon.

**LayoutDemo.cs** (complete file)

```csharp
using System;
using System.Collections.Generic;
using System.Globalization;
using Oxide.Game.Rust.Cui;
using UnityEngine;

namespace Oxide.Plugins
{
    [Info("LayoutDemo", "WildCat Studio", "1.0.0")]
    [Description("Shows a header, footer and a grid of cards to demonstrate anchors and offsets")]
    public class LayoutDemo : RustPlugin
    {
        private const string PermUse = "layoutdemo.use";
        private const string PanelName = "LayoutDemo_Root";
        private const int Columns = 3;
        private const int MinCards = 1;
        private const int MaxCards = 12;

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

        [ChatCommand("layoutdemo")]
        void CmdLayout(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, PermUse))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            int cards = 6;
            if (args.Length > 0)
            {
                int parsed;
                if (!int.TryParse(args[0], NumberStyles.None, CultureInfo.InvariantCulture, out parsed))
                {
                    player.ChatMessage("Usage: /layoutdemo [number of cards 1-12] [unscaled]");
                    return;
                }
                cards = parsed;
            }

            // The player's number is clamped: the loop below can never run more than MaxCards times.
            cards = Mathf.Clamp(cards, MinCards, MaxCards);

            // The player's word only selects between two layer names that the plugin chose.
            string layer = "Overlay";
            if (args.Length > 1 && string.Equals(args[1], "unscaled", StringComparison.OrdinalIgnoreCase))
            {
                layer = "OverlayNonScaled";
            }

            ShowPanel(player, cards, layer);
        }

        [ConsoleCommand("layoutdemo_close")]
        void CmdClose(ConsoleSystem.Arg arg)
        {
            BasePlayer player = arg.Player();
            if (player == null)
            {
                return;
            }
            openFor.Remove(player.UserIDString);
        }

        private static string F(float value)
        {
            return value.ToString("0.###", CultureInfo.InvariantCulture);
        }

        private static CuiRectTransformComponent Rect(string anchorMin, string anchorMax,
            string offsetMin = "0 0", string offsetMax = "0 0")
        {
            return new CuiRectTransformComponent
            {
                AnchorMin = anchorMin,
                AnchorMax = anchorMax,
                OffsetMin = offsetMin,
                OffsetMax = offsetMax
            };
        }

        private static CuiTextComponent Text(string text, int size, TextAnchor align)
        {
            return new CuiTextComponent { Text = text, FontSize = size, Align = align, Color = "1 1 1 1" };
        }

        private void ShowPanel(BasePlayer player, int cards, string layer)
        {
            CuiHelper.DestroyUi(player, PanelName);
            string bodyName = PanelName + "_Body";
            string headerName = PanelName + "_Header";

            CuiElementContainer container = new CuiElementContainer();

            // Root: a fixed 600 x 400 box in the middle. Both anchors are the same point.
            container.Add(new CuiPanel
            {
                Image = new CuiImageComponent { Color = "0.12 0.12 0.15 0.95" },
                RectTransform = Rect("0.5 0.5", "0.5 0.5", "-300 -200", "300 200"),
                CursorEnabled = true
            }, layer, PanelName);

            // Header: full width, 40 pixels tall, pinned to the top edge.
            container.Add(new CuiPanel
            {
                Image = new CuiImageComponent { Color = "0.2 0.2 0.28 1" },
                RectTransform = Rect("0 1", "1 1", "0 -40", "0 0")
            }, PanelName, headerName);

            container.Add(new CuiLabel
            {
                Text = Text("Layout demo", 18, TextAnchor.MiddleLeft),
                RectTransform = Rect("0 0", "1 1", "12 0", "-90 0")
            }, headerName);

            // Close button: pinned to the right edge of the header, 74 x 28 pixels.
            container.Add(new CuiButton
            {
                Button = new CuiButtonComponent
                {
                    Command = "layoutdemo_close",
                    Close = PanelName,
                    Color = "0.6 0.15 0.15 1"
                },
                RectTransform = Rect("1 0", "1 1", "-80 6", "-6 -6"),
                Text = Text("Close", 14, TextAnchor.MiddleCenter)
            }, headerName);

            // Footer: full width, 36 pixels tall, pinned to the bottom edge.
            container.Add(new CuiLabel
            {
                Text = Text("Footer: pinned to the bottom, 36 pixels tall", 12, TextAnchor.MiddleLeft),
                RectTransform = Rect("0 0", "1 0", "10 0", "-10 36")
            }, PanelName);

            // Body: stretches with the root, with margins of 10 left and right, 44 bottom and 50 top.
            container.Add(new CuiPanel
            {
                Image = new CuiImageComponent { Color = "0 0 0 0" },
                RectTransform = Rect("0 0", "1 1", "10 44", "-10 -50")
            }, PanelName, bodyName);

            // Grid of cards inside the body. Fractions place each cell, offsets leave a gap.
            int rows = (cards + Columns - 1) / Columns;
            for (int i = 0; i < cards; i++)
            {
                int column = i % Columns;
                int row = i / Columns;

                float xMin = (float)column / Columns;
                float xMax = (float)(column + 1) / Columns;
                float yMax = 1f - (float)row / rows;
                float yMin = 1f - (float)(row + 1) / rows;

                string cardName = PanelName + "_Card" + i;

                container.Add(new CuiPanel
                {
                    Image = new CuiImageComponent { Color = "0.25 0.3 0.4 1" },
                    RectTransform = Rect(F(xMin) + " " + F(yMin), F(xMax) + " " + F(yMax), "4 4", "-4 -4")
                }, bodyName, cardName);

                container.Add(new CuiLabel
                {
                    Text = Text("Card " + (i + 1), 14, TextAnchor.MiddleCenter),
                    RectTransform = Rect("0 0", "1 1")
                }, cardName);
            }

            if (CuiHelper.AddUi(player, container))
            {
                openFor.Add(player.UserIDString);
            }
        }
    }
}
```

## How the code works

- **`Columns`, `MinCards` and `MaxCards`** are constants. The limits on the number of cards are named values, so anyone reading the code sees at once that the number of cards is bounded.
- **`CmdLayout`** checks permission, then reads up to two words. `int.TryParse` with `NumberStyles.None` accepts only digits. The result is passed through `Mathf.Clamp`, which forces a number into a range, so `500` becomes `12`. The second word chooses between two layer names; whatever else a player types, the layer remains `Overlay`.
- **`Rect`** is a helper that builds a `CuiRectTransformComponent` from four strings. The last two arguments are **optional parameters**: they have default values, so a call can leave them out and get `"0 0"` (no offset).
- **`Text`** is a second helper that builds a text component. A helper named `Text` and the property `Text` on `CuiLabel` do not clash because one is a method and one a property, but you can rename it if it confuses you.
- **The root panel** uses the same point for both anchors and `-300 -200` / `300 200` for offsets, so it is always 600 by 400 pixels at the centre of the layer.
- **The header** has `AnchorMin "0 1"` and `AnchorMax "1 1"`: the line along the top edge of its parent. `OffsetMin "0 -40"` pulls the bottom edge 40 pixels down from that line.
- **The footer label** is the same idea at the bottom: the line along the bottom edge, with the top edge moved 36 pixels up.
- **The close button** is pinned to the right by anchoring at x = 1 for both corners and pulling the left edge 80 pixels back and the right edge 6 pixels back. Its y values run from the bottom of the header to the top (anchors `0` and `1`) with 6-pixel margins.
- **The body** is a transparent panel (alpha 0) used only to define an area. The cards are its children so their fractions are fractions of the body.
- **The grid loop** works out each card's cell from its column and row. `rows` is the number of rows needed, using whole-number arithmetic: `(cards + 2) / 3`, rounded down, is the same as dividing and rounding up. The `(float)` conversions make the division produce decimals instead of whole numbers (without them, `1 / 3` is `0`). `F` writes each number with a full stop. The offsets `4 4` and `-4 -4` shrink every card inward by 4 pixels, leaving an 8-pixel gutter between neighbours.
- **Card names** are unique (`LayoutDemo_Card0`, `LayoutDemo_Card1`, and so on) and are descendants of the root (children of the body), so destroying the root panel should remove them.

## Expected behavior

If the plugin loads, `/layoutdemo` should show a box in the middle of the screen with a title strip at the top, a Close button at its right end, six card tiles in two rows of three and a footer line at the bottom. `/layoutdemo 9` should give three rows. `/layoutdemo 500` should give twelve cards. `/layoutdemo abc` should show the usage message. With a different window size the box should keep its 600 by 400 shape (within the scaling of its layer) while the cards fill the body.

> **Unverified:** The sizes assume pixel units as described above. If the box looks larger or smaller than 600 by 400, the cause is the layer's scaling, not an error in your code.

## Common mistakes

- **Anchors the wrong way round.** `AnchorMin "0.7 0.7"` with `AnchorMax "0.3 0.3"` gives a collapsed or flipped rectangle. Min is lower-left, Max is upper-right.
- **Mixing up the offset direction.** `OffsetMax` is measured from the top-right corner, so inward means negative numbers. `"10 10"` there pushes the corner outwards.
- **Expecting offsets to scale.** Fractions scale with the parent; offsets are pixels.
- **Division with whole numbers.** `1 / 3` is `0` in C# when both sides are whole numbers. Convert one side to `float`.
- **Culture formatting.** `value.ToString()` without `InvariantCulture` can write commas.
- **Using the player's number as a loop limit.** A player who types a huge number makes your server build a huge interface.
- **Wrong parent.** An element whose parent name does not exist in the container is not shown where you expect.
- **Forgetting a transparent element can still block clicks.** A full-screen invisible panel on top of other buttons may stop them being pressed. This course did not check this behaviour, so test it.

## Troubleshooting

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Element invisible | Zero-size rectangle | Check AnchorMin is smaller than AnchorMax, or that offsets define a size |
| Cards overlap | Gap offsets missing or wrong sign | Use positive on Min, negative on Max |
| Box far too big on a large screen | Used fractions where you wanted a fixed size | Use the same point for both anchors and size with offsets |
| Box position moves between players | Different layer or interface scale | Test `Overlay` and `OverlayNonScaled` at several scales |
| Console error about a number | Comma written as decimal mark | Format numbers with `InvariantCulture` |

## Security considerations

**Naive version.** A plugin lets a player choose how many cards to show and where to attach them:

*Fragment, not a complete file:*

```csharp
int cards = int.Parse(args[0]);
string layer = args[1];
for (int i = 0; i < cards; i++)
{
    container.Add(card, layer, "Card" + i);
}
```

This is unsafe in four ways. `int.Parse` throws an exception on bad text. `cards` is unbounded: a player types `/layoutdemo 2000000` and the server spends seconds building an enormous list, uses a large amount of memory and sends a huge message to that client, and every other player waits because the work runs on the main server thread. The parent is taken from the player, so a player decides which part of the game interface your elements attach to; what happens with an unknown or unexpected parent is not documented in the sources used here, and you should not leave it to a player to find out. And `args[1]` throws if the player gave only one word.

**Safer version.** The complete example parses with `TryParse`, clamps the count to a constant maximum, and maps the second word onto a fixed choice between two layer names the plugin chose. The same principle covers every value in an interface that a player can influence, including how many rows a list shows, how long text is, and which player a button refers to: parse, bound, map to an allow-list.

Also remember that a full-screen element with the cursor enabled can trap a player in a menu they cannot leave. Always provide a visible close button within the panel, as the example does.

## Performance considerations

- Every element is a JSON entry to build and to send. A grid of 12 cards, each with a label, is 24 elements plus about eight for the frame, which is small. A grid of 500 would be around a thousand elements sent in one message. Cap counts and use paging (show twelve at a time).
- Compute positions with arithmetic, not with trial and error at run time, and compute them once. The loop in the example does eight small calculations per card, which is trivial; do not repeat it every tick unless the layout changes.
- Use fractions where you can. They need no knowledge of the player's screen, so you never have to ask the client its size (no way to ask was found in the sources used here).
- Transparent elements still cost a JSON entry. Use a transparent container only when it saves arithmetic, as the body panel does.

## Practice exercises

1. Change the root box to 800 by 500 pixels. Which numbers change and which do not?
2. Make the grid four columns wide. What must change besides the constant?
3. Add a second pinned button at the left of the header that is 60 pixels wide. Work out its anchors and offsets on paper first.
4. Make the root panel stretch instead of being fixed: use anchors `0.2 0.2` to `0.8 0.8` and no offsets. Compare the two on a wide window.
5. Add a footer label that shows `Showing N cards` and make sure it never shows a number greater than 12, even if you later change how `cards` is computed.

## Exercise solutions

<details>
<summary>Solution 1</summary>

Only the offsets of the root: `"-400 -250"` and `"400 250"`. The header, footer, body and cards use fractions and relative offsets, so they follow the root automatically. That is the benefit of putting them inside it.

</details>


<details>
<summary>Solution 2</summary>

Change `Columns` to `4`. The loop and the rows calculation use the constant, so nothing else changes. If you also change the maximum card count, keep it a multiple of the columns so the last row is full.

</details>


<details>
<summary>Solution 3</summary>

Anchor to the left edge with both x values `0`: `AnchorMin = "0 0"`, `AnchorMax = "0 1"`. For 60 pixels wide with 6-pixel margins, `OffsetMin = "6 6"` and `OffsetMax = "66 -6"`. Remember the title label starts at 12 pixels, so move its left offset to `72 0`.

</details>


<details>
<summary>Solution 4</summary>

With anchors `"0.2 0.2"` and `"0.8 0.8"` and no offsets, the box is 60 percent of the screen in each direction, so on a wide window it becomes a wide rectangle. The fixed version keeps its shape. Use stretching for backgrounds and fixed sizes for menus that must look the same everywhere.

</details>


<details>
<summary>Solution 5</summary>

After clamping, `cards` is already at most `MaxCards`. Build the label text from it: `"Showing " + cards + " cards"`. Using the clamped variable (not `parsed`) is what guarantees the limit.

</details>


## Knowledge check

**Question:** What does `AnchorMax = "1 1"` mean?

- 1 pixel from the top
- The element is 1 centimetre wide
- The upper-right corner is at the upper-right corner of the parent
- The element is hidden

<details>
<summary>Show the answer</summary>

**Answer:** The upper-right corner is at the upper-right corner of the parent

Anchors are fractions of the parent from 0 to 1.

</details>


**Question:** Which values give a box that is always 400 pixels wide and centred?

- `AnchorMin "0.3 0"`, `AnchorMax "0.7 1"`
- Both anchors `"0.5 0.5"`, `OffsetMin "-200 ..."`, `OffsetMax "200 ..."`
- Both offsets `"0 0"`
- `AnchorMin "0 0"` and `AnchorMax "400 400"`

<details>
<summary>Show the answer</summary>

**Answer:** Both anchors `"0.5 0.5"`, `OffsetMin "-200 ..."`, `OffsetMax "200 ..."`

The same anchor point at both corners removes the stretching, and the offsets then set the size in pixels.

</details>


**Question:** Why is the card count clamped in the example?

- To make the cards smaller
- Because the CUI refuses more than twelve elements
- Because an unbounded number from a player could make the server build and send a huge interface
- Because three columns need exactly twelve cards

<details>
<summary>Show the answer</summary>

**Answer:** Because an unbounded number from a player could make the server build and send a huge interface

Any loop controlled by player input needs a fixed upper limit.

</details>


**Question:** Why does the grid code write `(float)column / Columns`?

- To make the column negative
- To get a decimal result instead of a whole-number division
- To convert it to a string
- To round it up

<details>
<summary>Show the answer</summary>

**Answer:** To get a decimal result instead of a whole-number division

Whole-number division discards the fraction, so `1 / 3` would be `0`.

</details>


## Further reading

- [Oxide basic CUI guide](https://github.com/OxideMod/Oxide.Docs/tree/main/docs/guides/developers/basic-cui/basic-cui.md): the `Overlay` and `OverlayNonScaled` layers.
- [RustCui.cs in Oxide.Rust](https://github.com/OxideMod/Oxide.Rust/blob/develop/src/RustCui.cs): `CuiRectTransformComponent` and the default parent.
- [Carbon CUI.cs](https://github.com/CarbonCommunity/Carbon/tree/main/src/Carbon.Components/Carbon.Common/src/Carbon/Components/CUI.cs): Carbon-only builder with the `ClientPanels` list and separate anchor numbers.
- [Carbon lightweight UI documentation](https://github.com/CarbonCommunity/Carbon.Documentation/blob/main/docs/devs/features/lightweight-ui.md): Carbon's separate lightweight interface builder (Carbon only).


---

← [L076 Buttons and callbacks](Academy-L076-Buttons-and-callbacks) | [L078 Interface updates and cleanup](Academy-L078-Interface-updates-and-cleanup) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
