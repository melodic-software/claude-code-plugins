import { existsSync } from "node:fs";
import { join } from "node:path";

import {
  afterFrontmatter,
  disablesModelInvocation,
  emptyResult,
  frontmatterOf,
} from "./context.mjs";

const OWNERS_OF_ONLY_AN_OPTIONAL_POLICY_FILE = new Map([
  ["disk-hygiene", "`disk-hygiene.yaml` is optional"],
]);

const LIFECYCLE_PLUGINS = Object.freeze(["discovery", "planning", "implementation"]);

const LIFECYCLE_PROTOCOL_PLUGINS = Object.freeze([
  "discovery",
  "planning",
  "implementation",
  "verification",
  "overengineering",
  "instruction-placement",
]);

function readTrackedConfigOwners(ctx, fail) {
  const configCascadeRegistry = join(ctx.root, "lib", "references", "config-cascade.md");

  if (!existsSync(configCascadeRegistry)) {
    fail(
      configCascadeRegistry,
      "the consumer-config registry is required to validate the check-only carve-out",
    );
    return null;
  }
  const lines = ctx.read(configCascadeRegistry).split(/\r?\n/);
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

function claimsUserConfigSurface(body) {
  const withoutNegation = body.replace(/\b(?:no|not|without|never)\s+`?userConfig`?/gi, "");
  return /\buserConfig\b/.test(withoutNegation);
}

function declaresUserConfig(ctx, plugin) {
  const manifest = join(ctx.pluginRoot, plugin, ".claude-plugin", "plugin.json");
  if (!existsSync(manifest)) return false;
  const userConfig = JSON.parse(ctx.read(manifest)).userConfig;
  return (
    typeof userConfig === "object" && userConfig !== null && Object.keys(userConfig).length > 0
  );
}

function validateCheckOnlyCarveOut(ctx, filePath, body, trackedConfigOwners, fail) {
  const plugin = ctx.pluginPathParts(filePath)[0];
  if (!/check-only/i.test(body)) {
    fail(
      filePath,
      "a setup skill offering no apply must declare the check-only carve-out it relies on",
    );
  }
  const optionalPolicy = OWNERS_OF_ONLY_AN_OPTIONAL_POLICY_FILE.get(plugin);
  if (trackedConfigOwners?.has(plugin) && !(optionalPolicy && body.includes(optionalPolicy))) {
    fail(
      filePath,
      'the check-only carve-out is unavailable here: this plugin owns the tracked consumer config registered in lib/references/config-cascade.md, and "A plugin with even one writable owned artifact takes the narrow-write shape instead"',
    );
  }
  if (claimsUserConfigSurface(body) && !declaresUserConfig(ctx, plugin)) {
    fail(
      filePath,
      "a check-only skill that names the userConfig surface requires the plugin manifest to declare userConfig, and this one declares none",
    );
  }
}

function validateSetupSkill(ctx, filePath, trackedConfigOwners, fail) {
  const content = ctx.read(filePath);
  const frontmatter = frontmatterOf(content) ?? "";
  if (!disablesModelInvocation(frontmatter)) {
    fail(filePath, "setup skills must set disable-model-invocation: true");
  }
  if (!/^argument-hint:\s*"[[<]check[|\]>]/m.test(frontmatter)) {
    fail(
      filePath,
      'setup skills must declare check as the leading action in argument-hint ("[check|apply] ...", "<check|apply> ...", or "[check] ...") (scripts/plugin-contracts/argument-hint.mjs)',
    );
  }
  const body = afterFrontmatter(content);
  if (!/`check`/.test(body)) {
    fail(filePath, "setup skills must document the read-only check action");
  }
  if (!/`apply`/.test(body) && !/check-only/i.test(body)) {
    fail(
      filePath,
      "setup skills must document apply, or declare the check-only carve-out and the surface qualifying it",
    );
  }

  const offersApply = /^argument-hint:\s*"[^"]*\bapply\b/m.test(frontmatter);
  if (offersApply && !/`apply`/.test(body)) {
    fail(
      filePath,
      "a setup skill advertising apply in argument-hint must document the apply action",
    );
  }
  if (!offersApply) {
    validateCheckOnlyCarveOut(ctx, filePath, body, trackedConfigOwners, fail);
  }
}

const PACKAGE_NAME = /@[\w-]+\/[\w-]+(?:\.[\w-]+)*/g;

function readWithoutShippedPackages(ctx) {
  const shipped = new Set(
    ctx.pluginFiles
      .filter(
        (filePath) => /[\\/]package\.json$/.test(filePath) && !/[\\/]evals[\\/]/.test(filePath),
      )
      .map((filePath) => JSON.parse(ctx.read(filePath)).name),
  );
  return (filePath) =>
    ctx.read(filePath).replace(PACKAGE_NAME, (name) => (shipped.has(name) ? "" : name));
}

