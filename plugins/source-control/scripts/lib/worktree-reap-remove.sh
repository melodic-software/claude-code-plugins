#!/usr/bin/env bash
# shellcheck disable=SC2034,SC2154 # outside-limit: worktree-reap.sh and worktree-cleanup.sh, which source this file, set and read shared state arrays

worktree_relock() {
  local target_repo="$1" locked="$2" reason="$3" target_path="$4"
  [[ "$locked" == yes ]] || return 0
  if [[ -n "$reason" ]]; then
    git -C "$target_repo" worktree lock --reason "$reason" "$target_path" >/dev/null 2>&1 || true
  else
    git -C "$target_repo" worktree lock "$target_path" >/dev/null 2>&1 || true
  fi
}

relock() {
  worktree_relock "$repo" "${cand_locked[$1]:-no}" "${cand_reason[$1]:-}" "${2:-$1}"
}

held_check() {
  local out rc=0 newest t0="${EPOCHREALTIME/[.,]/}"
  out="$(bash "$scripts/worktree-held-files.sh" "$1" --main-root "$repo" ${REGEN_ARGS[@]+"${REGEN_ARGS[@]}"} --newest-ctime 2>&1)" || rc=$?
  declare -F phase_add >/dev/null 2>&1 && phase_add held-files "$t0"
  newest="$(printf '%s\n' "$out" | sed -n 's/^# newest-ctime \([0-9][0-9]*\)$/\1/p')"
  out="$(printf '%s\n' "$out" | grep -v '^# newest-ctime [0-9]*$')"
  HELD_LIST["$1"]=""
  [[ "$rc" == 1 ]] && HELD_LIST["$1"]="$out"
  aged=no
  worktree_held_files_aged "$rc" "$newest" "$now" "$release_days" && aged=yes
  worktree_apply_held_facts "$1" "$rc" "$newest" "$aged"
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

_worktree_recheck_status_only() {
  local wt="$1" inc_out="" inc_rc=0 inc_st="" h_out="" h_rc=0 h_new="" h_aged=no
  inc_out="$(bash "$scripts/worktree-include.sh" diff "$wt" --main-root "$repo" --worktree-only 2>/dev/null)" || inc_rc=$?
  ((inc_rc == 1)) && inc_st="$(cut -f1 <<<"${inc_out%%$'\n'*}")"
  worktree_apply_carried_facts "$wt" "$inc_rc" "$inc_st"
  if ((inc_rc == 0 || inc_rc == 1)); then
    h_out="$(bash "$scripts/worktree-held-files.sh" "$wt" --main-root "$repo" ${REGEN_ARGS[@]+"${REGEN_ARGS[@]}"} --newest-ctime 2>&1)" || h_rc=$?
    h_new="$(printf '%s\n' "$h_out" | sed -n 's/^# newest-ctime \([0-9][0-9]*\)$/\1/p')"
    worktree_held_files_aged "$h_rc" "$h_new" "$now" "$release_days" && h_aged=yes
    worktree_apply_held_facts "$wt" "$h_rc" "$h_new" "$h_aged"
  fi
}

worktree_remove_guarded() {
  local repo="" wt="" branch="" head="" verdict="" rec_slug="" pre_fp=""
  local now="" stale_days="" release_days="${release_days:-}" idle_minutes="" scripts=""
  local locked="no" lock_reason="" caller_sid="" on_windows="false"
  local carried_mode="full-diff" windows_mode="git-move" chmod_retry="false"
  local cur_touch="" gone_path="" rm_rc=0 guard_reason=""
  local -a rm_cmd=()

  while (($# > 0)); do
    case "$1" in
      --repo) repo="$2" ;;
      --path) wt="$2" ;;
      --branch) branch="$2" ;;
      --head) head="$2" ;;
      --verdict) verdict="$2" ;;
      --rec-slug) rec_slug="$2" ;;
      --pre-fp) pre_fp="$2" ;;
      --now) now="$2" ;;
      --stale-days) stale_days="$2" ;;
      --release-days) release_days="$2" ;;
      --idle-minutes) idle_minutes="$2" ;;
      --scripts) scripts="$2" ;;
      --locked) locked="$2" ;;
      --lock-reason) lock_reason="$2" ;;
      --caller-session-id) caller_sid="$2" ;;
      --on-windows) on_windows="$2" ;;
      --carried-mode) carried_mode="$2" ;;
      --windows-mode) windows_mode="$2" ;;
      --chmod-retry) chmod_retry="$2" ;;
      *)
        printf 'worktree_remove_guarded: unknown option: %s\n' "$1" >&2
        return 2
        ;;
    esac
    shift 2
  done

  [[ -n "$release_days" ]] || release_days="$stale_days"
  case "$carried_mode" in
    full-diff | status-only) ;;
    *)
      printf 'worktree_remove_guarded: invalid --carried-mode: %s\n' "$carried_mode" >&2
      return 2
      ;;
  esac
  case "$windows_mode" in
    git-move | trash-mv) ;;
    *)
      printf 'worktree_remove_guarded: invalid --windows-mode: %s\n' "$windows_mode" >&2
      return 2
      ;;
  esac
  case "$on_windows:$chmod_retry" in
    true:true | true:false | false:true | false:false) ;;
    *)
      printf 'worktree_remove_guarded: --on-windows and --chmod-retry must be true or false\n' >&2
      return 2
      ;;
  esac

  REMOVE_VERDICT=""
  REMOVE_REASON=""
  REMOVE_OUTCOME=""
  REMOVE_GONE_PATH="$wt"
  REMOVE_DETAIL=""
  REMOVE_DECISION_CHANGED="no"

  if ! worktree_claim_guard "$repo"; then
    REMOVE_VERDICT=keep
    REMOVE_REASON=claim-busy
    REMOVE_OUTCOME=kept
    return 1
  fi

  if ! worktree_skip_guard_checks "$wt" "$branch"; then
    if [[ "$carried_mode" == full-diff ]]; then
      held_check "$wt"
      carried_recheck "$wt"
    else
      _worktree_recheck_status_only "$wt"
    fi
  fi
  decide "$wt" 1
  if [[ "$DECISION" != "$verdict" ]]; then
    REMOVE_VERDICT="${DECISION%% *}"
    REMOVE_REASON="${DECISION#* }"
    REMOVE_OUTCOME=kept
    REMOVE_DECISION_CHANGED=yes
    return 1
  fi

  if [[ "$locked" == yes ]] &&
    ! bash "$scripts/worktree-claim.sh" stale "$wt" --repo-dir "$repo" --idle-minutes "$idle_minutes" ${caller_sid:+--caller-session-id "$caller_sid"} >/dev/null 2>&1; then
    REMOVE_VERDICT=keep
    REMOVE_REASON=lock-went-live
    REMOVE_OUTCOME=kept
    REMOVE_DETAIL='lock went live before removal'
    return 1
  fi

  if ! worktree_removal_guard "$wt" "$branch" "$head"; then
    REMOVE_VERDICT=keep
    REMOVE_REASON="${guard_reason:-process-scan}"
    REMOVE_OUTCOME=kept
    return 1
  fi

  if ! recovery_valid "$repo" "$rec_slug" "$head" "$now"; then
    REMOVE_VERDICT=keep
    REMOVE_REASON=recovery-changed
    REMOVE_OUTCOME=kept
    return 1
  fi

  if [[ "${FACT["$wt|stale_aged"]:-no}" == yes ]]; then
    cur_touch="$(worktree_last_touch_epoch "$wt" 2>/dev/null || true)"
    if ! worktree_epoch_is_stale "$cur_touch" "$now" "$stale_days"; then
      REMOVE_VERDICT=keep
      REMOVE_REASON=tree-touched-after-scan
      REMOVE_OUTCOME=kept
      return 1
    fi
  fi

  if [[ -n "$pre_fp" && "$(worktree_content_fingerprint "$wt")" != "$pre_fp" ]]; then
    REMOVE_VERDICT=keep
    REMOVE_REASON=tree-changed-after-archive
    REMOVE_OUTCOME=kept
    return 1
  fi

  if [[ "$locked" == yes ]]; then
    if ! git -C "$repo" worktree unlock "$wt" >/dev/null 2>&1; then
      REMOVE_VERDICT=remove
      REMOVE_REASON=unlock-failed
      REMOVE_OUTCOME=kept
      return 1
    fi
  fi

  gone_path="$wt"
  if [[ "$on_windows" == true ]]; then
    if [[ "$windows_mode" == trash-mv ]]; then
      if [[ "$verdict" != "remove aged-force" && -n "$(git -C "$wt" status --porcelain 2>/dev/null)" ]]; then
        worktree_relock "$repo" "$locked" "$lock_reason" "$wt"
        REMOVE_VERDICT=keep
        REMOVE_REASON=dirty-before-remove
        REMOVE_OUTCOME=kept
        return 1
      fi
      gone_path="$wt.cleanup-trash-$$"
      if ! mv -- "$wt" "$gone_path" 2>/dev/null; then
        worktree_relock "$repo" "$locked" "$lock_reason" "$wt"
        REMOVE_VERDICT=remove
        REMOVE_REASON=rename-refused
        REMOVE_OUTCOME=kept
        return 1
      fi
      REMOVE_VERDICT=remove
      REMOVE_REASON="${verdict#* }"
      REMOVE_OUTCOME=removed
      REMOVE_GONE_PATH="$gone_path"
      return 0
    fi

    gone_path="$wt.reap-$$"
    if ! git -C "$repo" worktree move "$wt" "$gone_path" >/dev/null 2>&1; then
      worktree_relock "$repo" "$locked" "$lock_reason" "$wt"
      REMOVE_VERDICT=remove
      REMOVE_REASON=rename-refused
      REMOVE_OUTCOME=kept
      REMOVE_DETAIL='a process holds a path in it (the rename was refused)'
      return 1
    fi
  fi

  rm_cmd=(git -C "$repo" worktree remove)
  [[ "$verdict" == "remove aged-force" ]] && rm_cmd+=(--force)
  "${rm_cmd[@]}" "$gone_path" >/dev/null 2>&1 || rm_rc=$?
  if ((rm_rc != 0)) && [[ "$chmod_retry" == true ]]; then
    chmod -R u+w -- "$gone_path" 2>/dev/null || true
    rm_rc=0
    "${rm_cmd[@]}" "$gone_path" >/dev/null 2>&1 || rm_rc=$?
  fi
  if ((rm_rc != 0)); then
    [[ "$gone_path" != "$wt" ]] && git -C "$repo" worktree move "$gone_path" "$wt" >/dev/null 2>&1 && gone_path="$wt"
    worktree_relock "$repo" "$locked" "$lock_reason" "$gone_path"
    REMOVE_VERDICT=remove
    REMOVE_REASON="${verdict#* }"
    REMOVE_OUTCOME=remove-failed
    REMOVE_GONE_PATH="$gone_path"
    return 1
  fi

  REMOVE_VERDICT=remove
  REMOVE_REASON="${verdict#* }"
  REMOVE_GONE_PATH="$gone_path"
  if [[ -e "$gone_path" ]]; then
    REMOVE_OUTCOME=husk
  else
    REMOVE_OUTCOME=removed
  fi
  return 0
} 8>&-

