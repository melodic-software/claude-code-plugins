import { execFileSync } from "node:child_process";
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

export const OFFERABLE = join(dirname(fileURLToPath(import.meta.url)), "offerable.json");
export const CACHE_MS = 24 * 3600e3;
const CATALOG = ".claude-plugin/marketplace.json";
const FETCH_TIMEOUT_MS = 5000;
const PLUGIN_LIST_TIMEOUT_MS = 15000;

export const loadOfferable = (file = OFFERABLE) => JSON.parse(readFileSync(file, "utf8")).plugins;

export const installCommand = (e) =>
  `claude plugin install ${e.name} --marketplace ${e.repo} --scope user`;

const usable = (dir) =>
  typeof dir === "string" && dir.trim() !== "" && !/^\$\{[\w.]+\}$/.test(dir.trim());

export async function githubJson(path) {
  const raw = path.includes("/contents/");
  const res = await fetch(`https://api.github.com/${path}`, {
    headers: {
      Accept: raw ? "application/vnd.github.raw+json" : "application/vnd.github+json",
      "User-Agent": "planning-offer-source",
    },
    signal: AbortSignal.timeout(FETCH_TIMEOUT_MS),
  });
  if (!res.ok) throw new Error(`GitHub ${res.status} for ${path}`);
  return JSON.parse(await res.text());
}

export function installedPlugins(
  list = () =>
    execFileSync("claude", ["plugin", "list", "--json"], {
      encoding: "utf8",
      timeout: PLUGIN_LIST_TIMEOUT_MS,
      stdio: ["ignore", "pipe", "ignore"],
    }),
) {
  try {
    return new Set(JSON.parse(list()).map((p) => String(p.id).split("@")[0]));
  } catch {
    return null;
  }
}

function githubRepoFromUrl(url) {
  if (typeof url !== "string") return null;
  const m = url.match(/^https:\/\/github\.com\/([^/]+\/[^/]+?)(?:\.git)?\/?$/);
  return m ? m[1] : null;
}

function sourceOf(entry, listed) {
  const s = listed.source;
  if (typeof s === "string" && s.startsWith("./"))
    return { repo: entry.repo, path: s.slice(2).replace(/\/+$/, "") };
  if (s?.source === "github" && typeof s.repo === "string")
    return { repo: s.repo, path: s.path ?? "" };
  if (s?.source === "git-subdir" && typeof s.url === "string" && typeof s.path === "string") {
    const repo = githubRepoFromUrl(s.url);
    if (repo)
      return {
        repo,
        path: s.path.replace(/^\/+|\/+$/g, ""),
        ref: typeof s.ref === "string" ? s.ref : undefined,
      };
  }
  return null;
}

async function ask(entry, fetchJson) {
  const catalog = await fetchJson(`repos/${entry.repo}/contents/${CATALOG}`);
  if (!Array.isArray(catalog?.plugins)) throw new Error("the catalog has no plugins list");
  const listed = catalog.plugins.find((p) => p?.name === entry.name);
  if (!listed) return { listed: false };
  const src = sourceOf(entry, listed);
  if (!src) throw new Error("unsupported source shape");
  const params = [];
  if (src.path) params.push(`path=${encodeURIComponent(src.path)}`);
  if (src.ref) params.push(`sha=${encodeURIComponent(src.ref)}`);
  params.push("per_page=1");
  const commits = await fetchJson(`repos/${src.repo}/commits?${params.join("&")}`);
  const date = Array.isArray(commits) ? commits[0]?.commit?.committer?.date : undefined;
  if (!date || Number.isNaN(Date.parse(date))) throw new Error("no commit on the source path");
  return { listed: true, repo: src.repo, path: src.path, lastCommit: date };
}

async function lookup(entry, { dataDir, now, fetchJson }) {
  const file = join(dataDir, "offer-cache", `${entry.marketplace}--${entry.name}.json`);
  try {
    const cached = JSON.parse(readFileSync(file, "utf8"));
    const age = now - Date.parse(cached.checkedAt);
    if (age >= 0 && age < CACHE_MS) return cached;
  } catch {}
  const checkedAt = now.toISOString();
  const save = (rec) => writeFileSync(file, `${JSON.stringify({ checkedAt, ...rec })}\n`);
  try {
    mkdirSync(dirname(file), { recursive: true });
    save({ error: "lookup in progress" });
  } catch {
    return { error: "plugin data is not writable" };
  }
  const rec = await ask(entry, fetchJson).catch((e) => ({ error: String(e?.message ?? e) }));
  try {
    save(rec);
  } catch {}
  return { checkedAt, ...rec };
}

const addMonths = (date, n) => {
  const d = new Date(date);
  d.setUTCMonth(d.getUTCMonth() + n);
  return d;
};

export function freshness(lastCommit, now) {
  if (now < addMonths(lastCommit, 3)) return "plain";
  if (now < addMonths(lastCommit, 6)) return "dated";
  return "stale";
}

const offerText = (e, date) =>
  `${e.name} ${e.helps}${date ? ` (last updated ${date})` : ""}. Say "install ${e.name}" to add it`;

export async function findOffers({
  entries = loadOfferable(),
  installed,
  unattended = false,
  dataDir,
  now = new Date(),
  fetchJson = githubJson,
} = {}) {
  if (!installed) return { planners: [], offers: [] };
  const planners = entries
    .filter((e) => e.kind === "planner" && installed.has(e.name))
    .map((e) => ({ name: e.name, invoke: e.invoke }));
  const offers = [];
  if (unattended || !usable(dataDir)) return { planners, offers };
  for (const e of entries.filter((x) => !installed.has(x.name))) {
    const rec = await lookup(e, { dataDir, now, fetchJson });
    if (rec.error || !rec.listed) continue;
    const f = freshness(rec.lastCommit, now);
    if (f === "stale") continue;
    const date = f === "dated" ? rec.lastCommit.slice(0, 10) : null;
    offers.push({
      name: e.name,
      kind: e.kind,
      freshness: f,
      date,
      text: offerText(e, date),
      install: installCommand(e),
    });
  }
  return { planners, offers };
}
