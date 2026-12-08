import { test } from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { spawnSync } from 'node:child_process'
import { dirname, join } from 'node:path'
import { fileURLToPath } from 'node:url'
import { decide } from './memory-write-gate.mjs'

const here = dirname(fileURLToPath(import.meta.url))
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
    const path = `/repo/.claude/agent-memory-local/review-${agent}/MEMORY.md`
    assert.equal(decide(call(`review:${agent}`, path)), null, `Write ${agent}`)
    assert.equal(decide(call(`review:${agent}`, path, 'Edit')), null, `Edit ${agent}`)
  }
  assert.equal(
    decide(call('review:ci-log-auditor', 'C:\\repo\\.claude\\agent-memory-local\\review-ci-log-auditor\\notes\\runs.md')),
    null,
    'a Windows path with backslash separators',
  )
})

test('an Edit or Write of a source file by a memory agent is denied', () => {
  for (const agent of MEMORY_AGENTS) {
    assert.match(decide(call(`review:${agent}`, '/repo/src/app.ts', 'Edit')), /denied/, `Edit ${agent}`)
    assert.match(decide(call(`review:${agent}`, '/repo/README.md')), /denied/, `Write ${agent}`)
  }
})

test('a memory agent cannot write into another agent memory directory or escape its own', () => {
  for (const path of [
    '/repo/.claude/agent-memory-local/review-code-reviewer/MEMORY.md',
    '/repo/.claude/agent-memory-local/review-doc-drift-detector/../../../src/app.ts',
    '/repo/.claude/agent-memory-local/review-doc-drift-detector',
    '/repo/.claude/agent-memory/review-doc-drift-detector/MEMORY.md',
    '/repo/.claude/agent-memory-local/review-doc-drift-detector-x/MEMORY.md',
  ]) assert.match(decide(call('review:doc-drift-detector', path)), /denied/, path)
})

test('code-reviewer and security-reviewer may write their findings path', () => {
  for (const agent of ['code-reviewer', 'security-reviewer']) {
    for (const path of [
      `/repo/.work/reviews/feat-21338-x/20261208T220000Z-${agent}.md`,
      `/repo/.work/reviews/feat-21338-x/20261208T220000Z-${agent}-2.md`,
      `/srv/other-worktree/.work/reviews/main/20261208T220000Z-${agent}.md`,
      `C:\\repo\\.work\\reviews\\fix-a.b_c\\20261208T220000Z-${agent}.md`,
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

test('the hook as registered prints a deny decision and stays silent on an allowed write', () => {
  const hook = join(here, 'memory-write-gate.mjs')
  const run = (payload, env = {}) =>
    spawnSync('node', [hook], { input: payload, encoding: 'utf8', env: { ...process.env, ...env } })
  const denied = run(JSON.stringify(call('review:code-reviewer', '/repo/src/app.ts', 'Edit')))
  assert.equal(denied.status, 0)
  const out = JSON.parse(denied.stdout).hookSpecificOutput
  assert.equal(out.hookEventName, 'PreToolUse')
  assert.equal(out.permissionDecision, 'deny')
  assert.match(out.permissionDecisionReason, /agent-memory-local\/review-code-reviewer/)
  const allowed = run(JSON.stringify(call('review:code-reviewer', '/repo/.claude/agent-memory-local/review-code-reviewer/MEMORY.md')))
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
