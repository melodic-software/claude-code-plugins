import type { EngineInterface, PromptOrigin, Register, Timer } from 'claude-code'
import { desktopNotice, type DesktopCrossing } from './desktop-notice.js'
import { parseZone, snapshotPath } from './context-zone-reader.js'
import { writeSnapshotFile } from './snapshot-writer.js'
import { alias, basisFrom, effectiveEdges, isObject, RANK, readBands, tokenShape, usedPercent, zoneOfWindow, ZONES, type Bands, type BasisSource, type TokenShape, type Zone } from './zone.js'
import { ZONE_DEFAULTS } from './zone-defaults.js'

const CONTRACT_DIR = 'context-usage'
const PREFIX = 'context-usage: '
const SESSION_ID = /^[A-Za-z0-9_-]+$/
const PERSON_ORIGINS = ['composer', 'bridge']
const REOFFER_MS = 5_000
const FLOOR_MS = 60_000
const WRITE_TIMER_MS = 15_000
const SCHEMA_VERSION = 2
const DATA_ITEMS = ['zone', 'percent', 'tokens', 'window']
const ACTIONS = ['none', 'save-state', 'handoff'] as const

type Action = (typeof ACTIONS)[number]
type Rule = { action: Action; text?: string }
type Threshold = Rule & { at: number }
type Settings = { bands: Bands; notices: string[]; margin: number; staleness: number; actions: Partial<Record<Zone, Rule>>; thresholds: Threshold[] }
type Config = {
  enabled: boolean
  lines: boolean
  operator: boolean
  data: Set<string>
  band: boolean
  toast: boolean
}
type Snapshot = {
  schema_version: number
  captured_at: string
  valid_until: string
  session_id: string
  cli_version?: string
  context_window: {
    total_input_tokens?: number
    total_output_tokens?: number
    context_window_size: number
    auto_compact_window?: number
    auto_compact_threshold?: number
    auto_compact_source?: string
    basis_source: BasisSource
    used_percentage: number | null
    remaining_percentage: number | null
    current_usage: { input_tokens: number; output_tokens: number; cache_creation_input_tokens: number; cache_read_input_tokens: number } | null
  }
  zone?: Zone | 'unknown'
  evidence_degraded?: boolean
  bands?: {
    light_max_used_percentage: number
    moderate_max_used_percentage: number
    light_max_tokens: number | null
    moderate_max_tokens: number | null
  }
}
type Reading = { zone: Zone | undefined; degraded: boolean; percent?: number; tokens?: number; window: number; basis: number; basisSource: BasisSource; token?: TokenShape }
type Crossing = { kind: 'crossing'; from: string; zone: Zone; degraded: boolean; handedOff?: boolean; shown?: boolean; armedBefore: number }
type Event =
  | Crossing
  | { kind: 'restate'; zone: Zone; degraded: boolean; unavailable?: undefined }
  | { kind: 'restate'; zone: undefined; degraded: true; unavailable: true }
  | { kind: 'approach'; zone: Zone; toward: string }
  | { kind: 'threshold'; zone: Zone; degraded: boolean; rule: Threshold; actionOnly?: boolean }
type Session = {
  armed: number
  last: Zone | undefined
  fired: Set<number>
  approached: Set<string>
  compacted: boolean
  pending: Event[]
  restate: boolean
  awaiting: boolean
  reading: Reading | undefined
  written: { sig: string; at: number } | undefined
  body: Snapshot | undefined
  offered: Event[]
}
type Notice = { text: string; kind: 'crossing' | 'operator'; crossing?: DesktopCrossing }
type State = {
  origin: PromptOrigin | undefined
  forceAutomatic: boolean
  notice: Notice | undefined
  bandShown: boolean
  band: string | undefined
  reading: Reading | undefined
  recheckTool: boolean
  reofferTimer: Timer | undefined
  writeTimer: Timer | undefined
  writing: Promise<void>
  loggedOnce: Set<string>
  sessions: Map<string, Session>
  carry: boolean
  settings: Settings
  zonesText: string | null
  zonesKey: string | undefined
  zonesPath: string | undefined
  zonesToast: boolean
  zonesToasted: Set<string>
}

const badOption = (name: string, kind: string, fallback: string) => `context-usage: option ${name} ${kind}; it reads as the default, ${fallback}`
const quote = (s: string) => JSON.stringify(s.length > 40 ? `${s.slice(0, 40)}...` : s)

export const parseConfig = (options: Record<string, unknown>): Config & { bad: string[] } => {
  const bad: string[] = []
  let items = String(options.zone_line_data ?? '')
    .split(',')
    .map(s => s.trim().toLowerCase())
    .filter(s => s !== '')
  const unknown = items.filter(s => !DATA_ITEMS.includes(s))
  if (unknown.length > 0) {
    bad.push(badOption('zone_line_data', `has an item that is not zone, percent, tokens or window (${quote(unknown.join(', '))})`, 'zone'))
    items = []
  }
  return {
    enabled: !Object.is(options.context_usage_hooks_enabled, false),
    lines: Object.is(options.model_notices, true),
    operator: options.zone_report_mode === 'operator',
    data: new Set(['zone', ...items]),
    band: Object.is(options.context_usage_band, true),
    toast: !Object.is(options.context_usage_toast, false),
    bad,
  }
}

