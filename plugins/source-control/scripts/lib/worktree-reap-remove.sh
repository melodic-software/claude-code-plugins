#!/usr/bin/env bash
# shellcheck disable=SC2034,SC2154 # sourced by worktree-reap.sh which owns shared reap state and arrays

relock() {
  [[ "${cand_locked[$1]:-no}" == yes ]] || return 0
  if [[ -n "${cand_reason[$1]}" ]]; then
    git -C "$repo" worktree lock --reason "${cand_reason[$1]}" "${2:-$1}" || true
  else
    git -C "$repo" worktree lock "${2:-$1}" || true
  fi
}

held_check() {
  local out rc=0 newest t0="${EPOCHREALTIME/[.,]/}"
  out="$(bash "$scripts/worktree-held-files.sh" "$1" --main-root "$repo" ${REGEN_ARGS[@]+"${REGEN_ARGS[@]}"} --newest-ctime 2>&1)" || rc=$?
  phase_add held-files "$t0"
  newest="$(printf '%s\n' "$out" | sed -n 's/^# newest-ctime \([0-9][0-9]*\)$/\1/p')"
  out="$(printf '%s\n' "$out" | grep -v '^# newest-ctime [0-9]*$')"
  HELD_LIST["$1"]=""
  [[ "$rc" == 1 ]] && HELD_LIST["$1"]="$out"
  aged=no
  [[ "$rc" == 1 && -n "$newest" ]] && (((now - newest) / 86400 >= release_days)) && aged=yes
  if [[ -n "${FACT["$1|held_files_rc"]+x}" ]]; then
    FACT["$1|held_files_rc"]="$rc"
    FACT["$1|aged"]="$aged"
    set_fact "$1" worktree-held-files recheck_rc "$rc"
  else
    set_fact "$1" worktree-held-files held_files_rc "$rc"
    [[ "$rc" == 1 && -n "$newest" ]] && set_fact "$1" worktree-held-files held_age_days "$(((now - newest) / 86400))"
    set_fact "$1" worktree-held-files aged "$aged"
  fi
  case "$rc" in
    0) ;;
    1) DETAIL["$1"]="$(printf '%s\n' "$out" | grep -c .) held file(s), first ${out%%$'\n'*}" ;;
    *) DETAIL["$1"]="held-file check unreadable (exit $rc): $(printf '%s\n' "$out" | tail -n 1)" ;;
  esac
}

lane_release() {
  local rel=stale
  if ! lane_verdict_get "$(lane_verdict_file "$state_dir" "$1")" "$now" 1 || [[ "$LANE_V_VERDICT" != release ]]; then
    [[ -n "${2:-}" && -n "${FACT["$1|release"]+x}" ]] || return 1
    FACT["$1|release"]=stale
    DETAIL["$1"]="its lane release verdict is gone or no longer a release"
    return 1
  fi
  [[ -n "${2:-}" ]] || return 0
  REL_FOR["$1"]="$2"
  lane_verdict_key "$1" "$2" "${HELD_LIST[$1]:-}" "${INC_OUT[$1]:-}" && [[ "$LANE_KEY" == "$LANE_V_HASH" ]] && rel=yes
  if [[ -n "${FACT["$1|release"]+x}" ]]; then FACT["$1|release"]="$rel"; else set_fact "$1" worktree-reap release "$rel"; fi
  [[ "$rel" == yes ]] || DETAIL["$1"]="its lane release verdict no longer matches the worktree"
}

carried_recheck() {
  local wt="$1" out rc=0
  out="$(bash "$scripts/worktree-include.sh" diff "$wt" --main-root "$repo" --worktree-only 2>/dev/null)" || rc=$?
  if [[ -n "${REL_FOR[$wt]+x}" ]]; then
    INC_OUT["$wt"]="$out"
    lane_release "$wt" "${REL_FOR[$wt]}"
    ((rc < 2)) || FACT["$wt|release"]=stale
  elif [[ "$rc" != "${FACT["$wt|carried_rc"]}" || "$out" != "${INC_OUT[$wt]}" ]] || ((rc > 1)); then
    FACT["$wt|carried_rc"]=changed
    DETAIL["$wt"]="carried files changed or became unreadable during the run"
  fi
}

removal_guard() {
  worktree_removal_guard "$@"
}

