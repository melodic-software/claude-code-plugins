import assert from 'node:assert/strict'
import { test } from 'node:test'

import { RANK_OF_WORD, readZone, snapshotPath } from './context-zone-reader.ts'
import cases from './context-zone.fixtures.mjs'

const HOME = '/srv/reader'

function fakeEngine(files, env = { HOME }) {
  const reads = []
  return {
    reads,
    env: { get: async (k) => env[k] },
    fs: {
      read: async (path) => {
        reads.push(path)
        if (!files.has(path)) throw new Error(`ENOENT: ${path}`)
        return files.get(path)
      },
    },
  }
}

const body = (snapshot) => ('raw' in snapshot ? snapshot.raw : JSON.stringify(snapshot))

function filesFor(c, home = HOME) {
  const files = new Map()
  if (c.snapshot !== null) files.set(snapshotPath(home, c.sid, c.dir), body(c.snapshot))
  for (const [rel, snapshot] of Object.entries(c.plant ?? {})) files.set(`${home}/.claude/${rel}`, body(snapshot))
  return files
}

for (const c of cases) {
  test(`fixture: ${c.name} -> ${c.expect}`, async () => {
    const r = await readZone(fakeEngine(filesFor(c)), c.sid, c.now * 1000)
    assert.equal(r?.zone ?? 'unknown', c.expect)
    if (r) assert.equal(r.rank, RANK_OF_WORD[r.zone])
  })
}

const fresh = cases.find((c) => c.name === 'fresh moderate')

test('a fresh snapshot returns its rank, percentage, bands and basis source', async () => {
  const bands = { light_max_used_percentage: 11, moderate_max_used_percentage: 22, light_max_tokens: 33, moderate_max_tokens: null }
  const snapshot = {
    ...fresh.snapshot,
    zone: 'heavy',
    bands,
    context_window: { used_percentage: 44, basis_source: 'window_override' },
  }
  const r = await readZone(fakeEngine(filesFor({ ...fresh, snapshot })), fresh.sid, fresh.now * 1000)
  assert.deepEqual(r, { zone: 'heavy', rank: 2, used_percentage: 44, bands, basis_source: 'window_override' })
})

test('a fresh snapshot without bands or window fields returns them empty', async () => {
  const { context_window: _cw, ...bare } = fresh.snapshot
  const r = await readZone(fakeEngine(filesFor({ ...fresh, snapshot: bare })), fresh.sid, fresh.now * 1000)
  assert.deepEqual(r, { zone: 'moderate', rank: 1, used_percentage: null, bands: undefined, basis_source: undefined })
})

test('a legacy word maps to the current word and its rank', async () => {
  const snapshot = { ...fresh.snapshot, zone: 'dumb' }
  const r = await readZone(fakeEngine(filesFor({ ...fresh, snapshot })), fresh.sid, fresh.now * 1000)
  assert.equal(r?.zone, 'heavy')
  assert.equal(r?.rank, 2)
})

test('the contract directory wins over the legacy directory', async () => {
  const files = new Map([
    [snapshotPath(HOME, fresh.sid), body({ ...fresh.snapshot, zone: 'heavy' })],
    [snapshotPath(HOME, fresh.sid, 'context-guard'), body({ ...fresh.snapshot, zone: 'light' })],
  ])
  const r = await readZone(fakeEngine(files), fresh.sid, fresh.now * 1000)
  assert.equal(r?.zone, 'heavy')
})

test('USERPROFILE stands in when HOME is unset', async () => {
  const home = 'D:/profiles/reader'
  const engine = fakeEngine(filesFor(fresh, home), { USERPROFILE: home })
  const r = await readZone(engine, fresh.sid, fresh.now * 1000)
  assert.equal(r?.zone, 'moderate')
})

test('no home directory reads nothing', async () => {
  const engine = fakeEngine(filesFor(fresh), {})
  assert.equal(await readZone(engine, fresh.sid, fresh.now * 1000), undefined)
  assert.deepEqual(engine.reads, [])
})

test('an invalid session id reads no file', async () => {
  for (const sid of ['', '../zones', 'a'.repeat(129), 'a b']) {
    const engine = fakeEngine(new Map())
    assert.equal(await readZone(engine, sid, fresh.now * 1000), undefined)
    assert.deepEqual(engine.reads, [], `sid ${JSON.stringify(sid)}`)
  }
})
