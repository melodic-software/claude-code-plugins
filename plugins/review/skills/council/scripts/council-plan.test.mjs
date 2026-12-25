import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdirSync, mkdtempSync, readFileSync, rmSync, symlinkSync, writeFileSync } from "node:fs";
import { homedir, tmpdir } from "node:os";
import { dirname, join, parse as parsePath } from "node:path";
import { after, describe, test } from "node:test";
import { fileURLToPath } from "node:url";

import { parse } from "#plugins/review/lib/yaml-subset.mjs";

import {
  DEFAULTS,
  globToRegExp,
  memberResult,
  resolveConfig,
  selectPanel,
} from "./council-plan.mjs";

process.env.GIT_CONFIG_GLOBAL ??= "/dev/null";
process.env.GIT_CONFIG_NOSYSTEM = "1";
for (const key of ["GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE", "GIT_COMMON_DIR"])
  delete process.env[key];

const HERE = dirname(fileURLToPath(import.meta.url));
const SCRIPT = join(HERE, "council-plan.mjs");
const TMP = mkdtempSync(join(tmpdir(), "council-plan-"));
after(() => rmSync(TMP, { recursive: true, force: true }));

let n = 0;
function repo(yaml) {
  const root = join(TMP, `r${n++}`);
  mkdirSync(join(root, "docs", "conventions"), { recursive: true });
  if (yaml !== undefined) writeFileSync(join(root, "docs", "conventions", "review.yaml"), yaml);
  return root;
}
function userFile(obj) {
  const f = join(TMP, `u${n++}.json`);
  writeFileSync(f, JSON.stringify(obj));
  return f;
}
const git = (root, ...args) =>
  spawnSync(
    "git",
    [
      "-C",
      root,
      "-c",
      "user.name=t",
      "-c",
      "user.email=t@example.invalid",
      "-c",
      "commit.gpgsign=false",
      ...args,
    ],
    { encoding: "utf8" },
  );

const base = {
  changed: ["src/a.js"],
  tier: "medium",
  tierReason: "4 files",
  risk: "unrated",
  riskReason: "no PR",
  round: 1,
  dirty: false,
  claudeVersion: "2.1.319",
};
const configWith = (members, extra = {}) => ({
  lanes: { value: "off", layer: "default" },
  max_rounds: { value: 1, layer: "default" },
  scores: { value: "off", layer: "default" },
  members: { value: members, layer: "test" },
  panel: { value: extra.panel ?? null, layer: "test" },
  rules: { value: extra.rules ?? [], layer: "test" },
});
const memberOf = (out, id) => out.members.find((m) => m.id === id);
const statusOf = (out, id) => memberOf(out, id).status;
const effortOf = (out, id) => memberOf(out, id).effort;

