import {
  AUTO_NOTE,
  about,
  CATEGORIES,
  CHECK_EVERY,
  CLEAR_AFTER_PROMPTS,
  FIELD_MAX,
  GUIDANCE_MAX,
  LIST_MAX,
  PERSON_NOTE,
  ROUTES,
  SKIP_MAX,
  TYPED_PAST_FREE,
  cap,
  type CheckCategory,
  type Finding,
  type FinishDetail,
  type ParseFailure,
  type Route,
  type Trigger,
  checksToSkipAfterIgnored,
  digestFor,
  isKnown,
  isResolved,
  isStepCheck,
  noteFor,
  parseReply,
  remember,
  ruleKey,
} from './observer-live.js'
import type { HarnessOptions } from './observer-harness.js'

export type Options = HarnessOptions & {
  stepCheck: boolean
  turnEndCheck: boolean
  stepEvery: number
  clearAfterPrompts: number
  ignoredFree: number
  skipMax: number
  autoSend: boolean
  autoNote: string
  sendNote: string
  fieldMax: number
  askedMs: number
  listMax: number
  keepDays: number
  guidance: string
  guidanceMax: number
  checkPrompt: string
  changeCheck: boolean
  changeTools: readonly string[]
  gateCheck: boolean
  gatePattern: RegExp
  gateTimeoutMs: number
  gateRefusals: number
  requestCheck: boolean
  skillCheck: boolean
  improvementCheck: boolean
  deferKinds: readonly string[]
  codifyThreshold: number
  followupTurns: number
  collisionCheck: boolean
  routeCeilings: Ceilings
}

export type Ceilings = Readonly<Record<CheckCategory, Route>>

export const ROUTE_CEILINGS: Ceilings = { decision: 'now', verification: 'now', process: 'now', instruction: 'now', request: 'next', skill: 'next', improvement: 'next' }

const lower = (a: Route, b: Route) => (ROUTES.indexOf(a) <= ROUTES.indexOf(b) ? a : b)
const given = (f: Finding): Route | undefined => (f.urgency === 'invalid' ? undefined : f.urgency)

export const routeOf = (f: Finding, ceilings: Ceilings): Route => {
  if (f.fix?.route === 'session') return 'band'
  if (f.category === 'harness') return given(f) ?? 'now'
  const ceiling = ceilings[f.category]
  return lower(ceiling, given(f) ?? ceiling)
}

export const shownFields = (f: Finding, ceilings: Ceilings) => ({ urgency: f.urgency ?? 'missing', route: routeOf(f, ceilings), ...(f.source === undefined ? {} : { source: f.source }), ruleKey: ruleKey(f) })

const gateFields = (f: Finding) => ({ finding: f.finding, category: f.category, rule: f.rule, evidence: f.evidence, ...(f.source === undefined ? {} : { source: f.source }), urgency: f.urgency ?? 'missing' })

const ceilingPairs = (v: string) =>
  v
    .split(',')
    .filter(p => p.trim() !== '')
    .map(p => p.split(':').map(t => t.trim()))

const isCeilingList = (v: unknown) =>
  typeof v === 'string' && ceilingPairs(v).every(([category, route, ...rest]) => rest.length === 0 && (CATEGORIES as readonly unknown[]).includes(category) && (ROUTES as readonly unknown[]).includes(route))

const KINDS: readonly string[] = [...CATEGORIES, 'harness']

export const optionalKinds = (o: Options) =>
  (['request', 'skill', 'improvement'] as const).filter(k => (k === 'request' ? o.requestCheck : k === 'skill' ? o.skillCheck : o.improvementCheck))

export const GATE_PATTERN = String.raw`\b(git\s+push|gh\s+pr\s+(create|merge|comment|review|ready|edit|close)|gh\s+issue\s+(create|comment|edit|close)|gh\s+release\s+(create|edit|delete|upload)|gh\s+api\b.*\s(-X|--method)\s*(POST|PATCH|PUT|DELETE)|gh\s+api\b[^|;&]*?\bgraphql\b[^|;&]*\bmutation)\b`

