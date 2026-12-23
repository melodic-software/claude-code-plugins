import { readFileSync, statSync } from 'node:fs';
import { homedir } from 'node:os';
import { isAbsolute, join, resolve } from 'node:path';
import { mergeDefaults } from '#src/kernel/config/merge.mjs';

/**
 * Where each settings scope lives (https://code.claude.com/docs/en/settings#settings-files): user
 * under CLAUDE_CONFIG_DIR or ~/.claude, project and local under the project's .claude, managed at
 * the per-OS system path.
 *
 * @param {{ env?: Record<string, string | undefined>, projectDir: string, platform?: string, home?: string }} input
 */
export function settingsFiles({ env = process.env, projectDir, platform = process.platform, home = homedir() }) {
  const managed = {
    win32: 'C:\\Program Files\\ClaudeCode\\managed-settings.json',
    darwin: '/Library/Application Support/ClaudeCode/managed-settings.json',
  }[platform] ?? '/etc/claude-code/managed-settings.json';
  return [
    { scope: 'user', file: join(env.CLAUDE_CONFIG_DIR || join(home, '.claude'), 'settings.json'), root: undefined },
    { scope: 'project', file: join(projectDir, '.claude', 'settings.json'), root: projectDir },
    { scope: 'local', file: join(projectDir, '.claude', 'settings.local.json'), root: projectDir },
    { scope: 'managed', file: managed, root: undefined },
  ];
}

/** Each scope's parsed settings; an absent file is skipped and an unreadable one is reported. */
export function readSettings(files, readFile = (path) => readFileSync(path, 'utf8')) {
  return files.flatMap(({ scope, file, root }) => {
    let text;
    try {
      text = readFile(file);
    } catch (error) {
      return error?.code === 'ENOENT' ? [] : [{ scope, file, root, unreadable: error.code ?? error.message }];
    }
    try {
      return [{ scope, file, root, settings: JSON.parse(text) }];
    } catch {
      return [{ scope, file, root, unreadable: 'not JSON' }];
    }
  });
}

const posix = (path, platform) => {
  const forward = path.replaceAll('\\', '/');
  return platform === 'win32' ? forward.replace(/^([A-Za-z]):/, (_, drive) => `/${drive.toLowerCase()}`) : forward;
};

const globToRegExp = (glob) =>
  new RegExp(
    `^${glob
      .split(/(\*\*\/|\*\*|\*|\?)/)
      .map((part) => ({ '**/': '(?:.*/)?', '**': '.*', '*': '[^/]*', '?': '[^/]' })[part] ?? part.replace(/[.+^${}()|[\]\\]/g, '\\$&'))
      .join('')}$`,
  );

/**
 * Whether an Edit rule pattern covers an absolute path, per the permissions page's anchors
 * (https://code.claude.com/docs/en/permissions#read-and-edit): `//p` from the filesystem root, `~/p`
 * from the home directory, `/p` from the project root of a project or local settings file. A
 * pattern this cannot anchor (a bare relative one, or `/p` in user or managed settings) covers
 * nothing here, so its path reads WARN, never a PASS that may not hold. A pattern covers a path
 * when it matches the path or one of its parent directories.
 */
export function ruleCovers(pattern, path, { root, home = homedir(), platform = process.platform }) {
  let anchored;
  if (pattern.startsWith('//')) anchored = pattern.slice(1);
  else if (pattern.startsWith('~/')) anchored = `${posix(home, platform)}/${pattern.slice(2)}`;
  else if (pattern.startsWith('/') && root !== undefined) anchored = `${posix(root, platform)}${pattern}`;
  else return false;
  const fold = (text) => (platform === 'win32' ? text.toLowerCase() : text);
  const matcher = globToRegExp(fold(anchored.replace(/\/+$/, '')));
  const parts = fold(posix(resolve(path), platform)).split('/');
  for (let end = parts.length; end > 1; end -= 1) {
    if (matcher.test(parts.slice(0, end).join('/'))) return true;
  }
  return false;
}

const EDIT_RULE = /^Edit\((.+)\)$/;

/** Every Edit deny rule in effect, with the scope it comes from. */
export const editDenyRules = (scopes) =>
  scopes.flatMap(({ scope, root, settings }) =>
    (settings?.permissions?.deny ?? []).flatMap((rule) => {
      const match = EDIT_RULE.exec(String(rule));
      return match ? [{ scope, root, rule: String(rule), pattern: match[1] }] : [];
    }),
  );

const refsOf = (auth) => (auth?.type === 'sql-login' ? [auth.user, auth.password] : []);

/** Every secret reference an environment holds: its read principal's, then its write principal's. */
export const secretRefsOf = (entry) => [...refsOf(entry.auth), ...refsOf(entry.write?.auth)];

const isFile = (path) => isAbsolute(path) && Boolean(statSync(path, { throwIfNoEntry: false })?.isFile());

/**
 * The paths whose contents control what a registration reaches (S107): the config, .claude.json,
 * each command secret's argv[0] and each later argument that is an existing file, each
 * connection.caFile, and audit.dir with its contents.
 *
 * @param {{ configFile: string, claudeJson: string, config?: object }} input
 * @returns {Array<{ kind: string, path: string }>}
 */
