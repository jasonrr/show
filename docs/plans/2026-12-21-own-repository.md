# Package the show tool as its own repository

The goal: this repository installs and runs the show tool with no part of jasonrr/forge: a Claude Code plugin, a pi and omp package, an install script, CI and documents, with no forge name left in the code.

**Design:** `docs/decisions/2026-12-21-own-repository.md`

**Branch:** `feat/own-repository`

**Verify the whole feature:** `node --test show/*.test.mjs && node --experimental-strip-types --no-warnings --test pi/extensions/*.test.mjs && bash install.test.sh`

Patterns followed (all read in jasonrr/forge at d008be5c, read-only): `hooks/forge.js` and `hooks/claude-hooks.json` (one hooks module), `hooks/session-start.sh` (the watcher at session start), `scripts/install-herdr-mod.sh` with its test, `scripts/install-openmausbot-skill.sh`, `.claude-plugin/*.json`, `package.json`, `.github/workflows/ci.yml`. This repository has no `docs/learnings.md`.

Facts verified here in a scratch home: `claude plugin marketplace add` and `claude plugin install` exit 0 on a second run; `omp plugin marketplace add` and `omp plugin install` exit 1 on a second run, so `install.sh` asks `omp plugin list --json` first; `pi install` exits 0 on a second run. omp upgrades a plugin whose version did not change, and Claude Code takes the commit as the version when the manifest has none, so no manifest carries a version. `claude plugin validate` accepts a hooks file with only `modules`. pi reports a conflict for a second tool named `show` and goes on.

Before this work 12 tests of `show/skill.test.mjs` fail, because they read forge files that are not here. Task 3 replaces that file. All code below ran in a scratch clone and passed, and the names it uses from `show/show.mjs` (`SHOW_PATH_FIRST` after Task 1, the `hc run` call, the output of `watch --ensure`) exist there. In a live `claude --plugin-dir` session of that clone beside the installed forge plugin, both `mcp__show__show` and `mcp__forge__show` were registered and the watcher started. The build commits this plan and the design first; no task touches `docs/`. Each task commits with explicit paths, and `git add` keeps the executable bit.

## Task 1

**Rename everything that says forge**

- **Exists because:** the design wants no alias and no forge name in the code; a second copy that shares forge's data folder, watcher name and mod name would fight forge's own copy.
- **Model:** haiku
- **Files:** moves `herdr/mods/forge-show` to `herdr/mods/show` and `openmausbot/forge-show` to `openmausbot/show`; edits `show/show.mjs`, `show/show.test.mjs`, `hooks/show.js`, `pi/extensions/show.ts`, `pi/extensions/show.test.mjs`, `herdr/mods/show/main.js`, `openmausbot/show/SKILL.md`, `openmausbot/show/page.mjs`. `herdr/mods/show/mod.json` moves unchanged. Leave `show/skill.test.mjs`, `show/README.md` and `show/AGENTS.md` alone: later tasks replace them.
- **Interfaces:** gives the later tasks these names: tool `mcp__show__show`, prompt section `show:drawing`, data folder `~/.cache/show`, variables `SHOW_*`, page folder `.show/<pane>/`, watcher `show-watch`, mod `show`, bot skill `show`.

The existing tests are the test: the script renames what they expect together with the code. Run this from the worktree root (save it outside the repository, do not commit it):

```sh
set -euo pipefail
git mv herdr/mods/forge-show herdr/mods/show
git mv openmausbot/forge-show openmausbot/show
files="show/show.mjs show/show.test.mjs hooks/show.js pi/extensions/show.ts pi/extensions/show.test.mjs herdr/mods/show/main.js openmausbot/show/SKILL.md openmausbot/show/page.mjs"
perl -pi -e '
  s/FORGE_SHOW_/SHOW_/g;
  s{\.cache/forge/show}{.cache/show}g;
  s/mcp__forge__show/mcp__show__show/g;
  s/forge:drawing/show:drawing/g;
  s{/p/forge/show/}{/p/show/show/}g;
  s/forge-show/show/g;
  s/ForgeShow/Show/g;
  s/from forge\x27s show folder/from the show folder/g;
  s/^\/\/ forge\x27s show tool/\/\/ The show tool/;
  s/the helper forge\x27s show script/the helper the show script/g;
  s/forge\x27s cache/its own cache/g;
  s/# Forge show, in/# Show, in/;
  s/forge show/show/g;
  s{run scripts/install-herdr-mod\.sh}{run bash install.sh}g;
  s{scripts/install-herdr-mod\.sh}{install.sh}g;
  s/\(#60\)/(jasonrr\/forge#60)/g;
  s{ \(docs/learnings\.md, "[^"]*"\)}{}g;
' $files
```

Then read `git diff HEAD -M`: only names, messages and comments may have changed, no logic. Two mentions of forge stay on purpose: `(jasonrr/forge#60)`, an issue there, and the comment in `hooks/show.js` that names `hooks/forge.js`, which Task 2 replaces. Commit with the message `Rename the show tool's parts without forge`.

**Verify:** `test -f herdr/mods/show/main.js && ! grep -nE 'FORGE_|forge-show|forge show|cache/forge|mcp__forge' -r show/show.mjs show/show.test.mjs hooks pi herdr openmausbot && node --test show/blocks.test.mjs show/page.test.mjs show/lock.test.mjs show/show.test.mjs`