export const readOptions = (raw: Readonly<Record<string, unknown>>): { options: Options; invalid: string[] } => {
  const invalid: string[] = []
  const pick = <T>(key: string, fallback: T, valid: (v: unknown) => boolean, map: (v: never) => T = v => v as T): T => {
    const v = raw[key]
    if (v === undefined || v === '') return fallback
    if (valid(v)) return map(v as never)
    invalid.push(key)
    return fallback
  }
  const bool = (key: string, fallback: boolean) => pick(key, fallback, v => typeof v === 'boolean')
  const int = (key: string, fallback: number, min: number) => pick(key, fallback, v => Number.isInteger(v) && (v as number) >= min)
  const text = (key: string, fallback: string) => pick(key, fallback, v => typeof v === 'string')
  const regex = (v: unknown) => {
    try {
      return typeof v === 'string' && new RegExp(v) instanceof RegExp
    } catch {
      return false
    }
  }
  const options: Options = {
    stepCheck: bool('observer_step_check', true),
    turnEndCheck: bool('observer_turn_end_check', false),
    stepEvery: int('observer_step_every', CHECK_EVERY, 1),
    clearAfterPrompts: int('observer_clear_after_prompts', CLEAR_AFTER_PROMPTS, 1),
    ignoredFree: int('observer_ignored_free', TYPED_PAST_FREE, 0),
    skipMax: int('observer_skip_max', SKIP_MAX, 0),
    autoSend: bool('observer_auto_send', false),
    autoNote: text('observer_auto_note', AUTO_NOTE),
    sendNote: text('observer_send_note', PERSON_NOTE),
    fieldMax: int('observer_field_max', FIELD_MAX, 1),
    askedMs: int('observer_feedback_seconds', 20, 1) * 1000,
    listMax: int('observer_list_max', LIST_MAX, 1),
    keepDays: int('observer_keep_days', 30, 1),
    guidance: text('observer_guidance', ''),
    guidanceMax: int('observer_guidance_max', GUIDANCE_MAX, 0),
    checkPrompt: text('observer_check_prompt', ''),
    changeCheck: bool('observer_change_check', false),
    changeTools: pick('observer_change_tools', ['Edit', 'Write', 'NotebookEdit'], v => typeof v === 'string', (v: string) => v.split(',').map(t => t.trim()).filter(Boolean)),
    gateCheck: bool('observer_gate_check', false),
    gatePattern: new RegExp(pick('observer_gate_pattern', GATE_PATTERN, regex)),
    gateTimeoutMs: int('observer_gate_timeout_seconds', 30, 1) * 1000,
    gateRefusals: int('observer_gate_refusals', 0, 0),
    requestCheck: bool('observer_request_check', false),
    skillCheck: bool('observer_skill_check', false),
    improvementCheck: bool('observer_improvement_check', false),
    deferKinds: pick('observer_defer_kinds', [], v => typeof v === 'string' && v.split(',').every(k => k.trim() === '' || KINDS.includes(k.trim())), (v: string) => v.split(',').map(k => k.trim()).filter(Boolean)),
    codifyThreshold: int('observer_codify_threshold', 3, 0),
    followupTurns: int('observer_followup_turns', 1, 0),
    routeCeilings: pick('observer_route_ceilings', ROUTE_CEILINGS, isCeilingList, (v: string): Ceilings => ({ ...ROUTE_CEILINGS, ...Object.fromEntries(ceilingPairs(v)) })),
    harnessCheck: bool('observer_harness_check', false),
    collisionCheck: bool('observer_collision_check', false),
    hookP95Ms: int('observer_hook_p95_ms', 1000, 1),
    hookMinRuns: int('observer_hook_min_runs', 5, 1),
    cacheMissTokens: int('observer_cache_miss_tokens', 50_000, 1),
    toolSlowMs: int('observer_tool_slow_seconds', 60, 1) * 1000,
    toolRepeat: int('observer_tool_repeat', 3, 1),
    loopRepeat: int('observer_loop_repeat', 3, 0),
    contextPercents: pick('observer_context_percents', [] as readonly number[], v => typeof v === 'string' && /^\s*\d+(\s*,\s*\d+)*\s*$/.test(v), (v: string) => [...new Set(v.split(',').map(Number))].sort((a, b) => a - b)),
    rateLimitPercent: int('observer_rate_limit_percent', 80, 1),
  }
  return { options, invalid }
}

export type Delivery = 'append' | 'submit'

export type Card = { id: number; finding: Finding; ledger: string; source: string; route: Route; promptsSurvived: number; isOpen: boolean; sent?: Delivery; queued?: boolean; at?: number; again?: boolean }

export type DeliveryCounts = { route?: Route; stepsLate?: number; deferred?: number; held?: number; queued?: number; digest?: number; pattern?: number; oldestMs?: number; batch?: readonly Card[] }

export type State = {
  on: boolean
  ended: boolean
  gen: number
  tools: number
  inFlight: boolean
  busyDropped: number
  nextCard: number
  card: Card | null
  asked: boolean
  dismissed: Finding | null
  lastStep: number
  turnRunning: boolean
  submitWaiting: boolean
  nextTurnIsObserver: boolean
  pendingSubmit: string | null
  observerTurnId: string | null
  observerTurnMatched: boolean
  lastTurnWasObserver: boolean
  changed: boolean
  refused: Readonly<Record<string, number>>
  deferred: readonly Card[]
  held: readonly Card[]
  queued: readonly Card[]
  followups: number
  requested: number
  requestedTurn: string | null
  carried: Finding | null
  checkFromOldSession: boolean
  submitFromOldSession: boolean
  oldSessionTurn: string | null
}

