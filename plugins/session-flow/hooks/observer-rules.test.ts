import { expect, test } from 'claude-code/testing'

import { AUTO_NOTE, type Finding } from './observer-live.js'
import { initial, readOptions, step, type Card, type CheckRequest, type Event, type State } from './observer-machine.js'

const F: Finding = { finding: 'Merged without the verdict.', category: 'verification', rule: 'R6', evidence: 'gh pr merge ran first' }
const ABOUT = { category: 'verification', key: '55136bbf' }
const FINDING_REPLY = 'finding: Merged without the verdict.\ncategory: verification\nrule: R6\nevidence: gh pr merge ran first'

const opts = (raw: Record<string, unknown> = {}) => readOptions(raw).options
const card = (extra: Partial<Card> = {}): Card => ({ id: 1, finding: F, ledger: '/l.md', source: 'step 6', route: 'now', promptsSurvived: 0, isOpen: false, ...extra })
const req = (extra: Partial<CheckRequest> = {}): CheckRequest => ({ trigger: 'step', turnId: 't1', step: 6, gen: 1, open: null, ...extra })
const on = (extra: Partial<State> = {}): State => ({ ...initial(), on: true, ...extra })
const answered = (text: string) => ({ isAnswered: true as const, text })


test('check-requested does nothing while a check is in flight', () => {
  const r = step(on({ inFlight: true }), { kind: 'check-requested', trigger: 'step', turnId: 't1', step: 6, paused: false, skip: 0 }, opts())
  expect(r.effects).toEqual([])
  expect(r.state.inFlight).toBe(true)
})

const ask = { kind: 'check-requested', trigger: 'step', turnId: 't1', step: 6, paused: false, skip: 0 } as const

test('check-requested counts each trigger dropped while a check is in flight and hands the count to the next check that forks', () => {
  let s = step(on({ inFlight: true }), ask, opts()).state
  s = step(s, { ...ask, step: 12 }, opts()).state
  expect(s.busyDropped).toBe(2)
  s = step(s, { kind: 'check-finished', paused: false }, opts()).state
  const r = step(s, { ...ask, step: 18 }, opts())
  expect(r.effects).toEqual([{ kind: 'fork', req: { trigger: 'step', turnId: 't1', step: 18, gen: 0, open: null, busyDropped: 2 } }])
  expect(r.state.busyDropped).toBe(0)
})

test('check-requested counts no busy drop for a paused trigger, and a backoff skip keeps the count for the next check that forks', () => {
  expect(step(on({ inFlight: true }), { ...ask, paused: true }, opts()).state.busyDropped).toBe(0)
  const skipped = step(on({ busyDropped: 1 }), { ...ask, skip: 2 }, opts())
  expect(skipped.effects).toEqual([{ kind: 'store', key: 'skip', value: 1 }])
  expect(skipped.state.busyDropped).toBe(1)
})

test('session-changed drops the busy count, so the next session\'s first check row carries none', () => {
  const s = step(on({ busyDropped: 2 }), { kind: 'session-changed' }, opts()).state
  expect(s.busyDropped).toBe(0)
  expect(step(s, ask, opts()).effects).toEqual([{ kind: 'fork', req: { trigger: 'step', turnId: 't1', step: 6, gen: 0, open: null } }])
})

test('check-requested does nothing while paused', () => {
  const r = step(on(), { kind: 'check-requested', trigger: 'step', turnId: 't1', step: 6, paused: true, skip: 0 }, opts())
  expect(r.effects).toEqual([])
  expect(r.state.inFlight).toBe(false)
})

test('check-requested with skip above zero stores skip minus one and forks nothing', () => {
  const r = step(on(), { kind: 'check-requested', trigger: 'step', turnId: 't1', step: 6, paused: false, skip: 3 }, opts())
  expect(r.effects).toEqual([{ kind: 'store', key: 'skip', value: 2 }])
  expect(r.state.inFlight).toBe(false)
})

test('check-requested forks with the current gen and open card and marks the check in flight', () => {
  const c = card()
  const r = step(on({ gen: 4, card: c }), { kind: 'check-requested', trigger: 'change', turnId: 't9', step: 2, paused: false, skip: 0 }, opts())
  expect(r.state.inFlight).toBe(true)
  expect(r.effects).toEqual([{ kind: 'fork', req: { trigger: 'change', turnId: 't9', step: 2, gen: 4, open: c } }])
})

test('check-finished clears inFlight', () => {
  expect(step(on({ inFlight: true }), { kind: 'check-finished', paused: false }, opts())).toEqual({ state: on({ inFlight: false }), effects: [] })
})


const replied = (s: State, reply: Extract<Event, { kind: 'check-replied' }>['reply'], extra: { paused?: boolean; seen?: string[]; disputed?: string[]; req?: CheckRequest } = {}) =>
  step(s, { kind: 'check-replied', req: extra.req ?? req(), reply, paused: extra.paused ?? false, seen: extra.seen ?? [], disputed: extra.disputed ?? [] }, opts())

test('check-replied maps nothing-to-fork and empty-reply to outcome none', () => {
  for (const reason of ['nothing-to-fork', 'empty-reply']) {
    expect(replied(on({ gen: 1 }), { isAnswered: false, reason }).effects).toEqual([{ kind: 'finish', req: req(), outcome: 'none' }])
  }
})

test('check-replied underscores any other unanswered reason', () => {
  expect(replied(on({ gen: 1 }), { isAnswered: false, reason: 'rate-limit' }).effects).toEqual([{ kind: 'finish', req: req(), outcome: 'rate_limit' }])
})

test('check-replied while paused finishes as paused and accepts nothing', () => {
  const r = replied(on({ gen: 1 }), answered(FINDING_REPLY), { paused: true })
  expect(r.effects).toEqual([{ kind: 'finish', req: req(), outcome: 'paused' }])
})

test('check-replied from an older generation finishes as stale', () => {
  const r = replied(on({ gen: 2 }), answered(FINDING_REPLY))
  expect(r.effects).toEqual([{ kind: 'finish', req: req(), outcome: 'stale', detail: { held: true } }])
})

test('a stale reply with no finding records held false', () => {
  const r = replied(on({ gen: 2 }), answered('finding: none'))
  expect(r.effects).toEqual([{ kind: 'finish', req: req(), outcome: 'stale', detail: { held: false } }])
})

