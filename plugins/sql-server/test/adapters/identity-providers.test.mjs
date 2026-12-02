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
  createCommandSecretProvider({ env, allowedEnv: ['P7_USER', 'P7_PASSWORD'], cwd: tmpdir(), timeoutMs: 10_000, maxStdoutBytes: 1_024, clock: systemClock });

describe('the SecretProvider port', () => {
  const providers = {
    env: createEnvSecretProvider({ P7_PASSWORD: SENTINEL }),
    fake: createFakeSecretProvider({ P7_PASSWORD: SENTINEL }),
  };
  for (const [kind, provider] of Object.entries(providers)) {
    it(`${kind}: resolve is async and describe names no value`, async () => {
      const pending = provider.resolve({ env: 'P7_PASSWORD' }, { key: 'k', label: 'environments.alpha.auth.password' });
      assert.ok(pending instanceof Promise);
      assert.equal(await pending, SENTINEL);
      assert.equal(JSON.stringify(provider.describe({ env: 'P7_PASSWORD' })).includes(SENTINEL), false);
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
  const READER = { type: 'sql-login', user: { env: 'P7_USER' }, password: { env: 'P7_PASSWORD' } };

  it('resolves an env user and a command password, and registers the password only', async () => {
    const registered = [];
    const both = createSqlLoginIdentity({ secrets: routing({ P7_USER: 'reader', P7_PASSWORD: SENTINEL }), register: (value) => registered.push(value) });
    const resolved = await both.authFor('alpha', { type: 'sql-login', user: { env: 'P7_USER' }, password: printer('P7_PASSWORD') }, { role: 'read' });
    assert.deepEqual(resolved, { type: 'default', options: { userName: 'reader', password: SENTINEL } });
    assert.deepEqual(registered, [SENTINEL]);
  });

  it('REDACT-SHORT warns once per principal that a password under four characters is masked only on its own, never naming it', async () => {
    const lines = [];
    const identity = createSqlLoginIdentity({ secrets: createEnvSecretProvider({ P7_USER: 'reader', P7_PASSWORD: 'z9q', P7_LONG: 'z9qx' }), warn: (line) => lines.push(line) });
    await identity.authFor('alpha', READER, { role: 'read' });
    await identity.authFor('alpha', READER, { role: 'read' });
    await identity.authFor('alpha', READER, { role: 'write' });
    await identity.authFor('beta', { ...READER, password: { env: 'P7_LONG' } }, { role: 'read' });
    assert.deepEqual(lines, [
      'sql-server: the password at environments.alpha.auth.password is shorter than 4 characters, so output masks it only where it appears on its own (a whole message or a whole JSON string)',
      'sql-server: the password at environments.alpha.write.auth.password is shorter than 4 characters, so output masks it only where it appears on its own (a whole message or a whole JSON string)',
    ]);
    assert.equal(lines.some((line) => line.includes('z9q')), false);
  });

  it('keys each ref by its config pointer, so a command user and a command password never share a value', async () => {
    const identity = createSqlLoginIdentity({ secrets: routing({ P7_USER: 'reader', P7_PASSWORD: SENTINEL }) });
    const auth = { type: 'sql-login', user: printer('P7_USER'), password: printer('P7_PASSWORD') };
    const read = await identity.authFor('alpha', auth, { role: 'read' });
    const write = await identity.authFor('alpha', auth, { role: 'write' });
    assert.deepEqual(read.options, { userName: 'reader', password: SENTINEL });
    assert.deepEqual(write.options, { userName: 'reader', password: SENTINEL });
  });

  it('names a missing variable and never a value', async () => {
    const identity = createSqlLoginIdentity({ secrets: createEnvSecretProvider({ P7_USER: 'reader' }) });
    await assert.rejects(identity.authFor('alpha', READER, { role: 'read' }), { message: 'variable P7_PASSWORD is not set in the server environment' });
  });

  const failing = (code, soft) => ({
    async resolve(ref, { label }) {
      const error = new SecretCommandError(code, { label, timedOut: code === 'secret-command-timeout' });
      assert.equal(error.soft, soft);
      throw error;
    },
    describe: () => ({}),
  });

  it('turns a soft helper timeout into a timeout in the secret phase', async () => {
    const identity = createSqlLoginIdentity({ secrets: failing('secret-command-timeout', true) });
    const error = await identity.authFor('alpha', READER, { role: 'read' }).catch((e) => e);
    assert.ok(error instanceof OutcomeError);
    assert.deepEqual([error.code, error.phase, error.environment], ['timeout', 'secret', 'alpha']);
    assert.match(error.message, /^alpha: the secret command for environments\.alpha\.auth\.(user|password) failed: secret-command-timeout /);
  });

  it('turns a hard helper failure into auth-failed in the secret phase', async () => {
    const identity = createSqlLoginIdentity({ secrets: failing('secret-command-exit', false) });
    const error = await identity.authFor('beta', READER, { role: 'write' }).catch((e) => e);
    assert.deepEqual([error.code, error.phase, error.environment], ['auth-failed', 'secret', 'beta']);
    assert.match(error.message, /environments\.beta\.write\.auth\.(user|password)/);
  });

  it('invalidate drops the command refs of one principal and says whether any was dropped', () => {
    const dropped = [];
    const identity = createSqlLoginIdentity({ secrets: { ...createFakeSecretProvider(), invalidate: (key) => dropped.push(key) } });
    assert.equal(identity.invalidate('alpha', READER, { role: 'read' }), false);
    assert.equal(identity.invalidate('alpha', { ...READER, password: printer('P7_PASSWORD') }, { role: 'write' }), true);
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
