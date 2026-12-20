#!/usr/bin/env bash
# shellcheck disable=SC2034,SC2154 # sourced by worktree-cleanup.sh which owns shared cleanup state and arrays

run_bounded_pool() {
  local max_jobs="$1" active=0
  shift
  local fn="$1"
  shift
  if ((max_jobs <= 1 || $# <= 1)); then
    local item
    for item in "$@"; do
      "$fn" "$item"
    done
    return 0
  fi
  local item
  for item in "$@"; do
    { "$fn" "$item" || true; } &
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

manifest_emit() {
  local p="$1" repo="$2" branch="$3" head="$4" uncomm="$5" unpushed="$6" age="$7" verdict="$8" reason="$9" src="${10:-}"
  local jp jrepo jbr jhd jv jr jsrc
  json_str "$p"
  jp="$REPLY"
  json_str "$repo"
  jrepo="$REPLY"
  json_str "$branch"
  jbr="$REPLY"
  json_str "$head"
  jhd="$REPLY"
  json_str "$verdict"
  jv="$REPLY"
  json_str "$reason"
  jr="$REPLY"
  json_str "$src"
  jsrc="$REPLY"
  printf '{"type":"manifest","path":%s,"repo":%s,"branch":%s,"head":%s,"uncommitted":%s,"unpushed":%s,"age_days":%s,"verdict":%s,"reason":%s,"in_use_source":%s}\n' \
    "$jp" "$jrepo" "$jbr" "$jhd" "${uncomm:-0}" "${unpushed:-0}" "${age:-0}" "$jv" "$jr" "$jsrc" >>"$manifest_file"
}

outcome_emit() {
  local p="$1" repo="$2" branch="$3" head="$4" verdict="$5" reason="$6" outcome="$7"
  local jp jrepo jbr jhd jv jr jo
  json_str "$p"
  jp="$REPLY"
  json_str "$repo"
  jrepo="$REPLY"
  json_str "$branch"
  jbr="$REPLY"
  json_str "$head"
  jhd="$REPLY"
  json_str "$verdict"
  jv="$REPLY"
  json_str "$reason"
  jr="$REPLY"
  json_str "$outcome"
  jo="$REPLY"
  printf '{"type":"worktree","path":%s,"repo":%s,"branch":%s,"head":%s,"verdict":%s,"reason":%s,"outcome":%s}\n' \
    "$jp" "$jrepo" "$jbr" "$jhd" "$jv" "$jr" "$jo" >>"$run_file"
}

scan_gitfiles_under() {
  local dir="$1" gitfile gitdir common common_parent repo_dir wt_dir wt_canon back_wf back_wt_canon reg_wt _rest reg_canon repo_canon
  [[ -d "$dir" ]] || return 0
  while IFS= read -r -d '' gitfile; do
    [[ -f "$gitfile" && ! -L "$gitfile" ]] || continue
    wt_dir="${gitfile%/.git}"
    gitdir="$(sed -n 's/^gitdir: //p' "$gitfile")"
    gitdir="${gitdir%$'\r'}"
    [[ "$gitdir" == /* || "$gitdir" =~ ^[A-Za-z]:[/\\] ]] || gitdir="$wt_dir/$gitdir"
    [[ "$gitdir" == */worktrees/* && -d "$gitdir" && ! -L "$gitdir" && -f "$gitdir/gitdir" && ! -L "$gitdir/gitdir" ]] || continue
    common="${gitdir%/worktrees/*}"
    [[ -d "$common" && ! -L "$common" && -f "$common/HEAD" && -d "$common/objects" && -d "$common/refs" ]] || continue
    if [[ "$common" != */.git ]]; then
      common_parent="${common%/*}"
      if [[ -n "$common_parent" && "$common_parent" != "$common" ]] &&
        [[ "$(git -C "$common_parent" rev-parse --is-inside-work-tree 2>/dev/null)" == "true" ]]; then
        continue
      fi
    fi
    back_wf="$(<"$gitdir/gitdir")"
    back_wf="${back_wf%$'\r'}"
    [[ -n "$back_wf" ]] || continue
    [[ "$back_wf" == /* || "$back_wf" =~ ^[A-Za-z]:[/\\] ]] || back_wf="$gitdir/$back_wf"
    [[ "${back_wf##*/}" == ".git" ]] || continue
    wt_canon="$(canon_dir "$wt_dir")" || continue
    back_wt_canon="$(canon_dir "${back_wf%/.git}")" || continue
    [[ "$back_wt_canon" == "$wt_canon" ]] || continue
    repo_dir="$common"
    [[ "$common" == */.git ]] && repo_dir="${common%/.git}"
    repo_canon="$(canon_dir "$repo_dir")" || repo_canon="$repo_dir"
    if [[ -z "${_scan_repo_listed[$repo_canon]+x}" ]]; then
      _scan_repo_listed["$repo_canon"]=1
      while IFS=$'\t' read -r reg_wt _rest; do
        [[ -n "$reg_wt" ]] || continue
        reg_canon="$(canon_dir "$reg_wt")" || reg_canon="$reg_wt"
        _scan_repo_wts["$repo_canon|$reg_canon"]=1
      done < <(bash "$scripts/lib/worktree-facts.sh" list "$repo_canon" 2>/dev/null)
    fi
    [[ -n "${_scan_repo_wts["$repo_canon|$wt_canon"]+x}" ]] && add_repo_path "$repo_canon"
  done < <(find -P "$dir" -maxdepth 4 \( -name node_modules -o -name .venv \) -prune -o -name .git -type f -print0 2>/dev/null)
}

discover_registrations_under() {
  local scan_dir="$1"
  [[ -d "$scan_dir" ]] || return 0
  if [[ "${WORKTREE_CLEANUP_SIMULATE_CONTROL_MISS:-0}" == "1" ]]; then
    return 0
  fi
  local gd wt_dir common repo_dir wt_gitfile wt_dir_canon back_gd back_canon common_parent
  while IFS= read -r -d '' gd; do
    [[ -f "$gd" && ! -L "$gd" ]] || continue
    wt_dir="${gd%/gitdir}"
    common="${wt_dir%/worktrees/*}"
    [[ -d "$common" && ! -L "$common" && -f "$common/HEAD" && -d "$common/objects" && -d "$common/refs" ]] || continue
    if [[ "$common" != */.git ]]; then
      common_parent="${common%/*}"
      if [[ -n "$common_parent" && "$common_parent" != "$common" ]] &&
        [[ "$(git -C "$common_parent" rev-parse --is-inside-work-tree 2>/dev/null)" == "true" ]]; then
        continue
      fi
    fi
    wt_gitfile="$(<"$gd")"
    wt_gitfile="${wt_gitfile%$'\r'}"
    [[ -n "$wt_gitfile" ]] || continue
    [[ "$wt_gitfile" == /* || "$wt_gitfile" =~ ^[A-Za-z]:[/\\] ]] || wt_gitfile="$wt_dir/$wt_gitfile"
    [[ -f "$wt_gitfile" && ! -L "$wt_gitfile" && "${wt_gitfile##*/}" == ".git" ]] || continue
    back_gd="$(sed -n 's/^gitdir: //p' "$wt_gitfile")"
    back_gd="${back_gd%$'\r'}"
    [[ -n "$back_gd" ]] || continue
    [[ "$back_gd" == /* || "$back_gd" =~ ^[A-Za-z]:[/\\] ]] || back_gd="${wt_gitfile%/.git}/$back_gd"
    wt_dir_canon="$(canon_dir "$wt_dir")" || continue
    back_canon="$(canon_dir "$back_gd")" || continue
    [[ "$back_canon" == "$wt_dir_canon" ]] || continue
    repo_dir="$common"
    [[ "$common" == */.git ]] && repo_dir="${common%/.git}"
    printf '%s\t%s\n' "$repo_dir" "$gd"
  done < <(find -P "$scan_dir" -maxdepth 6 \( -name node_modules -o -name .venv \) -prune -o -path '*/worktrees/*/gitdir' -type f -print0 2>/dev/null)
}

verify_discovery_control() {
  local ctrl="$TMP_WORK/discovery-control"
  mkdir -p "$ctrl/repo" "$ctrl/wts"
  git -C "$ctrl/repo" init -q -b main >/dev/null 2>&1 || return 1
  git -C "$ctrl/repo" config user.email t@t.t
  git -C "$ctrl/repo" config user.name t
  git -C "$ctrl/repo" config commit.gpgsign false
  printf 'probe\n' >"$ctrl/repo/f"
  git -C "$ctrl/repo" add f
  git -C "$ctrl/repo" commit -qm probe >/dev/null 2>&1 || return 1
  git -C "$ctrl/repo" worktree add -q --detach "$ctrl/wts/planted" HEAD >/dev/null 2>&1 || return 1
  local found
  found="$(discover_registrations_under "$ctrl")"
  rm -rf -- "$ctrl"
  [[ "$found" == *"/worktrees/planted/gitdir"* ]]
}

cleanup_removal_guard() {
  worktree_removal_guard "$@"
}

cleanup_recheck_before_remove() {
  local p="$1" br="$2" expected_v="$3" inc_out="" inc_rc=0 inc_st="" h_out="" h_rc=0 h_new="" h_aged=no
  if ! worktree_skip_guard_checks "$p" "$br"; then
    inc_out="$(bash "$scripts/worktree-include.sh" diff "$p" --main-root "$repo" --worktree-only 2>/dev/null)" || inc_rc=$?
    ((inc_rc == 1)) && inc_st="$(cut -f1 <<<"${inc_out%%$'\n'*}")"
    worktree_apply_carried_facts "$p" "$inc_rc" "$inc_st"
    if ((inc_rc == 0 || inc_rc == 1)); then
      h_out="$(bash "$scripts/worktree-held-files.sh" "$p" --main-root "$repo" ${REGEN_ARGS[@]+"${REGEN_ARGS[@]}"} --newest-ctime 2>&1)" || h_rc=$?
      h_new="$(printf '%s\n' "$h_out" | sed -n 's/^# newest-ctime \([0-9][0-9]*\)$/\1/p')"
      worktree_held_files_aged "$h_rc" "$h_new" "$now" "$release_days" && h_aged=yes
      worktree_apply_held_facts "$p" "$h_rc" "$h_new" "$h_aged"
    fi
  fi
  decide "$p" 1
  if [[ "$DECISION" != "$expected_v" ]]; then
    guard_reason="${DECISION#* }"
    return 1
  fi
  return 0
}

cleanup_orphaned_branches() {
  local repo="$1" br tip ct def_br="" def_ref="" base_ref="" _wp _wh wb _b _wl _lk _lr _pr
  local is_merged rec_slug rec_ref common_dir=""
  local -A active_branches=()
  common_dir="$(git -C "$repo" rev-parse --git-common-dir 2>/dev/null || true)"
  [[ -n "$common_dir" && "$common_dir" != /* && ! "$common_dir" =~ ^[A-Za-z]:[/\\] ]] && common_dir="$repo/$common_dir"
  while IFS=$'\t' read -r _wp _wh wb _b _wl _lk _lr _pr; do
    [[ "$_wp" == path ]] && continue
    wb="${wb#refs/heads/}"
    [[ -n "$wb" && "$wb" != "(detached)" && "$wb" != "-" ]] && active_branches["$wb"]=1
  done < <(bash "$scripts/lib/worktree-facts.sh" list "$repo")
  if def_ref="$(git -C "$repo" symbolic-ref -q refs/remotes/origin/HEAD 2>/dev/null)"; then
    def_br="${def_ref#refs/remotes/origin/}"
    base_ref="$def_ref"
  elif git -C "$repo" show-ref --verify --quiet refs/heads/main; then
    base_ref="refs/heads/main"
  elif git -C "$repo" show-ref --verify --quiet refs/heads/master; then
    base_ref="refs/heads/master"
  fi
  while IFS=$'\t' read -r br tip ct; do
    [[ -n "$br" ]] || continue
    [[ "$br" == main || "$br" == master || "$br" == "$def_br" ]] && continue
    [[ -n "${active_branches[$br]+x}" ]] && continue
    [[ -n "${open_prs[$br]+x}" ]] && continue
    worktree_branch_name_ok "$br" || continue
    [[ "$ct" =~ ^[0-9]+$ ]] || continue
    local br_age_ts="$ct" reflog_file="" reflog_line="" reflog_head="" reflog_ts=""
    if [[ -n "$common_dir" ]]; then
      reflog_file="$common_dir/logs/refs/heads/$br"
      if [[ -f "$reflog_file" && -r "$reflog_file" && -s "$reflog_file" ]]; then
        reflog_line="$(awk 'NF { last = $0 } END { print last }' "$reflog_file" 2>/dev/null || true)"
        reflog_head="${reflog_line%%$'\t'*}"
        if [[ "$reflog_head" =~ ([0-9]{9,})[[:space:]]+[+-][0-9]{4}$ ]]; then
          reflog_ts="${BASH_REMATCH[1]}"
        fi
      fi
    fi
    if [[ "$reflog_ts" =~ ^[0-9]+$ ]] && ((reflog_ts > br_age_ts)); then
      br_age_ts="$reflog_ts"
    fi
    if ((now >= br_age_ts && (now - br_age_ts) / 86400 >= stale_days)); then
      is_merged=false
      if [[ -n "$base_ref" ]] && git -C "$repo" merge-base --is-ancestor "$tip" "$base_ref" 2>/dev/null; then
        is_merged=true
      fi
      if ! $is_merged && [[ "${open_prs_known:-yes}" == no && -n "${own[$br]+x}" && -z "${gone[$br]+x}" ]]; then
        printf '  kept aged branch %s (%s) in %s: open-PR status unknown\n' "$br" "$tip" "$repo"
        continue
      fi
      if $dry_run; then
        printf '%s\t%s\t%s\n' "$repo" "$br" "$tip" >>"$deleted_branches_log"
        printf '  would delete aged branch %s (%s) in %s\n' "$br" "$tip" "$repo"
      else
        if ! $is_merged; then
          rec_slug="$(recovery_branch_slug "$br" "$tip")"
          rec_ref="refs/reaped/$(recovery_stamp "$now")/$rec_slug"
          if ! git -C "$repo" update-ref --no-deref "$rec_ref" "$tip" "" 2>/dev/null &&
            ! recovery_direct_ref "$repo" "$rec_ref" "$tip"; then
            printf '  kept aged branch %s (%s) in %s: failed to write recovery ref %s\n' "$br" "$tip" "$repo" "$rec_ref"
            failed=$((failed + 1))
            continue
          fi
        fi
        if worktree_delete_branch_at_tip "$repo" "$br" "$tip"; then
          printf '%s\t%s\t%s\n' "$repo" "$br" "$tip" >>"$deleted_branches_log"
          printf '  deleted aged branch %s (%s) in %s\n' "$br" "$tip" "$repo"
        elif [[ "$(git -C "$repo" rev-parse -q --verify "refs/heads/$br" 2>/dev/null || true)" != "$tip" ]]; then
          printf '  kept aged branch %s (%s) in %s: tip moved during run\n' "$br" "$tip" "$repo"
        else
          printf '  kept aged branch %s (%s) in %s: branch delete refused\n' "$br" "$tip" "$repo"
          failed=$((failed + 1))
        fi
      fi
    fi
  done < <(git -C "$repo" for-each-ref --format='%(refname:lstrip=2)%09%(objectname)%09%(committerdate:unix)' refs/heads)
}

_gitfile_is_verified_husk() {
  local gf="$1" dir="${1%/.git}" line="" target="" common=""
  [[ -f "$gf" && ! -L "$gf" ]] || return 1
  IFS= read -r line <"$gf" || return 1
  [[ "$line" == "gitdir: "* ]] || return 1
  target="${line#gitdir: }"
  target="${target%$'\r'}"
  [[ "$target" == /* || "$target" =~ ^[A-Za-z]:[/\\] ]] || target="$dir/$target"
  common="${target%/worktrees/*}"
  [[ ! -e "$target" && "$target" == */worktrees/* && -f "$common/HEAD" && -d "$common/objects" ]]
}

_dir_is_bare_repo() {
  local d="$1"
  [[ -f "$d/HEAD" && -d "$d/objects" && -d "$d/refs" ]] &&
    [[ "$(git -C "$d" rev-parse --is-bare-repository 2>/dev/null)" == true ]]
}

_entry_holds_live_git() {
  local entry="$1" marker parent
  [[ -d "$entry/.git" ]] && return 0
  _dir_is_bare_repo "$entry" && return 0
  if [[ -f "$entry/.git" && ! -L "$entry/.git" ]]; then
    _gitfile_is_verified_husk "$entry/.git" || return 0
  fi
  while IFS= read -r -d '' marker; do
    if [[ "${marker##*/}" == ".git" ]]; then
      [[ -d "$marker" ]] && return 0
      _gitfile_is_verified_husk "$marker" || return 0
    elif [[ "${marker##*/}" == "HEAD" ]]; then
      parent="${marker%/HEAD}"
      _dir_is_bare_repo "$parent" && return 0
    fi
  done < <(find -P "$entry" -mindepth 1 \( -name node_modules -o -name .venv \) -prune -o \( -name .git -o \( -name HEAD -type f \) \) -print0 2>/dev/null)
  return 1
}

_unregistered_entry_live_guard() {
  local entry="$1" canon_e="$2" listing="" rc=0 m_rc=0 check_report="$in_use_report"
  if $on_windows; then
    listing="$(holders_win_listing with_timeout 120)" && [[ -n "$listing" ]] || return 1
    holders_win_names "$listing" "$entry" && return 1
    if [[ "$canon_e" != "$entry" ]] && holders_win_names "$listing" "$canon_e"; then
      return 1
    fi
  fi
  holders_proc_hold "$entry" "$proc_root" "$find_printf" || rc=$?
  ((rc == 1)) || return 1
  if [[ "$canon_e" != "$entry" ]]; then
    rc=0
    holders_proc_hold "$canon_e" "$proc_root" "$find_printf" || rc=$?
    ((rc == 1)) || return 1
  fi
  if [[ -z "${WORKTREE_IN_USE_REPORT:-}" ]]; then
    check_report="$TMP_WORK/in-use-unreg.json"
    in_use_collect_report "$check_report" "$idle_minutes" "$caller_sid" "$proc_root" "$now" >/dev/null 2>&1 || return 1
  fi
  in_use_verify_report "$check_report" >/dev/null 2>&1 || return 1
  in_use_match_source "$check_report" "$entry" >/dev/null 2>&1 || m_rc=$?
  ((m_rc == 1)) || return 1
  if [[ "$canon_e" != "$entry" ]]; then
    m_rc=0
    in_use_match_source "$check_report" "$canon_e" >/dev/null 2>&1 || m_rc=$?
    ((m_rc == 1)) || return 1
  fi
  return 0
}

cleanup_unregistered_entries() {
  local r entry base_name iu_p iu_src canon_e holds_reg reg_p ft entries_list is_empty is_bare_husk should_rm ut
  local home_canon="" repo_item="" root_unsafe=false unreg_recovery_dir="$state_dir/reaped/unregistered" pre_fp=""
  local -a unreg_candidates=()
  unreg_removed=0
  $clean_unregistered || return 0
  if ${enumeration_failed:-false}; then
    printf '%s: repository enumeration failed; skipping unregistered entry cleanup\n' "$PROG" >&2
    return 0
  fi
  $dry_run || recovery_expire_unregistered "$unreg_recovery_dir" "$now"
  home_canon="$(canon_dir "$HOME" 2>/dev/null || printf '%s' "$HOME")"
  for r in "${roots[@]}"; do
    root_unsafe=false
    if [[ "$r" == "/" || "$r" == "$HOME" || "$r" == "$home_canon" || "$HOME" == "$r"/* || "$home_canon" == "$r"/* || -e "$r/.git" ]] ||
      _dir_is_bare_repo "$r" ||
      [[ "$(git -C "$r" rev-parse --is-inside-work-tree 2>/dev/null)" == true ]]; then
      root_unsafe=true
    else
      for repo_item in "${repo_list[@]}"; do
        if [[ "$repo_item" == "$r" || "$repo_item" == "$r"/* ]]; then
          root_unsafe=true
          break
        fi
      done
    fi
    if $root_unsafe; then
      printf '%s: skipping unregistered cleanup under unsafe root %s\n' "$PROG" "$r" >&2
      continue
    fi
    shopt -s nullglob dotglob
    for entry in "$r"/*; do
      base_name="${entry##*/}"
      [[ "$base_name" == "." || "$base_name" == ".." || "$base_name" == ".npm-seed" || "$base_name" == ".heavy-run.lock" || "$base_name" == .cleanup-trash-* || "$base_name" == *.cleanup-trash-* ]] && continue
      [[ -L "$entry" ]] && continue
      unreg_candidates+=("$entry")
    done
    shopt -u nullglob dotglob
  done
  local -A unreg_in_use=()
  local unreg_match_out="" unreg_match_rc=0
  if ((${#unreg_candidates[@]} > 0)); then
    unreg_match_out="$(printf '%s\0' "${unreg_candidates[@]}" | in_use_match_batch "$in_use_report" 2>/dev/null)" || unreg_match_rc=$?
    if ((unreg_match_rc != 0)); then
      printf '%s: in-use match failed for unregistered entries (exit %d); skipping unregistered cleanup\n' "$PROG" "$unreg_match_rc" >&2
      failed=$((failed + 1))
      return 1
    fi
    while IFS=$'\t' read -r iu_p iu_src; do
      [[ -n "$iu_p" ]] && unreg_in_use["$iu_p"]="$iu_src"
    done <<<"$unreg_match_out"
  fi
  for entry in "${unreg_candidates[@]}"; do
    canon_e="$entry"
    [[ -d "$entry" ]] && canon_e="$(canon_dir "$entry")" || true
    [[ -n "${REGISTERED_PATHS[$canon_e]+x}" || -n "${REGISTERED_PATHS[$entry]+x}" ]] && continue
    [[ -n "${unreg_in_use[$entry]+x}" || -n "${unreg_in_use[$canon_e]+x}" ]] && continue
    holds_reg=false
    for reg_p in "${!REGISTERED_PATHS[@]}"; do
      if [[ "$reg_p" == "$canon_e"/* ]]; then
        holds_reg=true
        break
      fi
    done
    $holds_reg && continue
    if [[ -f "$entry" ]]; then
      # portability-ok: GNU stat first, BSD fallback
      ft="$(stat -c %Y -- "$entry" 2>/dev/null || stat -f %m -- "$entry" 2>/dev/null)" || ft=""
      if [[ "$ft" =~ ^[0-9]+$ ]] && ((now >= ft && (now - ft) / 86400 >= stale_days)); then
        if $dry_run; then
          printf '  would delete loose file %s (with recovery archive)\n' "$entry"
        elif _unregistered_entry_live_guard "$entry" "$canon_e" && [[ ! -L "$entry" && -f "$entry" ]]; then
          # portability-ok: GNU stat first, BSD fallback
          ft="$(stat -c %Y -- "$entry" 2>/dev/null || stat -f %m -- "$entry" 2>/dev/null)" || ft=""
          if [[ ! "$ft" =~ ^[0-9]+$ ]] || ((now < ft || (now - ft) / 86400 < stale_days)); then
            printf '  kept loose file %s (touched before removal)\n' "$entry"
            continue
          fi
          if ! pre_fp="$(recovery_unregistered_fingerprint "$entry" file)" ||
            ! recovery_write_unregistered "$entry" file "$unreg_recovery_dir" "$now" "$max_archive_mib" "$min_free_percent"; then
            printf '  kept loose file %s (%s)\n' "$entry" "${RECOVERY_REASON:-recovery-failed}"
            continue
          fi
          if ! _unregistered_entry_live_guard "$entry" "$canon_e" || [[ -L "$entry" || ! -f "$entry" ]] ||
            ! recovery_unregistered_valid || [[ "$(recovery_unregistered_fingerprint "$entry" file 2>/dev/null || true)" != "$pre_fp" ]]; then
            printf '  kept loose file %s (changed after archive)\n' "$entry"
            continue
          fi
          rm -f -- "$entry" && unreg_removed=$((unreg_removed + 1)) || failed=$((failed + 1))
        else
          printf '  kept unregistered entry %s (live ownership check)\n' "$entry"
        fi
      fi
      continue
    fi
    [[ -d "$entry" ]] || continue
    if _entry_holds_live_git "$entry"; then
      printf '  kept live git tree %s\n' "$entry"
      continue
    fi
    is_empty=false
    is_bare_husk=false
    entries_list="$(ls -A -- "$entry" 2>/dev/null || true)"
    if [[ -z "$entries_list" ]]; then
      is_empty=true
    elif [[ "$entries_list" == ".git" && -f "$entry/.git" && ! -L "$entry/.git" ]] &&
      _gitfile_is_verified_husk "$entry/.git"; then
      is_bare_husk=true
    fi
    should_rm=false
    if $is_empty || $is_bare_husk; then
      should_rm=true
    else
      ut="$(worktree_last_touch_epoch "$entry" 2>/dev/null)" || ut=""
      if [[ "$ut" =~ ^[0-9]+$ ]] && ((now >= ut && (now - ut) / 86400 >= stale_days)); then
        should_rm=true
      fi
    fi
    if $should_rm; then
      if $dry_run; then
        if $is_empty || $is_bare_husk; then
          printf '  would delete unregistered folder %s\n' "$entry"
        else
          printf '  would delete unregistered folder %s (with recovery archive)\n' "$entry"
        fi
      elif _unregistered_entry_live_guard "$entry" "$canon_e" && [[ ! -L "$entry" && -d "$entry" ]]; then
        if _entry_holds_live_git "$entry"; then
          printf '  kept live git tree %s\n' "$entry"
          continue
        fi
        if $is_empty; then
          chmod u+w -- "$entry" 2>/dev/null || true
          if [[ ! -L "$entry" ]] && rmdir -- "$entry" 2>/dev/null; then
            unreg_removed=$((unreg_removed + 1))
            removed_paths+=("$canon_e")
          else
            printf '  kept unregistered folder %s (no longer empty)\n' "$entry"
          fi
        elif $is_bare_husk; then
          chmod u+w -- "$entry" 2>/dev/null || true
          if [[ ! -L "$entry" && "$(ls -A -- "$entry" 2>/dev/null || true)" == ".git" ]] &&
            _gitfile_is_verified_husk "$entry/.git" && rm -f -- "$entry/.git" && rmdir -- "$entry" 2>/dev/null; then
            unreg_removed=$((unreg_removed + 1))
            removed_paths+=("$canon_e")
          else
            printf '  kept unregistered folder %s (husk changed before removal)\n' "$entry"
          fi
        else
          ut="$(worktree_last_touch_epoch "$entry" 2>/dev/null)" || ut=""
          if [[ ! "$ut" =~ ^[0-9]+$ ]] || ((now < ut || (now - ut) / 86400 < stale_days)); then
            printf '  kept unregistered folder %s (touched before removal)\n' "$entry"
            continue
          fi
          if ! pre_fp="$(recovery_unregistered_fingerprint "$entry" dir)" ||
            ! recovery_write_unregistered "$entry" dir "$unreg_recovery_dir" "$now" "$max_archive_mib" "$min_free_percent"; then
            printf '  kept unregistered folder %s (%s)\n' "$entry" "${RECOVERY_REASON:-recovery-failed}"
            continue
          fi
          if ! _unregistered_entry_live_guard "$entry" "$canon_e" || [[ -L "$entry" || ! -d "$entry" ]] ||
            _entry_holds_live_git "$entry" || ! recovery_unregistered_valid ||
            [[ "$(recovery_unregistered_fingerprint "$entry" dir 2>/dev/null || true)" != "$pre_fp" ]]; then
            printf '  kept unregistered folder %s (changed after archive)\n' "$entry"
            continue
          fi
          chmod -R u+w -- "$entry" 2>/dev/null || true
          if [[ ! -L "$entry" ]] && rm -rf -- "$entry"; then
            unreg_removed=$((unreg_removed + 1))
            removed_paths+=("$canon_e")
          else
            failed=$((failed + 1))
          fi
        fi
      else
        printf '  kept unregistered entry %s (live ownership check)\n' "$entry"
      fi
    fi
  done
}

cleanup_reap_and_verify_plugins() {
  local rp repo p_scope p_path rr
  local -a record_roots=()
  if ! $dry_run; then
    for rp in "${removed_paths[@]}"; do
      if ((${plugin_records[$rp]:-0} > 0)); then
        bash "$scripts/reap-orphaned-plugin-records.sh" --remove-on-failure --skip-dry-run "$rp" >/dev/null 2>&1 || failed=$((failed + 1))
      fi
    done
    record_roots=("${roots[@]}")
    for repo in "${repo_list[@]}"; do record_roots+=("$repo/.claude/worktrees"); done
    if ((${#record_roots[@]} > 0)); then
      bash "$scripts/reap-stale-plugin-records.sh" --installed "$installed_plugins" "${record_roots[@]}" >/dev/null 2>&1 || failed=$((failed + 1))
    fi
  fi

  surviving_missing_records=0
  local verify_paths_out=""
  if [[ -e "$installed_plugins" ]]; then
    if verify_paths_out="$(bash "$scripts/reap-stale-plugin-records.sh" --list-paths --installed "$installed_plugins" 2>/dev/null)"; then
      while IFS=$'\t' read -r p_scope p_path; do
        p_path="${p_path%$'\r'}"
        [[ -n "$p_path" && "$p_scope" == project ]] || continue
        [[ -e "$p_path" || -L "$p_path" ]] && continue
        for rr in "${roots[@]}"; do
          if [[ "$p_path" == "$rr"/* ]]; then
            if ! $dry_run; then
              surviving_missing_records=$((surviving_missing_records + 1))
              printf 'error: plugin install record still points at missing path: %s\n' "$p_path" >&2
            fi
            break
          fi
        done
      done <<<"$verify_paths_out"
    elif ! $dry_run; then
      printf 'error: failed to read plugin install records at %s\n' "$installed_plugins" >&2
      failed=$((failed + 1))
    fi
  fi
  if ((surviving_missing_records > 0)); then
    failed=$((failed + 1))
  fi
}

cleanup_detect_wsl_status() {
  wsl_status=""
  local running_distros=""
  if $on_windows || [[ -n "${WORKTREE_CLEANUP_WINDOWS_WSL_CHECK:-}" ]]; then
    if [[ -n "${WORKTREE_CLEANUP_WINDOWS_WSL_CHECK:-}" ]]; then
      wsl_status="$WORKTREE_CLEANUP_WINDOWS_WSL_CHECK"
    elif command -v wsl.exe >/dev/null 2>&1; then
      running_distros="$(wsl.exe -l -q --running 2>/dev/null | tr -d '\0\r' | awk 'NF' | paste -sd ',' -)" || running_distros=""
      if [[ -n "$running_distros" ]]; then
        wsl_status="not checked (running WSL distributions: $running_distros)"
      else
        wsl_status="not applicable (no running WSL distribution)"
      fi
    else
      wsl_status="not checked (wsl.exe not on PATH)"
    fi
  fi
}

summary_from_manifest() {
  python3 -I - "$manifest_file" "$run_file" "$deleted_branches_log" "$unreg_removed" "$surviving_missing_records" "$control_ok" "$wsl_status" "$dry_run" <<'PY'
import json
import sys

mpath, rpath, bpath, unreg_s, surv_s, ctrl_s, wsl_status, dry_s = sys.argv[1:9]
manifest = {}
with open(mpath, "r", encoding="utf-8") as fh:
    for ln in fh:
        ln = ln.strip()
        if not ln:
            continue
        obj = json.loads(ln)
        manifest[obj["path"]] = obj

outcomes = {}
with open(rpath, "r", encoding="utf-8") as fh:
    for ln in fh:
        ln = ln.strip()
        if not ln:
            continue
        obj = json.loads(ln)
        if obj.get("type") == "worktree":
            outcomes[obj["path"]] = obj

branches = []
with open(bpath, "r", encoding="utf-8") as fh:
    for ln in fh:
        ln = ln.strip()
        if ln:
            parts = ln.split("\t")
            if len(parts) >= 3:
                branches.append({"repo": parts[0], "branch": parts[1], "head": parts[2]})

removed = [p for p, o in outcomes.items() if o.get("outcome") == "removed"]
would = [p for p, o in outcomes.items() if o.get("outcome") == "would-remove"]
kept = [p for p, o in outcomes.items() if o.get("outcome") == "kept"]
pruned = [p for p, o in outcomes.items() if o.get("outcome") in ("pruned", "would-prune")]
failed = [p for p, o in outcomes.items() if o.get("outcome") in ("remove-failed", "husk", "prune-failed")]

active_set = would if dry_s == "true" else removed
uncomm_total = sum(int((manifest.get(p) or {}).get("uncommitted") or 0) for p in active_set)
unpushed_total = sum(int((manifest.get(p) or {}).get("unpushed") or 0) for p in active_set)

print(f"manifest: {len(manifest)} worktree(s) logged at {mpath}")
if dry_s == "true":
    print(f"summary: would remove {len(would)} worktree(s) ({uncomm_total} uncommitted, {unpushed_total} unpushed), kept {len(kept)}, pruned {len(pruned)}, branches {len(branches)}")
else:
    print(f"summary: removed {len(removed)} worktree(s) ({uncomm_total} uncommitted, {unpushed_total} unpushed), kept {len(kept)}, pruned {len(pruned)}, unregistered removed {unreg_s}, branches deleted {len(branches)}, failed {len(failed)}")
print(f"plugin-records: {surv_s} surviving missing-path project record(s)")
print(f"discovery-control: {'ok' if ctrl_s == 'true' else 'FAILED'}")
if wsl_status:
    print(f"wsl: {wsl_status}")
for b in branches:
    print(f"branch-log: {b['repo']} {b['branch']} {b['head']}")
PY
}
