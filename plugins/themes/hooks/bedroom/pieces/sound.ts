import type { Child, EngineInterface } from 'claude-code'
import { heldGeneration, minuteOfHalfDay, nowMs } from '../core/clock.js'
import { ctxOf } from '../core/context.js'
import type { Ctx, On, Piece, Switch } from '../core/piece.js'
import { objectsOn, volumeOf, type Saved } from '../core/saved.js'
import { APP_EASE_MS, SCREEN_TAKEN_MS, TAKEN_MS, forcedStrikeAt, scheduledEventShows, strike } from '../core/schedule.js'
import { isModEnabled } from '../core/settings.js'
import { BUILT, WITHOUT } from '../core/signals.gen.js'
import { flush, messageOf } from '../core/telemetry.js'
import { isDirection, worldMove } from '../core/values.js'
import { KINDS, OBJECTS, PURR, SILENCE, chosen, chosenName, lengthOf, namesOf, shotsOf, type Kind } from './sound-bank.js'
import { PING_MS, QUIET_MS, lineOf, linesOf, mixerScript, powershellArgv, type MixerCommand, type MixerLine, type MixerVoice } from './sound-mixer.js'
import { START_FADE_MS, HURRIED_MS, SUN_FADE_MS, type Sky, DUSK, EVENING, NOON, bedOf, levelOf, EVENING_FADE_MS, eveningOf, afternoonOf, shownOf } from './sound-beds.js'

export const gainOf = (volume: number): number => (Math.min(100, Math.max(0, volume)) / 100) ** 2

export const OBJECT_GAIN = 0.7
export const OFF_FADE_MS = 150
export const LEVEL_FADE_MS = 400
export const PICK_FADE_MS = 2000

export const PLAYERS = ['powershell.exe', 'ffplay', 'paplay', 'aplay'] as const
export type PlayerName = (typeof PLAYERS)[number]

export function argvOf(name: Exclude<PlayerName, 'powershell.exe'>, file: string, gain: number, loop: boolean): string[] {
  if (name === 'ffplay') return [name, '-nodisp', '-autoexit', '-loglevel', 'quiet', '-stats', '-volume', String(Math.round(gain * 100)), ...(loop ? ['-loop', '0'] : []), file]
  if (name === 'paplay') return [name, '--verbose', `--volume=${Math.round(gain * 65536)}`, file]
  return [name, '-V', 'mono', file]
}

export function commandLineOf(command: string, file: string, gain = 1): string[] {
  const words = command.trim().split(/\s+/)
  const filled = words.map(word => word.replaceAll('{file}', file).replaceAll('{volume}', String(Math.round(gain * 100))))
  return words.some(word => word.includes('{file}')) ? filled : [...filled, file]
}

type Player =
  | { kind: 'mixer'; name: string; root: string }
  | { kind: 'engine'; name: string }
  | { kind: 'spawn'; name: string; argv: (file: string, gain: number, loop: boolean) => string[]; loops: boolean }

const THUNDERS = BUILT.includes('weather') && !WITHOUT.includes('weather.lightning')

let finding: Promise<Player | undefined> | undefined
let failure: string | undefined

async function onPath($: EngineInterface, dirs: readonly string[], name: string): Promise<boolean> {
  for (const dir of dirs) if (await $.fs.exists(`${dir.replace(/\/$/, '')}/${name}`)) return true
  return false
}

async function windowsPathOf($: EngineInterface, folder: string, platform: string | undefined, dirs: readonly string[]): Promise<string | undefined> {
  if (platform === 'windows') return folder.replaceAll('/', '\\')
  if (platform !== 'wsl' || !(await onPath($, dirs, 'wslpath'))) return undefined
  const converted = await $.process.run(['wslpath', '-w', folder])
  const windows = converted.stdout.trim()
  return converted.exitCode === 0 && windows !== '' ? windows : undefined
}

async function find($: EngineInterface): Promise<Player | undefined> {
  const { platform } = await $.session.info()
  if (platform === 'macos') return { kind: 'engine', name: 'the engine (afplay)' }
  const folder = `${$.plugin.root}/sounds/bedroom`
  const command = ctxOf($).setting('soundPlayer').trim()
  if (command !== '') return { kind: 'spawn', name: command.split(/\s+/)[0] ?? command, argv: (file, gain) => commandLineOf(command, `${folder}/${file}`, gain), loops: false }
  const dirs = ((await $.env.get('PATH')) ?? '').split(platform === 'windows' ? ';' : ':').filter(dir => dir !== '')
  for (const name of PLAYERS) {
    if (!(await onPath($, dirs, name))) continue
    if (name !== 'powershell.exe') return { kind: 'spawn', name, argv: (file, gain, loop) => argvOf(name, `${folder}/${file}`, gain, loop), loops: name === 'ffplay' }
    const root = await windowsPathOf($, folder, platform, dirs)
    if (root !== undefined) return { kind: 'mixer', name: 'the Windows mixer (powershell.exe)', root }
  }
  return undefined
}

function lookAgain($: EngineInterface): Promise<Player | undefined> {
  failure = undefined
  finding = find($).catch(error => {
    fail($, `looking for a player failed: ${messageOf(error)}`)
    return undefined
  })
  return finding
}

