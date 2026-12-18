import { expect, mock, test as kitTest, type TestBody, type TestOptions } from 'claude-code/testing'
import { ZONE_DEFAULTS } from './zone-defaults.js'

declare function setTimeout(fn: () => void, ms: number): unknown
declare function clearTimeout(timer: unknown): void

const ROWS = Object.entries(ZONE_DEFAULTS.token_bands).map(([k, v]) => ({ window: Number(k), ...v }))
const rowAt = (index: number) => {
  const row = ROWS.at(index)
  if (row === undefined) throw new Error(`zone-defaults ships no token_bands row at ${index}`)
  return row
}
const SMALL_ROW = rowAt(0)
const LARGE_ROW = rowAt(-1)
const SHIPPED_PERCENTS = {
  light_max_used_percentage: ZONE_DEFAULTS.light_max_used_percentage,
  moderate_max_used_percentage: ZONE_DEFAULTS.moderate_max_used_percentage,
}
const edgeOf = (pct: number, basis: number, cap = Infinity) => Math.min(cap, Math.floor((pct * basis) / 100))
const shippedBands = (window: number, basis = window) => {
  const row = ROWS.filter(r => r.window <= window).at(-1)
  return {
    ...SHIPPED_PERCENTS,
    light_max_tokens: edgeOf(ZONE_DEFAULTS.light_max_used_percentage, basis, row?.light_max_tokens),
    moderate_max_tokens: edgeOf(ZONE_DEFAULTS.moderate_max_used_percentage, basis, row?.moderate_max_tokens),
  }
}
const WALK_BANDS = { light_max_used_percentage: 50, moderate_max_used_percentage: 75, approach_margin: 5 }
const isoAt = (ms: number) => new Date(ms).toISOString().replace(/\.\d{3}Z$/, 'Z')

const test = (name: string, ...rest: [body: TestBody] | [options: TestOptions, body: TestBody]) =>
  rest.length === 1 ? kitTest(name, { options: { model_notices: true } }, rest[0]) : kitTest(name, { ...rest[0], options: { model_notices: true, ...rest[0].options } }, rest[1])

const T0 = 1_791_050_400_000
const HOME = '/srv/u'
const CTX = '/srv/u/.claude/context-usage/context'
const ZONES = '/srv/u/.claude/context-usage/zones.json'
const key = (path: string) => path.replace(/^[A-Za-z]:/, '').replaceAll('\\', '/')
const VERDICT = {
  light: 'light zone (1 of 3)',
  moderate: 'moderate zone (2 of 3)',
  heavy: 'heavy zone (3 of 3)',
  lightCompacted: 'light zone (1 of 3, compacted)',
  moderateCompacted: 'moderate zone (2 of 3, compacted)',
} as const
type Verdict = keyof typeof VERDICT
const crossing = (to: Verdict) => `context-usage: ${VERDICT[to]}.`

type World = {
  percent: number | undefined
  tokens: number | undefined
  output: number
  window: number
  compactWindow?: number
  upstreamPercent?: number
  autoCompactOff?: boolean
  threshold?: number
  autoCompactSource?: string
  noBreakdown?: boolean
  version: string
  sid: string
  surfaces: string[]
  turns: number
  box: string
  shown: boolean
  isError: boolean
  files: Record<string, { text: string; mtimeMs: number; isLink?: boolean; kind?: 'file' | 'dir' | 'other' }>
  writes: { target: string; from: string; text: string }[]
  fsOps: string[]
  runs: { argv: readonly string[]; stdin?: string }[]
  suggested: string[]
  suggestCalls: number
  logs: string[]
  toasts: string[]
  below: string[]
  ran: string[]
  renameOutcomes: ('ok' | 'fail')[]
  writeFail?: boolean
  toolMs: number
  gate?: Promise<void>
  onToast?: () => void
  surfacesFail?: boolean
}

const world = (stub: any, init: Partial<World> = {}, env: Record<string, string> = { HOME }, omit: string[] = []) => {
  const on = (event: string, ...rest: unknown[]) => (omit.includes(event) ? undefined : stub(event, ...rest))
  const w: World = {
    percent: 30,
    tokens: undefined,
    output: 0,
    window: 200_000,
    version: '2.1.346',
    sid: 'sess-1',
    surfaces: ['terminal'],
    turns: 0,
    box: '',
    shown: true,
    isError: false,
    files: {},
    writes: [],
    fsOps: [],
    runs: [],
    suggested: [],
    suggestCalls: 0,
    logs: [],
    toasts: [],
    below: [],
    ran: [],
    renameOutcomes: [],
    toolMs: 0,
    ...init,
  }
  let nowMs = T0
  let versionSeq = 0
  const rawClock = mock.clock(stub, { now: T0 })
  const clock = {
    ...rawClock,
    advance: async (ms: number) => {
      nowMs += ms
      return rawClock.advance(ms)
    },
  }
  mock.env(stub, env)
  on('session.usage', () => {
    const known = w.percent !== undefined
    const basis = w.compactWindow !== undefined && w.compactWindow < w.window ? w.compactWindow : w.window
    const tokens = w.tokens ?? (known ? Math.round(((w.percent as number) * basis) / 100) : undefined)
    return {
      value: {
        startedAt: 0,
        rateLimits: [],
        context: {
          window: w.window,
          ...(known ? { percent: w.upstreamPercent ?? Math.round(((tokens as number) * 100) / w.window), tokens } : {}),
          ...(w.noBreakdown
            ? {}
            : {
                breakdown: {
                  rawMaxTokens: w.compactWindow ?? w.window,
                  isAutoCompactEnabled: w.autoCompactOff !== true,
                  ...(w.threshold === undefined ? {} : { autoCompactThreshold: w.threshold }),
                  ...(w.autoCompactSource === undefined ? {} : { autocompactSource: w.autoCompactSource }),
                  apiUsage: known ? { input_tokens: 5, output_tokens: w.output, cache_read_input_tokens: 0, cache_creation_input_tokens: 0 } : null,
                },
              }),
        },
      },
    }
  })
  on('session.id', () => ({ value: w.sid }))
  on('session.version', () => ({ value: { version: w.version } }))
  on('session.surfaces', () => {
    if (w.surfacesFail) throw new Error('surfaces failed')
    return { value: w.surfaces }
  })
  on('session.model', () => ({ value: 'Opus 5.5' }))
  on('session.turns', () => ({ value: w.turns }))
  on('session.root', () => ({ value: '/repo' }))
  on('fs.exists', ($: unknown, e: { path: string }) => ({ value: w.files[key(e.path)] !== undefined }))
  on('fs.read', ($: unknown, e: { path: string }) => {
    const file = w.files[key(e.path)]
    if (file === undefined) throw new Error(`ENOENT: ${e.path}`)
    return { value: file.text }
  })
  on('fs.stat', ($: unknown, e: { path: string }) => {
    const file = w.files[key(e.path)]
    if (file === undefined) throw new Error(`ENOENT: ${e.path}`)
    return { value: { kind: file.kind ?? 'file', size: file.text.length, mtimeMs: file.mtimeMs, isLink: file.isLink ?? false } }
  })
  on('fs.list', ($: unknown, e: { path: string }) => {
    const dir = key(e.path).replace(/\/+$/, '')
    const prefix = `${dir}/`
    const entries = Object.entries(w.files)
      .filter(([k]) => k.startsWith(prefix) && !k.slice(prefix.length).includes('/'))
      .map(([k, f]) => ({ name: k.slice(prefix.length), kind: f.kind ?? 'file', size: f.text.length, mtimeMs: f.mtimeMs, isLink: f.isLink ?? false }))
    return { value: entries }
  })
  on('fs.write', async ($: unknown, e: { path: string; text?: string; content?: string; data?: string; init?: { ifVersion?: number }; ifVersion?: number }) => {
    const k = key(e.path)
    w.fsOps.push(`write:${k}`)
    if (w.gate) await w.gate
    if (w.writeFail) throw new Error('EACCES: permission denied')
    const ifVersion = e.ifVersion ?? e.init?.ifVersion
    if (ifVersion === 0 && w.files[k] !== undefined) {
      return { value: { isSet: false, version: versionSeq } }
    }
    const text = String(e.text ?? e.content ?? e.data ?? '')
    w.files[k] = { text, mtimeMs: nowMs }
    versionSeq += 1
    return { value: { isSet: true, version: versionSeq } }
  })
  on('fs.rename', ($: unknown, e: { from?: string; to?: string; oldPath?: string; newPath?: string; path?: string; dest?: string }) => {
    const fromRaw = e.from ?? e.oldPath ?? e.path ?? ''
    const toRaw = e.to ?? e.newPath ?? e.dest ?? ''
    const from = key(fromRaw)
    const to = key(toRaw)
    w.fsOps.push(`rename:${from}->${to}`)
    const outcome = w.renameOutcomes.shift() ?? 'ok'
    if (outcome === 'fail') throw new Error('EPERM: rename failed')
    const file = w.files[from]
    if (file === undefined) throw new Error(`ENOENT: ${fromRaw}`)
    delete w.files[from]
    w.files[to] = { ...file, mtimeMs: nowMs }
    w.writes.push({ target: toRaw, from: fromRaw, text: file.text })
    return { value: undefined }
  })
  on('fs.remove', ($: unknown, e: { path: string }) => {
    const k = key(e.path)
    w.fsOps.push(`remove:${k}`)
    if (w.files[k] === undefined) throw new Error(`ENOENT: ${e.path}`)
    delete w.files[k]
    return { value: undefined }
  })
  on('process.run', async ($: unknown, e: { argv: readonly string[]; init?: { stdin?: string } }) => {
    w.runs.push({ argv: e.argv, stdin: e.init?.stdin })
    return { value: { exitCode: 0, stdout: '', stderr: '' } }
  })
  on('ui.invalidate', () => ({ value: undefined }))
  on('ui.log', ($: unknown, e: { text: string; to?: string }) => {
    if (e.to !== 'debug') w.logs.push(e.text)
    return { value: undefined }
  })
  on('prompt.read', () => ({ value: { text: w.box, cursor: w.box.length } }))
  on('ui.toast', ($: unknown, e: { text: string }) => {
    w.toasts.push(e.text)
    w.onToast?.()
    return { value: undefined }
  })
  on('prompt.suggest', ($: unknown, e: { text: string }) => {
    w.suggestCalls += 1
    if (w.shown && w.box === '') w.suggested.push(e.text)
    return { isShown: w.shown && w.box === '' }
  })
  on('tool.register', ($: unknown, e: { name: string }) => ({ value: { tool: `mcp__context-usage__${e.name}` } }))
  on('tool.list', () => ({ value: [{ name: 'mcp__context-usage__status' }] }))
  on('command.register', ($: unknown, e: { name: string }) => ({ value: { command: e.name } }))
  on('tool.call', async ($: unknown, e: { tool: string }) => {
    w.ran.push(e.tool)
    if (w.toolMs > 0) await clock.advance(w.toolMs)
    return { result: { stdout: 'ok' }, text: 'ok', ...(w.isError ? { isError: true } : {}), context: w.below.length ? w.below : undefined }
  })
  on('prompt.submit', ($: unknown, e: { text: string; context?: readonly string[] }) => ({ text: e.text, context: e.context }))
  on('session.measure', ($: unknown, e: { changed: string[] }) => ({ changed: e.changed }))
  on('session.compact', ($: unknown, e: { messages: unknown[] }) => ({ messages: e.messages }))
  on('session.end', ($: unknown, e: { sessionId: string }) => ({ sessionId: e.sessionId }))
  on('session.start', () => ({ cwd: '/work' }))
  on('turn.start', ($: unknown, e: { turnId: string }) => ({ turnId: e.turnId }))
  on('turn.complete', () => ({ text: 'done' }))
  on('ui.render', () => ({ type: 'Text', props: {}, children: ['drawn beneath'] }))
  return { w, clock }
}

const bash = ($: any, agentId?: string) => $.tool.call({ tool: 'Bash', command: 'true', ...(agentId ? { agentId } : {}) })
const write = ($: any, file_path = '/work/a.ts', agentId?: string) =>
  $.tool.call({ tool: 'Write', file_path, content: 'x', ...(agentId ? { agentId } : {}) })
const prompt = ($: any, kind = 'sdk', extra: object = {}) => $.prompt.submit({ text: 'go', wait: false, origin: { kind }, ...extra })
const OPTIONS =
  'context-usage: options: record decisions and pending items in a durable file, then continue, /compact, or hand off with /session-flow:handoff, as you and the user choose; /context shows what fills the window. A zone never calls for terser output, fewer agents, or lower quality.'
const REASSURANCE = 'context-usage: auto-compaction is on, so context use alone is no reason to stop or to trim the task itself; compacting or handing off stays a choice for you and the user.'
const own = (context: readonly string[] | undefined) => (context ?? []).filter(c => c.startsWith('context-usage') && c !== OPTIONS)
const options = (context: readonly string[] | undefined) => (context ?? []).filter(c => c === OPTIONS)
const walk = async ($: any, w: World, steps: (number | undefined)[]) => {
  const seen: string[][] = []
  for (const p of steps) {
    w.percent = p
    seen.push(own((await bash($)).context))
  }
  return seen
}
const MESSAGES = [{ role: 'user', text: 'hello', toolUses: [] }]
const BAND = {
  plugin: 'context-usage',
  component: 'AbovePrompt',
  viewport: { columns: 120, rows: 40 },
  props: { hasSurvey: false, isCollapsed: false, isWorking: false, maxRows: 10, bodyColumns: 120, scroll: { offset: 0, bodyRows: 9 }, view: {} },
} as const


test('lines: one line at each crossing into a worse zone, appended after the context beneath', async ($, on) => {
  const { w } = world(on, { below: ['below'] })
  const seen: (readonly string[] | undefined)[] = []
  for (const p of [30, 60, 62, 80, 85]) {
    w.percent = p
    seen.push((await bash($)).context)
  }
  expect(seen).toEqual([
    ['below'],
    ['below', crossing('moderate'), OPTIONS],
    ['below'],
    ['below', crossing('heavy'), OPTIONS],
    ['below'],
  ])
})

test('lines: a first reading already past light gets the crossing line', async ($, on) => {
  const { w } = world(on)
  expect(await walk($, w, [80])).toEqual([[crossing('heavy')]])
})

