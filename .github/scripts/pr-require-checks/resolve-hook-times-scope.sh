#!/usr/bin/env bash
set -euo pipefail

# shellcheck source=scripts/lib/plugin-hook-assets.sh
. scripts/lib/plugin-hook-assets.sh

github_output="${GITHUB_OUTPUT:?GITHUB_OUTPUT is required}"
case "${GITHUB_EVENT_NAME:-}" in
  merge_group | pull_request) ;;
  *)
    echo "applies=true" >>"$github_output"
    exit 0
    ;;
esac

assets="$(mktemp)"
trap 'rm -f "$assets"' EXIT
mapfile -t inputs < <(plugin_hook_assets::inputs)
inputs+=(lefthook.yml .lefthook lib scripts/lib scripts/pre-push-branch-checks.sh scripts/check-changelog-fragments.sh
  'plugins/*/lib/*' 'plugins/*/git-hooks/*' .github/actions/pr-require-checks/check-hook-budget-linux
  .github/actions/pr-require-checks/check-hook-budget-windows .github/scripts/pr-require-checks/install-hook-linters.sh)
for entries in plugins/*/git-hooks/entries.json; do
  [[ -f "$entries" ]] || continue
  plugin_hook_assets::list "$entries" >"$assets"
  while IFS= read -r -d '' asset; do inputs+=("${entries%/git-hooks/*}/$asset"); done <"$assets"
done
applies=true
if git diff --quiet "${DIFF_BASE:-HEAD^1}" HEAD -- "${inputs[@]}" ':!*.md' ':!*.test.*'; then applies=false; fi
echo "applies=$applies" >>"$github_output"
