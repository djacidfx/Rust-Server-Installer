[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L108 Writing readable code: naming, comments and structure

| | |
| --- | --- |
| Module | 2 · C# fundamentals |
| Level | Beginner |
| Time | About 30 minutes |
| Framework | General |

**What you will learn**

- Choose names for classes, methods, fields, constants, commands and permissions that follow Oxide and C# conventions
- Write comments that explain why, not what
- Split long code into small methods and use early returns instead of deep nesting
- Lay out a plugin file in a predictable order

**Before you start**

- [L013 Arrays, lists and collections](Academy-L013-Arrays-lists-and-collections)
- [L015 Methods, parameters and return values](Academy-L015-Methods-parameters-and-return-values)
- [L016 Classes, objects and inheritance](Academy-L016-Classes-objects-and-inheritance)


## In plain English

Code is read far more often than it is written. You will write a plugin in an evening and read it again six months later, when Rust has had several updates, a player reports a bug, and you cannot remember why any of it is the way it is. Other people will read it too: a friend helping you, a reviewer on a plugin site, or you after a long break. **Readable code** is code that explains itself to a person quickly. The computer does not care about names or blank lines. People do.

Readability comes from three habits.

### 1. Naming

A good name says what the thing **is** or **does**, so you do not have to look it up. Compare `int x = 30;` with `const int ReminderDelaySeconds = 30;`. The second needs no comment. Rules of thumb:

- Use whole words. `player`, not `p`; `maxStackSize`, not `mss`. Short names such as `i` are fine only for a tiny loop counter.
- Name a **method** after what it does, starting with a verb: `GiveStarterKit`, `HasUsePermission`, `TryReadAmount`.
- Name a **true/false** variable or method like a question: `isConnected`, `HasPermission`, `ShouldGreet`.
- Name collections in the plural: `players`, `kits`, `optedOutIds`.
- Avoid names that lie. A method called `Check` that also changes data is a trap.

C# has widely used conventions, and following them means every C# programmer can read your code at once:

| Thing | Style | Example |
| --- | --- | --- |
| Class, method, property, constant | PascalCase (each word capitalised) | `JoinGreeter`, `OnPlayerConnected`, `UsePermission` |
| Local variable, parameter | camelCase (first word lower case) | `maxPrice`, `player` |
| Private field | camelCase | `optedOut` |

The Oxide plugin guidelines add rules of their own: the **file name and the main class name match, in PascalCase**; **chat command names are lower case with underscores** (`greeting_off`, not `GreetingOff`); **permissions look like `pluginname.permission`** with the plugin name in lower case (`joingreeter.use`). These are not just taste. The first is a loader requirement, and the permission prefix triggers a warning when it is missing.

### 2. Comments

A **comment** is text the compiler ignores. In C# a line comment starts with `//`. The most common beginner mistake is to comment **what** the code does, which the code already says:

*Fragment, not a complete file:*

```csharp
// add one to the counter
counter = counter + 1;
```

A useful comment explains **why**: the reason, the rule, the trap, the thing that is not obvious.

*Fragment, not a complete file:*

```csharp
// Only 5 names are kept so the chat line stays short.
private const int MaxRecentNames = 5;
```

Also write a one-line summary above each method that is not obvious, and use `TODO:` markers sparingly for things you know are unfinished. Do not leave old code commented out "just in case". Version control ([Git and version control](Academy-L024-Git-and-version-control)) remembers old code for you.

### 3. Structure

Structure is how the file is cut up and ordered.

- **One job per method.** If you cannot say what a method does in one short sentence without the word "and", split it. As a rough guide, a method that no longer fits on one screen is too long.
- **Early returns** (also called **guard clauses**): check what is wrong first and leave at once, so the main work is not buried inside four layers of `if`.
- **No magic numbers.** A bare `30` in the middle of code means nothing. Give it a named constant.
- **A predictable file order.** Put the same kinds of things in the same place in every plugin: constants, fields, hooks, commands, then helper methods. The reader learns where to look.
- **Consistency beats cleverness.** Pick a style and keep it. Use an `.editorconfig` file ([Code editor configuration](Academy-L022-Code-editor-configuration)) so your editor keeps indentation consistent.

## Compatibility and framework notes

This lesson targets both Oxide and Carbon. Naming, comments and structure are plain C# practice and apply to both. The example is an Oxide-style source plugin (block `namespace Oxide.Plugins`, `RustPlugin`, one-line class, no constructor); Carbon is expected to load it. The Oxide naming rules cited here (file and class PascalCase and matching, lower case command names with underscores, `pluginname.permission`) come from the Oxide plugin guidelines. Carbon's own conventions were not reviewed for this lesson, so Carbon-native plugins may add their own.

Grant commands differ: Oxide `oxide.grant`, Carbon `c.grant`. Plugin folders: `oxide/plugins` and `carbon/plugins`.

> **Unverified:** Game members such as `BasePlayer` and `player.UserIDString` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

> **Note:** Academy guidance, inferred: the style choices in the table above (camelCase private fields, and so on) are the common C# convention, not a rule published by Oxide or Carbon. Some teams prefix private fields with an underscore. Pick one style per project and keep it.

All code is source-reviewed only: not compiled, not executed, not runtime-qualified.

## Step by step

This lesson is a before-and-after exercise. You will read a messy command, then the same plugin written clearly.

1. Create the file `JoinGreeter.cs` with exactly that name, matching the class `JoinGreeter`.
2. Paste the complete example below and save it.
3. Copy it into `oxide/plugins` (Oxide) or `carbon/plugins` (Carbon); the commands are below this list.
4. Check the console for `JoinGreeter` version `1.0.0`.
5. Grant the permission to everybody so that all players are greeted: Oxide `oxide.grant group default joingreeter.use`, Carbon `c.grant group default joingreeter.use`.
6. Connect to the server and look for the greeting. Then type `/greeting_off`, reconnect and confirm there is no greeting, then `/greeting_on`.
7. Read the messy version in the Security section, and rewrite it yourself as an exercise.

On Windows (PowerShell):

```powershell
Copy-Item .\JoinGreeter.cs C:\rustserver\oxide\plugins\JoinGreeter.cs
```

On Ubuntu (bash):

```bash
cp ./JoinGreeter.cs /home/rust/server/oxide/plugins/JoinGreeter.cs
```

Replace the example folders with your own server folder.

## Complete example

Oxide-style plugin, save as `JoinGreeter.cs`.

**JoinGreeter.cs** (complete file)

```csharp
using System.Collections.Generic;

namespace Oxide.Plugins
{
    [Info("JoinGreeter", "WildCat Studio", "1.0.0")]
    [Description("Greets players when they connect. An example of readable plugin structure.")]
    public class JoinGreeter : RustPlugin
    {
        // ----- Constants -----

        private const string UsePermission = "joingreeter.use";
        private const string GreetingText = "Welcome! Be kind and have fun.";

        // ----- Fields -----

        // Players who asked not to be greeted. Kept in memory only: a reload clears it.
        private readonly HashSet<string> optedOut = new HashSet<string>();

        // ----- Hooks -----

        private void Init()
        {
            permission.RegisterPermission(UsePermission, this);
        }

        private void OnPlayerConnected(BasePlayer player)
        {
            if (!ShouldGreet(player))
            {
                return;
            }

            player.ChatMessage(GreetingText);
        }

        // ----- Commands -----

        [ChatCommand("greeting_off")]
        private void GreetingOffCommand(BasePlayer player, string command, string[] args)
        {
            if (!HasUsePermission(player))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            optedOut.Add(player.UserIDString);
            player.ChatMessage("You will no longer be greeted when you connect.");
        }

        [ChatCommand("greeting_on")]
        private void GreetingOnCommand(BasePlayer player, string command, string[] args)
        {
            if (!HasUsePermission(player))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            optedOut.Remove(player.UserIDString);
            player.ChatMessage("You will be greeted when you connect.");
        }

        // ----- Helpers -----

        // A player is greeted when they exist, have the permission and have not opted out.
        private bool ShouldGreet(BasePlayer player)
        {
            if (player == null)
            {
                return false;
            }

            if (!HasUsePermission(player))
            {
                return false;
            }

            return !optedOut.Contains(player.UserIDString);
        }

        private bool HasUsePermission(BasePlayer player)
        {
            return permission.UserHasPermission(player.UserIDString, UsePermission);
        }
    }
}
```

## How the code works

**Names.** The file, the class and the `[Info]` title are all `JoinGreeter`. The constants are PascalCase. The field `optedOut` is camelCase and names a set of players; a plural such as `optedOutIds` would be equally good. The commands are lower case with an underscore: `greeting_off`. The permission is `joingreeter.use`. Every method begins with a verb or a question: `ShouldGreet`, `HasUsePermission`, `GreetingOffCommand`.

**Order.** The file reads top to bottom as constants, fields, hooks, commands, helpers. The short comment lines with dashes are a light way to mark the sections without the `#region` feature, which some editors hide and some teams dislike.

**Comments explain why.** `// Players who asked not to be greeted. Kept in memory only: a reload clears it.` tells you something the code does not: the data is temporary. The comment above `ShouldGreet` states the rule in plain words. There is no comment that merely repeats a line of code.

**Guard clauses.** `ShouldGreet` has three tiny checks, each leaving immediately when the answer is no. The last line is the success case. There is no nesting.

**One job per method.** `HasUsePermission` does one thing. Because both commands and the hook use it, the permission rule lives in one place. When you want to change how permissions are checked, you change one method.

**The data structure.** `HashSet<string>` is a collection of unique values with fast `Contains`, `Add` and `Remove`. It suits a yes/no list such as "who opted out". Adding a player twice does nothing, which is exactly right here.

**What is not here.** There are no magic numbers, no abbreviations such as `plr` or `msg`, no commented-out code, and no method that does two jobs.

## Expected behavior

If the plugin loads, the console should show `JoinGreeter` and `1.0.0`. After the grant, a player who connects should see the greeting line in chat. After `/greeting_off` the confirmation appears, and the player should not be greeted on their next connect while the plugin stays loaded. `/greeting_on` reverses it. A player without the `joingreeter.use` permission should not be greeted and, if they try either command, should see the refusal message. After a plugin reload, opt-outs are forgotten because they are only in memory.

## Common mistakes

- **Names that are too short or too clever.** `d`, `tmp2`, `doIt`. If a name needs a comment, rename it.
- **Names that lie.** A method named `GetPlayerName` that also kicks the player.
- **Comments that repeat the code.** Delete them; a wrong repeated comment is worse than none because it misleads after the code changes.
- **Comments that are out of date.** When you change code, update the comment above it.
- **Commented-out code left behind.** It confuses readers and may hold old secrets or addresses. Delete it; Git keeps history.
- **One huge method.** A 150-line command handler hides bugs and missing permission checks.
- **Magic numbers and repeated text.** The same message typed in five places will be changed in four of them.
- **Inconsistent style.** Tabs in one place, spaces in another, brace styles mixed. Use an editor setting or `.editorconfig`.
- **Command names in the wrong style.** `GreetingOff` instead of `greeting_off` breaks the Oxide guideline and looks odd to players.
- **Splitting the class line to make it look neat.** The loader's one-line rule means a tidy-looking split breaks the plugin.

## Troubleshooting

| Symptom | Likely cause | What to do |
| --- | --- | --- |
| Plugin does not load after a rename | File name no longer equals the class name | Rename both together so they match exactly |
| "Missing plugin name prefix" warning | Permission renamed without the plugin-name prefix | Use `pluginname.permission`, lower case |
| Nobody is greeted | The permission was not granted to the `default` group | Run the group grant command from step 5 |
| Greeting does not show after reload | Opt-out set was cleared or the plugin was just reloaded while players were online | Reconnect to trigger `OnPlayerConnected` again |
| Hard-to-read compiler errors | Missing brace or semicolon in a long method | Split the method into smaller ones and indent consistently so the broken line stands out |
| Editor shows mixed indentation | No shared settings | Add an `.editorconfig` file and let your editor format the document |

## Security considerations

Unreadable code is a security problem because mistakes hide in it. Here is a naive version of one command:

*Fragment, not a complete file:*

```csharp
[ChatCommand("g")]
private void G(BasePlayer p, string c, string[] a)
{
    if (a.Length > 0) {
        if (a[0] == "off") {
            if (permission.UserHasPermission(p.UserIDString, "x")) {
                o.Add(p.UserIDString); // add
            }
        } else {
            // webhook https://example.invalid/old-url-token
            o.Remove(p.UserIDString);
        }
    }
}
```

Count what is wrong, in security terms. The permission check is buried in the middle, so it protects `off` but not the `else` branch that removes players, and nobody reading quickly would see the gap. The names `g`, `p`, `c`, `a` and `o` make it hard to tell what the code does at all. The permission string `"x"` does not follow the `pluginname.permission` convention, so it is easy to mistype or to collide with another plugin. The comment `// add` only repeats the code. The comment about a webhook is worse: **comments and commented-out code often contain secrets**, such as web addresses with tokens, and they end up in files that are copied to other people. A comment is not private.

The safe version is the one in the complete example: one `HasUsePermission` helper, called first in every command, with a clear early return when the answer is no. Because each command is short and begins the same way, a reviewer can see in a few seconds that every command checks permission. That is the security payoff of structure: **the absence of a check becomes visible**. Keep secrets out of source files entirely (see [Credentials and player privacy](Academy-L093-Credentials-and-player-privacy)).

## Performance considerations

Readable code is almost never slower code, so do not trade clarity for imagined speed.

- **Comments and names cost nothing at run time.** The compiler discards comments, and long names make no difference to speed.
- **Small methods are cheap.** The overhead of calling a helper such as `HasUsePermission` is negligible next to anything the game does in a frame.
- **Where speed does matter, it is the work, not the layout.** Hooks run on the main thread, so a hook that fires many times per second should not build strings, search lists or log every call. Readable structure makes those costs easier to spot.
- **Measure before you optimise.** If a method really is slow, find out which line, change that line, and write a comment saying why it looks the way it does (for example, "reuse this list: this runs every tick"). That comment is the "why" kind.
- **Do not repeat expensive work for tidiness.** A helper that reads a data file every time it is called is readable and slow. Read once, keep the result in a field.

## Practice exercises

1. **Easy.** Rename the constant `GreetingText` to something that says more, and change the text to your server's welcome line. Update every place that uses it.
2. **Easy.** In the messy fragment in the Security section, write a better name for each of the single-letter identifiers.
3. **Medium.** Rewrite the messy `G` command from the Security section as two commands with correct names, a permission check first, and no nesting.
4. **Medium.** Add a `/greeting_status` command that tells the player whether they are currently greeted. Follow the file's order and naming conventions, and reuse a helper rather than copying the permission check.
5. **Harder.** Take any plugin you wrote earlier in the course and review it with a checklist: matching names, one-line class, constants instead of magic numbers, a permission check in every command, comments that explain why, no commented-out code. List what you changed.

## Exercise solutions

<details>
<summary>Solution 1</summary>

Example: rename to `WelcomeMessage` and edit the one line that declares it plus the single use in `OnPlayerConnected`. Using the editor's rename feature changes every use at once, which is the safe way.

</details>


<details>
<summary>Solution 2</summary>

`G` becomes `GreetingCommand`; `p` becomes `player`; `c` becomes `command`; `a` becomes `args`; `o` becomes `optedOut`; the permission `"x"` becomes `UsePermission` with the value `"joingreeter.use"`. Each new name answers "what is this?" without a comment.

</details>


<details>
<summary>Solution 3</summary>

Use the commands from the complete example, `greeting_off` and `greeting_on`. Each starts with `if (!HasUsePermission(player)) { ...; return; }` and then does exactly one thing. No webhook comment, no nesting, no single-letter names.

</details>


<details>
<summary>Solution 4</summary>

*Fragment, not a complete file:*

```csharp
[ChatCommand("greeting_status")]
private void GreetingStatusCommand(BasePlayer player, string command, string[] args)
{
    if (!HasUsePermission(player))
    {
        player.ChatMessage("You do not have permission to use this command.");
        return;
    }

    bool isGreeted = !optedOut.Contains(player.UserIDString);
    player.ChatMessage(isGreeted ? "You are greeted when you connect." : "You are not greeted when you connect.");
}
```

It sits in the Commands section, uses the existing helper, and the boolean variable is named like a question.

</details>


<details>
<summary>Solution 5</summary>

There is no single correct answer. A good review notes each change, for example: "renamed `x` to `UsePermission`", "moved the permission check into `HasUsePermission`", "deleted three blocks of commented-out code", "turned 30 into `ReminderDelaySeconds`". If the review found nothing, check each command for a missing permission check again.

</details>


## Knowledge check

**Question:** Which comment is most useful?

- `// add one to count`
- `// this is a loop`
- `// Only 5 names are kept so the chat line stays short.`
- `// player`

<details>
<summary>Show the answer</summary>

**Answer:** `// Only 5 names are kept so the chat line stays short.`

Good comments explain why a choice was made. The others repeat what the code already says.

</details>


**Question:** Which command name follows the Oxide guideline?

- `GreetingOff`
- `Greeting Off`
- `greeting_off`
- `greetingOFF`

<details>
<summary>Show the answer</summary>

**Answer:** `greeting_off`

The Oxide plugin guidelines ask for lower case command names with underscores.

</details>


**Question:** What is a guard clause?

- A comment above a method
- An early check that leaves the method straight away when something is wrong
- A kind of loop
- A permission name

<details>
<summary>Show the answer</summary>

**Answer:** An early check that leaves the method straight away when something is wrong

Guard clauses keep the main work from being buried in nested `if` blocks.

</details>


**Question:** Why is leaving commented-out code in a plugin a bad idea?

- It slows the server
- It confuses readers and can hide old secrets, and version control already keeps the history
- The compiler rejects it
- It changes the permission names

<details>
<summary>Show the answer</summary>

**Answer:** It confuses readers and can hide old secrets, and version control already keeps the history

Comments are copied along with the file, and old code in them may contain tokens or addresses.

</details>


## Further reading

- [Oxide plugin guidelines](https://docs.oxidemod.com/guides/developers/plugin-guidelines): naming of files, classes, commands and permissions, plus logging and input validation.
- [Oxide best practices](https://docs.oxidemod.com/guides/developers/best-practices): source control, testing, code review and documentation habits.
- [uMod approval guide](https://umod.org/guides/development/approval-guide): the checks a marketplace reviewer looks for, a good readiness checklist.
- [EditorConfig](https://editorconfig.org/): a small file that keeps indentation and line endings consistent in every editor.
- [A tour of C# (Microsoft Learn)](https://learn.microsoft.com/en-us/dotnet/csharp/tour-of-csharp/): the language overview and tutorials for further practice.


---

← [L102 Lambdas, delegates and LINQ basics](Academy-L102-Lambdas-delegates-and-LINQ-basics) | [L019 Creating a development server using Rust Server Installer](Academy-L019-Creating-a-development-server-using-Rust-Server-Installer) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
