#!/usr/bin/env bash
set -uo pipefail

PROG=${0##*/}
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

usage() {
  cat <<'EOF'
reap-stale-plugin-records.sh: reap the stale project-scope plugin records the next session start would write again.

Usage:
  reap-stale-plugin-records.sh [--dry-run] --installed <installed_plugins.json> <root> [<root> ...]
  reap-stale-plugin-records.sh --list-paths --installed <installed_plugins.json>

  A record path is reaped when it does not exist, sits under a <root> that does, and every record
  at that path is project scope for a plugin also installed at user scope. Any other stale path
  under a root is reported and kept. --list-paths prints the scope and path of every project- and
  local-scope record, tab-separated, one line per record, and reaps nothing.

Exit codes:
  0  nothing to reap, or every eligible path was reaped
  1  reap-orphaned-plugin-records.sh failed
  2  usage error
EOF
}

dry_run=false list_paths=false installed="" roots=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    -h | --help)
      usage
      exit 0
      ;;
    --dry-run)
      dry_run=true
      shift
      ;;
    --list-paths)
      list_paths=true
      shift
      ;;
    --installed)
      [[ $# -ge 2 && -n "$2" ]] || {
        printf '%s: --installed needs a file\n' "$PROG" >&2
        exit 2
      }
      installed="$2"
      shift 2
      ;;
    -*)
      printf '%s: unknown argument: %s\n' "$PROG" "$1" >&2
      exit 2
      ;;
    *)
      [[ -d "$1" ]] && roots+=("$1")
      shift
      ;;
  esac
done
[[ -n "$installed" ]] || {
  printf '%s: --installed is required\n' "$PROG" >&2
  exit 2
}
if $list_paths; then
  [[ -e "$installed" ]] || exit 0
  [[ -f "$installed" && -r "$installed" ]] || exit 1
  if command -v jq >/dev/null 2>&1; then
    jq -r '.plugins // {} | .[]? | .[]?
      | select((.scope == "project" or .scope == "local")
        and (.projectPath | type == "string") and (.projectPath | length > 0))
      | "\(.scope)\t\(.projectPath)"' "$installed" 2>/dev/null | tr -d '\r'
    exit "${PIPESTATUS[0]}"
  elif command -v python3 >/dev/null 2>&1; then
    python3 -I -c '
import json, sys
d = json.load(open(sys.argv[1]))
for entries in (d.get("plugins") or {}).values():
    for e in entries:
        if e.get("scope") in ("project", "local") and e.get("projectPath"):
            print(e["scope"] + "\t" + e["projectPath"])
' "$installed" 2>/dev/null | tr -d '\r'
    exit "${PIPESTATUS[0]}"
  fi
  exit 1
fi
[[ -f "$installed" && -r "$installed" ]] || exit 0

((${#roots[@]})) || exit 0
command -v jq >/dev/null 2>&1 || exit 0

unix_path() {
  if [[ "$1" == [A-Za-z]:[/\\]* ]] && command -v cygpath >/dev/null 2>&1; then
    cygpath -u -- "$1"
  else
    printf '%s' "$1"
  fi
}

eligible=()
while IFS=$'\t' read -r p ok; do
  p="${p%$'\r'}"
  [[ -n "$p" && ! -e "$p" && ! -L "$p" ]] || continue
  p_unix="$(unix_path "$p")"
  under=false
  for r in "${roots[@]}"; do [[ "$p_unix" == "$r"/* ]] && under=true && break; done
  $under || continue
  if [[ "${ok%$'\r'}" == true ]]; then
    eligible+=("$p")
  else
    printf 'stale plugin records kept for %s: a local-scope record or a plugin not installed at user scope\n' "$p"
  fi
done < <(jq -r '(.plugins // {}) as $p
  | [$p | to_entries[] | select(any(.value[]; .scope == "user")) | .key] as $user
  | [$p | to_entries[] | .key as $id | .value[]
      | select((.scope == "project" or .scope == "local") and (.projectPath | type == "string"))
      | {path: .projectPath, ok: (.scope == "project" and ($user | index($id)) != null)}]
  | group_by(.path)[] | "\(.[0].path)\t\(all(.[]; .ok))"' "$installed" 2>/dev/null)

((${#eligible[@]})) || exit 0
if $dry_run; then
  printf 'would reap stale plugin records for %s path(s)\n' "${#eligible[@]}"
  exit 0
fi
rc=0
for p in "${eligible[@]}"; do
  bash "$SCRIPT_DIR/reap-orphaned-plugin-records.sh" --remove-on-failure "$p" || rc=1
done
exit "$rc"
