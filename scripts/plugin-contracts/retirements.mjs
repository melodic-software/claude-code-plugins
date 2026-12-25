import { existsSync } from "node:fs";
import { join, relative, sep } from "node:path";

import { PRIMARY_MANIFEST_DIR, parseBundleManifest } from "../plugin-bundles/bundle-manifest.ts";
import { listAllBundleManifestFiles } from "../plugin-bundles/manifest-files.ts";
import { emptyResult, escapeRegExp } from "./context.mjs";
import {
  parseRetirementsManifest,
  RETIREMENT_MUTABLE_KEYS,
  RETIREMENTS_HELPER,
  validateRetirementRecords,
} from "./retirements-parser.mjs";

const SYNC_BANNER_RE =
  /^# GENERATED from lib\/check-retirements\.sh by scripts\/sync-shared-copies\.sh\.[^\n]*\n# edit the canonical source, then rerun the script\.\r?\n/mu;

function normalizeRetirementsHelper(content) {
  return content.replace(/\r\n/gu, "\n").replace(SYNC_BANNER_RE, "");
}

function loadBundledRetirementPlugins(ctx) {
  const primaryFiles = listAllBundleManifestFiles(ctx.root, { includeLegacy: false });
  if (primaryFiles.length === 0) {
    return null;
  }
  const bundled = new Set();
  const canonicalRel = `lib/${RETIREMENTS_HELPER}`;
  for (const rel of primaryFiles) {
    const manifestFull = join(ctx.root, ...rel.split("/"));
    const manifest = parseBundleManifest(ctx.read(manifestFull), rel);
    for (const entry of manifest.entries) {
      if (
        entry.canonical === canonicalRel &&
        entry.destination === `plugins/${entry.plugin}/lib/${RETIREMENTS_HELPER}`
      ) {
        bundled.add(entry.plugin);
      }
    }
  }
  return bundled;
}

function primaryManifestTargetPath(ctx) {
  const primaryFiles = listAllBundleManifestFiles(ctx.root, { includeLegacy: false });
  if (primaryFiles.length === 1) {
    return join(ctx.root, ...primaryFiles[0].split("/"));
  }
  return join(ctx.root, ...PRIMARY_MANIFEST_DIR.split("/"));
}

const PROBE_KEYS = {
  "<root>": ["expected_outcome"],
  execution: ["prompt"],
  graders: ["pattern", "input_match", "criteria", "match", "path"],
};

export function textCoversRetirementId(text, id) {
  return new RegExp(`(?:^|[^A-Za-z0-9-])${escapeRegExp(id)}(?:[^A-Za-z0-9-]|$)`).test(text);
}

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

