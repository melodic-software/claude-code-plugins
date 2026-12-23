#!/usr/bin/env bash
# test-scope: .github/scripts/plugin-eval/summarize-results.sh .github/workflows/pr-run-plugin-evals-leg.yml
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
SCRIPT="$ROOT/.github/scripts/plugin-eval/summarize-results.sh"

# shellcheck source=scripts/lib/test-harness.sh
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
runner_temp="$TMP_ROOT/runner-temp-advisory"
mkdir -p "$runner_temp"
out="$(cd "$WORK" && SUITES="$(printf 'plugins/okplug\tevals-deterministic\n')" OUT="$out_dir" REDACT="" \
DISPATCHED=true ADVISORY=true RUNS=3 RUNNER_TEMP="$runner_temp" GITHUB_STEP_SUMMARY="$summary" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -eq 0 && "$out" == *"::warning title=demo::failed case"* && -f "$out_dir/okplug/validity.txt" ]] &&
  [[ "$(cat "$runner_temp/eval-verdict-failed" 2>/dev/null)" == "eval-verdict" ]]; then
  ok "downgrades dispatched advisory FAIL to warning, writes validity/noise, and still records verdict failure marker"
else
  fail "advisory dispatched path failed: rc=$rc out='$out' marker='$(cat "$runner_temp/eval-verdict-failed" 2>/dev/null || true)'"
fi

: >"$summary"
runner_temp_non_adv="$TMP_ROOT/runner-temp-non-advisory"
mkdir -p "$runner_temp_non_adv"
out="$(cd "$WORK" && SUITES="$(printf 'plugins/okplug\tevals-deterministic\n')" OUT="$out_dir" REDACT="" \
DISPATCHED=true ADVISORY=false RUNS=3 RUNNER_TEMP="$runner_temp_non_adv" GITHUB_STEP_SUMMARY="$summary" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -eq 1 && "$out" == *"::error title=demo::failed case"* ]] &&
  [[ "$(cat "$runner_temp_non_adv/eval-verdict-failed" 2>/dev/null)" == "eval-verdict" ]]; then
  ok "fails non-advisory dispatched FAIL with exit 1, ::error annotation, and verdict failure marker"
else
  fail "non-advisory dispatched path failed: rc=$rc out='$out'"
fi

mkdir -p "$TMP_ROOT/ep/evals-plugin" "$out_dir/evals-plugin"
printf 'evals\n' >"$TMP_ROOT/ep/evals-plugin.name"
echo "exit 1" >"$out_dir/evals-plugin/exit-code"
renamed="$(printf '%s\tevals-selected\n' "$TMP_ROOT/ep/evals-plugin")"
: >"$summary"
out="$(SUITES="$renamed" OUT="$out_dir" REDACT="" DISPATCHED=false ADVISORY=false RUNS=1 \
  GITHUB_STEP_SUMMARY="$summary" bash "$SCRIPT" 2>&1)"
if [[ "$out" == *"::error title=Plugin eval did not run%3A evals::No result was written (exit 1)."* ]] &&
  grep -qxF '### Plugin eval: evals' "$summary"; then
  ok "a renamed copy's missing result is reported under the plugin's own name"
else
  fail "renamed copy, no result: out='$out' summary='$(cat "$summary")'"
fi

cat >"$WORK/.base/.github/scripts/plugin-eval/summarize.mjs" <<'JS'
import { writeFileSync } from "node:fs";
writeFileSync(process.argv[process.argv.indexOf("--annotation") + 1], "");
console.log(`plugin ${process.argv[process.argv.indexOf("--plugin") + 1]}`);
JS
printf '{}\n' >"$out_dir/evals-plugin/results.json"
: >"$summary"
out="$(cd "$WORK" && SUITES="$renamed" OUT="$out_dir" REDACT="" DISPATCHED=true ADVISORY=false RUNS=3 \
  RUNNER_TEMP="$TMP_ROOT/runner-temp-renamed" GITHUB_STEP_SUMMARY="$summary" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -eq 0 ]] && grep -qxF 'plugin evals' "$summary" && [[ -f "$out_dir/evals-plugin/validity.txt" && ! -e "$out_dir/evals" ]]; then
  ok "a renamed copy's result is read from the copy's folder and summarized under the plugin's own name"
else
  fail "renamed copy: rc=$rc out='$out' summary='$(cat "$summary")'"
fi

cat >"$WORK/.base/.github/scripts/plugin-eval/summarize.mjs" <<'JS'
import { writeFileSync } from "node:fs";
const idx = process.argv.indexOf("--annotation");
writeFileSync(process.argv[idx + 1], "");
console.log("Result: PASS");
process.exit(0);
JS
: >"$summary"
runner_temp_pass="$TMP_ROOT/runner-temp-pass"
mkdir -p "$runner_temp_pass"
out="$(cd "$WORK" && SUITES="$(printf 'plugins/okplug\tevals-deterministic\n')" OUT="$out_dir" REDACT="" \
DISPATCHED=true ADVISORY=false RUNS=3 RUNNER_TEMP="$runner_temp_pass" GITHUB_STEP_SUMMARY="$summary" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -eq 0 && ! -e "$runner_temp_pass/eval-verdict-failed" ]]; then
  ok "passing dispatched suite exits 0 and writes no verdict failure marker"
else
  fail "passing dispatched path failed: rc=$rc out='$out'"
fi

test_harness::report
