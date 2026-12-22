#!/usr/bin/env python3
"""Academy build tool: validates the canonical source and generates the three editions.

Standard library only. Run ``python academy/build/build.py --help``.
"""
import argparse
import hashlib
import html
import json
import re
import shutil
import sys
import zipfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import mdlite  # noqa: E402
from mdlite import esc, inline  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
ACA = ROOT / "academy"
SITE_BASE = "/rust-server-installer/plugin-development/"
CANON = "https://wildcatstudio.us/rust-server-installer/plugin-development/"
REPO_BLOB = "https://github.com/djacidfx/Rust-Server-Installer/blob/main/academy/"
SECTIONS = ["In plain English", "Compatibility and framework notes", "Step by step", "Complete example", "How the code works",
            "Expected behavior", "Common mistakes", "Troubleshooting", "Security considerations", "Performance considerations",
            "Practice exercises", "Exercise solutions", "Knowledge check", "Further reading"]
PROJECT_SECTIONS = ["Overview", "Features", "Commands", "Permissions", "Configuration", "Dependencies", "Installation",
                    "Customization", "Expected behavior", "Known limitations", "Qualification status"]
UNOFFICIAL = ("WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by "
              "Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.")
STATUS = ("Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified "
          "against a live Rust server.")
FIXED_ZIP_TIME = (2026, 1, 1, 0, 0, 0)



class BuildError(Exception):
    pass


# ---------------------------------------------------------------- loading

def parse_front(text, name):
    m = re.match(r"^---\n(.*?)\n---\n(.*)$", text.replace("\r\n", "\n"), re.S)
    if not m:
        raise BuildError("%s: missing front matter" % name)
    data, key = {}, None
    for line in m.group(1).split("\n"):
        if not line.strip():
            continue
        item = re.match(r"^\s+-\s+(.*)$", line)
        if item and key:
            data.setdefault(key, []).append(item.group(1).strip())
            continue
        kv = re.match(r"^([A-Za-z_]+):\s*(.*)$", line)
        if not kv:
            raise BuildError("%s: cannot read front matter line %r" % (name, line))
        key, val = kv.group(1), kv.group(2).strip()
        if val.startswith("[") and val.endswith("]"):
            data[key] = [v.strip() for v in val[1:-1].split(",") if v.strip()]
        elif val == "":
            data[key] = []
        else:
            data[key] = val.strip("\"'") if val[:1] in "\"'" else val
    return data, m.group(2)


def slug_of(title):
    return mdlite.slugify(title)[:60].strip("-")


class Lesson:
    pass


class Project:
    pass


def load():
    cur = json.loads((ACA / "curriculum.json").read_text(encoding="utf-8"))
    lessons, modules, errors = [], [], []
    files = {p.name[:4]: p for p in (ACA / "lessons").glob("L*.md")}
    for mi, mod in enumerate(cur["modules"]):
        m = {"id": mod["id"], "title": mod["title"], "summary": mod["summary"], "number": mi + 1, "lessons": []}
        for row in mod["lessons"]:
            les = Lesson()
            les.id, les.title, les.diff, les.minutes, les.fw = row
            les.module = m
            les.slug = "%s-%s" % (les.id.lower(), slug_of(les.title))
            path = files.get(les.id)
            les.path = path
            les.front, les.body = {}, ""
            if path:
                try:
                    les.front, les.body = parse_front(path.read_text(encoding="utf-8"), path.name)
                except BuildError as e:
                    errors.append(str(e))
            les.exists = bool(path) and bool(les.front)
            m["lessons"].append(les)
            lessons.append(les)
        modules.append(m)
    for i, les in enumerate(lessons):
        les.prev = lessons[i - 1] if i else None
        les.next = lessons[i + 1] if i + 1 < len(lessons) else None
    projects = []
    pdirs = {p.name.split("-")[0]: p for p in (ACA / "projects").glob("P*") if p.is_dir()}
    for pid, cls, title, level in cur["projects"]:
        p = Project()
        p.id, p.cls, p.title, p.level = pid, cls, title, level
        p.slug = "%s-%s" % (pid.lower(), slug_of(title))
        p.dir = pdirs.get(pid)
        p.front, p.body, p.files = {}, "", []
        if p.dir and (p.dir / "README.md").exists():
            try:
                p.front, p.body = parse_front((p.dir / "README.md").read_text(encoding="utf-8"), pid)
            except BuildError as e:
                errors.append(str(e))
            p.files = sorted(f for f in p.dir.iterdir() if f.is_file() and f.name != "README.md")
        p.exists = bool(p.front)
        projects.append(p)
    refs = []
    for f in sorted((ACA / "reference").glob("*.md")):
        try:
            front, body = parse_front(f.read_text(encoding="utf-8"), f.name)
        except BuildError as e:
            errors.append(str(e))
            continue
        refs.append({"key": f.stem, "title": front.get("title", f.stem), "summary": front.get("summary", ""), "body": body, "front": front})
    templates = []
    tj = ACA / "templates" / "templates.json"
    if tj.exists():
        templates = json.loads(tj.read_text(encoding="utf-8"))
    hooks = json.loads((ACA / "reference" / "hooks.json").read_text(encoding="utf-8")) if (ACA / "reference" / "hooks.json").exists() else []
    glossary = json.loads((ACA / "reference" / "glossary.json").read_text(encoding="utf-8")) if (ACA / "reference" / "glossary.json").exists() else []
    return {"cur": cur, "modules": modules, "lessons": lessons, "projects": projects, "refs": refs, "templates": templates,
            "hooks": hooks, "glossary": glossary, "errors": errors, "version": cur["contentVersion"]}


# ---------------------------------------------------------------- validation

def strip_cs(code):
    code = re.sub(r"/\*.*?\*/", "", code, flags=re.S)
    code = re.sub(r'\$?@?"(?:[^"\\\n]|\\.|"")*"', '""', code)
    code = re.sub(r"'(?:[^'\\\n]|\\.)+'", "''", code)
    return re.sub(r"//[^\n]*", "", code)


def lint_cs(code, where):
    problems = []
    s = strip_cs(code)
    stack, pairs = [], {")": "(", "]": "[", "}": "{"}
    for ch in s:
        if ch in "([{":
            stack.append(ch)
        elif ch in pairs:
            if not stack or stack.pop() != pairs[ch]:
                problems.append("%s: unbalanced %r" % (where, ch))
                break
    if stack:
        problems.append("%s: unclosed %r" % (where, stack[-1]))
    if re.search(r":\s*(RustPlugin|CovalencePlugin|CarbonPlugin)\b", s) and "[Info(" not in s:
        problems.append("%s: plugin class without [Info(...)]" % where)
    return problems


def lesson_checks(data):
    problems, warnings = [], []
    ids = {l.id for l in data["lessons"]} | {p.id for p in data["projects"]} | {r["key"] for r in data["refs"]} | {"hooks", "glossary", "source-register"}
    for les in data["lessons"]:
        if not les.exists:
            problems.append("%s: lesson file missing or has no front matter" % les.id)
            continue
        f = les.front
        if f.get("id") != les.id:
            problems.append("%s: front matter id is %r" % (les.id, f.get("id")))
        for key in ("title", "summary", "objectives", "prerequisites"):
            if not f.get(key):
                problems.append("%s: front matter %r is empty" % (les.id, key))
        if f.get("title") and f["title"] != les.title:
            problems.append("%s: title differs from curriculum.json" % les.id)
        if len(f.get("summary", "")) > 160:
            problems.append("%s: summary longer than 160 characters" % les.id)
        for pre in f.get("prerequisites", []):
            if re.fullmatch(r"L\d{3}", pre) and pre not in ids:
                problems.append("%s: prerequisite %s does not exist" % (les.id, pre))
        heads = [b[2] for b in mdlite.parse(les.body) if b[0] == "h" and b[1] == 2]
        if heads != SECTIONS:
            problems.append("%s: sections are %s, expected %s" % (les.id, heads, SECTIONS))
        blocks = mdlite.parse(les.body)
        names, has_file, has_frag = set(), False, False
        for b in blocks:
            if b[0] == "code" and b[1].lang in ("csharp", "cs"):
                c = b[1]
                if c.filename:
                    has_file = True
                    if c.filename in names:
                        problems.append("%s: duplicate file name %s" % (les.id, c.filename))
                    names.add(c.filename)
                    problems += lint_cs(c.text, "%s %s" % (les.id, c.filename))
                elif c.fragment:
                    has_frag = True
                else:
                    problems.append("%s: C# block is neither file= nor fragment" % les.id)
            if b[0] in ("details", "check"):
                pass
        if has_frag and not has_file:
            problems.append("%s: fragments without a complete file= example" % les.id)
        for kind, target in re.findall(r"\]\((lesson|project|ref|template):([^)#]*)", les.body):
            if target and target not in ids and not any(t["id"] == target for t in data["templates"]):
                problems.append("%s: broken link %s:%s" % (les.id, kind, target))
        words = len(re.findall(r"\w+", les.body))
        if words < 900:
            warnings.append("%s: only %d words" % (les.id, words))
    for p in data["projects"]:
        if not p.exists:
            problems.append("%s: project README missing" % p.id)
            continue
        heads = [b[2] for b in mdlite.parse(p.body) if b[0] == "h" and b[1] == 2]
        if heads != PROJECT_SECTIONS:
            problems.append("%s: project sections are %s" % (p.id, heads))
        cs = [f for f in p.files if f.suffix == ".cs"]
        if not cs:
            problems.append("%s: no .cs source" % p.id)
        for f in cs:
            problems += lint_cs(f.read_text(encoding="utf-8"), "%s %s" % (p.id, f.name))
        for key in ("title", "summary", "level", "framework", "commands", "permissions", "dependencies"):
            if key not in p.front:
                problems.append("%s: project front matter lacks %r" % (p.id, key))
    for e in data["errors"]:
        problems.append(e)
    return problems, warnings


def _banned(extra=None):
    """Generic patterns plus any extra terms listed one per line in a local file.

    The file is named by --banned-terms or, failing that, the ACADEMY_BANNED_TERMS environment variable. Without
    either, or when the variable names a file that does not exist, only the generic patterns apply. A file named
    with --banned-terms must exist.
    """
    import os
    terms = ["co-authored-by", "generated with"]
    extra = extra or os.environ.get("ACADEMY_BANNED_TERMS")
    if extra and os.path.exists(extra):
        terms += [t.strip() for t in open(extra, encoding="utf-8") if t.strip()]
    return re.compile("|".join(r"\b%s\b" % re.escape(t) for t in terms), re.I)


