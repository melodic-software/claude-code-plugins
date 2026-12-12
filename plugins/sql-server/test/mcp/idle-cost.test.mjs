// test-scope: plugins/sql-server/.claude-plugin/plugin.json
// test-scope: plugins/sql-server/skills/**
import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { PassThrough } from 'node:stream';
import { after, describe, it } from 'node:test';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { createFakeClock } from '../../src/adapters/clock/fake.mjs';
import { createFakeDriver } from '../../src/adapters/driver/fake.mjs';
import { main } from '../../src/main.mjs';
import { until } from './stack.mjs';

const PLUGIN = fileURLToPath(new URL('../../', import.meta.url));
const dir = mkdtempSync(join(tmpdir(), 'sql-server-idle-'));
const projectDir = mkdtempSync(join(tmpdir(), 'sql-server-project-'));
after(() => {
  rmSync(dir, { recursive: true, force: true });
  rmSync(projectDir, { recursive: true, force: true });
});

const configPath = join(dir, 'config.json');
writeFileSync(
  configPath,
  JSON.stringify({
    schemaVersion: 1,
    environments: {
      alpha: {
        server: 'alpha-db.example.test',
        databases: ['app'],
        auth: { type: 'sql-login', user: { env: 'IDLE_USER' }, password: { env: 'IDLE_PASSWORD' } },
        connection: { idleTimeoutMs: 60_000 },
      },
      beta: { server: 'beta-db.example.test', databases: ['app'], auth: { type: 'entra-default' } },
    },
  }),
);
const ARGV = ['--config', configPath, '--environment', 'alpha', '--environment', 'beta'];

describe('an idle registration', () => {
  it('S136 opens nothing and builds no credential through start, tools/list and many idle and breaker windows, and closes its connection after idleTimeoutMs', async () => {
    const driver = createFakeDriver({ rows: [{ n: 1 }] });
    const clock = createFakeClock();
    const credentials = [];
    const input = new PassThrough();
    const output = new PassThrough();
    const answers = [];
    output.on('data', (chunk) => answers.push(...String(chunk).trim().split('\n').map((line) => JSON.parse(line))));
    const running = main({
      argv: ARGV,
      driver,
      clock,
      env: { IDLE_USER: 'reader', IDLE_PASSWORD: 'password' },
      createCredential: (clientId) => credentials.push(clientId),
      input,
      output,
      stderr: new PassThrough(),
      projectDir,
    });
    input.write(`${JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'initialize', params: { protocolVersion: '2025-11-25', capabilities: {}, clientInfo: { name: 'test', version: '1' } } })}\n`);
    input.write(`${JSON.stringify({ jsonrpc: '2.0', id: 2, method: 'tools/list' })}\n`);
    await until(() => answers.length === 2, 'initialize and tools/list');
    for (let i = 0; i < 10; i += 1) clock.advance(300_000);
    await new Promise((resolve) => setImmediate(resolve));
    assert.equal(driver.attempts(), 0, 'no connection opened');
    assert.deepEqual(credentials, [], 'no credential built');
    assert.equal(clock.pending(), 0, 'no timer waits to run a network action');

    input.write(`${JSON.stringify({ jsonrpc: '2.0', id: 3, method: 'tools/call', params: { name: 'query', arguments: { sql: 'SELECT 1 AS n', environment: 'alpha' } } })}\n`);
    await until(() => answers.length === 3, 'the query');
    assert.equal(driver.state.open, 1);
    clock.advance(60_000);
    await until(() => driver.state.open === 0, 'the idle close');
    input.end();
    assert.equal(await running, 0);
  });

  it('S136 neither the driver package nor the identity package is resolved before the first tools/call', async () => {
    const log = join(dir, 'resolved.txt');
    writeFileSync(log, '');
    const child = spawn(
      process.execPath,
      ['--import', pathToFileURL(join(PLUGIN, 'test', 'fixtures', 'resolve-recorder.mjs')).href, join(PLUGIN, 'src', 'launch.mjs'), ...ARGV],
      { cwd: projectDir, env: { ...process.env, RESOLVE_LOG: log }, stdio: ['pipe', 'pipe', 'pipe'] },
    );
    let out = '';
    child.stdout.on('data', (chunk) => {
      out += chunk;
    });
    child.stdin.write(`${JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'initialize', params: { protocolVersion: '2025-11-25', capabilities: {}, clientInfo: { name: 'test', version: '1' } } })}\n`);
    child.stdin.write(`${JSON.stringify({ jsonrpc: '2.0', id: 2, method: 'tools/list' })}\n`);
    await until(() => out.trim().split('\n').length === 2, 'two answers', 10_000);
    child.stdin.end();
    assert.equal(await new Promise((resolve) => child.on('exit', resolve)), 0);
    const resolved = readFileSync(log, 'utf8').split('\n').filter(Boolean);
    assert.ok(resolved.some((specifier) => specifier.endsWith('main.mjs')), 'the recorder saw the server load');
    assert.deepEqual(resolved.filter((specifier) => /^(tedious|@azure\/identity)(\/|$)/.test(specifier)), []);
  });
});
