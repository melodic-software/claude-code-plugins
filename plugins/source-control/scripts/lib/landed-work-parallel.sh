#!/usr/bin/env bash
# shellcheck disable=SC2034,SC2154,SC2329 # sourced by landed-work.sh which owns target arrays, WORKDIR, and helpers

write_kv() {
  local out="$1"
  shift
  : >"$out"
  while (($# >= 2)); do
    printf '%s=%q\n' "$1" "$2" >>"$out"
    shift 2
  done
}

run_bounded_jobs() {
  local max_jobs="$1" active=0 idx
  shift
  local fn="$1"
  shift
  if ((max_jobs <= 1 || $# <= 1)); then
    for idx in "$@"; do
      "$fn" "$idx"
    done
    return 0
  fi
  for idx in "$@"; do
    { "$fn" "$idx" || true; } &
    active=$((active + 1))
    if ((active >= max_jobs)); then
      local wrc=0
      wait -n 2>/dev/null || wrc=$?
      if ((wrc == 127 || wrc == 2)); then
        wait
        active=0
      else
        active=$((active - 1))
      fi
    fi
  done
  wait
}

phase1_worker() {
  local idx="$1" p="${T_PATH[$1]}" wdir="$WORKDIR/w.$1"
  local reason="" unpushed="" head="${T_HEAD[$1]}" branch="${T_BRANCH[$1]}"
  local landed="" method="none" base_col="" inprog="none"
  local staged="0" unstaged="0" conflicted="0" untracked="0"
  local notgit="no" bare="no" need_p2="no" base_ref="" base_sha="" mb="" repo_common=""
  mkdir -p "$wdir"
  local WORKDIR="$wdir"
  if [[ ! -d "$p" ]]; then
    reason="path-absent"
  elif ! is_worktree_root "$p"; then
    reason="not-a-worktree-root; probing it with git -C reports the containing repository"
  fi
  if [[ -n "$reason" ]]; then
    write_kv "$wdir/p1.env" notgit yes bare no unpushed "?" landed "?" method none base "" \
      inprog "?" staged "?" unstaged "?" conflicted "?" untracked "?" head "$head" branch "$branch" \
      reason "$reason" need_p2 no base_ref "" base_sha "" mb "" repo_common ""
    return 0
  fi
  if [[ "$(git -C "$p" rev-parse --is-bare-repository 2>/dev/null)" == "true" ]]; then
    write_kv "$wdir/p1.env" notgit no bare yes unpushed "n/a" landed "n/a" method none base "" \
      inprog none staged 0 unstaged 0 conflicted 0 untracked 0 head "$head" branch "(bare)" \
      reason "bare-repository; holds no working tree to strand" need_p2 no base_ref "" base_sha "" mb "" repo_common ""
    return 0
  fi
  unpushed=$(git -C "$p" rev-list --count HEAD --not --remotes 2>/dev/null) || unpushed=""
  unpushed="${unpushed:-?}"
  if [[ -z "$head" ]]; then
    head=$(git -C "$p" rev-parse HEAD 2>/dev/null || printf '')
  fi
  if [[ -z "$branch" ]]; then
    if branch=$(git -C "$p" symbolic-ref --quiet --short HEAD 2>/dev/null); then
      :
    else
      branch="(detached)"
    fi
  fi
  if [[ "$unpushed" == "0" ]]; then
    local base_err="$wdir/base-resolve.err"
    if base_ref=$(resolve_base "$p") &&
      base_sha=$(git -C "$p" rev-parse --verify "$base_ref^{commit}" 2>"$base_err") &&
      ! { [[ -s "$base_err" ]] && grep -qi 'ambiguous' "$base_err"; } &&
      git -C "$p" merge-base --is-ancestor HEAD "$base_sha" 2>/dev/null; then
      landed="yes"
      method="ancestor"
      base_col="$base_ref@${base_sha:0:12}"
      reason="nothing-unpushed; head-is-ancestor-of-base"
    else
      landed="n/a"
      method="none"
      base_col=""
      reason="nothing-unpushed"
    fi
  else
    need_p2="yes"
    local base_err="$wdir/base-resolve.err"
    if base_ref=$(resolve_base "$p") &&
      base_sha=$(git -C "$p" rev-parse --verify "$base_ref^{commit}" 2>"$base_err") &&
      ! { [[ -s "$base_err" ]] && grep -qi 'ambiguous' "$base_err"; }; then
      mb=$(git -C "$p" merge-base --all "$base_sha" HEAD 2>/dev/null) || mb=""
      if [[ -n "$mb" && "$(printf '%s\n' "$mb" | grep -c .)" -eq 1 ]]; then
        repo_common=$(cd "$p" 2>/dev/null && c=$(git rev-parse --git-common-dir 2>/dev/null) &&
          CDPATH='' cd -- "$c" 2>/dev/null && pwd -P) || repo_common=""
        git -C "$p" rev-list --no-merges "$mb..$base_sha" 2>/dev/null >"$wdir/need-base.commits" || : >"$wdir/need-base.commits"
      else
        mb=""
      fi
    else
      base_ref=""
      base_sha=""
    fi
  fi
  inprog=$(inprogress_of "$p")
  if status_counts "$p"; then
    staged="$S_STAGED"
    unstaged="$S_UNSTAGED"
    conflicted="$S_CONFLICTED"
    untracked="$S_UNTRACKED"
  else
    staged="?"
    unstaged="?"
    conflicted="?"
    untracked="?"
    reason="${reason:+$reason; }status-unreadable: the working tree was not inspected"
  fi
  if [[ "$inprog" != "none" ]]; then
    reason="${reason:+$reason; }$inprog-in-progress: the operation's transient state (staged result recomputable from base, sequencer position) dies with the directory"
  fi
  write_kv "$wdir/p1.env" notgit "$notgit" bare "$bare" unpushed "$unpushed" landed "$landed" \
    method "$method" base "$base_col" inprog "$inprog" staged "$staged" unstaged "$unstaged" \
    conflicted "$conflicted" untracked "$untracked" head "$head" branch "$branch" \
    reason "$reason" need_p2 "$need_p2" base_ref "$base_ref" base_sha "$base_sha" \
    mb "$mb" repo_common "$repo_common"
}

phase2_worker() {
  local idx="$1" p="${T_PATH[$1]}" wdir="$WORKDIR/w.$1"
  local SHARED_BASE_PAIRS="${P2_PAIRS[$1]:-}"
  local WORKDIR="$wdir"
  classify_landed "$p"
  write_kv "$wdir/p2.env" landed "$L_STATE" method "$L_METHOD" base "$L_BASE" l_reason "$L_REASON"
}
