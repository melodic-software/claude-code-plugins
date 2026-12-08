import { test } from 'node:test'
import assert from 'node:assert/strict'
import { chmodSync, existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { spawnSync } from 'node:child_process'
import { dirname, join } from 'node:path'
import { fileURLToPath } from 'node:url'

const here = dirname(fileURLToPath(import.meta.url))
const hook = join(here, 'agent-brief-check.mjs')
const envelopeSchema = join(here, '..', '..', '..', 'docs', 'contracts', 'hook-telemetry', 'envelope.schema.json')

// The five parts and their wording come from issue #21336, "Desired behavior".
const PART_NAMES = {
  why: /goal and why/,
  done: /done-when check/,
  stop: /when to stop and ask/,
  context: /context it cannot find by reading the repo/,
  return: /shape of its return/,
}

const PIECES = {
  task: 'Audit plugins/session-flow/hooks for unbounded stdin reads.',
  why: 'This matters because a hook that waits on stdin can hang every tool call in a session.',
  context: 'We already ruled out the observer hooks, and the owner decided a 2 s idle bound is the standard.',
  done: 'Done when every .mjs hook in that folder is classified bounded or unbounded with a file:line citation.',
  stop: 'If a file does not parse or you are unsure what counts as a read, stop and ask instead of guessing.',
  return: 'Return a markdown table with one row per file, under 200 words.',
}
const COMPLETE = Object.values(PIECES).join(' ')
const briefWithout = id => Object.entries(PIECES).filter(([key]) => key !== id).map(([, text]) => text).join(' ')

const ONE_LINE = 'Find all API endpoints'

const agentCall = (prompt, extra = {}) => ({
  session_id: 'sess-1',
  tool_use_id: 'toolu_1',
  hook_event_name: 'PreToolUse',
  tool_name: 'Agent',
  tool_input: { description: 'Find endpoints', subagent_type: 'Explore', prompt },
  ...extra,
})

function cleanEnv(extra = {}) {
  const env = {}
  for (const [key, value] of Object.entries(process.env)) {
    if (key.startsWith('CLAUDE_PLUGIN_OPTION_') || key === 'CLAUDE_PROJECT_DIR' || key === 'HOOK_TELEMETRY_SINK') continue
    env[key] = value
  }
  return { ...env, ...extra }
}

function run(input, env = {}) {
  const res = spawnSync(process.execPath, [hook], {
    input: typeof input === 'string' ? input : JSON.stringify(input),
    env: cleanEnv(env),
    encoding: 'utf8',
    timeout: 10000,
  })
  return { status: res.status, stdout: res.stdout, stderr: res.stderr }
}

function contextOf(stdout) {
  const out = JSON.parse(stdout)
  assert.equal(out.hookSpecificOutput.hookEventName, 'PreToolUse')
  return out.hookSpecificOutput.additionalContext
}

function withSink(fn) {
  const dir = mkdtempSync(join(tmpdir(), 'agent-brief-check-'))
  const out = join(dir, 'events.jsonl')
  const sink = join(dir, 'sink.sh')
  writeFileSync(sink, `#!/bin/sh\ncat >> '${out}'\n`)
  chmodSync(sink, 0o755)
  try {
    return fn({ dir, sink, out })
  } finally {
    rmSync(dir, { recursive: true, force: true })
  }
}

function readEvents(file, count) {
  const deadline = Date.now() + 5000
  let lines = []
  while (Date.now() < deadline) {
    lines = existsSync(file) ? readFileSync(file, 'utf8').split('\n').filter(Boolean) : []
    if (lines.length >= count) break
    spawnSync(process.execPath, ['-e', 'setTimeout(() => {}, 50)'])
  }
  return lines.map(line => JSON.parse(line))
}

test('a complete brief adds no context', () => {
  const res = run(agentCall(COMPLETE))
  assert.equal(res.status, 0)
  assert.equal(res.stdout, '')
})

test('a one-line brief names every contract part as missing', () => {
  const res = run(agentCall(ONE_LINE))
  assert.equal(res.status, 0)
  const context = contextOf(res.stdout)
  for (const [id, name] of Object.entries(PART_NAMES)) assert.match(context, name, `names ${id}`)
  assert.match(context, /\/session-flow:orchestrate imperative 2/, 'points at the contract instead of copying it')
})

for (const id of Object.keys(PART_NAMES)) {
  test(`a brief missing only ${id} names that part and no other`, () => {
    const context = contextOf(run(agentCall(briefWithout(id))).stdout)
    for (const [other, name] of Object.entries(PART_NAMES)) {
      if (other === id) assert.match(context, name, `names ${other}`)
      else assert.doesNotMatch(context, name, `does not name ${other}`)
    }
  })
}

test('a non-Agent tool call emits nothing, on stdout or to the telemetry sink', () => {
  withSink(({ dir, sink, out }) => {
    const env = { HOOK_TELEMETRY_SINK: sink, CLAUDE_PROJECT_DIR: dir }
    for (const call of [
      { hook_event_name: 'PreToolUse', tool_name: 'Bash', tool_input: { command: ONE_LINE, prompt: ONE_LINE } },
      { hook_event_name: 'PreToolUse', tool_name: 'Workflow', tool_input: { prompt: ONE_LINE } },
    ]) {
      const res = run(call, env)
      assert.equal(res.status, 0)
      assert.equal(res.stdout, '', call.tool_name)
    }
    assert.equal(run(agentCall(COMPLETE), env).stdout, '')
    const events = readEvents(out, 1)
    assert.equal(events.length, 1, 'only the Agent control call reached the sink')
    assert.equal(events[0].data.verdict, 'complete')
  })
})

test('the hook never returns a deny decision and never exits 2', () => {
  const inputs = [
    agentCall(ONE_LINE),
    agentCall(COMPLETE),
    agentCall(''),
    { hook_event_name: 'PreToolUse', tool_name: 'Agent', tool_input: {} },
    { hook_event_name: 'PreToolUse', tool_name: 'Agent' },
    agentCall(42),
    'not json',
    '',
  ]
  for (const input of inputs) {
    const res = run(input)
    assert.equal(res.status, 0, `exit status for ${JSON.stringify(input)}`)
    if (res.stdout === '') continue
    const out = JSON.parse(res.stdout)
    assert.equal(out.decision, undefined)
    assert.equal(out.hookSpecificOutput.permissionDecision, undefined)
    assert.deepEqual(Object.keys(out.hookSpecificOutput).sort(), ['additionalContext', 'hookEventName'])
  }
})

test('with the user option off, the hook emits nothing', () => {
  withSink(({ dir, sink, out }) => {
    const env = { HOOK_TELEMETRY_SINK: sink, CLAUDE_PROJECT_DIR: dir }
    const off = run(agentCall(ONE_LINE), { ...env, CLAUDE_PLUGIN_OPTION_AGENT_BRIEF_CHECK_ENABLED: 'false' })
    assert.equal(off.status, 0)
    assert.equal(off.stdout, '')
    assert.notEqual(run(agentCall(ONE_LINE), env).stdout, '', 'control: the same call with the option unset adds context')
    assert.equal(readEvents(out, 1).length, 1, 'only the control call reached the sink')
  })
})

test('a repository file set to false turns the hook off unless the user set true', () => {
  withSink(({ dir }) => {
    mkdirSync(join(dir, 'docs', 'conventions'), { recursive: true })
    writeFileSync(join(dir, 'docs', 'conventions', 'session-flow.yaml'), 'agent_brief_check_enabled: false\n')
    const env = { CLAUDE_PROJECT_DIR: dir, HOME: join(tmpdir(), 'agent-brief-check-no-home') }
    assert.equal(run(agentCall(ONE_LINE), env).stdout, '')
    const userOn = run(agentCall(ONE_LINE), { ...env, CLAUDE_PLUGIN_OPTION_AGENT_BRIEF_CHECK_ENABLED: 'true' })
    assert.notEqual(userOn.stdout, '')
  })
})

test('each verdict sends one telemetry envelope naming the missing parts', () => {
  withSink(({ dir, sink, out }) => {
    const env = { HOOK_TELEMETRY_SINK: sink, CLAUDE_PROJECT_DIR: dir }
    run(agentCall(ONE_LINE), env)
    run(agentCall(briefWithout('return')), env)
    const events = readEvents(out, 2)
    assert.equal(events.length, 2)
    const required = JSON.parse(readFileSync(envelopeSchema, 'utf8')).required
    for (const event of events) {
      for (const key of required) assert.ok(key in event, `envelope has ${key}`)
      assert.equal(event.hook, 'agent-brief-check')
      assert.equal(event.hook_event, 'PreToolUse')
      assert.equal(event.status, 'ok')
      assert.equal(event.session_id, 'sess-1')
      assert.equal(event.tool_use_id, 'toolu_1')
      assert.equal(event.data.subagent_type, 'Explore')
      assert.equal(JSON.stringify(event).includes('API endpoints'), false, 'the prompt text never reaches the sink')
    }
    const byChars = Object.fromEntries(events.map(event => [event.data.prompt_chars, event.data]))
    assert.deepEqual(byChars[ONE_LINE.length], { verdict: 'incomplete', missing: ['why', 'done', 'stop', 'context', 'return'], prompt_chars: ONE_LINE.length, subagent_type: 'Explore' })
    assert.deepEqual(byChars[briefWithout('return').length].missing, ['return'])
  })
})
