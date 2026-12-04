import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { bindRegistration } from '../../../src/kernel/config/registration.mjs';
import { decide } from '../../../src/kernel/policy/engine.mjs';
import { ToolInputError } from '../../../src/kernel/policy/refusals.mjs';
import { createToolRegistry } from '../../../src/kernel/policy/tool-registry.mjs';

const READER = { type: 'sql-login', user: { env: 'R_USER' }, password: { env: 'R_PASSWORD' } };
const WRITER = { type: 'sql-login', user: { env: 'W_USER' }, password: { env: 'W_PASSWORD' } };

/** Each equivalence class of an environment's config the policy reads. */
const ENVIRONMENT_CLASSES = {
  'one exact database': { databases: ['app'] },
  'several databases': { databases: ['app', 'reporting'] },
  'a pattern with a default': { databases: ['shop_*'], defaultDatabase: 'shop_main' },
  'only a pattern': { databases: ['shop_*'] },
};
const READ_MODES = ['read-only-principal', 'filtered-admin'];
const LOCAL = [false, true];
const WRITE_CONFIGURED = [false, true];
const WRITE_FLAG = [false, true];
const ENVIRONMENT_ARGUMENT = { omitted: undefined, inside: 'alpha', outside: 'gamma', unsafe: 'al;pha' };
const DATABASE_ARGUMENT = { omitted: undefined, exact: 'app', 'pattern match': 'shop_east', outside: 'master', unsafe: "app'" };
const ALLOW_LIST_SIZES = [1, 2];
const STATEMENT_CLASSES = ['read', 'write'];

function bind(shape, { readMode, local, writeConfigured, writeFlag }) {
  const entry = {
    server: 'localhost',
    auth: READER,
    readMode,
    ...(local ? { local, expect: { serverName: 'alpha-host' } } : {}),
    ...(writeConfigured ? { write: { auth: WRITER } } : {}),
    ...shape,
  };
  const config = { environments: { alpha: entry, beta: { server: 'localhost', databases: ['other'], auth: READER } } };
  return bindRegistration(config, 'alpha', { write: writeFlag && writeConfigured });
}

/**
 * The expected decision, written from the launch and policy contract: a config failure refuses
 * everything; an environment resolves first against the launch allow-list, then the write
 * opt-in, then the database against that environment's list.
 */
function expected({ statementClass, size, environment, database, binding, writeBound }) {
  if (environment === undefined && size > 1) return 'environment-required';
  if (environment !== undefined && environment !== 'alpha') return 'environment-not-allowed';
  if (statementClass === 'write' && !writeBound) return 'write-not-opted-in';
  const { databases } = binding;
  if (database !== undefined) {
    const allowed = databases.includes(database) || (databases.includes('shop_*') && database.startsWith('shop_'));
    return allowed ? { environment: 'alpha', database } : 'database-not-allowed';
  }
  const several = databases.length > 1 || databases[0].includes('*');
  if (statementClass === 'write' && several) return 'database-required';
  return binding.defaultDatabase === undefined ? 'database-required' : { environment: 'alpha', database: binding.defaultDatabase };
}

function outcome(state, statementClass, args) {
  try {
    return decide(state, statementClass, args);
  } catch (error) {
    assert.ok(error instanceof ToolInputError, `decide threw ${error}`);
    return error.code;
  }
}

describe('the policy decision over every class of its inputs', () => {
  let cases = 0;
  for (const [shapeName, shape] of Object.entries(ENVIRONMENT_CLASSES)) {
    it(`an environment with ${shapeName}`, () => {
      const mismatches = [];
      for (const readMode of READ_MODES) {
        for (const local of LOCAL) {
          for (const writeConfigured of WRITE_CONFIGURED) {
            for (const writeFlag of WRITE_FLAG) {
              const binding = bind(shape, { readMode, local, writeConfigured, writeFlag });
              const writeBound = writeFlag && writeConfigured;
              for (const size of ALLOW_LIST_SIZES) {
                const environments = new Map([['alpha', binding]]);
                if (size === 2) environments.set('beta', bindRegistration({ environments: { beta: { server: 'localhost', databases: ['other'], auth: READER } } }, 'beta'));
                for (const statementClass of STATEMENT_CLASSES) {
                  for (const environment of Object.values(ENVIRONMENT_ARGUMENT)) {
                    for (const database of Object.values(DATABASE_ARGUMENT)) {
                      cases += 1;
                      const args = { environment, database };
                      const got = outcome({ environments }, statementClass, args);
                      const want = expected({ statementClass, size, environment, database, binding, writeBound });
                      if (JSON.stringify(got) !== JSON.stringify(want)) {
                        mismatches.push(`${JSON.stringify({ readMode, local, writeConfigured, writeFlag, size, statementClass, ...args })}: ${JSON.stringify(got)} not ${JSON.stringify(want)}`);
                      }
                      const failed = outcome({ failure: 'no config', environments }, statementClass, args);
                      if (failed !== 'config-invalid') mismatches.push(`a config failure gave ${JSON.stringify(failed)}`);
                    }
                  }
                }
              }
            }
          }
        }
      }
      assert.deepEqual(mismatches, []);
    });
  }

  it('ran every combination', () => assert.equal(cases, 4 * 2 * 2 * 2 * 2 * 2 * 2 * 4 * 5));
});

