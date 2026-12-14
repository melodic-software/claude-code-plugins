#!/usr/bin/env bash

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SCRIPT_DIR/terminal-pr-subscriptions.sh"
TEST_TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TEST_TMPDIR"' EXIT

# shellcheck source=../../../scripts/test-helpers.sh
source "$SCRIPT_DIR/../../../scripts/test-helpers.sh"

command -v jq >/dev/null 2>&1 || skip_suite "jq not installed"

STUB_DIR="$TEST_TMPDIR/stubs"
mkdir -p "$STUB_DIR"
cat >"$STUB_DIR/gh" <<'STUB_EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$STUB_STATE/calls"
if [[ "$1 $2 $3" == "event subscription list" ]]; then
  [[ -e "$STUB_STATE/list-fail" ]] && { echo 'HTTP 502: Bad Gateway' >&2 && exit 1; }
  cat "$STUB_STATE/subs"
  exit 0
fi
if [[ "$1 $2" == "api graphql" ]]; then
  echo x >>"$STUB_STATE/graphql.n"
  [[ -e "$STUB_STATE/graphql-fail" ]] && { echo 'HTTP 502: Bad Gateway' >&2 && exit 1; }
  if [[ -e "$STUB_STATE/graphql-null-data" ]]; then
    echo '{"data":null,"errors":[{"type":"FORBIDDEN","message":"SAML enforcement"}]}'
    echo 'gh: SAML enforcement' >&2
    exit 1
  fi
  shift 2
  data='{}'
  while (($#)); do
    if [[ "$1" == -f && "$2" =~ ^u([0-9]+)=(.*)$ ]]; then
      key=s${BASH_REMATCH[1]} url=${BASH_REMATCH[2]}
      st=$(awk -v u="$url" '$1 == u { print $2 }' "$STUB_STATE/states")
      case "$st" in
        MERGED | CLOSED | OPEN) v='{"__typename":"PullRequest","state":"'"$st"'"}' ;;
        ISSUE) v='{"__typename":"Issue"}' ;;
        *) v=null ;;
      esac
      data=$(jq -c --arg k "$key" --argjson v "$v" '.[$k] = $v' <<<"$data")
      shift 2
      continue
    fi
    shift
  done
  if [[ -e "$STUB_STATE/graphql-partial" ]]; then
    printf '{"data":%s,"errors":[{"type":"FORBIDDEN","path":["s9"],"message":"SAML enforcement"}]}\n' "$data"
    echo 'gh: SAML enforcement' >&2
    exit 1
  fi
  printf '{"data":%s}\n' "$data"
  exit 0
fi
echo "fake gh: unexpected call: $*" >&2
exit 99
STUB_EOF
chmod +x "$STUB_DIR/gh"

RUN=0
run_prune() {
  RUN=$((RUN + 1))
  STATE="$TEST_TMPDIR/state-$RUN"
  mkdir -p "$STATE"
  printf '%s\n' "$1" >"$STATE/subs"
  printf '%s\n' "$2" >"$STATE/states"
  shift 2
  OUT=$(PATH="$STUB_DIR:$PATH" STUB_STATE="$STATE" timeout 30 bash "$SCRIPT" "$@" 2>"$STATE/stderr")
  RC=$?
  ERR=$(cat "$STATE/stderr")
}
graphql_reads() { [[ -e "$STATE/graphql.n" ]] && wc -l <"$STATE/graphql.n" | tr -d ' ' || echo 0; }
graphql_calls() { grep '^api graphql' "$STATE/calls" || true; }

U=https://github.com/acme/app/pull
NL=$'\n'
SUBS='[
  {"id":"sub_merged1","resourceUrl":"'"$U"'/1"},
  {"id":"sub_merged2","resourceUrl":"'"$U"'/1"},
  {"id":"sub_closed","resourceUrl":"https://github.com/other-org/lib/pull/7"},
  {"id":"sub_open","resourceUrl":"'"$U"'/3"}
]'
STATES="$U/1 MERGED$NL"'https://github.com/other-org/lib/pull/7 CLOSED'"$NL$U/3 OPEN"

run_prune "$SUBS" "$STATES"
assert_exit "terminal PRs: the read succeeds" 0 "$RC"
assert_eq "terminal PRs: every subscription on a merged or closed PR is printed, one ID per line" \
  "sub_merged1${NL}sub_merged2${NL}sub_closed" "$OUT"
