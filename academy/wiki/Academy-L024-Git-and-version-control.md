[Academy home](Academy) · [Course index](Academy-Course-Index) · [Learning paths](Academy-Learning-Paths) · [Projects](Academy-Projects) · [Templates](Academy-Templates) · [Generator](Academy-Template-Generator) · [Reference](Academy-Reference)

# L024 Git and version control

| | |
| --- | --- |
| Module | 3 · Development environment |
| Level | Beginner |
| Time | About 40 minutes |
| Framework | General |

**What you will learn**

- Explain what a repository, a commit and a branch are
- Create a repository and make commits with git init, status, add and commit
- Write a .gitignore that excludes DLLs, bin and obj and keeps secrets out
- Review what will be committed before every commit

**Before you start**

- [L020 Windows development setup](Academy-L020-Windows-development-setup)
- [L021 Ubuntu development setup](Academy-L021-Ubuntu-development-setup)


## In plain English

**Version control** is a system that remembers every version of your files. **Git** is the most widely used version-control tool. You decide when to save a named snapshot of your whole project, called a **commit**, and Git stores it with a message saying what changed and why. Later you can see what changed between two snapshots, bring back an old file, or find which change broke something.

The place where Git keeps a project's history is a **repository** (or "repo"): your project's folder plus a hidden folder named `.git` that holds the history. A **branch** is a separate line of work inside a repository. You can try an idea on a branch without disturbing the main line, and **merge** it back if it works. A **remote** is a copy of the repository on another computer, such as GitHub, used for backup and sharing.

Plugin authors need Git for plain reasons. Rust updates monthly and plugins break; with history you can see what you changed in March when a bug appears in June. Plugins are shared and reviewed; a repository with a changelog is how maintainers expect to see them. And your plugin folder will soon contain things that must **never** be shared: passwords, webhook addresses, the game's DLLs. Git has a file named `.gitignore` that tells it to leave such files alone, and learning it early prevents the most common and most serious mistake in this field.

## Compatibility and framework notes

This lesson is general. Git does not care whether the plugin targets Oxide or Carbon.

- **What Oxide recommends.** Oxide's best-practices page lists source control with Git, and a `.gitignore` containing `*.dll`, `*.pdb` and `obj/`. Its plugin guidelines ask for semantic versioning with the `[Info]` version updated for every change, and a `CHANGELOG.md`.
- **What Git itself teaches.** The Git book's "Recording Changes" chapter explains `git status`, `git add`, `git commit -m` and `.gitignore` patterns, including `build/`, `/TODO` and negation with `!`.
- **Templates.** Microsoft's `dotnet new gitignore` creates a ready-made `.gitignore` for .NET projects. The Academy's file below is shorter and says why each line exists.
- **Server folders.** The installer's plugin folders (`oxide/plugins`, `carbon/plugins`) are part of a running server, with data and configuration beside them. Do not turn the server folder into your repository. Keep your own workspace in a separate folder (lessons [Windows development setup](Academy-L020-Windows-development-setup) and [Ubuntu development setup](Academy-L021-Ubuntu-development-setup)) and copy files to the server (lesson [Plugin directories and deployment](Academy-L025-Plugin-directories-and-deployment)).

> **Unverified:** The Git pages for branching, `git init` and remotes were not read for this lesson. The commands for those, shown below, are standard Git commands. Run `git help <command>` on your own computer for the official text for your version.

> **Unverified:** Licence questions for any code you publish (which licence, what a platform requires) are covered later in lesson [Licensing and intellectual property](Academy-L097-Licensing-and-intellectual-property). Do not choose a licence from this lesson.

## Step by step

All commands are typed in a terminal in your workspace folder. They are identical in PowerShell and in bash, except where noted.

1. **Check Git works** and your name is set (lessons [Windows development setup](Academy-L020-Windows-development-setup) or [Ubuntu development setup](Academy-L021-Ubuntu-development-setup)):

   ```powershell
   git --version
   git config --global user.name
   ```

   ```bash
   git --version
   git config --global user.name
   ```

2. **Create the project folder and enter it.**

   ```powershell
   New-Item -ItemType Directory -Force -Path C:\Dev\RustPlugins\PluginWorkspace | Out-Null
   Set-Location C:\Dev\RustPlugins\PluginWorkspace
   ```

   ```bash
   mkdir -p ~/dev/rustplugins/PluginWorkspace
   cd ~/dev/rustplugins/PluginWorkspace
   ```

