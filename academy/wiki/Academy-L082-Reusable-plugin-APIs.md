[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L082 Reusable plugin APIs

| | |
| --- | --- |
| Module | 10 · Advanced development |
| Level | Advanced |
| Time | About 45 minutes |
| Framework | Oxide |

**What you will learn**

- Describe what makes a plugin API stable for other authors
- Write versioned public methods that take and return simple values
- Validate every argument in the provider, whoever the caller is
- Announce changes through custom hooks and document the contract

**Before you start**

- [L056 Reading and saving settings](Academy-L056-Reading-and-saving-settings)
- [L059 Persistent player data](Academy-L059-Persistent-player-data)
- [L080 Plugin dependencies](Academy-L080-Plugin-dependencies)
- [L081 Inter-plugin communication](Academy-L081-Inter-plugin-communication)


## In plain English

An **API** (application programming interface) is the list of things one program lets other programs ask it to do. For a plugin, your API is the set of public methods and custom hooks that other plugin authors may use. You already use APIs all the time: `player.ChatMessage("text")` is part of the game's API, and `timer.Once(...)` is part of Oxide's API.

Writing an API is different from writing a plugin because **other people's code depends on your choices**. If you rename a method, every plugin that calls it breaks, and its authors cannot see why until a player complains. So API design is mostly about promises:

- the *name* of a method will not change meaning;
- the *values* it takes and returns are simple and documented;
- it will *refuse* bad input politely;
- when something has to change, you add a new version beside the old one.

The uMod plugin site lists many plugins whose main purpose is to serve other plugins. For example, the uMod page for **Economics** describes it as a basic economics API for other plugins, with no shop of its own, and the pages for **Image Library** and **Friends** also describe an API. **Server Rewards** (reward points with a store) and **Clans** are further well-known plugins that other plugins may want to work with; read their pages to see whether and how they publish methods. Read the page of any plugin you depend on: its author documents the API there. This lesson does not list their methods; check those pages for the current names.

Instead you build your own small provider, `PointsProvider`, which keeps a points balance for each player. It is the plugin that [Plugin dependencies](Academy-L080-Plugin-dependencies) and [Inter-plugin communication](Academy-L081-Inter-plugin-communication) called. The data storage in it uses the same ideas as [Persistent player data](Academy-L059-Persistent-player-data).

The plugin's contract, in plain words:

| Name | Kind | Arguments | Result |
| --- | --- | --- | --- |
| `PointsApiVersion()` | method | none | whole number: the API version (1) |
| `GetPointsV1(userId)` | method | text | whole number: balance, 0 for an unknown or invalid ID |
| `AddPointsV1(userId, amount)` | method | text, whole number | true if applied, false if refused |
| `TrySpendPointsV1(userId, amount)` | method | text, whole number | true if the points were taken, false if not |
| `OnPointsChanged(userId, newBalance, change)` | hook (event) | text, whole number, whole number | nothing |
| `CanChangePointsV1(userId, change)` | hook (question) | text, whole number | any plugin may return non-null to refuse |

## Compatibility and framework notes

This lesson targets Oxide. Carbon runs Oxide-style source plugins, so the plugin is expected to be loadable there, but cross-plugin dispatch on Carbon has not been confirmed in the sources used for this course.

- Confirmed for Oxide: `plugin.Call(name, args)` is the documented way to invoke another plugin's public methods; `Interface.CallHook(name, args)` is what Oxide's own source uses to announce a hook; the data file system offers `ReadObject<T>` and `WriteObject`; timers owned by a plugin are destroyed when it unloads; `OnServerSave` is a documented hook that fires at the start of an automated save.
- Confirmed for Carbon: the plugin base provides the Oxide compatibility layer (`PluginReference`, a data file system with the same `ReadObject<T>` and `WriteObject` shape, and a timer library).
- Differs: the Oxide permission-name prefix rule is only a logged warning; Carbon lowercases names and does not warn. The names used here follow the convention for both.

> **Unverified:** The source review did not read how `Plugin.Call` finds its target method. The documentation describes calling a plugin's public methods, so this lesson makes API methods `public`. Whether non-public methods are also reachable, and whether Carbon dispatches in the same way, is not established. Do not rely on either.

> **Unverified:** Whether Carbon fires `OnServerSave`, and whether Carbon destroys a plugin's timers when the plugin unloads, was not confirmed in the Carbon source read. The example therefore saves from three places (a timer, `OnServerSave` and `Unload()`), so the data is still written if one of them is missing on Carbon.

> **Unverified:** Game members such as `BasePlayer` and `player.UserIDString` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

## Step by step

1. Create a file named exactly `PointsProvider.cs`.
2. Paste the complete example below into it and save.
3. Copy the file to the server's plugin folder, `oxide/plugins` (Carbon: `carbon/plugins`).

   Windows (PowerShell):

   ```powershell
   Copy-Item .\PointsProvider.cs C:\rustserver\oxide\plugins\PointsProvider.cs
   ```

   Ubuntu (bash):

   ```bash
   cp ./PointsProvider.cs ~/rustserver/oxide/plugins/PointsProvider.cs
   ```

4. Grant yourself the administrator permission. On Oxide, in the server console: `oxide.grant user <your Steam ID> pointsprovider.admin` (on Carbon: `c.grant user <your Steam ID> pointsprovider.admin`). Permissions are covered in [Permission registration](Academy-L045-Permission-registration).
5. In game, type `/points`. You should see your balance, `0` at first.
6. Type `/givepoints <your Steam ID> 100` and watch the console and chat.
7. Copy `PerkBoard.cs` and `PointsAnnouncer.cs` from lessons L080 and L081 into the same folder. Type `/perks` and `/buyperk` and observe their output.
8. Reload the provider with `oxide.reload PointsProvider` (Carbon: `c.reload PointsProvider`) and check that your points are still there, which shows that the data file is read back.

## Complete example

**PointsProvider.cs** (complete file)

```csharp
using System;
using System.Collections.Generic;
using Oxide.Core;

namespace Oxide.Plugins
{
    [Info("PointsProvider", "WildCat Studio", "1.0.0")]
    [Description("Keeps a points balance per player and offers a small versioned API to other plugins.")]
    public class PointsProvider : RustPlugin
    {
        private const string AdminPermission = "pointsprovider.admin";
        private const string DataName = "PointsProvider";
        private const int CurrentApiVersion = 1;
        private const int MaxChange = 100000;
        private const int MaxBalance = 1000000;

        private class StoredData
        {
            public Dictionary<string, int> Balances = new Dictionary<string, int>();
        }

        private StoredData data = new StoredData();
        private bool dirty;
        private bool loadFailed;

        private void Init()
        {
            permission.RegisterPermission(AdminPermission, this);
            LoadData();
        }

        private void OnServerInitialized()
        {
            timer.Every(120f, SaveIfDirty);
        }

        // Oxide calls this when the server starts an automated save.
        private void OnServerSave()
        {
            SaveIfDirty();
        }

        private void Unload()
        {
            SaveIfDirty();
        }

        // ---- Public API, version 1 ----

        public int PointsApiVersion()
        {
            return CurrentApiVersion;
        }

        public int GetPointsV1(string userId)
        {
            int balance;
            if (!IsValidUserId(userId) || !data.Balances.TryGetValue(userId, out balance))
            {
                return 0;
            }

            return balance;
        }

        public bool AddPointsV1(string userId, int amount)
        {
            return ChangePoints(userId, amount);
        }

        public bool TrySpendPointsV1(string userId, int amount)
        {
            if (amount < 1 || amount > MaxChange)
            {
                return false;
            }

            if (GetPointsV1(userId) < amount)
            {
                return false;
            }

            return ChangePoints(userId, -amount);
        }

        // ---- Internal logic: not part of the API ----

        private bool ChangePoints(string userId, int change)
        {
            if (!IsValidUserId(userId) || change == 0 || change > MaxChange || change < -MaxChange)
            {
                return false;
            }

            long proposed = (long)GetPointsV1(userId) + change;
            if (proposed < 0 || proposed > MaxBalance)
            {
                return false;
            }

            // Question hook: any plugin may return a non-null value to refuse the change.
            object refusal = Interface.CallHook("CanChangePointsV1", userId, change);
            if (refusal != null)
            {
                return false;
            }

            int newBalance = (int)proposed;
            data.Balances[userId] = newBalance;
            dirty = true;

            // Event hook: tells every listening plugin that the change happened.
            Interface.CallHook("OnPointsChanged", userId, newBalance, change);
            return true;
        }

        private static bool IsValidUserId(string userId)
        {
            ulong parsed;
            return !string.IsNullOrEmpty(userId) && userId.Length <= 20 && ulong.TryParse(userId, out parsed);
        }

        // ---- Player and admin commands ----

        [ChatCommand("points")]
        private void CmdPoints(BasePlayer player, string command, string[] args)
        {
            player.ChatMessage("You have " + GetPointsV1(player.UserIDString) + " points.");
        }

        [ChatCommand("givepoints")]
        private void CmdGivePoints(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, AdminPermission))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            int amount;
            if (args.Length != 2 || !IsValidUserId(args[0]) || !int.TryParse(args[1], out amount))
            {
                player.ChatMessage("Usage: /givepoints <Steam ID> <amount>");
                return;
            }

            if (AddPointsV1(args[0], amount))
            {
                player.ChatMessage("Done. New balance: " + GetPointsV1(args[0]) + ".");
            }
            else
            {
                player.ChatMessage("The change was refused (zero, too large, or the balance would leave 0 to " + MaxBalance + ").");
            }
        }

        // ---- Data ----

        private void LoadData()
        {
            try
            {
                data = Interface.Oxide.DataFileSystem.ReadObject<StoredData>(DataName);
            }
            catch (Exception ex)
            {
                loadFailed = true;
                PrintError("Could not read the data file: " + ex.GetType().Name + ". Saving is disabled until it is fixed.");
            }

            if (data == null)
            {
                data = new StoredData();
            }

            if (data.Balances == null)
            {
                data.Balances = new Dictionary<string, int>();
            }
        }

        private void SaveIfDirty()
        {
            if (!dirty || loadFailed)
            {
                return;
            }

            Interface.Oxide.DataFileSystem.WriteObject(DataName, data);
            dirty = false;
        }
    }
}
```

## How the code works

**Constants** at the top set the limits that define the contract: the largest single change (`MaxChange`), the largest balance (`MaxBalance`) and the API version. Keeping limits in constants makes them easy to document.

**`StoredData`** is a small class that holds the data we write to disk: a *dictionary* (a lookup table) from the player's ID text to a whole number. It is `private` because the outside world should never touch it; other plugins reach the data only through the API methods. If `GetPointsV1` returned the dictionary itself, any plugin could change balances and bypass all checks.

**`Init()`** registers the administrator permission `pointsprovider.admin`. The name starts with the lower-case plugin name and a dot, the convention that Oxide enforces with a warning. It also loads the data. `ReadObject` creates and writes a default object when the file does not exist, and throws on malformed JSON, so the call sits inside `try` and `catch` (see [Malformed configuration recovery](Academy-L058-Malformed-configuration-recovery)). On a read failure the plugin logs an error and sets `loadFailed`, which stops saving so that an administrator can repair the file without having it overwritten.

**`OnServerInitialized()`** starts the saving timer `timer.Every(120f, SaveIfDirty)`: every two minutes, the plugin saves if something changed. Oxide destroys a timer when its owning plugin unloads, so nothing else needs cleaning (on Carbon this is not confirmed; see the callout above). **`OnServerSave()`** is a hook the server calls when it starts its own automatic save, so the points are written to disk at the same moment as the world. **`Unload()`** saves once more, so a reload does not lose recent changes.

**The public methods** are the API. Each has a version in the name (`...V1`) except `PointsApiVersion()`, which is the way a consumer asks which versions are available. They return simple values only: a whole number or true/false.

- `GetPointsV1` first checks that the ID looks like a player ID, then reads the balance, returning `0` for a player with none.
- `AddPointsV1` forwards to the private `ChangePoints`.
- `TrySpendPointsV1` rejects amounts below 1 or above `MaxChange` (so a negative amount cannot add points), checks that the player has enough, and then calls `ChangePoints` with a negative number.

**`ChangePoints`** is the one place where balances change. It rejects zero, oversized or invalid input. It computes the new balance using the larger `long` number type, so a very large value cannot overflow and wrap into a negative number, and refuses results below 0 or above `MaxBalance`. Then it fires the *question hook* `CanChangePointsV1`: any plugin that implements a method of that name and returns anything other than null refuses the change (an Academy convention for our own hook, not a rule of Oxide). If nobody refuses, the balance is stored, marked changed, and the *event hook* `OnPointsChanged` is fired with the user ID, the new balance and the change.

**`IsValidUserId`** is a helper that accepts only text up to twenty characters that parses as a number. It is `static` (it uses no instance data).

**`CmdPoints`** shows the caller's balance. **`CmdGivePoints`** checks the permission first, then validates the number and count of arguments with `TryParse`, then uses the public method so the same rules apply to commands and to other plugins.

**`LoadData` and `SaveIfDirty`** read and write the data file at `oxide/data/PointsProvider.json` (Carbon: `carbon/data/PointsProvider.json`).

## Expected behavior

If the plugin loads, you should see a console line that the plugin loaded and no compile errors. `/points` should show `0` for a new player. `/givepoints` without the permission should answer with the refusal message, and with the permission and valid arguments should print the new balance. A data file `PointsProvider.json` should appear in the data folder after the first save (within about two minutes or when the plugin unloads).

When `PointsAnnouncer` from lesson L081 is loaded, a successful change should produce a chat line for the affected online player. `/buyperk` should succeed once the player has 50 points and then reduce the balance by 50. These are expectations from reading the source; the example has not been compiled or run.

## Common mistakes

- **Changing the meaning of a published method.** If `GetPointsV1` suddenly returns the balance in a different unit, every consumer breaks silently. Add `GetPointsV2` and keep `V1` unchanged, perhaps for a long deprecation period.
- **Returning internal objects.** Returning `data` or the dictionary lets any caller edit your state. Return numbers, text or copies.
- **Skipping validation because "only my plugins call this".** A different author may call it tomorrow. Validate everything.
- **Throwing from API methods.** An exception inside an API method surfaces in the caller's code. Return `false`, `0` or `null` for failures and document it.
- **Forgetting to document hook parameters.** Consumers need the exact order and types. Keep a table like the one at the top.
- **A hook name that clashes.** Avoid Oxide's own names (`OnPlayerConnected`, `OnServerInitialized`). Use a prefix for your system.
- **Saving on every change.** It blocks the game for the duration of a disk write. The dirty flag with a timer is gentler.
- **A permission name without the plugin prefix.** `admin.points` triggers the "Missing plugin name prefix" warning on Oxide.
- **File name not equal to class name.** `Points.cs` for `PointsProvider` fails to load.

## Troubleshooting

| Symptom | Likely cause | What to do |
| --- | --- | --- |
| Console shows "Could not read the data file" | `PointsProvider.json` has a syntax error (for example a trailing comma) | Fix the JSON or delete the file; see [Malformed configuration recovery](Academy-L058-Malformed-configuration-recovery) |
| Points disappear after a restart | The plugin was unloaded before the timer or `Unload()` could save, or saving is disabled by `loadFailed` | Check the console for the error; fix the file |
| `/givepoints` says you lack permission | The permission was not granted, or granted to a different ID | Run `oxide.show user <id>` to check (Carbon: `c.show user <id>`) |
| Consumers see "did not answer" | Method name or version suffix differs from the document | Compare names letter by letter |
| Warning "Missing plugin name prefix" | A permission was registered without the lower-case plugin name and a dot | Rename it, for example `pointsprovider.admin` |

## Security considerations

An API turns your plugin into a service for every other plugin on the server. The risk is input you did not expect.

The naive version of a spending method:

*Fragment, not a complete file:*

```csharp
// Unsafe: trusts the caller completely.
public void SpendPoints(string userId, int amount)
{
    data.Balances[userId] -= amount;
}
```

This fails in several ways. A negative amount adds points. An unknown ID throws a `KeyNotFoundException` that surfaces in the caller. A balance can go below zero. Nothing is returned, so the caller cannot tell that it failed. There is no event, so other plugins never learn about the change, and no way for another plugin to refuse. If a chat command passes player-typed values straight through, the player controls all of this.

The safer version is `TrySpendPointsV1` in the complete example: validate amount and ID, check the balance, perform the change in one function, return a result, and announce the change. Other practices:

- Keep the permission check for administrator actions inside the command, and keep rules (limits, ranges) inside the API so that every caller meets them.
- Never accept a method name or hook name from a player.
- Do not write secrets, such as a database password, into a data file that other plugins can read.
- Public methods are callable by every plugin on the server. If an action is too powerful for that, do not expose it as an API; expose it only as an administrator command.

## Performance considerations

- API methods run on the main thread, inside whichever hook or command called them. Keep them short; a dictionary lookup is cheap, but scanning every player is not.
- Writing a data file touches the disk. The dirty flag plus the two-minute timer limits writes; `Unload()` covers a reload. A file that grows with every player is acceptable for a small system, and [Database integration](Academy-L087-Database-integration) discusses when to use a database.
- Each hook announcement reaches every plugin that implements it. Do not fire `OnPointsChanged` in a loop for thousands of players; batch or skip events.
- The timer is owned by the plugin, and Oxide destroys it on unload. You do not need to destroy it yourself in `Unload()`, but see [Timers and scheduled tasks](Academy-L083-Timers-and-scheduled-tasks) for cases where you do.

## Practice exercises

1. **Warm-up.** Add `public bool HasPointsV1(string userId, int amount)` that returns true when the balance is at least `amount`. Reject invalid input by returning false.
2. **Documentation.** Write a short table (name, arguments, result, failure behaviour) for `HasPointsV1` in the style of the contract table.
3. **Versioning.** Add `GetPointsV2` that returns text such as `"250 pts"`. Explain why `GetPointsV1` must remain unchanged.
4. **Refusing changes.** Write a small plugin, `PointsLimiter`, with `CanChangePointsV1(string userId, int change)` that refuses any single change above 5000. Say what happens to the provider's `AddPointsV1` call.
5. **Threat review.** List three ways another plugin might misuse `AddPointsV1` and say which line of `ChangePoints` stops each.

## Exercise solutions

<details>
<summary>Solution 1</summary>

*Fragment, not a complete file:*

```csharp
public bool HasPointsV1(string userId, int amount)
{
    if (amount < 1 || amount > MaxChange)
    {
        return false;
    }

    return GetPointsV1(userId) >= amount;
}
```
`GetPointsV1` already handles invalid IDs by returning 0.

</details>


<details>
<summary>Solution 2</summary>

`HasPointsV1(userId, amount)`: arguments text and whole number (1 to 100000). Returns true when the player has at least that many points; false when the amount is out of range, the ID is invalid or the balance is too low. Never throws.

</details>


<details>
<summary>Solution 3</summary>

*Fragment, not a complete file:*

```csharp
public string GetPointsV2(string userId)
{
    return GetPointsV1(userId) + " pts";
}
```
`GetPointsV1` must stay unchanged because plugins already compiled and installed expect a whole number. Changing it breaks them without warning. New behaviour gets a new name.

</details>


<details>
<summary>Solution 4</summary>

**PointsLimiter.cs** (complete file)

```csharp
namespace Oxide.Plugins
{
    [Info("PointsLimiter", "WildCat Studio", "1.0.0")]
    [Description("Refuses single point changes above 5000.")]
    public class PointsLimiter : RustPlugin
    {
        private object CanChangePointsV1(string userId, int change)
        {
            if (change > 5000 || change < -5000)
            {
                return false;
            }

            return null;
        }
    }
}
```
Returning a non-null value makes `ChangePoints` return false before storing anything, so `AddPointsV1` returns false and no `OnPointsChanged` is fired. Returning null means "no objection". This is the Academy's own convention for this custom hook.

</details>


<details>
<summary>Solution 5</summary>

Negative amount used to steal or print points: the range check at the top (`change < -MaxChange`) and, for spending, the `amount < 1` check. Huge value to overflow: `change > MaxChange` and the `long` calculation. Invalid or empty ID: `IsValidUserId`. A balance over the cap: `proposed > MaxBalance`.

</details>


## Knowledge check

**Question:** Why does the example put `V1` in the method names?

- Oxide requires it
- So a future `V2` can be added without changing what existing callers receive
- It makes the call faster
- It hides the method from other plugins

<details>
<summary>Show the answer</summary>

**Answer:** So a future `V2` can be added without changing what existing callers receive

Versioned names are a promise that old behaviour stays stable while new behaviour gets a new name.

</details>


**Question:** What should an API method return when it receives invalid input?

- Throw an exception
- Crash the plugin
- A documented failure value such as false or 0
- A random value

<details>
<summary>Show the answer</summary>

**Answer:** A documented failure value such as false or 0

Exceptions escape into the caller's code. A failure value lets the caller decide what to tell the player.

</details>


**Question:** Why does `ChangePoints` calculate with a `long`?

- It is faster
- The sum of two whole numbers cannot overflow into a negative value before it is checked
- Oxide requires long
- It saves memory

<details>
<summary>Show the answer</summary>

**Answer:** The sum of two whole numbers cannot overflow into a negative value before it is checked

Whole numbers wrap around when they exceed their maximum, so the calculation uses a larger type and checks the limits.

</details>


**Question:** Which is the better thing to return from an API?

- The private data dictionary
- A number, text or true/false
- Your internal `StoredData` object
- The plugin itself

<details>
<summary>Show the answer</summary>

**Answer:** A number, text or true/false

Simple values keep the plugins loosely connected and prevent callers from altering your state.

</details>


## Further reading

- [Oxide attributes guide](https://docs.oxidemod.com/guides/developers/attributes): how `[PluginReference]` lets plugins call each other's public methods.
- [Oxide Plugin source](https://github.com/OxideMod/Oxide.Core/blob/develop/src/Plugins/Plugin.cs): the `Call` members that make an API reachable.
- [uMod Economics plugin page](https://umod.org/plugins/economics): an example of a plugin that exists mainly as an API for other plugins; read its documented methods there.
- [uMod approval guide](https://umod.org/guides/development/approval-guide): rules for declaring dependencies and documenting plugins.
- [Oxide plugin guidelines](https://docs.oxidemod.com/guides/developers/plugin-guidelines): general guidance on keeping expensive work out of the main thread.


---

← [L081 Inter-plugin communication](Academy-L081-Inter-plugin-communication) | [L083 Timers and scheduled tasks](Academy-L083-Timers-and-scheduled-tasks) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
