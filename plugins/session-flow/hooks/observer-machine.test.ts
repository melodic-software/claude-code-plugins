import { expect, test } from 'claude-code/testing'

import { AUTO_NOTE, buildPrompt, CATEGORIES, findingKey, ledgerLine, noteFor, summarize, type Finding } from './observer-live.js'
import { initial, readOptions, routeOf, shownFields, step } from './observer-machine.js'

const F: Finding = { finding: 'Merged without the verdict.', category: 'verification', rule: 'R6', evidence: 'gh pr merge ran first' }

test('readOptions gives every default when nothing is set', () => {
  const { options, invalid } = readOptions({})
  expect(invalid).toEqual([])
  expect(options).toMatchObject({
    stepCheck: false,
    turnEndCheck: false,
    stepEvery: 6,
    autoSend: false,
    autoNote: AUTO_NOTE,
    guidance: '',
    checkPrompt: '',
    changeCheck: false,
    changeTools: ['Edit', 'Write', 'NotebookEdit'],
    gateCheck: false,
    gateTimeoutMs: 30_000,
    gateRefusals: 0,
    clearAfterPrompts: 2,
    ignoredFree: 2,
    skipMax: 16,
    guidanceMax: 2000,
  })
  expect(options.gatePattern.test('git push origin feat/x')).toBe(true)
  expect(options.gatePattern.test('gh pr merge 12 --squash')).toBe(true)
  expect(options.gatePattern.test('gh api repos/o/r/issues -X POST -f body=x')).toBe(true)
  expect(options.gatePattern.test('git status')).toBe(false)
  expect(options.gatePattern.test('gh pr view 12')).toBe(false)
})

test('the default gate pattern covers pr ready/edit/close, issue edit/close, release writes and graphql mutations with flags before graphql, and skips their reads and a mutation word in a later command', () => {
  const { gatePattern } = readOptions({}).options
  const outward = [
    'gh pr ready 12',
    'gh pr ready 12 --undo',
    'gh pr edit 12 --add-label do-not-merge',
    'gh pr close 12 --comment superseded',
    'gh issue edit 7 --body-file body.md',
    'gh issue close 7 --reason completed',
    'gh release create v1.2.0 --notes x',
    'gh release edit v1.2.0 --draft=false',
    'gh release delete v1.2.0 --yes',
    'gh release upload v1.2.0 dist.zip',
    `gh api graphql -f query='mutation{resolveReviewThread(input:{threadId:"T"}){thread{id}}}'`,
    `gh api graphql -f query='mutation { a:resolveReviewThread(input:{threadId:"T"}){thread{id}} }'`,
    `gh api graphql -f query='\n  mutation {\n    addComment(input:{subjectId:"S",body:"x"}){clientMutationId}\n  }'`,
    `gh api -H 'GraphQL-Features: x' graphql -f query='mutation{resolveReviewThread(input:{threadId:"T"}){thread{id}}}'`,
    `gh api --hostname example.com graphql -f query='mutation{a}'`,
  ]
  const reads = [
    'gh pr view 12',
    'gh pr list',
    'gh issue view 7',
    'gh release view v1.2.0',
    'gh release list',
    'gh release download v1.2.0',
    `gh api graphql -f query='query{repository(owner:"o",name:"r"){id}}'`,
    `gh api graphql -f query='{viewer{login}}'`,
    `gh api graphql -f query='query{viewer{login}}' -F mutationId=1`,
    `gh api graphql -f query='{viewer{login}}' && echo mutation`,
    `gh api graphql -f query='{viewer{login}}' | grep mutation`,
  ]
  expect(outward.filter(c => !gatePattern.test(c))).toEqual([])
  expect(reads.filter(c => gatePattern.test(c))).toEqual([])
})

test('readOptions takes valid values and falls back, naming each invalid key', () => {
  const { options, invalid } = readOptions({
    observer_auto_send: true,
    observer_step_every: 3,
    observer_change_tools: 'Edit, Write',
    observer_gate_pattern: '(',
    observer_gate_timeout_seconds: -5,
    observer_gate_refusals: 2,
    observer_guidance: 'Watch for skipped skill steps.',
  })
  expect(options.autoSend).toBe(true)
  expect(options.stepEvery).toBe(3)
  expect(options.changeTools).toEqual(['Edit', 'Write'])
  expect(options.gateRefusals).toBe(2)
  expect(options.guidance).toBe('Watch for skipped skill steps.')
  expect(options.gateTimeoutMs).toBe(30_000)
  expect(options.gatePattern.test('git push')).toBe(true)
  expect(invalid.sort()).toEqual(['observer_gate_pattern', 'observer_gate_timeout_seconds'])
})

test('noteFor speaks as the person for Send and as the plugin for auto-send', () => {
  expect(noteFor(F)).toContain('not my instruction')
  const auto = noteFor(F, 'plugin')
  expect(auto.startsWith(AUTO_NOTE)).toBe(true)
  expect(auto).not.toContain('my instruction')
  expect(auto).toContain('> verification: Merged without the verdict.')
  expect(noteFor(F, 'plugin', 'Custom lead:')).toContain('Custom lead:\n> verification')
})

