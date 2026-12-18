import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { describe, it } from 'node:test';
import * as defaults from '../../../src/kernel/config/defaults.mjs';
import { DEFAULT_LIMITS, IDLE_TIMEOUT_MS, POOL_MAX } from '../../../src/kernel/config/defaults.mjs';
import { guardBatch } from '../../../src/kernel/session/session.mjs';

const doc = readFileSync(new URL('../../../reference/read-safety-measurement.md', import.meta.url), 'utf8');
const section = doc.slice(doc.indexOf('## Chosen defaults'), doc.indexOf('\n## ', doc.indexOf('## Chosen defaults') + 1));
const chosen = Object.fromEntries(
  [...section.matchAll(/^\| `(\w+)` \| ([^|]+?) \|/gm)].map(([, name, value]) => [name, value.trim()]),
);

describe('defaults match the chosen row of reference/read-safety-measurement.md', () => {
  it('has a chosen row for every default', () => {
    assert.deepEqual(Object.keys(chosen).sort(), [
      'BEFORE_IMAGE_RETENTION_DAYS',
      'BREAKER_BREAK_MS',
      'BREAKER_FAILURE_THRESHOLD',
      'BREAKER_MAX_BREAK_MS',
      'CONNECT_TIMEOUT_MS',
      'DEADLOCK_PRIORITY',
      'ENCRYPT',
      'IDLE_TIMEOUT_MS',
      'MAX_LIFETIME_MS',
      'MAX_RESULT_CHARS',
      'POOL_MAX',
      'PREVIEW_TOKEN_LIFETIME_MS',
      'RETRY_BASE_DELAY_MS',
      'RETRY_MAX_DELAY_MS',
      'RETRY_MAX_RETRIES',
      'SCRIPT_BATCH_TIMEOUT_MS',
      'SCRIPT_LOCK_TIMEOUT_MS',
      'SCRIPT_MAX_BYTES',
      'SCRIPT_TOKEN_LIFETIME_MS',
      'SCRIPT_TOTAL_MS',
      'SECRET_CACHE_ACL_TIMEOUT_MS',
      'SECRET_COMMAND_MAX_STDOUT_BYTES',
      'SECRET_COMMAND_TIMEOUT_MS',
      'isolation',
      'lockTimeoutMs',
      'requestTimeoutMs',
      'rowCap',
    ]);
  });

  it('every named default equals its chosen row', () => {
    for (const [name, value] of Object.entries(defaults)) {
      if (!/^[A-Z_]+$/.test(name) || name === 'DEFAULT_LIMITS' || name === 'ISOLATION_LEVEL') {
        continue;
      }
      assert.equal(String(value), chosen[name], name);
    }
  });

  it('requestTimeoutMs', () => assert.equal(DEFAULT_LIMITS.requestTimeoutMs, Number(chosen.requestTimeoutMs)));
  it('lockTimeoutMs', () => assert.equal(DEFAULT_LIMITS.lockTimeoutMs, Number(chosen.lockTimeoutMs)));
  it('rowCap', () => assert.equal(DEFAULT_LIMITS.rowCap, Number(chosen.rowCap)));
  it('POOL_MAX', () => assert.equal(POOL_MAX, Number(chosen.POOL_MAX)));
  it('IDLE_TIMEOUT_MS', () => assert.equal(IDLE_TIMEOUT_MS, Number(chosen.IDLE_TIMEOUT_MS)));
  it('isolation', () => assert.match(guardBatch(DEFAULT_LIMITS.lockTimeoutMs), new RegExp(`SET TRANSACTION ISOLATION LEVEL ${chosen.isolation};`)));
});
