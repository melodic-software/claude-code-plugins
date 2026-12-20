import { EventEmitter } from 'node:events';
import { readFileSync } from 'node:fs';
import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { fileURLToPath } from 'node:url';
import pkg from '#package' with { type: 'json' };
import { createFakeClock } from '../../src/adapters/clock/fake.mjs';
import { systemClock } from '../../src/adapters/clock/system.mjs';
import { createFakeDriver } from '../../src/adapters/driver/fake.mjs';
import { classifyConnectError, classifyRequestError, createTediousDriver, selectLoginErrorNumber, tediousConfig } from '../../src/adapters/driver/tedious.mjs';
import { DRIVER_CONNECTION, PORTS } from '../../src/kernel/ports/ports.mjs';

const TEDIOUS_LOGIN_CAPTURE = JSON.parse(
  readFileSync(fileURLToPath(new URL('./fixtures/tedious-login-errors.json', import.meta.url)), 'utf8'),
);

const TARGET = {
  server: 'db.example.test',
  port: 1433,
  database: 'app',
  appName: 'contract',
  authentication: { type: 'default', options: { userName: 'u', password: 'p' } },
  tls: { encrypt: 'mandatory', trustServerCertificate: false },
  connectTimeoutMs: 15_000,
};

/** A tedious-shaped module recording every connection config it is given. */
async function recordingModule(options) {
  const module = await createFakeDriver(options).load();
  const configs = [];
  class Connection extends module.Connection {
    constructor(config) {
      super(config);
      configs.push(config);
    }
  }
  return { module: { ...module, Connection }, configs };
}

async function driverContract(driver) {
  assert.deepEqual(PORTS.driver, ['open']);
  const connection = await driver.open(TARGET);
  for (const method of DRIVER_CONNECTION) assert.equal(typeof connection[method], 'function', `connection lacks ${method}`);
  const columns = [];
  const rows = [];
  await connection.runBatch('SELECT 1 AS one', { statement: true, onColumns: (names) => columns.push(...names), onRow: (values) => rows.push(values) });
  assert.deepEqual(columns, ['one']);
  assert.deepEqual(rows, [[1]]);
  await connection.reset();
  assert.equal(connection.broken(), false);
  await connection.close();
  assert.equal(connection.broken(), true);
}

describe('the Driver port', () => {
  it('PORT-CONTRACT the fake driver honors the port contract', async () => {
    await driverContract(createFakeDriver({ rows: [{ one: 1 }] }));
  });

  it('PORT-CONTRACT the tedious adapter over a tedious-shaped module honors the same contract, opening with no driver retries', async () => {
    const { module, configs } = await recordingModule({ rows: [{ one: 1 }] });
    await driverContract(createTediousDriver({ load: async () => module }));
    assert.equal(configs[0].options.maxRetriesOnTransientErrors, 0);
    assert.equal(configs[0].options.requestTimeout, 0);
  });

  it('PORT-CONTRACT both clocks keep time on both scales and run and clear timers', async () => {
    assert.deepEqual(PORTS.clock, ['setTimeout', 'clearTimeout', 'now', 'monotonic']);
    for (const clock of [systemClock, createFakeClock()]) {
      const before = clock.monotonic();
      assert.ok(Math.abs(clock.now() - Date.now()) < 400 * 24 * 3600 * 1000, 'now() is epoch milliseconds');
      let fired = 0;
      const cleared = clock.setTimeout(() => (fired += 100), 1);
      clock.clearTimeout(cleared);
      await new Promise((resolve) => {
        clock.setTimeout(() => {
          fired += 1;
          resolve();
        }, 1);
        clock.advance?.(1);
      });
      assert.equal(fired, 1);
      assert.ok(clock.monotonic() >= before);
    }
  });
});

