# shellcheck shell=bash
# shellcheck disable=SC2034,SC2154 # outside-limit: stage functions read analyze_repo locals and register contracts for audit-fleet.sh

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  printf '%s is sourced-only\n' "${BASH_SOURCE[0]##*/}" >&2
  exit 2
fi

AUDIT_STAGE_READS[query_aliased_prs]="MERGED_PR_GRAPHQL_ALIAS_PAGE MERGED_PR_GRAPHQL_JQ ANY_STATE_PR_GRAPHQL_FIRST ANY_STATE_PR_GRAPHQL_JQ"
AUDIT_STAGE_SETS[query_aliased_prs]="out:4"
query_aliased_prs() {
  local __mode="$1" __owner_esc="$2" __name_esc="$3" __out_var="$4"
  shift 4
  local -a __branches=("$@")
  local __prefix="" __fields="" __jq_filter=""
  case "$__mode" in
    merged)
      __prefix="b"
      __fields='first:1,states:[MERGED]){nodes{number headRefName headRefOid mergedAt url}}'
      __jq_filter="$MERGED_PR_GRAPHQL_JQ"
      ;;
    any-state)
      __prefix="h"
      __fields="first:${ANY_STATE_PR_GRAPHQL_FIRST},states:[OPEN,CLOSED,MERGED]){totalCount nodes{number state headRefOid url}}"
      __jq_filter="$ANY_STATE_PR_GRAPHQL_JQ"
      ;;
    *)
      printf -v "$__out_var" '%s' ""
      return 2
      ;;
  esac
  local __all_rows="" __page_start=0 __page_end=0 __bi=0 __branch_esc="" __query="" __page_rows=""
  local __total=${#__branches[@]}
  while [[ "$__page_start" -lt "$__total" ]]; do
    __page_end=$((__page_start + MERGED_PR_GRAPHQL_ALIAS_PAGE))
    [[ "$__page_end" -gt "$__total" ]] && __page_end=$__total
    __query='query{rateLimit{cost nodeCount}'
    for ((__bi = __page_start; __bi < __page_end; __bi++)); do
      __branch_esc="$(graphql_string_escape "${__branches[$__bi]}")"
      __query+="${__prefix}${__bi}:repository(owner:\"${__owner_esc}\",name:\"${__name_esc}\"){pullRequests(headRefName:\"${__branch_esc}\",${__fields}}"
    done
    __query+='}'
    if ! __page_rows="$(run_bounded_gh api graphql --hostname github.com -f "query=$__query" \
      --jq "$__jq_filter" 2>/dev/null)"; then
      printf -v "$__out_var" '%s' ""
      return 1
    fi
    [[ -z "$__page_rows" ]] || __all_rows+="$__page_rows"$'\n'
    __page_start=$__page_end
  done
  printf -v "$__out_var" '%s' "$__all_rows"
  return 0
}

AUDIT_STAGE_READS[probe_live_remote_tip]="LS_REMOTE_ATTEMPTS"
AUDIT_STAGE_SETS[probe_live_remote_tip]="LS_REMOTE_ATTEMPTS out:4,5,6"
probe_live_remote_tip() {
  local __canonical="$1" __remote="$2" __branch="$3"
  local __status_var="$4" __oid_var="$5" __raw_var="$6"
  local __status=0 __out="" __oid="" __l_oid="" __l_ref=""
  local __want_ref="refs/heads/$__branch"
  LS_REMOTE_ATTEMPTS=$((LS_REMOTE_ATTEMPTS + 1))
  __out="$(run_ls_remote_probe "$__canonical" "$__remote" "$__want_ref" 2>/dev/null)" ||
    __status=$?
  if [[ "$__status" -eq 0 && -n "$__out" ]]; then
    while IFS=$'\t' read -r __l_oid __l_ref; do
      __l_ref="${__l_ref%$'\r'}"
      [[ "$__l_ref" == "$__want_ref" ]] && __oid="$__l_oid"
    done <<<"$__out"
  fi
  printf -v "$__status_var" '%s' "$__status"
  printf -v "$__oid_var" '%s' "$__oid"
  printf -v "$__raw_var" '%s' "$__out"
  return 0
}

AUDIT_STAGE_READS[find_merged_pr]="MERGED_PR_ROWS"
AUDIT_STAGE_SETS[find_merged_pr]="out:3,4"
find_merged_pr() {
  local __want_branch="$1" __want_tip="$2" __match_var="$3" __any_var="$4"
  local __pr_row="" __pr_oid="" __match="" __any=""
  while IFS= read -r __pr_row; do
    [[ -n "$__pr_row" ]] || continue
    [[ -z "$__any" ]] && __any="$__pr_row"
    IFS='|' read -r _ __pr_oid _ <<<"$__pr_row"
    if [[ "$__pr_oid" == "$__want_tip" ]]; then
      __match="$__pr_row"
      break
    fi
  done <<<"${MERGED_PR_ROWS["b:$__want_branch"]:-}"
  printf -v "$__match_var" '%s' "$__match"
  printf -v "$__any_var" '%s' "$__any"
}

