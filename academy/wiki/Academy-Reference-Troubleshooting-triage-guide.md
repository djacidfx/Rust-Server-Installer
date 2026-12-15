[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# Troubleshooting triage guide


**Applies to:** Oxide and Carbon. Commands and folders are verified from the owner docs and source where marked; the step order is Academy guidance (inferred). Source-reviewed only, not run on a server. Third-party reports are labelled as such.

How to use this page: pick the symptom and answer each question in order. Each line after a question tells you what to do for "yes" or "no": either act and stop, or continue to the next question. Each chart ends with a pointer to the lookup pages: [Compiler errors](Academy-Reference-Compiler-errors-quick-reference), [Runtime errors](Academy-Reference-Runtime-errors-and-log-situations) and the [hook reference](Academy-Reference-Hooks).

## Commands you will use

| Purpose | Oxide | Carbon | Confidence |
| --- | --- | --- | --- |
| Show framework version | `oxide.version` | `c.version` | verified |
| Reload one plugin | `oxide.reload PluginName` | `c.reload PluginName` | verified |
| Load or unload | `oxide.load`, `oxide.unload` | `c.load`, `c.unload` | verified |
| List loaded plugins | not in the Oxide docs read (a third-party source mentions `oxide.plugins`) | `c.plugins` | Carbon verified; Oxide unverified |
| Grant or revoke | `oxide.grant`, `oxide.revoke` | `c.grant`, `c.revoke` | verified |
| Inspect permissions | `oxide.show perms`, `oxide.show perm <permission>`, `oxide.show user <name>`, `oxide.show group <name>` | `c.show` (prints its syntax when run with no arguments) | verified |
| Plugin details and commands | not recorded | `c.plugininfo`, `c.plugincmds` (names only; output not read) | Carbon verified (names) |

Oxide and Carbon commands differ by prefix (`oxide.` or `o.` versus `c.`). Oxide and Carbon cannot be installed on the same server. Command and permission names are case-insensitive on Oxide.

## 1. Plugin does not load

```text
Is a framework installed and running?   (oxide.version / c.version prints a version)
  no  -> Install it or fix the install. Oxide: owner install guide. Carbon: getting started.
  yes -> continue

Is the file in the right folder, and does it end in .cs?
  Oxide:  oxide/plugins   (umod/plugins on some installations)
  Carbon: carbon/plugins
  no  -> Move it. Dropping the file in compiles and loads it; replacing it reloads it.
  yes -> continue

Does the log show "Loading plugin" for it? (Oxide: [Oxide] Loading plugin "Name" v1.0.0)
  yes -> It loaded. If it "does nothing", go to chart 2.
  no  -> continue

Is there a compile error or loader message naming the file?
  yes -> Read the FIRST error. Look it up in Compiler errors.
         Loader rules to check: file name equals class name; class declaration on one line;
         no constructor; [Info(...)] present; namespace Oxide.Plugins (never uMod.Plugins).
  no  -> continue

Does the plugin have "// Requires: Other" and is Other installed and loaded?
  no  -> Install Other, or remove the comment.

Did the problem start after a Rust or framework update?
  yes -> Go to chart 7.
  no  -> Undo your most recent edit, reload (oxide.reload / c.reload) and read the compiler log
         (Oxide: oxide/logs) for the full message.
```

Notes:

- Oxide's lifecycle page says an exception in `Init` or `Loaded` rolls back the compile and logs an error; check start-up code ([lifecycle](Academy-L037-Plugin-and-server-lifecycle)).
- Oxide's file watcher reloads on change; Carbon's `Watchers.ScriptWatchers` (default true) does the same. If it is off, reload by command.
- Carbon: if only your IDE complains, the IDE is missing the game or Carbon assemblies; see the Carbon notes in [Compiler errors](Academy-Reference-Compiler-errors-quick-reference).

## 2. Plugin loads but does not respond

```text
Which kind of trigger is it?
  chat command  -> typed with the chat prefix (default "/")?
  console command -> typed in the F1 console or server console, without a slash?
  hook (event)  -> something that should happen automatically?

Command branch:
  Is the attribute right for where you typed it?
    [ChatCommand("x")]    chat only, handler (BasePlayer player, string command, string[] args)
    [ConsoleCommand("x")] F1 or server console and RCON, handler (ConsoleSystem.Arg arg)
    wrong place or wrong parameter list -> fix it; the compiler may not complain
  Does another plugin use the same command name?
    yes -> rename yours, or unload the other to test (see designing commands)
  Does the handler return early?  (permission check, argument check, null player)
    yes -> add a log line at the top of the handler to prove it runs
  Reply missing only for the server console (player is null)?
    Carbon [Command] passes a null player from the server console. Check for null.

Hook branch:
  Does the hook exist under that exact name and signature?  (look it up in the hook reference)
    no  -> fix the name. Some names people guess do not exist, for example OnPlayerWounded
           (the real name is OnPlayerWound).
  Does a hook method run only when name AND parameters match?  yes. A mismatch = silent.
  Did another plugin return a non-null value first?
    yes -> check for a conflict warning in the log; see hook return values.
  Is it an internal hook (name starts with I, such as IOnServerShutdown)?
    yes -> not meant for plugins; use the public counterpart.
  On Carbon: hooks are applied only when a plugin implements them and hook sets can update at boot.
    -> confirm the hook exists in Carbon's own hook reference.
```

Lookup: [Hook debugging and conflicts](Academy-L091-Hook-debugging-and-plugin-conflicts), [Hook return values](Academy-L044-Hook-return-values-and-plugin-conflicts), [Designing commands](Academy-L105-Designing-commands-names-help-text-and-conflicts), [Console commands and contexts](Academy-L049-Console-commands-and-command-contexts). The Facepunch wiki hook page confirms a hook runs only if the method name and parameters match.

## 3. Permission denied

```text
Was the permission registered by the plugin?  (permission.RegisterPermission in Init)
  no  -> Add it. Oxide expects the lower-case plugin name, a dot, then the action, e.g. helloworld.use.

Does the name in the check match the registered name exactly (ignoring case)?
  no  -> Fix the typo. Oxide permission names are case-insensitive; Carbon lowercases them.

Has it been granted to this player or one of their groups?
  Check:  oxide.show perm helloworld.use      (who holds it)
          oxide.show user <name>              (what a user holds)
          oxide.show group default            (what a group holds)
  no  -> Grant it:
          oxide.grant user <name or id> helloworld.use
          oxide.grant group <group> helloworld.use
          Carbon: c.grant user|group <name> <permission>
  Wildcards: * for everything, plugin.* for one plugin's permissions.

Granted but still denied?
  - The check must use player.UserIDString, not the display name.
  - Oxide saves permission data on server shutdown and stores it as protobuf (oxide.users, oxide.groups);
    editing the files by hand is not supported. Use the commands.
  - Carbon may keep permissions in SQLite (carbon.perms.db) or protobuf; tools that read
    oxide.users.data will not see Carbon data. c.migrate_perms_sql / c.migrate_perms_proto switch storage.
  - Carbon GrantUserPermission returns false unless the permission is registered for that owner.
  - The server console (id server_console) always passes UserHasPermission on Oxide.
  - A Carbon [AuthLevel] or [Group] attribute may deny even when the permission is granted (inferred).
  - Do not assume admin status gives a plugin permission; check with oxide.show. (Carbon's config has
    auto-grant flags for default groups; what they grant was not read.)
```

Lookup: [Permission registration](Academy-L045-Permission-registration), [Secure commands and permissions](Academy-L092-Secure-commands-and-permissions). "Missing plugin name prefix" is a warning only; the permission is still registered.

## 4. Config reset or ignored

```text
Did the plugin regenerate defaults?
  Oxide creates the file when it is missing (LoadDefaultConfig then SaveConfig).
  -> Was the file deleted, renamed, or in the wrong folder?
       Oxide: oxide/config/<PluginName>.json      Carbon: carbon/configs/<PluginName>.json
       Migrating from Oxide? config became configs.
  -> Did the class name change? The file is named after the plugin.

Is the JSON valid?   (no comments, no trailing commas, double quotes)
  no  -> Oxide reports a failed config load. Fix it, or delete it to regenerate, then reload.

Did your edit do nothing?
  -> Reload: oxide.reload PluginName / c.reload PluginName (Carbon also has a c.reloadconfig
     command; what it reloads was not read, so confirm before relying on it).
  -> Is the plugin writing the config back from memory on Unload or on save, overwriting your edit?
     Stop it, edit, start it.
  -> Did you rename a [JsonProperty] key? The old key no longer matches and the default is used.

Do lists keep growing?
  -> Set ObjectCreationHandling.Replace for list defaults.

Data (not config) lost?
  -> Data lives under oxide/data or carbon/data. A wipe does not remove it by itself.
     Check the plugin's own wipe handling. A malformed data file throws on ReadObject (Oxide).
```

Lookup: [Default configuration](Academy-L055-Default-configuration-generation), [Reading and saving settings](Academy-L056-Reading-and-saving-settings), [Migrations](Academy-L061-Configuration-and-data-migrations), [Wipes and data lifetime](Academy-L104-Wipes-and-data-lifetime), and the malformed JSON table in [Runtime errors](Academy-Reference-Runtime-errors-and-log-situations).

## 5. UI stuck on screen

```text
Is the panel from this plugin still loaded?
  oxide.unload / c.unload PluginName.   If the panel stays, the plugin never destroyed it.

Does Unload destroy every panel for every player?
  no  -> Loop over connected players and call CuiHelper.DestroyUi(player, "PanelName") for each element name.
         (Whether child elements go with the parent is client behaviour; this was not confirmed.
          Destroy the names you created.)

Is the close button wired?
  CuiButtonComponent.Close names an element to close on press. Check it matches the element name.
  The Command string runs as a console command: confirm the [ConsoleCommand] handler exists.

Is the cursor stuck?
  A panel with a cursor component keeps the mouse active. Destroy the panel that holds it.

Did AddUi return false?  (player or net connection null)
  -> The player left. Check IsConnected first.

Does the player need a reload?
  -> Ask them to reconnect only as a last step.

Does a button do nothing for some players?
  -> The handler must re-check permissions and arguments (Academy rule, inferred): a client can send the
     same console command without seeing the button.
```

Lookup: [CUI fundamentals](Academy-L073-Rust-CUI-fundamentals), [First interface panel](Academy-L074-First-interface-panel), [Buttons and callbacks](Academy-L076-Buttons-and-callbacks). Parent names: Oxide docs list `Overlay` as the top layer; Carbon's `CUI.ClientPanels` lists more layers.

## 6. Server lag

```text
Does lag appear only when a specific plugin is loaded?
  Unload it (oxide.unload / c.unload) and compare. Binary-search with several plugins.

Does the log show "Calling 'hook' on 'Name vX' took Nms"?  (Oxide)
  yes -> That plugin's hook is slow. Hooks run on the main thread.

Common causes in plugin code:
  - Work inside frequently called hooks (OnFrame sets a per-frame flag; no cost advice in the docs read).
  - Searching all objects (the uMod approval guide warns against FindObjectsOfType).
  - Heavy LINQ or allocation in loops; build collections once, cache results.
  - File I/O on every event; save on OnServerSave or Unload, or batch (convention, not confirmed in docs).
  - Timers that never stop: timer.Every runs until destroyed or unload.
  - Web requests from a hot path; Oxide runs the callback on the main thread.
  - A very large single data file; use partitioned files or a database.

Carbon: use the built-in profiler to see which plugin is expensive.

Is the lag the same without any plugins?
  -> Not a plugin problem. See Facepunch's server pages for hardware (about 12 GB RAM and 15 GB disk for a standard server per the wiki).
```

Lookup: [Performance and memory](Academy-L094-Performance-and-memory-management), [Timers](Academy-L083-Timers-and-scheduled-tasks), [Runtime errors](Academy-Reference-Runtime-errors-and-log-situations) for the hook timing warning.

## 7. After a Rust update

```text
Order of work (third-party advice, inferred): update the game first, then the framework, then plugins.

1. Update the Rust server.
2. Re-apply Oxide (Facepunch's wiki says Oxide must be reapplied after every server update; a SteamCMD
   update restores vanilla files). Do not let a start script run steamcmd without re-installing.
   Carbon: it self-updates and patches in memory; Carbon production builds follow the Rust public build.
3. Check the version: oxide.version or c.version. Is it the build for this Rust version?
   no -> wait for the matching build or use the channel that tracks it (Carbon: production, edge,
         experimental; staging builds are described as very unstable).
4. Start the server and read the log for compile errors.
5. For each failing plugin:
   - member renamed or removed        -> CS1061 / CS0117 style errors: fix the member (check your IDE)
   - hook signature changed           -> the hook silently stops: compare with the hook reference
   - hook removed                     -> same symptom; one third-party report lists hooks removed in the
                                         December 2026 update (not in Oxide's release notes)
   - plugin not updated by its author -> check the author's page; try an older framework only if you
                                         accept the risk
6. Forced wipe: the first Thursday of each month at 19:00 London time by default. Plugin data that
   should not survive a wipe must be cleared by the plugin (see lesson L104, Wipes and data lifetime).
```

Details: Oxide's GitHub releases track Rust hotfixes with short notes; Carbon publishes production, edge, experimental and beta builds. A Facepunch devblog dated 2026-12-03 announced a `new-engine` server branch (.NET 11) and a Carbon "Ferrite" build with no Oxide build at that time. Treat it as news to check, not as a teaching baseline.

Subscribe to release feeds (uMod RSS, GitHub releases) so you learn about a patch the day it lands (recommendation, inferred).

## When none of this helps

Write a report using [Manual test plans and bug reports](Academy-L106-Manual-test-plans-and-bug-reports): framework and version, Rust build, plugin version, exact error text, steps to reproduce, what you already tried. Remove secrets and player data first ([credentials and privacy](Academy-L093-Credentials-and-player-privacy)). Where to ask is listed in [Developer resources](Academy-Reference-Developer-resources).


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
