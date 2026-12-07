#!/usr/bin/env bash
# shellcheck disable=SC2310 # verified intentionally returns non-zero in || stop guards
set -euo pipefail

WIN="${WIN:-}"
A_SUM="${A_SUM:-}"
A2_SUM="${A2_SUM:-}"
B_SUM="${B_SUM:-}"
EDIT_SUM="${EDIT_SUM:-}"
PROPOSE="${PROPOSE:-}"
PROCEED="${PROCEED:-}"
PROPOSAL="${PROPOSAL:-}"
SCAN="${SCAN:-}"
GITHUB_STEP_SUMMARY="${GITHUB_STEP_SUMMARY:-}"
GITHUB_OUTPUT="${GITHUB_OUTPUT:-}"

stop() {
  echo "gate: $1: $2" | tee -a "$GITHUB_STEP_SUMMARY"
  exit 0
}
verified() {
  local dir="$WIN/$1" want=$2 manifest_sum
  [[ -f "$dir/manifest.sha256" ]] || return 1
  manifest_sum=$(sha256sum <"$dir/manifest.sha256")
  [[ $want =~ ^[0-9a-f]{64}$ ]] && [[ "${manifest_sum%% *}" == "$want" ]] && (cd "$dir" && sha256sum --check --strict --quiet manifest.sha256)
}
verified a "$A_SUM" || stop measure-baseline "pass a left no verified result"
verified a2 "$A2_SUM" || stop measure-baseline-again "pass a2 left no verified result"
args=(--a "$WIN/a/results.json" --a2 "$WIN/a2/results.json"
  --health "$WIN/a/summary.md" --health "$WIN/a2/summary.md"
  --validity "$WIN/a/validity.txt" --validity "$WIN/a2/validity.txt")
if [[ "$PROCEED" == true ]]; then
  [[ -n "$PROPOSAL" ]] || stop proposal "the model step returned no edit (generate-edit: $PROPOSE)"
  [[ "$SCAN" == success ]] || stop scan "the scan job refused the edit or did not finish; its summary names why"
  edit_file_sum=$(sha256sum <"$WIN/edit.patch" 2>/dev/null) || edit_file_sum=""
  [[ "${edit_file_sum%% *}" == "$EDIT_SUM" ]] || stop scan "edit.patch does not match the SHA-256 the scan job recorded"
  verified b "$B_SUM" || stop measure-edit "pass b left no verified result"
  args+=(--edit "$WIN/b/results.json" --health "$WIN/b/summary.md" --validity "$WIN/b/validity.txt")
fi
status=0
python3 .base/plugins/evals/skills/plugin-eval/scripts/win-test.py "${args[@]}" >"$WIN/win-test.txt" || status=$?
{
  echo '```text'
  cat "$WIN/win-test.txt"
  echo '```'
} >>"$GITHUB_STEP_SUMMARY"
cat "$WIN/win-test.txt"
if [[ "$status" == 0 ]] && [[ "$PROCEED" == true ]]; then
  echo "win=true" >>"$GITHUB_OUTPUT"
elif [[ "$status" == 0 ]]; then
  stop baseline "win-test.py let the baseline proceed but the generate-edit job did not record it"
elif [[ "$status" != 1 ]]; then
  echo "gate: win-test: win-test.py exited $status, a pass file it could not read; the step log names it" | tee -a "$GITHUB_STEP_SUMMARY"
  exit 1
fi
