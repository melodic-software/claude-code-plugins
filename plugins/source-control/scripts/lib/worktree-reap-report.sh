#!/usr/bin/env bash
REPORT_LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

report() {
  local f="$1"
  if [[ ! -f "$f" || ! -r "$f" ]]; then
    printf '%s: no readable run file: %s\n' "${0##*/}" "$f"
    return 1
  fi
  if ! grep -q '"type":"run"' "$f"; then
    printf '%s: run did not finish (no closing run line), so it has no totals: %s\n' "${0##*/}" "$f"
    return 1
  fi
  if command -v jq >/dev/null 2>&1; then
    jq -rs -f "$REPORT_LIB_DIR/worktree-reap-report.jq" "$f"
  elif command -v python3 >/dev/null 2>&1; then
    python3 -I "$REPORT_LIB_DIR/worktree_reap_report.py" "$f"
  else
    printf '%s: report unavailable (needs jq or python3); run file %s\n' "${0##*/}" "$f"
  fi
}
