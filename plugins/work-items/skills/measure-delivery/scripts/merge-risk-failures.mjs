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

import { execFileSync, spawnSync } from "node:child_process";
import { existsSync, readFileSync, realpathSync, writeFileSync } from "node:fs";
import { fileURLToPath } from "node:url";

const { RateLimited, runGh, seamBash } = await import(_pluginUrl("lib/gh-run.mjs").href);

export const MIN_FAILURES = 5;
export const CALL_BUDGET = 200;
export const SLICE_DAYS = 7;
export const SEARCH_CAP = 1000;
export const SPLIT_THRESHOLD = 950;
export const MIN_SLICE_SECONDS = 60;
const SIGNALS = ["demotion", "canary", "revert", "any"];
const DEMOTION_SIGNALS = new Set(["schedule", "dispatch", "read-back"]);
const DEFAULT_CONVENTION_HOME = "docs/conventions";
const HELPER_NO_HOME = new Set([1, 4, 5]);
const HELPER_FAIL = 3;
const RESOLVER_SCRIPT = _pluginPath("lib/resolve-convention-home.sh");

const SHA = /^[0-9a-f]{40}$/;
const MARKER =
  /^<!-- merge-risk-line head=([0-9a-f]{40})(?: lane=([a-z][a-z0-9-]{0,63}) run=([1-9][0-9]{0,19}))? -->$/;
const RATED = /^Merge-Risk: max=(?:LOW|MEDIUM|HIGH|CRITICAL) demote=(true|false)(?:\s|$)/;
const RECORD =
  /^<!-- (babysit-merge-demotion|post-merge-failure) sha=([0-9a-f]{40}) signal=(schedule|dispatch|canary|revert|read-back) -->$/;
const firstLine = (text) => String(text ?? "").split(/\r?\n/)[0];

export function resolveConventionHome(dir, { helper = RESOLVER_SCRIPT, ref = null } = {}) {
  const bash = seamBash() ?? "bash";
  const args = [helper, "--root", dir, ...(ref ? ["--ref", ref] : [])];
  const done = spawnSync(bash, args, { encoding: "utf8", timeout: 15_000, windowsHide: true });
  if (done.status === 0 && done.stdout.trim()) return { home: done.stdout.trim(), problem: null };
  if (HELPER_NO_HOME.has(done.status)) return { home: DEFAULT_CONVENTION_HOME, problem: null };
  if (done.status === HELPER_FAIL)
    return { home: DEFAULT_CONVENTION_HOME, problem: done.stderr.trim() };
  const how =
    done.error?.message ?? `exit ${done.status}: ${done.stderr.trim().split(/\r?\n/).at(-1) ?? ""}`;
  return {
    home: DEFAULT_CONVENTION_HOME,
    problem: `the convention-home helper did not run (${how})`,
  };
}

export function pipelineConfigPath(dir, opts = {}) {
  const { home, problem } = resolveConventionHome(dir, opts);
  if (problem) throw new Error(`convention-home resolution failed: ${problem}`);
  return `${home.replace(/\/+$/, "")}/pr-pipeline.yaml`;
}

export function readMarker(comments, bot, head) {
  const isApp = (actor) => actor?.__typename === "Bot" && actor.login === bot;
  const newest = (comments ?? [])
    .filter(
      (c) =>
        isApp(c?.author) &&
        !(c.lastEditedAt && !isApp(c.editor)) &&
        MARKER.exec(firstLine(c.body))?.[1] === head,
    )
    .sort((a, b) => String(a.createdAt).localeCompare(String(b.createdAt)))
    .at(-1);
  if (!newest) return null;
  const [, , lane = null, run = null] = MARKER.exec(firstLine(newest.body));
  const rated = RATED.exec(String(newest.body).split(/\r?\n/)[1] ?? "");
  return { demote: rated ? rated[1] === "true" : null, lane, run };
}

export function squashRating(body) {
  const lines = String(body ?? "").split(/\r?\n/);
  const at = lines.findLastIndex((line) => line.startsWith("Merge-Risk: "));
  if (at < 0) return null;
  const end = lines.findIndex((line, i) => i > at && line.trim() === "");
  const rated = RATED.exec(lines.slice(at, end < 0 ? undefined : end).join(" "));
  return rated ? rated[1] === "true" : null;
}

