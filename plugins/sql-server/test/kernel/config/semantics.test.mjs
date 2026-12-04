import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { describe, it } from 'node:test';
import { ConfigError, createConfigParser } from '../../../src/kernel/config/model.mjs';
import { isLoopback, validateSemantics } from '../../../src/kernel/config/semantics.mjs';

const READER = { type: 'sql-login', user: { env: 'R_USER' }, password: { env: 'R_PASSWORD' } };
const WRITER = { type: 'sql-login', user: { env: 'W_USER' }, password: { env: 'W_PASSWORD' } };
const EXPECT = { serverName: 'alpha-host' };

const config = (alpha, defaults) => ({
  schemaVersion: 1,
  ...(defaults === undefined ? {} : { defaults }),
  environments: { alpha: { server: 'db.example.test', databases: ['app'], auth: READER, ...alpha } },
});

const REFUSED = [
  ['trustServerCertificate on a non-loopback host', config({ connection: { trustServerCertificate: true } }),
    '/environments/alpha/connection/trustServerCertificate: true is allowed only on a loopback host'],
  ['read.validate false without local true', config({ read: { validate: false } }),
    '/environments/alpha/read/validate: false is allowed only with local true'],
  ['read.validate false from defaults without local true', config({}, { read: { validate: false } }),
    '/environments/alpha/read/validate: false is allowed only with local true'],
  ['local true on a non-loopback host', config({ local: true, expect: EXPECT }),
    '/environments/alpha/local: true is allowed only on a loopback host'],
  ['local true without expect', config({ server: 'localhost', local: true }),
    '/environments/alpha/local: true requires expect'],
  ['write.mode set without expect', config({ write: { auth: WRITER, mode: 'approve' } }),
    '/environments/alpha/write/mode: turning it on requires expect'],
  ['lockTimeoutMs not below requestTimeoutMs', config({ limits: { requestTimeoutMs: 5000, lockTimeoutMs: 5000 } }),
    '/environments/alpha/limits/lockTimeoutMs: must be below requestTimeoutMs'],
  ['lockTimeoutMs above the default requestTimeoutMs', config({ limits: { lockTimeoutMs: 60_000 } }),
    '/environments/alpha/limits/lockTimeoutMs: must be below requestTimeoutMs'],
  ['wallClockMs below requestTimeoutMs', config({ limits: { requestTimeoutMs: 5000, lockTimeoutMs: 100, wallClockMs: 4999 } }),
    '/environments/alpha/limits/wallClockMs: must be at least requestTimeoutMs'],
  ['write.maxRows above its hard max', config({ write: { auth: WRITER, maxRows: 2_147_483_648 } }),
    '/environments/alpha/write/maxRows: must be at most 2147483647'],
  ['a default database matching no allow-list item', config({ databases: ['shop_*'], defaultDatabase: 'app' }),
    '/environments/alpha/defaultDatabase: matches no item of databases'],
  ['identical read and write principals under read-only-principal with write.mode set',
    config({ expect: EXPECT, write: { auth: { ...READER }, mode: 'approve' } }),
    '/environments/alpha/write/auth: names the read principal; under read-only-principal the write principal must be a separate login'],
  ['a pattern holding a non-ASCII character', config({ databases: ['shop_é*'] }),
    '/environments/alpha/databases/0: a pattern holds only printable ASCII'],
  ['a database name holding a lone surrogate', config({ databases: ['app\uD800'] }),
    '/environments/alpha/databases/0: it holds a lone surrogate'],
  ['CFG6 encrypt strict with trustServerCertificate, even on local', config({ server: 'localhost', local: true, expect: EXPECT, connection: { encrypt: 'strict', trustServerCertificate: true } }),
    '/environments/alpha/connection/trustServerCertificate: true is ignored under encrypt strict, so it is refused there'],
  ['CFG6 encrypt optional without local true', config({ connection: { encrypt: 'optional' } }),
    '/environments/alpha/connection/encrypt: optional sends the login without TLS, so it is allowed only with local true'],
  ['CFG6 trustServerCertificate from defaults on a non-loopback host', config({}, { connection: { trustServerCertificate: true } }),
    '/environments/alpha/connection/trustServerCertificate: true is allowed only on a loopback host'],
  ['encrypt strict with trustServerCertificate on a loopback host without local true',
    config({ server: '127.0.0.1', connection: { encrypt: 'strict', trustServerCertificate: true } }),
    '/environments/alpha/connection/trustServerCertificate: true is ignored under encrypt strict, so it is refused there'],
  ['encrypt optional on a loopback host still needs local true, even with trustServerCertificate allowed there',
    config({ server: 'localhost', connection: { encrypt: 'optional', trustServerCertificate: true } }),
    '/environments/alpha/connection/encrypt: optional sends the login without TLS, so it is allowed only with local true'],
  ['read.validate false on a loopback host still needs local true', config({ server: '127.0.0.1', read: { validate: false } }),
    '/environments/alpha/read/validate: false is allowed only with local true'],
  ['CFG6 maxGrantPercent 0', config({ limits: { maxGrantPercent: 0 } }), '/environments/alpha/limits/maxGrantPercent: must be above 0'],
  ['CFG6 impersonated-reader without a reader', config({ readMode: 'impersonated-reader' }),
    '/environments/alpha/read/reader: impersonated-reader requires the reader user'],
  ['CFG6 impersonated-reader as dbo', config({ readMode: 'impersonated-reader', read: { reader: 'DBO' } }),
    '/environments/alpha/read/reader: must name a user other than dbo'],
  ['CFG6 retry.maxDelayMs below baseDelayMs', config({ retry: { baseDelayMs: 5000, maxDelayMs: 4000 } }),
    '/environments/alpha/retry/maxDelayMs: must be at least baseDelayMs'],
  ['local true with write.mode approve and expect naming only the engine edition',
    config({ server: 'localhost', local: true, expect: { engineEdition: 3 }, write: { auth: WRITER, mode: 'approve' } }),
    '/environments/alpha/expect/serverName: local true with writes or scripts on requires serverName, since engineEdition alone does not tell one local server from another'],
  ['local true with a write block without write.mode and expect naming only the engine edition',
    config({ server: 'localhost', local: true, expect: { engineEdition: 3 }, write: { auth: WRITER } }),
    '/environments/alpha/expect/serverName: local true with writes or scripts on requires serverName, since engineEdition alone does not tell one local server from another'],
];

