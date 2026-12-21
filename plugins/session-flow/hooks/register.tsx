import type { EngineInterface, Register } from 'claude-code'

import { readZone } from './context-zone-reader.js'
import { askedRow, band } from './observer-band.js'
import { type CheckRequest, type Effect, type Event, type Options, type Rate, initial, optionalKinds, processGoesOn, readOptions, shownFields, step } from './observer-machine.js'
import { about, type BatchCall, batchLines, buildPrompt, costLine, detailLines, type Finding, type FinishDetail, isKnown, ledgerHeader, ledgerLine, ledgerSection, remember, ruleKey, summarize, type Trigger } from './observer-live.js'
import { codify, type CodifyRule, commandKey, errorKey, type HarnessEvent, type HarnessFinding, harness, harnessInitial, harnessResume, type HookRun, isCodified, type Platform, type RuleRow, sessionCommand, transcriptScan } from './observer-harness.js'
import { teamLayer } from './observer-team.js'
import { addItems, collisions, PEER_PREFIX, type Peer, peerInitial, peerKey, repoSlug, touched } from './observer-peers.js'

const DAY_MS = 86_400_000
const USAGE = `Usage: /observer [on|off|details|not-relevant]. Bare /observer shows this session's and the last day's checks; details prints the shown finding; not-relevant answers it as the band's Not relevant does.`
const NO_CARD = 'No observer finding is shown.'

const PERSON_ORIGINS = ['composer', 'bridge']
const PLUGIN = 'session-flow'

type Usage = { input_tokens: number; output_tokens: number; cache_read_input_tokens: number; cache_creation_input_tokens: number }
type Call = BatchCall & { settled: Promise<void> }
type GateReply = Extract<Event, { kind: 'gate-replied' }>['reply']

const HOLD_MARGIN_MS = 1_000
const QUEUE_ROW_MIN_MS = 500

const fresh = () => ({ sid: '', dataDir: '', liveFile: '', ledgerDir: '', projectDir: '', repoDir: '', mainDir: '', ghRepo: '', platform: 'unknown' as Platform, icon: '◆', rows: [] as object[], repoGuidance: '', otherRules: undefined as RuleRow[] | undefined, transcript: '', transcriptAt: 0, hookRuns: [] as HookRun[] })
let st = fresh()
let m = initial()
let hs = harnessInitial()
let opts: Options
let me: Peer | undefined
let rejoin = false
let notified: string[] = []
let batch: Call[] = []
let endBatch = () => {}
let batchEnded = new Promise<void>(resolve => (endBatch = resolve))
const newBatch = () => {
  endBatch()
  batchEnded = new Promise<void>(resolve => (endBatch = resolve))
  batch = []
}

const list = async ($: EngineInterface, key: string) => {
  const v = await $.store.get(key)
  return Array.isArray(v) ? (v as string[]) : []
}
const count = async ($: EngineInterface, key: string) => {
  const v = await $.store.get(key)
  return typeof v === 'number' ? v : 0
}
const readOr = async ($: EngineInterface, path: string) => ((await $.fs.exists(path)) ? await $.fs.read(path) : '')
const APPEND = "const fs=require('fs'),p=process.argv[1];fs.mkdirSync(require('path').dirname(p),{recursive:true});fs.appendFileSync(p,fs.readFileSync(0))"
const appendTo = async ($: EngineInterface, path: string, text: string) => {
  const r = await $.process.run(['node', '-e', APPEND, path], { stdin: text, timeoutMs: 10_000 }).catch(() => undefined)
  if (r?.exitCode === 0) return
  const mark = async () => ((await $.fs.exists(path)) ? JSON.stringify(await $.fs.stat(path)) : '')
  for (let tries = 0; tries < 3; tries++) {
    const before = await mark()
    const old = await readOr($, path)
    if ((await mark()) !== before) continue
    await $.fs.write(path, old + text)
    return
  }
  throw new Error(`append failed: ${path} kept changing`)
}
const mainCheckout = async ($: EngineInterface, dir: string) => {
  const r = await $.process.run(['git', 'rev-parse', '--path-format=absolute', '--git-common-dir'], { cwd: dir, timeoutMs: 10_000 }).catch(() => undefined)
  if (r === undefined || r.exitCode !== 0) return undefined
  const common = r.stdout.trim()
  return /[\\/]\.git$/.test(common) ? common.replace(/[\\/]\.git$/, '') : dir
}
const repoRoot = async ($: EngineInterface, dir: string) => {
  const r = await $.process.run(['git', 'rev-parse', '--show-toplevel'], { cwd: dir, timeoutMs: 10_000 }).catch(() => undefined)
  return r?.exitCode === 0 && r.stdout.trim() !== '' ? r.stdout.trim() : dir
}
const originSlug = async ($: EngineInterface, dir: string) => {
  const r = await $.process.run(['git', 'remote', 'get-url', 'origin'], { cwd: dir, timeoutMs: 10_000 }).catch(() => undefined)
  return (r?.exitCode === 0 && repoSlug(r.stdout)) || ''
}
const where = () => ({ repo: st.repoDir, platform: st.platform })

