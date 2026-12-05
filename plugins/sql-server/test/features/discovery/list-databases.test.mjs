// test-scope: plugins/sql-server/.claude-plugin/plugin.json
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { describe, it } from 'node:test';
import { MASTER_SCOPE } from '../../../src/features/discovery/sql.mjs';
import { discoveryOperations } from '../../../src/features/discovery/tools.mjs';
import { DriverError } from '../../../src/kernel/session/driver-error.mjs';
import { CallCancelled } from '../../../src/kernel/session/pool-registry.mjs';
import { bind, harness } from '../../kernel/session/harness.mjs';

const BOX_EDITION = 3;
const AZURE_SQL_DATABASE = 5;

/** MASTER_SCOPE rows the container suite (integration/read-path.mjs) captured, one per login. */
const { rows: MASTER } = JSON.parse(readFileSync(new URL('../../fixtures/list-databases-master-scope.json', import.meta.url), 'utf8'));

/**
 * A server reporting edition. Off Azure SQL Database the scope statement reports seesEvery; on it,
 * master's scope statement answers with a captured row (the server admin's by default). sys.databases
 * shows each database the names listed for it, or fails with the error listed.
 */
function server({ edition, seesEvery = 1, shows, connectError, onLoginFailure, ...rest }) {
  if (Object.hasOwn(rest, 'master') && rest.master === undefined) throw new Error('master row is undefined: a captured fixture key is missing');
  const master = rest.master ?? MASTER.serverAdmin;
  const answer = (sql, { batch, connection }) => {
    if (batch) return undefined;
    if (/SERVERPROPERTY\('EngineEdition'\)/.test(sql)) return [{ engineEdition: edition, seesEvery: edition === AZURE_SQL_DATABASE ? null : seesEvery }];
    if (sql === MASTER_SCOPE) return [master];
    if (/FROM sys\.databases/.test(sql)) {
      const seen = shows[connection.target.database];
      return seen instanceof Error ? seen : seen.map((name) => ({ name }));
    }
    throw new Error(`unexpected statement: ${sql}`);
  };
  const h = harness({ driver: { answer, connectError }, onLoginFailure });
  const databases = () => h.driver.log.filter((entry) => entry.event === 'open').map((entry) => entry.target.database);
  return { list: discoveryOperations(h.session(bind('alpha'))).listDatabases, databases, h };
}

const refusedTo = (database, number) => (attempt, target) =>
  target.database === database ? { kind: 'login', number, message: `Login to ${database} refused.` } : undefined;

