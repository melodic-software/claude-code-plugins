import { spawnSync } from "node:child_process";
import process from "node:process";

export function runJsonScript(script, args, failureMessage) {
  const result = spawnSync(process.execPath, [script, ...args], {
    encoding: "utf8",
    maxBuffer: 10 * 1024 * 1024,
    timeout: 60_000,
  });
  if (result.error) throw result.error;
  if (result.status !== 0) {
    throw new Error(failureMessage(result.stderr.trim(), result.status));
  }
  return JSON.parse(result.stdout);
}
