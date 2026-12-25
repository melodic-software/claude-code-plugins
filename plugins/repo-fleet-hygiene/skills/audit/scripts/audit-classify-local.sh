# shellcheck shell=bash
# shellcheck disable=SC2034,SC2154 # outside-limit: stage functions read analyze_repo locals and register contracts for audit-fleet.sh

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  printf '%s is sourced-only\n' "${BASH_SOURCE[0]##*/}" >&2
  exit 2
fi

AUDIT_STAGE_READS[classify_linked_worktree_placement]="canonical WT_ORIGIN_OWNER WT_ORIGIN_REPO CONFIGURED_WORKTREE_ROOT CONFIGURED_WORKTREE_ROOT_SOURCE CONFIGURED_WORKTREE_ROOT_ORIGIN"
AUDIT_STAGE_SETS[classify_linked_worktree_placement]="root_key repo_wt_linked repo_wt_conforming repo_wt_nonconforming repo_wt_tool_owned placement_paths"
classify_linked_worktree_placement() {
  local wt_path="$1" wt_branch="$2" wt_label="$3"
  local wt_owner="$WT_ORIGIN_OWNER" wt_repo="$WT_ORIGIN_REPO"
  local wt_basename="" layout_prefix="" expected_dirname="" expected_wt_path=""
  local informational_expected="" wt_key=""

  repo_wt_linked=$((repo_wt_linked + 1))
  placement_paths+="${placement_paths:+, }$wt_label"
  if [[ -z "$wt_repo" ]]; then
    wt_repo="${canonical##*/}"
    wt_owner=""
  fi
  wt_basename="${wt_path##*/}"
  layout_prefix="${wt_owner:+$wt_owner-}$wt_repo-"
  if [[ "$wt_basename" == "$layout_prefix"?* ]]; then
    expected_dirname="$wt_basename"
  else
    expected_dirname="$(expected_worktree_dirname "$wt_owner" "$wt_repo" "$wt_branch")"
  fi
  [[ -n "$CONFIGURED_WORKTREE_ROOT" ]] || return 0
  expected_wt_path="${CONFIGURED_WORKTREE_ROOT%/}/$expected_dirname"
  [[ -n "$root_key" ]] || root_key="$(physical_path_key "$CONFIGURED_WORKTREE_ROOT")"
  if is_tool_owned_worktree "$wt_path"; then
    repo_wt_tool_owned=$((repo_wt_tool_owned + 1))
    informational_expected="${CONFIGURED_WORKTREE_ROOT%/}/$(expected_worktree_dirname "$wt_owner" "$wt_repo" "$wt_branch")"
    emit_finding worktree-tool-owned "$wt_label" \
      "linked worktree sits in a tool-owned location (Codex ~/.codex/worktrees or Cursor ~/.cursor/worktrees); exempt from configured-root conformance; expected fleet location would be $informational_expected (root from $CONFIGURED_WORKTREE_ROOT_SOURCE, origin $CONFIGURED_WORKTREE_ROOT_ORIGIN)" \
      "Leave to the owning tool, or recreate at the configured root with /source-control:worktree create if migrating"
  elif wt_key="$(physical_path_key "$wt_path")" &&
    [[ "$wt_key" == "$root_key" || "$wt_key" == "$root_key"/* ]]; then
    if [[ "$wt_key" == "$(physical_path_key "$expected_wt_path")" ]]; then
      repo_wt_conforming=$((repo_wt_conforming + 1))
    else
      repo_wt_nonconforming=$((repo_wt_nonconforming + 1))
      emit_finding worktree-wrong-layout "$wt_label" \
        "linked worktree is under the configured root ($CONFIGURED_WORKTREE_ROOT) but not at the expected layout path $expected_wt_path (<owner>-<repo>-<slug> or <repo>-<slug>); root from $CONFIGURED_WORKTREE_ROOT_SOURCE, origin $CONFIGURED_WORKTREE_ROOT_ORIGIN" \
        "Recreate at $expected_wt_path with /source-control:worktree create, then remove this one"
    fi
  else
    repo_wt_nonconforming=$((repo_wt_nonconforming + 1))
    emit_finding worktree-outside-configured-root "$wt_label" \
      "linked worktree is outside the configured worktree root $CONFIGURED_WORKTREE_ROOT; expected location $expected_wt_path; root from $CONFIGURED_WORKTREE_ROOT_SOURCE, origin $CONFIGURED_WORKTREE_ROOT_ORIGIN" \
      "Recreate at $expected_wt_path with /source-control:worktree create, then remove this one"
  fi
}

AUDIT_STAGE_READS[classify_worktrees]="canonical canonical_top expected_common WT_PATHS WT_BRANCHES WT_PRUNABLE WT_LOCKED WT_PRESENT WT_PREFIX_STATUS WT_PREFIX WT_COMMON_DIR_STATUS WT_COMMON_DIR WT_ORIGIN_OWNER WT_ORIGIN_REPO CONFIGURED_WORKTREE_ROOT CONFIGURED_WORKTREE_ROOT_SOURCE CONFIGURED_WORKTREE_ROOT_ORIGIN"
AUDIT_STAGE_SETS[classify_worktrees]="FLEET_WT_LINKED FLEET_WT_CONFORMING FLEET_WT_NONCONFORMING FLEET_WT_TOOL_OWNED FLEET_WT_UNCONFIGURED"
classify_worktrees() {
  local wt_index wt_path wt_branch wt_label is_main
  local status_handoff_targets="" status_handoff_count=0
  local root_key="" actual_common placement_paths=""
  local repo_wt_linked=0 repo_wt_conforming=0 repo_wt_nonconforming=0 repo_wt_tool_owned=0

  for ((wt_index = 0; wt_index < ${#WT_PATHS[@]}; wt_index++)); do
    wt_path="${WT_PATHS[$wt_index]}"
    wt_branch="${WT_BRANCHES[$wt_index]}"
    wt_label="$wt_path${wt_branch:+ ($wt_branch)}"
    is_main=false
    [[ "$wt_index" -eq 0 ]] && is_main=true
    if [[ "${WT_LOCKED[$wt_index]}" == "true" && "$is_main" == "false" ]]; then
      emit_finding locked-worktree "$wt_label" \
        "git worktree porcelain marks the registration locked" \
        "Inspect the lock reason with git worktree list --verbose in $canonical"
    fi
    if [[ "${WT_PRESENT[$wt_index]}" != "true" ]]; then
      if [[ "${WT_PRUNABLE[$wt_index]}" == "true" ]]; then
        emit_finding prunable-worktree "$wt_label" \
          "git worktree porcelain marks the missing registration prunable" \
          "Run /source-control:worktree cleanup --dry-run in $canonical"
      else
        emit_finding missing-worktree "$wt_label" \
          "registered worktree path is absent but not currently marked prunable" \
          "Run /source-control:worktree cleanup --dry-run in $canonical"
      fi
      continue
    fi
    if [[ "${WT_PREFIX_STATUS[$wt_index]}" != "ok" ]]; then
      emit_finding worktree-root-unverifiable "$wt_label" \
        "git rev-parse --show-prefix failed at the registered path" \
        "Inspect the registered path and Git metadata, then rerun"
      continue
    elif [[ -n "${WT_PREFIX[$wt_index]}" ]]; then
      emit_finding worktree-not-a-root "$wt_label" \
        "git rev-parse --show-prefix returns ${WT_PREFIX[$wt_index]}, so the registered path is a subdirectory of a work tree rather than its root; probing it reports the containing repository's state at exit 0" \
        "Run /source-control:worktree cleanup --dry-run in $canonical"
      continue
    fi
    if [[ "$is_main" == "false" && -n "$canonical_top" ]] &&
      [[ "$(path_key "$wt_path")" == "$(path_key "$canonical_top")"/* ]]; then
      emit_finding worktree-nested-in-repository "$wt_label" \
        "registered worktree root is inside the canonical checkout's own working tree ($canonical_top)" \
        "Recreate it at an external root with /source-control:worktree create, then remove this one"
    fi
    if [[ "$is_main" == "false" ]]; then
      classify_linked_worktree_placement "$wt_path" "$wt_branch" "$wt_label"
    fi
    actual_common="${WT_COMMON_DIR[$wt_index]}"
    if [[ "${WT_COMMON_DIR_STATUS[$wt_index]}" != "ok" || -z "$actual_common" ]]; then
      emit_finding worktree-common-dir-unavailable "$wt_label" \
        "git could not resolve the registered worktree common directory" \
        "Inspect the registered path and Git metadata, then rerun"
    elif [[ "$(path_key "$actual_common")" != "$(path_key "$expected_common")" ]]; then
      emit_finding worktree-admin-mismatch "$wt_label" \
        "expected common dir $expected_common; actual $actual_common" \
        "Inspect both repositories; consider git worktree repair only after choosing the authority"
    elif [[ "$is_main" == "false" && "${WT_LOCKED[$wt_index]}" != "true" ]]; then
      status_handoff_count=$((status_handoff_count + 1))
      status_handoff_targets+="${status_handoff_targets:+, }$wt_label"
    fi
  done
  FLEET_WT_LINKED=$((FLEET_WT_LINKED + repo_wt_linked))
  FLEET_WT_CONFORMING=$((FLEET_WT_CONFORMING + repo_wt_conforming))
  FLEET_WT_NONCONFORMING=$((FLEET_WT_NONCONFORMING + repo_wt_nonconforming))
  FLEET_WT_TOOL_OWNED=$((FLEET_WT_TOOL_OWNED + repo_wt_tool_owned))
  if ((status_handoff_count > 0)); then
    emit_finding worktree-status-handoff "$canonical ($status_handoff_count linked)" \
      "linked unlocked worktrees with reliable admin named for stranded-work classification owned by /source-control:worktree status: $status_handoff_targets; this collector emits no git-status-based disposability substitute" \
      "Run /source-control:worktree status in $canonical; use /source-control:worktree cleanup --dry-run only after Work is safe"
  fi
  if ((repo_wt_linked > 0)); then
    if [[ -n "$CONFIGURED_WORKTREE_ROOT" ]]; then
      record_fleet_worktree_root "$CONFIGURED_WORKTREE_ROOT"
      print_field 'Worktree conformance' \
        "$repo_wt_conforming conforming, $repo_wt_nonconforming outside/wrong-layout, $repo_wt_tool_owned tool-owned of $repo_wt_linked linked (root $CONFIGURED_WORKTREE_ROOT)"
      emit_finding worktree-root-conformance "$canonical" \
        "$repo_wt_nonconforming of $repo_wt_linked linked worktrees are outside the configured root or wrong layout ($repo_wt_conforming conforming, $repo_wt_tool_owned tool-owned); root $CONFIGURED_WORKTREE_ROOT from $CONFIGURED_WORKTREE_ROOT_SOURCE, origin $CONFIGURED_WORKTREE_ROOT_ORIGIN" \
        "Migrate non-conforming worktrees with /source-control:worktree create at the configured root"
    else
      FLEET_WT_UNCONFIGURED=$((FLEET_WT_UNCONFIGURED + repo_wt_linked))
      print_field 'Worktree placement' \
        "$repo_wt_linked linked; no configured worktree root — locations: $placement_paths"
      emit_finding worktree-root-unconfigured "$canonical" \
        "$repo_wt_linked linked worktree(s) with no configured worktree root (worktreeroot.path and source-control worktree_root unset); placement: $placement_paths" \
        "Set worktreeroot.path or source-control worktree_root, then rerun for conformance"
    fi
  fi
}

AUDIT_STAGE_READS[classify_branches]="canonical canonical_remote default_branch current_branch remote_inventory_failed REMOTE_BRANCH_NAMES REMOTE_BRANCH_TIPS BRANCH_NAMES BRANCH_TIPS BRANCH_ATTACHED BRANCH_IS_MAIN BRANCH_PROTECTED BRANCH_PR_MATCH BRANCH_PR_ANY BRANCH_ANCESTRY"
AUDIT_STAGE_SETS[classify_branches]="findings"
classify_branches() {
  local branch_index branch tip attached is_main protected protection_reason
  local pr_match pr_any pr_num pr_oid pr_url ancestry_status push_state ri

  for ((branch_index = 0; branch_index < ${#BRANCH_NAMES[@]}; branch_index++)); do
    branch="${BRANCH_NAMES[$branch_index]}"
    tip="${BRANCH_TIPS[$branch_index]}"
    attached="${BRANCH_ATTACHED[$branch_index]}"
    is_main="${BRANCH_IS_MAIN[$branch_index]}"
    protected="${BRANCH_PROTECTED[$branch_index]}"
    pr_match="${BRANCH_PR_MATCH[$branch_index]}"
    pr_any="${BRANCH_PR_ANY[$branch_index]}"
    ancestry_status="${BRANCH_ANCESTRY[$branch_index]}"

    if [[ -n "$pr_match" ]]; then
      IFS='|' read -r pr_num pr_oid _ pr_url <<<"$pr_match"
      if [[ "$attached" == "true" && "$is_main" == "false" ]]; then
        emit_finding merged-worktree "$canonical :: $branch" \
          "GitHub PR #$pr_num MERGED; headRefOid $pr_oid equals local tip; branch is worktree-attached" \
          "Run /source-control:worktree cleanup --dry-run in $canonical"
      elif [[ "$protected" == "false" ]]; then
        emit_finding merged-local-branch "$canonical :: $branch" \
          "GitHub PR #$pr_num MERGED; headRefOid $pr_oid equals local tip ($pr_url)" \
          "Run /repo-hygiene:clean git in $canonical"
      else
        protection_reason="branch is protected"
        if [[ "$is_main" == "true" ]]; then
          protection_reason="attached to the main worktree"
        elif [[ "$branch" == "$current_branch" ]]; then
          protection_reason="current branch of the canonical checkout"
        fi
        emit_finding merged-protected-branch "$canonical :: $branch" \
          "GitHub PR #$pr_num MERGED; headRefOid $pr_oid equals local tip ($pr_url); $protection_reason" \
          "Switch off this branch in $canonical, then rerun to reclassify it"
      fi
    elif [[ -n "$pr_any" && "$branch" != "$default_branch" ]]; then
      IFS='|' read -r pr_num pr_oid _ pr_url <<<"$pr_any"
      if [[ "$remote_inventory_failed" == "true" || -z "$canonical_remote" ]]; then
        push_state="remote-tracking inventory unavailable, push state unknown"
      else
        push_state="local tip not on the last-fetched remote-tracking ref (tip differs from merged PR headRefOid; commits may still be on the remote)"
        for ((ri = 0; ri < ${#REMOTE_BRANCH_NAMES[@]}; ri++)); do
          if [[ "${REMOTE_BRANCH_NAMES[$ri]}" == "$branch" && "${REMOTE_BRANCH_TIPS[$ri]}" == "$tip" ]]; then
            push_state="local tip matches the last-fetched remote-tracking ref (pushed as of the last fetch; verify current remote state before relying on recoverability)"
            break
          fi
        done
      fi
      emit_finding merged-pr-tip-drift "$canonical :: $branch" \
        "GitHub PR #$pr_num MERGED at headRefOid $pr_oid, but current local tip is $tip; $push_state" \
        "Inspect commits added after PR #$pr_num"
    elif [[ -n "$ancestry_status" ]]; then
      if [[ "$ancestry_status" == "0" ]]; then
        emit_finding local-ancestry-only "$canonical :: $branch" \
          "local tip is an ancestor of $canonical_remote/$default_branch; no matching GitHub merged-PR evidence" \
          "Review in /repo-hygiene:clean git; do not infer PR merge"
      elif [[ "$ancestry_status" != "1" ]]; then
        emit_finding local-ancestry-unavailable "$canonical :: $branch" \
          "git merge-base --is-ancestor failed with status $ancestry_status" \
          "Repair Git metadata or restore missing objects, then rerun"
      fi
    fi
  done
}