function checkSetupAndOrgTokens(ctx, fail) {
  const readContent = readWithoutShippedPackages(ctx);
  const setupContractFiles = ctx.pluginFiles.filter(
    (filePath) => /[\\/]skills[\\/]setup[\\/]/.test(filePath) && /\.(?:md|json)$/.test(filePath),
  );
  for (const filePath of setupContractFiles) {
    const content = readContent(filePath);
    if (/pluginConfigs\s*\[\s*["'][^"']+@/i.test(content)) {
      fail(filePath, "must not write marketplace-qualified pluginConfigs keys");
    }
    if (ctx.orgTokens.setup?.test(content)) {
      fail(filePath, "must not bind setup behavior to a marketplace name");
    }
  }

  const orgAgnosticMarkdownFiles = [
    ...ctx.pluginFiles.filter((p) => {
      if (!p.endsWith(".md")) return false;
      const section = ctx.pluginPathParts(p)[1];
      return section === "skills" || section === "reference";
    }),
    ...ctx.libReferenceFiles,
  ];
  for (const filePath of orgAgnosticMarkdownFiles) {
    const content = readContent(filePath);
    if (ctx.orgTokens.fleetId?.test(content)) {
      fail(
        filePath,
        "reusable skill and reference content must not require publisher-specific runtime identifiers",
      );
    }
    if (ctx.orgTokens.fleetKey?.test(content)) {
      fail(
        filePath,
        "reusable skill and reference content must not introduce publisher-prefixed configuration",
      );
    }
  }
}

function checkHooksAndSchemas(ctx, fail) {
  for (const filePath of ctx.pluginFiles.filter(
    (p) => /[\\/]hooks[\\/].*\.sh$/.test(p) && !p.endsWith(".test.sh"),
  )) {
    const content = ctx.read(filePath);
    if (/^\s*npx(?:\s|$)|^\s*[A-Z_][A-Z0-9_]*=\(\s*npx\b/m.test(content)) {
      fail(filePath, "hooks must not invoke npx or download tools at runtime");
    }
  }

  for (const filePath of ctx.pluginFiles.filter((p) => p.endsWith(".schema.json"))) {
    if (/melodic\.local/i.test(ctx.read(filePath))) {
      fail(filePath, "schema identifiers must use a neutral absolute URI");
    }
  }
}

function checkLifecycleNotesDir(ctx, fail) {
  for (const plugin of LIFECYCLE_PLUGINS) {
    const manifest = join(ctx.pluginRoot, plugin, ".claude-plugin", "plugin.json");
    if (ctx.pluginFileSet.has(manifest) && /"notes_dir"\s*:/.test(ctx.read(manifest))) {
      fail(manifest, "shared project artifact locations cannot use personal userConfig");
    }
    for (const filePath of ctx.filesIn(join(ctx.pluginRoot, plugin, "skills"))) {
      if (filePath.endsWith(".md") && /\$\{user_config\.notes_dir\}/.test(ctx.read(filePath))) {
        fail(filePath, "lifecycle skills must use the shared repository artifact protocol");
      }
    }
  }
}

function checkLifecycleProtocol(ctx, fail, failures) {
  checkLifecycleNotesDir(ctx, fail);

  const canonicalLifecycleProtocol = join(ctx.root, "docs", "plugin-artifact-protocol.md");
  const canonicalLifecycleContent = existsSync(canonicalLifecycleProtocol)
    ? ctx.read(canonicalLifecycleProtocol)
    : null;
  if (canonicalLifecycleContent === null) {
    failures.push("docs/plugin-artifact-protocol.md: shared lifecycle protocol is required");
  }

  for (const plugin of LIFECYCLE_PROTOCOL_PLUGINS) {
    const copyPath = join(ctx.pluginRoot, plugin, "reference", "artifact-protocol.md");
    if (!existsSync(copyPath)) {
      fail(copyPath, "every lifecycle plugin must ship the canonical artifact protocol");
      continue;
    }
    if (canonicalLifecycleContent !== null && ctx.read(copyPath) !== canonicalLifecycleContent) {
      fail(copyPath, "must remain byte-identical to docs/plugin-artifact-protocol.md");
    }
  }
}

export function checkSetupAndHygiene(ctx) {
  const result = emptyResult();
  const fail = (filePath, message) => result.failures.push(ctx.formatPath(filePath, message));

  const trackedConfigOwners = readTrackedConfigOwners(ctx, fail);
  for (const filePath of ctx.setupSkills) {
    validateSetupSkill(ctx, filePath, trackedConfigOwners, fail);
  }
  checkSetupAndOrgTokens(ctx, fail);
  checkHooksAndSchemas(ctx, fail);
  checkLifecycleProtocol(ctx, fail, result.failures);

  return result;
}
