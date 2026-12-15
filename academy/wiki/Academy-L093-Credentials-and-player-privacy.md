[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L093 Credentials and player privacy

| | |
| --- | --- |
| Module | 11 · Security and troubleshooting |
| Level | Advanced |
| Time | About 45 minutes |
| Framework | General |

**What you will learn**

- Recognise where secrets leak from a plugin, its configuration, its logs and a support request
- Store a webhook address in configuration, validate it and keep it out of every log line
- Decide which player data a plugin needs, how long to keep it and how to delete it
- Write log messages that identify what happened without exposing more than necessary
- Describe the steps for answering a request to delete a player's stored data

**Before you start**

- [L054 Configuration classes](Academy-L054-Configuration-classes)
- [L059 Persistent player data](Academy-L059-Persistent-player-data)
- [L085 HTTP requests and external APIs](Academy-L085-HTTP-requests-and-external-APIs)
- [L086 Discord webhook integrations](Academy-L086-Discord-webhook-integrations)
- [L092 Secure commands and permissions](Academy-L092-Secure-commands-and-permissions)


## In plain English

A **secret** is a piece of text that proves you are allowed to do something. A Discord **webhook address** is one: it is a web link, and anyone who holds the link can post messages into your channel, with no password asked. An **API key** is a similar text issued by an online service to say "this request comes from the account that paid for it". A **password** is the same idea again. The common rule is simple. If a secret is copied somewhere that other people can read, it is no longer a secret, and you must replace it.

**Player privacy** is the other half of this lesson. A Rust server sees a lot about the people on it: their Steam number (a long number that identifies a Steam account), their display name, their network address (the **IP address**, a number that identifies the connection they are using), what they typed in chat and where they were. The European Commission lists an IP address as an example of personal data, meaning information about an identifiable living person. A Steam number is a permanent identifier tied to a public profile, so treating it as personal data is the careful choice (this is the Academy's inference, not a statement from the Commission). If you store such data, you are responsible for it.

This lesson gives you five habits:

1. Keep secrets in configuration, never in code, never in logs, never in a screenshot.
2. Collect the least data that does the job. This is called **data minimisation**.
3. Decide how long you keep it (**retention**) and delete it when that time is up.
4. Write logs that help you find problems without recording more than needed.
5. Know the steps for a player who asks you to delete what you hold about them.

> **Note:** This lesson gives general information, not legal advice. Laws about personal data differ between countries, and whether a hobby server operator counts as a "controller" under a given law was not settled by the sources the Academy read. If you run a public community, a paid service or a server for people under 18, ask a qualified person.

## Compatibility and framework notes

The habits apply to every framework. The code is Oxide-style and also loads on Carbon in principle; it is source-reviewed only, not compiled, not executed and not runtime-qualified.

- Oxide: configuration lives in `oxide/config/<Plugin>.json`, data in `oxide/data/`, logs in `oxide/logs`.
- Carbon: configuration lives in `carbon/configs/`, data in `carbon/data/`, logs in `carbon/logs`. The `logs` and `lang` folder names are inferred from Carbon's source and not confirmed by a documentation page.
- Carbon only: the **Vault** stores encrypted strings in a local file named `carbon.vault`. A configuration value written as `{global:pwd}` is resolved from the Vault when the property is marked with a converter attribute, and the Carbon documentation says to wrap this in `#if CARBON` for plugins that also run on Oxide. This lesson mentions the Vault but does not use it, because the exact attribute use was not verified.
- Oxide only (as read in the develop branch source): the web request library accepts every TLS certificate. Whether released builds still do so was not confirmed. The consequence is covered under Security considerations.
- Carbon's default configuration has an `Analytics.Enabled` key set to true, which the documentation describes as anonymous. If you tell your players what data your server collects, include this, and read Carbon's page so that you know what it sends.

> **Unverified:** Game members such as `BasePlayer` and `player.UserIDString` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies. The Discord requirement that a request carries a `Content-Type` header was not confirmed in the documentation the Academy read; the example sends it, which is the usual practice.

## Step by step

1. Create a file named `PrivacyLog.cs` in your development server's plugin folder (`oxide/plugins` or `carbon/plugins`). The file name must match the class name.
2. Paste in the complete example below and save. The framework compiles it.
3. Open the configuration file it creates: `oxide/config/PrivacyLog.json` on Oxide, `carbon/configs/PrivacyLog.json` on Carbon. The `WebhookUrl` value is empty. Leave it empty for now, which turns the webhook off.
4. Grant yourself the administrator permission from the server console (Oxide, with your own Steam number):

```text
oxide.grant user 76561190000000000 privacylog.admin
```

On Carbon use `c.grant user 76561190000000000 privacylog.admin`.

5. Join the server. You should see a "welcome back" message the second time you join, and the data file `oxide/data/PrivacyLog.json` (Carbon: `carbon/data/PrivacyLog.json`) should contain one line with your id and a time.
6. Type `/mydata`, then `/forgetme`, then `/mydata` again. The record should disappear.
7. To try the webhook, create a webhook in a private test channel in Discord, paste the address into the configuration file (never into the plugin source), and reload with `oxide.reload PrivacyLog` (Carbon: `c.reload PrivacyLog`). Use a channel you can delete later.
8. Before you put any configuration file into Git, add it to the ignore list. In a repository folder:

```powershell
Add-Content .gitignore "oxide/config/"
Add-Content .gitignore "carbon/configs/"
```

```bash
printf 'oxide/config/\ncarbon/configs/\n' >> .gitignore
```

9. Last, search your own plugin folder and logs for a short, unique part of the address you used, to confirm that it appears only in the configuration file. On Windows (PowerShell), with your own text in place of `UNIQUE-PART`:

```powershell
Select-String -Path .\oxide\logs\*,.\oxide\plugins\* -Pattern "UNIQUE-PART"
```

On Ubuntu (bash):

```bash
grep -r "UNIQUE-PART" oxide/logs oxide/plugins
```

Use `carbon` in place of `oxide` on Carbon. No line should be listed. If one is, remove the secret from that file and replace the secret at its provider.

## Complete example

`PrivacyLog` stores one thing per player, the time of their last visit, so that it can greet returning players. It deletes records older than a retention period, lets a player delete their own record, lets an administrator delete a record by id, and posts a fixed message to a webhook without any player information in it.

**PrivacyLog.cs** (complete file)

```csharp
using System;
using System.Collections.Generic;
using Oxide.Core;
using Oxide.Core.Libraries;

namespace Oxide.Plugins
{
    [Info("PrivacyLog", "WildCat Studio", "1.0.0")]
    [Description("Teaching example: a webhook address kept out of logs, minimal player data, retention and deletion")]
    public class PrivacyLog : RustPlugin
    {
        private const string AdminPermission = "privacylog.admin";
        private const string DataName = "PrivacyLog";

        private class StoredData
        {
            public Dictionary<string, long> LastSeen = new Dictionary<string, long>();
        }

        private StoredData data = new StoredData();
        private string webhookUrl = string.Empty;
        private bool webhookEnabled;
        private int retentionDays = 30;
        private int minSecondsBetweenMessages = 10;
        private float lastSend = -1000f;
        private Timer purgeTimer;

        protected override void LoadDefaultConfig()
        {
            Config["WebhookUrl"] = string.Empty;
            Config["RetentionDays"] = 30;
            Config["MinSecondsBetweenMessages"] = 10;
        }

        private void Init()
        {
            permission.RegisterPermission(AdminPermission, this);
        }

        private void Loaded()
        {
            retentionDays = ReadInt("RetentionDays", 30, 1, 3650);
            minSecondsBetweenMessages = ReadInt("MinSecondsBetweenMessages", 10, 1, 3600);

            string rawUrl = Config["WebhookUrl"] as string;
            webhookUrl = rawUrl == null ? string.Empty : rawUrl.Trim();
            webhookEnabled = false;
            if (webhookUrl.Length > 0)
            {
                if (webhookUrl.StartsWith("https://", StringComparison.OrdinalIgnoreCase))
                {
                    webhookEnabled = true;
                }
                else
                {
                    // Never print the address itself.
                    PrintWarning("WebhookUrl must start with https://. The webhook is switched off.");
                }
            }

            LoadData();
            int removed = PurgeOld();
            if (removed > 0)
            {
                SaveData();
            }
            purgeTimer = timer.Every(21600f, PurgeTick);
        }

        private void Unload()
        {
            SaveData();
            timer.Destroy(ref purgeTimer);
            webhookUrl = string.Empty;
            webhookEnabled = false;
        }

        private int ReadInt(string key, int fallback, int min, int max)
        {
            object raw = Config[key];
            if (raw == null)
            {
                return fallback;
            }
            try
            {
                int value = Convert.ToInt32(raw);
                if (value >= min && value <= max)
                {
                    return value;
                }
            }
            catch (Exception)
            {
                // fall through to the warning below
            }
            PrintWarning($"Config key {key} is invalid, using {fallback}.");
            return fallback;
        }

        private void LoadData()
        {
            try
            {
                data = Interface.Oxide.DataFileSystem.ReadObject<StoredData>(DataName);
                if (data == null || data.LastSeen == null)
                {
                    data = new StoredData();
                }
            }
            catch (Exception ex)
            {
                // Losing last-visit times is harmless here, so start empty and say so.
                data = new StoredData();
                PrintWarning($"Could not read the data file ({ex.GetType().Name}). Starting with no records.");
            }
        }

        private void SaveData()
        {
            Interface.Oxide.DataFileSystem.WriteObject(DataName, data);
        }

        private int PurgeOld()
        {
            long cutoff = DateTime.UtcNow.AddDays(-retentionDays).Ticks;
            List<string> expired = new List<string>();
            foreach (KeyValuePair<string, long> pair in data.LastSeen)
            {
                if (pair.Value < cutoff)
                {
                    expired.Add(pair.Key);
                }
            }
            foreach (string id in expired)
            {
                data.LastSeen.Remove(id);
            }
            return expired.Count;
        }

        private void PurgeTick()
        {
            if (PurgeOld() > 0)
            {
                SaveData();
            }
        }

        // Shows only the last four characters of an id, for log lines.
        private static string Mask(string id)
        {
            if (string.IsNullOrEmpty(id) || id.Length <= 4)
            {
                return "****";
            }
            return "..." + id.Substring(id.Length - 4);
        }

        private static bool LooksLikeSteamId(string text)
        {
            if (string.IsNullOrEmpty(text) || text.Length != 17)
            {
                return false;
            }
            foreach (char c in text)
            {
                if (c < '0' || c > '9')
                {
                    return false;
                }
            }
            return true;
        }

        private void Notify(string fixedText)
        {
            if (!webhookEnabled)
            {
                return;
            }

            float now = UnityEngine.Time.realtimeSinceStartup;
            if (now - lastSend < minSecondsBetweenMessages)
            {
                return;
            }
            lastSend = now;

            // The text is a constant written by the plugin author, so it needs no JSON escaping.
            // Never put player-supplied text here without escaping it first.
            string body = "{\"content\":\"" + fixedText + "\"}";
            Dictionary<string, string> headers = new Dictionary<string, string>();
            headers["Content-Type"] = "application/json";

            webrequest.Enqueue(webhookUrl, body, (int code, string response) =>
            {
                if (code >= 200 && code < 300)
                {
                    return;
                }
                if (code == 404)
                {
                    webhookEnabled = false;
                    PrintWarning("The webhook no longer exists (status 404). It is switched off until the plugin reloads.");
                    return;
                }
                // Do not print the response. For a network failure it holds the error text,
                // and that text can include the address.
                PrintWarning($"The webhook message failed with status {code}.");
            }, this, RequestMethod.POST, headers);
        }

        private void OnPlayerConnected(BasePlayer player)
        {
            if (player == null)
            {
                return;
            }

            string id = player.UserIDString;
            long previous;
            if (data.LastSeen.TryGetValue(id, out previous))
            {
                int days = (int)(DateTime.UtcNow - new DateTime(previous, DateTimeKind.Utc)).TotalDays;
                player.ChatMessage($"Welcome back. Your last visit was {days} day(s) ago.");
            }

            data.LastSeen[id] = DateTime.UtcNow.Ticks;
            SaveData();
            Notify("A player joined the server.");
        }

        [ChatCommand("mydata")]
        private void CmdMyData(BasePlayer player, string command, string[] args)
        {
            if (player == null)
            {
                return;
            }
            long stored;
            if (data.LastSeen.TryGetValue(player.UserIDString, out stored))
            {
                string when = new DateTime(stored, DateTimeKind.Utc).ToString("yyyy-MM-dd");
                player.ChatMessage($"This server stores one thing about you: the date of your last visit ({when}). It is deleted after {retentionDays} days. Type /forgetme to delete it now.");
            }
            else
            {
                player.ChatMessage("This server stores nothing about you in this plugin.");
            }
        }

        [ChatCommand("forgetme")]
        private void CmdForgetMe(BasePlayer player, string command, string[] args)
        {
            if (player == null)
            {
                return;
            }
            if (data.LastSeen.Remove(player.UserIDString))
            {
                SaveData();
                player.ChatMessage("Your stored record was deleted.");
                Puts($"A player ({Mask(player.UserIDString)}) deleted their own record.");
            }
            else
            {
                player.ChatMessage("There was nothing to delete.");
            }
        }

        [ChatCommand("forgetplayer")]
        private void CmdForgetPlayer(BasePlayer player, string command, string[] args)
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
            if (args == null || args.Length != 1 || !LooksLikeSteamId(args[0]))
            {
                player.ChatMessage("Usage: /forgetplayer <17-digit Steam number>");
                return;
            }

            if (data.LastSeen.Remove(args[0]))
            {
                SaveData();
                player.ChatMessage("The record was deleted.");
                Puts($"Admin {Mask(player.UserIDString)} deleted the record for {Mask(args[0])}.");
            }
            else
            {
                player.ChatMessage("No record was found for that number.");
            }
        }
    }
}
```

## How the code works

**Fields and settings.** `webhookUrl` holds the address only in memory. `webhookEnabled` is false until the address passes a check. `retentionDays` says how long a record may live. `lastSend` is the time of the last webhook message, used to limit how often messages go out.

**`LoadDefaultConfig` and `Loaded`.** The default `WebhookUrl` is an empty text. A plugin that ships a real address in its default configuration publishes that address to everyone who downloads it. `Loaded()` reads the numbers through `ReadInt`, which refuses values out of range, then checks that the address starts with `https://`. If it does not, the warning says so without printing the address.

**Data.** `LoadData()` reads the saved file. Compare this with the previous lesson: there a broken file made the plugin refuse claims (fail closed), because a lost record would let people claim twice. Here a lost record only means "no welcome back message", so starting empty is acceptable. Choose the failure behaviour by asking what the loss would cost.

**`OnPlayerConnected`.** A **hook** is a method the framework calls when something happens; this one is called when a player connects. The plugin reads the old time (if any) to greet the player, writes the new time, saves, and sends a fixed message that contains no name, no number and no network address. Notice what is not stored: no name, no IP, no chat.

**Deleting.** `/mydata` tells the player what is stored, `/forgetme` deletes it, and `/forgetplayer` lets an administrator delete a record by Steam number. The number is checked to be exactly 17 digits using plain comparisons with `'0'` and `'9'`, because the library method `char.IsDigit` also accepts digits from other writing systems.

**Retention.** `PurgeOld()` builds a list of expired ids and removes them afterwards. It does not remove them during the loop, because changing a dictionary while looping over it causes an error. `PurgeTick` runs it every six hours (21600 seconds).

**Logging.** Every log line uses `Mask`, which keeps only the last four characters of an id. The plugin never prints the address, never prints the web response and never prints names or IPs.

**The web request.** `webrequest.Enqueue(...)` sends the request on a helper thread and runs the callback on the main thread. The callback receives a status code and the text of the response. A code in the 200s is success. Discord documents that a webhook returns 204 (no content) on success and that a missing webhook (404) should not be used again, so the plugin switches itself off on 404.

## Expected behavior

If the plugin loads you should see:

- No webhook activity while `WebhookUrl` is empty.
- On your first join: no greeting, and a new line in `oxide/data/PrivacyLog.json`.
- On later joins: a "welcome back" chat message.
- `/mydata` printing the date of your last visit, and `/forgetme` removing the record.
- `/forgetplayer` printing the "no permission" message for a player without `privacylog.admin`, and the usage line for any input that is not exactly 17 digits.
- With a valid webhook address, one short message per join in the Discord channel, at most one per ten seconds, with no player information in it.
- A warning that does not contain the address if the address is not `https://`.

## Common mistakes

- **Pasting the real address into the `.cs` file.** The source is copied, uploaded and shared. Keep the address in the configuration file and leave the default empty.
- **Printing a configuration object while debugging.** `Puts(Config["WebhookUrl"])` writes the secret into the console, into the log files and possibly into screenshots.
- **Posting the whole configuration file in a support request.** Remove or blank every secret first.
- **Logging "player X (name, id, IP) joined" by default.** It feels useful, but the log file then holds data you must protect and eventually delete.
- **Keeping data for ever on the chance it is needed.** Without a retention rule the file only grows.
- **Writing player text straight into a JSON body.** A quotation mark or backslash in a player's name breaks the message, and the plugin author is responsible for escaping. The example sends only constant text to avoid this.
- **Forgetting that backups hold the data too.** A deletion from the live file does not reach older backups (see the lesson on backups, [Backups, rollback and safe updates](Academy-L095-Backups-rollback-and-safe-updates)).

## Troubleshooting

| Symptom | Likely cause and fix |
| --- | --- |
| No message arrives in Discord | The address is empty, not `https://`, or switched off after a 404. Read the console warning. |
| Warning "failed with status 0" | A network failure or timeout. Status 0 means no HTTP answer arrived. Check the server's internet connection. |
| Warning "failed with status 429" | Discord is limiting requests. Raise `MinSecondsBetweenMessages`. |
| Warning "status 401" or "403" | The address is wrong or was revoked. Create a new webhook and replace it in the configuration file. |
| Data file keeps its old records | `RetentionDays` is larger than you think, or the purge has not run yet. It runs at load and every six hours. |
| `/forgetplayer` always says usage | The argument must be exactly 17 digits with no spaces or letters. |

## Security considerations

**Secrets in configuration.** Naive: the address as a constant in the source.

*Fragment, not a complete file:*

```csharp
private const string Webhook = "<the real webhook address pasted here>";
```

This is unsafe because the source is shared, posted for help and sometimes published on a plugin site. Safe: an empty default in configuration, filled by the owner on their own server, and a `.gitignore` entry so the file never enters version control. A webhook leaked once must be replaced at the provider. Deleting it from a file does not make it secret again. Replace it, then update your configuration.

**Secrets in logs.** Naive:

*Fragment, not a complete file:*

```csharp
Puts($"Sending to {webhookUrl}: {body}");
webrequest.Enqueue(webhookUrl, body, (code, response) => Puts($"Reply: {code} {response}"), this, RequestMethod.POST);
```

Unsafe because both lines can place the address in the console log, and for a failed request the response text is an exception message that may repeat the address. Safe: log the outcome (status code), not the input and not the response. When you must show something, show a mask such as the last four characters.

**Where the secret travels.** The address is the only credential, and it is sent with every request. The Oxide web request library, as read in the develop branch, accepts all certificates, which means a person who can sit on the network path between your server and the service could read and copy it. Reduce the damage: use one webhook per purpose, point it at a low-value channel, give it a name you can recognise, and know how to replace it. Never send a credential that can do serious damage through this library.

**API keys for other services.** The same rules hold: configuration only, one key per purpose, the smallest rights the service offers, replace on any doubt. Do not put keys in lang files, chat messages, data files that are backed up to many places, or the plugin name.

**Secrets in backups and exports.** The installer's own operations guide says a backup is a private copy and should be stored privately. Plugin configuration inside a backup can hold webhook addresses and keys, so treat it the same way.

**Personal data.** Naive: log every connection with name, number and network address, "for security", and never delete it. Why unsafe: the file is personal data; if it leaks, players are exposed. If you cannot say why you need each item, you do not need it. Safe: store only the items the feature needs, say what they are, set a retention period, and give players a way to see and delete their record, as the example does.

**Data minimisation checklist.**

1. Write one sentence per stored item: "I store X so that Y".
2. If Y can be done without X, drop X.
3. Prefer storing a time or a count over storing a name or a message.
4. Never store the network address unless you can explain why you cannot do without it.
5. Never send player data to a service you do not control unless the player knows. A plugin that quietly sends player data to an outside server is unacceptable on any plugin site and may break laws. The uMod approval guide the Academy read does not list data collection by name, so reviewer behaviour on this is not confirmed; do not rely on that gap.

**Deletion requests.** If a player asks you to delete data you hold about them, a sensible procedure is:

1. Make sure the request is from the account owner. The strongest proof is that they type a command (such as `/forgetme`) from that account in game, since only the account owner can do that.
2. List every place the data lives: plugin data files, logs, backups, outside services.
3. Delete from the live data and from logs you control. Record that you did, with the date, but do not record the data you deleted.
4. Say plainly what you cannot delete at once (older backups) and when those expire (your backup retention rule).
5. Never promise a legal outcome you cannot guarantee.

General information on what counts as personal data, minimisation, breach notice and the right to erasure is on the European Commission's and gdpr.eu's pages in Further reading. The gdpr.eu site is informational and is not an authority.

**Reporting problems.** If you find a leaked credential in someone else's plugin or configuration, tell the owner privately. The installer's security policy asks reporters not to post credentials or personal server data publicly. Follow the same rule.

## Performance considerations

`SaveData()` writes the data file on every join. That is fine for a few hundred players a day. On a very busy server, write at most every few minutes and in `Unload`, and accept that a crash can lose the last few minutes of last-visit times. The purge runs over every record, so it is cheap while the file holds thousands of entries and slow if it holds millions, which is another reason to keep little data and delete it.

Web requests are not free: each one allocates, starts a worker thread and queues a callback onto the main thread. The `lastSend` limit stops a burst of joins from turning into a burst of requests, and it keeps you inside Discord's own limits, which are per webhook and are returned in response headers. Do not hard-code Discord's limit numbers; handle a 429 answer by waiting.

Logging has a cost too. A log line per event on a hot hook (see [Performance and memory management](Academy-L094-Performance-and-memory-management)) fills the disk and slows the main thread. Minimal logging is both a privacy habit and a performance habit.

## Practice exercises

1. Easy: change `RetentionDays` to 1 in the configuration, reload the plugin and explain, without joining, what happens to a record from three days ago.
2. Easy: write down, for each of these, whether it is a secret: a webhook address, a server name, a player's Steam number shown on their public profile, an RCON password, the plugin's version number.
3. Medium: add a configuration switch `NotifyWebhook` (true or false) and make `Notify` do nothing when it is false.
4. Medium: rewrite this log line so it is safe: `Puts($"{player.displayName} ({player.UserIDString}) joined from {ip}");`.
5. Hard: write a short privacy note (six to ten lines) for your own server that states what each of your plugins stores, why, for how long, and how to delete it.

## Exercise solutions

<details>
<summary>Solution 1</summary>

At load, `PurgeOld()` computes a cutoff of "now minus one day" and removes every record older than that, so the three-day-old record is deleted and the data file is saved because the removed count is above zero. The check runs again every six hours.

</details>


<details>
<summary>Solution 2</summary>

Secrets: the webhook address (anyone holding it can post) and the RCON password (it grants control). Not secrets: the server name (public by design) and the plugin version (public). The Steam number on a public profile is not secret, but it is still personal data, because it identifies a person. "Not secret" and "no care needed" are different things.

</details>


<details>
<summary>Solution 3</summary>

Read it in `Loaded()` with `Config["NotifyWebhook"]`, for example `bool notify = Config["NotifyWebhook"] is bool && (bool)Config["NotifyWebhook"];`, store it in a field, add the key with `true` in `LoadDefaultConfig`, and begin `Notify` with `if (!webhookEnabled || !notify) return;`. A missing key should mean "off", which is the safer default.

</details>


<details>
<summary>Solution 4</summary>

For example: `Puts($"A player ({Mask(player.UserIDString)}) joined.");`. It drops the name and the network address, which are not needed to diagnose a join, and masks the number. If you need to link a log line to a person during an investigation, keep the full number in the data file where the retention rule applies, not in free-text logs.

</details>


<details>
<summary>Solution 5</summary>

A good note covers: what each plugin stores (for PrivacyLog: the date of a player's last visit), why (the welcome-back message), how long (30 days), how to see it (`/mydata`), how to delete it (`/forgetme`, or ask an administrator), and where backups fit ("copies older than N days are removed on a schedule"). It should be plain and short enough that a player reads it.

</details>


## Knowledge check

**Question:** Where should a Discord webhook address be stored?

- As a constant in the plugin source
- In the plugin's configuration file, with an empty default in the plugin
- In a chat message to the other administrators
- In the plugin's description attribute

<details>
<summary>Show the answer</summary>

**Answer:** In the plugin's configuration file, with an empty default in the plugin

The source is shared and published, while the configuration file stays on the owner's server and can be kept out of version control.

</details>


**Question:** A web request to your webhook fails with status 0. What should the callback log?

- The full response text, to help debugging
- The address and the body
- A short message with the status code only

<details>
<summary>Show the answer</summary>

**Answer:** A short message with the status code only

For a network failure the response text is the exception message, which can contain the address, so logging only the code keeps the secret out of the logs.

</details>


**Question:** Which design follows data minimisation best?

- Store name, Steam number and IP on every join, in case it is useful later
- Store only the last-visit time that the welcome-back feature needs, and delete it after a set period
- Store everything and rely on players not asking
- Store nothing but print everything to the log

<details>
<summary>Show the answer</summary>

**Answer:** Store only the last-visit time that the welcome-back feature needs, and delete it after a set period

Each stored item needs a stated purpose, and the safest data is the data you never collected.

</details>


**Question:** A player asks you to delete their data. What is a good first step?

- Delete the whole data file for everyone
- Ignore it unless they are an administrator
- Confirm the request comes from the account owner, then list every place the data lives

<details>
<summary>Show the answer</summary>

**Answer:** Confirm the request comes from the account owner, then list every place the data lives

Deleting the wrong record helps nobody, and you cannot delete what you have not located, including logs and backups.

</details>


## Further reading

- [Discord webhook resource](https://docs.discord.com/developers/resources/webhook): shows that the address contains the token that is the only credential.
- [Discord rate limits](https://docs.discord.com/developers/topics/rate-limits): why a plugin should handle a 429 answer and avoid bursts.
- [Oxide web requests guide](https://github.com/OxideMod/Oxide.Docs/tree/main/docs/guides/developers/webrequests.md): the callback signature and the default timeout.
- [European Commission: what is personal data](https://commission.europa.eu/law/law-topic/data-protection/reform/what-personal-data_en): the definition, with IP addresses given as an example.
- [gdpr.eu: what is the GDPR](https://gdpr.eu/what-is-gdpr/): an informational summary of minimisation, security, breach notice and erasure rights.
- [Carbon Vault](https://carbonmod.gg/devs/features/vault): Carbon's encrypted storage for secret strings.


---

← [L092 Secure commands and permissions](Academy-L092-Secure-commands-and-permissions) | [L094 Performance and memory management](Academy-L094-Performance-and-memory-management) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