test('check-replied after the session ended finishes as stale', () => {
  const r = replied(on({ gen: 1, ended: true }), answered(FINDING_REPLY))
  expect(r.effects).toEqual([{ kind: 'finish', req: req(), outcome: 'stale', detail: { held: true } }])
})

test('a stale "resolved: yes" still clears the card it was asked about while that card is open, but not after the session ended', () => {
  const c = card()
  const r = replied(on({ gen: 2, card: c }), answered('finding: none\nresolved: yes'), { req: req({ open: c }) })
  expect(r.state.card).toBeNull()
  expect(r.effects).toEqual([
    { kind: 'ledger', path: '/l.md', line: 'resolved', finding: F },
    { kind: 'record', row: { answer: 'resolved', ...ABOUT } },
    { kind: 'invalidate' },
    { kind: 'finish', req: req({ open: c }), outcome: 'stale', detail: { held: false } },
  ])
  const ended = replied(on({ gen: 1, ended: true, card: c }), answered('finding: none\nresolved: yes'), { req: req({ open: c }) })
  expect(ended.state.card).toEqual(c)
  expect(ended.effects).toEqual([{ kind: 'finish', req: req({ open: c }), outcome: 'stale', detail: { held: false } }])
  const replaced = replied(on({ gen: 2, card: card({ id: 2 }) }), answered('finding: none\nresolved: yes'), { req: req({ open: c }) })
  expect(replaced.state.card?.id).toBe(2)
})

test('a stale finding is carried into the next check that forks, kept until that check answers, and not when already reported, disputed or the session ended', () => {
  const r = replied(on({ gen: 2 }), answered(FINDING_REPLY))
  expect(r.state.carried).toEqual(F)
  const request = { kind: 'check-requested', trigger: 'step', turnId: 't2', step: 6, paused: false } as const
  expect(step(r.state, { ...request, skip: 1 }, opts()).state.carried).toEqual(F)
  const next = step(r.state, { ...request, skip: 0 }, opts())
  expect(next.effects).toEqual([{ kind: 'fork', req: { trigger: 'step', turnId: 't2', step: 6, gen: 2, open: null, carried: F } }])
  expect(next.state.carried).toEqual(F)
  expect(replied(on({ gen: 2 }), answered(FINDING_REPLY), { seen: ['Merged without the verdict.'] }).state.carried).toBeNull()
  expect(replied(on({ gen: 2 }), answered(FINDING_REPLY), { disputed: ['merged without the verdict'] }).state.carried).toBeNull()
  expect(replied(on({ gen: 1, ended: true }), answered(FINDING_REPLY)).state.carried).toBeNull()
  expect(replied(on({ gen: 2 }), answered('finding: none')).state.carried).toBeNull()
})

test('/observer off and a session change drop a carried finding', () => {
  const s = on({ carried: F })
  expect(step(s, { kind: 'command', arg: 'off' }, opts()).state.carried).toBeNull()
  expect(step(s, { kind: 'session-changed' }, opts()).state.carried).toBeNull()
})

test('a check forked before a session change carries nothing into the new session', () => {
  const switched = step(on({ gen: 1, inFlight: true }), { kind: 'session-changed' }, opts()).state
  expect(replied({ ...switched, gen: 2 }, answered(FINDING_REPLY)).state.carried).toBeNull()
  const next = step({ ...switched, inFlight: false, gen: 2 }, { kind: 'check-requested', trigger: 'step', turnId: 't2', step: 6, paused: false, skip: 0 }, opts()).state
  expect(replied({ ...next, gen: 3 }, answered(FINDING_REPLY), { req: req({ gen: 2 }) }).state.carried).toEqual(F)
})

test('a carried finding stays carried when the check asked about it gives no usable answer', () => {
  const asked = req({ carried: F })
  for (const reply of [{ isAnswered: false as const, reason: 'timeout' }, { isAnswered: false as const, reason: 'empty-reply' }, answered('I could not tell.')]) {
    expect(replied(on({ gen: 1, carried: F }), reply, { req: asked }).state.carried).toEqual(F)
    expect(replied(on({ gen: 2, carried: F }), reply, { req: asked }).state.carried).toEqual(F)
  }
  expect(replied(on({ gen: 1, carried: F }), answered('finding: none'), { req: asked }).state.carried).toBeNull()
  expect(replied(on({ gen: 2, carried: F }), answered('finding: none'), { req: asked }).state.carried).toBeNull()
  expect(replied(on({ gen: 1, carried: F }), answered(FINDING_REPLY), { req: asked, paused: true }).state.carried).toBeNull()
  expect(replied(on({ gen: 1, carried: F, ended: true }), answered('I could not tell.'), { req: asked }).state.carried).toBeNull()
})

test('a carried finding the answering check did not quote stays carried until a reply reports it, it is already reported or disputed, a pause drops it, or a stale reply carries a newer one', () => {
  const unasked = req()
  const newer = { ...F, finding: 'Pushed without running the tests.' }
  const other = FINDING_REPLY.replace(F.finding, newer.finding)
  for (const gen of [1, 2]) {
    expect(replied(on({ gen, carried: F }), answered('finding: none'), { req: unasked }).state.carried).toEqual(F)
    expect(replied(on({ gen, carried: F }), answered('finding: none'), { req: unasked, seen: ['Merged without the verdict.'] }).state.carried).toBeNull()
    expect(replied(on({ gen, carried: F }), answered('finding: none'), { req: unasked, disputed: ['merged without the verdict'] }).state.carried).toBeNull()
  }
  const shown = replied(on({ gen: 1, carried: F }), answered(FINDING_REPLY), { req: unasked })
  expect(shown.effects).toContainEqual(expect.objectContaining({ kind: 'accept' }))
  expect(shown.state.carried).toBeNull()
  const otherShown = replied(on({ gen: 1, carried: F }), answered(other), { req: unasked })
  expect(otherShown.effects).toContainEqual(expect.objectContaining({ kind: 'accept' }))
  expect(otherShown.state.carried).toEqual(F)
  expect(replied(on({ gen: 1, carried: F }), answered('finding: none'), { req: unasked, paused: true }).state.carried).toBeNull()
  expect(replied(on({ gen: 2, carried: F }), answered(other), { req: unasked }).state.carried).toEqual(newer)
})

