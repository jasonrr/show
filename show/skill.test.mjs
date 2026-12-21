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
