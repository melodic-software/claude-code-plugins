#!/usr/bin/env bash
set -uo pipefail
HOOK_DIR="${BASH_SOURCE[0]%/*}"
[[ "$HOOK_DIR" == "${BASH_SOURCE[0]}" ]] && HOOK_DIR=.

[[ "${CLAUDE_PLUGIN_OPTION_HOOK_FAILURE_AUDIT_ENABLED:-true}" == "true" ]] || exit 0

_hfa_on_exit() {
  local rc=$?
  trap - EXIT
  ((rc == 0)) && return 0
  echo "plugin-diagnostics hook-failure-audit: did not run (status ${rc}); fail-open" >&2
  builtin exit 0
}
trap _hfa_on_exit EXIT

# shellcheck source=hook-json.sh
source "$HOOK_DIR/hook-json.sh"
# shellcheck source=hook-stdin.sh
source "$HOOK_DIR/hook-stdin.sh"
# shellcheck source=hook-telemetry.sh
source "$HOOK_DIR/hook-telemetry.sh"
# shellcheck source=hook-output.sh
source "$HOOK_DIR/hook-output.sh"

START=${EPOCHREALTIME:-}

hook::buffer_stdin_to INPUT '.transcript_path' '.session_id' || exit 0

if ! command -v jq >/dev/null 2>&1; then
  # shellcheck disable=SC2034  # false-positive: the model text is filled and dropped: user only on Stop
  JQ_MODEL="" JQ_USER=""
  if hook::prereq_notice_to JQ_MODEL JQ_USER jq "$INPUT" --label plugin-diagnostics --no-path; then
    hook::emit_skip_notice Stop "" "$JQ_USER"
  fi
  exit 0
fi

