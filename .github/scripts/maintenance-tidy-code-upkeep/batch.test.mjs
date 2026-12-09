import assert from "node:assert/strict";
import { execFileSync, spawnSync } from "node:child_process";
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { after, test } from "node:test";
import { fileURLToPath } from "node:url";
import { refsIssue } from "../pr-merge/merge-holds.mjs";
import {
  blockedLine,
  branchOf,
  failureLine,
  findExisting,
  openPulls,
  parseAreas,
  parsePostMerge,
  POST_MERGE_LINES_PATH,
  prBody,
  promptText,
  pushStep,
  slotsLeft,
  sortSweeps,
  staysInArea,
  staysInPostMerge,
  staysInPostMergeLines,
  sweepRecord,
  validatePlan,
} from "./batch.mjs";
process.env.GIT_CONFIG_GLOBAL ??= "/dev/null";
process.env.GIT_CONFIG_NOSYSTEM = "1";

const BASE = "a".repeat(40);
const HEAD = "b".repeat(40);
const DATE = "2026-11-03";
const areas = [
  { area: "plugins/bugs", glob: "plugins/bugs/**", slug: "plugins-bugs", overdue: false },
  { area: "scripts", glob: "scripts/**", slug: "scripts", overdue: true },
];
const ctx = { areas, date: DATE, baseSha: BASE };
const prSweep = (over = {}) => ({
  slug: "plugins-bugs",
  outcome: "pr",
  branch: "chore/tidy-adhoc-plugins-bugs-2026-11-03",
  head_sha: HEAD,
  pr: { title: "refactor(bugs): name the lane reader", body: "## Summary\n\nNamed the lane reader." },
  ...over,
});
const planText = (sweeps, over = {}) => JSON.stringify({ schema: "tidy-code-upkeep-plan/1", base_sha: BASE, sweeps, ...over });
const rawLine = (path, mode = "100644") => `:${mode} ${mode} ${"0".repeat(40)} ${"1".repeat(40)} M\t${path}`;

test("the branch is the shape tidy's ad hoc scope names", () => {
  assert.equal(branchOf("plugins-bugs", DATE), "chore/tidy-adhoc-plugins-bugs-2026-11-03");
});

test("the prompt names each area's branch and in-place arguments, and forbids pushing", () => {
  const text = promptText({ areas, date: DATE, baseSha: BASE });
  assert.match(text, /branch `chore\/tidy-adhoc-scripts-2026-11-03`, arguments `scripts\/\*\* in-place=commit`/);
  assert.match(text, /Push nothing, open no pull request and file no issue/);
  assert.match(text, /after each area you finish or find blocked, rewrite \.work\/upkeep-plan\.json whole/);
  assert.doesNotMatch(text, /No related issue/);
});

test("parseAreas refuses a glob that could break out of the prompt", () => {
  assert.equal(parseAreas(JSON.stringify(areas)).length, 2);
  assert.throws(() => parseAreas(JSON.stringify([{ area: "x", glob: "x/**`; id", slug: "x" }])));
  assert.throws(() => parseAreas(JSON.stringify([{ area: "x", glob: "x/**", slug: "X Y" }])));
  assert.throws(() => parseAreas("[]"));
});

test("validatePlan accepts a clean and a pr sweep", () => {
  const sweeps = [prSweep(), { slug: "scripts", outcome: "clean" }];
  assert.deepEqual(validatePlan(planText(sweeps), ctx), sweeps);
});

