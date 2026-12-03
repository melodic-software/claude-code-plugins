import assert from 'node:assert/strict';
import { mkdirSync, mkdtempSync, realpathSync, rmSync, symlinkSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { PassThrough } from 'node:stream';
import { after, describe, it } from 'node:test';
import { createFakeClock } from '../../src/adapters/clock/fake.mjs';
import { createFakeConfigSource } from '../../src/adapters/config/fake.mjs';
import { createFakeDriver } from '../../src/adapters/driver/fake.mjs';
import { main } from '../../src/main.mjs';

const base = realpathSync.native(mkdtempSync(join(tmpdir(), 'sql-server-fence-main-')));
after(() => rmSync(base, { recursive: true, force: true }));
const allowedRoot = join(base, 'work');
const inside = join(allowedRoot, 'repo');
const outside = join(base, 'elsewhere', 'repo');
for (const dir of [inside, outside]) mkdirSync(dir, { recursive: true });
const linkedOutside = join(allowedRoot, 'link');
symlinkSync(outside, linkedOutside, process.platform === 'win32' ? 'junction' : 'dir');

const ENV = { R_USER: 'reader', R_PASSWORD: 'reader-password', W_USER: 'writer', W_PASSWORD: 'writer-password' };
const READER = { type: 'sql-login', user: { env: 'R_USER' }, password: { env: 'R_PASSWORD' } };
const WRITER = { type: 'sql-login', user: { env: 'W_USER' }, password: { env: 'W_PASSWORD' } };
const config = (top = {}, alpha = {}, beta = {}) => ({
  schemaVersion: 1,
  ...top,
  environments: {
    alpha: { server: 'alpha-db.example.test', databases: ['app'], auth: READER, ...alpha },
    beta: { server: 'beta-db.example.test', databases: ['app'], auth: READER, ...beta },
  },
});

/** main over stdio with an in-memory config, a fake driver and the given project directory. */
function start(initial, projectDir) {
  const fake = createFakeDriver({ answer: (sql, { batch }) => (batch ? undefined : [{ n: 1 }]) });
  const source = createFakeConfigSource(initial, { path: join(base, 'config.json') });
  const input = new PassThrough();
  const output = new PassThrough();
  const stderr = new PassThrough();
  stderr.resume();
  const waiting = new Map();
  let buffer = '';
  output.on('data', (chunk) => {
    buffer += chunk;
    for (let at = buffer.indexOf('\n'); at >= 0; at = buffer.indexOf('\n')) {
      const message = JSON.parse(buffer.slice(0, at));
      buffer = buffer.slice(at + 1);
      waiting.get(message.id)?.(message);
      waiting.delete(message.id);
    }
  });
  const argv = ['--config', source.path, '--environment', 'alpha', '--environment', 'beta'];
  const running = main({ argv, configSource: source, driver: fake, clock: createFakeClock(), env: ENV, input, output, stderr, projectDir, ownerOnly: { protectDirectory: async () => {}, protectFile: async () => {} } });
  let id = 0;
  const call = (name, args = {}) =>
    new Promise((resolve) => {
      id += 1;
      waiting.set(id, (message) => resolve(message.result));
      input.write(`${JSON.stringify({ jsonrpc: '2.0', id, method: 'tools/call', params: { name, arguments: args } })}\n`);
    });
  return {
    fake,
    source,
    call,
    read: (environment) => call('query', { sql: 'SELECT n FROM t', environment }),
    listed: async () => JSON.parse((await call('describe_environments')).content[0].text).environments.map(({ environment }) => environment),
    stop: async () => {
      input.end();
      assert.equal(await running, 0);
    },
  };
}

const code = (result) => (result.isError ? result.structuredContent.code : 'ok');

describe('allowedProjectRoots fences each call by the session project directory', () => {
  it('runs a call from a project inside a listed root', async () => {
    const s = start(config({ allowedProjectRoots: [allowedRoot] }), inside);
    assert.equal(code(await s.read('alpha')), 'ok');
    assert.deepEqual(await s.listed(), ['alpha', 'beta']);
    await s.stop();
  });

  it('refuses every call from a project outside the roots before any connection, naming the project and the root count only', async () => {
    const s = start(config({ allowedProjectRoots: [allowedRoot, join(base, 'other-root')] }), outside);
    const refused = await s.read('alpha');
    assert.equal(code(refused), 'project-not-allowed');
    assert.equal(refused.structuredContent.environment, 'alpha');
    assert.match(refused.content[0].text, new RegExp(`project directory ${realpathSync.native(outside).replaceAll('\\', '\\\\')} is not inside any of the 2 allowedProjectRoots`));
    assert.doesNotMatch(refused.content[0].text, /other-root/);
    for (const [name, args] of [
      ['list_objects', { environment: 'beta' }],
      ['describe_object', { environment: 'beta', name: 't' }],
    ]) assert.equal(code(await s.call(name, args)), 'project-not-allowed', name);
    assert.deepEqual(await s.listed(), [], 'describe_environments lists no environment the project is fenced from');
    assert.equal(s.fake.connects(), 0);
    assert.equal(s.fake.sends(), 0);
    await s.stop();
  });

  it('resolves a project directory reached through a link inside a root to where it points, outside', async () => {
    const s = start(config({ allowedProjectRoots: [allowedRoot] }), linkedOutside);
    assert.equal(code(await s.read('alpha')), 'project-not-allowed');
    assert.equal(s.fake.connects(), 0);
    await s.stop();
  });

  it("lets an environment's own list replace the top-level one, and leaves an environment with neither unfenced", async () => {
    const s = start(config({ allowedProjectRoots: [join(base, 'elsewhere')] }, { allowedProjectRoots: [allowedRoot] }), inside);
    assert.equal(code(await s.read('alpha')), 'ok');
    assert.equal(code(await s.read('beta')), 'project-not-allowed');
    assert.deepEqual(await s.listed(), ['alpha']);
    await s.stop();
    const unfenced = start(config({}, { allowedProjectRoots: [allowedRoot] }), outside);
    assert.equal(code(await unfenced.read('alpha')), 'project-not-allowed');
    assert.equal(code(await unfenced.read('beta')), 'ok');
    await unfenced.stop();
  });

  it('refuses apply_config while the project is fenced from any served environment', async () => {
    const initial = config({}, { allowedProjectRoots: [allowedRoot] });
    const s = start(initial, outside);
    const fingerprint = JSON.parse((await s.call('describe_environments')).content[0].text).fingerprint;
    const applied = await s.call('apply_config', { configText: JSON.stringify(config()), expectedFingerprint: fingerprint });
    assert.equal(code(applied), 'project-not-allowed');
    assert.equal(s.source.counts.replaces, 0);
    await s.stop();
  });

  it('applies a narrowing reload on the next call (adding the key, dropping a root) and holds a widening one (adding a root, removing the key) until restart', async () => {
    const s = start(config(), outside);
    assert.equal(code(await s.read('alpha')), 'ok');
    s.source.set(config({ allowedProjectRoots: [allowedRoot, join(base, 'elsewhere')] }));
    assert.equal(code(await s.read('alpha')), 'ok', 'a fence that holds the project applies and allows it');
    s.source.set(config({ allowedProjectRoots: [allowedRoot] }));
    assert.equal(code(await s.read('alpha')), 'project-not-allowed', 'dropping the root that held the project applies on the next call');
    s.source.set(config({ allowedProjectRoots: [allowedRoot, join(base, 'elsewhere')] }));
    const held = await s.read('alpha');
    assert.equal(code(held), 'project-not-allowed', 'adding a root waits for restart');
    assert.ok(held.structuredContent.pendingWidening.includes('/allowedProjectRoots'));
    s.source.set(config());
    assert.equal(code(await s.read('alpha')), 'project-not-allowed', 'removing the key waits for restart');
    assert.equal(s.fake.connects(), 1);
    await s.stop();
  });

  it('holds a per-environment list that replaces a root with another, and applies one that only drops roots', async () => {
    const s = start(config({}, { allowedProjectRoots: [allowedRoot, join(base, 'elsewhere')] }), inside);
    s.source.set(config({}, { allowedProjectRoots: [join(base, 'elsewhere'), join(base, 'third')] }));
    assert.equal(code(await s.read('alpha')), 'ok', 'a list that adds and drops waits whole');
    s.source.set(config({}, { allowedProjectRoots: [join(base, 'elsewhere')] }));
    assert.equal(code(await s.read('alpha')), 'project-not-allowed');
    await s.stop();
  });
});
