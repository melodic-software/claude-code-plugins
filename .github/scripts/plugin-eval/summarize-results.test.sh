#!/usr/bin/env bash
# test-scope: .github/scripts/plugin-eval/summarize-results.sh .github/workflows/pr-run-plugin-evals-leg.yml
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
SCRIPT="$ROOT/.github/scripts/plugin-eval/summarize-results.sh"

# shellcheck source=../../../scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP_ROOT="$(mktemp -d)"
trap 'rm -rf "$TMP_ROOT"' EXIT

summary="$TMP_ROOT/step-summary.md"
out_dir="$TMP_ROOT/eval-results"
mkdir -p "$out_dir/demo"
echo "exit 1" >"$out_dir/demo/exit-code"
: >"$summary"

out="$(SUITES="$(printf 'plugins/demo\tevals-deterministic\n')" OUT="$out_dir" REDACT="" DISPATCHED=false \
ADVISORY=false RUNS=1 GITHUB_STEP_SUMMARY="$summary" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -eq 1 && "$out" == *"::error title=Plugin eval did not run%3A demo::No result was written (exit 1)."* ]] &&
  grep -qF 'Result: NOT COMPARABLE' "$summary"; then
  ok "reports NOT COMPARABLE and exits 1 when results.json is missing"
else
  fail "missing results.json: rc=$rc out='$out' summary='$(cat "$summary")'"
fi

WORK="$TMP_ROOT/work"
mkdir -p "$WORK/.base/.github/scripts/plugin-eval" "$out_dir/okplug"
printf '{}\n' >"$out_dir/okplug/results.json"
cat >"$WORK/.base/.github/scripts/plugin-eval/summarize.mjs" <<'JS'
import { writeFileSync } from "node:fs";
const idx = process.argv.indexOf("--annotation");
writeFileSync(process.argv[idx + 1], "::error title=demo::failed case\n");
console.log("Result: FAIL");
process.exit(1);
JS
mkdir -p "$WORK/.base/plugins/evals/skills/plugin-eval/scripts"
printf 'print("bash ran: n/a")\nprint("VALID")\n' >"$WORK/.base/plugins/evals/skills/plugin-eval/scripts/run-validity.py"
printf 'print("noise")\n' >"$WORK/.base/plugins/evals/skills/plugin-eval/scripts/noise-report.py"
printf 'import { writeFileSync } from "node:fs"; writeFileSync(process.argv[3], "");\n' >"$WORK/.base/.github/scripts/plugin-eval/last-messages.mjs"

: >"$summary"
out="$(cd "$WORK" && SUITES="$(printf 'plugins/okplug\tevals-deterministic\n')" OUT="$out_dir" REDACT="" \
DISPATCHED=true ADVISORY=true RUNS=3 GITHUB_STEP_SUMMARY="$summary" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -eq 0 && "$out" == *"::warning title=demo::failed case"* && -f "$out_dir/okplug/validity.txt" ]]; then
  ok "downgrades dispatched advisory FAIL to warning and writes validity and noise files"
else
  fail "advisory dispatched path failed: rc=$rc out='$out'"
fi

test_harness::report