const breaksLine = (c: number): boolean => c < 0x20 || (c >= 0x7f && c <= 0x9f) || c === 0x2028 || c === 0x2029
const oneLine = (s: string): string => {
  let out = ''
  let inRun = false
  for (const ch of s) {
    const brk = breaksLine(ch.charCodeAt(0))
    if (!brk) out += ch
    else if (!inRun) out += ' '
    inRun = brk
  }
  return out.trim()
}

const asRule = (value: unknown): Rule | undefined => {
  if (!isObject(value)) return undefined
  if (value.action === 'block') return { action: 'none' }
  if (!ACTIONS.includes(value.action as Action)) return undefined
  const text = typeof value.text === 'string' ? oneLine(value.text) : ''
  return { action: value.action as Action, ...(text === '' ? {} : { text }) }
}

export const parseSettings = (zones: string | null): Settings => {
  const { bands, notices, root: z } = readBands(zones)
  const margin = typeof z.approach_margin === 'number' ? z.approach_margin : Number.NaN
  const s = z.staleness_seconds
  const staleness = typeof s === 'number' && s >= FLOOR_MS / 1000 && s <= ZONE_DEFAULTS.staleness_max_seconds ? s : ZONE_DEFAULTS.staleness_seconds
  const actionsRaw = isObject(z.actions) ? z.actions : {}
  const actionsIn = alias(alias(alias(actionsRaw, 'light', 'smart'), 'moderate', 'acceptable'), 'heavy', 'dumb')
  const actions: Partial<Record<Zone, Rule>> = {}
  for (const zone of ZONES) {
    const rule = asRule(actionsIn[zone])
    if (rule) actions[zone] = rule
  }
  const thresholds = (Array.isArray(z.thresholds) ? z.thresholds : [])
    .map(t => {
      const rule = asRule(t)
      const at = (t as Record<string, unknown>)?.at_percent
      return rule && typeof at === 'number' && at > 0 && at <= 100 ? { ...rule, at } : undefined
    })
    .filter((t): t is Threshold => t !== undefined)
    .sort((a, b) => a.at - b.at)
  return { bands, notices, margin: Number.isFinite(margin) && margin >= 0 && margin < 100 ? margin : ZONE_DEFAULTS.approach_margin, staleness, actions, thresholds }
}

const newSession = (restate: Session['restate']): Session => ({
  armed: 0,
  last: undefined,
  fired: new Set(),
  approached: new Set(),
  compacted: false,
  pending: [],
  restate,
  awaiting: false,
  reading: undefined,
  written: undefined,
  body: undefined,
  offered: [],
})

const disarm = (s: Session, armed: number) => {
  s.armed = armed
  s.fired.clear()
  s.approached.clear()
}

const restateReading = (s: Session, reading: Reading, settings: Settings) => {
  const { zone, percent, degraded } = reading
  if (degraded && percent === undefined && reading.tokens === undefined) {
    if (!s.awaiting) s.pending.push({ kind: 'restate', zone: undefined, degraded: true, unavailable: true })
    s.awaiting = true
    return
  }
  if (zone === undefined) return
  s.awaiting = false
  s.restate = false
  if (zone !== 'light' || degraded) s.pending.push({ kind: 'restate', zone, degraded })
  if (degraded) disarm(s, RANK[zone])
  else s.armed = Math.max(s.armed, RANK[zone])
  s.last = zone
  for (const t of settings.thresholds) if (percent !== undefined && percent >= t.at) s.fired.add(t.at)
}

const recordZone = (s: Session, zone: Zone, degraded: boolean) => {
  if (RANK[zone] > s.armed) {
    s.pending.push({ kind: 'crossing', from: s.last ?? 'unobserved', zone, degraded, armedBefore: s.armed })
    s.armed = RANK[zone]
  } else if (zone === 'light' && s.armed > 0) disarm(s, 0)
  s.last = zone
}

const recordThresholds = (s: Session, zone: Zone, reading: Reading, thresholds: Threshold[]) => {
  const { percent, degraded } = reading
  if (percent === undefined) return
  for (const t of thresholds) {
    if (s.fired.has(t.at) || percent < t.at) continue
    s.fired.add(t.at)
    s.pending.push({ kind: 'threshold', zone, degraded, rule: t })
  }
}

const isNear = ({ percent, token, basis }: Reading, margin: number, edgePercent: number, edgeTokens: number | undefined): boolean => {
  if (token !== undefined && edgeTokens !== undefined && (percent === undefined || edgeTokens < (edgePercent * basis) / 100)) {
    return token.used >= edgeTokens - (margin * basis) / 100 && token.used <= edgeTokens
  }
  return percent !== undefined && percent >= edgePercent - margin && percent <= edgePercent
}

const recordApproaches = (s: Session, zone: Zone, reading: Reading, { bands, margin, thresholds }: Settings) => {
  if (margin <= 0) return
  const { percent, token } = reading
  const boundaries = [
    { key: 'moderate', toward: 'moderate', near: s.armed < 1 && isNear(reading, margin, bands.light, token?.light) },
    { key: 'heavy', toward: 'heavy', near: s.armed < 2 && isNear(reading, margin, bands.moderate, token?.moderate) },
    ...thresholds.map(t => ({
      key: `t${t.at}`,
      toward: 'an operator threshold',
      near: percent !== undefined && !s.fired.has(t.at) && percent >= t.at - margin,
    })),
  ]
  for (const b of boundaries) {
    if (!b.near || s.approached.has(b.key)) continue
    s.approached.add(b.key)
    s.pending.push({ kind: 'approach', zone, toward: b.toward })
  }
}

