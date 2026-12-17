import { readFileSync } from "node:fs";

const TRIGGER_OPTION_SPECS = [
  { key: "event-name", envVar: "EVENT_NAME", defaultEnvVar: "OPT_DEFAULT_EVENT_NAME" },
  { key: "event-path", envVar: "EVENT_PATH", defaultEnvVar: "OPT_DEFAULT_EVENT_PATH" },
  { key: "standards-path", envVar: "STANDARDS_DIR", defaultValue: "", dedicatedInput: true },
  { key: "pr-number", envVar: "PR_NUMBER", defaultValue: "" },
  { key: "denied-actor-ids", envVar: "DENIED_ACTOR_IDS", defaultValue: "" },
  { key: "triggering-actor", envVar: "TRIGGERING_ACTOR", defaultEnvVar: "OPT_DEFAULT_TRIGGERING_ACTOR" },
  { key: "dispatcher-run-id", envVar: "DISPATCHER_RUN_ID", defaultValue: "" },
  { key: "dispatcher-workflow", envVar: "DISPATCHER_WORKFLOW", defaultValue: "" },
  { key: "run-dispatcher-workflow", envVar: "RUN_DISPATCHER_WORKFLOW", defaultValue: "" },
  { key: "run-dispatcher-upstreams", envVar: "RUN_DISPATCHER_UPSTREAMS", defaultValue: "" },
  { key: "run-dispatcher-relay", envVar: "RUN_DISPATCHER_RELAY", defaultValue: "" },
  { key: "expected-upstream-head", envVar: "EXPECTED_UPSTREAM_HEAD", defaultValue: "" },
  { key: "pushed-commit", envVar: "PUSHED_COMMIT", defaultValue: "" },
  { key: "lanes-app-id", envVar: "LANES_APP_ID", defaultValue: "", dedicatedInput: true },
  { key: "dispatched-workflow", envVar: "DISPATCHED_WORKFLOW", defaultValue: "" },
  { key: "reconciler-workflow", envVar: "RECONCILER_WORKFLOW", defaultValue: "" },
  { key: "ci-status-rerun-workflow", envVar: "CI_STATUS_RERUN_WORKFLOW", defaultValue: "" },
  { key: "require-kind", envVar: "REQUIRE_KIND", defaultValue: "" },
  { key: "app-label", envVar: "APP_LABEL", defaultValue: "" },
  { key: "app-field-id", envVar: "APP_FIELD_ID", defaultValue: "" },
  { key: "app-field-option", envVar: "APP_FIELD_OPTION", defaultValue: "" },
  { key: "app-field-name", envVar: "APP_FIELD_NAME", defaultValue: "" },
  { key: "app-field-option-name", envVar: "APP_FIELD_OPTION_NAME", defaultValue: "" },
  { key: "app-field-config", envVar: "APP_FIELD_CONFIG", defaultValue: "" },
  { key: "bot-sender-ids", envVar: "BOT_SENDER_IDS", defaultValue: "" },
  { key: "trusted-workflow-run-path", envVar: "TRUSTED_WORKFLOW_RUN_PATH", defaultValue: "" },
  { key: "trusted-workflow-run-job", envVar: "TRUSTED_WORKFLOW_RUN_JOB", defaultValue: "" },
  { key: "issue-author", envVar: "ISSUE_AUTHOR", defaultValue: "" },
  { key: "fault-reason", envVar: "FAULT_REASON", defaultValue: "" },
  { key: "require-pr", envVar: "REQUIRE_PR", defaultValue: "true" },
];

const KNOWN_TRIGGER_OPTION_KEYS = new Set(TRIGGER_OPTION_SPECS.map((spec) => spec.key));

function isPlainObject(value) {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

function parseJsonOptionObject(raw, label) {
  let parsed;
  try {
    parsed = JSON.parse(raw);
  } catch (error) {
    throw new Error(`${label} is not valid JSON: ${error instanceof Error ? error.message : String(error)}`);
  }
  if (!isPlainObject(parsed)) {
    throw new Error(`${label} must be a JSON object`);
  }
  if (Object.hasOwn(parsed, "github-token")) {
    throw new Error(`github-token must be passed as a dedicated input, not via ${label}`);
  }
  for (const key of Object.keys(parsed)) {
    if (!KNOWN_TRIGGER_OPTION_KEYS.has(key)) {
      throw new Error(`unknown option "${key}" in ${label}`);
    }
  }
  return parsed;
}

function stringifyOptionValue(value) {
  if (typeof value === "string") return value;
  if (typeof value === "boolean") return value ? "true" : "false";
  if (typeof value === "number") {
    if (!Number.isFinite(value)) throw new Error("option numeric value must be finite");
    return String(value);
  }
  return JSON.stringify(value);
}

function readOptionOverlay(rawEnv) {
  const payloadPath = (rawEnv.OPTIONS_PAYLOAD_FILE ?? "").trim();
  const rawOptions = (rawEnv.OPTIONS_JSON ?? "").trim();
  const payloadObj = payloadPath === "" ? {} : parseJsonOptionObject(readFileSync(payloadPath, "utf8"), "payload-file");
  const optionsObj = rawOptions === "" ? {} : parseJsonOptionObject(rawOptions, "options-json");
  return { ...payloadObj, ...optionsObj };
}

function defaultForSpec(rawEnv, spec) {
  if (spec.defaultEnvVar !== undefined && rawEnv[spec.defaultEnvVar] !== undefined) {
    return rawEnv[spec.defaultEnvVar] ?? "";
  }
  return spec.defaultValue ?? "";
}

function resolveOptionValue(rawEnv, overlay, spec, strict) {
  const effectiveDefault = defaultForSpec(rawEnv, spec);
  const hasOverlay = Object.hasOwn(overlay, spec.key) && overlay[spec.key] !== undefined && overlay[spec.key] !== null;
  if (strict) {
    const dedicated = spec.dedicatedInput ? (rawEnv[spec.envVar] ?? "") : "";
    if (dedicated !== "") {
      return dedicated;
    }
    return hasOverlay ? stringifyOptionValue(overlay[spec.key]) : effectiveDefault;
  }
  const legacy = rawEnv[spec.envVar] ?? "";
  if (legacy !== "" && legacy !== effectiveDefault) {
    return legacy;
  }
  return hasOverlay ? stringifyOptionValue(overlay[spec.key]) : rawEnv[spec.envVar];
}

export function resolveTrustedTriggerEnv(rawEnv) {
  const strict = rawEnv.CHECK_TRUSTED_TRIGGER_STRICT_OPTIONS === "true";
  const overlay = readOptionOverlay(rawEnv);
  const merged = { ...rawEnv };
  if (strict) {
    delete merged.TRUSTED_ACTORS_PATH;
  }
  for (const spec of TRIGGER_OPTION_SPECS) {
    const resolved = resolveOptionValue(rawEnv, overlay, spec, strict);
    if (resolved !== undefined) {
      merged[spec.envVar] = resolved;
    }
  }
  return merged;
}
