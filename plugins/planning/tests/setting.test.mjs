import { after, test } from 'node:test'
import assert from 'node:assert/strict'
import { spawnSync } from 'node:child_process'
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { dirname, join } from 'node:path'
import { fileURLToPath } from 'node:url'

const SCRIPT = join(dirname(fileURLToPath(import.meta.url)), '..', 'scripts', 'setting.mjs')
const UNSET = '${user_config.native_suggestions}'
const made = []
after(() => made.forEach(d => rmSync(d, { recursive: true, force: true })))

function repo({ team, personal, git = true } = {}) {
  const dir = mkdtempSync(join(tmpdir(), 'planning-setting-'))
  made.push(dir)
  if (git) spawnSync('git', ['init', '-q', dir])
  const home = join(dir, 'docs', 'conventions')
  mkdirSync(home, { recursive: true })
  if (team !== undefined) writeFileSync(join(home, 'planning.yaml'), team)
  if (personal !== undefined) writeFileSync(join(home, 'planning.local.yaml'), personal)
  return dir
}

function get(root, user = UNSET, key = 'native_suggestions') {
  const env = { ...process.env }
  delete env.CLAUDE_PROJECT_DIR
  const r = spawnSync(process.execPath, [SCRIPT, 'get', key, '--user', user, '--root', root], { encoding: 'utf8', env })
  return { status: r.status, lines: r.stdout.trim().split('\n'), stderr: r.stderr }
}

test('team planning.yaml off resolves off from the team layer', () => {
  const r = get(repo({ team: 'native_suggestions: off\n' }))
  assert.equal(r.status, 0, r.stderr)
  assert.deepEqual(r.lines, ['native_suggestions=off (team)'])
})

test('personal planning.local.yaml on wins over team off', () => {
  const r = get(repo({ team: 'native_suggestions: off\n', personal: 'native_suggestions: on\n' }))
  assert.deepEqual(r.lines, ['native_suggestions=on (personal)'])
})

test('team off wins over the user option on', () => {
  const r = get(repo({ team: 'native_suggestions: off\n' }), 'on')
  assert.deepEqual(r.lines, ['native_suggestions=off (team)'])
})

test('an invalid personal value is named and dropped to the default, never the lower team value', () => {
  const r = get(repo({ team: 'native_suggestions: off\n', personal: 'native_suggestions: sometimes\n' }))
  assert.equal(r.lines[0], 'native_suggestions=on (default)')
  assert.equal(r.lines.length, 2, 'one line names the dropped layer')
  assert.match(r.lines[1], /^native_suggestions: dropped personal layer: .*sometimes/)
})

test('an invalid team value under a valid personal value leaves the personal value', () => {
  const r = get(repo({ team: 'native_suggestions: maybe\n', personal: 'native_suggestions: off\n' }))
  assert.equal(r.lines[0], 'native_suggestions=off (personal)')
  assert.match(r.lines[1], /dropped team layer: .*maybe/)
})

test('an invalid user option is dropped and the default applies', () => {
  const r = get(repo(), 'nope')
  assert.equal(r.lines[0], 'native_suggestions=on (default)')
  assert.match(r.lines[1], /dropped user layer: .*nope/)
})

test('the user option off applies when no file sets the key', () => {
  assert.deepEqual(get(repo()).lines, ['native_suggestions=on (default)'])
  assert.deepEqual(get(repo(), 'off').lines, ['native_suggestions=off (user)'])
})

test('an unexpanded user_config token is unset', () => {
  assert.deepEqual(get(repo({ team: 'plan_store: local\n' }), UNSET).lines, ['native_suggestions=on (default)'])
})

test('no planning.yaml resolves on from the default', () => {
  assert.deepEqual(get(repo()).lines, ['native_suggestions=on (default)'])
})

test('outside a git work tree the file layers are skipped', () => {
  assert.deepEqual(get(repo({ team: 'native_suggestions: off\n', git: false })).lines, ['native_suggestions=on (default)'])
})

test('a key the command does not resolve is a usage error', () => {
  const r = get(repo(), UNSET, 'plan_store')
  assert.equal(r.status, 2)
  assert.match(r.stderr, /not a key this command resolves/)
})
