import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { systemClock } from './adapters/clock/system.mjs';
import { loadConfig } from './adapters/config/file.mjs';
import { tediousDriver } from './adapters/driver/tedious.mjs';
import { createEntraDefaultIdentity } from './adapters/identity/entra-default.mjs';
import { createSqlLoginIdentity } from './adapters/identity/sql-login.mjs';
import { createEnvSecretProvider } from './adapters/secret/env.mjs';
import { DESCRIBE_ENVIRONMENTS, DISCOVERY_TOOLS, discoveryOperations } from './features/discovery/tools.mjs';
import { READ_TOOLS, readOperations } from './features/read/tools.mjs';
import { loadSkillCatalog } from './features/skills/catalog.mjs';
import { WRITE_TOOLS, writeOperations } from './features/write/tools.mjs';
import { ConfigError } from './kernel/config/model.mjs';
import { bindAllowList } from './kernel/config/registration.mjs';
import { createToolRegistry } from './kernel/policy/tool-registry.mjs';
import { PORTS } from './kernel/ports/ports.mjs';
import { createSession } from './kernel/session/session.mjs';
import { UsageError, parseRegistrationArgs } from './mcp/launch-args.mjs';
import { createServer as createMcpServer, serveStdio } from './mcp/server.mjs';

const { version } = JSON.parse(readFileSync(new URL('../.claude-plugin/plugin.json', import.meta.url), 'utf8'));

function conforming(port, adapter) {
  for (const method of PORTS[port]) {
    if (typeof adapter[method] !== 'function') throw new TypeError(`the ${port} adapter has no ${method} method`);
  }
  return adapter;
}

const DRIVERS = Object.freeze({ tedious: tediousDriver });
const SECRET_PROVIDERS = Object.freeze({ env: createEnvSecretProvider });
const IDENTITY_PROVIDERS = Object.freeze({ 'sql-login': createSqlLoginIdentity, 'entra-default': createEntraDefaultIdentity });

const TOOL_REGISTRY = createToolRegistry([DESCRIBE_ENVIRONMENTS, ...READ_TOOLS, ...DISCOVERY_TOOLS, ...WRITE_TOOLS]);

/** @param {Omit<Parameters<typeof createMcpServer>[0], 'registry'>} options */
export const createServer = (options) => createMcpServer({ registry: TOOL_REGISTRY, ...options });

/**
 * @param {import('./kernel/config/registration.mjs').BoundEnvironment} registration
 * @param {object} [options]
 * @param {{ Connection: Function, Request: Function, TYPES: object }} [options.driver] tedious, or a fake; loaded on first connect when omitted.
 * @param {(clientId?: string) => object | Promise<object>} [options.createCredential] The TokenCredential for entra-default.
 * @param {Record<string, string | undefined>} [options.env] Where sql-login reads its named variables.
 * @param {number} [options.maxConnections]
 * @param {number} [options.idleTimeoutMs]
 * @returns {import('./kernel/policy/tool-registry.mjs').Executor}
 */
export function createTediousExecutor(registration, { driver, createCredential, env = process.env, maxConnections, idleTimeoutMs } = {}) {
  const secrets = conforming('secret', SECRET_PROVIDERS.env(env));
  const identity = conforming('identity', IDENTITY_PROVIDERS[registration.auth.type]({ secrets, createCredential }));
  const session = createSession(registration, {
    driver: conforming('driver', driver ? { load: () => Promise.resolve(driver) } : DRIVERS.tedious),
    identity,
    clock: conforming('clock', systemClock),
    maxConnections,
    idleTimeoutMs,
  });
  return { ...readOperations(session), ...discoveryOperations(session), ...writeOperations(session), close: session.close };
}

export async function main({
  argv = process.argv.slice(2),
  createExecutor = createTediousExecutor,
  input = process.stdin,
  output = process.stdout,
  stderr = process.stderr,
  projectDir = process.cwd(),
} = {}) {
  let launch;
  try {
    launch = parseRegistrationArgs(argv);
  } catch (error) {
    if (error instanceof UsageError) {
      stderr.write(`sql-server: ${error.message}\n`);
      return 2;
    }
    throw error;
  }
  const state = serve(launch, { createExecutor, projectDir });
  if (state.failure !== undefined) stderr.write(`sql-server: ${state.failure}\n`);
  const log = (line) => stderr.write(`${line}\n`);
  const skills = loadSkillCatalog(fileURLToPath(new URL('../skills/', import.meta.url)), { log });
  const server = createServer({ state, serverInfo: { name: 'sql-server', version }, log, skills });
  try {
    await serveStdio(server, { input, output });
  } finally {
    await Promise.all([...state.environments.values()].flatMap(({ executor, writeExecutor }) => [executor.close?.(), writeExecutor?.close?.()]));
  }
  return 0;
}

const firstProblem = (message) => {
  const [head, next] = message.split('\n');
  return next === undefined ? head : `${head} ${next}`;
};

/**
 * The allow-list a registration serves: each launch environment with its executors,
 * or, when the config cannot be loaded or bound, no environment and the reason.
 *
 * @returns {import('./kernel/policy/tool-registry.mjs').ServerState}
 */
function serve({ configPath, environments, write }, { createExecutor, projectDir }) {
  let bound;
  try {
    bound = bindAllowList(loadConfig(configPath, { projectDir }), environments, { write });
  } catch (error) {
    if (!(error instanceof ConfigError)) throw error;
    return { failure: `no environment is served: the config ${configPath} is not in force: ${firstProblem(error.message)}`, environments: new Map() };
  }
  const served = new Map();
  for (const [name, binding] of bound) {
    const executor = createExecutor(binding);
    const writeExecutor = binding.write ? createExecutor({ ...binding, auth: binding.write.auth }) : undefined;
    served.set(name, { binding, executor, writeExecutor });
  }
  return { write, environments: served };
}
