import { COMPARE_FILES } from "./compare.mjs";
import { BRANCH, isSha } from "./github-syntax.mjs";
import { LINK, pages } from "./github-transport.mjs";

export const REVIEW_LANES = [
  [
    "pr-review-hosted.yml",
    [
      "PR Review / review-status",
      "pr-review / review-status",
      "PR Review / Status",
      "pr-review / Status",
      "PR Review / Publish Review",
      "pr-review / Publish Review",
    ],
  ],
  [
    "pr-review-security-hosted.yml",
    [
      "PR Review Security / review-status",
      "pr-review-security / review-status",
      "PR Review Security / Status",
      "pr-review-security / Status",
      "PR Review Security / Publish Review",
      "pr-review-security / Publish Review",
    ],
  ],
];
const HOLD_NOTICE = /^claude-lane-hold lane=[a-z-]+ sha=([0-9a-f]{40}) criteria=([a-z,-]+) label=/;

export function laneChange(compare) {
  const files = compare?.files;
  if (!Array.isArray(files)) return "no file list";
  if (files.length >= COMPARE_FILES) return "too many files";
  const lanes = REVIEW_LANES.map(([file]) => `.github/workflows/${file}`);
  return files.some((f) => lanes.includes(f?.filename)) ? "a review-lane workflow" : null;
}

// https://docs.github.com/en/rest/repos/contents#get-repository-content
const DIRECTORY_CAP = 1000;

const shasOf = (entries) =>
  Array.isArray(entries) && entries.length < DIRECTORY_CAP
    ? new Map(entries.map((entry) => [String(entry?.name), String(entry?.sha)]))
    : null;

export function laneChangeListed(compare, from, to) {
  const why = laneChange(compare);
  const ends = [shasOf(from), shasOf(to)];
  if (why !== "too many files" || !isSha(compare?.merge_base_commit?.sha) || ends.includes(null))
    return why;
  return REVIEW_LANES.some(([file]) => ends[0].get(file) !== ends[1].get(file))
    ? "a review-lane workflow"
    : null;
}

export async function laneChangeIn(read, repo, compare, head) {
  const why = laneChange(compare);
  const from = compare?.merge_base_commit?.sha;
  if (why !== "too many files" || !isSha(from) || !isSha(head)) return why;
  const listing = (ref) => read("GET", `/repos/${repo}/contents/.github/workflows?ref=${ref}`);
  return laneChangeListed(compare, await listing(from), await listing(head));
}

export function costNotices(annotations, head, at) {
  return (Array.isArray(annotations) ? annotations : []).flatMap((a) => {
    const notice =
      a?.annotation_level === "notice" ? HOLD_NOTICE.exec(String(a.message ?? "")) : null;
    return notice && notice[1] === head && notice[2].split(",").includes("cost")
      ? [{ sha: notice[1], at }]
      : [];
  });
}

export function decidedHead(notices, at) {
  const cutoff = Date.parse(at);
  const before = notices.filter((n) => Date.parse(n.at) < cutoff);
  const newest = Math.max(...before.map((n) => Date.parse(n.at)));
  const heads = new Set(before.filter((n) => Date.parse(n.at) === newest).map((n) => n.sha));
  return heads.size === 1 ? [...heads][0] : null;
}

export function unranHead(activity, ran, decided, at) {
  if (!Array.isArray(activity)) {
    return "the branch's push history is unreadable";
  }
  if (!Array.isArray(ran) || ran.length !== REVIEW_LANES.length || !ran.every(Array.isArray)) {
    return "the lane runs do not cover every review lane";
  }
  const moves = [];
  for (const move of activity) {
    const after = String(move?.after ?? "");
    if (isSha(after) && !/^0{40}$/.test(after)) {
      const made = Date.parse(move.timestamp);
      if (!Number.isFinite(made)) {
        return "the branch's push history is unreadable";
      }
      moves.push({ after, made });
    }
  }
  const cutoff = Date.parse(at);
  const before = moves.filter((m) => m.made < cutoff);
  const last = Math.max(...before.filter((m) => m.after === decided).map((m) => m.made));
  if (!Number.isFinite(last)) {
    return `the branch shows no push of ${decided} before the decision`;
  }
  const gap = before.find(
    (m) => m.after !== decided && m.made >= last && !ran.every((heads) => heads.includes(m.after)),
  );
  return gap
    ? `${gap.after} was pushed after the decided head with no run of every review lane before the decision`
    : null;
}

