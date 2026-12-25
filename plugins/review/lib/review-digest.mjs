import { execFileSync, spawnSync } from "node:child_process";
import { existsSync, readFileSync, realpathSync } from "node:fs";
import { homedir } from "node:os";
import { isAbsolute, join, relative, resolve } from "node:path";
import { fileURLToPath } from "node:url";

import { findRoot, personalOverrideApplies } from "./view-settings.mjs";

export const DEFAULTS = Object.freeze({
  digest_policy: "offer",
  max_files: 5,
  max_changed_lines: 200,
  blast_radius: ["HIGH", "CRITICAL"],
  risk_paths: [".github/workflows/**", "**/hooks/**", "**/migrations/**"],
  opt_in_label: "explain-change",
});
export const CONFIG_PATHS = Object.freeze([
  "config/review-digest.yaml",
  "config/review-digest.local.yaml",
  "config/rendered-views.yaml",
  "config/rendered-views.local.yaml",
  "docs/conventions/review-digest.yaml",
  "docs/conventions/review-digest.local.yaml",
  "docs/conventions/rendered-views.yaml",
  "docs/conventions/rendered-views.local.yaml",
  ".gitmodules",
]);
const TEAM_YAML = "docs/conventions/review-digest.yaml";
const TEAM_YAMLS = Object.freeze(["config/review-digest.yaml", TEAM_YAML]);
export const PERSONAL_YAML = "docs/conventions/review-digest.local.yaml";
const PERSONAL_YAMLS = Object.freeze(["config/review-digest.local.yaml", PERSONAL_YAML]);
export const OPTION_NAMES = Object.freeze({
  digest_policy: "digest_policy",
  max_files: "digest_max_files",
  max_changed_lines: "digest_max_changed_lines",
  blast_radius: "digest_blast_radius",
  risk_paths: "digest_risk_paths",
  opt_in_label: "digest_opt_in_label",
});
const YAML_PARSER = fileURLToPath(new URL("./yaml-subset.awk", import.meta.url));
export const POLICIES = ["off", "offer", "always"];
export const LEVELS = ["LOW", "MEDIUM", "HIGH", "CRITICAL"];

const isCount = (v) => Number.isInteger(v) && v >= 0;
const isStrings = (v) => Array.isArray(v) && v.every((s) => typeof s === "string" && s !== "");
export const MAX_RISK_PATHS = 64;
export const MAX_GLOB_LENGTH = 256;
const isGlobs = (v) =>
  isStrings(v) && v.length <= MAX_RISK_PATHS && v.every((s) => s.length <= MAX_GLOB_LENGTH);
const VALID = {
  digest_policy: (v) => POLICIES.includes(v),
  max_files: isCount,
  max_changed_lines: isCount,
  blast_radius: (v) => isStrings(v) && v.every((s) => LEVELS.includes(s)),
  risk_paths: isGlobs,
  opt_in_label: (v) => typeof v === "string",
};

const real = (p) => {
  try {
    return realpathSync(p);
  } catch {
    return resolve(p);
  }
};
export const within = (child, parent) => {
  const rel = relative(parent, child);
  return rel === "" || (!rel.startsWith("..") && !isAbsolute(rel));
};

export function gitOut(root, args) {
  try {
    return execFileSync("git", ["-C", root, ...args], {
      encoding: "utf8",
      stdio: ["ignore", "pipe", "ignore"],
    });
  } catch {
    return null;
  }
}
const git = (root, args) => gitOut(root, args) !== null;
export const isSha = (v) => typeof v === "string" && /^[0-9a-f]{40}$/.test(v);

export function baseReader(root, baseOid, warnings) {
  if (!isSha(baseOid)) {
    warnings.push("team: no baseRefOid in the facts; team layer ignored");
    return { ref: null, root, read: () => null };
  }
  if (!git(root, ["cat-file", "-e", `${baseOid}^{commit}`])) {
    warnings.push(`team: base commit ${baseOid} is not in this clone; team layer ignored`);
    return { ref: null, root, read: () => null };
  }
  return { ref: baseOid, root, read: (rel) => gitOut(root, ["show", `${baseOid}:${rel}`]) };
}

export function projectRootOf(root) {
  return root &&
    !within(real(homedir()), real(root)) &&
    git(root, ["rev-parse", "--is-inside-work-tree"])
    ? root
    : null;
}