assert_not_contains "open PR: its subscription is never printed" "$OUT" "sub_open"
assert_eq "terminal PRs: one GraphQL read covers every PR, across repositories" 1 "$(graphql_reads)"
assert_eq "terminal PRs: a PR with two subscriptions is read once" 1 \
  "$(graphql_calls | grep -oE "u[0-9]+=$U/1( |$)" | wc -l | tr -d ' ')"
assert_contains "list read: asks for the ID and resource of each subscription" \
  "$(head -n 1 "$STATE/calls")" "--json id,resourceUrl"
[[ "$(head -n 1 "$STATE/calls")" =~ --limit\ ([0-9]+) ]] && limit=${BASH_REMATCH[1]} || limit=0
assert_eq "list read: lists past gh's default of 30 subscriptions" yes "$( ((limit >= 1000)) && echo yes || echo no)"
assert_eq "read-only: the only calls are the list read and the state read" \
  "event subscription list${NL}api graphql" "$(cut -d' ' -f1-3 "$STATE/calls" | sed 's/ -f$//')"

run_prune '[{"id":"sub_a","resourceUrl":"'"$U"'/3"},{"id":"sub_b","resourceUrl":"'"$U"'/4"}]' "$U/3 OPEN$NL$U/4 OPEN"
assert_exit "only open PRs: the read succeeds" 0 "$RC"
assert_silent "only open PRs: nothing is printed" "$OUT"

run_prune '[
  {"id":"sub_issue","resourceUrl":"https://github.com/acme/app/issues/9"},
  {"id":"sub_repo","resourceUrl":"https://github.com/acme/app"},
  {"id":"sub_ghes","resourceUrl":"https://ghe.example.com/acme/app/pull/1"},
  {"id":"sub_suffix","resourceUrl":"'"$U"'/1/files"},
  {"id":"sub_nourl"},
  {"id":"sub_pr","resourceUrl":"'"$U"'/1"}
]' "$U/1 MERGED${NL}https://github.com/acme/app/issues/9 MERGED"
assert_exit "non-PR resources: the read succeeds" 0 "$RC"
assert_eq "non-PR resources: only the github.com pull request's subscription is printed" "sub_pr" "$OUT"
assert_not_contains "non-PR resources: an issue URL is never read" "$(graphql_calls)" "/issues/9"
assert_not_contains "non-PR resources: another host's URL is never read" "$(graphql_calls)" "ghe.example.com"
assert_not_contains "non-PR resources: a URL past the PR number is never read" "$(graphql_calls)" "/1/files"

run_prune '[{"id":"sub_x","resourceUrl":"'"$U"'/8"}]' "$U/8 ISSUE"
assert_silent "a /pull/ URL that resolves to an issue is not printed" "$OUT"

run_prune '[]' ""
assert_exit "empty list: exits 0" 0 "$RC"
assert_silent "empty list: nothing is printed" "$OUT"
assert_eq "empty list: no state read is made" 0 "$(graphql_reads)"

run_prune '[{"id":"sub_gone","resourceUrl":"'"$U"'/404"},{"id":"sub_m","resourceUrl":"'"$U"'/1"}]' "$U/1 MERGED"
assert_exit "a PR whose state reads null: the read succeeds" 0 "$RC"
assert_eq "a PR whose state reads null (deleted, or no access) is not printed" "sub_m" "$OUT"

run_prune '[{"id":"sub_1;touch x","resourceUrl":"'"$U"'/1"},{"id":"-h","resourceUrl":"'"$U"'/1"},{"id":"sub_ok","resourceUrl":"'"$U"'/1"}]' "$U/1 MERGED"
assert_eq "an ID with characters a literal command would misread, or a leading dash, is not printed" "sub_ok" "$OUT"
assert_contains "the refused ID is reported on stderr" "$ERR" "terminal-pr-subscriptions:"

run_prune "$SUBS" "$STATES"
touch "$STATE/list-fail"
OUT=$(PATH="$STUB_DIR:$PATH" STUB_STATE="$STATE" bash "$SCRIPT" 2>/dev/null)
RC=$?
assert_exit "list read fails: exits 1" 1 "$RC"
assert_silent "list read fails: nothing is printed" "$OUT"