## Task 2

**The Claude Code plugin and the pi and omp package**

- **Exists because:** without a manifest and a `register` export no agent can load the tool; in forge, `hooks/forge.js` registered the shared events for it.
- **Model:** haiku
- **Files:** creates `.claude-plugin/plugin.json`, `.claude-plugin/marketplace.json`, `hooks/claude-hooks.json`, `package.json`, `show/hooks.test.mjs`; edits `hooks/show.js`, `pi/extensions/show.ts`, `pi/extensions/show.test.mjs`.
- **Interfaces:** `hooks/show.js` exports `register(on)` in place of `showStart`, `showCompose` and `registerShow`. It still exports `PATHS`, `SPEC`, `DRAWING`, `commandsOf`, `described`, `UNREAD` and `asking`, which `pi/extensions/show.ts` and `show/show.test.mjs` import.

1. Write the test.

`show/hooks.test.mjs`:

```js
import { test, after } from 'node:test'
import assert from 'node:assert/strict'
import { spawnSync } from 'node:child_process'
import { mkdtempSync, mkdirSync, writeFileSync, readFileSync, existsSync, rmSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { fileURLToPath } from 'node:url'
import { register, SPEC, DRAWING } from '../hooks/show.js'

const ROOT = fileURLToPath(new URL('..', import.meta.url)).replace(/\/$/, '')
const json = (file) => JSON.parse(readFileSync(join(ROOT, file), 'utf8'))
const made = []
after(() => { for (const d of made) rmSync(d, { recursive: true, force: true }) })

// The hooks module as Claude Code loads it: every handler by event, and a $ that runs commands in a scratch home.
function rig({ terminal } = {}) {
  const HOME = mkdtempSync(join(tmpdir(), 'show-hooks-'))
  made.push(HOME)
  mkdirSync(join(HOME, '.local/bin'), { recursive: true })
  writeFileSync(join(HOME, '.local/bin/node'), '#!/bin/sh\necho "$*" > "$HOME/node-ran"\n', { mode: 0o755 }) // PATHS puts ~/.local/bin first
  const handlers = {}
  register((name, ...rest) => { handlers[name] = rest.at(-1); return { catch: () => {} } })
  const tools = []
  const $ = {
    env: { get: async () => terminal },
    tool: { register: async (spec) => { tools.push(spec) } },
    plugin: { root: ROOT },
    process: { run: async (argv) => spawnSync(argv[0], argv.slice(1), { encoding: 'utf8', env: { HOME, PATH: '/usr/bin:/bin' } }) },
  }
  return { HOME, handlers, tools, $ }
}
const waitFor = async (ok) => { for (let i = 0; i < 100 && !ok(); i++) await new Promise((done) => setTimeout(done, 20)); return ok() }

test('the plugin names hooks/show.js as its one module, and never the file Codex reads', () => {
  const plugin = json('.claude-plugin/plugin.json')
  assert.equal(plugin.name, 'show')
  assert.deepEqual(json(plugin.hooks).modules, ['./show.js'])
  assert.ok(!existsSync(join(ROOT, 'hooks/hooks.json')))
  const market = json('.claude-plugin/marketplace.json')
  assert.equal(market.name, 'show')
  assert.deepEqual(market.plugins.map((p) => [p.name, p.source]), [['show', { source: 'github', repo: 'jasonrr/show' }]])
})

test('in the Herdr app a session start registers the tool and the prompt gets one Drawing results section', async () => {
  const { handlers, tools, $ } = rig({ terminal: 't1' })
  assert.equal(await handlers['session.start']($, 'event', (e) => e), 'event')
  assert.deepEqual(tools, [SPEC])
  const composed = await handlers['prompt.compose']($, {}, async () => ({ sections: [{ id: 'a' }, { id: DRAWING.id, text: 'old' }] }))
  assert.deepEqual(composed.sections, [{ id: 'a' }, DRAWING])
  assert.match(DRAWING.text, /mcp__show__show/)
})

test('outside the Herdr app nothing is registered or added', async () => {
  const { handlers, tools, $ } = rig()
  await handlers['session.start']($, {}, (e) => e)
  assert.deepEqual(tools, [])
  assert.deepEqual(await handlers['prompt.compose']($, {}, async () => ({ sections: [] })), { sections: [] })
})

test('a session start starts the watcher only where watch-on exists, in or out of the app', async () => {
  const { HOME, handlers, $ } = rig()
  const ran = join(HOME, 'node-ran')
  await handlers['session.start']($, {}, (e) => e)
  await new Promise((done) => setTimeout(done, 200))
  assert.ok(!existsSync(ran), 'no watch-on: nothing starts')
  mkdirSync(join(HOME, '.cache/show'), { recursive: true })
  writeFileSync(join(HOME, '.cache/show/watch-on'), '')
  await handlers['session.start']($, {}, (e) => e)
  assert.ok(await waitFor(() => existsSync(ran) && readFileSync(ran, 'utf8') !== ''))
  assert.equal(readFileSync(ran, 'utf8'), `${ROOT}/show/show.mjs watch --ensure\n`)
})
```

