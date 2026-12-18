#!/usr/bin/env bash
# shellcheck disable=SC2034,SC2154 # sourced by worktree-reap.sh and worktree-cleanup.sh which own FACT, DECISION, and guard state
_wt_decide_gh_sh="${BASH_SOURCE[0]%/*}/../../lib/gh.sh"
if [[ -f "$_wt_decide_gh_sh" ]] && ! declare -F gh >/dev/null 2>&1; then
  # shellcheck source=../../lib/gh.sh
  . "$_wt_decide_gh_sh"
fi
unset _wt_decide_gh_sh

decide() {
  local p="$1" final="$2" risk up aged stale_aged rel is_dirty
  DECISION=""
  need() {
    [[ -n "${FACT["$p|$1"]+x}" ]] && return 0
    if ((final)); then DECISION="keep unknown"; else DECISION="pending"; fi
    return 1
  }
  case "${FACT["$p|repo"]:-}" in
    fetch-failed | workspace-down)
      DECISION="keep ${FACT["$p|repo"]}"
      return
      ;;
    *) ;;
  esac
  if [[ "${FACT["$p|missing"]:-}" == yes ]]; then
    if [[ "${FACT["$p|locked"]:-no}" == yes ]]; then
      if [[ "${FACT["$p|stale_rc"]:-}" == 0 ]]; then
        DECISION="prune stale-lock"
        return
      fi
    fi
    DECISION="keep missing"
    return
  fi
  need held || return
  [[ "${FACT["$p|held"]}" == no ]] || {
    DECISION="keep process-holds"
    return
  }
  if [[ "${FACT["$p|in_use"]:-check-failed}" != no ]]; then
    if [[ "${FACT["$p|in_use"]:-check-failed}" == check-failed ]]; then
      DECISION="keep in-use-check-failed"
    else
      DECISION="keep in-use"
    fi
    return
  fi
  if [[ "${FACT["$p|open_pr"]:-no}" == yes ]]; then
    DECISION="keep open-pr"
    return
  fi
  stale_aged="${FACT["$p|stale_aged"]:-no}"
  need detached || return
  if [[ "${FACT["$p|detached"]}" == yes ]]; then
    if [[ "$stale_aged" != yes ]]; then
      DECISION="keep detached"
      return
    fi
    need landed_work || return
    case "${FACT["$p|landed_work"]}" in
      failed)
        DECISION="keep landed-work-failed"
        return
        ;;
      no-row)
        DECISION="keep no-landed-work-row"
        return
        ;;
      *) ;;
    esac
    need inprogress || return
    if [[ "${FACT["$p|inprogress"]}" != none ]]; then
      DECISION="keep operation-in-progress"
      return
    fi
    need changes || return
    if [[ ! "${FACT["$p|changes"]}" =~ ^[0-9]+$ ]]; then
      DECISION="keep unknown"
      return
    fi
    need locked || return
    if [[ "${FACT["$p|locked"]}" == yes ]]; then
      need stale_rc || return
      [[ "${FACT["$p|stale_rc"]}" == 0 ]] || {
        DECISION="keep live-lock"
        return
      }
    fi
    if [[ "${FACT["$p|changes"]}" == 0000 ]]; then
      DECISION="remove aged"
    else
      DECISION="remove aged-force"
    fi
    return
  fi
  need upstream || return
  up="${FACT["$p|upstream"]}"
  need age_ok || return
  if [[ "${FACT["$p|age_ok"]}" != yes && "$stale_aged" != yes ]]; then
    DECISION="keep under-age"
    return
  fi
  need landed_work || return
  case "${FACT["$p|landed_work"]}" in
    failed)
      DECISION="keep landed-work-failed"
      return
      ;;
    no-row)
      DECISION="keep no-landed-work-row"
      return
      ;;
    *) ;;
  esac
  risk="${FACT["$p|risk"]:-}"
  rel="${FACT["$p|release"]:-no}"
  aged="${FACT["$p|aged"]:-no}"
  is_dirty=no
  if [[ "$risk" == dirty || "$risk" == in-progress ||
    "${FACT["$p|inprogress"]:-none}" != none || "${FACT["$p|changes"]:-0000}" != 0000 ]]; then
    is_dirty=yes
  fi
  case "$risk" in
    notgit | bare)
      DECISION="keep not-landed"
      return
      ;;
    STRANDED)
      if [[ "$stale_aged" != yes ]]; then
        [[ "$rel" == yes && "$is_dirty" == no ]] || {
          DECISION="review stranded"
          return
        }
      fi
      ;;
    UNKNOWN)
      if [[ "$stale_aged" != yes ]]; then
        DECISION="review unknown-work"
        return
      fi
      ;;
    superseded)
      if [[ "$stale_aged" != yes ]]; then
        DECISION="keep not-landed"
        return
      fi
      ;;
    in-progress)
      DECISION="keep operation-in-progress"
      return
      ;;
    dirty)
      if [[ "${FACT["$p|inprogress"]:-none}" != none ]]; then
        DECISION="keep operation-in-progress"
        return
      fi
      if [[ "$stale_aged" != yes ]]; then
        DECISION="keep dirty"
        return
      fi
      ;;
    ok | landed)
      if [[ "$is_dirty" == yes && "$stale_aged" != yes ]]; then
        DECISION="keep dirty"
        return
      fi
      ;;
    *)
      DECISION="keep unknown"
      return
      ;;
  esac
  if [[ "$stale_aged" == yes && ("$is_dirty" == yes || "$risk" == STRANDED || "$risk" == UNKNOWN || "$risk" == superseded) ]]; then
    if [[ "${FACT["$p|inprogress"]:-none}" != none ]]; then
      DECISION="keep operation-in-progress"
      return
    fi
    if [[ "${FACT["$p|open_pr"]:-no}" == unknown ]]; then
      DECISION="keep open-pr-unknown"
      return
    fi
    if [[ ! "${FACT["$p|changes"]:-}" =~ ^[0-9]+$ ]]; then
      DECISION="keep unknown"
      return
    fi
    need branch_ok || return
    [[ "${FACT["$p|branch_ok"]}" == yes ]] || {
      DECISION="keep branch-name"
      return
    }
    need locked || return
    if [[ "${FACT["$p|locked"]}" == yes ]]; then
      need stale_rc || return
      [[ "${FACT["$p|stale_rc"]}" == 0 ]] || {
        DECISION="keep live-lock"
        return
      }
    fi
    if [[ "$is_dirty" == yes ]]; then
      DECISION="remove aged-force"
    else
      DECISION="remove aged"
    fi
    return
  fi
  need carried_rc || return
  case "${FACT["$p|carried_rc"]}" in
    0) ;;
    1)
      case "${FACT["$p|carried_status"]:-}" in
        MODIFIED | NEW)
          [[ "$rel" == yes || "$aged" == yes ]] || {
            DECISION="review carried-edited"
            return
          }
          ;;
        NO-MANIFEST)
          [[ "$aged" == yes ]] || {
            DECISION="review no-manifest"
            return
          }
          ;;
        *)
          DECISION="keep carried-unreadable"
          return
          ;;
      esac
      ;;
    *)
      DECISION="keep carried-unreadable"
      return
      ;;
  esac
  need held_files_rc || return
  case "${FACT["$p|held_files_rc"]}" in
    0) ;;
    1)
      [[ "$aged" == yes || "$rel" == yes ]] || {
        DECISION="review held-files"
        return
      }
      ;;
    *)
      DECISION="review held-files-unreadable"
      return
      ;;
  esac
  need branch_ok || return
  [[ "${FACT["$p|branch_ok"]}" == yes ]] || {
    DECISION="keep branch-name"
    return
  }
  need locked || return
  if [[ "${FACT["$p|locked"]}" == yes ]]; then
    need stale_rc || return
    [[ "${FACT["$p|stale_rc"]}" == 0 ]] || {
      DECISION="keep live-lock"
      return
    }
  fi
  if [[ "${FACT["$p|open_pr"]:-no}" == unknown && "$risk" == ok ]]; then
    DECISION="keep open-pr-unknown"
    return
  fi
  if [[ "$risk" == ok && "$up" != gone && "$stale_aged" != yes ]]; then
    DECISION="keep pushed-unlanded"
    return
  fi
  if [[ ("${FACT["$p|carried_rc"]}" == 0 || "$aged" == yes || "$rel" == yes) && ("${FACT["$p|held_files_rc"]}" == 0 || "$aged" == yes || "$rel" == yes) &&
    "${FACT["$p|branch_ok"]}" == yes && "$is_dirty" == no &&
    ("$risk" == landed || "$risk" == ok || ("$risk" == STRANDED && "$rel" == yes)) &&
    ("${FACT["$p|locked"]}" == no || "${FACT["$p|stale_rc"]:-}" == 0) ]]; then
    DECISION="remove landed"
    [[ "$aged" == yes ]] && DECISION="remove aged"
    [[ "$rel" == yes ]] && DECISION="remove released"
  else
    DECISION="keep unknown"
  fi
}