export const recordReading = (s: Session, reading: Reading, settings: Settings) => {
  s.reading = reading
  if (s.restate) {
    restateReading(s, reading, settings)
    return
  }
  const { zone } = reading
  if (zone === undefined) return
  recordZone(s, zone, reading.degraded)
  recordThresholds(s, zone, reading, settings.thresholds)
  recordApproaches(s, zone, reading, settings)
}

const verdictText = (zone: Zone, degraded: boolean) => `${zone} zone (${RANK[zone] + 1} of 3${degraded ? ', compacted' : ''})`

const dataText = (r: Reading | undefined, cfg: Config) => {
  const items: string[] = []
  if (cfg.data.has('percent') && r?.percent !== undefined) items.push(`${r.percent}% of the ${r.basis < r.window ? 'auto-compact ' : ''}window used`)
  if (cfg.data.has('tokens') && r?.tokens !== undefined) items.push(`${r.tokens} tokens in context`)
  if (cfg.data.has('window') && r !== undefined) items.push(`a ${r.window}-token window`)
  return items.length === 0 ? '' : `, ${items.join(', ')}`
}

const sentence = (source: string, rule: Rule) => {
  const text = (rule.text ?? (rule.action === 'none' ? '' : rule.action)).replace(/\.+$/, '')
  return text === '' ? '' : ` context-usage (${source}): ${text}.`
}

export const renderEvent = (e: Event, s: Session, cfg: Config, settings: Settings) => {
  const data = dataText(s.reading, cfg)
  const action = (zone: Zone) => {
    const rule = settings.actions[zone]
    return rule ? sentence(`operator setting for the ${zone} zone`, rule) : ''
  }
  const line = (zone: Zone, degraded: boolean, hint: string) => `context-usage: ${verdictText(zone, degraded)}${data}${hint}.`
  const near = (zone: Zone) => {
    const toward = ZONES[RANK[zone] + 1]
    return toward !== undefined && s.approached.has(toward) ? `, nearing ${toward}` : ''
  }
  switch (e.kind) {
    case 'restate':
    case 'crossing':
      if (e.kind === 'restate' && e.unavailable) return 'context-usage: the context reading is unavailable after the compaction, until the next API response.'
      return `${line(e.zone, e.degraded, near(e.zone))}${action(e.zone)}`
    case 'approach':
      return line(e.zone, false, `, nearing ${e.toward}`)
    case 'threshold':
      if (e.actionOnly) return sentence('operator setting for a threshold', e.rule).trimStart()
      return `${line(e.zone, e.degraded, ', past an operator threshold')}${sentence('operator setting for a threshold', e.rule)}`
  }
}

const OPTIONS =
  'context-usage: options: record decisions and pending items in a durable file, then continue, /compact, or hand off with /session-flow:handoff, as you and the user choose; /context shows what fills the window. A zone never calls for terser output, fewer agents, or lower quality.'

const REASSURANCE = 'context-usage: auto-compaction is on, so context use alone is no reason to stop or to trim the task itself; compacting or handing off stays a choice for you and the user.'

const carriesCount = (r: Reading | undefined, cfg: Config) =>
  (cfg.data.has('percent') && r?.percent !== undefined) || (cfg.data.has('tokens') && r?.tokens !== undefined)

const renderAll = (events: Event[], s: Session, cfg: Config, settings: Settings, toModel = true) => {
  const lines = [...new Set(events.map(e => renderEvent(e, s, cfg, settings)))]
  const verdicts = lines.filter(l => !lines.some(o => o !== l && o.startsWith(l)))
  const data = dataText(s.reading, cfg)
  const reassure = toModel && s.reading?.basisSource === 'auto_compact' && carriesCount(s.reading, cfg) && verdicts.some(l => l.includes(data))
  const options = events.some(e => e.zone !== 'light' && !(e.kind === 'restate' && e.unavailable)) ? [OPTIONS] : []
  return [...verdicts, ...options, ...(reassure ? [REASSURANCE] : [])]
}

const withLines = <T extends { context?: readonly string[] }>($: EngineInterface, e: T, lines: readonly string[]): T => {
  for (const line of lines) $.ui.log(line, { to: 'debug' })
  return lines.length === 0 ? e : { ...e, context: [...(e.context ?? []), ...lines] }
}

const homeDir = async ($: EngineInterface) => (await $.env.get('HOME')) || (await $.env.get('USERPROFILE')) || undefined

const zonesToastText = (path: string, notices: string[]) =>
  `${path}: shipped defaults replace malformed ${notices.join(' and ')} · /context-usage:setup check`
const clampToastText = (threshold: number) =>
  `context-usage: auto-compaction runs at ${threshold} tokens, inside a zone band; the band edges stop below it · /context-usage`

function toastClamp($: EngineInterface, st: State, threshold: number) {
  const key = `threshold-clamp:${threshold}`
  if (!st.zonesToast || st.zonesToasted.has(key)) return
  st.zonesToasted.add(key)
  $.ui.toast(clampToastText(threshold))
}

