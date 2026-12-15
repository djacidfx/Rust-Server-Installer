[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# Plugin interoperability


**Applies to:** Oxide (verified from source and docs). Carbon has the same attribute and a `Requires` member (verified); comment parsing and some semantics are unverified. Source-reviewed only.

Lessons: [Plugin dependencies](Academy-L080-Plugin-dependencies), [Inter-plugin communication](Academy-L081-Inter-plugin-communication), [Reusable plugin APIs](Academy-L082-Reusable-plugin-APIs), [Hook return values and conflicts](Academy-L044-Hook-return-values-and-plugin-conflicts), [Hook debugging](Academy-L091-Hook-debugging-and-plugin-conflicts).

## Ways plugins talk

| Mechanism | Use | Framework | Confidence |
| --- | --- | --- | --- |
| `[PluginReference] Plugin Name;` | Field set automatically to the loaded plugin of that name | Oxide, Carbon | verified |
| `plugins.Find("Name")` | Look up a plugin at call time; null if missing | Oxide | verified |
| `other.Call("Method", args)` / `Call<T>(...)` | Invoke a public method on another plugin | Oxide | verified |
| `plugins.CallHook("Hook", args)` / `Interface.CallHook("Hook", args)` | Invoke a hook on all plugins | Oxide | verified |
| `// Requires: Name` | Hard dependency; plugin refuses to start without it | Oxide | verified |
| Your own hooks | Call `Interface.CallHook("OnMyEvent", ...)` so others can subscribe | Oxide | verified (usage); semantics inferred |

## PluginReference

| Detail | Confidence |
| --- | --- |
| Oxide: `PluginReferenceAttribute` has constructors `()` and `(string name)`; the field name (or attribute name) is matched to a loaded plugin's `Name`; set when the plugin is added, set to null when removed | verified |
| Carbon: `PluginReferenceAttribute(string name = null, string minVersion = null, bool isRequired = false)` with properties `Name` and `MinVersion`, valid on methods and fields | verified |
| Carbon logs an error if a `[PluginReference]` field cannot be assigned | verified |
| Whether Carbon honours `minVersion` and `isRequired` at runtime | unverified |

*Fragment, not a complete file:*

```csharp
// Oxide RustPlugin. The field name must match the other plugin's name.
[PluginReference] private Plugin Economics;

private bool TryDeposit(string userId, double amount)
{
    if (Economics == null) return false;              // dependency not loaded
    // UNVERIFIED: confirm the method name and parameter types in the other plugin's source.
    // The return value of Call is not checked here; the other plugin's source says what it returns.
    Economics.Call("Deposit", userId, amount);
    return true;   // only means "the call was made", not "the deposit succeeded"
}
```

Economics is documented on its uMod page as exposing `Balance`, `Deposit`, `SetBalance`, `Transfer` and `Withdraw`; parameter types were not confirmed.

## Plugin and Call signatures

| Member | Signature | Confidence |
| --- | --- | --- |
| `plugins.Find` | `Plugin Find(string name)` | verified |
| `plugins.Exists` | `bool Exists(string name)` | verified |
| `plugins.GetAll` | `Plugin[] GetAll()` | verified |
| `plugins.CallHook` | `object CallHook(string hookname, params object[] args)` | verified |
| `Plugin.CallHook` | `object CallHook(string hook, params object[] args)` | verified |
| `Plugin.Call` | `object Call(string hook, params object[] args)` | verified |
| `Plugin.Call<T>` | `T Call<T>(string hook, params object[] args)`; uses `Convert.ChangeType` | verified |
| `Interface.CallHook` | static, many fixed-arity overloads; also `Interface.Call`, `Interface.Call<T>` | verified |
| Behaviour when the method is absent | not read | unverified |
| `Plugin` truthiness | implicit bool conversion makes null-safe checks possible | verified |

## Dependency rules

| Rule | Source | Confidence |
| --- | --- | --- |
| `//Requires: PluginName` must be on its own line (`^//\s*Requires:\s*(\S+?)(\.cs)?\s*$`) | Oxide.CSharp `Constants.cs` | verified |
| Check dependencies in `OnServerInitialized()` or later, not `Init()`, because the reference is set when the dependency has loaded | uMod dependency guideline | verified |
| Oxide.CSharp recompiles dependents after a required plugin compiles | plugin lifecycle docs | verified |
| `OnPluginLoaded(Plugin)` and `OnPluginUnloaded(Plugin)` are subscribed privately by `CSharpPlugin`; as public hooks they are unconfirmed on Oxide | Oxide.CSharp source (private subscription only) | unverified |
| Carbon exposes `Plugin[] Requires` and applies references (`InternalApplyPluginReferences`); a `// Requires:` comment parser was not located | Carbon source and docs | unverified |
| `// Reference: AssemblyName` adds a DLL; references to `Oxide.*`, `Newtonsoft.Json` and `protobuf-net` are ignored or warned | Oxide.CSharp | verified |

Carbon community hooks `OnPluginLoaded` and `OnPluginUnloaded` exist as hook files in `Carbon.Hooks.Community` (verified, signatures not read).

## Designing an API for others

1. Make the public method names and parameter lists stable; list them in your plugin page.
2. Return simple types (`bool`, `int`, `string`, `double`).
3. Validate every argument; the caller is another plugin, not a trusted function (Academy guidance).
4. Treat a missing dependency as a normal case: null-check the reference every time.
5. Do not call into another plugin from `Init()`.
6. Do not publish a hook that blocks the server: hooks run on the main thread.

## Conflicts

Every subscribed plugin's method runs; the last non-null return wins, and Oxide logs "Calling hook X resulted in a conflict between the following plugins" when two or more return different non-null values. Returning null means "no opinion". See the per-hook rows in [Hook reference](Academy-Reference-Hooks). Carbon's dynamic patching can change which hooks fire between boots (see [Oxide and Carbon compatibility](Academy-Reference-Oxide-and-Carbon-compatibility)).

## Known third-party plugins

Economics, Image Library, Server Rewards, Friends and Clans each have a uMod page (MIT with varying distribution notes). Only what their uMod pages say was recorded; read the plugin's own documentation for its API before calling it. Do not copy their code.

Sources: https://docs.oxidemod.com/guides/developers/attributes, https://github.com/OxideMod/Oxide.CSharp/blob/develop/src/CSharpPlugin.cs, https://github.com/OxideMod/Oxide.Core/blob/develop/src/Libraries/Plugins.cs, https://github.com/OxideMod/Oxide.Core/blob/develop/src/Plugins/Plugin.cs, https://github.com/OxideMod/Oxide.Core/blob/develop/src/Interface.cs, https://github.com/OxideMod/Oxide.Docs/tree/main/docs/guides/developers/../reviewers/guidelines/dependencies.md, https://github.com/CarbonCommunity/Carbon/tree/main/src/Carbon.Components/Carbon.Common/src/Oxide/Plugin.cs, https://github.com/CarbonCommunity/Carbon/blob/main/src/Carbon.Components/Carbon.SDK/src/Plugins/Attribute.cs, https://umod.org/plugins/economics.


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
