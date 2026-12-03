import { createHash, randomUUID } from 'node:crypto';
import { SCRIPT_TOKEN_LIFETIME_MS, scriptSettings } from '../../kernel/config/defaults.mjs';
import { ToolInputError } from '../../kernel/policy/refusals.mjs';
import { REQUIRES_USER_INTERACTION, databaseProperty, environmentProperty, nonEmptyString } from '../../kernel/policy/tool-registry.mjs';
import { configFingerprint } from '../../kernel/session/config-fingerprint.mjs';
import { checkScript } from './statement.mjs';
import { createTokenStore, scriptDigest } from './token-store.mjs';

/** The clock of a call whose server was given none. */
const PROCESS_CLOCK = Object.freeze({ monotonic: () => performance.now() });

/**
 * One token store per clock: a process has one clock, so one store, and a restart knows no earlier
 * token. Every token lives SCRIPT_TOKEN_LIFETIME_MS; no config sets another lifetime.
 */
const STORES = new WeakMap();
const storeFor = (clock = PROCESS_CLOCK) => {
  if (!STORES.has(clock)) STORES.set(clock, createTokenStore({ monotonicNow: () => clock.monotonic(), lifetimeMs: SCRIPT_TOKEN_LIFETIME_MS }));
  return STORES.get(clock);
};

/** The refusal code for each way a token fails to redeem; a token not yet completed reads as unknown. */
const TOKEN_REFUSALS = Object.freeze({
  unknown: ['script-token-unknown', 'the token is not one this server issued, or the server restarted since; run script_dry_run again'],
  incomplete: ['script-token-unknown', 'the token is not one this server issued, or the server restarted since; run script_dry_run again'],
  reused: ['script-token-reused', 'the token was already presented once; run script_dry_run again'],
  expired: ['script-token-expired', 'the token is past its lifetime; run script_dry_run again'],
  mismatch: ['script-token-mismatch', 'the token was issued for another script, environment, database, server, login or config; run script_dry_run again'],
});

const sha = (text) => createHash('sha256').update(text).digest('hex');

/** What a token binds: the exact script, where it runs, who runs it, and the environment's config in force. */
function tokenBinding(binding, database, scriptText) {
  const data = JSON.parse(JSON.stringify(binding));
  return {
    digest: scriptDigest(scriptText),
    environment: binding.environment,
    database,
    serverIdentity: binding.expect === undefined ? 'unasserted' : JSON.stringify([binding.expect.serverName ?? null, binding.expect.engineEdition ?? null]),
    principalKey: sha(JSON.stringify(binding.write.auth)),
    configFingerprint: configFingerprint({ binding: data, scripts: scriptSettings(binding) }),
  };
}

/** The script's batches, or its static refusal. */
function checked(binding, scriptText, settings) {
  const verdict = checkScript(scriptText, { maxBytes: settings.maxBytes });
  if (!verdict.ok) {
    const where = verdict.batch > 0 ? ` (batch ${verdict.batch}${verdict.line === undefined ? '' : `, line ${verdict.line}`})` : '';
    throw new ToolInputError(`the script was refused by rule ${verdict.rule}${where}: ${verdict.reason}`, { code: 'script-refused', environment: binding.environment });
  }
  return { batches: verdict.batches };
}

/** acceptedClients is a heuristic: the client reports its own name. */
function acceptClient({ environment, acceptedClients }, client) {
  if (acceptedClients === undefined || (client !== undefined && acceptedClients.includes(client))) return;
  throw new ToolInputError(`environment ${environment} takes scripts only from the clients its acceptedClients lists`, { code: 'client-not-accepted', environment });
}

/** Refuses an environment that is not local and has no audit sink. */
function requireAudit(binding, audit) {
  if (audit !== undefined || binding.local) return;
  throw new ToolInputError(`environment ${binding.environment} does not declare local true, so its scripts need an audit directory (audit.dir), and the config names none`, {
    code: 'audit-unavailable',
    environment: binding.environment,
  });
}

