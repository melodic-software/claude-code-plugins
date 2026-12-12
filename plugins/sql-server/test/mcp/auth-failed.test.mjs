// test-scope: plugins/sql-server/.claude-plugin/plugin.json
// test-scope: plugins/sql-server/skills/**
import assert from 'node:assert/strict';
import { mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { PassThrough } from 'node:stream';
import { after, describe, it } from 'node:test';
import { systemClock } from '../../src/adapters/clock/system.mjs';
import { createFakeDriver } from '../../src/adapters/driver/fake.mjs';
import { main } from '../../src/main.mjs';

const dir = mkdtempSync(join(tmpdir(), 'sql-server-auth-config-'));
const projectDir = mkdtempSync(join(tmpdir(), 'sql-server-auth-project-'));
after(() => {
  rmSync(dir, { recursive: true, force: true });
  rmSync(projectDir, { recursive: true, force: true });
});

// cant-fail-ok: the next step is the user-facing text a person follows to recover, so its words are the contract.
const RE_SIGN_IN =
  'check that the login the config names exists, is enabled and that its secret reference yields its current password; for entra-default, sign in again with the credential source it uses';

describe('S87 (3) an expired sign-in', () => {
  it('S87 (3) an entra-default identity whose sign-in is refused returns auth-failed in the connect phase, naming the re-sign-in step', async () => {
    const path = join(dir, 'config.json');
    writeFileSync(path, JSON.stringify({ schemaVersion: 1, environments: { alpha: { server: 'alpha.example.test', databases: ['app'], auth: { type: 'entra-default' } } } }));
    const driver = createFakeDriver({ connectError: { kind: 'login', number: 18456, message: "Login failed for user '<token-identified principal>'." } });
    const input = new PassThrough();
    const output = new PassThrough();
    let out = '';
    output.on('data', (chunk) => (out += chunk));
    const running = main({
      argv: ['--config', path, '--environment', 'alpha'],
      input,
      output,
      stderr: new PassThrough(),
      projectDir,
      driver,
      clock: systemClock,
      createCredential: () => ({ getToken: async () => ({ token: 'expired', expiresOnTimestamp: 0 }) }),
    });
    input.end(`${JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'tools/call', params: { name: 'query', arguments: { environment: 'alpha', sql: 'SELECT 1 AS one' } } })}\n`);
    assert.equal(await running, 0);
    const { result } = JSON.parse(out);
    const message = "the query call failed: alpha: Login failed for user '<token-identified principal>'.";
    assert.deepEqual(result, {
      content: [{ type: 'text', text: `${message}\n${JSON.stringify({ code: 'auth-failed', environment: 'alpha', phase: 'connect', next: RE_SIGN_IN })}` }],
      structuredContent: { code: 'auth-failed', environment: 'alpha', phase: 'connect', next: RE_SIGN_IN, message },
      isError: true,
    });
  });
});
