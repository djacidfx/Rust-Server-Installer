[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# C# cheat sheet for Rust plugins


**Applies to:** Oxide and Carbon (plain C# is the same on both). Confidence: the syntax is standard C#. Which newer features compile and run on the server is **inferred** guidance; Oxide and Carbon publish no allowed-feature list.

> **Compatibility:** Rust plugins run on Unity's Mono with the .NET Framework 4.x library surface (`net48`). A compiler may accept newer syntax while the runtime lacks the library types it needs. The Academy therefore teaches conservative C#. This is Academy guidance (inferred), not a rule published by Oxide or Carbon. Test any newer feature on your own server before you rely on it.

For explanations, work through [C# syntax](Academy-L007-C-syntax) and the lessons linked in each section.

## Plugin skeleton

*Fragment, not a complete file:*

```csharp
using System;
using System.Collections.Generic;
using Oxide.Core;

namespace Oxide.Plugins
{
    [Info("Example", "Your Name", "1.0.0")]
    [Description("One sentence about the plugin.")]
    public class Example : RustPlugin
    {
        void Init()
        {
            // register permissions and commands here
        }
    }
}
```

Rules from the loader: the file name equals the class name; the class declaration is on one line and ends in a base type whose name ends in `Plugin`; the main class has no constructor; use the block `namespace Oxide.Plugins { }` form, never `namespace uMod.Plugins`.

## Types and variables

| Need | Syntax | Notes |
| --- | --- | --- |
| Whole number | `int count = 3;` | `long` for very large counts |
| Decimal | `float seconds = 2.5f;` | Unity uses `float`; the `f` suffix is required |
| Larger decimal | `double d = 2.5;` | |
| Yes or no | `bool ok = true;` | |
| Text | `string name = "Ada";` | |
| Player id number | `ulong id = 76561190000000000UL;` | `userID` is a `ulong` |
| Let the compiler infer | `var list = new List<string>();` | Only when the type is obvious |
| Constant | `const string Perm = "example.use";` | See [Enums, constants and static members](Academy-L101-Enums-constants-and-static-members) |
| Read-only field | `readonly int limit = 5;` | Set once |
| Fixed choices | `enum Mode { Off, On }` | |

See [Variables and data types](Academy-L008-Variables-and-data-types).

## Strings

| Need | Syntax |
| --- | --- |
| Interpolation | `$"Hello {player.displayName}"` |
| Format with numbers | `$"{value:0.0}"` |
| Literal braces | `$"{{ {value} }}"` |
| Older equivalent | `string.Format("Hello {0}", name)` |
| Join | `string.Join(", ", list)` |
| Check empty | `string.IsNullOrEmpty(text)` |
| Compare ignoring case | `string.Equals(a, b, StringComparison.OrdinalIgnoreCase)` |
| Build repeatedly | `var sb = new System.Text.StringBuilder(); sb.Append(text);` |

An interpolated expression that uses a colon, such as a conditional, needs parentheses. See [Strings and interpolation](Academy-L009-Strings-and-interpolation).

## Operators and decisions

*Fragment, not a complete file:*

```csharp
int a = 7 % 3;                       // remainder: 1
bool both = ready && allowed;        // and
bool either = ready || allowed;      // or
bool not = !ready;                   // not
string label = count > 0 ? "some" : "none";   // conditional operator

if (count > 10) { /* ... */ }
else if (count > 5) { /* ... */ }
else { /* ... */ }

switch (mode)
{
    case Mode.On:
        // ...
        break;                       // every section must end in break, return or throw
    default:
        break;
}
```

Use the classic `switch` statement, not a switch expression. See [Boolean logic and conditionals](Academy-L011-Boolean-logic-and-conditionals).

## Loops

*Fragment, not a complete file:*

```csharp
for (int i = 0; i < list.Count; i++) { }
foreach (var item in list) { }       // throws if list is null
while (condition) { }
```

`break` leaves a loop and `continue` skips to the next pass. Never modify a collection while you loop over it. See [Loops](Academy-L012-Loops).

## Collections

| Need | Syntax |
| --- | --- |
| Array | `var a = new string[3];` or `new[] { "a", "b" }` |
| List | `var l = new List<string>(); l.Add("x"); l.Contains("x"); l.Remove("x"); l.Count` |
| Dictionary | `var d = new Dictionary<ulong, double>();` |
| Safe read | `double v; if (d.TryGetValue(id, out v)) { }` |
| Test key | `d.ContainsKey(id)` |
| Set | `d[id] = 5;` |

The indexer on a dictionary throws if the key is missing. See [Arrays, lists and collections](Academy-L013-Arrays-lists-and-collections) and [Dictionaries](Academy-L014-Dictionaries).

## Methods

*Fragment, not a complete file:*

```csharp
void Greet(BasePlayer player, string text = "Hello")   // optional parameter
{
    if (player == null) return;
}

bool TryReadAmount(string input, out int amount)        // out parameter
{
    return int.TryParse(input, out amount);
}

int Twice(int x) => x * 2;                              // expression-bodied member
```

Use `int.TryParse`, never `int.Parse`, on text a player typed. See [Methods, parameters and return values](Academy-L015-Methods-parameters-and-return-values).

## Classes

*Fragment, not a complete file:*

```csharp
class PlayerRecord
{
    public string Name = "";
    public double LastUsed;
    public List<string> Notes = new List<string>();
}
```

A plain `class` with public fields serialises cleanly to JSON through Newtonsoft.Json. See [Classes, objects and inheritance](Academy-L016-Classes-objects-and-inheritance) and [Configuration classes](Academy-L054-Configuration-classes).

## Null safety and errors

*Fragment, not a complete file:*

```csharp
string text = player?.displayName ?? "unknown";   // ?. and ??

try
{
    var data = Interface.Oxide.DataFileSystem.ReadObject<Dictionary<string, int>>("Example");
}
catch (Exception ex)
{
    PrintWarning("Could not read data: " + ex.GetType().Name);
    PrintWarning("Check the data file with a JSON validator and keep a copy of it before changing anything.");
}
```

`ReadObject<T>` throws on malformed JSON, so wrap it. See [Null values and exception handling](Academy-L017-Null-values-and-exception-handling).

## Attributes, delegates and LINQ

| Need | Syntax |
| --- | --- |
| Attribute | `[ChatCommand("hello")]` above a method |
| Callback lambda | `timer.Once(5f, () => Puts("done"));` |
| Action type | `Action<BasePlayer> callback = p => { };` |
| LINQ (needs `using System.Linq;`) | `list.Where(x => x != null).ToList()` |

LINQ allocates memory, so keep it out of hot hooks. See [Lambdas, delegates and LINQ basics](Academy-L102-Lambdas-delegates-and-LINQ-basics) and [Attributes, namespaces and access modifiers](Academy-L018-Attributes-namespaces-and-access-modifiers).

## Avoid in Rust plugins

These items are **inferred** guidance. Each depends on the language version the compiler uses and on library types the .NET Framework 4.x runtime may not provide. Oxide's compiler defaults to a very new language version on its `develop` branch and Carbon uses a preview version, so the compiler may accept them even where the runtime cannot support them.

| Avoid | Example | Use instead |
| --- | --- | --- |
| Records | `record Point(int X, int Y);` | A plain `class` |
| `init` setters | `public int X { get; init; }` | `{ get; set; }` or a public field |
| File-scoped namespace | `namespace Oxide.Plugins;` | Block `namespace Oxide.Plugins { }` (the loader scans lines; the file-scoped form is unconfirmed) |
| Switch expression | `x switch { 1 => "a", _ => "b" }` | `switch` statement or `if`/`else` |
| Ranges and indices | `list[^1]`, `arr[1..3]` | `list[list.Count - 1]` and a loop |
| Nullable annotations | `string? name` | Plain `string` and explicit null checks |
| Default interface members | `interface I { void M() { } }` | An abstract class or a helper method |
| `using` declaration | `using var f = ...;` | A `using ( ... ) { }` block |
| Top-level statements | code outside any class | A plugin class with methods |
| Collection expressions | `int[] a = [1, 2];` | `new[] { 1, 2 }` |
| Raw string literals | `"""text"""` | Normal strings with `\n` |
| Primary constructors | `class P(int x)` | Fields set in `Init()` (the main plugin class must not have a constructor) |
| `required` members | `required string Name` | Defaults in the class |
| `??=` | `x ??= new List<int>();` | `if (x == null) x = new List<int>();` |
| Target-typed `new()` | `List<int> l = new();` | `new List<int>()` |
| Relational patterns | `x is > 5 and < 10` | `x > 5 && x < 10` |
| Static local functions | `static int F() { }` inside a method | A private method |
| `async` and `await` for game logic | `await Task.Delay(1000);` | `timer.Once`, or a documented web request callback; game and Unity calls must stay on the main thread |
| Value tuples | `(int, string) pair` | A small class. Whether `System.ValueTuple` exists at runtime on the server is unverified |
| `System.Reflection` | `typeof(X).GetMethod(...)` | Avoid it. uMod's approval guide forbids it, and Oxide may sandbox it (unverified) |

Acceptable and used throughout the Academy: plain classes, `List<T>`, `Dictionary<K,V>`, lambdas, `$""` interpolation, `?.`, `??`, `out var`, expression-bodied members and `nameof`.

> **Unverified:** The effective C# language version that your Oxide or Carbon build applies to plugins is not documented by Oxide or Carbon for your release. Use `#error version` in a throwaway plugin or read the compiler log on your server to see it, and test each newer feature before depending on it.

## Where the facts come from

- Language version defaults: [Microsoft language versioning](https://learn.microsoft.com/en-us/dotnet/csharp/language-reference/language-versioning) states that .NET Framework defaults to C# 7.3 and that a newer version than the target's default is unsupported.
- Plugin rules: [Oxide plugin guidelines](https://docs.oxidemod.com/guides/developers/plugin-guidelines).
- Loader constraints (class on one line, no constructor, file name equals class name): see [Metadata and naming conventions](Academy-L027-Metadata-and-naming-conventions) and [Creating an empty plugin](Academy-L026-Creating-an-empty-plugin).


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
