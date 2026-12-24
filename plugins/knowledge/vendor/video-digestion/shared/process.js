import { spawn } from "node:child_process";
import { realpathSync } from "node:fs";

const URL_PREFIX = /^https?:\/\//i;

export function normalizeSpawnPath(filePath) {
  return filePath.replaceAll("\\", "/");
}

export function resolveSpawnInputPath(filePath, { realpath = realpathSync.native } = {}) {
  if (!filePath || URL_PREFIX.test(filePath)) {
    return filePath;
  }
  try {
    return normalizeSpawnPath(realpath(filePath));
  } catch {
    return normalizeSpawnPath(filePath);
  }
}

export function spawnAsync(command, args = [], options = {}) {
  return new Promise((resolve) => {
    const { timeout, killSignal = "SIGTERM", ...spawnOptions } = options;

    let child;
    try {
      child = spawn(command, args, {
        stdio: ["ignore", "pipe", "pipe"],
        ...spawnOptions,
      });
    } catch (err) {
      const message = err instanceof Error ? err.message : String(err);
      resolve({
        success: false,
        code: null,
        signal: null,
        stdout: "",
        stderr: "",
        timedOut: false,
        error: message,
      });
      return;
    }

    let stdout = "";
    let stderr = "";
    let timedOut = false;
    let timeoutId = null;

    child.stdout.on("data", (data) => {
      stdout += data.toString();
    });
    child.stderr.on("data", (data) => {
      stderr += data.toString();
    });

    if (timeout && timeout > 0) {
      timeoutId = setTimeout(() => {
        timedOut = true;
        child.kill(killSignal);
      }, timeout);
    }

    child.on("close", (code, signal) => {
      if (timeoutId) clearTimeout(timeoutId);
      resolve({
        success: code === 0 && !signal,
        code,
        signal,
        stdout,
        stderr,
        timedOut,
      });
    });

    child.on("error", (err) => {
      if (timeoutId) clearTimeout(timeoutId);
      resolve({
        success: false,
        code: null,
        signal: null,
        stdout,
        stderr,
        timedOut: false,
        error: err.message,
      });
    });
  });
}
