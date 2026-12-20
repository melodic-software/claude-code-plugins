#!/usr/bin/env bash
# shellcheck disable=SC2034,SC2154 # sourced by worktree-claim.sh which owns shared CLI and worktree state

TRANSCRIPT_SCAN=""
TRANSCRIPTS=""
scan_transcripts() {
  [[ -z "$TRANSCRIPT_SCAN" ]] || return 0
  local found
  TRANSCRIPT_DIR="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/projects"
  if [[ ! -d "$TRANSCRIPT_DIR" || ! -r "$TRANSCRIPT_DIR" ]]; then
    TRANSCRIPT_SCAN=unreadable
  elif found="$(find "$TRANSCRIPT_DIR" -mindepth 2 -maxdepth 2 -name "$1" -mmin "-$idle_minutes" -print ${2:+"$2"} 2>/dev/null)"; then
    TRANSCRIPT_SCAN=ok
    TRANSCRIPTS=$'\n'"$found"$'\n'
  else
    TRANSCRIPT_SCAN=failed
  fi
}

REGISTRY_SCAN=""
REGISTRY_ROWS=""
load_session_registry() {
  [[ -z "$REGISTRY_SCAN" ]] || return 0
  REGISTRY_DIR="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/sessions"
  if [[ ! -d "$REGISTRY_DIR" || ! -r "$REGISTRY_DIR" || ! -x "$REGISTRY_DIR" ]]; then
    REGISTRY_SCAN=unreadable
    return 0
  fi
  local -a entries=("$REGISTRY_DIR"/*.json)
  if [[ ! -e "${entries[0]}" ]]; then
    REGISTRY_SCAN=ok
    return 0
  fi
  if ! command -v jq >/dev/null 2>&1; then
    REGISTRY_SCAN=nojq
    return 0
  fi
  local rows row count=0
  # shellcheck disable=SC2016  # jq program, not a shell expansion.
  if ! rows="$(jq -r '
    if (.pid | type) == "number" and .pid > 0 and .pid == (.pid | floor)
      and (.sessionId | type) == "string" and (.sessionId | length) > 0
      and (.procStart | type) == "string" and (.procStart | test("^[0-9]+$"))
    then [.sessionId, .pid, .procStart, (if (.cwd | type) == "string" then .cwd else "" end)] | @tsv
    else error("unknown shape")
    end' "${entries[@]}" 2>/dev/null)"; then
    REGISTRY_SCAN=malformed
    return 0
  fi
  while IFS= read -r row; do
    [[ -z "$row" ]] || count=$((count + 1))
  done <<<"$rows"
  if ((count != ${#entries[@]})); then
    REGISTRY_SCAN=malformed
    return 0
  fi
  REGISTRY_SCAN=ok
  REGISTRY_ROWS="$rows"
}

HOST_KERNEL=""
proc_start_time() {
  local stat
  local -a fields
  [[ -n "$HOST_KERNEL" ]] || HOST_KERNEL="$(uname -s 2>/dev/null)"
  [[ "$HOST_KERNEL" == Linux && -r /proc/self/stat ]] || return 2
  [[ -d "/proc/$1" ]] || return 1
  IFS= read -r stat 2>/dev/null <"/proc/$1/stat" || return 2
  read -r -a fields <<<"${stat##*) }"
  PROC_START="${fields[19]:-}"
  [[ "$PROC_START" =~ ^[0-9]+$ ]] || return 2
}

registry_readable() {
  load_session_registry
  case "$REGISTRY_SCAN" in
    unreadable)
      STALE_NOTE="not provable: session registry $REGISTRY_DIR is missing or unreadable"
      return 1
      ;;
    nojq)
      STALE_NOTE="not provable: jq is not on PATH, so session registry $REGISTRY_DIR cannot be read"
      return 1
      ;;
    malformed)
      STALE_NOTE="not provable: session registry $REGISTRY_DIR could not be read or holds an entry in an unknown shape"
      return 1
      ;;
    *) ;;
  esac
}

session_is_free() {
  local wt="$1" owner="${2:-}" sid pid start cwd canon rc
  registry_readable || return 1
  while IFS=$'\t' read -r sid pid start cwd; do
    [[ -n "$sid" ]] || continue
    if [[ -n "$owner" && "$owner" != "$sid" ]]; then
      [[ -n "$cwd" ]] || continue
      cwd="$(posix_cwd "$cwd")" || {
        STALE_NOTE="not provable: cannot resolve session $sid working directory"
        return 1
      }
      canonicalize_path_to canon "$cwd"
      at_or_under "$canon" "$wt" || continue
    fi
    proc_start_time "$pid"
    rc=$?
    if ((rc == 2)); then
      STALE_NOTE="not provable: cannot read the start time of process $pid on this host"
      return 1
    fi
    if ((rc != 0)) || [[ "$PROC_START" != "$start" ]]; then
      continue
    fi
    if [[ "$sid" == "$owner" ]]; then
      STALE_NOTE="not provable: session $sid is held by running process $pid"
      return 1
    fi
    if [[ -z "$cwd" ]]; then
      STALE_NOTE="not provable: live session $sid records no cwd"
      return 1
    fi
    if ! cwd="$(posix_cwd "$cwd")" || [[ -z "$cwd" ]]; then
      STALE_NOTE="not provable: live session $sid has a non-POSIX cwd and cygpath is not available to convert it"
      return 1
    fi
    canonicalize_path_to canon "$cwd"
    if at_or_under "$canon" "$wt"; then
      STALE_NOTE="not provable: live session $sid (process $pid) works in $canon"
      return 1
    fi
  done <<<"$REGISTRY_ROWS"
  return 0
}

posix_cwd() {
  local cwd="${1//\\\\/\\}"
  if [[ "$cwd" == /* ]]; then
    printf '%s' "$cwd"
  elif command -v cygpath >/dev/null 2>&1; then
    cygpath -u "$cwd" 2>/dev/null
  else
    return 1
  fi
}

at_or_under() {
  [[ "$1" == "$2" || "$1" == "$2"/* ]]
}

RECENT_SCAN=""
RECENT_TRANSCRIPTS=()
scan_recent_transcripts() {
  [[ -z "$RECENT_SCAN" ]] || return 0
  local list item norm_item caller_sid="${caller_session_id:-$session_id}"
  TRANSCRIPT_DIR="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/projects"
  if [[ ! -d "$TRANSCRIPT_DIR" || ! -r "$TRANSCRIPT_DIR" ]]; then
    RECENT_SCAN=unreadable
    return 0
  fi
  list="$(mktemp)" || {
    RECENT_SCAN=failed
    return 0
  }
  if ! find "$TRANSCRIPT_DIR" -type f -name '*.jsonl' -mmin "-$idle_minutes" -print0 >"$list" 2>/dev/null; then
    rm -f "$list"
    RECENT_SCAN=failed
    return 0
  fi
  RECENT_TRANSCRIPTS=()
  while IFS= read -r -d '' item; do
    if [[ -n "$caller_sid" ]]; then
      norm_item="${item//\\//}"
      if [[ "$norm_item" == *"/$caller_sid.jsonl" || "$norm_item" == *"/$caller_sid/subagents/"*.jsonl ]]; then
        continue
      fi
    fi
    RECENT_TRANSCRIPTS+=("$item")
  done <"$list"
  rm -f "$list"
  RECENT_SCAN=ok
}

transcript_naming() {
  local wt="$1" esc out rc b
  local -a pats=()
  esc="$(jq -rn --arg p "$wt" '$p | @json' 2>/dev/null)" || return 2
  esc="${esc:1:${#esc}-2}"
  for b in '"' '/' ' ' "'" "\\" ';' ')' ',' ':' '|' '&'; do
    pats+=(-e "$esc$b")
  done
  out="$(grep -F -l "${pats[@]}" -- "${RECENT_TRANSCRIPTS[@]}" 2>/dev/null)"
  rc=$?
  ((rc == 0)) && printf '%s' "${out%%$'\n'*}"
  return "$rc"
}

PROC_CWD_SCAN=""
PROC_CWDS=()
scan_proc_cwds() {
  [[ -z "$PROC_CWD_SCAN" ]] || return 0
  PROC_CWD_SCAN=failed
  # shellcheck source=worktree-holders.sh
  source "$SCRIPT_DIR/lib/worktree-holders.sh" || return 1
  mapfile -d '' -t PROC_CWDS < <(holders_live_targets_z /proc cwd) || return 1
  wait "$!" && ((${#PROC_CWDS[@]} > 0)) && PROC_CWD_SCAN=ok
}

lock_past_idle_window() {
  local since="$1" now cutoff
  if ! worktree_timestamp_valid "$since"; then
    STALE_NOTE="not provable: the lock has no valid creation timestamp"
    return 1
  fi
  printf -v now '%(%s)T' -1
  TZ=UTC0 printf -v cutoff '%(%Y-%m-%dT%H:%M:%SZ)T' "$((now - 10#$idle_minutes * 60))"
  if [[ ! "$since" < "$cutoff" ]]; then
    STALE_NOTE="not provable: the lock was set within $idle_minutes minutes ($since)"
    return 1
  fi
}

sessionless_stale() {
  local wt="$1" host="$2" since="$3" pid cwd rc hit line
  if [[ "$host" != "$THIS_HOST" ]]; then
    STALE_NOTE="not provable: the lock is from host $host, not this host"
    return 1
  fi
  [[ -n "$HOST_KERNEL" ]] || HOST_KERNEL="$(uname -s 2>/dev/null)"
  if [[ "$HOST_KERNEL" != Linux ]]; then
    STALE_NOTE="not provable: a lock that names no session is judged on Linux only"
    return 1
  fi
  lock_past_idle_window "$since" || return 1
  session_is_free "$wt" || return 1
  scan_proc_cwds
  if [[ "$PROC_CWD_SCAN" != ok ]]; then
    STALE_NOTE="not provable: cannot read process working directories under /proc"
    return 1
  fi
  for line in "${PROC_CWDS[@]}"; do
    cwd="${line#*$'\t'}"
    if at_or_under "$cwd" "$wt"; then
      pid="${line%%$'\t'*}"
      STALE_NOTE="not provable: process ${pid##*/} works in $cwd"
      return 1
    fi
  done
  scan_recent_transcripts
  case "$RECENT_SCAN" in
    unreadable)
      STALE_NOTE="not provable: transcript directory $TRANSCRIPT_DIR is unreadable"
      return 1
      ;;
    failed)
      STALE_NOTE="not provable: scanning $TRANSCRIPT_DIR failed"
      return 1
      ;;
    *) ;;
  esac
  if ((${#RECENT_TRANSCRIPTS[@]} > 0)); then
    hit="$(transcript_naming "$wt")"
    rc=$?
    if ((rc == 0)); then
      STALE_NOTE="not provable: transcript $hit changed within $idle_minutes minutes and names $wt"
      return 1
    elif ((rc != 1)); then
      STALE_NOTE="not provable: a transcript under $TRANSCRIPT_DIR changed within $idle_minutes minutes could not be read"
      return 1
    fi
  fi
  STALE_NOTE="stale: lock from $host since $since names no session, and no live session, process or transcript within $idle_minutes minutes works in $wt"
  return 0
}

THIS_HOST=""
stale_verdict() {
  local idx reason host sid hit
  if ! find_worktree_index "$1"; then
    STALE_NOTE="not a registered worktree: $1"
    return "$EX_ENV"
  fi
  idx="$WT_INDEX"
  reason="${WT_REASONS[idx]}"
  if ((WT_IS_LINKED[idx] == 0)) || [[ -z "$reason" ]]; then
    STALE_NOTE="not provable: ${WT_PATHS[idx]} is not a linked worktree with a lock reason"
    return "$EX_UNCLAIMED_REPORT"
  fi
  [[ -n "$THIS_HOST" ]] || THIS_HOST="$(worktree_host_name)"
  if ! worktree_reason_lane "$reason" >/dev/null; then
    local sessionless='lane active on ([^ ]+) since ([0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z)'
    if [[ "$reason" =~ $sessionless ]]; then
      sessionless_stale "${WT_PATHS[idx]}" "${BASH_REMATCH[1]}" "${BASH_REMATCH[2]}" || return "$EX_UNCLAIMED_REPORT"
      return "$EX_OK"
    fi
    STALE_NOTE="not provable: the lock reason names no session: $reason"
    return "$EX_UNCLAIMED_REPORT"
  fi
  host="${BASH_REMATCH[1]}"
  sid="${BASH_REMATCH[2]}"
  if [[ "$host" != "$THIS_HOST" ]]; then
    STALE_NOTE="not provable: the lock is from host $host, not this host"
    return "$EX_UNCLAIMED_REPORT"
  fi
  local since="${reason#*" session $sid since "}"
  lock_past_idle_window "${since%%;*}" || return "$EX_UNCLAIMED_REPORT"
  session_is_free "${WT_PATHS[idx]}" "$sid" || return "$EX_UNCLAIMED_REPORT"
  if ((batch)); then
    scan_transcripts '*.jsonl'
  else
    scan_transcripts "$sid.jsonl" -quit
  fi
  case "$TRANSCRIPT_SCAN" in
    unreadable)
      STALE_NOTE="not provable: transcript directory $TRANSCRIPT_DIR is unreadable"
      return "$EX_UNCLAIMED_REPORT"
      ;;
    failed)
      STALE_NOTE="not provable: scanning $TRANSCRIPT_DIR failed"
      return "$EX_UNCLAIMED_REPORT"
      ;;
    *) ;;
  esac
  if [[ "$TRANSCRIPTS" == *"/$sid.jsonl"$'\n'* ]]; then
    hit="${TRANSCRIPTS%%"/$sid.jsonl"$'\n'*}"
    STALE_NOTE="not provable: transcript ${hit##*$'\n'}/$sid.jsonl changed within $idle_minutes minutes"
    return "$EX_UNCLAIMED_REPORT"
  fi
  STALE_NOTE="stale: session $sid on $host has no transcript change in $idle_minutes minutes"
  return "$EX_OK"
}

do_stale() {
  local rc
  stale_verdict "$path"
  rc=$?
  if ((rc == EX_ENV)); then
    printf '%s: %s\n' "$PROG" "$STALE_NOTE" >&2
  else
    printf '%s\n' "$STALE_NOTE"
  fi
  return "$rc"
}

do_stale_batch() {
  local input canon rc i
  local -a inputs=()
  while IFS= read -r -d '' input || [[ -n "$input" ]]; do
    [[ -n "$input" ]] || continue
    if [[ "$input" == *$'\t'* || "$input" == *$'\n'* ]]; then
      printf '%s: stale --batch: a path holds a tab or newline: %q\n' "$PROG" "$input" >&2
      return "$EX_USAGE"
    fi
    inputs+=("$input")
  done
  [[ ${#inputs[@]} -gt 0 ]] || return "$EX_OK"
  for i in "${!inputs[@]}"; do
    canonicalize_path_to canon "${inputs[i]}"
    stale_verdict "$canon"
    rc=$?
    printf '%s\t%s\t%s\n' "$rc" "${inputs[i]}" "${STALE_NOTE//[$'\t\n']/ }"
  done
  return "$EX_OK"
}