const ACCEPTED = [
  ['a plain environment', config({})],
  ['a requestTimeoutMs at or below the default lock timeout, with no lockTimeoutMs set (an old config)',
    config({ limits: { requestTimeoutMs: 5000 } })],
  ['local true on localhost with expect, trusting the certificate and sending reads unchecked',
    config({ server: 'localhost', local: true, expect: EXPECT, connection: { trustServerCertificate: true }, read: { validate: false } })],
  ['local true on 127.0.0.1 with a named instance', config({ server: '127.0.0.1\\SQLEXPRESS', local: true, expect: EXPECT })],
  ['local true read-only with expect naming only the engine edition', config({ server: 'localhost', local: true, expect: { engineEdition: 3 }, write: { auth: WRITER, mode: 'off' } })],
  ['local true with writes and scripts on and expect naming serverName',
    config({ server: 'localhost', local: true, expect: { serverName: 'alpha-host', engineEdition: 3 }, write: { auth: WRITER, mode: 'approve' }, scripts: { mode: 'approve' } })],
  ['a write block without write.mode, without expect, naming the read principal', config({ write: { auth: { ...READER } } })],
  ['write.mode off without expect, since an environment that takes no writes asserts no identity for them',
    config({ write: { auth: WRITER, mode: 'off' } })],
  ['write.mode with expect and a separate principal', config({ expect: EXPECT, write: { auth: WRITER, mode: 'approve', maxRows: 2_147_483_647 } })],
  ['identical principals under filtered-admin', config({ readMode: 'filtered-admin', expect: EXPECT, write: { auth: { ...READER }, mode: 'approve' } })],
  ['wallClockMs equal to requestTimeoutMs', config({ limits: { requestTimeoutMs: 5000, lockTimeoutMs: 100, wallClockMs: 5000 } })],
  ['a default database matching a pattern', config({ databases: ['shop_*', 'app'], defaultDatabase: 'shop_east' })],
  ['CFG6 encrypt optional on local', config({ server: '127.0.0.1', local: true, expect: EXPECT, connection: { encrypt: 'optional' } })],
  ['CFG6 encrypt strict with a CA file and a certificate host name', config({ connection: { encrypt: 'strict', caFile: '/etc/ssl/ca.pem', hostNameInCertificate: 'db.internal.example' } })],
  ['CFG6 impersonated-reader with a reader', config({ readMode: 'impersonated-reader', read: { reader: 'app_reader' } })],
  ['CFG6 maxGrantPercent 100 and maxDop 1', config({ limits: { maxGrantPercent: 100, maxDop: 1 } })],
];

