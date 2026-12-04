// test-scope: .github/actions/resolve-config/package.json
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { existsSync, readFileSync } from "node:fs";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import { parse, stringify } from "yaml";

import { OUTSIDE_ACTOR_LABEL } from "../../scripts/pr-merge/merge-holds.mjs";
import { decide } from "../../scripts/lib/lane-level.mjs";
import { checkPatchRules } from "./patch-rules.mjs";
import { statusBotSetters } from "./issue-status.mjs";
import { configFromBase, ownedBranchesFromBase, postMergeFromBase, refineDispatchActivitiesFromBase, testScopeFromBase } from "./resolve-config.mjs";
import { neededFacts, resolve, resolveGrant, resolveLimits } from "./resolve.mjs";
import { STANDARDS_FIXTURE } from "../../scripts/lib/trusted-actors.fixtures.mjs";

process.env.GIT_CONFIG_GLOBAL ??= "/dev/null";
process.env.GIT_CONFIG_NOSYSTEM = "1";

const read = (relative) =>
  readFileSync(new URL(relative, import.meta.url), "utf8");
const json = (relative) => JSON.parse(read(relative));
const CONFIG_PATH = "docs/conventions/pr-pipeline.yaml";
const EXAMPLE_PATH = "docs/conventions/pr-pipeline/examples/claude-code-plugins.yaml";
const FILES = {
  config: read(`../../../${CONFIG_PATH}`),
  schema: json("../../../docs/conventions/pr-pipeline/pr-pipeline.schema.json"),
  vocabulary: json(
    "../../scripts/lib/fixtures/standards/components/github-actions-conventions/vocabulary.json",
  ),
  laneRules: json("./lane-rules.json"),
  effectGrants: json("./effect-grants.json"),
  activityRules: json("./activity-rules.json"),
  trustedActors: json("../../scripts/lib/fixtures/standards/components/trusted-actors/trusted-actors.json"),
};
const FACTS = {
  event: "dispatch",
  changedPaths: ["docs/guide.md"],
  changedTargets: ["docs/guide.md"],
  labels: [],
  mergeable: "conflicting",
  draft: false,
  fieldValues: [
    { field: 15462270, option: 27053568 },
    { field: 48625720, option: 85127651 },
    { field: 48625721, option: 85127654 },
  ],
  fieldSetters: { 15462270: 153232337, 48625720: 153232337, 48625721: 153232337 },
};
const selected = (lane, activity, facts = {}) =>
  resolve(FILES, {
    lane,
    activity,
    configPath: CONFIG_PATH,
    basePath: ".base",
    facts: { ...FACTS, ...facts },
  }).selected;
const skipReason = (lane, activity, facts) => {
  const slot = selected(lane, activity, facts);
  assert.equal(slot.applies, false);
  return slot["skip-reason"];
};

const takesUnattended = (skill) => {
  const [plugin, name] = skill.split(":");
  const path = `../../../plugins/${plugin}/skills/${name}/SKILL.md`;
  assert.ok(existsSync(new URL(path, import.meta.url)), `${skill} has no SKILL.md at ${path}`);
  const frontmatter = read(path).split(/^---$/m)[1] ?? "";
  return /^argument-hint:.*--unattended/m.test(frontmatter);
};

test("live config: every lane call of a skill that takes --unattended passes it", () => {
  const configs = [
    [CONFIG_PATH, FILES.config],
    [EXAMPLE_PATH, read(`../../../${EXAMPLE_PATH}`)],
  ];
  const checked = [];
  for (const [path, text] of configs) {
    for (const [activity, spec] of Object.entries(parse(text).activities)) {
      if (spec.skill === undefined || !takesUnattended(spec.skill)) continue;
      checked.push(`${path}#${activity}`);
      const args = (spec.args ?? "").split(/\s+/);
      assert.ok(args.includes("--unattended"), `${path}: ${activity} calls ${spec.skill} with args "${spec.args ?? ""}", without --unattended`);
    }
  }
  for (const activity of [
    `${EXAMPLE_PATH}#resolve-conflicts`,
    `${EXAMPLE_PATH}#simplify`,
    `${EXAMPLE_PATH}#check-intent`,
  ]) {
    assert.ok(checked.includes(activity), `${activity} was not checked`);
  }
});

