#!/usr/bin/env node
import { spawnSync } from "node:child_process";
import { existsSync, lstatSync, readdirSync, readFileSync, realpathSync } from "node:fs";
import { homedir } from "node:os";
import { dirname, join, sep } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

function findPluginRoot(fromUrl) {
  let dir = dirname(fileURLToPath(fromUrl));
  while (!existsSync(join(dir, ".claude-plugin", "plugin.json"))) {
    const parent = dirname(dir);
    if (parent === dir) throw new Error(`Could not locate plugin root from ${fromUrl}`);
    dir = parent;
  }
  return dir;
}
const PLUGIN_ROOT = findPluginRoot(import.meta.url);
const pluginPath = (rel) => join(PLUGIN_ROOT, rel);
const pluginUrl = (rel) => pathToFileURL(pluginPath(rel));

const { validateData } = await import(pluginUrl("lib/setup-apply.mjs").href);
const { parse } = await import(pluginUrl("lib/yaml-subset.mjs").href);

const SKILL = pluginPath("skills/council");
const SCHEMA = pluginPath("schemas/review.schema.json");
const FILE = "docs/conventions/review.yaml";
const FILES = ["config/review.yaml", FILE];
const KEYS = {
  lanes: "council_lanes",
  max_rounds: "council_max_rounds",
  scores: "council_scores",
  members: "council_members",
  panel: "council_panel",
  rules: "council_rules",
};
const STRUCTURED = new Set(["council_members", "council_panel", "council_rules"]);
export const DEFAULTS = {
  council_lanes: "off",
  council_max_rounds: 1,
  council_scores: "off",
  council_members: {
    correctness: { provider: "claude", model: "opus", brief: "correctness" },
    design: { provider: "claude", model: "opus", brief: "design" },
    adversarial: { provider: "claude", model: "opus", brief: "adversarial" },
  },
  council_panel: null,
  council_rules: [],
};
const RISK = ["LOW", "MEDIUM", "HIGH", "CRITICAL"];

const usage = (msg) => {
  process.stderr.write(`council-plan.mjs: ${msg}\n`);
  process.exit(2);
};
function flags(argv, known) {
  const out = {};
  for (let i = 0; i < argv.length; i++) {
    const name = argv[i].replace(/^--/, "");
    if (!argv[i].startsWith("--") || !known.includes(name))
      usage(`unknown argument ${JSON.stringify(argv[i])}`);
    if (i + 1 >= argv.length) usage(`--${name} needs a value`);
    out[name] = argv[++i];
  }
  return out;
}
const readYaml = (path) => parse(readFileSync(path, "utf8"));
const councilSpecs = () => {
  const props = JSON.parse(readFileSync(SCHEMA, "utf8")).properties;
  return Object.fromEntries(Object.values(KEYS).map((k) => [k, props[k]]));
};

const none = (read_at, ...problems) => ({ doc: null, read_at, problems });

function repositoryLayer(root, ref) {
  const real = realpathSync(root);
  const home = homedir();
  if (real === home || home.startsWith(real.endsWith(sep) ? real : real + sep))
    return none(`none (${real} is $HOME or an ancestor of it)`);
  let text;
  let readAt;
  let rel = FILE;
  if (ref === undefined) {
    rel = FILES.find((cand) => existsSync(join(real, cand))) ?? FILE;
    const path = join(real, rel);
    if (!existsSync(path)) return none(`working tree, no ${FILE}`);
    const stat = lstatSync(path);
    if (stat.isSymbolicLink() || realpathSync(path) !== path || !stat.isFile()) {
      return none(
        "working tree",
        `${rel}: not a regular file inside the repository; repository layer dropped`,
      );
    }
    text = readFileSync(path, "utf8");
    readAt = "working tree";
  } else {
    if (!/^[A-Za-z0-9._/-]+$/.test(ref) || ref.startsWith("-") || ref.includes("..")) {
      return none(`none (ref ${JSON.stringify(ref)} is outside the allowed characters)`);
    }
    const sha = spawnSync(
      "git",
      ["-C", real, "rev-parse", "--verify", "--quiet", `${ref}^{commit}`],
      { encoding: "utf8" },
    );
    if (sha.status !== 0) return none(`none (${ref} does not exist)`);
    readAt = `${ref} (${sha.stdout.trim()})`;
    let entry = "";
    for (const cand of FILES) {
      entry = spawnSync("git", ["-C", real, "ls-tree", ref, "--", cand], {
        encoding: "utf8",
      }).stdout.trim();
      if (entry !== "") {
        rel = cand;
        break;
      }
    }
    if (entry === "") return none(`${readAt}, no ${FILE}`);
    if (!/^100(644|755) blob /.test(entry))
      return none(
        readAt,
        `${rel}: the committed entry is not a regular file; repository layer dropped`,
      );
    const shown = spawnSync("git", ["-C", real, "show", `${ref}:${rel}`], { encoding: "utf8" });
    if (shown.status !== 0) return none(`${readAt}, no ${rel}`);
    text = shown.stdout;
  }
  try {
    return { doc: parse(text) ?? {}, path: rel, read_at: readAt, problems: [] };
  } catch (e) {
    return none(readAt, `${rel}: ${e.message}; repository layer dropped`);
  }
}

