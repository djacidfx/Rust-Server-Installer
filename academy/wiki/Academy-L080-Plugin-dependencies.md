[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L080 Plugin dependencies

| | |
| --- | --- |
| Module | 10 · Advanced development |
| Level | Advanced |
| Time | About 40 minutes |
| Framework | Oxide |

**What you will learn**

- Explain the difference between a hard and a soft dependency
- Declare a plugin reference with [PluginReference] and the Requires comment
- Write code that stays safe when the other plugin is missing, unloaded or reloaded
- Use OnPluginLoaded, OnPluginUnloaded and plugins.Find to react to changes

**Before you start**

- [L017 Null values and exception handling](Academy-L017-Null-values-and-exception-handling)
- [L037 Plugin and server lifecycle](Academy-L037-Plugin-and-server-lifecycle)
- [L044 Hook return values and plugin conflicts](Academy-L044-Hook-return-values-and-plugin-conflicts)


## In plain English

Most useful plugins do not work alone. A shop plugin wants to take points from a player, and a different plugin owns the points. A scoreboard wants to know a player's clan, and a clan plugin owns that list. When one plugin needs help from another plugin, the first plugin has a **dependency** on the second. The plugin that asks is the *consumer*. The plugin that is asked is the *provider*.

Think of a restaurant kitchen. The cook (the consumer) needs bread from the bakery (the provider). A good cook has a plan for the morning when the bakery delivery is late: put a note on the menu, serve something else, and start using the bread again when it arrives. A bad cook walks into the storeroom, grabs for bread that is not there, and drops the tray.

On a Rust server the "late delivery" happens all the time. An administrator can unload a plugin with a console command, you can save a new version of a file and the server reloads it, a plugin can fail to compile, or the provider may simply not be installed. Your plugin has to behave sensibly in every one of those situations.

This lesson teaches two kinds of dependency:

- A **hard dependency** means your plugin cannot do anything useful without the provider. You tell the server so, and the server refuses to start your plugin when the provider is absent.
- A **soft dependency** (also called an optional dependency) means your plugin has extra features when the provider is present and still does its main job when it is not.

It also introduces the words you will meet in the next two lessons. A *reference* is a variable that points at another loaded plugin. *Null* is the value a variable has when it points at nothing (see [Null values and exception handling](Academy-L017-Null-values-and-exception-handling)). A *hook* is a method the server calls when something happens (see [Plugin and server lifecycle](Academy-L037-Plugin-and-server-lifecycle)).

All examples use a made-up provider called `PointsProvider`, a plugin that keeps a points balance for each player. You will build that provider in [Reusable plugin APIs](Academy-L082-Reusable-plugin-APIs). This lesson only needs to know that it exists.

## Compatibility and framework notes

This lesson targets Oxide plugins (the dialect that uMod, the community plugin site, also hosts). Carbon loads Oxide-style source plugins, so the same code is expected to compile there, but only parts of the Carbon behaviour are confirmed.

- Confirmed for Oxide: a `[PluginReference]` field is matched to a loaded plugin by name, set when that plugin is added and set to null when it is removed. `plugins.Find(name)` returns the plugin or null. A `// Requires: Name` comment on its own line is read by the Oxide loader.
- Confirmed for Carbon: the `Plugin` base class has a `Requires` list and logs an error when a `PluginReference` field cannot be assigned, and the `PluginReference` attribute accepts an optional minimum version and an "is required" flag.
- Same on both: the attribute name `PluginReference` and the field naming rule.
- Differs: Carbon's `PluginReference` has two extra optional settings (a minimum version and a required flag) that Oxide's attribute does not have. Do not use them in code that must also run on Oxide.

> **Unverified:** Whether Carbon reads the `// Requires:` comment was not found in the Carbon source. Carbon's `Plugin` class has a `Requires` member, but no parser for the comment was located. On Carbon, do not rely on the comment alone; keep your own null checks.

> **Unverified:** Oxide's own code subscribes to plugin-loaded and plugin-unloaded events to set and clear references, and the hook documentation lists `OnPluginLoaded(Plugin)` and `OnPluginUnloaded(Plugin)`. The source review did not confirm in what order a plugin's own handler runs relative to the reference update. This lesson therefore never assumes the field is already set inside those handlers.

> **Unverified:** Game members such as `BasePlayer` and `player.UserIDString` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

## Step by step

You will write a small consumer plugin named `PerkBoard` that asks `PointsProvider` for a player's points when the player types `/perks`. It must not fail when the provider is missing.

1. Create a folder for your work, for example `Plugins-Dev`, and open it in your editor (see [Code editor configuration](Academy-L022-Code-editor-configuration)).
2. Create a new file named exactly `PerkBoard.cs`. The file name must equal the class name.
3. Copy the complete example from the next section into the file and save it.
4. Copy the file into your server's plugin folder: `oxide/plugins` on Oxide (`carbon/plugins` on Carbon).

   On Windows (PowerShell), from the folder that contains your file:

   ```powershell
   Copy-Item .\PerkBoard.cs C:\rustserver\oxide\plugins\PerkBoard.cs
   ```

   On Ubuntu (bash):

   ```bash
   cp ./PerkBoard.cs ~/rustserver/oxide/plugins/PerkBoard.cs
   ```

5. Watch the server console. You should see a line that the plugin loaded, followed by the message the plugin prints when it finds no provider.
6. In the game, open the chat and type `/perks`. (Chat commands are typed by a connected player; the server console does not run them.) With no provider installed you should get the "not available" chat message and no error.
7. Later, after you build `PointsProvider` in [Reusable plugin APIs](Academy-L082-Reusable-plugin-APIs), copy it into the same folder and watch the console. Then use the Oxide console commands `oxide.unload PointsProvider` and `oxide.load PointsProvider` to test how `PerkBoard` reacts. On Carbon the documented commands are `c.unload PointsProvider`, `c.load PointsProvider` and `c.reload PointsProvider`; they are separate commands, so use `c.unload` and `c.load` for this test.
8. To turn this into a hard dependency, add the line `// Requires: PointsProvider` near the top of the file, on its own line. The next sections explain the effect.

## Complete example

The example below is a soft dependency. Every use of the provider is guarded.

**PerkBoard.cs** (complete file)

```csharp
using Oxide.Core.Plugins;

namespace Oxide.Plugins
{
    [Info("PerkBoard", "WildCat Studio", "1.0.0")]
    [Description("Shows a player's points from PointsProvider when that plugin is present.")]
    public class PerkBoard : RustPlugin
    {
        private const string ProviderName = "PointsProvider";

        // Oxide fills this field when a plugin named PointsProvider is loaded
        // and sets it back to null when that plugin is removed.
        [PluginReference]
        private Plugin PointsProvider;

        private void OnServerInitialized()
        {
            if (GetProvider() == null)
            {
                PrintWarning("PointsProvider is not loaded. /perks will say points are unavailable.");
                return;
            }

            Puts("PointsProvider found. /perks is ready.");
        }

        private void OnPluginLoaded(Plugin plugin)
        {
            if (plugin == null || plugin.Name != ProviderName)
            {
                return;
            }

            Puts("PointsProvider was loaded. /perks is ready.");
        }

        private void OnPluginUnloaded(Plugin plugin)
        {
            if (plugin == null || plugin.Name != ProviderName)
            {
                return;
            }

            PrintWarning("PointsProvider was unloaded. /perks is paused until it returns.");
        }

        [ChatCommand("perks")]
        private void CmdPerks(BasePlayer player, string command, string[] args)
        {
            Plugin provider = GetProvider();
            if (provider == null)
            {
                player.ChatMessage("Points are not available right now. Try again later.");
                return;
            }

            object result = provider.Call("GetPointsV1", player.UserIDString);
            if (!(result is int))
            {
                player.ChatMessage("The points service did not answer. Please tell an administrator.");
                PrintWarning("GetPointsV1 returned an unexpected value from PointsProvider.");
                return;
            }

            int points = (int)result;
            player.ChatMessage("You have " + points + " points.");
        }

        // Use the reference if Oxide has set it; otherwise look the plugin up by name.
        private Plugin GetProvider()
        {
            if (PointsProvider != null)
            {
                return PointsProvider;
            }

            return plugins.Find(ProviderName);
        }
    }
}
```

## How the code works

**`using Oxide.Core.Plugins;`** makes the type `Plugin` available. A `using` line is like telling the compiler which shelf of a library to search. `Plugin` is the type that represents any loaded plugin.

**The constant `ProviderName`** holds the provider's name once, so a typing mistake cannot creep in at three different places.

**The `[PluginReference]` field.** An *attribute* is a label in square brackets that gives the server extra instructions. `[PluginReference]` tells Oxide: "fill this variable with the loaded plugin whose name matches the variable name". The field is named `PointsProvider`, exactly like the provider's class name, so the match works. (A name can also be given in brackets, `[PluginReference("PointsProvider")]`, if you want a different field name.) When the provider is removed, Oxide sets the field back to null. The field is never filled in by your own code.

**`OnServerInitialized`** is the earliest safe place to look at the provider. In `Init()` the dependency may not be available yet (the Oxide lifecycle guide says `Init` runs before dependencies are available), and the uMod review guidelines say to do dependency checks in `OnServerInitialized()` or later. The method calls `GetProvider()` and prints a warning with `PrintWarning` if nothing was found. It does not stop or unload the plugin, because this is a soft dependency.

**`OnPluginLoaded` and `OnPluginUnloaded`** are hooks the server calls whenever any plugin loads or unloads. The `plugin` parameter is that plugin. The first line of each handler ignores everything except the provider. Comparing names is deliberate: it is unaffected by whether Oxide has updated the field yet.

**`CmdPerks`** is a chat command (see [First chat command](Academy-L028-First-chat-command)). It first asks `GetProvider()` for the provider. If the answer is null it replies and returns, so nothing below it can fail. Then it calls the provider method with `provider.Call("GetPointsV1", player.UserIDString)`. `Call` takes the method name as text, followed by the arguments, and returns the provider's answer as a plain `object` (a value of any type). `UserIDString` is the player's Steam ID as text; passing text keeps the arrangement between plugins simple.

**`result is int`** checks that the answer really is a whole number. If the provider is an older or different version, or the call returned nothing, the check fails and the command reports a problem instead of crashing. Only after the check does the code convert the object to `int` with `(int)result`.

**`GetProvider()`** first trusts the field. If the field is null it asks `plugins.Find("PointsProvider")`, which returns the loaded plugin with that name or null. Using both is a belt-and-braces habit: it protects against the unknown ordering described in the Compatibility section.

### Hard dependencies with the Requires comment

A hard dependency is declared by a comment on its own line near the top of the file:

*Fragment, not a complete file:*

```csharp
// Requires: PointsProvider
using Oxide.Core.Plugins;
```

The Oxide loader scans the source for a line of the form `// Requires: Name` that starts at the very beginning of the line (no leading spaces is the safe choice), with the name followed by nothing else on the line (a trailing `.cs` is tolerated). Oxide's documentation says the plugin then refuses to start when the named plugin is not in the plugin folder, and the loader recompiles dependents after a required plugin compiles. Use a hard dependency only when your plugin has no sensible behaviour without the provider. The uMod review guidelines also ask you to list dependencies on the plugin page.

## Expected behavior

If the plugin loads and no `PointsProvider` is installed, you should see the plugin load normally, then the "is not loaded" warning from `OnServerInitialized`. Typing `/perks` should answer "Points are not available right now. Try again later." and should not print an exception.

If `PointsProvider` from [Reusable plugin APIs](Academy-L082-Reusable-plugin-APIs) is installed and loaded, you should see "PointsProvider found" at startup, and `/perks` should answer "You have 0 points." for a new player.

When you unload the provider with `oxide.unload PointsProvider`, you should see the "was unloaded" warning from `PerkBoard`, and `/perks` should go back to the "not available" message. After `oxide.load PointsProvider` you should see the "was loaded" line, and `/perks` should work again without reloading `PerkBoard`. These are expectations from reading the source; the example has not been compiled or run.

## Common mistakes

- **File name does not match the class name.** `perkboard.cs` or `PerkBoard (1).cs` produces an error such as "Plugin filename ... must match the main class". Rename the file to `PerkBoard.cs`.
- **Field name does not match the provider.** `private Plugin Points;` is never filled, because Oxide matches the field name (or the name in the attribute) to the loaded plugin's name. Use `[PluginReference("PointsProvider")] private Plugin Points;` or rename the field. Copy the provider's name exactly as it appears in its class declaration.
- **Using the reference in `Init()`.** The provider may not be available yet. Move provider checks to `OnServerInitialized()` or later.
- **Calling a method on a null reference.** `PointsProvider.Call(...)` when the field is null raises an exception. Test for null first, or use the `?.` operator when you do not need the answer.
- **Splitting the `Requires` comment.** It must be one comment, on its own line, in the form `// Requires: PointsProvider`. Text after the name on the same line stops the loader from matching it.
- **Assuming the reference stays valid.** Keeping `PointsProvider` in a local variable for later is the usual way to end up calling a plugin that has since been unloaded. Ask again each time you need it (the helper above is cheap).
- **Treating a soft dependency as hard.** If an optional plugin is absent, print one warning and carry on. Do not unload your own plugin.

## Troubleshooting

| Symptom | Likely cause | What to do |
| --- | --- | --- |
| The console says the plugin cannot start and names another plugin | A `// Requires:` line names a plugin that is not in `oxide/plugins` | Install the required plugin, or remove the hard requirement if it is really optional |
| `/perks` always says "not available" even though the provider is installed | The field name or the name in the attribute does not match the provider's class name, or the provider failed to compile | Check the console for compiler errors in the provider; fix the name spelling |
| `NullReferenceException` in the log, pointing at a line that uses the provider | A method was called on a null reference | Guard with the `GetProvider()` pattern before every call |
| `/perks` says "did not answer" | The provider does not have a method called `GetPointsV1`, or returned something other than a whole number | Compare the method name and return type with the provider; see [Reusable plugin APIs](Academy-L082-Reusable-plugin-APIs) |
| The "unloaded" line never appears | The handler name or parameter is spelled differently, so it is not a hook | Match `OnPluginUnloaded(Plugin plugin)` exactly |

## Security considerations

Dependencies are trust decisions. Whatever plugin carries the name `PointsProvider` receives your calls and supplies your answers.

The naive version of a dependency call looks like this:

*Fragment, not a complete file:*

```csharp
// Unsafe: no null check, no check of the answer.
int points = (int)PointsProvider.Call("GetPointsV1", player.UserIDString);
player.ChatMessage("You have " + points + " points.");
```

This is unsafe for two reasons. If the provider is missing or reloading, the null reference raises an exception in the middle of a player command, which fills the log and may leave the player without a reply. And if the provider returns nothing (for example because the method name was misspelt), the forced conversion `(int)` raises another exception. A broken or hostile plugin that happens to answer with the wrong type would turn every `/perks` call into an error.

The safer version is the one in the complete example: look up the provider each time, check for null, check the type of the answer, and fall back to a polite message.

Two more points belong to the server owner and to you as an author:

- Only server owners can install plugins, and any plugin on the server can call any other plugin's public methods. Install providers only from sources you trust, and read what a provider does with the data you hand it.
- Do not pass secrets through `Call`. Pass identifiers and plain values (such as `UserIDString`), never configuration that contains keys.

## Performance considerations

- Looking up a plugin by name with `plugins.Find` and calling `Call` involves a name lookup and boxing (wrapping a number into an `object`). That is fine for a chat command. Do not call a dependency from a hook that runs very often, such as `OnTick` or `OnFrame`, without a good reason; ask for the data once and keep the value for a short time instead.
- Reading the `[PluginReference]` field costs nothing extra. Prefer it to `plugins.Find` when it is set.
- Do not poll for the provider with a repeating timer. The `OnPluginLoaded` hook tells you the moment the provider arrives.
- If you cache answers from the provider (for example a balance), clear the cache in `OnPluginUnloaded`, because the data may be stale or the provider may have lost it.

## Practice exercises

1. **Warm-up.** Change the `/perks` messages to name the provider, and add a second chat command `/perkstatus` that tells the player whether `PointsProvider` is currently available.
2. **Hard dependency.** Add the `// Requires: PointsProvider` line, then remove `PointsProvider.cs` from `oxide/plugins` and read what the console says. Write down in one sentence how the behaviour differs from the soft version.
3. **Cache with cleanup.** Add a field that stores the last balance a player saw, and clear it in `OnPluginUnloaded`. Explain why clearing is needed.
4. **Two providers.** Add a second `[PluginReference]` field for a made-up plugin called `RankProvider`, and make `/perks` print the rank when that plugin is present and say nothing about ranks when it is not.
5. **Review.** In one paragraph, list every place in the example where a dependency could fail and which line handles it.

## Exercise solutions

<details>
<summary>Solution 1</summary>

Add a method with the same shape as `CmdPerks`:

*Fragment, not a complete file:*

```csharp
[ChatCommand("perkstatus")]
private void CmdPerkStatus(BasePlayer player, string command, string[] args)
{
    bool available = GetProvider() != null;
    player.ChatMessage(available ? "PointsProvider is available." : "PointsProvider is not available.");
}
```

The conditional `condition ? a : b` chooses between two texts.

</details>


<details>
<summary>Solution 2</summary>

With the comment present and the provider absent, Oxide is documented to refuse to start `PerkBoard`, and the console should explain which plugin is missing, so `/perks` is not registered at all. In the soft version the plugin starts and replies politely. Pick a hard dependency only when a polite reply is not useful.

</details>


<details>
<summary>Solution 3</summary>

Add `private int lastBalance;`, set it after a successful answer, and in `OnPluginUnloaded` (inside the provider check) set it to `0`. Clearing is needed because the provider may be reloaded with different data, and the plugin would otherwise show an old balance as if it were current.

</details>


<details>
<summary>Solution 4</summary>

Add `[PluginReference] private Plugin RankProvider;`. In the command, `Plugin ranks = RankProvider;` then `if (ranks != null) { object rank = ranks.Call("GetRankV1", player.UserIDString); ... }`, using the same `is string` style check as the points code. The rank branch is skipped entirely when the field is null.

</details>


<details>
<summary>Solution 5</summary>

Provider missing at startup: `OnServerInitialized` warns. Provider removed while running: `OnPluginUnloaded` warns and `GetProvider()` returns null. Reference null: handled by the `plugins.Find` fallback and the null check at the start of the command. Wrong answer type: the `result is int` check. Each failure ends in a chat message or a log line, never an exception.

</details>


## Knowledge check

**Question:** What is a soft dependency?

- A plugin that must be installed or yours will not start
- A plugin that adds optional features when present and whose absence your plugin tolerates
- A plugin that loads after all others
- A plugin that stores no data

<details>
<summary>Show the answer</summary>

**Answer:** A plugin that adds optional features when present and whose absence your plugin tolerates

A soft dependency is optional; your plugin keeps doing its main job without it, while a hard dependency is declared with `// Requires:`.

</details>


**Question:** Where should dependency checks happen, according to the uMod guidelines?

- In `Init()`
- In `OnServerInitialized()` or later
- Only inside a timer
- In the file name

<details>
<summary>Show the answer</summary>

**Answer:** In `OnServerInitialized()` or later

In `Init()` the dependency may not yet be available. `OnServerInitialized()` runs after loading.

</details>


**Question:** What does Oxide do with a `[PluginReference]` field when the matching plugin is unloaded?

- Nothing, the old object stays
- It reloads the plugin
- It sets the field to null
- It deletes your plugin

<details>
<summary>Show the answer</summary>

**Answer:** It sets the field to null

The reference is set when the plugin is added and cleared when it is removed, so code must tolerate null.

</details>


**Question:** Which line is a correct hard-dependency declaration?

- `[Requires("PointsProvider")]`
- `/* Requires PointsProvider */`
- `// Requires: PointsProvider`
- `#requires PointsProvider`

<details>
<summary>Show the answer</summary>

**Answer:** `// Requires: PointsProvider`

The Oxide loader reads a line comment of exactly that form.

</details>


## Further reading

- [Oxide attributes guide](https://docs.oxidemod.com/guides/developers/attributes): shows `[PluginReference]` and the `Requires` comment.
- [Oxide plugin lifecycle guide](https://docs.oxidemod.com/guides/developers/plugin-lifecycle): explains why dependencies are not available in `Init`.
- [uMod approval guide](https://umod.org/guides/development/approval-guide): the review rules for declaring dependencies and checking them in `OnServerInitialized`.
- [Oxide CSharpPlugin source](https://github.com/OxideMod/Oxide.CSharp/blob/develop/src/CSharpPlugin.cs): where references are set and cleared.
- [Oxide plugins library source](https://github.com/OxideMod/Oxide.Core/blob/develop/src/Libraries/Plugins.cs): `Find`, `Exists`, `GetAll` and `CallHook`.


---

← [L079 Complete interactive player menu](Academy-L079-Complete-interactive-player-menu) | [L081 Inter-plugin communication](Academy-L081-Inter-plugin-communication) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
