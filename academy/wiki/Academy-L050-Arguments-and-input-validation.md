[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L050 Arguments and input validation

| | |
| --- | --- |
| Module | 6 · Permissions and commands |
| Level | Intermediate |
| Time | About 45 minutes |
| Framework | Oxide |

**What you will learn**

- Describe what an argument array contains and why every element is untrusted text
- Parse numbers with TryParse and enforce a minimum and a maximum
- Explain integer overflow and prevent it with wider types or a range check
- Resolve a target player by SteamID, exact name or a unique partial name, and refuse ambiguity
- Use an allow-list instead of trusting an item name

**Before you start**

- [L048 Administrative commands](Academy-L048-Administrative-commands)
- [L049 Console commands and command contexts](Academy-L049-Console-commands-and-command-contexts)
- [L019 Creating a development server using Rust Server Installer](Academy-L019-Creating-a-development-server-using-Rust-Server-Installer)


## In plain English

When a player types `/safe_give Alice wood 500`, the plugin receives the words after the command as an **array**: an ordered row of values numbered from zero. Here `args[0]` is `Alice`, `args[1]` is `wood` and `args[2]` is `500`. Every element is **text**, even the one that looks like a number. The plugin must turn it into a number, and the player may have typed `abc`, `-5`, `99999999999`, an empty message, or something designed to confuse the plugin.

**Input validation** means checking that what a player typed is acceptable before using it. It has a fixed order of questions:

1. **Is it there?** Are there enough arguments?
2. **Is it the right shape?** Can the text be turned into a number, if a number is expected?
3. **Is it in range?** Is the number at least a sensible minimum and at most a sensible maximum?
4. **Is it allowed?** Is the item on the list of things this command may hand out?
5. **Does it point at exactly one thing?** Does the typed player name identify one player, or none, or several?
6. **Is the caller allowed to do this to that target?** (You met this in [Administrative commands](Academy-L048-Administrative-commands).)

Treat every typed value as untrusted until it has passed these questions. This protects you from three kinds of trouble. Some are mistakes by a well-meaning admin, such as a typo that gives 10,000 items. Some are crashes: an error thrown by unexpected input fills the log and may leave a command half done. And some are deliberate abuse by someone who found a permission they should not have, or a weakness in your arithmetic.

Two ideas deserve a careful definition.

**Integer overflow.** A C# `int` is a whole number stored in 32 bits, which can hold values from about minus 2.1 billion to plus 2.1 billion. Multiply or add past the top and the value does not stop: by default it **wraps around** to a large negative number, with no error. So `3,000,000 * 1,000` does not give three billion; it gives a negative number. A plugin that trusts the result may give nothing, or give a negative amount, or pass a nonsense value to the game.

**The wrong-player problem.** If you find a player by checking whether their name *contains* the typed text, then `/safe_give al ...` matches `Alan`, `Alice` and `Walter`. Taking the first match gives the item to whichever name happens to come first in an internal list. That is a bug at best and a griefing tool at worst. The safe rule is: accept a SteamID (exact), or an exact name, or a partial name only when it matches exactly one player; otherwise list the candidates and do nothing.

## Compatibility and framework notes

- **Targets:** Oxide-style `RustPlugin` source (`namespace Oxide.Plugins`), which Carbon also loads. Source-reviewed only: not compiled, not executed, not runtime-qualified.
- **Same on both:** `[ChatCommand]` handlers, `permission.RegisterPermission`, `permission.UserHasPermission`, `BasePlayer.activePlayerList`.
- **Carbon-only:** nothing in this lesson needs a Carbon attribute. Carbon's `[Permission]` and `[Cooldown]` attributes can sit above the same handler (a labelled Carbon sketch is in [Cooldowns and rate limiting](Academy-L051-Cooldowns-and-rate-limiting)); the validation inside the handler is identical.
- **Covalence (a different API surface):** a `[Command]` handler receives `IPlayer` and the same `string[] args`. Validation of the array is identical; only the player type differs.
- **Names of game items:** the item short names in the example (`wood`, `stones`, `metal.fragments`, `scrap`) are conventional Rust short names, but the sources used for this course do not list them. Check them against your server before relying on them.

> **Unverified:** Game members such as `BasePlayer.displayName`, `BasePlayer.userID`, `ItemManager.CreateByName` and `BasePlayer.GiveItem` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies. In particular, what `CreateByName` returns for an unknown short name (the example assumes `null`) and what `GiveItem` does when the inventory is full are not confirmed.

> **Unverified:** Whether the chat system keeps a quoted name such as `"Big Bob"` together as one argument is not confirmed. The example therefore asks staff to use a SteamID for names that contain spaces.

## Step by step

1. Create `SafeGive.cs` and paste in the complete example.
2. Copy it into `oxide/plugins` (Carbon: `carbon/plugins`) and confirm the load line.
3. Grant yourself the permission from the server console. Oxide: `oxide.grant user <yourSteamID> safegive.use`. Carbon: `c.grant user <yourSteamID> safegive.use`.
4. On a private test server with two test accounts, run these commands in chat and compare the replies with the table in "Expected behavior":

```text
/safe_give
/safe_give 76561198000000001 wood
/safe_give 76561198000000001 wood abc
/safe_give 76561198000000001 wood -5
/safe_give 76561198000000001 wood 99999999999
/safe_give 76561198000000001 rocket.launcher 1
/safe_give al wood 10
/safe_give 76561198000000001 wood 10
```

5. Try a partial name with two test accounts whose names share a few letters, and confirm the plugin refuses and lists both rather than picking one.
6. Change `MaxAmount` to 200, save the file (the server reloads it) and repeat the oversize test.

## Complete example

**SafeGive.cs** (complete file)

```csharp
using System;
using System.Collections.Generic;
using System.Globalization;

namespace Oxide.Plugins
{
    [Info("SafeGive", "WildCat Studio", "1.0.0")]
    [Description("Gives allow-listed items to one clearly identified player, with every argument validated.")]
    public class SafeGive : RustPlugin
    {
        private const string PermUse = "safegive.use";
        private const int MinAmount = 1;
        private const int MaxAmount = 1000;
        private const long MaxPerCallerTotal = 5000;
        private const int MinPartialLength = 3;
        private const int MaxCandidatesShown = 5;

        private static readonly HashSet<string> AllowedItems =
            new HashSet<string>(StringComparer.OrdinalIgnoreCase) { "wood", "stones", "metal.fragments", "scrap" };

        private readonly Dictionary<string, long> givenByCaller = new Dictionary<string, long>();

        private void Init()
        {
            permission.RegisterPermission(PermUse, this);
        }

        [ChatCommand("safe_give")]
        private void CmdGive(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, PermUse))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            if (args == null || args.Length < 2 || args.Length > 3)
            {
                player.ChatMessage("Usage: /safe_give <SteamID or name> <item> [amount]");
                return;
            }

            string itemName = args[1].ToLowerInvariant();
            if (!AllowedItems.Contains(itemName))
            {
                player.ChatMessage("That item is not on the allowed list: " + string.Join(", ", new List<string>(AllowedItems).ToArray()));
                return;
            }

            int amount = 1;
            if (args.Length == 3)
            {
                if (!int.TryParse(args[2], NumberStyles.None, CultureInfo.InvariantCulture, out amount))
                {
                    player.ChatMessage("The amount must be a whole number made of digits only.");
                    return;
                }
            }

            if (amount < MinAmount || amount > MaxAmount)
            {
                player.ChatMessage("The amount must be between " + MinAmount + " and " + MaxAmount + ".");
                return;
            }

            string error;
            BasePlayer target = ResolveTarget(args[0], out error);
            if (target == null)
            {
                player.ChatMessage(error);
                return;
            }

            long already;
            givenByCaller.TryGetValue(player.UserIDString, out already);
            if (already + (long)amount > MaxPerCallerTotal)
            {
                player.ChatMessage("This would pass your limit for this session (" + MaxPerCallerTotal + ").");
                return;
            }

            var item = ItemManager.CreateByName(itemName, amount);
            if (item == null)
            {
                player.ChatMessage("The game does not know that item.");
                return;
            }

            target.GiveItem(item);
            givenByCaller[player.UserIDString] = already + amount;

            player.ChatMessage("Gave " + amount + " x " + itemName + " to " + target.UserIDString + ".");
            Puts("AUDIT " + player.UserIDString + " gave " + amount + " " + itemName + " to " + target.UserIDString);
        }

        private BasePlayer ResolveTarget(string text, out string error)
        {
            error = null;

            ulong id;
            if (ulong.TryParse(text, NumberStyles.None, CultureInfo.InvariantCulture, out id))
            {
                foreach (BasePlayer candidate in BasePlayer.activePlayerList)
                {
                    if (candidate.userID == id)
                    {
                        return candidate;
                    }
                }
                error = "No connected player has that SteamID.";
                return null;
            }

            List<BasePlayer> exact = new List<BasePlayer>();
            List<BasePlayer> partial = new List<BasePlayer>();
            foreach (BasePlayer candidate in BasePlayer.activePlayerList)
            {
                string name = candidate.displayName ?? string.Empty;
                if (string.Equals(name, text, StringComparison.OrdinalIgnoreCase))
                {
                    exact.Add(candidate);
                }
                else if (text.Length >= MinPartialLength && name.IndexOf(text, StringComparison.OrdinalIgnoreCase) >= 0)
                {
                    partial.Add(candidate);
                }
            }

            if (exact.Count == 1)
            {
                return exact[0];
            }

            List<BasePlayer> pool = exact.Count > 1 ? exact : partial;
            if (pool.Count == 1)
            {
                return pool[0];
            }

            if (pool.Count == 0)
            {
                error = text.Length < MinPartialLength
                    ? "Use a SteamID, an exact name, or at least " + MinPartialLength + " letters of a name."
                    : "No connected player matches that name.";
                return null;
            }

            List<string> shown = new List<string>();
            for (int i = 0; i < pool.Count && i < MaxCandidatesShown; i++)
            {
                shown.Add(pool[i].UserIDString + " (" + SafeName(pool[i]) + ")");
            }
            error = "More than one player matches. Use a SteamID: " + string.Join(", ", shown.ToArray());
            return null;
        }

        private static string SafeName(BasePlayer player)
        {
            string name = player.displayName ?? "unknown";
            name = name.Replace("<", string.Empty);
            return name.Length > 20 ? name.Substring(0, 20) : name;
        }
    }
}
```

## How the code works

**Usings.** `using System;`, `System.Collections.Generic` and `System.Globalization` import the namespaces (named groups of code) that hold `StringComparer`, `HashSet` and `List`, and `NumberStyles`/`CultureInfo`. Plugins that use these types must import them.

**The limits are constants.** `MinAmount`, `MaxAmount`, `MaxPerCallerTotal` and the rest are named once at the top. An owner reading the file can see the policy, and you change it in one place.

**The allow-list.** `AllowedItems` is a `HashSet<string>`, a collection that answers "is this value in the set?" quickly. It is built with `StringComparer.OrdinalIgnoreCase` so `Wood` and `wood` match. The code lower-cases the name and checks the set **before** calling the game, so a player cannot obtain `rocket.launcher` by naming it. Think of it as a guest list: names not on it do not get in.

**The argument gate.** `args.Length < 2 || args.Length > 3` rejects too few and too many words. It also protects `args[1]` and `args[2]` from being read when they do not exist.

**Parsing the amount.** `int.TryParse(text, NumberStyles.None, CultureInfo.InvariantCulture, out amount)` has three jobs. `TryParse` returns `false` instead of throwing. `NumberStyles.None` accepts digits only, so `-5`, `+5`, `1e3` and `5 ` fail. The invariant culture removes any dependence on the server's regional settings. The `out amount` part is an **out parameter**: the method writes its result into the variable you pass. A value that is too big for an `int`, like `99999999999`, also fails at this step.

**The range gate.** Even digits-only numbers can be zero or huge, so the next check enforces a minimum and a maximum.

**Resolving the target.** `ResolveTarget` returns a player or `null`, and fills `error` with the reason. First it tries the text as a SteamID: digits-only text is looked up by the exact `userID` number. Otherwise it walks the connected players once, collecting exact name matches and partial matches. One exact match wins. Several players with the same exact name are treated as ambiguous. A partial match is used only if the text has at least three characters and exactly one player matches. If there are zero matches or several, the method returns `null` with a message that lists up to five SteamIDs, so staff can repeat the command precisely.

**The overflow-safe total.** `givenByCaller` remembers how much each caller has handed out in this session. The comparison `already + (long)amount > MaxPerCallerTotal` casts to `long` (a 64-bit whole number) first, so the sum cannot wrap even if constants are changed later. The earlier range check already keeps `amount` small; the cast is a second safeguard.

**Giving the item.** `ItemManager.CreateByName(itemName, amount)` asks the game to build the item stack. The code checks for `null` and then calls `target.GiveItem(item)`. The audit line records both SteamIDs, the item and the amount; names are not logged.

**`SafeName`.** Player names are typed by players. The helper removes `<` (which starts rich-text tags in chat) and limits the length before the name is printed in a reply.

## Expected behavior

If the plugin loads and you hold the permission, you should expect the following replies (wording may differ by a few characters).

| Typed | Expected result |
| --- | --- |
| `/safe_give` | Usage line |
| `/safe_give <id> wood` | One piece of wood given (amount defaults to 1) |
| `/safe_give <id> wood abc` | "The amount must be a whole number made of digits only." |
| `/safe_give <id> wood -5` | Same digits-only refusal |
| `/safe_give <id> wood 99999999999` | Same digits-only refusal (too large for `int`) |
| `/safe_give <id> wood 5000` | Range message (limit 1000) |
| `/safe_give <id> rocket.launcher 1` | "That item is not on the allowed list" |
| `/safe_give al wood 10` | Refusal: fewer than three letters |
| A partial name matching two players | Refusal listing their SteamIDs |
| A player without the permission | "You do not have permission to use this command." |

A reload of the plugin resets the per-session totals.

## Common mistakes

- **Reading `args[2]` without checking the length.** It throws an error when the player typed fewer words.
- **Using `int.Parse`.** It throws on bad text and on numbers outside the `int` range. Use `TryParse`.
- **Validating the minimum but not the maximum** (or the reverse). A negative amount and a huge amount are different bugs.
- **Doing arithmetic in `int` and checking afterwards.** By then the number has wrapped. Check the inputs first, or widen to `long`.
- **Comparing names with `==` and different case.** Use `StringComparison.OrdinalIgnoreCase` for names.
- **Taking the first partial match.** Always count the matches.
- **Forgetting `using System.Globalization;`** and getting an error on `NumberStyles`.
- **Forgetting the permission check** because the argument checks "look like security". Argument validation does not replace authorisation.

## Troubleshooting

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Compile error "NumberStyles does not exist" | Missing `using System.Globalization;` | Add the using line |
| Everyone is refused as "not on the allowed list" | Short names differ from your game version | Check the real short names and edit the set |
| `CreateByName` returns nothing | Unknown short name | Keep the `null` check; fix the allow-list |
| Partial name never matches | Fewer than three characters, or the name has special characters | Use a SteamID |
| Name with spaces does not work | Quotes may not group words | Use a SteamID for such players |
| Limit message appears too early | Per-session totals persist until reload | Reload the plugin or raise the limit |
| Nothing at all happens | Wrong file name or class name | The file must be `SafeGive.cs` |

## Security considerations

### The naive version

*Fragment, not a complete file:*

```csharp
[ChatCommand("give")]
private void CmdGive(BasePlayer player, string command, string[] args)
{
    int amount = int.Parse(args[2]);
    int total = amount * 1000;
    BasePlayer target = null;
    foreach (BasePlayer p in BasePlayer.activePlayerList)
        if (p.displayName.Contains(args[0])) { target = p; break; }
    target.GiveItem(ItemManager.CreateByName(args[1], total));
}
```

Why each part is unsafe:

- **No permission check.** Anyone can run it.
- **`args[2]` and `int.Parse`.** Short commands throw an index error; bad text or large numbers throw a format or overflow error.
- **Overflow.** With `amount = 3000000`, `amount * 1000` is 3,000,000,000, which does not fit in an `int`. In normal C# arithmetic it wraps silently to minus 1,294,967,296. A negative stack size handed to the game is undefined behaviour you did not design.
- **Wrong player.** `Contains(args[0])` is case-sensitive, matches anywhere in the name, and `break` takes the first hit. The same typed text can reach different players depending on who is online and the order of the list.
- **Null target.** If nobody matches, `target.GiveItem` throws.
- **Unlimited item names.** `args[1]` goes straight to the game, so staff (or an attacker holding the permission) can create any item.
- **No record, no limit.** Mistakes and abuse are invisible.

### The safer version

`SafeGive` applies every question from the start of the lesson. For arithmetic you have two options. Widen to `long` as the example does, or ask the compiler to throw instead of wrapping:

*Fragment, not a complete file:*

```csharp
long total = (long)amount * 1000;          // cannot wrap for any int amount
int checkedTotal = checked(amount * 1000); // throws OverflowException instead of wrapping
```

Prefer clear range checks on the inputs; `checked` is a useful second net inside a `try` block.

### Further points

- **Echoing text.** Anything you print back (a name, a typed item) can contain characters that change how chat is drawn. Remove or limit characters, as `SafeName` does.
- **Log identifiers, not text.** The audit line holds SteamIDs, an item and an amount, which is enough to investigate.
- **Allow-lists beat block-lists.** Listing the five items you allow is more reliable than trying to list every item you forbid.
- **Validate again on every path.** If the same action is later exposed through a console command or a button, it must call the same checking code.
- **Do not trust hidden interface elements.** A button or a prefilled amount in an on-screen interface is still typed text by the time it reaches your handler.

## Performance considerations

- `ResolveTarget` walks `BasePlayer.activePlayerList` once. Cost grows with the number of connected players; for a command typed by staff that is negligible.
- It allocates two small lists per call. For a rare command that is fine. Avoid the pattern inside a hook that fires many times a second (see [Hook return values and plugin conflicts](Academy-L044-Hook-return-values-and-plugin-conflicts) for which hooks are hot).
- `HashSet` lookups are constant time, so a larger allow-list costs nothing noticeable.
- The per-caller dictionary has one entry per staff member who ran the command. It cannot grow without limit, but if you ever key a dictionary by a value players control, add a cleanup (see [Cooldowns and rate limiting](Academy-L051-Cooldowns-and-rate-limiting)).
- Keep the handler free of file or network work; it runs on the main thread.

## Practice exercises

1. **Easy.** Add `rope` to the allow-list and change `MaxAmount` to 250. Predict which of the test commands in "Step by step" change result.
2. **Easy.** Make the amount optional but default to 10 instead of 1.
3. **Medium.** Add a minimum partial-name length of 4 and make the error messages say the number from the constant.
4. **Medium.** Add a `/safe_take <player> <item> <amount>` command that reuses the same validation. Move the shared checks into a helper method so the two commands cannot drift apart.
5. **Hard.** The example refuses ambiguous names. Change `ResolveTarget` so that if the *caller* is one of the matches, it still refuses (it must not silently prefer the caller). Explain what bug that prevents.

## Exercise solutions

<details>
<summary>Solution 1</summary>

Add `"rope"` to the `HashSet` initialiser and set `MaxAmount = 250`. The `rocket.launcher` test still fails; `5000` still fails the range check; a command giving 300 wood now fails (it passed before). The `99999999999` test still fails earlier, at parsing, because it does not fit in an `int`.

</details>


<details>
<summary>Solution 2</summary>

Start with `int amount = 10;` instead of `1`. Because the default is assigned before the `if (args.Length == 3)` block, a command with only two arguments uses 10. Note the range check still runs, so the default must itself lie between `MinAmount` and `MaxAmount`.

</details>


<details>
<summary>Solution 3</summary>

Change `MinPartialLength` to `4`. The message already concatenates the constant, so it updates automatically. If you had typed the number inside the text, the message and the rule could disagree; this is the reason to use constants.

</details>


<details>
<summary>Solution 4</summary>

Create `private bool TryReadRequest(BasePlayer player, string[] args, out string itemName, out int amount, out BasePlayer target)` that performs the permission, count, allow-list, amount and target checks and sends the error itself. Both `/safe_give` and `/safe_take` call it and only differ in the final action. One copy of the checks means a fix applies to both commands.

</details>


<details>
<summary>Solution 5</summary>

Inside the partial-match branch, after collecting `partial`, treat any list containing the caller as ambiguous unless the typed text is an exact name or SteamID. The bug it prevents: staff typing a short fragment meant for another player but silently receiving the item themselves because their own name also matches. Refusing and listing candidates makes the intent explicit.

</details>


## Knowledge check

**Question:** Why use `int.TryParse` instead of `int.Parse` on typed text?

- It is shorter to write
- It reports failure without throwing an error
- It accepts any text
- It validates the range for you

<details>
<summary>Show the answer</summary>

**Answer:** It reports failure without throwing an error

`TryParse` returns false for bad text; you still need your own range check afterwards.

</details>


**Question:** What does `NumberStyles.None` change in `int.TryParse`?

- It allows decimals
- It allows negative numbers
- It accepts digits only
- It ignores the culture

<details>
<summary>Show the answer</summary>

**Answer:** It accepts digits only

With `None`, signs, spaces, decimals and exponents are rejected, which fits an amount that must be a plain whole number.

</details>


**Question:** What happens to `3000000 * 1000` stored in an `int` under default C# arithmetic?

- An error is thrown
- It becomes 3000000000
- It wraps to a negative number without an error
- It becomes zero

<details>
<summary>Show the answer</summary>

**Answer:** It wraps to a negative number without an error

The result does not fit in 32 bits; unchecked arithmetic wraps around silently.

</details>


**Question:** A typed partial name matches two connected players. What should the command do?

- Use the first one in the list
- Use the one whose name is shortest
- Refuse and list the candidates
- Use the caller

<details>
<summary>Show the answer</summary>

**Answer:** Refuse and list the candidates

Guessing can hand an item, or a punishment, to the wrong person.

</details>


## Further reading

- [Oxide plugin guidelines](https://docs.oxidemod.com/guides/developers/plugin-guidelines): the instruction to validate input and null-check results.
- [Oxide best practices](https://docs.oxidemod.com/guides/developers/best-practices): the security section on protecting secrets and validating input.
- [Oxide attributes](https://docs.oxidemod.com/guides/developers/attributes): the chat command handler signature.
- [Carbon commands](https://carbonmod.gg/devs/features/commands): the Carbon attribute versions of permission and cooldown checks.

Next: [Designing commands](Academy-L105-Designing-commands-names-help-text-and-conflicts) covers naming and help text; it follows this lesson in the course order.


---

← [L049 Console commands and command contexts](Academy-L049-Console-commands-and-command-contexts) | [L105 Designing commands: names, help text and conflicts](Academy-L105-Designing-commands-names-help-text-and-conflicts) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
