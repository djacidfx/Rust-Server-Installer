[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L030 Individual player messages

| | |
| --- | --- |
| Module | 4 · Your first plugins |
| Level | Beginner |
| Time | About 30 minutes |
| Framework | Oxide |

**What you will learn**

- Send a message to a single player with ChatMessage
- Put message building into one helper method so the style stays consistent
- Find an online player by part of a name using BasePlayer.activePlayerList
- Add a simple per-player delay and clean it up when the player leaves

**Before you start**

- [L028 First chat command](Academy-L028-First-chat-command)
- [L029 Console logging](Academy-L029-Console-logging)
- [L013 Arrays, lists and collections](Academy-L013-Arrays-lists-and-collections)
- [L014 Dictionaries](Academy-L014-Dictionaries)


## In plain English

So far a plugin has answered the player who typed a command. A plugin can also speak to one player on purpose: a private note, a status report, a warning. In Oxide plugins the usual call is `player.ChatMessage("text")`. It puts one line into the chat window of that one player and nobody else sees it.

There are two skills here. The first is **message style**: if every message in your plugin starts with the same coloured prefix, players learn that these lines come from the plugin, and you change the look in one place. The second is **finding the right player**: a command such as `/poke Sam` has to turn the typed word `Sam` into the actual connected player. The server keeps a list of everyone currently online, called `BasePlayer.activePlayerList`, and we search it.

The moment one player can send a message to another, we also meet a social problem: one player can annoy another. A good plugin gives the receiver some protection. Here the protection is a short waiting time between pokes.

## Compatibility and framework notes

This lesson targets **Oxide-style plugins** (`RustPlugin`), expected to load on **Carbon** as well.

What the sources confirm: Oxide's own Rust player library sends a message by running the client console command `chat.add` through `player.SendConsoleCommand` after calling a hook named `OnMessagePlayer`. The sources show no `ChatMessage` call in that file, so whether `BasePlayer.ChatMessage` exists in the game assembly is **not confirmed by the sources used for this course**. The course treats `player.ChatMessage(...)` as a standard, widely used call, but you must confirm it in your IDE (see the callout below). If it were missing in some build, the fall-back is the Oxide player library, which sends through the console command above.

`BasePlayer.activePlayerList` is confirmed by Oxide's source (its Rust player library exposes it as the list of connected players). `displayName`, `health` and `UserIDString` are used in Oxide's own source.

On Carbon the same calls and list exist; its docs show `BasePlayer` in the same command shape.

> **Unverified:** Game members such as `BasePlayer`, `player.ChatMessage(...)`, `player.displayName`, `player.health`, `player.userID`, `player.IsConnected` and `BasePlayer.activePlayerList` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

> **Unverified:** Chat accepts rich text tags such as `<color=#ff8800>text</color>`. The sources confirm only that language files may use Rust text tags like `<color>`. How chat renders other tags is the game's behaviour and is not covered by the sources.

## Step by step

### 1. Plan the commands

We make two commands: `/status` tells you your own health and the number of players online, and `/poke name` sends a short private message to another player.

### 2. Create the file

Create `PlayerMessages.cs`. The class name will be `PlayerMessages`.

### 3. Copy the complete example

Type it in from the next section. Pay attention to the helper method called `Send`, which every message goes through.

### 4. Copy to the plugins folder

Windows (PowerShell):

```powershell
Copy-Item .\PlayerMessages.cs "C:\RustServer\oxide\plugins\PlayerMessages.cs"
```

Ubuntu (bash):

```bash
cp ./PlayerMessages.cs /home/rust/server/oxide/plugins/PlayerMessages.cs
```

Carbon uses `carbon/plugins`.

### 5. Test with two players

Join with two accounts or ask a friend. Type `/status` and check the text. Then type `/poke` followed by the first letters of the other player's name. The other player should see the message; you should see a confirmation.

### 6. Test the unhappy paths

Type `/poke` with no name, `/poke zzzz` (nobody matches), `/poke` with your own name, and `/poke` twice in a row. Each should answer with a clear, polite sentence.

## Complete example

**PlayerMessages.cs** (complete file)

```csharp
using System;
using System.Collections.Generic;
using UnityEngine;

namespace Oxide.Plugins
{
    [Info("Player Messages", "YourName", "1.0.0")]
    [Description("Sends private messages to one player: /status and /poke.")]
    public class PlayerMessages : RustPlugin
    {
        // Every message starts with this coloured label.
        private const string Prefix = "<color=#ffaa00>[Info]</color> ";

        // Seconds a player must wait between pokes.
        private const float PokeDelaySeconds = 30f;

        // The longest part of a name we will search for.
        private const int MaxSearchLength = 32;

        // When each player last poked somebody (player id -> time in seconds).
        private readonly Dictionary<ulong, float> lastPoke = new Dictionary<ulong, float>();

        // All messages to one player go through this method.
        private void Send(BasePlayer player, string message)
        {
            if (player == null || !player.IsConnected)
            {
                return;
            }

            player.ChatMessage(Prefix + message);
        }

        [ChatCommand("status")]
        private void StatusCommand(BasePlayer player, string command, string[] args)
        {
            int health = (int)player.health;
            Send(player, "Your health is " + health + ".");
        }

        [ChatCommand("poke")]
        private void PokeCommand(BasePlayer player, string command, string[] args)
        {
            if (args.Length == 0)
            {
                Send(player, "Type /poke and part of a player name.");
                return;
            }

            // Wait time check.
            float now = Time.realtimeSinceStartup;
            float last;
            if (lastPoke.TryGetValue(player.userID, out last) && now - last < PokeDelaySeconds)
            {
                Send(player, "Please wait a little before poking again.");
                return;
            }

            string search = args[0];
            if (search.Length > MaxSearchLength)
            {
                search = search.Substring(0, MaxSearchLength);
            }

            BasePlayer target = FindPlayer(search);
            if (target == null)
            {
                Send(player, "No online player matches that name.");
                return;
            }

            if (target == player)
            {
                Send(player, "You cannot poke yourself.");
                return;
            }

            lastPoke[player.userID] = now;

            Send(target, player.displayName + " poked you.");
            Send(player, "You poked " + target.displayName + ".");
        }

        // Finds the first online player whose name contains the text, ignoring capitals.
        private BasePlayer FindPlayer(string part)
        {
            foreach (BasePlayer candidate in BasePlayer.activePlayerList)
            {
                if (candidate.displayName.IndexOf(part, StringComparison.OrdinalIgnoreCase) >= 0)
                {
                    return candidate;
                }
            }

            return null;
        }

        // Forget the player when they leave, so the dictionary does not grow forever.
        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            lastPoke.Remove(player.userID);
        }
    }
}
```

## How the code works

The three `using` lines import ready-made code: `System` for `StringComparison`, `System.Collections.Generic` for `Dictionary`, and `UnityEngine` for `Time`, the game engine's clock.

`private const string Prefix = ...` holds the label. The `<color=#ffaa00>` and `</color>` parts are rich text tags: colour the text between them orange. Putting the prefix in one constant gives every message the same look.

`PokeDelaySeconds = 30f` is a number with a decimal part (`float`); the `f` marks it as such. `MaxSearchLength` is a whole number limit.

`Dictionary<ulong, float> lastPoke` is a **dictionary**, a collection that looks up a value by a key. Here the key is the player's id (`ulong` is a large whole number type, and `player.userID` is the id as a number) and the value is the time of their last poke. `readonly` means the field can never point to a different dictionary. `new Dictionary<ulong, float>()` creates it empty.

`Send(BasePlayer player, string message)` is our one place for sending. It first checks that the player exists and is connected: `player == null` is `true` when there is no player at all, `||` means "or", and `!player.IsConnected` means "not connected". Both checks return early with `return;`. Only then does it call `player.ChatMessage(Prefix + message)`.

`StatusCommand` reads `player.health`, a decimal number, and converts it to a whole number with `(int)`, which drops the decimals. It sends the sentence through `Send`.

`PokeCommand` runs several guards, each of which leaves early:

1. `args.Length == 0` handles a missing name.
2. `Time.realtimeSinceStartup` gives seconds since the server started. `lastPoke.TryGetValue(player.userID, out last)` asks the dictionary if we have a time for this player; it returns `true` and fills `last` if so. `&&` means "and": the wait applies only if there is a stored time and less than 30 seconds have passed.
3. The search text is cut to at most 32 characters with `Substring(0, MaxSearchLength)`, which takes the first 32 characters.
4. `FindPlayer(search)` returns the player or `null` (no value). We stop if there is none.
5. `target == player` stops people poking themselves.

Only after all checks pass do we record the time with `lastPoke[player.userID] = now;` and send both messages. Notice that the receiver sees the sender's `displayName`. That name was chosen by the sender and could contain formatting tags; a stricter plugin would clean it with a method like `CleanName` from [lesson L028](Academy-L028-First-chat-command) before sending it on.

`FindPlayer` loops over `BasePlayer.activePlayerList` with `foreach`. `IndexOf(part, StringComparison.OrdinalIgnoreCase)` finds where `part` appears inside the name, ignoring capitals, and returns -1 if it is absent, so `>= 0` means "found". The first match wins. If two players have similar names, the first one in the list is chosen.

`OnPlayerDisconnected(BasePlayer player, string reason)` is a hook called when a player leaves. We remove that player's entry so the dictionary holds only people who are online.

## Expected behavior

If the plugin loads you should see its load line and no errors. In game, `/status` should send you a line such as `[Info] Your health is 100.` with the label in orange. `/poke Sam` should show `You poked Sam.` to you and `Alex poked you.` to Sam, as separate private lines. A second `/poke` within 30 seconds should be refused. `/poke` alone should show the usage line, `/poke zzzz` the no-match line, and your own name the self-poke line. When a player leaves, the plugin should simply carry on; there is no visible effect.

## Common mistakes

- **Sending to a player who has gone.** A stored `BasePlayer` can refer to someone who disconnected. Check `null` and `IsConnected` before every send, as `Send` does.
- **Searching with an empty or huge text.** An empty search matches the first player in the list, which would poke a random person. Check `args.Length`, and cut the length.
- **Using the display name as an identity.** Names are not unique and can change. The wait times are stored by `userID`, which does not change.
- **Forgetting `using UnityEngine;`.** `Time` is then unknown. Likewise `using System;` for `StringComparison`.
- **Never removing dictionary entries.** The dictionary then grows for as long as the plugin is loaded. Remove on disconnect.
- **Building the prefix in many places.** Each message gets a slightly different style. Use one helper.
- **Comparing `float` times with `==`.** Compare with `<` and `>`, as the example does.

## Troubleshooting

**The orange prefix shows as plain text like `<color=...>`.** The tag was not understood by chat, or the text was sent through a path that escapes tags. Check you used `ChatMessage`; try without the colour to confirm the rest works.

**`/poke` pokes the wrong person.** The search matches part of a name, so `a` matches almost everyone. Type more letters.

**The other player sees nothing.** Check that they are connected and that the plugin loaded without errors. Ask them to scroll up in chat; a busy chat may hide a line.

**A compile error about `Time` being ambiguous.** Another using line may bring a second `Time` into scope. Write `UnityEngine.Time.realtimeSinceStartup` in full.

**An error about `ChatMessage` not found.** Your game build may have changed. Confirm the members in your IDE. The sources used for this course show that Oxide itself sends chat with the console command `chat.add`, which is the fall-back approach.

## Security considerations

A command that lets one player put text in front of another player is a tool for abuse. Naive version:

*Fragment, not a complete file:*

```csharp
[ChatCommand("msg")]
private void MsgCommand(BasePlayer player, string command, string[] args)
{
    BasePlayer target = FindPlayer(args[0]);
    target.ChatMessage(string.Join(" ", args));
}
```

**Why it is unsafe.** `args[0]` crashes when no argument is given; `target` can be `null` when nobody matches, which crashes again. The text is unlimited, so a player can flood someone's chat. There is no waiting time, so it can be repeated hundreds of times. The text is delivered unchanged, including formatting tags, so a player can make a line that looks as if the server sent it. And there is no permission, so brand-new accounts can send it to staff.

**Safer version** (what the example does): check the argument count; check for `null`; limit lengths; apply a waiting time per sender; label every message with who sent it (`player.displayName + " poked you."`, with the caveat above about names); and send fixed text rather than free text. If you do want free text between players, strip angle brackets as in [lesson L028](Academy-L028-First-chat-command), cap its length, and require a permission ([lesson L045](Academy-L045-Permission-registration)).

> **Security:** When text from one player is shown to another, always label the sender in your own words, limit its length and rate, and never pass tags through.

## Performance considerations

Sending one chat message is a small network operation. The cost to watch is the loop in `FindPlayer`: it walks the whole online list. With a few hundred players that is still tiny, but do not run it every tick or for every hit. Run it only when a player types the command, as here.

The dictionary holds one small entry per player who poked, and `OnPlayerDisconnected` removes it. The trade-off is that a player who leaves and rejoins also loses the wait time; a plugin that needs a strict limit would keep the time until it expires. Without that cleanup the data would keep growing on a server with many visitors. The hook itself runs once per disconnect, which is cheap.

Avoid building the same prefix text again and again: a constant is created once. When you build long sentences from many pieces inside a loop, use a `StringBuilder`.

## Practice exercises

1. Change the prefix colour and the label text, reload and confirm every message follows.
2. Make `/status` also show the player's display name.
3. Add a command `/whoami` that tells the player their own display name and whether they are connected.
4. Change the poke wait time to be a constant of 10 seconds and test that the refusal appears and disappears.
5. Make `/poke` list the names of all matches (up to three) when more than one player matches, instead of choosing the first, and ask the player to type more letters.

## Exercise solutions

<details>
<summary>Solution 1</summary>

Edit only the `Prefix` constant, for example `"<color=#44cc44>[Server]</color> "`. Because every message goes through `Send`, the whole plugin changes with one edit.

</details>


<details>
<summary>Solution 2</summary>

Change the message to `"Hello " + player.displayName + ", your health is " + health + "."`. The name is the game's own value for this player, not text typed into your command, and the reply goes only to that player, so it is acceptable here. Display names are still chosen by players and may contain formatting tags, so clean a name before you show it to other people.

</details>


<details>
<summary>Solution 3</summary>

Add a command method with the usual three parameters and call `Send(player, "You are " + player.displayName + ". Connected: " + player.IsConnected + ".");`. `IsConnected` is a `bool`, so it prints as `True`.

</details>


<details>
<summary>Solution 4</summary>

Set `private const float PokeDelaySeconds = 10f;`. Poke, then poke again at once: the refusal should appear. Wait 10 seconds and poke again: it should work.

</details>


<details>
<summary>Solution 5</summary>

Write a second loop in a new method `FindMatches(string part)` that returns a `List<BasePlayer>` and stops after three matches. In `PokeCommand`, if the list has more than one item, join their `displayName` values with `string.Join(", ", names)` into the message `"Several players match: ... Type more letters."` and return before recording the time.

</details>


## Knowledge check

**Question:** Which call sends a chat line to one player in this course's examples?

- Puts(text)
- player.ChatMessage(text)
- PrintWarning(text)
- Server.Broadcast(text)

<details>
<summary>Show the answer</summary>

**Answer:** player.ChatMessage(text)

ChatMessage is called on a BasePlayer and reaches only that player. Puts writes to the server console.

</details>


**Question:** Why does the Send helper check player == null and IsConnected?

- To make the message colourful
- Because a stored player may have disconnected, and sending to nobody causes errors
- To count messages
- Because ChatMessage needs a permission

<details>
<summary>Show the answer</summary>

**Answer:** Because a stored player may have disconnected, and sending to nobody causes errors

References to players can outlive their connection, so check before use.

</details>


**Question:** Why is the wait time stored by userID and not by displayName?

- userID is shorter
- Names are not unique and can change, the id does not
- displayName cannot be a dictionary key
- Rust forbids using names

<details>
<summary>Show the answer</summary>

**Answer:** Names are not unique and can change, the id does not

An identity key must be stable and unique.

</details>


**Question:** What does OnPlayerDisconnected remove in this plugin, and why?

- The plugin itself, to stop it
- Every player's message
- The leaving player's wait-time entry, so the dictionary does not grow forever
- The chat prefix

<details>
<summary>Show the answer</summary>

**Answer:** The leaving player's wait-time entry, so the dictionary does not grow forever

Cleaning per-player data on leave keeps memory use bounded.

</details>


## Further reading

- [Oxide: your first plugin](https://docs.oxidemod.com/guides/developers/my-first-plugin) - shows chat output and a player hook in a small plugin.
- [Oxide hook: OnPlayerConnected](https://docs.oxidemod.com/hooks/player/OnPlayerConnected) - the matching hook for players arriving, used again in lesson L032.
- [Oxide.Rust player library source](https://raw.githubusercontent.com/OxideMod/Oxide.Rust/develop/src/Libraries/Player.cs) - how Oxide itself sends a chat line and exposes the online list.
- [Oxide plugin guidelines](https://docs.oxidemod.com/guides/developers/plugin-guidelines) - input validation and minimising output.
- [Oxide localization](https://docs.oxidemod.com/guides/owners/localization) - where player-facing text can be moved so owners translate it, and the note about Rust text tags.


---

← [L029 Console logging](Academy-L029-Console-logging) | [L031 Server broadcasts](Academy-L031-Server-broadcasts) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
