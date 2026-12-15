# Academy authoring and maintenance guide

The Academy is written once, here, and generated into three editions. Never edit generated output.

| Edition | Generated into | Notes |
| --- | --- | --- |
| Offline handbook edition | `Plugin_Academy/` (repository root, shipped beside the handbook) | Relative links, no network, works from `file://` |
| GitHub Wiki edition | `academy/wiki/` (copied into the Wiki repository on approval) | GitHub Markdown, every page prefixed `Academy` |
| Website edition | the website repository, `public/rust-server-installer/plugin-development/` | Uses the website shell, root-relative links |

## Layout of the canonical source

| Path | Contents |
| --- | --- |
| `curriculum.json` | Modules, lesson order, ids, titles, difficulty, minutes, framework, project list. The only place order and metadata live. |
| `lessons/Lnnn-slug.md` | One lesson. |
| `projects/Pnn-ClassName/` | `README.md`, the plugin `.cs`, example configuration. |
| `templates/` | Starter templates (`*.cs`) and `templates.json`. |
| `reference/` | Reference pages (`*.md`), `hooks.json`, `glossary.json`. |
| `registers/` | Source register, attribution register, runtime assumptions, licence register. |
| `research/` | Primary-source notes the register is compiled from. |
| `assets/` | Shared CSS, JavaScript and the template generator. |
| `build/` | The generator. Python 3 standard library only. |

## Commands

```powershell
python academy/build/build.py check                 # validate everything, build nothing
python academy/build/build.py handbook              # writes Plugin_Academy/
python academy/build/build.py wiki                  # writes academy/wiki/
python academy/build/build.py site --shell PATH --out PATH   # website edition
python academy/build/build.py all --shell PATH --site-out PATH
python academy/build/build.py verify                # fails if committed output is stale
```

## Adding or changing a lesson

1. Add the lesson row to `curriculum.json`. Ids are permanent: never renumber, never reuse. Order is the order of rows in the module.
2. Create `lessons/Lnnn-<slug>.md` using the format below. The file name must start with the id.
3. Run `check`. It stops on a missing section, an unlabelled C# block, a broken internal link, an external link absent from the source register, or unbalanced braces in a complete C# example.
4. Regenerate the editions and commit the source and the generated output together.
5. Update the `contentVersion` in `curriculum.json` and `registers/CHANGELOG.md` when lesson content changes.

## Lesson format

```
---
id: L028
title: First chat command
summary: One plain sentence, 150 characters or fewer, used for search and the meta description.
objectives:
  - Register a chat command
prerequisites:
  - L026
  - Plain-text prerequisites are allowed too
keywords: [chat command, ChatCommand]
project: P01
---
```

The body uses these level-2 headings, exactly, in this order:
`In plain English`, `Compatibility and framework notes`, `Step by step`, `Complete example`, `How the code works`, `Expected behavior`, `Common mistakes`, `Troubleshooting`, `Security considerations`, `Performance considerations`, `Practice exercises`, `Exercise solutions`, `Knowledge check`, `Further reading`.

Title, difficulty, time, framework and previous/next navigation come from `curriculum.json`; do not repeat them.

### Markdown subset

Headings (`###` and `####` inside sections), paragraphs, bullet and numbered lists (one paragraph per item; indent nested bullets by two spaces; keep code blocks and paragraphs outside list items), tables, fenced code, block quotes, `**bold**`, `*italic*`, `` `code` ``, `<kbd>Ctrl+S</kbd>`. No raw HTML, images or footnotes.

Fenced C# blocks must say what they are:

- ```` ```csharp file=Name.cs ```` is a complete file a reader can save and use. It is also extracted as a download.
- ```` ```csharp fragment ```` is part of a file. A lesson that shows a fragment must also contain a complete `file=` example elsewhere.

Other languages: `json`, `bash`, `powershell`, `text`.

Callouts: a block quote that starts with `**Note:**`, `**Tip:**`, `**Warning:**`, `**Security:**`, `**Performance:**`, `**Compatibility:**` or `**Unverified:**`.

Containers:

```
:::details Solution 1
Text, lists and code blocks.
:::

:::check
Question text on one or more lines?
- [ ] A wrong answer
- [x] The right answer
Why: One or two sentences of explanation.
:::
```

Internal links: `[text](lesson:L028)`, `[text](project:P01)`, `[text](ref:hooks)`, `[text](template:basic-plugin)`, `[text](generator:)`, `[text](page:learning-paths)`. Any `lesson:`, `project:` or `ref:` target must exist.

External links must appear in `registers/source-register.md` (the checker compares URLs).

## Editorial rules

- Assume the reader has never programmed. Define a term in the sentence where it first appears.
- Teach with players, commands, items, inventories, permissions, health, resources and server settings.
- Every API name, hook signature and attribute must come from the research notes. When something cannot be verified, say so in a `**Unverified:**` callout and do not invent it.
- Never mix uMod and Oxide APIs without a framework-specific explanation. State the framework of every example.
- Explain why a naive version is unsafe before showing the improved one.
- Examples are original. Never copy a third-party plugin.
- Nothing is described as compiled, executed or runtime-qualified. Say "source-reviewed" at most.
- Never teach cheating, anti-cheat evasion, malware or unauthorised access.
