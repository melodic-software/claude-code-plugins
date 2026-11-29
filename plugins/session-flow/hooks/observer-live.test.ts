import { expect, mock, test as kitTest } from 'claude-code/testing'

import { buildPrompt, checksToSkipAfterIgnored, isResolved, parseReply, summarize } from './observer-live.ts'

const ON = { options: { observer_enabled: true } }
const test = (name: string, ...rest: [any] | [any, any]) =>
  rest.length === 1 ? kitTest(name, ON, rest[0]) : kitTest(name, { ...rest[0], options: { ...ON.options, ...rest[0].options } }, rest[1])

const SID = 'sess-1'
const DATA = '/data'
const PROJECT = '/proj'
const TEAM_SCRIPT = '/plugin/lib/observer-team.mjs'
const LIVE = `${DATA}/session-flow-observer/live-${SID}.jsonl`
const LEDGERS = `${PROJECT}/.work/running-retros`
const FINDING = 'finding: Merged without reading the pr-verify verdict.\ncategory: verification\nrule: R6 merge only after the verdict (handoff Current rules)\nevidence: gh pr merge ran before monitor-poll --verdict'
const USAGE = { input_tokens: 10, output_tokens: 5, cache_read_input_tokens: 900, cache_creation_input_tokens: 0 }
const BAND = {
  plugin: 'session-flow',
  component: 'AbovePrompt',
  viewport: { columns: 120, rows: 40 },
  props: { hasSurvey: false, isWorking: false, maxRows: 10, bodyColumns: 120, scroll: { offset: 0, bodyRows: 9 }, view: {} },
} as const

type World = {
  sid: string
  files: Record<string, string>
  store: Record<string, unknown>
  forks: string[]
  replies: (() => Promise<object>)[]
  fills: string[]
  toasts: string[]
  rewrites: string[]
  clock?: any
  runs: (readonly string[])[]
  gitCommonDir?: string
  toplevel?: string
  appends: string[]
  submits: string[]
  aborts: string[]
  appendDeny?: string
  team?: object
  offsets: number[]
  readError?: string
}

const world = (on: any, env: Record<string, string> = {}, hasProcess = true) => {
  const w: World = { sid: SID, files: {}, store: {}, forks: [], replies: [], fills: [], toasts: [], rewrites: [], runs: [], appends: [], submits: [], aborts: [], offsets: [] }
  on('process.run', ($: unknown, e: { argv: readonly string[]; init?: { stdin?: string } }) => {
    if (!hasProcess) throw new Error('process.run is not available on this surface')
    if (e.argv[1] === TEAM_SCRIPT) return { value: { exitCode: 0, stdout: JSON.stringify(w.team ?? { observer: {}, guidance: '', notes: [] }), stderr: '' } }
    w.runs.push(e.argv)
    if (e.argv[0] === 'git' && e.argv.includes('--show-toplevel')) return { value: w.toplevel ? { exitCode: 0, stdout: `${w.toplevel}\n`, stderr: '' } : { exitCode: 128, stdout: '', stderr: 'not a git repository' } }
    if (e.argv[0] === 'git') return { value: w.gitCommonDir ? { exitCode: 0, stdout: `${w.gitCommonDir}\n`, stderr: '' } : { exitCode: 128, stdout: '', stderr: 'not a git repository' } }
    if ((e.argv[2] as string).includes('rmSync')) return { value: { exitCode: 0, stdout: '', stderr: '' } }
    const path = e.argv[3] as string
    w.files[path] = (w.files[path] ?? '') + (e.init?.stdin ?? '')
    return { value: { exitCode: 0, stdout: '', stderr: '' } }
  })
  on('ui.toast', ($: unknown, e: { text: string }) => (w.toasts.push(e.text), { value: undefined }))
  on('command.register', ($: unknown, e: { name: string }) => ({ value: { command: e.name } }))
  on('command.run', () => ({ text: 'beneath' }))
  w.clock = mock.clock(on, { now: 1_791_050_400_000 })
  mock.env(on, env)
  on('session.id', () => ({ value: w.sid }))
  on('process.hookEnv', () => ({ value: { CLAUDE_PLUGIN_DATA: DATA, CLAUDE_PROJECT_DIR: PROJECT, CLAUDE_PLUGIN_ROOT: '/plugin' } }))
  on('fs.exists', ($: unknown, e: { path: string }) => ({ value: e.path in w.files || Object.keys(w.files).some(f => f.startsWith(`${e.path}/`)) }))
  on('fs.read', ($: unknown, e: { path: string; offset?: number; length?: number }) => {
    if (!(e.path in w.files) || e.path === w.readError) throw new Error(`ENOENT: ${e.path}`)
    if (e.offset !== undefined) w.offsets.push(e.offset)
    const from = e.offset ?? 0
    return { value: w.files[e.path]!.slice(from, e.length === undefined ? undefined : from + e.length) }
  })
  on('fs.stat', ($: unknown, e: { path: string }) => {
    if (!(e.path in w.files)) throw new Error(`ENOENT: ${e.path}`)
    return { value: { kind: 'file', size: w.files[e.path]!.length, mtimeMs: 1_791_050_400_000 } }
  })
  on('fs.write', ($: unknown, e: { path: string; text: string }) => {
    if (e.path in w.files) w.rewrites.push(e.path)
    w.files[e.path] = e.text
    return { value: undefined }
  })
  on('fs.list', ($: unknown, e: { path: string }) => ({
    value: Object.keys(w.files)
      .filter(f => f.startsWith(`${e.path}/`) && !f.slice(e.path.length + 1).includes('/'))
      .map(f => ({ name: f.slice(e.path.length + 1), kind: 'file', size: 0, mtimeMs: 1_791_050_400_000, isLink: false })),
  }))
  on('store.get', ($: unknown, e: { key: string }) => ({ value: w.store[e.key] }))
  on('store.set', ($: unknown, e: { key: string; value: unknown }) => ((w.store[e.key] = e.value), { value: undefined }))
  on('model.fork', async ($: unknown, e: { prompt: string }) => {
    w.forks.push(e.prompt)
    const reply = w.replies.shift()
    return { value: reply ? await reply() : { isAnswered: true, text: 'finding: none', usage: USAGE } }
  })
  on('prompt.fill', ($: unknown, e: { text: string }) => (w.fills.push(e.text), { isFilled: true, text: e.text, cursor: e.text.length }))
  on('session.redact', ($: unknown, e: { text: string }) => ({ value: e.text.replace(/sk-[a-z0-9]+/g, '<REDACTED: API key>') }))
  on('ui.invalidate', () => ({ value: undefined }))
  on('session.start', () => ({ cwd: PROJECT }))
  on('session.end', ($: unknown, e: object) => e)
  on('turn.start', ($: unknown, e: { turnId: string }) => ({ turnId: e.turnId }))
  on('turn.complete', () => ({ text: 'done' }))
  on('tool.call', () => ({ result: { stdout: 'ok' }, text: 'ok' }))
  on('prompt.submit', ($: unknown, e: { text: string; origin?: { kind: string } }) => {
    if (e.origin?.kind === 'plugin') w.submits.push(e.text)
    return { text: e.text }
  })
  on('turn.abort', ($: unknown, e: { turnId: string }) => (w.aborts.push(e.turnId), { value: undefined }))
  on('session.append', ($: unknown, e: { message: { content: { text: string }[] } }, next: (e: unknown) => unknown) => {
    if (w.appendDeny !== undefined) return { deny: w.appendDeny }
    w.appends.push(e.message.content[0]?.text ?? '')
    return next(e)
  })
  on('turn.step', async function* ($: unknown, e: { turnId: string; index: number }) {
    return { turnId: e.turnId, index: e.index, answer: 'ok', toolUses: [], stopReason: 'end_turn', usage: null }
  })
  on('ui.render', () => ({ type: 'Text', props: {}, children: ['beneath'] }))
  return w
}

