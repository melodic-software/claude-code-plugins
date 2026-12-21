import { MAX_RESULT_CHARS } from '../config/defaults.mjs';
import { decide } from './engine.mjs';
import { fenceRefusal } from './project-fence.mjs';
import { ToolInputError, WRITE_NOT_OPTED_IN } from './refusals.mjs';

/**
 * The executor runs every call against the database. A tool handler never
 * builds SQL for it beyond passing the agent's checked statement through.
 * Each method takes the request and, second, the call context: { signal, startedAt },
 * plus maxChars on query.
 *
 * @typedef {object} Executor
 * @property {(request: { database: string, sql: string }, context?: object) => Promise<object>} query
 * @property {(request: { database: string }) => Promise<{ names: string[], complete: boolean, reason?: string }>} listDatabases
 *   Every database name the server shows the read login, before the allow-list filters them.
 * @property {(request: { database: string, schemas?: string[] }) => Promise<object>} listObjects
 *   Schemas, tables and views.
 * @property {(request: { database: string, schema?: string, name: string }) => Promise<object>} describeObject
 *   Columns, keys and indexes of one table or view.
 * @property {(request: { database: string, schema?: string, name: string }) => Promise<object>} previewWrite
 *   The triggers and cascading foreign keys a write to one table sets off.
 * @property {(request: { database: string, sql: string, expectedRows: number }) => Promise<object>} [write]
 *   One terminated write statement, committed only when it affects expectedRows rows.
 * @property {() => Promise<void>} [close]
 */

/**
 * One allowed environment as the server serves it.
 *
 * @typedef {object} ServedEnvironment
 * @property {import('../config/registration.mjs').BoundEnvironment} binding
 * @property {Executor} executor The read principal's executor.
 * @property {Executor} [writeExecutor] The write principal's executor, only when the environment is bound with --write.
 * @property {import('../ports/ports.mjs').AuditSink} [audit] The audit sink of the config in force, when it names one.
 */

/**
 * @typedef {object} ServerState
 * @property {string} [failure] Why no config is in force; every call but a config one refuses with it.
 * @property {string} [invalid] Why the config file on disk is not valid while an earlier one stays in force; write calls refuse with it.
 * @property {boolean} [write] Whether the registration was started with --write.
 * @property {ReadonlyMap<string, ServedEnvironment>} environments
 * @property {ReadonlyMap<string, string>} [closed] The allow-list names a config change closed until the next start, each
 *   with its reason; every call naming one refuses.
 * @property {ReadonlyMap<string, import('./project-fence.mjs').Fence>} [fences] Each fenced environment of the config in
 *   force, its allowedProjectRoots resolved when that config was loaded.
 * @property {{ fingerprint: () => string | undefined, apply: (args: object) => object }} [config] The config file this
 *   state was read from, when the server reads one: what a config tool works on.
 */

/**
 * @typedef {object} ToolCall
 * @property {Executor} executor The read principal's executor.
 * @property {Executor} [writeExecutor] The write principal's executor, only on an environment bound with --write.
 * @property {import('../config/registration.mjs').BoundEnvironment} binding The environment the call runs in.
 * @property {string} database The allow-listed database the call runs in.
 * @property {Record<string, unknown>} args The arguments, checked against the tool's input schema.
 * @property {AbortSignal} [signal] Aborted when the client cancels the call.
 * @property {number} [startedAt] When the call arrived, on the server clock's monotonic scale: its budget starts here.
 * @property {string} [client] The name the client reports for itself: a heuristic, never a control.
 * @property {import('../ports/ports.mjs').AuditSink} [audit] The audit sink of the config the call runs on.
 * @property {import('../ports/ports.mjs').Clock} [clock] The server clock.
 */

