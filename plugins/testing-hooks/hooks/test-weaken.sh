#!/usr/bin/env bash
set -uo pipefail

[[ "${CLAUDE_PLUGIN_OPTION_TEST_GUARDS_ENABLED:-false}" == "true" ]] || exit 0

HOOK_DIR="${BASH_SOURCE[0]%/*}"
[[ "$HOOK_DIR" == "${BASH_SOURCE[0]}" ]] && HOOK_DIR=.
# shellcheck source=hook-json.sh
source "$HOOK_DIR/hook-json.sh"
# shellcheck source=hook-git.sh
source "$HOOK_DIR/hook-git.sh"
# shellcheck source=hook-output.sh
source "$HOOK_DIR/hook-output.sh"
# shellcheck source=hook-telemetry.sh
source "$HOOK_DIR/hook-telemetry.sh"
# shellcheck source=hook-lifecycle.sh
source "$HOOK_DIR/hook-lifecycle.sh"
# shellcheck source=rewrite-guard.sh
source "$HOOK_DIR/rewrite-guard.sh"
# shellcheck source=scanner-run.sh
source "$HOOK_DIR/scanner-run.sh"

hook::begin --no-membership test-weaken PreToolUse

if hook::gitignored_out_of_scope false "$FILE"; then
  hook::finish skipped findings array '[]'
fi

hook::jq_fields "$INPUT" '.tool_name' '.tool_use_id' '.tool_input.old_string' '.tool_input.new_string' \
  '.tool_input.content' || exit 0
tool="${HOOK_JQ_FIELDS[0]}" call="${HOOK_JQ_FIELDS[1]}"

testing::data_dir
[[ -d "$DATA/marks" ]] || mkdir -p "$DATA/marks" 2>/dev/null
if [[ -n "$call" ]] && ! (set -o noclobber && : >"$DATA/marks/weaken-$call") 2>/dev/null; then exit 0; fi
today=""
# printf %(fmt)T needs bash 4.2: https://tiswww.case.edu/php/chet/bash/NEWS
printf -v today '%(%Y%m%d)T' -1 2>/dev/null || today=""
[[ -n "$today" ]] || today=$(date +%Y%m%d 2>/dev/null) || today=""
prune_stamp="$DATA/marks/.pruned-$today"
if [[ ! -e "$prune_stamp" ]] && : 2>/dev/null >"$prune_stamp"; then
  find "$DATA/marks" -maxdepth 1 -type f -name 'weaken-*' -mtime +7 -delete 2>/dev/null
  for stamp in "$DATA/marks"/.pruned-*; do
    [[ "$stamp" == "$prune_stamp" ]] || rm -f -- "$stamp"
  done
fi

work="$(mktemp -d)" || exit 0
trap 'rm -rf "$work"' EXIT
case "$tool" in
  Edit)
    printf '%s' "${HOOK_JQ_FIELDS[2]}" >"$work/old"
    printf '%s' "${HOOK_JQ_FIELDS[3]}" >"$work/new"
    old="$work/old"
    ;;
  Write)
    printf '%s' "${HOOK_JQ_FIELDS[4]}" >"$work/new"
    old="$FILE"
    ;;
  *) hook::finish skipped findings array '[]' ;;
esac

SCANNER="${TEST_WEAKEN_SCANNER:-$HOOK_DIR/../skills/audit/scripts/cant-fail-scan.sh}"
limit="${TEST_WEAKEN_TIMEOUT:-8}"
testing::run_scanner "$limit" "$work/out" --file "$FILE" --inventory "$old" --inventory "$work/new"

if ((SCAN_RC != 0)); then
  why="scanner exited $SCAN_RC"
  ((SCAN_RC > 128)) && why="scanner timed out after ${limit}s"
  log="$DATA/test-weaken.log"
  if [[ -f "$log" ]] && (($(wc -c <"$log") > 1048576)); then mv -f -- "$log" "$log.1" 2>/dev/null; fi
  printf '%s test-weaken: %s: %s\n' "$(date -u +%FT%TZ)" "$FILE" "$why" >>"$log"
  printf 'test-weaken: %s: %s\n' "$FILE" "$why" >&2
  hook::finish error findings array '[]'