worktree_removal_guard() {
  local wt="$1" branch="$2" expected="$3" ref="refs/heads/$2" gd lock listing rc=0 m_rc=0
  guard_reason=process-scan
  if $on_windows; then
    listing="$(holders_win_listing with_timeout 120)" && [[ -n "$listing" ]] || return 1
    if holders_win_names "$listing" "$wt"; then
      guard_reason=process-entered
      return 1
    fi
  fi
  holders_proc_hold "$wt" "$proc_root" "$find_printf" || rc=$?
  ((rc != 0)) || guard_reason=process-entered
  ((rc == 1)) || return 1
  in_use_match_source "$in_use_report" "$wt" >/dev/null 2>&1 || m_rc=$?
  if ((m_rc == 0)); then
    guard_reason=process-entered
    return 1
  elif ((m_rc != 1)); then
    guard_reason=in-use-check-failed
    return 1
  fi
  guard_reason="head-moved"
  if [[ "$branch" == "(detached)" || "$branch" == "-" ]]; then
    [[ "$(git -C "$wt" rev-parse -q --verify HEAD 2>/dev/null)" == "$expected" ]] || return 1
  else
    [[ "$(git -C "$wt" symbolic-ref -q HEAD 2>/dev/null)" == "$ref" &&
    "$(git -C "$wt" rev-parse -q --verify HEAD 2>/dev/null)" == "$expected" &&
    "$(git -C "$repo" rev-parse -q --verify "$ref" 2>/dev/null)" == "$expected" ]] || return 1
  fi
  gd="$(git -C "$wt" rev-parse --absolute-git-dir 2>/dev/null)" && [[ -d "$gd" ]] || return 1
  if [[ -d "$gd/modules" ]] && [[ -n "$(ls -A -- "$gd/modules" 2>/dev/null)" ]]; then
    guard_reason="submodules-initialized"
    return 1
  fi
  if [[ -f "$wt/.gitmodules" ]]; then
    local _sub_key _sub_path
    while IFS=' ' read -r _sub_key _sub_path; do
      _sub_path="${_sub_path%$'\r'}"
      if [[ -n "$_sub_path" && -e "$wt/$_sub_path/.git" ]]; then
        guard_reason="submodules-initialized"
        return 1
      fi
    done < <(git -C "$wt" config --file "$wt/.gitmodules" --get-regexp '^submodule\..*\.path$' 2>/dev/null)
  fi
  guard_reason="operation-in-progress"
  worktree_operation_idle "$gd" || return 1
  guard_reason="lock-changed"
  [[ ! -e "$gd/index.lock" && ! -L "$gd/index.lock" && ! -L "$gd/locked" ]] || return 1
  if [[ "${cand_locked[$wt]:-no}" == yes ]]; then
    [[ -f "$gd/locked" ]] && lock="$(<"$gd/locked")" && [[ "$lock" == "${cand_reason[$wt]}" ]]
  else
    [[ ! -e "$gd/locked" ]]
  fi
}

