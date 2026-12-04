// test-scope: plugins/sql-server/.claude-plugin/plugin.json
import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { discoveryOperations } from '../../../src/features/discovery/tools.mjs';
import { CallCancelled } from '../../../src/kernel/session/pool-registry.mjs';
import { bind, harness } from '../../kernel/session/harness.mjs';

const BOX_EDITION = 3;
const AZURE_SQL_DATABASE = 5;

/**
 * A server whose engine edition and VIEW ANY DATABASE grant the scope statement reports, and whose
 * sys.databases shows each database the names listed for it.
 */
function server({ edition, viewAnyDatabase = 1, shows, connectError, onLoginFailure }) {
  const answer = (sql, { batch, connection }) => {
    if (batch) return undefined;
    if (/SERVERPROPERTY\('EngineEdition'\)/.test(sql)) return [{ engineEdition: edition, viewAnyDatabase }];
    if (/FROM sys\.databases/.test(sql)) return shows[connection.target.database].map((name) => ({ name }));
    throw new Error(`unexpected statement: ${sql}`);
  };
  const h = harness({ driver: { answer, connectError }, onLoginFailure });
  const databases = () => h.driver.log.filter((entry) => entry.event === 'open').map((entry) => entry.target.database);
  return { list: discoveryOperations(h.session(bind('alpha'))).listDatabases, databases, h };
}

describe('listDatabases', () => {
  it('on a box server with VIEW ANY DATABASE, lists what the default database shows as complete and never opens master', async () => {
    const { list, databases } = server({ edition: BOX_EDITION, shows: { app: ['app', 'master', 'reporting', 'tempdb'] } });
    assert.deepEqual(await list({ database: 'app' }), { names: ['app', 'master', 'reporting', 'tempdb'], complete: true });
    assert.deepEqual(databases(), ['app']);
  });

  it('on a box server without VIEW ANY DATABASE, says the list may be missing databases', async () => {
    const { list } = server({ edition: BOX_EDITION, viewAnyDatabase: 0, shows: { app: ['app', 'master', 'tempdb'] } });
    const result = await list({ database: 'app' });
    assert.deepEqual([result.names, result.complete], [['app', 'master', 'tempdb'], false]);
    assert.match(result.reason, /VIEW ANY DATABASE/);
  });

  it('marks a list the row cap stopped as incomplete', async () => {
    const answer = (sql, { batch }) => {
      if (batch) return undefined;
      if (/SERVERPROPERTY/.test(sql)) return [{ engineEdition: BOX_EDITION, viewAnyDatabase: 1 }];
      return ['a', 'b', 'c'].map((name) => ({ name }));
    };
    const h = harness({ driver: { answer } });
    const result = await discoveryOperations(h.session(bind('alpha', { limits: { rowCap: 2 } }))).listDatabases({ database: 'app' });
    assert.deepEqual([result.names, result.complete], [['a', 'b'], false]);
    assert.match(result.reason, /limits\.rowCap/);
  });

  it('on Azure SQL Database, reads sys.databases on master, since a user database shows only itself and master', async () => {
    const { list, databases } = server({
      edition: AZURE_SQL_DATABASE,
      shows: { app: ['app', 'master'], master: ['app', 'master', 'reporting', 'shop_east'] },
    });
    assert.deepEqual(await list({ database: 'app' }), { names: ['app', 'master', 'reporting', 'shop_east'], complete: true });
    assert.deepEqual(databases(), ['app', 'master']);
  });

  it('on Azure SQL Database, when the login cannot sign in to master, returns what the default database showed as incomplete', { timeout: 5_000 }, async () => {
    const heard = [];
    const { list } = server({
      edition: AZURE_SQL_DATABASE,
      shows: { app: ['app', 'master'] },
      connectError: (attempt, target) => (target.database === 'master' ? { kind: 'login', number: 18456, message: 'Login failed.' } : undefined),
      onLoginFailure: (event) => heard.push(event) && false,
    });
    const result = await list({ database: 'app' });
    assert.deepEqual([result.names, result.complete], [['app', 'master'], false]);
    assert.match(result.reason, /cannot read master \(auth-failed\)/);
    assert.deepEqual(heard, [], 'a refused sign-in to master is expected, so it must not drop the environment\'s cached credential');
  });

  it('does not retry master when it refuses the database to the login, an error that is transient on a user database', { timeout: 5_000 }, async () => {
    const { list, databases } = server({
      edition: AZURE_SQL_DATABASE,
      shows: { app: ['app', 'master'] },
      connectError: (attempt, target) => (target.database === 'master' ? { kind: 'login', number: 4060, message: 'Cannot open database "master".' } : undefined),
    });
    const result = await list({ database: 'app' });
    assert.equal(result.complete, false);
    assert.deepEqual(databases(), ['app', 'master'], 'one sign-in attempt to master, no retry');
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
