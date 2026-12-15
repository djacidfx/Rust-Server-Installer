[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L009 Strings and interpolation

| | |
| --- | --- |
| Module | 2 · C# fundamentals |
| Level | Beginner |
| Time | About 30 minutes |
| Framework | General |

**What you will learn**

- Create strings and use escape sequences for quotes and backslashes
- Build messages with interpolation, string.Format and StringBuilder
- Use common string methods such as Trim, Contains, Replace, Substring and Split
- Compare text without being caught out by capital letters
- Limit and clean player-supplied text before showing or storing it

**Before you start**

- [L008 Variables and data types](Academy-L008-Variables-and-data-types)


## In plain English

A **string** is a piece of text: a chain of characters such as `"Hello, raider"`. Chat messages, player names, command names, file paths and configuration text are all strings. Almost every plugin spends most of its time building strings to show to players or write to the console, so this lesson is worth understanding well.

Two facts shape everything else.

- A string literal is written between **double quotes**. A single character (type `char`) uses single quotes. `"A"` is a string of length one; `'A'` is a character.
- Strings are **immutable**, which means they can never be changed after they are created. Every operation that seems to change a string, such as converting it to upper case, actually produces a **new** string and leaves the old one alone. If you forget this you will write `name.ToUpper();` on its own line, wonder why nothing happened, and need to write `name = name.ToUpper();` instead.

You can build a string three main ways.

1. **Concatenation** joins pieces with `+`: `"Hello, " + name + "!"`.
2. **Interpolation** puts the values inside the text using a `$` before the opening quote and braces around each expression: `$"Hello, {name}!"`. This is the form to prefer, because you can read the message as it will appear.
3. **Composite formatting** uses numbered holes: `string.Format("Hello, {0}!", name)`. It is older, and interpolation is the readable equivalent. Interpolation is normally compiled into a `string.Format` call anyway.

Inside the braces you can place any expression and optionally a **format string** after a colon: `{health:F0}` prints a decimal number with zero digits after the point. You can also set a minimum width with a comma (`{name,10}`), though chat is not fixed-width so you will rarely need that.

Because quotes mark the start and end of a string, you need a way to put a quote *inside* one. You use an **escape sequence**: a backslash followed by a letter. The ones you will use are `\"` for a double quote, `\\` for a backslash (important in Windows paths), `\n` for a new line and `\t` for a tab.

## Compatibility and framework notes

String handling is part of C# and the .NET libraries, so it is the same on Oxide and Carbon. The example is an Oxide-style plugin (`namespace Oxide.Plugins`, `RustPlugin`) and is expected to load on Carbon from `carbon/plugins` as well.

Conservative C# applies: `$"..."` interpolation dates from C# 6 and is safe everywhere. Avoid the newer string forms: **raw string literals** (text between triple quotes, C# 11) and multi-line interpolation tricks that need newer compilers. As Academy guidance (inferred, not an Oxide or Carbon rule): the Rust server runtime is the older .NET Framework family, so stick to the classic forms shown here. Microsoft's interpolation page notes that raw and multi-line forms depend on newer language versions.

Two subtle points specific to plugin work:

- Interpolation and `string.Format` use the **current culture** of the machine by default. On a server whose regional settings use a comma as the decimal separator, a value of 1.5 can print as `1,5`. For text you display to players this is usually fine. For text you save to a file or send to another program, specify the invariant culture so the output is the same everywhere. The example below shows how.
- Oxide's `Puts` has an overload that takes a format string plus arguments. Do not pass player text where a format string is expected. The Security section explains why.

> **Unverified:** Game members such as `BasePlayer` and `player.displayName` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

> **Unverified:** Which rich text tags (for example `<color=...>`) the Rust client renders in chat messages sent by a plugin is not documented in the sources this course relies on. The example removes angle brackets from player text as a precaution; check the behaviour on your own server.

## Step by step

#### 1. Create the file

Create `StringTour.cs`. The file name must equal the class name, capital letters included. Paste the code from Complete example and save.

#### 2. Copy it to the plugin folder

On Windows (PowerShell):

```powershell
Copy-Item .\StringTour.cs C:\rustserver\oxide\plugins\
```

On Ubuntu (bash):

```bash
cp StringTour.cs ~/rustserver/oxide/plugins/
```

Use your own server folder, and `carbon/plugins` on Carbon. The server compiles the file by itself. This step needs a server with Oxide or Carbon installed; [lesson L019](Academy-L019-Creating-a-development-server-using-Rust-Server-Installer) builds one. Until then you can still read the code and the explanations.

#### 3. Read the console

You should see three lines printed at start-up. One of them shows a backslash path and one shows quotation marks. Compare each with the text in the source to see how escape sequences print.

#### 4. Try the commands in chat

- `/greet` replies with two messages built in two different ways.
- `/shout hello there` replies in capitals.
- `/shout` on its own shows the usage line.
- `/shout` followed by a very long sentence shows the text cut to the allowed length.
- `/shout <color=red>hi</color>` shows the angle brackets removed.
- `/report` shows a multi-line message built with a `StringBuilder`.

#### 5. Experiment

Change `MaxShoutLength` to 10, save, and run `/shout` with a long sentence. Then change the `ToUpperInvariant()` call to `ToLowerInvariant()` and observe the difference.

## Complete example

**StringTour.cs** (complete file)

```csharp
using System;
using System.Globalization;
using System.Text;

namespace Oxide.Plugins
{
    [Info("String Tour", "Your Name", "1.0.0")]
    [Description("Shows how to build and clean up strings")]
    public class StringTour : RustPlugin
    {
        private const int MaxShoutLength = 80;

        private void OnServerInitialized()
        {
            string server = "Dev Server";
            int slots = 100;

            // Interpolation: values go straight into the text.
            Puts($"StringTour: {server} has {slots} slots.");

            // Escape sequences: \\ is one backslash, \" is one double quote.
            Puts("StringTour: plugin folder is C:\\rustserver\\oxide\\plugins");
            Puts("StringTour: she said \"hello\" to the raiders.");
        }

        [ChatCommand("greet")]
        private void GreetCommand(BasePlayer player, string command, string[] args)
        {
            string name = player.displayName;
            float health = player.health;

            // Interpolation with a format string: F0 means no digits after the point.
            player.ChatMessage($"Hello, {name}! Health: {health:F0}");

            // The same idea with numbered holes.
            player.ChatMessage(string.Format("You are {0} on {1}.", name, "Dev Server"));

            // For text meant for files or other programs, use the invariant culture.
            string forFile = health.ToString("F1", CultureInfo.InvariantCulture);
            Puts("StringTour: stored health text = " + forFile);
        }

        [ChatCommand("shout")]
        private void ShoutCommand(BasePlayer player, string command, string[] args)
        {
            if (args.Length == 0)
            {
                player.ChatMessage("Usage: /shout <text>");
                return;
            }

            // Join the typed words back into one sentence and remove outer spaces.
            string text = string.Join(" ", args).Trim();

            if (string.IsNullOrEmpty(text))
            {
                player.ChatMessage("There is nothing to shout.");
                return;
            }

            // Cut long text to the allowed length (naive code would skip this).
            if (text.Length > MaxShoutLength)
            {
                text = text.Substring(0, MaxShoutLength);
            }

            // Remove angle brackets so players cannot paste formatting tags.
            text = text.Replace("<", "").Replace(">", "");

            player.ChatMessage($"You shouted: {text.ToUpperInvariant()}");
        }

        [ChatCommand("report")]
        private void ReportCommand(BasePlayer player, string command, string[] args)
        {
            StringBuilder builder = new StringBuilder();
            builder.AppendLine("--- Report ---");
            builder.Append("Name: ").AppendLine(player.displayName);
            builder.Append("Id: ").AppendLine(player.UserIDString);

            bool wantsDetails = args.Length > 0 && args[0].Equals("details", StringComparison.OrdinalIgnoreCase);
            if (wantsDetails)
            {
                builder.AppendLine("Details were requested.");
            }

            player.ChatMessage(builder.ToString());
        }
    }
}
```

## How the code works

**Three `using` lines.** `System` gives access to `StringComparison`; `System.Globalization` gives `CultureInfo`; `System.Text` gives `StringBuilder`. A `using` line only saves typing the full names.

**`OnServerInitialized`.** The first `Puts` uses interpolation: `$"StringTour: {server} has {slots} slots."`. The `$` must touch the opening quote with no space. Each `{...}` is replaced by the value of the expression inside, so the output reads `StringTour: Dev Server has 100 slots.` In the second line, each doubled backslash `\\` prints as one backslash, so the output is a normal Windows path. The third line uses `\"` to print quotation marks inside the text. Without the backslash the compiler would think the string ended at the first inner quote.

**`GreetCommand`.** `{health:F0}` converts the `float` to text with no decimals, so `87.6` prints as `88`. The next line produces the same kind of result with `string.Format("You are {0} on {1}.", name, "Dev Server")`: `{0}` is replaced by the first value after the format text, `{1}` by the second. This form is common in older plugins, so you must be able to read it. The last statement calls `health.ToString("F1", CultureInfo.InvariantCulture)`. `ToString` converts a number to text, `"F1"` asks for one digit after the point, and the invariant culture forces a point as decimal separator regardless of the server's regional settings.

**`ShoutCommand`.** This is the important one because the text comes from a player.

1. `args.Length == 0` handles the bare command, as in the previous lesson.
2. `string.Join(" ", args)` glues the array of typed words back into one string with a space between each. `.Trim()` removes spaces at the start and end. Notice that `Trim()` returns a new string, which is why the result is stored.
3. `string.IsNullOrEmpty(text)` is `true` when the string is `null` (no string at all) or has length zero. After trimming, a message made only of spaces becomes empty.
4. `text.Length` is the number of characters. If it is above the limit, `text.Substring(0, MaxShoutLength)` keeps the first `MaxShoutLength` characters. `Substring(start, length)` counts from 0, so the first argument says where to begin and the second how many characters to take. Calling `Substring` with a length longer than the text throws an error, which is why the length check comes first.
5. `Replace("<", "")` returns a copy with every `<` removed. Chaining two `Replace` calls works because each returns a string.
6. `ToUpperInvariant()` converts to capitals using culture-independent rules.

**`ReportCommand`.** A `StringBuilder` is a text buffer you can append to many times without creating a new string for each step. `AppendLine` adds text followed by a line break; `Append` adds text only. `Append("Name: ").AppendLine(player.displayName)` is a **chained call**: `Append` returns the same builder so you can call another method on it straight away. `ToString()` produces the final string. The comparison `args[0].Equals("details", StringComparison.OrdinalIgnoreCase)` checks for the word `details` in any capitalisation. Without the comparison option, `==` and `Equals` are **case-sensitive**: `"Details"` and `"details"` are different strings. The `&&` means "and", and it is checked left to right, so `args[0]` is only read after confirming that an argument exists.

**Other string methods you meet in the exercises.** `text.Contains("x")` is `true` when `text` includes `x`; it is case-sensitive. `text.IndexOf("x", StringComparison.OrdinalIgnoreCase)` returns the position of the first match, counting from 0, or `-1` when there is no match, and it can ignore capital letters. `text.Split(':')` cuts a string at every colon and returns an array (a fixed list) of the pieces, so `"a:b".Split(':')` gives two pieces, `a` and `b`.

## Expected behavior

If the plugin loads, you should see:

- Console lines that read `StringTour: Dev Server has 100 slots.`, then the plugin folder path with single backslashes, then `she said "hello" to the raiders.` with real quotation marks.
- `/greet` sends two chat lines with your display name. The first shows your health rounded to a whole number. A line in the console shows the health with one decimal and a point.
- `/shout hello there` replies `You shouted: HELLO THERE`.
- `/shout` with no text shows the usage line.
- A sentence longer than 80 characters should be cut to 80 characters before it is shown.
- `/shout <color=red>hi` should show the text without the angle brackets.
- `/report` sends a few lines with your name and ID. `/report DETAILS` adds the extra line.

## Common mistakes

| Mistake | Symptom | Fix |
| --- | --- | --- |
| `name.ToUpper();` as a statement on its own | Nothing changes | Strings are immutable. Store the result: `name = name.ToUpper();`. |
| `$ "text {x}"` with a space after `$` | Compile error | The `$` must touch the opening quote. |
| `"C:\rustserver"` | Compile error: unrecognised escape sequence `\r` or `\u` | Write `"C:\\rustserver"`, or use a verbatim string `@"C:\rustserver"`. |
| Forgetting `\"` inside quotes | The string ends early and the rest of the line becomes errors | Escape the inner quote. |
| `if (args[0] == "Details")` | The command only reacts to that exact capitalisation | Use `Equals(..., StringComparison.OrdinalIgnoreCase)`. |
| `{x:N0}` mixed up with `{x:F0}` | The output has commas you did not want, or lacks them | `N0` groups thousands; `F0` does not. |
| `$"Total: {a ? 1 : 2}"` | Compile error because of the colon | Put the conditional in parentheses: `{(a ? 1 : 2)}`. |
| Literal braces in an interpolated string such as `$"{ }"` | Error or missing text | Double them: `{{` and `}}`. |
| Calling `Substring(0, 80)` on a 20-character string | `ArgumentOutOfRangeException` | Check `Length` first. |
| Splitting the message across `+` signs and forgetting spaces | Words run together: `Hello,Alexyou` | Put the spaces inside the quotes. |

## Troubleshooting

**The compiler says "Unrecognized escape sequence".** You wrote a single backslash followed by a letter that C# does not know, usually in a Windows path. Double the backslash or use `@"..."` for the whole literal.

**Your message shows `{name}` literally.** You forgot the `$` in front of the opening quote, so the braces are just text.

**Your number shows `1,5` instead of `1.5`.** This is the culture effect. Use `ToString("F1", CultureInfo.InvariantCulture)` when the text must be machine-readable.

**A comparison that "should" match does not.** Check for invisible differences: capital letters, a trailing space, or a non-breaking space pasted from a web page. Trim and compare with `OrdinalIgnoreCase`.

**The console shows a `FormatException`.** A format string has a hole numbered higher than the number of arguments (`"{0} {1}"` with one argument), or contains unmatched braces. Count holes and arguments.

**A very long `/report` message is cut or looks wrong in chat.** Chat has practical limits on line length and on how a client lays out line breaks. Prefer several short messages for long output. The exact limits are not documented here.

## Security considerations

Player-supplied text is the single most common source of trouble in plugins. Treat every string a player types as **untrusted input**: it might be empty, enormous, full of control characters or crafted to confuse your code.

**Naive version:**

*Fragment, not a complete file:*

```csharp
// Unsafe: repeats whatever the player typed, in any length, to the whole server.
[ChatCommand("shout")]
private void NaiveShout(BasePlayer player, string command, string[] args)
{
    string text = string.Join(" ", args);
    PrintToChat(text);
    Puts(string.Format(text, player.displayName));
}
```

**Why it is unsafe:**

- **No length limit.** A player can send thousands of characters to every other player, flooding chat or the console.
- **Formatting injection.** If the client renders formatting tags in chat messages, a player can inject coloured text, fake system messages that look like they came from an administrator, or oversized text. Removing `<` and `>` is a simple precaution; whether the client honours such tags depends on the game, which is why the example treats it as a precaution rather than a guarantee.
- **Passing player text as a format string.** `string.Format(text, ...)` treats `{0}` and braces inside `text` as holes. A player who types `{5}` causes a `FormatException`, and a repeated error floods the log. The rule: the format string must always be text *you* wrote. Put player text *into* a hole (`string.Format("{0}", text)` or `$"{text}"`) and never use it *as* the format.
- **Impersonation.** A message shaped like `[Admin] restart in 1 minute` costs nothing to type. Always prefix output from player text with something the player cannot fake, such as the player's real name taken from `player.displayName`, or avoid relaying it at all.
- **Logs and files.** If you write player text to a log or a data file, trim and limit it, and treat new-line characters as dangerous in line-based files, because a player can forge extra log lines.

**Safer version:** the `ShoutCommand` in the example: check that there is text, trim, cap the length, strip the characters you do not want, and only then build the output yourself.

An additional rule: **do not use string checks as your only access control.** Comparing a name such as `player.displayName == "Admin"` is not authentication, because players choose their own names. Use permissions or the player's ID. The permissions lessons cover this.

## Performance considerations

- **Concatenation in loops creates garbage.** Each `+` allocates a new string. `a + b + c` in one expression is optimised into a single operation, so it is fine in a command. But `text = text + piece;` inside a loop over every player makes a new, longer string each pass. Use `StringBuilder` when you add many pieces, as the `/report` command does.
- **Do not build strings you will not send.** Building a debug message on every hit event, then discarding it when debugging is off, wastes time on a frequently called hook. Check the flag first, then build.
- **Cache fixed text.** A message that never changes belongs in a `const` or `static readonly` field (see [Enums, constants and static members](Academy-L101-Enums-constants-and-static-members)), not rebuilt on every call.
- **Prefer ordinal comparisons.** `StringComparison.Ordinal` and `OrdinalIgnoreCase` compare characters directly and avoid culture rules, which makes them faster and more predictable than culture-sensitive comparison.
- **Hooks and commands run on the main thread.** Keep text work short. The operations here take microseconds, but running them thousands of times per second for every entity is a different matter.

## Practice exercises

1. **Interpolate.** Rewrite `"Hello, " + name + "! Health: " + health` as an interpolated string with `{health:F0}`. (Easy)

2. **Escape it.** Print one console line that contains a Windows path and a quoted word, for example: `Edit "Rust" in C:\games\rust`. (Easy)

3. **Name tag.** Add `/tag <text>`. It should trim the text, reject it if it is empty or longer than 12 characters, and otherwise tell the player `Your tag is [TEXT]` using capitals. (Medium)

4. **Contains.** Add `/ban_word_check <text>`. It tells the player whether the typed text contains the word `cheat` in any capitalisation, using `IndexOf` with `StringComparison.OrdinalIgnoreCase` (see "Other string methods" above). (Medium)

5. **Safe splitter.** Add `/pair <key>:<value>`. Use `Split(':')` on the first argument. If the result does not have exactly two pieces, or either piece is empty after trimming, reply with usage; otherwise show both parts. (Harder)

## Exercise solutions

<details>
<summary>Solution 1</summary>

*Fragment, not a complete file:*

```csharp
string message = $"Hello, {name}! Health: {health:F0}";
```

</details>


<details>
<summary>Solution 2</summary>

*Fragment, not a complete file:*

```csharp
Puts("Edit \"Rust\" in C:\\games\\rust");
```

Each `\"` prints a quote and each `\\` prints a backslash.

</details>


<details>
<summary>Solution 3</summary>

*Fragment, not a complete file:*

```csharp
[ChatCommand("tag")]
private void TagCommand(BasePlayer player, string command, string[] args)
{
    string text = string.Join(" ", args).Trim();
    if (string.IsNullOrEmpty(text) || text.Length > 12)
    {
        player.ChatMessage("Usage: /tag <1 to 12 characters>");
        return;
    }

    text = text.Replace("<", "").Replace(">", "");
    player.ChatMessage($"Your tag is [{text.ToUpperInvariant()}]");
}
```

The `||` means "or". With an empty string, the first test is true and the second is never evaluated.

</details>


<details>
<summary>Solution 4</summary>

*Fragment, not a complete file:*

```csharp
[ChatCommand("ban_word_check")]
private void BanWordCheck(BasePlayer player, string command, string[] args)
{
    string text = string.Join(" ", args);
    bool found = text.IndexOf("cheat", StringComparison.OrdinalIgnoreCase) >= 0;
    player.ChatMessage(found ? "That text contains a blocked word." : "That text is fine.");
}
```

`IndexOf` returns the position of the match, or -1 when there is none. In the .NET Framework family, `string.Contains` has no overload that takes a comparison option, so `IndexOf` with `OrdinalIgnoreCase` is the safe, conservative choice. The `? :` expression picks one of two values; it is covered in the boolean logic lesson.

</details>


<details>
<summary>Solution 5</summary>

*Fragment, not a complete file:*

```csharp
[ChatCommand("pair")]
private void PairCommand(BasePlayer player, string command, string[] args)
{
    if (args.Length == 0)
    {
        player.ChatMessage("Usage: /pair <key>:<value>");
        return;
    }

    string[] parts = args[0].Split(':');
    if (parts.Length != 2 || parts[0].Trim().Length == 0 || parts[1].Trim().Length == 0)
    {
        player.ChatMessage("Usage: /pair <key>:<value>");
        return;
    }

    player.ChatMessage($"Key: {parts[0].Trim()}, value: {parts[1].Trim()}");
}
```

Splitting on `:` gives exactly two pieces only for text such as `a:b`. Text with no colon gives one piece, and text with two colons gives three.

</details>


## Knowledge check

**Question:** Why does `name.ToUpper();` on a line by itself appear to do nothing?

- `ToUpper` only works on chat messages
- Strings are immutable, so the method returns a new string that you must store
- The compiler removes the line
- `ToUpper` needs a `using` line

<details>
<summary>Show the answer</summary>

**Answer:** Strings are immutable, so the method returns a new string that you must store

String methods never change the original string. They return a new one, so the result must be assigned or used.

</details>


**Question:** Which line prints a message containing real double quotes around the word hello?

- `Puts("say "hello"");`
- `Puts('say "hello"');`
- `Puts("say \"hello\"");`
- `Puts("say /"hello/"");`

<details>
<summary>Show the answer</summary>

**Answer:** `Puts("say \"hello\"");`

A backslash before a quote is the escape sequence for a literal quote inside a string.

</details>


**Question:** What is wrong with `Puts(string.Format(playerText, 1))` when `playerText` came from a player?

- Nothing, as `Format` is always safe
- It prints the text in capitals
- The player controls the format string, so braces such as `{5}` can throw a `FormatException`
- It sends the text to every player

<details>
<summary>Show the answer</summary>

**Answer:** The player controls the format string, so braces such as `{5}` can throw a `FormatException`

The format string must be text you wrote. Player text belongs inside a hole, never as the format itself.

</details>


**Question:** You add the text of 500 players to one string with `text = text + piece;` in a loop. What is the better tool?

- A `const`
- `StringBuilder`
- `string.Format` inside the loop
- A larger `int`

<details>
<summary>Show the answer</summary>

**Answer:** `StringBuilder`

Each `+` allocates a new string. `StringBuilder` appends into a buffer and creates the final string once.

</details>


**Question:** What does `$"Hello, {name}!"` need in order to work?

- A `$` directly before the opening quote
- A `using System.Interpolation;` line
- A `Format` call around it
- Single quotes

<details>
<summary>Show the answer</summary>

**Answer:** A `$` directly before the opening quote

The `$` marks the literal as interpolated, so the braces are treated as expressions rather than text.

</details>


## Further reading

- [String interpolation](https://learn.microsoft.com/en-us/dotnet/csharp/language-reference/tokens/interpolated): the official reference for `$"..."`, format strings, alignment and escaped braces.
- [Composite formatting](https://learn.microsoft.com/en-us/dotnet/standard/base-types/composite-formatting): how `string.Format` and `{0}` holes work, useful for reading older plugins.
- [Built-in types](https://learn.microsoft.com/en-us/dotnet/csharp/language-reference/builtin-types/built-in-types): where `string` and `char` sit among the other types.
- [C# version history](https://learn.microsoft.com/en-us/dotnet/csharp/whats-new/csharp-version-history): shows that interpolation arrived in C# 6 and raw strings in C# 11, which is why this course avoids the latter.
- [Oxide: Best practices](https://docs.oxidemod.com/guides/developers/best-practices): the official advice on output volume, validation and caching.

Next: [Mathematical and comparison operators](Academy-L010-Mathematical-and-comparison-operators).


---

← [L008 Variables and data types](Academy-L008-Variables-and-data-types) | [L010 Mathematical and comparison operators](Academy-L010-Mathematical-and-comparison-operators) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
