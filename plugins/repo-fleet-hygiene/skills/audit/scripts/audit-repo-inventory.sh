# shellcheck shell=bash
# shellcheck disable=SC2034,SC2154 # outside-limit: stage functions read and set analyze_repo locals in audit-fleet.sh

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  printf '%s is sourced-only\n' "${BASH_SOURCE[0]##*/}" >&2
  exit 2
fi

declare -gA AUDIT_STAGE_READS=()
declare -gA AUDIT_STAGE_SETS=()

audit_stage_contract() {
  local fn="$1"
  [[ -n "${AUDIT_STAGE_READS[$fn]+x}" && -n "${AUDIT_STAGE_SETS[$fn]+x}" ]] || return 1
  printf 'reads=%s\nsets=%s\n' "${AUDIT_STAGE_READS[$fn]}" "${AUDIT_STAGE_SETS[$fn]}"
}

AUDIT_STAGE_READS[push_worktree_record]="args:path,branch,prunable,locked"
AUDIT_STAGE_SETS[push_worktree_record]="WT_PATHS WT_BRANCHES WT_PRUNABLE WT_LOCKED"
push_worktree_record() {
  [[ -n "$1" ]] || return 0
  WT_PATHS+=("$1")
  WT_BRANCHES+=("$2")
  WT_PRUNABLE+=("$3")
  WT_LOCKED+=("$4")
}

