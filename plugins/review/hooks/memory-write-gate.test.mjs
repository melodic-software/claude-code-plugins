import { test } from 'node:test'
import assert from 'node:assert/strict'
import { mkdirSync, mkdtempSync, readFileSync, realpathSync, rmSync, symlinkSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { spawnSync } from 'node:child_process'
import { dirname, join, win32 } from 'node:path'
import { fileURLToPath } from 'node:url'
import { decide as gate } from './memory-write-gate.mjs'

const here = dirname(fileURLToPath(import.meta.url))
const HOME = '/profiles/u'
const MEM = `${HOME}/.claude/agent-memory`
const decide = (payload, opts = {}) => gate(payload, { env: {}, home: HOME, ...opts })
const call = (agent, file_path, tool_name = 'Write') => ({
  ...(agent === undefined ? {} : { agent_type: agent }),
  tool_name,
  tool_input: { file_path },
})

const MEMORY_AGENTS = [
  'architecture-guardian',
  'ci-log-auditor',
  'doc-drift-detector',
  'ecosystem-specialist',
  'code-reviewer',
  'security-reviewer',
]

test('each memory agent may write and edit inside its own memory directory', () => {
  for (const agent of MEMORY_AGENTS) {
    const path = `${MEM}/review-${agent}/MEMORY.md`
    assert.equal(decide(call(`review:${agent}`, path)), null, `Write ${agent}`)
    assert.equal(decide(call(`review:${agent}`, path, 'Edit')), null, `Edit ${agent}`)
  }
})

test('an Edit or Write of a source file by a memory agent is denied', () => {
  for (const agent of MEMORY_AGENTS) {
    assert.match(decide(call(`review:${agent}`, '/repo/src/app.ts', 'Edit')), /denied/, `Edit ${agent}`)
    assert.match(decide(call(`review:${agent}`, '/repo/README.md')), /denied/, `Write ${agent}`)
  }
})

test('a memory agent cannot write into another agent memory directory or escape its own', () => {
  for (const path of [
    `${MEM}/review-code-reviewer/MEMORY.md`,
    `${MEM}/review-doc-drift-detector/../../../settings.json`,
    `${MEM}/review-doc-drift-detector/sub/../MEMORY.md`,
    `${MEM}/review-doc-drift-detector`,
    `${MEM}/review-doc-drift-detector-x/MEMORY.md`,
    `${HOME}/.claude/settings.json`,
    '/repo/.claude/agent-memory/review-doc-drift-detector/MEMORY.md',
    '/repo/.claude/agent-memory-local/review-doc-drift-detector/MEMORY.md',
  ]) assert.match(decide(call('review:doc-drift-detector', path)), /denied/, path)
})

test('the memory directory is under CLAUDE_CONFIG_DIR when it is set and under the home .claude', () => {
  const env = { CLAUDE_CONFIG_DIR: '/cfg' }
  assert.equal(decide(call('review:code-reviewer', '/cfg/agent-memory/review-code-reviewer/MEMORY.md'), { env }), null)
  assert.equal(decide(call('review:code-reviewer', `${MEM}/review-code-reviewer/MEMORY.md`), { env }), null)
  assert.match(decide(call('review:code-reviewer', '/cfg/settings.json'), { env }), /denied/)
  assert.match(decide(call('review:code-reviewer', '/cfg/agent-memory/review-code-reviewer/MEMORY.md')), /denied/)
  assert.match(decide(call('review:code-reviewer', '/relative/agent-memory/review-code-reviewer/MEMORY.md'), { env: { CLAUDE_CONFIG_DIR: 'relative' }, home: '' }), /denied/)
  assert.match(decide(call('review:code-reviewer', `${MEM}/review-code-reviewer/MEMORY.md`), { home: '' }), /denied/)
  assert.match(decide(call('review:code-reviewer', `${HOME}/agent-memory/review-code-reviewer/MEMORY.md`)), /denied/)
  assert.match(decide(call('review:code-reviewer', `${HOME}/.claude/agent-memory/code-reviewer/MEMORY.md`)), /denied/)
  const underCwd = join(process.cwd(), 'rel', 'agent-memory', 'review-code-reviewer', 'MEMORY.md')
  assert.match(decide(call('review:code-reviewer', underCwd), { env: { CLAUDE_CONFIG_DIR: 'rel' }, home: '' }), /denied/, 'a relative root never resolves against the cwd')
})

test('code-reviewer and security-reviewer may write their findings path', () => {
  for (const agent of ['code-reviewer', 'security-reviewer']) {
    for (const path of [
      `/repo/.work/reviews/feat-21338-x/20261208T220000Z-${agent}.md`,
      `/repo/.work/reviews/feat-21338-x/20261208T220000Z-${agent}-2.md`,
      `/srv/other-worktree/.work/reviews/main/20261208T220000Z-${agent}.md`,
    ]) assert.equal(decide(call(`review:${agent}`, path)), null, `${agent} ${path}`)
  }
})

test('a findings-shaped path off the agent contract is denied', () => {
  for (const path of [
    '/repo/.work/reviews/feat-x/20261208T220000Z-security-reviewer.md',
    '/repo/.work/reviews/feat-x/20261208T220000Z-code-reviewer.txt',
    '/repo/.work/reviews/feat-x/../20261208T220000Z-code-reviewer.md',
    '/repo/.work/reviews/20261208T220000Z-code-reviewer.md',
    '/repo/.work/reviews/Feat-X/20261208T220000Z-code-reviewer.md',
    '/repo/src/reviews/feat-x/20261208T220000Z-code-reviewer.md/../../app.ts',
  ]) assert.match(decide(call('review:code-reviewer', path)), /denied/, path)
})

test('a findings-shaped path under a .claude directory is denied, so it cannot become a rule or command', () => {
  for (const path of [
    `${HOME}/.claude/rules/reviews/feat-x/20261208T220000Z-code-reviewer.md`,
    `${HOME}/.claude/commands/reviews/feat-x/20261208T220000Z-code-reviewer.md`,
    '/repo/.claude/rules/reviews/feat-x/20261208T220000Z-code-reviewer.md',
    '/repo/.claude/reviews/feat-x/loosened-check-patterns.json',
  ]) assert.match(decide(call('review:code-reviewer', path)), /denied/, path)
})

test('the other four memory agents have no findings path', () => {
  assert.match(
    decide(call('review:architecture-guardian', '/repo/.work/reviews/feat-x/20261208T220000Z-architecture-guardian.md')),
    /denied/,
  )
  assert.match(
    decide(call('review:ci-log-auditor', '/repo/.work/reviews/feat-x/20261208T220000Z-code-reviewer.md')),
    /denied/,
  )
})

test('code-reviewer may write the loosened-check patterns file its definition names', () => {
  assert.equal(decide(call('review:code-reviewer', '/repo/.work/reviews/feat-x/loosened-check-patterns.json')), null)
  assert.match(
    decide(call('review:security-reviewer', '/repo/.work/reviews/feat-x/loosened-check-patterns.json')),
    /denied/,
  )
})

test('calls outside the six memory agents are unaffected', () => {
  assert.equal(decide(call(undefined, '/repo/src/app.ts', 'Edit')), null, 'main thread, no agent_type')
  assert.equal(decide(call('Explore', '/repo/src/app.ts')), null)
  assert.equal(decide(call('review:brief-reviewer', '/repo/src/app.ts')), null, 'a review agent without memory')
  assert.equal(decide(call('other:code-reviewer', '/repo/src/app.ts')), null, 'another plugin agent of the same name')
  assert.equal(decide(call('code-reviewer', '/repo/src/app.ts')), null, 'a project agent of the same name')
})

test('on Windows, backslash and forward slash both separate path segments', () => {
  const win = { pathApi: win32, home: 'D:\\profiles\\u' }
  assert.equal(
    decide(call('review:ci-log-auditor', 'D:\\profiles\\u\\.claude\\agent-memory\\review-ci-log-auditor\\notes\\runs.md'), win),
    null,
  )
  assert.equal(
    decide(call('review:code-reviewer', 'C:\\repo\\.work\\reviews\\fix-a.b_c\\20261208T220000Z-code-reviewer.md'), win),
    null,
  )
  assert.equal(decide(call('review:ci-log-auditor', 'D:/profiles/u/.claude/agent-memory/review-ci-log-auditor/x.md'), win), null)
  assert.equal(
    decide(call('review:ci-log-auditor', 'E:\\cfg\\agent-memory\\review-ci-log-auditor\\x.md'), { ...win, env: { CLAUDE_CONFIG_DIR: 'E:/cfg' } }),
    null,
  )
  assert.match(decide(call('review:ci-log-auditor', 'C:\\repo\\src\\app.ts'), win), /denied/)
  assert.match(
    decide(call('review:ci-log-auditor', 'D:\\profiles\\u\\.claude\\agent-memory\\review-ci-log-auditor\\..\\..\\..\\src\\app.ts'), win),
    /denied/,
  )
})

const posixOnly = { skip: process.platform === 'win32' }

test('on POSIX a backslash is part of a file name, so a backslash-spelled memory path is denied', posixOnly, () => {
  assert.match(
    decide(call('review:doc-drift-detector', `${HOME}/.claude\\agent-memory\\review-doc-drift-detector\\app.ts`)),
    /denied/,
  )
  assert.match(
    decide(call('review:code-reviewer', '/repo/.work\\reviews\\feat-x\\20261208T220000Z-code-reviewer.md')),
    /denied/,
  )
})

test('a symlink inside the memory directory or the findings directory cannot reach the source tree', posixOnly, t => {
  const repo = realpathSync(mkdtempSync(join(tmpdir(), 'memory-write-gate-')))
  t.after(() => rmSync(repo, { recursive: true, force: true }))
  const memory = join(repo, '.claude', 'agent-memory', 'review-doc-drift-detector')
  const reviews = join(repo, '.work', 'reviews')
  mkdirSync(join(repo, 'src'), { recursive: true })
  mkdirSync(memory, { recursive: true })
  mkdirSync(reviews, { recursive: true })
  writeFileSync(join(repo, 'src', 'app.ts'), 'source\n')
  symlinkSync(join(repo, 'src'), join(memory, 'source'))
  symlinkSync(join(repo, 'src', 'app.ts'), join(memory, 'notes.md'))
  symlinkSync(join(repo, 'src', 'missing.ts'), join(memory, 'dangling.md'))
  symlinkSync(join(repo, 'src'), join(reviews, 'feat-x'))

  const at = { home: repo }
  assert.match(decide(call('review:doc-drift-detector', join(memory, 'source', 'app.ts'), 'Edit'), at), /denied/, 'directory link')
  assert.match(decide(call('review:doc-drift-detector', join(memory, 'source', 'new.ts')), at), /denied/, 'new file under a directory link')
  assert.match(decide(call('review:doc-drift-detector', join(memory, 'notes.md'), 'Edit'), at), /denied/, 'file link')
  assert.match(decide(call('review:doc-drift-detector', join(memory, 'dangling.md')), at), /denied/, 'dangling link')
  assert.match(
    decide(call('review:code-reviewer', join(reviews, 'feat-x', '20261208T220000Z-code-reviewer.md'))),
    /denied/,
    'findings directory link',
  )
  assert.equal(decide(call('review:doc-drift-detector', join(memory, 'MEMORY.md')), at), null, 'a real file in the memory directory')
})

test('a memory directory reached through a linked home .claude directory is still the memory directory', posixOnly, t => {
  const root = realpathSync(mkdtempSync(join(tmpdir(), 'memory-write-gate-')))
  t.after(() => rmSync(root, { recursive: true, force: true }))
  mkdirSync(join(root, 'dotclaude', 'agent-memory', 'review-ci-log-auditor'), { recursive: true })
  mkdirSync(join(root, 'home'))
  symlinkSync(join(root, 'dotclaude'), join(root, 'home', '.claude'))
  const path = join(root, 'home', '.claude', 'agent-memory', 'review-ci-log-auditor', 'MEMORY.md')
  assert.equal(decide(call('review:ci-log-auditor', path), { home: join(root, 'home') }), null)
})

test('the hook as registered prints a deny decision and stays silent on an allowed write', () => {
  const hook = join(here, 'memory-write-gate.mjs')
  const run = (payload, env = {}) =>
    spawnSync('node', [hook], { input: payload, encoding: 'utf8', env: { ...process.env, ...env } })
  const denied = run(JSON.stringify(call('review:code-reviewer', '/repo/src/app.ts', 'Edit')))
  assert.equal(denied.status, 0)
  const out = JSON.parse(denied.stdout).hookSpecificOutput
  assert.equal(out.hookEventName, 'PreToolUse')
  assert.equal(out.permissionDecision, 'deny')
  assert.match(out.permissionDecisionReason, /agent-memory\/review-code-reviewer/)
  const allowed = run(JSON.stringify(call('review:code-reviewer', '/cfg/agent-memory/review-code-reviewer/MEMORY.md')), { CLAUDE_CONFIG_DIR: '/cfg' })
  assert.equal(allowed.status, 0)
  assert.equal(allowed.stdout, '')
  const garbage = run('not json')
  assert.equal(garbage.status, 0)
  assert.equal(garbage.stdout, '')
})

test('a plugin option false does not turn the security guard off', () => {
  const hook = join(here, 'memory-write-gate.mjs')
  const denied = spawnSync('node', [hook], {
    input: JSON.stringify(call('review:security-reviewer', '/repo/src/app.ts')),
    encoding: 'utf8',
    env: { ...process.env, CLAUDE_PLUGIN_OPTION_MEMORY_WRITE_GATE_ENABLED: 'false', CLAUDE_PROJECT_DIR: '' },
  })
  assert.equal(JSON.parse(denied.stdout).hookSpecificOutput.permissionDecision, 'deny')
})

test('hooks.json registers the gate on Write|Edit in exec form', () => {
  const cfg = JSON.parse(readFileSync(join(here, 'hooks.json'), 'utf8'))
  const entry = cfg.hooks.PreToolUse.find(e => e.hooks.some(h => h.args?.[0]?.endsWith('/hooks/memory-write-gate.mjs')))
  assert.equal(entry.matcher, 'Write|Edit')
  assert.equal(entry.hooks[0].command, 'node')
  assert.deepEqual(entry.hooks[0].args, ['${CLAUDE_PLUGIN_ROOT}/hooks/memory-write-gate.mjs'])
})
