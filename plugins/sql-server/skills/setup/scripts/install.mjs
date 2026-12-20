import { spawn as nodeSpawn, spawnSync } from 'node:child_process';
import { cpSync, existsSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, renameSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, isAbsolute, join, relative, resolve, sep } from 'node:path';
import { createInterface } from 'node:readline';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { findOnPath } from './register.mjs';

const PLUGIN_ROOT = fileURLToPath(new URL('./', import.meta.resolve('#package')));
const NPM_CI = ['ci', '--omit=dev', '--ignore-scripts', '--no-audit', '--no-fund'];
const URL_LITERAL = /new URL\(\s*(['"])([^'"]+)\1\s*,\s*import\.meta\.url\s*\)/g;
const RESOLVE_LITERAL = /import\.meta\.resolve\(\s*(['"])(#[^'"]+)\1\s*\)/g;
const CMD_UNQUOTABLE = /["%\u0000-\u001F]/;

/**
 * @typedef {{ ok: true } | { ok: false, reason: string }} Verdict
 * @typedef {(stagingDir: string) => Verdict} Installer
 * @typedef {{ configPath: string, environments: string[], write?: boolean, approvalOptOut?: boolean, envNames?: string[] }} Launch
 * @typedef {(copyDir: string, launch: Launch) => Promise<Verdict>} Probe
 */

const readJson = (path) => JSON.parse(readFileSync(path, 'utf8'));
const errorText = (error) => error?.code ?? error?.message ?? String(error);

/** Why dataDir cannot hold server copies, or undefined: it must be a non-empty absolute path. */
export const dataDirProblem = (dataDir) =>
  typeof dataDir === 'string' && dataDir !== '' && isAbsolute(dataDir) ? undefined : `the data directory ${JSON.stringify(dataDir)} is not an absolute path`;

/** The data directory layout: the live copy, the one retained copy, staging, and the swap name. */
const layout = (dataDir) => {
  const problem = dataDirProblem(dataDir);
  if (problem !== undefined) throw new TypeError(problem);
  const live = join(resolve(dataDir), 'server');
  return { live, previous: `${live}.previous`, next: `${live}.next`, swap: `${live}.swap` };
};

/** The stable path every registration names; installs and rollbacks swap what sits behind it. */
export const serverLaunchPath = (dataDir) => join(layout(dataDir).live, 'src', 'launch.mjs');

const resolveSubpath = (specifier, imports) => {
  if (typeof imports[specifier] === 'string') return imports[specifier];
  for (const [pattern, mapped] of Object.entries(imports)) {
    if (typeof mapped !== 'string' || !pattern.includes('*')) continue;
    const [prefix, suffix] = pattern.split('*');
    if (specifier.startsWith(prefix) && specifier.endsWith(suffix)) {
      const star = mapped.indexOf('*');
      if (star === -1) return mapped;
      const replacement = specifier.slice(prefix.length, specifier.length - suffix.length);
      return `${mapped.slice(0, star)}${replacement}${mapped.slice(star + 1)}`;
    }
  }
  return undefined;
};

/**
 * What a server copy needs from the source tree: src, the package files, and the top-level path of
 * every `new URL('<literal>', import.meta.url)` or `import.meta.resolve('#...')` in src that
 * resolves outside src.
 *
 * @param {string} sourceRoot
 * @returns {string[]}
 */
export function copySet(sourceRoot) {
  const src = join(sourceRoot, 'src');
  const pkgPath = join(sourceRoot, 'package.json');
  const imports = existsSync(pkgPath) ? (readJson(pkgPath).imports ?? {}) : {};
  const outside = new Set();
  const recordTarget = (absPath) => {
    const target = relative(sourceRoot, absPath);
    const top = target.split(sep)[0];
    if (top !== 'src' && top !== '..' && !isAbsolute(target)) outside.add(top);
  };
  for (const file of readdirSync(src, { recursive: true }).map(String).filter((path) => path.endsWith('.mjs'))) {
    const full = join(src, file);
    const text = readFileSync(full, 'utf8');
    for (const [, , literal] of text.matchAll(URL_LITERAL)) {
      recordTarget(fileURLToPath(new URL(literal, pathToFileURL(full))));
    }
    for (const [, , specifier] of text.matchAll(RESOLVE_LITERAL)) {
      const mapped = resolveSubpath(specifier, imports);
      if (mapped !== undefined) recordTarget(resolve(sourceRoot, mapped));
    }
  }
  return ['src', 'package.json', 'package-lock.json', ...[...outside].sort()];
}

/** @param {string} sourceRoot */
export const dependencies = (sourceRoot) => Object.keys(readJson(join(sourceRoot, 'package.json')).dependencies ?? {});

/** @param {string} dir A server copy or the source tree. */
export function installedVersion(dir) {
  const manifest = join(dir, '.claude-plugin', 'plugin.json');
  if (!existsSync(manifest)) return undefined;
  try {
    return String(readJson(manifest).version);
  } catch {
    return 'unreadable';
  }
}

/** The dependencies the copy's own package.json declares that its node_modules lacks. */
export function missingDependencies(dir) {
  let declared;
  try {
    declared = dependencies(dir);
  } catch {
    return ['package.json'];
  }
  return declared.filter((name) => !existsSync(join(dir, 'node_modules', ...name.split('/'), 'package.json')));
}

const envValue = (env, name) => {
  const key = Object.keys(env).find((candidate) => candidate.toLowerCase() === name.toLowerCase());
  return key === undefined ? undefined : env[key];
};

/**
 * `npm ci` for production dependencies, without install scripts, spawned with no shell. npm is
 * resolved in this process from the absolute PATH directories only, never from a working
 * directory. On win32 npm is a .cmd launcher, so it runs through an absolute cmd.exe as one
 * verbatim `/d /s /c ""<npm.cmd>" ci ..."` line: /s strips only the outer quotes, and the inner
 * quotes keep & ( ) and the like in the path literal (cmd /?; https://nodejs.org/api/child_process.html#spawning-bat-and-cmd-files-on-windows).
 *
 * @param {{ env?: Record<string, string | undefined>, platform?: string, spawn?: typeof spawnSync, isFile?: (path: string) => boolean }} [options]
 * @returns {Installer}
 */
export function npmInstaller({ env = process.env, platform = process.platform, spawn = spawnSync, isFile } = {}) {
  return (stagingDir) => {
    const npm = findOnPath({ env, platform, names: [platform === 'win32' ? 'npm.cmd' : 'npm'], ...(isFile ? { isFile } : {}) });
    if (npm === undefined) return { ok: false, reason: `npm is not on PATH (absolute directories only); npm ci was not run in ${stagingDir}` };
    let file = npm.path;
    let args = NPM_CI;
    let childEnv = env;
    let verbatim = false;
    if (platform === 'win32') {
      if (CMD_UNQUOTABLE.test(npm.path)) {
        return { ok: false, reason: `npm ci was not run in ${stagingDir}: cmd.exe cannot quote the ", % or control character in ${npm.path}` };
      }
      const systemRoot = envValue(env, 'SystemRoot');
      if (!systemRoot) return { ok: false, reason: `npm ci was not run in ${stagingDir}: SystemRoot is not set` };
      const comSpec = envValue(env, 'ComSpec');
      file = comSpec && isAbsolute(comSpec) ? comSpec : join(systemRoot, 'System32', 'cmd.exe');
      args = ['/d', '/s', '/c', `""${npm.path}" ${NPM_CI.join(' ')}"`];
      verbatim = true;
      childEnv = { ...env, SystemRoot: systemRoot };
    }
    const result = spawn(file, args, {
      cwd: stagingDir,
      env: childEnv,
      shell: false,
      windowsHide: true,
      windowsVerbatimArguments: verbatim,
      encoding: 'utf8',
      stdio: ['ignore', 'pipe', 'pipe'],
    });
    if (result.error) return { ok: false, reason: `npm ci could not start in ${stagingDir} through ${file} (${errorText(result.error)})` };
    if (result.status !== 0) return { ok: false, reason: `npm ci exited with status ${result.status} in ${stagingDir}` };
    return { ok: true };
  };
}

const tryRename = (from, to) => {
  try {
    renameSync(from, to);
    return undefined;
  } catch (error) {
    return `could not rename ${from} to ${to} (${errorText(error)})`;
  }
};

/**
 * Runs renames in order; on a failure, undoes the ones done, newest first.
 *
 * @returns {undefined | { failure: string, restored: boolean }}
 */
function renameAll(pairs) {
  const done = [];
  for (const [from, to] of pairs) {
    const failure = tryRename(from, to);
    if (failure === undefined) {
      done.push([from, to]);
      continue;
    }
    const undo = done.reverse().map(([a, b]) => tryRename(b, a)).filter(Boolean);
    if (undo.length === 0) return { failure, restored: true };
    return { failure: `${failure}; restoring the earlier renames also failed: ${undo.join('; ')}`, restored: false };
  }
  return undefined;
}

/**
 * The renames that finish a swap killed between two renames, read from the names alone:
 * 1. server missing, server.next and server.previous present (an install killed after moving server
 *    aside): server.previous back to server, then server.swap back to server.previous;
 * 2. server missing, server.swap present (a rollback killed after moving server aside): server.swap to server;
 * 3. server and server.swap present, server.previous missing (a rollback killed after its second
 *    rename, or an install killed after its first): server.swap back to server.previous.
 * Only server.previous left is no interrupted swap: it is reported as `previousOnly`, never moved here.
 *
 * @returns {{ why?: string, pairs?: string[][], previousOnly?: boolean }}
 */
function interruptedSwap({ live, previous, next, swap }) {
  const has = { live: existsSync(live), previous: existsSync(previous), next: existsSync(next), swap: existsSync(swap) };
  if (!has.live && has.next && has.previous) return { why: 'an interrupted install', pairs: [[previous, live], ...(has.swap ? [[swap, previous]] : [])] };
  if (!has.live && has.swap) return { why: 'an interrupted rollback', pairs: [[swap, live]] };
  if (has.live && has.swap && !has.previous) return { why: 'an interrupted swap', pairs: [[swap, previous]] };
  if (!has.live && has.previous) return { previousOnly: true };
  return {};
}

/** Runs the renames interruptedSwap names. Only install and rollback call this. */
function recoverServerCopy(paths) {
  const { why, pairs } = interruptedSwap(paths);
  if (pairs === undefined) return {};
  const failed = renameAll(pairs);
  if (failed !== undefined) return { failure: `recovering ${paths.live} after ${why} failed: ${failed.failure}` };
  return { recovered: `restored ${pairs.map(([from, to]) => `${from} to ${to}`).join(', then ')} after ${why}` };
}

const previousOnlyReason = ({ live, previous }) =>
  `${live} is missing and only ${previous} is left; run rollback to restore it through its probe, or remove it, then retry`;

/**
 * Installs the source tree's server under dataDir/server, keeping the replaced copy as
 * server.previous. A failed copy, install, verification or swap leaves server and server.previous
 * as they were. A swap killed earlier is recovered first and reported in `recovered`.
 *
 * @param {{ dataDir: string, sourceRoot?: string, installer?: Installer }} input
 * @returns {({ ok: true, outcome: 'unchanged' | 'installed', version: string } | { ok: false, reason: string }) & { recovered?: string }}
 */
export function install(input) {
  const problem = dataDirProblem(input.dataDir);
  if (problem !== undefined) return { ok: false, reason: problem };
  const paths = layout(input.dataDir);
  const { recovered, failure } = recoverServerCopy(paths);
  if (failure !== undefined) return { ok: false, reason: failure };
  if (interruptedSwap(paths).previousOnly) return { ok: false, reason: previousOnlyReason(paths) };
  const result = installSteps(input);
  return recovered === undefined ? result : { ...result, recovered };
}

function installSteps({ dataDir, sourceRoot = PLUGIN_ROOT, installer = npmInstaller() }) {
  const { live, previous, next, swap } = layout(dataDir);
  const version = installedVersion(sourceRoot);
  if (version === undefined || version === 'unreadable') return { ok: false, reason: `${sourceRoot} has no readable .claude-plugin/plugin.json` };
  if (installedVersion(live) === version && missingDependencies(live).length === 0) return { ok: true, outcome: 'unchanged', version };
  if (existsSync(swap)) return { ok: false, reason: `${swap} is left over from an interrupted swap; check it and remove it, then retry` };

  const refuse = (why) => {
    rmSync(next, { recursive: true, force: true });
    return { ok: false, reason: `${why}; ${live} is unchanged` };
  };
  rmSync(next, { recursive: true, force: true });
  try {
    for (const path of copySet(sourceRoot)) {
      mkdirSync(dirname(join(next, path)), { recursive: true });
      cpSync(join(sourceRoot, path), join(next, path), { recursive: true });
    }
  } catch (error) {
    return refuse(`could not stage ${sourceRoot} in ${next} (${errorText(error)})`);
  }
  const installed = installer(next);
  if (!installed.ok) return refuse(installed.reason);
  const staged = installedVersion(next);
  const missing = missingDependencies(next);
  if (staged !== version || missing.length > 0) {
    return refuse(`${next} holds ${staged ?? 'no server'} with ${missing.join(', ') || 'no'} dependencies missing, not ${version} with all of them`);
  }

  const pairs = [
    ...(existsSync(previous) ? [[previous, swap]] : []),
    ...(existsSync(live) ? [[live, previous]] : []),
    [next, live],
  ];
  const swapped = renameAll(pairs);
  if (swapped !== undefined) return swapped.restored ? refuse(swapped.failure) : { ok: false, reason: swapped.failure };
  rmSync(swap, { recursive: true, force: true });
  return { ok: true, outcome: 'installed', version };
}

/**
 * The environment a probe runs with: the PATH, SystemRoot and the registration's forwarded names only.
 *
 * @param {Record<string, string | undefined>} env
 * @param {string[]} envNames
 */
export function probeEnvironment(env, envNames = []) {
  const kept = {};
  for (const name of ['PATH', 'SystemRoot', ...envNames]) {
    const key = Object.keys(env).find((candidate) => (process.platform === 'win32' ? candidate.toLowerCase() === name.toLowerCase() : candidate === name));
    if (key !== undefined && env[key] !== undefined) kept[key] = env[key];
  }
  return kept;
}

/**
 * Starts the copy's launch.mjs with the registration's own tail (--write and --no-approval as
 * registered) and asks describe_environments, which reaches no database. The probe gets its own
 * empty --data-dir, so it never publishes reload state or reads a cache under the real one, and an
 * environment holding only PATH, SystemRoot and the forwarded names. The copy cannot load the
 * config when it exits before answering or answers config-invalid. The process is always ended
 * before this returns.
 *
 * @type {(copyDir: string, launch: Launch & { spawn?: typeof nodeSpawn, timeoutMs?: number, env?: Record<string, string | undefined> }) => Promise<Verdict>}
 */
export async function probeCopy(
  copyDir,
  { configPath, environments, write = false, approvalOptOut = false, envNames = [], env = process.env, spawn = nodeSpawn, timeoutMs = 15000 },
) {
  const cwd = mkdtempSync(join(tmpdir(), 'sql-server-setup-probe-'));
  const probeData = join(cwd, 'data');
  mkdirSync(probeData);
  const args = [
    join(copyDir, 'src', 'launch.mjs'),
    '--config',
    configPath,
    '--data-dir',
    probeData,
    ...environments.flatMap((name) => ['--environment', name]),
    ...(write ? ['--write'] : []),
    ...(approvalOptOut ? ['--no-approval'] : []),
  ];
  let child;
  try {
    child = spawn(process.execPath, args, { cwd, env: probeEnvironment(env, envNames), stdio: ['pipe', 'pipe', 'ignore'], shell: false, windowsHide: true });
    const exited = new Promise((settle) => child.once('close', (code, signal) => settle({ code, signal })));
    const verdict = await new Promise((settle) => {
      const timer = setTimeout(() => settle({ ok: false, reason: `${copyDir} did not answer within ${timeoutMs} ms` }), timeoutMs);
      const done = (value) => {
        clearTimeout(timer);
        settle(value);
      };
      child.once('error', (error) => done({ ok: false, reason: `${copyDir} could not start (${errorText(error)})` }));
      exited.then(({ code, signal }) => done({ ok: false, reason: `${copyDir} exited before answering (exit ${code ?? signal})` }));
      createInterface({ input: child.stdout }).on('line', (line) => {
        let message;
        try {
          message = JSON.parse(line);
        } catch {
          return;
        }
        if (message.id !== 2) return;
        if (message.error) return done({ ok: false, reason: `${copyDir} answered describe_environments with error ${message.error.code}: ${message.error.message}` });
        const { isError, structuredContent, content } = message.result ?? {};
        if (!isError) return done({ ok: true });
        return done({ ok: false, reason: `${copyDir} refused describe_environments: ${structuredContent?.code ?? 'error'}: ${content?.[0]?.text ?? ''}` });
      });
      child.stdin.on('error', () => {});
      child.stdin.write(`${JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'initialize', params: { protocolVersion: '2025-11-25', capabilities: {}, clientInfo: { name: 'sql-server-setup', version: '1' } } })}\n`);
      child.stdin.write(`${JSON.stringify({ jsonrpc: '2.0', id: 2, method: 'tools/call', params: { name: 'describe_environments', arguments: {} } })}\n`);
    });
    if (child.exitCode === null && child.signalCode === null) {
      child.stdin.end();
      child.kill();
    }
    await exited;
    return verdict;
  } finally {
    rmSync(cwd, { recursive: true, force: true });
  }
}

/**
 * Swaps server and server.previous, so the copy rolled away from becomes the new previous; with
 * server missing and only server.previous left, puts that copy back. Either way the copy going
 * live is probed first with the registration's tail. Refuses, changing nothing, with no previous
 * copy, with a staging or swap directory left over, or when the probe says the previous copy
 * cannot load the current config. A swap killed earlier is recovered first and reported in `recovered`.
 *
 * @param {{ dataDir: string, probe?: Probe } & Launch} input
 * @returns {Promise<({ ok: true, restoredVersion: string | undefined, previousVersion: string | undefined } | { ok: false, reason: string }) & { recovered?: string }>}
 */
export async function rollback(input) {
  const problem = dataDirProblem(input.dataDir);
  if (problem !== undefined) return { ok: false, reason: problem };
  const { recovered, failure } = recoverServerCopy(layout(input.dataDir));
  if (failure !== undefined) return { ok: false, reason: failure };
  const result = await rollbackSteps(input);
  return recovered === undefined ? result : { ...result, recovered };
}

async function rollbackSteps({ dataDir, probe = probeCopy, ...launch }) {
  const { live, previous, next, swap } = layout(dataDir);
  if (!existsSync(previous)) return { ok: false, reason: `no previous copy at ${previous}; nothing changed` };
  const leftover = [next, swap].find((path) => existsSync(path));
  if (leftover !== undefined) return { ok: false, reason: `${leftover} is left over from an interrupted install or rollback; check it and remove it, then retry` };
  const verdict = await probe(previous, launch);
  if (!verdict.ok) return { ok: false, reason: `the previous copy cannot load the current config, so nothing changed: ${verdict.reason}` };
  const pairs = existsSync(live) ? [[live, swap], [previous, live], [swap, previous]] : [[previous, live]];
  const swapped = renameAll(pairs);
  if (swapped !== undefined) return { ok: false, reason: swapped.restored ? `${swapped.failure}; ${live} is unchanged` : swapped.failure };
  return { ok: true, restoredVersion: installedVersion(live), previousVersion: installedVersion(previous) };
}

/**
 * The live copy against the plugin version, read without renaming anything: none, current,
 * rolled-back (the previous copy is the plugin version), other-version, or invalid (dataDir is not
 * absolute). `interrupted` names a swap killed between renames, which install or rollback finishes;
 * `previousOnly` marks a missing live copy with only server.previous left, which rollback restores.
 *
 * @param {{ dataDir: string, pluginVersion: string }} input
 */
export function serverCopyState({ dataDir, pluginVersion }) {
  const problem = dataDirProblem(dataDir);
  if (problem !== undefined) return { state: 'invalid', reason: problem };
  const paths = layout(dataDir);
  const { why, previousOnly } = interruptedSwap(paths);
  const liveVersion = installedVersion(paths.live);
  const previousVersion = installedVersion(paths.previous);
  let state = 'other-version';
  if (liveVersion === undefined) state = 'none';
  else if (liveVersion === pluginVersion) state = 'current';
  else if (previousVersion === pluginVersion) state = 'rolled-back';
  return {
    state,
    liveVersion,
    previousVersion,
    missingDependencies: liveVersion === undefined ? [] : missingDependencies(paths.live),
    ...(why === undefined ? {} : { interrupted: why }),
    ...(previousOnly ? { previousOnly: true } : {}),
  };
}