test('ledgerLine writes each kind, with the delivery for auto-sent', () => {
  expect(ledgerLine('confirmed', 'T', F)).toBe('\n- Confirmed T: Merged without the verdict.\n')
  expect(ledgerLine('dismissed', 'T', F)).toBe('\n- Dismissed T: Merged without the verdict.\n')
  expect(ledgerLine('not-relevant', 'T', F)).toBe('\n- Not relevant T: Merged without the verdict.\n')
  expect(ledgerLine('auto-sent', 'T', F, 'append')).toBe('\n- Auto-sent T (append): Merged without the verdict.\n')
})

test('buildPrompt names the widened kinds, adds guidance cut to its limit, and says when findings are sent', () => {
  const plain = buildPrompt([], [])
  expect(plain).toContain("never sees your reply unless the person sends it")
  for (const term of ['skill', 'standard', 'review criteri', 'plugin philosophy', 'code-quality', 'intent and vision']) expect(plain).toContain(term)
  const auto = buildPrompt([], [], undefined, [], false, { autoSend: true, guidance: 'x'.repeat(50), guidanceMax: 10 })
  expect(auto).toContain('sent to the assistant as a note')
  expect(auto).toContain(`The person's guidance for these checks:\n${'x'.repeat(10)}\n`)
  expect(auto).not.toContain('x'.repeat(11))
})

test('buildPrompt replaces only the instructions with an override, keeping the lists and the answer shape', () => {
  const p = buildPrompt(['seen one'], [], undefined, [], false, { override: 'Only flag skipped tests.' })
  expect(p).toContain('Only flag skipped tests.')
  expect(p).not.toContain('Four kinds count')
  expect(p).toContain('- seen one')
  expect(p).toContain('finding: none')
})

test('buildPrompt asks about a held command', () => {
  expect(buildPrompt([], [], undefined, [], false, { heldCommand: 'git push' })).toContain('about to run this command')
})

test('buildPrompt quotes a carried stale finding and asks for it again only if it still holds', () => {
  const p = buildPrompt([], [], undefined, [], false, { carried: F })
  expect(p).toContain('"Merged without the verdict." (rule: R6; evidence: gh pr merge ran first)')
  expect(p).toContain('If it still holds, report it as your finding')
  expect(buildPrompt([], [])).not.toContain('An earlier check found')
})

test('a gate prompt lets the evidence quote the held command, which the transcript does not show', () => {
  expect(buildPrompt([], [], undefined, [], false, { heldCommand: 'git push' })).toContain('breaks a rule or decision; your evidence may quote this command:\n<pending_command>\ngit push\n</pending_command>\n')
  expect(buildPrompt([], [])).not.toContain('may quote this command')
})

test('summarize counts auto-sends and observer turns', () => {
  const rows = [
    { trigger: 'step', outcome: 'shown', latencyMs: 1000, usage: { output_tokens: 1, cache_read_input_tokens: 10, cache_creation_input_tokens: 0 } },
    { answer: 'auto_sent', delivery: 'append' },
    { answer: 'auto_sent', delivery: 'submit' },
    { answer: 'auto_send_failed', delivery: 'append' },
    { observerTurn: 't1', usage: { output_tokens: 2000, cache_read_input_tokens: 5000, cache_creation_input_tokens: 0 } },
  ]
  expect(summarize(rows)).toContain('auto-sent 2 (append 1, submit 1), failed 1; observer turns 1: 5K cache read, 2K output')
})

test('a gate timeout lets the command run and records the timeout', () => {
  const { options } = readOptions({ observer_gate_check: true })
  const s = { ...initial(), on: true }
  const r = step(s, { kind: 'gate-replied', command: 'git push', reply: { isAnswered: false, reason: 'timeout' }, latencyMs: 30_000 }, options)
  expect(r.effects.some(fx => fx.kind === 'deny')).toBe(false)
  expect(r.effects).toContainEqual({ kind: 'record', row: { trigger: 'gate', latencyMs: 30_000, usage: undefined, outcome: 'timeout' } })
})

test('a gate finding under default observer_gate_refusals=0 stays quiet (no deny / tool_use_error) and records observed', () => {
  const { options } = readOptions({ observer_gate_check: true })
  const s = { ...initial(), on: true }
  const r = step(s, { kind: 'gate-replied', command: 'gh pr merge 12 --squash', reply: { isAnswered: true, text: 'finding: Merged early.\ncategory: process\nrule: R6\nevidence: gh pr merge' }, latencyMs: 12 }, options)
  expect(r.effects.some(fx => fx.kind === 'deny')).toBe(false)
  expect(r.effects).toEqual([{ kind: 'record', row: { trigger: 'gate', latencyMs: 12, usage: undefined, outcome: 'observed', finding: 'Merged early.', category: 'process', rule: 'R6', evidence: 'gh pr merge', urgency: 'missing', command: 'gh pr merge 12 --squash' } }])
})

test('an observed gate row names the command on one line, cut to the field limit', () => {
  const { options } = readOptions({ observer_gate_check: true })
  const command = `gh pr create --title T --body "$(cat <<'EOF'\n${'line of body text\n'.repeat(40)}EOF\n)"`
  const r = step({ ...initial(), on: true }, { kind: 'gate-replied', command, reply: { isAnswered: true, text: 'finding: Raw gh pr create.\ncategory: process\nrule: R\nevidence: E' }, latencyMs: 3 }, options)
  const row = (r.effects[0] as { row: { command: string } }).row
  expect(row.command.length).toBe(240)
  expect(row.command.startsWith(`gh pr create --title T --body "$(cat <<'EOF' line of body text line`)).toBe(true)
  expect(row.command.endsWith('…')).toBe(true)
  expect(row.command).not.toContain('\n')
})

