"""A small, strict Markdown subset renderer and syntax highlighter for the Academy.

Standard library only. The lesson format is deliberately limited so that the same source
renders identically in the handbook, the Wiki and the website. Supported blocks:
headings, paragraphs, bullet and numbered lists (one paragraph per item, optional nested
bullets), fenced code, tables, block quotes (callouts), horizontal rules, and the containers
``:::details Title`` and ``:::check``. Raw HTML is escaped except <kbd>.
"""
import html
import re

KBD = re.compile(r"<kbd>([^<]{1,40})</kbd>")


def esc(text):
    return html.escape(text, quote=True)


def slugify(text):
    text = re.sub(r"`", "", text.lower())
    text = re.sub(r"[^a-z0-9]+", "-", text).strip("-")
    return text or "section"


# ---------------------------------------------------------------- highlighting

KEYWORDS_CS = set("""abstract as base bool break byte case catch char checked class const continue decimal default delegate do
double else enum event explicit extern false finally fixed float for foreach goto if implicit in int interface internal is lock long
namespace new null object operator out override params private protected public readonly ref return sbyte sealed short sizeof
static string struct switch this throw true try typeof uint ulong unchecked unsafe ushort using var virtual void volatile while
get set value yield async await partial record init when where select from orderby group""".split())
CS_TOKEN = re.compile(r"""
  (?P<c>//[^\n]*|/\*.*?\*/)
 |(?P<s>\$@"(?:[^"]|"")*"|@\$"(?:[^"]|"")*"|@"(?:[^"]|"")*"|\$"(?:[^"\\\n]|\\.)*"|"(?:[^"\\\n]|\\.)*"|'(?:[^'\\\n]|\\.)+')
 |(?P<n>\b\d[\d_]*(?:\.\d+)?(?:[fFdDmMuUlL]{0,2})\b)
 |(?P<w>[A-Za-z_][A-Za-z_0-9]*)
""", re.X | re.S)
JSON_TOKEN = re.compile(r"""
  (?P<k>"(?:[^"\\\n]|\\.)*"(?=\s*:))
 |(?P<s>"(?:[^"\\\n]|\\.)*")
 |(?P<n>-?\b\d+(?:\.\d+)?(?:[eE][+-]?\d+)?\b)
 |(?P<w>\btrue\b|\bfalse\b|\bnull\b)
""", re.X)
SH_TOKEN = re.compile(r"""
  (?P<c>(?:^|(?<=\s))\#[^\n]*)
 |(?P<s>"(?:[^"\\\n]|\\.)*"|'[^'\n]*')
 |(?P<v>\$\{?[A-Za-z_][A-Za-z_0-9:]*\}?|\$\([^)\n]*\))
 |(?P<w>(?<![\w-])(?:sudo|apt|apt-get|dotnet|git|cd|mkdir|ls|cat|echo|curl|wget|if|then|fi|for|do|done|function|param|foreach|New-Item|Set-Location|Get-ChildItem|Copy-Item|Remove-Item|Write-Host|winget|chmod|tar|unzip|nano|pwsh|python3)(?![\w-]))
""", re.X | re.M)
CLASS = {"c": "t-c", "s": "t-s", "n": "t-n", "w": "t-k", "k": "t-p", "v": "t-v"}


def _wrap(regex, code, keywords=None):
    out, pos = [], 0
    for m in regex.finditer(code):
        kind = m.lastgroup
        text = m.group()
        if kind == "w" and keywords is not None and text not in keywords:
            # PascalCase names read as types and attributes in lesson code.
            if text[:1].isupper() and len(text) > 1:
                kind = "t"
            else:
                continue
        out.append(esc(code[pos:m.start()]))
        out.append('<span class="%s">%s</span>' % ({"t": "t-t"}.get(kind) or CLASS[kind], esc(text)))
        pos = m.end()
    out.append(esc(code[pos:]))
    return "".join(out)


def highlight(code, lang):
    lang = (lang or "").lower()
    if lang in ("csharp", "cs", "c#"):
        return _wrap(CS_TOKEN, code, KEYWORDS_CS)
    if lang == "json":
        return _wrap(JSON_TOKEN, code)
    if lang in ("bash", "sh", "shell", "powershell", "ps1", "pwsh"):
        return _wrap(SH_TOKEN, code)
    return esc(code)


# ---------------------------------------------------------------- inline

LINK = re.compile(r"\[([^\]\n]+)\]\(([^)\s]+)\)")


def inline(text, resolve=None):
    """Render inline Markdown. ``resolve(url)`` maps a link target to a final href."""
    holders = []

    def hold(html_text):
        holders.append(html_text)
        return "\x00%d\x00" % (len(holders) - 1)

    text = re.sub(r"`([^`\n]+)`", lambda m: hold("<code>%s</code>" % esc(m.group(1))), text)
    text = KBD.sub(lambda m: hold("<kbd>%s</kbd>" % esc(m.group(1))), text)
    text = esc(text)

    def link(m):
        label, url = m.group(1), html.unescape(m.group(2))
        href = resolve(url) if resolve else url
        if href is None:
            return label
        external = re.match(r"https?://", href) is not None
        extra = ' rel="noopener noreferrer" target="_blank"' if external else ""
        return hold('<a href="%s"%s>%s</a>' % (esc(href), extra, label))

    text = LINK.sub(link, text)
    text = re.sub(r"\*\*([^*\n]+)\*\*", r"<strong>\1</strong>", text)
    text = re.sub(r"(?<![\w*])\*([^*\n]+)\*(?![\w*])", r"<em>\1</em>", text)
    text = re.sub(r"(?<![\w])_([^_\n]+)_(?![\w])", r"<em>\1</em>", text)
    return re.sub(r"\x00(\d+)\x00", lambda m: holders[int(m.group(1))], text)


