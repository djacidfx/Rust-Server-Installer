[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L078 Interface updates and cleanup

| | |
| --- | --- |
| Module | 9 · Custom user interfaces |
| Level | Advanced |
| Time | About 40 minutes |
| Framework | Oxide |

**What you will learn**

- Update one element of an open interface instead of rebuilding it
- Track open panels per player in a dictionary
- Destroy interfaces on Unload, on disconnect and when permission is revoked
- Run one shared timer that stops when nobody is watching

**Before you start**

- [L074 First interface panel](Academy-L074-First-interface-panel)
- [L076 Buttons and callbacks](Academy-L076-Buttons-and-callbacks)


## In plain English

A static panel is easy: you show it, the player clicks Close, and you destroy it. Real plugins show things that change: a countdown, a player's health, a list that grows. This lesson shows how to update an interface that is already on the screen, and, more importantly, how to be sure that everything you show is eventually taken away.

Two jobs belong together.

**Updating.** The player's client already has your elements. To change one of them you can destroy that element (by its name) and add a new version under the same name. Only the changed element travels over the network, not the whole interface. A more complete approach is a panel made of two layers: a **frame** that never changes (background, title, border), and **value elements** that you replace on each update. You build the frame once and replace only the values.

**Cleanup.** Because the server cannot see the player's screen, it must remember what it has shown. The tool for that is a **dictionary**: a collection that stores values by key (see [L014](Academy-L014-Dictionaries)). Here the key is the player's identifier string and the value is a small record of what the player is looking at. Every time your plugin shows something, it writes an entry; every time it removes something, it deletes the entry. Then three events become simple:

- **The plugin unloads.** Unloading happens whenever you save the file during development, update a plugin on a live server or restart. Go through the dictionary, destroy each player's interface and clear the dictionary. If you forget, players keep a dead interface on the screen.
- **A player disconnects.** The client is gone, so no destroy message is needed, but the dictionary entry must go. Otherwise it grows with every player who ever used the feature and your timer keeps trying to update people who left.
- **The situation changes.** For example, an administrator revokes the permission while the panel is open. A well-behaved plugin notices and removes the panel.

A **timer** is how the plugin does something every few seconds (see [L083](Academy-L083-Timers-and-scheduled-tasks)). In this lesson one shared timer updates every viewer. The plugin starts the timer when the first player turns the display on and destroys it when the last player turns it off, so an unused plugin costs nothing.

## Compatibility and framework notes

This lesson targets Oxide and works on Carbon with the same code.

- **Same on both:** `CuiHelper.AddUi`, `CuiHelper.DestroyUi`, the hooks `Unload` and `OnPlayerDisconnected`, `timer.Every` and `Timer.Destroy()`.
- **Carbon only:** Carbon's `CuiHelper` has extras that track panels for you: `ActivePanels`, `GetActivePanelList(player)` and `DestroyActivePanelList(player, except)`. Their names and signatures appear in Carbon's source, but their behaviour was not checked for this course. Oxide has nothing equivalent, so the example tracks panels itself. If you write for both frameworks, track them yourself.
- **Timers on unload:** Oxide's documentation says `timer.Every` runs until it is destroyed or the plugin unloads, and its source shows plugin timers being destroyed when the plugin is removed. Whether Carbon does the same was not confirmed, so the example destroys its own timer in `Unload()` on both frameworks.

> **Carbon note:** Tracking panels yourself is still the portable approach. Do not depend on Carbon's panel list in code that must also run on Oxide.

> **Unverified:** Game members such as `BasePlayer`, `BasePlayer.activePlayerList`, `player.IsConnected`, `player.health` and `player.UserIDString` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

> **Unverified:** What happens to a player's open interface when the player dies, respawns or changes server was not checked for this course. The hook `OnPlayerRespawned` exists (see the Oxide hooks index), so a plugin can react, but test what you see on a real client.

## Step by step

1. Create `LiveStatus.cs` (file name equals class name).
2. Paste in the complete example and save.
3. Copy it into the plugin folder.

   Windows (PowerShell):

   ```powershell
   Copy-Item .\LiveStatus.cs C:\rustserver\oxide\plugins\
   ```

   Ubuntu (bash):

   ```bash
   cp ./LiveStatus.cs ~/rustserver/oxide/plugins/
   ```

   Carbon: use `carbon/plugins`.
4. Grant yourself the permission. Oxide: `oxide.grant user YourName livestatus.use`. Carbon: `c.grant user YourName livestatus.use`.
5. In game type `/livestatus`. A small box should appear near the top left showing health and the number of players online.
6. Wait a few seconds, then take damage or eat. The health number should follow your health after the next update.
7. Type `/livestatus` again. The box should disappear.
8. Show it again and reload the plugin from the server console. The box should disappear by itself.
9. Show it again and revoke your permission. Within a couple of seconds the box should disappear. Oxide: `oxide.revoke user YourName livestatus.use`. Carbon: `c.revoke user YourName livestatus.use`.
10. Ask a friend (or use a second client) to show the box and disconnect. The server console should show no errors.

## Complete example

Oxide-style plugin; it should also load on Carbon.

**LiveStatus.cs** (complete file)

```csharp
using System;
using System.Collections.Generic;
using Oxide.Game.Rust.Cui;
using UnityEngine;

namespace Oxide.Plugins
{
    [Info("LiveStatus", "WildCat Studio", "1.0.0")]
    [Description("A small status box that updates every few seconds and cleans up after itself")]
    public class LiveStatus : RustPlugin
    {
        private const string PermUse = "livestatus.use";
        private const string FrameName = "LiveStatus_Frame";
        private const string ValueName = "LiveStatus_Value";
        private const float UpdateSeconds = 2f;
        private const double MinSecondsBetweenToggles = 1.0;

        private class Viewer
        {
            public BasePlayer Player;
            public string LastText;
        }

        // Every player who currently has the box on screen.
        private readonly Dictionary<string, Viewer> viewers = new Dictionary<string, Viewer>();
        private readonly Dictionary<string, DateTime> lastToggle = new Dictionary<string, DateTime>();
        private Timer updateTimer;

        void Init()
        {
            permission.RegisterPermission(PermUse, this);
        }

        void Unload()
        {
            StopTimer();
            foreach (Viewer viewer in viewers.Values)
            {
                if (viewer.Player != null)
                {
                    CuiHelper.DestroyUi(viewer.Player, FrameName);
                }
            }
            viewers.Clear();
            lastToggle.Clear();
        }

        void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            viewers.Remove(player.UserIDString);
            lastToggle.Remove(player.UserIDString);
            if (viewers.Count == 0)
            {
                StopTimer();
            }
        }

        [ChatCommand("livestatus")]
        void CmdToggle(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, PermUse))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            DateTime now = DateTime.UtcNow;
            DateTime last;
            if (lastToggle.TryGetValue(player.UserIDString, out last)
                && (now - last).TotalSeconds < MinSecondsBetweenToggles)
            {
                return;
            }
            lastToggle[player.UserIDString] = now;

            if (viewers.ContainsKey(player.UserIDString))
            {
                Hide(player);
            }
            else
            {
                Show(player);
            }
        }

        private void Show(BasePlayer player)
        {
            CuiHelper.DestroyUi(player, FrameName);

            // The frame is built once and never changes.
            CuiElementContainer container = new CuiElementContainer();
            container.Add(new CuiPanel
            {
                Image = new CuiImageComponent { Color = "0 0 0 0.6" },
                RectTransform = new CuiRectTransformComponent { AnchorMin = "0.01 0.9", AnchorMax = "0.2 0.98" }
            }, "Overlay", FrameName);

            Viewer viewer = new Viewer { Player = player, LastText = string.Empty };
            viewers[player.UserIDString] = viewer;

            if (!CuiHelper.AddUi(player, container))
            {
                viewers.Remove(player.UserIDString);
                return;
            }

            UpdateValue(viewer, BasePlayer.activePlayerList.Count);
            StartTimer();
        }

        private void Hide(BasePlayer player)
        {
            CuiHelper.DestroyUi(player, FrameName);
            viewers.Remove(player.UserIDString);
            if (viewers.Count == 0)
            {
                StopTimer();
            }
        }

        private void StartTimer()
        {
            if (updateTimer == null)
            {
                updateTimer = timer.Every(UpdateSeconds, UpdateAll);
            }
        }

        private void StopTimer()
        {
            if (updateTimer != null)
            {
                updateTimer.Destroy();
                updateTimer = null;
            }
        }

        private void UpdateAll()
        {
            if (viewers.Count == 0)
            {
                StopTimer();
                return;
            }

            int online = BasePlayer.activePlayerList.Count;
            List<string> finished = null;

            foreach (KeyValuePair<string, Viewer> pair in viewers)
            {
                BasePlayer player = pair.Value.Player;

                bool gone = player == null || !player.IsConnected;
                bool allowed = !gone && permission.UserHasPermission(player.UserIDString, PermUse);

                if (!allowed)
                {
                    if (finished == null)
                    {
                        finished = new List<string>();
                    }
                    finished.Add(pair.Key);
                    continue;
                }

                UpdateValue(pair.Value, online);
            }

            // Removing while looping over the dictionary would throw an error, so remove afterwards.
            if (finished != null)
            {
                foreach (string id in finished)
                {
                    Viewer viewer = viewers[id];
                    if (viewer.Player != null && viewer.Player.IsConnected)
                    {
                        CuiHelper.DestroyUi(viewer.Player, FrameName);
                    }
                    viewers.Remove(id);
                }
            }

            if (viewers.Count == 0)
            {
                StopTimer();
            }
        }

        // Replaces only the changing text, and only when the text really changed.
        private void UpdateValue(Viewer viewer, int online)
        {
            string text = "Health " + Mathf.RoundToInt(viewer.Player.health) + "   Online " + online;
            if (text == viewer.LastText)
            {
                return;
            }
            viewer.LastText = text;

            CuiHelper.DestroyUi(viewer.Player, ValueName);

            CuiElementContainer container = new CuiElementContainer();
            container.Add(new CuiLabel
            {
                Text = new CuiTextComponent
                {
                    Text = text,
                    FontSize = 14,
                    Align = TextAnchor.MiddleCenter,
                    Color = "1 1 1 1"
                },
                RectTransform = new CuiRectTransformComponent { AnchorMin = "0 0", AnchorMax = "1 1" }
            }, FrameName, ValueName);

            CuiHelper.AddUi(viewer.Player, container);
        }
    }
}
```

## How the code works

- **`Viewer`** is a small class holding a player and the text last sent to them. It is the value in the `viewers` dictionary. `lastToggle` is a second dictionary used for rate limiting.
- **`updateTimer`** holds the one shared timer, or `null` when none is running. The type `Timer` is the plugin timer object that has a `Destroy()` method.
- **`Unload()`** stops the timer first, then destroys the frame (and, through it, the value label) for every viewer, then clears both dictionaries.
- **`OnPlayerDisconnected`** forgets the player and stops the timer if nobody is left.
- **`CmdToggle`** checks permission, applies a one-second rate limit, then toggles. The limit stops a player from flooding the server by pressing the command repeatedly.
- **`Show`** destroys any old frame, adds the frame once, records the viewer and draws the first value. It records the viewer only if `AddUi` succeeded; otherwise it removes the entry again.
- **`Hide`** removes the frame and the dictionary entry, and stops the timer when the last viewer leaves.
- **`StartTimer` and `StopTimer`** guard against creating two timers and against using a timer that is already gone. `timer.Every(seconds, action)` runs the action again and again until it is destroyed.
- **`UpdateAll`** is what the timer runs. It first computes the player count once, because it is the same for everyone. For each viewer it decides whether the viewer has gone (disconnected) or lost the permission. Those viewers are collected into a list and removed after the loop, because changing a dictionary while looping over it throws an error. The rest are updated.
- **`UpdateValue`** builds the text and returns at once if it matches what the player already sees. Otherwise it destroys the old value label and adds a new one with the same name, so only a small message travels.

> **Unverified:** `CuiElementContainer.Add` accepts a `destroyUi` argument, and `CuiElement` has `DestroyUi` and `Update` members. They appear in the CUI source, but their behaviour was not checked. A likely use is `container.Add(label, FrameName, ValueName, ValueName)` to replace an element in one message instead of destroying it first. Do not rely on it without testing; the destroy-then-add approach used here is certain to use only confirmed calls.

## Expected behavior

If the plugin loads, a permitted player typing `/livestatus` should see a dark box at the top left reading something like `Health 100   Online 3`. The text should change within a couple of seconds of a change in health or player count. A second `/livestatus` should remove the box. Reloading or unloading the plugin should remove the box for everyone. Revoking the permission should remove the box at the next update (within about two seconds). A player who disconnects should leave no error in the server console.

If nobody is showing the box, the plugin should have no running timer.

## Common mistakes

- **A new timer on every command.** Calling `timer.Every(...)` inside the chat command creates one more timer each time. They multiply and never stop. Use one shared timer.
- **Not stopping the timer when nobody is watching.** Oxide ends a plugin's timers on unload, but while the plugin is loaded a timer with no viewers still fires, loops and costs time. Destroy it when the last viewer leaves, and destroy it yourself in `Unload()` in case the framework does not.
- **Removing from the dictionary during the loop.** This throws an exception ("Collection was modified"). Collect keys first.
- **Holding `BasePlayer` forever.** Always check `player == null` and `player.IsConnected` before using a stored player.
- **Updating every tick even when nothing changed.** Compare the new text with the last text.
- **Rebuilding the frame on every update.** Build it once.
- **Ignoring the player who was revoked.** Without the check in `UpdateAll`, a player who lost permission keeps the display.
- **Forgetting the empty state.** When no viewers remain, stop the timer.

## Troubleshooting

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Box stays after reload | `Unload()` missing or throws an error before destroying | Check the console; destroy first, clear second |
| Console shows "Collection was modified" | Removed from the dictionary inside the loop | Collect ids and remove afterwards |
| Values never change | Timer never started, or text unchanged | Check `StartTimer()` is called; print the text with `Puts` |
| Server console fills with errors after a player leaves | The viewer remained in the dictionary | Remove in `OnPlayerDisconnected` and check `IsConnected` |
| Box flickers | Frame is rebuilt on each update | Rebuild only the value element |
| Timers keep running with nobody watching | `StopTimer` not called when the count reaches zero | Call it in `Hide`, disconnect and `UpdateAll` |

## Security considerations

**Naive version.** The most common mistakes in interface cleanup have security consequences, because stale state is state that an attacker can exploit or an accident can corrupt:

*Fragment, not a complete file:*

```csharp
[ChatCommand("livestatus")]
void CmdNaive(BasePlayer player, string command, string[] args)
{
    timer.Every(1f, () =>
    {
        // runs for ever, for this player, even after they disconnect or lose the permission
        UpdatePlayer(player);
    });
}
```

This is unsafe in several ways. There is no permission check, so any player can start it. Every call creates another timer, so a player who types the command a thousand times (or has a key bound to it) starts a thousand timers, each sending messages every second: a denial of service created from a single chat command. The timers are never destroyed while the plugin stays loaded, not even when the players leave. They keep a reference to the `BasePlayer`, so the object cannot be cleaned up after the player leaves, and the callback runs on a player who is gone. An interface also stays on screen after its permission is gone, so a revoked player keeps seeing data they should no longer see.

**Safer version.** The complete example checks permission on the command and again on every update, limits how often the command works, uses one shared timer, stores only what it needs, and removes state on unload, disconnect and revoke. These are the same rules that apply to any plugin with a repeating task. Also do not put sensitive data (other players' positions, hidden values) into an interface text unless every viewer is allowed to see it, because the interface is delivered to the client and can be read there.

The CUI source also contains the hooks `CanUseUI` and `OnDestroyUI` that other plugins can use to intercept additions and removals. That means your interface is not private from other plugins on the server; keep secrets out of it.

## Performance considerations

- **One timer, not one per player.** One timer that loops over the viewers does the same job with far less overhead. Stop it when the list is empty.
- **Interval.** Two seconds suits a health display. Every update costs a destroy and an add message per viewer. Updating a number every frame would flood the connection. Choose the slowest interval that still feels right.
- **Skip unchanged values.** The `LastText` comparison avoids both messages when nothing changed. For numbers that change constantly, round them (as `RoundToInt` does) so the text changes less often.
- **Share work between viewers.** The player count is computed once per tick, not once per viewer.
- **Do not allocate in the loop.** The `finished` list is created only when needed.
- **Keep the main thread free.** The update runs on the main thread. For 200 viewers, 200 small messages every two seconds is acceptable; for 200 viewers with big interfaces it is not. Measure before enlarging the interface (see [L094](Academy-L094-Performance-and-memory-management)).

## Practice exercises

1. Change the update interval to 5 seconds and the text to include your health with one decimal place. Does the `LastText` check still help? Explain.
2. Add `OnPlayerRespawned` handling so that a dead player's box is shown again if it was open. Look up the hook in the hook reference first.
3. Add a `/livestatus_all` command for administrators (a second permission) that hides the box for every viewer. Which collection do you loop over, and what must you not do while looping?
4. Add a second line to the frame showing the time of the last update, built from `DateTime.UtcNow`. Which element must be updated and which must stay in the frame?
5. Write a test checklist (not code) for this plugin: ten things to try on a development server that cover unload, disconnect, revoke, two players and rapid commands.

## Exercise solutions

<details>
<summary>Solution 1</summary>

With one decimal place, health values change more often (any small change alters the text), so the check saves fewer messages. With whole numbers the text changes only when the visible number changes. Rounding is a trade-off between precision and traffic.

</details>


<details>
<summary>Solution 2</summary>

Add `void OnPlayerRespawned(BasePlayer player)` that looks up `player.UserIDString` in `viewers`. If found, call `CuiHelper.DestroyUi(player, FrameName)`, rebuild the frame (the same code as `Show`, without creating a second viewer), and set `LastText` to an empty string so the value is sent again. Test on a real client to see whether the old box survived death; this course did not check it.

</details>


<details>
<summary>Solution 3</summary>

Loop over a copy of the keys (`new List<string>(viewers.Keys)`) and call `Hide` for each viewer whose player is valid. You must not remove entries from `viewers` while enumerating `viewers` itself. After the loop the timer stops because the dictionary is empty.

</details>


<details>
<summary>Solution 4</summary>

Add a second label as a child of the frame with its own name, such as `LiveStatus_Time`, and update it in the same way as the value label. The frame stays unchanged. Alternatively, put both lines in one label to halve the messages.

</details>


<details>
<summary>Solution 5</summary>

For example: (1) show with two players; (2) hide with one; (3) reload while visible; (4) unload while visible; (5) disconnect while visible; (6) revoke while visible; (7) type the command ten times quickly; (8) show, die and respawn; (9) restart the server while players are connected; (10) show with no permission. For each, write the expected result before you try it.

</details>


## Knowledge check

**Question:** Why is a dictionary of open panels useful?

- It makes panels draw faster
- The server cannot see the client's screen, so it needs its own record of what to remove
- It stores the panel's colours
- Oxide requires it

<details>
<summary>Show the answer</summary>

**Answer:** The server cannot see the client's screen, so it needs its own record of what to remove

Cleanup on unload, disconnect and revoke needs a list of who has what open.

</details>


**Question:** What is wrong with calling `timer.Every(...)` inside a chat command handler?

- Chat commands cannot use timers
- Timers only work in `Init()`
- Each call creates another repeating timer that is never destroyed
- It runs only once

<details>
<summary>Show the answer</summary>

**Answer:** Each call creates another repeating timer that is never destroyed

Repeated commands multiply timers, which wastes CPU and messages and is easy to abuse.

</details>


**Question:** Why does `UpdateAll` collect ids in a list and remove them after the loop?

- To sort them
- Changing a dictionary while looping over it causes an error
- To save memory
- The timer requires it

<details>
<summary>Show the answer</summary>

**Answer:** Changing a dictionary while looping over it causes an error

The loop's enumerator becomes invalid if the dictionary is changed.

</details>


**Question:** Which events should remove a player from the tracking dictionary?

- Only plugin unload
- Only disconnect
- Unload, disconnect and loss of the permission, at least
- Only when the player dies

<details>
<summary>Show the answer</summary>

**Answer:** Unload, disconnect and loss of the permission, at least

Each is a point at which the interface should no longer be updated or shown.

</details>


## Further reading

- [RustCui.cs in Oxide.Rust](https://github.com/OxideMod/Oxide.Rust/blob/develop/src/RustCui.cs): `DestroyUi` overloads, the `CanUseUI` and `OnDestroyUI` hooks, and the `Add` parameters.
- [Oxide hooks index](https://docs.oxidemod.com/hooks/index): find `Unload`, `OnPlayerDisconnected` and `OnPlayerRespawned`.
- [Carbon CuiHelper.cs](https://github.com/CarbonCommunity/Carbon/tree/main/src/Carbon.Components/Carbon.Common/src/Oxide/CUI/CuiHelper.cs): Carbon's panel-tracking extras (Carbon only).
- [Oxide basic CUI guide](https://github.com/OxideMod/Oxide.Docs/tree/main/docs/guides/developers/basic-cui/basic-cui.md): the official examples of creating and destroying elements.


---

← [L077 Anchors, offsets and screen scaling](Academy-L077-Anchors-offsets-and-screen-scaling) | [L079 Complete interactive player menu](Academy-L079-Complete-interactive-player-menu) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
