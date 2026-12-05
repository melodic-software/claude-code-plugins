import type { EngineInterface, Timer } from 'claude-code'

import { readZone } from '../../context-zone-reader.js'
import { ctxOf } from '../core/context.js'
import type { Ctx, On, Piece } from '../core/piece.js'
import { hasStarted } from '../core/render.js'
import { isModEnabled } from '../core/settings.js'
import { failed } from '../core/telemetry.js'

/**
 * The television reacting to Claude. work is 1 from the main turn's turn.start until 4 s after its turn.complete (a
 * subagent's turn, which carries agentId, is passed over), and 0 at a Stop. zone is the rank of the zone word the
 * context-usage plugin publishes for this session (light 0, moderate 1, heavy 2), read at each session.measure and once
 * at load; the published word already carries the bands and their hysteresis. zone is 0 when context-usage is absent or
 * its snapshot is stale. With the signal setting off both are 0.
 */
/** work stays 1 this long after the main turn ends, so turns a moment apart read as one stretch of work. */
export const HOLD_MS = 4000

/** The rank of the zone context-usage publishes for this session now, or 0 when none is fresh. */
export async function publishedRank($: EngineInterface): Promise<number> {
  const [sid, now] = await Promise.all([$.session.id(), $.clock.now()])
  return (await readZone($, sid, now))?.rank ?? 0
}

let working = false
let turn: string | undefined
let hold: Timer | undefined
let zone = 0
let reads = 0

function resend($: EngineInterface, why: string): Promise<void> {
  if (!hasStarted()) return Promise.resolve()
  return ctxOf($)
    .send(why)
    .catch(error => failed('claude-tv', why, error))
}

function turnStarted($: EngineInterface, id: string): void {
  hold?.cancel()
  hold = undefined
  turn = id
  if (working) return
  working = true
  void resend($, 'a turn starting')
}

function turnEnded($: EngineInterface, id: string): void {
  if (id !== turn) return
  turn = undefined
  hold?.cancel()
  hold = $.clock.after(HOLD_MS, () => {
    hold = undefined
    if (turn !== undefined || !working) return
    working = false
    void resend($, 'a turn ended')
  })
}

function stopped($: EngineInterface): void {
  hold?.cancel()
  hold = undefined
  turn = undefined
  if (!working) return
  working = false
  void resend($, 'a Stop')
}

/** Only the latest read may set the zone, so an older read that finishes late cannot undo a newer one. */
async function measured($: EngineInterface): Promise<void> {
  const seq = ++reads
  const next = await publishedRank($)
  if (seq !== reads || next === zone) return
  zone = next
  await resend($, 'the context zone changing')
}

/** Its hooks wait on nothing: the turn's first model call comes after them, and a Stop is noted before any await. */
export function hooks(on: On): void {
  on('turn.start', ($, e, next) => {
    if (!isModEnabled()) return next(e)
    if (e.agentId === undefined) turnStarted($, e.turnId)
    return next(e)
  })
  on('turn.complete', ($, e, next) => {
    if (!isModEnabled()) return next(e)
    if (e.agentId === undefined) turnEnded($, e.turnId)
    return next(e)
  })
  on('session.stop', ($, e, next) => {
    if (!isModEnabled()) return next(e)
    stopped($)
    return next(e)
  })
  on('session.measure', ($, e, next) => {
    if (!isModEnabled()) return next(e)
    measured($).catch(error => failed('claude-tv', 'reading the context zone', error))
    return next(e)
  })
}

/** The zone at load; the shader's start carries it, so nothing is sent here. */
export async function engineStart($: EngineInterface, ctx: Ctx): Promise<void> {
  const seq = ++reads
  const rank = await publishedRank($)
  if (seq === reads) zone = rank
  ctx.note(`claude-tv: the context zone rank ${zone}`)
}

async function signal(ctx: Ctx, args: readonly string[]): Promise<string> {
  const value = (args[0] ?? '').toLowerCase()
  if (value !== '' && value !== 'on' && value !== 'off') return 'say on or off, as in /bedroom signal off; with neither, it flips'
  const isOn = value === '' ? !ctx.setting('signal') : value === 'on'
  await ctx.save({ signal: isOn })
  await ctx.send(`/bedroom signal ${isOn ? 'on' : 'off'}`)
  return isOn
    ? 'the television reacts to Claude: a soft flicker while a turn runs. It shows 3 to 5 seconds after a change'
    : 'the television no longer reacts to Claude'
}

export const piece: Piece = {
  name: 'claude-tv',
  fields: ctx => (ctx.setting('signal') ? { work: working ? 1 : 0, zone } : { work: 0, zone: 0 }),
  commands: { signal },
}