/**
 * @typedef {object} CallContext
 * @property {AbortSignal} [signal]
 * @property {number} [startedAt]
 * @property {string} [client]
 * @property {import('../ports/ports.mjs').Clock} [clock]
 * @property {(fields: object) => void} [stats] Hears one record per call; best effort.
 * @property {import('./project-fence.mjs').ProjectInside} [fence] Whether the session's project directory, resolved
 *   on this call, lies inside one of the resolved roots. Without it, an environment that lists roots refuses.
 * @property {object} [serverCopy] How the running server copy differs from the installed plugin, for a registration tool.
 */

/**
 * @typedef {object} ToolEntry
 * @property {object} definition What tools/list returns for the tool.
 * @property {'read' | 'write' | 'registration' | 'config'} statementClass A write tool is refused before any other check unless
 *   the registration opted in to writes; a registration tool reads the allow-list and reaches no database; a config
 *   tool changes the config file, runs while the file is invalid, and reaches no database.
 * @property {(call: ToolCall | { environments: ReadonlyMap<string, ServedEnvironment>, closed?: ReadonlyMap<string, string> } | { args: object, config: object }) => Promise<object>} handler
 */

export const REQUIRES_USER_INTERACTION = 'anthropic/requiresUserInteraction';

/** Raises the result size Claude Code keeps inline: https://code.claude.com/docs/en/mcp#raise-the-limit-for-a-specific-tool */
export const MAX_RESULT_SIZE_CHARS = 'anthropic/maxResultSizeChars';
/** The default bound on a query result's JSON text, so a result within it stays inline; fixed, never from config. */
export const RESULT_SIZE_CHARS_LIMIT = MAX_RESULT_CHARS;

const STATEMENT_CLASSES = Object.freeze(['read', 'write', 'registration', 'config']);

/**
 * Annotations are hints a client may ignore, so the approval flag stays the write control. A tool
 * that reaches no write says so, and a write or config tool declares itself destructive, never
 * claims to be read-only or safe to repeat, and carries the approval flag. Only a valid --no-approval
 * opt-out lets a write tool go without the flag; nothing removes it from a config tool.
 */
function checkAnnotations(name, statementClass, { annotations, _meta }, { approvalOptOut }) {
  if (typeof annotations !== 'object' || annotations === null || Array.isArray(annotations)) {
    throw new TypeError(`the tool ${name} declares no annotations object`);
  }
  if (statementClass === 'write' || statementClass === 'config') {
    const what = statementClass === 'write' ? 'writes' : 'changes the config';
    if (Object.is(annotations.readOnlyHint, true) || Object.is(annotations.idempotentHint, true)) {
      throw new TypeError(`the tool ${name} ${what}, so its annotations must not declare readOnlyHint or idempotentHint true`);
    }
    if (!Object.is(annotations.destructiveHint, true)) {
      throw new TypeError(`the tool ${name} ${what}, so its annotations must declare destructiveHint true`);
    }
    if (!Object.is(_meta?.[REQUIRES_USER_INTERACTION], true) && !(approvalOptOut && statementClass === 'write')) {
      throw new TypeError(`the tool ${name} ${what}, so its _meta must set ${REQUIRES_USER_INTERACTION} true`);
    }
  } else if (!Object.is(annotations.readOnlyHint, true)) {
    throw new TypeError(`the tool ${name} reaches no write, so its annotations must declare readOnlyHint true`);
  }
}

function deepFreeze(value) {
  if (typeof value === 'object' && value !== null) {
    Object.values(value).forEach(deepFreeze);
    Object.freeze(value);
  }
  return value;
}

export const nonEmptyString = (description) => ({ type: 'string', minLength: 1, description });

export const environmentProperty = nonEmptyString(
  "An environment from this registration's allow-list; describe_environments lists them. It may be left out only when the registration serves one environment.",
);
export const databaseProperty = nonEmptyString(
  "A database the environment allows; describe_environments lists its names and patterns. A read that names none runs in the environment's default database; a write must name it when the environment allows more than one.",
);
export const schemaProperty = nonEmptyString('A schema name, such as dbo.');

