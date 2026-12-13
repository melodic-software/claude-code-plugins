import { expect, test } from 'claude-code/testing'

import { AUTO_NOTE, noteFor, type Finding } from './observer-live.js'
import { type Effect, type Event, type Options, type State, initial, readOptions, step } from './observer-machine.js'

const finding = (text: string): Finding => ({ finding: text, category: 'process', rule: 'R1', evidence: 'e' })

const play = (s: State, events: readonly Event[], o: Options) => {
  const effects: Effect[] = []
  for (const e of events) {
    const r = step(s, e, o)
    s = r.state
    effects.push(...r.effects)
  }
  return { state: s, effects }
}

const deliveries = (effects: readonly Effect[]) => effects.flatMap(fx => (fx.kind === 'deliver' ? [fx] : []))

const turn = (turnId: string, text = ''): Event[] => [
  { kind: 'turn-started', main: true, turnId, text, paused: false },
  { kind: 'turn-completed', main: true, turnId, isAborted: false },
]

const check = (turnId: string, ...found: Finding[]): Event[] => {
  const req = { trigger: 'turn-end' as const, turnId, step: -1, gen: 0, open: null }
  return [
    { kind: 'check-requested', trigger: 'turn-end', turnId, step: -1, paused: false, skip: 0 },
    ...found.map(f => ({ kind: 'finding-accepted' as const, req, finding: f, ledger: '/l.md' })),
    { kind: 'check-finished', paused: false },
  ]
}

const observerTurn = (turnId: string): Event[] => [{ kind: 'prompt-submitted', byPerson: false, ours: true, paused: false, typedPast: 0 }, ...turn(turnId)]

const afterObserverTurn = (o: Options) => play(initial(), [{ kind: 'session-started' }, ...turn('t1'), ...check('t1', finding('First.')), ...observerTurn('t2')], o)

const opts = (extra: Record<string, unknown> = {}) => readOptions({ observer_auto_send: true, ...extra }).options

test('observer_followup_turns defaults to 1, takes 0, and rejects a negative count', () => {
  expect(readOptions({}).options.followupTurns).toBe(1)
  expect(readOptions({ observer_followup_turns: 0 }).options.followupTurns).toBe(0)
  expect(readOptions({ observer_followup_turns: -1 }).invalid).toEqual(['observer_followup_turns'])
})

test('one finding after an observer turn starts exactly one follow-up submit once its check settles', () => {
  const o = opts()
  const before = afterObserverTurn(o)
  expect(deliveries(before.effects)).toHaveLength(1)
  const r = play(before.state, check('t2', finding('Second.')), o)
  expect(deliveries(r.effects)).toEqual([expect.objectContaining({ delivery: 'submit', text: noteFor(finding('Second.'), 'plugin', AUTO_NOTE), held: 1 })])
  expect(r.state.submitWaiting).toBe(true)
})

test('three findings that arrive while a check is in flight go out together in one submit after it settles', () => {
  const o = opts()
  const s = afterObserverTurn(o).state
  const req = { trigger: 'turn-end' as const, turnId: 't2', step: -1, gen: 0, open: null }
  const three = ['A one.', 'B two.', 'C three.'].map(finding)
  const pending = play(s, [{ kind: 'check-requested', trigger: 'turn-end', turnId: 't2', step: -1, paused: false, skip: 0 }, ...three.map(f => ({ kind: 'finding-accepted' as const, req, finding: f, ledger: '/l.md' }))], o)
  expect(deliveries(pending.effects)).toEqual([])
  const settled = step(pending.state, { kind: 'check-finished', paused: false }, o)
  const sent = deliveries(settled.effects)
  expect(sent).toHaveLength(1)
  expect(sent[0]).toMatchObject({ delivery: 'submit', held: 3, text: three.map(f => noteFor(f, 'plugin', AUTO_NOTE)).join('\n\n') })
  const row = step(settled.state, { kind: 'delivered', cardId: sent[0]!.cardId, delivery: 'submit', chars: 10, held: 3, about: sent[0]!.about }, o).effects
  expect(row).toContainEqual({ kind: 'record', row: expect.objectContaining({ answer: 'auto_sent', delivery: 'submit', held: 3 }) })
})

