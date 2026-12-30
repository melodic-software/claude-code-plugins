#!/usr/bin/env node

import { existsSync, realpathSync } from "node:fs";
import process from "node:process";
import { fileURLToPath } from "node:url";

import { checkAgentsAndReturnContract } from "./plugin-contracts/agents-and-return-contract.mjs";
import { checkArgumentHints } from "./plugin-contracts/argument-hint.mjs";
import { checkBundleHygiene } from "./plugin-contracts/bundle-hygiene.mjs";
import { createContext, emptyResult, mergeResult } from "./plugin-contracts/context.mjs";
import {
  checkDocsAnchors,
  scanDocsAnchors,
  tightenDocsAnchorBaselineFiles,
} from "./plugin-contracts/docs-anchors.mjs";
import { checkHookEnablementAndKeying } from "./plugin-contracts/hook-enablement-and-keying.mjs";
import {
  checkManifestDefaultsAndCatalog,
  checkManifestPlatformRules,
} from "./plugin-contracts/manifests-and-catalog.mjs";
import { checkOptionNaming } from "./plugin-contracts/option-naming.mjs";
import { checkOptionUsage } from "./plugin-contracts/option-usage.mjs";
import {
  checkAiBriefingAndProseOptions,
  checkAutonomyPlugin,
  checkGithubPlugin,
} from "./plugin-contracts/plugin-specific.mjs";
import { checkRetirements } from "./plugin-contracts/retirements.mjs";
import { checkSetupAndHygiene } from "./plugin-contracts/setup-and-hygiene.mjs";
import { checkSkillDescriptions } from "./plugin-contracts/skill-descriptions.mjs";

const print = (line) => process.stdout.write(`${line}\n`);

const RULES = Object.freeze([
  checkSetupAndHygiene,
  checkAiBriefingAndProseOptions,
  checkAutonomyPlugin,
  checkManifestDefaultsAndCatalog,
  checkGithubPlugin,
  checkRetirements,
  checkAgentsAndReturnContract,
  checkArgumentHints,
  checkOptionNaming,
  checkOptionUsage,
  checkHookEnablementAndKeying,
  checkManifestPlatformRules,
  checkSkillDescriptions,
  checkBundleHygiene,
]);

export function runValidation({
  root = process.cwd(),
  env = process.env,
  strictStale = false,
  tightenDocsAnchorBaseline = false,
  gitText,
} = {}) {
  const ctx = createContext({
    root,
    env,
    strictStale,
    tightenDocsAnchorBaseline,
    gitText,
  });
  const result = emptyResult();
  result.failures.push(...ctx.initFailures);

  for (const rule of RULES) {
    mergeResult(result, rule(ctx));
  }

  const docsScan = scanDocsAnchors(ctx);
  if (tightenDocsAnchorBaseline) {
    return {
      ctx,
      result,
      tighten: tightenDocsAnchorBaselineFiles(docsScan),
    };
  }

  mergeResult(result, checkDocsAnchors(ctx, docsScan));
  return { ctx, result, tighten: null };
}

export function main(argv = process.argv.slice(2)) {
  const cliArgs = new Set(argv);
  const strictStale = cliArgs.has("--strict-stale");
  const tightenDocsAnchorBaseline =
    cliArgs.has("--tighten-docs-anchor-baseline") || cliArgs.has("--tighten-baseline");

  const { ctx, result, tighten } = runValidation({
    root: process.cwd(),
    env: process.env,
    strictStale,
    tightenDocsAnchorBaseline,
  });

  for (const notice of result.notices) print(notice);

  if (tighten) {
    if (!tighten.ok) {
      console.error("Cannot tighten docs-anchor baseline with structural errors:");
      for (const err of tighten.errors) console.error(`- ${err}`);
      return 1;
    }
    print(tighten.message);
    return 0;
  }

  for (const warning of result.warnings) console.error(`warning: ${warning}`);
  for (const advisory of result.advisories) console.error(`advisory: ${advisory}`);

  if (result.failures.length > 0) {
    console.error("Plugin contract validation failed:");
    for (const failure of result.failures) console.error(`- ${failure}`);
    return 1;
  }

  print(
    `Plugin contracts validated: ${ctx.setupSkills.length} setup skills, ${ctx.retirementManifests.length} retirement manifests, and ${ctx.pluginFiles.length} plugin files checked.`,
  );
  return 0;
}

const self = realpathSync(fileURLToPath(import.meta.url));
if (process.argv[1] && existsSync(process.argv[1]) && realpathSync(process.argv[1]) === self) {
  process.exit(main(process.argv.slice(2)));
}
