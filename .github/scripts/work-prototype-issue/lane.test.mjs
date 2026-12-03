import assert from "node:assert/strict";
import { describe, test } from "node:test";
import { fileURLToPath } from "node:url";

import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { createRequire } from "node:module";
import { join } from "node:path";

import { tempDir } from "../../../lib/test-tmp.mjs";
import { gate, precomputeSkills, triggerStop } from "./gate.mjs";
import { branchFor, checkFiles, COMMENT_MARKER, folderOf, slugOf } from "./lane.mjs";
import { checkPrototype, commentBody, postComment, writePrototype } from "./publish.mjs";

const TRUSTED = fileURLToPath(new URL("../work-unblock/fixtures/trusted-actors.json", import.meta.url));
const HUMAN = 153232337;
const LANES_APP = 337595936;
const STRANGER = 4242;
const humans = new Set([HUMAN]);
const logins = new Map([["kyle-sexton", HUMAN]]);
const BASE = "a".repeat(40);
const TIP = "b".repeat(40);

describe("the issue's dossier branch", () => {
  test("a new branch is the prefix and the issue number", () => {
    assert.deepEqual(branchFor("dossier/", 12, "Add a Needs-Prototype verdict!", []), { branch: "dossier/12", created: true });
  });

  test("an existing branch for the number is reused whatever the title now says, and its folder keeps its name", () => {
    const found = branchFor("dossier/", 12, "A renamed title", ["dossier/120-other", "dossier/12-old-title"]);
    assert.deepEqual(found, { branch: "dossier/12-old-title", created: false });
    assert.equal(folderOf("dossier/", found.branch), "12-old-title/prototype");
    const exact = branchFor("dossier/", 12, "A renamed title", ["dossier/120-other", "dossier/12"]);
    assert.deepEqual(exact, { branch: "dossier/12", created: false });
    assert.equal(folderOf("dossier/", exact.branch), "12/prototype");
  });

  test("two branches for one number are ambiguous and stop the run", () => {
    assert.throws(() => branchFor("dossier/", 12, "t", ["dossier/12-a", "dossier/12-b"]), /ambiguous/);
  });

  test("a title with no letters or digits still gives a slug", () => {
    assert.equal(slugOf("!!!"), "issue");
  });
});

describe("the prototype's files", () => {
  const file = (path, content = "x") => ({ path, content });

  test("relative paths of the allowed types pass", () => {
    assert.deepEqual(checkFiles([file("README.md"), file("index.html"), file("data/records.json")]), []);
  });

  for (const path of ["../escape.md", "/abs.md", ".github/workflows/x.md", "run.sh", "a/b/c/d/e.md"]) {
    test(`${path} is refused`, () => {
      assert.equal(checkFiles([file(path)]).length, 1);
    });
  }

  test("a prototype whose JSON escaping takes it past the cap is refused", () => {
    const quoted = (path) => ({ path, content: '"'.repeat(100_000) });
    assert.match(checkPrototype({ skill: "pressure-test", summary: "s", files: [quoted("a.html"), quoted("b.html")] }).join(";"), /as JSON, over 240000/);
  });

  test("a prototype past the size cap is refused", () => {
    assert.match(checkFiles([file("a.html", "x".repeat(130_000))]).join(";"), /over 120000/);
  });

  test("the model's answer needs a known skill and a summary", () => {
    assert.deepEqual(checkPrototype({ skill: "pressure-test", summary: "Built it.", files: [file("README.md")] }), []);
    assert.deepEqual(checkPrototype({ skill: "deploy", summary: "", files: [file("README.md")] }), [
      "skill is neither explore-directions nor pressure-test",
      "summary is not text of 1 to 2000 characters",
    ]);
  });
});

describe("staging the prototype plugin", () => {
  test("the skills' load-time ecosystem command becomes its answer, so the no-Bash build can load them", () => {
    const dir = tempDir("work-prototype-issue-stage-");
    const root = join(dir, "repo");
    const skill = join(dir, "stage/plugins/prototype/skills/pressure-test");
    mkdirSync(root, { recursive: true });
    mkdirSync(skill, { recursive: true });
    writeFileSync(join(root, "package.json"), "{}");
    writeFileSync(join(skill, "SKILL.md"), 'Project ecosystems: !`${CLAUDE_SKILL_DIR}/scripts/detect-ecosystems.sh 2>/dev/null || echo "none detected"`\n');
    assert.deepEqual(precomputeSkills(join(dir, "stage"), root), []);
    assert.equal(readFileSync(join(skill, "SKILL.md"), "utf8"), "Project ecosystems: package.json\n");
  });

  test("any other load-time command is named, so the stage refuses it", () => {
    const dir = tempDir("work-prototype-issue-stage-");
    const skill = join(dir, "stage/plugins/prototype/skills/x");
    mkdirSync(skill, { recursive: true });
    writeFileSync(join(skill, "SKILL.md"), "Now: !`date`\n");
    assert.deepEqual(precomputeSkills(join(dir, "stage"), dir), ["prototype/skills/x/SKILL.md"]);
  });
});

