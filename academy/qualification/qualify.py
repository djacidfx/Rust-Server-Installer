# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2026 WildCat Studio
"""Academy qualification driver (Python 3 standard library only).

Stages, in the order they should be run on a prepared test computer:

    manifest   list every example, lesson, project and template and tag what each one uses
    static     checks that need no server and no compiler (editions, notices, banned patterns)
    compile    compile every example in a throw-away project against reference assemblies
    runtime    load, exercise, reload and unload each example on a disposable server
    report     merge the results into a status table: source-reviewed, compile-qualified, runtime-qualified

`manifest` and `static` are cheap and safe to run anywhere. `compile` needs the .NET SDK and
Rust reference assemblies that you supply. `runtime` starts a real Rust server and must run only
on a prepared computer. Nothing here downloads or redistributes Facepunch, Oxide or Carbon files:
you point the driver at assemblies and server folders that your own installer already created.

Results are written to a folder you choose (default: qualification-results/ beside this script,
never inside the published Academy). No result changes any public page by itself: a person
reviews the report and then updates the status wording in academy/licence.json and the lessons.
"""
import argparse
import json
import re
import shutil
import subprocess
import sys
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent
ACA = HERE.parent
ROOT = ACA.parent
EXPECTED = {"lessons": 108, "projects": 30, "templates": 11, "csharp_files": 141}
TIERS = ("source-reviewed", "compile-qualified", "load-tested", "runtime-qualified")

# Tags found by reading each source file. They choose which runtime scenarios apply.
TAGS = {
    "chat-command": r"\[ChatCommand\(|AddCovalenceCommand\(|cmd\.AddChatCommand\(",
    "console-command": r"\[ConsoleCommand\(|AddConsoleCommand\(|\[Command\(",
    "permission": r"RegisterPermission\(|UserHasPermission\(|\[Permission\(",
    "config": r"LoadConfig\(|LoadDefaultConfig\(|SaveConfig\(|Config\.ReadObject|Config\[",
    "data-file": r"Interface\.Oxide\.DataFileSystem|Interface\.GetMod\(\)\.DataFileSystem|ReadObject<|WriteObject\(",
    "timer": r"\btimer\.(Once|Every|In)\(|\bInvokeRepeating\(",
    "hook-player": r"void (OnPlayer\w+|OnUser\w+|CanUserLogin|OnPlayerConnected)\(",
    "ui": r"\bCuiHelper\b|\bCUI\b|LUI\b|CuiElementContainer",
    "web-request": r"webrequest\.Enqueue|WebRequests\.|HttpClient",
    "plugin-call": r"\bCall(?:Hook)?\(|\bplugins\.Find\(|\[PluginReference\]",
    "lang": r"lang\.RegisterMessages|lang\.GetMessage",
}
CARBON_NATIVE = re.compile(r"\bCarbonPlugin\b|namespace\s+Carbon\.Plugins|using\s+Carbon\.")
OXIDE_SHAPE = re.compile(r"namespace\s+Oxide\.Plugins")
# Source patterns the static stage reports for a person to look at.
RISKY = {
    "null caller reaches a privileged action": r"arg\.Player\(\)\s*==\s*null[^\n]*\n?[^\n]*\b(Give|Kick|Ban|Teleport|server_console)\b",
    "unconditional file overwrite after failed read": r"catch\s*(\([^)]*\))?\s*\{\s*\}",
}


def unsafe_exception_output(text):
    """Return the ways a caught exception's own text is used in code (message, stack trace or the whole object)."""
    found = set()
    for var in set(re.findall(r"catch\s*\(\s*[\w.]+\s+(\w+)\s*\)", text)) | {"ex"}:
        v = re.escape(var)
        for label, rx in (("message", r"\b%s\s*\??\.\s*Message\b"), ("stack trace", r"\b%s\s*\??\.\s*StackTrace\b"),
                          ("ToString", r"\b%s\s*\??\.\s*ToString\s*\("),
                          ("inner exception", r"\b%s\s*\??\.\s*(?:InnerException|GetBaseException)\b"),
                          ("interpolated", r"\{\s*%s\s*(?:[:}])"), ("concatenated", r"\+\s*%s\s*(?:[+);])"),
                          ("passed to a logger", r"\b(?:Puts|Print|PrintWarning|PrintError)\s*\(\s*%s\s*\)")):
            if re.search(rx % v, text):
                found.add(label)
    return sorted(found)