test('a check request that failed to read the pause state sends none of the findings waiting for it, as a pause would', () => {
  const failed = { kind: 'check-requested', trigger: 'turn-end', turnId: 't1', step: -1, paused: true, skip: 0, failed: true } as const
  const auto = opts({ observer_auto_send: true })
  const waiting = on({ requested: 1, requestedTurn: 't1', held: [card()] })
  for (const paused of [true, false]) {
    const r = step(waiting, { ...failed, paused }, auto)
    expect(r.effects).toEqual([])
    expect(r.state).toMatchObject({ requested: 0, held: [], submitWaiting: false, inFlight: false })
  }
  const busy = on({ requested: 1, requestedTurn: 't1', inFlight: true, held: [card()] })
  expect(step(busy, failed, auto)).toEqual({ state: { ...busy, requested: 0 }, effects: [] })
})

test('a turn start clears a count of check requests that never arrived', () => {
  expect(step(on({ requested: 2, requestedTurn: 't1' }), { kind: 'turn-started', main: true, turnId: 't2', text: '', paused: false }, opts()).state).toMatchObject({ requested: 0, requestedTurn: null })
})

test("a late check request from an earlier turn does not cancel one the current turn asked for", () => {
  const o = opts({ observer_auto_send: true, observer_turn_end_check: true })
  const t1 = step(on({ tools: 1 }), { kind: 'turn-completed', main: true, turnId: 't1', isAborted: false }, o).state
  const t2 = step(step(t1, { kind: 'turn-started', main: true, turnId: 't2', text: '', paused: false }, o).state, { kind: 'tool-called', main: true, name: 'Bash' }, o).state
  const ended = step(t2, { kind: 'turn-completed', main: true, turnId: 't2', isAborted: false }, o).state
  expect(ended).toMatchObject({ requested: 1, requestedTurn: 't2' })
  const late = step({ ...ended, held: [card()] }, { kind: 'check-requested', trigger: 'turn-end', turnId: 't1', step: -1, paused: false, skip: 1 }, o)
  expect(late.state).toMatchObject({ requested: 1, submitWaiting: false })
  expect(late.effects).toEqual([{ kind: 'store', key: 'skip', value: 0 }])
})

test('check-replied with "finding: none" finishes as none', () => {
  expect(replied(on({ gen: 1 }), answered('finding: none')).effects).toEqual([{ kind: 'finish', req: req(), outcome: 'none' }])
})

test('check-replied with an unparsable reply finishes as parse_failed', () => {
  expect(replied(on({ gen: 1 }), answered('I could not tell.')).effects).toEqual([{ kind: 'finish', req: req(), outcome: 'parse_failed', detail: { reason: 'no_finding' } }])
  expect(replied(on({ gen: 1 }), answered('finding: x\ncategory: taste\nrule: r')).effects).toEqual([
    { kind: 'finish', req: req(), outcome: 'parse_failed', detail: { reason: 'bad_category', lengths: { finding: 1, rule: 1, evidence: 0 } } },
  ])
})

test('check-replied with a finding but no evidence drops it as parse_failed with no_evidence', () => {
  const r = replied(on({ gen: 1 }), answered('finding: x\ncategory: process\nrule: r'))
  expect(r.effects).toEqual([{ kind: 'finish', req: req(), outcome: 'parse_failed', detail: { reason: 'no_evidence', lengths: { finding: 1, rule: 1, evidence: 0 } } }])
})

test('check-replied with a finding already seen or disputed finishes as deduped', () => {
  const seen = replied(on({ gen: 1 }), answered(FINDING_REPLY), { seen: ['Merged without the verdict.'] })
  expect(seen.effects).toEqual([{ kind: 'finish', req: req(), outcome: 'deduped' }])
  const disputed = replied(on({ gen: 1 }), answered(FINDING_REPLY), { disputed: ['merged without the verdict'] })
  expect(disputed.effects).toEqual([{ kind: 'finish', req: req(), outcome: 'deduped' }])
})

test('check-replied with a new finding emits accept with the parsed finding', () => {
  const r = replied(on({ gen: 1 }), answered(FINDING_REPLY), { seen: ['something else.'] })
  expect(r.effects).toEqual([{ kind: 'accept', req: req(), finding: F }])
  expect(r.state).toEqual(on({ gen: 1 }))
})

test('check-replied "resolved: yes" for the open card records it, clears the card and finishes', () => {
  const c = card()
  const r = replied(on({ gen: 1, card: c }), answered('finding: none\nresolved: yes'), { req: req({ open: c }) })
  expect(r.state.card).toBeNull()
  expect(r.effects).toEqual([
    { kind: 'ledger', path: '/l.md', line: 'resolved', finding: F },
    { kind: 'record', row: { answer: 'resolved', ...ABOUT } },
    { kind: 'invalidate' },
    { kind: 'finish', req: req({ open: c }), outcome: 'none' },
  ])
})

test('check-replied "resolved: yes" keeps a card that is no longer the open one', () => {
  const r = replied(on({ gen: 1, card: card({ id: 2 }) }), answered('finding: none\nresolved: yes'), { req: req({ open: card({ id: 1 }) }) })
  expect(r.state.card?.id).toBe(2)
  expect(r.effects.some(fx => fx.kind === 'ledger')).toBe(false)
})


const accepted = (s: State, o: Record<string, unknown>, extra: { req?: CheckRequest; ledger?: string | undefined } = {}) =>
  step(s, { kind: 'finding-accepted', req: extra.req ?? req(), finding: F, ledger: 'ledger' in extra ? extra.ledger : '/l.md' }, opts(o))

test('finding-accepted without a ledger path finishes as unsafe_memory_root and sets no card', () => {
  const r = accepted(on({ gen: 1 }), {}, { ledger: undefined })
  expect(r.state.card).toBeNull()
  expect(r.effects).toEqual([{ kind: 'finish', req: req(), outcome: 'unsafe_memory_root' }])
})

test('finding-accepted with auto-send off shows the card and delivers nothing', () => {
  const r = accepted(on({ gen: 1, nextCard: 5 }), {})
  expect(r.state.card).toEqual({ id: 5, finding: F, ledger: '/l.md', source: 'step 6', route: 'now', promptsSurvived: 0, isOpen: false })
  expect(r.state.nextCard).toBe(6)
  expect(r.effects).toEqual([{ kind: 'invalidate' }, { kind: 'finish', req: req(), outcome: 'shown' }])
})

