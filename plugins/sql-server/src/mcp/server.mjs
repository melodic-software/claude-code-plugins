import { createInterface } from 'node:readline';
import { CATALOG, OutcomeError } from '../kernel/policy/outcomes.mjs';
import { ToolInputError } from '../kernel/policy/refusals.mjs';
import { describeError } from '../kernel/session/session.mjs';

export const PROTOCOL_VERSION = '2026-07-28';
export const LEGACY_PROTOCOL_VERSION = '2025-11-25';
/** The versions a stateless request may name; 2025-11-25 is reached through initialize. */
const SUPPORTED_VERSIONS = Object.freeze([PROTOCOL_VERSION]);

const SKILLS_EXTENSION = 'io.modelcontextprotocol/skills';
const LEGACY_CAPABILITIES = Object.freeze({ tools: Object.freeze({ listChanged: false }), resources: Object.freeze({}) });
const CAPABILITIES = Object.freeze({ ...LEGACY_CAPABILITIES, extensions: Object.freeze({ [SKILLS_EXTENSION]: Object.freeze({}) }) });

/**
 * Fixed for every registration, so every caller may share a cached list. ttlMs bounds how long a
 * client may keep serving a cached list after the plugin is upgraded.
 */
export const CACHE_HINTS = Object.freeze({ ttlMs: 300_000, cacheScope: 'public' });

/**
 * The plugin's served skill files, built once at start.
 *
 * @typedef {object} SkillCatalog
 * @property {readonly { uri: string, name: string, description?: string, mimeType: string, size: number }[]} resources
 * @property {readonly { uri: string, frontmatter: Record<string, string | boolean>, resources: readonly { uri: string, digest: string, size: number }[] }[]} skills
 * @property {(uri: unknown) => { uri: string, mimeType: string, text: string } | undefined} read Exact lookup of a served file.
 * @property {(uri: unknown) => SkillCatalog['skills'][number] | undefined} get Exact lookup of a skill by its SKILL.md URI.
 */

/** @type {SkillCatalog} */
const NO_SKILLS = Object.freeze({ resources: Object.freeze([]), skills: Object.freeze([]), read: () => undefined, get: () => undefined });

const META_VERSION = 'io.modelcontextprotocol/protocolVersion';
const META_CAPABILITIES = 'io.modelcontextprotocol/clientCapabilities';
const META_SERVER_INFO = 'io.modelcontextprotocol/serverInfo';
const META_CLIENT_INFO = 'io.modelcontextprotocol/clientInfo';

/** A client's self-reported name, or undefined; never a control (MCP base protocol, _meta: clientInfo is self-reported). */
const clientName = (info) => (isObject(info) && typeof info.name === 'string' && info.name !== '' ? info.name : undefined);

export const ERROR_CODES = Object.freeze({
  parse: -32700,
  invalidRequest: -32600,
  methodNotFound: -32601,
  invalidParams: -32602,
  internal: -32603,
  unsupportedProtocolVersion: -32022,
  resourceNotFound: -32002,
});

class RpcError extends Error {
  constructor(code, message, data) {
    super(message);
    this.code = code;
    this.data = data;
  }
}

const isObject = (value) => typeof value === 'object' && value !== null && !Array.isArray(value);
const isId = (value) => typeof value === 'string' || Number.isInteger(value);

function errorResponse(id, code, message, data) {
  return { jsonrpc: '2.0', id, error: data === undefined ? { code, message } : { code, message, data } };
}

const toolResult = (data) => ({ content: [{ type: 'text', text: JSON.stringify(data) ?? 'null' }], isError: false });

/** A result's data with the config notes beside it; unchanged when there is no note. */
const withNotes = (data, notes) => (Object.keys(notes).length === 0 || !isObject(data) ? data : { ...data, ...notes });

/**
 * Claude Code hands the model only an error result's text, trimmed to its head and tail when long,
 * so a refusal's fields close the text as one JSON line: https://code.claude.com/docs/en/mcp#mcp-output-limits-and-warnings
 */
const toolError = (message, refusal) => ({
  content: [{ type: 'text', text: refusal === undefined ? message : `${message}\n${JSON.stringify(refusal)}` }],
  ...(refusal === undefined ? {} : { structuredContent: { ...refusal, message } }),
  isError: true,
});