/** Opens the pending record before anything is sent; a sink that cannot record refuses the run. */
async function openRecord(binding, audit, fields) {
  if (audit === undefined) return undefined;
  try {
    return (await audit.pending(fields)).id;
  } catch (error) {
    if (error?.pendingId !== undefined) await audit.outcome({ pendingId: error.pendingId, outcome: 'failed-before-send' }).catch(() => {});
    throw new ToolInputError(`the audit sink could not record the script, so nothing was sent: ${error?.message ?? 'unknown failure'}`, {
      code: 'audit-unavailable',
      environment: binding.environment,
    });
  }
}

/** @returns {Promise<boolean>} false when the sink could not record the outcome. */
async function closeRecord(audit, pendingId, fields) {
  if (pendingId === undefined) return true;
  try {
    await audit.outcome({ pendingId, ...fields });
    return true;
  } catch {
    return false;
  }
}

/**
 * Runs one script call: the checks, the pending record, the run and the outcome record.
 * @param {object} context The registry's call context.
 * @param {'script_dry_run' | 'script_commit'} tool
 * @param {(prepared: object) => Promise<object>} body
 */
async function runCall({ binding, database, args, client, audit }, tool, body) {
  const settings = scriptSettings(binding);
  acceptClient(binding, client);
  requireAudit(binding, audit);
  const redeemed = await body.redeem?.();
  const prepared = checked(binding, args.scriptText, settings);
  const echo = { environment: binding.environment, database, limits: { ...settings.limits }, maxBytes: settings.maxBytes };
  const pendingId = await openRecord(binding, audit, {
    callId: randomUUID(),
    environment: binding.environment,
    database,
    tool,
    statementKind: 'SCRIPT',
    statementText: args.scriptText,
    keepText: binding.audit?.scripts?.keepText === true,
    ...(binding.expect === undefined ? {} : { serverIdentity: { ...binding.expect } }),
    ...(redeemed?.dryRunId === undefined ? {} : { dryRunId: redeemed.dryRunId }),
  });
  let result;
  try {
    result = await body.run({ ...prepared, settings, redeemed, pendingId });
  } catch (error) {
    const recorded = await closeRecord(audit, pendingId, { outcome: error?.cancelled === true ? 'failed-before-send' : (error?.code ?? 'unknown') });
    if (!recorded && typeof error === 'object' && error !== null && !Object.isFrozen(error)) error.auditFailed = true;
    throw error;
  }
  const recorded = await closeRecord(audit, pendingId, { outcome: result.outcome });
  return { ...echo, ...result, ...(recorded ? {} : { auditFailed: true }) };
}

const DRY_RUN_CAVEATS =
  'A dry run executes the script for real inside a transaction it always rolls back: it takes and holds locks while it runs, fires triggers, ' +
  'and consumes identity and sequence values, which stay consumed; it cannot undo anything outside the transaction. ';

const SCRIPT_REFUSALS =
  'Refused unless this registration was started with --write and the environment sets scripts.mode approve and a write login. ' +
  'The script is split on GO lines and refused before anything is sent for: Unicode bidirectional control characters, GO with a count, sqlcmd commands and variables, four-part names, ' +
  'remote rowset functions, the external REST procedure, system and extended procedures, calls to a procedure named with a database part, USE, dynamic SQL, WHILE and GOTO, statements that cannot run in a transaction, ' +
  'a COMMIT beyond its BEGIN TRAN count, transaction control in a module body, and, after a COMMIT or ROLLBACK, any statement in that batch but RAISERROR, THROW, PRINT, COMMIT and ROLLBACK. ' +
  'Any trigger, or a procedure the script reaches at any depth, that holds its own transaction control or dynamic SQL, and a called name that is not ' +
  'a SQL module in the database, refuse the script before it runs. ';

