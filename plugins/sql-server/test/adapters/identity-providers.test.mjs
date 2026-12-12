// test-scope: plugins/sql-server/README.md
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { describe, it } from 'node:test';
import { systemClock } from '../../src/adapters/clock/system.mjs';
import { createEntraDefaultIdentity } from '../../src/adapters/identity/entra-default.mjs';
import { createFakeIdentity } from '../../src/adapters/identity/fake.mjs';
import { createSqlLoginIdentity } from '../../src/adapters/identity/sql-login.mjs';
import { SOFT_EXIT_CODE, SecretCommandError, createCommandSecretProvider } from '../../src/adapters/secret/command.mjs';
import { createEnvSecretProvider } from '../../src/adapters/secret/env.mjs';
import { createFakeSecretProvider } from '../../src/adapters/secret/fake.mjs';
import { principalKey } from '../../src/kernel/config/merge.mjs';
import { OutcomeError } from '../../src/kernel/policy/outcomes.mjs';

const SENTINEL = 'sentinel-7c-4be1d0a9';
const printer = (variable) => ({ command: [process.execPath, '-e', `process.stdout.write(process.env.${variable})`], allowedEnv: [variable] });

const commandProvider = (env) =>
  createCommandSecretProvider({ env, allowedEnv: ['TEST_USER', 'TEST_PASSWORD'], cwd: tmpdir(), timeoutMs: 10_000, maxStdoutBytes: 1_024, clock: systemClock });

describe('the SecretProvider port', () => {
  const providers = {
    env: createEnvSecretProvider({ TEST_PASSWORD: SENTINEL }),
    fake: createFakeSecretProvider({ TEST_PASSWORD: SENTINEL }),
  };
  for (const [kind, provider] of Object.entries(providers)) {
    it(`${kind}: resolve is async and describe names no value`, async () => {
      const pending = provider.resolve({ env: 'TEST_PASSWORD' }, { key: 'k', label: 'environments.alpha.auth.password' });
      assert.ok(pending instanceof Promise);
      assert.equal(await pending, SENTINEL);
      assert.equal(JSON.stringify(provider.describe({ env: 'TEST_PASSWORD' })).includes(SENTINEL), false);
    });
  }

  it('the README exit-code contract states the soft exit code the provider uses', () => {
    const readme = readFileSync(new URL('../../README.md', import.meta.url), 'utf8');
    const soft = /^\| exit (\d+) \(`EX_TEMPFAIL` in sysexits\) \| a soft failure/m.exec(readme);
    assert.equal(Number(soft?.[1]), SOFT_EXIT_CODE);
  });

  it('command: describe names the kind and argument count, never an argv element', () => {
    const described = commandProvider({}).describe({ command: ['/opt/helper', SENTINEL] });
    assert.deepEqual(described, { kind: 'command', argumentCount: 1, cacheLastKnownGood: false });
  });
});

