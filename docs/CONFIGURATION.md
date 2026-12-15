# Configuration reference

Every setting below can be changed without editing a file. Changes are shown first, saved only after you type the phrase on screen, recorded in a history that can be undone, and take effect at the next start. Both platforms use the same names. Nothing here has been confirmed on a real server yet: see [real-system qualification](QUALIFICATION.md).

Ubuntu commands start with `sudo rustctl` (add `--instance NAME` for a server other than the first). Windows commands are run as `./Manage-RustServer.ps1 COMMAND` from the installed folder, or from the menu.

## Settings

| Name | What it is | Allowed values | Default |
|---|---|---|---|
| `hostname` | Server name in the server list | Letters, digits, `_`, spaces and `. , ! ( ) -`, up to 80 characters | chosen at setup |
| `description` | Text shown when a player looks at the server | Letters, digits, `_`, spaces and `. , ! ( ) -`, up to 120 characters | chosen at setup |
| `website` | Link shown with the server | An `https` address | the game's own default |
| `headerimage` | Picture shown with the server | An `https` link to a `.png`, `.jpg` or `.jpeg` file | the game's own default |
| `maxplayers` | Player limit | 1 to 500 | 50 |
| `gamemode` | Rules variant | `vanilla`, `softcore`, `hardcore` | the game's own default |
| `pve` | Players cannot hurt each other | `true` or `false` | the game's own default |
| `seed` | Procedural map seed | 1 to 2147483647 | 1337 |
| `worldsize` | Procedural map size | 1000 to 6000 | 3500 |
| `radiation` | Radiation on or off | `true` or `false` | the game's own default |
| `stability` | Building stability on or off | `true` or `false` | the game's own default |
| `decayscale` | How fast buildings decay | 0 to 9.99 (0 stops decay, 1 is normal Rust) | the game's own default |
| `ip` | Who can join | `127.0.0.1` (this computer only) or `0.0.0.0` (other computers) | `127.0.0.1` |
| `port` | Game port (UDP) | 1024 to 65535 | 28015 for the first server; never shared between servers |
| `queryport` | Server list port (UDP) | 1024 to 65535 | 28017 for the first server; never shared between servers |
| `rcon` | Reserved local port | 1024 to 65535 | 28016 for the first server; used only on this computer, never opened to anyone |
| `backupkeep` (Windows) | Backups kept | 0 keeps all, or 3 to 999 | 0 |
| `backupbeforestart` (Windows) | Verified backup at every managed start | `true` or `false` | `false` |

A setting marked "the game's own default" is passed to the game only once you choose a value; `config reset NAME` or `-` in the editor returns it. On Ubuntu the backup count is set with `rustctl retention` and the backup before start is chosen at setup and changed with `config set backupbeforestart true|false`.

Fixed after installation: the save folder name and the stable or staging build. Ports used by another server on the same computer are refused. A different map seed, size or custom map link starts a new world: you type `NEW WORLD` and the save folder name, a checked backup is made first, and earlier saves are kept.

## Commands

| Command | What it does |
|---|---|
| `config` or `edit` | The editor: numbered list, a number to change one, `/word` to search the list, `h` history, `u` undo, `s` save as a named configuration, `l` load one |
| `config show` | Lists the current settings |
| `config set NAME VALUE` | Changes one setting |
| `config reset NAME` | Returns one setting to its default |
| `config history`, `config restore ID` | Lists recorded changes; brings back the settings from before one |
| `config repair` | If the settings file is damaged or missing, restores the newest usable copy from the history or a backup, after showing every setting |
| `config save NAME`, `config load NAME`, `config saved`, `config delete NAME` | Named configurations. They hold name, description, player limit, map and game settings, never ports, address or owner |
| `presets` | Ready-made choices: `small`, `medium`, `standard`, `large`, `normal-rules`, `peaceful`, `softcore`, `hardcore` |
| `map` | Saved maps, rotation, and the cache of checked custom maps |

Presets are starting points, not performance promises. Under 12 GiB of memory, map sizes above 3000 or more than 25 players bring a warning.

## What is never a setting

- **RCON.** The installer does not offer remote RCON, and no setting opens the reserved port to anyone.
- **The RCON password**, Steam details and anything that would tie a saved configuration to one machine are never stored in a saved configuration or support report. (A backup or export does hold `server.cfg` with it: see [backups](BACKUP_RECOVERY.md).)
- **Save interval.** The installer always starts the game with a 60-second save interval.

## Remote servers

Settings of a server you reach through [remote maintenance](REMOTE.md) are changed on that server with its own manager: the remote client's `NAME config ...` runs the same command there. A hosting panel decides what it allows; the remote client does not change settings through a panel.
