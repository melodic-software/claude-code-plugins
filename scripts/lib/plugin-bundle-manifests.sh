# shellcheck shell=bash

plugin_bundle_manifests::list() {
  local root="${1:-.}" f
  if [[ -f "$root/scripts/plugin-bundles.txt" ]]; then
    printf '%s\n' "$root/scripts/plugin-bundles.txt"
  fi
  if [[ -d "$root/scripts/plugin-bundles.d" ]]; then
    (
      LC_ALL=C
      shopt -s nullglob
      for f in "$root/scripts/plugin-bundles.d"/*.txt; do
        [[ -f "$f" ]] && printf '%s\n' "$f"
      done
    )
  fi
}

plugin_bundle_manifests::check() {
  PLUGIN_BUNDLE_MANIFESTS_PRESENT=0
  local root="${1:-.}" first=""
  IFS= read -r first < <(plugin_bundle_manifests::list "$root") || true
  [[ -n "$first" ]] && PLUGIN_BUNDLE_MANIFESTS_PRESENT=1
  return 0
}

plugin_bundle_manifests::exists() {
  plugin_bundle_manifests::check "${1:-.}"
  ((PLUGIN_BUNDLE_MANIFESTS_PRESENT))
}

plugin_bundle_manifests::list_with_legacy() {
  local root="${1:-.}"
  plugin_bundle_manifests::list "$root"
  if [[ -f "$root/scripts/shared-copies.txt" ]]; then
    printf '%s\n' "$root/scripts/shared-copies.txt"
  fi
}

plugin_bundle_manifests::check_active() {
  PLUGIN_BUNDLE_MANIFESTS_ACTIVE=0
  local root="${1:-.}" f
  while IFS= read -r f; do
    [[ -n "$f" ]] || continue
    if grep -qE '^[[:space:]]*[^[:space:]#]' "$f"; then
      PLUGIN_BUNDLE_MANIFESTS_ACTIVE=1
      return 0
    fi
  done < <(plugin_bundle_manifests::list_with_legacy "$root")
  return 0
}

plugin_bundle_manifests::has_entries() {
  plugin_bundle_manifests::check_active "${1:-.}"
  ((PLUGIN_BUNDLE_MANIFESTS_ACTIVE))
}

plugin_bundle_manifests::cat() {
  local root="${1:-.}" f
  while IFS= read -r f; do
    [[ -n "$f" ]] || continue
    cat "$f"
    printf '\n'
  done < <(plugin_bundle_manifests::list "$root")
}
