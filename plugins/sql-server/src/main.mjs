import { readFileSync } from 'node:fs';
import { systemClock } from './adapters/clock/system.mjs';
import { loadConfig } from './adapters/config/file.mjs';
import { createTediousDriver, tediousDriver } from './adapters/driver/tedious.mjs';
import { createEntraDefaultIdentity } from './adapters/identity/entra-default.mjs';
import { createSqlLoginIdentity } from './adapters/identity/sql-login.mjs';
import { createEnvSecretProvider } from './adapters/secret/env.mjs';
import { DESCRIBE_ENVIRONMENTS, DISCOVERY_TOOLS, discoveryOperations } from './features/discovery/tools.mjs';
import { READ_TOOLS, readOperations } from './features/read/tools.mjs';
import { WRITE_TOOLS, writeOperations } from './features/write/tools.mjs';
import { ConfigError } from './kernel/config/model.mjs';
import { bindAllowList, processLimits } from './kernel/config/registration.mjs';
import { createToolRegistry } from './kernel/policy/tool-registry.mjs';
import { PORTS } from './kernel/ports/ports.mjs';
import { createPoolRegistry } from './kernel/session/pool-registry.mjs';
import { createSession, formatEvent } from './kernel/session/session.mjs';
import { UsageError, parseRegistrationArgs } from './mcp/launch-args.mjs';
import { createServer as createMcpServer, serveStdio } from './mcp/server.mjs';

const { version } = JSON.parse(readFileSync(new URL('../.claude-plugin/plugin.json', import.meta.url), 'utf8'));

function conforming(port, adapter) {
  for (const method of PORTS[port]) {
    if (typeof adapter[method] !== 'function') throw new TypeError(`the ${port} adapter has no ${method} method`);
  }
  return adapter;
}

const SECRET_PROVIDERS = Object.freeze({ env: createEnvSecretProvider });
const IDENTITY_PROVIDERS = Object.freeze({ 'sql-login': createSqlLoginIdentity, 'entra-default': createEntraDefaultIdentity });

const TOOL_REGISTRY = createToolRegistry([DESCRIBE_ENVIRONMENTS, ...READ_TOOLS, ...DISCOVERY_TOOLS, ...WRITE_TOOLS]);

/** @param {Omit<Parameters<typeof createMcpServer>[0], 'registry'>} options */
export const createServer = (options) => createMcpServer({ registry: TOOL_REGISTRY, ...options });

/** The one stderr line for a fault no handler caught: its class and frames, never text from outside plugin code. */
export const fatalLine = (event, error) => formatEvent({ event, error });

/**
 * @param {import('./kernel/config/registration.mjs').BoundEnvironment} registration
 * @param {object} [options]
 * @param {{ Connection: Function, Request: Function, TYPES: object }} [options.driver] tedious, or a tedious-shaped fake; loaded on first connect when omitted.
 * @param {import('./kernel/ports/ports.mjs').Driver} [options.driverAdapter] A Driver port adapter, in place of driver.
 * @param {(clientId?: string) => object | Promise<object>} [options.createCredential] The TokenCredential for entra-default.
 * @param {Record<string, string | undefined>} [options.env] Where sql-login reads its named variables.
 * @param {number} [options.maxConnections]
 * @param {number} [options.idleTimeoutMs]
 * @param {ReturnType<typeof createPoolRegistry>} [options.registry] The process's pools; a private one when omitted.
 * @param {'read' | 'write'} [options.role]
 * @param {import('./kernel/ports/ports.mjs').Clock} [options.clock]
 * @param {(line: string) => void} [options.log]
 * @returns {import('./kernel/policy/tool-registry.mjs').Executor}
 */
export function createTediousExecutor(
  registration,
  { driver, driverAdapter, createCredential, env = process.env, maxConnections, idleTimeoutMs, registry, role = 'read', clock = systemClock, log = () => {} } = {},
) {
  const secrets = conforming('secret', SECRET_PROVIDERS.env(env));
  const identity = conforming('identity', IDENTITY_PROVIDERS[registration.auth.type]({ secrets, createCredential }));
  const port = conforming('driver', driverAdapter ?? (driver ? createTediousDriver({ load: () => driver }) : tediousDriver));
  conforming('clock', clock);
  const pools = registry ?? createPoolRegistry({ driver: port, clock, log: (fields) => log(formatEvent(fields)) });
  const session = createSession(registration, { registry: pools, identity, clock, role, log, maxConnections, idleTimeoutMs });
  return {
    ...readOperations(session),
    ...discoveryOperations(session),
    ...writeOperations(session),
    close: registry === undefined ? () => pools.close() : async () => {},
  };
}

/**
 * @param {object} [options]
 * @param {import('./kernel/ports/ports.mjs').Driver} [options.driver] The Driver port adapter every environment's pools open through.
 * @param {import('./kernel/ports/ports.mjs').Clock} [options.clock]
 * @param {Record<string, string | undefined>} [options.env]
 * @param {(clientId?: string) => object | Promise<object>} [options.createCredential]
 * @param {(binding: object, options: { registry: object, role: 'read' | 'write' }) => object} [options.createExecutor]
 */
export async function main({
  argv = process.argv.slice(2),
  createExecutor,
  driver = tediousDriver,
  clock = systemClock,
  env = process.env,
  createCredential,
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
  const writeLine = (line) => stderr.write(`${line}\n`);
  const makeExecutor =
    createExecutor ??
    ((binding, options) => createTediousExecutor(binding, { ...options, driverAdapter: driver, clock, env, createCredential, log: writeLine }));
  let registry;
  const state = serve(launch, {
    createExecutor: makeExecutor,
    projectDir,
    makeRegistry: (limits) => {
      registry = createPoolRegistry({ driver: conforming('driver', driver), clock: conforming('clock', clock), limits, log: (fields) => writeLine(formatEvent(fields)) });
      return registry;
    },
  });
  if (state.failure !== undefined) writeLine(`sql-server: ${state.failure}`);
  const server = createServer({ state, serverInfo: { name: 'sql-server', version }, log: writeLine, clock });
  try {
    await serveStdio(server, { input, output });
  } finally {
    await Promise.all([...state.environments.values()].flatMap(({ executor, writeExecutor }) => [executor.close?.(), writeExecutor?.close?.()]));
    await registry?.close();
  }
  return 0;
}

const firstProblem = (message) => {
  const [head, next] = message.split('\n');
  return next === undefined ? head : `${head} ${next}`;
};

/**
 * The allow-list a registration serves: each launch environment with its executors over one
 * PoolRegistry, or, when the config cannot be loaded or bound, no environment and the reason.
 *
 * @returns {import('./kernel/policy/tool-registry.mjs').ServerState}
 */
function serve({ configPath, environments, write }, { createExecutor, projectDir, makeRegistry }) {
  let bound;
  let config;
  try {
    config = loadConfig(configPath, { projectDir });
    bound = bindAllowList(config, environments, { write });
  } catch (error) {
    if (!(error instanceof ConfigError)) throw error;
    return { failure: `no environment is served: the config ${configPath} is not in force: ${firstProblem(error.message)}`, environments: new Map() };
  }
  const registry = makeRegistry(processLimits(config));
  const served = new Map();
  for (const [name, binding] of bound) {
    const executor = createExecutor(binding, { registry, role: 'read' });
    const writeExecutor = binding.write ? createExecutor({ ...binding, auth: binding.write.auth }, { registry, role: 'write' }) : undefined;
    served.set(name, { binding, executor, writeExecutor });
  }
  return { write, environments: served };
}
