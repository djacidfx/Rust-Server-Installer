[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L096 Semantic versioning and changelogs

| | |
| --- | --- |
| Module | 12 · Publishing and maintenance |
| Level | Intermediate |
| Time | About 30 minutes |
| Framework | General |

**What you will learn**

- Choose the right MAJOR, MINOR or PATCH bump for a change to a plugin
- Write the version in the Info attribute in a form Oxide and uMod accept
- Keep a CHANGELOG.md in the Keep a Changelog layout
- Word a security fix in a changelog without helping an attacker

**Before you start**

- [L095 Backups, rollback and safe updates](Academy-L095-Backups-rollback-and-safe-updates)
- A plugin of your own that has a version in its Info attribute


## In plain English

Every plugin you release needs a **version**: a short label that tells server owners "this is a different build from the one you already have". Without it, an owner who reports "your plugin crashes" cannot say which copy they mean, and you cannot say which copy fixed the crash.

The most common labelling scheme is **Semantic Versioning**, usually shortened to SemVer. The current published version is 2.0.0, and the official page is linked under Further reading. A SemVer version has three whole numbers separated by dots: `MAJOR.MINOR.PATCH`, for example `2.3.1`.

- **MAJOR** goes up when you make a change that can break what other people already rely on (an *incompatible* change).
- **MINOR** goes up when you add something new without breaking what exists (a *backward-compatible* addition).
- **PATCH** goes up when you fix a bug without adding or removing anything people can see (a *backward-compatible* fix).

When a higher number goes up, the lower ones reset to zero: after `2.3.1`, a new feature gives `2.4.0`, not `2.4.1`. SemVer also says that versions starting with `0.` (such as `0.9.2`) mean "initial development": the author promises nothing about stability yet.

SemVer talks about the "public API". An **API** (application programming interface) is the set of things other people are allowed to depend on. For a Rust plugin that is more than code. It is everything an owner or another plugin can touch:

- chat and console commands and their arguments,
- permission names (an owner may have granted `myplugin.use` to a group; renaming it silently removes access),
- configuration file keys and their meaning,
- data file formats (the JSON your plugin saves under `oxide/data` or `carbon/data`),
- methods that other plugins call through `Call`, and any hooks your plugin itself fires.

A **changelog** is the human-readable list of what changed in each version. It answers the question every owner asks before updating: "is it safe, and what will I notice?" This lesson teaches the layout from *Keep a Changelog* version 1.1.0 (also linked below), which is a widely used convention rather than a rule.

> **Note:** This lesson is general software practice applied to plugins. It is not legal advice, and it is not a rule published by Facepunch, Oxide or Carbon. The only version rules from the plugin ecosystem are the ones quoted from uMod and Oxide below.

## Compatibility and framework notes

This lesson targets **both** Oxide and Carbon. The `[Info]` attribute and the chat command example use the Oxide-style dialect (`namespace Oxide.Plugins`, `RustPlugin`), which Carbon documents as running with the same syntax.

What the sources the Academy read confirm about version strings:

- Oxide's plugin loader reads the third argument of `[Info("Title", "Author", "1.0.0")]` and logs a warning if it is not in `major.minor.patch` form (read from the `develop` branch source). Oxide's own plugin guidelines ask for semantic versioning, an `[Info]` version updated on every change, and a `CHANGELOG.md`.
- uMod's style guide says the version must be `x.x` or `x.x.x` and must be updated with every release. It recommends Semantic Versioning but says it is **not fully supported**. Dates and beta labels such as "2017-02-01 Beta 1" are not acceptable.
- Carbon's `[Info]` attribute has the same three-argument shape, plus an overload that takes a number instead of text.

SemVer itself allows a hyphen suffix for a pre-release, such as `1.0.0-beta.1`. Because uMod rejects beta labels, and because we have not confirmed how Oxide's version warning treats a suffix, the safe choice for a plugin you will publish is plain `x.y.z`. Test builds can be shared under a plain version that is clearly marked as a test in your changelog.

> **Unverified:** The exact uMod and Oxide behaviour for a version with a hyphen suffix (for example `1.0.0-beta.1`) was not tested. The uMod style-guide statement about beta labels and the Oxide source warning for non-`major.minor.patch` versions are what those sources record.

> **Unverified:** Game members such as `BasePlayer` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

Do not use the number overload (`[Info("Name", "Author", 1.10)]`). In C#, the number `1.10` is the same value as `1.1`, so your "1.10" release would be indistinguishable from version 1.1. Always write the version as text in quotes.

## Step by step

1. **List your public surface.** Open a plain text file called `CHANGELOG.md` next to your plugin and, at the top, write one line per thing others depend on: commands, permissions, config keys, data files. You will use this list to decide every bump.
2. **Start at `1.0.0` when you publish.** Use `0.x.y` only while you are still changing things freely and tell readers so. Once someone else runs your plugin, treat the public surface as a promise.
3. **Pick the bump for each release.** Ask these questions in order and stop at the first "yes":
   - Did I remove or rename a command, permission, config key or data field, or change what one does? That is a **MAJOR** bump.
   - Did I add a command, permission, config option or behaviour that is optional and leaves existing setups unchanged? That is a **MINOR** bump.
   - Did I only fix a bug or tidy internals? That is a **PATCH** bump.
4. **Change the version in one deliberate step.** Edit the version in the `[Info]` attribute, and in any constant that repeats it (the example below has one, so you can see why it is risky). Search the file for the old number before you save.
5. **Write the changelog entry first, or at the same time.** Add a heading with the version and the date in `YYYY-MM-DD` form, then group the changes under **Added**, **Changed**, **Deprecated**, **Removed**, **Fixed** and **Security**. Keep an **Unreleased** section at the very top for changes that have not shipped yet.
6. **Save and watch the reload.** Both Oxide and Carbon reload a plugin automatically when its file changes (a file watcher), so saving the file to `oxide/plugins` or `carbon/plugins` is enough. Look for the load line in the console, which includes the plugin name and version.
7. **Keep older releases available.** If you publish on GitHub or a marketplace, keep the previous version downloadable so an owner can roll back (the rollback habit is covered in [Backups, rollback and safe updates](Academy-L095-Backups-rollback-and-safe-updates)).

Here is a `CHANGELOG.md` excerpt for the example plugin below. Notice that newest is first, every version has a date and the headings follow the Keep a Changelog names.

```text
# Changelog

All notable changes to VersionNotes are listed here. The format follows
Keep a Changelog 1.1.0 and the project follows Semantic Versioning 2.0.0.

## [Unreleased]

### Added
- Nothing yet.

## [1.2.0] - 2026-12-10

### Added
- /versionnotes now lists the last three releases.
- New permission versionnotes.use. Grant it to the groups that may see the notes.

### Changed
- The command no longer works for players without the permission.
  Owners must grant versionnotes.use after updating.

## [1.1.1] - 2026-11-20

### Fixed
- A spelling mistake in the chat reply was corrected.

## [1.1.0] - 2026-11-02

### Added
- First public chat command, /versionnotes.
```

Read this excerpt as a version-bump exercise. In `1.2.0` the new permission is a **MINOR** addition, but the "Changed" line says the command now requires it. For players that is an incompatible change to behaviour: someone who could use the command yesterday cannot today. A strict reading of SemVer would call that **MAJOR**. A pragmatic author might still choose MINOR because the command is informational, and then say clearly in the changelog what owners must do. What matters is that you decide on purpose and write the consequence down.

## Complete example

This original plugin shows the version in one constant, registers a permission and prints a short list of recent changes in chat. It targets Oxide-style syntax and is meant to run on Carbon too. It is source-reviewed only: not compiled, not executed, not runtime-qualified.

Save it as `VersionNotes.cs` in `oxide/plugins` (Oxide) or `carbon/plugins` (Carbon). The file name must equal the class name.

**VersionNotes.cs** (complete file)

```csharp
namespace Oxide.Plugins
{
    [Info("VersionNotes", "WildCat Studio", "1.2.0")]
    [Description("Shows this plugin's version and its most recent changes in chat.")]
    public class VersionNotes : RustPlugin
    {
        private const string PermissionUse = "versionnotes.use";

        // Keep this equal to the version in the Info attribute above.
        private const string CurrentVersion = "1.2.0";

        private static readonly string[] RecentChanges = new string[]
        {
            "1.2.0 (2026-12-10) Added: /versionnotes lists the last three releases.",
            "1.1.1 (2026-11-20) Fixed: a spelling mistake in the chat reply.",
            "1.1.0 (2026-11-02) Added: first public chat command."
        };

        private void Init()
        {
            permission.RegisterPermission(PermissionUse, this);
        }

        private void OnServerInitialized()
        {
            Puts("VersionNotes v" + CurrentVersion + " is ready.");
        }

        [ChatCommand("versionnotes")]
        private void CommandVersionNotes(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, PermissionUse))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            player.ChatMessage("VersionNotes v" + CurrentVersion);
            for (int i = 0; i < RecentChanges.Length; i++)
            {
                player.ChatMessage(RecentChanges[i]);
            }
        }
    }
}
```

## How the code works

- **`namespace Oxide.Plugins { ... }`** is the block that holds the plugin. A *namespace* is a named folder for code so names do not clash. We use the block form with braces, never the form that ends in a semicolon, and never `uMod.Plugins`, which Oxide rejects.
- **`[Info("VersionNotes", "WildCat Studio", "1.2.0")]`** is an *attribute*: a label attached to the class below it. It gives the loader the title, the author and the version text. The title matches the class name, which is also what uMod's style guide asks.
- **`[Description("...")]`** is an optional second label with one short sentence about what the plugin does.
- **`public class VersionNotes : RustPlugin`** declares the main class on one line. The name after `class` must match the file name, the class must have no constructor, and `: RustPlugin` means "this is a Rust plugin" and gives us `permission`, `Puts` and the hooks.
- **`private const string PermissionUse`** is a *constant*: a named value that cannot change. The permission name starts with the lower-case plugin name and a dot, which is the convention Oxide checks (it logs a warning if the prefix is missing).
- **`CurrentVersion`** repeats the number from `[Info]`. Duplicating it is the risk in this design: on a later release you might change one and forget the other, and the chat output would lie. The comment above it is a reminder, not protection. Searching the file for the old number before saving is the cheap safeguard.
- **`RecentChanges`** is an *array*, a fixed-length list of text values, shared by all commands (`static readonly` means it exists once and is never replaced).
- **`Init()`** is a *hook*, a method the framework calls at a fixed moment. `Init` runs first when the plugin loads, and we register the permission there.
- **`OnServerInitialized()`** runs once the server has finished starting (and also after a runtime reload on a running server). `Puts` writes a line to the server console.
- **`[ChatCommand("versionnotes")]`** makes the method below run when a player types `/versionnotes`. The method receives the player who typed it, the command name and the words after it (`args`).
- **The permission check** uses `player.UserIDString`, the player's Steam ID as text, and returns early with a message when the check fails. Early return keeps the happy path unindented and easy to read.
- **The loop** sends one chat line per entry. A plain `for` loop over an array avoids creating helper objects.

## Expected behavior

If the plugin loads, you should see a console line similar to `Loading plugin "VersionNotes" v1.2.0` from the framework, followed by `VersionNotes v1.2.0 is ready.` from the plugin. The exact framework wording can differ between Oxide and Carbon.

An owner can grant access with the permission commands from the lessons on permissions: on Oxide, `oxide.grant group default versionnotes.use`; on Carbon, `c.grant group default versionnotes.use`. A player in that group who types `/versionnotes` should see four chat lines: the version line and the three change lines. A player without the permission should see the refusal message and nothing else.

If you edit the file and change both version numbers to `1.2.1`, saving should trigger an automatic reload and the console should show the new version.

## Common mistakes

- **Changing `[Info]` but not the constant (or the reverse).** Symptom: the console says one version and chat says another. Fix: keep one place, or search the file for the old number before saving.
- **Using a date or a word as the version**, such as `"2026-12-10"` or `"beta"`. uMod rejects dates and beta labels, and Oxide warns when the version is not `major.minor.patch`. Fix: use `x.y.z`.
- **Writing the version as a number**, `1.10`. It equals `1.1`. Fix: write it in quotes.
- **Bumping MINOR for a breaking change.** Owners update expecting nothing to change and their groups lose access. Fix: if you rename a permission, config key or command, bump MAJOR and put the migration step at the top of the changelog entry.
- **Never re-releasing the same number.** If you publish `1.2.0` twice with different code, nobody can tell the copies apart. Fix: any change that ships gets a new number, even a typo fix.
- **Putting the class declaration over two lines**, or adding a constructor. Oxide's loader looks for the class on one line and refuses a main class with a constructor.
- **An empty changelog heading with no date.** A version without a date cannot be matched to a Rust update. Fix: use `YYYY-MM-DD`.

## Troubleshooting

- **The console shows a warning about the version format.** Open the `[Info]` line. The version must be three whole numbers separated by dots, in quotes.
- **`/versionnotes` replies with the refusal message.** The permission was not granted to your group or user. Run `oxide.show perm versionnotes.use` (Carbon: `c.show perm versionnotes.use`) to see who holds it, then grant it.
- **The plugin did not reload after saving.** The file watcher may be disabled. On Oxide the option is `PluginWatchers`; on Carbon it is `ScriptWatchers`. Reload by hand with `oxide.reload VersionNotes` or `c.reload VersionNotes`.
- **The plugin vanished from the list.** Look for a compile error in the console or log. A missing semicolon or brace is the usual cause.

## Security considerations

A changelog is public. Everything in it is readable by players, and by people who would like to exploit servers that have not updated yet.

The naive way to write a security fix is to describe the exploit exactly:

```text
## [1.3.1] - 2026-12-12

### Fixed
- Players could duplicate items by sending /claim twice within one tick,
  because the claimed flag was saved after the items were granted.
```

This is unsafe because it is a recipe. An attacker reads it on release day, targets every server still on `1.3.0` and knows exactly what to try. The safer version states that there is a fix and who should update, and keeps the technique for later:

```text
## [1.3.1] - 2026-12-12

### Security
- Fixes an issue in reward claiming. All 1.3.0 users should update.
  Details will be published after most servers have updated.
```

Keep the changelog free of secrets as well: no webhook addresses, no keys and no real player names or Steam IDs from a bug report. If you receive a private vulnerability report, handle it as described in [Support, issue tracking and community etiquette](Academy-L107-Support-issue-tracking-and-community-etiquette) and thank the reporter in the changelog only if they agree.

Version output in chat also leaks information. Showing the exact plugin version to every player tells attackers which known bugs apply. That is why the example gates the command behind a permission.

## Performance considerations

Version handling is cheap, but a few habits keep it that way.

- Store the changelog lines in a `static readonly` array, as the example does. Reading `CHANGELOG.md` from disk on every command would add file input and output on the server's main thread for no benefit.
- Do not build version text inside frequently called hooks such as damage or movement hooks. Constants are free; string building is not.
- A command that prints many lines to every player at once creates a burst of network messages. Keep the in-game list short (three entries) and put the full history in the file you ship.
- The version check runs once in `OnServerInitialized`. There is no timer to clean up. If you ever add a repeating check, store the timer and destroy it in `Unload`.

## Practice exercises

1. **Pick the bump.** For each change, name the bump: (a) you fix a typo in a chat message; (b) you add an optional config key `Cooldown seconds` with a default that keeps the old behaviour; (c) you rename the permission `versionnotes.use` to `versionnotes.view`.
2. **Fix the version string.** The attribute says `[Info("VersionNotes", "WildCat Studio", "v1.2")]`. Explain what is wrong with it for uMod and for Oxide, and write a correct version for a patch release after `1.2.0`.
3. **Write an entry.** Add a `1.2.1` entry to the changelog excerpt for a fix where the plugin printed the changes in the wrong order. Use the right heading and a date.
4. **Remove the duplicate.** Change the example so that `CurrentVersion` is the only place the number is written in code, while `[Info]` still carries it. Explain why you cannot fully remove the duplication, and what you would do instead to avoid mistakes.
5. **Rewrite a security note.** Rewrite this changelog line so it does not help an attacker: "Fixed: /give accepted negative amounts, which let players delete items from other inventories."

## Exercise solutions

<details>
<summary>Solution 1</summary>

(a) PATCH: nothing anyone depends on changes. (b) MINOR: an optional addition that keeps existing setups working. (c) MAJOR: owners who granted the old permission silently lose access, so it is an incompatible change. Write the migration step (re-grant the new permission) at the top of the changelog entry.

</details>


<details>
<summary>Solution 2</summary>

`v1.2` has a leading `v` and only two numbers. Oxide expects `major.minor.patch` and warns otherwise; uMod's style guide accepts `x.x` or `x.x.x` and does not mention a `v` prefix, so treat it as unsupported. A correct patch release after `1.2.0` is `"1.2.1"`. Update every place that repeats the number.

</details>


<details>
<summary>Solution 3</summary>

```text
## [1.2.1] - 2026-12-14

### Fixed
- /versionnotes listed releases oldest first. The newest release is now first.
```
The date must use `YYYY-MM-DD`, and the entry goes above `1.2.0`, below `Unreleased`.

</details>


<details>
<summary>Solution 4</summary>

You can reduce the repeats by using the one constant everywhere in code (chat output, log line), so only `[Info]` and the constant remain. You cannot read the version from the attribute using anything this course has confirmed, so two places remain. The safeguard is a habit: search the whole file for the old number before saving, and keep both on adjacent lines near the top. A review checklist item "versions match" does the same job.

</details>


<details>
<summary>Solution 5</summary>

Safer wording: "Security: Fixes an input-checking issue in /give. All users should update." Do not mention which argument, which values or what the effect on inventories was until most servers have had time to update. Validating command arguments is covered in the earlier lessons on commands and input.

</details>


## Knowledge check

**Question:** You rename a permission that owners have already granted to groups. Which version bump does Semantic Versioning suggest?

- PATCH
- MINOR
- MAJOR
- No bump is needed because permissions are not part of the code

<details>
<summary>Show the answer</summary>

**Answer:** MAJOR

Renaming a permission breaks existing setups, which is an incompatible change to the plugin's public surface, and SemVer reserves MAJOR for that.

</details>


**Question:** Which `[Info]` version is acceptable on uMod?

- `"2026-12-10"`
- `"1.0 Beta 1"`
- `"1.4.2"`
- `"latest"`

<details>
<summary>Show the answer</summary>

**Answer:** `"1.4.2"`

uMod's style guide requires `x.x` or `x.x.x` and rejects dates and beta labels.

</details>


**Question:** Why is `[Info("Name", "Author", 1.10)]` a poor choice?

- Attributes cannot take numbers
- The number 1.10 has the same value as 1.1, so releases cannot be told apart
- Oxide refuses to load any numeric version
- Carbon rejects the number overload

<details>
<summary>Show the answer</summary>

**Answer:** The number 1.10 has the same value as 1.1, so releases cannot be told apart

Both frameworks define a number overload, but a decimal literal drops the trailing zero, so write the version as text.

</details>


**Question:** Which changelog entry is safest for a duplication bug?

- "Fixed: sending /claim twice in one tick duplicated items."
- "Security: fixes an issue in reward claiming; all users should update."
- "Fixed: bug."
- No entry, to keep it secret

<details>
<summary>Show the answer</summary>

**Answer:** "Security: fixes an issue in reward claiming; all users should update."

A short notice tells owners to update without handing attackers the exact technique, and an empty or missing entry leaves owners unaware.

</details>


## Further reading

- [Semantic Versioning 2.0.0](https://semver.org/): the official definition of MAJOR, MINOR and PATCH and of pre-release and build suffixes.
- [Keep a Changelog 1.1.0](https://keepachangelog.com/en/1.1.0/): the changelog layout and the six standard headings used in this lesson.
- [uMod style guide](https://umod.org/documentation/api/style-guide): the exact rules for the `[Info]` version on uMod.
- [Oxide plugin guidelines](https://docs.oxidemod.com/guides/developers/plugin-guidelines): Oxide's request for semantic versioning and a `CHANGELOG.md`.
- [Oxide.Rust releases](https://github.com/OxideMod/Oxide.Rust/releases): a real example of short, dated release notes tied to Rust updates.


---

← [L095 Backups, rollback and safe updates](Academy-L095-Backups-rollback-and-safe-updates) | [L097 Licensing and intellectual property](Academy-L097-Licensing-and-intellectual-property) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