async function loadSettings($: EngineInterface, st: State, home: string | undefined) {
  if (home === undefined) return st.settings
  const path = `${home}/.claude/${CONTRACT_DIR}/zones.json`
  const stat = await $.fs.stat(path).catch(() => undefined)
  st.zonesPath = path
  const key = stat === undefined ? 'absent' : `${path}:${stat.mtimeMs}:${stat.size}`
  if (key !== st.zonesKey) {
    const text = stat === undefined ? null : await $.fs.read(path).then(String).catch(() => null)
    st.settings = parseSettings(text)
    st.zonesText = text
    st.zonesKey = key
    const { notices } = st.settings
    if (st.zonesToast && text !== null && notices.length > 0 && !st.zonesToasted.has(text)) {
      st.zonesToasted.add(text)
      $.ui.toast(zonesToastText(path, notices))
    }
  }
  return st.settings
}

const isoSeconds = (ms: number) => new Date(ms).toISOString().replace(/\.\d{3}Z$/, 'Z')

const sessionFor = (st: State, sid: string) => {
  let s = st.sessions.get(sid)
  if (s === undefined) {
    s = newSession(st.carry)
    st.carry = false
    st.sessions.set(sid, s)
  }
  return s
}

async function current($: EngineInterface, st: State) {
  return sessionFor(st, await $.session.id())
}

type Context = Awaited<ReturnType<EngineInterface['session']['usage']>>['context']
type ContextWindow = Snapshot['context_window']

const currentUsage = (api: NonNullable<NonNullable<Context['breakdown']>['apiUsage']>): ContextWindow['current_usage'] => ({
  input_tokens: api.input_tokens,
  output_tokens: api.output_tokens,
  cache_creation_input_tokens: api.cache_creation_input_tokens,
  cache_read_input_tokens: api.cache_read_input_tokens,
})

const autoCompactOf = (b: Context['breakdown']): Pick<ContextWindow, 'auto_compact_threshold' | 'auto_compact_source'> => {
  const threshold = Object.is(b?.isAutoCompactEnabled, false) ? undefined : b?.autoCompactThreshold
  return {
    ...(typeof threshold === 'number' ? { auto_compact_threshold: threshold } : {}),
    ...(typeof b?.autocompactSource === 'string' ? { auto_compact_source: b.autocompactSource } : {}),
  }
}

const contextWindowOf = (c: Context): ContextWindow => {
  const api = c.breakdown?.apiUsage ?? null
  const { compactWindow, basis_source } = basisFrom(c.window, c.breakdown)
  const percent = usedPercent(c.tokens, c.window, compactWindow)
  return {
    ...(c.tokens === undefined ? {} : { total_input_tokens: c.tokens }),
    ...(api ? { total_output_tokens: api.output_tokens } : {}),
    context_window_size: c.window,
    ...(compactWindow === undefined ? {} : { auto_compact_window: compactWindow }),
    ...autoCompactOf(c.breakdown),
    basis_source,
    used_percentage: percent ?? null,
    remaining_percentage: percent === undefined ? null : 100 - percent,
    current_usage: api ? currentUsage(api) : null,
  }
}

async function noteCompaction($: EngineInterface, s: Session, sid: string, home: string | undefined) {
  if (s.compacted || home === undefined || !SESSION_ID.test(sid)) return
  s.compacted = await $.fs.exists(`${home}/.claude/${CONTRACT_DIR}/context/${sid}.compacted`).catch(() => false)
  if (s.compacted) s.restate = true
}

const keepBody = (s: Session, body: Snapshot) => {
  const hasFigure = (b: Snapshot) => b.context_window.used_percentage !== null
  if (hasFigure(body) || s.body === undefined || !hasFigure(s.body)) s.body = body
  else if (s.compacted) s.body = { ...s.body, evidence_degraded: true }
}

async function refresh($: EngineInterface, st: State) {
  const sid = await $.session.id()
  const s = sessionFor(st, sid)
  const home = await homeDir($)
  const [usage, version, now, settings] = await Promise.all([
    $.session.usage({ breakdown: 'summary' }),
    $.session.version().catch(() => undefined),
    $.clock.now(),
    loadSettings($, st, home),
  ])
  const { bands } = settings
  const cliVersion = version?.version || undefined
  const w = contextWindowOf(usage.context)
  const threshold = w.auto_compact_threshold
  const window = w.context_window_size
  const basis = w.auto_compact_window ?? window
  await noteCompaction($, s, sid, home)
  const edges = effectiveEdges(bands, window, basis, threshold)
  if (edges?.clampedToThreshold && threshold !== undefined) toastClamp($, st, threshold)
  const reading: Reading = {
    zone: SESSION_ID.test(sid) && w.used_percentage !== null ? zoneOfWindow(w, cliVersion, bands) : undefined,
    degraded: s.compacted,
    percent: w.used_percentage ?? undefined,
    tokens: w.total_input_tokens,
    window,
    basis,
    basisSource: w.basis_source,
    token: tokenShape(w, cliVersion, bands, basis, threshold),
  }
  const body: Snapshot = {
    schema_version: SCHEMA_VERSION,
    captured_at: isoSeconds(now),
    valid_until: isoSeconds(now + settings.staleness * 1000),
    session_id: sid,
    ...(cliVersion === undefined ? {} : { cli_version: cliVersion }),
    context_window: w,
    zone: reading.zone ?? 'unknown',
    evidence_degraded: s.compacted,
    bands: {
      light_max_used_percentage: bands.light,
      moderate_max_used_percentage: bands.moderate,
      light_max_tokens: edges?.light ?? null,
      moderate_max_tokens: edges?.moderate ?? null,
    },
  }
  recordReading(s, reading, settings)
  keepBody(s, body)
  st.reading = reading
  const band = bandText(reading)
  if (band !== st.band) {
    st.band = band
    $.ui.invalidate('ui.render')
  }
  return { sid, s, body, settings }
}

