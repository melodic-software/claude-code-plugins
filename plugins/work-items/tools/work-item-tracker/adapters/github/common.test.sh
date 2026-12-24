#!/usr/bin/env bash
# test-scope: docs/conventions/work-items.yaml
# shellcheck disable=SC2154  # false-positive: FAILED/CASE_NUM initialized by the sourced lib
set -uo pipefail
unset RUNNER_TEMP GITHUB_ACTIONS "${!GHX_@}"

TMP_ROOT="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP_ROOT"' EXIT

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../tests/lib.sh"
# shellcheck source=common.sh
source "$SCRIPT_DIR/common.sh"

for fn in gh_write wit_run_gh wit_resolve_repo wit_emit_item wit_lease_json \
  wit_lease_is_live wit_list_lease_comments wit_help_if_requested wit_map_gh_error; do
  assert_succeeds "common.sh exposes $fn" "declared" "missing" declare -F "$fn"
done

assert_eq "lease marker constant" "<!-- work-item-lease v1 " "$WIT_LEASE_MARKER"

assert_eq "404 → not-found (5)" "5" "$(wit_map_gh_error 'HTTP 404 Not Found')"
assert_eq "rate limit → unavailable (8)" "8" "$(wit_map_gh_error 'API rate limit exceeded')"

PAUSE_DEFAULT="$(
  # shellcheck disable=SC2329  # false-positive: invoked indirectly by wit_write_pause
  sleep() { printf '%s\n' "$*"; }
  unset WIT_WRITE_SPACING_S
  wit_write_pause
)"
assert_eq "wit_write_pause defaults to 1s spacing when WIT_WRITE_SPACING_S is unset" "1" "$PAUSE_DEFAULT"
PAUSE_ZERO="$(
  # shellcheck disable=SC2329  # false-positive: invoked indirectly by wit_write_pause
  sleep() { printf '%s\n' "$*"; }
  WIT_WRITE_SPACING_S=0 wit_write_pause
)"
assert_eq "wit_write_pause honors WIT_WRITE_SPACING_S=0 override" "0" "$PAUSE_ZERO"

CONSUMER_ROOT="$(mktemp -d "$TMP_ROOT/d.XXXXXX")" || exit 2
mkdir -p "$CONSUMER_ROOT/tools/github-auth"
CONSUMER_WRAPPER="$CONSUMER_ROOT/tools/github-auth/gh-bot.sh"
: >"$CONSUMER_WRAPPER"
EMPTY_ROOT="$(mktemp -d "$TMP_ROOT/d.XXXXXX")" || exit 2
BUNDLED="${WIT_GH_ADAPTER_DIR%/*/*/*}/github-auth/gh-bot.sh"

RESOLVED="$(CLAUDE_PROJECT_DIR="$CONSUMER_ROOT" wit_gh_resolve_bot_wrapper)"
if [[ "$RESOLVED" -ef "$CONSUMER_WRAPPER" ]]; then
  pass "resolves consumer-local wrapper first when present"
else
  fail "resolves consumer-local wrapper first when present" "$CONSUMER_WRAPPER" "$RESOLVED"
fi

RESOLVED_EMPTY_PROJECT="$(CLAUDE_PROJECT_DIR="$EMPTY_ROOT" wit_gh_resolve_bot_wrapper)"
assert_eq "falls back to bundled path when consumer has none" "$BUNDLED" "$RESOLVED_EMPTY_PROJECT"

RESOLVED_UNSET="$(
  unset CLAUDE_PROJECT_DIR
  wit_gh_resolve_bot_wrapper
)"
assert_eq "falls back to bundled path when CLAUDE_PROJECT_DIR unset" "$BUNDLED" "$RESOLVED_UNSET"

rm -rf "$CONSUMER_ROOT" "$EMPTY_ROOT"

if command -v jq >/dev/null 2>&1; then
  EMIT_STUB="$(mktemp -d "$TMP_ROOT/d.XXXXXX")" || exit 2
  cat >"$EMIT_STUB/gh" <<'EOF'
#!/usr/bin/env bash
if [[ "$1" == "--version" ]]; then
  printf 'gh version %s (test)\n' "${GH_STUB_VERSION:-2.45.0}"
  exit 0
