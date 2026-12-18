import { appendFileSync, readFileSync, realpathSync } from "node:fs";
import { join, sep } from "node:path";
import process from "node:process";
import { pathToFileURL } from "node:url";

export const CONFIG_PATH = ".github/automation-lanes.json";
const MODEL_NAME = /^[a-z][a-z0-9._-]*$/;
const RETIRED_MODEL = /(^|[-_.])haiku($|[-_.])/i;
const EFFORT_LEVELS = new Set(["", "low", "medium", "high", "xhigh", "max"]);

const isPlainObject = (value) => value !== null && typeof value === "object" && !Array.isArray(value);

export function readLaneConfig(basePath = ".base") {
  const root = realpathSync(basePath);
  const file = realpathSync(join(root, CONFIG_PATH));
  if (!file.startsWith(root + sep)) {
    throw new Error(`${CONFIG_PATH} resolves outside base-path`);
  }
  const doc = JSON.parse(readFileSync(file, "utf8"));
  if (!isPlainObject(doc)) {
    throw new Error(`${CONFIG_PATH} must hold a JSON object`);
  }
  return doc;
}

export function readLaneBlock(basePath, lane) {
  const doc = readLaneConfig(basePath);
  const block = doc.lanes?.[lane];
  if (!isPlainObject(block)) {
    throw new Error(`${CONFIG_PATH} has no lanes.${lane} block`);
  }
  return block;
}

export function readIssueStatus(basePath) {
  const status = readLaneConfig(basePath).issueStatus;
  if (!isPlainObject(status) || !Number.isSafeInteger(status["field-id"]) || !isPlainObject(status.options)) {
    throw new Error(`${CONFIG_PATH} has no valid issueStatus block`);
  }
  return status;
}

export function readPostMerge(basePath) {
  const doc = readLaneConfig(basePath);
  return {
    paths: isPlainObject(doc.postMerge?.paths) ? doc.postMerge.paths : {},
    agentIdentity: typeof doc.agentIdentity === "string" ? doc.agentIdentity : "",
  };
}

export function readRedMain(basePath) {
  const doc = readLaneConfig(basePath);
  return {
    redMain: isPlainObject(doc.redMain) ? doc.redMain : {},
    agentIdentity: typeof doc.agentIdentity === "string" ? doc.agentIdentity : "",
  };
}

export function readModelRoute(basePath, route) {
  const entry = readLaneConfig(basePath).modelRoutes?.[route];
  if (!isPlainObject(entry)) {
    throw new Error(`${CONFIG_PATH} has no modelRoutes.${route} block`);
  }
  const profile = typeof entry.profile === "string" && entry.profile ? entry.profile : route;
  const model = entry.model;
  const effort = entry.effort ?? "";
  const maxTurns = entry["max-turns"];
  if (typeof model !== "string" || !MODEL_NAME.test(model)) {
    throw new Error(`modelRoutes.${route}.model is not a valid model name`);
  }
  if (RETIRED_MODEL.test(model)) {
    throw new Error(`modelRoutes.${route}.model rejects retired haiku model \`${model}\``);
  }
  if (typeof effort !== "string" || !EFFORT_LEVELS.has(effort)) {
    throw new Error(`modelRoutes.${route}.effort is not a valid effort level`);
  }
  if (!Number.isSafeInteger(maxTurns) || maxTurns < 1) {
    throw new Error(`modelRoutes.${route}.max-turns must be a positive integer`);
  }
  return { profile, model, effort, "max-turns": String(maxTurns) };
}

export function main(argv = process.argv.slice(2), env = process.env) {
  const [command, arg] = argv;
  const basePath = env.BASE_PATH || ".base";
  if (command !== "model-route" || !arg) {
    throw new Error("usage: lane-config.mjs model-route <route>");
  }
  const outputs = readModelRoute(basePath, arg);
  if (env.GITHUB_OUTPUT) {
    const lines = Object.entries(outputs).map(([key, value]) => `${key}=${value}\n`).join("");
    appendFileSync(env.GITHUB_OUTPUT, lines);
  }
  console.log(`lane-config: route=${arg} profile=${outputs.profile} model=${outputs.model} effort=${outputs.effort} max-turns=${outputs["max-turns"]}`);
  return 0;
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? "").href) {
  try {
    process.exitCode = main();
  } catch (error) {
    console.log(`::error title=lane-config::${String(error?.message ?? error).replaceAll(/[\r\n%]/g, " ")}`);
    process.exitCode = 1;
  }
}