test("live config: every PR activity waits on security: outside-actor", () => {
  const config = parse(FILES.config);
  const prLanes = Object.entries(config.lanes).filter(([lane]) => lane.startsWith("pr-"));
  const slots = new Map();
  for (const [lane, { slots: laneSlots }] of prLanes) {
    for (const slot of laneSlots ?? []) slots.set(`${lane}/${slot.activity}`, { lane, activity: slot.activity, needs: slot.needs ?? [] });
  }
  const inLanes = new Set([...slots.values()].map(({ activity }) => activity));
  for (const [activity, spec] of Object.entries(config.activities)) {
    if ((spec.inputs ?? []).includes("pr")) assert.ok(inLanes.has(activity), `${activity} takes a pr input but sits in no pr-* lane`);
  }
  const mergeHoldReaders = new Set(["merge-pr", "enable-auto-merge"]);
  const lists = (activity) => (config.activities[activity]["applies-when"]?.["labels-absent"] ?? []).includes(OUTSIDE_ACTOR_LABEL);
  const gated = (lane, activity) => {
    const { needs } = slots.get(`${lane}/${activity}`);
    return lists(activity) || (config.activities[activity]["applies-when"] === undefined && needs.length > 0 && needs.every((need) => gated(lane, need)));
  };
  for (const { lane, activity } of slots.values()) {
    if (mergeHoldReaders.has(activity)) continue;
    assert.ok(gated(lane, activity), `${lane}/${activity} neither lists ${OUTSIDE_ACTOR_LABEL} in labels-absent nor runs only after activities that do`);
    if (!lists(activity)) continue;
    assert.equal(skipReason(lane, activity, { mergeable: "clean", labels: [OUTSIDE_ACTOR_LABEL] }), "awaiting-human", `${lane}/${activity}`);
  }
});

const ISSUE = {
  event: "field_added",
  labels: ["agent-ready"],
};

test("live config: intake's triage-issue resolves on a dispatch with no issue field facts, as the live run's resolve-config reads it", () => {
  assert.deepEqual(neededFacts(FILES, { lane: "intake-triage", activity: "triage-issue", configPath: CONFIG_PATH }), []);
  const slot = resolve(FILES, { lane: "intake-triage", activity: "triage-issue", configPath: CONFIG_PATH, basePath: ".base", facts: { event: "dispatch", labels: [] } }).selected;
  assert.equal(slot.applies, true);
  assert.equal(slot["issue-dimensions"], undefined, "the triage that sets the dimensions is not sized by them");
  assert.equal(slot["timeout-minutes"], undefined);
  const large = selected("intake-triage", "triage-issue", { fieldValues: [{ field: 15462270, option: 27053566 }, ...FACTS.fieldValues.slice(1)] });
  assert.equal(large.applies, true, "a Large issue is still triaged, never skipped for a split");
  assert.ok(neededFacts(FILES, { lane: "work-resolve-issue", activity: "resolve-issue", configPath: CONFIG_PATH }).includes("fieldValues"), "the issue lane still reads its dimensions");
});

test("live config: resolve-issue starts on agent-ready alone, whatever its work-class label", () => {
  for (const labels of [
    ["agent-ready"],
    ["agent-ready", "work-class: read-only"],
    ["agent-ready", "work-class: scoped"],
    ["agent-ready", "work-class: structural"],
  ]) {
    assert.equal(selected("work-resolve-issue", "resolve-issue", { ...ISSUE, labels }).applies, true, labels.join());
  }
});

test("live config: resolve-issue starts nothing for an issue carrying a hold label", () => {
  for (const hold of ["needs-human", "needs-owner-decision", "needs-reporter-info"]) {
    assert.equal(skipReason("work-resolve-issue", "resolve-issue", { ...ISSUE, labels: ["agent-ready", hold] }), "awaiting-human", hold);
  }
});

