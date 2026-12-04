import { expect, test } from 'claude-code/testing'
import cases from '../scripts/context-zone.fixtures.mjs'
import { compactWindowOf, resolveZone, usedPercent } from './zone.ts'

const NOW = 1_791_050_400
const iso = (s: number) => new Date(s * 1000).toISOString().replace(/\.\d{3}Z$/, 'Z')

const text = (value: unknown): string | null => {
  if (value === null) return null
  if (typeof value === 'object' && !Array.isArray(value)) {
    const v = value as Record<string, unknown>
    if ('raw' in v) return String(v.raw)
    const m = typeof v.captured_at === 'string' ? /^@now([+-]\d+)?$/.exec(v.captured_at) : null
    if (m) return JSON.stringify({ ...v, captured_at: iso(NOW + Number(m[1] ?? 0)) })
  }
  return JSON.stringify(value)
}

type Case = { name: string; sid: string; snapshot: unknown; zones: unknown; word: string; notices: string[] }

test('fixture: the shared file holds at least 100 cases', () => {
  expect((cases as Case[]).length).toBeGreaterThanOrEqual(100)
})

for (const c of cases as Case[]) {
  test(`fixture: ${c.name}`, () => {
    expect(resolveZone({ sid: c.sid, snapshot: text(c.snapshot), zones: text(c.zones), nowSec: NOW })).toEqual({ word: c.word, notices: c.notices })
  })
}

test('used percent: input tokens over the auto-compact window, rounded to a whole percentage', () => {
  expect([
    usedPercent(81_287, 1_000_000, 400_000),
    usedPercent(15_500, 200_000, undefined),
    usedPercent(15_500, 200_000, 200_000),
    usedPercent(81_287, 1_000_000, 0),
    usedPercent(81_287, 1_000_000, 2_000_000),
  ]).toEqual([20, 8, 8, 8, 8])
})

test('used percent: unknown without input tokens or a window, and capped at 100 past the window', () => {
  expect([usedPercent(undefined, 200_000, 100_000), usedPercent(5, 0, undefined), usedPercent(450_000, 1_000_000, 400_000)]).toEqual([
    undefined,
    undefined,
    100,
  ])
})

test('compact window: only a positive window no larger than the model window counts', () => {
  expect([compactWindowOf(1_000_000, 400_000), compactWindowOf(1_000_000, 1_000_000), compactWindowOf(1_000_000, 0), compactWindowOf(1_000_000, 2_000_000), compactWindowOf(1_000_000, undefined)]).toEqual([
    400_000,
    1_000_000,
    undefined,
    undefined,
    undefined,
  ])
})

const fresh = (capturedAt: string) =>
  JSON.stringify({ captured_at: capturedAt, session_id: 's1', context_window: { used_percentage: 20, current_usage: {} } })
test('captured_at: a calendar-invalid value that would normalize into the window reads unknown', () => {
  const marchSecond = Date.parse('2026-03-02T00:00:30Z') / 1000
  expect(resolveZone({ sid: 's1', snapshot: fresh('2026-02-30T00:00:00Z'), zones: null, nowSec: marchSecond }).word).toBe('unknown')
  expect(resolveZone({ sid: 's1', snapshot: fresh('2026-03-02T00:00:00Z'), zones: null, nowSec: marchSecond }).word).toBe('light')
  const nextMinute = Date.parse('2026-10-04T00:00:30Z') / 1000
  expect(resolveZone({ sid: 's1', snapshot: fresh('2026-10-03T23:59:60Z'), zones: null, nowSec: nextMinute }).word).toBe('unknown')
  expect(resolveZone({ sid: 's1', snapshot: fresh('2026-10-03T24:00:00Z'), zones: null, nowSec: nextMinute }).word).toBe('unknown')
})

test('staleness: 600 s old is fresh, 601 s old and 61 s in the future are not', () => {
  const at = (offset: number) => resolveZone({ sid: 's1', snapshot: fresh(iso(NOW + offset)), zones: null, nowSec: NOW }).word
  expect([at(-600), at(-601), at(60), at(61)]).toEqual(['light', 'unknown', 'light', 'unknown'])
})
