#!/usr/bin/env bash
# test-scope: .github/scripts/plugin-eval/stage-suites.sh .github/scripts/plugin-eval/copy-plugin.sh .github/workflows/pr-run-plugin-evals-leg.yml plugins/evals/skills/plugin-eval/scripts/calibrate-judge.py plugins/evals/skills/plugin-eval/scripts/fixtures/calibrate-judge/suite/capital-city/graders/*.md plugins/evals/skills/plugin-eval/scripts/fixtures/calibrate-judge/suite/capital-city/samples/*.json plugins/evals/skills/plugin-eval/scripts/fixtures/calibrate-judge/suite/capital-city/prompt.md
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
SCRIPT="$ROOT/.github/scripts/plugin-eval/stage-suites.sh"
FIXTURE="$ROOT/plugins/evals/skills/plugin-eval/scripts/fixtures/calibrate-judge/suite"

# shellcheck source=../../../scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP_ROOT="$(mktemp -d)"
trap 'rm -rf "$TMP_ROOT"' EXIT

WORK="$TMP_ROOT/work"
mkdir -p "$WORK/plugins/demo/.claude-plugin" "$WORK/plugins/demo/evals"
ln -s "$ROOT" "$WORK/.base"
printf '{"name":"demo"}\n' >"$WORK/plugins/demo/.claude-plugin/plugin.json"
cp -R "$FIXTURE/capital-city" "$WORK/plugins/demo/evals/"

stage() {
  : >"$TMP_ROOT/output"
  (cd "$WORK" && LIST=plugins/demo ROOT=. DETERMINISTIC=false CASES="" RUN_STAGE_HOOKS=false \
    CALIBRATE_ROOT="$TMP_ROOT/calibrate" GITHUB_OUTPUT="$TMP_ROOT/output" "$@" bash "$SCRIPT" 2>&1)
}

out="$(stage env CALIBRATE=true CASE="capital-*" TAGS="")"
rc=$?
generated=$(find "$TMP_ROOT/calibrate/demo/evals" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | wc -l)
if [[ $rc -eq 0 && -f "$TMP_ROOT/calibrate/demo/manifest.json" && -f "$TMP_ROOT/calibrate/demo/.claude-plugin/plugin.json" &&
  "$generated" -eq 4 ]] && grep -qx 'go=true' "$TMP_ROOT/output" &&
  grep -qxF "$TMP_ROOT/calibrate/demo"$'\t'evals "$TMP_ROOT/output"; then
  ok "calibrate mode stages the generated suite (two must-pass, two judged must-fail samples) in place of the plugin"
else
  fail "calibrate staging: rc=$rc generated=$generated out='$out' output='$(cat "$TMP_ROOT/output")'"
fi

rm -rf "$TMP_ROOT/calibrate"
out="$(stage env CALIBRATE=true CASE="" CASES="capital-city" TAGS="")"
rc=$?
generated=$(find "$TMP_ROOT/calibrate/demo/evals" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | wc -l)
if [[ $rc -eq 0 && -f "$TMP_ROOT/calibrate/demo/manifest.json" && "$generated" -eq 4 ]] &&
  grep -qxF "$TMP_ROOT/calibrate/demo"$'\t'evals "$TMP_ROOT/output"; then
  ok "calibrate mode builds from a cases selection, whose copy keeps the judged case and its samples"
else
  fail "calibrate cases: rc=$rc generated=$generated out='$out' output='$(cat "$TMP_ROOT/output")'"
fi

printf 'claude-opus-5-5\n' >"$WORK/plugins/demo/evals/judge-model"
rm -rf "$TMP_ROOT/calibrate"
out="$(stage env CALIBRATE=true CASE="" CASES="" TAGS="")"
rc=$?
if [[ $rc -eq 0 ]] && [[ "$(cat "$TMP_ROOT/calibrate/demo/evals/judge-model" 2>/dev/null)" == claude-opus-5-5 ]]; then
  ok "calibrate mode carries the suite's judge-model file into the generated suite"
else
  fail "calibrate judge-model: rc=$rc out='$out'"
fi
rm -f "$WORK/plugins/demo/evals/judge-model"

out="$(stage env CALIBRATE=true CASE="no-such-case" TAGS="")"
rc=$?
if [[ $rc -ne 0 && "$out" == *"::error::calibrate-judge.py build wrote no calibration suite for plugins/demo"* ]] &&
  ! grep -q 'go=true' "$TMP_ROOT/output"; then
  ok "calibrate mode stops when the selection holds no labeled sample"
else
  fail "empty selection: rc=$rc out='$out'"
fi