function fail($: EngineInterface, why: string, retry = false): void {
  if (failure !== undefined) return
  failure = why
  retryAt = retry ? nowMs() + RETRY_MS : undefined
  ctxOf($).note(`sound: ${why}; ${retry ? `the mixer starts again in ${RETRY_MS / 1000} s` : 'nothing plays until /bedroom sound on'}`)
  flush($)
  silence($, 0)
}
export const RETRY_MS = 10_000
let retryAt: number | undefined

async function ready($: EngineInterface): Promise<Player | undefined> {
  if (failure !== undefined && retryAt !== undefined && (await $.clock.now()) >= retryAt) {
    failure = undefined
    retryAt = undefined
  }
  if (!ctxOf($).setting('sound') || failure !== undefined) return undefined
  const player = await (finding ?? lookAgain($))
  if (player === undefined) fail($, 'no player was found')
  return failure === undefined ? player : undefined
}

type Play = { stopped: boolean; end?: () => void }
const stopPlay = (play: Play): void => {
  play.stopped = true
  play.end?.()
}

type Mixer = {
  seq: number
  token?: Child
  queued: string[]
  sending: boolean
  close?: () => void
  heard: number
  pid?: number
  heardAt: number
  answered: boolean
  asked?: { seq: number; answer: (voices: MixerVoice[]) => void }
}
let lastFailed: { name: string; text: string; at: number } | undefined
export const VOICES_WAIT_MS = 800
export const SILENT_MS = 10_000
type Out = { player: Player; isDone: boolean; mixer?: Mixer; bedPlay?: Play; shots: Set<Play> }
let out: Out | undefined
type Bed = { file: string | undefined; sky: Sky; gain: number; level: number; settledAt: number; aim?: number; evening?: string }
let bed: Bed | undefined

export const COPY = Date.now()
export const HANDOVER_MS = 1000
let claimedAt: number | undefined
async function holdsPlayer($: EngineInterface, now: number): Promise<boolean> {
  const { value } = await $.state.get({ plugin: 'themes', key: 'bedroom-mixer' })
  if (value === COPY) return claimedAt === undefined || now - claimedAt >= HANDOVER_MS
  if (value !== undefined && value > COPY) return false
  claimedAt = value === undefined ? undefined : now
  await $.state.set({ plugin: 'themes', key: 'bedroom-mixer' }, COPY)
  return claimedAt === undefined
}
async function newerHolds($: EngineInterface): Promise<boolean> {
  const { value } = await $.state.get({ plugin: 'themes', key: 'bedroom-mixer' })
  return value !== undefined && value > COPY
}

let away = false
const isStopped = (): boolean => away || failure !== undefined

const LATENCY_NOTES = 3

function openOut($: EngineInterface, player: Player): Out {
  const opened: Out = { player, isDone: false, shots: new Set() }
  if (player.kind === 'mixer') {
    opened.mixer = { seq: 0, queued: [], sending: false, heard: 0, heardAt: nowMs(), answered: false }
    void runMixer($, opened, opened.mixer).catch(error => fail($, `the mixer failed: ${messageOf(error)}`))
    for (const name of shotsOf(ctxOf($).saved)) mixerSend($, opened, { verb: 'load', name })
    pingLater($, opened)
  }
  return opened
}

function lastLineOf(said: string): string {
  const last = said.split(/[\r\n]+/).filter(line => line.trim() !== '').at(-1)?.trim() ?? ''
  return last === '' ? '' : `: ${last.slice(0, 160)}`
}

async function noteLatency($: EngineInterface, m: Mixer, seq: number): Promise<void> {
  if (m.heard >= LATENCY_NOTES) return
  m.heard += 1
  const sent = sentAt.get(seq)
  if (sent !== undefined) ctxOf($).note(`sound: ${sent.name} sounding ${Math.round((await $.clock.now()) - sent.at)} ms after it was sent`)
  flush($)
}

async function hear($: EngineInterface, m: Mixer, line: MixerLine): Promise<void> {
  switch (line.kind) {
    case 'ok':
      m.answered = true
      return
    case 'sounding':
      return noteLatency($, m, line.seq)
    case 'pid':
      m.pid = line.pid
      ctxOf($).note(`sound: the Windows mixer runs as powershell.exe process ${line.pid}`)
      flush($)
      return
    case 'failed':
      lastFailed = { name: line.name, text: line.text, at: await $.clock.now() }
      ctxOf($).note(`sound: the mixer could not open ${line.name}: ${line.text}`)
      flush($)
      return
    case 'voices':
      if (m.asked?.seq !== line.seq) return
      m.asked.answer(line.voices)
      m.asked = undefined
      return
    case 'ready':
    case 'error':
      return
  }
}

async function hearUntilExit($: EngineInterface, m: Mixer, token: Child): Promise<{ code: number | null; said: string }> {
  let rest = ''
  let said = ''
  for (;;) {
    const piece = await $.process.read({ token })
    if ('exit' in piece) return { code: piece.exit.code, said }
    if ('base64' in piece) continue
    if (piece.stream === 'stderr') {
      said = (said + piece.text).slice(-600)
      continue
    }
    m.heardAt = await $.clock.now()
    const read = linesOf(rest + piece.text)
    rest = read.rest
    for (const line of read.lines) {
      if (line.kind === 'error') said = line.text
      else await hear($, m, line)
    }
  }
}

