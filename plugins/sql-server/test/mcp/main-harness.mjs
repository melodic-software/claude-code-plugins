import assert from 'node:assert/strict';
import { PassThrough } from 'node:stream';
import { createFakeClock } from '../../src/adapters/clock/fake.mjs';
import { createFakeConfigSource } from '../../src/adapters/config/fake.mjs';
import { createFakeDriver } from '../../src/adapters/driver/fake.mjs';
import { main } from '../../src/main.mjs';

export const ENV = { R_USER: 'reader', R_PASSWORD: 'reader-password', W_USER: 'writer', W_PASSWORD: 'writer-password' };
export const READER = { type: 'sql-login', user: { env: 'R_USER' }, password: { env: 'R_PASSWORD' } };
export const WRITER = { type: 'sql-login', user: { env: 'W_USER' }, password: { env: 'W_PASSWORD' } };

/** A result's refusal code, or ok. */
export const code = (result) => (result.isError ? result.structuredContent.code : 'ok');

/**
 * main over stdio with an in-memory config at configPath, a fake driver whose statements return
 * one row, and the given project directory and launch flags after the --environment arguments.
 */
export function startMain({ config, configPath, projectDir, environments = ['alpha', 'beta'], flags = [] }) {
  const fake = createFakeDriver({ answer: (sql, { batch }) => (batch ? undefined : [{ n: 1 }]) });
  const source = createFakeConfigSource(config, { path: configPath });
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
  const argv = ['--config', source.path, ...environments.flatMap((name) => ['--environment', name]), ...flags];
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
    /** The statements the fake server received, guard batches left out. */
    statements: () => fake.log.filter(({ event, batch }) => event === 'request' && !batch).map(({ sql }) => sql),
    listed: async () => JSON.parse((await call('describe_environments')).content[0].text).environments.map(({ environment }) => environment),
    stop: async () => {
      input.end();
      assert.equal(await running, 0);
    },
  };
}
