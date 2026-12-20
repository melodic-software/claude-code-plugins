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

  const FLAGGED = [
    [['--password=hunter2'], 1],
    [['--password:hunter2'], 1],
    [['--pwd', 'hunter2'], 2],
    [['/password:hunter2'], 1],
    [['/PASSWORD', 'hunter2'], 2],
    [['-Passwd=hunter2'], 1],
    [['--pass', 'hunter2'], 2],
    [['--db-password=hunter2'], 1],
    [['--sa-password', 'hunter2'], 2],
    [['--passphrase=hunter2'], 1],
    [['--SA_PASSWORD:hunter2'], 1],
    [['-p=hunter2'], 1],
    [['-p=1433'], 1],
    [['-p:hunter2'], 1],
    [['-P=hunter2'], 1],
    [['--password', '/hunter2'], 2],
    [['--pwd', 'hunter2', '--host', 'h'], 2],
    [['--dbPassword=hunter2'], 1],
    [['/TargetPassword:hunter2'], 1],
    [['-SqlPassword', 'hunter2'], 2],
    [['--adminpwd', 'hunter2'], 2],
    [['--keyPassphrase=hunter2'], 1],
  ];
  function refusesAt(command, at) {
    const pattern = new RegExp(`/environments/alpha/auth/password/command/${at}: holds a literal password`);
    assert.throws(() => parse(withPassword({ command })), (e) => e instanceof ConfigError && pattern.test(e.message));
  }
  for (const [args, at] of FLAGGED) {
    it(`refuses a password flag carrying a value in argv: ${JSON.stringify(args)}`, () => {
      refusesAt(['/opt/helper', ...args], at);
    });
  }

  // sqlcmd, bcp and osql take -P attached or as the next element: https://learn.microsoft.com/en-us/sql/tools/sqlcmd/sqlcmd-utility
  // MySQL and MariaDB clients take -p attached only: https://dev.mysql.com/doc/refman/8.4/en/connection-options.html#option_general_password
  const CLIENT_FLAGGED = [
    [['/usr/bin/mysql', '-phunter2'], 1],
    [['/usr/bin/mariadb.sh', '-phunter2'], 1],
    [['/usr/bin/mysqldump', '-p=hunter2'], 1],
    [['C:\\Tools\\SQLCMD.EXE', '-S', 'db', '-P', 'hunter2'], 4],
    [['/opt/mssql-tools/bin/sqlcmd', '-Phunter2'], 1],
    [['C:\\Tools\\bcp.cmd', 'out', 'f', '-P', 'hunter2'], 4],
    [['C:\\Tools\\sqlcmd.bat', '-Phunter2'], 1],
    [['C:\\Tools\\osql.exe', '-S', 'db', '-P', 'hunter2'], 4],
    [['/usr/bin/osql', '-Phunter2'], 1],
    [['/usr/bin/mysqlsh', '-phunter2'], 1],
    [['/usr/bin/mysqlimport', '-phunter2'], 1],
    [['/usr/bin/mysqlcheck', '-phunter2'], 1],
    [['/usr/bin/mysqldump', '-phunter2'], 1],
    [['/usr/bin/mariadb-admin', '-phunter2'], 1],
    [['/usr/bin/mysql', '--password=hunter2'], 1],
    [['/usr/bin/mysql', '--db-password', 'hunter2'], 2],
  ];
  for (const [command, at] of CLIENT_FLAGGED) {
    it(`refuses a known client's short password flag carrying a value: ${JSON.stringify(command)}`, () => {
      refusesAt(command, at);
    });
  }

  const LOCATION_ARGV = [
    ['/opt/helper', '--password-entry', 'alpha'],
    ['/opt/helper', '--entry', 'password'],
    ['/opt/helper', '--store', 'alpha', '-p'],
    ['/opt/helper', '--profile', 'alpha'],
    ['/opt/helper', '/opt/data/pwd'],
    ['/opt/helper', '--password', 'env:DB_PASSWORD'],
    ['/opt/helper', '--password=file:/run/secrets/db'],
    ['/opt/helper', '--password-file', '/run/secrets/db'],
    ['/opt/helper', '-p', '1433'],
    ['/opt/helper', '-p=env:DB_PASSWORD'],
    ['/opt/mssql-tools/bin/sqlcmd', '-p', '1'],
    ['/usr/bin/mysql', '-p', 'env:MYSQL_PWD'],
    ['/usr/bin/mysql', '-p', 'alpha'],
    ['/opt/helper', '--no-password', '--host', 'h'],
    ['/opt/helper', '--ask-password', '--x'],
    ['/opt/helper', '/password', '/quiet'],
    ['/opt/mssql-tools/bin/sqlcmd', '-S', 'db', '-P', '-d', 'app'],
    ['/opt/helper', '--password'],
    ['/opt/helper', '--bypass', 'cache'],
    ['/opt/helper', '--compass', 'north'],
    ['/opt/helper', '--passwordHint', 'blue'],
    ['/usr/bin/mysql', '--password', 'app'],
    ['/usr/bin/mariadb-admin', '--password', 'status'],
    ['/usr/bin/mysqlsh', '-p', 'alpha'],
  ];
  for (const command of LOCATION_ARGV) {
    it(`accepts argv naming where a password lives: ${JSON.stringify(command)}`, () => {
      assert.deepEqual(parse(withPassword({ command })).environments.alpha.auth.password.command, command);
    });
  }

  it('accepts a tenantId on entra-default', () => {
    const config = { schemaVersion: 1, environments: { alpha: { server: 'localhost', databases: ['app'], auth: { type: 'entra-default', tenantId: '11111111-1111-1111-1111-111111111111' } } } };
    assert.equal(parse(config).environments.alpha.auth.tenantId, '11111111-1111-1111-1111-111111111111');
  });
});