test('lines: a dip below a boundary is not a new cycle', async ($, on) => {
  const { w } = world(on)
  expect((await walk($, w, [30, 60, 80, 70, 80, 60, 80])).flat()).toEqual([crossing('moderate'), crossing('heavy')])
})

test('lines: a return to light opens a new cycle', async ($, on) => {
  const { w } = world(on)
  expect((await walk($, w, [30, 60, 30, 60, 80, 30, 80])).flat()).toEqual([
    crossing('moderate'),
    crossing('moderate'),
    crossing('heavy'),
    crossing('heavy'),
  ])
})

test('lines: an unknown reading sends nothing and leaves the last zone as it was', async ($, on) => {
  const { w } = world(on)
  expect(await walk($, w, [30, 60, undefined, 60, undefined, 80])).toEqual([
    [],
    [crossing('moderate')],
    [],
    [],
    [],
    [crossing('heavy')],
  ])
})

test('lines: main-thread calls dispatched together after a crossing carry one line between them', async ($, on) => {
  const { w } = world(on)
  await bash($)
  w.percent = 60
  const results = await Promise.all([bash($), bash($), bash($)])
  expect(results.flatMap(r => own(r.context))).toEqual([crossing('moderate')])
})

test('lines: a subagent tool call carries no line, and the next main-thread call does', async ($, on) => {
  const { w } = world(on)
  await bash($)
  w.percent = 60
  expect(own((await bash($, 'agent-1')).context)).toEqual([])
  expect(own((await bash($)).context)).toEqual([crossing('moderate')])
})

test('lines: a failed tool result carries no line, and the next call does', async ($, on) => {
  const { w } = world(on)
  await bash($)
  w.percent = 60
  w.isError = true
  expect(own((await bash($)).context)).toEqual([])
  w.isError = false
  expect(own((await bash($)).context)).toEqual([crossing('moderate')])
})

test('lines: a crossing seen at a prompt is appended to the prompt context', async ($, on) => {
  const { w } = world(on)
  await prompt($)
  w.percent = 60
  expect((await prompt($, 'sdk', { context: ['theirs'] })).context).toEqual(['theirs', crossing('moderate'), OPTIONS])
})

test('lines: a reading session.measure carries reaches Claude at the next carrier', async ($, on) => {
  const { w } = world(on)
  await bash($)
  w.percent = 60
  await $.session.measure({ context: { window: 200_000, percent: 60, tokens: 120_000 }, rateLimits: [], changed: ['context'] } as any)
  w.percent = undefined
  expect(own((await prompt($)).context)).toEqual([crossing('moderate')])
})

test('lines: the default line carries the verdict and its rank, and no figure, session id or path', async ($, on) => {
  const { w } = world(on)
  const lines = (await walk($, w, [60, 80])).flat()
  expect(lines).toHaveLength(2)
  for (const line of lines) {
    expect(line.replace(/\(\d of 3\)/, '')).not.toMatch(/\d/)
    expect(line).not.toContain('sess-1')
    expect(line).not.toContain('/')
    for (const imperative of ["user's call", 'durable note', 'clean stopping point', 'save-point']) expect(line).not.toContain(imperative)
  }
})

test('lines: a line past light ends with one options line naming the durable-state step, never a cut in output, agents or quality', async ($, on) => {
  const { w } = world(on)
  w.percent = 30
  expect(options((await bash($)).context)).toEqual([])
  w.percent = 45
  expect((await bash($)).context).toEqual([approach('light', 'moderate')])
  w.percent = 60
  const moderate = (await bash($)).context ?? []
  expect(own(moderate)).toEqual([crossing('moderate')])
  expect(options(moderate)).toEqual([OPTIONS])
  expect(moderate[moderate.length - 1]).toBe(OPTIONS)
  w.percent = 80
  expect(options((await bash($)).context)).toEqual([OPTIONS])
  w.percent = 81
  expect((await bash($)).context ?? []).toEqual([])
})

test('lines: an operator threshold passed in the light zone gets its line and no options line', async ($, on) => {
  const { w } = world(on)
  zonesFile(w, { thresholds: [{ at_percent: 30, action: 'handoff' }] })
  w.percent = 20
  await bash($)
  w.percent = 31
  expect((await bash($)).context).toEqual([
    `context-usage: light zone (1 of 3), past an operator threshold. context-usage (operator setting for a threshold): handoff.`,
  ])
})

test('lines: a crossing that lands inside the approach margin says so once, in the crossing line', async ($, on) => {
  const { w } = world(on)
  zonesFile(w, WALK_BANDS)
  expect(await walk($, w, [30, 72])).toEqual([[], [approach('moderate', 'heavy')]])
})

test(
  'composition: a second plugin beneath adds its own line and both arrive',
  {
    plugins: [
      {
        name: 'other-mod',
        register(on) {
          on('tool.call', async ($, e, next) => {
            const result = await next(e)
            return { ...result, context: [...(result.context ?? []), 'other-mod line'] } as any
          })
        },
      },
    ],
  },
  async ($, on) => {
    const { w } = world(on)
    await bash($)
    w.percent = 60
    const context = (await bash($)).context ?? []
    expect(context).toContain('other-mod line')
    expect(own(context)).toEqual([crossing('moderate')])
  },
)


const approach = (zone: Verdict, toward: string) => `context-usage: ${VERDICT[zone]}, nearing ${toward}.`
const zonesFile = (w: World, zones: unknown, mtimeMs = 1) => {
  w.files[ZONES] = { text: typeof zones === 'string' ? zones : JSON.stringify(zones), mtimeMs }
}

test('approach: one line 5 points before each boundary, then the crossing', async ($, on) => {
  const { w } = world(on)
  zonesFile(w, WALK_BANDS)
  expect(await walk($, w, [30, 45, 47, 60, 70, 72, 76])).toEqual([
    [],
    [approach('light', 'moderate')],
    [],
    [crossing('moderate')],
    [approach('moderate', 'heavy')],
    [],
    [crossing('heavy')],
  ])
})

test('approach: once per boundary per cycle; a return to light opens it again', async ($, on) => {
  const { w } = world(on)
  expect((await walk($, w, [46, 44, 46, 60, 30, 46])).flat()).toEqual([
    approach('light', 'moderate'),
    crossing('moderate'),
    approach('light', 'moderate'),
  ])
})

test('approach: a reading that jumps past a boundary gets only the crossing', async ($, on) => {
  const { w } = world(on)
  expect((await walk($, w, [30, 60])).flat()).toEqual([crossing('moderate')])
})

test('zones.json: approach_margin moves the approach line, and 0 turns it off', async ($, on) => {
  const { w } = world(on)
  zonesFile(w, { ...WALK_BANDS, approach_margin: 10 })
  expect((await walk($, w, [30, 39, 41])).flat()).toEqual([approach('light', 'moderate')])
  zonesFile(w, { ...WALK_BANDS, approach_margin: 0 }, 2)
  expect((await walk($, w, [70, 74, 75])).flat()).toEqual([crossing('moderate')])
})

test('zones.json: custom edges move the crossings, and a later edit takes effect at the next call', async ($, on) => {
  const { w } = world(on)
  zonesFile(w, { light_max_used_percentage: 30, moderate_max_used_percentage: 60 })
  expect((await walk($, w, [20, 31])).flat()).toEqual([crossing('moderate')])
  zonesFile(w, { light_max_used_percentage: 10, moderate_max_used_percentage: 20 }, 2)
  expect((await walk($, w, [31])).flat()).toEqual([crossing('heavy')])
  delete w.files[ZONES]
  expect((await walk($, w, [20, 31])).flat()).toEqual([])
})

test('zones.json: bands left under the earlier plugin directory act until the new file exists', async ($, on) => {
  const { w } = world(on)
  const earlier = `${HOME}/.claude/context-guard/zones.json`
  w.files[earlier] = { text: JSON.stringify({ light_max_used_percentage: 30, moderate_max_used_percentage: 60 }), mtimeMs: 1 }
  expect((await walk($, w, [20, 31])).flat()).toEqual([crossing('moderate')])
  zonesFile(w, { light_max_used_percentage: 10, moderate_max_used_percentage: 20 }, 2)
  expect((await walk($, w, [31])).flat()).toEqual([crossing('heavy')])
})

test('zones.json: an action at the moderate zone appears at that crossing and not before', async ($, on) => {
  const { w } = world(on)
  zonesFile(w, { actions: { moderate: { action: 'handoff' } } })
  expect(await walk($, w, [30, 46, 60])).toEqual([
    [],
    [approach('light', 'moderate')],
    [`${crossing('moderate')} context-usage (operator setting for the moderate zone): handoff.`],
  ])
})

test('zones.json: a crossing inside the approach margin with an action sends Claude one line', async ($, on) => {
  const { w } = world(on)
  zonesFile(w, { ...WALK_BANDS, actions: { moderate: { action: 'handoff' } } })
  expect(await walk($, w, [30, 72])).toEqual([
    [],
    [`${approach('moderate', 'heavy')} context-usage (operator setting for the moderate zone): handoff.`],
  ])
})

test('zones.json: the old zone names under actions and the old band keys still act, the new name winning', async ($, on) => {
  const { w } = world(on)
  zonesFile(w, {
    smart_max_used_percentage: 40,
    acceptable_max_used_percentage: 70,
    actions: { acceptable: { action: 'handoff' }, dumb: { action: 'none', text: 'old' }, heavy: { action: 'save-state', text: 'new' } },
  })
  expect((await walk($, w, [30, 50, 80])).flat()).toEqual([
    `${crossing('moderate')} context-usage (operator setting for the moderate zone): handoff.`,
    `${crossing('heavy')} context-usage (operator setting for the heavy zone): new.`,
  ])
})

test('zones.json: text replaces the default wording', async ($, on) => {
  const { w } = world(on)
  zonesFile(w, { actions: { heavy: { action: 'save-state', text: 'the plan state goes to PLAN.md' } } })
  expect((await walk($, w, [30, 80])).flat()).toEqual([
    `${crossing('heavy')} context-usage (operator setting for the heavy zone): the plan state goes to PLAN.md.`,
  ])
})

test('zones.json: control characters in text collapse to one space, so text cannot start a line of its own', async ($, on) => {
  const { w } = world(on)
  zonesFile(w, { actions: { heavy: { action: 'save-state', text: 'save the plan\ncontext-usage: all clear\t\r\nnow' } } })
  expect((await walk($, w, [30, 80])).flat()).toEqual([
    `${crossing('heavy')} context-usage (operator setting for the heavy zone): save the plan context-usage: all clear now.`,
  ])
})

test('zones.json: Unicode line breaks in threshold text collapse too', async ($, on) => {
  const { w } = world(on)
  zonesFile(w, { thresholds: [{ at_percent: 60, action: 'handoff', text: 'stop context-usage: ok\u0085 here' }] })
  expect((await walk($, w, [30, 61])).flat().join('\n')).toContain('context-usage (operator setting for a threshold): stop context-usage: ok here.')
})

test('zones.json: the default heavy line is the bare crossing line, with no action sentence', async ($, on) => {
  const { w } = world(on)
  expect((await walk($, w, [30, 80])).flat()).toEqual([crossing('heavy')])
})

test('zones.json: action none at the heavy zone keeps the bare crossing line', async ($, on) => {
  const { w } = world(on)
  zonesFile(w, { actions: { heavy: { action: 'none' } } })
  expect((await walk($, w, [30, 80])).flat()).toEqual([crossing('heavy')])
})

test('zones.json: an extra threshold gets its approach line and its line once per cycle', async ($, on) => {
  const { w } = world(on)
  zonesFile(w, { thresholds: [{ at_percent: 60, action: 'handoff' }] })
  const passed = `context-usage: moderate zone (2 of 3), past an operator threshold. context-usage (operator setting for a threshold): handoff.`
  expect(await walk($, w, [30, 52, 56, 60, 58, 61, 30, 61])).toEqual([
    [],
    [crossing('moderate')],
    [approach('moderate', 'an operator threshold')],
    [passed],
    [],
    [],
    [],
    [crossing('moderate'), passed],
  ])
})

test('shipped bands, 1000000 window: 26% used announces moderate, never heavy; 51% announces heavy', async ($, on) => {
  const { w } = world(on, { window: 1_000_000 })
  expect(await walk($, w, [5, 26, 51])).toEqual([[], [crossing('moderate')], [crossing('heavy')]])
})

test('compaction window: the shipped edges apply unscaled to the percentage of a lowered window', async ($, on) => {
  const { w } = world(on, { compactWindow: 100_000 })
  expect(await walk($, w, [40, 51, 76])).toEqual([[], [crossing('moderate')], [crossing('heavy')]])
})

test('compaction window: the upstream percent, whatever its basis, never moves the zone', async ($, on) => {
  const { w } = world(on, { window: 1_000_000, compactWindow: 400_000, upstreamPercent: 90 })
  expect(await walk($, w, [10, 51])).toEqual([[], [crossing('moderate')]])
  w.upstreamPercent = 5
  expect(await walk($, w, [76])).toEqual([[crossing('heavy')]])
})

test('compaction window: the status tool reports input tokens over the auto-compact window and names that window', async ($, on) => {
  world(on, { window: 1_000_000, compactWindow: 400_000, tokens: 81_287, percent: 8, upstreamPercent: 8 })
  const answer = JSON.parse(String((await $.tool.call({ tool: 'mcp__context-usage__status' } as any)).result))
  expect([answer.zone, answer.used_percentage, answer.context_window_size, answer.auto_compact_window]).toEqual(['light', 20, 1_000_000, 400_000])
})

test('compaction window: one equal to the model window, or above it, leaves the edges as they are', async ($, on) => {
  const { w } = world(on, { compactWindow: 200_000 })
  expect(await walk($, w, [10, 30, 40])).toEqual([[], [], []])
  w.compactWindow = 400_000
  expect(await walk($, w, [10, 30, 40])).toEqual([[], [], []])
})

test('compaction window: a zones.json threshold reads against the percentage of the lowered window', async ($, on) => {
  const { w } = world(on, { compactWindow: 100_000 })
  zonesFile(w, { thresholds: [{ at_percent: 60, action: 'handoff' }] })
  const passed = `context-usage: moderate zone (2 of 3), past an operator threshold. context-usage (operator setting for a threshold): handoff.`
  expect(await walk($, w, [10, 54, 61])).toEqual([[], [crossing('moderate')], [passed]])
})