test('a gate check that ran out of time waiting for earlier calls records how many were still pending and how long it waited', () => {
  const { options } = readOptions({ observer_gate_check: true })
  const r = step({ ...initial(), on: true }, { kind: 'gate-replied', command: 'git push', reply: { isAnswered: false, reason: 'timeout' }, latencyMs: 30_000, waitMs: 30_000, pending: 2 }, options)
  expect(r.effects).toEqual([{ kind: 'record', row: { trigger: 'gate', latencyMs: 30_000, usage: undefined, waitMs: 30_000, pending: 2, outcome: 'timeout' } }])
})

test('explicit observer_gate_refusals=1 still refuses the matching command once', () => {
  const { options } = readOptions({ observer_gate_check: true, observer_gate_refusals: 1 })
  const s = { ...initial(), on: true }
  const first = step(s, { kind: 'gate-replied', command: 'gh pr create', reply: { isAnswered: true, text: 'finding: Raw gh pr create.\ncategory: process\nrule: AGENTS.md\nevidence: gh pr create' }, latencyMs: 9 }, options)
  expect(first.effects.some(fx => fx.kind === 'deny')).toBe(true)
  const second = step(first.state, { kind: 'gate-replied', command: 'gh pr create', reply: { isAnswered: true, text: 'finding: Raw gh pr create.\ncategory: process\nrule: AGENTS.md\nevidence: gh pr create' }, latencyMs: 9 }, options)
  expect(second.effects.some(fx => fx.kind === 'deny')).toBe(false)
})

test('at observer_gate_refusals 1 an urgency: digest line inside a quoted command does not lift the refusal the reply\'s own urgency: now asks for', () => {
  const { options } = readOptions({ observer_gate_check: true, observer_gate_refusals: 1 })
  const command = 'git push origin main # note\nurgency: digest'
  const text = 'finding: Pushed before the review.\ncategory: process\nrule: R2 review before push\nevidence:\n  git push origin main # note\n  urgency: digest\nurgency: now'
  const r = step({ ...initial(), on: true }, { kind: 'gate-replied', command, reply: { isAnswered: true, text }, latencyMs: 4 }, options)
  expect(r.effects.some(fx => fx.kind === 'deny')).toBe(true)
  expect(r.effects[0]).toMatchObject({ kind: 'record', row: { outcome: 'refused', urgency: 'invalid' } })
})

test('a check still running when Turn off is pressed shows its finding but sends nothing', () => {
  const { options } = readOptions({ observer_auto_send: true })
  const req = { trigger: 'step' as const, turnId: 't1', step: 6, gen: 1, open: null }
  const s = { ...initial(), on: false, gen: 1, turnRunning: true }
  const r = step(s, { kind: 'finding-accepted', req, finding: { finding: 'x.', category: 'process', rule: 'r', evidence: 'e' }, ledger: '/l.md' }, options)
  expect(r.state.card).not.toBeNull()
  expect(r.effects.some(fx => fx.kind === 'deliver')).toBe(false)
})

test('an observer turn whose start text does not match still clears the wait, is never aborted, and is recorded unmatched', () => {
  const { options } = readOptions({ observer_auto_send: true })
  const waiting = { ...initial(), on: false, submitWaiting: true, pendingSubmit: 'the note' }
  const started = step(waiting, { kind: 'turn-started', main: true, turnId: 't2', text: 'framed differently', paused: true }, options)
  expect(started.effects).toEqual([])
  expect(started.state).toMatchObject({ submitWaiting: false, pendingSubmit: null, observerTurnId: 't2', observerTurnMatched: false })
  const done = step({ ...started.state, on: true }, { kind: 'turn-completed', main: true, turnId: 't2', isAborted: false }, options)
  expect(done.state.lastTurnWasObserver).toBe(true)
  expect(done.effects).toContainEqual({ kind: 'record', row: { observerTurn: 't2', matched: false, durationMs: undefined, usage: undefined } })
  const next = step(done.state, { kind: 'turn-started', main: true, turnId: 't3', text: 'person', paused: false }, options)
  expect(next.state.observerTurnId).toBeNull()
})

test('a short person prompt that appears inside the pending note is not taken for the observer turn', () => {
  const { options } = readOptions({ observer_auto_send: true })
  const waiting = { ...initial(), on: false, pendingSubmit: noteFor(F, 'plugin', AUTO_NOTE) }
  const r = step(waiting, { kind: 'turn-started', main: true, turnId: 't2', text: 'continue', paused: true }, options)
  expect(r.effects).toEqual([])
  expect(r.state.observerTurnMatched).toBe(false)
})

test('a session-flow prompt with no observer submit pending is neither dropped nor taken for the observer turn', () => {
  const { options } = readOptions({})
  const r = step({ ...initial(), on: false }, { kind: 'prompt-submitted', ours: true, byPerson: false, typedPast: 0, paused: true }, options)
  expect(r.effects).toEqual([])
  expect(r.state.nextTurnIsObserver).toBe(false)
})

