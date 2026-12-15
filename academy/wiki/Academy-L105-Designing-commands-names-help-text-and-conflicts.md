[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L105 Designing commands: names, help text and conflicts

| | |
| --- | --- |
| Module | 6 · Permissions and commands |
| Level | Intermediate |
| Time | About 30 minutes |
| Framework | Oxide |

**What you will learn**

- Apply the naming rules for commands and permissions
- Explain what can go wrong when two plugins register the same command word
- Write usage text once and reuse it in errors and in a help command
- Build a help command that lists only the commands the caller may run
- Keep help and error messages free of secrets, internal details and unsafe formatting

**Before you start**

- [L048 Administrative commands](Academy-L048-Administrative-commands)
- [L049 Console commands and command contexts](Academy-L049-Console-commands-and-command-contexts)
- [L050 Arguments and input validation](Academy-L050-Arguments-and-input-validation)


## In plain English

A command is a small user interface made of one word. Players and staff learn it by typing it, forgetting it and typing it again, so the design of the word, the usage message and the help text decides whether your plugin is pleasant, and, in the case of admin tools, whether it is safe.

This lesson is about **design**, not about new game features. It answers six questions:

1. **What should the command be called?** A command name must be short enough to type and specific enough that it does not collide with someone else's.
2. **What happens when two plugins use the same name?** Both may react, or only one, and which one is not something you control.
3. **What does the player see when they type it wrong?** A good plugin answers with the correct form, not with an error dump.
4. **Where does the help text live?** In one place, so that the error message, the help command and the plugin's web page cannot disagree.
5. **Who gets to see which command?** A help command should show commands the caller can actually run.
6. **What must help and error text never contain?** Secrets, internal file paths, exception text and raw player input.

Rust and the plugin frameworks give you a few facts to work with. The Oxide plugin guidelines say command names should be **lower case with underscores**, and permission names should be `pluginname.permission`. Rust itself already has built-in console commands such as `ownerid`, `moderatorid` and `users`, and Oxide and Carbon add their own (`oxide.reload`, `c.reload`...). The Carbon documentation can list the commands a plugin has registered (`c.plugincmds`). The documentation reviewed for this course does **not** say what happens when two plugins register an identical chat command: that is unverified, and a careful author designs so that it never matters.

> **Unverified:** What Oxide and Carbon do when two plugins register the same chat or console command name (both run, only one runs, an error is logged) is not documented in the sources reviewed for this course. Test it on a private server before you depend on any behaviour, and design names so the question does not arise.

## Compatibility and framework notes

- **Targets:** Oxide-style `RustPlugin` source, also loaded by Carbon. The example is source-reviewed only: not compiled, not executed, not runtime-qualified.
- **Same on both:** `[ChatCommand]`, the lang API calls `lang.RegisterMessages(dict, this, "en")` and `lang.GetMessage(key, this, userId)`, and `permission.*`.
- **Language files:** Oxide writes `oxide/lang/<code>/<PluginName>.json`. Carbon keeps its own lang folder under `carbon/`; the folder name `lang` is inferred from Carbon's source, so confirm it on your server.
- **Carbon-only:** `[ChatCommand("name", help)]` takes an optional help string in Carbon's attribute definition. Carbon also offers `[Permission]`, `[AuthLevel]` and `[Cooldown]`. None of this exists on Oxide.
- **Covalence (a different API surface):** `[Command("name", "alias")]` accepts more than one word (`CommandAttribute(params string[] commands)`), which gives you aliases in the cross-game form. Do not copy that into a `RustPlugin`.
- **Hooks that relate to commands:** `OnPlayerCommand(BasePlayer player, string cmd, string[] args)` lets a plugin see chat commands and block one by returning a non-null value; `OnServerCommand` does the same for console commands. Another plugin can therefore cancel yours. Never assume your command always runs.
- **Game members:** `BasePlayer` and `player.ChatMessage(...)` come from the game's assemblies.

> **Unverified:** Game members such as `BasePlayer` and `ChatMessage` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies. The documentation reviewed also does not confirm the exact modifiers of `LoadDefaultMessages` (the example uses `protected override`, the usual form); check the member in your IDE.

## Step by step

1. Write down the commands your plugin needs as a **table before you write any code**. A good table has these columns: command word, who may run it (permission), arguments, what it does, and the usage line. The worked example below is such a table.
2. Pick a **prefix** that identifies your plugin. A short prefix shared by all of the plugin's commands (`staff_ping`, `staff_echo`, `staff_help`) makes clashes unlikely and lets players find them by typing the prefix.
3. Make every name lower case, with underscores between words, and not a word that Rust, Oxide or Carbon already uses.
4. Write each usage line **once**, as a language message. The error handler and the help command will both read it.
5. Create `StaffHelp.cs` and paste in the complete example.
6. Copy it into `oxide/plugins` (Carbon: `carbon/plugins`). The file name must equal the class name.
7. Grant yourself one of the permissions in the server console (Oxide: `oxide.grant user <id> staffhelp.ping`; Carbon: `c.grant ...`). Type `/staff_help` in chat. Only the commands you hold should be listed.
8. Check the language file the plugin creates (`oxide/lang/en/StaffHelp.json` on Oxide). Change one message, reload the plugin (`oxide.reload StaffHelp` or `c.reload StaffHelp`) and confirm the change appears.

### The design table (the worked example's plan)

| Command | Permission | Arguments | Purpose | Usage line |
| --- | --- | --- | --- | --- |
| `/staff_help` | none (shows what you may use) | none | List the commands the caller can run | `/staff_help` |
| `/staff_ping` | `staffhelp.ping` | none | Reply "pong" to prove the plugin is alive | `/staff_ping` |
| `/staff_echo` | `staffhelp.echo` | text, 1 to 100 characters | Repeat the caller's own text back to them | `/staff_echo <text>` |

Why these names: every word begins with `staff_`, so they sort together and cannot easily match a command from another plugin. None is a Rust console command. The words are lower case with underscores, as the Oxide guidelines ask.

## Complete example

**StaffHelp.cs** (complete file)

```csharp
using System.Collections.Generic;

namespace Oxide.Plugins
{
    [Info("StaffHelp", "WildCat Studio", "1.0.0")]
    [Description("Shows how to name commands, keep usage text in the lang file and list only the commands a caller may run.")]
    public class StaffHelp : RustPlugin
    {
        private const string PermPing = "staffhelp.ping";
        private const string PermEcho = "staffhelp.echo";
        private const int MaxEchoLength = 100;

        // Each row: command word, permission, lang key for its usage line.
        private static readonly string[][] Commands =
        {
            new[] { "staff_ping", PermPing, "UsagePing" },
            new[] { "staff_echo", PermEcho, "UsageEcho" }
        };

        private void Init()
        {
            permission.RegisterPermission(PermPing, this);
            permission.RegisterPermission(PermEcho, this);
        }

        protected override void LoadDefaultMessages()
        {
            lang.RegisterMessages(new Dictionary<string, string>
            {
                ["NoPermission"] = "You do not have permission to use this command.",
                ["HelpHeader"] = "Commands you can use:",
                ["HelpNone"] = "You cannot use any staff commands.",
                ["UsagePing"] = "/staff_ping - check that the plugin is running",
                ["UsageEcho"] = "/staff_echo <text> - repeat your text back to you (1 to {0} characters)",
                ["Pong"] = "pong",
                ["EchoTooLong"] = "That text is too long. The limit is {0} characters.",
                ["Echo"] = "You said: {0}"
            }, this, "en");
        }

        [ChatCommand("staff_help")]
        private void CmdHelp(BasePlayer player, string command, string[] args)
        {
            string id = player.UserIDString;
            int shown = 0;

            player.ChatMessage(Msg("HelpHeader", id));
            foreach (string[] entry in Commands)
            {
                if (!permission.UserHasPermission(id, entry[1]))
                {
                    continue;
                }
                player.ChatMessage(Msg(entry[2], id, MaxEchoLength));
                shown++;
            }

            if (shown == 0)
            {
                player.ChatMessage(Msg("HelpNone", id));
            }
        }

        [ChatCommand("staff_ping")]
        private void CmdPing(BasePlayer player, string command, string[] args)
        {
            string id = player.UserIDString;
            if (!permission.UserHasPermission(id, PermPing))
            {
                player.ChatMessage(Msg("NoPermission", id));
                return;
            }

            player.ChatMessage(Msg("Pong", id));
        }

        [ChatCommand("staff_echo")]
        private void CmdEcho(BasePlayer player, string command, string[] args)
        {
            string id = player.UserIDString;
            if (!permission.UserHasPermission(id, PermEcho))
            {
                player.ChatMessage(Msg("NoPermission", id));
                return;
            }

            if (args == null || args.Length == 0)
            {
                player.ChatMessage(Msg("UsageEcho", id, MaxEchoLength));
                return;
            }

            string text = string.Join(" ", args).Replace("<", string.Empty).Trim();
            if (text.Length == 0)
            {
                player.ChatMessage(Msg("UsageEcho", id, MaxEchoLength));
                return;
            }

            if (text.Length > MaxEchoLength)
            {
                player.ChatMessage(Msg("EchoTooLong", id, MaxEchoLength));
                return;
            }

            player.ChatMessage(Msg("Echo", id, text));
        }

        private string Msg(string key, string userId, params object[] values)
        {
            string template = lang.GetMessage(key, this, userId);
            try
            {
                return string.Format(template, values);
            }
            catch (System.FormatException)
            {
                PrintWarning("Bad placeholder in language message '" + key + "'.");
                return template;
            }
        }
    }
}
```

Source-reviewed only: not compiled, not executed, not runtime-qualified.

## How the code works

**One table for the commands.** `Commands` is an array of arrays: each row holds a command word, the permission needed, and the key of its usage message. The help command loops over this table. When you add a command later, you add one row and the help list updates itself. The table is `static readonly`: `static` because it belongs to the class and not to one instance, `readonly` because it is assigned once and never replaced.

**Permissions.** `Init()` registers both permissions with the plugin's lower-case name as the prefix.

**`LoadDefaultMessages`.** Oxide calls this method so that your plugin can say what its default messages are. `lang.RegisterMessages(dictionary, this, "en")` registers them as the English messages and Oxide writes them to the English language file, so owners can edit or translate them without recompiling. Whether keys you add in a later version are merged into a file that already exists depends on your framework version, so delete or edit the file when a new message does not appear. The entries such as `["Pong"] = "pong"` use C# **index-initializer** syntax: a compact way to fill a dictionary of key and value pairs. A **placeholder** like `{0}` marks where a value is inserted when the message is used.

**`Msg`.** This helper fetches a message with `lang.GetMessage(key, this, userId)` (passing the player's id lets the framework pick that player's language) and fills the placeholders with `string.Format`. It is wrapped in `try`/`catch`. Because the language files can be edited by owners, a typo such as `{1}` in a message that only has one value would throw a `FormatException` (an error type that means "the text pattern is wrong"). The catch reports a warning in the console and falls back to the raw text, so one bad translation cannot break a command. Notice that `string.Format` ignores extra values a message does not use, which is why the help loop can pass `MaxEchoLength` to every usage line even though only the echo line contains `{0}`.

**`/staff_help`.** It does not require a permission, because its only job is to show what the caller can do. For each row it asks `permission.UserHasPermission(id, entry[1])`, and skips rows the caller cannot use. If nothing was shown it says so. The usage line for `staff_echo` uses `{0}`, which `Msg` fills with the constant `MaxEchoLength`; this keeps the limit in one place.

**`/staff_ping`.** The simplest command: check permission, reply.

**`/staff_echo`.** After the permission gate it validates the words: not empty, `<` removed so the player cannot send chat formatting tags, trimmed, not longer than 100 characters. When the input is wrong, the reply is the same usage message the help command shows, so the two never disagree. It echoes only to the caller, never to everyone.

## Expected behavior

If the plugin loads, you should expect:

- A player with no grants who types `/staff_help` sees the header and "You cannot use any staff commands."
- A player holding only `staffhelp.ping` sees one line, for `/staff_ping`.
- `/staff_ping` from the same player replies "pong"; from a player without the permission it replies with the no-permission message.
- `/staff_echo` with no text prints its usage line. With text it prints "You said: ..." to the caller only. Text longer than 100 characters is refused with the limit.
- A language file for the plugin appears under the framework's lang folder after the plugin first loads, containing the English messages.

These are expectations from reading the code.

## Common mistakes

- **Generic command words.** `/kick`, `/give`, `/help`, `/tp` and `/home` are likely to be used by other plugins. Use a prefix.
- **Hard-coding messages in every handler.** Then the usage line in an error, the usage line in help and the plugin page drift apart.
- **Forgetting `LoadDefaultMessages`.** `lang.GetMessage` returns the key itself when no message exists, so players see `UsagePing` instead of text.
- **Mismatched placeholders.** A message that uses `{0}` but is called without a value throws a format error. The `Msg` helper catches it; your own code should still pass the right values.
- **Different spellings of a permission** in `RegisterPermission` and in the check.
- **Documenting commands that do not exist** (or leaving removed ones in the help text).
- **Putting the plugin's command list only in a README.** Players ask in chat; provide a help command.

## Troubleshooting

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Players see `UsageEcho` as text | Message missing from the language file | Check `LoadDefaultMessages` ran; delete the lang file to regenerate defaults |
| Edited a message and nothing changed | The plugin was not reloaded | `oxide.reload StaffHelp` (Carbon: `c.reload StaffHelp`) |
| Warning "Bad placeholder in language message" | A placeholder was removed or renumbered in the lang file | Restore the `{0}` placeholder |
| Another plugin's command runs instead of yours | Same command word | Rename with a prefix; check the plugin command lists |
| `/staff_help` shows nothing for an admin | The admin holds no `staffhelp.*` permission | Grant it, or grant to a group |
| Compile error on `LoadDefaultMessages` | The base member differs in your build | Check the member's modifiers in your IDE |

## Security considerations

### The naive version

*Fragment, not a complete file:*

```csharp
[ChatCommand("kick")]
private void CmdKick(BasePlayer player, string command, string[] args)
{
    try
    {
        // ...work...
    }
    catch (System.Exception ex)
    {
        player.ChatMessage("Error: " + ex.ToString() + " args=" + string.Join(" ", args));
    }
}
```

Why it is unsafe:

- **Generic name.** `kick` collides with other plugins. If two plugins react to the same word, a player may trigger the weaker of two implementations, or neither plugin's authorisation may apply to the command as you expect. The exact behaviour is unverified, which is a reason to avoid the situation, not to rely on a guess.
- **Exception text sent to players.** `ex.ToString()` contains file paths and method names from your server. That is information an attacker can use, and it confuses ordinary players. Log details to the server console; show players a short sentence.
- **Raw argument echo.** Repeating `args` unchanged lets a player make the server print text containing chat formatting tags or very long strings.
- **No usage message.** Players retry with variations, which creates noise and invites mistakes with admin commands.

### The safer version

`StaffHelp` uses a prefix, shows a stable usage line on bad input, limits and cleans echoed text, logs warnings to the console instead of to players and shows each person only the commands they can run.

### More points

- **A help list is not an access control.** It only avoids confusion. Every command still checks its own permission. Revealing a command name is not a vulnerability, but a wrong check is.
- **Another plugin can block your command.** Hooks such as `OnPlayerCommand` can cancel chat commands. Do not assume a security decision made by your command will always be reached; also do not assume another plugin's block replaces your own check.
- **Language files are inputs.** Owners and translators can edit them. Format messages defensively and never put secrets in them.
- **Never put credentials or webhook addresses in a message or a help line.**
- **Be careful with aliases.** Every extra word for a command is a name that can clash and a place the permission check can be forgotten.
- **Test against the owner commands.** Words used by the server (`ownerid`, `users`) and the frameworks (`oxide.*`, `c.*`) must not be reused.

## Performance considerations

- Building a help list loops over a short table and checks permissions; the cost is trivial and only paid when someone types the command.
- `lang.GetMessage` reads from memory after the language files are loaded. Do not read or write the language file yourself on every command.
- `string.Format` allocates a small string each time. For commands typed by hand that is irrelevant; do not format messages in hooks that run every frame.
- Registering the same permission on every command call is wasteful and logs warnings. Register in `Init()`.
- Do not keep a per-player dictionary for help text; it is derived on demand from permissions.

## Practice exercises

1. **Easy.** Add a row for a third command, `staff_time`, to the design table in your notes (no code). Choose its name, permission, arguments and usage line.
2. **Easy.** Change the help header message in the language file and reload the plugin. Confirm the new text.
3. **Medium.** Add `staff_time` to the plugin. It replies with the current server UTC time using `System.DateTime.UtcNow`, behind a new permission, with its usage line in the table.
4. **Medium.** Add a second language file by hand (for example `oxide/lang/de/StaffHelp.json`) containing one translated message. Describe what a player sees if the German file lacks a key. (Hint: the framework chooses a language per user, and unset users get the server language.)
5. **Hard.** Write a two-paragraph command policy for a server you manage: naming prefix, banned words, how a new plugin's commands are checked for clashes before installation, and who approves them.

## Exercise solutions

<details>
<summary>Solution 1</summary>

Example: command `/staff_time`, permission `staffhelp.time`, no arguments, purpose "reply with the current server UTC time", usage `/staff_time`. The name uses the shared prefix, is lower case with an underscore and does not collide with a Rust console command.

</details>


<details>
<summary>Solution 2</summary>

Edit the `HelpHeader` value in the plugin's language file under the lang folder, save, run `oxide.reload StaffHelp` (Carbon `c.reload StaffHelp`) and type `/staff_help`. If you delete the file instead, the default text is generated again the next time the plugin loads.

</details>


<details>
<summary>Solution 3</summary>

Add `PermTime = "staffhelp.time"`, register it in `Init()`, add `new[] { "staff_time", PermTime, "UsageTime" }` to `Commands`, add `["UsageTime"]` and `["Time"]` messages, and a handler that checks the permission and replies with `Msg("Time", id, System.DateTime.UtcNow.ToString("yyyy-MM-dd HH:mm:ss"))`. Because the help command reads the table, it lists the new command automatically.

</details>


<details>
<summary>Solution 4</summary>

A player whose language is set to German but whose file lacks a key does not get the key's English text from that file; the framework's behaviour for a missing translated key is not confirmed by the documentation reviewed, so test it. The reliable fix is to keep every key present in every language file you ship. The language API does expose a server language, which is what a user with no language of their own is expected to receive, but confirm that on your server.

</details>


<details>
<summary>Solution 5</summary>

A sample policy: all commands start with a plugin prefix of at most six letters; the words `kick`, `ban`, `give`, `tp`, `home`, `help`, `admin` and anything starting with `oxide.` or `c.` are banned as bare names; before installing a plugin an owner lists its commands (plugin page, and `c.plugincmds` on Carbon) and compares them with the installed set; one named person approves clashes. The point is that the check happens before installation, not after players report odd behaviour.

</details>


## Knowledge check

**Question:** Which naming style do the Oxide plugin guidelines ask for in command names?

- camelCase
- Upper case with spaces
- Lower case with underscores
- Any style

<details>
<summary>Show the answer</summary>

**Answer:** Lower case with underscores

The guidelines state command names are lower case with underscores, and permission names are `pluginname.permission`.

</details>


**Question:** Why keep each usage line in one language message?

- It makes the plugin compile faster
- The error reply and the help command always show the same text
- The framework forbids repeated strings
- It removes the need for permissions

<details>
<summary>Show the answer</summary>

**Answer:** The error reply and the help command always show the same text

A single source of truth prevents drift between messages and lets owners translate them without editing code.

</details>


**Question:** What should `/staff_help` display?

- Every command in the plugin
- The commands the caller holds permission for
- Only commands for staff
- The plugin's source code

<details>
<summary>Show the answer</summary>

**Answer:** The commands the caller holds permission for

Showing only runnable commands avoids confusion; each command still has its own permission check.

</details>


**Question:** Why does `Msg` catch `FormatException`?

- Format errors cannot happen
- To hide the error from the server log
- Edited language files might contain broken placeholders, and one bad message should not break the command
- To speed up formatting

<details>
<summary>Show the answer</summary>

**Answer:** Edited language files might contain broken placeholders, and one bad message should not break the command

Language files are editable by owners, so message text is an input and must be handled defensively.

</details>


## Further reading

- [Oxide plugin guidelines](https://docs.oxidemod.com/guides/developers/plugin-guidelines): command and permission naming rules.
- [Oxide attributes](https://docs.oxidemod.com/guides/developers/attributes): the command attribute forms, including the Covalence `[Command]` that accepts several words.
- [Oxide developer guide: data storage](https://docs.oxidemod.com/guides/developers/data-storage): language files and `lang.RegisterMessages`.
- [Carbon commands](https://carbonmod.gg/devs/features/commands): Carbon's command attributes and help string.
- [Oxide hooks index](https://docs.oxidemod.com/hooks/index): where `OnPlayerCommand` and `OnServerCommand` are listed.


---

← [L050 Arguments and input validation](Academy-L050-Arguments-and-input-validation) | [L051 Cooldowns and rate limiting](Academy-L051-Cooldowns-and-rate-limiting) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
