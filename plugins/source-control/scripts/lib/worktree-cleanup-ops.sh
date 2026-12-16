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
    "$fn" "$item" &
    active=$((active + 1))
    if ((active >= max_jobs)); then
      wait -n 2>/dev/null || wait
      active=$((active - 1))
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

discover_registrations_under() {
  local scan_dir="$1"
  [[ -d "$scan_dir" ]] || return 0
  if [[ "${WORKTREE_CLEANUP_SIMULATE_CONTROL_MISS:-0}" == "1" ]]; then
    return 0
  fi
  local gd
  while IFS= read -r -d '' gd; do
    local wt_dir="${gd%/gitdir}"
    local common="${wt_dir%/worktrees/*}"
    local repo_dir="${common%/.git}"
    if [[ -d "$common" && -f "$common/HEAD" ]]; then
      printf '%s\t%s\n' "$repo_dir" "$gd"
    fi
  done < <(find -P "$scan_dir" \( -name node_modules -o -name .venv \) -prune -o -path '*/.git/worktrees/*/gitdir' -type f -print0 2>/dev/null)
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
  local wt="$1" branch="$2" expected="$3" allow_dirty="${4:-no}" ref="refs/heads/$2" gd lock listing rc=0 m_rc=0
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
  if [[ "$allow_dirty" != yes ]]; then
    guard_reason="operation-in-progress"
    worktree_operation_idle "$gd" || return 1
  fi
  guard_reason="lock-changed"
  [[ ! -e "$gd/index.lock" && ! -L "$gd/index.lock" && ! -L "$gd/locked" ]] || return 1
  if [[ "${cand_locked[$wt]:-no}" == yes ]]; then
    [[ -f "$gd/locked" ]] && lock="$(<"$gd/locked")" && [[ "$lock" == "${cand_reason[$wt]}" ]]
  else
    [[ ! -e "$gd/locked" ]]
  fi
}

cleanup_orphaned_branches() {
  local repo="$1" br tip ct def_br="" def_ref="" base_ref="" _wp _wh wb _b _wl _lk _lr _pr
  local is_merged unpushed_rem rec_slug rec_ref
  local -A active_branches=()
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
    branch_ok "$br" || continue
    [[ "$ct" =~ ^[0-9]+$ ]] || continue
    if ((now >= ct && (now - ct) / 86400 >= stale_days)); then
      is_merged=false
      if [[ -n "$base_ref" ]] && git -C "$repo" merge-base --is-ancestor "$tip" "$base_ref" 2>/dev/null; then
        is_merged=true
      fi
      if ! $is_merged && [[ "${open_prs_known:-yes}" == no && -n "${own[$br]+x}" && -z "${gone[$br]+x}" ]]; then
        printf '  kept aged branch %s (%s) in %s: open-PR status unknown\n' "$br" "$tip" "$repo"
        continue
      fi
      unpushed_rem="$(git -C "$repo" rev-list --count "$tip" --not --remotes 2>/dev/null)" || unpushed_rem=1
      if $dry_run; then
        printf '%s\t%s\t%s\n' "$repo" "$br" "$tip" >>"$deleted_branches_log"
        printf '  would delete aged branch %s (%s) in %s\n' "$br" "$tip" "$repo"
      else
        if ! $is_merged && [[ "$unpushed_rem" != "0" ]]; then
          rec_slug="$(recovery_branch_slug "$br" "$tip")"
          rec_ref="refs/reaped/$(recovery_stamp "$now")/$rec_slug"
          if ! git -C "$repo" update-ref --no-deref "$rec_ref" "$tip" "" 2>/dev/null &&
            ! recovery_direct_ref "$repo" "$rec_ref" "$tip"; then
            printf '  kept aged branch %s (%s) in %s: failed to write recovery ref %s\n' "$br" "$tip" "$repo" "$rec_ref"
            failed=$((failed + 1))
            continue
          fi
        fi
        if git -C "$repo" branch -D --end-of-options "$br" >/dev/null 2>&1; then
          printf '%s\t%s\t%s\n' "$repo" "$br" "$tip" >>"$deleted_branches_log"
          printf '  deleted aged branch %s (%s) in %s\n' "$br" "$tip" "$repo"
        else
          printf '  kept aged branch %s (%s) in %s: git branch -D failed\n' "$br" "$tip" "$repo"
          failed=$((failed + 1))
        fi
      fi
    fi
  done < <(git -C "$repo" for-each-ref --format='%(refname:short)%09%(objectname)%09%(committerdate:unix)' refs/heads)
}

