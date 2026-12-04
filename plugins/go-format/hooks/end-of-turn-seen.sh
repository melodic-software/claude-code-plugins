# GENERATED from lib/end-of-turn-seen.sh by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
# shellcheck shell=bash

eot_record_file() {
  local plugin="$1" input="$2" session=- root
  if [[ "$input" =~ \"session_id\"[[:space:]]*:[[:space:]]*\"([^\"]+)\" ]]; then
    session="${BASH_REMATCH[1]//[^A-Za-z0-9._-]/_}"
  fi
  root="${CLAUDE_PLUGIN_DATA:-}"
  [[ -n "$root" ]] || root=$(git rev-parse --absolute-git-dir 2>/dev/null) || return 1
  EOT_DIR="$root/end-of-turn-seen"
  EOT_FILE="$EOT_DIR/$plugin.$session"
}

eot_refresh() {
  touch -c -- "$EOT_FILE" 2>/dev/null
}

eot_seen_before() {
  local plugin="$1" hash
  eot_record_file "$plugin" "$2" || return 1
  hash=$(printf '%s' "$3" | git hash-object --stdin 2>/dev/null) || return 1
  if [[ -f "$EOT_FILE" && "$(<"$EOT_FILE")" == "$hash" ]]; then
    eot_refresh
    return 0
  fi
  mkdir -p "$EOT_DIR" 2>/dev/null && printf '%s\n' "$hash" >"$EOT_FILE" 2>/dev/null
  find "$EOT_DIR" -type f -name "$plugin.*" -mtime +7 -exec rm -f -- {} + 2>/dev/null
  return 1
}

eot_clear() {
  [[ "${3:-}" != *"NOTICE: "*" missing, so this check did not run."* && "${3:-}" != *"SKIPPED: "*" (missing)"* ]] || return 0
  eot_record_file "$1" "$2" || return 0
  [[ -f "$EOT_FILE" ]] || return 0
  rm -f -- "$EOT_FILE" 2>/dev/null
  return 0
}