fi
printf '%s\n' "$*" >>"${GH_STUB_DIR:?}/calls.log"
case "$1" in
issue)
  if [[ "${GH_STUB_VERSION:-2.45.0}" == 2.94.0 && -z "${GH_STUB_REFUSE:-}" ]]; then
    printf '{"number":1,"title":"t","state":"OPEN","assignees":[],"labels":[],"url":"https://github.com/o/r/issues/1","milestone":{"number":1,"title":"After zero"}}\n'
    exit 0
  fi
  printf 'HTTP 403: GitHub GraphQL is not available from Claude Code sessions\n' >&2
  exit 1
  ;;
repo)
  if [[ "$2 $3" == "set-default --view" ]]; then
    printf 'No default remote repository has been set for this directory.\n' >&2
    exit 0
  fi
  printf 'HTTP 403: GitHub GraphQL is not available from Claude Code sessions\n' >&2
  exit 1
  ;;
api)
  case "$*" in
  *"--jq .permissions.push") [[ "$2" == repos/up/r ]] && echo false || echo true ;;
  *"repos/{owner}/{repo}"*) printf 'o/r\n' ;;
  *"--jq .full_name") printf "%s\n" "${2#repos/}" | sed 's#^o/r-old$#o/r#' ;;
  "api repos/me/r --jq"*) printf 'up/r\n' ;;
  "api repos/up/r --jq"* | "api repos/a/r --jq"* | "api repos/b/r --jq"*) ;;
  *) printf '{"number":1,"title":"t","state":"open","assignees":[{"login":"u"}],"labels":[{"name":"a"}],"type":null,"html_url":"https://github.com/o/r/issues/1","created_at":"2026-03-01T10:00:00Z","milestone":{"number":1,"title":"After zero"}}\n' ;;
  esac
  exit 0
  ;;
esac
exit 90
EOF
  chmod +x "$EMIT_STUB/gh"

  : >"$EMIT_STUB/calls.log"
  OUT="$(GH_STUB_DIR="$EMIT_STUB" GH_STUB_VERSION=2.45.0 PATH="$EMIT_STUB:$PATH" wit_emit_item o r 1)"
  rc=$?
  assert_eq "wit_emit_item on gh 2.45 → exit 0" "0" "$rc"
  assert_eq "wit_emit_item on gh 2.45 → id" "github:o/r#1" "$(jq -r '.id' <<<"$OUT")"
  assert_eq "wit_emit_item on gh 2.45 → state" "open" "$(jq -r '.state' <<<"$OUT")"
  assert_eq "wit_emit_item on gh 2.45 → assignees" '["u"]' "$(jq -c '.assignees' <<<"$OUT")"
  assert_eq "wit_emit_item on gh 2.45 → labels" '["a"]' "$(jq -c '.labels' <<<"$OUT")"
  assert_eq "wit_emit_item on gh 2.45 → type null" "null" "$(jq -r '.type' <<<"$OUT")"
  assert_eq "wit_emit_item on gh 2.45 → url from html_url" "https://github.com/o/r/issues/1" \
    "$(jq -r '.url' <<<"$OUT")"
  assert_eq "wit_emit_item on gh 2.45 → parent_id null" "null" "$(jq -r '.parent_id' <<<"$OUT")"
  assert_eq "wit_emit_item on gh 2.45 → blocked_by_count 0" "0" "$(jq -r '.blocked_by_count' <<<"$OUT")"
  assert_eq "wit_emit_item on gh 2.45 → created_at from created_at" "2026-03-01T10:00:00Z" \
    "$(jq -r '.created_at' <<<"$OUT")"
  assert_eq "wit_emit_item on gh 2.45 → milestone from its title" "After zero" "$(jq -r '.milestone' <<<"$OUT")"
  assert_contains "wit_emit_item on gh 2.45 reads over REST" "$(<"$EMIT_STUB/calls.log")" \
    "api repos/o/r/issues/1"
  assert_not_contains "wit_emit_item on gh 2.45 skips issue view" "$(<"$EMIT_STUB/calls.log")" "issue view"

  PR_STUB="$(mktemp -d "$TMP_ROOT/d.XXXXXX")" || exit 2
  cat >"$PR_STUB/gh" <<'EOF'