describe('sql-login over the SecretProvider port', () => {
  const READER = { type: 'sql-login', user: { env: 'TEST_USER' }, password: { env: 'TEST_PASSWORD' } };

  it('resolves an env user and a command password, and registers the password only', async () => {
    const registered = [];
    const both = createSqlLoginIdentity({ secrets: routing({ TEST_USER: 'reader', TEST_PASSWORD: SENTINEL }), register: (value) => registered.push(value) });
    const resolved = await both.authFor('alpha', { type: 'sql-login', user: { env: 'TEST_USER' }, password: printer('TEST_PASSWORD') }, { role: 'read' });
    assert.deepEqual(resolved, { type: 'default', options: { userName: 'reader', password: SENTINEL } });
    assert.deepEqual(registered, [SENTINEL]);
  });

  it('REDACT-SHORT warns once per principal that a password under four characters is masked only on its own, never naming it', async () => {
    const lines = [];
    const identity = createSqlLoginIdentity({ secrets: createEnvSecretProvider({ TEST_USER: 'reader', TEST_PASSWORD: 'z9q', TEST_LONG: 'z9qx' }), warn: (line) => lines.push(line) });
    await identity.authFor('alpha', READER, { role: 'read' });
    await identity.authFor('alpha', READER, { role: 'read' });
    await identity.authFor('alpha', READER, { role: 'write' });
    await identity.authFor('beta', { ...READER, password: { env: 'TEST_LONG' } }, { role: 'read' });
    assert.deepEqual(lines, [
      'sql-server: the password at environments.alpha.auth.password is shorter than 4 characters, so output masks it only where it appears on its own (a whole message or a whole JSON string)',
      'sql-server: the password at environments.alpha.write.auth.password is shorter than 4 characters, so output masks it only where it appears on its own (a whole message or a whole JSON string)',
    ]);
    assert.equal(lines.some((line) => line.includes('z9q')), false);
  });

  it('keys each ref by its config pointer, so a command user and a command password never share a value', async () => {
    const identity = createSqlLoginIdentity({ secrets: routing({ TEST_USER: 'reader', TEST_PASSWORD: SENTINEL }) });
    const auth = { type: 'sql-login', user: printer('TEST_USER'), password: printer('TEST_PASSWORD') };
    const read = await identity.authFor('alpha', auth, { role: 'read' });
    const write = await identity.authFor('alpha', auth, { role: 'write' });
    assert.deepEqual(read.options, { userName: 'reader', password: SENTINEL });
    assert.deepEqual(write.options, { userName: 'reader', password: SENTINEL });
  });

  it('names each last-known-good entry by server (case-blind), port, principal, argv and field', async () => {
    const seen = [];
    const secrets = { resolve: async (ref, { cacheKey }) => (seen.push(cacheKey), 'v'), describe: () => ({}) };
    const identity = createSqlLoginIdentity({ secrets });
    const auth = ({ user = printer('TEST_USER'), password = printer('TEST_PASSWORD') } = {}) => ({ type: 'sql-login', user, password });
    const keysFor = async (target, a = auth()) => {
      seen.length = 0;
      await identity.authFor('alpha', a, { role: 'read', ...target });
      return [...seen];
    };
    const at = { server: 'db.example.test', port: 1433 };
    const [user, password] = await keysFor(at);
    assert.notEqual(user, password, 'the user and the password field never share an entry');
    assert.deepEqual(await keysFor({ server: 'DB.Example.TEST', port: 1433 }), [user, password]);
    for (const [change, target, a] of [
      ['another server', { ...at, server: 'db2.example.test' }],
      ['another port', { ...at, port: 1434 }],
      ['another user reference', at, auth({ user: printer('TEST_OTHER_USER') })],
    ]) {
      const [otherUser, otherPassword] = await keysFor(target, a);
      assert.notEqual(otherUser, user, `${change}: the user entry moves`);
      assert.notEqual(otherPassword, password, `${change}: the password entry moves`);
    }
    const [sameUser, movedPassword] = await keysFor(at, auth({ password: { ...printer('TEST_PASSWORD'), command: [process.execPath, '-e', 'process.stdout.write("x")'] } }));
    assert.equal(sameUser, user, 'another password helper keeps the user entry');
    assert.notEqual(movedPassword, password, 'another password helper argv moves the password entry');
  });

  it('names a missing variable and never a value', async () => {
    const identity = createSqlLoginIdentity({ secrets: createEnvSecretProvider({ TEST_USER: 'reader' }) });
    await assert.rejects(identity.authFor('alpha', READER, { role: 'read' }), { message: 'variable TEST_PASSWORD is not set in the server environment' });
  });

  /** A provider failing as the command provider does: only its timer sets timedOut, on a clean or an unclean kill. */
  const failing = (code, { soft, timedOut = false }) => ({
    async resolve(ref, { label }) {
      const error = new SecretCommandError(code, { label, timedOut });
      assert.equal(error.soft, soft);
      throw error;
    },
    describe: () => ({}),
  });

  it('turns a soft helper timeout into a timeout in the secret phase', async () => {
    const identity = createSqlLoginIdentity({ secrets: failing('secret-command-timeout', { soft: true, timedOut: true }) });
    const error = await identity.authFor('alpha', READER, { role: 'read' }).catch((e) => e);
    assert.ok(error instanceof OutcomeError);
    assert.deepEqual([error.code, error.phase, error.environment, error.timedOut], ['timeout', 'secret', 'alpha', true]);
    assert.match(error.message, /^alpha: the secret command for environments\.alpha\.auth\.(user|password) failed: secret-command-timeout /);
  });

  it('turns an unclean helper timeout into a timeout in the secret phase, not auth-failed', async () => {
    const identity = createSqlLoginIdentity({ secrets: failing('secret-command-timeout-unclean', { soft: false, timedOut: true }) });
    const error = await identity.authFor('alpha', READER, { role: 'read' }).catch((e) => e);
    assert.ok(error instanceof OutcomeError);
    assert.deepEqual([error.code, error.phase, error.environment, error.timedOut], ['timeout', 'secret', 'alpha', true]);
    assert.match(error.message, /failed: secret-command-timeout-unclean /);
  });

  it('turns a hard helper failure into auth-failed in the secret phase', async () => {
    const identity = createSqlLoginIdentity({ secrets: failing('secret-command-exit', { soft: false }) });
    const error = await identity.authFor('beta', READER, { role: 'write' }).catch((e) => e);
    assert.deepEqual([error.code, error.phase, error.environment], ['auth-failed', 'secret', 'beta']);
    assert.match(error.message, /environments\.beta\.write\.auth\.(user|password)/);
  });

  it('invalidate drops the command refs of one principal and says whether any was dropped', () => {
    const dropped = [];
    const identity = createSqlLoginIdentity({ secrets: { ...createFakeSecretProvider(), invalidate: (key) => dropped.push(key) } });
    assert.equal(identity.invalidate('alpha', READER, { role: 'read' }), false);
    assert.equal(identity.invalidate('alpha', { ...READER, password: printer('TEST_PASSWORD') }, { role: 'write' }), true);
    assert.deepEqual(dropped, ['environments.alpha.write.auth.password']);
  });

  it('principalKey is the kernel key', () => {
    assert.equal(createSqlLoginIdentity({ secrets: createFakeSecretProvider() }).principalKey(READER), principalKey(READER));
  });
});