BANNED = _banned()


def attribution_scan(root=None):
    """Return public-content lines that contain disallowed attribution text."""
    hits = []
    for base in ("lessons", "projects", "templates", "reference", "registers", "assets"):
        for f in (root or ACA).joinpath(base).rglob("*"):
            if f.is_file() and f.suffix in (".md", ".cs", ".json", ".js", ".css", ".html", ".py", ".txt"):
                for n, line in enumerate(f.read_text(encoding="utf-8", errors="replace").splitlines(), 1):
                    if BANNED.search(line):
                        hits.append("%s:%d: %s" % (f.relative_to(root or ACA), n, line.strip()[:120]))
    return hits


# ---------------------------------------------------------------- notices and licence boundaries

NOTICE_BEGIN = "// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----"
NOTICE_END = "// ---- end notice ----"


def licence_cfg():
    return json.loads((ACA / "licence.json").read_text(encoding="utf-8"))


CARBON_NATIVE = re.compile(r"\bCarbonPlugin\b|namespace\s+Carbon\.")

MIT_TEXT = """MIT License

Copyright (c) {year} {holder}

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
"""


def mit_applied(cfg=None):
    ex = (cfg or licence_cfg())["examples"]
    return bool(ex.get("applied") and ex.get("approvedBy"))


def notice_lines(cfg=None, text=""):
    """Header for example code: MIT once approved, GPL-3.0-only for Carbon-native examples and while unapproved."""
    cfg = cfg or licence_cfg()
    head = "// Copyright (c) %s %s - %s" % (cfg["year"], cfg["holder"], cfg["url"])
    what = "// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server."
    if mit_applied(cfg) and not CARBON_NATIVE.search(text):
        lic = ["// SPDX-License-Identifier: MIT",
               "// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register."]
    elif mit_applied(cfg):
        lic = ["// Licence: %s. This Carbon-native example is outside the separate MIT licence until the Carbon licensing" % cfg["installer"],
               "// question is resolved. See LICENSING.txt in the Academy download and the Academy licence register."]
    else:
        lic = ["// Licence: %s as part of the Rust Server Installer repository. See the Academy licence register for any separate licence." % cfg["installer"]]
    return [NOTICE_BEGIN, head, what] + lic + [NOTICE_END]


def with_notice(text, cfg=None):
    """Return the C# text with exactly one managed notice block at the top."""
    text = text.replace("\r\n", "\n")
    if text.startswith(NOTICE_BEGIN):
        end = text.find(NOTICE_END)
        if end != -1:
            text = text[end + len(NOTICE_END):].lstrip("\n")
    return "\n".join(notice_lines(cfg, text)) + "\n" + text


def licensing_text(cfg=None):
    """LICENSING.txt shipped with every example download: the boundaries and the full MIT text."""
    cfg = cfg or licence_cfg()
    if not mit_applied(cfg):
        return ("WildCat Studio Plugin Development Academy: licensing\n\nEverything here is GPL-3.0-only as part of the Rust Server Installer "
                "repository. No separate licence has been applied.\n")
    return ("WildCat Studio Plugin Development Academy: licensing\n"
            "==================================================\n\n"
            "Copyright (c) %(year)s %(holder)s - %(url)s\n\n"
            "MIT licence (text below) applies to:\n"
            "  - the example plugin source files (.cs) and example configuration/data files (.json) in the Academy projects;\n"
            "  - the complete example source files (.cs) in the lessons;\n"
            "  - the starter templates and the C# text the template generator produces for Oxide.\n\n"
            "GPL-3.0-only (the licence of the Rust Server Installer repository) continues to apply to:\n"
            "  - the Rust Server Installer, the Academy software (build tool, template generator program, page scripts and styles);\n"
            "  - the lesson text, project READMEs, reference pages, glossary and registers;\n"
            "  - every file marked in its own header as GPL-3.0-only, including the Carbon-native examples (CarbonPlugin or\n"
            "    namespace Carbon.*) and the Carbon-native output of the template generator, until the question of how Carbon's\n"
            "    GPL-3.0 licence affects plugins loaded by it has been answered.\n\n"
            "No Facepunch assemblies, game assets, Oxide or Carbon source, or third-party plugin source is included.\n"
            "WildCat Studio is an independent, unofficial resource. This is information, not legal advice.\n\n"
            "----------------------------------------------------------------\n\n") % cfg + MIT_TEXT.format(**cfg)


def page_note():
    return STATUS + " " + licence_note()


def licence_note(cfg=None):
    if not mit_applied(cfg):
        return "Licence: everything here is GPL-3.0-only as part of the Rust Server Installer repository."
    return ("Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio "
            "(Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. "
            "See About, licensing and sources.")


def stamp_headers(check_only=False):
    """Apply the managed notice to every example plugin and template source file."""
    changed = []
    files = sorted(ACA.glob("projects/*/*.cs")) + sorted(ACA.glob("templates/*.cs"))
    for f in files:
        old = f.read_text(encoding="utf-8")
        new = with_notice(old)
        if new != old:
            changed.append(f.relative_to(ACA).as_posix())
            if not check_only:
                f.write_text(new, encoding="utf-8", newline="\n")
    for target in (ACA / "projects" / "LICENSING.txt", ACA / "templates" / "LICENSING.txt"):
        body = licensing_text()
        if not target.exists() or target.read_text(encoding="utf-8") != body:
            changed.append(target.relative_to(ACA).as_posix())
            if not check_only:
                target.write_text(body, encoding="utf-8", newline="\n")
    return len(files), changed


def compile_assumptions():
    """Collect every Unverified callout and project qualification note into registers/runtime-assumptions.md."""
    data = load()
    generic = re.compile(r"^(Game members such as|Everything here is source-reviewed only)", re.I)
    out = ["# Unverified runtime assumptions\n",
           "Nothing in the Academy has been compiled or run on a Rust server. This page lists, per lesson and project, every statement marked **Unverified** in the source text, so a maintainer can qualify them one by one. The standard note about game members (confirm names in your IDE) is shown once, not repeated.\n",
           "Generated by `build.py assumptions`. Do not edit by hand; fix the source lesson and regenerate.\n",
           "## Standard note on game members\n",
           "Names such as `BasePlayer`, `player.displayName`, `player.ChatMessage(...)`, `ItemManager`, `HitInfo` and `ConVar.*` come from the game's own assemblies, which the Academy does not redistribute and could not inspect. Lessons use them in the standard patterns, isolate them where practical, and tell readers to confirm each one in their IDE.\n"]
    total = 0

    def collect(text):
        items, cur = [], None
        for line in text.splitlines():
            m = re.match(r"^>\s*\*\*Unverified:?\*\*:?\s*(.*)$", line)
            if m:
                cur = [m.group(1)]
                items.append(cur)
            elif cur is not None and line.startswith(">"):
                cur.append(line.lstrip("> ").strip())
            else:
                cur = None
        return [" ".join(x).strip() for x in items if not generic.match(" ".join(x).strip())]
    out.append("## Lessons\n")
    for l in data["lessons"]:
        its = collect(l.body)
        if its:
            out.append("### %s %s\n" % (l.id, l.title))
            out += ["- " + i for i in its]
            out.append("")
            total += len(its)
    out.append("## Projects\n")
    for pr in data["projects"]:
        its = collect(pr.body)
        q = re.search(r"## Qualification status\n(.*?)(?:\n## |\Z)", pr.body, re.S)
        extra = [ln[2:].strip() for ln in (q.group(1).splitlines() if q else []) if ln.startswith("- Unverified")]
        its += extra
        if its:
            out.append("### %s %s\n" % (pr.id, pr.title))
            out += ["- " + i for i in its]
            out.append("")
            total += len(its)
    (ACA / "registers" / "runtime-assumptions.md").write_text("\n".join(out) + "\n", encoding="utf-8", newline="\n")
    return total


def register_urls():
    path = ACA / "registers" / "source-register.md"
    return set(re.findall(r"https?://[^\s)|>]+", path.read_text(encoding="utf-8"))) if path.exists() else set()


def link_report(data):
    known = register_urls()
    stripped = {u.rstrip("/.,") for u in known}
    domains = {re.match(r"https?://([^/]+)", u).group(1) for u in known}
    unknown, bad_domain = [], []
    texts = [("%s" % l.id, l.body) for l in data["lessons"]] + [(p.id, p.body) for p in data["projects"]] + [(r["key"], r["body"]) for r in data["refs"]]
    for owner, body in texts:
        for url in re.findall(r"\]\((https?://[^)\s]+)\)", body):
            u = url.split("#")[0].rstrip("/.,")
            if u in stripped:
                continue
            unknown.append((owner, url))
            if re.match(r"https?://([^/]+)", url).group(1) not in domains:
                bad_domain.append((owner, url))
    return unknown, bad_domain


# ---------------------------------------------------------------- site map and links

class Paths:
    """Maps logical page paths to links for one edition."""

    def __init__(self, mode):
        self.mode = mode  # 'offline' or 'site'

    def page(self, frm, to):
        if self.mode == "site":
            return SITE_BASE + (to + "/" if to else "")
        up = "../" * (frm.count("/") + 1 if frm else 0)
        return (up + (to + "/" if to else "") + "index.html") if up or to else "index.html"

    def asset(self, frm, to):
        if self.mode == "site":
            return SITE_BASE + to
        return "../" * (frm.count("/") + 1 if frm else 0) + to


def make_resolver(data, paths, frm):
    lessons = {l.id: l for l in data["lessons"]}
    projects = {p.id: p for p in data["projects"]}
    refs = {r["key"] for r in data["refs"]} | {"hooks", "glossary", "source-register"}
    tmpl = {t["id"]: t for t in data["templates"]}

    def resolve(url):
        frag = ""
        if "#" in url:
            url, frag = url.split("#", 1)
            frag = "#" + frag
        if url.startswith(("http://", "https://", "mailto:")):
            return url + frag
        if url == "" and frag:
            return frag
        kind, _, key = url.partition(":")
        if kind == "lesson" and key in lessons:
            return paths.page(frm, "lessons/" + lessons[key].slug) + frag
        if kind == "project" and key in projects:
            return paths.page(frm, "projects/" + projects[key].slug) + frag
        if kind == "ref" and key in refs:
            return paths.page(frm, "reference/" + key) + frag
        if kind == "template" and key in tmpl:
            return paths.page(frm, "templates") + "#" + key
        if kind == "generator":
            return paths.page(frm, "generator") + frag
        if kind == "page":
            return paths.page(frm, key) + frag
        raise BuildError("unresolvable link %r on %s" % (url, frm or "index"))
    return resolve