test("live config: resolve-issue starts nothing once agent-ready is gone from the issue", () => {
  assert.equal(skipReason("work-resolve-issue", "resolve-issue", { ...ISSUE, labels: [] }), "not-applicable");
  assert.equal(skipReason("work-resolve-issue", "resolve-issue", { ...ISSUE, labels: ["bug"] }), "not-applicable");
});

test("live config: resolve-issue starts on a Work status field event, with no label-time cutoff", () => {
  assert.equal(selected("work-resolve-issue", "resolve-issue", { ...ISSUE, labeledAt: "2026-10-14T19:21:58Z" }).applies, true);
});

test("live config: resolve-issue needs the Work status field event, not a label event", () => {
  for (const event of ["dispatch", "labeled"]) {
    assert.equal(skipReason("work-resolve-issue", "resolve-issue", { ...ISSUE, event }), "not-applicable", event);
  }
});

test("live config: resolve-issue runs the changelog fragment and changed-skills checks", () => {
  assert.deepEqual(selected("work-resolve-issue", "resolve-issue", ISSUE).checks, [
    "scripts/check-changelog-fragments.sh --check",
    "scripts/check-changed-skills.sh --merge-base",
  ]);
});

test("live config: resolve-issue self-checks its uncommitted work with check-affected", () => {
  const leaf = selected("work-resolve-issue", "resolve-issue", ISSUE);
  assert.deepEqual(leaf["self-checks"], ["scripts/check-affected.sh --uncommitted"]);
  assert.ok(!leaf.checks.includes("scripts/check-affected.sh --uncommitted"), leaf.checks.join(" | "));
});

const RUNS_CHECKOUT_CODE = [
  "scripts/run-test-file.sh",
  "plugins/skill-quality/scripts/check-skill.sh",
];
test("live config: resolve-issue may run the can't-fail scan, git mv or rm, the evals check, the shared-copy sync and the fragment writer, and no script that runs checkout code; no other activity lists verify-scripts", () => {
  const scripts = selected("work-resolve-issue", "resolve-issue", ISSUE)["verify-scripts"];
  assert.deepEqual(scripts, [
    "plugins/testing/skills/audit/scripts/cant-fail-scan.sh",
    "scripts/git-mv-rm.sh",
    "plugins/skill-quality/scripts/check-evals-quality.sh",
    "scripts/sync-shared-copies.sh",
    "scripts/new-changelog-fragment.sh",
  ]);
  for (const script of RUNS_CHECKOUT_CODE) assert.ok(!scripts.includes(script), script);
  const doc = parse(FILES.config);
  const others = Object.entries(doc.activities).filter(([name, a]) => name !== "resolve-issue" && a["verify-scripts"]);
  assert.deepEqual(others, []);
});

test("live config: resolve-issue reads any host; no other activity reads the web", () => {
  assert.deepEqual(selected("work-resolve-issue", "resolve-issue", ISSUE)["web-access"], { enabled: true, domains: "any" });
  const doc = parse(FILES.config);
  const others = Object.entries(doc.activities).filter(
    ([name, a]) => name !== "resolve-issue" && a["web-access"]?.enabled,
  );
  assert.deepEqual(others, []);
});

test("live config: resolve-issue tidies within the small single-area cutoffs with the named quality skills; no other activity tidies", () => {
  const tidy = selected("work-resolve-issue", "resolve-issue", ISSUE).tidy;
  assert.equal(tidy.entry, "code-tidying:tidy-diff");
  assert.deepEqual(tidy.passes, ["docs-hygiene:write-for-agents", "docs-hygiene:write-for-humans", "ai-slop:audit"]);
  assert.equal(tidy["turn-share"], 25);
  assert.deepEqual(
    { files: tidy.cutoffs["max-files"], lines: tidy.cutoffs["max-lines"], areas: tidy.cutoffs["max-areas"] },
    { files: 10, lines: 300, areas: 1 },
  );
  for (const path of [".github/", "scripts/", "docs/conventions/"]) assert.ok(tidy.cutoffs["shared-paths"].includes(path), path);
  const doc = parse(FILES.config);
  assert.deepEqual(
    Object.keys(doc.activities).filter((name) => name !== "resolve-issue" && doc.activities[name].tidy),
    [],
  );
});

