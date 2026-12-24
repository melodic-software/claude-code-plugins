import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

import { ghFailure } from "../../publish-promotion-evidence.mjs";

export const REC = JSON.parse(
  readFileSync(join(dirname(fileURLToPath(import.meta.url)), "recorded.json"), "utf8"),
);
export const REPO = "melodic-software/claude-code-plugins";
export const LANE = "lane-bot[bot]";
export const MISSED = "ai-review: missed-blocking";
export const GATE = [REC.checkRun.name, REC.status.context];
export const FULL = "pr-require-checks.yml";
export const CANARY = "post-merge-detect-silent-revert.yml";

export const shaOf = (number) => number.toString(16).padStart(40, "0");
export const later = (at, minutes) =>
  new Date(Date.parse(at) + minutes * 60_000).toISOString().replace(".000Z", "Z");

export const actorOf = (login) =>
  login === null
    ? null
    : login.endsWith("[bot]")
      ? { __typename: "Bot", login: login.slice(0, -5) }
      : { __typename: "User", login };
export const page1 = (nodes, hasNextPage = false) => ({ pageInfo: { hasNextPage }, nodes });

export function pr(
  number,
  mergedAt,
  {
    rung,
    labels = [],
    merger = LANE,
    title = REC.pullListItem.title,
    body = REC.pullListItem.body,
    timeline = [],
    patch = {},
    base = "main",
    head = shaOf(number + 0x100000),
  } = {},
) {
  const names = labels.map((name) => ({ name }));
  return {
    pinRung: rung,
    graph: {
      ...REC.pullGraph.data.repository.pullRequest,
      number,
      headRefOid: head,
      mergedAt,
      mergeCommit: { oid: shaOf(number) },
      mergedBy: actorOf(merger),
      timelineItems: page1(timeline),
      autoMerge: { nodes: [] },
      author: actorOf(LANE),
      isCrossRepository: false,
      ...patch,
    },
    list: {
      ...REC.pullListItem,
      base: { ...REC.pullListItem.base, ref: base },
      number,
      title,
      body,
      labels: names,
      created_at: later(mergedAt, -60),
      merged_at: mergedAt,
      updated_at: later(mergedAt, 1),
      merge_commit_sha: shaOf(number),
    },
  };
}

export const wfRun = (
  id,
  event,
  sha,
  created,
  {
    conclusion = "success",
    status = "completed",
    attempt = 1,
    actor = "github-merge-queue[bot]",
    triggering = actor,
    updated = later(created, 8),
  } = {},
) => ({
  ...REC.workflowRun,
  id,
  event,
  head_sha: sha,
  created_at: created,
  updated_at: updated,
  status,
  conclusion: status === "completed" ? conclusion : null,
  run_attempt: attempt,
  actor: { login: actor },
  triggering_actor: { login: triggering },
});