#!/usr/bin/env bash
[[ "$1" == "--version" ]] && { echo "gh version 2.45.0 (test)"; exit 0; }
echo '{"number":2,"pull_request":{}}'
EOF
  chmod +x "$PR_STUB/gh"
  (PATH="$PR_STUB:$PATH" wit_emit_item o r 2 >/dev/null 2>&1)
  assert_eq "wit_emit_item on gh 2.45 rejects a pull request with not found" "5" "$?"
  rm -rf "$PR_STUB"

  : >"$EMIT_STUB/calls.log"
  OUT="$(GH_STUB_DIR="$EMIT_STUB" GH_STUB_VERSION=2.94.0 PATH="$EMIT_STUB:$PATH" wit_emit_item o r 1)"
  CALLS="$(<"$EMIT_STUB/calls.log")"
  assert_eq "wit_emit_item on gh 2.94 → milestone from its title" "After zero" "$(jq -r '.milestone' <<<"$OUT")"
  assert_contains "wit_emit_item on gh 2.94 requests milestone" "$CALLS" "milestone"
  assert_contains "wit_emit_item on gh 2.94 requests blockedBy" "$CALLS" "blockedBy"
  assert_contains "wit_emit_item on gh 2.94 requests parent" "$CALLS" "parent"
  assert_contains "wit_emit_item on gh 2.94 requests issueType" "$CALLS" "issueType"
  assert_contains "wit_emit_item on gh 2.94 requests createdAt" "$CALLS" "createdAt"

  : >"$EMIT_STUB/calls.log"
  OUT="$(CLAUDE_CODE_REMOTE=true GH_STUB_DIR="$EMIT_STUB" GH_STUB_VERSION=2.94.0 PATH="$EMIT_STUB:$PATH" wit_emit_item o r 1)"
  assert_eq "wit_emit_item on gh 2.94 in a remote session → id" "github:o/r#1" "$(jq -r '.id' <<<"$OUT")"
  assert_not_contains "wit_emit_item on gh 2.94 in a remote session skips issue view" \
    "$(<"$EMIT_STUB/calls.log")" "issue view"

  : >"$EMIT_STUB/calls.log"
  OUT="$(GH_STUB_REFUSE=1 GH_STUB_DIR="$EMIT_STUB" GH_STUB_VERSION=2.94.0 PATH="$EMIT_STUB:$PATH" wit_emit_item o r 1)"
  assert_eq "wit_emit_item on a refused gh 2.94 read falls back → id" "github:o/r#1" "$(jq -r '.id' <<<"$OUT")"
  CALLS="$(<"$EMIT_STUB/calls.log")"
  assert_contains "wit_emit_item on a refused gh 2.94 read tries issue view first" "$CALLS" "issue view"
  assert_contains "wit_emit_item on a refused gh 2.94 read then reads REST" "$CALLS" "api repos/o/r/issues/1"

  (CLAUDE_CODE_REMOTE=true wit_require_graphql_session "--parent" >/dev/null 2>&1)
  assert_eq "wit_require_graphql_session exits 3 in a remote session" "3" "$?"
  (CLAUDE_CODE_REMOTE='' wit_require_graphql_session "--parent" >/dev/null 2>&1)
  assert_eq "wit_require_graphql_session passes in a local session" "0" "$?"

  NO_REMOTE="$(mktemp -d "$TMP_ROOT/d.XXXXXX")" || exit 2
  git -C "$NO_REMOTE" init -q
  : >"$EMIT_STUB/calls.log"
  REPO="$(cd "$NO_REMOTE" && GH_STUB_DIR="$EMIT_STUB" PATH="$EMIT_STUB:$PATH" wit_resolve_repo "" 2>/dev/null)"
  assert_eq "wit_resolve_repo with no github.com remote resolves over REST" "o/r" "$REPO"
  assert_not_contains "wit_resolve_repo skips repo view" "$(<"$EMIT_STUB/calls.log")" "repo view"
  assert_eq "wit_resolve_repo keeps an explicit override" "x/y" "$(wit_resolve_repo x/y)"

  FORK="$(mktemp -d "$TMP_ROOT/d.XXXXXX")" || exit 2
  git -C "$FORK" init -q
  git -C "$FORK" remote add origin git@github.com:me/r.git
  git -C "$FORK" remote add upstream https://github.com/up/r
  ERR="$(cd "$FORK" && GH_STUB_DIR="$EMIT_STUB" PATH="$EMIT_STUB:$PATH" wit_resolve_repo "" 2>&1 >/dev/null)"
  REPO="$(cd "$FORK" && GH_STUB_DIR="$EMIT_STUB" PATH="$EMIT_STUB:$PATH" wit_resolve_repo "" 2>/dev/null)"
  assert_eq "wit_resolve_repo in a fork checkout targets the fork, not upstream" "me/r" "$REPO"
  assert_contains "wit_resolve_repo names the target on stderr" "$ERR" "target repository: me/r"

  RENAMED="$(mktemp -d "$TMP_ROOT/d.XXXXXX")" || exit 2
  git -C "$RENAMED" init -q
  git -C "$RENAMED" remote add origin https://github.com/o/r-old
  REPO="$(cd "$RENAMED" && GH_STUB_DIR="$EMIT_STUB" PATH="$EMIT_STUB:$PATH" wit_resolve_repo "" 2>/dev/null)"
  assert_eq "wit_resolve_repo returns GitHub's canonical name, not the remote URL's" "o/r" "$REPO"

  TWO="$(mktemp -d "$TMP_ROOT/d.XXXXXX")" || exit 2
  git -C "$TWO" init -q
  git -C "$TWO" remote add origin https://github.com/a/r
  git -C "$TWO" remote add other https://github.com/b/r
  ERR="$(cd "$TWO" && GH_STUB_DIR="$EMIT_STUB" PATH="$EMIT_STUB:$PATH" wit_resolve_repo "" 2>&1 >/dev/null)"
  rc=$?
  assert_eq "wit_resolve_repo refuses undecidable remotes with exit 3" "3" "$rc"
  assert_contains "wit_resolve_repo refusal prints the set-default fix" "$ERR" "gh repo set-default <owner>/<repo>"

  THEIRS="$(mktemp -d "$TMP_ROOT/d.XXXXXX")" || exit 2
  git -C "$THEIRS" init -q
  git -C "$THEIRS" remote add origin https://github.com/up/r
  ERR="$(cd "$THEIRS" && GH_STUB_DIR="$EMIT_STUB" PATH="$EMIT_STUB:$PATH" wit_resolve_repo "" write 2>&1 >/dev/null)"
  rc=$?
  assert_eq "wit_resolve_repo write in a clone you cannot push to exits 3" "3" "$rc"
  assert_contains "wit_resolve_repo write refusal names the repository" "$ERR" "you cannot push to up/r"
  REPO="$(cd "$THEIRS" && GH_STUB_DIR="$EMIT_STUB" PATH="$EMIT_STUB:$PATH" wit_resolve_repo "" 2>/dev/null)"
  assert_eq "wit_resolve_repo read in a clone you cannot push to still resolves" "up/r" "$REPO"
  (cd "$NO_REMOTE" && GH_STUB_DIR="$EMIT_STUB" PATH="$EMIT_STUB:$PATH" wit_resolve_repo up/r write >/dev/null 2>&1)
  assert_eq "wit_resolve_repo write to an explicit repository you cannot push to exits 3" "3" "$?"
  REPO="$(cd "$NO_REMOTE" && GH_STUB_DIR="$EMIT_STUB" PATH="$EMIT_STUB:$PATH" wit_resolve_repo o/r write 2>/dev/null)"
  assert_eq "wit_resolve_repo write to an explicit pushable repository resolves" "o/r" "$REPO"

  rm -rf "$EMIT_STUB"

  WRAP_STUB="$(mktemp -d "$TMP_ROOT/d.XXXXXX")" || exit 2
  mkdir -p "$WRAP_STUB/runner"
  # shellcheck source=/dev/null
  source "$(git -C "$SCRIPT_DIR" rev-parse --show-toplevel)/scripts/lib/api-budget-library.sh"
  api_budget_library::export "$WRAP_STUB" || exit 1
  cat >"$WRAP_STUB/gh" <<'EOF'