export const initial = (): State => ({
  on: false,
  ended: false,
  gen: 0,
  tools: 0,
  inFlight: false,
  busyDropped: 0,
  nextCard: 1,
  card: null,
  asked: false,
  dismissed: null,
  lastStep: 0,
  turnRunning: false,
  submitWaiting: false,
  nextTurnIsObserver: false,
  pendingSubmit: null,
  observerTurnId: null,
  observerTurnMatched: false,
  lastTurnWasObserver: false,
  changed: false,
  refused: {},
  deferred: [],
  held: [],
  queued: [],
  followups: 0,
  requested: 0,
  requestedTurn: null,
  carried: null,
  checkFromOldSession: false,
  submitFromOldSession: false,
  oldSessionTurn: null,
})

export type CheckRequest = { trigger: Trigger; turnId: string; step: number; gen: number; open: Card | null; source?: string; carried?: Finding; busyDropped?: number }
export type Reply = { isAnswered: true; text: string } | { isAnswered: false; reason: string }
export type LedgerKind = 'confirmed' | 'disputed' | 'dismissed' | 'not-relevant' | 'resolved' | 'auto-sent'
export type Rate = 'helpful' | 'not_relevant' | 'unclear' | 'turned_off' | 'closed'

export type Event =
  | { kind: 'session-started' }
  | { kind: 'session-changed' }
  | { kind: 'session-ended'; reason: string; lowBudget?: boolean }
  | { kind: 'turn-started'; main: boolean; turnId: string; text: string; paused: boolean; at?: number }
  | { kind: 'tool-called'; main: boolean; name: string }
  | { kind: 'gate-requested'; command: string; paused: boolean }
  | { kind: 'gate-replied'; command: string; reply: Reply | { isAnswered: false; reason: 'timeout' | 'error' }; latencyMs: number; usage?: object; waitMs?: number; pending?: number }
  | { kind: 'step'; main: boolean; turnId: string; index: number }
  | { kind: 'turn-completed'; main: boolean; turnId: string; isAborted: boolean; durationMs?: number; usage?: object }
  | { kind: 'check-requested'; trigger: Trigger; turnId: string; step: number; paused: boolean; skip: number; failed?: boolean }
  | { kind: 'check-replied'; req: CheckRequest; reply: Reply; paused: boolean; seen: readonly string[]; disputed: readonly string[] }
  | { kind: 'finding-accepted'; req: CheckRequest; finding: Finding; ledger: string | undefined; at?: number; repeat?: number }
  | { kind: 'check-finished'; paused: boolean }
  | { kind: 'prompt-submitted'; byPerson: boolean; ours: boolean; paused: boolean; typedPast: number }
  | ({ kind: 'delivered'; cardId: number; delivery: Delivery; chars: number; error?: string; about: { category: string; key: string } } & DeliveryCounts)
  | { kind: 'command'; arg: 'on' | 'off' }
  | { kind: 'noted'; ok: boolean }
  | { kind: 'send' }
  | { kind: 'dispute'; disputed: readonly string[] }
  | { kind: 'why' }
  | { kind: 'dismiss' }
  | { kind: 'not-relevant'; card: Card; notRelevant: readonly string[] }
  | { kind: 'asked-expired' }
  | { kind: 'rate'; answer: Rate; notRelevant: readonly string[]; unclear: number }

export type Effect =
  | { kind: 'check'; trigger: Trigger; turnId: string; step: number }
  | { kind: 'fork'; req: CheckRequest }
  | { kind: 'accept'; req: CheckRequest; finding: Finding }
  | { kind: 'finish'; req: CheckRequest; outcome: string; detail?: FinishDetail }
  | { kind: 'store'; key: string; value: unknown }
  | { kind: 'record'; row: object }
  | { kind: 'ledger'; path: string; line: LedgerKind; finding: Finding; detail?: string }
  | ({ kind: 'deliver'; cardId: number; delivery: Delivery; text: string; about: { category: string; key: string } } & DeliveryCounts)
  | { kind: 'drop'; reason: string }
  | { kind: 'abort'; turnId: string }
  | { kind: 'gate-fork'; command: string }
  | { kind: 'deny'; text: string }
  | { kind: 'toast'; text: string }
  | { kind: 'fill'; text: string }
  | { kind: 'after'; ms: number; event: Event }
  | { kind: 'invalidate' }

export type Result = { state: State; effects: Effect[] }

const answered = (s: State, answer: string, toast?: string): Result => ({
  state: { ...s, card: null, asked: false },
  effects: [
    ...(toast ? [{ kind: 'toast', text: toast } as const] : []),
    { kind: 'record', row: { answer, ...(s.card ? about(s.card.finding) : {}) } },
    { kind: 'store', key: 'typedPast', value: 0 },
    { kind: 'store', key: 'skip', value: 0 },
    { kind: 'invalidate' },
  ],
})