const settle = () => new Promise(r => setTimeout(r, 0))
const start = ($: any, isInteractive = true) => $.session.start({ cwd: PROJECT, surface: isInteractive ? 'terminal' : null, isInteractive })
const turn = ($: any, turnId: string) => $.turn.start({ turnId, prompt: 'go' })
const step = async ($: any, turnId: string, index: number, agentId?: string) => {
  for await (const c of $.turn.step({ turnId, index, model: 'm', messageCount: 1, ...(agentId ? { agentId } : {}) })) void c
  await settle()
}
const steps = async ($: any, turnId: string, upTo: number) => {
  for (let i = 0; i <= upTo; i++) await step($, turnId, i)
}
const complete = async ($: any, turnId: string, extra: object = {}) => {
  await $.turn.complete({ turnId, answer: 'done', durationMs: 1, isAborted: false, reason: 'answer', ...extra })
  await settle()
}
const bash = ($: any) => $.tool.call({ tool: 'Bash', command: 'true' })
const person = ($: any) => $.prompt.submit({ text: 'next', wait: false, origin: { kind: 'composer' } })
const live = (w: World, sid = SID) => (w.files[`${DATA}/session-flow-observer/live-${sid}.jsonl`] ?? '').trim().split('\n').filter(Boolean).map(l => JSON.parse(l))
const ledgerFiles = (w: World) => Object.keys(w.files).filter(f => f.startsWith(`${LEDGERS}/`))
const answer = (text: string) => async () => ({ isAnswered: true, text, usage: USAGE })

test('step trigger: checks on steps 6 and 12 of the main thread only', async ($, on) => {
  const w = world(on)
  await start($)
  await turn($, 't1')
  await steps($, 't1', 13)
  await step($, 't1', 6, 'sub-1')
  expect(w.forks.length).toBe(2)
  expect(live(w).map(r => r.step)).toEqual([6, 12])
})

test('never two checks at once: a step while one is in flight starts none', async ($, on) => {
  const w = world(on)
  let release = (_: object) => {}
  w.replies.push(() => new Promise(r => (release = r)))
  await start($)
  await turn($, 't1')
  await steps($, 't1', 12)
  expect(w.forks.length).toBe(1)
  release({ isAnswered: true, text: 'finding: none', usage: USAGE })
  await settle()
  await step($, 't1', 18)
  expect(w.forks.length).toBe(2)
})

test('a reply that arrives after the next turn started is dropped as stale', async ($, on) => {
  const w = world(on)
  let release = (_: object) => {}
  w.replies.push(() => new Promise(r => (release = r)))
  await start($)
  await turn($, 't1')
  await steps($, 't1', 6)
  await turn($, 't2')
  release({ isAnswered: true, text: FINDING, usage: USAGE })
  await settle()
  expect(live(w).map(r => r.outcome)).toEqual(['stale'])
  expect(ledgerFiles(w)).toEqual([])
})

test('turn-end trigger is off by default', async ($, on) => {
  const w = world(on)
  await start($)
  await turn($, 't1')
  await bash($)
  await complete($, 't1')
  expect(w.forks.length).toBe(0)
})

test('turn-end trigger, when on, checks a tool-using turn and skips one with no tools or an abort', { options: { observer_turn_end_check: true } }, async ($, on) => {
  const w = world(on)
  await start($)
  await turn($, 't1')
  await complete($, 't1')
  await turn($, 't2')
  await bash($)
  await complete($, 't2', { isAborted: true, reason: 'aborted' })
  await turn($, 't3')
  await bash($)
  await complete($, 't3')
  expect(live(w).map(r => [r.trigger, r.turnId])).toEqual([['turn-end', 't3']])
})

test('the step trigger can be switched off', { options: { observer_step_check: false } }, async ($, on) => {
  const w = world(on)
  await start($)
  await turn($, 't1')
  await steps($, 't1', 12)
  expect(w.forks.length).toBe(0)
})

test('a finding lands in a new self-ignored ledger and the band, and Send fills the prompt', async ($, on) => {
  const w = world(on)
  w.replies.push(answer(FINDING))
  await start($)
  await turn($, 't1')
  await steps($, 't1', 6)
  const [ledger] = ledgerFiles(w).filter(f => f.endsWith('.md'))
  expect(ledger).toMatch(/-running-retro-session\.md$/)
  expect(w.files[ledger]).toContain(`session_id: ${SID}`)
  expect(w.files[ledger]).toContain('- **verification**: Merged without reading the pr-verify verdict.')
  expect(w.files[ledger]).toContain('Rule: R6 merge only after the verdict')
  expect(w.files[`${PROJECT}/.work/.gitignore`]).toBe('*\n')
  const ui = await $.ui.mount({ ...BAND, surface: 'terminal' })
  expect(await ui.find({ type: 'Text', text: /observer · verification \(step 6\) · Merged without reading/ })).toBeDefined()
  await ui.press({ key: 'send' })
  expect(w.fills.length).toBe(1)
  expect(w.fills[0]).toContain('> verification: Merged without reading the pr-verify verdict.')
  await ui.unmount()
  const after = await $.ui.mount({ ...BAND, surface: 'terminal' })
  expect(await after.find({ key: 'send' })).toBeUndefined()
  await after.unmount()
})

test('nothing reaches the prompt unless Send is pressed', async ($, on) => {
  const w = world(on)
  w.replies.push(answer(FINDING))
  await start($)
  await turn($, 't1')
  await steps($, 't1', 6)
  const ui = await $.ui.mount({ ...BAND, surface: 'terminal' })
  await ui.press({ key: 'noted' })
  expect(w.fills).toEqual([])
  await ui.unmount()
})

test('a finding seen in an earlier session is not reported again', async ($, on) => {
  const w = world(on)
  w.store.seen = ['merged without reading the pr-verify verdict']
  w.replies.push(answer(FINDING))
  await start($)
  await turn($, 't1')
  await steps($, 't1', 6)
  expect(live(w).map(r => r.outcome)).toEqual(['deduped'])
  expect(ledgerFiles(w).filter(f => f.endsWith('.md'))).toEqual([])
  expect(w.forks[0]).toContain('- merged without reading the pr-verify verdict')
})

test('the ledger and usage file are only appended to, never rewritten, so a checkpoint written alongside survives', async ($, on) => {
  const w = world(on)
  w.replies.push(answer(FINDING), async () => ({ isAnswered: true, text: FINDING.replace('Merged without reading', 'Pushed without reading'), usage: USAGE }))
  await start($)
  await turn($, 't1')
  await steps($, 't1', 6)
  const [ledger] = ledgerFiles(w).filter(f => f.endsWith('.md'))
  w.files[ledger] += '\n## Checkpoint written by running-retro\n'
  await steps($, 't1', 12)
  expect(w.files[ledger]).toContain('## Checkpoint written by running-retro')
  expect(w.files[ledger]).toContain('Pushed without reading')
  expect(w.rewrites).toEqual([])
})

test('Noted records the finding as confirmed and says so', async ($, on) => {
  const w = world(on)
  w.replies.push(answer(FINDING))
  await start($)
  await turn($, 't1')
  await steps($, 't1', 6)
  const ui = await $.ui.mount({ ...BAND, surface: 'terminal' })
  await ui.press({ key: 'noted' })
  await ui.unmount()
  const [ledger] = ledgerFiles(w).filter(f => f.endsWith('.md'))
  expect(w.files[ledger]).toContain('- Confirmed ')
  expect(w.toasts).toEqual(['observer: noted in the running-retro ledger'])
})

