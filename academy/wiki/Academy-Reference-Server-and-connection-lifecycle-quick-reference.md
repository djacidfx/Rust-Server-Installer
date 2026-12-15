[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# Server and connection lifecycle quick reference


**Applies to:** Oxide (confidence: verified from Oxide's server-lifecycle guide and Oxide.Rust source). Carbon status is mostly unverified: Carbon generates Oxide-compatible hooks, but per-hook parity was not checked.

Teaching versions: [Plugin and server lifecycle](Academy-L037-Plugin-and-server-lifecycle), [Player connections and disconnections](Academy-L038-Player-connections-and-disconnections). For return meanings see [hook return values](Academy-L044-Hook-return-values-and-plugin-conflicts).

## Server startup and shutdown

| Order | Event | Hook | Notes |
|---|---|---|---|
| 1 | Oxide loads config, libraries, the standalone compiler | none | Before any plugin. |
| 2 | Game extension, logging, user and group data load | none | Permission data is ready before plugins. |
| 3 | Extensions and plugins load | `Init`, `Loaded` per plugin | See the Plugin lifecycle reference page. |
| 4 | Server finishes starting | `OnServerInitialized(bool)` | Players and entities can now be used. |
| 5 | New or missing save file | `OnNewSave(string strFilename)` | Wipe or new map. Fires when the save file does not exist; its position relative to step 4 is not confirmed. |
| 6 | Automated save | `OnServerSave()` | Fires at the start of each automated save, so it repeats while the server runs. Low cost. |
| 7 | Shutdown | `OnServerShutdown()` | Internal wrapper `IOnServerShutdown` is not callable by plugins. |
| 8 | Oxide saves group and permission data, unloads plugins, extensions, libraries | `Unload` per plugin | Unload runs after hook routing is disabled. |

Per-tick hooks `OnTick` and `OnFrame` run every tick/frame; keep them out of normal plugins.

## Player connection order

| Order | Hook | Data available | Safe to do | Return |
|---|---|---|---|---|
| 1 | `CanClientLogin(Connection)` | Connection | Reject with a string or `false` | string or false rejects; null or true allows |
| 2 | `CanUserLogin(string name, string id, string ip)` | Strings only; no BasePlayer; IP without port | Reject by id or IP | string or false rejects; `true` does not |
| 3 | `OnUserApprove(Connection)` / `OnUserApproved(...)` | Connection or strings | Log, last-moment checks | Effect of a non-null return not confirmed |
| 4 | `OnClientAuth(Connection)` | Connection | Nothing needed; Oxide strips `<...>` tags from the name | none |
| 5 | `OnUserConnected(IPlayer)` | `IPlayer` | Cross-game logic | none |
| 6 | `OnPlayerConnected(BasePlayer)` | `BasePlayer` | Welcome message, per-player setup | none |

> **Note:** A non-null `CanClientLogin` result masks `CanUserLogin`, but both hooks are still called. At step 6 the player is connected but may still be loading, and sleeper or respawn state varies, so delay heavy UI by a short timer.

## While playing

| Hook | Use |
|---|---|
| `OnPlayerSleepEnded(BasePlayer)` | The player has woken; common point to greet a player (Carbon's tutorial uses it). |
| `OnPlayerRespawned(BasePlayer)` | After a respawn. |
| `OnPlayerDeath(BasePlayer, HitInfo)` | Non-null cancels death processing. Not fired if the player is wounded instead. |
| `OnPlayerKicked`, `OnPlayerBanned`, `OnPlayerUnbanned` | Notifications; Covalence twins `OnUser...` carry string ids. |

## Disconnect order

| Order | Hook | Notes |
|---|---|---|
| 1 | `OnUserDisconnected(IPlayer, string reason)` | Fires from the RustCore handler before Covalence removes the player. |
| 2 | `OnPlayerDisconnected(BasePlayer, string strReason)` | Injected before `basePlayer.OnDisconnected()`; the player object is still valid, so save data and destroy that player's UI here. |

Oxide's documentation does not state the relative order of these two disconnect hooks. The order above comes from reading Oxide.Rust source (`OnUserDisconnected` fires inside the RustCore handler before Covalence removes the player). Treat it as inferred.

## Paired Rust and Covalence hooks

| Event | Rust hook | Covalence hook | Order |
|---|---|---|---|
| Connect | `OnPlayerConnected` | `OnUserConnected` | Covalence first |
| Chat | `OnPlayerChat` | `OnUserChat` | Rust first; first non-null Rust result wins, else Covalence |
| Command | `OnPlayerCommand` | `OnUserCommand` | Rust first |
| Login | `CanClientLogin` | `CanUserLogin` | Both called |
| Approve | `OnUserApprove` | `OnUserApproved` | Both called |

A plugin that implements both gets both calls.

## Safety notes

> **Security:** Check permissions inside every callback that reacts to a player action, not only when the UI was built.

> **Warning:** Always handle a null or disconnected `BasePlayer` in hooks and timers; players can leave between a hook and a timer callback.

## Carbon differences

| Topic | Notes | Confidence |
|---|---|---|
| Hook names and signatures | Carbon generates patches from an Oxide hook list, so names and signatures match Oxide in general. Per-hook parity was not checked. | verified (mechanism); unverified (each hook) |
| Hook firing | Hooks are Harmony patches applied only when a loaded plugin implements them. | verified |
| Oxide docs markers | Oxide's docs mark no hook as having a Carbon equivalent. | verified |
| Carbon community hooks | `OnPluginLoaded`, `OnPluginUnloaded`, `LoadDefaultConfig`, `OnGroupCreated`, `OnGroupDeleted`, `OnGroupPermissionGranted` and others exist in Carbon's folder; also Carbon-only names such as `OnEntityTakeDamageCombat`. Signatures not read. | verified (names) |
| Carbon events | Carbon extensions subscribe to `CarbonEvent.OnServerInitialized`, a separate extension API. | verified |
| Behaviour drift | Carbon self-updates and can fetch hook updates at boot. | verified (claim) |
| Reference | The authoritative Carbon hook list is https://carbonmod.gg/references/hooks/ (loads client-side; not read here). | unverified |

Sources: https://docs.oxidemod.com/guides/developers/server-lifecycle, https://docs.oxidemod.com/hooks/, https://github.com/CarbonCommunity/Carbon.Documentation/blob/main/docs/devs/creating-hooks.md.


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
