#!/usr/bin/env bash
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
model_id="$(git -C "$here" rev-parse --show-toplevel)/plugins/evals/skills/plugin-eval/scripts/model_id.py"
model=$(python3 -I "$model_id" "${MODEL:-}")
judge_model=$(python3 -I "$model_id" "${JUDGE_MODEL:-${EVAL_JUDGE_MODEL:-}}")
# When the default judge is of the tested family, another family judges:
# https://platform.claude.com/docs/en/test-and-evaluate/develop-tests
if [[ -z "${JUDGE_MODEL:-}" && "${judge_model%%-[0-9]*}" == "${model%%-[0-9]*}" ]]; then
  judge_model=$(python3 -I "$model_id" sonnet)
fi
echo "::notice::tested model $model, judge $judge_model"
printf 'model=%s\njudge-model=%s\n' "$model" "$judge_model" >>"${GITHUB_OUTPUT:?}"
