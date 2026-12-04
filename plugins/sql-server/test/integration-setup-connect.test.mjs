import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { LOGINS, config, seed } from '../integration/setup-connect.mjs';

const isEnvReference = (value) => typeof value?.env === 'string' && Object.keys(value).length === 1;

describe('setup-connect config', () => {
  const { environments, audit } = config({ port: 14330, serverName: 'container-1', auditDir: 'audit-dir' });
  it('points every environment at the local container', () => {
    for (const [name, environment] of Object.entries(environments)) {
      assert.equal(environment.server, '127.0.0.1', name);
      assert.equal(environment.local, true, name);
      assert.deepEqual(environment.databases, ['app'], name);
    }
  });
  it('names every credential by environment variable, never by value', () => {
    for (const [name, environment] of Object.entries(environments)) {
      for (const auth of [environment.auth, environment.write?.auth].filter(Boolean)) {
        assert.equal(isEnvReference(auth.user), true, name);
        assert.equal(isEnvReference(auth.password), true, name);
      }
    }
  });
  it('writes the audit block only when given a directory', () => {
    assert.deepEqual(audit, { dir: 'audit-dir' });
    assert.equal('audit' in config({ port: 14330, serverName: 'container-1' }), false);
  });
});

describe('setup-connect seed', () => {
  const secrets = Object.fromEntries(LOGINS.map((name) => [name, `secret-${name}`]));
  const sql = seed(secrets).join('\n');
  it('creates each login with the password it is given', () => {
    for (const name of LOGINS) assert.match(sql, new RegExp(`CREATE LOGIN setup_${name} WITH PASSWORD = N'secret-${name}'`));
  });
  it('adds a linked server that names no outside data source', () => {
    assert.match(sql, /sp_addlinkedserver @server = N'loop_link'/);
    assert.doesNotMatch(sql, /@datasrc|@provstr|@location/i);
  });
});
