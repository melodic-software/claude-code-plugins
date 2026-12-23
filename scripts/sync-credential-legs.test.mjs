// test-scope: .github/lane-funding.json scripts/credential-legs/*
import assert from "node:assert/strict";
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import path from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import { tempDir } from "../lib/test-tmp.mjs";
import { checkFunding, jobSpan, main, render } from "./sync-credential-legs.mjs";

const REPO = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const FUNDING = JSON.parse(readFileSync(path.join(REPO, ".github/lane-funding.json"), "utf8"));

const KEY_JOB = `  judge:
    name: Judge
    if: vars.KEY_OFF != 'true'
    steps:
      # Read first.
      - name: Read
        run: echo read

      # Only the key holds a credit gate.
      - name: Gate the key
        run: echo gate

      - name: Pick the model
        run: echo model
      # The key's credential.
      - name: Check the credential
        with:
          leg: key
      - name: Judge it
        with:
          # The model's credential.
          api-key: \${{ secrets.X_CLAUDE_API_KEY }}
          log: \${{ steps.judge.outputs.log }}
          log-2: \${{ steps.judge-2.outputs.log }}`;

const LEG = {
  job: "judge-subscription",
  replace: [
    ["  judge:\n    name: Judge\n", "  judge-subscription:\n    name: Judge Subscription\n    needs: judge\n", 1],
    ["leg: key", "leg: subscription", 1],
    [/^( {10})api-key: \$\{\{ secrets\.X_CLAUDE_API_KEY \}\}$/gm, "$1subscription-token: ${{ secrets.X_CLAUDE_CODE_OAUTH_TOKEN }}", 1],
    [/steps\.judge(-\d)?\.outputs\.log/g, "steps.judge$1.outputs.transcript", 2],
  ],
};

test("a replacement that matches other than its declared count stops the render", () => {
  const leg = { ...LEG, replace: [["steps.judge", "steps.verdict", 1]] };
  assert.throws(() => render(KEY_JOB.split("\n"), leg), /judge-subscription expects 1 of steps\.judge, found 2/);
});

const CALLER = `  call:
    name: Call
    needs: pick
    if: >-
      needs.pick.outputs.go == 'true'
      && vars.KEY_OFF != 'true'
    # The key alone.
    uses: ./.github/workflows/runner.yml
    with:
      start-gate: true
      key-credit-job: call
      lane: l
    secrets:
      claude-api-key: \${{ secrets.X_CLAUDE_API_KEY }}
      carrier: \${{ secrets.CARRIER }}`.split("\n");

test("each replacement applies to the whole key job", () => {
  const leg = { job: "call-subscription", replace: [["  call:\n    name: Call\n", "  call-subscription:\n    name: Call Subscription\n", 1], ["claude-api-key: ${{ secrets.X_CLAUDE_API_KEY }}", "claude-code-oauth-token: ${{ secrets.X_CLAUDE_CODE_OAUTH_TOKEN }}", 1]] };
  assert.equal(
    render(CALLER, leg),
    `  call-subscription:
    name: Call Subscription
    needs: pick
    if: >-
      needs.pick.outputs.go == 'true'
      && vars.KEY_OFF != 'true'
    # The key alone.
    uses: ./.github/workflows/runner.yml
    with:
      start-gate: true
      key-credit-job: call
      lane: l
    secrets:
      claude-code-oauth-token: \${{ secrets.X_CLAUDE_CODE_OAUTH_TOKEN }}
      carrier: \${{ secrets.CARRIER }}`,
  );
});

test("a job's span ends at its last non-blank line, before the next job's comment", () => {
  const lines = ["jobs:", "  a:", "    steps:", "      - name: A", "", "        run: x", "", "  # b's comment", "  b:", "    steps: []", ""];
  assert.deepEqual(jobSpan(lines, "a"), [1, 6]);
  assert.deepEqual(jobSpan(lines, "b"), [8, 10]);
  assert.throws(() => jobSpan(lines, "c"), /no job c/);
});