describe('the tedious options', () => {
  const build = (tls, extra = {}) => tediousConfig({ ...TARGET, tls: { trustServerCertificate: false, ...tls }, ...extra }, { readFile: () => Buffer.from('PEM-BYTES') });

  it('S82 maps encrypt, hostNameInCertificate and caFile onto the driver options', () => {
    assert.equal(build({ encrypt: 'strict' }).options.encrypt, 'strict');
    assert.equal(build({ encrypt: 'mandatory' }).options.encrypt, true);
    assert.equal(build({ encrypt: 'optional' }).options.encrypt, false);
    assert.equal(build({ encrypt: 'mandatory', hostNameInCertificate: 'db.internal.example' }).options.serverName, 'db.internal.example');
    const first = build({ encrypt: 'mandatory', caFile: '/etc/ssl/private-ca.pem' });
    const second = build({ encrypt: 'mandatory', caFile: '/etc/ssl/private-ca.pem' });
    assert.deepEqual(first.options.cryptoCredentialsDetails.ca, Buffer.from('PEM-BYTES'));
    assert.notEqual(first.options.cryptoCredentialsDetails, second.options.cryptoCredentialsDetails, 'a fresh object for each open');
    assert.equal(Object.hasOwn(build({ encrypt: 'mandatory' }).options, 'trustServerCertificate'), false);
    assert.equal(build({ encrypt: 'mandatory', trustServerCertificate: true }).options.trustServerCertificate, true);
  });

  it('S82 an unreadable caFile names the key, never the path', () => {
    assert.throws(
      () => tediousConfig({ ...TARGET, tls: { encrypt: 'mandatory', caFile: '/secret/place/ca.pem' } }, { readFile: () => { throw new Error('ENOENT /secret/place/ca.pem'); } }),
      (error) => error.kind === 'config' && /connection\.caFile/.test(error.message) && !error.message.includes('/secret/place'),
    );
  });

  it('DEFECT-PORT a configured port is the only endpoint the driver gets', () => {
    assert.equal(build({ encrypt: 'mandatory' }).options.port, 1433);
    const named = tediousConfig({ ...TARGET, port: undefined, instanceName: 'INST' });
    assert.equal(named.options.instanceName, 'INST');
    assert.equal(Object.hasOwn(named.options, 'port'), false);
  });

  it('S82 a TLS failure is classified tls, never unreachable', () => {
    const socket = (code) => Object.assign(new Error('Failed to connect'), { code: 'ESOCKET', cause: { code } });
    for (const code of ['ERR_TLS_CERT_ALTNAME_INVALID', 'DEPTH_ZERO_SELF_SIGNED_CERT', 'SELF_SIGNED_CERT_IN_CHAIN']) {
      assert.equal(classifyConnectError(socket(code)).kind, 'tls', code);
    }
    assert.equal(classifyConnectError(Object.assign(new Error('x'), { code: 'EENCRYPT' })).kind, 'tls');
    assert.equal(classifyConnectError(socket('ECONNREFUSED')).kind, 'unreachable');
    const reset = classifyConnectError(Object.assign(new Error('x'), { code: 'ESOCKET', cause: { errors: [{ code: 'ECONNRESET' }] } }));
    assert.deepEqual([reset.kind, reset.transient], ['unreachable', true]);
    const login = classifyConnectError(Object.assign(new Error('Login failed'), { code: 'ELOGIN' }), 18456);
    assert.deepEqual([login.kind, login.number], ['login', 18456]);
    const missingDb = classifyConnectError(Object.assign(new Error('Cannot open database'), { code: 'ELOGIN' }), 4060);
    assert.deepEqual([missingDb.kind, missingDb.number], ['login', 4060]);
    const unavailableDb = classifyConnectError(Object.assign(new Error('Database unavailable'), { code: 'ELOGIN' }), 40613);
    assert.deepEqual([unavailableDb.kind, unavailableDb.number], ['login', 40613]);
    const fallbackNum = classifyConnectError(Object.assign(new Error('Cannot open database'), { code: 'ELOGIN', number: 4060 }), 18456);
    assert.deepEqual([fallbackNum.kind, fallbackNum.number], ['login', 4060]);
  });

  it('tedious connect errorMessage replay preserves captured database-refusal numbers over generic 18456', async () => {
    assert.equal(TEDIOUS_LOGIN_CAPTURE.producer, `tedious@${pkg.dependencies.tedious}`);

    for (const scenario of TEDIOUS_LOGIN_CAPTURE.scenarios) {
      const replay = (errorMessages) => {
        class CapturedConnection extends EventEmitter {
          connect(callback) {
            setImmediate(() => {
              for (const token of errorMessages) this.emit('errorMessage', { ...token });
              const err = Object.assign(new Error(scenario.connectError.message), {
                name: scenario.connectError.name,
                code: scenario.connectError.code,
              });
              callback(err);
            });
          }

          close() {
            setImmediate(() => this.emit('end'));
          }
        }
        return createTediousDriver({ load: async () => ({ Connection: CapturedConnection, Request: class {}, TYPES: {} }) });
      };

      const capturedDriver = replay(scenario.errorMessages);
      await assert.rejects(capturedDriver.open(TARGET), (error) => {
        assert.equal(error.kind, 'login');
        assert.equal(error.code, scenario.connectError.code);
        assert.equal(error.message, scenario.connectError.message);
        assert.equal(error.number, scenario.expectedNumber, scenario.name);
        return true;
      });

      if (scenario.errorMessages.length > 1) {
        const reversedDriver = replay([...scenario.errorMessages].reverse());
        await assert.rejects(reversedDriver.open(TARGET), (error) => {
          assert.equal(error.kind, 'login');
          assert.equal(error.code, scenario.connectError.code);
          assert.equal(error.number, scenario.expectedNumber, `${scenario.name} (reversed)`);
          return true;
        });
      }
    }

    assert.equal(selectLoginErrorNumber(undefined, 4060), 4060);
    assert.equal(selectLoginErrorNumber(4060, 18456), 4060);
    assert.equal(selectLoginErrorNumber(18456, 4060), 4060);
    assert.equal(selectLoginErrorNumber(18456, 40613), 40613);
    assert.equal(selectLoginErrorNumber(18456, 40501), 40501);
    assert.equal(selectLoginErrorNumber(18456, 18456), 18456);
    assert.equal(selectLoginErrorNumber(undefined, undefined), undefined);

    const blankFirstToken = TEDIOUS_LOGIN_CAPTURE.scenarios[0];
    class MissingNumberConnection extends EventEmitter {
      connect(callback) {
        setImmediate(() => {
          this.emit('errorMessage', {});
          this.emit('errorMessage', { ...blankFirstToken.errorMessages[0] });
          callback(Object.assign(new Error(blankFirstToken.connectError.message), { code: blankFirstToken.connectError.code }));
        });
      }

      close() {
        setImmediate(() => this.emit('end'));
      }
    }
    const driver = createTediousDriver({ load: async () => ({ Connection: MissingNumberConnection, Request: class {}, TYPES: {} }) });
    await assert.rejects(driver.open(TARGET), (error) => {
      assert.equal(error.kind, 'login');
      assert.equal(error.code, 'ELOGIN');
      assert.equal(error.number, 4060);
      return true;
    });
  });

  it('a request that loses its socket after it is sent is classified closed, not a server error', () => {
    for (const code of ['ECONNRESET', 'EPIPE', 'ESOCKET', 'ETIMEDOUT', 'ECONNABORTED', 'ENETDOWN', 'EHOSTDOWN', 'EPROTO', 'ERR_SSL_DECRYPTION_FAILED_OR_BAD_RECORD_MAC']) {
      assert.equal(classifyRequestError(Object.assign(new Error('Connection lost - read ECONNRESET'), { code })).kind, 'closed', code);
    }
    const server = classifyRequestError(Object.assign(new Error("Invalid object name 't'."), { code: 'EREQUEST', number: 208 }));
    assert.deepEqual([server.kind, server.number], ['server', 208]);
    assert.equal(classifyRequestError(Object.assign(new Error('Timeout'), { code: 'ETIMEOUT' })).kind, 'timeout');
    assert.equal(classifyRequestError(Object.assign(new Error('read EUNLISTED'), { code: 'EUNLISTED', syscall: 'read' })).kind, 'closed');
    assert.equal(classifyRequestError(Object.assign(new Error('bad parameter'), { code: 'EPARAM' })).kind, 'server');
  });
});