describe('the write block of an environment bound with --write', () => {
  const bindWrite = (write) =>
    bindRegistration(
      { environments: { alpha: { server: 'localhost', databases: ['app'], auth: READER, expect: { serverName: 'alpha-host' }, write: { auth: WRITER, ...write } } } },
      'alpha',
      { write: true },
    );
  const decideWrite = (write, args) => outcome({ write: true, environments: new Map([['alpha', bindWrite(write)]]) }, 'write', args);

  it('with mode off refuses every write as not opted in, naming the environment', () => {
    assert.throws(
      () => decide({ write: true, environments: new Map([['alpha', bindWrite({ mode: 'off' })]]) }, 'write', {}),
      (error) => error.code === 'write-not-opted-in' && error.environment === 'alpha' && /environment alpha has write\.mode off/.test(error.message),
    );
  });

  it('with mode approve, or no mode, lets the write through', () => {
    assert.deepEqual(decideWrite({ mode: 'approve' }, { expectedRows: 3 }), { environment: 'alpha', database: 'app' });
    assert.deepEqual(decideWrite({}, { expectedRows: 3 }), { environment: 'alpha', database: 'app' });
  });

  it('with maxRows refuses a write expecting more rows, and lets one expecting exactly maxRows through', () => {
    assert.equal(decideWrite({ mode: 'approve', maxRows: 5 }, { expectedRows: 6 }), 'expected-rows-above-max');
    assert.deepEqual(decideWrite({ mode: 'approve', maxRows: 5 }, { expectedRows: 5 }), { environment: 'alpha', database: 'app' });
    assert.equal(decideWrite({ maxRows: 0 }, { expectedRows: 1 }), 'expected-rows-above-max');
  });

  it('does not limit a read by maxRows', () => {
    const state = { write: true, environments: new Map([['alpha', bindWrite({ mode: 'approve', maxRows: 0 })]]) };
    assert.deepEqual(outcome(state, 'read', {}), { environment: 'alpha', database: 'app' });
  });
});

describe('an environment a config change closed', () => {
  const config = { environments: { alpha: { server: 'localhost', databases: ['app'], auth: READER }, beta: { server: 'localhost', databases: ['app'], auth: READER } } };
  const closed = new Map([['beta', 'a config reload closed it']]);
  const state = { environments: new Map([['alpha', bindRegistration(config, 'alpha')]]), closed };

  it('refuses every class of call naming it with environment-closed, the reason and the restart, while another environment decides as before', () => {
    for (const statementClass of ['read', 'write']) {
      assert.throws(
        () => decide({ ...state, write: true }, statementClass, { environment: 'beta', database: 'app' }),
        (error) => error.code === 'environment-closed' && error.environment === 'beta' && error.message === 'environment beta refuses every call until the next server start (an /mcp reconnect): a config reload closed it',
      );
    }
    assert.deepEqual(decide(state, 'read', { environment: 'alpha' }), { environment: 'alpha', database: 'app' });
  });

  it('stays in the allow-list: a call naming none lists it, and one serving only it refuses with its reason', () => {
    assert.throws(() => decide(state, 'read', {}), (error) => error.code === 'environment-required' && /must name one: alpha, beta$/.test(error.message));
    assert.throws(() => decide({ environments: new Map(), closed }, 'read', {}), (error) => error.code === 'environment-closed' && error.environment === 'beta');
  });
});

describe('a requested database name that ends in a space', () => {
  const state = { environments: new Map([['alpha', bindRegistration({ environments: { alpha: { server: 'localhost', databases: ['tenant?'], auth: READER } } }, 'alpha')]]) };

  it('is refused before it reaches a ? pattern, since SQL Server drops the space and opens the excluded database', () => {
    assert.equal(outcome(state, 'read', { database: 'tenant ' }), 'database-not-allowed');
  });

  it('is distinct from a name the pattern stands for, which is allowed', () => {
    assert.deepEqual(outcome(state, 'read', { database: 'tenant1' }), { environment: 'alpha', database: 'tenant1' });
  });
});

describe('a fault inside the policy check', () => {
  it('refuses the call with policy-error and never reaches the handler', async () => {
    const binding = bindRegistration({ environments: { alpha: { server: 'localhost', databases: ['app'], auth: READER } } }, 'alpha');
    const broken = { ...binding, allows: () => { throw new Error('matcher fault'); } };
    let reached = false;
    const registry = createToolRegistry([
      {
        definition: { name: 'probe', inputSchema: { type: 'object', additionalProperties: false, properties: { database: { type: 'string' } } }, annotations: { readOnlyHint: true } },
        statementClass: 'read',
        handler: async () => {
          reached = true;
        },
      },
    ]);
    const state = { environments: new Map([['alpha', { binding: broken, executor: {} }]]) };
    await assert.rejects(registry.call(state, 'probe', { database: 'app' }), (error) => {
      assert.ok(error instanceof ToolInputError);
      assert.equal(error.code, 'policy-error');
      assert.equal(error.cause.message, 'matcher fault');
      return true;
    });
    assert.equal(reached, false);
  });
});
