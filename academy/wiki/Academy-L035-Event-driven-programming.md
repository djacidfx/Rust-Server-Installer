[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L035 Event-driven programming

| | |
| --- | --- |
| Module | 5 · Hooks and game events |
| Level | Beginner |
| Time | About 30 minutes |
| Framework | General |

**What you will learn**

- Explain what an event, a hook and a handler are using Rust server examples
- Describe the difference between a hook that only notifies and a hook that can change the outcome
- Write a plugin whose methods run when players connect and disconnect
- Explain why a hook handler must stay short and must never assume the data is valid

**Before you start**

- [L034 Complete beginner utility plugin](Academy-L034-Complete-beginner-utility-plugin)
- [L015 Methods, parameters and return values](Academy-L015-Methods-parameters-and-return-values)


## In plain English

Most of the programs you have written so far run from top to bottom: the server loads your plugin, a command is typed, your method runs. A Rust server is busier than that. Hundreds of things happen every minute: a player connects, a barrel is broken, a rocket is fired, a door is opened. Your plugin cannot know in advance when any of them will happen, so it cannot sit in a loop asking "has anything happened yet?". That would waste the server's time and would still miss things.

Instead, plugins use **event-driven programming**. An **event** is something that happened in the game: "a player connected" or "an entity took damage". The framework (Oxide or Carbon) is the part that watches the game. When an event happens, it announces it by **calling a hook**. A **hook** is a named announcement point that the framework has added to the game's own code. If your plugin contains a **method** (a named block of code, see [Methods, parameters and return values](Academy-L015-Methods-parameters-and-return-values)) with exactly the hook's name and a matching list of **parameters** (the pieces of information the hook hands over), the framework runs your method at that moment. Your method is then called a **handler**: code that handles an event.

Think of a restaurant. You do not stand in the kitchen watching the oven. You give the kitchen a bell, and when the food is ready it rings. A hook is the bell. Your handler is what you do when you hear it. You decide what to do; you do not decide when the bell rings.

Two things make hooks different from ordinary methods you call yourself:

- You never write the line that calls a handler. The server calls it. If you do not write a method with the right name, nothing happens and nothing complains.
- The server waits for your handler to finish. Rust is a real-time game and your handler runs on the same **main thread** (the single path of execution that runs the game) as everything else. A slow handler makes the whole server stutter. This lesson returns to that point several times because it is the most important habit in plugin development.

Hooks come in two broad flavours:

- **Notifications.** "This happened." Your handler can react, but it cannot change the outcome. `OnPlayerConnected` is one. A notification handler has the return type `void`, meaning it hands back nothing.
- **Questions or interventions.** "This is about to happen; do you want to change that?" Your handler returns a value, and the game looks at it. Depending on the hook, a particular return value cancels the action, replaces a value, or is ignored. The rules differ for every hook, so the following lessons teach them hook by hook. [Hook return values and plugin conflicts](Academy-L044-Hook-return-values-and-plugin-conflicts) collects the patterns.

This lesson stays on the first flavour so you can learn the idea safely.

## Compatibility and framework notes

This lesson is about a general idea, so it applies to every Rust server framework. The code uses the Oxide-style plugin dialect that the whole Academy teaches first: `namespace Oxide.Plugins`, `[Info(...)]` and a class that ends in `RustPlugin`. Carbon loads Oxide-style source plugins, so the same file is expected to load on Carbon, but nothing here has been run on either framework.

- **Oxide:** `OnPlayerConnected` and `OnPlayerDisconnected` are listed on the Oxide hook pages. The Oxide documentation states that the hook pages come from a list of patches applied to the game.
- **Carbon:** the Oxide documentation does not say which hooks Carbon also provides. Carbon publishes its own hook reference. Check it before you rely on a hook on a Carbon server.

> **Compatibility:** "Oxide" in the Academy means the Oxide framework that runs Rust plugins, together with the uMod community site where plugins are shared. It does not mean the separate uMod framework, whose code looks different and is not used here.

> **Unverified:** Game members such as `BasePlayer`, `BasePlayer.displayName` and `BasePlayer.UserIDString` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

## Step by step

You will create a small plugin that reacts to three kinds of events and counts connections. First the preparation, then the file.

### Step 1: Open the plugins folder

Use the folder that matches your framework. If you built a development server in [Creating a development server using Rust Server Installer](Academy-L019-Creating-a-development-server-using-Rust-Server-Installer), the folder is inside that server.

- Oxide: `oxide/plugins`
- Carbon: `carbon/plugins`

On Windows (PowerShell), change into the folder (replace the path with your own server folder):

```powershell
Set-Location "C:\RustServer\oxide\plugins"
```

On Ubuntu (bash):

```bash
cd ~/rustserver/oxide/plugins
```

### Step 2: Create the file

Create a new file named `EventEcho.cs`. The file name must be exactly the class name, with the same capital letters. Paste the code from the next section and save it.

### Step 3: Watch the console

Oxide and Carbon watch the plugins folder and compile new files automatically, so saving the file is enough to load it. Keep the server console open. You should see the lines that the plugin prints. The exact decoration around each line (time stamp, plugin name) depends on the framework version.

### Step 4: Cause events

Connect to your development server with a Rust client, wait a moment, then disconnect. Each connection and disconnection is an event and should print a line.

### Step 5: Reload and observe

Run `oxide.reload EventEcho` (Carbon: `c.reload EventEcho`) in the server console. The `Unload` method runs on the old copy and `Init` runs on the new copy. Reading the order of the lines is the best way to feel how the framework drives your code.

## Complete example

This plugin has no commands. Every method in it is a handler that the framework calls. It targets the Oxide-style dialect and is source-reviewed only: not compiled, not executed, not runtime-qualified.

**EventEcho.cs** (complete file)

```csharp
namespace Oxide.Plugins
{
    [Info("Event Echo", "YourName", "1.0.0")]
    [Description("Prints a line when the plugin loads, when players connect or disconnect, and when it unloads.")]
    public class EventEcho : RustPlugin
    {
        private int connects;
        private int disconnects;

        private void Init()
        {
            Puts("Init: the plugin has just been created.");
        }

        private void OnServerInitialized()
        {
            Puts("OnServerInitialized: the server is ready for players.");
        }

        private void OnPlayerConnected(BasePlayer player)
        {
            if (player == null)
            {
                return;
            }

            connects++;
            Puts($"Connected: {player.displayName} (connections seen: {connects}).");
        }

        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            if (player == null)
            {
                return;
            }

            disconnects++;
            Puts($"Disconnected: {player.displayName}, reason: {reason} (disconnections seen: {disconnects}).");
        }

        private void Unload()
        {
            Puts($"Unload: saw {connects} connections and {disconnects} disconnections.");
        }
    }
}
```

## How the code works

**The top of the file.** `namespace Oxide.Plugins` is the group name every Oxide plugin lives in; the braces mark where the group starts and ends. `[Info("Event Echo", "YourName", "1.0.0")]` is an **attribute**, a label placed in square brackets above a class that gives the framework information: here the plugin title, the author and the version. `[Description(...)]` adds a sentence about the plugin. The class line `public class EventEcho : RustPlugin` is written on one line because the loader reads it line by line. `: RustPlugin` means "this class builds on the Rust plugin base class", which is what gives you `Puts` and the hook system.

**The two counters.** `private int connects;` creates a **field**: a variable that belongs to the class and keeps its value between hook calls. Without a field, each handler would forget everything when it finished. Both counters start at zero because that is the default for whole numbers.

**`Init`.** This is a lifecycle hook, the earliest one. The framework calls it once when your plugin is created. It takes no parameters and returns nothing. Notice that there is no `override` keyword and no call to it anywhere in your code: the framework finds it by name. [Plugin and server lifecycle](Academy-L037-Plugin-and-server-lifecycle) covers the lifecycle hooks in detail.

**`OnServerInitialized`.** Another lifecycle hook, called when the server has finished starting. It is also called when you reload a plugin on a server that is already running, which is why you will see it print after a reload.

**`OnPlayerConnected(BasePlayer player)`.** The name is the name of the hook; the parameter list is the list the framework hands over. A `BasePlayer` is the game's object for one player. `player.displayName` is that player's name. The first lines check `player == null`. **Null** means "no object is here". The hook is documented as giving you a player, but a defensive check costs almost nothing and prevents an error that would be logged against your plugin if the value were ever missing. `connects++` adds one to the counter. The `$"..."` string places values inside the text where you see braces; it is called string interpolation.

**`OnPlayerDisconnected(BasePlayer player, string reason)`.** The second parameter is the reason text the game provides. The handler has the same shape as the connected one.

**`Unload`.** Called when the plugin is removed or reloaded. Print a summary here, and later lessons use it to stop timers and save data.

**What is not in the file.** There is no loop and no check of the clock. The plugin does nothing until the framework calls a handler. That is the whole idea of this lesson.

## Expected behavior

If the plugin loads, you should see `Init` and `OnServerInitialized` lines in the console shortly after the compile message. When a player joins you should see one "Connected" line; when they leave you should see one "Disconnected" line with a reason text. After `oxide.reload EventEcho` you should see the "Unload" summary and then the "Init" line again, and the counters should restart from zero because a reload creates a fresh copy of the class. Players should notice nothing at all, because the plugin never sends them messages.

The exact reason text, and whether a quick reconnect produces extra lines, depends on the game version and is not documented in the sources used for this course; treat those details as things to observe on your own server.

## Common mistakes

- **Wrong hook name.** `OnPlayerConnect` or `onPlayerConnected` are not the hook `OnPlayerConnected`. Names are case-sensitive and a misspelled hook is not an error: it is a method the framework never calls. Symptom: no output, no error. Fix: copy the name from the hook documentation ([Finding and interpreting hook documentation](Academy-L036-Finding-and-interpreting-hook-documentation)).
- **Wrong parameters.** The Facepunch wiki states that a plugin method runs only if its name and parameters match the hook. `OnPlayerConnected(string name)` is silently ignored. Fix: use the parameter types the documentation lists.
- **Class and file name differ.** `EventEcho.cs` must contain `class EventEcho`. Otherwise the loader reports that the file name must match the main class.
- **Class declaration split over two lines.** The loader reads one line to find the main class, so `public class EventEcho` on one line and `: RustPlugin` on the next fails to load.
- **A constructor in the main class.** The loader refuses a plugin whose main class has a constructor. Use `Init()` for set-up.
- **Expecting order across plugins.** Your handler is one of possibly dozens that listen to the same event. Do not assume yours runs first or last.
- **Heavy work in a handler.** Reading a big file or searching every player on every event stalls the server (see Performance considerations).

## Troubleshooting

| Symptom | Likely cause | What to do |
| --- | --- | --- |
| No lines at all | The file is not in the plugins folder, or it failed to compile | Read the console and the log files for an error that mentions `EventEcho` |
| Load error about the file name | File name differs from the class name | Rename the file or the class so they match exactly |
| Plugin loads but `OnPlayerConnected` is silent | Misspelled name or wrong parameter list | Compare letter by letter with the hook page |
| Lines print twice after a reload | You are looking at the old copy's `Unload` and the new copy's `Init` | Read each line's wording; this is expected |
| "Disconnected" shows a blank reason | The game supplied no text | Print the value in quotes while testing so an empty string is visible |

## Security considerations

An event handler is a door that other people can knock on. Players decide when they connect and what name they use, and a single player can cause many events. Treat everything a hook hands you as input from outside.

The naive version of a connect handler trusts the name completely:

*Fragment, not a complete file:*

```csharp
private void OnPlayerConnected(BasePlayer player)
{
    // Naive: the name is typed by the player and is written into the log unchanged.
    Puts("Welcome " + player.displayName);
}
```

This is unsafe for a precise reason: the name is controlled by the player, so it can be very long, contain line breaks or other control characters that make log files hard to read, or be crafted to look like a different log line. If another tool later reads that log, the text becomes input for that tool too. The safer version limits the length and removes control characters before the name is written anywhere permanent. [Player connections and disconnections](Academy-L038-Player-connections-and-disconnections) builds that helper.

Other rules that follow from this lesson: never grant items, permissions or money inside a handler without checking who the player is and whether this event already granted it (events can repeat, for example when a player reconnects); and never write passwords, tokens or webhook addresses to the console from a handler.

## Performance considerations

Handlers run on the main thread. The framework itself logs a warning when a plugin's hook takes noticeable time (the message has the form "Calling 'hook' on 'Name vX' took Nms"); the sources used for this course do not record the threshold, so read your own console to see when it appears.

Hooks differ greatly in how often they fire. `OnPlayerConnected` fires once per login. `OnTick` (every server tick), `OnFrame` (every frame), `OnPlayerInput` (many times per second per player) and `OnEntityTakeDamage` (every hit) are called constantly. A handler that takes one millisecond is harmless on a login hook and a problem on a hook that fires hundreds of times a second. The hot-hook list in the hook reference is the Academy's reading of where each hook is injected, not a figure published by Oxide.

Two practical rules: keep handlers short and return early when the event is not one you care about, and do not implement a hook you do not need. The Academy's reading of the sources indicates Oxide calls only hooks that a plugin actually implements, so an unused method costs nothing but an unnecessary one on a hot hook costs on every call.

## Practice exercises

1. Add a field named `firstPlayerName` that stores the name of the first player to connect after the plugin loads, and print it in `Unload`.
2. Change `OnPlayerDisconnected` so it prints the reason in square brackets and prints "no reason given" when the reason is empty or null.
3. In your own words, write down for each of the following whether it is a notification or an intervention, and how you decided: a player connected; a player is about to open a locked door; an entity was destroyed.
4. Add an `OnPlayerRespawned(BasePlayer player)` handler that prints the player's name. Look the hook up in the [hook index](https://docs.oxidemod.com/hooks/index) first and copy its signature.
5. Predict what happens if you rename `OnPlayerDisconnected` to `OnPlayerDisconnect`. Then try it on a development server and compare.

## Exercise solutions

<details>
<summary>Solution 1</summary>

Add a string field and fill it only once.

*Fragment, not a complete file:*

```csharp
private string firstPlayerName;

private void OnPlayerConnected(BasePlayer player)
{
    if (player == null)
    {
        return;
    }

    if (firstPlayerName == null)
    {
        firstPlayerName = player.displayName;
    }

    connects++;
}
```

In `Unload` print `firstPlayerName ?? "nobody"`. The `??` operator means "use the right side when the left side is null". A reload creates a new copy of the class, so the field starts empty again.

</details>


<details>
<summary>Solution 2</summary>

Use `string.IsNullOrEmpty(reason)` to test for both null and an empty string:

*Fragment, not a complete file:*

```csharp
string shown = string.IsNullOrEmpty(reason) ? "no reason given" : reason;
Puts($"Disconnected: {player.displayName} [{shown}]");
```

The `? :` form picks the first text when the test is true and the second when it is false.

</details>


<details>
<summary>Solution 3</summary>

A player connected is a notification: it has already happened and the hook returns nothing. A player about to open a locked door is an intervention: the action has not happened yet and the game can ask plugins whether to allow it (the hook names for this are covered later and each has its own return rule). An entity was destroyed is a notification: the death has happened. A reliable way to decide is to read the hook page: a hook with no return behaviour is a notification, while a hook that documents a return value is an intervention. The word tense in the name hints at it (present means before, past means after), but the documentation does not promise that rule, so confirm each hook.

</details>


<details>
<summary>Solution 4</summary>

The signature is `void OnPlayerRespawned(BasePlayer instance)` in the sources used for this course; plugins name the parameter `player`. The parameter name does not matter, the type does.

*Fragment, not a complete file:*

```csharp
private void OnPlayerRespawned(BasePlayer player)
{
    if (player == null)
    {
        return;
    }

    Puts($"Respawned: {player.displayName}");
}
```

</details>


<details>
<summary>Solution 5</summary>

`OnPlayerDisconnect` is not the name of a hook, so the framework never calls the method. The plugin still compiles and loads, and disconnections simply stop printing. No error appears, which is why copying the name from the documentation matters.

</details>


## Knowledge check

**Question:** What is a hook?

- A method you call yourself to ask the server for information
- A named point where the framework announces a game event and runs plugin methods that match its name and parameters
- A kind of permission that lets a player use a command
- A file in the data folder

<details>
<summary>Show the answer</summary>

**Answer:** A named point where the framework announces a game event and runs plugin methods that match its name and parameters

Hooks are inserted into the game by the framework. You write a method with the right name and parameters, and the framework calls it.

</details>


**Question:** You misspell a hook name in your plugin. What is the most likely result?

- The server refuses to start
- The plugin is deleted
- The plugin loads but the method is never called, with no error
- The framework fixes the name for you

<details>
<summary>Show the answer</summary>

**Answer:** The plugin loads but the method is never called, with no error

A method with an unknown name is an ordinary method that nothing calls.

</details>


**Question:** Why must a hook handler be quick?

- Because players are charged for slow plugins
- Because handlers run on the main thread, so a slow handler delays the whole server
- Because C# forbids loops in handlers
- Because only one handler can run per day

<details>
<summary>Show the answer</summary>

**Answer:** Because handlers run on the main thread, so a slow handler delays the whole server

The game waits for the handler to finish before it continues.

</details>


**Question:** Which statement about notification hooks such as `OnPlayerConnected` is correct?

- Returning false from them cancels the connection
- They return nothing (void), so your handler can react but cannot change the outcome
- They are called only for administrators
- They run once when the server is installed

<details>
<summary>Show the answer</summary>

**Answer:** They return nothing (void), so your handler can react but cannot change the outcome

The hook documentation lists no return behaviour for this hook.

</details>


## Further reading

- [Oxide hook index](https://docs.oxidemod.com/hooks/index): the full list of hooks grouped by category, the page you will use most.
- [OnPlayerConnected hook page](https://docs.oxidemod.com/hooks/player/OnPlayerConnected): the exact signature and a note that it has no return behaviour.
- [Facepunch wiki: Hooks](https://wiki.facepunch.com/rust/Hooks): the game publisher's short description of what hooks are and how names and parameters must match.
- [Oxide glossary](https://docs.oxidemod.com/glossary): official definitions of plugin, hook and extension.
- [Oxide plugin guidelines](https://docs.oxidemod.com/guides/developers/plugin-guidelines): the community's rules for logging, error handling and avoiding blocking work.


---

← [L034 Complete beginner utility plugin](Academy-L034-Complete-beginner-utility-plugin) | [L036 Finding and interpreting hook documentation](Academy-L036-Finding-and-interpreting-hook-documentation) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