const noop = () => {};

/**
 * @param {object} options
 * @param {ReturnType<typeof import('../kernel/policy/tool-registry.mjs').createToolRegistry>} options.registry
 * @param {import('../kernel/policy/tool-registry.mjs').ServerState | { current: () => import('../kernel/policy/tool-registry.mjs').ServerState,
 *   notes: () => object }} options.state The allow-list the server serves, or why it serves none; or the config
 *   generations, which give each call the state in force when it arrives and the notes its result carries.
 * @param {{ name: string, version: string }} [options.serverInfo]
 * @param {(line: string) => void} [options.log] Where an unexpected error is reported; never stdout.
 * @param {{ monotonic: () => number }} [options.clock] Stamps each tools/call when it arrives: its budget starts there.
 * @param {SkillCatalog} [options.skills] The skill files served as skill:// resources.
 * @param {{ record: (fields: object) => void }} [options.stats] Hears one record per tools/call; best effort.
 * @param {import('../kernel/policy/project-fence.mjs').ProjectInside} [options.fence] Checks the session's project
 *   directory, on each call, against an environment's allowedProjectRoots as the config in force resolved them; without
 *   it, such an environment refuses.
 * @param {object} [options.serverCopy] How the running server copy differs from the installed plugin; describe_environments reports it.
 */
