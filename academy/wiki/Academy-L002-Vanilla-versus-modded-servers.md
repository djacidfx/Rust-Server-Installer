[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L002 Vanilla versus modded servers

| | |
| --- | --- |
| Module | 1 · Introduction to Rust modding |
| Level | Beginner |
| Time | About 20 minutes |
| Framework | General |

**What you will learn**

- Explain the difference between a vanilla server and a modded server in plain terms
- State what the Facepunch wiki says about the Modded, Oxide and Carbon server tags, and what it does not say
- Tell whether a given server is running Oxide, Carbon or neither, using folders and console commands
- Describe why a game update can silently turn a modded server back into a vanilla one

**Before you start**

- [L001 What is a Rust server plugin?](Academy-L001-What-is-a-Rust-server-plugin)


## In plain English

When people talk about Rust servers they use two words constantly: **vanilla** and **modded**. This lesson says what each means in this course, and it is careful about which parts come from Facepunch (the company that makes Rust) and which parts are ordinary community usage.

In this course:

- A **vanilla server** is a Rust dedicated server running Facepunch's server files and nothing else. No framework is installed, so there is no plugin loader, and no `.cs` file can change how it behaves.
- A **modded server** is a Rust dedicated server that also has a framework installed (Oxide or Carbon). With a framework in place, plugins can be added, and the server's rules can differ from the base game.

That is the Academy's working definition. It is worth being honest that the Facepunch wiki pages used for this course do not define the word "vanilla" or the word "modded" in a formal sentence. What the wiki does contain is a table of **server browser tags**, including a Modded tag, an Oxide tag and a Carbon tag, and two legal documents that treat modded servers as a separate case. This lesson sticks to those.

### The two kinds side by side

| Question | Vanilla server | Modded server |
| --- | --- | --- |
| What is installed? | Rust dedicated server files from Steam | The same files plus Oxide or Carbon |
| Can plugins run? | No | Yes, from the framework's plugins folder |
| Who decides how the game behaves? | Facepunch's code and the server's settings | Facepunch's code, the settings, and every loaded plugin |
| What must be redone after a game update? | The server files are updated | The server files are updated, then the framework must match the new game version |
| What can go wrong that is not Facepunch's doing? | Little beyond settings | A plugin or framework mismatch can break a feature, or the server |
| Where do player-visible changes come from? | Settings such as `server.maxplayers` | Settings, and plugins such as welcome messages, extra commands, kits |

A **setting** (also called a convar, short for "console variable") is a named value the server reads, such as `server.hostname` for the name shown in the server list or `server.maxplayers` for how many people may connect. Facepunch's Creating a Server page documents many of them. Settings alone can change a lot about a vanilla server. Plugins go further, because they can add new commands and react to events.

### Server browser tags

Players pick servers from a list in the game. Each server can carry **tags** that appear in that list. The Facepunch wiki page "Server Browser Tags" says:

- Tags are set with a console variable called `server.tags`, as a comma-separated list.
- The table on that page includes a **Modded** tag (listed with the short code `z`), an **Oxide** tag (`o`) and a **Carbon** tag (`y`).
- Tags such as wipe schedule, difficulty and region come in groups where you can pick only one from the group.
- The server browser shows at most four tags.

The page does **not** include a tag called "community". It also does not state when the Modded, Oxide or Carbon tag must be set, or what happens if a modded server leaves them off. This lesson therefore does not claim a rule about it. If someone tells you that a modded server "has to" carry a particular tag, ask where the rule is written down, because the pages this course relies on do not say so.

> **Unverified:** the wiki table lists a short code beside each tag name. Whether you type the code or the full name into `server.tags` is not confirmed here. Read the live wiki page, `https://wiki.facepunch.com/rust/Server-Browser-Tags`, before you set it.

### What Facepunch's guidelines add

Facepunch publishes two plain-language documents that matter to anyone running a server. Anyone who plans to publish plugins should read them too:

- **Community Server and Hosting Guidelines** (last updated 15 July 2025). Operators may run private, unofficial or community servers if they follow the guidelines, label them clearly and obey the law. A server must be clearly **unofficial**: it must not call itself official or pose as Facepunch. Operators may earn money in listed ways, for example access fees, donations, cosmetics and a server currency, but they must not restrict Facepunch-approved paid content (DLC) that a player owns, must not give it to players who do not own it, and must not bypass ownership checks. The page says modded servers are not covered by it and points to the modding guidelines.
- **Modding Guidelines** (last updated 28 August 2019). Facepunch permits community modding subject to rules. A mod must not be presented as official, must not be illegal or harm players or the game, and cheating, griefing and hacking are prohibited.

This is a plain summary, not legal advice. Read both pages yourself; the links are in "Further reading".

### Why the difference is not permanent

A vanilla server does not turn into a modded one by itself, but the reverse can happen. Facepunch's Creating a Server page says Oxide must be reapplied after each server update, and that running SteamCMD (Valve's download tool for server files) in a start-up script reverts the Oxide files to vanilla. Carbon's documentation says Carbon patches the game in memory and leaves the game's files alone; its owner guide still says Oxide and Carbon cannot be installed on the same server.