# ---------------------------------------------------------------- shared page pieces

DIFF_CLASS = {"b": "beginner", "i": "intermediate", "a": "advanced"}
FW_CLASS = {"g": "general", "o": "oxide", "c": "carbon", "b": "both"}


def badge(data, kind, value):
    table = data["cur"]["difficulty"] if kind == "d" else data["cur"]["framework"]
    cls = (DIFF_CLASS if kind == "d" else FW_CLASS)[value]
    return '<span class="ac-badge ac-%s ac-%s">%s</span>' % ("diff" if kind == "d" else "fw", cls, esc(table[value]))


def nav_html(data, paths, frm, current_id):
    out = ['<div class="ac-nav-tools"><label for="ac-search">Search the course</label>'
           '<input type="search" id="ac-search" placeholder="Try hook, permission or JSON" autocomplete="off" hidden>'
           '<div class="ac-filters" hidden><label>Level <select id="ac-f-diff"><option value="">All</option><option value="b">Beginner</option>'
           '<option value="i">Intermediate</option><option value="a">Advanced</option></select></label>'
           '<label>Framework <select id="ac-f-fw"><option value="">All</option><option value="o">Oxide</option>'
           '<option value="c">Carbon</option><option value="b">Both</option><option value="g">General</option></select></label></div>'
           '<p class="ac-progress-line" role="status" hidden></p>'
           '<div id="ac-results" class="ac-results" hidden></div></div>']
    out.append('<ul class="ac-nav-top"><li><a href="%s">Academy home</a></li><li><a href="%s">Learning paths</a></li>'
               '<li><a href="%s">Projects</a></li><li><a href="%s">Templates</a></li><li><a href="%s">Template generator</a></li>'
               '<li><a href="%s">Reference library</a></li></ul>' % tuple(paths.page(frm, p) for p in
               ["", "learning-paths", "projects", "templates", "generator", "reference"]))
    for m in data["modules"]:
        is_open = any(l.id == current_id for l in m["lessons"])
        out.append('<details class="ac-mod"%s><summary>Module %d · %s</summary><ul>' % (" open" if is_open else "", m["number"], esc(m["title"])))
        for l in m["lessons"]:
            cur = ' aria-current="page"' if l.id == current_id else ""
            out.append('<li data-id="%s" data-d="%s" data-f="%s"><a href="%s"%s>%s %s</a></li>' % (
                l.id, l.diff, l.fw, paths.page(frm, "lessons/" + l.slug), cur, l.id, esc(l.title)))
        out.append("</ul></details>")
    return "".join(out)


def breadcrumb(paths, frm, trail):
    items = [("Academy", "")] + trail
    out = []
    for i, (label, to) in enumerate(items):
        if i == len(items) - 1:
            out.append('<li><span aria-current="page">%s</span></li>' % esc(label))
        else:
            out.append('<li><a href="%s">%s</a></li>' % (paths.page(frm, to), esc(label)))
    return '<nav class="ac-breadcrumb" aria-label="Breadcrumb"><ol>%s</ol></nav>' % "".join(out)


def toc_html(ids):
    items = [i for i in ids if i[0] == 2]
    if not items:
        return ""
    return '<nav class="ac-toc" aria-label="On this page"><p class="ac-toc-title">On this page</p><ol>%s</ol></nav>' % "".join(
        '<li><a href="#%s">%s</a></li>' % (i[1], esc(i[2])) for i in items)


# ---------------------------------------------------------------- page shells

class Shell:
    """Wraps a page body for one edition."""

    def __init__(self, mode, site_shell=None):
        self.mode = mode
        self.paths = Paths(mode)
        self.site = None
        if mode == "site":
            self.site = self._load_site(site_shell)

    @staticmethod
    def _load_site(path):
        text = Path(path).read_text(encoding="utf-8")
        head_start = re.search(r"<head>(.*?)<!-- BEGIN WILDCAT SEO -->", text, re.S).group(1)
        seo = re.search(r"<!-- BEGIN WILDCAT SEO -->(.*?)<!-- END WILDCAT SEO -->", text, re.S).group(1)
        icons = "".join(re.findall(r'<link rel="(?:icon|apple-touch-icon|manifest)"[^>]*>\n?', seo))
        head_start = re.sub(r'<link rel="stylesheet" href="/css/(?:rust-handbook|lightbox|back-to-top)\.css">', "", head_start)
        header = re.search(r"<header class=\"ws-header.*?</header>", text, re.S).group(0)
        footer = re.search(r"<footer class=\"site-footer.*?</footer>", text, re.S).group(0)
        body_tag = re.search(r"<body[^>]*>", text).group(0)
        body_tag = body_tag.replace('class="', 'class="ac-page ').replace(" hb-page", "")
        skip = re.search(r'<a class="px-skip"[^>]*>[^<]*</a>', text).group(0)
        proxalume = '<script src="/js/proxalume.js" defer></script>'
        return {"head": head_start, "icons": icons, "header": header, "footer": footer, "body": body_tag, "skip": skip, "script": proxalume}

    def render(self, frm, title, description, body, kind="WebPage", extra_ld="", crumbs=None, noindex=False):
        a = self.paths.asset
        css = ['<link rel="stylesheet" href="%s">' % a(frm, "assets/academy.css"),
               '<link rel="stylesheet" href="%s">' % a(frm, "assets/theme-%s.css" % ("site" if self.mode == "site" else "offline"))]
        scripts = '<script src="%s" defer></script><script src="%s" defer></script>' % (
            a(frm, "assets/search-index.js"), a(frm, "assets/academy.js"))
        if self.mode == "site":
            s = self.site
            url = CANON + (frm + "/" if frm else "")
            full_title = "%s | WildCat Studio" % title
            ld = {"@context": "https://schema.org", "@type": kind, "@id": url + "#page", "url": url, "name": full_title,
                  "description": description, "inLanguage": "en-US", "isPartOf": {"@id": "https://wildcatstudio.us/#website"},
                  "publisher": {"@id": "https://wildcatstudio.us/#organization"}}
            crumb_ld = {"@context": "https://schema.org", "@type": "BreadcrumbList", "itemListElement": [
                {"@type": "ListItem", "position": i + 1, "name": n, "item": u} for i, (n, u) in enumerate(
                    [("Projects", "https://wildcatstudio.us/projects/"), ("Rust Server Installer", "https://wildcatstudio.us/rust-server-installer/"),
                     ("Plugin Development Academy", CANON)] + [(n, CANON + t + "/") for n, t in (crumbs or [])])]}
            seo = ('<!-- BEGIN WILDCAT SEO -->\n<title>%s</title>\n<meta name="description" content="%s">\n'
                   '<meta name="robots" content="%s">\n<link rel="canonical" href="%s">\n%s'
                   '<meta property="og:type" content="website"><meta property="og:site_name" content="WildCat Studio">\n'
                   '<meta property="og:title" content="%s"><meta property="og:description" content="%s">\n'
                   '<meta property="og:url" content="%s"><meta property="og:locale" content="en_US">\n'
                   '<meta property="og:image" content="https://wildcatstudio.us/art/social/rust-server-installer.jpg">\n'
                   '<meta property="og:image:type" content="image/jpeg"><meta property="og:image:width" content="1200"><meta property="og:image:height" content="630">\n'
                   '<meta property="og:image:alt" content="WildCat Studio — Rust Server Installer social preview">\n'
                   '<meta name="twitter:card" content="summary_large_image"><meta name="twitter:title" content="%s">\n'
                   '<meta name="twitter:description" content="%s">\n'
                   '<meta name="twitter:image" content="https://wildcatstudio.us/art/social/rust-server-installer.jpg">\n'
                   '<meta name="twitter:image:alt" content="WildCat Studio — Rust Server Installer social preview">\n'
                   '<script type="application/ld+json">%s</script>\n<script type="application/ld+json">%s</script>\n%s'
                   '<!-- END WILDCAT SEO -->\n') % (
                esc(full_title), esc(description), "noindex, follow" if noindex else "index, follow, max-image-preview:large", url, s["icons"],
                esc(full_title), esc(description), url, esc(full_title), esc(description),
                json.dumps(ld, ensure_ascii=False), json.dumps(crumb_ld, ensure_ascii=False), extra_ld)
            return ("<!doctype html>\n<html lang=\"en\"><head>%s%s%s</head>\n%s%s%s\n<main id=\"main\">%s</main>\n%s%s%s</body></html>\n" % (
                s["head"], seo, "\n".join(css), s["body"], s["skip"], s["header"], body, s["footer"], s["script"], scripts))
        home = self.paths.asset(frm, "../Rust_Server_Administrator_Handbook.html")
        return ("<!doctype html>\n<html lang=\"en\"><head><meta charset=\"utf-8\"><meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">\n"
                "<title>%s · WildCat Studio Plugin Academy</title><meta name=\"description\" content=\"%s\">\n%s\n"
                "<script>try{if(localStorage.getItem('ac-theme')==='dark')document.documentElement.classList.add('dark')}catch(e){}</script>\n"
                "</head><body class=\"ac-page ac-offline\"><a class=\"ac-skip\" href=\"#main\">Skip to content</a>\n"
                "<header class=\"ac-topbar\"><a class=\"ac-brand\" href=\"%s\">WildCat Studio <span>Plugin Development Academy</span></a>"
                "<nav aria-label=\"Handbook\"><a href=\"%s\">Back to the handbook</a> "
                "<button type=\"button\" id=\"ac-theme\" class=\"ac-btn\" hidden>Dark mode</button></nav></header>\n"
                "<main id=\"main\">%s</main>\n<footer class=\"ac-footer\"><p>%s</p><p>Content version %s. %s</p></footer>\n%s</body></html>\n" % (
                    esc(title), esc(description), "\n".join(css), self.paths.page(frm, ""), home, body,
                    esc(UNOFFICIAL), "{VERSION}", esc(page_note()), scripts))


def layout(data, shell, frm, current_id, content, toc="", trail=None):
    nav = nav_html(data, shell.paths, frm, current_id)
    if esc(page_note()) not in content:  # every page states the review status and the licensing boundaries
        content += '<p class="ac-status ac-note">%s</p>' % esc(page_note())
    return ('<div class="ac-layout"><div class="ac-side"><button type="button" class="ac-btn ac-toggle" aria-controls="ac-nav" aria-expanded="false" hidden>Course menu</button>'
            '<nav id="ac-nav" class="ac-navbox" aria-label="Course navigation">%s</nav></div>'
            '<article class="ac-article">%s%s</article>%s</div>' % (nav, breadcrumb(shell.paths, frm, trail or []), content, toc))


