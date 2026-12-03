# GENERATED from lib/end-of-turn-seen.sh by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
# shellcheck shell=bash

eot_start() {
  local now="${EPOCHREALTIME:-}"
  if [[ -n "$now" ]]; then
    EOT_START="${now//[^0-9]/}"
  else
    EOT_START="$(date +%s 2>/dev/null)000000"
  fi
}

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

eot_read_record() {
  EOT_REC_START=0 EOT_REC_HASH=
  [[ -f "$EOT_FILE" ]] || return 1
  read -r EOT_REC_START EOT_REC_HASH <"$EOT_FILE" 2>/dev/null || [[ -n "$EOT_REC_START" ]] || return 1
  [[ "$EOT_REC_START" =~ ^[0-9]+$ ]] || EOT_REC_START=0
}

eot_seen_before() {
  local plugin="$1" hash
  eot_record_file "$plugin" "$2" || return 1
  hash=$(printf '%s' "$3" | git hash-object --stdin 2>/dev/null) || return 1
  if eot_read_record; then
    [[ "$EOT_REC_HASH" == "$hash" ]] && return 0
    ((EOT_REC_START > ${EOT_START:-0})) && return 0
  fi
  mkdir -p "$EOT_DIR" 2>/dev/null && printf '%s %s\n' "${EOT_START:-0}" "$hash" >"$EOT_FILE" 2>/dev/null
  find "$EOT_DIR" -type f -name "$plugin.*" -mtime +7 -exec rm -f -- {} + 2>/dev/null
  return 1
}

eot_clear() {
  [[ "${3:-}" != *"NOTICE: "*" missing, so this check did not run."* && "${3:-}" != *"SKIPPED: "*" (missing)"* ]] || return 0
  eot_record_file "$1" "$2" || return 0
  eot_read_record || return 0
  ((EOT_REC_START > ${EOT_START:-0})) && return 0
  rm -f -- "$EOT_FILE" 2>/dev/null
  return 0
}
