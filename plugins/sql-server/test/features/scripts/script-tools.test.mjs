// test-scope: plugins/sql-server/src/features/scripts/tools.mjs plugins/sql-server/src/kernel/policy/engine.mjs
// test-scope: plugins/sql-server/.claude-plugin/plugin.json
import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { createFakeAuditSink } from '../../../src/adapters/audit/fake.mjs';
import { createFakeClock } from '../../../src/adapters/clock/fake.mjs';
import { SCRIPT_TOKEN_LIFETIME_MS } from '../../../src/kernel/config/defaults.mjs';
import { REQUIRES_USER_INTERACTION } from '../../../src/kernel/policy/tool-registry.mjs';
import { createServer, registryFor } from '../../../src/main.mjs';
import { SCRIPTS_ON, call, scriptStack } from '../../mcp/stack.mjs';

const SCRIPT = 'UPDATE dbo.t SET a = 1;\nGO\nUPDATE dbo.t SET a = 2;\n';
const at = (s) => ({ scriptText: SCRIPT, database: 'app', ...s });

async function result(s, name, args) {
  const response = await s.server.handle(call(1, name, args));
  const { result: out } = response;
  return { out, data: out.isError ? out.structuredContent : JSON.parse(out.content[0].text) };
}

describe('script_dry_run and script_commit', () => {
  it('a dry run sends each batch once, rolls back, and returns a token with counts and shapes only', async () => {
    const s = scriptStack();
    const { out, data } = await result(s, 'script_dry_run', at());
    assert.notEqual(out.isError, true);
    assert.equal(data.outcome, 'rolled-back');
    assert.equal(typeof data.token, 'string');
    assert.deepEqual(data.batches, [{ records: { 5: 3 }, resultSets: [] }, { records: { 5: 3 }, resultSets: [] }]);
    assert.deepEqual([data.environment, data.database], ['alpha', 'app']);
    assert.deepEqual(Object.keys(data.limits).sort(), ['batchTimeoutMs', 'lockTimeoutMs', 'totalMs']);
    assert.equal(s.script.batches.length, 2);
  });

  it('a commit with the dry run token commits, and the token is good once', async () => {
    const s = scriptStack();
    const dry = await result(s, 'script_dry_run', at());
    const commit = await result(s, 'script_commit', at({ token: dry.data.token }));
    assert.equal(commit.data.outcome, 'committed');
    const again = await result(s, 'script_commit', at({ token: dry.data.token }));
    assert.equal(again.data.code, 'script-token-reused');
    assert.equal(s.script.batches.length, 4, 'the refused second commit sent nothing');
  });

  it('a data change between dry run and commit rolls back with rolled-back-signature-mismatch', async () => {
    let extra = 0;
    const s = scriptStack({
      onBatch: (text, server) => {
        server.records += 3 + extra;
      },
    });
    const dry = await result(s, 'script_dry_run', at());
    extra = 1;
    const commit = await result(s, 'script_commit', at({ token: dry.data.token }));
    assert.equal(commit.data.code, 'rolled-back-signature-mismatch');
    assert.match(commit.data.message, /"differences":\[\{"batch":1,"kind":"records","databaseId":5,"dry":3,"commit":4\}/);
  });

  it('refuses before connect, with its code, a token for other script bytes, an unknown token and an expired one', async () => {
    const clock = createFakeClock();
    const s = scriptStack({ clock });
    const dry = await result(s, 'script_dry_run', at());
    const connects = s.fake.connects();
    assert.equal((await result(s, 'script_commit', at({ scriptText: `${SCRIPT} `, token: dry.data.token }))).data.code, 'script-token-mismatch');
    assert.equal((await result(s, 'script_commit', at({ token: 'never-issued' }))).data.code, 'script-token-unknown');
    const fresh = await result(s, 'script_dry_run', at());
    clock.advance(SCRIPT_TOKEN_LIFETIME_MS);
    assert.equal((await result(s, 'script_commit', at({ token: fresh.data.token }))).data.code, 'script-token-expired');
    assert.equal(s.fake.connects(), connects + 1, 'only the second dry run connected');
  });

  it('a token commits one millisecond short of SCRIPT_TOKEN_LIFETIME_MS, the one script token lifetime', async () => {
    const clock = createFakeClock();
    const s = scriptStack({ clock });
    const dry = await result(s, 'script_dry_run', at());
    clock.advance(SCRIPT_TOKEN_LIFETIME_MS - 1);
    assert.equal((await result(s, 'script_commit', at({ token: dry.data.token }))).data.outcome, 'committed');
  });

  it('refuses a script a static rule catches with script-refused, naming the rule, and sends nothing', async () => {
    const s = scriptStack();
    const { data } = await result(s, 'script_dry_run', at({ scriptText: "ROLLBACK; SEND ON CONVERSATION @h (N'x')" }));
    assert.equal(data.code, 'script-refused');
    assert.match(data.message, /statement-after-transaction-end/);
    assert.equal(s.fake.connects(), 0);
  });

  it('refuses scripts on an environment without scripts.mode approve with scripts-not-opted-in', async () => {
    const s = scriptStack({ environments: { alpha: { local: true } } });
    assert.equal((await result(s, 'script_dry_run', at())).data.code, 'scripts-not-opted-in');
    assert.equal(s.fake.connects(), 0);
  });

  it('refuses scripts without --write, and while the config file is invalid', async () => {
    const off = scriptStack({ write: false });
    assert.equal((await result(off, 'script_dry_run', at())).data.code, 'write-not-opted-in');
    const s = scriptStack();
    const invalid = createServer({ state: { write: true, invalid: 'the config file does not parse', environments: s.served } });
    const { result: out } = await invalid.handle(call(1, 'script_dry_run', at()));
    assert.equal(out.structuredContent.code, 'config-invalid');
    assert.equal(s.fake.connects(), 0);
  });

  it('a batch error after a batch was sent is unknown, and no later batch is sent', async () => {
    const s = scriptStack({ onBatch: () => Object.assign(new Error('Invalid column name.'), { kind: 'server', number: 207 }) });
    const { data } = await result(s, 'script_dry_run', at());
    assert.equal(data.code, 'unknown');
    assert.equal(s.script.batches.length, 1);
  });

  it('records a pending line before the first batch and the outcome after, linking a commit to its dry run', async () => {
    const audit = createFakeAuditSink();
    const s = scriptStack({ audit, environments: { alpha: { ...SCRIPTS_ON, local: false } } });
    const dry = await result(s, 'script_dry_run', at());
    await result(s, 'script_commit', at({ token: dry.data.token }));
    assert.deepEqual(
      audit.events.map(({ type, tool, outcome }) => [type, tool ?? outcome]),
      [
        ['pending', 'script_dry_run'],
        ['outcome', 'rolled-back'],
        ['pending', 'script_commit'],
        ['outcome', 'committed'],
      ],
    );
    const [first, , second] = audit.events;
    assert.equal(first.statementKind, 'SCRIPT');
    assert.equal(second.dryRunId, first.id);
  });

  it('refuses a script on an environment that is not local when no audit sink is configured', async () => {
    const s = scriptStack({ audit: null, environments: { alpha: { ...SCRIPTS_ON, local: false } } });
    assert.equal((await result(s, 'script_dry_run', at())).data.code, 'audit-unavailable');
    assert.equal(s.fake.connects(), 0);
  });

  it('a reload that changes this environment voids the token; one that changes only another environment keeps it', async () => {
    const clock = createFakeClock();
    const before = scriptStack({ clock, environments: { alpha: SCRIPTS_ON, beta: SCRIPTS_ON } });
    const otherChanged = scriptStack({ clock, environments: { alpha: SCRIPTS_ON, beta: { ...SCRIPTS_ON, scripts: { mode: 'approve', maxBytes: 9999 } } } });
    const thisChanged = scriptStack({ clock, environments: { alpha: { ...SCRIPTS_ON, scripts: { mode: 'approve', maxBytes: 9999 } } } });
    const kept = await result(before, 'script_dry_run', at({ environment: 'alpha' }));
    assert.equal((await result(otherChanged, 'script_commit', at({ environment: 'alpha', token: kept.data.token }))).data.outcome, 'committed');
    const voided = await result(before, 'script_dry_run', at({ environment: 'alpha' }));
    const refused = await result(thisChanged, 'script_commit', at({ token: voided.data.token }));
    assert.equal(refused.data.code, 'script-token-mismatch');
    assert.equal(thisChanged.fake.connects(), 0);
  });

  it('a commit presenting script text a static rule refuses consumes the token', async () => {
    const s = scriptStack();
    const dry = await result(s, 'script_dry_run', at());
    const refused = await result(s, 'script_commit', at({ scriptText: "ROLLBACK; SEND ON CONVERSATION @h (N'x')", token: dry.data.token }));
    assert.equal(refused.data.code, 'script-token-mismatch');
    assert.equal((await result(s, 'script_commit', at({ token: dry.data.token }))).data.code, 'script-token-reused');
    assert.equal(s.script.batches.length, 2, 'only the dry run sent batches');
  });

  it('a commit refused for its client or for no audit sink leaves the token unspent', async () => {
    const clock = createFakeClock();
    const s = scriptStack({ clock });
    const listed = scriptStack({ clock, environments: { alpha: { ...SCRIPTS_ON, acceptedClients: ['listed-client'] } } });
    const unaudited = scriptStack({ clock, audit: null, environments: { alpha: { ...SCRIPTS_ON, local: false } } });
    const dry = await result(s, 'script_dry_run', at());
    assert.equal((await result(listed, 'script_commit', at({ token: dry.data.token }))).data.code, 'client-not-accepted');
    assert.equal((await result(unaudited, 'script_commit', at({ token: dry.data.token }))).data.code, 'audit-unavailable');
    assert.equal((await result(s, 'script_commit', at({ token: dry.data.token }))).data.outcome, 'committed');
  });

  it('a commit that fails after it started leaves the token consumed', async () => {
    let fail = false;
    const s = scriptStack({ onBatch: (text, server) => (fail ? Object.assign(new Error('Invalid column name.'), { kind: 'server', number: 207 }) : void (server.records += 3)) });
    const dry = await result(s, 'script_dry_run', at());
    fail = true;
    assert.equal((await result(s, 'script_commit', at({ token: dry.data.token }))).data.code, 'unknown');
    fail = false;
    assert.equal((await result(s, 'script_commit', at({ token: dry.data.token }))).data.code, 'script-token-reused');
  });

  it('S89 against amendment C: a script never retries a connect, even with retry.maxRetries 1', async () => {
    const s = scriptStack({
      driver: { connectError: { kind: 'unreachable', message: 'connect ECONNREFUSED' } },
      environments: { alpha: { ...SCRIPTS_ON, retry: { maxRetries: 1, baseDelayMs: 1 } } },
    });
    const { data } = await result(s, 'script_dry_run', at());
    assert.equal(data.code, 'unreachable');
    assert.equal(s.fake.attempts(), 1);
  });

  it('under a valid --no-approval both script tools drop the flag and apply_config keeps it; a remote script environment keeps it', () => {
    const flags = (local) => {
      const config = { environments: { alpha: { local, write: { auth: {} }, scripts: { mode: 'approve' } } } };
      const { tools } = registryFor({ environments: ['alpha'], write: true, approvalOptOut: true }, config);
      return Object.fromEntries(tools.filter((tool) => /^script_|^apply_config$/.test(tool.name)).map((tool) => [tool.name, tool._meta?.[REQUIRES_USER_INTERACTION] === true]));
    };
    assert.deepEqual(flags(true), { script_dry_run: false, script_commit: false, apply_config: true });
    assert.deepEqual(flags(false), { script_dry_run: true, script_commit: true, apply_config: true });
  });

  it('describe_environments reports the script mode and, when on, the cap and limits in force', async () => {
    const s = scriptStack({ environments: { alpha: SCRIPTS_ON, beta: {} } });
    const { data } = await result(s, 'describe_environments', {});
    const byName = Object.fromEntries(data.environments.map((entry) => [entry.environment, entry.scripts]));
    assert.equal(byName.alpha.mode, 'approve');
    assert.deepEqual(Object.keys(byName.alpha.limits).sort(), ['batchTimeoutMs', 'lockTimeoutMs', 'totalMs']);
    assert.deepEqual(byName.beta, { mode: 'off' });
  });
});
