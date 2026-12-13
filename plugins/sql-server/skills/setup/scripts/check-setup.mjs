import { existsSync, readFileSync, readdirSync, realpathSync } from 'node:fs';
import { isAbsolute, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';
import { createJsonlAuditSink } from '../../../src/adapters/audit/jsonl.mjs';
import { RELOAD_STATE_FILE, loadConfig, projectDirOf, resolveProjectRoot } from '../../../src/adapters/config/file.mjs';
import { describeCommandRef } from '../../../src/adapters/secret/command.mjs';
import { createEnvSecretProvider } from '../../../src/adapters/secret/env.mjs';
import { createWindowsAcl } from '../../../src/adapters/secret/windows-acl.mjs';
import { SECRET_CACHE_ACL_TIMEOUT_MS } from '../../../src/kernel/config/defaults.mjs';
import { describeEnvironment } from '../../../src/kernel/config/describe.mjs';
import { ConfigError } from '../../../src/kernel/config/model.mjs';
import { bindRegistration } from '../../../src/kernel/config/registration.mjs';
import { resolveFences } from '../../../src/kernel/policy/project-fence.mjs';
import { parseRegistrationArgs } from '../../../src/mcp/launch-args.mjs';
import {
  applyRequest,
  configText,
  diffLines,
  handEditLine,
  namesConfig,
  nextConfig,
  parseText,
  previousConfigPath,
  registrationPlan,
  widens,
  writeConfig,
} from './config-actions.mjs';
import { connectRows } from './connect.mjs';
import { controllingPaths, denySetRows, readSettings, settingsFiles } from './deny-set.mjs';
import { install, installedVersion, rollback, serverCopyState } from './install.mjs';
import { printedCommands } from './launch-command.mjs';
import { nodeRow, nodeVersionOf } from './node-row.mjs';
import { claudeConfigFile, readRegistrations, registerServer, registrationWidens, resolveClaude, spawnRunner, storedEntries } from './register.mjs';

const PLUGIN_ROOT = fileURLToPath(new URL('../../../', import.meta.url));
const ACTIONS = ['init', 'add-environment', 'edit-environment', 'remove-environment', 'check', 'status', 'diff', 'apply', 'rollback', 'resolve-pending'];
const USAGE = [
  'usage: check-setup.mjs <action> --config <path> [options]',
  'actions:',
  '  init                 write a first config from --proposed <file> (--yes), install the server copy (--yes) and offer the registration',
  '  add-environment      <name> --entry <json>; the change goes through apply_config when a registration names the config',
  '  edit-environment     <name> --entry <json>; as add-environment',
  '  remove-environment   <name>; as add-environment',
  '  check                one row per item; --connect signs in and reads grants; --strict also fails on WARN; --effective then prints one `EFFECTIVE  <env>: <json>` line per environment with the defaults merged; changes nothing',
  '  status               JSON lines: server copy, registration, pending widening, audit and stats counts; changes nothing',
  '  diff                 the change from the config to --proposed <file>, or from <config>.previous; writes nothing',
  '  apply                the apply_config arguments for --proposed <file>; writes nothing',
  '  rollback             the previous server copy (--yes), or with --target config the previous config',
  '  resolve-pending      <pendingId> --outcome committed|not-committed --yes; appends one audit line',
  'options: --data-dir <dir> (default CLAUDE_PLUGIN_DATA) --environment <name> (repeatable) --name <registration> (default sql-server)',
  '         --no-approval --yes --connect --effective --strict --entry <json> --proposed <file> --target server|config --outcome <outcome>',
].join('\n');
const OPTIONS = {
  config: { type: 'string' },
  environment: { type: 'string', multiple: true },
  'data-dir': { type: 'string' },
  name: { type: 'string' },
  entry: { type: 'string' },
  proposed: { type: 'string' },
  target: { type: 'string' },
  outcome: { type: 'string' },
  'no-approval': { type: 'boolean' },
  yes: { type: 'boolean' },
  connect: { type: 'boolean' },
  effective: { type: 'boolean' },
  strict: { type: 'boolean' },
  help: { type: 'boolean' },
};
const TRANSIENT_NODE = /[\\/]fnm_multishells[\\/]/;

const pluginVersion = () => installedVersion(PLUGIN_ROOT);
const formatRow = ({ status, item, detail }) => `${status.padEnd(4)}  ${item}: ${detail}`;
const readJson = (path) => JSON.parse(readFileSync(path, 'utf8'));

/** Each secret reference of a principal, described by kind and variable or argument count; never a value. */
function secretRows(name, role, auth, env) {
  if (auth?.type !== 'sql-login') return [{ status: 'INFO', item: `secrets ${name} ${role}`, detail: `${auth?.type} signs in without a stored secret` }];
  return ['user', 'password'].map((field) => {
    const ref = auth[field];
    if (Array.isArray(ref?.command)) {
      const described = describeCommandRef(ref);
      return { status: 'INFO', item: `secrets ${name} ${role}`, detail: `${field}: command ${ref.command[0]} with ${described.argumentCount} argument(s)${described.cacheLastKnownGood ? ', last-known-good cache requested (on only when the server has a data dir)' : ''}` };
    }
    const { variable } = createEnvSecretProvider(env).describe(ref);
    const set = typeof env[variable] === 'string' && env[variable] !== '';
    return { status: 'INFO', item: `secrets ${name} ${role}`, detail: `${field}: env ${variable}, ${set ? 'set' : 'not set'} in this shell` };
  });
}

/** Pending widening the running server published under the data dir (S75, G3). */
function pendingWideningRow(dataDir) {
  if (dataDir === undefined) return { status: 'INFO', item: 'pending widening', detail: 'unknown (no data dir)' };
  const file = join(dataDir, RELOAD_STATE_FILE);
  if (!existsSync(file)) return { status: 'PASS', item: 'pending widening', detail: 'none held' };
  try {
    const { pending = [], closed = [], since } = readJson(file);
    if (pending.length === 0 && closed.length === 0) return { status: 'PASS', item: 'pending widening', detail: 'none held' };
    const parts = [
      ...(pending.length === 0 ? [] : [`${pending.join(', ')} held since ${since}; they apply at the next server start`]),
      ...(closed.length === 0 ? [] : [`environment ${closed.join(', ')} closed since ${since}; the next server start serves it again`]),
    ];
    return { status: 'WARN', item: 'pending widening', detail: parts.join('; ') };
  } catch {
    return { status: 'WARN', item: 'pending widening', detail: `${file} does not parse` };
  }
}

function serverCopyRow(dataDir) {
  if (dataDir === undefined) return { status: 'INFO', item: 'server copy', detail: 'not checked; pass --data-dir' };
  const version = pluginVersion();
  const copy = serverCopyState({ dataDir, pluginVersion: version });
  const live = join(resolve(dataDir), 'server');
  if (copy.state === 'invalid') return { status: 'FAIL', item: 'server copy', detail: copy.reason };
  if (copy.interrupted) return { status: 'FAIL', item: 'server copy', detail: `${live} shows ${copy.interrupted}; init or rollback finishes it` };
  if (copy.previousOnly) return { status: 'FAIL', item: 'server copy', detail: `${live} is missing and only ${live}.previous is left; rollback restores it` };
  if (copy.state === 'none') return { status: 'INFO', item: 'server copy', detail: `none in ${live}; run init to install it` };
  if (copy.state === 'other-version') return { status: 'FAIL', item: 'server copy', detail: `${live} holds ${copy.liveVersion}, the plugin is ${version}; run init` };
  if (copy.missingDependencies.length) return { status: 'FAIL', item: 'server copy', detail: `${copy.missingDependencies.join(', ')} not installed in ${live}; run init` };
  if (copy.state === 'rolled-back') return { status: 'WARN', item: 'server copy', detail: `${live} holds ${copy.liveVersion}, rolled back from ${copy.previousVersion}; rollback again returns to it` };
  return { status: 'PASS', item: 'server copy', detail: `${live} holds ${copy.liveVersion}` };
}

/** The registration rows, read from the files only (never `claude mcp get`, which starts the server). */
function registrationRows({ name, configPath, projectDir, env, platform, run }) {
  const rows = [];
  let found;
  try {
    found = readRegistrations({ name, projectDir, env, platform });
  } catch (error) {
    if (!(error instanceof ConfigError)) throw error;
    return { rows: [{ status: 'FAIL', item: `registration ${name}`, detail: error.message }], entry: undefined };
  }
  for (const scope of ['local', 'project'].filter((s) => found[s])) {
    rows.push({ status: 'WARN', item: `registration ${name}`, detail: `an entry at ${scope} scope in ${projectDir} shadows the user entry there` });
  }
  const entry = found.user;
  if (entry === undefined) {
    rows.push({ status: 'INFO', item: `registration ${name}`, detail: `no user entry in ${found.file}; init offers one` }, nodeRow());
    return { rows, entry };
  }
  rows.push(
    namesConfig(entry, configPath, platform)
      ? { status: 'PASS', item: `registration ${name}`, detail: `user entry in ${found.file} names this config` }
      : { status: 'INFO', item: `registration ${name}`, detail: `user entry in ${found.file} names another config` },
  );
  const nodePath = entry.command;
  if (typeof nodePath === 'string' && !isAbsolute(nodePath)) {
    rows.push({ status: 'FAIL', item: 'node', detail: `${nodePath} that ${name} runs is not an absolute path, so it resolves against the working directory; run init to register an absolute node path` });
  } else if (typeof nodePath !== 'string' || !existsSync(nodePath)) {
    rows.push({ status: 'FAIL', item: 'node', detail: `${nodePath} that ${name} runs is missing; run init to register a node that exists` });
  } else {
    const version = nodeVersionOf(nodePath, { run });
    rows.push(version.ok ? nodeRow({ execPath: nodePath, version: version.version }) : { status: 'FAIL', item: 'node', detail: version.reason });
    if (TRANSIENT_NODE.test(nodePath)) rows.push({ status: 'WARN', item: 'node', detail: `${nodePath} is a per-shell version-manager link that goes away with its shell` });
  }
  const launch = entry.args?.[0];
  if (typeof launch !== 'string' || !existsSync(launch)) {
    rows.push({ status: 'FAIL', item: `registration ${name} server`, detail: `${launch} is missing (a plain plugin uninstall removes it); run init` });
  }
  return { rows, entry };
}

async function auditRows(config) {
  const dir = config?.audit?.dir;
  if (typeof dir !== 'string') return [];
  try {
    const { records, corruptLines } = await createJsonlAuditSink({ dir, pid: process.pid, now: Date.now }).unresolved();
    const rows = records.map(({ environment, id, time }) => ({
      status: 'FAIL',
      item: 'audit unresolved',
      detail: `${environment} ${id} sent ${time} has no outcome; resolve-pending ${id} --outcome committed|not-committed once you know`,
    }));
    if (corruptLines) rows.push({ status: 'WARN', item: 'audit', detail: `${corruptLines} line(s) do not parse` });
    return rows.length ? rows : [{ status: 'PASS', item: 'audit', detail: `no unresolved pending record in ${dir}` }];
  } catch (error) {
    return [{ status: 'FAIL', item: 'audit', detail: error.message }];
  }
}

function environmentRows(config, names, env) {
  const rows = [];
  for (const name of names) {
    let binding;
    try {
      binding = bindRegistration(config, name);
    } catch (error) {
      if (!(error instanceof ConfigError)) throw error;
      rows.push({ status: 'FAIL', item: `environment ${name}`, detail: error.message });
      continue;
    }
    const entry = config.environments[name];
    const port = binding.port === undefined ? '' : `:${binding.port}`;
    rows.push({ status: 'PASS', item: `environment ${name}`, detail: `${binding.server}${port}, databases ${binding.databases.join(', ')}, ${binding.readMode}` });
    if (binding.readMode === 'filtered-admin' && !binding.local) {
      rows.push({ status: 'WARN', item: `environment ${name}`, detail: 'filtered-admin on a remote server: the reject list, not the login, keeps reads read-only' });
    }
    if (entry.write !== undefined || entry.scripts !== undefined) {
      const mode = entry.write?.mode ?? '(not set: legacy write block)';
      rows.push({ status: 'INFO', item: `write ${name}`, detail: `write.mode ${mode}, scripts.mode ${entry.scripts?.mode ?? 'off'}, expect ${entry.expect ? Object.entries(entry.expect).map(([key, value]) => `${key} ${value}`).join(', ') : 'not set'}` });
    }
    (entry.allowedProjectRoots ?? config.allowedProjectRoots ?? []).forEach((root, index) => {
      if (resolveProjectRoot(root)?.real === false) {
        rows.push({ status: 'WARN', item: `allowedProjectRoots ${name}`, detail: `root ${index + 1}, ${root}, does not resolve now; the server compares it by its text until it does` });
      }
    });
    rows.push(...secretRows(name, 'read', entry.auth, env));
    if (entry.write?.auth) rows.push(...secretRows(name, 'write', entry.write.auth, env));
  }
  return rows;
}

/**
 * Every check row; changes nothing (B13): no rename, no write, no claude call.
 *
 * @param {{ configPath: string, environments?: string[], dataDir?: string, name?: string, connect?: boolean,
 *   projectDir?: string, env?: Record<string, string | undefined>, platform?: string, run?: ReturnType<typeof spawnRunner>,
 *   connectRows?: typeof connectRows }} input
 */
export async function checkSetup({
  configPath,
  environments,
  dataDir,
  name = 'sql-server',
  connect = false,
  env = process.env,
  projectDir = projectDirOf(env),
  platform = process.platform,
  run = spawnRunner(),
  connectRows: connectWith = connectRows,
}) {
  const registration = registrationRows({ name, configPath, projectDir, env, platform, run });
  const rows = [...registration.rows];
  let config;
  try {
    config = loadConfig(configPath, { projectDir });
    rows.push({ status: 'PASS', item: 'config', detail: `${resolve(configPath)} matches config.v1.schema.json and holds no literal credential` });
  } catch (error) {
    if (!(error instanceof ConfigError)) throw error;
    rows.push({ status: 'FAIL', item: 'config', detail: error.message });
  }
  rows.push(serverCopyRow(dataDir), pendingWideningRow(dataDir));
  if (config !== undefined) {
    const names = environments?.length ? environments : Object.keys(config.environments);
    rows.push(...environmentRows(config, names, env), ...(await auditRows(config)));
    if (connect) rows.push(...(await connectWith({ config, environments: names, env })));
  }
  const scopes = readSettings(settingsFiles({ env, projectDir, platform }));
  const paths = controllingPaths({ configFile: resolve(configPath), claudeJson: claudeConfigFile(env), config });
  rows.push(...denySetRows({ paths, scopes, configFile: configPath, platform }));
  rows.push({ status: 'INFO', item: 'claude config', detail: claudeConfigFile(env) });
  return rows;
}

/**
 * One `EFFECTIVE  <env>: <json>` line per environment: what describe_environments reports for the
 * binding, plus the write ceilings, accepted clients and audit text flags. Reads only the config;
 * a secret reference is never part of a binding's description.
 */
export function effectiveLines({ configPath, environments, projectDir }) {
  let config;
  try {
    config = loadConfig(configPath, { projectDir });
  } catch (error) {
    if (error instanceof ConfigError) return [];
    throw error;
  }
  const names = environments?.length ? environments : Object.keys(config.environments);
  return names.map((name) => {
    let described;
    try {
      const binding = bindRegistration(config, name, { write: config.environments[name]?.write !== undefined });
      const base = describeEnvironment(binding);
      described = {
        ...base,
        server: binding.server,
        port: binding.port ?? null,
        write: { ...base.write, confirmAbove: binding.write?.confirmAbove ?? null, previewTokenLifetimeMs: binding.write?.previewTokenLifetimeMs ?? null },
        acceptedClients: binding.acceptedClients === undefined ? null : [...binding.acceptedClients],
        audit: binding.audit === undefined ? null : { keepText: binding.audit.keepText, scriptsKeepText: binding.audit.scripts?.keepText ?? null },
      };
    } catch (error) {
      if (!(error instanceof ConfigError)) throw error;
      described = { environment: name, error: error.message };
    }
    return `EFFECTIVE  ${name}: ${JSON.stringify(described)}`;
  });
}

/** JSON lines for `status`: counts and names only, never statement text or a value. */
function statusLines({ configPath, dataDir, name, projectDir, env, platform }) {
  const lines = [];
  const config = (() => {
    try {
      return loadConfig(configPath, { projectDir });
    } catch {
      return undefined;
    }
  })();
  lines.push({ kind: 'config', path: resolve(configPath), valid: config !== undefined });
  for (const [environment, { count, unresolved }] of config === undefined ? [] : resolveFences(config, resolveProjectRoot)) {
    lines.push({ kind: 'project-fence', environment, roots: count, unresolved: [...unresolved] });
  }
  if (dataDir !== undefined) {
    const { state, liveVersion, previousVersion, interrupted } = serverCopyState({ dataDir, pluginVersion: pluginVersion() });
    lines.push({ kind: 'server-copy', state, liveVersion, previousVersion, ...(interrupted ? { interrupted } : {}) });
    const reload = join(dataDir, RELOAD_STATE_FILE);
    try {
      const held = existsSync(reload) ? readJson(reload) : {};
      lines.push({ kind: 'pending-widening', keys: held.pending ?? [], closed: held.closed ?? [] });
    } catch {
      lines.push({ kind: 'pending-widening', error: `${reload} does not parse` });
    }
  }
  try {
    const entry = readRegistrations({ name, projectDir, env, platform }).user;
    lines.push({ kind: 'registration', name, present: entry !== undefined, namesConfig: namesConfig(entry, configPath, platform) });
  } catch (error) {
    if (!(error instanceof ConfigError)) throw error;
    lines.push({ kind: 'registration', name, error: error.message });
  }
  const count = (dir, pattern, key) => {
    const home = join(dir, 'sql-server');
    const counts = {};
    for (const file of existsSync(home) ? readdirSync(home).filter((n) => pattern.test(n)) : []) {
      for (const line of readFileSync(join(home, file), 'utf8').split('\n')) {
        try {
          const record = JSON.parse(line);
          const value = key(record);
          if (value !== undefined) counts[value] = (counts[value] ?? 0) + 1;
        } catch {}
      }
    }
    return counts;
  };
  if (typeof config?.audit?.dir === 'string') lines.push({ kind: 'audit-outcomes', counts: count(config.audit.dir, /^audit-.+\.jsonl$/, (r) => (r.type === 'outcome' ? r.outcome : undefined)) });
  if (typeof config?.stats?.dir === 'string') lines.push({ kind: 'stats', counts: count(config.stats.dir, /^stats-.+\.jsonl$/, (r) => (typeof r.tool === 'string' ? `${r.tool} ${r.outcome}` : undefined)) });
  return lines;
}

const readText = (path, label) => {
  try {
    return readFileSync(path, 'utf8');
  } catch (error) {
    throw new ConfigError(`cannot read ${label} ${path}: ${error.code ?? error.message}`);
  }
};

/**
 * One config change: show its diff, then go through apply_config when any stored registration, of
 * any name, names the config (B12) and the change only narrows, or name the hand edit when it
 * widens; else write directly only with --yes (D13). A registration that
 * names a config file that is missing refuses the change: there is no file for apply_config to check.
 */
function changeConfig(ctx, text) {
  const { configPath, out } = ctx;
  const next = parseText(text, 'the proposed config');
  const previous = existsSync(configPath) ? parseText(readFileSync(configPath), `--config ${configPath}`) : undefined;
  const lines = diffLines(previous, next);
  out(lines.length ? lines.join('\n') : 'no change');
  const naming = storedEntries({ projectDir: ctx.projectDir, env: ctx.env }).filter(({ entry }) => namesConfig(entry, configPath, ctx.platform));
  if (naming.length > 0) {
    const which = naming.map(({ name, where }) => `${name} (${where})`).join(', ');
    if (!existsSync(configPath)) throw new ConfigError(`${which} names ${configPath}, which does not exist; setup writes nothing. Restore the file or remove that registration first`);
    out(`A registration names this config (${which}), so setup writes nothing.`);
    if (widens(previous, next)) {
      out(handEditLine(configPath));
      return { written: false };
    }
    out('Call the apply_config tool with:');
    out(JSON.stringify(applyRequest(configPath, text)));
    return { written: false };
  }
  if (!ctx.yes) {
    out('Not written: show the change to the person, then rerun with --yes once they confirm it.');
    return { written: false };
  }
  const written = writeConfig({ configPath, text, projectDir: ctx.projectDir });
  if (!written.ok) throw new ConfigError(written.reason);
  out(`written: ${configPath}${written.kept ? `; the replaced text is kept in ${written.kept}` : ''}`);
  return { written: true };
}

/**
 * The registration step: a registration no wider than the stored one is added with --yes; a first
 * or wider one is printed for the person to run, never spawned (S149: a flag an agent can pass is
 * no gate for a widening).
 */
function offerRegistration(ctx, config) {
  const { out } = ctx;
  if (ctx.dataDir === undefined) throw new ConfigError('--data-dir (or CLAUDE_PLUGIN_DATA) is required to register');
  const plan = registrationPlan({ config, configPath: ctx.configPath, dataDir: ctx.dataDir, name: ctx.name, environments: ctx.environments, approvalOptOut: ctx.approvalOptOut });
  if (!plan.ok) throw new ConfigError(plan.reason);
  for (const note of plan.notes) out(note);
  if (TRANSIENT_NODE.test(plan.argv[plan.argv.indexOf('--') + 1])) out(`warning: ${process.execPath} is a per-shell link; rerun setup from a node that stays installed`);
  const found = readRegistrations({ name: ctx.name, projectDir: ctx.projectDir, env: ctx.env, platform: ctx.platform });
  const wider = registrationWidens(found.user, plan.argv, ctx.platform);
  const same = wider.length === 0 && JSON.stringify(found.user?.args) === JSON.stringify(plan.argv.slice(plan.argv.indexOf('--') + 2));
  if (same) {
    out(`registration ${ctx.name} is already in place`);
    return 0;
  }
  if (wider.length > 0 || !ctx.yes) {
    out(`registration ${ctx.name} ${wider.length ? `reaches further than the stored one: ${wider.join('; ')}` : 'changes'}. Setup does not run this; after checking it, run one of:`);
    for (const { shell, text, note } of printedCommands(plan.argv, { platform: ctx.platform })) out(`${shell}: ${text}${note ? `\n  (${note})` : ''}`);
    return 0;
  }
  const claude = ctx.deps.resolveClaude({ env: ctx.env, platform: ctx.platform });
  if (claude.refused) throw new ConfigError(claude.refused);
  const shadowing = ['local', 'project'].filter((scope) => found[scope]);
  const result = ctx.deps.registerServer({ claudePath: claude.path, argv: plan.argv, name: ctx.name, shadowing, run: ctx.deps.run, platform: ctx.platform });
  out(result.ok ? `registered ${ctx.name} at user scope` : `not registered: ${result.reason}`);
  return result.ok ? 0 : 1;
}

const ACTION = {
  async check(ctx) {
    const rows = await checkSetup({ ...ctx, connectRows: ctx.deps.connectRows });
    for (const row of rows) ctx.out(formatRow(row));
    if (ctx.effective) for (const line of effectiveLines(ctx)) ctx.out(line);
    if (rows.some((r) => r.status === 'FAIL')) return 1;
    return ctx.strict && rows.some((r) => r.status === 'WARN') ? 1 : 0;
  },
  status(ctx) {
    for (const line of statusLines(ctx)) ctx.out(JSON.stringify(line));
    return 0;
  },
  diff(ctx) {
    const other = ctx.proposed ?? previousConfigPath(ctx.configPath);
    const lines = diffLines(parseText(readFileSync(ctx.configPath), `--config ${ctx.configPath}`), parseText(readText(other, 'the proposed config'), other));
    ctx.out(lines.length ? lines.join('\n') : 'no change');
    return 0;
  },
  apply(ctx) {
    if (ctx.proposed === undefined) throw new ConfigError('apply needs --proposed <file>');
    const text = readText(ctx.proposed, 'the proposed config');
    const next = parseText(text, ctx.proposed);
    let current;
    try {
      current = parseText(readFileSync(ctx.configPath), `--config ${ctx.configPath}`);
    } catch (error) {
      if (!(error instanceof ConfigError)) throw error;
    }
    if (current !== undefined && widens(current, next)) ctx.out(handEditLine(ctx.configPath));
    else ctx.out(JSON.stringify(applyRequest(ctx.configPath, text)));
    return 0;
  },
  async init(ctx) {
    if (!existsSync(ctx.configPath)) {
      if (ctx.proposed === undefined) throw new ConfigError(`${ctx.configPath} does not exist; pass --proposed <file> with the first config`);
      if (!changeConfig(ctx, readText(ctx.proposed, 'the proposed config')).written) return 0;
    }
    const config = loadConfig(ctx.configPath, { projectDir: ctx.projectDir });
    if (ctx.dataDir === undefined) throw new ConfigError('--data-dir (or CLAUDE_PLUGIN_DATA) is required');
    if (!ctx.yes) {
      const copy = serverCopyRow(ctx.dataDir);
      ctx.out(formatRow(copy));
      if (copy.status !== 'PASS') ctx.out(`Rerun with --yes to install the plugin's server copy into ${join(ctx.dataDir, 'server')}.`);
      return offerRegistration(ctx, config);
    }
    const installed = install({ dataDir: ctx.dataDir, ...(ctx.deps.installer ? { installer: ctx.deps.installer } : {}) });
    if (installed.recovered) ctx.out(installed.recovered);
    if (!installed.ok) throw new ConfigError(installed.reason);
    ctx.out(`${installed.outcome}: ${join(ctx.dataDir, 'server')} holds ${installed.version}; reconnect running registrations (/mcp) so they load it`);
    return offerRegistration(ctx, config);
  },
  'add-environment': (ctx) => environmentChange(ctx, 'add-environment'),
  'edit-environment': (ctx) => environmentChange(ctx, 'edit-environment'),
  'remove-environment': (ctx) => environmentChange(ctx, 'remove-environment'),
  async rollback(ctx) {
    if (ctx.target === 'config') {
      const previous = previousConfigPath(ctx.configPath);
      changeConfig(ctx, readText(previous, 'the previous config'));
      return 0;
    }
    if (ctx.target !== undefined && ctx.target !== 'server') throw new ConfigError('--target is server or config');
    if (ctx.dataDir === undefined) throw new ConfigError('--data-dir (or CLAUDE_PLUGIN_DATA) is required');
    const entry = readRegistrations({ name: ctx.name, projectDir: ctx.projectDir, env: ctx.env, platform: ctx.platform }).user;
    let launch;
    try {
      launch = entry && namesConfig(entry, ctx.configPath, ctx.platform) ? parseRegistrationArgs(entry.args.slice(1)) : undefined;
    } catch {
      launch = undefined;
    }
    const config = loadConfig(ctx.configPath, { projectDir: ctx.projectDir });
    const plan = launch ?? registrationPlan({ config, configPath: ctx.configPath, dataDir: ctx.dataDir, environments: ctx.environments });
    if (plan.ok === false) throw new ConfigError(plan.reason);
    if (!ctx.yes) {
      ctx.out('Not rolled back: rerun with --yes once the person confirms; the previous copy is probed first.');
      return 0;
    }
    const result = await rollback({
      dataDir: ctx.dataDir,
      configPath: resolve(ctx.configPath),
      environments: plan.environments,
      write: plan.write,
      approvalOptOut: plan.approvalOptOut === true,
      envNames: Object.keys(entry?.env ?? {}),
      env: ctx.env,
      ...(ctx.deps.probe ? { probe: ctx.deps.probe } : {}),
    });
    if (result.recovered) ctx.out(result.recovered);
    if (!result.ok) throw new ConfigError(result.reason);
    ctx.out(`rolled back: ${join(ctx.dataDir, 'server')} holds ${result.restoredVersion}; ${result.previousVersion} is now the previous copy`);
    ctx.out(formatRow(serverCopyRow(ctx.dataDir)));
    return 0;
  },
  async 'resolve-pending'(ctx) {
    const [pendingId] = ctx.positionals;
    if (!pendingId || !['committed', 'not-committed'].includes(ctx.outcome)) throw new ConfigError('resolve-pending <pendingId> --outcome committed|not-committed --yes');
    const config = loadConfig(ctx.configPath, { projectDir: ctx.projectDir });
    const dir = config.audit?.dir;
    if (typeof dir !== 'string') throw new ConfigError('the config sets no audit.dir');
    const acl = ctx.platform === 'win32' ? createWindowsAcl({ env: ctx.env, timeoutMs: SECRET_CACHE_ACL_TIMEOUT_MS }) : undefined;
    const sink = createJsonlAuditSink({
      dir,
      pid: process.pid,
      now: Date.now,
      refuseInside: [ctx.projectDir],
      ...(acl ? { protectDirectory: acl.protectDirectory, protectFile: acl.protectFile } : {}),
    });
    const { records } = await sink.unresolved();
    if (!records.some((record) => record.id === pendingId)) throw new ConfigError(`${pendingId} is not an unresolved pending record in ${dir}`);
    if (!ctx.yes) {
      ctx.out(`Not recorded: rerun with --yes once the person confirms ${pendingId} ${ctx.outcome}.`);
      return 0;
    }
    await sink.outcome({ pendingId, outcome: ctx.outcome });
    ctx.out(`recorded: ${pendingId} ${ctx.outcome}`);
    return 0;
  },
};

async function environmentChange(ctx, action) {
  const [environment] = ctx.positionals;
  if (!environment) throw new ConfigError(`${action} <name>`);
  let entry;
  if (action !== 'remove-environment') {
    try {
      entry = JSON.parse(ctx.entry ?? '');
    } catch {
      throw new ConfigError(`${action} needs --entry <json> holding the environment`);
    }
  }
  const current = JSON.parse(readText(ctx.configPath, '--config'));
  const text = configText(nextConfig(current, { action, environment, entry }));
  changeConfig(ctx, text);
  if (ctx.dataDir === undefined) return 0;
  const next = parseText(text, 'the proposed config');
  const environments = ctx.environments?.length ? ctx.environments.filter((name) => name !== environment || action !== 'remove-environment') : undefined;
  if (action === 'add-environment' && environments && !environments.includes(environment)) environments.push(environment);
  return offerRegistration({ ...ctx, environments }, next);
}

/**
 * The setup CLI. Exit 0 done, 1 a FAIL row or a refused action, 2 a usage error.
 *
 * @param {string[]} argv
 * @param {{ out?: (line: string) => void, err?: (line: string) => void, env?: Record<string, string | undefined>, platform?: string, projectDir?: string, deps?: object }} [io]
 */
export async function runSetup(argv, io = {}) {
  const out = io.out ?? ((line) => process.stdout.write(`${line}\n`));
  const err = io.err ?? ((line) => process.stderr.write(`${line}\n`));
  let values;
  let positionals;
  try {
    ({ values, positionals } = parseArgs({ args: argv, options: OPTIONS, strict: true, allowPositionals: true }));
  } catch (error) {
    err(`${error.message}\n${USAGE}`);
    return 2;
  }
  const [action, ...rest] = positionals;
  if (values.help || action === 'help') {
    out(USAGE);
    return 0;
  }
  if (!ACTIONS.includes(action)) {
    err(`${action === undefined ? 'an action is required' : `unknown action ${action}`}\n${USAGE}`);
    return 2;
  }
  if (!values.config) {
    err(`--config is required\n${USAGE}`);
    return 2;
  }
  const env = io.env ?? process.env;
  const dataDir = values['data-dir'] ?? (env.CLAUDE_PLUGIN_DATA || undefined);
  if (dataDir === '') {
    err(`--data-dir is empty\n${USAGE}`);
    return 2;
  }
  const ctx = {
    configPath: values.config,
    environments: values.environment,
    dataDir,
    name: values.name ?? 'sql-server',
    entry: values.entry,
    proposed: values.proposed,
    target: values.target,
    outcome: values.outcome,
    approvalOptOut: values['no-approval'] === true,
    yes: values.yes === true,
    connect: values.connect === true,
    effective: values.effective === true,
    strict: values.strict === true,
    positionals: rest,
    env,
    platform: io.platform ?? process.platform,
    projectDir: io.projectDir ?? projectDirOf(env),
    out,
    deps: { run: spawnRunner(), resolveClaude, registerServer, connectRows, ...io.deps },
  };
  ctx.run = ctx.deps.run;
  try {
    return await ACTION[action](ctx);
  } catch (error) {
    if (!(error instanceof ConfigError)) throw error;
    err(error.message);
    return 1;
  }
}

const isEntry = () => {
  try {
    return realpathSync(process.argv[1]) === realpathSync(fileURLToPath(import.meta.url));
  } catch {
    return false;
  }
};
if (process.argv[1] && isEntry()) process.exitCode = await runSetup(process.argv.slice(2));
