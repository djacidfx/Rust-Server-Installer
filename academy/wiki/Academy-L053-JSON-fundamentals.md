[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L053 JSON fundamentals

| | |
| --- | --- |
| Module | 7 · Configuration and data storage |
| Level | Beginner |
| Time | About 30 minutes |
| Framework | General |

**What you will learn**

- Name the six kinds of JSON value and write each one correctly
- Read a nested JSON file and describe what each part means
- Spot the common syntax mistakes: trailing commas, comments, single quotes
- Turn a small C# object into JSON text and back with Newtonsoft.Json

**Before you start**

- [L008 Variables and data types](Academy-L008-Variables-and-data-types)
- [L013 Arrays, lists and collections](Academy-L013-Arrays-lists-and-collections)
- [L014 Dictionaries](Academy-L014-Dictionaries)
- [L017 Null values and exception handling](Academy-L017-Null-values-and-exception-handling)


## In plain English

When you run a Rust server with plugins, the plugins need somewhere to keep their settings: how long to wait before greeting a player, which message to show, how many items a reward contains. They also need somewhere to keep information that should survive a restart, such as which players have already claimed a gift. Both kinds of information are written into ordinary text files, and the format of nearly all of those files is **JSON**.

JSON stands for JavaScript Object Notation, but you do not need to know JavaScript to use it. It is simply a set of rules for writing structured information as plain text, so that both a person and a program can read it. Oxide and Carbon store plugin settings and data as JSON files, and Oxide's documentation says they are produced with **Newtonsoft.Json**, a *library* (a ready-made piece of code that your own code can call) that converts between C# objects and JSON text. The same rules apply on every server, so learning them once pays off in every lesson that follows.

This lesson has no big plugin to build. Instead you learn the grammar, practise reading and writing it by hand, and then run a tiny plugin that shows a C# object turning into JSON text and back again. By the end you should be able to open any configuration file in `oxide/config` (or `carbon/configs` on Carbon) and understand what it says, and, just as important, tell why a file that looks fine to a human is rejected by the computer.

Some words you will meet:

- A **file** is a named piece of storage on disk. A **text file** holds only characters, so you can open it in Notepad, Visual Studio Code or `nano`.
- A **key** is a label, such as `"Delay"`, and a **value** is the information stored under that label, such as `5`.
- **Serialization** means turning something that exists in memory (a C# object) into text that can be saved. **Deserialization** is the reverse: reading the text and rebuilding the object.

## Compatibility and framework notes

This lesson is about the JSON format itself, so everything here applies to **both Oxide and Carbon**. JSON is defined once, independent of any game or framework. The grammar below comes from the JSON specification page listed under Further reading.

What differs between the frameworks is only where the files live:

| Item | Oxide | Carbon |
| --- | --- | --- |
| Plugin settings files | `oxide/config/` | `carbon/configs/` |
| Plugin data files | `oxide/data/` | `carbon/data/` |

Oxide's documentation describes its configs and data as JSON serialised with Newtonsoft.Json. Carbon's repository contains its own copies of the classes that read and write these files (`DataFileSystem`, `DynamicConfigFile`) using the same names as Oxide. The complete example below uses only Newtonsoft.Json calls (`JsonConvert.SerializeObject` and `JsonConvert.DeserializeObject`), so it should behave the same on both.

> **Unverified:** The Newtonsoft documentation listed under Further reading confirms `JsonConvert.SerializeObject(obj, Formatting.Indented)`. `DeserializeObject<T>` is its documented reverse, but its documentation page is not among the sources used for this course. None of those sources say which Newtonsoft.Json version Oxide or Carbon bundle, so very new or very old Newtonsoft features may be missing. The example uses only long-established calls.

> **Note:** The example is source-reviewed only: it has not been compiled, executed or runtime-qualified.

## Step by step

### Part 1: learn the shape of JSON

JSON has exactly six kinds of value. Everything in a JSON file is one of these.

1. **String**: text in double quotes, such as `"Welcome to the server"`. Single quotes are not allowed. A backslash starts an escape: `\"` is a quote character inside a string, `\\` is one backslash and `\n` is a line break.
2. **Number**: `5`, `0.25` or `-3`. No quotes. No thousands separators, and the decimal separator is always a dot, even if your computer is set to a language that normally uses a comma.
3. **true** or **false**: yes/no values, written in lower case, no quotes. They are called *booleans*.
4. **null**: means "there is no value here".
5. **Object**: a group of key/value pairs inside curly braces `{ }`. Each key is a string, a colon `:` follows it, then the value. Pairs are separated by commas. The order of the pairs does not matter.
6. **Array**: an ordered list of values inside square brackets `[ ]`, separated by commas. The order matters here.

Objects and arrays can contain other objects and arrays, which is how a file describes something complicated. Here is a made-up settings file for a greeting plugin, using all six value kinds:

```json
{
  "Welcome message": "Welcome to the server, {player}!",
  "Show message on connect": true,
  "Delay in seconds": 5,
  "Bonus scrap amount": 0.5,
  "Staff group": null,
  "Blocked names": ["admin", "owner"],
  "Rewards": {
    "Item shortname": "wood",
    "Amount": 100
  }
}
```

Read it from the top. The whole file is one object (the outer braces). It has seven keys. `"Blocked names"` holds an array of two strings. `"Rewards"` holds another object with two keys. `"Staff group"` is deliberately `null`.

### Part 2: write a file by hand

Create a folder for practice files somewhere outside your server, for example `Documents\json-practice` on Windows or `~/json-practice` on Ubuntu, and open a new file in it called `greeting.json`.

On Windows (PowerShell):

```powershell
New-Item -ItemType Directory -Force "$HOME\Documents\json-practice"
notepad "$HOME\Documents\json-practice\greeting.json"
```

On Ubuntu (bash):

```bash
mkdir -p ~/json-practice
nano ~/json-practice/greeting.json
```

Type the example above into `greeting.json` and save. Notepad may ask whether to create the file: choose yes. Then open the file in Visual Studio Code if you have it (see [Code editor configuration](Academy-L022-Code-editor-configuration)). When the language mode in the bottom-right corner says JSON, the editor underlines mistakes with a red squiggle. This is a general feature of the editor, not something Oxide or Carbon provides.

### Part 3: break it on purpose

Learning to recognise a broken file is the most useful skill in this lesson. Change the file one way at a time and watch what the editor reports. Put it back each time.

- Add a comma after the last pair: `"Amount": 100,`. This is a **trailing comma**, and JSON does not allow it.
- Replace a pair of double quotes with single quotes: `'Welcome message'`.
- Type `True` instead of `true`.
- Add a comment line such as `// change this later`. JSON has no comments at all.
- Delete one closing brace.

Each of these makes the file invalid. A strict reader stops at the first mistake and reports it, and a program that asks for the file's contents gets an error instead of settings. L058 shows how a plugin survives that.

### Part 4: try the round trip in a plugin

The final part uses a small plugin to see serialization with your own eyes. You need a development server with Oxide or Carbon installed (see [Creating a development server using Rust Server Installer](Academy-L019-Creating-a-development-server-using-Rust-Server-Installer)).

1. Save the complete example below as `JsonPlayground.cs`. The file name must equal the class name exactly, including capital letters.
2. Copy it into the plugins folder: `oxide/plugins` for Oxide, `carbon/plugins` for Carbon. Use the command for your server's operating system (change the path to your own server folder), shown after this list.
3. Watch the server console. The server notices the new file and compiles it on its own. If nothing appears, reload it by hand: `oxide.reload JsonPlayground` on Oxide or `c.reload JsonPlayground` on Carbon.

On Windows (PowerShell):

```powershell
Copy-Item .\JsonPlayground.cs C:\rust-server\oxide\plugins\
```

On Ubuntu (bash):

```bash
cp ./JsonPlayground.cs ~/rust-server/oxide/plugins/
```

## Complete example

This is an Oxide-style plugin (it also loads on Carbon). It builds a small settings object in memory, converts it to JSON text, converts the text back into an object, and then deliberately feeds the converter two broken pieces of text to show what a failure looks like.

**JsonPlayground.cs** (complete file)

```csharp
using System;
using System.Collections.Generic;
using Newtonsoft.Json;

namespace Oxide.Plugins
{
    [Info("JsonPlayground", "WildCat Studio", "1.0.0")]
    [Description("Shows how a C# object becomes JSON text and back.")]
    public class JsonPlayground : RustPlugin
    {
        private class DemoSettings
        {
            public string WelcomeMessage = "Welcome, {player}!";
            public bool ShowOnConnect = true;
            public int DelaySeconds = 5;
            public List<string> BlockedNames = new List<string> { "admin", "owner" };
        }

        private void OnServerInitialized()
        {
            DemoSettings original = new DemoSettings();

            // Object -> JSON text
            string text = JsonConvert.SerializeObject(original, Formatting.Indented);
            Puts("Serialized settings:");
            Puts(text);

            // JSON text -> object
            DemoSettings copy = JsonConvert.DeserializeObject<DemoSettings>(text);
            Puts("Round trip delay: " + copy.DelaySeconds + " seconds, "
                + copy.BlockedNames.Count + " blocked names.");

            // A trailing comma is not valid JSON, so reading it may fail.
            TryRead("trailing comma", "{ \"DelaySeconds\": 5, }");

            // Text that is not JSON at all.
            TryRead("not json", "DelaySeconds = 5");

            // A value of the wrong kind: a string where a number is expected.
            TryRead("wrong kind of value", "{ \"DelaySeconds\": \"soon\" }");
        }

        private void TryRead(string label, string text)
        {
            try
            {
                DemoSettings result = JsonConvert.DeserializeObject<DemoSettings>(text);
                if (result == null)
                {
                    PrintWarning("Case '" + label + "': reading gave no object.");
                    return;
                }
                Puts("Case '" + label + "': read delay " + result.DelaySeconds);
            }
            catch (Exception ex)
            {
                PrintWarning("Case '" + label + "' failed: " + ex.GetType().Name);
            }
        }
    }
}
```

## How the code works

Take it from the top.

- `using System;`, `using System.Collections.Generic;` and `using Newtonsoft.Json;` import namespaces (named groups of code) so the file can write `Exception`, `List<string>` and `JsonConvert` without long names. Oxide's loader already references Newtonsoft.Json for plugins, so no extra setup is required (Oxide's loader ignores a `// Reference:` line for `Newtonsoft.Json` because that library is already referenced).
- `namespace Oxide.Plugins { ... }` is the required wrapper, and `public class JsonPlayground : RustPlugin` sits on one line, as the loader demands. The class has no constructor.
- `[Info(...)]` and `[Description(...)]` are *attributes*: labels in square brackets that give the server the plugin's name, author, version and a short description.
- `DemoSettings` is a small class nested inside the plugin class. It lists four settings, each with a starting value. Think of it as a form with four boxes already filled in. `new DemoSettings()` creates one copy of that form.
- `OnServerInitialized()` is a *hook*: a method the server calls at a known moment, here when the server has finished starting (and also when the plugin is reloaded on a running server). The lesson on the plugin lifecycle, [Plugin and server lifecycle](Academy-L037-Plugin-and-server-lifecycle), explains the order of such moments.
- `JsonConvert.SerializeObject(original, Formatting.Indented)` turns the object into text. `Formatting.Indented` asks for line breaks and indentation so a person can read it. The text it returns is JSON with the field names as keys: `WelcomeMessage`, `ShowOnConnect`, `DelaySeconds` and `BlockedNames`.
- `Puts(...)` writes a line to the server console and log.
- `JsonConvert.DeserializeObject<DemoSettings>(text)` goes the other way. The part in angle brackets, `<DemoSettings>`, tells the library what kind of object to build.
- `TryRead` wraps the conversion in a `try` / `catch` block. Code in `try` runs normally; if it throws an *exception* (an error object, covered in [Null values and exception handling](Academy-L017-Null-values-and-exception-handling)), execution jumps to `catch`, where the plugin logs a warning instead of crashing. `ex.GetType().Name` is the kind of error, such as `JsonReaderException`. The warning leaves out `ex.Message`, because a parser message can repeat part of the text it was reading. To find the exact line, paste the JSON into a validator on your own computer, without any secrets in it.
- `PrintWarning(...)` logs a line at warning level so it stands out.

## Expected behavior

If the plugin compiles and loads, you should see in the console, soon after the load:

- the settings printed as indented JSON, looking like the example in Part 1 but with the four keys named after the C# fields;
- a line saying the round trip delay is 5 seconds with 2 blocked names;
- the "trailing comma" case. Depending on the Newtonsoft version this may be reported as a failure or tolerated, because some versions of the library accept trailing commas that the JSON specification forbids. Either outcome is informative: it shows that **the computer's reader may be stricter or looser than the specification**, which is a reason to keep files strictly valid;
- the "not json" case reported as a failure;
- the "wrong kind of value" case reported as a failure, because `"soon"` cannot become the whole number `DelaySeconds`.

The exact wording of the messages depends on the library, so treat the descriptions above as expectations, not exact text. Nothing here touches a player, so nothing is sent to game chat.

## Common mistakes

- **Trailing comma.** `"Amount": 100,` before a closing brace. The symptom is a parse error naming a line number. Fix: remove the last comma.
- **Single quotes or no quotes on keys.** `{ Delay: 5 }` and `{ 'Delay': 5 }` are not JSON. Keys always use double quotes.
- **Comments.** JSON has none. If you want a note to yourself, add a key such as `"_note": "text"` and let the plugin ignore it, or keep notes in a separate file.
- **Capitalised booleans.** `True`, `False` and `NULL` are wrong; the JSON words are lower case.
- **Numbers with the wrong separator.** `0,5` is two values, not a half. Use `0.5`.
- **Pasting from a word processor.** Programs such as Word replace plain quotes with curly "smart quotes", which are different characters, so the file fails to load. Edit configuration files in a plain text editor.
- **Backslashes in Windows paths.** `"C:\server\files"` is invalid because `\s` is not a valid escape. Write `"C:\\server\\files"` or avoid paths in settings.
- **Class name and file name differ.** For the example plugin, naming the file `jsonplayground.cs` or `JsonPlayground.txt` stops it from loading. See [Creating an empty plugin](Academy-L026-Creating-an-empty-plugin).
- **Splitting the class declaration across lines.** The loader expects `public class JsonPlayground : RustPlugin` on one line.

## Troubleshooting

| Symptom | Likely cause | What to do |
| --- | --- | --- |
| Nothing appears in the console | The plugin did not load | Check the file name, the folder (`oxide/plugins` or `carbon/plugins`) and look for a compile error in the console or in `oxide/logs` |
| "The type or namespace name 'Newtonsoft' could not be found" | Typo in the `using` line or an unusual server setup | Check the spelling `using Newtonsoft.Json;`; look for an earlier compile error |
| The first case behaves differently from what you read | Different Newtonsoft versions treat trailing commas differently | Keep your files strictly valid anyway |
| Round trip prints 0 for delay | The JSON text used a different key than the field name | Make sure key names match the field names exactly, including capital letters |
| The editor shows red squiggles in your practice file | Real syntax errors | Read the message, fix the first error, then look again; later errors are often caused by the first |

## Security considerations

Settings files are written by administrators, but treat their contents as **untrusted input**: a typing mistake, an old file left over from a previous version, or a file edited by someone with less care are all ordinary ways for the wrong data to arrive. Data files can be worse, because a plugin may write player-controlled text into them (a nickname, a note), and a later load reads that text back.

The naive way to read a file is to assume it is perfect:

*Fragment, not a complete file:*

```csharp
// Naive: trusts the text completely.
DemoSettings settings = JsonConvert.DeserializeObject<DemoSettings>(text);
int seconds = settings.DelaySeconds;   // crashes if settings is null
```

This is unsafe for three reasons. First, `DeserializeObject` returns `null` for empty text or for the JSON value `null`, so the second line throws a *null reference* error on a file that is merely blank. Second, a malformed file throws an exception that, left uncaught, can stop the plugin loading and leave the server without the plugin until someone notices. Third, nothing checks the numbers: a delay of `-1` or `999999999` is accepted. The safer version catches exceptions, tests for null and checks ranges:

*Fragment, not a complete file:*

```csharp
DemoSettings settings = null;
try
{
    settings = JsonConvert.DeserializeObject<DemoSettings>(text);
}
catch (Exception ex)
{
    PrintWarning("Could not read settings: " + ex.GetType().Name);
    PrintWarning("Check the JSON text with a validator.");
}
if (settings == null)
{
    settings = new DemoSettings();
}
```

Further rules to keep in mind from now on:

- Never put secrets (passwords, API keys, Discord webhook addresses) in JSON you log or print. Printing a whole settings object with `Puts` writes everything into log files that others may read.
- Do not build JSON text by gluing strings together with player input. A name containing a quote character would break the structure. Let the library produce JSON from objects.
- Do not let a value in a file decide which console commands a plugin runs. That is covered in [Configuration validation](Academy-L057-Configuration-validation).

## Performance considerations

Reading or writing a small settings file once at load time costs almost nothing. Cost appears when files are large or touched often:

- Do **not** read a file inside a hook that fires many times a second, such as a damage or movement hook. Read once, keep the object in a field, and reuse it.
- Serializing a large object (thousands of players' data) and writing it to disk takes noticeable time, and plugin code runs on the server's main thread, so a long write can make the whole server hitch. Save in the places that are rarely called (on unload, on a save event, after an admin change), not after every player action.
- Indented JSON is bigger than compact JSON, but for settings files this does not matter; readability wins. For large data files you can leave the formatting off.
- Creating a new `DemoSettings` or a string on every chat message produces garbage that the game has to clean up later. Create it once.

## Practice exercises

1. **Read it.** Without running anything, write down what each of the seven keys in the Part 1 example is, and which of the six value kinds it holds.
2. **Fix it.** The text shown after this list has four mistakes. Find and correct them, then check the result in an editor with JSON mode.
3. **Write it.** Write by hand a JSON file for a "server rules" plugin: a title string, a boolean that says whether to show the rules to new players, a number for how many seconds to wait, and an array of three rule strings.
4. **Extend the plugin.** Add a fifth setting to `DemoSettings`, a nested class `Reward` with `ItemShortname` (string) and `Amount` (int). Predict what the indented JSON will look like before you run it.
5. **Explore failures.** Change the third `TryRead` input to give `DelaySeconds` the value `5.5`. Predict whether it succeeds, run it, and write down what happened. Then try `99999999999`.

The text for exercise 2:

```text
{
  'Welcome': "Hello!",
  "Delay": 5,
  "Enabled": True,
  "Items": ["wood", "stone",],
}
```

## Exercise solutions

<details>
<summary>Solution 1</summary>

The whole file is one object. `"Welcome message"` is a string. `"Show message on connect"` is a boolean (`true`). `"Delay in seconds"` is a number (`5`). `"Bonus scrap amount"` is a number (`0.5`). `"Staff group"` is `null`. `"Blocked names"` is an array of strings. `"Rewards"` is a nested object holding a string and a number.

</details>


<details>
<summary>Solution 2</summary>

The four mistakes are: single quotes around `Welcome`; `True` with a capital letter; the trailing comma after `"stone"`; and the trailing comma after the last pair. The corrected file is:

```json
{
  "Welcome": "Hello!",
  "Delay": 5,
  "Enabled": true,
  "Items": ["wood", "stone"]
}
```

</details>


<details>
<summary>Solution 3</summary>

One valid answer:

```json
{
  "Title": "Server rules",
  "Show to new players": true,
  "Delay in seconds": 10,
  "Rules": [
    "No harassment",
    "No spamming chat",
    "Be kind to new players"
  ]
}
```

</details>


<details>
<summary>Solution 4</summary>

Add this nested class next to `DemoSettings`, a field `public Reward DailyReward = new Reward();` inside it, and the output gains an object:

*Fragment, not a complete file:*

```csharp
private class Reward
{
    public string ItemShortname = "wood";
    public int Amount = 100;
}
```

Expected JSON addition: `"DailyReward": { "ItemShortname": "wood", "Amount": 100 }`. The nested class becomes a nested object, and its fields become keys.

</details>


<details>
<summary>Solution 5</summary>

`DelaySeconds` is a whole number (`int`), so `5.5` is expected to be rejected or, depending on the library version, truncated or rounded; observe and note what your server does rather than assuming. The very large value does not fit in an `int` and should produce an error. The lesson to take away: the type of a field limits what a file can legally contain, but you still have to check the range yourself (see [Configuration validation](Academy-L057-Configuration-validation)).

</details>


## Knowledge check

**Question:** Which of these is valid JSON?

- `{ 'name': 'wood' }`
- `{ name: "wood" }`
- `{ "name": "wood" }`
- `{ "name": "wood", }`

<details>
<summary>Show the answer</summary>

**Answer:** `{ "name": "wood" }`

Keys must be double-quoted strings, single quotes are not allowed, and a trailing comma before the closing brace is not allowed.

</details>


**Question:** What does JSON call an ordered list of values written in square brackets?

- An object
- An array
- A key
- A string

<details>
<summary>Show the answer</summary>

**Answer:** An array

Arrays use `[ ]` and keep their order; objects use `{ }` and hold key/value pairs.

</details>


**Question:** Can a JSON file contain a comment such as `// remember to change this`?

- Yes, with two slashes
- Yes, with a hash sign
- No, the format has no comments
- Yes, but only at the end of the file

<details>
<summary>Show the answer</summary>

**Answer:** No, the format has no comments

The grammar defines no comment syntax, so a comment makes a strict reader fail.

</details>


**Question:** What does `JsonConvert.SerializeObject(obj, Formatting.Indented)` do?

- Reads a file from the config folder
- Turns an object into readable JSON text
- Checks that a file is valid
- Sends the object to every player

<details>
<summary>Show the answer</summary>

**Answer:** Turns an object into readable JSON text

Serialization converts an in-memory object to text; `Formatting.Indented` adds line breaks and indentation.

</details>


**Question:** Why should reading JSON from a file be wrapped in `try` / `catch`?

- Because JSON is slow to read
- Because a malformed file makes the library throw an exception
- Because the game requires it for every file
- Because it makes the file smaller

<details>
<summary>Show the answer</summary>

**Answer:** Because a malformed file makes the library throw an exception

A mistake in the text raises an exception; without handling it, the plugin may fail to load.

</details>


## Further reading

- [JSON specification overview](https://www.json.org/json-en.html): the official grammar for the six value kinds, objects and arrays.
- [Oxide data storage guide](https://docs.oxidemod.com/guides/developers/data-storage): how Oxide stores settings and data as JSON with Newtonsoft.Json.
- [Newtonsoft.Json: SerializeObject](https://www.newtonsoft.com/json/help/html/SerializeObject.htm): the call used to turn an object into indented JSON.
- [Newtonsoft.Json: JsonProperty name](https://www.newtonsoft.com/json/help/html/JsonPropertyName.htm): how to change the key used for a field, used in the next lesson.
- [Oxide owner guide: data files](https://docs.oxidemod.com/guides/owners/data-files): where the data folder is and the rule that files must be valid JSON.


---

← [L052 Complete permission-controlled administration plugin](Academy-L052-Complete-permission-controlled-administration-plugin) | [L054 Configuration classes](Academy-L054-Configuration-classes) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
