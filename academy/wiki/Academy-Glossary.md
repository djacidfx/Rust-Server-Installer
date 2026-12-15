[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# Glossary

**.gitignore**
: A file listing paths Git should not track, such as `bin/`, `obj/` and `*.dll`. Game DLLs must not be committed.

**.NET Framework 4.8**
: The Microsoft .NET version (target `net48`) that Oxide's Rust extension is built for, and the reason plugins should use conservative C#.

**.NET SDK**
: The Microsoft toolkit that provides the `dotnet` command, used to build helper projects. The Academy's guidance on which version to use for IDE-only projects is inferred.

**Access modifier**
: A keyword such as `public`, `private` or `protected` that controls who can use a member.

**Active player**
: A player currently connected and awake. `BasePlayer.activePlayerList` holds them.

**Anchor**
: A pair of fractions from 0 to 1 that place a CUI element relative to its parent's corners, so layouts scale with the screen. See [Anchors, offsets and screen scaling](Academy-L077-Anchors-offsets-and-screen-scaling).

**Argument**
: A value a caller supplies to a command or method. In a chat command the arguments arrive as a `string[]` and every one must be validated. See [Arguments and input validation](Academy-L050-Arguments-and-input-validation).

**Array**
: A fixed-length, zero-numbered sequence of values. A chat command's arguments arrive as an array of strings.

**Assembly**
: A compiled .NET library file (a DLL). Plugins refer to the server's own assemblies, such as `Assembly-CSharp.dll`, to know what game types exist. See [Assemblies and project references](Academy-L023-Assemblies-and-project-references).

**Assembly-CSharp**
: The DLL that holds Rust's own game classes, such as `BasePlayer`. Never redistribute it; reference the copy from your own server install.

**Attribute**
: A tag in square brackets placed above a class or method that gives the framework extra information, for example `[Info(...)]` or `[ChatCommand("hello")]`.

**Backup**
: A copy of data and configuration made before a change so it can be restored. See [Backups, rollback and safe updates](Academy-L095-Backups-rollback-and-safe-updates).

**BaseCombatEntity**
: A game class for entities that can take damage, used in the signature of `OnEntityTakeDamage`.

**BaseEntity**
: A game class for world entities, seen in hook signatures such as `OnLootEntity`. Its members must be confirmed in your IDE.

**BaseNetworkable**
: A game class seen in hook signatures such as `OnEntitySpawned` and `OnEntityKill` as the most general entity type.

**BasePlayer**
: The Rust game class that represents a player in the world. Its members come from the game's own assemblies, so confirm them in your IDE. See [Player objects](Academy-L063-Player-objects) and the [player objects reference](Academy-Reference-Player-objects-reference).

**Beta branch**
: A test version of the Rust server selected with SteamCMD's `-beta` option, such as `staging`. Frameworks may not have a matching build.

**Boolean**
: A value that is either `true` or `false`, used for decisions.

**Broadcast**
: A message sent to every player at once. See [Server broadcasts](Academy-L031-Server-broadcasts).

**Building privilege**
: The right to build in an area, granted by authorizing at a tool cupboard.

**C#**
: The programming language used for Rust server plugins. See [C# syntax](Academy-L007-C-syntax).

**c. commands**
: Carbon's console commands, which use the prefix `c.` (for example `c.version`, `c.reload`, `c.grant`) where Oxide uses `oxide.` or `o.`.

**Callback**
: A method or lambda handed to another piece of code to be called later, for example when a timer fires or a web request finishes.

**Callback authorization**
: The Academy's rule that a UI button handler must check permissions again when it runs, because a player can send the command without the button.

**CallHook**
: The framework call that runs a named hook on every plugin that implements it. Plugins can use it to publish their own events.

**Carbon**
: An alternative Rust modding framework that, according to its documentation, loads Oxide-style plugins and also has its own native dialect (`namespace Carbon.Plugins`, `CarbonPlugin`). It is licensed GPL-3.0 and cannot be installed on the same server as Oxide. See [Understanding Carbon](Academy-L004-Understanding-Carbon).

**Carbon-native plugin**
: A plugin written for Carbon's own API, using `namespace Carbon.Plugins` and a `CarbonPlugin` base class. It can use Carbon-only features such as the `[Permission]` attribute but will not load on Oxide.

**Carbon.targets**
: A project import documented by Carbon that helps a plugin project reference Carbon's assemblies.

**CarbonPlugin**
: Carbon's native base class. A plugin that inherits from it is a Carbon-native plugin and is not expected to load on Oxide.

**Changelog**
: A dated list of what changed in each version of a plugin, often kept in `CHANGELOG.md`.

**Chat command**
: A command a player types in the chat box starting with a slash. In an Oxide Rust plugin it is a method marked `[ChatCommand("name")]` that takes a `BasePlayer`, the command text and an argument array. See [First chat command](Academy-L028-First-chat-command).

**Chat message**
: Text shown to a player in the chat window. Plugins usually send it with `player.ChatMessage(...)`, a game member whose exact signature you should confirm in your IDE.

**Class**
: A blueprint that groups data and behaviour. A plugin is a class, and so is its configuration. See [Classes, objects and inheritance](Academy-L016-Classes-objects-and-inheritance).

**Class library project**
: A project that produces a DLL. The Academy suggests a `net48` class library only to give your editor IntelliSense; the server compiles the plugin itself.

**Collection**
: Any object that holds several values, such as an array, list or dictionary.

**Command context**
: Where a command was typed: chat, a player's console, or the server console or RCON. A plugin must handle callers that are not in-game players.

**Compatibility after updates**
: The monthly cycle in which a Rust update can change game types or remove hooks, the framework is patched, and plugins may then need fixes. See [Maintaining compatibility after Rust updates](Academy-L100-Maintaining-compatibility-after-Rust-updates).

**Compiler**
: A program that turns source code into something the computer can run. Oxide compiles each plugin with a separate Roslyn-based compiler when it is loaded.

**Compiler error**
: A message produced when the plugin's source cannot be compiled, shown in the server console and logs. See [Compiler errors](Academy-L089-Compiler-errors).

**Conditional**
: Code that runs only when a test is true, written with `if`, `else` or `switch`.

**Configuration class**
: A plain C# class whose fields mirror the settings in the configuration file, so the framework can read and write the file as an object. See [Configuration classes](Academy-L054-Configuration-classes).

**Configuration file**
: The JSON file an administrator edits to change a plugin's settings without touching the code. On Oxide it is `oxide/config/<PluginName>.json`; on Carbon it is under `carbon/configs/`.

**Configuration migration**
: Upgrading an older configuration or data file to a newer layout when the plugin's version changes, without losing the administrator's settings. See [Configuration and data migrations](Academy-L061-Configuration-and-data-migrations).

**Configuration validation**
: Checking loaded settings for impossible values, such as a negative delay, and falling back to safe defaults. See [Configuration validation](Academy-L057-Configuration-validation).

**Console command**
: A command run from the server console, RCON or a player's F1 console. In an Oxide Rust plugin it is a method marked `[ConsoleCommand("name")]` that takes a `ConsoleSystem.Arg`. See [Console commands and command contexts](Academy-L049-Console-commands-and-command-contexts).

**ConsoleSystem.Arg**
: The game object passed to a `[ConsoleCommand]` handler. It describes who ran the command and what they typed. It comes from the game's assemblies, so confirm its members in your IDE. See [Console commands and command contexts](Academy-L049-Console-commands-and-command-contexts).

**Constant**
: A value declared with `const` that never changes, useful for permission names and file names. See [Enums, constants and static members](Academy-L101-Enums-constants-and-static-members).

**Constructor**
: A special method that creates an object. The main plugin class must not define one; use `Init()` instead.

**Cooldown**
: A minimum delay before a player may repeat an action. A plugin usually stores the last-use time per player. Carbon also has a `[Cooldown]` attribute (in milliseconds); it is Carbon-only and does not exist on Oxide. See [Cooldowns and rate limiting](Academy-L051-Cooldowns-and-rate-limiting).

**Coroutine**
: A Unity method that returns `IEnumerator` and pauses at `yield return`, letting work spread over several frames on the main thread. See [Coroutines and asynchronous operations](Academy-L084-Coroutines-and-asynchronous-operations).

**Covalence**
: Oxide's cross-game compatibility layer. It provides game-agnostic types such as `IPlayer` and a `CovalencePlugin` base class so one plugin can run on several games.

**CovalencePlugin**
: The Oxide base class for game-agnostic plugins, whose commands and hooks use `IPlayer` instead of Rust's `BasePlayer`.

**Cszip**
: A Carbon-only plugin package format with the `.cszip` extension. Oxide does not load it.

**CUI**
: Custom User Interface: panels, text and buttons that a plugin draws on a player's screen using Rust's UI system. See [Rust CUI fundamentals](Academy-L073-Rust-CUI-fundamentals).

**CuiElementContainer**
: The Oxide container that collects interface elements, which a plugin then sends to a player with `CuiHelper.AddUi`.

**Data file**
: A JSON file a plugin writes to store its own information, such as per-player records. On Oxide it lives in `oxide/data/`; on Carbon in `carbon/data/`. See [Persistent player data](Academy-L059-Persistent-player-data).

**Data type**
: The kind of value a variable holds, such as `int` for whole numbers, `float` for decimals, `bool` for true or false and `string` for text.

**Database**
: Structured storage queried with a language such as SQL, used when plain JSON files are no longer enough. See [Database integration](Academy-L087-Database-integration).

**DataFileSystem**
: The Oxide service reached through `Interface.Oxide.DataFileSystem` that reads and writes data files with `ReadObject<T>`, `WriteObject` and `ExistsDatafile`.

**DateTime**
: A .NET type that holds a date and time. `DateTime.UtcNow` gives the current time in UTC, which is the safe choice for stored times such as the last use of a command.

**Decompiler**
: A tool that turns a compiled DLL back into readable code. Because Oxide documents only its own API, authors read game types by decompiling the server's assemblies.

**Delegate**
: A type that holds a method so it can be passed around and called later. `Action` is a common delegate.

**Dependency**
: Another plugin, extension or library that your plugin needs in order to work.

**Description attribute**
: The optional `[Description("...")]` attribute that gives a short human-readable summary of what the plugin does.

**Developer Mode**
: A Carbon setting that writes the patched game assemblies to disk so an editor can use them.

**Dictionary**
: A collection that maps keys to values, such as player id to last-use time. Use `TryGetValue` to avoid an error for a missing key. See [Dictionaries](Academy-L014-Dictionaries).

**DynamicConfigFile**
: The Oxide type behind a plugin's `Config` property and its data files. It reads and writes objects as JSON.

**Entity**
: Any networked object in the Rust world, such as a player, door, box or animal. See [Entity ownership and building restrictions](Academy-L070-Entity-ownership-and-building-restrictions) and the [entities reference](Academy-Reference-Entities-and-ownership-reference).

**Enum**
: A named set of fixed choices, such as the building grades `Wood` and `Stone`.

**Exception**
: An object that signals something went wrong while running. Catch it with `try` and `catch`, and log it, instead of letting it stop the plugin.

**Extension**
: A larger addition to a modding framework itself, such as a game integration or a database driver, usually shipped as a DLL. It is different from a plugin, which is a single script.

**Facepunch DLC**
: Official paid Rust content. Server operators may not restrict it for owners, give it to non-owners or bypass ownership checks.

**Field**
: A variable that belongs to a class and keeps its value as long as the object exists.

**Forced wipe**
: The monthly Rust update that changes the save-file protocol so servers start a new map. By default it falls on the first Thursday of the month.

**Framework**
: The program that hosts plugins inside a server: it compiles them, calls their hooks and supplies libraries such as permissions, timers and web requests. Oxide and Carbon are frameworks.

**Garbage collector**
: The part of the runtime that automatically frees memory your code no longer uses. When code creates many short-lived objects, collections can pause the server briefly. See [Performance and memory management](Academy-L094-Performance-and-memory-management).

**Generic**
: A type or method written to work with any type you choose, as in `List<string>` or `Dictionary<ulong, long>`.

**Git**
: A version control tool. Typical steps are `git status`, `git add` and `git commit -m`.

**GPL-3.0**
: A copyleft licence that requires derived works to be shared under the same terms. Whether it reaches plugins loaded by Carbon is unresolved, so take legal advice for commercial work.

**Grant**
: To give a permission or group to a player or group, using `oxide.grant user|group <name> <permission>` on Oxide or `c.grant` on Carbon. See [Granting and revoking permissions](Academy-L046-Granting-and-revoking-permissions).

**Group**
: A named collection of players that can hold permissions and can have a parent group. Oxide ships with groups called `default` and `admin`. See [Permission groups and roles](Academy-L047-Permission-groups-and-roles).

**Harmony**
: A .NET library for patching methods at runtime. Carbon's own documentation says Carbon is built on it, and it is not part of what a beginner plugin needs.

**HashSet**
: A collection, written `HashSet<T>`, that holds each value at most once and can check quickly whether a value is present, for example a set of player ids.

**HitInfo**
: The game object that describes one hit or damage event and is passed to damage and death hooks.

**Hook**
: A call the framework inserts into the game so that a plugin method with a matching name and parameters runs when something happens, such as a player connecting. See [Event-driven programming](Academy-L035-Event-driven-programming) and the [hook reference](Academy-Reference-Hooks).

**Hook conflict**
: A warning Oxide logs when two or more plugins return different non-null values from the same hook call. Every subscribed plugin still runs, and the last non-null return wins. See [Hook debugging and plugin conflicts](Academy-L091-Hook-debugging-and-plugin-conflicts).

**Hook return value**
: What the hook method hands back to the framework. What a non-null value means is different for every hook: some cancel an action, some honour only a bool, some replace a value. Always read the hook's own entry. See [Hook return values and plugin conflicts](Academy-L044-Hook-return-values-and-plugin-conflicts).

**Hot hook**
: A hook that runs very often, such as `OnTick`, `OnPlayerInput` or `CanNetworkTo`. This label is the Academy's inference from where the hook is injected, not an Oxide rule.

**Hot reload**
: The framework's file watcher recompiling and reloading a plugin automatically when its `.cs` file or configuration changes. Oxide controls it with the `PluginWatchers` option and Carbon with `ScriptWatchers`; both default to on.

**HTTP status code**
: A number in a web response that says how the request went, such as 200 for success or 404 for not found.

**IDE**
: An Integrated Development Environment: an editor with code completion and error checking, such as Visual Studio, VS Code with C# Dev Kit, or Rider. See [Code editor configuration](Academy-L022-Code-editor-configuration).

**IL2CPP**
: A Unity technology that converts C# to native code. One uMod bug report claims Rust moved to it, but this is unverified and the Academy does not teach it as fact.

**Info attribute**
: The `[Info("Title", "Author", "1.0.0")]` attribute that every Oxide plugin needs. Without it the plugin fails to load with an 'Info attribute missing' error.

**Inheritance**
: A class building on another class and gaining its members. Every Oxide plugin inherits from a class whose name ends in `Plugin`.

**Init**
: The earliest lifecycle method. It runs before other plugins are available and before asynchronously loaded configuration and language data can be relied on, so it is a good place to register permissions and commands.

**Input validation**
: Checking that player-supplied text is present, in range and of the right type before using it, so bad input cannot crash the plugin or abuse it.

**IntelliSense**
: An editor feature that suggests names and shows signatures as you type. It works for game types only after you reference the server's assemblies.

**Inter-plugin communication**
: Plugins talking to each other by calling methods or custom hooks. See [Inter-plugin communication](Academy-L081-Inter-plugin-communication).

**Internal hook**
: A hook whose name starts with a capital I, such as `IOnServerShutdown`. Oxide's documentation says these belong to the framework's own code and are not called in plugins; they usually have a public counterpart without the I.

**IPlayer**
: The game-agnostic player interface used by Covalence code and by hooks such as `OnUserConnected`. A Rust-specific plugin usually works with `BasePlayer` instead.

**Item**
: The game object that represents one stack of an in-game thing, such as wood or a rifle. See [Item creation and distribution](Academy-L065-Item-creation-and-distribution) and the [items reference](Academy-Reference-Items-and-inventories-reference).

**ItemContainer**
: A set of item slots, such as a player's main inventory, belt or clothing, or a storage box.

**ItemDefinition**
: The game's description of a kind of item, found with `ItemManager.FindItemDefinition`.

**ItemManager**
: The game class used to find item definitions and create items, for example `ItemManager.CreateByItemID`.

**JSON**
: A text format for structured data, made of objects in braces, arrays in brackets, strings, numbers, true, false and null. It has no comments and no trailing commas. See [JSON fundamentals](Academy-L053-JSON-fundamentals).

**Lambda**
: A short unnamed method written with `=>`, often handed to a timer or web request as a callback. See [Lambdas, delegates and LINQ basics](Academy-L102-Lambdas-delegates-and-LINQ-basics).

**Lang API**
: Oxide's localization library. A plugin registers default messages in `LoadDefaultMessages()` and reads them with `lang.GetMessage(key, this, userId)`.

**Lang API message**
: Player-facing text stored through the Lang API instead of written inline in code.

**Language file**
: A JSON file at `oxide/lang/<language code>/<PluginName>.json` that maps message keys to text, with `{0}` style placeholders.

**Language version**
: The release of C# a compiler accepts, such as C# 7.3. A language feature can compile and still need runtime types that the server's .NET Framework 4.x lacks.

**Licence**
: The terms under which others may use, change and share your code. Oxide.Rust is MIT; Carbon is GPL-3.0. See [Licensing and intellectual property](Academy-L097-Licensing-and-intellectual-property).

**LINQ**
: A set of methods such as `Where` and `Select` for querying collections. It allocates memory, so avoid it in hot hooks.

**List**
: A resizable sequence of values, written `List<T>`. See [Arrays, lists and collections](Academy-L013-Arrays-lists-and-collections).

**LoadDefaultConfig**
: The method a plugin overrides to create its default settings when no configuration file exists yet. See [Default configuration generation](Academy-L055-Default-configuration-generation).

**Loaded**
: A lifecycle method called after `Init()`. Oxide recommends it for reading configuration and language data that load asynchronously.

**Localization**
: Keeping player-visible text in language files instead of in the code so it can be translated. See [Localization](Academy-L062-Localization).

**Logging**
: Writing messages to the console and log files. Oxide plugins use `Puts`, `PrintWarning` and `PrintError`. See [Console logging](Academy-L029-Console-logging).

**Loop**
: Code that repeats, written with `for`, `foreach`, `while` or `do`. Looping over every player or entity on the server every tick is a common performance trap.

**Main thread**
: The single thread on which the game, Unity and plugin hooks run. A slow hook stalls the whole server, and Unity calls from another thread cause errors.

**Malicious code**
: Code that harms the server or its players, such as backdoors or data theft. Oxide's guidelines forbid it, and the Academy never teaches it.

**Managed folder**
: The `RustDedicated_Data/Managed` folder inside a server install, where the game's DLLs are found.

**Memory allocation**
: Creating new objects on the heap. Creating many short-lived objects in a hot hook makes the garbage collector run and can cause server lag.

**Message key**
: The short name, such as `NoPermission`, that identifies one message in a language file.

**Method**
: A named block of code that does one job, can take parameters and can return a value. See [Methods, parameters and return values](Academy-L015-Methods-parameters-and-return-values).

**MIT licence**
: A permissive licence that allows commercial use and modification as long as the licence and copyright notice are kept.

**Modded server**
: A Rust server that runs a modding framework such as Oxide or Carbon and therefore can load plugins. Facepunch's server browser has tags for Modded, Oxide and Carbon servers.

**Modding guidelines**
: Facepunch's published rules for mods, last updated 28 August 2019. Read the page itself; this glossary is not legal advice.

**Mono**
: The open-source .NET runtime that Unity uses to run C# code.

**Namespace**
: A named container that groups related classes so names do not collide. Oxide plugins use the block form `namespace Oxide.Plugins { ... }`. See [Attributes, namespaces and access modifiers](Academy-L018-Attributes-namespaces-and-access-modifiers).

**new-engine branch**
: A Steam branch announced on 3 December 2026 for a Rust server on Facepunch's in-house engine and .NET 11. Treat it as news to check, not as something the Academy teaches.

**Newtonsoft.Json**
: The .NET library Oxide uses to read and write JSON. Its `[JsonProperty("name")]` attribute chooses the key name in the file.

**Null**
: The value that means 'no object'. Using a null value causes a `NullReferenceException`, so check before use. See [Null values and exception handling](Academy-L017-Null-values-and-exception-handling).

**Null-coalescing operator**
: The `??` operator, which supplies a fallback value when the left side is null.

**Null-conditional operator**
: The `?.` operator, which skips a member access when the left side is null.

**Object**
: One instance created from a class.

**Object pooling**
: Reusing objects instead of creating new ones to reduce allocation. Rust has its own `Pool` helpers, which belong to the game assemblies.

**Offset**
: A pixel adjustment added to an anchor position in a CUI layout.

**OnServerInitialized**
: A hook called when the server has finished starting. Oxide also calls it when a plugin is loaded into a server that is already running, so do not assume it fires only at boot.

**Open-source licence**
: A licence that lets others read, use and change the source. uMod requires an acceptable one before it publishes a plugin.

**Operator**
: A symbol that calculates or compares, such as `+`, `==` or `&&`. See [Mathematical and comparison operators](Academy-L010-Mathematical-and-comparison-operators).

**out parameter**
: A parameter a method fills in for the caller, as in `int.TryParse(text, out int number)`.

**Oxide**
: A modding framework that adds plugin support to game servers, including Rust. Plugins are C# files in the `oxide/plugins` folder that Oxide compiles when they are loaded. See [Understanding Oxide and uMod terminology](Academy-L003-Understanding-Oxide-and-uMod-terminology).

**Oxide-style plugin**
: A plugin written with `namespace Oxide.Plugins` and a `RustPlugin` base class. This is the dialect the Academy teaches because Carbon's documentation says it loads Oxide plugins as well; this project has not verified that on a running server.

**oxide.reload**
: The console command `oxide.reload PluginName` that unloads and then loads a plugin again, for example to apply a configuration change. Carbon uses `c.reload`.

**Packaging**
: Preparing a plugin for others: the source file, a README, a changelog, a licence and example configuration. See [Packaging and documentation](Academy-L098-Packaging-and-documentation).

**Parameter**
: A named input to a method, declared in its parentheses.

**Performance**
: How much server time a plugin uses. Hot hooks run per tick, per hit or per entity, so keep them tiny. See [Performance and memory management](Academy-L094-Performance-and-memory-management).

**Permission**
: A named right such as `myplugin.use` that an administrator can grant to a player or group, and that the plugin checks before running a privileged action. See [Permission registration](Academy-L045-Permission-registration).

**Permission prefix**
: The rule that a permission name starts with the lower-case plugin name and a dot, such as `helloworld.use`. Oxide logs a 'Missing plugin name prefix' warning otherwise.

**Persistent data**
: Information kept in a file so it survives plugin reloads and server restarts. See [Data across server restarts](Academy-L060-Data-across-server-restarts).

**Placeholder**
: A marker such as `{0}` inside a message that is replaced with a value when the message is shown.

**Player privacy**
: Keeping player information such as SteamIDs and IP addresses out of public messages, logs and third-party services unless there is a clear reason.

**PlayerInventory**
: The game object reached through `player.inventory` that holds a player's containers, such as `containerMain`, `containerBelt` and `containerWear`.

**Plugin**
: A self-contained piece of C# code that a modding framework loads into a running Rust server to change or add behaviour without editing the game itself. On Oxide a plugin is a single `.cs` file. See [What is a Rust server plugin?](Academy-L001-What-is-a-Rust-server-plugin).

**Plugin API**
: Public methods one plugin exposes so other plugins can call them with `Call`. See [Reusable plugin APIs](Academy-L082-Reusable-plugin-APIs).

**Plugin lifecycle**
: The ordered stages of a plugin's life on Oxide: `Init()`, `Loaded()`, `OnServerInitialized()` and finally `Unload()`. See [Plugin and server lifecycle](Academy-L037-Plugin-and-server-lifecycle).

**PluginReference**
: An attribute placed on a `Plugin` field named after another plugin so this plugin can call that plugin's public methods. See [Plugin dependencies](Academy-L080-Plugin-dependencies).

**Privileged command**
: Any command that changes the server, other players or the economy. It must check a permission on every call, never rely on the command being hidden. See [Secure commands and permissions](Academy-L092-Secure-commands-and-permissions).

**Property**
: A class member that looks like a field but runs `get` or `set` code when read or written.

**Publicizer**
: An Oxide feature, on by default, that patches server assemblies at runtime so private and internal game members can be used by plugins.

**Puts**
: The plugin method that writes an ordinary message to the server console and log.

**Rate limiting**
: Restricting how often an action may happen so a player cannot flood the server with requests.

**RCON**
: Remote console: a way to send console commands to a server over the network with a password. Treat its password as a secret.

**RegisterPermission**
: The call `permission.RegisterPermission("plugin.name", this)` that tells Oxide a permission exists. It is normally made in `Init()`.

**Requires comment**
: A line `// Requires: PluginName` that makes Oxide refuse to start a plugin when the other plugin is missing.

**Return value**
: The value a method gives back to its caller. A method that gives back nothing is declared `void`.

**Revoke**
: To take a permission away, using `oxide.revoke` on Oxide or `c.revoke` on Carbon.

**Rich text tag**
: A tag such as `<color=#ff0000>` inside message text that colours or formats it in the Rust chat window.

**Rollback**
: Returning a server, plugin or data file to an earlier working state after a problem.

**Roslyn**
: Microsoft's open-source C# compiler, used by Oxide and Carbon to compile plugin source.

**Runtime exception**
: An error that happens while the plugin is running, such as using a null value. See [Runtime exceptions](Academy-L090-Runtime-exceptions).

**Runtime qualification**
: Proving that a plugin actually loads and behaves correctly on a real server. Nothing in the Academy has been runtime-qualified.

**Rust Server Installer**
: The WildCat Studio tool the Academy recommends for creating a development server. See [Creating a development server](Academy-L019-Creating-a-development-server-using-Rust-Server-Installer).

**RustPlugin**
: The Oxide base class for Rust-specific plugins. It exposes Rust hooks and gives handlers `BasePlayer` objects. Most Academy examples inherit from it.

**SaveConfig**
: The method that writes the plugin's current configuration back to its file.

**Secret**
: A value that grants access, such as a webhook URL, token or password. Keep it in configuration, never in the code, and never print it to logs. See [Credentials and player privacy](Academy-L093-Credentials-and-player-privacy).

**Security**
: Protecting the server, its data and its players from misuse, including permission checks on every privileged command and safe handling of secrets.

**Semantic versioning**
: A version scheme of MAJOR.MINOR.PATCH, where major means breaking changes, minor means compatible features and patch means fixes. See [Semantic versioning and changelogs](Academy-L096-Semantic-versioning-and-changelogs).

**Serialization**
: Turning an object into text such as JSON so it can be saved. Reading it back is deserialization.

**Server console**
: The text window or log of the running server where console commands are typed and plugin messages appear. RCON gives remote access to the same commands.

**Server identity**
: The name of the folder under `server/` that holds one server's saves, configuration and data, set with `+server.identity`.

**server.cfg**
: The server's settings file in `server/<identity>/cfg/`. Its values override the command line, and the server never writes it for you.

**Shortname**
: The short text name of an item, such as `wood`, used to look up its definition. Confirm the exact lookup call in your IDE.

**Skin**
: A cosmetic variant of an item, identified by a number. Facepunch's server guidelines restrict gating or granting official paid content, so read them before building item systems.

**Sleeper**
: A disconnected player whose character remains asleep in the world. Sleepers are not in the active player list.

**Source-reviewed**
: The Academy's status for example code: read and checked against the sources used for this course but not compiled and not run on a server.

**Stack trace**
: The list of methods that were running when an exception occurred, read from the bottom up to find where the problem began.

**Static**
: A member that belongs to the class itself instead of to one object. Static references should be cleared in `Unload`.

**SteamCMD**
: Valve's command-line tool for installing and updating dedicated servers. Rust's server app id is 258550, and running it can revert Oxide files to vanilla.

**SteamID**
: The 64-bit number that identifies a Steam account. Rust uses it to identify players, and it is private data that should be treated carefully.

**String**
: A piece of text in code, written between double quotes.

**String interpolation**
: Building text with `$"Hello {name}"`, where expressions in braces are replaced by their values. See [Strings and interpolation](Academy-L009-Strings-and-interpolation).

**Test plan**
: A written list of steps and expected results used to check a plugin by hand. See [Manual test plans and bug reports](Academy-L106-Manual-test-plans-and-bug-reports).

**Timer**
: An Oxide helper that runs a method later or repeatedly: `timer.Once`, `timer.Every` and `timer.Repeat`. See [Timers and scheduled tasks](Academy-L083-Timers-and-scheduled-tasks).

**timer.Every**
: Runs a callback again and again at a fixed interval until the timer is destroyed or the plugin unloads.

**timer.Once**
: Runs a callback one time after a number of seconds and returns a `Timer` object you can destroy.

**timer.Repeat**
: Runs a callback a fixed number of times at a fixed interval. A repeat count of 0 behaves like `Every`.

**TLS certificate validation**
: Checking that a secure web server really is who it claims to be. Oxide accepts all certificates, so do not send anything you would not send over an untrusted link.

**Tool cupboard**
: The in-game building privilege block. Game code names the class `BuildingPrivlidge`, and hooks such as `OnCupboardAuthorize` concern it.

**Try/catch**
: A structure that runs code in `try` and handles an exception in `catch`. Use it around file reads and parsing of untrusted data.

**UI cleanup**
: Destroying every interface element a plugin created, when the player closes it, disconnects or the plugin unloads. See [Interface updates and cleanup](Academy-L078-Interface-updates-and-cleanup).

**uMod**
: The name of the community website and plugin directory (umod.org) that grew out of Oxide's 2017 rebrand, and also the name of a separate uMod framework with its own API (`namespace uMod.Plugins`, base class `Plugin`). The two are not interchangeable: Oxide rejects files that use `namespace uMod.Plugins`.

**uMod approval**
: uMod's review process: two passing reviews from different reviewers, a correct Info attribute, English Lang API messages and no `System.Reflection`.

**Unity**
: The game engine Rust has used. Plugins run inside Unity's Mono runtime and can use Unity types such as `Vector3`. Facepunch announced in December 2026 a move to an in-house engine; check the current state.

**Unload**
: The lifecycle method called when a plugin is removed or reloaded. It must destroy timers, close any interface the plugin opened and release references.

**Unofficial**
: The label Facepunch requires for mods and community servers so they are not presented as official. See [Publishing free and commercial plugins](Academy-L099-Publishing-free-and-commercial-plugins).

**Unverified**
: A claim the sources used for this course could not confirm. The Academy marks these with a callout and tells you how to check them.

**UserHasPermission**
: The call `permission.UserHasPermission(player.UserIDString, "plugin.name")` that answers whether a player has a permission, directly or through a group. The id `server_console` always passes.

**userID**
: A player's SteamID as an unsigned 64-bit number (`ulong`). Use `UserIDString` when an Oxide call asks for a string id.

**UserIDString**
: A player's SteamID as text. It is the id to pass to permission, language and data-file calls.

**Using directive**
: A line such as `using System;` at the top of a file that lets you write a type name without its full namespace.

**Vanilla server**
: A Rust server with no modding framework installed. It runs only the behaviour Facepunch ships. See [Vanilla versus modded servers](Academy-L002-Vanilla-versus-modded-servers).

**Variable**
: A named place that holds a value of a particular type. See [Variables and data types](Academy-L008-Variables-and-data-types).

**Version control**
: A system such as Git that records the history of your files. See [Git and version control](Academy-L024-Git-and-version-control).

**Web request**
: An HTTP call from the plugin to an outside address, made with `webrequest.Enqueue`. The callback receives a status code and the response text; code 0 means a network failure. See [HTTP requests and external APIs](Academy-L085-HTTP-requests-and-external-APIs).

**Webhook**
: A URL that accepts messages from other software. A Discord webhook lets a plugin post to a channel, and its URL is a secret. See [Discord webhook integrations](Academy-L086-Discord-webhook-integrations).

**Wildcard permission**
: A grant that uses `*` for every permission or `prefix.*` for all of one plugin's permissions.

**WildCat Studio**
: The unofficial publisher of this Academy. It is not affiliated with Facepunch, Oxide, uMod or Carbon.

**Wipe**
: The reset of the Rust map and, optionally, other progress. Facepunch forces a map wipe on a monthly schedule, and plugin data may need clearing at a wipe. See [Wipes and data lifetime](Academy-L104-Wipes-and-data-lifetime).


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