test('a finding after the follow-up turn, with the budget spent, is appended and marked queued', () => {
  const o = opts()
  const s = afterObserverTurn(o).state
  const spent = play(s, [...check('t2', finding('Second.')), ...observerTurn('t3')], o).state
  const r = play(spent, check('t3', finding('Third.')), o)
  expect(deliveries(r.effects)).toEqual([expect.objectContaining({ delivery: 'append' })])
  expect(r.state.card?.queued).toBe(true)
})

test('a turn the person starts resets the follow-up budget', () => {
  const o = opts()
  const s = afterObserverTurn(o).state
  const spent = play(s, [...check('t2', finding('Second.')), ...observerTurn('t3')], o).state
  const later = play(spent, [...turn('t4', 'next task'), ...check('t4', finding('Fourth.')), ...observerTurn('t5')], o).state
  const r = play(later, check('t5', finding('Fifth.')), o)
  expect(deliveries(r.effects)).toEqual([expect.objectContaining({ delivery: 'submit', held: 1 })])
})

test('a follow-up carries the findings deferred during the observer turn in the same prompt', () => {
  const o = opts({ observer_defer_kinds: 'improvement' })
  const s = play(initial(), [{ kind: 'session-started' }, ...turn('t1'), ...check('t1', finding('First.')), { kind: 'prompt-submitted', byPerson: false, ours: true, paused: false, typedPast: 0 }, { kind: 'turn-started', main: true, turnId: 't2', text: '', paused: false }], o).state
  const deferred: Finding = { finding: 'Slow step.', category: 'improvement', rule: 'R', evidence: 'E' }
  const mid = play(s, [...check('t2', deferred), { kind: 'turn-completed', main: true, turnId: 't2', isAborted: false }], o)
  expect(deliveries(mid.effects)).toEqual([])
  const r = play(mid.state, check('t2', finding('Second.')), o)
  expect(deliveries(r.effects)).toEqual([expect.objectContaining({ delivery: 'submit', held: 2, text: [noteFor(deferred, 'plugin', AUTO_NOTE), noteFor(finding('Second.'), 'plugin', AUTO_NOTE)].join('\n\n') })])
})

test('observer off or pause before the check settles submits nothing', () => {
  const o = opts()
  const s = afterObserverTurn(o).state
  const req = { trigger: 'turn-end' as const, turnId: 't2', step: -1, gen: 0, open: null }
  const held = play(s, [{ kind: 'check-requested', trigger: 'turn-end', turnId: 't2', step: -1, paused: false, skip: 0 }, { kind: 'finding-accepted', req, finding: finding('Second.'), ledger: '/l.md' }], o).state
  expect(deliveries(play(held, [{ kind: 'command', arg: 'off' }, { kind: 'check-finished', paused: true }], o).effects)).toEqual([])
  expect(deliveries(step(held, { kind: 'check-finished', paused: true }, o).effects)).toEqual([])
  expect(deliveries(step(held, { kind: 'check-finished', paused: false }, o).effects)).toHaveLength(1)
})

test('a person turn that starts while findings are held appends them only when the observer is on and not paused', () => {
  const o = opts()
  const s = afterObserverTurn(o).state
  const req = { trigger: 'turn-end' as const, turnId: 't2', step: -1, gen: 0, open: null }
  const held = play(s, [{ kind: 'check-requested', trigger: 'turn-end', turnId: 't2', step: -1, paused: false, skip: 0 }, { kind: 'finding-accepted', req, finding: finding('Second.'), ledger: '/l.md' }], o).state
  const start = (paused: boolean): Event => ({ kind: 'turn-started', main: true, turnId: 't3', text: 'next task', paused })
  expect(deliveries(step(held, start(false), o).effects)).toEqual([expect.objectContaining({ delivery: 'append', held: 1 })])
  expect(deliveries(step(held, start(true), o).effects)).toEqual([])
  expect(deliveries(play(held, [{ kind: 'command', arg: 'off' }, start(false)], o).effects)).toEqual([])
  expect(step(held, start(true), o).state.held).toEqual([])
})
