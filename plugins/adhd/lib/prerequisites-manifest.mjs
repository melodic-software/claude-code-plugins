// GENERATED from lib/prerequisites-manifest.mjs by scripts/sync-shared-copies.sh. Do not edit this copy:
// edit the canonical source, then rerun the script.
import { existsSync, readFileSync } from "node:fs";
import path from "node:path";

const KINDS = ["cli", "runtime", "system-lib", "python-pkg", "node-pkg", "env", "mcp"];
const NEEDS = ["required", "optional"];
const PLATFORMS = ["linux", "darwin", "win32"];
const ENTRY_KEYS = [
  "id",
  "kind",
  "need",
  "for",
  "detect",
  "degrade",
  "install",
  "check",
  "platforms",
  "when",
];
const OPTIONAL_KEYS = ["check", "platforms", "when"];
const DETECT_KEYS = {
  cli: { required: ["any"], optional: ["local_bin", "version", "reject_store_alias"] },
  runtime: { required: ["any"], optional: ["local_bin", "version", "reject_store_alias"] },
  "system-lib": { required: ["probe"], optional: [] },
  "python-pkg": { required: ["any", "import"], optional: [] },
  "node-pkg": { required: ["module", "paths"], optional: [] },
  env: { required: ["name"], optional: ["launcher_supplied"] },
  mcp: { required: ["server"], optional: [] },
};
const ID_RE = /^[a-z0-9][a-z0-9._+-]*$/;
export const FOR_RE = /^(plugin|(skill|hook|mcp):[A-Za-z0-9._/-]+)$/;
const CHECK_RE = /^\/[a-z0-9-]+:[a-z0-9-]+( [^\n]+)?$/;
export const MIN_RE = /^\d+(\.\d+)*$/;
const LATEST_RE =
  /^(npm:(@[a-z0-9][a-z0-9._-]*\/)?[a-z0-9][a-z0-9._-]*|github:[A-Za-z0-9][A-Za-z0-9_.-]*\/[A-Za-z0-9][A-Za-z0-9_.-]*)$/;
const MODULE_RE = /^[A-Za-z_]\w*(\.[A-Za-z_]\w*)*$/;
const NPM_RE = /^(@[a-z0-9._-]+\/)?[a-z0-9._-]+$/;
const ENV_RE = /^[A-Za-z_]\w*$/;
export const OPTION_RE = /^[A-Z0-9_]+$/;
const SERVER_RE = /^[A-Za-z0-9._-]+$/;
const MANAGER_RE = /^[a-z][a-z0-9-]*$/;

export const isObject = (v) => v !== null && typeof v === "object" && !Array.isArray(v);
const isText = (v) => typeof v === "string" && v.trim() !== "";
const isTextList = (v) => Array.isArray(v) && v.length > 0 && v.every(isText);
const matches = (v, re) => typeof v === "string" && re.test(v);

function keysErrors(obj, allowed, where) {
  return Object.keys(obj)
    .filter((k) => !allowed.includes(k))
    .map((k) => `${where}: unknown key "${k}"`);
}

function patternErrors(pattern, where, needsGroup) {
  if (!isText(pattern)) return [`${where}.pattern must be a non-empty string`];
  try {
    const groups = new RegExp(`${pattern}|`).exec("").length - 1;
    if (needsGroup && groups < 1) return [`${where}.pattern needs a capture group for the version`];
  } catch (err) {
    return [`${where}.pattern is not a valid regular expression: ${err.message}`];
  }
  return [];
}

function relativePathErrors(list, where) {
  if (!isTextList(list)) return [`${where} must be a non-empty list of paths`];
  return list
    .filter((p) => path.isAbsolute(p) || p.split(/[\\/]/).includes(".."))
    .map((p) => `${where}: "${p}" must be relative and stay inside its base`);
}

function detectVersionErrors(v, vw) {
  if (!isObject(v)) return [`${vw} must be an object`];
  const errors = keysErrors(v, ["args", "pattern", "min", "below", "latest"], vw);
  if ("latest" in v && !matches(v.latest, LATEST_RE)) {
    errors.push(`${vw}.latest must be npm:<package> or github:<owner>/<repo>`);
  }
  if (!Array.isArray(v.args) || !v.args.every((a) => typeof a === "string")) {
    errors.push(`${vw}.args must be a list of strings`);
  }
  errors.push(...patternErrors(v.pattern, vw, true));
  if (!matches(v.min, MIN_RE)) errors.push(`${vw}.min must be a dotted number such as 2.94.0`);
  if ("below" in v) {
    if (!matches(v.below, MIN_RE)) {
      errors.push(`${vw}.below must be a dotted number such as 3.0.0`);
    } else if (matches(v.min, MIN_RE) && compareVersions(v.below, v.min) <= 0) {
      errors.push(`${vw}.below must be greater than ${vw}.min`);
    }
  }
  return errors;
}