# (source, should it be flagged) pairs for `selftest`.
LOGGING_CASES = [
    ('catch (Exception ex) { PrintError("Save failed: " + ex.Message); }', True),
    ('catch (Exception ex) { PrintError($"Save failed: {ex.Message}"); }', True),
    ('catch (Exception ex) { PrintError($"Save failed: {ex}"); }', True),
    ('catch (Exception ex) { Puts("Save failed: " + ex); }', True),
    ('catch (System.Exception err) { PrintWarning(err.StackTrace); }', True),
    ('catch (Exception e) { player.ChatMessage(e.ToString()); }', True),
    ('catch (Exception ex) { PrintError(ex.InnerException.Source); }', True),
    ('catch (Exception ex) { PrintError(ex); }', True),
    ('catch (Exception ex) { PrintError("Save failed (" + ex.GetType().Name + "). Check free disk space."); }', False),
    ('catch (Exception ex) { PrintWarning($"Config unreadable: {ex.GetType().Name}"); }', False),
    ('player.ChatMessage(config.Message);', False),
]


def read(path):
    return Path(path).read_text(encoding="utf-8", errors="replace")


def framework_of(text):
    if CARBON_NATIVE.search(text):
        return "carbon-native"
    if OXIDE_SHAPE.search(text):
        return "oxide"
    return "snippet"


def spdx_of(text):
    m = re.search(r"SPDX-License-Identifier:\s*([A-Za-z0-9.\-+]+)", text) or re.search(r"^// Licence:\s*(GPL-3\.0-only|MIT)\b", text, re.M)
    return m.group(1) if m else None


def build_manifest(downloads):
    items = []
    for path in sorted(Path(downloads).rglob("*.cs")):
        rel = path.relative_to(downloads).as_posix()
        text = read(path)
        kind = rel.split("/")[0].rstrip("s")  # lesson / project / template
        items.append({
            "id": rel, "kind": kind, "owner": rel.split("/")[1] if "/" in rel else "",
            "file": path.name, "framework": framework_of(text), "licence": spdx_of(text),
            "lines": text.count("\n") + 1, "tags": [t for t, rx in TAGS.items() if re.search(rx, text)],
            "class": (re.search(r"class\s+(\w+)\s*:\s*(?:RustPlugin|CarbonPlugin|CovalencePlugin)", text) or [None, None])[1],
        })
    return items


def lesson_ids(academy):
    return sorted(p.name.split("-")[0] for p in (academy / "lessons").glob("L*.md"))


def counts(academy, items):
    return {"lessons": len(lesson_ids(academy)),
            "projects": len([p for p in (academy / "projects").iterdir() if p.is_dir()]),
            "templates": len(list((academy / "templates").glob("*.cs"))),
            "csharp_files": len(items)}


def cmd_manifest(a):
    out = Path(a.out)
    out.mkdir(parents=True, exist_ok=True)
    items = build_manifest(a.downloads)
    got = counts(ACA, items)
    problems = ["%s: expected %d, found %d" % (k, v, got[k]) for k, v in EXPECTED.items() if got[k] != v]
    (out / "manifest.json").write_text(json.dumps({"counts": got, "items": items}, indent=1), encoding="utf-8", newline="\n")
    by = {}
    for i in items:
        by[i["framework"]] = by.get(i["framework"], 0) + 1
    print("manifest: %s; frameworks %s; %s" % (got, by, "OK" if not problems else problems))
    return 1 if problems else 0


def run(cmd, cwd=None, timeout=600):
    p = subprocess.run(cmd, cwd=cwd, capture_output=True, text=True, timeout=timeout)
    return p.returncode, (p.stdout or "") + (p.stderr or "")