test("an eval lane gets no fallback job, and a subscription job only on the token alone", () => {
  for (const workflow of [".github/workflows/pr-run-plugin-evals.yml", ".github/workflows/_measure-skill-edit-pass.yml"]) {
    assert.throws(() => checkFunding(FUNDING, workflow, "run-eval-fallback", ""), /funds no/, workflow);
    assert.doesNotThrow(() => checkFunding(FUNDING, workflow, "run-eval-subscription", "${{ secrets.EVALS_CLAUDE_CODE_OAUTH_TOKEN }}"), workflow);
    assert.throws(() => checkFunding(FUNDING, workflow, "run-eval-subscription", "${{ secrets.EVALS_CLAUDE_API_KEY }}"), /reads EVALS_CLAUDE_API_KEY/, workflow);
    assert.throws(() => checkFunding(FUNDING, workflow, "run-eval-subscription", "${{ secrets.FALLBACK_CLAUDE_CODE_OAUTH_TOKEN }}"), /reads FALLBACK_CLAUDE_CODE_OAUTH_TOKEN/, workflow);
  }
});

test("a derived job reads only the secrets lane-funding.json funds its lane with, and never the API key", () => {
  const workflow = ".github/workflows/upstream-apply-changelog.yml";
  assert.doesNotThrow(() => checkFunding(FUNDING, workflow, "apply-changelog-subscription", "${{ secrets.ISSUE_LANE_CLAUDE_CODE_OAUTH_TOKEN }}"));
  assert.throws(() => checkFunding(FUNDING, workflow, "apply-changelog-fallback", "${{ secrets.ISSUE_LANE_CLAUDE_CODE_OAUTH_TOKEN }}"), /reads ISSUE_LANE_CLAUDE_CODE_OAUTH_TOKEN, which lane-funding\.json does not fund it with/);
  assert.throws(() => checkFunding(FUNDING, workflow, "apply-changelog-subscription", "${{ secrets.ISSUE_LANE_CLAUDE_API_KEY }}"), /reads ISSUE_LANE_CLAUDE_API_KEY/);
  assert.throws(() => checkFunding(FUNDING, workflow, "apply-changelog", ""), /funded by the API key/);
});

test("--check reports a hand-edited derived job, a plain run rewrites it, and the check then passes", (t) => {
  t.mock.method(process.stdout, "write", () => true);
  t.mock.method(process.stderr, "write", () => true);
  const root = tempDir("credential-legs-");
  mkdirSync(path.join(root, ".github/workflows"), { recursive: true });
  const funding = { roles: [{ keySecret: "X_CLAUDE_API_KEY", lanes: [{ id: "judge-subscription", workflow: "w.yml", currentSecrets: ["X_CLAUDE_CODE_OAUTH_TOKEN"] }] }] };
  writeFileSync(path.join(root, ".github/lane-funding.json"), JSON.stringify(funding));
  const file = path.join(root, ".github/workflows/w.yml");
  const rendered = render(KEY_JOB.split("\n"), LEG);
  const committed = `jobs:\n${KEY_JOB}\n\n${rendered.replace("leg: subscription", "leg: hand-edited")}\n`;
  writeFileSync(file, committed);
  const declarations = [{ workflow: ".github/workflows/w.yml", key: "judge", legs: [LEG] }];
  assert.equal(main(["--check"], root, declarations), 1);
  assert.match(process.stdout.write.mock.calls.map((c) => c.arguments[0]).join(""), /^-\s+leg: hand-edited\n\+\s+leg: subscription$/m);
  assert.equal(readFileSync(file, "utf8"), committed, "--check writes nothing");
  assert.equal(main([], root, declarations), 0);
  assert.equal(readFileSync(file, "utf8"), `jobs:\n${KEY_JOB}\n\n${rendered}\n`);
  assert.equal(main(["--check"], root, declarations), 0);
  assert.equal(main(["--fix"], root, declarations), 2);
});