/** @type {import('../../kernel/policy/tool-registry.mjs').ToolEntry[]} */
export const SCRIPT_TOOLS = [
  {
    definition: {
      name: 'script_dry_run',
      title: 'Dry-run a deployment script',
      description:
        'Runs a T-SQL script, batch by batch, on one connection inside a transaction, then rolls it back, and returns a token that script_commit takes once ' +
        'for this exact script, environment, database, server, login and config. ' +
        DRY_RUN_CAVEATS +
        SCRIPT_REFUSALS +
        'Returns outcome rolled-back, the token, and per batch the log records each database gained and the shape of each result set, never rows. ' +
        'An error whose code is unknown means a batch was sent and then the run failed: read the database before running it again.',
      inputSchema: {
        type: 'object',
        additionalProperties: false,
        required: ['scriptText'],
        properties: {
          scriptText: nonEmptyString('The whole script, as text without a byte order mark.'),
          environment: environmentProperty,
          database: databaseProperty,
        },
      },
      annotations: { destructiveHint: true },
      _meta: { [REQUIRES_USER_INTERACTION]: true },
    },
    statementClass: 'write',
    handler: async (context) => {
      const { writeExecutor, binding, database, args, signal, startedAt, clock = PROCESS_CLOCK, unapproved = false } = context;
      return runCall(context, 'script_dry_run', {
        run: async ({ batches, settings, pendingId }) => {
          const run = await writeExecutor.runScript({ database, batches, limits: settings.limits, clock, unapproved }, { signal, startedAt });
          const store = storeFor(clock);
          const { token } = store.issue(tokenBinding(binding, database, args.scriptText));
          store.complete(token, { ...run.signature, ...(pendingId === undefined ? {} : { dryRunId: pendingId }) });
          return {
            outcome: 'rolled-back',
            token,
            batches: run.signature.batches.map(({ records, resultSets }) => ({ records, resultSets })),
          };
        },
      });
    },
  },
  {
    definition: {
      name: 'script_commit',
      title: 'Commit a dry-run deployment script',
      description:
        "Runs the script script_dry_run took, with its token, the same way, and commits only when the run's effect signature (per batch, the log records " +
        'each database gained, error-free completion and the shape of each result set) equals the dry run\'s; otherwise it rolls back with ' +
        'rolled-back-signature-mismatch and both signatures. The signature cannot see a change of values that writes the same number of log records. ' +
        'The token is good once, consumed when presented, and is refused for another script, environment, database, server, login or config. ' +
        SCRIPT_REFUSALS +
        'An error whose code is unknown means a batch was sent and whether anything committed is not known: read the database before running it again.',
      inputSchema: {
        type: 'object',
        additionalProperties: false,
        required: ['scriptText', 'token'],
        properties: {
          scriptText: nonEmptyString('The script exactly as script_dry_run was given it.'),
          token: nonEmptyString('The token script_dry_run returned for this script.'),
          environment: environmentProperty,
          database: databaseProperty,
        },
      },
      annotations: { destructiveHint: true },
      _meta: { [REQUIRES_USER_INTERACTION]: true },
    },
    statementClass: 'write',
    handler: async (context) => {
      const { writeExecutor, binding, database, args, signal, startedAt, clock = PROCESS_CLOCK, unapproved = false } = context;
      return runCall(context, 'script_commit', {
        redeem: async () => {
          const store = storeFor(clock);
          const verdict = store.redeem(args.token, tokenBinding(binding, database, args.scriptText));
          if (!verdict.ok) {
            const [code, message] = TOKEN_REFUSALS[verdict.kind];
            throw new ToolInputError(message, { code, environment: binding.environment });
          }
          const { dryRunId, ...signature } = verdict.signature;
          return { signature, dryRunId };
        },
        run: async ({ batches, settings, redeemed }) => {
          const run = await writeExecutor.runScript(
            { database, batches, limits: settings.limits, clock, unapproved, dry: redeemed.signature },
            { signal, startedAt },
          );
          return { committed: true, outcome: 'committed', advisory: run.advisory ?? [] };
        },
      });
    },
  },
];