#!/usr/bin/env bash
[[ "$1" == "--version" ]] && { echo "gh version 2.45.0 (test)"; exit 0; }
printf '%s\n' "$*" >>"${GH_STUB_DIR:?}/calls.log"
[[ " $* " != *" -i "* ]] || printf 'HTTP/2.0 200 OK\r\nx-ratelimit-remaining: 4999\r\n\r\n'
printf '{"number":1,"title":"t","state":"open","assignees":[],"labels":[],"type":null,"html_url":"https://github.com/o/r/issues/1","created_at":"2026-03-01T10:00:00Z"}\n'
EOF
  chmod +x "$WRAP_STUB/gh"
  : >"$WRAP_STUB/calls.log"
  OUT="$(RUNNER_TEMP="$WRAP_STUB/runner" GH_STUB_DIR="$WRAP_STUB" PATH="$WRAP_STUB:$PATH" \
    bash -c 'source "$1" && wit_emit_item o r 1' _ "$SCRIPT_DIR/common.sh")"
  assert_eq "wrapped in a job → the body alone reaches the caller" "github:o/r#1" "$(jq -r '.id' <<<"$OUT")"
  assert_contains "wrapped in a job → the read goes with -i" "$(<"$WRAP_STUB/calls.log")" "api -i repos/o/r/issues/1"
  assert_eq "wrapped in a job → a reading under github-token" "200 na 4999 na na na" \
    "$(cut -d' ' -f1-6 "$WRAP_STUB/runner/api-budget/github-token" 2>/dev/null)"

  : >"$WRAP_STUB/calls.log"
  OUT="$(GHX_STATE_DIR='' XDG_STATE_HOME="$WRAP_STUB/state" GH_STUB_DIR="$WRAP_STUB" PATH="$WRAP_STUB:$PATH" \
    bash -c 'source "$1" && wit_emit_item o r 1' _ "$SCRIPT_DIR/common.sh")"
  assert_eq "outside a job → the body alone reaches the caller" "github:o/r#1" "$(jq -r '.id' <<<"$OUT")"
  assert_contains "outside a job → the read goes through gh-reads, which adds -i" "$(<"$WRAP_STUB/calls.log")" "api -i repos/o/r/issues/1"
  assert_contains "outside a job → gh-reads logs the read" "$(cat "$WRAP_STUB/state/source-control/gh-calls.v1.log" 2>/dev/null)" "repos/o/r/issues/1"
  for p in core graphql search code_search; do
    printf '%s test\n' "$(($(date -u +%s) + 600))" >"$WRAP_STUB/state/source-control/cooldown-$p"
  done
  : >"$WRAP_STUB/calls.log"
  ERR="$(GHX_STATE_DIR='' XDG_STATE_HOME="$WRAP_STUB/state" GH_STUB_DIR="$WRAP_STUB" PATH="$WRAP_STUB:$PATH" \
    bash -c 'source "$1" && wit_emit_item o r 1' _ "$SCRIPT_DIR/common.sh" 2>&1 >/dev/null)"
  assert_eq "a live cool-down → exit 8, unavailable: retry later" "8" "$?"
  assert_contains "a live cool-down → says rate limit" "$ERR" "rate limit cool-down"
  assert_eq "a live cool-down → gh is not called" "" "$(<"$WRAP_STUB/calls.log")"

  ERR="$(GHX_STATE_DIR='' XDG_STATE_HOME="$WRAP_STUB/state" GH_STUB_DIR="$WRAP_STUB" PATH="$WRAP_STUB:$PATH" \
    bash -c 'source "$1" && wit_gh_issue_exists o r 1' _ "$SCRIPT_DIR/common.sh" 2>&1)"
  assert_eq "a live cool-down → an existence probe exits 8, never reads as a missing issue" "8" "$?"
  assert_contains "a live cool-down → the probe says rate limit" "$ERR" "rate limit cool-down"
  rm -f "$WRAP_STUB"/state/source-control/cooldown-*
  GHX_STATE_DIR='' XDG_STATE_HOME="$WRAP_STUB/state" GH_STUB_DIR="$WRAP_STUB" PATH="$WRAP_STUB:$PATH" \
    bash -c 'source "$1" && wit_gh_issue_exists o r 7' _ "$SCRIPT_DIR/common.sh" >/dev/null 2>&1
  assert_contains "outside a job → an existence probe goes through gh-reads, which adds -i" \
    "$(<"$WRAP_STUB/calls.log")" "api -i repos/o/r/issues/7 --jq .number"
  assert_contains "outside a job → gh-reads logs the existence probe" \
    "$(cat "$WRAP_STUB/state/source-control/gh-calls.v1.log")" "repos/o/r/issues/7"
  rm -rf "$WRAP_STUB"
