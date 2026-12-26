#!/usr/bin/env bash
# Exit codes:
#   0  report: no unclaimed linked worktrees
#      stale: provably stale (one evidence line printed)
#      stale --batch: every path evaluated (each row carries its own exit)
#      claim: locked, or already claimed by this session
#      check-enter: our claim, or path is not a linked worktree
#      release: unlocked this session's lock, or the tree was already unlocked
#      handover: the lock now names NEW (or already did), or the branch is
#      [gone] upstream and the lock was released instead
#      take: the lock now names this session: it was unlocked, already ours,
#      or a provably stale claim taken over (a [gone] branch's claim is
#      replaced, not handed over)
#   1  report: one or more linked worktrees are unlocked (UNCLAIMED)
#      stale: not provably stale (unlocked, reasonless, another host, a running
#      process holds the session, the session registry is missing or malformed,
#      the lock is recent or undated, or a transcript changed within the idle
#      window; for a session-less
#      "lane active on <host> since <utc>" lock: set within the idle window, a
#      live session with no cwd or one at or under the path, a process whose cwd
#      is there, a recent transcript naming the path or unreadable, an
#      unconvertible cwd, or a host other than Linux)
#   2  usage (release: main worktree, or no session id to prove ownership;
#      handover: main worktree, or --session-id / --to missing;
#      take: main worktree, or no session id to take it for)
#   3  check-enter: the worktree is unlocked (UNCLAIMED)
#      handover: the worktree is unlocked, so there is no claim to hand over
#   4  check-enter: foreign live claim or reasonless manual lock (reason printed)
#      claim: path already has a foreign claim or reasonless manual lock
#      release: the lock is foreign, reasonless, or carries no session
#      handover: the lock names a session other than OLD (reason printed), or
#      carries no reason at all
#      take: a reasonless lock, or a claim not provably stale (reason printed)
#      handover, take: the lock changed between the read and the re-lock
#   5  environment: not a git repository, or path is not a registered worktree
#      handover, take: git could not lock or re-lock (the old reason is
#      restored when it can be)
set -uo pipefail