test("live config: resolve-issue holds no write token; apply-issue-patch may only write its branch; report-outcome may only write PRs and issues", () => {
  const grant = (activity) =>
    resolveGrant(FILES, { lane: "work-resolve-issue", activity, configPath: CONFIG_PATH });
  assert.deepEqual(grant("resolve-issue"), {
    effect: "read",
    grant: { contents: "read", "pull-requests": "read", issues: "read" },
  });
  assert.deepEqual(grant("apply-issue-patch"), {
    effect: "mutate-branch",
    grant: { contents: "write", "pull-requests": "read", issues: "read" },
  });
  assert.deepEqual(grant("report-outcome"), {
    effect: "publish-artifact",
    grant: { contents: "read", "pull-requests": "write", issues: "write" },
  });
});

test("live config: resolve-issue with a write effect is refused", () => {
  const writes = FILES.config
    .replace(
      "effect: read\n    applied-by:\n      patch: apply-issue-patch\n      work-outcome: report-outcome\n",
      "effect: mutate-branch\n",
    )
    .replace(/^    tidy:\n(?: {6}.*\n)+/m, "");
  assert.notEqual(writes, FILES.config);
  assert.throws(
    () => resolve({ ...FILES, config: writes }, { lane: "work-resolve-issue", activity: "resolve-issue", configPath: CONFIG_PATH, basePath: ".base", facts: { ...FACTS, ...ISSUE } }),
    (error) => error.code === "invalid-config",
  );
});

const FLOOR_ROW = '      - glob: ".github/actions/check-trusted-trigger/**"\n        class: trust\n';
for (const [name, row] of Object.entries({
  "a plain string": '      - ".github/actions/check-trusted-trigger/**"\n',
  "author-lift on a trust row": `${FLOOR_ROW}        author-lift: false\n`,
  "a misspelled field": `${FLOOR_ROW}        author_lift: false\n`,
})) {
  test(`live config: a floor-paths row with ${name} is refused`, () => {
    assert.ok(FILES.config.includes(FLOOR_ROW));
    assert.throws(
      () => resolve({ ...FILES, config: FILES.config.replace(FLOOR_ROW, row) }, { lane: "work-resolve-issue", activity: "resolve-issue", configPath: CONFIG_PATH, basePath: ".base", facts: { ...FACTS, ...ISSUE } }),
      /fails the schema/,
    );
  });
}

test("live config: work-resolve-issue runs resolve-issue, then apply-issue-patch, then report-outcome", () => {
  const { lane } = resolve(FILES, {
    lane: "work-resolve-issue",
    activity: "resolve-issue",
    configPath: CONFIG_PATH,
    basePath: ".base",
    facts: { ...FACTS, ...ISSUE },
  });
  assert.deepEqual(
    lane.slots.map((slot) => [slot.activity ?? slot.name, slot.needs ?? []]),
    [
      ["resolve-issue", []],
      ["apply-issue-patch", ["resolve-issue"]],
      ["report-outcome", ["resolve-issue", "apply-issue-patch"]],
    ],
  );
});

test("live config: apply-issue-patch runs apply-patch.mjs and holds on the issue's holds and a missing agent-ready", () => {
  const slot = selected("work-resolve-issue", "apply-issue-patch", ISSUE);
  assert.equal(slot.applies, true);
  assert.equal(slot.script, ".github/scripts/apply-patch/apply-patch.mjs");
  assert.equal(slot.prepare, "apply-patch");
  assert.deepEqual(slot.needs, ["resolve-issue"]);
  const { activities } = parse(FILES.config);
  const holds = activities["resolve-issue"]["applies-when"]["labels-absent"];
  const applyHolds = new Set(activities["apply-issue-patch"]["applies-when"]["labels-absent"]);
  assert.ok(holds.length > 0);
  assert.ok(holds.includes("attended"), "resolve-issue holds on attended");
  assert.deepEqual(holds.filter((hold) => !applyHolds.has(hold)), [], "apply-issue-patch's labels-absent covers resolve-issue's");
  assert.deepEqual(activities["apply-issue-patch"]["applies-when"].labels, activities["resolve-issue"]["applies-when"].labels);
  for (const hold of applyHolds) {
    assert.equal(skipReason("work-resolve-issue", "apply-issue-patch", { ...ISSUE, labels: ["agent-ready", hold] }), "awaiting-human", hold);
  }
  assert.equal(skipReason("work-resolve-issue", "apply-issue-patch", { ...ISSUE, labels: [] }), "not-applicable");
});