fi

if command -v jq >/dev/null 2>&1; then
  REASON_STUB="$(mktemp -d "$TMP_ROOT/d.XXXXXX")" || exit 2
  cat >"$REASON_STUB/gh" <<'EOF'
#!/usr/bin/env bash
[[ "$1" == "--version" ]] && { echo "gh version 2.94.0 (test)"; exit 0; }
printf '%s\n' "$*" >>"${GH_STUB_DIR:?}/calls.log"
node() {
  case "$1" in
  1) printf '{"id":"I1","number":101,"state":"OPEN"}' ;;
  2) printf '{"id":"I2","number":102,"state":"CLOSED"}' ;;
  3) printf '{"id":"I3","number":103,"state":"CLOSED"}' ;;
  4) printf '{"id":"I4","number":104,"state":"CLOSED"}' ;;
  5) printf '{"id":"I5","number":105,"state":"CLOSED"}' ;;
  6) printf '{"id":"I2","number":102,"state":"CLOSED"},{"id":"I6","number":106,"state":"CLOSED"}' ;;
  7) printf '{"id":"I7","number":107,"state":"CLOSED"}' ;;
  esac
}
issue() {
  printf '{"number":%s,"title":"t","state":"OPEN","assignees":[],"labels":[],"blockedBy":{"nodes":[%s]},"url":"https://github.com/o/r/issues/%s"}' "$1" "$(node "$1")" "$1"
}
if [[ "$1 $2" == "issue view" ]]; then
  issue "$3"