test('the field cap, Send note and feedback-row life are options', () => {
  const { options, invalid } = readOptions({ observer_field_max: 10, observer_send_note: 'Mine:', observer_feedback_seconds: 5 })
  expect(invalid).toEqual([])
  const card = { id: 1, finding: F, ledger: '/l.md', source: 'step 6', route: 'now' as const, promptsSurvived: 0, isOpen: false }
  const sent = step({ ...initial(), on: true, card }, { kind: 'send' }, options)
  expect(sent.effects).toContainEqual({ kind: 'fill', text: noteFor(F, 'person', 'Mine:') })
  const dismissed = step({ ...initial(), on: true, card }, { kind: 'dismiss' }, options)
  expect(dismissed.effects).toContainEqual({ kind: 'after', ms: 5000, event: { kind: 'asked-expired' } })
  const req = { trigger: 'step' as const, turnId: 't1', step: 6, gen: 0, open: null }
  const reply = { isAnswered: true as const, text: 'finding: A finding longer than ten.\ncategory: process\nrule: R1\nevidence: e' }
  const r = step({ ...initial(), on: true }, { kind: 'check-replied', req, reply, paused: false, seen: [], disputed: [] }, options)
  expect(r.effects).toContainEqual({ kind: 'finish', req, outcome: 'parse_failed', detail: { reason: 'field_too_long:finding', lengths: { finding: 26, rule: 2, evidence: 1 } } })
  expect(readOptions({ observer_field_max: 0 }).invalid).toEqual(['observer_field_max'])
})

test('a dispute keeps at most observer_list_max remembered findings, newest last', () => {
  const { options } = readOptions({ observer_list_max: 2, observer_keep_days: 7 })
  expect(options.keepDays).toBe(7)
  const card = { id: 1, finding: F, ledger: '/l.md', source: 'step 6', route: 'now' as const, promptsSurvived: 0, isOpen: false }
  const r = step({ ...initial(), on: true, card }, { kind: 'dispute', disputed: ['Old one.', 'Older two.'] }, options)
  expect(r.effects).toContainEqual({ kind: 'store', key: 'disputed', value: ['Older two.', 'Merged without the verdict.'] })
})

test('a failed submission clears the observer-turn marker so the next person turn is not aborted', () => {
  const { options } = readOptions({ observer_auto_send: true })
  const accepted = step({ ...initial(), on: true, submitWaiting: true, pendingSubmit: 'the note' }, { kind: 'prompt-submitted', ours: true, byPerson: false, typedPast: 0, paused: false }, options)
  expect(accepted.state.nextTurnIsObserver).toBe(true)
  const failed = step({ ...accepted.state, on: false }, { kind: 'delivered', cardId: 0, delivery: 'submit', chars: 1, error: 'rejected', about: { category: F.category, key: findingKey(F.finding) } }, options)
  expect(failed.state.nextTurnIsObserver).toBe(false)
  const next = step(failed.state, { kind: 'turn-started', main: true, turnId: 't2', text: 'fix the build', paused: true }, options)
  expect(next.effects).toEqual([])
  expect(next.state.observerTurnId).toBeNull()
})

test('the round-two options default off, take valid values and reject unknown deferred kinds', () => {
  expect(readOptions({}).options).toMatchObject({ skillCheck: false, improvementCheck: false, deferKinds: [], codifyThreshold: 3 })
  const ok = readOptions({ observer_skill_check: true, observer_defer_kinds: ' improvement, skill ', observer_codify_threshold: 0 })
  expect(ok.invalid).toEqual([])
  expect(ok.options).toMatchObject({ skillCheck: true, deferKinds: ['improvement', 'skill'], codifyThreshold: 0 })
  const bad = readOptions({ observer_defer_kinds: 'improvement,taste' })
  expect(bad.invalid).toEqual(['observer_defer_kinds'])
  expect(bad.options.deferKinds).toEqual([])
})

test('a deferred finding mid-turn is held, sent once at the turn end, and dropped by /observer off', () => {
  const o = readOptions({ observer_auto_send: true, observer_defer_kinds: 'process' }).options
  const req = { trigger: 'step' as const, turnId: 't1', step: 6, gen: 1, open: null }
  let s = step(initial(), { kind: 'session-started' }, o).state
  s = step(s, { kind: 'turn-started', main: true, turnId: 't1', text: '', paused: false }, o).state
  const held = step(s, { kind: 'finding-accepted', req, finding: { ...F, category: 'process' }, ledger: '/l.md' }, o)
  expect(held.effects.some(fx => fx.kind === 'deliver')).toBe(false)
  expect(held.state.deferred).toHaveLength(1)
  const end = step(held.state, { kind: 'turn-completed', main: true, turnId: 't1', isAborted: false }, o)
  expect(end.effects.filter(fx => fx.kind === 'deliver')).toEqual([expect.objectContaining({ delivery: 'submit', deferred: 1 })])
  expect(end.state).toMatchObject({ deferred: [], submitWaiting: true })
  const off = step(held.state, { kind: 'command', arg: 'off' }, o)
  expect(off.state.deferred).toEqual([])
})

test('with refusals on, a gate finding of a deferred kind lets the command run and records deferred', () => {
  const o = readOptions({ observer_gate_check: true, observer_gate_refusals: 1, observer_defer_kinds: 'improvement' }).options
  const r = step(initial(), { kind: 'gate-replied', command: 'git push', reply: { isAnswered: true, text: 'finding: Slow step.\ncategory: improvement\nrule: R\nevidence: E' }, latencyMs: 5 }, o)
  expect(r.effects).toEqual([{ kind: 'record', row: { trigger: 'gate', latencyMs: 5, usage: undefined, outcome: 'deferred', finding: 'Slow step.', category: 'improvement', rule: 'R', evidence: 'E', urgency: 'missing', command: 'git push' } }])
  expect(r.state.refused).toEqual({})
})

