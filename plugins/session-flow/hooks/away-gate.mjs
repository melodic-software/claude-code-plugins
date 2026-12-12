#!/usr/bin/env node
import { spawn } from "node:child_process";
import { readFileSync, statSync } from "node:fs";
import path from "node:path";
import process from "node:process";

const PLUGIN_NAME = "session-flow";
const SESSION_RE = /^[A-Za-z0-9_-]{1,128}$/;
const EXPIRES_AFTER_MS = 24 * 60 * 60 * 1000;

function namedDataRoot(env, platform = process.platform) {
  const configured = env.CLAUDE_PLUGIN_DATA ?? "";
  if (!configured || configured.startsWith("~")) return null;
  const separators = platform === "win32" ? /[\\/]/ : /\//;
  const segment = configured.replace(/[\\/]+$/, "").split(separators).pop();
  return segment === PLUGIN_NAME || segment.startsWith(`${PLUGIN_NAME}-`) ? configured : null;
}

const isDir = (p) => {
  try {
    return statSync(p).isDirectory();
  } catch {
    return false;
  }
};

function sessionId(input) {
  let payload;
  try {
    payload = JSON.parse(input.toString("utf8"));
  } catch {
    return null;
  }
  const id = payload !== null && typeof payload === "object" && !Array.isArray(payload) ? payload.session_id : null;
  return typeof id === "string" && SESSION_RE.test(id) ? id : null;
}

function stateOf(file, now = Date.now()) {
  let state;
  try {
    state = JSON.parse(readFileSync(file, "utf8"));
  } catch (err) {
    return err?.code === "ENOENT" ? "absent" : "live";
  }
  const due = typeof state?.report_by === "string" ? Date.parse(state.report_by) : Number.NaN;
  return state?.status === "active" && due + EXPIRES_AFTER_MS < now ? "expired" : "live";
}

function readAll(stream) {
  return new Promise((resolve) => {
    const chunks = [];
    stream.on("data", (chunk) => chunks.push(chunk));
    stream.on("end", () => resolve(Buffer.concat(chunks)));
    stream.on("error", () => resolve(Buffer.concat(chunks)));
  });
}

function run(args, input) {
  const child = spawn(process.execPath, args, {
    stdio: [input === null ? "inherit" : "pipe", "inherit", "inherit"],
    windowsHide: true,
  });
  if (input !== null) {
    child.stdin.on("error", () => {});
    child.stdin.end(input);
  }
  for (const signal of ["SIGTERM", "SIGINT"]) process.on(signal, () => child.killed || child.kill(signal));
  child.on("error", (err) => {
    process.stderr.write(`away-gate.mjs: could not start node: ${err.message}\n`);
    process.exit(1);
  });
  child.on("exit", (code) => process.exit(code ?? 1));
}

async function main() {
  const args = process.argv.slice(2);
  const root = namedDataRoot(process.env);
  if (root === null) return run(args, null);
  const away = path.join(root, "away");
  if (!isDir(away)) process.exit(0);
  const input = await readAll(process.stdin);
  const id = sessionId(input);
  if (id !== null && stateOf(path.join(away, id, "state.json")) !== "live") process.exit(0);
  return run(args, input);
}

main();
