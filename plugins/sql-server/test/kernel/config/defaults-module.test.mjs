import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { describe, it } from 'node:test';
import * as defaults from '../../../src/kernel/config/defaults.mjs';

const doc = readFileSync(new URL('../../../reference/read-safety-measurement.md', import.meta.url), 'utf8');
const start = doc.indexOf('## Chosen defaults');
const section = doc.slice(start, doc.indexOf('\n## ', start + 1));
const chosen = Object.fromEntries([...section.matchAll(/^\| `(\w+)` \| ([^|]+?) \|/gm)].map(([, name, value]) => [name, value.trim()]));

describe('kernel/config/defaults.mjs owns every default', () => {
  it('exports exactly the defaults the chosen row names', () => {
    const owned = Object.entries(defaults).flatMap(([name, value]) => {
      if (typeof value === 'function') return [];
      if (name === 'DEFAULT_LIMITS') return Object.keys(value);
      return [name === 'ISOLATION_LEVEL' ? 'isolation' : name];
    });
    assert.deepEqual(owned.sort(), Object.keys(chosen).sort());
  });

  it('pins the chosen isolation level', () => assert.equal(defaults.ISOLATION_LEVEL, chosen.isolation));

  it('fills each limit a registration leaves out from the defaults', () => {
    assert.deepEqual(defaults.withDefaultLimits({ rowCap: 5 }), {
      requestTimeoutMs: Number(chosen.requestTimeoutMs),
      lockTimeoutMs: Number(chosen.lockTimeoutMs),
      rowCap: 5,
    });
  });

  it('keeps an unset lockTimeoutMs at half a requestTimeoutMs at or below twice the default, so lock-timeout can still fire', () => {
    assert.equal(defaults.withDefaultLimits({ requestTimeoutMs: 5000 }).lockTimeoutMs, 2500);
    assert.equal(defaults.withDefaultLimits({ requestTimeoutMs: 9000 }).lockTimeoutMs, 4500);
    assert.equal(defaults.withDefaultLimits({ requestTimeoutMs: 60_000 }).lockTimeoutMs, defaults.DEFAULT_LIMITS.lockTimeoutMs);
    assert.equal(defaults.withDefaultLimits({ requestTimeoutMs: 5000, lockTimeoutMs: 4000 }).lockTimeoutMs, 4000);
  });
});