describe("who starts a run", () => {
  const env = (overrides) => ({ EVENT_NAME: "issues", SENDER_ID: String(HUMAN), LANES_APP_ID: String(LANES_APP), RUN_ATTEMPT: "1", ...overrides });
  const list = { humans, logins };

  test("a listed human's field change starts one", () => {
    assert.equal(triggerStop(env({}), list), null);
  });

  test("intake's field change through the lanes App starts one", () => {
    assert.equal(triggerStop(env({ SENDER_ID: String(LANES_APP) }), list), null);
  });

  test("anyone else's change starts none", () => {
    assert.equal(triggerStop(env({ SENDER_ID: String(STRANGER) }), list), "untrusted-sender");
  });

  test("a rerun by someone not listed starts none", () => {
    assert.equal(triggerStop(env({ RUN_ATTEMPT: "2", TRIGGERING_ACTOR: "stranger" }), list), "untrusted-rerunner");
    assert.equal(triggerStop(env({ RUN_ATTEMPT: "2", TRIGGERING_ACTOR: "Kyle-Sexton" }), list), null);
  });
});

test("intake's field event passes the trigger check exactly when models.issue-status maps the needs-prototype option it names", () => {
  const { parse } = createRequire(new URL("../../actions/resolve-config/package.json", import.meta.url))("yaml");
  const read = (path) => parse(readFileSync(fileURLToPath(new URL(path, import.meta.url)), "utf8"));
  const who = read("../../workflows/work-prototype-issue.yml").jobs.gate.steps.find((step) => step.id === "who");
  const mapped = Object.entries(read("../../../docs/conventions/pr-pipeline.yaml").models["issue-status"].options).filter(([, state]) => state === "needs-prototype").map(([id]) => id);
  assert.deepEqual(who.with["app-field-option"] ? [String(who.with["app-field-option"])] : [], mapped, "set app-field-option and map its option id together; until both are set, no run starts (the PR's owner step)");
});

test("the Gate job starts only for the needs-prototype option models.issue-status maps, so no other status change starts a runner", () => {
  const { parse } = createRequire(new URL("../../actions/resolve-config/package.json", import.meta.url))("yaml");
  const read = (path) => parse(readFileSync(fileURLToPath(new URL(path, import.meta.url)), "utf8"));
  const condition = read("../../workflows/work-prototype-issue.yml").jobs.gate.if;
  const mapped = Object.entries(read("../../../docs/conventions/pr-pipeline.yaml").models["issue-status"].options).filter(([, state]) => state === "needs-prototype").map(([id]) => id);
  const named = [...condition.matchAll(/github\.event\.issue_field_value\.option\.id == (\d+)/g)].map((match) => match[1]);
  assert.deepEqual(named, mapped);
});

const CONFIG = { lanes: { "work-prototype-issue": {} }, models: { "issue-status": { options: { 1: "needs-prototype", 2: "ready" } } } };

function fakeGitHub({ refs = [], tree = [], blobs = {}, issue = {} } = {}) {
  const calls = [];
  const github = async (method, path, body) => {
    calls.push({ method, path, body });
    if (path === "/repos/o/r/issues/12") return { number: 12, state: "open", title: "Try a layout", body: "Done when: a layout is picked.", user: { id: HUMAN }, labels: [], ...issue };
    if (path.startsWith("/repos/o/r/git/matching-refs/")) return refs.map((name) => ({ ref: `refs/heads/${name}`, object: { sha: TIP } }));
    if (path === `/repos/o/r/git/commits/${TIP}`) return { tree: { sha: "t9" } };
    if (path === "/repos/o/r/git/trees/t9?recursive=1") return { tree };
    if (path.startsWith("/repos/o/r/git/blobs/")) return { content: Buffer.from(blobs[path.split("/").at(-1)]).toString("base64") };
    throw new Error(`unexpected ${method} ${path}`);
  };
  return { github, calls };
}

