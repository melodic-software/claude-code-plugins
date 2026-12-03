// test-scope: plugins/sql-server/schemas/config.v1.schema.json
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { describe, it } from 'node:test';
import { isDeepStrictEqual } from 'node:util';
import { effectiveSettings } from '../../../src/kernel/config/defaults.mjs';
import { mergeDefaults } from '../../../src/kernel/config/merge.mjs';
import { ConfigError, createConfigParser } from '../../../src/kernel/config/model.mjs';
import { bindRegistration, bindReload } from '../../../src/kernel/config/registration.mjs';
import { classifyConfigDiff, planReload } from '../../../src/kernel/policy/config-diff.mjs';
import { writeMustNameDatabase } from '../../../src/kernel/policy/engine.mjs';
import { compileAllowList, isPattern } from '../../../src/kernel/policy/patterns.mjs';

const schema = JSON.parse(readFileSync(new URL('../../../schemas/config.v1.schema.json', import.meta.url), 'utf8'));
const parse = createConfigParser(schema);
/** The first problem the parser finds in a config, or undefined. */
const validate = (config) => {
  try {
    parse(structuredClone(config));
    return undefined;
  } catch (error) {
    if (!(error instanceof ConfigError)) throw error;
    return error.message;
  }
};

const READER = { type: 'sql-login', user: { env: 'R_USER' }, password: { env: 'R_PASSWORD' } };
const WRITER = { type: 'sql-login', user: { env: 'W_USER' }, password: { env: 'W_PASSWORD' } };
const A = '/environments/alpha';
// cant-fail-ok: each reason is the user-facing text an environment-closed refusal names (README "Config reload"), so its words are the contract.
const LIST_REPLACED = 'a config reload replaced its databases list with one that keeps no database already listed, so removing the old names would leave none';
const ENVIRONMENTS_REPLACED = 'a config reload names no environment already served, so removing the old ones would leave none';

const base = () => ({
  schemaVersion: 1,
  environments: {
    alpha: { server: 'db.example.test', databases: ['app', 'reporting', 'sales'], auth: structuredClone(READER), limits: { rowCap: 100, requestTimeoutMs: 20_000 } },
    beta: { server: 'db.example.test', databases: ['shop_*'], defaultDatabase: 'shop_main', auth: structuredClone(READER) },
  },
});
const edited = (edit, from = base()) => {
  const copy = structuredClone(from);
  edit(copy);
  return copy;
};
const pointersOf = (changes) => changes.map(({ pointer }) => pointer);

