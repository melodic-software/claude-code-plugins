import { readFileSync } from 'node:fs';
import { lstat, mkdtemp, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { isAbsolute, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { createJsonlAuditSink } from './adapters/audit/jsonl.mjs';
import { systemClock } from './adapters/clock/system.mjs';
import { createFileConfigSource, parseConfigBytes, projectDirOf, projectInsideRoots, resolveProjectRoot, writeReloadState } from './adapters/config/file.mjs';
import { createTediousDriver, tediousDriver } from './adapters/driver/tedious.mjs';
import { createEntraDefaultIdentity } from './adapters/identity/entra-default.mjs';
import { createSqlLoginIdentity } from './adapters/identity/sql-login.mjs';
import { serverCopyNotice } from './adapters/plugin/server-copy.mjs';
import { createSecretCache } from './adapters/secret/cache.mjs';
import { allowedEnvTag, createCommandSecretProvider } from './adapters/secret/command.mjs';
import { createEnvSecretProvider } from './adapters/secret/env.mjs';
import { createWindowsAcl } from './adapters/secret/windows-acl.mjs';
import { createJsonlStatsSink } from './adapters/stats/jsonl.mjs';
import { APPLY_CONFIG } from './features/config/tools.mjs';
import { DESCRIBE_ENVIRONMENTS, DISCOVERY_TOOLS, discoveryOperations } from './features/discovery/tools.mjs';
import { READ_TOOLS, readOperations } from './features/read/tools.mjs';
import { scriptOperations } from './features/scripts/runner.mjs';
import { SCRIPT_TOOLS } from './features/scripts/tools.mjs';
import { loadSkillCatalog } from './features/skills/catalog.mjs';
import { WRITE_TOOLS, previewOperations, writeOperations } from './features/write/tools.mjs';
import { SECRET_CACHE_ACL_TIMEOUT_MS, SECRET_COMMAND_MAX_STDOUT_BYTES, SECRET_COMMAND_TIMEOUT_MS } from './kernel/config/defaults.mjs';
import { approvalOptOutProblems, processLimits } from './kernel/config/registration.mjs';
import { createRedactor } from './kernel/policy/redactor.mjs';
import { createToolRegistry } from './kernel/policy/tool-registry.mjs';
import { PORTS } from './kernel/ports/ports.mjs';
import { createConfigGenerations } from './kernel/session/config-generation.mjs';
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
const pluginDataDir = (dataDir, env) => {
  const data = dataDir ?? env.CLAUDE_PLUGIN_DATA;
  return typeof data === 'string' && isAbsolute(data) ? data : undefined;
};
const secretCacheDir = (dataDir, env) => {
  const data = pluginDataDir(dataDir, env);
  return data === undefined ? undefined : join(data, 'last-known-good');
};

/**
 * The directory helpers run in: a new 0700 directory under the system temporary directory (never
 * the shared root itself, where other users can place files). Before each spawn, get re-checks it
 * (a directory, not a link, and on POSIX owned by this uid with mode 0700); when it is gone or
 * fails a check, a fresh one replaces it, so a directory another user swapped in is never used.
 * clear removes the current one. On Windows the temporary directory is the user's own, so only
 * the type checks apply.
 *
 * @param {{ fs?: { lstat: typeof lstat, mkdtemp: typeof mkdtemp, rm: typeof rm }, platform?: string, uid?: number, root?: string }} [options]
 */
export function createHelperDirectory({ fs = { lstat, mkdtemp, rm }, platform = process.platform, uid = process.getuid?.(), root = tmpdir() } = {}) {
  /** @type {string | undefined} */
  let current;
  let queue = Promise.resolve();
  const isPrivate = async (dir) => {
    let stat;
    try {
      stat = await fs.lstat(dir);
    } catch (error) {
      if (error?.code === 'ENOENT') return false;
      throw error;
    }
    if (!stat.isDirectory() || stat.isSymbolicLink()) return false;
    return platform === 'win32' || (stat.uid === uid && (stat.mode & 0o777) === 0o700);
  };
  const check = async () => {
    if (current !== undefined && (await isPrivate(current))) return current;
    current = undefined;
    const dir = await fs.mkdtemp(join(root, 'sql-server-helper-'));
    if (!(await isPrivate(dir))) throw new Error('the helper working directory is not private to this user');
    current = dir;
    return dir;
  };
  return {
    /** @returns {Promise<string>} */
    get() {
      const result = queue.then(check);
      queue = result.catch(() => {});
      return result;
    },
    async clear() {
      await queue;
      const dir = current;
      current = undefined;
      if (dir !== undefined) await fs.rm(dir, { recursive: true, force: true }).catch(() => {});
    },
  };
}

/**
 * The process's one SecretProvider: env refs read the environment, and command refs go to one
 * command provider per distinct timeout, stdout cap, listed names and cache age, built on first
 * use, so a reference's value is fetched once per process however many executors use it.
 *
 * @param {{ env?: Record<string, string | undefined>, clock?: import('./kernel/ports/ports.mjs').Clock, cwd?: string,
 *   platform?: string, helperDirectory?: ReturnType<typeof createHelperDirectory>, dataDir?: string, onCacheOff?: () => void,
 *   acl?: object, log?: (fields: object) => void }} [options]
 *   cwd: where helpers run; unset, a private directory made on first use and re-checked before each spawn.
 *   dataDir: the --data-dir launch argument. onCacheOff: told once when a reference asks for the cache and no
 *   data directory is known. acl: the Windows ACL helper; the system one when unset. log: hears cache events.
 */
export function createSecretProviders({
  env = process.env,
  clock = systemClock,
  cwd,
  platform = process.platform,
  helperDirectory = createHelperDirectory({ platform }),
  dataDir,
  onCacheOff = () => {},
  acl: windowsAcl,
  log = () => {},
} = {}) {
  const byEnv = createEnvSecretProvider(env);
  const commands = new Map();
  const privateHelperDir = () => helperDirectory.get();
  const cacheDir = secretCacheDir(dataDir, env);
  let acl;
  let toldCacheOff = false;
  /** One ACL helper whose directory protection runs once per path, however many caches share it. */
  const sharedAcl = () => {
    if (acl !== undefined) return acl;
    const base = windowsAcl ?? createWindowsAcl({ env, timeoutMs: SECRET_CACHE_ACL_TIMEOUT_MS });
    const protecting = new Map();
    const protectDirectory = (dir) => {
      if (!protecting.has(dir)) {
        protecting.set(dir, base.protectDirectory(dir).catch((error) => {
          protecting.delete(dir);
          throw error;
        }));
      }
      return protecting.get(dir);
    };
    acl = { ...base, protectDirectory };
    return acl;
  };
  const cacheFor = (maxAgeMs) => {
    if (cacheDir === undefined) return undefined;
    return createSecretCache({ dir: cacheDir, platform, acl: platform === 'win32' ? sharedAcl() : undefined, maxAgeMs });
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
    if (!commands.has(id)) commands.set(id, createCommandSecretProvider({ ...settings, env, cwd: cwd ?? privateHelperDir, clock, platform, cache: cacheFor(ref.maxAgeMs), log }));
    return commands.get(id);
  };
  const providerFor = (ref) => (Array.isArray(ref?.command) ? commandFor(ref) : byEnv);
  return conforming('secret', {
    /** A command ref's last-known-good key also carries its listed env names and a hash of their values. */
    resolve(ref, options) {
      if (!Array.isArray(ref?.command) || options?.cacheKey === undefined) return providerFor(ref).resolve(ref, options);
      const cacheKey = JSON.stringify([options.cacheKey, ...allowedEnvTag(env, ref.allowedEnv ?? [], platform)]);
      return providerFor(ref).resolve(ref, { ...options, cacheKey });
    },
    describe: (ref) => providerFor(ref).describe(ref),
    /** Drops the remembered value at key, so the next resolve fetches it again. */
    invalidate(key) {
      for (const provider of commands.values()) provider.invalidate(key);
    },
    /** Ends every helper still running, then removes the helpers' working directory. */
    async close() {
      await Promise.all([...commands.values()].map((provider) => provider.close()));
      await helperDirectory.clear();
    },
  });
}

/**
 * One identity provider per auth type for the process.
 *
 * @param {{ secrets: ReturnType<typeof createSecretProviders>, createCredential?: (clientId?: string, tenantId?: string) => object | Promise<object>, register?: (value: string) => void, warn?: (line: string) => void }} options
 *   register: hears each resolved password, for the redactor. warn: where a short-password warning goes.
 */
export const createIdentityProviders = ({ secrets, createCredential, register, warn }) =>
  Object.freeze({
    'sql-login': conforming('identity', createSqlLoginIdentity({ secrets, register, warn })),
    'entra-default': conforming('identity', createEntraDefaultIdentity({ createCredential })),
  });

/** The process's one redactor: every password any main() resolves, for every sink, fatal lines included. */
const REDACTOR = createRedactor();

const TOOL_ENTRIES = Object.freeze([DESCRIBE_ENVIRONMENTS, ...READ_TOOLS, ...DISCOVERY_TOOLS, ...WRITE_TOOLS, ...SCRIPT_TOOLS, APPLY_CONFIG]);
const TOOL_REGISTRY = createToolRegistry(TOOL_ENTRIES);

/**
 * The registration's tool registry: without the approval flag on write tools only for a valid
 * --no-approval, judged once on the config in force at start; each reason it is not valid is one
 * stderr line.
 *
 * @param {{ environments: string[], write: boolean, approvalOptOut?: boolean }} launch
 * @param {object | undefined} config The config in force at start.
 * @param {(line: string) => void} [writeLine]
 */
export function registryFor(launch, config, writeLine = () => {}) {
  if (!launch.approvalOptOut) return TOOL_REGISTRY;
  const problems = approvalOptOutProblems(config, launch.environments, { write: launch.write });
  for (const reason of problems) writeLine(formatEvent({ event: 'no-approval-not-valid', reason }));
  return problems.length === 0 ? createToolRegistry(TOOL_ENTRIES, { approvalOptOut: true }) : TOOL_REGISTRY;
}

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
    ...previewOperations(session),
    ...writeOperations(session),
    ...scriptOperations(session),
    close: registry === undefined ? () => pools.close() : async () => {},
  };
}