/** Routes env refs to the env provider and command refs to a real command provider. */
function routing(env) {
  const byEnv = createEnvSecretProvider(env);
  const byCommand = commandProvider(env);
  return {
    resolve: (ref, options) => ('command' in ref ? byCommand : byEnv).resolve(ref, options),
    describe: (ref) => ('command' in ref ? byCommand : byEnv).describe(ref),
    invalidate: (key) => byCommand.invalidate(key),
  };
}

describe('S87 entra-default holds one credential per identity', () => {
  const A = '00000000-0000-0000-0000-00000000000a';
  const B = '00000000-0000-0000-0000-00000000000b';

  it('S87 (1) four environments over two identities, connected concurrently across two databases each, build two credentials', async () => {
    const built = [];
    const identity = createEntraDefaultIdentity({
      createCredential: async (clientId, tenantId) => {
        built.push([clientId, tenantId]);
        await new Promise((resolve) => setImmediate(resolve));
        return { clientId };
      },
    });
    const environments = { alpha: { clientId: A }, beta: { clientId: A.toUpperCase() }, gamma: { clientId: B }, delta: { clientId: B } };
    const auths = await Promise.all(
      Object.entries(environments).flatMap(([name, fields]) => [1, 2].map(() => identity.authFor(name, { type: 'entra-default', ...fields }, { role: 'read' }))),
    );
    assert.deepEqual(built.sort(), [[A, undefined], [B, undefined]]);
    assert.deepEqual(auths.map((auth) => auth.options.credential.clientId), [A, A, A, A, B, B, B, B]);
  });

  it('S87 (1) a factory rejection resets the memo, and the next call builds again', async () => {
    let calls = 0;
    const identity = createEntraDefaultIdentity({
      createCredential: () => {
        calls += 1;
        if (calls === 1) throw new Error('no credential source answered');
        return { ok: true };
      },
    });
    await assert.rejects(identity.authFor('alpha', { type: 'entra-default', clientId: A }));
    assert.deepEqual((await identity.authFor('alpha', { type: 'entra-default', clientId: A })).options.credential, { ok: true });
    assert.equal(calls, 2);
  });

  it('passes the tenant to the factory, and one client in two tenants is two credentials', async () => {
    const built = [];
    const identity = createEntraDefaultIdentity({ createCredential: (clientId, tenantId) => built.push([clientId, tenantId]) });
    await identity.authFor('alpha', { type: 'entra-default', clientId: A, tenantId: 'tenant-one' });
    await identity.authFor('beta', { type: 'entra-default', clientId: A });
    assert.deepEqual(built, [[A, 'tenant-one'], [A, undefined]]);
  });

  it('never re-fetches on a login failure', () => {
    assert.equal(createEntraDefaultIdentity().invalidate('alpha', { type: 'entra-default' }, { role: 'read' }), false);
  });
});

describe('the IdentityProvider port', () => {
  for (const [kind, identity] of Object.entries({
    'sql-login': createSqlLoginIdentity({ secrets: createFakeSecretProvider() }),
    'entra-default': createEntraDefaultIdentity(),
    fake: createFakeIdentity(),
  })) {
    it(`${kind}: authFor and principalKey`, () => {
      assert.equal(typeof identity.authFor, 'function');
      assert.equal(identity.principalKey({ type: 'entra-default', clientId: 'X' }), principalKey({ type: 'entra-default', clientId: 'x' }));
    });
  }
});
