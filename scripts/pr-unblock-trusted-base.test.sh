#!/usr/bin/env bash
# test-scope: .github/workflows/pr-unblock.yml .github/workflows/pr-unblock-*.yml .github/workflows/pr-run-activity-read.yml .github/workflows/pr-run-activity-write.yml scripts/ci-deps/package.json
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
const load = (file) => YAML.parse(readFileSync(`.github/workflows/${file}`, "utf8"));

for (const file of ["pr-run-activity-read.yml", "pr-run-activity-write.yml"]) {
  const wf = load(file);
  const input = wf.on?.workflow_call?.inputs?.["trusted-base"] ?? {};
  say(input.type === "string" && input.required === false && input.default === "pr-base",
    `${file}: trusted-base is an optional string input that defaults to pr-base`);
  const step = wf.jobs.run.steps.find((s) => s.id === "trusted-base")?.with ?? {};
  say(step.mode === "${{ inputs.trusted-base }}", `${file}: check-trusted-base receives the trusted-base input as its mode`);
}

const RUNNERS = new Set([
  "./.github/workflows/pr-run-activity-read.yml",
  "./.github/workflows/pr-run-activity-write.yml",
]);
say(Object.entries(load("pr-unblock.yml").jobs).some(([name, job]) => name === "fix-ci" && RUNNERS.has(job.uses)), "pr-unblock.yml runs fix-ci through a runner");
const ACTIVITIES = ["resolve-conflicts", "address-feedback", "review-dependency", "fix-ci", "sync-shared-copies", "fix-test-scope"];
for (const file of ["pr-unblock.yml", ...ACTIVITIES.map((activity) => `pr-unblock-${activity}.yml`)]) {
  const callers = Object.entries(load(file).jobs).filter(([, job]) => RUNNERS.has(job.uses));
  say(callers.length > 0, `${file} calls a runner`);
  for (const [name, job] of callers) {
    say(job.with?.["trusted-base"] === "default-tip", `${file} job ${name} passes trusted-base: default-tip`);
  }
}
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
