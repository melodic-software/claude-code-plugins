// test-scope: .github/workflows/*.yml .github/actions/*/action.yml scripts/plugin-bundles/package.json
import assert from "node:assert/strict";
import {
  existsSync,
  mkdirSync,
  mkdtempSync,
  readdirSync,
  readFileSync,
  rmSync,
  writeFileSync,
} from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";
import { pathToFileURL } from "node:url";

import { evaluate } from "./gate-expression.mjs";
import { REPO_ROOT_URL } from "./github-test-helpers.mjs";

const root = REPO_ROOT_URL;
const workflowsDir = new URL(".github/workflows/", root);

const stepsIn = (text) =>
  text
    .split(/\n(?=\s*- (?:name|uses|id|if|run|env|with|shell|continue-on-error|timeout-minutes):)/)
    .slice(1);

const restoresOf = (stepTexts, seen = new Set(), base = root) =>
  stepTexts.flatMap((s) => {
    const uses = /^\s*(?:- )?uses: *['"]?([^\s'"#]+)/m.exec(s)?.[1] ?? "";
    if (/^actions\/cache(?:\/restore)?@/.test(uses))
      return [{ uses, prefix: /\n\s*restore-keys:/.test(s) }];
    const setupNode =
      /^actions\/setup-node@/.test(uses) && !/\n\s*package-manager-cache: false\b/.test(s);
    if (setupNode || (/^actions\/setup-[a-z]+@/.test(uses) && /\n\s*cache: *\S/.test(s)))
      return [{ uses, prefix: false }];
    const local = /^(?:\$\/|\.\/(?:\.base\/)?)(\.github\/actions\/[^@]+)$/.exec(uses)?.[1];
    if (!local || seen.has(local)) return [];
    seen.add(local);
    const action = ["action.yml", "action.yaml"]
      .map((f) => new URL(`${local.replace(/\/$/, "")}/${f}`, base))
      .find((u) => existsSync(u));
    return action ? restoresOf(stepsIn(readFileSync(action, "utf8")), seen, base) : [];
  });

const grantsIdToken = (text) =>
  /^[ \t]*id-token:[ \t]*['"]?write['"]?[ \t]*(?:#.*)?$/m.test(text) ||
  /^[ \t]*permissions:[ \t]*['"]?write-all\b/m.test(text);

function tokenJobRestores(text, base = root) {
  const at = text.search(/^jobs:[ \t]*$/m);
  const workflowGrant = grantsIdToken(text.slice(0, at));
  const body = text.slice(at).replace(/^jobs:.*\n/, "");
  const indent = /^([ \t]+)[A-Za-z0-9_-]+:/m.exec(body)?.[1] ?? "  ";
  return body
    .split(new RegExp(`\\n(?=${indent}[A-Za-z0-9_-]+:)`))
    .map((block) => ({
      id: new RegExp(`^${indent}([A-Za-z0-9_-]+):`, "m").exec(block)?.[1],
      block,
    }))
    .filter(
      ({ id, block }) =>
        id &&
        (workflowGrant ||
          grantsIdToken(block) ||
          /request-lane-token|create-github-app-token/.test(block)),
    )
    .flatMap(({ id, block }) =>
      restoresOf(stepsIn(block), new Set(), base).map((r) => ({ job: id, ...r })),
    );
}

test("no job holding id-token or a lanes App token restores a cache by a bare prefix", () => {
  const found = readdirSync(workflowsDir)
    .filter((f) => /\.ya?ml$/.test(f))
    .flatMap((f) =>
      tokenJobRestores(readFileSync(new URL(f, workflowsDir), "utf8")).map((r) => ({
        file: f,
        ...r,
      })),
    )
    .filter((r) => r.prefix);
  assert.deepEqual(found, []);
});

test("tokenJobRestores detects direct, setup-*, and composite-action cache restores", () => {
  const sample = [
    "on: workflow_dispatch",
    "jobs:",
    "  holder:",
    "    permissions:",
    "      id-token: write",
    "    steps:",
    "      - name: Run",
    "        run: echo ok",
    "  unprivileged:",
    "    permissions:",
    "      contents: read",
    "    steps:",
    "      - name: Run",
    "        run: echo ok",
    "",
  ].join("\n");
  const withStep = (job, step) =>
    sample.replace(new RegExp(`(\\n  ${job}:\\n[\\s\\S]*?\\n    steps:\\n)`), `$1${step}`);
  const exact =
    "      - name: Restore\n        uses: actions/cache/restore@55cc8345863c7cc4c66a329aec7e433d2d1c52a9 # v6.1.0\n        with:\n          key: k\n";
  const fixture = mkdtempSync(join(tmpdir(), "workflow-cache-guard-"));
  try {
    mkdirSync(join(fixture, ".github/actions/restoring"), { recursive: true });
    writeFileSync(
      join(fixture, ".github/actions/restoring/action.yml"),
      `runs:\n  using: composite\n  steps:\n${exact.replace(/^ {6}/gm, "    ").replace("key: k\n", "key: k\n        restore-keys: k-\n")}`,
    );
    const base = pathToFileURL(`${fixture}/`);
    const composite =
      "      - name: Count\n        uses: ./.base/.github/actions/restoring # zizmor: ignore[self-repository]\n";
    const setupNode =
      "      - name: Node\n        uses: actions/setup-node@949feb2413d6458794dcd2491c4babbbce0c15c1 # v7.1.0\n        with:\n          node-version: 24\n";
    const setupPython =
      "      - name: Python\n        uses: actions/setup-python@v6\n        with:\n          cache: pip\n";
    for (const added of [exact, setupNode, setupPython]) {
      assert.deepEqual(
        tokenJobRestores(withStep("holder", added)).map((r) => [r.job, r.prefix]),
        [["holder", false]],
      );
    }
    assert.deepEqual(
      tokenJobRestores(withStep("holder", composite), base).map((r) => [r.job, r.prefix]),
      [["holder", true]],
    );
    assert.deepEqual(tokenJobRestores(withStep("unprivileged", exact)), []);
  } finally {
    rmSync(fixture, { recursive: true, force: true });
  }
});

test("a token grant is found at any indentation", () => {
  const restore = (pad) =>
    `${pad}- name: Restore\n${pad}  uses: actions/cache/restore@55cc8345863c7cc4c66a329aec7e433d2d1c52a9 # v6.1.0\n${pad}  with:\n${pad}    key: k\n${pad}    restore-keys: k-\n`;
  const wide = `on: push\njobs:\n    holder:\n        permissions:\n          id-token: write\n        steps:\n${restore("          ")}    other:\n        permissions:\n          contents: read\n        steps:\n${restore("          ")}`;
  assert.deepEqual(
    tokenJobRestores(wide).map((r) => [r.job, r.prefix]),
    [["holder", true]],
  );
  const deep = `on: push\njobs:\n  holder:\n    permissions:\n        id-token: 'write'\n    steps:\n${restore("      ")}`;
  assert.deepEqual(
    tokenJobRestores(deep).map((r) => r.job),
    ["holder"],
  );
  for (const grant of ["permissions:\n    id-token: write\n", "permissions: write-all\n"]) {
    const top = `on: push\n${grant}jobs:\n  plain:\n    steps:\n${restore("      ")}`;
    assert.deepEqual(
      tokenJobRestores(top).map((r) => r.job),
      ["plain"],
      grant,
    );
  }
});

const checksConcurrency = () => {
  const checks = readFileSync(new URL("pr-require-checks.yml", workflowsDir), "utf8");
  const block =
    /\nconcurrency:\n {2}group: (?:>-\n {4})?([^\n]+)\n {2}cancel-in-progress: (.*)\n(?=\S|\n)/.exec(
      checks,
    );
  assert.ok(block, "a workflow-level concurrency block");
  const evalTemplate = (tpl, github) =>
    tpl
      .trim()
      .replace(/\$\{\{([\s\S]*?)\}\}/g, (_, expr) => String(evaluate(`\${{${expr}}}`, { github })));
  return {
    checks,
    block,
    group: (github) => evalTemplate(block[1], github),
    cancel: (github) => evaluate(block[2], { github }),
  };
};

const prEvent = (action, number = 5) => ({
  event_name: "pull_request",
  ref: `refs/pull/${number}/merge`,
  repository: "o/r",
  workflow: "PR Require Checks",
  run_id: 900 + number,
  event: { action, pull_request: { number, head: { repo: { full_name: "o/r" } } }, changes: {} },
});

test("pr-require-checks.yml isolates main dispatches by run_id under concurrency-policy", () => {
  const { checks, block, group, cancel } = checksConcurrency();
  const on = checks.slice(checks.indexOf("\non:\n"), checks.indexOf("\npermissions:\n"));
  assert.doesNotMatch(on, /\n {2}push:/);
  assert.doesNotMatch(block[0], /queue:/);
  const main = (run_id, run_attempt = 1) => ({
    event_name: "workflow_dispatch",
    ref: "refs/heads/main",
    workflow: "PR Require Checks",
    run_id,
    run_attempt,
    event: { pull_request: { head: { repo: {} } }, changes: {} },
  });
  assert.equal(group(main(1)), "PR Require Checks-1");
  assert.equal(group(main(2)), "PR Require Checks-2");
  assert.equal(cancel(main(1)), true);
  assert.equal(group(main(3, 2)), "PR Require Checks-3");
  assert.equal(cancel(main(3, 2)), true);
});

test("pr-require-checks.yml keeps every other run's group and cancel", () => {
  const { group, cancel } = checksConcurrency();
  const none = { pull_request: { head: { repo: {} } }, changes: {} };
  const other = [
    {
      event_name: "workflow_dispatch",
      ref: "refs/heads/feat/x",
      workflow: "PR Require Checks",
      run_id: 7,
      event: none,
    },
    {
      event_name: "schedule",
      ref: "refs/heads/main",
      workflow: "PR Require Checks",
      run_id: 8,
      event: none,
    },
    {
      event_name: "merge_group",
      ref: "refs/heads/gh-readonly-queue/main/pr-1",
      workflow: "PR Require Checks",
      run_id: 9,
      event: none,
    },
  ];
  for (const github of other) {
    assert.equal(group(github), `PR Require Checks-${github.run_id}`, github.event_name);
    assert.equal(cancel(github), true, github.event_name);
  }
  assert.equal(group(prEvent("synchronize")), "PR Require Checks-5");
  assert.equal(cancel(prEvent("synchronize")), true);
});
