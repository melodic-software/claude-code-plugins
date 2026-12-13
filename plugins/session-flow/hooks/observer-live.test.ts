import type { ModelForkResult } from 'claude-code'
import { type Engine, expect, test as kitTest } from 'claude-code/testing'

import { buildPrompt, checksToSkipAfterIgnored, isResolved, parseReply, summarize } from './observer-live.js'
import { BAND, DATA, FINDING, LIVE, PROJECT, SID, TYPED, USAGE, type World, answer, bash, complete, ledgerFiles, ledgerOf, live, person, settle, start, step, steps, test, turn, world } from './observer-live-test-helpers.js'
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

test('never two checks at once: a step while one is in flight starts none', async ($, on) => {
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

kitTest('parseReply drops a finding whose evidence is missing or empty', async () => {
  const dropped = { kind: 'unparsable', reason: 'no_evidence', lengths: { finding: 1, rule: 1, evidence: 0 } }
  expect(parseReply('finding: x\ncategory: process\nrule: r')).toEqual(dropped)
  expect(parseReply('finding: x\ncategory: process\nrule: r\nevidence:')).toEqual(dropped)
  expect(parseReply('finding: x\ncategory: process\nrule: r\nevidence:   ')).toEqual(dropped)
  expect(parseReply('finding: x\ncategory: process\nrule: r\nevidence: ""')).toEqual(dropped)
  expect(parseReply('finding: x\ncategory: process\nrule: r\nevidence: "gh pr merge 12"')).toMatchObject({ kind: 'finding', value: { evidence: 'gh pr merge 12' } })
})

kitTest('parseReply drops a finding whose evidence is only a placeholder', async () => {
  const placeholder = (evidence: string) => parseReply(`finding: x\ncategory: process\nrule: r\nevidence: ${evidence}`)
  for (const evidence of ['none', 'N/A', 'not given.', '-', '...'])
    expect(placeholder(evidence)).toEqual({ kind: 'unparsable', reason: 'no_evidence', lengths: { finding: 1, rule: 1, evidence: evidence.length } })
  expect(placeholder('none of the tests ran')).toMatchObject({ kind: 'finding', value: { evidence: 'none of the tests ran' } })
})

kitTest('parseReply cuts an overlong rule or evidence to the cap and keeps the finding', async () => {
  expect(parseReply('finding: x\ncategory: process\nrule: abcdefgh\nevidence: ok', 5)).toEqual({ kind: 'finding', value: { finding: 'x.', category: 'process', rule: 'abcd…', evidence: 'ok' } })
  expect(parseReply('finding: x\ncategory: process\nrule: ok\nevidence: 123456', 5)).toEqual({ kind: 'finding', value: { finding: 'x.', category: 'process', rule: 'ok', evidence: '1234…' } })
  expect(parseReply('finding: x\ncategory: process\nrule: abcde\nevidence: 12345', 5)).toMatchObject({ kind: 'finding', value: { rule: 'abcde', evidence: '12345' } })
  const observedMax = parseReply(`finding: x\ncategory: process\nrule: ${'r'.repeat(340)}\nevidence: ${'e'.repeat(287)}`)
  expect(observedMax).toMatchObject({ kind: 'finding', value: { rule: `${'r'.repeat(239)}…`, evidence: `${'e'.repeat(239)}…` } })
  expect(parseReply('finding: abcdef\ncategory: process\nrule: abcdefgh\nevidence: 123456', 5)).toEqual({ kind: 'unparsable', reason: 'field_too_long:finding', lengths: { finding: 6, rule: 8, evidence: 6 } })
})

kitTest('buildPrompt states the field cap for rule and evidence and caps the finding at the lower of 200 and that cap', async () => {
  const p = buildPrompt([], [], undefined, [], false, { fieldMax: 120 })
  expect(p).toContain('where it is written, at most 120 characters>')
  expect(p).toContain('that shows the act breaking it, at most 120 characters>')
  expect(p).toContain('finding: <one sentence of at most 120 characters')
  expect(buildPrompt([], [], undefined, [], false, { fieldMax: 300 })).toContain('finding: <one sentence of at most 200 characters')
  expect(buildPrompt([], [])).toContain('finding: <one sentence of at most 200 characters')
  expect(buildPrompt([], [])).toContain('that shows the act breaking it, at most 240 characters>')
})

kitTest('buildPrompt answers none when in doubt and asks for quoted evidence, which a replaced prompt keeps', async () => {
  const p = buildPrompt([], [])
  expect(p).not.toContain('Most checks find nothing')
  expect(p).toContain('When in doubt, answer finding: none.')
  const quote = 'evidence: <the exact text, quoted from this session, that shows the act breaking it, at most 240 characters>\n\nEvery finding needs that quoted evidence; a finding without it is dropped.'
  expect(p).toContain(quote)
  const replaced = buildPrompt([], [], undefined, [], false, { override: 'Report only broken merge rules.' })
  expect(replaced).not.toContain('When in doubt')
  expect(replaced).toContain(quote)
})

kitTest('parseReply stays linear on a long run of asterisks', async () => {
  const started = Date.now()
  expect(parseReply(`${'*'.repeat(5000)}x\n${'*'.repeat(5000)}`)).toEqual({ kind: 'unparsable', reason: 'no_finding' })
  expect(Date.now() - started).toBeLessThan(1000)
})

kitTest('checksToSkipAfterIgnored: free for two ignores, then doubles to a cap of 16', async () => {
  expect([0, 1, 2, 3, 4, 5, 6, 7, 8].map(n => checksToSkipAfterIgnored(n))).toEqual([0, 0, 0, 1, 2, 4, 8, 16, 16])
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


const push = ($: Engine) => $.tool.call({ tool: 'Bash', command: 'git push origin feat/x' })
const GATE = { options: { observer_gate_check: true } }
const GATE_BLOCKING = { options: { observer_gate_check: true, observer_gate_refusals: 1 } }

test('the gate is off by default: a push runs with no check', async ($, on) => {
  const w = world(on)
  await start($)
  await turn($, 't1')
  const r = await push($)
  expect(w.forks).toEqual([])
  expect(r).not.toHaveProperty('deny')
})

test('by default the gate records a finding as observed without blocking or denying the command', GATE, async ($, on) => {
  const w = world(on)
  await start($)
  await turn($, 't1')
  let release = () => {}
  let released = false
  w.replies.push(
    () =>
      new Promise(resolve => {
        release = () => {
          released = true
          resolve({ isAnswered: true, text: FINDING, usage: USAGE })
        }
      }),
  )
  const r = await push($)
  expect(r).not.toHaveProperty('deny')
  await settle()
  expect(w.forks.length).toBe(1)
  expect(released).toBe(false)
  release()
  await settle()
  const gates = live(w).filter(row => row.trigger === 'gate')
  expect(gates.map(row => row.outcome)).toEqual(['observed'])
})

test('with observer_gate_refusals 1 the gate refuses a push on a finding with the plugin-voice note, and lets an unchanged retry through as a repeat', GATE_BLOCKING, async ($, on) => {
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

test('the gate check lists the calls made before the held command in its message with their outcomes, never a later one, and forgets them at the next step', GATE, async ($, on) => {
  const w = world(on)
  await start($)
  await turn($, 't1')
  w.toolUses = [
    { name: 'Read', input: { file_path: '/repo/policies/merging.md' } },
    { name: 'Bash', input: { command: 'git push origin feat/x' } },
    { name: 'Bash', input: { command: 'gh pr view 12 --json state' } },
  ]
  await step($, 't1', 0)
  let release = () => {}
  w.toolResult = e =>
    e.file_path === '/repo/AGENTS.md' ? { deny: 'denied by a rule' }
    : e.command === 'npm test' ? { result: { stdout: '' }, isError: true, text: 'exit 1' }
    : e.tool === 'Grep' ? new Promise<undefined>(r => (release = () => r(undefined)))
    : undefined
  await $.tool.call({ tool: 'Read', file_path: '/repo/policies/merging.md' })
  await $.tool.call({ tool: 'Read', file_path: '/repo/AGENTS.md' })
  await $.tool.call({ tool: 'Bash', command: 'npm test' })
  const held = $.tool.call({ tool: 'Grep', pattern: 'merge' })
  await settle()
  await push($)
  await settle()
  expect(w.forks[0]).toContain('count a call as that step only when it is marked (ok)')
  expect(w.forks[0]).toContain('- Read: /repo/policies/merging.md (ok)\n- Read: /repo/AGENTS.md (failed)\n- Bash: npm test (failed)\n- Grep: merge (pending)\n')
  expect(w.forks[0]).not.toContain('gh pr view 12')
  expect(w.forks[0]).not.toContain('- Bash: git push origin feat/x')
  release()
  await held
  await step($, 't1', 1)
  await push($)
  await settle()
  expect(w.forks[1]).toContain('git push origin feat/x')
  expect(w.forks[1]).not.toContain('the assistant also made these tool calls')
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
  await settle()
  w.replies.push(async () => {
    throw new Error('fork failed')
  })
  expect(await push($)).not.toHaveProperty('deny')
  await settle()
  await bash($)
  expect(w.forks.length).toBe(2)
  expect(live(w).filter(r => r.trigger === 'gate').map(r => r.outcome)).toEqual(['none', 'error'])
})

test('a background gate check isolates its usage row from a session switch', GATE, async ($, on) => {
  const w = world(on)
  await start($)
  await turn($, 't1')
  let release = () => {}
  w.replies.push(
    () =>
      new Promise(resolve => {
        release = () => resolve({ isAnswered: true, text: FINDING, usage: USAGE })
      }),
  )
  await push($)
  await settle()
  w.sid = 'sess-2'
  await turn($, 't2')
  await bash($)
  release()
  await settle()
  expect(live(w, 'sess-1').filter(r => r.trigger === 'gate').map(r => r.outcome)).toEqual(['observed'])
  expect(live(w, 'sess-2').filter(r => r.trigger === 'gate')).toEqual([])
})

test('a background gate check catches internal store failures cleanly and records error', GATE, async ($, on) => {
  const w = world(on)
  Object.defineProperty(w.store, 'seen', {
    get() {
      throw new Error('store read failed')
    },
  })
  await start($)
  await turn($, 't1')
  const res = await push($)
  expect(res).not.toHaveProperty('deny')
  await settle()
  expect(live(w).filter(r => r.trigger === 'gate').map(r => r.outcome)).toEqual(['error'])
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

test('a gate finding is redacted before its row and its refusal note', GATE_BLOCKING, async ($, on) => {
  const w = world(on)
  await start($)
  await turn($, 't1')
  w.replies.push(answer(FINDING.replace('gh pr merge ran before monitor-poll --verdict', 'pushed with token sk-abc123')))
  const r = await push($)
  expect(JSON.stringify(r)).not.toContain('sk-abc123')
  expect(w.files[LIVE]).not.toContain('sk-abc123')
  expect(JSON.stringify(r)).toContain('<REDACTED: API key>')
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
  const ledger = ledgerOf(w)
  expect(w.files[ledger]).toMatch(/- Fix: take it to a dedicated session: cd '\/proj' && claude -n merged-without-reading-the-pr-verify "An observer in another session found: /)
  w.replies.push(answer(`${FINDING.replace('Merged without', 'Pushed without')}\nfix: issue`))
  await steps($, 't1', 12)
  expect(w.appends.length).toBe(1)
  expect(w.appends[0]).toContain("> Fix: issue: file it as an issue under the repository's filing rules")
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

test('with the collision check off nothing is written to peer keys and no finding appears', async ($, on) => {
  const w = world(on)
  peerRecord(w, SHARED)
  await start($)
  await write($, SHARED)
  expect(Object.keys(w.store).filter(k => k.startsWith('peer:'))).toEqual([peerKey(PEER)])
  expect(collisionFindings(w)).toEqual([])
})
