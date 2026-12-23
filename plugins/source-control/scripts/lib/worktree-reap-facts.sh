#!/usr/bin/env bash
# shellcheck disable=SC2034,SC2154 # sourced by worktree-reap.sh and worktree-cleanup.sh which own FACT, DETAIL, and per-repo state

worktree_is_detached_branch() {
  [[ "$1" == "(detached)" || "$1" == "-" ]]
}

worktree_branch_name_ok() {
  [[ "$1" =~ ^[A-Za-z0-9._/-]+$ && "$1" != -* && "$1" != *..* ]]
}

worktree_skip_guard_checks() {
  local p="$1" br="${2:-}"
  worktree_is_detached_branch "$br" && return 0
  [[ "${FACT["$p|stale_aged"]:-no}" == yes ]] &&
    [[ "${FACT["$p|risk"]:-}" != landed && "${FACT["$p|risk"]:-}" != ok ||
      "${FACT["$p|inprogress"]:-none}" != none ||
      "${FACT["$p|changes"]:-0000}" != 0000 ]]
}

worktree_held_files_aged() {
  local h_rc="$1" h_newest="$2" now_ts="$3" rel_days="$4"
  [[ "$h_rc" == 1 && "$h_newest" =~ ^[0-9]+$ ]] && (((now_ts - h_newest) / 86400 >= rel_days))
}

worktree_set_repo_fact() {
  set_fact "$1" worktree-reap repo "$2"
}

worktree_set_missing_facts() {
  local p="$1" locked="${2:-}"
  set_fact "$p" worktree-reap missing yes
  [[ -n "$locked" ]] && set_fact "$p" worktree-reap locked "$locked"
}

worktree_gather_initial_facts() {
  local p="$1" target_repo="$2" br="$3"
  local iu_src="${repo_in_use[$p]:-}" last_touch="" fresh_after="" age_d=0 stale_aged=no age_ok=yes born="" ct=""
  WT_GATHER_IN_USE_SRC="$iu_src"
  WT_GATHER_AGE_DAYS=0

  if [[ -n "${held[$p]+x}" ]] || { $on_windows && holders_win_names "$win_processes" "$p"; } || [[ "$iu_src" == processes ]]; then
    set_fact "$p" worktree-reap held yes
  else
    set_fact "$p" worktree-reap held no
  fi

  if ! $in_use_batch_ok; then
    set_fact "$p" worktree-reap in_use check-failed
    DETAIL["$p"]="in-use report match failed"
    WT_GATHER_IN_USE_SRC="check-failed"
  elif [[ -n "$iu_src" && "$iu_src" != processes ]]; then
    set_fact "$p" worktree-reap in_use "$iu_src"
    DETAIL["$p"]="active $iu_src session"
  else
    set_fact "$p" worktree-reap in_use no
  fi

  if [[ -n "${open_prs[$br]+x}" ]]; then
    set_fact "$p" worktree-reap open_pr yes
  elif [[ "$open_prs_known" == no && -n "${own[$br]+x}" && -z "${gone[$br]+x}" ]]; then
    set_fact "$p" worktree-reap open_pr unknown
  else
    set_fact "$p" worktree-reap open_pr no
  fi

  # Touched within a day is already age 0, so the walk over every file could not change the verdict.
  ((stale_days >= 1)) && fresh_after=$((now - 86400))
  last_touch="$(worktree_last_touch_epoch "$p" "" "$fresh_after" 2>/dev/null)" || last_touch=""
  if [[ "$last_touch" =~ ^[0-9]+$ ]]; then
    age_d="$(worktree_age_days "$last_touch" "$now")"
    worktree_epoch_is_stale "$last_touch" "$now" "$stale_days" && stale_aged=yes
  fi
  WT_GATHER_AGE_DAYS="$age_d"
  set_fact "$p" worktree-reap stale_aged "$stale_aged"

  if worktree_is_detached_branch "$br"; then
    set_fact "$p" worktree-reap detached yes
    return 0
  fi

  set_fact "$p" worktree-reap detached no
  if [[ -n "${gone[$br]+x}" ]]; then
    set_fact "$p" worktree-reap upstream gone
  elif [[ -n "${own[$br]+x}" ]]; then
    set_fact "$p" worktree-reap upstream own-remote
  else
    set_fact "$p" worktree-reap upstream none
  fi

  if [[ "${FACT["$p|upstream"]}" == none || "${FACT["$p|upstream"]}" == own-remote ]]; then
    born="$(worktree_mtime_epoch "$p/.git")" || born=""
    if [[ ! "$born" =~ ^[0-9]+$ ]] || (((now - born) / 3600 < hours)); then
      age_ok=no
    fi
  fi
  if [[ "$age_ok" == yes ]]; then
    ct="$(git -C "$target_repo" log -1 --format=%ct "refs/heads/$br" 2>/dev/null)" || ct=""
    if [[ ! "$ct" =~ ^[0-9]+$ ]] || (((now - ct) / 3600 < hours)); then
      age_ok=no
    fi
  fi
  set_fact "$p" worktree-reap age_ok "$age_ok"
}