test('finding-accepted names the source of a turn-end check "turn end"', () => {
  const r = accepted(on({ gen: 1 }), {}, { req: req({ trigger: 'turn-end', step: -1 }) })
  expect(r.state.card?.source).toBe('turn end')
})

test('finding-accepted with auto-send on while idle submits and waits for the observer turn', () => {
  const r = accepted(on({ gen: 1 }), { observer_auto_send: true, observer_auto_note: 'Lead:' })
  const text = r.state.pendingSubmit
  expect(text?.startsWith('Lead:\n> verification: Merged without the verdict.\n> Rule: R6\n> Evidence: gh pr merge ran first')).toBe(true)
  expect(r.state.submitWaiting).toBe(true)
  expect(r.effects).toEqual([
    { kind: 'invalidate' },
    { kind: 'deliver', cardId: 1, delivery: 'submit', text, route: 'now', stepsLate: undefined, about: ABOUT },
    { kind: 'finish', req: req(), outcome: 'shown' },
  ])
})

test('finding-accepted appends during a running turn and reports how many steps late it is', () => {
  const r = accepted(on({ gen: 1, turnRunning: true, lastStep: 8 }), { observer_auto_send: true })
  const deliver = r.effects.find(fx => fx.kind === 'deliver')
  expect(deliver).toMatchObject({ kind: 'deliver', cardId: 1, delivery: 'append', stepsLate: 3 })
  expect(r.state.submitWaiting).toBe(false)
  expect(r.state.pendingSubmit).toBeNull()
})

test('finding-accepted queues while a submit is still waiting and leaves the waiting prompt alone', () => {
  const r = accepted(on({ gen: 1, submitWaiting: true, pendingSubmit: 'note' }), { observer_auto_send: true })
  expect(r.effects.some(fx => fx.kind === 'deliver')).toBe(false)
  expect(r.state).toMatchObject({ submitWaiting: true, pendingSubmit: 'note', queued: [expect.objectContaining({ finding: F })], card: expect.objectContaining({ queued: true }) })
})

test('with no follow-up turns, finding-accepted queues right after an observer turn', () => {
  const r = accepted(on({ gen: 1, lastTurnWasObserver: true }), { observer_auto_send: true, observer_followup_turns: 0 })
  expect(r.effects.some(fx => fx.kind === 'deliver')).toBe(false)
  expect(r.state.queued).toHaveLength(1)
})

const NEXT_CARD = card({ id: 2, finding: { ...F, category: 'request' }, route: 'next' })
const ended = (s: State, o: Record<string, unknown> = {}) => step(s, { kind: 'turn-completed', main: true, turnId: 't1', isAborted: false }, opts({ observer_auto_send: true, ...o }))
const delivered = (r: { effects: readonly { kind: string }[] }) => r.effects.filter(fx => fx.kind === 'deliver')

test('a turn-end batch without a now card queues on any turn, even with a check in flight', () => {
  for (const extra of [{}, { observerTurnId: 't1' }, { inFlight: true }, { requested: 1, requestedTurn: 't1' }, { submitWaiting: true, pendingSubmit: 'note' }]) {
    const r = ended(on({ turnRunning: true, deferred: [NEXT_CARD], ...extra }))
    expect(delivered(r)).toEqual([])
    expect(r.state).toMatchObject({ deferred: [], held: [], queued: [NEXT_CARD] })
  }
})

test('a turn-end batch with a now card submits after a turn the person started, carrying the next card with it', () => {
  const r = ended(on({ turnRunning: true, deferred: [card(), NEXT_CARD] }))
  expect(delivered(r)).toEqual([expect.objectContaining({ delivery: 'submit', deferred: 2, cardId: 2, route: 'next' })])
  expect(r.state).toMatchObject({ deferred: [], queued: [], submitWaiting: true })
})

test('a turn-end batch with a now card while a submit waits queues and leaves pendingSubmit unchanged', () => {
  const r = ended(on({ turnRunning: true, deferred: [card()], submitWaiting: true, pendingSubmit: 'waiting note' }))
  expect(delivered(r)).toEqual([])
  expect(r.state).toMatchObject({ queued: [card()], submitWaiting: true, pendingSubmit: 'waiting note' })
})

test('a turn-end batch with a now card is held while a check is in flight, and the check settling submits it uncounted', () => {
  const r = ended(on({ turnRunning: true, deferred: [card()], inFlight: true }))
  expect(delivered(r)).toEqual([])
  expect(r.state.held).toEqual([card()])
  const settled = step(r.state, { kind: 'check-finished', paused: false }, opts({ observer_auto_send: true }))
  expect(delivered(settled)).toEqual([expect.objectContaining({ delivery: 'submit', held: 1 })])
  expect(settled.state.followups).toBe(0)
})

test('a held batch without a now card is never submitted when the check settles; it moves to the queue', () => {
  const r = step(on({ held: [NEXT_CARD], inFlight: true, card: NEXT_CARD }), { kind: 'check-finished', paused: false }, opts({ observer_auto_send: true }))
  expect(delivered(r)).toEqual([])
  expect(r.state).toMatchObject({ held: [], queued: [NEXT_CARD], submitWaiting: false, card: { queued: true } })
})

test('a stale "resolved: yes" for an open queued card takes it out of the queue, so the next turn start sends nothing', () => {
  const o = opts({ observer_auto_send: true })
  const queued = card({ queued: true })
  const r = replied(on({ gen: 2, card: queued, queued: [queued] }), answered('finding: none\nresolved: yes'), { req: req({ open: queued }) })
  expect(r.effects.find(fx => fx.kind === 'finish')).toMatchObject({ outcome: 'stale' })
  expect(r.state.queued).toEqual([])
  expect(delivered(step(r.state, { kind: 'turn-started', main: true, turnId: 't2', text: '', paused: false }, o))).toEqual([])
})

test('finding-accepted from a turn-end check during a running turn reports no stepsLate', () => {
  const r = accepted(on({ gen: 1, turnRunning: true, lastStep: 8 }), { observer_auto_send: true }, { req: req({ trigger: 'turn-end', step: -1 }) })
  const deliver = r.effects.find(fx => fx.kind === 'deliver')
  expect(deliver).toMatchObject({ delivery: 'append' })
  expect(deliver).toHaveProperty('stepsLate', undefined)
})

