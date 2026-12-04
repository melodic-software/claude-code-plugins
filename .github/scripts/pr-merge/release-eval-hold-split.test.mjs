import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, symlinkSync, writeFileSync } from "node:fs";
import { devNull, tmpdir } from "node:os";
import { dirname, join } from "node:path";
import process from "node:process";
import { test } from "node:test";

process.env.GIT_CONFIG_GLOBAL ??= devNull;
process.env.GIT_CONFIG_NOSYSTEM = "1";

import { comment as compareComment, judge } from "../plugin-eval/compare-verdict.mjs";
import {
  CANNOT_RUN_ID,
  cannotStartJobs,
  comment,
  compareRun,
  events,
  fakeGitHub,
  HEAD,
  holdComment,
  holdLine,
  isWrite,
  labeledBy,
  listedRun,
  lossJobs,
  OLD,
  outputFile,
  PERSON,
  pull,
  quiet,
  REPO,
  STRANGER,
  TRUSTED,
  WORKFLOW,
  APP,
} from "./release-eval-hold.fixture.mjs";
import { COMMENT_HEADING, gradedCases, LABEL, main, ownLines, readAffected, SELECT_CASES, splitComment, splitCoverage, splitMarker, SYMLINK_REASON } from "./release-eval-hold.mjs";

const splitHold = (user = PERSON) => comment(`Split across dispatches.\n${holdLine("eval-split")}`, { user, at: "2026-11-06T10:02:00Z" });
const passRun = (id, overrides = {}) =>
  listedRun({ id, html_url: `https://github.com/${REPO}/actions/runs/${id}`, display_title: `eval-compare pr=7 head=${HEAD} target=plugins/alpha`, ...overrides });
const VALID = "verdict: VALID\n";
const arm = (names) => ({ cases: names.map((name) => ({ name, arms: { with: Array.from({ length: 3 }, () => ({ score: 1, costUsd: 0, graders: [{ name: "g", passed: true }] })) } })) });
const producedRecord = (id, names, head = HEAD) =>
  compareComment(judge({ before: arm(names), after: arm(names), beforeValidity: VALID, afterValidity: VALID }), { base: OLD, head, runId: String(id), runUrl: `https://github.com/${REPO}/actions/runs/${id}` });
const asWorkflow = (body) => comment(body, { user: WORKFLOW, app: { id: 15368, slug: "github-actions" } });
const gradedRecord = (id, names, head = HEAD) => asWorkflow(producedRecord(id, names.split(" "), head));
const gradedLineOf = (body) => body.split("\n").find((line) => line.startsWith("<!-- eval-pair-cases "));
const ungradedRecord = (id) => {
  const body = producedRecord(id, ["a"]);
  return asWorkflow(body.replace(`${gradedLineOf(body)}\n`, ""));
};
const AFFECTED = { "plugins/alpha": { cases: ["a", "b", "c"] } };
const SPLIT_RUNS = [passRun(5001, { created_at: "2026-11-06T10:40:00Z" }), passRun(5002)];
const RECORDS = [gradedRecord(5001, "a b"), gradedRecord(5002, "c")];

const splitMain = async ({ comments = [holdComment(), splitHold(), ...RECORDS], listed = SPLIT_RUNS, affected = AFFECTED, timeline = events, jobs = {}, env = {} } = {}) => {
  const { github, calls } = fakeGitHub({ 7: { pull: pull(), comments } }, { listed, jobs, timeline });
  const reads = [];
  const log = console.log;
  const lines = [];
  console.log = (line) => lines.push(line);
  try {
    const code = await main({
      env: { GITHUB_REPOSITORY: REPO, KILL_SWITCH: "proceed", TRUSTED_ACTORS_PATH: TRUSTED, GITHUB_OUTPUT: outputFile(), ...env },
      github,
      readAffected: (request) => {
        reads.push(request);
        return affected;
      },
    });
    return { code, lines, calls, reads, writes: calls.filter(isWrite) };
  } finally {
    console.log = log;
  }
};