def cmd_static(a):
    out = Path(a.out)
    out.mkdir(parents=True, exist_ok=True)
    res = {"stage": "static", "checks": []}

    def add(name, ok, detail=""):
        res["checks"].append({"name": name, "ok": ok, "detail": detail[-600:]})
        print(("PASS " if ok else "FAIL ") + name)

    py = sys.executable
    for name, cmd in (("academy check", [py, str(ACA / "build" / "build.py"), "check"]),
                      ("editions match a fresh build", [py, str(ACA / "build" / "build.py"), "verify"])):
        rc, text = run(cmd, cwd=str(ROOT))
        add(name, rc == 0, text)
    items = build_manifest(a.downloads)
    bad = [i["id"] for i in items if i["licence"] not in ("MIT", "GPL-3.0-only")]
    add("every example names an SPDX licence", not bad, ", ".join(bad[:10]))
    wrong = [i["id"] for i in items if (i["framework"] == "carbon-native") != (i["licence"] == "GPL-3.0-only")]
    add("Carbon-native examples are GPL-3.0-only and all others MIT", not wrong, ", ".join(wrong[:10]))
    leaks = []
    for i in items:
        kinds = unsafe_exception_output(read(Path(a.downloads) / i["id"]))
        if kinds:
            leaks.append("%s (%s)" % (i["id"], ", ".join(kinds)))
    add("no example writes an exception message, stack trace or exception object", not leaks, "; ".join(leaks[:10]))
    gen = unsafe_exception_output(read(ACA / "assets" / "academy-generator.js"))
    add("generator output writes no exception message, stack trace or exception object", not gen, ", ".join(gen))
    findings = []
    for i in items:
        text = read(Path(a.downloads) / i["id"])
        for label, rx in RISKY.items():
            if re.search(rx, text):
                findings.append({"id": i["id"], "pattern": label})
    res["review_findings"] = findings
    add("risky patterns listed for manual review (informational)", True, "%d findings" % len(findings))
    (out / "static.json").write_text(json.dumps(res, indent=1), encoding="utf-8", newline="\n")
    return 0 if all(c["ok"] for c in res["checks"]) else 1


CSPROJ = """<Project Sdk="Microsoft.NET.Sdk">
  <PropertyGroup><TargetFramework>{tfm}</TargetFramework><LangVersion>{lang}</LangVersion><Nullable>disable</Nullable>
    <EnableDefaultCompileItems>false</EnableDefaultCompileItems><NoWarn>CS0618;CS1591</NoWarn></PropertyGroup>
  <ItemGroup><Compile Include="Plugin.cs" /></ItemGroup>
  <ItemGroup>{refs}</ItemGroup>
</Project>
"""


def cmd_compile(a):
    """Compile each example alone in a temporary project. Needs dotnet and your own reference assemblies."""
    if not shutil.which("dotnet"):
        print("compile: the .NET SDK (dotnet) is not installed; nothing was run.")
        return 2
    ref = Path(a.references or "")
    if not ref.is_dir():
        print("compile: pass --references with a folder of the assemblies your server uses (RustDedicated_Data/Managed plus Oxide.* or Carbon.* files).")
        return 2
    dlls = sorted(ref.glob("*.dll"))
    refs = "".join('<Reference Include="%s"><HintPath>%s</HintPath></Reference>' % (d.stem, d.as_posix()) for d in dlls)
    out = Path(a.out)
    (out / "compile").mkdir(parents=True, exist_ok=True)
    work = Path(a.work)
    results = []
    for i in build_manifest(a.downloads):
        if i["framework"] == "snippet":
            results.append({"id": i["id"], "status": "skipped", "why": "not a complete plugin file"})
            continue
        if i["framework"] == "carbon-native" and not a.carbon:
            results.append({"id": i["id"], "status": "skipped", "why": "needs --carbon references"})
            continue
        d = work / re.sub(r"[^A-Za-z0-9]+", "_", i["id"])
        d.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(Path(a.downloads) / i["id"], d / "Plugin.cs")
        (d / "q.csproj").write_text(CSPROJ.format(tfm=a.tfm, lang=a.lang, refs=refs), encoding="utf-8")
        rc, text = run(["dotnet", "build", str(d / "q.csproj"), "-nologo", "-v", "q", "-o", str(d / "bin")], timeout=300)
        results.append({"id": i["id"], "status": "compiled" if rc == 0 else "failed", "log": text[-1500:] if rc else ""})
        print(results[-1]["status"], i["id"])
        shutil.rmtree(d, ignore_errors=True)
    (out / "compile" / "compile.json").write_text(json.dumps(results, indent=1), encoding="utf-8", newline="\n")
    return 1 if any(r["status"] == "failed" for r in results) else 0