elif [[ "$1 $2" == "issue list" ]]; then
  printf '[%s,%s,%s,%s]' "$(issue 1)" "$(issue 2)" "$(issue 3)" "$(issue 4)"
elif [[ "$1 $2" == "api graphql" ]]; then
  [[ -z "${GH_STUB_GRAPHQL_FAIL:-}" ]] || { echo "HTTP 403: forbidden" >&2; exit 1; }
  case "${GH_STUB_GRAPHQL_MODE:-}" in
  no-node) printf '{"data":{"nodes":[]}}'; exit 0 ;;
  null-node) printf '{"data":{"nodes":[null]}}'; exit 0 ;;
  blank) exit 0 ;;
  garbage) printf 'not json'; exit 0 ;;
  esac
  out=""
  for a in "$@"; do
    case "$a" in
    "ids[]=I2") out+='{"id":"I2","stateReason":"COMPLETED"},' ;;
    "ids[]=I3") out+='{"id":"I3","stateReason":"NOT_PLANNED"},' ;;
    "ids[]=I4") out+='{"id":"I4","stateReason":"DUPLICATE"},' ;;
    "ids[]=I5") out+='{"id":"I5","stateReason":null},' ;;
    "ids[]=I7") out+='{"id":"I7","stateReason":"COMPLETED","labels":{"nodes":[{"name":"bug"},{"name":"Wont-Fix"}]}},' ;;
    esac
  done
  printf '{"data":{"nodes":[%s]}}' "${out%,}"
else
  exit 90
