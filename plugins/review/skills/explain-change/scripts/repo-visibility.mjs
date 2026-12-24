import { spawnSync } from "node:child_process";
import { readdirSync, readFileSync } from "node:fs";
import { dirname, join } from "node:path";

const HOST =
  /^(?=.{1,253}$)(?![\d.]+$)[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?(\.[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?)+$/i;
const PR_URL =
  /^https:\/\/([^/]+)\/([A-Za-z0-9-]+\/(?!\.\.?\/)[A-Za-z0-9_.-]+)\/pull\/([1-9]\d{0,8})$/;
const REPO_URL =
  /^https:\/\/([^/\s]+)\/([A-Za-z0-9._-]+\/[A-Za-z0-9._-]+)\/(?:issues|pull)\/[1-9]\d*(?:[/?#].*)?$/i;
const SAFE_REPO = /^[A-Za-z0-9._-]+\/[A-Za-z0-9._-]+$/;
const ISSUE_FILE_REPO = /^issue-([A-Za-z0-9._-]+)--([A-Za-z0-9._-]+)-[1-9]\d*\.json$/i;
const CLOSING_CROSS_REPO =
  /(?:^|[\s,(])(?:close[sd]?|fix(?:e[sd])?|resolve[sd]?)\s*:?\s+([A-Za-z0-9._-]+\/[A-Za-z0-9._-]+)#[1-9]\d*/gi;
const URL_CROSS_REPO =
  /(?:^|[\s,(])(?:close[sd]?|fix(?:e[sd])?|resolve[sd]?)\s*:?\s+https:\/\/([^/\s]+)\/([A-Za-z0-9._-]+\/[A-Za-z0-9._-]+)\/issues\/[1-9]\d*/gi;
const VISIBILITY_RANK = Object.freeze({ PRIVATE: 3, INTERNAL: 2, UNKNOWN: 1, NONE: 0, PUBLIC: 0 });
export const rankOf = (visibility) => VISIBILITY_RANK[visibility] ?? VISIBILITY_RANK.UNKNOWN;

export function isSafeRepo(repo) {
  if (typeof repo !== "string" || !SAFE_REPO.test(repo)) return false;
  const [owner, name] = repo.split("/");
  return owner !== "." && owner !== ".." && name !== "." && name !== "..";
}

function addRepoUrl(url, out) {
  const m = REPO_URL.exec(url.trim());
  if (!m) return;
  const host = m[1].toLowerCase();
  if (HOST.test(host) && isSafeRepo(m[2])) out.push({ host, repo: m[2] });
}

function collectFromObject(obj, out, defaultHost) {
  if (!obj || typeof obj !== "object") return false;
  let unresolved = Boolean(obj.unresolved || obj.failed || obj.visibilityUnverified);
  if (typeof obj.url === "string") addRepoUrl(obj.url, out);
  const direct =
    obj.repository?.nameWithOwner ??
    obj.repository?.full_name ??
    (typeof obj.repository === "string" ? obj.repository : null) ??
    obj.repo;
  if (typeof direct === "string" && direct.trim()) {
    if (isSafeRepo(direct.trim())) out.push({ host: defaultHost, repo: direct.trim() });
    else unresolved = true;
  }
  for (const list of [obj.closingIssuesReferences, obj.linkedIssues, obj.refs]) {
    if (!Array.isArray(list)) continue;
    for (const item of list) {
      if (collectFromObject(item, out, defaultHost)) unresolved = true;
    }
  }
  return unresolved;
}

export function collectSourceRepos(target, factsPath, extraRepos = []) {
  const out = [];
  let unresolved = false;
  const defaultHost = target?.host || "github.com";
  for (const raw of extraRepos) {
    if (isSafeRepo(raw)) out.push({ host: defaultHost, repo: raw });
    else unresolved = true;
  }
  if (!factsPath) return { sources: out, unresolved };
  try {
    const facts = JSON.parse(readFileSync(factsPath, "utf8"));
    if (
      collectFromObject(
        {
          closingIssuesReferences: facts?.closingIssuesReferences,
          linkedIssues: facts?.linkedIssues,
        },
        out,
        defaultHost,
      )
    ) {
      unresolved = true;
    }
    if (typeof facts?.body === "string") {
      for (const m of facts.body.matchAll(CLOSING_CROSS_REPO)) {
        if (isSafeRepo(m[1])) out.push({ host: defaultHost, repo: m[1] });
        else unresolved = true;
      }
      for (const m of facts.body.matchAll(URL_CROSS_REPO)) {
        const h = m[1].toLowerCase();
        if (HOST.test(h) && isSafeRepo(m[2])) out.push({ host: h, repo: m[2] });
        else unresolved = true;
      }
    }
  } catch {}
  const dir = dirname(factsPath);
  let entries = [];
  try {
    entries = readdirSync(dir);
  } catch {}
  for (const name of entries) {
    const match = ISSUE_FILE_REPO.exec(name);
    if (!match) continue;
    const repo = `${match[1]}/${match[2]}`;
    if (isSafeRepo(repo)) out.push({ host: defaultHost, repo });
    else unresolved = true;
    try {
      const parsed = JSON.parse(readFileSync(join(dir, name), "utf8"));
      if (collectFromObject(parsed, out, defaultHost)) unresolved = true;
    } catch {
      unresolved = true;
    }
  }
  const seen = new Set();
  const baseKey = target ? `${target.host.toLowerCase()}/${target.repo.toLowerCase()}` : "";
  const deduped = [];
  for (const s of out) {
    const key = `${s.host.toLowerCase()}/${s.repo.toLowerCase()}`;
    if (key === baseKey || seen.has(key)) continue;
    seen.add(key);
    deduped.push(s);
  }
  return { sources: deduped, unresolved };
}

export function effectiveVisibility(
  target,
  factsPath,
  { extraRepos = [], lookup = lookupVisibility } = {},
) {
  if (!target) return "UNKNOWN";
  let worst = lookup(target.host, target.repo);
  const { sources, unresolved } = collectSourceRepos(target, factsPath, extraRepos);
  if (unresolved && rankOf(worst) < VISIBILITY_RANK.UNKNOWN) worst = "UNKNOWN";
  for (const src of sources) {
    if (worst === "PRIVATE") break;
    const vis = lookup(src.host, src.repo);
    if (rankOf(vis) > rankOf(worst)) worst = vis;
  }
  return worst;
}

export function prFromFacts(path) {
  let url;
  try {
    url = JSON.parse(readFileSync(path, "utf8"))?.url;
  } catch {
    return null;
  }
  const match = PR_URL.exec(typeof url === "string" ? url : "");
  return match && HOST.test(match[1])
    ? { host: match[1].toLowerCase(), repo: match[2], pr: match[3] }
    : null;
}

function ghLoggedIn(host) {
  const { GH_ENTERPRISE_TOKEN, GITHUB_ENTERPRISE_TOKEN, ...env } = process.env;
  return (
    spawnSync("gh", ["auth", "status", "--hostname", host], {
      env,
      stdio: "ignore",
      timeout: 30000,
    }).status === 0
  );
}

export function lookupVisibility(host, repo) {
  if (host !== "github.com" && !ghLoggedIn(host)) return "UNKNOWN";
  const run = spawnSync("gh", ["api", "--hostname", host, `repos/${repo}`, "--jq", ".visibility"], {
    encoding: "utf8",
    stdio: ["ignore", "pipe", "ignore"],
    timeout: 30000,
  });
  const answer = run.status === 0 && !run.error ? run.stdout.trim() : "";
  return ["public", "private", "internal"].includes(answer) ? answer.toUpperCase() : "UNKNOWN";
}
