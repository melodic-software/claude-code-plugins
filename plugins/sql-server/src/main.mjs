import { readFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { isAbsolute, join } from 'node:path';
import { systemClock } from './adapters/clock/system.mjs';
import { loadConfig } from './adapters/config/file.mjs';
import { createTediousDriver, tediousDriver } from './adapters/driver/tedious.mjs';
import { createEntraDefaultIdentity } from './adapters/identity/entra-default.mjs';
import { createSqlLoginIdentity } from './adapters/identity/sql-login.mjs';
import { createSecretCache } from './adapters/secret/cache.mjs';
import { createCommandSecretProvider } from './adapters/secret/command.mjs';
import { createEnvSecretProvider } from './adapters/secret/env.mjs';
import { createWindowsAcl } from './adapters/secret/windows-acl.mjs';
import { DESCRIBE_ENVIRONMENTS, DISCOVERY_TOOLS, discoveryOperations } from './features/discovery/tools.mjs';
import { READ_TOOLS, readOperations } from './features/read/tools.mjs';
import { WRITE_TOOLS, writeOperations } from './features/write/tools.mjs';
import { SECRET_CACHE_ACL_TIMEOUT_MS, SECRET_COMMAND_MAX_STDOUT_BYTES, SECRET_COMMAND_TIMEOUT_MS } from './kernel/config/defaults.mjs';
import { ConfigError } from './kernel/config/model.mjs';
import { bindAllowList, processLimits } from './kernel/config/registration.mjs';
import { createRedactor } from './kernel/policy/redactor.mjs';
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

/**
 * Where last-known-good values live: under the --data-dir launch argument, else under
 * CLAUDE_PLUGIN_DATA, or nowhere when neither names an absolute directory.
 */
const secretCacheDir = (dataDir, env) => {
  const data = dataDir ?? env.CLAUDE_PLUGIN_DATA;
  return typeof data === 'string' && isAbsolute(data) ? join(data, 'last-known-good') : undefined;
};

/**
 * The process's one SecretProvider: env refs read the environment, and command refs go to one
 * command provider per distinct timeout, stdout cap, listed names and cache age, built on first
 * use, so a reference's value is fetched once per process however many executors use it.
 *
 * @param {{ env?: Record<string, string | undefined>, clock?: import('./kernel/ports/ports.mjs').Clock, cwd?: string,
 *   platform?: string, dataDir?: string, onCacheOff?: () => void }} [options]
 *   cwd: where helpers run, a directory outside any project. dataDir: the --data-dir launch
 *   argument. onCacheOff: told once when a reference asks for the cache and no data directory is known.
 */
export function createSecretProviders({ env = process.env, clock = systemClock, cwd = tmpdir(), platform = process.platform, dataDir, onCacheOff = () => {} } = {}) {
  const byEnv = createEnvSecretProvider(env);
  const commands = new Map();
  const cacheDir = secretCacheDir(dataDir, env);
  let acl;
  let toldCacheOff = false;
  const cacheFor = (maxAgeMs) => {
    if (cacheDir === undefined) return undefined;
    if (platform === 'win32') acl ??= createWindowsAcl({ env, timeoutMs: SECRET_CACHE_ACL_TIMEOUT_MS });
    return createSecretCache({ dir: cacheDir, platform, acl, maxAgeMs });
  };
  const commandFor = (ref) => {
    if (ref.cacheLastKnownGood === true && cacheDir === undefined && !toldCacheOff) {
      toldCacheOff = true;
      onCacheOff();
    }
    const settings = {
      timeoutMs: ref.timeoutMs ?? SECRET_COMMAND_TIMEOUT_MS,
      maxStdoutBytes: ref.maxStdoutBytes ?? SECRET_COMMAND_MAX_STDOUT_BYTES,
      allowedEnv: [...(ref.allowedEnv ?? [])].sort(),
    };
    const id = JSON.stringify([settings, ref.maxAgeMs ?? null]);
    if (!commands.has(id)) commands.set(id, createCommandSecretProvider({ ...settings, env, cwd, clock, platform, cache: cacheFor(ref.maxAgeMs) }));
    return commands.get(id);
  };
  const providerFor = (ref) => (Array.isArray(ref?.command) ? commandFor(ref) : byEnv);
  return conforming('secret', {
    resolve: (ref, options) => providerFor(ref).resolve(ref, options),
    describe: (ref) => providerFor(ref).describe(ref),
    /** Drops the remembered value at key, so the next resolve fetches it again. */
    invalidate(key) {
      for (const provider of commands.values()) provider.invalidate(key);
    },
    /** Ends every helper still running. */
    close: () => Promise.all([...commands.values()].map((provider) => provider.close())).then(() => undefined),
  });
}

/**
 * One identity provider per auth type for the process.
 *
 * @param {{ secrets: ReturnType<typeof createSecretProviders>, createCredential?: (clientId?: string, tenantId?: string) => object | Promise<object>, register?: (value: string) => void }} options
 *   register: hears each resolved password, for the redactor.
 */
export const createIdentityProviders = ({ secrets, createCredential, register }) =>
  Object.freeze({
    'sql-login': conforming('identity', createSqlLoginIdentity({ secrets, register })),
    'entra-default': conforming('identity', createEntraDefaultIdentity({ createCredential })),
  });

/** The process's one redactor: every password any main() resolves, for every sink, fatal lines included. */
const REDACTOR = createRedactor();

const TOOL_REGISTRY = createToolRegistry([DESCRIBE_ENVIRONMENTS, ...READ_TOOLS, ...DISCOVERY_TOOLS, ...WRITE_TOOLS]);

/** @param {Omit<Parameters<typeof createMcpServer>[0], 'registry'>} options */
export const createServer = (options) => createMcpServer({ registry: TOOL_REGISTRY, ...options });

/** The one stderr line for a fault no handler caught: its class and frames, never text from outside plugin code. */
export const fatalLine = (event, error) => REDACTOR.redact(formatEvent({ event, error }));

/**
 * @param {import('./kernel/config/registration.mjs').BoundEnvironment} registration
 * @param {object} [options]
 * @param {{ Connection: Function, Request: Function, TYPES: object }} [options.driver] tedious, or a tedious-shaped fake; loaded on first connect when omitted.
 * @param {import('./kernel/ports/ports.mjs').Driver} [options.driverAdapter] A Driver port adapter, in place of driver.
 * @param {(clientId?: string) => object | Promise<object>} [options.createCredential] The TokenCredential for entra-default.
 * @param {Record<string, string | undefined>} [options.env] Where sql-login reads its named variables.
 * @param {ReturnType<typeof createIdentityProviders>} [options.identities] The process's identity providers; private ones over env when omitted.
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
  { driver, driverAdapter, createCredential, env = process.env, identities, maxConnections, idleTimeoutMs, registry, role = 'read', clock = systemClock, log = () => {} } = {},
) {
  const providers = identities ?? createIdentityProviders({ secrets: createSecretProviders({ env, clock }), createCredential });
  const identity = conforming('identity', providers[registration.auth.type]);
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
  const redactor = REDACTOR;
  const writeLine = (line) => stderr.write(`${redactor.redact(line)}\n`);
  const secrets = createSecretProviders({
    env,
    clock,
    dataDir: launch.dataDir,
    onCacheOff: () => writeLine(formatEvent({ event: 'last-known-good-off', reason: 'no --data-dir, and CLAUDE_PLUGIN_DATA is not set to an absolute path' })),
  });
  const identities = createIdentityProviders({ secrets, createCredential, register: redactor.register });
  const makeExecutor =
    createExecutor ??
    ((binding, options) => createTediousExecutor(binding, { ...options, driverAdapter: driver, clock, identities, log: writeLine }));
  let registry;
  let state;
  /** A refused sign-in drops the principal's remembered command values; a retry is worth it only then. */
  const onLoginFailure = ({ environment, role }) => {
    const binding = state?.environments.get(environment)?.binding;
    const auth = role === 'write' ? binding?.write?.auth : binding?.auth;
    return auth !== undefined && identities[auth.type]?.invalidate?.(environment, auth, { role }) === true;
  };
  state = serve(launch, {
    createExecutor: makeExecutor,
    projectDir,
    makeRegistry: (limits) => {
      registry = createPoolRegistry({
        driver: conforming('driver', driver),
        clock: conforming('clock', clock),
        limits,
        onLoginFailure,
        log: (fields) => writeLine(formatEvent(fields)),
      });
      return registry;
    },
  });
  if (state.failure !== undefined) writeLine(`sql-server: ${state.failure}`);
  const server = createServer({ state, serverInfo: { name: 'sql-server', version }, log: writeLine, clock });
  try {
    await serveStdio(server, { input, output, redact: redactor.redact });
  } finally {
    await Promise.all([...state.environments.values()].flatMap(({ executor, writeExecutor }) => [executor.close?.(), writeExecutor?.close?.()]));
    await registry?.close();
    await secrets.close();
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
