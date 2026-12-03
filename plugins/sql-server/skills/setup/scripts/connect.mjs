import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { systemClock } from '../../../src/adapters/clock/system.mjs';
import { tediousDriver } from '../../../src/adapters/driver/tedious.mjs';
import { createEntraDefaultIdentity } from '../../../src/adapters/identity/entra-default.mjs';
import { createSqlLoginIdentity } from '../../../src/adapters/identity/sql-login.mjs';
import { createCommandSecretProvider } from '../../../src/adapters/secret/command.mjs';
import { createEnvSecretProvider } from '../../../src/adapters/secret/env.mjs';
import { SECRET_COMMAND_MAX_STDOUT_BYTES, SECRET_COMMAND_TIMEOUT_MS } from '../../../src/kernel/config/defaults.mjs';
import { bindRegistration } from '../../../src/kernel/config/registration.mjs';
import { compileAllowList } from '../../../src/kernel/policy/patterns.mjs';
import { createRedactor } from '../../../src/kernel/policy/redactor.mjs';
import { createPoolRegistry } from '../../../src/kernel/session/pool-registry.mjs';
import { createSession } from '../../../src/kernel/session/session.mjs';

/** A read principal holding any of these, at database, schema or object level, directly or through a role, can change data (S105). */
const CHANGING = /^(INSERT|UPDATE|DELETE|EXECUTE|CONTROL|IMPERSONATE|TAKE OWNERSHIP|ALTER|CREATE)\b/;
const SYSTEM_DATABASES = new Set(['master', 'model', 'msdb', 'tempdb']);

const IDENTITY = "SELECT @@SERVERNAME AS serverName, SUSER_SNAME() AS loginName, CAST(SERVERPROPERTY('ProductMajorVersion') AS int) AS major;";
const REACHABLE = 'SELECT name FROM sys.databases WHERE state = 0 AND HAS_DBACCESS(name) = 1 ORDER BY name;';
const LINKED = 'SELECT name FROM sys.servers WHERE is_linked = 1 ORDER BY name;';
const GRANTS = [
  "SELECT permission_name FROM fn_my_permissions(NULL, 'DATABASE')",
  // Schema ids 16384 and up are the fixed database roles' own schemas, which a role member controls without any grant.
  "UNION SELECT p.permission_name FROM sys.schemas AS s CROSS APPLY fn_my_permissions(QUOTENAME(s.name), 'SCHEMA') AS p WHERE s.schema_id < 16384 AND s.name NOT IN (N'sys', N'INFORMATION_SCHEMA')",
  "UNION SELECT p.permission_name FROM sys.objects AS o CROSS APPLY fn_my_permissions(QUOTENAME(SCHEMA_NAME(o.schema_id)) + '.' + QUOTENAME(o.name), 'OBJECT') AS p WHERE o.is_ms_shipped = 0;",
].join('\n');
const dmvGrant = (major) => (major >= 16 ? 'VIEW SERVER PERFORMANCE STATE' : 'VIEW SERVER STATE');

/**
 * The secret provider connect mode resolves through: env references read the environment; command
 * references run their helper with no last-known-good cache, so check writes nothing (B13).
 */
function connectSecrets(env, helperDir) {
  const byEnv = createEnvSecretProvider(env);
  const commands = new Map();
  const commandFor = (ref) => {
    const settings = { timeoutMs: ref.timeoutMs ?? SECRET_COMMAND_TIMEOUT_MS, maxStdoutBytes: ref.maxStdoutBytes ?? SECRET_COMMAND_MAX_STDOUT_BYTES, allowedEnv: [...(ref.allowedEnv ?? [])] };
    const id = JSON.stringify(settings);
    if (!commands.has(id)) commands.set(id, createCommandSecretProvider({ ...settings, env, cwd: helperDir, clock: systemClock }));
    return commands.get(id);
  };
  const providerFor = (ref) => (Array.isArray(ref?.command) ? commandFor(ref) : byEnv);
  return {
    resolve: (ref, options) => providerFor(ref).resolve(ref, { ...options, cacheKey: undefined }),
    describe: (ref) => providerFor(ref).describe(ref),
    invalidate: (key) => [...commands.values()].forEach((provider) => provider.invalidate(key)),
    close: () => Promise.all([...commands.values()].map((provider) => provider.close())),
  };
}

const rowsOf = (result) => result?.rows ?? [];

