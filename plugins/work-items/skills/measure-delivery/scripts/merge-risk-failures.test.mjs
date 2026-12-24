// test-scope: .github/scripts/post-merge-demotion-alert/demotion-record.vectors.json
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { test } from "node:test";

import { repoUrl } from "#lib/repo-root.mjs";
import { tempDir } from "#lib/test-tmp.mjs";

import {
  compute,
  fetchSnapshot,
  MIN_FAILURES,
  parseRecordMarker,
  pipelineConfigPath,
  readMarker,
  readMergeAgentIdentity,
  readRecord,
  renderMarkdown,
  revertsOf,
  searchMergedSlices,
  squashRating,
} from "./merge-risk-failures.mjs";

process.env.GIT_CONFIG_GLOBAL ??= "/dev/null";
process.env.GIT_CONFIG_NOSYSTEM = "1";

const VECTORS = JSON.parse(
  readFileSync(
    repoUrl(".github/scripts/post-merge-demotion-alert/demotion-record.vectors.json"),
    "utf8",
  ),
);

test("parseRecordMarker reads the shared record vectors as demotion-record.mjs does", () => {
  assert.ok(VECTORS.markers.length > 0 && VECTORS.not_markers.length > 0);
  for (const { name, kind, sha, signal, line } of VECTORS.markers)
    assert.deepEqual(parseRecordMarker(line), { kind, sha, signal }, name);
  for (const { name, line } of VECTORS.not_markers)
    assert.equal(parseRecordMarker(line), null, name);
});

const sha = (c) => c.repeat(40);
const BOT = "melodic-automation-lanes";
const APP = { __typename: "Bot", login: BOT };
const said = (body, extra = {}) => ({
  author: APP,
  body,
  createdAt: "2026-11-01T00:00:00Z",
  lastEditedAt: null,
  ...extra,
});
const RATED_HIGH = `Merge-Risk: max=HIGH demote=true head=${sha("a")} rubric=9.2.0 rater=claude-opus-5-5 checker=claude-opus-5-5`;
const RATED_LOW = `Merge-Risk: max=LOW demote=false head=${sha("a")} rubric=9.2.0 rater=claude-opus-5-5 checker=claude-opus-5-5`;

test("readMarker takes the lanes App's newest unedited marker for the head, with its lane run when named", () => {
  const head = sha("a");
  const old = said(`<!-- merge-risk-line head=${head} -->\nMerge-Risk: unrated reason=pending`);
  const current = said(
    `<!-- merge-risk-line head=${head} lane=work-resolve-issue run=43643331000 -->\n${RATED_HIGH}`,
    { createdAt: "2026-11-02T00:00:00Z" },
  );
  assert.deepEqual(readMarker([current, old], BOT, head), {
    demote: true,
    lane: "work-resolve-issue",
    run: "43643331000",
  });
  assert.deepEqual(
    readMarker([said(`<!-- merge-risk-line head=${head} -->\n${RATED_LOW}`)], BOT, head),
    { demote: false, lane: null, run: null },
  );
  assert.deepEqual(readMarker([old], BOT, head), { demote: null, lane: null, run: null });
  assert.equal(readMarker([current], BOT, sha("b")), null);
  assert.equal(
    readMarker([{ ...current, author: { __typename: "User", login: BOT } }], BOT, head),
    null,
  );
  assert.equal(
    readMarker(
      [
        {
          ...current,
          lastEditedAt: "2026-11-03T00:00:00Z",
          editor: { __typename: "User", login: "someone" },
        },
      ],
      BOT,
      head,
    ),
    null,
  );
  assert.deepEqual(
    readMarker([{ ...current, lastEditedAt: "2026-11-03T00:00:00Z", editor: APP }], BOT, head),
    { demote: true, lane: "work-resolve-issue", run: "43643331000" },
  );
});

test("squashRating joins a Merge-Risk line GitHub wrapped at 72 columns, and finds none in a body without one", () => {
  const body = `## Related\n\n#1\n\nMerge-Risk: max=CRITICAL demote=true\nhead=${sha("c")} rubric=8.4.11\nrater=claude-opus-5-5 checker=claude-opus-5-5\n\n---------\n\nCo-authored-by: x`;
  assert.equal(squashRating(body), true);
  assert.equal(squashRating("Merge-Risk: max=LOW demote=false"), false);
  assert.equal(squashRating("Merge-Risk: unrated reason=no-run"), null);
  assert.equal(squashRating("no rating here"), null);
});