function checkArguments(tool, args) {
  const given = args ?? {};
  if (typeof given !== 'object' || Array.isArray(given)) throw new ToolInputError('arguments must be an object');
  const { properties, required = [] } = tool.inputSchema;
  for (const [key, value] of Object.entries(given)) {
    if (!Object.hasOwn(properties, key)) throw new ToolInputError(`${tool.name} takes no argument named ${key}`);
    const property = properties[key];
    if (property.type === 'integer') {
      if (!Number.isInteger(value) || value < property.minimum || value > property.maximum) {
        throw new ToolInputError(`${key} must be a non-negative integer no larger than ${property.maximum}`);
      }
    } else if (property.type === 'array') {
      const names = Array.isArray(value) && value.length >= property.minItems && value.length <= property.maxItems;
      if (!names || value.some((item) => typeof item !== 'string')) {
        throw new ToolInputError(`${key} must be a list of ${property.minItems} to ${property.maxItems} strings`);
      }
    } else if (typeof value !== 'string' || value === '') {
      throw new ToolInputError(`${key} must be a non-empty string`);
    }
  }
  for (const key of required) {
    if (!Object.hasOwn(given, key)) throw new ToolInputError(`${tool.name} needs the ${key} argument`);
  }
  return given;
}

function policyDecision(state, statementClass, args) {
  const policy = {
    failure: state.failure,
    write: state.write,
    environments: new Map([...state.environments].map(([name, served]) => [name, served.binding])),
    closed: state.closed,
  };
  try {
    return decide(policy, statementClass, args);
  } catch (error) {
    if (error instanceof ToolInputError) throw error;
    throw Object.assign(new ToolInputError('the policy check failed, so the call was refused', { code: 'policy-error' }), { cause: error });
  }
}

/**
 * Why the session's project directory may not reach the environment (allowedProjectRoots), or
 * undefined when it may, against the roots as they resolved when the config in force was loaded.
 * A binding that lists roots with no resolved fence in the state refuses.
 *
 * @param {import('../config/registration.mjs').BoundEnvironment} binding
 * @param {ServerState} state
 * @param {CallContext} context
 */
function projectRefusal(binding, state, context) {
  const roots = binding.allowedProjectRoots;
  if (roots === undefined) return undefined;
  const fence = state.fences?.get(binding.environment) ?? { roots: [], unresolved: [], count: roots.length };
  return fenceRefusal(binding.environment, fence, context.fence);
}

/** A write definition without the approval flag, for a registration whose --no-approval opt-out is valid. */
function withoutApprovalFlag(definition) {
  const { [REQUIRES_USER_INTERACTION]: _flag, ...meta } = definition._meta ?? {};
  const { _meta, ...rest } = definition;
  return Object.keys(meta).length === 0 ? rest : { ...rest, _meta: meta };
}

/** The stats fields of a call's result: its outcome, and its row count and truncation when it has them. */
function resultStats(data) {
  const rows = data?.rowCount ?? (Array.isArray(data?.rows) ? data.rows.length : undefined);
  return {
    outcome: typeof data?.outcome === 'string' ? data.outcome : 'ok',
    ...(Number.isInteger(rows) ? { rows } : {}),
    ...(typeof data?.truncated === 'boolean' ? { truncated: data.truncated } : {}),
  };
}

/** Hands context.stats one record; a stats failure never fails or delays the call it counts. */
function recordStats(context, fields) {
  if (typeof context.stats !== 'function') return;
  try {
    const durationMs = context.startedAt === undefined || context.clock === undefined ? undefined : context.clock.monotonic() - context.startedAt;
    context.stats({ ...fields, ...(context.client === undefined ? {} : { client: context.client }), ...(durationMs === undefined ? {} : { durationMs }) });
  } catch {}
}

/**
 * @param {readonly ToolEntry[]} entries In tools/list order.
 * @param {{ approvalOptOut?: boolean }} [options] approvalOptOut: the registration's --no-approval opt-out is
 *   valid, so write tools are listed without the approval flag; config tools keep it.
 */