export function userConfigLayer(options) {
  const value = Object.create(null);
  for (const [key, name] of Object.entries(OPTION_NAMES)) {
    const raw = options[name];
    if (typeof raw !== "string" || raw === "" || raw.startsWith("${user_config.")) continue;
    if (COUNT_KEYS.includes(key)) value[key] = /^(0|[1-9]\d*)$/.test(raw) ? Number(raw) : raw;
    else if (key === "blast_radius" || key === "risk_paths") {
      try {
        value[key] = JSON.parse(raw);
      } catch {
        value[key] = raw;
      }
    } else value[key] = raw;
  }
  return value;
}

export function addSetting(options, arg) {
  const eq = typeof arg === "string" ? arg.indexOf("=") : -1;
  const name = eq > 0 ? arg.slice(0, eq) : "";
  if (!Object.values(OPTION_NAMES).includes(name)) return false;
  options[name] = arg.slice(eq + 1);
  return true;
}

const COUNT_KEYS = ["max_files", "max_changed_lines"];

export function parseYamlLayer(text, label, path, warnings) {
  const parsed = spawnSync("awk", ["-f", YAML_PARSER], {
    input: text,
    encoding: "utf8",
    env: { ...process.env, LC_ALL: "C" },
  });
  if (parsed.error) {
    warnings.push(
      `${label} ${path}: cannot run awk (${parsed.error.code ?? parsed.error.message}); layer ignored`,
    );
    return null;
  }
  if (parsed.status !== 0) {
    const failure =
      (parsed.stdout ?? "").split("\n").find((l) => l.startsWith("error\t")) ??
      "error\t?\tunreadable";
    const [, line, message] = failure.split("\t");
    warnings.push(`${label} ${path}: line ${line}: ${message}; layer ignored`);
    return null;
  }
  const value = Object.create(null);
  for (const record of parsed.stdout.split("\n").filter(Boolean)) {
    const tab = record.indexOf("\t");
    const [key, ...rest] = record.slice(0, tab).split(".");
    const raw = record.slice(tab + 1);
    if (rest.length === 0)
      value[key] = COUNT_KEYS.includes(key) && /^(0|[1-9]\d*)$/.test(raw) ? Number(raw) : raw;
    else if (rest.length === 1 && /^\d+$/.test(rest[0]))
      value[key] = [...(Array.isArray(value[key]) ? value[key] : []), raw];
    else value[key] = {};
  }
  for (const [, key] of text.matchAll(/^([A-Za-z0-9_-]+):[ \t]*\[[ \t]*\][ \t]*(?:#.*)?\r?$/gm)) {
    if (!(key in value)) value[key] = [];
  }
  return value;
}

function readTeamDigest(base, warnings) {
  for (const rel of TEAM_YAMLS) {
    const yaml = base.read(rel);
    if (yaml !== null) return { rel, value: parseYamlLayer(yaml, "team", rel, warnings) };
  }
  for (const rel of TEAM_YAMLS) {
    if (base.ref && existsSync(join(base.root, rel))) {
      warnings.push(`team ${rel}: not on the base commit ${base.ref}; layer ignored`);
      break;
    }
  }
  return null;
}

export function resolveDigestConfig(baseOid, options = {}) {
  const warnings = [];
  const config = {};
  for (const [key, value] of Object.entries(DEFAULTS)) config[key] = { value, source: "default" };
  const root = projectRootOf(findRoot());
  const layers = [];
  const user = userConfigLayer(options);
  if (Object.keys(user).length) layers.push({ label: "userConfig", path: "", value: user });
  if (root) {
    const base = baseReader(root, baseOid, warnings);
    const team = readTeamDigest(base, warnings);
    if (team?.value)
      layers.push({ label: "team", path: `${base.ref}:${team.rel}`, value: team.value });
    for (const personalRel of PERSONAL_YAMLS) {
      const personal = join(root, personalRel);
      if (!existsSync(personal)) continue;
      if (!personalOverrideApplies(root, personal, warnings)) continue;
      const value = parseYamlLayer(
        readFileSync(personal, "utf8"),
        "personal-override",
        personal,
        warnings,
      );
      if (value) layers.push({ label: "personal-override", path: personal, value });
      break;
    }
  }
  for (const layer of layers) {
    const where = layer.path ? `${layer.label} ${layer.path}` : layer.label;
    for (const [key, value] of Object.entries(layer.value)) {
      if (key === "$schema") continue;
      if (!Object.hasOwn(VALID, key)) {
        warnings.push(`${where}: unknown key ${key} is inert`);
      } else if (VALID[key](value)) {
        config[key] = { value, source: where };
      } else {
        warnings.push(`${where}: invalid ${key}; key ignored`);
      }
    }
  }
  return { config, warnings };
}

export function globMatcher(glob, { nocase = false } = {}) {
  const fold = (s) => (nocase ? s.toLowerCase() : s);
  const tokens = [];
  const chars = [...glob];
  for (let i = 0; i < chars.length; i += 1) {
    const c = chars[i];
    if (c === "*" && chars[i + 1] === "*") {
      const slash = chars[i + 2] === "/";
      tokens.push({ kind: slash ? "dirs" : "any" });
      i += slash ? 2 : 1;
    } else if (c === "*") {
      tokens.push({ kind: "seg" });
    } else if (c === "?") {
      tokens.push({ kind: "one" });
    } else {
      tokens.push({ kind: "lit", ch: fold(c) });
    }
  }
  const end = tokens.length;
  const inside = (t) => end + 1 + t;
  const close = (states) => {
    const stack = [...states];
    while (stack.length) {
      const s = stack.pop();
      if (s >= end) continue;
      const k = tokens[s].kind;
      if ((k === "seg" || k === "any" || k === "dirs") && !states.has(s + 1)) {
        states.add(s + 1);
        stack.push(s + 1);
      }
    }
    return states;
  };
  return {
    test(path) {
      let states = close(new Set([0]));
      for (const raw of String(path)) {
        const ch = fold(raw);
        const next = new Set();
        for (const s of states) {
          if (s > end) {
            const t = s - end - 1;
            next.add(s);
            if (ch === "/") next.add(t + 1);
            continue;
          }
          if (s === end) continue;
          const tok = tokens[s];
          if (tok.kind === "lit") {
            if (ch === tok.ch) next.add(s + 1);
          } else if (tok.kind === "one") {
            if (ch !== "/") next.add(s + 1);
          } else if (tok.kind === "seg") {
            if (ch !== "/") next.add(s);
          } else if (tok.kind === "any") {
            next.add(s);
          } else {
            next.add(inside(s));
            if (ch === "/") next.add(s + 1);
          }
        }
        if (!next.size) return false;
        states = close(next);
      }
      return states.has(end);
    },
  };
}

export const normPath = (p) =>
  String(p)
    .replace(/\\/g, "/")
    .replace(/\/{2,}/g, "/")
    .replace(/^(\.\/)+/, "");

export const labelNames = (facts) =>
  (Array.isArray(facts.labels) ? facts.labels : []).map((l) =>
    typeof l === "string" ? l : l?.name,
  );

export function readFacts(name) {
  let facts;
  try {
    facts = JSON.parse(readFileSync(0, "utf8"));
  } catch (error) {
    process.stderr.write(`${name}: facts are not JSON (${error.message})\n`);
    return null;
  }
  if (facts && typeof facts === "object" && !Array.isArray(facts)) return facts;
  process.stderr.write(`${name}: facts must be a JSON object\n`);
  return null;
}

export function triggers(facts, blastRadius, config) {
  const value = (key) => config[key].value;
  const files = Array.isArray(facts.files) ? facts.files : [];
  const paths = files
    .map((f) => (f && typeof f.path === "string" ? normPath(f.path) : ""))
    .filter(Boolean);
  const num = (n) => (Number.isFinite(n) ? n : 0);
  const changed =
    facts.additions !== undefined || facts.deletions !== undefined
      ? num(facts.additions) + num(facts.deletions)
      : files.reduce((sum, f) => sum + num(f?.additions) + num(f?.deletions), 0);
  const patterns = [
    ...CONFIG_PATHS.map((p) => globMatcher(p, { nocase: true })),
    ...value("risk_paths").map((p) => globMatcher(p)),
  ];

  const fired = [];
  if (paths.length > value("max_files")) fired.push("files");
  if (changed > value("max_changed_lines")) fired.push("changed-lines");
  if (value("blast_radius").includes(blastRadius)) fired.push("blast-radius");
  if (paths.some((p) => patterns.some((re) => re.test(p)))) fired.push("risk-path");
  if (value("opt_in_label") !== "" && labelNames(facts).includes(value("opt_in_label")))
    fired.push("label");
  return { triggers: fired, facts: { files: paths.length, changed_lines: changed } };
}

export function decide(facts, options, config) {
  const { triggers: fired, facts: counts } = triggers(facts, options.blastRadius, config);
  let action;
  if (options.requested) action = "build";
  else if (options.policy === "off") action = "skip";
  else if (options.policy === "always" && options.event === "ready") action = "build";
  else action = fired.length ? "offer" : "skip";
  return { action, triggers: fired, facts: counts };
}