async function runMixer($: EngineInterface, o: Out, m: Mixer): Promise<void> {
  if (o.player.kind !== 'mixer') return
  const started = await $.clock.now()
  const child = await $.process.open({ argv: powershellArgv(mixerScript(o.player.root)) })
  m.token = child.token
  m.close = () => {
    m.queued.length = 0
    void $.process.close({ token: child.token }).catch(() => undefined)
  }
  if (o.isDone) {
    m.close()
    return
  }
  sendLines($, o, m)
  const isOver = (): boolean => o.isDone || out !== o
  let ended: { code: number | null; said: string }
  try {
    ended = await hearUntilExit($, m, child.token)
  } catch (error) {
    if (isOver()) return
    throw error
  }
  if (isOver()) return
  const { code, said } = ended
  if (code === 0 && (await $.clock.now()) - started >= QUIET_MS) {
    o.isDone = true
    if (out === o) {
      out = undefined
      bed = undefined
    }
    ctxOf($).note(`sound: the mixer stopped after ${QUIET_MS / 1000} s with no command; the next sound starts it again`)
    flush($)
    return
  }
  fail($, `the mixer exited ${code}${lastLineOf(said)}`, m.answered)
}
const sentAt = new Map<number, { name: string; at: number }>()

function sendLines($: EngineInterface, o: Out, m: Mixer): void {
  const token = m.token
  if (token === undefined || m.sending || m.queued.length === 0) return
  m.sending = true
  const text = m.queued.splice(0).join('')
  void $.process
    .send({ token, text })
    .catch(error => {
      if (!o.isDone && out === o) fail($, `sending to the mixer failed: ${messageOf(error)}`, m.answered)
    })
    .finally(() => {
      m.sending = false
      sendLines($, o, m)
    })
}

function mixerSend($: EngineInterface, o: Out, command: MixerCommand): void {
  const m = o.mixer
  if (m === undefined || o.isDone) return
  m.seq += 1
  const seq = m.seq
  m.queued.push(lineOf(seq, command))
  sendLines($, o, m)
  if (command.verb !== 'shot' || m.heard >= LATENCY_NOTES) return
  const name = command.name
  void $.clock.now().then(now => sentAt.set(seq, { name, at: now }))
}

function pingLater($: EngineInterface, o: Out): void {
  $.clock.after(PING_MS, () => {
    if (o.isDone) return
    mixerSend($, o, { verb: 'ping' })
    pingLater($, o)
  })
}

async function runBed($: EngineInterface, o: Out, file: string, gain: number, play: Play): Promise<void> {
  while (!play.stopped && !o.isDone) {
    const startedAt = await $.clock.now()
    if (!(await playThrough($, o, { file, gain, play, loop: true }))) return
    if (o.player.kind === 'engine' || (o.player.kind === 'spawn' && o.player.loops)) return
    const rest = lengthOf(file) - ((await $.clock.now()) - startedAt)
    if (rest > 0 && !play.stopped) {
      await new Promise<void>(resolve => {
        const timer = $.clock.after(rest, resolve)
        play.end = () => {
          timer.cancel()
          resolve()
        }
      })
    }
  }
}

type Playing = { file: string; gain: number; play: Play; loop: boolean }

async function playInEngine($: EngineInterface, { file, gain, play, loop }: Playing): Promise<boolean> {
  const abort = new AbortController()
  play.end = () => abort.abort()
  if (play.stopped) return false
  await $.audio.play({ asset: `sounds/bedroom/${file}` }, loop ? { shouldLoop: true, gain, signal: abort.signal } : { gain, signal: abort.signal })
  return !play.stopped
}

async function playSpawned($: EngineInterface, player: Extract<Player, { kind: 'spawn' }>, { file, gain, play, loop }: Playing): Promise<boolean> {
  const child = $.process.spawn({ argv: player.argv(file, gain, loop && player.loops) })
  child.result.catch(() => undefined)
  play.end = () => void child.return(undefined as never).catch(() => undefined)
  let said = ''
  for await (const piece of child) {
    if (play.stopped) break
    if (piece.stream === 'stderr') said = (said + piece.text).slice(-600)
  }
  if (play.stopped) return false
  const { code, signal } = await child.result
  if (code !== 0 && code !== null) fail($, `${player.name} exited ${code}${signal === null ? '' : ` (${signal})`} playing ${file}${lastLineOf(said)}`)
  return code === 0
}

async function playThrough($: EngineInterface, o: Out, opts: Playing): Promise<boolean> {
  const player = o.player
  try {
    if (player.kind === 'engine') return await playInEngine($, opts)
    if (player.kind === 'spawn') return await playSpawned($, player, opts)
  } catch (error) {
    if (!opts.play.stopped) fail($, `${player.name} failed playing ${opts.file}: ${messageOf(error)}`)
  }
  return false
}

function outBed($: EngineInterface, o: Out, opts: { file: string | undefined; gain: number; fadeMs: number; from?: number }): void {
  const { file, gain, fadeMs, from } = opts
  if (o.mixer !== undefined) {
    mixerSend($, o, { verb: 'bed', name: file, gain, fadeMs, from })
    return
  }
  if (o.bedPlay !== undefined) stopPlay(o.bedPlay)
  o.bedPlay = undefined
  if (file === undefined) return
  const play: Play = { stopped: false }
  o.bedPlay = play
  void runBed($, o, file, gain, play).catch(error => fail($, `the bed failed: ${String(error)}`))
}

