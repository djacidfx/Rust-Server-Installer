[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# Compiler errors quick reference


**Applies to:** Oxide and Carbon. Oxide loader rows: verified from `develop` branch source (version-sensitive). Carbon rows: partly verified, partly inferred, as labelled. General C# rows: standard compiler behaviour, not taken from the Academy's source review (see the callout below). Source-reviewed only; nothing here was compiled or run. For the teaching version see [Compiler errors](Academy-L089-Compiler-errors).

> **Unverified:** The exact wording of compiler messages differs between compiler versions and languages. Text shown in `code` below is either quoted from the framework source or docs that were reviewed (marked "recorded") or paraphrased (marked "illustrative"). Match on the error code and the idea, not on the exact sentence.

## How to read a plugin compile error

1. Find the first error in the log, not the last. One missing brace or `using` can cause dozens of follow-on errors.
2. Note the file name, line and column the message gives. Fix the earliest line first, save, and let the framework recompile.
3. Errors with a `CS` prefix and four digits come from the C# compiler (Roslyn). Messages that start with the framework name or mention "plugin" come from the Oxide or Carbon loader, which checks the source before the compiler runs.
4. If the file is rejected before compilation, no `CS` code appears. That points at a loader rule (next table).

Oxide compiles plugins in a separate Roslyn process and writes compiler logs to its log directory (the file name pattern `oxide.compiler_<date>.log` comes from source; the owner docs say errors are logged under `oxide/logs`, but the exact folder for the compiler log was not confirmed). Carbon compiles on its own compilation thread; its log folder name `carbon/logs` is inferred from source method names.

## Loader rules (Oxide)

These checks happen on the source text before or during compilation. They are verified from Oxide.CSharp source on the `develop` branch. See [Metadata and naming](Academy-L027-Metadata-and-naming-conventions) and [Creating an empty plugin](Academy-L026-Creating-an-empty-plugin).

| Symptom | Typical cause | Fix | Confidence |
| --- | --- | --- | --- |
| Log says the file "is a uMod plugin, not an Oxide plugin"; plugin removed (recorded) | A line contains `namespace uMod.Plugins` (the uMod framework dialect) | Use the block form `namespace Oxide.Plugins { ... }` and a base class ending in `Plugin`, such as `RustPlugin`. Do not copy code from uMod framework guides. | verified |
| "Plugin filename X.cs must match the main class" (recorded) | The file name differs from the class name | Rename the file or the class so both are identical, PascalCase, for example `HelloWorld.cs` and `class HelloWorld` | verified |
| Plugin not recognised at all, or the main class is not found | The main class declaration spans several lines, or its base type does not end in `Plugin`. The loader reads one line with the pattern `class Name : SomethingPlugin` | Put the declaration on one line: `public class HelloWorld : RustPlugin` | verified |
| "Main plugin class should not have a constructor defined" (recorded) | A constructor was written in the main plugin class | Remove it. Do start-up work in `Init()`, `Loaded()` or `OnServerInitialized()` ([lifecycle](Academy-L037-Plugin-and-server-lifecycle)) | verified |
| "Info attribute missing" (recorded) | No `[Info("Title", "Author", "1.0.0")]` on the class | Add the attribute directly above the class | verified |
| Warning that the version is not `major.minor.patch` | The third `Info` argument is not like `1.0.0` | Use three numbers: `"1.0.0"`. The wording of the warning is not recorded. | verified (behaviour) |
| Plugin refuses to start and names another plugin | A `// Requires: PluginName` comment names a plugin that is not in the plugin folder | Install the other plugin, or remove the comment if the dependency is optional. The comment must sit on its own line ([dependencies](Academy-L080-Plugin-dependencies)). | verified |
| Warning that a `// Reference:` assembly was not found | The named DLL cannot be located | Check the spelling. References to `Oxide.*`, `Newtonsoft.Json` and `protobuf-net` are already present and are ignored or warned about. | verified |
| A `// Define:` line has no effect | Oxide.CSharp has no `// Define:` directive in the files read | Do not use it. Use the `#if` symbols or the "Preprocessor directives" option in `oxide.config.json` instead. | inferred (absence) |

## Common C# diagnostics

These are general C# compiler messages that learners meet often. They are standard compiler behaviour and were not taken from the reviewed framework sources; the codes are the stable part, the wording below is illustrative.

| Code and illustrative message | Typical cause | Fix |
| --- | --- | --- |
| CS1002: `; expected` | A statement is missing its semicolon, often on the line above the reported one | Add the `;`, check the previous line |
| CS1513: `} expected` | A block was opened but never closed, or a stray `{` | Count braces; let the editor auto-format the file to expose the mismatch |
| CS1514: `{ expected` | A `{` is missing after a method, class or namespace header | Add the opening brace |
| CS0103: `The name 'x' does not exist in the current context` | A variable or method name is misspelled, out of scope, or declared in another method | Fix the spelling, declare the variable in scope, or pass it in as a parameter |
| CS0246: `The type or namespace name 'X' could not be found` | A type needs a `using` directive or an assembly reference, or the name is misspelled | Add the right `using` line (for example `System.Collections.Generic` for `List<T>`, `System.Linq` for LINQ, `UnityEngine` for `Vector3`), or check the game assembly is referenced. Also check the capitalisation. |
| CS1061: `'T' does not contain a definition for 'M'` | The member does not exist on that type, or an extension method's namespace (such as `System.Linq`) is not imported, or the game removed or renamed the member | Check the spelling and the type; add the `using`; re-check the member in your IDE after a Rust update |
| CS0117: `'T' does not contain a definition for 'M'` | Static member lookup on a type failed | Same checks as CS1061 |
| CS0161: `not all code paths return a value` | A method with a return type has a branch that ends without `return` | Return a value on every path, including after `if` and `switch` |
| CS0165: `Use of unassigned local variable` | A variable is read before it is given a value on every path | Give it an initial value where declared |
| CS0029: `Cannot implicitly convert type 'A' to 'B'` | Assigning one type to another without conversion, such as `string` to `int` | Parse or convert explicitly, for example with `int.TryParse` ([argument validation](Academy-L050-Arguments-and-input-validation)) |
| CS0266: `Cannot implicitly convert ... An explicit conversion exists` | A narrowing conversion such as `double` to `int` or `object` to a specific type | Add a cast or use the correct type |
| CS0019: `Operator cannot be applied to operands` | Comparing or combining incompatible types | Convert one side, or compare like with like |
| CS1503: `Argument N: cannot convert from 'A' to 'B'` | A method was called with an argument of the wrong type | Check the method signature, convert the value |
| CS7036: `There is no argument given that corresponds to the required parameter` | A required argument is missing from a call | Supply it, or call the right overload |
| CS0120: `An object reference is required for the non-static ...` | An instance member was used from a `static` method | Remove `static` from the method, or use an instance |
| CS0122: `'X' is inaccessible due to its protection level` | The member is private or internal | Use a public alternative. Game members that are non-public may still compile on a server with the publicizer on, but your IDE may not see them. |
| CS0101 or CS0111: `already contains a definition` | Two types or two methods with the same name and parameters | Rename or remove the duplicate. Two plugin files with the same class name collide. |
| CS0115: `no suitable method found to override` | `override` on a method that the base class does not have, or a mistyped hook signature | Check the signature, or drop `override` (hooks are normally plain methods) |

> **Note:** When a hook method has the wrong parameter list, the compiler usually accepts it, because hooks are matched by name and parameters at run time, not by the compiler. The symptom is a hook that never runs, not an error. See [Runtime errors](Academy-Reference-Runtime-errors-and-log-situations) and [Hook debugging](Academy-L091-Hook-debugging-and-plugin-conflicts).

## Language level and runtime types

| Symptom | Typical cause | Fix | Confidence |
| --- | --- | --- | --- |
| A "feature is not available in C# N" style error in an IDE project | The project `LangVersion` is lower than the syntax you used. A .NET Framework project defaults to C# 7.3 | Use simpler syntax, or set `<LangVersion>` deliberately in your IDE project. Do not use `latest`; it varies by machine. | verified (defaults) |
| Code compiles on the server but fails later when the plugin runs or loads | Plugins run on Unity's Mono with the .NET Framework 4.x library surface (`net48`). Newer syntax may compile (Oxide `develop` defaults to C# 14, Carbon uses Roslyn `Preview`) while the runtime lacks the library types behind it | Stay with conservative C#: plain classes, `List<T>`, `Dictionary<K,V>`, lambdas, `$""`, `?.`, `??`. Avoid records, `init`, switch expressions, ranges and nullable annotations. This is Academy guidance (inferred), not an Oxide or Carbon rule. | inferred |
| A tuple or `ValueTuple` type error | `System.ValueTuple` may be missing from the runtime profile | Use a small class or two out parameters instead | unverified |

## Carbon notes

| Symptom | Typical cause | Fix | Confidence |
| --- | --- | --- | --- |
| Plugin with `[Permission]`, `[Group]`, `[AuthLevel]`, `[Cooldown]` or `[ProtectedCommand]` fails to compile on Oxide | These attributes are Carbon-only | Check permissions in the method with `permission.UserHasPermission`, or wrap the Carbon-only code in `#if CARBON` | verified (docs); inferred (Oxide behaviour) |
| `CarbonPlugin`, `Carbon.Plugins`, `CreateCUI()`, `LUI` or `EnqueueAsync` not found on Oxide | Carbon-only types and members | Use `namespace Oxide.Plugins`, `RustPlugin` and Oxide APIs for code that must run on both | verified |
| Carbon rejects or ignores a plugin that Oxide accepts | Carbon re-implements the Oxide API in its own libraries; signatures may differ in a detail | Compare the member in Carbon's source or docs; report the difference with the framework version | inferred |
| Errors only in the IDE, none on the server | The IDE lacks the game, Carbon or publicized assemblies. Carbon's docs have you import `Carbon.targets` into the `.csproj` and enable `DeveloperMode` so patched assemblies are written to `carbon/developer/patched_assemblies/` | Follow Carbon's project guide; restart the IDE after editing the project | verified |
| Plugin that failed to compile stays loaded or is unloaded | Config key `Compiler.UnloadOnFailure` controls what happens on a failed recompile | Read the key's current value in `carbon/config.json` before assuming either behaviour | verified (key exists); behaviour not read |
| Carbon exposes hooks named `OnCompilationFail` and `OnConstructorFail` | Community hooks in the Carbon repository | Signatures were not read; check the generated hook reference before relying on them | verified (names only) |
| Message says the plugin has a constructor, or the file name is wrong | The Oxide-style rules also apply in practice because Carbon loads Oxide-style source | Follow the same rules as Oxide. Carbon's own loader text was not read. | inferred |

> **Unverified:** One community bug report claims the Rust server moved to IL2CPP, which would make game assemblies unreadable and cause many CS0246 errors. This is a single unanswered report and the Academy does not teach it as fact. If every game type is "not found" on your server, first check the framework matches the installed Rust version ([after a Rust update](Academy-Reference-Troubleshooting-triage-guide)).

## Checklist before asking for help

- You can quote the first error with its file, line and code.
- The file name equals the class name, and the class declaration is on one line.
- The framework version matches the Rust version (`oxide.version` or `c.version`).
- You listed the other plugins that load before yours, if the error mentions a dependency.
- You followed [Manual test plans and bug reports](Academy-L106-Manual-test-plans-and-bug-reports) when writing the report.

See also: [Runtime errors](Academy-Reference-Runtime-errors-and-log-situations), [Troubleshooting](Academy-Reference-Troubleshooting-triage-guide), [Developer resources](Academy-Reference-Developer-resources).


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