describe('S82 certificate trust only on a loopback host, local true or not', () => {
  const trust = (server, extra = {}) => config({ server, connection: { trustServerCertificate: true }, ...extra });
  const local = { local: true, expect: EXPECT };
  const notLoopback = ['/environments/alpha/connection/trustServerCertificate: true is allowed only on a loopback host'];
  const cases = [
    ['localhost', local, []],
    ['127.0.0.1', local, []],
    ['127.255.255.254', local, []],
    ['::1', local, []],
    ['localhost', {}, []],
    ['127.0.0.1', {}, []],
    ['127.9.9.9\\SQLEXPRESS', {}, []],
    ['::1', {}, []],
    ['db.example.test', {}, notLoopback],
    ['10.0.0.5', {}, notLoopback],
    ['localhost.example', {}, notLoopback],
    ['127.0.0.1.example', {}, notLoopback],
    ...['db.example.test', '10.0.0.5', '::2', '127.256.0.1', 'localhost.example', '127.0.0.1.example'].map((server) => [
      server,
      local,
      [...notLoopback, '/environments/alpha/local: true is allowed only on a loopback host'],
    ]),
  ];
  for (const [server, extra, expected] of cases) {
    it(`S82 ${server}${extra.local ? ' with local true' : ''}: ${expected.length === 0 ? 'accepted' : expected[0].split(':')[0]}`, () => {
      assert.deepEqual(validateSemantics(trust(server, extra)), expected);
    });
  }
});

describe('validateSemantics refuses, naming the key', () => {
  for (const [name, input, message] of REFUSED) {
    it(name, () => assert.deepEqual(validateSemantics(input), [message]));
  }
});

describe('validateSemantics accepts', () => {
  for (const [name, input] of ACCEPTED) {
    it(name, () => assert.deepEqual(validateSemantics(input), []));
  }
});

describe('isLoopback', () => {
  const cases = [
    ['localhost', true],
    ['LOCALHOST', true],
    ['127.0.0.1', true],
    ['127.8.9.10\\SQLEXPRESS', true],
    ['localhost.example.test', false],
    ['10.0.0.1', false],
    ['db.example.test', false],
    ['::1', true],
    ['127.255.255.254', true],
    ['127.256.0.1', false],
    ['127.999.1.1', false],
    ['::2', false],
  ];
  for (const [server, expected] of cases) it(`${server} is ${expected ? '' : 'not '}loopback`, () => assert.equal(isLoopback(server), expected));
});

describe('expect names a server name, an engine edition, or both', () => {
  const parse = createConfigParser(JSON.parse(readFileSync(new URL('../../../schemas/config.v1.schema.json', import.meta.url), 'utf8')));
  const writable = (expect) => config({ expect, write: { auth: WRITER, mode: 'approve' }, scripts: { mode: 'approve' } });
  for (const expect of [{ serverName: 'alpha-host' }, { engineEdition: 3 }, { serverName: 'alpha-host', engineEdition: 3 }]) {
    it(`${JSON.stringify(expect)} loads and satisfies every rule that requires expect`, () => {
      assert.deepEqual(validateSemantics(parse(writable(expect))), []);
      assert.deepEqual(validateSemantics(parse(config({ server: 'localhost', local: true, expect, read: { validate: false } }))), []);
    });
  }
  it('an empty expect is refused by the schema', () => {
    assert.throws(() => parse(writable({})), (error) => error instanceof ConfigError && /\/environments\/alpha\/expect: must hold at least 1 entry/.test(error.message));
  });
});