const PRUNE =
  "const fs=require('fs'),path=require('path'),[d,cut]=process.argv.slice(1);for(const n of fs.readdirSync(d)){const p=path.join(d,n);if(/^(live-.*\\.jsonl|observations-.*\\.ndjson|status-.*\\.json|observer-.*\\.(log|lock))$/.test(n)&&fs.statSync(p).mtimeMs<Number(cut))fs.rmSync(p,{force:true})}"
const prune = async ($: EngineInterface, now: number) => {
  if (await $.fs.exists(st.dataDir)) await $.process.run(['node', '-e', PRUNE, st.dataDir, String(now - opts.keepDays * DAY_MS)], { timeoutMs: 10_000 }).catch(() => undefined)
}

const iso = async ($: EngineInterface) => new Date(await $.clock.now()).toISOString()

const ensureMemoryRootIgnored = async ($: EngineInterface) => {
  const root = st.ledgerDir.replace(/[\\/]running-retros$/, '')
  if (await $.fs.exists(`${root}/.git`)) return false
  const gi = `${root}/.gitignore`
  const text = await readOr($, gi)
  if (!text.split(/\r?\n/).some(l => l.trim() === '*' || l.trim() === '**')) await $.fs.write(gi, `${text}${text === '' || text.endsWith('\n') ? '' : '\n'}*\n`)
  return true
}

const sessionLedger = async ($: EngineInterface) => {
  if (!(await $.fs.exists(st.ledgerDir))) return undefined
  const re = new RegExp(`^session_id:\\s*${st.sid.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}\\s*$`, 'm')
  for (const e of [...(await $.fs.list(st.ledgerDir))].sort((a, b) => a.name.localeCompare(b.name))) {
    if (e.kind !== 'file' || !/-running-retro-.*\.md$/.test(e.name)) continue
    const path = `${st.ledgerDir}/${e.name}`
    if (re.test((await $.fs.read(path, { length: 400 })) as string)) return path
  }
  return undefined
}

const writeFinding = async ($: EngineInterface, at: string, trigger: Trigger, turnId: string, step: number, f: Finding) => {
  if (!(await ensureMemoryRootIgnored($))) return undefined
  const section = ledgerSection(at, trigger, turnId, step, f)
  const found = await sessionLedger($)
  if (found !== undefined) {
    await appendTo($, found, section)
    return found
  }
  const path = `${st.ledgerDir}/${at.replace(/[-:]/g, '').replace(/\.\d+Z$/, 'Z')}-running-retro-session.md`
  await $.fs.write(path, ledgerHeader(st.sid) + section)
  return path
}

const record = async ($: EngineInterface, row: object, file = st.liveFile) => {
  if (file === st.liveFile) st.rows.push(row)
  if (file !== '') await appendTo($, file, `${JSON.stringify(row)}\n`)
}

const parseRows = (text: string) =>
  text.split('\n').flatMap(l => {
    try {
      return l.trim() === '' ? [] : [JSON.parse(l) as object]
    } catch {
      return []
    }
  })

const lastDayRows = async ($: EngineInterface) => {
  if (!(await $.fs.exists(st.dataDir))) return []
  const since = (await $.clock.now()) - DAY_MS
  const files = (await $.fs.list(st.dataDir)).filter(e => e.kind === 'file' && /^live-.*\.jsonl$/.test(e.name) && e.mtimeMs >= since)
  const rows = (await Promise.all(files.map(async e => parseRows((await $.fs.read(`${st.dataDir}/${e.name}`)) as string)))).flat()
  return rows.filter(r => Date.parse(String((r as { at?: string }).at)) >= since)
}

