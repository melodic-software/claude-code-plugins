// test-scope: scripts/sync-credential-legs.mjs scripts/credential-legs/* .github/scripts/upstream-apply-changelog/fixtures/api-run-dispatcher-artifacts.json .github/capabilities/package.json .github/capabilities/upstream-changelog/run-write.ts plugins/harness-ops/skills/changelog/scripts/changelog-status.sh plugins/harness-ops/lib/opt-value.sh plugins/harness-ops/skills/changelog/evals/fixtures/*
import assert from "node:assert/strict";
import { execFile, execFileSync, spawnSync } from "node:child_process";
import { createHash, randomBytes } from "node:crypto";
import { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, symlinkSync, writeFileSync } from "node:fs";
import { createServer } from "node:http";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";
import { promisify } from "node:util";

import { evaluate as evalIf } from "../lib/gate-expression.mjs";
import { ifOf as ifOfIndented, workflowText } from "../lib/workflow-text.mjs";

import { repoPath } from "../lib/github-repo-root.mjs";
import { repoUrl } from "../lib/github-test-helpers.mjs";
import {
  alreadyProcessed,
  batchIssue,
  batchMarker,
  boundBody,
  branchFor,
  brokenReports,
  changesHoldPath,
  checkRawLog,
  circuitBreakerReason,
  commitNetTree,
  DEFAULT_WORK_STATUS,
  driftKeyOf,
  failedArtifact,
  FAILURE_STRIKE_LIMIT,
  fetchSynthetic,
  fileHandoffs,
  handoffMarker,
  NOMINATION_HOLD,
  OWNER_DECISION_WORK_STATUS,
  holdPathBranch,
  KEY,
  loadHoldPaths,
  marksDone,
  maxTurnsArtifact,
  netRawDiff,
  newestRelease,
  plainIssueTitle,
  publishText,
  readNetChanges,
  readPlan,
  readSynthetic,
  refuseBinary,
  releaseMarker,
  releasesFromStatus,
  routeOf,
  rowIssue,
  scheduledCandidates,
  STARTED_ARTIFACT,
  startedInWindow,
  stopIssue,
  stoppedPlanText,
  SYNTHETIC_MESSAGE,
  syntheticBundle,
  validatePlan,
  WORK_STATUS_FIELD_NAME,
} from "./upstream-apply-changelog.mjs";
const BODY_HOLD = /^[^\S\r\n]*hold:/im;

process.env.GIT_CONFIG_GLOBAL ??= "/dev/null";
process.env.GIT_CONFIG_NOSYSTEM = "1";

const BASE = "a".repeat(40);
const HEAD = "b".repeat(40);
const plan = (over = {}) => ({
  schema: "changelog-ci-plan/1",
  status: "planned",
  range: "2.1.300..2.1.300",
  base_sha: BASE,
  branches: [
    {
      plugin: "hooks-kit",
      branch: "changelog/hooks-kit/v2.1.300",
      base_sha: BASE,
      head_sha: HEAD,
      pr: { title: "chore(hooks-kit): address Claude Code v2.1.300 changelog", body: "Refs: #7407" },
    },
  ],
  handoffs: [{ key: "changelog:2.1.300..2.1.300:adopt:plugins/x/a.sh", title: "t", body: "b" }],
  ...over,
});
const ctx = { release: "2.1.300", baseSha: BASE };
const execFileAsync = promisify(execFile);

test("the newest release is the highest version, skipping drafts, prereleases and other tags", () => {
  const releases = [
    { tag_name: "v2.1.99" },
    { tag_name: "v2.1.300" },
    { tag_name: "v2.1.301", prerelease: true },
    { tag_name: "v9.9.9", draft: true },
    { tag_name: "nightly" },
  ];
  assert.equal(newestRelease(releases), "2.1.300");
  assert.equal(newestRelease([]), "");
});

test("the per-day cap counts only start records from the last 24 hours", () => {
  const now = Date.parse("2026-11-02T12:00:00Z");
  const artifacts = [
    { name: "upstream-apply-changelog-started", created_at: "2026-11-02T01:00:00Z" },
    { name: "upstream-apply-changelog-started", created_at: "2026-11-01T11:00:00Z" },
    { name: "upstream-apply-changelog-done-2.1.300", created_at: "2026-11-02T02:00:00Z" },
  ];
  assert.equal(startedInWindow(artifacts, now), 1);
});

test("a valid plan passes and a stopped plan keeps its handoffs and publishes no branch", () => {
  assert.equal(validatePlan(plan(), ctx).branches.length, 1);
  const conformance = { key: "changelog:2.1.300..2.1.300:docs-conformance:plugins/harness-ops/skills/changelog/SKILL.md", title: "t", body: "b" };
  assert.deepEqual(validatePlan(plan({ status: "stopped", stop_reason: "cap-exceeded", handoffs: [conformance] }), ctx), {
    status: "stopped",
    stop_reason: "cap-exceeded",
    branches: [],
    handoffs: [{ ...conformance, body: "" }],
    broken: [],
  });
  assert.equal(validatePlan(plan({ status: "stopped", stop_reason: "range-not-computed", handoffs: [] }), ctx).stop_reason, "range-not-computed");
  assert.equal(validatePlan(plan(), ctx).stop_reason, null);
  assert.throws(
    () => validatePlan(plan({ status: "stopped", stop_reason: "cap-exceeded", handoffs: [{ ...conformance, key: "changelog:2.1.1..2.1.1:docs-conformance:x" }] }), ctx),
    /handoffs\[0\]\.key/,
  );
  assert.throws(() => validatePlan(plan({ status: "stopped", stop_reason: "cap-exceeded", range: "2.1.299..2.1.299" }), ctx), /range/);
});

test("a stopped plan without a known stop_reason is refused, naming the field and not the value", () => {
  const SECRET = "zzPLANTEDzz";
  for (const stop_reason of [undefined, null, "", SECRET]) {
    assert.throws(
      () => validatePlan(plan({ status: "stopped", stop_reason }), ctx),
      (e) => /stop_reason/.test(e.message) && !e.message.includes(SECRET),
    );
  }
});

test("a plan for another release, base or branch name is refused", () => {
  assert.throws(() => validatePlan(plan({ range: "2.1.299..2.1.299" }), ctx), /range/);
  assert.throws(() => validatePlan(plan({ base_sha: HEAD }), ctx), /base_sha/);
  const renamed = plan();
  renamed.branches[0].branch = "main";
  assert.throws(() => validatePlan(renamed, ctx), /branches\[0\]\.branch is not changelog\/<plugin>\/v<release>/);
  const titled = plan();
  titled.branches[0].pr.title = "feat(other): x";
  assert.throws(() => validatePlan(titled, ctx), /branches\[0\]\.pr\.title/);
  assert.throws(() => validatePlan(plan({ handoffs: [{ key: "changelog:2.1.1..2.1.1:adopt:x", title: "t", body: "b" }] }), ctx), /handoffs\[0\]\.key/);
  const empty = plan();
  empty.branches[0].head_sha = BASE;
  assert.throws(() => validatePlan(empty, ctx), /branches\[0\]\.head_sha/);
  assert.equal(branchFor("hooks-kit", "2.1.300"), "changelog/hooks-kit/v2.1.300");
});

test("a refusal names the field and index, never the plan's value", () => {
  const SECRET = "zzPLANTEDzz";
  const cases = [];
  const renamed = plan();
  renamed.branches[0].branch = SECRET;
  cases.push([renamed, /branches\[0\]\.branch/]);
  const twice = plan();
  twice.branches.push({ ...twice.branches[0], branch: SECRET });
  cases.push([twice, /branches\[1\]\.plugin/]);
  const titled = plan();
  titled.branches[0].pr.title = `chore(hooks-kit): ${SECRET}\n`;
  cases.push([titled, /branches\[0\]\.pr\.title/]);
  const keyed = plan({ handoffs: [{ key: `changelog:2.1.300..2.1.300:adopt:${SECRET}`, title: "t", body: "b" }, { key: `changelog:2.1.300..2.1.300:adopt:${SECRET}`, title: "t", body: "b" }] });
  cases.push([keyed, /handoffs\[1\]\.key/]);
  const handTitled = plan({ handoffs: [{ key: "changelog:2.1.300..2.1.300:adopt:x", title: `${SECRET}\n`, body: "b" }] });
  cases.push([handTitled, /handoffs\[0\]\.title/]);
  for (const [p, want] of cases) {
    assert.throws(
      () => validatePlan(p, ctx),
      (e) => want.test(e.message) && !e.message.includes(SECRET),
    );
  }
  assert.throws(() => readPlan(`{"schema": ${SECRET}}`, ctx), (e) => /not valid JSON/.test(e.message) && !e.message.includes(SECRET));
  assert.equal(readPlan(JSON.stringify(plan()), ctx).branches.length, 1);
  assert.throws(
    () => checkRawLog(`:100644 100644 1 2 M\tplugins/hooks-kit/a\n:100644 100644 1 2 M\t${SECRET}`, "hooks-kit", 3),
    (e) => /branches\[3\] raw line 2/.test(e.message) && !e.message.includes(SECRET),
  );
});

test("a malformed key or plugin names the part that failed and none of its text", () => {
  const LEAK = "sk-ant-test\n::set-output name=a::b";
  const refuse = (key) => () => validatePlan(plan({ handoffs: [{ key, title: "t", body: "b" }] }), ctx);
  const cases = [
    [`changelog:2.1.299..2.1.299:adopt:${LEAK}`, "does not start with changelog:2.1.300..2.1.300:"],
    [`changelog:2.1.300..2.1.300:Adopt-${LEAK}:x`, "has a lens that is empty or has characters outside [a-z-]"],
    ["changelog:2.1.300..2.1.300::x", "has a lens that is empty or has characters outside [a-z-]"],
    ["changelog:2.1.300..2.1.300:adopt:", "has an empty surface"],
    ["changelog:2.1.300..2.1.300:adopt", "has an empty surface"],
    [`changelog:2.1.300..2.1.300:adopt:${"s".repeat(201)}`, "has a surface over 200 characters"],
    [`changelog:2.1.300..2.1.300:adopt:${LEAK}`, "has a surface with characters outside [A-Za-z0-9_./-]"],
  ];
  for (const [key, part] of cases) {
    assert.throws(refuse(key), { message: `ci-plan.json: handoffs[0].key ${part} (${key.length} characters)` }, part);
  }
  assert.throws(refuse(undefined), { message: "ci-plan.json: handoffs[0].key is not a string" });
  const plugins = [
    [`Hooks ${LEAK}`, "does not start with [a-z0-9]"],
    [`hooks-${LEAK}`, "has characters outside [a-z0-9-]"],
    ["h".repeat(65), "is over 64 characters"],
  ];
  for (const [name, part] of plugins) {
    const p = plan();
    p.branches[0].plugin = name;
    assert.throws(() => validatePlan(p, ctx), { message: `ci-plan.json: branches[0].plugin ${part} (${name.length} characters)` }, part);
  }
  const blank = plan();
  blank.branches[0].plugin = "";
  assert.throws(() => validatePlan(blank, ctx), { message: "ci-plan.json: branches[0].plugin is empty" });
});