export function createServer({ registry, state, serverInfo = { name: 'sql-server', version: '0.0.0' }, log = noop, clock, skills = NO_SKILLS, stats, fence, serverCopy }) {

  const source = typeof state.current === 'function' ? state : { current: () => state, notes: () => ({}) };
  /** The name a 2025-11-25 client gave in initialize; a 2026-07-28 request carries its own. */
  let initializedClient;

  /** The isError result for a failed call: a catalog code, the environment and a next step. */
  function failure(name, error, notes) {
    const refused = (message, refusal) => toolError(message, refusal === undefined ? undefined : { ...refusal, ...notes });
    if (error instanceof ToolInputError) {
      if (error.cause !== undefined) log(`sql-server: event=policy-check-failed tool=${name} error=${describeError(error.cause)}`);
      return refused(error.message, error.refusal);
    }
    const message = `the ${name} call failed: ${error instanceof Error ? error.message : String(error)}`;
    if (error instanceof OutcomeError) return refused(message, error.refusal);
    const code = Object.hasOwn(CATALOG, error?.outcome) ? error.outcome : 'internal';
    if (code === 'internal') log(`sql-server: event=internal-error tool=${name} error=${describeError(error)}`);
    const environment = typeof error?.environment === 'string' ? { environment: error.environment } : {};
    return refused(message, { code, ...environment, next: CATALOG[code] });
  }

  async function dispatch(method, params, { signal } = {}) {
    if (method === 'initialize') {
      initializedClient = clientName(params.clientInfo);
      return { protocolVersion: LEGACY_PROTOCOL_VERSION, capabilities: LEGACY_CAPABILITIES, serverInfo };
    }

    const meta = isObject(params._meta) ? params._meta : {};
    const modern = Object.hasOwn(meta, META_VERSION);
    if (modern) {
      if (meta[META_VERSION] !== PROTOCOL_VERSION) {
        throw new RpcError(ERROR_CODES.unsupportedProtocolVersion, 'Unsupported protocol version', {
          supported: SUPPORTED_VERSIONS,
          requested: meta[META_VERSION],
        });
      }
      if (!isObject(meta[META_CAPABILITIES])) {
        throw new RpcError(ERROR_CODES.invalidParams, `_meta is missing ${META_CAPABILITIES}`);
      }
    }
    const complete = (result) => (modern ? { resultType: 'complete', ...result, _meta: { [META_SERVER_INFO]: serverInfo } } : result);
    const cacheable = (result) => complete(modern ? { ...result, ...CACHE_HINTS } : result);
    const modernOnly = () => {
      if (!modern) throw new RpcError(ERROR_CODES.methodNotFound, `Method not found: ${method}`);
    };

    switch (method) {
      case 'server/discover':
        if (!modern) throw new RpcError(ERROR_CODES.invalidParams, `_meta is missing ${META_VERSION}`);
        return cacheable({ supportedVersions: SUPPORTED_VERSIONS, capabilities: CAPABILITIES });
      case 'ping':
        return complete({});
      case 'tools/list':
        return cacheable({ tools: registry.tools });
      case 'resources/list':
        return cacheable({ resources: skills.resources });
      case 'resources/templates/list':
        return cacheable({ resourceTemplates: [] });
      case 'resources/read': {
        const contents = skills.read(params.uri);
        if (contents === undefined) {
          throw new RpcError(modern ? ERROR_CODES.invalidParams : ERROR_CODES.resourceNotFound, 'Resource not found');
        }
        return cacheable({ contents: [contents] });
      }
      case 'skills/list':
        modernOnly();
        return cacheable({ skills: skills.skills });
      case 'skills/get': {
        modernOnly();
        const skill = skills.get(params.uri);
        if (skill === undefined) throw new RpcError(ERROR_CODES.invalidParams, 'Skill not found');
        return cacheable({ skill });
      }
      case 'tools/call': {
        const { name } = params;
        if (!registry.has(name)) {
          throw new RpcError(ERROR_CODES.invalidParams, `Unknown tool: ${String(name)}`);
        }
        const startedAt = clock?.monotonic();
        const served = source.current();
        try {
          const client = modern ? clientName(meta[META_CLIENT_INFO]) : initializedClient;
          const record = stats === undefined ? undefined : (fields) => stats.record(fields);
          const data = await registry.call(served, name, params.arguments, { signal, startedAt, client, clock, stats: record, fence, serverCopy });
          return complete(toolResult(withNotes(data, source.notes())));
        } catch (error) {
          if (error?.cancelled) throw error;
          return complete(failure(name, error, source.notes()));
        }
      }
      default:
        throw new RpcError(ERROR_CODES.methodNotFound, `Method not found: ${method}`);
    }
  }

  /**
   * The response to one message, or null for a notification or a cancelled call.
   *
   * @param {unknown} message
   * @param {{ signal?: AbortSignal }} [context] Aborted when the client cancels the request.
   */
  async function handle(message, context = {}) {
    if (!isObject(message) || message.jsonrpc !== '2.0' || typeof message.method !== 'string') {
      return errorResponse(isObject(message) && isId(message.id) ? message.id : null, ERROR_CODES.invalidRequest, 'Invalid Request');
    }
    if (!Object.hasOwn(message, 'id')) return null;
    if (!isId(message.id)) return errorResponse(null, ERROR_CODES.invalidRequest, 'Invalid Request: the id must be a string or an integer');
    const params = message.params ?? {};
    if (!isObject(params)) return errorResponse(message.id, ERROR_CODES.invalidParams, 'params must be an object');
    try {
      return { jsonrpc: '2.0', id: message.id, result: await dispatch(message.method, params, context) };
    } catch (error) {
      if (error?.cancelled) return null;
      if (error instanceof RpcError) return errorResponse(message.id, error.code, error.message, error.data);
      log(`sql-server: event=internal-error method=${JSON.stringify(message.method)} error=${describeError(error)}`);
      return errorResponse(message.id, ERROR_CODES.internal, 'Internal error');
    }
  }

  return { handle };
}

/** How long calls in flight at stdin's end may finish and answer before they are cancelled. */
const EOF_GRACE_MS = 1_000;

const isCancel = (message) => isObject(message) && message.method === 'notifications/cancelled' && !Object.hasOwn(message, 'id');

/** A copy of a JSON value with every string passed through redact. */
const mapStrings = (value, redact) => {
  if (typeof value === 'string') return redact(value);
  if (Array.isArray(value)) return value.map((item) => mapStrings(item, redact));
  return isObject(value) ? Object.fromEntries(Object.entries(value).map(([key, item]) => [key, mapStrings(item, redact)])) : value;
};

/**
 * A copy of a message with every string value passed through redact. Each string is redacted
 * whole and on its own, so the line written stays valid JSON whatever redact replaces. A tool
 * result's text is rebuilt from its scrubbed parts, so its JSON stays valid too: a success text
 * from its parsed value, each string of which (database data) takes redactValues only, and a
 * refusal text from its scrubbed structuredContent.
 *
 * @param {unknown} value
 * @param {{ redact: (text: string) => string, redactValues: (text: string) => string }} redactor
 */