describe('planReload', () => {
  it('puts the new config in force whole when nothing widens', () => {
    const next = edited((c) => (c.environments.alpha.limits.rowCap = 50));
    const plan = planReload(base(), next, validate);
    assert.equal(plan.config, next);
    assert.deepEqual(pointersOf(plan.applied), [`${A}/limits/rowCap`]);
    assert.deepEqual([plan.widening, plan.held], [[], []]);
  });

  it('applies each narrowing key of a mixed change and keeps each widening key at its value in force', () => {
    const previous = base();
    const next = edited((c) => {
      c.environments.alpha.limits.rowCap = 50;
      c.environments.alpha.databases = ['app', 'reporting', 'extra'];
      delete c.environments.beta;
      c.environments.alpha.server = 'other.example.test';
    });
    const plan = planReload(previous, next, validate);
    assert.deepEqual(pointersOf(plan.applied), [`${A}/databases`, `${A}/limits/rowCap`, '/environments/beta']);
    assert.deepEqual(pointersOf(plan.widening), [`${A}/databases`, `${A}/server`]);
    assert.deepEqual(plan.config, edited((c) => {
      c.environments.alpha.limits.rowCap = 50;
      c.environments.alpha.databases = ['app', 'reporting'];
      delete c.environments.beta;
    }), 'the removed database is gone and the added one waits');
    assert.deepEqual(previous, base(), 'the config in force is never changed in place');
  });

  it('applies a removal that moves the default database, and a defaultDatabase the removal forces', () => {
    const previous = edited((c) => (c.environments.alpha.defaultDatabase = 'app'));
    const next = edited((c) => {
      c.environments.alpha.databases = ['reporting', 'sales'];
      c.environments.alpha.defaultDatabase = 'sales';
    }, previous);
    const plan = planReload(previous, next, validate);
    assert.equal(plan.config, next);
    assert.deepEqual(plan.applied.map(({ pointer, rule }) => [pointer, rule]), [
      [`${A}/databases`, 'database-removed'],
      [`${A}/defaultDatabase`, 'default-database-removed'],
    ]);
  });

  it('drops a defaultDatabase that names an added database while the removal applies and the addition waits', () => {
    const previous = edited((c) => (c.environments.alpha.defaultDatabase = 'app'));
    const next = edited((c) => {
      c.environments.alpha.databases = ['reporting', 'extra'];
      c.environments.alpha.defaultDatabase = 'extra';
    }, previous);
    const plan = planReload(previous, next, validate);
    assert.deepEqual(plan.config.environments.alpha.databases, ['reporting']);
    assert.equal(Object.hasOwn(plan.config.environments.alpha, 'defaultDatabase'), false);
    assert.deepEqual(plan.applied.map(({ pointer, kind }) => [pointer, kind]), [
      [`${A}/databases`, 'changed'],
      [`${A}/defaultDatabase`, 'removed'],
    ]);
    assert.deepEqual(plan.widening.map(({ pointer, rule }) => [pointer, rule]), [
      [`${A}/databases`, 'database-added'],
      [`${A}/defaultDatabase`, 'widening-default'],
    ]);
  });

  it("lowers one environment's limits on the next call while another environment's raise waits", () => {
    const previous = edited((c) => {
      c.environments.alpha.limits.lockTimeoutMs = 10_000;
      c.environments.beta.limits = { lockTimeoutMs: 1_000 };
    });
    const next = edited((c) => {
      c.environments.alpha.limits.requestTimeoutMs = 8_000;
      c.environments.alpha.limits.lockTimeoutMs = 5_000;
      c.environments.alpha.limits.rowCap = 50;
      c.environments.beta.limits.lockTimeoutMs = 2_000;
    }, previous);
    const plan = planReload(previous, next, validate);
    assert.deepEqual(pointersOf(plan.applied), [`${A}/limits/lockTimeoutMs`, `${A}/limits/requestTimeoutMs`, `${A}/limits/rowCap`]);
    assert.deepEqual(pointersOf(plan.widening), ['/environments/beta/limits/lockTimeoutMs']);
    assert.deepEqual(plan.held, []);
    assert.deepEqual(plan.config.environments.alpha.limits, next.environments.alpha.limits);
    assert.equal(plan.config.environments.beta.limits.lockTimeoutMs, 1_000);
  });

  it('applies a lowered defaults limit whose raise for another environment rests on a held override', () => {
    // beta's own rowCap removal waits, so beta keeps 100 and the lowered default reaches only alpha.
    const previous = edited((c) => {
      c.defaults = { limits: { rowCap: 800 } };
      c.environments.beta.limits = { rowCap: 100 };
    });
    const next = edited((c) => {
      c.defaults.limits.rowCap = 300;
      delete c.environments.beta.limits;
    }, previous);
    assert.deepEqual(pointersOf(classifyConfigDiff(previous, next).widening), ['/defaults/limits/rowCap', '/environments/beta/limits/rowCap'], 'the classifier calls both widening');
    const plan = planReload(previous, next, validate);
    assert.deepEqual(plan.applied.map(({ pointer, rule }) => [pointer, rule]), [['/defaults/limits/rowCap', 'limit-lowered']]);
    assert.deepEqual(pointersOf(plan.widening), ['/environments/beta/limits/rowCap']);
    assert.equal(plan.config.environments.beta.limits.rowCap, 100);
  });

  it('holds a narrowing key that widens once a held key is left out, and names why', () => {
    const previous = edited((c) => (c.environments.alpha.limits.wallClockMs = 30_000));
    const next = edited((c) => {
      delete c.environments.alpha.limits.wallClockMs;
      c.environments.alpha.connection = { connectTimeoutMs: 5_000 };
      c.environments.alpha.limits.rowCap = 50;
    }, previous);
    assert.deepEqual(pointersOf(classifyConfigDiff(previous, next).narrowing), [`${A}/limits/rowCap`, `${A}/limits/wallClockMs`], 'the classifier calls both narrowing');
    const plan = planReload(previous, next, validate);
    assert.deepEqual(pointersOf(plan.applied), [`${A}/limits/rowCap`]);
    assert.deepEqual(pointersOf(plan.held), [`${A}/limits/wallClockMs`]);
    assert.deepEqual(pointersOf(plan.widening), [`${A}/connection/connectTimeoutMs`]);
    assert.match(plan.reason, /each would widen access/);
    assert.equal(plan.config.environments.alpha.limits.wallClockMs, 30_000);
  });

  it('applies a narrowing key that is safe only after a later one applies', () => {
    // Removing defaults.limits.wallClockMs alone gives beta 30000 + 15000 ms, above 40000; once
    // beta's requestTimeoutMs, later by pointer, is lowered, the removal lowers every environment.
    const previous = edited((c) => {
      c.defaults = { limits: { wallClockMs: 40_000 } };
      c.environments.beta.limits = { requestTimeoutMs: 30_000 };
    });
    const next = edited((c) => {
      delete c.defaults;
      c.environments.beta.limits.requestTimeoutMs = 10_000;
      c.environments.alpha.server = 'other.example.test';
    }, previous);
    const plan = planReload(previous, next, validate);
    assert.deepEqual(pointersOf(plan.applied), ['/defaults/limits/wallClockMs', '/environments/beta/limits/requestTimeoutMs']);
    assert.deepEqual(plan.held, []);
    assert.equal(Object.hasOwn(plan.config, 'defaults'), false);
  });

  it('closes the environment of a databases list that keeps no name already listed and applies the rest of the change, a revocation in another environment included', () => {
    const previous = edited((c) => (c.environments.beta.write = { auth: structuredClone(WRITER), mode: 'off' }));
    const next = edited((c) => {
      c.environments.alpha.databases = ['extra'];
      c.environments.alpha.limits.rowCap = 50;
      delete c.environments.beta.write;
    }, previous);
    const plan = planReload(previous, next, validate);
    assert.deepEqual(plan.applied.map(({ pointer, rule }) => [pointer, rule]), [
      [`${A}/databases`, 'environment-closed'],
      [`${A}/limits/rowCap`, 'limit-lowered'],
      ['/environments/beta/write', 'write-block-removed'],
    ]);
    assert.deepEqual(plan.held, []);
    assert.deepEqual(plan.widening.map(({ pointer, rule }) => [pointer, rule]), [[`${A}/databases`, 'database-added']]);
    assert.deepEqual(plan.closed, [{ environment: 'alpha', reason: LIST_REPLACED }]);
    assert.deepEqual(plan.config, edited((c) => {
      c.environments.alpha.limits.rowCap = 50;
      delete c.environments.beta.write;
    }, previous), "alpha's list keeps its value in force, since the closure refuses every call to it");
    assert.equal(Object.hasOwn(plan, 'reason'), false);
  });

  it('closes the environment of a renamed single database and of a pattern narrowed to a name while the rest applies', () => {
    for (const [from, to] of [[['app'], ['app2']], [['app*'], ['app']]]) {
      const previous = edited((c) => (c.environments.alpha.databases = from));
      const next = edited((c) => {
        c.environments.alpha.databases = to;
        c.environments.alpha.limits.rowCap = 50;
      }, previous);
      const plan = planReload(previous, next, validate);
      assert.deepEqual(plan.applied.map(({ pointer, rule }) => [pointer, rule]), [[`${A}/databases`, 'environment-closed'], [`${A}/limits/rowCap`, 'limit-lowered']], to[0]);
      assert.deepEqual([plan.held, pointersOf(plan.widening)], [[], [`${A}/databases`]], to[0]);
      assert.deepEqual(plan.closed.map(({ environment }) => environment), ['alpha'], to[0]);
      assert.deepEqual(plan.config.environments.alpha.databases, from, to[0]);
    }
  });

  it('closes the environment when the replaced list is all the change holds', () => {
    const previous = base();
    const plan = planReload(previous, edited((c) => (c.environments.alpha.databases = ['extra'])), validate);
    assert.deepEqual(plan.config, previous);
    assert.deepEqual(plan.applied.map(({ pointer, rule }) => [pointer, rule]), [[`${A}/databases`, 'environment-closed']]);
    assert.deepEqual([plan.held, pointersOf(plan.widening)], [[], [`${A}/databases`]]);
    assert.deepEqual(plan.closed, [{ environment: 'alpha', reason: LIST_REPLACED }]);
  });

  it("closes each environment when an edit replaces every environment's databases list", () => {
    const next = edited((c) => {
      c.environments.alpha.databases = ['extra'];
      c.environments.beta.databases = ['shop_main'];
    });
    const plan = planReload(base(), next, validate);
    assert.deepEqual(plan.closed.map(({ environment }) => environment), ['alpha', 'beta']);
    assert.deepEqual(plan.config.environments, base().environments);
    assert.deepEqual(pointersOf(plan.widening), [`${A}/databases`, '/environments/beta/databases']);
  });

  it('closes every environment an edit replaces, applies the rest, and holds the added one', () => {
    const previous = edited((c) => (c.defaults = { limits: { rowCap: 500 } }));
    const next = edited((c) => {
      c.defaults.limits.rowCap = 50;
      c.environments = { gamma: c.environments.beta };
    }, previous);
    const plan = planReload(previous, next, validate);
    assert.deepEqual(plan.applied.map(({ pointer, rule }) => [pointer, rule]), [
      ['/defaults/limits/rowCap', 'limit-lowered'],
      [A, 'environment-closed'],
      ['/environments/beta', 'environment-closed'],
    ]);
    assert.deepEqual(plan.held, []);
    assert.deepEqual(plan.widening.map(({ pointer, rule }) => [pointer, rule]), [['/environments/gamma', 'environment-added']]);
    assert.deepEqual(plan.closed, [
      { environment: 'alpha', reason: ENVIRONMENTS_REPLACED },
      { environment: 'beta', reason: ENVIRONMENTS_REPLACED },
    ]);
    assert.deepEqual(plan.config, edited((c) => (c.defaults.limits.rowCap = 50), previous));
    assert.equal(validate(plan.config), undefined);
  });

  it('removes an environment, closing none, while another stays served', () => {
    const plan = planReload(base(), edited((c) => {
      c.environments = { alpha: c.environments.alpha, gamma: c.environments.beta };
    }), validate);
    assert.deepEqual(plan.applied.map(({ pointer, rule }) => [pointer, rule]), [['/environments/beta', 'environment-removed']]);
    assert.deepEqual(plan.closed, []);
    assert.equal(Object.hasOwn(plan.config.environments, 'beta'), false);
  });

  it('holds the whole change when the config built from its narrowing keys breaks a rule, naming the problem', () => {
    const previous = base();
    const next = edited((c) => {
      c.environments.alpha.limits.rowCap = 50;
      c.environments.alpha.server = 'other.example.test';
    });
    const plan = planReload(previous, next, (config) => (config === previous ? undefined : `${A}/limits/rowCap: a rule the built config breaks`));
    assert.equal(plan.config, previous);
    assert.deepEqual(plan.applied, []);
    assert.deepEqual(plan.closed, []);
    assert.deepEqual(plan.held.map(({ pointer, rule }) => [pointer, rule]), [[`${A}/limits/rowCap`, 'limit-lowered']]);
    assert.deepEqual(plan.widening.map(({ pointer, rule }) => [pointer, rule]), [[`${A}/server`, 'endpoint-changed']]);
    assert.equal(plan.reason, `the narrowing keys applied alone do not make a valid config: ${A}/limits/rowCap: a rule the built config breaks`);
  });

  it('holds the whole change when its narrowing keys alone leave a lockTimeoutMs at or above requestTimeoutMs, under the real parser', () => {
    // alpha's own requestTimeoutMs removal narrows alone (20000 to the default in force, 10000), while
    // the raised default it would inherit widens beta and waits; alone it leaves lockTimeoutMs 12000 above it.
    const previous = edited((c) => {
      c.defaults = { limits: { requestTimeoutMs: 10_000 } };
      c.environments.alpha.limits.lockTimeoutMs = 12_000;
    });
    const next = edited((c) => {
      c.defaults.limits.requestTimeoutMs = 15_000;
      delete c.environments.alpha.limits.requestTimeoutMs;
    }, previous);
    assert.deepEqual([validate(previous), validate(next)], [undefined, undefined]);
    const plan = planReload(previous, next, validate);
    assert.equal(plan.config, previous);
    assert.deepEqual([plan.applied, plan.closed], [[], []]);
    assert.deepEqual(plan.held.map(({ pointer, rule }) => [pointer, rule]), [[`${A}/limits/requestTimeoutMs`, 'limit-lowered']]);
    assert.deepEqual(plan.widening.map(({ pointer, rule }) => [pointer, rule]), [['/defaults/limits/requestTimeoutMs', 'limit-raised']]);
    assert.match(plan.reason, /^the narrowing keys applied alone do not make a valid config: [\s\S]*\/environments\/alpha\/limits\/lockTimeoutMs: must be below requestTimeoutMs/);
  });

  it('holds the whole change when checking the built config throws', () => {
    const next = edited((c) => {
      c.environments.alpha.limits.rowCap = 50;
      c.environments.alpha.server = 'other.example.test';
    });
    const plan = planReload(base(), next, () => {
      throw new Error('boom');
    });
    assert.deepEqual([plan.applied, pointersOf(plan.held)], [[], [`${A}/limits/rowCap`]]);
    assert.match(plan.reason, /could not be applied alone/);
  });

  it('creates a missing container for an added narrowing key and drops one a removal empties', () => {
    const added = edited((c) => {
      c.defaults = { limits: { rowCap: 50 } };
      c.environments.beta.server = 'other.example.test';
    });
    assert.deepEqual(planReload(base(), added, validate).config.defaults, { limits: { rowCap: 50 } });
    const previous = edited((c) => (c.defaults = { limits: { rowCap: 5_000 } }));
    const removed = edited((c) => (c.environments.beta.server = 'other.example.test'));
    const plan = planReload(previous, removed, validate);
    assert.deepEqual(pointersOf(plan.applied), ['/defaults/limits/rowCap']);
    assert.equal(Object.hasOwn(plan.config, 'defaults'), false);
  });

  it('holds a first valid config whole', () => {
    const plan = planReload(undefined, base(), validate);
    assert.equal(plan.config, undefined);
    assert.deepEqual(pointersOf(plan.widening), ['']);
  });
});

