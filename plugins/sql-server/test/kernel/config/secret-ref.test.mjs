// test-scope: plugins/sql-server/schemas/config.v1.schema.json
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { describe, it } from 'node:test';
import { ConfigError, createConfigParser } from '../../../src/kernel/config/model.mjs';

const schema = JSON.parse(readFileSync(new URL('../../../schemas/config.v1.schema.json', import.meta.url), 'utf8'));
const parse = createConfigParser(schema);

const withPassword = (password, user = { env: 'R_USER' }) => ({
  schemaVersion: 1,
  environments: { alpha: { server: 'localhost', databases: ['app'], auth: { type: 'sql-login', user, password } } },
});

describe('a secret reference names an environment variable or a command', () => {
  const ACCEPTED = {
    'an env ref': { env: 'R_PASSWORD' },
    'a POSIX command': { command: ['/opt/helper/fetch', 'alpha', '--flag=value'] },
    'a Windows command': { command: ['C:\\tools\\fetch.exe', 'alpha'] },
    'a command with its bounds and listed names': { command: ['/usr/bin/node', '/opt/fetch.mjs'], timeoutMs: 2_000, maxStdoutBytes: 4_096, allowedEnv: ['FETCH_TOKEN'] },
    'a command with the last-known-good cache and an age limit': { command: ['/opt/helper'], cacheLastKnownGood: true, maxAgeMs: 86_400_000 },
  };
  for (const [label, ref] of Object.entries(ACCEPTED)) {
    it(`accepts ${label}`, () => assert.deepEqual(parse(withPassword(ref)).environments.alpha.auth.password, ref));
  }

  it('accepts a command ref for the user too', () => {
    assert.deepEqual(parse(withPassword({ env: 'P' }, { command: ['/opt/helper', 'user'] })).environments.alpha.auth.user, { command: ['/opt/helper', 'user'] });
  });

  const REFUSED = {
    'env and command together': [{ env: 'P', command: ['/opt/helper'] }, /\/environments\/alpha\/auth/],
    'an empty command': [{ command: [] }, /\/environments\/alpha\/auth/],
    'an empty argv element': [{ command: ['/opt/helper', ''] }, /\/environments\/alpha\/auth/],
    'an unknown key': [{ command: ['/opt/helper'], shell: true }, /\/environments\/alpha\/auth/],
    'a relative first element': [{ command: ['helper.exe'] }, /\/environments\/alpha\/auth\/password\/command\/0: must be an absolute path/],
    'a drive-relative first element': [{ command: ['\\tools\\helper.exe'] }, /\/environments\/alpha\/auth\/password\/command\/0: must be an absolute path/],
    'a password pair in argv': [{ command: ['/opt/helper', 'Pwd=hunter2'] }, /\/environments\/alpha\/auth\/password\/command\/1: holds a literal password/],
    'a connection string in argv': [{ command: ['/opt/helper', 'server=db;user id=sa'] }, /\/environments\/alpha\/auth\/password\/command\/1: holds a literal connection string/],
    'a literal password string': ['hunter2', /\/environments\/alpha\/auth\/password: holds a literal password/],
  };
  for (const [label, [ref, message]] of Object.entries(REFUSED)) {
    it(`refuses ${label}`, () => assert.throws(() => parse(withPassword(ref)), (e) => e instanceof ConfigError && message.test(e.message)));
  }

  it('accepts a tenantId on entra-default', () => {
    const config = { schemaVersion: 1, environments: { alpha: { server: 'localhost', databases: ['app'], auth: { type: 'entra-default', tenantId: '11111111-1111-1111-1111-111111111111' } } } };
    assert.equal(parse(config).environments.alpha.auth.tenantId, '11111111-1111-1111-1111-111111111111');
  });
});