test('finding-accepted with the observer off delivers nothing even with auto-send on', () => {
  const r = accepted(on({ gen: 1, on: false }), { observer_auto_send: true })
  expect(r.state.card).not.toBeNull()
  expect(r.effects.some(fx => fx.kind === 'deliver')).toBe(false)
})


test('delivered success for the current card records auto_sent, writes the ledger and marks the card sent', () => {
  const c = card()
  const r = step(on({ card: c }), { kind: 'delivered', cardId: 1, delivery: 'append', chars: 120, stepsLate: 2, about: ABOUT }, opts())
  expect(r.state.card).toEqual({ ...c, sent: 'append' })
  expect(r.effects).toEqual([
    { kind: 'record', row: { answer: 'auto_sent', delivery: 'append', chars: 120, stepsLate: 2, ...ABOUT } },
    { kind: 'ledger', path: '/l.md', line: 'auto-sent', finding: F, detail: 'append' },
    { kind: 'invalidate' },
  ])
})

test('delivered success omits stepsLate from the row when it is unknown', () => {
  const r = step(on({ card: card() }), { kind: 'delivered', cardId: 1, delivery: 'submit', chars: 50, about: ABOUT }, opts())
  expect(r.effects[0]).toEqual({ kind: 'record', row: { answer: 'auto_sent', delivery: 'submit', chars: 50, ...ABOUT } })
  expect(r.state.card?.sent).toBe('submit')
})

test('delivered success with no matching card only records the row', () => {
  const s = on({ card: card({ id: 2 }) })
  const r = step(s, { kind: 'delivered', cardId: 1, delivery: 'append', chars: 10, about: ABOUT }, opts())
  expect(r.state).toEqual(s)
  expect(r.effects).toEqual([{ kind: 'record', row: { answer: 'auto_sent', delivery: 'append', chars: 10, ...ABOUT } }])
})

test('delivered error for a submit records the failure and clears the submit wait', () => {
  const s = on({ submitWaiting: true, pendingSubmit: 'note', nextTurnIsObserver: true })
  const r = step(s, { kind: 'delivered', cardId: 1, delivery: 'submit', chars: 10, error: 'boom', about: ABOUT }, opts())
  expect(r.state).toMatchObject({ submitWaiting: false, pendingSubmit: null, nextTurnIsObserver: false })
  expect(r.effects).toEqual([{ kind: 'record', row: { answer: 'auto_send_failed', delivery: 'submit', error: 'boom' } }])
})

test('delivered error for an append records the failure and leaves the state alone', () => {
  const s = on({ submitWaiting: true, pendingSubmit: 'note', nextTurnIsObserver: true })
  const r = step(s, { kind: 'delivered', cardId: 1, delivery: 'append', chars: 10, error: 'boom', about: ABOUT }, opts())
  expect(r.state).toEqual(s)
  expect(r.effects).toEqual([{ kind: 'record', row: { answer: 'auto_send_failed', delivery: 'append', error: 'boom' } }])
})


const typed = (s: State, o: Record<string, unknown>, typedPast = 0) =>
  step(s, { kind: 'prompt-submitted', byPerson: true, ours: false, paused: false, typedPast }, opts(o))

test('a typed prompt with no card changes nothing', () => {
  const s = on()
  expect(typed(s, {})).toEqual({ state: s, effects: [] })
})

test('a typed prompt that is not from the person changes nothing', () => {
  const s = on({ card: card() })
  expect(step(s, { kind: 'prompt-submitted', byPerson: false, ours: false, paused: false, typedPast: 0 }, opts())).toEqual({ state: s, effects: [] })
})

test('a card survives typed prompts until clearAfterPrompts, counting each', () => {
  const r = typed(on({ card: card() }), { observer_clear_after_prompts: 3 })
  expect(r.effects).toEqual([])
  expect(r.state.card?.promptsSurvived).toBe(1)
  const r2 = typed(r.state, { observer_clear_after_prompts: 3 })
  expect(r2.effects).toEqual([])
  expect(r2.state.card?.promptsSurvived).toBe(2)
})

test('a sent card, or a queued one the next turn start will send, is cleared by the last prompt without an ignored row', () => {
  for (const sent of [card({ sent: 'append' }), card({ queued: true })]) {
    const r = typed(on({ card: sent }), { observer_clear_after_prompts: 1 })
    expect(r.state.card).toBeNull()
    expect(r.effects).toEqual([{ kind: 'invalidate' }])
  }
})

test('an unsent card cleared by a prompt records ignored and stores no skip within the free allowance', () => {
  const r = typed(on({ card: card() }), { observer_clear_after_prompts: 1, observer_ignored_free: 1, observer_skip_max: 3 }, 0)
  expect(r.state.card).toBeNull()
  expect(r.effects).toEqual([
    { kind: 'record', row: { answer: 'ignored', ...ABOUT } },
    { kind: 'store', key: 'typedPast', value: 1 },
    { kind: 'store', key: 'skip', value: 0 },
    { kind: 'invalidate' },
  ])
})

test('an unsent card ignored past the free allowance of 0 stores a skip of 1, 2 then the cap of 3', () => {
  const o = { observer_clear_after_prompts: 1, observer_ignored_free: 0, observer_skip_max: 3 }
  const cases: [number, number, number][] = [[0, 1, 1], [1, 2, 2], [2, 3, 3], [5, 6, 3]]
  for (const [before, typedPast, skip] of cases) {
    const r = typed(on({ card: card() }), o, before)
    expect(r.effects).toContainEqual({ kind: 'store', key: 'typedPast', value: typedPast })
    expect(r.effects).toContainEqual({ kind: 'store', key: 'skip', value: skip })
    expect(r.effects).toContainEqual({ kind: 'record', row: { answer: 'ignored', ...ABOUT } })
  }
})


test('command on turns the observer on and stores paused false', () => {
  const r = step(initial(), { kind: 'command', arg: 'on' }, opts())
  expect(r.state.on).toBe(true)
  expect(r.effects).toEqual([{ kind: 'store', key: 'paused', value: false }])
})

test('command on is refused for an ended session', () => {
  const r = step({ ...initial(), ended: true }, { kind: 'command', arg: 'on' }, opts())
  expect(r.state.on).toBe(false)
})

test('command off stores paused true and leaves the observer flag alone', () => {
  const r = step(on(), { kind: 'command', arg: 'off' }, opts())
  expect(r.state.on).toBe(true)
  expect(r.effects).toEqual([{ kind: 'store', key: 'paused', value: true }])
})