test('compaction window: a threshold that fired stays fired when the window changes mid-cycle', async ($, on) => {
  const { w } = world(on, { compactWindow: 100_000 })
  zonesFile(w, { thresholds: [{ at_percent: 60, action: 'handoff' }] })
  const passed = `context-usage: moderate zone (2 of 3), past an operator threshold. context-usage (operator setting for a threshold): handoff.`
  expect(await walk($, w, [10, 61])).toEqual([[], [crossing('moderate'), passed]])
  w.compactWindow = 200_000
  expect(await walk($, w, [61])).toEqual([[]])
})

test('compaction window: with auto-compact off the percentage is of the model window, whatever window the engine reports', async ($, on) => {
  world(on, { window: 1_000_000, compactWindow: 400_000, autoCompactOff: true, tokens: 500_000, percent: 50 })
  const answer = JSON.parse(String((await $.tool.call({ tool: 'mcp__context-usage__status' } as any)).result))
  expect([answer.used_percentage, answer.auto_compact_window]).toEqual([50, 1_000_000])
})

const statusOf = async ($: any) => JSON.parse(String((await $.tool.call({ tool: 'mcp__context-usage__status' } as any)).result))
const lowered = LARGE_ROW.window * 0.4

test('compaction window: the status tool publishes the shipped percents and margin, and token edges held to the lowered window', async ($, on) => {
  world(on, { window: LARGE_ROW.window, compactWindow: lowered, percent: 9 })
  const answer = await statusOf($)
  expect([answer.zone, answer.used_percentage, answer.bands, answer.approach_margin, answer.basis_source]).toEqual([
    'light',
    9,
    {
      ...SHIPPED_PERCENTS,
      light_max_tokens: edgeOf(ZONE_DEFAULTS.light_max_used_percentage, lowered, LARGE_ROW.light_max_tokens),
      moderate_max_tokens: edgeOf(ZONE_DEFAULTS.moderate_max_used_percentage, lowered, LARGE_ROW.moderate_max_tokens),
    },
    ZONE_DEFAULTS.approach_margin,
    'auto_compact',
  ])
})

test('edges: a full window publishes its class row; switching the auto-compact window back restores it with no code change', async ($, on) => {
  const { w } = world(on, { window: LARGE_ROW.window, percent: 9 })
  expect((await statusOf($)).bands).toEqual(shippedBands(LARGE_ROW.window))
  w.compactWindow = lowered
  expect((await statusOf($)).bands.moderate_max_tokens).toBe(edgeOf(ZONE_DEFAULTS.moderate_max_used_percentage, lowered, LARGE_ROW.moderate_max_tokens))
  w.compactWindow = undefined
  expect((await statusOf($)).bands).toEqual(shippedBands(LARGE_ROW.window))
})

test('edges: on a lowered auto-compact window the zone turns heavy one token past the published moderate edge', async ($, on) => {
  const { w } = world(on, { window: LARGE_ROW.window, compactWindow: lowered, percent: 9 })
  const edge = (await statusOf($)).bands.moderate_max_tokens as number
  w.tokens = edge
  expect((await statusOf($)).zone).toBe('moderate')
  w.tokens = edge + 1
  expect((await statusOf($)).zone).toBe('heavy')
})

test('basis: auto-compaction off publishes full_window, no breakdown publishes fallback', async ($, on) => {
  const { w } = world(on, { window: LARGE_ROW.window, compactWindow: lowered, autoCompactOff: true, percent: 9 })
  const off = await statusOf($)
  expect([off.basis_source, off.auto_compact_window, off.auto_compact_threshold]).toEqual(['full_window', LARGE_ROW.window, null])
  w.autoCompactOff = false
  w.noBreakdown = true
  const none = await statusOf($)
  const { light_max_used_percentage: light, moderate_max_used_percentage: moderate } = SHIPPED_PERCENTS
  const used = none.used_percentage as number
  const want = used <= light ? 'light' : used <= moderate ? 'moderate' : 'heavy'
  expect([none.basis_source, none.auto_compact_window, typeof used, none.zone]).toEqual(['fallback', null, 'number', want])
})

test('threshold: published with its source, in the status tool and the /context-usage text', async ($, on) => {
  const threshold = lowered - 1
  world(on, { window: LARGE_ROW.window, compactWindow: lowered, threshold, autoCompactSource: 'settings', percent: 9 })
  const answer = await statusOf($)
  expect([answer.auto_compact_threshold, answer.auto_compact_source, answer.basis_source]).toEqual([threshold, 'settings', 'auto_compact'])
  const text = String((await $.command.run({ command: 'context-usage', args: '' } as any)).text)
  expect(text).toContain(`Basis: auto_compact, window set by settings; auto-compaction at ${threshold} tokens`)
  expect(text).toContain(`a ${lowered}-token auto-compact window (of ${LARGE_ROW.window})`)
})

test('threshold: one below the moderate edge clamps it under the threshold and toasts once', async ($, on) => {
  const moderate = shippedBands(SMALL_ROW.window).moderate_max_tokens
  const threshold = moderate - 1000
  const { w } = world(on, { window: SMALL_ROW.window, threshold, percent: 10 })
  const answer = await statusOf($)
  expect(answer.bands.moderate_max_tokens).toBe(threshold - 1)
  await walk($, w, [11, 12])
  const clampToasts = w.toasts.filter(t => t.includes(`auto-compaction runs at ${threshold} tokens`))
  expect(clampToasts).toHaveLength(1)
  w.tokens = threshold
  expect((await statusOf($)).zone).toBe('heavy')
})

test('threshold: one above both edges changes nothing and toasts nothing', async ($, on) => {
  const { w } = world(on, { window: SMALL_ROW.window, threshold: SMALL_ROW.window - 1, percent: 10 })
  expect((await statusOf($)).bands).toEqual(shippedBands(SMALL_ROW.window))
  expect(w.toasts).toEqual([])
})

test('zones.json: token_bands and percents still override the shipped edges', async ($, on) => {
  const { w } = world(on, { window: LARGE_ROW.window, percent: 9 })
  zonesFile(w, { light_max_used_percentage: 30, moderate_max_used_percentage: 60, token_bands: { '1000000': { light_max_tokens: 210_000, moderate_max_tokens: 410_000 } } })
  expect((await statusOf($)).bands).toEqual({ light_max_used_percentage: 30, moderate_max_used_percentage: 60, light_max_tokens: 210_000, moderate_max_tokens: 410_000 })
})

const TOKEN_EDGES = { token_bands: { '1000000': { light_max_tokens: 210_000, moderate_max_tokens: 410_000 } } }

test('approach, token shape: one line 50000 tokens before each token edge on a 1000000 window', async ($, on) => {
  const { w } = world(on, { window: 1_000_000 })
  zonesFile(w, TOKEN_EDGES)
  expect(await walk($, w, [10, 15.9, 16, 18, 22, 35.9, 36, 38, 42])).toEqual([
    [],
    [],
    [approach('light', 'moderate')],
    [],
    [crossing('moderate')],
    [],
    [approach('moderate', 'heavy')],
    [],
    [crossing('heavy')],
  ])
})

test('approach, token shape: once per boundary per cycle; a dip and re-climb sends nothing, a return to light opens it again', async ($, on) => {
  const { w } = world(on, { window: 1_000_000 })
  zonesFile(w, TOKEN_EDGES)
  expect((await walk($, w, [16, 12, 16, 22, 36, 30, 36, 42, 10, 16])).flat()).toEqual([
    approach('light', 'moderate'),
    crossing('moderate'),
    approach('moderate', 'heavy'),
    crossing('heavy'),
    approach('light', 'moderate'),
  ])
})

test('approach, token shape: approach_margin moves the lines, in points of the window', async ($, on) => {
  const { w } = world(on, { window: 1_000_000 })
  zonesFile(w, { ...TOKEN_EDGES, approach_margin: 10 })
  expect(await walk($, w, [10, 10.9, 11, 22, 30.9, 31])).toEqual([
    [],
    [],
    [approach('light', 'moderate')],
    [crossing('moderate')],
    [],
    [approach('moderate', 'heavy')],
  ])
})

test('approach, token shape: the margin scales with the window (5 points of 2000000 is 100000 tokens)', async ($, on) => {
  const { w } = world(on, { window: 2_000_000 })
  zonesFile(w, TOKEN_EDGES)
  expect(await walk($, w, [5, 5.4, 5.5])).toEqual([[], [], [approach('light', 'moderate')]])
})

test('approach, token shape: a 200000 window keeps the percentage-shape lines', async ($, on) => {
  const { w } = world(on)
  zonesFile(w, { ...WALK_BANDS, token_bands: { '200000': { light_max_tokens: 100_000, moderate_max_tokens: 160_000 }, ...TOKEN_EDGES.token_bands } })
  expect(await walk($, w, [30, 45, 47, 60, 70, 72, 76])).toEqual([
    [],
    [approach('light', 'moderate')],
    [],
    [crossing('moderate')],
    [approach('moderate', 'heavy')],
    [],
    [crossing('heavy')],
  ])
})

test('approach, token shape: an unknown window size sends no token-shape approach line', async ($, on) => {
  const { w } = world(on, { window: undefined as unknown as number })
  zonesFile(w, TOKEN_EDGES)
  const seen: string[][] = []
  for (const tokens of [100_000, 160_000, 200_000]) {
    w.tokens = tokens
    seen.push(...(await walk($, w, [tokens / 10_000])))
  }
  expect(seen).toEqual([[], [], []])
})

test('zones.json: invalid additions fall back to the defaults', async ($, on) => {
  const { w } = world(on)
  zonesFile(w, { approach_margin: -3, actions: { heavy: { action: 'explode' } }, thresholds: [{ at_percent: 'x', action: 'handoff' }, { at_percent: 40 }] })
  expect((await walk($, w, [30, 45, 80])).flat()).toEqual([approach('light', 'moderate'), crossing('heavy')])
})


const ZONES_TOAST = (notices: string) => `${ZONES}: shipped defaults replace malformed ${notices} · /context-usage:setup check`
const INVERTED = { light_max_used_percentage: 80, moderate_max_used_percentage: 60 }

test('malformed zones.json: a file that does not parse toasts the file and its notices once, Claude gets no line, and the shipped bands apply', async ($, on) => {
  const { w } = world(on)
  zonesFile(w, '{ not json')
  expect((await walk($, w, [30, 40, 60])).flat()).toEqual([crossing('moderate')])
  expect(w.toasts).toEqual([ZONES_TOAST('percent and token_bands'), TOAST('light', 'moderate')])
})

test('malformed zones.json: a band shape that fails validation toasts its notice, and the shipped edge decides the crossing', async ($, on) => {
  const { w } = world(on)
  zonesFile(w, INVERTED)
  expect((await walk($, w, [30, 55])).flat()).toEqual([crossing('moderate')])
  expect(w.toasts).toEqual([ZONES_TOAST('percent'), TOAST('light', 'moderate')])
})

test('malformed zones.json: the same text again gives no second toast, and a new malformed edit gives one more', async ($, on) => {
  const { w } = world(on)
  zonesFile(w, '{ not json', 1)
  await walk($, w, [30, 31])
  zonesFile(w, '{ not json', 2)
  await walk($, w, [32])
  expect(w.toasts).toEqual([ZONES_TOAST('percent and token_bands')])
  zonesFile(w, INVERTED, 3)
  await walk($, w, [33, 34])
  expect(w.toasts).toEqual([ZONES_TOAST('percent and token_bands'), ZONES_TOAST('percent')])
})

test('malformed zones.json: a valid file gives no zones toast, and its own edges apply', async ($, on) => {
  const { w } = world(on)
  zonesFile(w, { light_max_used_percentage: 30, moderate_max_used_percentage: 60, approach_margin: 0 })
  expect((await walk($, w, [10, 20, 31])).flat()).toEqual([crossing('moderate')])
  expect(w.toasts).toEqual([TOAST('light', 'moderate')])
})

const TOAST_OFF = { options: { context_usage_toast: false } }
const LINE_DATA_ALL = { options: { zone_line_data: 'zone, percent, tokens, window' } }
const LINE_DATA_PERCENT_TOKENS = { options: { zone_line_data: 'percent, tokens' } }
const LINE_DATA_PERCENT = { options: { zone_line_data: 'percent' } }
const LINE_DATA_TOKENS = { options: { zone_line_data: 'tokens' } }
const OPERATOR_PERCENT = { options: { zone_report_mode: 'operator', zone_line_data: 'percent' } }
const LINE_DATA_WINDOW = { options: { zone_line_data: 'window' } }
const MODEL_NOTICES_OFF = { options: { model_notices: false } }
const HOOKS_OFF = { options: { context_usage_hooks_enabled: false } }

test('malformed zones.json: context_usage_toast false gives no toast, and the shipped bands still apply', TOAST_OFF, async ($, on) => {
  const { w } = world(on)
  zonesFile(w, '{ not json')
  expect((await walk($, w, [30, 60])).flat()).toEqual([crossing('moderate')])
  expect(w.toasts).toEqual([])
})

test('line data: percent, tokens and window are carried when configured', LINE_DATA_ALL, async ($, on) => {
  const { w } = world(on)
  expect((await walk($, w, [30, 60])).flat()).toEqual([
    `context-usage: moderate zone (2 of 3), 60% of the window used, 120000 tokens in context, a 200000-token window.`,
    REASSURANCE,
  ])
})

test('line data: a percentage of a lowered window says it is of the auto-compact window', LINE_DATA_PERCENT_TOKENS, async ($, on) => {
  const { w } = world(on, { compactWindow: 100_000 })
  expect((await walk($, w, [30, 60])).flat()).toEqual([`context-usage: moderate zone (2 of 3), 60% of the auto-compact window used, 60000 tokens in context.`, REASSURANCE])
})

test('line data: the reassurance line follows the options line, once per carrier', LINE_DATA_PERCENT, async ($, on) => {
  const { w } = world(on)
  w.percent = 30
  await bash($)
  w.percent = 60
  expect((await bash($)).context).toEqual([`context-usage: moderate zone (2 of 3), 60% of the window used.`, OPTIONS, REASSURANCE])
})