test("live config: label-unblocked may only write issues", () => {
  for (const activity of ["label-unblocked"]) {
    assert.deepEqual(resolveGrant(FILES, { lane: "work-unblock", activity, configPath: CONFIG_PATH }), {
      effect: "mutate-tracker",
      grant: { contents: "read", "pull-requests": "read", issues: "write" },
    }, activity);
  }
});

test("live config: upstream-apply-changelog pushes with contents write only and publishes without it", () => {
  const grant = (activity) => resolveGrant(FILES, { lane: "upstream-apply-changelog", activity, configPath: CONFIG_PATH });
  for (const activity of ["apply-changelog-branches", "push-native-baseline-branch"]) {
    assert.deepEqual(grant(activity), {
      effect: "mutate-branch",
      grant: { contents: "write", "pull-requests": "read", issues: "read" },
    }, activity);
  }
  for (const activity of ["publish-changelog-intake", "publish-native-baseline-pr"]) {
    assert.deepEqual(grant(activity), {
      effect: "publish-artifact",
      grant: { contents: "read", "pull-requests": "write", issues: "write" },
    }, activity);
  }
});

test("live config: the skill-edit lane pushes with contents write only, publishes without it, and may not merge or label (AL-Q11)", () => {
  const grant = (activity) => resolveGrant(FILES, { lane: "maintenance-measure-skill-edit", activity, configPath: CONFIG_PATH });
  assert.deepEqual(grant("apply-skill-edit-branch"), {
    effect: "mutate-branch",
    grant: { contents: "write", "pull-requests": "read", issues: "read" },
  });
  assert.deepEqual(grant("publish-skill-edit-pr"), {
    effect: "publish-artifact",
    grant: { contents: "read", "pull-requests": "write", issues: "write" },
  });
  const rules = JSON.parse(readFileSync(new URL("./lane-rules.json", import.meta.url), "utf8"))["maintenance-measure-skill-edit"];
  assert.deepEqual(rules["forbidden-effects"], ["mutate-tracker", "merge"]);
  assert.match(rules.never, /chore\/hill-climb-<plugin>-<skill>-<run id>/);
});

test("live config: the code-tidying upkeep lane pushes with contents write only and publishes without it", () => {
  const grant = (activity) => resolveGrant(FILES, { lane: "maintenance-tidy-code-upkeep", activity, configPath: CONFIG_PATH });
  assert.deepEqual(grant("apply-upkeep-branches"), {
    effect: "mutate-branch",
    grant: { contents: "write", "pull-requests": "read", issues: "read" },
  });
  assert.deepEqual(grant("publish-upkeep-prs"), {
    effect: "publish-artifact",
    grant: { contents: "read", "pull-requests": "write", issues: "write" },
  });
});

const PLAN_CONFIG = configFromBase({ BASE_PATH: fileURLToPath(new URL("../../..", import.meta.url)), STANDARDS_DIR: STANDARDS_FIXTURE });

test("live config: no activity sets permission-mode", () => {
  const { activities } = parse(FILES.config);
  assert.deepEqual(Object.keys(activities).filter((name) => Object.hasOwn(activities[name], "permission-mode")), []);
});

