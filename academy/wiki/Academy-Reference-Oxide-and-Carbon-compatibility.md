[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# Oxide and Carbon compatibility


**Applies to:** both frameworks, compared. Oxide facts are verified from the `develop` branch and docs.oxidemod.com; Carbon facts from carbonmod.gg, the Carbon docs repository and the `main` branch (access date 2026-12-15). Both are version-sensitive. Source-reviewed only: no plugin was compiled or run on either framework.

Lessons: [Understanding Oxide and uMod terminology](Academy-L003-Understanding-Oxide-and-uMod-terminology), [Understanding Carbon](Academy-L004-Understanding-Carbon), [Carbon-specific features and compatibility](Academy-L088-Carbon-specific-features-and-compatibility), [Maintaining compatibility after Rust updates](Academy-L100-Maintaining-compatibility-after-Rust-updates).

> **Note:** uMod is the community site and plugin directory, and also the name of a separate framework (`namespace uMod.Plugins`, base class `Plugin`). Oxide.CSharp rejects `namespace uMod.Plugins` ("is a uMod plugin, not an Oxide plugin"). Never mix those APIs into a Rust server plugin.

## Framework basics

| Topic | Oxide | Carbon | Confidence |
| --- | --- | --- | --- |
| What it is | Modding platform with plugins (C#), hooks and extensions | Self-updating mod loader built on C# and Harmony; "drop-in replacement" and "fully compatible with Oxide" (its own claim) | verified (claims made) |
| Install together | Cannot coexist with Carbon | Cannot coexist with Oxide; Oxide's patched DLLs must be reverted with SteamCMD validate | verified |
| How the game is patched | Ships pre-patched Facepunch DLLs | Patches in memory; leaves `RustDedicated_Data/Managed` untouched | verified |
| Platforms | Windows and Linux | Windows and Linux; no OSX support | verified |
| Plugin source | `.cs` compiled by the separate `Oxide.Compiler` (Roslyn) | `.cs` compiled by Carbon itself on a compilation thread | verified |
| C# language level | Default `CompilerLanguageVersion.V14` on `develop`; effective version on a given release unverified | `LanguageVersion.Preview` | verified (source); effective level unverified |
| Runtime | Unity Mono, .NET Framework 4.x profile (`net48`) | Same (`net48`) | verified (target); runtime inferred |
| Publicizer | On by default (`Enable Publicizer`); `OXIDE_PUBLICIZED` symbol | `DeveloperMode` writes publicized assemblies to `carbon/developer/patched_assemblies/`; `Publicizer` config | verified |
| Licence of the framework | Oxide.Rust, Core, CSharp, Common, Unity: MIT; Oxide.Compiler, Oxide.Patcher: MPL-2.0 | Code: GPL-3.0; docs repository: MIT | verified |
| Licence effect on plugins | none stated | Whether GPL reaches plugins that reference Carbon.Common is unresolved; take legal advice | unverified |

## Plugin code

| Topic | Oxide | Carbon | Confidence |
| --- | --- | --- | --- |
| Namespace | `namespace Oxide.Plugins` (block form is the safe choice; the docs tutorial uses the file-scoped form, whether the loader scan accepts it is unconfirmed) | `Oxide.Plugins` (Oxide-style, runs on both) or `Carbon.Plugins` (Carbon-only) | verified |
| Base classes | `RustPlugin : CSharpPlugin`; `CovalencePlugin : CSharpPlugin` | `RustPlugin`, `CovalencePlugin`, `CarbonPlugin : RustPlugin` | verified |
| Main class rule | File name equals class name; one-line declaration ending in a base type whose name ends in `Plugin`; no constructor | Carbon docs show the same shape; Carbon's loader rules not read | verified (Oxide); unverified (Carbon) |
| `[Info]` | `Info(string Title, string Author, string Version)` and a `double` overload; warns if not `major.minor.patch`; missing attribute fails the load | Same signatures | verified |
| `[Description]` | `Description(string)` | Same | verified |
| `using` directives | Plugins list them explicitly | Docs' bare examples have none; implicit usings inferred, list unverified | verified / inferred |
| Library fields | `covalence`, `lang`, `plugins`, `permission`, `webrequest`, `timer`; logging `Puts`, `PrintWarning`, `PrintError` | Carbon.Common re-implements the Oxide-named classes (`Interface`, `OxideMod`, `Lang`, `Permissions`, `Timer`, `WebRequest`, `CuiHelper`, `Covalence`, `Sql`) | verified (files exist); signature parity inferred |
| `#if` symbols | `OXIDE`, `OXIDEMOD`, `RUST`, branch and versioned forms (exact Rust spellings inferred); extra symbols via "Preprocessor directives" in `oxide.config.json` | `CARBON`, `RUST`, `OXIDE_PUBLICIZED`, `WIN` or `UNIX`, branch symbols (`STAGING`, `AUX01`, `AUX02`), protocol symbols | verified |
| `// Requires:` | Parsed by the loader (own line) | Parser not located; `Plugin[] Requires` exists | verified / unverified |
| `// Reference:` | Parsed; adds a DLL | Not read | verified / unverified |
| `// Define:` | Not found; do not teach | Not found | inferred |
| Zip packages | None | `.cszip`: a zip of several `.cs` files sharing one namespace and a `partial class`; dev folder `carbon/plugins/cszip_dev` | verified |
| Extensions | Compiled DLLs; `Oxide.Ext.*.dll` | `ICarbonExtension` DLLs in `carbon/extensions`; `Carbon.Compat` converts Oxide extension DLLs and Harmony mods | verified |
| Game patching from a plugin | Not documented | `[AutoPatch]` with `[HarmonyPatch(...)]` nested classes | verified (docs); Carbon only |

## Folders and paths

| Content | Oxide | Carbon | Confidence |
| --- | --- | --- | --- |
| Root | `oxide/` | `carbon/` | verified |
| Plugins | `oxide/plugins` (`umod/plugins` on some installs) | `carbon/plugins` | verified |
| Config (plugin) | `oxide/config` | `carbon/configs` | verified |
| Data | `oxide/data` | `carbon/data` | verified |
| Lang | `oxide/lang/<code>/<Plugin>.json` | `carbon/lang` (inferred) | verified / inferred |
| Logs | `oxide/logs` | `carbon/logs` (inferred) | verified / inferred |
| Extensions | `oxide/extensions` (inferred) | `carbon/extensions` | inferred / verified |
| Framework config | `oxide.config.json` | `carbon/config.json` (+ `config.profiler.json`, `config.auto.json`, `config.webpanel.json`) | verified |
| Other Carbon folders | n/a | `modules`, `modifiers`, `compiler`, `developer`, `managed` (`lib`, `hooks`, `modules`), `tools` | verified (code) |
| Secrets | none documented | `carbon.vault` in the identity folder | verified |
| Migration | n/a | First start copies Oxide `config`, `data`, `lang`, users and groups into Carbon and moves `Oxide.Ext.*.dll` to `carbon/extensions`; `config` becomes `configs`; once only | verified |

## Console commands

| Task | Oxide | Carbon |
| --- | --- | --- |
| Version | `oxide.version` | `c.version` (alias `carbon`) |
| Load, unload, reload | `oxide.load`, `oxide.unload`, `oxide.reload` | `c.load`, `c.unload`, `c.reload` |
| Grant, revoke | `oxide.grant`, `oxide.revoke` | `c.grant`, `c.revoke` |
| Groups | `oxide.group`, `oxide.usergroup` | `c.group`, `c.usergroup` |
| Show | `oxide.show` | `c.show` |
| Prefix | `o.` shortcut | no `o.` commands; `Aliases` config can map them |
| Carbon only | | `c.plugins`, `c.plugininfo`, `c.plugincmds`, `c.reloadconfig`, `c.cleanup`, `c.migrate_perms_sql`, `c.migrate_perms_proto`, `c.vault*`, `c.installplugin`, `c.uninstallplugin` |

Confidence: verified. `carbon.reload` (Facepunch wiki) is unverified.

## Commands, attributes and permissions

| Topic | Oxide | Carbon | Confidence |
| --- | --- | --- | --- |
| Chat command | `[ChatCommand("x")]`, `(BasePlayer, string, string[])` | Same; `ChatCommandAttribute(string name, string help = null)` | verified |
| Console command | `[ConsoleCommand("x")]`, `(ConsoleSystem.Arg)` | Same; reply with `arg.ReplyWith(...)` | verified |
| Universal command | `[Command("x")]` with `IPlayer` (Covalence) | `[Command("x")]` with `BasePlayer`; player null from the server console | verified |
| RCON-only | none documented | `[RConCommand]` | verified |
| Permission attributes | `[Permission("p")]` on Covalence commands | `[Permission]`, `[Group]`, `[AuthLevel]`, `[Cooldown(ms)]`, `[ProtectedCommand]` | verified |
| Permission API | `permission.RegisterPermission(name, this)` etc. | Same shapes; lowercases names; no prefix warning; `AddUserGroup(..., bool addIfNotExisting = false)` | verified |
| Prefix rule | Warning "Missing plugin name prefix" only | No warning | verified |
| Storage | Protobuf `oxide.users`, `oxide.groups` | Protobuf or SQLite `carbon.perms.db`; migrate with `c.migrate_perms_sql` | verified; unverified (which `PermissionSerialization` value is SQL) |
| Wildcards | `*`, `prefix.*` | Not read | verified / unverified |
| Default groups | `default`, `admin` | `default`, `admin`, `moderator` (config) | verified |

See [Commands and permissions](Academy-Reference-Commands-and-permissions).

## Hooks

| Topic | Oxide | Carbon | Confidence |
| --- | --- | --- | --- |
| Dispatch | `Interface.CallHook("Name", ...)`; all hooks always fire (docs for hook list: docs.oxidemod.com/hooks) | Harmony patches applied only when a loaded plugin implements the hook; `HookCaller.CallStaticHook(<id>, ...)` with a name-hash id | verified |
| Names and signatures | Oxide's `.opj` definitions | Generated from Oxide's `.opj` by `Carbon.Hooks.Generator`, so they match Oxide | verified |
| Extra hooks | n/a | `Carbon.Hooks.Community` names include `CanUseUI`, `OnDestroyUI`, `LoadDefaultConfig`, `OnCompilationFail`, `OnConstructorFail`, `OnPluginLoaded`, `OnPluginUnloaded`, `OnEntityTakeDamageCombat`, rack hooks and permission-event hooks `OnGroupCreated`, `OnGroupDeleted`, `OnGroupParentSet`, `OnGroupPermissionGranted`, `OnGroupPermissionRevoked`, `OnGroupRankSet`, `OnGroupTitleSet` | verified (file names); signatures unverified |
| Self-update | Matching Oxide build per Rust update | Self-updates; can fetch hook updates at boot, so behaviour may change without a plugin change | verified (config); inferred (effect) |
| Authoritative list | docs.oxidemod.com/hooks | carbonmod.gg/references/hooks (client-rendered; not retrievable as text) | verified |

Hook parameters in the Academy's [Hook reference](Academy-Reference-Hooks) are Oxide's; the `frameworks` field there lists Carbon only when the Academy's source review confirms it.

## Config, data, lang, timers, web, CUI

| Topic | Oxide | Carbon | Confidence |
| --- | --- | --- | --- |
| Config | `LoadDefaultConfig()` override, `Config` is `DynamicConfigFile`, `SaveConfig()` | `DynamicConfigFile` present; docs pages for plugin config not found; community hook `LoadDefaultConfig` | verified / inferred |
| Data | `Interface.Oxide.DataFileSystem` (`ReadObject`, `WriteObject`, `ExistsDatafile`) | Same shape, rooted at `carbon/data` | verified |
| Lang | `RegisterMessages(Dictionary<string,string>, Plugin, string lang = "en")`, `GetMessage(key, plugin, userId)` | `RegisterMessages(Dictionary, BaseHookable, string lang = "en")`, `GetMessage(key, hookable, player, lang)`; server language from `Language` config | verified |
| Timers | `Once`, `In`, `Every`, `Repeat`, `Destroy(ref Timer)` | Same names, `TimerInstance`, plus `DestroyAll`, `Clear` | verified |
| Timer cleanup on unload | Owner's timers destroyed when the plugin is removed | Not located | verified / unverified |
| Web requests | `Enqueue` returns `void`; default 30 s; accepts all TLS certificates (develop) | `Enqueue` returns `WebRequest`; `EnqueueAsync` on `CarbonPlugin` only; `WebRequestIp` config | verified |
| Database | `Oxide.Core.SQLite`, `Oxide.Core.MySql` libraries (extension bundling unverified) | `Oxide/SQLite`, `Oxide/MySql` files exist; parity unverified | verified / unverified |
| CUI | `Oxide.Game.Rust.Cui` (`CuiHelper`, `CuiElementContainer`, ...) | Same namespace and helper, plus `Carbon.Components.CUI`, `LUI`, `CreateCUI()` | verified |
| Secrets | Keep in config | `Carbon.Vault` and `[JsonConverter(typeof(Vault.Protected))]` | verified |
| Modules | none | Admin, Color Picker, Date Picker, File Picker, Image Database, Modal (core); AutoWipe, Gather Manager, Selective EAC, Stack Manager, Vanish, Whitelist (optional) | verified |

## Porting checklist (Oxide to Carbon)

1. Replace `o.*` console habits with `c.*` or add `Aliases`.
2. Expect `carbon/configs` instead of `oxide/config`.
3. Do not use Carbon-only attributes or APIs in plugins that must still run on Oxide; guard with `#if CARBON`.
4. Tools that read `oxide.users` fail if Carbon stores permissions in SQLite.
5. Re-check hooks that are Carbon community variants.
6. Extension DLLs go in `carbon/extensions`; closed-source Oxide plugin DLLs are not promised to load (code converts extensions and Harmony mods only).
7. Pin down what is unverified below with a real server before promising compatibility.

## What is unverified

| Item | Why |
| --- | --- |
| Carbon's "over 95% of Oxide plugins" figure | Authors' claim, no method |
| Wiki claims (performance, "no patches") | Marketing summary, no benchmarks |
| Which C# language features compile in practice on either framework | Runtime types on `net48` can be missing; Roslyn versions unconfirmed |
| `[Permission]`, `[Group]`, `[AuthLevel]`, `[Cooldown]` in an `Oxide.Plugins` plugin on Carbon | Not tested |
| Carbon `// Requires:` parsing, `minVersion` and `isRequired` | Parser not located |
| Whether Carbon destroys timers on unload | Not located |
| `OnServerSave`, `OnPluginLoaded`, `OnPluginUnloaded` as public hooks | Not confirmed in docs read |
| `CreateProtectedButton` semantics; `PermissionSerialization` values | Not documented in pages read |
| Exact on-disk names of `lang`, `logs`, `extensions` folders on both | Inferred from code names |
| Oxide docs versus `develop` (compiler `net10.0` versus `net11.0`) | Docs and source disagree |
| Released-build behaviour (TLS acceptance, `Enqueue` return type) | Only `develop` was read |
| 2026-12-03 Facepunch .NET 11 server branch and a Carbon "Ferrite" build without an Oxide build | News; check before relying on either |

## Choosing for a project

| Goal | Suggestion (Academy guidance) |
| --- | --- |
| One plugin on both | Oxide-style dialect (`Oxide.Plugins`, `RustPlugin`), conservative C#, `#if CARBON` for Carbon-only code |
| Carbon features only | `Carbon.Plugins`, `CarbonPlugin`; state it clearly on the plugin page |
| Cross-game | Covalence (`CovalencePlugin`, `IPlayer`) on Oxide; not mixed into Rust-specific code |

Sources: https://docs.oxidemod.com/glossary, https://docs.oxidemod.com/guides/developers/attributes, https://docs.oxidemod.com/guides/owners/commands, https://docs.oxidemod.com/guides/owners/install-oxide, https://github.com/OxideMod/Oxide.CSharp/blob/develop/src/Common/Constants.cs, https://github.com/OxideMod/Oxide.Rust/blob/develop/LICENSE, https://carbonmod.gg, https://carbonmod.gg/devs/creating-your-first-plugin, https://carbonmod.gg/devs/features/conditionals, https://carbonmod.gg/owners/oxide-porting, https://github.com/CarbonCommunity/Carbon/blob/main/LICENSE, https://github.com/CarbonCommunity/Carbon.Documentation/blob/main/docs/owners/oxide-porting.md, https://github.com/CarbonCommunity/Carbon.Documentation/blob/main/docs/owners/configuring-carbon.md, https://github.com/CarbonCommunity/Carbon/blob/main/src/Carbon.Components/Carbon.Common/src/Carbon/Defines.cs, https://wiki.facepunch.com/rust/Carbon.


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