const REVERT_SUBJECT = /^Revert "|^revert(\([^)]*\))?!?: /;
const stripOwnRef = (subject) => subject.replace(/ *\(#[0-9]+\)$/, "");

export function revertsOf({ subject, body }) {
  const shas = [
    ...new Set(
      [...String(body).matchAll(/This reverts (?:commit )?([0-9a-f]{40})/g)].map((m) => m[1]),
    ),
  ];
  if (shas.length) return { shas, prs: [], subjects: [] };
  if (!REVERT_SUBJECT.test(subject)) return null;
  const prs = [
    ...[
      ...String(body).matchAll(
        /(?:^|[^A-Za-z0-9_])reverts[ \t]+(?:[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+)?#([0-9]+)/gi,
      ),
    ].map((m) => Number(m[1])),
    ...[...stripOwnRef(subject).matchAll(/\(#([0-9]+)/g)].map((m) => Number(m[1])),
  ];
  if (prs.length) return { shas: [], prs: [...new Set(prs)], subjects: [] };
  const quoted = /^Revert "(.*)"/.exec(subject)?.[1];
  if (quoted !== undefined) return { shas: [], prs: [], subjects: [quoted] };
  const rest = subject.replace(REVERT_SUBJECT, "").trimStart();
  const inner = /"(.*)"/.exec(rest)?.[1];
  return {
    shas: [],
    prs: [],
    subjects: [...new Set([inner, rest, stripOwnRef(rest)].filter((s) => s !== undefined))],
  };
}

export function parseRecordMarker(line) {
  const match = RECORD.exec(String(line ?? ""));
  return match && { kind: match[1], sha: match[2], signal: match[3] };
}

export function readRecord(body) {
  const lines = String(body ?? "").split(/\r?\n/);
  const marker = parseRecordMarker(lines[0]);
  if (!marker) return null;
  const prs = lines
    .flatMap((line) => /^- Pull request: \S*\/pull\/([0-9]+)/.exec(line)?.[1] ?? [])
    .map(Number);
  const range = lines.flatMap((line) => /^ +- .*`([0-9a-f]{40})`/.exec(line)?.[1] ?? []);
  const also = lines.flatMap((line) =>
    line.startsWith("- Also charged by this run: ")
      ? [...line.matchAll(/`([0-9a-f]{40})`/g)].map((m) => m[1])
      : [],
  );
  if (also.length) range.push(marker.sha, ...also);
  return { signal: marker.signal, sha: marker.sha, prs, range };
}

const ratio = (part, whole) => (whole === 0 ? null : Math.round((part / whole) * 10000) / 10000);
const COLUMNS = [
  "rated",
  "demotion",
  "demotion_in_range",
  "canary",
  "canary_in_range",
  "revert",
  "any",
];
const empty = () => Object.fromEntries(COLUMNS.map((k) => [k, 0]));
const emptyPair = () => ({ true: empty(), false: empty() });

export function compute({ since, until, commits, markers, records }) {
  const markerOf = new Map(markers.map((m) => [m.merge, m]));
  let unrated = 0;
  const rated = [];
  for (const c of commits) {
    if (c.ct < since || c.ct >= until) continue;
    const marker = markerOf.get(c.sha);
    const demote = marker?.demote ?? c.demote;
    if (demote === null || demote === undefined) {
      if (marker) unrated += 1;
      continue;
    }
    rated.push({ ...c, demote, lane: marker?.lane ?? null });
  }
  const demotions = records.filter((r) => DEMOTION_SIGNALS.has(r.signal));
  const canaries = records.filter((r) => r.signal === "canary");
  const hit = (merge, named) => ({
    alone: named.some(
      (r) => r.range.length === 0 && (r.sha === merge.sha || r.prs.includes(merge.pr)),
    ),
    inRange: named.some((r) => r.range.includes(merge.sha)),
  });
  const reverts = commits.filter((k) => k.reverts);
  const reverted = (merge) =>
    reverts.some(
      (k) =>
        k.sha !== merge.sha &&
        k.ct >= merge.ct &&
        (k.reverts.shas.includes(merge.sha) ||
          k.reverts.prs.includes(merge.pr) ||
          k.reverts.subjects.some((s) => s === merge.subject || s === stripOwnRef(merge.subject))),
    );
  const groups = emptyPair();
  const byLane = {};
  for (const merge of rated) {
    const demotion = hit(merge, demotions);
    const canary = hit(merge, canaries);
    const revert = reverted(merge);
    const targets = [groups[merge.demote]];
    if (merge.lane) targets.push((byLane[merge.lane] ??= emptyPair())[merge.demote]);
    for (const g of targets) {
      g.rated += 1;
      g.demotion += demotion.alone;
      g.demotion_in_range += !demotion.alone && demotion.inRange;
      g.canary += canary.alone;
      g.canary_in_range += !canary.alone && canary.inRange;
      g.revert += revert;
      g.any += demotion.alone || canary.alone || revert;
    }
  }
  const compare = Object.fromEntries(
    SIGNALS.map((s) => [
      s,
      groups.true[s] >= MIN_FAILURES && groups.false[s] >= MIN_FAILURES
        ? {
            true: ratio(groups.true[s], groups.true.rated),
            false: ratio(groups.false[s], groups.false.rated),
          }
        : "not enough failures to compare",
    ]),
  );
  return {
    min_failures: MIN_FAILURES,
    rated: rated.length,
    unrated,
    groups,
    compare,
    by_lane: byLane,
    without_lane: rated.filter((m) => !m.lane).length,
  };
}

const table = (rows) => [
  `| group | ${COLUMNS.join(" | ")} |`,
  `|${" --- |".repeat(COLUMNS.length + 1)}`,
  ...rows.map(([name, g]) => `| ${name} | ${COLUMNS.map((k) => g[k]).join(" | ")} |`),
];

export function renderMarkdown(result) {
  const out = [
    `Rated merges: ${result.rated} (${result.unrated} more armed unrated). Rates need ${result.min_failures} failures in each group.`,
    "",
  ];
  out.push(
    ...table([
      ["demote=true", result.groups.true],
      ["demote=false", result.groups.false],
    ]),
    "",
  );
  for (const s of SIGNALS) {
    const c = result.compare[s];
    out.push(
      `- ${s}: ${typeof c === "string" ? c : `demote=true ${c.true}, demote=false ${c.false}`}`,
    );
  }
  const lanes = Object.entries(result.by_lane);
  if (lanes.length) {
    out.push("", `Per lane (${result.without_lane} rated merges name no lane):`, "");
    out.push(
      ...table(
        lanes.flatMap(([lane, g]) => [
          [`${lane} demote=true`, g.true],
          [`${lane} demote=false`, g.false],
        ]),
      ),
    );
  }
  return `${out.join("\n")}\n`;
}

export { RateLimited };

let calls = 0;

function gh(args, { raw = false, cwd } = {}) {
  if (calls >= CALL_BUDGET) throw new Error(`the call budget of ${CALL_BUDGET} is spent`);
  calls += 1;
  const text = runGh(args, { cwd, maxBuffer: 1 << 28, tag: "merge-risk-failures" });
  return raw ? text : JSON.parse(text);
}

const SEARCH = `query($q: String!, $after: String) {
  search(type: ISSUE, query: $q, first: 20, after: $after) {
    issueCount pageInfo { hasNextPage endCursor }
    nodes { ... on PullRequest { number mergedAt headRefOid mergeCommit { oid }
      comments(last: 100) { totalCount nodes { author { __typename login } editor { __typename login } lastEditedAt createdAt body } } } }
  }
}`;

const day = (epoch) => new Date(epoch * 1000).toISOString().slice(0, 10);
export function dayEpoch(text) {
  const ms = /^\d{4}-\d{2}-\d{2}$/.test(text) ? Date.parse(`${text}T00:00:00Z`) : NaN;
  return Number.isFinite(ms) && day(ms / 1000) === text ? ms / 1000 : null;
}
const iso = (epoch) => new Date(epoch * 1000).toISOString().replace(".000Z", "Z");

export function searchMergedSlices({
  since,
  until,
  buildQuery,
  fetchPage,
  sliceSeconds = SLICE_DAYS * 86400,
  splitThreshold = SPLIT_THRESHOLD,
  searchCap = SEARCH_CAP,
  minSliceSeconds = MIN_SLICE_SECONDS,
  onNode,
  onTruncated,
}) {
  const stack = [];
  for (let from = since; from < until; from += sliceSeconds) {
    stack.push([from, Math.min(from + sliceSeconds, until)]);
  }
  stack.reverse();
  const seenPrs = new Set();
  while (stack.length) {
    const [from, to] = stack.pop();
    const q = buildQuery(iso(from), iso(to - 1));
    const first = fetchPage(q, null);
    if (first.issueCount >= splitThreshold) {
      const span = to - from;
      if (span > minSliceSeconds) {
        const mid = Math.floor((from + to) / 2);
        if (mid > from && mid < to) {
          stack.push([mid, to], [from, mid]);
          continue;
        }
      }
      if (first.issueCount >= searchCap) {
        onTruncated(
          `${q}: ${first.issueCount} pull requests, of which a search reads ${searchCap}`,
        );
      }
    }
    let page = first;
    for (;;) {
      for (const node of page.nodes ?? []) {
        if (node?.number !== undefined) {
          if (seenPrs.has(node.number)) continue;
          seenPrs.add(node.number);
        }
        onNode(node);
      }
      if (!page.pageInfo?.hasNextPage) break;
      page = fetchPage(q, page.pageInfo.endCursor);
    }
  }
}

export function readMergeAgentIdentity(yaml) {
  return (
    /^merge:\n(?:[ \t]+(?:[^ \t\n][^\n]*)?\n|\n)*?[ \t]+agent-identity: ([A-Za-z0-9-]+)\[bot\]\s*$/m.exec(
      yaml,
    )?.[1] ?? null
  );
}

export function fetchSnapshot({ dir, branch, repo, since, until, ghCall = gh, configPath } = {}) {
  const truncated = [];
  const log = execFileSync(
    "git",
    [
      "-C",
      dir,
      "log",
      "--first-parent",
      `--since=@${since}`,
      "--format=%H%x1f%ct%x1f%s%x1f%b%x1e",
      branch,
    ],
    { encoding: "utf8", maxBuffer: 1 << 28 },
  );
  const commits = log
    .split("\x1e")
    .map((r) => r.replace(/^\n/, ""))
    .filter(Boolean)
    .map((r) => {
      const [sha, ct, subject, body = ""] = r.split("\x1f");
      return {
        sha,
        ct: Number(ct),
        pr: Number(/\(#([0-9]+)\)$/.exec(subject)?.[1]) || null,
        subject,
        demote: squashRating(body),
        reverts: revertsOf({ subject, body }),
      };
    });
  const ref =
    typeof branch === "string" && (SHA.test(branch) || /^origin\/[A-Za-z0-9._/-]+$/.test(branch))
      ? branch
      : null;
  const cfgPath = configPath ?? pipelineConfigPath(dir, { ref });
  const yaml = ghCall(
    ["api", "-H", "Accept: application/vnd.github.raw", `repos/${repo}/contents/${cfgPath}`],
    { raw: true },
  );
  const identity = readMergeAgentIdentity(yaml);
  if (!identity) throw new Error(`${cfgPath} names no merge.agent-identity`);
  const markers = [];
  searchMergedSlices({
    since,
    until,
    buildQuery: (fromIso, toIso) =>
      `repo:${repo} is:pr is:merged author:app/${identity} merged:${fromIso}..${toIso}`,
    fetchPage: (q, after) =>
      ghCall([
        "api",
        "graphql",
        "-f",
        `query=${SEARCH}`,
        "-f",
        `q=${q}`,
        ...(after ? ["-f", `after=${after}`] : []),
      ]).data.search,
    onNode: (pr) => {
      const merge = pr.mergeCommit?.oid;
      if (!SHA.test(String(merge))) return;
      if (pr.comments.totalCount > 100)
        truncated.push(`#${pr.number}: only its newest 100 comments were read`);
      const marker = readMarker(pr.comments.nodes, identity, pr.headRefOid);
      if (marker) markers.push({ pr: pr.number, merge, ...marker });
    },
    onTruncated: (msg) => truncated.push(msg),
  });
  const records = [];
  for (const creator of ["github-actions[bot]", `${identity}[bot]`]) {
    for (let page = 1; ; page += 1) {
      const batch = ghCall([
        "api",
        `repos/${repo}/issues?state=all&creator=${encodeURIComponent(creator)}&since=${new Date(since * 1000).toISOString()}&per_page=100&page=${page}`,
      ]);
      for (const issue of batch) {
        const record = issue.pull_request ? null : readRecord(issue.body);
        if (record) records.push(record);
      }
      if (batch.length < 100) break;
    }
  }
  return { schema: 1, repo, branch, since, until, truncated, commits, markers, records };
}

class UsageError extends Error {}

function parseArgs(argv, now) {
  const opts = { action: "run", dir: ".", format: "json" };
  const rest = [...argv];
  if (rest[0] === "fetch") opts.action = rest.shift();
  const keys = {
    "--repo": "dir",
    "--branch": "branch",
    "--since": "since",
    "--until": "until",
    "--format": "format",
    "--snapshot": "snapshot",
    "--out": "out",
  };
  while (rest.length) {
    const flag = rest.shift();
    const value = rest.shift();
    if (!keys[flag] || value === undefined)
      throw new UsageError(`unknown argument or missing value: ${flag}`);
    opts[keys[flag]] = value;
  }
  if (!["json", "md"].includes(opts.format)) throw new UsageError("--format is json or md");
  if (opts.action === "fetch" && !opts.out) throw new UsageError("fetch needs --out FILE");
  const epoch = (d, flag) => {
    const seconds = dayEpoch(d);
    if (seconds === null) throw new UsageError(`${flag} must be a YYYY-MM-DD date`);
    return seconds;
  };
  opts.until = opts.until ? epoch(opts.until, "--until") + 86400 : Math.floor(now / 1000);
  opts.since = opts.since
    ? epoch(opts.since, "--since")
    : Math.floor((opts.until - 84 * 86400) / 86400) * 86400;
  if (!(opts.since < opts.until)) throw new UsageError("--since must come before --until");
  return opts;
}

export function main(argv, now = Date.now()) {
  let opts;
  try {
    opts = parseArgs(argv, now);
  } catch (error) {
    console.error(`merge-risk-failures: ${error.message}`);
    return 2;
  }
  try {
    let snapshot;
    if (opts.snapshot) snapshot = JSON.parse(readFileSync(opts.snapshot, "utf8"));
    else {
      const branch =
        opts.branch ??
        execFileSync(
          "git",
          ["-C", opts.dir, "symbolic-ref", "--quiet", "--short", "refs/remotes/origin/HEAD"],
          { encoding: "utf8" },
        ).trim();
      const repo = gh(["repo", "view", "--json", "nameWithOwner"], { cwd: opts.dir }).nameWithOwner;
      snapshot = fetchSnapshot({
        dir: opts.dir,
        branch,
        repo,
        since: opts.since,
        until: opts.until,
      });
      console.error(`merge-risk-failures: ${calls} gh calls`);
    }
    if (opts.action === "fetch") {
      writeFileSync(opts.out, JSON.stringify(snapshot));
      return 0;
    }
    const result = {
      since: day(snapshot.since),
      until: day(snapshot.until - 1),
      truncated: snapshot.truncated ?? [],
      ...compute(snapshot),
    };
    process.stdout.write(
      opts.format === "md"
        ? `Window ${result.since} to ${result.until}.\n${result.truncated.map((t) => `PARTIAL: ${t}\n`).join("")}${renderMarkdown(result)}`
        : `${JSON.stringify(result, null, 2)}\n`,
    );
    return 0;
  } catch (error) {
    console.error(
      `merge-risk-failures: ${error instanceof RateLimited ? "rate limited, stopped: " : ""}${error.message} (after ${calls} gh calls)`,
    );
    return error instanceof RateLimited ? 3 : 1;
  }
}

if (
  existsSync(process.argv[1] ?? "") &&
  fileURLToPath(import.meta.url) === realpathSync(process.argv[1])
)
  process.exitCode = main(process.argv.slice(2));
