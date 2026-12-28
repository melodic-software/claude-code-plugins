#!/usr/bin/env node
import { spawnSync } from "node:child_process";
import { existsSync, realpathSync } from "node:fs";
import { availableParallelism } from "node:os";
import { fileURLToPath } from "node:url";

export const MAX_CONCURRENCY = 4;

export function concurrencyArgs(args, cores = availableParallelism()) {
  const given = args.findLast(
    (a) => a === "--test-concurrency" || a.startsWith("--test-concurrency="),
  );
  if (given === undefined)
    return [`--test-concurrency=${Math.min(MAX_CONCURRENCY, Math.max(1, cores - 1))}`];
  const value = given.slice("--test-concurrency=".length);
  if (/^[1-9]\d*$/.test(value) && Number(value) <= MAX_CONCURRENCY) return [];
  throw new Error(
    `node-test: ${given} is refused; pass --test-concurrency=N with N from 1 to ${MAX_CONCURRENCY}.`,
  );
}

export function main(args) {
  let cap;
  try {
    cap = concurrencyArgs(args);
  } catch (error) {
    console.error(error.message);
    return 2;
  }
  const prepare = fileURLToPath(new URL("./prepare-shared-files.sh", import.meta.url));
  if (existsSync(prepare)) {
    const setup = spawnSync("sh", [prepare], { stdio: "inherit" });
    if (setup.status !== 0) return setup.status ?? 1;
  }
  const run = spawnSync(process.execPath, ["--test", ...cap, ...args], { stdio: "inherit" });
  if (run.error) {
    console.error(`node-test: ${run.error.message}`);
    return 1;
  }
  return run.status ?? 1;
}

const self = realpathSync(fileURLToPath(import.meta.url));
if (process.argv[1] && existsSync(process.argv[1]) && realpathSync(process.argv[1]) === self) {
  process.exitCode = main(process.argv.slice(2));
}
