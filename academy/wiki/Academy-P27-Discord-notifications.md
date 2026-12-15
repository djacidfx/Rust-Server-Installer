[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# P27 Discord notifications

Level: Advanced · Framework: Oxide RustPlugin (Carbon runs Oxide-style plugins; not verified by this project)


## Overview

DiscordNotifier posts short messages to a Discord channel when something happens on the server: the server starts, a new map is generated, a player joins or leaves. It is a worked example of calling an outside web service safely: the secret lives only in the configuration file, the plugin does nothing while it is empty, messages wait in a limited queue, and Discord's rate-limit answers are respected. Read [lesson L085](Academy-L085-HTTP-requests-and-external-APIs), [lesson L086](Academy-L086-Discord-webhook-integrations) and [lesson L093](Academy-L093-Credentials-and-player-privacy) first.

## Features

- Four configurable events, each with a switch and a text template.
- Messages contain counts only. No player names, Steam ids or IP addresses are ever sent.
- Bounded queue: when it is full the oldest message is dropped.
- One request at a time with a pause between messages.
- On HTTP 429 the plugin waits for the `retry_after` value Discord returns; on 401, 403 or 404 it stops and tells you to check the URL; on other failures it drops the message and backs off 15 seconds.
- The webhook URL is never printed to the console or the log.
- Does nothing, and creates no timer, when the URL is empty or does not start with `https://`.

## Commands

| Command | Who can use it | What it does |
| --- | --- | --- |
| `discordnotifier_test` | Players with `discordnotifier.admin` only; an unidentified caller (server console, RCON) is always refused | Queues one test message and reports whether it was queued. |

## Permissions

| Permission | Purpose |
| --- | --- |
| `discordnotifier.admin` | Run the test command as a player. There is no console bypass. |

## Configuration

The file is `oxide/config/DiscordNotifier.json` (Carbon: `carbon/configs/DiscordNotifier.json`).

```json
{
  "Webhook URL (keep secret)": "",
  "Send server started message": true,
  "Send new wipe message": true,
  "Send player joined message (count only)": true,
  "Send player left message (count only)": true,
  "Server started text": "The server is online.",
  "New wipe text": "A new map has been generated.",
  "Player joined text": "A player joined. Players online: {0}",
  "Player left text": "A player left. Players online: {0}",
  "Maximum queued messages": 20,
  "Seconds between messages": 3.0,
  "Request timeout seconds": 10.0
}
```

| Setting | Meaning |
| --- | --- |
| `Webhook URL (keep secret)` | The full webhook URL. Empty means the plugin is idle. Anyone holding this URL can post to your channel. |
| `Send ... message` | Four switches, one per event. |
| `... text` | Message text. `{0}` in the join and leave texts becomes the number of players online. A broken template falls back to the raw text. |
| `Maximum queued messages` | 1 to 200. Oldest dropped when exceeded. |
| `Seconds between messages` | 1 to 60. Spacing between requests. |
| `Request timeout seconds` | 3 to 30. Passed to the web request. |

If the configuration file contains malformed JSON the plugin logs a warning, stays idle and does not overwrite the file, so the URL you saved is not lost.

## Dependencies

A Discord webhook. In Discord, the channel owner opens the channel settings, Integrations, Webhooks, and creates one. Copy the URL into the configuration file only. No other plugin is needed.

## Installation

1. Copy `DiscordNotifier.cs` into the plugins folder. Oxide: `oxide/plugins` (Windows `<server>\oxide\plugins`, Ubuntu `<server>/oxide/plugins`). Carbon: `carbon/plugins` (Windows `<server>\carbon\plugins`, Ubuntu `<server>/carbon/plugins`).
2. Let it load once so it writes the configuration file. The console says it will stay idle.
3. Edit the configuration file and paste the webhook URL. Do not paste it into chat, screenshots or a support post.
4. Optionally grant the test permission. Oxide: `oxide.grant user <name or id> discordnotifier.admin`. Carbon: `c.grant user <name or id> discordnotifier.admin`.
5. Reload. Oxide: `oxide.reload DiscordNotifier`. Carbon: `c.reload DiscordNotifier`.
6. Run `discordnotifier_test` from the F1 console as a player who holds `discordnotifier.admin`.

## Customization

- Rewrite the four texts.
- Turn noisy events off (join and leave are the busiest).
- Increase `Seconds between messages` for a busy server.
- Add an event by adding a switch, a text, a hook and one `Enqueue` call. Keep new messages free of personal data.

## Expected behavior

If the plugin loads with an empty URL, you should see one console line saying it stays idle and nothing else. With a valid URL, the test command should make a message appear in the channel within a few seconds. A burst of joins should produce messages spaced by the configured pause, never more than the queue limit. Setting a wrong URL should produce one warning with the HTTP code and no further requests until reload.

## Known limitations

- Messages are not saved. Anything queued when the plugin unloads or the server stops is lost, and the plugin does not try to send a shutdown message.
- A failed message is dropped rather than retried (except that 429 pauses sending).
- Oxide's web request library accepts any TLS certificate (according to its published develop-branch source), so a network attacker could in theory read the URL. Do not use a webhook whose abuse would be harmful, and rotate it if it leaks.
- Only the https prefix is checked; the host is not validated, and the URL is not confirmed to be a Discord one.
- The Content-Type requirement and the success code are taken from Discord's documentation; whether the `Content-Type` header is strictly required is not confirmed here, so the plugin sends it.
- Join and leave messages do not say who joined, by design.

## Qualification status

Source-reviewed only. Not compiled. Not executed on a Rust server. Oxide status: source-level compatible in intent, not run. Carbon status: not run.

Unverified assumptions that matter here:

- `webrequest.Enqueue` with the signature published in Oxide's source, and that the callback is not called after unload.
- The `OnServerInitialized(bool)` parameter meaning (true on first boot, false on a runtime load).
- `arg.Player()` being null for callers without a player (refused in `CcTest`), and `arg.ReplyWith(...)`.
- Discord behaviour: 204 on success, 429 body with `retry_after`, 404 for deleted webhooks, as described in Discord's documentation; not exercised.
- Carbon: whether timers and pending web requests are cleaned up on unload.


## Source files

### DiscordNotifier.config.example.json

```json
{
  "Webhook URL (keep secret)": "",
  "Send server started message": true,
  "Send new wipe message": true,
  "Send player joined message (count only)": true,
  "Send player left message (count only)": true,
  "Server started text": "The server is online.",
  "New wipe text": "A new map has been generated.",
  "Player joined text": "A player joined. Players online: {0}",
  "Player left text": "A player left. Players online: {0}",
  "Maximum queued messages": 20,
  "Seconds between messages": 3.0,
  "Request timeout seconds": 10.0
}
```

### DiscordNotifier.cs

```csharp
// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
// DiscordNotifier - Rust Plugin Academy project P27 (advanced).
// Sends a few configured server events to a Discord channel through a webhook.
// Design rules: the webhook URL is a secret kept only in the config file, the plugin does nothing
// while it is empty, messages wait in a bounded queue and are sent one at a time with a pause,
// Discord rate-limit answers are respected, and no player names or ids are ever sent.
//
// Framework: Oxide RustPlugin (Carbon runs Oxide-style plugins; not verified by this project).
// Status: source-reviewed only. Not compiled, not executed on a Rust server.
// WildCat Studio is an unofficial community project and is not affiliated with Facepunch Studios or Discord.

using System;
using System.Collections.Generic;
using Newtonsoft.Json;
using Newtonsoft.Json.Linq;
using Oxide.Core.Libraries;
using UnityEngine;

namespace Oxide.Plugins
{
    [Info("Discord Notifier", "WildCat Studio", "1.0.0")]
    [Description("Sends configured server events to a Discord webhook with a bounded, rate-limit-aware queue.")]
    public class DiscordNotifier : RustPlugin
    {
        private const string PermAdmin = "discordnotifier.admin";
        private const int DiscordContentLimit = 2000; // Discord documents a 2000 character limit for content

        private Configuration config;
        private readonly Queue<string> pending = new Queue<string>();
        private Timer pumpTimer;
        private bool requestInFlight;
        private float pausedUntil;      // realtime before which nothing is sent (rate limit or backoff)
        private bool webhookRejected;   // set when Discord says the webhook does not exist or is not allowed

        #region Configuration
        private class Configuration
        {
            // CUSTOMIZE: paste your webhook URL here in the config FILE (never in this source file).
            // While it is empty the plugin sends nothing. Treat the URL like a password.
            [JsonProperty("Webhook URL (keep secret)")]
            public string WebhookUrl = "";

            [JsonProperty("Send server started message")]
            public bool SendServerStarted = true;

            [JsonProperty("Send new wipe message")]
            public bool SendNewWipe = true;

            [JsonProperty("Send player joined message (count only)")]
            public bool SendJoin = true;

            [JsonProperty("Send player left message (count only)")]
            public bool SendLeave = true;

            // CUSTOMIZE: the texts. {0} is the number of players online in the join and leave messages.
            [JsonProperty("Server started text")]
            public string ServerStartedText = "The server is online.";

            [JsonProperty("New wipe text")]
            public string NewWipeText = "A new map has been generated.";

            [JsonProperty("Player joined text")]
            public string JoinText = "A player joined. Players online: {0}";

            [JsonProperty("Player left text")]
            public string LeaveText = "A player left. Players online: {0}";

            // CUSTOMIZE: how many messages may wait. When full, the oldest one is dropped.
            [JsonProperty("Maximum queued messages")]
            public int MaxQueue = 20;

            // CUSTOMIZE: pause between two messages, in seconds.
            [JsonProperty("Seconds between messages")]
            public float SecondsBetween = 3f;

            [JsonProperty("Request timeout seconds")]
            public float TimeoutSeconds = 10f;
        }

        protected override void LoadDefaultConfig() => config = new Configuration();

        private void LoadConfiguration()
        {
            bool readable = true;
            try { config = Config.ReadObject<Configuration>(); }
            catch (Exception ex)
            {
                readable = false;
                config = null;
                PrintWarning($"Configuration unreadable, staying idle with defaults and leaving the file as it is: {ex.GetType().Name}");
                PrintWarning("To fix it: check the plugin configuration file with a JSON validator (look for a missing comma, quote or bracket), then reload the plugin.");
            }
            if (config == null) { config = new Configuration(); readable = false; }
            config.MaxQueue = Mathf.Clamp(config.MaxQueue, 1, 200);
            config.SecondsBetween = Mathf.Clamp(config.SecondsBetween, 1f, 60f);
            config.TimeoutSeconds = Mathf.Clamp(config.TimeoutSeconds, 3f, 30f);
            if (config.WebhookUrl == null) config.WebhookUrl = "";
            config.WebhookUrl = config.WebhookUrl.Trim();
            if (readable) SaveConfig(); // never overwrite a file we could not read: it holds the secret URL
        }

        protected override void SaveConfig() => Config.WriteObject(config, true);

        // The plugin is active only for a non-empty https URL. We never print the URL.
        private bool IsConfigured()
        {
            return !webhookRejected
                && !string.IsNullOrEmpty(config.WebhookUrl)
                && config.WebhookUrl.StartsWith("https://", StringComparison.OrdinalIgnoreCase);
        }
        #endregion

        #region Lifecycle
        private void Init()
        {
            permission.RegisterPermission(PermAdmin, this);
        }

        private void Loaded()
        {
            LoadConfiguration();
        }

        private void OnServerInitialized(bool initial)
        {
            if (!IsConfigured())
            {
                Puts("No usable webhook URL is configured. DiscordNotifier will stay idle.");
                return; // nothing is sent and no timer is created
            }
            pumpTimer = timer.Every(config.SecondsBetween, Pump);
            // After a runtime reload the server is already running, so say nothing then.
            if (initial && config.SendServerStarted) Enqueue(config.ServerStartedText);
        }

        private void Unload()
        {
            if (pumpTimer != null) timer.Destroy(ref pumpTimer);
            pending.Clear();
        }
        #endregion

        #region Hooks
        private void OnNewSave(string filename)
        {
            if (config != null && config.SendNewWipe) Enqueue(config.NewWipeText);
        }

        private void OnPlayerConnected(BasePlayer player)
        {
            if (config == null || !config.SendJoin) return;
            Enqueue(Format(config.JoinText, CountOnline(null)));
        }

        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            if (config == null || !config.SendLeave) return;
            // The hook runs before the player is removed, so leave them out of the count.
            Enqueue(Format(config.LeaveText, CountOnline(player)));
        }
        #endregion

        #region Queue and sending
        private int CountOnline(BasePlayer excluded)
        {
            int count = 0;
            foreach (BasePlayer p in BasePlayer.activePlayerList)
                if (p != null && p != excluded && p.IsConnected) count++;
            return count;
        }

        private static string Format(string template, int number)
        {
            try { return string.Format(template ?? string.Empty, number); }
            catch (FormatException) { return template; } // a bad template must never break a hook
        }

        private void Enqueue(string text)
        {
            if (!IsConfigured() || string.IsNullOrWhiteSpace(text)) return;
            if (text.Length > DiscordContentLimit) text = text.Substring(0, DiscordContentLimit);
            while (pending.Count >= config.MaxQueue) pending.Dequeue(); // bounded: drop the oldest
            pending.Enqueue(text);
        }

        // Runs on a timer. At most one request is in flight, so we never burst.
        private void Pump()
        {
            if (!IsConfigured() || requestInFlight || pending.Count == 0) return;
            if (Time.realtimeSinceStartup < pausedUntil) return;
            Send(pending.Dequeue());
        }

        private void Send(string text)
        {
            requestInFlight = true;
            string body = JsonConvert.SerializeObject(new Dictionary<string, string> { ["content"] = text });
            var headers = new Dictionary<string, string> { ["Content-Type"] = "application/json" };
            // The callback runs on the main thread. If the plugin unloads first, it is not called.
            webrequest.Enqueue(config.WebhookUrl, body, (code, response) => OnResponse(code, response),
                this, RequestMethod.POST, headers, config.TimeoutSeconds);
        }

        private void OnResponse(int code, string response)
        {
            requestInFlight = false;
            if (code >= 200 && code < 300) return; // Discord answers 204 No Content on success

            if (code == 429)
            {
                // Respect the rate limit: the body carries retry_after in seconds.
                float wait = ParseRetryAfter(response);
                pausedUntil = Time.realtimeSinceStartup + wait;
                PrintWarning($"Discord asked us to slow down. Pausing {wait:0.0} seconds.");
                return;
            }
            if (code == 401 || code == 403 || code == 404)
            {
                // The webhook is invalid or deleted. Stop, so we do not keep sending bad requests.
                webhookRejected = true;
                pending.Clear();
                PrintWarning($"Discord rejected the webhook (HTTP {code}). Check the URL in the config, then reload the plugin.");
                return;
            }
            // Code 0 is a network failure or timeout; other codes are server or request errors.
            // The message is dropped (not retried) and we back off briefly.
            pausedUntil = Time.realtimeSinceStartup + 15f;
            PrintWarning($"Discord request failed (HTTP {code}). One message was dropped.");
        }

        private static float ParseRetryAfter(string response)
        {
            const float fallback = 5f;
            try
            {
                var json = JObject.Parse(response);
                JToken token = json["retry_after"];
                if (token == null) return fallback;
                return Mathf.Clamp((float)token, 1f, 300f);
            }
            catch (Exception) { return fallback; } // malformed or empty body
        }
        #endregion

        #region Commands
        // Console command so the server console can test the link. Players need discordnotifier.admin.
        [ConsoleCommand("discordnotifier_test")]
        private void CcTest(ConsoleSystem.Arg arg)
        {
            // UNVERIFIED: arg.Player() returns null when run from the server console; this is not confirmed by the Oxide or Carbon documentation.
            BasePlayer caller = arg == null ? null : arg.Player();
            if (caller == null)
            {
                // An unidentified caller (server console, RCON or anything unexpected) is never trusted.
                arg.ReplyWith("This command needs an identified caller.");
                return;
            }

            if (!permission.UserHasPermission(caller.UserIDString, PermAdmin))
            {
                caller.ChatMessage("You do not have permission to do that.");
                return;
            }
            if (!IsConfigured())
            {
                arg.ReplyWith("No usable webhook URL is configured.");
                return;
            }
            Enqueue("DiscordNotifier test message.");
            arg.ReplyWith("Test message queued.");
        }
        #endregion
    }
}
```

Repository folder: [academy/projects/P27-DiscordNotifier](https://github.com/djacidfx/Rust-Server-Installer/blob/main/academy/projects/P27-DiscordNotifier)


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