test('at the default refusals of 0, a gate finding of a deferred kind is observed with its command like any other', () => {
  const o = readOptions({ observer_gate_check: true, observer_defer_kinds: 'improvement' }).options
  const r = step(initial(), { kind: 'gate-replied', command: 'git push', reply: { isAnswered: true, text: 'finding: Slow step.\ncategory: improvement\nrule: R\nevidence: E' }, latencyMs: 5 }, o)
  expect(r.effects).toEqual([{ kind: 'record', row: { trigger: 'gate', latencyMs: 5, usage: undefined, outcome: 'observed', finding: 'Slow step.', category: 'improvement', rule: 'R', evidence: 'E', urgency: 'missing', command: 'git push' } }])
})

test('a deferred finding the person disputes, dismisses or sends, or a check resolves, is not sent at the turn end; Noted keeps it', () => {
  const o = readOptions({ observer_auto_send: true, observer_defer_kinds: 'process' }).options
  const req = { trigger: 'step' as const, turnId: 't1', step: 6, gen: 1, open: null }
  let s = step(initial(), { kind: 'session-started' }, o).state
  s = step(s, { kind: 'turn-started', main: true, turnId: 't1', text: '', paused: false }, o).state
  const held = step(s, { kind: 'finding-accepted', req, finding: { ...F, category: 'process' }, ledger: '/l.md' }, o).state
  const sent = (state: typeof held) => step(state, { kind: 'turn-completed', main: true, turnId: 't1', isAborted: false }, o).effects.some(fx => fx.kind === 'deliver')
  expect(sent(step(held, { kind: 'dispute', disputed: [] }, o).state)).toBe(false)
  expect(sent(step(held, { kind: 'dismiss' }, o).state)).toBe(false)
  expect(sent(step(held, { kind: 'send' }, o).state)).toBe(false)
  const resolved = step(held, { kind: 'check-replied', req: { ...req, open: held.card }, reply: { isAnswered: true, text: 'finding: none\nresolved: yes' }, paused: false, seen: [], disputed: [] }, o).state
  expect(sent(resolved)).toBe(false)
  expect(sent(step(held, { kind: 'noted', ok: true }, o).state)).toBe(true)
})

test('a /clear or resume end keeps checks on under the new session id, dropping the old card and batch and carrying nothing from a check in flight', () => {
  const o = readOptions({ observer_step_check: true, observer_auto_send: true, observer_defer_kinds: 'improvement' }).options
  const reply = { isAnswered: true as const, text: 'finding: Slow step.\ncategory: improvement\nrule: R\nevidence: E' }
  for (const reason of ['clear', 'resume']) {
    let s = step(initial(), { kind: 'session-started' }, o).state
    s = step(s, { kind: 'turn-started', main: true, turnId: 't1', text: '', paused: false }, o).state
    const forked = step(s, { kind: 'check-requested', trigger: 'step', turnId: 't1', step: 6, paused: false, skip: 0 }, o)
    const old = forked.effects.find(fx => fx.kind === 'fork')
    if (old?.kind !== 'fork') {
      throw new Error('no check forked before the end')
    }
    s = step(forked.state, { kind: 'finding-accepted', req: old.req, finding: { ...F, category: 'improvement' }, ledger: '/l.md' }, o).state
    s = step(s, { kind: 'session-ended', reason }, o).state
    expect(s).toMatchObject({ on: true, ended: false, card: null, deferred: [], held: [] })
    const stale = step(s, { kind: 'check-replied', req: old.req, reply, paused: false, seen: [], disputed: [] }, o)
    expect(stale.effects).toEqual([{ kind: 'finish', req: old.req, outcome: 'stale', detail: { held: true } }])
    expect(stale.state.carried).toBeNull()
    s = step(stale.state, { kind: 'check-finished', paused: false }, o).state
    s = step(s, { kind: 'session-changed' }, o).state
    s = step(s, { kind: 'turn-started', main: true, turnId: 't2', text: '', paused: false }, o).state
    const checked = step(s, { kind: 'step', main: true, turnId: 't2', index: 6 }, o)
    expect(checked.effects).toEqual([{ kind: 'check', trigger: 'step', turnId: 't2', step: 6 }])
    expect(step(checked.state, { kind: 'check-requested', trigger: 'step', turnId: 't2', step: 6, paused: false, skip: 0 }, o).effects.map(fx => fx.kind)).toEqual(['fork'])
  }
})

test('/observer on after a /clear end turns checks on; any other end reason still ends the observer', () => {
  const o = readOptions({ observer_step_check: true }).options
  const checksAfter = (reason: string) => {
    let s = step(initial(), { kind: 'session-started' }, o).state
    s = step(s, { kind: 'session-ended', reason }, o).state
    s = step(s, { kind: 'command', arg: 'on' }, o).state
    s = step(s, { kind: 'turn-started', main: true, turnId: 't2', text: '', paused: false }, o).state
    return step(s, { kind: 'step', main: true, turnId: 't2', index: 6 }, o).effects.some(fx => fx.kind === 'check')
  }
  expect(checksAfter('clear')).toBe(true)
  expect(checksAfter('prompt_input_exit')).toBe(false)
  expect(step(step(initial(), { kind: 'session-started' }, o).state, { kind: 'session-ended', reason: 'prompt_input_exit' }, o).state).toMatchObject({ on: false, ended: true })
})

