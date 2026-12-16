import { appendFileSync, readFileSync, realpathSync } from "node:fs";
import { join, sep } from "node:path";
import process from "node:process";
import { pathToFileURL } from "node:url";

export const DEFAULT_CONFIG_PATH = "automation.json";

const CORE_SCOPES = Object.freeze(["contents", "pull-requests", "issues"]);
const ALLOWED_LEVELS = new Set(["read", "write"]);
const ALLOWED_GRANT_KEYS = new Set([
  "contents",
  "pull-requests",
  "issues",
  "actions",
  "actions-variables",
]);

export const DEFAULT_GRANTS_BY_EFFECT = Object.freeze({
  "read-only": Object.freeze({
    contents: "read",
    "pull-requests": "read",
    issues: "read",
  }),
  comment: Object.freeze({
    contents: "read",
    "pull-requests": "read",
    issues: "write",
  }),
  label: Object.freeze({
    contents: "read",
    "pull-requests": "read",
    issues: "write",
  }),
  "issue-write": Object.freeze({
    contents: "read",
    "pull-requests": "read",
    issues: "write",
  }),
  "branch-push": Object.freeze({
    contents: "write",
    "pull-requests": "read",
    issues: "read",
  }),
  "pull-request-write": Object.freeze({
    contents: "read",
    "pull-requests": "write",
    issues: "write",
  }),
  "merge-queue": Object.freeze({
    contents: "write",
    "pull-requests": "write",
    issues: "write",
    actions: "read",
  }),
});

const STAGE_KEYS_BY_ACTIVITY = Object.freeze({
  triage: Object.freeze(["work-triage"]),
  admit: Object.freeze(["work-admission"]),
  explore: Object.freeze(["exploration"]),
  research: Object.freeze(["research"]),
  implement: Object.freeze(["work-implementation"]),
  "spec-verify": Object.freeze(["specVerify", "spec-verify"]),
  unblock: Object.freeze(["pull-request-unblocking"]),
  merge: Object.freeze(["merge"]),
  simplify: Object.freeze(["code-simplification"]),
  "simplify-code": Object.freeze(["code-simplification"]),
  tidy: Object.freeze(["code-tidying"]),
  "tidy-code": Object.freeze(["code-tidying"]),
  "scan-architecture": Object.freeze([
    "scanArchitecture",
    "architecture-scanning",
  ]),
  "file-architecture-findings": Object.freeze([
    "scanArchitecture",
    "architecture-scanning",
  ]),
  "run-mutation-tests": Object.freeze([
    "mutationTesting",
    "mutation-testing",
  ]),
  "analyze-telemetry": Object.freeze(["telemetry-analysis"]),
});

const isPlainObject = (value) =>
  value !== null && typeof value === "object" && !Array.isArray(value);

function isStageDisabled(stages, activity) {
  if (!isPlainObject(stages)) {
    return false;
  }
  const keys = [activity, ...(STAGE_KEYS_BY_ACTIVITY[activity] ?? [])];
  for (const key of keys) {
    const stage = stages[key];
    if (!isPlainObject(stage)) {
      continue;
    }
    if (
      (typeof stage.enabled === "boolean" && !stage.enabled) ||
      stage.mode === "off"
    ) {
      return true;
    }
  }
  return false;
}

export function readAutomationConfig(
  basePath = ".base",
  configPath = DEFAULT_CONFIG_PATH,
) {
  const root = realpathSync(basePath);
  const file = realpathSync(join(root, configPath));
  if (!file.startsWith(root + sep)) {
    throw new Error(`${configPath} resolves outside base-path`);
  }
  const doc = JSON.parse(readFileSync(file, "utf8"));
  if (!isPlainObject(doc)) {
    throw new Error(`${configPath} must hold a JSON object`);
  }
  if (doc.schemaVersion !== 1) {
    throw new Error(`${configPath}.schemaVersion must be 1`);
  }
  if (!isPlainObject(doc.capabilities)) {
    throw new Error(`${configPath}.capabilities must be an object`);
  }
  return doc;
}

function applyOptionalGrantScopes(rawGrant, grant, field) {
  if (rawGrant.actions !== undefined) {
    if (rawGrant.actions !== "read") {
      throw new Error(`${field}.actions must be "read"`);
    }
    grant.actions = "read";
  }
  if (rawGrant["actions-variables"] !== undefined) {
    if (rawGrant["actions-variables"] !== "write") {
      throw new Error(`${field}["actions-variables"] must be "write"`);
    }
    grant["actions-variables"] = "write";
  }
}

function enforceGrantCeiling(grant, effect) {
  const ceiling = DEFAULT_GRANTS_BY_EFFECT[effect];
  for (const scope of CORE_SCOPES) {
    if (grant[scope] === "write" && ceiling[scope] !== "write") {
      throw new Error(
        `grant scope "${scope}: write" exceeds effect "${effect}" ceiling`,
      );
    }
  }
  if (effect === "read-only" && grant["actions-variables"] === "write") {
    throw new Error(
      'grant scope "actions-variables: write" exceeds effect "read-only" ceiling',
    );
  }
}