function outLevel($: EngineInterface, o: Out, file: string | undefined, gain: number, fadeMs: number): void {
  if (o.mixer !== undefined) {
    mixerSend($, o, { verb: 'level', gain, fadeMs })
    return
  }
  outBed($, o, { file, gain, fadeMs: 0 })
}

let lastShot: { file: string; at: number } | undefined

function outShot($: EngineInterface, o: Out, file: string, gain: number): void {
  void $.clock.now().then(at => {
    lastShot = { file, at }
  })
  if (o.mixer !== undefined) {
    mixerSend($, o, { verb: 'shot', name: file, gain })
    return
  }
  const play: Play = { stopped: false }
  o.shots.add(play)
  void playThrough($, o, { file, gain, play, loop: false })
    .catch(error => fail($, `${file} failed: ${String(error)}`))
    .finally(() => o.shots.delete(play))
}

function endOut($: EngineInterface, o: Out, fadeMs: number): void {
  if (o.isDone) return
  if (o.mixer !== undefined) {
    const m = o.mixer
    mixerSend($, o, { verb: 'quit', fadeMs })
    o.isDone = true
    $.clock.after(fadeMs + 250, () => m.close?.())
    return
  }
  o.isDone = true
  if (o.bedPlay !== undefined) stopPlay(o.bedPlay)
  for (const play of [...o.shots]) stopPlay(play)
}

const UNREAD_SKY: Sky = { sun: 0, weather: 0 }

let stepping: Promise<void> = Promise.resolve()
let waitTimer: { at: number; cancel: () => void } | undefined

function silence($: EngineInterface, fadeMs = OFF_FADE_MS): void {
  if (out !== undefined) endOut($, out, fadeMs)
  out = undefined
  bed = undefined
}

export function follow($: EngineInterface): Promise<void> {
  if (ctxOf($).setting('sound')) watch($)
  stepping = stepping.then(() => stepBeds($)).catch(error => fail($, `following the room failed: ${messageOf(error)}`))
  return stepping
}

function dropSilentMixer($: EngineInterface, now: number): void {
  if (out?.mixer === undefined || out.isDone || now - out.mixer.heardAt <= SILENT_MS) return
  ctxOf($).note(`sound: the mixer has said nothing for ${SILENT_MS / 1000} s; starting another`)
  flush($)
  out.mixer.close?.()
  out.isDone = true
  out = undefined
}

const runningOut = (): Out | undefined => (out?.isDone ? undefined : out)

async function ensureOut($: EngineInterface, player: Player, given: { now?: number; onOpen?: () => void } = {}): Promise<Out | undefined> {
  const running = runningOut()
  if (running !== undefined) return running
  if (!(await holdsPlayer($, given.now ?? (await $.clock.now()))) || isStopped()) return undefined
  const other = runningOut()
  if (other !== undefined) return other
  const opened = openOut($, player)
  out = opened
  bed = undefined
  given.onOpen?.()
  return opened
}

type NextBed = {
  sky: Sky
  at: number
  fadeMs: number
  file: string | undefined
  gain: number
  level: number
  loud: number
  rampMs: number | undefined
  evening: { share: number; leftMs: number } | undefined
  cicadas: string
}

function nextBed(ctx: Ctx, hasMixer: boolean, now: number): NextBed | undefined {
  const move = worldMove()
  const shown = shownOf(move, move.at === Number.NEGATIVE_INFINITY ? ctx.fields() : UNREAD_SKY, bed?.sky, now)
  if (shown === undefined) return undefined
  const drySun = shown.sky.weather < 2 ? shown.sky.sun : undefined
  const afternoon = drySun === NOON ? afternoonOf(ctx, now) : undefined
  const rampMs = hasMixer ? afternoon?.leftMs : undefined
  const gain = gainOf(volumeOf(ctx.saved))
  const level = levelOf(shown.sky, afternoon?.share, rampMs !== undefined)
  return {
    ...shown,
    file: bedOf(ctx.saved, shown.sky, afternoon?.share),
    gain,
    level,
    loud: gain * level,
    rampMs,
    evening: hasMixer && drySun === EVENING ? eveningOf(ctx, now) : undefined,
    cicadas: chosen(ctx.saved, 'cicadas').bed,
  }
}

function hold({ file, sky, gain, level }: NextBed, settledAt: number, evening?: string): void {
  bed = { file, sky, gain, level, settledAt, evening }
}

function fadeOut($: EngineInterface, o: Out, names: readonly (string | undefined)[], fadeMs: number): void {
  for (const gone of new Set(names)) {
    if (gone !== undefined) mixerSend($, o, { verb: 'to', name: gone, gain: 0, fadeMs, nextGain: 0, nextMs: 0 })
  }
}

