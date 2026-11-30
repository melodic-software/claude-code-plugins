#!/usr/bin/env bash
# test-scope: .github/workflows/pr-run-activity-read.yml .github/workflows/pr-run-activity-write.yml scripts/ci-deps/package.json
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

results=$(
  cd "$ROOT" && node --input-type=module - <<'EOF'
import { readFileSync } from "node:fs";
import { createRequire } from "node:module";
const require = createRequire(`${process.cwd()}/scripts/ci-deps/package.json`);
const YAML = require("yaml");

const say = (good, text) => console.log(`${good ? "ok" : "fail"}\t${text}`);
const wf = YAML.parse(readFileSync(".github/workflows/pr-run-activity-read.yml", "utf8"));

const input = wf.on?.workflow_call?.inputs?.["dispatcher-run-id"] ?? {};
say(input.type === "string" && input.required === false && input.default === "",
  "dispatcher-run-id is an optional string input that defaults to empty");

const steps = wf.jobs.run.steps;
const gate = steps.find((s) => s.id === "gate")?.with ?? {};
say(gate["dispatcher-run-id"] === "${{ inputs.dispatcher-run-id }}", "the trigger gate receives the dispatcher-run-id input");
say(gate["dispatcher-workflow"] === ".github/workflows/pr-unblock-dispatch.yml",
  "the gate trusts only a pr-unblock-dispatch.yml dispatcher run");
// Each lane named here is admitted as its own workflow file; any other lane,
// such as work-resolve-issue, is checked against pr-unblock.yml. A bare
// format of the lane would let every runner caller pass as its own dispatch.
const dispatched = "${{ contains(fromJSON('[\"pr-refine\",\"pr-unblock\",\"pr-unblock-resolve-conflicts\",\"pr-unblock-address-feedback\",\"pr-unblock-review-dependency\",\"pr-unblock-fix-ci\",\"pr-unblock-sync-shared-copies\",\"pr-unblock-fix-test-scope\"]'), inputs.lane) && format('.github/workflows/{0}.yml', inputs.lane) || '.github/workflows/pr-unblock.yml' }}";
const writeWf = YAML.parse(readFileSync(".github/workflows/pr-run-activity-write.yml", "utf8"));
const writeGate = Object.values(writeWf.jobs).flatMap((job) => job.steps ?? []).find((s) => s.with?.["dispatched-workflow"] !== undefined)?.with ?? {};
for (const [name, value] of [["read", gate["dispatched-workflow"]], ["write", writeGate["dispatched-workflow"]]]) {
  say(value === dispatched, `the ${name} runner's gate admits a dispatcher-sent run only as the workflow file of one of the eight pr-refine and pr-unblock lanes, else pr-unblock.yml`);
}
// pr-dispatch-feedback.yml, started by workflow_run after a review lane,
// vouches for address-feedback's model calls only: the gate gets it only with
// the select job's feedback context, which only a review-threads call passes.
say(gate["run-dispatcher-workflow"] === "${{ inputs.feedback-context-sha256 != '' && '.github/workflows/pr-dispatch-feedback.yml' || '' }}",
  "the gate trusts a pr-dispatch-feedback.yml dispatcher run only for a review-threads call");
say(gate["run-dispatcher-upstreams"] === "${{ inputs.feedback-context-sha256 != '' && '.github/workflows/pr-review-hosted.yml .github/workflows/pr-review-security-hosted.yml' || '' }}",
  "the review run must be one of the two review lanes, for a review-threads call only");
say(gate["run-dispatcher-relay"] === "${{ inputs.feedback-context-sha256 != '' && '.github/workflows/pr-review-comment-relay.yml' || '' }}",
  "the review-comment relay stands in for a review run, for a review-threads call only");
say(!("expected-upstream-head" in gate), "the gate passes no expected-upstream-head");

// Every model call runs on run-claude-cli, which keeps no actor allow list of
// its own: the trigger gate above is the one place a dispatcher run is admitted.
const actionSteps = Object.values(wf.jobs).flatMap((job) => job.steps ?? []).filter((s) => String(s.uses ?? "").startsWith("anthropics/claude-code-action@"));
say(actionSteps.length === 0, `no step runs claude-code-action and its allowed_bots (found ${actionSteps.map((s) => s.id).join(", ")})`);

// request-lane-token's check mode refuses a dispatcher run id.
const broker = wf.jobs["check-broker"].steps.find((s) => s.id === "broker")?.with ?? {};
say(!("dispatcher-run-id" in broker), "the broker check sends no dispatcher run id");
EOF
)
if [[ -z "$results" ]]; then
  fail "the structure check printed nothing; is scripts/ci-deps installed?"
fi
while IFS=$'\t' read -r verdict text; do
  [[ -n $verdict ]] || continue
  if [[ $verdict == ok ]]; then ok "$text"; else fail "$text"; fi
done <<<"$results"

test_harness::report