function userLayer(file) {
  if (file === undefined) return { doc: {}, problems: [] };
  let raw;
  try {
    raw = JSON.parse(readFileSync(file, "utf8"));
  } catch (e) {
    return { doc: {}, problems: [`user options file: ${e.message}; user layer dropped`] };
  }
  const doc = {};
  const problems = [];
  for (const k of Object.values(KEYS)) {
    let v = raw?.[k];
    if (
      v === undefined ||
      v === null ||
      v === "" ||
      (typeof v === "string" && v.startsWith("${user_config."))
    )
      continue;
    if (k === "council_lanes") {
      problems.push("userConfig: council_lanes is repository-only; ignored");
      continue;
    }
    if (STRUCTURED.has(k) && typeof v === "string") {
      try {
        v = JSON.parse(v);
      } catch (e) {
        problems.push(`userConfig: ${k}: not JSON (${e.message}); layer dropped`);
        continue;
      }
    }
    if (k === "council_max_rounds" && typeof v === "string" && /^[0-9]+$/.test(v)) v = Number(v);
    doc[k] = v;
  }
  return { doc, problems };
}

export function resolveConfig({ root, ref, userFile }) {
  const specs = councilSpecs();
  const repo = repositoryLayer(root, ref);
  const user = userLayer(userFile);
  const problems = [...repo.problems, ...user.problems];
  const layers = [
    { name: repo.path ?? FILE, doc: repo.doc ?? {} },
    { name: "userConfig", doc: user.doc },
  ];
  const candidates = {};
  for (const k of Object.values(KEYS)) {
    candidates[k] = [];
    for (const layer of layers) {
      if (!Object.hasOwn(layer.doc, k)) continue;
      const bad = validateData(specs[k], layer.doc[k], k);
      if (bad.length) problems.push(`${layer.name}: ${bad.join("; ")}; layer dropped for ${k}`);
      else candidates[k].push({ value: layer.doc[k], layer: layer.name });
    }
    candidates[k].push({ value: DEFAULTS[k], layer: "default" });
  }
  const out = {};
  const pick = (k, invalid = () => null) => {
    for (const c of candidates[k]) {
      const why = invalid(c.value);
      if (!why) return c;
      problems.push(`${c.layer}: ${k}: ${why}; layer dropped`);
    }
    return { value: DEFAULTS[k], layer: "default" };
  };
  for (const k of ["council_lanes", "council_max_rounds", "council_scores", "council_members"])
    out[k] = pick(k);
  const catalog = out.council_members.value;
  const unknown = (ids) => {
    const missing = ids.filter((id) => !Object.hasOwn(catalog, id));
    return missing.length
      ? `names ${missing.join(", ")}, not in the winning council_members (${out.council_members.layer})`
      : null;
  };
  out.council_panel = pick("council_panel", (v) => (v === null ? null : unknown(v)));
  out.council_rules = pick("council_rules", (v) => {
    for (const r of v) {
      const why = unknown(r.members);
      if (why) return `rule ${r.name} ${why}`;
    }
    return null;
  });
  return {
    ...Object.fromEntries(Object.entries(KEYS).map(([short, k]) => [short, out[k]])),
    needs_risk: out.council_rules.value.some((r) => r.when.risk !== undefined),
    read_at: repo.read_at,
    problems,
  };
}

export function globToRegExp(glob) {
  let re = "";
  for (let i = 0; i < glob.length; i++) {
    const c = glob[i];
    if (c === "*" && glob[i + 1] === "*") {
      i++;
      if (glob[i + 1] === "/") {
        i++;
        re += "(?:.*/)?";
      } else re += ".*";
    } else if (c === "*") re += "[^/]*";
    else if (c === "?") re += "[^/]";
    else re += c.replace(/[.+^${}()|[\]\\]/g, "\\$&");
  }
  return new RegExp(`^${re}$`, "u");
}