function crossToEvening($: EngineInterface, o: Out, next: NextBed, now: number, ease: number): void {
  const { evening, file, gain, loud, cicadas } = next
  if (evening === undefined || o.mixer === undefined || file === undefined) return
  const turn = (Math.min(1, evening.share + ease / EVENING_FADE_MS) * Math.PI) / 2
  const rest = Math.max(0, evening.leftMs - ease)
  fadeOut($, o, [bed?.file, bed?.evening].filter(name => name !== cicadas && name !== file), ease)
  mixerSend($, o, { verb: 'to', name: cicadas, gain: gain * Math.cos(turn), fadeMs: ease, nextGain: 0, nextMs: rest })
  mixerSend($, o, { verb: 'to', name: file, gain: loud * Math.sin(turn), fadeMs: ease, nextGain: loud, nextMs: rest })
  hold(next, now + ease, cicadas)
}

function changeBed($: EngineInterface, o: Out, next: NextBed, now: number, fadeMs: number): void {
  outBed($, o, { file: next.file, gain: next.loud, fadeMs })
  hold(next, now + fadeMs)
}

type Step = { was: Bed; next: NextBed; now: number; skyMoved: boolean; ease: number }

function stepEvening($: EngineInterface, o: Out, { was, next, now, skyMoved, ease }: Step): void {
  const { file, gain, loud, cicadas } = next
  if (!was.evening && was.sky.sun === DUSK && was.file === cicadas && next.fadeMs === SUN_FADE_MS) {
    outBed($, o, { file, gain: loud, fadeMs: Math.max(OFF_FADE_MS, EVENING_FADE_MS - (now - next.at)) })
    hold(next, now, cicadas)
    return
  }
  if (!was.evening || gain !== was.gain || file !== was.file || cicadas !== was.evening) {
    crossToEvening($, o, next, now, gain !== was.gain && !skyMoved ? LEVEL_FADE_MS : ease)
    return
  }
  was.sky = next.sky
}

function leaveEvening($: EngineInterface, o: Out, { was, next, now, ease }: Step): void {
  const { file, loud } = next
  fadeOut($, o, [was.evening, was.file].filter(name => name !== file), ease)
  if (file === undefined) outBed($, o, { file, gain: 0, fadeMs: ease })
  else mixerSend($, o, { verb: 'to', name: file, gain: loud, fadeMs: ease, nextGain: loud, nextMs: 0 })
  hold(next, now + ease)
}

function stepLevel($: EngineInterface, o: Out, { was, next, now, skyMoved, ease }: Step): void {
  const { gain, level, loud, rampMs } = next
  was.sky = next.sky
  if (gain !== was.gain) {
    outLevel($, o, was.file, loud, LEVEL_FADE_MS)
    Object.assign(was, { gain, level, aim: undefined, settledAt: now + LEVEL_FADE_MS })
    return
  }
  if (rampMs !== undefined) {
    const aim = now + rampMs
    if (now < was.settledAt || (was.aim !== undefined && Math.abs(was.aim - aim) < 60_000)) return
    outLevel($, o, was.file, gain, rampMs)
    Object.assign(was, { level, aim })
    return
  }
  if (level !== was.level || was.aim !== undefined) {
    const fadeMs = skyMoved ? ease : SUN_FADE_MS
    outLevel($, o, was.file, loud, fadeMs)
    Object.assign(was, { level, aim: undefined, settledAt: now + fadeMs })
  }
}

function stepBed($: EngineInterface, o: Out, step: Step): void {
  const { was, next, now, skyMoved, ease } = step
  if (next.evening) stepEvening($, o, step)
  else if (was.evening && o.mixer !== undefined) leaveEvening($, o, step)
  else if (next.file === was.file) stepLevel($, o, step)
  else changeBed($, o, next, now, skyMoved ? ease : PICK_FADE_MS)
}

const soundsOther = (was: Bed, next: NextBed): boolean =>
  next.file !== was.file || next.level !== was.level || next.evening !== undefined || was.evening !== undefined

async function stepBeds($: EngineInterface): Promise<void> {
  const ctx = ctxOf($)
  if (!ctx.setting('sound') || volumeOf(ctx.saved) === 0 || away || (await newerHolds($))) return silence($)
  await forcedThunder($)
  const player = await ready($)
  if (player === undefined) return
  const now = await $.clock.now()
  if (isStopped()) return
  dropSilentMixer($, now)
  const o = await ensureOut($, player, { now })
  if (o === undefined) return
  const next = nextBed(ctx, o.mixer !== undefined, now)
  if (next === undefined) return
  const was = bed
  if (was === undefined) {
    if (next.evening === undefined) changeBed($, o, next, now, START_FADE_MS)
    else crossToEvening($, o, next, now, START_FADE_MS)
    return
  }
  const skyMoved = next.sky.sun !== was.sky.sun || next.sky.weather !== was.sky.weather
  if (skyMoved && now < next.at && soundsOther(was, next)) return waitUntil($, next.at, now)
  stepBed($, o, { was, next, now, skyMoved, ease: skyMoved ? Math.max(OFF_FADE_MS, next.fadeMs - (now - next.at)) : HURRIED_MS })
}

function waitUntil($: EngineInterface, at: number, now: number): void {
  if (waitTimer !== undefined && waitTimer.at === at) return
  waitTimer?.cancel()
  const timer = $.clock.after(Math.max(0, at - now), () => {
    waitTimer = undefined
    void follow($)
  })
  waitTimer = { at, cancel: () => timer.cancel() }
}

