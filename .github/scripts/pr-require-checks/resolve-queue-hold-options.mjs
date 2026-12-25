import { execFileSync } from "node:child_process";
import { appendFileSync, existsSync, readFileSync, statSync } from "node:fs";
import path from "node:path";
import process from "node:process";
import { pathToFileURL } from "node:url";

import { parseMergeGroupRef, provenMergeGroupExit } from "./merge-group-exit.mjs";

const SHA40_RE = /^[0-9a-f]{40}$/u;
const POSITIVE_INT_RE = /^[1-9][0-9]*$/u;

function isPlainObject(value) {
  return value !== null && typeof value === "object" && !Array.isArray(value);
}

function defaultReadYamlJson(filePath, expr = ".") {
  const out = execFileSync("yq", ["-o=json", "-I=0", expr, filePath], {
    encoding: "utf8",
    maxBuffer: 8 * 1024 * 1024,
  });
  return out.trim();
}

async function defaultReadSwitches(mergeHoldsPath, pipelineJsonText) {
  const { holdSwitches } = await import(pathToFileURL(mergeHoldsPath).href);
  return holdSwitches(JSON.parse(pipelineJsonText));
}

function validateTrustedActorsFile(standardsDir) {
  const actorsFile = path.join(standardsDir, "components", "trusted-actors", "trusted-actors.json");
  if (!standardsDir || !existsSync(actorsFile)) {
    throw new Error(`trusted-actors.json could not be read at '${actorsFile}'; re-run this run.`);
  }
  let doc;
  try {
    doc = JSON.parse(readFileSync(actorsFile, "utf8"));
  } catch {
    throw new Error(
      `trusted-actors.json at '${actorsFile}' is not valid JSON; refusing merge group.`,
    );
  }
  const humans = Array.isArray(doc?.actors)
    ? doc.actors.filter(
        (actor) =>
          isPlainObject(actor) &&
          actor.kind === "human" &&
          typeof actor.id === "number" &&
          Number.isInteger(actor.id) &&
          actor.id > 0,
      )
    : [];
  if (humans.length === 0) {
    throw new Error(
      `trusted-actors.json at '${actorsFile}' lists no human actor IDs; refusing merge group.`,
    );
  }
  return actorsFile;
}

function readTrackerConfig(baseConfig, baseSha, readYamlJson) {
  const candidates = [
    path.join(baseConfig, "config", "work-items.yaml"),
    path.join(baseConfig, "docs", "conventions", "work-items.yaml"),
  ];
  const workItemsPath = candidates.find((candidate) => existsSync(candidate));
  if (!workItemsPath) {
    return null;
  }
  try {
    const raw = readYamlJson(workItemsPath, ".tracker");
    return raw === "" ? null : JSON.parse(raw);
  } catch {
    throw new Error(
      `cannot read the human-gated role label from work-items.yaml at ${baseSha}`,
    );
  }
}

async function readPipelineSettings(baseConfig, mergeHoldsPath, readYamlJson, readSwitches) {
  const candidates = [
    path.join(baseConfig, "config", "pr-pipeline.yaml"),
    path.join(baseConfig, "docs", "conventions", "pr-pipeline.yaml"),
  ];
  const pipelinePath = candidates.find((candidate) => existsSync(candidate));
  let baselineFile = "";
  let blockBotUntrustedRemoval = true;
  if (!pipelinePath) {
    return { baselineFile, blockBotUntrustedRemoval };
  }
  let pipelineJsonText = "";
  try {
    pipelineJsonText = readYamlJson(pipelinePath, ".");
    const parsed = JSON.parse(pipelineJsonText);
    const rawBaseline = parsed?.merge?.["baseline-file"];
    if (typeof rawBaseline === "string") {
      baselineFile = rawBaseline.trim();
    }
  } catch {
    return { baselineFile: "", blockBotUntrustedRemoval: true };
  }
  try {
    const switches = await readSwitches(mergeHoldsPath, pipelineJsonText);
    if (isPlainObject(switches) && Object.is(switches["merge.untrusted-removal-bot-hold"], false)) {
      blockBotUntrustedRemoval = false;
    }
  } catch {
    blockBotUntrustedRemoval = true;
  }
  return { baselineFile, blockBotUntrustedRemoval };
}

function combineHoldLabels(baseLabels, humanGated) {
  const combined = [];
  const seen = new Set();
  for (const label of [...baseLabels, humanGated]) {
    if (typeof label !== "string") continue;
    const trimmed = label.trim();
    if (!trimmed) continue;
    const lower = trimmed.toLowerCase();
    if (seen.has(lower)) continue;
    seen.add(lower);
    combined.push(trimmed);
  }
  return combined;
}

