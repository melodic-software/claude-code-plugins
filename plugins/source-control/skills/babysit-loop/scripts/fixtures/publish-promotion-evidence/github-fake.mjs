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
  const pullOf = (number) => pulls.find((p) => p.graph.number === number);
  const commentsPage = ({ number, c }) => {
    const pull = pullOf(number);
    const all = comments[number] ?? [pinComment(pull.graph.headRefOid, pull.pinRung)];
    const n = Number(c ?? 0);
    const more = all.length > (n + 1) * 100;
    return {
      data: {
        repository: {
          pullRequest: {
            comments: {
              ...REC.commentsPage.data.repository.pullRequest.comments,
              pageInfo: { hasNextPage: more, endCursor: more ? String(n + 1) : null },
              nodes: all.slice(n * 100, (n + 1) * 100),
            },
          },
        },
      },
    };
  };
  const issuesBy = ({ author, since }) => {
    const nodes = demotionIssues
      .filter(
        (i) =>
          i.author.toLowerCase() === author.toLowerCase() &&
          Date.parse(i.updatedAt) >= Date.parse(since),
      )
      .map(({ author: _, comments: __, ...node }) => node);
    return {
      data: {
        repository: { issues: { pageInfo: { hasNextPage: false, endCursor: null }, nodes } },
      },
    };
  };
  const discussion = ({ number }, graphql) => {
    if (number in discussions)
      return { data: { repository: { discussion: { author: actorOf(discussions[number]) } } } };
    const missing = {
      data: { repository: { discussion: null } },
      errors: [
        {
          type: "NOT_FOUND",
          path: ["repository", "discussion"],
          message: `Could not resolve to a Discussion with the number of ${number}.`,
        },
      ],
    };
    return ghFailure(
      "graphql",
      graphql,
      JSON.stringify(missing),
      `gh: ${missing.errors[0].message}\n`,
    );
  };
  const answerGraphql = (graphql) => {
    const { query, variables } = graphql;
    assert.deepEqual([variables.owner, variables.name], REPO.split("/"));
    assert.match(query, /^query\(/);
    assert.doesNotMatch(query, /mutation/);
    if (/pullRequest\(number:\$number\)\{comments\(/.test(query)) return commentsPage(variables);
    if (/issues\(/.test(query)) return issuesBy(variables);
    if (/discussion\(number:/.test(query)) return discussion(variables, graphql);
    const found = pullOf(variables.number);
    return found ? { data: { repository: { pullRequest: found.graph } } } : REC.pullNotFound;
  };

  const closedPulls = ([, base, sort, direction], rest) => {
    if (bumpOnPage2 && /[?&]page=2\b/.test(rest))
      pulls.find((p) => p.list.number === bumpOnPage2).list.updated_at = "2026-10-04T00:00:00Z";
    const key = sort === "created" ? "created_at" : "updated_at";
    const sign = direction === "asc" ? 1 : -1;
    const listed = pulls.map((p) => p.list).filter((p) => !base || p.base.ref === base);
    return page(
      listed.sort((a, b) => sign * a[key].localeCompare(b[key])),
      rest,
    );
  };
  const issue = ([, number], _, path) => {
    if (goneIssues.includes(Number(number)))
      return ghFailure(
        path,
        undefined,
        REC.issueNotFound.stdout
          .replace("Not Found", "This issue was deleted")
          .replace('"404"', '"410"'),
        "gh: This issue was deleted (HTTP 410)\n",
      );
    if (missingIssues.includes(Number(number)) || number in discussions)
      return ghFailure(path, undefined, REC.issueNotFound.stdout, REC.issueNotFound.stderr);
    return issues[number];
  };
  const issuesNewestFirst = (_, rest) =>
    page(
      [...issueList].sort(
        (a, b) => b.created_at.localeCompare(a.created_at) || b.number - a.number,
      ),
      rest,
    );
  const checkRunsOf = ([, sha], rest) => {
    const runs = runsFor(Number.parseInt(sha, 16)).filter(
      (r) => /[?&]filter=all\b/.test(rest) || !r.superseded,
    );
    return { total_count: runs.length, check_runs: page(runs, rest) };
  };
  const pullsOfCommit = ([, sha], _, path) => {
    if (!branch.includes(sha))
      return ghFailure(path, undefined, REC.commitNotFound.stdout, REC.commitNotFound.stderr);
    return pulls
      .filter((p) => p.graph.mergeCommit.oid === sha)
      .map((p) => ({
        number: p.graph.number,
        merged_at: p.graph.mergedAt,
        merge_commit_sha: sha,
      }));
  };
  const runsForEvent = ([, file, event], rest) => {
    const runs = (workflowRuns[file] ?? []).filter((r) => r.event === event);
    return { total_count: runs.length, workflow_runs: page(runs, rest) };
  };
  const runsCreatedIn = ([, file, range, perPage, pageNumber]) => {
    // With `created`, GitHub returns at most 1,000 results per search:
    // https://docs.github.com/en/rest/actions/workflow-runs#list-workflow-runs-for-a-workflow
    const [lo, hi] = decodeURIComponent(range).split("..").map(Date.parse);
    const [size, n] = [Number(perPage), Number(pageNumber)];
    if (size * n > 1000) return { total_count: 0, workflow_runs: [] };
    const runs = (workflowRuns[file] ?? [])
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
  };
  const compareOnBranch = (from, to, rest) => {
    const [base, head] = [branch.indexOf(from), branch.indexOf(to)];
    assert.ok(base >= 0 && head >= 0, `compare outside the recorded history: ${rest}`);
    const byPosition = { 1: "ahead", 0: "identical", "-1": "behind" }[Math.sign(head - base)];
    const ahead = head > base ? branch.slice(base + 1, head + 1).map((sha) => ({ sha })) : [];
    return {
      ...REC.compare,
      status: diverged.includes(to) ? "diverged" : byPosition,
      ahead_by: ahead.length,
      total_commits: ahead.length,
      commits: page(ahead, rest),
    };
  };
  const compare = ([, from, to], rest) => {
    const fixed = (status, ahead) => ({
      ...REC.compare,
      status,
      ahead_by: ahead,
      total_commits: ahead,
      commits: [],
    });
    if (unknownCompare.includes(from) || unknownCompare.includes(to))
      return { ...REC.compare, status: undefined };
    if (onTop.includes(from)) return fixed("behind", 0);
    if (offBranch.includes(to) || onTop.includes(to)) return fixed("ahead", 1);
    if (offBranch.includes(from)) return fixed("diverged", 0);
    return compareOnBranch(from, to, rest);
  };

  const routes = [
    [
      /^pulls\?state=closed(?:&base=([\w.-]+))?&sort=(created|updated)&direction=(asc|desc)&/,
      closedPulls,
    ],
    [/^issues\/(\d+)$/, issue],
    [/^issues\?state=all&sort=created&direction=desc&/, issuesNewestFirst],
    [/^pulls\/(\d+)\/reviews\?/, ([, number], rest) => page(reviews[number] ?? [], rest)],
    [/^commits\?since=[^&]+&until=[^&]+&/, (_, rest) => page(commits, rest)],
    [/^commits\/([0-9a-f]{40})\/check-runs\?/, checkRunsOf],
    [/^commits\/([0-9a-f]{40})\/pulls$/, pullsOfCommit],
    [
      /^commits\/([0-9a-f]{40})\/statuses\?/,
      ([, sha], rest) => page(statuses[Number.parseInt(sha, 16)] ?? [], rest),
    ],
    [/^issues\/(\d+)\/events\?/, ([, number], rest) => page(issueEvents[number] ?? [], rest)],
    [
      /^issues\/(\d+)\/comments\?/,
      ([, number], rest) =>
        page(demotionIssues.find((i) => i.number === Number(number))?.comments ?? [], rest),
    ],
    [
      /^actions\/workflows\/([\w.-]+)\/runs\?event=(\w+)&branch=main&created=%3E%3D[^&]+&/,
      runsForEvent,
    ],
    [
      /^actions\/workflows\/([\w.-]+)\/runs\?created=([^&]+)&per_page=(\d+)&page=(\d+)$/,
      runsCreatedIn,
    ],
    [/^actions\/runs\/(\d+)\/attempts\/(\d+)$/, ([, run, attempt]) => attempts[run][attempt]],
    [
      /^git\/ref\/heads\/main$/,
      () => ({
        ref: "refs/heads/main",
        object: { sha: tip === undefined ? branch.at(-1) : tip },
      }),
    ],
    [/^compare\/([0-9a-f]{40})\.\.\.([0-9a-f]{40})\?/, compare],
  ];
  return (path, graphql) => {
    if (path === "graphql") return answerGraphql(graphql);
    if (path === `repos/${REPO}`) return REC.repo;
    const prefix = `repos/${REPO}/`;
    assert.ok(path.startsWith(prefix), path);
    const rest = path.slice(prefix.length);
    for (const [pattern, answer] of routes) {
      const match = pattern.exec(rest);
      if (match) return answer(match, rest, path);
    }
    throw new Error(`unrecorded gh api call: ${path}`);
  };
}
