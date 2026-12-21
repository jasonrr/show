# show: agent rules

The show tool, for Claude Code, omp and pi sessions in the Herdr desktop app. `README.md` says what it does and how to install it. `CLAUDE.md` only points here.

## Layout

- `show/show.mjs` is the CLI: `open`, `page`, `serve`, `log`, `pick`, `preview`, `hidden`, `watch`, `mirror`. `show/blocks.mjs` checks a view. `show/page.mjs` makes the themed page and is adapted from cockpit (`show/THIRD_PARTY_NOTICES.md`).
- `hooks/show.js` is the Claude Code hooks module. It registers `mcp__show__show`, adds the Drawing results prompt section and starts the watcher. It imports nothing. Outside the Herdr desktop app it only starts the watcher.
- `hooks/claude-hooks.json` names that module under `modules`. Claude Code loads one module for each plugin and one hook for each event without a matcher. Never name the file `hooks/hooks.json`: Codex reads that name too and refuses the `modules` key.
- `pi/extensions/show.ts` is the same tool for omp and plain pi. Both load `pi.extensions` from `package.json`; neither runs hooks modules. It imports the spec, the prompt section and the ask wording from `hooks/show.js`. It asks through omp's own approval or, in plain pi, a `tool_call` confirm that refuses with no UI. `package.json` lists the file, never the folder: omp would load the test as an extension.
- `herdr/mods/show` exports Herdr's theme and opens floating windows for the tool.
- `openmausbot/show` is the skill for an OpenMausBot bot. Its block shapes and drawing rule repeat those in `hooks/show.js`: change both.
- `install.sh` installs all of it. `main` is what people install: there is no release branch, and the manifests carry no version, so each commit on `main` is an update.

## Rules

- A view with a block that has a command asks the person before the command runs, on every surface.
- `page` calls nothing from Herdr.
- A page served on another machine opens on the machine running `show.mjs watch` (turned on by `install.sh --watch`; started again by a session start, a show call and an omp or pi load). The remote pane is hidden, `open` treats a hidden page terminal as open, and pages hidden by a window that died hard reopen on the watcher's next start.
- `install.sh` never deletes a real file or folder, and works from any checkout path.
- Never run `install.sh` against a real home folder to test it: `install.test.sh` uses scratch homes and stand-in commands.
- Documents use plain technical words: no marketing phrases, no metaphor.

## Test

Name the files, not the folder (`node --test show/` reads the folder as a file in Node 22):

```sh
node --test show/*.test.mjs
node --experimental-strip-types --no-warnings --test pi/extensions/*.test.mjs
bash install.test.sh
```