PROG=${0##*/}

SCRIPT_DIR="${BASH_SOURCE[0]%/*}"
[[ "$SCRIPT_DIR" == "${BASH_SOURCE[0]}" ]] && SCRIPT_DIR=.
# shellcheck source=lib/worktree-path-lib.sh
source "$SCRIPT_DIR/lib/worktree-path-lib.sh"

EX_OK=0
EX_UNCLAIMED_REPORT=1
EX_USAGE=2
EX_UNCLAIMED=3
EX_FOREIGN=4
EX_ENV=5

usage() {
  cat >&2 <<EOF
Usage:
  $PROG report [--repo-dir DIR] [--root DIR]
  $PROG claim <path> [--repo-dir DIR] [--session-id ID]
  $PROG claim --all-unclaimed [--include-gone] [--repo-dir DIR] [--session-id ID]
  $PROG check-enter <path> [--repo-dir DIR] [--session-id ID]
  $PROG release <path> [--repo-dir DIR] [--session-id ID]
  $PROG handover <path> --session-id OLD --to NEW [--repo-dir DIR]
  $PROG take <path> [--repo-dir DIR] [--session-id ID] [--idle-minutes N]
  $PROG stale <path> [--repo-dir DIR] [--idle-minutes N] [--caller-session-id ID]
  $PROG stale --batch --repo-dir DIR [--idle-minutes N] [--caller-session-id ID] < NUL-delimited paths
EOF
  exit "$EX_USAGE"
}

die_usage() {
  printf '%s: %s\n' "$PROG" "$1" >&2
  exit "$EX_USAGE"
}

# shellcheck source=lib/worktree-facts.sh
source "$SCRIPT_DIR/lib/worktree-facts.sh" || {
  echo "error: cannot load lib/worktree-facts.sh" >&2
  exit "$EX_ENV"
}

git_unlocated() {
  (
    unset GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR GIT_CEILING_DIRECTORIES \
      GIT_DISCOVERY_ACROSS_FILESYSTEM GIT_INDEX_FILE GIT_PREFIX \
      GIT_OBJECT_DIRECTORY GIT_CONFIG
    git "$@"
  )
}

normalize_path() {
  local collapsed
  collapsed=$(worktree_path_normalize "${1%$'\r'}")
  printf '%s' "${collapsed:-.}"
}

canonicalize_path() {
  local out
  canonicalize_path_to out "$@"
  printf '%s' "$out"
}

CANON_PARENT=""
CANON_PARENT_PHYS=""
canonicalize_path_to() {
  local __var="$1" p="$2" base="${3:-$PWD}" here="$PWD" phys
  p="${p%$'\r'}"
  if [[ "$p" == \~/* && -n "${HOME:-}" ]]; then
    p="${HOME}/${p#\~/}"
  fi
  if [[ "$p" != /* && ! "$p" =~ ^[A-Za-z]:/ ]]; then
    p="${base%/}/$p"
  fi
  if [[ "$p" == *//* || "$p" == */./* || "$p" == */../* || "$p" == */. || "$p" == */.. || "$p" == ?*/ ]]; then
    p="$(normalize_path "$p")"
  fi
  local parent="${p%/*}"
  if [[ -d "$p" && ! -L "$p" && -n "$parent" && "$parent" == "$CANON_PARENT" ]]; then
    p="${CANON_PARENT_PHYS}/${p##*/}"
  elif [[ -d "$p" && -d "$here" ]] && CDPATH='' builtin cd -P -- "$p" 2>/dev/null; then
    phys="$PWD"
    builtin cd -- "$here" || exit "$EX_ENV"
    if [[ ! -L "$p" && -n "$parent" ]]; then
      CANON_PARENT="$parent"
      CANON_PARENT_PHYS="${phys%/*}"
    fi
    p="$phys"
  elif [[ -d "$p" ]]; then
    phys="$(cd "$p" && pwd -P 2>/dev/null)" || phys=""
    [[ -n "$phys" ]] && p="$phys"
  elif [[ -e "$p" ]]; then
    local dir
    dir="$(cd "$(dirname -- "$p")" && pwd -P 2>/dev/null)" || dir=""
    if [[ -n "$dir" ]]; then
      p="${dir}/$(basename -- "$p")"
    fi
  fi
  printf -v "$__var" '%s' "$p"
}

resolve_session_id() {
  local sid="${1:-}" name
  if [[ -n "$sid" ]]; then
    printf '%s' "$sid"
    return 0
  fi
  for name in CLAUDE_CODE_SESSION_ID CLAUDE_SESSION_ID AGENT_SESSION_ID ANTIGRAVITY_CONVERSATION_ID CODEX_THREAD_ID; do
    sid="${!name:-}"
    if [[ -n "$sid" && "$sid" != "\${$name}" ]]; then
      printf '%s' "$sid"
      return 0
    fi
  done
}

valid_session_id() {
  [[ "$1" =~ ^[A-Za-z0-9._:-]{1,128}$ ]]
}

parse_worktrees() {
  local repo="$1" porcelain i canon
  WT_PATHS=()
  WT_BRANCHES=()
  WT_REASONS=()
  WT_IS_LOCKED=()
  WT_IS_LINKED=()
  porcelain="$(mktemp)" || return 1
  if ! git_unlocated -C "$repo" worktree list --porcelain -z >"$porcelain"; then
    rm -f "$porcelain"
    return 1
  fi
  worktree_facts_parse_z "$porcelain"
  rm -f "$porcelain"
  [[ ${#WT_FACT_PATH[@]} -gt 0 ]] || return 0
  for i in "${!WT_FACT_PATH[@]}"; do
    [[ "${WT_FACT_BARE[$i]}" == "yes" ]] && continue
    canonicalize_path_to canon "${WT_FACT_PATH[$i]}"
    WT_PATHS+=("$canon")
    WT_BRANCHES+=("${WT_FACT_BRANCH[$i]}")
    WT_REASONS+=("${WT_FACT_LOCKED[$i]}")
    WT_IS_LOCKED+=("${WT_FACT_IS_LOCKED[$i]}")
    if [[ "${WT_FACT_LINKED[$i]}" == "yes" ]]; then
      WT_IS_LINKED+=(1)
    else
      WT_IS_LINKED+=(0)
    fi
  done
}

classify_lock_state() {
  local idx="$1" sid="${2:-}"
  local is_locked="${WT_IS_LOCKED[idx]}" reason="${WT_REASONS[idx]}"
  if [[ "$is_locked" != "yes" ]]; then
    printf 'unlocked'
  elif [[ -z "$reason" ]]; then
    printf 'reasonless'
  elif [[ -n "$sid" ]] && worktree_reason_is_ours "$reason" "$sid"; then
    printf 'ours'
  else
    printf 'foreign'
  fi
}

find_worktree_index() {
  local target="$1" i best=-1 best_len=0
  for i in "${!WT_PATHS[@]}"; do
    local wt="${WT_PATHS[i]}"
    if [[ "$target" == "$wt" || "$target" == "$wt"/* ]]; then
      if ((${#wt} > best_len)); then
        best="$i"
        best_len=${#wt}
      fi
    fi
  done
  WT_INDEX="$best"
  ((best >= 0))
}

resolve_repo_dir() {
  local dir="${1:-.}"
  git_unlocated -C "$dir" rev-parse --git-dir >/dev/null 2>&1 || return 1
  printf '%s' "$dir"
}

cmd="${1:-}"
[[ -n "$cmd" ]] || usage
shift

repo_dir=""
session_id=""
caller_session_id=""
session_id_given=0
to_session=""
path=""
all_unclaimed=0
include_gone=0
batch=0
idle_minutes=120
root_dir=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --repo-dir)
      [[ $# -ge 2 ]] || usage
      repo_dir="$2"
      shift 2
      ;;
    --session-id)
      [[ $# -ge 2 ]] || usage
      session_id="$2"
      [[ -z "$2" ]] || session_id_given=1
      shift 2
      ;;
    --caller-session-id)
      [[ $# -ge 2 ]] || usage
      caller_session_id="$2"
      shift 2
      ;;
    --to)
      [[ $# -ge 2 ]] || usage
      to_session="$2"
      shift 2
      ;;
    --root)
      [[ $# -ge 2 ]] || usage
      root_dir="$2"
      shift 2
      ;;
    --idle-minutes)
      [[ $# -ge 2 ]] || usage
      idle_minutes="$2"
      shift 2
      ;;
    --all-unclaimed)
      all_unclaimed=1
      shift
      ;;
    --include-gone)
      include_gone=1
      shift
      ;;
    --batch)
      batch=1
      shift
      ;;
    -h | --help)
      usage
      ;;
    --)
      shift
      if [[ $# -gt 1 || ($# -eq 1 && -n "$path") ]]; then
        printf '%s: unexpected argument: %s\n' "$PROG" "${!#}" >&2
        usage
      fi
      path="${1:-$path}"
      break
      ;;
    -*)
      printf '%s: unknown flag: %s\n' "$PROG" "$1" >&2
      usage
      ;;
    *)
      if [[ -n "$path" ]]; then
        printf '%s: unexpected argument: %s\n' "$PROG" "$1" >&2
        usage
      fi
      path="$1"
      shift
      ;;
  esac
done

session_id="$(resolve_session_id "$session_id")"
if [[ -n "$session_id" ]] && ! valid_session_id "$session_id"; then
  die_usage '--session-id must match ^[A-Za-z0-9._:-]{1,128}$'
fi
if [[ -n "$caller_session_id" ]] && ! valid_session_id "$caller_session_id"; then
  die_usage '--caller-session-id must match ^[A-Za-z0-9._:-]{1,128}$'
fi

case "$cmd" in
  report | stale) ;;
  claim)
    ((all_unclaimed)) || [[ -n "$path" ]] || die_usage 'claim requires a path or --all-unclaimed'
    ((all_unclaimed)) && [[ -n "$path" ]] && die_usage 'claim: pass a path or --all-unclaimed, not both'
    ;;
  check-enter)
    [[ -n "$path" ]] || die_usage 'check-enter requires a path'
    ;;
  release)
    [[ -n "$path" ]] || die_usage 'release requires a path'
    [[ -n "$session_id" ]] || die_usage 'release needs --session-id, CLAUDE_CODE_SESSION_ID, or AGENT_SESSION_ID to prove ownership'
    ;;
  handover)
    [[ -n "$path" ]] || die_usage 'handover requires a path'
    [[ "$session_id_given" == 1 && -n "$to_session" ]] || die_usage 'handover needs --session-id OLD and --to NEW'
    valid_session_id "$to_session" || die_usage '--to must match ^[A-Za-z0-9._:-]{1,128}$'
    ;;
  take)
    [[ -n "$path" ]] || die_usage 'take requires a path'
    [[ -n "$session_id" ]] || die_usage 'take needs --session-id, CLAUDE_CODE_SESSION_ID, or AGENT_SESSION_ID to name the session it takes the worktree for'
    ;;
  *)
    printf '%s: unknown verb: %s\n' "$PROG" "$cmd" >&2
    usage
    ;;
esac

[[ "$cmd" != handover && -n "$to_session" ]] && die_usage '--to applies to handover only'
((include_gone)) && [[ "$cmd" != claim || "$all_unclaimed" == 0 ]] && die_usage '--include-gone applies to claim --all-unclaimed only'
((batch)) && [[ "$cmd" != stale ]] && die_usage '--batch applies to stale only'
((batch)) && [[ -n "$path" ]] && die_usage 'stale --batch reads its paths from stdin, not arguments'
((batch)) && [[ -z "$repo_dir" ]] && die_usage 'stale --batch needs --repo-dir'
[[ "$cmd" == stale && "$batch" == 0 && -z "$path" ]] && die_usage 'stale requires a path'
[[ "$idle_minutes" =~ ^[0-9]{1,9}$ ]] || die_usage '--idle-minutes must be a non-negative integer'
[[ -n "$root_dir" && "$cmd" != report ]] && die_usage '--root applies to report only'
[[ "$cmd" == report && -n "$path" ]] && die_usage 'report takes no path'

if [[ -n "$path" ]]; then
  path="$(canonicalize_path "$path")"
fi
if [[ -n "$repo_dir" ]]; then
  repo_dir="$(canonicalize_path "$repo_dir")"
fi

repo_hint="$repo_dir"
if [[ -z "$repo_hint" && -n "$path" ]]; then
  repo_hint="$path"
fi
if ! repo_dir="$(resolve_repo_dir "$repo_hint")"; then
  printf '%s: not a git repository: %s\n' "$PROG" "${repo_hint:-$PWD}" >&2
  exit "$EX_ENV"
fi

case "$cmd" in
  claim | release | handover | take)
    if ! worktree_claim_guard "$repo_dir"; then
      printf '%s: worktree claim guard busy or unavailable in %s\n' "$PROG" "$repo_dir" >&2
      exit "$EX_ENV"
    fi
    ;;
  *) ;;
esac
if ! parse_worktrees "$repo_dir"; then
  printf '%s: could not list worktrees in %s (%s)\n' "$PROG" "$repo_dir" "$(worktree_list_z_floor_note)" >&2
  exit "$EX_ENV"
fi

do_report() {
  local i unclaimed=0 claimed=0 reasonless=0 linked=0 outside=0 root="" state
  [[ -z "$root_dir" ]] || root="$(canonicalize_path "$root_dir")"
  for i in "${!WT_PATHS[@]}"; do
    ((WT_IS_LINKED[i])) || continue
    linked=$((linked + 1))
    state="$(classify_lock_state "$i")"
    case "$state" in
      unlocked)
        printf 'UNCLAIMED\t%s\n' "${WT_PATHS[i]}"
        unclaimed=$((unclaimed + 1))
        if [[ -n "$root" && "${WT_PATHS[i]}" != "$root"/* ]]; then
          outside=$((outside + 1))
        fi
        ;;
      reasonless)
        printf 'LOCKED_NO_REASON\t%s\n' "${WT_PATHS[i]}"
        reasonless=$((reasonless + 1))
        ;;
      *)
        printf 'CLAIMED\t%s\t%s\n' "${WT_PATHS[i]}" "${WT_REASONS[i]}"
        claimed=$((claimed + 1))
        ;;
    esac
  done
  if ((reasonless > 0)); then
    printf '%s: %d linked, %d unclaimed, %d claimed, %d locked without reason\n' \
      "$PROG" "$linked" "$unclaimed" "$claimed" "$reasonless" >&2
  else
    printf '%s: %d linked, %d unclaimed, %d claimed\n' \
      "$PROG" "$linked" "$unclaimed" "$claimed" >&2
  fi
  if [[ -n "$root" ]]; then
    printf '%s: %d unclaimed outside the worktree root %s\n' "$PROG" "$outside" "$root" >&2
  fi
  ((unclaimed == 0)) || return "$EX_UNCLAIMED_REPORT"
}

linked_index() {
  if ! find_worktree_index "$path"; then
    printf '%s: not a registered worktree: %s\n' "$PROG" "$path" >&2
    return "$EX_ENV"
  fi
  if ((WT_IS_LINKED[WT_INDEX] == 0)); then
    printf '%s: refusing to %s the main worktree: %s\n' "$PROG" "$1" "${WT_PATHS[WT_INDEX]}" >&2
    return "$EX_USAGE"
  fi
}

worktree_git() {
  git_unlocated -C "$repo_dir" worktree "$@" >&2 && return 0
  printf '%s: git worktree %s failed for %s\n' "$PROG" "$1" "${!#}" >&2
  return 1
}

ensure_claim_session() {
  [[ -z "$session_id" ]] || return 0
  local host="${HOSTNAME:-unknown-host}" rand
  rand="$(date -u +%s%N 2>/dev/null || date -u +%s)"
  session_id="term-${host}-$$-${rand}"
  session_id="${session_id//[^A-Za-z0-9._:-]/-}"
  if ! valid_session_id "$session_id"; then
    session_id="term-$$"
  fi
}

lock_one() {
  local idx="$1" wt_path existing state reason since utc
  wt_path="${WT_PATHS[idx]}"
  existing="${WT_REASONS[idx]}"
  state="$(classify_lock_state "$idx" "$session_id")"
  case "$state" in
    ours)
      since="${existing#*" session $session_id since "}"
      since="${since%%;*}"
      TZ=UTC0 printf -v utc '%(%Y-%m-%dT%H:%M:%SZ)T' -1
      if worktree_timestamp_valid "$since" && [[ "$since" < "$utc" ]]; then
        reason="${existing/ since $since/ since $utc}"
        relock "$wt_path" "$existing" "$reason" || return
        existing="$reason"
      fi
      printf '%s\n' "$existing"
      return "$EX_OK"
      ;;
    foreign)
      printf '%s: already claimed: %s\n' "$PROG" "$existing" >&2
      return "$EX_FOREIGN"
      ;;
    reasonless)
      printf '%s: already locked without a reason: %s\n' "$PROG" "$wt_path" >&2
      return "$EX_FOREIGN"
      ;;
    unlocked) ;;
    *)
      printf '%s: unexpected lock state: %s\n' "$PROG" "$state" >&2
      return "$EX_ENV"
      ;;
  esac
  reason="$(worktree_lock_reason worktree-claim.sh "$session_id")"
  worktree_git lock --reason "$reason" "$wt_path" || return "$EX_ENV"
  printf '%s\n' "$reason"
  return "$EX_OK"
}

do_claim_one() {
  linked_index claim || return
  ensure_claim_session
  lock_one "$WT_INDEX"
}

do_claim_all() {
  local i rc=0 any=0 b track state
  local -A gone_branches=()
  ensure_claim_session
  if ((include_gone == 0)); then
    while IFS=$'\t' read -r b track; do
      [[ "$track" == '[gone]' ]] && gone_branches["$b"]=1
    done < <(git_unlocated -C "$repo_dir" for-each-ref --format='%(refname:short)%09%(upstream:track)' refs/heads 2>/dev/null)
  fi
  for i in "${!WT_PATHS[@]}"; do
    ((WT_IS_LINKED[i])) || continue
    state="$(classify_lock_state "$i" "$session_id")"
    [[ "$state" == "unlocked" ]] || continue
    b="${WT_BRANCHES[i]#refs/heads/}"
    if ((include_gone == 0)) && [[ -n "$b" && -n "${gone_branches[$b]+x}" ]]; then
      continue
    fi
    any=1
    lock_one "$i" || rc=$?
  done
  if ((any == 0)); then
    printf '%s: no unclaimed linked worktrees\n' "$PROG" >&2
  fi
  return "$rc"
}

do_check_enter() {
  local idx wt reason state
  if ! find_worktree_index "$path"; then
    return "$EX_OK"
  fi
  idx="$WT_INDEX"
  if ((WT_IS_LINKED[idx] == 0)); then
    return "$EX_OK"
  fi
  wt="${WT_PATHS[idx]}"
  reason="${WT_REASONS[idx]}"
  state="$(classify_lock_state "$idx" "$session_id")"
  case "$state" in
    unlocked)
      printf 'UNCLAIMED: %s carries no lock reason\n' "$wt" >&2
      printf '  claim it first: %s claim %s --session-id <session-id>\n' "$PROG" "$wt" >&2
      return "$EX_UNCLAIMED"
      ;;
    ours)
      printf 'CLAIMED: %s\n' "$reason"
      return "$EX_OK"
      ;;
    reasonless)
      printf 'FOREIGN CLAIM: locked without a reason\n' >&2
      printf '  path: %s\n' "$wt" >&2
      printf '  stop: a manual lock without a reason holds this worktree; do not write here\n' >&2
      return "$EX_FOREIGN"
      ;;
    foreign)
      printf 'FOREIGN CLAIM: %s\n' "$reason" >&2
      printf '  path: %s\n' "$wt" >&2
      printf '  stop: another session holds a live claim on this worktree; do not write here\n' >&2
      return "$EX_FOREIGN"
      ;;
    *)
      printf '%s: unexpected lock state: %s\n' "$PROG" "$state" >&2
      return "$EX_ENV"
      ;;
  esac
}

do_release() {
  linked_index release || return
  local wt="${WT_PATHS[WT_INDEX]}" reason="${WT_REASONS[WT_INDEX]}" state
  state="$(classify_lock_state "$WT_INDEX" "$session_id")"
  case "$state" in
    unlocked)
      printf '%s: not locked: %s\n' "$PROG" "$wt" >&2
      return "$EX_OK"
      ;;
    reasonless)
      printf '%s: not released, the lock carries no reason, so it names no session: %s\n' "$PROG" "$wt" >&2
      return "$EX_FOREIGN"
      ;;
    foreign)
      printf '%s: not released, the lock is not this session'\''s: %s\n' "$PROG" "$reason" >&2
      return "$EX_FOREIGN"
      ;;
    ours)
      worktree_git unlock "$wt" || return "$EX_ENV"
      printf 'released %s\n' "$wt"
      ;;
    *)
      printf '%s: unexpected lock state: %s\n' "$PROG" "$state" >&2
      return "$EX_ENV"
      ;;
  esac
}

branch_is_gone() {
  local branch="${WT_BRANCHES[$1]#refs/heads/}"
  [[ -n "$branch" && "$(git_unlocated -C "$repo_dir" for-each-ref --format='%(upstream:track)' "refs/heads/$branch" 2>/dev/null)" == '[gone]' ]]
}

relock() {
  local wt="$1" old_reason="$2" new_reason="$3"
  if ! parse_worktrees "$repo_dir" || ! find_worktree_index "$wt" ||
    [[ "${WT_IS_LOCKED[WT_INDEX]}" != yes || "${WT_REASONS[WT_INDEX]}" != "$old_reason" ]]; then
    printf '%s: not re-locked, the lock on %s changed after it was read; read git worktree list --porcelain for its state\n' "$PROG" "$wt" >&2
    return "$EX_FOREIGN"
  fi
  worktree_git unlock "$wt" || return "$EX_ENV"
  if ! worktree_git lock --reason "$new_reason" "$wt"; then
    git_unlocated -C "$repo_dir" worktree lock --reason "$old_reason" "$wt" >&2 ||
      printf '%s: the old lock could not be restored on %s; read git worktree list --porcelain for its state\n' "$PROG" "$wt" >&2
    return "$EX_ENV"
  fi
}

do_handover() {
  linked_index "hand over" || return
  local wt="${WT_PATHS[WT_INDEX]}" reason="${WT_REASONS[WT_INDEX]}" creator=worktree-claim.sh new_reason state
  state="$(classify_lock_state "$WT_INDEX" "$session_id")"
  case "$state" in
    reasonless)
      printf '%s: not handed over, the lock carries no reason, so it names no session: %s\n' "$PROG" "$wt" >&2
      return "$EX_FOREIGN"
      ;;
    unlocked)
      printf '%s: not locked, no claim to hand over: %s\n' "$PROG" "$wt" >&2
      printf '  claim it instead: %s claim %s --session-id %s\n' "$PROG" "$wt" "$to_session" >&2
      return "$EX_UNCLAIMED"
      ;;
    foreign | ours) ;;
    *)
      printf '%s: unexpected lock state: %s\n' "$PROG" "$state" >&2
      return "$EX_ENV"
      ;;
  esac
  if [[ "$(classify_lock_state "$WT_INDEX" "$to_session")" == "ours" ]]; then
    printf '%s\n' "$reason"
    return "$EX_OK"
  fi
  if [[ "$state" != "ours" ]]; then
    printf '%s: not handed over, the lock does not name session %s: %s\n' "$PROG" "$session_id" "$reason" >&2
    return "$EX_FOREIGN"
  fi
  if branch_is_gone "$WT_INDEX"; then
    worktree_git unlock "$wt" || return "$EX_ENV"
    printf 'released %s: branch %s is [gone] upstream, so the claim ends instead of passing to %s\n' \
      "$wt" "${WT_BRANCHES[WT_INDEX]#refs/heads/}" "$to_session"
    return "$EX_OK"
  fi
  [[ "$reason" == worktree-create.sh:* ]] && creator=worktree-create.sh
  new_reason="$(worktree_lock_reason "$creator" "$to_session")"
  relock "$wt" "$reason" "$new_reason" || return
  printf '%s\n' "$new_reason"
}

do_take() {
  linked_index take || return
  local idx="$WT_INDEX" wt="${WT_PATHS[WT_INDEX]}" reason="${WT_REASONS[WT_INDEX]}" creator=worktree-claim.sh new_reason lane
  case "$(classify_lock_state "$idx" "$session_id")" in
    unlocked | ours)
      lock_one "$idx"
      return
      ;;
    reasonless)
      printf '%s: not taken, the worktree at %s is locked with no reason, so it names no session; unlock it by hand if it is free\n' "$PROG" "$wt" >&2
      return "$EX_FOREIGN"
      ;;
    *) ;;
  esac
  if ! stale_verdict "$wt"; then
    printf '%s: not taken, another session may hold the claim on %s: %s\n' "$PROG" "$wt" "$reason" >&2
    printf '  %s\n' "$STALE_NOTE" >&2
    if lane="$(worktree_reason_lane "$reason")"; then
      printf '  finish in that session, or hand it over: %s handover %s --session-id %s --to %s\n' \
        "$PROG" "$wt" "${lane#* }" "$session_id" >&2
    else
      printf '  the lock names no session; unlock it by hand (git worktree unlock) if no session is working there\n' >&2
    fi
    return "$EX_FOREIGN"
  fi
  printf '%s\n' "$STALE_NOTE" >&2
  if branch_is_gone "$idx"; then
    printf '%s: branch %s is [gone] upstream, so the stale claim ends and a new one starts\n' \
      "$PROG" "${WT_BRANCHES[idx]#refs/heads/}" >&2
  elif [[ "$reason" == worktree-create.sh:* ]]; then
    creator=worktree-create.sh
  fi
  new_reason="$(worktree_lock_reason "$creator" "$session_id")"
  relock "$wt" "$reason" "$new_reason" || return
  printf '%s\n' "$new_reason"
}

# shellcheck source=lib/worktree-claim-stale.sh
source "$SCRIPT_DIR/lib/worktree-claim-stale.sh" || {
  echo "error: cannot load lib/worktree-claim-stale.sh" >&2
  exit "$EX_ENV"
}

case "$cmd" in
  stale) if ((batch)); then do_stale_batch; else do_stale; fi ;;
  report) do_report ;;
  claim) if ((all_unclaimed)); then do_claim_all; else do_claim_one; fi ;;
  check-enter) do_check_enter ;;
  release) do_release ;;
  handover) do_handover ;;
  take) do_take ;;
  *) ;;
esac
exit $?