((${#HOOK_JQ_FIELDS[@]} == 2)) || exit 0
TRANSCRIPT="${HOOK_JQ_FIELDS[0]}"
[[ -n "$TRANSCRIPT" && -f "$TRANSCRIPT" ]] || exit 0
SESSION="${HOOK_JQ_FIELDS[1]}"
[[ -n "$SESSION" ]] || SESSION="no-session"
SESSION_ID=""
[[ "$SESSION" != "no-session" && "$SESSION" =~ ^[A-Za-z0-9._-]+$ ]] && SESSION_ID="$SESSION"
SESSION="${SESSION//[^A-Za-z0-9_-]/-}"

MARKER_DIR=""
CURSOR_FILE=""
CURSOR=0
if [[ -n "${CLAUDE_PLUGIN_DATA:-}" ]]; then
  MARKER_DIR="${CLAUDE_PLUGIN_DATA}/hook-failure-audit"
  TODAY=""
  # printf %(fmt)T needs bash 4.2: https://tiswww.case.edu/php/chet/bash/NEWS
  printf -v TODAY '%(%Y%m%d)T' -1 2>/dev/null || TODAY=""
  [[ -n "$TODAY" ]] || TODAY=$(date +%Y%m%d 2>/dev/null) || TODAY=""
  PRUNE_STAMP="$MARKER_DIR/.pruned-$TODAY"
  if [[ -d "$MARKER_DIR" ]]; then
    if [[ ! -e "$PRUNE_STAMP" ]] && : 2>/dev/null >"$PRUNE_STAMP"; then
      find "$MARKER_DIR" -type f -mtime +7 -delete 2>/dev/null
      for STAMP in "$MARKER_DIR"/.pruned-*; do
        [[ "$STAMP" == "$PRUNE_STAMP" ]] || rm -f -- "$STAMP"
      done
    fi
  elif mkdir -p "$MARKER_DIR" 2>/dev/null; then
    : 2>/dev/null >"$PRUNE_STAMP"
  fi
  if [[ -d "$MARKER_DIR" ]]; then
    CURSOR_FILE="$MARKER_DIR/${SESSION}.cursor"
    CURSOR_BYTES=""
    CURSOR_PATH=""
    [[ -f "$CURSOR_FILE" ]] &&
      {
        IFS= read -r CURSOR_BYTES
        IFS= read -r CURSOR_PATH
      } 2>/dev/null <"$CURSOR_FILE"
    CURSOR_BYTES="${CURSOR_BYTES%$'\r'}"
    CURSOR_PATH="${CURSOR_PATH%$'\r'}"
    [[ "$CURSOR_BYTES" =~ ^b([1-9][0-9]{0,14})$ && "$CURSOR_PATH" == "$TRANSCRIPT" ]] &&
      CURSOR="${BASH_REMATCH[1]}"
    ((CURSOR >= 2)) || CURSOR=0
  else
    MARKER_DIR=""
  fi
fi

SCANNED=0
cursor_advance() {
  [[ -n "$CURSOR_FILE" ]] || return 0
  printf 'b%s\n%s\n' "$SCANNED" "$TRANSCRIPT" 2>/dev/null >"$CURSOR_FILE" || :
}
dispose_and_exit() {
  cursor_advance
  exit 0
}

TAIL_BYTES="${HOOK_FAILURE_AUDIT_TAIL_BYTES:-2000000}"
[[ "$TAIL_BYTES" =~ ^[0-9]+$ ]] || TAIL_BYTES=2000000

NEEDLE='"hook_non_blocking_error"'
RECORDS=""

warm_read() {
  local LC_ALL=C window="" body complete line
  local cap=$((TAIL_BYTES + 3)) read_rc=0
  if hook::read_supports_nchars; then
    { IFS= read -r -N "$cap" window < <(tail -c "+$((CURSOR - 1))" -- "$TRANSCRIPT"); } 2>/dev/null || read_rc=$?
  else
    { IFS= read -r -d '' -n "$cap" window < <(tail -c "+$((CURSOR - 1))" -- "$TRANSCRIPT"); } 2>/dev/null || read_rc=$?
  fi
  ((read_rc != 0 && ${#window} < cap)) || return 1
  SCANNED=$CURSOR
  [[ "$window" == ?$'\n'* ]] || return 1
  body="${window:2}"
  if [[ "$body" == *$'\n'* ]]; then
    complete="${body%$'\n'*}"
    SCANNED=$((CURSOR + ${#complete} + 1))
  else
    return 0
  fi
  [[ "$complete" == *"$NEEDLE"* ]] || return 0
  local IFS=$'\n'
  set -f
  for line in $complete; do
    [[ "$line" == *"$NEEDLE"* ]] && RECORDS+="$line"$'\n'
  done
  set +f
  RECORDS="${RECORDS%$'\n'}"
}

if ((CURSOR > 0)); then
  warm_read || CURSOR=0
fi

if ((CURSOR == 0)); then
  SIZE=""
  { read -r SIZE _ < <(wc -c -- "$TRANSCRIPT"); } 2>/dev/null
  [[ "$SIZE" =~ ^[0-9]+$ ]] || exit 0
  SCANNED=$SIZE
  if ((SIZE > TAIL_BYTES)); then
    RECORDS=$(tail -c "$TAIL_BYTES" -- "$TRANSCRIPT" 2>/dev/null | sed '1d' |
      grep -F "$NEEDLE")
  elif ((BASH_VERSINFO[0] >= 4)); then
    LINES=()
    # slow-shape-ok: SIZE <= TAIL_BYTES on this branch, so the whole file is at most the cap
    mapfile LINES <"$TRANSCRIPT" 2>/dev/null
    for ((i = 0; i < ${#LINES[@]}; i++)); do
      [[ "${LINES[i]}" == *"$NEEDLE"* ]] && RECORDS+="${LINES[i]}"
    done
    RECORDS="${RECORDS%$'\n'}"
  else
    # slow-shape-ok: SIZE <= TAIL_BYTES on this branch, so the whole file is at most the cap
    { RECORDS=$(grep -F "$NEEDLE" -- "$TRANSCRIPT"); } 2>/dev/null
  fi
fi
[[ -n "$RECORDS" ]] || dispose_and_exit
[[ -r "$HOOK_DIR/hook-failure-summary.jq" ]] || exit 1
SUMMARY=$(printf '%s' "$RECORDS" |
  jq -cRs -f "$HOOK_DIR/hook-failure-summary.jq" 2>/dev/null)
[[ -n "$SUMMARY" ]] || exit 0
[[ "$SUMMARY" != "[]" ]] || dispose_and_exit

REPORTER="$HOOK_DIR/../lib/report-harness-problem.sh"
IS_REDACTED=true
if REDACTED=$(printf '%s' "$SUMMARY" | bash "$REPORTER" redact-json 2>/dev/null) && [[ -n "$REDACTED" ]]; then
  SUMMARY="$REDACTED"
else
  IS_REDACTED=false
fi

MARKER=""
WARNED=""
if [[ -n "$MARKER_DIR" ]]; then
  MARKER="$MARKER_DIR/${SESSION}"
  [[ -f "$MARKER" ]] && { WARNED=$(<"$MARKER"); } 2>/dev/null
fi

NEW=$(printf '%s' "$SUMMARY" | jq -c --arg warned "$WARNED" '
  ($warned | split("\n") | map(rtrimstr("\r")) | map(select(length > 0))) as $seen
  | [.[] | .command |= .[0:120] | .stderr |= .[0:160] | select((.hookName + "	" + .command) as $k | $seen | index($k) | not)]')
[[ -n "$NEW" ]] || exit 0
[[ "$NEW" != "[]" ]] || dispose_and_exit

NO_STDERR_PLACEHOLDER='Failed with non-blocking status code: No stderr output'

DESCRIBE='
  def err: if (.stderr == "" or .stderr == $ph) then "(none — hook produced no stderr)" else .stderr end;
  def ec: if .exitCode == null then "?" else (.exitCode|tostring) end;
  def kind:
    ([{n: .launchCount, label: "launch failure"},
      {n: .staleCount, label: "stale config: registered script missing from disk"},
      {n: .ambiguousCount,
       label: "ambiguous: exit 126/127 with no exec-failure signature"},
      {n: .completedCount, label: "completed non-zero exit"}]
     | map(select(.n > 0))) as $classes |
    if ($classes | length) == 1 then $classes[0].label
    else ($classes | map("\(.n) \(.label)") | join(" + ")) end;'

DETAIL=$(jq -rn --argjson new "$NEW" --arg ph "$NO_STDERR_PLACEHOLDER" "$DESCRIBE"'
  [$new[] | "\(.hookName) [\(.command)] (\(.count)x; \(kind); exit \(ec); last stderr: \(err))"] | join("; ")')

read -r TOTAL HAS_LAUNCH HAS_AMBIGUOUS HAS_COMPLETED HAS_STALE < <(jq -rn --argjson new "$NEW" '
  [([$new[].count]                 | add),
   ([$new[] | .launchCount > 0]    | any),
   ([$new[] | .ambiguousCount > 0] | any),
   ([$new[] | .completedCount > 0] | any),
   ([$new[] | .staleCount > 0]     | any)] | @tsv')
HAS_STALE="${HAS_STALE%$'\r'}"

MSG="plugin-diagnostics: ${TOTAL} hook failure(s) Claude Code did not show: ${DETAIL}."
if [[ "$HAS_LAUNCH" == "true" ]]; then
  MSG="${MSG} A hook that fails to launch enforces nothing; the calls it guards ran unchecked (fail-open)."
fi
if [[ "$HAS_STALE" == "true" ]]; then
  MSG="${MSG} A stale-config record means the hook's own script is missing from disk: this session is running hook config it loaded before the plugin changed, so that hook enforced nothing for the calls listed. Run /reload-plugins to load the current config, or restart the session."
fi
if [[ "$HAS_AMBIGUOUS" == "true" ]]; then
  MSG="${MSG} Exit 126/127 without an exec-failure signature can be the registered command or a command the hook ran. Both are possible: check the registered command, and read the hook's own logic."
fi
if [[ "$HAS_COMPLETED" == "true" ]]; then
  MSG="${MSG} A hook that exited non-zero with no exec-failure evidence enforced nothing; its exit status and stderr above say why."
fi
if [[ "$HAS_STALE" != "true" && ("$HAS_LAUNCH" == "true" || "$HAS_AMBIGUOUS" == "true") ]]; then
  MSG="${MSG} Hook config changed on disk mid-session is not loaded yet. Run /reload-plugins to load the current config, or restart the session."
fi

MSG="${MSG} The user does not see this message: tell them which hook failed and the fix."

hook::emit_system_message "$MSG"

cursor_advance

if [[ -n "$MARKER" ]]; then
  FINGERPRINTS=""
  { FINGERPRINTS=$(jq -rn --argjson new "$NEW" '$new[] | .hookName + "	" + .command'); } 2>/dev/null
  [[ -n "$FINGERPRINTS" ]] && printf '%s\n' "${FINGERPRINTS//$'\r'/}" >>"$MARKER" 2>/dev/null
fi

DATA=$(jq -cn --arg session_id "$SESSION_ID" --argjson new "$NEW" --argjson total "${TOTAL:-0}" \
  '{subjects: ([$new[].hookName] | unique), total: $total} + (if $session_id == "" then {} else {session_id: $session_id} end)')
hook::emit_telemetry "hook-failure-audit" "Stop" "error" \
  "$START" "$DATA" "${CLAUDE_PROJECT_DIR:-}"

FAILURE_RECORDS_PER_DAY=200
if [[ -n "$MARKER_DIR" && -n "$TODAY" ]]; then
  PROJECT_NAME="${CLAUDE_PROJECT_DIR:-}"
  PROJECT_NAME="${PROJECT_NAME%/}"
  UNSAVED=0
  if [[ "$IS_REDACTED" == "true" ]]; then
    while IFS= read -r FAILED_HOOK && IFS= read -r FAILURE; do
      printf '%s' "${FAILURE%$'\r'}" | bash "$REPORTER" \
        --lane hook-failure-audit --kind hook_misbehavior --silent-failure --tool "${FAILED_HOOK%$'\r'}" \
        --repo "${PROJECT_NAME##*/}" --run-id "$SESSION_ID" --stage Stop --summary-stdin --no-lane-file \
        --jsonl-out "$MARKER_DIR/failures-$TODAY.jsonl" --jsonl-max-lines "$FAILURE_RECORDS_PER_DAY" >/dev/null 2>&1 ||
        UNSAVED=1
    done < <(jq -rn --argjson new "$NEW" --arg ph "$NO_STDERR_PLACEHOLDER" --argjson max "$FAILURE_RECORDS_PER_DAY" \
      "$DESCRIBE"'$new[-$max:][] | .hookName, "exit \(ec); \(kind); \(.count)x; [\(.command)]; last stderr: \(err)"')
  else
    UNSAVED=1
  fi
  ((UNSAVED == 0)) ||
    echo "plugin-diagnostics hook-failure-audit: could not save the failure record" >&2
fi

exit 0
