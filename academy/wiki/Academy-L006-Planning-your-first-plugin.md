[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L006 Planning your first plugin

| | |
| --- | --- |
| Module | 1 · Introduction to Rust modding |
| Level | Beginner |
| Time | About 25 minutes |
| Framework | General |

**What you will learn**

- Turn a plugin idea into a one-sentence purpose with a clear scope
- Choose a framework target, file name, command names and permission names before writing code
- Identify at least three ways a plugin could be abused or fail, and plan for them
- Write a short test checklist for a plugin
- Read a very small complete plugin and match each part to a line of the plan

**Before you start**

- [L001 What is a Rust server plugin?](Academy-L001-What-is-a-Rust-server-plugin)
- [L003 Understanding Oxide and uMod terminology](Academy-L003-Understanding-Oxide-and-uMod-terminology)
- [L004 Understanding Carbon](Academy-L004-Understanding-Carbon)
- [L005 Plugins versus extensions versus client modifications](Academy-L005-Plugins-versus-extensions-versus-client-modifications)


## In plain English

Most beginners open an editor and start typing. A plugin written that way is usually harder to finish, harder to fix and easier to abuse than one that began with half an hour of planning. This lesson gives you a **planning worksheet**: a short list of questions to answer in plain words before you write a single line of C#. It is the last lesson in Module 1, so it also brings together the ideas from L001 to L005 into one habit.

A **plan** here is not a long document. It is one page that answers:

- What is the plugin **for**, in one sentence?
- Who uses it: players, moderators, administrators?
- Which framework and dialect does it target?
- What is it **called**, and what will its files, commands and permissions be called?
- What does it do when something happens (hooks) and when someone types something (commands)?
- What does an administrator need to **configure**?
- What must it **remember** between restarts?
- What could go wrong, or be abused?
- How will you **test** it?
- What is **not** part of version 1?

The last question is the most important. A plugin with a clear edge gets finished.

### The words you will use in a plan

A few terms from earlier lessons come back here, and two new ones appear.

- A **command** is text a player types, for example `/hello`, that makes the plugin do something.
- A **permission** is a named right, such as `helloplan.use`, that an administrator can grant to a player or a group. The plugin checks for it before it acts.
- A **configuration file** holds settings an administrator may change without touching code. A **data file** holds information the plugin has to remember, such as which players already claimed a reward.
- An **abuse case** (new) is a way someone could misuse a feature on purpose, such as a player repeating a command a thousand times.
- A **test checklist** (new) is a list of things you will try after loading the plugin, with the result you expect for each.

## Compatibility and framework notes

This lesson targets **both frameworks** with an Oxide-style plugin, the form from [L003](Academy-L003-Understanding-Oxide-and-uMod-terminology) that [L004](Academy-L004-Understanding-Carbon) describes as running on Carbon too. The plan format works for any plugin.

| Plan item | Oxide | Carbon |
| --- | --- | --- |
| Namespace | `Oxide.Plugins` | `Oxide.Plugins` (Oxide-style) or `Carbon.Plugins` (Carbon-only) |
| Base class | `RustPlugin` | `RustPlugin` (or `CarbonPlugin`) |
| Plugins folder | `oxide/plugins` | `carbon/plugins` |
| Reload command | `oxide.reload HelloPlan` | `c.reload HelloPlan` |
| Grant command | `oxide.grant user <name> helloplan.use` | `c.grant user <name> helloplan.use` |

The worked plugin at the end of this lesson is **source-reviewed only: not compiled, not executed, not runtime-qualified**, for either framework.

> **Unverified:** that the example runs unchanged on Carbon. Carbon says Oxide-style plugins work in the common case. Its beginner tutorial also says to use the Oxide namespace for a plugin that must run on both frameworks. Carbon's first-plugin examples show no `using` directives, which this lesson's file also omits; whether Carbon adds default usings itself is inferred, not confirmed.

> **Unverified:** Game members such as `BasePlayer`, `player.UserIDString`, `player.displayName` and `player.ChatMessage` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

## Step by step

Do the planning on paper or in a plain text file. The numbered steps are the questions. The worksheet is first given empty; the next section fills one in.

1. **Create a folder for your plans, outside the server folder.** Keeping plans outside the server means you will not lose them when the server is reinstalled, and no one can download them from it.

On Windows (PowerShell):

```powershell
New-Item -ItemType Directory -Force "$HOME\plugin-plans" | Out-Null
New-Item -ItemType File "$HOME\plugin-plans\MyFirstPlugin-plan.txt"
```

On Ubuntu (bash):

```bash
mkdir -p ~/plugin-plans
touch ~/plugin-plans/MyFirstPlugin-plan.txt
```

2. **Paste in the empty worksheet** and keep it open while you read on.

```text
PLUGIN PLAN
===========
1. Purpose (one sentence):
2. Users (players / moderators / administrators):
3. Framework and dialect:            [ ] Oxide-style (runs on both)  [ ] Carbon-native
4. Name (file name = class name):
5. Commands (lowercase, underscores): 
6. Permissions (pluginname.action):
7. Hooks it listens to:
8. Settings an admin may change:
9. Data it must remember:
10. Messages players will see:
11. Abuse cases and failure cases:
12. Test checklist:
13. Version 1 does NOT include:
14. Licence and version:
```

3. **Write the purpose (item 1).** One sentence, verb first, with no "and". "Greet players who are allowed to, when they type a command." If you need "and", you have two plugins. Write the second one down in item 13.

4. **Name the users (item 2).** Players, moderators or administrators? The answer decides whether you need a permission at all. A command for everyone is still a decision, made on purpose, not by omission.

5. **Choose framework and dialect (item 3).** Unless you need a Carbon-only feature, choose the Oxide-style dialect: `namespace Oxide.Plugins`, base class `RustPlugin`. Write down the reason.

6. **Choose the name (item 4).** The plugin name is used as the **class name** and as the **file name**. Both must be identical, and the Oxide plugin guidelines ask for PascalCase (capital letter at the start of each word, no spaces). `HelloPlan` gives `HelloPlan.cs` and `public class HelloPlan : RustPlugin`. Pick a name that says what it does. Avoid a name already used by a popular plugin, to avoid confusion.

7. **Name the commands (item 5).** Oxide's guidelines say command names are lowercase with underscores, for example `daily_reward`. Keep them short and obvious. Check that the name does not collide with a command another plugin or the game already uses. Lesson L105 covers this in depth.

8. **Name the permissions (item 6).** The convention is the plugin name in lowercase, a dot, and an action: `helloplan.use`, `helloplan.admin`. Oxide logs a warning, "Missing plugin name prefix", if the name does not begin with the plugin's lower-case name and a dot. Plan one permission per kind of action. Do not plan one permission that unlocks everything.

9. **List hooks (item 7).** For each thing you want to react to, write the hook name. If you do not know the name, write the event in words ("when a player connects") and look it up later (Module 5). Prefer rarely fired hooks.

10. **List settings and data (items 8 and 9).** Settings are things an administrator chooses and might change (the greeting text). Data is things the plugin learns (who has claimed what). If an item changes while the server runs, it is data, not a setting.

11. **Write the messages (item 10).** Draft the exact text players will see. Writing it now tells you whether the plugin is clear. Later lessons move such text into language files so it can be translated.

12. **Write abuse and failure cases (item 11).** Ask five questions: What if a player runs the command many times? What if a player has no permission? What if the arguments are missing or wrong? What if the server is shutting down or the player has already disconnected? What does the plugin do if its data file is damaged? Write at least three.

13. **Write the test checklist (item 12).** Each line has an action and an expected result. "A player without `helloplan.use` types `/hello`: sees a refusal, nothing else happens."

14. **Cut scope (item 13).** Write what version 1 will not do. This protects your first plugin from growing out of reach.

15. **Record the licence and version (item 14).** Your plugin's version starts at `0.1.0` and increases with each release (three numbers: major, minor, patch). For licence, the Academy suggests MIT or a similar permissive licence for your own code; see L004's licence discussion for why this matters if you plan to share it.

## Complete example

First, the **filled worksheet**, the plan for the plugin below.

```text
PLUGIN PLAN
===========
1. Purpose: Greet a player by name when they type /hello and are allowed to.
2. Users: Players who an administrator has granted the permission to.
3. Framework and dialect: Oxide-style (namespace Oxide.Plugins, RustPlugin). Runs on Oxide;
   Carbon says it should work too.
4. Name: HelloPlan  ->  HelloPlan.cs  /  public class HelloPlan : RustPlugin
5. Commands: /hello
6. Permissions: helloplan.use
7. Hooks: Init (register the permission), OnServerInitialized (print one line to the console)
8. Settings: none in version 1
9. Data: none in version 1
10. Messages: "Hello, <name>!"  and  "You do not have permission to use this command."
11. Abuse and failure cases:
    - No permission -> refuse politely, do nothing else.
    - Command spammed -> harmless in version 1 (one short message); add a cooldown in a later lesson.
    - Player name contains odd characters -> it is only echoed back to that same player.
12. Test checklist:
    - Plugin loads, console prints one line.
    - Player without permission types /hello -> refusal message.
    - Admin grants helloplan.use, player types /hello -> greeting with their name.
    - Revoke the permission, type /hello -> refusal again.
    - Reload the plugin -> still works.
13. Version 1 does NOT include: configurable text, cooldown, saved data, translations.
14. Licence and version: MIT (my choice); version 0.1.0
```

Second, **the plan made real**: a tiny plugin that matches the sheet line by line. Save it as `HelloPlan.cs`. It is original code, written for this lesson, and has not been compiled or run.

**HelloPlan.cs** (complete file)

```csharp
namespace Oxide.Plugins
{
    [Info("HelloPlan", "Your Name", "0.1.0")]
    [Description("Greets players who have permission, as the plan describes.")]
    public class HelloPlan : RustPlugin
    {
        private const string UsePermission = "helloplan.use";

        private void Init()
        {
            permission.RegisterPermission(UsePermission, this);
        }

        private void OnServerInitialized()
        {
            Puts("HelloPlan is ready. Grant helloplan.use to allow /hello.");
        }

        [ChatCommand("hello")]
        private void HelloCommand(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, UsePermission))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            player.ChatMessage("Hello, " + player.displayName + "!");
        }
    }
}
```

To try it, still source-reviewed only, so treat the outcome as an expectation:

1. Save the file as `HelloPlan.cs` in `oxide/plugins` (Oxide) or `carbon/plugins` (Carbon).
2. Watch the console for the load message.
3. Grant the permission to yourself: `oxide.grant user <your name or ID> helloplan.use` on Oxide, or `c.grant user <your name or ID> helloplan.use` on Carbon.
4. Type `/hello` in chat.

See the [Hello World project](Academy-P01-Hello-World) for the course's full first project.

## How the code works

The code is short enough to read line by line. Each part answers a line of the plan.

1. `namespace Oxide.Plugins` and the braces opened right after it put the whole file in Oxide's namespace, in the block form L003 recommended. The closing brace at the very end closes it. Plan item 3.
2. `[Info("HelloPlan", "Your Name", "0.1.0")]` is an **attribute** (a label in square brackets). It carries the title, the author and the version. Replace the author with your name. The version is three numbers separated by dots. Plan items 4 and 14.
3. `[Description("...")]` is another attribute holding a one-sentence description. It is optional, but good practice.
4. `public class HelloPlan : RustPlugin` is the **class** declaration, all on one line. `public` means other code may see it; `class` starts a named bundle of code; `HelloPlan` is the name, which must equal the file name; `: RustPlugin` says that this class builds on the Rust plugin base class from Oxide. There is no constructor, as Oxide requires. Plan item 4.
5. `private const string UsePermission = "helloplan.use";` makes a **constant**: a named value that cannot change. `string` means text. Putting the permission name in one place means you cannot misspell it in the second place you use it. Plan item 6.
6. `private void Init()` is a **method**: a named block of instructions. `void` means that it gives nothing back. Oxide calls `Init` when the plugin starts. Inside, `permission.RegisterPermission(UsePermission, this);` tells the permission system that this plugin owns the permission. `permission` is provided to every Oxide plugin; `this` means "this plugin". Plan items 6 and 7.
7. `private void OnServerInitialized()` is a hook. Oxide calls it once the server has finished starting (and also when the plugin is reloaded on a running server). `Puts("...")` writes one line to the server console. Plan items 7 and 10.
8. `[ChatCommand("hello")]` is an attribute that says: when a player types `/hello`, run the method below. Plan item 5.
9. `private void HelloCommand(BasePlayer player, string command, string[] args)` is the command method. It receives the **player** who typed (a `BasePlayer`, the game's own player object), the **command** text, and `args`, the words after the command (a list of text values; this plugin ignores them).
10. The `if` statement asks a yes-or-no question. In `player.UserIDString` the dot means "belonging to": `UserIDString` is the player's Steam ID written as text, and the permission system identifies players by that text. `permission.UserHasPermission(player.UserIDString, UsePermission)` returns `true` if the player has the right. The exclamation mark `!` turns it round: "if the player does **not** have permission". Inside the braces the plugin tells the player off and `return;` leaves the method at once, so nothing below runs. This is the plan's abuse case 1.
11. `player.ChatMessage("Hello, " + player.displayName + "!");` joins three pieces of text with `+` and sends the result to that one player. Because the message is sent only to the person who typed, a strange character in a name cannot affect anyone else. Plan items 10 and 11.

## Expected behavior

If the plugin loads, you should expect:

- A console line announcing that the plugin loaded, with title and version (Oxide's documented form is a line like `[Oxide] Loading plugin "HelloPlan" v0.1.0`).
- The line `HelloPlan is ready. Grant helloplan.use to allow /hello.` in the console once the server has finished starting, or right after a reload on a running server.
- A player without the permission who types `/hello` sees a refusal and nothing else happens.
- After the permission is granted, `/hello` shows `Hello, <their name>!` to that player only.
- After the permission is revoked, `/hello` refuses again.
- If the file does not compile, the plugin is not loaded and the console shows the error and, in most cases, a line number.

These are expectations from reading documentation. They are not observations from a server.

## Common mistakes

- **File name differs from the class name.** `Hello.cs` containing `class HelloPlan` is rejected by the loader.
- **Class declaration split over two lines.** The loader scans for a single-line declaration ending in a type whose name ends in `Plugin`.
- **Wrong namespace.** `uMod.Plugins` is rejected by Oxide (L003); `Carbon.Plugins` needs Carbon.
- **A constructor in the main class.** Oxide refuses to load a plugin whose main class has one.
- **Forgetting to grant the permission.** The most common "it does nothing" cause. A player without the permission only sees the refusal.
- **Misspelling the permission name in one place.** The constant prevents this; a second string typed by hand does not.
- **Changing the permission name after granting it.** Existing grants stay attached to the old name. Choose names before you grant.
- **Missing semicolon or brace.** Each statement ends in `;`, and every opening brace needs a closing one.
- **Skipping the plan's last line.** Without "version 1 does not include", the plugin keeps growing.

## Troubleshooting

| Symptom | Likely cause | What to do |
| --- | --- | --- |
| Nothing happens when you save the file | Wrong folder, or the framework is not running | Check `oxide/plugins` versus `carbon/plugins`; run `oxide.version` or `c.version` |
| Console shows a compile error | Typo, missing brace or semicolon | Read the first error; it names the file and a line number |
| Console says the file name must match the main class | Names differ | Rename the file or class so both read `HelloPlan` |
| `/hello` prints "Unknown command" | Plugin not loaded, or wrong chat prefix | Check the load message; the default chat command prefix is `/` |
| `/hello` always refuses | Permission not granted, or granted to a different name | Run the grant command again; check spelling |
| Warning about a missing plugin name prefix | Permission name does not start with `helloplan.` | Rename the permission to begin with the lower-case plugin name and a dot |
| Edits do not take effect | The file was not saved, or the watcher is off | Save again; reload with `oxide.reload HelloPlan` or `c.reload HelloPlan` |

## Security considerations

A plan is where most security is decided, because it is cheap to change on paper. Compare two plans for the same idea, "let players ask for items".

| | Naive plan | Safer plan |
| --- | --- | --- |
| Command | `/give <item> <amount>` for everyone | `/kit_starter` for players with `kits.use` |
| Amount | Whatever the player types | Fixed by an administrator in a settings file |
| Limits | None | One claim per player per day, stored as data |
| Permission | None | `kits.use` to claim; `kits.admin` to change the kit |
| Logging | None | One console line per claim |

The naive plan is unsafe for plain reasons. Whatever the player types is **untrusted input**: they could ask for a million of something, an item that should never be given, or a thousand repeats of the command. Nothing says no. The safer plan removes the player's control over the amount, adds a permission as the gate, and adds a limit so repetition does nothing.

For this lesson's tiny plugin the equivalent points are:

- **The permission is the gate.** The check happens inside the command method on every call, not once at start.
- **The command ignores `args`.** Because the plugin never reads the words after `/hello`, there is nothing in them to exploit. As soon as a plugin reads `args`, it must check them (a later lesson).
- **Do not put secrets in a plan file or plugin file.** Passwords, tokens and webhook addresses do not belong in either.
- **Admin-only does not mean safe.** A permission granted to the `default` group is a permission granted to everyone.

## Performance considerations

The plan already contains the main performance decisions.

- **Choose cheap hooks.** `OnServerInitialized` runs once. A hook that fires for every player on every game tick or every damage event runs thousands of times a minute. If your plan lists such a hook, write why it is needed and what the hook will do in the shortest possible time.
- **Do nothing in the command that needs waiting.** The `/hello` method does one permission check and one message, which is trivial. A plan that includes file reads, web requests or loops over every player should say so, so that you plan to make them cheap or limited.
- **No timers, no saved data.** This plugin creates nothing to clean up. Plans with timers must say where each timer is stopped; later lessons cover it.
- **Everything runs on the server's main thread.** Even a small plugin shares time with the game.

## Practice exercises

1. **Fill it in.** Copy the empty worksheet and fill in all 14 items for a plugin you would like: a rules command, a welcome message or a wipe-date announcement are good first choices.
2. **Spot the problems.** A plan says: "Players type /heal to restore their health. No permission. No limits. The plugin also adds a /tp command and a clan system." List at least four problems with it.
3. **Rewrite it.** Rewrite the plan in exercise 2 into a version-1 plan that has one purpose, a permission, an abuse case and a "does not include" line.
4. **Predict.** Without running anything, say what a player sees if `HelloPlan` is loaded and they type `/hello` before and after being granted `helloplan.use`.
5. **Extend the plan.** Change the plan for HelloPlan so the greeting text is a setting an administrator can change. Which plan items change? Do not write code.

## Exercise solutions

<details>
<summary>Solution 1</summary>

A good answer fills every item. Check these: the purpose has no "and", the file name equals the class name, the permission starts with the plugin name in lowercase and a dot, there are at least three abuse or failure cases, and "version 1 does not include" has at least one entry.

</details>


<details>
<summary>Solution 2</summary>

Problems: no permission, so everyone can heal at will; no limit, so repeated use makes players unkillable; the purpose is three things (heal, teleport, clans); `/tp` is a powerful command with no safeguards; no abuse cases and no tests; no version-1 boundary. A name collision with a command another plugin uses is also possible.

</details>


<details>
<summary>Solution 3</summary>

Example: "Purpose: let players with `healplan.use` restore their health when they are not in combat, at most once every five minutes. Permission: `healplan.use`. Abuse cases: spam (cooldown), no permission (refuse), a dead player (do nothing). Does not include: teleporting, clans, configurable cooldown." The exact limits are your choice; the structure is what matters.

</details>


<details>
<summary>Solution 4</summary>

Before the grant the player sees "You do not have permission to use this command." After the grant they see "Hello, <their display name>!". Nobody else sees either message.

</details>


<details>
<summary>Solution 5</summary>

Item 8 (settings) gains "greeting text". Item 10 (messages) now refers to the setting. Item 11 gains a failure case: the setting is empty or the file is damaged. Item 12 gains a test: change the setting and reload. Item 13 loses "configurable text". Item 14's version number would rise, for example to `0.2.0`.

</details>


## Knowledge check

**Question:** Why must a plan's purpose be one sentence without "and"?

- Because sentences with "and" are not allowed in C#
- Because an "and" usually means two plugins, and a single clear purpose is easier to finish and test
- Because the framework counts words
- Because players read it

<details>
<summary>Show the answer</summary>

**Answer:** Because an "and" usually means two plugins, and a single clear purpose is easier to finish and test

Scope control is the main point of the plan; extra ideas go into "does not include".

</details>


**Question:** Which permission name follows the convention for a plugin named `HelloPlan`?

- `HelloPlan`
- `use.helloplan`
- `helloplan.use`
- `hello plan`

<details>
<summary>Show the answer</summary>

**Answer:** `helloplan.use`

The convention is the plugin name in lower case, a dot, then the action. Oxide warns when the prefix is missing.

</details>


**Question:** What happens if `Hello.cs` contains `public class HelloPlan : RustPlugin` on Oxide?

- It loads normally
- The loader reports that the file name must match the main class and does not load it
- It loads as Hello
- The server restarts

<details>
<summary>Show the answer</summary>

**Answer:** The loader reports that the file name must match the main class and does not load it

Oxide requires the file name to equal the main class name.

</details>


**Question:** In HelloPlan, why does the command method end the method with `return;` inside the permission check?

- To restart the plugin
- To leave the method so that the greeting is not sent to a player without permission
- To grant the permission
- To save a file

<details>
<summary>Show the answer</summary>

**Answer:** To leave the method so that the greeting is not sent to a player without permission

Without `return`, the code below the check would run for everyone.

</details>


## Further reading

- [Oxide: my first plugin](https://docs.oxidemod.com/guides/developers/my-first-plugin): the official tutorial plugin, including permission registration and a chat command.
- [Oxide plugin guidelines](https://docs.oxidemod.com/guides/developers/plugin-guidelines): naming rules, validation, logging and versioning advice.
- [Oxide: installing plugins](https://docs.oxidemod.com/guides/owners/install-plugins): the folder and the load message.
- [Oxide owner commands](https://docs.oxidemod.com/guides/owners/commands): `oxide.load`, `oxide.unload` and `oxide.reload`.
- [Carbon: creating your first plugin](https://carbonmod.gg/devs/creating-your-first-plugin): the Carbon version of the minimal plugin.
- [Carbon: commands](https://carbonmod.gg/devs/features/commands): how Carbon declares and protects commands.


---

← [L005 Plugins versus extensions versus client modifications](Academy-L005-Plugins-versus-extensions-versus-client-modifications) | [L007 C# syntax](Academy-L007-C-syntax) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