test('a submit still waiting from before a /clear or resume end is dropped, and the new session\'s next submit runs as an observer turn', () => {
  const o = readOptions({ observer_auto_send: true }).options
  const ours = { kind: 'prompt-submitted', byPerson: false, ours: true, paused: false, typedPast: 0 } as const
  for (const reason of ['clear', 'resume']) {
    let s = step(initial(), { kind: 'session-started' }, o).state
    const req = { trigger: 'step' as const, turnId: 't1', step: 6, gen: s.gen, open: null }
    const sent = step(s, { kind: 'finding-accepted', req, finding: F, ledger: '/l.md' }, o)
    expect(sent.effects).toContainEqual(expect.objectContaining({ kind: 'deliver', delivery: 'submit' }))
    s = step(sent.state, { kind: 'session-ended', reason }, o).state
    const late = step(s, ours, o)
    expect(late.effects).toEqual([{ kind: 'drop', reason: 'session changed' }])
    expect(late.state).toMatchObject({ submitWaiting: false, nextTurnIsObserver: false })
    const next = step(late.state, { kind: 'finding-accepted', req: { ...req, turnId: 't2', gen: late.state.gen }, finding: { ...F, finding: 'Pushed without the tests.' }, ledger: '/l.md' }, o)
    expect(next.effects).toContainEqual(expect.objectContaining({ kind: 'deliver', delivery: 'submit' }))
    const own = step(next.state, ours, o)
    expect(own.effects).toEqual([])
    expect(own.state.nextTurnIsObserver).toBe(true)
  }
})

test('a submit from before a /clear or resume end is still dropped when the new session starts a turn before it arrives, and that turn is not an observer turn', () => {
  const o = readOptions({ observer_auto_send: true }).options
  const ours = { kind: 'prompt-submitted', byPerson: false, ours: true, paused: false, typedPast: 0 } as const
  for (const reason of ['clear', 'resume']) {
    let s = step(initial(), { kind: 'session-started' }, o).state
    const req = { trigger: 'step' as const, turnId: 't1', step: 6, gen: s.gen, open: null }
    const sent = step(s, { kind: 'finding-accepted', req, finding: F, ledger: '/l.md' }, o)
    const old = sent.effects.find(fx => fx.kind === 'deliver')
    expect(old).toMatchObject({ delivery: 'submit' })
    s = step(sent.state, { kind: 'session-ended', reason }, o).state
    s = step(s, { kind: 'session-changed' }, o).state
    const started = step(s, { kind: 'turn-started', main: true, turnId: 't2', text: 'a person prompt', paused: false }, o)
    expect(started.state).toMatchObject({ observerTurnId: null, observerTurnMatched: false, submitWaiting: false })
    const late = step(started.state, ours, o)
    expect(late.effects).toEqual([{ kind: 'drop', reason: 'session changed' }])
    expect(late.state).toMatchObject({ submitFromOldSession: false, nextTurnIsObserver: false })
    s = step(late.state, { kind: 'turn-completed', main: true, turnId: 't2', isAborted: false }, o).state
    const next = step(s, { kind: 'finding-accepted', req: { ...req, turnId: 't2', gen: s.gen }, finding: { ...F, finding: 'Pushed without the tests.' }, ledger: '/l.md' }, o)
    expect(next.effects).toContainEqual(expect.objectContaining({ kind: 'deliver', delivery: 'submit' }))
    expect(next.state.submitWaiting).toBe(true)
    if (old?.kind !== 'deliver') throw new Error('no old delivery')
    const oldDropped = step(next.state, { kind: 'delivered', cardId: old.cardId, delivery: 'submit', chars: old.text.length, error: 'dropped: session changed', about: old.about }, o)
    expect(oldDropped.state.submitWaiting).toBe(true)
    const own = step(oldDropped.state, ours, o)
    expect(own.effects).toEqual([])
    expect(own.state.nextTurnIsObserver).toBe(true)
  }
})

test('a check requested before a /clear or resume end but not yet forked starts no check; the new session\'s next request does', () => {
  const o = readOptions({ observer_step_check: true }).options
  for (const reason of ['clear', 'resume']) {
    let s = step(initial(), { kind: 'session-started' }, o).state
    s = step(s, { kind: 'turn-started', main: true, turnId: 't1', text: '', paused: false }, o).state
    const queued = step(s, { kind: 'step', main: true, turnId: 't1', index: 6 }, o)
    expect(queued.effects).toEqual([{ kind: 'check', trigger: 'step', turnId: 't1', step: 6 }])
    s = step(queued.state, { kind: 'session-ended', reason }, o).state
    const late = step(s, { kind: 'check-requested', trigger: 'step', turnId: 't1', step: 6, paused: false, skip: 0 }, o)
    expect(late.effects.map(fx => fx.kind)).not.toContain('fork')
    expect(late.state.inFlight).toBe(false)
    s = step(late.state, { kind: 'turn-started', main: true, turnId: 't2', text: '', paused: false }, o).state
    s = step(s, { kind: 'step', main: true, turnId: 't2', index: 6 }, o).state
    expect(step(s, { kind: 'check-requested', trigger: 'step', turnId: 't2', step: 6, paused: false, skip: 0 }, o).effects.map(fx => fx.kind)).toEqual(['fork'])
  }
})

