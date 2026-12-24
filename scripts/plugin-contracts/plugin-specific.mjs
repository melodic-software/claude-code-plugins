import { existsSync, statSync } from "node:fs";
import { join, relative, sep } from "node:path";

import { emptyResult } from "./context.mjs";

const AUTOMATED_X_TOKENS =
  /--refresh-following|--grok-preload|following-list\.json|chrome-extract|per-profile-runner|grok-capture|mcp__claude-in-chrome/i;

const AI_BRIEFING_SETUP_MARKERS = Object.freeze([
  "mktemp -d",
  "npm ci",
  "playwright install --with-deps --only-shell chromium",
  "chromium.launch()",
]);

// Each skill's prose acts on the option's value, which the model sees only where the body renders
// it (https://code.claude.com/docs/en/plugins/manifest-reference#reference-a-saved-value).
const OPTIONS_NAMED_IN_PROSE = Object.freeze([
  ["evals", "methodology", "split_policy"],
  ["work-items", "attend-queue", "lane_app_slug"],
  ["work-items", "triage", "lane_app_slug"],
  ["work-items", "work-loop", "lane_app_slug"],
]);

const AUTONOMY_VENDOR_TOKENS =
  /github|gitlab|bitbucket|slack|anthropic|claude|openai|copilot|cursor|devin/i;

function checkAiBriefingLegacy(ctx, aiBriefingRoot, fail) {
  const legacyScriptsPath = join(aiBriefingRoot, "skills", "generate", "scripts");
  const legacyScriptsExtras = ctx
    .filesIn(legacyScriptsPath)
    .filter((filePath) => relative(legacyScriptsPath, filePath) !== "run-tests.sh");
  if (legacyScriptsExtras.length > 0) {
    fail(
      legacyScriptsPath,
      "legacy automated-X collectors must not be shipped (only the run-tests.sh entry facade may live here)",
    );
  }
  const legacySeedPath = join(aiBriefingRoot, "skills", "generate", "seed");
  if (ctx.filesIn(legacySeedPath).length > 0) {
    fail(legacySeedPath, "legacy automated-X collectors must not be shipped");
  }
  for (const filePath of ctx
    .filesIn(aiBriefingRoot)
    .filter((p) => /\.(?:js|json|md|sh)$/.test(p))) {
    if (AUTOMATED_X_TOKENS.test(ctx.read(filePath))) {
      fail(filePath, "must not expose or retain legacy automated-X collection paths");
    }
  }
}

function checkProseRenderedOptions(ctx, fail) {
  for (const [plugin, skill, key] of OPTIONS_NAMED_IN_PROSE) {
    const body = join(ctx.pluginRoot, plugin, "skills", skill, "SKILL.md");
    if (!existsSync(body)) continue;
    const content = ctx.read(body);
    if (!content.includes(`\${user_config.${key}}`)) {
      fail(body, `must render ${key} in skill content`);
    } else if (!content.replace(/\s+/g, " ").includes("still showing `${`")) {
      fail(body, `must say that an empty ${key}, or one still showing \`\${\`, is unset`);
    }
  }
}

function checkAiBriefingBuildLibs(ctx, aiBriefingBuildRoot, fail) {
  const aiBriefingPaths = join(aiBriefingBuildRoot, "lib", "paths.js");
  if (existsSync(aiBriefingPaths)) {
    const content = ctx.read(aiBriefingPaths);
    if (
      !/validateProfileName/.test(content) ||
      !/lowercase-kebab/.test(content) ||
      !/com\[1-9\]/i.test(content)
    ) {
      fail(
        aiBriefingPaths,
        "must enforce portable profile slugs before joining state or project paths",
      );
    }
  }

  const aiBriefingBrandOverlay = join(aiBriefingBuildRoot, "lib", "brand-overlay.js");
  if (existsSync(aiBriefingBrandOverlay)) {
    const content = ctx.read(aiBriefingBrandOverlay);
    if (
      !content.includes('"brand.json"') ||
      !content.includes("realpathSync") ||
      !content.includes(".strict()")
    ) {
      fail(
        aiBriefingBrandOverlay,
        "must load schema-validated brand.json and confine logo real paths",
      );
    }
    if (
      /data:text\/javascript|import\s*\(\s*(?:dataUrl|overlayPath|legacyOverlayPath)\s*\)/.test(
        content,
      )
    ) {
      fail(aiBriefingBrandOverlay, "must not execute consumer-controlled brand configuration");
    }
  }
}