export function controllingPaths({ configFile, claudeJson, config }) {
  const paths = [
    { kind: 'config', path: configFile },
    { kind: '.claude.json', path: claudeJson },
  ];
  const add = (kind, path) => {
    if (!paths.some((known) => known.path === path)) paths.push({ kind, path });
  };
  for (const entry of Object.values(config?.environments ?? {})) {
    for (const ref of secretRefsOf(entry)) {
      if (!Array.isArray(ref?.command)) continue;
      add('command argv[0]', ref.command[0]);
      for (const argument of ref.command.slice(1)) if (isFile(argument)) add('command argument', argument);
    }
    const caFile = mergeDefaults(config.defaults, entry).connection?.caFile;
    if (typeof caFile === 'string') add('connection.caFile', caFile);
  }
  if (typeof config?.audit?.dir === 'string') add('audit.dir and its contents', config.audit.dir);
  return paths;
}

const BASH_RULE = /^Bash\((.*)\)$/;
/** The claude subcommands that store an MCP registration (https://code.claude.com/docs/en/mcp). */
const REGISTERING = ['claude mcp add', 'claude mcp add-json', 'claude mcp add-from-claude-desktop'];
/** Settings scopes whose files live in the project, which the agent can edit. */
const IN_PROJECT = new Set(['project', 'local']);

/**
 * Whether a Bash rule matches every invocation of a command, whatever its arguments: a bare `Bash`;
 * a trailing `:*` or ` *` after the command or a word prefix of it; a bare trailing `*` after any
 * text prefix of it. A rule with no trailing wildcard matches one exact command line, never every
 * argument list. Rule syntax: https://code.claude.com/docs/en/permissions
 */
export const coversCommand = (rule, command) => {
  if (rule.trim() === 'Bash') return true;
  const body = BASH_RULE.exec(rule.trim())?.[1]?.trim();
  if (body === undefined) return false;
  const spaced = /(?::\*| \*)$/.exec(body);
  if (spaced) {
    const prefix = body.slice(0, spaced.index).trim();
    return prefix === '' || command === prefix || command.startsWith(`${prefix} `);
  }
  return body.endsWith('*') && command.startsWith(body.slice(0, -1));
};

const inProjectNote = (scope) => (IN_PROJECT.has(scope) ? `; ${scope} settings live in the project, which the agent can edit` : '');

/**
 * The deny-set rows (S107): PASS per controlling path an Edit deny rule covers, naming the rule and
 * scope; WARN per path none covers; WARN when no deny or ask rule reaches `claude mcp add` through
 * Bash; INFO on the sandbox; INFO naming the Edit rule to keep on the config (S142), not verified.
 *
 * @param {{ paths: Array<{ kind: string, path: string }>, scopes: ReturnType<typeof readSettings>, configFile: string, platform?: string, home?: string }} input
 */
export function denySetRows({ paths, scopes, configFile, platform = process.platform, home = homedir() }) {
  const rows = [];
  for (const { scope, file, unreadable } of scopes.filter((s) => s.unreadable)) rows.push({ status: 'WARN', item: 'settings', detail: `${scope} settings ${file} could not be read (${unreadable})` });
  const rules = editDenyRules(scopes);
  for (const { kind, path } of paths) {
    const hit = rules.find(({ pattern, root }) => ruleCovers(pattern, path, { root, home, platform }));
    rows.push(
      hit
        ? { status: 'PASS', item: `deny-set ${kind}`, detail: `${path} is covered by ${hit.rule} in ${hit.scope} settings${inProjectNote(hit.scope)}` }
        : { status: 'WARN', item: `deny-set ${kind}`, detail: `${path} has no Edit deny rule in any settings scope, so file tools can change it` },
    );
  }
  const bashRules = scopes.flatMap(({ scope, settings }) => ['deny', 'ask'].flatMap((list) => (settings?.permissions?.[list] ?? []).map((rule) => ({ scope, list, rule: String(rule) }))));
  const covering = REGISTERING.map((command) => ({ command, hit: bashRules.find(({ rule }) => coversCommand(rule, command)) }));
  const open = covering.filter(({ hit }) => hit === undefined).map(({ command }) => command);
  rows.push(
    open.length === 0
      ? {
          status: 'PASS',
          item: 'deny-set claude mcp add',
          detail: covering.map(({ command, hit }) => `${command} by ${hit.rule} (${hit.list}, ${hit.scope} settings${inProjectNote(hit.scope)})`).join('; '),
        }
      : {
          status: 'WARN',
          item: 'deny-set claude mcp add',
          detail: `no deny or ask rule covers ${open.join(', ')} with any arguments, so an agent with Bash can widen a registration itself; Bash(claude mcp add*) covers all three`,
        },
  );
  if (platform === 'win32') {
    rows.push({ status: 'INFO', item: 'sandbox', detail: 'unavailable on native Windows; the deny rules above are the only file guard here' });
  } else {
    const on = scopes.some(({ settings }) => Object.is(settings?.sandbox?.enabled, true));
    const retryOff = scopes.some(({ settings }) => Object.is(settings?.sandbox?.allowUnsandboxedCommands, false));
    rows.push({
      status: 'INFO',
      item: 'sandbox',
      detail: `${on ? 'on' : 'off'}${on && retryOff ? ', unsandboxed retry off' : ''}; recommended: sandbox.enabled true with sandbox.allowUnsandboxedCommands false`,
    });
  }
  rows.push({
    status: 'INFO',
    item: 'edit-deny rule to keep',
    detail: `keep Edit(/${posix(resolve(configFile), platform)}) in a deny list (user or managed settings); this row does not check it`,
  });
  return rows;
}