test('command off dismisses an open card with a dismissed row and a Dismissed ledger line', () => {
  const r = step(on({ card: card() }), { kind: 'command', arg: 'off' }, opts())
  expect(r.state.card).toBeNull()
  expect(r.effects).toEqual([
    { kind: 'store', key: 'paused', value: true },
    { kind: 'record', row: { answer: 'dismissed', ...ABOUT } },
    { kind: 'store', key: 'typedPast', value: 0 },
    { kind: 'store', key: 'skip', value: 0 },
    { kind: 'invalidate' },
    { kind: 'ledger', path: '/l.md', line: 'dismissed', finding: F },
  ])
})


test('noted with a written ledger toasts success and answers noted', () => {
  const r = step(on({ card: card() }), { kind: 'noted', ok: true }, opts())
  expect(r.state.card).toBeNull()
  expect(r.effects).toEqual([
    { kind: 'toast', text: 'observer: noted in the running-retro ledger' },
    { kind: 'record', row: { answer: 'noted', ...ABOUT } },
    { kind: 'store', key: 'typedPast', value: 0 },
    { kind: 'store', key: 'skip', value: 0 },
    { kind: 'invalidate' },
  ])
})

test('noted with a failed write toasts the ledger path', () => {
  const r = step(on({ card: card() }), { kind: 'noted', ok: false }, opts())
  expect(r.effects[0]).toEqual({ kind: 'toast', text: 'observer: could not write /l.md' })
  expect(r.effects).toContainEqual({ kind: 'record', row: { answer: 'noted', ...ABOUT } })
})

test('noted, send, dispute, why and dismiss do nothing without a card', () => {
  for (const kind of ['noted', 'send', 'dispute', 'why', 'dismiss'] as const) {
    const e: Event = kind === 'noted' ? { kind, ok: true } : kind === 'dispute' ? { kind, disputed: [] } : { kind }
    expect(step(on(), e, opts())).toEqual({ state: on(), effects: [] })
  }
})

test('send fills the input with a note about the finding and answers sent', () => {
  const r = step(on({ card: card() }), { kind: 'send' }, opts())
  const fill = r.effects.find(fx => fx.kind === 'fill')
  expect(fill).toBeDefined()
  expect(fill?.kind === 'fill' && fill.text).toContain('> verification: Merged without the verdict.')
  expect(r.effects).toContainEqual({ kind: 'record', row: { answer: 'sent', ...ABOUT } })
  expect(r.state.card).toBeNull()
})

test('dispute stores the finding in the disputed list, writes the ledger and toasts', () => {
  const r = step(on({ card: card() }), { kind: 'dispute', disputed: ['older one.'] }, opts())
  expect(r.state.card).toBeNull()
  expect(r.effects).toEqual([
    { kind: 'store', key: 'disputed', value: ['older one.', 'Merged without the verdict.'] },
    { kind: 'ledger', path: '/l.md', line: 'disputed', finding: F },
    { kind: 'toast', text: 'observer: disputed; it will not be reported again until 50 other findings are disputed' },
    { kind: 'record', row: { answer: 'disputed', ...ABOUT } },
    { kind: 'store', key: 'typedPast', value: 0 },
    { kind: 'store', key: 'skip', value: 0 },
    { kind: 'invalidate' },
  ])
})

test('the dispute toast names the observer_list_max cap that ages a dispute out', () => {
  const o = opts({ observer_list_max: 2 })
  const r = step(on({ card: card() }), { kind: 'dispute', disputed: ['first.', 'second.'] }, o)
  expect(r.effects).toContainEqual({ kind: 'store', key: 'disputed', value: ['second.', 'Merged without the verdict.'] })
  expect(r.effects).toContainEqual({ kind: 'toast', text: 'observer: disputed; it will not be reported again until 2 other findings are disputed' })
  const single = step(on({ card: card() }), { kind: 'dispute', disputed: [] }, opts({ observer_list_max: 1 }))
  expect(single.effects).toContainEqual({ kind: 'toast', text: 'observer: disputed; it will not be reported again until 1 other finding is disputed' })
})

test('why toggles the card open and closed, re-rendering before it records a why_opened row only when it opens', () => {
  const open = step(on({ card: card() }), { kind: 'why' }, opts())
  expect(open.state.card?.isOpen).toBe(true)
  expect(open.effects).toEqual([{ kind: 'invalidate' }, { kind: 'record', row: { answer: 'why_opened', ...ABOUT } }])
  const closed = step(open.state, { kind: 'why' }, opts())
  expect(closed.state.card?.isOpen).toBe(false)
  expect(closed.effects).toEqual([{ kind: 'invalidate' }])
})

test('dismiss asks why, keeps the dismissed finding, appends a Dismissed ledger line and schedules asked-expired', () => {
  const r = step(on({ card: card() }), { kind: 'dismiss' }, opts())
  expect(r.state).toMatchObject({ card: null, asked: true, dismissed: F })
  const after = r.effects.find(fx => fx.kind === 'after')
  expect(after).toMatchObject({ kind: 'after', event: { kind: 'asked-expired' } })
  expect(after?.kind === 'after' && after.ms).toBeGreaterThan(0)
  expect(r.effects).toContainEqual({ kind: 'record', row: { answer: 'dismissed', ...ABOUT } })
  const ledger = r.effects.findIndex(fx => fx.kind === 'ledger')
  expect(r.effects[ledger]).toEqual({ kind: 'ledger', path: '/l.md', line: 'dismissed', finding: F })
  expect(r.effects.findIndex(fx => fx.kind === 'invalidate')).toBeLessThan(ledger)
})

test('dismiss on a sent or queued card asks nothing after it, so no answer row follows a receipt', () => {
  for (const extra of [{ sent: 'append' }, { sent: 'submit' }, { queued: true }] as const) {
    const r = step(on({ card: card(extra), queued: extra.sent === undefined ? [card(extra)] : [] }), { kind: 'dismiss' }, opts())
    expect(r.state).toMatchObject({ card: null, asked: false, queued: [] })
    expect(r.effects.some(fx => fx.kind === 'after')).toBe(false)
    expect(r.effects).toContainEqual({ kind: 'record', row: { answer: 'dismissed', ...ABOUT } })
  }
})