Rust updates on a monthly schedule. By default, a monthly forced wipe falls on the first Thursday of the month at 19:00 Europe/London, according to the Facepunch wipe timer page. After each update, the server owner updates the game first and then makes sure the framework matches the new version. Plugins can break between those steps.

## Compatibility and framework notes

This lesson is general, and it names both frameworks.

| Topic | Oxide | Carbon |
| --- | --- | --- |
| Browser tag in the wiki table | Oxide (`o`) | Carbon (`y`) |
| Check the version in the console | `oxide.version` | `c.version` |
| Config option related to "modded" | `Modded` under Options in `oxide.config.json` | `IsModded` in `carbon/config.json` (default true) |
| After a Rust update | Install an Oxide build matching the new game version | Carbon self-updates and patches itself; hook updates are fetched at boot |
| Console command prefix | `o.` or `oxide.` | `c.` |

> **Unverified:** the config options named `Modded` and `IsModded` exist, but this lesson cannot confirm what the game or the server list does with them. Do not assume they set the browser tag. Test on your own server and read the framework's documentation.

> **Unverified:** the Oxide commands come from the Oxide owner documentation, and the Carbon command `c.version` appears there only as the target of Carbon's default alias named `carbon`. Both are source-reviewed, not run on a live server.

## Step by step

These steps work out what kind of server you are looking at. Do them on your development server, or on a test server you own, never by probing someone else's server.

1. **Look for the framework folder.** In the server root (the folder that holds `RustDedicated`), list the folders.

On Windows (PowerShell):

```powershell
Get-ChildItem -Directory
```

On Ubuntu (bash):

```bash
ls -d */
```

2. **Read what you found.**

- No `oxide` folder and no `carbon` folder: the server has probably never run a framework. Treat it as vanilla.
- An `oxide` folder: Oxide has been installed and has run at least once.
- A `carbon` folder: Carbon has been installed and has run at least once.
- Both: a framework was replaced. Carbon's migration moves Oxide's data into Carbon's folders on first start and then leaves the `oxide` folder unused, so a leftover `oxide` folder next to a working `carbon` folder is common. Do not assume which is active from the folders alone.

