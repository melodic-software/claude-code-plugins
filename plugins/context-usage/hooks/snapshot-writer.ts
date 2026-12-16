import type { EngineInterface } from 'claude-code'

const TRIES = 3
const PAUSE_MS = 100
const STALE_MS = 60_000
const PRUNE_EVERY_S = 3600
const PRUNE_AGE_MS = 14 * 86_400_000
const CEILING_S = 300
const MAX_BODY = 1 << 20
const ISO = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$/
const NAME = /^[\w-][\w.-]*\.json$/

let tempSeq = 0

export type SnapshotWriteOptions = {
  floorSeconds?: number
  prune?: boolean
}

export type SnapshotWriteResult =
  | { status: 'written' }
  | { status: 'skip'; rule: 'regress' | 'floor' }
  | { status: 'failed'; reason: string }

const isObject = (v: unknown): v is Record<string, unknown> => v !== null && typeof v === 'object' && !Array.isArray(v)

const capturedAt = (o: unknown): number =>
  isObject(o) && typeof o.captured_at === 'string' && ISO.test(o.captured_at) ? Date.parse(o.captured_at) / 1000 : Number.NaN

const isAbsolutePath = (p: string): boolean => p.startsWith('/') || /^[A-Za-z]:[\\/]/.test(p)

type PathParts = { dir: string; name: string; sep: string }

const splitPath = (target: string): PathParts | null => {
  const idx = Math.max(target.lastIndexOf('/'), target.lastIndexOf('\\'))
  if (idx < 0) return null
  const sep = target[idx] as string
  const dir = idx === 0 ? sep : target.slice(0, idx)
  return { dir, name: target.slice(idx + 1), sep }
}

const utf8ByteLength = (text: string): number => {
  let bytes = 0
  for (let i = 0; i < text.length; i += 1) {
    const code = text.charCodeAt(i)
    if (code < 0x80) bytes += 1
    else if (code < 0x800) bytes += 2
    else if (code >= 0xd800 && code <= 0xdbff && i + 1 < text.length) {
      const next = text.charCodeAt(i + 1)
      if (next >= 0xdc00 && next <= 0xdfff) {
        bytes += 4
        i += 1
      } else {
        bytes += 3
      }
    } else {
      bytes += 3
    }
  }
  return bytes
}

function pause($: EngineInterface, ms: number): Promise<void> {
  return new Promise<void>(resolve => {
    $.clock.after(ms, resolve)
  })
}

const parseJson = (text: string | null): unknown => {
  if (text === null) return null
  try {
    return JSON.parse(text)
  } catch {
    return null
  }
}

const randomHex = (): string => Math.floor(Math.random() * 0x100000000).toString(16).padStart(8, '0')

async function pruneDir($: EngineInterface, parts: PathParts, nowMs: number, fullPrune: boolean): Promise<void> {
  const { dir, sep, name } = parts
  const entries = await $.fs.list(dir).catch(() => [])
  const ownPrefix = `.${name}.tmp.`
  for (const entry of entries) {
    if (!entry.isLink && entry.kind === 'file' && entry.name.startsWith(ownPrefix) && nowMs - entry.mtimeMs > STALE_MS) {
      await $.fs.remove(`${dir}${sep}${entry.name}`).catch(() => undefined)
    }
  }
  if (!fullPrune) return
  const stamp = `${dir}${sep}.prune-stamp`
  const nowS = Math.floor(nowMs / 1000)
  const stampStat = await $.fs.stat(stamp).catch(() => undefined)
  const isLink = Boolean(stampStat?.isLink)
  let last = 0
  if (!isLink && stampStat !== undefined) {
    const text = await $.fs.read(stamp).then(v => String(v).trim()).catch(() => '')
    if (/^\d+$/.test(text)) last = Number(text)
  }
  if (!isLink && last <= nowS && nowS - last < PRUNE_EVERY_S) return
  if (!isLink) await $.fs.write(stamp, `${nowS}\n`).catch(() => undefined)
  for (const entry of entries) {
    if (entry.isLink || entry.kind !== 'file') continue
    if (entry.name.startsWith(ownPrefix)) continue
    if (/^\..*\.json\.tmp\./.test(entry.name) && nowMs - entry.mtimeMs > STALE_MS) {
      await $.fs.remove(`${dir}${sep}${entry.name}`).catch(() => undefined)
    } else if (
      ((/^[^.].*\.json$/.test(entry.name) && !entry.name.includes('.tmp.')) || /^\..+\.json\.(last|lock)$/.test(entry.name)) &&
      nowMs - entry.mtimeMs > PRUNE_AGE_MS
    ) {
      await $.fs.remove(`${dir}${sep}${entry.name}`).catch(() => undefined)
    }
  }
}

