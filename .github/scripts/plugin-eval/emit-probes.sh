#!/usr/bin/env bash
# Writes <plugin-dir>/probe-evals, one eval case per probe in <plugin-dir>/probes/*.json.
set -euo pipefail
dir=${1:?usage: emit-probes.sh <plugin-dir>}
if ! compgen -G "$dir/probes/*.json" >/dev/null; then
  echo "::error::$dir has no probes/*.json, so there is no invocation probe to run"
  exit 1
fi
if ! bash .base/plugins/skill-quality/scripts/measure-invocation.sh emit-plugin-eval --runs 3 "$dir/probes" "$dir/probe-evals"; then
  echo "::error::measure-invocation.sh emit-plugin-eval wrote no probe cases for $dir, so no eval runs"
  exit 1
fi