export function caseYamlProbeText(text) {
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

function suiteCaseHaystacks(ctx, suiteRoot) {
  const cases = new Map();
  for (const filePath of ctx.filesIn(suiteRoot)) {
    const parts = relative(suiteRoot, filePath).split(sep);
    if (parts[0] === "results" || parts[0] === "mocks") continue;
    let text;
    if (parts.length === 2 && parts[1] === "case.yaml")
      text = caseYamlProbeText(ctx.read(filePath));
    else if (parts.length === 2 && parts[1] === "prompt.md")
      text = markdownBody(ctx.read(filePath));
    else if (parts.length === 3 && parts[1] === "graders" && parts[2].endsWith(".md")) {
      text = markdownBody(ctx.read(filePath));
    } else continue;
    cases.set(parts[0], [...(cases.get(parts[0]) ?? []), text]);
  }
  return [...cases.values()].map((texts) => texts.join("\n"));
}

function loadRetirementsAtBase(base, failures) {
  if (base.baseSha === null) return null;
  const retirementsAtBase = new Map();
  for (const line of base.diffNameOnly("plugins/*/retirements.yaml")) {
    if (!/^plugins\/[^/]+\/retirements\.yaml$/.test(line)) continue;
    const baseText = base.readBaseFile(line);
    if (baseText === null) continue;
    const { records, errors } = parseRetirementsManifest(baseText);
    if (errors.length > 0) {
      failures.push(
        `${line}: the version at ${base.baseRefLabel} does not parse (${errors[0]}); the append-only check cannot compare against it`,
      );
      continue;
    }
    retirementsAtBase.set(line, records);
  }
  return retirementsAtBase;
}

function checkAppendOnlyAgainstBase({
  manifestPath,
  manifestKey,
  records,
  retirementsAtBase,
  baseRefLabel,
  fail,
}) {
  const baseRecords = retirementsAtBase.get(manifestKey) ?? [];
  const current = new Map(records.filter((r) => r.fields.id).map((r) => [r.fields.id, r.fields]));
  for (const base of baseRecords) {
    const id = base.fields.id;
    if (!id) continue;
    const head = current.get(id);
    if (!head) {
      fail(
        manifestPath,
        `record "${id}" was present at ${baseRefLabel}: records are append-only; demote with \`status: report-only\` instead`,
      );
      continue;
    }
    for (const key of new Set([...Object.keys(base.fields), ...Object.keys(head)])) {
      if (RETIREMENT_MUTABLE_KEYS.includes(key)) continue;
      if (base.fields[key] !== head[key]) {
        fail(
          manifestPath,
          `record "${id}": "${key}" changed since ${baseRefLabel}; records are append-only (only ${RETIREMENT_MUTABLE_KEYS.join(", ")} may change on an existing id)`,
        );
      }
    }
  }
}

function checkEvalCoverage(ctx, plugin, ids, fail) {
  const evalsPath = join(ctx.pluginRoot, plugin, "skills", "setup", "evals", "evals.json");
  const suiteRoot = join(ctx.pluginRoot, plugin, "evals");
  const haystacks = [];
  if (ctx.pluginFileSet.has(evalsPath)) {
    try {
      for (const c of [JSON.parse(ctx.read(evalsPath)).evals ?? []].flat()) {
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
  haystacks.push(...suiteCaseHaystacks(ctx, suiteRoot));
  for (const id of ids) {
    if (!haystacks.some((text) => textCoversRetirementId(text, id))) {
      fail(
        join(ctx.pluginRoot, plugin),
        `no eval covers retirement record "${id}" (looked in ${relative(ctx.root, evalsPath)} and ${relative(ctx.root, suiteRoot)}/<case>/)`,
      );
    }
  }
}

function checkRetirementHelperProvisioning({
  ctx,
  plugin,
  canonicalHelperContent,
  bundledRetirementPlugins,
  fail,
}) {
  const helperCopy = join(ctx.pluginRoot, plugin, "lib", RETIREMENTS_HELPER);
  if (bundledRetirementPlugins?.has(plugin)) {
    return;
  }
  if (ctx.pluginFileSet.has(helperCopy)) {
    if (
      canonicalHelperContent !== null &&
      normalizeRetirementsHelper(ctx.read(helperCopy)) !== canonicalHelperContent
    ) {
      fail(helperCopy, "must remain byte-identical to lib/check-retirements.sh");
    }
    return;
  }
  if (bundledRetirementPlugins !== null) {
    fail(
      primaryManifestTargetPath(ctx),
      `missing bundle entry "lib/${RETIREMENTS_HELPER} plugins/${plugin}/lib/${RETIREMENTS_HELPER}" for plugin shipping retirements.yaml`,
    );
    return;
  }
  fail(helperCopy, "missing; a plugin shipping retirements.yaml must carry the synced helper");
}

function checkSingleRetirementManifest({
  ctx,
  manifestPath,
  retirementsAtBase,
  canonicalHelperContent,
  bundledRetirementPlugins,
  fail,
}) {
  const plugin = ctx.pluginPathParts(manifestPath)[0];
  const { records, errors } = parseRetirementsManifest(ctx.read(manifestPath));
  for (const error of errors) fail(manifestPath, error);
  const ids = validateRetirementRecords({ manifestPath, plugin, records, fail });

  if (retirementsAtBase !== null) {
    const manifestKey = relative(ctx.root, manifestPath).split(sep).join("/");
    checkAppendOnlyAgainstBase({
      manifestPath,
      manifestKey,
      records,
      retirementsAtBase,
      baseRefLabel: ctx.base.baseRefLabel,
      fail,
    });
  }

  checkRetirementHelperProvisioning({
    ctx,
    plugin,
    canonicalHelperContent,
    bundledRetirementPlugins,
    fail,
  });

  const setupSkill = join(ctx.pluginRoot, plugin, "skills", "setup", "SKILL.md");
  if (!ctx.pluginFileSet.has(setupSkill) || !ctx.read(setupSkill).includes(RETIREMENTS_HELPER)) {
    fail(setupSkill, "must reference check-retirements.sh when the plugin ships retirements.yaml");
  }

  checkEvalCoverage(ctx, plugin, ids, fail);
  return plugin;
}

function checkBundledOrphanRetirementHelpers(
  ctx,
  pluginsWithRetirements,
  bundledRetirementPlugins,
  fail,
) {
  if (bundledRetirementPlugins === null) return;
  for (const plugin of bundledRetirementPlugins) {
    if (plugin === "harness-config" || pluginsWithRetirements.has(plugin)) continue;
    fail(
      primaryManifestTargetPath(ctx),
      `bundles lib/${RETIREMENTS_HELPER} into plugins/${plugin}/lib/${RETIREMENTS_HELPER} but the plugin ships no retirements.yaml`,
    );
  }
}

function checkOrphanRetirementHelpers(ctx, pluginsWithRetirements, bundledRetirementPlugins, fail) {
  for (const filePath of ctx.pluginFiles) {
    const parts = ctx.pluginPathParts(filePath);
    const plugin = parts[0];
    if (plugin === "harness-config" || pluginsWithRetirements.has(plugin)) continue;
    const rest = parts.slice(1).join("/");
    if (rest === `lib/${RETIREMENTS_HELPER}`) {
      fail(
        filePath,
        "lib/check-retirements.sh is carried but the plugin ships no retirements.yaml",
      );
    } else if (
      rest === "skills/setup/SKILL.md" &&
      ctx.read(filePath).includes(RETIREMENTS_HELPER)
    ) {
      fail(filePath, "references check-retirements.sh but the plugin ships no retirements.yaml");
    }
  }
  checkBundledOrphanRetirementHelpers(ctx, pluginsWithRetirements, bundledRetirementPlugins, fail);
}

function resolveCanonicalRetirementsHelper(ctx, fail) {
  const canonicalLibHelper = join(ctx.root, "lib", RETIREMENTS_HELPER);
  const legacyCanonicalHelper = join(ctx.pluginRoot, "harness-config", "lib", RETIREMENTS_HELPER);
  const canonicalPath = existsSync(canonicalLibHelper) ? canonicalLibHelper : legacyCanonicalHelper;
  const content = existsSync(canonicalPath)
    ? normalizeRetirementsHelper(ctx.read(canonicalPath))
    : null;
  if (ctx.retirementManifests.length > 0 && content === null) {
    fail(
      canonicalLibHelper,
      "missing; it is the canonical helper every plugin shipping retirements.yaml bundles",
    );
  }
  return content;
}

function tryLoadBundledRetirementPlugins(ctx) {
  try {
    return loadBundledRetirementPlugins(ctx);
  } catch {
    return null;
  }
}

export function checkRetirements(ctx) {
  const result = emptyResult();
  result.notices.push(...ctx.base.notices);
  result.failures.push(...ctx.base.failures);
  const fail = (filePath, message) => result.failures.push(ctx.formatPath(filePath, message));

  const retirementsAtBase = loadRetirementsAtBase(ctx.base, result.failures);
  const canonicalHelperContent = resolveCanonicalRetirementsHelper(ctx, fail);
  const bundledRetirementPlugins = tryLoadBundledRetirementPlugins(ctx);

  const pluginsWithRetirements = new Set();
  for (const manifestPath of ctx.retirementManifests) {
    pluginsWithRetirements.add(
      checkSingleRetirementManifest({
        ctx,
        manifestPath,
        retirementsAtBase,
        canonicalHelperContent,
        bundledRetirementPlugins,
        fail,
      }),
    );
  }

  if (retirementsAtBase !== null) {
    for (const manifestKey of retirementsAtBase.keys()) {
      if (!existsSync(join(ctx.root, ...manifestKey.split("/")))) {
        result.failures.push(
          `${manifestKey}: was present at ${ctx.base.baseRefLabel}: records are append-only; demote with \`status: report-only\` instead`,
        );
      }
    }
  }

  checkOrphanRetirementHelpers(ctx, pluginsWithRetirements, bundledRetirementPlugins, fail);
  return result;
}