function validateQueueHoldEnv(env) {
  const baseSha = String(env.BASE_SHA ?? "");
  const baseConfig = String(env.BASE_CONFIG ?? "");
  const standardsDir = String(env.STANDARDS_DIR ?? "");
  const lanesAppIdRaw = String(env.LANES_APP_ID ?? "");

  if (!SHA40_RE.test(baseSha)) {
    throw new Error(`the base commit '${baseSha}' is not a commit SHA.`);
  }
  if (!baseConfig || !existsSync(baseConfig) || !statSync(baseConfig).isDirectory()) {
    throw new Error(
      `could not read config/work-items.yaml at ${baseSha}; re-run this run.`,
    );
  }
  if (!POSITIVE_INT_RE.test(lanesAppIdRaw)) {
    throw new Error(
      `LANES_APP_ID '${lanesAppIdRaw}' is not a positive integer; refusing merge group.`,
    );
  }
  const actorsFile = validateTrustedActorsFile(standardsDir);
  const mergeHoldsPath = path.join(baseConfig, ".github", "scripts", "pr-merge", "merge-holds.mjs");
  if (!existsSync(mergeHoldsPath) || statSync(mergeHoldsPath).size === 0) {
    throw new Error(`cannot read merge-holds.mjs at ${baseSha}; re-run this run.`);
  }
  return {
    baseSha,
    baseConfig,
    lanesAppId: Number(lanesAppIdRaw),
    actorsFile,
    mergeHoldsPath,
  };
}

async function resolveHoldLabelsFromModule(mergeHoldsPath, baseSha, tracker) {
  const mod = await import(pathToFileURL(mergeHoldsPath).href);
  if (
    typeof mod.humanGatedLabel !== "function" ||
    typeof mod.mergeHoldLabels !== "function" ||
    typeof mod.labelHolds !== "function"
  ) {
    throw new Error(
      `cannot read the human-gated role label from config/work-items.yaml at ${baseSha} with its merge-holds.mjs; missing required exports.`,
    );
  }
  const humanGated = mod.humanGatedLabel(tracker);
  if (typeof humanGated !== "string" || !humanGated.trim()) {
    throw new Error(
      `cannot read the human-gated role label from config/work-items.yaml at ${baseSha} with its merge-holds.mjs.`,
    );
  }
  const configuredHoldLabels = mod.mergeHoldLabels(tracker);
  if (!Array.isArray(configuredHoldLabels) || configuredHoldLabels.length === 0) {
    throw new Error(
      `cannot read merge hold labels from config/work-items.yaml at ${baseSha} with its merge-holds.mjs.`,
    );
  }
  return combineHoldLabels(configuredHoldLabels, humanGated);
}

export async function resolveQueueHoldOptions(env = process.env, deps = {}) {
  const readYamlJson = deps.readYamlJson ?? defaultReadYamlJson;
  const readSwitches = deps.readSwitches ?? defaultReadSwitches;
  const { baseSha, baseConfig, lanesAppId, actorsFile, mergeHoldsPath } = validateQueueHoldEnv(env);
  const tracker = readTrackerConfig(baseConfig, baseSha, readYamlJson);
  const holdLabels = await resolveHoldLabelsFromModule(mergeHoldsPath, baseSha, tracker);
  const { baselineFile, blockBotUntrustedRemoval } = await readPipelineSettings(
    baseConfig,
    mergeHoldsPath,
    readYamlJson,
    readSwitches,
  );
  const killSwitchActive =
    env.AUTOMATION_LANES_ENABLED !== "true" || env.AUTOMATION_LANES_REPO_ENABLED !== "true";

  const options = {
    "check-upstream-entries": true,
    "kill-switch-active": killSwitchActive,
    "automation-app-id": lanesAppId,
    "require-linked-issue-for-app": true,
    "baseline-only-files": baselineFile ? [baselineFile] : [],
    "check-linked-issue-trust": true,
    "untrusted-label-pattern": "untrusted",
    "block-bot-untrusted-removal": blockBotUntrustedRemoval,
    "trusted-actors-file": actorsFile,
  };

  return {
    holdLabels: holdLabels.join(","),
    options,
    optionsJson: JSON.stringify(options),
    killSwitchActive: killSwitchActive ? "true" : "false",
  };
}

export async function resolveQueueHoldOutputs(env = process.env, deps = {}) {
  const mergeGroup = parseMergeGroupRef(env.GITHUB_REF);
  const exit = mergeGroup
    ? provenMergeGroupExit({
        repo: String(env.GITHUB_REPOSITORY ?? ""),
        prNumber: mergeGroup.prNumber,
        log: deps.log ?? ((line) => process.stdout.write(`${line}\n`)),
        queryPullRequestState: deps.queryPullRequestState,
      })
    : "";
  if (exit) return { "merge-group-exit": exit };
  const resolved = await resolveQueueHoldOptions(env, deps);
  return {
    "merge-group-exit": "",
    "hold-labels": resolved.holdLabels,
    "options-json": resolved.optionsJson,
    "kill-switch-active": resolved.killSwitchActive,
  };
}

export function writeGithubOutputs(outputFile, values) {
  if (!outputFile) return;
  const lines = Object.entries(values).map(([key, value]) => {
    const text = String(value);
    if (text.includes("\n") || text.includes("\r")) {
      throw new Error(`refusing multiline GITHUB_OUTPUT value for ${key}`);
    }
    return `${key}=${text}`;
  });
  appendFileSync(outputFile, `${lines.join("\n")}\n`, "utf8");
}

async function main() {
  try {
    writeGithubOutputs(process.env.GITHUB_OUTPUT, await resolveQueueHoldOutputs());
  } catch (error) {
    const msg = error instanceof Error ? error.message : String(error);
    process.stdout.write(`::error::${msg.replaceAll("%", "%25")}\n`);
    process.exitCode = 1;
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(path.resolve(process.argv[1])).href) {
  await main();
}