In `pi/extensions/show.test.mjs`, the last test's expected list becomes `['pi/extensions/show.ts']`.

2. Run `node --test show/hooks.test.mjs`: it fails because `hooks/show.js` has no export `register`.

3. Write the manifests.

`.claude-plugin/plugin.json`:

```json
{
  "name": "show",
  "description": "Draws charts, tables, diagrams, pictures and diffs in a pane beside an agent session in the Herdr desktop app, and asks questions in a floating window.",
  "author": {
    "name": "Jason Rosoff"
  },
  "homepage": "https://github.com/jasonrr/show",
  "repository": "https://github.com/jasonrr/show",
  "license": "MIT",
  "keywords": [
    "charts",
    "diagrams",
    "herdr"
  ],
  "hooks": "./hooks/claude-hooks.json"
}
```

`.claude-plugin/marketplace.json`:

```json
{
  "$schema": "https://anthropic.com/claude-code/marketplace.schema.json",
  "name": "show",
  "description": "The show tool for agent sessions in the Herdr desktop app.",
  "owner": {
    "name": "Jason Rosoff"
  },
  "plugins": [
    {
      "name": "show",
      "description": "Draws charts, tables, diagrams, pictures and diffs in a pane beside an agent session in the Herdr desktop app, and asks questions in a floating window.",
      "source": {
        "source": "github",
        "repo": "jasonrr/show"
      },
      "category": "productivity"
    }
  ]
}
```

`hooks/claude-hooks.json`:

```json
{ "modules": ["./show.js"] }
```

`package.json`:

```json
{
  "name": "show",
  "description": "Draws charts, tables, diagrams, pictures and diffs in a pane beside an agent session in the Herdr desktop app, and asks questions in a floating window.",
  "keywords": [
    "pi-package"
  ],
  "license": "MIT",
  "repository": "https://github.com/jasonrr/show",
  "pi": {
    "extensions": [
      "pi/extensions/show.ts"
    ]
  }
}
```

4. In `hooks/show.js`, replace everything from the comment line that starts `// Claude Code loads one hooks module per plugin and one hook per event` through the line `export function registerShow(on) {` with the text below. The `tool.check` and `tool.run` registrations after it stay as they are, inside `register`.

```js
// Starts the show watcher (show/show.mjs watch) on the machine that opted in with install.sh --watch, in any terminal.
// Detached with its output closed, so it never holds up a session start.
const WATCH = `[ ! -f "\${SHOW_DIR:-$HOME/.cache/show}/watch-on" ] || ( ${PATHS} node "$1" watch --ensure </dev/null >/dev/null 2>&1 & )`

// Claude Code loads one hooks module per plugin, this one: hooks/claude-hooks.json names it.
export function register(on) {
  on('session.start', async ($, e, next) => {
    if (await inApp($)) await $.tool.register(SPEC).catch(() => undefined)
    await $.process.run(['sh', '-c', WATCH, 'sh', `${$.plugin.root}/show/show.mjs`], { timeoutMs: 5000 }).catch(() => undefined)
    return next(e)
  })

  on('prompt.compose', async ($, e, next) => {
    const composed = await next(e)
    if (!(await inApp($))) return composed
    return { ...composed, sections: [...composed.sections.filter((s) => s.id !== DRAWING.id), DRAWING] }
  })

```

5. In `pi/extensions/show.ts`, the comment `// Every turn, content-guarded: the same pattern as routing.ts.` becomes `// Every turn, added only when the prompt does not hold it yet.`

6. Commit with the message `Package show as a Claude Code plugin and a pi package`.

**Verify:** `node --test show/hooks.test.mjs show/blocks.test.mjs && node --experimental-strip-types --no-warnings --test pi/extensions/*.test.mjs`

## Task 3

**install.sh, its test, and the bot skill's test**

- **Exists because:** the Herdr mod, the watcher and the bot skill are not part of any plugin, and an install that came from forge would leave a second watcher and dead links.
- **Model:** haiku
- **Files:** creates `install.sh` and `install.test.sh`, both at the root and executable (`chmod +x`); replaces `show/skill.test.mjs`.
- **Interfaces:** uses `herdr/mods/show/main.js`, `openmausbot/show/SKILL.md` and `show/show.mjs watch --ensure`, which prints `started`, `running` or `off`. forge's installer will run `bash install.sh` from `~/.local/share/show`.

Do not run `install.sh` yourself outside `install.test.sh`: it changes the real home folder, the real Herdr and the real plugin lists.

One addition to the design: when the old link `~/.claude/skills/forge-show` is removed, the new skill is linked too, or the move would take the skill away from a person who used it. For the same reason a run that finds `watch-on` starts the new watcher after it stopped the old one.

1. Write the test.

`install.test.sh`:

