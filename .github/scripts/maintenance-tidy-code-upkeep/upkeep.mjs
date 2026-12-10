import { execFileSync } from "node:child_process";
import { appendFileSync, existsSync, mkdtempSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const HERE = dirname(fileURLToPath(import.meta.url));
const TIDY_SCRIPTS = join(HERE, "../../../plugins/code-tidying/skills/tidy/scripts");
const API_BUDGET = join(HERE, "../../actions/log-api-budget/api-budget.bash");
const DAY_MS = 86_400_000;
const WINDOW_DAYS = { daily: 1, weekly: 7, monthly: 30 };
const PULL_LIST_LIMIT = 1000;
const NEVER_SWEPT_DAYS = 90;
export const SWEEP_ARTIFACT = "tidy-code-upkeep-sweeps";
export const FAILED_ARTIFACT = "tidy-code-upkeep-failed";
export const FAILURE_STRIKE_LIMIT = 2;
const TRANSIENT_CLASSES = new Set(["rate-limit", "overloaded", "credit-stop", "auth"]);
export const POST_MERGE_SLUG = "post-merge";
export const POST_MERGE_FALLBACK_DAYS = 2;
export const POST_MERGE_MAX_LOOKBACK_DAYS = 14;
export const TIDY_PASSED_RE = /<!--\s*tidy-diff:\s*passed\s*-->/;
const SAFE_AREA = /^[A-Za-z0-9_][A-Za-z0-9._-]*(\/[A-Za-z0-9._-]+)?$/;
const ADHOC_BRANCH = /^chore\/tidy-adhoc-(.+)-\d{4}-\d{2}-\d{2}$/;
const POST_MERGE_BRANCH = /^chore\/tidy-adhoc-post-merge-\d{4}-\d{2}-\d{2}$/;
const SHA40 = /^[0-9a-f]{40}$/;

const dayOf = (ms) => Math.floor(ms / DAY_MS);

export function areaOf(path) {
  const parts = path.split("/");
  if (parts[0].startsWith(".")) return null;
  if (parts.length === 1) return { area: "root", glob: "*" };
  const nested = parts[0] === "plugins" || parts[0] === "docs";
  const area = nested && parts.length > 2 ? `${parts[0]}/${parts[1]}` : parts[0];
  const glob = nested && parts.length === 2 ? `${area}/*` : `${area}/**`;
  return SAFE_AREA.test(area) ? { area, glob } : null;
}

export const slugOf = (area) => area.toLowerCase().replace(/[^a-z0-9]+/g, "-");

export function detectAreas(paths) {
  const names = paths.map((path) => areaOf(path)?.area).filter(Boolean);
  return [...new Set(names)].sort();
}

function sweepsOf(pulls) {
  const last = new Map();
  const open = new Set();
  const merges = new Set();
  for (const pull of pulls) {
    const slug = ADHOC_BRANCH.exec(pull.headRefName)?.[1];
    if (!slug) continue;
    last.set(slug, Math.max(last.get(slug) ?? 0, Date.parse(pull.createdAt)));
    if (pull.state === "OPEN") open.add(slug);
    if (pull.mergeCommit?.oid) merges.add(pull.mergeCommit.oid);
  }
  return { last, open, merges };
}

export function lookbackStart(pulls, now) {
  const sweeps = pulls.filter((pull) => ADHOC_BRANCH.test(pull.headRefName)).map((pull) => Date.parse(pull.createdAt));
  return Math.min(now - NEVER_SWEPT_DAYS * DAY_MS, ...sweeps);
}

export function postMergeSince({ sweeps = [], cleanSweeps = [], runs = [], now, currentRunId = "" }) {
  const completedRuns = (runs ?? [])
    .filter(
      (r) =>
        (r?.event === "schedule" || r?.event === "workflow_dispatch") &&
        r?.conclusion === "success" &&
        r?.head_branch === "main" &&
        (!r.status || r.status === "completed") &&
        (!currentRunId || String(r.id ?? "") !== String(currentRunId)),
    )
    .map((r) => ({
      start: Date.parse(r.run_started_at ?? r.created_at ?? ""),
      end: Date.parse(r.updated_at ?? ""),
    }))
    .filter((r) => Number.isFinite(r.start) && r.start > 0 && r.start < now);
  const runStartFor = (ts) => {
    const span = completedRuns.find((r) => r.start <= ts && (!Number.isFinite(r.end) || ts <= r.end + 60_000));
    return span ? span.start : ts;
  };
  let latest = 0;
  for (const s of cleanSweeps ?? []) {
    if (s?.slug !== POST_MERGE_SLUG || !Number.isFinite(s.at) || s.at <= 0 || s.at >= now) continue;
    const at = runStartFor(s.at);
    if (at > latest) latest = at;
  }
  for (const p of sweeps ?? []) {
    if (!POST_MERGE_BRANCH.test(p?.headRefName ?? "")) continue;
    const created = Date.parse(p?.createdAt ?? "");
    if (!Number.isFinite(created) || created <= 0 || created >= now) continue;
    const at = runStartFor(created);
    if (at > latest) latest = at;
  }
  if (latest > 0) {
    const floor = now - POST_MERGE_MAX_LOOKBACK_DAYS * DAY_MS;
    return { since: Math.max(latest, floor), source: "previous-sweep" };
  }
  return { since: now - POST_MERGE_FALLBACK_DAYS * DAY_MS, source: "fallback" };
}

export function fetchMergedPulls(root, sinceMs, { limit = PULL_LIST_LIMIT, maxPages = 64, now = Date.now(), read = (args) => JSON.parse(gh(root, args)) } = {}) {
  const byNumber = new Map();
  const stack = [[sinceMs, Math.max(now, sinceMs + 1000), true]];
  let pages = 0;
  while (stack.length) {
    if (++pages > maxPages) throw new Error(`merged pull request list exceeded ${maxPages} pages of ${limit}`);
    const [lo, rawHi, unbounded] = stack.pop();
    const query = unbounded ? `merged:>=${new Date(lo).toISOString()}` : `merged:${new Date(lo).toISOString()}..${new Date(rawHi).toISOString()}`;
    const rows = read(["pr", "list", "--state", "merged", "--base", "main", "--limit", String(limit), "--search", query, "--json", "number,headRefName,mergedAt,mergeCommit,body"]);
    let hi = rawHi;
    for (const row of rows) {
      if (Number.isSafeInteger(row?.number)) byNumber.set(row.number, row);
      const merged = Date.parse(row?.mergedAt ?? "");
      if (unbounded && Number.isFinite(merged) && merged > hi) hi = merged;
    }
    if (rows.length < limit) continue;
    const span = hi - lo;
    if (span <= 1000) throw new Error(`merged pull request list reached limit ${limit} at ${new Date(lo).toISOString()} and could not narrow further`);
    const mid = lo + Math.floor(span / 2);
    stack.push([mid, hi, false], [lo, mid, false]);
  }
  return [...byNumber.values()];
}

export function selectPostMergePulls({ mergedPulls, since, openPulls = [] }) {
  if (openPulls.some((p) => p?.state === "OPEN" && POST_MERGE_BRANCH.test(p?.headRefName ?? ""))) return [];
  return (mergedPulls ?? [])
    .filter((p) => {
      const merged = Date.parse(p?.mergedAt ?? "");
      if (!Number.isFinite(merged) || merged <= since) return false;
      if (!Number.isSafeInteger(p?.number) || p.number <= 0) return false;
      if (!SHA40.test(p?.mergeCommit?.oid ?? "")) return false;
      const branch = p?.headRefName ?? "";
      if (ADHOC_BRANCH.test(branch) || branch.startsWith("chore/tidy-adhoc-")) return false;
      if (TIDY_PASSED_RE.test(p?.body ?? "")) return false;
      return true;
    })
    .sort((a, b) => a.number - b.number)
    .map((p) => ({ number: p.number, sha: p.mergeCommit.oid }));
}

export function collapseLines(lineNumbers, path) {
  const sorted = [...new Set(lineNumbers)].filter((n) => Number.isSafeInteger(n) && n > 0).sort((a, b) => a - b);
  const rows = [];
  for (const n of sorted) {
    const prev = rows[rows.length - 1];
    if (prev && n === prev.start + prev.count) prev.count++;
    else rows.push({ start: n, count: 1, path });
  }
  return rows;
}

export function parseBlameLines(porcelain, commitSet) {
  const hits = [];
  for (const line of porcelain.split("\n")) {
    const m = /^([0-9a-f]{40}) \d+ (\d+)/.exec(line);
    if (m && commitSet.has(m[1])) hits.push({ sha: m[1], line: Number(m[2]) });
  }
  return hits;
}

export async function postMergeLines(root, baseSha, pulls, { run: runCmd = run, holdGlobs = null } = {}) {
  if (!pulls?.length) return null;
  const { matchesHoldPath } = await import("../pr-merge/merge-holds.mjs");
  const globs = holdGlobs ?? (await import("../upstream-apply-changelog/upstream-apply-changelog.mjs")).loadHoldPaths();
  const candidateFiles = new Map();
  for (const pull of pulls) {
    let diff;
    try {
      diff = runCmd(root, "git", ["-c", "core.quotepath=false", "diff", "--numstat", "--no-renames", "--diff-filter=AM", `${pull.sha}^1`, pull.sha]);
    } catch {
      continue;
    }
    for (const line of diff.split("\n")) {
      if (!line) continue;
      const parts = line.split("\t");
      if (parts.length < 3) continue;
      const [added, deleted, path] = parts;
      if (added === "-" && deleted === "-") continue;
      if (!path || path.startsWith("/") || path.split("/").includes("..") || path.startsWith(".changes/") || /[\s`$\r\n]/.test(path)) continue;
      if (globs.some((g) => matchesHoldPath(path, g))) continue;
      if (!candidateFiles.has(path)) candidateFiles.set(path, new Set());
      candidateFiles.get(path).add(pull.sha);
    }
  }
  if (!candidateFiles.size) return null;
  const rows = [];
  const files = [];
  const activeShas = new Set();
  for (const path of [...candidateFiles.keys()].sort()) {
    let tree;
    try {
      tree = runCmd(root, "git", ["-c", "core.quotepath=false", "ls-tree", baseSha, "--", path]).trim();
    } catch {
      continue;
    }
    const mode = tree.split(/\s+/)[0];
    if (mode !== "100644" && mode !== "100755") continue;
    let porcelain;
    try {
      porcelain = runCmd(root, "git", ["blame", "--first-parent", "--line-porcelain", baseSha, "--", path]);
    } catch {
      continue;
    }
    const hits = parseBlameLines(porcelain, candidateFiles.get(path));
    for (const hit of hits) activeShas.add(hit.sha);
    const fileRows = collapseLines(hits.map((h) => h.line), path);
    if (fileRows.length) {
      files.push(path);
      rows.push(...fileRows);
    }
  }
  if (!rows.length) return null;
  const prs = pulls.filter((p) => activeShas.has(p.sha)).map((p) => ({ number: p.number, sha: p.sha }));
  return { slug: POST_MERGE_SLUG, prs, files, rows };
}

export function blockedFailureWatermarks(failedSweeps, { limit = FAILURE_STRIKE_LIMIT } = {}) {
  const bySlug = new Map();
  for (const row of failedSweeps ?? []) {
    if (!row || !/^[a-z0-9-]+$/.test(row.slug ?? "") || !Number.isFinite(row.at) || row.at <= 0) continue;
    const laneClass = typeof row.laneClass === "string" ? row.laneClass : "";
    if (TRANSIENT_CLASSES.has(laneClass)) continue;
    if (!bySlug.has(row.slug)) bySlug.set(row.slug, []);
    bySlug.get(row.slug).push({ at: row.at, baseSha: SHA40.test(row.baseSha ?? "") ? row.baseSha : "", laneClass });
  }
  const tripped = new Map();
  for (const [slug, rows] of bySlug) {
    const maxTurns = rows.filter((r) => r.laneClass === "max-turns");
    if (maxTurns.length > 0) {
      tripped.set(slug, {
        at: Math.max(...maxTurns.map((r) => r.at)),
        reason: "max-turns",
        strikes: maxTurns.length,
        baseShas: new Set(maxTurns.map((r) => r.baseSha).filter(Boolean)),
      });
    } else if (rows.length >= limit) {
      tripped.set(slug, {
        at: Math.max(...rows.map((r) => r.at)),
        reason: "repeated-failure",
        strikes: rows.length,
        baseShas: new Set(rows.map((r) => r.baseSha).filter(Boolean)),
      });
    }
  }
  return tripped;
}

export function plan({ paths, commits, pulls, cleanSweeps = [], failedSweeps = [], baseSha = "", ignoreFailures = false, postMerge = undefined, cadence, backstop, limit, open, throttled, now }) {
  const withPostMerge = postMerge !== undefined;
  const stop = (reason) => (withPostMerge ? { proceed: false, reason, areas: [], postMerge: null } : { proceed: false, reason, areas: [] });
  const windowDays = WINDOW_DAYS[backstop];

  const { last, open: openSlugs, merges } = sweepsOf(pulls);
  for (const { slug, at } of cleanSweeps) last.set(slug, Math.max(last.get(slug) ?? 0, at));
  const newest = Math.max(0, ...last.values());
  if (newest > 0 && dayOf(now) - dayOf(newest) < WINDOW_DAYS[cadence]) return stop("cadence");
  const slots = Math.max(0, limit - open);
  if (throttled || slots === 0) return stop("cap");

  const tripped = ignoreFailures ? new Map() : blockedFailureWatermarks(failedSweeps);
  const rows = new Map();
  for (const path of paths) {
    const found = areaOf(path);
    if (!found || rows.has(found.area)) continue;
    const slug = slugOf(found.area);
    const fail = tripped.get(slug);
    const failBlocked = Boolean(fail && baseSha && fail.baseShas.has(baseSha));
    rows.set(found.area, { ...found, slug, swept: Math.max(last.get(slug) ?? 0, fail?.at ?? 0), failBlocked, unswept: Infinity });
  }
  for (const commit of commits) {
    if (merges.has(commit.sha)) continue;
    for (const path of commit.paths) {
      const row = rows.get(areaOf(path)?.area);
      if (row && commit.at > row.swept) row.unswept = Math.min(row.unswept, commit.at);
    }
  }

  const overdue = (row) => dayOf(now) - dayOf(row.unswept) >= windowDays;
  const eligible = [...rows.values()].filter((row) => !row.failBlocked && row.unswept !== Infinity && !openSlugs.has(row.slug));
  eligible.sort((a, b) => Number(overdue(b)) - Number(overdue(a)) || a.unswept - b.unswept || a.area.localeCompare(b.area));
  const pmFail = tripped.get(POST_MERGE_SLUG);
  const pmBlocked = Boolean(pmFail && (!baseSha || pmFail.baseShas.has(baseSha)));
  const pm = withPostMerge && !pmBlocked && postMerge?.rows?.length > 0 ? postMerge : null;
  const areaSlots = pm ? slots - 1 : slots;
  const areas = eligible.slice(0, areaSlots).map((row) => ({ area: row.area, glob: row.glob, slug: row.slug, overdue: overdue(row) }));
  const proceed = areas.length > 0 || pm !== null;
  const reason = proceed ? "due" : "nothing-due";
  return withPostMerge ? { proceed, reason, areas, postMerge: pm } : { proceed, reason, areas };
}

export function readCleanSweeps(artifacts, read) {
  const sweeps = [];
  for (const artifact of artifacts) {
    const run = artifact.workflow_run;
    if (artifact.expired || run?.head_branch !== "main" || run.head_repository_id !== run.repository_id) continue;
    let record;
    try {
      record = JSON.parse(read(artifact));
    } catch {
      continue;
    }
    if (!Number.isSafeInteger(record?.at) || record.at <= 0 || !Array.isArray(record.slugs ?? [])) continue;
    for (const slug of record.slugs ?? []) {
      if (/^[a-z0-9-]+$/.test(slug)) sweeps.push({ slug, at: record.at * 1000 });
    }
  }
  return sweeps;
}

export function readFailureCheckpoints(artifacts, read) {
  const failures = [];
  for (const artifact of artifacts) {
    const run = artifact.workflow_run;
    if (artifact.expired || run?.head_branch !== "main" || run.head_repository_id !== run.repository_id) continue;
    let record;
    try {
      record = JSON.parse(read(artifact));
    } catch {
      continue;
    }
    const laneClass = typeof record?.lane_class === "string" ? record.lane_class : "";
    if (TRANSIENT_CLASSES.has(laneClass) || !Number.isSafeInteger(record?.at) || record.at <= 0 || !Array.isArray(record.slugs)) continue;
    const baseSha = SHA40.test(record.base_sha ?? "") ? record.base_sha : "";
    for (const slug of record.slugs) {
      if (/^[a-z0-9-]+$/.test(slug)) failures.push({ slug, at: record.at * 1000, baseSha, laneClass });
    }
  }
  return failures;
}

export function parseCount(text) {
  const open = /^Open tidy PR count: (\d+)( or more)?$/m.exec(text);
  const limit = /^Throttle limit: (\d+),/m.exec(text);
  const active = /^Throttle active: (yes|no)$/m.exec(text);
  if (!open || !limit || !active) throw new Error("the open tidy PR count is unknown");
  return { open: Number(open[1]), limit: Number(limit[1]), throttled: active[1] === "yes" };
}

export function parseLog(text) {
  return text
    .split("\0")
    .slice(1)
    .map((chunk) => {
      const [head, ...paths] = chunk.split("\n").filter(Boolean);
      const [sha, at] = head.split(" ");
      return { sha, at: Number(at) * 1000, paths };
    });
}

function run(root, file, args, env = {}) {
  return execFileSync(file, args, {
    cwd: root,
    encoding: "utf8",
    maxBuffer: 512 * 1024 * 1024,
    env: { ...process.env, CLAUDE_PROJECT_DIR: root, ...env },
    stdio: ["ignore", "pipe", "pipe"],
  });
}

export function gh(root, args, env = {}) {
  const token = env.API_BUDGET_TOKEN ?? process.env.API_BUDGET_TOKEN;
  if (!token || !existsSync(API_BUDGET)) return run(root, "gh", args, env);
  return run(root, "bash", ["-c", '. "$1" && api_budget_wrap_gh "$2" && shift 2 && gh "$@"', "gh", API_BUDGET, token, ...args], env);
}

function setting(root, key) {
  const [value, source] = run(root, "bash", [join(TIDY_SCRIPTS, "upkeep-setting.sh"), key]).trimEnd().split("\t");
  return { value, source };
}

function downloadRecord(root, artifact, name = SWEEP_ARTIFACT, file = "sweeps.json") {
  const dir = mkdtempSync(join(tmpdir(), "upkeep-record-"));
  try {
    gh(root, ["run", "download", String(artifact.workflow_run.id), "--name", name, "--dir", dir]);
    return readFileSync(join(dir, file), "utf8");
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

async function gate(root, now, env = process.env) {
  const specIssue = setting(root, "upkeep_spec_issue");
  if (!specIssue.value) throw new Error(`upkeep_spec_issue is not set (${specIssue.source}); every upkeep pull request links it as its spec, so the batch opens none`);
  const cadence = setting(root, "upkeep_cadence");
  const backstop = setting(root, "upkeep_backstop");
  const count = parseCount(run(root, "bash", [join(TIDY_SCRIPTS, "open-pr-count.sh")]));
  const sweeps = JSON.parse(gh(root, ["pr", "list", "--state", "all", "--limit", String(PULL_LIST_LIMIT), "--search", "head:chore/tidy-adhoc-", "--json", "headRefName,createdAt,state,mergeCommit"]));
  const openPulls = JSON.parse(gh(root, ["pr", "list", "--state", "open", "--limit", String(PULL_LIST_LIMIT), "--json", "headRefName,createdAt,state"]));
  const records = JSON.parse(gh(root, ["api", `repos/{owner}/{repo}/actions/artifacts?name=${SWEEP_ARTIFACT}&per_page=100`])).artifacts ?? [];
  const cleanSweeps = readCleanSweeps(records, (artifact) => downloadRecord(root, artifact));
  const ignoreFailures = env.EVENT_NAME === "workflow_dispatch";
  const failedRecords = ignoreFailures ? [] : (JSON.parse(gh(root, ["api", `repos/{owner}/{repo}/actions/artifacts?name=${FAILED_ARTIFACT}&per_page=100`])).artifacts ?? []);
  const failedSweeps = readFailureCheckpoints(failedRecords, (artifact) => downloadRecord(root, artifact, FAILED_ARTIFACT, "failure.json"));
  const tripped = ignoreFailures ? new Map() : blockedFailureWatermarks(failedSweeps);
  if (tripped.size > 0) {
    const detail = [...tripped].map(([slug, info]) => `${slug} (${info.reason}, ${info.strikes})`).join(", ");
    const notice = `maintenance-tidy-code-upkeep circuit breaker skips failing areas until they change or manual workflow_dispatch overrides: ${detail}`;
    console.log(`::notice::${notice}`);
    if (env.GITHUB_STEP_SUMMARY) appendFileSync(env.GITHUB_STEP_SUMMARY, `${notice}\n`);
  }
  const scheduleRuns = JSON.parse(gh(root, ["api", "repos/{owner}/{repo}/actions/workflows/maintenance-tidy-code-upkeep.yml/runs?event=schedule&status=success&per_page=20"])).workflow_runs ?? [];
  const dispatchRuns = JSON.parse(gh(root, ["api", "repos/{owner}/{repo}/actions/workflows/maintenance-tidy-code-upkeep.yml/runs?event=workflow_dispatch&status=success&per_page=20"])).workflow_runs ?? [];
  const { since: pmSince, source: pmSinceSource } = postMergeSince({
    sweeps,
    cleanSweeps,
    runs: [...scheduleRuns, ...dispatchRuns],
    now,
    currentRunId: env.GITHUB_RUN_ID ?? "",
  });
  const mergedPulls = fetchMergedPulls(root, pmSince, { now });
  const selectedPulls = selectPostMergePulls({ mergedPulls, since: pmSince, openPulls });
  const baseSha = run(root, "git", ["rev-parse", "HEAD"]).trim();
  const baseAt = Number(run(root, "git", ["show", "-s", "--format=%ct", baseSha]).trim());
  const postMergeRaw = await postMergeLines(root, baseSha, selectedPulls);
  const postMerge = postMergeRaw ? { ...postMergeRaw, since: new Date(pmSince).toISOString(), sinceSource: pmSinceSource } : null;
  const since = new Date(lookbackStart(sweeps, now)).toISOString();
  const commits = parseLog(run(root, "git", ["log", `--since=${since}`, "--no-renames", "--name-only", "--format=%x00%H %ct"]));
  const paths = run(root, "git", ["ls-files"]).split("\n").filter(Boolean);
  const result = plan({ paths, commits, pulls: [...sweeps, ...openPulls], cleanSweeps, failedSweeps, baseSha, ignoreFailures, postMerge, cadence: cadence.value, backstop: backstop.value, ...count, now });
  return { ...result, baseAt, settings: { upkeep_cadence: cadence, upkeep_backstop: backstop, upkeep_max_open: count.limit, upkeep_spec_issue: specIssue }, open: count.open };
}

function detect(root, before, after) {
  const sha = /^[0-9a-f]{40}$/;
  if (!sha.test(before) || !sha.test(after) || /^0+$/.test(before)) {
    console.log("::warning::the pushed range has no readable start; the daily gate's git log still covers it");
    return;
  }
  let changed;
  try {
    changed = run(root, "git", ["diff", "--name-only", "--no-renames", before, after]);
  } catch {
    console.log("::warning::the pushed range did not diff; the daily gate's git log still covers it");
    return;
  }
  const areas = detectAreas(changed.split("\n").filter(Boolean));
  console.log(areas.join("\n"));
  if (process.env.GITHUB_STEP_SUMMARY) {
    appendFileSync(process.env.GITHUB_STEP_SUMMARY, `Upkeep areas changed: ${areas.join(", ") || "none"}\n`);
  }
}

function option(args, name, fallback) {
  const at = args.indexOf(name);
  return at === -1 ? fallback : args[at + 1];
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const [command, ...args] = process.argv.slice(2);
  const root = option(args, "--root", process.cwd());
  if (command === "detect") {
    detect(root, option(args, "--before", ""), option(args, "--after", ""));
  } else if (command === "gate") {
    const now = Date.now();
    gate(root, now)
      .then((result) => {
        console.log(JSON.stringify(result, null, 2));
        if (process.env.GITHUB_OUTPUT) {
          const date = new Date(now).toISOString().slice(0, 10);
          const pmOut = result.postMerge
            ? JSON.stringify({ slug: result.postMerge.slug, since: result.postMerge.since, prs: result.postMerge.prs, files: result.postMerge.files })
            : "";
          appendFileSync(process.env.GITHUB_OUTPUT, `proceed=${result.proceed}\nareas=${JSON.stringify(result.areas)}\npost-merge=${pmOut}\ndate=${date}\nspec-issue=${result.settings.upkeep_spec_issue.value}\nbase-at=${result.baseAt}\n`);
        }
      })
      .catch((error) => {
        console.error(`upkeep gate: ${error.message.split("\n")[0]}`);
        process.exit(1);
      });
  } else {
    console.error("usage: upkeep.mjs detect --before <sha> --after <sha> [--root <dir>] | gate [--root <dir>]");
    process.exit(2);
  }
}