# Scenarios applied at runtime. Each one names what to do and what the log must (not) contain.
SCENARIOS = {
    "load": {"always": True, "expect": "loaded plugin", "forbid": ["Error while compiling", "Failed to call hook", "NullReferenceException"]},
    "reload": {"always": True, "expect": "loaded plugin", "forbid": ["Failed to call hook"]},
    "unload": {"always": True, "expect": "unloaded plugin", "forbid": ["Failed to call hook"]},
    "chat-command-denied": {"tag": "permission", "note": "run the command as a player without the permission: expect a refusal message and no state change"},
    "chat-command-allowed": {"tag": "permission", "note": "grant the permission, run the command: expect the documented result"},
    "console-unidentified-caller": {"tag": "console-command", "note": "run from the server console: expect a refusal for privileged actions, never an elevated action"},
    "config-regenerates": {"tag": "config", "note": "delete the config file, reload: expect a fresh default file and no exception"},
    "log-no-secrets-config": {"tag": "config", "note": "put a canary such as CANARY_SECRET_7f3a into a config value and then break the JSON, reload: expect the failed operation and exception type in the log, and no canary, webhook address or absolute filesystem path in any line the plugin wrote"},
    "log-no-secrets-data": {"tag": "data-file", "note": "put a canary into the data file and then break the JSON, reload: expect the failed operation and exception type, and no canary or absolute filesystem path in any line the plugin wrote"},
    "log-no-secrets-request": {"tag": "web-request", "note": "configure a URL containing a canary token and make the request fail: expect the status or failure type only, and no URL, token or response body in the log"},
    "config-corrupt": {"tag": "config", "note": "write invalid JSON, reload: expect a logged warning with the exception type only and a safe fallback"},
    "data-corrupt": {"tag": "data-file", "note": "write invalid JSON into the data file, reload: expect no crash and no silent overwrite of the damaged file"},
    "data-persists": {"tag": "data-file", "note": "change state, reload: expect the state is restored"},
    "timer-cleanup": {"tag": "timer", "note": "unload: expect no further output from the plugin's timers"},
    "web-request-failure": {"tag": "web-request", "note": "point the URL at a closed local port: expect a logged failure and no crash"},
    "dependency-missing": {"tag": "plugin-call", "note": "load without the optional dependency: expect a graceful message"},
    "ui-open-close": {"tag": "ui", "note": "open and close the interface, disconnect while open: expect no leftover elements"},
}


def scenarios_for(item):
    out = []
    for name, s in SCENARIOS.items():
        if s.get("always") or s.get("tag") in item["tags"]:
            out.append(name)
    return out


def cmd_plan(a):
    """Write the full per-example scenario plan without running anything."""
    out = Path(a.out)
    out.mkdir(parents=True, exist_ok=True)
    items = build_manifest(a.downloads)
    plan = []
    for i in items:
        if i["framework"] == "snippet":
            continue
        targets = ["carbon"] if i["framework"] == "carbon-native" else ["oxide", "carbon"]
        plan.append({"id": i["id"], "targets": targets, "scenarios": scenarios_for(i), "class": i["class"]})
    (out / "plan.json").write_text(json.dumps({"scenarios": SCENARIOS, "plan": plan}, indent=1), encoding="utf-8", newline="\n")
    total = sum(len(p["scenarios"]) * len(p["targets"]) for p in plan)
    print("plan: %d plugin files, %d scenario runs" % (len(plan), total))
    return 0


def cmd_runtime(a):
    """Drive a disposable server. Reads the plan, installs one plugin at a time, collects logs.

    Not implemented as an unattended server launcher on purpose: it calls the installer's own
    commands, which you configure in the profile file (see README.md, 'Runtime profile'). It
    refuses to run unless --i-am-on-the-test-computer is given."""
    if not a.i_am_on_the_test_computer:
        print("runtime: refused. This stage starts a real Rust server and is meant only for the prepared test computer.")
        return 2
    plan_file = Path(a.out) / "plan.json"
    if not a.profile or not Path(a.profile).is_file() or not plan_file.is_file():
        print("runtime: needs --profile (an existing JSON file) and a plan.json in --out (run `plan` first).")
        return 2
    prof = json.loads(read(a.profile))
    missing = [k for k in ("server_log", "plugin_dirs", "console") if k not in prof]
    if missing or not a.target or a.target not in prof.get("plugin_dirs", {}):
        print("runtime: the profile needs %s, and --target must be one of its plugin_dirs keys (oxide or carbon)." % (", ".join(missing) or "plugin_dirs"))
        return 2
    plan = json.loads(read(plan_file))["plan"]
    log_path = Path(prof["server_log"])
    results = []
    for entry in plan:
        for target in [t for t in entry["targets"] if t == a.target]:
            folder = Path(prof["plugin_dirs"][target])
            src = Path(a.downloads) / entry["id"]
            dst = folder / src.name
            row = {"id": entry["id"], "target": target, "status": "unknown", "events": []}
            if dst.exists():  # never overwrite or delete a file this run did not create
                row["status"] = "driver-error"
                row["events"] = ["a file named %s already exists in the plugin folder; left untouched" % src.name]
                results.append(row)
                print(row["status"], entry["id"], target)
                continue
            try:
                start = log_path.stat().st_size if log_path.exists() else 0
                shutil.copyfile(src, dst)
                run(prof["console"]["load"].format(plugin=entry["class"]).split())
                time.sleep(prof.get("settle_seconds", 8))
                for step in ("reload", "unload"):
                    run(prof["console"][step].format(plugin=entry["class"]).split())
                    time.sleep(prof.get("settle_seconds", 8))
                text = log_path.read_text(encoding="utf-8", errors="replace")[start:] if log_path.exists() else ""
                bad = [f for f in SCENARIOS["load"]["forbid"] if f in text]
                row["status"] = "failed" if bad else "load-tested"
                row["events"] = bad
                row["log_excerpt"] = text[-1200:]
            except Exception as ex:  # a driver error is a result, not a crash
                row["status"] = "driver-error"
                row["events"] = [type(ex).__name__]
            finally:
                dst.unlink(missing_ok=True)
            results.append(row)
            print(row["status"], entry["id"], target)
    (Path(a.out) / ("runtime-%s.json" % a.target)).write_text(json.dumps(results, indent=1), encoding="utf-8", newline="\n")
    print("Scenarios marked with a note in plan.json still need their manual or scripted steps; see README.md.")
    return 1 if any(r["status"] in ("failed", "driver-error") for r in results) else 0