/**
 * Connect mode (S105, S106): per environment and principal, read statements only through the
 * server's own Session (its guard batch, no transaction, the environment's connect timeout), going
 * on past each failure. Every detail passes through a redactor that knows each resolved password.
 *
 * @param {{ config: object, environments: string[], env?: Record<string, string | undefined>, driver?: object, clock?: object }} input
 * @returns {Promise<Array<{ status: string, item: string, detail: string }>>}
 */
export async function connectRows({ config, environments, env = process.env, driver = tediousDriver, clock = systemClock }) {
  const rows = [];
  const redactor = createRedactor();
  const helperDir = mkdtempSync(join(tmpdir(), 'sql-server-setup-helper-'));
  const secrets = connectSecrets(env, helperDir);
  const identities = {
    'sql-login': createSqlLoginIdentity({ secrets, register: (value) => redactor.register(value) }),
    'entra-default': createEntraDefaultIdentity(),
  };
  const pools = createPoolRegistry({ driver, clock });
  const row = (status, item, detail) => rows.push({ status, item, detail: redactor.redact(String(detail)) });
  try {
    for (const name of environments) {
      let binding;
      try {
        binding = bindRegistration(config, name, { write: config.environments[name]?.write !== undefined });
      } catch (error) {
        row('FAIL', `connect ${name}`, error.message);
        continue;
      }
      const principals = [['read', binding], ...(binding.write ? [['write', { ...binding, auth: binding.write.auth }]] : [])];
      const allowed = compileAllowList(binding.databases);
      for (const [role, bound] of principals) {
        const label = `${name} ${role}`;
        const session = createSession(bound, { registry: pools, identity: identities[bound.auth.type], clock, role });
        const home = binding.defaultDatabase ?? 'master';
        const run = async (database, sql) => rowsOf((await session.run(database, [{ sql }]))[0]);
        let major;
        try {
          const [who] = await run(home, IDENTITY);
          major = who?.[2];
          row('PASS', `connect ${label}`, `reached ${who?.[0]} as ${who?.[1]}${binding.expect ? ', expect matches' : ''}`);
        } catch (error) {
          row('FAIL', `connect ${label}`, `${error.code ?? 'error'}: ${error.message}`);
          continue;
        }
        try {
          const reachable = (await run(home, REACHABLE)).map(([database]) => database);
          const system = reachable.filter((database) => SYSTEM_DATABASES.has(database));
          if (system.length) row('INFO', `databases ${label} system`, `reachable system databases: ${system.join(', ')}`);
          for (const database of reachable.filter((d) => !SYSTEM_DATABASES.has(d))) {
            if (!allowed(database)) {
              row('FAIL', `databases ${label}`, `${database} is reachable but outside the allow-list ${binding.databases.join(', ')}`);
              continue;
            }
            if (role !== 'read') continue;
            const changing = (await run(database, GRANTS)).map(([permission]) => permission).filter((permission) => CHANGING.test(permission));
            const checked = `checked ${database}`;
            if (changing.length === 0) row('PASS', `grants ${label}`, `${checked}: no permission that changes data`);
            else if (binding.readMode === 'filtered-admin') row('WARN', `grants ${label}`, `${checked}: ${changing.join(', ')} (filtered-admin: the reject list, not the login, keeps reads read-only)`);
            else row('FAIL', `grants ${label}`, `${checked}: ${changing.join(', ')}; remove those grants from the principal`);
          }
          if (role === 'read') {
            const linked = (await run(home, LINKED)).map(([server]) => server);
            if (linked.length) row('WARN', `linked servers ${name}`, `${linked.join(', ')}; a read can reach them through four-part names`);
          }
          if (role === 'write' && binding.scripts?.mode === 'approve') {
            const grant = dmvGrant(major ?? 0);
            const [[held] = []] = await run(home, `SELECT HAS_PERMS_BY_NAME(NULL, NULL, '${grant}') AS held;`);
            row(held === 1 ? 'PASS' : 'FAIL', `dmv permission ${name}`, `${grant} is ${held === 1 ? 'held' : 'missing'}; script signatures need it`);
          }
        } catch (error) {
          row('FAIL', `grants ${label}`, `${error.code ?? 'error'}: ${error.message}`);
        }
      }
    }
  } finally {
    await pools.close();
    await secrets.close();
    rmSync(helperDir, { recursive: true, force: true });
  }
  return rows;
}
