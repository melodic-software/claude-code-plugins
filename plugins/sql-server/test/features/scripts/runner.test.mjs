import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import {
  LINKED_SERVER_REFUSAL,
  RUNNER_LEVELS,
  SERVER_TRIGGER_REFUSAL,
  VIEW_DEFINITION_REFUSAL,
  precheckBatch,
  scriptOperations,
} from '../../../src/features/scripts/runner.mjs';
import { DriverError } from '../../../src/kernel/session/driver-error.mjs';

const LIMITS = { batchTimeoutMs: 1000, totalMs: 5000, lockTimeoutMs: 300 };
const CLOCK = { monotonic: () => 0 };

/**
 * A session whose one lease answers each request from the script: the transaction count moves
 * with BEGIN, COMMIT and ROLLBACK, and every probe reads the log record count the batches built.
 * onBatch(text, state) answers a script batch: an Error to fail with, or nothing. definitions are
 * the triggers' definitions; modules maps an upper-cased called name to its [type, definition].
 */
function fakeSession({ onBatch = () => {}, definitions = [], serverTriggers = [], modules = {}, precheckError, leaseError, endsAt = 0, omitTrancountAfterBatch = false } = {}) {
  const state = { trancount: 0, lowest: Infinity, records: 10, requests: [], released: 0, aborted: 0, batchesSent: 0 };
  const lease = {
    async request(sql, { onColumns, onRow, params = {} } = {}) {
      state.requests.push(sql);
      if (sql.includes('sys.sql_modules')) {
        if (precheckError) throw precheckError;
        if (sql.includes('sys.server_triggers')) {
          onColumns?.(['kind', 'name', 'type', 'definition', 'type_desc', 'event_group_type']);
          for (const trigger of serverTriggers) {
            const { name = 'srv_tr', type = 'TR', definition = null, events = [] } = trigger;
            if (events.length === 0) {
              onRow?.(['S', name, type, definition, null, null]);
            } else {
              for (const event of events) {
                const { typeDesc = event, eventGroupType = null } = typeof event === 'string' ? { typeDesc: event } : event;
                onRow?.(['S', name, type, definition, typeDesc, eventGroupType]);
              }
            }
          }
        }
        onColumns?.(['kind', 'name', 'type', 'definition']);
        if (sql.includes('sys.triggers')) for (const definition of definitions) onRow?.(['T', 'tr', 'TR', definition]);
        for (const name of Object.values(params)) if (modules[name] !== undefined) onRow?.(['C', name.toLowerCase(), ...modules[name]]);
        return;
      }
      if (/^(BEGIN TRANSACTION; ?)+$/.test(sql)) {
        state.trancount += sql.match(/BEGIN/g).length;
        state.levels = state.trancount;
        return;
      }
      if (sql.startsWith('SET XACT_ABORT ON;')) {
        onColumns?.(['trancount']);
        if (!(omitTrancountAfterBatch && state.batchesSent > 0)) onRow?.([state.trancount]);
        onColumns?.(['database_id', 'records', 'bytes']);
        if (state.trancount > 0) onRow?.([5, state.records, state.records * 100]);
        return;
      }
      if (sql === 'IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;' || /^(COMMIT TRANSACTION; ?)+$/.test(sql)) {
        state.trancount = endsAt;
        return;
      }
      state.batchesSent += 1;
      const failure = onBatch(sql, state);
      state.lowest = Math.min(state.lowest, state.trancount);
      if (failure instanceof Error) throw failure;
    },
    abort: async () => {
      state.aborted += 1;
    },
    release: async () => {
      state.released += 1;
    },
  };
  const session = {
    lease: async () => {
      if (leaseError) throw leaseError;
      return lease;
    },
  };
  return { state, ops: scriptOperations(session) };
}

const run = (ops, batches, extra = {}) => ops.runScript({ database: 'app', batches: batches.map((text) => ({ text })), limits: LIMITS, clock: CLOCK, ...extra });
const writes = (text, state) => {
  state.records += 3;
};