describe("gate", () => {
  const env = { EVENT_NAME: "issues", SENDER_ID: String(HUMAN), LANES_APP_ID: String(LANES_APP), RUN_ATTEMPT: "1", TRUSTED_ACTORS_PATH: TRUSTED, OPTION_ID: "1", ISSUE_NUMBER: "12", REPOSITORY: "o/r", BASE_DIR: "/nonexistent" };
  const comments = async ({ ids }) => {
    assert.deepEqual([...ids], [HUMAN, 2001], "only listed humans' comments are kept");
    return { kept: [{ comment: { user: { login: "kyle-sexton" }, created_at: "2026-11-28T00:00:00Z", body: "Make the list denser." } }] };
  };
  const at = (state) => async () => ({ state });

  test("a config that maps no needs-prototype option starts nothing", async () => {
    const result = await gate({ env, github: fakeGitHub().github, config: { ...CONFIG, models: { "issue-status": { options: { 2: "ready" } } } }, readStatus: at("needs-prototype") });
    assert.deepEqual([result.run, result.reason], [false, "unmapped-state"]);
  });

  test("a listed human's change to another option starts nothing, even when the status reads needs-prototype by then", async () => {
    const result = await gate({ env: { ...env, OPTION_ID: "2" }, github: fakeGitHub().github, config: CONFIG, readStatus: at("needs-prototype"), selectComments: comments });
    assert.deepEqual([result.run, result.reason], [false, "other-option"]);
  });

  test("a listed human's change on an issue an outsider wrote, or one carrying an untrusted-provenance hold, starts nothing and reads no status", async () => {
    const never = async () => assert.fail("the status is read only for a trusted issue");
    for (const [issue, reason] of [
      [{ user: { id: STRANGER } }, "untrusted-author"],
      [{ user: null }, "untrusted-author"],
      [{ labels: [{ name: "provenance: untrusted" }] }, "untrusted-label"],
      [{ labels: [{ name: "security: outside-actor" }] }, "untrusted-label"],
    ]) {
      const result = await gate({ env, github: fakeGitHub({ issue }).github, config: CONFIG, readStatus: never, selectComments: comments });
      assert.deepEqual([result.run, result.reason, result.context], [false, reason, undefined], JSON.stringify(issue));
    }
    const app = await gate({ env, github: fakeGitHub({ issue: { user: { id: LANES_APP } } }).github, config: CONFIG, readStatus: at("needs-prototype"), selectComments: comments });
    assert.equal(app.reason, "start", "an issue the lanes App filed is trusted");
  });

  test("an issue whose counted status is not needs-prototype starts nothing", async () => {
    const result = await gate({ env, github: fakeGitHub().github, config: CONFIG, readStatus: at("ready"), selectComments: comments });
    assert.deepEqual([result.run, result.reason], [false, "other-state"]);
  });

  test("the first run creates the prototype on a new dossier branch", async () => {
    const result = await gate({ env, github: fakeGitHub().github, config: CONFIG, readStatus: at("needs-prototype"), selectComments: comments });
    assert.equal(result.reason, "start");
    assert.equal(result.context.round, "create");
    assert.equal(result.branch, "dossier/12");
    assert.deepEqual(result.context.files, []);
  });

  test("setting the status again updates the existing prototype, reading every listed human's comment so far", async () => {
    const fake = fakeGitHub({
      refs: ["dossier/12-try-a-layout"],
      tree: [
        { type: "blob", path: "12-try-a-layout/prototype/index.html", sha: "s1", size: 5 },
        { type: "blob", path: "other/file.md", sha: "s2", size: 5 },
      ],
      blobs: { s1: "<p/>" },
    });
    const result = await gate({ env, github: fake.github, config: CONFIG, readStatus: at("needs-prototype"), selectComments: comments });
    assert.equal(result.reason, "start");
    assert.equal(result.context.round, "update");
    assert.deepEqual(result.context.files, [{ path: "index.html", content: "<p/>" }]);
    assert.deepEqual(result.context.comments.map(({ body }) => body), ["Make the list denser."]);
  });
});