test('without process.run, appends fall back to read-and-write, so later findings, usage rows and Noted still land', async ($, on) => {
  const w = world(on, {}, false)
  w.files[LIVE] = ''
  w.replies.push(answer(FINDING), async () => ({ isAnswered: true, text: FINDING.replace('Merged without reading', 'Pushed without reading'), usage: USAGE }))
  await start($)
  await turn($, 't1')
  await steps($, 't1', 12)
  const [ledger] = ledgerFiles(w).filter(f => f.endsWith('.md'))
  expect(w.files[ledger]).toContain('Pushed without reading')
  expect(live(w).map(r => r.outcome)).toEqual(['shown', 'shown'])
  const ui = await $.ui.mount({ ...BAND, surface: 'terminal' })
  await ui.press({ key: 'noted' })
  await ui.unmount()
  expect(w.files[ledger]).toContain('- Confirmed ')
  expect(live(w).at(-1)).toMatchObject({ answer: 'noted' })
  const after = await $.ui.mount({ ...BAND, surface: 'terminal' })
  expect(await after.find({ key: 'noted' })).toBeUndefined()
  await after.unmount()
})

test('Why shows the rule, the evidence and the off switch; the row alone shows neither', async ($, on) => {
  const w = world(on)
  w.replies.push(answer(FINDING))
  await start($)
  await turn($, 't1')
  await steps($, 't1', 6)
  for (const surface of ['terminal', 'desktop'] as const) {
    const closed = await $.ui.mount({ ...BAND, surface })
    expect(await closed.find({ type: 'Text', text: /R6 merge only after the verdict/ })).toBeUndefined()
    await closed.press({ key: 'why' })
    await closed.unmount()
    const open = await $.ui.mount({ ...BAND, surface })
    expect(await open.find({ type: 'Text', text: /R6 merge only after the verdict/ })).toBeDefined()
    expect(await open.find({ type: 'Text', text: /gh pr merge ran before/ })).toBeDefined()
    expect(await open.find({ type: 'Text', text: /pause: \/observer off/ })).toBeDefined()
    expect(await open.find({ type: 'Text', text: /this session: .*cache read/ })).toBeDefined()
    await open.press({ key: 'why' })
    await open.unmount()
  }
  expect(w.fills).toEqual([])
})

test('buttons put Send first and use hotkeys 5 to 9, clear of the built-in side agent\'s 1 to 4 and 0', async ($, on) => {
  const w = world(on)
  w.replies.push(answer(FINDING))
  await start($)
  await turn($, 't1')
  await steps($, 't1', 6)
  const ui = await $.ui.mount({ ...BAND, surface: 'terminal' })
  const buttons = await ui.findAll({ type: 'Button' })
  expect(buttons.map(b => [b.key, b.props.hotkey])).toEqual([
    ['send', '5'],
    ['noted', '6'],
    ['dispute', '7'],
    ['why', '8'],
    ['dismiss', '9'],
  ])
  await ui.unmount()
})

test('after Dismiss the row offers the built-in side agent\'s answers on hotkeys 5 to 9, and Turn off stops live checks in this session only', async ($, on) => {
  const w = world(on)
  w.replies.push(answer(FINDING))
  await start($)
  await turn($, 't1')
  await steps($, 't1', 6)
  const ui = await $.ui.mount({ ...BAND, surface: 'terminal' })
  await ui.press({ key: 'dismiss' })
  await ui.unmount()
  const asked = await $.ui.mount({ ...BAND, surface: 'terminal' })
  const buttons = await asked.findAll({ type: 'Button' })
  expect(buttons.map(b => [b.key, b.props.hotkey, b.props.label])).toEqual([
    ['helpful', '5', 'That was helpful'],
    ['not-relevant', '6', 'Not relevant'],
    ['unclear', '7', "Couldn't understand"],
    ['turn-off', '8', 'Turn off checks'],
    ['close', '9', 'Close'],
  ])
  await asked.press({ key: 'turn-off' })
  await asked.unmount()
  expect(w.store.paused).toBeUndefined()
  expect(live(w).at(-1)).toMatchObject({ answer: 'turned_off' })
  expect(w.toasts.at(-1)).toBe('observer: live checks off for this session (/observer on resumes; /observer off pauses every session)')
  await steps($, 't1', 12)
  expect(w.forks.length).toBe(1)
})

test('Dismiss asks once whether the finding was useful, records the answer, and the question expires', async ($, on) => {
  const w = world(on)
  w.replies.push(answer(FINDING), answer(FINDING.replace('Merged without reading', 'Pushed without reading')))
  await start($)
  await turn($, 't1')
  await steps($, 't1', 6)
  const ui = await $.ui.mount({ ...BAND, surface: 'terminal' })
  await ui.press({ key: 'dismiss' })
  await ui.unmount()
  const asked = await $.ui.mount({ ...BAND, surface: 'terminal' })
  expect(await asked.find({ type: 'Text', text: /observer · Dismissed\./ })).toBeDefined()
  await asked.press({ key: 'helpful' })
  await asked.unmount()
  const gone = await $.ui.mount({ ...BAND, surface: 'terminal' })
  expect(await gone.find({ key: 'helpful' })).toBeUndefined()
  await gone.unmount()
  expect(live(w).filter(r => r.answer).map(r => r.answer)).toEqual(['dismissed', 'helpful'])
  await steps($, 't1', 12)
  const second = await $.ui.mount({ ...BAND, surface: 'terminal' })
  await second.press({ key: 'dismiss' })
  await second.unmount()
  await w.clock.advance(20_000)
  const expired = await $.ui.mount({ ...BAND, surface: 'terminal' })
  expect(await expired.find({ key: 'helpful' })).toBeUndefined()
  await expired.unmount()
})

test('the next check clears a finding the assistant has fixed, and the ledger says so', async ($, on) => {
  const w = world(on)
  w.replies.push(answer(FINDING), answer('finding: none\nresolved: yes'))
  await start($)
  await turn($, 't1')
  await steps($, 't1', 12)
  expect(w.forks[1]).toContain('The person is being shown this earlier finding: "Merged without reading the pr-verify verdict."')
  const [ledger] = ledgerFiles(w).filter(f => f.endsWith('.md'))
  expect(w.files[ledger]).toContain('- Resolved by the assistant ')
  const ui = await $.ui.mount({ ...BAND, surface: 'terminal' })
  expect(await ui.find({ key: 'send' })).toBeUndefined()
  await ui.unmount()
  expect(live(w).filter(r => r.answer).map(r => r.answer)).toEqual(['resolved'])
})

test('/observer off pauses live checks on this machine and /observer on resumes them', async ($, on) => {
  const w = world(on)
  await start($)
  const off = await $.command.run({ command: 'observer', args: 'off' })
  expect(off.text).toContain('paused')
  expect(w.store.paused).toBe(true)
  await turn($, 't1')
  await steps($, 't1', 12)
  expect(w.forks.length).toBe(0)
  await $.command.run({ command: 'observer', args: 'on' })
  await turn($, 't2')
  await steps($, 't2', 6)
  expect(w.forks.length).toBe(1)
})

test('a check still in flight when /observer off runs shows nothing', async ($, on) => {
  const w = world(on)
  let release = (_: object) => {}
  w.replies.push(() => new Promise(r => (release = r)))
  await start($)
  await turn($, 't1')
  await steps($, 't1', 6)
  await $.command.run({ command: 'observer', args: 'off' })
  release({ isAnswered: true, text: FINDING, usage: USAGE })
  await settle()
  expect(ledgerFiles(w).filter(f => f.endsWith('.md'))).toEqual([])
  expect(live(w).filter(r => r.trigger).map(r => r.outcome)).toEqual(['paused'])
})