worktree_fetch_open_prs() {
  local target_repo="$1" notify_rl="${2:-no}" pr_err="" pr_out="" pr_br="" pr_count=0
  open_prs_known=yes
  $has_own_remote || return 0
  local has_gh=false
  if declare -F gh_present >/dev/null 2>&1; then
    gh_present && has_gh=true
  elif command -v gh >/dev/null 2>&1; then
    has_gh=true
  fi
  if ! $no_pr_proof && ! $gh_limited && $has_gh; then
    pr_err="$(mktemp)"
    if pr_out="$( (cd "$target_repo" && gh pr list --state open --limit 500 --json headRefName --jq '.[].headRefName') 2>"$pr_err")"; then
      while IFS= read -r pr_br; do
        pr_br="${pr_br%$'\r'}"
        if [[ -n "$pr_br" ]]; then
          open_prs["$pr_br"]=1
          pr_count=$((pr_count + 1))
        fi
      done <<<"$pr_out"
      ((pr_count >= 500)) && open_prs_known=no
    else
      open_prs_known=no
      if grep -qi 'rate limit' "$pr_err" 2>/dev/null; then
        gh_limited=true
        [[ "$notify_rl" == yes ]] && printf '  GitHub answered with a rate limit; the merged-PR proof is off for the rest of this run\n'
      fi
    fi
    rm -f -- "$pr_err"
    gh_calls=$((${gh_calls:-0} + 1))
  else
    open_prs_known=no
  fi
}

