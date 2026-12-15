[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L016 Classes, objects and inheritance

| | |
| --- | --- |
| Module | 2 · C# fundamentals |
| Level | Beginner |
| Time | About 45 minutes |
| Framework | General |

**What you will learn**

- Explain the difference between a class and an object
- Define a small class with fields and create objects from it
- Use inheritance with virtual and override to specialise a class
- Explain why a plugin inherits RustPlugin and state the loader's file name, class line and constructor rules

**Before you start**

- [L013 Arrays, lists and collections](Academy-L013-Arrays-lists-and-collections)
- [L015 Methods, parameters and return values](Academy-L015-Methods-parameters-and-return-values)


## In plain English

A **class** is a blueprint. It describes what a kind of thing is made of and what it can do, without being any particular thing. An **object** (also called an **instance**) is one real thing built from that blueprint. In Rust terms, the blueprint "Kit" says that every kit has a name and a price. The object "starter kit, 10 scrap" is one kit made from it, and "builder kit, 25 scrap" is another. One class, many objects.

A class contains:

- **Fields**: variables that belong to each object, such as `Name` and `Price`. Each object gets its own copy.
- **Methods**: code that works with the object's own data, such as `Describe()`.

You create an object with the keyword **`new`**: `new Kit()`. Until you do, there is only the blueprint.

**Inheritance** lets one class start from another and add or change things. The new class is the **derived class** (or child); the one it starts from is the **base class** (or parent). A `VipKit` could inherit from `Kit`: it has everything a `Kit` has, plus a discount. You write `class VipKit : Kit`, and the colon reads "is a kind of". Anywhere the code expects a `Kit`, a `VipKit` is accepted, because a VIP kit is a kit.

A base class can mark a method **`virtual`**, which means "children may replace this". A child replaces it with **`override`**. When code calls `Describe()` on an object, C# runs the version that belongs to the object's real class, even if the variable was declared as the base type. This is how one loop can print a mixed list of ordinary and VIP kits and get each one right.

### Why every plugin inherits `RustPlugin`

Look at the line that starts every plugin you write:

```text
public class KitBook : RustPlugin
```

Your class **is** a plugin because it inherits from `RustPlugin`. That base class comes from Oxide. According to Oxide's published source code, `RustPlugin` is an abstract class (one that is only a base for other classes) that itself inherits from `CSharpPlugin`, in the `Oxide.Plugins` namespace. Everything a plugin needs is already written there and you receive it for free by inheriting:

- The ready-made fields you have been using without declaring them: `permission`, `timer`, `lang`, `plugins`, `webrequest` and `covalence`.
- The logging helpers `Puts` and `PrintWarning` (and `PrintError`).
- The machinery that lets Oxide find your hook methods, such as `Init` and `OnPlayerConnected`, and your `[ChatCommand]` methods and call them.
- The Rust-specific pieces that make hooks such as `OnPlayerConnected(BasePlayer player)` available.

Oxide also offers `CovalencePlugin`, a base class for plugins that should work across many games. For a Rust-only plugin, `RustPlugin` is the natural choice. Carbon has its own native base class, `CarbonPlugin`, but it also loads Oxide-style `RustPlugin` source files.

### The loader's rules for your plugin class

Oxide does not load a plugin by magic. When it reads your file it looks for a **main plugin class**, and it applies rules that come from its source code (read from the `develop` branch of the Oxide.CSharp project, so version-sensitive):

1. **The file name must equal the class name.** `KitBook.cs` must contain `class KitBook`. If they differ, the loader logs an error that the file name must match the main class.
2. **The class declaration must be on one line, and it must end with a base type whose name ends in `Plugin`.** The loader scans the source line by line with a pattern. Writing `public class KitBook : RustPlugin` on one line matches. Putting `: RustPlugin` on the next line does not.
3. **The main class must not have a constructor.** A **constructor** is a special method with the same name as the class that runs when an object is created. Oxide builds your plugin object itself, so if you define a constructor it fails with the message "Main plugin class should not have a constructor defined". Use the `Init()` hook (or `Loaded()`) for start-up code instead.
4. **An `[Info(...)]` attribute is required.** Without it the loader reports "Info attribute missing". Attributes are explained in [Attributes, namespaces and access modifiers](Academy-L018-Attributes-namespaces-and-access-modifiers).

These rules apply only to the one main class. The classes you create inside it for your own data, such as `Kit`, are ordinary C#.

## Compatibility and framework notes

This lesson targets both Oxide and Carbon. Classes, objects and inheritance are plain C#. The plugin example is Oxide-style: block `namespace Oxide.Plugins`, `RustPlugin` base class, one-line declaration, no constructor. Carbon is expected to load it because it accepts Oxide-style source plugins. Carbon's native form uses `namespace Carbon.Plugins` and `CarbonPlugin`; that form is not used here.

The loader rules above come from Oxide's source code. This lesson does not confirm that Carbon applies the same file-name and constructor rules, so treat that as likely but check your Carbon version.

> **Unverified:** Whether Carbon enforces the same file name, one-line class and no-constructor rules as the Oxide loader is not confirmed here. Test a small plugin on your own Carbon server.

> **Unverified:** Game members such as `BasePlayer` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

> **Note:** Never write `namespace uMod.Plugins`. The Oxide loader rejects it with a message that the file is a uMod plugin, not an Oxide plugin. That namespace belongs to a different framework.

All code is source-reviewed only: not compiled, not executed, not runtime-qualified.

## Step by step

1. Create a file named exactly `KitBook.cs`. It must match the class name `KitBook`, with the same capital letters.
2. Paste the complete example into it and save.
3. Copy the file to `oxide/plugins` (Oxide) or `carbon/plugins` (Carbon); the commands are below the list.
4. Watch the console for `KitBook` version `1.0.0`.
5. Grant yourself the permission: Oxide `oxide.grant user YourName kitbook.use`, Carbon `c.grant user YourName kitbook.use`.
6. In game type `/kits` and read the lines, one per kit.
7. To see a loader rule fail on purpose, make a copy of the file named `Kits.cs` (leave the class named `KitBook`), put it in the plugin folder, and read the console error about the file name. Delete the copy afterwards.

On Windows (PowerShell):

```powershell
Copy-Item .\KitBook.cs C:\rustserver\oxide\plugins\KitBook.cs
```

On Ubuntu (bash):

```bash
cp ./KitBook.cs /home/rust/server/oxide/plugins/KitBook.cs
```

`C:\rustserver` and `/home/rust/server` are placeholders: use your own server folder. If you do not have a development server yet, [Creating a development server using Rust Server Installer](Academy-L019-Creating-a-development-server-using-Rust-Server-Installer) shows where the installer puts the plugin folder.

## Complete example

Oxide-style plugin, save as `KitBook.cs`.

**KitBook.cs** (complete file)

```csharp
using System.Collections.Generic;

namespace Oxide.Plugins
{
    [Info("KitBook", "WildCat Studio", "1.0.0")]
    [Description("Teaches classes, objects and inheritance with a list of kits.")]
    public class KitBook : RustPlugin
    {
        private const string UsePermission = "kitbook.use";

        // A helper class: the blueprint for every kit.
        private class Kit
        {
            public string Name;
            public int Price;

            public virtual string Describe()
            {
                return $"{Name}: {Price} scrap";
            }
        }

        // A derived class: a VipKit is a kind of Kit with a discount.
        private class VipKit : Kit
        {
            public int Discount;

            public override string Describe()
            {
                int finalPrice = Price - Discount;
                if (finalPrice < 0)
                {
                    finalPrice = 0;
                }

                return $"{Name} (VIP): {finalPrice} scrap instead of {Price}";
            }
        }

        private readonly List<Kit> kits = new List<Kit>();

        private void Init()
        {
            permission.RegisterPermission(UsePermission, this);

            // 'new' creates objects. The braces fill in their fields.
            kits.Add(new Kit { Name = "starter", Price = 10 });
            kits.Add(new Kit { Name = "builder", Price = 25 });
            kits.Add(new VipKit { Name = "raider", Price = 100, Discount = 30 });
        }

        [ChatCommand("kits")]
        private void KitsCommand(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, UsePermission))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            foreach (Kit kit in kits)
            {
                // Each object runs its own version of Describe().
                player.ChatMessage(kit.Describe());
            }
        }
    }
}
```

## How the code works

**The plugin class.** `public class KitBook : RustPlugin` is the main class. It is on one line, its name matches the file, it ends with a base type whose name ends in `Plugin`, and it has no constructor. The `[Info]` attribute above it supplies the title, author and version.

**The `Kit` class.** It is declared inside the plugin class, which is called a **nested class**. It is `private`, so only the plugin can use it. It has two fields, `Name` and `Price`, and a method `Describe`. The word `virtual` says children may replace `Describe`.

**The `VipKit` class.** `class VipKit : Kit` makes it a child of `Kit`. It inherits `Name`, `Price` and `Describe`, adds a `Discount` field, and uses `override` to replace `Describe` with its own version. Inside it, `Name` and `Price` are used as if they were its own, because they are. The `finalPrice < 0` check stops a discount that is larger than the price from producing a negative price.

**Creating objects.** `new Kit { Name = "starter", Price = 10 }` makes one object and fills its fields in a single expression. This is an **object initialiser**. Notice that it needs no constructor. A constructor would be a method named `Kit` inside the `Kit` class, which you may write in your own helper classes; just never in the main plugin class.

**One list, two kinds.** `kits` is a `List<Kit>`, yet it holds a `VipKit` too, because a `VipKit` is a kind of `Kit`. When the `foreach` calls `kit.Describe()`, C# picks the right version for each object: the plain text for the first two, the VIP text for the third. This is called **polymorphism**, a long word for "the same call does the right thing for different kinds of object".

**Why the kits are created in `Init`.** `Init()` is a hook that Oxide calls once when the plugin starts. Since the main class cannot have a constructor, `Init` is where start-up work goes. The list itself is created in the field line, which is allowed because that line belongs to field setup rather than to a constructor you wrote.

**`this`.** In `permission.RegisterPermission(UsePermission, this)`, `this` means "this plugin object". Oxide uses it to remember which plugin registered the permission.

A constructor in a helper class looks like this (not part of the plugin file):

*Fragment, not a complete file:*

```csharp
public class Reward
{
    public string ItemName;
    public int Amount;

    // The constructor: same name as the class, no return type.
    public Reward(string itemName, int amount)
    {
        ItemName = itemName;
        Amount = amount;
    }
}
```

> **Unverified:** Oxide's source confirms the no-constructor rule for the main plugin class only. Whether a constructor in a nested helper class is accepted is ordinary C#, but it was not tested on a server; the complete example above avoids it for that reason.

## Expected behavior

If the plugin loads, the console should show the plugin name `KitBook` and version `1.0.0`. A player with the `kitbook.use` permission who types `/kits` should see three lines: `starter: 10 scrap`, `builder: 25 scrap` and `raider (VIP): 70 scrap instead of 100`. A player without the permission should see the refusal message. If you tried step 7, you should see an error in the console that the file name does not match the main class, and the copy should not be listed as a loaded plugin.

## Common mistakes

- **Different file and class names.** `kitbook.cs` or `KitBook.CS` with `class KitBook` may fail depending on the system and letters. Match the case exactly.
- **Splitting the class line.** `public class KitBook` followed by `: RustPlugin` on the next line is not matched by the loader's line scan.
- **Inheriting from nothing.** `public class KitBook` with no base class is just a class, not a plugin; the loader requires a base type ending in `Plugin`.
- **Writing a constructor in the main class.** `public KitBook() { ... }` stops the plugin from loading. Move the code into `Init()`.
- **Forgetting `virtual` or `override`.** Without `virtual` on the base method the compiler refuses `override`. Without `override` the child's method hides the parent's, and the list would call the parent's version.
- **Expecting separate objects to share fields.** Changing `Price` on one `Kit` does not change another. Each object has its own copy.
- **Using an object before creating it.** `Kit kit;` then `kit.Name = "x";` throws a `NullReferenceException`; the variable holds nothing until `= new Kit()`.
- **Using the wrong namespace.** `namespace uMod.Plugins` is rejected by Oxide.

## Troubleshooting

| Symptom | Likely cause | What to do |
| --- | --- | --- |
| Console says the file name must match the main class | File and class names differ | Rename the file or the class so they are identical |
| "Main plugin class should not have a constructor defined" | A constructor exists in the plugin class | Delete it and move the code into `Init()` |
| Plugin silently absent from the list | Class declaration split over two lines, or no base type ending in `Plugin` | Put `public class Name : RustPlugin` on one line |
| "Info attribute missing" | `[Info(...)]` removed or misspelt | Restore the attribute above the class |
| Compiler: "cannot override because it is not virtual" | Base method lacks `virtual` | Add `virtual` to the base method |
| Message says it is a uMod plugin | `namespace uMod.Plugins` used | Change to `namespace Oxide.Plugins` |

## Security considerations

Classes decide **who can change what**. Start with a naive design where a plugin keeps player balances in fields that anyone can edit:

*Fragment, not a complete file:*

```csharp
public class Account
{
    public string PlayerId;
    public int Scrap;
}
```

Every part of the plugin, and later every helper class you add, can set `Scrap` to any number, including negative numbers or an amount the player never earned. If a chat command ever writes straight into `Scrap` with a number the player typed, a single missing check becomes unlimited scrap.

The safer design keeps the data private and exposes a method that enforces the rules:

*Fragment, not a complete file:*

```csharp
public class Account
{
    private int scrap;

    public int Scrap
    {
        get { return scrap; }
    }

    // Returns false instead of allowing a negative balance.
    public bool TrySpend(int amount)
    {
        if (amount <= 0 || amount > scrap)
        {
            return false;
        }

        scrap -= amount;
        return true;
    }
}
```

Now there is exactly one door to change the balance, and the door checks the amount. Always check permissions and validate amounts in the code that handles the command as well, because a class that protects its own data cannot know whether the player is allowed to ask.

Another risk is inheritance itself: a method marked `virtual` can be replaced by a child class, so do not mark security-relevant checks `virtual` unless you intend that.

## Performance considerations

- Creating an object with `new` allocates memory. Making a few kit objects in `Init` is nothing. Creating thousands of small objects inside a hook that fires every tick adds work for the garbage collector and can cause hitches. Reuse objects or keep them in a list when a hook is hot.
- A virtual method call is a tiny bit slower than a normal call. This never matters for plugin code; choose inheritance for clarity, not speed.
- Plugin hooks run on the main thread, so building or searching large lists of objects in a hook delays the whole server. Build once, on load, and look things up afterwards.
- Objects stay in memory as long as something refers to them. If you add objects to a list that lives as long as the plugin (like `kits`), remove those that are no longer needed, and clear fields in `Unload()` when a plugin keeps large data.
- Deep chains of inheritance make code harder to follow without any speed gain. Prefer a short chain.

## Practice exercises

1. **Easy.** Add a fourth `Kit` named `medic` costing 15 scrap and confirm that `/kits` prints it.
2. **Easy.** Add a third field `Description` (text) to `Kit` and include it in the output of `Describe`.
3. **Medium.** Create `class FreeKit : Kit` that overrides `Describe` to print `"<name>: free"` regardless of price. Add one to the list.
4. **Medium.** Write a method `private Kit FindKit(string name)` in the plugin that loops through `kits` and returns the matching kit, or `null` when there is none. Add `/kit <name>` that prints one kit and handles a missing kit politely. (The next lesson explains `null` in depth.)
5. **Harder.** Explain in two or three sentences, without running anything, why moving `kits.Add(...)` calls into a constructor `public KitBook() { ... }` would stop the plugin loading, and where the code belongs instead.

## Exercise solutions

<details>
<summary>Solution 1</summary>

*Fragment, not a complete file:*

```csharp
kits.Add(new Kit { Name = "medic", Price = 15 });
```

Put the line in `Init()` beside the others.

</details>


<details>
<summary>Solution 2</summary>

Add `public string Description;` to `Kit`, set it in the object initialisers (`Description = "Basic tools"`), and change `Describe` to return `$"{Name}: {Price} scrap - {Description}"`. `VipKit` should include it too, or it will not show for VIP kits, because the child replaced the whole method.

</details>


<details>
<summary>Solution 3</summary>

*Fragment, not a complete file:*

```csharp
private class FreeKit : Kit
{
    public override string Describe()
    {
        return $"{Name}: free";
    }
}
```

Add it with `kits.Add(new FreeKit { Name = "welcome" });`. Price is never used, so it keeps its default value 0.

</details>


<details>
<summary>Solution 4</summary>

*Fragment, not a complete file:*

```csharp
private Kit FindKit(string name)
{
    foreach (Kit kit in kits)
    {
        if (string.Equals(kit.Name, name, System.StringComparison.OrdinalIgnoreCase))
        {
            return kit;
        }
    }

    return null;
}
```

In the command check `args.Length`, call `FindKit(args[0])`, and if the result is `null` reply "No such kit." instead of calling `Describe()`.

</details>


<details>
<summary>Solution 5</summary>

Oxide creates the plugin object itself and the loader refuses a main class that defines a constructor ("Main plugin class should not have a constructor defined"). The `kits.Add(...)` calls belong in the `Init()` hook, which Oxide calls when the plugin starts. The list field itself can still be created on its declaration line.

</details>


## Knowledge check

**Question:** What is the relationship between a class and an object?

- They are the same thing
- A class is a blueprint; an object is one thing built from it
- An object is a blueprint; a class is a copy
- A class only exists for plugins

<details>
<summary>Show the answer</summary>

**Answer:** A class is a blueprint; an object is one thing built from it

You write the class once and create as many objects from it as you need with `new`.

</details>


**Question:** Which of these breaks the Oxide loader's rules for a main plugin class?

- An `[Info]` attribute above the class
- A constructor defined inside the plugin class
- An `Init()` method
- A one-line class declaration

<details>
<summary>Show the answer</summary>

**Answer:** A constructor defined inside the plugin class

Oxide builds the plugin object itself and fails with "Main plugin class should not have a constructor defined".

</details>


**Question:** Why does a plugin class inherit `RustPlugin`?

- To make the file shorter
- To receive the plugin machinery: hook discovery, command attributes, `permission`, `timer`, `Puts`
- Because C# requires every class to have a base
- To make the plugin run on a different thread

<details>
<summary>Show the answer</summary>

**Answer:** To receive the plugin machinery: hook discovery, command attributes, `permission`, `timer`, `Puts`

`RustPlugin` supplies the ready-made fields and behaviour that Oxide needs to treat the class as a plugin.

</details>


**Question:** A `List<Kit>` holds a `VipKit`. What does `kit.Describe()` run for that item?

- The base class version, always
- The `VipKit` override
- Neither; it throws an error
- Whichever was written first in the file

<details>
<summary>Show the answer</summary>

**Answer:** The `VipKit` override

With `virtual` and `override`, C# runs the version that belongs to the object's real class.

</details>


## Further reading

- [Object-oriented C# (Microsoft Learn)](https://learn.microsoft.com/en-us/dotnet/csharp/fundamentals/object-oriented/): the official hub for classes, inheritance and polymorphism.
- [Access modifiers (Microsoft Learn)](https://learn.microsoft.com/en-us/dotnet/csharp/language-reference/keywords/access-modifiers): `public`, `private` and the other ways to control who sees a member.
- [Oxide glossary](https://docs.oxidemod.com/glossary): defines `RustPlugin` and `CovalencePlugin`.
- [Oxide plugin guidelines](https://docs.oxidemod.com/guides/developers/plugin-guidelines): file and class naming rules for plugins.
- [Oxide plugin lifecycle](https://docs.oxidemod.com/guides/developers/plugin-lifecycle): why start-up work belongs in `Init()` and `Loaded()`.


---

← [L015 Methods, parameters and return values](Academy-L015-Methods-parameters-and-return-values) | [L017 Null values and exception handling](Academy-L017-Null-values-and-exception-handling) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
