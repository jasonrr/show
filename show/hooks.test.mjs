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