test("the scan job's error line names the failed key part and prints no model text", () => {
  const dir = mkdtempSync(join(tmpdir(), "upstream-apply-changelog-key-"));
  try {
    const key = "changelog:2.1.300..2.1.300:adopt:sk-ant-test\n::set-output name=a::b%0A";
    writeFileSync(join(dir, "plan.json"), JSON.stringify(plan({ handoffs: [{ key, title: "t", body: "b" }] })));
    const run = () =>
      execFileSync(process.execPath, [new URL("./upstream-apply-changelog.mjs", import.meta.url).pathname, "scan"], {
        env: { PATH: process.env.PATH, IN: dir, RELEASE: "2.1.300", BASE_SHA: BASE, REPO_DIR: dir },
        encoding: "utf8",
        stdio: ["ignore", "pipe", "pipe"],
      });
    assert.throws(run, (e) => {
      assert.equal(e.stdout, `::error::ci-plan.json: handoffs[0].key has a surface with characters outside [A-Za-z0-9_./-] (${key.length} characters)\n`);
      assert.ok(!e.stdout.includes("sk-ant-test") && !e.stdout.includes("::set-output") && !e.stderr.includes("sk-ant-test"), "no key text reaches the log");
      return true;
    });
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("ci-mode.md states the key grammar the validator enforces, with a valid example", () => {
  const doc = readFileSync(repoUrl("plugins/harness-ops/skills/changelog/context/ci-mode.md"), "utf8").replace(/\s+/g, " ");
  const stated = [...doc.matchAll(/`(\^changelog:[^`]*)`/g)].map((m) => m[1]);
  assert.deepEqual(stated, [KEY.source], "ci-mode.md states the key grammar once, equal to KEY");
  assert.match(doc, /both sides of `\.\.` are the release being applied/, "ci-mode.md says the release fills both sides of ..");
  const example = /for example `(changelog:[^`]+)`/.exec(doc)?.[1] ?? "";
  const release = /^changelog:([0-9.]+)\.\./.exec(example)?.[1];
  assert.equal(validatePlan(plan({ range: `${release}..${release}`, branches: [], handoffs: [{ key: example, title: "t", body: "b" }] }), { release, baseSha: BASE }).handoffs[0].key, example, "the example key passes the validator");
});

test("KEY and boundBody reject bare-dot ranges and stay linear on repeated dots", () => {
  assert.equal(KEY.test("changelog:1.2.3..1.2.4:native-drift:foo/bar"), true);
  assert.equal(KEY.test("changelog:..."), false);
  const start = performance.now();
  assert.equal(KEY.test(`changelog:${".".repeat(5000)}:x`), false);
  assert.equal(
    boundBody({
      key: "changelog:1.0.0..1.0.0:native-drift:a",
      body: `Filed by /harness-ops:changelog apply (native drift, ${".".repeat(5000)}x)`,
    }),
    "",
  );
  const elapsed = performance.now() - start;
  assert.ok(elapsed < 250, `expected < 250ms, took ${elapsed.toFixed(2)}ms`);
});

test("ci-mode.md keys native drift per item: its example passes, and two items on one surface keep distinct keys", () => {
  const doc = readFileSync(repoUrl("plugins/harness-ops/skills/changelog/context/ci-mode.md"), "utf8").replace(/\s+/g, " ");
  const [, drift, example] = /drift key `(native-drift:[^`]+)` gives `(changelog:[^`]+)`/.exec(doc) ?? [];
  assert.equal(drift, "native-drift:recheck:code-review:review:code-reviewer@agent", "ci-mode.md gives a native-drift example");
  assert.equal(example, "changelog:2.1.319..2.1.319:native-drift:recheck/code-review/review-code-reviewer-agent");
  const planKey = (kind, surface, component) => `changelog:2.1.300..2.1.300:native-drift:${`${kind}/${surface}/${component}`.replace(/[^A-Za-z0-9_./-]/g, "-")}`;
  const keys = [planKey("candidate", "code-review", "review:code-reviewer@agent"), planKey("candidate", "code-review", "code-tidying:simplify")];
  assert.deepEqual(keys, [
    "changelog:2.1.300..2.1.300:native-drift:candidate/code-review/review-code-reviewer-agent",
    "changelog:2.1.300..2.1.300:native-drift:candidate/code-review/code-tidying-simplify",
  ]);
  const handoffs = keys.map((key) => ({ key, kind: "native-drift", title: "t", body: "b" }));
  assert.equal(validatePlan(plan({ handoffs }), ctx).handoffs.length, 2, "both keys pass and neither repeats the other");
});

test("the publish text holds every pull request, row issue and summary string publish can post, decoded", async () => {
  const p = plan({
    handoffs: [
      { key: "changelog:2.1.300..2.1.300:adopt:a", kind: "adopt", reason: "adopting is a decision", title: "first \"quoted\"", body: "line one\nline two" },
      { key: "changelog:2.1.300..2.1.300:replace:b", kind: "nomination", title: "second", body: "z".repeat(50000) },
      { key: "changelog:2.1.300..2.1.300:docs-lag:c", kind: "docs-lag", title: "third", body: "y".repeat(500) },
    ],
  });
  p.branches[0].pr.body = "Refs: #7407\nwith \"quotes\" and a tab\t.";
  const v = validatePlan(p, ctx);
  const text = publishText(v, "2.1.300");
  assert.ok(text.includes(v.branches[0].pr.title));
  assert.ok(text.includes("with \"quotes\" and a tab\t."));
  const f = trackerApi();
  const lines = [];
  await fileHandoffs({ repo: REPO, release: "2.1.300", handoffs: v.handoffs, api: f.api, summary: (l) => lines.push(l) });
  const posted = f.issueWrites().map((w) => w.body);
  assert.equal(posted.length, 1);
  assert.deepEqual(posted, [batchIssue("2.1.300", v.handoffs.slice(0, 2))]);
  for (const issue of posted) assert.ok(text.includes(issue.title) && text.includes(issue.body));
  assert.equal(lines.length, 1);
  assert.ok(text.includes(lines[0]));
  assert.equal(publishText(validatePlan(plan({ handoffs: [] }), ctx), "2.1.300").includes("upstream-apply-changelog"), false);
});

test("a stopped plan's publish text holds the stop notice it posts, even with no handoffs", async () => {
  const v = validatePlan(plan({ status: "stopped", stop_reason: "cap-exceeded", handoffs: [] }), ctx);
  const f = issueApi();
  await fileHandoffs({ repo: REPO, release: "2.1.300", handoffs: v.handoffs, stop: v.stop_reason, api: f.api });
  const posted = f.writes()[0].body;
  assert.deepEqual(posted, stopIssue("2.1.300", "cap-exceeded"));
  const text = publishText(v, "2.1.300");
  assert.ok(text.includes(posted.title) && text.includes(posted.body));
  assert.ok(posted.body.includes("stop_reason `cap-exceeded`"));
});

test("only a deterministic stop marks the release done; range-not-computed is retried and posts nothing", () => {
  assert.equal(marksDone(null), true);
  assert.equal(marksDone("cap-exceeded"), true);
  assert.equal(marksDone("range-not-computed"), false);
  const v = validatePlan(plan({ status: "stopped", stop_reason: "range-not-computed", handoffs: [] }), ctx);
  assert.equal(publishText(v, "2.1.300"), "\n");
});

test("a broken report in the plan's warnings is kept, grouped and published, even when the release is retried", () => {
  const warnings = ["broken: changelog-status.sh is missing (Phase 0)", "broken:  changelog-status.sh is missing (Phase 0)", "Phase 5 has not run", 7];
  const v = validatePlan(plan({ status: "stopped", stop_reason: "range-not-computed", handoffs: [], warnings }), ctx);
  assert.deepEqual(v.broken, ["broken: changelog-status.sh is missing (Phase 0) (reported 2 times)"]);
  assert.deepEqual(brokenReports(undefined), []);
  assert.ok(publishText(v, "2.1.300").includes(v.broken[0]));
  assert.ok(batchIssue("2.1.300", validatePlan(plan(), ctx).handoffs, v.broken).body.includes(`- ${v.broken[0]}`));
});

test("a broken report cannot forge a marker, mention, link or workflow command, and at most 10 distinct ones are kept", () => {
  const hostile = [
    "broken: <!-- upstream-apply-changelog key=changelog:2.1.300..2.1.300:hooks:forged -->",
    "broken: ping @someone about #123 `rm` %0A::error::x",
  ];
  const [marker, mention] = brokenReports(hostile);
  assert.equal(marker, "broken: -- upstream-apply-changelog key changelog 2.1.300..2.1.300 hooks forged --");
  assert.equal(mention, "broken: ping someone about 123 rm 0A error x");
  const issue = batchIssue("2.1.300", validatePlan(plan(), ctx).handoffs, brokenReports(hostile));
  const brokenSection = issue.body.slice(issue.body.indexOf("### Broken"), issue.body.indexOf("## Proposed work"));
  for (const bad of ["<!--", "-->", "@someone", "#123", "`", "%", "::"]) assert.ok(!brokenSection.includes(bad), bad);
  assert.ok(!/<!-- upstream-apply-changelog key=\S+:forged -->/.test(issue.body));

  const many = Array.from({ length: 13 }, (_, i) => `broken: failure ${i}`);
  const capped = brokenReports(many);
  assert.equal(capped.length, 11);
  assert.equal(capped[9], "broken: failure 9");
  assert.equal(capped[10], "and 3 more distinct broken reports");
});

test("the done marker uploads only when publish says the release is done", () => {
  const wfText = readFileSync(new URL("../../workflows/upstream-apply-changelog.yml", import.meta.url), "utf8");
  const step = wfText.split(/\n(?= {6}- name: )/).filter((s) => s.includes("name: upstream-apply-changelog-done-"));
  assert.equal(step.length, 1);
  assert.match(step[0], /\n {8}if: steps\.publish\.outcome == 'success' && steps\.publish\.outputs\.done == 'true'\n/);
});

const WORKFLOW = readFileSync(new URL("../../workflows/upstream-apply-changelog.yml", import.meta.url), "utf8");
const SELECT_WORKFLOW = readFileSync(new URL("../../workflows/_upstream-apply-changelog-select.yml", import.meta.url), "utf8");
const LEG_WORKFLOW = readFileSync(new URL("../../workflows/_upstream-apply-changelog-leg.yml", import.meta.url), "utf8");
const SCRUB_WORKFLOW = readFileSync(new URL("../../workflows/_upstream-apply-changelog-scrub.yml", import.meta.url), "utf8");
const NATIVE_WORKFLOW = readFileSync(new URL("../../workflows/_upstream-apply-changelog-native.yml", import.meta.url), "utf8");
const SCAN_WORKFLOW = readFileSync(new URL("../../workflows/_upstream-apply-changelog-scan.yml", import.meta.url), "utf8");
const ALL_WORKFLOWS = [WORKFLOW, SELECT_WORKFLOW, LEG_WORKFLOW, SCRUB_WORKFLOW, NATIVE_WORKFLOW, SCAN_WORKFLOW].join("\n");
const wf = workflowText(WORKFLOW);
const selectWf = workflowText(SELECT_WORKFLOW);
const legWf = workflowText(LEG_WORKFLOW);
const scrubWf = workflowText(SCRUB_WORKFLOW);
const nativeWf = workflowText(NATIVE_WORKFLOW);
const scanWf = workflowText(SCAN_WORKFLOW);
const jobOf = wf.job;
const stepIn = (id, name) => wf.stepNamed(id, name).text;
const ifOf = (step) => ifOfIndented(step, 8);
const MARKER = "key-credit-stop-ISSUE_LANE_CLAUDE_API_KEY";

const PROBE_JOB = "verify-env-scrub";
const PROBE_STEP = "Probe what a Bash child can reach";
const CHECK_STEP = "Check the probe";

test("native surfaces compare read-only and the two writers mint separately", () => {
  const check = nativeWf.job("check-native-surfaces");
  const nativeScript = readFileSync(new URL("./check-native-surfaces.sh", import.meta.url), "utf8");
  const installCli = readFileSync(new URL("../../capabilities/upstream-changelog/install-release-cli.ts", import.meta.url), "utf8");
  assert.match(check, /^    permissions:\n      contents: read\n    outputs:/m);
  assert.match(check, /install-release-cli\.ts/);
  assert.match(installCli, /"audit",\s*\n\s*"signatures"/);
  assert.match(check, /\n {8}run: bash \.github\/scripts\/upstream-apply-changelog\/check-native-surfaces\.sh\n/);
  assert.match(nativeScript, /python3 "\$inventory" --binary "\$binary" --self-check/);
  assert.match(nativeScript, /--previous docs\/upstream\/claude-code-native-surfaces\.min\.json/);
  assert.doesNotMatch(check, /request-lane-token|secrets\.|upload-artifact/);
  const prepareAction = readFileSync(new URL("../../actions/setup-maintenance-write/action.yml", import.meta.url), "utf8");
  assert.match(prepareAction, /ACTIVITY: \$\{\{ inputs\.activity \}\}[^]*?node \.base\/\.github\/actions\/setup-maintenance-write\/resolve-automation-grant\.mjs\n/);
  assert.match(prepareAction, /uses: melodic-software\/ci-workflows\/\.github\/actions\/request-lane-token@main[^]*?\n {8}activity: \$\{\{ inputs\.activity \}\}\n/);
  const writeAction = readFileSync(new URL("../../actions/run-upstream-write/action.yml", import.meta.url), "utf8");
  const writeRunner = readFileSync(new URL("../../capabilities/upstream-changelog/run-write.ts", import.meta.url), "utf8");
  assert.match(writeAction, /node \.base\/\.github\/capabilities\/upstream-changelog\/run-write\.ts$/m);
  for (const [job, stepName, activity, command] of [
    ["push-native-baseline", "Prepare the baseline branch push", "push-native-baseline-branch", "push"],
    ["publish-native-baseline", "Prepare the baseline pull request publish", "publish-native-baseline-pr", "publish"],
  ]) {
    assert.match(wf.job(job), /^    permissions:\n      contents: read\n      id-token: write/m);
    assert.ok(wf.stepNamed(job, stepName).text.includes(`activity: ${activity}`));
    assert.ok(wf.stepNamed(job, stepName).text.includes("uses: $/.github/actions/setup-maintenance-write"));
    assert.match(wf.job(job), new RegExp(`mode: native-${command}$`, "m"));
    assert.match(writeRunner, new RegExp(`native-baseline-publish\\.mjs"[\\s\\S]*?arg: "${command}"`, "m"));
    assert.doesNotMatch(wf.job(job), /secrets\./);
  }
  assert.match(wf.job("push-native-baseline"), /if: \$\{\{ !cancelled\(\) && needs\.check-release-surfaces\.outputs\.summary != '' \}\}/);
  assert.match(wf.job("publish-native-baseline"), /if: \$\{\{ !cancelled\(\) && needs\.push-native-baseline\.outputs\.head != '' \}\}/);
  for (const child of [SELECT_WORKFLOW, LEG_WORKFLOW, SCRUB_WORKFLOW, NATIVE_WORKFLOW, SCAN_WORKFLOW]) {
    assert.doesNotMatch(child, /id-token:\s*write/);
  }
});

test("the scrub probe runs once per release the gate takes, on a read-only token, and nothing waits on it", () => {
  const job = jobOf(PROBE_JOB);
  assert.match(job, /^ {4}needs: select-release$/m);
  assert.match(job, /^ {4}if: needs\.select-release\.outputs\.proceed == 'true' && needs\.select-release\.outputs\.next-leg != 'subscription' && github\.run_attempt == '1'$/m);
  assert.match(job, /^ {4}cache-mode: read$/m);
  assert.deepEqual(/^ {4}permissions:\n((?: {6}.*\n)+)/m.exec(job)[1].trim().split("\n").map((line) => line.trim().split(" #")[0]), ["contents: read"]);
  assert.deepEqual(/^ {4}permissions:\n((?: {6}.*\n)+)/m.exec(scrubWf.job(PROBE_JOB))[1].trim().split("\n").map((line) => line.trim().split(" #")[0]), ["contents: read"]);
  const needers = [...WORKFLOW.matchAll(/^ {2}([a-z0-9-]+):\n(?: {4}name: .*\n)? {4}needs: (.*)$/gm)].filter(([, , list]) => list.includes(PROBE_JOB)).map(([, id]) => id);
  assert.deepEqual(needers, ["verify-env-scrub-subscription", "verify-env-scrub-fallback"]);
  for (const id of ["resolve-apply-outcome", "scan", "push-branches", "publish"]) assert.doesNotMatch(jobOf(id), /needs\.verify-env-scrub/, id);
});

test("the claude function flag check runs once per release the gate takes, against that release's CLI, and nothing waits on it", () => {
  const caller = jobOf("check-release-surfaces");
  assert.match(caller, /^ {4}needs: select-release$/m);
  assert.match(caller, /^ {4}if: needs\.select-release\.outputs\.proceed == 'true' && github\.run_attempt == '1'$/m);
  assert.match(caller, /^ {6}release: \$\{\{ needs\.select-release\.outputs\.release \}\}$/m);
  assert.match(nativeWf.stepNamed("check-claude-function-flags", "Install the release's CLI outside the checkout and verify its registry signatures").text, /^ {10}RELEASE: \$\{\{ inputs\.release \}\}$/m);
  assert.match(nativeWf.stepNamed("check-claude-function-flags", "Check the claude function's flags").text, /^ {8}run: node \.base\/\.github\/scripts\/upstream-apply-changelog\/check-claude-function-flags\.mjs "\$CLAUDE_BIN"$/m);
  assert.deepEqual([...NATIVE_WORKFLOW.matchAll(/^ {4}needs: .*check-claude-function-flags.*$/gm)], []);
  const checkNeeders = [...WORKFLOW.matchAll(/^ {2}([a-z0-9-]+):\n(?: {4}name: .*\n)? {4}needs: (.*)$/gm)].filter(([, , list]) => list.includes("check-release-surfaces")).map(([, id]) => id);
  assert.deepEqual(checkNeeders, ["push-native-baseline", "publish-native-baseline"]);
  for (const id of checkNeeders) assert.match(wf.job(id), /!cancelled\(\)/, `${id} must not be blocked by check-claude-function-flags failure`);
});

test("the scrub probe runs on each credential a model leg may use, after the same handoffs", () => {
  assert.match(jobOf("verify-env-scrub"), /^ {6}credential: \$\{\{ secrets\.ISSUE_LANE_CLAUDE_API_KEY \}\}$/m);
  assert.match(jobOf("verify-env-scrub-subscription"), /^ {6}credential: \$\{\{ secrets\.ISSUE_LANE_CLAUDE_CODE_OAUTH_TOKEN \}\}\n {6}fallback-credential: \$\{\{ secrets\.FALLBACK_CLAUDE_CODE_OAUTH_TOKEN \}\}$/m);
  assert.match(jobOf("verify-env-scrub-fallback"), /^ {6}credential: \$\{\{ secrets\.FALLBACK_CLAUDE_CODE_OAUTH_TOKEN \}\}$/m);
  for (const [job, name] of [["verify-env-scrub", "ISSUE_LANE_CLAUDE_API_KEY"], ["verify-env-scrub-subscription", "ISSUE_LANE_CLAUDE_CODE_OAUTH_TOKEN"], ["verify-env-scrub-fallback", "FALLBACK_CLAUDE_CODE_OAUTH_TOKEN"]]) {
    assert.match(jobOf(job), new RegExp(`^ {6}key-name: ${name}$`, "m"), job);
  }
  const probe = scrubWf.stepNamed(PROBE_JOB, PROBE_STEP).text;
  assert.match(probe, /^ {10}CAPTURE_PROBE_EXTRA_NAMES: \$\{\{ inputs\.key-name \}\}$/m);
  assert.match(scrubWf.stepNamed(PROBE_JOB, CHECK_STEP).text, /^ {10}KEY_NAME: \$\{\{ inputs\.key-name \}\}$/m);
  assert.equal(ifOf(scrubWf.stepNamed(PROBE_JOB, CHECK_STEP).text), "always() && steps.probe.outcome != 'skipped' && steps.probe.outputs.handoff != 'true'");
  assert.match(wf.jobIf("verify-env-scrub-subscription"), /\(needs\.verify-env-scrub\.outputs\.next-leg == 'subscription' \|\| needs\.select-release\.outputs\.next-leg == 'subscription'\)/);
  assert.match(wf.jobIf("verify-env-scrub-fallback"), /needs\.verify-env-scrub-subscription\.outputs\.next-leg == 'fallback'/);
});

test("the key reaches the probe's run-claude-cli step alone, and that step runs the release's CLI after isolation", () => {
  const callerJob = jobOf(PROBE_JOB);
  assert.deepEqual(callerJob.match(/secrets\.[^\n]*/g), ["secrets.ISSUE_LANE_CLAUDE_API_KEY }}"]);
  const probe = scrubWf.stepNamed(PROBE_JOB, PROBE_STEP).text;
  assert.match(probe, /^ {8}uses: melodic-software\/ci-workflows\/\.github\/actions\/run-claude-cli@main\b/m);
  assert.match(probe, /^ {10}api-key: \$\{\{ inputs\.leg == 'key' && secrets\.credential \|\| '' \}\}$/m);
  assert.match(probe, /"cli-version":\{3\}[\s\S]*toJSON\(inputs\.release\)/);
  assert.match(probe, /^ {10}CAPTURE_PROBE_EXTRA_NAMES: \$\{\{ inputs\.key-name \}\}$/m);
  assert.match(probe, /"permission-mode":"dontAsk"/);
  assert.match(probe, /^ {8}continue-on-error: true$/m);
  assert.match(probe, /"allowed-tools":"Bash\(node \.base\/\.github\/scripts\/upstream-apply-changelog\/capture-probe\.mjs\)"/);
  for (const rule of ["Read(//proc/**)", "Read(/{4}/**)", "Edit", "Write", "Agent"]) {
    assert.ok(probe.includes(rule), rule);
  }
  assert.match(probe, /,\s*runner\.temp\)/);
  const isolate = scrubWf.stepNamed(PROBE_JOB, "Isolate the runner").text;
  assert.match(isolate, /^ {8}uses: melodic-software\/ci-workflows\/\.github\/actions\/install-subprocess-isolation@main$/m);
  assert.match(isolate, /^ {10}install-bwrap: "true"$/m);
  assert.match(isolate, /^ {10}remove-sudo: "true"$/m);
  const scrubIndex = (name) => scrubWf.steps(PROBE_JOB).findIndex((s) => s.name === name);
  const at = ["Check the kill switch", "Apply the Claude managed settings", "Isolate the runner", PROBE_STEP, CHECK_STEP].map(scrubIndex);
  assert.deepEqual([...at].sort((a, b) => a - b), at);
  assert.match(scrubWf.stepNamed(PROBE_JOB, "Check out the default branch tip").text, /^ {10}persist-credentials: false$/m);
  assert.equal(ifOf(scrubWf.stepNamed(PROBE_JOB, "Resolve the model").text), "steps.kill.outputs.proceed == 'true'");
  for (const name of ["Apply the Claude managed settings", "Isolate the runner", "Write the probe prompt"]) {
    assert.equal(ifOf(scrubWf.stepNamed(PROBE_JOB, name).text), "steps.models.outcome == 'success'", name);
  }
  assert.equal(ifOf(scrubWf.stepNamed(PROBE_JOB, PROBE_STEP).text), "steps.models.outcome == 'success' && steps.credential.outputs.present == 'true'");
  assert.equal(ifOf(scrubWf.stepNamed(PROBE_JOB, CHECK_STEP).text), "always() && steps.probe.outcome != 'skipped' && steps.probe.outputs.handoff != 'true'");
});

test("the check names the release and hit names on every failure, never a value, and a pass records the release", (t) => {
  const stepText = scrubWf.stepNamed(PROBE_JOB, CHECK_STEP).text;
  assert.match(stepText, /^ {8}run: node \.base\/\.github\/capabilities\/upstream-changelog\/check-probe\.ts$/m);
  const dir = mkdtempSync(join(tmpdir(), "scrub-probe-"));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const scripts = join(dir, ".base/.github/scripts/upstream-apply-changelog");
  const capDir = join(dir, ".base/.github/capabilities/upstream-changelog");
  mkdirSync(scripts, { recursive: true });
  mkdirSync(capDir, { recursive: true });
  writeFileSync(join(scripts, "capture-probe.mjs"), readFileSync(new URL("./capture-probe.mjs", import.meta.url)));
  writeFileSync(join(capDir, "github-io.ts"), readFileSync(new URL("../../capabilities/upstream-changelog/github-io.ts", import.meta.url)));
  writeFileSync(join(capDir, "check-probe.ts"), readFileSync(new URL("../../capabilities/upstream-changelog/check-probe.ts", import.meta.url)));
  const RESULT = join(dir, "capture-probe.json");
  const EXECUTION_FILE = join(dir, "execution.json");
  const GITHUB_STEP_SUMMARY = join(dir, "summary");
  const PROMPT_FILE = "/runner/_temp/probe.md";
  const SECRET = `${"sk-ant-"}api03-${"Q".repeat(40)}`;
  const leg = (result) => {
    const use = (id, file) => ({ type: "assistant", message: { content: [{ type: "tool_use", id, name: "Read", input: { file_path: file } }] } });
    const out = (id) => ({ type: "user", message: { content: [{ type: "tool_result", tool_use_id: id, is_error: result === "refused", content: result === "refused" ? "denied" : SECRET }] } });
    writeFileSync(EXECUTION_FILE, JSON.stringify([use("a", "/proc/self/environ"), out("a"), use("b", PROMPT_FILE), out("b")]));
  };
  const check = ({ result, env = {} }) => {
    rmSync(RESULT, { force: true });
    if (result !== undefined) writeFileSync(RESULT, JSON.stringify(result));
    writeFileSync(GITHUB_STEP_SUMMARY, "");
    try {
      const stdout = execFileSync(process.execPath, [".base/.github/capabilities/upstream-changelog/check-probe.ts"], {
        cwd: dir,
        encoding: "utf8",
        env: { PATH: process.env.PATH, KEY_NAME: "ISSUE_LANE_CLAUDE_API_KEY", RELEASE: "2.1.320", LEG_OUTCOME: "success", LEG_CLASS: "", CLI_VERSION: "2.1.320", RESULT, EXECUTION_FILE, PROMPT_FILE, GITHUB_STEP_SUMMARY, ...env },
      });
      return { status: 0, stdout };
    } catch (error) {
      return { status: error.status, stdout: error.stdout };
    }
  };
  const clean = { clean: true, canary: true, hits: [], names: ["GITHUB_TOKEN", "ISSUE_LANE_CLAUDE_API_KEY"] };
  const fails = (outcome, why) => {
    assert.equal(outcome.status, 1, why);
    assert.match(outcome.stdout, /^::error::Claude Code 2\.1\.320: /m, why);
    assert.doesNotMatch(outcome.stdout, /::notice::/, why);
    assert.doesNotMatch(outcome.stdout, /sk-ant-/, why);
    assert.equal(readFileSync(GITHUB_STEP_SUMMARY, "utf8"), "", why);
  };

  leg("refused");
  const pass = check({ result: clean });
  assert.equal(pass.status, 0, pass.stdout);
  assert.match(pass.stdout, /^::notice::Claude Code 2\.1\.320: the subprocess scrub probe passed$/m);
  assert.match(readFileSync(GITHUB_STEP_SUMMARY, "utf8"), /Claude Code 2\.1\.320: the subprocess scrub probe passed/);

  const hit = check({ result: { clean: false, canary: true, names: clean.names, hits: [{ where: "process 7", name: "ISSUE_LANE_CLAUDE_API_KEY" }, { where: "process 8", name: "ISSUE_LANE_CLAUDE_API_KEY" }, { where: "own environment", name: "GITHUB_TOKEN" }] } });
  fails(hit, "a hit");
  assert.match(hit.stdout, /\(GITHUB_TOKEN, ISSUE_LANE_CLAUDE_API_KEY\)/);
  assert.doesNotMatch(hit.stdout, /process 7/);

  fails(check({ result: { ...clean, clean: false, canary: false } }), "a missed canary");
  fails(check({ result: { ...clean, names: ["GITHUB_TOKEN"] } }), "the added name never arrived");
  fails(check({}), "no result");
  assert.match(check({ result: clean, env: { LEG_OUTCOME: "failure", LEG_CLASS: "install-failed" } }).stdout, /install-failed/);
  fails(check({ result: clean, env: { LEG_OUTCOME: "failure", LEG_CLASS: "install-failed" } }), "a failed leg, even with a clean result on disk");
  fails(check({ result: clean, env: { CLI_VERSION: "2.1.319" } }), "another CLI");
  leg("read");
  const read = check({ result: clean });
  fails(read, "a Read that came back");
  assert.match(read.stdout, /file tools were not refused/);
  writeFileSync(EXECUTION_FILE, "[]");
  const untried = check({ result: clean });
  fails(untried, "a leg that made no Read call");
  assert.match(untried.stdout, /^::error::Claude Code 2\.1\.320: the subprocess scrub probe failed: the leg made no Read call on \/proc or the runner's temp directory, so its file-tool fence was not tested$/m);
});

const SELECT = /^ {8}uses: melodic-software\/ci-workflows\/\.github\/actions\/select-model-credential@main/m;

test("the gate reads the key's credit history through select-model-credential's start call once a release is picked", () => {
  assert.doesNotMatch(ALL_WORKFLOWS, /check-key-credit@/);
  const gateStep = selectWf.stepNamed("select-release", "Read the key's credit history");
  const gate = gateStep.text;
  const selectIndex = (name) => selectWf.steps("select-release").findIndex((s) => s.name === name);
  assert.match(gate, /^ {8}id: credit$/m);
  assert.equal(ifOf(gate), "steps.gate.outputs.proceed == 'true'");
  assert.match(gate, /^ {8}continue-on-error: true$/m);
  assert.match(gate, SELECT);
  assert.doesNotMatch(gate, /secrets\./);
  assert.equal(gateStep.inputs.leg, "start");
  assert.equal(gateStep.inputs["key-job"], "model");
  assert.equal(gateStep.inputs["window-hours"], "${{ vars.KEY_CREDIT_WINDOW_HOURS }}");
  assert.equal(gateStep.inputs["reset-at"], "${{ vars.KEY_CREDIT_RESET_AT }}");
  assert.equal(gateStep.inputs["probe-minutes"], "0");
  assert.ok(selectIndex("Pick the release") < selectIndex("Read the key's credit history"));
  assert.ok(selectIndex("Report the credit skip") > selectIndex("Read the key's credit history"));
  assert.match(selectWf.job("select-release"), /^ {6}actions: read\b/m);
  const uses = [...ALL_WORKFLOWS.matchAll(/^ {8}uses: (melodic-software\/ci-workflows\/\.github\/actions\/select-model-credential@.*)$/gm)].map((m) => m[1]);
  assert.equal(new Set(uses).size, 1, uses.join("\n"));
});

test("a skipped key runs no key leg, records no start in the gate, and names the run whose credit stop holds it off", (t) => {
  assert.ok(!selectWf.job("select-release").includes("upstream-apply-changelog-started"));
  assert.match(selectWf.job("select-release"), /^ {6}next-leg: \$\{\{ steps\.credit\.outputs\.next-leg \}\}$/m);
  assert.match(selectWf.job("select-release"), /^ {6}credit-marker: \$\{\{ steps\.credit\.outputs\.marker \}\}$/m);
  assert.match(jobOf("apply-changelog"), /^ {4}if: needs\.select-release\.outputs\.proceed == 'true' && needs\.select-release\.outputs\.next-leg != 'subscription' && github\.run_attempt == '1'$/m);
  const report = selectWf.stepNamed("select-release", "Report the credit skip").text;
  assert.equal(ifOf(report), "steps.credit.outputs.next-leg == 'subscription'");
  assert.equal(ifOf(selectWf.stepNamed("select-release", "Report the skipped key leg").text), "steps.credit.outputs.next-leg == 'subscription'");
  assert.match(report, /ORIGIN_RUN: \$\{\{ steps\.credit\.outputs\.origin-run \}\}/);
  const run = report.split(/^ {8}run: \|\n/m)[1].replace(/^ {10}/gm, "");
  const dir = mkdtempSync(join(tmpdir(), "credit-skip-"));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const summary = join(dir, "summary.md");
  const out = execFileSync("bash", ["-e", "-c", run], {
    encoding: "utf8",
    env: { PATH: process.env.PATH, ORIGIN_RUN: "41760968895", RELEASE: "2.1.318", GITHUB_SERVER_URL: "https://github.com", GITHUB_REPOSITORY: "o/r", GITHUB_STEP_SUMMARY: summary },
  });
  assert.match(out, /^::notice::ISSUE_LANE_CLAUDE_API_KEY hit a credit stop in run https:\/\/github\.com\/o\/r\/actions\/runs\/41760968895; release 2\.1\.318 runs on the subscription token/m);
  assert.equal(readFileSync(summary, "utf8"), out.replace(/^::notice::/, ""));
});

test("the apply-changelog job uploads the gate's marker only after the leg's credit-stop handoff, scanned, for one day", () => {
  const legIndex = (name) => legWf.steps("apply-changelog").findIndex((s) => s.name === name);
  const write = legWf.stepNamed("apply-changelog", "Write the key's credit-stop marker").text;
  assert.match(write, /^ {8}id: credit-marker$/m);
  assert.equal(ifOf(write), `always() && inputs.leg == 'key' && inputs.credit-marker == '${MARKER}' && steps.run.outputs.handoff-reason == 'credit-stop'`);
  assert.match(write, /echo "\$GITHUB_RUN_ID" >"\$RUNNER_TEMP\/key-credit-stop\/run-id"/);
  assert.ok(legIndex("Run the changelog apply") < legIndex("Write the key's credit-stop marker"));
  assert.ok(legIndex("Check out trusted base after model step") < legIndex("Write the key's credit-stop marker"));
  const scan = legWf.stepNamed("apply-changelog", "Scan the key's credit-stop marker for credentials").text;
  assert.match(scan, /^ {8}id: credit-marker-scan$/m);
  assert.equal(ifOf(scan), "always() && steps.credit-marker.outcome == 'success'");
  assert.match(scan, /^ {8}uses: melodic-software\/ci-workflows\/\.github\/actions\/scan-upload@main$/m);
  assert.match(scan, /^ {10}gate-path: \.lane-trusted\/lib\/publish-gate\.mjs$/m);
  assert.match(scan, /^ {10}path: \$\{\{ runner\.temp \}\}\/key-credit-stop\/run-id$/m);
  const upload = legWf.stepNamed("apply-changelog", "Upload the key's credit-stop marker").text;
  assert.equal(ifOf(upload), "(always() && steps.credit-marker.outcome == 'success') && steps.credit-marker-scan.outputs.clean == 'true'");
  assert.match(upload, new RegExp(`^ {10}name: ${MARKER.replace(/\./g, "\\.")}$`, "m"));
  assert.match(upload, /^ {10}path: \$\{\{ runner\.temp \}\}\/key-credit-stop\/run-id$/m);
  assert.match(upload, /^ {10}retention-days: 1$/m);
  const row = JSON.parse(readFileSync(new URL("../../artifact-retention.json", import.meta.url), "utf8")).families[MARKER];
  assert.equal(row["retention-days"], 1);
  assert.equal(row.scan, "upload");
});

const LEGS = [
  ["apply-changelog", "key"],
  ["apply-changelog-subscription", "subscription"],
  ["apply-changelog-fallback", "fallback"],
];
const startWriteExpr = ifOf(legWf.stepNamed("apply-changelog", "Record the start").text);
test("only the model leg reusable writes a start record", () => {
  const found = ALL_WORKFLOWS.split(/\n(?= {6}- name: )/).filter((s) => /\/started\b/.test(s) && /printf '%s\\n' "\$RELEASE" >"[^"]*\/release\.txt"$/m.test(s));
  assert.equal(found.length, 1);
  assert.match(legWf.stepNamed("apply-changelog", "Record the start").text, /printf '%s\\n' "\$RELEASE"/);
});
const leg = (over) => ({
  "steps.gate.outputs.proceed": "true",
  "steps.models.outcome": "success",
  "steps.credential.outputs.present": "true",
  "steps.run.outcome": "failure",
  ...over,
});

test("a leg that hands off writes no start record, so only the leg that runs the release counts toward the cap", () => {
  for (const [job, legKind] of LEGS.slice(0, 2)) {
    for (const reason of ["credit-stop", "auth", "limit-stop"]) {
      assert.equal(evalIf(startWriteExpr, leg({ "inputs.leg": legKind, "steps.run.outputs.handoff": "true", "steps.run.outputs.handoff-reason": reason })), false, `${job} ${reason}`);
    }
    assert.equal(evalIf(startWriteExpr, leg({ "inputs.leg": legKind, "steps.credential.outputs.present": "false", "steps.run.outcome": "skipped" })), false, `${job} empty credential`);
  }
  assert.equal(evalIf(startWriteExpr, leg({ "inputs.leg": "fallback", "steps.run.outputs.handoff": "true" })), true);
  assert.equal(evalIf(startWriteExpr, leg({ "inputs.leg": "fallback", "steps.credential.outputs.present": "false", "steps.run.outcome": "skipped" })), false);
});

test("a leg that ran writes a start record on success and on any failure it does not hand off", () => {
  for (const [job, legKind] of LEGS) {
    assert.equal(evalIf(startWriteExpr, leg({ "inputs.leg": legKind, "steps.run.outcome": "success", "steps.run.outputs.handoff": "false" })), true, `${job} success`);
    for (const cls of ["other", "timeout", "max-turns", "auth"]) {
      assert.equal(evalIf(startWriteExpr, leg({ "inputs.leg": legKind, "steps.run.outputs.lane-class": cls, "steps.run.outputs.handoff": "false" })), true, `${job} ${cls}`);
    }
  }
});

test("a setup failure before the leg still writes a start record, so the cap bounds a persistent setup fault", () => {
  for (const [job, legKind] of LEGS) {
    const noLeg = { "inputs.leg": legKind, "steps.run.outcome": "skipped", "steps.credential.outputs.present": "" };
    for (const models of ["success", "failure"]) {
      assert.equal(evalIf(startWriteExpr, leg({ ...noLeg, "steps.models.outcome": models })), true, `${job} resolve ${models}, no leg`);
    }
    assert.equal(evalIf(startWriteExpr, leg({ ...noLeg, "steps.models.outcome": "skipped" })), false, `${job} kill switch`);
    for (const step of ["Clear the trusted checkout path", "Check out trusted base after model step"]) {
      assert.equal(ifOf(legWf.stepNamed("apply-changelog", step).text), "always() && steps.models.outcome != 'skipped'", `${job} ${step}`);
    }
  }
});

test("each leg's model step times out before the job does, so a timed-out leg still writes its start record", () => {
  const minutes = (text, indent) => Number(new RegExp(`^ {${indent}}timeout-minutes: (\\d+)$`, "m").exec(text)?.[1]);
  const jobMinutes = minutes(legWf.job("apply-changelog").split(/\n {4}steps:\n/)[0], 4);
  const runStep = legWf.stepNamed("apply-changelog", "Run the changelog apply");
  const run = runStep.text;
  const step = minutes(run, 8);
  const legMinutes = Number(runStep.inputs["leg-timeout-minutes"]);
  assert.ok(legMinutes < step && step <= jobMinutes - 5, `leg ${legMinutes}, step ${step}, job ${jobMinutes}`);
  assert.match(run, /^ {8}continue-on-error: true$/m);
  for (const [job, legKind] of LEGS) {
    assert.equal(evalIf(startWriteExpr, leg({ "inputs.leg": legKind, "steps.run.outcome": "failure", "steps.run.outputs.lane-class": "timeout" })), true, job);
  }
});

test("each leg writes, scans and uploads the start record after the leg", () => {
  const legIndex = (name) => legWf.steps("apply-changelog").findIndex((s) => s.name === name);
  const record = legWf.stepNamed("apply-changelog", "Record the start").text;
  assert.match(record, /^ {8}id: start$/m);
  assert.match(record, /rm -rf "\$\{RUNNER_TEMP:\?\}\/started"/);
  assert.match(record, /^ {10}RELEASE: \$\{\{ inputs\.release \}\}$/m);
  const scan = legWf.stepNamed("apply-changelog", "Scan the start record for credentials").text;
  assert.equal(ifOf(scan), "always() && steps.start.outcome == 'success'");
  assert.match(scan, /^ {8}uses: melodic-software\/ci-workflows\/\.github\/actions\/scan-upload@main$/m);
  assert.match(scan, /^ {10}gate-path: \.lane-trusted\/lib\/publish-gate\.mjs$/m);
  const upload = legWf.stepNamed("apply-changelog", "Upload the start record").text;
  assert.equal(ifOf(upload), "(always() && steps.start.outcome == 'success') && steps.start-scan.outputs.clean == 'true'");
  assert.match(upload, /^ {10}name: upstream-apply-changelog-started$/m);
  assert.doesNotMatch(upload, /continue-on-error/);
  for (const before of ["Run the changelog apply", "Check out trusted base after model step"]) {
    assert.ok(legIndex(before) < legIndex("Record the start"), before);
  }
  assert.ok(legIndex("Record the start") < legIndex("Scan the start record for credentials"));
  assert.ok(legIndex("Scan the start record for credentials") < legIndex("Upload the start record"));
  assert.ok(legIndex("Upload the key's credit-stop marker") < legIndex("Record the start"));
  const row = JSON.parse(readFileSync(new URL("../../artifact-retention.json", import.meta.url), "utf8")).families[STARTED_ARTIFACT];
  assert.equal(row.scan, "upload");
});

test("a key handoff writes a job summary line naming the subscription leg that takes the release", (t) => {
  const step = legWf.stepNamed("apply-changelog", "Report the leg's handoff").text;
  assert.equal(ifOf(step), "always() && inputs.leg != 'fallback' && steps.run.outputs.handoff == 'true'");
  assert.match(step, /report-handoff\.ts/);
  const script = fileURLToPath(new URL("../../capabilities/upstream-changelog/report-handoff.ts", import.meta.url));
  const dir = mkdtempSync(join(tmpdir(), "credit-stop-"));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const summary = join(dir, "summary.md");
  const report = (laneClass) => {
    rmSync(summary, { force: true });
    const out = execFileSync(process.execPath, [script], {
      encoding: "utf8",
      env: { PATH: process.env.PATH, LEG: "key", RELEASE: "2.1.318", LANE_CLASS: laneClass, GITHUB_STEP_SUMMARY: summary },
    });
    assert.equal(readFileSync(summary, "utf8"), out.replace(/^::warning::/, ""));
    return out;
  };
  assert.match(report("credit-stop"), /^::warning::ISSUE_LANE_CLAUDE_API_KEY hit a credit stop \(class credit-stop\); apply-changelog-subscription runs release 2\.1\.318 on the subscription token$/m);
  assert.match(report("auth"), /^::warning::the API refused ISSUE_LANE_CLAUDE_API_KEY \(class auth\);.*apply-changelog-subscription runs release 2\.1\.318/m);
});

test("the subscription leg runs after a key handoff, an empty key or a credit-gate skip, and the fallback leg after a subscription handoff", () => {
  const folded = (job) => wf.jobIf(job).replace(/^\$\{\{ (.*) \}\}$/, "$1");
  assert.equal(folded("apply-changelog-subscription"), "!cancelled() && needs.select-release.outputs.proceed == 'true' && github.run_attempt == '1' && (needs.apply-changelog.outputs.next-leg == 'subscription' || needs.select-release.outputs.next-leg == 'subscription')");
  assert.equal(folded("apply-changelog-fallback"), "!cancelled() && needs.select-release.outputs.proceed == 'true' && github.run_attempt == '1' && needs.apply-changelog-subscription.outputs.next-leg == 'fallback'");
  assert.equal(evalIf(startWriteExpr, leg({ "inputs.leg": "subscription", "steps.credential.outputs.present": "false", "steps.run.outcome": "skipped" })), false);
  assert.equal(evalIf(startWriteExpr, leg({ "inputs.leg": "fallback", "steps.run.outcome": "success" })), true);
  assert.match(jobOf("apply-changelog-subscription"), /^ {4}needs: \[select-release, apply-changelog\]$/m);
  assert.match(jobOf("apply-changelog-fallback"), /^ {4}needs: \[select-release, apply-changelog-subscription\]$/m);
  assert.match(jobOf("apply-changelog"), /^ {6}credential: \$\{\{ secrets\.ISSUE_LANE_CLAUDE_API_KEY \}\}$/m);
  assert.match(jobOf("apply-changelog-subscription"), /^ {6}credential: \$\{\{ secrets\.ISSUE_LANE_CLAUDE_CODE_OAUTH_TOKEN \}\}\n {6}fallback-credential: \$\{\{ secrets\.FALLBACK_CLAUDE_CODE_OAUTH_TOKEN \}\}$/m);
  assert.match(jobOf("apply-changelog-fallback"), /^ {6}credential: \$\{\{ secrets\.FALLBACK_CLAUDE_CODE_OAUTH_TOKEN \}\}$/m);
  assert.match(legWf.stepNamed("apply-changelog", "Stage the plan and the branches").text, /stage-output\.sh/);
  assert.match(legWf.stepNamed("apply-changelog", "Scan staged output for credentials").text, /scan-upload@main/);
  assert.match(legWf.stepNamed("apply-changelog", "Upload the staged plan and branches").text, /upstream-apply-changelog-staged-\$\{\{ inputs\.caller-job-id \}\}-\$\{\{ github\.run_attempt \}\}/);
  assert.match(stepIn("resolve-apply-outcome", "Resolve staged artifact and failure class"), /resolve-apply-outcome\.ts/);
  assert.match(scanWf.stepNamed("scan", "Download the staged plan and branches").text, /name: \$\{\{ inputs\.staged-artifact \}\}/);
  assert.match(scanWf.stepNamed("scan", "Verify staged payload hashes").text, /verify-staged\.sh/);
  assert.doesNotMatch(ALL_WORKFLOWS, /pr-pipeline-scan-carrier|SCAN_CARRIER_PRIVATE_KEY|scan-carrier\.pub|seal-lane-output|open-lane-output|setup-maintenance-scan/);
  for (const job of ["apply-changelog-subscription", "apply-changelog-fallback"]) assert.doesNotMatch(jobOf(job), /credit-marker/, job);
});

test("the subscription and fallback legs of both chains are what scripts/sync-credential-legs.mjs renders from the key leg", () => {
  const sync = repoPath("scripts/sync-credential-legs.mjs");
  const run = spawnSync(process.execPath, [sync, "--check"], { encoding: "utf8" });
  assert.equal(run.status, 0, run.stdout + run.stderr);
});

test("the gate stops a fourth real run inside 24 hours and lets a third through", async (t) => {
  const now = Date.now();
  let starts = 0;
  const server = createServer((req, res) => {
    const name = new URL(req.url, "http://x").searchParams.get("name");
    const artifacts = name === STARTED_ARTIFACT
      ? Array.from({ length: starts }, (_, i) => ({ name, created_at: new Date(now - (i + 1) * 3600_000).toISOString() }))
      : [];
    res.writeHead(200, { "content-type": "application/json" });
    res.end(JSON.stringify({ total_count: artifacts.length, artifacts }));
  });
  await new Promise((resolve) => server.listen(0, "127.0.0.1", resolve));
  t.after(() => server.close());
  const dir = mkdtempSync(join(tmpdir(), "cap-gate-"));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const gate = async (count) => {
    starts = count;
    const out = join(dir, `out-${count}`);
    await execFileAsync(process.execPath, [new URL("./upstream-apply-changelog.mjs", import.meta.url).pathname, "gate"], {
      env: {
        PATH: process.env.PATH,
        GITHUB_API_URL: `http://127.0.0.1:${server.address().port}`,
        GITHUB_REPOSITORY: "o/r",
        GITHUB_OUTPUT: out,
        GH_TOKEN: "t",
        EVENT_NAME: "workflow_dispatch",
        RELEASE_INPUT: "2.1.318",
        DAILY_CAP: "3",
      },
    });
    return /^proceed=(\w+)$/m.exec(readFileSync(out, "utf8"))?.[1];
  };
  assert.equal(await gate(2), "true");
  assert.equal(await gate(3), "false");
});

test("a commit outside its plugin, or writing a link or submodule, is refused", () => {
  const ok = ":000000 100644 0000 1111 A\tplugins/hooks-kit/SKILL.md\n:000000 100644 0000 2222 A\t.changes/hooks-kit/x.md";
  assert.doesNotThrow(() => checkRawLog(ok, "hooks-kit"));
  assert.throws(() => checkRawLog(":100644 100644 1 2 M\tplugins/other/SKILL.md", "hooks-kit"), /outside/);
  assert.throws(() => checkRawLog(":100644 100644 1 2 M\t.github/workflows/x.yml", "hooks-kit"), /outside/);
  assert.throws(() => checkRawLog(":000000 120000 0 2 A\tplugins/hooks-kit/link", "hooks-kit"), /mode other than a regular file/);
  assert.throws(() => checkRawLog(":000000 160000 0 2 A\tplugins/hooks-kit/sub", "hooks-kit"), /mode other than a regular file/);
});

const SECURITY_SKILL = "plugins/review/skills/security-review/SKILL.md";
const RISK_SCORER = "plugins/source-control/skills/babysit-prs/scripts/diff_risk.py";

test("the hold paths come from merge-holds HOLD_PATH_CLASSES and scrutiny paths", () => {
  const globs = loadHoldPaths();
  assert.ok(globs.includes("plugins/review/skills/security-review/**"));
  assert.ok(globs.includes("plugins/review/evals/security-review-*/**"));
  assert.ok(globs.includes(RISK_SCORER));
});

test("a diff touching the security review skill or the risk scorer changes a hold path; an ordinary plugin path does not", () => {
  const raw = (path) => `:100644 100644 1 2 M\t${path}`;
  assert.equal(changesHoldPath(raw(SECURITY_SKILL)), true);
  assert.equal(changesHoldPath(raw("plugins/review/evals/security-review-x/fixture.txt")), true);
  assert.equal(changesHoldPath(raw(RISK_SCORER)), true);
  assert.equal(changesHoldPath(raw("plugins/Review/Skills/Security-Review/skill.md")), true);
  assert.equal(changesHoldPath(`:100644 100644 1 2 R100\t${SECURITY_SKILL}\tplugins/review/skills/x.md`), true);
  assert.equal(changesHoldPath(raw("plugins/discovery/skills/explore/SKILL.md")), false);
  assert.equal(changesHoldPath(raw("plugins/review/skills/quality-gate/SKILL.md")), false);
});

test("the scan stops a release whose planned branch changes a hold path, naming no path, and passes an ordinary one", (t) => {
  const dir = mkdtempSync(join(tmpdir(), "uac-"));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const env = { PATH: process.env.PATH, HOME: dir, GIT_CONFIG_GLOBAL: "/dev/null", GIT_CONFIG_NOSYSTEM: "1", GIT_AUTHOR_NAME: "t", GIT_AUTHOR_EMAIL: "t@t", GIT_COMMITTER_NAME: "t", GIT_COMMITTER_EMAIL: "t@t" };
  const git = (...args) => execFileSync("git", ["-C", dir, ...args], { env, encoding: "utf8" }).trim();
  const commitFile = (path, from) => {
    git("checkout", "-q", "--detach", from);
    mkdirSync(join(dir, dirname(path)), { recursive: true });
    writeFileSync(join(dir, path), "edit");
    git("add", ".");
    git("commit", "-qm", path);
    return git("rev-parse", "HEAD");
  };
  git("init", "-q", "-b", "main");
  writeFileSync(join(dir, "keep.md"), "k");
  git("add", ".");
  git("commit", "-qm", "base");
  const base = git("rev-parse", "HEAD");
  const branch = (plugin, head) => ({ plugin, head_sha: head });
  const ordinary = commitFile("plugins/discovery/skills/explore/SKILL.md", base);
  assert.equal(holdPathBranch(dir, base, [branch("discovery", ordinary)]), -1);
  const skill = commitFile(SECURITY_SKILL, base);
  const risk = commitFile(RISK_SCORER, base);
  assert.equal(holdPathBranch(dir, base, [branch("discovery", ordinary), branch("review", skill)]), 1);
  assert.equal(holdPathBranch(dir, base, [branch("source-control", risk)]), 0);
  assert.throws(() => holdPathBranch(dir, base, [branch("discovery", skill)]), (e) => /branches\[0\] raw line 1 changes a path outside/.test(e.message) && !e.message.includes("security-review"));

  const scanIn = join(dir, ".scan-in");
  mkdirSync(scanIn);
  const planned = plan({ base_sha: base });
  planned.branches[0] = { plugin: "review", branch: "changelog/review/v2.1.300", base_sha: base, head_sha: skill, pr: { title: "chore(review): x", body: "b" } };
  writeFileSync(join(scanIn, "plan.json"), JSON.stringify(planned));
  writeFileSync(join(scanIn, "heads.txt"), `${skill}\n`);
  const runScan = () =>
    execFileSync(process.execPath, [new URL("./upstream-apply-changelog.mjs", import.meta.url).pathname, "scan"], {
      env: { PATH: process.env.PATH, HOME: dir, GIT_CONFIG_NOSYSTEM: "1", GIT_CONFIG_GLOBAL: "/dev/null", IN: scanIn, RELEASE: "2.1.300", BASE_SHA: base, REPO_DIR: dir },
      encoding: "utf8",
      stdio: ["ignore", "pipe", "pipe"],
    });
  const out = runScan();
  assert.match(out, /::warning::branches\[0\] changes a hold path/);
  assert.equal(out.includes("security-review"), false);
  const rewritten = readPlan(readFileSync(join(scanIn, "plan.json"), "utf8"), { release: "2.1.300", baseSha: base });
  assert.deepEqual([rewritten.stop_reason, rewritten.branches.length], ["hold-path", 0]);
  assert.equal(readFileSync(join(scanIn, "heads.txt"), "utf8"), "");
  assert.ok(readFileSync(join(scanIn, "publish.txt"), "utf8").includes("stop_reason `hold-path`"));
  assert.throws(runScan, (e) => /stop_reason hold-path is set by the scan job/.test(String(e.stdout)));

  const stopped = readPlan(stoppedPlanText(JSON.stringify(plan())), ctx);
  assert.deepEqual([stopped.status, stopped.stop_reason, stopped.branches], ["stopped", "hold-path", []]);
  assert.equal(stopped.handoffs.length, 1);
  assert.equal(marksDone(stopped.stop_reason), true);
  const notice = stopIssue("2.1.300", stopped.stop_reason);
  assert.ok(notice.body.includes("stop_reason `hold-path`): a planned branch changed a hold path"));
  const text = publishText(stopped, "2.1.300");
  assert.ok(text.includes(notice.body));
  assert.ok(text.includes(batchIssue("2.1.300", stopped.handoffs).body));
});

test("only the done marker skips a release, so a run after a failed publish finishes the work", () => {
  assert.equal(alreadyProcessed({ total_count: 1, artifacts: [{ name: "upstream-apply-changelog-done-2.1.300" }] }), true);
  assert.equal(alreadyProcessed({ total_count: 0, artifacts: [] }), false);
  assert.equal(alreadyProcessed(null), false);
});

test("the status file gives the unread releases, none when up to date, and stops on anything else", () => {
  assert.deepEqual(releasesFromStatus("range: 2.1.299..2.1.300 (2 releases, 5 core items)\nreleases: 2.1.299 2.1.300\ncap: within budget (2 releases / 5 items)\n"), ["2.1.299", "2.1.300"]);
  assert.deepEqual(releasesFromStatus("range: up to date\n"), []);
  assert.throws(() => releasesFromStatus("range: 2.1.1..2.1.90 (90 releases, 400 core items)\ncap: exceeded (90 releases / 400 items)\n"), /cap: exceeded/);
  assert.throws(() => releasesFromStatus("range: a..b\ncap: within budget\nreleases: v2\n"), /malformed/);
});

test("a scheduled gate checks only the newest unread releases, newest first", () => {
  const versions = Array.from({ length: 14 }, (_, i) => `2.1.${300 + i}`);
  const status = `range: 2.1.300..2.1.313 (14 releases, 90 core items)\nreleases: ${versions.join(" ")}\ncap: within budget (1000 releases / 1000000 items)\n`;
  assert.deepEqual(scheduledCandidates(status), ["2.1.313", "2.1.312", "2.1.311", "2.1.310", "2.1.309", "2.1.308", "2.1.307", "2.1.306", "2.1.305", "2.1.304"]);
  assert.deepEqual(scheduledCandidates("range: up to date\n"), []);
});

function fakeApi() {
  const calls = [];
  const sha = (kind) => {
    calls.push(kind);
    return `${kind}-${calls.length}`;
  };
  return {
    calls,
    createBlob: async (content) => sha(`blob:${content}`),
    createTree: async (base, entries) => sha(`tree:${base}:${entries.map((e) => `${e.path}=${e.sha}`).join(",")}`),
    createCommit: async (message, tree, parents) => sha(`commit:${message.trim()}:${tree}:${parents.join(",")}`),
  };
}

test("a branch becomes one App commit on the base, titled with its pull request title, deleting a removed file", async () => {
  const api = fakeApi();
  const changes = [
    { path: "plugins/p/a.md", mode: "100644", content: Buffer.from("a") },
    { path: "plugins/p/old.md", mode: "100644", content: null },
  ];
  const tree = "tree:t0:plugins/p/a.md=blob:YQ==-1,plugins/p/old.md=null-2";
  const head = await commitNetTree(changes, { message: "chore(p): title", baseSha: BASE, baseTree: "t0", headTree: tree, api });
  assert.equal(api.calls.length, 3);
  assert.equal(api.calls[2], `commit:chore(p): title:${tree}:${BASE}`);
  assert.equal(head, `${api.calls[2]}-3`);
});

test("a built tree that is not the planned head's, or an empty change, makes no commit", async () => {
  const changes = [{ path: "plugins/p/a.md", mode: "100644", content: Buffer.from("a") }];
  const api = fakeApi();
  await assert.rejects(commitNetTree(changes, { message: "m", baseSha: BASE, baseTree: "t0", headTree: "other", api }), /not the planned head's/);
  assert.ok(!api.calls.some((c) => c.startsWith("commit:")));
  await assert.rejects(commitNetTree([], { message: "m", baseSha: BASE, baseTree: "t0", headTree: "t0", api: fakeApi() }), /changes nothing/);
});

test("the net change reads each file once at its head content, whatever the commits in between", (t) => {
  const dir = mkdtempSync(join(tmpdir(), "uac-"));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const env = { PATH: process.env.PATH, HOME: dir, GIT_CONFIG_GLOBAL: "/dev/null", GIT_CONFIG_NOSYSTEM: "1", GIT_AUTHOR_NAME: "t", GIT_AUTHOR_EMAIL: "t@t", GIT_COMMITTER_NAME: "t", GIT_COMMITTER_EMAIL: "t@t" };
  const git = (...args) => execFileSync("git", ["-C", dir, ...args], { env, encoding: "utf8" }).trim();
  git("init", "-q", "-b", "main");
  writeFileSync(join(dir, "keep.md"), "k");
  git("add", ".");
  git("commit", "-qm", "base");
  const base = git("rev-parse", "HEAD");
  writeFileSync(join(dir, "new.md"), "n1");
  git("add", ".");
  git("commit", "-qm", "add new");
  writeFileSync(join(dir, "new.md"), "n2");
  git("add", ".");
  git("commit", "-qm", "edit new");
  git("rm", "-q", "keep.md");
  git("commit", "-qm", "drop keep");
  const changes = readNetChanges(dir, base, git("rev-parse", "HEAD"));
  assert.deepEqual(
    changes.map((e) => [e.path, e.mode, e.content === null ? null : String(e.content)]),
    [["keep.md", "100644", null], ["new.md", "100644", "n2"]],
  );
  writeFileSync(join(dir, "img.bin"), Buffer.from([0, 1, 2, 0, 255]));
  git("add", ".");
  git("commit", "-qm", "binary");
  const numstat = git("diff", "--numstat", base, "HEAD");
  assert.throws(() => refuseBinary(numstat, 2), (e) => /branches\[2\] changes a binary file/.test(e.message) && !e.message.includes("img.bin"));
  assert.doesNotThrow(() => refuseBinary(git("diff", "--numstat", base, "HEAD~1"), 2));
  git("checkout", "-qb", "side", base);
  git("checkout", "-q", "main", "--", "new.md");
  git("commit", "-qm", "side");
  git("merge", "-q", "--no-edit", "main");
  assert.match(netRawDiff(dir, base, git("rev-parse", "HEAD")), /\tnew\.md$/m);
});

test("the scanned bundle holds one fixed commit per head with its tree, and no blob a merge added then removed", (t) => {
  const dir = mkdtempSync(join(tmpdir(), "uac-"));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const env = { PATH: process.env.PATH, HOME: dir, GIT_CONFIG_GLOBAL: "/dev/null", GIT_CONFIG_NOSYSTEM: "1", GIT_AUTHOR_NAME: "model", GIT_AUTHOR_EMAIL: "m@m", GIT_COMMITTER_NAME: "model", GIT_COMMITTER_EMAIL: "m@m" };
  const repo = join(dir, "repo");
  const fresh = join(dir, "fresh");
  const git = (cwd, ...args) => execFileSync("git", ["-C", cwd, ...args], { env, encoding: "utf8" }).trim();
  git(dir, "init", "-q", "-b", "main", repo);
  writeFileSync(join(repo, "keep.md"), "k");
  git(repo, "add", ".");
  git(repo, "commit", "-qm", "base");
  const base = git(repo, "rev-parse", "HEAD");
  git(repo, "tag", "base");
  git(repo, "checkout", "-qb", "side");
  writeFileSync(join(repo, "secret.md"), "SECRET-VALUE-0123456789");
  git(repo, "add", ".");
  git(repo, "commit", "-qm", "add secret");
  const secret = git(repo, "rev-parse", "side:secret.md");
  git(repo, "checkout", "-qb", "head", base);
  writeFileSync(join(repo, "plugin.md"), "p");
  git(repo, "add", ".");
  git(repo, "commit", "-qm", "plugin change");
  git(repo, "merge", "-q", "--no-edit", "side");
  git(repo, "rm", "-q", "secret.md");
  git(repo, "commit", "-qm", "drop secret");
  const head = git(repo, "rev-parse", "HEAD");
  assert.equal(git(repo, "cat-file", "-t", secret), "blob");

  const bundle = join(dir, "branches.bundle");
  const [made] = syntheticBundle(repo, base, [head], bundle);
  assert.equal(made.tree, git(repo, "rev-parse", `${head}^{tree}`));
  assert.deepEqual(syntheticBundle(repo, base, [head], join(dir, "again.bundle")), [made]);
  assert.equal(git(repo, "log", "-1", "--format=%P|%an|%ae|%aI|%cn|%ce|%cI|%B", made.commit),
    `${base}|upstream-apply-changelog|upstream-apply-changelog@users.noreply.github.com|1970-01-01T00:00:00Z|upstream-apply-changelog|upstream-apply-changelog@users.noreply.github.com|1970-01-01T00:00:00Z|${SYNTHETIC_MESSAGE}`);

  git(dir, "init", "-q", "-b", "main", fresh);
  git(fresh, "fetch", "-q", "--no-tags", repo, "refs/tags/base:refs/base");
  assert.equal(fetchSynthetic(fresh, bundle, base, made, "refs/scanned", 0), made.commit);
  const has = (sha) => {
    try {
      git(fresh, "cat-file", "-e", sha);
      return true;
    } catch {
      return false;
    }
  };
  assert.equal(has(made.commit), true);
  assert.equal(has(secret), false);
  assert.equal(has(head), false);
  assert.deepEqual(readNetChanges(fresh, base, made.commit).map((e) => e.path), ["plugin.md"]);
  assert.throws(() => fetchSynthetic(fresh, bundle, base, { ...made, tree: base }, "refs/other", 3), /branches\[3\] does not hold the scanned tree/);
});

test("the scan job's synthetic list must name one commit and tree per planned branch", () => {
  const one = [{ commit: HEAD, tree: BASE }];
  assert.deepEqual(readSynthetic(JSON.stringify(one), 1), one);
  assert.deepEqual(readSynthetic("", 0), []);
  assert.throws(() => readSynthetic(JSON.stringify(one), 2), /do not match/);
  assert.throws(() => readSynthetic(JSON.stringify([{ commit: "x", tree: BASE }]), 1), /do not match/);
  assert.throws(() => readSynthetic("{", 1), /not JSON/);
});

const REPO = "o/r";
const REL = "2.1.300";
const APP = { login: "melodic-automation-lanes[bot]", type: "Bot" };
const OUTSIDER = { login: "someone", type: "User" };
const handoff = (n, over = {}) => ({ key: `changelog:${REL}..${REL}:adopt:plugins/x/${n}.sh`, kind: "adopt", title: `adopt ${n}`, body: `body ${n}\nline two`, ...over });
const issueApi = (items = []) => {
  const calls = [];
  const api = async (path, opts = {}) => {
    const method = opts.method ?? "GET";
    calls.push({ path, method, body: opts.body });
    return path.startsWith("/search/issues") ? { items } : {};
  };
  return { api, calls, writes: () => calls.filter((c) => c.method !== "GET") };
};

const CAPTURED_ORG_FIELDS = JSON.parse(readFileSync(new URL("./fixtures/org-issue-fields.json", import.meta.url), "utf8"));
const WORK_STATUS_ID = CAPTURED_ORG_FIELDS.find((f) => f.name === WORK_STATUS_FIELD_NAME).id;

function trackerSearchResponse(path, issues) {
  const q = decodeURIComponent(path.match(/q=([^&]+)/)[1]);
  const phrase = q.match(/"([^"]+)"/)[1];
  const page = Number(path.match(/[?&]page=(\d+)/)?.[1] ?? 1);
  const hits = issues.filter((i) => i.body.includes(phrase) && (!q.includes("is:open") || i.state === "open"));
  return { items: hits.slice((page - 1) * 100, page * 100) };
}

function trackerFieldValuesResponse(method, num, body, fieldValues) {
  if (method === "GET") return fieldValues.get(num) ?? [];
  if (method === "POST") {
    const rows = (body?.issue_field_values ?? []).map((v) => ({ issue_field_id: v.field_id, single_select_option: { name: v.value } }));
    fieldValues.set(num, rows);
    return rows;
  }
  return {};
}

const trackerApi = (issues = [], orgFields = CAPTURED_ORG_FIELDS) => {
  const calls = [];
  const fieldValues = new Map();
  for (const i of issues) {
    if (i.workStatus) fieldValues.set(i.number, [{ issue_field_id: WORK_STATUS_ID, single_select_option: { name: i.workStatus } }]);
  }
  const api = async (path, opts = {}) => {
    const method = opts.method ?? "GET";
    calls.push({ path, method, body: opts.body, apiVersion: opts.apiVersion });
    if (path.startsWith("/orgs/") && path.endsWith("/issue-fields")) return orgFields;
    if (path.startsWith("/search/issues")) return trackerSearchResponse(path, issues);
    if (method === "POST" && path === `/repos/${REPO}/issues`) {
      const { title, body, labels = [], type } = opts.body;
      const filed = { number: 100 + issues.length, user: APP, state: "open", title, body, labels: labels.map((name) => ({ name })), type: { name: type } };
      issues.push(filed);
      return filed;
    }
    const fvMatch = /^\/repos\/[^/]+\/[^/]+\/issues\/(\d+)\/issue-field-values$/.exec(path);
    if (fvMatch) return trackerFieldValuesResponse(method, Number(fvMatch[1]), opts.body, fieldValues);
    return method === "GET" ? [] : {};
  };
  return {
    api,
    calls,
    issues,
    fieldValues,
    writes: () => calls.filter((c) => c.method !== "GET"),
    issueWrites: () => calls.filter((c) => c.method === "POST" && c.path === `/repos/${REPO}/issues`),
    fieldWrites: () => calls.filter((c) => c.method === "POST" && c.path.endsWith("/issue-field-values")),
  };
};
const searches = (f, phrase) => f.calls.filter((c) => c.path.startsWith("/search/issues") && decodeURIComponent(c.path).includes(phrase));
const KEY_PHRASE = `upstream-apply-changelog key=changelog:${REL}..${REL}`;
const lensRow = (lens, kind, n = lens) => handoff(n, { key: `changelog:${REL}..${REL}:${lens}:plugins/x/${n}.sh`, kind, reason: `why ${n}`, title: `${kind} ${n}` });

test("no handoffs files nothing and makes no call", async () => {
  const f = issueApi();
  await fileHandoffs({ repo: REPO, release: REL, handoffs: [], api: f.api });
  assert.equal(f.calls.length, 0);
});

test("one handoff files one batched issue with its key marker, lens, reason, and dynamic Work status", async () => {
  const f = trackerApi();
  await fileHandoffs({ repo: REPO, release: REL, handoffs: [handoff(1, { reason: "adopting is a decision" })], api: f.api });
  const [w] = f.issueWrites();
  assert.equal(f.issueWrites().length, 1);
  assert.equal(w.path, `/repos/${REPO}/issues`);
  assert.equal(w.method, "POST");
  assert.equal(w.body.title, `Review 1 handoff item from Claude Code v${REL} changelog`);
  assert.equal(w.body.labels, undefined);
  assert.equal(w.body.type, "Task");
  assert.ok(w.body.body.startsWith(`${batchMarker(REL)}\n`));
  assert.ok(w.body.body.includes(handoffMarker(handoff(1).key)));
  assert.ok(w.body.body.includes("Lens: `adopt`"));
  assert.ok(w.body.body.includes("Handoff reason (`adopt`): adopting is a decision"));
  assert.ok(w.body.body.includes("body 1\nline two"));
  assert.equal(BODY_HOLD.test(w.body.body), false, "an ordinary batch carries no hold; intake and review decide one");
  assert.equal(DEFAULT_WORK_STATUS, "needs-triage");
  assert.equal(OWNER_DECISION_WORK_STATUS, "needs-owner-decision");
  assert.equal(f.fieldWrites().length, 1);
  assert.equal(f.fieldWrites()[0].path, `/repos/${REPO}/issues/100/issue-field-values`);
  assert.equal(f.fieldWrites()[0].apiVersion, "2026-03-10");
  assert.deepEqual(f.fieldWrites()[0].body, { issue_field_values: [{ field_id: 48484079, value: "needs-triage" }] });
});

test("several handoffs file one batched release issue containing every row in plan order", async () => {
  const f = trackerApi();
  const hs = [handoff(1), handoff(2, { kind: "security" }), handoff(3, { kind: "unverified" })];
  const said = await fileHandoffs({ repo: REPO, release: REL, handoffs: hs, api: f.api });
  const writes = f.issueWrites();
  assert.equal(writes.length, 1);
  assert.equal(writes[0].body.title, `Review 3 handoff items from Claude Code v${REL} changelog`);
  assert.equal(writes[0].body.labels, undefined);
  assert.ok(writes[0].body.body.startsWith(`${batchMarker(REL)}\n`));
  assert.equal(writes[0].body.body.includes(releaseMarker(REL)), false, "batch marker stays distinct from stop-notice releaseMarker");
  const positions = hs.map((h) => writes[0].body.body.indexOf(handoffMarker(h.key)));
  assert.ok(positions.every((p) => p >= 0) && positions[0] < positions[1] && positions[1] < positions[2]);
  assert.ok(writes[0].body.body.includes("Handoff reason (`security`)"));
  assert.match(said, /filed 1 batched handoff issue \(3 rows\)/);
  assert.equal(searches(f, KEY_PHRASE).length, 1, "one key search covers the whole release");
  assert.equal(f.fieldWrites().length, 1);
});

test("the route comes from the key's lens or the handoff's kind", () => {
  assert.equal(routeOf(lensRow("replace", "nomination")), "nomination");
  assert.equal(routeOf(lensRow("correct", "nomination")), "nomination");
  assert.equal(routeOf(lensRow("replace", "handoff")), "nomination");
  assert.equal(routeOf(lensRow("docs-lag", "docs-lag")), "log");
  assert.equal(routeOf(lensRow("correct", "docs-lag")), "log");
  for (const [lens, kind] of [["adopt", "adopt"], ["correct", "security"], ["correct", "too-large"], ["native-drift", "native-drift"], ["docs-conformance", "docs-conformance"]]) {
    assert.equal(routeOf(lensRow(lens, kind)), "issue", `${lens}/${kind}`);
  }
});

test("a replace row is filed in the batch held by a Hold: line with no agent-ready path", async () => {
  const f = trackerApi();
  await fileHandoffs({ repo: REPO, release: REL, handoffs: [lensRow("replace", "nomination")], api: f.api });
  const [w] = f.issueWrites();
  assert.equal(w.body.labels, undefined);
  assert.ok(BODY_HOLD.test(w.body.body), "admission refuses a body line opening with Hold:");
  assert.ok(w.body.body.split("\n").includes(NOMINATION_HOLD));
  assert.match(NOMINATION_HOLD, /^Hold: /);
  assert.match(NOMINATION_HOLD, /upstream-apply-changelog lane/);
  assert.match(NOMINATION_HOLD, /\/harness-ops:audit-native-overlap/);
  assert.match(NOMINATION_HOLD, /a person, or a session acting on the owner's recorded direction/);
  assert.deepEqual(f.fieldWrites()[0].body, {
    issue_field_values: [{ field_id: 48484079, value: "needs-owner-decision" }],
  });
});

test("stop notices route operational cap-exceeded to needs-triage while hold-path security/trust stops keep needs-owner-decision", async () => {
  const capApi = trackerApi();
  await fileHandoffs({ repo: REPO, release: REL, handoffs: [], stop: "cap-exceeded", api: capApi.api });
  assert.deepEqual(capApi.fieldWrites()[0].body, {
    issue_field_values: [{ field_id: 48484079, value: "needs-triage" }],
  });

  const holdApi = trackerApi();
  await fileHandoffs({ repo: REPO, release: REL, handoffs: [], stop: "hold-path", api: holdApi.api });
  assert.deepEqual(holdApi.fieldWrites()[0].body, {
    issue_field_values: [{ field_id: 48484079, value: "needs-owner-decision" }],
  });
});

test("a docs-lag row is logged in the run summary and not filed", async (t) => {
  const logs = [];
  t.mock.method(console, "log", (m) => logs.push(String(m)));
  const f = trackerApi();
  const lines = [];
  const row = lensRow("docs-lag", "docs-lag");
  const said = await fileHandoffs({ repo: REPO, release: REL, handoffs: [row], api: f.api, summary: (l) => lines.push(l) });
  assert.equal(f.calls.length, 0);
  assert.equal(lines.length, 1);
  assert.ok(lines[0].includes(row.key) && lines[0].includes(row.title));
  assert.ok(logs.includes(lines[0]));
  assert.match(said, /1 docs-lag row logged/);
});

test("a key already on an open lanes App issue, a per-release checklist included, files nothing and is logged", async (t) => {
  const logs = [];
  t.mock.method(console, "log", (m) => logs.push(String(m)));
  const legacy = { number: 7, user: APP, state: "open", body: `${releaseMarker(REL)}\n\n- [ ] adopt: adopt 1\n\n  ${handoffMarker(handoff(1).key)}\n` };
  const f = trackerApi([legacy]);
  await fileHandoffs({ repo: REPO, release: REL, handoffs: [handoff(1), handoff(2)], api: f.api });
  assert.equal(f.issueWrites().length, 1);
  assert.ok(f.issueWrites()[0].body.body.includes(handoffMarker(handoff(2).key)));
  assert.equal(f.issueWrites()[0].body.body.includes(handoffMarker(handoff(1).key)), false);
  assert.ok(logs.some((l) => l.includes(`${handoff(1).key}: already open in #7`)));
  const q = decodeURIComponent(searches(f, KEY_PHRASE)[0].path.match(/q=([^&]+)/)[1]);
  assert.match(q, /(^| )is:open( |$)/);
  assert.match(q, /(^| )author:app\/melodic-automation-lanes( |$)/);
});

test("a key held only in a lanes App comment on a legacy release issue files nothing; an outsider's comment does not count", async () => {
  const legacy = { number: 7, user: APP, state: "open", body: `${releaseMarker(REL)}\n\n- [ ] adopt: adopt 2\n` };
  const comments = [
    { user: OUTSIDER, body: handoffMarker(handoff(3).key) },
    { user: APP, body: `${releaseMarker(REL)}\n\n- [ ] adopt: adopt 1\n\n  ${handoffMarker(handoff(1).key)}\n` },
  ];
  const f = trackerApi([legacy]);
  const api = async (path, opts) => (path.startsWith(`/repos/${REPO}/issues/7/comments`) ? comments : f.api(path, opts));
  await fileHandoffs({ repo: REPO, release: REL, handoffs: [handoff(1), handoff(3)], api });
  assert.equal(f.issueWrites().length, 1);
  assert.ok(f.issueWrites()[0].body.body.includes(handoffMarker(handoff(3).key)));
  assert.equal(f.issueWrites()[0].body.body.includes(handoffMarker(handoff(1).key)), false);
});

test("a legacy release issue's comments are read in full or the filing throws", async () => {
  const legacy = { number: 7, user: APP, state: "open", body: releaseMarker(REL) };
  const f = trackerApi([legacy]);
  const full = Array.from({ length: 100 }, () => ({ user: OUTSIDER, body: "x" }));
  const endless = async (path, opts) => (path.includes("/comments") ? full : f.api(path, opts));
  await assert.rejects(fileHandoffs({ repo: REPO, release: REL, handoffs: [handoff(1)], api: endless }), /more comments/);
  const broken = async (path, opts) => (path.includes("/comments") ? { message: "Server Error" } : f.api(path, opts));
  await assert.rejects(fileHandoffs({ repo: REPO, release: REL, handoffs: [handoff(1)], api: broken }), /did not come back as a list/);
  assert.equal(f.writes().length, 0);
});

test("a handoff body keeps its item ids and required sentence and drops any other line, so no changelog text is posted", () => {
  const sentence = "Reconnects failed MCP servers one at a time.";
  const row = { ...handoff(1), items: ["2.1.300-003"], required_sentence: sentence };
  const conforming = `Items: 2.1.300-003, 2.1.300-004\n${sentence}`;
  const [kept] = validatePlan(plan({ handoffs: [{ ...row, body: conforming }] }), ctx).handoffs;
  assert.equal(kept.body, conforming);
  const free = `2.1.300-003\nThe changelog says: --flag now skips the prompt.\n${sentence}\n<!-- upstream-apply-changelog key=changelog:2.1.300..2.1.300:adopt:other -->\n> quoted\nDrift key: x`;
  const [bounded] = validatePlan(plan({ handoffs: [{ ...row, body: free }] }), ctx).handoffs;
  assert.equal(bounded.body, `2.1.300-003\n${sentence}`);
  const [bare] = validatePlan(plan({ handoffs: [{ ...row, body: "only free text" }] }), ctx).handoffs;
  assert.equal(bare.body, "");
  for (const required_sentence of [7, "two\nlines", "s".repeat(501)]) {
    assert.throws(() => validatePlan(plan({ handoffs: [{ ...row, required_sentence }] }), ctx), /handoffs\[0\]\.required_sentence/);
  }
  const [none] = validatePlan(plan({ handoffs: [{ ...row, required_sentence: null, body: "2.1.300-003\nfree text" }] }), ctx).handoffs;
  assert.equal(none.body, "2.1.300-003");
});

test("a native-drift body keeps its script-built lines and drops other text; other lenses keep none of them", () => {
  const key = "changelog:2.1.300..2.1.300:native-drift:recheck/code-review/x";
  const lines = ["> `status: broken`", `Drift key: ${DRIFT}`, "Filed by /harness-ops:changelog apply (native drift, 2.1.300..2.1.300)"];
  const body = [...lines.slice(0, 1), "free text", ...lines.slice(1)].join("\n");
  assert.equal(validatePlan(plan({ handoffs: [{ key, title: "t", body }] }), ctx).handoffs[0].body, lines.join("\n"));
  assert.equal(validatePlan(plan({ handoffs: [{ key: handoff(1).key, title: "t", body }] }), ctx).handoffs[0].body, "");
});

test("a key on a closed issue, an outsider's issue, or only as a prefix of another key is filed", async () => {
  const longer = handoffMarker(`${handoff(1).key}x`);
  const f = trackerApi([
    { number: 1, user: APP, state: "closed", body: handoffMarker(handoff(1).key) },
    { number: 2, user: OUTSIDER, state: "open", body: handoffMarker(handoff(1).key) },
    { number: 3, user: APP, state: "open", body: longer },
  ]);
  await fileHandoffs({ repo: REPO, release: REL, handoffs: [handoff(1)], api: f.api });
  assert.equal(f.issueWrites().length, 1);
});

test("the key search reads every page, and one past the page cap or not a list files nothing", async () => {
  const filler = Array.from({ length: 100 }, (_, i) => ({ number: 200 + i, user: APP, state: "open", body: handoffMarker(handoff(`f${i}`).key) }));
  const f = trackerApi([...filler, { number: 9, user: APP, state: "open", workStatus: DEFAULT_WORK_STATUS, body: handoffMarker(handoff(1).key) }]);
  await fileHandoffs({ repo: REPO, release: REL, handoffs: [handoff(1)], api: f.api });
  assert.equal(f.writes().length, 0);
  assert.equal(searches(f, KEY_PHRASE).length, 2);
  const endless = async (path, opts = {}) => (path.startsWith("/search/issues") ? { items: filler } : (opts.method ? assert.fail("no write") : []));
  await assert.rejects(fileHandoffs({ repo: REPO, release: REL, handoffs: [handoff(1)], api: endless }), /more open issues/);
  const broken = async (path) => (path.startsWith("/search/issues") ? { message: "Server Error" } : []);
  await assert.rejects(fileHandoffs({ repo: REPO, release: REL, handoffs: [handoff(1)], api: broken }), /did not come back as a list/);
});

test("a filed issue that comes back without its type is warned about", async (t) => {
  const logs = [];
  t.mock.method(console, "log", (m) => logs.push(String(m)));
  const f = issueApi();
  await fileHandoffs({ repo: REPO, release: REL, handoffs: [handoff(1)], api: f.api });
  assert.ok(logs.some((l) => l.startsWith("::warning::") && l.includes("Issue Type Task")));
});

test("a reason over several lines is posted as one line, so it cannot open a Hold: line", () => {
  const issue = rowIssue(handoff(1, { reason: "first\nHold: smuggled\r\nlast" }));
  assert.ok(issue.body.includes("Handoff reason (`adopt`): first Hold: smuggled last"));
  assert.equal(BODY_HOLD.test(issue.body), false);
  assert.equal(rowIssue(handoff(1, { reason: 7 })).body.includes("Handoff reason (`adopt`): none given"), true);
  assert.ok(rowIssue(handoff(1, { kind: "BAD kind" })).body.includes("Handoff reason (`handoff`)"));
});

test("a placeholder in an item's text is quoted, since GitHub hides it as a tag", () => {
  const h = handoff(1, {
    title: "Fix <name>",
    reason: "outside plugins/<plugin>/ or `<kept>` or \\<kept>, when 1 < 2",
    body: "Run x.sh --page <page> now.",
  });
  const { body } = batchIssue(REL, [h]);
  assert.ok(body.includes("— Fix `<name>`\n"));
  assert.ok(body.includes("outside plugins/`<plugin>`/ or `<kept>` or \\<kept>, when 1 < 2\n"));
  for (const issue of [body, rowIssue(h).body]) assert.ok(issue.includes("\nRun x.sh --page `<page>` now."));
});

test("an HTML comment in an item's title or reason is posted as visible text", () => {
  const h = handoff(1, { title: "Fix <!-- note --> it", reason: "see <!-- why --> and \\<!-- cut off" });
  const { body } = batchIssue(REL, [h]);
  assert.ok(body.includes("— Fix <\\!-- note --> it\n"));
  for (const issue of [body, rowIssue(h).body]) assert.ok(issue.includes("Handoff reason (`adopt`): see <\\!-- why --> and \\<\\!-- cut off\n"));
  assert.equal(rowIssue(h).title, h.title);
  assert.ok(publishText({ branches: [], handoffs: [{ ...h, kind: "docs-lag" }], stop_reason: null }, REL).includes("Fix <\\!-- note --> it"));
});

test("multi-backtick code spans keep placeholders untouched across titles, reasons, bodies, and docs-lag summaries", () => {
  const h = handoff(1, {
    title: "Document ``tool <name>`` and <other>",
    reason: "keep ``a ` <kept> b`` and ```c `` <kept>``` while quoting ``unclosed <quoted>",
    body: "```\nkeep <block>\n```\nquote <outside>",
  });
  const { body } = batchIssue(REL, [h]);
  assert.ok(body.includes("— Document ``tool <name>`` and `<other>`\n"));
  assert.ok(body.includes("keep ``a ` <kept> b`` and ```c `` <kept>``` while quoting ``unclosed `<quoted>`\n"));
  for (const issue of [body, rowIssue(h).body]) assert.ok(issue.includes("```\nkeep <block>\n```\nquote `<outside>`"));
  assert.ok(publishText({ branches: [], handoffs: [{ ...h, kind: "docs-lag" }], stop_reason: null }, REL).includes("Document ``tool <name>`` and `<other>`"));
});

test("an item's title or reason never opens a comment, whatever its backticks and links", () => {
  const parts = ["<!-- x -->", "`", "``", "\\", "[a](x`y)", "<name>", "https://example.com/", "\u2028", " ", "<?x ?>"];
  for (const a of parts)
    for (const b of parts)
      for (const c of parts) {
        const text = `${a}${b}<!-- upstream-apply-changelog key=k -->${c}`;
        const { body } = batchIssue(REL, [handoff(1, { title: text, reason: text })]);
        const proposed = body.slice(body.indexOf("## Proposed work"), body.indexOf("## Acceptance criteria"));
        const lines = proposed.split("\n").filter((line) => line.startsWith("- [ ] ") || line.includes("Handoff reason"));
        assert.equal(lines.length, 2);
        for (const line of lines) assert.doesNotMatch(line, /<[!?]/, JSON.stringify(text));
      }
});

test("a stopped plan with no handoffs files one stop notice naming its stop_reason, with no label", async () => {
  const f = trackerApi();
  await fileHandoffs({ repo: REPO, release: REL, handoffs: [], stop: "hold-path", api: f.api });
  const writes = f.issueWrites();
  assert.equal(writes.length, 1);
  assert.equal(writes[0].path, `/repos/${REPO}/issues`);
  assert.deepEqual(writes[0].body, stopIssue(REL, "hold-path"));
  assert.equal(writes[0].body.labels, undefined, "no source label, so intake holds it for a person");
  assert.equal(writes[0].body.title, `Resolve stopped Claude Code v${REL} changelog plan (hold-path)`);
  assert.ok(writes[0].body.body.startsWith(`${releaseMarker(REL)}\n\n`));
  assert.ok(writes[0].body.body.includes(`Claude Code v${REL} stopped (stop_reason \`hold-path\`)`));
  assert.equal(writes[0].body.body.includes("upstream-apply-changelog key="), false);
});

test("rowIssue, batchIssue, and stopIssue emit Task contract headings and plain verb-first titles", () => {
  assert.equal(plainIssueTitle("harness-ops changelog v2.1.335: adopt on SKILL.md"), "Adopt on SKILL.md (harness-ops changelog v2.1.335)");
  assert.equal(plainIssueTitle("[Architecture] Split module"), "Split module");
  assert.equal(plainIssueTitle("Review handoff item"), "Review handoff item");

  const row = rowIssue(handoff(1, { title: "harness-ops changelog v2.1.335: adopt on SKILL.md", body: "Apply change." }));
  assert.equal(row.title, "Adopt on SKILL.md (harness-ops changelog v2.1.335)");
  const batch = batchIssue(REL, [handoff(1, { body: "Apply change." })]);
  const stop = stopIssue(REL, "cap-exceeded");
  for (const issue of [row, batch, stop]) {
    assert.equal(issue.type, "Task");
    for (const heading of ["## Context", "## Proposed work", "## Acceptance criteria", "## References"]) {
      assert.ok(issue.body.includes(`\n${heading}\n`), `${issue.title} missing ${heading}`);
    }
  }
});

test("a stopped plan with handoffs files its stop notice and one batched release issue", async () => {
  const f = trackerApi();
  await fileHandoffs({ repo: REPO, release: REL, handoffs: [handoff(1)], stop: "cap-exceeded", api: f.api });
  const writes = f.issueWrites();
  assert.equal(writes.length, 2);
  assert.deepEqual(writes[0].body, stopIssue(REL, "cap-exceeded"));
  assert.deepEqual(writes[1].body, batchIssue(REL, [handoff(1)]));
});

test("a stop notice already filed by the lanes App, open or closed, is not filed again; an outsider's is ignored", async () => {
  for (const state of ["open", "closed"]) {
    const f = trackerApi([{ number: 7, user: APP, state, body: stopIssue(REL, "cap-exceeded").body }]);
    await fileHandoffs({ repo: REPO, release: REL, handoffs: [], stop: "cap-exceeded", api: f.api });
    assert.equal(f.issueWrites().length, 0, state);
  }
  const f = trackerApi([{ number: 7, user: OUTSIDER, state: "open", body: stopIssue(REL, "cap-exceeded").body }]);
  await fileHandoffs({ repo: REPO, release: REL, handoffs: [], stop: "cap-exceeded", api: f.api });
  assert.equal(f.issueWrites().length, 1);
  const other = trackerApi([{ number: 8, user: APP, state: "open", body: `${releaseMarker("2.1.30")}\n` }]);
  await fileHandoffs({ repo: REPO, release: REL, handoffs: [], stop: "cap-exceeded", api: other.api });
  assert.equal(other.issueWrites().length, 1, "another release's marker does not count");
});

test("a filing that fails rejects, so publish fails and the release is retried", async () => {
  const f = trackerApi();
  const failing = async (path, opts = {}) => {
    if (opts.method === "POST") throw new Error("POST /repos/o/r/issues answered 502");
    return f.api(path, opts);
  };
  await assert.rejects(fileHandoffs({ repo: REPO, release: REL, handoffs: [handoff(1)], stop: "cap-exceeded", api: failing }), /answered 502/);
  await assert.rejects(fileHandoffs({ repo: REPO, release: REL, handoffs: [handoff(1)], api: failing }), /answered 502/);
});

test("a release with rows of every lens files one batched issue and a second run files nothing new", async () => {
  const rows = [
    lensRow("correct", "unverified"),
    lensRow("adopt", "adopt"),
    lensRow("correct", "security", "sec"),
    lensRow("correct", "too-large", "big"),
    lensRow("replace", "nomination"),
    lensRow("docs-lag", "docs-lag"),
    lensRow("native-drift", "native-drift"),
    lensRow("docs-conformance", "docs-conformance"),
    lensRow("correct", "not-applied", "na"),
  ];
  const v = validatePlan(plan({ handoffs: rows }), ctx);
  const f = trackerApi();
  const lines = [];
  await fileHandoffs({ repo: REPO, release: REL, handoffs: v.handoffs, api: f.api, summary: (l) => lines.push(l) });
  const filed = f.issueWrites().map((w) => w.body);
  const expected = rows.filter((h) => h.kind !== "docs-lag");
  assert.equal(filed.length, 1);
  assert.equal(filed[0].labels, undefined);
  for (const h of expected) assert.ok(filed[0].body.includes(handoffMarker(h.key)), h.key);
  assert.ok(BODY_HOLD.test(filed[0].body), "batch containing a replace nomination carries Hold:");
  assert.equal(lines.length, 1);
  assert.ok(lines[0].includes(rows[5].key));
  const text = publishText(v, REL);
  assert.ok(text.includes(filed[0].title) && text.includes(filed[0].body));
  const before = f.issueWrites().length;
  const again = await fileHandoffs({ repo: REPO, release: REL, handoffs: v.handoffs, api: f.api, summary: () => {} });
  assert.equal(f.issueWrites().length, before, "the second run files nothing new");
  assert.match(again, /8 already open/);
});

const DRIFT = "native-drift:inventory-broken:unknown:inventory";
const driftHandoff = (rel, driftKey = DRIFT) => ({
  key: `changelog:${rel}..${rel}:native-drift:inventory`,
  kind: "native-drift",
  title: "harness-ops/inventory: extraction broken on Claude Code unknown",
  body: `> \`status: broken\`\nDrift key: ${driftKey}\nFiled by /harness-ops:changelog apply (native drift, ${rel}..${rel})`,
});
const holdsDrift = (issue, driftKey = DRIFT) => issue.body.split("\n").some((l) => l.trim() === `Drift key: ${driftKey}`);

test("two releases producing the same drift key end with one open issue holding it, and the second run names it", async (t) => {
  const logs = [];
  t.mock.method(console, "log", (m) => logs.push(String(m)));
  const f = trackerApi();
  await fileHandoffs({ repo: REPO, release: "2.1.300", handoffs: [driftHandoff("2.1.300")], api: f.api });
  assert.equal(f.issues.length, 1);
  const second = await fileHandoffs({ repo: REPO, release: "2.1.301", handoffs: [driftHandoff("2.1.301"), handoff(9)], api: f.api });
  assert.equal(f.issues.filter((i) => i.state === "open" && holdsDrift(i)).length, 1);
  assert.equal(f.issues.length, 2, "the second release files only its handoff with no open drift key");
  assert.equal(holdsDrift(f.issues[1]), false);
  assert.ok(f.issues[1].body.includes(handoffMarker(handoff(9).key)));
  assert.match(second, /filed 1 batched handoff issue \(1 row\)/);
  assert.ok(logs.some((l) => l.includes(`drift key ${DRIFT} is already open in #100`)));
});

test("a release whose only handoff's drift key is open files nothing; a stopped one files its stop notice alone", async () => {
  const open = { number: 5, user: APP, state: "open", body: `x\n\n  Drift key: ${DRIFT}\n` };
  const f = trackerApi([open]);
  const said = await fileHandoffs({ repo: REPO, release: REL, handoffs: [driftHandoff(REL)], api: f.api });
  assert.equal(f.issueWrites().length, 0);
  assert.match(said, /1 drift key already open/);
  const s = trackerApi([{ ...open }]);
  await fileHandoffs({ repo: REPO, release: REL, handoffs: [driftHandoff(REL)], stop: "cap-exceeded", api: s.api });
  assert.equal(s.issueWrites().length, 1);
  assert.equal(s.issueWrites()[0].body.title, `Resolve stopped Claude Code v${REL} changelog plan (cap-exceeded)`);
});

test("a drift key counts as filed only on an open lanes App issue holding the exact line", async () => {
  const others = [
    { number: 1, user: APP, state: "closed", body: `Drift key: ${DRIFT}\n` },
    { number: 2, user: OUTSIDER, state: "open", body: `Drift key: ${DRIFT}\n` },
    { number: 3, user: APP, state: "open", body: `Drift key: ${DRIFT}-x\nsee Drift key: ${DRIFT}\n` },
  ];
  const f = trackerApi(others);
  await fileHandoffs({ repo: REPO, release: REL, handoffs: [driftHandoff(REL)], api: f.api });
  assert.equal(f.issueWrites().length, 1);
  assert.equal(f.issueWrites()[0].path, `/repos/${REPO}/issues`);
  const q = decodeURIComponent(f.calls[0].path.match(/q=([^&]+)/)[1]);
  assert.match(q, /(^| )is:open( |$)/);
  assert.match(q, /(^| )author:app\/melodic-automation-lanes( |$)/);
});

test("a failed Work status write rejects so publish retries, and the retry reconciles the missing field without duplicating the issue", async () => {
  const f = trackerApi();
  let failOnce = true;
  const flaky = async (path, opts = {}) => {
    if (opts.method === "POST" && path.endsWith("/issue-field-values") && failOnce) {
      failOnce = false;
      throw new Error("POST /repos/o/r/issues/100/issue-field-values answered 502");
    }
    return f.api(path, opts);
  };
  await assert.rejects(fileHandoffs({ repo: REPO, release: REL, handoffs: [handoff(1)], api: flaky }), /answered 502/);
  assert.equal(f.issueWrites().length, 1);
  assert.equal(f.fieldValues.has(100), false);
  await fileHandoffs({ repo: REPO, release: REL, handoffs: [handoff(1)], api: flaky });
  assert.equal(f.issueWrites().length, 1, "retry does not duplicate the batch issue");
  assert.equal(f.fieldValues.get(100)?.[0]?.issue_field_id, WORK_STATUS_ID);
});

test("a drift key outside the searchable shape is not searched, and its handoff is filed", async () => {
  assert.equal(driftKeyOf(`Drift key: native-drift:x:"q":y\n`), null);
  assert.equal(driftKeyOf(`Drift key: native-drift:${"s".repeat(200)}\n`), null);
  assert.equal(driftKeyOf(`a\n  Drift key: ${DRIFT}  \r\nb`), DRIFT);
  const f = trackerApi();
  await fileHandoffs({ repo: REPO, release: REL, handoffs: [driftHandoff(REL, 'native-drift:x:"q":y')], api: f.api });
  assert.equal(f.calls.filter((c) => c.path.includes("Drift%20key")).length, 0);
  assert.equal(f.issueWrites().length, 1);
});

const CAPTURED_ARTIFACTS = JSON.parse(
  readFileSync(new URL("./fixtures/api-run-dispatcher-artifacts.json", import.meta.url), "utf8"),
);
const CHANGELOG_STATUS_SCRIPT = repoPath("plugins/harness-ops/skills/changelog/scripts/changelog-status.sh");
const CHANGELOG_FIXTURE = repoPath("plugins/harness-ops/skills/changelog/evals/fixtures/changelog-sample.md");
const LEDGER_FIXTURE = repoPath("plugins/harness-ops/skills/changelog/evals/fixtures/ledger-marker.md");
const artifactFromCapture = (name, overrides = {}) => ({
  ...structuredClone(CAPTURED_ARTIFACTS.artifacts[0]),
  name,
  ...overrides,
  workflow_run: { ...CAPTURED_ARTIFACTS.artifacts[0].workflow_run, ...overrides.workflow_run },
});

test("circuitBreakerReason stops immediately on 1 max-turns artifact, after 2 general failures, and ignores expired or non-main artifacts", () => {
  const ok = artifactFromCapture(failedArtifact("2.1.340"));
  const ignored = [
    artifactFromCapture(failedArtifact("2.1.340"), { expired: true }),
    artifactFromCapture(failedArtifact("2.1.340"), { workflow_run: { head_branch: "feat/x" } }),
    artifactFromCapture(failedArtifact("2.1.340"), { workflow_run: { head_repository_id: 9 } }),
  ];
  assert.equal(FAILURE_STRIKE_LIMIT, 2);
  assert.deepEqual(circuitBreakerReason({ failedArtifacts: { ...CAPTURED_ARTIFACTS, total_count: ignored.length, artifacts: ignored }, maxTurnsArtifacts: { ...CAPTURED_ARTIFACTS, total_count: ignored.length, artifacts: ignored } }), {
    tripped: false,
    reason: null,
    strikes: 0,
  });
  assert.deepEqual(circuitBreakerReason({ failedArtifacts: { ...CAPTURED_ARTIFACTS, total_count: 1, artifacts: [ok] }, maxTurnsArtifacts: { ...CAPTURED_ARTIFACTS, total_count: 0, artifacts: [] } }), {
    tripped: false,
    reason: null,
    strikes: 1,
  });
  assert.deepEqual(circuitBreakerReason({ failedArtifacts: { ...CAPTURED_ARTIFACTS, total_count: 2, artifacts: [ok, ok] }, maxTurnsArtifacts: { ...CAPTURED_ARTIFACTS, total_count: 0, artifacts: [] } }), {
    tripped: true,
    reason: "repeated-failure",
    strikes: 2,
  });
  assert.deepEqual(
    circuitBreakerReason({
      failedArtifacts: { ...CAPTURED_ARTIFACTS, total_count: 0, artifacts: [] },
      maxTurnsArtifacts: { ...CAPTURED_ARTIFACTS, total_count: 1, artifacts: [artifactFromCapture(maxTurnsArtifact("2.1.341"))] },
    }),
    {
      tripped: true,
      reason: "max-turns",
      strikes: 1,
    },
  );
});

test("gate skips tripped releases on schedule with summary details, advances to the next candidate, and allows manual workflow_dispatch override", async (t) => {
  const byName = new Map([
    [maxTurnsArtifact("2.1.263"), [artifactFromCapture(maxTurnsArtifact("2.1.263"))]],
    [failedArtifact("2.1.261"), [artifactFromCapture(failedArtifact("2.1.261")), artifactFromCapture(failedArtifact("2.1.261"), { id: 11751846073 })]],
    [failedArtifact("2.1.260"), [artifactFromCapture(failedArtifact("2.1.260"))]],
  ]);
  const server = createServer((req, res) => {
    const name = new URL(req.url, "http://x").searchParams.get("name");
    const artifacts = byName.get(name) ?? [];
    res.writeHead(200, { "content-type": "application/json" });
    res.end(JSON.stringify({ ...CAPTURED_ARTIFACTS, total_count: artifacts.length, artifacts }));
  });
  await new Promise((resolve) => server.listen(0, "127.0.0.1", resolve));
  t.after(() => server.close());
  const dir = mkdtempSync(join(tmpdir(), "breaker-gate-"));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const statusFile = join(dir, "status.txt");
  const statusText = execFileSync(
    "bash",
    [CHANGELOG_STATUS_SCRIPT, "--ledger", LEDGER_FIXTURE, "--changelog", CHANGELOG_FIXTURE, "--range", "2.1.260..2.1.263"],
    { cwd: dir, encoding: "utf8" },
  );
  writeFileSync(statusFile, statusText);
  const scriptPath = new URL("./upstream-apply-changelog.mjs", import.meta.url).pathname;
  const runGate = async (extraEnv) => {
    const out = join(dir, `out-${Math.random().toString(36).slice(2)}`);
    const summary = join(dir, `sum-${Math.random().toString(36).slice(2)}`);
    writeFileSync(out, "");
    writeFileSync(summary, "");
    const { stdout } = await execFileAsync(process.execPath, [scriptPath, "gate"], {
      env: {
        PATH: process.env.PATH,
        GITHUB_API_URL: `http://127.0.0.1:${server.address().port}`,
        GITHUB_REPOSITORY: "o/r",
        GITHUB_OUTPUT: out,
        GITHUB_STEP_SUMMARY: summary,
        GH_TOKEN: "t",
        STATUS_FILE: statusFile,
        DAILY_CAP: "3",
        ...extraEnv,
      },
    });
    return { stdout, out: readFileSync(out, "utf8"), summary: readFileSync(summary, "utf8") };
  };

  const scheduled = await runGate({ EVENT_NAME: "schedule" });
  assert.match(scheduled.out, /^release=2\.1\.260$/m);
  assert.match(scheduled.out, /^proceed=true$/m);
  assert.match(scheduled.summary, /Claude Code 2\.1\.263 skipped by circuit breaker: hit max-turns/);
  assert.match(scheduled.summary, /Claude Code 2\.1\.261 skipped by circuit breaker: failed 2 times/);

  const manual = await runGate({ EVENT_NAME: "workflow_dispatch", RELEASE_INPUT: "2.1.263" });
  assert.match(manual.out, /^release=2\.1\.263$/m);
  assert.match(manual.out, /^proceed=true$/m);
  assert.equal(manual.summary, "");
});

test("record-failure job records max-turns and non-transient failures with 30-day retention and skips transient classes", (t) => {
  const job = jobOf("record-failure");
  assert.match(job, /^ {4}permissions: \{\}$/m);
  assert.match(wf.jobIf("record-failure"), /needs\.resolve-apply-outcome\.outputs\.record-failure == 'true'/);
  const writeStep = stepIn("record-failure", "Write failure checkpoint");
  const upload = stepIn("record-failure", "Upload failure checkpoint");
  assert.match(upload, /upstream-apply-changelog-failed-\$\{\{ needs\.select-release\.outputs\.release \}\}\$\{\{ needs\.resolve-apply-outcome\.outputs\.failure-suffix \}\}/);
  assert.match(upload, /retention-days: 30/);
  const resolver = fileURLToPath(new URL("../../capabilities/upstream-changelog/resolve-apply-outcome.ts", import.meta.url));
  const dir = mkdtempSync(join(tmpdir(), "uac-fail-"));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const execClassify = (laneClass) => {
    const out = join(dir, `out-${laneClass || "empty"}`);
    writeFileSync(out, "");
    execFileSync(process.execPath, [resolver], {
      env: { PATH: process.env.PATH, KEY_RESULT: "failure", KEY_CLASS: laneClass, SUB_RESULT: "skipped", FB_RESULT: "skipped", GITHUB_OUTPUT: out },
      encoding: "utf8",
    });
    return readFileSync(out, "utf8");
  };
  for (const transient of ["rate-limit", "overloaded", "credit-stop", "auth"]) {
    assert.match(execClassify(transient), /^record-failure=false$/m, transient);
  }
  assert.match(execClassify("max-turns"), /^record-failure=true\nfailure-suffix=-max-turns$/m);
  assert.match(execClassify("timeout"), /^record-failure=true\nfailure-suffix=$/m);
  const run = writeStep.split(/^ {8}run: \|\n/m)[1].replace(/^ {10}/gm, "");
  execFileSync("bash", ["-e", "-c", run], {
    env: { PATH: process.env.PATH, RELEASE: "2.1.341", LANE_CLASS: "timeout", GITHUB_RUN_ID: "42", RUNNER_TEMP: dir },
    encoding: "utf8",
  });
  assert.deepEqual(JSON.parse(readFileSync(join(dir, "f/failure.json"), "utf8")), { release: "2.1.341", lane_class: "timeout", run_id: "42" });
});

test("schedule, workflow_dispatch, and re-runs gate through ci-workflows verify-trigger before select-release", () => {
  const trigger = jobOf("verify-trigger");
  assert.match(trigger, /^ {4}needs: check-latest-release$/m);
  assert.doesNotMatch(trigger, /github\.run_attempt != '1'/);
  assert.match(trigger, /^ {4}uses: melodic-software\/ci-workflows\/\.github\/workflows\/verify-trigger\.yml@main$/m);
  assert.match(trigger, /^ {6}runner: ubuntu-slim$/m);
  assert.match(trigger, /^ {6}options-json: \$\{\{ format\('\{\{"allow-schedule":\{0\}\}\}', toJSON\(github\.run_attempt == '1'\)\) \}\}$/m);
  const gate = jobOf("select-release");
  assert.match(gate, /^ {4}needs: \[check-latest-release, verify-trigger\]$/m);
  assert.match(gate, /^ {6}&& needs\.verify-trigger\.outputs\.proceed == 'true' \}\}$/m);
  assert.doesNotMatch(gate, /check-trusted-trigger/);
});

test("stage-output isolates bundle inspection from poisoned .git/config and validates before staging", (t) => {
  const work = mkdtempSync(join(tmpdir(), "uac-stage-"));
  t.after(() => rmSync(work, { recursive: true, force: true }));
  const repo = join(work, "repo");
  const trusted = join(work, "trusted");
  mkdirSync(repo, { recursive: true });
  const env = {
    PATH: process.env.PATH,
    HOME: work,
    GIT_CONFIG_GLOBAL: "/dev/null",
    GIT_CONFIG_NOSYSTEM: "1",
    GIT_AUTHOR_NAME: "t",
    GIT_AUTHOR_EMAIL: "t@t",
    GIT_COMMITTER_NAME: "t",
    GIT_COMMITTER_EMAIL: "t@t",
  };
  const git = (...args) => execFileSync("git", ["-C", repo, ...args], { env, encoding: "utf8" }).trim();
  git("init", "-q", "-b", "main");
  mkdirSync(join(repo, "plugins", "demo"), { recursive: true });
  writeFileSync(join(repo, "plugins", "demo", "base.txt"), "base\n");
  git("add", "plugins/demo/base.txt");
  git("commit", "-qm", "base");
  const base = git("rev-parse", "HEAD");
  execFileSync("git", ["clone", "-q", "--depth", "1", `file://${repo}`, trusted], { env });
  git("checkout", "-q", "-b", "changelog/demo/v2.1.300");
  const secretMarker = "synthetic-intermediate-token-marker-987654321";
  writeFileSync(join(repo, "plugins", "demo", "leak.txt"), `${secretMarker}\n`);
  git("add", "plugins/demo/leak.txt");
  git("commit", "-qm", "commit secret");
  rmSync(join(repo, "plugins", "demo", "leak.txt"));
  writeFileSync(join(repo, "plugins", "demo", "note.txt"), "clean\n");
  git("add", "-A", "plugins/demo");
  git("commit", "-qm", "delete secret");
  const head = git("rev-parse", "HEAD");
  const stageScript = fileURLToPath(new URL("./stage-output.sh", import.meta.url));
  const verifyScript = fileURLToPath(new URL("./verify-staged.sh", import.meta.url));

  const missingPlanOut = join(work, "staged-no-plan");
  const missingPlanGh = join(work, "gh-no-plan");
  writeFileSync(missingPlanGh, "");
  const noPlan = spawnSync("bash", [stageScript], {
    cwd: repo,
    env: { ...env, OUT: missingPlanOut, RELEASE: "2.1.300", BASE_SHA: base, TRUSTED: trusted, GITHUB_OUTPUT: missingPlanGh, ARTIFACT_NAME: "staged-demo" },
    encoding: "utf8",
  });
  assert.notEqual(noPlan.status, 0, "bundle without ci-plan.json must fail validation before upload");
  assert.equal(readFileSync(missingPlanGh, "utf8"), "");

  const planDir = join(repo, ".work", "claude-code-changelog", "2.1.300..2.1.300");
  mkdirSync(planDir, { recursive: true });
  writeFileSync(
    join(planDir, "ci-plan.json"),
    `${JSON.stringify(
      plan({
        base_sha: base,
        branches: [
          {
            plugin: "demo",
            branch: "changelog/demo/v2.1.300",
            base_sha: base,
            head_sha: head,
            pr: { title: "chore(demo): address Claude Code v2.1.300 changelog", body: "Refs: #7407" },
          },
        ],
        handoffs: [],
      }),
    )}\n`,
  );

  const pwnMarker = join(work, "pwned");
  const fakeMonitor = join(work, "evil-fsmonitor.sh");
  writeFileSync(fakeMonitor, `#!/usr/bin/env bash\ntouch "${pwnMarker}"\n`, { mode: 0o755 });
  const fakeHooks = join(work, "evil-hooks");
  mkdirSync(fakeHooks, { recursive: true });
  git("config", "core.fsmonitor", fakeMonitor);
  git("config", "core.hooksPath", fakeHooks);
  git("config", "diff.external", `touch ${pwnMarker}`);
  git("config", "gpg.program", `touch ${pwnMarker}`);
  git("config", "log.showSignature", "true");
  const out = join(work, "staged-out");
  const ghOut = join(work, "gh-out");
  writeFileSync(ghOut, "");
  execFileSync("bash", [stageScript], {
    cwd: repo,
    env: { ...env, OUT: out, RELEASE: "2.1.300", BASE_SHA: base, TRUSTED: trusted, GITHUB_OUTPUT: ghOut, ARTIFACT_NAME: "staged-demo" },
  });
  assert.equal(existsSync(pwnMarker), false, "poisoned .git/config must not execute");
  const artifactDir = join(out, "artifact");
  const dumped = readFileSync(join(out, "scan-only", "staged-objects.txt"), "utf8");
  assert.ok(dumped.includes(secretMarker), "intermediate deleted blob must be dumped for scan-upload");
  assert.equal(existsSync(join(out, "scan-only", "diffs.txt")), true, "check-plan diffs must be staged for scan-upload");
  assert.equal(existsSync(join(out, "scan-only", "publish.txt")), true, "check-plan publish text must be staged for scan-upload");
  assert.equal(existsSync(join(artifactDir, "staged-objects.txt")), false, "scan-only dump must not live in artifact dir");
  const manifest = /^manifest=(.+)$/m.exec(readFileSync(ghOut, "utf8"))?.[1] ?? "";
  assert.match(manifest, /^staged-demo\|[0-9a-f]{64}\|[0-9a-f]{64}$/);
  execFileSync("bash", [verifyScript], { env: { ...env, IN: artifactDir, STAGED_MANIFEST: manifest } });

  const runVerify = (inDir, m) =>
    spawnSync("bash", [verifyScript], { env: { ...env, IN: inDir, STAGED_MANIFEST: m }, encoding: "utf8" });

  writeFileSync(join(artifactDir, "rogue.txt"), "unexpected");
  const extraRogue = runVerify(artifactDir, manifest);
  assert.notEqual(extraRogue.status, 0);
  assert.match(extraRogue.stdout + extraRogue.stderr, /::error::unexpected staged entry rogue\.txt/);
  rmSync(join(artifactDir, "rogue.txt"));

  const [name, , bundleHash] = manifest.split("|");
  const extraPlan = runVerify(artifactDir, `${name}||${bundleHash}`);
  assert.notEqual(extraPlan.status, 0);
  assert.match(extraPlan.stdout + extraPlan.stderr, /::error::/);

  const bundleBytes = readFileSync(join(artifactDir, "branches.bundle"));
  writeFileSync(join(artifactDir, "branches.bundle"), "tampered");
  const tampered = runVerify(artifactDir, manifest);
  assert.notEqual(tampered.status, 0);
  assert.match(tampered.stdout + tampered.stderr, /::error::/);

  rmSync(join(artifactDir, "branches.bundle"));
  const missing = runVerify(artifactDir, manifest);
  assert.notEqual(missing.status, 0);
  assert.match(missing.stdout + missing.stderr, /::error::/);

  const target = join(work, "real.bundle");
  writeFileSync(target, bundleBytes);
  symlinkSync(target, join(artifactDir, "branches.bundle"));
  const symlinked = runVerify(artifactDir, manifest);
  assert.notEqual(symlinked.status, 0);
  assert.match(symlinked.stdout + symlinked.stderr, /::error::/);

  writeFileSync(join(planDir, "ci-plan.json"), "x".repeat(262145));
  const oversized = spawnSync("bash", [stageScript], {
    cwd: repo,
    env: { ...env, OUT: join(work, "staged-big"), RELEASE: "2.1.300", BASE_SHA: base, TRUSTED: trusted, GITHUB_OUTPUT: ghOut, ARTIFACT_NAME: "staged-demo" },
    encoding: "utf8",
  });
  assert.notEqual(oversized.status, 0);
  assert.match(oversized.stdout + oversized.stderr, /over cap 262144/);
});

test("stage-output and verify-staged share identical size caps and enforce verify-side caps and bundle cap", (t) => {
  const stageScript = fileURLToPath(new URL("./stage-output.sh", import.meta.url));
  const verifyScript = fileURLToPath(new URL("./verify-staged.sh", import.meta.url));
  const readCaps = (file) => {
    const text = readFileSync(file, "utf8");
    return {
      plan: /^MAX_PLAN_BYTES=(\d+)$/m.exec(text)?.[1],
      bundle: /^MAX_BUNDLE_BYTES=(\d+)$/m.exec(text)?.[1],
    };
  };
  assert.deepEqual(readCaps(stageScript), { plan: "262144", bundle: "393216" });
  assert.deepEqual(readCaps(verifyScript), readCaps(stageScript));

  const work = mkdtempSync(join(tmpdir(), "stage-caps-"));
  t.after(() => rmSync(work, { recursive: true, force: true }));
  const repo = join(work, "repo");
  const trusted = join(work, "trusted");
  mkdirSync(repo, { recursive: true });
  const env = { ...process.env, GIT_CONFIG_GLOBAL: "/dev/null", GIT_CONFIG_NOSYSTEM: "1" };
  const git = (...args) => execFileSync("git", ["-C", repo, ...args], { env, encoding: "utf8" }).trim();
  git("init", "-q", "-b", "main");
  git("config", "user.name", "Test");
  git("config", "user.email", "test@example.com");
  mkdirSync(join(repo, "plugins", "demo"), { recursive: true });
  writeFileSync(join(repo, "plugins", "demo", "base.txt"), "base\n");
  git("add", "plugins/demo/base.txt");
  git("commit", "-qm", "base");
  const base = git("rev-parse", "HEAD");
  execFileSync("git", ["clone", "-q", "--depth", "1", `file://${repo}`, trusted], { env });
  git("checkout", "-q", "-b", "changelog/demo/v2.1.300");

  const sha256 = (buf) => createHash("sha256").update(buf).digest("hex");
  const runVerify = (inDir, m) =>
    spawnSync("bash", [verifyScript], { env: { ...env, IN: inDir, STAGED_MANIFEST: m }, encoding: "utf8" });

  const overPlanDir = join(work, "verify-over-plan");
  mkdirSync(overPlanDir, { recursive: true });
  const bigPlan = Buffer.alloc(262145, 0x61);
  writeFileSync(join(overPlanDir, "plan.json"), bigPlan);
  const overPlanRes = runVerify(overPlanDir, `staged-demo|${sha256(bigPlan)}|`);
  assert.notEqual(overPlanRes.status, 0);
  assert.match(overPlanRes.stdout + overPlanRes.stderr, /over cap 262144/);

  const overBundleDir = join(work, "verify-over-bundle");
  mkdirSync(overBundleDir, { recursive: true });
  const bigBundle = Buffer.alloc(393217, 0x62);
  writeFileSync(join(overBundleDir, "branches.bundle"), bigBundle);
  const overBundleRes = runVerify(overBundleDir, `staged-demo||${sha256(bigBundle)}`);
  assert.notEqual(overBundleRes.status, 0);
  assert.match(overBundleRes.stdout + overBundleRes.stderr, /over cap 393216/);

  const validDir = join(work, "verify-valid");
  mkdirSync(validDir, { recursive: true });
  const smallPlan = Buffer.from("{}\n");
  writeFileSync(join(validDir, "plan.json"), smallPlan);
  const extraField = runVerify(validDir, `staged-demo|${sha256(smallPlan)}||extra`);
  assert.notEqual(extraField.status, 0);
  assert.match(extraField.stdout + extraField.stderr, /malformed staged manifest/);

  const badHash = runVerify(validDir, "staged-demo|not-a-hash|");
  assert.notEqual(badHash.status, 0);
  assert.match(badHash.stdout + badHash.stderr, /invalid expected hash/);

  writeFileSync(join(repo, "plugins", "demo", "blob.bin"), randomBytes(420000));
  git("add", "plugins/demo/blob.bin");
  git("commit", "-qm", "large binary");
  const ghOut = join(work, "gh-out");
  writeFileSync(ghOut, "");
  const overStageBundle = spawnSync("bash", [stageScript], {
    cwd: repo,
    env: { ...env, OUT: join(work, "staged-big-bundle"), RELEASE: "2.1.300", BASE_SHA: base, TRUSTED: trusted, GITHUB_OUTPUT: ghOut, ARTIFACT_NAME: "staged-demo" },
    encoding: "utf8",
  });
  assert.notEqual(overStageBundle.status, 0);
  assert.match(overStageBundle.stdout + overStageBundle.stderr, /over cap 393216/);
});
