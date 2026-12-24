import { spawn, spawnSync } from "node:child_process";
import { closeSync, constants, openSync, writeSync } from "node:fs";
import { join } from "node:path";

export function runWithLateNonBlockingStdin(script, args, dir, { delayMs = 500 } = {}) {
  const fifo = join(dir, "stdin.fifo");
  const made = spawnSync("mkfifo", [fifo]);
  if (made.status !== 0) throw new Error(`mkfifo failed: ${made.stderr}`);
  const read = openSync(fifo, constants.O_RDONLY | constants.O_NONBLOCK);
  const write = openSync(fifo, constants.O_WRONLY);
  const child = spawn(process.execPath, [script, ...args], { stdio: [read, "pipe", "pipe"] });
  closeSync(read);
  let stdout = "";
  let stderr = "";
  let open = true;
  const closeWriter = () => {
    if (open) closeSync(write);
    open = false;
  };
  child.stdout.on("data", (chunk) => (stdout += chunk));
  child.stderr.on("data", (chunk) => (stderr += chunk));
  const timer = setTimeout(() => {
    try {
      writeSync(write, "{}");
    } catch (error) {
      if (error.code !== "EPIPE") throw error;
    }
    closeWriter();
  }, delayMs);
  return new Promise((resolve) => {
    child.on("close", (status) => {
      clearTimeout(timer);
      closeWriter();
      resolve({ status, stdout, stderr });
    });
  });
}