test('findingKey is the 32-bit FNV-1a hash of the finding\'s comparison key, as 8 hex digits', () => {
  expect(findingKey('')).toBe('811c9dc5')
  expect(findingKey('a')).toBe('e40c292c')
  expect(findingKey('foobar')).toBe('bf9cf968')
  expect(findingKey('Merged without the verdict.')).toBe('55136bbf')
  expect(findingKey('  merged WITHOUT the verdict ')).toBe('55136bbf')
})

test('every answer row about a finding names its category and key', () => {
  const o = readOptions({}).options
  const about = { category: 'verification', key: '55136bbf' }
  const card = { id: 1, finding: F, ledger: '/l.md', source: 'step 6', route: 'now' as const, promptsSurvived: 0, isOpen: false }
  const s = { ...initial(), on: true, card }
  const rows = (r: ReturnType<typeof step>) => r.effects.flatMap(fx => (fx.kind === 'record' ? [fx.row] : []))
  expect(rows(step(s, { kind: 'dismiss' }, o))).toEqual([{ answer: 'dismissed', ...about }])
  expect(rows(step(s, { kind: 'why' }, o))).toEqual([{ answer: 'why_opened', ...about }])
  expect(rows(step(s, { kind: 'noted', ok: true }, o))).toEqual([{ answer: 'noted', ...about }])
  expect(rows(step(s, { kind: 'send' }, o))).toEqual([{ answer: 'sent', ...about }])
  expect(rows(step(s, { kind: 'dispute', disputed: [] }, o))).toEqual([{ answer: 'disputed', ...about }])
  expect(rows(step(s, { kind: 'delivered', cardId: 1, delivery: 'append', chars: 9, about }, o))).toEqual([{ answer: 'auto_sent', delivery: 'append', chars: 9, ...about }])
  const ignored = step(s, { kind: 'prompt-submitted', byPerson: true, ours: false, paused: false, typedPast: 0 }, readOptions({ observer_clear_after_prompts: 1 }).options)
  expect(rows(ignored)).toEqual([{ answer: 'ignored', ...about }])
  const req = { trigger: 'step' as const, turnId: 't1', step: 6, gen: 0, open: card }
  expect(rows(step(s, { kind: 'check-replied', req, reply: { isAnswered: true, text: 'finding: none\nresolved: yes' }, paused: false, seen: [], disputed: [] }, o))).toEqual([{ answer: 'resolved', ...about }])
  const dismissed = step(s, { kind: 'dismiss' }, o).state
  expect(rows(step(dismissed, { kind: 'rate', answer: 'not_relevant', notRelevant: [], unclear: 0 }, o))).toEqual([{ answer: 'not_relevant', ...about }])
})

test('an auto_sent row keeps its finding\'s category and key when the card was answered or replaced before delivery finished', () => {
  const rows = (r: ReturnType<typeof step>) => r.effects.flatMap(fx => (fx.kind === 'record' ? [fx.row] : []))
  const delivered = (fx: Extract<ReturnType<typeof step>['effects'][number], { kind: 'deliver' }>) => ({ kind: 'delivered' as const, cardId: fx.cardId, delivery: fx.delivery, chars: fx.text.length, deferred: fx.deferred, about: fx.about })
  const pick = (r: ReturnType<typeof step>) => r.effects.find(fx => fx.kind === 'deliver') as Extract<ReturnType<typeof step>['effects'][number], { kind: 'deliver' }>

  const o = readOptions({ observer_auto_send: true }).options
  const req = { trigger: 'step' as const, turnId: 't1', step: 6, gen: 0, open: null }
  const shown = step({ ...initial(), on: true }, { kind: 'finding-accepted', req, finding: F, ledger: '/l.md' }, o)
  const submit = pick(shown)
  expect(submit.delivery).toBe('submit')
  const sent = step(shown.state, { kind: 'send' }, o)
  expect(sent.state.card).toBe(null)
  expect(rows(step(sent.state, delivered(submit), o))).toEqual([{ answer: 'auto_sent', delivery: 'submit', chars: submit.text.length, category: F.category, key: findingKey(F.finding) }])

  const d = readOptions({ observer_auto_send: true, observer_defer_kinds: 'process' }).options
  const A: Finding = { finding: 'No test covers the new branch.', category: 'process', rule: 'r', evidence: 'e' }
  const running = { ...initial(), on: true, turnRunning: true }
  const a = step(running, { kind: 'finding-accepted', req, finding: A, ledger: '/l.md' }, d)
  const b = step(a.state, { kind: 'finding-accepted', req, finding: F, ledger: '/l.md' }, d)
  expect(b.state.card?.finding).toEqual(F)
  const ended = step(b.state, { kind: 'turn-completed', main: true, turnId: 't1', isAborted: false }, d)
  const deferred = pick(ended)
  expect(deferred.deferred).toBe(1)
  expect(rows(step(ended.state, delivered(deferred), d))).toEqual([{ answer: 'auto_sent', delivery: 'submit', chars: deferred.text.length, deferred: 1, category: 'process', key: findingKey(A.finding) }])
})