3. **Write the `.gitignore` before the first commit.** Create a file named exactly `.gitignore` with the content from the Complete example. Doing this first matters, because a file that Git already tracks is not ignored later.

4. **Start the repository.**

   ```bash
   git init -b main
   ```

   `git init` creates the hidden `.git` folder. The `-b main` option names the first branch `main`, which is the usual name (you may choose another). If your copy of Git is old and rejects `-b`, run `git init` alone and rename the branch after your first commit with `git branch -M main`.

5. **Add your files and look at the plan.** Put a plugin file (for example `plugins/EditorCheck.cs` from lesson [Code editor configuration](Academy-L022-Code-editor-configuration)) and a `README.md` in the folder. Then:

   ```bash
   git status
   ```

   `git status` lists files Git sees but is not tracking yet. Read the list. Every file you do not want in public history must be absent from it.

6. **Stage the files you mean to save.** **Staging** means choosing which changes go into the next commit.

   ```bash
   git add .gitignore README.md plugins/EditorCheck.cs
   ```

   Naming files is safer than `git add .`, which stages everything that is not ignored.

7. **Review what is staged.**

   ```bash
   git status
   git diff --staged
   ```

   `git diff --staged` prints every line you are about to commit. Search it for passwords, URLs with tokens, and Steam IDs that are not yours.

8. **Commit.**

   ```bash
   git commit -m "Add EditorCheck plugin and project notes"
   ```

   A good message says what changed in one line, in the present tense.

9. **Change something and commit again.** Edit the plugin's `[Info]` version and add a line to the changelog (below), then repeat `git status`, `git add`, `git diff --staged`, `git commit`. Small commits are easier to read and to undo.

10. **See the history.**

    ```bash
    git log --oneline
    ```

11. **Use a branch for a risky change.**

    ```bash
    git switch -c try-new-command
    ```

    Work and commit on the branch. To return to the main line, use `git switch main`. To bring the work in, use `git merge try-new-command`. Delete finished branches with `git branch -d try-new-command`.

12. **Optionally push to a private remote.** Create an empty **private** repository on a hosting site, then add it with `git remote add origin <address>` and `git push -u origin main`. Do this only after step 7 has become a habit.

## Complete example

This is a concept lesson with no C# code of its own, so the worked example is a repository plan with its `.gitignore`. Use it as the starting layout for every plugin project.

The layout:

```text
PluginWorkspace/
  .editorconfig
  .gitignore
  README.md
  CHANGELOG.md
  PluginWorkspace.csproj      (from lesson L023, contains no DLLs)
  plugins/
    EditorCheck.cs
  config-examples/
    EditorCheck.example.json  (placeholders only, never real values)
```

The `.gitignore`:

```text
# Build output
bin/
obj/
*.dll
*.pdb
*.exe

# Editor and operating system files
.vs/
.vscode/*
!.vscode/settings.json
*.user
*.suo
.idea/
.DS_Store
Thumbs.db

# Secrets and server data. Real values never go into Git.
*.secret
.env
secrets/
oxide/
carbon/
RustDedicated_Data/
logs/
*.log
```

A `CHANGELOG.md` in the format Oxide's guidelines and the Keep a Changelog site recommend:

```text
# Changelog

## [Unreleased]

## [1.0.1] - 2026-12-15
### Fixed
- The start-up message now names the plugin.

## [1.0.0] - 2026-12-14
### Added
- First version.
```

A `config-examples/EditorCheck.example.json` with a placeholder instead of a real secret:

```json
{
  "WebhookUrl": "https://example.invalid/put-your-webhook-here",
  "Enabled": true
}
```

## How the code works

- **Build output** lines ignore `bin/`, `obj/`, `*.dll`, `*.pdb` and `*.exe`. A trailing `/` means "a folder". `*` matches any characters. This follows the Oxide best-practices page, and it also guarantees that a game DLL you referenced by mistake cannot be committed (lesson [Assemblies and project references](Academy-L023-Assemblies-and-project-references)).
- **Editor and system files** keep personal settings out of the history. `.vscode/*` followed by `!.vscode/settings.json` ignores the folder's content except `settings.json`, using `!` to make an exception, as the Git book describes. Check that `settings.json` has no secrets before you rely on that.
- **Secrets and server data** are patterns for things that should never be shared: files named `*.secret` or `.env`, the server's `oxide` and `carbon` folders (they hold real player data and configuration), game folders and logs. These patterns are only a safety net. The real defence is not putting such files in your workspace.
- **The changelog** groups changes under headings (Added, Changed, Fixed, Security) and lists versions newest first with dates in `YYYY-MM-DD`. Keep an **Unreleased** section on top while you work.
- **The example config** shows the shape of a setting without the secret. The `example.invalid` address is a reserved name that never resolves, so a copy of the example cannot be mistaken for a real endpoint.

