[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L107 Support, issue tracking and community etiquette

| | |
| --- | --- |
| Module | 12 · Publishing and maintenance |
| Level | Intermediate |
| Time | About 30 minutes |
| Framework | General |

**What you will learn**

- Set up a support channel and an issue template that asks for useful, safe information
- Triage a bug report: reproduce, label, fix or decline, and close it politely
- Handle a security vulnerability privately with a SECURITY.md policy
- Keep secrets and player data out of bug reports and logs
- Follow community etiquette on uMod, GitHub and Discord without implying official endorsement

**Before you start**

- [L096 Semantic versioning and changelogs](Academy-L096-Semantic-versioning-and-changelogs)
- [L098 Packaging and documentation](Academy-L098-Packaging-and-documentation)
- [L099 Publishing free and commercial plugins](Academy-L099-Publishing-free-and-commercial-plugins)


## In plain English

Releasing a plugin is the start of a relationship, not the end of the work. People will use it in ways you did not imagine, on setups you have never seen, and some of them will tell you it is broken. How you respond decides whether they stay.

Some terms:

- **Support** is the help you give people who use your plugin: answering questions and fixing faults.
- A **bug** is behaviour that differs from what the documentation or the plugin promises. A **feature request** is a wish for new behaviour. They are different things and deserve different replies.
- An **issue tracker** is a list of reports where each one has a number, a status and a conversation. GitHub's *Issues* is a common one; marketplaces have their own support threads.
- To **reproduce** a bug is to make it happen again on purpose with known steps. A bug you cannot reproduce is hard to fix.
- **Triage** is sorting reports: is it a bug, a question, a request, a duplicate or a security problem, and how urgent is it?
- A **vulnerability** is a flaw that someone could abuse to harm a server or its players. It is reported privately, never in public, until a fix exists.
- **Etiquette** is the set of habits that keep a community pleasant: be patient, be specific, credit people and assume good faith.

> **Note:** This lesson is general practice for plugin authors. Where it mentions rules (uMod, GitHub, Facepunch) it names the page, and you should read that page for the current text.

## Compatibility and framework notes

This lesson applies to both Oxide and Carbon plugins. What differs is *where* people talk to you.

- **uMod** hosts plugin pages with support threads and a separate abuse report form. No uMod page dedicated to bug-report rules was found when this lesson was written, so those details are unverified. uMod's reviewer guidelines are about conduct, and they ask reviewers to judge code and not people and to assume good faith: a good standard for authors too. The uMod collaboration guide describes patches (updates submitted directly on uMod): a patcher needs at least one published plugin, the plugin owner can disable patching (the default is on) and local forks are discouraged because they drift. The guide says nothing about licence or credit for patch authors, and no page on ownership transfer or abandoned plugins was found.
- **GitHub** offers Issues, issue templates, a `SECURITY.md` policy file and private vulnerability reporting (when the repository enables it). GitHub's documentation says a security policy should state which versions get security updates and how to report a vulnerability.
- **Marketplaces such as Lone.Design** set rules for vendors: defective products must be fixed, products reported defective for over 15 days may be removed, and a leaving vendor gives 30 days' notice and supports for six months. Codefling's creator terms could not be read, so follow whatever they publish.
- **Discord** is where uMod points developers for news and where many communities hold support. A Discord webhook address is a credential (anyone with it can post), so never ask anyone to paste one.
- **Carbon** keeps its own community and GitHub issues. We found no Carbon marketplace terms. Say which framework and version a report is about, because Carbon can change hook behaviour between boots.

**Do not imply endorsement.** When you ask for help on an Oxide, uMod, Carbon or Facepunch channel, you speak for yourself, not for them. In your plugin pages and READMEs keep the sentence "Unofficial plugin. Not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon." Do not use their logos as if they were yours.

> **Unverified:** Game members such as `BasePlayer` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

## Step by step

1. **Choose one support channel and say so.** Put it at the top of your README and your product page: the GitHub issue tracker for bugs, a marketplace thread for questions, or a Discord channel. One place is easier to keep up with than four.
2. **Write an issue template.** On GitHub, a template is a file in the repository that pre-fills the form. The template below asks for the facts you need. Store it as `.github/ISSUE_TEMPLATE/bug_report.md`.
3. **Add a diagnostic command to the plugin** (the example below) so owners can paste accurate version information without hunting for it.
4. **Add a `SECURITY.md`** that says which versions get security fixes and how to report a vulnerability privately. If your repository supports it, turn on GitHub's private vulnerability reporting (the "Report a vulnerability" button).
5. **Triage every new report within your promised time.** Read it, label it and answer. Use the order in the checklist below.
6. **Reproduce before you fix.** Follow the reporter's steps on a staging server with the same framework and version. If you cannot reproduce it, ask one specific question, not five.
7. **Fix, release and close with a note.** Link the fix to the issue, bump the version (see [Semantic versioning and changelogs](Academy-L096-Semantic-versioning-and-changelogs)), update the changelog and tell the reporter which version contains the fix.
8. **Decline politely when you must.** Out-of-scope requests and custom work can be declined with thanks and a reason. Keep the issue open as "not planned" or close it with an explanation, not silence.
9. **Review your tracker weekly.** Close stale items that need information you asked for and did not get, after a friendly reminder.

The bug report template:

```text
---
name: Bug report
about: Something does not work as documented
---

Plugin name and version (run /support_info or look at the console load line):

Framework and version (run oxide.version on Oxide or c.version on Carbon):

What did you expect to happen?

What happened instead?

Steps to reproduce, starting from a clean state:
1.
2.
3.

Relevant lines from the server log (remove names, Steam IDs, IP addresses,
passwords and webhook addresses first):

Other plugins that may interact with this one:
```

The triage checklist, in order:

```text
1. Is it a security problem? If yes, move it to the private channel now.
2. Is it a duplicate? Link the original and close.
3. Is it a question the README answers? Answer, link the section, close.
4. Is it a bug? Label "bug", ask for missing details, reproduce.
5. Is it a feature request? Label "enhancement", say if it is planned.
6. Is it out of scope? Say so kindly and why.
```

A short `SECURITY.md` you can adapt:

```text
# Security policy

## Supported versions
Only the latest release (1.x) receives security fixes.

## Reporting a vulnerability
Please do not open a public issue. Use the "Report a vulnerability" button on
this repository's Security tab (private vulnerability reporting), or contact
the maintainer privately at the address on the plugin page.

Include: the plugin version, the framework and version, and the steps needed to
trigger the problem. Do not include passwords, keys or personal data.

You will get a reply within 5 working days. After a fix is released, we will
describe the problem in the changelog.
```

## Complete example

`SupportInfo` gives server owners one command that prints a **safe** diagnostic block: plugin version, framework, time, number of players online and whether an optional plugin is loaded. It deliberately leaves out names, Steam IDs, IP addresses and anything from the configuration. It is Oxide-style, meant to run on Carbon too, and source-reviewed only: not compiled, not executed, not runtime-qualified. Save it as `SupportInfo.cs` in `oxide/plugins` or `carbon/plugins`.

**SupportInfo.cs** (complete file)

```csharp
using System;

namespace Oxide.Plugins
{
    [Info("SupportInfo", "WildCat Studio", "1.0.0")]
    [Description("Prints a safe diagnostic block that server owners can paste into a bug report.")]
    public class SupportInfo : RustPlugin
    {
        private const string PermissionAdmin = "supportinfo.admin";
        private const string PluginVersion = "1.0.0";

#if CARBON
        private const string Framework = "Carbon";
#elif OXIDE
        private const string Framework = "Oxide";
#else
        private const string Framework = "unknown framework";
#endif

        private void Init()
        {
            permission.RegisterPermission(PermissionAdmin, this);
        }

        [ChatCommand("support_info")]
        private void CommandSupportInfo(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, PermissionAdmin))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            string[] lines = BuildReport();
            for (int i = 0; i < lines.Length; i++)
            {
                player.ChatMessage(lines[i]);
                Puts(lines[i]);
            }
        }

        private string[] BuildReport()
        {
            string economics = plugins.Exists("Economics") ? "yes" : "no";

            return new string[]
            {
                "SupportInfo report",
                "Plugin version: " + PluginVersion,
                "Framework: " + Framework,
                "Time (UTC): " + DateTime.UtcNow.ToString("yyyy-MM-dd HH:mm"),
                "Players online: " + BasePlayer.activePlayerList.Count,
                "Optional plugin Economics loaded: " + economics,
                "Not included: names, Steam IDs, IP addresses, passwords, webhook addresses.",
                "Please also add the output of oxide.version or c.version."
            };
        }
    }
}
```

## How the code works

- **`PermissionAdmin`** is registered in `Init()`, and the command is limited to administrators because the report reveals the plugin version and server details.
- **`PluginVersion`** repeats the `[Info]` version. Change both together whenever you release a new version, or the report will print a version that does not match the `[Info]` attribute.
- **The `#if CARBON / #elif OXIDE / #else` block** chooses the framework label at compile time. Only one `Framework` constant remains in the compiled plugin.
- **`CommandSupportInfo`** handles `/support_info`. After the permission check it builds the report and sends each line twice: once to the administrator in chat and once to the server console log with `Puts`. The log copy is useful because the owner can copy it from the log file when the chat window is awkward to copy from.
- **`BuildReport()`** returns an array of text lines. It is a separate method so you can read, test and change the report in one place.
- **`plugins.Exists("Economics")`** asks the framework whether a plugin with that name is loaded, and returns true or false. It is a safe way to learn about optional dependencies without calling into them.
- **`BasePlayer.activePlayerList.Count`** is the number of connected players. Only the *number* goes into the report, not who they are.
- **The "Not included" line** tells the reader what was left out on purpose, so they know they need not add private data.

> **Unverified:** The `CARBON` and `OXIDE` compile symbols come from the compiler documentation and source of each framework. They were not confirmed on a running server. If the report says "unknown framework", the symbol was not defined on your build: check your framework's compiler settings and do not rely on the label.

## Expected behavior

If the plugin loads, an administrator with `supportinfo.admin` (`oxide.grant group admin supportinfo.admin` on Oxide, `c.grant group admin supportinfo.admin` on Carbon) who types `/support_info` should see eight chat lines and the same eight lines in the server console. The version line should match the `[Info]` version. A player without the permission should see only the refusal message.

The bug report template then gives the owner a complete, tidy set of facts to paste, which should shorten the back-and-forth with you.

## Common mistakes

- **Asking for "the whole log" or "the whole config".** These can contain player names, Steam IDs, IP addresses, passwords and webhook addresses. Fix: ask for specific lines and tell reporters to remove private data.
- **Replying to a bug with "works for me".** It feels dismissive. Fix: say what you tried, on which versions, and ask one precise question.
- **Fixing a bug without telling the reporter which version contains it.** Fix: close with the version number.
- **Debating in public.** Heated threads damage the plugin's reputation, however right you are. Fix: stay factual, move long discussions to a calm channel, and stop replying when a thread turns abusive.
- **Treating every request as a duty.** You may decline features, and custom work is a separate service. Fix: say what is out of scope in your support promise.
- **Posting a reporter's vulnerability details in public before a fix.** Fix: use private reporting.
- **Copying code from another plugin into yours to fix an issue.** Check its licence first (see [Licensing and intellectual property](Academy-L097-Licensing-and-intellectual-property)).
- **Letting issues sit with no answer.** Silence reads as abandonment. Fix: acknowledge each report within your promised time, even if only to say "seen".

## Troubleshooting

- **`/support_info` refuses you.** Grant the permission and check the spelling. `oxide.show perm supportinfo.admin` (Carbon: `c.show perm supportinfo.admin`) lists who holds it.
- **The report says "unknown framework".** None of `CARBON` or `OXIDE` was defined at compile time. Check the console for compile messages and report which framework and version you run.
- **The compile fails on `BasePlayer.activePlayerList`.** The server assemblies may have changed. Look it up in your IDE with references to your current server files.
- **Reporters never fill in the template.** Make the template shorter, put the most important question first, and link it from the README.
- **You cannot reproduce the bug.** Ask for the plugin version, framework version and the other plugins that load before yours. Many bugs come from interaction between plugins.
- **A reporter is abusive.** Do not engage, save the evidence, and use the platform's report function. uMod has an abuse report form, and GitHub has its own reporting tools.

## Security considerations

Support is where private data leaks. The reporter wants help, so they paste whatever you ask for, including things they should not.

**Naive version.** A plugin with a "debug" command dumps everything into the log, and the author asks users to post the log in a public issue:

*Fragment, not a complete file:*

```csharp
// Naive: prints every setting, including secrets, and every online player.
private void DumpEverything()
{
    Puts(JsonConvert.SerializeObject(config));
    foreach (BasePlayer p in BasePlayer.activePlayerList)
    {
        Puts(p.displayName + " " + p.UserIDString);
    }
}
```

This is unsafe because the configuration may hold a Discord webhook address (a credential: anyone who holds it can post to that channel) or an RCON password. The player list has names and Steam IDs, which count as personal data under many data-protection rules (see [Credentials and player privacy](Academy-L093-Credentials-and-player-privacy)). A public issue is readable by everyone and often indexed by search engines. Once posted, it is hard to remove completely.

**Safer version.** Report only what a developer needs and describe secrets without showing them. The example `SupportInfo` prints a count of players and a yes or no for an optional plugin, and it says that private data is excluded. If you must report a setting, print whether it is set (`webhook set: yes`) rather than the value. Tell reporters to remove private data from log lines and to rotate a secret (generate a new one) if they ever posted it by mistake.

Other points:

- Keep vulnerability handling private until a fix is out, then describe the issue briefly in the changelog.
- Do not ask anyone for their password, API key, Steam login or RCON password. Not ever.
- A reporter may send you a "reproduction" file. Treat it as untrusted: read it, do not run unknown compiled files, and never run it on a live server.
- A chat command that prints server details must be permission-gated, as in the example.

## Performance considerations

- The report command runs only when an administrator types it. It builds eight short lines, which is trivial. Do not build diagnostics in a frequently called hook.
- Printing a large amount to chat creates one network message per line. Keep reports short and write long output to the log once.
- Reading and parsing the whole log from inside a plugin to "help" a report would block the main thread. Leave log reading to the owner.
- Avoid a debug mode that stays on in production. Verbose logging writes to disk constantly; offer it as a config option that defaults to off and mention in the README that it is for troubleshooting only.
- Tracking tools such as GitHub Issues cost the server nothing; use labels, not extra plugin code, to organise requests.

## Practice exercises

1. **Write the template.** Write an issue template for your own plugin that fits on one screen and starts with the question that matters most.
2. **Triage five reports.** Sort these into bug, question, feature request, security or out of scope: (a) "How do I give a group the permission?" (b) "Players can claim the reward twice if they type fast." (c) "Please add a shop." (d) "It crashes on Carbon after the update." (e) "The README says config/ but my folder is configs/."
3. **Reply to a hard report.** A user writes "your plugin is garbage and broke my server". Write a three-sentence reply.
4. **Extend the report.** Add a line to `BuildReport` that shows how many minutes the plugin has been loaded. Describe the fields and the hook you would add.
5. **Draft a SECURITY.md** for your plugin, naming the supported versions, the private channel and the response time you can actually keep.

## Exercise solutions

<details>
<summary>Solution 1</summary>

Lead with "Plugin version and framework version" or "What happened instead?", then expected behaviour, steps, log lines with a privacy reminder and other plugins. Keep it under about a dozen prompts so people finish it.

</details>


<details>
<summary>Solution 2</summary>

(a) Question: answer from the README. (b) Bug, and probably a security-sensitive one (duplicate rewards), so move it to a private conversation and fix first. (c) Feature request (or out of scope, depending on your plugin). (d) Bug: ask for the Carbon version, the log line and reproduce on staging. (e) Documentation bug: fix the README to name `oxide/config` for Oxide and `carbon/configs` for Carbon.

</details>


<details>
<summary>Solution 3</summary>

"I am sorry the plugin caused you trouble. To help, please tell me the plugin version, the framework (Oxide or Carbon) with its version, and the log lines around the first error, with any names or addresses removed. If you want to go back in the meantime, the previous release is on the download page." It stays calm, offers a fix path and does not argue about the opinion.

</details>


<details>
<summary>Solution 4</summary>

Add a field `private DateTime loadedAtUtc;`, set it in `OnServerInitialized` with `loadedAtUtc = DateTime.UtcNow;`, and in `BuildReport` add `"Minutes loaded: " + (int)(DateTime.UtcNow - loadedAtUtc).TotalMinutes`. Subtracting two `DateTime` values gives a `TimeSpan` (a length of time) with a `TotalMinutes` property. `OnServerInitialized` is a documented Oxide hook.

</details>


<details>
<summary>Solution 5</summary>

Use the sample in the lesson: "Only the latest release gets security fixes", the private channel (private vulnerability reporting or a private contact), what to include and what not to, and a response time you can keep (for example five working days). Do not promise 24-hour fixes unless you can deliver them.

</details>


## Knowledge check

**Question:** A reporter says players can duplicate items with your plugin. Where should the first discussion happen?

- In a public issue so everyone can see
- In the Discord general channel
- Privately, through a security policy or private vulnerability reporting
- Nowhere, ignore it

<details>
<summary>Show the answer</summary>

**Answer:** Privately, through a security policy or private vulnerability reporting

A public description of an exploit helps attackers before a fix exists, so vulnerabilities are handled privately first.

</details>


**Question:** What should a safe diagnostic report include about players?

- Names and Steam IDs so you can find them
- IP addresses for location
- At most counts, never names, Steam IDs or addresses
- Their chat history

<details>
<summary>Show the answer</summary>

**Answer:** At most counts, never names, Steam IDs or addresses

Steam IDs and IP addresses can identify a person, so collect only what is needed to diagnose the bug.

</details>


**Question:** What do uMod's reviewer guidelines ask of reviewers, and why is it a good model for authors?

- Reject fast to save time
- Judge the code not the person and assume good faith
- Ignore volunteers
- Ask for payment

<details>
<summary>Show the answer</summary>

**Answer:** Judge the code not the person and assume good faith

Treating reporters and contributors as people acting in good faith keeps a community working, whichever side of the conversation you are on.

</details>


**Question:** Which response best fits a feature request that is out of scope?

- Silence
- "No."
- A thank-you, the reason it is out of scope, and where else they might look
- Promise it and never deliver

<details>
<summary>Show the answer</summary>

**Answer:** A thank-you, the reason it is out of scope, and where else they might look

A clear, kind answer saves everyone's time and keeps trust, and a false promise damages it.

</details>


## Further reading

- [uMod plugin collaboration guide](https://umod.org/guides/development/plugin-collaboration): how patches, forks and plugin owners interact on uMod.
- [uMod reviewer guidelines](https://umod.org/guides/reviewers/guidelines): the conduct standard (judge code, assume good faith) that also works for authors.
- [uMod abuse report](https://umod.org/abuse): the form for reporting abusive content on uMod.
- [GitHub: adding a security policy](https://docs.github.com/en/code-security/getting-started/adding-a-security-policy-to-your-repository): what a `SECURITY.md` should say.
- [GitHub: privately reporting a security vulnerability](https://docs.github.com/en/code-security/security-advisories/guidance-on-reporting-and-writing-information-about-vulnerabilities/privately-reporting-a-security-vulnerability): how reporters use the private channel.
- [Discord webhook documentation](https://docs.discord.com/developers/resources/webhook): why a webhook address works as a credential.


---

← [L100 Maintaining compatibility after Rust updates](Academy-L100-Maintaining-compatibility-after-Rust-updates) | 


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