const accept = async ($: EngineInterface, req: CheckRequest, finding: Finding) => {
  const f = await redacted($, finding)
  if (f.fix?.route === 'session' && f.fix.command === '')
    f.fix = { ...f.fix, command: sessionCommand(where(), f.finding, `An observer in another session found: ${f.finding} Rule: ${f.rule} Evidence: ${f.evidence} Check whether it still holds and fix it.`) }
  const ledger = await writeFinding($, await iso($), req.trigger, req.turnId, req.step, f)
  await $.store.set('seen', remember(await list($, 'seen'), f.finding, opts.listMax))
  const key = ruleKey(f)
  const repeat = (st.rows as { outcome?: string; ruleKey?: string; route?: string }[]).filter(r => r.outcome === 'shown' && r.ruleKey === key && r.route === 'digest').length
  return run($, { kind: 'finding-accepted', req, finding: f, ledger, at: await $.clock.now(), repeat })
}

const perform = async ($: EngineInterface, fx: Effect): Promise<string | undefined> => {
  switch (fx.kind) {
    case 'check':
      void runCheck($, fx.trigger, fx.turnId, fx.step)
      return undefined
    case 'fork':
      return undefined
    case 'accept':
      return accept($, fx.req, fx.finding)
    case 'finish':
      return fx.outcome
    case 'store':
      await $.store.set(fx.key, fx.value)
      return undefined
    case 'record':
      await record($, { at: await iso($), ...fx.row }).catch(() => undefined)
      return undefined
    case 'ledger':
      await appendTo($, fx.path, ledgerLine(fx.line, await iso($), fx.finding, fx.detail)).catch(() => undefined)
      return undefined
    case 'deliver':
      await deliver($, fx)
      return undefined
    case 'drop':
      return undefined
    case 'gate-fork':
    case 'deny':
      return undefined
    case 'abort':
      await $.turn.abort({ turnId: fx.turnId }).catch(() => undefined)
      return undefined
    case 'toast':
      $.ui.toast(fx.text)
      return undefined
    case 'fill':
      await $.prompt.fill({ text: fx.text, mode: 'append' })
      return undefined
    case 'after':
      $.clock.after(fx.ms, () => void run($, fx.event))
      return undefined
    case 'invalidate':
      $.ui.invalidate('ui.render')
      return undefined
  }
}

const dispatch = async ($: EngineInterface, e: Event) => {
  const r = step(m, e, opts)
  m = r.state
  let outcome: string | undefined
  for (const fx of r.effects) outcome = (await perform($, fx)) ?? outcome
  return { outcome, effects: r.effects }
}
const run = async ($: EngineInterface, e: Event) => (await dispatch($, e)).outcome

const deliver = async ($: EngineInterface, fx: Extract<Effect, { kind: 'deliver' }>) => {
  const done = (error?: string) => run($, { ...fx, kind: 'delivered', chars: fx.text.length, error })
  if (fx.delivery === 'submit') {
    void $.prompt.submit({ text: fx.text }).then(
      r => done('drop' in r && r.drop !== undefined ? `dropped: ${r.drop}` : undefined),
      err => done(String(err)),
    )
    return
  }
  const r = await $.session.append({ message: { type: 'user', content: [{ type: 'text', text: fx.text }] } }).catch((err: unknown) => ({ deny: String(err) }))
  await done(r.deny === undefined ? undefined : String(r.deny))
}