const dismissedLine = (card: Card): Effect => ({ kind: 'ledger', path: card.ledger, line: 'dismissed', finding: card.finding })

const undefer = (s: State, card: Card | null): State =>
  card === null ? s : { ...s, deferred: s.deferred.filter(c => c.id !== card.id), held: s.held.filter(c => c.id !== card.id), queued: s.queued.filter(c => c.id !== card.id) }

const notes = (cards: readonly Card[], o: Options) => cards.map(c => noteFor(c.finding, 'plugin', o.autoNote)).join('\n\n')

const hasNow = (cards: readonly Card[]) => cards.some(c => c.route === 'now')

const latest = (cards: readonly Card[]) => cards.reduce((a, b) => (b.id > a.id ? b : a))

const enqueue = (s: State, cards: readonly Card[]): State => ({
  ...s,
  queued: [...s.queued, ...cards],
  card: s.card !== null && cards.some(c => c.id === s.card!.id) ? { ...s.card, queued: true } : s.card,
})

const digestCount = (cards: readonly Card[]) => cards.filter(c => c.route === 'digest').length

const patternCount = (cards: readonly Card[]) => cards.filter(c => c.again).length

const unqueued = (card: Card | null): Card | null => (card?.queued ? { ...card, queued: false } : card)

const dropQueue = (s: State, reason: string, row = true): Result => ({
  state: { ...s, queued: [], card: unqueued(s.card) },
  effects: row && s.queued.length > 0 ? [{ kind: 'record', row: { answer: 'queue_dropped', reason, queued: s.queued.length, digest: digestCount(s.queued) } }] : [],
})

const turnStartDelivery = (s: State, o: Options, at: number | undefined): Effect => {
  const items = [...s.held, ...s.queued]
  const full = items.filter(c => c.route !== 'digest')
  const minor = items.filter(c => c.route === 'digest')
  const text = [...(full.length > 0 ? [notes(full, o)] : []), ...(minor.length > 0 ? [digestFor(minor)] : [])].join('\n\n')
  const last = latest(items)
  const found = s.queued.map(c => c.at)
  const oldest = at !== undefined && found.every(t => t !== undefined) ? at - Math.min(...(found as number[])) : undefined
  return {
    kind: 'deliver',
    cardId: last.id,
    delivery: 'append',
    text,
    route: last.route,
    batch: items,
    ...(s.held.length > 0 ? { held: s.held.length } : {}),
    ...(s.queued.length > 0 ? { queued: s.queued.length, digest: digestCount(s.queued), ...(patternCount(s.queued) > 0 ? { pattern: patternCount(s.queued) } : {}), ...(oldest === undefined ? {} : { oldestMs: oldest }) } : {}),
    about: about(last.finding),
  }
}

const checking = (s: State) => s.inFlight || s.requested > 0

export const processGoesOn = (reason: string) => reason === 'clear' || reason === 'resume'

const SESSION_CHANGED = 'session changed'

const leaveSession = (s: State): State => ({ ...s, card: null, deferred: [], held: [], queued: [], carried: null, checkFromOldSession: s.inFlight, busyDropped: 0 })

const queueCheck = (s: State, trigger: Trigger, turnId: string, step: number): Result => ({
  state: { ...s, requested: (s.requestedTurn === turnId ? s.requested : 0) + 1, requestedTurn: turnId },
  effects: [{ kind: 'check', trigger, turnId, step }],
})

const followUp = (s: State, o: Options, paused: boolean): Result => {
  if (s.held.length === 0 || checking(s) || s.turnRunning || s.submitWaiting) return { state: s, effects: [] }
  if (!s.on || paused || !o.autoSend) return { state: { ...s, held: [], deferred: [] }, effects: [] }
  const batch = [...s.deferred, ...s.held]
  if (!hasNow(batch)) return { state: enqueue({ ...s, held: [], deferred: [] }, batch), effects: [] }
  const text = notes(batch, o)
  const last = latest(batch)
  return {
    state: { ...s, held: [], deferred: [], submitWaiting: true, pendingSubmit: text, followups: s.followups + (s.lastTurnWasObserver ? 1 : 0) },
    effects: [{ kind: 'deliver', cardId: last.id, delivery: 'submit', text, route: last.route, held: batch.length, about: about(last.finding) }],
  }
}

const failure = ({ reason, lengths }: ParseFailure): ParseFailure => (lengths ? { reason, lengths } : { reason })