/**
 * @param {object} [options]
 * @param {import('./kernel/ports/ports.mjs').Driver} [options.driver] The Driver port adapter every environment's pools open through.
 * @param {import('./kernel/ports/ports.mjs').Clock} [options.clock]
 * @param {Record<string, string | undefined>} [options.env]
 * @param {(clientId?: string) => object | Promise<object>} [options.createCredential]
 * @param {(binding: object, options: { registry: object, role: 'read' | 'write', driverAdapter: object, clock: object, identities: object, log: (line: string) => void }) => object} [options.createExecutor]
 *   createTediousExecutor when omitted; each applied config replaces the last set of executors and closes it.
 * @param {import('./kernel/ports/ports.mjs').ConfigSource} [options.configSource] Where the config is read; the --config file when omitted.
 * @param {string} [options.projectDir] The project root: the config file, the audit directory and the stats directory may not lie inside it.
 * @param {{ protectDirectory: (dir: string) => Promise<void>, protectFile: (file: string) => Promise<void> }} [options.ownerOnly]
 *   Makes the audit and stats sinks' own subdirectory and each new file in it owner-only; on Windows the ACL helper when
 *   omitted, elsewhere nothing beyond the 0700 and 0600 modes they are created with.
 * @param {string} [options.copyRoot] The root this server runs from, checked against the installed plugin when it is the data dir's live copy.
 */