export const WATCH_MS = 300
let watching = false
let chain: number | undefined
function watch($: EngineInterface): void {
  if (watching || away) return
  watching = true
  $.clock.after(WATCH_MS, () => {
    watching = false
    void reloaded($).catch(() => false).then(isOld => {
      if (isOld) {
        if (out !== undefined) endOut($, out, OFF_FADE_MS)
        out = undefined
        return
      }
      void follow($)
      if (ctxOf($).setting('sound')) watch($)
    })
  })
}
async function reloaded($: EngineInterface): Promise<boolean> {
  if (chain === undefined) return false
  const value = await heldGeneration($)
  return value !== undefined && value > chain
}

async function fire($: EngineInterface, file: string, factor: number): Promise<void> {
  const player = await ready($)
  if (player === undefined || isStopped()) return
  const o = await ensureOut($, player, { onOpen: () => void follow($) })
  if (o !== undefined) outShot($, o, file, Math.min(1, gainOf(volumeOf(ctxOf($).saved)) * factor))
}

function shoot($: EngineInterface, file: string, factor: number, delayMs = 0, still: () => boolean = () => true): void {
  const fireIfHeard = (): void => {
    const ctx = ctxOf($)
    if (!ctx.setting('sound') || volumeOf(ctx.saved) === 0 || isStopped() || !still()) return
    void fire($, file, factor)
  }
  if (delayMs <= 0) fireIfHeard()
  else $.clock.after(delayMs, fireIfHeard)
}

export const COMMAND_LAG_MS = { direction: APP_EASE_MS, screen: SCREEN_TAKEN_MS } as const

export function engineSwitched($: EngineInterface, ctx: Ctx, name: Switch, isOn: boolean, by: 'click' | 'command'): void {
  if (!ctx.setting('sound')) return
  const lag = by === 'click' ? 0 : isDirection(name) ? COMMAND_LAG_MS.direction : COMMAND_LAG_MS.screen
  if (name === 'tv') {
    const tv = chosen(ctx.saved, 'tv')
    shoot($, isOn ? tv.on : tv.off, 1, lag)
    return
  }
  if (name === 'lava' || !objectsOn(ctx.saved)) return
  const [on, off] = OBJECTS[name]
  shoot($, isOn ? on : off, OBJECT_GAIN, lag)
}

export function purr($: EngineInterface): void {
  const ctx = ctxOf($)
  if (!BUILT.includes('sound') || !ctx.setting('sound') || !objectsOn(ctx.saved)) return
  shoot($, PURR, OBJECT_GAIN)
}

export type Strike = { at: number; delayS: number }

export function thunderOf(saved: Saved, given: Strike): { file: string; factor: number; at: number } {
  const delayS = Math.min(6, Math.max(1, given.delayS))
  const set = chosen(saved, 'thunder')
  const files: readonly string[] = delayS < 2 ? set.near : delayS < 4 ? set.mid : set.far
  const file = files[Math.floor(given.at / 1000) % files.length] ?? files[0]!
  return { file, factor: THUNDER_LIFT * (1 - 0.1 * (delayS - 1)), at: given.at + delayS * 1000 }
}

export const THUNDER_LIFT = 2
export const DUCK = 0.5
export const DUCK_FADE_MS = { down: 300, up: 1500 } as const

export async function thunderFor($: EngineInterface, given: Strike, still: () => boolean = () => true): Promise<void> {
  const ctx = ctxOf($)
  if (!THUNDERS || !ctx.setting('sound')) return
  const { file, factor, at } = thunderOf(ctx.saved, given)
  const delayMs = at - (await $.clock.now())
  shoot($, file, factor, delayMs, still)
  $.clock.after(Math.max(0, delayMs), () => {
    if (still()) duck($, lengthOf(file))
  })
}

function duck($: EngineInterface, ms: number): void {
  const o = out
  if (o?.mixer === undefined || o.isDone || bed === undefined) return
  const ducked = ducks > 0
  ducks += 1
  if (!ducked) mixerSend($, o, { verb: 'level', gain: bed.gain * bed.level * DUCK, fadeMs: DUCK_FADE_MS.down })
  $.clock.after(ms, () => {
    ducks -= 1
    if (ducks === 0 && out === o && bed !== undefined) mixerSend($, o, { verb: 'level', gain: bed.gain * bed.level, fadeMs: DUCK_FADE_MS.up })
  })
}
let ducks = 0

export { TAKEN_MS }

export function strikeDelayS(minute: number): number {
  return 1 + ((minute * 7919) % 5001) / 1000
}

export const forcedDelayS = (at: number): number => 1 + (Math.floor(at / 1000) % 4)

let heardForced: number | undefined

async function forcedThunder($: EngineInterface): Promise<void> {
  const at = forcedStrikeAt()
  if (at === undefined || at === heardForced) return
  heardForced = at
  const delayS = forcedDelayS(at)
  if ((await $.clock.now()) <= at + delayS * 1000) await thunderFor($, { at, delayS })
}

async function scheduledStrike($: EngineInterface, ctx: Ctx): Promise<void> {
  if (ctx.fields().weather !== 4) return
  const minute = minuteOfHalfDay(ctx.nowMs)
  const second = strike(minute)
  if (second === undefined) return
  const at = ctx.nowMs + TAKEN_MS + second * 1000
  const shows = (): boolean => ctxOf($).fields().weather === 4 && scheduledEventShows(at, worldMove().hurryAt)
  if (!shows()) return
  let drawn = true
  $.clock.after(Math.max(0, at - (await $.clock.now())), () => {
    drawn = shows()
  })
  await thunderFor($, { at, delayS: strikeDelayS(minute) }, () => drawn)
}

