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

const MATRIX = [
  ['env refs naming one variable', login(env('R_USER')), login(env('R_USER'), env('OTHER_PASSWORD')), 'equal'],
  ['env refs naming two variables', login(env('R_USER')), login(env('W_USER')), 'distinct'],
  ['two distinct command argvs', login(command('/opt/helper', 'reader')), login(command('/opt/helper', 'writer')), 'distinct'],
  ['identical command argvs', login(command('/opt/helper', 'reader')), login(command('/opt/helper', 'reader'), env('P')), 'equal'],
  ['an env ref and a command ref', login(env('R_USER')), login(command('/opt/helper', 'R_USER')), 'distinct'],
  ['two entra-default blocks without a clientId', entra(), entra(), 'equal'],
  ['clientIds differing only in case', entra({ clientId: CLIENT }), entra({ clientId: CLIENT.toUpperCase() }), 'equal'],
  ['two clientIds', entra({ clientId: CLIENT }), entra({ clientId: OTHER_CLIENT }), 'distinct'],
  ['one clientId in two tenants', entra({ clientId: CLIENT, tenantId: TENANT }), entra({ clientId: CLIENT }), 'distinct'],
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

describe('S108 the principal key, per secret kind', () => {
  for (const [label, a, b, expected] of MATRIX) {
    it(`S108 ${label}: ${expected}`, () => {
      assert.equal(samePrincipal(a, b), expected === 'equal');
      assert.equal(principalKey(a) === principalKey(b), expected === 'equal');
      const errors = validateSemantics(config({ alpha: [a, b] }));
      assert.deepEqual(errors, expected === 'equal' ? [SAME('alpha')] : []);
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

  it('S108 the key holds no password ref, so a password change keeps the principal', () => {
    assert.equal(principalKey(login(env('R_USER'), env('A'))), principalKey(login(env('R_USER'), command('/opt/helper'))));
  });
});