describe("config", () => {
  test("no config at all: three opus members, one round, scores off, lanes off", () => {
    const out = resolveConfig({ root: repo() });
    assert.deepEqual(out.members, { value: DEFAULTS.council_members, layer: "default" });
    assert.deepEqual(Object.keys(out.members.value), ["correctness", "design", "adversarial"]);
    assert.ok(
      Object.values(out.members.value).every((m) => m.provider === "claude" && m.model === "opus"),
    );
    assert.equal(out.max_rounds.value, 1);
    assert.equal(out.scores.value, "off");
    assert.equal(out.lanes.value, "off");
    assert.equal(out.panel.value, null);
    assert.deepEqual(out.rules.value, []);
    assert.equal(out.needs_risk, false);
    assert.deepEqual(out.problems, []);
  });

  test("$HOME and each folder above it, up to the filesystem root, hold no repository layer", () => {
    for (const root of [homedir(), dirname(homedir()), parsePath(homedir()).root]) {
      assert.match(resolveConfig({ root }).read_at, /is \$HOME or an ancestor of it/, root);
    }
  });

  test("the repository file wins over the user option per key", () => {
    const root = repo("council_max_rounds: 3\n");
    const out = resolveConfig({
      root,
      userFile: userFile({ council_max_rounds: 2, council_scores: "on" }),
    });
    assert.deepEqual(out.max_rounds, { value: 3, layer: "docs/conventions/review.yaml" });
    assert.deepEqual(out.scores, { value: "on", layer: "userConfig" });
  });

  test("config/review.yaml takes precedence over docs/conventions/review.yaml in working tree and at a ref", () => {
    const root = repo("council_max_rounds: 2\n");
    mkdirSync(join(root, "config"), { recursive: true });
    writeFileSync(join(root, "config", "review.yaml"), "council_max_rounds: 3\n");
    const wt = resolveConfig({ root });
    assert.deepEqual(wt.max_rounds, { value: 3, layer: "config/review.yaml" });
    git(root, "init", "-q");
    git(root, "add", "-A");
    git(root, "commit", "-q", "-m", "both");
    const atRef = resolveConfig({ root, ref: "HEAD" });
    assert.deepEqual(atRef.max_rounds, { value: 3, layer: "config/review.yaml" });
  });

  test("a flow map in review.yaml is refused and the repository layer dropped", () => {
    const out = resolveConfig({ root: repo("council_members: {a: {provider: claude}}\n") });
    assert.equal(out.members.layer, "default");
    assert.match(out.problems.join("\n"), /flow mapping/);
  });

  test("a symlinked review.yaml, or one reached through a linked directory, drops the repository layer", () => {
    const target = join(TMP, `t${n++}.yaml`);
    writeFileSync(target, "council_lanes: on\n");
    const linked = repo();
    symlinkSync(target, join(linked, "docs", "conventions", "review.yaml"));
    const out = resolveConfig({ root: linked });
    assert.equal(out.lanes.layer, "default");
    assert.match(out.problems.join("\n"), /not a regular file/);
    const dirTarget = join(TMP, `d${n++}`);
    mkdirSync(dirTarget);
    writeFileSync(join(dirTarget, "review.yaml"), "council_lanes: on\n");
    const viaDir = join(TMP, `r${n++}`);
    mkdirSync(join(viaDir, "docs"), { recursive: true });
    symlinkSync(dirTarget, join(viaDir, "docs", "conventions"));
    assert.equal(resolveConfig({ root: viaDir }).lanes.layer, "default");
  });

  test("a committed symlink at the ref drops the repository layer", () => {
    const root = repo();
    git(root, "init", "-q");
    writeFileSync(join(root, "elsewhere.yaml"), "council_lanes: on\n");
    symlinkSync("../../elsewhere.yaml", join(root, "docs", "conventions", "review.yaml"));
    git(root, "add", "-A");
    git(root, "commit", "-q", "-m", "link");
    const out = resolveConfig({ root, ref: "HEAD" });
    assert.equal(out.lanes.layer, "default");
    assert.match(out.problems.join("\n"), /not a regular file/);
  });

  test("a member model outside the safe characters fails the schema", () => {
    const out = resolveConfig({
      root: repo('council_members:\n  x:\n    provider: codex\n    model: "a$(id)"\n'),
    });
    assert.equal(out.members.layer, "default");
  });

  test("a user council_max_rounds written as a whole-number string is read as a number", () => {
    const out = resolveConfig({ root: repo(), userFile: userFile({ council_max_rounds: "2" }) });
    assert.deepEqual(out.max_rounds, { value: 2, layer: "userConfig" });
    const bad = resolveConfig({ root: repo(), userFile: userFile({ council_max_rounds: "2.5" }) });
    assert.equal(bad.max_rounds.layer, "default");
  });

  test("invalid user JSON is dropped for its key only", () => {
    const out = resolveConfig({
      root: repo(),
      userFile: userFile({ council_members: "{not json", council_scores: "on" }),
    });
    assert.equal(out.members.layer, "default");
    assert.equal(out.scores.value, "on");
    assert.match(out.problems.join("\n"), /council_members: not JSON/);
  });

  test("user JSON holding quotes and backticks in a glob survives", () => {
    const rules = [{ name: "odd", when: { paths: ['docs/"q"/`b`/**'] }, members: ["correctness"] }];
    const out = resolveConfig({
      root: repo(),
      userFile: userFile({ council_rules: JSON.stringify(rules) }),
    });
    assert.deepEqual(out.rules.value, rules);
    assert.equal(out.rules.layer, "userConfig");
  });

  test("a user council_lanes is ignored: the switch is repository-only", () => {
    const out = resolveConfig({ root: repo(), userFile: userFile({ council_lanes: "on" }) });
    assert.equal(out.lanes.value, "off");
    assert.match(out.problems.join("\n"), /repository-only/);
  });

  test("a schema-invalid value drops that layer for that key and keeps the others", () => {
    const out = resolveConfig({ root: repo("council_scores: maybe\ncouncil_max_rounds: 2\n") });
    assert.equal(out.scores.layer, "default");
    assert.equal(out.max_rounds.value, 2);
  });

  test("an unknown catalog id in the panel drops the panel for that layer with its reason", () => {
    const out = resolveConfig({ root: repo("council_panel: [ghost]\n") });
    assert.deepEqual(out.panel, { value: null, layer: "default" });
    assert.deepEqual(out.problems, [
      "docs/conventions/review.yaml: council_panel: names ghost, not in the winning council_members (default); layer dropped",
    ]);
  });

  test("an unknown catalog id in a rule drops the rules for that layer", () => {
    const yaml =
      "council_rules:\n  - name: r\n    when:\n      size: [large]\n    members: [ghost]\n";
    const out = resolveConfig({ root: repo(yaml) });
    assert.deepEqual(out.rules.value, []);
    assert.match(out.problems.join("\n"), /ghost/);
  });

  test("a rule with a risk term sets needs_risk", () => {
    const yaml =
      "council_rules:\n  - name: r\n    when:\n      risk: HIGH\n    members: [correctness]\n";
    assert.equal(resolveConfig({ root: repo(yaml) }).needs_risk, true);
  });

  test("ref read: council keys come from the ref's committed copy, not the working tree", () => {
    const root = repo("council_max_rounds: 2\n");
    git(root, "init", "-q");
    git(root, "add", "-A");
    git(root, "commit", "-q", "-m", "base");
    writeFileSync(
      join(root, "docs", "conventions", "review.yaml"),
      "council_max_rounds: 5\ncouncil_lanes: on\n",
    );
    const out = resolveConfig({ root, ref: "HEAD" });
    assert.equal(out.max_rounds.value, 2);
    assert.equal(out.lanes.value, "off");
    assert.match(out.read_at, /^HEAD \([0-9a-f]{40}\)$/);
  });

  test("a missing ref reads no repository layer and says why", () => {
    const root = repo("council_max_rounds: 2\n");
    git(root, "init", "-q");
    const out = resolveConfig({ root, ref: "origin/main" });
    assert.equal(out.max_rounds.layer, "default");
    assert.match(out.read_at, /does not exist/);
  });

  test("a ref with characters outside the allowed set is refused", () => {
    const out = resolveConfig({ root: repo("council_max_rounds: 2\n"), ref: "a..b" });
    assert.equal(out.max_rounds.layer, "default");
  });
});

