[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L086 Discord webhook integrations

| | |
| --- | --- |
| Module | 10 · Advanced development |
| Level | Advanced |
| Time | About 45 minutes |
| Framework | Oxide |

**What you will learn**

- Explain what a webhook is and why its URL is a credential
- Build the JSON body safely and respect the 2000-character limit
- Use a bounded queue with backoff so a slow or failing Discord never harms the server
- Handle the status codes 204, 429, 404 and 0 correctly

**Before you start**

- [L085 HTTP requests and external APIs](Academy-L085-HTTP-requests-and-external-APIs)
- [L083 Timers and scheduled tasks](Academy-L083-Timers-and-scheduled-tasks)
- [L056 Reading and saving settings](Academy-L056-Reading-and-saving-settings)


## In plain English

Discord is a chat service many server communities use. A **webhook** is a special web address that belongs to one channel in Discord. When a program sends a message to that address, Discord posts the message into the channel. No bot account and no login is needed: the address itself is the key. That is convenient, and it is also the biggest danger in this lesson.

A Discord webhook address looks like `https://<discord host>/.../webhooks/<id>/<token>`: a numeric id followed by a long random **token**. The Discord documentation describes the call as `POST /webhooks/{webhook.id}/{webhook.token}`. Anyone who holds that whole address can post to your channel as the webhook, and nothing else is required. The Discord page does not use the word "secret", but the mechanism makes the conclusion plain: **treat the webhook URL like a password**. The Academy rules for this lesson follow from that:

- Keep it only in the plugin's configuration file on the server.
- Never write it into source code you share, never print it with `Puts`, never paste it in chat, in a bug report, in a screenshot or in a published example configuration.
- If it ever leaks, delete the webhook in Discord and create a new one. Rotating it is the only cure, because a leaked address cannot be made private again.

A second problem is volume. A busy Rust server produces many events a minute. Discord limits how fast one webhook can post, and if you exceed it Discord answers with a "slow down" message (HTTP code 429) that tells you how many seconds to wait. A plugin that fires one request per event will be throttled, may lose messages and, if it keeps hammering, may get the server's address restricted. So a good integration puts messages into a **queue** (a waiting line: first in, first out), sends them one at a time at a gentle pace, and gives up politely when the line gets too long.

You will build exactly that: a plugin called `DiscordAlerts` that announces player joins and leaves. It is the teaching version of the [Discord notifications project](Academy-P27-Discord-notifications). (A different, simpler project, [Discord information](Academy-P05-Discord-information), only shows a Discord invite link to players inside the game and sends nothing outward. Do not confuse the two: this lesson is about the server sending messages out.)

## Compatibility and framework notes

This lesson targets **Oxide and Carbon** using Oxide-style source (`namespace Oxide.Plugins`, `RustPlugin`). Carbon loads Oxide-style source plugins and has the same `webrequest.Enqueue` signature, so the code is expected to compile on both; this has not been run on either.

Facts used here and where they come from:

- Execute call: `POST /webhooks/{webhook.id}/{webhook.token}`, no bot user and no authorisation header. Optional query parameters are `wait`, `thread_id` and `with_components`. Without `wait` Discord answers `204 No Content`.
- The body must contain at least one of `content`, `embeds`, `components`, `file` or `poll`. `content` is limited to 2000 characters. `{"content": "text"}` is the minimal form.
- Rate-limit answers carry the headers `X-RateLimit-Limit`, `-Remaining`, `-Reset`, `-Reset-After` and `-Bucket`. A 429 body contains `message`, `retry_after` (seconds, a decimal number) and `global`. Discord advises against hard-coding limits. Webhooks are limited per webhook id plus token. A repeated stream of invalid requests can get an IP restricted, and a 404 answer means the webhook is gone and must not be used again.
- Oxide `webrequest` callbacks run on the main thread, a network failure gives code 0, and Oxide accepts all TLS certificates (see the Security section).

> **Unverified:** The source review did not confirm whether Discord requires a `Content-Type: application/json` header on the call or what status the `wait` mode returns. The example sends the header, which is normal for JSON, and does not use `wait`. Check the Discord page before relying on either detail.

> **Unverified:** Whether Carbon cancels a plugin's timers when it unloads was not confirmed, and neither was whether the Oxide handle type `Timer` compiles as a field type on Carbon (where the library type is called `TimerInstance`). The example destroys its own timer in `Unload` so it does not depend on either framework doing it; confirm the type name in your IDE if you target Carbon.

> **Unverified:** Game members such as `BasePlayer` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

> **Unverified:** Discord's mention-suppression options for messages were not reviewed, so the example removes the `@` character from player names itself.

## Step by step

#### Step 1: Create the webhook in Discord

You need the right to manage a channel on your Discord server. The channel's settings contain an area for integrations or webhooks where you can create one and copy its address. The exact menu names change over time and were not part of the sources used for this course, so follow Discord's own help. Create the webhook in a **private staff channel** while testing.

Copy the address but do not paste it anywhere except the plugin's configuration file in step 4.

#### Step 2: Create the plugin file

Windows (PowerShell), Oxide server:

```powershell
Set-Location "C:\rustserver\oxide\plugins"
notepad DiscordAlerts.cs
```

Ubuntu (bash), Oxide server:

```bash
cd ~/rustserver/oxide/plugins
nano DiscordAlerts.cs
```

On Carbon use the `carbon/plugins` folder instead. Paste the complete example below and save.

#### Step 3: Let the plugin write its configuration

When it loads, the plugin creates `oxide/config/DiscordAlerts.json` (Carbon: `carbon/configs/DiscordAlerts.json`) with an empty `WebhookUrl`. It warns you in the console that nothing will be sent until you fill it in.

#### Step 4: Put the address into the configuration only

Open the configuration file in an editor. Set `WebhookUrl` to the address you copied. Keep the file out of version control and out of backups you share. If you use Git (see [Git and version control](Academy-L024-Git-and-version-control)), add the configuration folder to `.gitignore`.

Reload: `oxide.reload DiscordAlerts` (Oxide) or `c.reload DiscordAlerts` (Carbon).

#### Step 5: Grant the test permission and send a test message

Grant `discordalerts.admin` to yourself (see [Granting and revoking permissions](Academy-L046-Granting-and-revoking-permissions)). In game, type `/discordtest`. Then join and leave with a second account to see the join and leave messages.

#### Step 6: Plan what to do if the address leaks

Write down now: delete the webhook in Discord, create another, update the configuration, reload. That is the entire recovery, and it takes a minute if you are prepared.

## Complete example

Framework: Oxide-style, source-reviewed only: not compiled, not executed, not runtime-qualified.

**DiscordAlerts.cs** (complete file)

```csharp
using System;
using System.Collections.Generic;
using Newtonsoft.Json;
using Oxide.Core.Libraries;

namespace Oxide.Plugins
{
    [Info("DiscordAlerts", "WildCat Studio", "1.0.0")]
    [Description("Sends join and leave notices to a Discord webhook through a bounded queue.")]
    public class DiscordAlerts : RustPlugin
    {
        private const string AdminPermission = "discordalerts.admin";
        private const int MaxMessageLength = 1900;

        private Configuration config;
        private readonly Queue<string> pending = new Queue<string>();
        private Timer pumpTimer;
        private bool sending;
        private bool disabled;
        private int failures;
        private int droppedCount;
        private DateTime nextSendUtc = DateTime.MinValue;

        private class Configuration
        {
            [JsonProperty("WebhookUrl (secret: never share this file)")]
            public string WebhookUrl = "";

            [JsonProperty("Announce joins and leaves")]
            public bool AnnounceConnections = true;

            [JsonProperty("Maximum queued messages")]
            public int MaxQueue = 50;

            [JsonProperty("Seconds between sends")]
            public float SendIntervalSeconds = 2f;

            [JsonProperty("Request timeout seconds")]
            public float TimeoutSeconds = 10f;
        }

        protected override void LoadDefaultConfig()
        {
            config = new Configuration();
        }

        protected override void LoadConfig()
        {
            base.LoadConfig();
            try
            {
                config = Config.ReadObject<Configuration>();
                if (config == null)
                {
                    throw new Exception("empty");
                }
            }
            catch (Exception)
            {
                PrintWarning("Configuration could not be read. Using defaults.");
                LoadDefaultConfig();
            }
            if (config.MaxQueue < 1) config.MaxQueue = 1;
            if (config.MaxQueue > 500) config.MaxQueue = 500;
            if (config.SendIntervalSeconds < 1f) config.SendIntervalSeconds = 1f;
            if (config.TimeoutSeconds < 1f) config.TimeoutSeconds = 1f;
            SaveConfig();
        }

        protected override void SaveConfig()
        {
            Config.WriteObject(config, true);
        }

        private void Init()
        {
            permission.RegisterPermission(AdminPermission, this);
        }

        private void OnServerInitialized()
        {
            if (!IsUrlUsable(config.WebhookUrl))
            {
                PrintWarning("No usable webhook address is configured. Nothing will be sent.");
                return;
            }
            pumpTimer = timer.Every(1f, Pump);
        }

        private void Unload()
        {
            if (pumpTimer != null)
            {
                pumpTimer.Destroy();
                pumpTimer = null;
            }
            pending.Clear();
        }

        private void OnPlayerConnected(BasePlayer player)
        {
            if (config.AnnounceConnections)
            {
                Enqueue("Joined: " + CleanName(player.displayName));
            }
        }

        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            if (config.AnnounceConnections)
            {
                Enqueue("Left: " + CleanName(player.displayName));
            }
        }

        [ChatCommand("discordtest")]
        private void CmdTest(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, AdminPermission))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }
            Enqueue("Test message from the server.");
            player.ChatMessage("Test message queued. Queue length: " + pending.Count);
        }

        private bool IsUrlUsable(string url)
        {
            return !string.IsNullOrEmpty(url)
                && url.StartsWith("https://")
                && url.Contains("/webhooks/");
        }

        private string CleanName(string name)
        {
            if (string.IsNullOrEmpty(name))
            {
                return "unknown";
            }
            string clean = name.Replace("@", "").Replace("`", "'").Replace("\n", " ").Replace("\r", " ");
            if (clean.Length > 40)
            {
                clean = clean.Substring(0, 40);
            }
            return clean;
        }

        private void Enqueue(string text)
        {
            if (disabled || !IsUrlUsable(config.WebhookUrl))
            {
                return;
            }
            if (text.Length > MaxMessageLength)
            {
                text = text.Substring(0, MaxMessageLength);
            }
            if (pending.Count >= config.MaxQueue)
            {
                droppedCount++;
                return;
            }
            pending.Enqueue(text);
        }

        private void Pump()
        {
            if (disabled || sending || pending.Count == 0)
            {
                return;
            }
            if (DateTime.UtcNow < nextSendUtc)
            {
                return;
            }

            string text = pending.Peek();
            string body = JsonConvert.SerializeObject(new Dictionary<string, object> { { "content", text } });
            Dictionary<string, string> headers = new Dictionary<string, string>();
            headers["Content-Type"] = "application/json";

            sending = true;
            webrequest.Enqueue(
                config.WebhookUrl,
                body,
                (code, response) => OnSendFinished(code, response),
                this,
                RequestMethod.POST,
                headers,
                config.TimeoutSeconds);
        }

        private void OnSendFinished(int code, string response)
        {
            sending = false;
            double waitSeconds = config.SendIntervalSeconds;

            if (code == 204 || code == 200)
            {
                if (pending.Count > 0)
                {
                    pending.Dequeue();
                }
                failures = 0;
                if (droppedCount > 0)
                {
                    int dropped = droppedCount;
                    droppedCount = 0;
                    Enqueue("(" + dropped + " messages were dropped because the queue was full.)");
                }
            }
            else if (code == 429)
            {
                waitSeconds = ReadRetryAfter(response);
                PrintWarning("Discord asked us to slow down. Waiting " + waitSeconds + " seconds.");
            }
            else if (code == 404)
            {
                disabled = true;
                pending.Clear();
                PrintWarning("Discord reports the webhook no longer exists. Sending is turned off until you fix the configuration and reload.");
            }
            else if (code == 0 || code >= 500)
            {
                failures++;
                waitSeconds = Math.Min(300.0, config.SendIntervalSeconds * Math.Pow(2.0, failures));
                PrintWarning("Send failed (code " + code + "). Retrying in " + Math.Round(waitSeconds) + " seconds.");
                if (failures >= 8 && pending.Count > 0)
                {
                    pending.Dequeue();
                    failures = 0;
                }
            }
            else
            {
                if (pending.Count > 0)
                {
                    pending.Dequeue();
                }
                PrintWarning("Discord rejected a message (code " + code + "). It was dropped.");
            }

            nextSendUtc = DateTime.UtcNow.AddSeconds(waitSeconds);
        }

        private double ReadRetryAfter(string response)
        {
            double fallback = 5.0;
            try
            {
                if (string.IsNullOrEmpty(response) || response.Length > 5000)
                {
                    return fallback;
                }
                Dictionary<string, object> reply = JsonConvert.DeserializeObject<Dictionary<string, object>>(response);
                object value;
                if (reply != null && reply.TryGetValue("retry_after", out value) && value != null)
                {
                    double seconds = Convert.ToDouble(value);
                    if (seconds > 0.0 && seconds < 600.0)
                    {
                        return seconds + 0.5;
                    }
                }
            }
            catch (Exception)
            {
            }
            return fallback;
        }
    }
}
```

## How the code works

**Configuration.** The nested `Configuration` class holds the webhook address and the limits. The key name for the address says "secret" so that anyone who opens the file is reminded. `LoadConfig` reads it in a `try`/`catch`, clamps the numbers to sensible ranges (a queue of a million entries would be a memory problem; a send interval of zero would defeat the purpose) and saves. The address itself is never printed.

**Starting up.** `Init` registers the permission `discordalerts.admin`. `OnServerInitialized` checks the address with `IsUrlUsable`: it must start with `https://` and contain `/webhooks/`. If not, the plugin warns and creates no timer, so a server without a webhook pays no cost. Otherwise `timer.Every(1f, Pump)` calls `Pump` once a second; this uses the plugin timer library from [Timers and scheduled tasks](Academy-L083-Timers-and-scheduled-tasks).