test("validatePlan refuses each bad field, naming no value", () => {
  const bad = [
    [planText([], { schema: "other" }), /schema/],
    [planText([], { base_sha: HEAD }), /base_sha/],
    [planText([{ slug: "plugins-other", outcome: "clean" }]), /slug is not an area/],
    [planText([{ slug: "scripts", outcome: "clean" }, { slug: "scripts", outcome: "clean" }]), /repeats/],
    [planText([prSweep({ branch: "chore/tidy-adhoc-scripts-2026-11-03" })]), /branch/],
    [planText([prSweep({ head_sha: BASE })]), /head_sha/],
    [planText([prSweep({ pr: { title: "tidied things", body: "" } })]), /title/],
    [planText([prSweep({ pr: { title: "chore: x\ny", body: "" } })]), /title/],
    [planText([prSweep({ outcome: "merged" })]), /outcome/],
    ["not json secret-value", /not valid JSON/],
  ];
  for (const [text, why] of bad) {
    assert.throws(() => validatePlan(text, ctx), (error) => why.test(error.message) && !error.message.includes("secret-value"));
  }
});

test("validatePlan accepts a blocked sweep with a reason and refuses one without", () => {
  const blocked = { slug: "scripts", outcome: "blocked", reason: "the area's build needs a tool the runner lacks" };
  assert.deepEqual(validatePlan(planText([blocked]), ctx), [blocked]);
  assert.throws(() => validatePlan(planText([{ slug: "scripts", outcome: "blocked" }]), ctx), /reason/);
  assert.throws(() => validatePlan(planText([{ ...blocked, reason: "x".repeat(201) }]), ctx), /reason/);
});

test("a blocked area's warning keeps its reason to one plain line", () => {
  assert.equal(blockedLine({ slug: "scripts", reason: "build fails:\n::error::x" }), "upkeep area scripts is blocked: build fails error x");
});

test("a branch stays in its area, a plugin area may add its own fragment", () => {
  assert.equal(staysInArea(rawLine("plugins/bugs/a.sh"), "plugins/bugs"), true);
  assert.equal(staysInArea(`${rawLine("plugins/bugs/a.sh")}\n${rawLine(".changes/bugs/x.md")}`, "plugins/bugs"), true);
  assert.equal(staysInArea(rawLine(".changes/review/x.md"), "plugins/bugs"), false);
  assert.equal(staysInArea(rawLine("plugins/review/a.sh"), "plugins/bugs"), false);
  assert.equal(staysInArea(rawLine(".changes/bugs/x.md"), "scripts"), false);
  assert.equal(staysInArea(rawLine("plugins/bugs/link", "120000"), "plugins/bugs"), false);
  assert.equal(staysInArea("", "plugins/bugs"), false);
});

test("sortSweeps records a clean sweep and a refused one, and keeps a good branch", () => {
  const out = sortSweeps([prSweep(), { slug: "scripts", outcome: "clean" }], areas, { rawOf: () => rawLine("plugins/bugs/a.sh"), binary: () => false });
  assert.deepEqual(out.recorded, ["scripts"]);
  assert.deepEqual(out.kept.map((sweep) => sweep.slug), ["plugins-bugs"]);
  const outside = sortSweeps([prSweep()], areas, { rawOf: () => rawLine("scripts/a.sh"), binary: () => false });
  assert.deepEqual(outside, { kept: [], recorded: ["plugins-bugs"] });
  const binary = sortSweeps([prSweep()], areas, { rawOf: () => rawLine("plugins/bugs/a.png"), binary: () => true });
  assert.deepEqual(binary, { kept: [], recorded: ["plugins-bugs"] });
});

test("sortSweeps refuses a branch that changes a hold path", () => {
  const held = { ...areas[0], area: "plugins/source-control", slug: "plugins-source-control" };
  const sweep = prSweep({ slug: "plugins-source-control" });
  const raw = rawLine("plugins/source-control/skills/babysit-prs/scripts/diff_risk.py");
  assert.deepEqual(sortSweeps([sweep], [held], { rawOf: () => raw, binary: () => false }), { kept: [], recorded: ["plugins-source-control"] });
});

test("the sweep record holds git's committer time as a number, and the slugs", () => {
  assert.equal(sweepRecord(["scripts"], "1793000000"), '{"at":1793000000,"slugs":["scripts"]}');
});

