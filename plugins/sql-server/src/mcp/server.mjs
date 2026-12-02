import { createInterface } from 'node:readline';
import { ToolInputError } from '../kernel/policy/refusals.mjs';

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

/**
 * Claude Code hands the model only an error result's text, trimmed to its head and tail when long,
 * so a refusal's fields close the text as one JSON line: https://code.claude.com/docs/en/mcp#mcp-output-limits-and-warnings
 */
const toolError = (message, refusal) => ({
  content: [{ type: 'text', text: refusal === undefined ? message : `${message}\n${JSON.stringify(refusal)}` }],
  ...(refusal === undefined ? {} : { structuredContent: { ...refusal, message } }),
  isError: true,
});

/**
 * @param {object} options
 * @param {ReturnType<typeof import('../kernel/policy/tool-registry.mjs').createToolRegistry>} options.registry
 * @param {import('../kernel/policy/tool-registry.mjs').ServerState} options.state The allow-list the server serves, or why it serves none.
 * @param {{ name: string, version: string }} [options.serverInfo]
 * @param {(line: string) => void} [options.log] Where an unexpected error is reported; never stdout.
 * @param {SkillCatalog} [options.skills] The skill files served as skill:// resources.
 */
export function createServer({ registry, state, serverInfo = { name: 'sql-server', version: '0.0.0' }, log = () => {}, skills = NO_SKILLS }) {

  async function dispatch(method, params) {
    if (method === 'initialize') {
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
        try {
          return complete(toolResult(await registry.call(state, name, params.arguments)));
        } catch (error) {
          if (error instanceof ToolInputError) {
            if (error.cause !== undefined) log(`sql-server: the ${name} policy check failed: ${error.cause instanceof Error ? error.cause.stack : String(error.cause)}`);
            return complete(toolError(error.message, error.refusal));
          }
          return complete(toolError(`the ${name} call failed: ${error instanceof Error ? error.message : String(error)}`));
        }
      }
      default:
        throw new RpcError(ERROR_CODES.methodNotFound, `Method not found: ${method}`);
    }
  }

  async function handle(message) {
    if (!isObject(message) || message.jsonrpc !== '2.0' || typeof message.method !== 'string') {
      return errorResponse(isObject(message) && isId(message.id) ? message.id : null, ERROR_CODES.invalidRequest, 'Invalid Request');
    }
    if (!Object.hasOwn(message, 'id')) return null;
    if (!isId(message.id)) return errorResponse(null, ERROR_CODES.invalidRequest, 'Invalid Request: the id must be a string or an integer');
    const params = message.params ?? {};
    if (!isObject(params)) return errorResponse(message.id, ERROR_CODES.invalidParams, 'params must be an object');
    try {
      return { jsonrpc: '2.0', id: message.id, result: await dispatch(message.method, params) };
    } catch (error) {
      if (error instanceof RpcError) return errorResponse(message.id, error.code, error.message, error.data);
      log(`sql-server: ${message.method} failed: ${error instanceof Error ? error.stack : String(error)}`);
      return errorResponse(message.id, ERROR_CODES.internal, 'Internal error');
    }
  }

  return { handle };
}

export function serveStdio(server, { input = process.stdin, output = process.stdout } = {}) {
  const write = (message) => output.write(`${JSON.stringify(message)}\n`);
  const lines = createInterface({ input, crlfDelay: Infinity });
  output.on('error', () => lines.close());
  const inFlight = new Set();
  lines.on('line', (line) => {
    if (line.trim() === '') return;
    let message;
    try {
      message = JSON.parse(line);
    } catch {
      write(errorResponse(null, ERROR_CODES.parse, 'Parse error'));
      return;
    }
    const task = server
      .handle(message)
      .then((response) => {
        if (response && !output.destroyed) write(response);
      })
      .finally(() => inFlight.delete(task));
    inFlight.add(task);
  });
  return new Promise((resolve) => {
    lines.once('close', () => {
      Promise.allSettled([...inFlight]).then(() => resolve());
    });
  });
}