test("revertsOf applies measure-delivery's three forms, in its order", () => {
  assert.deepEqual(revertsOf({ subject: "anything", body: `This reverts commit ${sha("d")}.` }), {
    shas: [sha("d")],
    prs: [],
    subjects: [],
  });
  assert.deepEqual(
    revertsOf({
      subject: 'Revert "fix: x (#12)" (#20)',
      body: "Reverts #12\nReverts owner/repo#13",
    }),
    { shas: [], prs: [12, 13], subjects: [] },
  );
  assert.deepEqual(revertsOf({ subject: 'Revert "fix: x"', body: "" }), {
    shas: [],
    prs: [],
    subjects: ["fix: x"],
  });
  assert.deepEqual(revertsOf({ subject: "revert(ci): fix: y (#9)", body: "" }), {
    shas: [],
    prs: [],
    subjects: ["fix: y (#9)", "fix: y"],
  });
  assert.equal(revertsOf({ subject: "fix: Reverts #12 in prose", body: "Reverts #12" }), null);
});

test("readRecord reads a demotion record's marker, its pull request line and its range, and no author", () => {
  const single = `<!-- babysit-merge-demotion sha=${sha("e")} signal=canary -->\n\nlead\n\n- Pull request: https://github.com/o/r/pull/31\n- Merge commit: \`${sha("e")}\``;
  assert.deepEqual(readRecord(single), { signal: "canary", sha: sha("e"), prs: [31], range: [] });
  const range = `<!-- post-merge-failure sha=${sha("f")} signal=schedule -->\n\n- Commits in the range, oldest first:\n  - https://github.com/o/r/pull/40, merge commit \`${sha("1")}\`, by someone\n  - https://github.com/o/r/pull/41, merge commit \`${sha("f")}\`, by someone\n- Main at the failing run: \`${sha("f")}\``;
  assert.deepEqual(readRecord(range), {
    signal: "schedule",
    sha: sha("f"),
    prs: [],
    range: [sha("1"), sha("f")],
  });
  const shared = `${single}\n- Also charged by this run: #32 (\`${sha("2")}\`), #33 (\`${sha("3")}\`)`;
  assert.deepEqual(readRecord(shared).range, [sha("e"), sha("2"), sha("3")]);
  assert.equal(readRecord(`quoted\n${single}`), null);
  assert.equal(readRecord(`<!-- babysit-merge-demotion sha=${sha("e")} signal=nonsense -->`), null);
});

const commit = (c, ct, pr, subject = `feat: change ${pr} (#${pr})`, extra = {}) => ({
  sha: sha(c),
  ct,
  pr,
  subject,
  demote: null,
  reverts: null,
  ...extra,
});
const SNAPSHOT = {
  since: 100,
  until: 1000,
  commits: [
    commit("1", 110, 1),
    commit("2", 120, 2),
    commit("3", 130, 3, undefined, { demote: true }),
    commit("4", 140, 4),
    commit("5", 150, 5),
    commit("6", 160, 6, undefined, { demote: false }),
    commit("7", 170, 7),
    commit("9", 1100, 9, 'Revert "feat: change 4 (#4)" (#9)', {
      reverts: { shas: [], prs: [4], subjects: [] },
    }),
    commit("8", 50, 8, "feat: before the window (#8)", { demote: true }),
  ],
  markers: [
    { pr: 1, merge: sha("1"), demote: true, lane: "work-resolve-issue", run: "11" },
    { pr: 2, merge: sha("2"), demote: true, lane: "work-resolve-issue", run: "12" },
    { pr: 4, merge: sha("4"), demote: false, lane: "work-resolve-issue", run: "14" },
    { pr: 5, merge: sha("5"), demote: false, lane: null, run: null },
    { pr: 7, merge: sha("7"), demote: null, lane: null, run: null },
  ],
  records: [
    { signal: "dispatch", sha: sha("1"), prs: [], range: [] },
    { signal: "canary", sha: sha("9"), prs: [5], range: [] },
    { signal: "schedule", sha: sha("3"), prs: [], range: [sha("2"), sha("3")] },
    { signal: "revert", sha: sha("9"), prs: [], range: [] },
  ],
};

