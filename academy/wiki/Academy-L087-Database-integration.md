[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L087 Database integration

| | |
| --- | --- |
| Module | 10 · Advanced development |
| Level | Advanced |
| Time | About 55 minutes |
| Framework | Oxide |

**What you will learn**

- Decide between a JSON data file and a database for a given plugin
- Open a SQLite connection and run a query and a statement with parameter placeholders
- Explain SQL injection and why player input is never joined into SQL text
- Handle database credentials and personal data responsibly

**Before you start**

- [L059 Persistent player data](Academy-L059-Persistent-player-data)
- [L060 Data across server restarts](Academy-L060-Data-across-server-restarts)
- [L014 Dictionaries](Academy-L014-Dictionaries)
- [L085 HTTP requests and external APIs](Academy-L085-HTTP-requests-and-external-APIs)


## In plain English

A plugin that remembers things needs somewhere to keep them. So far the Academy used **JSON data files**: one text file per plugin, read into memory when the plugin loads and written back when the data changes (see [Persistent player data](Academy-L059-Persistent-player-data)). This is simple, readable and good enough for most plugins.

A **database** is a separate program or file that stores information in **tables**, like spreadsheets: a table called `visits` might have one row per player and columns for the player's id and a count. You talk to it in **SQL** (Structured Query Language), a small language of commands such as "select the row where the id equals this" or "add a row". Databases are better than a single JSON file when:

- Several servers must share the same data (a ranking across your whole network).
- The data is large and you only need a few rows at a time instead of loading everything.
- Another program, such as a website, must read or write the same data.

They are worse when the data is small and belongs to one plugin on one server. A database brings extra moving parts: a connection to open and close, SQL to write correctly, credentials to protect, and another thing that can be down. **The honest rule of thumb in this lesson is: start with a data file; move to a database when a real need appears.** That rule is the Academy's judgement, not a rule from Oxide.

Two kinds of database matter to Oxide plugin authors:

- **SQLite**: the whole database is one file on the server's disk. No separate program, no network. Good for one server.
- **MySQL**: a database server running as its own program, reached over the network with a host name, a port, a user name and a password. Good for sharing between servers, and it makes credentials a serious topic.

Most of this lesson is about habits that stop mistakes: write SQL with placeholders instead of gluing text together, never store more than you need, never put passwords in source files, and never hold up the game while waiting for a database.

## Compatibility and framework notes

This lesson targets **Oxide** (`namespace Oxide.Plugins`, `RustPlugin`). Carbon contains matching `MySql` and `SQLite` source files, so an Oxide-style API exists there, but whether every signature matches Oxide's was not compared.

What the Academy's source review confirms (Oxide docs and source):

- SQLite: the library is `Oxide.Core.SQLite.Libraries.SQLite`; `OpenDb(name, plugin)` creates a local database under `oxide/data`; `CloseDb(connection)` closes it.
- MySQL: `Core.MySql.Libraries.MySql`; `OpenDb(host, port, dbName, user, password, plugin)` returns a connection.
- Both libraries are obtained with `Interface.Oxide.GetLibrary<...>()`.
- `Sql.Builder.Append(string sql, params object[] args)` builds a statement; `@0`, `@1` ... in the SQL text are replaced by the extra arguments in order. The class lives in `Oxide.Core.Database`.
- `Query(Sql, Connection, callback)` runs a read; the callback receives a list of rows, each row a dictionary from column name to value. `ExecuteNonQuery(Sql, Connection)` runs a statement that changes data. `Insert`, `Update` and `Delete` exist too; `Delete` reports rows affected through an `Action<int>`. `Connection.LastInsertRowId` exists.
- The source files `Connection.cs`, `IDatabaseProvider.cs` and `Sql.cs` live in Oxide.Core; the MySQL and SQLite extensions live in their own repositories.
- Carbon has a SQL-backed permission store (SQLite file `carbon.perms.db`); that belongs to Carbon's own permission system and is not something plugins use directly.

> **Unverified:** Whether the SQLite and MySQL extensions are part of the default Oxide or Carbon bundle was not confirmed. The Oxide docs call them "extensions" but do not say they are installed by default. Before relying on them, search your server folder for the extension files (see Step 2) and read the extension repositories. If the extension is missing, the plugin will not compile or load.

> **Unverified:** The exact type of the `Query` callback parameter, the thread on which database callbacks run, and the .NET types of returned values (whole numbers may arrive as `long` or `int`) were not read. The example is written so that none of these details matter: it converts values with `Convert`, catches errors and never keeps game objects across a callback longer than needed.

> **Unverified:** Game members such as `BasePlayer` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

> **Unverified:** The "never concatenate player input into SQL" rule is an inference. The Oxide documentation always passes values as separate placeholder arguments but does not warn about injection in so many words. It is nevertheless standard, essential practice.

## Step by step

#### Step 1: Decide whether you need a database

Answer these questions on paper. Will more than one server share this data? Will it hold tens of thousands of rows? Will another program read it? If every answer is no, use a data file and stop here. The example plugin below is intentionally small so you can study the mechanics; in real life a visit counter fits a data file.

#### Step 2: Check the extension

Look for a file with `SQLite` in its name. Where it lives is not settled: Carbon's documentation says its first start moves extension files out of the server's `RustDedicated_Data/Managed` folder into `carbon/extensions`, which suggests that on a stock Oxide server they sit in `RustDedicated_Data/Managed`, while `oxide/extensions` is the folder Oxide's source uses for extensions you add yourself (its exact name on disk was not confirmed). Search all three places.

Windows (PowerShell):

```powershell
Get-ChildItem "C:\rustserver" -Recurse -Filter "*SQLite*" -ErrorAction SilentlyContinue | Select-Object -First 20 FullName
```

Ubuntu (bash):

```bash
find ~/rustserver -iname '*sqlite*' 2>/dev/null | head -20
```

If nothing is listed, the extension is probably not installed. (The search can be slow on a large server folder; it only reads file names.) The Oxide organisation keeps the extensions in separate repositories named `Oxide.SQLite` and `Oxide.MySQL`; get it from there and follow its instructions. Do not download files from unknown sources.

#### Step 3: Create the plugin

Create `VisitCounter.cs` in `oxide/plugins` (Carbon: `carbon/plugins`).

Windows (PowerShell):

```powershell
Set-Location "C:\rustserver\oxide\plugins"
notepad VisitCounter.cs
```

Ubuntu (bash):

```bash
cd ~/rustserver/oxide/plugins
nano VisitCounter.cs
```

Paste the complete example and save.

#### Step 4: Load and test

The plugin creates its database file in `oxide/data` the first time it loads. Join the server; the plugin counts your visit. Type `/visits` to see your own count.

#### Step 5: Look at the data outside the plugin

Optionally open the database file with a SQLite viewer on your own machine, copied from the server. Treat the copy like any personal data: delete it when finished.

## Complete example

Framework: Oxide, using the Oxide SQLite extension. Source-reviewed only: not compiled, not executed, not runtime-qualified.

**VisitCounter.cs** (complete file)

```csharp
using System;
using System.Collections.Generic;
using Oxide.Core;
using Oxide.Core.Database;

namespace Oxide.Plugins
{
    [Info("VisitCounter", "WildCat Studio", "1.0.0")]
    [Description("Counts how many times each player has joined, using a SQLite database.")]
    public class VisitCounter : RustPlugin
    {
        private const string UsePermission = "visitcounter.use";

        private Oxide.Core.SQLite.Libraries.SQLite sqlite;
        private Connection connection;
        private readonly Dictionary<string, DateTime> lastLookup = new Dictionary<string, DateTime>();

        private void Init()
        {
            permission.RegisterPermission(UsePermission, this);
        }

        private void OnServerInitialized()
        {
            try
            {
                sqlite = Interface.Oxide.GetLibrary<Oxide.Core.SQLite.Libraries.SQLite>();
                connection = sqlite.OpenDb("VisitCounter.db", this);
                Sql create = Sql.Builder.Append(
                    "CREATE TABLE IF NOT EXISTS visits (steam_id TEXT PRIMARY KEY, visit_count INTEGER NOT NULL)");
                sqlite.ExecuteNonQuery(create, connection);
            }
            catch (Exception ex)
            {
                connection = null;
                PrintError("Database could not be opened: " + ex.GetType().Name);
                PrintWarning("Check that the data folder exists and is writable, and that no other program has the database open.");
            }
        }

        private void Unload()
        {
            if (sqlite != null && connection != null)
            {
                sqlite.CloseDb(connection);
                connection = null;
            }
        }

        private void OnPlayerConnected(BasePlayer player)
        {
            if (connection == null)
            {
                return;
            }
            RecordVisit(player.UserIDString);
        }

        private void RecordVisit(string steamId)
        {
            Sql select = Sql.Builder.Append(
                "SELECT visit_count FROM visits WHERE steam_id = @0", steamId);

            sqlite.Query(select, connection, rows =>
            {
                try
                {
                    if (connection == null)
                    {
                        return;
                    }
                    if (rows == null || rows.Count == 0)
                    {
                        Sql insert = Sql.Builder.Append(
                            "INSERT INTO visits (steam_id, visit_count) VALUES (@0, @1)", steamId, 1);
                        sqlite.ExecuteNonQuery(insert, connection);
                    }
                    else
                    {
                        int count = Convert.ToInt32(rows[0]["visit_count"]);
                        Sql update = Sql.Builder.Append(
                            "UPDATE visits SET visit_count = @0 WHERE steam_id = @1", count + 1, steamId);
                        sqlite.ExecuteNonQuery(update, connection);
                    }
                }
                catch (Exception ex)
                {
                    PrintWarning("Could not record a visit: " + ex.GetType().Name);
                    PrintWarning("Check free disk space and that the database is not locked by another program.");
                }
            });
        }

        [ChatCommand("visits")]
        private void CmdVisits(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, UsePermission))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }
            if (connection == null)
            {
                player.ChatMessage("The visit counter is not available right now.");
                return;
            }

            DateTime last;
            if (lastLookup.TryGetValue(player.UserIDString, out last) && (DateTime.UtcNow - last).TotalSeconds < 10)
            {
                player.ChatMessage("Please wait a few seconds before asking again.");
                return;
            }
            lastLookup[player.UserIDString] = DateTime.UtcNow;

            Sql select = Sql.Builder.Append(
                "SELECT visit_count FROM visits WHERE steam_id = @0", player.UserIDString);

            sqlite.Query(select, connection, rows =>
            {
                if (player == null || !player.IsConnected)
                {
                    return;
                }
                try
                {
                    if (rows == null || rows.Count == 0)
                    {
                        player.ChatMessage("No visits are recorded for you yet.");
                        return;
                    }
                    int count = Convert.ToInt32(rows[0]["visit_count"]);
                    player.ChatMessage("You have joined this server " + count + " times.");
                }
                catch (Exception)
                {
                    player.ChatMessage("The visit counter gave an unreadable answer.");
                }
            });
        }

        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            lastLookup.Remove(player.UserIDString);
        }
    }
}
```

## How the code works

**Usings.** `Oxide.Core` provides `Interface`. `Oxide.Core.Database` provides `Connection` and `Sql`. The SQLite library is written with its full name `Oxide.Core.SQLite.Libraries.SQLite` so the line shows exactly which extension is needed.

**Fields.** `sqlite` is the library object, `connection` the open database, and `lastLookup` remembers when each player last typed `/visits` so repeated commands are limited. The field `readonly Dictionary` is initialised in the declaration; the plugin has no constructor of its own.

**Opening the database.** `OnServerInitialized` obtains the library with `Interface.Oxide.GetLibrary<...>()` and opens a database called `VisitCounter.db`. The Oxide docs say the file is created under `oxide/data`; the file name is your choice. It then runs `CREATE TABLE IF NOT EXISTS`, which makes the table once and does nothing on later loads. The whole block is in `try`/`catch`: if the extension is missing or the file cannot be created, the plugin prints an error and keeps `connection` as `null`, and every later method checks for `null` first.

**Placeholders.** Look at `Sql.Builder.Append("SELECT visit_count FROM visits WHERE steam_id = @0", steamId)`. The text of the statement contains `@0`; the value follows as a separate argument. The database library puts the value in safely; it is never treated as SQL commands. This is the central habit of the lesson.

**Recording a visit.** `RecordVisit` queries for the player's row. The callback (the lambda `rows => { ... }`) runs when the answer is ready. If there is no row, it inserts one with a count of 1; otherwise it reads the number with `Convert.ToInt32` and writes the number plus one back. The conversion handles whichever whole-number type the library returns. Everything inside is guarded by `try`/`catch` and a check that the connection is still open, because a plugin reload could have closed it.

**The command.** `/visits` checks permission, checks the connection, applies a ten-second per-player limit, then queries for the player's own row only. The command never accepts an id from the player, so a player cannot read someone else's count. The callback checks `player.IsConnected` before replying, since the player could have left while the query ran.

**Cleanup.** `Unload` closes the database, and `OnPlayerDisconnected` removes the player's entry from the rate-limit dictionary so it does not grow forever.

## Expected behavior

If the SQLite extension is present and the plugin loads, you should see no errors. A database file should appear in the `oxide/data` folder. Joining the server should create or update your row; typing `/visits` with the permission `visitcounter.use` should reply with a count that rises by one each time you reconnect. Without the permission you should see the permission message. If the extension is missing you should see a compile or load error, or the "Database could not be opened" line, and `/visits` should say the counter is unavailable.

## Common mistakes

- **Gluing player input into SQL.** `"... WHERE name = '" + name + "'"` lets a crafted name rewrite the statement. Use `@0` placeholders.
- **Assuming the extension exists.** A missing extension is a load or compile error, not a silent no-op.
- **Not closing the connection in `Unload`.** Repeated reloads can leave files locked or connections open.
- **Holding `BasePlayer` objects in a callback for a long time.** Re-check `IsConnected` or look the player up again.
- **Casting values directly.** `(int)rows[0]["visit_count"]` fails when the library returns `long`. Use `Convert`.
- **Forgetting the table exists check.** Without `IF NOT EXISTS` the second load errors out.
- **Storing the MySQL password in source.** See Security considerations.
- **Using a database where a data file would do.** More code, more failure modes, no gain.
- **File name and class name mismatch, or a class declaration over two lines.** The plugin will not load.

## Troubleshooting

| Symptom | Likely cause | What to do |
| --- | --- | --- |
| Compile error: namespace `SQLite` does not exist | Extension not installed or not referenced | Check the extensions folder; install the extension from its repository |
| "Database could not be opened" | Folder not writable, wrong name, extension fault | Read the message text after the colon; check disk permissions |
| Counts never change | Query callback not firing or an exception swallowed | Look for "Could not record a visit" warnings in the console |
| `/visits` says "no visits recorded" | You joined before the plugin loaded | Reconnect once |
| Count jumps oddly | Two plugins writing the same table, or a manual edit | Use a unique table name per plugin |
| Lag when many players join | Too much work per hook | Batch writes from a timer (see Performance) |
| MySQL connection fails | Wrong host, port or credentials, or the firewall blocks the port | Test the credentials from the server machine with the database's own client |

## Security considerations

#### SQL injection

The naive version builds the statement by joining text:

*Fragment, not a complete file:*

```csharp
// UNSAFE: the player's name becomes part of the SQL text.
string name = player.displayName;
Sql bad = Sql.Builder.Append("SELECT visit_count FROM visits WHERE name = '" + name + "'");
sqlite.Query(bad, connection, rows => { /* ... */ });
```

If a player sets their display name to something like `x' OR '1'='1`, the statement the database sees changes meaning and may return every row. Worse names can end the statement and start a new one that deletes data. This attack is called **SQL injection**: input that was meant to be data is interpreted as commands. The safe version keeps the SQL text fixed and passes the value separately:

*Fragment, not a complete file:*

```csharp
Sql good = Sql.Builder.Append("SELECT visit_count FROM visits WHERE steam_id = @0", player.UserIDString);
sqlite.Query(good, connection, rows => { /* ... */ });
```

The rule has no exceptions: **no value that came from a player, a chat line, a command argument or a web response is ever concatenated into SQL text**. Table and column names cannot be placeholders, so choose them from a fixed list in your code, never from input.

#### Credentials

A MySQL connection needs a host, port, database name, user name and password. The password belongs in the plugin's configuration file (and, on Carbon, optionally in the Carbon Vault described in [Carbon-specific features and compatibility](Academy-L088-Carbon-specific-features-and-compatibility)), never in the source file, a log line, a chat message, a screenshot or a public configuration example. Create a database user just for the plugin with only the rights it needs (read and write on its own tables, not administrator rights). Do not expose the database port to the whole internet; allow only the game server's address. How MySQL traffic is protected on the network was not covered by the sources the Academy reviewed, so keep MySQL on the same machine or a private network where possible.

#### Personal data

A Steam id tied to behaviour is personal data. The example stores the id and a count only: no name, no address, no chat. Keep it that way. Decide how long you keep records, delete rows when players ask or after a wipe period (see [Wipes and data lifetime](Academy-L104-Wipes-and-data-lifetime)), and restrict who can open the database file or backups. [Credentials and player privacy](Academy-L093-Credentials-and-player-privacy) covers the wider rules.

#### Commands

A command that reads from a database must check permission, limit its rate and read only what the caller is allowed to see. The example reads the caller's own row only.

## Performance considerations

- The example does a read and a write per join. On a busy server with many joins at once that is a burst of small queries. For heavier use, collect changes in memory and write them in a batch from a timer every few seconds.
- Never run a database call inside a hot hook (per-tick or per-hit). Writing on every damage event would flood the database.
- Do not hold game objects across callbacks; keep the id.
- Whether database callbacks run on the main thread was not confirmed. Treat every callback as possibly delayed, keep it short and avoid long loops inside.
- Close connections in `Unload` and open them once, not per command.
- Index (mark as quickly searchable) the columns you search by. The primary key on `steam_id` already is.
- Query only the rows and columns you need; `SELECT *` over a large table in a command causes visible stalls.
- A JSON data file loaded once into a `Dictionary` is faster for small data than a query per lookup. If the data fits comfortably in memory, prefer memory plus periodic saves.

## Practice exercises

1. **Choose the store.** For each plugin idea, say data file or database and why: a per-player home location, a ranking shared by three servers, a list of the five most recent chat reports, a website showing live kill statistics.
2. **Spot the injection.** Mark everything wrong in: `Sql.Builder.Append("DELETE FROM visits WHERE steam_id = '" + args[0] + "'")`.
3. **Add a total.** Add an admin command `/visitstotal` (own permission) that reports how many players have a row, using `SELECT COUNT(*) AS total FROM visits`.
4. **Delete on request.** Add a command that lets a player delete their own row, using a placeholder and confirming only after the delete statement has run.
5. **Migrate.** Write the plan (not code) for moving the data from a JSON file `oxide/data/VisitCounter.json` into the table, including what happens if the JSON file is malformed.

## Exercise solutions

<details>
<summary>Solution 1</summary>

Home location: data file (small, per server, per player). Shared ranking across three servers: database (shared). Five most recent reports: data file or even memory. Website with live statistics: database, because another program must read it.

</details>


<details>
<summary>Solution 2</summary>

The value `args[0]` comes straight from the player and is glued into the statement, so it is injectable. There is no argument-count check (a missing argument throws). There is no permission check. There is no confirmation or limit on a destructive command. The safe form is `Sql.Builder.Append("DELETE FROM visits WHERE steam_id = @0", id)`, with the id validated and the caller permitted.

</details>


<details>
<summary>Solution 3</summary>

*Fragment, not a complete file:*

```csharp
Sql total = Sql.Builder.Append("SELECT COUNT(*) AS total FROM visits");
sqlite.Query(total, connection, rows =>
{
    if (rows == null || rows.Count == 0) return;
    int count = Convert.ToInt32(rows[0]["total"]);
    player.ChatMessage("Players recorded: " + count);
});
```

Register a second permission such as `visitcounter.admin` and check it first. The value types returned for `COUNT` are unverified, which is why `Convert` is used.

</details>


<details>
<summary>Solution 4</summary>

Use `Sql.Builder.Append("DELETE FROM visits WHERE steam_id = @0", player.UserIDString)` with `ExecuteNonQuery`. The statement uses the caller's own id taken from the player object, never from an argument, so nobody can delete another player's row. Confirm to the player after the call returns without an exception.

</details>


<details>
<summary>Solution 5</summary>

Check that the file exists and the table is empty or whether duplicates should merge. Read the JSON inside `try`/`catch`; on malformed content log a warning and leave the JSON file untouched so nothing is lost. Insert each entry with a placeholder statement. Do it once, record that it was done (for example by renaming the JSON file after success), and test on a copy first.

</details>


## Knowledge check

**Question:** What is the safest way to put a player's Steam id into a SQL statement with the Oxide database library?

- Join it into the text with `+`
- Use string interpolation
- Use a placeholder such as `@0` and pass the id as a separate argument to `Sql.Builder.Append`
- Remove spaces from the id first

<details>
<summary>Show the answer</summary>

**Answer:** Use a placeholder such as `@0` and pass the id as a separate argument to `Sql.Builder.Append`

A placeholder keeps data and commands apart, which prevents SQL injection.

</details>


**Question:** When is a plain JSON data file the better choice?

- When three servers must share the data
- When a website must read the data
- When the data is small and belongs to one plugin on one server
- Never

<details>
<summary>Show the answer</summary>

**Answer:** When the data is small and belongs to one plugin on one server

A data file is simpler and has fewer failure points. Databases pay off for shared, large or externally read data.

</details>


**Question:** Where should a MySQL password live?

- In the plugin's source file
- In the plugin's configuration file, never in source, logs or screenshots
- In a chat command argument
- In the plugin's description attribute

<details>
<summary>Show the answer</summary>

**Answer:** In the plugin's configuration file, never in source, logs or screenshots

Source files get copied and published; the configuration file stays on the server and can be excluded from sharing.

</details>


**Question:** What do the Oxide docs say about whether the SQLite and MySQL extensions are in the default bundle?

- They are always installed
- They are never installed
- The docs call them extensions but do not confirm they ship by default, so check your server
- They are built into the game

<details>
<summary>Show the answer</summary>

**Answer:** The docs call them extensions but do not confirm they ship by default, so check your server

The Oxide database guide does not state the default bundle contents; the Academy marks this unverified.

</details>


## Further reading

- [Oxide database guide](https://github.com/OxideMod/Oxide.Docs/tree/main/docs/guides/developers/database.md): connections, `Sql.Builder`, query and statement methods.
- [Oxide.Core database source folder](https://github.com/OxideMod/Oxide.Core/tree/develop/src/Database): `Connection`, `IDatabaseProvider` and `Sql` implementations.
- [Oxide data storage guide](https://github.com/OxideMod/Oxide.Docs/tree/main/docs/guides/developers/data-storage.md): JSON data files, which are often the better choice.
- [Carbon SQL permissions news post](https://github.com/CarbonCommunity/Carbon.Documentation/tree/main/docs/news/carbon/sql-permissions.md): Carbon's own SQLite-backed permission store.


---

← [L086 Discord webhook integrations](Academy-L086-Discord-webhook-integrations) | [L088 Carbon-specific features and compatibility](Academy-L088-Carbon-specific-features-and-compatibility) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