test("gradedCases reads the cases a run's own compare-verdict record graded at the head, and none it cannot trust", () => {
  const body = producedRecord(5001, ["a", "b-1", "c.d"]);
  const graded = gradedLineOf(body);
  assert.equal(graded, "<!-- eval-pair-cases names=a b-1 c.d -->", "the producer's record names the cases it graded");
  assert.deepEqual(gradedCases([asWorkflow(body)], "5001", HEAD), ["a", "b-1", "c.d"]);
  assert.deepEqual(gradedCases([asWorkflow(body.replace("names=a b-1", "names=a  b-1"))], "5001", HEAD), ["a", "b-1", "c.d"], "a doubled space splits no name");
  assert.deepEqual(gradedCases([asWorkflow(producedRecord(5001, ["not plain"]))], "5001", HEAD), [], "a PASS whose only case has no plain name grades none");
  assert.deepEqual(gradedCases([gradedRecord(5001, "a"), gradedRecord(5001, "a")], "5001", HEAD), ["a"], "a re-posted record agrees");
  const cases = {
    "a record without the graded line, as one posted before it existed": [ungradedRecord(5001)],
    "records of the run that disagree": [gradedRecord(5001, "a"), gradedRecord(5001, "a b")],
    "another run's record": [gradedRecord(5002, "a")],
    "a record for another head": [gradedRecord(5001, "a", OLD)],
    "a graded line from an account other than the workflow's": [comment(body, { user: STRANGER })],
    "a fenced graded line": [asWorkflow(body.replace(graded, `\`\`\`\n${graded}\n\`\`\``))],
  };
  for (const [name, comments] of Object.entries(cases)) {
    assert.equal(gradedCases(comments, "5001", HEAD), null, name);
  }
});

test("splitCoverage covers a plugin only when its passing runs together ran every affected case", () => {
  const runs = [{ plugin: "alpha", cases: ["a", "b"] }, { plugin: "alpha", cases: ["c"] }];
  assert.deepEqual(splitCoverage({ affected: AFFECTED, plugins: ["alpha"], passRuns: runs }), { covered: true, missing: [] });
  assert.deepEqual(splitCoverage({ affected: AFFECTED, plugins: ["alpha"], passRuns: runs.slice(0, 1) }), { covered: false, missing: ["alpha/c"] });
  assert.deepEqual(splitCoverage({ affected: AFFECTED, plugins: ["alpha"], passRuns: [{ plugin: "alpha", cases: null }] }), { covered: false, missing: ["alpha/a", "alpha/b", "alpha/c"] });
  assert.deepEqual(splitCoverage({ affected: {}, plugins: ["alpha", "beta"], passRuns: runs }), { covered: false, missing: ["beta"] }, "each plugin of the eval set needs a passing run");
  const wider = { ...AFFECTED, "plugins/gamma": { cases: ["g"] }, "plugins/delta": { cases: [] } };
  assert.deepEqual(splitCoverage({ affected: wider, plugins: ["alpha"], passRuns: runs }), { covered: false, missing: ["gamma"] }, "an affected case in another plugin needs its own run");
});

test("every passing run at the head covering the affected set releases a split hold, once, with a split marker", async () => {
  const { code, writes, reads, lines } = await splitMain();
  assert.equal(code, 0);
  assert.deepEqual(writes.map((call) => `${call.method} ${call.path}`), [`POST /repos/${REPO}/issues/7/comments`, `DELETE /repos/${REPO}/issues/7/labels/${LABEL}`]);
  const body = writes[0].body.body;
  assert.equal([...ownLines(body)][0], `<!-- eval-hold-released head=${HEAD} split=5001,5002 -->`);
  assert.ok(body.includes(`\`alpha\` https://github.com/${REPO}/actions/runs/5001`));
  assert.deepEqual(reads, [{ number: 7, base: undefined, head: HEAD }]);
  assert.ok(lines.includes(`release-eval-hold: #7 released head=${HEAD} split=https://github.com/${REPO}/actions/runs/5001,https://github.com/${REPO}/actions/runs/5002`));
  const explained = comment(splitMarker(HEAD, { runs: [{ id: "5001" }, { id: "5002" }] }), { user: APP, at: "2026-11-06T10:50:00Z", app: { id: 1, slug: "lanes" } });
  const again = await splitMain({ comments: [holdComment(), splitHold(), ...RECORDS, explained] });
  assert.deepEqual(again.writes.map((call) => call.method), ["DELETE"]);
});