/** mulberry32: a seeded generator, so a failing pair is reproducible from its seed. */
function random(seed) {
  let state = seed >>> 0;
  return () => {
    state = (state + 0x6d2b79f5) >>> 0;
    let t = state;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4_294_967_296;
  };
}
const pick = (next, list) => list[Math.floor(next() * list.length)];

const PROPERTY_BASE = () => ({
  schemaVersion: 1,
  defaults: { limits: { requestTimeoutMs: 20_000, lockTimeoutMs: 2_000, rowCap: 500, wallClockMs: 30_000 } },
  environments: {
    alpha: {
      server: 'localhost',
      local: true,
      expect: { serverName: 'ALPHA' },
      databases: ['app', 'reporting', 'sales'],
      auth: structuredClone(READER),
      write: { auth: structuredClone(WRITER), mode: 'off', maxRows: 50 },
      limits: { rowCap: 100 },
    },
    beta: { server: 'db.example.test', databases: ['shop_*'], defaultDatabase: 'shop_main', auth: structuredClone(READER) },
  },
});

const limitsOf = (c, where) => {
  const owner = where === 'defaults' ? (c.defaults ??= {}) : c.environments[where];
  return owner === undefined ? undefined : (owner.limits ??= {});
};
const connectionOf = (c, where) => {
  const owner = where === 'defaults' ? (c.defaults ??= {}) : c.environments[where];
  return owner === undefined ? undefined : (owner.connection ??= {});
};
const setOrDelete = (next, target, key, values) => {
  if (target === undefined) return;
  const value = pick(next, [...values, undefined]);
  if (value === undefined) delete target[key];
  else target[key] = value;
};