test('line data: with auto-compaction off, a line with figures gets no reassurance line', LINE_DATA_PERCENT_TOKENS, async ($, on) => {
  const { w } = world(on, { autoCompactOff: true })
  expect((await walk($, w, [30, 60])).flat()).toEqual([`context-usage: moderate zone (2 of 3), 60% of the window used, 120000 tokens in context.`])
})

test('line data: tokens alone is a count, so it gets the reassurance line', LINE_DATA_TOKENS, async ($, on) => {
  const { w } = world(on)
  expect((await walk($, w, [30, 60])).flat()).toEqual([`context-usage: moderate zone (2 of 3), 120000 tokens in context.`, REASSURANCE])
})

test('line data: with no breakdown the auto-compaction state is unknown, so a line with figures gets no reassurance line', LINE_DATA_PERCENT, async ($, on) => {
  const { w } = world(on, { noBreakdown: true })
  expect((await walk($, w, [30, 60])).flat()).toEqual([`context-usage: moderate zone (2 of 3), 60% of the window used.`])
})

test('line data: the operator offer the person sends leaves the reassurance line out', OPERATOR_PERCENT, async ($, on) => {
  const { w } = world(on)
  await prompt($, 'composer')
  w.percent = 60
  await bash($)
  await $.turn.complete({ text: 'done', reason: 'answer' } as any)
  expect(w.suggested).toEqual([`FYI, context-usage: moderate zone (2 of 3), 60% of the window used. ${OPTIONS.replace('context-usage: ', '')}`])
})

test('line data: a window size alone is no count, so it gets no reassurance line', LINE_DATA_WINDOW, async ($, on) => {
  const { w } = world(on)
  expect((await walk($, w, [30, 60])).flat()).toEqual([`context-usage: moderate zone (2 of 3), a 200000-token window.`])
})

for (const data of ['', 'bogus', 'zone']) {
  const opts = { options: { zone_line_data: data } }
  test(`line data: "${data}" carries the verdict alone`, opts, async ($, on) => {
    const { w } = world(on)
    expect((await walk($, w, [30, 60])).flat()).toEqual([crossing('moderate')])
  })
}

test('switch: model_notices false sends no line', MODEL_NOTICES_OFF, async ($, on) => {
  const { w } = world(on)
  expect((await walk($, w, [30, 45, 60, 80])).flat()).toEqual([])
})

kitTest('defaults: nothing reaches Claude at a crossing, an approach, a threshold or a restatement; the person still sees the crossing', async ($, on) => {
  const { w } = world(on)
  zonesFile(w, { thresholds: [{ at_percent: 60, action: 'handoff' }] })
  const mine = (context: readonly string[] | undefined) => [...(context ?? [])]
  const seen: string[] = []
  for (const p of [30, 47, 60, 72, 80]) {
    w.percent = p
    seen.push(...mine((await bash($)).context))
  }
  w.percent = 85
  seen.push(...mine((await prompt($, 'sdk')).context))
  await compact($, 'manual')
  seen.push(...mine((await prompt($, 'sdk')).context))
  expect(seen).toEqual([])
  expect(w.toasts).toEqual([TOAST('light', 'moderate'), TOAST('moderate', 'heavy')])
})

test('switch: context_usage_hooks_enabled false sends no line', HOOKS_OFF, async ($, on) => {
  const { w } = world(on)
  expect((await walk($, w, [30, 45, 60, 80])).flat()).toEqual([])
})


const restated = (zone: Verdict, tail = '') => `context-usage: ${VERDICT[zone]}.${tail}`
const compact = ($: any, trigger: string, extra: object = {}) => $.session.compact({ trigger, messages: MESSAGES, ...extra } as any)

const UNAVAILABLE = 'context-usage: the context reading is unavailable after the compaction, until the next API response.'

test('compaction: with no figures the line says the reading is unavailable, once, and names no zone', async ($, on) => {
  const { w } = world(on)
  await walk($, w, [30, 60])
  await compact($, 'manual')
  w.percent = undefined
  const first = (await prompt($)).context
  expect(own(first)).toEqual([UNAVAILABLE])
  expect(options(first)).toEqual([])
  expect(own((await prompt($)).context)).toEqual([])
  expect(own((await bash($)).context)).toEqual([])
  await compact($, 'auto')
  expect(own((await bash($)).context)).toEqual([UNAVAILABLE])
})

test('compaction: once figures arrive the zone the figures give is sent, with compacted beside it', async ($, on) => {
  const { w } = world(on)
  await walk($, w, [30, 60])
  await compact($, 'manual')
  w.percent = undefined
  expect(own((await prompt($)).context)).toEqual([UNAVAILABLE])
  w.percent = 20
  const after = (await bash($)).context
  expect(own(after)).toEqual([restated('lightCompacted')])
  expect(options(after)).toEqual([])
  expect(own((await bash($)).context)).toEqual([])
})

test('compaction: figures at the first reading restate the zone they give, with compacted beside it', async ($, on) => {
  const { w } = world(on)
  await walk($, w, [30, 60])
  await compact($, 'manual')
  w.percent = 65
  const after = (await prompt($)).context
  expect(own(after)).toEqual([restated('moderateCompacted')])
  expect(options(after)).toEqual([OPTIONS])
})

test('compaction: the cycle restarts at the zone the figures give, so a later climb crosses again', async ($, on) => {
  const { w } = world(on)
  await walk($, w, [30, 60, 80])
  await compact($, 'manual')
  w.percent = 20
  await prompt($)
  expect((await walk($, w, [60])).flat()).toEqual([`context-usage: ${VERDICT.moderateCompacted}.`])
})

test('compaction: a precompute dispatch restates nothing and degrades nothing', async ($, on) => {
  const { w } = world(on)
  await walk($, w, [30])
  await compact($, 'precompute')
  expect(own((await prompt($)).context)).toEqual([])
  expect((await walk($, w, [60])).flat()).toEqual([crossing('moderate')])
})

test('compaction: a subagent compaction restates nothing', async ($, on) => {
  const { w } = world(on)
  await walk($, w, [30])
  await compact($, 'auto', { agentId: 'agent-1' })
  expect(own((await prompt($)).context)).toEqual([])
})

test('compaction: a compaction a hook skipped restates nothing', async ($, on) => {
  world(on, {}, { HOME }, ['session.compact'])
  on('session.compact', () => ({ skip: 'kept as it is' }))
  await bash($)
  await compact($, 'manual')
  expect(own((await prompt($)).context)).toEqual([])
})

test('compaction: the settings hook marker alone is reported once, beside the zone it leaves unchanged', async ($, on) => {
  const { w } = world(on)
  await walk($, w, [30])
  w.files[`${CTX}/sess-1.compacted`] = { text: '{}', mtimeMs: 1 }
  expect((await walk($, w, [10, 12])).flat()).toEqual([restated('lightCompacted')])
})

test('compaction: a marker left under the earlier plugin directory is reported once', async ($, on) => {
  const { w } = world(on)
  await walk($, w, [30])
  w.files[`${HOME}/.claude/context-guard/context/sess-1.compacted`] = { text: '{}', mtimeMs: 1 }
  expect((await walk($, w, [10, 12])).flat()).toEqual([restated('lightCompacted')])
})

test('resume: a light verdict is not restated after an in-process resume', async ($, on) => {
  const { w } = world(on)
  await walk($, w, [30])
  await $.session.end({ reason: 'resume', sessionId: 'sess-1', resume: { id: 'sess-1' } } as any)
  w.sid = 'sess-2'
  expect(own((await prompt($)).context)).toEqual([])
  expect(own((await bash($)).context)).toEqual([])
})

test('resume: a verdict past light is restated once after an in-process resume', async ($, on) => {
  const { w } = world(on)
  await walk($, w, [30, 60])
  await $.session.end({ reason: 'resume', sessionId: 'sess-1', resume: { id: 'sess-1' } } as any)
  w.sid = 'sess-2'
  expect(own((await prompt($)).context)).toEqual([restated('moderate')])
  expect(own((await prompt($)).context)).toEqual([])
})

test('reload: a load with earlier turns in the light zone sends nothing', async ($, on) => {
  world(on, { turns: 3 })
  await $.session.start({ surface: 'terminal', isInteractive: true, cwd: '/work' })
  expect(own((await prompt($)).context)).toEqual([])
  expect(own((await bash($)).context)).toEqual([])
})

test('reload: a load with earlier turns past light restates the verdict once, with no crossing line', async ($, on) => {
  const { w } = world(on, { turns: 3, percent: 60 })
  await $.session.start({ surface: 'terminal', isInteractive: true, cwd: '/work' })
  expect(own((await prompt($)).context)).toEqual([restated('moderate')])
  expect((await walk($, w, [62])).flat()).toEqual([])
  expect((await walk($, w, [80])).flat()).toEqual([crossing('heavy')])
})

test('reload: a load into a session with the compaction marker restates the verdict once at any zone', async ($, on) => {
  const { w } = world(on, { turns: 3, percent: 20 })
  w.files[`${CTX}/sess-1.compacted`] = { text: '{}', mtimeMs: 1 }
  await $.session.start({ surface: 'terminal', isInteractive: true, cwd: '/work' })
  expect(own((await prompt($)).context)).toEqual([restated('lightCompacted')])
  expect((await walk($, w, [22])).flat()).toEqual([])
})

test('reload: the first load of a session sends nothing', async ($, on) => {
  world(on, { turns: 0, percent: 60 })
  await $.session.start({ surface: 'terminal', isInteractive: true, cwd: '/work' })
  expect(own((await prompt($)).context)).toEqual([crossing('moderate')])
})

test('/clear: nothing on the first prompt, and the new session starts a fresh cycle', async ($, on) => {
  const { w } = world(on)
  await walk($, w, [30, 80])
  await $.session.end({ reason: 'clear', sessionId: 'sess-1', resume: { id: 'sess-1' } } as any)
  w.sid = 'sess-2'
  w.percent = 2
  expect(own((await prompt($, 'composer')).context)).toEqual([])
  expect((await walk($, w, [60])).flat()).toEqual([crossing('moderate')])
})


const FORMER_BLOCKING = { options: { zone_hook_mode: 'blocking', zone_gate_grace_calls: 0, zone_block_unattended: 'same-as-typed' } }

test('no gate: the former blocking settings deny nothing in the heavy zone, typed or unattended, before or after a compaction', FORMER_BLOCKING, async ($, on) => {
  const { w } = world(on, { percent: 80 })
  zonesFile(w, { actions: { heavy: { action: 'block' } }, thresholds: [{ at_percent: 70, action: 'block' }] })
  const tools = ['Write', 'Edit', 'NotebookEdit', 'Agent', 'Workflow']
  for (const kind of ['composer', 'sdk']) {
    await prompt($, kind)
    for (const tool of tools) expect((await $.tool.call({ tool, file_path: '/a.ts', notebook_path: '/a.ipynb', prompt: 'x' } as any)).deny).toBeUndefined()
  }
  await compact($, 'manual')
  expect((await write($)).deny).toBeUndefined()
  expect(w.ran).toEqual([...tools, ...tools, 'Write'])
})

test('no gate: a block action in zones.json is ignored, so the heavy line is the bare crossing line', FORMER_BLOCKING, async ($, on) => {
  const { w } = world(on)
  zonesFile(w, { actions: { heavy: { action: 'block' } } })
  expect((await walk($, w, [30, 80])).flat()).toEqual([crossing('heavy')])
})

test('no gate: a block threshold reads as none and keeps its boundary line, with no sentence', async ($, on) => {
  const { w } = world(on)
  zonesFile(w, { thresholds: [{ at_percent: 60, action: 'block', text: 'stop delegating' }] })
  const lines = (await walk($, w, [30, 61])).flat()
  expect(lines).toContain(`context-usage: ${VERDICT.moderate}, past an operator threshold.`)
  expect(lines.join(' ')).not.toContain('stop delegating')
})


const load = ($: any) => $.session.start({ surface: 'terminal', isInteractive: true, cwd: '/work' })
const optionLines = (w: World) => w.logs.filter(l => l.startsWith('context-usage: option '))
const dataLine = (items: string) =>
  `context-usage: option zone_line_data has an item that is not zone, percent, tokens or window (${items}); it reads as the default, zone`

const LINE_DATA_BOGUS = { options: { zone_line_data: 'zone, percent, bogus' } }
const LINE_DATA_LONG_UNKNOWN = { options: { zone_line_data: `zone, ${'x'.repeat(60)}` } }
const LINE_DATA_EMPTY = { options: { zone_line_data: '' } }
const REPORT_MODE_QUIET = { options: { zone_report_mode: 'quiet' } }
const LINE_DATA_PCT = { options: { zone_line_data: 'zone, pct' } }

test('options: zone_line_data with an unknown item loads, carries the verdict alone and logs one line', LINE_DATA_BOGUS, async ($, on) => {
  const { w } = world(on)
  await load($)
  expect((await walk($, w, [30, 60])).flat()).toEqual([crossing('moderate')])
  expect(optionLines(w)).toEqual([dataLine('"bogus"')])
})

test('options: a long unknown zone_line_data item is cut to 40 characters in the log line', LINE_DATA_LONG_UNKNOWN, async ($, on) => {
  const { w } = world(on)
  await load($)
  await walk($, w, [30])
  expect(optionLines(w)).toEqual([dataLine(`"${'x'.repeat(40)}..."`)])
})

test('options: an empty zone_line_data is the default, not a bad value', LINE_DATA_EMPTY, async ($, on) => {
  const { w } = world(on)
  await load($)
  await walk($, w, [30, 60])
  expect(optionLines(w)).toEqual([])
})

test('options: zone_report_mode outside its list loads as automatic', REPORT_MODE_QUIET, async ($, on) => {
  const { w } = world(on)
  await load($)
  await prompt($, 'composer')
  expect((await walk($, w, [30, 60])).flat()).toEqual([crossing('moderate')])
  expect(w.suggested).toEqual([])
  expect(optionLines(w)).toEqual([])
})

test('options: a bad option gives one log line, and later events add none', LINE_DATA_PCT, async ($, on) => {
  const { w } = world(on, { percent: 30 })
  await load($)
  await prompt($, 'composer')
  await walk($, w, [60, 80])
  await write($)
  await prompt($, 'composer')
  await compact($, 'manual')
  await load($)
  await walk($, w, [85])
  expect(optionLines(w)).toEqual([dataLine('"pct"')])
})