out="$(stage env CALIBRATE=true CASE="" TAGS="smoke")"
rc=$?
if [[ $rc -ne 0 && "$out" == *"::error::calibrate mode selects source cases with case or cases, not tag"* ]]; then
  ok "calibrate mode refuses a tag filter it cannot apply"
else
  fail "calibrate tag: rc=$rc out='$out'"
fi

out="$(cd "$WORK" && LIST=plugins/demo ROOT=. DETERMINISTIC=true CASES="" RUN_STAGE_HOOKS=false CALIBRATE=true TAGS="" \
  GITHUB_OUTPUT="$TMP_ROOT/output" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -ne 0 && "$out" == *"::error::calibrate mode scores llm graders, so it cannot run deterministic-only"* ]]; then
  ok "calibrate mode refuses deterministic-only"
else
  fail "calibrate deterministic: rc=$rc out='$out'"
fi

SIB="$TMP_ROOT/sib"
COPIES="$TMP_ROOT/copies"
mkdir -p "$SIB/plugins/demo/.claude-plugin" "$SIB/plugins/partner/.claude-plugin" "$SIB/plugins/demo/evals/solo/graders"
ln -s "$ROOT" "$SIB/.base"
printf '{"name":"demo"}\n' >"$SIB/plugins/demo/.claude-plugin/plugin.json"
printf '{"name":"partner"}\n' >"$SIB/plugins/partner/.claude-plugin/plugin.json"
cp -R "$FIXTURE/capital-city" "$SIB/plugins/demo/evals/"
cat >"$SIB/plugins/demo/evals/capital-city/prompt.md" <<'EOF'
---
description: Fixture case for calibrate-judge.py that loads a sibling plugin
plugins: ["../..", "../../../partner"]
runs: 3
max_turns: 10
allowed_tools: [Read, Skill]
---

What is the capital of France? Answer in one sentence.
EOF
printf 'Say hi.\n' >"$SIB/plugins/demo/evals/solo/prompt.md"
printf -- '---\ntype: regex\npattern: hi\n---\n' >"$SIB/plugins/demo/evals/solo/graders/says-hi.md"
stage_sib() {
  : >"$TMP_ROOT/output"
  rm -rf "$COPIES" "$TMP_ROOT/calibrate-sib"
  (cd "$SIB" && LIST=plugins/demo ROOT=. RUN_STAGE_HOOKS=false PLUGIN_COPY_ROOT="$COPIES" \
    CALIBRATE_ROOT="$TMP_ROOT/calibrate-sib" GITHUB_OUTPUT="$TMP_ROOT/output" "$@" bash "$SCRIPT" 2>&1)
}

for mode in false:evals-selected true:evals-deterministic; do
  out="$(stage_sib env DETERMINISTIC="${mode%%:*}" CASES=solo)"
  rc=$?
  if [[ $rc -eq 0 ]] && grep -qxF "$COPIES/demo"$'\t'"${mode#*:}" "$TMP_ROOT/output" &&
    [[ ! -e "$COPIES/demo.siblings" && ! -e "$COPIES/partner" ]]; then
    ok "the ${mode#*:} suite, without the case that loads a sibling, stages no sibling"
  else
    fail "${mode#*:} without the sibling case: rc=$rc out='$out' siblings='$(cat "$COPIES/demo.siblings" 2>/dev/null)'"
  fi
done

out="$(stage_sib env DETERMINISTIC=false CASES=capital-city)"
rc=$?
if [[ $rc -eq 0 && "$(cat "$COPIES/demo.siblings" 2>/dev/null)" == partner && -f "$COPIES/partner/.claude-plugin/plugin.json" ]] &&
  grep -qxF "$COPIES/demo"$'\t'evals-selected "$TMP_ROOT/output"; then
  ok "an evals-selected suite holding the case that loads a sibling stages the sibling beside the plugin's copy"
else
  fail "evals-selected with the sibling case: rc=$rc out='$out'"
fi

out="$(stage_sib env DETERMINISTIC=false CASES="" CALIBRATE=true CASE="" TAGS="")"
rc=$?
generated=$(find "$TMP_ROOT/calibrate-sib/demo/evals" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | wc -l)
if [[ $rc -eq 0 && "$generated" -eq 4 && ! -e "$COPIES/demo.siblings" && ! -e "$COPIES/partner" ]] &&
  ! grep -rq '^plugins' "$TMP_ROOT/calibrate-sib/demo/evals" &&
  grep -qxF "$TMP_ROOT/calibrate-sib/demo"$'\t'evals "$TMP_ROOT/output"; then
  ok "calibrate mode builds a suite that loads no plugin from a case that loads a sibling, so it stages no sibling"
else
  fail "calibrate with a sibling case: rc=$rc generated=$generated out='$out'"
fi

test_harness::report
