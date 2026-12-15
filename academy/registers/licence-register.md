## Copyright and licensing register

This register is information for readers and for the owner. It is not legal advice.

| Material | Author | Status |
| --- | --- | --- |
| Lesson text, project READMEs, reference pages | WildCat Studio | Original. Part of the Rust Server Installer repository, so it is distributed under the repository's existing GNU GPL version 3 licence. No change has been made. |
| Example plugins, templates and the generator's output template | WildCat Studio | Original. Same repository licence for now. See the proposal below. |
| Build tool, CSS, JavaScript, syntax highlighter | WildCat Studio | Original code. No third-party libraries, fonts, icons or images are bundled. |
| Website pages | WildCat Studio | Use the website's own existing theme, header and footer. |
| Facepunch assemblies, game binaries and assets | Facepunch Studios | **Not included and never redistributed.** Lessons tell readers to reference the DLLs from their own server installation only. |
| Oxide libraries | Oxide Team and contributors | Not included. Oxide.Rust, Oxide.Core and Oxide.CSharp are reported MIT; Oxide.Compiler is MPL-2.0. Only names, behaviour and short identifiers are described, with links. |
| Carbon | Carbon Community | Not included. The Carbon code is GPL-3.0; its documentation repository is MIT. The Academy paraphrases and links; it copies no documentation text. |
| Third-party plugins (Economics, ServerRewards, ImageLibrary, Friends, Clans) | Their authors | No source reproduced. Lessons use invented sample plugins instead and mention these only as existing plugins where their uMod pages confirm that. |
| Screenshots, fonts, illustrations | None | None are used. |
| Microsoft, Discord, Unity, Git and other documentation | Their owners | Linked only; no text reproduced beyond short identifiers. |

### Proposal awaiting owner approval (not applied)

The repository is GPL-3.0. People who copy example code into their own plugins would inherit GPL terms, and Carbon itself is GPL-3.0 whose effect on plugins loaded by it is unresolved in the research notes. Two options for the owner to consider:

1. **Keep GPL-3.0 for everything.** Simple and consistent with the repository. Plugin authors who want a permissive licence must write their own code.
2. **Add a separate licence for the educational code** (for example MIT or CC0 for files under `academy/projects`, `academy/templates` and code blocks in lessons) and CC BY 4.0 for the prose. This needs a licence notice in those folders and an owner decision, and needs the owner to be the sole copyright holder of the material. Nothing has been changed.

Until the owner decides, the Academy does not state any licence other than the repository's existing one.