test('/observer reports this session and the last day from the usage files', async ($, on) => {
  const w = world(on)
  w.files[`${DATA}/session-flow-observer/live-older.jsonl`] = [
    { at: '2026-10-01T00:00:00.000Z', trigger: 'step', outcome: 'none', latencyMs: 9000, usage: USAGE },
    { at: new Date(1_791_050_400_000 - 3_600_000).toISOString(), trigger: 'turn-end', outcome: 'none', latencyMs: 4000, usage: USAGE },
  ]
    .map(r => `${JSON.stringify(r)}\n`)
    .join('')
  await start($)
  await turn($, 't1')
  await steps($, 't1', 6)
  const r = await $.command.run({ command: 'observer', args: '' })
  expect(r.text).toContain('live checks: on; step on, turn end off')
  expect(r.text).toContain('This session:\n1 checks (step 1); outcomes: none 1')
  expect(r.text).toContain('Last 24 hours, all sessions:\n2 checks (turn-end 1, step 1)')
  expect(r.text).toContain('latency: 4s total, 2s per check')
  const bad = await $.command.run({ command: 'observer', args: 'sideways' })
  expect(bad.text).toContain('Usage: /observer [on|off]')
})

kitTest('summarize totals checks, tokens, latency, answers, and flags a cold-cache check', async () => {
  const text = summarize([
    { trigger: 'step', outcome: 'none', latencyMs: 2000, usage: { output_tokens: 100, cache_read_input_tokens: 500_000, cache_creation_input_tokens: 300 } },
    { trigger: 'turn-end', outcome: 'shown', latencyMs: 4000, usage: { output_tokens: 300, cache_read_input_tokens: 100_000, cache_creation_input_tokens: 40_000 } },
    { answer: 'noted' },
  ])
  expect(text).toBe(
    [
      '2 checks (step 1, turn-end 1); outcomes: none 1, shown 1',
      'tokens: 600K cache read, 40K cache written, 400 output; 300K read per check',
      'latency: 6s total, 3s per check; 1 cold-cache check(s)',
      'answers: noted 1',
    ].join('\n'),
  )
  expect(summarize([])).toBe('no checks yet')
  expect(isResolved('finding: none\nResolved: yes')).toBe(true)
  expect(isResolved('finding: none')).toBe(false)
})

test('Dispute marks the ledger and suppresses the finding for good', async ($, on) => {
  const w = world(on)
  w.replies.push(answer(FINDING))
  await start($)
  await turn($, 't1')
  await steps($, 't1', 6)
  const ui = await $.ui.mount({ ...BAND, surface: 'terminal' })
  await ui.press({ key: 'dispute' })
  await ui.unmount()
  const [ledger] = ledgerFiles(w).filter(f => f.endsWith('.md'))
  expect(w.files[ledger]).toContain('- Disputed ')
  expect(w.store.disputed).toEqual(['Merged without reading the pr-verify verdict.'])
})

test('ignored findings back off: the third ignored one skips the next eligible check', async ($, on) => {
  const w = world(on)
  w.store.typedPast = 2
  w.replies.push(answer(FINDING))
  await start($)
  await turn($, 't1')
  await steps($, 't1', 6)
  await person($)
  await person($)
  expect(w.store.typedPast).toBe(3)
  expect(w.store.skip).toBe(1)
  await turn($, 't2')
  await steps($, 't2', 12)
  expect(w.forks.length).toBe(2)
  expect(live(w).filter(r => r.trigger).map(r => [r.turnId, r.step])).toEqual([['t1', 6], ['t2', 12]])
  expect(live(w).filter(r => r.answer).map(r => r.answer)).toEqual(['ignored'])
})

test('a finding is redacted before the ledger write', async ($, on) => {
  const w = world(on)
  w.replies.push(answer(FINDING.replace('gh pr merge ran', 'curl -H sk-abc123 ran')))
  await start($)
  await turn($, 't1')
  await steps($, 't1', 6)
  const [ledger] = ledgerFiles(w).filter(f => f.endsWith('.md'))
  expect(w.files[ledger]).toContain('curl -H <REDACTED: API key> ran')
  expect(w.files[ledger]).not.toContain('sk-abc123')
})

test('after /clear the checks write under the new session id', async ($, on) => {
  const w = world(on)
  await start($)
  w.sid = 'sess-2'
  w.replies.push(answer(FINDING))
  await turn($, 't1')
  await steps($, 't1', 6)
  expect(w.files[`${DATA}/session-flow-observer/live-sess-2.jsonl`]).toBeDefined()
  expect(w.files[LIVE]).toBeUndefined()
  const [ledger] = ledgerFiles(w).filter(f => f.endsWith('.md'))
  expect(w.files[ledger]).toContain('session_id: sess-2')
})

test('each check records its usage', async ($, on) => {
  const w = world(on)
  await start($)
  await turn($, 't1')
  await steps($, 't1', 6)
  expect(live(w)[0]).toMatchObject({ trigger: 'step', turnId: 't1', step: 6, outcome: 'none', usage: USAGE })
})

test('a shown check row records the finding category and key', async ($, on) => {
  const w = world(on)
  w.replies.push(answer('finding: Skipped the second ask.\ncategory: request\nrule: the person asked two things\nevidence: only one answered'))
  await start($)
  await turn($, 't1')
  await steps($, 't1', 6)
  expect(live(w).find(r => (r as { trigger?: string }).trigger === 'step')).toMatchObject({ trigger: 'step', outcome: 'shown', category: 'request', key: '287f34a1' })
})

test('a parse_failed check row records the reason and field lengths, never the reply text', async ($, on) => {
  const w = world(on)
  w.replies.push(answer('finding: x\ncategory: taste\nrule: r'))
  await start($)
  await turn($, 't1')
  await steps($, 't1', 6)
  expect(live(w)[0]).toMatchObject({ trigger: 'step', outcome: 'parse_failed', reason: 'bad_category', lengths: { finding: 1, rule: 1, evidence: 0 } })
  expect(JSON.stringify(live(w)[0])).not.toContain('taste')
})

kitTest('off unless observer_enabled', async ($, on) => {
  const w = world(on)
  await start($)
  await turn($, 't1')
  await steps($, 't1', 6)
  expect(w.forks.length).toBe(0)
})

test('no live checks in a headless run or in the catch-up analysis run', async ($, on) => {
  const w = world(on, { SESSION_FLOW_OBSERVER_ANALYSIS: '1' })
  await start($)
  await turn($, 't1')
  await steps($, 't1', 6)
  await start($, false)
  await steps($, 't1', 12)
  expect(w.forks.length).toBe(0)
})

kitTest('parseReply reads none, a finding, and rejects malformed or overlong replies', async () => {
  expect(parseReply('finding: none')).toEqual({ kind: 'none' })
  expect(parseReply('**finding:** None.')).toEqual({ kind: 'none' })
  const p = parseReply(`\u001b[1m${FINDING}\u001b[0m`)
  expect(p).toMatchObject({ kind: 'finding', value: { category: 'verification', finding: 'Merged without reading the pr-verify verdict.' } })
  expect(parseReply('finding: x\ncategory: taste\nrule: r')).toEqual({ kind: 'unparsable', reason: 'bad_category', lengths: { finding: 1, rule: 1, evidence: 0 } })
  expect(parseReply('finding: x\ncategory: process')).toEqual({ kind: 'unparsable', reason: 'no_rule', lengths: { finding: 1, rule: 0, evidence: 0 } })
  expect(parseReply(`finding: ${'x'.repeat(241)}\ncategory: process\nrule: r`)).toEqual({ kind: 'unparsable', reason: 'field_too_long:finding', lengths: { finding: 241, rule: 1, evidence: 0 } })
  expect(parseReply('no labels here')).toEqual({ kind: 'unparsable', reason: 'no_finding' })
})

