[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L018 Attributes, namespaces and access modifiers

| | |
| --- | --- |
| Module | 2 · C# fundamentals |
| Level | Beginner |
| Time | About 35 minutes |
| Framework | General |

**What you will learn**

- Explain what an attribute is and read [Info], [Description] and [ChatCommand]
- Explain what a namespace and a using directive do, and why Oxide plugins use namespace Oxide.Plugins
- Choose between public, private, protected and internal for a member
- Keep a class's data private and expose only the methods other code needs

**Before you start**

- [L015 Methods, parameters and return values](Academy-L015-Methods-parameters-and-return-values)
- [L016 Classes, objects and inheritance](Academy-L016-Classes-objects-and-inheritance)


## In plain English

Three small ideas, one lesson. You have seen all of them in every plugin so far without a proper explanation: the square-bracket lines above a class or method, the `namespace` and `using` lines, and the words `public` and `private` in front of everything.

### Attributes: labels on your code

An **attribute** is a label you attach to a piece of code by writing it in square brackets just above it. The label does not change what the code does by itself. Instead, another program reads the label and treats the code differently. Think of the sticker on a box saying "fragile": the sticker does nothing, but the courier handles the box differently because of it.

Oxide reads the attributes in your file. The three you use every day:

- **`[Info("Title", "Author", "1.0.0")]`** sits above the plugin class. It gives Oxide the plugin's display title, the author's name and the version. It is required: according to Oxide's source code the loader fails with "Info attribute missing" if it is absent. The version should have three numbers separated by dots (`major.minor.patch`); the source warns when it does not. There is also a form that takes the version as a decimal number, but the three-number text form is the one to use. The attribute can take an optional setting `ResourceId`, which is a number linking the plugin to its page on a plugin site.
- **`[Description("Text")]`** sits above the class as well. It is a short sentence describing what the plugin does. It is optional but a good habit.
- **`[ChatCommand("name")]`** sits above a method. It tells Oxide: "when a player types `/name` in chat, call this method". The method's parameters must match what Oxide supplies for a Rust chat command: the player (a `BasePlayer`), the command text, and the arguments as a text array.

Other attributes you will meet later:

- `[ConsoleCommand("name")]` marks a method to run from the server console; its method takes a `ConsoleSystem.Arg`.
- `[PluginReference]` sits above a field of type `Plugin` and connects your plugin to another installed plugin.
- `[HookMethod("HookName")]` marks a method as the handler for a named hook.
- `[Command("name")]` and `[Permission("perm.name")]` are the attributes of the cross-game Covalence family used with `CovalencePlugin`. They are not part of the plain `RustPlugin` examples in this course.

An attribute can take **arguments** in parentheses. `[Info("Tips", "Me", "1.0.0")]` has three text arguments given in order. Some attributes also take **named** arguments written like `ResourceId = 1234`.

### Namespaces: folders for names

A **namespace** is a named container that groups related types, the way folders group files. It prevents two different things with the same name from colliding: two plugins could each have a class named `Config` as long as they live in different namespaces.

Your plugin sits inside `namespace Oxide.Plugins { ... }`. That is not decoration. The Oxide loader looks for your class under the full name `Oxide.Plugins.<ClassName>`, and the base class `RustPlugin` itself lives in the `Oxide.Plugins` namespace, which is why you can write `RustPlugin` and `Info` without any extra `using` line. The loader even refuses a file that says `namespace uMod.Plugins`, logging that it is a uMod plugin and not an Oxide plugin. Always write the block form `namespace Oxide.Plugins { ... }` with braces.

A **`using` directive** at the top of the file, such as `using System.Collections.Generic;`, imports a namespace so you can write `List<string>` instead of the long full name `System.Collections.Generic.List<string>`. Oxide's own namespaces follow the same pattern: `Oxide.Core` holds core features such as `Interface`; the Rust-specific parts live under `Oxide.Game.Rust`.

### Access modifiers: who may touch what

An **access modifier** is a word in front of a class, field or method that says who can use it:

| Word | Who can use it |
| --- | --- |
| `public` | Any code anywhere |
| `private` | Only code inside the same class (the default for members if you write nothing) |
| `protected` | The class itself and classes that inherit from it |
| `internal` | Code in the same compiled assembly (the same project or plugin build) |

The guiding rule is to **make things as private as you can**. Everything private is something you can change freely later without breaking other code, and something nobody else can misuse. Expose a method only when other code genuinely needs to call it.

## Compatibility and framework notes

This lesson targets both Oxide and Carbon, with these differences.

- `[Info]`, `[Description]` and `[ChatCommand]` are the Oxide `RustPlugin` forms described in the Oxide attributes guide and Oxide's source code. Carbon is expected to accept Oxide-style source plugins using them.
- Carbon also has its own native attributes. According to Carbon's own documentation and source, `[Permission]`, `[Group]`, `[AuthLevel]`, `[Cooldown]` (in milliseconds) and `[ProtectedCommand]` belong to Carbon's native dialect (`namespace Carbon.Plugins`, `CarbonPlugin`) and are not available on Oxide. They are not used in the example. (Oxide has its own `[Permission]` in the Covalence family, which is a different thing from Carbon's.)
- Never write `namespace uMod.Plugins` for Oxide. Do not copy code from the uMod framework guides; they describe a different API.
- Access modifiers, namespaces and `using` are plain C# and identical on both.

> **Unverified:** Game members such as `BasePlayer` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

> **Unverified:** The Oxide attributes guide and source list the attributes above, but this lesson did not test how each one behaves when misspelt or mis-parameterised on a live server. Check your console after every change.

All code is source-reviewed only: not compiled, not executed, not runtime-qualified.

## Step by step

1. Create a file called `TipBook.cs`. The class inside will be `TipBook`; the names must match exactly.
2. Paste the complete example below and save.
3. Copy it into `oxide/plugins` (Oxide) or `carbon/plugins` (Carbon). The commands are below this list.
4. In the console, find the load line. It should show the title and version from your `[Info]` attribute.
5. Grant yourself the permission: Oxide `oxide.grant user YourName tipbook.use`, Carbon `c.grant user YourName tipbook.use`.
6. In game type `/tip` several times and watch the tips rotate. Type `/tipcount` too.
7. Experiment: change the version in `[Info]` to `1.0` and save; Oxide's source warns when the version is not `major.minor.patch`. Change it back afterwards.

On Windows (PowerShell):

```powershell
Copy-Item .\TipBook.cs C:\rustserver\oxide\plugins\TipBook.cs
```

On Ubuntu (bash):

```bash
cp ./TipBook.cs /home/rust/server/oxide/plugins/TipBook.cs
```

`C:\rustserver` and `/home/rust/server` are placeholders: replace them with your own server folder. If you do not have a development server yet, [Creating a development server using Rust Server Installer](Academy-L019-Creating-a-development-server-using-Rust-Server-Installer) shows where the installer puts the plugin folder.

## Complete example

Oxide-style plugin, save as `TipBook.cs`.

**TipBook.cs** (complete file)

```csharp
using System.Collections.Generic;

namespace Oxide.Plugins
{
    [Info("TipBook", "WildCat Studio", "1.0.0")]
    [Description("Shows rotating server tips; teaches attributes, namespaces and access modifiers.")]
    public class TipBook : RustPlugin
    {
        private const string UsePermission = "tipbook.use";

        // A helper class. Its data is private; other code can only use its public methods.
        private class TipList
        {
            private const int MaxTips = 50;
            private const int MaxLength = 120;

            private readonly List<string> tips = new List<string>();
            private int next;

            // A read-only property: others may ask how many tips there are, not change it.
            public int Count
            {
                get { return tips.Count; }
            }

            // The single door for adding a tip: it enforces the limits.
            public bool Add(string tip)
            {
                if (string.IsNullOrEmpty(tip) || tips.Count >= MaxTips)
                {
                    return false;
                }

                if (tip.Length > MaxLength)
                {
                    tip = tip.Substring(0, MaxLength);
                }

                tips.Add(tip);
                return true;
            }

            // Returns the next tip, wrapping around. Returns null when there are none.
            public string Next()
            {
                if (tips.Count == 0)
                {
                    return null;
                }

                string tip = tips[next];
                next = (next + 1) % tips.Count;
                return tip;
            }
        }

        private readonly TipList tipList = new TipList();

        private void Init()
        {
            permission.RegisterPermission(UsePermission, this);

            tipList.Add("Use /tip for a new tip.");
            tipList.Add("Wood and stone are quickest with a hatchet or pickaxe.");
            tipList.Add("Never share a door code you want to keep private.");
        }

        [ChatCommand("tip")]
        private void TipCommand(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, UsePermission))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            string tip = tipList.Next();
            player.ChatMessage(tip ?? "There are no tips yet.");
        }

        [ChatCommand("tipcount")]
        private void TipCountCommand(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, UsePermission))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            player.ChatMessage($"There are {tipList.Count} tips.");
        }
    }
}
```

## How the code works

**Line 1: `using System.Collections.Generic;`** imports the namespace that contains `List<T>`.

**`namespace Oxide.Plugins { ... }`** wraps the whole plugin. All braces inside it close before the final `}`.

**`[Info(...)]`** and **`[Description(...)]`** are the two attributes on the class. Oxide reads the title `TipBook`, the author, and the version `1.0.0`. Notice they are placed directly above `public class TipBook : RustPlugin`, with nothing but other attributes between them.

**`public class TipBook : RustPlugin`** is `public` because Oxide, which is code outside your class, must be able to create and use it. The class is on one line and has no constructor, as the loader requires ([Classes, objects and inheritance](Academy-L016-Classes-objects-and-inheritance) explains why).

**The nested `TipList` class** is `private`, so only `TipBook` can see it. Inside it the access modifiers do their real work:

- `tips` and `next` are `private`. No code outside `TipList` can add to the list directly, skip the length limit or move the position. The word `readonly` on `tips` additionally stops the variable being pointed at a different list.
- `MaxTips` and `MaxLength` are private constants for the class's own rules.
- `Count` is a **property**: it looks like a field when you use it (`tipList.Count`) but is written as a small `get` block. With only a `get`, it can be read but not set from outside.
- `Add` and `Next` are `public`: they are the doors other code may use. `Add` refuses empty text and a full list and truncates long text, so the rules cannot be bypassed.

**`Init()`** is a hook. It is `private` and Oxide still calls it, because Oxide finds hook methods by their names; a hook does not need to be public. The same is true of `[ChatCommand]` methods: they are marked `private` here and Oxide still calls them.

**`[ChatCommand("tip")]`** registers `/tip`. The method below it takes `(BasePlayer player, string command, string[] args)`, the shape Oxide documents for `RustPlugin` chat commands. `tipList.Next()` returns text or `null`, and the `??` operator in `tip ?? "There are no tips yet."` substitutes a fallback when it is null.

**`protected` and `internal`** do not appear in the file because a tiny plugin rarely needs them. `protected` matters when a base class wants to share something with its children (the base class `RustPlugin` has protected fields such as `permission` and `timer` for exactly this reason). `internal` matters across separate projects, which plugin files usually do not have.

## Expected behavior

If the plugin loads, the console should show the title `TipBook` and the version `1.0.0` from the `[Info]` attribute. A player with `tipbook.use` who types `/tip` three times should see the three tips in order, then the first again. `/tipcount` should say there are 3 tips. A player without the permission should see only the refusal message. If you changed the version to `1.0` in step 7, expect a warning about the version format in the console.

## Common mistakes

- **Attribute on the wrong line.** `[ChatCommand("tip")]` must sit directly above the method it labels. If you leave a blank statement or another method between them, the label attaches to the wrong thing or fails to compile.
- **Missing `[Info]`.** The plugin does not load; the console says the attribute is missing.
- **Misspelt attribute.** `[ChatCommmand("tip")]` is not an Oxide attribute; the compiler reports that it cannot find it.
- **Wrong command method parameters.** A `[ChatCommand]` method that does not take `(BasePlayer, string, string[])` will not behave as a command. Copy the shape exactly.
- **Command name with a slash.** Write `[ChatCommand("tip")]`, not `[ChatCommand("/tip")]`; players type the slash, the code does not.
- **Capital letters and spaces in command names.** Academy guidance, following the Oxide guidelines, is lower case with underscores.
- **Namespace typo.** `namespace Oxide.Plugin` (missing `s`) or `namespace uMod.Plugins` fails to load as an Oxide plugin.
- **Making everything `public`.** It compiles, but now any code can corrupt your data.
- **Forgetting the nested class is private.** Trying to use `TipList` from another file fails because other files cannot see it.

## Troubleshooting

| Symptom | Likely cause | What to do |
| --- | --- | --- |
| "Info attribute missing" | `[Info]` removed or malformed | Restore `[Info("Title", "Author", "1.0.0")]` above the class |
| Warning about the plugin version | Version is not `major.minor.patch` | Write three numbers, for example `1.0.0` |
| `/tip` does nothing | `[ChatCommand]` misspelt, wrong method shape, or permission not granted | Check spelling and the parameter list, then grant the permission |
| Compiler: "type or namespace name 'List<>' could not be found" | Missing `using System.Collections.Generic;` | Add it |
| "is a uMod plugin, not an Oxide plugin" | `namespace uMod.Plugins` used | Change it to `namespace Oxide.Plugins` |
| Compiler: "inaccessible due to its protection level" | You used a private member from outside its class | Make a public method for the job instead of making the data public |

## Security considerations

The first mistake is to treat a command attribute as if it were protection. Here is the naive version:

*Fragment, not a complete file:*

```csharp
[ChatCommand("settip")]
private void SetTipCommand(BasePlayer player, string command, string[] args)
{
    tips.Add(string.Join(" ", args));
}
```

`[ChatCommand]` only registers the command. It does not decide who may run it. Without a permission check every player on the server can run `/settip`, and without a limit they can add text as long and as often as they like, so the list grows without bound. The safe version checks `permission.UserHasPermission(...)` first and sends the text through a method such as `TipList.Add`, which enforces a maximum count and length. That is the practical value of access modifiers: when the list is private and the only way in is `Add`, no other code path can skip the limits.

The second risk is what you put in attributes. `[Info]` and `[Description]` text is public information shown in console output and plugin lists. Never put passwords, tokens or webhook addresses there. Likewise do not hide a dangerous command by choosing an obscure name; a name is not a permission.

Third, avoid `public` fields that hold data other plugins might modify, for example a public dictionary of player balances. Other plugins can call public methods and read public members, so anything public is part of your plugin's attack surface.

## Performance considerations

- **Attributes are read when the plugin loads**, not every time a command runs, so they cost nothing during play.
- **Access modifiers have no runtime cost.** `private` versus `public` makes no difference to speed; choose purely for clarity and safety.
- **`using` lines cost nothing at runtime.** They are instructions to the compiler. Remove unused ones only to keep the file tidy.
- **Every `[ChatCommand]` method registers one more command.** Hundreds of commands in one plugin are unusual; keep command lists sensible and use arguments (`/tip next`) rather than many near-duplicate commands.
- **A property with a trivial `get` is as fast as a field** in practice. Use properties where you want control and fields where you do not.
- **Hooks run on the main thread.** If a hook handler marked with an attribute does a lot of work, it still delays the whole game; the attribute does not move it elsewhere.

## Practice exercises

1. **Easy.** Change the `[Description]` text to your own sentence and the tips to three of your own server's rules. Reload and check `/tip`.
2. **Easy.** Add a fourth tip in `Init()` using `tipList.Add(...)`.
3. **Medium.** Make `MaxTips` smaller (for example 3), add a fourth tip, and make `Init()` log a warning with `PrintWarning` when `Add` returns false.
4. **Medium.** Add a `/tipreset` command, protected by a second permission `tipbook.admin`, that sets the rotation back to the first tip. This needs a new `public void Reset()` method in `TipList`; explain why the field `next` stays private.
5. **Harder.** Rewrite the `[Info]` line to use a wrong version such as `"1.0"`, read the console warning, and then write a short checklist of five things the loader needs from a plugin file (name, namespace, class line, constructor, attribute).

## Exercise solutions

<details>
<summary>Solution 1</summary>

Edit the text inside the quotes in `[Description("...")]` and in the `tipList.Add(...)` calls. Keep each tip under 120 characters, because `Add` cuts longer text.

</details>


<details>
<summary>Solution 2</summary>

*Fragment, not a complete file:*

```csharp
tipList.Add("Save your base layout before you expand it.");
```

Place it in `Init()` beside the other calls. `/tipcount` should now say 4.

</details>


<details>
<summary>Solution 3</summary>

*Fragment, not a complete file:*

```csharp
private const int MaxTips = 3;
```

Then in `Init()`:

*Fragment, not a complete file:*

```csharp
if (!tipList.Add("A fourth tip"))
{
    PrintWarning("The tip list is full; the last tip was not added.");
}
```

`Add` returns false when the list is at its limit, which is why it returns a `bool` instead of `void`.

</details>


<details>
<summary>Solution 4</summary>

Add to `TipList`:

*Fragment, not a complete file:*

```csharp
public void Reset()
{
    next = 0;
}
```

Register `tipbook.admin` in `Init()` and check it in the new command before calling `tipList.Reset()`. `next` stays private so that no outside code can set it to an out-of-range value; only methods inside the class change it, and they keep it valid.

</details>


<details>
<summary>Solution 5</summary>

The loader needs: (1) a file name equal to the class name; (2) `namespace Oxide.Plugins` in block form; (3) a single-line class declaration ending in a base type whose name ends with `Plugin`, such as `RustPlugin`; (4) no constructor in the main class; (5) an `[Info("Title", "Author", "x.x.x")]` attribute. A version such as `1.0` should trigger a warning about the `major.minor.patch` format.

</details>


## Knowledge check

**Question:** What does `[ChatCommand("tip")]` do?

- It makes the method public
- It tells Oxide to call the method when a player types `/tip`
- It checks the player's permission
- It runs the method every minute

<details>
<summary>Show the answer</summary>

**Answer:** It tells Oxide to call the method when a player types `/tip`

The attribute only registers the method as a chat command. Permission checks are your code's job.

</details>


**Question:** Why must a plugin file say `namespace Oxide.Plugins` and never `namespace uMod.Plugins`?

- Both are accepted
- The Oxide loader rejects uMod.Plugins, logging that it is a uMod plugin, not an Oxide plugin
- `uMod.Plugins` is only for Carbon
- Namespaces are ignored by Oxide

<details>
<summary>Show the answer</summary>

**Answer:** The Oxide loader rejects uMod.Plugins, logging that it is a uMod plugin, not an Oxide plugin

The loader scans the source for the namespace line and removes a plugin that uses the uMod one.

</details>


**Question:** Which access modifier lets only code inside the same class use a member?

- `public`
- `private`
- `protected`
- `internal`

<details>
<summary>Show the answer</summary>

**Answer:** `private`

`private` limits use to the same class. `protected` also allows classes that inherit from it.

</details>


**Question:** Why keep the list of tips `private` and offer a public `Add` method?

- So every addition goes through checks for length and count
- Because private fields are faster
- Because Oxide requires it
- Because public lists cannot be read

<details>
<summary>Show the answer</summary>

**Answer:** So every addition goes through checks for length and count

With the data private, the only way in is your method, so the rules cannot be skipped.

</details>


## Further reading

- [Oxide attributes guide](https://docs.oxidemod.com/guides/developers/attributes): the attributes Oxide recognises and how they are used.
- [Access modifiers (Microsoft Learn)](https://learn.microsoft.com/en-us/dotnet/csharp/language-reference/keywords/access-modifiers): the full list including `protected internal` and `private protected`.
- [using directive and namespaces (Microsoft Learn)](https://learn.microsoft.com/en-us/dotnet/csharp/language-reference/keywords/using-directive): how `using` imports a namespace.
- [Attributes and reflection (Microsoft Learn)](https://learn.microsoft.com/en-us/dotnet/csharp/advanced-topics/reflection-and-attributes/): how attributes work in C# in general.
- [Oxide plugin guidelines](https://docs.oxidemod.com/guides/developers/plugin-guidelines): naming rules for files, classes, commands and permissions.


---

← [L017 Null values and exception handling](Academy-L017-Null-values-and-exception-handling) | [L101 Enums, constants and static members](Academy-L101-Enums-constants-and-static-members) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