3. **Ask the running server.** With the server running, open its console (the in-game F1 console as an administrator, or the server's own console window) and type the version commands. If you cannot open either console yet, skip this step and come back after [L019](Academy-L019-Creating-a-development-server-using-Rust-Server-Installer), which builds a development server. Oxide's install guide uses `oxide.version` in the F1 console to check an install.

```text
oxide.version
c.version
```

If one of them prints a version, that framework is active. If neither is recognised, the server is probably vanilla (this last point is an inference, not a documented message).

4. **Look at the in-game server list.** Search for your server by name. Note which of its up-to-four tags are shown. A server that has Oxide or Carbon but does not display the tag is not breaking a rule written on the pages used for this course; it only means the owner has not set it.

5. **Check what happens at update time.** Open the script or service that starts your server. If it runs `steamcmd` with `+app_update 258550` before starting the server, an Oxide install is overwritten on every start. Facepunch's wiki gives the application number 258550 for the server. Decide deliberately whether that line should be there, and when it runs, how you reapply the framework afterwards.

6. **Write down the result.** Create a short note of three lines: the Rust server version you run, which framework and version, and how you update them. You will use this note in [L019](Academy-L019-Creating-a-development-server-using-Rust-Server-Installer) and again whenever something breaks.

## Complete example

This lesson has no C#. The worked example is a **server identity card**: a half-page note an administrator keeps for each server. It makes the vanilla/modded question concrete, and it is the habit that prevents "it worked yesterday" confusion on update day.

```text
SERVER IDENTITY CARD
--------------------
Server name:          Example Test Server (unofficial)
Purpose:              Development server for plugin practice
Kind:                 Modded (Oxide)            [vanilla | modded (Oxide) | modded (Carbon)]
Rust build:           (write the build from your console after each update)
Framework version:    (write the output of oxide.version or c.version)
Plugins folder:       oxide/plugins             [carbon/plugins for Carbon]
Update order:         1. Stop server  2. Update game with SteamCMD
                      3. Install matching framework build  4. Start  5. Check logs
Start script runs SteamCMD automatically?   No   (it would revert Oxide)
Browser tags set:     monthly wipe tag, region tag, Modded tag
Labelled unofficial:  Yes, in the server name and description
Facepunch paid items: Not restricted or granted by any plugin
Last wipe:            (date)     Next forced wipe: first Thursday, 19:00 London
```

Fill one in for the server you will build in Module 3. Every line has a reason:

- "Kind" is the first thing to check when a plugin does nothing.
- "Update order" is where most monthly problems come from.
- "Labelled unofficial" and "Facepunch paid items" restate the two guideline points that apply to everyone.

## How the code works

There is no program to walk through, so this section explains each line of the identity card as if it were code.

- **Server name and Purpose** state what the server is for. A development server and a public server have different rules about uptime and what you may break.
- **Kind** drives everything below it. Vanilla servers have no framework line, and no plugins folder to check.
- **Rust build and Framework version** matter because the framework must match the game version. Oxide ships a build for each Rust update, and its release notes name the Rust hotfix each one patches. A mismatch is the first suspect when a plugin that compiled last week no longer loads.
- **Plugins folder** is `oxide/plugins` for Oxide and `carbon/plugins` for Carbon. The card repeats the Carbon name so you do not write the wrong path in a script.
- **Update order** is the sequence that Facepunch's and Oxide's pages describe: the game updates first, the framework second.
- **Start script runs SteamCMD automatically?** is a trap question. Answering "yes" on an Oxide server means every start may undo your framework.
- **Browser tags** are stored as a comma-separated list in `server.tags`. The card records which ones you chose.
- **Labelled unofficial** and **Facepunch paid items** carry forward the guideline points about not posing as Facepunch and not restricting or granting paid items.

## Expected behavior

If you complete the steps on a fresh development server you should expect:

- Before any framework is installed: no `oxide` or `carbon` folder, and neither version command is recognised.
- After Oxide is installed and the server has started once: an `oxide` folder, and `oxide.version` prints a version. After Carbon is installed instead: a `carbon` folder, and `c.version` prints a version.
- After a game update without a matching framework update: plugins may stop loading, or the server may behave like a vanilla one until the framework is reapplied. The exact symptom depends on the version.
- A server list entry whose tags match what you set in `server.tags`, up to four shown.

These are expectations drawn from documentation and source reading, not observations from a server.

## Common mistakes

- **Letting the start script update the game every time.** On Oxide this reverts the framework to vanilla files. Update deliberately, then reapply the framework.
- **Installing Carbon over an Oxide install without reverting first.** Carbon's porting guide says the Oxide-patched game files must be restored to vanilla (with SteamCMD's `validate`) before Carbon is installed, and that Oxide's update tooling must be turned off.
- **Assuming a tag proves anything.** A tag is a label chosen by the server owner. It tells players what the owner says, not what is installed.
- **Calling a modded server "official".** Facepunch's server guidelines require servers to be clearly unofficial.
- **Mixing up the two folders.** Plugins copied into `oxide/plugins` on a Carbon server are not picked up.
- **Treating "modded" as one thing.** A server with one welcome-message plugin and a server with fifty gameplay plugins are both modded, and they behave very differently under a game update.