const replied = (s: State, e: Extract<Event, { kind: 'check-replied' }>, o: Options): Result => {
  const finish = (state: State, outcome: string, before: Effect[] = [], detail?: FinishDetail): Result => ({
    state,
    effects: [...before, { kind: 'finish', req: e.req, outcome, ...(detail ? { detail } : {}) }],
  })
  if (!e.reply.isAnswered) {
    const reason = e.reply.reason
    return finish(s, reason === 'nothing-to-fork' || reason === 'empty-reply' ? 'none' : reason.replace('-', '_'))
  }
  if (e.paused) return finish({ ...s, carried: null }, 'paused')
  const { text } = e.reply
  const parsed = parseReply(text, o.fieldMax)
  const reported = parsed.kind === 'finding' ? [parsed.value.finding] : []
  const settle = (state: State): State =>
    state.carried !== null && (e.req.carried !== undefined || isKnown(state.carried.finding, e.seen, e.disputed, reported)) ? { ...state, carried: null } : state
  const isCurrent = !s.ended && s.gen === e.req.gen
  const open = e.req.open
  let state = s
  const effects: Effect[] = []
  if (!s.ended && open !== null && s.card?.id === open.id && isResolved(text)) {
    effects.push({ kind: 'ledger', path: open.ledger, line: 'resolved', finding: open.finding }, { kind: 'record', row: { answer: 'resolved', ...about(open.finding) } }, { kind: 'invalidate' })
    state = { ...undefer(state, open), card: null }
  }
  if (!isCurrent) {
    const carried =
      s.ended || s.checkFromOldSession
        ? null
        : parsed.kind === 'unparsable'
          ? state.carried
          : parsed.kind === 'finding' && !isKnown(parsed.value.finding, e.seen, e.disputed)
            ? parsed.value
            : settle(state).carried
    return finish({ ...state, carried }, 'stale', effects, { held: parsed.kind === 'finding' })
  }
  if (parsed.kind === 'none') return finish(settle(state), 'none', effects)
  if (parsed.kind === 'unparsable') return finish(state, 'parse_failed', effects, failure(parsed))
  if (isKnown(parsed.value.finding, e.seen, e.disputed)) return finish(settle(state), 'deduped', effects)
  return { state: settle(state), effects: [...effects, { kind: 'accept', req: e.req, finding: parsed.value }] }
}

