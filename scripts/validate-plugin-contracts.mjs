#!/usr/bin/env node

import { execFileSync } from "node:child_process";
import { existsSync, readdirSync, readFileSync, realpathSync, statSync } from "node:fs";
import { isAbsolute, join, relative, sep } from "node:path";
import process from "node:process";

import {
  guardLegacyFlatBaseline,
  loadShardedBaseline,
  shardNameForPath,
  writeShardedBaseline,
} from "./lib/sharded-baseline.mjs";
import { main as checkSharedOptions, TITLE_LIMIT } from "./sync-shared-plugin-options.mjs";

const cliArgs = new Set(process.argv.slice(2));
const strictStale = cliArgs.has("--strict-stale");
const tightenDocsAnchorBaseline =
  cliArgs.has("--tighten-docs-anchor-baseline") || cliArgs.has("--tighten-baseline");

const root = process.cwd();
const failures = [];
const warnings = [];
const readCache = new Map();

const ORG_AGNOSTICISM_CLASSES = Object.freeze([
  "fleet-id",
  "fleet-key",
  "setup",
  "autonomy",
  "github",
]);

function loadOrgAgnosticismTokens() {
  const byClass = Object.fromEntries(ORG_AGNOSTICISM_CLASSES.map((cls) => [cls, []]));
  const path = join(root, "scripts", "org-agnosticism-tokens.txt");
  if (!existsSync(path)) {
    failures.push("scripts/org-agnosticism-tokens.txt: missing (org-agnosticism SSOT)");
    return byClass;
  }
  for (const raw of read(path).split(/\r?\n/)) {
    if (!raw || raw.startsWith("#")) continue;
    const match = raw.match(/^(\S+)\s+(\S+)\s*$/);
    if (!match) {
      failures.push(`scripts/org-agnosticism-tokens.txt: malformed line: ${raw}`);
      continue;
    }
    const [, cls, ere] = match;
    if (!ORG_AGNOSTICISM_CLASSES.includes(cls)) {
      failures.push(
        `scripts/org-agnosticism-tokens.txt: unknown class ${cls} (want ${ORG_AGNOSTICISM_CLASSES.join(", ")})`,
      );
      continue;
    }
    byClass[cls].push(ere);
  }
  for (const cls of ORG_AGNOSTICISM_CLASSES) {
    if (byClass[cls].length === 0) {
      failures.push(`scripts/org-agnosticism-tokens.txt: no tokens for class ${cls}`);
    }
  }
  return byClass;
}

function orgAgnosticismRegex(pats) {
  if (pats.length === 0) return null;
  return new RegExp(pats.join("|"), "i");
}

const orgAgnosticismPats = loadOrgAgnosticismTokens();
const orgTokens = {
  fleetId: orgAgnosticismRegex(orgAgnosticismPats["fleet-id"]),
  fleetKey: orgAgnosticismRegex(orgAgnosticismPats["fleet-key"]),
  setup: orgAgnosticismRegex(orgAgnosticismPats.setup),
  autonomy: orgAgnosticismRegex(orgAgnosticismPats.autonomy),
  github: orgAgnosticismRegex(orgAgnosticismPats.github),
};

function filesUnder(directory) {
  if (!existsSync(directory)) return [];
  const files = [];
  for (const entry of readdirSync(directory, { withFileTypes: true })) {
    if (entry.name === "node_modules" || entry.name === ".git") continue;
    const path = join(directory, entry.name);
    if (entry.isSymbolicLink() ? statSync(path).isDirectory() : entry.isDirectory()) files.push(...filesUnder(path));
    else files.push(path);
  }
  return files;
}

function gitFilesUnder(subdir) {
  if (process.env.VALIDATE_CONTRACTS_CLEAN_TREE !== "1") return null;
  try {
    const top = execFileSync("git", ["rev-parse", "--show-toplevel"], {
      cwd: root,
      encoding: "utf8",
      stdio: ["ignore", "pipe", "ignore"],
    }).trim();
    if (!top || realpathSync(top) !== realpathSync(root)) return null;
    const out = execFileSync("git", ["ls-files", "-z", "--", subdir], {
      cwd: root,
      maxBuffer: 64 * 1024 * 1024,
      stdio: ["ignore", "pipe", "ignore"],
    });
    return out
      .toString("utf8")
      .split("\0")
      .filter(Boolean)
      .map((rel) => join(root, ...rel.split("/")));
  } catch {
    return null;
  }
}

function read(path) {
  let content = readCache.get(path);
  if (content === undefined) {
    content = readFileSync(path, "utf8");
    readCache.set(path, content);
  }
  return content;
}

function fail(path, message) {
  failures.push(`${relative(root, path)}: ${message}`);
}

function warn(path, message) {
  warnings.push(`${relative(root, path)}: ${message}`);
}

function frontmatterOf(content) {
  return content.match(/^---\r?\n([\s\S]*?)\r?\n---/)?.[1];
}

function afterFrontmatter(content) {
  return content.slice(content.indexOf("---", 3) + 3);
}

const pluginRoot = join(root, "plugins");
const pluginFiles = gitFilesUnder("plugins") ?? filesUnder(pluginRoot);
const pluginFileSet = new Set(pluginFiles);
const pluginPrefix = pluginRoot + sep;

const filesByPlugin = new Map();
for (const path of pluginFiles) {
  const rel = path.startsWith(pluginPrefix) ? path.slice(pluginPrefix.length) : relative(pluginRoot, path);
  const slash = rel.indexOf(sep);
  if (slash === -1) continue;
  const plugin = rel.slice(0, slash);
  let bucket = filesByPlugin.get(plugin);
  if (!bucket) filesByPlugin.set(plugin, (bucket = []));
  bucket.push(path);
}

function filesIn(directory) {
  if (!directory.startsWith(pluginPrefix)) return [];
  const rel = directory.slice(pluginPrefix.length);
  const slash = rel.indexOf(sep);
  const plugin = slash === -1 ? rel : rel.slice(0, slash);
  const bucket = filesByPlugin.get(plugin);
  if (!bucket) return [];
  if (slash === -1) return bucket;
  const prefix = directory + sep;
  return bucket.filter((path) => path.startsWith(prefix));
}

const pathParts = new Map();
function pluginPathParts(path) {
  let parts = pathParts.get(path);
  if (!parts) {
    const rel = path.startsWith(pluginPrefix) ? path.slice(pluginPrefix.length) : relative(pluginRoot, path);
    pathParts.set(path, (parts = rel.split(sep)));
  }
  return parts;
}

const setupSkills = pluginFiles.filter((path) =>
  /[\\/]skills[\\/]setup[\\/]SKILL\.md$/.test(path),
);
const pluginManifests = pluginFiles.filter((path) =>
  path.endsWith(`${sep}.claude-plugin${sep}plugin.json`),
);

const configCascadeRegistry = [
  join(root, "docs", "contracts", "config-cascade", "README.md"),
  join(root, "docs", "conventions", "config-cascade", "README.md"),
].find((path) => existsSync(path)) ?? join(root, "docs", "contracts", "config-cascade", "README.md");

