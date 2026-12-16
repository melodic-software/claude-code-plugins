#!/usr/bin/env bash
# shellcheck disable=SC2153,SC2154,SC2292 # the step's body verbatim; the step env sets DIR, CASE, CASES, COMPARE and PROBES, and the runner GITHUB_OUTPUT
set -e
read -ra cases <<<"$CASES"
if [ -n "$CASE" ] && [ "${#cases[@]}" -gt 0 ]; then
  echo "::error::case and cases cannot both be set"
  exit 1
fi
eval_dir=$(jq -r '.experimental.evals // "evals"' "$DIR/.claude-plugin/plugin.json" 2>/dev/null || echo evals)
stage_args=()
copy_args=("$DIR")
if [ "${PROBES:-}" = true ]; then
  bash .base/.github/scripts/plugin-eval/emit-probes.sh "$DIR"
  eval_dir=probe-evals
  stage_args=(--from probe-evals)
  copy_args+=(evals-deterministic)
fi
python3 .base/plugins/evals/skills/validate/scripts/validate-cases.py "$DIR/$eval_dir"
if [ "${#cases[@]}" -gt 0 ]; then
  stage_args+=(--cases "$CASES")
fi
if [ "$COMPARE" = true ]; then
  stage_args+=(--read-only)
fi
split=$(node .base/.github/scripts/plugin-eval/deterministic-suite.mjs "$DIR" evals-deterministic "${stage_args[@]}")
echo "$split"
if [ "$(jq '.kept | length' <<<"$split")" -eq 0 ]; then
  echo "::error::the suite has no case with deterministic graders only"
  exit 1
fi
copy=$(bash .base/.github/scripts/plugin-eval/copy-plugin.sh "${copy_args[@]}")
echo "dir=$copy" >>"$GITHUB_OUTPUT"
