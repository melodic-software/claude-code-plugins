// test-scope: plugins/sql-server/.claude-plugin/plugin.json
// test-scope: plugins/sql-server/skills/**
import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { after, afterEach, beforeEach, describe, it } from 'node:test';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { DriverError } from '../../src/kernel/session/driver-error.mjs';
import { call, stack, until } from './stack.mjs';

const PLUGIN = fileURLToPath(new URL('../../', import.meta.url));
const faults = { uncaughtException: 0, unhandledRejection: 0 };
const spies = {
  uncaughtException: () => {
    faults.uncaughtException += 1;
  },
  unhandledRejection: () => {
    faults.unhandledRejection += 1;
  },
};

beforeEach(() => {
  faults.uncaughtException = 0;
  faults.unhandledRejection = 0;
  for (const [event, spy] of Object.entries(spies)) process.on(event, spy);
});
afterEach(() => {
  for (const [event, spy] of Object.entries(spies)) process.off(event, spy);
});

const flag = { on: false };
const read = (s, environment) => s.server.handle(call(1, 'query', { sql: 'SELECT n FROM shop_orders', environment })).then((response) => response.result);

async function bothEnvironmentsStillServe(s) {
  flag.on = false;
  for (const environment of ['alpha', 'beta']) {
    const result = await read(s, environment);
    assert.equal(result.isError, false, `a follow-up call on ${environment} succeeds`);
  }
  await new Promise((resolve) => setTimeout(resolve, 20));
  assert.deepEqual(faults, { uncaughtException: 0, unhandledRejection: 0 });
}

const twoEnvironments = (fields = {}) => ({ alpha: fields, beta: fields });
const rows = (sql, { batch }) => (batch ? undefined : [{ n: 1 }]);

describe('a fault on a known path', () => {
  it('S95 the driver throwing on open is a tool error', async () => {
    const s = stack({ driver: { answer: rows }, environments: twoEnvironments() });
    const open = s.fake.open;
    s.fake.open = (target, options) => {
      if (flag.on) throw new TypeError('open blew up');
      return open(target, options);
    };
    flag.on = true;
    const result = await read(s, 'alpha');
    assert.equal(result.isError, true);
    await bothEnvironmentsStillServe(s);
  });

  it('S95 the driver throwing on a request is a tool error', async () => {
    const s = stack({ driver: { answer: (sql, context) => { if (flag.on && !context.batch) throw new TypeError('request blew up'); return rows(sql, context); } }, environments: twoEnvironments() });
    flag.on = true;
    assert.equal((await read(s, 'alpha')).structuredContent.code, 'internal');
    await bothEnvironmentsStillServe(s);
  });

  it('S95 a rejected request promise is a tool error', async () => {
    const s = stack({ driver: { answer: (sql, context) => (flag.on && !context.batch ? new DriverError('rejected', { kind: 'server', number: 50000 }) : rows(sql, context)) }, environments: twoEnvironments() });
    flag.on = true;
    assert.equal((await read(s, 'alpha')).structuredContent.code, 'server-error');
    await bothEnvironmentsStillServe(s);
  });

  it('S95 an error event on an idle connection is a logged discard', async () => {
    const s = stack({ driver: { answer: rows }, environments: twoEnvironments() });
    await read(s, 'alpha');
    s.fake.state.connections[0].emitError();
    await bothEnvironmentsStillServe(s);
    assert.ok(s.lines.some((line) => /event=discard .*reason=broken/.test(line)));
  });

  it('S95 close() throwing in the idle timer is logged', async () => {
    const s = stack({ driver: { answer: rows, closeThrows: new TypeError('close blew up') }, environments: twoEnvironments({ connection: { idleTimeoutMs: 10 } }) });
    await read(s, 'alpha');
    await until(() => s.lines.some((line) => line.includes('event=close-failed')), 'the close failure line');
    await bothEnvironmentsStillServe(s);
  });

  it('S95 the identity provider crashing is a tool error', async () => {
    const s = stack({ driver: { answer: rows }, environments: twoEnvironments() });
    const [, served] = [...s.served][0];
    const original = served.executor;
    const { createTediousExecutor } = await import('../../src/main.mjs');
    served.executor = createTediousExecutor(served.binding, {
      driverAdapter: s.fake,
      registry: s.registry,
      env: new Proxy({}, { get: () => { if (flag.on) throw new TypeError('the provider crashed'); return 'value'; } }),
    });
    flag.on = true;
    assert.equal((await read(s, 'alpha')).isError, true);
    served.executor = original;
    await bothEnvironmentsStillServe(s);
  });

  it('S95 a malformed row is a tool error and its connection is discarded', async () => {
    const s = stack({ driver: { answer: (sql, context) => (flag.on && !context.batch ? [{ n: { toJSON: () => { throw new TypeError('malformed'); } } }] : rows(sql, context)) }, environments: twoEnvironments() });
    flag.on = true;
    assert.equal((await read(s, 'alpha')).structuredContent.code, 'internal');
    await bothEnvironmentsStillServe(s);
  });
});

describe('a fault no path handles', () => {
  const dir = mkdtempSync(join(tmpdir(), 'sql-server-launch-'));
  const projectDir = mkdtempSync(join(tmpdir(), 'sql-server-project-'));
  after(() => {
    rmSync(dir, { recursive: true, force: true });
    rmSync(projectDir, { recursive: true, force: true });
  });

  it('S95 an unhandled rejection in the server process writes one stderr line and exits non-zero', async () => {
    const config = join(dir, 'config.json');
    writeFileSync(config, JSON.stringify({ schemaVersion: 1, environments: { alpha: { server: 'localhost', databases: ['app'], auth: { type: 'sql-login', user: { env: 'U' }, password: { env: 'P' } } } } }));
    const child = spawn(
      process.execPath,
      ['--import', pathToFileURL(join(PLUGIN, 'test', 'fixtures', 'plant-unhandled-rejection.mjs')).href, join(PLUGIN, 'src', 'launch.mjs'), '--config', config, '--environment', 'alpha'],
      { cwd: projectDir, env: { ...process.env, PLANT_FAULT: '1' }, stdio: ['pipe', 'pipe', 'pipe'] },
    );
    let stderr = '';
    child.stderr.on('data', (chunk) => {
      stderr += chunk;
    });
    const code = await new Promise((resolve) => child.on('exit', resolve));
    const lines = stderr.trimEnd().split('\n');
    assert.notEqual(code, 0);
    assert.equal(lines.length, 1, `one line, got: ${stderr}`);
    assert.match(lines[0], /^sql-server: event=unhandled-rejection error="Error \| at /);
    assert.ok(!stderr.includes('planted fault'), 'the fault text came from outside plugin code, so it is not logged');
  });
});
