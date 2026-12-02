import assert from 'node:assert/strict';
import { mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { after, describe, it } from 'node:test';
import { pathToFileURL } from 'node:url';
import { bindRegistration } from '../../../src/kernel/config/registration.mjs';
import { ToolInputError } from '../../../src/kernel/policy/refusals.mjs';
import { createToolRegistry } from '../../../src/kernel/policy/tool-registry.mjs';

const REGISTRY_MODULE = new URL('../../../src/kernel/policy/tool-registry.mjs', import.meta.url).href;
const schema = { type: 'object', additionalProperties: false, properties: { database: { type: 'string' } } };
const entry = (name, handler) => ({ definition: { name, inputSchema: schema }, statementClass: 'read', handler });

const auth = { type: 'entra-default' };
const oneEnvironment = (databases) => ({
  environments: new Map([['local', { binding: bindRegistration({ environments: { local: { server: 'localhost', databases, auth } } }, 'local'), executor: {} }]]),
});

const dir = mkdtempSync(join(tmpdir(), 'sql-server-registry-'));
after(() => rmSync(dir, { recursive: true, force: true }));

describe('the tool registry', () => {
  it('fails to load a module whose registry holds an entry with no handler', async () => {
    const module = join(dir, 'no-handler.mjs');
    writeFileSync(
      module,
      `import { createToolRegistry } from ${JSON.stringify(REGISTRY_MODULE)};\n` +
        "export const registry = createToolRegistry([{ definition: { name: 'broken', inputSchema: {} }, statementClass: 'read' }]);\n",
    );
    await assert.rejects(import(pathToFileURL(module).href), { name: 'TypeError', message: 'the tool broken has no handler' });
  });

  it('lists the definitions in entry order and calls only the named entry\'s handler', async () => {
    const called = [];
    const registry = createToolRegistry([
      entry('first', async ({ database }) => called.push(['first', database])),
      entry('second', async ({ database }) => called.push(['second', database])),
    ]);
    assert.deepEqual(
      registry.tools.map((tool) => tool.name),
      ['first', 'second'],
    );
    await registry.call(oneEnvironment(['app', 'other']), 'second', { database: 'other' });
    assert.deepEqual(called, [['second', 'other']]);
  });

  it('refuses a name it holds no entry for, with no fallback handler', async () => {
    const registry = createToolRegistry([entry('only', async () => assert.fail('the only handler ran'))]);
    assert.equal(registry.has('other'), false);
    await assert.rejects(registry.call(oneEnvironment(['app']), 'other', {}), (error) => {
      assert.ok(error instanceof ToolInputError);
      assert.equal(error.message, 'unknown tool other');
      return true;
    });
  });

  it('refuses two entries with one name, and an entry with no statement class', () => {
    assert.throws(() => createToolRegistry([entry('twice', async () => {}), entry('twice', async () => {})]), /the tool twice has two entries/);
    assert.throws(
      () => createToolRegistry([{ definition: { name: 'unclassed', inputSchema: schema }, handler: async () => {} }]),
      /the tool unclassed has no statement class/,
    );
  });
});