AUDIT_STAGE_READS[audit_stage_collect_merged_prs]="github_repo GH_READY default_branch BRANCH_NAMES REMOTE_BRANCH_NAMES"
AUDIT_STAGE_SETS[audit_stage_collect_merged_prs]="gql_owner_esc gql_name_esc repo_pr_available MERGED_PR_ROWS"
audit_stage_collect_merged_prs() {
  [[ -n "$github_repo" && "$GH_READY" == "true" ]] || return 0
  local gql_owner="${github_repo%%/*}" gql_name="${github_repo#*/}"
  local branch="" remote_branch_short="" gql_rows=""
  local pr_num="" pr_branch="" pr_oid="" pr_merged="" pr_url=""
  local -a gql_branches=()

  if [[ -z "$gql_owner" || -z "$gql_name" || "$gql_owner" == */* || "$github_repo" != */* ]]; then
    emit_finding github-pr-evidence-unavailable "$github_repo" \
      "resolved GitHub identity is not owner/name shaped for GraphQL" \
      "Restore GitHub access/authentication and rerun"
    return 0
  fi

  gql_owner_esc="$(graphql_string_escape "$gql_owner")"
  gql_name_esc="$(graphql_string_escape "$gql_name")"
  for branch in "${BRANCH_NAMES[@]:-}"; do
    [[ -n "$branch" && "$branch" != "$default_branch" ]] || continue
    [[ "$branch" =~ [[:cntrl:]] ]] && continue
    gql_branches+=("$branch")
  done
  for remote_branch_short in "${REMOTE_BRANCH_NAMES[@]:-}"; do
    [[ -n "$remote_branch_short" && "$remote_branch_short" != "$default_branch" ]] || continue
    [[ "$remote_branch_short" =~ [[:cntrl:]] ]] && continue
    array_contains "$remote_branch_short" "${gql_branches[@]:-}" ||
      gql_branches+=("$remote_branch_short")
  done

  if query_aliased_prs merged "$gql_owner_esc" "$gql_name_esc" gql_rows ${gql_branches[@]+"${gql_branches[@]}"}; then
    repo_pr_available=true
    while IFS=$'\t' read -r pr_num pr_branch pr_oid pr_merged pr_url; do
      [[ -z "$pr_num" ]] || MERGED_PR_ROWS["b:$pr_branch"]+="$pr_num|$pr_oid|$pr_merged|$pr_url"$'\n'
    done <<<"$gql_rows"
  else
    repo_pr_available=false
    emit_finding github-pr-evidence-unavailable "$github_repo" \
      "aliased GraphQL merged-PR query failed" \
      "Restore GitHub access/authentication and rerun"
  fi
}

AUDIT_STAGE_READS[audit_stage_enrich_local_branches]="canonical canonical_remote default_branch current_branch repo_pr_available BRANCH_NAMES BRANCH_TIPS WT_BRANCHES MERGED_PR_ROWS"
AUDIT_STAGE_SETS[audit_stage_enrich_local_branches]="BRANCH_ATTACHED BRANCH_IS_MAIN BRANCH_PROTECTED BRANCH_PR_MATCH BRANCH_PR_ANY BRANCH_ANCESTRY"
audit_stage_enrich_local_branches() {
  local branch_index=0 wt_index=0 branch="" tip="" attached=false is_main=false protected=false
  local pr_match="" pr_any="" ancestry_status=""

  for ((branch_index = 0; branch_index < ${#BRANCH_NAMES[@]}; branch_index++)); do
    branch="${BRANCH_NAMES[$branch_index]}"
    tip="${BRANCH_TIPS[$branch_index]}"
    attached=false
    is_main=false
    for ((wt_index = 0; wt_index < ${#WT_BRANCHES[@]}; wt_index++)); do
      if [[ "${WT_BRANCHES[$wt_index]}" == "$branch" ]]; then
        attached=true
        [[ "$wt_index" -eq 0 ]] && is_main=true
      fi
    done
    protected=false
    [[ "$branch" == "$default_branch" || "$branch" == "$current_branch" ]] && protected=true
    [[ "$is_main" == "true" ]] && protected=true

    pr_match="" pr_any=""
    if [[ "$repo_pr_available" == "true" && "$branch" != "$default_branch" ]]; then
      find_merged_pr "$branch" "$tip" pr_match pr_any
    fi

    ancestry_status=""
    if [[ -z "$pr_match" && -z "$pr_any" && "$protected" == "false" && "$attached" == "false" ]] &&
      [[ -n "$canonical_remote" && -n "$default_branch" ]]; then
      run_git_probe -C "$canonical" merge-base --is-ancestor "$tip" \
        "refs/remotes/$canonical_remote/$default_branch" 2>/dev/null
      ancestry_status=$?
    fi

    BRANCH_ATTACHED+=("$attached")
    BRANCH_IS_MAIN+=("$is_main")
    BRANCH_PROTECTED+=("$protected")
    BRANCH_PR_MATCH+=("$pr_match")
    BRANCH_PR_ANY+=("$pr_any")
    BRANCH_ANCESTRY+=("$ancestry_status")
  done
}
