# shellcheck shell=bash

shell_portability_scope::is_extensionless_script() {
  local first_line=""
  local shell_shebang='^#![[:blank:]]*/([^[:space:]]*/)?(env[[:blank:]]+(-S[[:blank:]]*)?([^[:space:]]*/)?)?(bash|dash|sh)([[:space:]]|$)'
  [[ "${1##*/}" != *.* && -f "$1" ]] || return 1
  IFS= read -r first_line <"$1"
  [[ "$first_line" =~ $shell_shebang ]]
}

shell_portability_scope::is_registered_copy() {
  local registry=scripts/cross-plugin-source-registry.txt
  local path_in_plugin line
  [[ "$1" == plugins/*/* && -r "$registry" ]] || return 1
  path_in_plugin="${1#plugins/*/}"
  while IFS= read -r line; do
    [[ -n "$line" && "$line" != \#* && "$path_in_plugin" == "$line" ]] && return 0
  done <"$registry"
  return 1
}

shell_portability_scope::includes() {
  case "$1" in
    */vendor/* | */evals/*) return 1 ;;
    *.sh | *.bash | *.awk | *.jq | plugins/*/skills/*.md | plugins/*/reference/*.md) ;;
    *) shell_portability_scope::is_extensionless_script "$1" || return 1 ;;
  esac
  ! shell_portability_scope::is_registered_copy "$1"
}
