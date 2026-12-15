#!/usr/bin/env node

import { execFileSync } from 'node:child_process';
import { existsSync, lstatSync, readFileSync, readlinkSync, statSync } from 'node:fs';
import { posix } from 'node:path';

const slash = (p) => String(p || '').replace(/\\/g, '/').replace(/\/+$/, '');
const isAbs = (p) => /^(\/|[A-Za-z]:\/)/.test(p);
const expandHome = (p, home) => (home && (p === '~' || p.startsWith('~/')) ? `${home}${p.slice(1)}` : p);
const lexical = (p) => (p ? slash(posix.normalize(p)) : '');
const parent = (p) => p.slice(0, Math.max(p.lastIndexOf('/'), 0));

function physicalOf(p, depth = 0) {
  const drive = /^[A-Za-z]:/.exec(p)?.[0] ?? '';
  const parts = p.slice(drive.length).split('/');
  let cur = drive;
  for (let i = 0; i < parts.length; i += 1) {
    const part = parts[i];
    if (part === '' || part === '.') continue;
    if (part === '..') {
      cur = parent(cur) || drive;
      continue;
    }
    const next = `${cur}/${part}`;
    let st;
    try {
      st = lstatSync(next);
    } catch {
      return lexical([next, ...parts.slice(i + 1)].join('/'));
    }
    if (st.isSymbolicLink() && depth < 40) {
      const link = slash(readlinkSync(next));
      const rest = parts.slice(i + 1).join('/');
      const base = isAbs(link) ? link : `${cur}/${link}`;
      return physicalOf(rest ? `${base}/${rest}` : base, depth + 1);
    }
    cur = next;
  }
  return cur || '/';
}

const MANAGED_DIRS = [
  '/Library/Application Support/ClaudeCode',
  '/etc/claude-code',
  `${slash(process.env.PROGRAMFILES) || 'C:/Program Files'}/ClaudeCode`,
];

function localSettingsRoot(cwd) {
  try {
    const [top, common] = execFileSync('git', ['--no-pager', '-c', 'core.fsmonitor=false',
      '-c', 'core.hooksPath=/dev/null', '-C', cwd, 'rev-parse', '--path-format=absolute',
      '--show-toplevel', '--git-common-dir'], {
      encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'], timeout: 2000,
    }).split('\n').map(slash);
    return /\/\.git$/i.test(common) ? common.slice(0, -5) : top;
  } catch {
    return '';
  }
}

const lower = (p) => p.toLowerCase();
const under = (p, dir) => dir !== '' && (lower(p) === lower(dir) || lower(p).startsWith(`${lower(dir)}/`));
const isFile = (p) => { try { return statSync(p).isFile(); } catch { return false; } };
const isDir = (p) => { try { return statSync(p).isDirectory(); } catch { return false; } };
const read = (p) => { try { return readFileSync(p, 'utf8'); } catch { return ''; } };

function settingsFile(target, cwd, userDir) {
  const name = /\/(settings(\.local)?\.json|managed-settings(\.d\/[^/]+)?\.json)$/i.exec(target)?.[1];
  if (!name) return false;
  const dir = target.slice(0, -name.length - 1).toLowerCase();
  const inDir = (d) => d !== '' && dir === d.toLowerCase();
  if (/^managed/i.test(name)) return MANAGED_DIRS.some(inDir);
  if (inDir(userDir)) return true;
  const atRoot = (r) => inDir(r && `${r}/.claude`);
  return atRoot(slash(process.env.CLAUDE_PROJECT_DIR)) || atRoot(cwd)
    || (/local/i.test(name) && cwd !== '' && atRoot(localSettingsRoot(cwd)));
}

function agentHookFile(target, home, userDir) {
  const configHomes = [slash(process.env.XDG_CONFIG_HOME), home && `${home}/.config`];
  if (configHomes.some((c) => c && under(target, `${c}/agent-hooks`))) return true;
  return [userDir, home && `${home}/.claude`].some((u) => u && (under(target, `${u}/hooks`)
    || under(target, `${u}/plugins/cache`)
    || under(target, `${u}/plugins/marketplaces`)
    || lower(target) === lower(`${u}/plugins/installed_plugins.json`)
    || lower(target) === lower(`${u}/plugins/known_marketplaces.json`)
    || (under(target, `${u}/plugins/data`) && /\/hooks(\/|$)/i.test(target.slice(u.length + 13)))));
}

// Value syntax per https://git-scm.com/docs/git-config#_syntax
function configValue(raw) {
  let value = '';
  let quoted = false;
  let space = '';
  for (let i = 0; i < raw.length; i += 1) {
    const c = raw[i];
    if (c === '\\') {
      const esc = { n: '\n', t: '\t', b: '\b', '"': '"', '\\': '\\' }[raw[i + 1]];
      if (esc === undefined) return null;
      value += space + esc;
      space = '';
      i += 1;
    } else if (c === '"') {
      quoted = !quoted;
      value += space;
      space = '';
    } else if (!quoted && (c === '#' || c === ';')) {
      break;
    } else if (!quoted && (c === ' ' || c === '\t')) {
      if (value !== '') space += c;
    } else {
      value += space + c;
      space = '';
    }
  }
  return value;
}

