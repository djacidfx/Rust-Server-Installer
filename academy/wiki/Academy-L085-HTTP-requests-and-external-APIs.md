[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L085 HTTP requests and external APIs

| | |
| --- | --- |
| Module | 10 · Advanced development |
| Level | Advanced |
| Time | About 50 minutes |
| Framework | Oxide |

**What you will learn**

- Send a GET or POST request with webrequest.Enqueue and explain each argument
- Test the status code before trusting a response, including code 0 for network failure
- Parse a JSON reply defensively and keep the callback short
- Explain why a player must never choose the address a plugin contacts

**Before you start**

- [L056 Reading and saving settings](Academy-L056-Reading-and-saving-settings)
- [L058 Malformed configuration recovery](Academy-L058-Malformed-configuration-recovery)
- [L083 Timers and scheduled tasks](Academy-L083-Timers-and-scheduled-tasks)
- [L084 Coroutines and asynchronous operations](Academy-L084-Coroutines-and-asynchronous-operations)


## In plain English

Sometimes a plugin needs information from, or needs to send information to, a program that is not the game server. Examples: asking a website whether a new version of your plugin exists, sending a message to a chat service, or looking up data kept by a community website. Computers talk to each other for this with **HTTP**, the same language your web browser uses to load a page. The other program is usually called an **API** (application programming interface): a web address that answers requests with structured data instead of a page meant for people.

An HTTP request has four parts you need to know:

- A **URL**, the web address, for example `https://example.com/status`.
- A **method**, which says what you want to do. `GET` means "give me data". `POST` means "here is some data for you to process". Oxide also knows `PUT`, `PATCH` and `DELETE`.
- An optional **body**, the data you send along with a POST.
- **Headers**, small labelled extras such as the type of data you are sending.

The answer comes back as a **status code** (a number: 200 means success, 404 means "not found", 500 means the other side broke) plus a **response body** (the text of the answer, often JSON; see [JSON fundamentals](Academy-L053-JSON-fundamentals)).

The important difference from everything you have written so far is time. Asking a hard drive for a file takes a fraction of a millisecond. Asking a computer on the other side of the world can take a second, or never finish at all. The game server runs your plugin on one **thread** (a single line of work that does one thing at a time) and it also runs the whole game on that same thread. If your plugin sat and waited for a slow website, every player would freeze. So Oxide gives you `webrequest`, which starts the request in the background and later calls a method you supply, a **callback**, when the answer arrives.

This lesson teaches you to use it carefully: check every answer, set time limits, never trust what comes back, and never let a player decide where the server sends requests.

## Compatibility and framework notes

This lesson targets **Oxide and Carbon**. Plugins use the `Oxide.Plugins` namespace and derive from `RustPlugin`, as in the rest of the Academy.

- Signature on Oxide: `webrequest.Enqueue(string url, string body, Action<int, string> callback, Plugin owner, RequestMethod method = RequestMethod.GET, Dictionary<string, string> headers = null, float timeout = 0f, DecompressionMethods decompressionMethod = DecompressionMethods.None)`. The helpers `EnqueueGet`, `EnqueuePost` and `EnqueuePut` exist but are marked obsolete, so prefer `Enqueue`.
- `RequestMethod` has the values `DELETE`, `GET`, `PATCH`, `POST` and `PUT` and lives in the namespace `Oxide.Core.Libraries`, so a plugin that names it needs `using Oxide.Core.Libraries;`.
- Carbon has the same `Enqueue` signature (it returns a request object instead of nothing), a variant `EnqueueData` whose callback receives bytes, and `EnqueueAsync`, which is **Carbon-only**. Code meant for both frameworks can wrap Carbon-only parts in `#if CARBON`. This lesson does not use the async variants. Carbon's configuration file has a `WebRequestIp` setting that overrides the outgoing network address.
- Both frameworks use a default timeout of 30 seconds when you pass `0`.

> **Unverified:** Game members such as `BasePlayer` come from the game's own assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE after referencing your server's assemblies.

> **Unverified:** The source review covers the Oxide `develop` branch. Whether released builds behave exactly the same (in particular the certificate behaviour described under Security considerations) was not checked. The Carbon `EnqueueAsync` signature was not read, and neither was Carbon's certificate handling, nor on which thread Carbon runs `Enqueue` callbacks. Treat the main-thread and certificate statements below as Oxide facts and check them on Carbon before relying on them.

> **Compatibility:** The example below has been reviewed against the Oxide and Carbon source notes only. It has not been compiled or run on either framework.

## Step by step

This lesson builds a small plugin called `ApiProbe`. An administrator with permission types `/apicheck`; the plugin asks one fixed web address for a JSON answer such as `{"status":"ok"}` and tells the administrator the outcome. The address lives in the configuration file. It is never typed into chat.

#### Step 1: Decide what could go wrong

Before writing code, list the failures a network request can have. The other side may be down (code 0). It may answer with an error (404, 500). It may answer with something that is not JSON. It may answer slowly. It may be asked too often by a mischievous player. Each of these gets a line of code in the example.

#### Step 2: Create the file

The file name must equal the class name. Open your server folder (the one that contains `RustDedicated`). On an Oxide server the plugin folder is `oxide/plugins`; on a Carbon server it is `carbon/plugins`.

Windows (PowerShell), Oxide server:

```powershell
Set-Location "C:\rustserver\oxide\plugins"
notepad ApiProbe.cs
```

Ubuntu (bash), Oxide server:

```bash
cd ~/rustserver/oxide/plugins
nano ApiProbe.cs
```

Replace `oxide` with `carbon` in the path on a Carbon server. The paths shown are examples; use the folder where your server lives.

#### Step 3: Paste the complete example

Copy the file from the next section. Save it. Oxide and Carbon watch the plugin folder and compile the file when it changes.

#### Step 4: Set the address

On first load the plugin writes its configuration file: `oxide/config/ApiProbe.json` on Oxide, `carbon/configs/ApiProbe.json` on Carbon. Open it and set `StatusUrl` to a service you control or trust. Then reload the plugin: `oxide.reload ApiProbe` on Oxide, `c.reload ApiProbe` on Carbon.

#### Step 5: Grant the permission and try it

Grant yourself the permission `apiprobe.use` (see [Granting and revoking permissions](Academy-L046-Granting-and-revoking-permissions)), for example with `oxide.grant user <name or id> apiprobe.use` on Oxide or `c.grant` on Carbon. Then type `/apicheck` in game chat.

## Complete example

Framework: Oxide-style, loads on Oxide and, as source, on Carbon. Source-reviewed only: not compiled, not executed, not runtime-qualified.

**ApiProbe.cs** (complete file)

```csharp
using System;
using System.Collections.Generic;
using Newtonsoft.Json;
using Oxide.Core.Libraries;

namespace Oxide.Plugins
{
    [Info("ApiProbe", "WildCat Studio", "1.0.0")]
    [Description("Asks one configured web address for its status and reports the outcome.")]
    public class ApiProbe : RustPlugin
    {
        private const string UsePermission = "apiprobe.use";

        private Configuration config;
        private bool requestInFlight;
        private DateTime nextAllowedUtc = DateTime.MinValue;

        private class Configuration
        {
            [JsonProperty("StatusUrl")]
            public string StatusUrl = "";

            [JsonProperty("TimeoutSeconds")]
            public float TimeoutSeconds = 10f;

            [JsonProperty("MinSecondsBetweenChecks")]
            public int MinSecondsBetweenChecks = 15;
        }

        private class StatusReply
        {
            [JsonProperty("status")]
            public string Status;
        }

        protected override void LoadDefaultConfig()
        {
            config = new Configuration();
        }

        protected override void LoadConfig()
        {
            base.LoadConfig();
            try
            {
                config = Config.ReadObject<Configuration>();
                if (config == null)
                {
                    throw new Exception("Configuration was empty.");
                }
            }
            catch (Exception)
            {
                PrintWarning("Configuration could not be read. Using defaults.");
                LoadDefaultConfig();
            }
            SaveConfig();
        }

        protected override void SaveConfig()
        {
            Config.WriteObject(config, true);
        }

        private void Init()
        {
            permission.RegisterPermission(UsePermission, this);
        }

        private void OnServerInitialized()
        {
            if (string.IsNullOrEmpty(config.StatusUrl))
            {
                PrintWarning("StatusUrl is empty. Set it in the configuration file, then reload.");
            }
        }

        [ChatCommand("apicheck")]
        private void CmdApiCheck(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, UsePermission))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            if (string.IsNullOrEmpty(config.StatusUrl) || !config.StatusUrl.StartsWith("https://"))
            {
                player.ChatMessage("The status address is not configured.");
                return;
            }

            if (requestInFlight)
            {
                player.ChatMessage("A check is already running. Try again in a moment.");
                return;
            }

            if (DateTime.UtcNow < nextAllowedUtc)
            {
                player.ChatMessage("Please wait a little before checking again.");
                return;
            }

            requestInFlight = true;
            nextAllowedUtc = DateTime.UtcNow.AddSeconds(config.MinSecondsBetweenChecks);

            string playerId = player.UserIDString;
            Dictionary<string, string> headers = new Dictionary<string, string>();
            headers["Accept"] = "application/json";

            webrequest.Enqueue(
                config.StatusUrl,
                null,
                (code, response) => OnStatusReply(playerId, code, response),
                this,
                RequestMethod.GET,
                headers,
                config.TimeoutSeconds);
        }

        private void OnStatusReply(string playerId, int code, string response)
        {
            requestInFlight = false;

            string message = DescribeReply(code, response);
            BasePlayer player = FindActivePlayer(playerId);
            if (player != null && player.IsConnected)
            {
                player.ChatMessage(message);
            }
            Puts("Status check finished with code " + code + ".");
        }

        private string DescribeReply(int code, string response)
        {
            if (code == 0)
            {
                return "The status service could not be reached.";
            }
            if (code != 200)
            {
                return "The status service answered with code " + code + ".";
            }
            if (string.IsNullOrEmpty(response) || response.Length > 10000)
            {
                return "The status service sent an unusable answer.";
            }

            try
            {
                StatusReply reply = JsonConvert.DeserializeObject<StatusReply>(response);
                if (reply == null || string.IsNullOrEmpty(reply.Status))
                {
                    return "The status service answer had no status field.";
                }
                string status = reply.Status.Length > 40 ? reply.Status.Substring(0, 40) : reply.Status;
                return "Service status: " + status;
            }
            catch (Exception)
            {
                return "The status service answer could not be read.";
            }
        }

        private BasePlayer FindActivePlayer(string playerId)
        {
            foreach (BasePlayer candidate in BasePlayer.activePlayerList)
            {
                if (candidate.UserIDString == playerId)
                {
                    return candidate;
                }
            }
            return null;
        }

        private void Unload()
        {
            requestInFlight = false;
        }
    }
}
```

## How the code works

**Usings and namespace.** `using Newtonsoft.Json;` provides `JsonProperty` and `JsonConvert`, the JSON tools Oxide itself uses for configuration files. `using Oxide.Core.Libraries;` is needed because `RequestMethod` lives there. Everything else sits inside the block-style `namespace Oxide.Plugins { ... }` with the one-line class declaration and no constructor, as the Academy rules require.

**The configuration class.** `Configuration` holds three settings: the address, the timeout in seconds and the minimum gap between checks. `LoadDefaultConfig` creates a default object. `LoadConfig` calls `base.LoadConfig()` and then reads the file into the typed object. Reading is wrapped in `try`/`catch` because malformed JSON makes `ReadObject` throw an exception; if that happens the plugin warns and falls back to defaults instead of failing to load. `SaveConfig` writes the object back. See [Malformed configuration recovery](Academy-L058-Malformed-configuration-recovery) for the full pattern.

**`Init` and permission.** `permission.RegisterPermission("apiprobe.use", this)` creates the permission. The name starts with the lower-case plugin name and a dot, which is the convention Oxide checks.

**The command.** `[ChatCommand("apicheck")]` makes the method run when a player types `/apicheck`. The method checks, in this order: permission, a configured `https://` address, no request already in flight, and the minimum time since the last check. Each check returns early with a short message. Only after all four pass does the plugin set `requestInFlight` and send the request.

**The request.** `webrequest.Enqueue` receives the URL, a `null` body (a GET has none), the callback written as a **lambda** (a short unnamed method written inline with `=>`), `this` as the owner, the method `RequestMethod.GET`, a headers dictionary and the timeout. The callback receives two values: `code` and `response`. The lambda captures `playerId`, a plain text id, instead of the `BasePlayer` object. The player may have left by the time the answer arrives, so the plugin looks the player up again.

**The callback.** `OnStatusReply` first clears `requestInFlight`, then builds a message with `DescribeReply`, then finds the player in `BasePlayer.activePlayerList` and sends a chat message only if the player is still connected. Oxide queues the callback to run on the main thread, so it is safe to touch game objects here.

**Reading the answer.** `DescribeReply` treats code 0 as "could not reach", any other non-200 code as an error, an empty or huge body as unusable, and only then parses. Parsing sits inside `try`/`catch`; the text is shortened to 40 characters before it is shown to anyone.

**`Unload`.** When the plugin unloads, Oxide aborts its pending requests and does not call their callbacks, so no stale callback arrives afterwards. Resetting the flag is tidy rather than essential.

## Expected behavior

If the plugin loads, the console should show no error. With an empty `StatusUrl` you should see a warning that the address is empty. After you set an `https://` address, reload and grant the permission, typing `/apicheck` as the permitted player should answer within the timeout with one of: `Service status: ...`, a message naming the status code, `The status service could not be reached.` or a message about an unusable answer. A second `/apicheck` inside 15 seconds should be refused with a "please wait" message. A player without the permission should see the permission message. The console should log only `Status check finished with code N.`, never the address.

## Common mistakes

- **File name differs from class name.** `apiprobe.cs` or `ApiProbe-v2.cs` for class `ApiProbe`. Symptom: the plugin does not load or the loader complains. Fix: name the file `ApiProbe.cs`.
- **Class declaration split over two lines.** Keep `public class ApiProbe : RustPlugin` on one line.
- **Forgetting `using Oxide.Core.Libraries;`.** Symptom: compile error saying `RequestMethod` could not be found. Fix: add the using line.
- **Testing only that a response exists.** A 404 or 500 still gives a response body. Always test `code`. Network failure gives code 0 and the response text is an error message, not data.
- **Keeping the `BasePlayer` in the lambda.** The player may have disconnected; the object may be invalid. Keep the id, look the player up when the answer arrives and check `IsConnected`.
- **Sending a body with GET or forgetting the method.** The default method is `GET`; for POST pass `RequestMethod.POST` and the body text explicitly.
- **Passing a timeout of 0 and assuming "no limit".** Zero means "use the 30-second default", not "wait forever".
- **Editing the configuration without reloading.** Settings are read when the plugin loads. Use `oxide.reload ApiProbe` or `c.reload ApiProbe`.

## Troubleshooting

| Symptom | Likely cause | What to do |
| --- | --- | --- |
| Command replies "address is not configured" | `StatusUrl` empty or not starting with `https://` | Edit the config file, reload the plugin |
| Always "could not be reached" | Server has no outbound internet, DNS problem, firewall, or the other side is down | Test the address from the server's own machine with a browser or command-line tool; the plugin reports code 0 for every network failure |
| Code 401 or 403 | The service wants a key or refuses the server | Read the service's documentation; keep keys in the config file only |
| Code 429 | You are asking too often | Raise `MinSecondsBetweenChecks`; see the retry advice in [Discord webhook integrations](Academy-L086-Discord-webhook-integrations) |
| "answer could not be read" | The reply is not the JSON shape the plugin expects | Open the address in a browser and compare the reply with the `status` field the class expects |
| Callback never arrives | The plugin was unloaded or reloaded first (Oxide aborts the request and skips the callback) | Run the command again after the reload finishes |
| The settings are back to their defaults after a reload | The configuration file contains malformed JSON, so the `catch` in `LoadConfig` used the defaults and `SaveConfig` overwrote the file | Read the "Configuration could not be read" warning, then restore `StatusUrl` from a backup copy of the file |

For reading logs while you debug, see [Reading logs and the console while developing](Academy-L103-Reading-logs-and-the-console-while-developing).

## Security considerations

#### Never let a player choose the address

The naive version is tempting: let administrators or players pass the address in chat.

*Fragment, not a complete file:*

```csharp
// UNSAFE: the player decides where the server sends a request.
[ChatCommand("fetch")]
private void CmdFetch(BasePlayer player, string command, string[] args)
{
    webrequest.Enqueue(args[0], null, (code, response) =>
    {
        player.ChatMessage(response);
    }, this);
}
```

This is unsafe for several reasons. The server will contact any address a player names, including addresses on the server's own private network that outsiders could never reach directly; the answer is then printed back to the player. It exposes the server's real network address to whatever site the player picked. `args[0]` throws an error when no argument is given. The callback holds the `BasePlayer` object and prints an unbounded reply into chat. And nothing checks permission or rate.

The safer shape is the one in the complete example: the address comes from the configuration file that only the server owner edits; a command only triggers a request, never chooses its target; permission, rate and "one at a time" guards run first. If a player-supplied value must appear inside a URL (a Steam id in a query, say), validate it strictly (digits only, fixed length) and encode it with `Uri.EscapeDataString`, and keep the host and path fixed in your code or configuration.

#### Secrets and certificates

Keys and tokens belong in the configuration file, not in source code, and never in logs or chat. The Oxide web request library, as read on the `develop` branch, installs a certificate check that **accepts every certificate**. Ordinarily HTTPS protects you from someone on the network path pretending to be the other side; with that check switched off, such an impostor would not be detected. Therefore send nothing over `webrequest` that you would not be willing to expose to an eavesdropper, and prefer services where a leaked key can be rotated cheaply. The Academy rule is that the web request code should never carry passwords of real accounts.

#### Untrusted replies

The response is data from outside. Test the status code, cap its length, parse it inside `try`/`catch`, and shorten any text before showing it. Never use a reply to build a console command, a file path or a database statement. A web service you do not control could change its answer at any time, or someone could impersonate it.

#### Privacy

Do not put player IP addresses, private chat or other personal data into outbound requests. The lesson [Credentials and player privacy](Academy-L093-Credentials-and-player-privacy) expands on this.

## Performance considerations

- The callback runs on the main thread, so keep it short. Parsing a 5 KB reply is fine; parsing a megabyte inside a callback causes a visible pause. The example refuses bodies over 10,000 characters.
- Do not call `webrequest` from hot hooks (hooks that fire many times per second per player, such as `OnPlayerInput`). Sending a request per event multiplies traffic and will get the server blocked. Collect events and send a batch from a timer every few seconds (see [Timers and scheduled tasks](Academy-L083-Timers-and-scheduled-tasks)).
- Bound everything: one request in flight, a minimum gap, and a timeout shorter than the 30-second default when the service is expected to answer quickly.
- Cache results. If many players need the same data, fetch once and keep the value for a minute rather than asking per player.
- Timers you create for polling are destroyed on unload on Oxide, but store the reference and destroy it yourself so the intent is clear.
- If your reply arrives after the player left, do nothing. Wasted work after a disconnect adds up.

## Practice exercises

1. **Read it.** Without running anything, write down what each of the six arguments to `Enqueue` in the example is for.
2. **Add a new status.** Extend `StatusReply` with an integer field `players` (use a `JsonProperty` named `players`) and include it in the chat message when present.
3. **Count failures.** Add an integer `consecutiveFailures`. Increase it when `code` is 0 or at least 500, reset it on success, and when it reaches 5 skip requests for ten minutes by pushing `nextAllowedUtc` forward.
4. **POST a note.** Write a new command `/apinote` for permitted players that sends a short fixed JSON body such as `{"event":"test"}` with `RequestMethod.POST` to a second configured URL, and checks the status code. State why the text must not come from the player.
5. **Review a plugin.** Take the unsafe `/fetch` fragment and list every problem you can find in it, then rewrite it safely.

## Exercise solutions

<details>
<summary>Solution 1</summary>

`url`: the web address to contact. `body`: data to send (`null` for a GET). `callback`: the method called with `(code, response)` when the request finishes, on the main thread. `owner` (`this`): the plugin that owns the request, so Oxide can abort it on unload. `method`: GET, POST and so on. `headers`: extra labelled values such as `Accept`. The last argument, `timeout`, is the limit in seconds; zero means the 30-second default.

</details>


<details>
<summary>Solution 2</summary>

*Fragment, not a complete file:*

```csharp
private class StatusReply
{
    [JsonProperty("status")]
    public string Status;

    [JsonProperty("players")]
    public int Players;
}
```

In `DescribeReply` return `"Service status: " + status + ", players: " + reply.Players`. If the field is missing from the reply the integer stays at 0, so decide whether 0 is acceptable or use `int?` and test for `null`.

</details>


<details>
<summary>Solution 3</summary>

Keep `private int consecutiveFailures;` at class level. In `DescribeReply` (or just before it in `OnStatusReply`) test `if (code == 0 || code >= 500) consecutiveFailures++; else consecutiveFailures = 0;`. After the increment, `if (consecutiveFailures >= 5) { nextAllowedUtc = DateTime.UtcNow.AddMinutes(10); }`. Backing off after repeated failure protects both your server and the other side.

</details>


<details>
<summary>Solution 4</summary>

Read `NoteUrl` from the configuration, check the permission, keep the same guards, and call `webrequest.Enqueue(config.NoteUrl, "{\"event\":\"test\"}", callback, this, RequestMethod.POST, headers, config.TimeoutSeconds);` with a header `headers["Content-Type"] = "application/json";`. The body is fixed by the plugin because player text could contain quotation marks that break the JSON or, worse, be used to inject extra fields. If you ever include player text, build the JSON with `JsonConvert.SerializeObject` rather than by joining strings.

</details>


<details>
<summary>Solution 5</summary>

Problems: the address is chosen by the player (server-side request to any host); no permission check; no argument-count check (`args[0]` crashes with no argument); no timeout; no rate limit or in-flight limit; the callback ignores the status code; the callback captures `BasePlayer` instead of an id; the whole reply is printed to chat without a length limit or parsing; the reply could come from an attacker. The fix is the structure of the complete example: fixed address from the configuration, permission, guards, status test, id capture, length cap.

</details>


## Knowledge check

**Question:** What does the callback of `webrequest.Enqueue` receive when the network is down or the request times out?

- Code 404 and an empty string
- Code 0 and the error text
- Code 500 and the previous answer
- The callback is called with `null`

<details>
<summary>Show the answer</summary>

**Answer:** Code 0 and the error text

Network failure and timeout give code 0 with the exception text as the response. Any real HTTP answer, including 404 and 500, gives its own status code.

</details>


**Question:** On which thread does a plugin's `webrequest` callback run?

- A separate background thread for each request
- The game's main thread
- The thread of the player who typed the command
- It depends on the timeout

<details>
<summary>Show the answer</summary>

**Answer:** The game's main thread

Oxide queues the callback with `NextTick`, so it runs on the main thread. That makes touching game objects safe and also means a slow callback delays every player.

</details>


**Question:** Which design is safest for a command that triggers a web request?

- The player types the full URL after the command
- The URL is hard-coded and the command has no permission
- The URL comes from the owner's configuration file and the command checks permission and rate
- The URL is stored in a data file that players can request edits to

<details>
<summary>Show the answer</summary>

**Answer:** The URL comes from the owner's configuration file and the command checks permission and rate

The owner controls the target, and guards prevent players from using the server as a request relay or flooding the service.

</details>


**Question:** What does a timeout of `0` mean in `Enqueue`?

- Wait forever
- Fail immediately
- Use the default timeout of 30 seconds
- Skip the callback

<details>
<summary>Show the answer</summary>

**Answer:** Use the default timeout of 30 seconds

A per-call timeout of 0 selects the library default, which is 30 seconds on both Oxide and Carbon.

</details>


## Further reading

- [Oxide.Core WebRequests.cs source](https://github.com/OxideMod/Oxide.Core/blob/develop/src/Libraries/WebRequests.cs): the exact signature, timeout, code 0 behaviour, main-thread callback and certificate handling.
- [Oxide web requests guide](https://github.com/OxideMod/Oxide.Docs/tree/main/docs/guides/developers/webrequests.md): the documented callback shape, headers and timeout.
- [Carbon web requests documentation](https://github.com/CarbonCommunity/Carbon.Documentation/tree/main/docs/devs/features/web-requests.md): Carbon's version, including the Carbon-only async variant.
- [Oxide coroutines guide](https://github.com/OxideMod/Oxide.Docs/tree/main/docs/guides/developers/coroutines.md): why long work on the main thread stalls the server.
- [Discord webhook reference](https://docs.discord.com/developers/resources/webhook): a real API your plugin can call; see the next lesson.


---

← [L084 Coroutines and asynchronous operations](Academy-L084-Coroutines-and-asynchronous-operations) | [L086 Discord webhook integrations](Academy-L086-Discord-webhook-integrations) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