test("live config: only resolve-issue and triage-issue set applied-by, each to its own appliers", () => {
  const { activities } = parse(FILES.config);
  assert.deepEqual(
    Object.entries(activities)
      .filter(([, activity]) => Object.hasOwn(activity, "applied-by"))
      .map(([name, activity]) => [name, activity["applied-by"]]),
    [
      ["resolve-issue", { patch: "apply-issue-patch", "work-outcome": "report-outcome" }],
      ["triage-issue", { "triage-verdict": "post-triage" }],
    ],
  );
  assert.equal(selected("work-resolve-issue", "resolve-issue", ISSUE).effect, "read");
  assert.equal(selected("intake-triage", "triage-issue", ISSUE).effect, "read");
});

test("live config: the shipped patch rules pass against the live activities", () => {
  const rules = json("./patch-rules.json");
  assert.equal(checkPatchRules(rules, json("./patch-rules.schema.json"), parse(FILES.config).activities), rules);
});

test("live config: no live slot resolves an actions permission", () => {
  const doc = parse(FILES.config);
  for (const lane of Object.keys(doc.lanes)) {
    const { lane: resolved } = resolve(FILES, { lane, configPath: CONFIG_PATH, basePath: ".base", facts: FACTS });
    for (const slot of resolved.slots) {
      assert.equal(slot.grant.actions, undefined, `${lane}/${slot.name}`);
    }
  }
});

test("live config: only work-unblock's publish-lane-level resolves Variables write, with every other scope read", () => {
  const doc = parse(FILES.config);
  const holders = [];
  for (const lane of Object.keys(doc.lanes)) {
    const { lane: resolved } = resolve(FILES, { lane, configPath: CONFIG_PATH, basePath: ".base", facts: FACTS });
    for (const slot of resolved.slots) {
      if (slot.grant["actions-variables"] !== undefined) holders.push(`${lane}/${slot.name}`);
    }
  }
  assert.deepEqual(holders, ["work-unblock/publish-lane-level"]);
  assert.deepEqual(resolveGrant(FILES, { lane: "work-unblock", activity: "publish-lane-level", configPath: CONFIG_PATH }), {
    effect: "mutate-variable",
    grant: { contents: "read", "pull-requests": "read", issues: "read", "actions-variables": "write" },
  });
});

test("live config: merge config's re-fire step skips the release branch release-publish-plugins.yml rebuilds", () => {
  const { merge } = resolve(FILES, { lane: "work-resolve-issue", activity: "resolve-issue", configPath: CONFIG_PATH, basePath: ".base", facts: { ...FACTS, ...ISSUE } });
  assert.ok(merge["refire-skip-branches"].includes("release/plugins"), JSON.stringify(merge["refire-skip-branches"]));
});

test("live config: fix-ci reads the owned branches, the release branch among them, from the base", () => {
  const branches = ownedBranchesFromBase({ BASE_PATH: fileURLToPath(new URL("../../..", import.meta.url)), STANDARDS_DIR: STANDARDS_FIXTURE });
  assert.ok(branches.includes("release/plugins"), JSON.stringify(branches));
});

test("live config: the refine job dispatches no configured activity", () => {
  assert.deepEqual(refineDispatchActivitiesFromBase({ BASE_PATH: fileURLToPath(new URL("../../..", import.meta.url)), STANDARDS_DIR: STANDARDS_FIXTURE }), []);
});

test("live config: post-merge records the owner login's agent merges on the owner-agent path, record only", () => {
  const { paths, agentIdentity } = postMergeFromBase({ BASE_PATH: fileURLToPath(new URL("../../..", import.meta.url)), STANDARDS_DIR: STANDARDS_FIXTURE });
  assert.deepEqual(paths, { "owner-agent": { mode: "record", enqueuers: ["kyle-sexton"] } });
  assert.equal(agentIdentity, "melodic-automation-lanes[bot]");
});