/** One edit per key class the classifier rules on: limits, the endpoint, auth, databases, the write block and mode, maxRows, expect, TLS, environments, retry. */
const EDITS = [
  (c, next) => setOrDelete(next, limitsOf(c, pick(next, ['defaults', 'alpha', 'beta'])), pick(next, ['requestTimeoutMs', 'lockTimeoutMs', 'rowCap', 'wallClockMs']), [500, 1_500, 4_000, 12_000, 25_000, 40_000]),
  (c, next) => setOrDelete(next, connectionOf(c, pick(next, ['defaults', 'alpha', 'beta'])), 'connectTimeoutMs', [2_000, 5_000, 15_000, 30_000]),
  // A derived limit: without wallClockMs, an environment gets requestTimeoutMs plus connectTimeoutMs.
  (c, next) => {
    const where = pick(next, ['defaults', 'alpha', 'beta']);
    delete limitsOf(c, where)?.wallClockMs;
    const connection = connectionOf(c, where);
    if (connection !== undefined) connection.connectTimeoutMs = pick(next, [2_000, 5_000]);
  },
  (c, next) => {
    const alpha = c.environments.alpha;
    if (alpha === undefined) return;
    alpha.databases = pick(next, [['app', 'reporting', 'sales'], ['app', 'reporting'], ['app', 'sales'], ['app', 'reporting', 'sales', 'extra'], ['app', 'sales_*']]);
  },
  (c, next) => {
    const alpha = c.environments.alpha;
    if (alpha === undefined) return;
    const choice = pick(next, ['off', 'approve', 'none', 'unset']);
    if (choice === 'none') delete alpha.write;
    else {
      alpha.write ??= { auth: structuredClone(WRITER) };
      if (choice === 'unset') delete alpha.write.mode;
      else alpha.write.mode = choice;
    }
  },
  (c, next) => setOrDelete(next, c.environments.alpha?.write, 'maxRows', [10, 50, 200]),
  (c, next) => {
    const alpha = c.environments.alpha;
    if (alpha === undefined) return;
    if (next() < 0.5) delete alpha.expect;
    else alpha.expect = { serverName: 'ALPHA' };
  },
  (c, next) => setOrDelete(next, connectionOf(c, pick(next, ['defaults', 'alpha'])), 'trustServerCertificate', [true, false]),
  (c, next) => {
    if (c.environments.beta !== undefined) c.environments.beta.server = pick(next, ['db.example.test', 'other.example.test']);
  },
  (c, next) => {
    if (c.environments.beta !== undefined) c.environments.beta.auth.user = { env: pick(next, ['R_USER', 'R_USER_2']) };
  },
  (c, next) => {
    if (next() < 0.5) delete c.environments.beta;
    else c.environments.beta ??= structuredClone(PROPERTY_BASE().environments.beta);
  },
  (c, next) => setOrDelete(next, (c.environments.alpha ?? {}).retry ??= {}, 'maxRetries', [0, 1, 3]),
  // The default database moves, or the list stops being several: the first name dropped, a reorder, one name left.
  (c, next) => {
    const alpha = c.environments.alpha;
    if (alpha !== undefined) alpha.databases = pick(next, [['reporting', 'sales'], ['sales', 'app', 'reporting'], ['app'], ['reporting']]);
  },
  (c, next) => setOrDelete(next, c.environments.alpha, 'defaultDatabase', ['app', 'reporting', 'sales']),
  (c, next) => {
    const owner = pick(next, ['defaults', 'alpha']);
    setOrDelete(next, owner === 'defaults' ? (c.defaults ??= {}) : c.environments.alpha, 'readMode', ['read-only-principal', 'filtered-admin']);
  },
  (c, next) => setOrDelete(next, c.environments.alpha === undefined ? undefined : (c.environments.alpha.read ??= {}), 'validate', [true, false]),
  (c, next) => setOrDelete(next, c.environments.alpha, 'local', [true]),
  (c, next) => {
    const [key, values] = pick(next, [['encrypt', ['strict', 'mandatory']], ['hostNameInCertificate', ['alpha.example.test']], ['caFile', ['/etc/ssl/alpha.pem']]]);
    setOrDelete(next, connectionOf(c, pick(next, ['defaults', 'alpha'])), key, values);
  },
  (c, next) => {
    const write = c.environments.alpha?.write;
    if (write !== undefined) write.auth.user = { env: pick(next, ['W_USER', 'W_USER_2']) };
  },
];

