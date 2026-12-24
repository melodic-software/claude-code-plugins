#!/usr/bin/env node
import { spawnSync } from "node:child_process";
import { lstatSync, statSync } from "node:fs";
import os from "node:os";
import path from "node:path";

import { isMainModule } from "../vendor/video-digestion/shared/main-module.js";

const NAME = /^[A-Za-z0-9._-]+$/;
const VISIBLE = new Set(["public", "private", "internal"]);
const RANK = { private: 0, internal: 1, local: 2, unknown: 3, public: 4 };
const TIMEOUT_MS = 30_000;
const CONFIG_KEYS =
  "^(remote\\..+\\.(url|pushurl)|branch\\..+\\.(remote|pushremote)|remote\\.pushdefault|url\\..+\\.(insteadof|pushinsteadof))$";

function runner(command, env) {
  return (args) => {
    const r = spawnSync(command, args, {
      env,
      encoding: "utf8",
      timeout: TIMEOUT_MS,
      stdio: ["ignore", "pipe", "ignore"],
    });
    return { status: r.status, stdout: r.stdout ?? "", error: r.error };
  };
}

function withoutGitVars(env) {
  return Object.fromEntries(
    Object.entries(env).filter(([name]) => !name.toUpperCase().startsWith("GIT_")),
  );
}

export function isolatedGitEnv(env) {
  return {
    ...withoutGitVars(env),
    GIT_CONFIG_GLOBAL: os.devNull,
    GIT_CONFIG_SYSTEM: os.devNull,
    GIT_CONFIG_NOSYSTEM: "1",
  };
}

export function gitRunner(env = process.env) {
  return runner("git", isolatedGitEnv(env));
}

export function userGitRunner(env = process.env) {
  return runner("git", withoutGitVars(env));
}

export function isValidName(name) {
  return NAME.test(name) && name !== "." && name !== "..";
}

export function parseGitHubRemote(url) {
  const m =
    /^(?:https?|ssh|git):\/\/(?:[^@/]+@)?github\.com(?::\d+)?\/([^/]+)\/([^/]+?)\/?$/i.exec(
      url.trim(),
    ) ?? /^(?:[^@/]+@)?github\.com:([^/]+)\/([^/]+?)\/?$/i.exec(url.trim());
  if (!m) return null;
  const owner = m[1];
  const repo = m[2].replace(/\.git$/i, "");
  return isValidName(owner) && isValidName(repo) ? { owner, repo } : null;
}

export function githubVisibility(owner, repo, { runGh = runner("gh", process.env) } = {}) {
  const name = `${owner}/${repo}`;
  if (!isValidName(owner) || !isValidName(repo)) {
    return {
      visibility: "unknown",
      repo: null,
      root: null,
      reason: `not a valid GitHub name: ${name}`,
    };
  }
  const r = runGh([
    "api",
    "--hostname",
    "github.com",
    `repos/${owner}/${repo}`,
    "--jq",
    ".visibility",
  ]);
  const answer = r.stdout.trim();
  if (r.error || r.status !== 0) {
    return { visibility: "unknown", repo: name, root: null, reason: `gh could not read ${name}` };
  }
  if (!VISIBLE.has(answer)) {
    return {
      visibility: "unknown",
      repo: name,
      root: null,
      reason: `gh answered an unrecognized visibility for ${name}`,
    };
  }
  return { visibility: answer, repo: name, root: null, reason: "reported by GitHub" };
}

function isDirectory(p) {
  try {
    return statSync(p, { throwIfNoEntry: false })?.isDirectory() ?? false;
  } catch {
    return false;
  }
}

function nearestExisting(dir) {
  let current = path.resolve(dir);
  while (!isDirectory(current)) {
    const parent = path.dirname(current);
    if (parent === current) break;
    current = parent;
  }
  return current;
}

export function insideGitEntry(dir) {
  for (let current = dir; ; current = path.dirname(current)) {
    try {
      if (lstatSync(path.join(current, ".git"), { throwIfNoEntry: false })) return true;
    } catch (e) {
      if (e?.code !== "ENOTDIR") return true;
    }
    if (path.dirname(current) === current) return false;
  }
}

