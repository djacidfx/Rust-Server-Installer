## Copyright and licensing register

This register is information for readers. It is not legal advice.

| Material | Author | Status |
| --- | --- | --- |
| Lesson text, project READMEs, reference pages | WildCat Studio | Original. Part of the Rust Server Installer repository, so it is distributed under the repository's GNU GPL version 3 licence (GPL-3.0-only). No change has been made. |
| Example plugins, templates and the generator's output template | WildCat Studio | Original. Licensed under the MIT licence, copyright WildCat Studio, except the Carbon-native examples (see below). |
| Build tool, CSS, JavaScript, syntax highlighter | WildCat Studio | Original code. No third-party libraries, fonts, icons or images are bundled. |
| Website pages | WildCat Studio | Use the website's own existing theme, header and footer. |
| Facepunch assemblies, game binaries and assets | Facepunch Studios | **Not included and never redistributed.** Lessons tell readers to reference the DLLs from their own server installation only. |
| Oxide libraries | Oxide Team and contributors | Not included. Oxide.Rust, Oxide.Core and Oxide.CSharp are reported MIT; Oxide.Compiler is MPL-2.0. Only names, behaviour and short identifiers are described, with links. |
| Carbon | Carbon Community | Not included. The Carbon code is GPL-3.0; its documentation repository is MIT. The Academy paraphrases and links; it copies no documentation text. |
| Third-party plugins (Economics, ServerRewards, ImageLibrary, Friends, Clans) | Their authors | No source reproduced. Lessons use invented sample plugins instead and mention these only as existing plugins where their uMod pages confirm that. |
| Screenshots, fonts, illustrations | None | None are used. |
| Microsoft, Discord, Unity, Git and other documentation | Their owners | Linked only; no text reproduced beyond short identifiers. |

### Licensing boundaries

Copyright in all original Academy material is held by WildCat Studio. The installer's licence does not change.

| Area | Paths | Licence |
| --- | --- | --- |
| The Rust Server Installer and every file outside the Academy example code | Installer scripts, `docs/`, `tests/`, `tools/`, the handbook, README | GPL-3.0-only, unmodified `LICENSE` |
| Academy example plugins | `academy/projects/*/*.cs` and the example `.json` files beside them, and the same files in project ZIPs and bundles | **MIT**, copyright WildCat Studio |
| Starter templates | `academy/templates/*.cs`, `templates.zip` | **MIT**, copyright WildCat Studio |
| Lesson example code | The complete `file=` examples in lessons and the `downloads/lessons/` files made from them | **MIT**, copyright WildCat Studio, except the two Carbon-native examples below |
| Template generator output | The C# text the generator produces for Oxide | **MIT**, copyright WildCat Studio |
| Carbon-native examples | Lesson files `CarbonGreeter.cs` (L004) and `CarbonDemo.cs` (L088), and the generator's Carbon output | **GPL-3.0-only** until the Carbon question below is answered |
| Academy prose | Lessons, project READMEs, reference pages, glossary, registers | GPL-3.0-only (unchanged) |
| Academy software | `academy/build/`, `academy/assets/` (the generator program, page scripts, styles) | GPL-3.0-only (unchanged) |
| Generated editions | `Plugin_Academy/`, `academy/wiki/`, the website edition | Each file follows the row of the source it was made from |
| Third-party material | None bundled | Not applicable |

How it is marked. Every example `.cs` file starts with a managed notice block that names the copyright holder and carries `SPDX-License-Identifier: MIT` (or the GPL-3.0-only line for Carbon-native files). `academy/licence.json` controls the block, `build.py headers` writes it and `build.py check` fails if a file is out of date. Every download folder, every ZIP and every bundle contains `LICENSING.txt` with these boundaries and the full MIT text. Every page of every edition carries a short licensing note, and this register is part of the About page of each edition. Text of the licence: `LICENSING.txt`, generated from the build tool.

### Approval and verification

WildCat Studio adopted the separate MIT licence for the examples, lesson example code, downloadable C# files and starter templates on 2026-12-15, subject to the safeguards below. The copyright holder named in every notice is WildCat Studio.

| Safeguard | Result |
| --- | --- |
| Ownership | All Academy commits carry the single WildCat Studio identity; the repository records no outside contributor to `academy/`. No copyright notice other than WildCat Studio's appears in any example or template. |
| Provenance | The examples are written from scratch against public behaviour described in the source register. No Facepunch assembly, Oxide or Carbon source, or third-party plugin source is included (see the attribution register). Only short identifiers (hook and attribute names) appear, which are facts about an interface. |
| Oxide | Oxide.Rust, Oxide.Core and Oxide.CSharp are reported as MIT, so permissive examples written against their public API raise no conflict. Oxide.Compiler is MPL-2.0 and is not included. |
| Carbon | Carbon's own code is GPL-3.0. Whether that licence reaches a plugin loaded by Carbon is unresolved and has not been reviewed by a lawyer. The examples include no Carbon source. To avoid overriding the open question, Carbon-native examples stay GPL-3.0-only. The Oxide-style examples are also loaded by Carbon; the registers state that this has not been confirmed to be free of licensing consequences. |
| Facepunch | Examples refer to game types by name only; no game assets or assemblies are shipped. The lessons tell readers to reference their own server's assemblies. |
| Reuse by readers | Anyone may copy, change and publish the MIT-licensed examples, keeping the copyright and licence notice. Lesson text may not be copied under MIT. |

### Carbon research (December 2026)

I read Carbon's published sources on 15 December 2026 (repository at commit `e54e3589183737ed8d4569444eb02f1ea7eac13c`) and the GNU General Public License FAQ. What I found:

- Carbon's core, SDK, common and Oxide-compatibility repositories are licensed GPL-3.0 with the standard text and no added exception. Its documentation repository is MIT. I found no plugin licensing exception and no maintainer statement about plugins.
- The GNU FAQ treats a plugin and its host as one combined program or as separate programs depending on how they communicate, and calls the boundary a legal question. A plugin that inherits a Carbon base class and runs in the same process is in the uncertain area. Source text alone is the weakest case for copyleft, and a compiled plugin shipped with Carbon is the strongest.
- Loading an Oxide-style MIT example through Carbon does not change that example's licence. What matters is the licence of any combination that is distributed.
- The two Carbon-native examples use only Carbon's public names and copy none of its source or documentation text, so no upstream attribution is owed.

Decision: the Carbon-native examples stay GPL-3.0-only, and the Oxide-style examples stay MIT. I will change this only after a written statement from Carbon's maintainers or a published exception. This is my reading of public sources, not legal advice, and it has not been reviewed by a lawyer.