const gate = async ($: EngineInterface, command: string, siblings: readonly Call[], holdMs: number) => {
  const { effects } = await dispatch($, { kind: 'gate-requested', command, paused: Object.is(await $.store.get('paused'), true) })
  if (!effects.some(fx => fx.kind === 'gate-fork')) return undefined
  const runGate = async (holdLimitMs?: number) => {
    let sessionId = st.sid
    let liveFile = st.liveFile
    try {
      await syncSession($)
      sessionId = st.sid
      liveFile = st.liveFile
      let started = await $.clock.now()
      const after = (ms: number) => new Promise<'timeout'>(resolve => $.clock.after(ms, () => resolve('timeout')))
      const deadline = holdLimitMs === undefined ? undefined : after(opts.gateTimeoutMs)
      const named = await $.session.redact(command)
      const replied = async (reply: GateReply, extra: { usage?: object; waitMs?: number; pending?: number } = {}) => {
        const e: Event = { kind: 'gate-replied', command: named, reply, latencyMs: (await $.clock.now()) - started, ...extra }
        if (opts.gateRefusals > 0 || st.sid === sessionId) return dispatch($, e)
        for (const fx of step(m, e, opts).effects) if (fx.kind === 'record') await record($, { at: await iso($), ...fx.row }, liveFile).catch(() => undefined)
        return undefined
      }
      const running = siblings.filter(c => c.status === 'pending')
      let waitMs: number | undefined
      if (running.length > 0) {
        const all = Promise.all(running.map(c => c.settled))
        const settled = await (holdLimitMs === undefined ? all : Promise.race([all, after(holdLimitMs)]))
        const waited = await $.clock.now()
        waitMs = waited - started
        started = waited
        const pending = siblings.filter(c => c.status === 'pending').length
        if (settled === 'timeout' || pending > 0) return await replied({ isAnswered: false, reason: 'timeout' }, { waitMs, pending })
        if (!step(m, { kind: 'gate-requested', command, paused: Object.is(await $.store.get('paused'), true) }, opts).effects.some(fx => fx.kind === 'gate-fork')) return undefined
      }
      const [seen, disputed, notRelevant, unclear] = [await list($, 'seen'), await list($, 'disputed'), await list($, 'notRelevant'), (await count($, 'unclear')) > 0]
      const prompt = buildPrompt(seen, disputed, undefined, notRelevant, unclear, {
        autoSend: true,
        kinds: optionalKinds(opts),
        guidance: opts.guidance,
        repoGuidance: st.repoGuidance,
        guidanceMax: opts.guidanceMax,
        fieldMax: opts.fieldMax,
        override: opts.checkPrompt,
        heldCommand: command,
        batch: batchLines(siblings),
        commandRan: holdLimitMs === undefined,
      })
      const r = await Promise.race([$.model.fork({ prompt }), deadline ?? after(opts.gateTimeoutMs)]).catch(() => 'error' as const)
      const reply = r === 'timeout' || r === 'error' ? { isAnswered: false as const, reason: r } : r.isAnswered ? { isAnswered: true as const, text: await $.session.redact(r.text) } : { isAnswered: false as const, reason: 'error' as const }
      return await replied(reply, { usage: typeof r === 'object' && r.isAnswered ? r.usage : undefined, waitMs })
    } catch {
      const at = await iso($).catch(() => new Date().toISOString())
      await record($, { at, trigger: 'gate', latencyMs: 0, outcome: 'error' }, liveFile).catch(() => undefined)
      return undefined
    }
  }
  if (opts.gateRefusals === 0) {
    void runGate().catch(() => undefined)
    return undefined
  }
  const done = await runGate(Math.max(0, Math.min(opts.gateTimeoutMs, holdMs)))
  const deny = done?.effects.find(fx => fx.kind === 'deny')
  return deny?.kind === 'deny' ? deny.text : undefined
}

const syncSession = async ($: EngineInterface) => {
  const sid = await $.session.id()
  if (sid === st.sid) return
  await run($, { kind: 'session-changed' })
  st.sid = sid
  st.liveFile = `${st.dataDir}/live-${sid}.jsonl`
  st.otherRules = undefined
  if (me !== undefined || rejoin) {
    rejoin = false
    await join($, me?.sessionId)
  }
  const rates = hs.rates
  hs = harnessInitial()
  st.rows = parseRows(await readOr($, st.liveFile))
  const resumed = harnessResume(st.rows)
  hs = { ...resumed, rates: { ...rates, ...resumed.rates } }
}

const checkState = async ($: EngineInterface) => {
  await syncSession($)
  return { paused: Object.is(await $.store.get('paused'), true), skip: await count($, 'skip') }
}

const redacted = async ($: EngineInterface, f: Finding): Promise<Finding> => ({
  ...f,
  finding: await $.session.redact(f.finding),
  rule: await $.session.redact(f.rule),
  evidence: await $.session.redact(f.evidence),
  ...(f.source === undefined ? {} : { source: await $.session.redact(f.source) }),
})