AUDIT_STAGE_READS[audit_stage_resolve_identity]="discovered OVERRIDE_KEYS OVERRIDE_PATHS CONFIG_FILE CONFIG_DIR GH_READY ACK_KEYS"
AUDIT_STAGE_SETS[audit_stage_resolve_identity]="discovered_remote discovered_url discovered_key discovered_slug canonical canonical_remote canonical_key canonical_slug override_source expected_actual expected_default expected_reason github_repo IDENT_KEYS IDENT_PATHS"
audit_stage_resolve_identity() {
  local canonical_actual="" canonical_reason=""

  if select_remote "$discovered"; then
    discovered_remote="$SELECTED_REMOTE"
    discovered_url="$SELECTED_URL"
    if parse_github_url "$discovered_url"; then
      discovered_key="$PARSED_KEY"
      discovered_slug="$PARSED_SLUG"
    fi
  fi

  if [[ -n "$discovered_key" ]] && lookup_override "$discovered_key"; then
    if [[ ! -d "$OVERRIDE_VALUE" ]]; then
      begin_repo_record "$discovered" "unresolved" "$discovered_key" "$override_source"
      emit_finding canonical-override-invalid "$OVERRIDE_VALUE" \
        "override for $discovered_key is not a directory" "Correct the override and rerun"
      return 1
    fi
    if ! capture_text canonical run_git_probe -C "$OVERRIDE_VALUE" rev-parse --show-toplevel; then
      begin_repo_record "$discovered" "unresolved" "$discovered_key" "$override_source"
      emit_finding canonical-override-invalid "$OVERRIDE_VALUE" \
        "override for $discovered_key is not a Git working tree" "Correct the override and rerun"
      return 1
    fi
    override_source="configured"
  fi

  if [[ "$canonical" == "$discovered" ]]; then
    canonical_remote="$discovered_remote"
    canonical_key="$discovered_key"
    canonical_slug="$discovered_slug"
  elif select_remote "$canonical"; then
    canonical_remote="$SELECTED_REMOTE"
    if parse_github_url "$SELECTED_URL"; then
      canonical_key="$PARSED_KEY"
      canonical_slug="$PARSED_SLUG"
    fi
  fi

  begin_repo_record "$discovered" "$canonical" "${discovered_key:-unknown}" "$override_source"

  if [[ -z "$discovered_key" ]]; then
    emit_finding_as UNKNOWN "Local Git/worktree evidence only" github-identity-unavailable "$discovered" \
      "remote is missing, ambiguous, credential-only, or not a github.com owner/repository URL" \
      "Configure/select an unambiguous GitHub remote and rerun"
  else
    github_identity "$discovered_slug"
    expected_actual="$GH_ID_ACTUAL"
    expected_default="$GH_ID_DEFAULT"
    expected_reason="$GH_ID_REASON"
    if [[ "$GH_ID_STATUS" == "OK" ]]; then
      github_repo="$expected_actual"
      if [[ "$(lower "$expected_actual")" != "$(lower "$discovered_slug")" ]]; then
        emit_finding github-remote-moved "$discovered_remote ($discovered_slug -> $expected_actual)" \
          "GitHub REST resolved the configured remote identity to canonical full_name $expected_actual; branch and worktree analysis continues against that resolved identity" \
          "Review git remote set-url for $discovered_remote in $discovered"
      fi
    elif [[ "$GH_ID_STATUS" == "INACCESSIBLE" ]] && is_acked "$discovered_key"; then
      emit_finding_as ACKNOWLEDGED "Acknowledged; no GitHub evidence combined" \
        github-identity-unavailable "$discovered_key" \
        "$expected_reason; acknowledged known-inaccessible via fleet.ackUnavailable" \
        "Remove the fleet.ackUnavailable entry to restore UNKNOWN prominence"
    else
      emit_finding_as UNKNOWN "Do not infer moved, deleted, or clean" \
        github-identity-unavailable "$discovered_key" "$expected_reason" \
        "Restore GitHub access/authentication and rerun"
    fi
  fi

  if [[ -n "$github_repo" ]]; then
    IDENT_KEYS+=("github.com/$(lower "$github_repo")")
    IDENT_PATHS+=("$discovered")
  elif [[ -n "$discovered_key" ]]; then
    IDENT_KEYS+=("$discovered_key")
    IDENT_PATHS+=("$discovered")
  fi

  if [[ "$canonical" != "$discovered" ]]; then
    if [[ -z "$canonical_key" ]]; then
      emit_finding_as UNKNOWN "Stop; do not combine canonical local state with discovered GitHub evidence" \
        canonical-identity-unverified "$canonical" \
        "canonical override has a missing, ambiguous, credential-only, or non-github.com remote" \
        "Correct the canonical override/remote and rerun"
      return 1
    fi
    if [[ "$canonical_key" != "$discovered_key" ]]; then
      github_identity "$canonical_slug"
      canonical_actual="$GH_ID_ACTUAL"
      canonical_reason="$GH_ID_REASON"
      if [[ -z "$expected_actual" || -z "$canonical_actual" ]]; then
        emit_finding_as UNKNOWN "Stop; do not combine local/GitHub evidence" \
          canonical-identity-unverified "$canonical" \
          "different remote identities could not both be verified: ${canonical_reason:-discovered identity unavailable}" \
          "Restore GitHub access or correct the override"
        return 1
      fi
      if [[ "$(lower "$expected_actual")" != "$(lower "$canonical_actual")" ]]; then
        emit_finding canonical-identity-conflict "$canonical" \
          "discovered checkout resolves to $expected_actual but override resolves to $canonical_actual" \
          "Correct the canonical override and rerun"
        return 1
      fi
    fi
  fi
  return 0
}