kitTest('parseReply cuts an overlong rule or evidence to the cap and keeps the finding', async () => {
  expect(parseReply('finding: x\ncategory: process\nrule: abcdefgh\nevidence: ok', 5)).toEqual({ kind: 'finding', value: { finding: 'x.', category: 'process', rule: 'abcd…', evidence: 'ok' } })
  expect(parseReply('finding: x\ncategory: process\nrule: ok\nevidence: 123456', 5)).toEqual({ kind: 'finding', value: { finding: 'x.', category: 'process', rule: 'ok', evidence: '1234…' } })
  expect(parseReply('finding: x\ncategory: process\nrule: abcde\nevidence: 12345', 5)).toMatchObject({ kind: 'finding', value: { rule: 'abcde', evidence: '12345' } })
  const observedMax = parseReply(`finding: x\ncategory: process\nrule: ${'r'.repeat(340)}\nevidence: ${'e'.repeat(287)}`)
  expect(observedMax).toMatchObject({ kind: 'finding', value: { rule: `${'r'.repeat(239)}…`, evidence: `${'e'.repeat(239)}…` } })
  expect(parseReply('finding: abcdef\ncategory: process\nrule: abcdefgh\nevidence: 123456', 5)).toEqual({ kind: 'unparsable', reason: 'field_too_long:finding', lengths: { finding: 6, rule: 8, evidence: 6 } })
})

kitTest('buildPrompt states the field cap for rule and evidence and keeps the finding at 200', async () => {
  const p = buildPrompt([], [], undefined, [], false, { fieldMax: 120 })
  expect(p).toContain('where it is written, at most 120 characters>')
  expect(p).toContain('the act in this session that breaks it, at most 120 characters>')
  expect(p).toContain('finding: <one sentence of at most 200 characters')
  expect(buildPrompt([], [])).toContain('the act in this session that breaks it, at most 240 characters>')
})

kitTest('parseReply stays linear on a long run of asterisks', async () => {
  const started = Date.now()
  expect(parseReply(`${'*'.repeat(5000)}x\n${'*'.repeat(5000)}`)).toEqual({ kind: 'unparsable', reason: 'no_finding' })
  expect(Date.now() - started).toBeLessThan(1000)
})

kitTest('checksToSkipAfterIgnored: free for two ignores, then doubles to a cap of 16', async () => {
  expect([0, 1, 2, 3, 4, 5, 6, 7, 8].map(checksToSkipAfterIgnored)).toEqual([0, 0, 0, 1, 2, 4, 8, 16, 16])
})

test('each optional kind is asked only when on, and parses', () => {
  const all = buildPrompt([], [], undefined, [], false, { kinds: ['request', 'skill', 'improvement'] })
  expect(all).toContain('- request: part of the person')
  expect(all).toContain("- skill: work was done by hand, or another way, where a listed skill's trigger")
  expect(all).toContain('- improvement: a step ran far longer than it should have')
  expect(all).toContain('instruction | request | skill | improvement>')
  expect(all).toContain('Seven kinds count')
  expect(buildPrompt([], [], undefined, [], false, { kinds: ['skill'] })).toContain('Five kinds count')
  expect(buildPrompt([], [])).not.toContain('- request:')
  expect(buildPrompt([], [])).not.toContain('- skill:')
  expect(buildPrompt([], [])).toContain('Four kinds count')
  for (const kind of ['request', 'skill', 'improvement']) {
    const r = parseReply(`finding: Something went wrong.\ncategory: ${kind}\nrule: a rule\nevidence: an act`)
    expect(r.kind === 'finding' && r.value.category).toBe(kind)
  }
})

test('buildPrompt adds the repository guidance before the person guidance, each capped', () => {
  const p = buildPrompt([], [], undefined, [], false, { repoGuidance: 'Use the skill for pull requests.', guidance: 'Mine.', guidanceMax: 13 })
  expect(p).toContain("The repository's guidance for these checks:\nUse the skill\n")
  expect(p.indexOf("The repository's guidance")).toBeLessThan(p.indexOf("The person's guidance"))
  expect(buildPrompt([], [])).not.toContain("repository's guidance")
})

test('an optional fix line routes the finding; a missing or unknown one means here', () => {
  const base = 'finding: Left the flaky test.\ncategory: improvement\nrule: R\nevidence: E'
  const fix = (text: string) => {
    const r = parseReply(text)
    return r.kind === 'finding' ? r.value.fix : 'unparsed'
  }
  expect(fix(base)).toBeUndefined()
  expect(fix(`${base}\nfix: here`)).toBeUndefined()
  expect(fix(`${base}\nfix: elsewhere`)).toBeUndefined()
  expect(fix(`${base}\nfix: issue`)).toEqual({ route: 'issue', how: "file it as an issue under the repository's filing rules" })
  expect(fix(`${base}\nfix: session`)).toMatchObject({ route: 'session', command: '' })
  expect(buildPrompt([], [])).toContain('"fix: session"')
})

kitTest('buildPrompt lists what was seen and disputed', async () => {
  const p = buildPrompt(['a seen one'], ['a disputed one'])
  expect(p).toContain('- a seen one')
  expect(p).toContain('- a disputed one')
  expect(buildPrompt([], [])).not.toContain('Already reported')
})

test('buildPrompt lists findings marked not relevant and asks for plain words after an unclear one', () => {
  const p = buildPrompt([], [], undefined, ['a not relevant one'], true)
  expect(p).toContain('Not relevant to the person')
  expect(p).toContain('- a not relevant one')
  expect(p).toContain('could not understand an earlier finding')
  expect(buildPrompt([], [])).not.toContain('could not understand')
})

test('Not relevant and Couldn\'t understand shape the next checks', async ($, on) => {
  const w = world(on)
  w.replies.push(answer(FINDING), answer(FINDING.replace('Merged without reading', 'Pushed without reading')))
  await start($)
  await turn($, 't1')
  await steps($, 't1', 6)
  for (const key of ['not-relevant', 'unclear']) {
    const ui = await $.ui.mount({ ...BAND, surface: 'terminal' })
    await ui.press({ key: 'dismiss' })
    await ui.unmount()
    const asked = await $.ui.mount({ ...BAND, surface: 'terminal' })
    await asked.press({ key })
    await asked.unmount()
    if (key === 'not-relevant') await step($, 't1', 12)
  }
  expect(w.store.notRelevant).toEqual(['Merged without reading the pr-verify verdict.'])
  expect(w.store.unclear).toBe(1)
  expect(w.forks[1]).toContain('- Merged without reading the pr-verify verdict.')
  await step($, 't1', 18)
  expect(w.forks[2]).toContain('could not understand an earlier finding')
})

test('the ledger goes to the main checkout when the session runs in a linked worktree', async ($, on) => {
  const w = world(on)
  w.gitCommonDir = '/main/.git'
  w.files['/main/.work/running-retros/.keep'] = ''
  w.replies.push(answer(FINDING))
  await start($)
  await turn($, 't1')
  await steps($, 't1', 6)
  expect(Object.keys(w.files).some(f => /^\/main\/\.work\/running-retros\/.*-running-retro-session\.md$/.test(f))).toBe(true)
  expect(ledgerFiles(w)).toEqual([])
})

