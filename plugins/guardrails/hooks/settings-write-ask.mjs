#!/usr/bin/env node

import { execFileSync } from 'node:child_process';
import { existsSync, lstatSync, readFileSync, realpathSync, statSync } from 'node:fs';
import { posix } from 'node:path';

const slash = (p) => String(p || '').replace(/\\/g, '/').replace(/\/+$/, '');
const tidy = (p, home) => {
  let s = slash(p);
  if (home && (s === '~' || s.startsWith('~/'))) s = `${home}${s.slice(1)}`;
  return s ? slash(posix.normalize(s)) : '';
};

function realOf(p) {
  let head = p;
  let tail = '';
  while (head !== '') {
    try {
      lstatSync(head);
      break;
    } catch {
      const cut = head.lastIndexOf('/');
      tail = `${head.slice(cut)}${tail}`;
      head = head.slice(0, Math.max(cut, 0));
    }
  }
  if (head === '') return p;
  try {
    return slash(`${slash(realpathSync(head))}${tail}`);
  } catch {
    return p;
  }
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
const parent = (p) => p.slice(0, Math.max(p.lastIndexOf('/'), 0));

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

function hooksPathOf(configText) {
  let section = '';
  let value = null;
  for (const line of configText.split(/\r?\n/)) {
    const head = /^\s*\[\s*([^\]\s"]+)/.exec(line);
    if (head) section = head[1].toLowerCase();
    const kv = /^\s*(?:\[[^\]]*\]\s*)?hookspath\s*=\s*(.*?)\s*$/i.exec(line);
    if (kv && section === 'core') value = kv[1].replace(/^"(.*)"$/, '$1');
  }
  return value;
}

function resolveHooksPath(value, base, home) {
  if (!value) return '';
  const v = slash(value);
  if (v.startsWith('~/')) return home ? `${home}${v.slice(1)}` : '';
  if (/^(\/|[A-Za-z]:\/)/.test(v)) return v;
  return base ? `${base}/${v}` : '';
}

function gitDirOf(dir) {
  if (isFile(`${dir}/HEAD`) && isDir(`${dir}/objects`) && isDir(`${dir}/refs`)) return dir;
  return '';
}

function gitFile(target, home) {
  const globalCfg = slash(process.env.GIT_CONFIG_GLOBAL);
  const xdg = slash(process.env.XDG_CONFIG_HOME) || (home && `${home}/.config`);
  const configFiles = [home && `${home}/.gitconfig`, xdg && `${xdg}/git/config`, globalCfg]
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

  const globalText = configFiles.map(read).join('\n');
  const globalHooks = resolveHooksPath(hooksPathOf(globalText), '', home);
  if (globalHooks && under(target, globalHooks)) return true;

  for (let d = parent(target); d !== ''; d = parent(d)) {
    const dotGit = `${d}/.git`;
    if (!existsSync(dotGit)) continue;
    let gitDir = dotGit;
    if (isFile(dotGit)) {
      const m = /^gitdir:\s*(.+?)\s*$/m.exec(read(dotGit));
      if (!m) break;
      gitDir = slash(m[1]).startsWith('/') || /^[A-Za-z]:\//.test(slash(m[1])) ? slash(m[1]) : `${d}/${slash(m[1])}`;
    }
    const common = slash(read(`${gitDir}/commondir`).trim());
    const commonDir = common ? (common.startsWith('/') ? common : `${gitDir}/${common}`) : gitDir;
    if (under(target, `${commonDir}/hooks`) || lower(target) === lower(`${commonDir}/config`)) return true;
    const local = hooksPathOf([globalText, read(`${commonDir}/config`), read(`${gitDir}/config.worktree`)].join('\n'));
    const hooks = resolveHooksPath(local, d, home);
    return Boolean(hooks) && under(target, hooks);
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
    const target = tidy(payload.tool_input?.file_path || payload.tool_input?.notebook_path, home);
    if (!target) process.exit(0);

    const userDir = slash(process.env.CLAUDE_CONFIG_DIR) || (home && `${home}/.claude`);
    const cwd = slash(payload.cwd);
    const hit = (t) => settingsFile(t, cwd, userDir) || agentHookFile(t, home, userDir) || gitFile(t, home);
    const real = realOf(target);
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