AUDIT_STAGE_READS[audit_stage_collect_worktrees]="canonical canonical_remote canonical_slug"
AUDIT_STAGE_SETS[audit_stage_collect_worktrees]="expected_common canonical_top WT_PATHS WT_BRANCHES WT_PRUNABLE WT_LOCKED WT_ORIGIN_OWNER WT_ORIGIN_REPO WT_PRESENT WT_PREFIX_STATUS WT_PREFIX WT_COMMON_DIR_STATUS WT_COMMON_DIR"
audit_stage_collect_worktrees() {
  local canonical_bare="" wt_path="" wt_branch="" wt_prunable="false" wt_locked="false"
  local field="" worktree_status=1 wt_index=0
  local wt_prefix="" wt_prefix_status="" wt_common="" wt_common_status=""

  capture_text expected_common run_git_probe -C "$canonical" rev-parse --path-format=absolute --git-common-dir
  if [[ -z "$expected_common" ]]; then
    emit_finding git-common-dir-unavailable "$canonical" "git could not resolve the canonical common directory" \
      "Repair/replace the canonical override, then rerun"
    return 1
  fi

  capture_text canonical_top run_git_probe -C "$canonical" rev-parse --show-toplevel
  [[ -n "$canonical_top" ]] ||
    capture_text canonical_bare run_git_probe -C "$canonical" rev-parse --is-bare-repository
  if [[ -z "$canonical_top" && "$canonical_bare" != "true" ]]; then
    emit_finding worktree-placement-unverifiable "$canonical" \
      "git rev-parse --show-toplevel gave no working-tree root for a non-bare canonical checkout" \
      "Inspect the canonical checkout, then rerun"
  fi

  while IFS= read -r -d '' field; do
    if [[ -z "$field" ]]; then
      push_worktree_record "$wt_path" "$wt_branch" "$wt_prunable" "$wt_locked"
      wt_path="" wt_branch="" wt_prunable="false" wt_locked="false"
      continue
    fi
    case "$field" in
      __repo_fleet_status__\ *) worktree_status="${field#__repo_fleet_status__ }" ;;
      worktree\ *) wt_path="${field#worktree }" ;;
      branch\ refs/heads/*) wt_branch="${field#branch refs/heads/}" ;;
      prunable*) wt_prunable="true" ;;
      locked*) wt_locked="true" ;;
      *) ;;
    esac
  done < <(
    run_git_probe -C "$canonical" worktree list --porcelain -z -- 2>/dev/null
    printf '\0__repo_fleet_status__ %s\0' "$?"
  )
  if [[ "$worktree_status" != "0" ]]; then
    emit_finding worktree-inventory-unavailable "$canonical" \
      "git worktree list --porcelain -z failed" \
      "Repair Git metadata or correct the canonical checkout, then rerun"
    return 1
  fi
  push_worktree_record "$wt_path" "$wt_branch" "$wt_prunable" "$wt_locked"

  if [[ "$canonical_remote" == "origin" && -n "$canonical_slug" ]]; then
    WT_ORIGIN_OWNER="${canonical_slug%%/*}"
    WT_ORIGIN_REPO="${canonical_slug#*/}"
  fi
  for ((wt_index = 0; wt_index < ${#WT_PATHS[@]}; wt_index++)); do
    wt_path="${WT_PATHS[$wt_index]}"
    wt_prefix=""
    wt_prefix_status="skipped"
    wt_common=""
    wt_common_status="skipped"
    if [[ -d "$wt_path" ]]; then
      WT_PRESENT+=("true")
      if capture_text wt_prefix run_git_probe -C "$wt_path" rev-parse --show-prefix; then
        wt_prefix_status="ok"
      else
        wt_prefix_status="failed"
        wt_prefix=""
      fi
      if [[ "$wt_prefix_status" == "ok" && -z "$wt_prefix" ]]; then
        if capture_text wt_common run_git_probe -C "$wt_path" rev-parse --path-format=absolute --git-common-dir; then
          wt_common_status="ok"
        else
          wt_common_status="failed"
          wt_common=""
        fi
      fi
    else
      WT_PRESENT+=("false")
    fi
    WT_PREFIX_STATUS+=("$wt_prefix_status")
    WT_PREFIX+=("$wt_prefix")
    WT_COMMON_DIR_STATUS+=("$wt_common_status")
    WT_COMMON_DIR+=("$wt_common")
  done
  return 0
}

AUDIT_STAGE_READS[audit_stage_collect_branches]="canonical canonical_remote expected_default"
AUDIT_STAGE_SETS[audit_stage_collect_branches]="default_branch current_branch BRANCH_NAMES BRANCH_TIPS REMOTE_BRANCH_NAMES REMOTE_BRANCH_TIPS REMOTE_BRANCH_DATES remote_inventory_failed"
audit_stage_collect_branches() {
  local ref_record="" branch="" tip="" branch_status=1 branch_inventory_valid=true
  local remote_ref_record="" remote_branch_status=1 remote_branch_short="" remote_tip="" remote_date=""

  default_branch="$expected_default"
  if [[ -z "$default_branch" && -n "$canonical_remote" ]]; then
    if capture_text default_branch run_git_probe -C "$canonical" symbolic-ref "refs/remotes/$canonical_remote/HEAD"; then
      default_branch="${default_branch#"refs/remotes/$canonical_remote/"}"
    else
      default_branch=""
    fi
  fi
  if ! capture_text current_branch run_git_probe -C "$canonical" branch --show-current; then
    emit_finding current-branch-unavailable "$canonical" \
      "git branch --show-current failed" \
      "Repair Git metadata or correct the canonical checkout, then rerun"
    return 1
  fi

  while IFS= read -r -d '' ref_record; do
    while [[ "$ref_record" == $'\n'* || "$ref_record" == $'\r'* ]]; do
      ref_record="${ref_record:1}"
    done
    [[ -n "$ref_record" ]] || continue
    if [[ "$ref_record" == __repo_fleet_ref_status__\ * ]]; then
      branch_status="${ref_record#__repo_fleet_ref_status__ }"
      continue
    fi
    if [[ "$ref_record" != *$'\t'* ]]; then
      branch_inventory_valid=false
      continue
    fi
    branch="${ref_record%%$'\t'*}"
    tip="${ref_record#*$'\t'}"
    if [[ -z "$branch" || -z "$tip" || "$tip" == *$'\t'* ]]; then
      branch_inventory_valid=false
      continue
    fi
    BRANCH_NAMES+=("$branch")
    BRANCH_TIPS+=("$tip")
  done < <(
    run_git_probe -C "$canonical" for-each-ref \
      '--format=%(refname:short)%09%(objectname)%00' -- refs/heads/ 2>/dev/null
    printf '\0__repo_fleet_ref_status__ %s\0' "$?"
  )
  if [[ "$branch_status" != "0" || "$branch_inventory_valid" != "true" ]]; then
    emit_finding branch-inventory-unavailable "$canonical" \
      "git for-each-ref failed or returned a malformed branch/tip record" \
      "Repair Git metadata or correct the canonical checkout, then rerun"
    return 1
  fi

  if [[ -n "$canonical_remote" ]]; then
    while IFS= read -r -d '' remote_ref_record; do
      while [[ "$remote_ref_record" == $'\n'* || "$remote_ref_record" == $'\r'* ]]; do
        remote_ref_record="${remote_ref_record:1}"
      done
      [[ -n "$remote_ref_record" ]] || continue
      if [[ "$remote_ref_record" == __repo_fleet_ref_status__\ * ]]; then
        remote_branch_status="${remote_ref_record#__repo_fleet_ref_status__ }"
        continue
      fi
      [[ "$remote_ref_record" == *$'\t'* ]] || continue
      remote_branch_short="${remote_ref_record%%$'\t'*}"
      remote_tip="${remote_ref_record#*$'\t'}"
      remote_date=""
      if [[ "$remote_tip" == *$'\t'* ]]; then
        remote_date="${remote_tip#*$'\t'}"
        remote_tip="${remote_tip%%$'\t'*}"
      fi
      if [[ "$remote_branch_short" == "$canonical_remote/"* ]]; then
        remote_branch_short="${remote_branch_short#"$canonical_remote"/}"
        if [[ -n "$remote_branch_short" ]]; then
          REMOTE_BRANCH_NAMES+=("$remote_branch_short")
          REMOTE_BRANCH_TIPS+=("$remote_tip")
          REMOTE_BRANCH_DATES+=("$remote_date")
        fi
      fi
    done < <(
      run_git_probe -C "$canonical" for-each-ref \
        '--format=%(refname:short)%09%(objectname)%09%(committerdate:unix)%00' -- "refs/remotes/$canonical_remote/" 2>/dev/null
      printf '\0__repo_fleet_ref_status__ %s\0' "$?"
    )
    if [[ "$remote_branch_status" != "0" ]]; then
      REMOTE_BRANCH_NAMES=()
      REMOTE_BRANCH_TIPS=()
      REMOTE_BRANCH_DATES=()
      remote_inventory_failed=true
      emit_finding remote-branch-inventory-unavailable "$canonical" \
        "git for-each-ref for refs/remotes/$canonical_remote/ failed" \
        "Repair Git metadata or correct the canonical checkout, then rerun"
    fi
  fi
  return 0
}
