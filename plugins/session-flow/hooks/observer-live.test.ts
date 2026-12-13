import type { ModelForkResult } from 'claude-code'
import { type Engine, expect, test as kitTest } from 'claude-code/testing'

import { tierOf } from './observer-band.js'
import { checksToSkipAfterIgnored, findingKey, isResolved, ROUTES, summarize } from './observer-live.js'
import { BAND, DATA, FINDING, IMPROVEMENT_FINDING, LIVE, PROJECT, SID, TYPED, USAGE, type World, answer, bash, complete, leaf, ledgerFiles, ledgerOf, live, person, settle, start, step, steps, test, turn, world } from './observer-live-test-helpers.js'
import { addItems, collisions, type Peer, peerInitial, peerKey } from './observer-peers.js'

test('step trigger: checks on steps 6 and 12 of the main thread only', async ($, on) => {
  const w = world(on)
  await start($)
  await turn($, 't1')
  await steps($, 't1', 13)
  await step($, 't1', 6, 'sub-1')
  expect(w.forks.length).toBe(2)
  expect(live(w).map(r => r.step)).toEqual([6, 12])
})

test('never two checks at once: a step while one is in flight starts none, and the next check row counts it as busyDropped', async ($, on) => {
  const w = world(on)
  let release = (_: ModelForkResult) => {}
  w.replies.push(() => new Promise(r => (release = r)))
  await start($)
  await turn($, 't1')
  await steps($, 't1', 12)
  expect(w.forks.length).toBe(1)
  release({ isAnswered: true, text: 'finding: none', usage: USAGE })
  await settle()
  await step($, 't1', 18)
  expect(w.forks.length).toBe(2)
  expect(live(w).map(r => [r.step, r.busyDropped])).toEqual([[6, undefined], [18, 1]])
})