fi
EOF
  chmod +x "$REASON_STUB/gh"
  emit() { GH_STUB_DIR="$REASON_STUB" PATH="$REASON_STUB:$PATH" wit_emit_item o r "$1" 2>/dev/null; }

  : >"$REASON_STUB/calls.log"
  OUT="$(emit 1)"
  assert_eq "OPEN blocker blocks" "1" "$(jq -r '.blocked_by_count' <<<"$OUT")"
  assert_eq "OPEN blocker is not won't-do" "0" "$(jq -r '.blocked_by_wont_do_count' <<<"$OUT")"
  assert_not_contains "no closed blocker → no graphql reason query" "$(<"$REASON_STUB/calls.log")" "api graphql"

  OUT="$(emit 2)"
  assert_eq "CLOSED+COMPLETED blocker unblocks" "0" "$(jq -r '.blocked_by_count' <<<"$OUT")"
  assert_eq "CLOSED+COMPLETED blocker is not won't-do" "0" "$(jq -r '.blocked_by_wont_do_count' <<<"$OUT")"

  OUT="$(emit 3)"
  assert_eq "CLOSED+NOT_PLANNED blocker still blocks" "1" "$(jq -r '.blocked_by_count' <<<"$OUT")"
  assert_eq "CLOSED+NOT_PLANNED blocker counts as won't-do" "1" "$(jq -r '.blocked_by_wont_do_count' <<<"$OUT")"

  OUT="$(emit 4)"
  assert_eq "CLOSED+DUPLICATE blocker still blocks" "1" "$(jq -r '.blocked_by_count' <<<"$OUT")"
  assert_eq "CLOSED+DUPLICATE blocker counts as won't-do" "1" "$(jq -r '.blocked_by_wont_do_count' <<<"$OUT")"

  OUT="$(emit 5)"
  assert_eq "CLOSED with null stateReason unblocks" "0" "$(jq -r '.blocked_by_count' <<<"$OUT")"
  assert_eq "CLOSED with null stateReason is not won't-do" "0" "$(jq -r '.blocked_by_wont_do_count' <<<"$OUT")"

  OUT="$(GH_STUB_GRAPHQL_FAIL=1 emit 2)"
  assert_eq "failed close-reason query keeps the closed blocker blocking" "1" "$(jq -r '.blocked_by_count' <<<"$OUT")"
  assert_eq "failed close-reason query is not won't-do" "0" "$(jq -r '.blocked_by_wont_do_count' <<<"$OUT")"

  OUT="$(emit 6)"
  assert_eq "a blocker missing from a partial graphql answer keeps blocking" "1" "$(jq -r '.blocked_by_count' <<<"$OUT")"
  assert_eq "a blocker missing from a partial graphql answer is not won't-do" "0" "$(jq -r '.blocked_by_wont_do_count' <<<"$OUT")"

  for mode in no-node null-node blank garbage; do
    OUT="$(GH_STUB_GRAPHQL_MODE="$mode" emit 2)"
    rc=$?
    assert_eq "graphql $mode → get-item still exits 0" "0" "$rc"
    assert_eq "graphql $mode → closed blocker keeps blocking" "1" "$(jq -r '.blocked_by_count' <<<"$OUT")"
    assert_eq "graphql $mode → not won't-do" "0" "$(jq -r '.blocked_by_wont_do_count' <<<"$OUT")"
  done

  : >"$REASON_STUB/calls.log"
  OUT="$(GH_STUB_DIR="$REASON_STUB" PATH="$REASON_STUB:$PATH" bash "$SCRIPT_DIR/list-items.sh" --repo o/r 2>/dev/null)"
  assert_eq "list-items blocked_by_count per OPEN, COMPLETED, NOT_PLANNED, DUPLICATE" "1 0 1 1" \
    "$(jq -r '[.items[].blocked_by_count] | map(tostring) | join(" ")' <<<"$OUT")"
  assert_eq "list-items blocked_by_wont_do_count per OPEN, COMPLETED, NOT_PLANNED, DUPLICATE" "0 0 1 1" \
    "$(jq -r '[.items[].blocked_by_wont_do_count] | map(tostring) | join(" ")' <<<"$OUT")"
  assert_eq "list-items fetches every closed reason in one graphql query" "1" \
    "$(grep -c 'api graphql' "$REASON_STUB/calls.log")"
  assert_contains "the close-reason query fetches each closed blocker's labels" \
    "$(grep 'api graphql' "$REASON_STUB/calls.log")" "labels"

  LABEL_DIR="$(mktemp -d "$TMP_ROOT/d.XXXXXX")" || exit 2
  gh_binding() {
    jq -cn --argjson g "$1" '{schema_version: "1.0", provider: "github", config: {lease_ttl_hours: 24, github: $g}}' \
      >"$LABEL_DIR/binding.json"
  }
  emitb() {
    WORK_ITEM_TRACKER_BINDING="$LABEL_DIR/binding.json" GH_STUB_DIR="$REASON_STUB" PATH="$REASON_STUB:$PATH" \
      wit_emit_item o r "$1" 2>/dev/null
  }
  jq -cn '{schema_version: "1.0", provider: "github", config: {lease_ttl_hours: 24}}' >"$LABEL_DIR/binding.json"
  OUT="$(emitb 7)"
  assert_eq "no wont_do_labels key → a labeled COMPLETED close stays resolved" "0/0" \
    "$(jq -r '"\(.blocked_by_count)/\(.blocked_by_wont_do_count)"' <<<"$OUT")"
  gh_binding '{"wont_do_labels": ["wont-fix"]}'
  OUT="$(emitb 7)"
  assert_eq "a listed label on a COMPLETED close counts as won't-do, case-insensitively" "1/1" \
    "$(jq -r '"\(.blocked_by_count)/\(.blocked_by_wont_do_count)"' <<<"$OUT")"
  OUT="$(emitb 2)"
  assert_eq "an unlabeled COMPLETED close stays resolved with wont_do_labels set" "0/0" \
    "$(jq -r '"\(.blocked_by_count)/\(.blocked_by_wont_do_count)"' <<<"$OUT")"
  OUT="$(emitb 3)"
  assert_eq "NOT_PLANNED still counts with wont_do_labels set" "1/1" \
    "$(jq -r '"\(.blocked_by_count)/\(.blocked_by_wont_do_count)"' <<<"$OUT")"
  OUT="$(GH_STUB_GRAPHQL_FAIL=1 emitb 7)"
  assert_eq "a failed query with wont_do_labels set keeps blocking, not won't-do" "1/0" \
    "$(jq -r '"\(.blocked_by_count)/\(.blocked_by_wont_do_count)"' <<<"$OUT")"
  for bad in '"wont-fix"' '[""]' '[1]' '{}'; do
    gh_binding "{\"wont_do_labels\": $bad}"
    (emitb 7 >/dev/null)
    assert_eq "malformed wont_do_labels $bad → config (3)" "3" "$?"
  done
  rm -rf "$LABEL_DIR"

  rm -rf "$REASON_STUB"