const isPersonTurn = (st: State) => st.origin !== undefined && PERSON_ORIGINS.includes(st.origin.kind)

async function operatorHolds($: EngineInterface, st: State, cfg: Config) {
  if (!cfg.operator || st.forceAutomatic || !isPersonTurn(st)) return false
  return (await $.session.surfaces()).length > 0
}

const toastText = (from: string, to: string) => `${from} → ${to} · continue, /compact, /clear or handoff`
const menuLine = (from: string, to: string) =>
  `context-usage: ${from} → ${to} · options: continue, /compact, /clear, or /session-flow:handoff then /clear · more: /context-usage`
const menuZone = (zone: Zone, degraded: boolean) => (degraded ? `${zone} (compacted)` : zone)
const noticeShows = (st: State, surface: string) => st.notice !== undefined && (st.notice.kind === 'operator' || surface !== 'terminal')

type Fire = { event: string; startMs: number; toolUseId?: unknown; agentId?: unknown }
const PLAIN_ID = /^[A-Za-z0-9._-]+$/

async function emitTelemetry($: EngineInterface, hook: string, status: string, data: Record<string, unknown>, fire: Fire) {
  const sink = await $.env.get('HOOK_TELEMETRY_SINK')
  if (!sink) return
  let path = sink
  if (sink.startsWith('@')) return
  if (!/^(\/|[A-Za-z]:[\\/])/.test(sink)) {
    const root = (await $.session.root().catch(() => undefined)) || (await $.env.get('CLAUDE_PROJECT_DIR'))
    if (!root) return
    path = `${root.replace(/[\\/]+$/, '')}/${sink}`
  }
  const [now, sid] = await Promise.all([$.clock.now(), $.session.id()])
  const corr = Object.fromEntries(
    [
      ['session_id', sid],
      ['tool_use_id', fire.toolUseId],
      ['agent_id', fire.agentId],
    ].filter(([, v]) => typeof v === 'string' && PLAIN_ID.test(v)),
  )
  const envelope = {
    schema_version: '1.1',
    timestamp: isoSeconds(now),
    hook,
    hook_event: fire.event,
    status,
    duration_ms: Math.max(0, Math.round(now - fire.startMs)),
    ...corr,
    data,
  }
  void $.process.run([path], { stdin: `${JSON.stringify(envelope)}\n`, timeoutMs: 10_000 }).catch(() => undefined)
}

const crossingData = (s: Session, events: Event[], extra: Record<string, unknown>) => {
  const crossed = events.filter(e => e.kind === 'crossing').at(-1)
  const zone = s.reading?.zone ?? 'unknown'
  return crossed?.kind === 'crossing'
    ? { zone, previous: crossed.from === 'unobserved' ? '' : crossed.from, armed: ZONES[crossed.armedBefore], ...extra }
    : { zone, previous: s.last ?? '', armed: ZONES[s.armed], ...extra }
}

const mergeRestated = (pending: Event[]): Event[] => {
  const lastRestate = pending.findLastIndex(e => e.kind === 'restate')
  if (lastRestate < 0) return pending
  const keep = pending.findLastIndex(e => e.kind === 'crossing') > lastRestate ? -1 : lastRestate
  return pending.flatMap((e, i): Event[] => {
    if (i > lastRestate || i === keep) return [e]
    if (e.kind !== 'threshold' || sentence('operator setting for a threshold', e.rule) === '') return []
    return [{ ...e, actionOnly: true }]
  })
}

async function takeLines($: EngineInterface, st: State, cfg: Config, fire: Fire): Promise<string[]> {
  const s = st.sessions.get(await $.session.id())
  if (s === undefined) return []
  if (!cfg.enabled) {
    s.pending = []
    return []
  }
  const holds = cfg.lines && (await operatorHolds($, st, cfg))
  const merged = mergeRestated(s.pending)
  const seen = (e: Event) => e.kind === 'crossing' && Boolean(e.shown)
  const events = holds ? merged.filter(seen) : merged
  s.pending = holds ? merged.filter(e => !seen(e)) : []
  if (holds && events.length === 0) return []
  st.forceAutomatic = false
  let lines: string[] = []
  if (cfg.lines && events.length > 0) {
    await emitTelemetry($, 'zone-crossing-inject', 'ok', crossingData(s, events, { injected: true }), fire)
    lines = renderAll(events, s, cfg, st.settings)
  }
  showCrossing($, st, cfg, events)
  return lines
}