function remoteUrls(cwd, runGit, runUserGit) {
  const views = [runGit, runUserGit];
  const listings = views.map((run) => run(["-C", cwd, "remote", "-v"]));
  const configs = views.map((run) => run(["-C", cwd, "config", "-z", "--get-regexp", CONFIG_KEYS]));
  const failed = (r) => r.error || r.status !== 0;
  if (listings.some(failed) || configs.some((r) => r.error || (r.status !== 0 && r.status !== 1)))
    return null;
  const remotes = new Map();
  const remote = (name) => {
    if (!remotes.has(name))
      remotes.set(name, { fetch: new Set(), push: new Set(), configured: new Set() });
    return remotes.get(name);
  };
  for (const listed of listings) {
    for (const line of listed.stdout.split("\n")) {
      const m = /^(\S+)\t(.+) \((fetch|push)\)$/.exec(line);
      if (m) remote(m[1])[m[3]].add(m[2]);
    }
  }
  const named = [];
  const rules = [];
  for (const config of configs) {
    const view = { insteadof: [], pushinsteadof: [] };
    rules.push(view);
    for (const item of config.stdout.split("\0")) {
      const cut = item.indexOf("\n");
      if (cut < 0) continue;
      const key = item.slice(0, cut);
      const value = item.slice(cut + 1);
      const url = /^remote\.(.+)\.(url|pushurl)$/i.exec(key);
      const rewrite = /^url\.(.+)\.(insteadof|pushinsteadof)$/i.exec(key);
      if (url) remote(url[1]).configured.add(value);
      else if (rewrite) view[rewrite[2].toLowerCase()].push([value, rewrite[1]]);
      else named.push({ remote: key, url: value });
    }
  }
  const pointers = [];
  for (const { remote: key, url } of named) {
    if (url === "." || remotes.has(url)) continue;
    pointers.push({ remote: key, url });
    for (const view of rules) {
      pointers.push({ remote: key, url: rewritten(url, view.insteadof) });
      pointers.push({ remote: key, url: rewritten(url, view.pushinsteadof, view.insteadof) });
    }
  }
  return { remotes, pointers };
}

function rewritten(url, rules, fallback = []) {
  for (const set of [rules, fallback]) {
    const match = set
      .filter(([prefix]) => url.startsWith(prefix))
      .sort(([a], [b]) => b.length - a.length)[0];
    if (match) return match[1] + url.slice(match[0].length);
  }
  return url;
}

function urlsVisibility(urls, lookup) {
  if (urls.length === 0)
    return { visibility: "unknown", repo: null, root: null, reason: "no remote URL to read" };
  const results = urls.map(({ remote, url }) => {
    const parsed = parseGitHubRemote(url);
    if (!parsed)
      return {
        visibility: "unknown",
        repo: null,
        root: null,
        reason: `a URL of ${remote} is not a github.com repository`,
      };
    const r = lookup(parsed.owner, parsed.repo);
    return { ...r, reason: `${remote}: ${r.reason}` };
  });
  const decided = results.reduce((a, b) => (RANK[b.visibility] > RANK[a.visibility] ? b : a));
  return decided.visibility === "private"
    ? { ...decided, reason: "every remote URL is private" }
    : decided;
}

export function directoryVisibility(
  dir,
  { runGit = gitRunner(), runUserGit = userGitRunner(), runGh = runner("gh", process.env) } = {},
) {
  const cwd = nearestExisting(dir);
  const top = runGit(["-C", cwd, "rev-parse", "--show-toplevel"]);
  if (top.error || top.status !== 0 || !top.stdout.trim()) {
    if (insideGitEntry(cwd))
      return {
        visibility: "unknown",
        repo: null,
        root: null,
        reason: "git could not read the repository",
      };
    return {
      visibility: "local",
      repo: null,
      root: null,
      reason: "no .git in the directory or any ancestor",
    };
  }
  const root = path.resolve(top.stdout.trim());
  const listed = remoteUrls(cwd, runGit, runUserGit);
  if (!listed)
    return { visibility: "unknown", repo: null, root, reason: "git could not list the remotes" };
  const { remotes, pointers } = listed;
  if (remotes.size === 0 && pointers.length === 0)
    return { visibility: "local", repo: null, root, reason: "no remote" };

  const seen = new Map();
  const lookup = (owner, repo) => {
    const key = `${owner}/${repo}`.toLowerCase();
    if (!seen.has(key)) seen.set(key, githubVisibility(owner, repo, { runGh }));
    return seen.get(key);
  };
  const ordered = [...remotes].sort(([a], [b]) => (a === "origin" ? -1 : b === "origin" ? 1 : 0));
  const all = [
    ...ordered.flatMap(([name, { fetch, push, configured }]) =>
      [...new Set([...fetch, ...push, ...configured])].map((url) => ({
        remote: `remote ${name}`,
        url,
      })),
    ),
    ...pointers,
  ];
  return { ...urlsVisibility(all, lookup), root };
}

export function main(
  argv,
  { stdout = process.stdout, stderr = process.stderr, runGit, runUserGit, runGh } = {},
) {
  if (argv.length !== 1 || argv[0].startsWith("-")) {
    stderr.write("Usage: node repo-visibility.mjs <dir>\n");
    return 2;
  }
  const result = directoryVisibility(argv[0], { runGit, runUserGit, runGh });
  stdout.write(`${JSON.stringify(result)}\n`);
  return 0;
}

if (isMainModule(import.meta.url)) {
  process.exitCode = main(process.argv.slice(2));
}
