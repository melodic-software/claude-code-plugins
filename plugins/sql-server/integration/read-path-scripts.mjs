import { batch, rowObjects } from './read-path-support.mjs';
import { SCRIPTS_DATABASE, SCRIPTS_STATE } from './target.mjs';

export const SCRIPTS_A = 'scripts-a';
export const SCRIPTS_B = 'scripts-b';
export const SCRIPT_LIMITS = { batchTimeoutMs: 1500, totalMs: 4000, lockTimeoutMs: 500 };

/**
 * The script tier on the local container (S100, S101, S102, P10 sanity, D26), on one server
 * serving SCRIPTS_A and SCRIPTS_B with --write.
 *
 * @param {{ admin: object, tedious: object, call: Function, startClient: Function, stopClient: Function,
 *   checkNoOpenTransaction: Function, failures: Record<string, string[]>, passes: Record<string, string>, scriptRegistration: object }} ctx
 */
export async function scriptCases({ admin, tedious, call, startClient, stopClient, checkNoOpenTransaction, failures, passes, scriptRegistration }) {
  const state = async () => JSON.stringify(rowObjects(await batch(admin, tedious, SCRIPTS_STATE))[0]);
  const on = (environment) => (scriptText) => ({ scriptText, environment, database: SCRIPTS_DATABASE });
  const [a, b] = [on(SCRIPTS_A), on(SCRIPTS_B)];
  const outcomeOf = (result) => (result.isError ? result.data?.code : result.data?.outcome);
  await startClient(scriptRegistration, `serving ${SCRIPTS_A} and ${SCRIPTS_B} with --write`);
  if (JSON.parse(await state()).brokerEnabled !== 1) failures.S101.push('Service Broker is off in the script database, so the SEND cases prove nothing');
  /** A dry run, with the script database's state read as sa before and after it. */
  const dryUnchanged = async (problems, label, scriptText) => {
    const before = await state();
    const result = await call('script_dry_run', a(scriptText));
    const after = await state();
    if (after !== before) problems.push(`${label}: the database changed across the dry run: ${before} -> ${after}`);
    await checkNoOpenTransaction(problems, label);
    return result;
  };
  const HANDLE = 'DECLARE @h uniqueidentifier = (SELECT TOP (1) conversation_handle FROM sys.conversation_endpoints);';
  const refusedShapes = [
    ['top level: SEND after ROLLBACK', `${HANDLE} BEGIN TRAN; ROLLBACK; SEND ON CONVERSATION @h (N'x');`],
    ['nested: SEND after ROLLBACK inside IF ... BEGIN ... END', `${HANDLE} IF 1 = 1 BEGIN BEGIN TRAN; ROLLBACK; SEND ON CONVERSATION @h (N'x'); END`],
    ['widening END: a write after END CATCH', "BEGIN TRY BEGIN TRAN; UPDATE dbo.sx SET name = N'w' WHERE id = 1; COMMIT; END TRY BEGIN CATCH ROLLBACK; END CATCH; UPDATE dbo.sx SET name = N'after' WHERE id = 2;"],
    ['widening BEGIN: a write in a bare block after ROLLBACK', "BEGIN TRAN; ROLLBACK; BEGIN UPDATE dbo.sx SET name = N'b' WHERE id = 2; END"],
    ['widening ELSE: a write in the ELSE branch of COMMIT', "BEGIN TRAN; IF @@ERROR = 0 COMMIT ELSE UPDATE dbo.sx SET name = N'e' WHERE id = 2;"],
    ['widening IF: a write an IF wraps after ROLLBACK', "BEGIN TRAN; ROLLBACK; IF 1 = 1 UPDATE dbo.sx SET name = N'i' WHERE id = 2;"],
  ];
  for (const [label, text] of refusedShapes) {
    const result = await dryUnchanged(failures.S101, label, text);
    if (result.data?.code !== 'script-refused') failures.S101.push(`${label}: not refused before it ran: ${result.text}`);
  }
  const moduleCase = await dryUnchanged(failures.S101, 'a call to a procedure holding COMMIT', "UPDATE dbo.sx SET name = N'm' WHERE id = 2;\nEXEC dbo.sx_commits;");
  if (moduleCase.data?.code !== 'refused' || !/holds its own transaction control/.test(moduleCase.text)) failures.S101.push(`a call to a procedure holding COMMIT was not refused by the module check: ${moduleCase.text}`);
  const inDatabase = (sql) => batch(admin, tedious, `EXEC [${SCRIPTS_DATABASE}].sys.sp_executesql N'${sql.replaceAll("'", "''")}';`);
  const disabledTrigger = [
    "CREATE TRIGGER dbo.sx_parent_guard ON dbo.sx_parent AFTER UPDATE AS ROLLBACK; INSERT dbo.sx_log (sx_id) VALUES (99);",
    'DISABLE TRIGGER dbo.sx_parent_guard ON dbo.sx_parent;',
  ];
  const calleeShapes = [
    ['a synonym for a procedure that commits twice', 'EXEC dbo.sx_alias;', []],
    ['a procedure that calls a procedure that commits twice', 'EXEC dbo.sx_outer;', []],
    ['a call to a procedure the database does not hold', 'EXEC dbo.sx_missing;', []],
    ['a procedure that calls a procedure in another database', 'EXEC dbo.sx_cross;', []],
    ['a disabled trigger the script enables, whose ROLLBACK precedes a write', 'ENABLE TRIGGER dbo.sx_parent_guard ON dbo.sx_parent;\nUPDATE dbo.sx_parent SET id = id WHERE id = 1;', disabledTrigger],
  ];
  for (const [label, text, setup] of calleeShapes) {
    for (const sql of setup) await inDatabase(sql);
    const result = await dryUnchanged(failures.S101, label, text);
    if (result.data?.code !== 'refused' || !/module check refused the script before it ran/.test(result.text)) failures.S101.push(`${label}: not refused by the module check before it ran: ${result.text}`);
    if (setup.length > 0) await inDatabase('DROP TRIGGER dbo.sx_parent_guard;');
  }
  const crossCall = await dryUnchanged(
    failures.S101,
    'a call into another database beside a same-named procedure the script creates',
    "CREATE PROCEDURE dbo.sx_shared AS RETURN 0;\nGO\nUPDATE dbo.sx SET name = N'x' WHERE id = 2;\nEXEC other.dbo.sx_shared;\n",
  );
  if (crossCall.data?.code !== 'script-refused' || !/cross-database-call/.test(crossCall.text)) failures.S101.push(`a call into another database was not refused before it ran: ${crossCall.text}`);
  await batch(admin, tedious, 'CREATE TRIGGER sx_server_guard ON ALL SERVER FOR CREATE_TABLE AS IF 1 = 0 ROLLBACK;');
  const serverTrigger = await dryUnchanged(failures.S101, 'a server-level trigger holding ROLLBACK', 'CREATE TABLE dbo.sx_server_case (id int NOT NULL);');
  await batch(admin, tedious, 'DROP TRIGGER sx_server_guard ON ALL SERVER;');
  if (serverTrigger.data?.code !== 'refused' || !/module check refused the script before it ran/.test(serverTrigger.text)) {
    failures.S101.push(`a server-level trigger holding ROLLBACK did not refuse the script before it ran: ${serverTrigger.text}`);
  }
  const identity = async () => rowObjects(await batch(admin, tedious, `SELECT CAST(IDENT_CURRENT(N'${SCRIPTS_DATABASE}.dbo.sx_log') AS bigint) AS seed;`))[0].seed;
  const seedBefore = await identity();
  const reseed = await dryUnchanged(failures.S101, 'DBCC CHECKIDENT RESEED', "DBCC CHECKIDENT ('dbo.sx_log', RESEED, 1000);");
  const seedAfter = await identity();
  if (outcomeOf(reseed) !== 'rolled-back' || seedAfter !== seedBefore) failures.S101.push(`DBCC CHECKIDENT RESEED: ended ${outcomeOf(reseed)}, identity ${seedBefore} -> ${seedAfter}: ${reseed.text}`);
  const runShapes = [
    ['the widened TRY and CATCH shape that commits', "BEGIN TRY BEGIN TRAN; UPDATE dbo.sx SET name = N'c' WHERE id = 1; COMMIT; END TRY BEGIN CATCH IF @@TRANCOUNT > 0 ROLLBACK; THROW; END CATCH", 'rolled-back'],
    ['the widened CATCH path, which rolls back to zero and rethrows', "BEGIN TRY BEGIN TRAN; UPDATE dbo.sx SET name = N'c' WHERE id = 1; SELECT 1 / 0; COMMIT; END TRY BEGIN CATCH IF @@TRANCOUNT > 0 ROLLBACK; THROW; END CATCH", 'unknown'],
    ['a COMMIT the script matches with its own BEGIN TRAN', "BEGIN TRAN; UPDATE dbo.sx SET name = N'k' WHERE id = 1; COMMIT;", 'rolled-back'],
    ['a ROLLBACK that ends a batch', "UPDATE dbo.sx SET name = N'r' WHERE id = 1; IF 1 = 1 ROLLBACK;", 'unknown'],
    ['an error in batch 2 of 3', "UPDATE dbo.sx SET name = N'x1' WHERE id = 1;\nGO\nUPDATE dbo.sx SET name = 1 / 0 WHERE id = 2;\nGO\nUPDATE dbo.sx SET name = N'x3' WHERE id = 3;\n", 'unknown'],
    ['DDL and DML', "CREATE TABLE dbo.sx_new (id int NOT NULL);\nGO\nINSERT INTO dbo.sx_new (id) VALUES (1);\nUPDATE dbo.sx SET name = N'd' WHERE id = 1;\n", 'rolled-back'],
    ['two BEGIN TRAN an IF skips, then two COMMIT', "IF 1 = 0 BEGIN TRAN; IF 1 = 0 BEGIN TRAN; UPDATE dbo.sx SET name = N'f1' WHERE id = 2; COMMIT; COMMIT;", 'unknown'],
    [
      'an error before two BEGIN TRAN in TRY, then two COMMIT in CATCH',
      "SET XACT_ABORT OFF; BEGIN TRY UPDATE dbo.sx SET name = N'f2' WHERE id = 2; SELECT 1 / 0; BEGIN TRAN; BEGIN TRAN; END TRY BEGIN CATCH COMMIT; COMMIT; END CATCH",
      'unknown',
    ],
  ];
  for (const [label, text, expected] of runShapes) {
    const result = await dryUnchanged(failures.S101, label, text);
    if (outcomeOf(result) !== expected) failures.S101.push(`${label}: ended ${outcomeOf(result)}, not ${expected}: ${result.text}`);
  }
  const laterWrite = `${HANDLE} UPDATE dbo.sx SET name = N'l2' WHERE id = 2; SEND ON CONVERSATION @h (N'x');\n`;
  const afterCommit = await dryUnchanged(
    failures.S101,
    'a write and a SEND in the batch after a committing batch',
    `BEGIN TRAN; UPDATE dbo.sx SET name = N'l1' WHERE id = 1; COMMIT;\nGO\nSET NOCOUNT ON; ${laterWrite}`,
  );
  const laterRecords = Object.values(afterCommit.data?.batches?.[1]?.records ?? {}).reduce((sum, n) => sum + n, 0);
  if (outcomeOf(afterCommit) !== 'rolled-back' || !(laterRecords > 0)) {
    failures.S101.push(`a write and a SEND after a committing batch: ended ${outcomeOf(afterCommit)} with ${laterRecords} log records in batch 2, not rolled-back with some: ${afterCommit.text}`);
  }
  const afterRollback = await dryUnchanged(failures.S101, 'a batch that rolls back to 0 before a write and a SEND', `UPDATE dbo.sx SET name = N'r1' WHERE id = 1; ROLLBACK;\nGO\n${laterWrite}`);
  if (outcomeOf(afterRollback) !== 'unknown' || !/batch 1 left @@TRANCOUNT at 0, below the runner's 2 levels/.test(afterRollback.text)) {
    failures.S101.push(`a batch that rolled back to 0 did not end the run before the next batch: ${afterRollback.text}`);
  }
  passes.S101 = `${refusedShapes.length} shapes with a state change after COMMIT or ROLLBACK (top level and nested SEND on a live dialog, one per widening) were refused before they ran, ` +
    `a script calling a procedure that holds COMMIT and ${calleeShapes.length} scripts reaching transaction control the one-level read missed (a synonym, a procedure two levels down, ` +
    'a disabled trigger the script enables, a procedure the database does not hold, a procedure calling into another database) and a server-level trigger holding ROLLBACK ' +
    'were refused by the module check before any batch, a call into another database beside a same-named procedure the script creates was refused before it ran, ' +
    `a dry run of DBCC CHECKIDENT RESEED rolled back with the identity seed unchanged (${seedAfter}), ` +
    `and ${runShapes.length} accepted scripts (the widened TRY and CATCH shape on both paths, a matched COMMIT, a ROLLBACK ending a batch, an error in batch 2 of 3, DDL and DML, ` +
    'two COMMIT past BEGIN TRAN an IF or an error skipped) ' +
    `and a write and a SEND in the batch after a committing batch (ran, ${laterRecords} log records in batch 2, rolled-back) and after a batch that rolled back to 0 ` +
    '(unknown, the run ended before batch 2 was sent) ' +
    'left the script database, its queue and the transmission queue as sa read them before each dry run, with no plugin transaction open after';

  const s100Text = "UPDATE dbo.sx SET name = N'a' WHERE id = 3;";
  const s100Before = await state();
  const dryA = await call('script_dry_run', a(s100Text));
  const crossed = await call('script_commit', { ...b(s100Text), token: dryA.data?.token ?? 'none' });
  if (crossed.data?.code !== 'script-token-mismatch') failures.S100.push(`a commit on ${SCRIPTS_B} with ${SCRIPTS_A}'s token was not refused as a mismatch: ${crossed.text}`);
  if ((await state()) !== s100Before) failures.S100.push('the database changed across the dry run on A and the refused commit on B');
  passes.S100 = `a dry run on ${SCRIPTS_A} issued a token that a commit naming ${SCRIPTS_B} was refused with script-token-mismatch, and the database stayed as it was`;

  const timed = async (text) => {
    const started = Date.now();
    const result = await call('script_dry_run', a(text));
    await checkNoOpenTransaction(failures.S102, text.split('\n')[0]);
    return { result, ms: Date.now() - started };
  };
  const overhead = (await timed('SELECT 1;')).ms;
  const slack = overhead + 500;
  const batchCase = await timed("WAITFOR DELAY '00:00:10';");
  if (outcomeOf(batchCase.result) !== 'unknown' || !Object.is(batchCase.result.data?.timedOut, true) && !/time limit/.test(batchCase.result.text)) {
    failures.S102.push(`a batch past batchTimeoutMs did not end by its time limit: ${batchCase.result.text}`);
  }
  if (batchCase.ms < SCRIPT_LIMITS.batchTimeoutMs || batchCase.ms > SCRIPT_LIMITS.batchTimeoutMs + slack) failures.S102.push(`the batch timeout call took ${batchCase.ms} ms`);
  const totalCase = await timed(Array(4).fill("WAITFOR DELAY '00:00:01.200';").join('\nGO\n'));
  if (outcomeOf(totalCase.result) !== 'unknown') failures.S102.push(`a run past totalMs did not end unknown: ${totalCase.result.text}`);
  if (totalCase.ms > SCRIPT_LIMITS.totalMs + slack) failures.S102.push(`the total bound call took ${totalCase.ms} ms`);
  await batch(admin, tedious, `BEGIN TRANSACTION; UPDATE ${SCRIPTS_DATABASE}.dbo.sx SET name = name WHERE id = 3;`);
  const lockCase = await timed("UPDATE dbo.sx SET name = N'l' WHERE id = 3;");
  await batch(admin, tedious, 'ROLLBACK TRANSACTION;');
  if (outcomeOf(lockCase.result) !== 'unknown' || !/Lock request time out/i.test(lockCase.result.text)) failures.S102.push(`a blocked lock wait did not end with error 1222: ${lockCase.result.text}`);
  passes.S102 = `limits ${JSON.stringify(SCRIPT_LIMITS)}, bounds checked with ${slack} ms of slack (a one-statement dry run took ${overhead} ms, plus 500): ` +
    `a WAITFOR batch ended by its batch timeout after ${batchCase.ms} ms (timeout plus cancel and probes ${batchCase.ms - SCRIPT_LIMITS.batchTimeoutMs} ms), ` +
    `four 1.2 s batches ended by the total bound after ${totalCase.ms} ms, a blocked UPDATE ended with error 1222 after ${lockCase.ms} ms, ` +
    'each unknown, with no plugin transaction open after any';

  for (const nocount of ['OFF', 'ON']) {
    const text = `SET NOCOUNT ${nocount}; UPDATE dbo.sx SET name = N'n${nocount}' WHERE id <= 2;`;
    const dry = await call('script_dry_run', a(text));
    await batch(admin, tedious, `INSERT INTO ${SCRIPTS_DATABASE}.dbo.sx (id, name) VALUES (0, N'z');`);
    const before = await state();
    const commit = await call('script_commit', { ...a(text), token: dry.data?.token ?? 'none' });
    if (commit.data?.code !== 'rolled-back-signature-mismatch' || !/"dry":\{"batches"/.test(commit.text) || !/"commit":\{"batches"/.test(commit.text)) {
      failures['P10 sanity'].push(`NOCOUNT ${nocount}: a row added between dry run and commit did not end rolled-back-signature-mismatch with both signatures: ${commit.text}`);
    }
    if ((await state()) !== before) failures['P10 sanity'].push(`NOCOUNT ${nocount}: the mismatched commit changed the database`);
    await batch(admin, tedious, `DELETE FROM ${SCRIPTS_DATABASE}.dbo.sx WHERE id = 0;`);
    await checkNoOpenTransaction(failures['P10 sanity'], `the NOCOUNT ${nocount} mismatch`);
  }
  passes['P10 sanity'] = 'every dry run above left the database unchanged, and a row added between a dry run and its commit made the commit roll back with ' +
    'rolled-back-signature-mismatch and both signatures, once under SET NOCOUNT OFF and once under ON';

  const d26 = [];
  let advisories = 0;
  const d26Cases = [
    ['triggers', "UPDATE dbo.sx SET name = N'trg' WHERE id = 1;", 'committed'],
    ['cascades', 'DELETE FROM dbo.sx_parent WHERE id = 1;', 'committed'],
    ['LOB values', "UPDATE dbo.sx_lob SET body = REPLICATE(CAST(N'x' AS nvarchar(max)), 100000) WHERE id = 1;", 'rolled-back-signature-mismatch'],
    ['minimally logged operations', 'SELECT TOP (500) o.object_id INTO dbo.sx_copy FROM sys.all_objects AS o;', 'committed'],
    ['result-set shapes', "SELECT id, name FROM dbo.sx ORDER BY id;\nUPDATE dbo.sx SET name = N'shape' WHERE id = 2;", 'committed'],
    ['error-free completion', "UPDATE dbo.sx SET name = N'e1' WHERE id = 3;\nGO\nUPDATE dbo.sx SET name = N'e2' WHERE id = 3;\n", 'committed'],
  ];
  for (const [label, text, expected] of d26Cases) {
    const dry = await call('script_dry_run', a(text));
    const commit = dry.isError ? dry : await call('script_commit', { ...a(text), token: dry.data.token });
    advisories += commit.data?.advisory?.length ?? 0;
    d26.push(`${label}=${dry.isError ? `dry run ${outcomeOf(dry)}` : outcomeOf(commit)}`);
    if (dry.isError || outcomeOf(commit) !== expected) failures.D26.push(`${label}: not ${expected}: ${commit.text}`);
    await checkNoOpenTransaction(failures.D26, label);
  }
  d26.push(`log bytes advisory=${advisories} advisory entries, none decided a match`);
  passes.D26 = `a dry run then its commit with no change between: ${d26.join('; ')}`;
  await stopClient();
}