async function collectRunJobNotices({ read, repo, runId, checks, head, cutoff, notices }) {
  for (const job of await pages(
    read,
    `/repos/${repo}/actions/runs/${runId}/jobs?filter=all`,
    "jobs",
  )) {
    if (checks.includes(job?.name) && Date.parse(job.completed_at) < cutoff) {
      notices.push(
        ...costNotices(
          await pages(read, `/repos/${repo}/check-runs/${job.id}/annotations`),
          head,
          job.completed_at,
        ),
      );
    }
  }
}

async function collectLaneNotices({
  read,
  repo,
  branch,
  base,
  cutoff,
  vetted,
  file,
  checks,
  notices,
}) {
  const runs = await pages(
    read,
    `/repos/${repo}/actions/workflows/${file}/runs?event=pull_request&branch=${encodeURIComponent(branch)}`,
    "workflow_runs",
  );
  const heads = [];
  for (const run of runs) {
    if (run?.head_repository?.full_name !== repo || !(Date.parse(run.created_at) < cutoff))
      continue;
    const head = String(run.head_sha ?? "");
    if (!isSha(head)) return null;
    heads.push(head);
    if (!vetted.has(head)) {
      if (
        (await laneChangeIn(
          read,
          repo,
          await read("GET", `/repos/${repo}/compare/${base}...${head}`),
          head,
        )) !== null
      )
        return null;
      vetted.add(head);
    }
    await collectRunJobNotices({ read, repo, runId: run.id, checks, head, cutoff, notices });
  }
  return heads;
}

export async function noticedHead(read, repo, branch, base, at) {
  const cutoff = Date.parse(at);
  if (!Number.isFinite(cutoff) || typeof branch !== "string" || !BRANCH.test(branch)) {
    return null;
  }
  const notices = [];
  const vetted = new Set();
  const ran = [];
  for (const [file, checks] of REVIEW_LANES) {
    const heads = await collectLaneNotices({
      read,
      repo,
      branch,
      base,
      cutoff,
      vetted,
      file,
      checks,
      notices,
    });
    if (heads === null) return null;
    ran.push(heads);
  }
  const decided = decidedHead(notices, at);
  if (decided === null) {
    return null;
  }
  return unranHead(await branchActivity(read, repo, branch), ran, decided, at) === null
    ? decided
    : null;
}

export const ACTIVITY_PAGES = 20;

export async function branchActivity(read, repo, branch) {
  const path = `/repos/${repo}/activity?ref=${encodeURIComponent(`refs/heads/${branch}`)}&direction=desc&per_page=100`;
  const rows = [];
  const cursors = new Set();
  for (let after = null; cursors.size < ACTIVITY_PAGES; ) {
    const page = await read("GET", after === null ? path : `${path}&after=${after}`);
    if (!Array.isArray(page)) {
      return null;
    }
    rows.push(...page);
    if (page.length < 100) {
      return rows;
    }
    const next = /<([^>]*)>;\s*rel="next"/.exec(String(page[LINK] ?? ""));
    if (!next) {
      throw new Error("the branch's push history has a full page with no next link");
    }
    after = /[?&]after=([^&#]+)/.exec(next[1])?.[1];
    if (!after || cursors.has(after)) {
      throw new Error("the branch's push history names no new page");
    }
    cursors.add(after);
  }
  throw new Error(`the branch's push history runs past ${ACTIVITY_PAGES} pages`);
}