**Producing messages.** The hooks `OnPlayerConnected(BasePlayer)` and `OnPlayerDisconnected(BasePlayer, string)` do almost nothing: they build a short text and call `Enqueue`. Hooks must stay quick because they run on the main thread. `CleanName` shortens the display name to 40 characters and removes `@`, backticks and line breaks, because the name is typed by a player and could otherwise ping everyone in your channel or fake extra lines.

**The queue.** `Enqueue` refuses messages when sending is disabled, truncates to 1900 characters (under Discord's 2000-character limit for `content`), and when the queue already holds `MaxQueue` messages it counts a drop instead of growing. The queue is bounded: a flood of events costs a counter, not memory.

**The pump.** `Pump` returns at once if sending is disabled, a request is already in flight, the queue is empty or a wait period has not ended. Otherwise it peeks at (does not remove) the first message, builds the body with `JsonConvert.SerializeObject` on a dictionary so quotation marks in the text are escaped correctly, adds the content-type header and calls `webrequest.Enqueue` with method POST. Only one request is ever in flight.

**Handling the answer.** `OnSendFinished` decides what to do from the code. 204 (or 200) means success: remove the message, reset the failure counter and, if messages were dropped, queue one summary line. 429 means wait for the time Discord names: `ReadRetryAfter` parses the `retry_after` number defensively and falls back to five seconds if anything is odd. 404 means the webhook is gone, so the plugin turns itself off rather than keep hitting a dead address. Code 0 or a 5xx server error means a failure: the wait doubles with each consecutive failure (this is **exponential backoff**) up to five minutes, and after eight failures the stuck message is dropped so the queue cannot jam forever. Any other code (a 400, for example) means Discord rejected that message, so it is dropped.

**Never logging the address.** The warnings print the code and the wait time, never the URL and never the response text of a failed call. A failed call with code 0 returns exception text as its response, and that text could contain the address.

**Unload.** `Unload` destroys the timer and empties the queue. Oxide also aborts requests owned by an unloading plugin.

## Expected behavior

If the plugin loads with an empty address, you should see one warning in the console and nothing else. With a valid address, `/discordtest` as a permitted player should answer "Test message queued", and within a few seconds the channel should show the line "Test message from the server." A join should produce "Joined: <name>" and a disconnect "Left: <name>". If Discord is unreachable, the console should show retry warnings with growing waits and no spam. If you delete the webhook in Discord, you should see a single warning that it no longer exists and no further sends until you reload. No message should ever contain the webhook address.

## Common mistakes

- **Pasting the webhook address into the source file or into chat.** This puts the key in a file you may share. Fix: keep it only in the configuration file, rotate it if it was shared.
- **Posting the configuration file in a support request.** Remove the address first, or better, create a new webhook afterwards.
- **One request per event with no queue.** Symptom: missing messages and 429 answers. Fix: queue and pace as above.
- **Building JSON by gluing strings.** A name containing a quotation mark breaks the body. Fix: `JsonConvert.SerializeObject`.
- **Messages longer than 2000 characters.** Discord rejects them. Fix: truncate before queueing.
- **Ignoring the status code.** Treating every reply as success hides a deleted webhook or a throttle.
- **Retrying forever at full speed.** Without backoff a short outage turns into a flood.
- **Logging `response` for failures.** Code 0 puts exception text there; it may include the address.
- **Class declaration on two lines, or file name differing from class name.** The plugin will not load.

## Troubleshooting

| Symptom | Likely cause | What to do |
| --- | --- | --- |
| Warning "No usable webhook address" | Empty, not `https://`, or missing `/webhooks/` | Recopy the address into the config, reload |
| "Send failed (code 0)" repeatedly | No internet from the server, DNS problem, firewall, or Discord unreachable | Check connectivity from the server's machine; the backoff will keep it quiet |
| "rejected a message (code 400)" | Body Discord does not accept (empty content, wrong format) | Check that content is not empty; confirm header details on the Discord page |
| "slow down" warnings often | You queue faster than the webhook allows | Raise `Seconds between sends`, reduce what you announce |
| "webhook no longer exists" | Webhook was deleted or the address is wrong | Create a new webhook, update the config, reload |
| No messages and no warnings | Plugin not loaded, `Announce joins and leaves` is false, or permission missing for the test | Look for the plugin's load message in the console; check the configuration and the permission |
| Names show strangely | Control characters or very long names | Already trimmed by `CleanName`; extend it if you need more |

Use [Reading logs and the console while developing](Academy-L103-Reading-logs-and-the-console-while-developing) for the next step if the console shows an exception.

## Security considerations

#### Secrets

The naive way to ship a plugin like this:

*Fragment, not a complete file:*

```csharp
// UNSAFE: the webhook address is part of the source code.
// (GetPlayerIpAddress stands for any way of reading the player's network address.)
private const string Url = "https://<host>/.../webhooks/123456/abcdef...";

private void OnPlayerConnected(BasePlayer player)
{
    Puts("Sending to " + Url + " for " + player.displayName + " at " + GetPlayerIpAddress(player));
    webrequest.Enqueue(Url, "{\"content\":\"" + player.displayName + "\"}", (c, r) => { }, this, RequestMethod.POST);
}
```

This is unsafe in five ways. The key is in a file that gets copied, uploaded and published. It is printed to the console log, which people paste into forums. It prints the player's network address, which is private data and must never leave the server in logs or messages. The JSON is built by string joining, so a player named with a quotation mark or backslash can break or reshape the body. The reply is thrown away, so a deleted webhook or a throttle is never noticed. The safer version is the complete example: the address lives in configuration, the body is serialised, only the display name goes out, the status is handled.

#### Player-controlled text

Display names and chat messages are typed by players. They can contain `@everyone`-style mentions, extra lines, or very long strings. Clean and shorten them before they are placed in an outbound message, and never forward private whispers or admin-only data to a channel that more people can read than the original audience.

#### Privacy

Do not send IP addresses, Steam ids paired with real names, positions of bases or any data you would not announce publicly in the channel. Ask who can read the channel: a leaked invitation turns a "private" staff channel into a public one. See [Credentials and player privacy](Academy-L093-Credentials-and-player-privacy).

#### Transport

The Oxide library accepts all TLS certificates, so a person who controls part of the network path could in principle read or alter requests and read the webhook address in transit. The source review flags this as true of the `develop` branch; check the build you run. Practical advice: webhooks are low-value (one channel), so rotate promptly if you suspect interception, and do not reuse the technique for secrets that grant wider access.

#### Abuse of the integration

Because the server posts on behalf of players' actions, a griefer can try to generate events deliberately (rapid reconnects). The bounded queue, the pacing and the drop counter mean the worst outcome is some dropped lines rather than a flooded channel or a restricted server address.

## Performance considerations

- Hooks only queue text; no network call happens inside a hook.
- One request at a time, at most one every two seconds by default. Discord's published limits are not hard-coded because Discord advises against it; the plugin reacts to 429 instead.
- Memory is bounded by `MaxQueue` (default 50, clamped to 500) and each text is at most 1900 characters.
- `timer.Every` with a one-second interval is cheap, but the example creates it only when a usable address exists and destroys it in `Unload`.
- The callbacks run on the main thread, so they do no heavy work; the largest job is parsing a tiny 429 body, capped at 5000 characters.
- Do not subscribe to hot hooks (per-hit, per-tick) for notifications. If you need combat summaries, count events and send a periodic summary instead.

## Practice exercises

1. **Read the codes.** List which status code makes the plugin wait for a time Discord names, which turns it off, and which retries with backoff.
2. **Add a startup message.** Send "Server started." once from `OnServerInitialized` after the timer has started, and explain why it uses the queue instead of calling the web request directly.
3. **Make it configurable.** Add a configuration text `MessagePrefix` (default empty) and place it in front of every message, keeping the total under 1900 characters.
4. **Death summary.** Count player deaths in a counter (you will need a hook from [Death and respawning](Academy-L039-Death-and-respawning)) and, every five minutes from a timer, enqueue one line with the total instead of one line per death.
5. **Leak drill.** Write a short checklist (five lines) for your community staff to follow when a webhook address is posted publicly by accident.

## Exercise solutions

<details>
<summary>Solution 1</summary>

429 makes the plugin read `retry_after` and wait for that time. 404 sets `disabled` and clears the queue (the webhook no longer exists). Code 0 and 5xx retry with exponential backoff. Other codes such as 400 drop that message.

</details>


<details>
<summary>Solution 2</summary>

At the end of `OnServerInitialized`, after `pumpTimer = timer.Every(1f, Pump);`, add `Enqueue("Server started.");`. Using `Enqueue` keeps the single-request, paced, bounded path, so the message gets the same backoff and 429 handling as everything else. A direct web request would bypass those protections.

</details>


<details>
<summary>Solution 3</summary>

Add `[JsonProperty("Message prefix")] public string MessagePrefix = "";` to `Configuration`. In `Enqueue` change `text` to `config.MessagePrefix + text` before the length check, so the truncation covers the prefix too. Existing configuration files gain the new key when saved by `LoadConfig`.

</details>


<details>
<summary>Solution 4</summary>

Keep `private int deathCount;`. In the death hook increment it. In `OnServerInitialized` add `timer.Every(300f, () => { Enqueue("Deaths in the last 5 minutes: " + deathCount); deathCount = 0; });` and store the timer so `Unload` destroys it. Counting is cheap; sending one message per death would hit the rate limits on a busy server.

</details>


<details>
<summary>Solution 5</summary>

1) Delete the webhook in Discord now. 2) Create a new webhook. 3) Paste the new address only into the configuration file and reload. 4) Delete the public post or ask a moderator to remove it, and check where else the old address appeared (logs, screenshots, backups). 5) Note the incident and who may handle webhook settings in future.