function validateGrant(rawGrant, effect, field) {
  if (!isPlainObject(rawGrant)) {
    throw new Error(`${field} must be an object`);
  }
  for (const key of Object.keys(rawGrant)) {
    if (!ALLOWED_GRANT_KEYS.has(key)) {
      throw new Error(`${field} has unsupported scope "${key}"`);
    }
  }
  const grant = {};
  for (const scope of CORE_SCOPES) {
    const level = rawGrant[scope];
    if (typeof level !== "string" || !ALLOWED_LEVELS.has(level)) {
      throw new Error(`${field}.${scope} must be "read" or "write"`);
    }
    grant[scope] = level;
  }
  applyOptionalGrantScopes(rawGrant, grant, field);
  enforceGrantCeiling(grant, effect);
  return Object.freeze(grant);
}

const DISABLED_GRANT = Object.freeze({ applies: false, effect: "", grant: null });

function checkOptionalBoolean(value, errorMessage) {
  if (value !== undefined && typeof value !== "boolean") {
    throw new Error(errorMessage);
  }
  return value === undefined || value;
}

function resolveAllowedEffects(lanePolicy, lane) {
  const allowedEffects =
    lanePolicy.allowedEffects === undefined
      ? ["read-only"]
      : lanePolicy.allowedEffects;
  if (!Array.isArray(allowedEffects) || allowedEffects.length === 0) {
    throw new Error(
      `capabilities.${lane}.allowedEffects must be a non-empty array`,
    );
  }
  for (const allowed of allowedEffects) {
    if (
      typeof allowed !== "string" ||
      !Object.hasOwn(DEFAULT_GRANTS_BY_EFFECT, allowed)
    ) {
      throw new Error(
        `capabilities.${lane}.allowedEffects has invalid effect "${String(allowed)}"`,
      );
    }
  }
  return allowedEffects;
}

export function resolveAutomationGrant({
  basePath = ".base",
  configPath = DEFAULT_CONFIG_PATH,
  lane,
  activity,
}) {
  if (typeof lane !== "string" || lane === "") {
    throw new Error("LANE is required");
  }
  if (typeof activity !== "string" || activity === "") {
    throw new Error("ACTIVITY is required");
  }
  const doc = readAutomationConfig(basePath, configPath);
  if (
    !Object.hasOwn(doc.capabilities, lane) ||
    !isPlainObject(doc.capabilities[lane])
  ) {
    throw new Error(`capability "${lane}" is not defined in ${configPath}`);
  }
  const lanePolicy = doc.capabilities[lane];
  if (!checkOptionalBoolean(lanePolicy.enabled, `capabilities.${lane}.enabled must be boolean`)) {
    return DISABLED_GRANT;
  }
  const activities = lanePolicy.activities;
  if (
    !isPlainObject(activities) ||
    !Object.hasOwn(activities, activity) ||
    !isPlainObject(activities[activity])
  ) {
    throw new Error(
      `activity "${activity}" is not defined in capability "${lane}"`,
    );
  }
  const activityPolicy = activities[activity];
  if (
    !checkOptionalBoolean(
      activityPolicy.enabled,
      `capabilities.${lane}.activities.${activity}.enabled must be boolean`,
    ) ||
    isStageDisabled(doc.stages, activity)
  ) {
    return DISABLED_GRANT;
  }
  const allowedEffects = resolveAllowedEffects(lanePolicy, lane);
  const effect = activityPolicy.effect;
  if (
    typeof effect !== "string" ||
    !Object.hasOwn(DEFAULT_GRANTS_BY_EFFECT, effect)
  ) {
    throw new Error(
      `capabilities.${lane}.activities.${activity}.effect is invalid`,
    );
  }
  if (!allowedEffects.includes(effect)) {
    throw new Error(
      `effect "${effect}" is forbidden by capability "${lane}"`,
    );
  }
  const rawGrant = activityPolicy.grant ?? DEFAULT_GRANTS_BY_EFFECT[effect];
  const grant = validateGrant(
    rawGrant,
    effect,
    `capabilities.${lane}.activities.${activity}.grant`,
  );
  return Object.freeze({ applies: true, effect, grant });
}

export function main(env = process.env) {
  const basePath = env.BASE_PATH || ".base";
  const configPath = env.CONFIG_PATH || DEFAULT_CONFIG_PATH;
  const lane = env.LANE || "";
  const activity = env.ACTIVITY || "";
  const resolved = resolveAutomationGrant({
    basePath,
    configPath,
    lane,
    activity,
  });
  const outputs = resolved.applies
    ? {
        applies: "true",
        effect: resolved.effect,
        contents: resolved.grant.contents,
        "pull-requests": resolved.grant["pull-requests"],
        issues: resolved.grant.issues,
        actions: resolved.grant.actions ?? "",
        "actions-variables": resolved.grant["actions-variables"] ?? "",
      }
    : {
        applies: "false",
        effect: "",
        contents: "",
        "pull-requests": "",
        issues: "",
        actions: "",
        "actions-variables": "",
      };
  if (env.GITHUB_OUTPUT) {
    const lines = Object.entries(outputs)
      .map(([key, value]) => `${key}=${value}\n`)
      .join("");
    appendFileSync(env.GITHUB_OUTPUT, lines);
  }
  console.log(
    `automation-grant: lane=${lane} activity=${activity} applies=${outputs.applies} effect=${outputs.effect || "none"}`,
  );
  return 0;
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? "").href) {
  try {
    process.exitCode = main();
  } catch (error) {
    console.log(
      `::error title=automation-grant::${String(error?.message ?? error).replaceAll(/[\r\n%]/g, " ")}`,
    );
    process.exitCode = 1;
  }
}
