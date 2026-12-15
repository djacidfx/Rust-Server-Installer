[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# P03 Welcome messages

Level: Beginner · Framework: Oxide RustPlugin (Carbon runs Oxide-style plugins; not verified by this project)


## Overview

WelcomeMessages greets players when they join. It uses the `OnPlayerConnected` hook (a hook is a method the framework calls when something happens), waits a few seconds so the player has finished loading, and then sends every line from a configuration file. The text is yours to edit; no code change is needed.

## Features

- Runs automatically on connect; no command to type.
- One or more welcome lines from the configuration file.
- `{player}` in a line is replaced with the player's name, with angle brackets removed.
- A delay (default 5 seconds) so the message is not lost while the player is loading.
- Checks again that the player is still connected before sending.
- An `Enabled` switch, limits on delay and line count, and recovery from a damaged config file (the file is left untouched).
- Pending timers are stopped in `Unload`.

## Commands

None. The plugin reacts to a hook, not to a command. Players do not type anything.

## Permissions

None. Every player who connects receives the message.

## Configuration

The first time the plugin loads it creates `oxide/config/WelcomeMessages.json` (Carbon: `carbon/configs/WelcomeMessages.json`). The default is shown in `WelcomeMessages.config.example.json`:

```json
{
  "Enabled": true,
  "Delay seconds": 5.0,
  "Welcome lines": [
    "Welcome to the server, {player}!",
    "Type /rules to read the rules."
  ]
}
```

| Setting | Default | Meaning |
| --- | --- | --- |
| `Enabled` | `true` | Set to `false` to stop sending messages without unloading the plugin. |
| `Delay seconds` | `5.0` | Seconds to wait after connecting. Negative values become 0; values over 60 become 60. |
| `Welcome lines` | two lines | Each entry is one chat message. `{player}` becomes the player's name. Only the first 10 lines are used. Empty lines are skipped. |

After editing the file, reload the plugin (see Installation). If the JSON is damaged, the plugin prints a warning and uses the defaults in memory for that run. It does not overwrite the damaged file, so you can fix it (a JSON checker helps) and reload.

## Dependencies

None.

## Installation

1. Install Oxide or Carbon (never both).
2. Copy `WelcomeMessages.cs` into the plugins folder with the exact file name.
   - Oxide: `oxide/plugins`
   - Carbon: `carbon/plugins`
3. Windows (PowerShell), Oxide example:

```powershell
Copy-Item .\WelcomeMessages.cs C:\RustServer\oxide\plugins\WelcomeMessages.cs
```

4. Ubuntu (bash), Oxide example. For Carbon use `carbon/plugins`:

```bash
cp ./WelcomeMessages.cs /home/rust/server/oxide/plugins/WelcomeMessages.cs
```

5. Watch the console. The plugin loads and writes its configuration file. No permission needs to be granted, so `oxide.grant` and `c.grant` are not needed for this plugin.
6. Edit the configuration file, then reload: `oxide.reload WelcomeMessages` on Oxide or `c.reload WelcomeMessages` on Carbon.

## Customization

- Replace the lines in `Welcome lines` with your own: server name, Discord, wipe schedule.
- Add or remove lines (up to 10).
- Set `Delay seconds` higher if players report missing the message, lower if it feels slow.
- Add other placeholders by adding another `.Replace("{something}", value)` next to `{player}` in `SendWelcome`.
- Set `Enabled` to `false` during events when you do not want greetings.

## Expected behavior

If the plugin loads, a player who connects should receive the configured lines in chat after about the configured delay. A player who disconnects during the delay should receive nothing and cause no error. Reloading the plugin while timers are waiting should cancel them.

## Known limitations

- Players see the message on every connect, including reconnects. There is no "first time only" memory (that needs a data file; see [Persistent player data](Academy-L059-Persistent-player-data)).
- Messages are plain chat text; there is no per-language translation.
- The right delay depends on how fast clients load; five seconds is a starting guess, not a measured value.
- Players who are already online when the plugin is loaded or reloaded are not greeted by this code, because it reacts only to new connections. Whether the framework also calls the hook for them is not confirmed.
- Other plugins that also welcome players will add their own messages.

## Qualification status

- Source-reviewed only.
- Not compiled.
- Not executed on a Rust server.
- Oxide status: source-level compatible in intent, not run.
- Carbon status: not run.
- Unverified assumptions that matter here: `OnPlayerConnected(BasePlayer)` is documented for Oxide, but its firing time relative to the client finishing loading is not documented; `BasePlayer.IsConnected`, `displayName`, `UserIDString`, `ChatMessage` and `activePlayerList` are game members to confirm in your IDE; Carbon's behaviour for `Config.ReadObject`, `ObjectCreationHandling.Replace` and timers on unload is not verified by this project.

> **Unverified:** Game members such as `BasePlayer.IsConnected` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.


## Source files

### WelcomeMessages.config.example.json

```json
{
  "Enabled": true,
  "Delay seconds": 5.0,
  "Welcome lines": [
    "Welcome to the server, {player}!",
    "Type /rules to read the rules."
  ]
}
```

### WelcomeMessages.cs

```csharp
// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
// WelcomeMessages - sends a configurable welcome to each player who connects.
// Framework: Oxide RustPlugin (Carbon runs Oxide-style plugins; not verified by this project).
// Status: source-reviewed only. Not compiled, not executed on a Rust server.
// WildCat Studio is an unofficial community project and is not affiliated with Facepunch Studios.
//
// How it works: the OnPlayerConnected hook runs when a player connects. We wait a few seconds
// (the player may still be loading) and then send each configured line to that player.
// The text and the delay live in oxide/config/WelcomeMessages.json (Carbon: carbon/configs).

using System;
using System.Collections.Generic;
using Newtonsoft.Json;

namespace Oxide.Plugins
{
    [Info("Welcome Messages", "WildCat Studio", "1.0.0")]
    [Description("Sends configurable welcome messages when a player connects.")]
    public class WelcomeMessages : RustPlugin
    {
        // Limits that protect the server from a badly edited config file.
        private const float MaxDelaySeconds = 60f;
        private const int MaxLines = 10;
        private const int MaxNameLength = 24;

        // ---------------------------------------------------------------
        // Configuration
        // ---------------------------------------------------------------

        // This class describes the config file. Each [JsonProperty] is the key name written in the JSON.
        private class PluginConfig
        {
            // CUSTOMIZE: turn the whole plugin on or off without unloading it.
            [JsonProperty("Enabled")]
            public bool Enabled = true;

            // CUSTOMIZE: seconds to wait after connecting before the message is sent.
            [JsonProperty("Delay seconds")]
            public float DelaySeconds = 5f;

            // CUSTOMIZE: the lines shown to the player. {player} is replaced by their name.
            // ObjectCreationHandling.Replace stops the defaults being added again every time the file loads.
            [JsonProperty("Welcome lines", ObjectCreationHandling = ObjectCreationHandling.Replace)]
            public List<string> Lines = new List<string>
            {
                "Welcome to the server, {player}!",
                "Type /rules to read the rules."
            };
        }

        private PluginConfig config;
        private bool configReadFailed;   // true when the file could not be read; the file is then never overwritten

        // Called by the framework when no config file exists yet: build the default one.
        protected override void LoadDefaultConfig()
        {
            config = new PluginConfig();
        }

        // Reads the config file. If it is damaged, we warn and use the defaults instead of crashing.
        protected override void LoadConfig()
        {
            base.LoadConfig();
            configReadFailed = false;

            try
            {
                config = Config.ReadObject<PluginConfig>();
                if (config == null)
                {
                    throw new InvalidOperationException("The configuration was empty.");
                }
            }
            catch (Exception)
            {
                configReadFailed = true;
                PrintWarning("The configuration file could not be read. Using the default settings; the file was NOT overwritten. Fix it and reload.");
                LoadDefaultConfig();
            }

            Validate();
            if (!configReadFailed)
            {
                SaveConfig();
            }
        }

        protected override void SaveConfig()
        {
            // Never overwrite a file we could not read: the administrator's edits would be lost.
            if (config == null || configReadFailed)
            {
                return;
            }

            Config.WriteObject(config, true);
        }

        // Fixes values that would cause trouble: negative or huge delays, missing or too many lines.
        private void Validate()
        {
            if (config.DelaySeconds < 0f)
            {
                config.DelaySeconds = 0f;
            }

            if (config.DelaySeconds > MaxDelaySeconds)
            {
                config.DelaySeconds = MaxDelaySeconds;
            }

            if (config.Lines == null)
            {
                config.Lines = new List<string>();
            }

            if (config.Lines.Count > MaxLines)
            {
                config.Lines.RemoveRange(MaxLines, config.Lines.Count - MaxLines);
            }
        }

        // ---------------------------------------------------------------
        // Plugin lifecycle
        // ---------------------------------------------------------------

        // Timers that have been started but have not fired yet. We keep them so Unload can stop them.
        private readonly List<Timer> pendingTimers = new List<Timer>();

        // Unload runs when the plugin is removed or reloaded. Stop every waiting timer
        // so nothing runs after the plugin is gone.
        private void Unload()
        {
            foreach (Timer pending in pendingTimers)
            {
                if (pending != null)
                {
                    pending.Destroy();
                }
            }

            pendingTimers.Clear();
        }

        // ---------------------------------------------------------------
        // Hook
        // ---------------------------------------------------------------

        // Runs when a player connects. This hook has no return value.
        // The player may still be loading, so we wait before sending.
        private void OnPlayerConnected(BasePlayer player)
        {
            if (player == null || config == null || !config.Enabled)
            {
                return;
            }

            // Remember the id, not the player object. By the time the timer fires the player may have left.
            string userId = player.UserIDString;
            Timer created = null;

            created = timer.Once(config.DelaySeconds, () =>
            {
                pendingTimers.Remove(created);
                SendWelcome(userId);
            });

            pendingTimers.Add(created);
        }

        // ---------------------------------------------------------------
        // Helpers
        // ---------------------------------------------------------------

        // Looks the player up again and sends the lines only if they are still connected.
        private void SendWelcome(string userId)
        {
            BasePlayer target = FindActivePlayer(userId);
            if (target == null || !target.IsConnected)
            {
                return;
            }

            string name = CleanName(target.displayName);

            foreach (string line in config.Lines)
            {
                if (string.IsNullOrEmpty(line))
                {
                    continue;
                }

                target.ChatMessage(line.Replace("{player}", name));
            }
        }

        // Searches the list of connected players for a matching id. Returns null if nobody matches.
        private BasePlayer FindActivePlayer(string userId)
        {
            foreach (BasePlayer candidate in BasePlayer.activePlayerList)
            {
                if (candidate != null && candidate.UserIDString == userId)
                {
                    return candidate;
                }
            }

            return null;
        }

        // Removes angle brackets (chat colour tags) from a player-chosen name and limits its length.
        private string CleanName(string text)
        {
            if (string.IsNullOrEmpty(text))
            {
                return "player";
            }

            string cleaned = text.Replace("<", string.Empty).Replace(">", string.Empty).Trim();

            if (cleaned.Length == 0)
            {
                return "player";
            }

            if (cleaned.Length > MaxNameLength)
            {
                cleaned = cleaned.Substring(0, MaxNameLength);
            }

            return cleaned;
        }
    }
}
```

Repository folder: [academy/projects/P03-WelcomeMessages](https://github.com/djacidfx/Rust-Server-Installer/blob/main/academy/projects/P03-WelcomeMessages)


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
