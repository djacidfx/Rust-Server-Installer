[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L062 Localization

| | |
| --- | --- |
| Module | 7 · Configuration and data storage |
| Level | Intermediate |
| Time | About 45 minutes |
| Framework | Oxide |

**What you will learn**

- Register default English messages with lang.RegisterMessages in LoadDefaultMessages
- Look up a message for a player with lang.GetMessage and fill in {0} placeholders safely
- Find the lang file paths and add a translation by editing a file under oxide/lang
- Let a player choose a language and validate the choice

**Before you start**

- [L030 Individual player messages](Academy-L030-Individual-player-messages)
- [L056 Reading and saving settings](Academy-L056-Reading-and-saving-settings)
- [L053 JSON fundamentals](Academy-L053-JSON-fundamentals)


## In plain English

Players do not all read English. If your plugin sends the sentence "You have claimed your daily reward" from a line of C#, the only way to change that sentence is to edit the code. Every administrator who wants a French or Russian version then has to copy your plugin, edit it, and redo the edit with every update you release. **Localization** means making player-facing text replaceable without touching code: the text lives in a language file, and the plugin looks it up by a short name.

Oxide has a built-in library for this called the **Lang API**. A *library* is a ready-made set of tools that the framework gives your plugin. Your plugin has a field named `lang` that is the entry point. Two methods matter most:

- `lang.RegisterMessages` tells Oxide your default texts, once, in English.
- `lang.GetMessage` fetches the right text for one player when you need to send it.

The default texts are written to a file under `oxide/lang/en/`. An administrator can then copy that file into `oxide/lang/fr/`, translate the values, and French-speaking players see French, with no change to your code.

Each text has a **key** (a short fixed name such as `Welcome`) and a **value** (the sentence). Values may contain **placeholders** written `{0}`, `{1}`, and so on: spots where the plugin inserts something at run time, such as the player's name. A value like `"Welcome to the server, {0}!"` with the name `Ana` becomes "Welcome to the server, Ana!". Keys never change; values are what translators edit. If you know JSON from [JSON fundamentals](Academy-L053-JSON-fundamentals), a lang file is a flat JSON object of key and value pairs.

Two things are *not* localised. Messages for the **administrator in the console** (what you print with `Puts`, `PrintWarning` and `PrintError`) can stay in one language, because they are for the person running the server and for people helping with bug reports. The Oxide documentation's language guideline for the uMod marketplace requires the Lang API for player-facing messages, and developer log lines need not use it.

This lesson also teaches a safety habit: translation files are **input from outside your code**. Anyone with access to the file can write anything in a value, including wrong placeholders or text that tries to break the layout of a chat message. A careful plugin formats messages defensively.

## Compatibility and framework notes

This lesson targets **Oxide** and also applies to **Carbon**, which provides a compatible `Lang` library.

| Item | Oxide | Carbon |
| --- | --- | --- |
| Where default texts are registered | `LoadDefaultMessages()` in the plugin | Same convention is expected; Carbon's `Lang` exists with the same method names |
| Lang file path | `oxide/lang/<language code>/<PluginName>.json` | `carbon/lang/<language code>/<PluginName>.json` (the `lang` folder exists under `carbon/`) |
| Register | `lang.RegisterMessages(Dictionary<string,string>, Plugin, string lang = "en")` | `RegisterMessages(Dictionary, BaseHookable plugin, string lang = "en")` |
| Look up | `lang.GetMessage(key, plugin, userId)` | `GetMessage(key, hookable, player = null, lang = null)` |
| Server default language | `GetServerLanguage()`, `SetServerLanguage(lang)` | Config key `Language`, default `en` |

The calls in this lesson are written the same way for both. Passing `this` and the player's id string works with both signatures.

> **Unverified:** Oxide's Lang source confirms the method names and signatures, but not what `GetMessage` returns when a key is missing in the player's language file. The source shows only that the key itself is returned for an empty key or a missing plugin. Do not rely on an automatic fallback to English for individual missing keys. Keep every key in every language file you ship and test by deleting one.

> **Unverified:** It is not confirmed how a newly added language folder becomes known to a running server. This lesson tells you to reload the plugin after adding a file, which is the safe assumption.

> **Unverified:** The exact modifiers on the `LoadDefaultMessages` method (`protected override` here, the form used by the official examples) are not confirmed from the base class source. If the compiler complains, compare with the Oxide documentation page on data storage.

> **Unverified:** The return type of `lang.GetLanguages(...)` is not confirmed here. The example loops over it with `foreach` and compares each item with text, which works if it is a list of language codes. Confirm the type in your IDE.

> **Unverified:** Game members such as `BasePlayer`, `BasePlayer.activePlayerList`, `player.displayName`, `player.IsConnected`, `player.UserIDString` and `player.ChatMessage(...)` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

Every code example here is **source-reviewed only: not compiled, not executed, not runtime-qualified**.

## Step by step

1. Create `LocalizedWelcome.cs` in `oxide/plugins` (Carbon: `carbon/plugins`) and paste the complete example below. The file name must equal the class name.
2. Save the file. The framework compiles it. Watch the console for the load message or for errors.
3. Look at the generated English file. On Windows (PowerShell) from the server folder:

   ```powershell
   Get-Content .\oxide\lang\en\LocalizedWelcome.json
   ```

   On Ubuntu (bash):

   ```bash
   cat oxide/lang/en/LocalizedWelcome.json
   ```

   For Carbon replace `oxide` with `carbon`. You should see your keys and their English values.
4. Add a French translation. Create the folder `oxide/lang/fr` and a file `LocalizedWelcome.json` inside it. On Windows (PowerShell):

   ```powershell
   New-Item -ItemType Directory -Force .\oxide\lang\fr
   Copy-Item .\oxide\lang\en\LocalizedWelcome.json .\oxide\lang\fr\LocalizedWelcome.json
   ```

   On Ubuntu (bash):

   ```bash
   mkdir -p oxide/lang/fr
   cp oxide/lang/en/LocalizedWelcome.json oxide/lang/fr/LocalizedWelcome.json
   ```

5. Open the copy in a text editor and translate only the **values**, never the keys, and keep every placeholder:

   ```json
   {
     "Welcome": "Bienvenue sur le serveur, {0} !",
     "Hello": "Bonjour {0}. Il y a {1} joueur(s) en ligne.",
     "LanguageSet": "Votre langue est maintenant : {0}.",
     "LanguageUnknown": "Langue inconnue. Langues disponibles : {0}.",
     "LanguageUsage": "Utilisation : /welcome_lang [code]"
   }
   ```

6. Reload the plugin so that it notices the new language. In the server console on Oxide type `oxide.reload LocalizedWelcome`. On Carbon type `c.reload LocalizedWelcome`.
7. In the game chat type `/welcome_lang fr`, then `/hello`. You should receive the French text. Type `/welcome_lang en` to switch back.
8. To change an English default after the file exists, **edit the file**, not the code: registering messages adds only keys that are missing from the file, it does not overwrite existing values. To regenerate the English defaults from your code, delete `oxide/lang/en/LocalizedWelcome.json` and reload the plugin.

## Complete example

Save this as `LocalizedWelcome.cs`.

**LocalizedWelcome.cs** (complete file)

```csharp
using System;
using System.Collections.Generic;

namespace Oxide.Plugins
{
    [Info("Localized Welcome", "WildCat Studio", "1.0.0")]
    public class LocalizedWelcome : RustPlugin
    {
        protected override void LoadDefaultMessages()
        {
            lang.RegisterMessages(new Dictionary<string, string>
            {
                { "Welcome", "Welcome to the server, {0}!" },
                { "Hello", "Hello {0}. There are {1} player(s) online." },
                { "LanguageSet", "Your language is now: {0}." },
                { "LanguageUnknown", "Unknown language. Available languages: {0}." },
                { "LanguageUsage", "Usage: /welcome_lang [code]" }
            }, this, "en");
        }

        private void OnPlayerConnected(BasePlayer player)
        {
            if (player == null) return;

            string userId = player.UserIDString;
            string name = Clean(player.displayName);

            timer.Once(5f, () =>
            {
                if (player == null || !player.IsConnected) return;

                player.ChatMessage(Msg("Welcome", userId, name));
            });
        }

        [ChatCommand("hello")]
        private void CmdHello(BasePlayer player, string command, string[] args)
        {
            int online = BasePlayer.activePlayerList.Count;
            player.ChatMessage(Msg("Hello", player.UserIDString, Clean(player.displayName), online));
        }

        [ChatCommand("welcome_lang")]
        private void CmdLanguage(BasePlayer player, string command, string[] args)
        {
            string userId = player.UserIDString;

            if (args.Length != 1)
            {
                player.ChatMessage(Msg("LanguageUsage", userId));
                return;
            }

            string code = args[0].ToLowerInvariant();
            if (!LooksLikeLanguageCode(code) || !IsKnownLanguage(code))
            {
                player.ChatMessage(Msg("LanguageUnknown", userId, ListLanguages()));
                return;
            }

            lang.SetLanguage(code, userId);
            player.ChatMessage(Msg("LanguageSet", userId, code));
        }

        // Fetches the text for this player and fills in placeholders without ever throwing.
        private string Msg(string key, string userId, params object[] args)
        {
            string template = lang.GetMessage(key, this, userId);
            if (args == null || args.Length == 0) return template;

            try
            {
                return string.Format(template, args);
            }
            catch (FormatException)
            {
                PrintWarning("The message '" + key + "' has a placeholder that does not match its arguments. Check the lang files.");
                return template;
            }
        }

        // Player names are typed by players: remove characters that could be read as formatting tags.
        private static string Clean(string text)
        {
            if (string.IsNullOrEmpty(text)) return "player";

            string cleaned = text.Replace("<", "").Replace(">", "");
            if (cleaned.Length > 32) cleaned = cleaned.Substring(0, 32);
            return cleaned;
        }

        private static bool LooksLikeLanguageCode(string code)
        {
            if (code.Length < 2 || code.Length > 8) return false;

            foreach (char c in code)
            {
                if (!char.IsLetter(c) && c != '-') return false;
            }
            return true;
        }

        private bool IsKnownLanguage(string code)
        {
            foreach (string known in lang.GetLanguages(this))
            {
                if (known == code) return true;
            }
            return false;
        }

        private string ListLanguages()
        {
            List<string> codes = new List<string>();
            foreach (string known in lang.GetLanguages(this))
            {
                codes.Add(known);
            }
            return string.Join(", ", codes.ToArray());
        }
    }
}
```

## How the code works

**`LoadDefaultMessages`.** Oxide calls this method when it loads the plugin if the plugin defines it. It builds a `Dictionary<string, string>`, a table of keys to values written with the braces form `{ "Key", "text" }`, and hands it to `lang.RegisterMessages` together with `this` (the plugin itself, so Oxide knows which file to use) and the language code `"en"`. According to the sources read, Oxide writes or merges `oxide/lang/en/LocalizedWelcome.json` and adds only keys that are missing. That is why editing the code later does not change a value that is already in the file.

**`OnPlayerConnected`.** It copies the player's id and the cleaned name into local variables, then uses `timer.Once(5f, ...)` to wait five seconds before sending. Oxide's hook data notes that a player is connected at this hook but may still be loading, so an immediate chat message might not be seen. The timer's code checks `player == null || !player.IsConnected` first, because the player may have left in the meantime.

**`Msg`.** This one helper does all lookups. `lang.GetMessage(key, this, userId)` returns the text in that player's language. The id decides the language: each user has a language setting, falling back to the server's language. Oxide's Lang source shows no automatic detection of the player's own game language; players get the server language unless they choose another.

The next step is `string.Format(template, args)`, which replaces `{0}`, `{1}` with the arguments in order. The `params object[] args` parameter means a caller may pass any number of extra values, as in `Msg("Hello", id, name, online)`. If a translator writes `{2}` where only two arguments exist, `string.Format` throws a `FormatException`. The `try`/`catch` turns that into a console warning and returns the unformatted text, so one bad translation cannot break the command.

**`Clean`.** A display name is typed by the player. Chat messages in Rust understand rich-text tags in angle brackets. A name containing `<size=...>` could distort every line it appears in. Removing `<` and `>` and capping the length is a simple defence. The exact effect of tags in chat is game behaviour that is not confirmed here, so treat this as a precaution.

**The `welcome_lang` command.** `lang.SetLanguage(code, userId)` stores the player's choice. Before using the typed code, the command checks its shape (`LooksLikeLanguageCode`) and that the plugin actually has that language (`IsKnownLanguage`, using `lang.GetLanguages(this)`). It lowercases the code with `ToLowerInvariant`, which gives the same result on every computer regardless of its regional settings.

## Expected behavior

If the plugin loads, you should see the usual load message, and `oxide/lang/en/LocalizedWelcome.json` (Carbon: `carbon/lang/en/LocalizedWelcome.json`) should exist with five keys. A player who joins should receive the welcome line about five seconds later in the server language. `/hello` should answer with the player's name and the number of players online. After you add the French file and reload, `/welcome_lang fr` should confirm in French and `/hello` should answer in French; `/welcome_lang en` should return to English. `/welcome_lang xx` should answer with the list of available languages. A French file with a wrong placeholder should produce a console warning and an unformatted line, not an error in chat.

## Common mistakes

- **Translating the keys.** Keys are the plugin's lookup names; only values change.
- **Removing or renumbering placeholders.** `{0}` is the first argument. A translator may reorder placeholders in a sentence, but may not use a number that the code does not supply.
- **Editing the English text in code and expecting a change.** Existing keys in the file are not overwritten. Edit the file or delete it to regenerate.
- **Building sentences from pieces.** `"You have " + n + " coins"` cannot be translated well because word order differs between languages. Keep the whole sentence in the value with placeholders.
- **Hard-coding text in chat commands.** Every `player.ChatMessage("...")` with literal text in a plugin that claims to support languages is a bug.
- **Using `GetMessage` without the player id.** Without it you get the server language for everyone.
- **Calling `RegisterMessages` outside `LoadDefaultMessages`.** The framework expects registration there; elsewhere, the order of loading may be wrong.
- **A trailing comma or missing quote in a lang file.** The file is JSON; see [Malformed configuration recovery](Academy-L058-Malformed-configuration-recovery) for the same class of problem.
- **Saving a translation file with a different text encoding.** Use UTF-8 so accented letters survive.

## Troubleshooting

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Players see the raw key, for example `Welcome` | The key is missing from the language file the player uses, or a typo in the key | Compare keys character for character; regenerate the English file |
| Changes to a lang file have no effect | The plugin was not reloaded | `oxide.reload LocalizedWelcome` (Carbon `c.reload`) |
| `{0}` appears in chat | The code passed no argument, or the call skipped `string.Format` | Pass the arguments through the `Msg` helper |
| Console warning about a placeholder | A translation uses a placeholder number the code does not pass | Fix the lang file; keep the same placeholders as English |
| `/welcome_lang fr` says unknown language | The `fr` file was not found or the plugin was not reloaded | Check the path and file name, reload, check `GetLanguages` output |
| English text unchanged after editing code | The English file already has the old text | Edit the file, or delete it and reload |
| Accented characters look wrong | The file is not saved as UTF-8 | Re-save as UTF-8 |

## Security considerations

**Naive version: trusting the language code and the template.**

*Fragment, not a complete file:*

```csharp
[ChatCommand("welcome_lang")]
private void CmdLanguage(BasePlayer player, string command, string[] args)
{
    lang.SetLanguage(args[0], player.UserIDString);
    player.ChatMessage(string.Format(lang.GetMessage("Welcome", this, player.UserIDString), player.displayName));
}
```

This is unsafe in three ways. `args[0]` is typed by the player and goes straight into the language setting. Language codes are used to build file paths (`oxide/lang/<code>/...`), and untrusted text used in a path is a classic route to reading or writing files that were never meant to be touched. Even if the library guards against it, your plugin should not hand it hostile text. The code also throws when no argument is given (`args[0]` does not exist), and a translator's wrong placeholder throws a `FormatException` that stops the command. Finally the player's name goes into the message unchanged, so a name full of formatting tags can disturb the display for everyone who sees it.

The safe version in the example checks the argument count, lowercases the code, checks its shape, compares it with the languages that really exist, formats inside `try`/`catch`, and cleans the name.

**Do not put secrets in lang files.** Lang files are plain text that administrators and translators pass around, often in public repositories or forum posts. Never put an API key, webhook URL or password in a message.

**Never use lang values as commands.** Treat the text as display only. Do not run it as code or use it as a file name or permission name.

**Personal data in messages.** If a message includes a SteamID or a name, remember that SteamIDs are personal data in many jurisdictions (general information, not legal advice). Avoid broadcasting identifiers to other players; see [Credentials and player privacy](Academy-L093-Credentials-and-player-privacy).

## Performance considerations

- `lang.GetMessage` reads from messages already held in memory; do not call it in a tight loop for the same key. Fetch once and reuse the template when sending many messages in one burst.
- Registering messages happens when the plugin loads, which is not frequent.
- `string.Format` allocates a new string for every call. For a message sent to one player once in a while this is negligible; for text sent every tick to many players it adds up. Do not put localized chat in per-frame or per-tick hooks.
- Capturing variables in the timer lambda, as `OnPlayerConnected` does, allocates a small object per join. That is fine at join frequency.
- Broadcast messages to many players need the text per language. Group players by language and format once per group rather than once per player.

## Practice exercises

1. **Add a key.** Add a key `Goodbye` with the value `"Goodbye, {0}!"` and show it in `/hello` only when a player passes the argument `bye`. Remember to check the number of arguments.
2. **Two translations.** Add a German file next to the French one. List three places where translation is not word-for-word and explain what a translator needs to keep.
3. **Defensive format.** Write a short test plan with four deliberately broken lang files (missing key, extra placeholder, missing placeholder, invalid JSON) and the behaviour you expect for each.
4. **Register a second language in code.** Register a French default in `LoadDefaultMessages` with `lang.RegisterMessages(..., this, "fr")` and describe what happens if the French file already exists.
5. **Review.** Find every hard-coded player-facing string in a plugin you wrote earlier (for example from [Individual player messages](Academy-L030-Individual-player-messages)) and move them to a lang file.

## Exercise solutions

<details>
<summary>Solution 1</summary>

In `LoadDefaultMessages` add `{ "Goodbye", "Goodbye, {0}!" }`. In `CmdHello`, check `args.Length == 1 && args[0] == "bye"` before sending `Msg("Goodbye", player.UserIDString, Clean(player.displayName))`. The argument check comes first so that a missing argument does not throw. Because the English file already exists, delete it and reload (or add the key by hand) to see the new key; registering adds missing keys, and the sources say existing keys are left alone.

</details>


<details>
<summary>Solution 2</summary>

Copy the English file to `oxide/lang/de/LocalizedWelcome.json`, translate values only, reload. Three places where word-for-word fails: word order (a translator may need `{1}` before `{0}`, which is allowed because placeholders are numbered), plurals ("1 player" and "2 players" differ and some languages have more forms than English, which is why the example text says `player(s)`), and punctuation conventions (French places a space before `!`). A translator must keep every key unchanged, keep every placeholder that the English value has (and no others), and keep the file valid JSON.

</details>


<details>
<summary>Solution 3</summary>

| File | Expected result |
| --- | --- |
| A key is missing | The player sees the key name or another fallback; a fallback to English is not confirmed, so check what your version does and fix the file |
| An extra placeholder such as `{2}` | `FormatException`, caught, console warning, template shown unformatted |
| A placeholder removed | The line shows without the value; no error |
| Invalid JSON | Oxide cannot read the file; check the console for an error, and fix the file; do not assume other languages are affected |

Run each case once and write down what you actually see on your own server.

</details>


<details>
<summary>Solution 4</summary>

*Fragment, not a complete file:*

```csharp
lang.RegisterMessages(new Dictionary<string, string>
{
    { "Welcome", "Bienvenue sur le serveur, {0} !" }
}, this, "fr");
```
Per the sources, registration writes or merges `oxide/lang/fr/LocalizedWelcome.json` and adds only missing keys. If the French file already exists, existing values stay as they are, and only keys that are not in the file are added. A translator's edits are therefore not overwritten. Add every key in each language you register.

</details>


<details>
<summary>Solution 5</summary>

Search the plugin for string literals passed to `ChatMessage`, `Reply` and broadcast methods. For each, choose a key name that describes the meaning (not the English words), move the sentence to `LoadDefaultMessages` with placeholders for the parts that change, and replace the call with `Msg(key, userId, args)`. Leave `Puts`, `PrintWarning` and `PrintError` text as it is; those lines are for the administrator.

</details>


## Knowledge check

**Question:** Where do you register the default English messages?

- In `Init()`, with `Config.WriteObject`
- In `LoadDefaultMessages()`, with `lang.RegisterMessages`
- In `Unload()`
- In a chat command

<details>
<summary>Show the answer</summary>

**Answer:** In `LoadDefaultMessages()`, with `lang.RegisterMessages`

Oxide calls `LoadDefaultMessages` when the plugin loads and the Lang API writes the default file from it.

</details>


**Question:** What does `{0}` in a message value mean?

- The language code
- A placeholder that is replaced by the first argument passed to `string.Format`
- The player's permission
- A comment that is ignored

<details>
<summary>Show the answer</summary>

**Answer:** A placeholder that is replaced by the first argument passed to `string.Format`

Placeholders are numbered positions that the plugin fills with values at run time.

</details>


**Question:** You change the English default text in your C# code, but players still see the old text. What is the most likely reason?

- The Lang API does not support English
- The English lang file already exists and registration only adds missing keys
- `{0}` is not allowed in English
- The player must reconnect

<details>
<summary>Show the answer</summary>

**Answer:** The English lang file already exists and registration only adds missing keys

Existing values are left alone; edit the file or delete it so it is regenerated.

</details>


**Question:** Why does the example check the player's language code before calling `lang.SetLanguage`?

- Because codes must be uppercase
- Because the code is untrusted player text that should be validated against the languages that really exist before it is stored and used
- Because `SetLanguage` only accepts `en`
- Because chat cannot show codes

<details>
<summary>Show the answer</summary>

**Answer:** Because the code is untrusted player text that should be validated against the languages that really exist before it is stored and used

Unvalidated input should never reach lookups or file paths.

</details>


## Further reading

- [Oxide documentation for owners: localization](https://docs.oxidemod.com/guides/owners/localization) for how server owners translate plugin messages.
- [Oxide documentation: data storage](https://docs.oxidemod.com/guides/developers/data-storage) for the developer view of lang files and `LoadDefaultMessages`.
- [Oxide.Core Lang source](https://github.com/OxideMod/Oxide.Core/blob/develop/src/Libraries/Lang.cs) for the exact signatures of `RegisterMessages`, `GetMessage` and `SetLanguage`.
- [Carbon Lang source](https://github.com/CarbonCommunity/Carbon/tree/main/src/Carbon.Components/Carbon.Common/src/Oxide/Libraries/Lang.cs) to compare Carbon's `GetMessage` signature.
- [Oxide documentation: plugin lifecycle](https://docs.oxidemod.com/guides/developers/plugin-lifecycle) for when lang files are loaded relative to your hooks.


---

← [L061 Configuration and data migrations](Academy-L061-Configuration-and-data-migrations) | [L063 Player objects](Academy-L063-Player-objects) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