export const step = (s: State, e: Event, o: Options): Result => {
  const none = (state: State = s): Result => ({ state, effects: [] })
  switch (e.kind) {
    case 'session-started':
      return none({ ...s, ended: false, on: true })
    case 'session-changed': {
      const r = dropQueue(s, 'session-change')
      return { state: leaveSession(r.state), effects: r.effects }
    }
    case 'session-ended': {
      const goesOn = processGoesOn(e.reason)
      const r = dropQueue(s, goesOn ? 'session-change' : 'session-end', !e.lowBudget)
      return {
        state: goesOn
          ? { ...leaveSession(r.state), gen: s.gen + 1, requested: 0, requestedTurn: null, oldSessionTurn: s.requested > 0 ? s.requestedTurn : s.oldSessionTurn, submitFromOldSession: s.submitFromOldSession || s.submitWaiting, submitWaiting: false, pendingSubmit: null }
          : { ...r.state, ended: true, on: false },
        effects: r.effects,
      }
    }
    case 'turn-started': {
      if (!e.main) return none()
      const p = s.pendingSubmit
      const matched = s.nextTurnIsObserver || (p !== null && e.text.includes(p))
      const observer = matched || s.submitWaiting
      const sends = s.on && !e.paused && o.autoSend
      const dropped = sends ? null : dropQueue(s, 'paused')
      const state = {
        ...(dropped?.state ?? s),
        gen: s.gen + 1,
        tools: 0,
        lastStep: 0,
        turnRunning: true,
        nextTurnIsObserver: false,
        pendingSubmit: null,
        submitWaiting: false,
        observerTurnId: observer ? e.turnId : null,
        observerTurnMatched: matched,
        held: [],
        queued: [],
        followups: observer ? s.followups : 0,
        requested: 0,
        requestedTurn: null,
      }
      const effects: Effect[] = dropped !== null ? dropped.effects : s.held.length + s.queued.length > 0 ? [turnStartDelivery(s, o, e.at)] : []
      if (matched && (!s.on || e.paused)) effects.push({ kind: 'abort', turnId: e.turnId })
      return { state, effects }
    }
    case 'tool-called':
      return none(e.main ? { ...s, tools: s.tools + 1, changed: s.changed || (o.changeCheck && o.changeTools.includes(e.name)) } : s)
    case 'gate-requested':
      return s.on && o.gateCheck && !e.paused && o.gatePattern.test(e.command) ? { state: s, effects: [{ kind: 'gate-fork', command: e.command }] } : none()
    case 'gate-replied': {
      const times = s.refused[e.command] ?? 0
      const row = { trigger: 'gate', latencyMs: e.latencyMs, usage: e.usage, ...(e.waitMs === undefined ? {} : { waitMs: e.waitMs }), ...(e.pending ? { pending: e.pending } : {}), ...(times > 0 ? { repeat: true } : {}) }
      const parsed = e.reply.isAnswered ? parseReply(e.reply.text, o.fieldMax) : undefined
      if (parsed?.kind === 'finding') {
        const f = parsed.value
        const found = { ...gateFields(f), command: cap(e.command.replace(/\s+/g, ' ').trim(), FIELD_MAX) }
        const refusable = f.urgency !== 'next' && f.urgency !== 'digest' && f.category !== 'harness' && o.routeCeilings[f.category] !== 'band'
        if (o.gateRefusals === 0) return { state: s, effects: [{ kind: 'record', row: { ...row, outcome: 'observed', ...found } }] }
        if (o.deferKinds.includes(f.category)) return { state: s, effects: [{ kind: 'record', row: { ...row, outcome: 'deferred', ...found } }] }
        if (!refusable) return { state: s, effects: [{ kind: 'record', row: { ...row, outcome: 'observed', ...found } }] }
        if (times < o.gateRefusals)
          return {
            state: { ...s, refused: { ...s.refused, [e.command]: times + 1 } },
            effects: [{ kind: 'record', row: { ...row, outcome: 'refused', ...found } }, { kind: 'deny', text: noteFor(f, 'plugin', o.autoNote) }],
          }
      }
      const outcome = !e.reply.isAnswered ? e.reply.reason : parsed?.kind === 'finding' ? 'allowed_after_refusals' : parsed?.kind === 'none' ? 'none' : 'parse_failed'
      return { state: s, effects: [{ kind: 'record', row: { ...row, outcome, ...(parsed?.kind === 'unparsable' ? failure(parsed) : {}) } }] }
    }
    case 'step':
      if (e.main) s = { ...s, lastStep: e.index }
      if (e.main && s.changed) {
        s = { ...s, changed: false }
        if (s.on) return queueCheck(s, 'change', e.turnId, e.index)
      }
      return s.on && o.stepCheck && e.main && isStepCheck(e.index, undefined, o.stepEvery) ? queueCheck(s, 'step', e.turnId, e.index) : none()
    case 'turn-completed': {
      if (!e.main) return none()
      const wasObserver = s.observerTurnId !== null && s.observerTurnId === e.turnId
      let state: State = { ...s, turnRunning: false, lastTurnWasObserver: wasObserver, observerTurnId: null }
      const effects: Effect[] = wasObserver ? [{ kind: 'record', row: { observerTurn: e.turnId, matched: s.observerTurnMatched, durationMs: e.durationMs, usage: e.usage } }] : []
      if (s.on && o.turnEndCheck && !e.isAborted && s.tools > 0) {
        const r = queueCheck(state, 'turn-end', e.turnId, -1)
        state = r.state
        effects.push(...r.effects)
      }
      const batch = state.deferred
      if (batch.length === 0) return { state, effects }
      state = { ...state, deferred: [] }
      if (!s.on || !o.autoSend) return { state, effects }
      if (!hasNow(batch) || s.submitWaiting || (wasObserver && s.followups >= o.followupTurns)) return { state: enqueue(state, batch), effects }
      if (wasObserver || checking(state)) {
        const r = followUp({ ...state, held: [...state.held, ...batch] }, o, false)
        return { state: r.state, effects: [...effects, ...r.effects] }
      }
      const text = notes(batch, o)
      const last = latest(batch)
      effects.push({ kind: 'deliver', cardId: last.id, delivery: 'submit', text, route: last.route, deferred: batch.length, about: about(last.finding) })
      return { state: { ...state, submitWaiting: true, pendingSubmit: text }, effects }
    }
    case 'check-requested': {
      const state = e.turnId === s.requestedTurn ? { ...s, requested: Math.max(0, s.requested - 1) } : s
      if (e.turnId === s.oldSessionTurn) return followUp(state, o, false)
      if (e.failed || e.paused) return followUp(state, o, true)
      if (s.inFlight) return followUp({ ...state, busyDropped: s.busyDropped + 1 }, o, false)
      if (e.skip > 0) {
        const r = followUp(state, o, false)
        return { state: r.state, effects: [...r.effects, { kind: 'store', key: 'skip', value: e.skip - 1 }] }
      }
      const req: CheckRequest = { trigger: e.trigger, turnId: e.turnId, step: e.step, gen: s.gen, open: s.card, ...(s.carried ? { carried: s.carried } : {}), ...(s.busyDropped > 0 ? { busyDropped: s.busyDropped } : {}) }
      return { state: { ...state, inFlight: true, checkFromOldSession: false, busyDropped: 0 }, effects: [{ kind: 'fork', req }] }
    }
    case 'check-replied':
      return replied(s, e, o)
    case 'finding-accepted': {
      if (e.ledger === undefined) return { state: s, effects: [{ kind: 'finish', req: e.req, outcome: 'unsafe_memory_root' }] }
      const source = e.req.source ?? (e.req.trigger === 'turn-end' ? 'turn end' : `${e.req.trigger} ${e.req.step}`)
      const route = routeOf(e.finding, o.routeCeilings)
      const repeat = route === 'digest' && e.finding.category !== 'verification' ? (e.repeat ?? 0) : 0
      const card: Card = { id: s.nextCard, finding: e.finding, ledger: e.ledger, source, route, promptsSurvived: 0, isOpen: false, ...(e.at === undefined ? {} : { at: e.at }), ...(repeat === 1 ? { again: true } : {}) }
      const state: State = { ...s, card, nextCard: s.nextCard + 1 }
      const effects: Effect[] = [{ kind: 'invalidate' }]
      const shown: Effect = { kind: 'finish', req: e.req, outcome: 'shown' }
      const done = (next: State, more: Effect[] = []): Result => ({ state: next, effects: [...effects, ...more, shown] })
      if (!o.autoSend || !s.on || route === 'band' || repeat >= 2) return done(state)
      if (route === 'digest') return done(enqueue(state, [card]))
      const deliver = (delivery: Delivery): Extract<Effect, { kind: 'deliver' }> => ({
        kind: 'deliver',
        cardId: card.id,
        delivery,
        text: noteFor(card.finding, 'plugin', o.autoNote),
        route,
        stepsLate: e.req.step >= 0 && s.turnRunning ? s.lastStep + 1 - e.req.step : undefined,
        about: about(card.finding),
      })
      if (s.turnRunning) return o.deferKinds.includes(e.finding.category) ? done({ ...state, deferred: [...s.deferred, card] }) : done(state, [deliver('append')])
      const capped = s.lastTurnWasObserver && s.followups >= o.followupTurns
      if (route !== 'now' || s.submitWaiting || capped) return done(enqueue(state, [card]))
      if (s.lastTurnWasObserver || s.held.length > 0 || (e.req.trigger === 'harness' && checking(s))) {
        const r = followUp({ ...state, held: [...s.held, card] }, o, false)
        return done(r.state, r.effects)
      }
      const submit = deliver('submit')
      return done({ ...state, submitWaiting: true, pendingSubmit: submit.text }, [submit])
    }
    case 'delivered': {
      const card = s.card?.id === e.cardId ? s.card : null
      const counts = Object.fromEntries((['route', 'stepsLate', 'deferred', 'held', 'queued', 'digest', 'pattern', 'oldestMs'] as const).flatMap(k => (e[k] === undefined ? [] : [[k, e[k]]])))
      if (e.error !== undefined)
        return {
          state:
            e.delivery !== 'submit' || e.error === `dropped: ${SESSION_CHANGED}`
              ? { ...s, card: card === null ? s.card : unqueued(card) }
              : s.submitFromOldSession
                ? { ...s, submitFromOldSession: false }
                : { ...s, submitWaiting: false, pendingSubmit: null, nextTurnIsObserver: false },
          effects: [{ kind: 'record', row: { answer: 'auto_send_failed', delivery: e.delivery, error: e.error, ...counts } }],
        }
      const effects: Effect[] = [{ kind: 'record', row: { answer: 'auto_sent', delivery: e.delivery, chars: e.chars, ...counts, ...e.about } }]
      for (const c of e.batch ?? (card === null ? [] : [card])) effects.push({ kind: 'ledger', path: c.ledger, line: 'auto-sent', finding: c.finding, detail: e.delivery })
      if (card === null) return { state: s, effects }
      effects.push({ kind: 'invalidate' })
      return { state: { ...s, card: { ...card, sent: e.delivery } }, effects }
    }
    case 'check-finished':
      return followUp({ ...s, inFlight: false }, o, e.paused)
    case 'prompt-submitted': {
      if (e.ours && s.submitFromOldSession) return { state: { ...s, submitFromOldSession: false }, effects: [{ kind: 'drop', reason: SESSION_CHANGED }] }
      if (e.ours && s.submitWaiting) return !s.on || e.paused ? { state: { ...s, submitWaiting: false }, effects: [{ kind: 'drop', reason: 'observer off' }] } : none({ ...s, nextTurnIsObserver: true, pendingSubmit: null })
      const card = s.card
      if (card === null || !e.byPerson) return none()
      const survived = { ...card, promptsSurvived: card.promptsSurvived + 1 }
      if (survived.promptsSurvived < o.clearAfterPrompts) return none({ ...s, card: survived })
      if (card.sent !== undefined || card.queued) return { state: { ...s, card: null }, effects: [{ kind: 'invalidate' }] }
      const typedPast = e.typedPast + 1
      return {
        state: { ...s, card: null },
        effects: [
          { kind: 'record', row: { answer: 'ignored', ...about(card.finding) } },
          { kind: 'store', key: 'typedPast', value: typedPast },
          { kind: 'store', key: 'skip', value: checksToSkipAfterIgnored(typedPast, { free: o.ignoredFree, max: o.skipMax }) },
          { kind: 'invalidate' },
        ],
      }
    }
    case 'command': {
      const dropped = e.arg === 'off' ? dropQueue(s, 'off') : { state: s, effects: [] }
      const state = e.arg === 'on' ? { ...s, on: !s.ended } : { ...dropped.state, deferred: [], held: [], carried: null }
      const pause: Effect = { kind: 'store', key: 'paused', value: e.arg === 'off' }
      if (e.arg === 'off' && s.card !== null) {
        const r = answered(state, 'dismissed')
        return { state: r.state, effects: [pause, ...dropped.effects, ...r.effects, dismissedLine(s.card)] }
      }
      return { state, effects: [pause, ...dropped.effects] }
    }
    case 'noted':
      return s.card === null ? none() : answered(s, 'noted', e.ok ? 'observer: noted in the running-retro ledger' : `observer: could not write ${s.card.ledger}`)
    case 'send': {
      if (s.card === null) return none()
      const r = answered(undefer(s, s.card), 'sent')
      return { state: r.state, effects: [{ kind: 'fill', text: noteFor(s.card.finding, 'person', o.sendNote) }, ...r.effects] }
    }
    case 'dispute': {
      if (s.card === null) return none()
      const { finding, ledger } = s.card
      const r = answered(undefer(s, s.card), 'disputed', `observer: disputed; it will not be reported again until ${o.listMax} other ${o.listMax === 1 ? 'finding is' : 'findings are'} disputed`)
      return { state: r.state, effects: [{ kind: 'store', key: 'disputed', value: remember(e.disputed, finding.finding, o.listMax) }, { kind: 'ledger', path: ledger, line: 'disputed', finding }, ...r.effects] }
    }
    case 'why': {
      if (s.card === null) return none()
      const isOpen = !s.card.isOpen
      const opened: Effect[] = isOpen ? [{ kind: 'record', row: { answer: 'why_opened', ...about(s.card.finding) } }] : []
      return { state: { ...s, card: { ...s.card, isOpen } }, effects: [{ kind: 'invalidate' }, ...opened] }
    }
    case 'dismiss': {
      if (s.card === null) return none()
      const asks = s.card.sent === undefined && !s.card.queued
      const r = answered({ ...undefer(s, s.card), ...(asks ? { dismissed: s.card.finding } : {}) }, 'dismissed')
      const ask: Effect[] = asks ? [{ kind: 'after', ms: o.askedMs, event: { kind: 'asked-expired' } }, { kind: 'invalidate' }] : []
      return { state: { ...r.state, asked: asks }, effects: [...r.effects, dismissedLine(s.card), ...ask] }
    }
    case 'not-relevant': {
      const { card } = e
      const remembered: Effect = { kind: 'store', key: 'notRelevant', value: remember(e.notRelevant, card.finding.finding, o.listMax) }
      const shown = s.card?.id === card.id
      if (!shown && ![...s.queued, ...s.held, ...s.deferred].some(c => c.id === card.id)) return { state: s, effects: [remembered] }
      const r = answered({ ...undefer(s, card), card }, 'not_relevant')
      return { state: shown ? r.state : { ...r.state, card: s.card, asked: s.asked }, effects: [remembered, { kind: 'ledger', path: card.ledger, line: 'not-relevant', finding: card.finding }, ...r.effects] }
    }
    case 'asked-expired':
      return { state: { ...s, asked: false }, effects: [{ kind: 'invalidate' }] }
    case 'rate': {
      const effects: Effect[] = []
      let state: State = { ...s, asked: false }
      if (e.answer === 'turned_off') {
        const dropped = dropQueue(state, 'off')
        state = { ...dropped.state, on: false }
        effects.push({ kind: 'toast', text: 'observer: live checks off for this session (/observer on resumes; /observer off pauses every session)' }, ...dropped.effects)
      }
      if (e.answer === 'not_relevant' && s.dismissed !== null) effects.push({ kind: 'store', key: 'notRelevant', value: remember(e.notRelevant, s.dismissed.finding, o.listMax) })
      if (e.answer === 'unclear') effects.push({ kind: 'store', key: 'unclear', value: e.unclear + 1 })
      effects.push({ kind: 'record', row: { answer: e.answer, ...(s.dismissed ? about(s.dismissed) : {}) } }, { kind: 'invalidate' })
      return { state, effects }
    }
  }
}