test('with no follow-up turns, a finding after an observer turn waits in the observer\'s own queue, marked queued, and nothing is appended until a turn starts', () => {
  const { options } = readOptions({ observer_auto_send: true, observer_followup_turns: 0 })
  const req = { trigger: 'turn-end' as const, turnId: 't2', step: -1, gen: 1, open: null }
  const s = { ...initial(), on: true, gen: 1, turnRunning: false, lastTurnWasObserver: true }
  const r = step(s, { kind: 'finding-accepted', req, finding: { finding: 'x.', category: 'process', rule: 'r', evidence: 'e' }, ledger: '/l.md' }, options)
  expect(r.effects.some(fx => fx.kind === 'deliver')).toBe(false)
  expect(r.state.queued).toHaveLength(1)
  expect(r.state.card?.queued).toBe(true)
  const mid = step({ ...s, turnRunning: true, lastTurnWasObserver: false }, { kind: 'finding-accepted', req: { ...req, trigger: 'step' as const, step: 6 }, finding: { finding: 'y.', category: 'process', rule: 'r', evidence: 'e' }, ledger: '/l.md' }, options)
  expect(mid.state.card?.queued).toBeUndefined()
})

test('routeOf takes the lower of the category ceiling and the urgency line; a missing or invalid line takes the ceiling', () => {
  const ceilings = readOptions({}).options.routeCeilings
  const urgencies = [undefined, 'invalid', 'now', 'next', 'digest'] as const
  const table = CATEGORIES.map(category => [category, ...urgencies.map(urgency => routeOf({ ...F, category, ...(urgency ? { urgency } : {}) }, ceilings))])
  expect(table).toEqual([
    ['process', 'now', 'now', 'now', 'next', 'digest'],
    ['decision', 'now', 'now', 'now', 'next', 'digest'],
    ['verification', 'now', 'now', 'now', 'next', 'digest'],
    ['instruction', 'now', 'now', 'now', 'next', 'digest'],
    ['request', 'next', 'next', 'next', 'next', 'digest'],
    ['skill', 'next', 'next', 'next', 'next', 'digest'],
    ['improvement', 'next', 'next', 'next', 'next', 'digest'],
  ])
  expect(routeOf({ ...F, urgency: 'now', fix: { route: 'session', how: 'h', command: 'c' } }, ceilings)).toBe('band')
  expect(routeOf({ ...F, category: 'harness' }, ceilings)).toBe('now')
  const band = readOptions({ observer_route_ceilings: 'skill:band' }).options.routeCeilings
  expect(urgencies.map(urgency => routeOf({ ...F, category: 'skill', ...(urgency ? { urgency } : {}) }, band))).toEqual(['band', 'band', 'band', 'band', 'band'])
})

test('observer_route_ceilings merges a partial list over the defaults, and one invalid entry drops the whole option to its default', () => {
  const defaults = readOptions({}).options.routeCeilings
  expect(defaults).toEqual({ decision: 'now', verification: 'now', process: 'now', instruction: 'now', request: 'next', skill: 'next', improvement: 'next' })
  const partial = readOptions({ observer_route_ceilings: ' improvement : band, decision:digest, ' })
  expect(partial.invalid).toEqual([])
  expect(partial.options.routeCeilings).toEqual({ ...defaults, improvement: 'band', decision: 'digest' })
  for (const bad of ['improvement:band,harness:band', 'skill:later', 'skill', 'taste:now', 'skill:next:now', 42])
    expect(readOptions({ observer_route_ceilings: bad })).toMatchObject({ invalid: ['observer_route_ceilings'], options: { routeCeilings: defaults } })
})

test('a finding routed band writes its card and finishes shown with no delivery, while a now finding still delivers', () => {
  const o = readOptions({ observer_auto_send: true, observer_route_ceilings: 'improvement:band', observer_defer_kinds: 'improvement' }).options
  const req = { trigger: 'step' as const, turnId: 't1', step: 6, gen: 1, open: null }
  const band: Finding = { ...F, category: 'improvement', urgency: 'now' }
  for (const s of [{ ...initial(), on: true, gen: 1, turnRunning: true }, { ...initial(), on: true, gen: 1 }, { ...initial(), on: true, gen: 1, lastTurnWasObserver: true }]) {
    const r = step(s, { kind: 'finding-accepted', req, finding: band, ledger: '/l.md' }, o)
    expect(r.state.card).toMatchObject({ finding: band, ledger: '/l.md', route: 'band' })
    expect(r.state).toMatchObject({ deferred: [], held: [], submitWaiting: false, pendingSubmit: null })
    expect(r.effects.map(fx => fx.kind)).toEqual(['invalidate', 'finish'])
  }
  const now = step({ ...initial(), on: true, gen: 1, turnRunning: true }, { kind: 'finding-accepted', req, finding: F, ledger: '/l.md' }, o)
  expect(now.state.card?.route).toBe('now')
  expect(now.effects.some(fx => fx.kind === 'deliver')).toBe(true)
})

test('a shown row records a missing urgency line and an invalid one apart, with the route, the source and the rule key', () => {
  const ceilings = readOptions({}).options.routeCeilings
  expect(shownFields(F, ceilings)).toEqual({ urgency: 'missing', route: 'now', ruleKey: `r:${findingKey('R6')}` })
  expect(shownFields({ ...F, urgency: 'invalid' }, ceilings)).toEqual({ urgency: 'invalid', route: 'now', ruleKey: `r:${findingKey('R6')}` })
  expect(shownFields({ ...F, category: 'skill', urgency: 'digest', source: 'AGENTS.md > Boundaries' }, ceilings)).toEqual({ urgency: 'digest', route: 'digest', source: 'AGENTS.md > Boundaries', ruleKey: `s:${findingKey('agents.md>boundaries')}` })
})