export const piece: Piece = { name: 'sound' }

export function hooks(on: On): void {
  on('session.detach', ($, e, next) => {
    if (!isModEnabled()) return next(e)
    if (e.surface === 'desktop') {
      away = true
      silence($)
    }
    return next(e)
  })
  on('session.attach', ($, e, next) => {
    if (!isModEnabled()) return next(e)
    if (e.surface === 'desktop' && away) {
      away = false
      void follow($)
    }
    return next(e)
  })
  on('session.end', ($, e, next) => {
    if (!isModEnabled()) return next(e)
    if (e.reason !== 'clear' && e.reason !== 'resume') away = true
    silence($)
    return next(e)
  })
}

async function minute($: EngineInterface, ctx: Ctx): Promise<void> {
  chain = await heldGeneration($)
  if ((await ready($)) === undefined) return
  await follow($)
  watch($)
  await scheduledStrike($, ctx)
}

export async function engineTick($: EngineInterface, ctx: Ctx): Promise<void> {
  if (ctx.setting('sound')) void minute($, ctx).catch(error => fail($, `the minute's sound failed: ${String(error)}`))
}

async function setVolume(ctx: Ctx, word: string | undefined): Promise<string> {
  const amount = Number(word)
  if (word === undefined || word === '' || !Number.isInteger(amount) || amount < 0 || amount > 100) {
    return `give a whole number from 0 to 100, as in /bedroom sound volume 40 (now ${volumeOf(ctx.saved)}); 0 plays nothing`
  }
  await ctx.save({ volume: amount })
  return `volume ${amount}${amount === 0 ? ': nothing plays' : ''}`
}

const bankWords = (saved: Saved): string => KINDS.map(kind => `${kind} ${chosenName(saved, kind)}`).join(', ')

async function setPick(ctx: Ctx, kind: string | undefined, name: string | undefined): Promise<string> {
  const known = KINDS.includes(kind as Kind) ? (kind as Kind) : undefined
  const names = known === undefined ? [] : namesOf(known)
  const picked = name === undefined ? undefined : /^\d$/.test(name) ? names[Number(name) - 1] : names.find(entry => entry === name)
  if (known === undefined || picked === undefined) {
    const kinds = KINDS.map(each => `${each}: ${namesOf(each).join(' or ')}`).join('; ')
    return `say a kind and one of its sounds, as in /bedroom sound pick cicadas river. ${kinds}. Now: ${bankWords(ctx.saved)}`
  }
  await ctx.save({ bank: { ...ctx.saved.bank, [known]: picked } })
  return `${known} plays ${picked}`
}

function askVoices($: EngineInterface, o: Out, m: Mixer): Promise<MixerVoice[] | undefined> {
  return new Promise(resolve => {
    const timer = $.clock.after(VOICES_WAIT_MS, () => {
      if (m.asked?.answer === answer) m.asked = undefined
      resolve(undefined)
    })
    const answer = (voices: MixerVoice[]): void => {
      timer.cancel()
      resolve(voices)
    }
    mixerSend($, o, { verb: 'voices' })
    m.asked = { seq: m.seq, answer }
  })
}

const voiceWords = (v: MixerVoice): string =>
  `${v.name} volume ${v.volume.toFixed(4)} at ${Math.round(v.atMs)} ms, length ${v.lengthKnown ? 'known' : 'unknown'}${v.drop ? ', ending' : ''}`

async function mixerWords($: EngineInterface): Promise<string> {
  const now = await $.clock.now()
  const failed = lastFailed === undefined ? '' : `. last open failure: ${lastFailed.name} ${Math.round((now - lastFailed.at) / 1000)} s ago: ${lastFailed.text}.`
  const o = out
  if (o?.mixer === undefined || o.isDone) return failed
  const m = o.mixer
  const voices = await askVoices($, o, m)
  const said = voices === undefined ? 'no answer' : voices.length === 0 ? 'none' : voices.map(voiceWords).join('; ')
  return `. mixer last heard ${Math.max(0, Math.round((await $.clock.now()) - m.heardAt))} ms ago; its voices: ${said}${failed === '' ? '.' : failed}`
}

async function silentWhy($: EngineInterface, now: number): Promise<string | undefined> {
  if (failure !== undefined) return `${failure}${retryAt === undefined ? '; say /bedroom sound on to try again' : `; the mixer starts again in ${Math.max(0, Math.ceil((retryAt - now) / 1000))} s`}`
  if (away) return 'no desktop window shows this session'
  if (await newerHolds($)) return 'a newer copy of the mod plays it'
  return out === undefined || out.isDone ? 'no player is running yet; it starts within a second' : undefined
}

const WHAT = 'the television, the room\'s things, cicadas from mid-afternoon through dusk and crickets and katydids from evening until dawn in dry weather, rain, a downpour and a storm'

const NO_PLAYER = `no player was found (looked for ${PLAYERS.join(', ')} on PATH; the soundPlayer setting names one, with {file} for the file and {volume} for 0 to 100)`

