[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L031 Server broadcasts

| | |
| --- | --- |
| Module | 4 · Your first plugins |
| Level | Beginner |
| Time | About 25 minutes |
| Framework | Oxide |

**What you will learn**

- Explain the difference between a private message and a broadcast
- Write a Broadcast helper that sends a line to every connected player
- Protect a broadcast command with a permission, a length limit and a minimum delay
- State which broadcast methods are confirmed by the sources and which are not

**Before you start**

- [L028 First chat command](Academy-L028-First-chat-command)
- [L030 Individual player messages](Academy-L030-Individual-player-messages)
- [L012 Loops](Academy-L012-Loops)


## In plain English

A **broadcast** is one message that every online player receives: "The server restarts in ten minutes", "Welcome to the new wipe". [Lesson L030](Academy-L030-Individual-player-messages) sent a line to one player. A broadcast is the same action repeated for everybody.

There are two ways a plugin author usually does it. One is a ready-made helper in the Oxide base class. The other is to do the repetition yourself: take the list of connected players and call `ChatMessage` on each one. This lesson teaches the second way, because it uses only pieces that the sources confirm and because it shows what a broadcast really is. A **loop** (`foreach`) visits every item in a list and runs the same lines for each.

A broadcast reaches everyone, so it is a strong tool and an easy tool to abuse. A single careless command can let any player shout at the whole server. The main work of this lesson is therefore the protection around the broadcast: a permission, a length limit and a delay between uses.

## Compatibility and framework notes

This lesson targets **Oxide-style plugins** (`RustPlugin`) and is expected to load on **Carbon**.

What is confirmed and what is not, stated plainly:

| Approach | Status in the sources used for this course |
| --- | --- |
| Loop over `BasePlayer.activePlayerList` and call `player.ChatMessage(text)` | Confirmed approach for this course. The active list is read from Oxide's own Rust source; `ChatMessage` is the standard call used throughout the course. |
| `PrintToChat(text)` on the plugin base class | The official Oxide first-plugin tutorial uses `PrintToChat`, so the name exists. Its overloads and exact behaviour were **not read** in the sources used. |
| A broadcast method on the `Server` or `rust` helper objects that `RustPlugin` exposes | The base class exposes fields named `Server` and `rust`, but the sources do not list their methods. Any method name on them is **unverified**, so this lesson does not use one. |
| The `OnServerMessage` hook | Listed as patched on the game's chat broadcast; the effect of a return value was not read. Not used. |

If you want to try `PrintToChat`, look up its signature in your IDE first.

> **Unverified:** Game members such as `BasePlayer`, `player.ChatMessage(...)`, `player.IsConnected`, `player.userID` and `BasePlayer.activePlayerList` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

> **Unverified:** The exact name and behaviour of any server-wide broadcast method in the `Server` library (Oxide) or its Carbon equivalent are not confirmed by the sources used for this course. Use the loop shown here until you have confirmed a helper in your own IDE. For the same reason the helper in this lesson is called `BroadcastToAll`, not `Broadcast`: the sources do not list the base class's member names, so a short generic name could clash with one.

Carbon's `ChatCommand`, permission calls (`permission.RegisterPermission`, `permission.UserHasPermission`) and the active list work the same way, so the file is expected to load there too.

## Step by step

### 1. Decide what the command does

We build `/announce text` for staff. It sends the text to everyone with a label showing it is an announcement. A staff permission `broadcastdemo.announce` controls who may use it.

### 2. Create the file

Create `BroadcastDemo.cs`.

### 3. Copy the complete example

Type it from the next section.

### 4. Copy to the plugins folder

Windows (PowerShell):

```powershell
Copy-Item .\BroadcastDemo.cs "C:\RustServer\oxide\plugins\BroadcastDemo.cs"
```

Ubuntu (bash):

```bash
cp ./BroadcastDemo.cs /home/rust/server/oxide/plugins/BroadcastDemo.cs
```

Carbon users copy to `carbon/plugins`.

### 5. Grant yourself the permission

In the server console on Oxide:

```text
oxide.grant user YourSteamId broadcastdemo.announce
```

On Carbon use `c.grant user YourSteamId broadcastdemo.announce`. Replace `YourSteamId` with your id.

### 6. Test with two players

Type `/announce Restart in ten minutes.` in chat. Every connected player should see the line. Ask a second account without the permission to try the command and confirm it is refused.

### 7. Test the limits

Type `/announce` alone, a message of several hundred letters, and two announcements within ten seconds. Each should be refused with a clear sentence.

## Complete example

**BroadcastDemo.cs** (complete file)

```csharp
using System.Text;
using UnityEngine;

namespace Oxide.Plugins
{
    [Info("Broadcast Demo", "YourName", "1.0.0")]
    [Description("Lets permitted staff send one announcement to every online player.")]
    public class BroadcastDemo : RustPlugin
    {
        private const string AnnouncePermission = "broadcastdemo.announce";
        private const string Prefix = "<color=#ff5533>[Announcement]</color> ";
        private const int MaxLength = 120;
        private const float MinSecondsBetween = 10f;

        // Time of the last announcement from anybody.
        private float lastAnnouncement = -1000f;

        private void Init()
        {
            permission.RegisterPermission(AnnouncePermission, this);
        }

        // Sends one line to every connected player.
        private void BroadcastToAll(string message)
        {
            foreach (BasePlayer target in BasePlayer.activePlayerList)
            {
                if (target != null && target.IsConnected)
                {
                    target.ChatMessage(Prefix + message);
                }
            }
        }

        [ChatCommand("announce")]
        private void AnnounceCommand(BasePlayer player, string command, string[] args)
        {
            // 1. Permission first.
            if (!permission.UserHasPermission(player.UserIDString, AnnouncePermission))
            {
                player.ChatMessage("You do not have permission to announce.");
                return;
            }

            // 2. Something must be typed.
            if (args.Length == 0)
            {
                player.ChatMessage("Type /announce and then your message.");
                return;
            }

            // 3. Delay between announcements.
            float now = Time.realtimeSinceStartup;
            if (now - lastAnnouncement < MinSecondsBetween)
            {
                player.ChatMessage("Please wait a few seconds before announcing again.");
                return;
            }

            // 4. Clean and limit the text.
            string text = Clean(string.Join(" ", args));
            if (text.Length == 0)
            {
                player.ChatMessage("The message was empty after cleaning.");
                return;
            }

            lastAnnouncement = now;
            BroadcastToAll(text);

            // Leave a record for administrators.
            Puts("Announcement by {0}: {1}", player.displayName, text);
        }

        // Removes formatting brackets and control characters, and cuts the length.
        private string Clean(string text)
        {
            StringBuilder builder = new StringBuilder();
            foreach (char letter in text)
            {
                if (builder.Length >= MaxLength)
                {
                    break;
                }

                if (letter == '<' || letter == '>' || char.IsControl(letter))
                {
                    continue;
                }

                builder.Append(letter);
            }

            return builder.ToString().Trim();
        }
    }
}
```

## How the code works

`using System.Text;` provides `StringBuilder`. `using UnityEngine;` provides `Time`, as in the last lesson.

The constants at the top give names to the settings: the permission, the label, the length limit and the minimum seconds between announcements. `lastAnnouncement = -1000f` starts far in the past so that the first announcement is never refused.

`Init` registers the permission with the plugin name as its prefix, as [lesson L027](Academy-L027-Metadata-and-naming-conventions) taught.

`BroadcastToAll(string message)` is the heart of the lesson. (We avoid the shorter name `Broadcast` because the plugin base class may already use names like it; see the callout above.) `foreach (BasePlayer target in BasePlayer.activePlayerList)` takes each connected player in turn and calls the player `target` inside the braces. For each one we check `target != null && target.IsConnected` (not nothing, and connected), then call `target.ChatMessage(Prefix + message)`. That is a broadcast: the private message from last lesson repeated for everyone. Keeping it in one method means every future broadcast in the plugin looks the same.

`AnnounceCommand` runs four guards in a deliberate order. Permission comes first so an unauthorised player learns nothing else about the command. The empty-message check comes next. The rate check uses `Time.realtimeSinceStartup`, the seconds since the server started, and compares it with the time of the last announcement. Finally `Clean` shortens and cleans the text.

`string.Join(" ", args)` glues the typed words back into one text with spaces between them, because `/announce Restart in ten minutes` arrives as four separate words.

`lastAnnouncement = now;` records the time only after all checks have passed, so a refused attempt does not start the waiting period.

`Puts("Announcement by {0}: {1}", ...)` writes an audit line: who said what. Administrators can then see who sent a message that looked official.

`Clean` loops over the characters. It stops at 120 characters, skips the angle brackets `<` and `>` (so no formatting tags can be injected) and skips control characters such as line breaks (`char.IsControl`), then returns the text without spaces at the ends (`Trim()`).

## Expected behavior

If the plugin loads you should see its load line and no errors. A permitted player who types `/announce Restart in ten minutes.` should cause every connected player to see a line like `[Announcement] Restart in ten minutes.` with the label in orange-red, and the console should show `Announcement by Alex: Restart in ten minutes.`

Without the permission the sender should only see the refusal line, and nobody else should see anything. `/announce` alone should show the usage line. A second announcement within ten seconds should be refused. A message of several hundred letters should be shortened to 120 characters.

## Common mistakes

- **Broadcasting without a permission.** Then every player can use it. Always register and check a permission.
- **Sending to a player who just left.** Skip `null` and not-connected players, as the helper does.
- **Changing the list while looping.** Do not kick players or alter the active list inside the `foreach`; the loop may fail. Only send messages inside it.
- **Starting the delay before the checks.** If `lastAnnouncement` is set at the top of the method, a refused or empty message still blocks the next real one.
- **Forgetting that args are separate words.** Use `string.Join(" ", args)` to rebuild the sentence.
- **Pasting a `Server.Something(...)` call from the internet.** Without confirming it in your own IDE you do not know it exists in your framework build.
- **Putting the label in every call.** Add it in `Broadcast` once, so changes happen in one place.

## Troubleshooting

**Nobody sees the announcement.** Check the plugin loaded, that the permission was granted to your own player id (`oxide.show user YourSteamId`), and that no error appeared on the first line of the console.

**Only you see it.** Others may be connected but still loading, or the other accounts may have chat muted. Test with a second fully loaded account.

**"Please wait" appears on the first use.** The initial value of `lastAnnouncement` was changed. It should be a large negative number.

**A compile error on `Time`.** Add `using UnityEngine;`.

**The permission is refused for the server owner.** Do not assume an owner automatically holds a plugin's permissions. Grant it with the console command, or put the owner in a group that has it.

## Security considerations

**Naive version.**

*Fragment, not a complete file:*

```csharp
[ChatCommand("say")]
private void SayCommand(BasePlayer player, string command, string[] args)
{
    foreach (BasePlayer target in BasePlayer.activePlayerList)
    {
        target.ChatMessage(string.Join(" ", args));
    }
}
```

**Why it is unsafe.** Anyone can use it, so any new account can speak to the whole server. There is no limit on length or rate, so it can flood every chat window repeatedly. The text keeps its formatting tags, so a player can make big, coloured lines that cover the chat or imitate a staff announcement. There is no label and no log, so you cannot tell who did it. With no arguments, joining an empty array gives empty text for everyone. Because `target` is not checked for `null`, one bad entry can stop the loop part-way.

**Safer version.** The example adds, in order: a permission; a check that text exists; a delay; cleaning and a length limit; a fixed label; and a log line naming the sender. Together these remove each failure above. Also give the permission only to trusted staff, and never to the default group.

> **Security:** A broadcast is the loudest thing a plugin can do. Require a permission, bound the length, bound the rate, label the message and log the sender.

If other plugins call your broadcast helper, they bypass your command's checks. Keep the helper `private`, as here, so only your own code can reach it.

## Performance considerations

A broadcast does work for every online player: one `ChatMessage` per player. For 200 players that is 200 small network messages in one go. That is fine for an announcement every few minutes, and wrong inside a hook that fires many times a second. Never broadcast from a per-tick or per-hit hook.

Build the full text once (`Prefix + message` is created for each player in the example, which is cheap for short lines; for a large list you may create it once before the loop). The delay in the example is also a performance guard: it caps how many broadcasts per minute anyone can trigger.

## Practice exercises

1. Change the label to `[Staff]` and the colour to green.
2. Add a second permission `broadcastdemo.admin` and use it to bypass the delay, so admins can announce quickly.
3. Add a `/announce_count` command for staff that replies with how many players are connected, counting them with a loop.
4. Build the full text once before the loop instead of inside it, and explain why that helps.
5. Add a condition so that the announcement is also written to the console with `Puts` only when the text is longer than 60 characters. Then explain why this is a poor design for an audit log, and fix it.

## Exercise solutions

<details>
<summary>Solution 1</summary>

Edit the `Prefix` constant only: `"<color=#33cc55>[Staff]</color> "`. All announcements change.

</details>


<details>
<summary>Solution 2</summary>

Add a constant `AdminPermission = "broadcastdemo.admin"` and register it in `Init`. In the rate check use `if (!permission.UserHasPermission(player.UserIDString, AdminPermission) && now - lastAnnouncement < MinSecondsBetween)`. Admins skip the wait, other permitted players do not.

</details>


<details>
<summary>Solution 3</summary>

Create an integer `int count = 0;`, loop `foreach (BasePlayer target in BasePlayer.activePlayerList) { count++; }`, then reply with `player.ChatMessage("Online: " + count);`. Add the permission check at the top like the other command.

</details>


<details>
<summary>Solution 4</summary>

Write `string line = Prefix + message;` before the loop and call `target.ChatMessage(line);` inside it. The join happens once instead of once per player, so there is less memory churn. For short text the difference is small; for long text and many players it adds up.

</details>


<details>
<summary>Solution 5</summary>

Logging only long messages means short announcements leave no record, so the audit trail has gaps. The fix is to log every announcement, as the example does, and not make logging depend on content.

</details>


## Knowledge check

**Question:** What does the BroadcastToAll helper do for every online player?

- Calls Puts
- Calls ChatMessage on each connected BasePlayer in BasePlayer.activePlayerList
- Restarts the plugin
- Changes their permissions

<details>
<summary>Show the answer</summary>

**Answer:** Calls ChatMessage on each connected BasePlayer in BasePlayer.activePlayerList

A broadcast is a private message repeated in a loop over the active list.

</details>


**Question:** Why is the permission checked before anything else in the command?

- So an unauthorised player gets only a refusal and no further behaviour
- Because permission checks are fast
- Because Rust requires it
- To format the message

<details>
<summary>Show the answer</summary>

**Answer:** So an unauthorised player gets only a refusal and no further behaviour

Authorisation comes first so that no other work is done for a player who may not use the command.

</details>


**Question:** Which broadcast method is confirmed by the sources used for this course?

- Server.Broadcast
- rust.BroadcastChat
- Looping over BasePlayer.activePlayerList and calling ChatMessage
- OnServerMessage

<details>
<summary>Show the answer</summary>

**Answer:** Looping over BasePlayer.activePlayerList and calling ChatMessage

The other names are not confirmed by the sources used for this course, so they must be checked in your IDE before use.

</details>


**Question:** Why are angle brackets removed from the text?

- They cannot be typed
- They begin formatting tags that could disguise or hide parts of a message
- They slow the server
- Oxide forbids them in strings

<details>
<summary>Show the answer</summary>

**Answer:** They begin formatting tags that could disguise or hide parts of a message

Tags let a sender change colour and size and imitate official messages, so they are stripped from untrusted text.

</details>


## Further reading

- [Oxide: your first plugin](https://docs.oxidemod.com/guides/developers/my-first-plugin) - the official tutorial uses PrintToChat and a permission-checked command.
- [Oxide.Rust player library source](https://raw.githubusercontent.com/OxideMod/Oxide.Rust/develop/src/Libraries/Player.cs) - shows the active player list and how Oxide sends chat itself.
- [Oxide plugin guidelines](https://docs.oxidemod.com/guides/developers/plugin-guidelines) - limit output, validate input and avoid blocking the main thread.
- [Oxide permissions guide](https://docs.oxidemod.com/guides/developers/permissions) - registering and checking permissions.
- [Carbon commands](https://carbonmod.gg/devs/features/commands) - the Carbon version of chat commands and permissions.


---

← [L030 Individual player messages](Academy-L030-Individual-player-messages) | [L032 Configurable welcome messages](Academy-L032-Configurable-welcome-messages) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