test("compute joins each rated merge to the failure signals and counts them per demote group", () => {
  const result = compute(SNAPSHOT);
  assert.equal(result.rated, 6);
  assert.equal(result.unrated, 1);
  assert.deepEqual(result.groups.true, {
    rated: 3,
    demotion: 1,
    demotion_in_range: 2,
    canary: 0,
    canary_in_range: 0,
    revert: 0,
    any: 1,
  });
  assert.deepEqual(result.groups.false, {
    rated: 3,
    demotion: 0,
    demotion_in_range: 0,
    canary: 1,
    canary_in_range: 0,
    revert: 1,
    any: 2,
  });
  for (const signal of ["demotion", "canary", "revert", "any"]) {
    assert.equal(result.compare[signal], "not enough failures to compare", signal);
  }
  assert.deepEqual(result.by_lane, {
    "work-resolve-issue": {
      true: {
        rated: 2,
        demotion: 1,
        demotion_in_range: 1,
        canary: 0,
        canary_in_range: 0,
        revert: 0,
        any: 1,
      },
      false: {
        rated: 1,
        demotion: 0,
        demotion_in_range: 0,
        canary: 0,
        canary_in_range: 0,
        revert: 1,
        any: 1,
      },
    },
  });
  assert.equal(result.without_lane, 3);
});

test("compute prints a rate only when both groups reach the minimum failure count", () => {
  const commits = [];
  const records = [];
  for (let i = 0; i < 2 * MIN_FAILURES + 4; i += 1) {
    const hex = i.toString(16).padStart(40, "0");
    commits.push({
      sha: hex,
      ct: 200 + i,
      pr: 100 + i,
      subject: `s ${i}`,
      demote: i % 2 === 0,
      reverts: null,
    });
    if (i < 2 * MIN_FAILURES) records.push({ signal: "dispatch", sha: hex, prs: [], range: [] });
  }
  const result = compute({ since: 100, until: 1000, commits, markers: [], records });
  const rate = Math.round((MIN_FAILURES / (MIN_FAILURES + 2)) * 10000) / 10000;
  assert.deepEqual(result.compare.demotion, { true: rate, false: rate });
  assert.equal(result.compare.canary, "not enough failures to compare");
});

test("the report names no person and renders every group", () => {
  const result = compute(SNAPSHOT);
  const text = `${JSON.stringify(result)}\n${renderMarkdown(result)}`;
  assert.equal(/someone|author|committer|login/i.test(text), false);
  assert.match(renderMarkdown(result), /\| demote=true \| 3 \| 1 \| 2 \| 0 \| 0 \| 0 \| 1 \|/);
  assert.match(renderMarkdown(result), /not enough failures to compare/);
});

const SINCE = Date.parse("2026-01-05T00:00:00Z") / 1000;
const searchSlices = (options) => {
  const collected = [];
  const truncated = [];
  searchMergedSlices({
    since: SINCE,
    buildQuery: (fromIso, toIso) => `merged:${fromIso}..${toIso}`,
    onNode: (n) => collected.push(n.number),
    onTruncated: (msg) => truncated.push(msg),
    ...options,
  });
  return { collected, truncated };
};