# ---------------------------------------------------------------- lesson pages

def lesson_page(data, shell, les):
    frm = "lessons/" + les.slug
    resolve = make_resolver(data, shell.paths, frm)
    mdlite._CHECK_ID[0] = 0
    ids = []
    body = mdlite.render(les.body, resolve, ids=ids)
    # Wrap the solutions in collapsible blocks only when the author did not.
    f = les.front
    prereq = []
    for p in f.get("prerequisites", []):
        if re.fullmatch(r"L\d{3}", p):
            t = next(x for x in data["lessons"] if x.id == p)
            prereq.append('<li><a href="%s">%s %s</a></li>' % (shell.paths.page(frm, "lessons/" + t.slug), t.id, esc(t.title)))
        else:
            prereq.append("<li>%s</li>" % inline(p, resolve))
    objectives = "".join("<li>%s</li>" % inline(o, resolve) for o in f.get("objectives", []))
    files = []
    for b in mdlite.parse(les.body):
        if b[0] == "code" and b[1].filename:
            files.append(b[1].filename)
    dl = ""
    if files:
        dl = '<p class="ac-downloads"><strong>Download:</strong> %s</p>' % " · ".join(
            '<a href="%s" download>%s</a>' % (shell.paths.asset(frm, "downloads/lessons/%s/%s" % (les.id, n)), esc(n)) for n in files)
    proj = ""
    if f.get("project"):
        pj = next((x for x in data["projects"] if x.id == f["project"]), None)
        if pj:
            proj = '<p class="ac-related">Related project: <a href="%s">%s %s</a></p>' % (
                shell.paths.page(frm, "projects/" + pj.slug), pj.id, esc(pj.title))
    pager = pager_html(data, shell, frm, les)
    head = ('<header class="ac-lesson-head"><p class="ac-kicker">Module %d · %s · Lesson %s</p><h1>%s</h1>'
            '<ul class="ac-meta"><li>%s</li><li>About %d minutes</li><li>%s</li><li class="ac-id">%s</li></ul>'
            '<p class="ac-status">%s</p></header>'
            '<section class="ac-box ac-objectives" aria-labelledby="obj-h"><h2 id="obj-h">What you will learn</h2><ul>%s</ul>'
            '<h3>Before you start</h3><ul>%s</ul></section>%s%s' % (
                les.module["number"], esc(les.module["title"]), les.id, esc(les.title), badge(data, "d", les.diff), les.minutes,
                badge(data, "f", les.fw), les.id, esc(page_note()), objectives, "".join(prereq), dl, proj))
    done = ('<div class="ac-done"><button type="button" class="ac-btn ac-mark" data-id="%s" hidden>Mark this lesson complete</button></div>' % les.id)
    content = head + '<div class="ac-body">' + body + "</div>" + done + pager
    page = layout(data, shell, frm, les.id, content, toc_html(ids), [(les.module["title"], "") if False else ("Lesson " + les.id, "lessons/" + les.slug)])
    desc = f["summary"]
    return frm, shell.render(frm, "%s %s" % (les.id, les.title), desc, page, kind="LearningResource",
                             crumbs=[("Lesson %s" % les.id, "lessons/" + les.slug)])


def pager_html(data, shell, frm, les):
    def one(l, label, cls):
        if not l:
            return '<span class="ac-pg %s"></span>' % cls
        return '<a class="ac-pg %s" href="%s"><small>%s</small>%s %s</a>' % (cls, shell.paths.page(frm, "lessons/" + l.slug), label, l.id, esc(l.title))
    return '<nav class="ac-pager" aria-label="Lesson navigation">%s%s</nav>' % (one(les.prev, "Previous lesson", "ac-prev"), one(les.next, "Next lesson", "ac-next"))


# ---------------------------------------------------------------- other pages

def download_list(shell, frm, items):
    return "".join('<li><a href="%s" download>%s</a></li>' % (shell.paths.asset(frm, href), esc(label)) for label, href in items)


def landing_page(data, shell):
    frm = ""
    p = shell.paths
    mods = []
    for m in data["modules"]:
        rows = "".join('<li data-d="%s" data-f="%s" data-id="%s"><a href="%s">%s %s</a> %s</li>' % (
            l.diff, l.fw, l.id, p.page(frm, "lessons/" + l.slug), l.id, esc(l.title), badge(data, "d", l.diff)) for l in m["lessons"])
        mods.append('<section class="ac-card" data-module><h3>Module %d · %s</h3><p>%s</p><ul class="ac-lessons">%s</ul></section>' % (
            m["number"], esc(m["title"]), esc(m["summary"]), rows))
    total = len(data["lessons"])
    body = ('<header class="ac-hero"><p class="ac-kicker">Rust Server Installer · Education</p><h1>Rust Plugin Development Academy</h1>'
            '<p class="ac-lead">Learn to write your own Rust server plugins in C#, from your very first line of code to publishing and maintaining a plugin. '
            'The course has %d lessons in %d modules, %d original example projects, starter templates, a template generator and a reference library. Everything is free, needs no account and works without tracking.</p>'
            '<p class="ac-status">%s</p><p class="ac-unofficial">%s</p>'
            '<p class="ac-actions"><a class="ac-btn ac-primary" href="%s">Start with lesson 1</a> <a class="ac-btn" href="%s">Choose a learning path</a> '
            '<a class="ac-btn" href="%s">Template generator</a></p></header>' % (
                total, len(data["modules"]), len(data["projects"]), esc(page_note()), esc(UNOFFICIAL),
                p.page(frm, "lessons/" + data["lessons"][0].slug), p.page(frm, "learning-paths"), p.page(frm, "generator")))
    body += ('<section class="ac-box" id="find"><h2>Find a lesson</h2><div class="ac-index-tools"><label for="ac-search2">Search</label>'
             '<input type="search" id="ac-search2" placeholder="Search lessons, projects and reference" autocomplete="off" hidden>'
             '<div id="ac-results2" class="ac-results" hidden></div><p class="ac-progress-line" role="status" hidden></p></div></section>')
    body += '<section id="course"><h2>The course</h2><div class="ac-cards">%s</div></section>' % "".join(mods)
    body += ('<section class="ac-box"><h2>How the Academy fits together</h2><ul><li><a href="%s">Learning paths</a> for beginners, intermediate and advanced developers.</li>'
             '<li><a href="%s">Projects</a>: %d complete, original example plugins.</li><li><a href="%s">Templates</a> and the <a href="%s">generator</a> for starting new plugins.</li>'
             '<li><a href="%s">Reference library</a>: hooks, lifecycle, cheat sheets, errors, glossary and developer resources.</li>'
             '<li><a href="%s">About, licensing and sources</a>.</li></ul></section>' % (
                 p.page(frm, "learning-paths"), p.page(frm, "projects"), len(data["projects"]), p.page(frm, "templates"),
                 p.page(frm, "generator"), p.page(frm, "reference"), p.page(frm, "about")))
    content = body
    page = ('<div class="ac-layout"><div class="ac-side"><button type="button" class="ac-btn ac-toggle" aria-controls="ac-nav" aria-expanded="false" hidden>Course menu</button>'
            '<nav id="ac-nav" class="ac-navbox" aria-label="Course navigation">%s</nav></div><article class="ac-article">%s</article></div>' % (
                nav_html(data, p, frm, None), content))
    return frm, shell.render(frm, "Rust Plugin Development Academy",
                             "A free, beginner-friendly course on writing Rust server plugins in C# for Oxide and Carbon, with projects, templates and a reference library.",
                             page, kind="CollectionPage")


PATHS = {
    "beginner": ("Beginner path", "No programming experience needed. Learn what plugins are, learn C#, build a development server and write your first working plugins.",
                 ["M01", "M02", "M03", "M04"]),
    "intermediate": ("Intermediate path", "You can write simple C#. Learn hooks, permissions, commands, configuration and data, and gameplay changes.",
                     ["M05", "M06", "M07", "M08"]),
    "advanced": ("Advanced path", "You have written plugins. Learn interfaces, dependencies, web requests, security, performance, publishing and long-term maintenance.",
                 ["M09", "M10", "M11", "M12"]),
}


def paths_page(data, shell):
    frm = "learning-paths"
    p = shell.paths
    out = ['<header class="ac-lesson-head"><h1>Learning paths</h1><p class="ac-lead">Pick the path that matches what you can already do. You can switch at any time; every lesson lists what it assumes.</p></header>']
    for key, (title, text, mods) in PATHS.items():
        items = []
        for m in data["modules"]:
            if m["id"] in mods:
                items.append("<h3>Module %d · %s</h3><ol class=\"ac-lessons\">%s</ol>" % (m["number"], esc(m["title"]), "".join(
                    '<li><a href="%s">%s %s</a> <small>%d min</small></li>' % (p.page(frm, "lessons/" + l.slug), l.id, esc(l.title), l.minutes) for l in m["lessons"])))
        projs = [x for x in data["projects"] if x.level == {"beginner": "b", "intermediate": "i", "advanced": "a"}[key]]
        out.append('<section class="ac-box" id="%s"><h2>%s</h2><p>%s</p>%s<h3>Projects for this path</h3><ul>%s</ul></section>' % (
            key, title, esc(text), "".join(items), "".join('<li><a href="%s">%s %s</a></li>' % (p.page(frm, "projects/" + x.slug), x.id, esc(x.title)) for x in projs)))
    page = layout(data, shell, frm, None, "".join(out), "", [("Learning paths", "learning-paths")])
    return frm, shell.render(frm, "Learning paths", "Beginner, intermediate and advanced learning paths through the Rust Plugin Development Academy.", page, crumbs=[("Learning paths", "learning-paths")])