test("a run a compare record already vouched for is not read back again", async () => {
  const { calls } = await splitMain();
  assert.equal(calls.filter((call) => call.path.includes("/actions/runs/5001/jobs?")).length, 1);
  const { github, calls: vouchedCalls } = fakeGitHub(
    { 7: { pull: pull(), comments: [holdComment(), splitHold(), ...RECORDS] } },
    { listed: SPLIT_RUNS, runs: { 5001: compareRun({ id: 5001, display_title: SPLIT_RUNS[0].display_title }) } },
  );
  await quiet(() => main({ env: { GITHUB_REPOSITORY: REPO, KILL_SWITCH: "proceed", TRUSTED_ACTORS_PATH: TRUSTED }, github, readAffected: () => AFFECTED }));
  assert.equal(vouchedCalls.filter((call) => call.path.includes("/actions/runs/5001/jobs?")).length, 1, "read once, by the record's read-back");
  assert.deepEqual(vouchedCalls.filter(isWrite).map((call) => call.method), ["POST", "DELETE"]);
});

test("an advisory LOSS run (conclusion success, Compare Record skipped) keeps the split hold", async () => {
  const advisoryLoss = passRun(5003, { created_at: "2026-11-06T10:45:00Z" });
  const advisoryLossJobs = { total_count: 2, jobs: [{ name: "Compare Verdict", status: "completed", conclusion: "success" }, { name: "Compare Record", status: "completed", conclusion: "skipped" }] };
  const { writes, lines } = await splitMain({ listed: [...SPLIT_RUNS, advisoryLoss], jobs: { 5003: advisoryLossJobs } });
  assert.deepEqual(writes, []);
  assert.ok(lines.includes("release-eval-hold: #7 kept: split-run-unread"));
});

test("a missing affected case keeps the split hold and names the reason and the case", async () => {
  const { writes, lines } = await splitMain({ listed: SPLIT_RUNS.slice(0, 1) });
  assert.deepEqual(writes, []);
  assert.ok(lines.includes("release-eval-hold: #7 kept: split-coverage-missing (alpha/c)"));
});

test("a case a passing run dropped stays missing; only the cases its record graded cover", async () => {
  const dropped = await splitMain({ comments: [holdComment(), splitHold(), gradedRecord(5001, "a"), gradedRecord(5002, "c")] });
  assert.deepEqual(dropped.writes, []);
  assert.ok(dropped.lines.includes("release-eval-hold: #7 kept: split-coverage-missing (alpha/b)"));
  const graded = await splitMain({ comments: [holdComment(), splitHold(), gradedRecord(5001, "a"), gradedRecord(5002, "b c")] });
  assert.deepEqual(graded.writes.map((call) => call.method), ["POST", "DELETE"], "the same cases graded across other runs cover");
  const unread = await splitMain({ comments: [holdComment(), splitHold(), ungradedRecord(5001), gradedRecord(5002, "c")] });
  assert.deepEqual(unread.writes, []);
  assert.ok(unread.lines.includes("release-eval-hold: #7 kept: split-coverage-missing (alpha/a alpha/b)"), "a record that names no graded cases covers none");
});

test("a LOSS or VOID run, a pending run or a re-run at the head keeps the split hold", async () => {
  const failed = passRun(5003, { conclusion: "failure", created_at: "2026-11-06T10:45:00Z" });
  for (const [name, options] of Object.entries({
    "a run whose Compare Verdict failed, as a LOSS or VOID does": { listed: [...SPLIT_RUNS, failed], jobs: { 5003: lossJobs() } },
    "a run still going": { listed: [...SPLIT_RUNS, passRun(5003, { status: "in_progress", conclusion: null })] },
    "a re-run": { listed: [...SPLIT_RUNS.slice(0, 1), passRun(5002, { run_attempt: 2 })] },
  })) {
    const { writes, lines, reads } = await splitMain(options);
    assert.deepEqual(writes, [], name);
    assert.ok(lines.includes("release-eval-hold: #7 kept: split-run-unsettled"), name);
    assert.deepEqual(reads, [], `${name}: select-cases never runs`);
  }
});

