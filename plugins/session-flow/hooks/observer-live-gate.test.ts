import { type Engine, expect } from 'claude-code/testing'

import { answer, LIVE, live, settle, start, test, turn, world } from './observer-live-test-helpers.js'

const push = ($: Engine) => $.tool.call({ tool: 'Bash', command: 'git push origin feat/x' })
const reply = (category: string, urgency?: string) =>
  `finding: Pushed before the review.\ncategory: ${category}\nrule: R2 review before push\nsource: AGENTS.md > Pull requests\nevidence: git push origin feat/x${urgency === undefined ? '' : `\nurgency: ${urgency}`}`
const REFUSING = { observer_gate_check: true, observer_gate_refusals: 1, observer_skill_check: true }
const gateRows = (w: ReturnType<typeof world>) => live(w).filter(r => r.trigger === 'gate')

test('at observer_gate_refusals 1 a digest or next finding is observed and the command runs', { options: REFUSING }, async ($, on) => {
  const w = world(on)
  await start($)
  await turn($, 't1')
  w.replies.push(answer(reply('process', 'digest')), answer(reply('process', 'next')))
  expect(await push($)).not.toHaveProperty('deny')
  expect(await push($)).not.toHaveProperty('deny')
  expect(gateRows(w).map(r => [r.outcome, r.urgency])).toEqual([
    ['observed', 'digest'],
    ['observed', 'next'],
  ])
})

test('at observer_gate_refusals 1 a finding in a category whose ceiling is band is observed whatever its urgency', { options: { ...REFUSING, observer_route_ceilings: 'skill:band' } }, async ($, on) => {
  const w = world(on)
  await start($)
  await turn($, 't1')
  w.replies.push(answer(reply('skill', 'now')), answer(reply('skill')))
  expect(await push($)).not.toHaveProperty('deny')
  expect(await push($)).not.toHaveProperty('deny')
  expect(gateRows(w).map(r => r.outcome)).toEqual(['observed', 'observed'])
})

test('a now finding is refused at the gate even in a category whose ceiling is next, and so is one with no urgency line', { options: REFUSING }, async ($, on) => {
  const w = world(on)
  await start($)
  await turn($, 't1')
  w.replies.push(answer(reply('skill', 'now')))
  expect(await push($)).toHaveProperty('deny')
  w.replies.push(answer(reply('process').replace('Pushed before', 'Pushed again before')))
  expect(await $.tool.call({ tool: 'Bash', command: 'git push origin feat/y' })).toHaveProperty('deny')
  expect(gateRows(w).map(r => [r.outcome, r.urgency])).toEqual([
    ['refused', 'now'],
    ['refused', 'missing'],
  ])
})

test('gate rows carry the redacted rule, evidence, source and urgency, each cut to observer_field_max', { options: { observer_gate_check: true, observer_field_max: 30 } }, async ($, on) => {
  const w = world(on)
  await start($)
  await turn($, 't1')
  w.replies.push(answer('finding: Pushed early.\ncategory: process\nrule: R2 review before every push to any branch\nsource: notes/sk-abc123.md > Pushing to shared branches\nevidence: git push sk-abc123\nurgency: now'))
  await push($)
  await settle()
  expect(gateRows(w)).toEqual([
    expect.objectContaining({ outcome: 'observed', rule: 'R2 review before every push t…', evidence: 'git push <REDACTED: API key>', source: 'notes/<REDACTED: API key>.md …', urgency: 'now' }),
  ])
  expect(w.files[LIVE]).not.toContain('sk-abc123')
})