## Troubleshooting

| Symptom | Likely cause | What to do |
| --- | --- | --- |
| Plugins stopped loading after a Rust update | Framework build does not match the new game version | Update Oxide or Carbon to the matching build, then reload plugins |
| `oxide.version` is not recognised on a server that used to be modded | A SteamCMD update restored vanilla files | Reapply Oxide, and remove the automatic update from the start script |
| Both `oxide` and `carbon` folders exist | Carbon migrated Oxide data, or an install was replaced | Decide which framework you intend to run; do not run both |
| Server list shows no Oxide or Carbon tag | `server.tags` does not include it | Set `server.tags` as the wiki describes, then restart and recheck |
| A plugin works on one friend's server, not yours | Different framework, version or Rust build | Compare your identity cards line by line |

## Security considerations

A vanilla server runs only Facepunch's code. A modded server also runs **every plugin you load, with the full trust of the server process**. That is the main security difference, and it has practical rules:

- Read a plugin before loading it, and keep a list of what is loaded and where each file came from.
- Do not install a framework from an unofficial mirror. Use the official release pages named in the further reading.
- Do not claim vanilla when you are modded. Players choose servers by their description, and a false label damages trust and can breach the unofficial-server rules.
- Take care with plugins that touch paid content. The server guidelines forbid restricting a player's valid Facepunch DLC, giving DLC to non-owners or bypassing ownership checks. A naive reward plugin that "unlocks" paid skins for everyone breaches that. A safer plan hands out only items and cosmetics that are not Facepunch's restricted paid content, or checks the guideline text first.

## Performance considerations

Each loaded plugin adds work to the server's main thread, because hooks run there. A vanilla server has none of that. Concretely:

- The number of plugins that subscribe to frequently fired events (damage, movement, item changes) matters more than the number of plugins that exist.
- Carbon's documentation claims that it applies only the hooks that plugins actually use, whereas Oxide always has its full hook set in place. That is the authors' own description, and no independent measurement is cited here. Measure on your own server before choosing a framework on those grounds.
- Plugins that save data on every event, or that send web requests from hooks, slow the server in ways a vanilla server never does.

## Practice exercises

1. **Define.** In your own words, write one sentence each for "vanilla server" and "modded server", and one sentence on what the Facepunch wiki does and does not say about these words.
2. **Tags.** Open the Facepunch Server Browser Tags page. Find the Modded, Oxide and Carbon tags, and note the codes in the table. Then write down two things the page does not say.
3. **Identity card.** Fill in the identity card for a server you plan to run. Leave version lines blank if you have not installed anything yet.
4. **Update order.** A friend's start script runs `steamcmd +app_update 258550` and then launches the server. Their Oxide plugins stop loading after every restart. Explain why, and suggest a safer routine.
5. **Plan a label.** Write the three-sentence description you would put in your server's listing so that it is accurate about being modded and clearly unofficial.

## Exercise solutions

<details>
<summary>Solution 1</summary>

Example: A vanilla server runs Facepunch's server files with no framework, so plugins cannot load. A modded server has Oxide or Carbon installed, so plugins can change its behaviour. The wiki has a tags table that includes Modded, Oxide and Carbon, but it does not formally define "vanilla" or "modded" or say when the tags must be used.

</details>


<details>
<summary>Solution 2</summary>

The codes the page lists are `z` for Modded, `o` for Oxide and `y` for Carbon. Things the page does not say: it does not include a "community" tag, and it does not state when a modded server must set the Modded, Oxide or Carbon tags. (It is also unclear from the page summary used here whether the code or the name is typed.)

