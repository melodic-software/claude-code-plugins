import type { ModelForkResult } from 'claude-code'
import { type Engine, expect } from 'claude-code/testing'

import { BAND, FINDING, IMPROVEMENT_FINDING, USAGE, type World, answer, bash, complete, ledgerFiles, ledgerOf, live, settle, start, step, steps, test, turn, world } from './observer-live-test-helpers.js'

const CARRIED = '"Merged without reading the pr-verify verdict." (rule: R6 merge only after the verdict (handoff Current rules); evidence: gh pr merge ran before monitor-poll --verdict)'
const staleFinding = async ($: Engine, w: World, next: () => Promise<ModelForkResult>) => {
  let release = (_: ModelForkResult) => {}
  w.replies.push(() => new Promise(r => (release = r)), next)
  await start($)
  await turn($, 't1')
  await steps($, 't1', 6)
  await turn($, 't2')
  release({ isAnswered: true, text: FINDING, usage: USAGE })
  await settle()
  expect(ledgerFiles(w)).toEqual([])
  await steps($, 't2', 6)
}

test('a stale finding is checked again by the next check, which shows it when it still holds', async ($, on) => {
  const w = world(on)
  await staleFinding($, w, answer(FINDING))
  expect(w.forks[1]).toContain(CARRIED)
  expect(w.files[ledgerOf(w)]).toContain('Merged without reading the pr-verify verdict.')
  expect(live(w).filter(r => r.trigger).map(r => [r.outcome, r.carried])).toEqual([['stale', undefined], ['shown', true]])
})

test('a stale finding the next check no longer reports is not shown, and the check after it is not asked again', async ($, on) => {
  const w = world(on)
  await staleFinding($, w, answer('finding: none'))
  expect(w.forks[1]).toContain(CARRIED)
  expect(ledgerFiles(w)).toEqual([])
  await step($, 't2', 12)
  expect(w.forks[2]).not.toContain(CARRIED)
  expect(live(w).filter(r => r.trigger).map(r => [r.outcome, r.carried])).toEqual([['stale', undefined], ['none', true], ['none', undefined]])
})

test('a stale finding whose re-check fails is carried on to the check after it', async ($, on) => {
  const w = world(on)
  await staleFinding($, w, () => Promise.reject(new Error('fork failed')))
  await step($, 't2', 12)
  expect(w.forks[2]).toContain(CARRIED)
  expect(live(w).filter(r => r.trigger).map(r => [r.outcome, r.carried])).toEqual([['stale', undefined], ['error', true], ['none', true]])
})

test('a stale finding that cannot be redacted is left out of the checks while redaction fails, which still run and record it, and the first check that can quote it asks about it', async ($, on) => {
  const w = world(on)
  w.redactError = 'pr-verify verdict'
  await staleFinding($, w, answer('finding: none'))
  expect(w.forks[1]).not.toContain(CARRIED)
  await step($, 't2', 12)
  expect(w.forks[2]).not.toContain(CARRIED)
  delete w.redactError
  await step($, 't2', 18)
  expect(w.forks[3]).toContain(CARRIED)
  expect(live(w).filter(r => r.trigger).map(r => [r.outcome, r.carried])).toEqual([['stale', undefined], ['none', false], ['none', false], ['none', true]])
})

test('a stale "resolved: yes" still clears the finding on the band and the ledger says so', async ($, on) => {
  const w = world(on)
  let release = (_: ModelForkResult) => {}
  w.replies.push(answer(FINDING), () => new Promise(r => (release = r)))
  await start($)
  await turn($, 't1')
  await steps($, 't1', 12)
  await turn($, 't2')
  release({ isAnswered: true, text: 'finding: none\nresolved: yes', usage: USAGE })
  await settle()
  expect(live(w).filter(r => r.trigger).map(r => r.outcome)).toEqual(['shown', 'stale'])
  expect(w.files[ledgerOf(w)]).toContain('- Resolved by the assistant ')
  expect(live(w).filter(r => r.answer).map(r => r.answer)).toEqual(['resolved'])
  const ui = await $.ui.mount({ ...BAND, surface: 'terminal' })
  expect(await ui.find({ key: 'send' })).toBeUndefined()
  await ui.unmount()
})

const DEFER_AT_END = { options: { observer_auto_send: true, observer_improvement_check: true, observer_defer_kinds: 'verification,improvement', observer_turn_end_check: true } }

const deferredAtEnd = async ($: Engine, w: World, found: string) => {
  let release = (_: ModelForkResult) => {}
  w.replies.push(answer(found), () => new Promise(r => (release = r)))
  await start($)
  await turn($, 't1')
  await bash($)
  await steps($, 't1', 6)
  await complete($, 't1')
  expect(w.forks).toHaveLength(2)
  expect(w.submits).toEqual([])
  release({ isAnswered: true, text: 'finding: none', usage: USAGE })
  await settle()
}

test('a deferred now finding waits for the turn-end check in flight, which then goes stale no more', DEFER_AT_END, async ($, on) => {
  const w = world(on)
  await deferredAtEnd($, w, FINDING)
  expect(w.submits).toHaveLength(1)
  expect(w.submits[0]).toContain('> verification: Merged without reading the pr-verify verdict.')
  expect(live(w).find(r => r.answer === 'auto_sent')).toMatchObject({ delivery: 'submit', held: 1, route: 'now' })
  expect(live(w).find(r => r.trigger === 'turn-end')).toMatchObject({ outcome: 'none' })
})

test('a deferred next finding queues at the turn end though a check is in flight, the check settling sends nothing, and the next turn start carries it', DEFER_AT_END, async ($, on) => {
  const w = world(on)
  await deferredAtEnd($, w, IMPROVEMENT_FINDING)
  expect([w.submits, w.appends]).toEqual([[], []])
  await turn($, 't2')
  expect(w.appends).toHaveLength(1)
  expect(w.appends[0]).toContain('> improvement: The flaky test failure was not raised.')
  expect(live(w).find(r => r.answer === 'auto_sent')).toMatchObject({ delivery: 'append', route: 'next', queued: 1, digest: 0, oldestMs: 0 })
})
