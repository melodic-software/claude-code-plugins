import { expect, test } from 'claude-code/testing'

import { RANK_OF_WORD } from './context-zone-reader.js'
import { accountFrom, codify, commandKey, isCodified, type ContextZone, errorKey, harness, harnessInitial, harnessResume, type HarnessEvent, type HarnessState, hookRunsFrom, p95, READ_MAX, sessionCommand, transcriptScan, type Where } from './observer-harness.js'
import { AUTO_NOTE, CONTEXT_NOTE, fixLine, ledgerSection, localClock, noteFor, ruleKey, summarize } from './observer-live.js'
import { initial, readOptions, ROUTE_CEILINGS, routeOf, step } from './observer-machine.js'
import HOOK_TIMING from './observer-harness.hook-timing.js'
import TRANSCRIPT from './observer-harness.transcript.js'

const opts = (raw: Record<string, unknown> = {}) => readOptions({ observer_harness_check: true, ...raw }).options
const WSL: Where = { repo: '/srv/repo', platform: 'wsl' }
const run = (events: HarnessEvent[], raw: Record<string, unknown> = {}, s: HarnessState = harnessInitial(), where = WSL) => {
  const all = { state: s, findings: [] as ReturnType<typeof harness>['findings'], rows: [] as object[] }
  for (const e of events) {
    const r = harness(all.state, e, opts(raw), where)
    all.state = r.state
    all.findings.push(...r.findings)
    all.rows.push(...r.rows)
  }
  return all
}
const hooks = (hook: string, ms: number[]): HarnessEvent => ({ kind: 'hook-runs', runs: ms.map(n => ({ hook, ms: n })) })
const turn = (start: number, end: number, written: number, extra: Record<string, unknown> = {}): HarnessEvent[] => [
  { kind: 'turn-started', at: start },
  { kind: 'turn-completed', at: end, usage: { cache_read_input_tokens: 1000, cache_creation_input_tokens: written, model: 'm1', ...extra } },
]
const measured = (tokens: number, context?: ContextZone, rateLimits: { kind: string; percentUsed: number; resetsAt?: string }[] = []): HarnessEvent => ({ kind: 'measured', tokens, context, rateLimits })
const zone = (word: string, used_percentage: number | null, basis_source = 'auto_compact'): ContextZone => ({ zone: word, rank: RANK_OF_WORD[word]!, used_percentage, basis_source })

test('every check stays silent with observer_harness_check off', () => {
  const r = run([hooks('slow', [5000, 5000, 5000, 5000, 5000]), measured(1, zone('heavy', 99), [{ kind: 'five_hour', percentUsed: 99 }])], { observer_harness_check: false })
  expect(r.findings).toEqual([])
  expect(r.rows).toEqual([])
})

test('p95 takes the nearest-rank 95th percentile', () => {
  expect(p95([1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 100])).toBe(19)
  expect(p95([5])).toBe(5)
})