const versionAtLeast = (have, need) => {
  const a = have.split(".").map(Number);
  const b = need.split(".").map(Number);
  for (let i = 0; i < Math.max(a.length, b.length); i++) {
    if ((a[i] ?? 0) !== (b[i] ?? 0)) return (a[i] ?? 0) > (b[i] ?? 0);
  }
  return true;
};

export function selectPanel({
  config,
  changed,
  tier,
  tierReason,
  risk,
  riskReason,
  round,
  dirty,
  claudeVersion,
  adaptersDir = join(SKILL, "adapters"),
}) {
  const catalog = config.members.value;
  const rules = config.rules.value;
  const touches = (globs) => {
    const patterns = globs.map((g) => globToRegExp(g));
    return changed.some((p) => patterns.some((re) => re.test(p)));
  };
  const matches = (when) =>
    (when.paths === undefined || touches(when.paths)) &&
    (when.size === undefined || when.size.includes(tier)) &&
    (when.risk === undefined ||
      (risk !== "unrated" && RISK.indexOf(risk) >= RISK.indexOf(when.risk)));
  const rule = rules.find((r) => matches(r.when));
  const ids = rule ? rule.members : (config.panel.value ?? Object.keys(catalog));
  const flagships = readYaml(join(SKILL, "reference", "flagships.yaml"));
  const briefs = new Set(
    readdirSync(join(SKILL, "briefs"))
      .filter((f) => f.endsWith(".md"))
      .map((f) => f.slice(0, -3)),
  );
  const members = ids.map((id) => {
    const m = catalog[id];
    const row = {
      id,
      provider: m.provider,
      model: null,
      model_from: null,
      brief: m.brief ?? "none",
      effort: null,
      frontier: false,
      route: null,
      status: "planned",
    };
    const skip = (why) => ({ ...row, status: `skipped (${why})` });
    const adapterPath = join(adaptersDir, `${m.provider}.yaml`);
    if (!/^[a-z][a-z0-9-]*$/.test(m.provider) || !existsSync(adapterPath))
      return skip(`no adapter for provider ${m.provider}`);
    const a = readYaml(adapterPath);
    const sets = new Set(a.sets);
    row.route =
      a.kind === "agent" ? "agent" : m.brief === undefined ? "review" : "adversarial-review";
    let model = m.model;
    if (model === undefined) {
      row.model = a.model_default === "provider" ? "provider setting" : a.model_default;
      row.model_from = a.model_default === "provider" ? "provider" : "adapter default";
    } else {
      if (!sets.has("model")) return skip(`a model cannot be set on ${m.provider}`);
      const flag = /^([a-z][a-z0-9-]*)\/flagship$/.exec(model);
      if (flag) {
        if (flag[1] !== m.provider) return skip(`${model} names another provider`);
        const top = flagships?.[m.provider];
        if (top === undefined || top === "unresolved")
          return skip(`${model} cannot be resolved yet`);
        model = top;
      }
      if (Array.isArray(a.models) && !a.models.includes(model)) {
        return skip(
          `${m.provider} members take a model alias (${a.models.join(", ")}), not ${model}`,
        );
      }
      row.model = model;
      row.model_from = "member";
    }
    const resolvedModel = model ?? a.model_default;
    row.frontier = (a.frontier ?? []).includes(resolvedModel);
    if (m.brief !== undefined) {
      if (!sets.has("brief")) return skip(`a brief cannot be set on ${m.provider}`);
      if (!briefs.has(m.brief)) return skip(`no shipped brief named ${m.brief}`);
      if (Array.isArray(a.briefs) && !a.briefs.includes(m.brief))
        return skip(`${m.provider} cannot carry the ${m.brief} brief`);
    }
    const effortSettable =
      !a.effort_min_version ||
      Boolean(claudeVersion && versionAtLeast(claudeVersion, a.effort_min_version));
    if (m.effort === undefined) {
      const byModel = a.effort_default_by_model;
      const defaultEffort =
        byModel &&
        typeof byModel === "object" &&
        !Array.isArray(byModel) &&
        Object.hasOwn(byModel, resolvedModel) &&
        typeof byModel[resolvedModel] === "string"
          ? byModel[resolvedModel]
          : a.effort_default;
      row.effort =
        defaultEffort === "provider" || !effortSettable ? "provider setting" : defaultEffort;
    } else {
      if (!sets.has("effort")) return skip(`effort cannot be set on ${m.provider}`);
      if (!effortSettable) {
        return skip(
          `effort cannot be set on this Claude Code version (needs ${a.effort_min_version})`,
        );
      }
      row.effort = m.effort;
    }
    if (a.sees === "committed" && dirty)
      return skip("reviews committed changes only; the tree has uncommitted changes");
    if (round > 1 && !sets.has("limit-to-fix"))
      return skip("cannot be limited to the fix's changes");
    return row;
  });
  const planned = members.filter((m) => m.status === "planned").length;
  return {
    rule: rule ? rule.name : "fallback",
    tier: `${tier} (${tierReason})`,
    risk: risk === "unrated" ? `unrated (${riskReason})` : risk,
    members,
    planned,
    pilot: planned > 4,
  };
}