async function turnOff($: EngineInterface, ctx: Ctx): Promise<string> {
  await ctx.save({ sound: false })
  await follow($)
  return 'sound is off: what was playing has faded out'
}

async function turnOn($: EngineInterface, ctx: Ctx): Promise<string> {
  const player = await lookAgain($)
  if (player === undefined) return `${NO_PLAYER}, so sound stays off`
  chain = await heldGeneration($)
  await ctx.save({ sound: true })
  await follow($)
  watch($)
  return `sound is on, played by ${player.name} at volume ${volumeOf(ctx.saved)}: ${WHAT}${THUNDERS ? ' with thunder' : ''}`
}

async function changeVolume($: EngineInterface, ctx: Ctx, args: readonly string[]): Promise<string> {
  const answer = await setVolume(ctx, args[1])
  await follow($)
  return answer
}

async function changePick($: EngineInterface, ctx: Ctx, args: readonly string[]): Promise<string> {
  const answer = await setPick(ctx, args[1]?.toLowerCase(), args[2]?.toLowerCase())
  if (out !== undefined) for (const name of shotsOf(ctx.saved)) mixerSend($, out, { verb: 'load', name })
  await follow($)
  return answer
}

async function setObjects(ctx: Ctx, args: readonly string[]): Promise<string> {
  const value = (args[1] ?? '').toLowerCase()
  if (value !== 'on' && value !== 'off') return `say on or off, as in /bedroom sound objects off (now ${objectsOn(ctx.saved) ? 'on' : 'off'})`
  await ctx.save({ objects: value === 'on' })
  return `the room's things ${value === 'on' ? 'make their sounds' : 'are quiet'}: the lamp, the light, the monitor, the console, the tape and the cat`
}

async function testPlayer($: EngineInterface): Promise<string> {
  const player = await find($)
  if (player === undefined) return NO_PLAYER
  if (player.kind === 'engine') {
    await $.audio.play({ asset: `sounds/bedroom/${SILENCE}` })
    return `${player.name} played ${SILENCE}`
  }
  if (player.kind === 'mixer') {
    const { exitCode } = await $.process.run(powershellArgv('Add-Type -AssemblyName PresentationCore'), { timeoutMs: 20_000 })
    return `${player.name} loaded its player and exited ${exitCode}`
  }
  const { exitCode } = await $.process.run(player.argv(SILENCE, 0, false), { timeoutMs: lengthOf(SILENCE) + 15_000 })
  return `${player.name} played ${SILENCE} and exited ${exitCode}`
}

async function playerWords(): Promise<string> {
  return finding === undefined ? 'not looked for yet' : ((await finding)?.name ?? 'none found')
}

async function lastShotWords($: EngineInterface): Promise<string> {
  return lastShot === undefined ? 'none yet' : `${lastShot.file.replace(/\.wav$/, '')} ${Math.round(((await $.clock.now()) - lastShot.at) / 1000)} s ago`
}

async function soundWords($: EngineInterface, ctx: Ctx): Promise<string> {
  const silent = await silentWhy($, await $.clock.now())
  if (!ctx.setting('sound')) return 'off'
  return silent === undefined ? 'on' : `on but nothing plays: ${silent}`
}

async function statusWords($: EngineInterface, ctx: Ctx): Promise<string> {
  const player = await playerWords()
  const last = await lastShotWords($)
  const state = await soundWords($, ctx)
  return `sound is ${state}, volume ${volumeOf(ctx.saved)}, objects ${objectsOn(ctx.saved) ? 'on' : 'off'}. bank: ${bankWords(ctx.saved)}. player: ${player}${out?.mixer?.pid === undefined ? '' : ` (powershell.exe process ${out.mixer.pid})`}${failure === undefined ? '' : `, stopped: ${failure}`}. last one-shot sent: ${last}. Say on, off, test, volume N, pick KIND NAME or objects on|off${await mixerWords($)}`
}

// Why: the engine follows $ only into functions that are called by name, so this is no table of functions.
async function soundCommand($: EngineInterface, ctx: Ctx, args: readonly string[]): Promise<string> {
  switch ((args[0] ?? '').toLowerCase()) {
    case '':
      return statusWords($, ctx)
    case 'off':
      return turnOff($, ctx)
    case 'on':
      return turnOn($, ctx)
    case 'volume':
      return changeVolume($, ctx, args)
    case 'pick':
      return changePick($, ctx, args)
    case 'objects':
      return setObjects(ctx, args)
    case 'test':
      return testPlayer($)
    default:
      return 'say on, off, test, volume N, pick KIND NAME or objects on|off, as in /bedroom sound on'
  }
}

export async function engineCommand($: EngineInterface, ctx: Ctx, word: string, args: readonly string[]): Promise<string | undefined> {
  if (word !== 'sound') {
    if (ctx.setting('sound')) $.clock.after(0, () => void follow($))
    return undefined
  }
  try {
    return await soundCommand($, ctx, args)
  } catch (error) {
    return `sound could not answer: ${messageOf(error)}`
  }
}

export function bedName(): string {
  if (bed?.file === undefined) return 'quiet'
  if (bed.file.startsWith('cicadas/')) return 'cicadas'
  if (bed.file.startsWith('crickets/')) return 'night insects'
  return bed.file.match(/-(rain|downpour|storm)\.wav$/)?.[1] ?? 'rain'
}