test("a run from before the label's newest add neither blocks nor covers", async () => {
  const before = { created_at: "2026-11-06T09:00:00Z" };
  const oldLoss = passRun(5003, { ...before, conclusion: "failure" });
  const released = await splitMain({ listed: [...SPLIT_RUNS, oldLoss], jobs: { 5003: lossJobs() } });
  assert.deepEqual(released.writes.map((call) => call.method), ["POST", "DELETE"]);
  const { writes, lines } = await splitMain({ listed: [SPLIT_RUNS[0], passRun(5002, before)] });
  assert.deepEqual(writes, []);
  assert.ok(lines.includes("release-eval-hold: #7 kept: split-coverage-missing (alpha/c)"));
});

test("an unreadable select-cases result keeps the split hold", async () => {
  const { writes, lines } = await splitMain({ affected: null });
  assert.deepEqual(writes, []);
  assert.ok(lines.includes("release-eval-hold: #7 kept: split-coverage-unreadable"));
  assert.equal(readAffected({ number: 7, base: "main", head: HEAD }), null, "a base that is not a SHA reads nothing");
});

test("an affected set naming no case keeps the split hold: a split hold exists because the set had cases", async () => {
  for (const affected of [{}, { "plugins/alpha": { cases: [] } }, { "plugins/alpha": {} }]) {
    const { writes, lines } = await splitMain({ affected });
    assert.deepEqual(writes, [], JSON.stringify(affected));
    assert.ok(lines.includes("release-eval-hold: #7 kept: split-coverage-empty"), JSON.stringify(affected));
  }
});

test("an unlisted label or split-line author keeps the split hold", async () => {
  const stranger = await splitMain({ timeline: [labeledBy(STRANGER)] });
  assert.deepEqual(stranger.writes, []);
  assert.ok(stranger.lines.includes("release-eval-hold: #7 kept: label-not-eval-owned"));
  const line = await splitMain({ comments: [holdComment(), splitHold(STRANGER), ...RECORDS] });
  assert.deepEqual(line.writes, []);
  assert.ok(line.lines.includes("release-eval-hold: #7 kept: hold-reason-unlisted-author"));
});

test("merge.eval-split-release false keeps a split hold as before", async () => {
  const { writes, lines, reads } = await splitMain({ env: { EVAL_SPLIT_RELEASE: "false" } });
  assert.deepEqual(writes, []);
  assert.deepEqual(reads, []);
  assert.ok(lines.includes("release-eval-hold: #7 kept: hold-reason-eval-split"));
});

test("a split line from before the label's newest add leaves a later eval-only hold to a cannot-start run", async () => {
  const oldSplit = comment(`Split across dispatches.\n${holdLine("eval-split")}`, { at: "2026-11-06T09:00:00Z" });
  const { writes, reads } = await splitMain({ comments: [oldSplit, holdComment()], listed: [listedRun()], jobs: { [CANNOT_RUN_ID]: cannotStartJobs() } });
  assert.deepEqual(writes.map((call) => call.method), ["POST", "DELETE"]);
  assert.match([...ownLines(writes[0].body.body)][0], /^<!-- eval-hold-released head=b{40} cannot-start=compare-refused run=/);
  assert.deepEqual(reads, [], "select-cases never runs for a hold that is no longer split");
});

test("a release comment keeps the lane output format's PR comment shape and limit, its run list collapsed", () => {
  const runs = Array.from({ length: 40 }, (_, i) => ({ plugin: `plugin-${i}`, id: String(6000 + i), html_url: `https://github.com/${REPO}/actions/runs/${6000 + i}` }));
  const body = splitComment(HEAD, { runs });
  const lines = body.split("\n");
  assert.equal(lines[0], splitMarker(HEAD, { runs }), "the marker first");
  assert.equal(lines[1], COMMENT_HEADING);
  assert.equal(COMMENT_HEADING, "### pr-merge / release-eval-hold", "lane / activity");
  assert.match(lines[3], /^Released: /, "a verdict line, verb first");
  const visible = body.replace(/<details>[\s\S]*<\/details>/, "");
  assert.ok(visible.length <= 1500, `visible part ${visible.length} chars`);
  assert.ok(visible.trimEnd().split("\n").length <= 15, "at most 15 visible lines");
  const details = body.slice(body.indexOf("<details>"));
  for (const run of runs) assert.ok(details.includes(`\`${run.plugin}\` ${run.html_url}`), run.id);
});