function readTrackedConfigOwners() {
  if (!existsSync(configCascadeRegistry)) {
    fail(
      configCascadeRegistry,
      "the consumer-config registry is required to validate the check-only carve-out",
    );
    return null;
  }
  const lines = read(configCascadeRegistry).split(/\r?\n/);
  const heading = lines.findIndex((line) => /^##\s+Implementers\s*$/.test(line));
  if (heading === -1) {
    fail(
      configCascadeRegistry,
      'the consumer-config registry must carry an "## Implementers" section naming every surface that owns tracked consumer config',
    );
    return null;
  }
  const owners = new Set();
  for (const line of lines.slice(heading + 1)) {
    if (/^#{1,6}\s/.test(line)) break;
    if (!line.startsWith("|")) continue;
    for (const [, name] of (line.split("|")[1] ?? "").matchAll(/`([^`]+)`/g)) {
      owners.add(name);
    }
  }
  if (owners.size === 0) {
    fail(
      configCascadeRegistry,
      "the consumer-config registry's Implementers table named no surfaces; the check-only carve-out cannot be validated against it",
    );
    return null;
  }
  return owners;
}

const trackedConfigOwners = readTrackedConfigOwners();
const OWNERS_OF_ONLY_AN_OPTIONAL_POLICY_FILE = new Map([["disk-hygiene", "`disk-hygiene.yaml` is optional"]]);

function claimsUserConfigSurface(body) {
  const withoutNegation = body.replace(
    /\b(?:no|not|without|never)\s+`?userConfig`?/gi,
    "",
  );
  return /\buserConfig\b/.test(withoutNegation);
}

function declaresUserConfig(plugin) {
  const manifest = join(pluginRoot, plugin, ".claude-plugin", "plugin.json");
  if (!existsSync(manifest)) return false;
  const userConfig = JSON.parse(read(manifest)).userConfig;
  return (
    typeof userConfig === "object" &&
    userConfig !== null &&
    Object.keys(userConfig).length > 0
  );
}

function disablesModelInvocation(frontmatter) {
  const raw = frontmatter.match(/^disable-model-invocation:(.*)$/m)?.[1];
  if (raw === undefined) return false;
  const value = raw.replace(/\s+#.*$/, "").trim().toLowerCase();
  return ["true", "yes", "on", "1"].includes(value);
}

for (const path of setupSkills) {
  const content = read(path);
  const frontmatter = frontmatterOf(content) ?? "";
  if (!disablesModelInvocation(frontmatter)) {
    fail(path, "setup skills must set disable-model-invocation: true");
  }
  if (!/^argument-hint:\s*"[[<]check[|\]>]/m.test(frontmatter)) {
    fail(path, 'setup skills must declare check as the leading action in argument-hint ("[check|apply] ...", "<check|apply> ...", or "[check] ...") (docs/contracts/argument-hint/README.md)');
  }
  const body = afterFrontmatter(content);
  if (!/`check`/.test(body)) {
    fail(path, "setup skills must document the read-only check action");
  }
  if (!/`apply`/.test(body) && !/check-only/i.test(body)) {
    fail(path, "setup skills must document apply, or declare the check-only carve-out and the surface qualifying it");
  }

  const offersApply = /^argument-hint:\s*"[^"]*\bapply\b/m.test(frontmatter);
  if (offersApply && !/`apply`/.test(body)) {
    fail(path, "a setup skill advertising apply in argument-hint must document the apply action");
  }
  if (!offersApply) {
    const plugin = pluginPathParts(path)[0];
    if (!/check-only/i.test(body)) {
      fail(path, "a setup skill offering no apply must declare the check-only carve-out it relies on");
    }
    const optionalPolicy = OWNERS_OF_ONLY_AN_OPTIONAL_POLICY_FILE.get(plugin);
    if (trackedConfigOwners?.has(plugin) && !(optionalPolicy && body.includes(optionalPolicy))) {
      fail(path, "the check-only carve-out is unavailable here: this plugin owns the tracked consumer config registered in docs/contracts/config-cascade/README.md, and \"A plugin with even one writable owned artifact takes the narrow-write shape instead\"");
    }
    if (claimsUserConfigSurface(body) && !declaresUserConfig(plugin)) {
      fail(path, "a check-only skill that names the userConfig surface requires the plugin manifest to declare userConfig, and this one declares none");
    }
  }
}

const setupContractFiles = pluginFiles.filter(
  (path) =>
    /[\\/]skills[\\/]setup[\\/]/.test(path) &&
    /\.(?:md|json)$/.test(path),
);
for (const path of setupContractFiles) {
  const content = read(path);
  if (/pluginConfigs\s*\[\s*["'][^"']+@/i.test(content)) {
    fail(path, "must not write marketplace-qualified pluginConfigs keys");
  }
  if (orgTokens.setup?.test(content)) {
    fail(path, "must not bind setup behavior to a marketplace name");
  }
}

for (const path of pluginFiles.filter((path) => /[\\/]skills[\\/].*\.md$/.test(path))) {
  const content = read(path);
  if (orgTokens.fleetId?.test(content)) {
    fail(path, "reusable skill content must not require publisher-specific runtime identifiers");
  }
  if (orgTokens.fleetKey?.test(content)) {
    fail(path, "reusable skill content must not introduce publisher-prefixed configuration");
  }
}

for (const path of pluginFiles.filter(
  (path) => /[\\/]hooks[\\/].*\.sh$/.test(path) && !path.endsWith(".test.sh"),
)) {
  const content = read(path);
  if (/^\s*npx(?:\s|$)|^\s*[A-Z_][A-Z0-9_]*=\(\s*npx\b/m.test(content)) {
    fail(path, "hooks must not invoke npx or download tools at runtime");
  }
}

for (const path of pluginFiles.filter((path) => path.endsWith(".schema.json"))) {
  if (/melodic\.local/i.test(read(path))) {
    fail(path, "schema identifiers must use a neutral absolute URI");
  }
}

for (const plugin of ["discovery", "planning", "implementation"]) {
  const manifest = join(pluginRoot, plugin, ".claude-plugin", "plugin.json");
  if (pluginFileSet.has(manifest) && /"notes_dir"\s*:/.test(read(manifest))) {
    fail(manifest, "shared project artifact locations cannot use personal userConfig");
  }
  for (const path of filesIn(join(pluginRoot, plugin, "skills"))) {
    if (path.endsWith(".md") && /\$\{user_config\.notes_dir\}/.test(read(path))) {
      fail(path, "lifecycle skills must use the shared repository artifact protocol");
    }
  }
}

const canonicalLifecycleProtocol = join(root, "docs", "plugin-artifact-protocol.md");
const canonicalLifecycleContent = existsSync(canonicalLifecycleProtocol)
  ? read(canonicalLifecycleProtocol)
  : null;
if (canonicalLifecycleContent === null) {
  failures.push("docs/plugin-artifact-protocol.md: shared lifecycle protocol is required");
}

const lifecycleProtocolCopies = [
  "discovery",
  "planning",
  "implementation",
  "verification",
  "overengineering",
  "instruction-placement",
].map((plugin) =>
  join(pluginRoot, plugin, "reference", "artifact-protocol.md"),
);
for (const path of lifecycleProtocolCopies) {
  if (!existsSync(path)) {
    fail(path, "every lifecycle plugin must ship the canonical artifact protocol");
    continue;
  }
  if (canonicalLifecycleContent !== null && read(path) !== canonicalLifecycleContent) {
    fail(path, "must remain byte-identical to docs/plugin-artifact-protocol.md");
  }
}

const aiBriefingRoot = join(pluginRoot, "ai-briefing");
const legacyScriptsPath = join(aiBriefingRoot, "skills", "generate", "scripts");
const legacyScriptsExtras = filesIn(legacyScriptsPath).filter(
  (path) => relative(legacyScriptsPath, path) !== "run-tests.sh",
);
if (legacyScriptsExtras.length > 0) {
  fail(
    legacyScriptsPath,
    "legacy automated-X collectors must not be shipped (only the run-tests.sh entry facade may live here)",
  );
}
const legacySeedPath = join(aiBriefingRoot, "skills", "generate", "seed");
if (filesIn(legacySeedPath).length > 0) {
  fail(legacySeedPath, "legacy automated-X collectors must not be shipped");
}

const automatedXTokens =
  /--refresh-following|--grok-preload|following-list\.json|chrome-extract|per-profile-runner|grok-capture|mcp__claude-in-chrome/i;
for (const path of filesIn(aiBriefingRoot).filter((path) => /\.(?:js|json|md|sh)$/.test(path))) {
  if (automatedXTokens.test(read(path))) {
    fail(path, "must not expose or retain legacy automated-X collection paths");
  }
}

const aiBriefingSkill = join(aiBriefingRoot, "skills", "generate", "SKILL.md");
if (existsSync(aiBriefingSkill)) {
  const content = read(aiBriefingSkill);
  if (!content.includes("${user_config.active_profile}")) {
    fail(aiBriefingSkill, "must render active_profile in skill content");
  }
  if (!/AI_BRIEFING_PROFILE=["']?\$PROFILE/.test(content)) {
    fail(aiBriefingSkill, "must explicitly pass the resolved profile to build subprocesses");
  }
}

// Each skill's prose acts on the option's value, which the model sees only where the body renders
// it (https://code.claude.com/docs/en/plugins/manifest-reference#reference-a-saved-value).
const optionsNamedInProse = [
  ["evals", "methodology", "split_policy"],
  ["work-items", "attend-queue", "lane_app_slug"],
  ["work-items", "triage", "lane_app_slug"],
  ["work-items", "work-loop", "lane_app_slug"],
];
for (const [plugin, skill, key] of optionsNamedInProse) {
  const body = join(pluginRoot, plugin, "skills", skill, "SKILL.md");
  if (!existsSync(body)) continue;
  const content = read(body);
  if (!content.includes(`\${user_config.${key}}`)) {
    fail(body, `must render ${key} in skill content`);
  } else if (!content.replace(/\s+/g, " ").includes("still showing `${`")) {
    fail(body, `must say that an empty ${key}, or one still showing \`\${\`, is unset`);
  }
}

const aiBriefingSetup = join(aiBriefingRoot, "skills", "setup", "SKILL.md");
if (existsSync(aiBriefingSetup)) {
  const content = read(aiBriefingSetup);
  for (const marker of [
    "mktemp -d",
    "npm ci",
    "playwright install --with-deps --only-shell chromium",
    "chromium.launch()",
  ]) {
    if (!content.includes(marker)) {
      fail(aiBriefingSetup, `transactional build setup must include ${marker}`);
    }
  }
}

const aiBriefingBuildRoot = join(
  aiBriefingRoot,
  "skills",
  "generate",
  "output",
  "build",
);
for (const path of filesIn(aiBriefingBuildRoot).filter((path) => path.endsWith(".js"))) {
  if (/fonts\.googleapis|fonts\.gstatic|cdn\.jsdelivr\.net|simple-icons@latest|networkidle/i.test(read(path))) {
    fail(path, "deterministic local rendering must not depend on remote assets or networkidle");
  }
}

const aiBriefingPaths = join(aiBriefingBuildRoot, "lib", "paths.js");
if (existsSync(aiBriefingPaths)) {
  const content = read(aiBriefingPaths);
  if (!/validateProfileName/.test(content) || !/lowercase-kebab/.test(content) || !/com\[1-9\]/i.test(content)) {
    fail(aiBriefingPaths, "must enforce portable profile slugs before joining state or project paths");
  }
}

const aiBriefingBrandOverlay = join(aiBriefingBuildRoot, "lib", "brand-overlay.js");
if (existsSync(aiBriefingBrandOverlay)) {
  const content = read(aiBriefingBrandOverlay);
  if (!content.includes('"brand.json"') || !content.includes("realpathSync") || !content.includes(".strict()")) {
    fail(aiBriefingBrandOverlay, "must load schema-validated brand.json and confine logo real paths");
  }
  if (
    /data:text\/javascript|import\s*\(\s*(?:dataUrl|overlayPath|legacyOverlayPath)\s*\)/.test(
      content,
    )
  ) {
    fail(aiBriefingBrandOverlay, "must not execute consumer-controlled brand configuration");
  }
}

const autonomyRoot = join(pluginRoot, "autonomy");
if (existsSync(autonomyRoot)) {
  const fleetTokens = orgTokens.autonomy;
  const vendorTokens = /github|gitlab|bitbucket|slack|anthropic|claude|openai|copilot|cursor|devin/i;
  const autonomyReference = join(autonomyRoot, "reference") + sep;
  const autonomyFragments = filesUnder(join(root, ".changes", "autonomy"));
  for (const path of [...filesIn(autonomyRoot), ...autonomyFragments]) {
    let content = read(path);
    if (path.endsWith(`${sep}.claude-plugin${sep}plugin.json`)) {
      const manifest = JSON.parse(content);
      delete manifest.author;
      content = JSON.stringify(manifest);
    }
    if (fleetTokens?.test(content)) {
      fail(path, "autonomy plugin must not name the org or fleet repos (binding-seam owns instances)");
    }
    if (path.startsWith(autonomyReference) && vendorTokens.test(content)) {
      fail(path, "autonomy reference/ contracts must use surface classes, never vendor names");
    }
  }
}

const defaultComponentPaths = {
  agents: ["agents", "agents/"],
  commands: ["commands", "commands/"],
  hooks: ["hooks/hooks.json"],
  lspServers: [".lsp.json"],
  mcpServers: [".mcp.json"],
  skills: ["skills", "skills/"],
};
for (const path of pluginManifests) {
  const manifest = JSON.parse(read(path));
  for (const [field, defaults] of Object.entries(defaultComponentPaths)) {
    const declared = [manifest[field] ?? []].flat();
    for (const value of declared) {
      if (typeof value !== "string") continue;
      const normalized = value.replace(/\\/g, "/").replace(/^\.\//, "");
      if (defaults.includes(normalized)) {
        fail(path, `${field} must not name its auto-discovered default path (${value})`);
      }
    }
  }
}

const marketplacePath = join(root, ".claude-plugin", "marketplace.json");
const catalogEntries = existsSync(marketplacePath)
  ? [JSON.parse(read(marketplacePath)).plugins ?? []].flat()
  : null;
if (catalogEntries !== null) {
  for (const entry of catalogEntries) {
    if (!entry || typeof entry !== "object") continue;
    const source = entry.source;
    if (typeof source !== "object" || source === null || source.source !== "archive") continue;
    if (!/^[0-9a-fA-F]{64}$/.test(String(source.sha256 ?? ""))) {
      fail(
        marketplacePath,
        `archive entry "${entry.name ?? "(unnamed)"}" must pin its download with a 64-hex sha256`,
      );
    }
  }
}

{
  const githubPlugin = join(pluginRoot, "github");
  const githubTest = join(githubPlugin, "github.test.sh");
  if (existsSync(githubPlugin) && statSync(githubPlugin).isDirectory()) {
    if (!existsSync(githubTest)) {
      fail(
        githubPlugin,
        "github.test.sh is missing; keep the agnostic-conformance grep aligned with scripts/org-agnosticism-tokens.txt class github",
      );
    } else if (orgTokens.github) {
      const source = read(githubTest);
      const found = source.match(/grep -riEn "([^"]+)" "\$PLUGIN_DIR" --include='\*\.md'/);
      const expected = orgTokens.github.source;
      if (!found) {
        fail(githubTest, "agnostic-conformance grep not found; keep it aligned with scripts/org-agnosticism-tokens.txt class github");
      } else if (found[1] !== expected) {
        fail(
          githubTest,
          `agnostic-conformance regex drifted from scripts/org-agnosticism-tokens.txt class github (file has ${found[1]}; tokens file has ${expected})`,
        );
      }
    }
  }
}

const RETIREMENTS_FILE = "retirements.yaml";
const RETIREMENTS_HELPER = "check-retirements.sh";
const canonicalRetirementsHelper = join(
  pluginRoot,
  "harness-config",
  "lib",
  RETIREMENTS_HELPER,
);
const RETIREMENT_KEYS = Object.freeze([
  "id",
  "retired",
  "plugin_version",
  "scope",
  "kind",
  "path",
  "match",
  "heading",
  "content_match",
  "action",
  "successor",
  "note",
  "status",
]);
const RETIREMENT_REQUIRED_KEYS = Object.freeze([
  "id",
  "retired",
  "plugin_version",
  "kind",
  "path",
  "action",
  "note",
]);
const RETIREMENT_ENUMS = Object.freeze({
  scope: ["repo", "plugin-data", "machine-ledger"],
  kind: ["file", "dir", "line", "block"],
  action: ["delete", "remove-line", "migrate"],
  status: ["active", "report-only"],
});
const RETIREMENT_PLUGIN_DATA_ALLOWLIST = Object.freeze([
  "verdicts",
  "attempts",
  "runs",
  "marks",
  "hook-failure-audit",
  "hook-telemetry-sink.sh",
]);
const RETIREMENT_MACHINE_LEDGER_ALLOWLIST = Object.freeze([
  "~/.work/running-retros",
  "~/claude-fleet/.work/running-retros",
  "D:\\.work",
]);
const RETIREMENT_MUTABLE_KEYS = Object.freeze(["status", "note", "successor"]);
const SEMVER =
  /^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)(?:-((?:0|[1-9]\d*|\d*[a-zA-Z-][0-9a-zA-Z-]*)(?:\.(?:0|[1-9]\d*|\d*[a-zA-Z-][0-9a-zA-Z-]*))*))?(?:\+([0-9a-zA-Z-]+(?:\.[0-9a-zA-Z-]+)*))?$/;

function unquoteRetirementValue(value, key, lineNo) {
  for (const [quote, name] of [['"', "double"], ["'", "single"]]) {
    if (!value.startsWith(quote)) continue;
    if (value.length < 2 || !value.endsWith(quote)) {
      return { error: `line ${lineNo}: unterminated or malformed ${name}-quoted value for "${key}"` };
    }
    return { value: value.slice(1, -1) };
  }
  return { value };
}

function parseRetirementKeyValue(raw, lineNo) {
  if (/^\s/.test(raw)) return { error: `line ${lineNo}: indented lines are not allowed (flat key: value records only)` };
  if (/^-\s/.test(raw) || raw === "-") return { error: `line ${lineNo}: lists are not allowed (flat key: value records only)` };
  const match = raw.match(/^([A-Za-z_][A-Za-z0-9_]*):(?:\s+(.*))?$/);
  if (!match) return { error: `line ${lineNo}: not a "key: value" line` };
  const key = match[1];
  const trimmed = (match[2] ?? "").trim();
  if (trimmed === "") return { error: `line ${lineNo}: empty value for "${key}"` };
  const parsed = unquoteRetirementValue(trimmed, key, lineNo);
  return parsed.error ? parsed : { key, value: parsed.value };
}

function parseRetirementsManifest(text) {
  const records = [];
  const errors = [];
  let current = null;
  const flush = () => {
    if (current && Object.keys(current.fields).length > 0) records.push(current);
    current = null;
  };
  text.split(/\r?\n/).forEach((raw, index) => {
    const lineNo = index + 1;
    if (raw === "---") {
      flush();
      return;
    }
    if (/^\s*$/.test(raw) || /^\s*#/.test(raw)) return;
    current ??= { line: lineNo, fields: {} };
    const parsed = parseRetirementKeyValue(raw, lineNo);
    if (parsed.error) {
      errors.push(parsed.error);
      return;
    }
    if (Object.hasOwn(current.fields, parsed.key)) {
      errors.push(`line ${lineNo}: duplicate key "${parsed.key}" in the record starting at line ${current.line}`);
      return;
    }
    current.fields[parsed.key] = parsed.value;
  });
  flush();
  return { records, errors };
}

function scanEreBracket(pattern, open) {
  let j = open + 1;
  if (pattern[j] === "^") j += 1;
  if (pattern[j] === "]") j += 1;
  while (j < pattern.length && pattern[j] !== "]") {
    if (pattern[j] === "[" && /[:.=]/.test(pattern[j + 1] ?? "")) {
      const close = pattern.indexOf(`${pattern[j + 1]}]`, j + 2);
      if (close === -1) return -1;
      j = close + 2;
      continue;
    }
    j += 1;
  }
  return j >= pattern.length ? -1 : j;
}

function ereProblem(pattern) {
  if (pattern.length === 0) return "empty pattern";
  let depth = 0;
  for (let i = 0; i < pattern.length; i += 1) {
    const ch = pattern[i];
    if (ch === "\\") {
      i += 1;
      continue;
    }
    if (ch === "[") {
      const close = scanEreBracket(pattern, i);
      if (close === -1) return "unterminated bracket expression";
      i = close;
      continue;
    }
    if (ch === "(") depth += 1;
    else if (ch === ")" && --depth < 0) return "unbalanced parentheses";
  }
  return depth === 0 ? null : "unbalanced parentheses";
}

function isRealDate(value) {
  const match = value.match(/^(\d{4})-(\d{2})-(\d{2})$/);
  if (!match) return false;
  const [, y, m, d] = match.map(Number);
  const date = new Date(Date.UTC(y, m - 1, d));
  return date.getUTCFullYear() === y && date.getUTCMonth() === m - 1 && date.getUTCDate() === d;
}

function badRepoRelativePath(value) {
  return (
    value.length === 0 ||
    value.startsWith("/") ||
    /^[A-Za-z]:/.test(value) ||
    value.startsWith("~") ||
    value.includes("\\") ||
    value.includes("\t") ||
    value.split("/").includes("..") ||
    value === "." ||
    value === "./" ||
    value === "./." ||
    value.endsWith("/.") ||
    value.endsWith("/./") ||
    value.includes("//")
  );
}

function escapeRegExp(value) {
  return value.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
}

function textCoversRetirementId(text, id) {
  return new RegExp(`(?:^|[^A-Za-z0-9-])${escapeRegExp(id)}(?:[^A-Za-z0-9-]|$)`).test(text);
}

const PROBE_KEYS = {
  "<root>": ["expected_outcome"],
  execution: ["prompt"],
  graders: ["pattern", "input_match", "criteria", "match", "path"],
};
function processCaseYamlKeyLine(line, indent, parents, kept) {
  const key = /^(\s*(?:-\s+)?)([A-Za-z_][\w-]*)\s*:(?:\s+(.*))?$/.exec(line);
  if (!key) return { column: indent, probe: false };
  const column = key[1].length;
  while (parents.length && parents.at(-1).column >= column) parents.pop();
  const parent = parents.length ? parents.at(-1).key : "<root>";
  const value = (key[3] ?? "").replace(/\s#.*$/, "").trim();
  if (value === "") {
    parents.push({ column, key: key[2] });
    return null;
  }
  const probe = parents.length <= 1 && (PROBE_KEYS[parent] ?? []).includes(key[2]);
  const block = /^[|>]/.test(value);
  if (probe && !block && !/^[[{&*!]/.test(value)) kept.push(value);
  return { column, probe: probe && block };
}

function caseYamlProbeText(text) {
  const kept = [];
  const parents = [];
  let scalar = null;
  for (const line of text.replace(/^\uFEFF/, "").split(/\r?\n/)) {
    if (line.trim() === "" || /^\s*#/.test(line)) {
      if (scalar?.probe) kept.push(line);
      continue;
    }
    const indent = line.search(/\S/);
    if (scalar && indent > scalar.column) {
      if (scalar.probe) kept.push(line);
      continue;
    }
    scalar = processCaseYamlKeyLine(line, indent, parents, kept);
  }
  return kept.join("\n");
}

function markdownBody(text) {
  return text.replace(/^\ufeff/, "").replace(/^---\r?\n[\s\S]*?\r?\n---(?:\r?\n|$)/, "");
}

function suiteCaseHaystacks(suiteRoot) {
  const cases = new Map();
  for (const path of filesIn(suiteRoot)) {
    const parts = relative(suiteRoot, path).split(sep);
    if (parts[0] === "results" || parts[0] === "mocks") continue;
    let text;
    if (parts.length === 2 && parts[1] === "case.yaml") text = caseYamlProbeText(read(path));
    else if (parts.length === 2 && parts[1] === "prompt.md") text = markdownBody(read(path));
    else if (parts.length === 3 && parts[1] === "graders" && parts[2].endsWith(".md")) {
      text = markdownBody(read(path));
    } else continue;
    cases.set(parts[0], [...(cases.get(parts[0]) ?? []), text]);
  }
  return [...cases.values()].map((texts) => texts.join("\n"));
}

function validateRetirementKeysAndEnums(fields, recordFail) {
  for (const key of Object.keys(fields)) {
    if (!RETIREMENT_KEYS.includes(key)) recordFail(`unknown key "${key}"`);
  }
  for (const key of RETIREMENT_REQUIRED_KEYS) {
    if (!Object.hasOwn(fields, key)) recordFail(`missing required key "${key}"`);
  }
  for (const [key, allowed] of Object.entries(RETIREMENT_ENUMS)) {
    if (Object.hasOwn(fields, key) && !allowed.includes(fields[key])) {
      recordFail(`"${key}" must be one of ${allowed.join(", ")} (got "${fields[key]}")`);
    }
  }
}

function validateRetirementIdentity({ fields, plugin, idPattern, seen, ids, recordFail }) {
  if (fields.id !== undefined) {
    if (!idPattern.test(fields.id)) recordFail(`"id" must match ^${plugin}-r\\d{3,}$`);
    else if (seen.has(fields.id)) recordFail(`duplicate id "${fields.id}"`);
    else {
      seen.add(fields.id);
      ids.push(fields.id);
    }
  }
  if (fields.retired !== undefined && !isRealDate(fields.retired)) {
    recordFail(`"retired" must be a real YYYY-MM-DD date (got "${fields.retired}")`);
  }
  if (fields.plugin_version !== undefined && !SEMVER.test(fields.plugin_version)) {
    recordFail(`"plugin_version" must be semver (got "${fields.plugin_version}")`);
  }
}

function validatePluginDataScopePath(fields, recordFail) {
  if (fields.kind !== undefined && fields.kind !== "file" && fields.kind !== "dir") {
    recordFail(`"kind" must be file or dir for scope plugin-data (got "${fields.kind}")`);
  }
  if (badRepoRelativePath(fields.path) || !RETIREMENT_PLUGIN_DATA_ALLOWLIST.includes(fields.path)) {
    recordFail(
      `"path" for scope plugin-data must be in the declared allowlist (${RETIREMENT_PLUGIN_DATA_ALLOWLIST.join(", ")}) (got "${fields.path}")`,
    );
  }
}

function validateMachineLedgerScopePath(fields, recordFail) {
  if (fields.kind !== undefined && fields.kind !== "dir") {
    recordFail(`"kind" must be dir for scope machine-ledger (got "${fields.kind}")`);
  }
  if (!RETIREMENT_MACHINE_LEDGER_ALLOWLIST.includes(fields.path)) {
    recordFail(
      `"path" for scope machine-ledger must be in the declared allowlist (${RETIREMENT_MACHINE_LEDGER_ALLOWLIST.join(", ")}) (got "${fields.path}")`,
    );
  }
}

function validateRetirementScopePath(fields, recordFail) {
  if (fields.path === undefined) return;
  const scope = fields.scope ?? "repo";
  if (scope === "repo" && badRepoRelativePath(fields.path)) {
    recordFail(
      `"path" must be repo-relative: no absolute paths, ".." segments, leading "~", backslashes, tabs, ".", "//", or a trailing "/." (got "${fields.path}")`,
    );
  } else if (scope === "plugin-data") {
    validatePluginDataScopePath(fields, recordFail);
  } else if (scope === "machine-ledger") {
    validateMachineLedgerScopePath(fields, recordFail);
  }
}

function validateRetirementHeadingAndEre(fields, recordFail) {
  if (fields.heading !== undefined) {
    if (fields.kind !== undefined && fields.kind !== "line") recordFail(`"heading" is only allowed when kind is line`);
    if (!/^#{1,6}[ \t]+\S/.test(fields.heading)) {
      recordFail(`"heading" must be an ATX heading (1-6 hashes, whitespace, title) (got "${fields.heading}")`);
    }
  }
  for (const key of ["match", "content_match"]) {
    if (fields[key] === undefined) continue;
    const problem = ereProblem(fields[key]);
    if (problem) recordFail(`"${key}" is not a usable ERE: ${problem}`);
  }
}

function validateRetirementMatchFields(fields, recordFail) {
  const kind = fields.kind;
  const takesMatch = kind === "line" || kind === "block";
  if (takesMatch && fields.match === undefined) recordFail(`"match" is required when kind is ${kind}`);
  if (kind !== undefined && !takesMatch && fields.match !== undefined) recordFail(`"match" is only allowed when kind is line or block`);
  if (kind !== undefined && kind !== "file" && fields.content_match !== undefined) recordFail(`"content_match" is only allowed when kind is file`);
  validateRetirementHeadingAndEre(fields, recordFail);
}

function validateRetirementAction(fields, recordFail) {
  const { kind, action } = fields;
  const takesMatch = kind === "line" || kind === "block";
  if (action === "remove-line" && kind !== undefined && kind !== "line") recordFail(`action remove-line requires kind line`);
  if (action === "delete" && takesMatch) recordFail(`action delete requires kind file or dir`);
  if (kind === "block" && action !== undefined && action !== "migrate") recordFail(`kind block takes only action migrate`);
  if (action === "migrate" && fields.successor === undefined) recordFail(`action migrate requires "successor"`);
}

function validateRetirementRecords(manifestPath, plugin, records) {
  const ids = [];
  const seen = new Set();
  const idPattern = new RegExp(`^${escapeRegExp(plugin)}-r\\d{3,}$`);
  records.forEach((record, index) => {
    const { fields } = record;
    const label = `record ${fields.id ? `"${fields.id}"` : `#${index + 1} (line ${record.line})`}`;
    const recordFail = (message) => fail(manifestPath, `${label}: ${message}`);
    validateRetirementKeysAndEnums(fields, recordFail);
    validateRetirementIdentity({ fields, plugin, idPattern, seen, ids, recordFail });
    validateRetirementScopePath(fields, recordFail);
    validateRetirementMatchFields(fields, recordFail);
    validateRetirementAction(fields, recordFail);
  });
  return ids;
}

function gitText(args) {
  return execFileSync("git", args, {
    cwd: root,
    encoding: "utf8",
    maxBuffer: 64 * 1024 * 1024,
    stdio: ["ignore", "pipe", "ignore"],
  });
}

const requestedBaseRef = process.env.VALIDATE_CONTRACTS_BASE_REF?.trim() || null;
let retirementsBaseRef = requestedBaseRef;
let retirementsAtBase = null;
let contractsBaseSha = null;
if (requestedBaseRef === null) {
  console.log(
    `validate-plugin-contracts: VALIDATE_CONTRACTS_BASE_REF unset; retirements append-only check skipped`,
  );
} else {
  let baseSha = null;
  try {
    baseSha = gitText(["rev-parse", "--verify", "--quiet", `${requestedBaseRef}^{commit}`]).trim();
  } catch {
    failures.push(
      `VALIDATE_CONTRACTS_BASE_REF=${requestedBaseRef} does not resolve to a commit; the retirements append-only check cannot run`,
    );
  }
  if (baseSha !== null) {
    let compareSha = baseSha;
    try {
      const mergeBase = gitText(["merge-base", baseSha, "HEAD"]).trim();
      if (mergeBase !== baseSha) {
        compareSha = mergeBase;
        retirementsBaseRef = `the merge-base of ${requestedBaseRef} and HEAD (${mergeBase.slice(0, 12)})`;
      }
    } catch {
      console.log(
        `validate-plugin-contracts: no merge-base of ${requestedBaseRef} and HEAD (shallow or unrelated history); the retirements append-only check compares against ${requestedBaseRef} itself`,
      );
    }
    contractsBaseSha = compareSha;
    retirementsAtBase = new Map();
    let changedRetirements = "";
    try {
      changedRetirements = gitText([
        "diff",
        "--name-only",
        "--no-renames",
        "--diff-filter=DM",
        compareSha,
        "--",
        "plugins/*/retirements.yaml",
      ]);
    } catch {
      changedRetirements = "";
    }
    for (const line of changedRetirements.split(/\r?\n/)) {
      if (!/^plugins\/[^/]+\/retirements\.yaml$/.test(line)) continue;
      const { records, errors } = parseRetirementsManifest(
        gitText(["show", `${compareSha}:${line}`]),
      );
      if (errors.length > 0) {
        failures.push(
          `${line}: the version at ${retirementsBaseRef} does not parse (${errors[0]}); the append-only check cannot compare against it`,
        );
        continue;
      }
      retirementsAtBase.set(line, records);
    }
  }
}

const retirementManifests = pluginFiles.filter((path) => {
  const parts = pluginPathParts(path);
  return parts.length === 2 && parts[1] === RETIREMENTS_FILE;
});
const canonicalHelperContent = existsSync(canonicalRetirementsHelper)
  ? read(canonicalRetirementsHelper)
  : null;
if (retirementManifests.length > 0 && canonicalHelperContent === null) {
  fail(
    canonicalRetirementsHelper,
    "missing; it is the canonical helper every plugin shipping retirements.yaml syncs byte-identically",
  );
}

const pluginsWithRetirements = new Set();
for (const manifestPath of retirementManifests) {
  const plugin = pluginPathParts(manifestPath)[0];
  pluginsWithRetirements.add(plugin);
  const { records, errors } = parseRetirementsManifest(read(manifestPath));
  for (const error of errors) fail(manifestPath, error);
  const ids = validateRetirementRecords(manifestPath, plugin, records);

  if (retirementsAtBase !== null) {
    const manifestKey = relative(root, manifestPath).split(sep).join("/");
    const baseRecords = retirementsAtBase.get(manifestKey) ?? [];
    const current = new Map(records.filter((r) => r.fields.id).map((r) => [r.fields.id, r.fields]));
    for (const base of baseRecords) {
      const id = base.fields.id;
      if (!id) continue;
      const head = current.get(id);
      if (!head) {
        fail(
          manifestPath,
          `record "${id}" was present at ${retirementsBaseRef}: records are append-only; demote with \`status: report-only\` instead`,
        );
        continue;
      }
      for (const key of new Set([...Object.keys(base.fields), ...Object.keys(head)])) {
        if (RETIREMENT_MUTABLE_KEYS.includes(key)) continue;
        if (base.fields[key] !== head[key]) {
          fail(
            manifestPath,
            `record "${id}": "${key}" changed since ${retirementsBaseRef}; records are append-only (only ${RETIREMENT_MUTABLE_KEYS.join(", ")} may change on an existing id)`,
          );
        }
      }
    }
  }

  const helperCopy = join(pluginRoot, plugin, "lib", RETIREMENTS_HELPER);
  if (!pluginFileSet.has(helperCopy)) {
    fail(helperCopy, "missing; a plugin shipping retirements.yaml must carry the synced helper");
  } else if (canonicalHelperContent !== null && read(helperCopy) !== canonicalHelperContent) {
    fail(helperCopy, "must remain byte-identical to plugins/harness-config/lib/check-retirements.sh");
  }
  const setupSkill = join(pluginRoot, plugin, "skills", "setup", "SKILL.md");
  if (!pluginFileSet.has(setupSkill) || !read(setupSkill).includes(RETIREMENTS_HELPER)) {
    fail(setupSkill, "must reference check-retirements.sh when the plugin ships retirements.yaml");
  }

  const evalsPath = join(pluginRoot, plugin, "skills", "setup", "evals", "evals.json");
  const suiteRoot = join(pluginRoot, plugin, "evals");
  const haystacks = [];
  if (pluginFileSet.has(evalsPath)) {
    try {
      for (const c of [JSON.parse(read(evalsPath)).evals ?? []].flat()) {
        haystacks.push(
          [c?.name, c?.prompt, c?.expected_output, ...[c?.expectations ?? []].flat()]
            .filter((v) => typeof v === "string")
            .join("\n"),
        );
      }
    } catch {
      fail(evalsPath, "is not valid JSON; retirement eval coverage cannot be checked");
    }
  }
  haystacks.push(...suiteCaseHaystacks(suiteRoot));
  for (const id of ids) {
    if (!haystacks.some((text) => textCoversRetirementId(text, id))) {
      fail(
        join(pluginRoot, plugin),
        `no eval covers retirement record "${id}" (looked in ${relative(root, evalsPath)} and ${relative(root, suiteRoot)}/<case>/)`,
      );
    }
  }
}

if (retirementsAtBase !== null) {
  for (const manifestKey of retirementsAtBase.keys()) {
    if (!existsSync(join(root, ...manifestKey.split("/")))) {
      failures.push(
        `${manifestKey}: was present at ${retirementsBaseRef}: records are append-only; demote with \`status: report-only\` instead`,
      );
    }
  }
}

for (const path of pluginFiles) {
  const parts = pluginPathParts(path);
  const plugin = parts[0];
  if (plugin === "harness-config" || pluginsWithRetirements.has(plugin)) continue;
  const rest = parts.slice(1).join("/");
  if (rest === `lib/${RETIREMENTS_HELPER}`) {
    fail(path, "lib/check-retirements.sh is carried but the plugin ships no retirements.yaml");
  } else if (rest === "skills/setup/SKILL.md" && read(path).includes(RETIREMENTS_HELPER)) {
    fail(path, "references check-retirements.sh but the plugin ships no retirements.yaml");
  }
}

const SKILLS_ENTRY_MALFORMED = "`skills:` must be a YAML list of skill names";
for (const path of pluginFiles) {
  const parts = pluginPathParts(path);
  if (parts.length !== 3 || parts[1] !== "agents" || !parts[2].endsWith(".md")) continue;
  const ownPlugin = parts[0];
  const body = frontmatterOf(read(path));
  if (body === undefined) continue;
  const blockList = body.match(/^skills:[ \t]*\r?\n((?:[ \t]+-[ \t]*\S.*\r?\n?)+)/m);
  const flowList = body.match(/^skills:[ \t]*\[([^\]]*)\]/m);
  let entries = null;
  if (blockList) {
    entries = blockList[1]
      .split(/\r?\n/)
      .map((line) => line.replace(/^[ \t]+-[ \t]*/, "").trim())
      .filter((value) => value.length > 0);
  } else if (flowList) {
    entries = flowList[1]
      .split(",")
      .map((value) => value.trim())
      .filter((value) => value.length > 0);
  } else if (/^skills:/m.test(body)) {
    fail(path, SKILLS_ENTRY_MALFORMED);
    continue;
  }
  for (const raw of entries ?? []) {
    const entry = raw.replace(/^["']|["']$/g, "");
    const colon = entry.indexOf(":");
    const targetPlugin = colon === -1 ? ownPlugin : entry.slice(0, colon);
    const targetSkill = colon === -1 ? entry : entry.slice(colon + 1);
    const target = join(pluginRoot, targetPlugin, "skills", targetSkill, "SKILL.md");
    if (!targetSkill || !pluginFileSet.has(target)) {
      fail(
        path,
        `\`skills:\` entry ${entry} resolves to no SKILL.md (looked for plugins/${targetPlugin}/skills/${targetSkill}/SKILL.md)`,
      );
      continue;
    }
    const targetFrontmatter = frontmatterOf(read(target));
    if (targetFrontmatter !== undefined && disablesModelInvocation(targetFrontmatter)) {
      fail(
        path,
        `\`skills:\` entry ${entry} targets a \`disable-model-invocation: true\` skill, which cannot be preloaded`,
      );
    }
  }
}

const RETURN_CONTRACT_LEAF = "report";
const returnContractFiles = ["SKILL.md", join("evals", "evals.json")];
const returnContractCopies = ["implementation", "plugin-quality"];
for (const file of returnContractFiles) {
  const canonicalPath = join(pluginRoot, "discovery", "skills", RETURN_CONTRACT_LEAF, file);
  const canonicalRel = `plugins/discovery/skills/${RETURN_CONTRACT_LEAF}/${file.replace(/\\/g, "/")}`;
  if (!existsSync(canonicalPath)) {
    fail(canonicalPath, "the canonical return contract is required");
    continue;
  }
  const canonical = read(canonicalPath);
  for (const plugin of returnContractCopies) {
    const copyPath = join(pluginRoot, plugin, "skills", RETURN_CONTRACT_LEAF, file);
    if (!existsSync(copyPath)) {
      fail(copyPath, `every preloading plugin must ship the return contract (${canonicalRel})`);
      continue;
    }
    if (read(copyPath) !== canonical) {
      fail(copyPath, `must remain byte-identical to ${canonicalRel}`);
    }
  }
}

const agentDefinitions = pluginFiles.filter((path) => {
  const parts = pluginPathParts(path);
  return parts.length >= 3 && parts[1] === "agents" && path.endsWith(".md");
});
for (const path of agentDefinitions) {
  const lines = read(path).replace(/^\ufeff/, "").split(/\r?\n/);
  const close = lines[0] === "---" ? lines.indexOf("---", 1) : -1;
  const frontmatter = close === -1 ? [] : lines.slice(1, close);
  const modelLines = frontmatter.filter((line) => line.startsWith("model:"));
  if (modelLines.length > 1) {
    fail(path, "model: appears more than once in frontmatter; keep one model line");
    continue;
  }
  const rest = modelLines[0]?.slice("model:".length) ?? "";
  const [, dq, sq, bare, comment = ""] =
    /^[ \t]*(?:"([^"]*)"|'([^']*)'|(\S+))?(.*)$/.exec(rest);
  const value = dq ?? sq ?? bare ?? "";
  const malformed =
    (rest !== "" && !/^[ \t]/.test(rest)) ||
    (bare !== undefined && /^[|>"'[\]{}&*!%@`]|#/.test(bare)) ||
    !/^(?:\s*|\s+#.*)$/.test(comment);
  if (malformed) {
    fail(
      path,
      "model: line is malformed; write `model: <value>` on one line, with whitespace after the colon and before any # comment",
    );
  } else if (!value || (bare !== undefined && /^(?:null|~)$/i.test(bare))) {
    fail(path, "agent definitions must name a model in frontmatter (model: <alias or id>)");
  } else if (value.toLowerCase() === "inherit" && !/#\s*reason:\s*\S/.test(comment)) {
    fail(path, "model: inherit needs a trailing `# reason: <why>` comment on the same line");
  }
}

const ARGUMENTS_DOC =
  "plugins/playbooks/skills/skill-authoring/SKILL.md (Arguments)";

function backslashesBefore(text, index) {
  let count = 0;
  for (let i = index - 1; i >= 0 && text[i] === "\\"; i -= 1) count += 1;
  return count;
}

function firstUnescaped(text, pattern) {
  const re = new RegExp(pattern, "g");
  let match;
  while ((match = re.exec(text))) {
    if (backslashesBefore(text, match.index) !== 1) return match[0];
  }
  return null;
}

function admitsArguments(frontmatter, body) {
  if (/^arguments\s*:/m.test(frontmatter)) return true;
  const hint = /^argument-hint:[ \t]*(.*)$/m.exec(frontmatter);
  if (hint) {
    const raw = hint[1].trim();
    if (raw !== "" && raw !== '""' && raw !== "''") return true;
  }
  return firstUnescaped(body, "\\$ARGUMENTS\\b") !== null;
}

const argumentSkills = pluginFiles.filter((path) =>
  /[\\/]skills[\\/][^\\/]+[\\/]SKILL\.md$/.test(path),
);
for (const path of argumentSkills) {
  const content = read(path);
  const frontmatter = frontmatterOf(content) ?? "";
  const body = afterFrontmatter(content);
  if (!admitsArguments(frontmatter, body)) continue;
  const hit = firstUnescaped(body, "\\$[0-9]+");
  if (hit) {
    fail(
      path,
      `unescaped ${hit} in a skill that admits arguments; escape a literal with a single backslash (${ARGUMENTS_DOC})`,
    );
  }
}

const ARGUMENT_HINT_DOC = "docs/contracts/argument-hint/README.md";
const ARGUMENT_HINT_BUDGET = 100;

const PLACEHOLDER_SLOTS = new Set(["action", "actions", "mode", "modes", "option", "options"]);

function splitArgumentHintTopLevel(value) {
  let depth = 0;
  let outside = "";
  let topLevel = "";
  for (const c of value) {
    if (c === "[" || c === "<") {
      if (depth === 0) topLevel += " \u0000 ";
      depth += 1;
    } else if ((c === "]" || c === ">") && depth > 0) depth -= 1;
    else if (depth === 0) {
      outside += c;
      topLevel += c;
    }
  }
  return { outside, topLevel };
}

function hasArgumentHintProse(value, outside, topLevel) {
  const bare = outside.replace(/\.\.\.|…/g, "");
  const tokens = topLevel.replace(/\.\.\.|…/g, " ").split(/\s+/).filter(Boolean);
  const wordAfterSlotOrWord = tokens.some(
    (token, i) => i > 0 && token !== "\u0000" && !token.startsWith("-") && !tokens[i - 1].startsWith("-"),
  );
  return /[()]|:\s/.test(value) || /[.,;]/.test(bare) || /(?:^|\s)(?:or|and)(?:\s|$)/i.test(bare) || wordAfterSlotOrWord;
}

function argumentHintProblems(value) {
  const problems = [];
  if (/^[|>]/.test(value)) problems.push("block scalar");
  if (value.includes(String.fromCodePoint(0x2014))) problems.push("em dash");
  if (value.includes("Default:")) problems.push("Default: prose");
  if (/\s\||\|\s/.test(value)) problems.push("spaced pipe");
  if (/…(?![\]>])/.test(value)) problems.push("… not closing a shortened set");
  const { outside, topLevel } = splitArgumentHintTopLevel(value);
  if (outside.includes("|")) problems.push("alternatives outside [] or <>");
  const slotWords = value
    .split(/[\s|[\]]+/)
    .filter((token) => !/^--[a-z]/i.test(token))
    .map((token) => token.replace(/\.\.\.|…|[<>-]/g, "").toLowerCase());
  if (slotWords.some((word) => PLACEHOLDER_SLOTS.has(word))) {
    problems.push("placeholder slot instead of the written-out set");
  }
  if (hasArgumentHintProse(value, outside, topLevel)) {
    problems.push("prose outside the grammar");
  }
  return problems;
}

function argumentsLineSpan(text) {
  let fence = null;
  for (const line of text.split(/\r?\n/)) {
    const marker = /^ {0,3}(`{3,}|~{3,})/.exec(line)?.[1];
    if (fence) {
      if (marker && marker[0] === fence[0] && marker.length >= fence.length && line.trim() === marker) {
        fence = null;
      }
    } else if (marker) fence = marker;
    else if (line.startsWith("**Arguments.**")) return /`([^`]+)`/.exec(line)?.[1] ?? "";
  }
  return null;
}

for (const path of argumentSkills) {
  const content = read(path);
  const frontmatter = frontmatterOf(content) ?? "";
  const hint = /^argument-hint:[ \t]*(.*)$/m.exec(frontmatter);
  if (!hint) continue;
  const raw = hint[1].trim();
  const quoted = /^(["'])(.*?)\1\s*(?:#.*)?$/.exec(raw);
  const value = quoted ? quoted[2] : raw.replace(/(?:^|\s+)#.*$/, "");
  if (value.trim() === "") {
    fail(
      path,
      `argument-hint must be omitted when a skill takes no arguments, never declared empty (${ARGUMENT_HINT_DOC})`,
    );
    continue;
  }
  const length = [...value].length;
  if (length > ARGUMENT_HINT_BUDGET) {
    warn(
      path,
      `argument-hint is ${length} characters, over the ${ARGUMENT_HINT_BUDGET}-character budget (${ARGUMENT_HINT_DOC})`,
    );
  }
  for (const problem of argumentHintProblems(value)) {
    warn(path, `argument-hint is malformed: ${problem} (${ARGUMENT_HINT_DOC})`);
  }
  const span = argumentsLineSpan(afterFrontmatter(content));
  if (span !== null && span !== value) {
    warn(path, `the **Arguments.** line does not lead with the argument-hint (${ARGUMENT_HINT_DOC})`);
  }
}

const OPTION_NAMING_DOC = "docs/contracts/plugin-option-naming/README.md";
const DESCRIPTION_BUDGET = 300;
const optionWarn = (path, message) => warn(path, `${message} (${OPTION_NAMING_DOC})`);
const spacedLower = (text) => text.toLowerCase().replace(/[-\s]+/g, " ").trim();
const TITLE_PROPER_NOUNS = new Set(["Windows", "Linux", "Claude", "Python", "Playwright", "Go"]);
const SINGLE_ASTERISK_EMPHASIS = /(?:^|[\s(])\*(?=\S)[^*\n]*\S\*(?=$|[\s.,;:!?)])/;

function optionTitleProblems(plugin, option) {
  const { title, type } = option;
  const problems = [];
  const words = title.split(/[\s-]+/).map((word) => word.replace(/^[^A-Za-z0-9]+|[^A-Za-z0-9]+$/g, ""));
  const shouting = words.some((word) => /^[A-Z]{6,}$/.test(word));
  const titleCased = words
    .slice(1)
    .some((word) => /^[A-Z][a-z]+$/.test(word) && !TITLE_PROPER_NOUNS.has(word));
  if (!/^[A-Z0-9]/.test(title) || shouting || titleCased) problems.push("not sentence case");
  const name = spacedLower(plugin);
  const lowered = spacedLower(title);
  if (lowered === name || lowered.startsWith(`${name} `)) problems.push("opens with the plugin name");
  if (type === "boolean" && /\b(?:enable|enabled|toggle|kill switch|master)\b/i.test(title)) {
    problems.push("boolean title uses enable, enabled, toggle, kill switch, or master");
  }
  return problems;
}

function optionDescriptionProblems(description) {
  const problems = [];
  const length = [...description].length;
  if (length > DESCRIPTION_BUDGET) {
    problems.push(`is ${length} characters, over the ${DESCRIPTION_BUDGET}-character budget`);
  }
  if (description.includes("`")) problems.push("contains a backtick");
  if (description.includes("**")) problems.push("contains **");
  else if (SINGLE_ASTERISK_EMPHASIS.test(description)) problems.push("contains *emphasis*");
  if (/\[[^\]]*\]\([^)]*\)/.test(description)) problems.push("contains a markdown link");
  if (description.includes(String.fromCodePoint(0x2014))) problems.push("contains an em dash");
  return problems;
}

const TITLE_BASELINE = "scripts/plugin-option-title-baseline.txt";
const titleBaseline = new Map();
const titleBaselinePath = join(root, TITLE_BASELINE);
if (existsSync(titleBaselinePath)) {
  for (const raw of read(titleBaselinePath).split(/\r?\n/)) {
    if (!raw.trim() || raw.startsWith("#")) continue;
    const match = /^([^\s/]+\/\S+) (\S.*)$/.exec(raw);
    if (!match) failures.push(`${TITLE_BASELINE}: malformed row, want \`<plugin>/<key> <title>\`: ${raw}`);
    else titleBaseline.set(match[1], match[2]);
  }
}
const declaredTitles = new Map();
if (contractsBaseSha === null && titleBaseline.size > 0) {
  console.log(
    `validate-plugin-contracts: no base commit to read; ${TITLE_BASELINE}'s shrink-only check against the base skipped`,
  );
} else if (titleBaseline.size > 0) {
  let baseText = null;
  try {
    baseText = gitText(["show", `${contractsBaseSha}:${TITLE_BASELINE}`]);
  } catch {
    console.log(
      `validate-plugin-contracts: ${TITLE_BASELINE} has no copy at ${retirementsBaseRef}; its shrink-only check against the base skipped`,
    );
  }
  if (baseText !== null) {
    const baseRows = new Set(baseText.split(/\r?\n/));
    for (const [id, title] of titleBaseline) {
      const row = `${id} ${title}`;
      if (!baseRows.has(row)) {
        failures.push(
          `${TITLE_BASELINE}: row ${row} is not in the base copy at ${retirementsBaseRef}; the baseline only shrinks, so shorten the title instead`,
        );
      }
    }
  }
}

function failUnrenderedOptions(plugin, userConfig) {
  const skills = join(pluginRoot, plugin, "skills");
  for (const path of filesIn(skills)) {
    const [skill, ...rest] = pluginPathParts(path).slice(2);
    if (!path.endsWith(".md") || rest[0] === "SKILL.md" || rest[0] === "evals") continue;
    const body = join(skills, skill, "SKILL.md");
    if (!existsSync(body)) continue;
    const named = new Set([...read(path).matchAll(/\$\{user_config\.(\w+)\}/g)].map(([, key]) => key));
    for (const key of named) {
      if (Object.hasOwn(userConfig, key) && !read(body).includes(`\${user_config.${key}}`)) {
        fail(path, `names option "${key}", whose value reaches the model only where SKILL.md renders it; render it there`);
      }
    }
  }
}

const titlesByKey = new Map();
for (const path of pluginManifests) {
  const manifest = JSON.parse(read(path));
  const plugin = manifest.name ?? pluginPathParts(path)[0];
  if ("displayName" in manifest) {
    fail(path, `plugins must not set displayName (${OPTION_NAMING_DOC})`);
  }
  const userConfig = manifest.userConfig;
  if (typeof userConfig !== "object" || userConfig === null) continue;
  failUnrenderedOptions(pluginPathParts(path)[0], userConfig);
  for (const [key, option] of Object.entries(userConfig)) {
    if (!option || typeof option !== "object") continue;
    if (typeof option.title === "string") {
      const length = [...option.title].length;
      declaredTitles.set(`${plugin}/${key}`, option.title);
      if (length > TITLE_LIMIT && titleBaseline.get(`${plugin}/${key}`) !== option.title) {
        fail(
          path,
          `userConfig "${key}" title "${option.title}" is ${length} characters, over the ${TITLE_LIMIT}-character limit (${OPTION_NAMING_DOC})`,
        );
      }
      for (const problem of optionTitleProblems(plugin, option)) {
        optionWarn(path, `userConfig "${key}" title "${option.title}": ${problem}`);
      }
      if (!titlesByKey.has(key)) titlesByKey.set(key, new Map());
      const titles = titlesByKey.get(key);
      if (!titles.has(option.title)) titles.set(option.title, []);
      titles.get(option.title).push(plugin);
    }
    if (typeof option.description === "string") {
      for (const problem of optionDescriptionProblems(option.description)) {
        optionWarn(path, `userConfig "${key}" description ${problem}`);
      }
    }
  }
}
for (const [id, held] of titleBaseline) {
  const title = declaredTitles.get(id);
  const stale = `${TITLE_BASELINE}: stale row for ${id}:`;
  if (title === undefined) failures.push(`${stale} no plugin declares that key now; remove the row`);
  else if ([...title].length <= TITLE_LIMIT) {
    failures.push(`${stale} its title is ${TITLE_LIMIT} characters or fewer now; remove the row`);
  } else if (title !== held) {
    failures.push(
      `${stale} the title is now "${title}"; a changed title must fit ${TITLE_LIMIT} characters, so remove the row and shorten it`,
    );
  }
}
checkSharedOptions(["--check"], root, (line) => failures.push(line));
for (const [key, titles] of titlesByKey) {
  if (titles.size < 2) continue;
  const spread = [...titles].map(([title, plugins]) => `"${title}" (${plugins.join(", ")})`).join("; ");
  warnings.push(`userConfig "${key}" has different titles across plugins: ${spread} (${OPTION_NAMING_DOC})`);
}
for (const entry of catalogEntries ?? []) {
  if (entry && typeof entry === "object" && "displayName" in entry) {
    fail(
      marketplacePath,
      `plugin entry "${entry.name ?? "(unnamed)"}" must not set displayName (${OPTION_NAMING_DOC})`,
    );
  }
}

const PLUGIN_DESCRIPTION_MAX = 500;
const SKILL_DESCRIPTION_MAX = 1024;
const MAX_SKILL_DESCRIPTION_CHARS = 300;
const SKILL_DESCRIPTION_BASELINE = "scripts/skill-description-baseline.txt";

function scanJsonStringEnd(text, start) {
  let i = start + 1;
  while (i < text.length && text[i] !== '"') {
    i += text[i] === "\\" ? 2 : 1;
  }
  return i;
}

function recordTopLevelKey(text, start, end, line, lines) {
  const colon = /\s*:/y;
  colon.lastIndex = end + 1;
  if (!colon.test(text)) return;
  const key = JSON.parse(text.slice(start, end + 1));
  if (!lines.has(key)) lines.set(key, line);
}

const DEPTH_DELTA = { "{": 1, "[": 1, "}": -1, "]": -1 };

function topLevelKeyLines(text) {
  const lines = new Map();
  let depth = 0;
  let line = 1;
  for (let i = 0; i < text.length; i++) {
    const c = text[i];
    if (c === "\n") line++;
    else if (c in DEPTH_DELTA) depth += DEPTH_DELTA[c];
    else if (c === '"') {
      const end = scanJsonStringEnd(text, i);
      if (depth === 1) recordTopLevelKey(text, i, end, line, lines);
      i = end;
    }
  }
  return lines;
}

for (const path of pluginManifests) {
  const text = read(path);
  const manifest = JSON.parse(text);
  for (const key of ["$schema", "defaultEnabled"]) {
    if (key in manifest) fail(path, `must not set ${key} (claude.ai marketplace sync strips it)`);
  }
  const length = [...(manifest.description ?? "")].length;
  if (length > PLUGIN_DESCRIPTION_MAX) {
    fail(path, `description is ${length} characters, over claude.ai's ${PLUGIN_DESCRIPTION_MAX}`);
  }
  if (pluginPathParts(path).length !== 3) continue;
  const keyLines = topLevelKeyLines(text);
  const versionLine = keyLines.get("version");
  const descriptionLine = keyLines.get("description");
  if (versionLine !== undefined && descriptionLine !== undefined && Math.abs(versionLine - descriptionLine) < 2) {
    fail(
      path,
      `"version" (line ${versionLine}) and "description" (line ${descriptionLine}) touch; keep at least one other line between them, so a version bump and a description edit merge without a conflict`,
    );
  }
}

function frontmatterScalar(frontmatter, key) {
  const lines = frontmatter.split(/\r?\n/);
  const start = lines.findIndex((line) => line.startsWith(`${key}:`));
  if (start === -1) return undefined;
  const raw = lines[start].slice(key.length + 1).trim();
  const quoted = raw.match(/^("(?:[^"\\]|\\.)*"|'(?:[^']|'')*')(?:\s+#.*)?$/);
  const head = quoted ? quoted[1] : /^["']/.test(raw) ? raw : raw.replace(/(^|\s)#.*$/, "").trim();
  const rest = [];
  for (const line of lines.slice(start + 1)) {
    if (line !== "" && !/^\s/.test(line)) break;
    rest.push(line.trim());
  }
  if (/^[|>](?:[1-9][+-]?|[+-][1-9]?)?$/.test(head)) return rest.join(head[0] === ">" ? " " : "\n").trim();
  const value = [head, ...rest].filter(Boolean).join(" ");
  if (/^".*"$/.test(value)) return JSON.parse(value);
  if (/^'.*'$/.test(value)) return value.slice(1, -1).replace(/''/g, "'");
  return value;
}

function parseSkillDescriptionBaseline(text, onError) {
  const baseline = new Map();
  for (const raw of text.split(/\r?\n/)) {
    const row = raw.replace(/(?:^|\s+)#.*$/, "").trim();
    if (!row) continue;
    const match = /^(\S+)\s+([1-9][0-9]*)$/.exec(row);
    if (!match) {
      onError?.(`${SKILL_DESCRIPTION_BASELINE}: malformed row, want \`<path> <chars>\`: ${raw}`);
      continue;
    }
    const rel = match[1];
    const allowed = Number(match[2]);
    if (baseline.has(rel)) {
      onError?.(`${SKILL_DESCRIPTION_BASELINE}: duplicate row for ${rel}`);
      continue;
    }
    if (allowed <= MAX_SKILL_DESCRIPTION_CHARS) {
      onError?.(
        `${SKILL_DESCRIPTION_BASELINE}: invalid ceiling for ${rel}: ${allowed} is not over the ${MAX_SKILL_DESCRIPTION_CHARS}-character ceiling; remove the row`,
      );
      continue;
    }
    if (allowed > SKILL_DESCRIPTION_MAX) {
      onError?.(
        `${SKILL_DESCRIPTION_BASELINE}: invalid ceiling for ${rel}: ${allowed} exceeds the ${SKILL_DESCRIPTION_MAX} maximum`,
      );
      continue;
    }
    baseline.set(rel, allowed);
  }
  return baseline;
}

const skillDescriptionBaselinePath = join(root, SKILL_DESCRIPTION_BASELINE);
const skillDescriptionBaseline = existsSync(skillDescriptionBaselinePath)
  ? parseSkillDescriptionBaseline(read(skillDescriptionBaselinePath), (msg) => failures.push(msg))
  : new Map();

if (contractsBaseSha === null && skillDescriptionBaseline.size > 0) {
  console.log(
    `validate-plugin-contracts: no base commit to read; ${SKILL_DESCRIPTION_BASELINE}'s shrink-only check against the base skipped`,
  );
} else if (skillDescriptionBaseline.size > 0) {
  let baseText = null;
  try {
    baseText = gitText(["show", `${contractsBaseSha}:${SKILL_DESCRIPTION_BASELINE}`]);
  } catch {
    console.log(
      `validate-plugin-contracts: ${SKILL_DESCRIPTION_BASELINE} has no copy at ${retirementsBaseRef}; its shrink-only check against the base skipped`,
    );
  }
  if (baseText !== null) {
    const baseCeilings = parseSkillDescriptionBaseline(baseText);
    for (const [rel, allowed] of skillDescriptionBaseline) {
      const baseAllowed = baseCeilings.get(rel);
      if (baseAllowed === undefined) {
        failures.push(
          `${SKILL_DESCRIPTION_BASELINE}: row ${rel} ${allowed} is not in the base copy at ${retirementsBaseRef}; the baseline only shrinks, so shorten the description to ${MAX_SKILL_DESCRIPTION_CHARS} characters or fewer instead`,
        );
      } else if (allowed > baseAllowed) {
        failures.push(
          `${SKILL_DESCRIPTION_BASELINE}: row ${rel} raised from ${baseAllowed} to ${allowed} since ${retirementsBaseRef}; the baseline only shrinks, so shorten the description instead`,
        );
      }
    }
  }
}

const topLevelSkillLengths = new Map();
for (const path of pluginFiles) {
  const parts = pluginPathParts(path);
  if (parts[1] !== "skills" || parts.at(-1).toLowerCase() !== "skill.md") continue;
  const frontmatter = frontmatterOf(read(path));
  if (frontmatter === undefined) {
    fail(path, "a file named SKILL.md must start with YAML frontmatter (claude.ai reads it as a skill)");
    continue;
  }
  const description = frontmatterScalar(frontmatter, "description") ?? "";
  const length = [...description].length;
  const isTopLevelSkill = parts.length === 4;
  const rel = relative(root, path).split(sep).join("/");
  if (isTopLevelSkill) topLevelSkillLengths.set(rel, length);
  if (length === 0) fail(path, "skill description must not be empty");
  if (length > SKILL_DESCRIPTION_MAX) {
    fail(path, `skill description is ${length} characters, over the ${SKILL_DESCRIPTION_MAX} maximum`);
  } else if (isTopLevelSkill && length > MAX_SKILL_DESCRIPTION_CHARS) {
    const allowed = skillDescriptionBaseline.get(rel);
    if (allowed === undefined) {
      fail(
        path,
        `skill description is ${length} characters, over the ${MAX_SKILL_DESCRIPTION_CHARS}-character ceiling`,
      );
    } else if (length > allowed) {
      fail(
        path,
        `skill description is ${length} characters, over its baselined ceiling of ${allowed} in ${SKILL_DESCRIPTION_BASELINE} (target <= ${MAX_SKILL_DESCRIPTION_CHARS})`,
      );
    }
  }
  if (/[<>]/.test(description)) fail(path, "skill description must not contain < or > (XML tags)");
  const name = frontmatterScalar(frontmatter, "name");
  if (name !== undefined && (!/^[a-z0-9-]{1,64}$/.test(name) || /anthropic|claude/.test(name))) {
    fail(path, `skill name "${name}" must be 1-64 lowercase letters, digits and hyphens without "anthropic" or "claude"`);
  }
}
for (const [rel, allowed] of skillDescriptionBaseline) {
  const length = topLevelSkillLengths.get(rel);
  const stale = `${SKILL_DESCRIPTION_BASELINE}: stale row for ${rel}:`;
  if (length === undefined) {
    failures.push(`${stale} no skill exists at that path now; remove the row`);
  } else if (length <= MAX_SKILL_DESCRIPTION_CHARS) {
    failures.push(
      `${stale} description is ${length} characters (${MAX_SKILL_DESCRIPTION_CHARS} or fewer now); remove the row`,
    );
  } else if (length < allowed) {
    failures.push(
      `${stale} description is ${length} characters, below its recorded ceiling of ${allowed}; lower the row to ${length}`,
    );
  }
}

const DOCS_ANCHOR_RULE = "docs/review/skills-and-agents.md";
const DOCS_ANCHOR_BASELINE_DIR = "scripts/docs-anchor-baselines";
const DOCS_ANCHOR_LEGACY_BASELINE = "scripts/docs-anchor-baseline.txt";
const DOCS_ANCHOR_SKIPPED_DIRS = new Set(["evals", "fixtures", "vendor"]);
const ANCHORLESS_DOCS_LINK =
  /(?<!`)https?:\/\/(?:docs\.(?!google\.com\/)[A-Za-z0-9.-]+|[A-Za-z0-9.-]+\/docs)\/[^\s<>()[\]{}"'`#|*]*[^\s<>()[\]{}"'`#|*.,;:!?](?=[.,;:!?]*(?:[\s)>\]"'`|*]|$))/g;
const advisories = [];

const docsAnchorEnv = process.env.DOCS_ANCHOR_BASELINE || "";
const docsAnchorLegacyErr = guardLegacyFlatBaseline(
  root,
  DOCS_ANCHOR_LEGACY_BASELINE,
  DOCS_ANCHOR_BASELINE_DIR,
  docsAnchorEnv,
);
if (docsAnchorLegacyErr) failures.push(docsAnchorLegacyErr);

const docsAnchorBaselinePath = docsAnchorEnv
  ? isAbsolute(docsAnchorEnv)
    ? docsAnchorEnv
    : join(root, docsAnchorEnv)
  : join(root, DOCS_ANCHOR_BASELINE_DIR);
const docsAnchorLabel = docsAnchorEnv || DOCS_ANCHOR_BASELINE_DIR;

function parseDocsAnchorRow(row) {
  const match = /^(\S+)\s+([1-9][0-9]*)$/.exec(row);
  if (!match) return null;
  return { key: match[1], path: match[1], value: Number(match[2]) };
}

function formatDocsAnchorRows(header, entries) {
  const rows = [...entries.entries()]
    .sort(([a], [b]) => (a < b ? -1 : a > b ? 1 : 0))
    .map(([rel, count]) => `${rel} ${count}`);
  return header + (rows.length > 0 ? `${rows.join("\n")}\n` : "");
}

function formatDocsAnchorSingle(entries) {
  return formatDocsAnchorRows(
    "# Shrink-only docs-anchor baseline for validate-plugin-contracts.mjs.\n" +
      "# Format: <repo-relative path> <line count>\n" +
      "# Regenerate only to shrink (--tighten-docs-anchor-baseline); never add rows or raise counts.\n",
    entries,
  );
}

function formatDocsAnchorShard(plugin, entries) {
  return formatDocsAnchorRows(
    `# Shrink-only docs-anchor baseline for plugin \`${plugin}\`.\n` +
      "# Format: <repo-relative path> <line count>\n" +
      "# Regenerate only to shrink (--tighten-docs-anchor-baseline); never add rows or raise counts.\n",
    entries,
  );
}

const loadedDocsAnchor = loadShardedBaseline(docsAnchorBaselinePath, {
  root,
  parseRow: parseDocsAnchorRow,
  formatHint: "`<path> <count>`",
});
const docsAnchorBaseline = loadedDocsAnchor.entries;
for (const err of loadedDocsAnchor.errors) failures.push(err);

const docsAnchorCounts = new Map();
for (const path of pluginFiles) {
  const parts = pluginPathParts(path);
  if (parts.length < 3 || (parts[1] !== "skills" && parts[1] !== "agents") || !path.endsWith(".md")) continue;
  if (parts.slice(2, -1).some((part) => DOCS_ANCHOR_SKIPPED_DIRS.has(part))) continue;
  const rel = relative(root, path).split(sep).join("/");
  const content = read(path);
  if (!content.includes("http")) continue;
  const hits = [];
  content
    .split(/\r?\n/)
    .forEach((line, index) => {
      for (const [url] of line.matchAll(ANCHORLESS_DOCS_LINK)) {
        if (!/\.pdf$/i.test(url)) hits.push({ line: index + 1, url });
      }
    });
  const count = new Set(hits.map((hit) => hit.line)).size;
  if (count === 0) continue;
  docsAnchorCounts.set(rel, count);
  if (count <= (docsAnchorBaseline.get(rel) ?? 0)) continue;
  for (const { line, url } of hits) {
    advisories.push(
      `${rel}:${line}: docs-page link ${url} has no section anchor; link the section the pointer rests on (${url}#<section>), per ${DOCS_ANCHOR_RULE}`,
    );
  }
}

if (tightenDocsAnchorBaseline) {
  if (docsAnchorLegacyErr || loadedDocsAnchor.errors.length > 0) {
    console.error("Cannot tighten docs-anchor baseline with structural errors:");
    if (docsAnchorLegacyErr) console.error(`- ${docsAnchorLegacyErr}`);
    for (const err of loadedDocsAnchor.errors) console.error(`- ${err}`);
    process.exit(1);
  }
  const tightened = new Map();
  const changedShards = new Set();
  for (const [rel, allowed] of docsAnchorBaseline) {
    const shard = shardNameForPath(rel);
    const count = docsAnchorCounts.get(rel) ?? 0;
    if (count > 0) {
      const nextCount = Math.min(allowed, count);
      if (nextCount < allowed) changedShards.add(shard);
      tightened.set(rel, nextCount);
    } else {
      changedShards.add(shard);
    }
  }
  const shardCount = writeShardedBaseline(docsAnchorBaselinePath, tightened, {
    keyPath: (k) => k,
    formatSingle: formatDocsAnchorSingle,
    formatShard: formatDocsAnchorShard,
    changedShards,
  });
  const where =
    shardCount === null
      ? `in ${docsAnchorLabel}`
      : `across ${shardCount} plugin file(s) in ${docsAnchorLabel}`;
  console.log(`validate-plugin-contracts: tightened docs-anchor baseline to ${tightened.size} row(s) ${where}`);
  process.exit(0);
}

const staleTarget = strictStale ? failures : advisories;
for (const [rel, allowed] of docsAnchorBaseline) {
  const count = docsAnchorCounts.get(rel) ?? 0;
  if (count === 0) {
    staleTarget.push(
      `${docsAnchorLabel}: stale row for ${rel}: it has no anchorless docs-page link now; remove the row (run --tighten-docs-anchor-baseline)`,
    );
  } else if (count < allowed) {
    staleTarget.push(
      `${docsAnchorLabel}: stale row for ${rel}: ${count} line(s) carry an anchorless docs-page link, not ${allowed}; lower the row to ${count} (run --tighten-docs-anchor-baseline)`,
    );
  }
}
for (const emptyFile of loadedDocsAnchor.emptyFiles) {
  staleTarget.push(
    `${emptyFile}: empty baseline file (0 rows); run --tighten-docs-anchor-baseline to remove it`,
  );
}

for (const warning of warnings) console.error(`warning: ${warning}`);
for (const advisory of advisories) console.error(`advisory: ${advisory}`);

if (failures.length > 0) {
  console.error("Plugin contract validation failed:");
  for (const failure of failures) console.error(`- ${failure}`);
  process.exit(1);
}

console.log(
  `Plugin contracts validated: ${setupSkills.length} setup skills, ${retirementManifests.length} retirement manifests, and ${pluginFiles.length} plugin files checked.`,
);