```bash
#!/usr/bin/env bash
# install.sh in scratch homes, with stand-ins for every command it calls. Nothing outside the scratch folder changes.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
tmp="$(mktemp -d "${TMPDIR:-/tmp}/show-install.XXXXXX")"; trap 'rm -rf "$tmp"' EXIT
tmp="$(cd -P "$tmp" && pwd)"
for name in SHOW_DIR HERDR_APP_HOME ${!GIT_@}; do unset "$name"; done # GIT_DIR of a git hook would redirect the test repository
fail() { echo "FAIL $*" >&2; exit 1; }

# A checkout of its own, with a space in its path: links must not depend on where this test runs.
checkout="$tmp/a checkout"
mkdir -p "$checkout"
cp -R "$here/install.sh" "$here/herdr" "$here/openmausbot" "$here/show" "$checkout/"
forge="$tmp/forge"
mkdir -p "$forge/.claude-plugin" "$forge/herdr/mods/forge-show" "$forge/openmausbot/forge-show"
echo '{ "name": "forge" }' >"$forge/.claude-plugin/plugin.json"

# Stand-ins log each call. hc knows the terminals named in $HOME/terminals; fail-<command> makes a command fail.
bin="$tmp/bin"; bare="$tmp/bare"
mkdir "$bin" "$bare"
for cmd in claude omp pi herdr-app hc; do
  cat >"$bin/$cmd" <<'EOF'
#!/bin/bash
cmd="${0##*/}"
echo "$cmd $*" >>"$HOME/log"
if [ "$cmd $1" = "hc kill" ]; then grep -qx "$2" "$HOME/terminals" 2>/dev/null; exit; fi
if [ "$cmd $1" = "hc get" ]; then echo '{"error":{"kind":"not_found"}}' >&2; exit 1; fi
if [ "$cmd $2 $3" = "omp list --json" ]; then cat "$HOME/omp-list" 2>/dev/null; exit 0; fi
[ ! -e "$HOME/fail-$cmd" ]
EOF
  chmod +x "$bin/$cmd"
done
ln -s "$(command -v node)" "$bin/node"
ln -s "$(command -v node)" "$bare/node"

new_home() { HOME="$tmp/$1"; export HOME; mkdir -p "$HOME"; : >"$HOME/log"; }
# show.mjs puts the folders it knows before PATH; SHOW_PATH_FIRST keeps the stand-ins first.
install() { out="$(PATH="${path:-$bin}:/usr/bin:/bin" SHOW_PATH_FIRST="$bin" /bin/bash "$checkout/install.sh" "$@" 2>&1)" || { status=$?; return "$status"; }; }
logged() { grep -Fqx -- "$1" "$HOME/log" || fail "$name: not called: $1
$(cat "$HOME/log")"; }
not_logged() { ! grep -Fq -- "$1" "$HOME/log" || fail "$name: called: $1"; }
linked() { [ -L "$1" ] && [ "$(readlink "$1")" = "$2" ] || fail "$name: $1 does not link to $2: $out"; }
said() { [[ "$out" = *"$1"* ]] || fail "$name: no '$1' in: $out"; }

name='fresh install'
new_home "my home"
install || fail "$name: $out"
logged 'claude plugin marketplace add jasonrr/show'
logged 'claude plugin install show@show'
logged 'omp plugin marketplace add jasonrr/show'
logged 'omp plugin install show@show'
logged 'pi install git:github.com/jasonrr/show'
linked "$HOME/.config/herdr-app/mods/show" "$checkout/herdr/mods/show"
[ -f "$HOME/.config/herdr-app/mods/show/main.js" ] || fail "$name: the mod link is broken"
[ ! -e "$HOME/.claude/skills" ] || fail "$name: linked the bot skill unasked"
[ ! -e "$HOME/.cache/show" ] || fail "$name: made the data folder unasked"
not_logged 'hc run'
echo "ok $name"

name='run again'
printf '{"marketplace": [{"id": "show@show"}]}' >"$HOME/omp-list"
: >"$HOME/log"
install || fail "$name: $out"
said 'already linked'
not_logged 'omp plugin install'
not_logged 'omp plugin marketplace add'
[ "$(ls -A "$HOME/.config/herdr-app/mods")" = show ] || fail "$name: left something beside the mod"
echo "ok $name"

name='no agents, no Herdr'
new_home bare-home
path="$bare" install || fail "$name: $out"
[ ! -s "$HOME/log" ] || fail "$name: $(cat "$HOME/log")"
said 'Herdr desktop app is not installed'
[ ! -e "$HOME/.config" ] || fail "$name: made $HOME/.config"
echo "ok $name"

name='a failed plugin install'
new_home failing
touch "$HOME/fail-claude"
status=0; install || true
[ "$status" = 1 ] || fail "$name: exit $status"
said 'failed: claude plugin install show@show'
logged 'pi install git:github.com/jasonrr/show'
linked "$HOME/.config/herdr-app/mods/show" "$checkout/herdr/mods/show"
echo "ok $name"

name='--watch'
new_home watching
install --watch || fail "$name: $out"
[ -f "$HOME/.cache/show/watch-on" ] || fail "$name: no watch-on"
said 'show watcher started'
grep -Fq "hc run --bg --json --no-notify --rm --outlive-parent --name show-watch node $checkout/show/show.mjs watch " "$HOME/log" || fail "$name: $(cat "$HOME/log")"
echo "ok $name"

name='--openmausbot'
new_home bot
mkdir -p "$HOME/.claude/skills/show"
echo mine >"$HOME/.claude/skills/show/keep.txt"
install --openmausbot || fail "$name: $out"
linked "$HOME/.claude/skills/show" "$checkout/openmausbot/show"
[ "$(ls -A "$HOME/.claude/skills")" = show ] || fail "$name: a backup in skills/ loads as a second skill"
[ "$(cat "$HOME"/.claude/show-skill.bak-*/keep.txt)" = mine ] || fail "$name: the real folder was lost"
echo "ok $name"

name='move from forge'
new_home moving
app="$HOME/.config/herdr-app"
mkdir -p "$app/mods" "$HOME/.claude/skills" "$HOME/.cache/forge/show"
ln -s "$forge/herdr/mods/forge-show" "$app/mods/forge-show"
ln -s "$forge/openmausbot/forge-show" "$HOME/.claude/skills/forge-show"
echo kept >"$HOME/.cache/forge/show/t1-x.json"
touch "$HOME/.cache/forge/show/watch-on"
echo forge-show-watch >"$HOME/terminals"
rmdir "$forge/herdr/mods/forge-show" # forge deletes its copy: the old link dangles
install || fail "$name: $out"
[ "$(ls -A "$app/mods")" = show ] || fail "$name: mods: $(ls -A "$app/mods")"
[ "$(ls -A "$HOME/.claude/skills")" = show ] || fail "$name: skills: $(ls -A "$HOME/.claude/skills")"
[ "$(cat "$HOME/.cache/show/t1-x.json")" = kept ] && [ ! -e "$HOME/.cache/forge/show" ] || fail "$name: data folder"
logged 'hc kill forge-show-watch'
said 'stopped the old watcher'
said 'show watcher started' # it was on, so the new one takes over
: >"$HOME/terminals"
install || fail "$name again: $out"
[[ "$out" != *'old watcher'* ]] || fail "$name again: $out"
echo "ok $name"

name='what is not a forge link stays'
new_home foreign
app="$HOME/.config/herdr-app"
mkdir -p "$app/mods" "$HOME/.claude/skills/forge-show" "$HOME/.cache/forge/show" "$HOME/.cache/show" "$tmp/other/herdr/mods/forge-show"
ln -s "$tmp/other/herdr/mods/forge-show" "$app/mods/forge-show"
echo mine >"$HOME/.claude/skills/forge-show/keep.txt"
touch "$HOME/.cache/forge/show/watch-on"
install || fail "$name: $out"
linked "$app/mods/forge-show" "$tmp/other/herdr/mods/forge-show"
[ "$(cat "$HOME/.claude/skills/forge-show/keep.txt")" = mine ] || fail "$name: the real folder changed"
[ ! -e "$HOME/.claude/skills/show" ] || fail "$name: linked the bot skill unasked"
[ -f "$HOME/.cache/forge/show/watch-on" ] && [ ! -e "$HOME/.cache/show/watch-on" ] || fail "$name: a data folder changed"
said 'left alone'
said 'run install.sh --watch'
echo "ok $name"

name='a data folder that cannot move'
new_home stuck
mkdir -p "$HOME/.cache/forge/show"
chmod 555 "$HOME/.cache/forge"
if [ -w "$HOME/.cache/forge" ]; then echo "skip $name: this user can write anywhere"; else
  status=0; install || true
  chmod 755 "$HOME/.cache/forge"
  [ "$status" = 1 ] && [ -d "$HOME/.cache/forge/show" ] || fail "$name: exit $status: $out"
  said 'could not move'
  logged 'claude plugin install show@show'
  echo "ok $name"
fi

name='a linked worktree'
new_home worktree-home
repo="$tmp/repo"
cp -R "$checkout" "$repo"
git -C "$repo" init -q
git -C "$repo" add .
git -C "$repo" -c user.name=test -c user.email=test@example.com commit -qm initial
git -C "$repo" worktree add -q -b test "$tmp/worktree"
main="$checkout"; checkout="$tmp/worktree"
install --openmausbot || fail "$name: $out"
checkout="$main"
linked "$HOME/.config/herdr-app/mods/show" "$repo/herdr/mods/show"
linked "$HOME/.claude/skills/show" "$repo/openmausbot/show"
echo "ok $name"

name='an unknown option'
new_home usage
status=0; install --into x || true
[ "$status" = 2 ] && [ ! -s "$HOME/log" ] || fail "$name: exit $status"
echo "ok $name"
```