const mutate = (from, next, count) => {
  const copy = structuredClone(from);
  for (let i = 0; i < count; i += 1) pick(next, EDITS)(copy, next);
  return copy;
};

const effective = (config, name) => effectiveSettings(mergeDefaults(config.defaults, config.environments[name]));
const LIMITS = ['requestTimeoutMs', 'wallClockMs', 'lockTimeoutMs', 'rowCap'];
const ceiling = (value) => value ?? Number.POSITIVE_INFINITY;
const valueAt = (config, pointer) =>
  pointer
    .split('/')
    .slice(1)
    .reduce((node, key) => (node !== null && typeof node === 'object' ? node[key.replaceAll('~1', '/').replaceAll('~0', '~')] : undefined), config);
const writesOpen = (entry) => entry.write !== undefined && entry.write.mode !== 'off';
/** The database a call that names none gets: defaultDatabase, else the first item when it is a name. */
const resolvedDefault = (entry) => entry.defaultDatabase ?? (isPattern(entry.databases[0]) ? undefined : entry.databases[0]);
const trusts = (config, name) => mergeDefaults(config.defaults, config.environments[name]).connection.trustServerCertificate === true;

/**
 * Each way `applied` could give an environment more than `bound` gives it, judged on values each
 * call gets and never by the classifier: an environment it lacks, a higher effective limit, a
 * database not listed, open writes, a higher maxRows, a lost expect, looser TLS, a local flag,
 * unchecked reads or optional encryption `bound` lacks; and, where any change widens and so only
 * `bound`'s value is safe (`exact`), another endpoint, principal, write principal, read mode after
 * the defaults merge, encryption between strict and mandatory, CA file, certificate name, connect
 * timeout or retry setting. Where a call naming no database runs is
 * judged on the bindings (targetsMoved).
 */
function widerThan(applied, bound, { exact = true } = {}) {
  const found = [];
  for (const name of Object.keys(applied.environments)) {
    const entry = applied.environments[name];
    const other = bound.environments[name];
    if (other === undefined) {
      found.push(`${name}: environment`);
      continue;
    }
    const [mine, theirs] = [effective(applied, name), effective(bound, name)];
    const [merged, boundMerged] = [mergeDefaults(applied.defaults, entry), mergeDefaults(bound.defaults, other)];
    // local, an unchecked read and encrypt optional are relaxations: holding one bound lacks is wider; dropping one is not.
    if (entry.local === true && other.local !== true) found.push(`${name}: local`);
    if (merged.read.validate === false && boundMerged.read.validate !== false) found.push(`${name}: read validate`);
    if (mine.connection.encrypt === 'optional' && theirs.connection.encrypt !== 'optional') found.push(`${name}: encrypt`);
    if (exact) {
      for (const key of ['server', 'port', 'auth']) {
        if (JSON.stringify(entry[key]) !== JSON.stringify(other[key])) found.push(`${name}: ${key}`);
      }
      if (entry.write !== undefined && other.write !== undefined && JSON.stringify(entry.write.auth) !== JSON.stringify(other.write.auth)) found.push(`${name}: write auth`);
      if (merged.readMode !== boundMerged.readMode) found.push(`${name}: readMode`);
      if (mine.connection.encrypt !== theirs.connection.encrypt && theirs.connection.encrypt !== 'optional' && mine.connection.encrypt !== 'optional') found.push(`${name}: encrypt`);
      for (const key of ['caFile', 'hostNameInCertificate', 'connectTimeoutMs']) {
        if (mine.connection[key] !== theirs.connection[key]) found.push(`${name}: ${key}`);
      }
      if (JSON.stringify(mine.retry) !== JSON.stringify(theirs.retry)) found.push(`${name}: retry`);
    }
    for (const key of LIMITS) if (mine.limits[key] > theirs.limits[key]) found.push(`${name}: ${key}`);
    if (entry.databases.some((item) => !other.databases.includes(item))) found.push(`${name}: databases`);
    if (writesOpen(entry) && !writesOpen(other)) found.push(`${name}: write open`);
    if (entry.write !== undefined && other.write === undefined) found.push(`${name}: write block`);
    if (entry.write !== undefined && other.write !== undefined && ceiling(entry.write.maxRows) > ceiling(other.write.maxRows)) found.push(`${name}: maxRows`);
    if (other.expect !== undefined && entry.expect === undefined) found.push(`${name}: expect`);
    if (trusts(applied, name) && !trusts(bound, name)) found.push(`${name}: trustServerCertificate`);
  }
  return found;
}