function checkAiBriefingBuild(ctx, aiBriefingRoot, fail) {
  const aiBriefingSetup = join(aiBriefingRoot, "skills", "setup", "SKILL.md");
  if (existsSync(aiBriefingSetup)) {
    const content = ctx.read(aiBriefingSetup);
    for (const marker of AI_BRIEFING_SETUP_MARKERS) {
      if (!content.includes(marker)) {
        fail(aiBriefingSetup, `transactional build setup must include ${marker}`);
      }
    }
  }

  const aiBriefingBuildRoot = join(aiBriefingRoot, "skills", "generate", "output", "build");
  for (const filePath of ctx.filesIn(aiBriefingBuildRoot).filter((p) => p.endsWith(".js"))) {
    if (
      /fonts\.googleapis|fonts\.gstatic|cdn\.jsdelivr\.net|simple-icons@latest|networkidle/i.test(
        ctx.read(filePath),
      )
    ) {
      fail(
        filePath,
        "deterministic local rendering must not depend on remote assets or networkidle",
      );
    }
  }

  checkAiBriefingBuildLibs(ctx, aiBriefingBuildRoot, fail);
}

export function checkAiBriefingAndProseOptions(ctx) {
  const result = emptyResult();
  const fail = (filePath, message) => result.failures.push(ctx.formatPath(filePath, message));
  const aiBriefingRoot = join(ctx.pluginRoot, "ai-briefing");

  checkAiBriefingLegacy(ctx, aiBriefingRoot, fail);

  const aiBriefingSkill = join(aiBriefingRoot, "skills", "generate", "SKILL.md");
  if (existsSync(aiBriefingSkill)) {
    const content = ctx.read(aiBriefingSkill);
    if (!content.includes("${user_config.active_profile}")) {
      fail(aiBriefingSkill, "must render active_profile in skill content");
    }
    if (!/AI_BRIEFING_PROFILE=["']?\$PROFILE/.test(content)) {
      fail(aiBriefingSkill, "must explicitly pass the resolved profile to build subprocesses");
    }
  }

  checkProseRenderedOptions(ctx, fail);
  checkAiBriefingBuild(ctx, aiBriefingRoot, fail);
  return result;
}

export function checkAutonomyPlugin(ctx) {
  const result = emptyResult();
  const fail = (filePath, message) => result.failures.push(ctx.formatPath(filePath, message));

  const autonomyRoot = join(ctx.pluginRoot, "autonomy");
  if (!existsSync(autonomyRoot)) return result;

  const fleetTokens = ctx.orgTokens.autonomy;
  const autonomyReference = join(autonomyRoot, "reference") + sep;
  const autonomyFragments = ctx.filesUnder(join(ctx.root, ".changes", "autonomy"));
  for (const filePath of [...ctx.filesIn(autonomyRoot), ...autonomyFragments]) {
    let content = ctx.read(filePath);
    if (filePath.endsWith(`${sep}.claude-plugin${sep}plugin.json`)) {
      const manifest = JSON.parse(content);
      delete manifest.author;
      content = JSON.stringify(manifest);
    }
    if (fleetTokens?.test(content)) {
      fail(
        filePath,
        "autonomy plugin must not name the org or fleet repos (binding-seam owns instances)",
      );
    }
    if (filePath.startsWith(autonomyReference) && AUTONOMY_VENDOR_TOKENS.test(content)) {
      fail(filePath, "autonomy reference/ contracts must use surface classes, never vendor names");
    }
  }

  return result;
}

export function checkGithubPlugin(ctx) {
  const result = emptyResult();
  const fail = (filePath, message) => result.failures.push(ctx.formatPath(filePath, message));

  const githubPlugin = join(ctx.pluginRoot, "github");
  const githubTest = join(githubPlugin, "github.test.sh");
  if (!existsSync(githubPlugin) || !statSync(githubPlugin).isDirectory()) return result;

  if (!existsSync(githubTest)) {
    fail(
      githubPlugin,
      "github.test.sh is missing; keep the agnostic-conformance grep aligned with scripts/org-agnosticism-tokens.txt class github",
    );
  } else if (ctx.orgTokens.github) {
    const source = ctx.read(githubTest);
    const found = source.match(/grep -riEn "([^"]+)" "\$PLUGIN_DIR" --include='\*\.md'/);
    const expected = ctx.orgTokens.github.source;
    if (!found) {
      fail(
        githubTest,
        "agnostic-conformance grep not found; keep it aligned with scripts/org-agnosticism-tokens.txt class github",
      );
    } else if (found[1] !== expected) {
      fail(
        githubTest,
        `agnostic-conformance regex drifted from scripts/org-agnosticism-tokens.txt class github (file has ${found[1]}; tokens file has ${expected})`,
      );
    }
  }

  return result;
}