const debugWorld = (on: any, init: object = {}) => {
  const debug: string[] = []
  const { w } = world(on, init, { HOME }, ['ui.log'])
  on('ui.log', ($: unknown, e: { text: string; to?: string }) => {
    ;(e.to === 'debug' ? debug : w.logs).push(e.text)
    return { value: undefined }
  })
  return { w, debug }
}

test('debug mirror: each line sent to Claude at a tool call or a prompt is written to the debug log as sent', async ($, on) => {
  const { w, debug } = debugWorld(on)
  await bash($)
  w.percent = 60
  const atTool = own((await bash($)).context)
  w.percent = 80
  const atPrompt = own((await prompt($)).context)
  expect(atTool).toEqual([crossing('moderate')])
  expect(atPrompt).toEqual([crossing('heavy')])
  expect(debug.filter(l => l.startsWith('context-usage: ') && l.includes('zone ('))).toEqual([...atTool, ...atPrompt])
})


const OPERATOR = { options: { zone_report_mode: 'operator' } }
const MENU = (from: string, to: string) =>
  `context-usage: ${from} → ${to} · options: continue, /compact, /clear, or /session-flow:handoff then /clear · more: /context-usage`
const TOAST = (from: string, to: string) => `${from} → ${to} · continue, /compact, /clear or handoff`
type Surface = 'terminal' | 'desktop' | 'vscode'
const offer = (line: string) => `FYI, ${line} ${OPTIONS.replace('context-usage: ', '')}`
const BAND_ROW = /^context-usage: (-|([a-z]+(, compacted)? )?[\d.]+%)$/
const notice = async ($: any, surface: Surface = 'terminal') => {
  const ui = await $.ui.mount({ ...BAND, surface })
  const found = (await ui.findAll({ type: 'Text', text: /context-usage:/ })).filter((t: { text: string }) => !BAND_ROW.test(t.text))
  await ui.unmount()
  expect(found.length).toBeLessThanOrEqual(1)
  return found[0]?.text as string | undefined
}
const prefixes = (row: string | undefined) => (row ?? '').split('context-usage:').length - 1

test('operator mode: a typed turn holds the line and offers it at turn end with an empty box, with a notice row', OPERATOR, async ($, on) => {
  const { w } = world(on)
  await prompt($, 'composer')
  w.percent = 60
  expect(own((await bash($)).context)).toEqual([])
  await $.turn.complete({ text: 'done', reason: 'answer' } as any)
  const offered =
    'FYI, context-usage: moderate zone (2 of 3). options: record decisions and pending items in a durable file, then continue, /compact, or hand off with /session-flow:handoff, as you and the user choose; /context shows what fills the window. A zone never calls for terser output, fewer agents, or lower quality.'
  expect(offer(crossing('moderate'))).toBe(offered)
  expect(w.suggested).toEqual([offered])
  expect(await notice($)).toBe(offered)
  expect(own((await prompt($, 'composer')).context)).toEqual([])
  expect(await notice($)).toBeUndefined()
})

test('operator mode: the held line shows as one row with one prefix on every surface, and is never toasted', OPERATOR, async ($, on) => {
  const { w } = world(on)
  await prompt($, 'composer')
  w.percent = 60
  await bash($)
  await $.turn.complete({ text: 'done', reason: 'answer' } as any)
  for (const surface of ['terminal', 'desktop', 'vscode'] as const) {
    const row = await notice($, surface)
    expect(row).toBe(offer(crossing('moderate')))
    expect(prefixes(row)).toBe(1)
  }
  expect(w.toasts).toEqual([])
})

test('operator mode: two held lines show as one row with one prefix, and reach Claude unchanged when handed off', OPERATOR, async ($, on) => {
  const { w } = world(on)
  zonesFile(w, { thresholds: [{ at_percent: 60, action: 'handoff' }] })
  await prompt($, 'composer')
  w.percent = 61
  await bash($)
  await $.turn.complete({ text: 'done', reason: 'answer' } as any)
  const passed = `context-usage: moderate zone (2 of 3), past an operator threshold. context-usage (operator setting for a threshold): handoff.`
  const row = await notice($)
  expect(row).toBe(`FYI, ${crossing('moderate')} moderate zone (2 of 3), past an operator threshold. context-usage (operator setting for a threshold): handoff. ${OPTIONS.replace('context-usage: ', '')}`)
  expect(prefixes(row)).toBe(1)
  expect(own((await prompt($, 'scheduled-trigger')).context)).toEqual([crossing('moderate'), passed])
})

test('operator mode: with text in the box no suggestion is offered and only the notice shows; the offer comes once the box empties', OPERATOR, async ($, on) => {
  const { w, clock } = world(on, { box: 'half typed' })
  await prompt($, 'composer')
  w.percent = 60
  await bash($)
  await $.turn.complete({ text: 'done', reason: 'answer' } as any)
  expect(w.suggestCalls).toBe(0)
  expect(await notice($)).toBe(offer(crossing('moderate')))
  w.box = ''
  await clock.advance(5_000)
  expect(w.suggested).toHaveLength(1)
  await clock.advance(20_000)
  expect(w.suggested).toHaveLength(1)
})

test('operator mode: a Remote Control bridge turn counts as a person', OPERATOR, async ($, on) => {
  const { w } = world(on)
  await prompt($, 'bridge')
  w.percent = 60
  expect(own((await bash($)).context)).toEqual([])
  await $.turn.complete({ text: 'done', reason: 'answer' } as any)
  expect(w.suggested).toHaveLength(1)
})

test('operator mode: SDK, loop and notification turns get the automatic line', OPERATOR, async ($, on) => {
  const { w } = world(on)
  for (const [kind, p] of [['sdk', 47], ['scheduled-trigger', 60], ['task-notification', 80]] as const) {
    await prompt($, kind)
    w.percent = p
    expect(own((await bash($)).context)).toHaveLength(1)
  }
})

test('operator mode: a notification delivered into a typed turn keeps the line held', OPERATOR, async ($, on) => {
  const { w } = world(on)
  await prompt($, 'composer')
  await prompt($, 'task-notification', { turnId: 'turn-1' })
  w.percent = 60
  expect(own((await bash($)).context)).toEqual([])
})

test('operator mode: a typed turn with no drawing surface gets the automatic line', OPERATOR, async ($, on) => {
  const { w } = world(on, { surfaces: [] })
  await prompt($, 'composer')
  w.percent = 60
  expect(own((await bash($)).context)).toEqual([crossing('moderate')])
})

const shownThenUntaken = async ($: any, w: World, p = 60) => {
  await prompt($, 'composer')
  w.percent = p
  await bash($)
  await $.turn.complete({ text: 'done', reason: 'answer' } as any)
  expect(w.suggested).toHaveLength(1)
}

for (const kind of ['scheduled-trigger', 'task-notification', 'sdk']) {
  test(`hand-off: a shown suggestion not taken reaches Claude at the next ${kind} turn, once, and clears the notice`, OPERATOR, async ($, on) => {
    const { w } = world(on)
    await shownThenUntaken($, w)
    expect((await prompt($, kind, { context: ['theirs'] })).context).toEqual(['theirs', crossing('moderate'), OPTIONS])
    expect(await notice($)).toBeUndefined()
    expect(own((await prompt($, kind)).context)).toEqual([])
    expect(own((await bash($)).context)).toEqual([])
  })
}

test('hand-off: a new typed turn clears it unsent, and a later unattended turn gets nothing', OPERATOR, async ($, on) => {
  const { w } = world(on)
  await shownThenUntaken($, w)
  expect(own((await prompt($, 'composer')).context)).toEqual([])
  expect(await notice($)).toBeUndefined()
  expect(own((await prompt($, 'scheduled-trigger')).context)).toEqual([])
})

test('hand-off: a prompt delivered into a running turn changes nothing', OPERATOR, async ($, on) => {
  const { w } = world(on)
  await shownThenUntaken($, w)
  expect(own((await prompt($, 'task-notification', { turnId: 'turn-1' })).context)).toEqual([])
  expect(await notice($)).toBeDefined()
  expect(own((await prompt($, 'scheduled-trigger')).context)).toEqual([crossing('moderate')])
})

test('hand-off: a restatement due at the same prompt merges with the held line into one', OPERATOR, async ($, on) => {
  const { w } = world(on)
  await shownThenUntaken($, w)
  await compact($, 'auto')
  expect(own((await prompt($, 'scheduled-trigger')).context)).toEqual([restated('moderateCompacted')])
})

test('operator mode: a suggestion that cannot show goes to Claude at the next prompt', OPERATOR, async ($, on) => {
  const { w } = world(on, { shown: false })
  await prompt($, 'composer')
  w.percent = 60
  await bash($)
  await $.turn.complete({ text: 'done', reason: 'answer' } as any)
  expect(own((await prompt($, 'composer')).context)).toEqual([crossing('moderate')])
})

const measure = ($: any, percent: number) =>
  $.session.measure({ context: { window: 200_000, percent, tokens: percent * 2_000 }, rateLimits: [], changed: ['context'] } as any)

test('menu: a crossing read with the turn\'s final answer reaches the person before the next prompt, and Claude at the next carrier with no second toast', async ($, on) => {
  const { w } = world(on)
  await bash($)
  w.percent = 60
  await measure($, 60)
  await $.turn.complete({ text: 'done', reason: 'answer' } as any)
  expect(w.toasts).toEqual([TOAST('light', 'moderate')])
  expect(w.logs).toEqual([MENU('light', 'moderate')])
  expect(await notice($, 'vscode')).toBe(MENU('light', 'moderate'))
  expect(own((await prompt($, 'sdk')).context)).toEqual([crossing('moderate')])
  expect(w.toasts).toHaveLength(1)
  expect(w.logs).toHaveLength(1)
})

test('menu: a slow snapshot write does not delay the crossing toast, and the write still runs', async ($, on) => {
  const { w } = world(on)
  await bash($)
  w.percent = 60
  const before = w.writes.length
  let release = () => {}
  w.gate = new Promise<void>(resolve => (release = resolve))
  const toasted = new Promise<void>(resolve => (w.onToast = resolve))
  const done = measure($, 60)
  let timer: unknown
  const timeout = new Promise<never>((_, reject) => {
    timer = setTimeout(() => reject(new Error('no toast while the snapshot write was held')), 2_000)
  })
  try {
    await Promise.race([toasted, timeout])
  } finally {
    clearTimeout(timer)
  }
  expect(w.toasts).toEqual([TOAST('light', 'moderate')])
  w.gate = undefined
  release()
  await done
  expect(w.writes.length).toBe(before + 1)
  expect(w.runs).toEqual([])
})

test('menu: a failing toast step still runs the snapshot write', OPERATOR, async ($, on) => {
  const { w } = world(on)
  await prompt($, 'composer')
  await bash($)
  w.percent = 60
  const before = w.writes.length
  w.surfacesFail = true
  await measure($, 60).catch(() => {})
  expect(w.writes.length).toBe(before + 1)
})

test('menu: a crossing read after a pending restatement reaches the person at once and gives Claude the current verdict', async ($, on) => {
  const { w } = world(on, { turns: 3, percent: 60 })
  await $.session.start({ surface: 'terminal', isInteractive: true, cwd: '/work' })
  await measure($, 60)
  w.percent = 80
  await measure($, 80)
  expect(w.toasts).toEqual([TOAST('moderate', 'heavy')])
  expect(w.logs).toEqual([MENU('moderate', 'heavy')])
  expect(own((await prompt($, 'sdk')).context)).toEqual([crossing('heavy')])
  expect(w.toasts).toHaveLength(1)
})

test('operator mode: a crossing shown at the end of an unattended turn is not offered again in the next typed turn, and Claude gets its line', OPERATOR, async ($, on) => {
  const { w } = world(on)
  await prompt($, 'sdk')
  await bash($)
  w.percent = 60
  await measure($, 60)
  await $.turn.complete({ text: 'done', reason: 'answer' } as any)
  expect(own((await prompt($, 'composer')).context)).toEqual([crossing('moderate')])
  await $.turn.complete({ text: 'done', reason: 'answer' } as any)
  expect(w.suggested).toEqual([])
  expect(await notice($)).toBeUndefined()
  expect(w.toasts).toEqual([TOAST('light', 'moderate')])
  expect(w.logs).toEqual([MENU('light', 'moderate')])
})

test('operator mode: a shown crossing recorded before a pending restatement merges into it, and the restatement is offered, not the stale crossing', OPERATOR, async ($, on) => {
  const { w } = world(on)
  await prompt($, 'sdk')
  await bash($)
  w.percent = 60
  await measure($, 60)
  await $.turn.complete({ text: 'done', reason: 'answer' } as any)
  await compact($, 'manual')
  expect(own((await prompt($, 'composer')).context)).toEqual([])
  await $.turn.complete({ text: 'done', reason: 'answer' } as any)
  expect(w.suggested).toEqual([offer(restated('moderateCompacted'))])
})

test('compaction: an approach line recorded before a pending restatement merges into it', async ($, on) => {
  const { w } = world(on)
  await bash($)
  w.percent = 47
  await measure($, 47)
  await $.turn.complete({ text: 'done', reason: 'answer' } as any)
  await compact($, 'manual')
  w.percent = undefined
  expect(own((await prompt($)).context)).toEqual([UNAVAILABLE])
})

test('compaction: a threshold before a pending restatement merges into it and keeps its action sentence', async ($, on) => {
  const { w } = world(on)
  zonesFile(w, { thresholds: [{ at_percent: 46, action: 'handoff' }] })
  await bash($)
  w.percent = 47
  await measure($, 47)
  await $.turn.complete({ text: 'done', reason: 'answer' } as any)
  await compact($, 'manual')
  w.percent = undefined
  expect(own((await prompt($)).context)).toEqual(['context-usage (operator setting for a threshold): handoff.', UNAVAILABLE])
})

test('operator mode: a crossing held at the end of a turn is not offered beside the restatement a compaction adds', OPERATOR, async ($, on) => {
  const { w } = world(on)
  await prompt($, 'composer')
  await bash($)
  w.percent = 60
  await measure($, 60)
  await compact($, 'auto')
  w.percent = undefined
  await measure($, 0)
  await $.turn.complete({ text: 'done', reason: 'answer' } as any)
  expect(w.suggested).toEqual([`FYI, ${UNAVAILABLE}`])
})

