#!/usr/bin/env bash
# shellcheck disable=SC2034 # callers read IN_USE_VERIFY_ERR

IN_USE_LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

in_use_collect_report() {
  local out_file="$1"
  local idle_minutes="${2:-120}"
  local caller_sid="${3:-}"
  local proc_root="${4:-${WORKTREE_REAP_PROC_ROOT:-/proc}}"
  local now="${5:-${WORKTREE_REAP_NOW:-$(date +%s)}}"
  local claude_dir="${WORKTREE_IN_USE_CLAUDE_DIR:-${CLAUDE_CONFIG_DIR:-$HOME/.claude}}"
  local codex_dir="${WORKTREE_IN_USE_CODEX_DIR:-${CODEX_HOME:-$HOME/.codex}}"
  local agy_dir="${WORKTREE_IN_USE_ANTIGRAVITY_DIR:-${ANTIGRAVITY_HOME:-$HOME/.gemini/antigravity}}"
  local caller_agy="${WORKTREE_IN_USE_CALLER_CONVERSATION_ID:-${ANTIGRAVITY_CONVERSATION_ID:-}}"
  local self_pids="${WORKTREE_IN_USE_SELF_PIDS:-$$}"

  if [[ -n "${WORKTREE_IN_USE_REPORT:-}" ]]; then
    cp -f -- "$WORKTREE_IN_USE_REPORT" "$out_file" 2>/dev/null || return 1
    return 0
  fi

  local win_procs="${IN_USE_WIN_PROCS:-}" on_win=0
  case "$(uname -s 2>/dev/null || true)" in
    MINGW* | MSYS* | CYGWIN*) on_win=1 ;;
    *) ;;
  esac
  if ((on_win)) && [[ -z "$win_procs" ]]; then
    if declare -F holders_win_listing >/dev/null 2>&1; then
      if declare -F with_timeout >/dev/null 2>&1; then
        win_procs="$(holders_win_listing with_timeout 120 2>/dev/null)" || win_procs=""
      else
        win_procs="$(holders_win_listing 2>/dev/null)" || win_procs=""
      fi
    fi
  fi

  if ! command -v python3 >/dev/null 2>&1; then
    printf '{"sources":{"claude_code":{"checked":false,"error":"python3 missing","paths":[]},"codex":{"checked":false,"error":"python3 missing","paths":[]},"antigravity":{"checked":false,"error":"python3 missing","paths":[]},"processes":{"checked":false,"error":"python3 missing","paths":[]}},"in_use":[],"inotify_inodes":[],"win_lines":[]}\n' >"$out_file"
    return 0
  fi

  IN_USE_WIN_PROCS="$win_procs" python3 -I "$IN_USE_LIB_DIR/worktree_in_use.py" collect \
    "$out_file" "$idle_minutes" "$caller_sid" "$proc_root" "$now" \
    "$claude_dir" "$codex_dir" "$agy_dir" "$caller_agy" "$self_pids" "$on_win"
}

in_use_verify_report() {
  local report_file="$1"
  IN_USE_VERIFY_ERR=""
  if [[ ! -f "$report_file" || ! -r "$report_file" ]]; then
    IN_USE_VERIFY_ERR="in-use report missing or unreadable: $report_file"
    printf 'error: refusing deletion — %s\n' "$IN_USE_VERIFY_ERR" >&2
    return 3
  fi
  local msg=""
  if command -v jq >/dev/null 2>&1; then
    msg="$(jq -r '
      ["claude_code", "codex", "antigravity", "processes"] as $req
      | [ $req[] as $s
          | (.sources[$s] // null) as $entry
          | if $entry == null then "\($s) (missing)"
            elif ($entry.checked != true) then "\($s) (\(if ($entry.error // "") == "" then "not checked" else $entry.error end))"
            else empty end ]
      | join(", ")
    ' "$report_file" 2>/dev/null)" || {
      IN_USE_VERIFY_ERR="in-use report JSON is unreadable: $report_file"
      printf 'error: refusing deletion — %s\n' "$IN_USE_VERIFY_ERR" >&2
      return 3
    }
  elif command -v python3 >/dev/null 2>&1; then
    msg="$(python3 -I -c '
import json, sys
try:
    d = json.load(open(sys.argv[1]))
except Exception:
    sys.exit(2)
src = d.get("sources") if isinstance(d, dict) else None
if not isinstance(src, dict):
    print("claude_code (missing), codex (missing), antigravity (missing), processes (missing)")
    sys.exit(0)
bad = []
for s in ("claude_code", "codex", "antigravity", "processes"):
    e = src.get(s)
    if not isinstance(e, dict):
        bad.append(f"{s} (missing)")
    elif e.get("checked") is not True:
        err_text = e.get("error") or "not checked"
        bad.append(f"{s} ({err_text})")
print(", ".join(bad))
' "$report_file" 2>/dev/null)" || {
      IN_USE_VERIFY_ERR="in-use report JSON is unreadable: $report_file"
      printf 'error: refusing deletion — %s\n' "$IN_USE_VERIFY_ERR" >&2
      return 3
    }
  else
    IN_USE_VERIFY_ERR="neither jq nor python3 is available to verify the in-use report"
    printf 'error: refusing deletion — %s\n' "$IN_USE_VERIFY_ERR" >&2
    return 3
  fi
  msg="${msg%$'\r'}"
  if [[ -n "$msg" ]]; then
    IN_USE_VERIFY_ERR="in-use check incomplete; unchecked source(s): $msg"
    printf 'error: refusing deletion — %s\n' "$IN_USE_VERIFY_ERR" >&2
    return 3
  fi
  local note
  while IFS= read -r note; do
    [[ -n "$note" ]] && printf 'in-use: partly checked: %s\n' "${note%$'\r'}" >&2
  done < <(python3 -I -c '
import json, sys
for s, e in json.load(open(sys.argv[1])).get("sources", {}).items():
    for n in (e.get("partial") or []) if isinstance(e, dict) else []:
        print(f"{s}: {n}")
' "$report_file" 2>/dev/null)
  return 0
}

in_use_match_source() {
  local report_file="$1" target="$2" out
  out="$(printf '%s\0' "$target" | in_use_match_batch "$report_file")" || return 2
  if [[ -n "$out" ]]; then
    printf '%s\n' "${out#*$'\t'}"
    return 0
  fi
  return 1
}

in_use_match_batch() {
  local report_file="$1"
  [[ -f "$report_file" && -r "$report_file" ]] || return 2
  command -v python3 >/dev/null 2>&1 || return 2
  python3 -I "$IN_USE_LIB_DIR/worktree_in_use.py" match "$report_file"
}