describe('listDatabases', () => {
  it('on a box server where the login may see every database, lists what the default database shows as complete and never opens master', async () => {
    const { list, databases } = server({ edition: BOX_EDITION, shows: { app: ['app', 'master', 'reporting', 'tempdb'] } });
    assert.deepEqual(await list({ database: 'app' }), { names: ['app', 'master', 'reporting', 'tempdb'], complete: true });
    assert.deepEqual(databases(), ['app']);
  });

  it('on a box server where the login holds no permission that shows every database, says the list may be missing some', async () => {
    const { list } = server({ edition: BOX_EDITION, seesEvery: 0, shows: { app: ['app', 'master', 'tempdb'] } });
    const result = await list({ database: 'app' });
    assert.deepEqual([result.names, result.complete], [['app', 'master', 'tempdb'], false]);
    assert.match(result.reason, /VIEW ANY DATABASE/);
  });

  it('marks a list the row cap stopped as incomplete', async () => {
    const answer = (sql, { batch }) => {
      if (batch) return undefined;
      if (/SERVERPROPERTY/.test(sql)) return [{ engineEdition: BOX_EDITION, seesEvery: 1 }];
      return ['a', 'b', 'c'].map((name) => ({ name }));
    };
    const h = harness({ driver: { answer } });
    const result = await discoveryOperations(h.session(bind('alpha', { limits: { rowCap: 2 } }))).listDatabases({ database: 'app' });
    assert.deepEqual([result.names, result.complete], [['a', 'b'], false]);
    assert.match(result.reason, /limits\.rowCap/);
  });

  it('on Azure SQL Database, reads sys.databases in master, complete for the server admin, dbo there', async () => {
    const { list, databases } = server({
      edition: AZURE_SQL_DATABASE,
      shows: { app: ['app', 'master'], master: ['app', 'master', 'reporting', 'shop_east'] },
    });
    assert.deepEqual(await list({ database: 'app' }), { names: ['app', 'master', 'reporting', 'shop_east'], complete: true });
    assert.deepEqual(databases(), ['app', 'master']);
  });

  for (const [label, captured] of [
    ['##MS_DatabaseManager##, which holds ALTER ANY DATABASE', 'databaseManager'],
    ['##MS_DefinitionReader##, which holds VIEW ANY DATABASE', 'definitionReader'],
  ]) {
    it(`on Azure SQL Database, a list from master is complete when the login is a member of ${label}`, async () => {
      const { list } = server({ edition: AZURE_SQL_DATABASE, master: MASTER[captured], shows: { app: ['app', 'master'], master: ['app', 'master', 'sales'] } });
      assert.deepEqual(await list({ database: 'app' }), { names: ['app', 'master', 'sales'], complete: true });
    });
  }

  it('on Azure SQL Database, a list from master is incomplete when the login holds no server role and no grant there', async () => {
    const { list } = server({ edition: AZURE_SQL_DATABASE, master: MASTER.noServerRole, shows: { app: ['app', 'master'], master: ['app', 'master'] } });
    const result = await list({ database: 'app' });
    assert.deepEqual([result.names, result.complete], [['app', 'master'], false]);
    assert.match(result.reason, /not dbo in master/);
    assert.match(result.reason, /\(master checks: createDatabase=0, dbo=0, dboSid=0, databaseManager=0, definitionReader=0, inMaster=1\)$/);
  });

  /** Constructed rows, not captured: one grant or flag set and every other column 0. */
  const only = (column) => ({ createDatabase: 0, dbo: 0, dboSid: 0, databaseManager: 0, definitionReader: 0, inMaster: 0, [column]: 1 });

  it('on Azure SQL Database, a list from master is complete when the login SID is the one dbo maps to, even where USER_NAME() is not dbo', async () => {
    const { list } = server({ edition: AZURE_SQL_DATABASE, master: only('dboSid'), shows: { app: ['app', 'master'], master: ['app', 'master', 'sales'] } });
    assert.deepEqual(await list({ database: 'app' }), { names: ['app', 'master', 'sales'], complete: true });
  });

  it('on Azure SQL Database, an inMaster flag alone never makes a list complete', async () => {
    const { list } = server({ edition: AZURE_SQL_DATABASE, master: only('inMaster'), shows: { app: ['app', 'master'], master: ['app', 'master', 'sales'] } });
    assert.equal((await list({ database: 'app' })).complete, false);
  });

  for (const [label, number] of [['a failed login (18456)', 18456], ['a refused database (4060), transient on a user database', 4060]]) {
    it(`on Azure SQL Database, ${label} at master returns the default database's list as incomplete, once, without dropping the credential`, { timeout: 5_000 }, async () => {
      const heard = [];
      const { list, databases } = server({
        edition: AZURE_SQL_DATABASE,
        shows: { app: ['app', 'master'] },
        connectError: refusedTo('master', number),
        onLoginFailure: (event) => heard.push(event) && false,
      });
      const result = await list({ database: 'app' });
      assert.deepEqual([result.names, result.complete], [['app', 'master'], false]);
      assert.match(result.reason, /cannot sign in to master/);
      assert.deepEqual(databases(), ['app', 'master'], 'one sign-in attempt to master, no retry');
      assert.deepEqual(heard, [], 'a refused sign-in to master is expected, so it must not drop the cached credential');
    });
  }

  it('lets a master failure that is not a refused sign-in propagate', { timeout: 5_000 }, async () => {
    const statementFails = server({
      edition: AZURE_SQL_DATABASE,
      shows: { app: ['app', 'master'], master: new DriverError('Invalid object name.', { kind: 'server', number: 208 }) },
    });
    await assert.rejects(statementFails.list({ database: 'app' }), { outcome: 'server-error' });
    const unreachable = server({
      edition: AZURE_SQL_DATABASE,
      shows: { app: ['app', 'master'] },
      connectError: (attempt, target) => (target.database === 'master' ? { kind: 'unreachable', message: 'connect ECONNREFUSED' } : undefined),
    });
    await assert.rejects(unreachable.list({ database: 'app' }), { code: 'unreachable', phase: 'connect' });
  });

  it('passes a cancel during the master read through instead of reporting a partial list', async () => {
    const controller = new AbortController();
    const { list } = server({
      edition: AZURE_SQL_DATABASE,
      shows: { app: ['app', 'master'] },
      connectError: (attempt, target) => {
        if (target.database === 'master') controller.abort();
        return undefined;
      },
    });
    await assert.rejects(list({ database: 'app' }, { signal: controller.signal }), CallCancelled);
  });
});