function detectProbeErrors(p, pw) {
  if (!isObject(p)) return [`${pw} must be an object`];
  const errors = keysErrors(p, ["any", "args", "pattern"], pw);
  if ("any" in p && !isTextList(p.any))
    errors.push(`${pw}.any must be a non-empty list of binary names`);
  if (!isTextList(p.args))
    errors.push(`${pw}.args must be a non-empty list; the first item is the binary`);
  errors.push(...patternErrors(p.pattern, pw, false));
  return errors;
}

function detectCliFieldErrors(detect, where) {
  const errors = [];
  if ("any" in detect && !isTextList(detect.any))
    errors.push(`${where}.any must be a non-empty list of names`);
  if ("local_bin" in detect)
    errors.push(...relativePathErrors(detect.local_bin, `${where}.local_bin`));
  if ("reject_store_alias" in detect && typeof detect.reject_store_alias !== "boolean") {
    errors.push(`${where}.reject_store_alias must be true or false`);
  }
  return errors;
}

function detectPackageAndEnvErrors(detect, where) {
  const errors = [];
  if ("import" in detect && !matches(detect.import, MODULE_RE))
    errors.push(`${where}.import must be a Python module name`);
  if ("module" in detect && !matches(detect.module, NPM_RE))
    errors.push(`${where}.module must be an npm package name`);
  if ("paths" in detect) {
    const strip = (p) =>
      typeof p === "string" ? p.replace(/^\$\{CLAUDE_PLUGIN_(DATA|ROOT)\}\/?/, "") || "." : p;
    errors.push(
      ...relativePathErrors(
        Array.isArray(detect.paths) ? detect.paths.map(strip) : detect.paths,
        `${where}.paths`,
      ),
    );
  }
  if ("name" in detect && !matches(detect.name, ENV_RE))
    errors.push(`${where}.name must be an environment variable name`);
  if ("launcher_supplied" in detect && typeof detect.launcher_supplied !== "boolean") {
    errors.push(`${where}.launcher_supplied must be true or false`);
  }
  if ("server" in detect && !matches(detect.server, SERVER_RE))
    errors.push(`${where}.server must be an MCP server name`);
  return errors;
}

function detectErrors(kind, detect, where) {
  if (!isObject(detect)) return [`${where} must be an object`];
  const shape = DETECT_KEYS[kind];
  const errors = keysErrors(detect, [...shape.required, ...shape.optional], where);
  for (const key of shape.required) {
    if (!(key in detect)) errors.push(`${where}.${key} is required for kind ${kind}`);
  }
  errors.push(...detectCliFieldErrors(detect, where));
  if ("version" in detect) errors.push(...detectVersionErrors(detect.version, `${where}.version`));
  if ("probe" in detect) errors.push(...detectProbeErrors(detect.probe, `${where}.probe`));
  errors.push(...detectPackageAndEnvErrors(detect, where));
  return errors;
}

function forScopeErrors(scopes, where) {
  if (!Array.isArray(scopes) || scopes.length === 0)
    return [`${where}.for must be a non-empty list`];
  const errors = [];
  for (const s of scopes) {
    if (!matches(s, FOR_RE)) {
      errors.push(
        `${where}.for: "${s}" must be plugin, skill:<name>, hook:<script> or mcp:<server>`,
      );
    }
  }
  if (new Set(scopes).size !== scopes.length) errors.push(`${where}.for repeats a scope`);
  return errors;
}

function installHintErrors(inst, where) {
  if (!isObject(inst) || Object.keys(inst).length === 0) {
    return [`${where}.install must be an object with at least one hint`];
  }
  const errors = [];
  for (const [k, v] of Object.entries(inst)) {
    if (!MANAGER_RE.test(k)) errors.push(`${where}.install: "${k}" is not a package-manager key`);
    if (!isText(v)) errors.push(`${where}.install.${k} must be a non-empty string`);
  }
  return errors;
}

function entryHeaderErrors(entry, where) {
  const errors = [];
  if ("id" in entry && !matches(entry.id, ID_RE))
    errors.push(`${where}.id must match ${ID_RE.source}`);
  if ("kind" in entry && !KINDS.includes(entry.kind))
    errors.push(`${where}.kind must be one of ${KINDS.join(", ")}`);
  if ("need" in entry && !NEEDS.includes(entry.need))
    errors.push(`${where}.need must be one of ${NEEDS.join(", ")}`);
  return errors;
}

function entryErrors(entry, where) {
  if (!isObject(entry)) return [`${where} must be an object`];
  const errors = keysErrors(entry, ENTRY_KEYS, where);
  for (const key of ENTRY_KEYS) {
    if (!(key in entry) && !OPTIONAL_KEYS.includes(key)) errors.push(`${where}.${key} is required`);
  }
  errors.push(...entryHeaderErrors(entry, where));
  if ("for" in entry) errors.push(...forScopeErrors(entry.for, where));
  if ("detect" in entry && KINDS.includes(entry.kind))
    errors.push(...detectErrors(entry.kind, entry.detect, `${where}.detect`));
  if ("degrade" in entry && !isText(entry.degrade))
    errors.push(`${where}.degrade must say what stops working`);
  if ("install" in entry) errors.push(...installHintErrors(entry.install, where));
  if ("check" in entry && !matches(entry.check, CHECK_RE))
    errors.push(`${where}.check must name a skill, such as /<plugin>:check`);
  if ("platforms" in entry) errors.push(...platformsErrors(entry.platforms, `${where}.platforms`));
  if ("when" in entry) errors.push(...whenErrors(entry.when, `${where}.when`));
  return errors;
}