test("searchMergedSlices adaptively splits a 7-day window overflowing the search cap without truncating", () => {
  const allPrs = Array.from({ length: 1200 }, (_, i) => ({
    number: i + 1,
    mergedAt: SINCE + Math.floor((i * (7 * 86400 - 1)) / 1200),
  }));
  const queries = [];
  const { collected, truncated } = searchSlices({
    until: SINCE + 7 * 86400,
    fetchPage: (q, after) => {
      queries.push({ q, after });
      const [, fromIso, toIso] = /^merged:([^.]+)\.\.(.+)$/.exec(q);
      const from = Date.parse(fromIso) / 1000;
      const to = Date.parse(toIso) / 1000;
      const inRange = allPrs.filter((p) => p.mergedAt >= from && p.mergedAt <= to);
      const offset = after ? Number(after) : 0;
      const pageSize = 200;
      const slice = inRange.slice(offset, offset + pageSize);
      return {
        issueCount: inRange.length,
        pageInfo: {
          hasNextPage: offset + pageSize < inRange.length,
          endCursor: String(offset + pageSize),
        },
        nodes: slice,
      };
    },
  });

  assert.equal(truncated.length, 0);
  assert.equal(collected.length, 1200);
  assert.equal(new Set(collected).size, 1200);
  assert.equal(queries[0].after, null);
  assert.equal(queries.filter((x) => x.q === queries[0].q).length, 1);
  assert.ok(queries.length > 2, "must split into sub-slices");
});

test("searchMergedSlices records truncation when even the minimum slice overflows the cap", () => {
  const { collected, truncated } = searchSlices({
    until: SINCE + 60,
    minSliceSeconds: 60,
    fetchPage: () => ({
      issueCount: 1500,
      pageInfo: { hasNextPage: false, endCursor: null },
      nodes: [{ number: 1 }, { number: 1 }, { number: 2 }],
    }),
  });
  assert.equal(truncated.length, 1);
  assert.match(truncated[0], /1500 pull requests/);
  assert.deepEqual(collected, [1, 2]);
});

test("pipelineConfigPath resolves a custom convention home from AGENTS.md and defaults when unbound", () => {
  const root = tempDir("mrf-home-");
  const git = (...args) =>
    execFileSync(
      "git",
      ["-C", root, "-c", "commit.gpgsign=false", "-c", "core.hooksPath=/dev/null", ...args],
      {
        stdio: "ignore",
        env: {
          ...process.env,
          GIT_AUTHOR_NAME: "Test",
          GIT_AUTHOR_EMAIL: "t@example.com",
          GIT_COMMITTER_NAME: "Test",
          GIT_COMMITTER_EMAIL: "t@example.com",
        },
      },
    );
  git("init", "-q", "-b", "main");
  mkdirSync(join(root, "team/conventions"), { recursive: true });
  writeFileSync(join(root, "README.md"), "hi\n");
  git("add", "README.md");
  git("commit", "-q", "-m", "init");

  assert.equal(pipelineConfigPath(root), "docs/conventions/pr-pipeline.yaml");

  writeFileSync(
    join(root, "AGENTS.md"),
    "# Repo\n\n<!-- BEGIN GENERATED: convention-home -->\nTeam conventions live in `team/conventions`.\n<!-- END GENERATED: convention-home -->\n",
  );
  assert.equal(pipelineConfigPath(root), "team/conventions/pr-pipeline.yaml");

  const requestedPaths = [];
  const snap = fetchSnapshot({
    dir: root,
    branch: "main",
    repo: "example-org/example-repo",
    since: 1767571200,
    until: 1767657600,
    ghCall: (args, opts) => {
      if (args[0] === "api" && args.at(-1)?.includes("/contents/")) {
        requestedPaths.push(args.at(-1));
        return "merge:\n  agent-identity: example-bot[bot]\n";
      }
      if (args[0] === "api" && args[1] === "graphql") {
        return {
          data: {
            search: { issueCount: 0, pageInfo: { hasNextPage: false, endCursor: null }, nodes: [] },
          },
        };
      }
      return opts?.raw ? "" : [];
    },
  });
  assert.deepEqual(requestedPaths, [
    "repos/example-org/example-repo/contents/team/conventions/pr-pipeline.yaml",
  ]);
  assert.equal(snap.truncated.length, 0);
});

test("readMergeAgentIdentity stays linear on repeated whitespace lines without a match", () => {
  assert.equal(
    readMergeAgentIdentity("merge:\n  \n  agent-identity: example-bot[bot]\n"),
    "example-bot",
  );
  const start = performance.now();
  assert.equal(readMergeAgentIdentity(`merge:\n${"\t\t\n".repeat(200)}x`), null);
  const elapsed = performance.now() - start;
  assert.ok(elapsed < 250, `expected < 250ms, took ${elapsed.toFixed(2)}ms`);
});