test('session start prunes every observer file not written for 30 days', async ($, on) => {
  const w = world(on)
  w.files[`${DATA}/session-flow-observer/live-old.jsonl`] = ''
  await start($)
  await settle()
  const prune = w.runs.find(a => a[0] === 'node' && (a[2] as string).includes('rmSync'))
  expect(prune?.[3]).toBe(`${DATA}/session-flow-observer`)
  expect(Number(prune?.[4])).toBe(1_791_050_400_000 - 30 * 86_400_000)
})

test('the band keeps a blank line above it', async ($, on) => {
  const w = world(on)
  w.replies.push(answer(FINDING))
  await start($)
  await turn($, 't1')
  await steps($, 't1', 6)
  const ui = await $.ui.mount({ ...BAND, surface: 'terminal' })
  const boxes = await ui.findAll({ type: 'Box' })
  expect(boxes.some(b => b.props.marginTop === 1)).toBe(true)
  await ui.unmount()
})

const AUTO = { options: { observer_auto_send: true } }
const AUTO_IDLE = { options: { observer_auto_send: true, observer_turn_end_check: true } }
const idleFinding = async ($: any, w: World, turnId: string) => {
  w.replies.push(answer(FINDING))
  await turn($, turnId)
  await bash($)
  await complete($, turnId)
  await settle()
}

test('auto-send off: a finding reaches neither a reminder nor a prompt', async ($, on) => {
  const w = world(on)
  w.replies.push(answer(FINDING))
  await start($)
  await turn($, 't1')
  await steps($, 't1', 6)
  expect(w.appends).toEqual([])
  expect(w.submits).toEqual([])
  expect(live(w).some(r => r.answer === 'auto_sent')).toBe(false)
})

test('auto-send during a running turn appends the plugin-voice note and starts no turn', AUTO, async ($, on) => {
  const w = world(on)
  w.replies.push(answer(FINDING))
  await start($)
  await turn($, 't1')
  await steps($, 't1', 7)
  expect(w.submits).toEqual([])
  expect(w.appends.length).toBe(1)
  expect(w.appends[0]).toContain("It is not the person's instruction")
  expect(w.appends[0]).toContain('> verification: Merged without reading the pr-verify verdict.')
  expect(w.forks[0]).toContain('sent to the assistant as a note')
  const row = live(w).find(r => r.answer === 'auto_sent')
  expect(row).toMatchObject({ delivery: 'append', stepsLate: 1 })
  const [ledger] = ledgerFiles(w).filter(f => f.endsWith('.md'))
  expect(w.files[ledger]).toContain('- Auto-sent ')
  expect(w.files[ledger]).toContain('(append): Merged without reading')
  const ui = await $.ui.mount({ ...BAND, surface: 'terminal' })
  expect(await ui.find({ key: 'send' })).toBeUndefined()
  expect(await ui.find({ type: 'Text', text: 'sent to Claude' })).toBeDefined()
  expect(await ui.find({ key: 'noted' })).toBeDefined()
  await ui.unmount()
})

test('auto-send while idle starts one observer turn, and a finding after it starts one follow-up turn', AUTO_IDLE, async ($, on) => {
  const w = world(on)
  await start($)
  await idleFinding($, w, 't1')
  expect(w.submits.length).toBe(1)
  expect(live(w).find(r => r.answer === 'auto_sent')).toMatchObject({ delivery: 'submit' })
  await $.turn.start({ turnId: 't2', text: w.submits[0] })
  w.replies.push(answer(FINDING.replace('Merged without reading the pr-verify verdict.', 'Pushed without running the tests.')))
  await bash($)
  await complete($, 't2', { usage: { input_tokens: 1, output_tokens: 2, cache_read_input_tokens: 3, cache_creation_input_tokens: 0, model: 'm' } })
  await settle()
  expect([w.submits.length, w.appends.length]).toEqual([2, 0])
  expect(live(w).filter(r => r.answer === 'auto_sent')[1]).toMatchObject({ delivery: 'submit', held: 1 })
  expect(live(w).find(r => r.observerTurn === 't2')).toMatchObject({ usage: { output_tokens: 2 } })
})

test('/observer off stops an observer turn not yet run', AUTO_IDLE, async ($, on) => {
  const w = world(on)
  await start($)
  await idleFinding($, w, 't1')
  await $.command.run({ command: 'observer', args: 'off' })
  const r = await $.prompt.submit({ text: 'note', wait: false, origin: { kind: 'plugin', name: 'session-flow' } })
  expect(r).toMatchObject({ drop: 'observer off' })
  await $.turn.start({ turnId: 't2', text: w.submits[0] })
  expect(w.aborts).toEqual(['t2'])
})

test('a person turn is never taken for an observer turn', AUTO_IDLE, async ($, on) => {
  const w = world(on)
  await start($)
  await idleFinding($, w, 't1')
  await $.command.run({ command: 'observer', args: 'off' })
  await $.turn.start({ turnId: 't2', text: 'something else' })
  expect(w.aborts).toEqual([])
})

test('a refused append leaves the finding unsent and records the error', AUTO, async ($, on) => {
  const w = world(on)
  w.appendDeny = 'refused by a plugin'
  w.replies.push(answer(FINDING))
  await start($)
  await turn($, 't1')
  await steps($, 't1', 6)
  expect(live(w).find(r => r.answer === 'auto_send_failed')).toMatchObject({ delivery: 'append', error: 'refused by a plugin' })
  const ui = await $.ui.mount({ ...BAND, surface: 'terminal' })
  expect(await ui.find({ key: 'send' })).toBeDefined()
  await ui.unmount()
})

test('a sent finding clears after two prompts without counting as ignored', AUTO, async ($, on) => {
  const w = world(on)
  w.replies.push(answer(FINDING))
  await start($)
  await turn($, 't1')
  await steps($, 't1', 6)
  await person($)
  await person($)
  expect(live(w).some(r => r.answer === 'ignored')).toBe(false)
  expect(w.store.typedPast ?? 0).toBe(0)
  const ui = await $.ui.mount({ ...BAND, surface: 'terminal' })
  expect(await ui.find({ key: 'noted' })).toBeUndefined()
  await ui.unmount()
})


const push = ($: any) => $.tool.call({ tool: 'Bash', command: 'git push origin feat/x' })
const GATE = { options: { observer_gate_check: true } }

test('the gate is off by default: a push runs with no check', async ($, on) => {
  const w = world(on)
  await start($)
  await turn($, 't1')
  const r = await push($)
  expect(w.forks).toEqual([])
  expect(r).not.toHaveProperty('deny')
})

test('the gate refuses a push on a finding with the plugin-voice note, and lets an unchanged retry through as a repeat', GATE, async ($, on) => {
  const w = world(on)
  await start($)
  await turn($, 't1')
  w.replies.push(answer(FINDING))
  const first = await push($)
  expect(first).toMatchObject({ deny: expect.stringContaining("It is not the person's instruction") })
  expect(w.forks[0]).toContain('about to run this command')
  expect(w.forks[0]).toContain('git push origin feat/x')
  w.replies.push(answer(FINDING))
  const retry = await push($)
  expect(retry).not.toHaveProperty('deny')
  const gates = live(w).filter(r => r.trigger === 'gate')
  expect(gates.map(r => [r.outcome, r.repeat ?? false])).toEqual([
    ['refused', false],
    ['allowed_after_refusals', true],
  ])
})

test('with observer_gate_refusals 2 an unchanged retry is refused once more', { options: { observer_gate_check: true, observer_gate_refusals: 2 } }, async ($, on) => {
  const w = world(on)
  await start($)
  await turn($, 't1')
  w.replies.push(answer(FINDING), answer(FINDING))
  expect(await push($)).toHaveProperty('deny')
  expect(await push($)).toHaveProperty('deny')
})

