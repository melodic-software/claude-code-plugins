#!/usr/bin/env node
import { existsSync as _existsSync } from "node:fs";
import { dirname as _dirname, join as _join } from "node:path";
import { fileURLToPath as _fileURLToPath, pathToFileURL as _pathToFileURL } from "node:url";

function _findPluginRoot(fromUrl) {
  let dir = _dirname(_fileURLToPath(fromUrl));
  while (!_existsSync(_join(dir, ".claude-plugin", "plugin.json"))) {
    const parent = _dirname(dir);
    if (parent === dir) throw new Error(`Could not locate plugin root from ${fromUrl}`);
    dir = parent;
  }
  return dir;
}
const _PLUGIN_ROOT = _findPluginRoot(import.meta.url);
const _pluginPath = (rel) => _join(_PLUGIN_ROOT, rel);
const _pluginUrl = (rel) => _pathToFileURL(_pluginPath(rel));
import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { effectiveVisibility, prFromFacts } from "./repo-visibility.mjs";
const { SECRET_PATTERNS, findSecret, publishGate: sharedGate } = await import(_pluginUrl("lib/publish-gate.mjs").href);
const { findRoot, gateExplicit, resolveMedium: resolveViewMedium } = await import(_pluginUrl("lib/view-settings.mjs").href);
const { mediumOf, reportLines } = await import(_pluginUrl("lib/view-registry.mjs").href);

const { POLICIES, LEVELS, addSetting, isSha, decide, resolveDigestConfig } = await import(_pluginUrl("lib/review-digest.mjs").href);

const { DEFAULTS, CONFIG_PATHS, MAX_RISK_PATHS, MAX_GLOB_LENGTH, parseYamlLayer, globMatcher } = await import(_pluginUrl("lib/review-digest.mjs").href);
export { DEFAULTS, CONFIG_PATHS, MAX_RISK_PATHS, MAX_GLOB_LENGTH, parseYamlLayer, resolveDigestConfig, globMatcher, decide };
/**
 * Where the digest goes, by the shared medium resolver: `option` is this plugin's `medium` option,
 * and the team file is read from the base commit only, never the working tree. `explicit` is what
 * the publish gate's `--explicit` takes: true only when the reader chose the medium, never for the
 * plugin's own default. `where` and `publishes` come from the medium registry, so the skill names
 * the destination without listing medium values itself.
 */
export function resolveMedium(option, baseOid) {
  const teamRef = isSha(baseOid) ? baseOid : "";
  const resolution = resolveViewMedium(
    { producer: "review:explain-change", userConfig: option, projectRoot: findRoot(), teamRef },
    { dataDir: process.env.CLAUDE_PLUGIN_DATA || null },
  );
  const entry = mediumOf(resolution.medium);
  return {
    value: resolution.medium,
    source: resolution.decidedBy,
    explicit: gateExplicit(resolution),
    where: entry?.reportName ?? null,
    publishes: Boolean(entry?.publishes),
    report: reportLines(resolution),
  };
}

export { SECRET_PATTERNS, findSecret };

/**
 * Where an `artifact` page actually goes, by the shared publish gate. A pull
 * request always has a repository, so `NONE` counts as not PUBLIC here.
 * @param {{explicit: boolean, visibility: string, diff: string}} input
 */
export function publishGate({ explicit, visibility, diff }) {
  const known = visibility === "NONE" ? "UNKNOWN" : visibility;
  return sharedGate({ explicit, visibility: known, text: diff, subject: "diff" });
}

function gateMain(argv) {
  let facts = null;
  let explicit = false;
  const extraRepos = [];
  for (let i = 0; i < argv.length; i += 1) {
    const a = argv[i];
    const next = argv[i + 1];
    if (a === "--facts" && next && !next.startsWith("--")) [facts, i] = [next, i + 1];
    else if (a === "--explicit") explicit = true;
    else if (a === "--source-repo" && next && !next.startsWith("--")) {
      extraRepos.push(next);
      i += 1;
    } else {
      facts = null;
      break;
    }
  }
  if (!facts) {
    process.stderr.write("usage: digest-policy.mjs --publish-gate --facts <facts.json> [--explicit] [--source-repo <owner/repo>]... < diff\n");
    return 2;
  }
  const diff = readFileSync(0, "utf8");
  const target = prFromFacts(facts);
  const visibility = effectiveVisibility(target, facts, { extraRepos });
  const result = publishGate({ explicit, visibility, diff });
  process.stdout.write(`${JSON.stringify(result, null, 2)}\n`);
  return 0;
}

function parseArgs(argv) {
  const opts = { policy: null, event: "review", blastRadius: "", requested: false, option: null, settings: {} };
  for (let i = 0; i < argv.length; i += 1) {
    const [flag, next] = [argv[i], argv[i + 1]];
    if (flag === "--requested") opts.requested = true;
    else if (flag === "--setting" && addSetting(opts.settings, next)) i += 1;
    else if (flag === "--policy" && POLICIES.includes(next)) [opts.policy, i] = [next, i + 1];
    else if (flag === "--event" && ["ready", "review"].includes(next)) [opts.event, i] = [next, i + 1];
    else if (flag === "--option" && next !== undefined) [opts.option, i] = [next, i + 1];
    else if (flag === "--blast-radius" && LEVELS.includes(next?.toUpperCase())) [opts.blastRadius, i] = [next.toUpperCase(), i + 1];
    else return null;
  }
  return opts;
}

function main(argv) {
  if (argv[0] === "--publish-gate") return gateMain(argv.slice(1));
  const opts = parseArgs(argv);
  if (!opts) {
    process.stderr.write(
      "usage: digest-policy.mjs [--event ready|review] [--blast-radius LOW|MEDIUM|HIGH|CRITICAL] [--policy off|offer|always] [--requested] [--option <medium>] [--setting <digest option>=<value> ...] < facts.json\n",
    );
    return 2;
  }
  let facts;
  try {
    facts = JSON.parse(readFileSync(0, "utf8"));
  } catch (error) {
    process.stderr.write(`digest-policy: facts are not JSON (${error.message})\n`);
    return 2;
  }
  if (!facts || typeof facts !== "object" || Array.isArray(facts)) {
    process.stderr.write("digest-policy: facts must be a JSON object\n");
    return 2;
  }
  const { config, warnings } = resolveDigestConfig(facts.baseRefOid, opts.settings);
  const policy = opts.policy ? { value: opts.policy, source: "argument" } : config.digest_policy;
  const result = decide(facts, { ...opts, policy: policy.value }, config);
  const medium = resolveMedium(opts.option, facts.baseRefOid);
  process.stdout.write(
    `${JSON.stringify({ ...result, policy, event: opts.event, requested: opts.requested, medium, config, warnings }, null, 2)}\n`,
  );
  return 0;
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  process.exitCode = main(process.argv.slice(2));
}
