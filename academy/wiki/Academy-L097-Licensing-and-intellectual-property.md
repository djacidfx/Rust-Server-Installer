[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L097 Licensing and intellectual property

| | |
| --- | --- |
| Module | 12 · Publishing and maintenance |
| Level | Intermediate |
| Time | About 40 minutes |
| Framework | General |

**What you will learn**

- Explain what a software licence does and what changes if you publish without one
- Compare MIT, Apache-2.0, GPL-3.0 and CC0 for a plugin and CC BY for documentation
- Mark a plugin file and a repository with an SPDX identifier and a LICENSE file
- Describe the Facepunch rules on selling mods and labelling them unofficial
- Recognise the unresolved question of GPL software and plugins loaded by it

**Before you start**

- [L096 Semantic versioning and changelogs](Academy-L096-Semantic-versioning-and-changelogs)
- Basic Git use (L095 recommends a repository for your plugin)


## In plain English

> **Note:** This lesson is general information, not legal advice. Licences are legal documents and the rules differ between countries. Read the primary pages linked under Further reading yourself, and ask a qualified lawyer before you sell software or make a decision that could cost you money.

When you write a plugin, you are the **author**, and in most places the author of an original work holds the **copyright** to it by default. Copyright is the legal right to decide who may copy, change and share the work. It arises automatically; you do not need to register anything to start. The details differ by country, which is one reason to read the primary sources rather than rely on a summary.

A **licence** is a written permission from the rights holder that says what other people may do with the work and under which conditions. If you publish a plugin with no licence at all, you have not given anyone permission to reuse, change or redistribute it. People can usually read it, but whether they may legally copy it into their own project is unclear. That uncertainty is why a clear licence is an act of kindness to your users.

**Intellectual property** (IP) is the umbrella word for creations of the mind that the law protects: copyright for code and text, trademarks for names and logos, and so on. Three kinds of IP matter to a Rust plugin author:

1. **Your own work**: the code, the documentation, the icon you drew.
2. **Other people's work you include**: a snippet from a forum, a library, a texture, another plugin you modified. You need permission, and you must follow the conditions that came with it.
3. **The game's IP**: Facepunch owns Rust's name, setting, gameplay and appearance. Your plugin is separate from that, and the Facepunch modding guidelines say how you may present it.

Open-source licences are licences that let anyone use the source code under conditions. They fall into two broad families:

- **Permissive** licences (MIT, Apache-2.0) allow almost any use, including inside closed commercial products. The main conditions are to keep the copyright and licence notice.
- **Copyleft** licences (GPL-3.0) allow use and change, and also require that the combined work you distribute be shared under the same licence, with source.

## Compatibility and framework notes

This lesson applies to Oxide and Carbon equally. What differs is the licence of the **framework** itself, and the rules of each place you might publish.

| Item | Licence or rule | Source |
| --- | --- | --- |
| Oxide.Rust, Oxide.Core, Oxide.CSharp, Oxide.Common, Oxide.Unity | MIT | GitHub repositories and licence field |
| Oxide.Compiler, Oxide.Patcher | MPL-2.0 | GitHub licence field |
| Carbon (the mod loader) | GNU GPL v3.0 | Carbon repository LICENSE file |
| Carbon documentation | MIT | Carbon.Documentation repository |
| uMod plugin submissions | a "permissible open-source licence" must be attached | uMod approval guide |

The uMod approval guide does not list which licences count as permissible. If you plan to submit to uMod, pick a well-known permissive licence such as MIT, and ask uMod through its support channels if you need certainty.

> **Unverified:** uMod's terms of service, as the Academy read them, state no licence grant from authors to uMod and say nothing about ownership of submissions. The page text may be incomplete. A search snippet of older uMod documentation says authors must submit their own work or have the original authors' express permission, but that line was not on the page we could read. Read the current uMod terms and approval guide before you submit.

> **Unverified:** Game members such as `BasePlayer` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

**The unresolved question.** Carbon is licensed GPL-3.0. A plugin is compiled and loaded by Carbon at runtime and calls Carbon's code (`Carbon.Common`) and, through it, the Oxide-style API. The GNU project's own FAQ says that whether a plugin and the program that loads it count as one combined program depends on how they communicate: tight linking and shared data structures generally mean one program, while separate programs exchanging limited data do not. The FAQ does not address plugins that are compiled from source at runtime and call a host's API, and **Carbon Community has not published a statement that we could find**. Nobody can tell you for certain from these sources whether a closed or permissively licensed plugin on Carbon must become GPL. This lesson will not guess. If this matters to you (for example because you sell plugins), ask a lawyer, and read the GPL FAQ and any statement from Carbon Community.

A practical consequence follows from this uncertainty: a plugin released under GPL-3.0 is the least likely to cause a conflict with a GPL-3.0 host, and a widely used permissive licence such as MIT is generally regarded as GPL-compatible (check the GNU project's licence list to confirm). This is general information, not a legal conclusion. A closed-source commercial plugin carries the question.

The same applies to **the Academy's own example code**. Code committed in a repository under GPL v3 is, by default, GPL v3 unless marked otherwise. Look for a licence notice in the folder that holds the examples you downloaded, and do not assume more than it says. If you copy an example into a plugin you publish, follow whatever licence the notice names.

## Step by step

1. **Decide what you want people to be allowed to do.** Use the table below to choose, then write the choice down.
2. **Check what you are building on.** Make a list of everything that is not yours: copied snippets, libraries, images, sounds. For each, find its licence and note whether it permits redistribution and what notice it requires. If you cannot find a licence for a piece of code, do not copy it.
3. **Add a `LICENSE` file** to the root of your repository or download. Copy the full text of the licence you chose from its official page (the choosealicense.com summary pages and the SPDX list link to the texts) and put your name and the year where the licence asks for them.
4. **Add an SPDX line to each source file.** SPDX publishes standard short names, called identifiers, for licences, such as `MIT`, `Apache-2.0` and `GPL-3.0-or-later`. Write one comment line at the top of the file: `// SPDX-License-Identifier: MIT`. A reader or a tool can then see the licence without opening another file. Use the identifiers exactly as the SPDX list spells them; the older plain `GPL-3.0` is deprecated in favour of `GPL-3.0-only` and `GPL-3.0-or-later`.
5. **Add copyright and licence lines to the README.** Say who holds the copyright and which licence applies to the code and to the documentation.
6. **Label the plugin as unofficial.** In the README and on the download page write a sentence such as "This is an unofficial plugin. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon." The Facepunch modding guidelines require that a mod is not presented as official and suggest saying so on the download page or in an included text file.
7. **Never ship the game's files.** Reference `Assembly-CSharp.dll`, `UnityEngine.dll` and the other server assemblies from your own installation in your IDE, but do not copy them into your repository or download. Add `*.dll` and `*.pdb` to `.gitignore`. The Facepunch guidelines allow you to distribute your own mod but not the game or other Facepunch property.
8. **Record your decisions.** Keep a small `NOTICE` or `THIRD_PARTY.md` file listing any third-party material you included, its licence and where it came from.

### Choosing a licence

| Licence | SPDX id | In short | Typical use |
| --- | --- | --- | --- |
| MIT | `MIT` | Anyone may use, change and sell it, including in closed products, if they keep your copyright and licence notice. | Small free plugins; the licence Oxide itself uses. |
| Apache-2.0 | `Apache-2.0` | Like MIT, plus an express patent grant, a duty to state changes, and no grant of trademark rights. | Larger projects where patents might matter. |
| GPL-3.0 | `GPL-3.0-only` or `GPL-3.0-or-later` | Anyone may use and change it, and must share the source of what they distribute under the same licence and keep notices. Commercial use is allowed. | When you want improvements shared back; matches Carbon. |
| CC0 1.0 | `CC0-1.0` | A public-domain dedication; you waive conditions as far as the law allows. | Tiny examples you want nobody to worry about. Creative Commons says CC0 is acceptable for software. |
| CC BY 4.0 | `CC-BY-4.0` | Share and adapt, including commercially, with attribution, a link to the licence and a note of changes. | Documentation, guides and images, not code. |

Creative Commons recommends against its licences for **software** (they suit documentation and art), which is why CC BY appears here only for text.

## Complete example

This is a concept lesson, so the worked example is a small plugin that shows the file header to use, together with an annotated `LICENSE` plan after it. The plugin only prints its licence line when it loads and answers a chat command. It is source-reviewed only: not compiled, not executed, not runtime-qualified.

Save it as `LicenseNotice.cs` in `oxide/plugins` or `carbon/plugins`.

**LicenseNotice.cs** (complete file)

```csharp
// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Example Author
// This is an unofficial plugin. It is not made, endorsed or supported by
// Facepunch Studios, Oxide, uMod or Carbon.

namespace Oxide.Plugins
{
    [Info("LicenseNotice", "WildCat Studio", "1.0.0")]
    [Description("Shows the plugin's licence and unofficial status.")]
    public class LicenseNotice : RustPlugin
    {
        private const string LicenseLine = "MIT licence. Copyright (c) 2026 Example Author.";
        private const string UnofficialLine = "Unofficial plugin: not made or endorsed by Facepunch, Oxide, uMod or Carbon.";

        private void OnServerInitialized()
        {
            Puts(LicenseLine);
            Puts(UnofficialLine);
        }

        [ChatCommand("about_license")]
        private void CommandAboutLicense(BasePlayer player, string command, string[] args)
        {
            player.ChatMessage(LicenseLine);
            player.ChatMessage(UnofficialLine);
        }
    }
}
```

The matching repository layout, as a plan:

```text
LicenseNotice/
  LICENSE            full MIT text, with "Copyright (c) 2026 Example Author"
  README.md          says: code is MIT; documentation is CC-BY-4.0; unofficial statement
  THIRD_PARTY.md     "No third-party code included." (or list each item and its licence)
  LicenseNotice.cs   SPDX line at the top
  .gitignore         *.dll  *.pdb  bin/  obj/
```

## How the code works

- **The first comment line** `// SPDX-License-Identifier: MIT` is the machine-readable licence tag. Comments start with `//` and are ignored by the compiler. Oxide's compiler reads a few special comments such as `// Requires:` and `// Reference:` (taught in later lessons); an SPDX line is not one of them, so it is safe.
- **The copyright line** names the holder and the year. Replace "Example Author" with your name or studio.
- **The unofficial notice in the header** follows the Facepunch wording rule (not presented as official). It also avoids implying that Oxide, uMod or Carbon approve the plugin.
- **`namespace Oxide.Plugins { ... }`** and the one-line `public class LicenseNotice : RustPlugin` follow the same rules as every Oxide-style plugin: block namespace, class name equal to the file name, no constructor.
- **The two constants** hold the text once so the console and the chat show identical wording. Changing the licence later means editing one place.
- **`OnServerInitialized()`** runs when the server is ready; `Puts` prints each line to the server console.
- **`[ChatCommand("about_license")]`** registers `/about_license`. Command names are lower case with underscores.
- **`player.ChatMessage(...)`** sends text to one player's chat. There is no permission check because the output is not sensitive; the next sections discuss when that is the right call.

## Expected behavior

If the plugin loads, the console should show the framework's loading line for `LicenseNotice`, then the two lines the plugin prints. A player who types `/about_license` should receive the same two lines in their chat window.

Nothing about the licence changes how the plugin runs. The value is in the file: a person who copies it into another project sees at once who wrote it, under which licence, and that it is unofficial.

## Common mistakes

- **Publishing with no licence.** Others cannot be sure they may reuse it. Fix: add a `LICENSE` file.
- **Copying a forum snippet or another plugin into yours and removing the author's name.** Fix: only copy code whose licence allows it, keep the notice it requires, and list it in `THIRD_PARTY.md`.
- **Choosing a licence that conflicts with what you included.** Mixing GPL code into a project you want to release under MIT, or the reverse, can leave you unable to satisfy both. The GNU FAQ states that combining GPL code with GPL-incompatible code gives a combined work that must be GPL as a whole, and that a permissive wrapper does not avoid this. Fix: decide the licence before you copy code in.
- **Misspelt SPDX identifiers**, such as `GPL3` or `Apache2`. Tools cannot recognise them. Fix: copy the identifier from the SPDX list.
- **Naming the plugin in a way that suggests it is official**, such as "Official Rust Teleport" or using Facepunch's logo. Fix: name it for its function and add the unofficial sentence.
- **Shipping game DLLs in the download "so it compiles".** Fix: never include `Assembly-CSharp.dll` or other game assemblies. Owners already have them.
- **Assuming the Academy examples carry the licence you want.** Fix: read the notice that came with them and keep the notice if you reuse the code.

## Troubleshooting

- **A reviewer or marketplace says your licence is not acceptable.** Ask which licences they accept. uMod requires a permissible open-source licence but does not list them in the guide we could read. MIT is the safest first choice to propose.
- **You are not sure whether you may use a snippet.** Treat it as not allowed until you find its licence or ask the author. If the author does not answer, write your own version from the documentation instead.
- **A contributor sends you a patch.** Their contribution is theirs until they license it. Say in your `CONTRIBUTING` notes (or README) that contributions are accepted under the project's licence. uMod's collaboration guide describes patches but says nothing about licence or credit, so do not assume.
- **Someone copies your plugin and sells it.** If you chose MIT or GPL, check whether they kept your notice (MIT) or released their source (GPL). If not, contact them politely first, then the marketplace's abuse process. uMod has an abuse report form.
- **You are unsure whether Carbon's GPL reaches your plugin.** That is the unresolved question above. Ask a lawyer; do not rely on a forum answer.

## Security considerations

Licensing has security edges that are easy to miss.

**Naive version.** A plugin author copies a "free" plugin found on a file-sharing site into their server and publishes an edited copy under their own name. The original may include hidden code, or the author's rights may be ignored.

This is unsafe in three ways. First, unknown code may contain a backdoor or data collection (Oxide's published plugin guidelines forbid malicious code such as backdoors, spyware and data miners, and unknown code can do anything the server process can do). Second, you inherit any legal exposure for copying without permission. Third, if you then sell or republish it, your customers inherit both problems.

**Safer version.** Only use plugins and snippets from sources that publish a clear licence and the source code. Read what you copy before you run it. Keep a `THIRD_PARTY.md` file so you can trace every piece. If a file you receive is a compiled DLL with no source, treat it as unknown and do not run it on a server that holds real player data.

Other points:

- A licence file is not a place for secrets. Do not put keys, webhook addresses or personal e-mail addresses in a `LICENSE`, README or example config that you publish.
- A changed licence generally applies to future releases only: people who already received the old version usually keep the permissions they were given. Rules differ by country, so check before relying on this. Decide carefully before you publish the first time.
- Do not describe your plugin in a way that implies endorsement by Facepunch, Oxide, uMod or Carbon: it can mislead players and owners about who stands behind the code.

## Performance considerations

Licence text has no runtime cost, but the choices around it do affect your server.

- Printing licence lines with `Puts` in `OnServerInitialized` runs once. Do not print it from a frequently called hook, because every call writes to the console and the log file.
- Each `ChatMessage` call is a separate message to the player. Keep the text short, or join the lines into a single message with line breaks.
- Do not add an automatic licence or "phone home" check that calls a web server on a timer; web requests belong behind an explicit, documented option, and [Publishing free and commercial plugins](Academy-L099-Publishing-free-and-commercial-plugins) explains why. A repeated request is also wasted work on the main thread's callback queue.
- Keep `THIRD_PARTY.md` and `LICENSE` in the repository, not in the plugin. The plugin file stays small and compiles faster.

## Practice exercises

1. **Find the licence.** Open the repositories for Oxide.Rust and Carbon (links below) and write down the licence of each. State which one is copyleft.
2. **Add the header.** Take a plugin of your own and add the SPDX line, a copyright line and the unofficial sentence at the top of the file. Check that the class name still equals the file name.
3. **Choose and justify.** You are writing a free plugin that you want server owners to be able to modify and sell inside their own server packs. Choose a licence from the table and explain in two sentences why.
4. **List your dependencies.** Create a `THIRD_PARTY.md` for a plugin that uses one snippet from a tutorial under CC0 and one configuration idea from an MIT-licensed plugin. Write the entries.
5. **Spot the problem.** A product page says: "Official Rust Whitelist plugin, includes Assembly-CSharp.dll so it just compiles." List every problem you can find, using the Facepunch guidelines and this lesson.

## Exercise solutions

<details>
<summary>Solution 1</summary>

Oxide.Rust is MIT (permissive). Carbon is GNU GPL v3.0, which is copyleft. Look for the licence field on each repository page and the `LICENSE` file at the root.

</details>


<details>
<summary>Solution 2</summary>

Top of the file:

```text
// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Your Name
// Unofficial plugin: not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon.
```

These are comments, so they do not change behaviour. Keep the one-line `public class Name : RustPlugin` declaration unchanged and make sure the file name still matches the class.

</details>


<details>
<summary>Solution 3</summary>

MIT (`MIT`) or Apache-2.0 (`Apache-2.0`). Both allow use in closed commercial bundles if the notice is kept, so server owners can modify and sell packs. Apache-2.0 adds a patent grant and a duty to state changes; MIT is shorter and is what Oxide uses. GPL-3.0 would require anyone who distributes a pack to share the source under GPL too.

</details>


<details>
<summary>Solution 4</summary>

```text
# Third-party material

- Config layout idea: from an MIT-licensed plugin, copyright notice retained in
  LICENSE-THIRD-PARTY. Source: <plugin page>. Used under the MIT licence.
- Small helper snippet: from a tutorial published under CC0-1.0. No conditions,
  noted here for traceability. Source: <tutorial page>.
```
The MIT entry matters because MIT requires keeping the notice. CC0 requires nothing, but a record helps you answer questions later.

</details>


<details>
<summary>Solution 5</summary>

Problems: (1) it is presented as "Official", but the Facepunch modding guidelines require a mod not to be presented as official; (2) it ships `Assembly-CSharp.dll`, which is Facepunch's property, and the guidelines allow distributing your own mod but not the game or other Facepunch property; (3) the claim "just compiles" is wrong because owners already have the assemblies in their server folder; (4) no licence, no unofficial statement and no support terms are mentioned. Fix the name, remove the DLL, add the notices.

</details>


## Knowledge check

**Question:** If you publish a plugin with no licence at all, what is the safest assumption for someone who wants to reuse it?

- They may copy it freely because it is public
- They have not been given permission to copy or redistribute it
- It is automatically MIT licensed
- It is automatically in the public domain

<details>
<summary>Show the answer</summary>

**Answer:** They have not been given permission to copy or redistribute it

Copyright arises by default, and a licence is what grants permission, so without one reuse is unclear and should be treated as not permitted.

</details>


**Question:** Which statement about Carbon and plugin licensing is correct?

- Carbon is MIT, so any plugin may use any licence
- All Carbon plugins must be GPL-3.0 by Carbon's own statement
- Carbon is GPL-3.0, and whether that reaches plugins it loads has not been settled by a statement we could find
- Carbon is MPL-2.0

<details>
<summary>Show the answer</summary>

**Answer:** Carbon is GPL-3.0, and whether that reaches plugins it loads has not been settled by a statement we could find

The Carbon repository is GPL-3.0, the GNU FAQ does not address runtime-compiled plugins, and no published Carbon position was found, so get legal advice if it matters.

</details>


**Question:** What do the Facepunch modding guidelines say about selling a mod?

- It is forbidden
- It is allowed only through Facepunch's store
- You may sell a mod you own if you present it as unofficial and do not distribute the game or other Facepunch property
- You must give Facepunch a share of income

<details>
<summary>Show the answer</summary>

**Answer:** You may sell a mod you own if you present it as unofficial and do not distribute the game or other Facepunch property

The guidelines permit selling mods you own, leave payments, refunds and support to you, and require unofficial labelling; the pages we read mention no revenue share, but read the current text yourself.

</details>


**Question:** Which SPDX identifier is spelt correctly for the permissive licence Oxide uses?

- `Mit-license`
- `GPL3`
- `MIT`
- `Apache2`

<details>
<summary>Show the answer</summary>

**Answer:** `MIT`

SPDX lists `MIT` exactly; unlisted spellings cannot be recognised by tools.

</details>


## Further reading

- [Facepunch modding guidelines](https://facepunch.com/legal/modding): the primary page on selling mods, unofficial labelling and distributing the game.
- [Facepunch community server and hosting guidelines](https://facepunch.com/legal/servers): the monetisation limits, including the Facepunch DLC rules, for server operators.
- [GNU GPL FAQ](https://www.gnu.org/licenses/gpl-faq.html): the FSF's own explanations of plugins, aggregation and combining licences.
- [Choose a License](https://choosealicense.com/licenses/): plain summaries of MIT, Apache-2.0, GPL-3.0 and others, with the conditions of each.
- [SPDX licence list](https://spdx.org/licenses/): the exact identifiers to use in file headers.
- [uMod approval guide](https://umod.org/guides/development/approval-guide): the licence requirement and other rules for submitting to uMod.


---

← [L096 Semantic versioning and changelogs](Academy-L096-Semantic-versioning-and-changelogs) | [L098 Packaging and documentation](Academy-L098-Packaging-and-documentation) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