2. Run `bash install.test.sh`: it fails because `install.sh` does not exist.

3. Write the script.

`install.sh`:

```bash
#!/usr/bin/env bash
# Installs the show tool from this checkout, wherever it is. Safe to run again.
#   (always)       the plugin for each of claude, omp and pi on the PATH, and the Herdr mod when the Herdr app is here
#   --watch        also show pages from other machines in local windows: for the machine you sit at
#   --openmausbot  also link the OpenMausBot skill into ~/.claude/skills/show
# Each run also moves an install that came from jasonrr/forge. It never deletes a real file or folder.
set -euo pipefail
usage() { echo "usage: install.sh [--watch] [--openmausbot]" >&2; exit 2; }
watch= bot= failed=
while [ $# -gt 0 ]; do
  case "$1" in
    --watch) watch=1 ;;
    --openmausbot) bot=1 ;;
    *) usage ;;
  esac
  shift
done
say() { echo "install: $*"; }
have() { command -v "$1" >/dev/null 2>&1; }

root="$(cd "$(dirname "$0")" && pwd)"
# A linked worktree can be deleted later, so links point at the main checkout when it has the same file.
stable="$root"
if common="$(for name in ${!GIT_@}; do unset "$name"; done; git -C "$root" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)"; then
  stable="${common%/.git}"
fi
from() { if [ -f "$stable/$1/$2" ]; then echo "$stable/$1"; else echo "$root/$1"; fi; } # <folder> <a file in it>

link() { # <source> <link path> <where a real folder of that name goes>: outside the loaded folder, or it loads twice
  [ -d "$1" ] || { failed=1; echo "install: $1 is missing; $2 not linked" >&2; return 0; }
  if [ -L "$2" ]; then
    if [ "$(readlink "$2")" = "$1" ]; then say "$2 already linked"; return 0; fi
    say "replacing the link $2 -> $(readlink "$2")"
    rm "$2"
  elif [ -e "$2" ]; then
    local kept="$3.bak-$(date +%Y%m%d%H%M%S)-$$"
    mv "$2" "$kept"
    say "moved $2 to $kept"
  fi
  mkdir -p "$(dirname "$2")"
  ln -s "$1" "$2"
  say "$2 -> $1"
}

# Removes the old link $1 when it points at $2 in a forge checkout; anything else there is left alone.
drop_forge_link() {
  local target
  if [ -L "$1" ]; then
    target="$(readlink "$1")"
    [[ "$target" = /* ]] || target="$(dirname "$1")/$target"
    target="${target%/}"
    if [[ "$target" = */"$2" ]] && grep -Eq '"name": *"forge"' "${target%"/$2"}/.claude-plugin/plugin.json" 2>/dev/null; then
      rm "$1"
      say "removed the old link $1"
      return 0
    fi
  fi
  if [ -L "$1" ] || [ -e "$1" ]; then say "$1 is not a link into a forge checkout that is still there; left alone"; fi
  return 1
}

app="${HERDR_APP_HOME:-$HOME/.config/herdr-app}"
data="${SHOW_DIR:-$HOME/.cache/show}"

# Move an install that came from forge.
drop_forge_link "$app/mods/forge-show" herdr/mods/forge-show || true
if drop_forge_link "$HOME/.claude/skills/forge-show" openmausbot/forge-show; then bot=1; fi # the skill was in use: link the new one
if have hc && hc kill forge-show-watch >/dev/null 2>&1; then say "stopped the old watcher forge-show-watch"; fi
old="$HOME/.cache/forge/show"
if [ -d "$old" ]; then
  if [ -e "$data" ] || [ -L "$data" ]; then
    say "$data exists, so $old stays where it is"
    if [ -f "$old/watch-on" ] && [ ! -f "$data/watch-on" ]; then say "the old watcher was on; run install.sh --watch to turn the new one on"; fi
  else
    mkdir -p "$(dirname "$data")"
    if mv "$old" "$data"; then say "moved $old to $data"; else failed=1; echo "install: could not move $old; it stays where it is" >&2; fi
  fi
fi

try() { say "$*"; "$@" </dev/null || { failed=1; echo "install: failed: $*" >&2; }; }
if have claude; then
  claude plugin marketplace add jasonrr/show </dev/null || true # may fail when it is already there; the install reports a real problem
  try claude plugin install show@show
fi
if have omp; then
  listed="$(omp plugin list --json 2>/dev/null </dev/null || true)"
  if [[ "$listed" = *'"show@show"'* ]]; then # omp refuses to add or install twice
    say "omp already has show@show"
  else
    omp plugin marketplace add jasonrr/show </dev/null || true
    try omp plugin install show@show
  fi
fi
if have pi; then try pi install git:github.com/jasonrr/show; fi

if have herdr-app || [ -d "$app" ]; then
  link "$(from herdr/mods/show main.js)" "$app/mods/show" "$app/show-mod"
else
  say "the Herdr desktop app is not installed; its mod is skipped"
fi
if [ -n "$bot" ]; then link "$(from openmausbot/show SKILL.md)" "$HOME/.claude/skills/show" "$HOME/.claude/show-skill"; fi

# To turn the watcher off: rm ~/.cache/show/watch-on; hc kill show-watch
if [ -n "$watch" ]; then mkdir -p "$data"; touch "$data/watch-on"; fi
if [ -f "$data/watch-on" ]; then # also without --watch: the old watcher was stopped above
  if have node; then
    say "show watcher $(node "$(from show show.mjs)/show.mjs" watch --ensure || echo 'not started; the next session start tries again')"
  else
    say "node not found; the show watcher starts at the next session start"
  fi
fi
[ -z "$failed" ] || exit 1
```

