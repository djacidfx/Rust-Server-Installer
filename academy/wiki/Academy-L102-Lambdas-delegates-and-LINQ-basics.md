[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L102 Lambdas, delegates and LINQ basics

| | |
| --- | --- |
| Module | 2 · C# fundamentals |
| Level | Intermediate |
| Time | About 40 minutes |
| Framework | General |

**What you will learn**

- Explain what a delegate is and read the Action and Func types
- Write a lambda expression and explain what it captures
- Use Where, Select, OrderBy, Any, Count and FirstOrDefault on a list
- Use a lambda with timer.Once and clean the timer up safely

**Before you start**

- [L013 Arrays, lists and collections](Academy-L013-Arrays-lists-and-collections)
- [L014 Dictionaries](Academy-L014-Dictionaries)
- [L015 Methods, parameters and return values](Academy-L015-Methods-parameters-and-return-values)
- [L017 Null values and exception handling](Academy-L017-Null-values-and-exception-handling)


## In plain English

Until now your code did things directly: call a method, get an answer. This lesson is about handing a **piece of code** to another method so it can run it later or run it many times. That sounds odd, but you have been using it already. When Oxide runs a timer for you and calls your code after five seconds, you handed it a piece of code to call back.

### Delegates

A **delegate** is a variable type that holds a method. Just as an `int` variable holds a number, a delegate variable holds "something you can call". A delegate type describes the shape of the method it can hold: what it takes in and what it gives back. You rarely invent delegate types. C# ships two general ones:

- **`Action`** holds a method that takes nothing and returns nothing. `Action<BasePlayer>` takes a player and returns nothing. (Oxide's own `timer.Once(5f, someAction)` takes an `Action`.)
- **`Func<int, int>`** holds a method that takes an `int` and returns an `int`. In `Func<A, B, R>` the **last** type is the return type and the earlier ones are inputs.

### Lambdas

A **lambda expression** is a short, nameless method written in place. The arrow `=>` reads "goes to". On its left are the inputs, on its right is what to do:

*Fragment, not a complete file:*

```csharp
// takes a price, returns the price reduced by ten percent
Func<int, int> sale = price => price * 90 / 100;

int newPrice = sale(200);   // 180
```

`price => price * 90 / 100` is the lambda. The `Func<int, int>` variable `sale` now holds it, and `sale(200)` calls it. With no inputs you write empty parentheses: `() => Puts("hello")`. With several statements you use braces and `return`.

A lambda can use variables from the code around it. That is called **capturing**, and a lambda that does it is a **closure**. Imagine a lambda that sends a reminder to `player`. It carries `player` with it, even though it runs later, long after the command method has finished. This is powerful and also the main source of lambda bugs, because the world may have changed by the time it runs. The player may have disconnected.

### LINQ

**LINQ** (said "link", short for Language Integrated Query) is a set of ready-made methods that work on any list or array. They take lambdas as arguments, so a lot of loops can be replaced by one readable line. To use them, add `using System.Linq;` at the top of the file. The ones you will use most:

| Method | What it does |
| --- | --- |
| `Where(x => condition)` | Keeps only the items for which the condition is true |
| `Select(x => something)` | Turns each item into something else, such as a name |
| `OrderBy(x => key)` | Sorts by a key, smallest first (`OrderByDescending` reverses) |
| `Take(n)` | Keeps only the first `n` items |
| `Any(x => condition)` | True if at least one item matches |
| `Count(x => condition)` | How many items match |
| `FirstOrDefault(x => condition)` | The first match, or `null` when nothing matches |
| `ToList()` / `ToArray()` | Turns the result into a real list or array |

A LINQ chain is **lazy**: `Where` and `Select` only describe the work, and the work happens when you finally loop over the result or call something like `ToArray()`. Until then nothing has been computed.

You will build a plugin, `PriceBoard`, with a shop list and three commands that use all of this.

## Compatibility and framework notes

This lesson targets both Oxide and Carbon. Lambdas, delegates and LINQ method syntax are plain C# 3-era features, available on the .NET Framework 4.x library that Rust plugins run on, and identical on both. The example is an Oxide-style source plugin using `timer.Once`, which Oxide's timer documentation describes (`Timer Once(float seconds, Action callback)` and `Timer.Destroy()`). Carbon is expected to load it; Carbon also offers `timer.In`, which this lesson does not use.

What differs between frameworks is where files go (`oxide/plugins` versus `carbon/plugins`) and the grant command (`oxide.grant` versus `c.grant`).

> **Note:** Academy guidance, inferred: stay with LINQ in method syntax (`items.Where(...)`). The query-expression form (`from x in items where ...`) works too but adds nothing for beginners. Avoid newer extras such as tuple-returning lambdas and static lambdas until you have confirmed what your server's compiler and runtime accept.

> **Unverified:** Game members such as `BasePlayer` and `player.IsConnected` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

> **Unverified:** The documentation reviewed for this course does not confirm whether pending timers are automatically destroyed when a plugin is unloaded (for Carbon this is unknown). The example therefore keeps the timer and destroys it in `Unload()`.

> **Unverified:** The documentation reviewed confirms that `timer.Once` returns a `Timer` with a `Destroy()` method, but it does not state which namespace the `Timer` type itself lives in. The example names it as `Timer` with no extra `using` line; if your compiler reports it as unknown or ambiguous, check the type in your IDE.

All code is source-reviewed only: not compiled, not executed, not runtime-qualified.

## Step by step

1. Create `PriceBoard.cs`; the class name is `PriceBoard` and the file name must match it exactly.
2. Paste the complete example below and save.
3. Copy it into `oxide/plugins` (Oxide) or `carbon/plugins` (Carbon). The commands are below this list.
4. Check the console for `PriceBoard` version `1.0.0`.
5. Grant yourself the permission: Oxide `oxide.grant user YourName priceboard.use`, Carbon `c.grant user YourName priceboard.use`.
6. In game try `/cheap`, `/cheap 20`, `/cheap abc`, `/item rope`, `/item nothing`, `/stock`, and `/remind` (twice quickly, then wait five seconds).
7. While a reminder is pending, reload the plugin and confirm there is no error in the console when the five seconds pass.

On Windows (PowerShell):

```powershell
Copy-Item .\PriceBoard.cs C:\rustserver\oxide\plugins\PriceBoard.cs
```

On Ubuntu (bash):

```bash
cp ./PriceBoard.cs /home/rust/server/oxide/plugins/PriceBoard.cs
```

Replace the example folders with your own server folder.

## Complete example

Oxide-style plugin, save as `PriceBoard.cs`.

**PriceBoard.cs** (complete file)

```csharp
using System;
using System.Collections.Generic;
using System.Linq;

namespace Oxide.Plugins
{
    [Info("PriceBoard", "WildCat Studio", "1.0.0")]
    [Description("Teaches lambdas, delegates and LINQ with a small shop price list.")]
    public class PriceBoard : RustPlugin
    {
        private const string UsePermission = "priceboard.use";
        private const int MaxResults = 10;
        private const int DefaultMaxPrice = 50;
        private const float ReminderDelay = 5f;

        private class ShopItem
        {
            public string Name;
            public int Price;
            public bool InStock;
        }

        private readonly List<ShopItem> items = new List<ShopItem>();

        // Key: player ID text. Value: the timer that is waiting to send that player a reminder.
        private readonly Dictionary<string, Timer> reminders = new Dictionary<string, Timer>();

        // A delegate field: holds a lambda that takes a price and returns a price.
        private Func<int, int> saleRule = price => price * 90 / 100;

        private void Init()
        {
            permission.RegisterPermission(UsePermission, this);

            items.Add(new ShopItem { Name = "rope", Price = 15, InStock = true });
            items.Add(new ShopItem { Name = "lantern", Price = 30, InStock = true });
            items.Add(new ShopItem { Name = "toolbox", Price = 60, InStock = false });
            items.Add(new ShopItem { Name = "generator", Price = 120, InStock = true });
        }

        private void Unload()
        {
            // Stop any reminder that has not fired yet.
            foreach (Timer pending in reminders.Values)
            {
                pending.Destroy();
            }

            reminders.Clear();
        }

        [ChatCommand("cheap")]
        private void CheapCommand(BasePlayer player, string command, string[] args)
        {
            if (!HasUse(player))
            {
                return;
            }

            int maxPrice = DefaultMaxPrice;
            if (args.Length > 0 && (!int.TryParse(args[0], out maxPrice) || maxPrice < 1))
            {
                player.ChatMessage("Usage: /cheap [highest price]");
                return;
            }

            // Where keeps matches, OrderBy sorts, Take limits, Select builds text.
            string[] lines = items
                .Where(item => item.InStock && item.Price <= maxPrice)
                .OrderBy(item => item.Price)
                .Take(MaxResults)
                .Select(item => $"{item.Name} {saleRule(item.Price)}")
                .ToArray();

            if (lines.Length == 0)
            {
                player.ChatMessage("Nothing in stock at that price.");
                return;
            }

            player.ChatMessage("Sale prices: " + string.Join(", ", lines));
        }

        [ChatCommand("item")]
        private void ItemCommand(BasePlayer player, string command, string[] args)
        {
            if (!HasUse(player))
            {
                return;
            }

            if (args.Length == 0)
            {
                player.ChatMessage("Usage: /item <name>");
                return;
            }

            // FirstOrDefault returns null when nothing matches.
            ShopItem found = items.FirstOrDefault(item =>
                string.Equals(item.Name, args[0], StringComparison.OrdinalIgnoreCase));

            if (found == null)
            {
                player.ChatMessage("No such item.");
                return;
            }

            string stock = found.InStock ? "in stock" : "sold out";
            player.ChatMessage($"{found.Name}: {found.Price} (sale {saleRule(found.Price)}), {stock}");
        }

        [ChatCommand("stock")]
        private void StockCommand(BasePlayer player, string command, string[] args)
        {
            if (!HasUse(player))
            {
                return;
            }

            int inStock = items.Count(item => item.InStock);
            bool anySoldOut = items.Any(item => !item.InStock);
            player.ChatMessage($"{inStock} of {items.Count} items in stock. Sold out items: {(anySoldOut ? "yes" : "no")}.");
        }

        [ChatCommand("remind")]
        private void RemindCommand(BasePlayer player, string command, string[] args)
        {
            if (!HasUse(player))
            {
                return;
            }

            string id = player.UserIDString;
            if (reminders.ContainsKey(id))
            {
                player.ChatMessage("A reminder is already on its way.");
                return;
            }

            // The lambda captures 'player' and 'id'. It runs later on the main thread.
            reminders[id] = timer.Once(ReminderDelay, () =>
            {
                reminders.Remove(id);

                // The player may have left in the meantime.
                if (player != null && player.IsConnected)
                {
                    player.ChatMessage("Reminder: check /cheap for today's sale prices.");
                }
            });

            player.ChatMessage($"I will remind you in {ReminderDelay} seconds.");
        }

        private bool HasUse(BasePlayer player)
        {
            if (permission.UserHasPermission(player.UserIDString, UsePermission))
            {
                return true;
            }

            player.ChatMessage("You do not have permission to use this command.");
            return false;
        }
    }
}
```

## How the code works

**Three `using` lines.** `System` gives `Func`, `StringComparison`; `System.Collections.Generic` gives `List` and `Dictionary`; `System.Linq` gives `Where`, `Select`, `OrderBy` and the rest. Without `using System.Linq;` the compiler says a list "does not contain a definition for Where".

**The delegate field.** `private Func<int, int> saleRule = price => price * 90 / 100;` stores a lambda in a field. Anywhere in the plugin, `saleRule(200)` runs it. If the shop owner later wants a different sale, you change one line. This is the heart of why delegates exist: **the behaviour becomes a value you can swap**.

**`/cheap`.** Read the chain from top to bottom as a pipeline.

- `items.Where(item => item.InStock && item.Price <= maxPrice)` keeps in-stock items at or below the price. `item` is just a name for "the current item"; you choose it.
- `.OrderBy(item => item.Price)` sorts the survivors from cheapest up.
- `.Take(MaxResults)` stops after ten.
- `.Select(item => $"{item.Name} {saleRule(item.Price)}")` turns each shop item into a piece of text. The lambda calls the other lambda, `saleRule`.
- `.ToArray()` runs the whole pipeline now and gives a text array, which `string.Join` glues together.

The argument check before it is worth reading closely: `args.Length > 0 && (!int.TryParse(args[0], out maxPrice) || maxPrice < 1)` only parses when an argument exists, and treats a non-number or a number below 1 as wrong. If there is no argument `maxPrice` stays at the default of 50.

**`/item`.** `FirstOrDefault` returns the first matching item or `null`. The code immediately checks `found == null` ([Null values and exception handling](Academy-L017-Null-values-and-exception-handling)). The lambda spans two lines for readability; the line break does not change anything.

**`/stock`.** `Count(item => item.InStock)` counts matches and `Any(item => !item.InStock)` answers yes or no. Notice `items.Count` (no brackets, no lambda) is the list's own size property; `items.Count(...)` with a lambda is the LINQ method.

**`/remind`.** This is the closure example. `timer.Once(ReminderDelay, () => { ... })` gives Oxide an `Action` to run after five seconds. The lambda captures `player` and `id`. When it runs it first removes its own entry from `reminders`, then checks the player is still there and connected before sending a message. The return value of `timer.Once` (a `Timer`) is kept in the dictionary so that the plugin can cancel it.

**`Unload()`** loops over any timers still waiting and calls `Destroy()` on each. That is the cleanup that stops a reminder running after the plugin that created it is gone.

**`HasUse`** is the same helper you met in [Methods, parameters and return values](Academy-L015-Methods-parameters-and-return-values).

## Expected behavior

If the plugin loads, the console should show `PriceBoard` and `1.0.0`. For a player with `priceboard.use`:

- `/cheap`: a line like "Sale prices: rope 13, lantern 27" (the 10 percent reduction rounds down in whole-number maths; the toolbox is excluded because it is sold out and the generator because it costs more than 50).
- `/cheap 200`: rope, lantern and generator in price order.
- `/cheap abc`: the usage line.
- `/item rope`: its price, sale price and stock state. `/item nothing`: "No such item."
- `/stock`: "3 of 4 items in stock. Sold out items: yes."
- `/remind`: an acknowledgement, then five seconds later the reminder. A second `/remind` within five seconds should say a reminder is already on its way.

A player without the permission sees only the refusal message.

## Common mistakes

- **Forgetting `using System.Linq;`.** The list has no `Where`. Add the line.
- **Forgetting `ToArray()` or `ToList()`.** A LINQ chain is lazy. If you store it and later change the list, the result changes too, and it may run more than once.
- **Using `Count` and `Count()` interchangeably.** `Count` is a property of lists; `Count(...)` is the LINQ method that takes a condition. Arrays use `Length`.
- **Assuming `FirstOrDefault` never returns `null`.** For reference types such as `ShopItem` it returns `null` when nothing matches. Check it.
- **Assuming `First()` is the same.** `First()` throws when nothing matches. Use `FirstOrDefault` and check for `null`.
- **Capturing a value that changes.** A lambda keeps the variable, not a snapshot. If you create several lambdas in a loop that capture the loop variable, check what each one sees when it runs.
- **Using the player inside a delayed lambda without checking.** The player may be gone, and `player.ChatMessage` on a missing player is a null-reference bug.
- **Lambda syntax slips.** `item -> item.Price` is not C#; use `=>`. A lambda with several statements needs braces and a `return` if it must give a value.
- **Not destroying timers you created.** See the security and performance notes.

## Troubleshooting

| Symptom | Likely cause | What to do |
| --- | --- | --- |
| Compiler: no definition for `Where`, `Select` or `OrderBy` | `using System.Linq;` missing | Add it |
| Compiler: cannot convert lambda to type | Wrong shape for the delegate, such as two inputs where `Func<int, int>` has one | Match the delegate's inputs and return type |
| `/item` throws an error for unknown names | `First()` used or `null` not checked | Use `FirstOrDefault` and test for `null` |
| Reminder arrives after a reload | Timer not destroyed on unload | Keep the `Timer` and call `Destroy()` in `Unload()` |
| Second `/remind` does nothing | By design: one pending reminder per player | Wait for the first to finish |
| Compiler: "Timer is an ambiguous reference" | A `using` for a namespace that also defines `Timer`, such as `System.Threading` | Remove that `using` or write the full name of the Oxide type |

## Security considerations

Lambdas and timers hand work to the future, and a player can start that work. Look at the naive reminder:

*Fragment, not a complete file:*

```csharp
[ChatCommand("remind")]
private void RemindCommand(BasePlayer player, string command, string[] args)
{
    timer.Once(300f, () => player.ChatMessage("Reminder!"));
}
```

It is unsafe in two ways. First, nothing stops one player typing `/remind` thousands of times. Each call creates a timer, and every timer holds the player in memory. A single bored player could fill the server's memory with timers and cause a flood of messages later. Second, when the timer fires the player may have left, and the unchecked call turns into an error.

The safe version in the example keeps at most one pending reminder per player (the dictionary check), removes the entry when the timer fires, checks that the player still exists and is connected, and destroys leftover timers on unload. The principle is general: **anything a player can trigger that schedules future work must be bounded**.

LINQ adds a second caution. Do not feed raw player text into a lambda that changes data. For example, `items.RemoveAll(item => item.Name == args[0])` lets any player delete items from the shop. Every command that changes data needs a permission check first, and the commands in this lesson that only read still check `priceboard.use`.

## Performance considerations

- **LINQ allocates memory.** Each `Where`, `Select` and `ToArray` creates small helper objects. The uMod approval guide specifically warns against LINQ-heavy allocation in plugins. For a command typed now and then this is fine. Do **not** put LINQ chains inside hooks that fire many times per second, for example something that runs on every hit or on every tick. Use a plain `foreach` there.
- **LINQ over a large list walks the whole list.** `FirstOrDefault` stops at the first match, but `Count(...)` and `OrderBy` visit everything. Sorting a large list on every call is expensive; sort once and keep the result.
- **A lambda that captures variables creates an object** to hold them. A lambda that captures nothing (such as `price => price * 90 / 100`) is cheaper. Keep timer lambdas small.
- **Hooks and timer callbacks run on the main thread.** A slow lambda in `timer.Once` stalls the game as surely as slow code in a hook does.
- **Destroy timers you no longer need.** Repeating timers that are never destroyed keep running and keep their captured objects alive.
- **Chain, then materialise once.** Call `ToArray()` or `ToList()` once at the end of a chain, not after every step.

See [Performance and memory management](Academy-L094-Performance-and-memory-management) for more.

## Practice exercises

1. **Easy.** Change `saleRule` so the discount is 20 percent, and confirm `/item lantern` shows the new sale price.
2. **Easy.** Add a `/sold` command that lists, with `Where` and `Select`, the names of items that are out of stock.
3. **Medium.** Add a `/priciest` command that finds the highest-priced in-stock item using `OrderByDescending` and `FirstOrDefault`. Handle the case where no items are in stock.
4. **Medium.** Write a method `private void ForEachItem(Action<ShopItem> work)` that loops over `items` and calls `work(item)`. Use it from a command with a lambda that adds each name to a `List<string>`.
5. **Harder.** Add a `Dictionary<string, Func<int, int>>` of named sale rules (`"half"`, `"tenoff"`), a `/rule <name>` command that selects one safely with `TryGetValue`, and use the selected rule in `/cheap`.

## Exercise solutions

<details>
<summary>Solution 1</summary>

*Fragment, not a complete file:*

```csharp
private Func<int, int> saleRule = price => price * 80 / 100;
```

Whole-number maths drops the remainder, so a 30 price becomes 24.

</details>


<details>
<summary>Solution 2</summary>

*Fragment, not a complete file:*

```csharp
string[] names = items.Where(item => !item.InStock).Select(item => item.Name).ToArray();
player.ChatMessage(names.Length == 0 ? "Everything is in stock." : "Sold out: " + string.Join(", ", names));
```

</details>


<details>
<summary>Solution 3</summary>

*Fragment, not a complete file:*

```csharp
ShopItem top = items
    .Where(item => item.InStock)
    .OrderByDescending(item => item.Price)
    .FirstOrDefault();

player.ChatMessage(top == null ? "Nothing in stock." : $"Priciest: {top.Name} {top.Price}");
```

`FirstOrDefault()` without a lambda returns the first item or `null` for an empty result.

</details>


<details>
<summary>Solution 4</summary>

*Fragment, not a complete file:*

```csharp
private void ForEachItem(Action<ShopItem> work)
{
    foreach (ShopItem item in items)
    {
        work(item);
    }
}

// In a command:
List<string> names = new List<string>();
ForEachItem(item => names.Add(item.Name));
```

The lambda captures `names`, so it fills the list from inside the method. Do not add or remove items from `items` itself inside the lambda while the loop is running.

</details>


<details>
<summary>Solution 5</summary>

Create `private readonly Dictionary<string, Func<int, int>> rules = new Dictionary<string, Func<int, int>>(StringComparer.OrdinalIgnoreCase);` and fill it in `Init` with `rules["half"] = price => price / 2;` and `rules["tenoff"] = price => price - 10 < 0 ? 0 : price - 10;`. In `/rule`, call `rules.TryGetValue(args[0], out chosen)`; when true assign `saleRule = chosen`, otherwise reply "No such rule." Because only keys you stored are accepted, a player cannot supply their own logic; they can only choose between rules you wrote. Add a permission check, because changing the rule affects everybody.

</details>


## Knowledge check

**Question:** In `Func<int, string>`, what do the two types mean?

- Two inputs
- One `int` input and a `string` return value
- A `string` input and an `int` return value
- No input and two return values

<details>
<summary>Show the answer</summary>

**Answer:** One `int` input and a `string` return value

For `Func`, the last type is the return type and the earlier ones are inputs.

</details>


**Question:** What does `items.Where(item => item.Price < 50)` give you?

- The first item cheaper than 50
- A number
- The items whose price is under 50, as a lazy sequence until you loop over it or call `ToArray()`
- A sorted list

<details>
<summary>Show the answer</summary>

**Answer:** The items whose price is under 50, as a lazy sequence until you loop over it or call `ToArray()`

`Where` filters; it does not run until the result is used.

</details>


**Question:** What does `FirstOrDefault` return for a reference type when nothing matches?

- An empty object
- It throws an exception
- `null`
- The last item

<details>
<summary>Show the answer</summary>

**Answer:** `null`

The default value of a reference type is `null`, so the result must be checked before use.

</details>


**Question:** Why does the reminder lambda check `player != null && player.IsConnected`?

- The player may have left before the timer fired
- Lambdas cannot use variables
- Timers only work for connected players
- `ChatMessage` requires it for syntax

<details>
<summary>Show the answer</summary>

**Answer:** The player may have left before the timer fired

A lambda runs later, so the situation it captured may have changed.

</details>


## Further reading

- [LINQ overview (Microsoft Learn)](https://learn.microsoft.com/en-us/dotnet/csharp/linq/): official introduction to the query methods.
- [Generics, lambdas and delegates (Microsoft Learn)](https://learn.microsoft.com/en-us/dotnet/csharp/fundamentals/types/generics): generics, with links to the lambda and delegate pages.
- [Oxide timers guide](https://docs.oxidemod.com/guides/developers/timers): how `timer.Once`, `Every` and `Repeat` work and how to destroy a timer.
- [uMod approval guide](https://umod.org/guides/development/approval-guide): a marketplace guide that warns against LINQ-heavy allocation and needless hooks.
- [Oxide plugin guidelines](https://docs.oxidemod.com/guides/developers/plugin-guidelines): caching, avoiding repeated work and keeping the main thread free.


---

← [L101 Enums, constants and static members](Academy-L101-Enums-constants-and-static-members) | [L108 Writing readable code: naming, comments and structure](Academy-L108-Writing-readable-code-naming-comments-and-structure) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
