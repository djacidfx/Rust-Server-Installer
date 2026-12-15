[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L081 Inter-plugin communication

| | |
| --- | --- |
| Module | 10 · Advanced development |
| Level | Advanced |
| Time | About 45 minutes |
| Framework | Oxide |

**What you will learn**

- Call a method in another plugin with Plugin.Call and check the answer
- Explain the difference between a direct call and a hook-based event
- Fire and receive a custom hook with Interface.CallHook
- Pass only simple values between plugins and validate player input on both sides

**Before you start**

- [L015 Methods, parameters and return values](Academy-L015-Methods-parameters-and-return-values)
- [L044 Hook return values and plugin conflicts](Academy-L044-Hook-return-values-and-plugin-conflicts)
- [L080 Plugin dependencies](Academy-L080-Plugin-dependencies)


## In plain English

[Plugin dependencies](Academy-L080-Plugin-dependencies) showed how to find another plugin. This lesson shows how the two plugins talk. There are two styles, and a good design usually uses both.

**A direct call is a question.** "Provider, how many points does player 7656... have?" You name a method in the other plugin, hand over some values, and receive an answer. In Oxide the call is `plugin.Call("MethodName", arguments)`. The plugin you ask must be loaded, and you must know the method's exact name and what it expects. The answer comes back as a plain `object`, meaning a value of any type that you must inspect before using.

**A hook-based event is an announcement.** "Everyone: player 7656... just lost 50 points." You do not know who is listening and you do not wait for an answer (or you accept an optional answer from any listener). In Oxide the announcement is `Interface.CallHook("HookName", arguments)`. Every loaded plugin that has a method with that name is called. This is exactly the mechanism Oxide uses for its own hooks such as `OnPlayerConnected`, which you met in [Plugin and server lifecycle](Academy-L037-Plugin-and-server-lifecycle). The plugin that announces needs no reference to the plugins that listen, and the listeners need no reference to the announcer.

A short comparison:

| | Direct call | Hook-based event |
| --- | --- | --- |
| Direction | One plugin asks one named plugin | One plugin tells everyone |
| Needs a reference to the other plugin | Yes | No |
| Answer | One value, or nothing | Optional: see [Hook return values and plugin conflicts](Academy-L044-Hook-return-values-and-plugin-conflicts) |
| Typical use | "Give me data", "do this for me" | "This happened", "may I do this?" |
| If nobody is there | Your code must handle null | The call is simply unanswered |

Both styles move values across a boundary between two separately written programs. The most reliable rule is to send only simple things over the boundary: text, whole numbers, decimal numbers, true/false. Do not hand another plugin your private classes, because their plugin cannot see your class definition and a reload of either plugin invalidates the objects.

The examples continue the fictional `PointsProvider` and `PerkBoard` from lesson L080. Here the consumer is a new plugin, `PointsAnnouncer`, that buys a perk and prints a chat message whenever points change. The provider itself is written in [Reusable plugin APIs](Academy-L082-Reusable-plugin-APIs).

## Compatibility and framework notes

This lesson targets Oxide. Carbon includes an Oxide-compatible plugin layer, so the same code is expected to compile there too.

- Confirmed for Oxide: on a plugin object, `Call(string hook, params object[] args)` and `Call<T>(string hook, params object[] args)` exist; `plugins.Find`, `plugins.Exists`, `plugins.GetAll` and `plugins.CallHook` exist; Oxide's own source uses the static `Interface.CallHook(name, args)`, and the static `Interface` class has fixed-argument-count overloads of it. The `Plugin` type converts to a bool, so `if (plugin)` is null-safe, but this lesson uses `!= null` to be clear.
- Confirmed for Carbon: the Oxide compatibility layer provides `Plugin`, `PluginReference` and the Oxide-style libraries. Carbon dispatches its own game hooks internally in a different way (numeric hook ids), but plugin authors still declare a method named after the hook.
- Differs: nothing in this lesson uses a Carbon-only feature.

> **Unverified:** What `Plugin.Call` returns when the named method does not exist on the target plugin was not read in the source. Treat the answer as possibly null every time. Also, `Call<T>` is documented to convert the answer with `Convert.ChangeType`; this lesson avoids it because converting a null answer to a number is likely to throw. Confirm both in your IDE or by reading `Plugin.cs` before relying on them.

> **Unverified:** Whether Carbon delivers a custom hook fired through `Interface.CallHook` to every plugin exactly as Oxide does was not confirmed in the Carbon source read. Test custom hooks on both frameworks if you ship to both.

> **Unverified:** The source review noted a spelling question (`Interface.CallHook` versus `Interface.Oxide.CallHook`). Use `Interface.CallHook` as Oxide's own source does, and let your IDE confirm the overload you use.

> **Unverified:** Game members such as `BasePlayer.activePlayerList` and `player.UserIDString` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

## Step by step

1. Make sure you have the provider from [Reusable plugin APIs](Academy-L082-Reusable-plugin-APIs), or write this lesson's consumer first and the provider afterwards. The consumer is safe without it, as lesson L080 explained.
2. Create `PointsAnnouncer.cs` (the file name must equal the class name).
3. Copy the complete example below into it and save.
4. Copy the file into `oxide/plugins` (Carbon: `carbon/plugins`).

   Windows (PowerShell):

   ```powershell
   Copy-Item .\PointsAnnouncer.cs C:\rustserver\oxide\plugins\PointsAnnouncer.cs
   ```

   Ubuntu (bash):

   ```bash
   cp ./PointsAnnouncer.cs ~/rustserver/oxide/plugins/PointsAnnouncer.cs
   ```

5. Watch the console: you should see the plugin load. With the provider present you should also see an API version line; without it, a warning.
6. In game, type `/buyperk`. With the provider loaded and enough points you should see a purchase message; otherwise you should see a short reason.
7. Use the provider's admin command from lesson L082 to add points, and watch for the chat line produced by the hook.
8. Reload the provider with `oxide.reload PointsProvider` (Carbon: `c.reload PointsProvider`) and repeat `/buyperk` to confirm the consumer survives a reload.

## Complete example

**PointsAnnouncer.cs** (complete file)

```csharp
using Oxide.Core.Plugins;

namespace Oxide.Plugins
{
    [Info("PointsAnnouncer", "WildCat Studio", "1.0.0")]
    [Description("Buys a perk through PointsProvider and announces point changes.")]
    public class PointsAnnouncer : RustPlugin
    {
        private const int PerkCost = 50;
        private const int SupportedApiVersion = 1;

        [PluginReference]
        private Plugin PointsProvider;

        private void OnServerInitialized()
        {
            CheckApiVersion();
        }

        private void OnPluginLoaded(Plugin plugin)
        {
            if (plugin != null && plugin.Name == "PointsProvider")
            {
                // Wait one frame so the provider has finished loading before we ask it questions.
                NextFrame(CheckApiVersion);
            }
        }

        // A custom hook. PointsProvider announces it with Interface.CallHook.
        // Signature agreed between the two plugins: userId, new balance, change.
        private void OnPointsChanged(string userId, int newBalance, int change)
        {
            BasePlayer player = FindOnlinePlayer(userId);
            if (player == null)
            {
                return;
            }

            string sign = change >= 0 ? "+" : "";
            player.ChatMessage("Points " + sign + change + ". You now have " + newBalance + ".");
        }

        [ChatCommand("buyperk")]
        private void CmdBuyPerk(BasePlayer player, string command, string[] args)
        {
            Plugin provider = PointsProvider != null ? PointsProvider : plugins.Find("PointsProvider");
            if (provider == null)
            {
                player.ChatMessage("Points are not available right now.");
                return;
            }

            object answer = provider.Call("TrySpendPointsV1", player.UserIDString, PerkCost);
            if (!(answer is bool))
            {
                player.ChatMessage("The points service did not answer. Please tell an administrator.");
                return;
            }

            if ((bool)answer)
            {
                player.ChatMessage("Perk purchased for " + PerkCost + " points. (This example grants nothing else.)");
            }
            else
            {
                player.ChatMessage("You need " + PerkCost + " points to buy this perk.");
            }
        }

        private void CheckApiVersion()
        {
            Plugin provider = PointsProvider != null ? PointsProvider : plugins.Find("PointsProvider");
            if (provider == null)
            {
                PrintWarning("PointsProvider is not loaded. /buyperk is unavailable.");
                return;
            }

            object version = provider.Call("PointsApiVersion");
            if (!(version is int) || (int)version != SupportedApiVersion)
            {
                PrintWarning("PointsProvider reports an unsupported API version. /buyperk may not behave as expected.");
                return;
            }

            Puts("PointsProvider API version " + SupportedApiVersion + " found.");
        }

        private BasePlayer FindOnlinePlayer(string userId)
        {
            foreach (BasePlayer candidate in BasePlayer.activePlayerList)
            {
                if (candidate.UserIDString == userId)
                {
                    return candidate;
                }
            }

            return null;
        }
    }
}
```

## How the code works

**Constants** `PerkCost` and `SupportedApiVersion` keep two numbers that the rest of the code relies on in one place. A *constant* is a value that cannot change while the program runs.

**`OnServerInitialized` and `OnPluginLoaded`** both call `CheckApiVersion()`. The first covers the normal startup case; the second covers a provider that arrives later or is reloaded. Matching the name before acting is the pattern from lesson L080. In the second case the call goes through `NextFrame`, a method every Oxide C# plugin has that runs the given method one server frame later (a *frame* is one pass of the server's main loop). The delay gives the provider time to finish loading, because the source review did not confirm whether the provider is ready to answer inside its own `OnPluginLoaded` announcement. `NextFrame(CheckApiVersion)` passes the method itself, without brackets, so it is not run immediately.

**`CheckApiVersion`** asks the provider, with a direct call, which version of its API it speaks: `provider.Call("PointsApiVersion")`. A call with no extra values is fine. The answer is an `object`, so the code tests `version is int` and then compares the converted number to the version this plugin supports. If the provider is missing, it prints one warning and returns. Asking for a version is how two plugins written at different times avoid silently misunderstanding each other.

**`OnPointsChanged`** is a hook *handler*: a method the server calls when an announcement with that name is fired. Its three parameters (`string userId`, `int newBalance`, `int change`) must match what the announcer sends: the same order and the same simple types. The method finds the player among the connected players and sends a chat message. If the player is not online (for example, an administrator edited the balance of an offline player) the method returns without error. It looks the player up by the text ID each time instead of storing a `BasePlayer` between calls, because a stored player object can refer to someone who has since disconnected.

**`CmdBuyPerk`** asks the provider to spend a fixed amount with `TrySpendPointsV1`. The cost is a constant in this plugin, not a number the player types, which matters for security (see below). The answer is tested with `answer is bool` before it is converted. Only a real `true` counts as success, and a `false` is shown as "you need 50 points".

**The conditional expression** `PointsProvider != null ? PointsProvider : plugins.Find("PointsProvider")` means "use the field if it is set, otherwise search by name".

## Expected behavior

If the plugin and the provider both load, you should see a console line saying `PointsProvider API version 1 found.` and `/buyperk` should answer according to the player's balance. When the provider adds or removes points and announces `OnPointsChanged`, the affected online player should receive a chat line such as `Points +100. You now have 100.`

If the provider is missing you should see the warning at startup and "Points are not available right now." from `/buyperk`, with no exception in the log. If the provider is reloaded, the plugin should print the version line again when the provider reappears. These are expectations from reading the source; the example has not been compiled or run.

## Common mistakes

- **Misspelling the method name.** `provider.Call("TrySpendPoint", ...)` does not match `TrySpendPointsV1`. The call is by text, so the compiler cannot warn you. Copy the name from the provider's documentation, and keep names in constants if you call them in several places.
- **Wrong number or order of arguments.** `Call("TrySpendPointsV1", PerkCost, player.UserIDString)` swaps the two values. The answer is then null or wrong, not a compile error.
- **Converting without checking.** `(bool)provider.Call(...)` throws when the answer is null. Test with `is bool` first.
- **A hook handler whose parameters differ from the announcement.** If the announcer sends three values and your method declares two, the call is likely not delivered to your method. Agree the exact list in writing and update both plugins together.
- **Using a name that Oxide already owns.** A custom hook named `OnPlayerConnected` would collide with a real hook. Give custom hooks names that include your system, such as `OnPointsChanged`, and document them.
- **Storing `BasePlayer` objects from a hook.** Store the ID text, and look the player up when you need them.
- **Expecting an answer from an event.** An announcement has no guaranteed receiver. If you need a definite answer, use a direct call.
- **Sending a big internal object.** Send the player's ID and an amount, not your private `PlayerData` class.

## Troubleshooting

| Symptom | Likely cause | What to do |
| --- | --- | --- |
| `/buyperk` always says "did not answer" | The provider has no method with that exact name, or it returns a different type | Compare the name and return type with the provider; print the type of the answer once with `Puts` while testing |
| `OnPointsChanged` never runs | The provider does not announce it, the names differ, or the parameter list differs | Check the spelling; check the provider's `Interface.CallHook` line and argument order |
| Handler runs but the chat line never appears | The player is offline or the ID text differs | Print `userId` with `Puts`, and compare it with the player's `UserIDString` |
| Console warns about an unsupported API version | The provider's `PointsApiVersion` returns something other than `1` | Update the consumer or the provider so they agree |
| Everything stopped after reloading the provider | The consumer cached a stale reference | Look up the provider each time, as in the example |

## Security considerations

The dangerous part of plugin communication is player input crossing the boundary. Suppose you want a command `/spend <amount>`.

The naive version:

*Fragment, not a complete file:*

```csharp
// Unsafe: the player controls the number and nothing checks it.
int amount = int.Parse(args[0]);
provider.Call("TrySpendPointsV1", player.UserIDString, amount);
```

This is unsafe for three reasons. `int.Parse` throws when the player types text, or when `args` is empty, so a player can generate exceptions at will. A negative number such as `-1000000` reaches the provider; if the provider carries out `balance -= amount`, a negative amount adds points, which is a money-printing bug. And a huge number can overflow the whole-number type and wrap around to a negative value.

The safer version validates before the call and the provider validates again:

*Fragment, not a complete file:*

```csharp
int amount;
if (args.Length != 1 || !int.TryParse(args[0], out amount) || amount < 1 || amount > 500)
{
    player.ChatMessage("Usage: /spend <1-500>");
    return;
}
```

`int.TryParse` returns false instead of throwing. The range `1` to `500` rejects negatives, zero and huge values. The provider in lesson L082 repeats the check, because it cannot know that every caller is careful. Validating on both sides is called *defence in depth*.

Other points:

- Never put a player-chosen method name or hook name into `Call` or `CallHook`. The caller would choose which code runs.
- Treat the answer from another plugin as untrusted data. A plugin can return anything, including null.
- A custom hook that returns a value (see lesson L082) lets any plugin influence the action, for example by blocking it. Document who may do that and keep sensitive hooks to decisions that are safe to override.

## Performance considerations

- Every `Call` and `CallHook` boxes number values and searches for the target method by name. A few calls per command are cheap. Never call another plugin from a very frequent hook such as `OnTick` or `OnFrame` without need.
- `Interface.CallHook` reaches every plugin that subscribes, and a slow listener delays the announcer, because all of it runs on the main thread (see [Hook return values and plugin conflicts](Academy-L044-Hook-return-values-and-plugin-conflicts) for the dispatch rules). Fire an event only when something actually changed, not on every attempt.
- Do not fire an event for every point of a large batch. Combine changes into one announcement if a script changes many players at once.
- Keep payloads small: a text ID and a few numbers. Large lists copied for every announcement waste memory.
- A custom hook does not cost anything when no plugin implements it, apart from the dispatch itself. Oxide only invokes methods that exist.

## Practice exercises

1. **Warm-up.** Change `PerkCost` to 25 and add a message to the success branch that includes the cost. Explain why changing a constant is safer than typing 25 in three places.
2. **Validated command.** Add `/spend <amount>` as a chat command using the safe validation from the security section. Reject anything outside 1 to 500.
3. **Event listener.** Add a second hook handler, `CanChangePointsV1(string userId, int change)`, to a copy of the plugin, that returns `false` when `change` is below `-500`. Explain what the provider must do with that answer (see lesson L082).
4. **Version guard.** Make the plugin remember whether the version check succeeded, and make `/buyperk` refuse to call the provider when it did not.
5. **Design review.** List the exact values `PointsProvider` and `PointsAnnouncer` exchange in this lesson and say which are direct calls and which are announcements.

## Exercise solutions

<details>
<summary>Solution 1</summary>

Change the constant to `25` and use `PerkCost` in the message (`"Perk purchased for " + PerkCost + " points."` already does so). With a constant, one edit changes the price, the request and the message, so they cannot disagree.

</details>


<details>
<summary>Solution 2</summary>

*Fragment, not a complete file:*

```csharp
[ChatCommand("spend")]
private void CmdSpend(BasePlayer player, string command, string[] args)
{
    int amount;
    if (args.Length != 1 || !int.TryParse(args[0], out amount) || amount < 1 || amount > 500)
    {
        player.ChatMessage("Usage: /spend <1-500>");
        return;
    }

    Plugin provider = PointsProvider != null ? PointsProvider : plugins.Find("PointsProvider");
    if (provider == null)
    {
        player.ChatMessage("Points are not available right now.");
        return;
    }

    object answer = provider.Call("TrySpendPointsV1", player.UserIDString, amount);
    player.ChatMessage(answer is bool && (bool)answer ? "Spent " + amount + " points." : "Not enough points.");
}
```

</details>


<details>
<summary>Solution 3</summary>

Add `private object CanChangePointsV1(string userId, int change) { if (change < -500) { return false; } return null; }`. Returning null means "no opinion". The provider, when it fires this hook, must read the answer and cancel the change when the answer is not null, as described in lesson L082. This is the Academy's convention for the custom hook, not a rule of Oxide.

</details>


<details>
<summary>Solution 4</summary>

Add `private bool apiOk;`, set it to `true` at the end of `CheckApiVersion` when the version matches and to `false` on every other path, and at the start of `CmdBuyPerk` return a polite message when `apiOk` is false.

</details>


<details>
<summary>Solution 5</summary>

Direct calls: `PointsApiVersion()` and `TrySpendPointsV1(userId, amount)` from consumer to provider. Announcement: `OnPointsChanged(userId, newBalance, change)` from provider to anyone. All values are text, whole numbers or true/false.

</details>


## Knowledge check

**Question:** What is the main difference between `plugin.Call(...)` and `Interface.CallHook(...)`?

- Call is faster and CallHook is slower in every case
- Call asks one specific plugin; CallHook announces to every plugin that has a method with that name
- CallHook only works for Oxide's own hooks
- Call is only for console commands

<details>
<summary>Show the answer</summary>

**Answer:** Call asks one specific plugin; CallHook announces to every plugin that has a method with that name

A direct call needs a reference to the target plugin. A hook announcement reaches every subscriber without the sender knowing them.

</details>


**Question:** What should you do with the object returned by `provider.Call(...)`?

- Convert it immediately with a cast
- Check that it is the type you expect before converting it
- Ignore it
- Store it in a data file

<details>
<summary>Show the answer</summary>

**Answer:** Check that it is the type you expect before converting it

The answer can be null or a different type; a forced cast throws an exception.

</details>


**Question:** Why should a custom hook pass the player's ID text rather than the `BasePlayer` object?

- BasePlayer cannot be passed to methods
- The ID stays valid and simple across plugins and reloads, and the handler can look the player up if online
- Hooks cannot take objects at all
- The ID is encrypted

<details>
<summary>Show the answer</summary>

**Answer:** The ID stays valid and simple across plugins and reloads, and the handler can look the player up if online

Simple values avoid stale objects and tie the two plugins together less tightly.

</details>


**Question:** A player types `/spend -1000000`. What protects the points system?

- Nothing is needed
- The command rejects the amount, and the provider rejects it again
- The player cannot type negative numbers
- Oxide filters the command

<details>
<summary>Show the answer</summary>

**Answer:** The command rejects the amount, and the provider rejects it again

Validation on both sides prevents a negative amount from adding points.

</details>


## Further reading

- [Oxide Plugin source](https://github.com/OxideMod/Oxide.Core/blob/develop/src/Plugins/Plugin.cs): shows `Call`, `Call<T>` and `CallHook` on a plugin.
- [Oxide plugins library source](https://github.com/OxideMod/Oxide.Core/blob/develop/src/Libraries/Plugins.cs): `Find`, `Exists`, `GetAll` and `CallHook`.
- [Oxide attributes guide](https://docs.oxidemod.com/guides/developers/attributes): `[PluginReference]` and invoking another plugin's public methods.
- [Oxide CSharpPlugin source](https://github.com/OxideMod/Oxide.CSharp/blob/develop/src/CSharpPlugin.cs): how plugin references are set and cleared.


---

← [L080 Plugin dependencies](Academy-L080-Plugin-dependencies) | [L082 Reusable plugin APIs](Academy-L082-Reusable-plugin-APIs) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
