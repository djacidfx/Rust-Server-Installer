[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L100 Maintaining compatibility after Rust updates

| | |
| --- | --- |
| Module | 12 · Publishing and maintenance |
| Level | Advanced |
| Time | About 45 minutes |
| Framework | Oxide and Carbon |

**What you will learn**

- Describe why a monthly Rust update can break a plugin and the typical breakage categories
- Follow a maintenance routine: watch release feeds, test on a staging server, triage, fix, release
- Explain why a plugin whose hook signature no longer matches can fail silently
- Use compile-time symbols such as CARBON to keep one file working on both frameworks
- Add a hook canary that makes silent breakage visible

**Before you start**

- [L096 Semantic versioning and changelogs](Academy-L096-Semantic-versioning-and-changelogs)
- [L099 Publishing free and commercial plugins](Academy-L099-Publishing-free-and-commercial-plugins)
- Comfort reading console and log output


## In plain English

Rust is updated roughly every month, and on the monthly **forced wipe** day the game's server software changes. A plugin is written against the game as it was on the day you wrote it, so each update is a chance that something your plugin relies on has moved.

The Academy's reading of the framework release history shows a recurring pattern: the monthly update changes game types or the places where hooks are attached, the framework (Oxide or Carbon) is patched within hours to days, and plugins that rely on changed members or removed hooks fail to compile or stop reacting until their authors update them. No official page states this as a rule. It is the pattern visible in the framework release history, so treat it as experience-based guidance.

Some terms:

- **Hook**: a named method in your plugin that the framework calls when something happens in the game, such as `OnPlayerConnected(BasePlayer player)`. The framework matches the **name and the parameters**. A hook is described in the Facepunch wiki as a call inserted by Oxide or Carbon so that a plugin method with the matching name and parameters runs.
- **Signature**: a method's name together with its parameter types and return type.
- **Staging**: a test copy of the server, here also the name of the Facepunch beta branch (`staging`) that shows the next update before it reaches everyone.
- **Compile-time symbol**: a name such as `CARBON` that the compiler defines. Code between `#if CARBON` and `#endif` is only compiled when the symbol is defined. It is decided when the plugin is compiled, not while it runs.
- **Canary**: a small check that fails first, to warn you before real harm happens (from the canary kept in coal mines).

This is not a one-off task. Maintenance is a routine, and the sections below turn it into steps you can repeat.

## Compatibility and framework notes

This lesson targets **both** Oxide and Carbon, and the details differ between them.

**Oxide**

- Oxide must be reapplied after every Rust server update, according to Facepunch's own page. Running SteamCMD (the tool that downloads the server) in a start script restores the vanilla files and removes Oxide, so owners update the game first, then install the matching Oxide build.
- Oxide releases for Rust updates appear on the Oxide.Rust GitHub releases page with short notes, for example a patch for a named Rust hotfix. Around the December 2026 update the Oxide.Rust releases page shows four builds between 3 and 9 December 2026 (2.0.7974, 2.0.7994, 2.0.8011 and 2.0.8024), so frequent patches are normal.
- The compiler defines `OXIDE` and `OXIDEMOD` for every plugin. `OXIDE_PUBLICIZED` indicates that the publicizer is on. Extra symbols can be added with the "Preprocessor directives" option in the Oxide config.

> **Unverified:** For Rust, Oxide also defines further symbols (`RUST` is expected, as is a branch form such as `RUST_PUBLIC` and versioned forms), but the exact spellings were inferred from source code and not checked on a server. Read your own server's compiler log before you depend on any symbol other than `OXIDE`.

**Carbon**

- Carbon is **self-updating**: with the default settings it can update itself and download hook updates at boot. Hook behaviour can therefore change between server starts without any change to your plugin. Check the plugin after owners tell you they updated, not only after you do.
- Release channels observed: `production_build` (stable, for wipe-day builds), `edge_build`, `rustbeta_staging_build` (built for the Rust beta staging branch, described as unstable and for developers and testers) and a new-engine build. Carbon's release notes advise the public to use stable builds.
- Carbon defines `CARBON`, `RUST`, `OXIDE_PUBLICIZED` (by default), `WIN` or `UNIX`, the branch symbols `STAGING`, `AUX01` and `AUX02`, and dated protocol symbols such as `RUST_ABV_2511_243_1` and `RUST_BLW_2510`. Carbon's docs use `#if CARBON` and `#if !CARBON` as the way to make one file serve both frameworks.

> **Unverified:** The grammar of Carbon's dated protocol symbols is described with examples that carry dates. Read the current conditionals page before you use one, and do not copy the example names from this lesson. When exactly `STAGING` is defined was not confirmed.

> **Unverified:** Game members such as `BasePlayer` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

**What is the same:** the Oxide-style plugin source (`namespace Oxide.Plugins`, `RustPlugin`) is documented to run on Carbon, hook names are generated from Oxide's list, and both frameworks reload a plugin when its file changes.

**What differs:** command names for owners (`oxide.reload` and `oxide.version` against `c.reload` and `c.version`), Carbon applies hooks dynamically only when a plugin implements them, and some Carbon "community" hooks exist only there.

**News to check (as of 2026-12-15, when this lesson's sources were read).** On 3 December 2026 Facepunch published a devblog saying Rust is moving to an in-house engine, with the server available on a Steam beta branch called `new-engine`, nearly everything in .NET 11 with NativeAOT where sensible. The post says nothing about modding or plugins. The Carbon releases page also shows a Carbon "Ferrite" build for the new-engine server dated 12 December with hooks pinned off, and a third-party report that Oxide had no build for that branch on 9 December and that plugins may need rebuilding for .NET 11. Those last two items are not Facepunch statements and may be out of date by the time you read this. This course teaches plugins for the current server; **check the Facepunch devblog, the Oxide releases page and the Carbon releases page for the present state** before you plan any work for the new branch.

## Step by step

This is the routine. Follow it every month, and again whenever a framework release lands.

1. **Know the date.** The forced wipe is on the first Thursday of the month at 19:00 Europe/London by default, according to the Facepunch wiki (the wipe timer can be changed by an owner, so confirm on the server). The 3 December 2026 update matches that pattern. Put the date in your calendar and plan a free evening.
2. **Subscribe to the feeds, once.** Watch the sources in the table below the list. On GitHub use the repository's watch menu and choose releases; uMod offers an RSS feed on its Rust page and a Discord for news.
3. **Set up a staging server before you need it.** A staging server is a second, private copy of the server you can break. The Facepunch wiki documents installing a beta branch with SteamCMD, for example `app_update 258550 -beta staging`, and returning to the default with the branch name `public`. The commands are below the list. Install the matching framework build on staging. Carbon documents a staging build; whether Oxide publishes a staging build was not found, so on Oxide you may have to wait for the public build.
4. **Test your plugins on staging before the wipe.** Copy your plugin files to staging (`oxide/plugins` or `carbon/plugins`), start it, and read the console. A compile error appears in the console and in the log under `oxide/logs` on Oxide. Then exercise every command and every hook-driven feature once. A short written checklist, one line per feature, saves hours.
5. **On wipe day, update in the right order.** Update the game first, then the framework build that matches it, then start and check. Confirm the framework version with `oxide.version` on Oxide or `c.version` on Carbon. Do not let a start script run SteamCMD against an Oxide server, or the files revert to vanilla.
6. **Triage failures by category.** The Academy infers three typical breakages (no official page lists them), so look for these first: hook signature changes (the hook still exists but its parameters changed), renamed or moved game types and fields (code that referenced a member of a game class no longer compiles), and removed deprecated APIs (something you used was marked obsolete and is gone). A note about a third-party report follows the list.
7. **Check hook names and parameters against the current references.** Oxide's hook pages live under `docs.oxidemod.com/hooks` and Carbon's reference is the hooks page on carbonmod.gg (it loads its data in the browser, so open it in a browser). If the parameter list changed, change your method to match.
8. **Fix, then bump the version.** A compatibility-only fix is a PATCH release (see [Semantic versioning and changelogs](Academy-L096-Semantic-versioning-and-changelogs)). Write the changelog entry, including which Rust and framework builds you tested.
9. **Release and tell people.** Update the marketplace page and the README "Compatibility" line, as described in [Publishing free and commercial plugins](Academy-L099-Publishing-free-and-commercial-plugins). Answer reports calmly (see [Support, issue tracking and community etiquette](Academy-L107-Support-issue-tracking-and-community-etiquette)).
10. **Record what you learned.** Add one line to a `MAINTENANCE.md` file for each break and its cause. Patterns repeat.

The feeds to watch (step 2):

| Source | What it tells you |
| --- | --- |
| Facepunch devblog and changes pages | What changed in the game, in the player-facing notes |
| Oxide.Rust releases on GitHub | The Oxide build for each Rust update, with short notes |
| Carbon releases on GitHub | `production_build`, `edge_build`, `rustbeta_staging_build` and other channels |
| uMod Rust page (RSS) and Discord | Framework news and deprecations |
| Facepunch wiki, Creating a server | The documented way to install the staging branch |

Staging install (step 3). Windows (PowerShell), from your SteamCMD folder:

```powershell
.\steamcmd.exe +force_install_dir C:\rust-staging +login anonymous +app_update 258550 -beta staging validate +quit
```

Ubuntu (bash):

```bash
./steamcmd.sh +force_install_dir /home/rust/staging +login anonymous +app_update 258550 -beta staging validate +quit
```

> **Unverified:** The `+force_install_dir` and `+login anonymous` parts are standard SteamCMD usage and were not re-checked here. The Facepunch wiki page in Further reading documents the `+app_update 258550 -beta staging` part. The Facepunch wiki says no Steam account is needed to run the server.

About step 6: a third-party write-up of the 3 December 2026 update reports several removed Oxide hooks, including `OnNpcAttack` and the `OnExperiment...` family. That report is secondary and was not confirmed in Oxide's own release notes, so use it as an example of the kind of change, and check the hook list yourself.

### Hook signature changes fail silently

This deserves its own warning. The framework calls a plugin method when its **name and parameters match** the hook. Suppose a hook gains a second parameter in an update. Your old method, `OnSomething(BasePlayer player)`, no longer matches. The plugin still compiles. It still loads. The method is simply never called. There is no error. The only symptom is that a feature stops working, which a player will notice before you do. This is why you test features, not just "does it load", and why the canary below exists.

## Complete example

`CompatGuard` is a small diagnostic plugin. It shows three techniques: a compile-time framework label with `#if`, a hook canary (a counter and a timestamp for `OnPlayerConnected`), and a permission-protected status command. It is Oxide-style, meant to run on Carbon too, and source-reviewed only: not compiled, not executed, not runtime-qualified. Save it as `CompatGuard.cs` in `oxide/plugins` or `carbon/plugins`.

**CompatGuard.cs** (complete file)

```csharp
using System;

namespace Oxide.Plugins
{
    [Info("CompatGuard", "WildCat Studio", "1.0.0")]
    [Description("Reports the framework it runs on and whether a key hook has fired, to help check plugins after a Rust update.")]
    public class CompatGuard : RustPlugin
    {
        private const string PermissionAdmin = "compatguard.admin";

        // Edit this note each time you test: the Rust build and the framework version.
        private const string TestedNote = "EDIT ME: Rust build and framework version you tested.";

#if CARBON && STAGING
        private const string Framework = "Carbon (staging build)";
#elif CARBON
        private const string Framework = "Carbon";
#elif OXIDE
        private const string Framework = "Oxide";
#else
        private const string Framework = "an unknown framework";
#endif

        private DateTime loadedAtUtc;
        private DateTime lastConnectUtc = DateTime.MinValue;
        private int connectCount;

        private void Init()
        {
            permission.RegisterPermission(PermissionAdmin, this);
        }

        private void OnServerInitialized()
        {
            loadedAtUtc = DateTime.UtcNow;
            Puts("CompatGuard v1.0.0 is running on " + Framework + ". " + TestedNote);

            if (Framework == "an unknown framework")
            {
                PrintWarning("No known framework symbol was defined when this plugin was compiled.");
            }
        }

        // Canary: if this stops being called after an update, the hook signature may have changed.
        private void OnPlayerConnected(BasePlayer player)
        {
            connectCount++;
            lastConnectUtc = DateTime.UtcNow;
        }

        [ChatCommand("compat_status")]
        private void CommandStatus(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, PermissionAdmin))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            player.ChatMessage("Framework: " + Framework);
            player.ChatMessage("Loaded (UTC): " + loadedAtUtc.ToString("yyyy-MM-dd HH:mm"));
            player.ChatMessage("OnPlayerConnected calls since load: " + connectCount);

            if (connectCount == 0)
            {
                player.ChatMessage("No connect has been seen since the plugin loaded. Connect with a test account to check the hook.");
            }
            else
            {
                player.ChatMessage("Last connect (UTC): " + lastConnectUtc.ToString("yyyy-MM-dd HH:mm"));
            }

            player.ChatMessage(TestedNote);
        }
    }
}
```

## How the code works

- **`using System;`** is needed for `DateTime`, the .NET type for a date and time.
- **`PermissionAdmin`** is the permission name, with the lower-case plugin name and a dot as the prefix.
- **`TestedNote`** is a constant you edit by hand each time you test. It forces the habit of recording what you tested.
- **The `#if CARBON && STAGING` block** is a compile-time choice. The compiler keeps exactly one `Framework` line and discards the others, so there is no cost at run time. The order matters: the most specific condition comes first. `#elif OXIDE` handles Oxide, and `#else` is a safety net for a framework we do not know. Note that a constant must be declared once per compiled version, which is why each branch declares the same name.
- **`loadedAtUtc`, `lastConnectUtc`, `connectCount`** are fields (variables that belong to the plugin). `DateTime.MinValue` is "the earliest possible date" and means "never".
- **`OnServerInitialized()`** records the load time and prints the framework and your note to the console, so every start leaves a line in the log that you can search. If no symbol was defined it prints a warning.
- **`OnPlayerConnected(BasePlayer player)`** is the canary. It does almost nothing: it adds one and stores the time. The signature must match the hook exactly. Oxide's documentation gives it as `void OnPlayerConnected(BasePlayer player)`.
- **`/compat_status`** is protected by a permission, shows the framework, load time and counter, and tells you what to do when the counter is zero.
- **There is no timer and no web request.** Nothing leaves the server and nothing needs cleaning up on unload.

## Expected behavior

If the plugin loads, you should see a console line such as `CompatGuard v1.0.0 is running on Oxide. EDIT ME: ...` (or `Carbon`). If the framework defines none of the symbols, you should see the extra warning.

An administrator who has been granted `compatguard.admin` (`oxide.grant group admin compatguard.admin` on Oxide, `c.grant group admin compatguard.admin` on Carbon) and types `/compat_status` should see the framework, the load time and the number of connects since load. Right after a reload the count is zero and the plugin should suggest connecting with a test account. After a player connects it should increase by one, and the last-connect time should appear.

On a staging server after a Rust update, a counter that stays at zero after a connect is your evidence that the hook is not reaching the plugin.

## Common mistakes

- **Testing only that the plugin loads.** A hook with a changed signature still loads. Fix: exercise every feature.
- **Updating the framework before the game, or running SteamCMD from the start script on Oxide.** The server comes up vanilla or mismatched. Fix: game first, then the matching framework build, and keep SteamCMD out of the start script.
- **Using Carbon-only code without a guard.** Attributes such as `[Permission]`, `[Cooldown]` and APIs such as `EnqueueAsync` do not exist on Oxide and will fail to compile there. Fix: avoid them in a shared file, or wrap them in `#if CARBON`.
- **Copying a dated Carbon protocol symbol from an old example.** It may no longer match. Fix: read the current conditionals page.
- **Using `System.Reflection` to detect features at run time.** uMod blocks reflection in submissions. Fix: use compile-time symbols and tested hooks instead.
- **Leaving `#if` blocks to rot.** Old version guards that nobody tests become dead code. Fix: delete a guard once you no longer support the old version, and note it in the changelog.
- **Declaring the same constant twice outside an `#if`.** The compiler reports a duplicate. Fix: keep each declaration inside exactly one branch.
- **Forgetting to change the version.** Owners cannot tell whether they have the fixed file. Fix: bump the version for every compatibility release.

## Troubleshooting

- **The console shows a compile error naming a game type.** The type or member was renamed or removed. Open your IDE (with references to the new server assemblies), find the new name and update. Because game members come from decompiled game code, nothing in the framework documentation lists them.
- **The plugin loads but a feature does nothing.** Suspect a hook signature change. Compare your method with the current hook page, and check the canary counter.
- **A Carbon owner reports behaviour changed overnight.** Carbon may have downloaded hook updates at boot. Ask for the output of `c.version` and reproduce on the same build.
- **An Oxide owner reports the plugin is gone after a game update.** The game update may have restored vanilla files, removing Oxide. They should reinstall the matching Oxide build.
- **Nothing compiles at all after an update.** The framework build may not match the game yet. Check the releases page for a newer build before you change your code.
- **`oxide.reload` or `c.reload` reports nothing wrong, yet the feature is broken.** Reloading proves only that it compiled. Test the behaviour.

## Security considerations

Update day is when owners are impatient, and impatience is exploited.

**Naive version.** An owner whose plugins broke downloads a "fixed" plugin from a direct message or a file-sharing link, drops it into the plugins folder and moves on. Or an author, in a hurry, makes the plugin compile by deleting the permission check that referred to a changed member.

This is unsafe for two reasons. A plugin runs with the full authority of the server process. A "fix" from an unknown source can contain anything, and Oxide's own guidelines list backdoors, spyware and data miners as malicious code. And removing a check to make code compile silently turns a protected command into one that anyone can run.

**Safer version.** Download updates only from the marketplace page or repository where the plugin was published, compare the version and, where you can, read the diff of what changed. Keep every permission check when you fix compatibility, and re-test who can run each command after a fix. A related habit is to **fail closed**: if a hook your protection depends on has not fired (the canary count is zero where it should not be), disable the risky feature and log a clear warning rather than carry on without protection.

Other points:

- A "known-good" backup of the previous plugin version lets you roll back (see [Backups, rollback and safe updates](Academy-L095-Backups-rollback-and-safe-updates)).
- Do not publish the details of a compatibility bug that is also a security hole before most servers have updated.
- Do not run unreleased staging builds of Carbon on a live server: the release notes describe them as very unstable.

## Performance considerations

- `#if` guards are resolved by the compiler, so they cost nothing at run time. Prefer them to run-time checks of the framework name.
- A canary hook should be tiny: one counter, one timestamp. Hooks such as `OnPlayerConnected` are infrequent, but a canary on a frequent hook (damage, movement) runs thousands of times and would itself cost time.
- Carbon applies a hook only when a plugin implements it. A plugin that implements many hooks it does not need forces more patches. Delete unused hook methods during maintenance.
- After an update, a plugin that now takes noticeable time inside a hook triggers the framework's slow-hook warning in the console ("Calling ... took ..."). Read the log for those lines as part of your checks.
- Do not add a timer that polls for compatibility. The checks above need no timer. If you add one, store it and destroy it in `Unload`.

## Practice exercises

1. **Build the calendar.** Find the next three forced wipe dates for the current default schedule (first Thursday of each month at 19:00 Europe/London) and write them with a reminder one week and one day before.
2. **Subscribe.** Set up watching of the Oxide.Rust and Carbon releases on GitHub, and write down which channel of Carbon you would use on a live server and which on staging.
3. **Write the checklist.** For a plugin of your own, write a staging test checklist with one line per command, per permission and per hook-driven feature.
4. **Add a second canary.** Add a canary for `OnServerSave` (documented for Oxide) to `CompatGuard` and show its count in `/compat_status`. Mention what you must verify on Carbon.
5. **Guard a Carbon-only line.** Write a fragment that sends a message using a Carbon-only feature when `CARBON` is defined, and a plain message otherwise. Explain why it keeps one file for both.

## Exercise solutions

<details>
<summary>Solution 1</summary>

Using the first Thursday rule and the 19:00 Europe/London time: the first Thursdays of January, February and March 2027 are 7 January, 4 February and 4 March. Confirm each on your server (the owner can change the wipe timer, and `PrintWipe` shows upcoming dates according to the Facepunch wiki), and check the devblog because an update can be scheduled separately from the wipe.

</details>


<details>
<summary>Solution 2</summary>

In GitHub, open each repository, choose Watch, then Custom, then Releases. On a live server use Carbon's `production_build` channel (the stable one, which the release notes recommend for the public). Use `rustbeta_staging_build` only on a staging server together with the Facepunch `staging` branch.

</details>


<details>
<summary>Solution 3</summary>

Example lines: "`/greeter` as a player with the permission shows the message", "`/greeter` without the permission is refused", "after a restart the config is still read", "`OnPlayerConnected` counter increases when a test account joins". Include every permission and every hook, so a silent signature change shows up.

</details>


<details>
<summary>Solution 4</summary>

*Fragment, not a complete file:*

```csharp
private int saveCount;

private void OnServerSave()
{
    saveCount++;
}
```
Then add `player.ChatMessage("OnServerSave calls since load: " + saveCount);` to `/compat_status`. On Carbon, whether `OnServerSave` fires was not confirmed, so a count of zero there may mean Carbon does not fire it, not that something broke. Verify on a real server before trusting it.

</details>


<details>
<summary>Solution 5</summary>

*Fragment, not a complete file:*

```csharp
#if CARBON
        private const string Greeting = "Hello from Carbon.";
#else
        private const string Greeting = "Hello from a framework other than Carbon.";
#endif
```
The compiler keeps only one declaration, so the same source file compiles on both frameworks. The `#else` branch means an Oxide server never sees the Carbon-only branch, which is where a Carbon-only API call would fail to compile.

</details>


## Knowledge check

**Question:** A hook gains a new parameter in a Rust update. Your plugin still has the old method signature. What most likely happens?

- The server crashes at start
- The framework fixes the signature for you
- The plugin loads but the method is never called, with no error
- The plugin is deleted

<details>
<summary>Show the answer</summary>

**Answer:** The plugin loads but the method is never called, with no error

Hooks are matched by name and parameters, so a method that no longer matches is skipped silently.

</details>


**Question:** What is the correct update order for an Oxide server on wipe day?

- Oxide first, then the game
- The game first, then the matching Oxide build
- Either order, as long as both are updated
- Only the plugins need updating

<details>
<summary>Show the answer</summary>

**Answer:** The game first, then the matching Oxide build

A game update restores vanilla files, so Oxide must be reapplied afterwards, and Facepunch's page says so.

</details>


**Question:** Which is a safe way to keep one plugin file working on Oxide and Carbon where one line differs?

- Use `System.Reflection` to look for Carbon at run time
- Use `#if CARBON` and `#else` so only one version is compiled
- Keep two copies of the plugin with the same class name
- Remove the line entirely and hope

<details>
<summary>Show the answer</summary>

**Answer:** Use `#if CARBON` and `#else` so only one version is compiled

Carbon documents `#if CARBON` for this purpose, the check costs nothing at run time and reflection is blocked by uMod.

</details>


**Question:** Why test on a staging server before wipe day?

- Because staging is always stable
- To find compile errors and silent hook failures before players see them
- Because Oxide requires it
- Because SteamCMD cannot update the live server

<details>
<summary>Show the answer</summary>

**Answer:** To find compile errors and silent hook failures before players see them

Staging shows the next update early, and testing features there exposes breakage while you still have time to fix it.

</details>


## Further reading

- [Facepunch wiki: Creating a server](https://wiki.facepunch.com/rust/Creating-a-server): SteamCMD, the `258550` app id, beta branches and the note that Oxide must be reapplied.
- [Oxide.Rust releases](https://github.com/OxideMod/Oxide.Rust/releases): the Oxide build and short notes for each Rust update.
- [Carbon releases](https://github.com/CarbonCommunity/Carbon/releases): the production, edge and staging channels.
- [Carbon conditionals](https://carbonmod.gg/devs/features/conditionals): the compile-time symbols `CARBON`, `STAGING` and the dated protocol symbols.
- [Facepunch devblog: Skin Deep](https://rust.facepunch.com/news/skin-deep): the 3 December 2026 post on the new engine and the `new-engine` server branch.
- [uMod Rust page](https://umod.org/games/rust): the RSS feed and links for Rust framework news.


---

← [L099 Publishing free and commercial plugins](Academy-L099-Publishing-free-and-commercial-plugins) | [L107 Support, issue tracking and community etiquette](Academy-L107-Support-issue-tracking-and-community-etiquette) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
