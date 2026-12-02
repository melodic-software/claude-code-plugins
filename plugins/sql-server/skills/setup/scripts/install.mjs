import { spawn as nodeSpawn, spawnSync } from 'node:child_process';
import { cpSync, existsSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, renameSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, isAbsolute, join, relative, resolve, sep } from 'node:path';
import { createInterface } from 'node:readline';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { findOnPath } from './register.mjs';

const PLUGIN_ROOT = fileURLToPath(new URL('../../../', import.meta.url));
const NPM_CI = ['ci', '--omit=dev', '--ignore-scripts', '--no-audit', '--no-fund'];
const URL_LITERAL = /new URL\(\s*(['"])([^'"]+)\1\s*,\s*import\.meta\.url\s*\)/g;

/**
 * @typedef {{ ok: true } | { ok: false, reason: string }} Verdict
 * @typedef {(stagingDir: string) => Verdict} Installer
 * @typedef {(copyDir: string, launch: { configPath: string, environments: string[] }) => Promise<Verdict>} Probe
 */

const readJson = (path) => JSON.parse(readFileSync(path, 'utf8'));
const errorText = (error) => error?.code ?? error?.message ?? String(error);

/** The data directory layout: the live copy, the one retained copy, staging, and the swap name. */
const layout = (dataDir) => {
  const live = join(resolve(dataDir), 'server');
  return { live, previous: `${live}.previous`, next: `${live}.next`, swap: `${live}.swap` };
};

/** The stable path every registration names; installs and rollbacks swap what sits behind it. */
export const serverLaunchPath = (dataDir) => join(layout(dataDir).live, 'src', 'launch.mjs');

/**
 * What a server copy needs from the source tree: src, the package files, and the top-level path of
 * every `new URL('<literal>', import.meta.url)` in src that resolves outside src.
 *
 * @param {string} sourceRoot
 * @returns {string[]}
 */
export function copySet(sourceRoot) {
  const src = join(sourceRoot, 'src');
  const outside = new Set();
  for (const file of readdirSync(src, { recursive: true }).map(String).filter((path) => path.endsWith('.mjs'))) {
    const full = join(src, file);
    for (const [, , literal] of readFileSync(full, 'utf8').matchAll(URL_LITERAL)) {
      const target = relative(sourceRoot, fileURLToPath(new URL(literal, pathToFileURL(full))));
      const top = target.split(sep)[0];
      if (top !== 'src' && top !== '..' && !isAbsolute(target)) outside.add(top);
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
 * directory. On win32 npm is a .cmd launcher, so it runs as `cmd.exe /d /c <absolute npm.cmd>`
 * through an absolute cmd.exe (https://nodejs.org/api/child_process.html#spawning-bat-and-cmd-files-on-windows).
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
    if (platform === 'win32') {
      if (/["%]/.test(npm.path)) return { ok: false, reason: `npm ci was not run in ${stagingDir}: cmd.exe would expand the " or % in ${npm.path}` };
      const systemRoot = envValue(env, 'SystemRoot');
      if (!systemRoot) return { ok: false, reason: `npm ci was not run in ${stagingDir}: SystemRoot is not set` };
      const comSpec = envValue(env, 'ComSpec');
      file = comSpec && isAbsolute(comSpec) ? comSpec : join(systemRoot, 'System32', 'cmd.exe');
      args = ['/d', '/c', npm.path, ...NPM_CI];
      childEnv = { ...env, SystemRoot: systemRoot };
    }
    const result = spawn(file, args, { cwd: stagingDir, env: childEnv, shell: false, windowsHide: true, encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] });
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
 * Puts a complete copy back at server when a swap was killed between two renames. It acts only
 * when server is missing, and picks the copy that was live last:
 * 1. server.next exists with server.previous (an install killed after moving server aside):
 *    server.previous back to server, then server.swap back to server.previous;
 * 2. else server.swap exists (a rollback killed after moving server aside): server.swap to server;
 * 3. else server.previous exists: server.previous to server.
 * server.next is left for install to clear, or for a person to inspect.
 *
 * @returns {{ recovered?: string, failure?: string }}
 */
function recoverServerCopy({ live, previous, next, swap }) {
  if (existsSync(live)) return {};
  let why;
  let pairs;
  if (existsSync(next) && existsSync(previous)) {
    why = 'an interrupted install';
    pairs = [[previous, live], ...(existsSync(swap) ? [[swap, previous]] : [])];
  } else if (existsSync(swap)) {
    why = 'an interrupted rollback';
    pairs = [[swap, live]];
  } else if (existsSync(previous)) {
    why = 'a missing server copy';
    pairs = [[previous, live]];
  } else {
    return {};
  }
  const failed = renameAll(pairs);
  if (failed !== undefined) return { failure: `recovering ${live} after ${why} failed: ${failed.failure}` };
  return { recovered: `restored ${pairs.map(([from, to]) => `${from} to ${to}`).join(', then ')} after ${why}` };
}

/**
 * Installs the source tree's server under dataDir/server, keeping the replaced copy as
 * server.previous. A failed copy, install, verification or swap leaves server and server.previous
 * as they were. A swap killed earlier is recovered first and reported in `recovered`.
 *
 * @param {{ dataDir: string, sourceRoot?: string, installer?: Installer }} input
 * @returns {({ ok: true, outcome: 'unchanged' | 'installed', version: string } | { ok: false, reason: string }) & { recovered?: string }}
 */
export function install(input) {
  const { recovered, failure } = recoverServerCopy(layout(input.dataDir));
  if (failure !== undefined) return { ok: false, reason: failure };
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
 * Starts the copy's launch.mjs against the config and environments and asks describe_environments,
 * which reaches no database. The copy cannot load the config when it exits before answering or
 * answers config-invalid. The process is always ended before this returns.
 *
 * @type {(copyDir: string, launch: { configPath: string, environments: string[], spawn?: typeof nodeSpawn, timeoutMs?: number }) => Promise<Verdict>}
 */
export async function probeCopy(copyDir, { configPath, environments, spawn = nodeSpawn, timeoutMs = 15000 }) {
  const cwd = mkdtempSync(join(tmpdir(), 'sql-server-setup-probe-'));
  const args = [join(copyDir, 'src', 'launch.mjs'), '--config', configPath, ...environments.flatMap((name) => ['--environment', name])];
  let child;
  try {
    child = spawn(process.execPath, args, { cwd, stdio: ['pipe', 'pipe', 'ignore'], shell: false, windowsHide: true });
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
 * Swaps server and server.previous, so the copy rolled away from becomes the new previous.
 * Refuses, changing nothing, with no previous copy, with a staging or swap directory left over,
 * or when the probe says the previous copy cannot load the current config. A swap killed earlier
 * is recovered first and reported in `recovered`.
 *
 * @param {{ dataDir: string, configPath: string, environments: string[], probe?: Probe }} input
 * @returns {Promise<({ ok: true, restoredVersion: string | undefined, previousVersion: string | undefined } | { ok: false, reason: string }) & { recovered?: string }>}
 */
export async function rollback(input) {
  const { recovered, failure } = recoverServerCopy(layout(input.dataDir));
  if (failure !== undefined) return { ok: false, reason: failure };
  const result = await rollbackSteps(input);
  return recovered === undefined ? result : { ...result, recovered };
}

async function rollbackSteps({ dataDir, configPath, environments, probe = probeCopy }) {
  const { live, previous, next, swap } = layout(dataDir);
  if (!existsSync(previous)) return { ok: false, reason: `no previous copy at ${previous}; nothing changed` };
  const leftover = [next, swap].find((path) => existsSync(path));
  if (leftover !== undefined) return { ok: false, reason: `${leftover} is left over from an interrupted install or rollback; check it and remove it, then retry` };
  const verdict = await probe(previous, { configPath, environments });
  if (!verdict.ok) return { ok: false, reason: `the previous copy cannot load the current config, so nothing changed: ${verdict.reason}` };
  const swapped = renameAll([
    [live, swap],
    [previous, live],
    [swap, previous],
  ]);
  if (swapped !== undefined) return { ok: false, reason: swapped.restored ? `${swapped.failure}; ${live} is unchanged` : swapped.failure };
  return { ok: true, restoredVersion: installedVersion(live), previousVersion: installedVersion(previous) };
}

/**
 * The live copy against the plugin version: none, current, rolled-back (the previous copy is the
 * plugin version) or other-version. A swap killed earlier is recovered first and reported in
 * `recovered`, or in `recoveryFailure` when it could not be.
 *
 * @param {{ dataDir: string, pluginVersion: string }} input
 */
export function serverCopyState({ dataDir, pluginVersion }) {
  const paths = layout(dataDir);
  const { recovered, failure } = recoverServerCopy(paths);
  const { live, previous } = paths;
  const liveVersion = installedVersion(live);
  const previousVersion = installedVersion(previous);
  let state = 'other-version';
  if (liveVersion === undefined) state = 'none';
  else if (liveVersion === pluginVersion) state = 'current';
  else if (previousVersion === pluginVersion) state = 'rolled-back';
  return {
    state,
    liveVersion,
    previousVersion,
    missingDependencies: liveVersion === undefined ? [] : missingDependencies(live),
    ...(recovered === undefined ? {} : { recovered }),
    ...(failure === undefined ? {} : { recoveryFailure: failure }),
  };
}