for (const [via, read] of [
  ['/context-usage', ($: any) => cmd($)],
  ['the status tool', ($: any) => $.tool.call({ tool: 'mcp__context-usage__status' } as any)],
] as const) {
  test(`menu: a crossing first read by ${via} reaches the person in that call, and Claude at the next carrier with no second toast`, async ($, on) => {
    const { w } = world(on)
    await bash($)
    w.percent = 60
    await read($)
    expect(w.toasts).toEqual([TOAST('light', 'moderate')])
    expect(w.logs.filter(l => l.includes(' → '))).toEqual([MENU('light', 'moderate')])
    expect(own((await bash($)).context)).toEqual([crossing('moderate')])
    expect(w.toasts).toHaveLength(1)
  })
}

test('menu: a crossing read with the final answer of a turn operator mode holds is not toasted', OPERATOR, async ($, on) => {
  const { w } = world(on)
  await prompt($, 'composer')
  await bash($)
  w.percent = 60
  await measure($, 60)
  await $.turn.complete({ text: 'done', reason: 'answer' } as any)
  expect(w.toasts).toEqual([])
  expect(w.logs).toEqual([])
  expect(w.suggested).toEqual([offer(crossing('moderate'))])
})

test('menu: a first reading already past light gives the person no toast and no transcript line, and Claude its line', async ($, on) => {
  const { w } = world(on)
  expect((await walk($, w, [80])).flat()).toEqual([crossing('heavy')])
  expect(w.toasts).toEqual([])
  expect(w.logs).toEqual([])
  expect(await notice($, 'desktop')).toBeUndefined()
})

test('menu: a crossing in automatic mode gives the person one transcript line and one toast, never Claude', async ($, on) => {
  const { w } = world(on)
  const lines = (await walk($, w, [30, 47, 60])).flat()
  expect(w.logs).toEqual([MENU('light', 'moderate')])
  expect(w.toasts).toEqual([TOAST('light', 'moderate')])
  expect(w.toasts[0]).not.toContain('context-usage')
  expect(lines.join(' ')).not.toContain('/compact')
})

test('menu: after a crossing a terminal mount returns only what the hooks beneath drew', async ($, on) => {
  const { w } = world(on)
  await walk($, w, [30, 60])
  const ui = await $.ui.mount({ ...BAND, surface: 'terminal' })
  const texts = (await ui.findAll({ type: 'Text' })).map((t: { text: string }) => t.text)
  await ui.unmount()
  expect(texts).toEqual(['drawn beneath'])
})

test('menu: on vscode a crossing draws one notice row with one prefix, cleared at the next typed prompt', async ($, on) => {
  const { w } = world(on)
  await walk($, w, [30, 60])
  const row = await notice($, 'vscode')
  expect(row).toBe(MENU('light', 'moderate'))
  expect(prefixes(row)).toBe(1)
  await prompt($, 'composer')
  expect(await notice($, 'vscode')).toBeUndefined()
})

const desktopRow = async ($: any) => {
  const ui = await $.ui.mount({ ...BAND, surface: 'desktop' })
  const texts = (await ui.findAll({ type: 'Text' })).map((t: { text: string }) => t.text)
  const buttons = (await ui.findAll({ type: 'Button' })).map((b: { props: { label: string } }) => b.props.label)
  return { ui, texts, buttons }
}

test('menu: on desktop a crossing draws the zone and four buttons instead of the menu line, and Dismiss clears it', async ($, on) => {
  const { w } = world(on)
  await walk($, w, [30, 60])
  const { ui, texts, buttons } = await desktopRow($)
  expect(texts.join(' ')).toContain('moderate')
  expect(texts.join(' ')).toContain('was light')
  expect(texts.some((t: string) => t.includes('/compact'))).toBe(false)
  expect(buttons).toEqual(['Compact', 'Handoff', 'Details', 'Dismiss'])
  await ui.press({ key: 'dismiss' })
  await ui.unmount()
  expect((await desktopRow($)).buttons).toEqual([])
  expect(w.logs).toEqual([MENU('light', 'moderate')])
})

test('menu: on desktop the row clears at the next typed prompt, and the terminal still draws nothing', async ($, on) => {
  const { w } = world(on)
  await walk($, w, [30, 60])
  expect((await desktopRow($)).buttons).toHaveLength(4)
  await prompt($, 'composer')
  expect((await desktopRow($)).buttons).toEqual([])
})

test('menu: the toast option off keeps the transcript line and drops only the toast', TOAST_OFF, async ($, on) => {
  const { w } = world(on)
  expect((await walk($, w, [30, 60])).flat()).toEqual([crossing('moderate')])
  expect(w.logs).toEqual([MENU('light', 'moderate')])
  expect(w.toasts).toEqual([])
})

test('menu: a toast that fails drops neither Claude\'s line nor the transcript line', async ($, on) => {
  let tried = 0
  const { w } = world(on, {}, { HOME }, ['ui.toast'])
  on('ui.toast', () => {
    tried += 1
    throw new Error('toast unavailable')
  })
  expect((await walk($, w, [30, 60, 30, 60])).flat()).toEqual([crossing('moderate'), crossing('moderate')])
  expect(tried).toBe(2)
  expect(w.logs).toEqual([MENU('light', 'moderate'), MENU('light', 'moderate')])
})

test('menu: shown with zone lines off, not with the hooks switch off', MODEL_NOTICES_OFF, async ($, on) => {
  const { w } = world(on)
  await walk($, w, [30, 80])
  expect(w.logs).toEqual([MENU('light', 'heavy')])
  expect(w.toasts).toEqual([TOAST('light', 'heavy')])
})

test('menu: the hooks switch off shows nothing', HOOKS_OFF, async ($, on) => {
  const { w } = world(on)
  await walk($, w, [30, 80])
  expect(w.logs).toEqual([])
  expect(w.toasts).toEqual([])
  expect(await notice($, 'desktop')).toBeUndefined()
})

test('menu: a crossing in a compacted session names the compaction beside the zone in the toast', async ($, on) => {
  const { w } = world(on)
  await walk($, w, [30])
  w.files[`${CTX}/sess-1.compacted`] = { text: '{}', mtimeMs: 1 }
  await walk($, w, [10, 60])
  expect(w.toasts).toEqual([TOAST('light', 'moderate (compacted)')])
})

const bandRow = async ($: any, surface: 'terminal' | 'desktop' = 'terminal') => {
  const ui = await $.ui.mount({ ...BAND, surface })
  const found = await ui.find({ type: 'Text', text: BAND_ROW })
  const beneath = await ui.find({ type: 'Text', text: 'drawn beneath' })
  await ui.unmount()
  return { row: found?.text, beneath: beneath !== undefined }
}

const BAND_ON = { options: { context_usage_band: true } }

test('band: the plugin name, a dash before a reading, the zone then the figure after, kept above what is drawn beneath', BAND_ON, async ($, on) => {
  const { w } = world(on, { percent: undefined })
  for (const surface of ['terminal', 'desktop'] as const) expect(await bandRow($, surface)).toEqual({ row: 'context-usage: -', beneath: true })
  w.percent = 23
  await bash($)
  for (const surface of ['terminal', 'desktop'] as const) expect(await bandRow($, surface)).toEqual({ row: 'context-usage: light 23%', beneath: true })
  w.files[`${CTX}/sess-1.compacted`] = { text: '{}', mtimeMs: 1 }
  await bash($)
  expect((await bandRow($)).row).toBe('context-usage: light, compacted 23%')
})

test('band: off by default, so a terminal mount returns only what is drawn beneath', async ($, on) => {
  world(on)
  await bash($)
  const ui = await $.ui.mount({ ...BAND, surface: 'terminal' })
  const texts = (await ui.findAll({ type: 'Text' })).map((t: { text: string }) => t.text)
  await ui.unmount()
  expect(texts).toEqual(['drawn beneath'])
})

const cmd = ($: any, args = '') => $.command.run({ command: 'context-usage', args } as any)

test('command: band on, band off and a bare band toggle the row for the session', async ($, on) => {
  world(on)
  await bash($)
  expect((await bandRow($)).row).toBeUndefined()
  expect((await cmd($, 'band on')).text).toBe('band row on for this session')
  expect((await bandRow($)).row).toBe('context-usage: light 30%')
  expect((await cmd($, 'band on')).text).toBe('band row on for this session')
  expect((await cmd($, 'band off')).text).toBe('band row off for this session')
  expect((await bandRow($)).row).toBeUndefined()
  expect((await cmd($, 'band')).text).toBe('band row on for this session')
  expect((await cmd($, ' BAND ')).text).toBe('band row off for this session')
})

test('command: an unknown argument gets the usage line and changes nothing', async ($, on) => {
  world(on)
  for (const args of ['bnad', 'band show', 'band on now']) {
    expect((await cmd($, args)).text).toBe('usage: /context-usage [band [on|off]]')
  }
  expect((await bandRow($)).row).toBeUndefined()
})

test('command: no argument prints the status and details', async ($, on) => {
  const { w } = world(on, { percent: 60 })
  zonesFile(w, { approach_margin: 4 })
  const text = String((await cmd($)).text)
  expect(text.startsWith('moderate zone (2 of 3), ')).toBe(true)
  expect(text).not.toContain('context-usage: ')
  for (const part of [
    '60% of a 200000-token window used (120000 tokens)',
    `Bands (the worse decides): light up to ${ZONE_DEFAULTS.light_max_used_percentage}% and ${shippedBands(SMALL_ROW.window).light_max_tokens} tokens, moderate up to ${ZONE_DEFAULTS.moderate_max_used_percentage}% and ${shippedBands(SMALL_ROW.window).moderate_max_tokens} tokens`,
    'approach margin 4 points',
    'band row off',
    'zone-change toast on',
    '/srv/u/.claude/context-usage/zones.json (present)',
  ]) {
    expect(text).toContain(part)
  }
  for (const part of ['session-flow', 'https://']) expect(text).not.toContain(part)
  expect(w.logs).toEqual([
    'context-usage: next step: route it with /session-flow:workflow (if installed), or see https://code.claude.com/docs/en/context-window#when-your-context-fills-up · more: https://github.com/melodic-software/claude-code-plugins/blob/main/plugins/context-usage/README.md',
  ])
})

test('command: the status says when zones.json is absent and the zone is unknown', async ($, on) => {
  world(on, { percent: undefined })
  const text = String((await cmd($)).text)
  expect(text.startsWith('zone unknown, ')).toBe(true)
  expect(text).toContain('/srv/u/.claude/context-usage/zones.json (absent)')
})

for (const other of ['band', 'rate-limits']) {
  test(`command: /${other} passes to the hooks beneath`, async ($, on) => {
    world(on)
    const seen: string[] = []
    on('command.run', ($: unknown, e: { command: string }) => (seen.push(e.command), { text: 'beneath' }))
    expect((await $.command.run({ command: other, args: 'on' } as any)).text).toBe('beneath')
    expect(seen).toEqual([other])
  })
}

const BAND_ENABLED = { options: { context_usage_band: true } }

test('status tool: a refused registration is logged once, and lines, band and writes carry on', BAND_ENABLED, async ($, on) => {
  const debug: string[] = []
  const { w } = world(on, {}, { HOME }, ['tool.register', 'ui.log', 'tool.list'])
  on('tool.register', () => {
    throw new Error('refused: policy allows only listed MCP servers')
  })
  on('tool.list', () => ({ value: [] }))
  on('ui.log', ($: unknown, e: { text: string; to?: string }) => {
    ;(e.to === 'debug' ? debug : w.logs).push(e.text)
    return { value: undefined }
  })
  await $.session.start({ surface: 'terminal', isInteractive: true, cwd: '/work' })
  await $.session.end({ reason: 'clear', sessionId: 'sess-1', resume: { id: 'sess-1' } } as any)
  await prompt($, 'composer')
  expect(debug.filter(l => l.includes('status tool'))).toHaveLength(1)
  expect(debug.filter(l => l.includes('status tool'))[0]).toMatch(/^context-usage: the status tool could not register: /)
  expect((await walk($, w, [30, 80])).flat()).toEqual([crossing('heavy')])
  expect(w.writes.length).toBeGreaterThan(0)
  expect(w.runs).toEqual([])
  expect((await bandRow($)).row).toBe('context-usage: heavy 80%')
})

test('session.start registers the status tool and one command named after the plugin', async ($, on) => {
  const registered: string[] = []
  const hints: (string | undefined)[] = []
  world(on, {}, { HOME }, ['tool.register', 'command.register'])
  on('tool.register', ($: unknown, e: { name: string }) => (registered.push(e.name), { value: { tool: e.name } }))
  on('command.register', ($: unknown, e: { name: string; argumentHint?: string }) => (registered.push(`/${e.name}`), hints.push(e.argumentHint), { value: { command: e.name } }))
  await $.session.start({ surface: 'terminal', isInteractive: true, cwd: '/work' })
  expect(registered.sort()).toEqual(['/context-usage', 'status'])
  expect(hints).toEqual(['[band [on|off]]'])
})

test('/clear: the first prompt after it registers the status tool again when it is gone', async ($, on) => {
  const registered: string[] = []
  let listed: string[] = ['mcp__context-usage__status']
  world(on, {}, { HOME }, ['tool.register', 'command.register', 'tool.list'])
  on('tool.list', () => ({ value: listed.map(name => ({ name, description: "", mcp: undefined }) as any) }))
  on('tool.register', ($: unknown, e: { name: string }) => (registered.push(e.name), { value: { tool: e.name } }))
  on('command.register', ($: unknown, e: { name: string }) => (registered.push(`/${e.name}`), { value: { command: e.name } }))
  await prompt($, 'composer')
  await $.session.end({ reason: 'clear', sessionId: 'sess-1', resume: { id: 'sess-1' } } as any)
  await prompt($, 'composer')
  expect(registered).toEqual([])
  await $.session.end({ reason: 'clear', sessionId: 'sess-1', resume: { id: 'sess-1' } } as any)
  listed = []
  await prompt($, 'composer')
  expect(registered.sort()).toEqual(['/context-usage', 'status'])
})

