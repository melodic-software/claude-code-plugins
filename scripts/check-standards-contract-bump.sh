#!/usr/bin/env bash
set -euo pipefail
shopt -s inherit_errexit

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$script_dir/.."
# shellcheck source=lib/gate-entry.sh
. "$script_dir/lib/gate-entry.sh" || exit 2
# shellcheck source=lib/changelog-fragments.sh
. "$script_dir/lib/changelog-fragments.sh" || exit 2
# shellcheck source=lib/plugin-bundle-manifests.sh
. "$script_dir/lib/plugin-bundle-manifests.sh" || exit 2

home="docs/contracts/standards"
src="$home/README.md"
schema="schemas/standards/standards.schema.json"

base="${1:-}"
if [[ -z "$base" ]]; then
  echo "usage: check-standards-contract-bump.sh <base-ref>" >&2
  exit 2
fi
gate_entry::require_base "$base" "error: base ref $base does not resolve to a commit."
if ! mb="$(git merge-base "$base" HEAD)"; then
  echo "error: 'git merge-base $base HEAD' failed (no common ancestor, or history not fetched deeply enough); refusing to pass without checking." >&2
  exit 2
fi

frontmatter_version() {
  awk '/^standards-contract:/ {print $2; exit}'
}

if git diff --quiet "$mb" -- "$src" "$schema"; then
  echo "Contract unchanged vs $base; no version bumps required."
  exit 0
fi
stale=0
stale_fragment=""

base_contract=""
if base_src=$(git show "$mb:$src" 2>/dev/null); then
  base_contract=$(frontmatter_version <<<"$base_src")
fi
head_contract=$(frontmatter_version <"$src")
if [[ -n "$base_contract" && "$head_contract" == "$base_contract" ]]; then
  echo "STALE CONTRACT VERSION: $src changed vs $base but its standards-contract frontmatter is still $head_contract" >&2
  stale=1
fi

manifest_dump="$({
  if [[ -f "$script_dir/sync-shared-copies.sh" && -f "scripts/shared-copies.txt" ]]; then
    bash "$script_dir/sync-shared-copies.sh" --print-manifest
  fi
  plugin_bundle_manifests::check .
  if [[ -f "$script_dir/assemble-plugins.sh" ]] && ((PLUGIN_BUNDLE_MANIFESTS_PRESENT)); then
    bash "$script_dir/assemble-plugins.sh" --print-manifest
  fi
})"
carriers=()
while IFS= read -r copy; do
  [[ -n "$copy" ]] && carriers+=("$copy")
done < <(awk -F'\t' -v s="$src" '$1 == "src" { on = ($2 == s) } on && $1 == "copy" { print $2 }' <<<"$manifest_dump" | LC_ALL=C sort -u)
if ((${#carriers[@]} == 0)); then
  echo "error: neither scripts/shared-copies.txt nor scripts/plugin-bundles.d/*.txt registers a copy of $src." >&2
  exit 2
fi
for copy in "${carriers[@]}"; do
  rest="${copy#plugins/}"
  plugin="${rest%%/*}"
  manifest="plugins/$plugin/.claude-plugin/plugin.json"
  base_version=$(git show "$mb:$manifest" 2>/dev/null | jq -r '.version // empty' || true)
  [[ -n "$base_version" ]] || continue
  head_version=$(jq -r '.version // empty' "$manifest")
  rc=0
  # shellcheck disable=SC2310  # false-positive: the non-zero return IS the answer; rc 2 exits below
  changelog_fragments::bump_delivered "$mb" "$plugin" "$base_version" "$head_version" || rc=$?
  ((rc < 2)) || exit 2
  # shellcheck disable=SC2310  # false-positive: the non-zero return IS the answer; bump_delivered already read the list
  if ((rc == 1)) && changelog_fragments::in_mode "$plugin"; then
    echo "STALE VERSION: $src changed vs $base but $plugin, in fragment mode, has no major, minor or patch fragment for it" >&2
    echo "  Run scripts/new-changelog-fragment.sh $plugin patch." >&2
    stale=1
    stale_fragment=1
  elif ((rc == 1)); then
    echo "STALE VERSION: $src changed vs $base but $manifest is still $head_version" >&2
    stale=1
  fi
done

if ((stale)); then
  echo "Bump the standards-contract frontmatter and bump every carrying plugin${stale_fragment:+ not in fragment mode}." >&2
  echo "For a bump that only carries the sync, the CHANGELOG entry is: Shared \`$(basename "$src")\` synced (<link to the change>); no change to this plugin's reference." >&2
  if [[ -n "$stale_fragment" ]]; then
    echo "A carrying plugin in fragment mode takes a patch fragment instead (the command above), with that line under ### Changed; the release pull request bumps its version (ADR 0048)." >&2
  fi
  exit 1
fi
echo "Contract changed vs $base with frontmatter and every carrying plugin bumped."