function showCrossing($: EngineInterface, st: State, cfg: Config, events: Event[]) {
  const due = events.filter((e): e is Crossing => e.kind === 'crossing' && !e.handedOff && !e.shown)
  const crossed = due.at(-1)
  const showable = crossed !== undefined && crossed.from !== 'unobserved'
  const to = showable ? menuZone(crossed.zone, crossed.degraded) : ''
  if (showable) {
    st.notice = { text: menuLine(crossed.from, to), kind: 'crossing', crossing: { from: crossed.from, to, zone: crossed.zone } }
    $.ui.log(st.notice.text)
  }
  for (const e of due) e.shown = true
  if (!showable) return
  if (cfg.toast) $.ui.toast(toastText(crossed.from, to))
  $.ui.invalidate('ui.render')
}

async function showPending($: EngineInterface, st: State, cfg: Config) {
  const s = st.sessions.get(await $.session.id())
  if (s === undefined || !cfg.enabled) return
  if (cfg.lines && (await operatorHolds($, st, cfg))) return
  showCrossing($, st, cfg, s.pending)
}

async function offer($: EngineInterface, st: State, s: Session, fire: Fire) {
  if (st.notice?.kind !== 'operator') return true
  const box = await $.prompt.read()
  if (box.text.trim() !== '') return false
  const { isShown } = await $.prompt.suggest({ text: st.notice.text })
  if (isShown) {
    await emitTelemetry($, 'zone-crossing-inject', 'ok', crossingData(s, s.pending, { injected: false, suggested: true }), fire)
    s.offered.push(...s.pending.splice(0))
  } else {
    st.notice = undefined
    st.forceAutomatic = true
  }
  $.ui.invalidate('ui.render')
  return true
}

function stopTimer(timer: Timer | undefined) {
  timer?.cancel()
  return undefined
}

export const bandText = (r: Reading | undefined) => {
  if (r?.percent === undefined) return `${PREFIX}-`
  const zone = r.zone === undefined ? '' : `${r.zone}${r.degraded ? ', compacted' : ''} `
  return `${PREFIX}${zone}${r.percent}%`
}

const USAGE = 'usage: /context-usage [band [on|off]]'
const README = 'https://github.com/melodic-software/claude-code-plugins/blob/main/plugins/context-usage/README.md'
const DOCS = 'https://code.claude.com/docs/en/context-window#when-your-context-fills-up'

const POINTER = `context-usage: next step: route it with /session-flow:workflow (if installed), or see ${DOCS} · more: ${README}`
async function statusText($: EngineInterface, st: State, cfg: Config) {
  const { s, body, settings } = await refresh($, st)
  await showPending($, st, cfg)
  const r = s.reading
  const w = body.context_window
  const verdict = r?.zone === undefined ? 'zone unknown' : verdictText(r.zone, r.degraded)
  const acw = w.auto_compact_window
  const of = acw === undefined || acw === w.context_window_size ? `a ${w.context_window_size}-token window` : `a ${acw}-token auto-compact window (of ${w.context_window_size})`
  const figures =
    w.used_percentage === null ? `no reading yet (${of})` : `${w.used_percentage}% of ${of} used (${w.total_input_tokens ?? '?'} tokens)`
  const home = await homeDir($)
  const zonesAt = st.zonesPath ?? `${home}/.claude/${CONTRACT_DIR}/zones.json`
  const zones = home === undefined ? 'zones.json: no home directory' : `${zonesAt} (${st.zonesText === null ? 'absent' : 'present'})`
  const { light, moderate } = settings.bands
  const t = r?.token
  const bands = t
    ? `Bands (the worse decides): light up to ${light}% and ${t.light} tokens, moderate up to ${moderate}% and ${t.moderate} tokens`
    : `Bands: light up to ${light}%, moderate up to ${moderate}%`
  const source = w.auto_compact_source === undefined ? '' : `, window set by ${w.auto_compact_source}`
  const compactAt = w.auto_compact_threshold === undefined ? 'no auto-compaction threshold reported' : `auto-compaction at ${w.auto_compact_threshold} tokens`
  return [
    `${verdict}, ${figures}`,
    `${bands}; approach margin ${settings.margin} points`,
    `Basis: ${w.basis_source}${source}; ${compactAt}`,
    `This session: band row ${st.bandShown ? 'on' : 'off'}, zone-change toast ${cfg.toast ? 'on' : 'off'}`,
    `Settings: ${zones}`,
  ].join('\n')
}

async function statusJson($: EngineInterface, st: State, cfg: Config) {
  const { s, body, settings } = await refresh($, st)
  await showPending($, st, cfg)
  const w = body.context_window
  return JSON.stringify({
    source: 'the last API response',
    zone: s.reading?.zone ?? 'unknown',
    evidence_degraded: s.compacted,
    used_percentage: w.used_percentage,
    total_input_tokens: w.total_input_tokens ?? null,
    total_output_tokens: w.total_output_tokens ?? null,
    context_window_size: w.context_window_size,
    auto_compact_window: w.auto_compact_window ?? null,
    auto_compact_threshold: w.auto_compact_threshold ?? null,
    auto_compact_source: w.auto_compact_source ?? null,
    basis_source: w.basis_source,
    schema_version: body.schema_version,
    valid_until: body.valid_until,
    bands: body.bands,
    approach_margin: settings.margin,
  })
}

const logOnce = ($: EngineInterface, st: State, key: string, text: string) => {
  if (st.loggedOnce.has(key)) return
  st.loggedOnce.add(key)
  $.ui.log(`context-usage: ${text}`, { to: 'debug' })
}