</details>


<details>
<summary>Solution 3</summary>

Any filled card is correct if it names the kind, the plugins folder that matches the framework (`oxide/plugins` or `carbon/plugins`), an update order that updates the game first and the framework second, and a statement on whether the start script runs SteamCMD.

</details>


<details>
<summary>Solution 4</summary>

Running SteamCMD's update before every launch restores the vanilla game files, which removes Oxide's patched files, so Oxide plugins have nothing to load them. A safer routine: update the game only when you choose to, with the server stopped; then install the Oxide build that matches the new version; then start the server and check `oxide.version` and the logs. Facepunch's wiki and Oxide's install guide both say the framework has to be reapplied after an update.

</details>


<details>
<summary>Solution 5</summary>

Example: "Example Test Server (unofficial). A modded Oxide server for plugin practice, wiping on the first Thursday of the month. Not affiliated with Facepunch." The points to include are that the server is modded, which framework it uses, and that it is unofficial.

</details>


## Knowledge check

**Question:** In this course, what makes a server "modded"?

- It has a custom name
- It has more than 100 slots
- It has a framework such as Oxide or Carbon installed, so plugins can run
- It uses a different map

<details>
<summary>Show the answer</summary>

**Answer:** It has a framework such as Oxide or Carbon installed, so plugins can run

A framework is what provides a plugin loader. Settings and maps do not change that.

</details>


**Question:** What does the Facepunch Server Browser Tags page say about the number of tags shown?

- Every tag is shown
- Exactly two are shown
- The browser shows at most four tags
- Modded servers show six

<details>
<summary>Show the answer</summary>

**Answer:** The browser shows at most four tags

The page states a limit of four tags in the server browser.

</details>


**Question:** Your Oxide server worked yesterday and `oxide.version` is not recognised today, after the start script ran SteamCMD. What is the most likely cause?

- Rust no longer supports plugins
- The update restored vanilla game files and removed the Oxide files
- The plugins folder was renamed
- The server tag changed

<details>
<summary>Show the answer</summary>

**Answer:** The update restored vanilla game files and removed the Oxide files

Facepunch's wiki says SteamCMD in a start-up script reverts Oxide to vanilla, so Oxide must be reapplied.

</details>


**Question:** Which statement about Facepunch's server guidelines is supported by this lesson?

- A server must be clearly unofficial and must not pose as Facepunch
- Every modded server must carry the Oxide tag
- Modded servers may restrict any paid content they like
- The guidelines require Carbon

<details>
<summary>Show the answer</summary>

**Answer:** A server must be clearly unofficial and must not pose as Facepunch

The guidelines require servers to be clearly unofficial and forbid restricting valid Facepunch DLC; they do not mention a required modded tag.

</details>


## Further reading

- [Facepunch wiki: Server Browser Tags](https://wiki.facepunch.com/rust/Server-Browser-Tags): the tag table, including Modded, Oxide and Carbon.
- [Facepunch wiki: Creating a server](https://wiki.facepunch.com/rust/Creating-a-server): the SteamCMD app id, start-up arguments and the note that Oxide must be reapplied after updates.
- [Facepunch Community Server and Hosting Guidelines](https://facepunch.com/legal/servers): unofficial labelling, monetisation and paid-content rules for server operators.
- [Facepunch Modding Guidelines](https://facepunch.com/legal/modding): what Facepunch permits and prohibits in mods.
- [Oxide: installing Oxide on a Rust server](https://docs.oxidemod.com/guides/owners/install-oxide): the install steps and the warning about start scripts that run SteamCMD.
- [Carbon: porting from Oxide](https://carbonmod.gg/owners/oxide-porting): why Oxide and Carbon cannot coexist and how to switch.


---

← [L001 What is a Rust server plugin?](Academy-L001-What-is-a-Rust-server-plugin) | [L003 Understanding Oxide and uMod terminology](Academy-L003-Understanding-Oxide-and-uMod-terminology) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