const runCheck = async ($: EngineInterface, trigger: Trigger, turnId: string, stepIndex: number) => {
  const now = await checkState($).catch(() => ({ paused: true, skip: 0, failed: true }))
  const { effects } = await dispatch($, { kind: 'check-requested', trigger, turnId, step: stepIndex, ...now })
  const fork = effects.find(fx => fx.kind === 'fork')
  if (fork?.kind !== 'fork') return
  const { req } = fork
  const { carried: stale, ...unquoted } = req
  let started = 0
  let outcome = 'error'
  let usage: Usage | undefined
  let detail: FinishDetail | undefined
  let shown: (ReturnType<typeof about> & ReturnType<typeof shownFields> & { rule: string }) | undefined
  let carried: Finding | undefined
  try {
    started = await $.clock.now()
    const [seen, disputed, notRelevant] = [await list($, 'seen'), await list($, 'disputed'), await list($, 'notRelevant')]
    carried = stale && (await redacted($, stale).catch(() => undefined))
    const extra = { autoSend: opts.autoSend, kinds: optionalKinds(opts), guidance: opts.guidance, repoGuidance: st.repoGuidance, guidanceMax: opts.guidanceMax, fieldMax: opts.fieldMax, override: opts.checkPrompt, carried }
    const r = await $.model.fork({ prompt: buildPrompt(seen, disputed, req.open?.finding.finding, notRelevant, (await count($, 'unclear')) > 0, extra) })
    if (r.isAnswered) usage = r.usage
    const reply = r.isAnswered ? { isAnswered: true as const, text: r.text } : { isAnswered: false as const, reason: String(r.reason) }
    const done = await dispatch($, { kind: 'check-replied', req: carried ? req : unquoted, reply, paused: Object.is(await $.store.get('paused'), true), seen, disputed })
    outcome = done.outcome ?? 'error'
    const fin = done.effects.find(fx => fx.kind === 'finish')
    if (fin?.kind === 'finish') detail = fin.detail
    const acc = done.effects.find(fx => fx.kind === 'accept')
    if (outcome === 'shown' && acc?.kind === 'accept') {
      const f = await redacted($, acc.finding)
      shown = { ...about(f), rule: f.rule, ...shownFields(f, opts.routeCeilings) }
    }
  } catch {
    outcome = 'error'
  } finally {
    const paused = await $.store.get('paused').then(v => Object.is(v, true), () => true)
    await dispatch($, { kind: 'check-finished', paused }).catch(() => undefined)
    const latencyMs = (await $.clock.now()) - started
    await record($, { at: await iso($), trigger, turnId, step: stepIndex, outcome, latencyMs, usage, ...(req.busyDropped ? { busyDropped: req.busyDropped } : {}), ...detail, ...shown, ...(stale ? { carried: carried !== undefined } : {}) }).catch(() => undefined)
  }
  if (shown !== undefined) await codifyCheck($, { rule: shown.rule, key: shown.ruleKey, source: shown.source }).catch(() => undefined)
}

const runHarness = async ($: EngineInterface, e: HarnessEvent) => {
  if (st.dataDir !== '') await syncSession($)
  const r = harness(hs, e, opts, where())
  hs = r.state
  for (const row of r.rows) await record($, { at: await iso($), ...row }).catch(() => undefined)
  await report($, r.findings)
}

const report = async ($: EngineInterface, found: readonly HarnessFinding[]) => {
  if (found.length === 0 || !m.on || Object.is(await $.store.get('paused'), true)) return
  const [seen, disputed, notRelevant] = [await list($, 'seen'), await list($, 'disputed'), await list($, 'notRelevant')]
  for (const { check, finding } of found) {
    const perSession = check === 'context' || check === 'rate-limit' || check === 'loop' || check === 'collision'
    if (isKnown(finding.finding, ...(perSession ? [] : [seen]), disputed, notRelevant)) continue
    await accept($, { trigger: 'harness', turnId: '', step: -1, gen: m.gen, open: null, source: check }, finding).catch(() => undefined)
  }
}

const registerCommand = ($: EngineInterface) =>
  $.command.register({ name: 'observer', description: 'Session observer: show its checks and token use, or turn its live checks on or off on this machine' })

const join = async ($: EngineInterface, old?: string) => {
  if (old !== undefined) await $.store.delete(peerKey(old)).catch(() => undefined)
  me = peerInitial(st.sid, st.repoDir, st.projectDir, await $.clock.now())
  notified = []
  await $.store.set(peerKey(st.sid), me)
}

const checkPeers = async ($: EngineInterface, tool: string, input: Readonly<Record<string, unknown>>) => {
  await syncSession($)
  if (me === undefined) return
  const now = await $.clock.now()
  const items = touched(tool, input, st.ghRepo || st.mainDir)
  if (items.length > 0) {
    me = addItems(me, items, now)
    await $.store.set(peerKey(me.sessionId), me)
  }
  if (me.files.length + me.branches.length + me.prs.length + me.issues.length === 0) return
  if (!m.on || Object.is(await $.store.get('paused'), true)) return
  const keys = (await $.store.keys()).filter(k => k.startsWith(PEER_PREFIX) && k !== peerKey(me!.sessionId))
  const records = await Promise.all(keys.map(async key => ({ key, value: await $.store.get(key) })))
  const r = collisions(me, records, now, notified)
  notified = r.notified
  for (const key of r.stale) await $.store.delete(key).catch(() => undefined)
  await report($, r.findings.map(finding => ({ check: 'collision' as const, finding })))
}