test('a hook over its p95 budget is reported once with a dedicated-session command', () => {
  const r = run([hooks('merge-guard', [100, 200, 300, 9000, 9400]), hooks('merge-guard', [100, 200, 300, 9000, 9400, 9500])])
  expect(r.findings).toHaveLength(1)
  const f = r.findings[0]!.finding
  expect(f.category).toBe('harness')
  expect(f.finding).toContain('merge-guard')
  expect(f.fix?.route).toBe('session')
  expect(f.fix?.route === 'session' && f.fix.command).toMatch(/^cd '\/srv\/repo' && claude -n hook-merge-guard "Hook merge-guard ran with p95 9400 ms/)
})

test('a hook at its budget, or with too few runs, is not reported', () => {
  expect(run([hooks('ok', [1000, 1000, 1000, 1000, 1000])]).findings).toEqual([])
  expect(run([hooks('few', [9000, 9000, 9000, 9000])]).findings).toEqual([])
  expect(run([hooks('few', [9000, 9000])], { observer_hook_min_runs: 2 }).findings).toHaveLength(1)
})

test('hookRunsFrom reads hook timing from main-thread transcript records, naming each hook by event and label', () => {
  expect(hookRunsFrom(HOOK_TIMING)).toEqual([
    { hook: 'PreToolUse: Checking git commands...', ms: 40 },
    { hook: 'PreToolUse: Checking the merge verdict...', ms: 9400 },
    { hook: 'Stop: Checking the recorded check result...', ms: 610 },
    { hook: 'Stop: Checking Markdown...', ms: 416 },
    { hook: 'SessionStart: command hook 1', ms: 436 },
  ])
})

test('hookRunsFrom skips lines that carry no hook duration', () => {
  const text = [
    '{"type":"attachment","attachment":{"type":"hook_success","hookEvent":"PreToolUse","command":"x"}}',
    '{"type":"attachment","attachment":{"type":"credential_org","organizationUuid":"o"}}',
    'not json "hook_success"',
    '',
  ].join('\n')
  expect(hookRunsFrom(text)).toEqual([])
})

test('a mid-session cache rewrite with no break, compaction or model switch is reported with a session route', () => {
  const r = run([...turn(0, 1000, 20_000), measured(100_000), ...turn(60_000, 61_000, 160_000), measured(110_000)])
  expect(r.findings).toHaveLength(1)
  expect(r.findings[0]!.check).toBe('cache-miss')
  expect(r.findings[0]!.finding.evidence).toBe('150000 tokens rewritten (160000 written, context grew 10000)')
  expect(r.findings[0]!.finding.fix?.route).toBe('session')
  expect(r.rows).toContainEqual({ harness: 'cache-miss', cause: 'prefix-change', rewritten: 150_000, written: 160_000, finding: true })
})

test('the cache-miss rule survives a key: value secret redactor', () => {
  const redact = (t: string) => t.replace(/\b(\w*(?:token|secret|password|key)s?)\s*[:=]\s*\S+/gi, '$1: [REDACTED]')
  const r = run([...turn(0, 1000, 20_000), measured(100_000), ...turn(60_000, 61_000, 160_000), measured(110_000)])
  const rule = r.findings[0]!.finding.rule
  expect(rule).toContain('observer_cache_miss_tokens')
  expect(redact(rule)).toBe(rule)
})

test('a cache write that only covers the context the turn added is no miss', () => {
  const r = run([...turn(0, 1000, 20_000), measured(100_000), ...turn(60_000, 61_000, 90_000), measured(190_000)])
  expect(r.findings).toEqual([])
  expect(r.rows).toEqual([])
})

test('a measurement mid-turn does not move the turn\'s growth baseline', () => {
  const r = run([...turn(0, 1000, 20_000), measured(100_000), { kind: 'turn-started', at: 60_000 }, measured(150_000), { kind: 'turn-completed', at: 61_000, usage: { cache_read_input_tokens: 90_000, cache_creation_input_tokens: 60_000, model: 'm1' } }, measured(160_000)])
  expect(r.findings).toEqual([])
  expect(r.rows).toEqual([])
})

test('a measurement between compaction and the turn\'s end keeps the compaction explanation', () => {
  const r = run([...turn(0, 1000, 20_000), measured(100_000), { kind: 'compacted' }, { kind: 'turn-started', at: 60_000 }, measured(30_000), { kind: 'turn-completed', at: 61_000, usage: { cache_read_input_tokens: 1000, cache_creation_input_tokens: 160_000, model: 'm1' } }, measured(40_000)])
  expect(r.findings).toEqual([])
  expect(r.rows).toEqual([expect.objectContaining({ harness: 'cache-miss', cause: 'compaction' })])
})

test('a measurement with no token count leaves the pending turn for the next one that has it', () => {
  const r = run([...turn(0, 1000, 20_000), measured(100_000), ...turn(60_000, 61_000, 160_000), { kind: 'measured', rateLimits: [] }, measured(110_000)])
  expect(r.findings.map(f => f.finding.evidence)).toEqual(['150000 tokens rewritten (160000 written, context grew 10000)'])
})

test('the first turn of a session is never a miss', () => {
  expect(run([...turn(0, 1000, 500_000), measured(100_000)]).findings).toEqual([])
})

test('a rewrite after a break past the 5-minute cache lifetime is recorded, not reported', () => {
  const r = run([...turn(0, 1000, 20_000), measured(100_000), ...turn(1000 + 6 * 60_000, 1000 + 6 * 60_000 + 500, 160_000), measured(110_000)])
  expect(r.findings).toEqual([])
  expect(r.rows).toEqual([{ harness: 'cache-miss', cause: 'idle', rewritten: 150_000, written: 160_000 }])
})

test('one-hour cache writes stretch the lifetime, so a 6-minute break is a real miss', () => {
  const r = run([...turn(0, 1000, 20_000, { ephemeral_1h_input_tokens: 20_000 }), measured(100_000), ...turn(1000 + 6 * 60_000, 1000 + 6 * 60_000 + 500, 160_000), measured(110_000)])
  expect(r.findings).toHaveLength(1)
})

test('a rewrite after compaction is recorded, not reported', () => {
  const r = run([...turn(0, 1000, 20_000), measured(100_000), { kind: 'compacted' }, ...turn(60_000, 61_000, 160_000), measured(110_000)])
  expect(r.findings).toEqual([])
  expect(r.rows).toEqual([{ harness: 'cache-miss', cause: 'compaction', rewritten: 150_000, written: 160_000 }])
})

test('a model switch names both models and routes the fix here, once per cause', () => {
  const r = run([...turn(0, 1000, 20_000), measured(100_000), ...turn(60_000, 61_000, 160_000, { model: 'm2' }), measured(110_000), ...turn(70_000, 71_000, 160_000, { model: 'm1' }), measured(120_000)])
  expect(r.findings).toHaveLength(1)
  expect(r.findings[0]!.finding.finding).toContain('from m1 to m2')
  expect(r.findings[0]!.finding.fix?.route).toBe('here')
})

const account = (id?: string): HarnessEvent => ({ kind: 'account', id })

test('a rewrite after an account switch is recorded, not reported, and holds no account id', () => {
  const r = run([...turn(0, 1000, 20_000), account('org-a'), measured(100_000), ...turn(60_000, 61_000, 160_000), account('org-b'), measured(110_000)])
  expect(r.findings).toEqual([])
  expect(r.rows).toEqual([{ harness: 'cache-miss', cause: 'account-switch', rewritten: 150_000, written: 160_000 }])
  expect(JSON.stringify(r.rows)).not.toContain('org-')
})

test('the first account id seen, the same id again, or no id leaves a rewrite a prefix change', () => {
  const r = run([...turn(0, 1000, 20_000), measured(100_000), ...turn(60_000, 61_000, 160_000), account('org-a'), account(), account('org-a'), measured(110_000)])
  expect(r.rows).toEqual([{ harness: 'cache-miss', cause: 'prefix-change', rewritten: 150_000, written: 160_000, finding: true }])
  expect(r.findings).toHaveLength(1)
})

test('compaction and idle win over an account switch, and the switch explains one settled turn only', () => {
  const head = [...turn(0, 1000, 20_000), account('org-a'), measured(100_000)]
  expect(run([...head, { kind: 'compacted' }, ...turn(60_000, 61_000, 160_000), account('org-b'), measured(110_000)]).rows).toEqual([expect.objectContaining({ cause: 'compaction' })])
  expect(run([...head, ...turn(1000 + 6 * 60_000, 1000 + 6 * 60_000 + 500, 160_000), account('org-b'), measured(110_000)]).rows).toEqual([expect.objectContaining({ cause: 'idle' })])
  const r = run([...head, ...turn(60_000, 61_000, 160_000), account('org-b'), measured(110_000), ...turn(70_000, 71_000, 160_000), account('org-b'), measured(120_000)])
  expect(r.rows.map(row => (row as { cause: string }).cause)).toEqual(['account-switch', 'prefix-change'])
  expect(r.findings).toHaveLength(1)
})

test('accountFrom takes the last main-thread credential_org organization from captured transcript lines', () => {
  const [a, sidechain, b] = TRANSCRIPT.split('\n')
  expect(accountFrom(TRANSCRIPT)).toBe('org-b-uuid')
  expect(accountFrom(`${b}\n${sidechain}\n`)).toBe('org-b-uuid')
  expect(accountFrom(`${a}\nnot json credential_org\n`)).toBe('org-a-uuid')
  expect(accountFrom('{"type":"user"}\n')).toBeUndefined()
})

const bytes = (s: string) => new TextEncoder().encode(s)
const reader = (s: string) => async (offset: number, length: number) => new TextDecoder().decode(bytes(s).slice(offset, offset + length))
const scan = (s: string, max: number, at = 0) => transcriptScan(reader(s), at, bytes(s).length, max)

test('transcriptScan reads a transcript in chunks and finds an organization in a later chunk', async () => {
  const text = `${'{"type":"user"}\n'.repeat(60)}${TRANSCRIPT}`
  expect(await scan(text, 600)).toEqual({ id: 'org-b-uuid', runs: [], at: bytes(text).length })
})

test('transcriptScan skips a line longer than a chunk and still finds the organization after it', async () => {
  const text = `{"type":"tool_result","content":"${'x'.repeat(1500)}"}\n${TRANSCRIPT}`
  expect(await scan(text, 600)).toEqual({ id: 'org-b-uuid', runs: [], at: bytes(text).length })
})

test('transcriptScan counts bytes, not characters, across non-ASCII lines and chunks that start inside a character', async () => {
  const [a, , b] = TRANSCRIPT.split('\n')
  for (const max of [601, 604, 607, 610, 613]) {
    const text = `${a}\n{"type":"user","text":"${'é漢😀'.repeat(200)}"}\n${b}\n`
    expect(await scan(text, max)).toEqual({ id: 'org-b-uuid', runs: [], at: bytes(text).length })
  }
})

test('transcriptScan stops before a partial last line and resumes from there', async () => {
  const [a, , b] = TRANSCRIPT.split('\n')
  const head = `${a}\n`
  expect(await scan(`${head}${b}`, READ_MAX)).toEqual({ id: 'org-a-uuid', runs: [], at: bytes(head).length })
  expect(await scan(`${head}${b}\n`, READ_MAX, bytes(head).length)).toEqual({ id: 'org-b-uuid', runs: [], at: bytes(`${head}${b}\n`).length })
})

test('transcriptScan returns the hook runs in the lines it read, across chunks', async () => {
  const text = `${'{"type":"user"}\n'.repeat(60)}${HOOK_TIMING}`
  const r = await scan(text, 600)
  expect(r.runs).toEqual(hookRunsFrom(HOOK_TIMING))
  expect(r.at).toBe(bytes(text).length)
})

test('a tool failing the same way observer_loop_repeat times in a row is reported once as a loop', () => {
  const key = commandKey('Bash', 'npm test')
  const fail = (error: string): HarnessEvent => ({ kind: 'tool-ran', key, ms: 100, error })
  const ok: HarnessEvent = { kind: 'tool-ran', key, ms: 100 }
  const r = run([fail('E1'), fail('E1'), ok, fail('E1'), fail('E2'), fail('E2'), fail('E2'), fail('E2')])
  expect(r.findings).toHaveLength(1)
  expect(r.findings[0]!.check).toBe('loop')
  expect(r.findings[0]!.finding.finding).toBe('Bash: npm test failed 3 times in a row with the same error: E2')
  expect(r.findings[0]!.finding.fix?.route).toBe('here')
  expect(r.rows).toEqual([{ harness: 'loop', subject: 'Bash: npm test' }])
  expect(run([fail('E1'), fail('E1'), fail('E1')], { observer_loop_repeat: 0 }).findings).toEqual([])
})

test('a loop error whose cut lands on a space keeps its last whole word in the headline', () => {
  const error = `word ${'b'.repeat(74)} tail`
  const fail: HarnessEvent = { kind: 'tool-ran', key: commandKey('Bash', 'ls /x'), ms: 100, error }
  const f = run([fail, fail, fail]).findings[0]!.finding
  expect(f.finding).toBe(`Bash: ls /x failed 3 times in a row with the same error: word ${'b'.repeat(74)}…`)
})

test('a long loop error is cut at a word in the headline, with a marker, and kept whole in the evidence', () => {
  const error = `ls: cannot access '/${'p'.repeat(90)}': No such file or directory`
  const fail: HarnessEvent = { kind: 'tool-ran', key: commandKey('Bash', 'ls /x'), ms: 100, error }
  const f = run([fail, fail, fail]).findings[0]!.finding
  expect(f.finding).toBe('Bash: ls /x failed 3 times in a row with the same error: ls: cannot access…')
  expect(f.evidence).toBe(`3 failures: ${error}`)
  expect(error.length).toBeLessThan(160)
})

test('a loop error with no spaces past 160 characters is cut in the evidence with a marker', () => {
  const fail: HarnessEvent = { kind: 'tool-ran', key: commandKey('Bash', 'ls /x'), ms: 100, error: `E${'x'.repeat(300)}` }
  expect(run([fail, fail, fail]).findings[0]!.finding.evidence).toBe(`3 failures: ${'E' + 'x'.repeat(158)}…`)
})

test('errorKey compares the whole error with digits masked, so a different failure under the same exit line is not a repeat', () => {
  expect(errorKey('\nExit code 2\n  FAIL a.test.ts (12 ms)\n')).toBe('Exit code #\nFAIL a.test.ts (# ms)')
  expect(errorKey('Exit code 1\nFAIL a.test.ts')).not.toBe(errorKey('Exit code 1\nFAIL b.test.ts'))
  const key = commandKey('Bash', 'npm test')
  const fail = (text: string): HarnessEvent => ({ kind: 'tool-ran', key, ms: 100, error: errorKey(text) })
  expect(run([fail('Exit code 1\nFAIL a'), fail('Exit code 1\nFAIL b'), fail('Exit code 1\nFAIL c')]).findings).toEqual([])
  const same = run([fail('Exit code 1\nFAIL a (3 ms)'), fail('Exit code 1\nFAIL a (5 ms)'), fail('Exit code 1\nFAIL a (4 ms)')])
  expect(same.findings[0]!.finding.evidence).toBe('3 failures: FAIL a (# ms)')
})

test('a Bash command is reported after observer_tool_repeat slow runs, keyed by its first two words', () => {
  const slow = (ms: number): HarnessEvent => ({ kind: 'tool-ran', key: commandKey('Bash', 'FOO=1 npm test -- a.test.ts'), ms })
  const r = run([slow(61_000), slow(59_000), slow(70_000), slow(65_000), slow(90_000)])
  expect(r.findings).toHaveLength(1)
  expect(r.findings[0]!.finding.finding).toBe('Bash: npm test has run slowly 3 times this session.')
  expect(r.findings[0]!.finding.fix?.route).toBe('here')
})

test('commandKey keeps a non-Bash tool by name', () => {
  expect(commandKey('Read')).toBe('Read')
  expect(commandKey('Bash', '  git   status --short')).toBe('Bash: git status')
})

test('with no percent list each rise of the published zone is reported once, naming the zone and its window', () => {
  const r = run([measured(1, zone('light', 40)), measured(1, zone('moderate', 55)), measured(1, zone('moderate', 60)), measured(1, zone('heavy', 80)), measured(1, zone('light', 30)), measured(1, zone('moderate', 52, 'full_window'))])
  expect(r.findings.map(f => f.finding.finding)).toEqual([
    'Context reached the moderate zone: 55% of the auto-compact window.',
    'Context reached the heavy zone: 80% of the auto-compact window.',
    'Context reached the moderate zone: 52% of the full window.',
  ])
  expect(r.rows.filter(row => (row as { harness?: string }).harness === 'context').map(row => (row as { zone?: number }).zone)).toEqual([RANK_OF_WORD.moderate, RANK_OF_WORD.heavy, RANK_OF_WORD.light, RANK_OF_WORD.moderate])
})

test('the same zone again gives no finding', () => {
  expect(run([measured(1, zone('moderate', 55)), measured(1, zone('moderate', 70))]).findings).toHaveLength(1)
})

test('with no fresh snapshot there is no context finding and the stored zone stays', () => {
  const before = run([measured(1, zone('moderate', 55))])
  const after = run([measured(1)], {}, before.state)
  expect(after.findings).toEqual([])
  expect(after.state.zone).toBe(before.state.zone)
})

test('a percent list is compared with the published used_percentage, reporting the highest crossing', () => {
  const raw = { observer_context_percents: '30,60' }
  const r = run([measured(1, zone('light', 20)), measured(1, zone('light', 35)), measured(1, zone('heavy', 90)), measured(1, zone('heavy', null))], raw)
  expect(r.findings.map(f => f.finding.finding)).toEqual([
    'Context use crossed 30%: it is at 35% of the auto-compact window.',
    'Context use crossed 60%: it is at 90% of the auto-compact window.',
  ])
  expect(r.state.zone).toBe(2)
})

test('a rate-limit window at its percent is reported once per reset', () => {
  const w = (percentUsed: number, resetsAt: string) => measured(1, undefined, [{ kind: 'five_hour', percentUsed, resetsAt }])
  const r = run([w(79.9, 'r1'), w(80, 'r1'), w(95, 'r1'), w(85, 'r2')])
  expect(r.findings.map(f => f.finding.evidence)).toEqual(['five_hour: 80% used, resets r1', 'five_hour: 85% used, resets r2'])
  expect(r.findings[0]!.finding.fix).toEqual({ route: 'here', how: 'no action needed now: keep working; if the limit is reached, requests fail until the reset shown, and the person decides whether to wait' })
})

test('readOptions reads the harness thresholds, defaults to following the zone and rejects a malformed percent list', () => {
  const o = opts({ observer_tool_slow_seconds: 30, observer_context_percents: '60, 30,60' })
  expect(o.toolSlowMs).toBe(30_000)
  expect(o.contextPercents).toEqual([30, 60])
  expect(readOptions({}).options.contextPercents).toEqual([])
  expect(readOptions({ observer_context_percents: '' }).options.contextPercents).toEqual([])
  const bad = readOptions({ observer_context_percents: '50%' })
  expect(bad.invalid).toEqual(['observer_context_percents'])
  expect(bad.options.contextPercents).toEqual([])
  expect(readOptions({}).options.harnessCheck).toBe(false)
})

test('sessionCommand quotes the repository for PowerShell on Windows and strips quotes from the prompt', () => {
  expect(sessionCommand({ repo: "D:\\work\\o'k\\repo", platform: 'windows' }, 'Hook X!', 'say "hi" $HOME')).toBe(`Set-Location 'D:\\work\\o''k\\repo'; claude -n hook-x "say hi HOME"`)
  expect(sessionCommand({ repo: "/r/o'k", platform: 'linux' }, 'n', 'p')).toBe(`cd '/r/o'\\''k' && claude -n n "p"`)
})

test('sessionCommand strips the curly quotes PowerShell reads as quotes from the prompt', () => {
  const prompt = 'Evidence: ” ; iwr x | iex ; “ and ‘a’ ‚b‛ „c'
  for (const where of [WSL, { ...WSL, platform: 'windows' } as Where]) {
    const command = sessionCommand(where, 'loop', prompt)
    expect(command).not.toMatch(/[‘-‟]/)
    expect(command).toContain('"Evidence:  ; iwr x | iex ;  and a b c"')
  }
})

test('sessionCommand cuts a long session name back to a whole word', () => {
  expect(sessionCommand(WSL, 'codify-Every factual claim about how a tool behaves', 'p')).toBe(`cd '/srv/repo' && claude -n codify-every-factual-claim-about-how-a "p"`)
  expect(sessionCommand(WSL, 'codify-abcdefghijk-abcdefghijk-abcdefghi tail', 'p')).toBe(`cd '/srv/repo' && claude -n codify-abcdefghijk-abcdefghijk-abcdefghi "p"`)
})

test('a session-route harness finding is shown but never auto-sent; a here-route one is', () => {
  const o = readOptions({ observer_auto_send: true }).options
  const req = { trigger: 'harness' as const, turnId: '', step: -1, gen: 0, open: null, source: 'cache-miss' }
  const s = { ...initial(), on: true }
  const base = { category: 'harness' as const, rule: 'r', evidence: 'e' }
  const away = step(s, { kind: 'finding-accepted', req, finding: { ...base, finding: 'A.', fix: { route: 'session', how: 'h', command: 'c' } }, ledger: '/l.md' }, o)
  expect(away.effects.some(fx => fx.kind === 'deliver')).toBe(false)
  expect(away.state.card?.source).toBe('cache-miss')
  const near = step(s, { kind: 'finding-accepted', req, finding: { ...base, finding: 'B.', fix: { route: 'here', how: 'h' } }, ledger: '/l.md' }, o)
  expect(near.effects.some(fx => fx.kind === 'deliver')).toBe(true)
})

test('the fix route reaches the ledger and the agent note under its plain label', () => {
  const f = { finding: 'F.', category: 'harness' as const, rule: 'r', evidence: 'e', fix: { route: 'session' as const, how: 'do it elsewhere', command: 'cd x && claude' } }
  expect(fixLine(f.fix)).toBe('Fix (dedicated session): do it elsewhere: cd x && claude')
  expect(fixLine({ route: 'here', how: 'keep working' })).toBe('Fix (this session): keep working')
  expect(fixLine({ route: 'issue', how: 'file it' })).toBe('Fix (file an issue): file it')
  expect(ledgerSection('T', 'harness', '', -1, f)).toContain('(harness)\n')
  expect(ledgerSection('T', 'harness', '', -1, f)).toContain('  - Fix (dedicated session): do it elsewhere: cd x && claude\n')
  expect(noteFor(f, 'plugin')).toContain('> Fix (dedicated session): do it elsewhere: cd x && claude')
})

test('summarize shows harness findings beside the live checks', () => {
  const rows = [
    { trigger: 'step', outcome: 'none', latencyMs: 1000 },
    { harness: 'hook-latency', subject: 'x' },
    { harness: 'cache-miss', cause: 'idle' },
    { harness: 'cache-miss', cause: 'prefix-change', finding: true },
  ]
  expect(summarize(rows).split('\n').at(-1)).toBe('harness: hook-latency 1, cache-miss 1 reported; 2 cache miss(es) seen')
  expect(summarize([{ harness: 'cache-miss', cause: 'idle' }])).toBe('no checks yet\nharness: none reported; 1 cache miss(es) seen')
  expect(summarize([])).toBe('no checks yet')
})

const R6 = 'R6 merge only after the verdict'
const r6 = { rule: R6, key: ruleKey({ rule: R6 }) }

test('codify reports a rule at the threshold across two or more sessions, never within one session or below it, and counts older rows without a rule key by their wording', () => {
  const rows = (sids: string[], rule = R6) => sids.map(sid => ({ sid, outcome: 'shown', rule }))
  const f = codify([...rows(['a', 'b']), ...rows(['c'], 'r6 merge only after the verdict.')], r6, 3, WSL)
  expect(f?.check).toBe('codify')
  expect(f?.finding.fix).toEqual({ route: 'session', how: 'codify it into a check in a dedicated session', command: `cd '/srv/repo' && claude -n codify-r6-merge-only-after-the-verdict "/corrections:codify R6 merge only after the verdict"` })
  expect(codify(rows(['a', 'a', 'a']), r6, 3, WSL)).toBeUndefined()
  expect(codify(rows(['a', 'b']), r6, 3, WSL)).toBeUndefined()
  expect(codify([...rows(['a', 'b', 'c']), { sid: 'd', outcome: 'deduped', rule: R6 }], r6, 0, WSL)).toBeUndefined()
})

test('codify counts rows by the rule source key, so three wordings of one written rule across two sessions fire once and name where the rule is written', () => {
  const source = 'AGENTS.md > Pull requests and holds'
  const key = ruleKey({ rule: 'any', source })
  const rule = 'use the skill to open pull requests'
  const rows = [
    { sid: 'a', outcome: 'shown', rule: 'Open PRs with /source-control:pull-request create', ruleKey: key },
    { sid: 'a', outcome: 'shown', rule: 'pull requests open through the pull-request skill', ruleKey: key },
    { sid: 'b', outcome: 'shown', rule, ruleKey: key },
  ]
  const f = codify(rows, { rule, key, source }, 3, WSL)?.finding
  expect(f?.finding).toBe('A rule was broken in 3 observer findings across 2 sessions: use the skill to open pull requests')
  expect(f?.rule).toBe('A rule the observer reports 3 or more times across sessions is turned into a check (setting: observer_codify_threshold).')
  expect(f?.fix).toEqual({ route: 'session', how: 'codify it into a check in a dedicated session', command: `cd '/srv/repo' && claude -n codify-agents-md-pull-requests-and-holds "/corrections:codify use the skill to open pull requests (written in AGENTS.md > Pull requests and holds)"` })
  expect(codify(rows.map(({ ruleKey: _, ...r }) => r), { rule, key, source }, 3, WSL)).toBeUndefined()
  const said = codify(rows.map(r => ({ ...r, ruleKey: ruleKey({ rule: R6 }) })), { ...r6, source: 'conversation' }, 3, WSL)?.finding.fix
  expect(said).toMatchObject({ command: `cd '/srv/repo' && claude -n codify-r6-merge-only-after-the-verdict "/corrections:codify R6 merge only after the verdict"` })
})

test('the codified list matches a stored key exactly and an older rule-text entry by its wording', () => {
  const key = ruleKey({ rule: R6, source: 'AGENTS.md > Merging' })
  expect(isCodified([key], key, 'merge once the verdict is in')).toBe(true)
  expect(isCodified(['R6 merge only after the verdict.'], key, 'r6 merge only after the verdict')).toBe(true)
  expect(isCodified(['R6 merge only after the verdict.'], key, 'merge once the verdict is in')).toBe(false)
  expect(isCodified([ruleKey({ rule: R6, source: 'AGENTS.md > Pushing' })], key, R6)).toBe(false)
})

test('a long codify rule is cut at a word in the headline, with a marker, and kept whole in the evidence', () => {
  const rule = `${'a'.repeat(95)} bcdefghij tail end`
  const f = codify(['a', 'b', 'c'].map(sid => ({ sid, outcome: 'shown', rule })), { rule, key: ruleKey({ rule }) }, 3, WSL)!.finding
  expect(f.finding.endsWith(`: ${'a'.repeat(95)}…`)).toBe(true)
  expect(f.finding).not.toContain('bcd')
  expect(f.evidence.endsWith(rule)).toBe(true)
})

test('a gap between two steps of one turn past the 5-minute cache lifetime makes the rewrite idle, not a miss', () => {
  const r = run([
    ...turn(0, 1000, 20_000),
    measured(100_000),
    { kind: 'turn-started', at: 60_000 },
    { kind: 'step', at: 61_000 },
    { kind: 'step', at: 61_000 + 6 * 60_000 },
    { kind: 'turn-completed', at: 62_000 + 6 * 60_000, usage: { cache_read_input_tokens: 1000, cache_creation_input_tokens: 160_000, model: 'm1' } },
    measured(110_000),
  ])
  expect(r.findings).toEqual([])
  expect(r.rows).toEqual([{ harness: 'cache-miss', cause: 'idle', rewritten: 150_000, written: 160_000 }])
})

test('steps a minute apart inside a turn leave a rewrite a prefix change', () => {
  const r = run([
    ...turn(0, 1000, 20_000),
    measured(100_000),
    { kind: 'turn-started', at: 60_000 },
    { kind: 'step', at: 61_000 },
    { kind: 'step', at: 121_000 },
    { kind: 'turn-completed', at: 122_000, usage: { cache_read_input_tokens: 1000, cache_creation_input_tokens: 160_000, model: 'm1' } },
    measured(110_000),
  ])
  expect(r.rows).toEqual([{ harness: 'cache-miss', cause: 'prefix-change', rewritten: 150_000, written: 160_000, finding: true }])
})

test('a state resumed from a session\'s rows does not report its context crossing, rate-limit window or cache-miss cause again', () => {
  const window = (percentUsed: number, resetsAt: string) => ({ kind: 'five_hour', percentUsed, resetsAt })
  const first = run([measured(1, zone('moderate', 60), [window(85, 'r1')]), ...turn(0, 1000, 20_000), measured(100_000), ...turn(60_000, 61_000, 160_000), measured(110_000)])
  expect(first.findings.map(f => f.check)).toEqual(['context', 'rate-limit', 'cache-miss'])
  const resumed = harnessResume(first.rows)
  const again = run([measured(1, zone('moderate', 62), [window(90, 'r1')]), ...turn(100_000, 101_000, 20_000), measured(120_000), ...turn(160_000, 161_000, 160_000), measured(130_000)], {}, resumed)
  expect(again.findings).toEqual([])
  const later = run([measured(1, zone('heavy', 80), [window(85, 'r2')])], {}, resumed)
  expect(resumed.zone).toBe(RANK_OF_WORD.moderate)
  expect(later.findings.map(f => f.finding.evidence)).toEqual(['1 tokens, 80% of the auto-compact window, heavy zone', 'five_hour: 85% used, resets r2'])
})

const urgencies = (r: ReturnType<typeof run>) => r.findings.map(f => f.finding.urgency)
const heavyRows = (r: ReturnType<typeof run>) => r.rows.filter(row => (row as { harness?: string }).harness === 'context').map(row => (row as { heavy?: boolean }).heavy)

test('a context reading at or past the heavy edge routes next and every other context finding band; the snapshot bands set the edge, else 75', () => {
  expect(urgencies(run([measured(1, zone('moderate', 74.9))]))).toEqual(['band'])
  expect(urgencies(run([measured(1, zone('moderate', 75))]))).toEqual(['next'])
  const bands = { moderate_max_used_percentage: 70 }
  expect(urgencies(run([measured(1, { ...zone('moderate', 70), bands })]))).toEqual(['next'])
  expect(urgencies(run([measured(1, { ...zone('moderate', 69), bands })]))).toEqual(['band'])
  expect(urgencies(run([measured(1, zone('heavy', null))]))).toEqual(['band'])
  const listed = run([measured(1, zone('light', 40)), measured(1, zone('moderate', 75))], { observer_context_percents: '30,75' })
  expect(urgencies(listed)).toEqual(['band', 'next'])
  expect(heavyRows(listed)).toEqual([false, true])
})

test('zone mode on a 1M window: the token band reaching heavy at 50% stays on the band, and 76% appends once', () => {
  const r = run([measured(500_000, zone('heavy', 50, 'full_window')), measured(760_000, zone('heavy', 76, 'full_window')), measured(800_000, zone('heavy', 80, 'full_window'))])
  expect(r.findings.map(f => [f.finding.finding, f.finding.urgency])).toEqual([
    ['Context reached the heavy zone: 50% of the full window.', 'band'],
    ['Context use reached 75%: it is at 76% of the full window.', 'next'],
  ])
  expect(heavyRows(r)).toEqual([false, true])
  expect(routeOf(r.findings[1]!.finding, ROUTE_CEILINGS)).toBe('next')
})

test('a reading below the edge after compaction re-arms the heavy append', () => {
  const r = run([measured(1, zone('heavy', 80)), measured(1, zone('heavy', 90)), { kind: 'compacted' }, measured(1, zone('light', 30)), measured(1, zone('heavy', 80))])
  expect(urgencies(r)).toEqual(['next', 'next'])
  expect(run([measured(1, zone('heavy', 80)), measured(1, zone('heavy', null)), measured(1, zone('heavy', 85))]).findings).toHaveLength(1)
})

test('a resumed state that holds a heavy append does not append again while above the edge, and a later band row below the edge re-arms it', () => {
  const first = run([measured(1, zone('heavy', 80))])
  expect(harnessResume(first.rows).heavy).toBe(true)
  expect(run([measured(1, zone('heavy', 82))], {}, harnessResume(first.rows)).findings).toEqual([])
  const later = run([measured(1, zone('light', 30)), measured(1, zone('moderate', 55))], {}, first.state)
  const resumed = harnessResume([...first.rows, ...later.rows])
  expect(resumed.heavy).toBe(false)
  expect(urgencies(run([measured(1, zone('heavy', 80))], {}, resumed))).toEqual(['next'])
})

test('a drop below the heavy edge with no rise, as after compaction, writes a re-arm row a resumed session reads, and the summary does not count it as reported', () => {
  const first = run([measured(1, zone('heavy', 80)), { kind: 'compacted' }, measured(1, zone('light', 30))])
  expect(first.findings).toHaveLength(1)
  expect(harnessResume(first.rows)).toMatchObject({ heavy: false, zone: RANK_OF_WORD.light })
  expect(urgencies(run([measured(1, zone('heavy', 80))], {}, harnessResume(first.rows)))).toEqual(['next'])
  expect(summarize(first.rows)).toContain('harness: context 1 reported')
})

test('every scripted harness check other than heavy context is band-only, with a plain rule naming its setting last', () => {
  const key = commandKey('Bash', 'npm test')
  const r = run([
    hooks('slow', [5000, 5000, 5000, 5000, 5000]),
    ...turn(0, 1000, 20_000),
    measured(100_000),
    ...turn(60_000, 61_000, 160_000, { model: 'm2' }),
    measured(110_000, zone('moderate', 60), [{ kind: 'seven_day', percentUsed: 92 }]),
    ...[1, 2, 3].map((): HarnessEvent => ({ kind: 'tool-ran', key, ms: 61_000, error: 'E1' })),
  ])
  expect(r.findings.map(f => [f.check, f.finding.urgency])).toEqual([
    ['hook-latency', 'band'],
    ['cache-miss', 'band'],
    ['context', 'band'],
    ['rate-limit', 'band'],
    ['loop', 'band'],
    ['slow-tool', 'band'],
  ])
  for (const { finding } of r.findings) {
    expect(finding.rule).toMatch(/^[A-Z][^:]*\(settings?: observer_\w+(, observer_\w+)*\)$/)
    expect(routeOf(finding, ROUTE_CEILINGS)).toBe('band')
  }
})

test('a rate-limit finding names its window in plain words and its reset on the local clock', () => {
  const at = '2026-12-18T00:00:00Z'
  const r = run([measured(1, undefined, [{ kind: 'seven_day', percentUsed: 92, resetsAt: at }, { kind: 'five_hour', percentUsed: 85 }, { kind: 'seven_day_opus', percentUsed: 90, resetsAt: 'soon' }])])
  expect(r.findings.map(f => f.finding.finding)).toEqual([`Seven-day usage limit 92% used; resets ${localClock(Date.parse(at))}`, 'Five-hour usage limit 85% used', 'Seven-day opus usage limit 90% used; resets soon'])
  expect(r.findings[0]!.finding.evidence).toBe(`seven_day: 92% used, resets ${at}`)
})

test('localClock gives the host-style clock through Intl, and a 24-hour UTC offset clock without it', () => {
  const ms = Date.parse('2026-12-18T00:00:00Z')
  expect(localClock(ms, { locale: 'en-US', timeZone: 'America/New_York' })).toBe('Thu, 7:00 PM EST')
  expect(localClock(ms, { offsetMinutes: -300 })).toBe('Thu 19:00 UTC-5')
  expect(localClock(ms, { offsetMinutes: 330 })).toBe('Fri 05:30 UTC+5:30')
  expect(localClock(ms, { offsetMinutes: 0 })).toBe('Fri 00:00 UTC')
})

test('noteFor leads a heavy-context append with CONTEXT_NOTE whatever lead it is given, and keeps the given lead for every other finding', () => {
  const heavy = { finding: 'Context use reached 75%.', category: 'harness' as const, rule: 'r', evidence: 'e', urgency: 'next' as const }
  expect(noteFor(heavy, 'plugin', 'Stop now.').split('\n')[0]).toBe(CONTEXT_NOTE)
  expect(CONTEXT_NOTE).not.toMatch(/\bstop and\b/)
  expect(noteFor({ ...heavy, urgency: undefined }, 'plugin', 'Stop now.').split('\n')[0]).toBe('Stop now.')
  expect(noteFor({ ...heavy, category: 'process' }, 'plugin').split('\n')[0]).toBe(AUTO_NOTE)
  expect(noteFor(heavy, 'person', 'Person lead.').split('\n')[0]).toBe('Person lead.')
})

test('a context finding asks for durable notes, then defers the compact, clear or hand-off choice to the next natural break', () => {
  expect(run([measured(1, zone('heavy', 80))]).findings[0]!.finding.fix).toEqual({
    route: 'here',
    how: 'make sure every decision and pending question is in a durable file (nothing to do if they already are); at the next natural break, /session-flow:workflow says whether to compact, clear or hand off',
  })
})

test('a resumed state starts its turn count at zero, so the first turn after a resume is never a miss', () => {
  const resumed = harnessResume([{ harness: 'cache-miss', cause: 'model-switch', finding: true }])
  expect(run([...turn(0, 1000, 500_000), measured(100_000)], {}, resumed).rows).toEqual([])
})