# ---------------------------------------------------------------- blocks

FENCE = re.compile(r"^```\s*([^\s`]*)\s*(.*)$")
INDENTED_FENCE = re.compile(r"^( +)```\s*([^\s`]*)\s*(.*)$")
ITEM = re.compile(r"^(\s*)([-*]|\d+\.)\s+(.*)$")
CALLOUT = re.compile(r"^\*\*(Note|Tip|Warning|Security|Fragment|Important|Performance|Compatibility|Unverified)[:.]?\*\*[:.]?\s*(.*)$")
ROW = re.compile(r"^\s*\|.*\|\s*$")


class Code:
    def __init__(self, lang, attrs, text):
        self.lang, self.text = lang, text
        self.attrs = {}
        self.flags = set()
        for part in re.findall(r"""[^\s=]+(?:=(?:"[^"]*"|\S+))?""", attrs):
            if "=" in part:
                k, v = part.split("=", 1)
                self.attrs[k] = v.strip('"')
            else:
                self.flags.add(part)

    @property
    def filename(self):
        return self.attrs.get("file")

    @property
    def fragment(self):
        return "fragment" in self.flags


def parse(text):
    """Parse the Markdown subset into a list of block tuples."""
    lines = text.replace("\r\n", "\n").split("\n")
    blocks, i = [], 0
    while i < len(lines):
        line = lines[i]
        if not line.strip():
            i += 1
            continue
        m = FENCE.match(line)
        if m:
            body, i = [], i + 1
            while i < len(lines) and not lines[i].startswith("```"):
                body.append(lines[i])
                i += 1
            i += 1
            blocks.append(("code", Code(m.group(1), m.group(2), "\n".join(body))))
            continue
        m = INDENTED_FENCE.match(line)
        if m:
            # A fenced block written inside a list item: indented fences, with the indent removed from the body.
            indent = len(m.group(1))
            body, i = [], i + 1
            while i < len(lines) and not lines[i].strip().startswith("```"):
                body.append(lines[i][indent:] if lines[i][:indent].strip() == "" else lines[i].lstrip())
                i += 1
            i += 1
            blocks.append(("code", Code(m.group(2), m.group(3), "\n".join(body))))
            continue
        if line.startswith(":::"):
            head = line[3:].strip()
            body, i = [], i + 1
            while i < len(lines) and lines[i].strip() != ":::":
                body.append(lines[i])
                i += 1
            i += 1
            kind, _, title = head.partition(" ")
            blocks.append((kind, title.strip(), "\n".join(body)))
            continue
        h = re.match(r"^(#{1,4})\s+(.*?)\s*#*$", line)
        if h:
            blocks.append(("h", len(h.group(1)), h.group(2)))
            i += 1
            continue
        if re.match(r"^(-{3,}|\*{3,})\s*$", line):
            blocks.append(("hr",))
            i += 1
            continue
        if line.startswith(">"):
            body = []
            while i < len(lines) and lines[i].startswith(">"):
                body.append(re.sub(r"^>\s?", "", lines[i]))
                i += 1
            blocks.append(("quote", "\n".join(body)))
            continue
        if ROW.match(line) and i + 1 < len(lines) and re.match(r"^\s*\|[\s:|-]+\|\s*$", lines[i + 1]):
            rows = []
            while i < len(lines) and ROW.match(lines[i]):
                rows.append([c.strip().replace("\\|", "|") for c in re.split(r"(?<!\\)\|", lines[i].strip().strip("|"))])
                i += 1
            blocks.append(("table", rows[0], rows[2:]))
            continue
        if ITEM.match(line):
            items = []
            while i < len(lines):
                m = ITEM.match(lines[i])
                if m:
                    items.append([len(m.group(1)), m.group(2), m.group(3)])
                    i += 1
                elif lines[i].startswith("  ") and lines[i].strip() and items and not FENCE.match(lines[i].strip()):
                    items[-1][2] += " " + lines[i].strip()
                    i += 1
                else:
                    break
            blocks.append(("list", items))
            continue
        para = [line.strip()]
        i += 1
        while (i < len(lines) and lines[i].strip() and not lines[i].startswith(("```", ":::", ">", "#"))
               and not ITEM.match(lines[i]) and not ROW.match(lines[i])):
            para.append(lines[i].strip())
            i += 1
        blocks.append(("p", " ".join(para)))
    return blocks