test("slotsLeft is limit minus open, and none while throttled or over the limit", () => {
  assert.equal(slotsLeft({ open: 2, limit: 3, throttled: false }), 1);
  assert.equal(slotsLeft({ open: 3, limit: 3, throttled: true }), 0);
  assert.equal(slotsLeft({ open: 5, limit: 3, throttled: false }), 0);
});

test("a re-run's reused branch uses a slot, so the run stays within the cap", () => {
  let slots = 2;
  const actions = [{ exists: true, head: HEAD }, { exists: false }, { exists: false }].map((existing) => {
    const step = pushStep(existing, slots);
    slots = step.slots;
    return step.action;
  });
  assert.deepEqual(actions, ["reuse", "push", "past-cap"]);
});

test("a branch that already has its pull request uses no slot", () => {
  assert.deepEqual(pushStep({ exists: true }, 1), { action: "done", slots: 1 });
});

const OTHER = "e".repeat(40);
const reader = (routes) => async (path) => {
  const hit = Object.keys(routes).find((prefix) => path.includes(prefix));
  return hit ? routes[hit] : null;
};

test("a re-run finds its branch at the planned tree and hands publish the tip", async () => {
  const read = reader({ "/git/ref/": { object: { sha: HEAD } }, "/git/commits/": { tree: { sha: "tree" } } });
  assert.deepEqual(await findExisting(read, "o/r", { branch: "b", tree: "tree", i: 0 }), { exists: true, head: HEAD });
});

test("no branch yet is not an existing one", async () => {
  assert.deepEqual(await findExisting(reader({}), "o/r", { branch: "b", tree: "tree", i: 0 }), { exists: false });
});

test("another tree with a pull request is done; with none it stops the run", async () => {
  const routes = { "/git/ref/": { object: { sha: HEAD } }, "/git/commits/": { tree: { sha: "other" } } };
  assert.deepEqual(await findExisting(reader({ ...routes, "/pulls?": [{ number: 1 }] }), "o/r", { branch: "b", tree: "tree", i: 0 }), { exists: true });
  await assert.rejects(findExisting(reader({ ...routes, "/pulls?": [] }), "o/r", { branch: "b", tree: "tree", i: 2 }), /sweeps\[2\]/);
});

test("openPulls opens only branches at their head with no pull request", async () => {
  const a = prSweep();
  const posted = [];
  const read = async (path, options = {}) => {
    if (options.method === "POST") return posted.push(options.body.head);
    if (path.includes("/git/ref/heads/moved")) return { object: { sha: OTHER } };
    if (path.includes("/git/ref/")) return { object: { sha: HEAD } };
    return path.includes("has-pr") ? [{ number: 1 }] : [];
  };
  const sweeps = [a, { ...a, branch: "has-pr" }, { ...a, branch: "moved" }, { ...a, branch: "not-pushed" }];
  const heads = { [a.branch]: HEAD, "has-pr": HEAD, moved: HEAD };
  assert.equal(await openPulls(read, "o/r", sweeps, heads, "12894"), 1);
  assert.deepEqual(posted, [a.branch]);
});

const SPEC = "12894";
const pullReader = (posted) => async (path, options = {}) => {
  if (options.method === "POST") return posted.push(options.body.body);
  return path.includes("/git/ref/") ? { object: { sha: HEAD } } : [];
};

