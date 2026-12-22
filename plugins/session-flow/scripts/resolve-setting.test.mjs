import assert from 'node:assert/strict'
import { spawnSync } from 'node:child_process'
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { after, test } from 'node:test'
import { fileURLToPath } from 'node:url'

process.env.GIT_CONFIG_GLOBAL ??= '/dev/null'
process.env.GIT_CONFIG_NOSYSTEM = '1'
const SCRIPT = fileURLToPath(new URL('./resolve-setting.mjs', import.meta.url))
const TEMP = mkdtempSync(join(tmpdir(), 'resolve-setting-'))
after(() => rmSync(TEMP, { recursive: true, force: true }))

const FILE = 'docs/conventions/session-flow.yaml'
let count = 0
function repo(yaml) {
  const dir = join(TEMP, `r${count++}`)
  mkdirSync(join(dir, 'docs', 'conventions'), { recursive: true })
  spawnSync('git', ['init', '-q', dir])
  if (yaml !== undefined) writeFileSync(join(dir, FILE), yaml)
  return dir
}
function resolve(yaml, key, user, { home = join(TEMP, 'home'), dir = repo(yaml) } = {}) {
  const args = user === undefined ? [key] : [key, user]
  const run = spawnSync(process.execPath, [SCRIPT, ...args], { cwd: dir, encoding: 'utf8', env: { ...process.env, HOME: home, USERPROFILE: home } })
  return run.status === 0 ? run.stdout.trimEnd().split('\n') : [`exit ${run.status}`]
}

const KEYS = {
  native_suggestions: ['on', 'off'],
  implementation_route: ['local', 'automation'],
  worker_continuation: ['resume', 'respawn'],
  wip_commit: ['false', 'true'],
  retro_lenses: ['1', '3'],
}
const yamlOf = (key, value) => `${key}: ${value}\n`

for (const [key, [fallback, other]] of Object.entries(KEYS)) {
  test(`${key}: the repository file wins over the user option, which wins over the default`, () => {
    assert.deepEqual(resolve(undefined, key), [`${key}: ${fallback} (default)`])
    assert.deepEqual(resolve(undefined, key, `\${user_config.${key}}`), [`${key}: ${fallback} (default)`])
    assert.deepEqual(resolve(undefined, key, other), [`${key}: ${other} (user option)`])
    assert.deepEqual(resolve(yamlOf(key, fallback), key, other), [`${key}: ${fallback} (${FILE})`])
    assert.deepEqual(resolve(yamlOf(key, other), key, fallback), [`${key}: ${other} (${FILE})`])
  })

  test(`${key}: an invalid value is named and never falls through to the user option`, () => {
    for (const yaml of [`${key}: nope\n`, `${key}:\n`, `${key}: [x]\n`]) {
      const [line, dropped] = resolve(yaml, key, other)
      assert.equal(line, `${key}: ${fallback} (default; ${FILE} is invalid)`)
      assert.match(dropped, new RegExp(`^dropped: ${key}=`))
    }
    const [line, dropped] = resolve(yamlOf(key, other), key, 'nope')
    assert.equal(line, `${key}: ${other} (${FILE})`)
    assert.match(dropped, /from the user option/)
    assert.equal(resolve(undefined, key, 'nope')[0], `${key}: ${fallback} (default)`)
  })
}

test('a file that does not parse drops the repository layer', () => {
  const [line, dropped] = resolve('wip_commit: true\nwip_commit: false\n', 'wip_commit', 'true')
  assert.equal(line, `wip_commit: false (default; ${FILE} is invalid)`)
  assert.match(dropped, /does not parse/)
})

test('only an unquoted boolean is a boolean', () => {
  for (const value of ['"true"', 'yes']) assert.match(resolve(`wip_commit: ${value}\n`, 'wip_commit')[0], /^wip_commit: false \(default; /)
})

test('transcript_scope takes the narrower layer', () => {
  const key = 'transcript_scope'
  assert.deepEqual(resolve('transcript_scope: all\n', key), [`${key}: worktree (user option unset; ${FILE} says all)`])
  assert.deepEqual(resolve('transcript_scope: all\n', key, 'repo'), [`${key}: repo (user option; ${FILE} says all)`])
  assert.deepEqual(resolve('transcript_scope: worktree\n', key, 'all'), [`${key}: worktree (${FILE}; user option says all)`])
  assert.deepEqual(resolve(undefined, key, 'all'), [`${key}: all (user option)`])
  assert.equal(resolve('transcript_scope: wide\n', key, 'all')[0], `${key}: worktree (default; ${FILE} is invalid)`)
  assert.equal(resolve('transcript_scope: all\n', key, 'wide')[0], `${key}: worktree (user option unset; ${FILE} says all)`)
})

test('the repository file is skipped when the git root is or holds the home directory', () => {
  const dir = repo('native_suggestions: off\n')
  for (const home of [dir, join(dir, 'me')]) {
    assert.match(resolve(undefined, 'native_suggestions', undefined, { dir, home })[0], /^native_suggestions: on \(default; repository file skipped/)
  }
})

test('a renamed value names its replacement', () => {
  assert.match(resolve('implementation_route: factory\n', 'implementation_route')[1], /renamed to automation$/)
})

test('an unknown key, or one without a fixed set of values, is a usage error', () => {
  assert.deepEqual(resolve(undefined, 'nope'), ['exit 2'])
  assert.deepEqual(resolve(undefined, 'recall_doc_paths'), ['exit 2'])
})
