[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L079 Complete interactive player menu

| | |
| --- | --- |
| Module | 9 · Custom user interfaces |
| Level | Advanced |
| Time | About 70 minutes |
| Framework | Oxide |

**What you will learn**

- Design a tabbed menu with a fixed layout, a cursor and a close button
- Write callbacks that re-check permission, allow-list every value and rate-limit
- Hide and refuse an admin-only tab on the server, not only on the screen
- Clean up the menu on every exit path

**Before you start**

- [L074 First interface panel](Academy-L074-First-interface-panel)
- [L075 Labels, colors and typography](Academy-L075-Labels-colors-and-typography)
- [L076 Buttons and callbacks](Academy-L076-Buttons-and-callbacks)
- [L077 Anchors, offsets and screen scaling](Academy-L077-Anchors-offsets-and-screen-scaling)
- [L078 Interface updates and cleanup](Academy-L078-Interface-updates-and-cleanup)


## In plain English

This lesson puts everything in the module together. You will build a tabbed menu that a player opens with `/pmenu`: a title bar with a close button, a column of tab buttons on the left and a content area on the right. It has a Rules tab, a Commands tab, a Server info tab, and an Admin tab that only administrators may use. Each tab button runs a console command with the tab's name, and the plugin answers by redrawing the menu with the chosen tab selected.

You already know every part:

- A **fixed-size root box** pinned to the centre ([L077](Academy-L077-Anchors-offsets-and-screen-scaling)).
- **Labels** with sizes and colours ([L075](Academy-L075-Labels-colors-and-typography)).
- **Buttons** whose commands run console commands ([L076](Academy-L076-Buttons-and-callbacks)).
- **A dictionary** that records who has the menu open, and cleanup on unload and disconnect ([L078](Academy-L078-Interface-updates-and-cleanup)).

What is new is the discipline of putting them together, and four design rules.

1. **The menu state lives on the server.** For each open menu the plugin records the player and the selected tab. The client only shows what the plugin sent. If the two disagree, the server's record is the truth.
2. **Every value from a button is a choice among options the server owns.** The tab button sends a tab name. The callback looks that name up in a fixed list. A name that is not in the list is refused. The name never becomes a file name, a command, a permission or anything else.
3. **Two permissions, both checked in the callback.** `playermenu.use` opens the menu and `playermenu.admin` unlocks the Admin tab. Players without the second permission are not shown the Admin tab, and if one of them types the command for that tab by hand, the callback refuses. The first is convenience, the second is security.
4. **Every exit path destroys the menu.** The Close button, an unloaded plugin, a disconnect and a failed send each end by removing the menu and the record.

**Cursor handling.** Rust hides the mouse pointer during normal play, so a clickable interface must request it. The CUI source offers two ways: the property `CursorEnabled` on `CuiPanel`, and a `CuiNeedsCursorComponent` (its type string is `NeedsCursor`; its only property is `Enabled`) that you can attach to an element. This lesson sets `CursorEnabled = true` on the root panel, so the pointer exists exactly as long as the menu does. That is also why the Close button matters: a menu that holds the cursor and cannot be closed traps the player.

## Compatibility and framework notes

This lesson targets Oxide and runs on Carbon with the same code, since it uses only the shared Oxide CUI types, `[ChatCommand]`, `[ConsoleCommand]`, the permission API and the hooks `Unload` and `OnPlayerDisconnected`.

- **Carbon only (not used in the example):** the `Carbon.Components.CUI` builder (`CreateContainer`, `CreatePanel`, `CreateText`, `CreateButton`, `Send`, `Destroy`), `CreateCUI()` inside a `CarbonPlugin`, `[ProtectedCommand]`, `[Permission]`, `[Cooldown]` and the pooled builder's disposal pattern. A Carbon-native version of this menu would be shorter, but it would not load on Oxide.
- **Permissions on Carbon:** `c.grant` and `c.revoke` replace `oxide.grant` and `oxide.revoke`.

> **Carbon note:** A Carbon-native version would build the menu with `new CUI(CuiHandler)` or `CreateCUI()` and send it with `Send(container, player)`. These methods appear in Carbon's source, but their full behaviour was not checked for this course, so treat them as pointers for further reading, not as a recipe. Whatever builder you use, the callbacks need the same checks.

> **Unverified:** Game members such as `BasePlayer`, `BasePlayer.activePlayerList`, `player.UserIDString` and `ConsoleSystem.Arg` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies. `arg.Player()` and `arg.Args` are expected to exist but were not confirmed against the game's `ConsoleSystem.Arg`.

> **Unverified:** It was not checked what the client does when a player presses the Escape key while a cursor-enabled panel is open, or what happens to the interface after death. Test on a real client. The plugin's callbacks are written so that a stale record cannot cause harm.

> **Unverified:** Whether destroying the root also removes the children is client behaviour that was not checked in source for this course. The example relies on the common behaviour; if children remain on your client, destroy them by name.

## Step by step

1. Create `PlayerMenu.cs` (file name equals class name).
2. Paste in the complete example and save.
3. Copy it into the plugin folder.

   Windows (PowerShell):

   ```powershell
   Copy-Item .\PlayerMenu.cs C:\rustserver\oxide\plugins\
   ```

   Ubuntu (bash):

   ```bash
   cp ./PlayerMenu.cs ~/rustserver/oxide/plugins/
   ```

   Carbon: use `carbon/plugins`.
4. Grant the use permission to yourself. Oxide: `oxide.grant user YourName playermenu.use`. Carbon: `c.grant user YourName playermenu.use`.
5. In game type `/pmenu`. Click through the three tabs. The Admin tab should not be visible.
6. Grant the admin permission (`playermenu.admin`), type `/pmenu` again and look for the fourth tab.
7. Revoke the admin permission, but leave the menu open. Type `playermenu_tab admin` in the F1 console. You should be refused.
8. Type `playermenu_tab hack`, `playermenu_tab` and `playermenu_tab rules extra` in the console. Nothing should change.
9. Click quickly several times. Extra clicks within a fraction of a second should be ignored.
10. Press Close, then open again and reload the plugin. The menu should vanish with the reload.

## Complete example

Oxide-style plugin; it should also load on Carbon.

**PlayerMenu.cs** (complete file)

```csharp
using System;
using System.Collections.Generic;
using System.Globalization;
using Oxide.Game.Rust.Cui;
using UnityEngine;

namespace Oxide.Plugins
{
    [Info("PlayerMenu", "WildCat Studio", "1.0.0")]
    [Description("A tabbed in-game menu with safe, rate-limited button callbacks")]
    public class PlayerMenu : RustPlugin
    {
        private const string PermUse = "playermenu.use";
        private const string PermAdmin = "playermenu.admin";
        private const string RootName = "PlayerMenu_Root";
        private const double MinSecondsBetweenActions = 0.25;
        private const int MaxLines = 10;

        private class TabInfo
        {
            public string Id;
            public string Title;
            public bool AdminOnly;
        }

        private class MenuState
        {
            public BasePlayer Player;
            public string Tab;
            public DateTime LastAction;
        }

        // The allow-list of tab names. A button can only ever select one of these.
        private readonly List<TabInfo> tabs = new List<TabInfo>
        {
            new TabInfo { Id = "rules", Title = "Rules" },
            new TabInfo { Id = "commands", Title = "Commands" },
            new TabInfo { Id = "info", Title = "Server info" },
            new TabInfo { Id = "admin", Title = "Admin", AdminOnly = true }
        };

        private readonly Dictionary<string, MenuState> menus = new Dictionary<string, MenuState>();

        void Init()
        {
            permission.RegisterPermission(PermUse, this);
            permission.RegisterPermission(PermAdmin, this);
        }

        void Unload()
        {
            foreach (MenuState state in menus.Values)
            {
                if (state.Player != null)
                {
                    CuiHelper.DestroyUi(state.Player, RootName);
                }
            }
            menus.Clear();
        }

        void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            menus.Remove(player.UserIDString);
        }

        [ChatCommand("pmenu")]
        void CmdOpen(BasePlayer player, string command, string[] args)
        {
            if (!Allowed(player, PermUse))
            {
                player.ChatMessage("You do not have permission to use the menu.");
                return;
            }

            MenuState state;
            if (!menus.TryGetValue(player.UserIDString, out state))
            {
                state = new MenuState { Player = player, Tab = tabs[0].Id, LastAction = DateTime.MinValue };
            }

            if (TooFast(state))
            {
                return;
            }

            state.Tab = tabs[0].Id;
            Render(state);
        }

        [ConsoleCommand("playermenu_tab")]
        void CmdTab(ConsoleSystem.Arg arg)
        {
            // 1. Who is calling?
            BasePlayer player = arg.Player();
            if (player == null)
            {
                return;
            }

            // 2. Permission, checked again.
            if (!Allowed(player, PermUse))
            {
                return;
            }

            // 3. Is a menu open for this player?
            MenuState state;
            if (!menus.TryGetValue(player.UserIDString, out state))
            {
                return;
            }

            // 4. Exactly one word.
            string[] words = arg.Args;
            if (words == null || words.Length != 1)
            {
                return;
            }

            // 5. The word must be one of our tab names.
            TabInfo tab = FindTab(words[0]);
            if (tab == null)
            {
                return;
            }

            // 6. The admin tab needs the admin permission, checked here and not only when drawing.
            if (tab.AdminOnly && !Allowed(player, PermAdmin))
            {
                player.ChatMessage("You do not have permission to open that tab.");
                return;
            }

            // 7. Rate limit.
            if (TooFast(state))
            {
                return;
            }

            state.Tab = tab.Id;
            Render(state);
        }

        [ConsoleCommand("playermenu_close")]
        void CmdClose(ConsoleSystem.Arg arg)
        {
            BasePlayer player = arg.Player();
            if (player == null)
            {
                return;
            }

            CuiHelper.DestroyUi(player, RootName);
            menus.Remove(player.UserIDString);
        }

        private bool Allowed(BasePlayer player, string perm)
        {
            return permission.UserHasPermission(player.UserIDString, perm);
        }

        private bool TooFast(MenuState state)
        {
            DateTime now = DateTime.UtcNow;
            if ((now - state.LastAction).TotalSeconds < MinSecondsBetweenActions)
            {
                return true;
            }
            state.LastAction = now;
            return false;
        }

        private TabInfo FindTab(string id)
        {
            foreach (TabInfo tab in tabs)
            {
                if (string.Equals(tab.Id, id, StringComparison.Ordinal))
                {
                    return tab;
                }
            }
            return null;
        }

        // The content of every tab comes from the server, never from the client.
        private List<string> GetLines(string tabId)
        {
            List<string> lines = new List<string>();
            if (tabId == "rules")
            {
                lines.Add("1. Be respectful to other players.");
                lines.Add("2. No spamming in chat.");
                lines.Add("3. Ask an admin if you are unsure.");
            }
            else if (tabId == "commands")
            {
                lines.Add("/pmenu - open this menu");
                lines.Add("Ask an admin for other commands.");
            }
            else if (tabId == "info")
            {
                lines.Add("Players online: " + BasePlayer.activePlayerList.Count);
                lines.Add("Menus open: " + menus.Count);
            }
            else if (tabId == "admin")
            {
                lines.Add("Administrators only.");
                lines.Add("Open menus: " + menus.Count);
            }
            return lines;
        }

        private static string I(int value)
        {
            return value.ToString(CultureInfo.InvariantCulture);
        }

        private static CuiTextComponent Text(string text, int size, TextAnchor align)
        {
            return new CuiTextComponent { Text = text, FontSize = size, Align = align, Color = "1 1 1 1" };
        }

        // Draws the whole menu for the tab held in the state, replacing any menu already open.
        private void Render(MenuState state)
        {
            BasePlayer player = state.Player;
            bool isAdmin = Allowed(player, PermAdmin);

            CuiHelper.DestroyUi(player, RootName);

            CuiElementContainer container = new CuiElementContainer();

            // Root: fixed 700 x 440 box in the centre; the cursor is enabled for as long as it exists.
            container.Add(new CuiPanel
            {
                Image = new CuiImageComponent { Color = "0.1 0.1 0.13 0.96" },
                RectTransform = new CuiRectTransformComponent
                {
                    AnchorMin = "0.5 0.5",
                    AnchorMax = "0.5 0.5",
                    OffsetMin = "-350 -220",
                    OffsetMax = "350 220"
                },
                CursorEnabled = true
            }, "Overlay", RootName);

            // Title bar, 44 pixels tall, pinned to the top.
            string barName = RootName + "_Bar";
            container.Add(new CuiPanel
            {
                Image = new CuiImageComponent { Color = "0.18 0.18 0.25 1" },
                RectTransform = new CuiRectTransformComponent
                {
                    AnchorMin = "0 1",
                    AnchorMax = "1 1",
                    OffsetMin = "0 -44",
                    OffsetMax = "0 0"
                }
            }, RootName, barName);

            container.Add(new CuiLabel
            {
                Text = Text("Player menu", 20, TextAnchor.MiddleLeft),
                RectTransform = new CuiRectTransformComponent
                {
                    AnchorMin = "0 0",
                    AnchorMax = "1 1",
                    OffsetMin = "14 0",
                    OffsetMax = "-100 0"
                }
            }, barName);

            container.Add(new CuiButton
            {
                Button = new CuiButtonComponent
                {
                    Command = "playermenu_close",
                    Color = "0.6 0.15 0.15 1"
                },
                RectTransform = new CuiRectTransformComponent
                {
                    AnchorMin = "1 0",
                    AnchorMax = "1 1",
                    OffsetMin = "-90 7",
                    OffsetMax = "-8 -7"
                },
                Text = Text("Close", 14, TextAnchor.MiddleCenter)
            }, barName);

            // Tab column: buttons stacked from the top in 42-pixel steps. Admin-only tabs are drawn only for admins.
            string tabsName = RootName + "_Tabs";
            container.Add(new CuiPanel
            {
                Image = new CuiImageComponent { Color = "0 0 0 0" },
                RectTransform = new CuiRectTransformComponent
                {
                    AnchorMin = "0 0",
                    AnchorMax = "0 1",
                    OffsetMin = "10 10",
                    OffsetMax = "170 -54"
                }
            }, RootName, tabsName);

            int slot = 0;
            foreach (TabInfo tab in tabs)
            {
                if (tab.AdminOnly && !isAdmin)
                {
                    continue;
                }

                bool selected = string.Equals(tab.Id, state.Tab, StringComparison.Ordinal);
                container.Add(new CuiButton
                {
                    Button = new CuiButtonComponent
                    {
                        Command = "playermenu_tab " + tab.Id,
                        Color = selected ? "0.25 0.45 0.7 1" : "0.22 0.22 0.28 1"
                    },
                    RectTransform = new CuiRectTransformComponent
                    {
                        AnchorMin = "0 1",
                        AnchorMax = "1 1",
                        OffsetMin = "0 " + I(-(slot + 1) * 42 + 4),
                        OffsetMax = "0 " + I(-slot * 42)
                    },
                    Text = Text(tab.Title, 15, TextAnchor.MiddleCenter)
                }, tabsName);
                slot++;
            }

            // Content area: fills the rest, one label per line, each 30 pixels tall.
            string contentName = RootName + "_Content";
            container.Add(new CuiPanel
            {
                Image = new CuiImageComponent { Color = "0.14 0.14 0.18 1" },
                RectTransform = new CuiRectTransformComponent
                {
                    AnchorMin = "0 0",
                    AnchorMax = "1 1",
                    OffsetMin = "180 10",
                    OffsetMax = "-10 -54"
                }
            }, RootName, contentName);

            List<string> lines = GetLines(state.Tab);
            for (int i = 0; i < lines.Count && i < MaxLines; i++)
            {
                container.Add(new CuiLabel
                {
                    Text = Text(lines[i], 16, TextAnchor.MiddleLeft),
                    RectTransform = new CuiRectTransformComponent
                    {
                        AnchorMin = "0 1",
                        AnchorMax = "1 1",
                        OffsetMin = "14 " + I(-(i + 1) * 30 - 8),
                        OffsetMax = "-14 " + I(-i * 30 - 8)
                    }
                }, contentName);
            }

            if (CuiHelper.AddUi(player, container))
            {
                menus[player.UserIDString] = state;
            }
            else
            {
                menus.Remove(player.UserIDString);
            }
        }
    }
}
```

## How the code works

- **Constants and classes.** `TabInfo` describes one tab (its id, its title, whether it is admin-only). `MenuState` is the record for an open menu: the player, the selected tab and the time of the last action. The `tabs` list is the allow-list; the `menus` dictionary maps each player's id to their `MenuState`.
- **`Init`** registers both permissions.
- **`Unload` and `OnPlayerDisconnected`** are the cleanup paths from [L078](Academy-L078-Interface-updates-and-cleanup): destroy for everyone and clear, forget on disconnect.
- **`CmdOpen`** (the chat command) checks `playermenu.use`, takes the existing state or makes one, applies the rate limit and renders the first tab. The `LastAction` value `DateTime.MinValue` means "a very long time ago", so the first open is never refused.
- **`CmdTab` is the callback that matters.** It follows the seven-step checklist of [L076](Academy-L076-Buttons-and-callbacks): caller, permission, open menu, exactly one word, allow-list lookup, admin permission for admin tabs and rate limit. Only after all seven does it change the tab and redraw. Failures return quietly, except the admin refusal, which sends a short message to explain why nothing happened.
- **`CmdClose`** destroys the menu and removes the record. It does not need a permission check because it does nothing but remove the caller's own interface; it still finds the caller first.
- **`Allowed`, `TooFast` and `FindTab`** are small helper methods so the callback reads as a list of questions. `FindTab` loops over the list and compares with `StringComparison.Ordinal`, an exact, case-sensitive comparison. It returns `null` when nothing matches.
- **`GetLines`** returns the content for a tab from server-side text. The word from the button only chooses which branch runs.
- **`I` and `Text`** are helpers: `I` writes a whole number with a neutral culture, and `Text` builds a text component.
- **`Render`** draws the whole menu. It uses the layout skills from [L077](Academy-L077-Anchors-offsets-and-screen-scaling): a fixed box at the centre, a header strip pinned to the top (`AnchorMin "0 1"`, `AnchorMax "1 1"`, `OffsetMin "0 -44"`), a close button pinned to the right of the strip and a left column whose buttons are stacked in 42-pixel steps by computing offsets from the slot number. The content area stretches with margins. The `selected` flag changes a button's colour so the player can see where they are.
- **The last lines of `Render`** record the state only if `AddUi` succeeded.
- **Cursor.** `CursorEnabled = true` on the root panel is the only cursor request. All other elements are children of the root, so the pointer is present as long as the menu is, and the Close button, the unload hook and the disconnect hook each remove it.

## Expected behavior

If the plugin loads, a player with `playermenu.use` who types `/pmenu` should see a centred dark menu with a title bar, a Close button, three tab buttons (a fourth for holders of `playermenu.admin`) and the Rules text. Clicking a tab should redraw the menu with that tab highlighted and its text shown. Clicking Close should remove the menu and the pointer. A player without the permission should see the refusal message.

Typing `playermenu_tab admin` without the admin permission should show a refusal in chat. Typing an unknown or malformed tab command should do nothing. Clicking very fast should ignore some clicks. Reloading or unloading the plugin should remove all open menus.

> **Unverified:** The layout numbers are untested. If text is cut off or tabs overlap on your client, adjust the pixel values; the structure is what the lesson teaches.

## Common mistakes

- **Hiding the admin tab and stopping there.** The button is not the lock. The callback must check `playermenu.admin`.
- **Using the button's word directly.** `FindTab` returns the server's own `TabInfo`. Do not use `words[0]` for anything else.
- **No way out.** A cursor-enabled panel needs a Close button, and every exit path must destroy the panel.
- **Redrawing without destroying.** Without `DestroyUi` first, two copies stack.
- **Forgetting disconnect and unload.** Records and interface linger.
- **Adding a constructor.** The main class must not have a constructor; initialise fields where they are declared.
- **Class name and file name differ.** `PlayerMenu` must be in `PlayerMenu.cs`.
- **Chat command collisions.** Another plugin may also use `/menu`; the example uses `/pmenu` (see [L105](Academy-L105-Designing-commands-names-help-text-and-conflicts)).

## Troubleshooting

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Menu opens but clicking tabs does nothing | Console command name mismatch or callback returned early | Compare the `Command` text with the `[ConsoleCommand]` string; add temporary `Puts` calls |
| Clicks seem to be ignored | Rate limit too strict, or clicks within 0.25 seconds | Lower `MinSecondsBetweenActions` slightly |
| Admin tab shows for everyone | Permission granted to a group everybody is in | Check `oxide.show user YourName` (Carbon `c.show user YourName`) |
| Cursor remains after closing | Menu not destroyed on that path | Make sure every exit calls `DestroyUi` |
| Text overflows | Line too long for the content area | Shorten text or lower `FontSize` |
| Two menus appear | `Render` did not destroy first | Keep the `DestroyUi` call at the top of `Render` |

## Security considerations

A menu concentrates every risk from this module in one place, so use this list as a review checklist for any interface plugin.

**Naive version.** A typical first menu has one callback for all tabs:

*Fragment, not a complete file:*

```csharp
[ConsoleCommand("menu_tab")]
void CmdTabNaive(ConsoleSystem.Arg arg)
{
    BasePlayer player = arg.Player();
    string tab = arg.Args[0];
    ShowTab(player, tab);                       // trusts the tab name
    if (tab == "admin")
    {
        player.ChatMessage(File.ReadAllText("oxide/data/" + tab + ".txt"));
    }
}
```

It is unsafe in layers. There is no permission check, so anyone who types `menu_tab admin` gets the admin page, whether or not the button was drawn for them. The tab name is used to build a file path, so a player can send a path such as `..` segments and read files on the server (this kind of attack is called path traversal). `arg.Args[0]` throws an error when the player sends nothing. There is no rate limit, so a script can redraw the menu hundreds of times a second and flood both server and client. And there is no record of what the player has open, so the command works even when no menu is open.

**Safer version.** The complete example answers each point: it finds the caller, checks `playermenu.use`, requires an open menu, demands exactly one word, looks the word up in a fixed list, re-checks `playermenu.admin` for the admin tab and limits the rate. Content is chosen by the server's own branch, so no player text ever becomes a path, a command or a permission name.

- **Authorisation is per action.** Permissions can change while a menu is open. The example re-checks at the moment of each click. It does not poll, so a revoked player still sees the old menu until their next click, but cannot do anything with it. If that matters, combine the menu with the permission polling from [L078](Academy-L078-Interface-updates-and-cleanup).
- **Information shown to a player is delivered to their client.** Do not render data in a hidden tab that you would not give the player directly; only draw the admin tab for administrators, and keep sensitive values out of the interface text.
- **Do not log secrets.** If you log menu actions, log the action and player id, nothing more ([L093](Academy-L093-Credentials-and-player-privacy)).
- **Other plugins can see interface traffic.** The `CanUseUI` hook can intercept what you send. Do not put secrets in interface text.

## Performance considerations

- **Redraw cost.** This menu redraws everything on each tab click: roughly twenty elements. That is fine for a menu a person clicks. Do not redraw on a timer. If a tab ever needs live data, update only its content labels (the technique from [L078](Academy-L078-Interface-updates-and-cleanup)).
- **Rate limit also protects performance.** At most four redraws a second per player, and a flood of invalid commands exits at the first failed check, before any building.
- **Memory.** One `MenuState` per open menu; entries are removed on close, disconnect and unload. No timers are needed, so the plugin costs nothing when nobody is using it.
- **Content lines.** `GetLines` allocates a small list per redraw. If the content is fixed, build it once at load time and reuse it.
- **Limit the number of lines.** `MaxLines` bounds the loop even if a future change makes the content larger.

## Practice exercises

1. Add a fifth tab called "Rewards" with two lines of text. Which two places must change?
2. Highlight the selected tab with a different text colour as well as a button colour.
3. Make the menu close when the player presses the tab that is already selected. Think first about whether this is a good design.
4. Move the content lines into a configuration file so an administrator can edit the rules without touching the code (see [L054](Academy-L054-Configuration-classes) and [L055](Academy-L055-Default-configuration-generation)). What validation does the plugin need on the loaded text?
5. Add a "Kit" button in the Commands tab that gives a small starter pack once per player. Write down, before coding, each check its callback needs and how you will remember who has already claimed.

## Exercise solutions

<details>
<summary>Solution 1</summary>

Add a `TabInfo` to the `tabs` list and a branch to `GetLines`. Nothing else: the allow-list drives the buttons, the callback lookup and the layout. If you forget `GetLines`, the tab opens but is empty.

</details>


<details>
<summary>Solution 2</summary>

Choose the text colour in `Render` with the same `selected` flag. Because the `Text` helper fixes the colour at white, add a colour parameter or set `Color` afterwards on the returned component.

</details>


<details>
<summary>Solution 3</summary>

Compare the clicked tab with `state.Tab` in `CmdTab`. If they match, destroy the menu and remove the record exactly as `CmdClose` does. Many players find this surprising, so a visible Close button is usually the better design; if you add this behaviour, keep the Close button as well.

</details>


<details>
<summary>Solution 4</summary>

Read lines from the configuration in `OnServerInitialized` or `Loaded` (Oxide loads configuration asynchronously) and validate: not null, limited line count (at most `MaxLines`), limited line length, no control characters. Untrusted text, even from an administrator's file, can be wrong or huge. The helpers from [L075](Academy-L075-Labels-colors-and-typography) apply here. Use defaults if loading fails.

</details>


<details>
<summary>Solution 5</summary>

Checks: caller is a player; permission to use; menu open and the Commands tab selected; no arguments needed (ignore any); rate limit; claim record not present; then give the fixed items from a server table. Remember claims in a dictionary saved with the data file system (see [L059](Academy-L059-Persistent-player-data)), so a reload or restart does not forget them. A kit that can be claimed again after a reload is a duplicate-reward vulnerability.

</details>


## Knowledge check

**Question:** Why does `playermenu_tab` check `playermenu.admin` again even though the Admin tab is hidden?

- Hidden tabs cannot be hidden
- The client forgets the permission
- A player can type the command by hand without ever seeing the button
- Oxide runs the callback twice

<details>
<summary>Show the answer</summary>

**Answer:** A player can type the command by hand without ever seeing the button

Hiding is presentation. Authorisation belongs in the code that acts.

</details>


**Question:** What does the allow-list lookup `FindTab(words[0])` protect against?

- Slow clicks
- Using a client-supplied word as something the server did not choose
- Capital letters in tab titles
- Missing cursors

<details>
<summary>Show the answer</summary>

**Answer:** Using a client-supplied word as something the server did not choose

Only names in the server's list produce a result; anything else is ignored.

</details>


**Question:** Which of these must destroy the menu?

- Only the Close button
- Only plugin unload
- Close, unload and disconnect handling at least (and a failed send must not leave a record)
- None; the client removes it

<details>
<summary>Show the answer</summary>

**Answer:** Close, unload and disconnect handling at least (and a failed send must not leave a record)

Every exit path needs cleanup or a player can be left with a pointer and a dead interface.

</details>


**Question:** Why does the menu root set `CursorEnabled = true`?

- To make the menu transparent
- So the player sees a pointer and can click the buttons
- To lock the keyboard
- To grant permissions

<details>
<summary>Show the answer</summary>

**Answer:** So the player sees a pointer and can click the buttons

The pointer is hidden in normal play; `CursorEnabled` on the panel and a `CuiNeedsCursorComponent` are the ways the CUI source offers to request it.

</details>


## Further reading

- [RustCui.cs in Oxide.Rust](https://github.com/OxideMod/Oxide.Rust/blob/develop/src/RustCui.cs): `CuiPanel.CursorEnabled`, `CuiNeedsCursorComponent` and the button members.
- [Oxide basic CUI guide](https://github.com/OxideMod/Oxide.Docs/tree/main/docs/guides/developers/basic-cui/basic-cui.md): the official cursor and button examples.
- [Oxide permissions guide](https://docs.oxidemod.com/guides/developers/permissions): registering and checking the two permissions.
- [Carbon CUI.cs](https://github.com/CarbonCommunity/Carbon/tree/main/src/Carbon.Components/Carbon.Common/src/Carbon/Components/CUI.cs): the Carbon-only builder, for a Carbon-native rewrite.
- [Carbon CarbonPlugin.cs](https://github.com/CarbonCommunity/Carbon/blob/main/src/Carbon.Components/Carbon.Common/src/Carbon/CarbonPlugin.cs): where `CreateCUI()` and the cooldown helper come from (Carbon only).


---

← [L078 Interface updates and cleanup](Academy-L078-Interface-updates-and-cleanup) | [L080 Plugin dependencies](Academy-L080-Plugin-dependencies) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
