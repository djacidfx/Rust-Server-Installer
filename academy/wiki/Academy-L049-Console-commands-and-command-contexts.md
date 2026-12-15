[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L049 Console commands and command contexts

| | |
| --- | --- |
| Module | 6 · Permissions and commands |
| Level | Intermediate |
| Time | About 40 minutes |
| Framework | Oxide |

**What you will learn**

- Tell chat commands, console commands and Covalence commands apart
- Explain which contexts can reach a console command and why no context is automatically trusted
- Register a ConsoleCommand and reply to whoever ran it
- Resolve the caller (a player or the server console) and check a permission for both
- Recognise the Carbon attributes that limit a command to certain contexts

**Before you start**

- [L048 Administrative commands](Academy-L048-Administrative-commands)
- [L045 Permission registration](Academy-L045-Permission-registration)
- [L046 Granting and revoking permissions](Academy-L046-Granting-and-revoking-permissions)


## In plain English

Rust has more than one place where text can be typed and turned into an action. Each place is a **command context**: the situation a command was typed in, which decides who the caller is and where the reply should go.

| Context | Where it is typed | Who the caller is |
| --- | --- | --- |
| Chat | The in-game chat box, starting with `/` | A connected player |
| F1 console | The in-game console, opened with the F1 key | A connected player |
| Server console | The terminal window or log of the dedicated server | The server operator, no player attached |
| RCON | A remote console tool connected to the server's RCON port with a password | Whoever holds the RCON password, no player attached |

Your plugin reaches these through two different attributes (an **attribute** is a label in square brackets that attaches behaviour to the method below it):

- `[ChatCommand("name")]` is for the chat context only. The method receives the `BasePlayer` who typed it.
- `[ConsoleCommand("name")]` is for console contexts. The method receives a `ConsoleSystem.Arg` (usually called `arg`), a package holding the words that were typed and information about the caller. Carbon's documentation says a console command works from the F1 console and from the server console and RCON, and that a reply is sent with `arg.ReplyWith(...)`.

The lesson-sized rule: **a console command can be run by an ordinary player from the F1 console.** The game is built so that clients can type console commands, and a plugin console command is registered into the same system. The Academy treats this as a design rule (inferred from how the system is built, not stated as a guarantee by the Oxide documentation): never write a console command that assumes only administrators can reach it. A command that is "safe because only admins use the console" is a command with no lock.

The same logic applies to buttons in a custom on-screen interface: a button runs a console command string, so a player can send that string without ever seeing the button. Hiding a button is not access control.

> **Unverified:** the sources used for this course behind this course confirms that `[ConsoleCommand("name")]` handlers take a `ConsoleSystem.Arg`, and that Carbon documents `arg.ReplyWith(...)`. It does not confirm `arg.Args` (the typed words), `arg.Player()` (the calling player, or null when there is none) or the exact behaviour of `arg.IsAdmin`. The example below uses `arg.Args` and `arg.Player()` because plugins commonly do, but you must confirm both in your IDE against your server's assemblies before relying on them.

## Compatibility and framework notes

- **Targets:** Oxide-style `RustPlugin` source, which Carbon also loads. Source-reviewed only; not compiled or run.
- **Same on both:** `[ConsoleCommand("name")]` with handler `void Name(ConsoleSystem.Arg arg)`; `permission.UserHasPermission(id, perm)`.
- **Oxide fact that matters here:** `permission.UserHasPermission` returns `true` for the special id `server_console`. A command run from the server console therefore passes every permission check unless you deliberately handle it.
- **Carbon fact:** Carbon registers its own owner commands as console commands with the `c.` prefix (`c.grant`, `c.reload`...). Oxide uses `oxide.` (or `o.`). The Carbon documentation says `o.` commands are not recognised on Carbon.
- **Covalence (a different API surface):** `[Command("name")]` on a `CovalencePlugin` (handler `IPlayer, string, string[]`) registers a command usable from chat and console in one place. Oxide's core library also has `covalence.RegisterCommand(...)`. This is the cross-game form; the Rust examples here do not use it.
- **Game members:** `BasePlayer`, `BasePlayer.activePlayerList` and `ConsoleSystem.Arg` come from the game's assemblies.

> **Unverified:** Game members such as `ConsoleSystem.Arg`, `arg.Args` and `arg.Player()` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

### Carbon section: attributes that choose the context

These are Carbon-only. The Carbon documentation lists them as follows; none of them exist on Oxide.

| Attribute | Reaches |
| --- | --- |
| `[ChatCommand("x")]` | Chat only |
| `[ConsoleCommand("x")]` | F1 console, server console and RCON |
| `[RConCommand("x")]` | Server console and RCON only |
| `[Command("x")]` | Everywhere; the handler's player is null when it ran from the server console |
| `[ProtectedCommand]` | A randomised name meant for on-screen interface buttons |

A Carbon-native sketch of a command that only the server console and RCON can reach (a good fit for dangerous maintenance actions):

*Fragment, not a complete file:*

```csharp
namespace Carbon.Plugins
{
    [Info("MaintenanceCarbon", "WildCat Studio", "1.0.0")]
    public class MaintenanceCarbon : CarbonPlugin
    {
        [RConCommand("maint_flush")]
        private void CmdFlush(ConsoleSystem.Arg arg)
        {
            arg.ReplyWith("Flushed.");
        }
    }
}
```

Even with a context limit, keep a permission or an explicit "operator only" reason in the comment, so the next person to edit the file understands why the command is open.

> **Unverified:** The Carbon documentation table marks `[ProtectedCommand]` with a warning symbol for the F1 console and does not explain the symbol. What `CreateProtectedButton` protects is also unconfirmed. Do not rely on a protected name as a security control; keep the permission check.

## Step by step

1. Create a file named exactly `ConsoleGate.cs` and paste in the complete example.
2. Copy it into `oxide/plugins` (Carbon: `carbon/plugins`). Watch the console for the load line.
3. In the **server console**, run each command. With the default setting a caller with no identified player is refused, so you should see "This command needs an identified caller." That refusal is the safe behaviour, and it also proves the commands are registered:

```text
consolegate_status
consolegate_announce Server restarts in ten minutes
```

4. Join the server as a normal player with no permissions. Open the F1 console and type `consolegate_status`. You should see "Permission denied." Only the caller changed between step 3 and step 4.
5. Grant yourself the permission from the server console. Oxide:

```text
oxide.grant user 76561198000000000 consolegate.status
```

Carbon uses `c.grant user 76561198000000000 consolegate.status`.

6. Run `consolegate_status` again from the F1 console. It should now answer.
7. On Windows, if you manage the server through PowerShell, remember that the server console is the window the server runs in; PowerShell itself is not the server console. On Ubuntu, the server console is the terminal or `screen`/`tmux` session where `RustDedicated` was started. Both are only a way to reach the server; your plugin cannot see the difference.

## Complete example

**ConsoleGate.cs** (complete file)

```csharp
namespace Oxide.Plugins
{
    [Info("ConsoleGate", "WildCat Studio", "1.0.0")]
    [Description("Console commands that work from the server console, RCON and the F1 console, behind permissions.")]
    public class ConsoleGate : RustPlugin
    {
        private const string PermStatus = "consolegate.status";
        private const string PermAnnounce = "consolegate.announce";
        private const string ServerConsoleId = "server_console";
        private const int MaxAnnounceLength = 100;

        // Fail closed: a command with no identified player is refused. Change this to true only after
        // you have tested on a private server that arg.Player() is null just for the server console and RCON.
        private bool allowServerConsole = false;

        private void Init()
        {
            permission.RegisterPermission(PermStatus, this);
            permission.RegisterPermission(PermAnnounce, this);
        }

        [ConsoleCommand("consolegate_status")]
        private void CmdStatus(ConsoleSystem.Arg arg)
        {
            string callerId = GetCallerId(arg);
            if (callerId == null)
            {
                arg.ReplyWith("This command needs an identified caller.");
                return;
            }

            if (!permission.UserHasPermission(callerId, PermStatus))
            {
                arg.ReplyWith("Permission denied.");
                return;
            }

            int online = 0;
            foreach (BasePlayer connected in BasePlayer.activePlayerList)
            {
                online++;
            }

            arg.ReplyWith("Connected players: " + online);
            Puts("AUDIT " + callerId + " ran consolegate_status");
        }

        [ConsoleCommand("consolegate_announce")]
        private void CmdAnnounce(ConsoleSystem.Arg arg)
        {
            string callerId = GetCallerId(arg);
            if (callerId == null)
            {
                arg.ReplyWith("This command needs an identified caller.");
                return;
            }

            if (!permission.UserHasPermission(callerId, PermAnnounce))
            {
                arg.ReplyWith("Permission denied.");
                return;
            }

            string[] words = arg.Args;
            if (words == null || words.Length == 0)
            {
                arg.ReplyWith("Usage: consolegate_announce <message>");
                return;
            }

            string text = string.Join(" ", words).Replace("<", string.Empty).Trim();
            if (text.Length == 0)
            {
                arg.ReplyWith("The message is empty.");
                return;
            }

            if (text.Length > MaxAnnounceLength)
            {
                arg.ReplyWith("The message is too long (limit " + MaxAnnounceLength + " characters).");
                return;
            }

            PrintToChat("[Server] " + text);
            Puts("AUDIT " + callerId + " ran consolegate_announce (" + text.Length + " characters)");
        }

        private string GetCallerId(ConsoleSystem.Arg arg)
        {
            BasePlayer caller = arg.Player();
            if (caller != null)
            {
                return caller.UserIDString;
            }

            // No player. Trust it as the server console only if the owner has chosen to (see allowServerConsole).
            return allowServerConsole ? ServerConsoleId : null;
        }
    }
}
```

Source-reviewed only: not compiled, not executed, not runtime-qualified.

## How the code works

**Two commands, two permissions.** `consolegate_status` reports how many players are online. `consolegate_announce` sends a message to everyone in chat. They have separate permissions so an owner can grant one without the other.

**Command names.** They use lower-case words joined by underscores, as the Oxide plugin guidelines ask. The plugin name appears in the command so it is unlikely to clash with another plugin's command (see [Designing commands](Academy-L105-Designing-commands-names-help-text-and-conflicts)).

**`GetCallerId`.** This is the heart of the lesson. It calls `arg.Player()` to learn who ran the command. If a player ran it, the method returns that player's SteamID text and the permission check runs for that player. If the answer is `null` (nothing), the method returns `null` too, and each command refuses with "This command needs an identified caller." That is a **fail-closed** design: when the plugin cannot tell who is asking, it says no.

**Why not trust "no player"?** Oxide's permission library answers `true` for the special id `server_console` on every permission. If the helper mapped "no player" to `server_console`, any situation that produced `null` (a command run by another plugin, or a caller the game could not map to a player) would be treated as the trusted operator. That is **fail-open**, and it is the mistake this lesson wants you to avoid.

**Opting in.** The field `allowServerConsole` is `false`. Set it to `true` only after you have tested on a private server, step by step (exercise 5), that `arg.Player()` is `null` only for the server console and RCON. Which `ConsoleSystem.Arg` member would tell you more about the calling connection was not confirmed in the sources used for this course, so this lesson does not use one. Even with the opt-in, keep dangerous actions behind a permission you grant on purpose, and remember that anyone who holds the RCON password is, in effect, `server_console`.

**Replying.** `arg.ReplyWith(text)` sends the answer back to whoever typed the command, so a player in the F1 console sees it there and an operator sees it in the server console. Carbon documents this call; confirm it for your Oxide build.

**Status count.** The `foreach` loop walks the list of connected players and counts them. A loop is used because it relies only on being able to walk the list.

**Announce.** The message is built from `arg.Args` (the words after the command). The code checks for no words, removes the `<` character so staff cannot accidentally paste rich-text tags, trims spaces, rejects empty and over-long text (it rejects instead of silently shortening, so the sender learns the limit) and then calls `PrintToChat`, the plugin helper that sends a line to all players.

**Audit lines.** Each successful action logs the caller id and, for announce, the text length rather than the text.

## Expected behavior

If the plugin loads, you should expect:

- From the server console (and RCON), both commands answer "This command needs an identified caller." until you set `allowServerConsole` to `true`. With it set, they run without any grant, because the caller id is `server_console`.
- From the F1 console as an ungranted player, both commands print "Permission denied." and do nothing else.
- After a grant, `consolegate_status` prints "Connected players: N" to the person who typed it.
- `consolegate_announce` with no words prints the usage line. With a message, every player sees `[Server] <message>` in chat.
- Each success writes an `AUDIT` line to the console log.

These are expectations from reading the code, not observed results.

## Common mistakes

- **Using a chat handler signature on a console command.** `[ConsoleCommand]` needs `(ConsoleSystem.Arg arg)`, not `(BasePlayer, string, string[])`. A wrong signature means the command never runs.
- **Assuming console means admin.** The F1 console is available to players. Check a permission every time.
- **Forgetting that the server console passes every check.** Do not give the same id to remote tools you do not control.
- **Granting the permission in the wrong framework's syntax.** `oxide.grant` on Carbon (or `c.grant` on Oxide) prints "unknown command".
- **Typing the command in chat.** Console commands do not start with `/`; chat commands do.
- **Reading `arg.Args` without checking for `null` or length.** An empty command can give no words at all.
- **Dots in command names.** Some Rust commands use `name.verb`. the sources used for this course confirm underscores only; if you try a dotted name, test that your framework registers it.

## Troubleshooting

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Command "not found" in the F1 console | Plugin did not load, or the name is misspelled | Check the load line; list plugin commands (Carbon `c.plugincmds`) |
| Works from the server console, denied in game | No grant for that SteamID | Grant with `oxide.grant user <id> <perm>` or `c.grant` |
| Everyone can run it | The check was left out of one handler, or the null-caller rule misfires | Add the check; test with an ungranted account |
| `arg.Args` does not compile | The member name or type differs in your build | Look at `ConsoleSystem.Arg` in your IDE |
| No reply appears | `ReplyWith` is not available in your build | Check the member in your IDE; fall back to `Puts` for operator output |
| Compile error "is a uMod plugin" | Namespace is `uMod.Plugins` | Use `namespace Oxide.Plugins` |

## Security considerations

### The naive version

*Fragment, not a complete file:*

```csharp
[ConsoleCommand("give_wood")]
private void CmdGiveWood(ConsoleSystem.Arg arg)
{
    // "Only admins use the console, so no check is needed."
    int amount = int.Parse(arg.Args[0]);
    BasePlayer player = arg.Player();
    player.GiveItem(ItemManager.CreateByName("wood", amount));
}
```

This is unsafe for specific reasons:

- **Wrong trust assumption.** Console commands registered by plugins can be run from the F1 console by any player. Without a permission check, any player can run `give_wood`.
- **Argument trust.** `arg.Args[0]` throws if the player typed no number. `int.Parse` throws for text and for numbers that do not fit in an `int`.
- **No upper limit.** A player can type a huge amount.
- **Null caller.** From the server console `arg.Player()` is expected to be null, so `player.GiveItem` throws.
- **No record.** Nobody can tell who ran it.

### The safer version

`ConsoleGate` resolves the caller once, checks a named permission, validates the words, limits the length and logs the id. The next lesson ([Arguments and input validation](Academy-L050-Arguments-and-input-validation)) extends this to numbers and player names.

### More points

- **RCON is a password away from full control.** Set a long, unique RCON password, keep it out of plugin configs, logs, screenshots and shared start scripts, and do not expose the RCON port to the whole internet. The Carbon quick-start scripts ship a placeholder RCON password that must be changed.
- **On-screen interface buttons are console commands.** A callback must check the caller's permission and its arguments again; "the button was hidden" is not a check.
- **Monitoring:** Oxide has a hook, `OnServerCommand`, that sees console commands and lets a plugin block one by returning a non-null value. It is called for every console command, so it is a medium-cost hook; use it only if you need server-wide control.
- **Do not echo player-controlled text unchecked.** Replace or limit characters that change how chat is drawn, as the announce command does.
- **Names are not identities.** Log SteamIDs, not display names, and do not log more than you need.

## Performance considerations

- Console commands run only when typed, so the handler cost is small. The loop over `activePlayerList` is proportional to the number of players; it is fine here because the command is rare and manual.
- `PrintToChat` sends a message to every connected player. If you let a command broadcast, put a limit on how often it can be used (see [Cooldowns and rate limiting](Academy-L051-Cooldowns-and-rate-limiting)); otherwise one permitted account can flood chat.
- Do not subscribe to `OnServerCommand` unless needed: Oxide only calls hooks a plugin implements, and this one fires for every console command.
- Keep handlers short and free of file reads, web requests and long loops; they run on the main thread that also runs the game.

## Practice exercises

1. **Easy.** Add `consolegate_whoami`, which replies with the caller's own SteamID, or says the caller is not identified, and nothing else. It needs no permission. Explain why that is acceptable.
2. **Easy.** Change the maximum announcement length to 80 and make the error message use the constant instead of a typed number.
3. **Medium.** Add a `consolegate_players` command that lists up to 20 connected SteamIDs, one per reply line, behind a new permission. Stop after 20 and say how many were not shown.
4. **Medium.** Write a short table (on paper) of each command and which of the four contexts (chat, F1 console, server console, RCON) you intend to allow it from, and why. Then check each command against it.
5. **Hard.** Describe how you would test the "null means server console" assumption on a private test server, step by step, without touching a live server. State what result would make you keep `allowServerConsole` set to `false`.

## Exercise solutions

<details>
<summary>Solution 1</summary>

*Fragment, not a complete file:*

```csharp
[ConsoleCommand("consolegate_whoami")]
private void CmdWhoAmI(ConsoleSystem.Arg arg)
{
    string id = GetCallerId(arg);
    arg.ReplyWith(id == null ? "Not identified." : id);
}
```
It only returns information the caller already has (their own id), so no permission is needed. It is also a handy test for the next exercises.

</details>


<details>
<summary>Solution 2</summary>

Change `MaxAnnounceLength` to `80`. The error text already builds its number from the constant (`"... (limit " + MaxAnnounceLength + " characters)."`), so only one line changes. One constant, used everywhere, prevents the message and the check disagreeing.

</details>


<details>
<summary>Solution 3</summary>

Register `consolegate.players`, check it first, then:

*Fragment, not a complete file:*

```csharp
int shown = 0;
int total = 0;
foreach (BasePlayer p in BasePlayer.activePlayerList)
{
    total++;
    if (shown < 20)
    {
        arg.ReplyWith(p.UserIDString);
        shown++;
    }
}
if (total > shown) arg.ReplyWith((total - shown) + " more not shown.");
```
Capping output keeps one command from producing an enormous reply.

</details>


<details>
<summary>Solution 4</summary>

A sensible table: `consolegate_status` from F1 console, server console and RCON (read-only, permission-gated); `consolegate_announce` the same. Neither is meant for chat, so there is no chat version. The point of the table is that you decide the contexts deliberately; the check you then read in code should match the table.

</details>


<details>
<summary>Solution 5</summary>

On a private test server, run `consolegate_whoami` from the server console, then from the F1 console of a test account, then from an RCON tool connected to the test server. A player should see their own SteamID; the server console and RCON should print "Not identified." Only if every context behaves that way is it reasonable to consider setting `allowServerConsole` to `true`. If any context where a player is attached prints "Not identified.", or any context without a player prints a SteamID, keep the default and rely on explicit checks instead. Record the framework version you tested, because behaviour can change after game updates.

</details>


## Knowledge check

**Question:** Which statement about plugin console commands is the safest assumption?

- Only administrators can reach them
- Any connected player may be able to run them from the F1 console
- They are invisible to clients
- They run only from RCON

<details>
<summary>Show the answer</summary>

**Answer:** Any connected player may be able to run them from the F1 console

The Academy rule is to never assume a console command is reachable only by staff; check a permission in the handler.

</details>


**Question:** What does `permission.UserHasPermission("server_console", anything)` return on Oxide?

- false, always
- true, always
- It depends on the group of the console
- It throws an error

<details>
<summary>Show the answer</summary>

**Answer:** true, always

Oxide's permission library treats the special id `server_console` as allowed for every permission, so the operator is trusted.

</details>


**Question:** Which attribute reaches the server console and RCON only (Carbon)?

- `[ChatCommand]`
- `[ConsoleCommand]`
- `[RConCommand]`
- `[Command]`

<details>
<summary>Show the answer</summary>

**Answer:** `[RConCommand]`

Carbon documents `[RConCommand]` as server console and RCON only; `[ConsoleCommand]` also reaches the F1 console.

</details>


**Question:** Why does `consolegate_announce` reject an over-long message instead of cutting it?

- The sender learns the limit and nothing unexpected is broadcast
- Cutting text is not possible in C#
- The game forbids long messages
- It saves memory

<details>
<summary>Show the answer</summary>

**Answer:** The sender learns the limit and nothing unexpected is broadcast

Silent truncation can change the meaning of a message and hides the rule from the person who typed it.

</details>


## Further reading

- [Oxide attributes](https://docs.oxidemod.com/guides/developers/attributes): `[ConsoleCommand]` and the Covalence `[Command]` and `[Permission]` forms.
- [Carbon commands](https://carbonmod.gg/devs/features/commands): the table of contexts, `[RConCommand]`, `arg.ReplyWith` and the command attributes.
- [Oxide owner commands](https://docs.oxidemod.com/guides/owners/commands): the `oxide.load`, `oxide.unload` and `oxide.reload` commands you use while testing.
- [Oxide hooks index](https://docs.oxidemod.com/hooks/index): where `OnServerCommand` and the other server hooks are listed.
- [Oxide plugin guidelines](https://docs.oxidemod.com/guides/developers/plugin-guidelines): naming rules and the "validate input" advice.

Next: [Arguments and input validation](Academy-L050-Arguments-and-input-validation) makes the typed words themselves safe.


---

← [L048 Administrative commands](Academy-L048-Administrative-commands) | [L050 Arguments and input validation](Academy-L050-Arguments-and-input-validation) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
