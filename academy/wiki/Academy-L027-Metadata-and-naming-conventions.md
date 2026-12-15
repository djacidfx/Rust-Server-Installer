[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L027 Metadata and naming conventions

| | |
| --- | --- |
| Module | 4 · Your first plugins |
| Level | Beginner |
| Time | About 25 minutes |
| Framework | Oxide |

**What you will learn**

- Fill in the Info and Description attributes correctly, with a three-part version number
- Choose names for the file, class, command and permission that follow the Oxide guidelines
- Explain what the loader does when a name or attribute is wrong
- Update the version number and keep a changelog when a plugin changes

**Before you start**

- [L026 Creating an empty plugin](Academy-L026-Creating-an-empty-plugin)
- [L018 Attributes, namespaces and access modifiers](Academy-L018-Attributes-namespaces-and-access-modifiers)
- [L108 Writing readable code: naming, comments and structure](Academy-L108-Writing-readable-code-naming-comments-and-structure)


## In plain English

Every plugin carries a small label that tells the server and the people who run it what the plugin is. This label is called **metadata**: data about the plugin rather than data the plugin uses. In an Oxide plugin the metadata lives in two **attributes** (labels in square brackets above the class): `Info` and `Description`.

Names are the second half of the lesson. A plugin has several names that all have to agree or follow a pattern: the file name, the class name, the chat command, the permission and the version number. If you choose them carelessly, the server refuses the plugin, warns you, or two plugins quietly fight over the same command. If you choose them well, an administrator who has never seen your code can guess how to use it.

Think of it as the label on a tool in a workshop. The label does not change what the tool does, but without it nobody knows what it is for, who made it, or whether this is the old model or the new one.

You will use this lesson in every plugin from now on. Make the habits automatic now, while the examples are small.

## Compatibility and framework notes

This lesson targets **Oxide-style plugins** and applies to **Carbon** as well. Carbon's `InfoAttribute` and `DescriptionAttribute` take the same arguments as Oxide's, so a plugin written with them loads on either framework.

What is the same: the `[Info]` and `[Description]` shapes, the one-name rule for file and class, lowercase command names, and the `pluginname.permission` pattern.

What differs: Oxide logs a warning "Missing plugin name prefix" if a permission does not start with the plugin name and a dot, but still registers it. Carbon lowercases permission names and does not warn. Treat the prefix as a requirement anyway: it keeps your permission names unique and it is the course convention.

The word "uMod" is also the name of the community website and plugin directory, and of a separate plugin framework with its own guides. Those guides use `namespace uMod.Plugins` and a different base class. This course uses the Oxide dialect only, and Oxide rejects `namespace uMod.Plugins`.

> **Compatibility:** The course rules here come from the Oxide plugin guidelines. The uMod marketplace has additional submission rules (for example, an English default for messages and a three-part version); the Oxide guidelines and the uMod approval guide are separate documents, and whether the marketplace rules bind plugins that are not submitted there is not stated.

> **Unverified:** Everything here is source-reviewed only: not compiled, not executed, not runtime-qualified. Game members such as `BasePlayer` and `player.ChatMessage(...)` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

## Step by step

### 1. Decide the plugin name

Pick a name in **PascalCase**: every word starts with a capital letter and there are no spaces or dashes, for example `NamingDemo` or `WelcomeMessages`. This name becomes the file name (`NamingDemo.cs`) and the class name (`NamingDemo`). Choose something that describes the job, not your name.

### 2. Fill in the Info attribute

The attribute has three pieces of text in this order: the title shown to people, the author, and the version. Write the title as readable words if you like (`"Naming Demo"`), but keep the class and file name as one PascalCase word. The version must have three numbers separated by dots, such as `1.0.0`.

### 3. Add a Description

One sentence, plain language, saying what the plugin does for a server owner. Avoid marketing words.

### 4. Choose command and permission names

Command names are lowercase, and words are joined with underscores: `naming_demo`, not `NamingDemo` or `naming-demo`. A permission is the plugin name in lowercase, a dot, and an action: `namingdemo.use`. Register it in `Init` with `permission.RegisterPermission`.

### 5. Save, copy and load

Save the file as `NamingDemo.cs`, copy it to `oxide/plugins` (Carbon: `carbon/plugins`) as in [lesson L026](Academy-L026-Creating-an-empty-plugin), and read the load line in the console.

On Windows:

```powershell
Copy-Item .\NamingDemo.cs "C:\RustServer\oxide\plugins\NamingDemo.cs"
```

On Ubuntu:

```bash
cp ./NamingDemo.cs /home/rust/server/oxide/plugins/NamingDemo.cs
```

### 6. Grant the permission and test

Permissions are given from the server console. For Oxide, grant your own user the permission and then try the command in game chat:

```text
oxide.grant user YourSteamId namingdemo.use
```

On Carbon use `c.grant user YourSteamId namingdemo.use`. Replace `YourSteamId` with your own player id as you would for any permission; [lesson L046](Academy-L046-Granting-and-revoking-permissions) covers granting in detail.

### 7. Change the version when you change the plugin

Whenever you edit the plugin in a way another person could notice, raise the version. A bug fix changes the last number (`1.0.1`), a new feature the middle one (`1.1.0`), a change that breaks old configuration the first (`2.0.0`). This scheme is called **semantic versioning**.

## Complete example

This plugin does very little on purpose: it registers a permission, offers one command, and replies with its own metadata. It shows each naming rule in place.

**NamingDemo.cs** (complete file)

```csharp
namespace Oxide.Plugins
{
    [Info("Naming Demo", "YourName", "1.0.0")]
    [Description("Shows how plugin metadata and names fit together.")]
    public class NamingDemo : RustPlugin
    {
        // Permission name: lower-case plugin name, a dot, then the action.
        private const string UsePermission = "namingdemo.use";

        private void Init()
        {
            permission.RegisterPermission(UsePermission, this);
            Puts("Registered permission " + UsePermission);
        }

        // Command name: lower-case words joined with underscores.
        [ChatCommand("naming_demo")]
        private void NamingDemoCommand(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, UsePermission))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            player.ChatMessage("Plugin: Naming Demo, version 1.0.0.");
            player.ChatMessage("Class and file are both called NamingDemo.");
            player.ChatMessage("Command: /naming_demo, permission: " + UsePermission);
        }
    }
}
```

The next block is a **fragment**, a piece of a file, showing the same plugin with five typical naming mistakes. Do not copy it; read it and find them.

*Fragment, not a complete file:*

```csharp
[Info("naming demo", "YourName", "1")]
public class Naming_demo : RustPlugin
{
    private void Init()
    {
        permission.RegisterPermission("use", this);
    }

    [ChatCommand("Naming-Demo")]
    private void Cmd(BasePlayer player, string command, string[] args) { }
}
```

## How the code works

`namespace Oxide.Plugins` is the required box, as in the last lesson.

`[Info("Naming Demo", "YourName", "1.0.0")]`: the three texts are the title, the author and the version. The source of Oxide accepts a text version or a number; a text in the form `major.minor.patch` is the form it expects, and it warns about anything else. The title may contain spaces because it is only for display. The author is whatever name you want people to credit.

`[Description("...")]` is optional but the plugin guidelines ask for it.

`public class NamingDemo : RustPlugin` is the one-line class declaration. The name equals the file name.

`private const string UsePermission = "namingdemo.use";` creates a **constant**, a named value that can never change while the program runs. Putting the permission text in one constant means you write it once and cannot mistype it in the second place. `string` is the type for text.

`permission.RegisterPermission(UsePermission, this);` tells the permission system that this plugin owns a permission with that name. `permission` is a helper the base class gives you. The second argument `this` means "this plugin". The check inside Oxide compares the start of the name with the plugin name, ignoring capitals, and warns if the start is different.

`[ChatCommand("naming_demo")]` is an attribute on a method. It tells Oxide: when a player types `/naming_demo` in chat, call the method below. The method must take exactly three inputs in this order: the player (`BasePlayer`), the command word typed (`string command`), and the words after it (`string[] args`, an **array**, a numbered list of texts). We study commands properly in [the next lesson](Academy-L028-First-chat-command).

`permission.UserHasPermission(player.UserIDString, UsePermission)` returns `true` or `false`: does this player have the permission? `player.UserIDString` is the player's id as text. The `!` in front means "not", so the `if` block runs when the player lacks the permission, sends a message, and `return`s, which leaves the method early.

`player.ChatMessage(...)` sends one line of text to one player's chat window.

In the fragment, the problems are: the title and version (`"1"` is not three parts, so the loader warns), the class name `Naming_demo` that cannot match a sensible PascalCase file name, the permission `use` that lacks the plugin prefix and could collide with any other plugin's `use`, and the command `Naming-Demo` that has capitals and a dash instead of lowercase with underscores.

## Expected behavior

If the plugin loads you should see `Registered permission namingdemo.use` in the console, and the load line showing the title and version.

In game, a player without the permission who types `/naming_demo` should see the refusal line. After the permission is granted, the same command should print the three information lines. The console command `oxide.show perms` should list `namingdemo.use`. On Carbon, `c.show` exists, but the sources do not confirm that it accepts the `perms` word; check it on your server.

If you change the version number, save and reload, the new version should appear in the load line. The Oxide plugin guidelines say the version in `Info` should be updated with each change.

## Common mistakes

- **Version with two parts or a word.** `"1.0"` or `"final"` makes Oxide warn. Always use `major.minor.patch`.
- **File name differs from class name.** `Naming_Demo.cs` holding `NamingDemo`: the loader reports the mismatch. They must be the same, letter for letter.
- **Permission without prefix.** `"use"` instead of `"namingdemo.use"`. Oxide logs "Missing plugin name prefix". The permission still registers, but you lose the guarantee of uniqueness.
- **Uppercase or dashes in command names.** Convention is lowercase with underscores. A dash is easy to type in chat but makes the command look like a subtraction to readers of the code.
- **Copying another author's name or version.** Metadata is yours. Do not reuse someone else's title and author in a way that makes your plugin look like theirs.
- **Forgetting to bump the version.** Administrators use the version to know whether they run your fix. A plugin that changes behaviour under an unchanged version causes confusing support questions.
- **Editing the `Info` text but not the CHANGELOG.** The guidelines ask for a `CHANGELOG.md`, a plain text file listing changes per version.

## Troubleshooting

**A warning about the version.** Change the third argument of `Info` to three numbers separated by dots, save and reload.

**"Missing plugin name prefix".** Rename the permission so it starts with the lowercase plugin name and a dot. Then re-grant it: permission grants are stored by exact name, so the old name is not carried over.

**Permission granted but the command still refuses you.** Check the exact spelling in `oxide.show user YourSteamId`. Permission names are not case sensitive, but dots and letters must match. Also check you granted it to your own player id and not another.

**The command does nothing in chat.** Make sure you typed it with the slash prefix, `/naming_demo`, in the chat window, not in the F1 console. The default chat prefix is `/` in the Oxide configuration.

**Two plugins answer the same command.** Two plugins that use the same command name can interfere with each other, and which one wins is not covered by the sources this course uses. Search your `plugins` folder for the same name in another plugin and rename yours. [Lesson L105](Academy-L105-Designing-commands-names-help-text-and-conflicts) covers command conflicts.

## Security considerations

Metadata looks harmless, but it is read by humans who decide what to trust. **Naive:** a plugin titled "Admin Tools" by a well-known author that is really somebody else's file with a changed name. **Why unsafe:** administrators install by reputation; false metadata hides who is responsible and what the code does. **Safer:** use your own name, a description that says exactly what the plugin does, and list every command and permission in your plugin page or README so nothing is hidden.

Permissions are a security tool. **Naive:** a command that anyone can run because you did not register a permission, for example a command that heals players. **Why unsafe:** every player on the server can use it, including those you never meant to. **Safer:** register `pluginname.use`, check `UserHasPermission` at the start of the command, and give the permission only to the groups that should have it. [Lesson L045](Academy-L045-Permission-registration) goes further.

Never put secrets such as web hook addresses or passwords in `Info`, `Description` or in a command name. They are visible in the console and in plugin lists.

## Performance considerations

Attributes are read when the plugin loads, not on every command, so metadata costs nothing while the server runs. The permission check in the command is a quick lookup, but the command handler runs on the server's main thread, so keep it short.

One real cost is naming collisions. Two plugins that use the same chat command name can give confusing results (the exact behaviour is not documented in the sources used here); unique names avoid wasted work and bug reports. Keep the permission text in a constant so you never build the same string again and again.

## Practice exercises

1. Change `NamingDemo` so the title is `Tidy Names`, the version is `1.0.1`, and the console shows the new version on reload. Which parts of the file must stay the same?
2. Rewrite the five mistakes in the fragment so each follows the convention.
3. Add a second permission `namingdemo.admin` and a second command `naming_admin` that only people with it may use.
4. Write a `CHANGELOG.md` text with two entries, `1.0.0` and `1.0.1`, in plain language.
5. Look at three plugins on a plugin site you trust. For each, write down the title, author, version and one permission name, and decide whether it follows the pattern from this lesson.

## Exercise solutions

<details>
<summary>Solution 1</summary>

Change only the first and third `Info` arguments: `[Info("Tidy Names", "YourName", "1.0.1")]`. The class name `NamingDemo` and the file name `NamingDemo.cs` must stay equal to each other. The title may change freely because it is just display text.

</details>


<details>
<summary>Solution 2</summary>

Correct version of the fragment:

*Fragment, not a complete file:*

```csharp
[Info("Naming Demo", "YourName", "1.0.0")]
public class NamingDemo : RustPlugin
{
    private void Init()
    {
        permission.RegisterPermission("namingdemo.use", this);
    }

    [ChatCommand("naming_demo")]
    private void NamingDemoCommand(BasePlayer player, string command, string[] args) { }
}
```

The file must then be called `NamingDemo.cs`.

</details>


<details>
<summary>Solution 3</summary>

Add a constant `private const string AdminPermission = "namingdemo.admin";`, register it in `Init` with `permission.RegisterPermission(AdminPermission, this);`, and add a method marked `[ChatCommand("naming_admin")]` with the same three parameters. At the top of the method check `if (!permission.UserHasPermission(player.UserIDString, AdminPermission))`, send a refusal with `player.ChatMessage` and `return;`.

</details>


<details>
<summary>Solution 4</summary>

Example:

```text
# Changelog

## 1.0.1
- Renamed the title to Tidy Names.

## 1.0.0
- First version: registers namingdemo.use and the naming_demo command.
```

The newest entry goes first, and each entry is one plain sentence per change.

</details>


<details>
<summary>Solution 5</summary>

There is no single right answer. A good answer notes whether the permissions start with the plugin name and a dot, whether the version has three numbers, and whether commands are lowercase with underscores. Real plugins sometimes deviate; the exercise is about learning to notice.

</details>


## Knowledge check

**Question:** Which permission name follows the Oxide convention for a plugin called WelcomeMessages?

- Welcome.Use
- use
- welcomemessages.use
- WELCOME-MESSAGES-USE

<details>
<summary>Show the answer</summary>

**Answer:** welcomemessages.use

Permissions are the lowercase plugin name, a dot, then the action. Oxide warns when the prefix is missing.

</details>


**Question:** What must be true about the file name and class name?

- The file may have any name
- The class name may have spaces
- They must be identical, including capital letters
- The file name must be lowercase

<details>
<summary>Show the answer</summary>

**Answer:** They must be identical, including capital letters

The loader reports an error when the file name does not equal the main class name.

</details>


**Question:** Which version text is correct for Info?

- 1
- one point oh
- 1.2.0
- v1

<details>
<summary>Show the answer</summary>

**Answer:** 1.2.0

Oxide warns when the version is not major.minor.patch.

</details>


**Question:** Which command name follows the convention?

- ShowRules
- show-rules
- show_rules
- Show Rules

<details>
<summary>Show the answer</summary>

**Answer:** show_rules

Command names are lowercase with underscores; spaces and dashes break the pattern, and capitals are discouraged.

</details>


## Further reading

- [Oxide plugin guidelines](https://docs.oxidemod.com/guides/developers/plugin-guidelines) - the official naming, versioning and logging rules this lesson summarises.
- [Oxide attributes](https://docs.oxidemod.com/guides/developers/attributes) - the list of attributes including Info, Description and ChatCommand.
- [Oxide.CSharp source for Info and Description](https://github.com/OxideMod/Oxide.CSharp/blob/develop/src/CSharpPlugin.cs) - where the version warning and the missing Info error come from.
- [Oxide.Core permission library](https://github.com/OxideMod/Oxide.Core/blob/develop/src/Libraries/Permission.cs) - the code that warns about a missing plugin name prefix.
- [Carbon: creating your first plugin](https://carbonmod.gg/devs/creating-your-first-plugin) - Carbon's version of the same attributes.


---

← [L026 Creating an empty plugin](Academy-L026-Creating-an-empty-plugin) | [L028 First chat command](Academy-L028-First-chat-command) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
