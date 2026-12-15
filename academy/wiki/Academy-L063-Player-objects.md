[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L063 Player objects

| | |
| --- | --- |
| Module | 8 · Gameplay modifications |
| Level | Intermediate |
| Time | About 40 minutes |
| Framework | Oxide |

**What you will learn**

- Explain the difference between a BasePlayer object, a player id and a covalence IPlayer
- Find an online player by id or by part of a name without throwing errors
- Read basic state such as name, health, connection and sleeping state
- Store player ids instead of player objects and clean them up on disconnect
- Browse the members of a game type in your own IDE without redistributing game files

**Before you start**

- [L016 Classes, objects and inheritance](Academy-L016-Classes-objects-and-inheritance)
- [L028 First chat command](Academy-L028-First-chat-command)
- [L038 Player connections and disconnections](Academy-L038-Player-connections-and-disconnections)
- [L045 Permission registration](Academy-L045-Permission-registration)


## In plain English

Every person connected to your Rust server is represented inside the game by a **player object**. In the game's code that object is an instance of a **class** (a blueprint for a kind of thing) named `BasePlayer`. An **object** is one concrete thing made from that blueprint: if `BasePlayer` is the blueprint, then the character that "Alice" is controlling right now is one `BasePlayer` object, and Bob's character is another.

When a hook or a chat command runs, Oxide hands your plugin that object. A **hook** is a method with a special name that the server calls when something happens, such as a player connecting. A chat command handler receives the player who typed the command as its first parameter. Through that object you can read the player's name, health, position and inventory, and you can send them messages.

A player object has two properties that matter all the time:

- It has an **identity** that never changes: the Steam account number. The game stores it as a `ulong` (a very large whole number, written without a minus sign) named `userID`. The same number as text is `UserIDString`. Permission checks and data files use this text form.
- It has a **lifetime** that is short. The object can stop being usable when the player disconnects (the character may turn into a sleeping body or be removed) or when the server restarts. A plugin that keeps an old player object for later may then be holding something that is gone or no longer valid.

That second point is the main lesson: **keep the id, not the object, whenever you need to remember a player**. Look the object up again when you need it, and check that it still exists and is usable.

This lesson builds a small plugin, `PlayerInspector`, with two chat commands. `/whoami` shows the caller their own details. `/inspect <name or id>` lets an authorised moderator look up an online player. Along the way you learn the difference between "online", "connected" and "sleeping", how to match part of a name safely, and how to find out what a game type offers by browsing it in your editor.

This is the first lesson of the module on gameplay changes. Later lessons in the module use the same player objects to change health ([L064](Academy-L064-Health-hunger-and-hydration)), give items ([L065](Academy-L065-Item-creation-and-distribution)) and manage inventories ([L066](Academy-L066-Inventory-management)).

## Compatibility and framework notes

This lesson targets **Oxide** and uses the Oxide-style dialect (block-scoped `namespace Oxide.Plugins`, a class that inherits from `RustPlugin`). Carbon loads Oxide-style source plugins, so the example is expected to load there too, but that is source-reviewed only: nothing in this lesson was compiled or run. Where Carbon behaves differently the lesson says so.

- Folders: Oxide uses `oxide/plugins`; Carbon uses `carbon/plugins`.
- Permission commands: Oxide uses `oxide.grant`; Carbon uses `c.grant`.
- Hooks used: `OnPlayerConnected(BasePlayer player)` and `OnPlayerDisconnected(BasePlayer player, string reason)`, and `OnServerInitialized`. Their signatures come from the Oxide hook data. The Oxide hook documentation does not mark which hooks exist in Carbon, so Carbon parity for each hook is **unverified**; check Carbon's own hook reference before relying on it.
- Covalence: Oxide also fires a game-independent pair of hooks, `OnUserConnected(IPlayer)` and `OnUserDisconnected(IPlayer, string)`. `IPlayer` is the cross-game player type that works with string ids. This lesson uses the Rust-specific `BasePlayer` forms. Do not mix the two styles in one handler without a reason.

> **Unverified:** Game members such as `BasePlayer.activePlayerList`, `UserIDString`, `displayName`, `health`, `MaxHealth()`, `IsConnected`, `IsSleeping()`, `IsAlive()` and `ChatMessage(...)` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

> **Note:** Oxide's own source confirms `userID`, `displayName`, `health`, `MaxHealth()`, `IsConnected`, `IsAlive()`, `IsSpectating()`, `Kick(string)` and `BasePlayer.activePlayerList`. `UserIDString`, `IsSleeping()` and `ChatMessage(...)` are used here as standard, widely documented members. `ChatMessage` in particular does not appear in the Oxide source examined, which is one more reason to confirm it in your IDE.

## Step by step

### Part A: save and load the plugin

1. Create a file named exactly `PlayerInspector.cs`. The file name must equal the class name, including capital letters.
2. Copy the code from the "Complete example" section into it and save.
3. Copy the file into your server's plugin folder.

   On Windows (PowerShell), from the folder that holds the file, for an Oxide server:

   ```powershell
   Copy-Item .\PlayerInspector.cs "C:\rustserver\oxide\plugins\PlayerInspector.cs"
   ```

   On Ubuntu (bash), for an Oxide server:

   ```bash
   cp ./PlayerInspector.cs ~/rustserver/oxide/plugins/PlayerInspector.cs
   ```

   Replace the server path with your own. On a Carbon server use `carbon/plugins` instead of `oxide/plugins`.
4. Watch the server console. Oxide compiles the file when it appears and prints a line that names the plugin and its version. A compile error is printed with a line number instead.

### Part B: grant yourself the lookup permission

5. The moderator command `/inspect` is guarded by the permission `playerinspector.lookup`. A **permission** is a named switch that an administrator grants to a player or a group. Grant it to yourself by typing in the server console (or in the F1 console as an admin). Replace `76561198000000000` with your own SteamID64:

   ```text
   oxide.grant user 76561198000000000 playerinspector.lookup
   ```

   On Carbon use `c.grant user 76561198000000000 playerinspector.lookup`.

### Part C: try it

6. Join the server and type `/whoami` in chat. You should see your name, your id, your health and how long the plugin has seen you online.
7. Type `/inspect` followed by part of your own name, for example `/inspect wild`. Then try an id: `/inspect 76561198000000000`.
8. Reload after any change to the file with `oxide.reload PlayerInspector` (Carbon: `c.reload PlayerInspector`). A save of the file also triggers a reload automatically.

### Part D: look at the game type in your editor

9. If your editor is set up as in [L023](Academy-L023-Assemblies-and-project-references), open `PlayerInspector.cs`, type `player.` inside a command handler and read the list your editor offers. This list comes from your own copy of the server's assemblies. Choose a member and use your editor's "Go to definition" command; editors that include a decompiler will show a reconstruction of the source. Do not copy those assemblies or the decompiled code into a repository or share them (see the Security section).

## Complete example

**PlayerInspector.cs** (complete file)

```csharp
using System;
using System.Collections.Generic;
using System.Text;

namespace Oxide.Plugins
{
    [Info("Player Inspector", "WildCat Studio", "1.0.0")]
    [Description("Teaches BasePlayer: safe player lookup and reading basic state.")]
    public class PlayerInspector : RustPlugin
    {
        private const string PermLookup = "playerinspector.lookup";
        private const int MaxResults = 5;

        // We remember ids (ulong), never BasePlayer objects.
        private readonly Dictionary<ulong, DateTime> sessionStart = new Dictionary<ulong, DateTime>();

        private void Init()
        {
            permission.RegisterPermission(PermLookup, this);
        }

        private void OnServerInitialized()
        {
            // After a plugin reload, players are already online.
            foreach (BasePlayer online in BasePlayer.activePlayerList)
            {
                if (online != null)
                {
                    sessionStart[online.userID] = DateTime.UtcNow;
                }
            }
        }

        private void OnPlayerConnected(BasePlayer player)
        {
            if (player == null) return;
            sessionStart[player.userID] = DateTime.UtcNow;
        }

        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            if (player == null) return;
            sessionStart.Remove(player.userID);
        }

        private void Unload()
        {
            sessionStart.Clear();
        }

        [ChatCommand("whoami")]
        private void CmdWhoAmI(BasePlayer player, string command, string[] args)
        {
            if (player == null) return;
            player.ChatMessage(Describe(player, false));
        }

        [ChatCommand("inspect")]
        private void CmdInspect(BasePlayer player, string command, string[] args)
        {
            if (player == null) return;

            if (!permission.UserHasPermission(player.UserIDString, PermLookup))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            if (args == null || args.Length == 0)
            {
                player.ChatMessage("Usage: /inspect <part of a name, or a SteamID64>");
                return;
            }

            // Everything after the command is one search text, so names with spaces work.
            string search = string.Join(" ", args).Trim();
            if (search.Length < 2 || search.Length > 64)
            {
                player.ChatMessage("Type between 2 and 64 characters to search for.");
                return;
            }

            List<BasePlayer> matches = FindOnline(search);

            if (matches.Count == 0)
            {
                player.ChatMessage("No online player matches that text.");
                return;
            }

            if (matches.Count > 1)
            {
                var names = new StringBuilder();
                foreach (BasePlayer match in matches)
                {
                    if (names.Length > 0) names.Append(", ");
                    names.Append(match.displayName);
                }
                player.ChatMessage("More than one match (showing up to " + MaxResults + "): " + names + ". Be more specific.");
                return;
            }

            BasePlayer target = matches[0];
            Puts(player.displayName + " (" + player.UserIDString + ") inspected " + target.UserIDString);
            player.ChatMessage(Describe(target, true));
        }

        // Returns up to MaxResults online players. An exact id match wins immediately.
        private List<BasePlayer> FindOnline(string search)
        {
            var found = new List<BasePlayer>();

            foreach (BasePlayer candidate in BasePlayer.activePlayerList)
            {
                if (candidate == null) continue;

                if (candidate.UserIDString == search)
                {
                    found.Clear();
                    found.Add(candidate);
                    return found;
                }

                string name = candidate.displayName;
                if (name != null && name.IndexOf(search, StringComparison.OrdinalIgnoreCase) >= 0)
                {
                    found.Add(candidate);
                    if (found.Count >= MaxResults) break;
                }
            }

            return found;
        }

        private string Describe(BasePlayer target, bool forModerator)
        {
            var text = new StringBuilder();
            text.Append("Name: ").Append(target.displayName);
            text.Append("\nId: ").Append(target.UserIDString);
            text.Append("\nHealth: ").Append(target.health.ToString("0")).Append(" / ").Append(target.MaxHealth().ToString("0"));
            text.Append("\nAlive: ").Append(target.IsAlive());
            text.Append("\nConnected: ").Append(target.IsConnected);
            text.Append("\nSleeping: ").Append(target.IsSleeping());

            DateTime started;
            if (sessionStart.TryGetValue(target.userID, out started))
            {
                int minutes = (int)(DateTime.UtcNow - started).TotalMinutes;
                text.Append("\nSeen online for: ").Append(minutes).Append(" minute(s)");
            }

            if (forModerator)
            {
                text.Append("\n(Moderator view: no IP address is shown on purpose.)");
            }

            return text.ToString();
        }
    }
}
```

## How the code works

### The usings and the namespace

The three `using` lines at the top let the file write `Dictionary`, `DateTime` and `StringBuilder` without their long names. Everything else sits inside the block `namespace Oxide.Plugins { ... }`, which is where Oxide expects plugin classes. The class declaration `public class PlayerInspector : RustPlugin` is on one line and the class has no constructor, as the loader requires. `[Info(...)]` gives the plugin its title, author and version, and `[Description(...)]` is optional text.

### The remembered ids

`sessionStart` is a **dictionary**: a collection that stores pairs, here an id (`ulong`) and the time that player was first seen online (`DateTime`). We key the dictionary with `ulong` ids on purpose. The values are plain data. Nothing in it keeps a `BasePlayer` alive, so there is nothing to go stale. The word `readonly` means the field always refers to the same dictionary object; the contents can still change.

### Lifecycle hooks

`Init()` registers the permission. The name starts with the lower-case plugin name and a dot (`playerinspector.`), which Oxide expects.

`OnServerInitialized()` walks `BasePlayer.activePlayerList`, the game's list of players who are connected right now. We do this because plugins are reloaded while the server keeps running. Those players connected before our plugin existed, so `OnPlayerConnected` will not fire for them. Without this loop, the "seen online" time would be missing for everyone who was already on the server when you saved the file.

`OnPlayerConnected` and `OnPlayerDisconnected` add and remove entries. The disconnect hook receives the player object and a reason text. We only need `player.userID`. The first line of each hook checks `player == null` and returns early, which is cheap protection against a missing object.

`Unload()` clears the dictionary when the plugin is removed. Oxide calls it, and clearing makes sure nothing is kept by accident.

### `/whoami`

The command attribute `[ChatCommand("whoami")]` registers the method below it as the handler for `/whoami`. A chat command handler receives the player who typed it, the command word, and the rest of the words as a list of strings called `args`. `Describe` builds the text, and `player.ChatMessage(...)` sends it to that one player.

### `/inspect`

This handler runs the checks in a fixed order: who is asking, whether they have permission, whether they gave an argument, whether the argument has a sensible length, and only then the lookup. Putting the cheap checks first means the expensive part (looking through all players) runs only for allowed, well-formed requests.

`string.Join(" ", args)` joins the words back into one search text so `/inspect Dr Rust` works when the player is called "Dr Rust". The length limit of 2 to 64 characters prevents a one-letter search that matches half the server and a very long text that does nothing useful. In the code that lists several matches, `var names = new StringBuilder();` uses `var`, which tells the compiler to work out the variable's type from the right-hand side (here `StringBuilder`, a tool for joining text piece by piece).

### `FindOnline`

The method loops over the online players. An exact match of `UserIDString` wins at once and returns a list with a single player. Otherwise a name is a match when it **contains** the search text, ignoring capital letters (`StringComparison.OrdinalIgnoreCase`). The loop stops after `MaxResults` matches so a short search cannot build a long list. The `candidate == null` check handles a list entry that is gone.

### `Describe`

`Describe` reads `displayName`, `UserIDString`, `health`, `MaxHealth()`, `IsAlive()`, `IsConnected` and `IsSleeping()`. A **property** (like `health`) is read without brackets; a **method** (like `MaxHealth()`) is called with brackets. The format text `"0"` rounds a decimal number to a whole number for display. `StringBuilder` joins the pieces efficiently; the `\n` characters start new lines in chat.

The method never prints an IP address. Even for moderators the plugin shows only what the command needs.

## Expected behavior

If the plugin loads, you should see a line in the server console that names the plugin and its version (the exact wording is Oxide's). If you see a compile error, read the line number and compare with the "Common mistakes" section.

In game, `/whoami` is expected to answer with five or six lines: your name, id, health as `x / y`, alive, connected, sleeping and, once the plugin has seen you connect, a number of minutes online. Connected and alive are expected to read `True` and sleeping `False` for a player who is playing.

`/inspect` without permission is expected to answer "You do not have permission". With permission and no argument it prints the usage line. With a unique match it prints the same block as `/whoami` plus the moderator note. If two players have "ra" in their names, a search for `ra` is expected to list both and ask you to be more specific. The server console is expected to log one line each time `/inspect` finds a single player.

## Common mistakes

| Mistake | Symptom | Fix |
| --- | --- | --- |
| File named `playerinspector.cs` or `Player Inspector.cs` | The plugin does not load or the loader reports that the class cannot be found | Name the file `PlayerInspector.cs`, exactly the class name |
| Class declaration split over two lines | Plugin is ignored or fails to load | Keep `public class PlayerInspector : RustPlugin` on one line |
| Storing `BasePlayer` objects in a dictionary or list for later | Errors about a null reference, or messages sent to a player who left | Store `ulong` ids and look the player up again |
| Forgetting to grant the permission | `/inspect` always says you lack permission | `oxide.grant user <id> playerinspector.lookup` (Carbon: `c.grant`) |
| Comparing a name with `==` | `/inspect wild` finds nobody because the real name is `WildCat` | Use `IndexOf(..., StringComparison.OrdinalIgnoreCase)` |
| Using `userID` where text is needed | Compile error "cannot convert ulong to string", or permission checks that never match | Use `UserIDString` for permissions and `userID` for dictionary keys |
| Forgetting that a reload skips `OnPlayerConnected` | Data missing for players already online | Fill your data in `OnServerInitialized` as well |

## Troubleshooting

- **Nothing happens when I type `/whoami`.** Check that the plugin shows as loaded (`oxide.plugins` lists loaded plugins on Oxide) and that you typed the slash. Chat commands start with `/`.
- **Compile error naming a member such as `IsSleeping`.** Game members can change between Rust updates. Open your editor's member list for `BasePlayer`, find the current name, and adjust. This is exactly what the Unverified callout above warns about.
- **`/inspect` says "More than one match" for my exact name.** Use the id instead; the exact id match returns one player immediately.
- **Minutes online is missing.** The player connected while the plugin was not loaded and a reload happened before `OnServerInitialized` filled the dictionary. Reconnect, or check that `OnServerInitialized` is spelled exactly.
- **The player list is empty during startup.** `activePlayerList` only contains connected players. A server that has only recently booted has none until someone joins.

## Security considerations

### The naive version

A first attempt at `/inspect` often looks like this:

*Fragment, not a complete file:*

```csharp
// UNSAFE: do not use.
[ChatCommand("inspect")]
private void CmdInspect(BasePlayer player, string command, string[] args)
{
    BasePlayer target = BasePlayer.Find(args[0]);
    player.ChatMessage(target.displayName + " " + target.net.connection.ipaddress);
}
```

This is unsafe for four reasons. It has **no permission check**, so every player can look up every other player. It reads `args[0]` without checking that an argument exists, so an empty `/inspect` throws an error. It never checks that `target` was found, so a mistyped name throws a null reference error. And it prints an IP address, which is private information about another person. (The member names in this fragment are illustrative of the mistake and are not confirmed; the point is the missing checks.)

### The safer version

The example in this lesson fixes each point: it checks the permission first, checks `args`, limits the search text, tolerates a missing match, refuses to act when the match is ambiguous, shows no IP address, and writes a console line so staff can see who inspected whom.

Other points worth keeping:

- **Player names are untrusted text.** A player chooses their own name. It can be long, contain tags or contain text that looks like instructions. Treat it as data: never use it to build a command, a file name or a path. Oxide's own client-authentication handler strips `<...>` tags from the name, but do not rely on that alone when you write names into a file or another system.
- **Never act on a name alone.** Names are not unique. For anything destructive, require the id or make the staff member confirm the single match.
- **Do not publish or copy game files.** To browse game types you reference the assemblies from your own server install. Never commit them to a repository, attach them to a support request or share them: Facepunch's guidelines let you distribute your own mod but not the underlying game files. Read the guidelines yourself; this is not legal advice.
- **Log moderator lookups.** A lookup tool is a privacy-sensitive tool. A short console line is a cheap record.

## Performance considerations

- `FindOnline` loops over every online player each time it runs. On a server with a few hundred players that is a few hundred cheap comparisons, which is fine for a command typed by a human. It would not be fine inside a hook that runs many times per second. Do not call a lookup from `OnPlayerTick`, `OnPlayerInput` or other very hot hooks.
- Stop the loop early. The example stops after `MaxResults` matches.
- Hooks run on the main thread of the server. Slow code in `OnPlayerConnected` delays everyone. Keep these handlers tiny.
- Do not build long lists of player objects "for later". Keep ids in a dictionary and clear them on disconnect and in `Unload`, so memory does not grow forever.
- Copy before you change. If you ever kick or remove players while looping, first copy the list (for example `new List<BasePlayer>(BasePlayer.activePlayerList)`) and loop over the copy, because changing a collection while looping over it throws an error. This is general C# behaviour; the game's list type was not examined here.

## Practice exercises

1. Add a third line to `/whoami` that shows whether the caller currently has the `playerinspector.lookup` permission.
2. Change `FindOnline` so that a search beginning with `id:` is treated as an id only (for example `/inspect id:76561198000000000`) and never as part of a name.
3. Add a command `/online` that tells any player how many players are connected, using `BasePlayer.activePlayerList`. Do not list names. Decide whether it needs a permission and write one sentence defending your answer.
4. Add a second dictionary that remembers the last time each player used `/inspect`, and refuse a second use within five seconds. Remove entries on disconnect.
5. In your own IDE, open the member list of `BasePlayer` and find two members that are not used in this lesson. Write down their names, their type and one sentence on what you think they do. Mark both as "unverified until tested".

## Exercise solutions

<details>
<summary>Solution 1</summary>

Add one line in `Describe` for the self view (when `forModerator` is false):

*Fragment, not a complete file:*

```csharp
if (!forModerator)
{
    bool canLookup = permission.UserHasPermission(target.UserIDString, PermLookup);
    text.Append("\nCan inspect others: ").Append(canLookup);
}
```

The permission check takes the id as text, which is why `UserIDString` is used.

</details>


<details>
<summary>Solution 2</summary>

At the start of `FindOnline`, test for the prefix and strip it:

*Fragment, not a complete file:*

```csharp
bool idOnly = search.StartsWith("id:", StringComparison.OrdinalIgnoreCase);
if (idOnly) search = search.Substring(3).Trim();
```

Then, inside the loop, skip the name test when `idOnly` is true. The principle: a command that accepts either an id or a name should let the caller say which one they mean.

</details>


<details>
<summary>Solution 3</summary>

The handler needs no permission to count players, because the number reveals nothing private:

*Fragment, not a complete file:*

```csharp
[ChatCommand("online")]
private void CmdOnline(BasePlayer player, string command, string[] args)
{
    if (player == null) return;
    player.ChatMessage("Players online: " + BasePlayer.activePlayerList.Count);
}
```

That `Count` exists on the list type is an assumption; confirm it in your IDE. Many servers show the same number publicly in the server browser, which is the reason a permission is not needed here. A name list is different and may reveal who is online to people who should not know.

</details>


<details>
<summary>Solution 4</summary>

Declare `private readonly Dictionary<ulong, DateTime> lastInspect = new Dictionary<ulong, DateTime>();`. In `CmdInspect`, after the permission check, read the entry with `TryGetValue`; if `DateTime.UtcNow - last` is under five seconds, send a message and return. Otherwise store `DateTime.UtcNow`. Add `lastInspect.Remove(player.userID);` to `OnPlayerDisconnected` and `lastInspect.Clear();` to `Unload`. The cooldown prevents a moderator tool from being used to scan the whole server quickly.

</details>


<details>
<summary>Solution 5</summary>

There is no single right answer. A good answer names the member exactly as the editor shows it, copies its type, and says "unverified until tested" because you have not run it. Do not paste decompiled code into notes you share; write the name and your own words.

</details>


## Knowledge check

**Question:** Why does `PlayerInspector` store `ulong` ids in its dictionary and not `BasePlayer` objects?

- Because `BasePlayer` objects cannot be stored in C# collections
- Because a player object can be gone after a disconnect, while the id stays valid
- Because ids are faster to type
- Because Oxide forbids storing objects

<details>
<summary>Show the answer</summary>

**Answer:** Because a player object can be gone after a disconnect, while the id stays valid

The object has a short lifetime and may be stale. The id is a stable identity from which you can look the player up again.

</details>


**Question:** After you save a plugin file while players are online, which hook announces those players to your plugin?

- `OnPlayerConnected`, once for each of them
- None is needed
- None; the plugin must read `BasePlayer.activePlayerList` itself, for example in `OnServerInitialized`
- `OnPlayerDisconnected`

<details>
<summary>Show the answer</summary>

**Answer:** None; the plugin must read `BasePlayer.activePlayerList` itself, for example in `OnServerInitialized`

A reload does not make players reconnect, so the connection hook does not fire for them.

</details>


**Question:** Which property gives the id as text for permission checks?

- `userID`
- `UserIDString`
- `displayName`
- `health`

<details>
<summary>Show the answer</summary>

**Answer:** `UserIDString`

`permission.UserHasPermission` takes the id as a string. `userID` is the same number as a `ulong`.

</details>


**Question:** Why is name matching with `==` a poor way to find a player?

- It is slower than `IndexOf`
- It throws an error
- Names differ in capitalisation and only part of the name is usually typed, and names are not unique
- It only works for admins

<details>
<summary>Show the answer</summary>

**Answer:** Names differ in capitalisation and only part of the name is usually typed, and names are not unique

Search with a case-insensitive "contains" and handle zero or several matches explicitly.

</details>


## Further reading

- [Oxide hook index](https://docs.oxidemod.com/hooks/index): where to look up `OnPlayerConnected`, `OnPlayerDisconnected` and every other hook.
- [Facepunch wiki: Hooks](https://wiki.facepunch.com/rust/Hooks): the game developer's own short introduction to hooks.
- [Oxide development environment guide](https://docs.oxidemod.com/guides/developers/development-environment): how to reference the server's assemblies so your IDE can show `BasePlayer` members.
- [Oxide forum thread "Reference for BasePlayer"](https://oxidemod.org/threads/reference-for-baseplayer.7800/): community explanation that Oxide documents its own API and that game types are read from the game's assemblies.
- [Oxide plugin best practices](https://docs.oxidemod.com/guides/developers/best-practices): validate input and protect data.


---

← [L062 Localization](Academy-L062-Localization) | [L064 Health, hunger and hydration](Academy-L064-Health-hunger-and-hydration) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