async function acquireLock($: EngineInterface, lockPath: string): Promise<boolean> {
  for (let i = 0; i < TRIES; i += 1) {
    if (i > 0) await pause($, PAUSE_MS)
    const nowMs = await $.clock.now()
    const stat = await $.fs.stat(lockPath).catch(() => undefined)
    if (stat !== undefined && nowMs - stat.mtimeMs > STALE_MS) {
      await $.fs.remove(lockPath).catch(() => undefined)
    }
    const res = await $.fs.write(lockPath, '', { ifVersion: 0 })
    if (res.isSet) return true
  }
  return false
}

async function writeTempFile($: EngineInterface, parts: PathParts, payload: string): Promise<string | null> {
  const { dir, sep, name } = parts
  for (let i = 0; i < TRIES; i += 1) {
    tempSeq += 1
    const candidate = `${dir}${sep}.${name}.tmp.m${tempSeq}-${randomHex()}`
    const res = await $.fs.write(candidate, payload, { ifVersion: 0 })
    if (res.isSet) return candidate
  }
  return null
}

export async function writeSnapshotFile(
  $: EngineInterface,
  target: string,
  text: string,
  options: SnapshotWriteOptions = {},
): Promise<SnapshotWriteResult> {
  const parts = splitPath(target)
  if (!isAbsolutePath(target) || parts === null || !NAME.test(parts.name)) {
    return { status: 'failed', reason: `target must be an absolute path to <name>.json: ${target}` }
  }
  if (utf8ByteLength(text) > MAX_BODY) {
    return { status: 'failed', reason: 'body is over 1 MiB' }
  }
  const body = parseJson(text)
  const at = capturedAt(body)
  if (Number.isNaN(at)) {
    return { status: 'failed', reason: 'body must be a JSON object whose captured_at is YYYY-MM-DDTHH:MM:SSZ' }
  }

  const { dir, name, sep } = parts
  const nowMs = await $.clock.now()
  await pruneDir($, parts, nowMs, Boolean(options.prune)).catch(() => undefined)

  const lockPath = `${dir}${sep}.${name}.lock`
  let locked = false
  try {
    locked = await acquireLock($, lockPath)

    const current = parseJson(await $.fs.read(target).then(String).catch(() => null))
    const was = capturedAt(current)
    if (was > at && was <= at + CEILING_S) return { status: 'skip', rule: 'regress' }
    if (options.floorSeconds !== undefined && at >= was && at - was < options.floorSeconds) {
      return { status: 'skip', rule: 'floor' }
    }

    const tmp = await writeTempFile($, parts, `${text.trimEnd()}\n`)
    if (tmp === null) return { status: 'failed', reason: 'could not allocate temp file' }

    let lastError: unknown
    for (let i = 0; i < TRIES; i += 1) {
      if (i > 0) await pause($, PAUSE_MS)
      try {
        await $.fs.rename(tmp, target)
        return { status: 'written' }
      } catch (error) {
        lastError = error
      }
    }
    await $.fs.remove(tmp).catch(() => undefined)
    const msg = lastError instanceof Error ? lastError.message : String(lastError)
    return { status: 'failed', reason: `rename failed after ${TRIES} tries: ${msg}` }
  } finally {
    if (locked) await $.fs.remove(lockPath).catch(() => undefined)
  }
}