describe("select", () => {
  const two = {
    correctness: { provider: "claude", model: "opus", brief: "correctness" },
    design: { provider: "claude", model: "opus", brief: "design" },
  };

  test("no rule matching: the panel runs", () => {
    const out = selectPanel({ ...base, config: configWith(two, { panel: ["design"] }) });
    assert.equal(out.rule, "fallback");
    assert.deepEqual(
      out.members.map((m) => m.id),
      ["design"],
    );
  });

  test("no rule and no panel: every catalog member runs", () => {
    const out = selectPanel({ ...base, config: configWith(two) });
    assert.deepEqual(
      out.members.map((m) => m.id),
      ["correctness", "design"],
    );
    assert.equal(out.planned, 2);
  });

  test("the first matching rule wins", () => {
    const rules = [
      { name: "first", when: { paths: ["src/**"] }, members: ["correctness"] },
      { name: "second", when: { paths: ["src/**"] }, members: ["design"] },
    ];
    const out = selectPanel({ ...base, config: configWith(two, { rules }) });
    assert.equal(out.rule, "first");
    assert.deepEqual(
      out.members.map((m) => m.id),
      ["correctness"],
    );
  });

  test("every term must match", () => {
    const rules = [
      { name: "both", when: { paths: ["src/**"], size: ["large"] }, members: ["correctness"] },
    ];
    assert.equal(selectPanel({ ...base, config: configWith(two, { rules }) }).rule, "fallback");
    assert.equal(
      selectPanel({ ...base, tier: "large", config: configWith(two, { rules }) }).rule,
      "both",
    );
  });

  test("a risk rule never matches an unrated head, and the report says why", () => {
    const rules = [{ name: "risky", when: { risk: "LOW" }, members: ["correctness"] }];
    const out = selectPanel({ ...base, config: configWith(two, { rules }) });
    assert.equal(out.rule, "fallback");
    assert.equal(out.risk, "unrated (no PR)");
    assert.equal(
      selectPanel({ ...base, risk: "HIGH", config: configWith(two, { rules }) }).rule,
      "risky",
    );
    assert.equal(
      selectPanel({
        ...base,
        risk: "HIGH",
        config: configWith(two, { rules: [{ ...rules[0], when: { risk: "CRITICAL" } }] }),
      }).rule,
      "fallback",
    );
  });

  test("globs: ** crosses directories, * stays in one segment", () => {
    assert.ok(globToRegExp("plugins/*/hooks/**").test("plugins/a/hooks/x/y.sh"));
    assert.ok(!globToRegExp("plugins/*/hooks/**").test("plugins/a/b/hooks/x.sh"));
    assert.ok(globToRegExp("**/*.md").test("README.md"));
    assert.ok(!globToRegExp("src/*.js").test("src/a/b.js"));
  });

  test("inherit and a full claude model id are skipped, never replaced", () => {
    const out = selectPanel({
      ...base,
      config: configWith({
        a: { provider: "claude", model: "inherit" },
        b: { provider: "claude", model: "claude-opus-5-5" },
      }),
    });
    assert.match(statusOf(out, "a"), /^skipped \(claude members take a model alias/);
    assert.match(statusOf(out, "b"), /^skipped \(claude members take a model alias/);
    assert.equal(out.planned, 0);
  });

  test("claude/flagship resolves to fable and is frontier", () => {
    const out = selectPanel({
      ...base,
      config: configWith({
        top: { provider: "claude", model: "claude/flagship", brief: "correctness" },
      }),
    });
    assert.equal(out.members[0].model, "fable");
    assert.equal(out.members[0].frontier, true);
    assert.equal(out.members[0].status, "planned");
  });

  test("the fan-out guard: every non-frontier claude member carries a named non-frontier model; haiku and launch-only best are skipped", () => {
    const out = selectPanel({
      ...base,
      config: configWith({
        a: { provider: "claude" },
        b: { provider: "claude", model: "sonnet" },
        c: { provider: "claude", model: "fable" },
        d: { provider: "claude", model: "haiku" },
        e: { provider: "claude", model: "best" },
      }),
    });
    for (const m of out.members.filter((x) => x.id === "a" || x.id === "b")) {
      assert.ok(["opus", "sonnet"].includes(m.model), `${m.id} runs on ${m.model}`);
      assert.equal(m.frontier, false);
    }
    assert.equal(memberOf(out, "a").model_from, "adapter default");
    assert.equal(memberOf(out, "c").frontier, true);
    assert.match(statusOf(out, "d"), /^skipped \(claude members take a model alias/);
    assert.match(statusOf(out, "e"), /^skipped \(claude members take a model alias/);
  });

  test("codex/flagship is skipped until it resolves", () => {
    const out = selectPanel({
      ...base,
      config: configWith({ x: { provider: "codex", model: "codex/flagship" } }),
    });
    assert.equal(statusOf(out, "x"), "skipped (codex/flagship cannot be resolved yet)");
  });

  test("codex routes: no brief runs review, a brief runs adversarial-review", () => {
    const out = selectPanel({
      ...base,
      config: configWith({
        plain: { provider: "codex" },
        adv: { provider: "codex", brief: "correctness", model: "gpt-x" },
      }),
    });
    assert.equal(out.members[0].route, "review");
    assert.equal(out.members[0].model, "provider setting");
    assert.equal(out.members[0].effort, "provider setting");
    assert.equal(out.members[1].route, "adversarial-review");
    assert.equal(out.members[1].model, "gpt-x");
    assert.equal(out.planned, 2);
  });

  test("a codex member naming an effort is skipped", () => {
    const out = selectPanel({
      ...base,
      config: configWith({ x: { provider: "codex", effort: "high" } }),
    });
    assert.equal(statusOf(out, "x"), "skipped (effort cannot be set on codex)");
  });

  test("codex sits out a dirty tree and every later round", () => {
    const cfg = configWith({ x: { provider: "codex" }, c: { provider: "claude", model: "opus" } });
    assert.equal(
      statusOf(selectPanel({ ...base, dirty: true, config: cfg }), "x"),
      "skipped (reviews committed changes only; the tree has uncommitted changes)",
    );
    const r2 = selectPanel({ ...base, round: 2, config: cfg });
    assert.equal(statusOf(r2, "x"), "skipped (cannot be limited to the fix's changes)");
    assert.equal(statusOf(r2, "c"), "planned");
  });

  test("skips come from the adapter record, not the provider name", () => {
    const dir = join(TMP, "adapters");
    mkdirSync(dir, { recursive: true });
    writeFileSync(
      join(dir, "other.yaml"),
      "kind: script\nrun: scripts/other.sh\nsets: [model]\nsees: committed\nbriefs: any\nmodels: any\nmodel_default: provider\neffort_default: provider\nfrontier: []\n",
    );
    const cfg = configWith({ o: { provider: "other" }, e: { provider: "other", effort: "high" } });
    assert.equal(statusOf(selectPanel({ ...base, adaptersDir: dir, config: cfg }), "o"), "planned");
    assert.equal(
      statusOf(selectPanel({ ...base, adaptersDir: dir, dirty: true, config: cfg }), "o"),
      "skipped (reviews committed changes only; the tree has uncommitted changes)",
    );
    assert.equal(
      statusOf(selectPanel({ ...base, adaptersDir: dir, round: 2, config: cfg }), "o"),
      "skipped (cannot be limited to the fix's changes)",
    );
    assert.equal(
      statusOf(selectPanel({ ...base, adaptersDir: dir, config: cfg }), "e"),
      "skipped (effort cannot be set on other)",
    );
  });

  test("an unknown provider is skipped with no adapter", () => {
    const out = selectPanel({ ...base, config: configWith({ g: { provider: "gemini" } }) });
    assert.equal(statusOf(out, "g"), "skipped (no adapter for provider gemini)");
  });

  test("an unshipped brief is skipped", () => {
    const out = selectPanel({
      ...base,
      config: configWith({ a: { provider: "claude", brief: "perf" } }),
    });
    assert.equal(statusOf(out, "a"), "skipped (no shipped brief named perf)");
  });

  test("pilot above four planned members", () => {
    const five = Object.fromEntries(
      ["a", "b", "c", "d", "e"].map((id) => [id, { provider: "claude", model: "opus" }]),
    );
    assert.equal(selectPanel({ ...base, config: configWith(five) }).pilot, true);
    const four = Object.fromEntries(
      ["a", "b", "c", "d"].map((id) => [id, { provider: "claude", model: "opus" }]),
    );
    assert.equal(selectPanel({ ...base, config: configWith(four) }).pilot, false);
  });

  test("before the effort parameter, a named effort is skipped and an unset one runs on the provider setting", () => {
    const cfg = configWith({
      a: { provider: "claude", model: "opus", effort: "low" },
      b: { provider: "claude", model: "opus", effort: "high" },
      c: { provider: "claude", model: "opus" },
    });
    for (const claudeVersion of ["2.1.291", undefined]) {
      const old = selectPanel({ ...base, claudeVersion, config: cfg });
      assert.match(
        statusOf(old, "a"),
        /^skipped \(effort cannot be set on this Claude Code version/,
      );
      assert.match(
        statusOf(old, "b"),
        /^skipped \(effort cannot be set on this Claude Code version/,
      );
      assert.equal(effortOf(old, "c"), "provider setting");
    }
    const now = selectPanel({ ...base, claudeVersion: "2.1.292", config: cfg });
    assert.equal(statusOf(now, "a"), "planned");
    assert.equal(statusOf(now, "b"), "planned");
    assert.equal(effortOf(now, "c"), "medium");
  });

  test("claude effort defaults per model: opus uses medium, sonnet uses high, and unmapped models fall back to effort_default (high)", () => {
    const cfg = configWith({
      default_model: { provider: "claude" },
      opus_member: { provider: "claude", model: "opus" },
      sonnet_member: { provider: "claude", model: "sonnet" },
      fable_member: { provider: "claude", model: "fable" },
      flagship_member: { provider: "claude", model: "claude/flagship" },
      opus_override: { provider: "claude", model: "opus", effort: "high" },
      sonnet_override: { provider: "claude", model: "sonnet", effort: "medium" },
    });
    const out = selectPanel({ ...base, config: cfg });
    assert.equal(effortOf(out, "default_model"), "medium");
    assert.equal(effortOf(out, "opus_member"), "medium");
    assert.equal(effortOf(out, "sonnet_member"), "high");
    assert.equal(effortOf(out, "fable_member"), "high");
    assert.equal(effortOf(out, "flagship_member"), "high");
    assert.equal(effortOf(out, "opus_override"), "high");
    assert.equal(effortOf(out, "sonnet_override"), "medium");
  });

  test("adapter effort_default_by_model falls back to effort_default for unknown models and honors provider setting", () => {
    const dir = join(TMP, "adapters-effort");
    mkdirSync(dir, { recursive: true });
    writeFileSync(
      join(dir, "custom.yaml"),
      [
        "kind: agent",
        "run: review:brief-reviewer",
        "sets: [model, effort, brief, limit-to-fix]",
        "sees: work-tree",
        "briefs: any",
        "models: any",
        "model_default: alpha",
        "effort_default: high",
        "effort_default_by_model:",
        "  alpha: medium",
        "  beta: provider",
        "effort_min_version: 2.1.292",
        "frontier: []",
        "",
      ].join("\n"),
    );
    const cfg = configWith({
      a: { provider: "custom", model: "alpha" },
      b: { provider: "custom", model: "beta" },
      u: { provider: "custom", model: "unknown-model" },
      p: { provider: "custom", model: "toString" },
    });
    const out = selectPanel({ ...base, adaptersDir: dir, config: cfg });
    assert.equal(effortOf(out, "a"), "medium");
    assert.equal(effortOf(out, "b"), "provider setting");
    assert.equal(effortOf(out, "u"), "high");
    assert.equal(effortOf(out, "p"), "high");
    const preMin = selectPanel({
      ...base,
      adaptersDir: dir,
      claudeVersion: "2.1.291",
      config: cfg,
    });
    assert.equal(effortOf(preMin, "a"), "provider setting");
  });
});

describe("script member through a stub external-agents on PATH, its lines from the command's review contract (external-agents README; runner.mjs review and stopped)", () => {
  const RUN = parse(readFileSync(join(HERE, "..", "adapters", "codex.yaml"), "utf8")).run;
  const STUB = `#!/bin/sh
case "$STUB_CASE" in
  ran) echo "notice: the reviewed change touches .codex/ (1 file)" >&2; echo "codex: ran"; echo "argv: $*"; echo "IMPORTANT | src/a.js:3 | off by one | fix the bound" ;;
  ran-detail) echo "codex: ran (1 command blocked by read-only mode: touch x)"; echo "No findings." ;;
  skipped) echo "codex: skipped (codex is not logged in; run external-agents update codex)"; exit 4 ;;
  failed) echo "codex: failed (timed-out)"; exit 1 ;;
  silent) echo "boom" >&2; exit 1 ;;
esac
`;
  const withStub = join(TMP, "with-stub");
  const empty = join(TMP, "no-command");
  mkdirSync(withStub, { recursive: true });
  mkdirSync(empty, { recursive: true });
  writeFileSync(join(withStub, "external-agents"), STUB, { mode: 0o755 });
  const call = (dir, stubCase, args) => {
    const r = spawnSync(
      "bash",
      ["-c", `cd "$STUB_DIR" && PATH="$PWD:/usr/bin:/bin" && ${RUN} ${args} 2>&1`],
      { encoding: "utf8", env: { ...process.env, STUB_DIR: dir, STUB_CASE: stubCase } },
    );
    return memberResult({ product: "codex", output: r.stdout, exit: r.status });
  };

  test("the adapter runs the bare external-agents review command", () => {
    assert.equal(RUN, "external-agents review codex --council");
  });

  test("ran: the lines after the status line are the findings, with the council's flags passed on", () => {
    const out = call(withStub, "ran", "--base main --model gpt-x --brief-file /tmp/b.md");
    assert.equal(out.status, "ran");
    assert.equal(
      out.findings,
      "argv: review codex --council --base main --model gpt-x --brief-file /tmp/b.md\nIMPORTANT | src/a.js:3 | off by one | fix the bound",
    );
    assert.deepEqual(out.notices, ["the reviewed change touches .codex/ (1 file)"]);
  });

  test("fanout's briefed second run passes its bundled brief and reads back through the same path", () => {
    const brief = join(HERE, "..", "..", "fanout", "context", "codex-adversarial-brief.md");
    assert.match(
      readFileSync(brief, "utf8"),
      /`SEVERITY \| path:line \| finding \| action`/,
      "the brief asks for the finding line the parser reads",
    );
    const out = call(withStub, "ran", `--base origin/main --brief-file "${brief}"`);
    assert.equal(out.status, "ran");
    assert.equal(
      out.findings.split("\n")[0],
      `argv: review codex --council --base origin/main --brief-file ${brief}`,
    );
  });

  test("ran with details keeps them as a note", () => {
    const out = call(withStub, "ran-detail", "--base main");
    assert.equal(out.status, "ran");
    assert.equal(out.note, "1 command blocked by read-only mode: touch x");
    assert.equal(out.findings, "No findings.");
  });

  test("skipped and failed lines become the member's status, with no findings", () => {
    assert.deepEqual(call(withStub, "skipped", "--base main"), {
      status: "skipped (codex is not logged in; run external-agents update codex)",
      note: null,
      notices: [],
      findings: "",
    });
    assert.deepEqual(call(withStub, "failed", "--base main"), {
      status: "failed (timed-out)",
      note: null,
      notices: [],
      findings: "",
    });
  });

  test("a missing command is skipped as not enabled", () => {
    assert.deepEqual(call(empty, "ran", "--base main"), {
      status: "skipped (external-agents not enabled)",
      note: null,
      notices: [],
      findings: "",
    });
  });

  test("no status line is a failure naming the exit code", () => {
    assert.deepEqual(call(withStub, "silent", "--base main"), {
      status: "failed (no status line; exit 1)",
      note: null,
      notices: [],
      findings: "",
    });
  });

  test("a bare failed line, and another product's line, are read by the product given", () => {
    assert.equal(
      memberResult({ product: "codex", output: "codex: failed\n", exit: 1 }).status,
      "failed (no reason given)",
    );
    assert.equal(
      memberResult({ product: "codex", output: "gemini: ran\nx\n", exit: 0 }).status,
      "failed (no status line; exit 0)",
    );
  });

  test("the member verb reads the captured output file", () => {
    const f = join(TMP, "member-out.txt");
    writeFileSync(f, "notice: a note\ncodex: ran\nNo findings.\njob: 20261121T000000Z-abc123\n");
    const out = spawnSync(
      "node",
      [SCRIPT, "member", "--product", "codex", "--output", f, "--exit", "0"],
      { encoding: "utf8" },
    );
    assert.equal(out.status, 0, out.stderr);
    assert.deepEqual(JSON.parse(out.stdout), {
      status: "ran",
      note: null,
      notices: ["a note"],
      findings: "No findings.",
    });
    assert.equal(
      spawnSync("node", [SCRIPT, "member", "--product", "codex", "--output", f, "--exit", "x"], {
        encoding: "utf8",
      }).status,
      2,
    );
  });
});

describe("antigravity member", () => {
  const RUN = parse(readFileSync(join(HERE, "..", "adapters", "antigravity.yaml"), "utf8")).run;

  test("the adapter runs the bare external-agents review command with the council gate", () => {
    assert.equal(RUN, "external-agents review antigravity --council");
  });

  test("routes like a script member: review, adversarial-review with a brief, no effort, committed only", () => {
    const out = selectPanel({
      ...base,
      config: configWith({
        plain: { provider: "antigravity" },
        adv: { provider: "antigravity", brief: "adversarial", model: "gemini-x" },
      }),
    });
    assert.equal(memberOf(out, "plain").route, "review");
    assert.equal(memberOf(out, "plain").model, "provider setting");
    assert.equal(memberOf(out, "adv").route, "adversarial-review");
    assert.equal(
      statusOf(
        selectPanel({
          ...base,
          config: configWith({ x: { provider: "antigravity", effort: "high" } }),
        }),
        "x",
      ),
      "skipped (effort cannot be set on antigravity)",
    );
    assert.equal(
      statusOf(
        selectPanel({
          ...base,
          config: configWith({ x: { provider: "antigravity", model: "antigravity/flagship" } }),
        }),
        "x",
      ),
      "skipped (antigravity/flagship cannot be resolved yet)",
    );
    assert.match(
      statusOf(
        selectPanel({
          ...base,
          dirty: true,
          config: configWith({ x: { provider: "antigravity" } }),
        }),
        "x",
      ),
      /^skipped \(reviews committed changes only/,
    );
  });

  test("the runner's review lines parse: ran with scope detail, and the council gate's skip", () => {
    const ran = memberResult({
      product: "antigravity",
      output:
        "notice: the reviewed change touches .agents/ (1 file)\nantigravity: ran (reviewed 2 changed files against 0123abcd)\nNo findings.\n",
      exit: 0,
    });
    assert.deepEqual(ran, {
      status: "ran",
      note: "reviewed 2 changed files against 0123abcd",
      notices: ["the reviewed change touches .agents/ (1 file)"],
      findings: "No findings.",
    });
    assert.equal(
      memberResult({
        product: "antigravity",
        output: "antigravity: skipped (antigravity.council.enabled is false)\n",
        exit: 4,
      }).status,
      "skipped (antigravity.council.enabled is false)",
    );
  });
});

describe("cli", () => {
  test("config prints JSON; a bad verb exits 2", () => {
    const ok = spawnSync("node", [SCRIPT, "config", "--root", repo()], { encoding: "utf8" });
    assert.equal(ok.status, 0);
    assert.equal(JSON.parse(ok.stdout).max_rounds.value, 1);
    assert.equal(spawnSync("node", [SCRIPT, "nope"], { encoding: "utf8" }).status, 2);
  });

  test("select reads its config and changed-paths files", () => {
    const cfg = join(TMP, "cfg.json");
    writeFileSync(
      cfg,
      JSON.stringify(
        configWith({
          a: { provider: "claude", model: "opus" },
          b: { provider: "claude", model: "sonnet" },
        }),
      ),
    );
    const changed = join(TMP, "changed.txt");
    writeFileSync(changed, "src/a.js\n");
    const out = spawnSync(
      "node",
      [
        SCRIPT,
        "select",
        "--config",
        cfg,
        "--changed",
        changed,
        "--tier",
        "small",
        "--tier-reason",
        "1 file",
        "--risk",
        "unrated",
        "--risk-reason",
        "no PR",
        "--round",
        "1",
        "--dirty",
        "false",
        "--claude-version",
        "2.1.353",
      ],
      { encoding: "utf8" },
    );
    assert.equal(out.status, 0, out.stderr);
    const parsed = JSON.parse(out.stdout);
    assert.equal(parsed.members[0].status, "planned");
    assert.equal(parsed.members[0].effort, "medium");
    assert.equal(parsed.members[1].status, "planned");
    assert.equal(parsed.members[1].effort, "high");
  });
});