remove_if_unchanged() {
  local head="$1" rec_slug="$2" pre_fp="${3:-}"
  if ! worktree_remove_guarded \
    --repo "$repo" \
    --path "$path" \
    --branch "$branch" \
    --head "$head" \
    --verdict "$verdict" \
    --rec-slug "$rec_slug" \
    --pre-fp "$pre_fp" \
    --now "$now" \
    --stale-days "$stale_days" \
    --release-days "$release_days" \
    --idle-minutes "$idle_minutes" \
    --scripts "$scripts" \
    --locked "${cand_locked[$path]:-no}" \
    --lock-reason "${cand_reason[$path]:-}" \
    --on-windows "$on_windows" \
    --carried-mode full-diff \
    --windows-mode git-move \
    --chmod-retry false; then
    [[ -n "$REMOVE_DETAIL" ]] && DETAIL["$path"]="$REMOVE_DETAIL"
    gone_path="$REMOVE_GONE_PATH"
    if [[ "$REMOVE_OUTCOME" == remove-failed ]]; then
      printf '  FAILED to remove %s; left at %s\n' "$path" "$gone_path"
      failed=$((failed + 1))
      emit_record "$path" "$repo" "$branch" "$head" "$REMOVE_VERDICT" "$REMOVE_REASON" "$REMOVE_OUTCOME"
    elif [[ "$REMOVE_DECISION_CHANGED" == yes ]]; then
      emit_kept "$path" "$repo" "$branch" "$head"
    else
      emit_record "$path" "$repo" "$branch" "$head" "$REMOVE_VERDICT" "$REMOVE_REASON" "$REMOVE_OUTCOME"
    fi
    return 1
  fi

  gone_path="$REMOVE_GONE_PATH"
  outcome="$REMOVE_OUTCOME"
  if [[ "$outcome" == husk ]]; then
    printf '  HUSK REMAINS %s (unregistered; a process may hold it)\n' "$gone_path"
    failed=$((failed + 1))
  fi
  if worktree_is_detached_branch "$branch"; then
    printf '  detached HEAD %s removed (recovery ref refs/reaped/%s/%s)\n' "$head" "$(recovery_stamp "$now")" "$rec_slug"
  elif [[ "$(git -C "$repo" rev-parse -q --verify "refs/heads/$branch")" != "$head" ]]; then
    printf '  kept branch %s: it moved off the analyzed %s\n' "$branch" "$head"
  elif [[ "$verdict" == "remove aged" || "$verdict" == "remove aged-force" ]]; then
    printf '  deleting aged branch %s at commit %s\n' "$branch" "$head"
    worktree_delete_branch_at_tip "$repo" "$branch" "$head" ||
      printf '  kept branch %s: git refused to delete it\n' "$branch"
  elif [[ "${FACT["$path|risk"]:-}" == landed ]] && recovery_valid "$repo" "$rec_slug" "$head" "$now"; then
    if ! git -C "$repo" branch -d --end-of-options "$branch" 2>/dev/null; then
      if worktree_delete_branch_at_tip "$repo" "$branch" "$head"; then
        printf '  deleted landed branch %s at commit %s\n' "$branch" "$head"
      else
        printf '  kept branch %s: git refused to delete it\n' "$branch"
      fi
    fi
  else
    git -C "$repo" branch -d --end-of-options "$branch" ||
      printf '  kept branch %s: git refused to delete it\n' "$branch"
  fi
  return 0
}