/**
 * Each environment where a call naming no database would run somewhere new or somewhere the list
 * no longer allows, or a write naming none would run where `previous` refused it, judged on the bindings a reload to `applied` makes
 * from the bindings `previous` starts with.
 */
function targetsMoved(previous, applied, bind = bindReload) {
  const before = new Map(Object.keys(previous.environments).map((name) => [name, bindRegistration(previous, name)]));
  const found = [];
  for (const [name, binding] of bind(applied, Object.keys(applied.environments), { previous: before })) {
    const was = before.get(name);
    if (binding.defaultDatabase !== undefined && binding.defaultDatabase !== was?.defaultDatabase) found.push(`${name}: default database`);
    if (binding.defaultDatabase !== undefined && !binding.allows(binding.defaultDatabase)) found.push(`${name}: default database not allowed`);
    if (was !== undefined && writeMustNameDatabase(was) && !writeMustNameDatabase(binding)) found.push(`${name}: write database implicit`);
  }
  return found;
}

const own = (name, path) => `/environments/${name}/${path}`;
/** The pointers that set `path` (a block and a key) for environment `name` in `config`: its own, and the defaults' when it sets none. */
const setters = (config, name, path) => {
  const [block, key] = path.split('/');
  if (config.environments[name]?.[block]?.[key] !== undefined) return [own(name, path)];
  return [own(name, path), `/defaults/${path}`, ...(block === 'limits' ? [`/defaults/${key}`] : [])];
};

/**
 * The exact pointers whose held value can leave an environment wider than the new file on each
 * measure widerThan reports: a held key keeps its value in force, and so does what derives from
 * it (a wallClockMs from requestTimeoutMs and connectTimeoutMs). Databases and every other limit
 * have none: outside a closed environment and a whole hold for a failed check, they are never
 * wider than the file.
 */
const FEEDERS = {
  environment: (config, name) => [`/environments/${name}`],
  wallClockMs: (config, name) => ['limits/wallClockMs', 'limits/requestTimeoutMs', 'connection/connectTimeoutMs'].flatMap((path) => setters(config, name, path)),
  'write open': (config, name) => [own(name, 'write'), own(name, 'write/mode')],
  'write block': (config, name) => [own(name, 'write')],
  maxRows: (config, name) => [own(name, 'write'), own(name, 'write/maxRows')],
  expect: (config, name) => [own(name, 'expect')],
  trustServerCertificate: (config, name) => setters(config, name, 'connection/trustServerCertificate'),
};

const segmentsOf = (pointer) => pointer.split('/').slice(1).map((key) => key.replaceAll('~1', '/').replaceAll('~0', '~'));
const isObject = (value) => value !== null && typeof value === 'object' && !Array.isArray(value);
const atSegments = (config, keys) => keys.reduce((node, key) => (isObject(node) ? node[key] : undefined), config);

/** A copy of `config` holding `from`'s value at `pointer`: a missing container is made, and one the change empties goes when `from` lacks it. */
function withValue(config, from, pointer) {
  const copy = structuredClone(config);
  const keys = segmentsOf(pointer);
  const parents = [copy];
  for (const key of keys.slice(0, -1)) {
    if (!isObject(parents.at(-1)[key])) parents.at(-1)[key] = {};
    parents.push(parents.at(-1)[key]);
  }
  const value = atSegments(from, keys);
  if (value === undefined) delete parents.at(-1)[keys.at(-1)];
  else parents.at(-1)[keys.at(-1)] = structuredClone(value);
  for (let depth = keys.length - 1; depth > 0 && Object.keys(parents[depth]).length === 0 && atSegments(from, keys.slice(0, depth)) === undefined; depth -= 1) {
    delete parents[depth - 1][keys[depth - 1]];
  }
  return copy;
}

const HELD_FOR_A_FAILED_CHECK = /^the narrowing keys applied alone do not make a valid config: /;

/**
 * Each way the plan's closures break the rule: a closure only where the removal would leave nothing
 * to serve (a list that keeps no name in force, or a file that keeps no environment in force), at
 * its value in force, for the environment `closed` names; and `closed` names no other.
 */
function closureFaults(previous, candidate, plan) {
  const found = [];
  const closing = plan.applied.filter(({ rule }) => rule === 'environment-closed');
  const named = new Set((plan.closed ?? []).map(({ environment }) => environment));
  for (const { pointer } of closing) {
    const name = segmentsOf(pointer)[1];
    const leavesNone = pointer.endsWith('/databases')
      ? !valueAt(candidate, pointer).some((item) => valueAt(previous, pointer).includes(item))
      : !Object.keys(candidate.environments).some((other) => Object.hasOwn(previous.environments, other));
    if (!leavesNone) found.push(`${pointer} closed, yet its removal leaves something to serve`);
    if (!isDeepStrictEqual(valueAt(plan.config, pointer), valueAt(previous, pointer))) found.push(`${pointer} closed but not at its value in force`);
    if (!named.has(name)) found.push(`${pointer} closed, yet closed does not name ${name}`);
  }
  for (const name of named) if (!closing.some(({ pointer }) => segmentsOf(pointer)[1] === name)) found.push(`${name} named closed with no closing change`);
  return found;
}

/**
 * The value an applied pointer must hold: the file's, except where the pointer also waits, where
 * it holds only the narrowing part (a list keeps the items the config in force lists, and a
 * defaultDatabase the list built does not allow is dropped).
 */
