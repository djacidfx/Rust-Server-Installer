[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# Practical projects

Original example plugins. Each page contains the complete source, so no download is needed.

| ID | Project | Level | Summary |
| --- | --- | --- | --- |
| P01 | [Hello World](Academy-P01-Hello-World) | Beginner | A first plugin: /hello greets a player by name, but only if they have been granted a permission. |
| P02 | [Server information](Academy-P02-Server-information) | Beginner | /info shows the server name, current player count and uptime, using confirmed APIs and two clearly isolated unverified lines. |
| P03 | [Welcome messages](Academy-P03-Welcome-messages) | Beginner | Sends a configurable welcome message to each player a few seconds after they connect, using the OnPlayerConnected hook. |
| P04 | [Server rules](Academy-P04-Server-rules) | Beginner | /rules shows configurable server rules in pages, with safe handling of page numbers typed by players. |
| P05 | [Discord information](Academy-P05-Discord-information) | Beginner | /discord prints a configurable invite link and description. It makes no web requests and holds no secrets. |
| P06 | [Automatic announcements](Academy-P06-Automatic-announcements) | Beginner | A beginner plugin that sends a rotating list of chat messages on a timer, with a configurable interval and list. |
| P07 | [Connection logging](Academy-P07-Connection-logging) | Beginner | A beginner plugin that logs player connects and disconnects to a size-limited data file, keeping only SteamID and time. |
| P08 | [Permission-controlled commands](Academy-P08-Permission-controlled-commands) | Intermediate | Intermediate plugin with several chat commands, each guarded by its own permission, and a console command listing who may use them. |
| P09 | [Configurable greetings](Academy-P09-Configurable-greetings) | Intermediate | Intermediate plugin that greets players with text chosen by permission or group, with config validation and malformed-JSON recovery. |
| P10 | [Command cooldowns](Academy-P10-Command-cooldowns) | Intermediate | Intermediate plugin with a reusable per-player cooldown helper used by two demo commands and cleaned on disconnect and unload. |
| P11 | [Player statistics](Academy-P11-Player-statistics) | Intermediate | Keep per-player counters for joins, chat messages and respawns in a data file and show them with a permission-gated /stats command. |
| P12 | [Daily rewards](Academy-P12-Daily-rewards) | Intermediate | Let permitted players claim configured items once per interval, saving the claim time before the items are granted. |
| P13 | [Starter kits](Academy-P13-Starter-kits) | Intermediate | Define item kits in the configuration, gate each with its own permission and let players claim them once per wipe or per cooldown. |
| P14 | [Playtime tracking](Academy-P14-Playtime-tracking) | Intermediate | Add up each player's connected time using connect and disconnect events and periodic checkpoints, saved on server save and on unload. |
| P15 | [Kill and death tracking](Academy-P15-Kill-and-death-tracking) | Intermediate | Count player kills and deaths with the OnPlayerDeath hook while ignoring suicides, NPCs and repeat kills, and show them with /kd and /kdtop. |
| P16 | [Resource multipliers](Academy-P16-Resource-multipliers) | Intermediate | Multiplies what players gather per resource and per permission tier, using the gather hooks and clamped, validated settings. |
| P17 | [Crafting speed control](Academy-P17-Crafting-speed-control) | Intermediate | Controls crafting with a blocked-item list and per-tier order limits; it cannot change craft time, which the sources used for this project do not confirm. |
| P18 | [Building restrictions](Academy-P18-Building-restrictions) | Intermediate | Limits how many pieces each player may place, with per-permission limits, a bypass and clear messages, using the CanBuild hook. |
| P19 | [Item blacklists](Academy-P19-Item-blacklists) | Intermediate | Blocks configured items from being crafted or moved through verified hooks, with shortname validation and an admin bypass permission. |
| P20 | [Player reports](Academy-P20-Player-reports) | Intermediate | Players send /report <name> <reason>; reports are stored in a data file, rate limited and length limited, and admins list and close them. |
| P21 | [PvE protection](Academy-P21-PvE-protection) | Advanced | Blocks player-versus-player damage with configurable exceptions for sleepers, explosions, self damage and admins. |
| P22 | [Teleport requests](Academy-P22-Teleport-requests) | Advanced | Players ask to teleport to each other with /tpr, answer with /tpa or /tpd, under timeouts, cooldowns, warmups and safety checks. |
| P23 | [Economy demonstration](Academy-P23-Economy-demonstration) | Advanced | A self-contained points ledger with safe transfers, no negative balances, an audit log and saved data, using no other plugin. |
| P24 | [In-game help menu](Academy-P24-In-game-help-menu) | Advanced | A tabbed help menu drawn with CUI, pages and per-page permissions from the config, permission re-checks in callbacks and full cleanup. |
| P25 | [Custom player HUD](Academy-P25-Custom-player-HUD) | Advanced | A small CUI heads-up line showing online players, health and a clock, refreshed by a timer and cleaned up on disconnect and unload. |
| P26 | [Administrative dashboard](Academy-P26-Administrative-dashboard) | Advanced | A permission-gated panel listing online players with notice, heal and kick buttons that re-check permissions and write an audit log. |
| P27 | [Discord notifications](Academy-P27-Discord-notifications) | Advanced | Sends chosen server events to a Discord webhook through a bounded, rate-limit-aware queue; idle while the secret URL is empty. |
| P28 | [Custom event scheduling](Academy-P28-Custom-event-scheduling) | Advanced | Announces configured events by time of day or interval, with warnings, cleaned-up timers and no catch-up flood after a reload. |
| P29 | [Plugin interoperability](Academy-P29-Plugin-interoperability) | Advanced | Two cooperating plugins in one folder: PointsProvider exposes a small API and PluginBridge consumes it with null checks and load handling. |
| P30 | [Complete server essentials capstone](Academy-P30-Complete-server-essentials-capstone) | Advanced | Capstone plugin combining welcome, rules, announcements, statistics, reports and help in one professionally structured file. |

---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