## Expected behavior

- After step 4 a hidden `.git` folder exists, and `git status` says you are on branch `main` with no commits yet.
- After step 5, ignored files (`bin`, `obj`, DLLs) do not appear in `git status`, but your plugin and notes do.
- After step 8, `git log --oneline` should list one commit with your message.
- If you create a file named `Oxide.Core.dll` in the folder, `git status` should not list it. That proves the ignore rule works.

## Common mistakes

- **Writing `.gitignore` after committing.** Files already tracked stay tracked. Remove them from tracking with `git rm --cached <file>` (the file stays on disk) and commit, but remember they are still in older commits.
- **A `.gitignore.txt` file.** The name must be exactly `.gitignore`. Windows hides known extensions by default.
- **`git add .` in the wrong folder.** If you run it in your user folder, you stage thousands of files. Check `pwd` or `Get-Location` first.
- **Using the server folder as the repository.** It contains the world, player data and logs.
- **Committing a configuration file** that holds a webhook, an API key or an administrator's Steam ID.
- **Huge commits with the message "stuff".** You cannot find or undo a change later.
- **Believing deleting a file removes it from history.** It does not; old commits keep the old content.
- **Forgetting the changelog and version bump** when behaviour changes.

## Troubleshooting

| Symptom | Likely cause and fix |
| --- | --- |
| `git: command not found` | Install Git and reopen the terminal (lessons L020 and L021). |
| `Author identity unknown` on commit | Set `user.name` and `user.email` with `git config --global`. |
| A DLL still appears in `git status` | It was tracked before the ignore rule. Run `git rm --cached path/to/file.dll`, commit, and keep the ignore rule. |
| `.gitignore` seems to be ignored | The file name is wrong, a pattern has a typo, or the file is already tracked. |
| "Dubious ownership" error | The folder belongs to another account. Do not use the server folder as your repository. |
| Line-ending warnings (`LF will be replaced by CRLF`) | Git's line-ending conversion is on. Keep `.editorconfig` consistent (lesson [Code editor configuration](Academy-L022-Code-editor-configuration)). |
| `fatal: not a git repository` | You are in the wrong folder or have not run `git init`. |

## Security considerations

**Naive version.** You keep your plugin, its real configuration file with the Discord webhook address and an admin's Steam ID, and a copy of the server's `Managed` DLLs in one folder. You run `git add .`, commit with "backup", and push to a public repository. When you notice, you delete the file and push again.

**Why that is unsafe.** A webhook address is a secret: anyone with it can post messages as your bot. A configuration with real values may hold passwords, keys or other credentials. Steam IDs are personal data about real people. DLLs are Facepunch's files. A public repository is copied by search engines and automatic scanners within minutes, and Git keeps old commits, so deleting a file in a later commit does not remove it from history. Rewriting history afterwards is hard and does not recall copies others already made.

**Safer version.**

- Keep real configuration outside the repository. Commit `*.example.json` files containing placeholders, and have the plugin generate its real file on first start (lessons in the configuration module).
- Make `.gitignore` the first file in every project, and use `git status` and `git diff --staged` before every commit.
- Name files when you `git add`, instead of adding everything.
- Use a **private** remote until you have read your whole history.
- If a secret is ever committed or pushed, treat it as leaked: cancel it with the service that issued it (create a new webhook, change the password) **first**, then clean the repository. Do not rely on deleting it.
- Never commit anything from the server's `oxide`, `carbon`, data or log folders: they may contain player identifiers, and the installer's own documentation warns that logs can hold player addresses.
- Add two-factor authentication to your hosting account.

## Performance considerations

Git is quick for source files and slow for large binary files. A repository that contains DLLs, world saves, logs or zip files grows with every change, because Git stores each version, and it slows `git status` and every clone. The `.gitignore` above keeps that out. Commit text, not output. Do not put the whole server folder in a repository: the `.git` folder would need to record thousands of changing world and log files. Keep the repository on a local disk, not inside a synchronising cloud folder, which fights Git for the same files.

## Practice exercises

1. Create `PluginWorkspace`, add the `.gitignore`, run `git init`, add the plugin and `README.md` and make the first commit.
2. Create a file called `Test.dll` and a folder `bin` with a file in it. Confirm `git status` does not list them.
3. Change the plugin's version in `[Info]`, update `CHANGELOG.md`, and commit with a message that says why.
4. Create a branch, change the plugin, commit, switch back to `main` and merge.
5. Pretend a webhook address was committed. Write the exact order of actions you would take and why the order matters.

