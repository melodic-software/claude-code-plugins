#!/usr/bin/env bash
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
model_id="$(git -C "$here" rev-parse --show-toplevel)/plugins/evals/skills/plugin-eval/scripts/model_id.py"
model=$(python3 -I "$model_id" "${MODEL:-}")
judge_model=$(python3 -I "$model_id" "${JUDGE_MODEL:-}")
echo "::notice::tested model $model, judge $judge_model"
printf 'model=%s\njudge-model=%s\n' "$model" "$judge_model" >>"${GITHUB_OUTPUT:?}"
