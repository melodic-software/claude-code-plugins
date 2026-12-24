#!/usr/bin/env bash
set -e
: "${DIR:=}" "${CASE:=}" "${CASES:=}" "${COMPARE:=}" "${PROBES:=}" "${GITHUB_OUTPUT:=}"
read -ra cases <<<"$CASES"
if [[ -n "$CASE" ]] && [[ "${#cases[@]}" -gt 0 ]]; then
  echo "::error::case and cases cannot both be set"
  exit 1
fi
_eval_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=overlay-bundles.sh
. "$_eval_dir/overlay-bundles.sh"
unset _eval_dir

plugin_name="$(basename "$DIR")"
case "$DIR" in
  plugins/*) checkout="$PWD" ;;
  */plugins/*) checkout="$(cd "${DIR%/plugins/*}" 2>/dev/null && pwd || true)" ;;
  *) checkout="" ;;
esac
checkout_has_bundles=0
if [[ -n "$checkout" && -f .base/scripts/lib/plugin-bundle-manifests.sh ]]; then
  # shellcheck source=scripts/lib/plugin-bundle-manifests.sh
  . .base/scripts/lib/plugin-bundle-manifests.sh
  plugin_bundle_manifests::check "$checkout"
  checkout_has_bundles=$PLUGIN_BUNDLE_MANIFESTS_PRESENT
elif [[ -n "$checkout" && -f "$checkout/scripts/plugin-bundles.txt" ]]; then
  checkout_has_bundles=1
fi
if [[ "$DIR" == .head/* || "$DIR" == */.head/* ]]; then
  bundle_root=".base"
elif ((checkout_has_bundles)); then
  bundle_root="$checkout"
else
  bundle_root=".base"
fi
overlay_plugin_bundles "$DIR" "$plugin_name" "$bundle_root"
eval_dir=$(jq -r '.experimental.evals // "evals"' "$DIR/.claude-plugin/plugin.json" 2>/dev/null || echo evals)
stage_args=()
copy_args=("$DIR")
if [[ "${PROBES:-}" == true ]]; then
  bash .base/.github/scripts/plugin-eval/emit-probes.sh "$DIR"
  eval_dir=probe-evals
  stage_args=(--from probe-evals)
  copy_args+=(evals-deterministic)
fi
python3 .base/plugins/evals/skills/validate/scripts/validate-cases.py "$DIR/$eval_dir"
if [[ "${#cases[@]}" -gt 0 ]]; then
  stage_args+=(--cases "$CASES")
fi
if [[ "$COMPARE" == true ]]; then
  stage_args+=(--read-only)
fi
split=$(node .base/.github/scripts/plugin-eval/deterministic-suite.mjs "$DIR" evals-deterministic "${stage_args[@]}")
echo "$split"
if [[ "$(jq '.kept | length' <<<"$split")" -eq 0 ]]; then
  echo "::error::the suite has no case with deterministic graders only"
  exit 1
fi
copy=$(PLUGIN_BUNDLE_ROOT="$bundle_root" bash .base/.github/scripts/plugin-eval/copy-plugin.sh "${copy_args[@]}")
echo "dir=$copy" >>"$GITHUB_OUTPUT"
