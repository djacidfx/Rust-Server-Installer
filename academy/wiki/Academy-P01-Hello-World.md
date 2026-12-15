[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# P01 Hello World

Level: Beginner · Framework: Oxide RustPlugin (Carbon runs Oxide-style plugins; not verified by this project)


## Overview

Hello World is the smallest plugin that still does something real. A player types `/hello` in chat and the server answers with a greeting. It teaches the shape of every plugin: a file, a class, an `[Info]` attribute, a permission registered in `Init`, one chat command and one safe helper method.

It is source-reviewed only. Read the Qualification status section before you rely on it.

## Features

- One chat command, `/hello`, with an optional name: `/hello Sam`.
- A permission check, so the server owner decides who may use it.
- Name cleaning: only letters, digits, hyphens and underscores are repeated back, up to 20 characters.
- A line in the server console each time the command is used.
- No configuration file and no data file, so nothing can be damaged by a typing mistake.

## Commands

| Command | Who can use it | What it does |
| --- | --- | --- |
| `/hello` | Players with `helloworld.use` | Greets the player using their own display name. |
| `/hello Sam` | Players with `helloworld.use` | Greets "Sam" instead. Only the first word is used and it is cleaned first. |

## Permissions

| Permission | Purpose | Granted to |
| --- | --- | --- |
| `helloworld.use` | Allows the `/hello` command. | Nobody by default. Grant it to a player or a group (see Installation). |

## Configuration

This plugin has no configuration file. Everything you might want to change is a value at the top of `HelloWorld.cs` marked `CUSTOMIZE`: the greeting text and the longest name length (`MaxNameLength`, default 20). Because these are in the source, saving the file reloads the plugin with the new values.

No `HelloWorld.config.example.json` is provided because the plugin writes no configuration.

## Dependencies

None. The plugin needs only Oxide, or a Carbon server that loads Oxide-style plugins.

## Installation

1. Install a framework on your Rust server: Oxide or Carbon (never both on one server). See [Creating an empty plugin](Academy-L026-Creating-an-empty-plugin) for how to check which one you have.
2. Copy `HelloWorld.cs` into the plugins folder. The file name must stay exactly `HelloWorld.cs`.
   - Oxide: `oxide/plugins`
   - Carbon: `carbon/plugins`
3. Windows (PowerShell), Oxide example. Replace the server path with yours:

```powershell
Copy-Item .\HelloWorld.cs C:\RustServer\oxide\plugins\HelloWorld.cs
```

4. Ubuntu (bash), Oxide example. For Carbon use `carbon/plugins` instead:

```bash
cp ./HelloWorld.cs /home/rust/server/oxide/plugins/HelloWorld.cs
```

5. Watch the server console. The framework compiles the file when it appears and prints a loaded message, or an error with a line number.
6. Grant the permission to yourself or a group. Replace the Steam id or group name:

```text
oxide.grant user 76561198000000000 helloworld.use
oxide.grant group default helloworld.use
c.grant user 76561198000000000 helloworld.use
c.grant group default helloworld.use
```

   The first two lines are for Oxide, the last two for Carbon. Use only the pair that matches your framework.
7. To reload after editing, save the file (the framework notices) or run `oxide.reload HelloWorld` on Oxide or `c.reload HelloWorld` on Carbon.

## Customization

- Change the greeting text on the line marked `CUSTOMIZE` in `HelloCommand`.
- Change `MaxNameLength` to allow longer or shorter names.
- Change the command word by editing `[ChatCommand("hello")]`. Keep it lower case.
- Allow everyone to use it by deleting the permission check (not recommended for commands that do anything beyond chat).
- Rename the plugin: change the file name, the class name, the permission prefix and the `[Info]` title together.

## Expected behavior

If the plugin loads, the console should show that HelloWorld 1.0.0 was loaded. A player without the permission who types `/hello` should be told they lack permission. A player with it should see "Hello, <name>! Welcome to the server." and the console should log who used the command. `/hello Sam` should greet Sam. A name made only of symbols should fall back to the player's own name, or to "friend" if that is empty too.

## Known limitations

- Only the first word after `/hello` is used; extra words are ignored.
- The permission is not given to anyone automatically; players who lack it only see a short refusal message.
- The greeting is plain text, not translated into the player's language (see the localization template for that).
- Names with accented letters are kept (they are letters), but emoji and symbols are dropped.
- Chat commands can be blocked or replaced by other plugins that handle the same word.

## Qualification status

- Source-reviewed only.
- Not compiled.
- Not executed on a Rust server.
- Oxide status: source-level compatible in intent, not run.
- Carbon status: not run.
- Unverified assumptions that matter here: that `BasePlayer.displayName`, `BasePlayer.UserIDString` and `BasePlayer.ChatMessage` exist with these names in the current Rust build (they are game members; confirm them in your IDE after referencing your server's assemblies); that Carbon accepts `[ChatCommand]` handlers with this signature exactly as Oxide does; and that the permission prefix rule behaves the same on Carbon.

> **Unverified:** Game members such as `BasePlayer.displayName` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.


## Source files

### HelloWorld.cs

```csharp
// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
// HelloWorld - the smallest useful Rust server plugin.
// Framework: Oxide RustPlugin (Carbon runs Oxide-style plugins; not verified by this project).
// Status: source-reviewed only. Not compiled, not executed on a Rust server.
// WildCat Studio is an unofficial community project and is not affiliated with Facepunch Studios.
//
// What it does: a player with the permission "helloworld.use" types /hello
// in chat and gets a friendly greeting. An optional word after the command
// (for example /hello Sam) is cleaned and used as the name.

using System.Text;

namespace Oxide.Plugins
{
    // [Info] tells the framework the plugin title, author and version.
    // The version must look like 1.0.0 (three numbers separated by dots).
    [Info("Hello World", "WildCat Studio", "1.0.0")]
    [Description("Greets players who type /hello, if they have permission.")]
    public class HelloWorld : RustPlugin
    {
        // The permission that allows /hello. It must start with the lower-case
        // plugin name followed by a dot, or Oxide logs a warning.
        private const string UsePermission = "helloworld.use";

        // CUSTOMIZE: the longest name we will repeat back to a player.
        private const int MaxNameLength = 20;

        // Init runs once when the plugin loads. We register the permission here.
        private void Init()
        {
            permission.RegisterPermission(UsePermission, this);
        }

        // This method runs when a player types /hello in chat.
        // "player" is the person who typed it; "args" holds the words after the command.
        [ChatCommand("hello")]
        private void HelloCommand(BasePlayer player, string command, string[] args)
        {
            // A player can be null in unusual situations, so check first.
            if (player == null)
            {
                return;
            }

            // Only players with the permission may use the command.
            if (!permission.UserHasPermission(player.UserIDString, UsePermission))
            {
                player.ChatMessage("You do not have permission to use /hello.");
                return;
            }

            // Start with the name the game already knows for this player.
            string name = CleanName(player.displayName);

            // If the player typed a word after /hello, use that instead.
            // args.Length is how many words were typed after the command.
            if (args != null && args.Length > 0)
            {
                string typed = CleanName(args[0]);
                if (typed.Length > 0)
                {
                    name = typed;
                }
            }

            // If both names were empty after cleaning, fall back to a plain word.
            if (name.Length == 0)
            {
                name = "friend";
            }

            // CUSTOMIZE: change the greeting text here.
            player.ChatMessage("Hello, " + name + "! Welcome to the server.");

            // Write a line in the server console so the owner can see the command was used.
            Puts("Player " + CleanName(player.displayName) + " used /" + command);
        }

        // Keeps only letters, digits, hyphens and underscores, and limits the length.
        // This removes angle brackets, which chat uses for colour tags, so a player
        // cannot sneak formatting into a message that others may read.
        private string CleanName(string text)
        {
            if (string.IsNullOrEmpty(text))
            {
                return string.Empty;
            }

            StringBuilder builder = new StringBuilder();
            foreach (char letter in text)
            {
                if (builder.Length >= MaxNameLength)
                {
                    break;
                }

                if (char.IsLetterOrDigit(letter) || letter == '-' || letter == '_')
                {
                    builder.Append(letter);
                }
            }

            return builder.ToString();
        }
    }
}
```

Repository folder: [academy/projects/P01-HelloWorld](https://github.com/djacidfx/Rust-Server-Installer/blob/main/academy/projects/P01-HelloWorld)


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