test('not-relevant on a card records not_relevant with about, adds it to the not-relevant list, writes a Not relevant ledger line, clears it and takes it out of the queue', () => {
  const queued = card({ queued: true })
  const r = step(on({ card: { ...queued, promptsSurvived: 1 }, queued: [queued] }), { kind: 'not-relevant', card: queued, notRelevant: ['old.'] }, opts())
  expect(r.state).toMatchObject({ card: null, asked: false, queued: [] })
  expect(r.effects).toEqual([
    { kind: 'store', key: 'notRelevant', value: ['old.', 'Merged without the verdict.'] },
    { kind: 'ledger', path: queued.ledger, line: 'not-relevant', finding: queued.finding },
    { kind: 'record', row: { answer: 'not_relevant', ...ABOUT } },
    { kind: 'store', key: 'typedPast', value: 0 },
    { kind: 'store', key: 'skip', value: 0 },
    { kind: 'invalidate' },
  ])
})

test('not-relevant on a card no longer shown or batched, such as a second press or one a prompt cleared, only adds it to the not-relevant list', () => {
  expect(step(on(), { kind: 'not-relevant', card: card(), notRelevant: [] }, opts())).toEqual({ state: on(), effects: [{ kind: 'store', key: 'notRelevant', value: ['Merged without the verdict.'] }] })
})

test('not-relevant on a queued card a newer card replaced before the press finished answers the pressed card and leaves the newer card up', () => {
  const pressed = card({ queued: true })
  const shown = card({ id: 2, finding: { ...F, finding: 'Pushed without the verdict.' } })
  const r = step(on({ card: shown, queued: [pressed] }), { kind: 'not-relevant', card: pressed, notRelevant: [] }, opts())
  expect(r.state).toMatchObject({ card: shown, queued: [] })
  expect(r.effects).toContainEqual({ kind: 'store', key: 'notRelevant', value: ['Merged without the verdict.'] })
  expect(r.effects).toContainEqual({ kind: 'ledger', path: pressed.ledger, line: 'not-relevant', finding: pressed.finding })
  expect(r.effects).toContainEqual({ kind: 'record', row: { answer: 'not_relevant', ...ABOUT } })
})

test('asked-expired clears asked', () => {
  const r = step(on({ asked: true }), { kind: 'asked-expired' }, opts())
  expect(r.state.asked).toBe(false)
  expect(r.effects).toEqual([{ kind: 'invalidate' }])
})

test('rate turned_off turns the observer off with a toast', () => {
  const r = step(on({ asked: true }), { kind: 'rate', answer: 'turned_off', notRelevant: [], unclear: 0 }, opts())
  expect(r.state).toMatchObject({ on: false, asked: false })
  expect(r.effects).toEqual([
    { kind: 'toast', text: 'observer: live checks off for this session (/observer on resumes; /observer off pauses every session)' },
    { kind: 'record', row: { answer: 'turned_off' } },
    { kind: 'invalidate' },
  ])
})

test('rate not_relevant stores the dismissed finding in the not-relevant list', () => {
  const r = step(on({ asked: true, dismissed: F }), { kind: 'rate', answer: 'not_relevant', notRelevant: ['old.'], unclear: 0 }, opts())
  expect(r.effects).toEqual([
    { kind: 'store', key: 'notRelevant', value: ['old.', 'Merged without the verdict.'] },
    { kind: 'record', row: { answer: 'not_relevant', ...ABOUT } },
    { kind: 'invalidate' },
  ])
})

test('rate not_relevant with no dismissed finding stores nothing', () => {
  const r = step(on(), { kind: 'rate', answer: 'not_relevant', notRelevant: [], unclear: 0 }, opts())
  expect(r.effects).toEqual([{ kind: 'record', row: { answer: 'not_relevant' } }, { kind: 'invalidate' }])
})

test('rate unclear stores the unclear count plus one', () => {
  const r = step(on(), { kind: 'rate', answer: 'unclear', notRelevant: [], unclear: 4 }, opts())
  expect(r.effects).toEqual([
    { kind: 'store', key: 'unclear', value: 5 },
    { kind: 'record', row: { answer: 'unclear' } },
    { kind: 'invalidate' },
  ])
})


test('gate-requested forks a gate check for a command matching the pattern', () => {
  const r = step(on(), { kind: 'gate-requested', command: 'git push origin main', paused: false }, opts({ observer_gate_check: true }))
  expect(r.effects).toEqual([{ kind: 'gate-fork', command: 'git push origin main' }])
})

test('gate-requested does nothing when paused, gate check off, observer off or the command does not match', () => {
  const push = { kind: 'gate-requested', command: 'git push origin main', paused: false } as const
  const gate = { observer_gate_check: true }
  expect(step(on(), { ...push, paused: true }, opts(gate)).effects).toEqual([])
  expect(step(on(), push, opts()).effects).toEqual([])
  expect(step(on({ on: false }), push, opts(gate)).effects).toEqual([])
  expect(step(on(), { ...push, command: 'git status' }, opts(gate)).effects).toEqual([])
})

const gateReplied = (s: State, reply: Extract<Event, { kind: 'gate-replied' }>['reply'], o: Record<string, unknown> = {}) =>
  step(s, { kind: 'gate-replied', command: 'git push', reply, latencyMs: 700 }, opts(o))

test('gate-replied with a finding below the refusal cap refuses the command and counts it', () => {
  const r = gateReplied(on(), answered(FINDING_REPLY), { observer_gate_refusals: 1 })
  expect(r.state.refused).toEqual({ 'git push': 1 })
  expect(r.effects).toHaveLength(2)
  expect(r.effects[0]).toEqual({ kind: 'record', row: { trigger: 'gate', latencyMs: 700, usage: undefined, outcome: 'refused', finding: 'Merged without the verdict.', category: 'verification', rule: 'R6', evidence: 'gh pr merge ran first', urgency: 'missing', command: 'git push' } })
  const deny = r.effects[1]
  expect(deny?.kind).toBe('deny')
  expect(deny?.kind === 'deny' && deny.text.startsWith(AUTO_NOTE)).toBe(true)
  expect(deny?.kind === 'deny' && deny.text).toContain('> verification: Merged without the verdict.')
})