4. Replace `show/skill.test.mjs`. The tests of forge's bot pack stay in forge; the install tests moved to `install.test.sh`.

`show/skill.test.mjs`:

```js
import { test, after } from 'node:test'
import assert from 'node:assert/strict'
import { spawnSync } from 'node:child_process'
import { mkdtempSync, mkdirSync, writeFileSync, readFileSync, existsSync, symlinkSync, rmSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { fileURLToPath } from 'node:url'
import { PAGE } from './blocks.mjs'

const SOURCE = fileURLToPath(new URL('../openmausbot/show', import.meta.url))
const SKILL = readFileSync(join(SOURCE, 'SKILL.md'), 'utf8')
const COMMAND = 'node "$HOME/.claude/skills/show/page.mjs"'
const made = []
after(() => { for (const d of made) rmSync(d, { recursive: true, force: true }) })

// Links the skill into a skills folder, as install.sh --openmausbot does (install.test.sh tests that script), then
// runs a command of SKILL.md from a working folder. Both paths hold a space: the commands a skill ships must survive one.
function draw(skills, command) {
  const HOME = join(mkdtempSync(join(tmpdir(), 'show-skill-')), 'my home')
  made.push(join(HOME, '..'))
  mkdirSync(join(HOME, skills), { recursive: true })
  symlinkSync(SOURCE, join(HOME, skills, 'show'))
  const work = join(HOME, 'work folder')
  mkdirSync(join(work, '.show'), { recursive: true })
  writeFileSync(join(work, '.show/sales.json'), JSON.stringify({ pane: 'sales', title: 'Sales', blocks: [{ type: 'stats', items: [{ label: 'A', value: 1 }] }] }))
  const r = spawnSync('sh', ['-c', command(join(HOME, skills, 'show')) + ' .show/sales.json'], { cwd: work, encoding: 'utf8', env: { ...process.env, HOME } })
  assert.equal(r.status, 0, r.stderr)
  assert.match(JSON.parse(r.stdout.trim()).result, /call show_html with path "\.show\/sales"/)
  assert.ok(existsSync(join(work, '.show/sales/index.html')))
}

test('the skill names the command, show_html and every page block type', () => {
  assert.ok(SKILL.includes(COMMAND), 'SKILL.md must carry the exact command the test runs')
  assert.match(SKILL, /^---\nname: show\ndescription: .+\n---\n/)
  assert.match(SKILL, /show_html/)
  for (const type of PAGE) assert.ok(SKILL.includes(`type:"${type}"`), `SKILL.md does not describe ${type}`)
  for (const type of ['log', 'choice', 'confirm']) assert.ok(!SKILL.includes(`type:"${type}"`), `${type} is Herdr only`)
})

test("the skill's command, run through the link, writes the page folder", () => draw('.claude/skills', () => COMMAND))

test("the command for a bot's own skills folder runs without ~/.claude/skills", () => {
  const command = SKILL.match(/`(node "<this skill's folder>\/page\.mjs")/)?.[1]
  assert.ok(command, 'SKILL.md must say what to run when the ~/.claude/skills path is missing')
  draw('bot one/.agents/skills', (folder) => command.replace("<this skill's folder>", () => folder))
})
```

5. Commit with the message `Add install.sh and test it in scratch homes`.

**Verify:** `bash install.test.sh && node --test show/skill.test.mjs`

## Task 4

**README, agent rules and CI**

- **Exists because:** the copied documents name forge's paths and scripts, and nothing runs the tests on a pull request.
- **Model:** haiku
- **Files:** creates `README.md`, `AGENTS.md`, `CLAUDE.md`, `.github/workflows/ci.yml`; deletes `show/README.md`, `show/AGENTS.md`, `show/CLAUDE.md`. `show/THIRD_PARTY_NOTICES.md` stays.
- **Interfaces:** none.

`README.md`:

````markdown
# Show

The show tool lets an agent draw charts, tables, diagrams, pictures and diffs in a pane beside its session in the Herdr desktop app, and ask a choice or confirm question in a floating window. The agent sends a view (JSON made of blocks); `show/show.mjs` builds a themed web page from it and opens it in a `terminal-browser` pane.

```mermaid
flowchart LR
  session[Agent session]
  show[show.mjs]
  page[Page]
  pane[terminal-browser<br/>pane]
  picker[Picker<br/>fzf]
  mod[Herdr mod<br/>show]
  session -->|tool call| show
  show --> page
  page --> pane
  show -->|choice block| picker
  picker -->|answer| session
  mod -->|theme| page
  mod -->|window| picker