function appliedValue(previous, candidate, config, pointer, waits) {
  const value = valueAt(candidate, pointer);
  if (!waits) return value;
  if (pointer.endsWith('/databases')) return value.filter((item) => valueAt(previous, pointer).includes(item));
  const list = valueAt(config, pointer.replace(/defaultDatabase$/, 'databases'));
  return value !== undefined && compileAllowList(list)(value) ? value : undefined;
}

/**
 * Every way a plan breaks the reload rule (S75, ADR 0086 amendment D), judged on the values each
 * call gets: the config in force is valid and never wider than the config in force before, nor
 * does any call naming no database run somewhere new; each held key keeps its value in force and
 * each applied key takes the file's, or its narrowing part where the key also waits; no held
 * narrowing key applies alone on top of the config built without widening against the config in
 * force; a whole hold for a failed check holds only when the config the narrowing keys build fails
 * one; each closure is one closureFaults allows; and the config is never wider than the new file
 * except in a closed environment, which serves nothing, or on a measure a held key feeds, a held
 * narrowing key counting only because it cannot apply alone (a removed defaults wallClockMs held
 * for one environment still feeds another).
 */
function violations(previous, candidate, plan) {
  if (plan.widening.length === 0 && plan.held.length === 0) return isDeepStrictEqual(plan.config, candidate) ? [] : ['nothing is held, yet the file is not in force'];
  const found = closureFaults(previous, candidate, plan);
  if (validate(plan.config) !== undefined) found.push('the config in force is not valid');
  for (const finding of widerThan(plan.config, previous)) found.push(`wider than the config in force: ${finding}`);
  for (const finding of targetsMoved(previous, plan.config)) found.push(`a call naming no database moved: ${finding}`);
  const closing = new Set(pointersOf(plan.applied.filter(({ rule }) => rule === 'environment-closed')));
  const closed = new Set((plan.closed ?? []).map(({ environment }) => environment));
  const applied = new Set(pointersOf(plan.applied));
  const waiting = new Set(pointersOf([...plan.widening, ...plan.held]));
  for (const pointer of waiting) {
    if (!applied.has(pointer) && !isDeepStrictEqual(valueAt(plan.config, pointer), valueAt(previous, pointer))) found.push(`${pointer} is held but not at its value in force`);
  }
  for (const pointer of applied) {
    if (closing.has(pointer)) continue;
    if (!isDeepStrictEqual(valueAt(plan.config, pointer), appliedValue(previous, candidate, plan.config, pointer, waiting.has(pointer)))) {
      found.push(`${pointer} applied but not at the file's value or its narrowing part`);
    }
  }
  if (HELD_FOR_A_FAILED_CHECK.test(plan.reason ?? '')) {
    if (validate(planReload(previous, candidate, () => undefined).config) === undefined) found.push('held whole for a failed check, yet the narrowing keys alone make a valid config');
    return found;
  }
  for (const { pointer } of plan.held) {
    if (classifyConfigDiff(previous, withValue(plan.config, candidate, pointer)).widening.length === 0) found.push(`${pointer} is held, yet it applies alone without widening`);
  }
  for (const finding of widerThan(plan.config, candidate, { exact: false })) {
    const [name, key] = finding.split(': ');
    if (closed.has(name)) continue;
    const feeders = FEEDERS[key]?.(plan.config, name, candidate) ?? [];
    if (![...plan.widening, ...plan.held].some(({ pointer }) => feeders.includes(pointer))) found.push(`wider than the new file: ${finding}`);
  }
  return found;
}