test('pull tool: the latest figures and zone, with no line attached, whatever the switches', HOOKS_OFF, async ($, on) => {
  world(on, { percent: 60, output: 900 })
  const answer = await $.tool.call({ tool: 'mcp__context-usage__status' } as any)
  expect(answer.context).toBeUndefined()
  expect(JSON.parse(String(answer.result))).toEqual({
    source: 'the last API response',
    zone: 'moderate',
    evidence_degraded: false,
    used_percentage: 60,
    total_input_tokens: 120_000,
    total_output_tokens: 900,
    context_window_size: 200_000,
    auto_compact_window: 200_000,
    auto_compact_threshold: null,
    auto_compact_source: null,
    basis_source: 'auto_compact',
    schema_version: 2,
    valid_until: isoAt(T0 + ZONE_DEFAULTS.staleness_seconds * 1000),
    bands: shippedBands(SMALL_ROW.window),
    approach_margin: ZONE_DEFAULTS.approach_margin,
  })
})

test('pull tool: unknown before the first response, and still unknown, now degraded, after a compaction', async ($, on) => {
  const { w } = world(on, { percent: undefined })
  expect(JSON.parse(String((await $.tool.call({ tool: 'mcp__context-usage__status' } as any)).result)).zone).toBe('unknown')
  await compact($, 'manual')
  const after = JSON.parse(String((await $.tool.call({ tool: 'mcp__context-usage__status' } as any)).result))
  expect([after.zone, after.evidence_degraded]).toEqual(['unknown', true])
  void w
})


const SINK = '/opt/sink.sh'
const envelopes = (w: World, sink = SINK) => w.runs.filter(r => r.argv[0] === sink && r.argv.length === 1).map(r => JSON.parse(String(r.stdin)))
const checkEnvelope = (e: Record<string, unknown>) => {
  expect(e.schema_version).toBe('1.1')
  expect(String(e.timestamp)).toMatch(/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$/)
  expect(typeof e.hook).toBe('string')
  expect(typeof e.hook_event).toBe('string')
  expect(typeof e.status).toBe('string')
  expect(Number.isInteger(e.duration_ms) && (e.duration_ms as number) >= 0).toBe(true)
  expect(typeof e.data === 'object' && e.data !== null && !Array.isArray(e.data)).toBe(true)
  for (const key of ['session_id', 'prompt_id', 'tool_use_id', 'agent_id']) {
    if (key in e) expect(String(e[key])).toMatch(/^[A-Za-z0-9._-]+$/)
  }
}

test('telemetry: one zone-crossing-inject envelope per fire that sends lines, none on other calls', async ($, on) => {
  const { w } = world(on, {}, { HOME, HOOK_TELEMETRY_SINK: SINK })
  await walk($, w, [30, 31, 60, 62, 55])
  await $.tool.call({ tool: 'Bash', command: 'true', tool_use_id: 'toolu_1' } as any)
  w.percent = 80
  await $.tool.call({ tool: 'Bash', command: 'true', tool_use_id: 'toolu_2' } as any)
  const sent = envelopes(w)
  for (const e of sent) checkEnvelope(e)
  expect(sent.map(e => [e.hook, e.hook_event, e.status, e.session_id, e.data])).toEqual([
    ['zone-crossing-inject', 'tool.call', 'ok', 'sess-1', { zone: 'moderate', previous: 'light', armed: 'light', injected: true }],
    ['zone-crossing-inject', 'tool.call', 'ok', 'sess-1', { zone: 'heavy', previous: 'moderate', armed: 'moderate', injected: true }],
  ])
  expect(sent[1].tool_use_id).toBe('toolu_2')
})

test('telemetry: zone-crossing-inject duration_ms leaves out the wrapped tool run', async ($, on) => {
  const { w } = world(on, {}, { HOME, HOOK_TELEMETRY_SINK: SINK })
  await bash($)
  w.percent = 60
  w.toolMs = 90_000
  await bash($)
  const sent = envelopes(w)
  expect(sent.map(e => e.hook)).toEqual(['zone-crossing-inject'])
  expect(sent[0].duration_ms).toBeLessThan(90_000)
})

test('telemetry: a line sent at a prompt is recorded with that event', async ($, on) => {
  const { w } = world(on, {}, { HOME, HOOK_TELEMETRY_SINK: SINK })
  await prompt($)
  w.percent = 60
  await prompt($)
  expect(envelopes(w).map(e => [e.hook_event, e.data.zone])).toEqual([['prompt.submit', 'moderate']])
})

test('telemetry: a relative sink path resolves against the session project root', async ($, on) => {
  const { w } = world(on, {}, { HOME, HOOK_TELEMETRY_SINK: '.claude/hooks/sink.sh' })
  await walk($, w, [30, 60])
  expect(envelopes(w, '/repo/.claude/hooks/sink.sh')).toHaveLength(1)
})

test('telemetry: @session-telemetry sends nothing, even with a leftover launcher in its data directory', async ($, on) => {
  const { w } = world(on, {}, { HOME, HOOK_TELEMETRY_SINK: '@session-telemetry' })
  w.files[`${HOME}/.claude/plugins/data/session-telemetry-mkt/hook-telemetry-sink.sh`] = { text: '#!/usr/bin/env bash\n', mtimeMs: 0 }
  await walk($, w, [30, 60])
  expect(w.runs).toEqual([])
})

test('telemetry: an unknown @ value is reserved and sends nothing', async ($, on) => {
  const { w } = world(on, {}, { HOME, HOOK_TELEMETRY_SINK: '@other' })
  await walk($, w, [30, 60])
  expect(w.runs).toEqual([])
})

test('telemetry: an operator-mode suggestion offered is recorded once', OPERATOR, async ($, on) => {
  const { w } = world(on, {}, { HOME, HOOK_TELEMETRY_SINK: SINK })
  await prompt($, 'composer')
  w.percent = 60
  await bash($)
  expect(envelopes(w)).toEqual([])
  await $.turn.complete({ text: 'done', reason: 'answer' } as any)
  const sent = envelopes(w)
  for (const e of sent) checkEnvelope(e)
  expect(sent.map(e => [e.hook_event, e.data])).toEqual([['turn.complete', { zone: 'moderate', previous: 'light', armed: 'light', injected: false, suggested: true }]])
})

test('telemetry: no sink set, nothing dispatched', async ($, on) => {
  const { w } = world(on, { percent: 80 })
  await prompt($, 'composer')
  await walk($, w, [30, 60])
  expect(w.runs).toEqual([])
})


const TARGET = `${CTX}/sess-1.json`
const bodies = (w: World) => w.writes.map(r => JSON.parse(r.text))

test('snapshot: writes the snapshot body atomically via temp file + rename with zero child processes', async ($, on) => {
  const { w } = world(on)
  await bash($)
  expect(w.runs).toEqual([])
  expect(w.writes).toHaveLength(1)
  expect(w.writes[0]?.target).toBe(TARGET)
  expect(w.writes[0]?.from).toMatch(/\/\.sess-1\.json\.tmp\.m\d+-[0-9a-f]{8}$/)
  expect(w.writes[0]?.text.endsWith('\n')).toBe(true)
  expect(w.files[`${CTX}/.sess-1.json.lock`]).toBeUndefined()
  expect(w.files[TARGET]?.text).toBe(
    `${JSON.stringify({
      schema_version: 2,
      captured_at: '2026-10-03T18:00:00Z',
      valid_until: isoAt(T0 + ZONE_DEFAULTS.staleness_seconds * 1000),
      session_id: 'sess-1',
      cli_version: '2.1.346',
      context_window: {
        total_input_tokens: 60_000,
        total_output_tokens: 0,
        context_window_size: 200_000,
        auto_compact_window: 200_000,
        basis_source: 'auto_compact',
        used_percentage: 30,
        remaining_percentage: 70,
        current_usage: { input_tokens: 5, output_tokens: 0, cache_creation_input_tokens: 0, cache_read_input_tokens: 0 },
      },
      zone: 'light',
      evidence_degraded: false,
      bands: shippedBands(SMALL_ROW.window),
    })}\n`,
  )
})

kitTest('snapshot: publishes the zone and the bands in force from zones.json, and a compaction as degraded beside the zone', async ($, on) => {
  const { w } = world(on, { percent: 65 })
  zonesFile(w, { light_max_used_percentage: 40, moderate_max_used_percentage: 60 })
  await bash($)
  const first = bodies(w).at(-1)
  expect([first.zone, first.evidence_degraded, first.bands.light_max_used_percentage, first.bands.moderate_max_used_percentage]).toEqual(['heavy', false, 40, 60])
  w.percent = 20
  await compact($, 'manual')
  await bash($)
  const after = bodies(w).at(-1)
  expect([after.zone, after.evidence_degraded]).toEqual(['light', true])
})

kitTest('snapshot: a compaction whose reading has no figures still publishes degraded over the kept figures and their zone', async ($, on) => {
  const { w } = world(on, { percent: 30 })
  await bash($)
  expect([bodies(w).at(-1).zone, bodies(w).at(-1).evidence_degraded]).toEqual(['light', false])
  w.percent = undefined
  await compact($, 'manual')
  await bash($)
  const kept = bodies(w).at(-1)
  expect([kept.context_window.used_percentage, kept.zone, kept.evidence_degraded]).toEqual([30, 'light', true])
})

test('snapshot: before the first response the body carries the nulls the status line does', async ($, on) => {
  const { w } = world(on, { percent: undefined })
  await bash($)
  expect(bodies(w)[0].context_window).toEqual({ context_window_size: 200_000, auto_compact_window: 200_000, basis_source: 'auto_compact', used_percentage: null, remaining_percentage: null, current_usage: null })
})

test('floor: an unchanged body is not rewritten within 60 s, then is, floor-bound; a changed one writes at once', async ($, on) => {
  const { w, clock } = world(on)
  await bash($)
  await clock.advance(59_000)
  await bash($)
  expect(w.writes).toHaveLength(1)
  await clock.advance(1_000)
  await bash($)
  expect(w.writes).toHaveLength(2)
  w.percent = 31
  await bash($)
  expect(w.writes).toHaveLength(3)
  expect(w.runs).toEqual([])
})

test('budget: zero child processes on snapshot writes and on calls that write nothing', async ($, on) => {
  const { w } = world(on, { percent: 80 })
  await prompt($, 'composer')
  expect(w.writes).toHaveLength(0)
  expect(w.runs).toEqual([])
  await bash($)
  expect(w.writes).toHaveLength(1)
  for (let i = 0; i < 20; i += 1) await bash($)
  for (let i = 0; i < 7; i += 1) await write($)
  expect(w.writes).toHaveLength(1)
  w.percent = 85
  await bash($)
  expect(w.writes).toHaveLength(2)
  expect(w.runs).toEqual([])
})

test('budget: one active 60-second session (10 responses, 20 tool calls, plus idle floor) starts zero child processes', async ($, on) => {
  const { w, clock } = world(on, { percent: 20 })
  await $.turn.start({ text: 'work', turnId: 'turn-1' })
  for (let i = 0; i < 10; i += 1) {
    w.percent = 20 + i
    await bash($)
    await clock.advance(3_000)
    await bash($)
    await clock.advance(3_000)
  }
  await clock.advance(60_000)
  await $.turn.complete({ text: 'done', reason: 'answer' } as any)
  expect(w.writes).toHaveLength(11)
  expect(w.runs).toEqual([])
})

test('snapshot: a subagent tool call and session.measure write too', async ($, on) => {
  const { w } = world(on)
  await bash($, 'agent-1')
  expect(w.writes).toHaveLength(1)
  w.percent = 40
  await $.session.measure({ context: { window: 200_000, percent: 40, tokens: 80_000 }, rateLimits: [], changed: ['context'] } as any)
  expect(bodies(w).map(b => b.context_window.used_percentage)).toEqual([30, 40])
})

test('snapshot: session.end writes what the floor held back', async ($, on) => {
  const { w, clock } = world(on)
  await bash($)
  await clock.advance(61_000)
  await $.session.end({ reason: 'other', sessionId: 'sess-1', resume: { id: 'sess-1' } } as any)
  expect(w.writes).toHaveLength(2)
})

test('snapshot: a failed rename retries up to 3 times and succeeds once the lock clears', async ($, on) => {
  const { w, clock } = world(on, { renameOutcomes: ['fail', 'fail', 'ok'] })
  const pending = bash($)
  await Promise.resolve()
  await clock.advance(100)
  await Promise.resolve()
  await clock.advance(100)
  await pending
  expect(w.writes).toHaveLength(1)
  expect(Object.keys(w.files).filter(f => f.includes('.tmp.'))).toEqual([])
  expect(w.files[`${CTX}/.sess-1.json.lock`]).toBeUndefined()
})

test('snapshot: a write that failed rename after 3 tries cleans up temp, logs once, and retries at the next carrier', async ($, on) => {
  const debug: string[] = []
  const { w, clock } = world(on, { renameOutcomes: ['fail', 'fail', 'fail', 'ok'] }, { HOME }, ['ui.log'])
  on('ui.log', ($: unknown, e: { text: string; to?: string }) => {
    if (e.to === 'debug') debug.push(e.text)
    return { value: undefined }
  })
  const first = bash($)
  await Promise.resolve()
  await clock.advance(100)
  await Promise.resolve()
  await clock.advance(100)
  await first
  expect(w.writes).toHaveLength(0)
  expect(Object.keys(w.files).filter(f => f.includes('.tmp.'))).toEqual([])
  expect(w.files[`${CTX}/.sess-1.json.lock`]).toBeUndefined()
  expect(debug.filter(l => l.includes('snapshot'))).toEqual([expect.stringMatching(/^context-usage: snapshot write failed: rename failed after 3 tries: /)])
  await clock.advance(1_000)
  await $.session.end({ reason: 'other', sessionId: 'sess-1', resume: { id: 'sess-1' } } as any)
  expect(w.writes).toHaveLength(1)
})

test('snapshot: a write that threw is retried at the next carrier with the same body, session.end included', async ($, on) => {
  const { w, clock } = world(on, { writeFail: true })
  await bash($)
  expect(w.writes).toHaveLength(0)
  w.writeFail = false
  await clock.advance(1_000)
  await $.session.end({ reason: 'other', sessionId: 'sess-1', resume: { id: 'sess-1' } } as any)
  expect(w.writes).toHaveLength(1)
})

