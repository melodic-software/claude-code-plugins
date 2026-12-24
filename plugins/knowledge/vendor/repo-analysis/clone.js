import { spawn, spawnSync } from "node:child_process";
import { rmSync } from "node:fs";
import fs from "node:fs/promises";
import os from "node:os";
import path from "node:path";

export const CLONE_TIMEOUT_MS = 120_000;

const HARDENED_GIT_ARGS = [
  "-c",
  "credential.helper=",
  "-c",
  "protocol.allow=never",
  "-c",
  "protocol.https.allow=always",
  "-c",
  "core.symlinks=false",
];

export async function shallowCloneGitHubRepo(
  url,
  destDir,
  spawnFn = spawn,
  { timeoutMs = CLONE_TIMEOUT_MS, inheritGitEnvironment = false, env, onStderr } = {},
) {
  const run = { url, destDir, spawnFn, timeoutMs, onStderr };
  if (inheritGitEnvironment) {
    return runClone({
      ...run,
      gitArgs: [],
      env: env ? { ...process.env, ...env } : process.env,
      ownGroup: false,
    });
  }
  const isolatedHome = await fs
    .mkdtemp(path.join(os.tmpdir(), "harvest-clone-home-"))
    .catch(() => null);
  if (!isolatedHome) return false;
  liveHomes.add(isolatedHome);
  try {
    const emptyConfig = path.join(isolatedHome, "gitconfig");
    if (
      !(await fs.writeFile(emptyConfig, "").then(
        () => true,
        () => false,
      ))
    )
      return false;
    return await runClone({
      ...run,
      gitArgs: HARDENED_GIT_ARGS,
      env: hardenedEnv(isolatedHome, emptyConfig),
      ownGroup: true,
    });
  } finally {
    liveHomes.delete(isolatedHome);
    await fs.rm(isolatedHome, { recursive: true, force: true }).catch(() => {});
  }
}

function hardenedEnv(isolatedHome, emptyConfig) {
  const table = {
    GIT_CONFIG_GLOBAL: emptyConfig,
    GIT_CONFIG_SYSTEM: emptyConfig,
    GIT_CONFIG_NOSYSTEM: "1",
    HOME: isolatedHome,
    USERPROFILE: isolatedHome,
    XDG_CONFIG_HOME: isolatedHome,
    GIT_ASKPASS: "",
    SSH_ASKPASS: "",
    GIT_TERMINAL_PROMPT: "0",
    GIT_LFS_SKIP_SMUDGE: "1",
    GIT_ALLOW_PROTOCOL: "https",
    GIT_PROTOCOL_FROM_USER: "0",
  };
  const kept = Object.entries(process.env).filter(([name]) => {
    const upper = name.toUpperCase();
    return !upper.startsWith("GIT_") && !Object.hasOwn(table, upper);
  });
  return { ...Object.fromEntries(kept), ...table };
}

function runClone({ url, destDir, spawnFn, timeoutMs, onStderr, gitArgs, env, ownGroup }) {
  return new Promise((resolve) => {
    const args = [...gitArgs, "clone", "--depth", "1", "--single-branch"];
    const tracker = ownGroup ? trackCloneGroup() : { add: () => {}, untrack: () => {} };
    let child;
    try {
      child = spawnFn("git", [...args, "--", url, destDir], {
        stdio: ["ignore", "ignore", onStderr ? "pipe" : "ignore"],
        detached: ownGroup && process.platform !== "win32",
        env,
      });
    } catch (error) {
      tracker.untrack();
      throw error;
    }
    tracker.add(child);
    let stderr = "";
    child.stderr?.setEncoding("utf8");
    child.stderr?.on("data", (text) => {
      stderr += text;
    });
    const timer = setTimeout(() => (ownGroup ? killProcessTree(child) : child.kill()), timeoutMs);
    let finished = false;
    const finish = (ok) => {
      if (finished) return;
      finished = true;
      clearTimeout(timer);
      tracker.untrack();
      onStderr?.(stderr);
      resolve(ok);
    };
    child.on("close", (code) => finish(code === 0));
    child.on("error", () => finish(false));
  });
}

const liveCloneGroups = new Set();

const HANDLED_SIGNALS = ["SIGHUP", "SIGINT", "SIGTERM"];

const liveHomes = new Set();

function killLiveCloneGroups() {
  for (const child of liveCloneGroups) killProcessTree(child);
  liveCloneGroups.clear();
  for (const home of liveHomes) {
    try {
      rmSync(home, { recursive: true, force: true });
    } catch {}
  }
  liveHomes.clear();
}

function exitOnSignal(signal) {
  killLiveCloneGroups();
  // Listeners and the default exit: https://nodejs.org/api/process.html#signal-events
  removeParentHandlers();
  process.kill(process.pid, signal);
}

const signalListeners = HANDLED_SIGNALS.map((signal) => [signal, () => exitOnSignal(signal)]);

function installParentHandlers() {
  process.on("exit", killLiveCloneGroups);
  for (const [signal, listener] of signalListeners) process.on(signal, listener);
}

function removeParentHandlers() {
  process.off("exit", killLiveCloneGroups);
  for (const [signal, listener] of signalListeners) process.off(signal, listener);
}

let trackedClones = 0;

function trackCloneGroup() {
  if (process.platform === "win32") return { add: () => {}, untrack: () => {} };
  if (trackedClones++ === 0) installParentHandlers();
  let tracked;
  let done = false;
  return {
    add: (child) => {
      tracked = child;
      liveCloneGroups.add(child);
    },
    untrack: () => {
      if (done) return;
      done = true;
      if (tracked) liveCloneGroups.delete(tracked);
      if (--trackedClones === 0) removeParentHandlers();
    },
  };
}

export function liveCloneGroupCount() {
  return liveCloneGroups.size;
}

function killProcessTree(child) {
  if (child.pid === undefined) return;
  try {
    if (process.platform === "win32") {
      spawnSync("taskkill", ["/pid", String(child.pid), "/T", "/F"], { stdio: "ignore" });
    } else {
      process.kill(-child.pid, "SIGKILL");
    }
  } catch {
    child.kill("SIGKILL");
  }
}
