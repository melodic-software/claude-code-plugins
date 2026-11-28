// test-scope: plugins/work-items/skills/triage/schemas/ci-verdict.schema.json .github/actions/check-trusted-trigger/fixtures/trusted-actors.json
// test-scope: .github/actions/resolve-config/admission-rules.json .github/scripts/intake-triage/fixtures/intake-issue/*
import assert from "node:assert/strict";
import { existsSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { after, describe, test } from "node:test";

import { REFINE_MARKER } from "../lib/lane-vocabulary.mjs";
import { bodyVersion, splitChildHeader } from "./issue-spec.mjs";
import { MARKER as LANE_MARKER } from "./post-triage.mjs";
import { main, MARKER, MERGED_LIMIT, narrowType, OPEN_LIMIT, trustedComments } from "./write-intake-issue.mjs";

const fixture = (name) => JSON.parse(readFileSync(new URL(`./fixtures/intake-issue/${name}`, import.meta.url), "utf8"));
const ISSUE = fixture("issue.json");
const COMMENTS = fixture("comments.json");
const OPEN = fixture("open-issues-page-1.json");
const CLOSED = fixture("closed-issues-page-1.json");
const TYPES = fixture("issue-types.json");
const SCHEMA = JSON.parse(readFileSync(new URL("../../../plugins/work-items/skills/triage/schemas/ci-verdict.schema.json", import.meta.url), "utf8"));
const dir = mkdtempSync(join(tmpdir(), "write-intake-issue-"));
after(() => rmSync(dir, { recursive: true, force: true }));
const ACTORS = new URL("../../actions/check-trusted-trigger/fixtures/trusted-actors.json", import.meta.url).pathname;
const N = ISSUE.number;
const REPO = "/repos/o/r";
const pageOf = (path) => Number(/[?&]page=(\d+)/.exec(path)[1]);
const isMarker = (comment) => comment.body.startsWith(MARKER);

function fakeGitHub({ types = TYPES, typesFail = false, comments = COMMENTS } = {}) {
  return async (method, path, body) => {
    if (path === `${REPO}/issues/${N}`) return structuredClone(ISSUE);
    if (path.startsWith(`${REPO}/issues/${N}/comments`)) return pageOf(path) === 1 ? structuredClone(comments) : [];
    if (path.includes("state=open")) return pageOf(path) === 1 ? structuredClone(OPEN) : [];
    if (path.includes("state=closed")) return pageOf(path) === 1 ? structuredClone(CLOSED) : [];
    if (method === "POST" && path === "/graphql") {
      if (typesFail) throw new Error("no access");
      return structuredClone(types);
    }
    throw new Error(`unexpected ${method} ${path} ${JSON.stringify(body)}`);
  };
}

const run = async (opts = {}, env = {}) => {
  const issueFile = join(dir, `issue-${Math.random()}.json`);
  const schemaFile = join(dir, `schema-${Math.random()}.json`);
  writeFileSync(schemaFile, JSON.stringify(SCHEMA));
  const lines = [];
  const code = await main({
    env: { GITHUB_REPOSITORY: "o/r", ISSUE_NUMBER: String(N), ISSUE_FILE: issueFile, SCHEMA_FILE: schemaFile, TRUSTED_ACTORS_PATH: ACTORS, BOT_SENDER_IDS: "41898282 337595936", ...env },
    github: fakeGitHub(opts),
    log: (line) => lines.push(line),
  });
  return { code, lines, issueFile, schemaFile };
};

describe("write-intake-issue, over recorded GitHub answers", () => {
  test("its marker is the lane's, and the recorded comments hold the lane's marker comment", () => {
    assert.equal(MARKER, LANE_MARKER);
    assert.ok(COMMENTS.some(isMarker));
  });

  test("writes the issue as GitHub answered it, the open issues less itself, and the merged pull requests newest first", async () => {
    const { code, issueFile } = await run();
    assert.equal(code, 0);
    const issue = JSON.parse(readFileSync(issueFile, "utf8"));
    assert.deepEqual(
      [issue.number, issue.title, issue.body, issue.author, issue.labels],
      [ISSUE.number, ISSUE.title, ISSUE.body, ISSUE.user.login, ISSUE.labels.map((label) => label.name)],
    );
    const open = OPEN.filter((other) => !other.pull_request && other.number !== N).map(({ number, title }) => ({ number, title }));
    assert.ok(open.length > 0 && open.length <= OPEN_LIMIT);
    assert.deepEqual(issue.open_issues, open);
    const merged = CLOSED.filter((other) => other.pull_request?.merged_at);
    assert.ok(merged.length > 0 && CLOSED.some((other) => other.pull_request && !other.pull_request.merged_at), "the recorded page holds merged and unmerged pull requests");
    assert.equal(issue.merged_pulls.length, Math.min(merged.length, MERGED_LIMIT));
    assert.ok(issue.merged_pulls.every((pull, i, all) => i === 0 || all[i - 1].merged_at >= pull.merged_at), "newest first");
    assert.deepEqual(new Set(issue.merged_pulls.map((pull) => pull.number)), new Set(merged.map((pull) => pull.number)));
  });

  test("keeps the recorded listed human's and bot senders' comments, never the lane's marker comment", async () => {
    const { issueFile } = await run();
    const written = JSON.parse(readFileSync(issueFile, "utf8")).comments;
    assert.deepEqual(written.map((c) => c.body), COMMENTS.filter((c) => !isMarker(c)).map((c) => c.body));
    assert.deepEqual(written.map((c) => c.author), COMMENTS.filter((c) => !isMarker(c)).map((c) => c.user.login));
  });

  test("drops a bot that is not a sender, a listed human's id under another type, and an unlisted person", () => {
    const human = COMMENTS.find((c) => c.user.type === "User");
    const appComments = COMMENTS.filter((c) => c.user.type === "Bot" && c.user.id !== 41898282);
    assert.ok(human && appComments.length > 0);
    const asBot = { ...human, user: { ...human.user, type: "Bot" } };
    const stranger = { ...human, user: { login: "stranger", id: 9, type: "User" } };
    const kept = trustedComments([...COMMENTS, asBot, stranger], new Set([human.user.id]), new Set([41898282]));
    assert.deepEqual(kept, COMMENTS.filter((c) => !isMarker(c) && !appComments.includes(c)));
  });

  test("narrows the schema's type to the recorded enabled Issue Types, or drops it", async () => {
    const enabled = TYPES.data.repository.issueTypes.nodes.filter((t) => t.isEnabled).map((t) => t.name);
    assert.ok(enabled.length > 0);
    const typed = await run();
    assert.deepEqual(JSON.parse(readFileSync(typed.schemaFile, "utf8")).properties.type, { type: "string", enum: enabled });
    const disabled = structuredClone(TYPES);
    disabled.data.repository.issueTypes.nodes[0].isEnabled = false;
    const fewer = await run({ types: disabled });
    assert.deepEqual(JSON.parse(readFileSync(fewer.schemaFile, "utf8")).properties.type.enum, enabled.slice(1));
    const untyped = await run({ typesFail: true });
    assert.equal(untyped.code, 0);
    assert.ok(!("type" in JSON.parse(readFileSync(untyped.schemaFile, "utf8")).properties));
    assert.ok(!("type" in narrowType(SCHEMA, []).properties));
    assert.ok("type" in SCHEMA.properties, "narrowType leaves the input alone");
  });

  test("leaves no file on a malformed number, bot list or lanes App id", async () => {
    for (const env of [{ ISSUE_NUMBER: "x" }, { BOT_SENDER_IDS: "41898282,bad" }, { LANES_APP_ID: "bad" }, { LANES_APP_ID: "0" }]) {
      const { code, issueFile } = await run({}, env);
      assert.equal(code, 1);
      assert.ok(!existsSync(issueFile));
    }
  });
});

describe("split_parent", () => {
  const HUMAN_ID = COMMENTS.find((c) => c.user.type === "User").user.id;
  const LANES_ID = 337595936;
  const STRANGER_ID = 999999;
  const PARENT_NUM = 19788;
  const PARENT_BODY = [
    "## Design",
    "",
    "| Workflow | Cadence |",
    "| --- | --- |",
    "| maintenance-monitor-signals.yml | hourly |",
    "",
    "## Done when",
    "",
    "- [ ] Update the listed workflow per the Design table.",
    "- [ ] Cover the maintenance-monitor-signals.yml row with tests.",
  ].join("\n");
  const CHILD_BODY = `${splitChildHeader(PARENT_NUM, 2, 7)}\n- [ ] Update the listed workflow per the Design table.`;
  const HUMAN_ACTOR = { __typename: "User", databaseId: HUMAN_ID };
  const LANES_ACTOR = { __typename: "Bot", databaseId: LANES_ID };
  const PARENT_REF = { number: PARENT_NUM, repository_url: "https://api.github.com/repos/o/r" };

  function splitRun({
    issueBody = CHILD_BODY,
    issueUser = { login: "melodic-automation-lanes[bot]", id: LANES_ID, type: "Bot" },
    childSpec = {},
    parent = PARENT_REF,
    parentStatus,
    parentSpec = {},
    parentComments = [],
    env = {},
  } = {}) {
    const calls = [];
    const issueFile = join(dir, `split-issue-${Math.random()}.json`);
    const schemaFile = join(dir, `split-schema-${Math.random()}.json`);
    writeFileSync(schemaFile, JSON.stringify(SCHEMA));
    const lines = [];
    const github = async (method, path, payload) => {
      calls.push(`${method} ${path}`);
      if (path === `${REPO}/issues/${N}`) {
        return { ...structuredClone(ISSUE), body: issueBody, user: issueUser };
      }
      if (path.startsWith(`${REPO}/issues/${N}/comments`)) return [];
      if (path === `${REPO}/issues/${N}/parent`) {
        if (parentStatus) throw Object.assign(new Error(`HTTP ${parentStatus}`), { status: parentStatus });
        return structuredClone(parent);
      }
      if (path.includes("state=open")) return pageOf(path) === 1 ? structuredClone(OPEN) : [];
      if (path.includes("state=closed")) return pageOf(path) === 1 ? structuredClone(CLOSED) : [];
      if (method === "POST" && path === "/graphql") {
        if (payload?.variables?.number === N) {
          return {
            data: {
              repository: {
                issue: {
                  title: ISSUE.title,
                  body: issueBody,
                  lastEditedAt: null,
                  author: LANES_ACTOR,
                  editor: null,
                  comments: { totalCount: 0, nodes: [] },
                  ...childSpec,
                },
              },
            },
          };
        }
        if (payload?.variables?.number === PARENT_NUM) {
          return {
            data: {
              repository: {
                issue: {
                  title: "Parent design issue",
                  body: PARENT_BODY,
                  lastEditedAt: null,
                  author: HUMAN_ACTOR,
                  editor: null,
                  comments: { totalCount: parentComments.length, nodes: parentComments },
                  ...parentSpec,
                },
              },
            },
          };
        }
        return structuredClone(TYPES);
      }
      throw new Error(`unexpected ${method} ${path} ${JSON.stringify(payload)}`);
    };
    return main({
      env: {
        GITHUB_REPOSITORY: "o/r",
        ISSUE_NUMBER: String(N),
        ISSUE_FILE: issueFile,
        SCHEMA_FILE: schemaFile,
        TRUSTED_ACTORS_PATH: ACTORS,
        BOT_SENDER_IDS: `41898282 ${LANES_ID}`,
        LANES_APP_ID: String(LANES_ID),
        ...env,
      },
      github,
      log: (line) => lines.push(line),
    }).then((code) => ({
      code,
      calls,
      lines,
      issue: existsSync(issueFile) ? JSON.parse(readFileSync(issueFile, "utf8")) : null,
    }));
  }

  test("attaches the trusted parent's body without mutating the child's body", async () => {
    const res = await splitRun();
    assert.equal(res.code, 0);
    assert.equal(res.issue.body, CHILD_BODY, "child body stays byte-identical");
    assert.deepEqual(res.issue.split_parent, { number: PARENT_NUM, body: PARENT_BODY });
    assert.ok(res.lines.some((line) => line.includes(`split_parent #${PARENT_NUM}`)));
  });

  test("accepts a listed human's edit on the parent, a listed human ticking a box on the child, a scoped split, and a refinement-sourced split", async () => {
    const editedParent = await splitRun({ parentSpec: { lastEditedAt: "2026-11-28T17:00:00Z", editor: HUMAN_ACTOR } });
    assert.equal(editedParent.code, 0);
    assert.deepEqual(editedParent.issue.split_parent, { number: PARENT_NUM, body: PARENT_BODY });

    const tickedBody = `${splitChildHeader(PARENT_NUM, 2, 7)}\n- [x] Update the listed workflow per the Design table.`;
    const ticked = await splitRun({
      issueBody: tickedBody,
      childSpec: { body: tickedBody, lastEditedAt: "2026-11-28T17:30:00Z", editor: HUMAN_ACTOR },
    });
    assert.equal(ticked.code, 0);
    assert.deepEqual(ticked.issue.split_parent, { number: PARENT_NUM, body: PARENT_BODY });

    const scopedBody = `${splitChildHeader(PARENT_NUM, 2, 7, null, true)}\n- [ ] Cover the maintenance-monitor-signals.yml row with tests.\nScope: maintenance-monitor-signals.yml`;
    const scoped = await splitRun({ issueBody: scopedBody });
    assert.equal(scoped.code, 0);
    assert.deepEqual(scoped.issue.split_parent, { number: PARENT_NUM, body: PARENT_BODY });

    const refComment = {
      databaseId: 901,
      createdAt: "2026-11-28T17:00:00Z",
      updatedAt: "2026-11-28T17:00:00Z",
      lastEditedAt: null,
      author: LANES_ACTOR,
      editor: null,
      body: `${REFINE_MARKER}\n${bodyVersion(PARENT_BODY)}\n- [ ] Verify the Design table row count.`,
    };
    const refinedBody = `${splitChildHeader(PARENT_NUM, 2, 7, { id: 901, updatedAt: "2026-11-28T17:00:00Z" })}\n- [ ] Verify the Design table row count.`;
    const refined = await splitRun({ issueBody: refinedBody, parentComments: [refComment] });
    assert.equal(refined.code, 0);
    assert.deepEqual(refined.issue.split_parent, { number: PARENT_NUM, body: PARENT_BODY });
  });

  test("omits split_parent whenever any trust invariant fails", async () => {
    const cases = [
      ["extra prose not copied from parent", { issueBody: `${CHILD_BODY}\nExtra uncopied text.` }],
      ["child edited by an unlisted account", { childSpec: { lastEditedAt: "2026-11-28T17:30:00Z", editor: { __typename: "User", databaseId: STRANGER_ID } } }],
      ["child body drifted between REST and GraphQL", { childSpec: { body: `${CHILD_BODY}\nDrifted.` } }],
      ["parent authored by an unlisted human", { parentSpec: { author: { __typename: "User", databaseId: STRANGER_ID } } }],
      ["parent authored by a bot", { parentSpec: { author: LANES_ACTOR } }],
      ["parent edited by an unlisted account", { parentSpec: { lastEditedAt: "2026-11-28T17:30:00Z", editor: { __typename: "User", databaseId: STRANGER_ID } } }],
      ["parent in another repository", { parent: { number: PARENT_NUM, repository_url: "https://api.github.com/repos/other/repo" } }],
      ["no native parent (404)", { parentStatus: 404 }],
    ];
    for (const [why, opts] of cases) {
      const res = await splitRun(opts);
      assert.equal(res.code, 0, why);
      assert.equal(res.issue.split_parent, undefined, why);
      assert.equal(res.issue.body, opts.issueBody ?? CHILD_BODY, `${why}: child body untouched`);
    }
  });

  test("makes no parent or GraphQL spec call for non-split issues, non-app authors, or when LANES_APP_ID is unset", async () => {
    const cases = [
      ["plain issue without marker", { issueBody: ISSUE.body }],
      ["human-authored issue with split marker", { issueUser: { login: "kyle-sexton", id: HUMAN_ID, type: "User" } }],
      ["LANES_APP_ID omitted", { env: { LANES_APP_ID: "" } }],
    ];
    for (const [why, opts] of cases) {
      const res = await splitRun(opts);
      assert.equal(res.code, 0, why);
      assert.equal(res.issue.split_parent, undefined, why);
      assert.ok(!res.calls.some((call) => call.endsWith("/parent")), `${why}: no /parent call`);
    }
  });
});
