# Show as its own repository

## Problem

The show tool was part of jasonrr/forge. Forge does not need it, so the human moved it here. The first commit of this repository is a plain copy of the show files from forge commit d008be5c. Nothing here is packaged yet: no plugin manifest, no pi package, no install script, no CI, and the names and paths still say forge. The forge side of the split is designed in jasonrr/forge, `docs/decisions/2026-12-21-split-show.md`; forge removes its copy in its own pull request after this repository works.

Facts about the copy (verified in forge at d008be5c):

- In forge, `hooks/show.js` was not a hooks module on its own. `hooks/forge.js` imported `registerShow`, `showStart` and `showCompose` from it, and `hooks/claude-hooks.json` named `./forge.js` under `"modules"`, with `"hooks": "./hooks/claude-hooks.json"` in `.claude-plugin/plugin.json`. Claude Code loads one hooks module for each plugin. Codex refuses a hooks file that has a `modules` key; this repository has no Codex plugin.
- `hooks/show.js` runs `${$.plugin.root}/show/show.mjs`. `pi/extensions/show.ts` imports from `../../hooks/show.js` and runs `../../show/show.mjs`. `openmausbot/forge-show/page.mjs` imports `../../show/show.mjs`. The folder layout of the copy keeps these paths true.
- In forge, `hooks/session-start.sh` started `node show/show.mjs watch --ensure` (detached, all output closed) when `<data folder>/watch-on` exists. `scripts/install-herdr-mod.sh` linked the mod into Herdr and, with `--watch`, made `watch-on` and started the watcher. `scripts/install-openmausbot-skill.sh` linked `openmausbot/forge-show` into `~/.claude/skills`. Read those three files in a checkout of jasonrr/forge (`/Users/jasonrosoff/Code/forge`) as the pattern; do not change that checkout.
- `show/skill.test.mjs` and `show/show.test.mjs` read files that are not here (forge's `scripts/install-openmausbot-skill.sh`, `openmausbot/forge-muster`, `engine/skills/coordinate`, `docs/surfaces.md`, `package.json`). The parts that test forge's bot pack stay in forge; the parts that test show stay here and point at this repository's files.

## Chosen approach

The human approved these choices in the forge design.

- **Claude Code plugin `show`.** `.claude-plugin/plugin.json` and `.claude-plugin/marketplace.json` (marketplace `show`, plugin `show`, source GitHub `jasonrr/show`, no `ref`: installs follow `main`). A hooks file whose `modules` names `hooks/show.js`. `hooks/show.js` exports `register(on)`, which registers the tool, `session.start` and `prompt.compose` itself. Its `session.start` handler also starts the watcher when `watch-on` exists, as forge's `session-start.sh` did. The tool is then `mcp__show__show`.
- **pi and omp package.** `package.json` with `pi.extensions: ["pi/extensions/show.ts"]`, name `show`, licence MIT, no dependency.
- **Names without forge.** Tool `mcp__show__show`; prompt section `show:drawing`; Herdr mod `show` in `herdr/mods/show/`; data folder `~/.cache/show`; variables `SHOW_DIR`, `SHOW_PATH_FIRST`, `SHOW_READY_MS`, `SHOW_HIDE_MS`, `SHOW_RETRY_MS`, `SHOW_ACK_MS`; page folder `.show/<pane>/`; watcher `show-watch`; bot skill `show` in `openmausbot/show/`. No alias for an old name. After the change, the word forge appears only where a file tells where the tool came from or how to move from the old install.
- **`install.sh` at the root**, with a test, following forge's `scripts/install-herdr-mod.sh` and its test. With no option it: adds the plugin for each of `claude`, `omp` and `pi` that is on the PATH (`claude plugin marketplace add jasonrr/show` then `claude plugin install show@show`; the same two for `omp`; `pi install git:github.com/jasonrr/show`), and links `herdr/mods/show` into Herdr when the Herdr desktop app is installed. `--watch` makes `watch-on` and starts the watcher. `--openmausbot` links `openmausbot/show` into `~/.claude/skills/show`. Each run also migrates once: it removes the old `forge-show` mod link and the old `~/.claude/skills/forge-show` link when each is a link into a forge checkout, stops the old watcher terminal `forge-show-watch`, and moves `~/.cache/forge/show` to `~/.cache/show` when the new folder is absent. It never removes a real file or folder. Forge's installer will clone this repository to `~/.local/share/show` and run `bash install.sh`; the script must work from any checkout path and be safe to run again.
- **CI** (`.github/workflows/ci.yml`, Node 24): `node --test show/*.test.mjs`, `node --experimental-strip-types --no-warnings --test pi/extensions/*.test.mjs`, and the install script's test.
- **Documents.** A root `README.md` (what the tool does, one Mermaid diagram, blocks, requirements, install, the other-machine watcher, OpenMausBot, tests), made from `show/README.md`, which is then removed; `show/README.md`'s row for the `forge-open` mod goes (that mod stays in forge). A root `AGENTS.md` from `show/AGENTS.md`, with `CLAUDE.md` as the one line `@AGENTS.md`. Plain technical words: no marketing phrases, no metaphor. The README says that the picker types the pick with `hc send` and names the open issue.
- The split changes no behaviour of the tool.

## Cut and why

- Git history from forge: the human chose a fresh copy.
- A fix for the typed pick (`pick` in `show/show.mjs`, forge issue #839, to be transferred here): it needs its own design.
- A Codex plugin: show has no Codex tool.
- A `production` branch and a publish script: nothing needs a gated release.
- Aliases for the old tool name, variables and folders: one person uses the tool; `install.sh` migrates once.

## Open questions

- None that blocks the plan. Check with a live Claude Code session that this plugin's hooks module registers its tool while the forge plugin is also installed (documented plugin behaviour; not yet verified for this plugin).

## Deviations

- T1 commit 7cc5cf9 — deviation: none — not fixed: none
- T2 commit ed58d20 — deviation: none; the open question is answered: in a live `claude --plugin-dir` session beside the installed forge plugin, both `mcp__show__show` and `mcp__forge__show` were registered and the watcher started — not fixed: none
- T3 commits e501be9, 0e82bf0 — deviation: `install.sh` also links the new bot skill when it removed the old link, and turns the new watcher on when it stopped an old one that was on, so the move takes nothing away; omp is asked first whether it has the plugin, because its second install fails — not fixed: none
- T4 commit d5504e8 — deviation: the README names jasonrr/show#1, because forge issue #839 was transferred during the build — not fixed: none
- review commits eb94689, cebde69 — deviation: a failed move of the data folder leaves the watcher off until the next run; added a `.gitignore` — not fixed: https://github.com/jasonrr/show/issues/3