def project_pages(data, shell):
    pages = []
    p = shell.paths
    # index
    rows = []
    for pr in data["projects"]:
        rows.append('<tr data-d="%s"><td>%s</td><td><a href="%s">%s</a></td><td>%s</td><td>%s</td><td><a href="%s" download>ZIP</a></td></tr>' % (
            pr.level, pr.id, p.page("projects", "projects/" + pr.slug), esc(pr.title), badge(data, "d", pr.level),
            esc(pr.front.get("summary", "")), p.asset("projects", "downloads/projects/%s.zip" % pr.slug)))
    bundles = download_list(shell, "projects", [("All projects (ZIP)", "downloads/bundles/all-projects.zip"),
                                              ("Beginner projects (ZIP)", "downloads/bundles/beginner-projects.zip"),
                                              ("Intermediate projects (ZIP)", "downloads/bundles/intermediate-projects.zip"),
                                              ("Advanced projects (ZIP)", "downloads/bundles/advanced-projects.zip")])
    body = ('<header class="ac-lesson-head"><h1>Practical projects</h1><p class="ac-lead">%d original plugins, from Hello World to a complete server essentials capstone. '
            'Each has a README, source, configuration, permissions, commands, installation steps, customization notes and limitations.</p><p class="ac-status">%s</p></header>'
            '<section class="ac-box"><h2>Bundles</h2><ul>%s</ul></section>'
            '<div class="ac-scroll" tabindex="0" role="region" aria-label="Project list"><table><thead><tr><th scope="col">ID</th><th scope="col">Project</th><th scope="col">Level</th><th scope="col">What it does</th><th scope="col">Download</th></tr></thead><tbody>%s</tbody></table></div>'
            % (len(data["projects"]), esc(page_note()), bundles, "".join(rows)))
    pages.append(("projects", shell.render("projects", "Practical plugin projects", "Thirty original Rust plugin projects, from Hello World to a complete server essentials capstone.",
                                           layout(data, shell, "projects", None, body, "", [("Projects", "projects")]), crumbs=[("Projects", "projects")])))
    for pr in data["projects"]:
        frm = "projects/" + pr.slug
        resolve = make_resolver(data, p, frm)
        mdlite._CHECK_ID[0] = 0
        ids = []
        text = mdlite.render(pr.body, resolve, ids=ids)
        fl = pr.front
        meta = ('<ul class="ac-meta"><li>%s</li><li>%s</li><li class="ac-id">%s</li></ul>' % (badge(data, "d", pr.level), esc(fl.get("framework", "")), pr.id))
        srcs = []
        for f in pr.files:
            raw = f.read_text(encoding="utf-8")
            lang = {".cs": "csharp", ".json": "json"}.get(f.suffix, "text")
            c = mdlite.Code(lang, "file=%s" % f.name, raw)
            srcs.append('<details class="ac-details"><summary>%s</summary>%s<p><a href="%s" download>Download %s</a></p></details>' % (
                esc(f.name), mdlite.render_code(c), p.asset(frm, "downloads/projects/%s/%s" % (pr.slug, f.name)), esc(f.name)))
        links = ", ".join('<a href="%s">%s</a>' % (p.page(frm, "lessons/" + next(l.slug for l in data["lessons"] if l.id == lid)), lid)
                          for lid in fl.get("lessons", []) if re.fullmatch(r"L\d{3}", lid) and any(l.id == lid for l in data["lessons"]))
        content = ('<header class="ac-lesson-head"><p class="ac-kicker">Project %s</p><h1>%s</h1>%s<p class="ac-status">%s</p></header>'
                   '<div class="ac-body">%s<h2 id="source-files">Source files</h2>%s'
                   '<p><a class="ac-btn" href="%s" download>Download the project (ZIP)</a></p>%s</div>%s' % (
                       pr.id, esc(pr.title), meta, esc(page_note()), text, "".join(srcs), p.asset(frm, "downloads/projects/%s.zip" % pr.slug),
                       ('<p class="ac-related">Taught in lessons: %s</p>' % links) if links else "",
                       '<nav class="ac-pager"><a class="ac-pg" href="%s">All projects</a></nav>' % p.page(frm, "projects")))
        ids.append((2, "source-files", "Source files"))
        pages.append((frm, shell.render(frm, "%s %s" % (pr.id, pr.title), fl.get("summary", ""),
                                        layout(data, shell, frm, None, content, toc_html(ids), [("Projects", "projects"), (pr.title, frm)]),
                                        crumbs=[("Projects", "projects"), (pr.title, frm)])))
    return pages


def templates_page(data, shell):
    frm = "templates"
    p = shell.paths
    items = []
    for t in data["templates"]:
        raw = (ACA / "templates" / t["file"]).read_text(encoding="utf-8")
        items.append('<section class="ac-box" id="%s"><h2>%s</h2><p>%s</p><p><a class="ac-btn" href="%s" download>Download %s</a></p>'
                     '<details class="ac-details"><summary>View the source</summary>%s</details></section>' % (
                         t["id"], esc(t["title"]), esc(t["summary"]), p.asset(frm, "downloads/templates/" + t["file"]), esc(t["file"]),
                         mdlite.render_code(mdlite.Code("csharp", "file=" + t["file"], raw))))
    body = ('<header class="ac-lesson-head"><h1>Starter templates</h1><p class="ac-lead">Educational starting points with meaningful comments and clearly marked customization points. '
            'Replace every <code>CUSTOMIZE</code> marker before using a template.</p><p class="ac-status">%s</p>'
            '<p><a class="ac-btn" href="%s" download>Download all templates (ZIP)</a> <a class="ac-btn" href="%s">Template generator</a></p></header>%s' % (
                esc(page_note()), p.asset(frm, "downloads/bundles/templates.zip"), p.page(frm, "generator"), "".join(items)))
    return frm, shell.render(frm, "Starter templates", "Downloadable educational starter templates for Rust server plugins: commands, permissions, configuration, data, localization, timers and CUI.",
                             layout(data, shell, frm, None, body, "", [("Templates", "templates")]), crumbs=[("Templates", "templates")])


def reference_pages(data, shell):
    pages, p = [], shell.paths
    cards = []
    entries = [{"key": "hooks", "title": "Hook reference", "summary": "Searchable list of common hooks with signatures, return semantics and performance notes."},
               {"key": "glossary", "title": "Glossary", "summary": "Plain-English definitions of the terms used in the course."},
               {"key": "source-register", "title": "Research source register", "summary": "Every primary source behind the course, with access dates and confidence."}]
    entries += [r for r in data["refs"] if r["key"] not in ("hooks", "glossary", "source-register")]
    for e in entries:
        cards.append('<li><a href="%s">%s</a> <span>%s</span></li>' % (p.page("reference", "reference/" + e["key"]), esc(e["title"]), esc(e["summary"])))
    body = '<header class="ac-lesson-head"><h1>Reference library</h1><p class="ac-lead">Look things up quickly. Each page states which framework it applies to.</p></header><ul class="ac-reflist">%s</ul>' % "".join(cards)
    pages.append(("reference", shell.render("reference", "Reference library", "Searchable Rust plugin reference: hooks, lifecycle, C# cheat sheet, commands, permissions, configuration, CUI, errors and glossary.",
                                            layout(data, shell, "reference", None, body, "", [("Reference", "reference")]), crumbs=[("Reference", "reference")])))
    for e in entries:
        frm = "reference/" + e["key"]
        resolve = make_resolver(data, p, frm)
        mdlite._CHECK_ID[0] = 0
        ids = []
        if e["key"] == "hooks":
            md, content = None, hooks_html(data, shell, frm)
        elif e["key"] == "glossary":
            md, content = None, glossary_html(data, resolve)
        elif e["key"] == "source-register":
            md, content = None, mdlite.render((ACA / "registers" / "source-register.md").read_text(encoding="utf-8"), resolve, ids=ids) if (ACA / "registers" / "source-register.md").exists() else ""
        else:
            content = mdlite.render(e["body"], resolve, ids=ids)
        page = layout(data, shell, frm, None, '<header class="ac-lesson-head"><h1>%s</h1><p class="ac-lead">%s</p></header><div class="ac-body">%s</div>' % (
            esc(e["title"]), esc(e["summary"]), content), toc_html(ids), [("Reference", "reference"), (e["title"], frm)])
        pages.append((frm, shell.render(frm, e["title"], e["summary"] or e["title"], page, crumbs=[("Reference", "reference"), (e["title"], frm)])))
    return pages


def hooks_html(data, shell, frm):
    out = ['<div class="ac-hook-tools"><label for="hook-filter">Filter hooks</label><input type="search" id="hook-filter" placeholder="Name, category or word" hidden>'
           '<label>Framework <select id="hook-fw" hidden><option value="">All</option><option value="oxide">Oxide</option><option value="carbon">Carbon</option></select></label>'
           '<p role="status" id="hook-count"></p></div>']
    cats = {}
    for h in data["hooks"]:
        cats.setdefault(h.get("category", "Other"), []).append(h)
    for cat in sorted(cats):
        out.append("<h2 id=\"%s\">%s</h2>" % (mdlite.slugify(cat), esc(cat)))
        for h in sorted(cats[cat], key=lambda x: x["name"]):
            fw = " ".join(h.get("frameworks", []))
            conf = h.get("confidence", "unverified")
            out.append('<section class="ac-hook" data-fw="%s" data-text="%s"><h3 id="hook-%s">%s</h3>'
                       '<pre class="ac-sig" tabindex="0"><code>%s</code></pre><dl><dt>Returns</dt><dd>%s</dd><dt>When it runs</dt><dd>%s</dd>'
                       '<dt>Frameworks</dt><dd>%s</dd><dt>Performance</dt><dd>%s</dd><dt>Source</dt><dd><a href="%s" rel="noopener noreferrer" target="_blank">%s</a> · %s</dd></dl></section>' % (
                           esc(fw), esc((h["name"] + " " + cat + " " + h.get("summary", "")).lower()), mdlite.slugify(h["name"]), esc(h["name"]),
                           mdlite.highlight(h["signature"], "csharp"), inline(h.get("returns", ""), None), inline(h.get("summary", ""), None),
                           esc(", ".join(h.get("frameworks", []))), inline(h.get("performance", "No special note."), None),
                           esc(h.get("source", "#")), esc(h.get("source", "")[:60]), esc(conf)))
    return "".join(out)


def glossary_html(data, resolve=None):
    items = sorted(data["glossary"], key=lambda g: g["term"].lower())
    return '<dl class="ac-glossary">%s</dl>' % "".join('<dt id="%s">%s</dt><dd>%s</dd>' % (mdlite.slugify(g["term"]), esc(g["term"]), inline(g["definition"], resolve)) for g in items)