function scrubStrings(value, redactor) {
  if (typeof value === 'string') return redactor.redact(value);
  if (Array.isArray(value)) return value.map((item) => scrubStrings(item, redactor));
  if (!isObject(value)) return value;
  const scrubbed = Object.fromEntries(Object.entries(value).map(([key, item]) => [key, key === 'content' ? undefined : scrubStrings(item, redactor)]));
  if (Object.hasOwn(value, 'content')) scrubbed.content = scrubContent(value, scrubbed, redactor);
  return scrubbed;
}

/** The scrubbed content; text that scrubbedResultText rebuilds is not redacted a second time. */
function scrubContent(value, scrubbed, redactor) {
  const text = scrubbedResultText(value, scrubbed, redactor);
  if (text === undefined) return scrubStrings(value.content, redactor);
  const [first, ...rest] = value.content;
  const content = scrubStrings([{ ...first, text: '' }, ...rest], redactor);
  content[0].text = text;
  return content;
}

/** The scrubbed text of a toolResult or toolError result, or undefined for any other value. */
function scrubbedResultText(value, scrubbed, redactor) {
  const text = value.content?.[0]?.text;
  if (typeof text !== 'string') return undefined;
  if (Object.is(value.isError, false) && !Object.hasOwn(value, 'structuredContent')) {
    try {
      return JSON.stringify(mapStrings(JSON.parse(text), redactor.redactValues));
    } catch {
      return undefined;
    }
  }
  if (!Object.is(value.isError, true) || !isObject(value.structuredContent)) return undefined;
  const { message, ...fields } = value.structuredContent;
  if (text !== `${message}\n${JSON.stringify(fields)}`) return undefined;
  const { message: scrubbedMessage, ...scrubbedFields } = scrubbed.structuredContent;
  return `${scrubbedMessage}\n${JSON.stringify(scrubbedFields)}`;
}

/**
 * Serves newline-delimited JSON-RPC. With redact, every string of every message is redacted
 * before the message is written, except the data of a tool success result, which takes
 * redactValues (redact when omitted). A tools/call in flight is cancelled by
 * notifications/cancelled naming its raw id (no _meta needed), and its response is never
 * written. At stdin's end the calls in flight get EOF_GRACE_MS to answer, then are cancelled.
 */
export function serveStdio(server, { input = process.stdin, output = process.stdout, redact, redactValues = redact } = {}) {
  const redactor = { redact, redactValues };
  const write = (message) => output.write(`${JSON.stringify(redact === undefined ? message : scrubStrings(message, redactor))}\n`);
  const lines = createInterface({ input, crlfDelay: Infinity });
  output.on('error', () => lines.close());
  const inFlight = new Set();
  const calls = new Map();
  lines.on('line', (line) => {
    if (line.trim() === '') return;
    let message;
    try {
      message = JSON.parse(line);
    } catch {
      write(errorResponse(null, ERROR_CODES.parse, 'Parse error'));
      return;
    }
    if (isCancel(message)) {
      const requestId = isObject(message.params) ? message.params.requestId : undefined;
      const call = isId(requestId) ? calls.get(requestId) : undefined;
      if (call !== undefined) {
        call.cancelled = true;
        call.controller.abort();
      }
      return;
    }
    let call;
    if (isObject(message) && message.method === 'tools/call' && isId(message.id) && !calls.has(message.id)) {
      call = { controller: new AbortController(), cancelled: false };
      calls.set(message.id, call);
    }
    const task = server
      .handle(message, { signal: call?.controller.signal })
      .then((response) => {
        if (response && !call?.cancelled && !output.destroyed) write(response);
      })
      .finally(() => {
        inFlight.delete(task);
        if (call !== undefined) calls.delete(message.id);
      });
    inFlight.add(task);
  });
  return new Promise((resolve) => {
    lines.once('close', () => {
      const grace = setTimeout(() => {
        for (const call of calls.values()) call.controller.abort();
      }, EOF_GRACE_MS);
      Promise.allSettled([...inFlight]).then(() => {
        clearTimeout(grace);
        resolve();
      });
    });
  });
}
