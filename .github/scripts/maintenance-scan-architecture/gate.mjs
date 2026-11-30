import { execFileSync } from "node:child_process";
import { appendFileSync, readdirSync, readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import process from "node:process";
import { fileURLToPath } from "node:url";

import { countOpen } from "../../actions/check-kill-switch/lane-gate.mjs";
import { budgetedClient } from "../lib/github-rest.mjs";
import { LANE, readScans, scansOf } from "./lane.mjs";

export const WORKFLOW = `${LANE}.yml`;
export const SCAN_DONE_JOB = "Scan";
const PROMPT_TEMPLATE = fileURLToPath(new URL("./prompt.md", import.meta.url));

export function decide({ readsConfined, lastScan, merges, rooms = [] }) {
  if (!readsConfined) return "reads-unconfined";
  if (lastScan !== null && merges === 0) return "no-merges";
  if (!rooms.some((room) => room > 0)) return "at-cap";
  return lastScan === null ? "first-scan" : "due";
}

const git = (root, args) => execFileSync("git", ["-C", root, ...args], { encoding: "utf8", stdio: ["ignore", "pipe", "pipe"] }).trim();

export function mergesSince(root, scan) {
  try {
    return Number(git(root, ["rev-list", "--count", "--first-parent", `${scan.sha}..HEAD`]));
  } catch {
    return Number(git(root, ["rev-list", "--count", "--first-parent", `--since=${new Date(scan.at).toISOString()}`, "HEAD"]));
  }
}

const REASONS = {
  "lane-off": `the lane is off (lanes.${LANE}.enabled in docs/conventions/pr-pipeline.yaml)`,
  "reads-unconfined": "READS_CONFINED is not true, which the gate step sets only while every model leg blocks reads outside the checkout (run-claude-cli block-outside-reads), so no leg starts",
  "at-cap": `every scan entry's open issues are at or above its max-open (lanes.${LANE}.scans)`,
  "not-due": `fewer days than lanes.${LANE}.every-days passed since the last scan`,
  "no-merges": "nothing merged to main since the last scan",
  "first-scan": "no earlier scan was found",
  due: "the cadence has passed and main moved since the last scan",
};
export const explain = (reason) => REASONS[reason];

const count = (name, value) => {
  if (!/^\d+$/.test(value ?? "")) throw new Error(`${name} ${JSON.stringify(value)} is not the lane gate's non-negative integer output`);
  return Number(value);
};

function lastScanOf(value) {
  if (!value) return null;
  const scan = JSON.parse(value);
  if (!Number.isFinite(scan?.at) || !/^[0-9a-f]{40}$/.test(scan?.sha ?? "")) throw new Error(`LAST_RUN ${JSON.stringify(value)} is not the lane gate's last-run output`);
  return scan;
}

export async function readScanConfig({ basePath, standardsDir }) {
  const { configFromBase } = await import("../../actions/resolve-config/resolve-config.mjs");
  return scansOf(configFromBase({ BASE_PATH: basePath, STANDARDS_DIR: standardsDir }).lanes?.[LANE]);
}

export async function countScans({ scans, call, repository, log = console.log }) {
  const counted = [];
  for (const scan of scans) {
    if (scan.cap === 0) {
      counted.push({ ...scan, open: null, room: 0 });
      continue;
    }
    try {
      const open = await countOpen(call, repository, scan.label, scan.cap);
      counted.push({ ...scan, open, room: Math.max(0, scan.cap - open) });
    } catch (error) {
      log(`::warning::the open \`${scan.label}\` issues were not counted (${String(error?.message ?? error).split("\n")[0]}); that entry files nothing this run`);
      counted.push({ ...scan, open: null, room: 0 });
    }
  }
  return counted;
}

export async function gate({ root, env, scans, call, log }) {
  const lastScan = lastScanOf(env.LAST_RUN);
  const settings = { enabled: env.LANE_ENABLED === "true", everyDays: count("EVERY_DAYS", env.EVERY_DAYS), force: env.EVENT_NAME === "workflow_dispatch" && env.FORCE === "true" };
  const readsConfined = env.READS_CONFINED === "true";
  const merges = readsConfined && lastScan !== null ? mergesSince(root, lastScan) : null;
  const unread = scans.map((scan) => ({ ...scan, open: null, room: 0 }));
  const counts = readsConfined && !(lastScan !== null && merges === 0) ? await countScans({ scans, call, repository: env.REPOSITORY, log }) : unread;
  const reason = decide({ readsConfined, lastScan, merges, rooms: counts.map((scan) => scan.room) });
  const run = reason === "first-scan" || reason === "due";
  return { run, reason, scans: run ? counts : counts.map((scan) => ({ ...scan, room: 0 })), ...settings, lastScan, merges };
}

export function promptText(scans) {
  const open = readScans(JSON.stringify(scans)).filter((scan) => scan.room > 0);
  if (open.length === 0) throw new Error("no scan entry has room, so there is nothing to prompt for");
  const entries = open.map((scan) => `  - \`${scan.label}\`: at most ${scan.room} item(s); ${scan.select}.`).join("\n");
  const runCap = open.reduce((sum, scan) => sum + scan.room, 0);
  return readFileSync(PROMPT_TEMPLATE, "utf8").replace("SCAN_ENTRIES", () => entries).replace("RUN_CAP", String(runCap));
}

const MODEL_TOOLS = fileURLToPath(new URL("./model-tools.json", import.meta.url));
export function modelTools(workspace) {
  if (!/^\/[^\s*()]+$/.test(workspace ?? "")) throw new Error(`the workspace ${JSON.stringify(workspace)} is no absolute path without spaces, stars or parentheses`);
  const { allowed, disallowed } = JSON.parse(readFileSync(MODEL_TOOLS, "utf8"));
  const fill = (rules) => rules.map((rule) => rule.replaceAll("WORKSPACE", workspace));
  return { allowed: fill(allowed), disallowed: fill(disallowed) };
}

const PLUGIN_ENTRIES = new Set([".claude-plugin", ".mcp.json", "CHANGELOG.md", "README.md", "context", "evals", "lib", "prerequisites.json", "probes", "reference", "retirements.yaml", "schemas", "scripts", "skills", "templates"]);
const MANIFEST_KEYS = new Set(["name", "version", "description", "author", "homepage", "repository", "license", "keywords", "metadata", "userConfig"]);
const SKILL_KEYS = new Set(["name", "description", "argument-hint", "user-invocable", "disable-model-invocation", "metadata", "shell"]);

export function stagedGrants(stage, plugins = readdirSync(join(stage, "plugins"))) {
  const found = [];
  for (const plugin of plugins) {
    const dir = join(stage, "plugins", plugin);
    for (const entry of readdirSync(dir)) if (!PLUGIN_ENTRIES.has(entry)) found.push(`plugins/${plugin}/${entry}`);
    for (const entry of readdirSync(join(dir, ".claude-plugin"))) if (entry !== "plugin.json") found.push(`plugins/${plugin}/.claude-plugin/${entry}`);
    const manifest = JSON.parse(readFileSync(join(dir, ".claude-plugin/plugin.json"), "utf8"));
    for (const key of Object.keys(manifest)) if (!MANIFEST_KEYS.has(key)) found.push(`plugins/${plugin}/.claude-plugin/plugin.json ${key}`);
    for (const file of readdirSync(join(dir, "skills"), { recursive: true })) {
      if (!/(^|\/)SKILL\.md$/.test(file)) continue;
      const frontmatter = /^---\n([\s\S]*?)\n---/.exec(readFileSync(join(dir, "skills", file), "utf8"))?.[1] ?? "";
      for (const [, key] of frontmatter.matchAll(/^([^\s:#][^:]*):/gm)) if (!SKILL_KEYS.has(key)) found.push(`plugins/${plugin}/skills/${file} ${key}`);
    }
  }
  return found;
}

const multiline = (name, lines) => `${name}<<TOOLS_EOF\n${lines.join("\n")}\nTOOLS_EOF\n`;

const openOf = (scans) => scans.map((scan) => `\`${scan.label}\` ${scan.open ?? "not read"} of ${scan.cap}`).join(", ");

export function statusLine(result) {
  const merges = result.merges ?? "n/a";
  const forced = result.force ? ", forced" : "";
  return `${result.run ? "scan" : "stop"} ${result.reason}: ${explain(result.reason)} (open issues ${openOf(result.scans)} from lanes.${LANE}.scans, every ${result.everyDays} day(s), merges since the last scan ${merges}${forced})`;
}

export function gateSummary(result) {
  const verdict = result.run ? `Started a scan (${result.reason}): ${explain(result.reason)}.` : `Stopped (${result.reason}): ${explain(result.reason)}.`;
  const bullets = [
    `open issues per scan entry: ${openOf(result.scans)} (lanes.${LANE}.scans max-open)`,
    `cadence: every ${result.everyDays} day(s); merges since the last scan: ${result.merges ?? "not read"}`,
    ...(result.force ? ["forced by the dispatch input, which skips only the lane-off and not-due stops"] : []),
  ];
  return `### ${LANE} / gate\n\n${verdict}\n\n${bullets.map((bullet) => `- ${bullet}`).join("\n")}\n`;
}

const scansOutput = (scans) => JSON.stringify(scans.map(({ label, cap, room, select }) => ({ label, cap, room, select })));

export async function main(argv, env, { call = budgetedClient(env, { budget: Number(env.CALL_BUDGET ?? 20) }) } = {}) {
  const [command] = argv;
  if (command === "prompt") {
    const grants = stagedGrants(env.STAGE);
    if (grants.length > 0) {
      for (const grant of grants) console.log(`::error::${grant} widens what the unattended scan may run; the stage refuses it`);
      return 1;
    }
    writeFileSync(env.PROMPT_FILE, promptText(readScans(env.SCANS)));
    const { allowed, disallowed } = modelTools(env.GITHUB_WORKSPACE);
    appendFileSync(env.GITHUB_OUTPUT, multiline("allowed-tools", allowed) + multiline("disallowed-tools", disallowed));
    return 0;
  }
  if (command !== "gate") {
    console.error("usage: gate.mjs gate | prompt");
    return 2;
  }
  const scans = await readScanConfig({ basePath: env.BASE_DIR, standardsDir: env.STANDARDS_DIR });
  const result = await gate({ root: env.BASE_DIR, env, scans, call });
  const line = statusLine(result);
  console.log(`::group::gate result: ${result.run ? "scan" : `stop ${result.reason}`}`);
  console.log(JSON.stringify(result, null, 2));
  console.log("::endgroup::");
  console.log(`::notice::${line}`);
  if (env.GITHUB_STEP_SUMMARY) appendFileSync(env.GITHUB_STEP_SUMMARY, gateSummary(result));
  if (env.GITHUB_OUTPUT) appendFileSync(env.GITHUB_OUTPUT, `run=${result.run}\nreason=${result.reason}\nscans=${scansOutput(result.scans)}\nenabled=${result.enabled}\n`);
  return 0;
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  main(process.argv.slice(2), process.env).then(
    (code) => {
      process.exitCode = code;
    },
    (error) => {
      console.log(`::error::architecture scan gate: ${String(error.message).split("\n")[0]}`);
      process.exitCode = 1;
    },
  );
}
