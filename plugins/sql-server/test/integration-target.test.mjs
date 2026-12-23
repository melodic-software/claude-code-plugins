import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import {
  OUT_OF_SCOPE_REFUSAL,
  SECOND_ENVIRONMENT_DATABASE,
  USAGE,
  fingerprintQuery,
  fixtureBatches,
  impersonatedReaderBatches,
  parseTarget,
  scriptBatches,
  secondEnvironmentBatches,
  writeBoundBatches,
} from '../integration/target.mjs';

const AZURE = { kind: 'azure', server: 'example-dev.database.windows.net' };
const PRINCIPALS = { reader: 'r', readerPassword: 'rp', writer: 'w', writerPassword: 'wp' };

describe('parseTarget', () => {
  it('defaults to the local container', () => assert.deepEqual(parseTarget([]), { kind: 'local' }));
  it('takes an Azure logical server', () => assert.deepEqual(parseTarget(['--azure-server', AZURE.server]), AZURE));
  for (const argv of [
    ['--azure-server'],
    ['--azure-server', ''],
    ['--azure-server', 'localhost'],
    ['--azure-server', `${AZURE.server};Password=x`],
    ['--azure-server', AZURE.server, 'extra'],
    ['--server', AZURE.server],
  ]) {
    it(`refuses ${JSON.stringify(argv)}`, () => assert.throws(() => parseTarget(argv), { message: USAGE }));
  }
});

describe('fixtureBatches', () => {
  it('creates contained users in app alone on Azure', () => {
    const sql = fixtureBatches(AZURE, PRINCIPALS).join('\n');
    assert.match(sql, /CREATE USER \[r\] WITH PASSWORD = N'rp';/);
    assert.match(sql, /CREATE USER \[w\] WITH PASSWORD = N'wp';/);
    assert.doesNotMatch(sql, /CREATE LOGIN|CREATE DATABASE|\bUSE\b|ledger/);
  });
  it('creates logins, two databases and login-mapped users locally', () => {
    const sql = fixtureBatches({ kind: 'local' }, PRINCIPALS).join('\n');
    assert.match(sql, /CREATE LOGIN \[r\] WITH PASSWORD = N'rp';/);
    assert.match(sql, /CREATE DATABASE \[other\];/);
    assert.match(sql, /CREATE USER \[r\] FOR LOGIN \[r\];/);
  });
  it('gives the reader db_datareader alone', () => {
    for (const target of [AZURE, { kind: 'local' }]) {
      const grants = fixtureBatches(target, PRINCIPALS).filter((sql) => /MEMBER \[r\]/.test(sql));
      assert.deepEqual(grants, ['ALTER ROLE db_datareader ADD MEMBER [r];']);
    }
  });
});

describe('secondEnvironmentBatches', () => {
  const SECOND = { secondReader: 'r2', secondReaderPassword: 'r2p' };
  it('creates a second login and a third database that login can only read, and returns to master', () => {
    const batches = secondEnvironmentBatches(SECOND);
    assert.equal(batches[0], "CREATE LOGIN [r2] WITH PASSWORD = N'r2p';");
    assert.equal(batches[1], `CREATE DATABASE [${SECOND_ENVIRONMENT_DATABASE}];`);
    assert.ok(batches.includes('CREATE USER [r2] FOR LOGIN [r2];'));
    assert.deepEqual(batches.filter((sql) => /MEMBER \[/.test(sql)), ['ALTER ROLE db_datareader ADD MEMBER [r2];']);
    assert.equal(batches.at(-1), 'USE [master];');
    assert.doesNotMatch(batches.join('\n'), /\[other\]|\[app\]|\[r\]|\[w\]/);
  });
});

describe('login-mapped principals', () => {
  const principalLines = (batches) => batches.filter((sql) => /^(CREATE USER|ALTER ROLE)/.test(sql));
  const SHARED = [
    'CREATE USER [r] FOR LOGIN [r];',
    'ALTER ROLE db_datareader ADD MEMBER [r];',
    'CREATE USER [w] FOR LOGIN [w];',
    'ALTER ROLE db_datareader ADD MEMBER [w];',
    'ALTER ROLE db_datawriter ADD MEMBER [w];',
  ];
  it('gives the write-bound database a read-only reader and a reading, writing writer', () => {
    assert.deepEqual(principalLines(writeBoundBatches(PRINCIPALS)), SHARED);
  });
  it('gives the script database the same principals, with DDL rights for the writer', () => {
    assert.deepEqual(principalLines(scriptBatches(PRINCIPALS)), [...SHARED, 'ALTER ROLE db_ddladmin ADD MEMBER [w];']);
  });
});

describe('impersonatedReaderBatches', () => {
  it('creates a user without a login in app, in db_datareader alone, and returns to master', () => {
    assert.deepEqual(impersonatedReaderBatches({ labReader: 'lr' }), [
      'USE [app];',
      'CREATE USER [lr] WITHOUT LOGIN;',
      'ALTER ROLE db_datareader ADD MEMBER [lr];',
      'USE [master];',
    ]);
  });
});

describe('fingerprintQuery', () => {
  it('reads only app on Azure, which refuses cross-database names', () => {
    assert.doesNotMatch(fingerprintQuery(AZURE), /other\.|sys\.databases|sys\.server_principals/);
    assert.match(fingerprintQuery(AZURE), /AS itemRows/);
  });
  it('also reads the second database and the server locally', () => {
    assert.match(fingerprintQuery({ kind: 'local' }), /other\.dbo\.ledger\) AS ledgerRows/);
  });
});

describe('OUT_OF_SCOPE_REFUSAL', () => {
  it("matches Azure SQL Database's cross-database refusal", () => assert.match(
    "Reference to database and/or server name in 'other.dbo.ledger' is not supported in this version of SQL Server.",
    OUT_OF_SCOPE_REFUSAL.azure.pattern,
  ));
  it("matches the local login's database refusal", () => assert.match(
    'The server principal "mcp_reader" is not able to access the database "other" under the current security context.',
    OUT_OF_SCOPE_REFUSAL.local.pattern,
  ));
});
