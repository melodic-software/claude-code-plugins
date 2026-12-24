# shellcheck shell=bash

node_file_deps::normpath() {
  local -a kept=() parts=()
  local part
  IFS=/ read -r -a parts <<<"$1"
  for part in "${parts[@]}"; do
    case "$part" in
      "" | .) ;;
      ..) [[ ${#kept[@]} -gt 0 ]] && unset 'kept[${#kept[@]}-1]' ;;
      *) kept+=("$part") ;;
    esac
  done
  local IFS=/
  printf '%s\n' "${kept[*]}"
}

node_file_deps::dirs() {
  local dep
  while IFS= read -r dep; do
    [[ -z "$dep" ]] || node_file_deps::normpath "$1/$dep"
  done < <(jq -r '[.dependencies, .devDependencies] | map(. // {}) | add | to_entries[]
      | select(.value | startswith("file:")) | .value | ltrimstr("file:")' "$1/package.json" | tr -d '\r')
}
