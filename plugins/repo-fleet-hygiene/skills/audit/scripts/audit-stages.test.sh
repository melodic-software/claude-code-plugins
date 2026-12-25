#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SCRIPT_DIR/audit-fleet.sh"

fails=0
pass() { printf 'PASS: %s\n' "$1"; }
fail() {
  printf 'FAIL: %s\n' "$1" >&2
  fails=1
}

source_out="$(
  bash -c '
    . "$1" || exit 1
    for fn in analyze_repo audit_stage_resolve_identity audit_stage_collect_worktrees \
      audit_stage_collect_branches audit_stage_collect_merged_prs \
      audit_stage_enrich_local_branches classify_linked_worktree_placement \
      classify_worktrees classify_branches \
      audit_stage_classify_merged_remote_branches classify_unmerged_remote_branches \
      audit_stage_classify_remote_families push_worktree_record \
      query_aliased_prs probe_live_remote_tip find_merged_pr; do
      declare -F "$fn" >/dev/null || { printf "MISSING:%s\n" "$fn"; exit 1; }
      if [[ "$fn" != "analyze_repo" ]]; then
        audit_stage_contract "$fn" >/dev/null || { printf "NO_CONTRACT:%s\n" "$fn"; exit 1; }
      fi
    done
    printf "OK\n"
  ' _ "$SCRIPT"
)"
if [[ "$source_out" == "OK" ]]; then
  pass "sourcing audit-fleet.sh defines all stage functions without starting an audit"
else
  fail "sourcing audit-fleet.sh returned: $source_out"
fi

probe_out="$(
  bash -c '
    . "$1" || exit 1
    run_ls_remote_probe() {
      printf "deadbeefdeadbeefdeadbeefdeadbeefdeadbeef\trefs/heads/feature/shared-extra\n"
      printf "1111111111111111111111111111111111111111\trefs/heads/feature/shared\n"
    }
    st=99 oid="" raw=""
    probe_live_remote_tip /fleet/repo origin feature/shared st oid raw
    printf "probe=%s|%s|attempts=%s\n" "$st" "$oid" "$LS_REMOTE_ATTEMPTS"

    run_ls_remote_probe() {
      printf "1111111111111111111111111111111111111111\trefs/heads/feature/shared-extra\n"
    }
    CURRENT_REPO_IDX=0
    canonical="/fleet/repo"
    canonical_remote="origin"
    default_branch="main"
    repo_pr_available=true
    remote_inventory_failed=false
    REMOTE_BRANCH_NAMES=("feature/shared")
    REMOTE_BRANCH_TIPS=("1111111111111111111111111111111111111111")
    MERGED_REMOTE_REPORTED=()
    declare -A MERGED_PR_ROWS=(["b:feature/shared"]="10|1111111111111111111111111111111111111111|2026-01-01T00:00:00Z|https://github.com/acme/repo/pull/10")
    audit_stage_classify_merged_remote_branches
    printf "findings=%s|leaked=%s|%s|%s\n" "${#F_KIND[@]}" "${live_status+SET}" "${live_out+SET}" "${live_oid+SET}"
  ' _ "$SCRIPT"
)"
if [[ "$probe_out" == $'probe=0|1111111111111111111111111111111111111111|attempts=1\nfindings=0|leaked=||' ]]; then
  pass "probe_live_remote_tip matches exact ref and merged-remote stage leaks no globals"
else
  fail "probe_live_remote_tip / merged-remote stage probe returned: $probe_out"
fi

pr_lookup_out="$(
  bash -c '
    . "$1" || exit 1
    declare -A MERGED_PR_ROWS=(["b:feature/x"]=$'\''10|oid-old|2026-01-01T00:00:00Z|https://github.com/acme/r/pull/10\n11|oid-cur|2026-01-02T00:00:00Z|https://github.com/acme/r/pull/11\n'\'')
    got_match="" got_any=""
    find_merged_pr "feature/x" "oid-cur" got_match got_any
    printf "m=%s|a=%s|leaked=%s|%s\n" "${got_match%%|*}" "${got_any%%|*}" "${pr_match+SET}" "${pr_any+SET}"
  ' _ "$SCRIPT"
)"
if [[ "$pr_lookup_out" == "m=11|a=10|leaked=|" ]]; then
  pass "find_merged_pr writes caller-named variables without leaking globals"
else
  fail "find_merged_pr probe returned: $pr_lookup_out"
fi

gql_page_out="$(
  bash -c '
    . "$1" || exit 1
    MERGED_PR_GRAPHQL_ALIAS_PAGE=2
    log="$(mktemp)"
    trap '\''rm -f "$log"'\'' EXIT
    run_bounded_gh() {
      printf "%s\n" "$6" >>"$log"
      printf "%s\n" "$6"
    }
    merged_rows="" any_rows=""
    query_aliased_prs merged acme repo merged_rows br-1 br-2 br-3
    m_calls="$(wc -l <"$log" | tr -d " ")"
    : >"$log"
    query_aliased_prs any-state acme repo any_rows br-1 br-2 br-3
    a_calls="$(wc -l <"$log" | tr -d " ")"
    printf "m_calls=%s|a_calls=%s|m_has_b2=%s|a_has_h2=%s|leaked=%s\n" \
      "$m_calls" "$a_calls" \
      "$([[ "$merged_rows" == *"b2:repository"* ]] && printf yes || printf no)" \
      "$([[ "$any_rows" == *"h2:repository"* ]] && printf yes || printf no)" \
      "${gql_query+SET}"
  ' _ "$SCRIPT"
)"
if [[ "$gql_page_out" == "m_calls=2|a_calls=2|m_has_b2=yes|a_has_h2=yes|leaked=" ]]; then
  pass "query_aliased_prs pages both merged and any-state queries without leaking globals"
else
  fail "query_aliased_prs probe returned: $gql_page_out"
fi

remote_name_out="$(
  bash -c '
    . "$1" || exit 1
    sed() {
      printf "SED_CALLED\n"
      return 99
    }
    run_git_probe() {
      case "$3" in
        symbolic-ref) printf "refs/remotes/%s/main\n" "$canonical_remote" ;;
        branch) printf "main\n" ;;
        for-each-ref)
          if [[ "$6" == "refs/heads/" ]]; then
            printf "main\taaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\0"
          fi
          ;;
        *) return 1 ;;
      esac
    }
    canonical="/fleet/repo"
    canonical_remote="x||;eCMD;#"
    expected_default=""
    default_branch=""
    current_branch=""
    remote_inventory_failed=false
    BRANCH_NAMES=() BRANCH_TIPS=() REMOTE_BRANCH_NAMES=() REMOTE_BRANCH_TIPS=() REMOTE_BRANCH_DATES=()
    audit_stage_collect_branches
    printf "default=%s\n" "$default_branch"
  ' _ "$SCRIPT"
)"
if [[ "$remote_name_out" == "default=main" ]]; then
  pass "audit_stage_collect_branches strips remote HEAD prefix as data without sed"
else
  fail "audit_stage_collect_branches remote-name probe returned: $remote_name_out"
fi

exit "$fails"
