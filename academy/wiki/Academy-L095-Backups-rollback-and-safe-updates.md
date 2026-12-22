[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L095 Backups, rollback and safe updates

| | |
| --- | --- |
| Module | 11 · Security and troubleshooting |
| Level | Intermediate |
| Time | About 40 minutes |
| Framework | General |

**What you will learn**

- List what must be copied before updating Oxide, Carbon, a plugin or the game
- Follow a staged rollout from a development server to the live server
- Carry out a rollback and explain what it cannot restore
- Compare two versions of a configuration file and spot new or removed settings
- Describe what the Rust Server Installer documentation says about backups, updates and rollback

**Before you start**

- [L025 Plugin directories and deployment](Academy-L025-Plugin-directories-and-deployment)
- [L058 Malformed configuration recovery](Academy-L058-Malformed-configuration-recovery)
- [L061 Configuration and data migrations](Academy-L061-Configuration-and-data-migrations)


## In plain English

An **update** replaces working files with newer ones. On a Rust server, four things get updated: the game itself (Rust updates about once a month, and a monthly **forced wipe** resets the map), the modding framework (Oxide or Carbon), each plugin, and each plugin's settings. Any of them can fail. A new Rust version can change a hook so that a plugin no longer compiles. A new plugin version can change its configuration format. A framework update can change how commands are named.

A **backup** is a copy you can use to put things back. A **rollback** is the act of going back to the previous state. A **staged rollout** is trying the update on a separate **development server** first and moving it to the live server only after it has behaved. This lesson puts the three together:

1. Before you change anything, copy everything that matters and prove the copy is readable.
2. Change a copy of the server, not the live one.
3. Keep a written route back.

A backup you have never restored is a hope, not a backup. The Rust Server Installer's own documentation says the same: "the copy command returned zero" is not a restore test.

This lesson also says what the installer's documentation states about backups and updates. It describes only what those pages say. It does not add installer commands that are not documented.

## Compatibility and framework notes

This lesson applies to Oxide and Carbon. They cannot be installed on the same server, and they keep their files in different folders:

| What | Oxide | Carbon |
| --- | --- | --- |
| Plugins | `oxide/plugins` | `carbon/plugins` |
| Plugin settings | `oxide/config` | `carbon/configs` |
| Plugin data | `oxide/data` | `carbon/data` |
| Messages | `oxide/lang` | `carbon/lang` (inferred from Carbon's source) |
| Logs | `oxide/logs` | `carbon/logs` (inferred) |
| Permission data | `oxide.users` and `oxide.groups` files (protobuf) | may be stored in a SQLite file `carbon.perms.db` under `carbon/servers/<identity>/`, depending on the permission setting |

- **Carbon updates itself.** Carbon's configuration has a `SelfUpdating` section with `Enabled` and `HookUpdates`. The Carbon documentation says Carbon can update itself and fetch hook updates on boot, which means hook behaviour can change between server starts without any change on your side. Decide on purpose whether you want that on a live server. The installer's documentation notes that, on Windows, Carbon's own updater is left switched on and a server start can replace Carbon's files with downloads that no checksum has checked.
- **Carbon tools differ.** Carbon has its own commands (`c.version`, `c.reload`, `c.plugins`). Permission data may be in SQLite, so a backup tool that only copies Oxide's protobuf files will miss it. The Carbon documentation also mentions `plugins/backups` inside the Carbon folder; what Carbon puts there is not described in the sources the Academy read, so do not treat it as your backup.
- **Release channels.** Carbon publishes a production build, an edge build and builds for Rust's beta branches that its own notes call unstable. Oxide publishes its releases on GitHub, with notes such as a patch for a named Rust hotfix. Several Oxide releases appeared within about a week in December 2026, so check often.
- On 2026-12-03 Facepunch announced a server branch built on a newer .NET with a Carbon build named "Ferrite" and no Oxide build. Treat this as news to read, not as something this lesson teaches.

> **Unverified:** The sources the Academy read do not give the folder layout of an Ubuntu installation made by the installer. The Windows documentation names `game\oxide` and `game\carbon`. For Ubuntu, use the paths in your own platform guide, and substitute them for `<server folder>` below. Which files Carbon stores where was read from its source and documentation and was not checked on a running server.

## Step by step

All commands here are examples. Use a development server for your first run, and replace `<server folder>` with the real folder of that server. Everything below is source-reviewed only.

1. **Pick a quiet time and tell players.** Ask everyone to leave. The installer's operations guide says to disconnect players and use the manager's stop procedure before maintenance.
2. **Stop the server cleanly and confirm the save.** On Ubuntu, run `sudo rustctl stop` first. According to the installer's documentation, a reboot or `systemctl stop` can end the game without a save if none is confirmed within 150 seconds, while a manual `rustctl stop` with no confirmed save leaves the server running. On Windows the documentation says to run `server.save` and then `quit` in the game console. If you are not sure the save finished, do not continue.
3. **Take the installer's backup.** The installer's documentation lists these commands: on Windows `backup` (from the menu or its `.bat` file), on Ubuntu `sudo rustctl backup`. Note the snapshot name it prints. Then check it: Windows `verify`, Ubuntu `sudo rustctl verify ID` (stop first on Ubuntu), replacing `ID` with the snapshot name. The installer's handbook warns that backups contain a private password, the role list and player data, so keep them private.
4. **Copy the plugin folders yourself.** The installer's documentation says that, in the superseded version 2.0.0-rc.1, plugin folders are not included in its backups and tells you to copy `oxide` or `carbon` by hand, and 2.0.0 includes plugin files in backups. Check your version's notes, and copy by hand if you are unsure. Windows (PowerShell):

```powershell
$stamp = Get-Date -Format "yyyy-MM-dd_HHmm"
$dest = "D:\RustBackups\plugins-$stamp"
New-Item -ItemType Directory -Path $dest | Out-Null
Copy-Item -Recurse "<server folder>\game\oxide" "$dest\oxide"
```

For Carbon, copy `<server folder>\game\carbon` instead. Ubuntu (bash):

```bash
stamp=$(date +%Y-%m-%d_%H%M)
dest="/srv/rust-backups/plugins-$stamp"
mkdir -p "$dest"
cp -a "<server folder>/oxide" "$dest/oxide"
```

Use `carbon` for a Carbon server. Put the destination on a different disk from the server whenever you can.

5. **Record what is installed.** In the server console run `oxide.version` (Carbon: `c.version`). Write down the Rust build, the framework version and each plugin's version from its `[Info(...)]` line. Put them in a text file next to the backup.
6. **Prove the copy.** Make a list of hashes for the copied files and keep it with the backup. A hash is a short fingerprint of a file's contents; the installer's documentation notes that a hash checks consistency, not who made the backup. Windows:

```powershell
Get-ChildItem -Recurse -File "$dest" | Get-FileHash -Algorithm SHA256 | Export-Csv "$dest\hashes.csv" -NoTypeInformation
```

Ubuntu:

```bash
(cd "$dest" && find . -type f -exec sha256sum {} +) > "$dest/hashes.txt"
```

7. **Update the development server first.** Use a separate server (the installer's platform notes say two servers can run on one computer) or a copy of the backup restored somewhere else. Put the new plugin file or framework build there. Do not touch the live server yet.
8. **Read the console.** Look for compiler errors, "Missing plugin name prefix" or other warnings, hook-time warnings, and any "failed to load" lines.
9. **Test with a written plan.** Write a short checklist and follow it: every command, every permission, one reload, one restart. (A later lesson, [Manual test plans and bug reports](Academy-L106-Manual-test-plans-and-bug-reports), teaches this properly.)
10. **Compare the configuration** (see "Comparing configuration versions" after step 13), and read the changelog.
11. **Let the development server run for a while** with a few testers, ideally past one full restart and one scheduled save.
12. **Apply to the live server.** Repeat steps 1 to 6 first, because the live server may have changed since the last backup. Then apply the update and restart.
13. **Watch.** Read the console for the first ten minutes, then check again after an hour.

### Comparing configuration versions

Whenever a plugin updates, compare its new default configuration with your live file, setting by setting. To get the new default file, move your live file aside on the development server, start the new plugin so that it writes a fresh one, then compare the two.

Windows (PowerShell):

```powershell
Compare-Object (Get-Content .\old\MyPlugin.json) (Get-Content .\new\MyPlugin.json)
```

Ubuntu (bash):

```bash
diff -u old/MyPlugin.json new/MyPlugin.json
```

Read the result for four kinds of difference: a **new key** (add it to your live file with a sensible value), a **removed key** (the plugin no longer uses it), a **changed default** (decide whether to follow it or keep your value), and a **renamed key** (look for a key that disappeared and another that appeared in the same area). Never replace your live file with the new default without merging. Check the result is valid JSON before you start the plugin; JSON allows no trailing commas and no comments.

## Complete example

Backups are done with the installer and with the copy commands above. A plugin can still help in one specific way: it can notice that an update happened and tell the owner to back up and compare. `UpdateGuard` remembers the plugin version and the configuration version it saw on its previous load, snapshots the known settings before it migrates an old configuration, adds new settings without overwriting the owner's choices, and warns when a rollback loads a configuration written by a newer version.

**UpdateGuard.cs** (complete file)

```csharp
using System;
using System.Collections.Generic;
using Oxide.Core;

namespace Oxide.Plugins
{
    [Info("UpdateGuard", "WildCat Studio", "2.0.0")]
    [Description("Teaching example: notices updates and rollbacks and migrates configuration without overwriting choices")]
    public class UpdateGuard : RustPlugin
    {
        private const string PluginVersion = "2.0.0";        // keep in step with the Info attribute
        private const int CurrentConfigVersion = 2;
        private const string StateName = "UpdateGuard/state";
        private const string AdminPermission = "updateguard.admin";

        private class State
        {
            public string LastVersion = string.Empty;
            public int LastConfigVersion;
            public Dictionary<string, string> ConfigSnapshot = new Dictionary<string, string>();
        }

        private State state = new State();

        private Dictionary<string, object> GetDefaults()
        {
            Dictionary<string, object> defaults = new Dictionary<string, object>();
            defaults["ConfigVersion"] = CurrentConfigVersion;
            defaults["WelcomeMessage"] = "Welcome to the server.";
            defaults["MaxHomes"] = 3;                        // new in configuration version 2
            return defaults;
        }

        protected override void LoadDefaultConfig()
        {
            foreach (KeyValuePair<string, object> pair in GetDefaults())
            {
                Config[pair.Key] = pair.Value;
            }
        }

        private void Init()
        {
            permission.RegisterPermission(AdminPermission, this);
        }

        private void Loaded()
        {
            LoadState();

            if (state.LastVersion.Length == 0)
            {
                Puts($"First load of version {PluginVersion}.");
            }
            else if (state.LastVersion != PluginVersion)
            {
                PrintWarning($"Plugin version changed from {state.LastVersion} to {PluginVersion}. Make sure you have a backup of the config and data folders, then compare the configuration with your backup.");
            }

            int fileVersion = ReadConfigVersion();
            if (fileVersion > CurrentConfigVersion)
            {
                PrintWarning($"The configuration file has version {fileVersion}, but this plugin expects {CurrentConfigVersion}. A newer version wrote it, so this may be a rollback. New settings can be ignored and some may be lost if the plugin saves the file.");
            }
            else if (fileVersion < CurrentConfigVersion)
            {
                TakeSnapshot();
                Migrate(fileVersion);
            }

            state.LastVersion = PluginVersion;
            state.LastConfigVersion = fileVersion > CurrentConfigVersion ? fileVersion : CurrentConfigVersion;
            SaveState();
        }

        private int ReadConfigVersion()
        {
            object raw = Config["ConfigVersion"];
            if (raw == null)
            {
                return 0;                                     // a very old file with no version key
            }
            try
            {
                return Convert.ToInt32(raw);
            }
            catch (Exception)
            {
                PrintWarning("ConfigVersion is not a whole number. Treating the file as version 0.");
                return 0;
            }
        }

        // Saves the owner's current values for the known keys before anything is changed.
        private void TakeSnapshot()
        {
            state.ConfigSnapshot.Clear();
            foreach (KeyValuePair<string, object> pair in GetDefaults())
            {
                object current = Config[pair.Key];
                if (current != null)
                {
                    state.ConfigSnapshot[pair.Key] = current.ToString();
                }
            }
            Puts("Saved a snapshot of the known settings before migrating the configuration.");
        }

        // Adds only the settings that are missing. Existing values are never overwritten.
        private void Migrate(int fromVersion)
        {
            int added = 0;
            foreach (KeyValuePair<string, object> pair in GetDefaults())
            {
                if (pair.Key == "ConfigVersion")
                {
                    continue;
                }
                if (Config[pair.Key] == null)
                {
                    Config[pair.Key] = pair.Value;
                    added++;
                }
            }
            Config["ConfigVersion"] = CurrentConfigVersion;
            SaveConfig();
            PrintWarning($"Migrated the configuration from version {fromVersion} to {CurrentConfigVersion}. Added {added} new setting(s). Review the file.");
        }

        private void LoadState()
        {
            try
            {
                state = Interface.Oxide.DataFileSystem.ReadObject<State>(StateName);
                if (state == null)
                {
                    state = new State();
                }
                if (state.LastVersion == null)
                {
                    state.LastVersion = string.Empty;
                }
                if (state.ConfigSnapshot == null)
                {
                    state.ConfigSnapshot = new Dictionary<string, string>();
                }
            }
            catch (Exception ex)
            {
                state = new State();
                PrintWarning($"Could not read the state file ({ex.GetType().Name}). Starting fresh.");
            }
        }

        private void SaveState()
        {
            Interface.Oxide.DataFileSystem.WriteObject(StateName, state);
        }

        private void Unload()
        {
            SaveState();
        }

        [ChatCommand("guardstatus")]
        private void CmdStatus(BasePlayer player, string command, string[] args)
        {
            if (player == null)
            {
                return;
            }
            if (!permission.UserHasPermission(player.UserIDString, AdminPermission))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }
            player.ChatMessage($"UpdateGuard {PluginVersion}, configuration version {state.LastConfigVersion}, snapshot keys saved: {state.ConfigSnapshot.Count}.");
        }
    }
}
```

## How the code works

**Constants.** `PluginVersion` and `CurrentConfigVersion` are two different numbers. The plugin version says which code is installed. The configuration version says which layout of settings the file follows. The configuration version changes only when the layout changes, such as when a setting is added in version 2.

**`GetDefaults()`.** One method owns the list of settings and their default values. `LoadDefaultConfig` writes them to a new file, and `Migrate` uses the same list to fill in missing ones. A single source for defaults prevents two lists from drifting apart.

**`Loaded()`.** Reads the state saved by the previous load. It prints a warning if the plugin version has changed since then, which is your cue to check the backup. It then reads the file's configuration version and acts on three cases: the file is newer than the plugin (a rollback), the file is older (an upgrade), or both match (nothing to do).

**`TakeSnapshot()`.** Before changing anything, copies the current text of each known setting into the state file. If a migration goes wrong, the owner can read the old values there. It saves only the settings the plugin knows about. Unknown settings are not copied, which is why a full file backup is still needed.

**`Migrate()`.** Adds a setting only when it is absent, so an owner who already edited a value keeps their choice. Then it writes the new configuration version and saves the file with `SaveConfig()`.

**Rollback warning.** When the file's configuration version is higher than the code expects, the plugin warns instead of rewriting the file. It says "may": a plugin that reads its settings into a fixed class and writes them back can drop settings it does not know. The plugin shown here edits the dynamic `Config` object and leaves unknown keys in the file, but you cannot assume other plugins behave that way.

**Commands.** `/guardstatus` is guarded by a permission, as in [Secure commands and permissions](Academy-L092-Secure-commands-and-permissions).

## Expected behavior

If the plugin loads you should see:

- **First load:** a line "First load of version 2.0.0", a new configuration file with three keys, and a state file at `oxide/data/UpdateGuard/state.json` (Carbon: `carbon/data/UpdateGuard/state.json`).
- **Later loads:** no warnings.
- **After a plugin version change:** a warning telling you to back up and compare.
- **An older configuration file** (for example one without `MaxHomes`, with `ConfigVersion` set to 1): a snapshot line, then a migration warning that says one setting was added. Your other values should be untouched.
- **A file with `ConfigVersion` set to 3:** a warning that mentions a possible rollback, and no rewrite of the file.
- `/guardstatus` showing the versions to a player with `updateguard.admin`.

## Common mistakes

- **Backing up while the server runs.** Files copied during a save can be inconsistent. Stop first, or use a game-compatible save procedure.
- **Backing up only the world.** The plugin folders and permission data are part of the server. The superseded rc.1 backups do not include plugin folders, so copy them yourself. Check that your version includes them.
- **Keeping the backup on the same disk.** A failing disk takes both.
- **Never testing a restore.** Restore a copy to a spare location and start a development server from it.
- **Updating everything at once.** When something breaks, you cannot tell which update caused it. Change one thing, test, change the next.
- **Overwriting a configuration file.** A fresh copy of the new default file replaces the owner's choices. Merge instead.
- **Forgetting Carbon's self-update.** A live Carbon server can change between restarts without your action.
- **Rolling back the framework but not the data.** A plugin that already migrated its data may not understand the old layout.
- **No record of versions.** Without the list from step 5 you cannot reproduce or undo a state.

## Troubleshooting

| Symptom | Likely cause and fix |
| --- | --- |
| A plugin fails to compile after a Rust update | The game changed a member or hook the plugin uses. Check for a newer plugin version, or for an Oxide or Carbon build for that Rust version. |
| Plugin loads, then does nothing | A hook changed. Compare the hook in the Oxide hook list with the plugin source. See [Hook debugging and plugin conflicts](Academy-L091-Hook-debugging-and-plugin-conflicts). |
| "Failed to load config" at start | The JSON file is damaged. Restore the config from your backup, or fix the syntax. See [Malformed configuration recovery](Academy-L058-Malformed-configuration-recovery). |
| Restore finished but admin rights are missing | Permission data was not part of the copy. On Oxide it is in `oxide.users` and `oxide.groups` data files, on Carbon it may be in a SQLite file. Recheck permissions before launch, as the installer's restore notes say. |
| Server will not start after a rollback | The saves are for a different game version. The installer's documentation warns that a protocol change can make existing saves unusable. Keep the backup and read the guided recovery text before trying again. |
| Backup folder is huge | Set retention. The installer documents a retention setting for the number of copies it keeps, and says every copy is kept unless retention is switched on. |

## Security considerations

**Backups are as sensitive as the server.** The installer's handbook says backups and exports contain a private password, the role list and player data. Plugin configuration in a backup holds webhook addresses and keys (see [Credentials and player privacy](Academy-L093-Credentials-and-player-privacy)). Do not upload backups to a shared folder or a chat, and give the backup folder the same access limits as the server folder.

**An unverified backup can be tampered with.** The installer's documentation says a hash verifies consistency, not who created a backup. Keep the hash list in a different place from the backup, and restore only copies you made yourself or can trace.

**Updating from an untrusted source.** A plugin update is code that runs with the server's rights. Naive: copy the newest file from a chat link straight into the live plugin folder. Safe: download from the official page, read the changelog, compare the new source with the old one (`diff`) and look at what changed, especially new web requests, file writes and anything that sends data out, and try it on the development server first. The installer's own guidance is that package checksums and signatures that fail should stop you: "Never turn verification off." Apply the same attitude to plugin files.

**A rollback can reopen a fixed hole.** If you roll back because an update misbehaved, you also go back to the older code. If the update fixed a security problem, roll back for as short a time as possible and read the changelog first.

**Do not leave staging servers open.** A development server with the same permissions and a copy of the live data is a copy of your players' data. Keep it private, and delete it when finished.

**Permissions after a restore.** Restoring a server also restores its administrator list and permission data from that moment. Someone you removed since then may be back. Recheck both before players join.

## Performance considerations

Backups read many files and write many files. Run them when no one is playing. Copying a large map file on the same disk as the running server slows the game and risks an inconsistent copy, which is why a stopped server is the safe case. The installer's scheduled backup runs at 04:00 and skips a running server according to its documentation, so check that the backups are being made.

Staged testing costs memory and processor time, because the second server runs a second copy of Rust. A computer that is already busy may not be able to host both, so stop the development server when you are not using it. Disk space matters too. Keep room for the previous version, the safety snapshot and the new version together, as the installer's guidance says.

An update that adds hooks or timers changes your server's speed. Compare the console's hook-time warnings before and after, as in [Performance and memory management](Academy-L094-Performance-and-memory-management).

## Practice exercises

1. Easy: write a list of every folder you would copy before updating Carbon on your server, and the folder you would copy it to.
2. Easy: explain in two sentences why a backup stored on the same disk as the server is not enough.
3. Medium: write the steps for a rollback of one plugin from version 1.4 to version 1.3 on a live server, including what to do about its data file.
4. Medium: change `UpdateGuard` so that `CurrentConfigVersion` becomes 3 and a new setting `AnnounceMinutes` (default 15) is added. Show only the changed lines.
5. Hard: write a one-page update runbook for your server with sections for before, during, after and rollback, and name one check that proves each section is complete.

## Exercise solutions

<details>
<summary>Solution 1</summary>

For Carbon: `carbon/plugins`, `carbon/configs`, `carbon/data`, `carbon/lang` (the last name is inferred), the permission data (including a SQLite file such as `carbon.perms.db` if you use SQL permissions), and the Carbon configuration `carbon/config.json`. Also keep the installer's backup of the server identity. Copy to a different disk, in a dated folder, with a hash list and a text file of versions.

</details>


<details>
<summary>Solution 2</summary>

If the disk fails, is encrypted by malware, or the folder is deleted by mistake, the server and the backup are lost together. A backup protects against loss only when it survives the same event, so at least one copy must live on separate storage.

</details>


<details>
<summary>Solution 3</summary>

Stop the server cleanly. Back up the plugin file, its config and its data. Replace the plugin file with the 1.3 file. Decide about the data: if version 1.4 changed the data layout, restore the data file from before the 1.4 update, and accept that changes made since then are lost, or convert them by hand. Start the server and watch the console. Test the plugin's commands. Write down what happened and what was lost. If the 1.4 update had a security fix, plan to move forward again as soon as a fixed 1.5 appears.

</details>


<details>
<summary>Solution 4</summary>

Change `private const int CurrentConfigVersion = 2;` to `3`. Add `defaults["AnnounceMinutes"] = 15;` in `GetDefaults()` after the `MaxHomes` line. Nothing else is needed: `Migrate()` adds any default key that is missing, writes `ConfigVersion = 3`, and keeps the owner's existing values. Also raise `PluginVersion` and the `Info` version, for example to 2.1.0.

</details>


<details>
<summary>Solution 5</summary>

A good runbook has: Before (announce, stop and save, installer backup plus verify, manual plugin copy, version list); During (update the development server first, apply to live, restart); After (console clean of errors, commands tested, players can join, one hour of watching); Rollback (stop, restore plugin folders and data, restore the game version with the installer's rollback if the game changed, confirm admin rights). Checks: the verify result, a successful restore on the spare server, the zero-error console, and the first successful join.

</details>


## Knowledge check

**Question:** Which backup is least trustworthy?

- A copy on a separate disk with a hash list
- A copy made while the server was saving, stored on the same disk, and never restored
- A copy restored once to a spare server
- A copy with its versions written beside it

<details>
<summary>Show the answer</summary>

**Answer:** A copy made while the server was saving, stored on the same disk, and never restored

A copy made during a save can be inconsistent, one on the same disk can be lost together with the server, and a copy that was never restored has not been proven usable.

</details>


**Question:** What is the point of a staged rollout?

- To make updates slower
- To find failures on a development server before players see them
- To avoid reading the changelog
- To replace backups

<details>
<summary>Show the answer</summary>

**Answer:** To find failures on a development server before players see them

A failure on a copy costs nothing, and the same failure on the live server costs players their game and possibly their data.

</details>


**Question:** You compare two versions of a configuration file and find a key that is in the new file only. What should you do?

- Delete it
- Replace your whole file with the new one
- Add it to your live file with a suitable value, keeping your existing choices

<details>
<summary>Show the answer</summary>

**Answer:** Add it to your live file with a suitable value, keeping your existing choices

A new key usually means a new feature, and merging keeps the settings you chose on purpose.

</details>


**Question:** Which statement about Carbon is supported by the Carbon documentation?

- Carbon never changes between server starts
- Carbon can update itself and fetch hook updates when it starts, so behaviour can change without your action
- Carbon and Oxide may be installed together
- Carbon backups are automatic

<details>
<summary>Show the answer</summary>

**Answer:** Carbon can update itself and fetch hook updates when it starts, so behaviour can change without your action

Carbon has a self-updating setting, and its documentation says hook updates can arrive remotely at boot.

</details>


## Further reading

- [Carbon: automatic updates](https://carbonmod.gg/owners/auto-updates): what self-updating and hook updates mean for an owner.
- [Carbon configuration page](https://github.com/CarbonCommunity/Carbon.Documentation/blob/main/docs/owners/configuring-carbon.md): the `SelfUpdating` and `Watchers` settings and other keys.
- [Carbon Oxide porting guide](https://carbonmod.gg/owners/oxide-porting): folder and command differences between Oxide and Carbon.
- [Oxide data files for owners](https://docs.oxidemod.com/guides/owners/data-files): where `oxide/data` and `oxide/config` live.
- [Oxide.Rust releases](https://github.com/OxideMod/Oxide.Rust/releases): release notes for Oxide builds, including patches for Rust hotfixes.
- [Carbon releases](https://github.com/CarbonCommunity/Carbon/releases): the production, edge and beta build channels.


---

← [L094 Performance and memory management](Academy-L094-Performance-and-memory-management) | [L096 Semantic versioning and changelogs](Academy-L096-Semantic-versioning-and-changelogs) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