cleanup_unregistered_entries() {
  local r entry base_name iu_p iu_src canon_e holds_reg reg_p ft entries_list gf_line gf_target gf_common is_empty_or_bare_husk should_rm ut
  local -a unreg_candidates=()
  unreg_removed=0
  $clean_unregistered || return 0
  for r in "${roots[@]}"; do
    shopt -s nullglob dotglob
    for entry in "$r"/*; do
      base_name="${entry##*/}"
      [[ "$base_name" == "." || "$base_name" == ".." || "$base_name" == ".npm-seed" || "$base_name" == ".heavy-run.lock" || "$base_name" == .cleanup-trash-* ]] && continue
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
          printf '  would delete loose file %s\n' "$entry"
        else
          rm -f -- "$entry" && unreg_removed=$((unreg_removed + 1)) || failed=$((failed + 1))
        fi
      fi
      continue
    fi
    [[ -d "$entry" ]] || continue
    if [[ -d "$entry/.git" ]] ||
      { [[ -f "$entry/HEAD" && -d "$entry/objects" && -d "$entry/refs" ]] &&
        [[ "$(git -C "$entry" rev-parse --is-bare-repository 2>/dev/null)" == true ]]; }; then
      printf '  kept git repository %s\n' "$entry"
      continue
    fi
    is_empty_or_bare_husk=false
    entries_list="$(ls -A -- "$entry" 2>/dev/null || true)"
    if [[ -z "$entries_list" ]]; then
      is_empty_or_bare_husk=true
    elif [[ "$entries_list" == ".git" && -f "$entry/.git" && ! -L "$entry/.git" ]]; then
      gf_line=""
      IFS= read -r gf_line <"$entry/.git" || true
      gf_target="${gf_line#gitdir: }"
      gf_target="${gf_target%$'\r'}"
      [[ "$gf_target" == /* || "$gf_target" =~ ^[A-Za-z]:[/\\] ]] || gf_target="$entry/$gf_target"
      gf_common="${gf_target%/worktrees/*}"
      if [[ "$gf_line" == "gitdir: "* && ! -e "$gf_target" && "$gf_target" == */worktrees/* && -f "$gf_common/HEAD" && -d "$gf_common/objects" ]]; then
        is_empty_or_bare_husk=true
      fi
    fi
    should_rm=false
    if $is_empty_or_bare_husk; then
      should_rm=true
    else
      ut="$(worktree_last_touch_epoch "$entry" 2>/dev/null)" || ut=""
      if [[ "$ut" =~ ^[0-9]+$ ]] && ((now >= ut && (now - ut) / 86400 >= stale_days)); then
        should_rm=true
      fi
    fi
    if $should_rm; then
      if $dry_run; then
        printf '  would delete unregistered folder %s\n' "$entry"
      else
        chmod -R u+w -- "$entry" 2>/dev/null || true
        if rm -rf -- "$entry"; then
          unreg_removed=$((unreg_removed + 1))
          removed_paths+=("$canon_e")
        else
          failed=$((failed + 1))
        fi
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
  if [[ -f "$installed_plugins" && -r "$installed_plugins" ]]; then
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
    done < <(bash "$scripts/reap-stale-plugin-records.sh" --list-paths --installed "$installed_plugins")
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