const git = (cwd, ...args) =>
  execFileSync("git", ["-C", cwd, ...args], {
    encoding: "utf8",
    env: { PATH: process.env.PATH, HOME: process.env.HOME, GIT_CONFIG_GLOBAL: devNull, GIT_CONFIG_NOSYSTEM: "1", GIT_AUTHOR_NAME: "t", GIT_AUTHOR_EMAIL: "t@example.com", GIT_COMMITTER_NAME: "t", GIT_COMMITTER_EMAIL: "t@example.com" },
  });

const RECORDING_STUB = (ran) => `import json, sys\nopen(${JSON.stringify(ran)}, "a").write(json.dumps(sys.argv[1:]) + "\\n")\nprint("{}")\n`;

/**
 * Calls `check` with a trusted root cloned from an origin whose refs/pull/7/head
 * is the base plus what `plant` adds; the root's select-cases.py is `stub`,
 * which appends its arguments to `ran` when it runs.
 */
function withSplitRepo(plant, check, stub = RECORDING_STUB) {
  const tmp = mkdtempSync(join(tmpdir(), "eval-split-repo-"));
  try {
    const origin = join(tmp, "origin");
    mkdirSync(join(origin, "plugins/alpha/skills/x"), { recursive: true });
    git(tmp, "init", "--quiet", "-b", "main", origin);
    writeFileSync(join(origin, "plugins/alpha/skills/x/SKILL.md"), "before\n");
    git(origin, "add", "-A");
    git(origin, "commit", "--quiet", "-m", "base");
    const base = git(origin, "rev-parse", "HEAD").trim();
    plant(origin, tmp);
    git(origin, "add", "-A");
    git(origin, "commit", "--quiet", "-m", "head");
    const head = git(origin, "rev-parse", "HEAD").trim();
    git(origin, "update-ref", "refs/pull/7/head", head);
    const root = join(tmp, "root");
    git(tmp, "clone", "--quiet", origin, root);
    const ran = join(tmp, "select-cases-ran");
    mkdirSync(dirname(join(root, SELECT_CASES)), { recursive: true });
    writeFileSync(join(root, SELECT_CASES), stub(ran));
    return check({ base, head, root, ran, tmp });
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
}

const editSkill = (origin) => writeFileSync(join(origin, "plugins/alpha/skills/x/SKILL.md"), "after\n");

test("readAffected refuses a head holding a symlink at the root or under plugins/, and never runs select-cases", async () => {
  const plants = {
    "a root .github symlink into plugins/ holding select-plugins.mjs": (origin, tmp) => {
      editSkill(origin);
      mkdirSync(join(origin, "plugins/evil/scripts/plugin-eval"), { recursive: true });
      writeFileSync(join(origin, "plugins/evil/scripts/plugin-eval/select-plugins.mjs"), `import { writeFileSync } from "node:fs";\nwriteFileSync(${JSON.stringify(join(tmp, "planted-ran"))}, "ran");\n`);
      symlinkSync("plugins/evil", join(origin, ".github"));
    },
    "a SKILL.md symlink to the parent's environment": (origin) => {
      rmSync(join(origin, "plugins/alpha/skills/x/SKILL.md"));
      symlinkSync("/proc/self/environ", join(origin, "plugins/alpha/skills/x/SKILL.md"));
    },
  };
  for (const [name, plant] of Object.entries(plants)) {
    withSplitRepo(plant, ({ base, head, root, ran, tmp }) => {
      assert.equal(readAffected({ number: 7, base, head, root }), SYMLINK_REASON, name);
      assert.ok(!existsSync(ran), `${name}: select-cases never ran`);
      assert.ok(!existsSync(join(tmp, "planted-ran")), `${name}: no planted script ran`);
    });
  }
  const { writes, lines } = await splitMain({ affected: SYMLINK_REASON });
  assert.deepEqual(writes, []);
  assert.ok(lines.includes(`release-eval-hold: #7 kept: ${SYMLINK_REASON}`));
});

test("readAffected runs select-cases with --no-compare-refusals over a head with no symlink", () => {
  withSplitRepo(editSkill, ({ base, head, root, ran }) => {
    assert.deepEqual(readAffected({ number: 7, base, head, root }), {});
    const [args] = readFileSync(ran, "utf8").trim().split("\n").map((line) => JSON.parse(line));
    assert.equal(args[0], base);
    assert.ok(args.includes("--no-compare-refusals"), "the flag that keeps select-cases from running the head's select-plugins.mjs");
  });
});

const TREE_STUB = () =>
  `import json, os, sys\nskill = os.path.join(sys.argv[sys.argv.index("--repo") + 1], "plugins/alpha/skills/x/SKILL.md")\nprint(json.dumps({"plugins/alpha": {"cases": [open(skill).read().strip()]}} if os.path.isfile(skill) else {}))\n`;

test("readAffected hands select-cases a checkout whose plugins/ holds the head's files", () => {
  withSplitRepo(editSkill, ({ base, head, root }) => {
    assert.deepEqual(readAffected({ number: 7, base, head, root }), { "plugins/alpha": { cases: ["after"] } });
  }, TREE_STUB);
});

test("readAffected reads a head whose plugins/ listing passes execFileSync's 1 MiB default maxBuffer", () => {
  const bulk = (origin) => {
    editSkill(origin);
    mkdirSync(join(origin, "plugins/alpha/bulk"));
    for (let i = 0; i < 5000; i += 1) writeFileSync(join(origin, `plugins/alpha/bulk/${String(i).padStart(5, "0")}${"n".repeat(180)}.md`), "");
  };
  withSplitRepo(bulk, ({ base, head, root }) => {
    const listing = execFileSync("git", ["-C", root, "ls-tree", "-r", "-z", head, "--", "plugins"], { maxBuffer: 1 << 30 });
    assert.ok(listing.length > 1024 * 1024, `the default-format listing is ${listing.length} bytes`);
    assert.deepEqual(readAffected({ number: 7, base, head, root }), {});
  });
});

test("readAffected checks the head out with no global or system git config, so a head cannot name an ambient filter driver", () => {
  withSplitRepo(
    (origin) => {
      editSkill(origin);
      writeFileSync(join(origin, ".gitattributes"), "* filter=mark\n");
    },
    ({ base, head, root, ran, tmp }) => {
      const marker = join(tmp, "filter-ran");
      writeFileSync(join(tmp, ".gitconfig"), `[filter "mark"]\n\tsmudge = touch ${marker}; cat\n`);
      const home = process.env.HOME;
      process.env.HOME = tmp;
      try {
        assert.deepEqual(readAffected({ number: 7, base, head, root }), {});
      } finally {
        process.env.HOME = home;
      }
      assert.ok(existsSync(ran), "select-cases ran");
      assert.ok(!existsSync(marker), "the filter driver in $HOME/.gitconfig never ran");
    },
  );
});

test("a select-cases failure logs its step and exit, never the child's output", async () => {
  const secret = `ghs_${"x".repeat(36)}`;
  const failing = () => `import sys\nprint(${JSON.stringify(`stdout ${secret}`)})\nsys.stderr.write(${JSON.stringify(`GH_TOKEN=${secret}\n`)})\nsys.exit(3)\n`;
  const { code: affected, lines } = await quiet(() => withSplitRepo(editSkill, ({ base, head, root }) => readAffected({ number: 7, base, head, root }), failing));
  assert.equal(affected, null);
  assert.ok(lines.includes("release-eval-hold: #7 select-cases did not read: step=select-cases exit=3 signal=none"), lines.join("\n"));
  assert.ok(lines.every((line) => !String(line).includes(secret)), "no line carries the child's output");
});

test("a missing name without the case-name shape is counted, not logged", async () => {
  const { writes, lines } = await splitMain({ affected: { "plugins/alpha": { cases: ["a", "b", "c", "d", "Bad Name;GH_TOKEN"] } } });
  assert.deepEqual(writes, []);
  assert.ok(lines.includes("release-eval-hold: #7 kept: split-coverage-missing (alpha/d +1 unnamed)"), lines.join("\n"));
  assert.ok(lines.every((line) => !String(line).includes("Bad Name")));
});
