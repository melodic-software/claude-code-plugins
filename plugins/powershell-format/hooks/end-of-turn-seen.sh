# GENERATED from lib/end-of-turn-seen.sh by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
# shellcheck shell=bash

eot_seen_before() {
  local plugin="$1" input="$2" report="$3" session=- root dir hash file
  if [[ "$input" =~ \"session_id\"[[:space:]]*:[[:space:]]*\"([^\"]+)\" ]]; then
    session="${BASH_REMATCH[1]//[^A-Za-z0-9._-]/_}"
  fi
  root="${CLAUDE_PLUGIN_DATA:-}"
  [[ -n "$root" ]] || root=$(git rev-parse --absolute-git-dir 2>/dev/null) || return 1
  hash=$(printf '%s' "$report" | git hash-object --stdin 2>/dev/null) || return 1
  dir="$root/end-of-turn-seen"
  file="$dir/$plugin.$session"
  [[ -f "$file" && "$(<"$file")" == "$hash" ]] && return 0
  mkdir -p "$dir" 2>/dev/null && printf '%s\n' "$hash" >"$file" 2>/dev/null
  find "$dir" -type f -name "$plugin.*" -mtime +7 -exec rm -f -- {} + 2>/dev/null
  return 1
}
