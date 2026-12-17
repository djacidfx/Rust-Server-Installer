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
| `research/` | Not in this repository. The primary-source notes the register is compiled from are kept in a private workspace and passed to `register --research DIR`. |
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
python academy/build/build.py assumptions           # regenerates registers/runtime-assumptions.md
python academy/build/build.py register --research DIR   # regenerates the source register from private notes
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
- Every API name, hook signature and attribute must come from a cited source in the source register or the source register. When something cannot be verified, say so in a `**Unverified:**` callout and do not invent it.
- Never mix uMod and Oxide APIs without a framework-specific explanation. State the framework of every example.
- Explain why a naive version is unsafe before showing the improved one.
- Examples are original. Never copy a third-party plugin.
- Nothing is described as compiled, executed or runtime-qualified. Say "source-reviewed" at most.
- Never teach cheating, anti-cheat evasion, malware or unauthorised access.

## Keeping the three editions in step

1. Edit only the canonical source under `academy/`. Run `check`.
2. Run `assumptions` if any `Unverified` callout changed, and `register` if the research folder changed.
3. Regenerate: `handbook`, `wiki`, and `site` (the website checkout must sit beside this one; pass its handbook page as `--shell`).
4. Run `verify`. It rebuilds the offline and Wiki editions in a temporary folder and fails if the committed copies differ.
5. Commit the installer repository (`Plugin_Academy/`, `academy/wiki/`) and the website repository separately. The website's `release/PLUGIN-ACADEMY.md` lists its steps.
6. Merge into the Wiki only after a final check: `merge-wiki --clone <path to a Wiki clone>` replaces the `Academy-*` pages and the sidebar block and leaves every other Wiki page alone.
7. Raise `contentVersion` in `curriculum.json` and add a line to `registers/CHANGELOG.md` for any change a reader would notice.

When Rust, Oxide or Carbon change, re-read the sources behind the affected lessons, update the lesson, its `Unverified` callouts and the source register, and say what changed in the changelog.

## Public content rules

- Every example is described as source-reviewed only unless a maintainer has compiled and run it on a real server and recorded where in `registers/runtime-assumptions.md`.
- Public files carry WildCat Studio branding only. `check` scans lessons, projects, templates, reference pages, registers and assets for disallowed attribution text, using built-in generic patterns plus an optional local term list, one term per line, named with `--banned-terms FILE` or the `ACADEMY_BANNED_TERMS` environment variable, and fails the build on a match. Without a term list only the generic patterns apply.
- Working notes, research files and briefs stay in the private workspace, never in a commit, pull request, issue, Wiki page or archive.
- Facepunch assemblies, game assets and third-party plugin source are never added. Keep third-party notices that the licence register lists.