RUN=$((RUN + 1))
STATE="$TEST_TMPDIR/state-$RUN"
mkdir -p "$STATE"
printf '%s\n' "$SUBS" >"$STATE/subs"
printf '%s\n' "$STATES" >"$STATE/states"
touch "$STATE/graphql-fail"
OUT=$(PATH="$STUB_DIR:$PATH" STUB_STATE="$STATE" bash "$SCRIPT" 2>/dev/null)
RC=$?
assert_exit "state read fails: exits 1" 1 "$RC"
assert_silent "state read fails: no ID is printed, terminal or not" "$OUT"

RUN=$((RUN + 1))
STATE="$TEST_TMPDIR/state-$RUN"
mkdir -p "$STATE"
printf '%s\n' "$SUBS" >"$STATE/subs"
printf '%s\n' "$STATES" >"$STATE/states"
touch "$STATE/graphql-partial"
OUT=$(PATH="$STUB_DIR:$PATH" STUB_STATE="$STATE" bash "$SCRIPT" 2>"$STATE/stderr")
RC=$?
assert_exit "state read answers with data and errors: exits 0" 0 "$RC"
assert_eq "state read answers with data and errors: the PRs that read are still judged" \
  "sub_merged1${NL}sub_merged2${NL}sub_closed" "$OUT"
assert_contains "state read answers with data and errors: stderr says some states did not read" \
  "$(cat "$STATE/stderr")" "terminal-pr-subscriptions:"

rm -f "$STATE/graphql-partial" "$STATE/graphql.n"
touch "$STATE/graphql-null-data"
OUT=$(PATH="$STUB_DIR:$PATH" STUB_STATE="$STATE" bash "$SCRIPT" 2>/dev/null)
RC=$?
assert_exit "state read answers errors with no data: exits 1" 1 "$RC"
assert_silent "state read answers errors with no data: nothing is printed" "$OUT"

REAL_JQ=$(command -v jq)
CRLF_DIR="$TEST_TMPDIR/crlf"
mkdir -p "$CRLF_DIR"
printf '#!/usr/bin/env bash
"%s" "$@" | sed "s/$/\r/"
' "$REAL_JQ" >"$CRLF_DIR/jq"
chmod +x "$CRLF_DIR/jq"
RUN=$((RUN + 1))
STATE="$TEST_TMPDIR/state-$RUN"
mkdir -p "$STATE"
printf '%s\n' "$SUBS" >"$STATE/subs"
printf '%s\n' "$STATES" >"$STATE/states"
OUT=$(PATH="$CRLF_DIR:$STUB_DIR:$PATH" STUB_STATE="$STATE" bash "$SCRIPT" 2>/dev/null)
RC=$?
assert_exit "jq writing CRLF lines (Windows): the read succeeds" 0 "$RC"
assert_eq "jq writing CRLF lines (Windows): the same IDs print, with no carriage return" \
  "sub_merged1${NL}sub_merged2${NL}sub_closed" "$OUT"
assert_not_contains "jq writing CRLF lines (Windows): no URL sent to GraphQL carries a carriage return" \
  "$(cat "$STATE/calls")" $'\r'

run_prune '{"message":"not a list"}' ""
assert_exit "a list answer that is not an array: exits 1" 1 "$RC"
assert_silent "a list answer that is not an array: nothing is printed" "$OUT"

many=$(jq -nc --arg u "$U" '[range(1; 106) | {id: "sub_\(.)", resourceUrl: "\($u)/\(.)"}]')
run_prune "$many" "$(for n in $(seq 1 105); do echo "$U/$n MERGED"; done)"
assert_exit "105 PRs: the read succeeds" 0 "$RC"
assert_eq "105 PRs: every merged PR's subscription is printed" 105 "$(grep -c '^sub_' <<<"$OUT")"
assert_eq "105 PRs: the states are read 100 PRs at a time" 2 "$(graphql_reads)"

run_prune '[]' "" --help
assert_exit "--help exits 0" 0 "$RC"
assert_contains "--help describes the output" "$OUT" "MERGED or CLOSED"
run_prune '[]' "" --repo acme/app
assert_exit "an unknown argument exits 2" 2 "$RC"

[[ $FAILED -eq 0 ]] || exit 1
exit 0
