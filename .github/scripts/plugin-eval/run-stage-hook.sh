#!/usr/bin/env bash
# Runs a plugin suite's evals stage.sh hook when it has one; a failing hook stops the run.
set -e
dir=${1:?usage: run-stage-hook.sh <plugin-dir> [<eval-dir>] [<label>]}
eval_dir=${2:-$(jq -r '.experimental.evals // "evals"' "$dir/.claude-plugin/plugin.json" 2>/dev/null || echo evals)}
label=${3:-$dir}/$eval_dir
[[ -f "$dir/$eval_dir/stage.sh" ]] || exit 0
echo "== stage $label"
if ! bash "$dir/$eval_dir/stage.sh"; then
  echo "::error::$label/stage.sh failed, so no eval runs"
  exit 1
fi