describe('the generated-pairs oracle', () => {
  const previous = PROPERTY_BASE();
  const lowered = edited((c) => {
    c.environments.alpha.limits.rowCap = 50;
    c.environments.beta.server = 'other.example.test';
  }, previous);

  it('passes the plan planReload makes', () => {
    assert.deepEqual(violations(previous, lowered, planReload(previous, lowered, validate)), []);
  });

  it('flags a plan that holds a narrowing key that applies alone', () => {
    const plan = planReload(previous, lowered, validate);
    const overHeld = { ...plan, config: previous, applied: [], held: plan.applied, reason: 'held' };
    assert.deepEqual(violations(previous, lowered, overHeld), [`${A}/limits/rowCap is held, yet it applies alone without widening`, 'wider than the new file: alpha: rowCap']);
  });

  it('flags a whole hold for a failed check that the narrowing keys alone pass', () => {
    const plan = planReload(previous, lowered, validate);
    const overHeld = { ...plan, config: previous, applied: [], held: plan.applied, reason: 'the narrowing keys applied alone do not make a valid config: made up' };
    assert.deepEqual(violations(previous, lowered, overHeld), ['held whole for a failed check, yet the narrowing keys alone make a valid config']);
  });

  it('flags a value above the file that no held widening key feeds: a held write mode leaves maxRows above the file', () => {
    const candidate = edited((c) => {
      c.environments.alpha.write.mode = 'approve';
      c.environments.alpha.write.maxRows = 10;
    }, previous);
    const { widening } = classifyConfigDiff(previous, candidate);
    assert.deepEqual(pointersOf(widening), [`${A}/write/mode`]);
    const unexplained = { config: previous, applied: [], widening, held: [] };
    assert.deepEqual(violations(previous, candidate, unexplained), ['wider than the new file: alpha: maxRows']);
  });

  it('flags bindings that take the default and the write rule from the new list alone', () => {
    const removed = edited((c) => (c.environments.alpha.databases = ['reporting']), previous);
    const fresh = (config, names) => new Map(names.map((name) => [name, bindRegistration(config, name)]));
    assert.deepEqual(targetsMoved(previous, removed, fresh), ['alpha: default database', 'alpha: write database implicit']);
    assert.deepEqual(targetsMoved(previous, removed), []);
  });

  it('flags a binding that keeps a default the new list no longer allows', () => {
    const removed = edited((c) => (c.environments.alpha.databases = ['reporting', 'sales']), previous);
    const keepsDefault = (config, names, { previous: before }) => new Map(names.map((name) => [name, { ...bindRegistration(config, name), defaultDatabase: before.get(name).defaultDatabase }]));
    assert.deepEqual(targetsMoved(previous, removed, keepsDefault), ['alpha: default database not allowed']);
  });

  it('flags a held databases list, whether its removal keeps a name in force or none', () => {
    for (const list of [['app', 'reporting', 'extra'], ['extra']]) {
      const candidate = edited((c) => (c.environments.alpha.databases = list), previous);
      const { narrowing, widening } = classifyConfigDiff(previous, candidate);
      const overHeld = { config: previous, applied: [], widening, held: narrowing, closed: [], reason: 'held' };
      assert.deepEqual(violations(previous, candidate, overHeld), ['wider than the new file: alpha: databases'], list.join());
    }
  });

  it('passes the closure planReload makes and flags a closure where the list keeps a name in force', () => {
    const replaced = edited((c) => (c.environments.alpha.databases = ['extra']), previous);
    const plan = planReload(previous, replaced, validate);
    assert.deepEqual(violations(previous, replaced, plan), []);
    const kept = edited((c) => (c.environments.alpha.databases = ['app', 'extra']), previous);
    const { widening } = classifyConfigDiff(previous, kept);
    const overClosed = { config: previous, applied: [{ pointer: `${A}/databases`, kind: 'changed', rule: 'environment-closed' }], widening, held: [], closed: [{ environment: 'alpha', reason: 'made up' }] };
    assert.deepEqual(violations(previous, kept, overClosed), [`${A}/databases closed, yet its removal leaves something to serve`]);
  });

  it('flags a closure missing from closed, and closed naming an environment no change closes', () => {
    const replaced = edited((c) => (c.environments.alpha.databases = ['extra']), previous);
    const plan = planReload(previous, replaced, validate);
    assert.deepEqual(violations(previous, replaced, { ...plan, closed: [] }), [`${A}/databases closed, yet closed does not name alpha`, 'wider than the new file: alpha: databases']);
    const lowered2 = edited((c) => (c.environments.alpha.limits.rowCap = 50), replaced);
    const both = planReload(previous, lowered2, validate);
    assert.deepEqual(violations(previous, lowered2, { ...both, closed: [...both.closed, { environment: 'beta', reason: 'made up' }] }), ['beta named closed with no closing change']);
  });

  it('flags a held default limit for an environment that sets its own', () => {
    const candidate = edited((c) => {
      c.defaults.limits.rowCap = 600;
      c.environments.alpha.limits.rowCap = 50;
    }, previous);
    const unexplained = { config: previous, applied: [], widening: [{ pointer: '/defaults/limits/rowCap', kind: 'changed', rule: 'limit-raised' }], held: [] };
    assert.deepEqual(violations(previous, candidate, unexplained), ['wider than the new file: alpha: rowCap']);
  });
});

const several = (list) => list.length > 1 || isPattern(list[0]);
/** Whether the plan applies a removal whose config alone would move a default or let a write omit its database, which the bindings must refuse. */
const movesTargets = (previous, plan) =>
  plan.applied.some(({ rule }) => rule === 'database-removed') &&
  Object.keys(plan.config.environments)
    .filter((name) => Object.hasOwn(previous.environments, name))
    .some((name) => {
      const [was, now] = [previous.environments[name], plan.config.environments[name]];
      return resolvedDefault(was) !== resolvedDefault(now) || (several(was.databases) && !several(now.databases));
    });

describe('planReload over generated config pairs', () => {
  it('never puts in force a config wider than the config in force, nor wider than the new file except where a held widening key feeds it, and holds no narrowing key that applies alone', (t) => {
    const seen = { pairs: 0, mixed: 0, heldNarrowing: 0, wholeHeld: 0, targetsKept: 0, split: 0, listReplaced: 0 };
    for (let seed = 1; seed <= 1_500; seed += 1) {
      const next = random(seed);
      const previous = mutate(PROPERTY_BASE(), next, Math.floor(next() * 3));
      const candidate = mutate(previous, next, 1 + Math.floor(next() * 4));
      if (validate(previous) !== undefined || validate(candidate) !== undefined) continue;
      seen.pairs += 1;
      const plan = planReload(previous, candidate, validate);
      if (plan.widening.length > 0 || plan.held.length > 0) {
        if (plan.applied.length > 0) seen.mixed += 1;
        if (plan.held.length > 0) seen[plan.applied.length > 0 ? 'heldNarrowing' : 'wholeHeld'] += 1;
        if (plan.applied.some(({ pointer, rule }) => rule !== 'environment-closed' && plan.widening.some((change) => change.pointer === pointer))) seen.split += 1;
        if (plan.applied.some(({ pointer, rule }) => rule === 'environment-closed' && pointer.endsWith('/databases'))) seen.listReplaced += 1;
      }
      if (movesTargets(previous, plan)) seen.targetsKept += 1;
      assert.deepEqual(violations(previous, candidate, plan), [], `seed ${seed}: ${JSON.stringify({ previous, candidate, plan })}`);
    }
    t.diagnostic(JSON.stringify(seen));
    assert.ok(seen.pairs >= 300, `enough valid pairs: ${JSON.stringify(seen)}`);
    assert.ok(seen.mixed >= 30 && seen.heldNarrowing >= 1 && seen.wholeHeld >= 1, `the pairs reach partial applies and held narrowing keys: ${JSON.stringify(seen)}`);
    assert.ok(seen.targetsKept >= 1, `the pairs reach an applied removal that moves the default or leaves one name: ${JSON.stringify(seen)}`);
    assert.ok(seen.split >= 1, `the pairs reach a list that applies its removal and holds its addition: ${JSON.stringify(seen)}`);
    assert.ok(seen.listReplaced >= 1, `the pairs reach a list that keeps no name in force and closes its environment: ${JSON.stringify(seen)}`);
  });
});
