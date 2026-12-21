import { existsSync, readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { AUDIT_HOME, BEFORE_IMAGES_DIR } from '../src/adapters/audit/jsonl.mjs';
import { WRITE_NOT_OPTED_IN } from '../src/kernel/policy/refusals.mjs';
import { REQUIRES_USER_INTERACTION } from '../src/kernel/policy/tool-registry.mjs';
import { auditLines, batch, changed, fingerprint, itemRows, poll, rowObjects } from './read-path-support.mjs';
import { WRITE_BOUND_DATABASE, WRITE_BOUND_STATE } from './target.mjs';

const WRITER = 'mcp_writer';

/**
 * The write tier (S4, S98, and on the local container S88/S99): the approval flag on tools/list,
 * the opt-in refusal without --write, a committed and a rolled-back write, their audit lines, and
 * the write bounds on triggers, cascades, MERGE, an INSTEAD OF trigger, a killed session and a
 * --no-approval registration.
 *
 * @param {object} ctx The run's shared state: the admin connection, the client helpers, the registrations and the result tables.
 */
export async function writeCases(ctx) {
  const { admin, tedious, target, local, call, startClient, stopClient, client, rowsOf, checkNoOpenTransaction, failures, passes, firstList, baseline, afterScope, auditDir, reader } = ctx;
  const flag = (tool) => tool._meta?.[REQUIRES_USER_INTERACTION];
  const FLAGGED = ['write', 'script_dry_run', 'script_commit', 'apply_config'];
  for (const tool of firstList.result.tools) {
    if (FLAGGED.includes(tool.name) && !Object.is(flag(tool), true)) failures.S4.push(`${tool.name} does not carry _meta["${REQUIRES_USER_INTERACTION}"]: true`);
    if (!FLAGGED.includes(tool.name) && flag(tool) !== undefined) failures.S4.push(`${tool.name} carries _meta["${REQUIRES_USER_INTERACTION}"]`);
  }
  for (const name of FLAGGED) {
    if (!firstList.result.tools.some((tool) => tool.name === name)) failures.S4.push(`tools/list does not list ${name}`);
  }
  const updateOne = { sql: "UPDATE dbo.items SET name = N'uno' WHERE id = 1", expectedRows: 1 };
  const refused = await call('write', updateOne);
  if (!refused.isError || refused.text.split('\n')[0] !== WRITE_NOT_OPTED_IN) failures.S4.push(`write without --write was not refused for the opt-in: ${refused.text}`);
  for (const change of changed(afterScope, await fingerprint(admin, tedious, target))) failures.S4.push(`the write refused without --write changed the database: ${change}`);
  await stopClient();

  await startClient(ctx.writeRegistration, 'with --write');
  const relisted = await client().request('tools/list');
  if (JSON.stringify(relisted.result) !== baseline) failures.S7.push('tools/list with --write differs from tools/list without it');
  const reads = await call('query', { sql: 'SELECT SUSER_SNAME() AS login' });
  if (reads.isError || rowsOf(reads)[0]?.login !== reader) failures.S4.push(`query with --write did not run as ${reader}: ${reads.text}`);

  const committed = await call('write', updateOne);
  if (committed.isError || !Object.is(committed.data?.committed, true) || committed.data?.rowCount !== 1) {
    failures.S4.push(`the write affecting the expected 1 row did not commit it: ${committed.text}`);
  }
  const expectedItems = JSON.stringify([[1, 'uno'], [2, 'two'], [3, 'three']]);
  const afterCommit = await itemRows(admin, tedious);
  if (afterCommit !== expectedItems) failures.S4.push(`after the committed write dbo.items held ${afterCommit}, not ${expectedItems}`);
  await checkNoOpenTransaction(failures.S4, 'the committed write');
  const committedState = await fingerprint(admin, tedious, target);

  const mismatch = await call('write', { sql: "UPDATE dbo.items SET name = N'all'", expectedRows: 1 });
  if (!mismatch.isError || mismatch.data?.code !== 'rolled-back-count-mismatch' || !mismatch.text.includes('rolled back: the statement affected 2 rows, not the expected 1')) {
    failures.S4.push(`the write whose predicate matches 3 rows against expectedRows 1 did not stop at the bound of 2 and roll back: ${mismatch.text}`);
  }
  const afterMismatch = await itemRows(admin, tedious);
  if (afterMismatch !== expectedItems) failures.S4.push(`after the rolled-back write dbo.items held ${afterMismatch}, not ${expectedItems}`);
  for (const change of changed(committedState, await fingerprint(admin, tedious, target))) failures.S4.push(`the rolled-back write changed the database: ${change}`);
  await checkNoOpenTransaction(failures.S4, 'the rolled-back write');
  passes.S4 = `write, the script tools and apply_config carry _meta["${REQUIRES_USER_INTERACTION}"]: true and the other tools do not; without --write write refused the call ` +
    `and the database stayed unchanged; with --write, query still ran as ${reader}, a write affecting the expected 1 row committed, ` +
    'a write whose predicate matches 3 rows against expectedRows 1 affected the bound of 2, rolled back with rolled-back-count-mismatch and left the table unchanged, ' +
    'and no plugin session held a transaction after either';
  await stopClient();

  const audited = auditLines(auditDir);
  const pendingLines = audited.lines.filter((line) => line.type === 'pending');
  const outcomeLines = audited.lines.filter((line) => line.type === 'outcome');
  if (audited.corrupt > 0) failures.S98.push(`${audited.corrupt} audit line(s) did not parse`);
  if (pendingLines.length !== 2) failures.S98.push(`the audit directory held ${pendingLines.length} pending lines for the 2 writes sent`);
  const outcomeOf = (pending) => outcomeLines.find((line) => line.pendingId === pending.id);
  if (JSON.stringify(pendingLines.map((p) => outcomeOf(p)?.outcome)) !== JSON.stringify(['committed', 'rolled-back-count-mismatch'])) {
    failures.S98.push(`the pending lines closed as ${JSON.stringify(pendingLines.map((p) => outcomeOf(p)?.outcome))}`);
  }
  const committedOutcome = outcomeOf(pendingLines[0]);
  const mismatchOutcome = outcomeOf(pendingLines[1]);
  if (typeof committedOutcome?.beforeImage !== 'string' || committedOutcome?.beforeImageRows !== 1) {
    failures.S98.push(`committed write outcome lacked beforeImage link: ${JSON.stringify(committedOutcome)}`);
  } else {
    const imgPath = join(auditDir, AUDIT_HOME, committedOutcome.beforeImage);
    if (!existsSync(imgPath)) {
      failures.S98.push(`before-image file missing at ${imgPath}`);
    } else {
      const img = JSON.parse(readFileSync(imgPath, 'utf8'));
      if (img.pendingId !== pendingLines[0].id || JSON.stringify(img.rows) !== JSON.stringify([[1, 'one']])) {
        failures.S98.push(`committed write before-image held unexpected content: ${JSON.stringify(img)}`);
      }
    }
  }
  if (mismatchOutcome?.beforeImage !== undefined) {
    failures.S98.push(`rolled-back write unexpectedly recorded a beforeImage: ${JSON.stringify(mismatchOutcome)}`);
  }
  for (const pending of pendingLines) {
    if (!/^[0-9a-f]{64}$/.test(pending.statementDigest ?? '')) failures.S98.push(`pending ${pending.id} holds no statement digest`);
    if (Object.hasOwn(pending, 'statementText') || JSON.stringify(pending).includes('uno')) failures.S98.push(`pending ${pending.id} holds statement text`);
  }
  passes.S98 = `each of the 2 writes sent left one pending line, synced before the write, closed by its outcome (committed, rolled-back-count-mismatch), ` +
    `in ${audited.files} owner-only file(s); the committed write persisted its redacted before-image linked on the outcome line and the rolled-back write wrote none`;

  if (local) await writeBoundCases(ctx);
}

/** S88/S99: the write bounds on the local container's write-bound database. */
async function writeBoundCases({ admin, tedious, call, startClient, stopClient, client, checkNoOpenTransaction, failures, passes, auditDir, boundRegistration, unapprovedRegistration }) {
  const problems = failures['S88/S99'];
  const boundState = async () => Object.fromEntries(Object.entries(rowObjects(await batch(admin, tedious, WRITE_BOUND_STATE))[0]));
  await startClient(boundRegistration, `serving ${WRITE_BOUND_DATABASE} with --write`);
  const bounded = async (sql, expectedRows) => call('write', { sql, expectedRows });
  const expectOutcome = (what, outcome, code, rowCount) => {
    const actual = outcome.isError ? outcome.data?.code : outcome.data?.outcome;
    if (actual !== code || (rowCount !== undefined && outcome.data?.rowCount !== rowCount)) problems.push(`${what}: expected ${code}${rowCount === undefined ? '' : ` of ${rowCount} rows`}, got ${outcome.text}`);
  };
  const expectState = (what, state, fields) => {
    for (const [key, value] of Object.entries(fields)) if (state[key] !== value) problems.push(`${what}: ${key} is ${state[key]}, not ${value}`);
  };

  const itemsBefore = await itemRows(admin, tedious);
  const crossWrite = await bounded("UPDATE app.dbo.items SET name = N'cross' WHERE id = 1", 1);
  if (crossWrite.data?.code !== 'statement-refused' || !/cross-database-write/.test(crossWrite.text)) problems.push(`a three-part write into app was not refused before it ran: ${crossWrite.text}`);
  const itemsAfter = await itemRows(admin, tedious);
  if (itemsAfter !== itemsBefore) problems.push(`after the refused three-part write app.dbo.items held ${itemsAfter}, not ${itemsBefore}`);

  const start = await boundState();
  expectOutcome('an UPDATE on a table with an AFTER trigger, expectedRows 2', await bounded("UPDATE dbo.tracked SET name = N'x' WHERE id <= 2", 2), 'committed', 2);
  expectState('after the AFTER-trigger UPDATE', await boundState(), { trackedChanged: 2, changeRows: start.changeRows + 4 });
  const afterTrigger = await boundState();
  expectOutcome('the same UPDATE shape on 1 row against expectedRows 2', await bounded("UPDATE dbo.tracked SET name = N'x' WHERE id = 3", 2), 'rolled-back-count-mismatch');
  expectState('after the rolled-back AFTER-trigger UPDATE', await boundState(), { trackedChanged: 2, changeRows: afterTrigger.changeRows, trackedChecksum: afterTrigger.trackedChecksum });

  expectOutcome('a DELETE whose foreign key cascades, expectedRows 1', await bounded('DELETE FROM dbo.parent WHERE id = 1', 1), 'committed', 1);
  expectState('after the cascading DELETE', await boundState(), { parentRows: 2, childRows: 4 });
  expectOutcome('a cascading DELETE of 1 row against expectedRows 2', await bounded('DELETE FROM dbo.parent WHERE id = 2', 2), 'rolled-back-count-mismatch');
  expectState('after the rolled-back cascading DELETE', await boundState(), { parentRows: 2, childRows: 4 });

  const merge = "MERGE INTO dbo.merged AS t USING (VALUES (1, N'x'), (9, N'n9')) AS s (id, name) ON t.id = s.id WHEN MATCHED THEN UPDATE SET name = s.name WHEN NOT MATCHED THEN INSERT (id, name) VALUES (s.id, s.name);";
  const beforeMerge = await boundState();
  expectOutcome('a MERGE that updates 1 row and inserts 1 against expectedRows 1', await bounded(merge, 1), 'rolled-back-count-mismatch');
  expectState('after the rolled-back MERGE', await boundState(), { mergedRows: beforeMerge.mergedRows, mergedChecksum: beforeMerge.mergedChecksum });
  expectOutcome('the same MERGE against expectedRows 2, its actions counted together', await bounded(merge, 2), 'committed', 2);
  expectState('after the MERGE', await boundState(), { mergedRows: 3 });

  expectOutcome('an INSERT ... VALUES, the bound placed after INSERT, expectedRows 1', await bounded('INSERT INTO dbo.guarded (id) VALUES (5)', 1), 'committed', 1);

  const staleBeforeImage = join(auditDir, AUDIT_HOME, BEFORE_IMAGES_DIR, 'before-2020-01-01-expired-test.json');
  writeFileSync(staleBeforeImage, '{"schemaVersion":1}\n', { mode: 0o600 });
  expectOutcome('an UPDATE on dbo.before_img (trigger + identity + computed + rowversion)', await bounded("UPDATE dbo.before_img SET name = N'alpha2', amount = 15 WHERE id = 1", 1), 'committed', 1);
  expectOutcome('a DELETE on dbo.before_img (trigger + identity + computed + rowversion)', await bounded('DELETE FROM dbo.before_img WHERE id = 2', 1), 'committed', 1);
  const complexMerge =
    "MERGE INTO dbo.before_img AS t USING (VALUES (3, N'gamma2', 35), (99, N'delta', 40)) AS s(id, name, amount) ON t.id = s.id " +
    'WHEN MATCHED THEN UPDATE SET name = s.name, amount = s.amount ' +
    'WHEN NOT MATCHED THEN INSERT (name, amount) VALUES (s.name, s.amount);';
  expectOutcome('a MERGE (1 UPDATE + 1 INSERT) on dbo.before_img', await bounded(complexMerge, 2), 'committed', 2);

  await batch(admin, tedious, `USE [${WRITE_BOUND_DATABASE}];`);
  await batch(admin, tedious, 'CREATE TRIGGER dbo.guarded_instead ON dbo.guarded INSTEAD OF INSERT AS SET NOCOUNT ON;');
  await batch(admin, tedious, 'USE [master];');
  expectOutcome('an INSERT while the database holds an enabled INSTEAD OF INSERT trigger', await bounded('INSERT INTO dbo.guarded (id) VALUES (1)', 1), 'refused');
  expectState('after the refused INSERT', await boundState(), { guardedRows: 1 });
  await batch(admin, tedious, `USE [${WRITE_BOUND_DATABASE}];`);
  await batch(admin, tedious, 'DROP TRIGGER dbo.guarded_instead;');
  await batch(admin, tedious, 'USE [master];');

  const killed = bounded("UPDATE dbo.slow SET name = N'k' WHERE id = 1", 1);
  const writer = await poll(
    async () => rowObjects(await batch(admin, tedious, `SELECT r.session_id AS spid FROM sys.dm_exec_requests AS r JOIN sys.dm_exec_sessions AS s ON s.session_id = r.session_id WHERE s.login_name = N'${WRITER}' AND r.wait_type = N'WAITFOR';`))[0]?.spid,
    (spid) => spid !== undefined,
    { timeoutMs: 15_000 },
  );
  if (writer === undefined) problems.push('the write held in its trigger never showed in the server request list');
  else await batch(admin, tedious, `KILL ${Number(writer)};`);
  expectOutcome('a write whose session is killed while its batch runs', await killed, 'unknown');
  expectState('after the killed write', await boundState(), { slowName: 's1' });
  await checkNoOpenTransaction(problems, 'the write-bound checks');
  await stopClient();

  const boundAudit = auditLines(auditDir).lines;
  const killedPending = boundAudit.filter((line) => line.type === 'pending' && line.environment === WRITE_BOUND_DATABASE).at(-1);
  const killedOutcome = boundAudit.find((line) => line.type === 'outcome' && line.pendingId === killedPending?.id)?.outcome;
  if (killedOutcome !== 'unknown') problems.push(`the killed write's audit outcome is ${killedOutcome}, not unknown`);

  const complexOutcomes = boundAudit
    .filter((line) => line.type === 'outcome' && typeof line.beforeImage === 'string')
    .map((line) => ({ line, img: JSON.parse(readFileSync(join(auditDir, AUDIT_HOME, line.beforeImage), 'utf8')) }))
    .filter(({ img }) => img.columns.includes('rv') && img.columns.includes('doubled') && img.columns.includes('tripled'));
  if (complexOutcomes.length !== 3) {
    problems.push(`expected 3 before-image files for dbo.before_img (UPDATE, DELETE, MERGE), found ${complexOutcomes.length}`);
  } else {
    const [upd, del, mrg] = complexOutcomes;
    const updRow = Object.fromEntries(upd.img.columns.map((col, idx) => [col, upd.img.rows[0]?.[idx]]));
    if (updRow.id !== 1 || updRow.name !== 'alpha' || updRow.doubled !== 20 || updRow.tripled !== 30 || !/^0x[0-9a-f]{16}$/i.test(String(updRow.rv))) {
      problems.push(`UPDATE before-image on dbo.before_img did not capture trigger/identity/computed/rowversion row: ${JSON.stringify(updRow)}`);
    }
    if (updRow.password !== '[redacted]' || updRow.notes !== 'Server=x;Password=[redacted];') {
      problems.push(`UPDATE before-image did not redact credentials: ${JSON.stringify(updRow)}`);
    }
    const delRow = Object.fromEntries(del.img.columns.map((col, idx) => [col, del.img.rows[0]?.[idx]]));
    if (delRow.id !== 2 || delRow.name !== 'beta' || delRow.doubled !== 40 || delRow.tripled !== 60 || delRow.password !== '[redacted]') {
      problems.push(`DELETE before-image on dbo.before_img held unexpected row: ${JSON.stringify(delRow)}`);
    }
    if (mrg.img.rowCount !== 1 || JSON.stringify(mrg.img.actions) !== JSON.stringify(['UPDATE']) || mrg.img.rows[0]?.[1] !== 'gamma') {
      problems.push(`MERGE before-image on dbo.before_img did not filter to UPDATE/DELETE row: ${JSON.stringify(mrg.img)}`);
    }
  }
  const insertPending = boundAudit.find((line) => line.type === 'pending' && line.environment === WRITE_BOUND_DATABASE && line.statementKind === 'INSERT');
  const insertOutcome = boundAudit.find((line) => line.type === 'outcome' && line.pendingId === insertPending?.id);
  if (insertOutcome?.beforeImage !== undefined) problems.push(`INSERT unexpectedly recorded a before-image: ${JSON.stringify(insertOutcome)}`);

  await startClient(unapprovedRegistration, `serving ${WRITE_BOUND_DATABASE} with --write --no-approval`);
  const beforeUnapproved = await boundState();
  const unapproved = await client().request('tools/call', { name: 'write', arguments: { sql: "UPDATE dbo.tracked SET name = N'u' WHERE id = 3", expectedRows: 1 } });
  const unapprovedText = unapproved.result?.content?.[0]?.text ?? '';
  if (unapproved.result?.structuredContent?.code !== 'refused' || !/linked server/.test(unapprovedText)) {
    problems.push(`a write without approval while the server has the linked server lnk: expected refused, got ${unapprovedText || JSON.stringify(unapproved.error)}`);
  }
  expectState('after the refused write without approval', await boundState(), { trackedChanged: beforeUnapproved.trackedChanged, trackedChecksum: beforeUnapproved.trackedChecksum });
  await checkNoOpenTransaction(problems, 'the write without approval');
  await stopClient();
  if (existsSync(staleBeforeImage)) problems.push(`startup retention pruning did not remove expired before-image ${staleBeforeImage}`);
  passes['S88/S99'] ='a three-part write into app was refused statement-refused (cross-database-write) with app.dbo.items unchanged; on a table with an AFTER trigger, a parent whose foreign key cascades, and a two-action MERGE, each write committed with a count ' +
    'equal to the rows its target changed (trigger and cascade rows uncounted), and each wrong expectedRows rolled back with the tables unchanged; ' +
    'an INSERT ... VALUES committed with the bound after INSERT; an INSERT while an INSTEAD OF INSERT trigger was enabled was refused with nothing inserted; a write whose session was killed in its trigger ' +
    'returned unknown, its audit outcome was unknown, and the row was unchanged; a write from a --no-approval registration while the linked server lnk exists was refused with the table unchanged';
}
