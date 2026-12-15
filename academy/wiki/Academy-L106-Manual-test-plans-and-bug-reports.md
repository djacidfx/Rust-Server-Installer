[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L106 Manual test plans and bug reports

| | |
| --- | --- |
| Module | 11 · Security and troubleshooting |
| Level | Intermediate |
| Time | About 35 minutes |
| Framework | General |

**What you will learn**

- Turn a plugin's features into a written, repeatable manual test plan
- Cover normal use, wrong input, missing permissions, reloads and restarts in the plan
- Write a bug report that someone else can reproduce
- Keep secrets and player data out of reports and shared logs

**Before you start**

- [L034 Complete beginner utility plugin](Academy-L034-Complete-beginner-utility-plugin)
- [L090 Runtime exceptions](Academy-L090-Runtime-exceptions)
- [L103 Reading logs and the console while developing](Academy-L103-Reading-logs-and-the-console-while-developing)


## In plain English

**Testing** is deliberately using your plugin to find out whether it does what you intended. A **manual test** is one a person performs by hand: join the server, type the command, look at the result. A **test plan** is a written list of those checks, so you run the same ones every time instead of trying whatever comes to mind. A **bug** is any difference between what the plugin should do and what it does. A **bug report** is a note that describes a bug so well that another person (or you, three weeks later) can make it happen again and see it for themselves.

Why write it down? Because memory is unreliable and plugins change. When you fix one thing you can break another. If you keep a plan and run it before every release, you notice that sort of damage before your players do. A check you run again after a change, to confirm old behaviour still holds, is a **regression test**. The word comes from "going backwards".

This lesson is about people-run checks on a development server. It does not cover automated testing with test frameworks; Oxide's best-practices page mentions unit and load testing in general terms, but the documentation reviewed for this course names no Rust plugin test framework to teach.

This is a concept lesson. Its worked example is a test plan and a bug-report template, not a C# plugin. Your plugin under test can be any plugin from the Academy; the examples assume a small chat-command plugin with a permission, a configuration file and a saved data file.

## Compatibility and framework notes

This lesson applies to Oxide and Carbon equally, because a test plan describes behaviour, not framework internals. Only the administrator commands differ.

| Task | Oxide | Carbon |
| --- | --- | --- |
| Show framework version | `oxide.version` | `c.version` |
| Reload one plugin | `oxide.reload PluginName` | `c.reload PluginName` |
| Unload / load | `oxide.unload` / `oxide.load` | `c.unload` / `c.load` |
| Grant a permission to a user | `oxide.grant user <name> <permission>` | `c.grant user <name> <permission>` |
| Revoke | `oxide.revoke user <name> <permission>` | `c.revoke user <name> <permission>` |
| Show a user's permissions | `oxide.show user <name>` | `c.show user <name>` |
| Plugin folder | `oxide/plugins` | `carbon/plugins` |
| Configuration folder | `oxide/config` | `carbon/configs` |
| Data folder | `oxide/data` | `carbon/data` |

Oxide's `o.` prefix is a shortcut for `oxide.`. Carbon does not recognise `o.` commands; all of its commands start with `c.`. Carbon's configuration folder is named `configs`, not `config`. Carbon's `c.show` prints its own syntax if you run it without arguments, so use that to confirm the exact form on your build.

> **Unverified:** whether `c.show user <name>` accepts exactly the same arguments as Oxide's `oxide.show user <name>` is not recorded in the documentation reviewed; check the printed help on your Carbon build.

> **Unverified:** the documentation reviewed names no Rust-specific automated test framework for plugins, so this lesson does not teach one. Also, nothing in this lesson has been executed on a server; it describes a method.

## Step by step

1. **Prepare a development server.** Use the one from [Creating a development server using Rust Server Installer](Academy-L019-Creating-a-development-server-using-Rust-Server-Installer). A test plan is only useful on a server where it is safe to break things and restart often. Never test on the live community server.

2. **Make a clean starting point.** Stop the server and copy the plugin's configuration and data files somewhere safe, so you can return to a known state. The copy is your reset button.

   Windows (PowerShell), from the server folder:

   ```powershell
   New-Item -ItemType Directory -Force .\test-baseline\config, .\test-baseline\data | Out-Null
   Copy-Item .\oxide\config\* .\test-baseline\config\ -Recurse -ErrorAction SilentlyContinue
   Copy-Item .\oxide\data\* .\test-baseline\data\ -Recurse -ErrorAction SilentlyContinue
   ```

   Ubuntu (bash), from the server folder:

   ```bash
   mkdir -p test-baseline/config test-baseline/data
   cp -r oxide/config/. test-baseline/config/ 2>/dev/null
   cp -r oxide/data/. test-baseline/data/ 2>/dev/null
   ```

   The two folders are kept apart on purpose: a plugin often has a config file and a data file with the same name (for example `StarterKit.json` in both), and copying both into one folder would overwrite one of them. On Carbon replace `oxide/config` with `carbon/configs` and `oxide/data` with `carbon/data`. The baseline copy can hold webhook addresses and passwords, so keep it private.

3. **List the plugin's features.** Read your own code and write one line per command, hook, permission, configuration setting and saved value. Example: "chat command `/kit`", "permission `starterkit.use`", "config value `CooldownSeconds`", "data file `StarterKit.json`".

4. **Write the plan** using the table in the worked example below. Each row has an id, the starting condition, the exact steps, the expected result, and a blank for the actual result. Write expectations before you run anything, so you cannot adjust them to match what happened.

5. **Cover the five groups.** Make sure the plan has checks for: normal use, wrong or missing input, permissions, lifecycle (reload, unload, restart) and files (missing, damaged, edited).

6. **Run the plan with at least two accounts** if you can: one with permission and one without. Keep notes as you go, in the table: pass, fail, or not run.

7. **Record failures immediately** as bug reports (template below), while the details are fresh. Include the plugin version from its `Info` attribute; Oxide prints it in its loading message.

8. **Fix, then re-run.** After a fix, repeat the failing check, then the whole plan. A fix to one row can break another.

9. **Reset between runs** by stopping the server and copying the baseline files back over the live ones, so each run starts equal. On Windows (PowerShell), from the server folder:

   ```powershell
   Copy-Item .\test-baseline\config\* .\oxide\config\ -Recurse -Force
   Copy-Item .\test-baseline\data\* .\oxide\data\ -Recurse -Force
   ```

   On Ubuntu (bash):

   ```bash
   cp -r test-baseline/config/. oxide/config/
   cp -r test-baseline/data/. oxide/data/
   ```

   These commands overwrite files with the baseline versions but do not delete files the test run created; remove those by hand if a row needs a clean start.

### What to put in the five groups

- **Normal use:** every command with correct input, as the intended player. Check the reply text, the effect and any saved change.
- **Wrong input:** no arguments, too many, text where a number belongs, a negative or huge number, an empty string, characters such as quotes. These are the checks behind [Runtime exceptions](Academy-L090-Runtime-exceptions).
- **Permissions:** the command as a player who has no permission (should be refused politely), after `grant` (should work), after `revoke` (should stop). Grant through a group as well as to a user, if the plugin supports it.
- **Lifecycle:** reload the plugin while a player is online, unload it, load it again, restart the server. Does the saved data survive? Does the plugin do something odd when reloaded mid-action?
- **Files:** delete the configuration file (a default should be generated), put a deliberate typo in it (the plugin should report an error and not crash), edit a setting to a very large or negative value, then reload.

## Complete example

This concept lesson's worked example is a test plan for a small imaginary plugin called StarterKit: one chat command `/kit` that gives a player a set of items once per cooldown, controlled by the permission `starterkit.use`, a setting `CooldownSeconds` in its config file, and a data file recording when each player last claimed. The plan is a method illustration. It contains no C# and has not been run.

```text
PLAN:   StarterKit 1.2.0 manual test plan
SERVER: development server, Oxide (or Carbon), one admin account, one ordinary account
RESET:  restore test-baseline copy of config and data before each full run

ID  | Group       | Start condition               | Steps                                   | Expected result                                  | Actual | Pass?
T01 | Normal      | player has starterkit.use     | type /kit                               | items given once, confirmation message           |        |
T02 | Normal      | after T01, cooldown running   | type /kit again at once                 | refused, message says how long to wait           |        |
T03 | Normal      | after cooldown ends           | type /kit                               | items given again                                |        |
T04 | Input       | player has permission         | type /kit extra words 99999             | extra words ignored or polite usage message, no error in console |  |
T05 | Permission  | player lacks permission       | type /kit                               | refused with a message, no items, nothing saved  |        |
T06 | Permission  | grant then revoke             | oxide.grant user NAME starterkit.use, /kit, oxide.revoke user NAME starterkit.use, /kit | works after grant, refused after revoke |  |
T07 | Lifecycle   | player holds a cooldown       | oxide.reload StarterKit, then /kit      | cooldown still enforced (data kept)              |        |
T08 | Lifecycle   | server stopped and started    | restart server, then /kit               | cooldown still enforced; no errors at start      |        |
T09 | Files       | delete config file            | oxide.reload StarterKit                 | default config file recreated, plugin loads      |        |
T10 | Files       | config has a typo (missing quote) | oxide.reload StarterKit            | clear error in console, plugin does not corrupt data |    |
T11 | Files       | CooldownSeconds set to -5     | reload, /kit twice                      | negative value rejected or treated as 0, no free infinite items |  |
T12 | Two players | two accounts with permission  | both type /kit within one second        | each receives one kit, neither receives two      |        |
```

The "Pass?" column gets one of PASS, FAIL or NOT RUN. A plan with a few dozen well-chosen rows is more useful than a plan with hundreds that nobody runs.

Here is the bug-report template, filled in for an imagined failure at T11:

```text
TITLE:     /kit gives unlimited kits when CooldownSeconds is negative
PLUGIN:    StarterKit 1.2.0 (version from the Info attribute)
FRAMEWORK: Oxide, version as printed by oxide.version
RUST BUILD: build shown by the server at start (note the date)
OTHER PLUGINS LOADED: list their names and versions
SEVERITY:  high (item duplication)

STEPS TO REPRODUCE
 1. Edit oxide/config/StarterKit.json and set CooldownSeconds to -5
 2. Run oxide.reload StarterKit
 3. As a player with starterkit.use, type /kit three times in a row

EXPECTED:  the second and third attempts are refused, or the negative value is rejected
ACTUAL:    each attempt gives a full kit
FREQUENCY: every time (3 of 3 attempts)
NOTES:     the console printed no error; the problem disappears with CooldownSeconds = 60
ATTACHMENTS: the relevant 20 lines from the console log, with player ids removed
```

## How the code works

Because the worked example is a plan and not code, here is how its parts work.

- **ID column:** gives each check a name you can mention ("T11 fails"). Ids are never reused.
- **Group column:** reminds you to cover every kind of check, not only the pleasant path.
- **Start condition:** most failed tests are failed setups. If T07 starts with no cooldown running, it proves nothing.
- **Steps and expected result:** write them as actions and observations. "Type `/kit`" is a step; "works" is not an expectation; "three items appear in the inventory and a chat message says so" is.
- **Pass column:** a three-state value. "NOT RUN" is honest and stops a row being mistaken for a pass.
- **Bug-report fields:** title says what and when; version fields let a maintainer match your build; steps are numbered and exact; frequency separates "every time" from "once, cannot repeat"; the attachment is the evidence.

Read T12 closely. It checks two players acting at once. A command that gives items, then records a timestamp, can be abused by sending it twice quickly if the second request is processed before the first has saved. Testing it by hand shows only part of the story, but it is the right question to ask.

## Expected behavior

If you follow the method, after running the plan you should have:

- A completed table with PASS, FAIL or NOT RUN in every row.
- One bug report for each failure, each with numbered steps.
- A baseline copy of the files you can restore.
- A note of the plugin version and framework version at the top of the plan.

On the server itself, a healthy run should show the plugin loading, replies appearing when you type commands, and no unexplained errors in the console. If the plugin behaves differently from your expectation in a row, that row is a finding, whether the cause is the plugin or the plan.

## Common mistakes

- **Testing only what you expect to work.** Most bugs live in wrong input, missing permissions and unusual file contents. A plan with only happy paths proves little.
- **Testing as an administrator.** Server owners often bypass permission checks or hold every permission. A plugin that works for you may refuse every player. Always include an ordinary account.
- **Writing expectations after seeing results.** This makes everything look like a pass. Write the expected result first.
- **Not resetting between runs.** Leftover saved data hides bugs and creates false ones.
- **Reporting "it does not work".** A report without steps cannot be reproduced and so cannot be fixed.
- **Changing two things at once.** Change one setting or one line, then re-run the affected rows.
- **Forgetting the version.** The same command may behave differently on a different Oxide, Carbon or Rust build, because Rust updates monthly and frameworks release matching builds.
- **Not retesting after a Rust update.** A previously passing plan can start failing without any change to your plugin.
- **Mixing up a compile error and a runtime bug.** Compile errors stop the plugin loading ([Compiler errors](Academy-L089-Compiler-errors)); the plan is for plugins that load.

## Troubleshooting

- **The plan passes but players report bugs.** Your test accounts may differ from real players: different permission groups, other plugins installed, a busy server. Add a row that copies a reported setup.
- **A bug appears only sometimes.** Count attempts ("2 of 10"), note what else was happening, and try to remove variables one at a time. Intermittent bugs often involve timing, two players at once, or another plugin using the same hook.
- **You cannot tell whether your plugin or another plugin is at fault.** Unload every plugin except yours and the ones it needs, repeat the steps, then add the others back one at a time. [Hook debugging and plugin conflicts](Academy-L091-Hook-debugging-and-plugin-conflicts) covers this in more depth.
- **Console output is too long.** Copy the log files for the session and read them in an editor, then cut the report down to the relevant lines.

  Windows (PowerShell):

  ```powershell
  New-Item -ItemType Directory -Force .\bugreport-logs | Out-Null
  Copy-Item .\oxide\logs\* .\bugreport-logs\ -Recurse
  ```

  Ubuntu (bash):

  ```bash
  mkdir -p bugreport-logs
  cp -r oxide/logs/. bugreport-logs/
  ```

  On Carbon the logs folder is `carbon/logs` (inferred from Carbon's source, not confirmed on a server). These copies are for your own reading: they can contain player ids and addresses, so clean them as described in Security considerations before sharing any part.

## Security considerations

Test plans and bug reports are documents that get shared, so they are a place where private data leaks.

**Naive version:** pasting the whole console log and the whole configuration file into a public forum thread or a Discord channel to "show everything".

**Why it is unsafe:** configuration files may contain webhook URLs, API keys, database passwords or RCON passwords. Logs can contain player names, player ids and IP addresses of people who never agreed to have them published. A leaked webhook URL lets anyone post as your server; a leaked RCON password gives control of the server. Treat webhook URLs as secrets.

**Safer version:** copy only the lines that matter; replace tokens with `REDACTED`; replace player ids with `PLAYER1`, `PLAYER2`; remove IP addresses; and attach a config file with its secret values blanked. If you cannot reproduce a problem without a secret, say so instead of posting it.

Two more points. First, your test plan should include security checks: a player without permission must be refused (T05), the command must not grant more than designed (T11), and two players must not each get a double reward (T12). Second, a bug that duplicates items or bypasses a permission should be reported privately to the plugin's maintainer first where possible, not announced to a whole community before it is fixed.

## Performance considerations

Testing also covers cost.

- **Measure a quiet server and a busy one.** A hook that is cheap with one player may be slow with a full server. When testing, note the number of players online.
- **Watch the console during the plan for hook timing warnings.** Oxide logs a warning when a plugin's hook takes noticeable time; a warning appearing during the plan is a finding. See [Hook debugging and plugin conflicts](Academy-L091-Hook-debugging-and-plugin-conflicts).
- **Test the heavy paths on purpose:** the longest list, the largest saved file, the maximum number of players, the first load after a restart.
- **Watch the saved file size** after many runs. A data file that grows with every use may become slow to read and write.
- **Do not leave test timers or debug output enabled** in the release. Printing a message on every hook call is itself a cost.
- **Keep the plan short enough to run.** A 40-row plan you run before each release beats a 400-row plan that gathers dust.

## Practice exercises

1. Choose a plugin from an earlier lesson. List its commands, permissions, configuration values and data files in one line each.
2. Write a test plan of at least eight rows for it, using the five groups. Write all the expected results before running anything.
3. Run the plan on a development server and fill in the results. Mark every row PASS, FAIL or NOT RUN.
4. Pick one failure, or invent a plausible one if everything passed, and write a complete bug report using the template.
5. Rewrite your bug report so it is safe to post publicly: remove or replace every secret and personal detail, and say what you removed.

## Exercise solutions

<details>
<summary>Solution 1</summary>

Example for a plugin with one command: "command `/kit`", "permission `starterkit.use`", "config value `CooldownSeconds`", "data file `StarterKit.json`". If your list has a feature that does not appear in the plan afterwards, the plan is missing a check.

</details>


<details>
<summary>Solution 2</summary>

A good plan has at least one row in each group: one or two normal-use rows, one wrong-input row, a refusal and a grant for permissions, a reload and a restart, a missing config and a damaged config. See the T01 to T12 example. Check that every expected result describes something you can observe, not a vague word such as "works".

</details>


<details>
<summary>Solution 3</summary>

There is no single correct result. What matters is that any row you did not run says NOT RUN, and that each FAIL has a note of what actually happened. If everything passed, add three more wrong-input rows, since a plan that finds nothing is often too gentle.

</details>


<details>
<summary>Solution 4</summary>

A correct report has: a title that says what and when; the plugin version, the framework version and the Rust build; other plugins loaded; numbered steps from a clean start; expected and actual results; frequency; and an attachment of a few relevant log lines. Compare it with the template. If a stranger could not repeat it from your words alone, add detail.

</details>


<details>
<summary>Solution 5</summary>

Replace player ids with labels such as PLAYER1, replace tokens, URLs and passwords with `REDACTED`, remove IP addresses, and trim the log to the relevant lines. Add a sentence such as "Webhook URL and player ids removed". The report should still contain enough to reproduce the bug without them.

</details>


## Knowledge check

**Question:** What is a regression test?

- A test that checks the server's speed
- A check you run again after a change to confirm that old behaviour still works
- A test written by another person
- A test that deletes data

<details>
<summary>Show the answer</summary>

**Answer:** A check you run again after a change to confirm that old behaviour still works

Regression means going backwards; the check catches damage that a new change did to existing features.

</details>


**Question:** Why should you test with an ordinary, non-administrator account?

- Ordinary accounts are faster
- Administrators cannot type commands
- Administrators may bypass or hold permissions, hiding a bug that would block or expose features for normal players
- The framework requires it

<details>
<summary>Show the answer</summary>

**Answer:** Administrators may bypass or hold permissions, hiding a bug that would block or expose features for normal players

A feature that works for an all-powerful account may fail for players, or may be reachable by players who should not have it.

</details>


**Question:** When should you write the expected result of a test row?

- After running it
- Before running it
- Only when it fails
- Never; the result speaks for itself

<details>
<summary>Show the answer</summary>

**Answer:** Before running it

Writing expectations first stops you from bending them to fit what happened.

</details>


**Question:** Which item should you remove before pasting a log into a public bug report?

- The plugin name
- The Rust build number
- Webhook URLs, passwords, tokens, IP addresses and player ids
- The step numbers

<details>
<summary>Show the answer</summary>

**Answer:** Webhook URLs, passwords, tokens, IP addresses and player ids

Secrets and personal data in a public post can be abused by anyone who reads it.

</details>


**Question:** A bug happens in 2 of 10 attempts. What belongs in the report?

- "Sometimes broken"
- The count (2 of 10), what else was going on, and the exact steps
- Nothing, since it cannot be reproduced
- Only the server's IP address

<details>
<summary>Show the answer</summary>

**Answer:** The count (2 of 10), what else was going on, and the exact steps

Frequency and conditions help the maintainer reproduce an intermittent bug.

</details>


## Further reading

- [Oxide best practices](https://docs.oxidemod.com/guides/developers/best-practices): the official page that lists testing, code review, source control and security among good habits.
- [Oxide plugin guidelines](https://docs.oxidemod.com/guides/developers/plugin-guidelines): includes input validation, null checks and logging advice worth turning into test rows.
- [Oxide owner commands](https://docs.oxidemod.com/guides/owners/commands): the load, unload and reload commands used in lifecycle checks.
- [Oxide permissions guide for owners](https://docs.oxidemod.com/guides/owners/permissions): the grant, revoke and show commands used in permission checks.
- [Carbon configuring page](https://github.com/CarbonCommunity/Carbon.Documentation/blob/main/docs/owners/configuring-carbon.md): Carbon's configuration keys, including watchers and logging.

Continue with [Hook debugging and plugin conflicts](Academy-L091-Hook-debugging-and-plugin-conflicts).


---

← [L090 Runtime exceptions](Academy-L090-Runtime-exceptions) | [L091 Hook debugging and plugin conflicts](Academy-L091-Hook-debugging-and-plugin-conflicts) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
