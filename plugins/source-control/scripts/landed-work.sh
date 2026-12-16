#!/usr/bin/env bash
# Exit codes:
#   0  success — every target classified
#   2  usage error
#   3  no target resolved (no worktree found for the given scope)
#   4  environment error — git absent, or the scope is not a git repository
#   5  row-count assertion failed — the emitted rows do not match the worktree
#      list the run was supposed to cover. A truncated pass must fail loudly; a
#      short list read as "nothing at risk" is the failure mode this guards.

set -uo pipefail
export GIT_NO_LAZY_FETCH=1 GIT_OPTIONAL_LOCKS=0

LANDED_DIR="${BASH_SOURCE[0]%/*}"
[[ "$LANDED_DIR" == "${BASH_SOURCE[0]}" ]] && LANDED_DIR=.
# shellcheck source=lib/worktree-facts.sh
source "$LANDED_DIR/lib/worktree-facts.sh" || {
  echo "error: cannot load lib/worktree-facts.sh" >&2
  exit 4
}
# shellcheck source=../lib/gh.sh
source "$LANDED_DIR/../lib/gh.sh" || {
  echo "error: cannot load lib/gh.sh" >&2
  exit 4
}

PROG=${0##*/}

usage() {
  cat >&2 <<EOF
$PROG — read-only landed-vs-stranded classification for git worktrees.

Usage:
  $PROG [--repo-dir <dir>] [--worktree <path>]... [--base <ref>]
        [--merged-refs-file <path>] [--no-peers] [--merged-pr-proof]
        [--merged-pr-limit <n>] [--stats-file <path>] [--jobs <n>]
  $PROG --path-key <value>
  $PROG --help

Options:
  --repo-dir <dir>    Repository whose worktrees are classified. Default: the
                      current directory. Ignored when --worktree is given.
  --worktree <path>   Classify exactly this path instead of enumerating.
                      Repeatable. A path that is not a work-tree ROOT is
                      reported as notgit rather than silently inheriting the
                      containing repository's state.
  --base <ref>        Base to test landedness against. Default: origin/HEAD,
                      then origin/main, then origin/master. No base resolves
                      to landed=? — never to no.
  --merged-refs-file <path>
                      Newline-separated branch names whose pull request is
                      MERGED. A landed=no worktree whose branch appears here is
                      reported as superseded: the base probably holds a later
                      revision of the same change. NAME evidence only — a name
                      reused after that merge matches too, so superseded is a
                      narrowed reading of a landed=no row, never a safe one.
                      Collected by the caller (gh), so this script stays
                      offline.
  --no-peers          Skip peer detection (another worktree holding the same
                      commits). Peer detection runs only for stranded rows.
  --jobs <n>          Maximum parallel classification workers (default: 8).
  --merged-pr-proof   For a row that is not landed, find the branch's merged pull
                      request and report landed when local HEAD equals or is an
                      ancestor of the PR head commit, or every unpushed local
                      commit is in the PR's commit list. The PRs come from one
                      paged GraphQL listing (\`gh api\`) of merged PRs per
                      repository and base, read once and reused for every
                      worktree (the only network use). The number of gh calls
                      the run made, one per page and per branch lookup, is
                      printed on stderr. A
                      failed read keeps the prior verdict
                      and names the read in the reason. Off by default, so the
                      script stays offline.
  --merged-pr-limit <n>
                      Most merged PRs that listing reads, most recently updated
                      first, 100 per page.
                      Default: 1000. When the listing is full and a branch is
                      not in it, one more query asks for that branch's merged
                      PRs alone, so a PR older than the window still proves it.
  --stats-file <path> Write run counters (\`gh_calls=<N>\` and
                      \`rate_limited=<yes|no>\`) to <path>.
  --path-key <value>  Print the path comparison key for <value> and exit. A
                      debug seam the test suite asserts the normalizer through.

Columns:
  path branch head unpushed landed method base inprogress staged unstaged
  conflicted untracked peers risk reason
EOF
}

die() {
  printf '%s: %s\n' "$PROG" "$1" >&2
  exit "${2:-2}"
}

CASE_INSENSITIVE_PATHS=false
WINDOWS_PATHS=false
case "$(uname -s 2>/dev/null || true)" in
  MINGW* | MSYS* | CYGWIN*)
    CASE_INSENSITIVE_PATHS=true
    WINDOWS_PATHS=true
    ;;
  *) ;;
esac

path_key() {
  local value="${1//\\//}"
  if [[ "$WINDOWS_PATHS" == "true" ]]; then
    case "$value" in
      /?/*) value="${value:1:1}:${value:2}" ;;
      /?) value="${value:1:1}:" ;;
      *) ;;
    esac
  fi
  while [[ "$value" == */ ]]; do value="${value%/}"; done
  if [[ "$CASE_INSENSITIVE_PATHS" == "true" ]]; then
    printf '%s' "$value" | tr '[:upper:]' '[:lower:]'
  else
    printf '%s' "$value"
  fi
}

REPO_DIR="."
BASE_REF=""
MERGED_REFS_FILE=""
DO_PEERS=true
USE_PR_PROOF=false
MERGED_PR_LIMIT=1000
STATS_FILE=""
JOBS=8
EXPLICIT_TARGETS=()

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help | -h)
      usage
      exit 0
      ;;
    --path-key)
      [[ $# -ge 2 ]] || die "--path-key requires a value"
      path_key "$2"
      printf '\n'
      exit 0
      ;;
    --repo-dir)
      [[ $# -ge 2 ]] || die "--repo-dir requires a value"
      REPO_DIR="$2"
      shift 2
      ;;
    --worktree)
      [[ $# -ge 2 ]] || die "--worktree requires a value"
      EXPLICIT_TARGETS+=("$2")
      shift 2
      ;;
    --base)
      [[ $# -ge 2 ]] || die "--base requires a value"
      BASE_REF="$2"
      shift 2
      ;;
    --merged-refs-file)
      [[ $# -ge 2 ]] || die "--merged-refs-file requires a value"
      MERGED_REFS_FILE="$2"
      shift 2
      ;;
    --no-peers)
      DO_PEERS=false
      shift
      ;;
    --merged-pr-proof)
      USE_PR_PROOF=true
      shift
      ;;
    --merged-pr-limit)
      [[ $# -ge 2 ]] || die "--merged-pr-limit requires a value"
      [[ "$2" =~ ^[1-9][0-9]*$ ]] || die "--merged-pr-limit must be a positive integer: $2"
      MERGED_PR_LIMIT="$2"
      shift 2
      ;;
    --stats-file)
      [[ $# -ge 2 ]] || die "--stats-file requires a value"
      STATS_FILE="$2"
      shift 2
      ;;
    --jobs)
      [[ $# -ge 2 ]] || die "--jobs requires a value"
      [[ "$2" =~ ^[1-9][0-9]*$ ]] || die "--jobs must be a positive integer: $2"
      JOBS="$2"
      shift 2
      ;;
    *) die "unknown argument: $1" ;;
  esac
done

command -v git >/dev/null 2>&1 || die "git not found on PATH" 4

if [[ -n "$MERGED_REFS_FILE" && ! -f "$MERGED_REFS_FILE" ]]; then
  die "--merged-refs-file not found: $MERGED_REFS_FILE"
fi

is_worktree_root() {
  local prefix
  prefix=$(git -C "$1" rev-parse --show-prefix 2>/dev/null) || return 1
  [[ -z "$prefix" ]]
}

inprogress_of() {
  local p="$1" name resolved pair
  for name in rebase-merge rebase-apply; do
    resolved=$(git -C "$p" rev-parse --git-path "$name" 2>/dev/null) || continue
    if [[ -d "$resolved" ]]; then
      printf 'rebase'
      return 0
    fi
  done
  for pair in MERGE_HEAD:merge CHERRY_PICK_HEAD:cherry-pick REVERT_HEAD:revert BISECT_LOG:bisect; do
    resolved=$(git -C "$p" rev-parse --git-path "${pair%%:*}" 2>/dev/null) || continue
    if [[ -e "$resolved" ]]; then
      printf '%s' "${pair#*:}"
      return 0
    fi
  done
  printf 'none'
}

S_STAGED=0
S_UNSTAGED=0
S_CONFLICTED=0
S_UNTRACKED=0

status_counts() {
  local p="$1" line x y status_out="$WORKDIR/status.$$"
  S_STAGED=0
  S_UNSTAGED=0
  S_CONFLICTED=0
  S_UNTRACKED=0
  if ! git -C "$p" status --porcelain >"$status_out" 2>/dev/null; then
    rm -f "$status_out"
    return 1
  fi
  while IFS= read -r line; do
    [[ -z "$line" ]] && continue
    x="${line:0:1}"
    y="${line:1:1}"
    case "$x$y" in
      '??')
        S_UNTRACKED=$((S_UNTRACKED + 1))
        continue
        ;;
      '!!') continue ;;
      DD | AU | UD | UA | DU | AA | UU)
        S_CONFLICTED=$((S_CONFLICTED + 1))
        continue
        ;;
      *) ;;
    esac
    [[ "$x" != " " ]] && S_STAGED=$((S_STAGED + 1))
    [[ "$y" != " " ]] && S_UNSTAGED=$((S_UNSTAGED + 1))
  done <"$status_out"
  rm -f "$status_out"
  return 0
}

resolve_base() {
  local p="$1" ref
  if [[ -n "$BASE_REF" ]]; then
    printf '%s' "$BASE_REF"
    return 0
  fi
  if ref=$(git -C "$p" symbolic-ref --quiet refs/remotes/origin/HEAD 2>/dev/null); then
    printf '%s' "${ref#refs/remotes/}"
    return 0
  fi
  for ref in origin/main origin/master; do
    if git -C "$p" rev-parse --verify --quiet "$ref^{commit}" >/dev/null 2>&1; then
      printf '%s' "$ref"
      return 0
    fi
  done
  return 1
}

patch_ids() {
  local p="$1" range="$2" out="$3" patches="$WORKDIR/patches.$$" pairs="$WORKDIR/pairs.$$" rc=0
  : >"$out"
  git -C "$p" log -p --no-merges --no-color "$range" >"$patches" 2>/dev/null || rc=1
  if ((rc == 0)) && [[ -s "$patches" ]]; then
    git patch-id --verbatim <"$patches" >"$pairs" || rc=1
    cut -d' ' -f1 "$pairs" | sort >"$out"
  fi
  rm -f "$patches" "$pairs"
  return "$rc"
}

extend_base_window() {
  local p="$1" needed="$2" seen="$WORKDIR/base-window.seen" pairs="$WORKDIR/base-window.pairs"
  local missing="$WORKDIR/base-window.missing" patches="$WORKDIR/base-window.patches"
  local new="$WORKDIR/base-window.new" rc=0
  [[ -f "$seen" ]] || : >"$seen"
  [[ -f "$pairs" ]] || : >"$pairs"
  : >"$new"
  comm -23 "$needed" "$seen" >"$missing" 2>/dev/null || rc=1
  if ((rc == 0)) && [[ -s "$missing" ]]; then
    git -C "$p" log -p --no-merges --no-color --no-walk --stdin <"$missing" >"$patches" 2>/dev/null || rc=1
    if ((rc == 0)) && [[ -s "$patches" ]]; then
      git patch-id --verbatim <"$patches" >"$new" || rc=1
    fi
    if ((rc == 0)); then
      { sort -m "$seen" "$missing" >"$seen.next" && mv "$seen.next" "$seen" && cat "$new" >>"$pairs"; } || rc=1
    fi
  fi
  rm -f "$missing" "$patches" "$new" "$seen.next"
  return "$rc"
}

only_empty_commits_unhashed() {
  local p="$1" range="$2" hashed="$3" all="$WORKDIR/range-commits.$$" c rc=0
  git -C "$p" rev-list --no-merges "$range" 2>/dev/null | sort >"$all" || rc=1
  if ((rc == 0)); then
    while read -r c; do
      git -C "$p" diff-tree --quiet --root --no-commit-id -r "$c" 2>/dev/null || {
        rc=1
        break
      }
    done < <(comm -23 "$all" "$hashed")
  fi
  rm -f "$all"
  return "$rc"
}

L_STATE="?"
L_METHOD="none"
L_BASE=""
L_REASON=""

classify_landed() {
  local p="$1" base base_sha mb range_id branch_expected branch_count
  local base_ids branch_ids touched
  L_STATE="?"
  L_METHOD="none"
  L_BASE=""
  L_REASON=""

  if ! base=$(resolve_base "$p"); then
    L_REASON="no-base-ref"
    return 0
  fi
  local base_err="$WORKDIR/base-resolve.err"
  if ! base_sha=$(git -C "$p" rev-parse --verify "$base^{commit}" 2>"$base_err"); then
    L_REASON="base-unresolvable:$base"
    return 0
  fi
  if [[ -s "$base_err" ]] && grep -qi 'ambiguous' "$base_err"; then
    L_REASON="base-ref-ambiguous:$base"
    return 0
  fi
  L_BASE="$base@${base_sha:0:12}"
  local mb_count
  mb=$(git -C "$p" merge-base --all "$base_sha" HEAD 2>/dev/null) || mb=""
  if [[ -z "$mb" ]]; then
    L_REASON="no-merge-base"
    return 0
  fi
  mb_count=$(printf '%s\n' "$mb" | grep -c .)
  if [[ "$mb_count" -ne 1 ]]; then
    L_REASON="ambiguous-merge-base-$mb_count-candidates"
    return 0
  fi

  local base_commits="$WORKDIR/base.range" base_pairs="$WORKDIR/base.pairs" base_expected base_count
  local pairs_src="${SHARED_BASE_PAIRS:-$WORKDIR/base-window.pairs}"
  base_ids="$WORKDIR/base.ids"
  if ! git -C "$p" rev-list --no-merges "$mb..$base_sha" >"$base_commits.raw" 2>/dev/null ||
    ! sort "$base_commits.raw" >"$base_commits"; then
    L_REASON="base-range-unreadable"
    return 0
  fi
  base_expected=$(wc -l <"$base_commits" | tr -d '[:space:]')
  if [[ -z "${SHARED_BASE_PAIRS:-}" ]]; then
    if ! extend_base_window "$p" "$base_commits"; then
      L_REASON="base-patchid-failed"
      return 0
    fi
  fi
  if ! awk 'FILENAME == ARGV[1] { want[$1] = 1; next } ($2 in want)' \
    "$base_commits" "$pairs_src" >"$base_pairs"; then
    L_REASON="base-patchid-failed"
    return 0
  fi
  cut -d' ' -f1 "$base_pairs" | sort >"$base_ids"
  cut -d' ' -f2 "$base_pairs" | sort >"$base_ids.commits"
  base_count=$(wc -l <"$base_ids" | tr -d '[:space:]')
  if [[ "$base_count" -ne "$base_expected" ]] &&
    ! only_empty_commits_unhashed "$p" "$mb..$base_sha" "$base_ids.commits"; then
    L_REASON="base-patchid-incomplete-$base_count-of-$base_expected-commits"
    return 0
  fi

  branch_ids="$WORKDIR/branch.ids"
  branch_expected=$(git -C "$p" rev-list --count --no-merges "$mb..HEAD" 2>/dev/null) || branch_expected=""
  if [[ -z "$branch_expected" ]]; then
    L_REASON="branch-range-unreadable"
    return 0
  fi
  if ! patch_ids "$p" "$mb..HEAD" "$branch_ids"; then
    L_REASON="branch-patchid-failed"
    return 0
  fi
  branch_count=$(wc -l <"$branch_ids" | tr -d '[:space:]')
  if [[ "$branch_count" -ne "$branch_expected" ]]; then
    L_REASON="patchid-set-incomplete-$branch_count-of-$branch_expected-commits"
    return 0
  fi

  if git -C "$p" diff "$mb..HEAD" >"$WORKDIR/rangediff" 2>/dev/null && [[ -s "$WORKDIR/rangediff" ]]; then
    range_id=$(git patch-id --verbatim <"$WORKDIR/rangediff" | cut -d' ' -f1)
    if [[ -n "$range_id" ]] && grep -Fxq "$range_id" "$base_ids"; then
      L_STATE="yes"
      L_METHOD="range-patchid"
      return 0
    fi
  fi

  if [[ "$branch_expected" -gt 0 ]]; then
    local unmatched="$WORKDIR/branch-not-on-base"
    if comm -23 "$branch_ids" "$base_ids" >"$unmatched" 2>/dev/null; then
      if [[ ! -s "$unmatched" ]]; then
        L_STATE="yes"
        L_METHOD="per-commit-patchid"
        return 0
      fi
    else
      L_REASON="patchid-set-comparison-failed"
      return 0
    fi
  fi

  touched="$WORKDIR/touched"
  if ! git -C "$p" diff --name-only --no-renames -z "$mb..HEAD" >"$touched" 2>/dev/null; then
    L_REASON="touched-paths-unreadable"
    return 0
  fi
  if [[ ! -s "$touched" ]]; then
    L_REASON="branch-adds-no-content"
    return 0
  fi

  local -a specs=()
  local pth
  while IFS= read -r -d '' pth; do specs+=(":(literal)$pth"); done <"$touched"
  if [[ ${#specs[@]} -eq 0 ]]; then
    L_REASON="touched-paths-unparsable"
    return 0
  fi

  local i rc differs=0
  local -a chunk=()
  for ((i = 0; i < ${#specs[@]}; i += 200)); do
    chunk=("${specs[@]:i:200}")
    git -C "$p" diff --quiet --no-renames "$base_sha..HEAD" -- "${chunk[@]}" 2>/dev/null
    rc=$?
    if [[ "$rc" -eq 1 ]]; then
      differs=1
      break
    fi
    if [[ "$rc" -ne 0 ]]; then
      L_REASON="two-dot-unreadable"
      return 0
    fi
  done
  if [[ "$differs" -eq 0 ]]; then
    L_STATE="yes"
    L_METHOD="two-dot-empty"
    return 0
  fi
  L_STATE="no"
  L_METHOD="two-dot"
  L_REASON="head-differs-from-base-on-${#specs[@]}-touched-path(s)"
}

GH_CALLS=0
RATE_LIMITED="no"
MP_KEYS=()
MP_ERRS=()
MP_FILE=""
MP_ERR=""

# shellcheck disable=SC2016 # GraphQL variables, not shell expansions
MERGED_PR_QUERY='query($owner: String!, $name: String!, $base: String!, $first: Int!, $after: String) {
  repository(owner: $owner, name: $name) {
    pullRequests(states: MERGED, baseRefName: $base, first: $first, after: $after,
      orderBy: {field: UPDATED_AT, direction: DESC}) {
      pageInfo { hasNextPage endCursor }
      nodes { headRefName headRefOid baseRefName commits(first: 100) { nodes { commit { oid } } } }
    }
  }
}'
# shellcheck disable=SC2016 # GraphQL variables, not shell expansions
MERGED_PR_BRANCH_QUERY='query($owner: String!, $name: String!, $base: String!, $head: String!) {
  repository(owner: $owner, name: $name) {
    pullRequests(states: MERGED, baseRefName: $base, headRefName: $head, first: 20,
      orderBy: {field: UPDATED_AT, direction: DESC}) {
      pageInfo { hasNextPage endCursor }
      nodes { headRefName headRefOid baseRefName commits(first: 100) { nodes { commit { oid } } } }
    }
  }
}'
MERGED_PR_JQ='.data.repository.pullRequests
  | (.nodes[] | "pr " + .headRefName + " " + .baseRefName, "head " + .headRefOid,
      (.commits.nodes[] | "commit " + .commit.oid)),
    "page " + (.pageInfo.hasNextPage | tostring) + " " + (.pageInfo.endCursor // "")'

merged_pr_listing() {
  local p="$1" base_name="$2" repo key i err page got=0 n first more cursor
  local -a after=()
  MP_FILE=""
  MP_ERR=""
  repo=$(cd "$p" 2>/dev/null && common=$(git rev-parse --git-common-dir 2>/dev/null) &&
    CDPATH='' cd -- "$common" 2>/dev/null && pwd -P) || repo=""
  key="${repo:-$p}|$base_name"
  for ((i = 0; i < ${#MP_KEYS[@]}; i++)); do
    if [[ "${MP_KEYS[$i]}" == "$key" ]]; then
      MP_FILE="$WORKDIR/merged-prs.$i"
      MP_ERR="${MP_ERRS[$i]}"
      [[ -z "$MP_ERR" ]]
      return
    fi
  done
  i=${#MP_KEYS[@]}
  MP_FILE="$WORKDIR/merged-prs.$i"
  page="$MP_FILE.page"
  : >"$MP_FILE"
  while :; do
    first=$((MERGED_PR_LIMIT - got))
    ((first > 100)) && first=100
    GH_CALLS=$((GH_CALLS + 1))
    if ! (cd "$p" && gh api graphql -f query="$MERGED_PR_QUERY" -F owner='{owner}' -F name='{repo}' \
      -f base="$base_name" -F first="$first" ${after[@]+"${after[@]}"} --jq "$MERGED_PR_JQ") >"$page" 2>"$MP_FILE.err"; then
      err=$(head -n 1 "$MP_FILE.err" | tr '\t;' '  ' | cut -c1-120)
      MP_ERR="gh-pr-list${err:+ ($err)}"
      if grep -qi 'rate limit' "$MP_FILE.err" 2>/dev/null; then
        RATE_LIMITED="yes"
      fi
      : >"$MP_FILE"
      break
    fi
    grep -v '^page ' "$page" >>"$MP_FILE"
    n=$(grep -c '^pr ' "$page")
    got=$((got + n))
    more=$(sed -n 's/^page //p' "$page")
    cursor="${more#* }"
    [[ "${more%% *}" == "true" && -n "$cursor" && "$n" -gt 0 && "$got" -lt "$MERGED_PR_LIMIT" ]] || break
    after=(-f after="$cursor")
  done
  MP_KEYS+=("$key")
  MP_ERRS+=("$MP_ERR")
  [[ -z "$MP_ERR" ]]
}

merged_pr_branch_lookup() {
  local p="$1" base_name="$2" branch="$3" out="$4" err
  GH_CALLS=$((GH_CALLS + 1))
  if ! (cd "$p" && gh api graphql -f query="$MERGED_PR_BRANCH_QUERY" -F owner='{owner}' -F name='{repo}' \
    -f base="$base_name" -f head="$branch" --jq "$MERGED_PR_JQ") >"$out.page" 2>"$out.err"; then
    err=$(head -n 1 "$out.err" | tr '\t;' '  ' | cut -c1-120)
    MP_ERR="gh-pr-branch${err:+ ($err)}"
    if grep -qi 'rate limit' "$out.err" 2>/dev/null; then
      RATE_LIMITED="yes"
    fi
    return 1
  fi
  grep -v '^page ' "$out.page" >"$out"
  return 0
}

add_reason() { L_REASON="${L_REASON:+$L_REASON; }$1"; }

read_pr_rows() {
  local kind val in_base=false
  while read -r kind val; do
    case "$kind" in
      pr)
        in_base=false
        if [[ "$val" == "$base_name" ]]; then in_base=true; fi
        ;;
      head) [[ "$in_base" == "true" ]] && pr_heads+=("$val") ;;
      commit) [[ "$in_base" == "true" ]] && printf '%s\n' "$val" >>"$commits_file" ;;
      *) ;;
    esac
  done <"$1"
}

filter_branch_rows() {
  awk -v b="$2" '$1 == "pr" { keep = ($2 "" == b ""); if (keep) print "pr " $3; next } keep' "$1"
}

merged_pr_proof() {
  local p="$1" branch="$2" out="$WORKDIR/merged-pr.out" head_oid unpushed_list sha
  local -a pr_heads=()
  local commits_file="$WORKDIR/merged-pr.commits"
  : >"$commits_file"
  if ! gh_present; then
    add_reason "merged-pr-read-failed:gh-not-found"
    return 1
  fi
  local base_name="${L_BASE%@*}"
  base_name="${base_name#*/}"
  if [[ -z "$L_BASE" || -z "$base_name" ]]; then
    add_reason "merged-pr-read-failed:no-resolved-base"
    return 1
  fi
  if ! merged_pr_listing "$p" "$base_name"; then
    add_reason "merged-pr-read-failed:$MP_ERR"
    return 1
  fi
  if ! filter_branch_rows "$MP_FILE" "$branch" >"$out"; then
    add_reason "merged-pr-read-failed:branch-filter"
    return 1
  fi
  read_pr_rows "$out"
  if [[ ${#pr_heads[@]} -eq 0 && "$(grep -c '^pr ' "$MP_FILE")" -ge "$MERGED_PR_LIMIT" ]]; then
    if ! merged_pr_branch_lookup "$p" "$base_name" "$branch" "$WORKDIR/merged-pr.branch"; then
      add_reason "merged-pr-read-failed:$MP_ERR"
      return 1
    fi
    if ! filter_branch_rows "$WORKDIR/merged-pr.branch" "$branch" >"$out"; then
      add_reason "merged-pr-read-failed:branch-filter"
      return 1
    fi
    read_pr_rows "$out"
  fi
  if [[ ${#pr_heads[@]} -eq 0 ]]; then
    add_reason "no-merged-pr-into-$base_name-for-branch"
    return 1
  fi

  for head_oid in "${pr_heads[@]}"; do
    if git -C "$p" merge-base --is-ancestor HEAD "$head_oid" 2>/dev/null; then
      L_STATE="yes"
      L_METHOD="merged-pr-head"
      L_REASON="head-is-ancestor-of-merged-pr-head"
      return 0
    fi
  done

  if ! unpushed_list=$(git -C "$p" rev-list HEAD --not --remotes 2>/dev/null) || [[ -z "$unpushed_list" ]]; then
    add_reason "merged-pr-read-failed:local-commit-list"
    return 1
  fi
  while read -r sha; do
    [[ -z "$sha" ]] && continue
    if ! grep -Fxq "$sha" "$commits_file"; then
      add_reason "local-commits-not-all-in-merged-pr"
      return 1
    fi
  done <<<"$unpushed_list"
  L_STATE="yes"
  L_METHOD="merged-pr-commits"
  L_REASON="every-unpushed-commit-in-merged-pr"
  return 0
}

WORKDIR=""
cleanup() { [[ -n "$WORKDIR" ]] && rm -rf "$WORKDIR"; }

T_PATH=()
T_BRANCH=()
T_HEAD=()

collect_targets() {
  local path
  if [[ ${#EXPLICIT_TARGETS[@]} -gt 0 ]]; then
    for path in "${EXPLICIT_TARGETS[@]}"; do
      T_PATH+=("$path")
      T_BRANCH+=("")
      T_HEAD+=("")
    done
    return 0
  fi
  git -C "$REPO_DIR" rev-parse --git-dir >/dev/null 2>&1 ||
    die "not a git repository: $REPO_DIR" 4

  local porcelain="$WORKDIR/worktree-list"
  if ! git -C "$REPO_DIR" worktree list --porcelain -z >"$porcelain" 2>/dev/null; then
    die "git worktree list failed in $REPO_DIR ($(worktree_list_z_floor_note)) — refusing to report a partial inventory" 4
  fi

  worktree_facts_parse_z "$porcelain"
  local i
  if [[ ${#WT_FACT_PATH[@]} -gt 0 ]]; then
    for i in "${!WT_FACT_PATH[@]}"; do
      T_PATH+=("${WT_FACT_PATH[$i]}")
      T_BRANCH+=("${WT_FACT_BRANCH[$i]}")
      T_HEAD+=("${WT_FACT_HEAD[$i]}")
    done
  fi
}

assert_row_count() {
  local expected="$1" actual="$2"
  if [[ "$expected" -ne "$actual" ]]; then
    printf '%s: row-count assertion failed — enumerated %s worktree(s), emitted %s row(s)\n' \
      "$PROG" "$expected" "$actual" >&2
    return 5
  fi
  return 0
}

[[ -n "${LANDED_WORK_LIB:-}" ]] && return 0

WORKDIR=$(mktemp -d "${TMPDIR:-/tmp}/landed-work.XXXXXX") || die "cannot create work directory" 4
trap cleanup EXIT

collect_targets
[[ ${#T_PATH[@]} -gt 0 ]] || die "no worktree found for the given scope" 3

R_UNPUSHED=()
R_LANDED=()
R_METHOD=()
R_BASE=()
R_INPROGRESS=()
R_STAGED=()
R_UNSTAGED=()
R_CONFLICTED=()
R_UNTRACKED=()
R_REASON=()
R_NOTGIT=()
R_BARE=()

merged_ref() {
  local name="$1"
  [[ -n "$MERGED_REFS_FILE" && -n "$name" && "$name" != "(detached)" ]] || return 1
  grep -Fxq "$name" "$MERGED_REFS_FILE"
}

push_counts() {
  R_STAGED+=("$1")
  R_UNSTAGED+=("$2")
  R_CONFLICTED+=("$3")
  R_UNTRACKED+=("$4")
}

# shellcheck disable=SC2329 # invoked by parallel phase workers
write_kv() {
  local out="$1"
  shift
  : >"$out"
  while (($# >= 2)); do
    printf '%s=%q\n' "$1" "$2" >>"$out"
    shift 2
  done
}

run_bounded_jobs() {
  local max_jobs="$1" active=0 idx
  shift
  local fn="$1"
  shift
  if ((max_jobs <= 1 || $# <= 1)); then
    for idx in "$@"; do
      "$fn" "$idx"
    done
    return 0
  fi
  for idx in "$@"; do
    { "$fn" "$idx" || true; } &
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

# shellcheck disable=SC2329 # invoked indirectly via run_bounded_jobs
phase1_worker() {
  local idx="$1" p="${T_PATH[$1]}" wdir="$WORKDIR/w.$1"
  local reason="" unpushed="" head="${T_HEAD[$1]}" branch="${T_BRANCH[$1]}"
  local landed="" method="none" base_col="" inprog="none"
  local staged="0" unstaged="0" conflicted="0" untracked="0"
  local notgit="no" bare="no" need_p2="no" base_ref="" base_sha="" mb="" repo_common=""
  mkdir -p "$wdir"
  local WORKDIR="$wdir"
  if [[ ! -d "$p" ]]; then
    reason="path-absent"
  elif ! is_worktree_root "$p"; then
    reason="not-a-worktree-root; probing it with git -C reports the containing repository"
  fi
  if [[ -n "$reason" ]]; then
    write_kv "$wdir/p1.env" notgit yes bare no unpushed "?" landed "?" method none base "" \
      inprog "?" staged "?" unstaged "?" conflicted "?" untracked "?" head "$head" branch "$branch" \
      reason "$reason" need_p2 no base_ref "" base_sha "" mb "" repo_common ""
    return 0
  fi
  if [[ "$(git -C "$p" rev-parse --is-bare-repository 2>/dev/null)" == "true" ]]; then
    write_kv "$wdir/p1.env" notgit no bare yes unpushed "n/a" landed "n/a" method none base "" \
      inprog none staged 0 unstaged 0 conflicted 0 untracked 0 head "$head" branch "(bare)" \
      reason "bare-repository; holds no working tree to strand" need_p2 no base_ref "" base_sha "" mb "" repo_common ""
    return 0
  fi
  unpushed=$(git -C "$p" rev-list --count HEAD --not --remotes 2>/dev/null) || unpushed=""
  unpushed="${unpushed:-?}"
  if [[ -z "$head" ]]; then
    head=$(git -C "$p" rev-parse HEAD 2>/dev/null || printf '')
  fi
  if [[ -z "$branch" ]]; then
    if branch=$(git -C "$p" symbolic-ref --quiet --short HEAD 2>/dev/null); then
      :
    else
      branch="(detached)"
    fi
  fi
  if [[ "$unpushed" == "0" ]]; then
    local base_err="$wdir/base-resolve.err"
    if base_ref=$(resolve_base "$p") &&
      base_sha=$(git -C "$p" rev-parse --verify "$base_ref^{commit}" 2>"$base_err") &&
      ! { [[ -s "$base_err" ]] && grep -qi 'ambiguous' "$base_err"; } &&
      git -C "$p" merge-base --is-ancestor HEAD "$base_sha" 2>/dev/null; then
      landed="yes"
      method="ancestor"
      base_col="$base_ref@${base_sha:0:12}"
      reason="nothing-unpushed; head-is-ancestor-of-base"
    else
      landed="n/a"
      method="none"
      base_col=""
      reason="nothing-unpushed"
    fi
  else
    need_p2="yes"
    local base_err="$wdir/base-resolve.err"
    if base_ref=$(resolve_base "$p") &&
      base_sha=$(git -C "$p" rev-parse --verify "$base_ref^{commit}" 2>"$base_err") &&
      ! { [[ -s "$base_err" ]] && grep -qi 'ambiguous' "$base_err"; }; then
      mb=$(git -C "$p" merge-base --all "$base_sha" HEAD 2>/dev/null) || mb=""
      if [[ -n "$mb" && "$(printf '%s\n' "$mb" | grep -c .)" -eq 1 ]]; then
        repo_common=$(cd "$p" 2>/dev/null && c=$(git rev-parse --git-common-dir 2>/dev/null) &&
          CDPATH='' cd -- "$c" 2>/dev/null && pwd -P) || repo_common=""
        git -C "$p" rev-list --no-merges "$mb..$base_sha" 2>/dev/null >"$wdir/need-base.commits" || : >"$wdir/need-base.commits"
      else
        mb=""
      fi
    else
      base_ref=""
      base_sha=""
    fi
  fi
  inprog=$(inprogress_of "$p")
  if status_counts "$p"; then
    staged="$S_STAGED"
    unstaged="$S_UNSTAGED"
    conflicted="$S_CONFLICTED"
    untracked="$S_UNTRACKED"
  else
    staged="?"
    unstaged="?"
    conflicted="?"
    untracked="?"
    reason="${reason:+$reason; }status-unreadable: the working tree was not inspected"
  fi
  if [[ "$inprog" != "none" ]]; then
    reason="${reason:+$reason; }$inprog-in-progress: the operation's transient state (staged result recomputable from base, sequencer position) dies with the directory"
  fi
  write_kv "$wdir/p1.env" notgit "$notgit" bare "$bare" unpushed "$unpushed" landed "$landed" \
    method "$method" base "$base_col" inprog "$inprog" staged "$staged" unstaged "$unstaged" \
    conflicted "$conflicted" untracked "$untracked" head "$head" branch "$branch" \
    reason "$reason" need_p2 "$need_p2" base_ref "$base_ref" base_sha "$base_sha" \
    mb "$mb" repo_common "$repo_common"
}

# shellcheck disable=SC2329 # invoked indirectly via run_bounded_jobs
phase2_worker() {
  local idx="$1" p="${T_PATH[$1]}" wdir="$WORKDIR/w.$1"
  local SHARED_BASE_PAIRS="${P2_PAIRS[$1]:-}"
  local WORKDIR="$wdir"
  classify_landed "$p"
  write_kv "$wdir/p2.env" landed "$L_STATE" method "$L_METHOD" base "$L_BASE" l_reason "$L_REASON"
}

ALL_IDXS=()
for ((idx = 0; idx < ${#T_PATH[@]}; idx++)); do
  ALL_IDXS+=("$idx")
done
run_bounded_jobs "$JOBS" phase1_worker "${ALL_IDXS[@]}"

P2_IDXS=()
declare -A REPO_NEED_FILES=() REPO_SAMPLE_WT=() REPO_PAIRS_FILE=() P2_PAIRS=()
P1_EXTRA_REASON=()
for ((idx = 0; idx < ${#T_PATH[@]}; idx++)); do
  notgit="" bare="" unpushed="" landed="" method="" base="" inprog="" staged="" unstaged="" conflicted="" untracked=""
  head="" branch="" reason="" need_p2="" base_ref="" base_sha="" mb="" repo_common=""
  # shellcheck disable=SC1090
  if [[ -s "$WORKDIR/w.$idx/p1.env" ]] && source "$WORKDIR/w.$idx/p1.env" 2>/dev/null; then
    :
  else
    notgit="no"
    bare="no"
    unpushed="?"
    landed="?"
    method="worker-result-missing"
    base="-"
    inprog="none"
    staged="?"
    unstaged="?"
    conflicted="?"
    untracked="?"
    head="${T_HEAD[$idx]:-}"
    branch="${T_BRANCH[$idx]:-}"
    reason="worker-result-missing"
    need_p2="no"
  fi
  R_NOTGIT+=("$notgit")
  R_BARE+=("$bare")
  R_UNPUSHED+=("$unpushed")
  R_LANDED+=("$landed")
  R_METHOD+=("$method")
  R_BASE+=("$base")
  R_INPROGRESS+=("$inprog")
  push_counts "$staged" "$unstaged" "$conflicted" "$untracked"
  T_HEAD[idx]="$head"
  T_BRANCH[idx]="$branch"
  R_REASON+=("$reason")
  P1_EXTRA_REASON+=("$reason")
  if [[ "$need_p2" == "yes" ]]; then
    P2_IDXS+=("$idx")
    if [[ -n "$repo_common" && -s "$WORKDIR/w.$idx/need-base.commits" ]]; then
      if [[ -z "${REPO_NEED_FILES[$repo_common]+x}" ]]; then
        rid="${#REPO_NEED_FILES[@]}"
        REPO_NEED_FILES["$repo_common"]="$WORKDIR/repo-need.$rid"
        REPO_SAMPLE_WT["$repo_common"]="${T_PATH[$idx]}"
        REPO_PAIRS_FILE["$repo_common"]="$WORKDIR/repo-win.$rid/base-window.pairs"
        mkdir -p "$WORKDIR/repo-win.$rid"
        : >"${REPO_NEED_FILES[$repo_common]}"
      fi
      cat "$WORKDIR/w.$idx/need-base.commits" >>"${REPO_NEED_FILES[$repo_common]}"
      P2_PAIRS["$idx"]="${REPO_PAIRS_FILE[$repo_common]}"
    fi
  fi
done

for rkey in "${!REPO_NEED_FILES[@]}"; do
  need_raw="${REPO_NEED_FILES[$rkey]}"
  need_sorted="$need_raw.sorted"
  sort -u "$need_raw" >"$need_sorted"
  win_dir="${REPO_PAIRS_FILE[$rkey]%/*}"
  if ! (WORKDIR="$win_dir" extend_base_window "${REPO_SAMPLE_WT[$rkey]}" "$need_sorted"); then
    for idx in "${P2_IDXS[@]}"; do
      [[ "${P2_PAIRS[$idx]:-}" == "${REPO_PAIRS_FILE[$rkey]}" ]] && P2_PAIRS["$idx"]=""
    done
  fi
done

if ((${#P2_IDXS[@]} > 0)); then
  run_bounded_jobs "$JOBS" phase2_worker "${P2_IDXS[@]}"
  for idx in "${P2_IDXS[@]}"; do
    landed="" method="" base="" l_reason=""
    # shellcheck disable=SC1090
    if [[ -s "$WORKDIR/w.$idx/p2.env" ]] && source "$WORKDIR/w.$idx/p2.env" 2>/dev/null; then
      L_STATE="$landed"
      L_METHOD="$method"
      L_BASE="$base"
      L_REASON="$l_reason"
    else
      L_STATE="?"
      L_METHOD="worker-result-missing"
      L_BASE="-"
      L_REASON="worker-result-missing"
    fi
    if [[ "$USE_PR_PROOF" == "true" && "$L_STATE" != "yes" && "${T_BRANCH[$idx]}" != "(detached)" ]]; then
      merged_pr_proof "${T_PATH[$idx]}" "${T_BRANCH[$idx]}" || true
    fi
    R_LANDED[idx]="$L_STATE"
    R_METHOD[idx]="$L_METHOD"
    R_BASE[idx]="$L_BASE"
    extra="${P1_EXTRA_REASON[$idx]}"
    if [[ -n "$L_REASON" && -n "$extra" ]]; then
      R_REASON[idx]="$L_REASON; $extra"
    elif [[ -n "$L_REASON" ]]; then
      R_REASON[idx]="$L_REASON"
    else
      R_REASON[idx]="$extra"
    fi
  done
fi

if [[ "$USE_PR_PROOF" == "true" ]]; then
  printf '%s: merged-pr-proof made %s gh call(s)\n' "$PROG" "$GH_CALLS" >&2
fi
if [[ -n "$STATS_FILE" ]]; then
  printf 'gh_calls=%s\nrate_limited=%s\n' "$GH_CALLS" "$RATE_LIMITED" >"$STATS_FILE" ||
    die "cannot write --stats-file: $STATS_FILE" 4
fi

assert_row_count "${#T_PATH[@]}" "${#R_LANDED[@]}" || exit 5

PEERS=()
for ((idx = 0; idx < ${#T_PATH[@]}; idx++)); do
  PEERS+=("")
done
if [[ "$DO_PEERS" == "true" ]]; then
  stranded_idxs=()
  for ((idx = 0; idx < ${#T_PATH[@]}; idx++)); do
    if [[ "${R_NOTGIT[$idx]}" != "yes" && -n "${T_HEAD[$idx]}" && ("${R_LANDED[$idx]}" == "no" || "${R_LANDED[$idx]}" == "?") ]]; then
      stranded_idxs+=("$idx")
    fi
  done
  if ((${#stranded_idxs[@]} * ${#T_PATH[@]} <= 2500)); then
    for idx in "${stranded_idxs[@]}"; do
      for ((jdx = 0; jdx < ${#T_PATH[@]}; jdx++)); do
        if [[ $jdx -eq $idx || "${R_NOTGIT[$jdx]}" == "yes" || -z "${T_HEAD[$jdx]}" ]]; then
          continue
        fi
        if [[ "${T_HEAD[$idx]}" == "${T_HEAD[$jdx]}" ]] ||
          git -C "${T_PATH[$idx]}" merge-base --is-ancestor "${T_HEAD[$idx]}" "${T_HEAD[$jdx]}" 2>/dev/null; then
          PEERS[idx]="${PEERS[$idx]:+${PEERS[$idx]},}${T_PATH[$jdx]}"
        fi
      done
    done
  else
    printf '%s: peer detection skipped — %s stranded x %s targets exceeds ancestry budget\n' \
      "$PROG" "${#stranded_idxs[@]}" "${#T_PATH[@]}" >&2
  fi
fi

printf 'path\tbranch\thead\tunpushed\tlanded\tmethod\tbase\tinprogress\tstaged\tunstaged\tconflicted\tuntracked\tpeers\trisk\treason\n'

emitted=0
for ((idx = 0; idx < ${#T_PATH[@]}; idx++)); do
  reason="${R_REASON[$idx]}"
  if [[ "${R_NOTGIT[$idx]}" == "yes" ]]; then
    risk="notgit"
  elif [[ "${R_BARE[$idx]}" == "yes" ]]; then
    risk="bare"
  elif [[ "${R_LANDED[$idx]}" == "no" ]] && merged_ref "${T_BRANCH[$idx]}"; then
    risk="superseded"
  elif [[ "${R_LANDED[$idx]}" == "no" ]]; then
    risk="STRANDED"
  elif [[ "${R_LANDED[$idx]}" == "?" || "${R_UNPUSHED[$idx]}" == "?" || "${R_STAGED[$idx]}" == "?" || "${R_UNSTAGED[$idx]}" == "?" || "${R_CONFLICTED[$idx]}" == "?" || "${R_UNTRACKED[$idx]}" == "?" ]]; then
    risk="UNKNOWN"
  elif [[ "${R_INPROGRESS[$idx]}" != "none" ]]; then
    risk="in-progress"
  elif [[ "${R_CONFLICTED[$idx]}" != "0" || "${R_UNSTAGED[$idx]}" != "0" || "${R_STAGED[$idx]}" != "0" || "${R_UNTRACKED[$idx]}" != "0" ]]; then
    risk="dirty"
  elif [[ "${R_LANDED[$idx]}" == "yes" ]]; then
    risk="landed"
  else
    risk="ok"
  fi
  head_col="${T_HEAD[$idx]:0:12}"
  worktree_fact_row \
    "${T_PATH[$idx]}" "${T_BRANCH[$idx]}" "$head_col" "${R_UNPUSHED[$idx]}" \
    "${R_LANDED[$idx]}" "${R_METHOD[$idx]}" "${R_BASE[$idx]}" "${R_INPROGRESS[$idx]}" \
    "${R_STAGED[$idx]}" "${R_UNSTAGED[$idx]}" "${R_CONFLICTED[$idx]}" "${R_UNTRACKED[$idx]}" \
    "${PEERS[$idx]}" "$risk" "$reason"
  emitted=$((emitted + 1))
done

assert_row_count "${#T_PATH[@]}" "$emitted" || exit 5
exit 0