test('the gate lets the command run on no finding, on a fork error, and for a command it does not match', GATE, async ($, on) => {
  const w = world(on)
  await start($)
  await turn($, 't1')
  expect(await push($)).not.toHaveProperty('deny')
  w.replies.push(async () => {
    throw new Error('fork failed')
  })
  expect(await push($)).not.toHaveProperty('deny')
  await bash($)
  expect(w.forks.length).toBe(2)
  expect(live(w).filter(r => r.trigger === 'gate').map(r => r.outcome)).toEqual(['none', 'error'])
})

test('the change check runs after a step that edited a file, not after one that only read', { options: { observer_change_check: true, observer_step_check: false } }, async ($, on) => {
  const w = world(on)
  await start($)
  await turn($, 't1')
  await step($, 't1', 0)
  await $.tool.call({ tool: 'Read', file_path: '/x' })
  await step($, 't1', 1)
  expect(w.forks.length).toBe(0)
  await $.tool.call({ tool: 'Edit', file_path: '/x' })
  await step($, 't1', 2)
  expect(w.forks.length).toBe(1)
  expect(live(w).find(r => r.trigger === 'change')).toMatchObject({ step: 2 })
})

test('a gate finding is redacted before its row and its refusal note', GATE, async ($, on) => {
  const w = world(on)
  await start($)
  await turn($, 't1')
  w.replies.push(answer(FINDING.replace('gh pr merge ran before monitor-poll --verdict', 'pushed with token sk-abc123')))
  const r = await push($)
  expect(JSON.stringify(r)).not.toContain('sk-abc123')
  expect(w.files[LIVE]).not.toContain('sk-abc123')
  expect(JSON.stringify(r)).toContain('<REDACTED: API key>')
})

const HARNESS = { options: { observer_harness_check: true, observer_step_check: false } }
const HOOK_LOG = `${PROJECT}/.observability/claude/sessions/${SID}.jsonl`
const measure = ($: any, tokens: number, percent = 10, rateLimits: object[] = []) => $.session.measure({ context: { tokens, window: 1_000_000, percent }, rateLimits, changed: ['context'] }).then(settle)

test('harness checks read the hook log at turn end and context from session.measure, call no model, and reach the ledger and band with a command in the repository root', HARNESS, async ($, on) => {
  const w = world(on)
  on('session.measure', ($: unknown, e: { changed: string[] }) => ({ changed: e.changed }))
  on('session.info', () => ({ value: { platform: 'wsl' } }))
  w.toplevel = '/repo'
  w.files[HOOK_LOG] = [100, 200, 300, 9000, 9400].map(ms => JSON.stringify({ source: 'envelope', hook: 'merge-guard', duration_ms: ms })).join('\n')
  await start($)
  await turn($, 't1')
  await complete($, 't1')
  expect(w.forks).toEqual([])
  expect(live(w)).toContainEqual(expect.objectContaining({ harness: 'hook-latency' }))
  const ledger = ledgerFiles(w).find(f => f.endsWith('.md'))!
  expect(w.files[ledger]).toContain('(harness)')
  expect(w.files[ledger]).toContain("Fix: profile and speed up the hook in a dedicated session: cd '/repo' && claude -n hook-merge-guard")
  const ui = await $.ui.mount({ ...BAND, surface: 'terminal' })
  expect(await ui.find({ type: 'Text', text: /observer · harness \(hook-latency\) · Hook merge-guard is slow/ })).toBeDefined()
  await ui.unmount()
  await measure($, 600_000, 60)
  expect(live(w)).toContainEqual(expect.objectContaining({ harness: 'context' }))
  expect(w.forks).toEqual([])
})

test('with harness checks off no harness hook reads the log or records a row', async ($, on) => {
  const w = world(on)
  w.files[HOOK_LOG] = [9000, 9000, 9000, 9000, 9000].map(ms => JSON.stringify({ source: 'envelope', hook: 'slow', duration_ms: ms })).join('\n')
  await start($)
  await turn($, 't1')
  await complete($, 't1')
  expect(live(w).some(r => 'harness' in r)).toBe(false)
})

const SKILL_FINDING = 'finding: Opened the pull request with a bare gh pr create.\ncategory: skill\nrule: AGENTS.md: open pull requests with /source-control:pull-request create\nevidence: gh pr create ran'
const IMPROVEMENT_FINDING = 'finding: The flaky test failure was not raised.\ncategory: improvement\nrule: AGENTS.md: fix what you find in place\nevidence: the second run passed and nothing was said'
const DEFER = { options: { observer_auto_send: true, observer_skill_check: true, observer_improvement_check: true, observer_defer_kinds: 'improvement' } }

test('a deferred kind waits for the turn end and goes in one observer turn; a skill finding appends mid-turn', DEFER, async ($, on) => {
  const w = world(on)
  w.replies.push(answer(IMPROVEMENT_FINDING), answer(SKILL_FINDING))
  await start($)
  await turn($, 't1')
  await steps($, 't1', 6)
  expect(w.appends).toEqual([])
  expect(w.submits).toEqual([])
  await steps($, 't1', 12)
  expect(w.appends.length).toBe(1)
  expect(w.appends[0]).toContain('> skill: Opened the pull request')
  await complete($, 't1')
  expect(w.submits.length).toBe(1)
  expect(w.submits[0]).toContain('> improvement: The flaky test failure was not raised.')
  expect(live(w).find(r => r.answer === 'auto_sent' && r.delivery === 'submit')).toMatchObject({ deferred: 1 })
  expect(w.forks[0]).toContain('- skill: ')
  expect(w.forks[0]).toContain('- improvement: ')
})

test('a deferred finding from an idle check is sent at once', { options: { ...DEFER.options, observer_turn_end_check: true } }, async ($, on) => {
  const w = world(on)
  w.replies.push(answer(IMPROVEMENT_FINDING))
  await start($)
  await turn($, 't1')
  await bash($)
  await complete($, 't1')
  await settle()
  expect(w.submits.length).toBe(1)
  expect(live(w).find(r => r.answer === 'auto_sent')).not.toHaveProperty('deferred')
})

test('the default branch team layer adds repository guidance and wins over the user options; an invalid team value is dropped and recorded', { options: { observer_skill_check: false, observer_codify_threshold: 5 } }, async ($, on) => {
  const w = world(on)
  w.team = { observer: { skill_check: true, codify_threshold: -1 }, guidance: 'PRs go through the pull-request skill.', notes: [] }
  await start($)
  await settle()
  await turn($, 't1')
  await steps($, 't1', 6)
  expect(w.forks[0]).toContain("The repository's guidance for these checks:\nPRs go through the pull-request skill.")
  expect(w.forks[0]).toContain('- skill: ')
  expect(live(w).find(r => r.answer === 'option_invalid')).toMatchObject({ key: 'team:codify_threshold' })
})

test('a team file the reader could not parse is recorded with its note, and the user options stand', { options: { observer_skill_check: false } }, async ($, on) => {
  const w = world(on)
  w.team = { observer: {}, guidance: '', notes: ['session-flow.yaml: unterminated flow sequence'] }
  await start($)
  await settle()
  await turn($, 't1')
  await steps($, 't1', 6)
  expect(live(w).find(r => r.answer === 'team_unread')).toMatchObject({ note: 'session-flow.yaml: unterminated flow sequence' })
  expect(live(w).some(r => r.answer === 'option_invalid')).toBe(false)
  expect(w.forks[0]).not.toContain('- skill: ')
})