fi

report="$(awk -F'\t' '
function names(a, b, kind,    i, t, n) {
  for (i = 1; i <= KN[a, kind]; i++) {
    t = K[a, kind, i]
    if (L[a, kind, t] <= L[b, kind, t]) continue
    if (++n > 5) { out = out "\n    ..."; break }
    out = out "\n    " t
  }
}
$1 == "rule" { if ($2 == "test-weaken-block") level = $3; next }
$2 == "unjudged" { unj = 1; next }
$2 == "expect" {
  if (!(($1, $3, $4) in P)) { N[$1]++; PA[$1, N[$1]] = $3; PE[$1, N[$1]] = $4 }
  P[$1, $3, $4]++
  next
}
$2 == "test" || $2 == "assertion" || $2 == "skip" {
  C[$1, $2] += $3
  if (!(($1, $2, $4) in L)) K[$1, $2, ++KN[$1, $2]] = $4
  L[$1, $2, $4] += $3
}
END {
  if (unj) exit
  sk = C[2, "skip"] - C[1, "skip"]
  rt = C[1, "test"] - C[2, "test"] - (sk > 0 ? sk : 0)
  ra = C[1, "assertion"] - C[2, "assertion"]
  if (rt > 0) { block = 1; out = out "\n- removed " rt " test block(s):"; names(1, 2, "test") }
  if (sk > 0) { block = 1; out = out "\n- added " sk " skip marker(s):"; names(2, 1, "skip") }
  if (ra > 0) { out = out "\n- removed " ra " assertion token(s):"; names(1, 2, "assertion") }
  # At most 5 changed values, as names() lists at most 5 per kind.
  for (i = 1; i <= N[1] && nc <= 5; i++) {
    a = PA[1, i]; e = PE[1, i]
    if (P[1, a, e] <= P[2, a, e]) continue
    for (j = 1; j <= N[2]; j++)
      if (PA[2, j] == a && PE[2, j] != e && P[2, a, PE[2, j]] > P[1, a, PE[2, j]]) {
        if (++nc > 5) { out = out "\n- ..."; break }
        out = out "\n- changed the expected value of " a " from " e " to " PE[2, j]
      }
  }
  if (out != "") printf "%s\t%s%s\n", block ? "block" : "advise", level, out
}' "$work/out")"
[[ -n "$report" ]] || hook::finish ok findings array '[]'
head="${report%%$'\n'*}"
body="${report#*$'\n'}"

lead="testing: $FILE_BASE: this $tool weakens its tests:"$'\n'"$body"
((${#lead} < 9000)) || lead="${lead:0:8800}"$'\n'"(truncated)"

marker='test-change:[[:space:]]*[^[:space:]]'
new_marks="$(grep -c "$marker" "$work/new")"
old_marks=0
[[ -f "$old" ]] && old_marks="$(grep -c "$marker" "$old")"
unmarked=0
((${new_marks:-0} <= ${old_marks:-0})) && unmarked=1
if [[ "$head" == block$'\t'error ]] && ((unmarked)); then
  reason="$lead"$'\n'"Denied: rules.test-weaken-block is error. If the change is deliberate, retry the edit with a test-change: <reason> comment naming why the test goes; otherwise fix the code, not the test."
  esc=""
  hook::json_escape_to esc "$reason"
  if [[ -n "${start:-}" ]] && hook::telemetry_enabled; then
    data=""
    hook::data_json_to data "${TOOL:-}" "${FILE_REL:-}" ""
    hook::emit_telemetry "$HOOK_PLUGIN" PreToolUse blocked "$start" "$data" "${REPO_ROOT:-}"
  fi
  hook::emit_document '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"'"$esc"'"}}'
  exit 0
fi

if ((unmarked)); then
  lead="$lead"$'\n'"If this is deliberate, add a test-change: <reason> comment naming why; otherwise restore the tests and fix the code, not the test."
fi
hook::finish --context "$lead" ok findings array '[]'