export async function main({
  argv = process.argv.slice(2),
  createExecutor,
  configSource,
  driver = tediousDriver,
  clock = systemClock,
  env = process.env,
  createCredential,
  input = process.stdin,
  output = process.stdout,
  stderr = process.stderr,
  projectDir = projectDirOf(env),
  ownerOnly,
  copyRoot = fileURLToPath(new URL('../', import.meta.url)),
} = {}) {
  /** The Windows ACL helper, made on the first file a sink protects, so a start that writes no file needs no SystemRoot. */
  let acl = ownerOnly;
  const aclOf = () => (acl ??= createWindowsAcl({ env, timeoutMs: SECRET_CACHE_ACL_TIMEOUT_MS }));
  const protect =
    ownerOnly === undefined && process.platform !== 'win32'
      ? {}
      : { protectDirectory: async (dir) => aclOf().protectDirectory(dir), protectFile: async (file) => aclOf().protectFile(file) };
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
    log: (fields) => writeLine(formatEvent(fields)),
  });
  const identities = createIdentityProviders({ secrets, createCredential, register: redactor.register, warn: writeLine });
  const makeExecutor = createExecutor ?? createTediousExecutor;
  let registry;
  let generations;
  /** A refused sign-in drops the principal's remembered command values; a retry is worth it only then. */
  const onLoginFailure = ({ environment, role }) => {
    const binding = generations?.peek().environments.get(environment)?.binding;
    const auth = role === 'write' ? binding?.write?.auth : binding?.auth;
    return auth !== undefined && identities[auth.type]?.invalidate?.(environment, auth, { role }) === true;
  };
  /** The executors of the generation in force. */
  let executors = [];
  const closeAll = (list) => Promise.all(list.map((executor) => executor?.close?.()));
  /** One audit sink and one stats sink per directory a config in force names, kept for the process. */
  const audits = new Map();
  const statsSinks = new Map();
  const sinkFor = (sinks, dir, make) => {
    if (dir === undefined) return undefined;
    if (!sinks.has(dir)) sinks.set(dir, make(dir));
    return sinks.get(dir);
  };
  const auditFor = (config) => {
    const dir = config.audit?.dir;
    if (dir === undefined) return undefined;
    const retentionDays = config.audit?.beforeImageRetentionDays;
    const key = `${dir}\0${retentionDays ?? ''}`;
    if (!audits.has(key)) {
      audits.set(
        key,
        conforming(
          'audit',
          createJsonlAuditSink({
            dir,
            pid: process.pid,
            now: () => clock.now(),
            refuseInside: [projectDir],
            redact: redactor.redact,
            ...(retentionDays === undefined ? {} : { retentionDays }),
            ...protect,
          }),
        ),
      );
    }
    return audits.get(key);
  };
  const statsFor = (config) =>
    sinkFor(statsSinks, config.stats?.dir, (dir) =>
      conforming(
        'stats',
        createJsonlStatsSink({ dir, pid: process.pid, now: () => clock.now(), refuseInside: [projectDir], ...protect, onError: (error) => writeLine(formatEvent({ event: 'stats-not-written', error })) }),
      ),
    );
  /** The config the first generation applied, and the stats sink of the one in force. */
  let startConfig;
  let stats;
  /**
   * The executors of a set of bindings over the process's one PoolRegistry, made from the first
   * config in force. Each set replaces the last: executors over the shared registry hold no
   * connection (their close does nothing; the registry retires pools once their calls end), so
   * the replaced set closes at once and a call still running on it is unaffected.
   */
  const serve = (bound, { config }) => {
    registry ??= createPoolRegistry({
      driver: conforming('driver', driver),
      clock: conforming('clock', clock),
      limits: processLimits(config),
      onLoginFailure,
      log: (fields) => writeLine(formatEvent(fields)),
    });
    const options = { registry, driverAdapter: driver, clock, identities, log: writeLine };
    startConfig ??= config;
    stats = statsFor(config);
    const audit = auditFor(config);
    const served = new Map();
    const made = [];
    for (const [name, binding] of bound) {
      const executor = makeExecutor(binding, { ...options, role: 'read' });
      const writeExecutor = binding.write ? makeExecutor({ ...binding, auth: binding.write.auth }, { ...options, role: 'write' }) : undefined;
      made.push(executor, writeExecutor);
      served.set(name, { binding, executor, writeExecutor, ...(audit === undefined ? {} : { audit }) });
    }
    const replaced = executors;
    executors = made;
    closeAll(replaced).catch((error) => writeLine(formatEvent({ event: 'executor-close-failed', error })));
    return served;
  };
  /** An applied change removed or repointed a role: its pools take no new call, and its remembered secrets drop. */
  const retire = ({ environment, role, auth, removed }) => {
    registry?.retire(environment, role, { replace: !removed })?.catch?.((error) => writeLine(formatEvent({ event: 'retire-failed', environment, role, error })));
    identities[auth.type]?.invalidate?.(environment, auth, { role });
  };
  const dataDir = pluginDataDir(launch.dataDir, env);
  generations = createConfigGenerations({
    source: configSource ?? createFileConfigSource(launch.configPath, { projectDir }),
    parse: parseConfigBytes,
    launch,
    serve,
    retire,
    clock,
    resolveRoot: resolveProjectRoot,
    log: writeLine,
    publish: dataDir === undefined ? undefined : (state) => writeReloadState(dataDir, state),
  });
  const initial = generations.peek();
  if (initial.failure !== undefined) writeLine(`sql-server: ${initial.failure}`);
  const startAudit = startConfig === undefined ? undefined : auditFor(startConfig);
  const scanned = Promise.all([reportUnresolved(startAudit, writeLine), pruneBeforeImagesOnStart(startAudit, writeLine)]);
  const toolRegistry = registryFor(launch, startConfig, writeLine);
  const serverCopy = serverCopyNotice({ dataDir, copyRoot, runningVersion: version, configPath: launch.configPath });
  if (serverCopy !== undefined) writeLine(formatEvent({ event: `server-copy-${serverCopy.state}`, running: serverCopy.running, plugin: serverCopy.plugin, next: serverCopy.next }));
  const skills = loadSkillCatalog(fileURLToPath(new URL('../skills/', import.meta.url)), { log: writeLine });
  const server = createMcpServer({
    registry: toolRegistry,
    state: generations,
    serverInfo: { name: 'sql-server', version },
    log: writeLine,
    clock,
    skills,
    stats: { record: (fields) => stats?.record(fields) },
    fence: (roots) => projectInsideRoots(projectDir, roots),
    serverCopy,
  });
  try {
    await serveStdio(server, { input, output, redact: redactor.redact, redactValues: redactor.redactValues });
  } finally {
    generations.close();
    await scanned;
    await closeAll(executors);
    await registry?.close();
    await secrets.close();
    await Promise.all([...statsSinks.values()].map((sink) => sink.close()));
  }
  return 0;
}

/**
 * One stderr line per pending audit record no outcome closes, from any process that wrote to the
 * directory (a live one's write in flight included): its environment, id and time, never a value.
 */
async function reportUnresolved(audit, writeLine) {
  if (audit?.unresolved === undefined) return;
  try {
    const { records, corruptLines } = await audit.unresolved();
    for (const { environment, id, time } of records) writeLine(formatEvent({ event: 'audit-unresolved', environment, id, time }));
    if (corruptLines > 0) writeLine(formatEvent({ event: 'audit-corrupt-lines', count: corruptLines }));
  } catch (error) {
    writeLine(formatEvent({ event: 'audit-scan-failed', error }));
  }
}

async function pruneBeforeImagesOnStart(audit, writeLine) {
  if (audit?.pruneBeforeImages === undefined) return;
  try {
    const { removed } = await audit.pruneBeforeImages();
    if (removed > 0) writeLine(formatEvent({ event: 'audit-before-images-pruned', removed }));
  } catch (error) {
    writeLine(formatEvent({ event: 'audit-before-image-prune-failed', error }));
  }
}