worktree_sweep_empty_parents() {
  local parent_dir="${1%/*}"
  while path_under_any_root "$parent_dir"; do
    rmdir -- "$parent_dir" 2>/dev/null || break
    parent_dir="${parent_dir%/*}"
  done
}

worktree_delete_branch_at_tip() {
  local repo="$1" br="$2" expected_tip="$3" wf_script wt_list="" _wp _wh wb _b _wl _lk _lr _pr
  [[ -n "$br" && -n "$expected_tip" ]] || return 1
  [[ "$(git -C "$repo" symbolic-ref -q HEAD 2>/dev/null || true)" == "refs/heads/$br" ]] && return 1
  wf_script="${scripts:-${BASH_SOURCE[0]%/*}/..}/lib/worktree-facts.sh"
  wt_list="$(bash "$wf_script" list "$repo" 2>/dev/null)" || return 1
  while IFS=$'\t' read -r _wp _wh wb _b _wl _lk _lr _pr; do
    [[ "$_wp" == path ]] && continue
    [[ "${wb#refs/heads/}" == "$br" ]] && return 1
  done <<<"$wt_list"
  git -C "$repo" update-ref -d "refs/heads/$br" "$expected_tip" >/dev/null 2>&1 || return 1
  git -C "$repo" config --remove-section "branch.$br" >/dev/null 2>&1 || true
  return 0
}

worktree_content_fingerprint() {
  local wt="$1"
  {
    git -C "$wt" rev-parse HEAD 2>/dev/null
    git -C "$wt" status --porcelain=v1 -z -uall 2>/dev/null
    git -C "$wt" diff --binary --no-renames --ignore-submodules=all HEAD -- 2>/dev/null
    git -C "$wt" diff --cached --binary --no-renames --ignore-submodules=all HEAD -- 2>/dev/null
    worktree_last_touch_epoch "$wt" 2>/dev/null
  } | cksum
}
