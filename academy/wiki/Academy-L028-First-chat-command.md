[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L028 First chat command

| | |
| --- | --- |
| Module | 4 · Your first plugins |
| Level | Beginner |
| Time | About 35 minutes |
| Framework | Oxide |

**What you will learn**

- Register a chat command with the ChatCommand attribute
- Explain the three parameters of a chat command method
- Read optional arguments without crashing when none are typed
- Reply to the player and clean up text that a player typed

**Before you start**

- [L026 Creating an empty plugin](Academy-L026-Creating-an-empty-plugin)
- [L027 Metadata and naming conventions](Academy-L027-Metadata-and-naming-conventions)
- [L012 Loops](Academy-L012-Loops)
- [L013 Arrays, lists and collections](Academy-L013-Arrays-lists-and-collections)
- [L015 Methods, parameters and return values](Academy-L015-Methods-parameters-and-return-values)


## In plain English

A **chat command** is a message that starts with a slash, such as `/hello`, typed into Rust's chat window. Instead of being shown to other players, the server hands it to a plugin. The plugin runs a method and usually sends an answer back.

To make one, you write a method and put a label above it saying "this method answers `/hello`". The label is an **attribute** called `ChatCommand`. The method must accept three inputs, which the server fills in for you each time somebody types the command:

- the **player** who typed it, as a `BasePlayer` (the game's own type for a connected player),
- the **command** word that was typed, as text,
- the **arguments**, a list of words typed after the command, as an array of text. For `/hello Sam Jones` the arguments are the two words `Sam` and `Jones`.

A method that answers a command is often called a **command handler**.

The big new idea in this lesson is that *a player controls the arguments*. Anyone on the server can type anything after your command: nothing, a thousand letters, or text meant to confuse your plugin. Writing a command means writing it so that no input can make it fail. We start that habit with the very first command.

This lesson builds [project P01, Hello World](Academy-P01-Hello-World).

## Compatibility and framework notes

This lesson targets **Oxide-style plugins** (`RustPlugin`) and the same file is expected to load on **Carbon**, which documents `[ChatCommand("welcome")]` with the same three parameters `(BasePlayer player, string command, string[] args)` and says it works in chat only.

What differs:

- Carbon's `ChatCommand` attribute also accepts an optional help text as a second argument. Oxide's documented form takes only the name. The course uses the name only, which works on both.
- Carbon adds stackable attributes such as `[Permission]`, `[Cooldown]` and `[AuthLevel]` on command methods. They do **not** exist on Oxide, so they are not used here. Permissions on Oxide are checked by hand ([lesson L045](Academy-L045-Permission-registration)).
- There is a second command family for the cross-game base class `CovalencePlugin`: `[Command("name")]` with `(IPlayer player, string command, string[] args)`. It is a different API and is not mixed into this Rust example.
- A chat command cannot be run from the server console. Console commands are covered in [lesson L049](Academy-L049-Console-commands-and-command-contexts).

> **Unverified:** Everything here is source-reviewed only: not compiled, not executed, not runtime-qualified. Game members such as `BasePlayer`, `player.displayName` and `player.ChatMessage(...)` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

## Step by step

Use the development server from [lesson L019](Academy-L019-Creating-a-development-server-using-Rust-Server-Installer).

### 1. Create the file

Create `HelloWorld.cs` in your work folder. The file name must equal the class name, so the class will be `HelloWorld`.

### 2. Copy the complete example

Type the file from the next section. Read the comments as you go.

### 3. Copy it to the plugins folder

Windows (PowerShell):

```powershell
Copy-Item .\HelloWorld.cs "C:\RustServer\oxide\plugins\HelloWorld.cs"
```

Ubuntu (bash):

```bash
cp ./HelloWorld.cs /home/rust/server/oxide/plugins/HelloWorld.cs
```

For Carbon, use `carbon/plugins`.

### 4. Check the load line

Look in the server console for the line that says the plugin loaded. If you see an error, read the first one; [lesson L103](Academy-L103-Reading-logs-and-the-console-while-developing) helps with logs.

### 5. Join the server and test

Join your development server, open chat with the <kbd>Enter</kbd> key (or the key you have set), and type:

```text
/hello
```

Then try each of these and note what you see:

```text
/hello Sam
/hello Sam Jones
/hello
```

The last line is the same as the first, on purpose: a good command behaves the same every time.

### 6. Try the abuse cases

Type `/hello` followed by a very long word, then by something with angle brackets such as `<b>big</b>`. A well-written command shortens the long word and ignores the brackets. If yours does not, compare it with the example.

## Complete example

This is a first command that greets the player. The optional name is checked and cleaned before it is used.

**HelloWorld.cs** (complete file)

```csharp
using System.Text;

namespace Oxide.Plugins
{
    [Info("Hello World", "YourName", "1.0.0")]
    [Description("Answers /hello with a friendly greeting.")]
    public class HelloWorld : RustPlugin
    {
        // The longest name we are willing to repeat back to a player.
        private const int MaxNameLength = 20;

        [ChatCommand("hello")]
        private void HelloCommand(BasePlayer player, string command, string[] args)
        {
            // Start with the name the game already knows for this player.
            string name = player.displayName;

            // If the player typed a word after the command, use it instead.
            if (args.Length > 0)
            {
                string typed = CleanName(args[0]);
                if (typed.Length > 0)
                {
                    name = typed;
                }
            }

            player.ChatMessage("Hello, " + name + "! Welcome to the server.");
            Puts("Player " + player.displayName + " used /" + command);
        }

        // Keeps letters, digits, spaces and a few plain symbols. Drops everything else,
        // including the angle brackets used by chat formatting tags.
        private string CleanName(string text)
        {
            if (string.IsNullOrEmpty(text))
            {
                return string.Empty;
            }

            StringBuilder builder = new StringBuilder();
            foreach (char letter in text)
            {
                if (builder.Length >= MaxNameLength)
                {
                    break;
                }

                if (char.IsLetterOrDigit(letter) || letter == '-' || letter == '_')
                {
                    builder.Append(letter);
                }
            }

            return builder.ToString();
        }
    }
}
```

## How the code works

`using System.Text;` is a **using directive**: it lets us write `StringBuilder` without its long full name. `StringBuilder` is a helper for building a piece of text one character at a time. This line sits outside the namespace, at the very top. The rest of the file layout is the same as in [lesson L026](Academy-L026-Creating-an-empty-plugin).

`[Info(...)]` and `[Description(...)]` are the labels from [lesson L027](Academy-L027-Metadata-and-naming-conventions). The class is declared on one line and has no constructor.

`private const int MaxNameLength = 20;` is a constant whole number. Naming it means the limit has one home: change it once and every use follows.

`[ChatCommand("hello")]` is the attribute that registers the command. The name is written without a slash; players type the slash. The name is lowercase, as the guidelines ask.

`private void HelloCommand(BasePlayer player, string command, string[] args)` is the handler. The method name is free; the **parameters must be exactly these three types in this order**, or the command will not work as intended. `void` means it returns nothing.

`string name = player.displayName;` creates a variable, a named box for text. `displayName` is the name the player shows in game. We use it as the default.

`if (args.Length > 0)` asks: did the player type at least one word after the command? `Length` is how many items the array holds. This test is what makes the command safe when the player types just `/hello`. Without it, the next line would try to read the first item of an empty list and cause an error (an *index out of range* exception) that the server would log instead of greeting the player.

`string typed = CleanName(args[0]);` reads the first typed word (counting starts at 0, so the first item is `args[0]`) and passes it through our own cleaning method.

`if (typed.Length > 0)` protects against a word that becomes empty after cleaning, for example `<<<>>>`. In that case we keep the display name.

`player.ChatMessage("Hello, " + name + ...)` sends one message to this one player. The `+` joins pieces of text together.

`Puts(...)` writes a line to the server console so the administrator can see the command was used. `command` holds the word typed, here `hello`.

`CleanName` loops over the characters of the text with `foreach`. It stops once the result is 20 characters long, and keeps a character only if it is a letter, a digit, a dash or an underscore. `char.IsLetterOrDigit` is a ready-made C# test. The result is built in a `StringBuilder` and turned back into text with `ToString()`.

## Expected behavior

If the plugin loads, you should see the plugin's load line in the console. In game, `/hello` should answer with your own display name, for example `Hello, Alex! Welcome to the server.` `/hello Sam` should answer `Hello, Sam! Welcome to the server.` For `/hello Sam Jones` only the first word is used, so you should see `Sam`. A very long word should be cut to 20 characters. `/hello <b>big</b>` should be cleaned to `bbigb` because the angle brackets and the slash are dropped and the letters remain. Each use should print a line like `Player Alex used /hello` in the console.

Typing the command in the F1 console should not run it, because this is a chat command.

## Common mistakes

- **Wrong parameter list.** Writing `(BasePlayer player, string[] args)` or putting the parameters in another order. Symptom: the command does nothing and the console may report a problem. Fix: use `(BasePlayer player, string command, string[] args)` exactly.
- **Typing the slash in the attribute.** `[ChatCommand("/hello")]` registers a command that nobody can type. Write `"hello"`.
- **Reading `args[0]` without checking `args.Length`.** Symptom: an error in the console when a player types the command alone. Fix: test the length first, as in the example.
- **Forgetting that counting starts at zero.** The first word is `args[0]`, not `args[1]`.
- **Capital letters in the command name.** Convention is lowercase with underscores; players will be confused if `/Hello` and `/hello` behave differently.
- **Using a command name another plugin already uses.** Two plugins that share a command name can interfere with each other; the exact outcome is not covered by the sources used here. Rename yours (see [lesson L105](Academy-L105-Designing-commands-names-help-text-and-conflicts)).
- **Testing in the F1 console.** Chat commands only run from chat.

## Troubleshooting

**`/hello` shows as a normal chat line.** The plugin is not loaded, or the attribute is misspelled. Check the console for the load line, then check `ChatCommand` spelling and the quotes.

**The game reports an unknown command or ignores it.** A command that no loaded plugin registered is not handled. Confirm the plugin is loaded (the console shows its load line), then reload with `oxide.reload HelloWorld` (Carbon: `c.reload HelloWorld`).

**An error mentioning "Index was outside the bounds of the array".** You read an argument that was not typed. Add the `args.Length` check.

**The player name shows with strange symbols.** Display names can contain any characters the player chose. That is why the example cleans any word a player types before repeating it. The `displayName` default is not cleaned, which is acceptable here only because the reply goes back to the same player; do not copy it into a message for other people without cleaning it.

**The command works for you but not for others.** Nothing in this example checks permission, so it works for everyone; if others cannot use it, they are not seeing the same plugin. Check that they are on the same server and not on a different copy.

## Security considerations

Commands are the main way players reach your code, so every command needs a security mindset. Here are the three things that go wrong first.

**Naive version.** Imagine this handler that repeats whatever is typed to all players:

*Fragment, not a complete file:*

```csharp
[ChatCommand("shout")]
private void ShoutCommand(BasePlayer player, string command, string[] args)
{
    string text = args[0];
    foreach (BasePlayer other in BasePlayer.activePlayerList)
    {
        other.ChatMessage(text);
    }
}
```

**Why it is unsafe.** First, with no arguments, `args[0]` fails. Second, there is no length limit, so a player can fill everyone's chat with one huge line. Third, there is no permission, so every player, including a brand-new one, can send messages that look like server announcements and impersonate staff. Fourth, chat text supports formatting tags in angle brackets, so a player can colour, resize or hide parts of the line and make fake official messages. Fifth, there is no cooldown, so a player can repeat it in a loop (spam).

**Safer version.** Check the argument count, cap the length, remove tags, require a permission, label the sender, and limit how often a player can use it. The example above shows the first three ideas for a command that only answers the sender. [Lesson L031](Academy-L031-Server-broadcasts) adds permission and sender labels for broadcasts, and [lesson L051](Academy-L051-Cooldowns-and-rate-limiting) covers cooldowns.

The rule behind all of this: **never trust text a player typed**. Check it, shorten it and clean it before you use it.

> **Security:** A command that echoes player text to other people needs a permission check, a length limit, formatting-tag removal and a rate limit. Replying only to the sender, as in this lesson, is the lowest-risk form.

## Performance considerations

A chat command runs only when somebody types it, so it is cheap by itself. The cost comes from what it does. This handler runs on the server's main thread, the thread that also runs the game. A command that loops over many items or reads a file each time delays everyone's frame.

Three cheap habits: keep handlers short and return early on bad input, do not build text with `+` inside long loops (use `StringBuilder`, as `CleanName` does), and log with `Puts` only what an administrator needs. Printing a console line for every command is fine here; on a busy command it would fill the log.

## Practice exercises

1. Add a second command `/bye` that replies `Goodbye, <display name>!`.
2. Change `/hello` so that with no arguments it tells the player how to use the command: `Type /hello or /hello YourName`.
3. Make `/hello` accept several words and greet all of them, for example `/hello Sam Jones` replies `Hello, Sam Jones!`. Keep the length limit for the whole name.
4. Add a constant for the greeting text and use it in the reply so the wording is changed in one place.
5. Write a short list of five inputs you would try to break `/hello` (empty, huge, symbols and so on) and run each one.

## Exercise solutions

<details>
<summary>Solution 1</summary>

Add a second method with its own attribute:

*Fragment, not a complete file:*

```csharp
[ChatCommand("bye")]
private void ByeCommand(BasePlayer player, string command, string[] args)
{
    player.ChatMessage("Goodbye, " + player.displayName + "!");
}
```

Place it inside the class, next to `HelloCommand`. It uses the same three-parameter shape.

</details>


<details>
<summary>Solution 2</summary>

Add an `else` branch to the `if (args.Length > 0)` block that sends the help line and returns, or send the help line when `args.Length == 0` before the greeting. The key point is that the check on `args.Length` comes before any use of `args[0]`.

</details>


<details>
<summary>Solution 3</summary>

Join the words with `string.Join(" ", args)` and clean the joined text. The cleaner must then also keep the space character, so extend the test to `letter == ' '`. Because the limit of 20 is applied inside `CleanName`, the whole name stays short. Remember that `string.Join` needs no extra using line.

</details>


<details>
<summary>Solution 4</summary>

Add `private const string GreetingStart = "Hello, ";` next to `MaxNameLength` and write `player.ChatMessage(GreetingStart + name + "! Welcome to the server.");`. A later lesson moves such texts into a configuration file.

</details>


<details>
<summary>Solution 5</summary>

Useful inputs: no argument; one very long word of 100 letters; a word of only symbols such as `!!!`; a word with angle brackets; a word with a number. Expected results: the command greets by display name, cuts the long word to 20 characters, falls back to the display name for symbols, drops the brackets, and keeps digits.

</details>


## Knowledge check

**Question:** Which parameter list does a ChatCommand method on an Oxide RustPlugin use?

- (string text)
- (BasePlayer player, string[] args)
- (BasePlayer player, string command, string[] args)
- (ConsoleSystem.Arg arg)

<details>
<summary>Show the answer</summary>

**Answer:** (BasePlayer player, string command, string[] args)

Chat commands take the player, the command word and the argument array. The last form belongs to console commands.

</details>


**Question:** A player types just /hello. What does args contain?

- One item with the text hello
- An empty array with Length 0
- null
- The player's name

<details>
<summary>Show the answer</summary>

**Answer:** An empty array with Length 0

Arguments are only the words after the command; with none typed the array is empty, so reading args[0] would fail.

</details>


**Question:** Why must a command that repeats player text to everyone be treated with care?

- Because Rust forbids chat commands
- Because players can send very long text, formatting tags or messages that look official
- Because it makes the plugin file name wrong
- Because it cannot be reloaded

<details>
<summary>Show the answer</summary>

**Answer:** Because players can send very long text, formatting tags or messages that look official

Text typed by players is untrusted. Without limits and checks, it can be used for spam and impersonation.

</details>


**Question:** Where does a ChatCommand run from?

- The in-game chat window
- Only the server console
- Only RCON
- The Steam overlay

<details>
<summary>Show the answer</summary>

**Answer:** The in-game chat window

ChatCommand registers a chat-only command; console commands use ConsoleCommand and a different handler.

</details>


## Further reading

- [Oxide attributes](https://docs.oxidemod.com/guides/developers/attributes) - documents ChatCommand and ConsoleCommand and their handler shapes.
- [Oxide: your first plugin](https://docs.oxidemod.com/guides/developers/my-first-plugin) - the official tutorial's hello command with a permission check.
- [Carbon commands](https://carbonmod.gg/devs/features/commands) - Carbon's command attributes, including the Carbon-only ones this lesson avoids.
- [Oxide plugin guidelines](https://docs.oxidemod.com/guides/developers/plugin-guidelines) - input validation and naming rules for commands.
- [Oxide.CSharp attribute source](https://github.com/OxideMod/Oxide.CSharp/blob/develop/src/Covalence/Plugin.cs) - where the Covalence Command and Permission attributes are defined.


---

← [L027 Metadata and naming conventions](Academy-L027-Metadata-and-naming-conventions) | [L029 Console logging](Academy-L029-Console-logging) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