function platformsErrors(platforms, where) {
  if (!Array.isArray(platforms) || platforms.length === 0)
    return [`${where} must be a non-empty list`];
  const errors = [];
  for (const p of platforms) {
    if (!PLATFORMS.includes(p))
      errors.push(`${where}: "${p}" must be one of ${PLATFORMS.join(", ")}`);
  }
  if (new Set(platforms).size !== platforms.length) errors.push(`${where} repeats a platform`);
  return errors;
}

const NAME = "[A-Za-z0-9._-]*[A-Za-z0-9_-][A-Za-z0-9._-]*";
const SEGMENT = "[A-Za-z0-9._*?-]*[A-Za-z0-9_*?-][A-Za-z0-9._*?-]*";
const CONFIG_RE = new RegExp(`^(${NAME}|${SEGMENT}(/${SEGMENT})+)$`);

function whenConfigItemErrors(item, where) {
  const errors = [];
  const file = typeof item === "string" ? item : isObject(item) ? item.file : undefined;
  if (!matches(file, CONFIG_RE)) {
    errors.push(
      `${where}.config_any: each item is a file name or a path from the repository root (no "..", no wildcard in a bare name), or { file, pattern }`,
    );
  }
  if (!isObject(item)) return errors;
  errors.push(...keysErrors(item, ["file", "pattern"], `${where}.config_any`));
  if (!isText(item.pattern)) errors.push(`${where}.config_any: { file, pattern } needs a pattern`);
  else if (patternErrors(item.pattern, `${where}.config_any pattern`, false).length) {
    errors.push(`${where}.config_any: ${item.file}'s pattern is not a valid regular expression`);
  }
  return errors;
}

function whenErrors(when, where) {
  if (!isObject(when)) return [`${where} must be an object`];
  const errors = keysErrors(when, ["config_any"], where);
  const list = when.config_any;
  if (!Array.isArray(list) || list.length === 0)
    return [...errors, `${where}.config_any must be a non-empty list`];
  for (const item of list) errors.push(...whenConfigItemErrors(item, where));
  return errors;
}

function validateManifest(manifest) {
  if (!isObject(manifest)) return ["the manifest must be a JSON object"];
  const errors = keysErrors(manifest, ["$schema", "session_probe", "requires"], "manifest");
  if ("$schema" in manifest && typeof manifest.$schema !== "string")
    errors.push("manifest.$schema must be a string");
  if ("session_probe" in manifest) {
    const sp = manifest.session_probe;
    if (isObject(sp)) {
      errors.push(...keysErrors(sp, ["run_if_unset_or_true"], "session_probe"));
      if ("run_if_unset_or_true" in sp && !matches(sp.run_if_unset_or_true, OPTION_RE)) {
        errors.push(
          "session_probe.run_if_unset_or_true must be an option name in capitals, such as EXAMPLE_ENABLED",
        );
      }
    } else {
      errors.push("manifest.session_probe must be an object");
    }
  }
  if (!Array.isArray(manifest.requires) || manifest.requires.length === 0) {
    errors.push("manifest.requires must be a non-empty list");
    return errors;
  }
  const seen = new Set();
  manifest.requires.forEach((entry, i) => {
    errors.push(...entryErrors(entry, `requires[${i}]`));
    if (isObject(entry) && typeof entry.id === "string") {
      if (seen.has(entry.id)) errors.push(`requires[${i}].id "${entry.id}" is declared twice`);
      seen.add(entry.id);
    }
  });
  return errors;
}

export function pluginName(root) {
  try {
    const name = JSON.parse(
      readFileSync(path.join(root, ".claude-plugin", "plugin.json"), "utf8"),
    ).name;
    if (isText(name)) return name;
  } catch {}
  return path.basename(path.resolve(root));
}

export function loadManifest(root) {
  const plugin = pluginName(root);
  const file = path.join(root, "prerequisites.json");
  if (!existsSync(file)) return { plugin, manifest: null, errors: [], absent: true };
  let manifest;
  try {
    manifest = JSON.parse(readFileSync(file, "utf8"));
  } catch (err) {
    return {
      plugin,
      manifest: null,
      errors: [`prerequisites.json is not valid JSON: ${err.message}`],
      absent: false,
    };
  }
  return { plugin, manifest, errors: validateManifest(manifest), absent: false };
}

export function compareVersions(a, b) {
  const pa = a.split(".").map(Number);
  const pb = b.split(".").map(Number);
  for (let i = 0; i < Math.max(pa.length, pb.length); i++) {
    const d = (pa[i] ?? 0) - (pb[i] ?? 0);
    if (d !== 0) return Math.sign(d);
  }
  return 0;
}
