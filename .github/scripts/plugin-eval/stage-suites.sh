#!/usr/bin/env bash
set -e
: "${LIST:=}" "${ROOT:=}" "${DETERMINISTIC:=}" "${CASES:=}" "${RUN_STAGE_HOOKS:=}" "${CALIBRATE:=}" "${PROBES:=}" "${CASE:=}" "${TAGS:=}" "${ABLATION:=}" "${ALLOW_TOOLS:=}" "${GITHUB_OUTPUT:=}"
if [[ "${CALIBRATE:-}" == true ]]; then
  if [[ "$DETERMINISTIC" == true ]]; then
    echo "::error::calibrate mode scores llm graders, so it cannot run deterministic-only; no eval runs"
    exit 1
  fi
  if [[ "${TAGS:-}" =~ [^[:space:]] ]]; then
    echo "::error::calibrate mode selects source cases with case or cases, not tag; no eval runs"
    exit 1
  fi
fi
from=()
if [[ "${PROBES:-}" == true ]]; then
  if [[ "${CALIBRATE:-}" == true ]]; then
    echo "::error::probes runs in suite and compare modes, not calibrate; no eval runs"
    exit 1
  fi
  if [[ "${ABLATION:-none}" != none ]]; then
    echo "::error::probes runs with ablation none, since a skill cannot fire in the no-plugin arm; no eval runs"
    exit 1
  fi
  if [[ "${ALLOW_TOOLS:-}" =~ [^[:space:]] ]]; then
    echo "::error::probes removes tools so the run measures only whether a skill fires, so allow-tools must be empty; no eval runs"
    exit 1
  fi
  if [[ -z "${CASE//[*?[:space:]]/}" ]] && ! [[ "${CASES:-}${TAGS:-}" =~ [^[:space:]] ]]; then
    echo "::error::a probes run needs cases, tag, or a case that is more than wildcards; no eval runs"
    exit 1
  fi
  from=(--from probe-evals)
fi
_eval_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=overlay-bundles.sh
. "$_eval_dir/overlay-bundles.sh"
unset _eval_dir

root_has_bundles=0
if [[ -f .base/scripts/lib/plugin-bundle-manifests.sh ]]; then
  # shellcheck source=scripts/lib/plugin-bundle-manifests.sh
  . .base/scripts/lib/plugin-bundle-manifests.sh
  plugin_bundle_manifests::check "$ROOT"
  root_has_bundles=$PLUGIN_BUNDLE_MANIFESTS_PRESENT
elif [[ -f "$ROOT/scripts/plugin-bundles.txt" ]]; then
  root_has_bundles=1
fi
if [[ "$ROOT" == .head || "$ROOT" == */.head ]]; then
  BUNDLE_ROOT=".base"
elif ((root_has_bundles)); then
  BUNDLE_ROOT="$ROOT"
else
  BUNDLE_ROOT=".base"
fi

staged=""
while IFS= read -r plugin; do
  [[ -n "$plugin" ]] || continue
  dir="$ROOT/$plugin"
  overlay_plugin_bundles "$dir" "$(basename "$plugin")" "$BUNDLE_ROOT"
  eval_dir=$(jq -r '.experimental.evals // "evals"' "$dir/.claude-plugin/plugin.json" 2>/dev/null || echo evals)
  if [[ "${PROBES:-}" == true ]]; then
    bash .base/.github/scripts/plugin-eval/emit-probes.sh "$dir"
    eval_dir=probe-evals
  fi
  if [[ ! -d "$dir/$eval_dir" ]]; then
    echo "::notice::$plugin has no eval suite; skipped."
    continue
  fi
  echo "== validate $plugin/$eval_dir"
  if ! python3 .base/plugins/evals/skills/validate/scripts/validate-cases.py "$dir/$eval_dir"; then
    echo "::error::$plugin/$eval_dir does not pass validate-cases.py, so no eval runs"
    exit 1
  fi
  if [[ "${RUN_STAGE_HOOKS:-}" == true ]]; then
    bash .base/.github/scripts/plugin-eval/run-stage-hook.sh "$dir" "$eval_dir" "$plugin"
  fi
  if [[ "$DETERMINISTIC" == true ]]; then
    args=()
    if [[ "${CASES:-}" =~ [^[:space:]] ]]; then
      args=(--cases "$CASES")
    fi
    split=$(node .base/.github/scripts/plugin-eval/deterministic-suite.mjs "$dir" evals-deterministic "${from[@]}" "${args[@]}")
    echo "$split"
    if [[ "$(jq '.kept | length' <<<"$split")" -eq 0 ]]; then
      echo "::notice::$plugin has no case with deterministic graders only; skipped."
      continue
    fi
    eval_dir=evals-deterministic
  elif [[ "${CASES:-}" =~ [^[:space:]] ]]; then
    split=$(node .base/.github/scripts/plugin-eval/deterministic-suite.mjs "$dir" evals-selected "${from[@]}" --cases "$CASES" --keep-judged)
    echo "$split"
    eval_dir=evals-selected
  fi
  if [[ "${CALIBRATE:-}" == true ]]; then
    out="${CALIBRATE_ROOT:-$HOME/.ep-calibrate}/$(basename "$plugin")"
    rm -rf "${out:?}"
    build=(--suite "$dir/$eval_dir" --out "$out")
    if [[ -n "${CASE:-}" ]]; then build+=("--case=$CASE"); fi
    echo "== calibrate-judge build $plugin/$eval_dir"
    if ! python3 .base/plugins/evals/skills/plugin-eval/scripts/calibrate-judge.py build "${build[@]}"; then
      echo "::error::calibrate-judge.py build wrote no calibration suite for $plugin/$eval_dir (no labeled sample in the selected cases, or the generated suite failed validation); no eval runs"
      exit 1
    fi
    if [[ -f "$dir/$eval_dir/judge-model" ]]; then cp "$dir/$eval_dir/judge-model" "$out/evals/judge-model"; fi
    staged+="$out"$'\t'evals$'\n'
    continue
  fi
  dir=$(PLUGIN_BUNDLE_ROOT="$BUNDLE_ROOT" bash .base/.github/scripts/plugin-eval/copy-plugin.sh "$dir" "$eval_dir")
  staged+="$dir"$'\t'"$eval_dir"$'\n'
done <<<"$LIST"
if [[ -z "$staged" ]]; then
  echo "go=false" >>"$GITHUB_OUTPUT"
  exit 0
fi
{
  echo "go=true"
  echo "suites<<EOF"
  printf '%s' "$staged"
  echo "EOF"
} >>"$GITHUB_OUTPUT"