def generator_page(data, shell):
    frm = "generator"
    src = (ACA / "assets" / "generator-page.html").read_text(encoding="utf-8")
    a = shell.paths.asset
    src = (src.replace("{{STATUS}}", esc(page_note())).replace("{{TEMPLATES_URL}}", shell.paths.page(frm, "templates"))
           .replace("{{HOME_URL}}", shell.paths.page(frm, "")))
    src += '\n<script src="%s"></script>' % shell.paths.asset(frm, "assets/academy-generator.js")
    return frm, shell.render(frm, "Plugin template generator", "A free browser-based generator that writes structured, commented C# starter source for Oxide and Carbon plugins. Nothing leaves your browser.",
                             layout(data, shell, frm, None, src, "", [("Generator", "generator")]), crumbs=[("Generator", "generator")])


def about_page(data, shell):
    frm = "about"
    resolve = make_resolver(data, shell.paths, frm)
    parts = []
    for name, title in [("about.md", None)]:
        pth = ACA / "registers" / name
        if pth.exists():
            parts.append(mdlite.render(pth.read_text(encoding="utf-8"), resolve))
    ids = []
    for name in ("licence-register.md", "acknowledgments.md", "attribution-register.md", "runtime-assumptions.md"):
        pth = ACA / "registers" / name
        if pth.exists():
            parts.append(mdlite.render(pth.read_text(encoding="utf-8"), resolve, ids=ids))
    parts = [x.replace("<h1", "<h2").replace("</h1>", "</h2>") for x in parts]  # the page has one h1
    body = '<header class="ac-lesson-head"><h1>About, licensing and sources</h1><p class="ac-unofficial">%s</p></header><div class="ac-body">%s</div>' % (esc(UNOFFICIAL), "".join(parts))
    return frm, shell.render(frm, "About the Academy, licensing and unverified assumptions", "Independence statement, licensing and attribution registers and the list of unverified runtime assumptions for the Plugin Development Academy.",
                             layout(data, shell, frm, None, body, toc_html(ids), [("About", "about")]), crumbs=[("About", "about")])


# ---------------------------------------------------------------- search index and downloads

def plain(md):
    md = re.sub(r"```.*?```", " ", md, flags=re.S)
    md = re.sub(r"[`*_>#|\[\]()]", " ", md)
    return re.sub(r"\s+", " ", md).strip()


def search_index(data, shell):
    items = []
    for l in data["lessons"]:
        items.append({"t": "lesson", "id": l.id, "title": l.title, "d": l.diff, "f": l.fw, "m": l.module["title"],
                      "u": "lessons/" + l.slug, "x": plain(" ".join([l.front.get("summary", "")] + l.front.get("keywords", []) + l.front.get("objectives", []) + [l.body]))[:1800]})
    for p in data["projects"]:
        items.append({"t": "project", "id": p.id, "title": p.title, "d": p.level, "f": "o", "m": "Projects", "u": "projects/" + p.slug,
                      "x": plain(p.front.get("summary", "") + " " + p.body)[:900]})
    for r in data["refs"]:
        items.append({"t": "reference", "id": r["key"], "title": r["title"], "d": "", "f": "", "m": "Reference", "u": "reference/" + r["key"], "x": plain(r["body"])[:900]})
    for h in data["hooks"]:
        items.append({"t": "hook", "id": h["name"], "title": h["name"], "d": "", "f": "", "m": "Hooks", "u": "reference/hooks#hook-" + mdlite.slugify(h["name"]),
                      "x": plain(h.get("summary", "") + " " + h["signature"])[:300]})
    return "window.ACADEMY_INDEX=%s;\nwindow.ACADEMY_BASE=%s;\n" % (json.dumps(items, ensure_ascii=False, separators=(",", ":")), json.dumps(""))


def extract_downloads(data, out, keep_readmes=True):
    """Write lesson example files, project files, template files and ZIP bundles under ``out/downloads``."""
    dl = out / "downloads"
    if dl.exists():
        shutil.rmtree(dl)
    dl.mkdir(parents=True, exist_ok=True)
    lic_path = dl / "LICENSING.txt"
    lic_path.write_text(licensing_text(), encoding="utf-8", newline="\n")
    for l in data["lessons"]:
        for b in mdlite.parse(l.body):
            if b[0] == "code" and b[1].filename:
                d = dl / "lessons" / l.id
                d.mkdir(parents=True, exist_ok=True)
                body = b[1].text + "\n"
                shutil.copyfile(lic_path, d / "LICENSING.txt")
                (d / b[1].filename).write_text(with_notice(body) if b[1].filename.endswith(".cs") else body, encoding="utf-8", newline="\n")
    for p in data["projects"]:
        d = dl / "projects" / p.slug
        d.mkdir(parents=True, exist_ok=True)
        for f in p.files:
            copy_lf(f, d / f.name)
        shutil.copyfile(lic_path, d / "LICENSING.txt")
        (d / "README.md").write_bytes(download_bytes(p.dir / "README.md")) if (p.dir and keep_readmes) else None
        write_zip(dl / "projects" / ("%s.zip" % p.slug), [(("%s/%s" % (p.slug, f.name)), f) for f in ([p.dir / "README.md"] if p.dir else []) + p.files]
                  + [("%s/LICENSING.txt" % p.slug, lic_path)])
    td = dl / "templates"
    td.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(lic_path, td / "LICENSING.txt")
    tfiles = [("templates/LICENSING.txt", lic_path)]
    for t in data["templates"]:
        src = ACA / "templates" / t["file"]
        copy_lf(src, td / t["file"])
        tfiles.append(("templates/" + t["file"], src))
    write_zip(dl / "bundles" / "templates.zip", tfiles)
    for name, levels in (("all", "bia"), ("beginner", "b"), ("intermediate", "i"), ("advanced", "a")):
        entries = [("LICENSING.txt", lic_path)]
        for p in data["projects"]:
            if p.level in levels and p.dir:
                for f in [p.dir / "README.md"] + p.files:
                    entries.append(("%s/%s" % (p.slug, f.name), f))
        write_zip(dl / "bundles" / ("%s-projects.zip" % name), entries)


def apply_site_link_policy(out, shell_path):
    """Apply the website's own anchor policy (external links open safely) to every generated page."""
    root = Path(shell_path).resolve().parents[3]
    sys.path.insert(0, str(root / "site-source" / "scripts"))
    from link_policy import normalize
    for f in Path(out).rglob("*.html"):
        text = f.read_text(encoding="utf-8")
        fixed = normalize(text)
        if fixed != text:
            f.write_text(fixed, encoding="utf-8", newline="\n")


TEXT_SUFFIXES = {".cs", ".json", ".md", ".css", ".js", ".html", ".txt", ".xml", ".svg"}


def lf_bytes(path):
    """File bytes with Windows line endings turned into LF for text files, so output is identical on every OS."""
    path = Path(path)
    raw = path.read_bytes()
    return raw.replace(b"\r\n", b"\n") if path.suffix.lower() in TEXT_SUFFIXES else raw


def copy_lf(src, dst):
    Path(dst).write_bytes(lf_bytes(src))


_INTERNAL_LINK = re.compile(r"\[([^\]]+)\]\((?:lesson|project|ref|template|page|generator):([^)#]*)(?:#[^)]*)?\)")


def download_bytes(src):
    """Bytes of a file for download; internal course links in READMEs become plain text."""
    src = Path(src)
    raw = lf_bytes(src)
    if src.name == "README.md":
        text = raw.decode("utf-8")
        text = _INTERNAL_LINK.sub(lambda m: "%s (%s)" % (m.group(1), m.group(2) or "Academy"), text)
        return text.encode("utf-8")
    return raw


def write_zip(path, entries):
    path.parent.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as z:
        for arc, src in sorted(entries, key=lambda e: e[0]):
            info = zipfile.ZipInfo(arc, FIXED_ZIP_TIME)
            # Match the committed Windows downloads on every build host.
            info.create_system = 0
            info.compress_type = zipfile.ZIP_DEFLATED
            info.external_attr = 0o644 << 16
            z.writestr(info, download_bytes(src))


# ---------------------------------------------------------------- editions

def build_html_edition(data, mode, out, shell_path=None):
    shell = Shell(mode, shell_path)
    out = Path(out)
    if out.exists():
        shutil.rmtree(out)
    pages = [landing_page(data, shell), paths_page(data, shell), templates_page(data, shell), generator_page(data, shell), about_page(data, shell)]
    pages += [lesson_page(data, shell, l) for l in data["lessons"]]
    pages += project_pages(data, shell)
    pages += reference_pages(data, shell)
    for frm, text in pages:
        text = text.replace("{VERSION}", data["version"])
        d = out / frm
        d.mkdir(parents=True, exist_ok=True)
        (d / "index.html").write_text(text, encoding="utf-8", newline="\n")
    assets = out / "assets"
    assets.mkdir(parents=True, exist_ok=True)
    for f in ("academy.css", "academy.js", "academy-generator.js", "theme-%s.css" % ("site" if mode == "site" else "offline")):
        src = ACA / "assets" / f
        if src.exists():
            copy_lf(src, assets / f)
    (assets / "search-index.js").write_text(search_index(data, shell), encoding="utf-8", newline="\n")
    extract_downloads(data, out, keep_readmes=(mode != "site"))
    if mode == "site":
        apply_site_link_policy(out, shell_path)
        return [p[0] for p in pages]
    if out.name == "Plugin_Academy":  # keep line endings fixed for the committed offline edition
        shutil.copyfile(ACA / ".gitattributes", out / ".gitattributes")
    (out / "CONTENT-VERSION.txt").write_text("Plugin Development Academy content version %s\n%s\n" % (data["version"], page_note()), encoding="utf-8", newline="\n")
    return [p[0] for p in pages]


# -- Wiki

def wiki_name(kind, ident, title):
    return "Academy-%s-%s" % (ident, re.sub(r"[^A-Za-z0-9]+", "-", title).strip("-"))


def wiki_links(data):
    m = {}
    for l in data["lessons"]:
        m["lesson:" + l.id] = wiki_name("l", l.id, l.title)
    for p in data["projects"]:
        m["project:" + p.id] = wiki_name("p", p.id, p.title)
    for r in data["refs"]:
        m["ref:" + r["key"]] = "Academy-Reference-" + re.sub(r"[^A-Za-z0-9]+", "-", r["title"]).strip("-")
    m["ref:hooks"] = "Academy-Reference-Hooks"
    m["ref:glossary"] = "Academy-Glossary"
    m["ref:source-register"] = "Academy-Reference-Source-Register"
    for t in data["templates"]:
        m["template:" + t["id"]] = "Academy-Templates"
    m["generator:"] = "Academy-Template-Generator"
    m["page:learning-paths"] = "Academy-Learning-Paths"
    m["page:projects"] = "Academy-Projects"
    m["page:templates"] = "Academy-Templates"
    m["page:reference"] = "Academy-Reference"
    m["page:about"] = "Academy-About"
    return m