async function writeSnapshot($: EngineInterface, st: State, read: boolean) {
  const sid = await $.session.id()
  if (read) await refresh($, st)
  const s = st.sessions.get(sid)
  if (s?.body !== undefined) await writeSessionBody($, st, sid, s, s.body)
}

async function writeSessionBody($: EngineInterface, st: State, sid: string, s: Session, body: Snapshot) {
  const home = await homeDir($)
  if (home === undefined || !SESSION_ID.test(sid)) return
  const now = await $.clock.now()
  const sig = JSON.stringify({ ...body, captured_at: undefined, valid_until: undefined })
  const same = s.written?.sig === sig
  if (same && s.written !== undefined && now - s.written.at < FLOOR_MS) return
  const target = snapshotPath(home, sid)
  if (body.context_window.used_percentage === null && (await diskHasFigures($, target, sid, now))) return
  const payload: Snapshot = {
    ...body,
    captured_at: isoSeconds(now),
    valid_until: isoSeconds(now + st.settings.staleness * 1000),
  }
  try {
    const res = await writeSnapshotFile($, target, JSON.stringify(payload), same ? { floorSeconds: FLOOR_MS / 1000 } : {})
    if (res.status === 'written' || res.status === 'skip') s.written = { sig, at: now }
    else logOnce($, st, 'write-failed', `snapshot write failed: ${res.reason}`)
  } catch (error) {
    logOnce($, st, 'write-threw', `snapshot write did not run: ${error instanceof Error ? error.message : String(error)}`)
  }
}

async function diskHasFigures($: EngineInterface, target: string, sid: string, nowMs: number) {
  const text = await $.fs.read(target).then(String).catch(() => null)
  return text !== null && typeof parseZone(text, sid, nowMs)?.used_percentage === 'number'
}

function queueWrite($: EngineInterface, st: State, read = false) {
  st.writing = st.writing.then(() => writeSnapshot($, st, read)).catch(() => undefined)
  return st.writing
}

async function registerSurfaces($: EngineInterface, st: State) {
  const [tool] = await Promise.allSettled([
    $.tool.register({
      name: 'status',
      description:
        "Returns this session's context-window reading as JSON: `zone` (light, moderate, heavy or unknown; the worse of the percent and token bands decides it), `used_percentage` (input tokens as a whole percentage of `auto_compact_window`, the window auto-compaction runs against, or of `context_window_size` when that is null), input and output token totals, `context_window_size`, `auto_compact_window`, `auto_compact_threshold` (the token count auto-compaction runs at, null when not reported), `auto_compact_source`, `basis_source` (auto_compact, full_window or fallback: what the percentages are of), the band edges in force (token edges already held under the auto-compaction threshold) and approach margin, `valid_until`, `evidence_degraded` (true after a compaction; the zone still reports room only). Figures come from the last API response: before the first response and right after a compaction, `used_percentage` and the token totals are null and the zone is unknown, and they never include text added since that response, so they change only when a response arrives. With the model_notices option on (off by default), context-usage also adds lines to the next prompt or tool result when the zone worsens, nears a boundary or passes a zones.json threshold, and restates the zone after a resume, reload or compaction. Read-only.",
      inputSchema: { type: 'object', properties: {}, additionalProperties: false },
    }),
    $.command.register({
      name: 'context-usage',
      description: 'Context zone status and details; band on or off sets the band row for this session, bare band toggles it',
      argumentHint: '[band [on|off]]',
    }),
  ])
  if (tool.status === 'rejected') {
    const reason = tool.reason instanceof Error ? tool.reason.message : String(tool.reason)
    logOnce($, st, 'tool-register', `the status tool could not register: ${reason}`)
  }
}

async function handOver($: EngineInterface, st: State) {
  const s = await current($, st)
  const offered = s.offered.splice(0)
  const isPerson = isPersonTurn(st)
  if (!isPerson) s.pending.unshift(...offered.map(ev => (ev.kind === 'crossing' ? { ...ev, handedOff: true } : ev)))
  if (st.notice === undefined || (!isPerson && offered.length === 0)) return
  st.notice = undefined
  st.reofferTimer = stopTimer(st.reofferTimer)
  $.ui.invalidate('ui.render')
}

async function recheckTool($: EngineInterface, st: State) {
  if (!st.recheckTool) return
  st.recheckTool = false
  const tools = await $.tool.list().catch(() => undefined)
  if (tools !== undefined && !tools.some(t => t.name === `mcp__${$.plugin.name}__status`)) await registerSurfaces($, st)
}

