#!/usr/bin/env node
import { spawnSync } from "node:child_process";
import { existsSync, readFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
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
const pluginUrl = (rel) => pathToFileURL(join(PLUGIN_ROOT, rel));

const { findMachine, findSecret } = await import(pluginUrl("lib/publish-gate.mjs").href);
const { validateView } = await import(pluginUrl("lib/view-builder.mjs").href);
import { VISIBILITY_RANK, effectiveVisibility, lookupVisibility, prFromFacts } from "./repo-visibility.mjs";

const VALID_TYPES = new Set(["generic", "embedded_html"]);
const SHA_RE = /^[0-9a-f]{7,40}$/i;
const DEFAULT_NAME = "pr-change-explainer";

function dataStrings(html) {
  const block = /<script type="application\/json" id="rv-data">([\s\S]*?)<\/script>/.exec(html);
  const out = [];
  const walk = (value) => {
    if (typeof value === "string") out.push(value);
    else if (value && typeof value === "object") Object.values(value).forEach(walk);
  };
  try {
    walk(JSON.parse(block?.[1] ?? "null"));
  } catch {
  }
  return out;
}

function defaultExecGh(args, env) {
  return spawnSync("gh", args, { encoding: "utf8", env, stdio: ["ignore", "pipe", "pipe"] });
}

function readCommitFromFacts(factsPath) {
  if (!factsPath) return "";
  try {
    const head = JSON.parse(readFileSync(factsPath, "utf8"))?.headRefOid;
    return typeof head === "string" && SHA_RE.test(head) ? head : "";
  } catch {
    return "";
  }
}

function repoFlagValue(host, repo) {
  return host && host.toLowerCase() !== "github.com" ? `${host.toLowerCase()}/${repo}` : repo;
}

/** @returns {{exit: number, result: object}} */
export function publishPrArtifact({
  page,
  host = "github.com",
  repo,
  pr,
  commit = "",
  name = DEFAULT_NAME,
  type = "",
  factsPath = null,
  extraRepos = [],
  lookup = lookupVisibility,
  env = process.env,
  execGh = defaultExecGh,
}) {
  if (env.GH_ARTIFACTS_DISABLED === "true") {
    return { exit: 0, result: { medium: "file", reason: "GH_ARTIFACTS_DISABLED=true" } };
  }
  if (type && !VALID_TYPES.has(type)) {
    return { exit: 2, result: { medium: "file", reason: `unsupported --type '${type}' (expected generic or embedded_html)` } };
  }
  if (commit && !SHA_RE.test(commit)) {
    return { exit: 2, result: { medium: "file", reason: `invalid --commit '${commit}'` } };
  }
  const content = readFileSync(page, "utf8");
  const isHtml = type === "embedded_html" || (!type && /\.html?$/i.test(page));
  if (isHtml && (!validateView(content).ok || /connect-src http:\/\/127\.0\.0\.1:\d{1,5}"/.test(content))) {
    return { exit: 2, result: { medium: "file", reason: "not a self-contained page built for publishing" } };
  }
  const scanText = isHtml ? [content, ...dataStrings(content)].join("\n") : content;
  const secret = findSecret(scanText);
  if (secret) {
    return {
      exit: 4,
      result: { medium: "file", reason: `page line ${secret[1]} looks like a ${secret[0]}; PR Artifact publish is refused` },
    };
  }

  const cache = new Map();
  const cachedLookup = (h, r) => {
    const key = `${String(h).toLowerCase()}/${String(r).toLowerCase()}`;
    if (!cache.has(key)) cache.set(key, lookup(h, r));
    return cache.get(key);
  };
  const rank = (vis) => VISIBILITY_RANK[vis] ?? VISIBILITY_RANK.UNKNOWN;
  const prVisibility = cachedLookup(host, repo);
  const visibility = effectiveVisibility({ host, repo, pr }, factsPath, { extraRepos, lookup: cachedLookup });
  if (prVisibility === "UNKNOWN" || visibility === "UNKNOWN") {
    return { exit: 4, result: { medium: "file", reason: "repository or source visibility could not be verified; PR Artifact publish is refused" } };
  }
  if (rank(visibility) > rank(prVisibility)) {
    return {
      exit: 4,
      result: { medium: "file", reason: `the page draws on a ${visibility} source but the pull request's repository is ${prVisibility}; PR Artifact publish is refused` },
    };
  }
  if (prVisibility === "PUBLIC") {
    const machine = findMachine(scanText);
    if (machine) {
      return { exit: 4, result: { medium: "file", reason: `page line ${machine[1]} names a ${machine[0]}; PR Artifact publish to a public repository is refused` } };
    }
  }

  const extList = execGh(["extension", "list"], env);
  if (extList.error || extList.status !== 0 || !/(^|\s)github\/gh-pr-artifact(\s|$)/m.test(extList.stdout ?? "")) {
    return { exit: 0, result: { medium: "file", reason: "github/gh-pr-artifact extension not installed" } };
  }

  const effectiveType = type || (isHtml ? "embedded_html" : "generic");
  const args = [
    "pr-artifact",
    "publish",
    String(pr),
    "-R",
    repoFlagValue(host, repo),
    "--name",
    name,
    "--body-file",
    page,
    "--type",
    effectiveType,
  ];
  if (commit) args.push("--commit", commit);

  const run = execGh(args, env);
  if (run.error || run.status !== 0) {
    const detail = (run.stderr || run.error?.message || `exit ${run.status}`).trim().split("\n")[0];
    return { exit: 0, result: { medium: "file", reason: `gh pr-artifact publish unavailable: ${detail}` } };
  }
  return {
    exit: 0,
    result: { medium: "pr-artifact", repo: repoFlagValue(host, repo), pr: String(pr), name, type: effectiveType, commit },
  };
}

function main(argv) {
  const [page, ...rest] = argv;
  let factsPath = null;
  let name = DEFAULT_NAME;
  let commit = "";
  let type = "";
  const extraRepos = [];
  let badFlag = !page || page.startsWith("--");
  for (let i = 0; i < rest.length && !badFlag; i += 2) {
    const [flag, val] = [rest[i], rest[i + 1]];
    if (flag === "--facts" && val && !val.startsWith("--")) factsPath = val;
    else if (flag === "--name" && val && !val.startsWith("--")) name = val;
    else if (flag === "--commit" && val && !val.startsWith("--")) commit = val;
    else if (flag === "--type" && val && !val.startsWith("--")) type = val;
    else if (flag === "--source-repo" && val && !val.startsWith("--")) extraRepos.push(val);
    else badFlag = true;
  }
  if (badFlag || !factsPath || !existsSync(page)) {
    process.stderr.write(
      "usage: publish-pr-artifact.mjs <page> --facts <facts.json> [--name <name>] [--commit <oid>] [--type generic|embedded_html] [--source-repo <owner/repo>]...\n",
    );
    return 2;
  }
  const target = prFromFacts(factsPath);
  if (!target) {
    process.stdout.write(
      `${JSON.stringify({ medium: "file", reason: "the facts file names no pull request URL this script can read; nothing was published" }, null, 2)}\n`,
    );
    return 2;
  }
  const effectiveCommit = commit || readCommitFromFacts(factsPath);
  const { exit, result } = publishPrArtifact({ ...target, page: resolve(page), name, commit: effectiveCommit, type, factsPath, extraRepos });
  process.stdout.write(`${JSON.stringify(result, null, 2)}\n`);
  return exit;
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  process.exitCode = main(process.argv.slice(2));
}