def md_convert(text, links):
    """Rewrite one canonical lesson body into GitHub-flavoured Markdown."""
    def relink(m):
        label, url = m.group(1), m.group(2)
        frag = ""
        if "#" in url:
            url, frag = url.split("#", 1)
            frag = "#" + frag
        if url in links:
            return "[%s](%s%s)" % (label, links[url], frag)
        if re.match(r"(lesson|project|ref|template|generator|page):", url):
            raise BuildError("wiki: unresolvable link %s" % url)
        return m.group(0)
    out, lines, i = [], text.replace("\r\n", "\n").split("\n"), 0
    while i < len(lines):
        line = lines[i]
        fm = mdlite.FENCE.match(line)
        if fm:
            code = mdlite.Code(fm.group(1), fm.group(2), "")
            if code.filename:
                out += ["**%s** (complete file)" % code.filename, "", "```" + (fm.group(1) or "")]
            elif code.fragment:
                out += ["*Fragment, not a complete file:*", "", "```" + (fm.group(1) or "")]
            else:
                out.append("```" + (fm.group(1) or ""))
            i += 1
            while not lines[i].startswith("```"):
                out.append(lines[i])
                i += 1
            out.append("```")
            i += 1
            continue
        if line.startswith(":::details"):
            title = line[len(":::details"):].strip()
            body = []
            i += 1
            while lines[i].strip() != ":::":
                body.append(lines[i])
                i += 1
            i += 1
            out += ["<details>", "<summary>%s</summary>" % html.escape(title), "", md_convert("\n".join(body), links), "", "</details>", ""]
            continue
        if line.startswith(":::check"):
            body = []
            i += 1
            while lines[i].strip() != ":::":
                body.append(lines[i])
                i += 1
            i += 1
            q, options, why = mdlite.parse_check("\n".join(body))
            out += ["**Question:** " + q, ""] + ["- %s" % o[1] for o in options] + ["", "<details>", "<summary>Show the answer</summary>", "",
                    "**Answer:** %s" % next((o[1] for o in options if o[0]), ""), "", why, "", "</details>", ""]
            continue
        out.append(mdlite.LINK.sub(relink, line))
        i += 1
    return "\n".join(out)


def wiki_nav(data, links):
    return ("[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · "
            "[Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)")


def build_wiki(data, out):
    out = Path(out)
    if out.exists():
        shutil.rmtree(out)
    out.mkdir(parents=True)
    links = wiki_links(data)
    foot = "\n\n---\n\n*%s*\n\n*%s* Content version %s. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.\n" % (UNOFFICIAL, page_note(), data["version"])

    def write(name, text):
        (out / (name + ".md")).write_text(text, encoding="utf-8", newline="\n")
    nav = wiki_nav(data, links)
    for l in data["lessons"]:
        f = l.front
        pre = []
        for p in f.get("prerequisites", []):
            if re.fullmatch(r"L\d{3}", p):
                t = next(x for x in data["lessons"] if x.id == p)
                pre.append("- [%s %s](%s)" % (t.id, t.title, links["lesson:" + t.id]))
            else:
                pre.append("- " + mdlite_wiki_inline(p, links))
        head = ("%s\n\n# %s %s\n\n| | |\n| --- | --- |\n| Module | %d · %s |\n| Level | %s |\n| Time | About %d minutes |\n| Framework | %s |\n\n"
                "**What you will learn**\n\n%s\n\n**Before you start**\n\n%s\n\n" % (
                    nav, l.id, l.title, l.module["number"], l.module["title"], data["cur"]["difficulty"][l.diff], l.minutes,
                    data["cur"]["framework"][l.fw], "\n".join("- " + mdlite_wiki_inline(o, links) for o in f.get("objectives", [])), "\n".join(pre)))
        pager = "\n\n---\n\n%s | %s\n" % (
            ("← [%s %s](%s)" % (l.prev.id, l.prev.title, links["lesson:" + l.prev.id])) if l.prev else "",
            ("[%s %s](%s) →" % (l.next.id, l.next.title, links["lesson:" + l.next.id])) if l.next else "")
        write(links["lesson:" + l.id], head + md_convert(l.body, links) + pager + foot)
    # course index
    idx = ["%s\n\n# Course index\n" % nav]
    for m in data["modules"]:
        idx.append("\n## Module %d · %s\n\n%s\n" % (m["number"], m["title"], m["summary"]))
        idx.append("| Lesson | Level | Time | Framework |\n| --- | --- | --- | --- |")
        for l in m["lessons"]:
            idx.append("| [%s %s](%s) | %s | %d min | %s |" % (l.id, l.title, links["lesson:" + l.id], data["cur"]["difficulty"][l.diff], l.minutes, data["cur"]["framework"][l.fw]))
    write("Academy-Course-Index", "\n".join(idx) + foot)
    # paths
    pg = ["%s\n\n# Learning paths\n" % nav]
    for key, (title, text, mods) in PATHS.items():
        pg.append("\n## %s\n\n%s\n" % (title, text))
        for m in data["modules"]:
            if m["id"] in mods:
                pg.append("\n**Module %d · %s**\n" % (m["number"], m["title"]))
                pg += ["1. [%s %s](%s) (%d min)" % (l.id, l.title, links["lesson:" + l.id], l.minutes) for l in m["lessons"]]
        lvl = {"beginner": "b", "intermediate": "i", "advanced": "a"}[key]
        pg.append("\n**Projects for this path**\n")
        pg += ["- [%s %s](%s)" % (x.id, x.title, links["project:" + x.id]) for x in data["projects"] if x.level == lvl]
    write("Academy-Learning-Paths", "\n".join(pg) + foot)
    # projects
    pj = ["%s\n\n# Practical projects\n\nOriginal example plugins. Each page contains the complete source, so no download is needed.\n\n| ID | Project | Level | Summary |\n| --- | --- | --- | --- |" % nav]
    for p in data["projects"]:
        pj.append("| %s | [%s](%s) | %s | %s |" % (p.id, p.title, links["project:" + p.id], data["cur"]["difficulty"][p.level], p.front.get("summary", "")))
    write("Academy-Projects", "\n".join(pj) + foot)
    for p in data["projects"]:
        src = []
        for f in p.files:
            lang = {".cs": "csharp", ".json": "json"}.get(f.suffix, "")
            src.append("\n### %s\n\n```%s\n%s\n```\n" % (f.name, lang, f.read_text(encoding="utf-8").rstrip("\n")))
        write(links["project:" + p.id], "%s\n\n# %s %s\n\nLevel: %s · Framework: %s\n\n%s\n\n## Source files\n%s\nRepository folder: [academy/projects/%s](%sprojects/%s)\n%s" % (
            nav, p.id, p.title, data["cur"]["difficulty"][p.level], p.front.get("framework", ""), md_convert(p.body, links), "".join(src),
            p.dir.name if p.dir else "", REPO_BLOB, p.dir.name if p.dir else "", foot))
    # templates
    tp = ["%s\n\n# Starter templates\n\nUse the [template generator instructions](Academy-Template-Generator) or copy a template below. Replace every `CUSTOMIZE` marker.\n" % nav]
    for t in data["templates"]:
        tp.append("\n## %s\n\n%s\n\n```csharp\n%s\n```\n" % (t["title"], t["summary"], (ACA / "templates" / t["file"]).read_text(encoding="utf-8").rstrip("\n")))
    write("Academy-Templates", "\n".join(tp) + foot)
    write("Academy-Template-Generator", "%s\n\n# Template generator\n\nThe website and offline handbook include an interactive generator. A Wiki cannot run scripts, so use the static templates instead:\n\n"
          "1. Open [Starter templates](Academy-Templates).\n2. Copy the template that matches the features you need.\n3. Replace each `CUSTOMIZE` marker (plugin name, author, version, command names, permission names).\n"
          "4. Rename the class and the file to the same PascalCase name.\n\nOnline generator: https://wildcatstudio.us/rust-server-installer/plugin-development/generator/ (after the website edition is deployed).\n%s" % (nav, foot))
    # reference
    rf = ["%s\n\n# Reference library\n\n- [Hook reference](Academy-Reference-Hooks)\n- [Glossary](Academy-Glossary)\n- [Research source register](Academy-Reference-Source-Register)" % nav]
    for r in data["refs"]:
        if r["key"] in ("hooks", "glossary", "source-register"):
            continue
        rf.append("- [%s](%s)" % (r["title"], links["ref:" + r["key"]]))
        write(links["ref:" + r["key"]], "%s\n\n# %s\n\n%s%s" % (nav, r["title"], md_convert(r["body"], links), foot))
    write("Academy-Reference", "\n".join(rf) + foot)
    hk = ["%s\n\n# Hook reference\n\nSignatures and return semantics as documented by the sources named in each entry. Confidence is stated for each hook." % nav]
    cats = {}
    for h in data["hooks"]:
        cats.setdefault(h.get("category", "Other"), []).append(h)
    for cat in sorted(cats):
        hk.append("\n## %s\n" % cat)
        for h in sorted(cats[cat], key=lambda x: x["name"]):
            hk.append("### %s\n\n```csharp\n%s\n```\n\n- **Returns:** %s\n- **When it runs:** %s\n- **Frameworks:** %s\n- **Performance:** %s\n- **Source:** %s (%s)\n" % (
                h["name"], h["signature"], h.get("returns", ""), h.get("summary", ""), ", ".join(h.get("frameworks", [])), h.get("performance", "No special note."),
                h.get("source", ""), h.get("confidence", "unverified")))
    write("Academy-Reference-Hooks", "\n".join(hk) + foot)
    write("Academy-Glossary", "%s\n\n# Glossary\n\n%s%s" % (nav, "\n".join("**%s**\n: %s\n" % (g["term"], md_convert(g["definition"], links)) for g in sorted(data["glossary"], key=lambda g: g["term"].lower())), foot))
    sr = ACA / "registers" / "source-register.md"
    write("Academy-Reference-Source-Register", "%s\n\n%s%s" % (nav, md_convert(sr.read_text(encoding="utf-8"), links) if sr.exists() else "", foot))
    about = []
    for name in ("about.md", "licence-register.md", "acknowledgments.md", "attribution-register.md", "runtime-assumptions.md"):
        pth = ACA / "registers" / name
        if pth.exists():
            about.append(md_convert(pth.read_text(encoding="utf-8"), links))
    write("Academy-About", "%s\n\n%s%s" % (nav, "\n\n".join(about), foot))
    # landing
    modules = "\n".join("%d. **%s**: %s" % (m["number"], m["title"], m["summary"]) for m in data["modules"])
    write("Academy", "# WildCat Studio Rust Plugin Development Academy\n\n%s\n\nLearn to write Rust server plugins in C#, from your first line of code to publishing and maintaining a plugin. "
          "%d lessons, %d projects, templates and a reference library.\n\n> %s\n\n## Start here\n\n- New to programming: [Beginner path](Academy-Learning-Paths#beginner-path) then [lesson 1](%s)\n"
          "- Can write C#: [Intermediate path](Academy-Learning-Paths#intermediate-path)\n- Experienced: [Advanced path](Academy-Learning-Paths#advanced-path)\n- [Full course index](Academy-Course-Index)\n\n"
          "## Modules\n\n%s\n\n## Also in the Academy\n\n- [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Reference](Academy-Reference) · [Glossary](Academy-Glossary) · [About and licensing](Academy-About)\n"
          "- Website edition: https://wildcatstudio.us/rust-server-installer/plugin-development/ (after deployment)\n%s" % (nav, len(data["lessons"]), len(data["projects"]), STATUS, links["lesson:" + data["lessons"][0].id], modules, foot))
    block = ("<!-- ACADEMY:BEGIN -->\n### PLUGIN DEVELOPMENT ACADEMY\n- [Academy home](Academy)\n- [Course index](Academy-Course-Index)\n- [Learning paths](Academy-Learning-Paths)\n"
             "- [Projects](Academy-Projects)\n- [Templates](Academy-Templates)\n- [Reference](Academy-Reference)\n- [Glossary](Academy-Glossary)\n- [About and licensing](Academy-About)\n<!-- ACADEMY:END -->\n")
    (out / "_Sidebar.academy-block.md").write_text(block, encoding="utf-8", newline="\n")
    return links