## Exercise solutions

<details>
<summary>Solution 1</summary>

After `git init`, `git add .gitignore README.md plugins/EditorCheck.cs` and `git commit -m "First commit"`, `git log --oneline` should show one entry. Check `git status` first: it should say the working tree is clean afterwards.

</details>


<details>
<summary>Solution 2</summary>

`git status` should list neither. If it lists `Test.dll`, the pattern `*.dll` is misspelt or the file is already tracked. `git check-ignore -v Test.dll` is a standard command that prints which rule matched, if any.

</details>


<details>
<summary>Solution 3</summary>

Edit `[Info("EditorCheck", "YourName", "1.0.1")]`, add a `## [1.0.1] - <date>` section under **Fixed** or **Changed**, then `git add plugins/EditorCheck.cs CHANGELOG.md` and commit with a message such as "Bump to 1.0.1: name the plugin in the start message".

</details>


<details>
<summary>Solution 4</summary>

`git switch -c try-change`, edit and commit, `git switch main`, `git merge try-change`. If both branches changed the same lines, Git stops and marks the conflict in the file; edit the file to the text you want and commit.

</details>


<details>
<summary>Solution 5</summary>

First revoke or replace the webhook with the service that created it, so the leaked address is useless. Second, remove the value from the current file and commit. Third, if the repository was ever public, assume the old address was copied, and only then consider cleaning history. Revoking comes first because cleaning cannot recall copies.

</details>


## Knowledge check

**Question:** What does `git status` show?

- The plugin's version
- Which files are changed, staged or untracked
- The server's players

<details>
<summary>Show the answer</summary>

**Answer:** Which files are changed, staged or untracked

`git status` shows file state, as the Git book describes.

</details>


**Question:** Which lines belong in a plugin project's .gitignore according to Oxide's best-practices page?

- *.cs and *.json
- *.dll, *.pdb and obj/
- README.md

<details>
<summary>Show the answer</summary>

**Answer:** *.dll, *.pdb and obj/

Build output and DLLs are generated or belong to someone else and should not be committed.

</details>


**Question:** What should you do first if a secret was pushed to a public repository?

- Delete the file and push again
- Revoke or replace the secret with the service that issued it
- Rename the repository

<details>
<summary>Show the answer</summary>

**Answer:** Revoke or replace the secret with the service that issued it

History and copies keep the old value, so only revoking makes it useless.

</details>


**Question:** Why write .gitignore before the first commit?

- Files Git already tracks are not ignored by later rules
- Git refuses to start without one
- It speeds up the server

<details>
<summary>Show the answer</summary>

**Answer:** Files Git already tracks are not ignored by later rules

An ignore rule only affects untracked files.

</details>


## Further reading

- [Git book: recording changes to the repository](https://git-scm.com/book/en/v2/Git-Basics-Recording-Changes-to-the-Repository) for `git status`, `git add`, `git commit` and `.gitignore` patterns.
- [Oxide docs: best practices](https://docs.oxidemod.com/guides/developers/best-practices) for the source-control advice and the ignore entries.
- [Oxide docs: plugin guidelines](https://docs.oxidemod.com/guides/developers/plugin-guidelines) for semantic versioning and `CHANGELOG.md`.
- [Microsoft: dotnet new templates](https://learn.microsoft.com/en-us/dotnet/core/tools/dotnet-new-sdk-templates) for `dotnet new gitignore`.
- [Facepunch: modding guidelines](https://facepunch.com/legal/modding) for why you should not redistribute the game's files.


---

← [L023 Assemblies and project references](Academy-L023-Assemblies-and-project-references) | [L025 Plugin directories and deployment](Academy-L025-Plugin-directories-and-deployment) →


---

*WildCat Studio is an independent, unofficial educational resource. It is not made, endorsed or supported by Facepunch Studios, Oxide, uMod or Carbon. Rust is a trademark of Facepunch Studios.*

*Source-reviewed only. The examples in this course have not been compiled, executed or runtime-qualified against a live Rust server. Licensing: the example plugins, lesson example code and starter templates are MIT licensed, copyright WildCat Studio (Carbon-native examples stay GPL-3.0-only for now). The lesson text, the Academy software and everything else stay GPL-3.0-only. See About, licensing and sources.* Content version 0.1.0. Generated from the canonical Academy source; edit `academy/` in the repository, not this page.
