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
# shellcheck source=../hooks/worktree-path-lib.sh
source "$SCRIPT_DIR/../hooks/worktree-path-lib.sh"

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
  $PROG stale <path> [--repo-dir DIR] [--idle-minutes N]
  $PROG stale --batch --repo-dir DIR [--idle-minutes N] < NUL-delimited paths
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
  # shellcheck disable=SC2088
  if [[ "$p" == "~/"* && -n "${HOME:-}" ]]; then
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
  for name in CLAUDE_CODE_SESSION_ID CLAUDE_SESSION_ID; do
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
    [[ -n "$session_id" ]] || die_usage 'release needs --session-id or CLAUDE_CODE_SESSION_ID to prove ownership'
    ;;
  handover)
    [[ -n "$path" ]] || die_usage 'handover requires a path'
    [[ "$session_id_given" == 1 && -n "$to_session" ]] || die_usage 'handover needs --session-id OLD and --to NEW'
    valid_session_id "$to_session" || die_usage '--to must match ^[A-Za-z0-9._:-]{1,128}$'
    ;;
  take)
    [[ -n "$path" ]] || die_usage 'take requires a path'
    [[ -n "$session_id" ]] || die_usage 'take needs --session-id or CLAUDE_CODE_SESSION_ID to name the session it takes the worktree for'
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
  local list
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
  mapfile -t -d '' RECENT_TRANSCRIPTS <"$list"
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
  # shellcheck source=lib/worktree-holders.sh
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
  local wt="$1" host="$2" since="$3" sid pid start cwd canon rc hit line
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
