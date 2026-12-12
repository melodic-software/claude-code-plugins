// GENERATED from lib/context-zone-reader.ts by scripts/sync-shared-copies.sh. Do not edit this copy:
// edit the canonical source, then rerun the script.
import type { EngineInterface } from 'claude-code'

export type ZoneWord = 'light' | 'moderate' | 'heavy'

export type PublishedBands = {
  light_max_used_percentage?: number
  moderate_max_used_percentage?: number
  light_max_tokens?: number | null
  moderate_max_tokens?: number | null
}

export type PublishedZone = {
  zone: ZoneWord
  rank: number
  used_percentage: number | null
  bands: PublishedBands | undefined
  basis_source: string | undefined
}

const ZONE_WORDS: readonly ZoneWord[] = ['light', 'moderate', 'heavy']

export const RANK_OF_WORD: Readonly<Record<string, number>> = Object.freeze({
  light: 0,
  moderate: 1,
  heavy: 2,
  smart: 0,
  acceptable: 1,
  dumb: 2,
})

const CONTRACT_DIR = 'context-usage'
const EARLIER_DIR = 'context-guard'
const SESSION_ID = /^[A-Za-z0-9_-]{1,128}$/
const ISO_SECONDS = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$/

export const snapshotPath = (home: string, sid: string, dir: string = CONTRACT_DIR) =>
  `${home}/.claude/${dir}/context/${sid}.json`

const isObject = (v: unknown): v is Record<string, unknown> => typeof v === 'object' && v !== null && !Array.isArray(v)

const rankOf = (word: unknown) =>
  typeof word === 'string' && Object.hasOwn(RANK_OF_WORD, word) ? RANK_OF_WORD[word] : undefined

export function parseZone(text: string, sid: string, nowMs: number): PublishedZone | undefined {
  let snap: unknown
  try {
    snap = JSON.parse(text)
  } catch {
    return undefined
  }
  if (!isObject(snap) || snap.session_id !== sid) return undefined
  const validUntil = snap.valid_until
  if (typeof validUntil !== 'string' || !ISO_SECONDS.test(validUntil)) return undefined
  const until = Date.parse(validUntil)
  if (!Number.isFinite(until) || new Date(until).toISOString().replace('.000Z', 'Z') !== validUntil) return undefined
  if (!(nowMs < until)) return undefined
  const rank = rankOf(snap.zone)
  if (rank === undefined) return undefined
  const zone = ZONE_WORDS[rank]
  if (zone === undefined) return undefined
  const cw = isObject(snap.context_window) ? snap.context_window : {}
  return {
    zone,
    rank,
    used_percentage: typeof cw.used_percentage === 'number' ? cw.used_percentage : null,
    bands: isObject(snap.bands) ? (snap.bands as PublishedBands) : undefined,
    basis_source: typeof cw.basis_source === 'string' ? cw.basis_source : undefined,
  }
}

export async function readZone($: EngineInterface, sid: string, nowMs: number): Promise<PublishedZone | undefined> {
  if (!SESSION_ID.test(sid)) return undefined
  const home = (await $.env.get('HOME')) || (await $.env.get('USERPROFILE'))
  if (!home) return undefined
  const read = (path: string) => $.fs.read(path).then(String).catch(() => null)
  const text = (await read(snapshotPath(home, sid))) ?? (await read(snapshotPath(home, sid, EARLIER_DIR)))
  return text === null ? undefined : parseZone(text, sid, nowMs)
}