export const register: Register = (on, options) => {
  const cfg = parseConfig(options)
  const st: State = {
    origin: undefined,
    forceAutomatic: false,
    notice: undefined,
    bandShown: cfg.band,
    band: undefined,
    reading: undefined,
    recheckTool: false,
    reofferTimer: undefined,
    writeTimer: undefined,
    writing: Promise.resolve(),
    loggedOnce: new Set(),
    sessions: new Map(),
    carry: false,
    settings: parseSettings(null),
    zonesText: null,
    zonesKey: undefined,
    zonesPath: undefined,
    zonesToast: cfg.enabled && cfg.toast,
    zonesToasted: new Set(),
  }

  on('session.start', async ($, e, next) => {
    for (const line of cfg.bad) {
      if (!st.loggedOnce.has(line)) $.ui.log(line)
      st.loggedOnce.add(line)
    }
    await registerSurfaces($, st)
    if ((await $.session.turns()) > 0) {
      const s = await current($, st)
      s.pending = []
      s.restate = true
    }
    return next(e)
  }).catch(($, e, next) => next(e))

  on('session.end', async ($, e, next) => {
    st.reofferTimer = stopTimer(st.reofferTimer)
    st.writeTimer = stopTimer(st.writeTimer)
    await queueWrite($, st)
    st.sessions.delete(e.sessionId)
    st.carry = e.reason === 'resume'
    st.origin = undefined
    st.recheckTool = true
    return next(e)
  }).catch(($, e, next) => next(e))

  on('session.compact', async ($, e, next) => {
    const result = await next(e)
    if (e.agentId === undefined && e.trigger !== 'precompute' && !('skip' in result && result.skip)) {
      const s = await current($, st)
      s.compacted = true
      s.restate = true
      s.awaiting = false
    }
    return result
  }).catch(($, e, next) => next(e))

  on('prompt.submit', async ($, e, next) => {
    const startMs = await $.clock.now()
    if (e.turnId === undefined) {
      st.origin = e.origin
      await handOver($, st)
    }
    await recheckTool($, st)
    await refresh($, st)
    return next(withLines($, e, await takeLines($, st, cfg, { event: 'prompt.submit', startMs })))
  }).catch(($, e, next) => next(e))

  on('session.measure', async ($, e, next) => {
    await refresh($, st)
    try {
      await showPending($, st, cfg)
    } finally {
      await queueWrite($, st)
    }
    return next(e)
  }).catch(($, e, next) => next(e))

  on('turn.start', async ($, e, next) => {
    st.reofferTimer = stopTimer(st.reofferTimer)
    st.writeTimer ??= $.clock.every(WRITE_TIMER_MS, () => {
      void queueWrite($, st, true)
    })
    return next(e)
  }).catch(($, e, next) => next(e))

  on('turn.complete', async ($, e, next) => {
    if (e.agentId !== undefined) return next(e)
    const startMs = await $.clock.now()
    st.writeTimer = stopTimer(st.writeTimer)
    if (cfg.enabled && cfg.lines && (await operatorHolds($, st, cfg))) {
      const s = await current($, st)
      s.pending = mergeRestated(s.pending)
      const lines = renderAll(s.pending, s, cfg, st.settings, false)
      if (lines.length > 0) {
        st.notice = { text: `FYI, ${PREFIX}${lines.map(l => l.replace(PREFIX, '')).join(' ')}`, kind: 'operator' }
        $.ui.invalidate('ui.render')
        const fire: Fire = { event: 'turn.complete', startMs }
        if (!(await offer($, st, s, fire))) {
          st.reofferTimer ??= $.clock.every(REOFFER_MS, () => {
            void offer($, st, s, fire)
              .then(done => {
                if (done) st.reofferTimer = stopTimer(st.reofferTimer)
              })
              .catch(() => undefined)
          })
        }
      }
    }
    return next(e)
  }).catch(($, e, next) => next(e))

  on('command.run', { command: 'context-usage' }, async ($, e, next) => {
    const [sub, arg, ...rest] = e.args.trim().toLowerCase().split(/\s+/).filter(Boolean)
    if (sub === undefined) {
      const text = await statusText($, st, cfg)
      $.ui.log(POINTER, { to: 'transcript' })
      return { text }
    }
    if (sub !== 'band' || rest.length > 0 || (arg !== undefined && arg !== 'on' && arg !== 'off')) return { text: USAGE }
    st.bandShown = arg === undefined ? !st.bandShown : arg === 'on'
    $.ui.invalidate('ui.render')
    return { text: `band row ${st.bandShown ? 'on' : 'off'} for this session` }
  }).catch(($, e, next) => next(e))

  on('ui.render', { component: 'AbovePrompt' }, async ($, e, next) => {
    const theirs = await next(e)
    const notice = noticeShows(st, e.surface) ? st.notice?.text : undefined
    if (e.props.hasSurvey || (!st.bandShown && notice === undefined)) return theirs
    const ui = $.ui.resolve(e)
    const { Box, Text } = ui
    const crossing = e.surface === 'desktop' ? st.notice?.crossing : undefined
    const dismiss = () => {
      st.notice = undefined
      $.ui.invalidate('ui.render')
    }
    return (
      <Box flexDirection="column">
        {st.bandShown ? (
          <Text dimColor wrap="truncate">
            {bandText(st.reading)}
          </Text>
        ) : null}
        {crossing === undefined ? notice === undefined ? null : <Text wrap="wrap">{notice}</Text> : desktopNotice($, ui, crossing, dismiss)}
        {theirs}
      </Box>
    )
  }).catch(($, e, next) => next(e))

  on('tool.call', async ($, e, next) => {
    if (e.tool === `mcp__${$.plugin.name}__status`) return { result: await statusJson($, st, cfg) }
    const result = await next(e)
    const fire: Fire = { event: 'tool.call', startMs: await $.clock.now(), toolUseId: (e as { tool_use_id?: unknown }).tool_use_id, agentId: e.agentId }
    await refresh($, st)
    await queueWrite($, st)
    if (e.agentId !== undefined) return result
    if (result.deny !== undefined || result.isError) return result
    return withLines($, result, await takeLines($, st, cfg, fire))
  }).catch(($, e, next) => next(e))
}