function fakeWriter({ tip = TIP, tree = [], refuseOnce = false } = {}) {
  const calls = [];
  let refused = false;
  let head = tip;
  const github = async (method, path, body) => {
    calls.push({ method, path, body });
    if (method === "GET" && path.startsWith("/repos/o/r/git/ref/heads/")) {
      if (head === null) throw Object.assign(new Error("404"), { status: 404 });
      return { object: { sha: head } };
    }
    if (method === "GET" && path.startsWith("/repos/o/r/git/commits/")) return { tree: { sha: "t0" } };
    if (method === "GET" && path.startsWith("/repos/o/r/git/trees/")) return { tree };
    if (method === "POST" && path.endsWith("/git/blobs")) return { sha: `blob-${calls.length}` };
    if (method === "POST" && path.endsWith("/git/trees")) return { sha: "t1" };
    if (method === "POST" && path.endsWith("/git/commits")) return { sha: "c".repeat(40) };
    if (method === "PATCH" || (method === "POST" && path.endsWith("/git/refs"))) {
      if (refuseOnce && !refused) {
        refused = true;
        throw Object.assign(new Error("422"), { status: 422 });
      }
      head = body.sha;
      return {};
    }
    if (method === "POST" && path.endsWith("/comments")) return {};
    throw new Error(`unexpected ${method} ${path}`);
  };
  return { github, calls };
}

describe("writing the prototype to the dossier branch", () => {
  const prototype = { skill: "explore-directions", summary: "Two layouts.", files: [{ path: "index.html", content: "<p/>" }] };
  const target = { repository: "o/r", branch: "dossier/12-try-a-layout", folder: "12-try-a-layout/prototype", baseSha: BASE, prototype, number: 12 };

  test("a file the new round leaves out is removed, and nothing outside the folder is touched", async () => {
    const fake = fakeWriter({
      tree: [
        { type: "blob", path: "12-try-a-layout/prototype/old.html" },
        { type: "blob", path: "12-try-a-layout/notes.md" },
      ],
    });
    const result = await writePrototype({ ...target, github: fake.github });
    assert.deepEqual(result, { head: "c".repeat(40), changed: true });
    const tree = fake.calls.find(({ method, path }) => method === "POST" && path.endsWith("/git/trees")).body.tree;
    assert.deepEqual(
      tree.map(({ path, sha }) => [path, sha === null]),
      [
        ["12-try-a-layout/prototype/old.html", true],
        ["12-try-a-layout/prototype/index.html", false],
      ],
    );
    const update = fake.calls.find(({ method }) => method === "PATCH");
    assert.equal(update.body.force, false, "the dossier branch is never force-pushed");
  });

  test("a missing branch is created from the default branch commit", async () => {
    const fake = fakeWriter({ tip: null });
    await writePrototype({ ...target, github: fake.github });
    const created = fake.calls.find(({ method, path }) => method === "POST" && path.endsWith("/git/refs"));
    assert.equal(created.body.ref, "refs/heads/dossier/12-try-a-layout");
    const commit = fake.calls.find(({ method, path }) => method === "POST" && path.endsWith("/git/commits"));
    assert.deepEqual(commit.body.parents, [BASE]);
  });

  test("a rejected push reads the branch again and pushes once more without force", async () => {
    const fake = fakeWriter({ refuseOnce: true });
    await writePrototype({ ...target, github: fake.github });
    assert.equal(fake.calls.filter(({ method }) => method === "PATCH").length, 2);
  });
});

describe("the tracker comment", () => {
  const args = { repository: "o/r", number: 12, branch: "dossier/12-try-a-layout", folder: "12-try-a-layout/prototype", head: "c".repeat(40), round: "create", summary: "Built two layouts for @someone <!-- x -->" };

  test("is posted only when the branch holds the files at the pushed commit", async () => {
    const moved = fakeWriter({ tip: TIP, tree: [{ type: "blob", path: "12-try-a-layout/prototype/index.html" }] });
    await assert.rejects(postComment({ ...args, github: moved.github }), /not at/);
    assert.ok(!moved.calls.some(({ path }) => path.endsWith("/comments")));
    const empty = fakeWriter({ tip: "c".repeat(40), tree: [] });
    await assert.rejects(postComment({ ...args, github: empty.github }), /holds no file/);
    const ready = fakeWriter({ tip: "c".repeat(40), tree: [{ type: "blob", path: "12-try-a-layout/prototype/index.html" }] });
    await postComment({ ...args, github: ready.github });
    assert.equal(ready.calls.filter(({ path }) => path.endsWith("/issues/12/comments")).length, 1);
  });

  test("links the folder on the branch, mentions no one and carries the lane marker and heading", () => {
    const body = commentBody(args);
    assert.ok(body.startsWith(`${COMMENT_MARKER}\n### work-prototype-issue / post-prototype-comment\n`), body);
    assert.ok(body.includes("(https://github.com/o/r/tree/dossier/12-try-a-layout/12-try-a-layout/prototype)"), body);
    assert.ok(!/(^|\s)@someone/.test(body), body);
    assert.ok(!body.includes("<!-- x"), body);
  });
});