def _render_list(items, resolve):
    out, stack = [], []  # stack of (indent, tag)

    def close_to(indent):
        while stack and stack[-1][0] >= indent:
            out.append("</li></%s>" % stack.pop()[1])

    first = True
    for indent, marker, content in items:
        tag = "ol" if marker[0].isdigit() else "ul"
        if stack and indent > stack[-1][0]:
            out.append("<%s>" % tag)
            stack.append((indent, tag))
        else:
            if stack and indent < stack[-1][0]:
                close_to(indent + 1)
            if stack and indent == stack[-1][0]:
                out.append("</li>")
            if not stack:
                start = ""
                if tag == "ol" and marker != "1.":
                    start = ' start="%s"' % marker[:-1]
                out.append("<%s%s>" % (tag, start))
                stack.append((indent, tag))
        first = False
        out.append("<li>%s" % inline(content, resolve))
    while stack:
        out.append("</li></%s>" % stack.pop()[1])
    return "".join(out)


def render_code(code, label=None):
    attrs = ""
    if code.filename:
        caption = "%s · complete file" % esc(code.filename)
    elif code.fragment:
        caption = "Fragment · not a complete file"
    else:
        caption = (code.lang or "text").upper() if code.lang not in ("", "text") else "Text"
    if label:
        caption = esc(label)
    lang = code.lang or "text"
    return ('<figure class="ac-code" data-lang="%s"><figcaption>%s</figcaption><pre tabindex="0"><code class="language-%s">%s</code></pre></figure>'
            % (esc(lang), caption, esc(lang), highlight(code.text, lang)))


def render(text, resolve=None, h_offset=0, ids=None):
    """Render Markdown subset to an HTML fragment. ``ids`` collects (level, id, text) of headings."""
    out = []
    check_no = [0]
    for block in parse(text):
        kind = block[0]
        if kind == "h":
            level, title = block[1], block[2]
            ident = slugify(title)
            if ids is not None:
                ids.append((level, ident, re.sub(r"`", "", title)))
            lv = min(level + h_offset, 6)
            out.append('<h%d id="%s">%s<a class="ac-anchor" href="#%s" aria-label="Link to this section">#</a></h%d>'
                       % (lv, ident, inline(title, resolve), ident, lv))
        elif kind == "p":
            out.append("<p>%s</p>" % inline(block[1], resolve))
        elif kind == "hr":
            out.append("<hr>")
        elif kind == "code":
            out.append(render_code(block[1]))
        elif kind == "list":
            out.append(_render_list(block[1], resolve))
        elif kind == "table":
            head = "".join("<th scope=\"col\">%s</th>" % inline(c, resolve) for c in block[1])
            rows = "".join("<tr>%s</tr>" % "".join("<td>%s</td>" % inline(c, resolve) for c in r) for r in block[2])
            out.append('<div class="ac-scroll" tabindex="0" role="region" aria-label="Table"><table><thead><tr>%s</tr></thead><tbody>%s</tbody></table></div>' % (head, rows))
        elif kind == "quote":
            body = block[1]
            m = CALLOUT.match(body.split("\n")[0])
            cls, label = "ac-callout", ""
            if m:
                label = m.group(1)
                cls += " ac-" + label.lower()
                body = (m.group(2) + "\n" + "\n".join(body.split("\n")[1:])).strip()
                inner = render(body, resolve) if body else ""
                out.append('<aside class="%s" role="note"><p class="ac-callout-title">%s</p>%s</aside>' % (cls, label, inner))
            else:
                out.append('<blockquote>%s</blockquote>' % render(body, resolve))
        elif kind == "details":
            out.append('<details class="ac-details"><summary>%s</summary>%s</details>' % (inline(block[1], resolve), render(block[2], resolve)))
        elif kind == "check":
            check_no[0] += 1
            out.append(render_check(block[2], resolve))
        else:
            raise ValueError("unknown container :::%s" % kind)
    return "\n".join(out)


def parse_check(body):
    question, options, why, current = [], [], "", None
    for line in body.split("\n"):
        m = re.match(r"^- \[( |x)\]\s+(.*)$", line)
        if m:
            options.append((m.group(1) == "x", m.group(2)))
        elif line.startswith("Why:"):
            why = line[4:].strip()
        elif line.strip():
            if why:
                why += " " + line.strip()
            elif not options:
                question.append(line.strip())
    return " ".join(question), options, why


_CHECK_ID = [0]


def render_check(body, resolve):
    q, options, why = parse_check(body)
    _CHECK_ID[0] += 1
    name = "q%d" % _CHECK_ID[0]
    items = []
    for n, (ok, label) in enumerate(options):
        items.append('<li><label><input type="radio" name="%s" value="%d" data-correct="%s"> %s</label></li>'
                     % (name, n, "1" if ok else "0", inline(label, resolve)))
    return ('<form class="ac-check" data-check><fieldset><legend>%s</legend><ul>%s</ul>'
            '<button type="button" class="ac-btn ac-check-btn" hidden>Check answer</button>'
            '<p class="ac-check-result" role="status"></p>'
            '<details class="ac-details"><summary>Show the answer and explanation</summary><p>%s</p></details></fieldset></form>'
            % (inline(q, resolve), "".join(items), inline(why, resolve)))
