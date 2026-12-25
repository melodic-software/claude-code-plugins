# shellcheck shell=bash
# shellcheck disable=SC2034,SC2154 # outside-limit: stage functions read analyze_repo locals and register contracts for audit-fleet.sh

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  printf '%s is sourced-only\n' "${BASH_SOURCE[0]##*/}" >&2
  exit 2
fi

AUDIT_STAGE_READS[audit_stage_classify_merged_remote_branches]="canonical canonical_remote default_branch repo_pr_available remote_inventory_failed REMOTE_BRANCH_NAMES REMOTE_BRANCH_TIPS MERGED_PR_ROWS"
AUDIT_STAGE_SETS[audit_stage_classify_merged_remote_branches]="MERGED_REMOTE_REPORTED LS_REMOTE_ATTEMPTS LS_REMOTE_FAILURES"
audit_stage_classify_merged_remote_branches() {
  [[ "$repo_pr_available" == "true" && "$remote_inventory_failed" == "false" && -n "$canonical_remote" ]] || return 0
  local ri=0 remote_branch_short="" remote_tip="" pr_match="" pr_any=""
  local pr_num="" pr_oid="" pr_url=""
  local live_status=0 live_oid="" live_out=""

  for ((ri = 0; ri < ${#REMOTE_BRANCH_NAMES[@]}; ri++)); do
    remote_branch_short="${REMOTE_BRANCH_NAMES[$ri]}"
    remote_tip="${REMOTE_BRANCH_TIPS[$ri]}"
    [[ -n "$remote_branch_short" && -n "$remote_tip" ]] || continue
    [[ "$remote_branch_short" == "$default_branch" ]] && continue
    find_merged_pr "$remote_branch_short" "$remote_tip" pr_match pr_any
    if [[ -z "$pr_match" && -n "$pr_any" ]]; then
      IFS='|' read -r pr_num pr_oid _ pr_url <<<"$pr_any"
      if run_git_probe -C "$canonical" merge-base --is-ancestor "$remote_tip" "$pr_oid" 2>/dev/null; then
        emit_finding_as MEDIUM - merged-remote-branch "$canonical :: $canonical_remote/$remote_branch_short" \
          "GitHub PR #$pr_num MERGED at headRefOid $pr_oid; last-fetched $canonical_remote/$remote_branch_short tip $remote_tip differs, but tip is an ancestor of the merged head ($pr_url); current remote existence was not verified" \
          "Preview only: git -C $canonical push --delete --dry-run $canonical_remote $remote_branch_short. Re-verify with ls-remote or a pruning fetch before acting"
        MERGED_REMOTE_REPORTED+=("$remote_branch_short")
      fi
    fi
    if [[ -n "$pr_match" ]]; then
      IFS='|' read -r pr_num pr_oid _ pr_url <<<"$pr_match"
      probe_live_remote_tip "$canonical" "$canonical_remote" "$remote_branch_short" live_status live_oid live_out
      if [[ "$live_status" -eq 0 && -n "$live_oid" && "$live_oid" == "$remote_tip" ]]; then
        emit_finding_as HIGH - merged-remote-branch "$canonical :: $canonical_remote/$remote_branch_short" \
          "GitHub PR #$pr_num MERGED; headRefOid $pr_oid equals last-fetched $canonical_remote/$remote_branch_short tip ($pr_url); ls-remote confirmed refs/heads/$remote_branch_short still at $live_oid (delete_branch_on_merge not enabled or blocked for this repository)" \
          "Preview only: git -C $canonical push --delete --dry-run $canonical_remote $remote_branch_short. Enabling GitHub delete_branch_on_merge is complementary (stops this class accruing) and is not a substitute for this finding; change that setting in the repository's settings-owning automation, never via an org-admin API call from this audit"
        MERGED_REMOTE_REPORTED+=("$remote_branch_short")
      elif [[ "$live_status" -ne 0 ]]; then
        LS_REMOTE_FAILURES=$((LS_REMOTE_FAILURES + 1))
        emit_finding_as MEDIUM - merged-remote-branch "$canonical :: $canonical_remote/$remote_branch_short" \
          "GitHub PR #$pr_num MERGED; headRefOid $pr_oid equals last-fetched $canonical_remote/$remote_branch_short tip ($pr_url); current remote existence could not be verified (ls-remote failed) — may be a stale local remote-tracking observation after a prune-less fetch" \
          "Preview only: git -C $canonical push --delete --dry-run $canonical_remote $remote_branch_short. Re-verify with ls-remote or a pruning fetch before acting. Enabling GitHub delete_branch_on_merge is complementary (stops this class accruing) and is not a substitute for this finding; change that setting in the repository's settings-owning automation, never via an org-admin API call from this audit"
        MERGED_REMOTE_REPORTED+=("$remote_branch_short")
      fi
    fi
  done
}

AUDIT_STAGE_READS[classify_unmerged_remote_branches]="canonical canonical_remote canonical_key github_repo default_branch current_branch repo_pr_available remote_inventory_failed gql_owner_esc gql_name_esc REMOTE_BRANCH_NAMES REMOTE_BRANCH_TIPS WT_BRANCHES MERGED_PR_ROWS"
AUDIT_STAGE_SETS[classify_unmerged_remote_branches]="LS_REMOTE_ATTEMPTS LS_REMOTE_FAILURES RB_TARGET RB_REMOTE RB_BRANCH RB_CLASS RB_OID RB_PR_NUMBER RB_PR_URL RB_REMOTE_KEY RB_GITHUB_REPO"
classify_unmerged_remote_branches() {
  [[ "$repo_pr_available" == "true" && "$remote_inventory_failed" == "false" &&
    -n "$canonical_remote" && -n "$canonical_key" && -n "$github_repo" &&
    -n "$default_branch" ]] || return 0
  local -a any_branches=() any_closed=()
  local -A any_rows=()
  local owner_esc="${gql_owner_esc:-}" name_esc="${gql_name_esc:-}" gql_rows=""
  local name="" i=0 any_rest="" any_gap=false any_key="" any_state="" any_oid="" any_num="" any_url=""
  local any_total="" any_nodes=0 any_blocked=false any_class="" target=""
  local live_status=0 live_oid="" live_out="" closed_row="" pr_num="" pr_oid="" pr_url="" rb_num="" rb_url="" evidence=""

  [[ -n "$owner_esc" ]] || owner_esc="$(graphql_string_escape "${github_repo%%/*}")"
  [[ -n "$name_esc" ]] || name_esc="$(graphql_string_escape "${github_repo#*/}")"

  for ((i = 0; i < ${#REMOTE_BRANCH_NAMES[@]}; i++)); do
    name="${REMOTE_BRANCH_NAMES[$i]}"
    [[ -n "$name" && -n "${REMOTE_BRANCH_TIPS[$i]}" ]] || continue
    [[ "$name" != "$default_branch" && "$name" != "$current_branch" ]] || continue
    [[ "$name" =~ [[:cntrl:]] ]] && continue
    array_contains "$name" "${WT_BRANCHES[@]:-}" && continue
    [[ -n "${MERGED_PR_ROWS["b:$name"]:-}" ]] || any_branches+=("$name")
  done
  [[ ${#any_branches[@]} -gt 0 ]] || return 0

  if ! query_aliased_prs any-state "$owner_esc" "$name_esc" gql_rows "${any_branches[@]}"; then
    emit_finding github-pr-evidence-unavailable "$github_repo" \
      "aliased GraphQL any-state PR query for remote heads failed" \
      "Restore GitHub access/authentication and rerun"
    return 0
  fi
  while IFS=$'\t' read -r any_key any_rest; do
    [[ -z "$any_key" ]] || any_rows["$any_key"]+="$any_rest"$'\n'
  done <<<"$gql_rows"

  for ((i = 0; i < ${#any_branches[@]}; i++)); do
    name="${any_branches[$i]}"
    target="$canonical :: $canonical_remote/$name"
    any_total="" any_nodes=0 any_blocked=false any_closed=()
    while IFS=$'\t' read -r any_state any_oid any_num any_url; do
      [[ -n "$any_state" ]] || continue
      if [[ "$any_state" == "TOTAL" ]]; then
        any_total="$any_oid"
        continue
      fi
      any_nodes=$((any_nodes + 1))
      if [[ "$any_state" == "CLOSED" ]]; then
        any_closed+=("$any_num|$any_oid|$any_url")
      else
        any_blocked=true
      fi
    done <<<"${any_rows["h$i"]:-}"
    if [[ ! "$any_total" =~ ^[0-9]+$ ]]; then
      any_gap=true
      continue
    fi
    [[ "$any_blocked" == "false" ]] || continue
    if [[ "$any_total" -ne "$any_nodes" ]]; then
      emit_finding unmerged-remote-branch-review "$target" \
        "GitHub reports $any_total PRs with headRefName $name but returned $any_nodes; an OPEN or MERGED PR cannot be ruled out" \
        "Review the branch's PRs on GitHub before any remote deletion"
      continue
    fi
    any_class=never-pr
    [[ "$any_nodes" -eq 0 ]] || any_class=closed-unmerged

    probe_live_remote_tip "$canonical" "$canonical_remote" "$name" live_status live_oid live_out
    if [[ "$live_status" -ne 0 ]] ||
      [[ -n "$live_out" && ! "$live_oid" =~ ^[0-9a-f]{40}([0-9a-f]{24})?$ ]]; then
      LS_REMOTE_FAILURES=$((LS_REMOTE_FAILURES + 1))
      emit_finding unmerged-remote-branch-unverified "$target" \
        "class $any_class; no OPEN or MERGED PR has headRefName $name; current remote existence and tip could not be verified (ls-remote failed or returned no exact refs/heads/$name tip)" \
        "Re-verify with ls-remote or a pruning fetch, then rerun the audit; no tip is recorded, so no deletion is planned"
      continue
    fi
    [[ -n "$live_oid" ]] || continue

    rb_num="" rb_url=""
    if [[ "$any_class" == "never-pr" ]]; then
      evidence="class never-pr: no GitHub PR of any state has headRefName $name (exact match)"
    else
      for closed_row in "${any_closed[@]}"; do
        IFS='|' read -r pr_num pr_oid pr_url <<<"$closed_row"
        if [[ "$pr_oid" == "$live_oid" ]]; then
          rb_num="$pr_num" rb_url="$pr_url"
          break
        fi
      done
      if [[ -z "$rb_num" ]]; then
        emit_finding unmerged-remote-branch-review "$target" \
          "closed-unmerged: ${#any_closed[@]} CLOSED PR(s) with headRefName $name and none at the live tip $live_oid (commits were pushed after close)" \
          "Review the commits pushed after the PR closed before any remote deletion"
        continue
      fi
      evidence="class closed-unmerged: GitHub PR #$rb_num CLOSED unmerged ($rb_url) at headRefOid $live_oid; no OPEN or MERGED PR has headRefName $name"
    fi
    emit_finding unmerged-remote-branch "$target" \
      "$evidence; ls-remote confirmed refs/heads/$name at $live_oid" \
      "Gated: apply-plan.sh --plan-file <path> --apply --remote-branches, run in your own terminal, prompts for each branch and deletes it only at expected tip $live_oid; /repo-fleet-hygiene:apply --remote-branches from a session without a terminal only previews, and apply without --remote-branches never deletes remote branches. Preview: git -C $canonical push --delete --dry-run $canonical_remote $name"
    RB_TARGET+=("$target")
    RB_REMOTE+=("$canonical_remote")
    RB_BRANCH+=("$name")
    RB_CLASS+=("$any_class")
    RB_OID+=("$live_oid")
    RB_PR_NUMBER+=("$rb_num")
    RB_PR_URL+=("$rb_url")
    RB_REMOTE_KEY+=("$canonical_key")
    RB_GITHUB_REPO+=("$github_repo")
  done
  if [[ "$any_gap" == "true" ]]; then
    emit_finding github-pr-evidence-unavailable "$github_repo" \
      "aliased GraphQL any-state PR query returned no PR count for one or more remote heads" \
      "Restore GitHub access/authentication and rerun"
  fi
}

AUDIT_STAGE_READS[audit_stage_classify_remote_families]="canonical canonical_remote default_branch remote_inventory_failed REMOTE_BRANCH_NAMES REMOTE_BRANCH_TIPS REMOTE_BRANCH_DATES MERGED_REMOTE_REPORTED"
AUDIT_STAGE_SETS[audit_stage_classify_remote_families]="findings"
audit_stage_classify_remote_families() {
  [[ "$remote_inventory_failed" == "false" && -n "$canonical_remote" ]] || return 0
  local now_epoch="" ri=0 remote_branch_short="" remote_tip="" family="" remote_date=""
  local age_days="" on_default="" ancestor_status=0

  printf -v now_epoch '%(%s)T' -1
  for ((ri = 0; ri < ${#REMOTE_BRANCH_NAMES[@]}; ri++)); do
    remote_branch_short="${REMOTE_BRANCH_NAMES[$ri]}"
    remote_tip="${REMOTE_BRANCH_TIPS[$ri]}"
    [[ "$remote_branch_short" != "$default_branch" ]] || continue
    family="$(branch_family "$remote_branch_short")"
    [[ -n "$family" ]] || continue
    array_contains "$remote_branch_short" "${MERGED_REMOTE_REPORTED[@]:-}" && continue
    remote_date="${REMOTE_BRANCH_DATES[$ri]}"
    age_days="unknown"
    [[ "$remote_date" =~ ^[0-9]+$ ]] && age_days=$(((now_epoch - remote_date) / 86400))
    on_default="unknown"
    if [[ -n "$default_branch" && -n "$remote_tip" ]]; then
      run_git_probe -C "$canonical" merge-base --is-ancestor "$remote_tip" \
        "refs/remotes/$canonical_remote/$default_branch" 2>/dev/null
      ancestor_status=$?
      case "$ancestor_status" in
        0) on_default="yes" ;;
        1) on_default="no" ;;
        *) ;;
      esac
    fi
    emit_finding remote-branch-family "$canonical :: $canonical_remote/$remote_branch_short" \
      "family $family; tip $remote_tip; age $age_days days (committer date); on $canonical_remote/$default_branch: $on_default"
  done
}