function hooksPathOf(configText) {
  let section = '';
  let value = null;
  const lines = configText.split(/\r?\n/);
  for (let i = 0; i < lines.length; i += 1) {
    let line = lines[i];
    const head = /^\s*\[\s*([^\]\s"]+)(\s+"(?:[^"\\]|\\.)*")?\s*\]\s*(.*)$/.exec(line);
    if (head) {
      section = head[2] ? '' : head[1].toLowerCase();
      line = head[3];
    }
    const kv = /^\s*([A-Za-z][A-Za-z0-9-]*)\s*=\s*(.*)$/.exec(line);
    if (!kv || section !== 'core' || kv[1].toLowerCase() !== 'hookspath') continue;
    let rest = kv[2];
    while (/(^|[^\\])(\\\\)*\\$/.test(rest) && i + 1 < lines.length) {
      i += 1;
      rest = rest.slice(0, -1) + lines[i];
    }
    value = configValue(rest);
  }
  return value;
}

function lastHooksPath(files) {
  let value = null;
  for (const f of files) {
    const v = hooksPathOf(read(f));
    if (v !== null) value = v;
  }
  return value;
}

function resolveHooksPath(value, base, home) {
  if (!value) return '';
  const v = expandHome(slash(value), home);
  if (isAbs(v)) return lexical(v);
  return base ? lexical(`${base}/${v}`) : '';
}

function gitDirOf(dir) {
  if (isFile(`${dir}/HEAD`) && isDir(`${dir}/objects`) && isDir(`${dir}/refs`)) return dir;
  return '';
}

function repoOf(start) {
  for (let d = start; d !== ''; d = parent(d)) {
    const dotGit = `${d}/.git`;
    if (!existsSync(dotGit)) continue;
    let gitDir = dotGit;
    if (isFile(dotGit)) {
      const m = /^gitdir:\s*(.+?)\s*$/m.exec(read(dotGit));
      if (!m) return null;
      gitDir = isAbs(slash(m[1])) ? slash(m[1]) : `${d}/${slash(m[1])}`;
    }
    const common = slash(read(`${gitDir}/commondir`).trim());
    const commonDir = common ? (isAbs(common) ? common : lexical(`${gitDir}/${common}`)) : gitDir;
    return { top: d, gitDir, commonDir };
  }
  return null;
}

function gitFile(target, home, cwd) {
  const globalCfg = slash(process.env.GIT_CONFIG_GLOBAL);
  const configFiles = [home && `${home}/.gitconfig`, home && `${home}/.config/git/config`,
    slash(process.env.XDG_CONFIG_HOME) && `${slash(process.env.XDG_CONFIG_HOME)}/git/config`, globalCfg]
    .filter((f) => f && f !== '/dev/null');
  if (configFiles.some((f) => lower(f) === lower(target))) return true;
  if (/\/config\.worktree$/i.test(target)) return true;
  if (/\/\.git\/(config$|hooks(\/|$))/i.test(target)) return true;
  if (/\/(\.githooks|\.husky)(\/|$)/i.test(target)) return true;

  for (let d = parent(target); d !== ''; d = parent(d)) {
    const gitDir = gitDirOf(d);
    if (gitDir && (under(target, `${gitDir}/hooks`) || lower(target) === lower(`${gitDir}/config`))) {
      return true;
    }
  }

  const globalHooks = resolveHooksPath(lastHooksPath(configFiles), '', home);
  if (globalHooks && under(target, globalHooks)) return true;

  for (const repo of [repoOf(parent(target)), cwd ? repoOf(cwd) : null]) {
    if (!repo) continue;
    if (under(target, `${repo.commonDir}/hooks`) || lower(target) === lower(`${repo.commonDir}/config`)) return true;
    const local = lastHooksPath([...configFiles, `${repo.commonDir}/config`, `${repo.gitDir}/config.worktree`]);
    const hooks = resolveHooksPath(local, repo.top, home);
    if (hooks && under(target, hooks)) return true;
  }
  return false;
}

let raw = '';
process.stdin.on('data', (d) => { raw += d; });
process.stdin.on('end', () => {
  try {
    const payload = JSON.parse(raw);
    if ((process.env.CLAUDE_PLUGIN_OPTION_SETTINGS_WRITE_ASK_ENABLED || 'true') === 'false') {
      process.exit(0);
    }
    const tool = payload.tool_name || '';
    if (!['Write', 'Edit', 'MultiEdit', 'NotebookEdit'].includes(tool)) process.exit(0);
    const home = slash(process.env.HOME || process.env.USERPROFILE);
    const given = expandHome(slash(payload.tool_input?.file_path || payload.tool_input?.notebook_path), home);
    const target = lexical(given);
    if (!target) process.exit(0);

    const userDir = slash(process.env.CLAUDE_CONFIG_DIR) || (home && `${home}/.claude`);
    const cwd = slash(payload.cwd);
    const hit = (t) => settingsFile(t, cwd, userDir) || agentHookFile(t, home, userDir) || gitFile(t, home, cwd);
    const real = isAbs(given) ? physicalOf(given) : target;
    const live = hit(target) || (real !== target && hit(real));
    if (!live) process.exit(0);

    const reason = 'guardrails: this edit changes a Claude Code settings file, a hook, the installed plugin '
      + 'cache, or a git hook or git config file, which run or configure code in every future session, so it '
      + 'was refused. Do not retry it another way. If it is still needed, show the owner the file and the '
      + 'exact change so they can make it themselves.';

    process.stdout.write(JSON.stringify({
      hookSpecificOutput: {
        hookEventName: 'PreToolUse',
        permissionDecision: 'deny',
        permissionDecisionReason: reason,
      },
    }));
    process.exit(0);
  } catch {
    process.exit(0);
  }
});