describe('the script runner', () => {
  it('a dry run sends each batch as its own request between probes, then rolls back, and returns the signature', async () => {
    const { state, ops } = fakeSession({ onBatch: writes });
    const result = await run(ops, ['UPDATE dbo.t SET a = 1;', 'UPDATE dbo.t SET a = 2;']);
    assert.equal(result.outcome, 'rolled-back');
    assert.deepEqual(result.signature.batches.map((batch) => batch.records), [{ 5: 3 }, { 5: 3 }]);
    const kinds = state.requests.map((sql) => (sql.startsWith('SET XACT_ABORT ON;') ? 'probe' : sql.includes('sys.sql_modules') ? 'precheck' : sql));
    assert.deepEqual(kinds, [
      'precheck',
      'BEGIN TRANSACTION; BEGIN TRANSACTION;',
      'probe',
      'UPDATE dbo.t SET a = 1;',
      'probe',
      'UPDATE dbo.t SET a = 2;',
      'probe',
      'IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;',
      'probe',
    ]);
    assert.equal(state.trancount, 0);
    assert.equal(state.released, 1);
  });

  it('re-sends the guards with the script lock timeout in every probe', async () => {
    const { state, ops } = fakeSession();
    await run(ops, ['SELECT 1;']);
    const probes = state.requests.filter((text) => text.startsWith('SET XACT_ABORT ON;'));
    assert.equal(probes.length, 3, 'one probe before the batch, one after it, one after the rollback');
    for (const sql of probes) assert.match(sql, /SET IMPLICIT_TRANSACTIONS OFF; SET LOCK_TIMEOUT 300;/);
  });

  it('refuses a module whose definition it cannot read (encrypted, or hidden from the login) before BEGIN TRANSACTION', async () => {
    for (const definition of [null, '']) {
      const { state, ops } = fakeSession({ definitions: [definition] });
      await assert.rejects(run(ops, ['UPDATE dbo.t SET a = 1;']), (error) => error.code === 'refused' && /cannot read/.test(error.message));
      assert.equal(state.requests.length, 1, String(definition));
    }
  });

  it('refuses a login without VIEW DEFINITION through the pre-check guard', async () => {
    const guard = new DriverError(VIEW_DEFINITION_REFUSAL.text, { kind: 'server', number: VIEW_DEFINITION_REFUSAL.number });
    await assert.rejects(run(fakeSession({ precheckError: guard }).ops, ['SELECT 1;']), (error) => error.code === 'refused' && /VIEW DEFINITION/.test(error.message));
    assert.match(precheckBatch(0), /HAS_PERMS_BY_NAME\(DB_NAME\(\), 'DATABASE', 'VIEW DEFINITION'\) <> 1 THROW 51012/);
  });

  it('a commit whose signature equals the dry run sends COMMIT as its own round trip after the last probe', async () => {
    const dry = await run(fakeSession({ onBatch: writes }).ops, ['UPDATE dbo.t SET a = 1;']);
    const { state, ops } = fakeSession({ onBatch: writes });
    const result = await run(ops, ['UPDATE dbo.t SET a = 1;'], { dry: dry.signature });
    assert.equal(result.outcome, 'committed');
    assert.equal(state.requests.at(-2), 'COMMIT TRANSACTION; COMMIT TRANSACTION;');
    assert.ok(state.requests.at(-3).startsWith('SET XACT_ABORT ON;'));
  });

  it('a commit whose log records differ rolls back with rolled-back-signature-mismatch, both signatures in its message, and sends no COMMIT', async () => {
    const dry = await run(fakeSession({ onBatch: writes }).ops, ['UPDATE dbo.t SET a = 1;']);
    const { state, ops } = fakeSession({
      onBatch: (text, s) => {
        s.records += 4;
      },
    });
    await assert.rejects(run(ops, ['UPDATE dbo.t SET a = 1;'], { dry: dry.signature }), (error) => {
      assert.equal(error.code, 'rolled-back-signature-mismatch');
      assert.match(error.message, /"dry":\{"batches":\[\{"completed":true,"records":\{"5":3\}/);
      assert.match(error.message, /"commit":\{"batches":\[\{"completed":true,"records":\{"5":4\}/);
      return true;
    });
    assert.equal(state.requests.includes('COMMIT TRANSACTION; COMMIT TRANSACTION;'), false);
    assert.ok(state.requests.includes('IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;'));
  });

  it('a batch error after a batch was sent is unknown, sends no later batch, and discards the connection', async () => {
    const { state, ops } = fakeSession({ onBatch: (text) => (text.includes('fails') ? new DriverError('Invalid column name.', { kind: 'server', number: 207 }) : undefined) });
    await assert.rejects(run(ops, ['UPDATE dbo.t SET fails = 1;', 'UPDATE dbo.t SET a = 2;']), (error) => error.code === 'unknown' && error.sent === true);
    assert.equal(state.requests.includes('UPDATE dbo.t SET a = 2;'), false);
    assert.equal(state.aborted, 1);
  });

  it('a batch that drops @@TRANCOUNT below the runner levels is unknown, and no later batch is sent', async () => {
    const { state, ops } = fakeSession({
      onBatch: (text, s) => {
        if (text.includes('ROLLBACK')) s.trancount = 0;
      },
    });
    await assert.rejects(run(ops, ['ROLLBACK;', 'PRINT 1;']), (error) => error.code === 'unknown' && /below the runner/.test(error.message));
    assert.equal(state.requests.includes('PRINT 1;'), false);
  });

  it('a script that leaves a transaction open above the runner levels is unknown and is never rolled back as a clean run', async () => {
    const { state, ops } = fakeSession({
      onBatch: (text, s) => {
        s.trancount += 1;
      },
    });
    await assert.rejects(run(ops, ['BEGIN TRAN; UPDATE dbo.t SET a = 1;']), (error) => error.code === 'unknown' && /the script left @@TRANCOUNT at 3, not the runner's 2 levels/.test(error.message));
    assert.equal(state.aborted, 1);
  });

  it('a probe after a batch that returns no @@TRANCOUNT row stops the run at that batch', async () => {
    const { state, ops } = fakeSession({ omitTrancountAfterBatch: true });
    await assert.rejects(run(ops, ['PRINT 1;', 'PRINT 2;']), (error) => error.code === 'unknown' && /batch 1 left @@TRANCOUNT at undefined/.test(error.message));
    assert.equal(state.requests.includes('PRINT 2;'), false);
  });

  it('a ROLLBACK or COMMIT that leaves a transaction open is unknown', async () => {
    await assert.rejects(run(fakeSession({ endsAt: 1 }).ops, ['PRINT 1;']), (error) => error.code === 'unknown' && /ROLLBACK left @@TRANCOUNT at 1/.test(error.message));
    const dry = await run(fakeSession().ops, ['PRINT 1;']);
    await assert.rejects(run(fakeSession({ endsAt: 1 }).ops, ['PRINT 1;'], { dry: dry.signature }), (error) => error.code === 'unknown' && /COMMIT left @@TRANCOUNT at 1/.test(error.message));
  });

  it('a batch past its time limit is unknown and carries timedOut', async () => {
    const { ops } = fakeSession({ onBatch: () => Object.assign(new DriverError('Canceled.', { kind: 'cancel', code: 'ECANCEL' }), { timedOut: true }) });
    await assert.rejects(run(ops, ['WAITFOR DELAY \'00:01\';']), (error) => error.code === 'unknown' && error.timedOut === true);
  });

  it('a run past totalMs before a batch sends no further batch and is unknown', async () => {
    let now = 0;
    const clock = { monotonic: () => now };
    const { state, ops } = fakeSession({
      onBatch: () => {
        now += LIMITS.totalMs;
      },
    });
    await assert.rejects(run(ops, ['SELECT 1;', 'SELECT 2;'], { clock }), (error) => error.code === 'unknown' && /totalMs/.test(error.message));
    assert.equal(state.requests.includes('SELECT 2;'), false);
  });

  it('a module the script reaches with its own transaction control refuses the run before BEGIN TRANSACTION', async () => {
    const { state, ops } = fakeSession({ definitions: ['CREATE TRIGGER dbo.tr ON dbo.t AFTER UPDATE AS ROLLBACK;'] });
    await assert.rejects(run(ops, ['UPDATE dbo.t SET a = 1;']), (error) => error.code === 'refused' && /ROLLBACK/.test(error.message));
    assert.equal(state.requests.length, 1);
  });

  it('the linked-server guard refusal is refused, and any other failure before a script batch is failed-before-send', async () => {
    const guard = new DriverError(LINKED_SERVER_REFUSAL.text, { kind: 'server', number: LINKED_SERVER_REFUSAL.number });
    await assert.rejects(run(fakeSession({ precheckError: guard }).ops, ['SELECT 1;'], { unapproved: true }), (error) => error.code === 'refused');
    const other = new DriverError('VIEW SERVER STATE permission was denied.', { kind: 'server', number: 300 });
    await assert.rejects(run(fakeSession({ precheckError: other }).ops, ['SELECT 1;']), (error) => error.code === 'failed-before-send');
    await assert.rejects(run(fakeSession({ leaseError: new Error('connect ECONNREFUSED') }).ops, ['SELECT 1;']), (error) => error.code === 'failed-before-send');
  });

  it('carries the linked-server guard only for a run without approval', () => {
    assert.match(precheckBatch(0, { unapproved: true }), new RegExp(`THROW ${LINKED_SERVER_REFUSAL.number}`));
    assert.doesNotMatch(precheckBatch(0), /sys\.servers/);
    assert.match(precheckBatch(2), /UPPER\(o\.name\) IN \(@p0, @p1\)/);
  });

  it('reads every trigger, disabled ones and those with no SQL definition included', () => {
    assert.match(precheckBatch(0), /FROM sys\.triggers AS t LEFT JOIN sys\.sql_modules/);
    assert.doesNotMatch(precheckBatch(0), /is_disabled/);
  });

  it('reads every server-level trigger and its events on a server that has them, on the first request only', () => {
    assert.match(
      precheckBatch(0),
      /IF SERVERPROPERTY\('EngineEdition'\) <> 5 EXEC sys\.sp_executesql N'SELECT N''S'', t\.name, t\.type, m\.definition, e\.type_desc, e\.event_group_type FROM sys\.server_triggers AS t LEFT JOIN sys\.server_sql_modules AS m ON m\.object_id = t\.object_id LEFT JOIN sys\.server_trigger_events AS e ON e\.object_id = t\.object_id'/,
    );
    assert.match(precheckBatch(0), /IF SERVERPROPERTY\('EngineEdition'\) <> 5 AND HAS_PERMS_BY_NAME\(NULL, NULL, 'VIEW ANY DEFINITION'\) <> 1 THROW 51013/);
    assert.doesNotMatch(precheckBatch(1, { first: false }), /server_triggers|server_trigger_events|VIEW ANY DEFINITION/);
  });

  it('refuses a login that cannot read the server-level triggers through the pre-check guard', async () => {
    const guard = new DriverError(SERVER_TRIGGER_REFUSAL.text, { kind: 'server', number: SERVER_TRIGGER_REFUSAL.number });
    await assert.rejects(run(fakeSession({ precheckError: guard }).ops, ['SELECT 1;']), (error) => error.code === 'refused' && /VIEW ANY DEFINITION/.test(error.message));
  });
  it('opens one more transaction level per COMMIT word, so two COMMIT past two skipped BEGIN TRAN never reach zero', async () => {
    const text = "IF 1 = 0 BEGIN TRAN; IF 1 = 0 BEGIN TRAN; UPDATE dbo.t SET a = 1; COMMIT; COMMIT;";
    const { state, ops } = fakeSession({
      onBatch: (sql, s) => {
        s.trancount -= 2;
      },
    });
    await assert.rejects(run(ops, [text]), (error) => error.code === 'unknown' && /below the runner/.test(error.message));
    assert.equal(state.levels, RUNNER_LEVELS + 2);
    assert.equal(state.lowest, RUNNER_LEVELS);
    assert.equal(state.aborted, 1);
  });

  it('a script that commits what it began ends at the runner levels and commits them all', async () => {
    const text = 'BEGIN TRAN; UPDATE dbo.t SET a = 1; COMMIT;';
    const balanced = (sql, s) => {
      s.records += 3;
    };
    const dry = await run(fakeSession({ onBatch: balanced }).ops, [text]);
    const { state, ops } = fakeSession({ onBatch: balanced });
    assert.equal((await run(ops, [text], { dry: dry.signature })).outcome, 'committed');
    assert.equal(state.requests.at(-2), Array(RUNNER_LEVELS + 1).fill('COMMIT TRANSACTION;').join(' '));
  });

  it('follows procedure calls past the first level and refuses transaction control two levels down', async () => {
    const modules = { OUTER_P: ['P ', 'CREATE PROCEDURE dbo.outer_p AS EXEC dbo.inner_p;'], INNER_P: ['P ', 'CREATE PROCEDURE dbo.inner_p AS COMMIT; COMMIT;'] };
    const { state, ops } = fakeSession({ modules });
    await assert.rejects(run(ops, ['EXEC dbo.outer_p;']), (error) => error.code === 'refused' && /\(COMMIT\)/.test(error.message));
    assert.deepEqual(
      state.requests.map((sql) => sql.includes('sys.triggers')),
      [true, false],
      'one request with the triggers, then one for the names the first level calls',
    );
  });

  it('follows the procedures a trigger calls', async () => {
    const modules = { AUDIT_P: ['P ', 'CREATE PROCEDURE dbo.audit_p AS ROLLBACK;'] };
    const { ops } = fakeSession({ definitions: ['CREATE TRIGGER dbo.tr ON dbo.t AFTER UPDATE AS EXEC dbo.audit_p;'], modules });
    await assert.rejects(run(ops, ['UPDATE dbo.t SET a = 1;']), (error) => error.code === 'refused' && /\(ROLLBACK\)/.test(error.message));
  });

  it('refuses a called synonym, CLR or extended procedure, which has no SQL definition to read', async () => {
    for (const type of ['SN', 'PC', 'X ']) {
      const { state, ops } = fakeSession({ modules: { ALIAS: [type, null] } });
      await assert.rejects(run(ops, ['EXEC dbo.alias;']), (error) => error.code === 'refused' && /synonym/.test(error.message), type);
      assert.equal(state.requests.length, 1, type);
    }
  });

  it('refuses a dynamic SQL call in a module the script reaches', async () => {
    const { ops } = fakeSession({ modules: { DYN: ['P ', 'CREATE PROCEDURE dbo.dyn @s nvarchar(100) AS EXEC (@s);'] } });
    await assert.rejects(run(ops, ['EXEC dbo.dyn;']), (error) => error.code === 'refused' && /dynamic SQL/.test(error.message));
  });

  it('refuses a call to a name the database does not hold, unless the script creates that procedure', async () => {
    const { state, ops } = fakeSession();
    await assert.rejects(run(ops, ['EXEC dbo.nowhere;']), (error) => error.code === 'refused' && /procedure NOWHERE is not a module in this database/.test(error.message));
    assert.equal(state.requests.length, 1);
    const created = fakeSession();
    assert.equal((await run(created.ops, ['CREATE PROCEDURE dbo.made AS SELECT 1;', 'EXEC dbo.made;'])).outcome, 'rolled-back');
  });

  it('includes object kind and name in module check refusal messages', async () => {
    await assert.rejects(
      run(fakeSession({ definitions: ['CREATE TRIGGER dbo.tr ON dbo.t AFTER UPDATE AS ROLLBACK;'] }).ops, ['UPDATE dbo.t SET a = 1;']),
      (error) => error.code === 'refused' && /trigger tr holds its own transaction control \(ROLLBACK\)/.test(error.message),
    );
    await assert.rejects(
      run(fakeSession({ modules: { AUDIT_P: ['P ', 'CREATE PROCEDURE dbo.audit_p AS COMMIT;'] } }).ops, ['EXEC dbo.audit_p;']),
      (error) => error.code === 'refused' && /procedure audit_p holds its own transaction control \(COMMIT\)/.test(error.message),
    );
    await assert.rejects(
      run(fakeSession({ modules: { ALIAS: ['SN', null] } }).ops, ['EXEC dbo.alias;']),
      (error) => error.code === 'refused' && /procedure alias is a synonym/.test(error.message),
    );
  });

  describe('unreadable server triggers', () => {
    const RDS_SERVER_TRIGGERS = [
      { name: 'rds_alter_database_trigger', events: ['ALTER_DATABASE'] },
      {
        name: 'rds_audit_trigger',
        events: [
          'ALTER_SERVER_AUDIT',
          'ALTER_SERVER_AUDIT_SPECIFICATION',
          'CREATE_SERVER_AUDIT',
          'CREATE_SERVER_AUDIT_SPECIFICATION',
          'DROP_SERVER_AUDIT',
          'DROP_SERVER_AUDIT_SPECIFICATION',
        ],
      },
      { name: 'rds_create_database_trigger', events: ['CREATE_DATABASE'] },
      {
        name: 'rds_create_login_trigger',
        events: [
          'ADD_SERVER_ROLE_MEMBER',
          'ALTER_LOGIN',
          'ALTER_SERVER_ROLE',
          'CREATE_LOGIN',
          'CREATE_SERVER_ROLE',
          'DENY_SERVER',
          'DROP_LOGIN',
          'DROP_SERVER_ROLE',
          'DROP_SERVER_ROLE_MEMBER',
          'GRANT_SERVER',
          'REVOKE_SERVER',
        ],
      },
      { name: 'rds_credential_trigger', events: ['CREATE_CREDENTIAL'] },
      {
        name: 'rds_das_trigger',
        events: [
          'ALTER_DATABASE_AUDIT_SPECIFICATION',
          'ALTER_SERVER_AUDIT',
          'ALTER_SERVER_AUDIT_SPECIFICATION',
          'CREATE_DATABASE_AUDIT_SPECIFICATION',
          'CREATE_SERVER_AUDIT',
          'CREATE_SERVER_AUDIT_SPECIFICATION',
          'DROP_DATABASE_AUDIT_SPECIFICATION',
          'DROP_SERVER_AUDIT',
          'DROP_SERVER_AUDIT_SPECIFICATION',
        ],
      },
      { name: 'rds_deny_backups_trigger', events: ['ADD_ROLE_MEMBER', 'GRANT_DATABASE', 'REVOKE_DATABASE'] },
      { name: 'rds_drop_database_trigger', events: ['DROP_DATABASE'] },
      { name: 'rds_drop_login_trigger', events: ['DROP_LOGIN'] },
      { name: 'rds_extended_events_trigger', events: ['ALTER_EVENT_SESSION', 'CREATE_EVENT_SESSION', 'DROP_EVENT_SESSION'] },
    ];

    it('allows routine DDL and DML across all 10 AWS RDS encrypted server trigger event shapes', async () => {
      const scripts = [
        ['CREATE OR ALTER PROCEDURE dbo.usp_sync AS BEGIN SET NOCOUNT ON; UPDATE dbo.t SET a = 1; END;'],
        ['CREATE OR ALTER FUNCTION dbo.fn_val () RETURNS int AS BEGIN RETURN 1; END;'],
        ['CREATE TABLE dbo.t (id int NOT NULL, [grant] bit, [login] nvarchar(50));'],
        ['CREATE INDEX ix_t ON dbo.t (id);'],
        ['INSERT INTO dbo.t (id) VALUES (1); UPDATE dbo.t SET id = 2; DELETE FROM dbo.t WHERE id = 2;'],
        ['SELECT 1;'],
      ];
      for (const batches of scripts) {
        const { state, ops } = fakeSession({ serverTriggers: RDS_SERVER_TRIGGERS });
        const result = await run(ops, batches);
        assert.equal(result.outcome, 'rolled-back', batches.join('\n'));
        assert.equal(state.batchesSent, batches.length);
      }
    });

    it('refuses direct script batches that could fire an unreadable server trigger', async () => {
      const cases = [
        ['GRANT SELECT ON dbo.t TO app_user;', ['GRANT_DATABASE'], 'rds_deny_backups_trigger', /GRANT_DATABASE/],
        ['DENY SELECT ON dbo.t TO app_user;', ['GRANT_DATABASE'], 'rds_deny_backups_trigger', /GRANT_DATABASE/],
        ['REVOKE SELECT ON dbo.t FROM app_user;', ['REVOKE_DATABASE'], 'rds_deny_backups_trigger', /REVOKE_DATABASE/],
        ['ALTER ROLE db_owner ADD MEMBER app_user;', ['ADD_ROLE_MEMBER'], 'rds_deny_backups_trigger', /ADD_ROLE_MEMBER/],
        [
          'CREATE DATABASE AUDIT SPECIFICATION s FOR SERVER AUDIT a;',
          ['CREATE_DATABASE_AUDIT_SPECIFICATION', 'ALTER_DATABASE_AUDIT_SPECIFICATION', 'DROP_DATABASE_AUDIT_SPECIFICATION'],
          'rds_das_trigger',
          /CREATE_DATABASE_AUDIT_SPECIFICATION/,
        ],
        [
          'ALTER DATABASE AUDIT SPECIFICATION s WITH (STATE = ON);',
          ['ALTER_DATABASE_AUDIT_SPECIFICATION'],
          'rds_das_trigger',
          /ALTER_DATABASE_AUDIT_SPECIFICATION/,
        ],
        ['DROP DATABASE AUDIT SPECIFICATION s;', ['DROP_DATABASE_AUDIT_SPECIFICATION'], 'rds_das_trigger', /DROP_DATABASE_AUDIT_SPECIFICATION/],
        ["CREATE LOGIN l WITH PASSWORD = N'p';", ['CREATE_LOGIN'], 'rds_create_login_trigger', /CREATE_LOGIN/],
        ['ALTER SERVER ROLE sr ADD MEMBER l;', ['ADD_SERVER_ROLE_MEMBER'], 'rds_create_login_trigger', /ADD_SERVER_ROLE_MEMBER/],
        ["CREATE CREDENTIAL c WITH IDENTITY = N'i';", ['CREATE_CREDENTIAL'], 'rds_credential_trigger', /CREATE_CREDENTIAL/],
        ["CREATE SERVER AUDIT a TO FILE (FILEPATH = N'/tmp');", ['CREATE_SERVER_AUDIT'], 'rds_audit_trigger', /CREATE_SERVER_AUDIT/],
        ['CREATE EVENT SESSION e ON SERVER;', ['CREATE_EVENT_SESSION'], 'rds_extended_events_trigger', /CREATE_EVENT_SESSION/],
      ];
      for (const [sql, events, name, eventPattern] of cases) {
        const { state, ops } = fakeSession({ serverTriggers: [{ name, events }] });
        await assert.rejects(
          run(ops, [sql]),
          (error) =>
            error.code === 'refused' &&
            error.message.includes(`server trigger ${name}`) &&
            /cannot read/.test(error.message) &&
            eventPattern.test(error.message),
          sql,
        );
        assert.equal(state.requests.length, 1, sql);
      }
    });

    it('refuses when a called stored procedure at any depth or a readable database trigger could fire an unreadable server trigger', async () => {
      const rdsSubset = [
        { name: 'rds_deny_backups_trigger', events: ['ADD_ROLE_MEMBER', 'GRANT_DATABASE', 'REVOKE_DATABASE'] },
        {
          name: 'rds_das_trigger',
          events: ['CREATE_DATABASE_AUDIT_SPECIFICATION', 'ALTER_DATABASE_AUDIT_SPECIFICATION', 'DROP_DATABASE_AUDIT_SPECIFICATION'],
        },
      ];
      const procCases = [
        [
          'two-hop procedure with GRANT',
          {
            OUTER_P: ['P ', 'CREATE PROCEDURE dbo.outer_p AS EXEC dbo.inner_p;'],
            INNER_P: ['P ', 'CREATE PROCEDURE dbo.inner_p AS GRANT SELECT ON dbo.t TO app_user;'],
          },
          'rds_deny_backups_trigger',
          /GRANT_DATABASE/,
        ],
        [
          'procedure with ALTER ROLE ADD MEMBER',
          { OUTER_P: ['P ', 'CREATE PROCEDURE dbo.outer_p AS ALTER ROLE db_owner ADD MEMBER app_user;'] },
          'rds_deny_backups_trigger',
          /ADD_ROLE_MEMBER/,
        ],
        [
          'procedure with sp_addrolemember',
          { OUTER_P: ['P ', "CREATE PROCEDURE dbo.outer_p AS EXEC sys.sp_addrolemember N'db_owner', N'app_user';"] },
          'rds_deny_backups_trigger',
          /ADD_ROLE_MEMBER/,
        ],
        [
          'procedure with CREATE DATABASE AUDIT SPECIFICATION',
          { OUTER_P: ['P ', 'CREATE PROCEDURE dbo.outer_p AS CREATE DATABASE AUDIT SPECIFICATION s FOR SERVER AUDIT a;'] },
          'rds_das_trigger',
          /CREATE_DATABASE_AUDIT_SPECIFICATION/,
        ],
      ];
      for (const [label, modules, name, eventPattern] of procCases) {
        const { state, ops } = fakeSession({ serverTriggers: rdsSubset, modules });
        await assert.rejects(
          run(ops, ['EXEC dbo.outer_p;']),
          (error) => error.code === 'refused' && error.message.includes(`server trigger ${name}`) && eventPattern.test(error.message),
          label,
        );
        assert.equal(state.batchesSent, 0, label);
      }

      const trigSession = fakeSession({
        serverTriggers: rdsSubset,
        definitions: ['CREATE TRIGGER dbo.tr_audit ON dbo.t AFTER UPDATE AS DENY BACKUP DATABASE TO app_user;'],
      });
      await assert.rejects(
        run(trigSession.ops, ['UPDATE dbo.t SET a = 1;']),
        (error) => error.code === 'refused' && /server trigger rds_deny_backups_trigger/.test(error.message) && /GRANT_DATABASE/.test(error.message),
      );
      assert.equal(trigSession.state.batchesSent, 0);
    });

    it('fails closed on unreadable server triggers with zero event rows, event groups, broad groups or unknown events', async () => {
      const badTriggers = [
        { name: 'no_events_tr', events: [] },
        { name: 'null_event_tr', events: [{ typeDesc: null, eventGroupType: null }] },
        { name: 'group_id_tr', events: [{ typeDesc: 'CREATE_TABLE', eventGroupType: 10018 }] },
        { name: 'broad_db_tr', events: ['DDL_DATABASE_LEVEL_EVENTS'] },
        { name: 'broad_all_tr', events: ['DDL_EVENTS'] },
        { name: 'logon_tr', events: ['LOGON'] },
        { name: 'unknown_tr', events: ['CREATE_TABLE'] },
      ];
      for (const trigger of badTriggers) {
        const { state, ops } = fakeSession({ serverTriggers: [trigger] });
        await assert.rejects(
          run(ops, ['SELECT 1;']),
          (error) => error.code === 'refused' && error.message.includes(`server trigger ${trigger.name}`) && /cannot read/.test(error.message),
          trigger.name,
        );
        assert.equal(state.requests.length, 1, trigger.name);
      }
    });

    it('refuses a readable server trigger holding COMMIT and allows a clean readable server trigger with multiple events', async () => {
      const bad = fakeSession({
        serverTriggers: [{ name: 'srv_commit', definition: 'CREATE TRIGGER srv_commit ON ALL SERVER FOR CREATE_LOGIN AS COMMIT;', events: ['CREATE_LOGIN'] }],
      });
      await assert.rejects(
        run(bad.ops, ['SELECT 1;']),
        (error) => error.code === 'refused' && /server trigger srv_commit holds its own transaction control \(COMMIT\)/.test(error.message),
      );

      const good = fakeSession({
        serverTriggers: [
          {
            name: 'srv_ok',
            definition: 'CREATE TRIGGER srv_ok ON ALL SERVER FOR CREATE_TABLE, ALTER_TABLE AS SELECT 1;',
            events: ['CREATE_TABLE', 'ALTER_TABLE'],
          },
        ],
      });
      assert.equal((await run(good.ops, ['SELECT 1;'])).outcome, 'rolled-back');
    });
  });
});
