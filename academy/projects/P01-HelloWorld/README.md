---
id: P01
title: Hello World
summary: A first plugin: /hello greets a player by name, but only if they have been granted a permission.
level: b
framework: Oxide/uMod RustPlugin (Carbon runs Oxide-style plugins; not verified by this project)
commands:
  - /hello
permissions:
  - helloworld.use
dependencies:
  - None
lessons:
  - L026
  - L027
  - L028
  - L029
  - L030
  - L045
---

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

None. The plugin needs only Oxide/uMod, or a Carbon server that loads Oxide-style plugins.

## Installation

1. Install a framework on your Rust server: Oxide/uMod or Carbon (never both on one server). See [Creating an empty plugin](lesson:L026) for how to check which one you have.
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
- The permission is not given to anyone automatically; the greeting is silent for players who lack it apart from a short refusal.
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
