[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L036 Finding and interpreting hook documentation

| | |
| --- | --- |
| Module | 5 · Hooks and game events |
| Level | Intermediate |
| Time | About 35 minutes |
| Framework | Oxide |

**What you will learn**

- Find a hook in the Oxide hook index and read its signature, description and return behaviour
- Explain what returning null, true or false does for specific hooks instead of assuming one rule
- Recognise internal hooks that start with I and avoid implementing them
- Describe at least three cases where a documented parameter list differs from the real call
- Locate a hook's call in the Oxide.Rust source to confirm what a plugin receives

**Before you start**

- [L035 Event-driven programming](Academy-L035-Event-driven-programming)
- [L029 Console logging](Academy-L029-Console-logging)


## In plain English

You will spend a large part of your plugin-writing life looking things up, so the skill of reading hook documentation is worth practising on its own. A hook page tells you three things: what the hook is called, what **signature** it has (the signature is the hook's name plus the list of parameters and the type of value it can return), and what the game does with a value you return.

The problem for beginners is that a hook page looks authoritative but is generated from data, not written by a person for each hook. The Oxide documentation site builds each page from a data file that describes where the framework patches the game's code. That is a very good source, and also a source that can be slightly wrong or ambiguous. Good plugin authors read the page first and then confirm anything that matters in a second place: the real source code that makes the call.

This lesson teaches both: how to read a page at [docs.oxidemod.com](https://docs.oxidemod.com/hooks/index), and how to look at the Oxide.Rust source (the repository that holds the code that calls the hooks) when a page is vague.

There is one more idea to unlearn. Many tutorials say "return false to block an action" or "return true to allow it". That is not a rule. Each hook decides for itself what a returned value means. For some hooks any value that is not null cancels the action, so `false` blocks and `true` also blocks. For others only a `bool` is read, and then `true` allows and `false` denies. For others you return a value that replaces something, such as a number or an item. You must read the entry for the hook you are using.

## Compatibility and framework notes

This lesson targets **Oxide**, because the hook pages and the source repository named here belong to Oxide. The Oxide documentation does not mark which hooks Carbon also provides. Carbon has its own hook reference, which includes an Oxide/Carbon filter, at [Carbon hook reference](https://carbonmod.gg/references/hooks/). If you write for Carbon, check each hook there and treat parity with Oxide as unconfirmed until you do.

What is the same on both frameworks: a plugin method runs only if its name and parameters match the hook, as the Facepunch wiki states. What may differ: the exact set of hooks, their parameters and return rules. Carbon updates itself and can change hook behaviour between boots, so re-read the Carbon reference after updates.

> **Unverified:** Game members such as `BasePlayer`, `HitInfo`, `BaseMelee` and `BaseCombatEntity` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

> **Note:** The hook list in this lesson is a December 2026 snapshot of the development branch of the Oxide repositories. Rust updates monthly and hooks are added, renamed and removed, so the live page is always the authority over this text.

## Step by step

### Step 1: Open the hook index

Open the [hook index](https://docs.oxidemod.com/hooks/index). The hook index recorded 762 hooks in 38 categories. They are grouped by category such as Player, Entity, Item, Server and Structure, and each page has an address of the form `/hooks/<category>/<HookName>`. For example the player connection hook sits under the Player category, at [OnPlayerConnected](https://docs.oxidemod.com/hooks/player/OnPlayerConnected).

### Step 2: Search by what you want to detect

Think about the event in plain words ("a player died", "a player joined"). Use your browser's find command (<kbd>Ctrl+F</kbd>) on the index page for words such as `Death`, `Respawn` or `Connected`. Write down every candidate. Note that many events have a **before** and an **after** pair.

### Step 3: Read the page top to bottom

Every page has the same parts. Use this worksheet:

| Part of the page | What to look for |
| --- | --- |
| Name | Exact spelling and capital letters. Copy it; do not retype it. |
| Description | One line of intent. Do not rely on it for details. |
| Signature | The return type (`void` or `object`), the name, and the parameters with their types. |
| Return behaviour | Words such as "No return behavior" or "Return a value to override default behavior". |
| Alerts | A warning box on hooks that begin with `I` (internal hooks). |
| Called from | The internal method that makes the call, which tells you where to look in the source. |
| Other variants | Overloads with different parameter lists under the same hook name. |

### Step 4: Decide what you may return

Read the return behaviour sentence, then read the "Return values" rules below. If you will return anything other than `null`, or if the hook can change the game, plan to confirm in the source (Step 6).

### Step 5: Copy the signature into your plugin

Copy the name exactly. Keep the parameter types; you may choose your own parameter names. Use `private void` for hooks that return nothing and `private object` for hooks that may return a decision. Return `null` from an `object` hook unless you mean to intervene.

### Step 6: Confirm in the source when it matters

Open the [Oxide.Rust repository](https://github.com/OxideMod/Oxide.Rust). Search the repository for the hook name. Hooks that start with `I` are internal wrappers whose code lives in the `src` folder of the repository (the Academy read them in `src/RustHooks.cs`; file names in a repository can move, so search for the hook name rather than trusting a path). Read what the wrapper passes to `CallHook` and what it does with the returned value.

### Step 7: Try it in a probe plugin

Write a small plugin that only prints a line when the hook fires. The next section is one.

## Complete example

`HookProbe` implements four hooks whose signatures come from the hook pages. It prints the arguments it receives so you can compare them with the documentation. It is source-reviewed only: not compiled, not executed, not runtime-qualified.

**HookProbe.cs** (complete file)

```csharp
namespace Oxide.Plugins
{
    [Info("Hook Probe", "YourName", "1.0.0")]
    [Description("Prints one line each time a few documented hooks fire, to practise matching hook signatures.")]
    public class HookProbe : RustPlugin
    {
        private void OnServerInitialized()
        {
            Puts("HookProbe is listening for connection and respawn hooks.");
        }

        private void OnPlayerConnected(BasePlayer player)
        {
            if (player == null)
            {
                return;
            }

            Puts($"OnPlayerConnected received player '{player.displayName}'.");
        }

        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            if (player == null)
            {
                return;
            }

            Puts($"OnPlayerDisconnected received player '{player.displayName}' and reason '{reason}'.");
        }

        private void OnPlayerRespawned(BasePlayer player)
        {
            if (player == null)
            {
                return;
            }

            Puts($"OnPlayerRespawned received player '{player.displayName}'.");
        }
    }
}
```

## How the code works

Every handler in this file follows the same three-step pattern, which is the pattern you will use for every hook.

1. **Name and parameters copied from the page.** `OnPlayerConnected(BasePlayer player)` matches the documented signature `OnPlayerConnected( BasePlayer player )`. `OnPlayerDisconnected` takes the player and a reason string. `OnPlayerRespawned` takes the player. The word `private` and the type `void` are the style used on the pages.
2. **A guard against null.** The first lines return early when the player is missing. **Return early** means leave the method as soon as you know there is nothing to do, which keeps the rest of the method simple.
3. **A harmless action.** `Puts` writes a line to the server console. Printing arguments is the cheapest way to learn what a hook really gives you.

`OnServerInitialized()` appears without parameters. The hook list in the sources used for this course shows a `bool serverInitialized` parameter for this hook, and says both forms are expected to be accepted because Oxide matches arguments by count (that part is inferred, not documented). Many published plugins and the official tutorial use the parameterless form; [Plugin and server lifecycle](Academy-L037-Plugin-and-server-lifecycle) uses the documented bool form.

### Reading signatures: three worked cases

**Case 1: no return.** The page says `private void OnPlayerConnected( BasePlayer player )` with no return behaviour. Nothing you return can matter, because the method returns `void`. This is a notification.

**Case 2: a hook that can cancel.** The page for `OnEntityTakeDamage` lists variants such as `private object OnEntityTakeDamage( BaseCombatEntity entity, HitInfo hitInfo )` and says to return a non-null value to override default handling. The Facepunch wiki shows the same hook as `object OnEntityTakeDamage(BaseCombatEntity hitEntity, HitInfo info)` and says returning `null` allows damage while `false` blocks it. Here the rule is "any non-null value cancels", so `true` would also block. The return type is `object` because the method may return nothing meaningful (`null`) or a decision.

**Case 3: a hook that wants a bool.** `CanBeWounded(BasePlayer, HitInfo)` reads only a `bool`: `true` makes the player eligible for wounding, `false` makes them not eligible, and any other type is ignored. Returning `null` means "no opinion".

### Return rules, by pattern

The Academy grouped what injected code does into three patterns. They are patterns, not laws: always check the hook.

| Pattern | What your return does | Examples |
| --- | --- | --- |
| Non-null cancels | Any non-null value cancels; `true`, `false`, `0` and a string all cancel. `false` does not mean allow. | `OnPlayerDeath`, `OnPlayerAttack`, `OnPlayerInput`, `CanMountEntity`, `CanBuild` |
| A bool is honoured | `true` forces allow, `false` forces deny; a non-bool is ignored | `CanBeWounded`, `CanWearItem`, `CanCraft`, `CanLootPlayer` |
| A value replaces another | You return a value of the expected type and it replaces what the game would have used | `OnItemUse` (an `int`), `OnMaxStackable` (an `int`), `OnPlayerRespawn` (a spawn point) |

Also remember how plugins combine. When several plugins implement the same hook, all of them run, and the call yields the value returned by the last plugin that returned something other than null. If two plugins return different non-null values, Oxide logs a message that begins "Calling hook X resulted in a conflict between the following plugins". Two plugins that both return `false` do not conflict. Returning `null` is how you say "no opinion". [Hook return values and plugin conflicts](Academy-L044-Hook-return-values-and-plugin-conflicts) goes deeper.

### Names and tenses

The only naming rule the documentation states is that names starting with `I` are internal hooks. They are not called in plugins; they usually have a public counterpart, and the generated page shows a warning box. For example `IOnPlayerConnected` is the internal wrapper, and plugins implement `OnPlayerConnected`. Everything else here is an observation, not a published rule: present-tense names such as `OnPlayerRecover` tend to fire before and can be cancelled, past-tense names such as `OnPlayerRecovered` fire after and return nothing, and names starting with `Can` ask a permission question. There are many exceptions (`OnPlayerAttack`, `OnEntityKill`, `OnPlayerDeath` and `OnItemAction` are "On" hooks that cancel on any non-null value), so read the page rather than the prefix.

### When the page and the real call disagree

The parameter lists on the pages come from the patch data and sometimes name the patched method's own object as "instance". The Academy found these cases, by comparing the pages with the injected code, where what a plugin receives differs from the page:

| Hook | The page says | The real call passes |
| --- | --- | --- |
| `OnPlayerAttack` (melee) | `(BaseMelee instance, HitInfo info)` | `(BasePlayer attacker, HitInfo info)`. The projectile version passes `(BasePlayer, HitInfo)` as documented. |
| `OnLootEntity` | `(PlayerLoot instance, BaseEntity targetEntity)` | `(BasePlayer player, BaseEntity entity)` |
| `OnLootItem` | `(PlayerLoot, Item)` | `(BasePlayer, Item)` |
| `OnFrame` | `object[] args` | the plugin method is `void OnFrame(float delta)` |
| `OnTeamMemberInvite` | the fourth argument shown as a condition flag | a `bool offline`: `true` for the offline-invite patch, `false` for the online one |
| `OnLoseCondition` | `(Item item, ref float amount)` | arguments pass through an array and the plugin may change `amount` through `ref` |

The lesson: for any hook your plugin depends on, confirm the argument types in the source or in a mature plugin, and prefer the signature that working plugins use. A hook with the wrong parameters is silently ignored.

Three more caution flags: the hook `OnPlayerWounded` does not exist (use `OnPlayerWound`); `OnTeamInvite` does not exist (use `OnTeamMemberInvite`); and the lifecycle guide mentions `OnConfigChanged` and a `Shutdown` hook that are not in the hook index. Treat the guide as unreliable on those two.

## Expected behavior

If `HookProbe` loads, the console should show the "listening" line once. When you connect and disconnect with a client, you should see one line for each event with your display name in quotes. When you die and respawn you should see the `OnPlayerRespawned` line. If you make a deliberate mistake, for example by misspelling the method as `OnPlayerRespawnd`, the plugin should still load and the respawn line should stop appearing, because that name is not a hook at all. (Do not test with `OnPlayerRespawn`: that is a real, different hook, and whether a method with fewer parameters than the hook passes is matched is not something these sources settle.)

The documentation does not say whether a player who has just connected is fully loaded at the moment `OnPlayerConnected` fires, so treat the state of the player at that moment as something to observe.

## Common mistakes

- **Trusting one source.** The page is generated; the call is in the source. For hooks that cancel or replace, confirm both.
- **Assuming `false` means "allow".** For "non-null cancels" hooks, `false` cancels.
- **Returning `true` from a void-style hook.** If the hook has no return behaviour, a return value does nothing. If you declared the method as `void`, you cannot return one.
- **Implementing an internal hook.** `IOnPlayerConnected` is not for plugins. Implement `OnPlayerConnected`.
- **Using a name from an old tutorial.** `OnPlayerWounded`, `OnCropGather`, `OnBuildingBlockUpgrade` and `OnTeamInvite` do not exist in the current index.
- **Copying parameter names instead of types.** Names are free; the **types** and their order are what matter.
- **Declaring a different overload.** Some hooks have several signatures (`OnPlayerRespawn`, `OnEntityTakeDamage`). Pick the one that matches the event you want.

## Troubleshooting

| Symptom | Likely cause | What to do |
| --- | --- | --- |
| Handler never runs | Name or parameter types do not match | Paste the signature from the page and compare each type |
| Handler never runs although the name looks right | The page's parameter list may differ from the real call | Read the call in the Oxide.Rust source, or compare with a mature plugin that uses the same hook |
| Hook missing on a Carbon server | Oxide docs do not say whether Carbon provides it | Check the Carbon hook reference |
| Console shows a "conflict between the following plugins" line | Two plugins returned different non-null values for the same hook call | Return `null` unless you mean to decide; see lesson L044 |
| Plugin worked last month, silent now | A Rust update renamed or changed the hook | Search the index for the name; read the Oxide release notes |

## Security considerations

Documentation is part of your trust chain. A signature copied from a forum post or a blog may be old, and a plugin built on it can behave unexpectedly. The most important security habit here is to treat every value returned from a hook as a decision with consequences.

A naive plugin that wants to stop "bad" actions might return `true` from a cancelling hook "to be safe":

*Fragment, not a complete file:*

```csharp
private object OnPlayerAttack(BasePlayer attacker, HitInfo info)
{
    // Naive: any non-null value cancels the attack. This blocks every attack by every player.
    return true;
}
```

This is unsafe because it makes a decision for every player on the server without a condition and without a permission check; the hook is also called very often, so it affects everyone all the time. The safer version returns `null` by default and returns a value only when a specific rule matches, with the rule documented in the plugin description. Never cancel a game action for someone without telling server owners that the plugin does so.

Also never use documentation to look for ways around server protections. This course teaches you to react to events, not to bypass the rules of a server.

## Performance considerations

Reading the page tells you the signature but not the cost. The hook pages carry no performance warnings. The Academy estimates cost from where the hook is injected:

- Very hot: `CanNetworkTo` (checked per entity per player), `OnEntitySaved`.
- Hot: `OnTick`, `OnFrame`, `OnPlayerTick`, `OnPlayerInput`, `OnEntityTakeDamage`, `OnPlayerAttack`, `OnWeaponFired`, `OnItemAddedToContainer`, `OnItemRemovedFromContainer`, `OnEntitySpawned` (fires for every entity while the world loads).

These are inferred, not published. Before you implement a hot hook, ask whether a rarer hook can do the job. When you must use one, write a handler that checks the cheapest condition first and returns at once, never allocates new lists and never writes to the log on every call.

## Practice exercises

1. Open the hook index and find the hooks for a player being killed and a player respawning. Write down each name, parameter list and whether it returns anything.
2. For `OnPlayerDeath`, `CanBeWounded` and `OnItemUse`, state in one sentence what a plugin return does. Then say which of the three return-rule patterns each belongs to.
3. Extend `HookProbe` with a handler for `OnPlayerKicked(BasePlayer instance, string reason, bool reserveSlot)` after reading its page, and print the three values.
4. Explain, using the table in this lesson, why a plugin that declares `OnPlayerAttack(BaseMelee melee, HitInfo info)` could fail to run for melee attacks.
5. Find the call of one hook of your choice in the Oxide.Rust repository and write down what arguments it passes to `CallHook` and what it does with the result.

## Exercise solutions

<details>
<summary>Solution 1</summary>

The death hook is `object OnPlayerDeath(BasePlayer instance, HitInfo info)`: it returns `object`, and any non-null value cancels the death processing. The respawn-after hook is `void OnPlayerRespawned(BasePlayer instance)`, which returns nothing. There is also `OnPlayerRespawn`, which has two overloads and lets you replace where the player spawns. Your answers should name at least these hooks and state that `OnPlayerWounded` is not a hook.

</details>


<details>
<summary>Solution 2</summary>

- `OnPlayerDeath`: any non-null value cancels the death processing (the base death code and the bag handler do not run, so no corpse). Pattern: non-null cancels.
- `CanBeWounded`: a `bool` is honoured; `true` makes the player eligible for wounding and `false` makes them not eligible; other types are ignored. Pattern: a bool is honoured.
- `OnItemUse`: returning an `int` replaces the amount to consume; `0` consumes nothing. Pattern: a value replaces another.

</details>


<details>
<summary>Solution 3</summary>

*Fragment, not a complete file:*

```csharp
private void OnPlayerKicked(BasePlayer instance, string reason, bool reserveSlot)
{
    if (instance == null)
    {
        return;
    }

    Puts($"OnPlayerKicked: '{instance.displayName}', reason '{reason}', reserveSlot {reserveSlot}");
}
```
The sources record a second overload `(Connection connection, string toString)` that fires from an anti-cheat action. This handler matches only the first overload.

</details>


<details>
<summary>Solution 4</summary>

The page lists `(BaseMelee instance, HitInfo info)`, but the melee patch passes the owning player as the first argument, so a plugin receives `(BasePlayer attacker, HitInfo info)`. A method that asks for a `BaseMelee` first does not match, so the framework does not call it. The correct handler is `object OnPlayerAttack(BasePlayer attacker, HitInfo info)`.

</details>


<details>
<summary>Solution 5</summary>

Answers differ. A good answer includes the file you found, the exact line with `CallHook`, the arguments in order, and whether the result is compared with `null`, tested with `is bool`, or used as a replacement value. If you cannot find the call, say so; some hooks are patched into the game assembly rather than written as wrappers in the repository.

</details>


## Knowledge check

**Question:** A hook page says only "Return a value to override default behavior". What should you do before returning a value?

- Return `true`, because true always means allow
- Return `false`, because false always means block
- Read the hook's entry and, if it matters, the call in the source to learn what each value does
- Return an empty string

<details>
<summary>Show the answer</summary>

**Answer:** Read the hook's entry and, if it matters, the call in the source to learn what each value does

Return rules are defined per hook. In some hooks any non-null value cancels; in others only a bool is read.

</details>


**Question:** What does the `I` at the start of `IOnPlayerConnected` tell you?

- It is an important hook for administrators
- It is an internal hook that plugins do not implement; its public counterpart is `OnPlayerConnected`
- It is an Intel-only hook
- It is an obsolete hook

<details>
<summary>Show the answer</summary>

**Answer:** It is an internal hook that plugins do not implement; its public counterpart is `OnPlayerConnected`

The glossary and the generated warning box describe names that start with I as internal.

</details>


**Question:** Which statement about `OnPlayerAttack` for melee attacks is correct?

- The page and the real call agree exactly
- The page lists a BaseMelee first, but the real call passes the owning BasePlayer first
- The hook never fires for melee
- It returns a BaseMelee

<details>
<summary>Show the answer</summary>

**Answer:** The page lists a BaseMelee first, but the real call passes the owning BasePlayer first

The patch passes `GetOwnerPlayer()`, so plugins receive `(BasePlayer, HitInfo)`.

</details>


**Question:** Two plugins both return `false` for the same cancelling hook call. What does Oxide do?

- Logs a conflict and cancels both
- Logs no conflict, because the values are the same
- Unloads one plugin
- Ignores both returns

<details>
<summary>Show the answer</summary>

**Answer:** Logs no conflict, because the values are the same

Conflicts are logged only when two or more plugins return different non-null values.

</details>


**Question:** You write `OnPlayerRespawned(string name)`. What happens?

- The game passes the player's name
- The server crashes
- The method is not called, because the parameters do not match the hook
- Oxide converts the type for you

<details>
<summary>Show the answer</summary>

**Answer:** The method is not called, because the parameters do not match the hook

A plugin method runs only if its name and parameters match the hook.

</details>


## Further reading

- [Oxide hook index](https://docs.oxidemod.com/hooks/index): where every hook page starts; learn its layout.
- [OnPlayerConnected hook page](https://docs.oxidemod.com/hooks/player/OnPlayerConnected): a short, typical page with no return behaviour.
- [OnEntityTakeDamage hook page](https://docs.oxidemod.com/hooks/entity/OnEntityTakeDamage): a hook with variants and a return rule worth reading slowly.
- [Facepunch wiki: Hooks](https://wiki.facepunch.com/rust/Hooks): the publisher's statement that name and parameters must match.
- [Oxide.Rust source repository](https://github.com/OxideMod/Oxide.Rust): the code that calls hooks, where you confirm what a plugin really receives.
- [Carbon hook reference](https://carbonmod.gg/references/hooks/): the Carbon side, with an Oxide/Carbon filter.


---

← [L035 Event-driven programming](Academy-L035-Event-driven-programming) | [L037 Plugin and server lifecycle](Academy-L037-Plugin-and-server-lifecycle) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