remove_if_unchanged() {
  local head="$1" rec_slug="$2" pre_fp="${3:-}" force_flag=no cur_touch=""
  [[ "$verdict" == "remove aged-force" ]] && force_flag=yes
  if ! worktree_claim_guard "$repo"; then
    emit_record "$path" "$repo" "$branch" "$head" keep claim-busy kept
    return 1
  fi
  if [[ "$branch" != "(detached)" && "$branch" != "-" ]] &&
    [[ "${FACT["$path|stale_aged"]:-no}" != yes ||
      (("${FACT["$path|risk"]:-}" == landed || "${FACT["$path|risk"]:-}" == ok) &&
      "${FACT["$path|inprogress"]:-none}" == none && "${FACT["$path|changes"]:-0000}" == 0000) ]]; then
    held_check "$path"
    carried_recheck "$path"
  fi
  decide "$path" 1
  if [[ "$DECISION" != "$verdict" ]]; then
    emit_record "$path" "$repo" "$branch" "$head" "${DECISION%% *}" "${DECISION#* }" kept
    return 1
  fi
  if [[ "${cand_locked[$path]:-no}" == yes ]] &&
    ! bash "$scripts/worktree-claim.sh" stale "$path" --repo-dir "$repo" --idle-minutes "$idle_minutes" >/dev/null 2>&1; then
    DETAIL["$path"]='lock went live before removal'
    emit_record "$path" "$repo" "$branch" "$head" keep lock-went-live kept
    return 1
  fi
  if ! removal_guard "$path" "$branch" "$head" "$force_flag"; then
    emit_record "$path" "$repo" "$branch" "$head" keep "$guard_reason" kept
    return 1
  fi
  if ! recovery_valid "$repo" "$rec_slug" "$head" "$now"; then
    emit_record "$path" "$repo" "$branch" "$head" keep recovery-changed kept
    return 1
  fi
  if [[ "${FACT["$path|stale_aged"]:-no}" == yes ]]; then
    cur_touch="$(worktree_last_touch_epoch "$path" 2>/dev/null || true)"
    if [[ ! "$cur_touch" =~ ^[0-9]+$ ]] || ((now < cur_touch || (now - cur_touch) / 86400 < stale_days)); then
      emit_record "$path" "$repo" "$branch" "$head" keep tree-touched-after-scan kept
      return 1
    fi
  fi
  if [[ -n "$pre_fp" && "$(worktree_content_fingerprint "$path")" != "$pre_fp" ]]; then
    emit_record "$path" "$repo" "$branch" "$head" keep tree-changed-after-archive kept
    return 1
  fi
  if [[ "${cand_locked[$path]:-no}" == "yes" ]]; then
    if ! git -C "$repo" worktree unlock "$path"; then
      emit_record "$path" "$repo" "$branch" "$head" remove unlock-failed kept
      return 1
    fi
  fi

  gone_path="$path"
  if $on_windows; then
    gone_path="$path.reap-$$"
    if ! git -C "$repo" worktree move "$path" "$gone_path" 2>/dev/null; then
      relock "$path"
      DETAIL["$path"]='a process holds a path in it (the rename was refused)'
      emit_record "$path" "$repo" "$branch" "$head" remove rename-refused kept
      return 1
    fi
  fi

  local rm_rc=0
  if [[ "$force_flag" == yes ]]; then
    git -C "$repo" worktree remove --force "$gone_path" || rm_rc=$?
  else
    git -C "$repo" worktree remove "$gone_path" || rm_rc=$?
  fi
  if ((rm_rc != 0)); then
    [[ "$gone_path" != "$path" ]] && git -C "$repo" worktree move "$gone_path" "$path" && gone_path="$path"
    relock "$path" "$gone_path"
    printf '  FAILED to remove %s; left at %s\n' "$path" "$gone_path"
    failed=$((failed + 1))
    emit_record "$path" "$repo" "$branch" "$head" remove "${verdict#* }" remove-failed
    return 1
  fi

  outcome=removed
  if [[ -e "$gone_path" ]]; then
    printf '  HUSK REMAINS %s (unregistered; a process may hold it)\n' "$gone_path"
    failed=$((failed + 1))
    outcome=husk
  fi
  if [[ "$branch" == "(detached)" || "$branch" == "-" ]]; then
    printf '  detached HEAD %s removed (recovery ref refs/reaped/%s/%s)\n' "$head" "$(recovery_stamp "$now")" "$rec_slug"
  elif [[ "$(git -C "$repo" rev-parse -q --verify "refs/heads/$branch")" != "$head" ]]; then
    printf '  kept branch %s: it moved off the analyzed %s\n' "$branch" "$head"
  elif [[ "$verdict" == "remove aged" || "$verdict" == "remove aged-force" ]]; then
    printf '  deleting aged branch %s at commit %s\n' "$branch" "$head"
    worktree_delete_branch_at_tip "$repo" "$branch" "$head" ||
      printf '  kept branch %s: git refused to delete it\n' "$branch"
  else
    git -C "$repo" branch -d --end-of-options "$branch" ||
      printf '  kept branch %s: git refused to delete it\n' "$branch"
  fi
  return 0
} 8>&-
