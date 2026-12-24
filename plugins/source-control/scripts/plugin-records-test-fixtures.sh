# shellcheck shell=bash

write_claude_stub() {
  cat >"$1/claude" <<'STUB'
#!/usr/bin/env bash
set -uo pipefail
printf '%s\n' "$*" >>"$STUB_CALL_LOG"

stub_native_pwd() {
  local p
  p="$(pwd -W 2>/dev/null)" || p=""
  [[ -n "$p" ]] || p="$(pwd -P 2>/dev/null)" || p="$PWD"
  printf '%s' "$p"
}
stub_key() {
  local p="${1//\\//}"
  while [[ "$p" == */ && ${#p} -gt 1 ]]; do p="${p%/}"; done
  printf '%s' "$p" | tr '[:upper:]' '[:lower:]'
}

if [[ "${1:-}" == "plugin" && "${2:-}" == "list" ]]; then
  [[ "${STUB_LIST_FAIL:-0}" == 1 ]] && exit 1
  jq -c '{installed: .}' "$STUB_STATE"
  exit 0
fi

if [[ "${1:-}" == "plugin" && "${2:-}" == "uninstall" ]]; then
  id="${3:-}"
  scope=""
  shift 3
  while [[ $# -gt 0 ]]; do
    case "$1" in
    -s | --scope)
      scope="${2:-}"
      shift 2
      ;;
    *) shift ;;
    esac
  done
  [[ "${STUB_UNINSTALL_FAIL:-0}" == 1 ]] && exit 1
  here="$(stub_key "$(stub_native_pwd)")"
  sel='.id == $id and .scope == $scope
    and ((.projectPath // "") | gsub("\\\\"; "/") | ascii_downcase | sub("/$"; "")) == $here'
  hit="$(jq -r --arg id "$id" --arg here "$here" --arg scope "$scope" "map(select($sel)) | length" "$STUB_STATE")"
  if [[ ( "$scope" == "project" || "$scope" == "local" ) && "$hit" -gt 0 ]]; then
    tmp="$(mktemp)"
    jq --arg id "$id" --arg here "$here" --arg scope "$scope" "map(select(($sel) | not))" \
      "$STUB_STATE" >"$tmp" && mv "$tmp" "$STUB_STATE"
    if [[ "${STUB_REWRITE_SETTINGS:-0}" == 1 && "$scope" == "project" ]]; then
      mkdir -p .claude
      printf '{\n  "enabledPlugins": {}\n}\n' >.claude/settings.json
      printf 'rewrote .claude/settings.json\n' >>"$STUB_CALL_LOG"
    fi
    printf 'Successfully uninstalled plugin: %s (scope: %s)\n' "$id" "$scope"
    exit 0
  fi
  printf 'Failed to uninstall plugin "%s": Plugin "%s" is installed in user scope, not project. Use --scope user to uninstall.\n' "$id" "$id" >&2
  exit 1
fi

printf 'stub: unhandled: %s\n' "$*" >&2
exit 64
STUB
  chmod +x "$1/claude"
}
