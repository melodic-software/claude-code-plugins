// test-scope: plugins/sql-server/.claude-plugin/plugin.json
// test-scope: plugins/sql-server/skills/**
import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { createFakeAuditSink } from '../../../src/adapters/audit/fake.mjs';
import { GUARD_REFUSALS } from '../../../src/features/write/sql.mjs';
import { WRITE_TOOLS, writeOperations } from '../../../src/features/write/tools.mjs';
import { OutcomeError } from '../../../src/kernel/policy/outcomes.mjs';
import { DriverError } from '../../../src/kernel/session/driver-error.mjs';
import { call, stack } from '../../mcp/stack.mjs';

const WRITE = { sql: 'DELETE FROM shop_orders WHERE id = 1', expectedRows: 1, database: 'app' };

const isGuard = (sql) => sql.startsWith('IF @@TRANCOUNT > 0 ROLLBACK;');
const isWriteBatch = (sql) => /BEGIN TRANSACTION/.test(sql);
const isCommit = (sql) => /COMMIT TRANSACTION/.test(sql) && !isWriteBatch(sql);

/** Answers the guard batch, the write batch and, when sent on its own, the COMMIT round trip. */
function driver({ guard, write, matched = true, commit } = {}) {
  return {
    answer: (sql) => {
      if (isGuard(sql)) return guard;
      if (isWriteBatch(sql)) return write ?? [{ matched, affected: matched ? 1 : 2 }];
      if (isCommit(sql)) return commit ?? [{ committed: matched }];
      return undefined;
    },
  };
}

/** An AuditSink that keeps what it is given. */
function recordingAudit() {
  const records = [];
  return {
    records,
    pending: async (record) => {
      records.push({ type: 'pending', ...record });
      return { id: `pending-${records.length}` };
    },
    outcome: async (record) => {
      records.push({ type: 'outcome', ...record });
    },
    unresolved: async () => ({ records: [], corruptLines: 0 }),
  };
}

const outcomeOf = (result) => (result.isError ? result.structuredContent?.code : JSON.parse(result.content[0].text).outcome);

const serverError = (message, number) => new DriverError(message, { kind: 'server', number });

const ROWS = [
  { title: 'a failure in the guard batch, before the write batch is sent, is failed-before-send', options: driver({ guard: serverError('Invalid column name.', 207) }), outcome: 'failed-before-send' },
  { title: 'an expect mismatch in the guard batch is refused-identity', options: driver({ guard: serverError('not the expected server', 51001) }), environment: { expect: { serverName: 'ALPHA' } }, outcome: 'refused-identity' },
  { title: 'an error event after the write batch is sent is unknown', options: driver({ write: new DriverError('read ECONNRESET', { kind: 'closed', code: 'ESOCKET' }) }), outcome: 'unknown' },
  { title: 'an end event after the write batch is sent is unknown', options: driver({ write: new DriverError('Connection closed before request completed.', { kind: 'closed', code: 'ECLOSE' }) }), outcome: 'unknown' },
  { title: 'a connection lost in the COMMIT round trip is unknown', options: driver({ commit: new DriverError('read ECONNRESET', { kind: 'closed', code: 'ESOCKET' }) }), outcome: 'unknown', commitSent: true },
  { title: 'a server error in the COMMIT round trip is unknown', options: driver({ commit: serverError('The COMMIT TRANSACTION request has no corresponding BEGIN TRANSACTION.', 3902) }), outcome: 'unknown', commitSent: true },
  { title: 'an enabled INSTEAD OF trigger for the action is refused before the statement runs', options: driver({ write: serverError(GUARD_REFUSALS.insteadOf.text, GUARD_REFUSALS.insteadOf.number) }), outcome: 'refused' },
  { title: 'a linked server under a write without approval is refused before the statement runs', options: driver({ write: serverError(GUARD_REFUSALS.linkedServer.text, GUARD_REFUSALS.linkedServer.number) }), outcome: 'refused' },
  { title: "a trigger's error with a guard's number but not its text is unknown", options: driver({ write: serverError('raised by a trigger', GUARD_REFUSALS.insteadOf.number) }), outcome: 'unknown' },
  { title: 'a request timeout after the write batch is sent is unknown', options: driver({ write: 'hang' }), environment: { limits: { requestTimeoutMs: 150, lockTimeoutMs: 50 } }, outcome: 'unknown' },
  { title: 'a verdict cut by the row cap is unknown', options: driver({ write: [{ matched: true, affected: 1 }, { matched: true, affected: 1 }] }), environment: { limits: { rowCap: 1 } }, outcome: 'unknown' },
  { title: 'a server error in the write batch is unknown, since a trigger can commit before it', options: driver({ write: serverError('The DELETE statement conflicted with the REFERENCE constraint.', 547) }), outcome: 'unknown' },
  { title: 'a transaction a trigger ended (3609) is unknown', options: driver({ write: serverError('The transaction ended in the trigger. The batch has been aborted.', 3609) }), outcome: 'unknown' },
  { title: 'a session killed while its write batch runs is unknown', options: driver({ write: serverError('Cannot continue the execution because the session is in the kill state.', 596) }), outcome: 'unknown' },
  { title: 'a lock timeout in the write batch is unknown', options: driver({ write: serverError('Lock request time out period exceeded.', 1222) }), outcome: 'unknown' },
  { title: 'a count other than expectedRows is rolled-back-count-mismatch', options: driver({ matched: false }), outcome: 'rolled-back-count-mismatch', commitSent: true },
  { title: 'a verdict naming expectedRows is committed', options: driver(), outcome: 'committed', commitSent: true },
];

describe('S88 a write reports what it knows about its commit', () => {
  for (const { title, options, environment = {}, outcome, commitSent = false } of ROWS) {
    it(`S88 ${title}, in the result and the audit outcome record, ${commitSent ? 'with' : 'and no'} COMMIT round trip sent`, async () => {
      const audit = recordingAudit();
      const s = stack({ driver: options, environments: { alpha: environment }, audit });
      const { result } = await s.server.handle(call(1, 'write', WRITE));
      assert.equal(outcomeOf(result), outcome);
      assert.equal(audit.records.filter(({ type }) => type === 'outcome').at(-1)?.outcome, outcome);
      const commits = s.fake.log.filter((entry) => entry.event === 'request' && isCommit(entry.sql));
      assert.equal(commits.length, commitSent ? 1 : 0);
    });
  }

  it('S88 S90 (5) a write that fails busy before send is busy in the result and the audit outcome, and leaves no unresolved pending record', async () => {
    const audit = createFakeAuditSink();
    const session = { run: async () => { throw new OutcomeError('every connection was in use for the whole time budget', { code: 'busy', phase: 'queue', sent: false }); } };
    const write = WRITE_TOOLS.find(({ definition }) => definition.name === 'write');
    const binding = { environment: 'alpha', local: false };
    await assert.rejects(write.handler({ writeExecutor: writeOperations(session), binding, database: 'app', args: WRITE, audit }), { code: 'busy' });
    assert.deepEqual(audit.events.map(({ type, outcome }) => [type, outcome]), [['pending', undefined], ['outcome', 'busy']]);
    assert.deepEqual((await audit.unresolved()).records, []);
  });
});