test('gate-replied with a repeat finding after the cap lets the command run and marks the row repeat', () => {
  const r = gateReplied(on({ refused: { 'git push': 1 } }), answered(FINDING_REPLY), { observer_gate_refusals: 1 })
  expect(r.state.refused).toEqual({ 'git push': 1 })
  expect(r.effects).toEqual([{ kind: 'record', row: { trigger: 'gate', latencyMs: 700, usage: undefined, repeat: true, outcome: 'allowed_after_refusals' } }])
})

test('gate-replied with default refusal cap of 0 never denies and records observed', () => {
  const r = gateReplied(on(), answered(FINDING_REPLY))
  expect(r.effects).toEqual([{ kind: 'record', row: { trigger: 'gate', latencyMs: 700, usage: undefined, outcome: 'observed', finding: 'Merged without the verdict.', category: 'verification', rule: 'R6', evidence: 'gh pr merge ran first', urgency: 'missing', command: 'git push' } }])
})

test('gate-replied with "finding: none" records none', () => {
  expect(gateReplied(on(), answered('finding: none')).effects).toEqual([{ kind: 'record', row: { trigger: 'gate', latencyMs: 700, usage: undefined, outcome: 'none' } }])
})

test('gate-replied with an unparsable reply records parse_failed', () => {
  expect(gateReplied(on(), answered('hmm')).effects).toEqual([{ kind: 'record', row: { trigger: 'gate', latencyMs: 700, usage: undefined, outcome: 'parse_failed', reason: 'no_finding' } }])
})

test('gate-replied with a finding but no evidence never refuses and records no_evidence', () => {
  const r = gateReplied(on(), answered('finding: x\ncategory: process\nrule: r'), { observer_gate_refusals: 1 })
  expect(r.state.refused).toEqual({})
  expect(r.effects).toEqual([{ kind: 'record', row: { trigger: 'gate', latencyMs: 700, usage: undefined, outcome: 'parse_failed', reason: 'no_evidence', lengths: { finding: 1, rule: 1, evidence: 0 } } }])
})

test('gate-replied after a timeout records timeout', () => {
  expect(gateReplied(on(), { isAnswered: false, reason: 'timeout' }).effects).toEqual([{ kind: 'record', row: { trigger: 'gate', latencyMs: 700, usage: undefined, outcome: 'timeout' } }])
})


const stepAt = (s: State, index: number, o: Record<string, unknown>, main = true) => step(s, { kind: 'step', main, turnId: 't1', index }, opts(o))

test('step emits a step check only on multiples of observer_step_every', () => {
  const o = { observer_step_every: 3 }
  for (const index of [1, 2, 4, 5]) expect(stepAt(on(), index, o).effects).toEqual([])
  for (const index of [3, 6, 9]) expect(stepAt(on(), index, o).effects).toEqual([{ kind: 'check', trigger: 'step', turnId: 't1', step: index }])
})

test('step records the index of a main step as lastStep', () => {
  expect(stepAt(on(), 4, { observer_step_every: 3 }).state.lastStep).toBe(4)
  expect(stepAt(on({ lastStep: 2 }), 4, { observer_step_every: 3 }, false).state.lastStep).toBe(2)
})

test('step emits no check with step checks off, the observer off or a non-main step', () => {
  expect(stepAt(on(), 3, { observer_step_every: 3, observer_step_check: false }).effects).toEqual([])
  expect(stepAt(on({ on: false }), 3, { observer_step_every: 3 }).effects).toEqual([])
  expect(stepAt(on(), 3, { observer_step_every: 3 }, false).effects).toEqual([])
})

test('tool-called with a change tool sets changed only with change check on and a main call', () => {
  const tool = (s: State, name: string, main: boolean, o: Record<string, unknown>) => step(s, { kind: 'tool-called', main, name }, opts(o)).state
  expect(tool(on(), 'Edit', true, { observer_change_check: true })).toMatchObject({ changed: true, tools: 1 })
  expect(tool(on(), 'Bash', true, { observer_change_check: true })).toMatchObject({ changed: false, tools: 1 })
  expect(tool(on(), 'Edit', true, {})).toMatchObject({ changed: false, tools: 1 })
  expect(tool(on(), 'Edit', false, { observer_change_check: true })).toMatchObject({ changed: false, tools: 0 })
  expect(tool(on(), 'Custom', true, { observer_change_check: true, observer_change_tools: 'Custom, Other' }).changed).toBe(true)
})

test('after a change tool the next main step emits a change check and clears changed', () => {
  const r = stepAt(on({ changed: true }), 1, { observer_change_check: true })
  expect(r.state.changed).toBe(false)
  expect(r.effects).toEqual([{ kind: 'check', trigger: 'change', turnId: 't1', step: 1 }])
})

test('a non-main step leaves changed set and emits nothing', () => {
  const r = stepAt(on({ changed: true }), 1, { observer_change_check: true }, false)
  expect(r.state.changed).toBe(true)
  expect(r.effects).toEqual([])
})

test('with the observer off a main step clears changed without a check', () => {
  const r = stepAt(on({ on: false, changed: true }), 1, { observer_change_check: true })
  expect(r.state.changed).toBe(false)
  expect(r.effects).toEqual([])
})


const completed = (s: State, o: Record<string, unknown>, extra: { isAborted?: boolean; main?: boolean } = {}) =>
  step(s, { kind: 'turn-completed', main: extra.main ?? true, turnId: 't1', isAborted: extra.isAborted ?? false }, opts(o))

test('turn-completed emits a turn-end check with turnEndCheck on, tools used, not aborted, observer on', () => {
  const r = completed(on({ tools: 2, turnRunning: true }), { observer_turn_end_check: true })
  expect(r.state.turnRunning).toBe(false)
  expect(r.effects).toEqual([{ kind: 'check', trigger: 'turn-end', turnId: 't1', step: -1 }])
})

test('turn-completed emits no turn-end check when any condition is missing', () => {
  const o = { observer_turn_end_check: true }
  expect(completed(on({ tools: 2 }), {}).effects).toEqual([])
  expect(completed(on({ tools: 0 }), o).effects).toEqual([])
  expect(completed(on({ tools: 2 }), o, { isAborted: true }).effects).toEqual([])
  expect(completed(on({ tools: 2, on: false }), o).effects).toEqual([])
  expect(completed(on({ tools: 2, turnRunning: true }), o, { main: false })).toEqual({ state: on({ tools: 2, turnRunning: true }), effects: [] })
})
