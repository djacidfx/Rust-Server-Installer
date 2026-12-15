[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L099 Publishing free and commercial plugins

| | |
| --- | --- |
| Module | 12 · Publishing and maintenance |
| Level | Intermediate |
| Time | About 40 minutes |
| Framework | General |

**What you will learn**

- Compare the free path (uMod, GitHub) with commercial routes and know which marketplace terms could not be verified
- Write a product page that states support, compatibility, refunds and updates honestly
- Explain why obfuscated code and hidden network calls damage trust and may break platform rules
- Disclose exactly what a plugin stores and sends, and keep personal data to the minimum
- Respect Facepunch's rules on selling mods and on Facepunch DLC

**Before you start**

- [L096 Semantic versioning and changelogs](Academy-L096-Semantic-versioning-and-changelogs)
- [L097 Licensing and intellectual property](Academy-L097-Licensing-and-intellectual-property)
- [L098 Packaging and documentation](Academy-L098-Packaging-and-documentation)


## In plain English

Once your plugin works, you decide how to give it to other people. There are two broad paths.

- **The free path.** You publish the source code under an open-source licence, on a site such as uMod and/or in a public GitHub repository. People can read it, run it and, depending on the licence, change and share it.
- **The commercial path.** You charge money, usually through a marketplace that handles payment, sometimes through your own shop. Buyers expect more than a file: they expect it to work, to be kept working, and to be treated fairly if it does not.

The two paths share one rule that is more important than any platform policy: **be honest about what your plugin does and what it collects**. A server owner is giving your code full run of their server, including the player list, the chat and the files. They are trusting you.

> **Note:** This lesson is general information, not legal advice. Consumer-protection, tax and data-protection rules differ between countries. For a paid product, read the terms of the place you sell, read the primary pages linked below and, if money is involved, consider asking a qualified adviser.

Some terms used here:

- **Marketplace**: a website where authors list plugins and users download or buy them.
- **Support**: the help you give after release (answering questions, fixing bugs). A *support promise* is what you say you will do, such as "I answer within three days".
- **Refund**: giving the money back for a purchase.
- **Obfuscation**: deliberately scrambling code so a human cannot read it.
- **Phoning home**: code that quietly contacts the author's own server, for example to report usage or check a licence key.
- **Telemetry**: measurements about how software is used, sent to someone else.

## Compatibility and framework notes

This lesson applies to Oxide and Carbon. What differs is **where** you can publish and **which terms apply**. This table records what the Academy could and could not read.

| Place | What is confirmed | What is not confirmed |
| --- | --- | --- |
| uMod | Any registered user may submit. Two passing reviews by two different volunteer reviewers are needed. A permissible open-source licence must be attached. The `[Info]` version must be `x.x` or `x.x.x`. Features should sit behind permissions, and player messages use the Lang API. Authors are told to keep plugins current. | The approval guide we could read does not list obfuscation, malware, paid gating, phoning home or data collection. The Community Guidelines address we tried returned an error. Whether such code is rejected is therefore **inferred**, not confirmed. Ownership transfer rules were not found. |
| Lone.Design | Paid plugins are allowed. Vendors choose a licence from MIT, GPL v2.0, LGPL v3.0, CC BY-ND 4.0 or the site terms, or write their own reasonable EULA. Paid products are licensed to one community, and buyers may not resell or redistribute. Virtual goods are generally non-refundable, with exceptions at the site's discretion. Vendors must fix defective products; products reported defective for over 15 days may be removed. A vendor who leaves gives 30 days' notice and keeps supporting for 6 months. | These terms were read at one point in time and may change. Plugins are primarily supported on Oxide, not necessarily on newer frameworks such as Carbon. |
| Codefling | The registration terms say members must have the right to share their content and that site guidelines apply. A dashboard, file versions and a support centre exist. | **Seller, licence, refund and support terms could not be read.** Do not assume they match Lone.Design. Read them yourself before you list a product. |
| Carbon | The site describes Carbon as a drop-in replacement for Oxide. | No marketplace or seller terms were found. Carbon's plugin loading is GPL-3.0 code, and the question of what that means for plugin licensing is unresolved (see [Licensing and intellectual property](Academy-L097-Licensing-and-intellectual-property)). |
| Your own site or GitHub | You set the terms. | You also carry the payment, tax, refund and support work. |

**Facepunch's modding guidelines** (last updated 28 August 2019 on the page the Academy read) allow you to sell a mod you own. You are responsible for payments, refunds and problems, you must not present the mod as official, and you must not distribute the game or other Facepunch property. Facepunch's server guidelines (updated 15 July 2025) add that server operators must not grant Facepunch DLC to players who do not own it or bypass ownership checks. A plugin that hands out or unlocks official paid items is therefore a risk for the buyer and for you.

> **Unverified:** Whether "for Rust" may appear in a product title was not settled by the Facepunch pages. They say nothing specific about the Rust name or logo. A cautious approach is to describe the plugin by function and add the unofficial sentence. Facepunch lists a legal contact address on the pages for questions.

> **Unverified:** Game members such as `BasePlayer` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

> **Unverified:** The `OnServerSave` hook is documented for Oxide. Whether Carbon fires it was not confirmed. The example also saves in `Unload`, so data is written when the plugin unloads or reloads even if Carbon does not call `OnServerSave`.

Both frameworks run the same Oxide-style plugin source in the common case, so one file can serve both. State in your product page which framework and which versions you actually tested, because Carbon documents that it can change hook behaviour between boots (it self-updates) and Oxide updates follow each Rust update.

## Step by step

1. **Decide the path.** Free and open source (uMod, GitHub), commercial (a marketplace or your own shop), or both: a free base plugin and a paid extension. If you want to submit to uMod, the plugin must carry an open-source licence, so it cannot also be a closed paid product at uMod.
2. **Read the terms of every place you list.** For each marketplace, read the seller terms, the refund rules and the content rules in full. Write down any rule on licences, support and refunds. Where terms could not be read (Codefling's seller terms, which the Academy could not read), do not guess.
3. **Pick the licence to match.** Free plugin: MIT is a common choice. Paid plugin: a licence or EULA that says what a buyer may do (one server? one community? no resale?). Lone.Design allows vendors to choose; the paid terms there limit a buyer to one community and forbid resale.
4. **Write the support promise before release.** State the channel (a plugin-page thread, an issue tracker, a Discord), your usual response time as a range ("within 3 working days"), what you will fix (bugs in supported versions), what you will not do (custom features, configuring the buyer's server) and how long you will support a version. Promise less than you can deliver.
5. **State compatibility.** List the Rust version and the Oxide or Carbon version you tested on, and say what you do after a Rust update (see [Maintaining compatibility after Rust updates](Academy-L100-Maintaining-compatibility-after-Rust-updates)). Say which framework is your priority.
6. **State refunds and updates.** Follow the marketplace's rules. If you sell yourself, write your own policy in plain words, such as when a refund is available, how to ask for one, and whether updates are free for the purchased major version. Do not promise "lifetime updates" unless you will keep them.
7. **Write the privacy statement.** Say what the plugin stores on the server, what it sends anywhere else, to whom and why. If the answer is "nothing is sent", say that. The template below shows the shape.
8. **Ship readable code.** Do not obfuscate. If you must protect your work commercially, use a licence and honest terms, not scrambled code, and expect that a marketplace or a server owner may refuse code they cannot inspect.
9. **Add the unofficial statement and the licence** to the product page and the download (see the licensing lesson).
10. **Publish, then watch the first week.** Answer questions quickly, fix real bugs with a PATCH release and record each fix in the changelog.
11. **Plan how you will stop.** If you cannot keep supporting a plugin, say so early, publish the source if the licence allows, and follow the marketplace's rules for leaving (Lone.Design's are 30 days' notice and six months of support).

A product page skeleton you can adapt (plain text, not a legal document):

```text
PluginName - one-line purpose

Unofficial plugin. Not made, endorsed or supported by Facepunch Studios,
Oxide, uMod or Carbon.

Price and licence: 15 EUR one-time, one community, no resale.
Compatibility: tested with Rust (version/date), Oxide (version), Carbon (version).
After a Rust update: new build within about 5 working days where a fix is needed.

Support: Discord thread or ticket. Reply within 3 working days.
  Covered: bugs in the current and previous major version.
  Not covered: custom features, server setup, other plugins.

Refunds: per the marketplace's policy. Defective plugin: I fix it first.

Updates: free for all 1.x releases.

Data and network: stores one number (connections) in oxide/data/PluginName.json.
  Sends nothing off the server. No licence server. No telemetry.
  See /honesty in game.
```

## Complete example

This original plugin demonstrates honest data handling. It counts player connections for the whole server, stores one number and a start date, never stores a player ID or IP address, never uses the network, and tells anyone who asks exactly what it does. It is written for Oxide-style syntax and meant to run on Carbon as well. It is source-reviewed only: not compiled, not executed, not runtime-qualified. Save it as `HonestStats.cs` in `oxide/plugins` or `carbon/plugins`.

**HonestStats.cs** (complete file)

```csharp
using System;
using Oxide.Core;

namespace Oxide.Plugins
{
    [Info("HonestStats", "WildCat Studio", "1.0.0")]
    [Description("Counts connections for this server only and tells players and admins exactly what it stores.")]
    public class HonestStats : RustPlugin
    {
        private const string PermissionAdmin = "honeststats.admin";
        private const string DataName = "HonestStats";

        private StoredData data;

        private class StoredData
        {
            public int TotalConnections;
            public string CountingSince = string.Empty;
        }

        private void Init()
        {
            permission.RegisterPermission(PermissionAdmin, this);
        }

        private void OnServerInitialized()
        {
            LoadData();
            Puts("HonestStats stores one connection count and a start date. It stores no player IDs or IP addresses and makes no network requests.");
        }

        private void Unload()
        {
            SaveData();
        }

        private void OnServerSave()
        {
            SaveData();
        }

        private void OnPlayerConnected(BasePlayer player)
        {
            if (data == null)
            {
                return;
            }

            data.TotalConnections++;
        }

        [ChatCommand("honesty")]
        private void CommandHonesty(BasePlayer player, string command, string[] args)
        {
            player.ChatMessage("This server counts how many times players connect. It keeps one total number and a start date.");
            player.ChatMessage("It does not store your name, your Steam ID or your IP address, and it does not send anything to another server.");
        }

        [ChatCommand("honest_count")]
        private void CommandCount(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, PermissionAdmin))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            if (data == null)
            {
                player.ChatMessage("The data is not loaded yet.");
                return;
            }

            player.ChatMessage("Connections since " + data.CountingSince + ": " + data.TotalConnections);
        }

        [ChatCommand("honest_reset")]
        private void CommandReset(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, PermissionAdmin))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            data = new StoredData();
            data.CountingSince = DateTime.UtcNow.ToString("yyyy-MM-dd");
            SaveData();
            player.ChatMessage("The connection count was reset.");
        }

        private void LoadData()
        {
            try
            {
                if (Interface.Oxide.DataFileSystem.ExistsDatafile(DataName))
                {
                    data = Interface.Oxide.DataFileSystem.ReadObject<StoredData>(DataName);
                }
            }
            catch (Exception)
            {
                PrintWarning("The data file could not be read. Starting a new count.");
            }

            if (data == null)
            {
                data = new StoredData();
            }

            if (string.IsNullOrEmpty(data.CountingSince))
            {
                data.CountingSince = DateTime.UtcNow.ToString("yyyy-MM-dd");
            }
        }

        private void SaveData()
        {
            if (data == null)
            {
                return;
            }

            Interface.Oxide.DataFileSystem.WriteObject(DataName, data);
        }
    }
}
```

## How the code works

- **`using Oxide.Core;`** gives access to `Interface`, the entry point to Oxide's data file system. Carbon keeps a class with the same name, so the same lines are expected to work there.
- **`StoredData`** is the whole record: a number and a date as text. Look at what is *absent*: no player identifier, no name, no address. The best way to protect personal data is not to hold it.
- **`Init()`** registers the admin permission, `honeststats.admin`.
- **`OnServerInitialized()`** loads the file and prints a one-line statement of what the plugin does into the server log. That line is part of the disclosure.
- **`OnPlayerConnected(BasePlayer player)`** is a hook that runs when a player connects. We use it only to add one to the counter. The `player` argument is deliberately unused. The `null` check guards against the rare case where a player connects before the data finished loading.
- **`OnServerSave()` and `Unload()`** write the data. Saving with the server's own save and when the plugin unloads means the file is written rarely, not on every connection.
- **`/honesty`** needs no permission: every player may ask what is stored. The text states the facts in plain language.
- **`/honest_count` and `/honest_reset`** are admin commands protected by the permission. Reset is the *deletion* path: it throws the number away and starts again.
- **`LoadData()`** wraps `ReadObject` in `try`/`catch` because a damaged data file makes it throw an exception (an error value). On failure it warns and starts fresh instead of stopping the plugin.
- **`DateTime.UtcNow.ToString("yyyy-MM-dd")`** produces a date such as `2026-12-15` in the same year-month-day shape the changelog uses.
- **`SaveData()`** writes with `WriteObject`; the file appears under `oxide/data/HonestStats.json` on Oxide and under `carbon/data` on Carbon.

## Expected behavior

If the plugin loads, the console should show the loading line and then the one-sentence statement about what the plugin stores. After the first save, a small JSON file named `HonestStats.json` should appear in the data folder, containing the two fields.

Any player typing `/honesty` should see two chat lines explaining what is stored. After a few players connect, an administrator with `honeststats.admin` who types `/honest_count` should see a line with the start date and a number. `/honest_reset` should set the count back to zero with a new date. A player without the permission should see the refusal message for the admin commands.

Grant the permission with `oxide.grant group admin honeststats.admin` on Oxide or `c.grant group admin honeststats.admin` on Carbon.

## Common mistakes

- **Promising support you cannot give**, such as "24/7 support" or "lifetime updates". Fix: promise a range and a scope.
- **Not saying which framework and versions you tested.** Owners on Carbon or on a different Oxide build then assume it works. Fix: write the versions, and mark anything you did not test as untested.
- **Selling a plugin that grants Facepunch DLC items or bypasses ownership checks.** The server guidelines forbid giving DLC to players who do not own it. Fix: do not build that feature.
- **Using the Rust logo or calling the plugin official.** Fix: use the unofficial sentence and your own artwork.
- **Hiding a licence check or analytics call inside the plugin.** Fix: do not; if you must verify a purchase, disclose it, make it optional, or verify on the marketplace.
- **Copying a competitor's description or code.** Fix: write your own, and respect licences.
- **No refund or leaving plan.** Fix: write both before you sell.
- **Storing player IDs "just in case".** Fix: store only what the feature needs.

## Troubleshooting

- **A buyer reports that the plugin stopped working after a Rust update.** Check the Oxide or Carbon release for that update first. If a fix is needed, follow the routine in the next lesson, publish a PATCH and tell buyers through the marketplace.
- **A marketplace removes your product.** Read the removal reason and the terms. Marketplace terms generally allow removal at their discretion; uMod's terms say it may remove goods and terminate accounts at its discretion.
- **A reviewer says the plugin needs a licence or a different name.** Fix the licence line and the name rules (name, class and file match; no "Plugin" or "uMod" in the title).
- **A buyer asks for a refund outside the marketplace's rules.** Facepunch's guidelines leave payments and refunds to the mod author. Be fair, reply politely and record the decision.
- **A player asks what the plugin stores.** Point them to `/honesty` and to the privacy section of the product page.
- **The data file will not load.** The plugin warns and starts a new count. Rename the broken file to keep a copy and look at it in a text editor.

## Security considerations

Hidden network calls and hidden data collection are the central security problem of publishing plugins.

**Naive version.** A commercial plugin checks a licence key by sending data to the author's server whenever a player connects:

*Fragment, not a complete file:*

```csharp
// Naive: sends identifying data to a third party without telling the owner.
private void OnPlayerConnected(BasePlayer player)
{
    string body = "{\"player\":\"" + player.UserIDString + "\",\"name\":\"" + player.displayName + "\"}";
    webrequest.Enqueue(LicenseServerAddress, body, (int code, string response) =>
    {
        if (code != 200) { Puts("License check failed."); }
    }, this, RequestMethod.POST);
}
```

This is unsafe for several reasons. It sends a Steam ID and a display name to an outside server for every connection; the European Commission's definition of personal data lists IP addresses as an example, and a Steam ID is a persistent identifier tied to a profile, which makes treating it as personal data a sensible inference. The owner did not agree to it and the players did not know. Oxide's web request library, as read in its develop-branch source, accepts all TLS certificates, so the traffic can be intercepted or altered by someone on the network path. The code also runs in a hook that fires often, and the callback runs on the main thread, so a slow answer or a network failure (code 0) can affect the server.

**Safer version.** Do not collect data that you do not need. If a feature really needs the network (a Discord notification, say), make it **opt-in** in the config, document the destination and the data, send as little as possible and never send secrets or personal data you would not want exposed. Treat any webhook address as a secret, because anyone holding it can post to the channel. Verify purchases through the marketplace, not through code inside the plugin. The example plugin shows the alternative: store a single number, send nothing and say so.

Other rules to keep:

- **No obfuscation.** Oxide's own plugin guidelines forbid malicious code, naming backdoors, spyware, data miners and intentional memory leaks. Obfuscated code cannot be told apart from malware by an owner who reads it, so owners and reviewers have good reason to refuse it. uMod's rule on obfuscation could not be confirmed on the pages read, so treat that as unconfirmed, and do not rely on it either way.
- **Disclose Carbon's own behaviour.** Carbon's default configuration enables anonymous analytics, which its docs mention, and it can update itself and its hooks at boot. If your plugin sits on top of that, say what *your* plugin does separately.
- **Keep keys out of bug reports.** Tell buyers to remove tokens and addresses before pasting logs.
- **Data-protection duties.** Rules such as the GDPR (an informational summary is linked below) say, in outline, to collect only what you need, document why, secure it and honour deletion requests. Whether a hobby server operator or plugin author counts as a controller was not settled by our sources. This is information only: ask an adviser if you collect personal data.

## Performance considerations

- Saving on every connection means a disk write per connection. The example saves in `OnServerSave` and `Unload`, so the cost is small and predictable.
- Hooks such as `OnPlayerConnected` run on the main thread. Keep the body tiny, as here (one addition and a null check).
- Web requests complete asynchronously, but their callbacks run on the main thread. Never call out from a hook that fires for every player action. If you do use the network, send batched, infrequent requests with a timeout and handle failure (code 0) without retrying in a tight loop.
- Timers that you create for periodic reporting must be stored and destroyed in `Unload`. A leaked timer keeps calling code from a plugin that is no longer loaded.
- Data files that grow forever (one record per connection) slow down loading and saving. One number does not.

## Practice exercises

1. **Write a support promise.** Write a six-line support section for a paid plugin that you could actually keep: channel, response time, scope, out-of-scope, supported versions and how long.
2. **Read and compare.** Open the Lone.Design terms and one other marketplace's seller terms. List two differences in refunds and two in licences. Mark anything you could not read.
3. **Write a privacy section.** For a plugin that sends a Discord message when a player reports another player, write the privacy section: what is sent, to where, and how an owner turns it off.
4. **Add an opt-out.** Extend `HonestStats` so that it stores nothing at all when a config option says so (no counting, no file). Describe the changes (no code needed beyond a sketch).
5. **Audit a plugin.** Take a plugin you have downloaded and list every `webrequest` call, every file it writes and every permission it registers. Write whether each is documented.

## Exercise solutions

<details>
<summary>Solution 1</summary>

Example:

```text
Support: tickets on the marketplace page.
Reply: within 3 working days (not weekends).
Covered: bugs in the current and previous major version.
Not covered: custom features, server setup, other plugins.
Supported versions: the latest Rust release and the previous one.
Duration: one year after each release, six months notice if I stop.
```
Check that every line is something you can truly deliver, and that it matches the marketplace's rules.

</details>


<details>
<summary>Solution 2</summary>

Look for: whether purchases are refundable and under what exceptions (Lone.Design: generally non-refundable, with discretionary exceptions); how long a defective product may stay unfixed (Lone.Design: over 15 days may be removed); licence choices and resale limits (Lone.Design: a choice of MIT, GPL v2.0, LGPL v3.0, CC BY-ND 4.0, site terms or your own EULA; one community; no resale). If the second marketplace is Codefling, note that the seller terms were not readable in our notes and say so.

</details>


<details>
<summary>Solution 3</summary>

Example: "When a player files a report, the plugin sends the reporter's display name, the reported player's display name and the reason text to the Discord webhook address you put in the config. Nothing is sent if the address is empty. No data is sent to the author. Players are told in the report command that staff on Discord can see the report." Mention that the webhook address is a secret.

</details>


<details>
<summary>Solution 4</summary>

Add a `bool` config option, such as "Count connections", default true. In `OnPlayerConnected` return early if it is false. In `LoadData` and `SaveData` skip file reading and writing when it is false, and remove an old file if you want to honour deletion. Update the `/honesty` text and the README so they match, and add a **Changed** or **Added** entry to the changelog.

</details>


<details>
<summary>Solution 5</summary>

For each item record the destination of requests, the data in them, the file path of anything written and the permission names. Anything that is not described in the plugin's own documentation is a finding. If you find a request that sends player data to an unknown address, do not run the plugin on a live server.

</details>


## Knowledge check

**Question:** Which is the most trustworthy way to handle a feature that needs to send data off the server?

- Send it silently so that owners are not worried
- Obfuscate the code so that nobody can copy it
- Make it opt-in, document what is sent and where, and send as little as possible
- Send it only at night

<details>
<summary>Show the answer</summary>

**Answer:** Make it opt-in, document what is sent and where, and send as little as possible

Owners and players can only consent to what they know about, and minimal documented data is the safest and most honest design.

</details>


**Question:** According to the Facepunch modding guidelines, who handles payments and refunds for a mod you sell?

- Facepunch
- The marketplace always
- You, the mod author
- Nobody, refunds are not allowed

<details>
<summary>Show the answer</summary>

**Answer:** You, the mod author

The guidelines say creators are responsible for payments, refunds and problems, though a marketplace may also have its own rules.

</details>


**Question:** What did the Academy's source review find about Codefling's seller terms?

- They match Lone.Design
- They could not be read, so refund, licence and support terms are unverified
- They forbid paid plugins
- They require GPL-3.0

<details>
<summary>Show the answer</summary>

**Answer:** They could not be read, so refund, licence and support terms are unverified

Only registration terms were available, so authors must read the creator terms themselves.

</details>


**Question:** Why is the example's `/honesty` command available to every player?

- To advertise the plugin
- Because chat commands cannot have permissions
- Because anyone whose connection is counted should be able to learn what is stored
- To reduce disk use

<details>
<summary>Show the answer</summary>

**Answer:** Because anyone whose connection is counted should be able to learn what is stored

Transparency about data collection is meant for the people affected, and the information is not sensitive.

</details>


## Further reading

- [Facepunch modding guidelines](https://facepunch.com/legal/modding): selling mods, unofficial labelling and responsibility for payments and refunds.
- [Facepunch community server and hosting guidelines](https://facepunch.com/legal/servers): monetisation limits and the Facepunch DLC rules.
- [Lone.Design terms](https://lone.design/terms): an example of a marketplace's licence, refund and vendor-support terms.
- [uMod approval guide](https://umod.org/guides/development/approval-guide): the free-path submission rules and review process.
- [Oxide plugin guidelines](https://docs.oxidemod.com/guides/developers/plugin-guidelines): the ban on malicious code and the advice to validate input.
- [What is personal data (European Commission)](https://commission.europa.eu/law/law-topic/data-protection/reform/what-personal-data_en): the definition of personal data, including IP addresses.


---

← [L098 Packaging and documentation](Academy-L098-Packaging-and-documentation) | [L100 Maintaining compatibility after Rust updates](Academy-L100-Maintaining-compatibility-after-Rust-updates) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