export const pinComment = (sha, rung) => ({
  author: actorOf(LANE),
  body: `<!-- babysit-merge-pin sha=${sha}${rung ? ` rung=${rung}` : ""} -->\nThe unattended merge path is about to ask GitHub to enqueue this pull request at head \`${sha}\`. GitHub can still refuse it after accepting the request.`,
  lastEditedAt: null,
});
export const demotionIssue = (
  number,
  createdAt,
  {
    author = "github-actions[bot]",
    body = REC.demotionIssue.body,
    updatedAt = createdAt,
    comments = [],
    edits = [],
    editCount = edits.length,
  } = {},
) => ({
  ...REC.demotionIssue,
  number,
  author,
  comments,
  createdAt,
  updatedAt,
  body,
  userContentEdits: { totalCount: editCount, nodes: edits },
});
export const issueComment = (body, createdAt, login = "github-actions[bot]") => ({
  ...REC.issueComment,
  body,
  created_at: createdAt,
  user: { login, type: login.endsWith("[bot]") ? "Bot" : "User" },
});
export const issueItem = (number, created, { pull = false } = {}) => ({
  ...REC.issueListItem,
  number,
  created_at: created,
  pull_request: pull ? { url: `https://api.github.com/repos/${REPO}/pulls/${number}` } : null,
});
export function github({
  pulls = [],
  commits = [],
  checkRuns = {},
  statuses = {},
  issueEvents = {},
  reviews = {},
  issues = {},
  workflowRuns: explicitRuns = {},
  attempts = {},
  history,
  diverged = [],
  comments = {},
  noDefaultDispatch = false,
  bumpOnPage2,
  deletedRuns = [],
  demotionIssues = [],
  issueList = [],
  goneIssues = [],
  missingIssues = [],
  discussions = {},
  lateRuns = [],
  offBranch = [],
  onTop = [],
  unknownCompare = [],
  tip,
}) {
  const defaultDispatch = noDefaultDispatch
    ? []
    : pulls.map((p) =>
        wfRun(
          900000 + p.graph.number,
          "workflow_dispatch",
          p.graph.mergeCommit.oid,
          later(p.graph.mergedAt, 60),
          { actor: LANE },
        ),
      );
  const explicitIds = new Set(
    Object.values(explicitRuns)
      .flat()
      .map((r) => r.id),
  );
  const numbered = (runs) =>
    [...runs]
      .sort((a, b) => a.created_at.localeCompare(b.created_at) || a.id - b.id)
      .map((run, index) => ({ run_number: index + 1, ...run }))
      .filter((run) => !deletedRuns.includes(run.id));
  const workflowRuns = Object.fromEntries(
    Object.entries({
      ...explicitRuns,
      [FULL]: [
        ...defaultDispatch.filter((r) => !explicitIds.has(r.id)),
        ...(explicitRuns[FULL] ?? []),
      ],
    }).map(([file, runs]) => [file, numbered(runs)]),
  );
  const branch =
    history ??
    [...pulls]
      .sort((a, b) => a.graph.mergedAt.localeCompare(b.graph.mergedAt))
      .map((p) => p.graph.mergeCommit.oid);
  const page = (items, path) => {
    const n = Number(/[?&]page=(\d+)/.exec(path)[1]);
    return items.slice((n - 1) * 100, n * 100);
  };
  const runsFor = (number) =>
    checkRuns[number] ?? [
      {
        ...REC.checkRun,
        completed_at: later(pulls.find((p) => p.graph.number === number).graph.mergedAt, 5),
      },
    ];
  return (path, graphql) => {
    if (path === "graphql") {
      assert.deepEqual([graphql.variables.owner, graphql.variables.name], REPO.split("/"));
      assert.match(graphql.query, /^query\(/);
      assert.doesNotMatch(graphql.query, /mutation/);
      if (/pullRequest\(number:\$number\)\{comments\(/.test(graphql.query)) {
        const pull = pulls.find((p) => p.graph.number === graphql.variables.number);
        const all = comments[graphql.variables.number] ?? [
          pinComment(pull.graph.headRefOid, pull.pinRung),
        ];
        const n = Number(graphql.variables.c ?? 0);
        const nodes = all.slice(n * 100, (n + 1) * 100);
        const more = all.length > (n + 1) * 100;
        return {
          data: {
            repository: {
              pullRequest: {
                comments: {
                  ...REC.commentsPage.data.repository.pullRequest.comments,
                  pageInfo: { hasNextPage: more, endCursor: more ? String(n + 1) : null },
                  nodes,
                },
              },
            },
          },
        };
      }
      if (/issues\(/.test(graphql.query)) {
        const author = graphql.variables.author.toLowerCase();
        const nodes = demotionIssues
          .filter(
            (i) =>
              i.author.toLowerCase() === author &&
              Date.parse(i.updatedAt) >= Date.parse(graphql.variables.since),
          )
          .map(({ author: _, comments: __, ...node }) => node);
        return {
          data: {
            repository: { issues: { pageInfo: { hasNextPage: false, endCursor: null }, nodes } },
          },
        };
      }
      if (/discussion\(number:/.test(graphql.query)) {
        const n = graphql.variables.number;
        if (n in discussions)
          return { data: { repository: { discussion: { author: actorOf(discussions[n]) } } } };
        const missing = {
          data: { repository: { discussion: null } },
          errors: [
            {
              type: "NOT_FOUND",
              path: ["repository", "discussion"],
              message: `Could not resolve to a Discussion with the number of ${n}.`,
            },
          ],
        };
        return ghFailure(
          path,
          graphql,
          JSON.stringify(missing),
          `gh: ${missing.errors[0].message}\n`,
        );
      }
      const found = pulls.find((p) => p.graph.number === graphql.variables.number);
      return found ? { data: { repository: { pullRequest: found.graph } } } : REC.pullNotFound;
    }
    if (path === `repos/${REPO}`) return REC.repo;
    const prefix = `repos/${REPO}/`;
    assert.ok(path.startsWith(prefix), path);
    const rest = path.slice(prefix.length);
    let m;
    if (
      (m =
        /^pulls\?state=closed(?:&base=([\w.-]+))?&sort=(created|updated)&direction=(asc|desc)&/.exec(
          rest,
        ))
    ) {
      if (bumpOnPage2 && /[?&]page=2\b/.test(rest))
        pulls.find((p) => p.list.number === bumpOnPage2).list.updated_at = "2026-10-04T00:00:00Z";
      const key = m[2] === "created" ? "created_at" : "updated_at";
      const sign = m[3] === "asc" ? 1 : -1;
      const listed = pulls.map((p) => p.list).filter((p) => !m[1] || p.base.ref === m[1]);
      return page(
        listed.sort((a, b) => sign * a[key].localeCompare(b[key])),
        rest,
      );
    }
    if ((m = /^issues\/(\d+)$/.exec(rest))) {
      if (goneIssues.includes(Number(m[1]))) {
        return ghFailure(
          path,
          undefined,
          REC.issueNotFound.stdout
            .replace("Not Found", "This issue was deleted")
            .replace('"404"', '"410"'),
          "gh: This issue was deleted (HTTP 410)\n",
        );
      }
      if (missingIssues.includes(Number(m[1])) || m[1] in discussions)
        return ghFailure(path, undefined, REC.issueNotFound.stdout, REC.issueNotFound.stderr);
      return issues[m[1]];
    }
    if (/^issues\?state=all&sort=created&direction=desc&/.test(rest)) {
      return page(
        [...issueList].sort(
          (a, b) => b.created_at.localeCompare(a.created_at) || b.number - a.number,
        ),
        rest,
      );
    }
    if ((m = /^pulls\/(\d+)\/reviews\?/.exec(rest))) return page(reviews[m[1]] ?? [], rest);
    if (/^commits\?since=[^&]+&until=[^&]+&/.test(rest)) return page(commits, rest);
    if ((m = /^commits\/([0-9a-f]{40})\/check-runs\?/.exec(rest))) {
      const runs = runsFor(parseInt(m[1], 16)).filter(
        (r) => /[?&]filter=all\b/.test(rest) || !r.superseded,
      );
      return { total_count: runs.length, check_runs: page(runs, rest) };
    }
    if ((m = /^commits\/([0-9a-f]{40})\/pulls$/.exec(rest))) {
      if (!branch.includes(m[1]))
        return ghFailure(path, undefined, REC.commitNotFound.stdout, REC.commitNotFound.stderr);
      return pulls
        .filter((p) => p.graph.mergeCommit.oid === m[1])
        .map((p) => ({
          number: p.graph.number,
          merged_at: p.graph.mergedAt,
          merge_commit_sha: m[1],
        }));
    }
    if ((m = /^commits\/([0-9a-f]{40})\/statuses\?/.exec(rest)))
      return page(statuses[parseInt(m[1], 16)] ?? [], rest);
    if ((m = /^issues\/(\d+)\/events\?/.exec(rest))) return page(issueEvents[m[1]] ?? [], rest);
    if ((m = /^issues\/(\d+)\/comments\?/.exec(rest)))
      return page(demotionIssues.find((i) => i.number === Number(m[1]))?.comments ?? [], rest);
    if (
      (m =
        /^actions\/workflows\/([\w.-]+)\/runs\?event=(\w+)&branch=main&created=%3E%3D[^&]+&/.exec(
          rest,
        ))
    ) {
      const runs = (workflowRuns[m[1]] ?? []).filter((r) => r.event === m[2]);
      return { total_count: runs.length, workflow_runs: page(runs, rest) };
    }
    if (
      (m = /^actions\/workflows\/([\w.-]+)\/runs\?created=([^&]+)&per_page=(\d+)&page=(\d+)$/.exec(
        rest,
      ))
    ) {
      // With `created`, GitHub returns at most 1,000 results per search:
      // https://docs.github.com/en/rest/actions/workflow-runs#list-workflow-runs-for-a-workflow
      const [lo, hi] = decodeURIComponent(m[2]).split("..").map(Date.parse);
      const [size, n] = [Number(m[3]), Number(m[4])];
      if (size * n > 1000) return { total_count: 0, workflow_runs: [] };
      const runs = (workflowRuns[m[1]] ?? [])
        .filter(
          (r) =>
            Date.parse(r.created_at) >= lo &&
            Date.parse(r.created_at) <= hi &&
            !(n === 1 && lateRuns.includes(r.id)),
        )
        .sort((a, b) => b.created_at.localeCompare(a.created_at) || a.id - b.id);
      return {
        total_count: Math.min(runs.length, 2500),
        workflow_runs: runs.slice((n - 1) * size, n * size),
      };
    }
    if ((m = /^actions\/runs\/(\d+)\/attempts\/(\d+)$/.exec(rest))) return attempts[m[1]][m[2]];
    if (rest === "git/ref/heads/main")
      return { ref: "refs/heads/main", object: { sha: tip === undefined ? branch.at(-1) : tip } };
    if ((m = /^compare\/([0-9a-f]{40})\.\.\.([0-9a-f]{40})\?/.exec(rest))) {
      if (unknownCompare.includes(m[1]) || unknownCompare.includes(m[2]))
        return { ...REC.compare, status: undefined };
      if (onTop.includes(m[1]))
        return { ...REC.compare, status: "behind", ahead_by: 0, total_commits: 0, commits: [] };
      if (offBranch.includes(m[2]) || onTop.includes(m[2]))
        return { ...REC.compare, status: "ahead", ahead_by: 1, total_commits: 1, commits: [] };
      if (offBranch.includes(m[1]))
        return { ...REC.compare, status: "diverged", ahead_by: 0, total_commits: 0, commits: [] };
      const [base, head] = [branch.indexOf(m[1]), branch.indexOf(m[2])];
      assert.ok(base >= 0 && head >= 0, `compare outside the recorded history: ${rest}`);
      const status = diverged.includes(m[2])
        ? "diverged"
        : head > base
          ? "ahead"
          : head === base
            ? "identical"
            : "behind";
      const ahead = head > base ? branch.slice(base + 1, head + 1).map((sha) => ({ sha })) : [];
      return {
        ...REC.compare,
        status,
        ahead_by: ahead.length,
        total_commits: ahead.length,
        commits: page(ahead, rest),
      };
    }
    throw new Error(`unrecorded gh api call: ${path}`);
  };
}
