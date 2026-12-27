import { existsSync } from "node:fs";
import { join } from "node:path";

import { parseBundleManifest } from "../plugin-bundles/bundle-manifest.ts";
import { listAllBundleManifestFiles } from "../plugin-bundles/manifest-files.ts";
import { compareShrinkOnlyBaseline, emptyResult, escapeRegExp } from "./context.mjs";

export const USAGE_BASELINE = "scripts/plugin-option-usage-baseline.txt";

const TEXT_FILE_RE =
  /\.(?:md|sh|bash|py|mjs|cjs|js|ts|tsx|mts|cts|json|jsonc|yaml|yml|ps1|jq|txt|toml)$/iu;
const TEST_FILE_RE = /(?:\.test\.[^/]+|_test\.[^/]+|(?:^|\/)test_[^/]+\.py)$/u;
const NON_RUNTIME_SEGMENTS = new Set([
  "evals",
  "tests",
  "test",
  "__tests__",
  "fixtures",
  "testdata",
]);
const MANIFEST_USERCONFIG_KEYS_RE = /Object\.keys\([^\n;]*\.userConfig\b/u;

function isNonRuntimeRelativePath(parts) {
  const rel = parts.join("/");
  if (rel === ".claude-plugin/plugin.json" || rel === "README.md" || rel === "CHANGELOG.md") {
    return true;
  }
  if (parts[0] === "schemas" || parts.some((segment) => NON_RUNTIME_SEGMENTS.has(segment))) {
    return true;
  }
  return TEST_FILE_RE.test(rel);
}

function isObjectBranch(node) {
  return (
    node !== null &&
    typeof node === "object" &&
    !Array.isArray(node) &&
    node.type === "object" &&
    node.properties !== null &&
    typeof node.properties === "object"
  );
}

function walkSchemaLeaves(node, prefix, leaves) {
  if (
    !node ||
    typeof node !== "object" ||
    !node.properties ||
    typeof node.properties !== "object"
  ) {
    return;
  }
  for (const [prop, sub] of Object.entries(node.properties)) {
    const nextPath = [...prefix, prop];
    if (isObjectBranch(sub)) {
      walkSchemaLeaves(sub, nextPath, leaves);
    } else {
      leaves.add(nextPath.join("_"));
    }
  }
}

export function flattenSchemaLeafKeys(schema) {
  const leaves = new Set();
  walkSchemaLeaves(schema, [], leaves);
  return leaves;
}

export function hasConfigCascadeCapability(ownCodeTexts) {
  let hasCascade = false;
  let hasOperatorOptions = false;
  let hasAllManifestKeys = false;
  for (const text of ownCodeTexts) {
    if (text.includes("config-cascade.mjs")) hasCascade = true;
    if (text.includes("readOperatorOptions")) hasOperatorOptions = true;
    if (MANIFEST_USERCONFIG_KEYS_RE.test(text)) hasAllManifestKeys = true;
    if (hasCascade && hasOperatorOptions && hasAllManifestKeys) return true;
  }
  return false;
}

function matchesEnvVar(text, upper) {
  return new RegExp(
    `(?<![A-Za-z0-9_])CLAUDE_PLUGIN_OPTION_${escapeRegExp(upper)}(?![A-Za-z0-9_])`,
    "u",
  ).test(text);
}

function isDeclaredKeyConsumed(key, combinedCode, combinedMarkdown, dynamicSchemaLeafKeys) {
  if (dynamicSchemaLeafKeys.has(key)) return true;
  const upper = key.toUpperCase();
  const tpl = `\${user_config.${key}}`;
  if (combinedCode.includes(tpl) || combinedMarkdown.includes(tpl)) return true;
  if (matchesEnvVar(combinedCode, upper) || matchesEnvVar(combinedMarkdown, upper)) return true;
  if (new RegExp(`\\b${escapeRegExp(key)}\\b`, "u").test(combinedCode)) return true;
  return new RegExp(`\\b${escapeRegExp(upper)}\\b`, "u").test(combinedCode);
}

export function findUnusedDeclaredConfigKeys(
  declaredKeys,
  { codeTexts = [], markdownTexts = [], dynamicSchemaLeafKeys = new Set() },
) {
  const combinedCode = codeTexts.join("\n");
  const combinedMarkdown = markdownTexts.join("\n");
  const unused = [];
  for (const key of declaredKeys) {
    if (!isDeclaredKeyConsumed(key, combinedCode, combinedMarkdown, dynamicSchemaLeafKeys)) {
      unused.push(key);
    }
  }
  return unused;
}

function loadBundledCanonicalsByPlugin(ctx) {
  const byPlugin = new Map();
  const manifestFiles = listAllBundleManifestFiles(ctx.root, { includeLegacy: false });
  for (const rel of manifestFiles) {
    const fullPath = join(ctx.root, ...rel.split("/"));
    const parsed = parseBundleManifest(ctx.read(fullPath), rel);
    for (const entry of parsed.entries) {
      let set = byPlugin.get(entry.plugin);
      if (!set) {
        set = new Set();
        byPlugin.set(entry.plugin, set);
      }
      set.add(entry.canonical);
    }
  }
  return byPlugin;
}

function collectDynamicSchemaLeaves(ctx, schemaPaths) {
  const leaves = new Set();
  for (const schemaPath of schemaPaths) {
    try {
      const schema = JSON.parse(ctx.read(schemaPath));
      for (const leaf of flattenSchemaLeafKeys(schema)) leaves.add(leaf);
    } catch {}
  }
  return leaves;
}

function appendSurfaceFile(rel, content, buckets) {
  if (rel.endsWith(".md")) {
    buckets.markdownTexts.push(content);
    return;
  }
  buckets.codeTexts.push(content);
  if (buckets.ownCodeTexts) buckets.ownCodeTexts.push(content);
}

function collectPluginOwnedSurface(ctx, plugin, buckets) {
  const schemaPaths = [];
  const pluginDir = join(ctx.pluginRoot, plugin);
  for (const filePath of ctx.filesIn(pluginDir)) {
    const relParts = ctx.pluginPathParts(filePath).slice(1);
    const rel = relParts.join("/");
    if (relParts[0] === "schemas" && rel.endsWith(".schema.json")) {
      schemaPaths.push(filePath);
      continue;
    }
    if (isNonRuntimeRelativePath(relParts) || !TEXT_FILE_RE.test(rel)) continue;
    appendSurfaceFile(rel, ctx.read(filePath), buckets);
  }
  return schemaPaths;
}

function collectBundledSurface(ctx, bundledCanonicals, buckets) {
  for (const canonical of bundledCanonicals) {
    if (!TEXT_FILE_RE.test(canonical)) continue;
    const fullPath = join(ctx.root, ...canonical.split("/"));
    if (!existsSync(fullPath)) continue;
    appendSurfaceFile(canonical, ctx.read(fullPath), buckets);
  }
}

export function collectPluginActiveSurface(ctx, plugin, bundledCanonicals = new Set()) {
  const ownCodeTexts = [];
  const codeTexts = [];
  const markdownTexts = [];
  const schemaPaths = collectPluginOwnedSurface(ctx, plugin, {
    ownCodeTexts,
    codeTexts,
    markdownTexts,
  });
  collectBundledSurface(ctx, bundledCanonicals, { codeTexts, markdownTexts });

  const dynamicSchemaLeafKeys = hasConfigCascadeCapability(ownCodeTexts)
    ? collectDynamicSchemaLeaves(ctx, schemaPaths)
    : new Set();

  return { codeTexts, markdownTexts, dynamicSchemaLeafKeys };
}

function loadUsageBaseline(ctx, failures) {
  const entries = new Map();
  const baselinePath = join(ctx.root, USAGE_BASELINE);
  if (!existsSync(baselinePath)) return entries;
  for (const raw of ctx.read(baselinePath).split(/\r?\n/u)) {
    const trimmed = raw.trim();
    if (!trimmed || trimmed.startsWith("#")) continue;
    if (/^[^\s/]+\/[^\s/]+$/u.test(trimmed)) {
      entries.set(trimmed, trimmed);
    } else {
      failures.push(`${USAGE_BASELINE}: malformed row, want \`<plugin>/<key>\`: ${raw}`);
    }
  }
  return entries;
}

function checkStaleUsageBaseline(baseline, declaredIds, unusedIds, failures) {
  for (const id of baseline.keys()) {
    const stale = `${USAGE_BASELINE}: stale row for ${id}:`;
    if (!declaredIds.has(id)) {
      failures.push(`${stale} no plugin declares that key now; remove the row`);
    } else if (!unusedIds.has(id)) {
      failures.push(`${stale} plugin code now reads that key; remove the row`);
    }
  }
}

function parseManifestUserConfig(ctx, filePath) {
  try {
    const manifest = JSON.parse(ctx.read(filePath));
    const userConfig = manifest?.userConfig;
    if (!userConfig || typeof userConfig !== "object" || Array.isArray(userConfig)) return null;
    return Object.keys(userConfig);
  } catch {
    return null;
  }
}

function formatUnusedFailure(plugin, key) {
  const upper = key.toUpperCase();
  return `userConfig "${key}" is not read by any file in plugins/${plugin}/ or its bundled lib/ modules. Fix: read CLAUDE_PLUGIN_OPTION_${upper} or \${user_config.${key}} in the plugin's code/skills, or remove the unused key from userConfig. Not a fix: mentioning the key only in README.md, CHANGELOG.md, or tests, or adding a row to ${USAGE_BASELINE}.`;
}

export function checkOptionUsage(ctx) {
  const result = emptyResult();
  const fail = (filePath, message) => result.failures.push(ctx.formatPath(filePath, message));

  const baseline = loadUsageBaseline(ctx, result.failures);
  const shrinkCheck = compareShrinkOnlyBaseline({
    baselinePath: USAGE_BASELINE,
    currentEntries: baseline,
    base: ctx.base,
    parseBase: (baseText) => new Set(baseText.split(/\r?\n/u).map((line) => line.trim())),
    compareEntry: (id, _value, baseRows, baseRefLabel) => {
      if (baseRows.has(id)) return null;
      return `${USAGE_BASELINE}: row ${id} is not in the base copy at ${baseRefLabel}; the baseline only shrinks, so wire or remove the option instead`;
    },
  });
  result.notices.push(...shrinkCheck.notices);
  result.failures.push(...shrinkCheck.failures);

  const bundledByPlugin = loadBundledCanonicalsByPlugin(ctx);
  const declaredIds = new Set();
  const unusedIds = new Set();

  for (const filePath of ctx.pluginManifests) {
    const parts = ctx.pluginPathParts(filePath);
    if (parts.length !== 3 || parts[1] !== ".claude-plugin" || parts[2] !== "plugin.json") continue;
    const declaredKeys = parseManifestUserConfig(ctx, filePath);
    if (!declaredKeys || declaredKeys.length === 0) continue;

    const plugin = parts[0];
    for (const key of declaredKeys) declaredIds.add(`${plugin}/${key}`);
    const surface = collectPluginActiveSurface(ctx, plugin, bundledByPlugin.get(plugin));
    for (const key of findUnusedDeclaredConfigKeys(declaredKeys, surface)) {
      const id = `${plugin}/${key}`;
      unusedIds.add(id);
      if (!baseline.has(id)) fail(filePath, formatUnusedFailure(plugin, key));
    }
  }

  checkStaleUsageBaseline(baseline, declaredIds, unusedIds, result.failures);
  return result;
}
