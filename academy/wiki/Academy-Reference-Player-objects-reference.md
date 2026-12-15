[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# Player objects reference


**Applies to:** Oxide (Oxide.Rust source and docs). Carbon loads Oxide-style plugins but this project has not verified any member here on Carbon. Confidence is stated per row.

> **Unverified:** Game members such as those of `BasePlayer` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies. Rust changes monthly and these members can change with it.

This page lists only members that the Academy's source review confirms, plus a few that are standard and widely documented. Anything else is deliberately left out. For teaching, see [Player objects](Academy-L063-Player-objects), [Health, hunger and hydration](Academy-L064-Health-hunger-and-hydration) and [Player connections and disconnections](Academy-L038-Player-connections-and-disconnections).

## Confidence labels

| Label | Meaning |
| --- | --- |
| Seen in source | The member appears in Oxide.Rust source (`develop` branch, read 2026-12-15). The name is real; the exact signature may be inferred. |
| Seen in plugin | The member appears in a published third-party plugin that the Academy reviewed. Names are real as of that plugin version. |
| Standard, not seen | Standard and widely documented, but not found in the sources the Academy reviewed. Confirm before use. |
| Inferred | Reasoned from other evidence. |

## Identity and lookup

| Member | What it is | Confidence | Notes |
| --- | --- | --- | --- |
| `player.userID` | The SteamID as a `ulong` | Seen in source | Oxide compares `activePlayer.userID == id` |
| `player.UserIDString` | The SteamID as `string` | Seen in source | Use it for `permission`, `lang` and data-file keys |
| `player.displayName` | The player's name | Seen in source | Player-chosen text; treat as untrusted when you display or log it |
| `BasePlayer.activePlayerList` | Static collection of connected, awake players | Seen in source | Typed `ListHashSet<BasePlayer>`; loop it, do not modify it while looping |
| `BasePlayer.sleepingPlayerList` | Static collection of sleeping players | Seen in source | Disconnected players asleep in the world |
| `BasePlayer.FindByID(id)` | Finds an active player by id | Seen in source (usage); signature inferred | Taken to accept a `ulong`; expect null when absent |
| `BasePlayer.FindSleeping(id)` | Finds a sleeping player by id | Seen in source (usage) | Oxide uses it to decide whether a player is asleep |
| `player.net.connection` | The network connection | Seen in source | Expect null when a player has no connection, for example a sleeper (inferred); check before use |

## State checks

| Member | What it is | Confidence | Notes |
| --- | --- | --- | --- |
| `player.IsConnected` | True while the player is connected | Seen in source | Check before messaging or giving items |
| `player.IsAlive()` | True while alive | Seen in source | Oxide's teleport requires it |
| `player.IsSpectating()` | True while spectating | Seen in source | Oxide's teleport refuses spectators |
| `player.IsSleeping()` | True while asleep | Standard, not seen | In the code read, Oxide derives sleep from `BasePlayer.FindSleeping(player.userID)` instead; confirm the member exists in your assemblies |

## Health

| Member | What it is | Confidence | Notes |
| --- | --- | --- | --- |
| `player.health` | Current health, readable and settable | Seen in source | A `float` |
| `player.MaxHealth()` | Maximum health | Seen in source | A method |
| `player.Heal(float)` | Adds health | Seen in source | Argument is the amount |
| `player.Hurt(float)` | Removes health | Seen in source | Argument is the amount; whether it raises the same hooks as real damage is unverified |
| `player.Die()` | Kills the player | Seen in source | Destructive; permission-gate any command that uses it |

Hunger and hydration are held by the metabolism object. The review confirms only the hooks `OnRunPlayerMetabolism` and `OnPlayerMetabolize` (both parameters `PlayerMetabolism`, `BaseCombatEntity`, `float`) and no metabolism field names. Look the fields up in your IDE.

## Messaging and console

| Member | What it is | Confidence | Notes |
| --- | --- | --- | --- |
| `player.ChatMessage(text)` | Sends chat text to one player | Standard, not seen | Oxide's own library does not use it. Its `Message` helper sends `player.SendConsoleCommand("chat.add", 2, userId, formatted)` |
| `player.SendConsoleCommand(command, args)` | Runs a client console command | Seen in source | Oxide uses it for chat |
| `player.ConsoleMessage(...)` | Writes to the player's console | Seen in source | Exact parameters not recorded |
| `PrintToChat(...)` | Broadcast helper on the plugin base class | Seen in the official tutorial | Not a member of `BasePlayer`; see [Server broadcasts](Academy-L031-Server-broadcasts) |

## Moderation

| Member | What it is | Confidence | Notes |
| --- | --- | --- | --- |
| `player.Kick(string)` | Removes the player with a reason | Seen in source | Gate behind a permission and log who used it |

## Inventory and items

| Member | What it is | Confidence | Notes |
| --- | --- | --- | --- |
| `player.inventory` | The player's inventory object | Standard, not seen as a bare member; its container fields are seen in plugin | See [Items and inventories](Academy-Reference-Items-and-inventories-reference) |
| `player.GiveItem(item)` | Gives an item | Standard, not seen | Not found in the sources read; confirm before use |

## Oxide's player library

`RustPlugin` exposes a field named `Player` (source: `RustPlugin.cs`, along with `Server`, `Item`, `rust` and `cmd`). The library behind it is `Libraries/Player.cs`.

| Member | What it is | Confidence | Notes |
| --- | --- | --- | --- |
| `Player.Players` | All active players | Seen in source | Equals `BasePlayer.activePlayerList` |
| `Player.Sleepers` | All sleeping players | Seen in source | Equals `BasePlayer.sleepingPlayerList` |
| `Player.FindById(string)` and `FindById(ulong)` | Finds an active player | Seen in source | Loops the active list |
| `Player.Message(...)` | Sends a formatted chat message | Seen in source | Calls hook `OnMessagePlayer` first; parameter list not recorded |
| `Player.Teleport(...)` | Teleports a player | Seen in source | Runs only if alive and not spectating; internals listed below |

Oxide's teleport sequence, as read: dismount the player, clear the parent, switch server fall on, move, send the `ForcePositionTo` client RPC, switch server fall off in a `finally` block. Do not copy those internals into a plugin; call Oxide's helper and confirm its signature in your IDE.

## Hooks that hand you a player

| Hook | Signature as recorded | Notes |
| --- | --- | --- |
| `OnPlayerConnected` | `void OnPlayerConnected(BasePlayer player)` | The player may still be loading |
| `OnPlayerDisconnected` | `void OnPlayerDisconnected(BasePlayer basePlayer, string strReason)` | Fires before the game's own disconnect handling |
| `OnPlayerDeath` | `object OnPlayerDeath(BasePlayer instance, HitInfo info)` | Any non-null return cancels death processing |
| `OnPlayerRespawned` | `void OnPlayerRespawned(BasePlayer instance)` | After respawn |
| `OnPlayerSleep` | `void OnPlayerSleep(BasePlayer instance)` | Player began sleeping |
| `OnPlayerHealthChange` | `object OnPlayerHealthChange(BasePlayer instance, float oldvalue, float newvalue)` | Hot hook; non-null skips base logic |

Always read the full entry, including return behaviour, in the [hook reference](Academy-Reference-Hooks). Do not guess what a return value does; see [Hook return values and plugin conflicts](Academy-L044-Hook-return-values-and-plugin-conflicts).

## How to confirm in your IDE

1. Reference the server's own `Assembly-CSharp.dll`, `UnityEngine*.dll`, `Oxide.Core.dll` and `Oxide.Rust.dll` from your own install. Never copy or commit them. See [Assemblies and project references](Academy-L023-Assemblies-and-project-references).
2. Type `BasePlayer.` and `player.` and let IntelliSense list members. If a name from this page is missing, it was renamed or removed.
3. Use **Go to Definition** on `BasePlayer` to open decompiled metadata and read the real signature.
4. For hooks, compare your method's parameter list with the hook entry. A mismatch means the hook never fires and Oxide gives no error.
5. If your IDE cannot find the game types, you may need the publicized copy. Oxide's publicizer can write patched DLLs for IDE use (see [Assemblies and project references](Academy-L023-Assemblies-and-project-references)); its exact steps are version-sensitive.
6. After a Rust update, repeat steps 2 to 4 before trusting an old plugin.

## Safe patterns

| Do | Why |
| --- | --- |
| Check `player != null && player.IsConnected` before every message | Players disconnect between a timer starting and firing |
| Key saved data by `UserIDString` | It is a stable string and matches the Oxide APIs |
| Never log or broadcast another player's SteamID without a reason | It is private data; see [Credentials and player privacy](Academy-L093-Credentials-and-player-privacy) |
| Treat `displayName` as untrusted text | Players choose it |


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