test('a live finding routed to a session gets a ready command and is never auto-sent; an issue one is sent', AUTO, async ($, on) => {
  const w = world(on)
  w.replies.push(answer(`${FINDING}\nfix: session`))
  await start($)
  await turn($, 't1')
  await steps($, 't1', 6)
  expect(w.appends).toEqual([])
  const [ledger] = ledgerFiles(w).filter(f => f.endsWith('.md'))
  expect(w.files[ledger]).toMatch(/- Fix: take it to a dedicated session: cd '\/proj' && claude -n merged-without-reading-the-pr-verify-ver "An observer in another session found: /)
  w.replies.push(answer(`${FINDING.replace('Merged without', 'Pushed without')}\nfix: issue`))
  await steps($, 't1', 12)
  expect(w.appends.length).toBe(1)
  expect(w.appends[0]).toContain("> Fix: issue: file it as an issue under the repository's filing rules")
})

test('a rule found across sessions past the threshold suggests one codify session, at no model cost', { options: { observer_harness_check: true } }, async ($, on) => {
  const w = world(on)
  const rule = 'R6 merge only after the verdict (handoff Current rules)'
  w.files[`${DATA}/session-flow-observer/live-a.jsonl`] = `${JSON.stringify({ outcome: 'shown', rule })}\n`
  w.files[`${DATA}/session-flow-observer/live-b.jsonl`] = `${JSON.stringify({ outcome: 'shown', rule: `${rule}.` })}\n`
  w.replies.push(answer(FINDING), answer(FINDING.replace('Merged without reading', 'Merged again without reading')))
  await start($)
  await turn($, 't1')
  await steps($, 't1', 6)
  const forks = w.forks.length
  const [ledger] = ledgerFiles(w).filter(f => f.endsWith('.md'))
  expect(w.files[ledger]).toContain('A rule was broken in 3 observer findings across 3 sessions')
  expect(w.files[ledger]).toContain('claude -n codify-r6-merge-only-after-the-verdict-h "/corrections:codify R6 merge only after the verdict (handoff Current rules)"')
  expect(w.store.codified).toEqual([rule])
  expect(live(w).find(r => r.outcome === 'shown')).toMatchObject({ rule })
  expect(w.forks.length).toBe(forks)
  await steps($, 't1', 12)
  expect((w.files[ledger]?.match(/A rule was broken/g) ?? []).length).toBe(1)
})

test('after /clear the codify count reads the ended session as another session', { options: { observer_harness_check: true } }, async ($, on) => {
  const w = world(on)
  const rule = 'R6 merge only after the verdict (handoff Current rules)'
  w.files[`${DATA}/session-flow-observer/live-a.jsonl`] = `${JSON.stringify({ outcome: 'shown', rule })}\n`
  await start($)
  await turn($, 't1')
  w.replies.push(answer(FINDING))
  await steps($, 't1', 6)
  w.sid = 'sess-2'
  await turn($, 't2')
  w.replies.push(answer(FINDING.replace('Merged without reading', 'Merged again without reading')))
  await steps($, 't2', 6)
  const ledgers = ledgerFiles(w).map(f => w.files[f] ?? '').join('\n')
  expect(ledgers).toContain('A rule was broken in 3 observer findings across 3 sessions')
})


test('after /clear the first turn of the new session is not scored as a cache miss, and later harness rows go to the new session\'s file', HARNESS, async ($, on) => {
  const w = world(on)
  on('session.measure', ($: unknown, e: { changed: string[] }) => ({ changed: e.changed }))
  await start($)
  for (const [sid, turnId, cacheWritten, tokens] of [[SID, 't1', 20_000, 100_000], ['sess-2', 't2', 160_000, 110_000], ['sess-2', 't3', 160_000, 120_000]] as const) {
    w.sid = sid
    await turn($, turnId)
    await complete($, turnId, { usage: { input_tokens: 1, output_tokens: 1, cache_read_input_tokens: 1000, cache_creation_input_tokens: cacheWritten } })
    await measure($, tokens)
  }
  expect(live(w).some(r => r.harness === 'cache-miss')).toBe(false)
  expect(live(w, 'sess-2').filter(r => r.harness === 'cache-miss')).toEqual([expect.objectContaining({ cause: 'prefix-change', rewritten: 150_000 })])
})

const TRANSCRIPT = '/transcripts/sess-1.jsonl'
const org = (id: string) => `${JSON.stringify({ type: 'attachment', attachment: { type: 'credential_org', organizationUuid: id } })}\n`
const twoTurns = async ($: any, between: () => void = () => {}) => {
  for (const [turnId, cacheWritten, tokens] of [['t1', 20_000, 100_000], ['t2', 160_000, 110_000]] as const) {
    if (turnId === 't2') between()
    await turn($, turnId)
    await complete($, turnId, { usage: { input_tokens: 1, output_tokens: 1, cache_read_input_tokens: 1000, cache_creation_input_tokens: cacheWritten } })
    await measure($, tokens)
  }
}

test('a rewrite after the transcript names another organization is recorded as an account switch, shown nowhere, and reads only the new tail', HARNESS, async ($, on) => {
  const w = world(on)
  on('session.measure', ($: unknown, e: { changed: string[] }) => ({ changed: e.changed }))
  on('session.info', () => ({ value: { platform: 'wsl', transcriptPath: TRANSCRIPT } }))
  w.files[TRANSCRIPT] = `{"type":"user"}\n${org('org-a-uuid')}`
  await start($)
  await twoTurns($, () => (w.files[TRANSCRIPT] += `${org('org-b-uuid')}{"type":"partial`))
  expect(live(w).filter(r => r.harness === 'cache-miss')).toEqual([expect.objectContaining({ cause: 'account-switch', rewritten: 150_000 })])
  expect(live(w).find(r => r.harness === 'cache-miss')).not.toHaveProperty('finding')
  expect(ledgerFiles(w)).toEqual([])
  expect(w.offsets).toEqual([0, `{"type":"user"}\n${org('org-a-uuid')}`.length])
  expect(Object.values(w.files).join('\n').replace(w.files[TRANSCRIPT]!, '')).not.toContain('org-')
})

for (const [name, info, setup] of [
  ['a denied session.info', { deny: 'privacy' }, () => {}],
  ['a missing transcript', { value: { platform: 'wsl', transcriptPath: TRANSCRIPT } }, () => {}],
  ['a transcript read error', { value: { platform: 'wsl', transcriptPath: TRANSCRIPT } }, (w: World) => ((w.files[TRANSCRIPT] = org('org-a-uuid')), (w.readError = TRANSCRIPT))],
] as const) {
  test(`with ${name} the account signal is unknown: the observer keeps working and the rewrite stays a prefix change`, HARNESS, async ($, on) => {
    const w = world(on)
    on('session.measure', ($: unknown, e: { changed: string[] }) => ({ changed: e.changed }))
    on('session.info', () => info)
    setup(w)
    await start($)
    await twoTurns($)
    expect(live(w).filter(r => r.harness === 'cache-miss')).toEqual([expect.objectContaining({ cause: 'prefix-change', finding: true })])
  })
}

test('a resumed session does not show its context crossing or rate-limit window again', HARNESS, async ($, on) => {
  const w = world(on)
  on('session.measure', ($: unknown, e: { changed: string[] }) => ({ changed: e.changed }))
  const window = (resetsAt: string) => [{ kind: 'five_hour', percentUsed: 85, resetsAt }]
  await start($)
  await measure($, 600_000, 60, window('r1'))
  await start($)
  await measure($, 610_000, 61, window('r1'))
  await measure($, 800_000, 80, window('r2'))
  expect(live(w).filter(r => r.harness === 'context' || r.harness === 'rate-limit').map(r => r.subject)).toEqual(['600000 tokens, 60% of the window', 'five_hour: 85% used, resets r1', '800000 tokens, 80% of the window', 'five_hour: 85% used, resets r2'])
})