test("live config: models.issue-status bot-setters are github-actions[bot] and the listed melodic- Apps but the lanes App", () => {
  assert.equal(Object.hasOwn(parse(FILES.config).models["issue-status"], "bot-setters"), false);
  const setters = statusBotSetters(FILES.trustedActors);
  const melodic = FILES.trustedActors.actors
    .filter((actor) => actor.kind === "bot" && actor.login.startsWith("melodic-") && actor.login !== "melodic-automation-lanes[bot]")
    .map(({ id, login }) => ({ id, login }));
  assert.ok(melodic.length > 0);
  assert.deepEqual(setters, [{ id: 41898282, login: "github-actions[bot]" }, ...melodic]);
  for (const login of ["claude[bot]", "cursor[bot]", "cursoragent", "dependabot[bot]", "melodic-automation-lanes[bot]"]) {
    assert.equal(setters.some((entry) => entry.login === login), false, login);
  }
});

test("live config: models.issue-status field-events-since loads as the S2a cutover time", () => {
  assert.equal(PLAN_CONFIG.models["issue-status"]["field-events-since"], "2026-11-07T09:45:00Z");
});

test("live config: decide() on the resolved limits steps a quiet busy lane from 3 to 4 after two clean windows", () => {
  const limits = resolveLimits(FILES, { configPath: CONFIG_PATH });
  const window = (at) => ({ at, pools: { "lanes-app": { used: 100, limit: 5000 } }, signals: [] });
  const demand = { waiting: 5, running: 3 };
  const first = decide(null, window(1794340800), demand, limits);
  assert.deepEqual(first, { level: 3, streak: 1, holdUntil: 0, reason: "streak" }, "the first clean busy window counts, not missing-data");
  assert.deepEqual(decide(first, window(1794344400), demand, limits), { level: 4, streak: 0, holdUntil: 0, reason: "step-up" });
});

test("the live pr-pipeline.yaml stays inside the merge lane's YAML subset", () => {
  const awk = fileURLToPath(new URL("../../../plugins/source-control/lib/yaml-subset.awk", import.meta.url));
  const config = fileURLToPath(new URL("../../../docs/conventions/pr-pipeline.yaml", import.meta.url));
  const errors = execFileSync("awk", ["-f", awk, config], { encoding: "utf8" })
    .split("\n")
    .filter((line) => line.startsWith("error\t"));
  assert.deepEqual(errors, []);
});

test("live config: test-scope.apply is off", () => {
  assert.deepEqual(testScopeFromBase({ BASE_PATH: fileURLToPath(new URL("../../..", import.meta.url)), STANDARDS_DIR: STANDARDS_FIXTURE }), { apply: false });
});

test("live config: every activity but the two runner-written reporters reads its input as untrusted", () => {
  const doc = parse(FILES.config);
  const trusted = Object.entries(doc.activities).filter(([, a]) => a["reads-untrusted"] !== true).map(([name]) => name);
  assert.deepEqual(trusted.sort(), ["publish-lane-level", "report-outcome"]);
});

test("live config: resolve-issue and apply-issue-patch wait on security: outside-actor", () => {
  const doc = parse(FILES.config);
  for (const activity of ["resolve-issue", "apply-issue-patch"]) {
    assert.ok(doc.activities[activity]["applies-when"]["labels-absent"].includes(OUTSIDE_ACTOR_LABEL), activity);
    assert.equal(skipReason("work-resolve-issue", activity, { ...ISSUE, labels: ["agent-ready", OUTSIDE_ACTOR_LABEL] }), "awaiting-human", activity);
  }
});

test("live config: the App, reviewer and action-owner allowlists hold exactly the trusted ids and owners", () => {
  const doc = parse(FILES.config);
  assert.deepEqual(doc.adoption["spec-from-body-apps"], [337859524, 300666570]);
  assert.deepEqual(doc.adoption["self-merging-apps"], [337859524]);
  assert.deepEqual(doc["review-threads"]["reviewer-ids"], [199175422, 62310815]);
  assert.deepEqual(doc.merge.dependabot["trusted-action-owners"], [
    "actions", "anthropics", "aws-actions", "azure", "docker", "github", "google", "google-github-actions", "hashicorp", "melodic-software", "microsoft", "openai",
  ]);
});

test("live config: a lane restarts after a turn cap at most once", () => {
  assert.ok(parse(FILES.config).limits["turn-cap-restarts"] <= 1);
});