```

The tool is `mcp__show__show` in Claude Code (`hooks/show.js`) and `show` in omp and pi (`pi/extensions/show.ts`). Both only act inside the Herdr desktop app. The picker types the pick into the agent's terminal with `hc send` (function `pick` in `show/show.mjs`); [issue #1](https://github.com/jasonrr/show/issues/1) is open to change that.

The Herdr mod `herdr/mods/show` writes Herdr's theme colours where the tool reads them, opens each page terminal as a floating window, and draws the header of a window that shows another machine's page.

## Blocks

| Block | What it draws |
|---|---|
| `markdown` | Text. |
| `stats` | One to eight tiles with a label, a value and an optional sparkline. |
| `table` | Columns and rows, or the output of a command that is run again every `every` seconds. |
| `chart` | A `line`, `area`, `bar` or `donut` chart from the same data as a table. |
| `flow` | A flow diagram from nodes and edges. |
| `sequence` | A sequence diagram from actors and messages. |
| `mermaid` | A Mermaid diagram from its text. |
| `image` | A picture from an absolute path or an http(s) URL. |
| `compare` | Two pictures, before and after. |
| `diff` | A patch, or the diff of a repository against a base ref. |
| `log` | The last lines of a command, run again every `every` seconds. |
| `choice` | A question with two or more options, each with an optional preview. The answer goes to the agent. |
| `confirm` | A summary with Confirm and Cancel. The answer goes to the agent. |

A view with a block that has a command asks the person before the command runs.

`show/blocks.mjs` checks every view before anything opens and names the field that is wrong.

## Requirements

- The Herdr desktop app, with the `hc` and `herdr-app` commands.
- Node 22.7 or later.
- `terminal-browser`, which shows the page.
- `fzf` for `choice` and `confirm`. Without it the question is listed in the terminal and answered by number.
- A network connection: the page loads marked, Mermaid, Chart.js and diff2html from `cdn.jsdelivr.net` (`show/page.mjs`).

## Install

```sh
git clone https://github.com/jasonrr/show ~/.local/share/show
bash ~/.local/share/show/install.sh
```

The script adds the plugin for each of `claude`, `omp` and `pi` that is on the PATH, and links `herdr/mods/show` into Herdr when the desktop app is installed. The link points into the checkout, so keep the checkout. It is safe to run again. A plugin that is already installed is not updated by a second run; new sessions load an installed plugin.

| Option | What it adds |
|---|---|
| `--watch` | Pages from other machines open in local windows (see below). |
| `--openmausbot` | The OpenMausBot skill, linked into `~/.claude/skills/show`. |

To install or update one part by hand:

| Agent | Install | Update |
|---|---|---|
| Claude Code | `claude plugin marketplace add jasonrr/show`<br/>`claude plugin install show@show` | `claude plugin marketplace update show`<br/>`claude plugin update show@show` |
| omp | `omp plugin marketplace add jasonrr/show`<br/>`omp plugin install show@show` | `omp plugin marketplace update show`<br/>`omp plugin upgrade show@show` |
| pi | `pi install git:github.com/jasonrr/show` | `pi update git:github.com/jasonrr/show` |

### Move from forge

This tool was part of [jasonrr/forge](https://github.com/jasonrr/forge). Each run of `install.sh` also moves an old install:

- It removes the mod link `forge-show` and the skill link `~/.claude/skills/forge-show` when each points into a forge checkout. If the skill link was there, it links the new skill.
- It stops the old watcher, `forge-show-watch`, and starts the new one if the old one was turned on.
- It moves `~/.cache/forge/show` to `~/.cache/show` when the new folder does not exist.

It never deletes a real file or folder. Close open show panes first: a pane that the old copy opened stops updating when its folder moves. Update forge to a version without its own copy too. While both are installed, Claude Code has two show tools, and pi reports that the tool `show` conflicts.

## On another machine

A page served on another machine opens on the machine that runs `show.mjs watch`, in a local floating window with a header. Run `install.sh --watch` on the machine you sit at. It writes `~/.cache/show/watch-on` and starts the watcher; each session start starts it again if it stopped. The other machine needs this version of the tool too, because the watcher reads the page from `~/.cache/show` there.

To turn it off: `rm ~/.cache/show/watch-on; hc kill show-watch`.

## In OpenMausBot

`show.mjs page <file>` writes the same page as a folder (`.show/<pane>/`) and calls nothing from Herdr. The skill `openmausbot/show/` tells an OpenMausBot bot to run its `page.mjs`, which does the same, and to show the folder with its `show_html` tool. `install.sh --openmausbot` links the skill into `~/.claude/skills`.

## Test

```sh
node --test show/*.test.mjs
node --experimental-strip-types --no-warnings --test pi/extensions/*.test.mjs
bash install.test.sh
```

## Links

- [`AGENTS.md`](AGENTS.md): rules for agents that change the tool
- [`show/THIRD_PARTY_NOTICES.md`](show/THIRD_PARTY_NOTICES.md): the page is adapted from cockpit
````

`AGENTS.md`:

````markdown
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
````

`CLAUDE.md`:

```markdown
@AGENTS.md
```

`.github/workflows/ci.yml`:

```yaml
name: ci
on:
  pull_request:
  push:
    branches: [main]
  workflow_dispatch:
permissions:
  contents: read
concurrency: # a new push to a pull request stops its old run; each commit of main keeps its own
  group: ci-${{ github.event.pull_request.number || github.sha }}
  cancel-in-progress: true
jobs:
  test:
    runs-on: ubuntu-latest
    timeout-minutes: 15
    steps:
      - uses: actions/checkout@v5
      - uses: actions/setup-node@v5
        with:
          node-version: 24
      - run: node --test show/*.test.mjs
      - run: node --experimental-strip-types --no-warnings --test pi/extensions/*.test.mjs
      - run: bash install.test.sh
```

Delete the three old documents with `git rm`. Commit with the message `Add the README, the agent rules and CI`.

**Verify:** `test ! -e show/README.md && test ! -e show/AGENTS.md && test ! -e show/CLAUDE.md && test "$(cat CLAUDE.md)" = '@AGENTS.md' && grep -q 'bash install.test.sh' .github/workflows/ci.yml && grep -q 'jasonrr/show/issues/1)' README.md`

## Not in this plan

- The live install on this machine: the dispatcher does it after the merge.
- Forge issue #839 is already transferred: it is issue #1 here. Forge's own pull request that removes its copy.
- Checked in the branch review, not by a task: a live Claude Code session loads this plugin beside the forge plugin and has the tool.