const otherRules = async ($: EngineInterface) => {
  if (st.otherRules !== undefined) return st.otherRules
  const mine = `live-${st.sid}.jsonl`
  const files = (await $.fs.list(st.dataDir)).filter(e => e.kind === 'file' && /^live-.*\.jsonl$/.test(e.name) && e.name !== mine)
  st.otherRules = (await Promise.all(files.map(async e => parseRows((await $.fs.read(`${st.dataDir}/${e.name}`)) as string).map(r => ({ ...(r as RuleRow), sid: e.name }))))).flat()
  return st.otherRules
}

const codifyCheck = async ($: EngineInterface, rule: CodifyRule) => {
  if (!opts.harnessCheck || opts.codifyThreshold < 1 || !m.on || Object.is(await $.store.get('paused'), true)) return
  const done = await list($, 'codified')
  if (isCodified(done, rule.key, rule.rule)) return
  const rows = [...(await otherRules($)), ...st.rows.map(r => ({ ...(r as RuleRow), sid: st.sid }))]
  const f = codify(rows, rule, opts.codifyThreshold, where())
  if (f === undefined) return
  await $.store.set('codified', remember(done, rule.key, opts.listMax))
  await record($, { at: await iso($), harness: 'codify', subject: f.finding.evidence })
  await accept($, { trigger: 'harness', turnId: '', step: -1, gen: m.gen, open: null, source: 'codify' }, f.finding)
}

const readTeam = async ($: EngineInterface, env: Record<string, string>, user: Readonly<Record<string, unknown>>) => {
  if (!env.CLAUDE_PLUGIN_ROOT) return
  const r = await $.process.run(['node', `${env.CLAUDE_PLUGIN_ROOT}/lib/observer-team.mjs`], { cwd: st.projectDir, env, timeoutMs: 30_000 }).catch(() => undefined)
  if (r?.exitCode !== 0) return
  const team = teamLayer(r.stdout)
  for (const note of team.notes) await record($, { at: await iso($), answer: 'team_unread', note }).catch(() => undefined)
  for (const key of team.rejected) await record($, { at: await iso($), answer: 'option_invalid', key }).catch(() => undefined)
  opts = readOptions({ ...user, ...team.raw }).options
  st.repoGuidance = team.guidance
}

const transcriptTail = async ($: EngineInterface) => {
  const path = (await $.session.info()).transcriptPath
  if (!path) return undefined
  if (path !== st.transcript) Object.assign(st, { transcriptAt: 0, hookRuns: [] })
  st.transcript = path
  const { size } = await $.fs.stat(path)
  if (size < st.transcriptAt) Object.assign(st, { transcriptAt: 0, hookRuns: [] })
  const { id, runs, at } = await transcriptScan(async (offset, length) => (await $.fs.read(path, { offset, length })) as string, st.transcriptAt, size)
  st.transcriptAt = at
  st.hookRuns.push(...runs)
  return id
}

