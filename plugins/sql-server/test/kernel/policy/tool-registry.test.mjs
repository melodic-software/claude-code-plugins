import assert from 'node:assert/strict';
import { mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { after, describe, it } from 'node:test';
import { pathToFileURL } from 'node:url';
import { bindRegistration } from '../../../src/kernel/config/registration.mjs';
import { ToolInputError } from '../../../src/kernel/policy/refusals.mjs';
import { WRITE_TOOLS } from '../../../src/features/write/tools.mjs';
import { createToolRegistry, REQUIRES_USER_INTERACTION } from '../../../src/kernel/policy/tool-registry.mjs';

const REGISTRY_MODULE = new URL('../../../src/kernel/policy/tool-registry.mjs', import.meta.url).href;
const schema = { type: 'object', additionalProperties: false, properties: { database: { type: 'string' } } };
const entry = (name, handler) => ({ definition: { name, inputSchema: schema, annotations: { readOnlyHint: true } }, statementClass: 'read', handler });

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

describe('the annotation rule', () => {
  const tool = (statementClass, annotations, name = 'probe', _meta) => ({
    definition: { name, inputSchema: schema, ...(annotations === undefined ? {} : { annotations }), ...(_meta === undefined ? {} : { _meta }) },
    statementClass,
    handler: async () => {},
  });
  const approved = { [REQUIRES_USER_INTERACTION]: true };

  it('refuses an entry whose annotations are missing or not an object', () => {
    for (const annotations of [undefined, null, [], 'readOnlyHint']) {
      assert.throws(() => createToolRegistry([tool('read', annotations)]), { name: 'TypeError', message: 'the tool probe declares no annotations object' }, JSON.stringify(annotations));
    }
  });

  it('refuses a read or registration annotation set without readOnlyHint true', () => {
    for (const statementClass of ['read', 'registration']) {
      for (const annotations of [{}, { readOnlyHint: false }, { readOnlyHint: 'true' }, { destructiveHint: false }]) {
        assert.throws(
          () => createToolRegistry([tool(statementClass, annotations)]),
          { name: 'TypeError', message: 'the tool probe reaches no write, so its annotations must declare readOnlyHint true' },
          `${statementClass} ${JSON.stringify(annotations)}`,
        );
      }
    }
  });

  it('refuses a write annotation set with readOnlyHint or idempotentHint true', () => {
    for (const annotations of [{ readOnlyHint: true }, { idempotentHint: true }, { destructiveHint: true, idempotentHint: true }]) {
      assert.throws(
        () => createToolRegistry([tool('write', annotations)]),
        { name: 'TypeError', message: 'the tool probe writes, so its annotations must not declare readOnlyHint or idempotentHint true' },
        JSON.stringify(annotations),
      );
    }
  });

  it('refuses a write entry missing destructiveHint true or the approval flag', () => {
    const noDestructive = 'the tool probe writes, so its annotations must declare destructiveHint true';
    const noApproval = `the tool probe writes, so its _meta must set ${REQUIRES_USER_INTERACTION} true`;
    const cases = [
      [{}, approved, noDestructive],
      [{ destructiveHint: false }, approved, noDestructive],
      [{ destructiveHint: true }, undefined, noApproval],
      [{ destructiveHint: true }, { [REQUIRES_USER_INTERACTION]: false }, noApproval],
      [{ destructiveHint: true }, { [REQUIRES_USER_INTERACTION]: 'true' }, noApproval],
    ];
    for (const [annotations, meta, message] of cases) {
      assert.throws(() => createToolRegistry([tool('write', annotations, 'probe', meta)]), { name: 'TypeError', message }, JSON.stringify([annotations, meta]));
    }
  });

  it('registers every write tool the server ships', () => {
    const registry = createToolRegistry(WRITE_TOOLS);
    assert.deepEqual(
      registry.tools.map((definition) => definition.name),
      WRITE_TOOLS.map((entry) => entry.definition.name),
    );
  });

  it('under a valid --no-approval lists write tools without the flag and keeps the rest of their _meta', () => {
    const registry = createToolRegistry([tool('write', { destructiveHint: true }, 'writes', { ...approved, other: 1 }), tool('write', { destructiveHint: true }, 'bare', approved)], { approvalOptOut: true });
    assert.deepEqual(registry.tools.map((definition) => [definition.name, definition._meta]), [['writes', { other: 1 }], ['bare', undefined]]);
    assert.equal(createToolRegistry(WRITE_TOOLS, { approvalOptOut: true }).tools.find(({ name }) => name === 'write')._meta, undefined);
  });

  it('under --no-approval still refuses a config entry without the flag, and keeps the flag on one that has it', () => {
    const configTool = (meta) => tool('config', { destructiveHint: true }, 'configures', meta);
    assert.throws(() => createToolRegistry([configTool(undefined)], { approvalOptOut: true }), {
      name: 'TypeError',
      message: `the tool configures changes the config, so its _meta must set ${REQUIRES_USER_INTERACTION} true`,
    });
    assert.deepEqual(createToolRegistry([configTool(approved)], { approvalOptOut: true }).tools[0]._meta, approved);
  });

  it('accepts annotations that follow the rule for each statement class', () => {
    const registry = createToolRegistry([
      tool('read', { readOnlyHint: true }, 'reads'),
      tool('registration', { readOnlyHint: true }, 'describes'),
      tool('write', { destructiveHint: true }, 'writes', approved),
    ]);
    assert.deepEqual(
      registry.tools.map((definition) => [definition.name, definition.annotations, definition._meta]),
      [
        ['reads', { readOnlyHint: true }, undefined],
        ['describes', { readOnlyHint: true }, undefined],
        ['writes', { destructiveHint: true }, approved],
      ],
    );
  });
});