fi

README="$(dirname "${BASH_SOURCE[0]}")/README.md"
FILTER="$(sed -n "/rest-search-filter:start/,/rest-search-filter:end/{s/^FILTER='\(.*\)'\$/\1/p}" "$README")"
assert_eq "README carries the REST search filter" "1" "$([[ -n "$FILTER" ]] && echo 1 || echo 0)"
command -v jq >/dev/null 2>&1 || skip_suite "jq not on PATH"
ISSUES='[{"number":1,"title":"Fix Login Bug","state":"open"},{"number":2,"title":"Fix login bug","state":"closed","pull_request":{}},{"number":3,"title":"Other","state":"open"}]'
assert_eq "REST search filter drops PRs, matches case-insensitively" $'1\tFix Login Bug\topen' \
  "$(jq -r --arg q "LOGIN fix" "$FILTER" <<<"$ISSUES")"

eval "$(sed -n '/open-linked-prs-filter:start/,/open-linked-prs-filter:end/{/^[A-Z_]*=/p}' "$README")"
assert_eq "README carries the open-linked-PR reductions" "1" \
  "$([[ -n "${PR_GATE:-}" && -n "${PR_READY_GATE:-}" && -n "${PR_REPORT:-}" ]] && echo 1 || echo 0)"
pr_page() {
  jq -cn --argjson n "$1" '{data: {repository: {nameWithOwner: "o/r", issue: {closedByPullRequestsReferences: {nodes: $n}}}}}'
}
pr() {
  jq -cn --argjson n "$1" --arg s "$2" --argjson d "$3" --argjson h "$4" \
    '{number: $n, state: $s, isDraft: $d, createdAt: "2026-10-01T00:00:00Z", headRepository: (if $h == null then null else {nameWithOwner: $h} end)}'
}
FORK_ONLY="$(pr_page "[$(pr 7 OPEN false '"stranger/r"'), $(pr 8 OPEN false null)]")"
assert_eq "fork PR and deleted-fork PR are not in flight" "false" "$(jq -r "$PR_GATE" <<<"$FORK_ONLY")"
assert_eq "fork PR does not satisfy the ready gate" "false" "$(jq -r "$PR_READY_GATE" <<<"$FORK_ONLY")"
assert_eq "fork PR is not reported" "" "$(jq -r "$PR_REPORT" <<<"$FORK_ONLY")"
SAME_DRAFT="$(pr_page "[$(pr 7 OPEN false '"stranger/r"'), $(pr 9 OPEN true '"o/r"'), $(pr 10 MERGED false '"o/r"')]")"
assert_eq "same-repo draft PR is in flight" "true" "$(jq -r "$PR_GATE" <<<"$SAME_DRAFT")"
assert_eq "same-repo draft PR fails the ready gate" "false" "$(jq -r "$PR_READY_GATE" <<<"$SAME_DRAFT")"
assert_eq "only the same-repo open PR is reported" '{"number":9,"isDraft":true,"createdAt":"2026-10-01T00:00:00Z"}' \
  "$(jq -r "$PR_REPORT" <<<"$SAME_DRAFT")"
SAME_READY="$(pr_page "[$(pr 11 OPEN false '"o/r"')]")"
assert_eq "same-repo ready PR passes the ready gate" "true" "$(jq -r "$PR_READY_GATE" <<<"$SAME_READY")"

[[ $FAILED -eq 0 ]] || exit 1
