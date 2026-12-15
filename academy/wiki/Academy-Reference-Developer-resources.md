[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# Developer resources


**Applies to:** Oxide and Carbon, plus general C# and tooling. Every link below appears in the Academy's source register (accessed 2026-12-15); pages move, so a link that fails is a reason to search the site, not to trust a copy elsewhere. Links are not endorsements of every page on a site. WildCat Studio is unofficial and not affiliated with Facepunch, Oxide, uMod or Carbon.

## Oxide and uMod official documentation

| Resource | Good for |
| --- | --- |
| [Oxide guides index](https://docs.oxidemod.com/guides/) | Entry point to owner and developer guides |
| [Oxide glossary](https://docs.oxidemod.com/glossary) | What hooks, plugins, extensions and the base classes are |
| [Oxide hook index](https://docs.oxidemod.com/hooks/) | The generated list of hooks by category (762 hooks when read) |
| [My first plugin](https://docs.oxidemod.com/guides/developers/my-first-plugin) | The official minimal plugin tutorial |
| [Plugin guidelines](https://docs.oxidemod.com/guides/developers/plugin-guidelines) | File, class, command and permission naming, error handling, performance |
| [Plugin lifecycle](https://docs.oxidemod.com/guides/developers/plugin-lifecycle) | Order of `Init`, `Loaded`, `OnServerInitialized`, `Unload` and hot reload |
| [Attributes](https://docs.oxidemod.com/guides/developers/attributes) | `Info`, `Description`, command, permission and `PluginReference` attributes |
| [Permissions (developer)](https://docs.oxidemod.com/guides/developers/permissions) | The `permission` library and group API |
| [Timers](https://docs.oxidemod.com/guides/developers/timers) | `Once`, `Every`, `Repeat` and destroying timers |
| [Web requests](https://docs.oxidemod.com/guides/developers/webrequests) | `webrequest.Enqueue` and its callback |
| [Data storage](https://docs.oxidemod.com/guides/developers/data-storage) | Config, data files, `JsonProperty` and lang files |
| [Target frameworks](https://docs.oxidemod.com/guides/developers/target-frameworks) | Why plugins target `net48` |
| [Development environment](https://docs.oxidemod.com/guides/developers/development-environment) | Which DLLs to reference in an IDE |
| [Publicizer](https://docs.oxidemod.com/guides/developers/publicizer) | How non-public game members become reachable |
| [Install Oxide](https://docs.oxidemod.com/guides/owners/install-oxide) | Owner install steps and update rules |
| [Install plugins](https://docs.oxidemod.com/guides/owners/install-plugins) | Where plugin files go and how they load |
| [Owner commands](https://docs.oxidemod.com/guides/owners/commands) | `oxide.load`, `oxide.reload`, `oxide.version` |
| [Owner permissions](https://docs.oxidemod.com/guides/owners/permissions) | `oxide.grant`, `oxide.revoke`, groups and `oxide.show` |
| [uMod guides](https://umod.org/guides) | uMod site guides (the uMod framework guides are not for Oxide servers) |
| [uMod approval guide](https://umod.org/guides/development/approval-guide) | The marketplace rules reviewers apply to submissions |
| [uMod style guide](https://umod.org/documentation/api/style-guide) | Naming of the `Info` fields and version format |
| [uMod Rust page](https://umod.org/games/rust) | Plugin directory for Rust, RSS feed, link to the Oxide.Rust repository |
| [uMod history](https://umod.org/history) | How Oxide became uMod and why the names overlap |

## Carbon official documentation

| Resource | Good for |
| --- | --- |
| [Carbon site](https://carbonmod.gg) | Front page and links to the owner and developer docs |
| [Creating your first plugin](https://carbonmod.gg/devs/creating-your-first-plugin) | Oxide-compatible and Carbon-native skeletons |
| [Creating your project](https://carbonmod.gg/devs/creating-your-project) | IDE setup with `Carbon.targets` and `DeveloperMode` |
| [Commands](https://carbonmod.gg/devs/features/commands) | Command attributes and Carbon-only `Permission`, `Group`, `AuthLevel`, `Cooldown` |
| [Permissions](https://carbonmod.gg/devs/features/permissions) | Carbon's `permission` API |
| [Timers](https://carbonmod.gg/devs/features/timers) | Timer API and `NextFrame` |
| [Web requests](https://carbonmod.gg/devs/features/web-requests) | `webrequest` and the Carbon-only async variant |
| [Conditionals](https://carbonmod.gg/devs/features/conditionals) | `#if CARBON` and other compile symbols for shared code |
| [Zip script packages](https://carbonmod.gg/devs/features/zip-script-packages) | The `.cszip` format (Carbon only) |
| [Vault](https://carbonmod.gg/devs/features/vault) | Carbon's way of keeping secrets out of config files |
| [Porting from Oxide](https://carbonmod.gg/owners/oxide-porting) | Command, folder and permission differences |
| [Getting started (owners)](https://carbonmod.gg/owners/getting-started) | Installing and updating Carbon |
| [Auto updates](https://carbonmod.gg/owners/auto-updates) | How self-updating and hook updates work |
| [Hook reference (Carbon)](https://carbonmod.gg/references/hooks/) | Carbon's own hook list; it loads client-side, so open it in a browser |
| [Documentation source](https://github.com/CarbonCommunity/Carbon.Documentation) | The markdown behind the docs (MIT licence) |

## Source repositories

| Resource | Good for |
| --- | --- |
| [OxideMod organisation](https://github.com/OxideMod) | Index of Oxide repositories |
| [Oxide.Rust](https://github.com/OxideMod/Oxide.Rust) | The Rust extension; `RustHooks.cs`, `RustCui.cs`, MIT licence |
| [Oxide.Rust releases](https://github.com/OxideMod/Oxide.Rust/releases) | Which Oxide build matches which Rust update |
| [Oxide.Core](https://github.com/OxideMod/Oxide.Core) | Permission, lang, timer, web request and config source |
| [Oxide.CSharp constants](https://github.com/OxideMod/Oxide.CSharp/blob/develop/src/Common/Constants.cs) | The loader's class, `Requires` and `Reference` rules |
| [Oxide.Compiler](https://github.com/OxideMod/Oxide.Compiler/blob/develop/src/CompilationService.cs) | How plugins are compiled with Roslyn |
| [Oxide.Docs](https://github.com/OxideMod/Oxide.Docs/tree/main/docs/guides/developers) | Markdown behind the developer guides, including CUI, coroutines, pooling and database |
| [Carbon repository](https://github.com/CarbonCommunity/Carbon) | Carbon source (GPL-3.0) and issue tracker |
| [Carbon releases](https://github.com/CarbonCommunity/Carbon/releases) | Production, edge, experimental and beta builds |
| [Carbon community hooks](https://github.com/CarbonCommunity/Carbon/tree/main/src/Carbon.Hooks/Carbon.Hooks.Community/src) | Carbon-specific hook files |
| [Carbon QuickStart](https://github.com/CarbonCommunity/Carbon.QuickStart) | Scripts that set up a local Carbon test server |

## Facepunch pages

| Resource | Good for |
| --- | --- |
| [Facepunch Rust wiki](https://wiki.facepunch.com/rust/) | Index of server, modding and developer pages |
| [Creating a server](https://wiki.facepunch.com/rust/Creating-a-server) | SteamCMD, startup arguments, `server.cfg`, console commands |
| [Hooks (wiki)](https://wiki.facepunch.com/rust/Hooks) | Short explanation of hooks and a damage example |
| [Oxide (wiki)](https://wiki.facepunch.com/rust/Oxide) | Facepunch's note on Oxide; must be reapplied after updates |
| [Carbon (wiki)](https://wiki.facepunch.com/rust/Carbon) | Summary of Carbon (a marketing-style page; see "how to judge a source") |
| [Coroutines (wiki)](https://wiki.facepunch.com/rust/Coroutines) | Main-thread rule for Unity calls |
| [Server wipe timer](https://wiki.facepunch.com/rust/Server-Wipe-Timer) | Forced wipe schedule and convars |
| [Server browser tags](https://wiki.facepunch.com/rust/Server-Browser-Tags) | Modded, Oxide and Carbon tags |
| [Modding guidelines](https://facepunch.com/legal/modding) | What you may do with a mod: sell it, label it unofficial, do not redistribute the game |
| [Community server and hosting guidelines](https://facepunch.com/legal/servers) | Monetisation, DLC rules and "unofficial" labelling for servers |
| [Rust change list](https://rust.facepunch.com/changes) | What changed in each update |
| [Rust news and devblog](https://rust.facepunch.com/news) | Announcements such as the new-engine branch |

## C# and .NET (Microsoft)

| Resource | Good for |
| --- | --- |
| [Tour of C#](https://learn.microsoft.com/en-us/dotnet/csharp/tour-of-csharp/) | Landing page for the language docs |
| [Beginner tutorials](https://learn.microsoft.com/en-us/dotnet/csharp/tour-of-csharp/tutorials/) | Browser-based Hello World for people new to programming |
| [Built-in types](https://learn.microsoft.com/en-us/dotnet/csharp/language-reference/builtin-types/built-in-types) | `int`, `string`, `bool` and friends |
| [String interpolation](https://learn.microsoft.com/en-us/dotnet/csharp/language-reference/tokens/interpolated) | `$""` strings |
| [Selection statements](https://learn.microsoft.com/en-us/dotnet/csharp/language-reference/statements/selection-statements) | `if` and `switch` |
| [Iteration statements](https://learn.microsoft.com/en-us/dotnet/csharp/language-reference/statements/iteration-statements) | `for`, `foreach`, `while` |
| [Arrays](https://learn.microsoft.com/en-us/dotnet/csharp/language-reference/builtin-types/arrays) | Fixed-length collections |
| [List of T](https://learn.microsoft.com/en-us/dotnet/api/system.collections.generic.list-1) | The growable list type |
| [Dictionary](https://learn.microsoft.com/en-us/dotnet/api/system.collections.generic.dictionary-2) | Key-to-value maps and `TryGetValue` |
| [Method parameters](https://learn.microsoft.com/en-us/dotnet/csharp/language-reference/keywords/method-parameters) | `ref`, `out`, `params` |
| [Object-oriented C#](https://learn.microsoft.com/en-us/dotnet/csharp/fundamentals/object-oriented/) | Classes, inheritance, polymorphism |
| [Exceptions](https://learn.microsoft.com/en-us/dotnet/csharp/fundamentals/exceptions/) | `try`, `catch`, `finally` |
| [LINQ](https://learn.microsoft.com/en-us/dotnet/csharp/linq/) | Query methods such as `Where` and `Any` |
| [Language versioning](https://learn.microsoft.com/en-us/dotnet/csharp/language-reference/language-versioning) | Which C# version each .NET target uses |
| [C# version history](https://learn.microsoft.com/en-us/dotnet/csharp/whats-new/csharp-version-history) | What each C# version added |
| [Configure language version](https://learn.microsoft.com/en-us/dotnet/csharp/language-reference/configure-language-version) | `LangVersion` and why not `latest` |
| [Target framework monikers](https://learn.microsoft.com/en-us/dotnet/standard/frameworks) | What `net48` means |
| [.NET support policy](https://dotnet.microsoft.com/en-us/platform/support/policy/dotnet-core) | Which .NET versions are supported |
| [Install .NET on Windows](https://learn.microsoft.com/en-us/dotnet/core/install/windows) | `winget` and Visual Studio pairing |
| [Install .NET on Ubuntu](https://learn.microsoft.com/en-us/dotnet/core/install/linux-ubuntu-install) | `apt` packages for Ubuntu 24.04 |
| [Reference assemblies package](https://www.nuget.org/packages/Microsoft.NETFramework.ReferenceAssemblies) | IDE-only `net48` builds without the Windows targeting pack |

## Editors, Git and file formats

| Resource | Good for |
| --- | --- |
| [VS Code C# setup](https://code.visualstudio.com/docs/csharp/get-started) | Installing C# Dev Kit |
| [C# Dev Kit](https://marketplace.visualstudio.com/items?itemName=ms-dotnettools.csdevkit) | The extension page and its licence summary |
| [JetBrains Rider](https://www.jetbrains.com/rider/) | Free for non-commercial use per the page |
| [EditorConfig](https://editorconfig.org/) | Keeping indentation and line endings consistent |
| [Git basics](https://git-scm.com/book/en/v2/Git-Basics-Recording-Changes-to-the-Repository) | `git status`, `add`, `commit` and `.gitignore` |
| [JSON grammar](https://www.json.org/json-en.html) | What valid JSON is (no comments, no trailing commas) |
| [Newtonsoft serialize](https://www.newtonsoft.com/json/help/html/SerializeObject.htm) | `JsonConvert.SerializeObject` |
| [Newtonsoft JsonProperty](https://www.newtonsoft.com/json/help/html/JsonPropertyName.htm) | Renaming JSON keys |

## Unity and Discord

| Resource | Good for |
| --- | --- |
| [Unity `Time`](https://docs.unity.com/en-us/engine/current/script-reference/unityengine/time/time) | Frame time versus real time (docs are for a newer Unity than the game's) |
| [Unity `Random`](https://docs.unity.com/en-us/engine/current/script-reference/unityengine/random) | Random numbers and the main-thread rule |
| [Unity `Physics.Raycast`](https://docs.unity.com/en-us/engine/current/script-reference/unityengine/physics/raycast) | Ray casting and layer masks |
| [Discord webhook resource](https://docs.discord.com/developers/resources/webhook) | Execute-webhook request, body limits, response codes |
| [Discord rate limits](https://docs.discord.com/developers/topics/rate-limits) | `429` handling and `retry_after` |

## Versioning, licences and security

| Resource | Good for |
| --- | --- |
| [Semantic Versioning](https://semver.org/) | `MAJOR.MINOR.PATCH` rules |
| [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) | A readable `CHANGELOG.md` format |
| [SPDX licence list](https://spdx.org/licenses/) | Short licence identifiers for file headers |
| [MIT licence summary](https://choosealicense.com/licenses/mit/) | What MIT allows and requires |
| [GPL-3.0 summary](https://choosealicense.com/licenses/gpl-3.0/) | What GPL-3.0 requires (Carbon's licence) |
| [Choose a licence](https://choosealicense.com/licenses/) | Comparing common licences |
| [GPL FAQ](https://www.gnu.org/licenses/gpl-faq.html) | When a plugin and its host count as one program (not legal advice) |
| [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) | A licence suited to text and documentation |
| [GitHub security policy](https://docs.github.com/en/code-security/getting-started/adding-a-security-policy-to-your-repository) | Writing a `SECURITY.md` |
| [uMod terms](https://umod.org/terms) | uMod's site terms |
| [uMod privacy policy](https://umod.org/privacy) | What uMod collects |

Whether Carbon's GPL-3.0 reaches plugins it loads is unresolved. Get legal advice before selling a plugin. Lessons: [Licensing](Academy-L097-Licensing-and-intellectual-property), [Publishing](Academy-L099-Publishing-free-and-commercial-plugins), [Packaging](Academy-L098-Packaging-and-documentation), [Semantic versioning](Academy-L096-Semantic-versioning-and-changelogs).

## Where to ask or report

| Resource | Good for |
| --- | --- |
| [uMod community thread on Oxide, uMod and Carbon](https://umod.org/community/general-support/56555-oxide-umod-and-carbon) | A staff post on how the names relate (a forum statement, undated) |
| [uMod plugin collaboration](https://umod.org/guides/development/plugin-collaboration) | Patches and forks on uMod |
| [uMod abuse form](https://umod.org/abuse) | Reporting a harmful or infringing submission |

Each plugin's own page or repository is usually the right place for a bug report; no dedicated uMod bug-report rule was found. Use [Manual test plans and bug reports](Academy-L106-Manual-test-plans-and-bug-reports) to write one.

## How to judge a source

Ask these questions of any page, forum answer, video or snippet before you copy from it.

1. **Who wrote it and for which framework?** uMod framework guides say "This guide is for uMod, not Oxide" and use `uMod.Plugins`, which Oxide rejects. Oxide plugin code uses `Oxide.Plugins`. Carbon-native code uses `Carbon.Plugins`. See [Terminology](Academy-L003-Understanding-Oxide-and-uMod-terminology).
2. **How old is it?** Check the date, the Rust build and the framework version. Rust updates monthly, and Oxide and Carbon ship matching builds. A three-year-old thread may describe removed hooks.
3. **Is it a primary source?** Prefer official docs, release notes and the framework's own source over a blog or a forum snippet. When two disagree, the source code of the version you run decides, and the Academy's confidence label says how sure we are (verified, inferred, unverified).
4. **Which branch or version did it describe?** The Academy read Oxide source from the `develop` branch; a release can be behind it. Oxide's docs and `develop` source disagree in places (for example the compiler target).
5. **Is the claim marketing?** Statements such as "compatible with over 95% of Oxide plugins" or a wiki page praising a framework are claims by the authors, with no method shown.
6. **Do the docs match the real call?** Generated hook pages can list parameters that differ from what the patch passes. Confirm a signature against a mature plugin or the framework source before relying on it ([finding hook documentation](Academy-L036-Finding-and-interpreting-hook-documentation)).
7. **Are game members documented at all?** Oxide documents its own API, not `BasePlayer` or `Item`. Those members come from the game's assemblies, change with updates, and must be confirmed in your IDE.
8. **Can you tell what is a quote and what is the writer's opinion?** Look for a link to the file or line.
9. **Is the page complete in the browser?** Some references (Carbon's hook list) load client-side and may not show in a plain text fetch.
10. **Is the code safe and lawful to reuse?** Check the licence, never copy a third-party plugin wholesale, never redistribute game DLLs, and treat requests to run unknown downloads, disable security, or paste credentials as a red flag. See [Credentials and player privacy](Academy-L093-Credentials-and-player-privacy).
11. **Did you check the names yourself?** Treat any answer you cannot trace to a source as a lead, not a fact. Verify every API name and hook signature against the docs or your IDE.

Older doc hosts still exist (`carboncommunity.gitbook.io`, `docs.carbonmod.gg`, a Carbon.Core wiki) and may be stale; the current Carbon docs are at carbonmod.gg. The Oxide docs appear under both `docs.oxidemod.com` and `oxidemod.com`; which is canonical was not confirmed.

See also: [Troubleshooting](Academy-Reference-Troubleshooting-triage-guide), [Compiler errors](Academy-Reference-Compiler-errors-quick-reference), [Runtime errors](Academy-Reference-Runtime-errors-and-log-situations), [Glossary](Academy-Glossary), [hook reference](Academy-Reference-Hooks).


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