worktree_set_landed_work_failed() {
  set_fact "$1" landed-work landed_work failed
}

worktree_set_landed_work_missing() {
  [[ -n "${FACT["$1|landed_work"]+x}" ]] || set_fact "$1" landed-work landed_work no-row
}

worktree_apply_landed_work_row() {
  local p="$1" unp="$2" inprog="$3" stg="$4" unstg="$5" conf="$6" untr="$7" risk="$8" why="$9"
  set_fact "$p" landed-work landed_work row
  set_fact "$p" landed-work risk "$risk"
  set_fact "$p" landed-work inprogress "$inprog"
  set_fact "$p" landed-work changes "$stg$unstg$conf$untr"
  set_fact "$p" landed-work reason "$why"
  DETAIL["$p"]="risk=$risk inprogress=$inprog staged=$stg unstaged=$unstg conflicted=$conf untracked=$untr: $why"
  local u_cnt=0
  [[ "$stg" =~ ^[0-9]+$ ]] && u_cnt=$((u_cnt + stg))
  [[ "$unstg" =~ ^[0-9]+$ ]] && u_cnt=$((u_cnt + unstg))
  [[ "$conf" =~ ^[0-9]+$ ]] && u_cnt=$((u_cnt + conf))
  [[ "$untr" =~ ^[0-9]+$ ]] && u_cnt=$((u_cnt + untr))
  WT_LANDED_UNCOMMITTED="$u_cnt"
  if [[ "$unp" =~ ^[0-9]+$ ]]; then
    WT_LANDED_UNPUSHED="$unp"
  else
    WT_LANDED_UNPUSHED=0
  fi
}

worktree_apply_carried_facts() {
  local p="$1" inc_rc="$2" inc_status="${3:-}"
  set_fact "$p" worktree-include carried_rc "$inc_rc"
  if ((inc_rc == 1)) && [[ -n "$inc_status" ]]; then
    set_fact "$p" worktree-include carried_status "$inc_status"
  fi
}

worktree_apply_held_facts() {
  local p="$1" h_rc="$2" h_newest="${3:-}" h_aged="${4:-no}"
  if [[ -n "${FACT["$p|held_files_rc"]+x}" ]]; then
    FACT["$p|held_files_rc"]="$h_rc"
    FACT["$p|aged"]="$h_aged"
    set_fact "$p" worktree-held-files recheck_rc "$h_rc"
  else
    set_fact "$p" worktree-held-files held_files_rc "$h_rc"
    [[ "$h_rc" == 1 && "$h_newest" =~ ^[0-9]+$ ]] &&
      set_fact "$p" worktree-held-files held_age_days "$(((now - h_newest) / 86400))"
    set_fact "$p" worktree-held-files aged "$h_aged"
  fi
}

worktree_apply_branch_and_lock_facts() {
  local p="$1" br="$2" locked="${3:-no}"
  if worktree_is_detached_branch "$br" || worktree_branch_name_ok "$br"; then
    set_fact "$p" worktree-reap branch_ok yes
  else
    set_fact "$p" worktree-reap branch_ok no
    DETAIL["$p"]="$br"
  fi
  set_fact "$p" worktree-reap locked "$locked"
}

worktree_apply_stale_fact() {
  set_fact "$1" worktree-claim stale_rc "$2"
}

worktree_report_fetch_failure() {
  local origin_url="${1:-}" scheme=""
  case "$origin_url" in
    http://* | git://* | ext::*)
      scheme="${origin_url%%://*}://"
      [[ "$origin_url" == ext::* ]] && scheme="ext::"
      printf '  skip repo: disallowed origin remote transport (%s); only https://, ssh://, and file:// are allowed; its worktrees are left alone\n' "$scheme"
      ;;
    *)
      printf '  skip repo: origin query failed or timed out; its worktrees are left alone\n'
      ;;
  esac
}