</details>


## Knowledge check

**Question:** Why must a Discord webhook URL be treated like a password?

- Because it contains the server's IP address
- Because the token inside it is the only credential, so anyone with the URL can post to the channel
- Because Discord blocks the server if the URL is shown
- Because it expires after one message

<details>
<summary>Show the answer</summary>

**Answer:** Because the token inside it is the only credential, so anyone with the URL can post to the channel

The execute call needs no further authentication. If the URL leaks, delete the webhook and create a new one.

</details>


**Question:** What should a plugin do when Discord answers 429?

- Immediately resend the same message
- Delete the webhook
- Wait for the `retry_after` time (with a safe fallback) and then continue
- Turn off the server

<details>
<summary>Show the answer</summary>

**Answer:** Wait for the `retry_after` time (with a safe fallback) and then continue

A 429 body carries `retry_after` in seconds. Resending at once only prolongs the throttle and risks a restriction.

</details>


**Question:** Which status code means the webhook should not be used again?

- 204
- 429
- 404
- 0

<details>
<summary>Show the answer</summary>

**Answer:** 404

A 404 answer means the webhook does not exist any more. Code 0 is a network failure and is retried with backoff.

</details>


**Question:** Why does the example build the body with `JsonConvert.SerializeObject`?

- It is faster than a string
- It escapes quotation marks and backslashes, so player-controlled text cannot break the JSON
- Discord requires that class
- It encrypts the message

<details>
<summary>Show the answer</summary>

**Answer:** It escapes quotation marks and backslashes, so player-controlled text cannot break the JSON

Joining strings by hand lets special characters in a player name change the structure of the JSON.

</details>


## Further reading

- [Discord webhook resource](https://docs.discord.com/developers/resources/webhook): the execute call, body fields, the 2000-character limit and query parameters.
- [Discord rate limits](https://docs.discord.com/developers/topics/rate-limits): headers, the 429 body, global limits and the advice not to hard-code limits.
- [Oxide web requests guide](https://github.com/OxideMod/Oxide.Docs/tree/main/docs/guides/developers/webrequests.md): the callback and timeout behaviour used here.
- [Oxide.Core WebRequests.cs source](https://github.com/OxideMod/Oxide.Core/blob/develop/src/Libraries/WebRequests.cs): code 0 on failure, main-thread callbacks and the certificate behaviour.
- [Oxide timers guide](https://github.com/OxideMod/Oxide.Docs/tree/main/docs/guides/developers/timers.md): `timer.Every` and destroying timers.


---

← [L085 HTTP requests and external APIs](Academy-L085-HTTP-requests-and-external-APIs) | [L087 Database integration](Academy-L087-Database-integration) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
