[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# CUI elements


**Applies to:** Oxide CUI types (verified from `RustCui.cs`); Carbon reuses the same `Oxide.Game.Rust.Cui` types (verified) and adds Carbon-only builders (marked). Source-reviewed only.

Lessons: [Rust CUI fundamentals](Academy-L073-Rust-CUI-fundamentals), [First interface panel](Academy-L074-First-interface-panel), [Labels, colors and typography](Academy-L075-Labels-colors-and-typography), [Buttons and callbacks](Academy-L076-Buttons-and-callbacks), [Anchors and offsets](Academy-L077-Anchors-offsets-and-screen-scaling), [Updates and cleanup](Academy-L078-Interface-updates-and-cleanup), [Interactive menu](Academy-L079-Complete-interactive-player-menu).

> **Unverified:** Game members such as `BasePlayer` and `ConsoleSystem.Arg` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

## Namespace and containers

| Item | Detail | Confidence |
| --- | --- | --- |
| Namespace | `Oxide.Game.Rust.Cui` (also in Carbon) | verified |
| `CuiElementContainer` | A `List<CuiElement>` | verified |
| `container.Add(...)` | `Add(CuiButton \| CuiLabel \| CuiPanel, string parent = "Hud", string name = null, string destroyUi = null)`; returns the element name; null or empty name becomes a GUID | verified |
| `container.ToJson()` / `ToString()` | Serialise through `CuiHelper.ToJson` | verified |

## CuiHelper (static)

| Member | Notes | Confidence |
| --- | --- | --- |
| `bool AddUi(BasePlayer player, List<CuiElement> elements)` | False when `player` or `player.net` is null | verified |
| `bool AddUi(BasePlayer player, string json)` | Calls hook `CanUseUI(player, json)`; a non-null return stops the send | verified |
| `bool DestroyUi(BasePlayer player, string elem)` | Calls hook `OnDestroyUI(player, name)` per element | verified |
| `DestroyUi(BasePlayer, List<string>)`, `DestroyUi(BasePlayer, string[])` | Return bool | verified |
| `string ToJson(IReadOnlyList<CuiElement> elements, bool format = false)` | | verified |
| `FromJson(string json)`, `string GetGuid()` (N format) | | verified |
| `SetColor(this ICuiColor, Color)`, `GetColor(this ICuiColor)` | Extension methods | verified |
| Carbon extras: `ActivePanels`, `GetActivePanelList(player)`, `DestroyActivePanelList(player, string[] except = null)` | Carbon's own `CuiHelper` | verified |

Carbon declares matching hook files for `CanUseUI` and `OnDestroyUI` under `Carbon.Hooks.Community/src/CUI`.

## Elements and components

| Class | Members | Confidence |
| --- | --- | --- |
| `CuiElement` | `string Name`, `string Parent`, `string DestroyUi`, `List<ICuiComponent> Components`, `float FadeOut`, `bool Update`, `bool? ActiveSelf` | verified |
| `CuiPanel` | `Image` (`CuiImageComponent`), `RawImage` (`CuiRawImageComponent`, null by default), `RectTransform`, `bool CursorEnabled`, `bool KeyboardEnabled`, `float FadeOut` | verified |
| `CuiLabel` | `Text` (`CuiTextComponent`), `RectTransform`, `float FadeOut` | verified |
| `CuiButton` | `Button` (`CuiButtonComponent`), `RectTransform`, `Text` (`CuiTextComponent`), `float FadeOut`; a button with text gets a second child element for the text | verified |
| `CuiRectTransformComponent` (Type `"RectTransform"`) | `AnchorMin`, `AnchorMax`, `OffsetMin`, `OffsetMax`, `Pivot` are **strings** of space-separated floats (for example `"0.1 0.2"`); `Rotation` is a float | verified |
| `CuiTextComponent` (Type `"UnityEngine.UI.Text"`) | `string Text`, `int FontSize`, `string Font`, `TextAnchor Align`, `string Color` (`"r g b a"`), `VerticalWrapMode VerticalOverflow`, `float FadeIn`, `bool? Enabled`, `bool? BlocksRaycast` | verified |
| `CuiButtonComponent` (Type `"UnityEngine.UI.Button"`) | `string Command`, `string Close`, `string Color`, `string Sprite`, `string Material`, `Image.Type ImageType`, `float FadeIn`, `bool? Interactable`, `NormalColor`, `HighlightedColor`, `PressedColor`, `SelectedColor`, `DisabledColor`, `ColorMultiplier`, `FadeDuration` | verified |
| `CuiImageComponent` | `Sprite`, `Material`, `Color`, `ImageType`, `Png`, `Slice`, `ItemId`, `SkinId`, `FadeIn` | verified |
| `CuiRawImageComponent` | `Sprite`, `Color`, `Material`, `string Url`, `string Png`, `string SteamId`, `FadeIn` | verified |
| `CuiNeedsCursorComponent` (`"NeedsCursor"`), `CuiNeedsKeyboardComponent` (`"NeedsKeyboard"`) | Only `bool? Enabled` | verified |
| Also present | `CuiOutlineComponent`, `CuiInputFieldComponent` (`Command`, `CharsLimit`, `IsPassword`, `NeedsKeyboard`, `Autofocus`, `ReadOnly`), `CuiCountdownComponent` | verified (names and members) |

## Layers (parent names)

| Parent | Meaning | Confidence |
| --- | --- | --- |
| `"Hud"` | Default parent in code | verified |
| `"Overlay"` | Top layer in front of most Rust UI | verified (docs) |
| `"OverlayNonScaled"` | Scales to resolution but not the client UI scale setting | verified (docs) |
| `"TechTree"` | Used in the docs' workbench example | verified (docs) |
| Carbon `CUI.ClientPanels` | `Overall`, `Overlay`, `OverlayNonScaled`, `Hud`, `HudMenu`, `Under`, `UnderNonScaled`, `Inventory`, `TechTree`, `Crafting`, `Contacts`, `Clans`, `Map` | verified (Carbon only) |

## A minimal panel

*Fragment, not a complete file:*

```csharp
// Oxide RustPlugin. Needs: using Oxide.Game.Rust.Cui; using UnityEngine;
private const string PanelName = "MyPluginName.Panel";   // CUSTOMIZE

private void ShowPanel(BasePlayer player)
{
    if (player == null || !player.IsConnected) return;
    CuiHelper.DestroyUi(player, PanelName);               // never stack duplicates

    var container = new CuiElementContainer();
    container.Add(new CuiPanel
    {
        Image = { Color = "0 0 0 0.8" },
        RectTransform = { AnchorMin = "0.3 0.4", AnchorMax = "0.7 0.6" },
        CursorEnabled = true
    }, "Overlay", PanelName);

    container.Add(new CuiButton
    {
        Button = { Command = "myplugin.close", Close = PanelName, Color = "0.6 0.1 0.1 1" },
        RectTransform = { AnchorMin = "0.4 0.1", AnchorMax = "0.6 0.3" },
        Text = { Text = "Close", FontSize = 14, Align = TextAnchor.MiddleCenter }
    }, PanelName);

    CuiHelper.AddUi(player, container);
}
```

This fragment is a fragment: it needs a `[ConsoleCommand("myplugin.close")]` handler (taking `ConsoleSystem.Arg arg`) if the `Command` string is to do anything; `Close` alone already removes the panel on press. It is source-reviewed only, not compiled or run. `AddUi` accepts a `CuiElementContainer` because it is a `List<CuiElement>`. Whether `CursorEnabled` on the panel is enough to show the cursor was not fully read; `CuiNeedsCursorComponent` is the documented cursor component (the docs say it shows a cursor so players can click).

## Buttons and callbacks

| Fact | Confidence |
| --- | --- |
| `Command` is run as a console command when the button is pressed; handle it with `[ConsoleCommand("name")]` taking `ConsoleSystem.Arg arg` | verified |
| Extra words after the command name are expected in `arg.Args`; `arg.Args` and `arg.Player()` details are not confirmed | inferred / unverified |
| `Close` names an element to close on press | verified |
| Clients can issue the same command without seeing the button, so the callback must re-check permission and validate input | inferred (Academy rule) |

## Cleanup

- Destroy the panel in `Unload()` for every online player and when a player disconnects (`BasePlayer.activePlayerList` is the standard way to loop online players).
- `DestroyUi(player, name)` takes the name of an element you added (for example the `PanelName` above). Whether child elements go with their parent is client behaviour and was not confirmed, so destroy every top-level name you created.
- Prefer one named panel per player over many anonymous ones.

## Carbon-only builders

| Item | Detail | Confidence |
| --- | --- | --- |
| `CarbonPlugin.CreateCUI()` | Returns `new CUI(CuiHandler)` | verified |
| `readonly struct CUI : IDisposable` (`Carbon.Components`) | `CreateContainer(string panel, string color = "0 0 0 0", ..., ClientPanels parent = ClientPanels.Overlay, ...)`, `CreatePanel`, `CreateText`, `CreateButton`, `CreateInputField`, `CreateImage`, `Send(CuiElementContainer, BasePlayer)`, `Destroy(string name, BasePlayer)` | verified |
| `CreateProtectedButton` | Same parameters as `CreateButton`; what it protects is unverified | verified (signature); unverified (semantics) |
| `LUI` via `cui.v2` | `CreatePanel`, `CreateText`, `SendUi(player)`; `SendUiJson` for debugging | verified (docs) |
| `[ProtectedCommand]` | Randomised callable name for `ProtectedButton` and `ProtectedInputField` | verified (docs) |

None of these exist on Oxide. Plugins that must run on both use Oxide's `Cui*` classes.

## Performance

Send once, update with `Update = true` on an element only when needed, and avoid per-tick redraws for every player. Details are in [Interface updates and cleanup](Academy-L078-Interface-updates-and-cleanup). Coroutine and timer cleanup rules are in [Timers](Academy-Reference-Timers-and-scheduling).

Sources: https://github.com/OxideMod/Oxide.Rust/blob/develop/src/RustCui.cs, https://github.com/OxideMod/Oxide.Docs/tree/main/docs/guides/developers/basic-cui/basic-cui.md, https://github.com/CarbonCommunity/Carbon/tree/main/src/Carbon.Components/Carbon.Common/src/Oxide/CUI/CuiHelper.cs, https://github.com/CarbonCommunity/Carbon/tree/main/src/Carbon.Components/Carbon.Common/src/Carbon/Components/CUI.cs, https://github.com/CarbonCommunity/Carbon.Documentation/blob/main/docs/devs/features/lightweight-ui.md, https://carbonmod.gg/devs/features/commands.


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
