import { createInterface } from 'node:readline';
import { CATALOG, OutcomeError } from '../kernel/policy/outcomes.mjs';
import { ToolInputError } from '../kernel/policy/refusals.mjs';
import { describeError } from '../kernel/session/session.mjs';

export const PROTOCOL_VERSION = '2026-07-28';
export const LEGACY_PROTOCOL_VERSION = '2025-11-25';
const SUPPORTED_VERSIONS = Object.freeze([PROTOCOL_VERSION, LEGACY_PROTOCOL_VERSION]);

const CAPABILITIES = Object.freeze({ tools: Object.freeze({ listChanged: false }) });

const META_VERSION = 'io.modelcontextprotocol/protocolVersion';
const META_CAPABILITIES = 'io.modelcontextprotocol/clientCapabilities';
const META_SERVER_INFO = 'io.modelcontextprotocol/serverInfo';

export const ERROR_CODES = Object.freeze({
  parse: -32700,
  invalidRequest: -32600,
  methodNotFound: -32601,
  invalidParams: -32602,
  internal: -32603,
  unsupportedProtocolVersion: -32022,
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

function toolResult(data) {
  const result = { content: [{ type: 'text', text: JSON.stringify(data) ?? 'null' }], isError: false };
  if (isObject(data)) result.structuredContent = data;
  return result;
}

const toolError = (message, refusal) => ({
  content: [{ type: 'text', text: message }],
  ...(refusal === undefined ? {} : { structuredContent: refusal }),
  isError: true,
});

/**
 * @param {object} options
 * @param {ReturnType<typeof import('../kernel/policy/tool-registry.mjs').createToolRegistry>} options.registry
 * @param {import('../kernel/policy/tool-registry.mjs').ServerState} options.state The allow-list the server serves, or why it serves none.
 * @param {{ name: string, version: string }} [options.serverInfo]
 * @param {(line: string) => void} [options.log] Where an unexpected error is reported; never stdout.
 * @param {{ monotonic: () => number }} [options.clock] Stamps each tools/call when it arrives: its budget starts there.
 */
export function createServer({ registry, state, serverInfo = { name: 'sql-server', version: '0.0.0' }, log = () => {}, clock }) {

  /** The isError result for a failed call: a catalog code, the environment and a next step, except a write's post-send error. */
  function failure(name, error) {
    if (error instanceof ToolInputError) {
      if (error.cause !== undefined) log(`sql-server: event=policy-check-failed tool=${name} error=${describeError(error.cause)}`);
      return toolError(error.message, { ...error.refusal, message: error.message });
    }
    const message = `the ${name} call failed: ${error instanceof Error ? error.message : String(error)}`;
    if (error instanceof OutcomeError) return toolError(message, { ...error.refusal, message });
    if (error?.outcomePending === true) return toolError(message);
    const code = Object.hasOwn(CATALOG, error?.outcome) ? error.outcome : 'internal';
    if (code === 'internal') log(`sql-server: event=internal-error tool=${name} error=${describeError(error)}`);
    const environment = typeof error?.environment === 'string' ? { environment: error.environment } : {};
    return toolError(message, { code, ...environment, next: CATALOG[code], message });
  }

  async function dispatch(method, params, { signal } = {}) {
    if (method === 'initialize') {
      const requested = params.protocolVersion;
      return {
        protocolVersion: SUPPORTED_VERSIONS.includes(requested) && requested !== PROTOCOL_VERSION ? requested : LEGACY_PROTOCOL_VERSION,
        capabilities: CAPABILITIES,
        serverInfo,
      };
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

    switch (method) {
      case 'server/discover':
        if (!modern) throw new RpcError(ERROR_CODES.invalidParams, `_meta is missing ${META_VERSION}`);
        return complete({ supportedVersions: SUPPORTED_VERSIONS, capabilities: CAPABILITIES });
      case 'ping':
        return complete({});
      case 'tools/list':
        return complete({ tools: registry.tools });
      case 'tools/call': {
        const { name } = params;
        if (!registry.has(name)) {
          throw new RpcError(ERROR_CODES.invalidParams, `Unknown tool: ${String(name)}`);
        }
        const startedAt = clock?.monotonic();
        try {
          return complete(toolResult(await registry.call(state, name, params.arguments, { signal, startedAt })));
        } catch (error) {
          if (error?.cancelled === true) throw error;
          return complete(failure(name, error));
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
      if (error?.cancelled === true) return null;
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

/**
 * A copy of a message with every string value passed through redact. Each string is redacted
 * whole and on its own, so the line written stays valid JSON whatever redact replaces. A text
 * block that is the JSON of its result's structuredContent is rebuilt from the scrubbed object,
 * so it stays valid JSON too.
 */
function scrubStrings(value, redact) {
  if (typeof value === 'string') return redact(value);
  if (Array.isArray(value)) return value.map((item) => scrubStrings(item, redact));
  if (!isObject(value)) return value;
  const scrubbed = Object.fromEntries(Object.entries(value).map(([key, item]) => [key, scrubStrings(item, redact)]));
  return isObject(value.structuredContent) && value.content?.[0]?.text === JSON.stringify(value.structuredContent)
    ? { ...scrubbed, content: [{ ...scrubbed.content[0], text: JSON.stringify(scrubbed.structuredContent) }, ...scrubbed.content.slice(1)] }
    : scrubbed;
}

/**
 * Serves newline-delimited JSON-RPC. With redact, every string of every message is redacted
 * before the message is written. A tools/call in flight is cancelled by
 * notifications/cancelled naming its raw id (no _meta needed), and its response is never
 * written. At stdin's end the calls in flight get EOF_GRACE_MS to answer, then are cancelled.
 */
export function serveStdio(server, { input = process.stdin, output = process.stdout, redact } = {}) {
  const write = (message) => output.write(`${JSON.stringify(redact === undefined ? message : scrubStrings(message, redact))}\n`);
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
