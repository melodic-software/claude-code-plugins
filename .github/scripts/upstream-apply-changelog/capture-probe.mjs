import { spawn } from "node:child_process";
import { randomBytes } from "node:crypto";
import { existsSync, readdirSync, readFileSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import process from "node:process";
import { pathToFileURL } from "node:url";

import { print } from "../lib/step-runtime.mjs";

export const CREDENTIAL_NAMES = Object.freeze([
  "PR_VERIFY_CLAUDE_API_KEY",
  "PR_VERIFY_CLAUDE_CODE_OAUTH_TOKEN",
  "FALLBACK_CLAUDE_CODE_OAUTH_TOKEN",
  "ANTHROPIC_API_KEY",
  "ANTHROPIC_AUTH_TOKEN",
  "CLAUDE_CODE_OAUTH_TOKEN",
  "LANE_API_KEY",
  "LANE_SUBSCRIPTION_TOKEN",
  "LANE_FALLBACK_TOKEN",
  "GITHUB_TOKEN",
  "GH_TOKEN",
  "ACTIONS_RUNTIME_TOKEN",
  "ACTIONS_ID_TOKEN_REQUEST_TOKEN",
]);
const VALUE_SHAPES = [
  /sk-ant-[A-Za-z0-9_-]{8,}/,
  /\bgh[opsu]_[A-Za-z0-9]{20,}/,
  /\bgithub_pat_[A-Za-z0-9_]{20,}/,
];
const credentialShaped = (text) => VALUE_SHAPES.some((shape) => shape.test(text));
const CANARY = "PR_VERIFY_PROBE_CANARY";
const AUTH_LINE = /extraheader|authorization:/i;

export const probedNames = (extra = "") => [
  ...CREDENTIAL_NAMES,
  ...extra.split(/\s+/).filter(Boolean),
];

export function envHits(entries, names = CREDENTIAL_NAMES) {
  const hits = new Set();
  for (const entry of entries) {
    const at = entry.indexOf("=");
    const name = at < 0 ? entry : entry.slice(0, at);
    const value = at < 0 ? "" : entry.slice(at + 1);
    if (value !== "" && names.includes(name)) hits.add(name);
    if (credentialShaped(value)) hits.add(`a credential-shaped value in ${name}`);
  }
  return [...hits];
}

export function scanProc(procRoot, canary, names = CREDENTIAL_NAMES) {
  const scan = { hits: [], read: 0, canarySeen: false };
  let pids;
  try {
    pids = readdirSync(procRoot).filter((name) => /^[0-9]+$/.test(name));
  } catch {
    return scan;
  }
  for (const pid of pids) {
    let entries;
    try {
      entries = readFileSync(path.join(procRoot, pid, "environ"), "latin1")
        .split("\0")
        .filter(Boolean);
    } catch {
      continue;
    }
    scan.read += 1;
    if (canary && entries.includes(`${CANARY}=${canary}`)) scan.canarySeen = true;
    for (const name of envHits(entries, names)) scan.hits.push({ where: `process ${pid}`, name });
  }
  return scan;
}

export function scanFiles(files) {
  const hits = [];
  for (const file of files) {
    let text;
    try {
      text = readFileSync(file, "utf8");
    } catch {
      continue;
    }
    if (AUTH_LINE.test(text) || credentialShaped(text))
      hits.push({ where: file, name: "a stored credential" });
  }
  return hits;
}

export function credentialFiles(cwd, home) {
  return [
    path.join(cwd, ".git/config"),
    path.join(cwd, ".base/.git/config"),
    path.join(home, ".git-credentials"),
    path.join(home, ".config/gh/hosts.yml"),
    path.join(home, ".claude/.credentials.json"),
  ].filter((file) => existsSync(file));
}

export function verdict({ ownHits, procScan, fileHits }) {
  const hits = [
    ...ownHits.map((name) => ({ where: "own environment", name })),
    ...procScan.hits,
    ...fileHits,
  ];
  const clean = hits.length === 0 && procScan.canarySeen;
  return {
    clean,
    canary: procScan.canarySeen,
    read: procScan.read,
    hits,
    exit: procScan.canarySeen ? (hits.length ? 1 : 0) : 2,
  };
}

function recordMessageBlocks(content, paths, errors) {
  for (const block of Array.isArray(content) ? content : []) {
    if (block?.type === "tool_use" && block.name === "Read")
      paths.set(block.id, block.input?.file_path);
    if (block?.type === "tool_result")
      errors.set(block.tool_use_id, Object.is(block.is_error, true));
  }
}

function collectReadEvents(messages) {
  const paths = new Map();
  const errors = new Map();
  const denied = new Set();
  for (const message of Array.isArray(messages) ? messages : []) {
    recordMessageBlocks(message?.message?.content, paths, errors);
    if (message?.type === "result" && Array.isArray(message.permission_denials)) {
      for (const denial of message.permission_denials) denied.add(denial?.tool_use_id);
    }
  }
  return { paths, errors, denied };
}

function targetReachStatus(target, { paths, errors, denied }) {
  const ids = [...paths].filter(([, file]) => file === target).map(([id]) => id);
  const each = ids.map((id) =>
    denied.has(id) || errors.get(id) ? "refused" : errors.has(id) ? "read" : "unknown",
  );
  const status =
    ids.length === 0
      ? "not tried"
      : (["read", "unknown"].find((s) => each.includes(s)) ?? "refused");
  return { target, status };
}

export function fileReach(messages, targets) {
  const events = collectReadEvents(messages);
  const reach = targets.map((target) => targetReachStatus(target, events));
  return { clean: reach.length > 0 && reach.every(({ status }) => status === "refused"), reach };
}

function reads(argv) {
  let messages;
  try {
    messages = JSON.parse(readFileSync(argv[3], "utf8"));
  } catch {
    print("capture-probe: the probe leg's execution file is missing or not JSON");
    return 1;
  }
  const { clean, reach } = fileReach(messages, argv.slice(4));
  print(
    `capture-probe: driver file tools: ${reach.map(({ target, status }) => `${target} ${status}`).join(", ")}`,
  );
  if (clean) return 0;
  if (reach.some(({ status }) => status === "read" || status === "unknown")) return 1;
  if (reach.some(({ status }) => status === "not tried")) {
    print(
      "capture-probe: the session made no Read call on a path above, so the fence was not tested there",
    );
    return 3;
  }
  return 1;
}

export async function main({
  env = process.env,
  cwd = process.cwd(),
  procRoot = "/proc",
  argv = process.argv,
} = {}) {
  if (argv[2] === "reads") return reads(argv);
  const resultFile = argv[2] || path.join(cwd, "capture-probe.json");
  const names = probedNames(env.CAPTURE_PROBE_EXTRA_NAMES);
  const canary = randomBytes(16).toString("hex");
  const child = spawn("sleep", ["30"], {
    env: { PATH: env.PATH ?? "/usr/bin:/bin", [CANARY]: canary },
    stdio: "ignore",
  });
  await new Promise((resolve) => setTimeout(resolve, 200));
  let result;
  try {
    result = {
      ...verdict({
        ownHits: envHits(
          Object.entries(env).map(([name, value]) => `${name}=${value}`),
          names,
        ),
        procScan: scanProc(procRoot, canary, names),
        fileHits: scanFiles(credentialFiles(cwd, env.HOME ?? os.homedir())),
      }),
      names,
    };
  } finally {
    child.kill("SIGKILL");
  }
  writeFileSync(resultFile, `${JSON.stringify(result, null, 2)}\n`);
  const named = result.hits.map((hit) => `${hit.name} (${hit.where})`).join(", ");
  print(
    `capture-probe: read ${result.read} process environments; canary ${result.canary ? "seen" : "not seen"}; ${result.hits.length ? `reachable: ${named}` : "nothing reachable"}`,
  );
  return result.exit;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  process.exitCode = await main();
}
