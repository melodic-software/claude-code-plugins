import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { delimiter, dirname, join } from "node:path";
import { test } from "node:test";

import { workflowText } from "./workflow-text.mjs";

const WORKFLOW = new URL("../../workflows/on-pull-request-review.yml", import.meta.url);
const STEP = workflowText(readFileSync(WORKFLOW, "utf8")).stepNamed(
  "check-dispatch-head",
  "Check the pull request may be reviewed at head-sha",
);
const SCRIPT = /\n {8}run: \|\n([\s\S]+)$/.exec(STEP.text)[1].replace(/^ {10}/gm, "");
const SHA = "a".repeat(40);
const PULL = {
  state: "open",
  draft: false,
  labels: [{ name: "needs-human" }],
  head: { sha: SHA, repo: { id: 7, full_name: "o/r" } },
};

/** Runs the workflow's own step text; `gh` answers with `pull`, or fails when it is null. */
function check(pull, inputs = {}) {
  const dir = mkdtempSync(join(tmpdir(), "review-dispatch-head-"));
  try {
    const budget = join(dir, ".base/.github/actions/log-api-budget/api-budget.bash");
    mkdirSync(dirname(budget), { recursive: true });
    writeFileSync(budget, "api_budget_wrap_gh() { :; }\n");
    writeFileSync(join(dir, "pull.json"), JSON.stringify(pull));
    const gh = `[[ "$*" == "api repos/o/r/pulls/12 --jq "* ]] || exit 9\n${pull ? `jq -r "$4" pull.json` : "exit 1"}\n`;
    writeFileSync(join(dir, "gh"), `#!/usr/bin/env bash\n${gh}`, { mode: 0o755 });
    const run = spawnSync("bash", ["-e", "-c", SCRIPT], {
      cwd: dir,
      encoding: "utf8",
      env: {
        PATH: `${dir}${delimiter}${process.env.PATH}`,
        REPO: "o/r",
        REPO_ID: "7",
        PR_NUMBER: "12",
        HEAD_SHA: SHA,
        ...inputs,
      },
    });
    return { status: run.status, out: run.stdout.trim(), err: run.stderr.trim() };
  } finally {
    rmSync(dir, { recursive: true });
  }
}

test("a manual review runs on an open, ready, unheld pull request at its current head", () => {
  for (const labels of [PULL.labels, [], [{ name: "do-not-merge-yet" }]]) {
    assert.deepEqual(check({ ...PULL, labels }), { status: 0, out: "", err: "" });
  }
});

test("a manual review is refused on a draft, a held, a closed, a fork or a stale pull request", () => {
  for (const [name, pull, inputs, message] of [
    ["draft", { ...PULL, draft: true }, {}, /#12 is a draft/],
    ["no draft field", { ...PULL, draft: undefined }, {}, /#12 is a draft/],
    ["held", { ...PULL, labels: [...PULL.labels, { name: "do-not-merge" }] }, {}, /#12 has the do-not-merge label/],
    ["held, other case", { ...PULL, labels: [{ name: "Do-Not-Merge" }] }, {}, /#12 has the do-not-merge label/],
    ["no labels field", { ...PULL, labels: undefined }, {}, /Could not read #12/],
    ["closed", { ...PULL, state: "closed" }, {}, /#12 is closed, not open/],
    ["fork", { ...PULL, head: { sha: SHA, repo: { id: 8, full_name: "x/r" } } }, {}, /head is not in o\/r/],
    ["deleted fork", { ...PULL, head: { sha: SHA, repo: null } }, {}, /head is not in o\/r/],
    ["stale head", { ...PULL, head: { ...PULL.head, sha: "b".repeat(40) } }, {}, /head-sha is not the current head/],
    ["failed read", null, {}, /Could not read #12/],
    ["bad number", PULL, { PR_NUMBER: "12/x" }, /pr-number must be a positive integer/],
    ["bad sha", PULL, { HEAD_SHA: "main" }, /head-sha must be a 40-hex commit SHA/],
  ]) {
    const { status, out } = check(pull, inputs);
    assert.equal(status, 1, name);
    assert.match(out, message, name);
  }
});