def cmd_report(a):
    out = Path(a.out)
    items = json.loads(read(out / "manifest.json"))["items"]
    comp = {r["id"]: r for r in json.loads(read(out / "compile" / "compile.json"))} if (out / "compile" / "compile.json").exists() else {}
    runt = {}
    for f in sorted(out.glob("runtime-*.json")):
        for r in json.loads(read(f)):
            runt.setdefault(r["id"], []).append(r)
    rows, summary = [], {t: 0 for t in TIERS}
    for i in items:
        tier = "source-reviewed"
        if comp.get(i["id"], {}).get("status") == "compiled":
            tier = "compile-qualified"
        rr = runt.get(i["id"], [])
        need = 1 if i["framework"] == "carbon-native" else 2
        loaded = len({r["target"] for r in rr if r["status"] == "load-tested"})
        if tier == "compile-qualified" and loaded >= need:
            tier = "load-tested"  # scripted load, reload and unload only
        if tier == "load-tested" and a.scenarios_done:
            tier = "runtime-qualified"  # a person confirms the scenario rows too (see README)
        summary[tier] += 1
        rows.append("| %s | %s | %s | %s |" % (i["id"], i["framework"], i["licence"], tier))
    text = ["# Academy qualification report", "", "| Tier | Examples |", "|---|---|"] + ["| %s | %d |" % (t, summary[t]) for t in TIERS]
    text += ["", "| Example | Framework | Licence | Tier |", "|---|---|---|---|"] + rows
    (out / "report.md").write_text("\n".join(text) + "\n", encoding="utf-8", newline="\n")
    print(summary)
    return 0


def cmd_selftest(a):
    """Check the logging detector against known safe and unsafe samples."""
    bad = [src for src, flagged in LOGGING_CASES if bool(unsafe_exception_output(src)) != flagged]
    for src in bad:
        print("FAIL", src)
    print("selftest: %d/%d logging cases correct" % (len(LOGGING_CASES) - len(bad), len(LOGGING_CASES)))
    return 1 if bad else 0


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("command", choices=["selftest", "manifest", "static", "plan", "compile", "runtime", "report"])
    ap.add_argument("--downloads", default=str(ROOT / "Plugin_Academy" / "downloads"))
    ap.add_argument("--out", default=str(HERE / "qualification-results"))
    ap.add_argument("--work", default=str(HERE / "qualification-results" / "work"))
    ap.add_argument("--references", help="folder of reference assemblies for compile")
    ap.add_argument("--carbon", action="store_true", help="the references include Carbon assemblies")
    ap.add_argument("--tfm", default="net48")
    ap.add_argument("--lang", default="latest")
    ap.add_argument("--profile", help="runtime profile JSON")
    ap.add_argument("--target", choices=["oxide", "carbon"], help="framework the runtime profile belongs to")
    ap.add_argument("--scenarios-done", action="store_true", help="report: every scenario row in plan.json has been confirmed by a person")
    ap.add_argument("--i-am-on-the-test-computer", action="store_true")
    a = ap.parse_args()
    return {"selftest": cmd_selftest, "manifest": cmd_manifest, "static": cmd_static, "plan": cmd_plan, "compile": cmd_compile,
            "runtime": cmd_runtime, "report": cmd_report}[a.command](a)


if __name__ == "__main__":
    sys.exit(main())
