[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L038 Player connections and disconnections

| | |
| --- | --- |
| Module | 5 · Hooks and game events |
| Level | Intermediate |
| Time | About 40 minutes |
| Framework | Oxide |

**What you will learn**

- Name the hooks that fire before, during and after a player joins and leaves
- Explain what returning a string, false, true or null does in CanClientLogin and CanUserLogin
- Avoid logging a connection twice when both the Rust and the Covalence hook exist
- Write a connection log that cleans player-controlled text and limits its own size

**Before you start**

- [L036 Finding and interpreting hook documentation](Academy-L036-Finding-and-interpreting-hook-documentation)
- [L037 Plugin and server lifecycle](Academy-L037-Plugin-and-server-lifecycle)
- [L029 Console logging](Academy-L029-Console-logging)


## In plain English

A player's visit to your server has a beginning, a middle and an end, and each stage has hooks. First the server decides whether to let the player in at all: that is the **login check**. Then the player is approved and the game creates a player object for them: they have **connected**. Later they leave, or they are removed by a **kick** (the server removes them but they may return) or a **ban** (the server refuses them from then on): they have **disconnected**.

A **connection log** is a record of those moments. Administrators use one to answer questions such as "who was online when the base was raided?" and "did this player really join at 14:05?". It is also the first real plugin in the Academy that touches information about people, so this lesson also teaches care: do not store more than you need, do not trust names that players choose, and do not let a log grow without limit.

Two vocabulary points before the details:

- A **Covalence** hook is one from the framework's cross-game layer. Oxide supports many games, and Covalence is the part that treats players the same way in all of them. Covalence hooks begin with `OnUser` and receive an `IPlayer` (a game-neutral player). The Rust-specific hooks begin with `OnPlayer` and receive a `BasePlayer`, Rust's own player object. For several events Oxide calls both. If you implement both, your code runs twice for one event.
- An **identifier** (steam id, user id) is the number that uniquely names an account. A player's display name is not unique and can be changed; use the id when you need to recognise someone.

## Compatibility and framework notes

This lesson targets **Oxide** and Rust-specific hooks. Every hook below is listed in the Oxide hook data. The Oxide documentation does not mark Carbon equivalents, so on Carbon check the [Carbon hook reference](https://carbonmod.gg/references/hooks/) before relying on a hook. The data file API (`Interface.Oxide.DataFileSystem`) has the same shape on Carbon, and the file location differs: Oxide uses `oxide/data/`, Carbon uses `carbon/data/`.

What is the same: the hook names and the idea of the order of events. What may differ: details of return rules on Carbon, and which hooks exist. State that you have not confirmed this before you tell a Carbon server owner that the plugin works there.

> **Unverified:** Game members such as `BasePlayer`, `BasePlayer.displayName`, `BasePlayer.UserIDString` and `Connection` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

> **Unverified:** The sources used for this course do not record whether a player is fully loaded when `OnPlayerConnected` fires (the sources say the player "may still be loading" and that sleeper and respawn state varies). Do not hand out items or teleport a player in that hook without checking on your own server.

## Step by step

### Step 1: Learn the order of events

For a normal join the sources used for this course show this order:

1. `CanClientLogin(Connection connection)` and `CanUserLogin(string playerName, string connectionId, string connectionIp)` are asked whether the player may log in. Both hooks are called; a non-null result from the first masks the second.
2. `OnUserApprove` and `OnUserApproved` run after the login checks.
3. `OnUserConnected(IPlayer iplayer)` fires, then `OnPlayerConnected(BasePlayer player)`.
4. Later `OnPlayerDisconnected(BasePlayer basePlayer, string strReason)` fires just before the game's own disconnect code, and `OnUserDisconnected(IPlayer iplayer, string reason)` follows from the framework's handler before the player is removed from the cross-game list.
5. Kicks and bans have their own hooks: `OnPlayerKicked`, `OnUserKicked`, `OnPlayerBanned`, `OnUserBanned`, `OnPlayerUnbanned`, `OnUserUnbanned`.

### Step 2: Decide which hooks you need

A connection log needs one hook for join and one for leave. Choose the Rust-specific pair (`OnPlayerConnected` and `OnPlayerDisconnected`) because it gives you a `BasePlayer`. Do not implement `OnUserConnected` as well.

### Step 3: Create the file

Create `ConnectionLog.cs` in `oxide/plugins` (Carbon: `carbon/plugins`). On Windows (PowerShell):

```powershell
Set-Location "C:\RustServer\oxide\plugins"
New-Item -ItemType File -Name "ConnectionLog.cs"
```

On Ubuntu (bash):

```bash
cd ~/rustserver/oxide/plugins
touch ConnectionLog.cs
```

Paste the code from the next section and save.

### Step 4: Join, leave, reload

Join the server, wait a moment, leave, and read the console. Then run `oxide.reload ConnectionLog` (Carbon: `c.reload ConnectionLog`) and check the data file.

### Step 5: Read the data file

The plugin writes `ConnectionLog.json` in the data folder: `oxide/data/` on Oxide, `carbon/data/` on Carbon. Open it with a text editor. The file is saved when the server saves and when the plugin unloads.

## Complete example

`ConnectionLog` records join and leave events in memory, keeps at most 200 entries, cleans names, and saves the list as JSON. It deliberately does not record IP addresses. It is source-reviewed only: not compiled, not executed, not runtime-qualified. See also the related project [Connection logging](Academy-P07-Connection-logging).

**ConnectionLog.cs** (complete file)

```csharp
using System;
using System.Collections.Generic;
using System.Text;
using Oxide.Core;

namespace Oxide.Plugins
{
    [Info("Connection Log", "YourName", "1.0.0")]
    [Description("Records recent player connections and disconnections in a bounded data file.")]
    public class ConnectionLog : RustPlugin
    {
        private const string DataName = "ConnectionLog";
        private const int MaxEntries = 200;
        private const int MaxTextLength = 32;

        private class LogEntry
        {
            public string TimeUtc;
            public string UserId;
            public string Name;
            public string Event;
            public string Detail;
        }

        private class StoredData
        {
            public List<LogEntry> Entries = new List<LogEntry>();
        }

        private StoredData data;

        private void Loaded()
        {
            try
            {
                data = Interface.Oxide.DataFileSystem.ReadObject<StoredData>(DataName);
            }
            catch (Exception ex)
            {
                PrintWarning($"Could not read {DataName}, starting with an empty log: {ex.GetType().Name}");
                PrintWarning("Check the data file with a JSON validator and keep a copy of it before changing anything.");
                data = new StoredData();
            }

            if (data == null)
            {
                data = new StoredData();
            }

            if (data.Entries == null)
            {
                data.Entries = new List<LogEntry>();
            }
        }

        private void OnPlayerConnected(BasePlayer player)
        {
            if (player == null)
            {
                return;
            }

            Record(player, "connected", string.Empty);
        }

        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            if (player == null)
            {
                return;
            }

            Record(player, "disconnected", reason);
        }

        private void OnServerSave()
        {
            SaveData();
        }

        private void Unload()
        {
            SaveData();
            data = null;
        }

        private void Record(BasePlayer player, string eventName, string detail)
        {
            if (data == null)
            {
                return;
            }

            var entry = new LogEntry
            {
                TimeUtc = DateTime.UtcNow.ToString("u"),
                UserId = player.UserIDString,
                Name = Clean(player.displayName),
                Event = eventName,
                Detail = Clean(detail)
            };

            data.Entries.Add(entry);

            while (data.Entries.Count > MaxEntries)
            {
                data.Entries.RemoveAt(0);
            }

            Puts($"{entry.Event}: {entry.Name} ({entry.UserId}) {entry.Detail}");
        }

        private static string Clean(string text)
        {
            if (string.IsNullOrEmpty(text))
            {
                return string.Empty;
            }

            var builder = new StringBuilder(text.Length);

            foreach (char c in text)
            {
                if (char.IsControl(c))
                {
                    continue;
                }

                builder.Append(c);

                if (builder.Length >= MaxTextLength)
                {
                    break;
                }
            }

            return builder.ToString();
        }

        private void SaveData()
        {
            if (data == null)
            {
                return;
            }

            Interface.Oxide.DataFileSystem.WriteObject(DataName, data);
        }
    }
}
```

## How the code works

**The usings.** `using System;` gives `Exception` and `DateTime`. `System.Collections.Generic` gives `List`. `System.Text` gives `StringBuilder`, a tool for building text efficiently. `Oxide.Core` gives `Interface`, the entry point to the data file system.

**The constants.** `MaxEntries` and `MaxTextLength` are the plugin's own limits. Keeping them as named constants makes the rules visible and easy to change.

**The two small classes.** `LogEntry` is the shape of one record: a time, an id, a name, an event word and a detail text. `StoredData` is the shape of the whole file: a list of entries. These simple classes with public fields are what the JSON reader and writer use. `private class` means they can only be used inside this plugin.

**`Loaded()`.** Reads the data file. The sources used for this course say `ReadObject` creates and writes a default object if the file is missing, and that it throws if the file holds broken JSON, so the call sits inside `try`/`catch`. A **`try`/`catch`** block runs the code in `try`, and if an error happens it jumps to `catch` instead of crashing. The plugin warns and starts with an empty log, then repairs the other two possibilities: the reader returned null, or the list inside is null.

**`OnPlayerConnected` and `OnPlayerDisconnected`.** Each guards against a null player, then calls the shared method `Record`. The documented signatures are `void OnPlayerConnected(BasePlayer player)` and `void OnPlayerDisconnected(BasePlayer basePlayer, string strReason)`; the parameter names in your code are free. Neither hook has a return behaviour, so both are `void`.

**`Record`.** Builds an entry, adds it to the list, and removes the oldest entries while the list is longer than `MaxEntries`. This keeps memory and file size bounded no matter how many people join. It writes a console line with `Puts`. The id and the cleaned name are recorded, and no IP address, because an address is personal data and the plugin does not need it.

**`Clean`.** Removes control characters (line breaks and similar) and stops at 32 characters. This is the safer version of the naive `Puts("Welcome " + player.displayName)` in [Event-driven programming](Academy-L035-Event-driven-programming).

**`OnServerSave` and `Unload`.** Both call `SaveData`, so a reload between server saves does not lose the log. `WriteObject` writes the object to `ConnectionLog.json` in the data folder.

## Expected behavior

If the plugin loads, joining the server should print a line beginning with `connected:` followed by your cleaned name and id, and leaving should print a line beginning with `disconnected:` with the reason text. After a server save or after reloading the plugin, a file named `ConnectionLog.json` should appear in the data folder (`oxide/data/` or `carbon/data/`) with entries in order, oldest first. After many joins the file should never contain more than 200 entries. If you damage the JSON by hand and reload, the console should show the warning and the plugin should start with an empty log (and the broken file will be overwritten at the next save, so keep a copy).

How long the reason text is, and whether a connection that fails the login check appears here, depends on the game. A player who is refused at the login check never becomes a `BasePlayer`, so this plugin should not log them; that is an expectation, not a tested result.

## Common mistakes

- **Logging twice.** Implementing both `OnUserConnected(IPlayer)` and `OnPlayerConnected(BasePlayer)` prints each join twice, because Oxide fires both. Choose one family.
- **Returning `true` to reject a login.** In `CanUserLogin` only a string or `false` rejects; `true` does not.
- **Using a player's name to recognise them.** Names change and can be copied. Use `UserIDString`.
- **Trusting that `OnPlayerConnected` means "ready".** The sources used for this course say the player may still be loading.
- **Unbounded logs.** A list that is never trimmed grows forever and makes the file larger at every save.
- **Overwriting a broken file without a backup.** After a read error, the next save replaces the damaged file. Rename the damaged file first if it matters.
- **Storing IP addresses by default.** It is personal data. If you need it, say so in the plugin description, restrict who can read the file and delete old data.
- **Class name and file name differ.** `ConnectionLog.cs` must hold `class ConnectionLog`.

## Troubleshooting

| Symptom | Likely cause | What to do |
| --- | --- | --- |
| Nothing prints on join | Hook name or parameter types wrong | Compare with the hook pages |
| Every join prints twice | Both Rust and Covalence hooks implemented | Remove one pair |
| No data file appears | The server has not saved yet | Reload the plugin or wait for a save; check `oxide/data/` or `carbon/data/` |
| Warning "Could not read" on load | The JSON file is damaged | Fix or delete the file; the plugin starts empty |
| Names show as blank | The name contained only control characters, or was empty | Fall back to the id in the console line |
| Player locked out after you added `CanUserLogin` | You returned `false` for all cases | Return `null` unless a specific rule matches |

## Security considerations

A connection log stores two kinds of risky input: text a player chooses (the name and in some paths the reason) and information about real people. Take them in turn.

The naive version writes the name as it arrives:

*Fragment, not a complete file:*

```csharp
private void OnPlayerConnected(BasePlayer player)
{
    // Naive: the name is player-controlled, unlimited in length and unfiltered.
    Puts("connected: " + player.displayName);
    data.Entries.Add(new LogEntry { Name = player.displayName });
}
```

This is unsafe because players choose their names. A very long name inflates your file; names containing line breaks can fake extra log lines; and if another tool or a website later displays the file, the name becomes input to that tool. The sources used for this course record that Oxide itself strips angle-bracket tags from the name at authentication, which helps with rich text, but it does not limit length or remove control characters. The safe version is the `Clean` method above, plus a cap on the number of entries.

Login hooks are a second risk. A plugin that rejects logins is a gate, and a mistake locks players out. Never decide by name:

*Fragment, not a complete file:*

```csharp
private object CanUserLogin(string playerName, string connectionId, string connectionIp)
{
    // Naive: any player can rename themselves, and other players with the word are locked out.
    if (playerName.Contains("griefer"))
    {
        return false;
    }

    return null;
}
```

This fails in both directions: a banned person simply changes their name, and an innocent player called "Griefer-Hunter" is locked out. The safer version compares the **id** against a list the server owner maintains, returns a **string reason** so the player sees why, and returns `null` otherwise:

*Fragment, not a complete file:*

```csharp
private object CanUserLogin(string playerName, string connectionId, string connectionIp)
{
    if (blockedIds.Contains(connectionId))
    {
        return "You are not allowed to join this server.";
    }

    return null;
}
```

Remember the exact rule: returning a string rejects with that reason, returning `false` rejects with the default connection-rejected message, and returning anything else (including `null` and `true`) allows the login. The server's own ban list (`OnPlayerBanned` fires when it changes) is the proper tool for bans; do not build a second, weaker one without a reason. Finally, treat the log file as private: do not publish it, do not paste it in public support threads, and delete entries you no longer need.

## Performance considerations

Connection hooks fire once per login or logout, so a short handler is fine. What costs time is what you do inside them. The example does a list insert and a bounded removal of the oldest entry, which is cheap for 200 entries (removing from the start of a list moves the other items, so keep the limit modest). It writes to disk only on server save and unload, not on every event; writing a file on every join adds disk work to the busiest moment, when a wave of players connects after a restart.

Avoid expensive calls in `CanUserLogin`: it runs before the player exists, on the main thread, and a slow check delays everyone queuing to log in. Never call a web service inside it. If you must check an external list, fetch the list on a timer into memory and test the in-memory copy. Finally, hooks such as `OnPlayerTick` and `OnPlayerInput` are very hot; you do not need them to know who is online. `BasePlayer.activePlayerList` already lists connected players.

## Practice exercises

1. Run the plugin, join and leave twice, and compare the data file with the console lines. List which three differences you see between them, if any.
2. Add an `OnPlayerKicked(BasePlayer instance, string reason, bool reserveSlot)` handler that records a `kicked` entry. Read the hook page first.
3. Change the log so the oldest entries are removed when they are more than seven days old, instead of by count.
4. Add a console command `connectionlog.recent` that replies with the last five entries, but only to an identified player who holds a permission you register (for example `connectionlog.admin`). Think about who can type a console command and what the reply should contain.
5. Explain what could go wrong if a plugin implemented `CanClientLogin` and returned `false` unconditionally, and how you would recover a server where that happened.

## Exercise solutions

<details>
<summary>Solution 1</summary>

The data file stores every event in order, includes the UTC time and the user id, and is written only at save or unload, so it can lag behind the console. The console shows each event immediately. If you see names shortened to 32 characters or missing control characters, that is the `Clean` method at work. Your own list may differ; the point is to see that two views of one event differ in timing and format.

</details>


<details>
<summary>Solution 2</summary>

*Fragment, not a complete file:*

```csharp
private void OnPlayerKicked(BasePlayer instance, string reason, bool reserveSlot)
{
    if (instance == null)
    {
        return;
    }

    Record(instance, "kicked", reason);
}
```
The hook list records a second overload `(Connection connection, string toString)` fired from an anti-cheat action. This handler matches only the first form, which is the one that has a `BasePlayer`.

</details>


<details>
<summary>Solution 3</summary>

Remove from the front while the first entry is older than the limit. Parse the stored time, or store a `DateTime` instead of a string.

*Fragment, not a complete file:*

```csharp
private void Trim()
{
    DateTime limit = DateTime.UtcNow.AddDays(-7);

    while (data.Entries.Count > 0)
    {
        DateTime when;
        if (!DateTime.TryParse(data.Entries[0].TimeUtc, out when) || when >= limit)
        {
            break;
        }

        data.Entries.RemoveAt(0);
    }
}
```
Keep the count limit as well so a burst of activity cannot grow the file.

</details>


<details>
<summary>Solution 4</summary>

Use the console command attribute form with `ConsoleSystem.Arg`. Anyone who can reach the F1 console may type a plugin's console command, so the command must refuse a caller it cannot identify and check a permission for everyone else. Register the permission in `Init` with `permission.RegisterPermission("connectionlog.admin", this);`.

*Fragment, not a complete file:*

```csharp
[ConsoleCommand("connectionlog.recent")]
private void CmdRecent(ConsoleSystem.Arg arg)
{
    BasePlayer caller = arg.Player();
    if (caller == null)
    {
        arg.ReplyWith("This command needs an identified caller.");
        return;
    }

    if (!permission.UserHasPermission(caller.UserIDString, "connectionlog.admin"))
    {
        arg.ReplyWith("You do not have permission to do that.");
        return;
    }

    if (data == null)
    {
        return;
    }

    int start = Math.Max(0, data.Entries.Count - 5);

    for (int i = start; i < data.Entries.Count; i++)
    {
        LogEntry e = data.Entries[i];
        arg.ReplyWith($"{e.TimeUtc} {e.Event} {e.Name} ({e.UserId})");
    }
}
```
The sources used for this course do not confirm how to identify the server console, so an unidentified caller is always refused rather than trusted. An operator at the server console can read the log file instead, or use a player account that holds the permission. The reply contains player names and ids, so only grant the permission to people who may see them (see [Credentials and player privacy](Academy-L093-Credentials-and-player-privacy)).

</details>


<details>
<summary>Solution 5</summary>

Returning `false` from `CanClientLogin` rejects every login with the connection-rejected message, so nobody could join, including administrators. Recovery: use the server console (which still works) to unload the plugin that returns `false` (`oxide.unload <PluginName>`, Carbon: `c.unload <PluginName>`), or remove its file from the plugins folder and restart. A `CanClientLogin` result also masks `CanUserLogin`, so another plugin's decision would be hidden. Always return `null` unless a specific rule applies.

</details>


## Knowledge check

**Question:** In `CanUserLogin`, which return value allows the player to join?

- `false`
- A string
- `null` (or `true`)
- `0` only

<details>
<summary>Show the answer</summary>

**Answer:** `null` (or `true`)

A string rejects with that reason and `false` rejects with the default message; null and true allow the login.

</details>


**Question:** Why is implementing both `OnUserConnected` and `OnPlayerConnected` usually a mistake?

- They have different names
- Oxide fires both for one join, so the same work would run twice
- They cannot be loaded together
- One of them does not exist

<details>
<summary>Show the answer</summary>

**Answer:** Oxide fires both for one join, so the same work would run twice

Connect fires `OnUserConnected(IPlayer)` first and then `OnPlayerConnected(BasePlayer)`.

</details>


**Question:** Why does the example clean the display name before storing it?

- Because C# cannot store names
- Because the name is chosen by the player and can be very long or contain control characters
- Because names are secret
- To make the log load faster

<details>
<summary>Show the answer</summary>

**Answer:** Because the name is chosen by the player and can be very long or contain control characters

Player-controlled text should be limited and filtered before it is written anywhere permanent.

</details>


**Question:** What does `OnPlayerDisconnected(BasePlayer basePlayer, string strReason)` return?

- A bool that cancels the disconnect
- Nothing; it only announces the disconnect
- A reason string
- The next player

<details>
<summary>Show the answer</summary>

**Answer:** Nothing; it only announces the disconnect

The hook has no return behaviour and is called before the game's own disconnect code.

</details>


## Further reading

- [Oxide server lifecycle guide](https://docs.oxidemod.com/guides/developers/server-lifecycle): the handshake and disconnect hooks and their order.
- [OnPlayerConnected hook page](https://docs.oxidemod.com/hooks/player/OnPlayerConnected): signature and call site for the join hook.
- [Oxide hook index](https://docs.oxidemod.com/hooks/index): find the kick, ban and login hooks and read their pages.
- [Oxide data files guide for owners](https://docs.oxidemod.com/guides/owners/data-files): where `oxide/data` lives and that files must be valid JSON.
- [Oxide plugin guidelines](https://docs.oxidemod.com/guides/developers/plugin-guidelines): validate input and limit logging.


---

← [L037 Plugin and server lifecycle](Academy-L037-Plugin-and-server-lifecycle) | [L039 Death and respawning](Academy-L039-Death-and-respawning) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