const SHELL_COMMAND_NOT_FOUND = 127;

const MEMBER_STATUS_RE = /^(ran|skipped|failed)(?: \((.*)\))?\s*$/u;

export function memberResult({ product, output, exit }) {
  const all = output.replace(/\r\n/g, "\n").split("\n");
  const notices = all
    .filter((l) => l.startsWith("notice: "))
    .map((l) => l.slice("notice: ".length));
  const lines = all.filter((l) => !/^(notice|job): /.test(l));
  const prefix = `${product}: `;
  const at = lines.findIndex(
    (l) => l.startsWith(prefix) && MEMBER_STATUS_RE.test(l.slice(prefix.length)),
  );
  if (at === -1) {
    const status =
      exit === SHELL_COMMAND_NOT_FOUND
        ? "skipped (external-agents not enabled)"
        : `failed (no status line; exit ${exit})`;
    return { status, note: null, notices, findings: "" };
  }
  const [, word, detail] = MEMBER_STATUS_RE.exec(lines[at].slice(prefix.length));
  if (word === "ran")
    return {
      status: "ran",
      note: detail ?? null,
      notices,
      findings: lines
        .slice(at + 1)
        .join("\n")
        .trim(),
    };
  return { status: `${word} (${detail || "no reason given"})`, note: null, notices, findings: "" };
}

function main(argv) {
  const [verb, ...rest] = argv;
  if (verb === "config") {
    const f = flags(rest, ["root", "ref", "user-file"]);
    if (f.root === undefined) usage("config needs --root");
    return resolveConfig({ root: f.root, ref: f.ref, userFile: f["user-file"] });
  }
  if (verb === "select") {
    const f = flags(rest, [
      "config",
      "changed",
      "tier",
      "tier-reason",
      "risk",
      "risk-reason",
      "round",
      "dirty",
      "claude-version",
    ]);
    for (const k of ["config", "changed", "tier", "risk", "round", "dirty"])
      if (f[k] === undefined) usage(`select needs --${k}`);
    if (!["small", "medium", "large"].includes(f.tier))
      usage("--tier takes small, medium or large");
    if (f.risk !== "unrated" && !RISK.includes(f.risk))
      usage(`--risk takes unrated or one of ${RISK.join(", ")}`);
    if (!/^[1-9][0-9]*$/.test(f.round)) usage("--round takes a whole number of at least 1");
    if (!["true", "false"].includes(f.dirty)) usage("--dirty takes true or false");
    return selectPanel({
      config: JSON.parse(readFileSync(f.config, "utf8")),
      changed: readFileSync(f.changed, "utf8").split("\n").filter(Boolean),
      tier: f.tier,
      tierReason: f["tier-reason"] ?? "",
      risk: f.risk,
      riskReason: f["risk-reason"] ?? "",
      round: Number(f.round),
      dirty: f.dirty === "true",
      claudeVersion: f["claude-version"],
    });
  }
  if (verb === "member") {
    const f = flags(rest, ["product", "output", "exit"]);
    for (const k of ["product", "output", "exit"])
      if (f[k] === undefined) usage(`member needs --${k}`);
    if (!/^[a-z][a-z0-9-]*$/.test(f.product)) usage("--product takes a provider name");
    if (!/^[0-9]+$/.test(f.exit)) usage("--exit takes the command's exit code");
    return memberResult({
      product: f.product,
      output: readFileSync(f.output, "utf8"),
      exit: Number(f.exit),
    });
  }
  usage("usage: council-plan.mjs config|select|member ...");
}

if (
  process.argv[1] &&
  realpathSync(process.argv[1]) === realpathSync(fileURLToPath(import.meta.url))
) {
  process.stdout.write(`${JSON.stringify(main(process.argv.slice(2)), null, 2)}\n`);
}
