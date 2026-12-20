import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { describe, it } from 'node:test';
import { createConfigParser, parseConfigText } from '../../../src/kernel/config/model.mjs';
import { environmentFingerprint, fileFingerprint } from '../../../src/kernel/session/config-fingerprint.mjs';

const schema = JSON.parse(readFileSync(new URL('../../../schemas/config.v1.schema.json', import.meta.url), 'utf8'));
const parse = createConfigParser(schema);
const sha256 = (data) => `sha256:${createHash('sha256').update(data).digest('hex')}`;

const READER = { type: 'sql-login', user: { env: 'R_USER' }, password: { env: 'R_PASSWORD' } };
const base = () => ({
  schemaVersion: 1,
  environments: {
    alpha: { server: 'db.example.test', databases: ['app', 'reporting'], auth: structuredClone(READER) },
    beta: { server: 'db.example.test', databases: ['shop_*'], auth: structuredClone(READER) },
  },
});
const edited = (edit, from = base()) => {
  const copy = structuredClone(from);
  edit(copy);
  return copy;
};
const alphaPrint = (config) => environmentFingerprint(parse(config), 'alpha');

describe('fileFingerprint', () => {
  it('matches the FIPS 180-2 SHA-256 example for "abc"', () => {
    assert.equal(fileFingerprint(Buffer.from('abc')), 'sha256:ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad');
  });

  it('hashes a plain Uint8Array the same as a Buffer of the same bytes', () => {
    assert.equal(fileFingerprint(new Uint8Array([0x61, 0x62, 0x63])), 'sha256:ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad');
  });

  it('refuses a string so no caller hashes decoded text', () => {
    assert.throws(() => fileFingerprint('abc'), TypeError);
  });

  it('fingerprints bytes that do not parse', () => {
    const bytes = Buffer.from('{ "schemaVersion": 1, ');
    assert.equal(fileFingerprint(bytes), sha256(bytes));
  });
});

describe('environmentFingerprint', () => {
  it('differs per file encoding but not per parsed environment for BOM and CRLF variants', () => {
    const text = readFileSync(new URL('../../fixtures/valid-sql-login.json', import.meta.url), 'utf8').replaceAll('\r\n', '\n');
    const variants = [text, `\ufeff${text}`, text.replaceAll('\n', '\r\n')].map((variant) => Buffer.from(variant, 'utf8'));
    assert.equal(new Set(variants.map(fileFingerprint)).size, 3);
    const prints = variants.map((bytes) => environmentFingerprint(parse(parseConfigText(bytes.toString('utf8'), 'fixture')), 'local'));
    assert.equal(new Set(prints).size, 1, prints.join('\n'));
  });

  it('hashes the canonical JSON of the merged environment and every setting it gets after the server defaults', () => {
    const config = {
      schemaVersion: 1,
      environments: {
        alpha: {
          server: 'db.example.test',
          databases: ['app'],
          auth: { type: 'entra-default' },
          limits: { rowCap: 50, requestTimeoutMs: 20000, lockTimeoutMs: 1000 },
        },
      },
    };
    const effective =
      '{"breaker":{"breakMs":30000,"failureThreshold":5,"maxBreakMs":300000},' +
      '"connection":{"connectTimeoutMs":15000,"encrypt":"mandatory","idleTimeoutMs":120000,"maxLifetimeMs":300000,"poolMax":2,"trustServerCertificate":false},' +
      '"limits":{"deadlockPriority":"LOW","lockTimeoutMs":1000,"maxResultChars":50000,"requestTimeoutMs":20000,"rowCap":50,"wallClockMs":35000},' +
      '"retry":{"baseDelayMs":5000,"maxDelayMs":60000,"maxRetries":1}}';
    const canonical =
      `{"auth":{"type":"entra-default"},"connection":{},"databases":["app"],"effective":${effective},` +
      '"limits":{"lockTimeoutMs":1000,"requestTimeoutMs":20000,"rowCap":50},' +
      '"read":{"validate":true},"readMode":"read-only-principal","server":"db.example.test"}';
    assert.equal(alphaPrint(config), sha256(Buffer.from(canonical, 'utf8')));
  });

  it('ignores key order', () => {
    const reordered = edited((c) => {
      const { auth, databases, server } = c.environments.alpha;
      c.environments.alpha = { databases, auth: { password: auth.password, user: auth.user, type: auth.type }, server };
    });
    assert.notDeepEqual(Object.keys(reordered.environments.alpha), Object.keys(base().environments.alpha));
    assert.equal(alphaPrint(reordered), alphaPrint(base()));
  });

  it('leaves out a property whose value is undefined', () => {
    const withUndefined = base();
    withUndefined.environments.alpha.port = undefined;
    assert.equal(environmentFingerprint(withUndefined, 'alpha'), alphaPrint(base()));
  });

  it('stays equal when only another environment changes', () => {
    assert.equal(alphaPrint(edited((c) => (c.environments.beta.server = 'db2.example.test'))), alphaPrint(base()));
  });

  it('stays equal when a defaults change is masked by the environment override', () => {
    const masked = (rowCap) =>
      edited((c) => {
        c.defaults = { rowCap };
        c.environments.alpha.limits = { rowCap: 100 };
      });
    assert.equal(alphaPrint(masked(300)), alphaPrint(masked(500)));
  });

  it('changes when the environment rowCap changes', () => {
    const withRowCap = (rowCap) => edited((c) => (c.environments.alpha.limits = { rowCap }));
    assert.notEqual(alphaPrint(withRowCap(100)), alphaPrint(withRowCap(200)));
  });

  it('changes when an inherited defaults rowCap changes', () => {
    const withDefault = (rowCap) => edited((c) => (c.defaults = { rowCap }));
    assert.notEqual(alphaPrint(withDefault(300)), alphaPrint(withDefault(500)));
  });

  it('changes when a connection, retry or breaker setting changes, in the environment or in defaults', () => {
    const changes = [
      (c) => (c.environments.alpha.connection = { encrypt: 'strict' }),
      (c) => (c.defaults = { connection: { connectTimeoutMs: 1000 } }),
      (c) => (c.environments.alpha.retry = { maxRetries: 0 }),
      (c) => (c.defaults = { breaker: { breakMs: 1000 } }),
      (c) => (c.environments.alpha.auth.password = { command: ['/opt/secrets/print-secret', 'alpha'] }),
    ];
    for (const change of changes) assert.notEqual(alphaPrint(edited(change)), alphaPrint(base()), String(change));
  });

  it('changes when databases are reordered', () => {
    assert.notEqual(alphaPrint(edited((c) => c.environments.alpha.databases.reverse())), alphaPrint(base()));
  });

  it('refuses an environment the config does not name', () => {
    assert.throws(() => environmentFingerprint(parse(base()), 'gamma'), RangeError);
  });

  it('refuses a function or bigint value in the view', () => {
    assert.throws(() => environmentFingerprint(edited((c) => (c.environments.alpha.port = 1433n)), 'alpha'), TypeError);
    const withFunction = base();
    withFunction.environments.alpha.server = () => 'db.example.test';
    assert.throws(() => environmentFingerprint(withFunction, 'alpha'), TypeError);
  });
});