export const register: Register = (on, options) => {
  st = fresh()
  m = initial()
  hs = harnessInitial()
  me = undefined
  rejoin = false
  notified = []
  newBatch()
  if (!Object.is(options.observer_enabled, true)) return
  const read = readOptions(options)
  opts = read.options

  on('session.start', async ($, e, next) => {
    const result = await next(e)
    if (!e.isInteractive || (await $.env.get('SESSION_FLOW_OBSERVER_ANALYSIS'))) return result
    const env = await $.process.hookEnv()
    if (!env.CLAUDE_PLUGIN_DATA) return result
    st.dataDir = `${env.CLAUDE_PLUGIN_DATA}/session-flow-observer`
    st.projectDir = env.CLAUDE_PROJECT_DIR || e.cwd
    st.repoDir = await repoRoot($, st.projectDir)
    if (opts.harnessCheck) st.platform = (await $.session.info().catch(() => undefined))?.platform ?? 'unknown'
    st.sid = ''
    await syncSession($)
    const checkout = await mainCheckout($, st.projectDir)
    st.mainDir = checkout ?? st.projectDir
    st.ledgerDir = `${checkout === undefined ? `${env.CLAUDE_PLUGIN_DATA}/artifacts` : `${checkout}/.work`}/running-retros`
    if (opts.collisionCheck) {
      st.ghRepo = await originSlug($, st.mainDir)
      await join($)
    }
    void prune($, await $.clock.now())
    st.icon = (await $.env.get('TERM')) === 'dumb' ? '*' : '◆'
    void readTeam($, env, options).catch(() => undefined)
    await run($, { kind: 'session-started' })
    for (const key of read.invalid) await record($, { at: await iso($), answer: 'option_invalid', key }).catch(() => undefined)
    await registerCommand($)
    return result
  }).catch(($, e, next) => next(e))

  on('command.run', { command: 'observer' }, async ($, e) => {
    const arg = e.args.trim().toLowerCase()
    if (arg === 'off' || arg === 'on') {
      await run($, { kind: 'command', arg })
      return { text: arg === 'off' ? 'Live checks paused on this machine until /observer on. The catch-up for ended sessions still runs.' : 'Live checks on.' }
    }
    if (arg === 'details') return { text: m.card === null ? NO_CARD : detailLines(m.card.finding).join('\n') }
    if (arg === 'not-relevant') {
      const card = m.card
      if (card === null) return { text: NO_CARD }
      await run($, { kind: 'not-relevant', card, notRelevant: await list($, 'notRelevant') })
      return { text: 'Marked not relevant; later checks will not report it or faults like it.' }
    }
    if (arg !== '') return { text: USAGE }
    const paused = Object.is(await $.store.get('paused'), true)
    return {
      text: [
        `live checks: ${paused ? 'paused (/observer on)' : 'on'}; step ${opts.stepCheck ? 'on' : 'off'}, turn end ${opts.turnEndCheck ? 'on' : 'off'}, harness ${opts.harnessCheck ? 'on' : 'off'}`,
        '',
        'This session:',
        summarize(st.rows),
        '',
        'Last 24 hours, all sessions:',
        summarize(await lastDayRows($)),
      ].join('\n'),
    }
  })

  on('session.end', async ($, e, next) => {
    await run($, { kind: 'session-ended', reason: e.reason, lowBudget: next.budget.remainingMs < QUEUE_ROW_MIN_MS })
    if (me !== undefined) await $.store.delete(peerKey(me.sessionId)).catch(() => undefined)
    rejoin = me !== undefined && processGoesOn(e.reason)
    me = undefined
    const result = await next(e)
    if (processGoesOn(e.reason) && st.dataDir !== '') await registerCommand($).catch(() => undefined)
    return result
  })

  on('turn.start', async ($, e, next) => {
    await run($, { kind: 'turn-started', main: e.agentId === undefined, turnId: e.turnId, text: e.text ?? '', paused: Object.is(await $.store.get('paused'), true), at: await $.clock.now() })
    if (e.agentId === undefined && opts.harnessCheck) await runHarness($, { kind: 'turn-started', at: await $.clock.now() })
    return next(e)
  })

  on('tool.call', async ($, e, next) => {
    const main = e.agentId === undefined
    await run($, { kind: 'tool-called', main, name: e.tool })
    const command = (e as { command?: unknown }).command
    let settle = () => {}
    const own: Call = { name: e.tool, input: e, status: 'pending', settled: new Promise<void>(resolve => ((settle = resolve), void batchEnded.then(resolve))) }
    const end = (status: Call['status']) => {
      own.status = status
      settle()
    }
    if (main) batch = [...batch, own]
    try {
      if (main && (me !== undefined || rejoin)) await checkPeers($, e.tool, e as unknown as Record<string, unknown>).catch(() => undefined)
      if (main && e.tool === 'Bash' && typeof command === 'string') {
        const deny = await gate($, command.trim(), batch.filter(c => c !== own), next.budget.remainingMs - HOLD_MARGIN_MS)
        if (deny !== undefined) {
          end('failed')
          return { deny }
        }
      }
      const result = await next(e)
      end('deny' in result || ('isError' in result && Object.is(result.isError, true)) ? 'failed' : 'ok')
      return result
    } finally {
      if (own.status === 'pending') end('failed')
    }
  }).catch(($, e, next) => next(e))

  on('turn.step', async function* ($, e, next) {
    await run($, { kind: 'step', main: e.agentId === undefined, turnId: e.turnId, index: e.index })
    if (e.agentId === undefined && opts.harnessCheck) await runHarness($, { kind: 'step', at: await $.clock.now() })
    if (e.agentId === undefined) newBatch()
    return yield* next(e)
  })

  on('turn.complete', async ($, e, next) => {
    await run($, { kind: 'turn-completed', main: e.agentId === undefined, turnId: e.turnId, isAborted: e.isAborted, durationMs: e.durationMs, usage: e.usage })
    if (e.agentId === undefined) newBatch()
    if (e.agentId === undefined && opts.harnessCheck) {
      await runHarness($, { kind: 'turn-completed', at: await $.clock.now(), usage: e.usage })
      await runHarness($, { kind: 'account', id: await transcriptTail($).catch(() => undefined) })
      await runHarness($, { kind: 'hook-runs', runs: st.hookRuns })
    }
    return next(e)
  })

  if (opts.harnessCheck) {
    on('tool.run', async ($, e, next) => {
      if (e.agentId !== undefined) return next(e)
      const started = await $.clock.now()
      const result = await next(e)
      const command = (e as { command?: unknown }).command
      const key = commandKey(e.tool, typeof command === 'string' ? command : undefined)
      const error = 'isError' in result && Object.is(result.isError, true) ? errorKey(typeof result.text === 'string' ? result.text : '') : undefined
      void $.clock
        .now()
        .then(end => runHarness($, { kind: 'tool-ran', key, ms: end - started, error }))
        .catch(() => undefined)
      return result
    })

    on('session.measure', async ($, e, next) => {
      const result = await next(e)
      const z = await readZone($, await $.session.id(), await $.clock.now()).catch(() => undefined)
      const context = z && { zone: z.zone, rank: z.rank, used_percentage: z.used_percentage, basis_source: z.basis_source, bands: z.bands }
      await runHarness($, { kind: 'measured', tokens: e.context.tokens, context, rateLimits: e.rateLimits })
      return result
    }).catch(($, e, next) => next(e))

    on('session.compact', async ($, e, next) => {
      await runHarness($, { kind: 'compacted' })
      return next(e)
    }).catch(($, e, next) => next(e))
  }

  on('prompt.submit', async ($, e, next) => {
    const ours = e.origin.kind === 'plugin' && e.origin.name === PLUGIN
    const { effects } = await dispatch($, {
      kind: 'prompt-submitted',
      byPerson: PERSON_ORIGINS.includes(e.origin.kind),
      ours,
      paused: ours && Object.is(await $.store.get('paused'), true),
      typedPast: await count($, 'typedPast'),
    })
    const drop = effects.find(fx => fx.kind === 'drop')
    return drop?.kind === 'drop' ? { drop: drop.reason } : next(e)
  }).catch(($, e, next) => next(e))

  on('ui.render', { component: 'AbovePrompt' }, async ($, e, next) => {
    const theirs = await next(e)
    const card = m.card
    if (e.props.hasSurvey || (card === null && !m.asked)) return theirs
    const ui = $.ui.resolve(e)
    const { Box } = ui
    if (card === null) {
      const rate = (answer: Rate) => async () => {
        await run($, { kind: 'rate', answer, notRelevant: await list($, 'notRelevant'), unclear: await count($, 'unclear') })
      }
      return (
        <Box flexDirection="column" marginTop={1}>
          {askedRow(ui, st.icon, { helpful: rate('helpful'), notRelevant: rate('not_relevant'), unclear: rate('unclear'), turnOff: rate('turned_off'), close: rate('closed') })}
          {theirs}
        </Box>
      )
    }
    const f = card.finding
    return (
      <Box flexDirection="column" marginTop={1}>
        {band(ui, st.icon, card, costLine(st.rows), {
          noted: async () => {
            const ok = await appendTo($, card.ledger, ledgerLine('confirmed', await iso($), f)).then(() => true, () => false)
            await run($, { kind: 'noted', ok })
          },
          send: () => run($, { kind: 'send' }),
          dispute: async () => run($, { kind: 'dispute', disputed: await list($, 'disputed') }),
          why: () => void run($, { kind: 'why' }),
          dismiss: () => run($, { kind: 'dismiss' }),
          notRelevant: async () => run($, { kind: 'not-relevant', card, notRelevant: await list($, 'notRelevant') }),
        })}
        {theirs}
      </Box>
    )
  }).catch(($, e, next) => next(e))
}