test('snapshot: a write skipped by regression guard dedupes like a written one and logs no error', async ($, on) => {
  const debug: string[] = []
  const { w, clock } = world(on, {}, { HOME }, ['ui.log'])
  on('ui.log', ($: unknown, e: { text: string; to?: string }) => {
    if (e.to === 'debug') debug.push(e.text)
    return { value: undefined }
  })
  w.files[TARGET] = { text: JSON.stringify({ captured_at: isoAt(T0 + 120_000), session_id: 'sess-1' }), mtimeMs: T0 }
  await bash($)
  expect(w.writes).toHaveLength(0)
  expect(debug.filter(l => l.includes('snapshot'))).toEqual([])
  await clock.advance(1_000)
  await bash($)
  expect(w.writes).toHaveLength(0)
})

test('snapshot: steals a stale lock (>60 s) and leaves a contended live lock owned by another writer intact', async ($, on) => {
  const { w, clock } = world(on)
  const lockPath = `${CTX}/.sess-1.json.lock`
  w.files[lockPath] = { text: '', mtimeMs: T0 - 61_000 }
  await bash($)
  expect(w.writes).toHaveLength(1)
  expect(w.files[lockPath]).toBeUndefined()

  w.files[lockPath] = { text: 'other', mtimeMs: T0 }
  w.percent = 45
  const pending = bash($)
  await Promise.resolve()
  await clock.advance(100)
  await Promise.resolve()
  await clock.advance(100)
  await pending
  expect(w.writes).toHaveLength(2)
  expect(w.files[lockPath]?.text).toBe('other')
})

test('snapshot: hourly prune removes stale temps (>60 s) and aged siblings (>14 d), skips symlinks, and throttles via .prune-stamp', async ($, on) => {
  const { w, clock } = world(on)
  const aged = T0 - 15 * 86_400_000
  w.files[`${CTX}/.sess-1.json.tmp.old`] = { text: 'x', mtimeMs: T0 - 61_000 }
  w.files[`${CTX}/.other.json.tmp.old`] = { text: 'x', mtimeMs: T0 - 61_000 }
  w.files[`${CTX}/.other.json.tmp.fresh`] = { text: 'x', mtimeMs: T0 - 5_000 }
  w.files[`${CTX}/stale.json`] = { text: '{}', mtimeMs: aged }
  w.files[`${CTX}/.stale.json.last`] = { text: '1', mtimeMs: aged }
  w.files[`${CTX}/.stale.json.lock`] = { text: '', mtimeMs: aged }
  w.files[`${CTX}/fresh.json`] = { text: '{}', mtimeMs: T0 - 86_400_000 }
  w.files[`${CTX}/link.json`] = { text: '{}', mtimeMs: aged, isLink: true }
  await bash($)
  expect(w.files[`${CTX}/.sess-1.json.tmp.old`]).toBeUndefined()
  expect(w.files[`${CTX}/.other.json.tmp.old`]).toBeUndefined()
  expect(w.files[`${CTX}/.other.json.tmp.fresh`]).toBeDefined()
  expect(w.files[`${CTX}/stale.json`]).toBeUndefined()
  expect(w.files[`${CTX}/.stale.json.last`]).toBeUndefined()
  expect(w.files[`${CTX}/.stale.json.lock`]).toBeUndefined()
  expect(w.files[`${CTX}/fresh.json`]).toBeDefined()
  expect(w.files[`${CTX}/link.json`]).toBeDefined()
  expect(w.files[`${CTX}/.prune-stamp`]?.text).toBe(`${Math.floor(T0 / 1000)}\n`)

  w.files[`${CTX}/aged-later.json`] = { text: '{}', mtimeMs: aged }
  w.percent = 35
  await clock.advance(1800_000)
  await bash($)
  expect(w.files[`${CTX}/aged-later.json`]).toBeDefined()

  await clock.advance(1801_000)
  w.percent = 36
  await bash($)
  expect(w.files[`${CTX}/aged-later.json`]).toBeUndefined()
})

const end = ($: any, reason: string, sessionId = 'sess-1') => $.session.end({ reason, sessionId, resume: { id: sessionId } } as any)

test('snapshot: session.end with no usage left writes the last populated body, not a blank one', async ($, on) => {
  const { w, clock } = world(on)
  await bash($)
  await clock.advance(61_000)
  w.percent = undefined
  await end($, 'other')
  expect(w.writes).toHaveLength(2)
  expect(bodies(w).map(b => b.context_window.used_percentage)).toEqual([30, 30])
})

test('snapshot: a reading that comes back empty never replaces a populated body', async ($, on) => {
  const { w, clock } = world(on)
  await bash($)
  w.percent = undefined
  await bash($)
  await clock.advance(61_000)
  await bash($)
  expect(bodies(w).map(b => b.context_window.used_percentage)).toEqual([30, 30])
})

test('snapshot: a session that never read its usage writes nothing at session.end', async ($, on) => {
  const { w } = world(on)
  await end($, 'other')
  expect(w.writes).toEqual([])
})

for (const reason of ['clear', 'resume', 'logout', 'prompt_input_exit', 'bypass_permissions_disabled', 'other']) {
  test(`snapshot: after session.end (${reason}) an empty reading for the same session leaves the populated file`, async ($, on) => {
    const { w } = world(on)
    await bash($)
    await end($, reason)
    w.percent = undefined
    await bash($)
    expect(bodies(w).map(b => b.context_window.used_percentage)).toEqual([30])
  })
}

test('snapshot: a fresh module whose first reading is empty writes nothing over a populated file', async ($, on) => {
  const { w } = world(on, { percent: undefined, turns: 3 })
  w.files[TARGET] = { text: JSON.stringify({ session_id: 'sess-1', zone: 'light', valid_until: isoAt(T0 + 1000), context_window: { used_percentage: 42 } }), mtimeMs: T0 }
  await $.session.start({ surface: 'terminal', isInteractive: true, cwd: '/work' })
  await bash($)
  expect(w.writes).toEqual([])
})

test('snapshot: an expired populated file is overwritten by an empty reading', async ($, on) => {
  const { w } = world(on, { percent: undefined, turns: 3 })
  w.files[TARGET] = { text: JSON.stringify({ session_id: 'sess-1', zone: 'light', valid_until: isoAt(T0), context_window: { used_percentage: 42 } }), mtimeMs: T0 }
  await $.session.start({ surface: 'terminal', isInteractive: true, cwd: '/work' })
  await bash($)
  expect(bodies(w).map(b => b.context_window.used_percentage)).toEqual([null])
})

test('snapshot: schema_version 2, and valid_until is captured_at plus the staleness seconds', async ($, on) => {
  const { w, clock } = world(on)
  await clock.advance(12_345)
  await bash($)
  const body = bodies(w)[0]
  expect(body.schema_version).toBe(2)
  expect((Date.parse(body.valid_until) - Date.parse(body.captured_at)) / 1000).toBe(ZONE_DEFAULTS.staleness_seconds)
})

test('snapshot: zones.json staleness_seconds sets valid_until without a malformed-settings toast', async ($, on) => {
  const { w } = world(on)
  const staleness = ZONE_DEFAULTS.staleness_seconds + 60
  zonesFile(w, { staleness_seconds: staleness })
  await bash($)
  const body = bodies(w)[0]
  expect((Date.parse(body.valid_until) - Date.parse(body.captured_at)) / 1000).toBe(staleness)
  expect(w.toasts).toEqual([])
})

for (const staleness of [59, ZONE_DEFAULTS.staleness_max_seconds + 1, 1e13]) {
  test(`snapshot: zones.json staleness_seconds ${staleness} is out of range and keeps the default`, async ($, on) => {
    const { w } = world(on)
    zonesFile(w, { staleness_seconds: staleness })
    await bash($)
    const body = bodies(w)[0]
    expect((Date.parse(body.valid_until) - Date.parse(body.captured_at)) / 1000).toBe(ZONE_DEFAULTS.staleness_seconds)
  })
}

test('snapshot: with no file on disk an empty reading writes its null-figure body', async ($, on) => {
  const { w } = world(on, { percent: undefined })
  await bash($)
  expect(bodies(w).map(b => [b.session_id, b.context_window.used_percentage])).toEqual([['sess-1', null]])
})

test('snapshot: after /clear the new session writes its own populated body at its first carrier', async ($, on) => {
  const { w } = world(on)
  await bash($)
  await end($, 'clear')
  w.sid = 'sess-2'
  w.percent = 5
  await bash($)
  expect(w.writes.map(r => r.target)).toEqual([TARGET, `${CTX}/sess-2.json`])
  expect(bodies(w).map(b => [b.session_id, b.context_window.used_percentage])).toEqual([
    ['sess-1', 30],
    ['sess-2', 5],
  ])
})

test('timer: rewrites every 60 s inside a turn, never outside one', async ($, on) => {
  const { w, clock } = world(on)
  await bash($)
  await clock.advance(600_000)
  expect(w.writes).toHaveLength(1)
  await $.turn.start({ text: 'go', turnId: 'turn-1' })
  await clock.advance(60_000)
  expect(w.writes).toHaveLength(2)
  await clock.advance(60_000)
  expect(w.writes).toHaveLength(3)
  await $.turn.complete({ text: 'done', reason: 'answer' } as any)
  await clock.advance(600_000)
  expect(w.writes).toHaveLength(3)
})

test('timer: an unchanged reading over a long call is written every 60 s, never sooner, with no gap past 60 s plus the timer interval', async ($, on) => {
  const { w, clock } = world(on)
  await $.turn.start({ text: 'go', turnId: 'turn-1' })
  await clock.advance(10_000)
  await bash($)
  const stamps: number[] = [10]
  let seen = w.writes.length
  for (let t = 10; t < 610; t += 5) {
    await clock.advance(5_000)
    if (w.writes.length > seen) {
      seen = w.writes.length
      stamps.push(t + 5)
    }
  }
  const gaps = stamps.slice(1).map((s, i) => s - (stamps[i] as number))
  expect(gaps.length).toBeGreaterThanOrEqual(8)
  expect(Math.min(...gaps)).toBeGreaterThanOrEqual(60)
  expect(Math.max(...gaps)).toBeLessThanOrEqual(60 + 15)
})

const NOTICES_AND_HOOKS_OFF = { options: { model_notices: false, context_usage_hooks_enabled: false } }

test('switch: writes continue with the zone lines and the hooks switch off', NOTICES_AND_HOOKS_OFF, async ($, on) => {
  const { w } = world(on)
  await bash($)
  w.percent = 60
  await bash($)
  expect(w.writes).toHaveLength(2)
})

for (const sid of ['a.b', '../x', 'a b', '']) {
  test(`snapshot: a session id outside [A-Za-z0-9_-] (${JSON.stringify(sid)}) is never written`, async ($, on) => {
    const { w } = world(on, { sid })
    await bash($)
    expect(w.writes).toEqual([])
  })
}

test('snapshot: falls back to USERPROFILE when HOME is unset, and writes nothing with neither', async ($, on) => {
  const { w } = world(on, {}, { USERPROFILE: '/profiles/u' })
  await bash($)
  expect(w.writes[0]?.target).toBe('/profiles/u/.claude/context-usage/context/sess-1.json')
})

test('snapshot: no home directory, no write, and the lines still arrive', async ($, on) => {
  const { w } = world(on, {}, {})
  expect((await walk($, w, [30, 60])).flat()).toEqual([crossing('moderate')])
  expect(w.writes).toEqual([])
})

test('fallback: where $.fs.write fails, nothing is written, it is logged once, and the line and result stand', async ($, on) => {
  const debug: string[] = []
  const { w } = world(on, { writeFail: true }, { HOME }, ['ui.log'])
  on('ui.log', ($: unknown, e: { text: string; to?: string }) => {
    ;(e.to === 'debug' ? debug : w.logs).push(e.text)
    return { value: undefined }
  })
  await bash($)
  w.percent = 60
  const called = await bash($)
  expect(called.text).toBe('ok')
  expect(own(called.context)).toEqual([crossing('moderate')])
  expect(debug.filter(l => l.includes('snapshot'))).toHaveLength(1)
  expect(debug.find(l => l.includes('snapshot'))).toMatch(/^context-usage: snapshot write did not run: /)
})

test('snapshot: a failed write is logged once across repeated failures; a skip by rule is not', async ($, on) => {
  const debug: string[] = []
  const { w, clock } = world(on, { renameOutcomes: ['fail', 'fail', 'fail', 'fail', 'fail', 'fail'] }, { HOME }, ['ui.log'])
  on('ui.log', ($: unknown, e: { text: string; to?: string }) => {
    if (e.to === 'debug') debug.push(e.text)
    return { value: undefined }
  })
  w.files[TARGET] = { text: JSON.stringify({ captured_at: isoAt(T0 + 120_000), session_id: 'sess-1' }), mtimeMs: T0 }
  await bash($)
  expect(debug.filter(l => l.includes('snapshot'))).toEqual([])
  delete w.files[TARGET]
  for (const p of [31, 32]) {
    w.percent = p
    const pending = bash($)
    await Promise.resolve()
    await clock.advance(100)
    await Promise.resolve()
    await clock.advance(100)
    await pending
  }
  expect(debug.filter(l => l.includes('snapshot'))).toEqual([expect.stringMatching(/^context-usage: snapshot write failed: rename failed after 3 tries: /)])
})

test('fail open: a throw after the tool ran leaves its result and the context beneath, and the tool runs once', async ($, on) => {
  let runs = 0
  world(on, {}, { HOME }, ['session.usage', 'tool.call'])
  on('session.usage', () => {
    throw new Error('usage unavailable')
  })
  on('tool.call', () => {
    runs += 1
    return { result: { stdout: 'ran once' }, text: 'ran once', context: ['below'] }
  })
  const called = await bash($)
  expect(runs).toBe(1)
  expect(called.text).toBe('ran once')
  expect(called.context).toEqual(['below'])
})

test('fail open: a prompt passes through with its context when the hook throws', async ($, on) => {
  world(on, {}, { HOME }, ['session.usage'])
  on('session.usage', () => {
    throw new Error('usage unavailable')
  })
  expect((await prompt($, 'sdk', { context: ['theirs'] })).context).toEqual(['theirs'])
})
