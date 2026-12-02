import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { principalKey, samePrincipal } from '../../../src/kernel/config/merge.mjs';
import { bindRegistration } from '../../../src/kernel/config/registration.mjs';
import { validateSemantics } from '../../../src/kernel/config/semantics.mjs';

const env = (name) => ({ env: name });
const command = (...argv) => ({ command: argv });
const login = (user, password = env('ANY_PASSWORD')) => ({ type: 'sql-login', user, password });
const entra = (fields = {}) => ({ type: 'entra-default', ...fields });
const CLIENT = '00000000-0000-0000-0000-00000000000a';
const OTHER_CLIENT = '00000000-0000-0000-0000-00000000000b';
const TENANT = '11111111-1111-1111-1111-111111111111';
const OTHER_TENANT = '22222222-2222-2222-2222-222222222222';

const MATRIX = [
  ['env refs naming one variable', login(env('R_USER')), login(env('R_USER'), env('OTHER_PASSWORD')), 'equal'],
  ['env refs naming two variables', login(env('R_USER')), login(env('W_USER')), 'distinct'],
  ['two distinct command argvs', login(command('/opt/helper', 'reader')), login(command('/opt/helper', 'writer')), 'distinct'],
  ['identical command argvs', login(command('/opt/helper', 'reader')), login(command('/opt/helper', 'reader'), env('P')), 'equal'],
  ['an env ref and a command ref', login(env('R_USER')), login(command('/opt/helper', 'R_USER')), 'distinct'],
  ['two entra-default blocks without a clientId', entra(), entra(), 'equal'],
  ['clientIds differing only in case', entra({ clientId: CLIENT }), entra({ clientId: CLIENT.toUpperCase() }), 'equal'],
  ['two clientIds', entra({ clientId: CLIENT }), entra({ clientId: OTHER_CLIENT }), 'distinct'],
  ['a sql-login and an entra-default principal', login(env('R_USER')), entra(), 'distinct'],
];

const config = (environments) => ({
  schemaVersion: 1,
  environments: Object.fromEntries(
    Object.entries(environments).map(([name, [read, write]]) => [
      name,
      { server: 'db.example.test', databases: ['app'], expect: { serverName: 'db' }, auth: read, write: { auth: write, mode: 'approve' } },
    ]),
  ),
});

const SAME = (name) => `/environments/${name}/write/auth: names the read principal; under read-only-principal the write principal must be a separate login`;
const ENTRA_NOTE =
  ' (the rule compares references, and distinct clientIds count as distinct logins only where a managed or workload identity serves them)';
const ENTRA_SAME = (name) => `${SAME(name)}${ENTRA_NOTE}`;
const ENTRA_BIND = (name) => `environments.${name}.write.auth names the read principal; the write principal must be a separate login${ENTRA_NOTE}`;

describe('S108 the principal key, per secret kind', () => {
  for (const [label, a, b, expected] of MATRIX) {
    it(`S108 ${label}: ${expected}`, () => {
      assert.equal(samePrincipal(a, b), expected === 'equal');
      assert.equal(principalKey(a) === principalKey(b), expected === 'equal');
      const errors = validateSemantics(config({ alpha: [a, b] }));
      const refusal = a.type === 'entra-default' ? ENTRA_SAME('alpha') : SAME('alpha');
      assert.deepEqual(errors, expected === 'equal' ? [refusal] : []);
    });
  }

  it('S108 a two-environment config refuses only the environment whose keys are equal', () => {
    const errors = validateSemantics(config({
      alpha: [login(command('/opt/helper', 'reader')), login(command('/opt/helper', 'writer'))],
      beta: [login(command('/opt/helper', 'reader')), login(command('/opt/helper', 'reader'))],
    }));
    assert.deepEqual(errors, [SAME('beta')]);
  });

  it('S108 binding with --write accepts distinct command refs and refuses identical ones', () => {
    const both = config({
      alpha: [login(command('/opt/helper', 'reader')), login(command('/opt/helper', 'writer'))],
      beta: [login(command('/opt/helper', 'reader')), login(command('/opt/helper', 'reader'))],
    });
    assert.equal(bindRegistration(both, 'alpha', { write: true }).write.auth.user.command[1], 'writer');
    assert.throws(() => bindRegistration(both, 'beta', { write: true }), {
      message: 'environments.beta.write.auth names the read principal; the write principal must be a separate login',
    });
  });

  // The separate-login rule treats an unset tenant as possibly any tenant, and an unset clientId as
  // possibly the identity a clientId names (off a managed or workload identity, DefaultAzureCredential
  // falls through to one developer credential whatever clientId says), so blocks whose keys differ
  // may still sign in as one login.
  const RULE = [
    ['no tenant against a named tenant, no clientId', entra(), entra({ tenantId: TENANT }), 'refused'],
    ['one clientId, a tenant on one side only', entra({ clientId: CLIENT }), entra({ clientId: CLIENT, tenantId: TENANT.toUpperCase() }), 'refused'],
    ['one clientId in two named tenants', entra({ clientId: CLIENT, tenantId: TENANT }), entra({ clientId: CLIENT, tenantId: OTHER_TENANT }), 'accepted'],
    ['two clientIds, a tenant on one side only', entra({ clientId: CLIENT }), entra({ clientId: OTHER_CLIENT, tenantId: TENANT }), 'accepted'],
    ['a clientId on one side only, one tenant', entra({ tenantId: TENANT }), entra({ clientId: CLIENT, tenantId: TENANT }), 'refused'],
    ['no clientId read, a clientId write', entra(), entra({ clientId: OTHER_CLIENT }), 'refused'],
    ['a clientId read, no clientId write', entra({ clientId: CLIENT.toUpperCase() }), entra(), 'refused'],
    ['two clientIds, no tenant (the documented limit: references, not logins)', entra({ clientId: CLIENT }), entra({ clientId: OTHER_CLIENT }), 'accepted'],
  ];
  for (const [label, read, write, expected] of RULE) {
    it(`S108 separate-login rule, ${label}: ${expected}`, () => {
      assert.notEqual(principalKey(read), principalKey(write), 'pools and credentials keep the full key');
      assert.equal(samePrincipal(read, write), false);
      assert.deepEqual(validateSemantics(config({ alpha: [read, write] })), expected === 'refused' ? [ENTRA_SAME('alpha')] : []);
      const bind = () => bindRegistration(config({ alpha: [read, write] }), 'alpha', { write: true });
      if (expected === 'refused') assert.throws(bind, { message: ENTRA_BIND('alpha') });
      else assert.equal(bind().write.auth, write);
    });
  }

  it('S108 the key holds no password ref, so a password change keeps the principal', () => {
    assert.equal(principalKey(login(env('R_USER'), env('A'))), principalKey(login(env('R_USER'), command('/opt/helper'))));
  });
});
