[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# Timers and scheduling


**Applies to:** Oxide (verified from source and docs) and Carbon (verified for the API; whether Carbon cleans up timers on unload is unverified). Source-reviewed only.

Lessons: [Timed announcements](Academy-L033-Timed-announcements), [Timers and scheduled tasks](Academy-L083-Timers-and-scheduled-tasks), [Coroutines and asynchronous operations](Academy-L084-Coroutines-and-asynchronous-operations), [HTTP requests](Academy-L085-HTTP-requests-and-external-APIs), [Performance](Academy-L094-Performance-and-memory-management).

## Plugin timer (`timer` field)

| Member | Signature | Notes | Confidence |
| --- | --- | --- | --- |
| `Once` | `Timer Once(float seconds, Action callback)` | Runs once | verified |
| `In` | `Timer In(float seconds, Action callback)` | Alias of `Once` | verified |
| `Every` | `Timer Every(float interval, Action callback)` | Until destroyed or the plugin unloads; core `Repeat` with reps `-1` | verified |
| `Repeat` | `Timer Repeat(float interval, int repeats, Action callback)` | Docs say 0 repeats behaves like continuous (core body not read) | verified (docs); unverified (body) |
| `Destroy` | `void Destroy(ref Timer timer)` | `DestroyToPool` then sets the variable to null | verified |
| `NextFrame` | `protected void NextFrame(Action callback)` | `Interface.Oxide.NextTick(callback)` | verified |
| `NextTick` | `protected void NextTick(Action callback)` | Same as `NextFrame` | verified |

Oxide `Timer` object members: `Repetitions`, `Delay`, `Callback`, `Destroyed`, `Owner`, `Reset(float delay = -1, int repetitions = 1)`, `Destroy()`, `DestroyToPool()`. The docs say `Destroy()` does not return the instance to the pool; `DestroyToPool()` and `timer.Destroy(ref t)` do.

The core `Libraries.Timer` additionally has `TimerInstance Once(float delay, Action callback, Plugin owner = null)`, `TimerInstance Repeat(float delay, int reps, Action callback, Plugin owner = null)` and `NextFrame(Action callback)`; it has no `Every`. A timer created there with `owner` null is not cleaned up.

## Carbon

| Member | Detail | Confidence |
| --- | --- | --- |
| `In(float, Action, Plugin = null)`, `Once` (calls `In`) | `Once`/`In` may return null when the plugin or persistence is invalid | verified (source); inferred (null case) |
| `Every(float, Action, Plugin = null)`, `Repeat(float time, int times, Action, Plugin = null)` | | verified |
| `Destroy(ref TimerInstance)`, `DestroyAll()`, `Clear()` | Timers tracked per owner under a lock | verified |
| `TimerInstance` | `Destroy()`, `Reset(float delay = -1f, int repetitions = 1)`, `Destroyed`, `Repetitions`, `TimesTriggered` | verified |
| `NextFrame`, `NextTick` | Same thing, kept for Oxide compatibility | verified |

Whether Carbon destroys a plugin's timers on unload (calling `DestroyAll` or `Clear`) was not located. Destroy your timers in `Unload()` on both frameworks.

## Cleanup pattern

*Fragment, not a complete file:*

```csharp
// Oxide RustPlugin (Carbon: the field type is TimerInstance in its own library, so verify the name).
private Timer _announceTimer;

private void OnServerInitialized()
{
    // CUSTOMIZE: interval in seconds
    _announceTimer = timer.Every(300f, () => Puts("Scheduled task ran."));
}

private void Unload()
{
    _announceTimer?.Destroy();
    _announceTimer = null;
}
```

On Oxide, timers with the plugin as owner are also destroyed when the plugin is removed (the timer subscribes to `OnRemovedFromManager`). Destroying them yourself is still the right habit, especially for references held in fields.

## Threading and callbacks

| Fact | Confidence |
| --- | --- |
| Hooks and coroutines run on the game main thread; slow work stalls frames | verified (coroutines docs); inferred for timers |
| Web request callbacks are queued with `NextTick` and run on the main thread | verified |
| If the owning plugin is removed, the request is aborted and the callback is not invoked | verified |
| Oxide logs "Calling 'hook' on 'Name vX' took Nms" for slow hooks | verified (pattern); thresholds unread |
| `OnFrame` sets `HookedOnFrame`; no docs advice on cost | verified (flag); unverified (advice) |

## Web requests

| Item | Detail | Confidence |
| --- | --- | --- |
| Signature | `void Enqueue(string url, string body, Action<int, string> callback, Plugin owner, RequestMethod method = RequestMethod.GET, Dictionary<string, string> headers = null, float timeout = 0f, DecompressionMethods decompressionMethod = DecompressionMethods.None)` | verified |
| `RequestMethod` | `DELETE`, `GET`, `PATCH`, `POST`, `PUT` | verified |
| Timeout | Seconds; 0 uses the static default of 30 | verified |
| Result | `(int code, string response)`; 4xx and 5xx arrive as codes; network failure or timeout gives code 0 with exception text | verified |
| Convenience | `EnqueueGet`, `EnqueuePost`, `EnqueuePut` (marked obsolete in the Oxide source) | verified |
| Carbon | Same signature but returns `WebRequest`; adds `EnqueueData`, `EnqueueAsync`, `EnqueueDataAsync` (`EnqueueAsync` on `CarbonPlugin` only) | verified (docs and source) |
| TLS | Oxide's library accepts all certificates (develop branch) | verified (released builds unchecked) |

Treat any URL containing a token (for example a Discord webhook) as a secret. Discord's execute call is `POST /webhooks/{id}/{token}`; a body such as `{"content": "text"}` is the minimal form, `content` is limited to 2000 characters, success is `204` unless `wait` is set, and a `429` carries `retry_after`.

## Coroutines

Documented yields: `null`, `WaitForSeconds`, `WaitForSecondsRealtime`, `WaitForEndOfFrame`, `WaitForFixedUpdate`, `WaitUntil`, `WaitWhile`; `StopCoroutine` and `StopAllCoroutines`. The docs example uses a private `MonoBehaviour` that starts its own coroutine. `ServerMgr.Instance.StartCoroutine` and `InvokeRepeating` are unverified; do not teach them. Coroutines are not threads.

## Rules of thumb (Academy guidance)

- Keep a timer reference whenever you may need to stop it; destroy it in `Unload()`.
- Do not start a timer per player without removing it when the player disconnects.
- Prefer one timer that loops a list over many one-shot timers.
- Do not use `async`/`await` for game logic (Academy guidance: conservative C# for the net48 runtime).

Sources: https://github.com/OxideMod/Oxide.CSharp/blob/develop/src/PluginTimers.cs, https://docs.oxidemod.com/guides/developers/timers, https://github.com/OxideMod/Oxide.Core/blob/develop/src/Libraries/Timer.cs, https://github.com/OxideMod/Oxide.CSharp/blob/develop/src/CSharpPlugin.cs, https://github.com/OxideMod/Oxide.Core/blob/develop/src/Libraries/WebRequests.cs, https://docs.oxidemod.com/guides/developers/webrequests, https://github.com/OxideMod/Oxide.Docs/tree/main/docs/guides/developers/coroutines.md, https://carbonmod.gg/devs/features/timers, https://carbonmod.gg/devs/features/web-requests, https://docs.discord.com/developers/resources/webhook, https://docs.discord.com/developers/topics/rate-limits.


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