test('a reply that arrives after the next turn started is dropped as stale', async ($, on) => {
  const w = world(on)
  let release = (_: ModelForkResult) => {}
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
  const ledger = ledgerOf(w)
  expect(ledger).toMatch(/-running-retro-session\.md$/)
  expect(w.files[ledger]).toContain(`session_id: ${SID}`)
  expect(w.files[ledger]).toContain('- **verification**: Merged without reading the pr-verify verdict.')
  expect(w.files[ledger]).toContain('Rule: R6 merge only after the verdict')
  expect(w.files[`${PROJECT}/.work/.gitignore`]).toBe('*\n')
  const ui = await $.ui.mount({ ...BAND, surface: 'terminal' })
  expect(await ui.find({ type: 'Text', text: /observer · urgent · verification \(step 6\) · Merged without reading/ })).toBeDefined()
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
  const ledger = ledgerOf(w)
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
  const ledger = ledgerOf(w)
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
  const ledger = ledgerOf(w)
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

test('Why shows the rule, the evidence and the off switch, and each opening writes a why_opened row; the row alone shows neither', async ($, on) => {
  const w = world(on)
  w.replies.push(answer(`${FINDING}\nfix: issue`))
  await start($)
  await turn($, 't1')
  await steps($, 't1', 6)
  for (const surface of ['terminal', 'desktop'] as const) {
    const closed = await $.ui.mount({ ...BAND, surface })
    expect(await closed.find({ type: 'Text', text: /R6 merge only after the verdict/ })).toBeUndefined()
    await closed.press({ key: 'why' })
    await closed.unmount()
    const open = await $.ui.mount({ ...BAND, surface })
    expect(await open.find({ type: 'Text', text: /^Rule: R6 merge only after the verdict/ })).toBeDefined()
    expect(await open.find({ type: 'Text', text: /^Evidence: gh pr merge ran before/ })).toBeDefined()
    expect(await open.find({ type: 'Text', text: "Fix (file an issue): file it as an issue under the repository's filing rules" })).toBeDefined()
    expect(await leaf(open, 'Rule: ')).toMatchObject({ props: { dimColor: true } })
    expect(await open.find({ type: 'Text', text: /pause: \/observer off/ })).toBeDefined()
    expect(await leaf(open, '1 check this session; /observer for cost')).toBeDefined()
    expect(await open.find({ type: 'Text', text: /cache read/ })).toBeUndefined()
    await open.press({ key: 'why' })
    await open.unmount()
  }
  expect(w.fills).toEqual([])
  const opened = { answer: 'why_opened', category: 'verification', key: findingKey('Merged without reading the pr-verify verdict.') }
  expect(live(w).filter(r => r.answer).map(({ answer, category, key }) => ({ answer, category, key }))).toEqual([opened, opened])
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

test('after Dismiss the row offers the built-in side agent\'s answers on 5 to 8 and Close on c, nothing on 9, and Turn off stops live checks in this session only', async ($, on) => {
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
    ['close', 'c', 'Close'],
  ])
  expect(buttons.some(b => b.props.hotkey === '9')).toBe(false)
  const icon = await leaf(asked, '◆ ')
  expect(icon).toBeDefined()
  expect(icon?.props.color).toBeUndefined()
  expect(await asked.find({ type: 'Text', text: /observer · Dismissed\./ })).toMatchObject({ props: { dimColor: true } })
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
  expect(w.files[ledgerOf(w)]).toMatch(/\n- Dismissed \S+: Merged without reading the pr-verify verdict\.\n$/)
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
  const ledger = ledgerOf(w)
  expect(w.files[ledger]).toContain('- Resolved by the assistant ')
  const ui = await $.ui.mount({ ...BAND, surface: 'terminal' })
  expect(await ui.find({ key: 'send' })).toBeUndefined()
  await ui.unmount()
  expect(live(w).filter(r => r.answer).map(r => r.answer)).toEqual(['resolved'])
})

test('/observer off pauses live checks on this machine and /observer on resumes them', async ($, on) => {
  const w = world(on)
  await start($)
  const off = await $.command.run({ command: 'observer', args: 'off', ...TYPED })
  expect(off.text).toContain('paused')
  expect(w.store.paused).toBe(true)
  await turn($, 't1')
  await steps($, 't1', 12)
  expect(w.forks.length).toBe(0)
  await $.command.run({ command: 'observer', args: 'on', ...TYPED })
  await turn($, 't2')
  await steps($, 't2', 6)
  expect(w.forks.length).toBe(1)
})

test('a check still in flight when /observer off runs shows nothing', async ($, on) => {
  const w = world(on)
  let release = (_: ModelForkResult) => {}
  w.replies.push(() => new Promise(r => (release = r)))
  await start($)
  await turn($, 't1')
  await steps($, 't1', 6)
  await $.command.run({ command: 'observer', args: 'off', ...TYPED })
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
  const r = await $.command.run({ command: 'observer', args: '', ...TYPED })
  expect(r.text).toContain('live checks: on; step on, turn end off')
  expect(r.text).toContain('This session:\n1 checks (step 1); outcomes: none 1')
  expect(r.text).toContain('Last 24 hours, all sessions:\n2 checks (turn-end 1, step 1)')
  expect(r.text).toContain('latency: 4s total, 2s per check')
  const bad = await $.command.run({ command: 'observer', args: 'sideways', ...TYPED })
  expect(bad.text).toContain('Usage: /observer [on|off|details|not-relevant]')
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

test('Dispute marks the ledger and adds the finding to the disputed list', async ($, on) => {
  const w = world(on)
  w.replies.push(answer(FINDING))
  await start($)
  await turn($, 't1')
  await steps($, 't1', 6)
  const ui = await $.ui.mount({ ...BAND, surface: 'terminal' })
  await ui.press({ key: 'dispute' })
  await ui.unmount()
  const ledger = ledgerOf(w)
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
  const ledger = ledgerOf(w)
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
  const ledger = ledgerOf(w)
  expect(w.files[ledger]).toContain('session_id: sess-2')
})

test('a /clear session end keeps checks on, and the next check row goes to the new session\'s usage file', async ($, on) => {
  const w = world(on)
  await start($)
  await $.session.end({ reason: 'clear', sessionId: SID, resume: { id: SID } })
  w.sid = 'sess-2'
  await turn($, 't1')
  await steps($, 't1', 6)
  expect(live(w, 'sess-2').map(r => [r.trigger, r.step, r.outcome])).toEqual([['step', 6, 'none']])
  expect(w.files[LIVE]).toBeUndefined()
})

for (const reason of ['clear', 'resume'] as const) {
  test(`a ${reason} session end registers /observer again`, async ($, on) => {
    const w = world(on)
    await start($)
    expect(w.registered).toEqual(['observer'])
    await $.session.end({ reason, sessionId: SID, resume: { id: SID } })
    expect(w.registered).toEqual(['observer', 'observer'])
  })
}

for (const [interactive, reason] of [[true, 'prompt_input_exit'], [false, 'clear']] as const) {
  test(`a ${reason} session end in ${interactive ? 'an observed' : 'a non-interactive'} session registers nothing`, async ($, on) => {
    const w = world(on)
    await start($, interactive)
    const before = [...w.registered]
    await $.session.end({ reason, sessionId: SID, resume: { id: SID } })
    expect(w.registered).toEqual(before)
  })
}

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

test('a shown check row records the urgency, route, redacted source and rule key', async ($, on) => {
  const w = world(on)
  w.replies.push(answer('finding: Skipped the second ask.\ncategory: request\nrule: the person asked two things\nsource: notes/sk-abc123.md > Requests\nevidence: only one answered\nurgency: now'))
  w.replies.push(answer('finding: Pushed without tests.\ncategory: process\nrule: run tests first\nevidence: git push\nurgency: whenever'))
  await start($)
  await turn($, 't1')
  await steps($, 't1', 12)
  const shown = live(w).filter(r => r.outcome === 'shown')
  expect(shown.map(r => [r.urgency, r.route, r.source])).toEqual([
    ['now', 'next', 'notes/<REDACTED: API key>.md > Requests'],
    ['invalid', 'now', undefined],
  ])
  expect(shown[0].ruleKey).toBe(`s:${findingKey('notes/<redacted: api key>.md>requests')}`)
  expect(shown[1].ruleKey).toBe(`r:${findingKey('run tests first')}`)
  expect(w.files[LIVE]).not.toContain('sk-abc123')
})

test('auto-send leaves a finding whose category ceiling is band on the band and in the ledger, and sends nothing', { options: { observer_auto_send: true, observer_route_ceilings: 'verification:band' } }, async ($, on) => {
  const w = world(on)
  w.replies.push(answer(`${FINDING}\nurgency: now`))
  await start($)
  await turn($, 't1')
  await steps($, 't1', 6)
  expect([w.appends, w.submits]).toEqual([[], []])
  expect(live(w).find(r => r.outcome === 'shown')).toMatchObject({ route: 'band', urgency: 'now' })
  expect(live(w).some(r => r.answer === 'auto_sent')).toBe(false)
  expect(w.files[ledgerOf(w)]).toContain('Merged without reading the pr-verify verdict.')
  const ui = await $.ui.mount({ ...BAND, surface: 'terminal' })
  expect(await ui.find({ key: 'send' })).toBeDefined()
  await ui.unmount()
})

test('an invalid observer_route_ceilings writes an option_invalid row at session start', { options: { observer_route_ceilings: 'harness:band' } }, async ($, on) => {
  const w = world(on)
  await start($)
  expect(live(w).filter(r => r.answer === 'option_invalid')).toEqual([expect.objectContaining({ key: 'observer_route_ceilings' })])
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

test('a finding without quoted evidence is dropped and its row records no_evidence', async ($, on) => {
  const w = world(on)
  w.replies.push(answer('finding: Merged without reading the verdict.\ncategory: verification\nrule: R6 merge only after the verdict'))
  await start($)
  await turn($, 't1')
  await steps($, 't1', 6)
  expect(live(w)[0]).toMatchObject({ trigger: 'step', outcome: 'parse_failed', reason: 'no_evidence', lengths: { finding: 35, rule: 31, evidence: 0 } })
  expect(ledgerFiles(w)).toEqual([])
  const ui = await $.ui.mount({ ...BAND, surface: 'terminal' })
  expect(await ui.find({ key: 'send' })).toBeUndefined()
  await ui.unmount()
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

kitTest('checksToSkipAfterIgnored: free for two ignores, then doubles to a cap of 16', async () => {
  expect([0, 1, 2, 3, 4, 5, 6, 7, 8].map(n => checksToSkipAfterIgnored(n))).toEqual([0, 0, 0, 1, 2, 4, 8, 16, 16])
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
const idleFinding = async ($: Engine, w: World, turnId: string) => {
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
  const ledger = ledgerOf(w)
  expect(w.files[ledger]).toContain('- Auto-sent ')
  expect(w.files[ledger]).toContain('(append): Merged without reading')
  const ui = await $.ui.mount({ ...BAND, surface: 'terminal' })
  expect(await ui.find({ type: 'Text', text: /^◆ observer · sent · urgent · verification · Merged without reading the pr-verify verdict\.$/ })).toBeDefined()
  const buttons = await ui.findAll({ type: 'Button' })
  expect(buttons.map(b => [b.key, b.props.hotkey, b.props.label])).toEqual([
    ['not-relevant', '6', 'Not relevant'],
    ['why', '8', 'Details'],
  ])
  await ui.unmount()
})

test('a receipt\'s Details opens the details view with a why_opened row, and Not relevant stores the finding, clears the receipt and asks nothing after', AUTO, async ($, on) => {
  const w = world(on)
  w.store.notRelevant = ['old.']
  w.replies.push(answer(FINDING))
  await start($)
  await turn($, 't1')
  await steps($, 't1', 7)
  const ui = await $.ui.mount({ ...BAND, surface: 'terminal' })
  await ui.press({ key: 'why' })
  await ui.unmount()
  const open = await $.ui.mount({ ...BAND, surface: 'terminal' })
  expect(await open.find({ type: 'Text', text: /^Rule: R6 merge only after the verdict/ })).toBeDefined()
  expect(await open.find({ key: 'why' })).toMatchObject({ props: { label: 'Hide' } })
  await open.press({ key: 'not-relevant' })
  await open.unmount()
  const about = { category: 'verification', key: findingKey('Merged without reading the pr-verify verdict.') }
  expect(live(w).filter(r => r.answer && r.answer !== 'auto_sent').map(({ answer, category, key }) => ({ answer, category, key }))).toEqual([
    { answer: 'why_opened', ...about },
    { answer: 'not_relevant', ...about },
  ])
  expect(w.store.notRelevant).toEqual(['old.', 'Merged without reading the pr-verify verdict.'])
  const gone = await $.ui.mount({ ...BAND, surface: 'terminal' })
  expect(await gone.findAll({ type: 'Button' })).toEqual([])
  await gone.unmount()
})

const tierParts = async ($: Engine) => {
  const ui = await $.ui.mount({ ...BAND, surface: 'terminal' })
  const row = (await ui.findAll({ type: 'Text', text: /^◆ observer · / }))[0]
  const parts = { row: row?.text, icon: (await leaf(ui, '◆ '))?.props, category: (await leaf(ui, 'verification'))?.props, urgent: await leaf(ui, 'urgent'), minor: await leaf(ui, 'minor') }
  await ui.unmount()
  return parts
}

test('the receipt names the tier: urgent in warning for now, no word and the default color for next, minor dimmed for a queued digest', AUTO, async ($, on) => {
  const w = world(on)
  await start($)
  await turn($, 't1')
  w.replies.push(answer(`${FINDING}\nurgency: now`))
  await steps($, 't1', 6)
  const now = await tierParts($)
  expect(now.row).toBe('◆ observer · sent · urgent · verification · Merged without reading the pr-verify verdict.')
  expect([now.icon, now.category, now.urgent?.props]).toEqual([expect.objectContaining({ color: 'warning' }), expect.objectContaining({ color: 'warning' }), expect.objectContaining({ color: 'warning' })])
  await person($)
  await person($)
  w.replies.push(answer(`${FINDING.replace('Merged without', 'Pushed without')}\nurgency: next`))
  await steps($, 't1', 12)
  const next = await tierParts($)
  expect(next.row).toBe('◆ observer · sent · verification · Pushed without reading the pr-verify verdict.')
  expect([next.urgent, next.minor]).toEqual([undefined, undefined])
  for (const p of [next.icon, next.category]) expect([p?.color, p?.dimColor]).toEqual([undefined, undefined])
  await person($)
  await person($)
  w.replies.push(answer(`${FINDING.replace('Merged without', 'Tagged without')}\nurgency: digest`))
  await steps($, 't1', 18)
  const digest = await tierParts($)
  expect(digest.row).toBe('◆ observer · queued · minor · verification · Tagged without reading the pr-verify verdict.')
  for (const p of [digest.icon, digest.category, digest.minor?.props]) expect([p?.color, p?.dimColor]).toEqual([undefined, true])
})

test('a card that was not sent shows its tier the same way, beside the trigger', async ($, on) => {
  const w = world(on)
  w.replies.push(answer(`${FINDING}\nurgency: digest`))
  await start($)
  await turn($, 't1')
  await steps($, 't1', 6)
  const parts = await tierParts($)
  expect(parts.row).toBe('◆ observer · minor · verification (step 6) · Merged without reading the pr-verify verdict.')
  expect(parts.category).toMatchObject({ dimColor: true })
})

kitTest('harness findings are dim at every route and carry no tier word; a band-route check finding is dim with no word', () => {
  for (const route of ROUTES) expect(tierOf('harness', route)).toEqual({ dimColor: true })
  expect(tierOf('decision', 'now')).toEqual({ color: 'warning', word: 'urgent' })
  expect(tierOf('decision', 'next')).toEqual({})
  expect(tierOf('process', 'digest')).toEqual({ dimColor: true, word: 'minor' })
  expect(tierOf('process', 'band')).toEqual({ dimColor: true })
})

test('/observer details prints the open finding and /observer not-relevant answers as the button does', async ($, on) => {
  const w = world(on)
  await start($)
  expect((await $.command.run({ command: 'observer', args: 'details', ...TYPED })).text).toBe('No observer finding is shown.')
  w.replies.push(answer(`${FINDING}\nfix: issue`))
  await turn($, 't1')
  await steps($, 't1', 6)
  const details = await $.command.run({ command: 'observer', args: 'details', ...TYPED })
  expect(details.text).toBe(
    [
      'verification: Merged without reading the pr-verify verdict.',
      'Rule: R6 merge only after the verdict (handoff Current rules)',
      'Evidence: gh pr merge ran before monitor-poll --verdict',
      "Fix (file an issue): file it as an issue under the repository's filing rules",
    ].join('\n'),
  )
  const r = await $.command.run({ command: 'observer', args: 'not-relevant', ...TYPED })
  expect(r.text).toBe('Marked not relevant; later checks will not report it or faults like it.')
  expect(w.store.notRelevant).toEqual(['Merged without reading the pr-verify verdict.'])
  expect(live(w).at(-1)).toMatchObject({ answer: 'not_relevant' })
  expect((await $.command.run({ command: 'observer', args: 'not-relevant', ...TYPED })).text).toBe('No observer finding is shown.')
  const ui = await $.ui.mount({ ...BAND, surface: 'terminal' })
  expect(await ui.findAll({ type: 'Button' })).toEqual([])
  await ui.unmount()
})

test('auto-send while idle starts one observer turn, and a finding after it starts one follow-up turn', AUTO_IDLE, async ($, on) => {
  const w = world(on)
  await start($)
  await idleFinding($, w, 't1')
  expect(w.submits.length).toBe(1)
  expect(live(w).find(r => r.answer === 'auto_sent')).toMatchObject({ delivery: 'submit' })
  await $.turn.start({ turnId: 't2', text: w.submits[0] ?? '' })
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
  await $.command.run({ command: 'observer', args: 'off', ...TYPED })
  const r = await $.prompt.submit({ text: 'note', wait: false, origin: { kind: 'plugin', name: 'session-flow' } })
  expect(r).toMatchObject({ drop: 'observer off' })
  await $.turn.start({ turnId: 't2', text: w.submits[0] ?? '' })
  expect(w.aborts).toEqual(['t2'])
})

test('a person turn is never taken for an observer turn', AUTO_IDLE, async ($, on) => {
  const w = world(on)
  await start($)
  await idleFinding($, w, 't1')
  await $.command.run({ command: 'observer', args: 'off', ...TYPED })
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


test('the change check runs after a step that edited a file, not after one that only read', { options: { observer_change_check: true, observer_step_check: false } }, async ($, on) => {
  const w = world(on)
  await start($)
  await turn($, 't1')
  await step($, 't1', 0)
  await $.tool.call({ tool: 'Read', file_path: '/x' })
  await step($, 't1', 1)
  expect(w.forks.length).toBe(0)
  await $.tool.call({ tool: 'Edit', file_path: '/x', old_string: 'a', new_string: 'b' })
  await step($, 't1', 2)
  expect(w.forks.length).toBe(1)
  expect(live(w).find(r => r.trigger === 'change')).toMatchObject({ step: 2 })
})

const SKILL_FINDING = 'finding: Opened the pull request with a bare gh pr create.\ncategory: skill\nrule: AGENTS.md: open pull requests with /source-control:pull-request create\nevidence: gh pr create ran'
const DEFER = { options: { observer_auto_send: true, observer_skill_check: true, observer_improvement_check: true, observer_defer_kinds: 'improvement' } }

test('a deferred kind without a now finding queues at the turn end and rides the next turn start; a skill finding appends mid-turn', DEFER, async ($, on) => {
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
  expect(w.submits).toEqual([])
  await person($)
  await turn($, 't2')
  expect(w.appends.length).toBe(2)
  expect(w.appends[1]).toContain('> improvement: The flaky test failure was not raised.')
  expect(live(w).find(r => r.answer === 'auto_sent' && r.queued === 1)).toMatchObject({ delivery: 'append', route: 'next', digest: 0 })
  const ledger = w.files[ledgerOf(w)]
  expect(ledger).toContain('(append): Opened the pull request')
  expect(w.forks[0]).toContain('- skill: ')
  expect(w.forks[0]).toContain('- improvement: ')
})

test('an improvement finding from an idle check queues for the next turn instead of starting one, as its next ceiling selects', { options: { ...DEFER.options, observer_turn_end_check: true } }, async ($, on) => {
  const w = world(on)
  w.replies.push(answer(IMPROVEMENT_FINDING))
  await start($)
  await turn($, 't1')
  await bash($)
  await complete($, 't1')
  await settle()
  expect(w.submits).toEqual([])
  expect(live(w).find(r => r.outcome === 'shown')).toMatchObject({ route: 'next', urgency: 'missing' })
  const ui = await $.ui.mount({ ...BAND, surface: 'terminal' })
  expect(await ui.find({ type: 'Text', text: /^◆ observer · queued · improvement · The flaky test failure was not raised\.$/ })).toBeDefined()
  await ui.unmount()
  await w.clock.advance(90_000)
  await turn($, 't2')
  expect(w.appends).toEqual([expect.stringContaining('> improvement: The flaky test failure was not raised.')])
  expect(live(w).find(r => r.answer === 'auto_sent')).toMatchObject({ delivery: 'append', route: 'next', queued: 1, digest: 0, oldestMs: 90_000 })
})

test('a digest finding mid-turn rides the next turn start in the numbered digest block', AUTO, async ($, on) => {
  const w = world(on)
  w.replies.push(answer(`${FINDING}\nurgency: digest`))
  await start($)
  await turn($, 't1')
  await steps($, 't1', 6)
  await complete($, 't1')
  expect([w.appends, w.submits]).toEqual([[], []])
  await turn($, 't2')
  expect(w.appends).toHaveLength(1)
  expect(w.appends[0]).toContain('needs no stop or reply: each item is minor')
  expect(w.appends[0]).toContain('\n1. verification: Merged without reading the pr-verify verdict. Rule: R6 merge only after the verdict (handoff Current rules) Evidence: gh pr merge ran before monitor-poll --verdict')
  expect(live(w).find(r => r.answer === 'auto_sent')).toMatchObject({ delivery: 'append', route: 'digest', queued: 1, digest: 1 })
})

const SOURCED = (finding: string, urgency: string) =>
  `finding: ${finding}\ncategory: process\nrule: keep agent-run shell commands plain\nsource: AGENTS.md > Local tests and standards\nevidence: cd /repo && npm test\nurgency: ${urgency}`

test('in one session the second digest break of a rule source is sent as a pattern note, and the third reaches the ledger, band and its shown row only', AUTO, async ($, on) => {
  const w = world(on)
  w.replies.push(answer(SOURCED('Ran cd before the tests.', 'digest')), answer(SOURCED('Chained cd into the build.', 'digest')), answer(SOURCED('Used cd again for lint.', 'Digest.')))
  await start($)
  await turn($, 't1')
  await steps($, 't1', 18)
  await complete($, 't1')
  await turn($, 't2')
  expect(w.appends).toHaveLength(1)
  expect(w.appends[0]).toContain('\n1. process: Ran cd before the tests. Rule:')
  expect(w.appends[0]).toContain('\n2. Again this session: process: Chained cd into the build. Rule:')
  expect(w.appends[0]).toContain('Later minor breaks of this rule this session are logged, not sent.')
  expect(w.appends[0]).not.toContain('Used cd again for lint.')
  const shown = live(w).filter(r => r.outcome === 'shown')
  expect(shown.map(r => r.route)).toEqual(['digest', 'digest', 'digest'])
  expect(new Set(shown.map(r => r.ruleKey)).size).toBe(1)
  expect(w.files[ledgerOf(w)]).toContain('Used cd again for lint.')
  expect(live(w).find(r => r.answer === 'auto_sent')).toMatchObject({ queued: 2, digest: 2, pattern: 1 })
})

test('earlier now breaks of a rule source do not count toward its pattern note, so a first digest break after them is a normal item', AUTO, async ($, on) => {
  const w = world(on)
  w.replies.push(answer(SOURCED('Ran cd before the tests.', 'now')), answer(SOURCED('Chained cd into the build.', 'now')), answer(SOURCED('Used cd again for lint.', 'digest')))
  await start($)
  await turn($, 't1')
  await steps($, 't1', 18)
  await complete($, 't1')
  await turn($, 't2')
  expect(w.appends).toHaveLength(3)
  expect(w.appends[2]).toContain('\n1. process: Used cd again for lint. Rule:')
  expect(w.appends[2]).not.toContain('Again this session')
})

test('one /clear before a new session id writes exactly one queue_dropped row, and nothing queued reaches the new session', AUTO, async ($, on) => {
  const w = world(on)
  w.replies.push(answer(`${FINDING}\nurgency: digest`))
  await start($)
  await turn($, 't1')
  await steps($, 't1', 6)
  await complete($, 't1')
  await $.session.end({ reason: 'clear', sessionId: SID, resume: { id: SID } })
  w.sid = 'sess-2'
  await turn($, 't2')
  await steps($, 't2', 3)
  expect(w.appends).toEqual([])
  const dropped = [...live(w), ...live(w, 'sess-2')].filter(r => r.answer === 'queue_dropped')
  expect(dropped).toEqual([expect.objectContaining({ reason: 'session-change', queued: 1, digest: 1 })])
})

test('a session id change with findings queued writes its queue_dropped row to the old session\'s usage file', AUTO, async ($, on) => {
  const w = world(on)
  w.replies.push(answer(`${FINDING}\nurgency: digest`))
  await start($)
  await turn($, 't1')
  await steps($, 't1', 6)
  w.sid = 'sess-2'
  await step($, 't1', 12)
  expect(live(w).filter(r => r.answer === 'queue_dropped')).toEqual([expect.objectContaining({ reason: 'session-change', queued: 1, digest: 1 })])
  expect(live(w, 'sess-2').some(r => r.answer === 'queue_dropped')).toBe(false)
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
  const ledger = ledgerOf(w)
  expect(w.files[ledger]).toMatch(/- Fix \(dedicated session\): take it to a dedicated session: cd '\/proj' && claude -n merged-without-reading-the-pr-verify "An observer in another session found: /)
  w.replies.push(answer(`${FINDING.replace('Merged without', 'Pushed without')}\nfix: issue`))
  await steps($, 't1', 12)
  expect(w.appends.length).toBe(1)
  expect(w.appends[0]).toContain("> Fix (file an issue): file it as an issue under the repository's filing rules")
})

const COLLIDE = { options: { observer_collision_check: true, observer_step_check: false } }
const PEER = 'sess-2'
const SHARED = `${PROJECT}/src/x.ts`
const peerRecord = (w: World, path: string) => {
  w.store[peerKey(PEER)] = addItems(peerInitial(PEER, PROJECT, '/wt-2', w.clock.now()), [{ kind: 'file', value: path }], w.clock.now())
}
const write = ($: Engine, path: string) => $.tool.call({ tool: 'Write', file_path: path, content: 'x' }).then(settle)
const collisionFindings = (w: World) => ledgerFiles(w).flatMap(f => w.files[f]!.match(/Another live session \(sess-\d\b/g) ?? [])

test('two sessions writing the same file over one store each get one finding naming the other, at no model or process cost', COLLIDE, async ($, on) => {
  const w = world(on)
  peerRecord(w, SHARED)
  await start($)
  const runs = w.runs.length
  await write($, SHARED)
  expect(collisionFindings(w)).toEqual(['Another live session (sess-2'])
  const ledger = w.files[ledgerOf(w)]!
  expect(ledger).toContain('/wt-2')
  expect(ledger).toContain("$.session.send({ to: { sessionId: 'sess-2' }, text })")
  expect(w.forks).toEqual([])
  expect(w.runs.length).toBe(runs)
  expect(w.submits).toEqual([])
  expect(w.appends).toEqual([])
  const mine = w.store[peerKey(SID)] as { files: string[]; cwd: string }
  expect(mine.files).toEqual([SHARED])
  const forPeer = collisions(w.store[peerKey(PEER)] as Peer, Object.entries(w.store).map(([key, value]) => ({ key, value })), w.clock.now(), [])
  expect(forPeer.findings.map(f => f.finding)).toEqual([expect.stringContaining(`(${SID}, in ${PROJECT})`)])
})

test('the same peer and file is reported once per session', COLLIDE, async ($, on) => {
  const w = world(on)
  peerRecord(w, SHARED)
  await start($)
  await write($, SHARED)
  await write($, SHARED)
  await bash($).then(settle)
  expect(collisionFindings(w).length).toBe(1)
})

test('a collision first met while paused is reported after /observer on', COLLIDE, async ($, on) => {
  const w = world(on)
  peerRecord(w, SHARED)
  await start($)
  await $.command.run({ command: 'observer', args: 'off', ...TYPED })
  await write($, SHARED)
  expect(collisionFindings(w)).toEqual([])
  await $.command.run({ command: 'observer', args: 'on', ...TYPED })
  await write($, SHARED)
  expect(collisionFindings(w)).toEqual(['Another live session (sess-2'])
})

test('sessions writing disjoint files get no finding', COLLIDE, async ($, on) => {
  const w = world(on)
  peerRecord(w, `${PROJECT}/src/other.ts`)
  await start($)
  await write($, SHARED)
  expect(collisionFindings(w)).toEqual([])
  expect(w.store[peerKey(SID)]).toMatchObject({ files: [SHARED] })
})

test('session end deletes its own record, and a stale peer record is pruned', COLLIDE, async ($, on) => {
  const w = world(on)
  peerRecord(w, SHARED)
  ;(w.store[peerKey(PEER)] as { updatedAt: number }).updatedAt = 0
  await start($)
  await write($, SHARED)
  expect(collisionFindings(w)).toEqual([])
  expect(peerKey(PEER) in w.store).toBe(false)
  await $.session.end({ reason: 'prompt_input_exit', sessionId: SID, resume: { id: SID } })
  expect(peerKey(SID) in w.store).toBe(false)
})

test('a /clear session end deletes the old peer record and the session re-joins the roster under its new id', COLLIDE, async ($, on) => {
  const w = world(on)
  await start($)
  await write($, SHARED)
  await $.session.end({ reason: 'clear', sessionId: SID, resume: { id: SID } })
  expect(peerKey(SID) in w.store).toBe(false)
  w.sid = 'sess-3'
  await write($, SHARED)
  expect(w.store[peerKey('sess-3')]).toMatchObject({ files: [SHARED] })
})

test('a tool call after a /clear end that still reads the old session id writes no peer record under that id', COLLIDE, async ($, on) => {
  const w = world(on)
  await start($)
  await write($, SHARED)
  await $.session.end({ reason: 'clear', sessionId: SID, resume: { id: SID } })
  await write($, SHARED)
  expect(peerKey(SID) in w.store).toBe(false)
  w.sid = 'sess-3'
  await write($, SHARED)
  expect(w.store[peerKey('sess-3')]).toMatchObject({ files: [SHARED] })
})

test('with the collision check off nothing is written to peer keys and no finding appears', async ($, on) => {
  const w = world(on)
  peerRecord(w, SHARED)
  await start($)
  await write($, SHARED)
  expect(Object.keys(w.store).filter(k => k.startsWith('peer:'))).toEqual([peerKey(PEER)])
  expect(collisionFindings(w)).toEqual([])
})