test("each pull request's body opens with Refs: to the configured spec issue, the link pr-verify reads", async () => {
  const posted = [];
  await openPulls(pullReader(posted), "o/r", [prSweep()], { [prSweep().branch]: HEAD }, SPEC);
  assert.equal(posted.length, 1);
  assert.equal(posted[0].split("\n")[0], "Refs: #12894");
  assert.equal(refsIssue(posted[0]), 12894);
  assert.match(posted[0], /## Summary\n\nNamed the lane reader\.$/);
});

test("with no spec issue configured the batch opens no pull request and says why", async () => {
  for (const missing of ["", undefined, "0", "#12894", "12894 "]) {
    const posted = [];
    await assert.rejects(openPulls(pullReader(posted), "o/r", [prSweep()], { [prSweep().branch]: HEAD }, missing), /upkeep_spec_issue/);
    assert.deepEqual(posted, []);
    assert.throws(() => prBody("## Summary", missing), /upkeep_spec_issue/);
  }
});

test("a body that links another issue is refused: a second Refs line unlinks the spec, a closing keyword overrides it", () => {
  assert.equal(prBody("## Summary\n\nRefs: #12894", SPEC).split("\n")[0], "Refs: #12894");
  for (const body of ["Refs: #7585", "## Related\n\nRefs: #1, #2", "Closes #7585", "## Fix\n\nThis fixes #12.", "resolves melodic-software/other#3", "Fixes https://github.com/melodic-software/claude-code-plugins/issues/123", "closed: http://github.com/acme/widgets/issues/9"]) {
    assert.throws(() => prBody(body, SPEC), /another issue/, body);
  }
});

test("a failed command's error line names no stderr, which can hold file or model text", () => {
  const error = new Error("Command failed: git -C repo apply\nSECRET-FILE-TEXT\n::error::forged");
  assert.equal(failureLine(error), "::error::a command failed");
  assert.equal(failureLine(new Error("the plan\nis malformed")), "::error::the plan is malformed");
});

const postMerge = {
  slug: "post-merge",
  since: "2026-11-02T05:27:00.000Z",
  prs: [
    { number: 101, sha: "1".repeat(40) },
    { number: 102, sha: "2".repeat(40) },
  ],
  files: ["plugins/bugs/a.sh", "scripts/b.sh"],
};

test("parseAreas allows an empty list only when allowEmpty is set, and parsePostMerge validates its payload", () => {
  assert.deepEqual(parseAreas("[]", { allowEmpty: true }), []);
  assert.equal(parsePostMerge(""), null);
  assert.equal(parsePostMerge("   "), null);
  assert.deepEqual(parsePostMerge(JSON.stringify(postMerge)), postMerge);
  for (const bad of [
    { ...postMerge, slug: "other" },
    { ...postMerge, prs: [] },
    { ...postMerge, prs: [{ number: 1, sha: "short" }] },
    { ...postMerge, files: [] },
    { ...postMerge, files: ["../escape"] },
    { ...postMerge, files: ["a `id`"] },
  ]) {
    assert.throws(() => parsePostMerge(JSON.stringify(bad)));
  }
});

test("promptText covers post-merge alongside areas and on its own", () => {
  const both = promptText({ areas, postMerge, date: DATE, baseSha: BASE });
  assert.match(both, /#101, #102/);
  assert.match(both, /branch `chore\/tidy-adhoc-post-merge-2026-11-03`/);
  assert.match(both, /skill `code-tidying:tidy-diff` and argument `\.lane\/post-merge-lines\.tsv`/);
  const only = promptText({ areas: [], postMerge, date: DATE, baseSha: BASE });
  assert.match(only, /chore\/tidy-adhoc-post-merge-2026-11-03/);
  assert.doesNotMatch(only, /code-tidying:tidy`/);
});

test("validatePlan accepts at most one post-merge entry only when postMerge is planned", () => {
  const pmSweep = prSweep({ slug: "post-merge", branch: "chore/tidy-adhoc-post-merge-2026-11-03" });
  assert.deepEqual(validatePlan(planText([pmSweep]), { areas: [], postMerge, date: DATE, baseSha: BASE }), [pmSweep]);
  assert.throws(() => validatePlan(planText([pmSweep]), ctx), /slug is not an area/);
  assert.throws(
    () => validatePlan(planText([{ slug: "post-merge", outcome: "clean" }, pmSweep]), { areas: [], postMerge, date: DATE, baseSha: BASE }),
    /repeats/,
  );
});

test("staysInPostMerge allows listed files and matching new plugin changelog fragments only", () => {
  const addedFrag = (path) => `:000000 100644 ${"0".repeat(40)} ${"1".repeat(40)} A\t${path}`;
  const deletedFile = (path) => `:100644 000000 ${"1".repeat(40)} ${"0".repeat(40)} D\t${path}`;
  assert.equal(staysInPostMerge(rawLine("plugins/bugs/a.sh"), postMerge.files), true);
  assert.equal(staysInPostMerge(`${rawLine("plugins/bugs/a.sh")}\n${addedFrag(".changes/bugs/x.md")}`, postMerge.files), true);
  assert.equal(staysInPostMerge(`${rawLine("scripts/b.sh")}\n${addedFrag(".changes/bugs/x.md")}`, postMerge.files), false);
  assert.equal(staysInPostMerge(`${rawLine("plugins/bugs/a.sh")}\n${rawLine(".changes/bugs/existing.md")}`, postMerge.files), false);
  assert.equal(staysInPostMerge(rawLine("scripts/unlisted.sh"), postMerge.files), false);
  assert.equal(staysInPostMerge(deletedFile("scripts/b.sh"), postMerge.files), false);
  assert.equal(staysInPostMerge(rawLine("scripts/b.sh", "120000"), postMerge.files), false);
});

test("staysInPostMergeLines enforces allowed lines, ignores changelog fragments, and resists diff-body header spoofing", () => {
  const allowed = [{ start: 10, count: 3, path: "scripts/b.sh" }];
  const inRange = [
    "diff --git a/scripts/b.sh b/scripts/b.sh",
    "--- a/scripts/b.sh",
    "+++ b/scripts/b.sh",
    "@@ -10,2 +10,2 @@",
    "-old10",
    "-old11",
    "+new10",
    "+new11",
    "diff --git a/.changes/bugs/x.md b/.changes/bugs/x.md",
    "--- /dev/null",
    "+++ b/.changes/bugs/x.md",
    "@@ -0,0 +1,2 @@",
    "+### Changed",
    "+- x",
  ].join("\n");
  assert.equal(staysInPostMergeLines(inRange, allowed), true);

  const adjacentInsert = ["diff --git a/scripts/b.sh b/scripts/b.sh", "--- a/scripts/b.sh", "+++ b/scripts/b.sh", "@@ -12,0 +13,1 @@", "+inserted"].join("\n");
  assert.equal(staysInPostMergeLines(adjacentInsert, allowed), true);

  const outOfRange = ["diff --git a/scripts/b.sh b/scripts/b.sh", "--- a/scripts/b.sh", "+++ b/scripts/b.sh", "@@ -15,1 +15,1 @@", "-old15", "+new15"].join("\n");
  assert.equal(staysInPostMergeLines(outOfRange, allowed), false);

  const spoofedHeader = [
    "diff --git a/scripts/b.sh b/scripts/b.sh",
    "--- a/scripts/b.sh",
    "+++ b/scripts/b.sh",
    "@@ -10,1 +10,1 @@",
    "-old10",
    "+++ b/.changes/bugs/spoof.md",
    "@@ -50,1 +50,1 @@",
    "-old50",
    "+new50",
  ].join("\n");
  assert.equal(staysInPostMergeLines(spoofedHeader, allowed), false);

  const deleted = ["diff --git a/scripts/b.sh b/scripts/b.sh", "--- a/scripts/b.sh", "+++ /dev/null", "@@ -10,1 +0,0 @@", "-old10"].join("\n");
  assert.equal(staysInPostMergeLines(deleted, allowed), false);
});

test("sortSweeps keeps an in-line-scope post-merge branch and drops an out-of-line-scope one", () => {
  const pmSweep = prSweep({ slug: "post-merge", branch: "chore/tidy-adhoc-post-merge-2026-11-03" });
  const allowedRows = [{ start: 10, count: 2, path: "scripts/b.sh" }];
  const goodDiff = "diff --git a/scripts/b.sh b/scripts/b.sh\n--- a/scripts/b.sh\n+++ b/scripts/b.sh\n@@ -10,1 +10,1 @@\n-a\n+b";
  const badDiff = "diff --git a/scripts/b.sh b/scripts/b.sh\n--- a/scripts/b.sh\n+++ b/scripts/b.sh\n@@ -20,1 +20,1 @@\n-a\n+b";
  const kept = sortSweeps([pmSweep], [], {
    postMerge,
    allowedRows,
    rawOf: () => rawLine("scripts/b.sh"),
    diffOf: () => goodDiff,
    binary: () => false,
  });
  assert.deepEqual(kept, { kept: [pmSweep], recorded: [] });
  const dropped = sortSweeps([pmSweep], [], {
    postMerge,
    allowedRows,
    rawOf: () => rawLine("scripts/b.sh"),
    diffOf: () => badDiff,
    binary: () => false,
  });
  assert.deepEqual(dropped, { kept: [], recorded: [] });
  const clean = sortSweeps([{ slug: "post-merge", outcome: "clean" }], [], {
    postMerge,
    allowedRows,
    rawOf: () => "",
    diffOf: () => "",
    binary: () => false,
  });
  assert.deepEqual(clean, { kept: [], recorded: ["post-merge"] });
});

const BATCH_SCRIPT = join(dirname(fileURLToPath(import.meta.url)), "batch.mjs");
const batchDir = mkdtempSync(join(tmpdir(), "batch-lines-"));
after(() => rmSync(batchDir, { recursive: true, force: true }));

test("batch.mjs lines writes surviving start/count/path rows for POST_MERGE", () => {
  const repo = join(batchDir, "repo");
  mkdirSync(join(repo, "scripts"), { recursive: true });
  writeFileSync(join(repo, "scripts/b.sh"), "one\ntwo\n");
  const g = (...args) =>
    execFileSync("git", ["-c", "user.name=t", "-c", "user.email=t@t", "-c", "commit.gpgsign=false", ...args], { cwd: repo, encoding: "utf8" }).trim();
  g("init", "-q");
  g("add", ".");
  g("commit", "-qm", "base");
  writeFileSync(join(repo, "scripts/b.sh"), "one\ntwo\nthree\nfour\n");
  g("add", "scripts/b.sh");
  g("commit", "-qm", "pr");
  const sha = g("rev-parse", "HEAD");
  const outFile = join(batchDir, "post-merge-lines.tsv");
  const pmEnv = JSON.stringify({ slug: "post-merge", prs: [{ number: 50, sha }], files: ["scripts/b.sh"] });
  const res = spawnSync("node", [BATCH_SCRIPT, "lines"], {
    encoding: "utf8",
    env: { ...process.env, REPO_DIR: repo, BASE_SHA: sha, POST_MERGE: pmEnv, OUT_FILE: outFile },
  });
  assert.equal(res.status, 0, res.stderr || res.stdout);
  assert.equal(readFileSync(outFile, "utf8"), "3\t2\tscripts/b.sh\n");
  assert.equal(POST_MERGE_LINES_PATH, ".lane/post-merge-lines.tsv");

  const missingOut = join(batchDir, "missing-lines.tsv");
  const badPmEnv = JSON.stringify({ slug: "post-merge", prs: [{ number: 51, sha: "f".repeat(40) }], files: ["scripts/b.sh"] });
  const failed = spawnSync("node", [BATCH_SCRIPT, "lines"], {
    encoding: "utf8",
    env: { ...process.env, REPO_DIR: repo, BASE_SHA: sha, POST_MERGE: badPmEnv, OUT_FILE: missingOut },
  });
  assert.equal(failed.status, 1);
  assert.match(failed.stdout, /post-merge lines could not be computed/);
});
