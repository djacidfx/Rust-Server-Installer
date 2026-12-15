---
id: P27
title: Discord notifications
summary: Sends chosen server events to a Discord webhook through a bounded, rate-limit-aware queue; idle while the secret URL is empty.
level: a
framework: Oxide RustPlugin (Carbon runs Oxide-style plugins; not verified by this project)
commands:
  - discordnotifier_test
permissions:
  - discordnotifier.admin
dependencies:
  - A Discord webhook URL created by the channel owner (external service, not a plugin)
lessons:
  - L045
  - L054
  - L056
  - L083
  - L085
  - L086
  - L093
---

## Overview

DiscordNotifier posts short messages to a Discord channel when something happens on the server: the server starts, a new map is generated, a player joins or leaves. It is a worked example of calling an outside web service safely: the secret lives only in the configuration file, the plugin does nothing while it is empty, messages wait in a limited queue, and Discord's rate-limit answers are respected. Read [lesson L085](lesson:L085), [lesson L086](lesson:L086) and [lesson L093](lesson:L093) first.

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
