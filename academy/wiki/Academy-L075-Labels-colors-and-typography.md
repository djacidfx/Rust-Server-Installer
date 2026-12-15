[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L075 Labels, colors and typography

| | |
| --- | --- |
| Module | 9 · Custom user interfaces |
| Level | Intermediate |
| Time | About 35 minutes |
| Framework | Oxide |

**What you will learn**

- Create labels with font size, alignment and color
- Write colors as red green blue alpha strings and build them with a helper
- Fade text in and out
- Clean and shorten player-supplied text before showing it

**Before you start**

- [L074 First interface panel](Academy-L074-First-interface-panel)
- [L009 Strings and interpolation](Academy-L009-Strings-and-interpolation)
- [L011 Boolean logic and conditionals](Academy-L011-Boolean-logic-and-conditionals)


## In plain English

Text is how most interfaces talk to the player, and most of the work of making an interface readable is choosing how the text looks. In the CUI the text itself lives in a `CuiTextComponent`. A **component** is one property bundle attached to an element; this one carries the words and their style. A `CuiLabel` is a shortcut for "an element with a text component and a position", and `CuiButton` also has a `Text` property of the same type, so everything in this lesson applies to button text too.

The CUI source file lists these properties on `CuiTextComponent`: `Text` (the words), `FontSize` (a whole number), `Font` (a name, as a string), `Align` (where the text sits inside its rectangle), `Color` (a string), `VerticalOverflow` (what to do when text is too tall), `FadeIn` (seconds to fade in) and `Enabled`.

**Alignment.** `Align` takes a `TextAnchor`, a list of nine positions from Unity (the game engine): `UpperLeft`, `UpperCenter`, `UpperRight`, `MiddleLeft`, `MiddleCenter`, `MiddleRight`, `LowerLeft`, `LowerCenter`, `LowerRight`. Titles usually use `MiddleCenter` or `MiddleLeft`; numbers in a table often use `MiddleRight`.

**Colors.** A color is a string of four numbers separated by single spaces: red, green, blue and alpha, each from 0 to 1. Alpha means opacity: 1 is solid, 0 is invisible, 0.5 is see-through. So `"1 0 0 1"` is solid red, `"0 0 0 0.8"` is a mostly solid black, and `"1 1 1 1"` is white. Most people think of colors as numbers from 0 to 255 (the colors in a paint program); you divide by 255. In this lesson a small helper method does the division for you.

**Readability.** Choose a text color that stands out from the panel behind it. White or very light text on a dark, mostly opaque panel is easy to read in daylight and at night; yellow or green text on a pale panel is not. Use sizes consistently: one size for the title, one for body text, one for small notes. A rule of thumb in this course is a title around 22, body around 16 and notes around 12, but the size that looks right depends on the player's screen and interface scale, so test on a real client.

**Player text.** Some of the text you show comes from players: their name, a note they typed. That text is untrusted. It can be very long, it can contain characters that look like markup, and it can be written to confuse. This lesson shows a small cleaning helper and a naive-versus-safe comparison. Never build interface JSON by gluing strings together; let `CuiHelper` serialise the elements.

## Compatibility and framework notes

This lesson targets Oxide and Carbon equally. The text component, labels, `TextAnchor` and the helper calls are the same on both because Carbon reuses the Oxide CUI types.

- **Carbon only:** `Carbon.Components.CUI.CreateText(...)` is a builder method for text on Carbon. It is Carbon-only and is not used here.
- **Oxide and Carbon:** `CuiLabel`, `CuiTextComponent`, and the other classes used below.

> **Unverified:** Game members such as `BasePlayer`, `player.UserIDString`, `player.displayName` and `player.health` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

> **Unverified:** The source shows that `Font` is a string but does not list valid font names, so the example leaves the font at its default. It is also not known from the sources used here whether text in the interface understands markup tags such as bold or color tags, so the example never relies on markup and the cleaning helper removes angle brackets from player text to be safe.

## Step by step

1. Create `LabelStyles.cs` (the file name equals the class name `LabelStyles`).
2. Paste in the complete example and save.
3. Copy it into the plugin folder.

   Windows (PowerShell):

   ```powershell
   Copy-Item .\LabelStyles.cs C:\rustserver\oxide\plugins\
   ```

   Ubuntu (bash):

   ```bash
   cp ./LabelStyles.cs ~/rustserver/oxide/plugins/
   ```

   Carbon: use `carbon/plugins`.
4. Grant yourself the permission. Oxide: `oxide.grant user YourName labelstyles.use`. Carbon: `c.grant user YourName labelstyles.use`.
5. In game, type `/labelstyles` and then `/labelstyles this is my note`. Compare the two panels.
6. Edit the color and size numbers, save the file, and type the command again. The file reloads when it is saved.
7. Try a very long note and some `<b>` characters in a note to see what the cleaning helper does.

## Complete example

Oxide-style plugin; it should also load on Carbon.

**LabelStyles.cs** (complete file)

```csharp
using System.Collections.Generic;
using System.Globalization;
using System.Text;
using Oxide.Game.Rust.Cui;
using UnityEngine;

namespace Oxide.Plugins
{
    [Info("LabelStyles", "WildCat Studio", "1.0.0")]
    [Description("Shows a panel that demonstrates label sizes, alignment and colors")]
    public class LabelStyles : RustPlugin
    {
        private const string PermUse = "labelstyles.use";
        private const string PanelName = "LabelStyles_Root";
        private const int MaxNoteLength = 40;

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

        [ChatCommand("labelstyles")]
        void CmdLabelStyles(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, PermUse))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            string note = "no note";
            if (args.Length > 0)
            {
                note = CleanText(string.Join(" ", args), MaxNoteLength);
            }

            ShowPanel(player, note);
        }

        [ConsoleCommand("labelstyles_close")]
        void CmdClose(ConsoleSystem.Arg arg)
        {
            BasePlayer player = arg.Player();
            if (player == null)
            {
                return;
            }
            openFor.Remove(player.UserIDString);
        }

        // Converts 0-255 color values and a 0-1 alpha into the "r g b a" text the CUI expects.
        private static string Rgba(int red, int green, int blue, float alpha)
        {
            return string.Format(
                CultureInfo.InvariantCulture,
                "{0:0.###} {1:0.###} {2:0.###} {3:0.###}",
                red / 255f, green / 255f, blue / 255f, alpha);
        }

        // Removes control characters and angle brackets, then shortens the text.
        private static string CleanText(string text, int maxLength)
        {
            if (string.IsNullOrEmpty(text))
            {
                return string.Empty;
            }

            StringBuilder builder = new StringBuilder();
            foreach (char c in text)
            {
                if (char.IsControl(c))
                {
                    continue;
                }
                builder.Append(c == '<' || c == '>' ? '?' : c);
                if (builder.Length >= maxLength)
                {
                    break;
                }
            }
            return builder.ToString().Trim();
        }

        private static void AddLabel(CuiElementContainer container, string parent, string text,
            int size, TextAnchor align, string color, string min, string max)
        {
            container.Add(new CuiLabel
            {
                Text = new CuiTextComponent
                {
                    Text = text,
                    FontSize = size,
                    Align = align,
                    Color = color
                },
                RectTransform = new CuiRectTransformComponent { AnchorMin = min, AnchorMax = max }
            }, parent);
        }

        private void ShowPanel(BasePlayer player, string note)
        {
            CuiHelper.DestroyUi(player, PanelName);

            string white = Rgba(255, 255, 255, 1f);
            string grey = Rgba(180, 180, 180, 1f);
            string green = Rgba(80, 200, 80, 1f);
            string yellow = Rgba(230, 200, 60, 1f);
            string red = Rgba(220, 70, 70, 1f);

            CuiElementContainer container = new CuiElementContainer();

            container.Add(new CuiPanel
            {
                Image = new CuiImageComponent { Color = Rgba(20, 20, 24, 0.92f) },
                RectTransform = new CuiRectTransformComponent { AnchorMin = "0.3 0.25", AnchorMax = "0.7 0.75" },
                CursorEnabled = true
            }, "Overlay", PanelName);

            // Title: large, centered, fades in over a third of a second.
            container.Add(new CuiLabel
            {
                Text = new CuiTextComponent
                {
                    Text = "Label styles",
                    FontSize = 24,
                    Align = TextAnchor.MiddleCenter,
                    Color = white,
                    FadeIn = 0.3f
                },
                RectTransform = new CuiRectTransformComponent { AnchorMin = "0.05 0.85", AnchorMax = "0.95 0.97" }
            }, PanelName);

            // Three alignments of the same word in equal-width boxes.
            AddLabel(container, PanelName, "Left", 16, TextAnchor.MiddleLeft, grey, "0.05 0.72", "0.33 0.82");
            AddLabel(container, PanelName, "Center", 16, TextAnchor.MiddleCenter, grey, "0.36 0.72", "0.64 0.82");
            AddLabel(container, PanelName, "Right", 16, TextAnchor.MiddleRight, grey, "0.67 0.72", "0.95 0.82");

            // Health shown in a color that reflects the value.
            float health = player.health;
            string healthColor = health >= 60f ? green : (health >= 30f ? yellow : red);
            AddLabel(container, PanelName, "Health: " + Mathf.RoundToInt(health), 20,
                TextAnchor.MiddleCenter, healthColor, "0.05 0.55", "0.95 0.68");

            // Player-supplied text: the display name and the note are shortened first.
            AddLabel(container, PanelName, "Name: " + CleanText(player.displayName, 24), 14,
                TextAnchor.MiddleLeft, white, "0.05 0.40", "0.95 0.50");
            AddLabel(container, PanelName, "Note: " + note, 14,
                TextAnchor.MiddleLeft, white, "0.05 0.28", "0.95 0.38");

            AddLabel(container, PanelName, "Small print at size 12", 12,
                TextAnchor.LowerCenter, grey, "0.05 0.14", "0.95 0.24");

            container.Add(new CuiButton
            {
                Button = new CuiButtonComponent
                {
                    Command = "labelstyles_close",
                    Close = PanelName,
                    Color = Rgba(150, 40, 40, 1f)
                },
                RectTransform = new CuiRectTransformComponent { AnchorMin = "0.38 0.03", AnchorMax = "0.62 0.12" },
                Text = new CuiTextComponent
                {
                    Text = "Close",
                    FontSize = 14,
                    Align = TextAnchor.MiddleCenter,
                    Color = white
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

- **`using System.Globalization;` and `Rgba`.** The helper `Rgba` divides each of red, green and blue by 255 and formats all four numbers. `CultureInfo.InvariantCulture` forces a full stop as the decimal mark. Without it, a server whose operating system uses a comma as the decimal mark (common in many countries) would produce `0,5 0,5 0,5 1`, which is not a valid color string.
- **`{0:0.###}`** is a format pattern: print the number with up to three digits after the decimal mark, dropping unneeded zeros.
- **`CleanText`** loops over each character of the text. It skips control characters (invisible characters such as line breaks and tabs), replaces `<` and `>` with `?`, and stops once the text reaches the maximum length. `StringBuilder` is a class for building text piece by piece without creating a new string each time.
- **`AddLabel`** is a **helper method**: a small named block of code that does one job so you do not repeat it. It adds one label to a container. Because it does not use any field of the plugin, it is marked `static`.
- **`ShowPanel`** builds five colors up front and reuses them. Naming colors (`white`, `grey`) is better than repeating `"1 1 1 1"` everywhere because you can change a color in one place.
- **The title** uses `FadeIn = 0.3f`, a fade-in time in seconds. `FadeOut` also exists on the label itself, and it is the time to fade away when the element is removed; the source lists it, but how it interacts with `Close` was not checked, so the example does not use it.
- **The three alignment labels** show the same boxes with different `Align` values. Look at where "Left", "Center" and "Right" end up.
- **The health label** picks its color with a conditional expression: green at 60 or more, yellow at 30 or more, red otherwise. Colors that carry meaning should never be the only signal; the number is printed too, so a player who cannot tell the colors apart still gets the information.
- **`Mathf.RoundToInt`** rounds a decimal number to a whole number. It belongs to Unity.
- **The name and note labels** pass player-controlled text through `CleanText` before display.

## Expected behavior

If the plugin loads and you hold the permission, `/labelstyles` should show a dark panel with a title that fades in, three words aligned left, centre and right, your health in green, yellow or red, your cleaned name, the note and a Close button. `/labelstyles this is my note` should show that note. A note longer than 40 characters should appear cut off at 40. A note containing `<b>` should show question marks where the angle brackets were. Pressing Close should dismiss the panel and the pointer.

Without the permission you should see a refusal message in chat.

## Common mistakes

- **Comma in the color.** `"1,0,0,1"` is not a valid color string. Use spaces.
- **Color values from 0 to 255 written directly.** `"255 0 0 1"` is not red; the values are fractions of 1. Use the helper.
- **Alpha forgotten.** A color with three numbers may be rejected or treated as invisible. Always give four.
- **Machine settings change the output.** Formatting numbers without `InvariantCulture` can produce commas on some servers.
- **Text too large for its box.** Large text in a small rectangle is cut off or wraps. Make the rectangle bigger or the size smaller.
- **Light text on a light panel.** If you cannot read it, neither can your players.
- **Assuming a font name.** Do not invent a `Font` value; leave it at its default unless you have confirmed a name for your client.

## Troubleshooting

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Text invisible | Alpha is 0, or text and panel colors match | Check the fourth number; change the contrast |
| Everything black | Color string invalid and defaulted | Print the string with `Puts`; look for commas and missing values |
| Text clipped | Rectangle too small for the font size | Enlarge the anchors or reduce `FontSize` |
| Different colors on different servers | Culture-dependent number formatting | Use `CultureInfo.InvariantCulture` |
| Text shows as `?` where you typed `<` | Working as designed | Remove the replacement if you confirm markup is safe in your use |

## Security considerations

**Naive version.** A plugin lets players set a note and shows it to everyone:

*Fragment, not a complete file:*

```csharp
string note = string.Join(" ", args);
string json = "[{\"name\":\"note\",\"parent\":\"Overlay\",\"components\":[{\"type\":\"UnityEngine.UI.Text\",\"text\":\"" + note + "\"}]}]";
CuiHelper.AddUi(target, json);
```

This is unsafe for several separate reasons. The note is not limited, so a player can send thousands of characters to every other player on each use, which costs bandwidth and can freeze a client's layout. A quotation mark or a backslash inside the note breaks the JSON structure, so the interface fails to load at best and, at worst, a player who knows the structure can add extra elements or components that you never meant to send. And because the string is assembled by hand, it skips the plugin's normal construction path, so mistakes are easy.

**Safer version.** Build the interface from objects (`CuiLabel`, `CuiTextComponent`) and let `CuiHelper` produce the JSON. Clean the text first: drop control characters, replace characters you do not want, limit the length, and trim. Limit how often a player can trigger a display, as [L051](Academy-L051-Cooldowns-and-rate-limiting) explains, and require permission to display text to others. The complete example follows the object path and the cleaning step.

> **Security:** `AddUi` has a string overload and a container overload, and the string overload calls the `CanUseUI` hook. The sources used here do not document how `ToJson` escapes quotation marks, so test with your own text containing quotes before relying on it.

A different risk is spoofing. If players can set text that other players see, a player can write a note that looks like an official server message ("Admin: type this command"). Show player text in a clearly separate area with a label such as "Note from player", and never mix it into your own messages.

## Performance considerations

- Text updates cost network traffic. If a label shows a value that changes every frame (such as a fractional health number), round it so the label changes only when the number the player sees changes. [L078](Academy-L078-Interface-updates-and-cleanup) builds on this.
- A `FadeIn` is drawn by the client, not by the server. Fading costs the server nothing extra, but it adds delay before text is readable, so do not fade important warnings.
- Reuse color strings and helper methods. Building a color string inside a loop that runs for every element on every update creates garbage (short-lived objects the game must clean up). Build them once per container, as the example does.
- Long strings travel in full each time the interface is sent. Limiting length protects both bandwidth and layout.

## Practice exercises

1. Change the title color to yellow using the `Rgba` helper and make the title size 28. Predict whether it still fits in its box.
2. Add a label that shows the server's player count, with one color when fewer than 10 players are online and another when 10 or more.
3. Change how the note is shown: use a smaller, grey label for it, and cut a longer note at 30 characters instead of 40.
4. Write a helper `Percent(float value, float max)` that returns whole numbers 0 to 100 and use it to show `Health: 74%`.
5. Replace the replacement of angle brackets with a version that removes them entirely, and write down one situation where removing is better than replacing and one where it is worse.

## Exercise solutions

<details>
<summary>Solution 1</summary>

Call `Rgba(255, 220, 60, 1f)` and set `FontSize = 28`. A larger font in the same rectangle may be clipped if the box is short; widen the anchors (`0.02 0.85` to `0.98 0.97`) if so.

</details>


<details>
<summary>Solution 2</summary>

Add before the button: 

*Fragment, not a complete file:*

```csharp
int online = BasePlayer.activePlayerList.Count;
AddLabel(container, PanelName, "Online: " + online, 14, TextAnchor.MiddleRight,
    online >= 10 ? green : yellow, "0.05 0.14", "0.95 0.24");
```

Place it at an unused anchor or move the small-print label to make room.

</details>


<details>
<summary>Solution 3</summary>

Change the constant to `private const int MaxNoteLength = 30;`, set the font size of the note label to 12, and use `grey` for the color argument.

</details>


<details>
<summary>Solution 4</summary>

*Fragment, not a complete file:*

```csharp
private static int Percent(float value, float max)
{
    if (max <= 0f)
    {
        return 0;
    }
    return Mathf.Clamp(Mathf.RoundToInt(value / max * 100f), 0, 100);
}
```

The check for `max <= 0f` prevents a division by zero; `Clamp` keeps the result in range if the value is out of range.

</details>


<details>
<summary>Solution 5</summary>

To remove, skip the character with `continue` instead of appending `?`. Removing is better when the character is never meaningful in names and you want clean output. Replacing is better when you want players to see that something was altered, and when removing could join words together or make an empty string that hides the player's input entirely.

</details>


## Knowledge check

**Question:** What does the color string `"0 0 0 0.5"` mean?

- White at half size
- Red at half brightness
- Black at half opacity
- Invalid, because it has four numbers

<details>
<summary>Show the answer</summary>

**Answer:** Black at half opacity

The four numbers are red, green, blue and alpha. Zero for all colors is black; 0.5 alpha is half see-through.

</details>


**Question:** Why does the example use `CultureInfo.InvariantCulture` when formatting colors?

- To make colors brighter
- So the decimal mark is always a full stop, whatever the server's regional settings
- Because Unity requires it
- To translate the text

<details>
<summary>Show the answer</summary>

**Answer:** So the decimal mark is always a full stop, whatever the server's regional settings

A comma as decimal mark would produce an invalid color string on servers with such settings.

</details>


**Question:** Which is the safest way to show a note typed by a player?

- Build the JSON text by joining strings
- Show it without limits so nothing is lost
- Clean it, limit its length and put it into a label object
- Hide it from the server log

<details>
<summary>Show the answer</summary>

**Answer:** Clean it, limit its length and put it into a label object

Cleaning and limiting protect layout and bandwidth; objects avoid hand-built JSON mistakes.

</details>


**Question:** What does `Align = TextAnchor.MiddleRight` do?

- Moves the panel to the right
- Right-clicks the text
- Places the text at the middle height, against the right edge of its rectangle
- Reverses the characters

<details>
<summary>Show the answer</summary>

**Answer:** Places the text at the middle height, against the right edge of its rectangle

`TextAnchor` decides where text sits inside its rectangle.

</details>


## Further reading

- [RustCui.cs in Oxide.Rust](https://github.com/OxideMod/Oxide.Rust/blob/develop/src/RustCui.cs): the full list of `CuiTextComponent` properties.
- [Oxide basic CUI guide](https://github.com/OxideMod/Oxide.Docs/tree/main/docs/guides/developers/basic-cui/basic-cui.md): examples of labels and colors in the official documentation.
- [Carbon CUI.cs](https://github.com/CarbonCommunity/Carbon/tree/main/src/Carbon.Components/Carbon.Common/src/Carbon/Components/CUI.cs): the Carbon-only builder, for comparison.
- [Carbon lightweight UI documentation](https://github.com/CarbonCommunity/Carbon.Documentation/blob/main/docs/devs/features/lightweight-ui.md): Carbon's separate lightweight builder; Carbon-only.


---

← [L074 First interface panel](Academy-L074-First-interface-panel) | [L076 Buttons and callbacks](Academy-L076-Buttons-and-callbacks) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
