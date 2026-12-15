## Copyright and licensing register

This register is information for readers and for the owner. It is not legal advice.

| Material | Author | Status |
| --- | --- | --- |
| Lesson text, project READMEs, reference pages | WildCat Studio | Original. Part of the Rust Server Installer repository, so it is distributed under the repository's GNU GPL version 3 licence (GPL-3.0-only). No change has been made. |
| Example plugins, templates and the generator's output template | WildCat Studio | Original. GPL-3.0-only as part of the repository for now. A separate MIT licence is proposed below and is not in effect. |
| Build tool, CSS, JavaScript, syntax highlighter | WildCat Studio | Original code. No third-party libraries, fonts, icons or images are bundled. |
| Website pages | WildCat Studio | Use the website's own existing theme, header and footer. |
| Facepunch assemblies, game binaries and assets | Facepunch Studios | **Not included and never redistributed.** Lessons tell readers to reference the DLLs from their own server installation only. |
| Oxide libraries | Oxide Team and contributors | Not included. Oxide.Rust, Oxide.Core and Oxide.CSharp are reported MIT; Oxide.Compiler is MPL-2.0. Only names, behaviour and short identifiers are described, with links. |
| Carbon | Carbon Community | Not included. The Carbon code is GPL-3.0; its documentation repository is MIT. The Academy paraphrases and links; it copies no documentation text. |
| Third-party plugins (Economics, ServerRewards, ImageLibrary, Friends, Clans) | Their authors | No source reproduced. Lessons use invented sample plugins instead and mention these only as existing plugins where their uMod pages confirm that. |
| Screenshots, fonts, illustrations | None | None are used. |
| Microsoft, Discord, Unity, Git and other documentation | Their owners | Linked only; no text reproduced beyond short identifiers. |

### Licensing boundaries

Copyright in all original Academy material is held by WildCat Studio. Nothing here changes the licence of the installer.

| Area | Paths | Licence today | Proposed (not in effect) |
| --- | --- | --- | --- |
| The installer and everything else in the repository | Everything outside the two Academy locations below: installer scripts, `docs/`, `tests/`, `tools/`, the handbook, README | GPL-3.0-only, unmodified `LICENSE` | No change |
| Academy example plugins | `academy/projects/*/*.cs`, their `config.example.json` and `data.example.json`, the C# files in the downloadable project ZIPs and bundles | GPL-3.0-only (repository default) | MIT, copyright WildCat Studio |
| Starter templates | `academy/templates/*.cs`, `templates.zip`, and the C# text produced by the template generator | GPL-3.0-only (repository default) | MIT, copyright WildCat Studio |
| Lesson example code | The complete `file=` examples inside lessons and the `downloads/lessons/` files made from them | GPL-3.0-only (repository default) | MIT, copyright WildCat Studio |
| Academy prose | Lessons, project READMEs, reference pages, glossary, registers | GPL-3.0-only (repository default) | Owner to decide (see below) |
| Academy software | `academy/build/`, `academy/assets/` (generator script, CSS, JavaScript) | GPL-3.0-only | No change. The generator's output text is covered by the example row above, not the generator program |
| Generated editions | `Plugin_Academy/`, `academy/wiki/`, the website edition | Each file follows the row of the source it was made from | Same |
| Third-party material | None bundled | Not applicable | Not applicable |

Notice wording. Example files carry a managed notice block (see `academy/licence.json`). While the proposal is unapproved it names the repository licence and points here. When approved it becomes the single line `SPDX-License-Identifier: MIT`, with the MIT text in a licence file placed in each example folder.

### Proposal awaiting owner approval (not applied)

Plugin authors who copy example code into their own plugins would inherit GPL-3.0 terms from the repository licence. WildCat Studio, as copyright holder, may license its own original examples separately, so the proposal is:

1. Keep the installer, the Academy software and its text under GPL-3.0-only.
2. License only the educational plugin examples and starter templates (the rows marked MIT above) under the MIT licence with the notice "Copyright (c) 2026 WildCat Studio". The draft text is in `mit-licence-draft.md`.
3. Leave the prose licence as it is, or choose a documentation licence in a later decision.

Before applying, confirm:

- WildCat Studio is the sole copyright holder of every example and template (no contributor assignment is recorded in the repository).
- Nothing in the examples is derived from third-party code. None was copied, but the examples were written against the public behaviour of Oxide and Carbon.
- Carbon is GPL-3.0. Whether that reaches a plugin loaded by Carbon is unresolved. The examples contain no Carbon source, but a lawyer should say whether permissive terms for Carbon-native examples are safe.
- Whether the separate licence applies to files in the offline archive and the website downloads, which are built from the same sources.

Applying it takes one reviewed change: set `examples.applied` to `true` and `examples.approvedBy` to the approver in `academy/licence.json`, add the licence file to the example folders, then run the build. Until the owner decides, the Academy states no licence other than the repository's.

This is information for the owner, not legal advice, and no lawyer has reviewed it.