export function createToolRegistry(entries, { approvalOptOut = false } = {}) {
  const byName = new Map();
  for (const { definition: given, statementClass, handler } of entries) {
    const name = given?.name;
    if (typeof name !== 'string' || name === '') throw new TypeError('a tool entry has no definition name');
    if (byName.has(name)) throw new TypeError(`the tool ${name} has two entries`);
    if (!STATEMENT_CLASSES.includes(statementClass)) throw new TypeError(`the tool ${name} has no statement class`);
    if (typeof handler !== 'function') throw new TypeError(`the tool ${name} has no handler`);
    const definition = approvalOptOut && statementClass === 'write' ? withoutApprovalFlag(given) : given;
    checkAnnotations(name, statementClass, definition, { approvalOptOut });
    byName.set(name, Object.freeze({ definition: deepFreeze(definition), statementClass, handler }));
  }
  const tools = Object.freeze([...byName.values()].map((entry) => entry.definition));

  /** @param {ServerState} state @param {CallContext} context @param {{ environment?: string }} fields */
  async function run(entry, state, args, context, fields) {
    const { signal, startedAt, client, clock } = context;
    if (entry.statementClass === 'config') {
      const checked = checkArguments(entry.definition, args);
      if (state.config === undefined) throw new ToolInputError('this server reads no config file, so there is none to change', { code: 'config-invalid' });
      return entry.handler({ args: checked, config: state.config, inside: context.fence });
    }
    if (state.failure !== undefined) throw new ToolInputError(state.failure, { code: 'config-invalid' });
    if (entry.statementClass === 'registration') {
      const reachable = new Map([...state.environments].filter(([, served]) => projectRefusal(served.binding, state, context) === undefined));
      return entry.handler({ environments: reachable, closed: state.closed, config: state.config, serverCopy: context.serverCopy });
    }
    if (entry.statementClass === 'write' && state.invalid !== undefined) throw new ToolInputError(state.invalid, { code: 'config-invalid' });
    if (entry.statementClass === 'write' && !state.write) {
      throw new ToolInputError(WRITE_NOT_OPTED_IN, { code: 'write-not-opted-in' });
    }
    const checked = checkArguments(entry.definition, args);
    let decided;
    try {
      decided = policyDecision(state, entry.statementClass, checked);
    } catch (error) {
      const served = typeof error?.environment === 'string' ? state.environments.get(error.environment) : undefined;
      throw (served === undefined ? undefined : projectRefusal(served.binding, state, context)) ?? error;
    }
    const { environment, database } = decided;
    fields.environment = environment;
    const { binding, executor, writeExecutor, audit } = state.environments.get(environment);
    const fenced = projectRefusal(binding, state, context);
    if (fenced !== undefined) throw fenced;
    const unapproved = approvalOptOut && entry.statementClass === 'write';
    if (unapproved && !binding.local) {
      throw new ToolInputError(`environment ${environment} does not declare local true, so a registration started with --no-approval takes no writes to it`, {
        code: 'write-not-opted-in',
        environment,
      });
    }
    try {
      return await entry.handler({ executor, writeExecutor, binding, database, args: checked, signal, startedAt, client, audit, clock, unapproved });
    } catch (error) {
      if (typeof error === 'object' && error !== null && error.environment === undefined && !Object.isFrozen(error)) error.environment = environment;
      throw error;
    }
  }

  return Object.freeze({
    tools,
    has: (name) => byName.has(name),
    /**
     * Runs one call and hands context.stats one record of it, whatever it ends with.
     *
     * @param {ServerState} state
     * @param {CallContext} [context]
     */
    async call(state, name, args, context = {}) {
      const entry = byName.get(name);
      if (!entry) throw new ToolInputError(`unknown tool ${name}`);
      const fields = { tool: name };
      try {
        const data = await run(entry, state, args, context, fields);
        recordStats(context, { ...fields, ...resultStats(data) });
        return data;
      } catch (error) {
        if (!error?.cancelled) recordStats(context, { ...fields, outcome: error?.outcome ?? error?.code ?? 'internal' });
        throw error;
      }
    },
  });
}
