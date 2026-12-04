// test-scope: plugins/sql-server/schemas/config.v1.schema.json
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { describe, it } from 'node:test';
import { scriptSettings } from '../../../src/kernel/config/defaults.mjs';
import { ConfigError, createConfigParser } from '../../../src/kernel/config/model.mjs';
import { bindRegistration } from '../../../src/kernel/config/registration.mjs';
import { classifyConfigDiff, planReload } from '../../../src/kernel/policy/config-diff.mjs';
import { environmentFingerprint } from '../../../src/kernel/session/config-fingerprint.mjs';
import { DESCRIBE_ENVIRONMENTS } from '../../../src/features/discovery/tools.mjs';

const schema = JSON.parse(readFileSync(new URL('../../../schemas/config.v1.schema.json', import.meta.url), 'utf8'));
const parse = createConfigParser(schema);
const problemOf = (config) => {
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
const local = { server: 'localhost', local: true, expect: { serverName: 'A' } };

/** writer: write and scripts blocks of its own; plain: a write block only; reader: neither tier. */
const base = (defaults) => ({
  schemaVersion: 1,
  ...(defaults === undefined ? {} : { defaults }),
  environments: {
    writer: { ...local, databases: ['app'], auth: READER, write: { auth: WRITER, mode: 'approve' }, scripts: { mode: 'approve' } },
    plain: { ...local, databases: ['app'], auth: READER, write: { auth: WRITER, mode: 'approve' } },
    reader: { server: 'db.example.test', databases: ['app'], auth: READER },
  },
});
const edited = (edit, from) => {
  const copy = structuredClone(from);
  edit(copy);
  return copy;
};
const bind = (config, name) => bindRegistration(parse(structuredClone(config)), name, { write: config.environments[name].write !== undefined });
const rulesOf = (previous, next) => {
  const { narrowing, widening } = classifyConfigDiff(previous, next);
  return { narrowing: narrowing.map(({ pointer, rule }) => `${pointer} ${rule}`), widening: widening.map(({ pointer, rule }) => `${pointer} ${rule}`) };
};

describe('defaults for the write and scripts tiers', () => {
  it('pin: a config with no tier defaults binds and fingerprints exactly as it did before they existed', () => {
    // Values recorded from the code before tier defaults existed: a sameness pin, not a correctness oracle.
    const config = {
      schemaVersion: 1,
      defaults: { rowCap: 7, connection: { appName: 'pin' } },
      environments: {
        full: {
          ...local,
          databases: ['app'],
          auth: READER,
          acceptedClients: ['listed-client'],
          audit: { keepText: true, scripts: { keepText: false } },
          write: { auth: WRITER, mode: 'approve', maxRows: 5, confirmAbove: 1 },
          scripts: { mode: 'approve', maxBytes: 100, limits: { totalMs: 9000 } },
        },
        readonly: { server: 'db.example.test', databases: ['app'], auth: READER },
      },
    };
    assert.equal(environmentFingerprint(config, 'full'), 'sha256:504eb256540ab7bc6671fc4b32f8c7f6cea87a3c0f63be8304f026d73d020ab0');
    assert.equal(environmentFingerprint(config, 'readonly'), 'sha256:47942e8df60b609dfba6d0f396690ceabd03db96401d744a2866d49f374a54a8');
    assert.equal(
      JSON.stringify(bindRegistration(config, 'full', { write: true })),
      '{"environment":"full","server":"localhost","databases":["app"],"defaultDatabase":"app","auth":{"type":"sql-login","user":{"env":"R_USER"},"password":{"env":"R_PASSWORD"}},"limits":{"rowCap":7},"readMode":"read-only-principal","read":{"validate":true},"local":true,"expect":{"serverName":"A"},"connection":{"appName":"pin"},"acceptedClients":["listed-client"],"audit":{"keepText":true,"scripts":{"keepText":false}},"write":{"auth":{"type":"sql-login","user":{"env":"W_USER"},"password":{"env":"W_PASSWORD"}},"mode":"approve","maxRows":5,"confirmAbove":1},"scripts":{"mode":"approve","maxBytes":100,"limits":{"totalMs":9000}}}',
    );
  });

  it('an environment with the tier takes each default it does not set itself', () => {
    const config = base({
      write: { maxRows: 50, confirmAbove: 10 },
      scripts: { maxBytes: 4096, limits: { totalMs: 30_000, lockTimeoutMs: 1_000 } },
      acceptedClients: ['claude-code'],
      audit: { keepText: true, scripts: { keepText: true } },
    });
    config.environments.writer.write.maxRows = 5;
    config.environments.writer.scripts.limits = { totalMs: 20_000 };
    const writer = bind(config, 'writer');
    assert.deepEqual([writer.write.maxRows, writer.write.confirmAbove, writer.write.mode], [5, 10, 'approve']);
    assert.deepEqual(scriptSettings(writer), { mode: 'approve', maxBytes: 4096, limits: { batchTimeoutMs: 15_000, totalMs: 20_000, lockTimeoutMs: 1_000 } });
    assert.deepEqual(writer.acceptedClients, ['claude-code']);
    assert.deepEqual(writer.audit, { keepText: true, scripts: { keepText: true } });
    const plain = bind(config, 'plain');
    assert.deepEqual([plain.write.maxRows, plain.write.confirmAbove], [50, 10]);
    assert.deepEqual(plain.audit, { keepText: true }, 'audit.scripts.keepText needs a scripts block');
    assert.equal(plain.scripts, undefined);
  });

  it('an environment without the tier takes none of its defaults, and no default turns writes or scripts on', () => {
    const config = base({ write: { maxRows: 50 }, scripts: { maxBytes: 4096 }, acceptedClients: ['claude-code'], audit: { keepText: true, scripts: { keepText: true } } });
    const reader = bind(config, 'reader');
    for (const key of ['write', 'scripts', 'acceptedClients', 'audit']) assert.equal(Object.hasOwn(reader, key), false, key);
    assert.throws(() => bindRegistration(config, 'reader', { write: true }), /--write needs a write principal/);
    assert.equal(scriptSettings(bind(config, 'plain')).mode, 'off');
  });

  it('defaults refuse write.mode, write.auth, write.previewTokenLifetimeMs and scripts.mode', () => {
    for (const defaults of [{ write: { mode: 'approve' } }, { write: { auth: WRITER } }, { write: { previewTokenLifetimeMs: 1 } }, { scripts: { mode: 'approve' } }]) {
      assert.match(problemOf(base(defaults)) ?? 'accepted', /does not match config\.v1\.schema\.json/, JSON.stringify(defaults));
    }
  });

  it('checks the cross-key rules on the merged values', () => {
    assert.match(problemOf(base({ write: { maxRows: 2_147_483_648 } })), /\/defaults\/write\/maxRows: must be at most 2147483647/);
    assert.match(problemOf(base({ scripts: { limits: { batchTimeoutMs: 9_000, totalMs: 5_000 } } })), /\/defaults\/scripts\/limits\/batchTimeoutMs: must be at most totalMs/);
    const ownBatch = edited((c) => (c.environments.writer.scripts.limits = { batchTimeoutMs: 9_000 }), base({ scripts: { limits: { totalMs: 5_000 } } }));
    assert.match(problemOf(ownBatch), /\/environments\/writer\/scripts\/limits\/batchTimeoutMs: must be at most totalMs/);
  });

  it('describe_environments reports the merged write ceiling and script bounds', async () => {
    const config = base({ write: { maxRows: 50 }, scripts: { maxBytes: 4096 } });
    const environments = new Map(['writer', 'reader'].map((name) => [name, { binding: bind(config, name) }]));
    const { environments: [writer, reader] } = await DESCRIBE_ENVIRONMENTS.handler({ environments });
    assert.deepEqual([writer.write.maxRows, writer.scripts.maxBytes], [50, 4096]);
    assert.equal(reader.write.maxRows, null);
  });
});

describe('reload classification of the tier defaults', () => {
  const D = '/defaults';
  const cases = [
    ['raising a default maxRows widens', { write: { maxRows: 50 } }, { write: { maxRows: 100 } }, { narrowing: [], widening: [`${D}/write/maxRows max-rows-raised`] }],
    ['lowering a default maxRows narrows', { write: { maxRows: 50 } }, { write: { maxRows: 20 } }, { narrowing: [`${D}/write/maxRows max-rows-lowered`], widening: [] }],
    ['adding a default maxRows narrows', undefined, { write: { maxRows: 50 } }, { narrowing: [`${D}/write/maxRows max-rows-lowered`], widening: [] }],
    ['removing a default maxRows widens', { write: { maxRows: 50 } }, {}, { narrowing: [], widening: [`${D}/write/maxRows max-rows-raised`] }],
    ['raising a default confirmAbove widens', { write: { confirmAbove: 5 } }, { write: { confirmAbove: 9 } }, { narrowing: [], widening: [`${D}/write/confirmAbove confirm-above-raised`] }],
    ['lowering a default confirmAbove narrows', { write: { confirmAbove: 5 } }, { write: { confirmAbove: 2 } }, { narrowing: [`${D}/write/confirmAbove confirm-above-lowered`], widening: [] }],
    ['adding default acceptedClients narrows', undefined, { acceptedClients: ['a'] }, { narrowing: [`${D}/acceptedClients accepted-clients-narrowed`], widening: [] }],
    ['adding a client to the default widens', { acceptedClients: ['a'] }, { acceptedClients: ['a', 'b'] }, { narrowing: [], widening: [`${D}/acceptedClients accepted-clients-added`] }],
    ['dropping a client from the default narrows', { acceptedClients: ['a', 'b'] }, { acceptedClients: ['a'] }, { narrowing: [`${D}/acceptedClients accepted-clients-narrowed`], widening: [] }],
    ['removing the default list widens', { acceptedClients: ['a'] }, {}, { narrowing: [], widening: [`${D}/acceptedClients accepted-clients-removed`] }],
    ['turning a default keepText on widens', undefined, { audit: { keepText: true } }, { narrowing: [], widening: [`${D}/audit/keepText audit-text-changed`] }],
    ['turning a default keepText off narrows', { audit: { keepText: true } }, { audit: { keepText: false } }, { narrowing: [`${D}/audit/keepText audit-text-dropped`], widening: [] }],
    ['turning a default script keepText on widens', undefined, { audit: { scripts: { keepText: true } } }, { narrowing: [], widening: [`${D}/audit/scripts/keepText audit-text-changed`] }],
    ['turning a default script keepText off narrows', { audit: { scripts: { keepText: true } } }, {}, { narrowing: [`${D}/audit/scripts/keepText audit-text-dropped`], widening: [] }],
    ['raising a default script maxBytes widens', { scripts: { maxBytes: 100 } }, { scripts: { maxBytes: 200 } }, { narrowing: [], widening: [`${D}/scripts/maxBytes script-max-bytes-raised`] }],
    ['lowering a default script maxBytes narrows', { scripts: { maxBytes: 100 } }, { scripts: { maxBytes: 50 } }, { narrowing: [`${D}/scripts/maxBytes script-max-bytes-lowered`], widening: [] }],
    ...['batchTimeoutMs', 'totalMs', 'lockTimeoutMs'].flatMap((key) => {
      const rule = { batchTimeoutMs: 'script-batch-timeout', totalMs: 'script-total', lockTimeoutMs: 'script-lock-timeout' }[key];
      return [
        [`raising a default script ${key} widens`, { scripts: { limits: { [key]: 1_000 } } }, { scripts: { limits: { [key]: 2_000 } } }, { narrowing: [], widening: [`${D}/scripts/limits/${key} ${rule}-raised`] }],
        [`lowering a default script ${key} narrows`, { scripts: { limits: { [key]: 1_000 } } }, { scripts: { limits: { [key]: 500 } } }, { narrowing: [`${D}/scripts/limits/${key} ${rule}-lowered`], widening: [] }],
      ];
    }),
  ];
  for (const [what, before, after, expected] of cases) {
    it(what, () => assert.deepEqual(rulesOf(base(before), base(after)), expected));
  }

  it('a default change reaches no environment that sets its own value or lacks the tier', () => {
    const own = (defaults) => edited((c) => {
      c.environments.writer.write.maxRows = 5;
      c.environments.plain.write.maxRows = 5;
    }, base(defaults));
    assert.deepEqual(rulesOf(own({ write: { maxRows: 50 } }), own({ write: { maxRows: 500 } })), { narrowing: [], widening: [] });
    const readerOnly = (defaults) => ({ schemaVersion: 1, defaults, environments: { reader: base().environments.reader } });
    assert.deepEqual(rulesOf(readerOnly({ acceptedClients: ['a'] }), readerOnly({ acceptedClients: ['a', 'b'] })), { narrowing: [], widening: [] });
  });

  it('an environment value is judged on what the environment gets after the merge', () => {
    const withOwn = (maxRows) => edited((c) => (c.environments.plain.write.maxRows = maxRows), base({ write: { maxRows: 50 } }));
    const inheriting = base({ write: { maxRows: 50 } });
    assert.deepEqual(rulesOf(withOwn(5), inheriting), { narrowing: [], widening: ['/environments/plain/write/maxRows max-rows-raised'] });
    assert.deepEqual(rulesOf(withOwn(500), inheriting), { narrowing: ['/environments/plain/write/maxRows max-rows-lowered'], widening: [] });
  });
});

describe('planReload with the tier defaults', () => {
  it('holds a raised default and keeps the config in force', () => {
    const previous = base({ write: { maxRows: 50 } });
    const plan = planReload(previous, base({ write: { maxRows: 100 } }), problemOf);
    assert.equal(plan.config, previous);
    assert.deepEqual(plan.widening.map(({ pointer }) => pointer), ['/defaults/write/maxRows']);
  });

  it("applies a lowered default while an environment's removed lower override waits", () => {
    const previous = edited((c) => (c.environments.plain.write.maxRows = 3), base({ write: { maxRows: 50 } }));
    const next = base({ write: { maxRows: 20 } });
    const plan = planReload(previous, next, problemOf);
    assert.deepEqual(plan.applied.map(({ pointer, rule }) => `${pointer} ${rule}`), ['/defaults/write/maxRows max-rows-lowered']);
    assert.deepEqual(plan.widening.map(({ pointer }) => pointer), ['/environments/plain/write/maxRows']);
    assert.deepEqual([bind(plan.config, 'writer').write.maxRows, bind(plan.config, 'plain').write.maxRows], [20, 3]);
  });

  /** plain gets a scripts block too, so a scripts default reaches both writer and plain. */
  const both = (defaults) => edited((c) => (c.environments.plain.scripts = { mode: 'approve' }), base(defaults));
  /** Sets `value` at `path` under plain's own blocks. */
  const plainOwn = (path, value, from) =>
    edited((c) => {
      const keys = path.split('/');
      const parent = keys.slice(0, -1).reduce((node, key) => (node[key] ??= {}), c.environments.plain);
      parent[keys.at(-1)] = value;
    }, from);
  const nest = (path, value) => path.split('/').reduceRight((inner, key) => ({ [key]: inner }), value);

  // Each widening rule planReload tries alone: [path, previous default, plain's own value, next default, the rule the pointer carries as a whole, the rule it applies with alone].
  for (const [path, before, own, after, whole, alone] of [
    ['write/maxRows', 50, 3, 20, 'max-rows-raised', 'max-rows-lowered'],
    ['write/confirmAbove', 50, 3, 20, 'confirm-above-raised', 'confirm-above-lowered'],
    ['acceptedClients', ['a', 'b'], ['a'], ['b'], 'accepted-clients-added', 'accepted-clients-narrowed'],
    ['scripts/maxBytes', 100, 10, 50, 'script-max-bytes-raised', 'script-max-bytes-lowered'],
    ['scripts/limits/batchTimeoutMs', 10_000, 1_000, 5_000, 'script-batch-timeout-raised', 'script-batch-timeout-lowered'],
    ['scripts/limits/totalMs', 40_000, 20_000, 30_000, 'script-total-raised', 'script-total-lowered'],
    ['scripts/limits/lockTimeoutMs', 3_000, 100, 1_000, 'script-lock-timeout-raised', 'script-lock-timeout-lowered'],
  ]) {
    const D = `/defaults/${path}`;
    it(`${whole}: a default lowered for writer applies alone while plain's removed own value waits`, () => {
      const previous = plainOwn(path, own, both(nest(path, before)));
      const next = both(nest(path, after));
      assert.ok(rulesOf(previous, next).widening.includes(`${D} ${whole}`), 'the default pointer widens as a whole');
      const plan = planReload(previous, next, problemOf);
      assert.deepEqual(plan.applied.map(({ pointer, rule }) => `${pointer} ${rule}`), [`${D} ${alone}`]);
      assert.deepEqual(plan.widening.map(({ pointer }) => pointer), [`/environments/plain/${path}`]);
    });
    it(`${whole}: a default raised for writer is held`, () => {
      const previous = both(nest(path, after));
      const plan = planReload(previous, both(nest(path, before)), problemOf);
      assert.equal(plan.config, previous);
      assert.deepEqual(plan.widening.map(({ pointer, rule }) => `${pointer} ${rule}`), [`${D} ${whole}`]);
    });
  }

  it("accepted-clients-removed: an environment's removed own list applies alone when the default it then takes is narrower, while the removed default waits", () => {
    const previous = plainOwn('acceptedClients', ['a', 'b'], base({ acceptedClients: ['a'] }));
    const next = base({});
    assert.deepEqual(rulesOf(previous, next).widening, ['/defaults/acceptedClients accepted-clients-removed', '/environments/plain/acceptedClients accepted-clients-removed']);
    const plan = planReload(previous, next, problemOf);
    assert.deepEqual(plan.applied.map(({ pointer, rule }) => `${pointer} ${rule}`), ['/environments/plain/acceptedClients accepted-clients-narrowed']);
    assert.deepEqual(plan.widening.map(({ pointer }) => pointer), ['/defaults/acceptedClients']);
    assert.deepEqual(bind(plan.config, 'plain').acceptedClients, ['a']);
  });

  it("audit-text-changed: an environment's removed own keepText false applies alone while the default turned on waits, and turning it on alone is held", () => {
    const previous = plainOwn('audit/keepText', false, base({ audit: { keepText: false } }));
    const next = base({ audit: { keepText: true } });
    const plan = planReload(previous, next, problemOf);
    assert.deepEqual(plan.applied.map(({ pointer }) => pointer), ['/environments/plain/audit/keepText']);
    assert.deepEqual(plan.widening.map(({ pointer, rule }) => `${pointer} ${rule}`), ['/defaults/audit/keepText audit-text-changed']);
    assert.deepEqual([bind(plan.config, 'writer').audit.keepText, bind(plan.config, 'plain').audit.keepText], [false, false]);
    const held = planReload(base({}), next, problemOf);
    assert.deepEqual(held.applied, []);
    assert.deepEqual(held.widening.map(({ pointer }) => pointer), ['/defaults/audit/keepText']);
  });
});

describe('audit flags: an environment value over the default', () => {
  const auditOf = (defaults, own, name = 'writer') => bind(edited((c) => (c.environments[name].audit = own), base(defaults)), name).audit;
  it('an own keepText wins over the default either way', () => {
    assert.equal(auditOf({ audit: { keepText: true } }, { keepText: false }).keepText, false);
    assert.equal(auditOf({ audit: { keepText: false } }, { keepText: true }).keepText, true);
  });
  it('an own scripts.keepText wins over the default either way', () => {
    assert.equal(auditOf({ audit: { scripts: { keepText: true } } }, { scripts: { keepText: false } }).scripts.keepText, false);
    assert.equal(auditOf({ audit: { scripts: { keepText: false } } }, { scripts: { keepText: true } }).scripts.keepText, true);
  });
  it('an own audit block that sets one flag still takes the other from the default', () => {
    assert.deepEqual(auditOf({ audit: { keepText: true, scripts: { keepText: true } } }, { keepText: false }), { keepText: false, scripts: { keepText: true } });
    assert.deepEqual(auditOf({ audit: { keepText: true, scripts: { keepText: true } } }, { scripts: {} }), { keepText: true, scripts: { keepText: true } });
  });
  it('an own audit block on an environment without the tier keeps only its own flags', () => {
    assert.deepEqual(auditOf({ audit: { keepText: true, scripts: { keepText: true } } }, { keepText: false }, 'reader'), { keepText: false });
    assert.deepEqual(auditOf({ audit: { scripts: { keepText: true } } }, { keepText: true }, 'plain'), { keepText: true });
  });
});