def mdlite_wiki_inline(text, links):
    return mdlite.LINK.sub(lambda m: "[%s](%s)" % (m.group(1), links.get(m.group(2).split("#")[0], m.group(2)) + (("#" + m.group(2).split("#", 1)[1]) if "#" in m.group(2) else "")), text)


def merge_wiki(wiki_out, clone):
    """Copy generated pages into a clone of the Wiki repository and update the marked sidebar block."""
    clone = Path(clone)
    for f in Path(wiki_out).glob("*.md"):
        if f.name == "_Sidebar.academy-block.md":
            continue
        shutil.copyfile(f, clone / f.name)
    block = (Path(wiki_out) / "_Sidebar.academy-block.md").read_text(encoding="utf-8")
    side = clone / "_Sidebar.md"
    text = side.read_text(encoding="utf-8") if side.exists() else ""
    if "<!-- ACADEMY:BEGIN -->" in text:
        text = re.sub(r"<!-- ACADEMY:BEGIN -->.*?<!-- ACADEMY:END -->\n?", lambda m: block, text, flags=re.S)
    else:
        text = text.rstrip("\n") + "\n\n" + block
    side.write_text(text, encoding="utf-8", newline="\n")


# ---------------------------------------------------------------- source register

def compile_register(research=None):
    """Compile the register from a local research folder (default: academy/research, which is git-ignored)."""
    entries = []
    for f in sorted(Path(research or ACA / "research").glob("[A-Z]-*.md")):
        text = f.read_text(encoding="utf-8")
        for m in re.finditer(r"^### (R-[A-Z]-\d+)\s+(.*?)\n(.*?)(?=^### |^## |\Z)", text, re.S | re.M):
            body = m.group(3)
            def field(name):
                mm = re.search(r"^- %s:\s*(.*)$" % name, body, re.M)
                return mm.group(1).strip() if mm else ""
            entries.append({"id": m.group(1), "title": m.group(2).strip(), "source": field("Source"), "framework": field("Framework"),
                            "claim": field("Claim"), "sensitive": field("Version-sensitive"), "confidence": field("Confidence")})
    lines = ["## Research source register", "",
             "Compiled from `academy/research/` by `build.py register`. Every entry records what a source said on the stated access date. Access dates are in the Source column. "
             "Entries marked unverified or inferred must not be taught as fact without a callout.", "",
             "Total entries: %d." % len(entries), "", "| ID | Topic | Source (accessed) | Framework | Claim | Version-sensitive | Confidence |", "| --- | --- | --- | --- | --- | --- | --- |"]
    for e in entries:
        cell = lambda s: re.sub(r"https://github\.com/([A-Za-z]+/[A-Za-z.]+)/blob/main/(?:\.github/)?[a-z]+-instructions\.md", r"https://github.com/\1", s)
        cell0 = lambda s: re.sub(r"`?(?:\.github/)?[a-z]+-instructions\.md`?", "the repository's contributor instructions file", s).replace("|", "\\|").replace("\n", " ")
        cell1 = cell; cell = lambda s: cell0(cell1(s))
        lines.append("| %s | %s | %s | %s | %s | %s | %s |" % (e["id"], cell(e["title"]), cell(e["source"]), cell(e["framework"]), cell(e["claim"]), cell(e["sensitive"]), cell(e["confidence"])))
    (ACA / "registers" / "source-register.md").write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\n")
    return len(entries)


# ---------------------------------------------------------------- main

def cmd_check(data, strict=True):
    problems, warnings = lesson_checks(data)
    unknown, bad = link_report(data)
    for w in warnings:
        print("warning:", w)
    for o, u in bad:
        problems.append("%s: link to a domain absent from the source register: %s" % (o, u))
    if unknown:
        print("note: %d external links are not listed verbatim in the source register" % len(unknown))
        rep = ACA / "registers" / "unregistered-links.txt"
        rep.write_text("\n".join(sorted({"%s %s" % (o, u) for o, u in unknown})) + "\n", encoding="utf-8", newline="\n")
    for name in stamp_headers(check_only=True)[1]:
        problems.append("licence notice missing or out of date (run build.py headers): " + name)
    gen = (ACA / "assets" / "academy-generator.js").read_text(encoding="utf-8")
    if mit_applied() != ("SPDX-License-Identifier: MIT" in gen):
        problems.append("template generator header does not match academy/licence.json")
    if not (ACA / "licence.json").exists() or licence_cfg()["holder"] != "WildCat Studio":
        problems.append("licence.json must name WildCat Studio as the holder")
    for h in attribution_scan():
        problems.append("attribution: " + h)
    for p in problems:
        print("error:", p)
    print("%d lessons, %d projects, %d references, %d templates, %d hooks, %d glossary terms; %d problems" % (
        len(data["lessons"]), len(data["projects"]), len(data["refs"]), len(data["templates"]), len(data["hooks"]), len(data["glossary"]), len(problems)))
    return not problems


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("command", choices=["check", "register", "assumptions", "headers", "handbook", "wiki", "site", "all", "verify", "merge-wiki"])
    ap.add_argument("--shell", help="existing website page used for the site shell")
    ap.add_argument("--out", help="output directory for 'site'")
    ap.add_argument("--site-out", help="output directory for the site edition with 'all'")
    ap.add_argument("--clone", help="Wiki clone for merge-wiki")
    ap.add_argument("--research", help="directory holding local research files for 'register'")
    ap.add_argument("--lenient", action="store_true", help="build even when validation finds problems")
    ap.add_argument("--banned-terms", metavar="FILE",
                    help="file of extra terms, one per line, that public content must not contain "
                         "(default: the file named by ACADEMY_BANNED_TERMS, if any)")
    a = ap.parse_args()
    if a.banned_terms:
        if not Path(a.banned_terms).is_file():
            raise SystemExit("--banned-terms: no such file: %s" % a.banned_terms)
        global BANNED
        BANNED = _banned(a.banned_terms)
    if a.command == "headers":
        total, changed = stamp_headers()
        print("%d example files, %d updated" % (total, len(changed)))
        return 0
    if a.command == "assumptions":
        print("%d assumptions listed" % compile_assumptions())
        return 0
    if a.command == "register":
        folder = Path(a.research or ACA / "research")
        if not any(folder.glob("[A-Z]-*.md")):
            print("No research files in %s; the committed register was left unchanged." % folder)
            return 1
        print("%d register entries" % compile_register(a.research))
        return 0
    data = load()
    ok = cmd_check(data)
    if a.command == "check":
        return 0 if ok else 1
    if not ok and not a.lenient:
        print("Validation failed; use --lenient to build anyway.")
        return 1
    if a.command in ("handbook", "all"):
        build_html_edition(data, "offline", ROOT / "Plugin_Academy")
    if a.command in ("wiki", "all"):
        build_wiki(data, ACA / "wiki")
    if a.command in ("site", "all"):
        out = a.out or a.site_out
        if not (a.shell and out):
            raise SystemExit("site needs --shell and --out")
        build_html_edition(data, "site", out, a.shell)
    if a.command == "merge-wiki":
        merge_wiki(ACA / "wiki", a.clone)
    if a.command == "verify":
        return verify_committed(data)
    return 0


def tree_differences(fresh, committed):
    """Names that differ between two trees (compared as bytes, so line endings count)."""
    fresh, committed = Path(fresh), Path(committed)
    names = {str(f.relative_to(fresh)) for f in fresh.rglob("*") if f.is_file()}
    names |= {str(f.relative_to(committed)) for f in committed.rglob("*") if f.is_file()}
    out = []
    for n in sorted(names):
        a, b = fresh / n, committed / n
        if not (a.exists() and b.exists()) or lf_bytes(a) != lf_bytes(b):
            out.append(n)
    return out


def verify_committed(data):
    """Rebuild the offline and Wiki editions into a temporary folder and fail if the committed copies are stale."""
    import tempfile
    bad = []
    with tempfile.TemporaryDirectory() as tmp:
        build_html_edition(data, "offline", Path(tmp) / "Plugin_Academy")
        build_wiki(data, Path(tmp) / "wiki")
        for name, fresh, committed in (("Plugin_Academy", Path(tmp) / "Plugin_Academy", ROOT / "Plugin_Academy"), ("academy/wiki", Path(tmp) / "wiki", ACA / "wiki")):
            for n in tree_differences(fresh, committed):
                bad.append("%s/%s" % (name, n))
    for b in bad[:40]:
        print("stale:", b)
    print("%d stale or missing generated files" % len(bad))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
