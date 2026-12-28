#!/usr/bin/env bash
# test-scope: shared-files.json lib/fixtures/gh-reads/*

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SEAM="$SCRIPT_DIR/gh.sh"
READS="$SCRIPT_DIR/gh-reads.sh"
TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT

# shellcheck source=hook-test-helpers.sh
source "$SCRIPT_DIR/hook-test-helpers.sh"
unset GHX_TAG GHX_ETAG GH_TOKEN GITHUB_TOKEN GH_ENTERPRISE_TOKEN GITHUB_ENTERPRISE_TOKEN GH_HOST
for v in $(compgen -e GHX_); do unset "$v"; done
unset RUNNER_TEMP
export CLAUDE_PROJECT_DIR="$TEST_TMPDIR/project"
mkdir -p "$CLAUDE_PROJECT_DIR"

export FIXTURES="$SCRIPT_DIR/fixtures/gh-reads"
ETAG='"5dfee4eed6239018443890216b3bc9752b7a3728d0a16119a629a5875e3fb291"'
BODY='{}'

STUB="$TEST_TMPDIR/stub"
mkdir -p "$STUB/bin"
export STUB
cat >"$STUB/bin/gh" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$STUB/calls"
mode=$(cat "$STUB/mode" 2>/dev/null)
inc=0
[[ -z ${DELAY:-} ]] || sleep "$DELAY"
for a; do [[ $a == -i ]] && inc=1; done
# A captured answer with gh's own line endings: \n after the status line, \r\n after each header and the blank line,
# no newline after the body. A status argument makes a refusal from the same headers, with no body and
# X-Ratelimit-Remaining 0 unless REMAINING says otherwise.
replay() {
  awk -v inc="$inc" -v status="${2:-}" -v reset="${RESET:-}" -v retry="${RETRY:-}" -v left="${REMAINING:-0}" -v pool="${RESOURCE:-}" '
    NR == 1 { if (status != "") $0 = "HTTP/2.0 " status; if (inc) print; next }
    !body && $0 == "" { if (inc) { if (retry != "") printf "Retry-After: %s\r\n", retry; printf "\r\n" } body = 1; next }
    !body { if (reset != "" && $1 == "X-Ratelimit-Reset:") $0 = "X-Ratelimit-Reset: " reset
            if (status != "" && $1 == "X-Ratelimit-Remaining:") $0 = "X-Ratelimit-Remaining: " left
            if (pool != "" && $1 == "X-Ratelimit-Resource:") $0 = "X-Ratelimit-Resource: " pool
            if (inc) printf "%s\r\n", $0; next }
    status == "" { printf "%s%s", (n++ ? "\n" : ""), $0 }' "$FIXTURES/$1.txt"
}
case $mode in
  bare)
    printf 'HTTP/2.0 403 Forbidden\r\n\r\n'
    echo 'gh: API rate limit exceeded for user ID 1. (HTTP 403)' >&2
    exit 1
    ;;
  server)
    replay 200 '503 Service Unavailable'
    echo 'gh: HTTP 503: Service Unavailable' >&2
    exit 1
    ;;
  gqlbody)
    printf 'HTTP/2.0 200 OK\r\nContent-Type: application/json\r\n\r\n%s' "$BODYTEXT"
    ;;
  cut) replay cut ;;
  jq-bracket | raw-plus-json | raw-plus-json-bracket)
    if [[ "$*" == *If-None-Match* ]]; then
      replay 304
      echo 'gh: HTTP 304' >&2
      exit 1
    fi
    replay "$mode"
    ;;
  ratelimit)
    replay 200 '403 Forbidden'
    echo 'gh: API rate limit exceeded for user ID 1. (HTTP 403)' >&2
    exit 1
    ;;
  secondary)
    replay 200 '403 Forbidden'
    echo 'gh: You have exceeded a secondary rate limit. (HTTP 403)' >&2
    exit 1
    ;;
  pages)
    [[ "$*" == *--paginate* ]] && { cat "$FIXTURES/paginate-rest-jq.out"; exit 0; }
    [[ "$*" == *If-None-Match* ]] && { replay paginate-rest-304; echo 'gh: HTTP 304' >&2; exit 1; }
    case "$*" in
      *'repositories/1296269/branches?per_page=2&page=2'*) replay paginate-rest-p2 ;;
      *Hello-World/branches*)
        replay paginate-rest-p1
        if [[ -n ${HOLD_AFTER_P1:-} ]]; then printf '%s other-caller\n' "$(($(date +%s) + 600))" >"$HOLD_AFTER_P1"; fi
        ;;
      *endCursor=Mg*) replay paginate-gql-p2 ;;
      *) replay paginate-gql-p1 ;;
    esac
    ;;
  *)
    if [[ "$*" == *'If-None-Match: "5dfee4eed6239018443890216b3bc9752b7a3728d0a16119a629a5875e3fb291"'* ]]; then
      replay 304
      echo 'gh: HTTP 304' >&2
      exit 1
    fi
    replay 200
    ;;
esac
EOF
chmod +x "$STUB/bin/gh"
STUB_PATH="$STUB/bin:$PATH"

PROBE="$TEST_TMPDIR/probe.sh"
cat >"$PROBE" <<'EOF'
source "$1"
shift
gh "$@"
EOF

STATE_HOME="$TEST_TMPDIR/state"
ST="$STATE_HOME/source-control"
LOG="$ST/gh-calls.v1.log"

fresh() {
  rm -rf "${STATE_HOME:?}"
  : >"$STUB/calls"
  : >"$STUB/mode"
}
probe() { XDG_STATE_HOME="$STATE_HOME" PATH="$STUB_PATH" "$BASH" "$PROBE" "$SEAM" "$@"; }
log_field() { awk -F'\t' -v n="$1" -v c="$2" '!/^#/ && ++i == n {print $c}' "$LOG"; }
within() {
  local u=''
  read -r u _ <"$2" 2>/dev/null
  if [[ $u =~ ^[0-9]+$ ]] && ((u >= $3 && u <= $4)); then ok "$1"; else bad "$1: expected $3..$4 in $2, got '${u}'"; fi
}

fresh
out=$(probe api repos/acme/app/pulls/7 2>&1)
assert_exit "reads: a REST read succeeds" 0 "$?"
assert_eq "reads: the read goes out with -i" "api -i repos/acme/app/pulls/7" "$(cat "$STUB/calls")"
assert_eq "reads: the caller gets the body without the headers" "$BODY" "$out"
assert_eq "reads: one log line with tag, kind, endpoint, status, cache, resource, used and reset" \
  "probe.sh rest repos/acme/app/pulls/7 200 store core 1722 1795975242" \
  "$(awk -F'\t' '!/^#/ {print $2, $3, $4, $5, $6, $7, $10, $9}' "$LOG")"
assert_eq "reads: the state folder and cache entry are this account's only" \
  "$ST $ST/gh-etag" "$(find "$ST" "$ST/gh-etag" -maxdepth 0 -perm 700 | tr '\n' ' ' | sed 's/ $//')"
assert_eq "reads: every cache entry is 600" "" "$(find "$ST/gh-etag" -type f ! -perm 600)"

: >"$STUB/calls"
out=$(probe api repos/acme/app/pulls/7 2>&1)
assert_exit "repeat read: gh's exit 1 on a 304 is a success for the caller" 0 "$?"
assert_eq "repeat read: the request carries the stored ETag" "api -i -H If-None-Match: $ETAG repos/acme/app/pulls/7" "$(cat "$STUB/calls")"
assert_eq "repeat read: the caller gets the stored body and none of gh's 304 message" "$BODY" "$out"
assert_eq "repeat read: the log line records a cache hit" hit "$(log_field 2 6)"

: >"$STUB/calls"
out=$(GHX_ETAG=0 probe api repos/acme/app/pulls/7 2>&1)
assert_eq "GHX_ETAG=0: no conditional header" "api -i repos/acme/app/pulls/7" "$(cat "$STUB/calls")"

fresh
first=$(probe api -i repos/acme/app/pulls/7 2>/dev/null)
assert_eq "etag-with-include: an -i read goes out once, unchanged" "api -i repos/acme/app/pulls/7" "$(cat "$STUB/calls")"
assert_eq "etag-with-include: the first answer is stored" store "$(log_field 1 6)"
: >"$STUB/calls"
out=$(probe api -i repos/acme/app/pulls/7 2>&1)
assert_exit "etag-with-include: a 304 is a success for an -i caller" 0 "$?"
assert_eq "etag-with-include: the repeat carries the stored ETag" "api -H If-None-Match: $ETAG -i repos/acme/app/pulls/7" "$(cat "$STUB/calls")"
assert_eq "etag-with-include: the caller gets the stored status line" "HTTP/2.0 200 OK" "$(head -1 <<<"$out")"
assert_contains "etag-with-include: rate-limit headers come from the 304" "$out" "X-Ratelimit-Remaining: 3272"
assert_eq "etag-with-include: no stale rate-limit header survives" 0 "$(grep -c 'X-Ratelimit-Remaining: 3278' <<<"$out")"
assert_eq "etag-with-include: the stored body follows the headers" "$BODY" "$(tail -1 <<<"$out")"
assert_eq "etag-with-include: the answer differs from the first only in rate-limit headers" \
  "$(grep -v -i '^x-ratelimit' <<<"$first")" "$(grep -v -i '^x-ratelimit' <<<"$out")"
assert_eq "etag-with-include: the repeat is logged as a hit" hit "$(log_field 2 6)"
probe api repos/acme/app/pulls/7 >/dev/null 2>&1
assert_eq "etag-with-include: a read without -i keeps its own entry" "api -i repos/acme/app/pulls/7" "$(tail -1 "$STUB/calls")"

if command -v jq >/dev/null 2>&1; then
  fresh
  echo cut >"$STUB/mode"
  probe api repos/acme/app/pulls/7 >/dev/null 2>&1
  assert_eq "cut-off answer: a 200 whose JSON does not parse is not stored" "" "$(find "$ST/gh-etag" -type f 2>/dev/null)"
  assert_eq "cut-off answer: logged without a store" - "$(log_field 1 6)"

  fresh
  echo cut >"$STUB/mode"
  probe api -i repos/acme/app/pulls/7 >/dev/null 2>&1
  assert_eq "cut-off answer with -i: not stored" "" "$(find "$ST/gh-etag" -type f 2>/dev/null)"

  fresh
  echo raw-plus-json >"$STUB/mode"
  probe api -H 'Accept: application/vnd.github.raw+json' repos/octocat/Hello-World/contents/README >/dev/null 2>&1
  assert_eq "raw+json answer with a text body: stored" store "$(log_field 1 6)"
  out=$(probe api -H 'Accept: application/vnd.github.raw+json' repos/octocat/Hello-World/contents/README 2>&1)
  assert_eq "raw+json answer with a text body: served from the cache" hit "$(log_field 2 6)"
  assert_eq "raw+json answer with a text body: the caller gets the stored body" 'Hello World!' "$out"

  fresh
  echo raw-plus-json-bracket >"$STUB/mode"
  probe api -H 'Accept: application/vnd.github.raw+json' repos/octocat/Hello-World/contents/Cargo.toml >/dev/null 2>&1
  assert_eq "raw+json answer opening with a bracket: stored" store "$(log_field 1 6)"
  probe api -H 'Accept: application/vnd.github.raw+json' repos/octocat/Hello-World/contents/Cargo.toml >/dev/null 2>&1
  assert_eq "raw+json answer opening with a bracket: served from the cache" hit "$(log_field 2 6)"

  fresh
  echo jq-bracket >"$STUB/mode"
  probe api 'repos/octocat/Hello-World/branches?per_page=2' --jq '"[" + .[0].name' >/dev/null 2>&1
  assert_eq "filtered answer opening with a bracket: stored" store "$(log_field 1 6)"
  out=$(probe api 'repos/octocat/Hello-World/branches?per_page=2' --jq '"[" + .[0].name' 2>&1)
  assert_eq "filtered answer opening with a bracket: served from the cache" hit "$(log_field 2 6)"
  assert_eq "filtered answer opening with a bracket: the caller gets the stored output" '[master' "$out"
else
  echo "skip: cut-off answer cases need jq"
fi

fresh
PARENT="$TEST_TMPDIR/parent.sh"
cat >"$PARENT" <<'EOF'
source "$1"
"$BASH" "$2" "$1" api repos/acme/app/pulls/8
EOF
XDG_STATE_HOME="$STATE_HOME" PATH="$STUB_PATH" "$BASH" "$PARENT" "$SEAM" "$PROBE" >/dev/null 2>&1
assert_eq "nested script: a child of a script that sourced gh.sh still reads with -i" \
  "api -i repos/acme/app/pulls/8" "$(cat "$STUB/calls")"
assert_eq "nested script: the child's read gets a log line" "repos/acme/app/pulls/8" "$(log_field 1 4)"

fresh
out=$(probe api -i -X GET repos/acme/app/contents/x 2>&1)
assert_eq "a caller's own -i: passed once, no conditional header" "api -i -X GET repos/acme/app/contents/x" "$(cat "$STUB/calls")"
assert_contains "a caller's own -i: the caller still gets the status line" "$out" "HTTP/2.0 200 OK"

fresh
probe api graphql -f 'query=query PrState { viewer { login } }' >/dev/null 2>&1
assert_eq "GraphQL query: read with -i" "api -i graphql -f query=query PrState { viewer { login } }" "$(cat "$STUB/calls")"
assert_eq "GraphQL query: logged under its operation name" "graphql:PrState" "$(log_field 1 4)"
printf '{"query":"query Q { viewer { login } }"}' >"$TEST_TMPDIR/q.json"
printf '{"query":"mutation M { addStar(input: {}) { clientMutationId } }"}' >"$TEST_TMPDIR/m.json"
: >"$STUB/calls"
probe api graphql --input "$TEST_TMPDIR/q.json" >/dev/null 2>&1
assert_eq "GraphQL query in an --input body: read with -i" "api -i graphql --input $TEST_TMPDIR/q.json" "$(cat "$STUB/calls")"

fresh
probe api -X POST repos/acme/app/issues/7/comments -f body=hi >/dev/null 2>&1
probe api graphql -f 'query=mutation { addStar(input: {}) { clientMutationId } }' >/dev/null 2>&1
probe api graphql --input "$TEST_TMPDIR/m.json" >/dev/null 2>&1
out=$(probe pr merge 7 --squash 2>/dev/null)
assert_eq "writes: an api write goes out with -i, other commands unchanged" \
  "api -i -X POST repos/acme/app/issues/7/comments -f body=hi
api -i graphql -f query=mutation { addStar(input: {}) { clientMutationId } }
api -i graphql --input $TEST_TMPDIR/m.json
pr merge 7 --squash" "$(cat "$STUB/calls")"
assert_eq "writes: one log line each" 4 "$(grep -vc '^#' "$LOG")"
assert_eq "writes: an api write logs its status and rate-limit pool" "200 core" "$(log_field 1 5) $(log_field 1 7)"
assert_eq "writes: a command's output reaches the caller" "$BODY" "$out"
: >"$STUB/calls"
probe api -X POST repos/acme/app/issues/7/comments -f body=hi >/dev/null 2>&1
assert_eq "writes: never sent conditionally" "api -i -X POST repos/acme/app/issues/7/comments -f body=hi" "$(cat "$STUB/calls")"
assert_file_absent "writes: never cached" "$ST/gh-etag"

fresh
for form in -XPOST -fbody=hi -Fbody=hi --raw-field=body=hi --field=title=x "--input=$TEST_TMPDIR/m.json"; do
  probe api repos/acme/app/issues/7/comments "$form" >/dev/null 2>&1
done
probe api graphql '-fquery=mutation { addStar(input: {}) { clientMutationId } }' >/dev/null 2>&1
assert_eq "writes with the value attached to the flag: -i added, arguments kept" \
  "api -i repos/acme/app/issues/7/comments -XPOST
api -i repos/acme/app/issues/7/comments -fbody=hi
api -i repos/acme/app/issues/7/comments -Fbody=hi
api -i repos/acme/app/issues/7/comments --raw-field=body=hi
api -i repos/acme/app/issues/7/comments --field=title=x
api -i repos/acme/app/issues/7/comments --input=$TEST_TMPDIR/m.json
api -i graphql -fquery=mutation { addStar(input: {}) { clientMutationId } }" "$(cat "$STUB/calls")"
assert_file_absent "writes with the value attached to the flag: never cached" "$ST/gh-etag"
: >"$STUB/calls"
probe api -XGET repos/acme/app/pulls/7 >/dev/null 2>&1
probe api graphql '-fquery=query Q { viewer { login } }' >/dev/null 2>&1
assert_eq "reads with the value attached to the flag: read with -i" "api -i -XGET repos/acme/app/pulls/7
api -i graphql -fquery=query Q { viewer { login } }" "$(cat "$STUB/calls")"

fresh
probe pr view 7 --json state >/dev/null 2>&1
assert_eq "a view subcommand: arguments unchanged" "pr view 7 --json state" "$(cat "$STUB/calls")"
assert_eq "a view subcommand: logged as a read with no rate-limit headers" "pr view ok -" \
  "$(awk -F'\t' '!/^#/ {print $4, $5, $7}' "$LOG")"

fresh
out=$(RUNNER_TEMP="$TEST_TMPDIR" probe api repos/acme/app/pulls/7 2>&1)
assert_eq "ci: with RUNNER_TEMP set, plain gh with the arguments unchanged" "api repos/acme/app/pulls/7" "$(cat "$STUB/calls")"
assert_silent "ci: with RUNNER_TEMP set, no warning" "$(printf '%s\n' "$out" | grep -vxF "$BODY")"
assert_file_absent "ci: with RUNNER_TEMP set, no call log" "$LOG"

fresh
GHX_STATE_DIR=/dev/null/gh-reads probe api repos/acme/app/pulls/7 >/dev/null 2>&1
assert_eq "no-state: with no writable state folder, plain gh with the arguments unchanged" "api repos/acme/app/pulls/7" "$(cat "$STUB/calls")"
assert_file_absent "no-state: with no writable state folder, no call log" "$LOG"

fresh
cat >"$TEST_TMPDIR/named-gh" <<EOF
#!$BASH
printf '%s\n' "named \$*" >>"\$STUB/calls"
EOF
chmod +x "$TEST_TMPDIR/named-gh"
GHX_BIN="$TEST_TMPDIR/named-gh" probe api repos/acme/app/pulls/7 >/dev/null 2>&1
assert_eq "bin: the engine runs the CLI GHX_BIN names" "named api -i repos/acme/app/pulls/7" "$(cat "$STUB/calls")"
assert_eq "bin: the call is logged" 1 "$(grep -vc '^#' "$LOG")"

fresh
now=$(date -u +%s)
printf ratelimit >"$STUB/mode"
RESET=$((now + 120)) probe api repos/acme/app/pulls/7 >/dev/null 2>"$TEST_TMPDIR/err"
assert_exit "primary rate limit: the caller sees gh's failure" 1 "$?"
within "primary-reset: the cool-down runs to the answer's reset" "$ST/cooldown-core" $((now + 120)) $((now + 120))
assert_file_absent "primary-reset: a primary limit cools down its own pool only" "$ST/cooldown-graphql"
assert_file_absent "one-format: no single cool-down file beside the pool files" "$ST/cooldown"
assert_eq "primary rate limit: logged as rate limited" 403-ratelimited "$(log_field 1 5)"
: >"$STUB/calls"
: >"$STUB/mode"
probe api repos/acme/app/pulls/8 >/dev/null 2>"$TEST_TMPDIR/err"
assert_exit "during the cool-down: a read exits 75" 75 "$?"
assert_eq "during the cool-down: gh is not called" "" "$(cat "$STUB/calls")"
assert_eq "during the cool-down: the skip is logged" cooldown-skip "$(log_field 2 5)"
GH_TOKEN=other-token probe api repos/acme/app/pulls/8 >/dev/null 2>&1
assert_eq "this token's cool-down does not stop another token's read" "api -i repos/acme/app/pulls/8" "$(cat "$STUB/calls")"
: >"$STUB/calls"
probe api -X POST repos/acme/app/issues/7/comments -f body=hi >/dev/null 2>&1
assert_exit "during the cool-down: a write exits 75" 75 "$?"
probe pr merge 7 --squash >/dev/null 2>&1
assert_exit "during the cool-down: a command write exits 75" 75 "$?"
assert_eq "during the cool-down: no write reaches gh" "" "$(cat "$STUB/calls")"
: >"$STUB/calls"
probe api --hostname ghe.example.com repos/acme/app/pulls/8 >/dev/null 2>&1
probe auth status --hostname=GHE.example.com >/dev/null 2>&1
probe pr view 8 -R ghe.example.com/acme/app >/dev/null 2>&1
GH_HOST=ghe.example.com probe api repos/acme/app/pulls/8 >/dev/null 2>&1
assert_eq "github.com's cool-down stops no read to another host" "api -i --hostname ghe.example.com repos/acme/app/pulls/8
auth status --hostname=GHE.example.com
pr view 8 -R ghe.example.com/acme/app
api -i repos/acme/app/pulls/8" "$(cat "$STUB/calls")"
: >"$STUB/calls"
probe pr view 8 -R acme/app >/dev/null 2>&1
assert_eq "an OWNER/REPO -R is github.com's, so the cool-down stops it" "" "$(cat "$STUB/calls")"
for r in www.github.com/acme/app https://github.com/acme/app https://u:p@www.GitHub.com/acme/app.git ssh://git@github.com:22/acme/app.git git@github.com:acme/app.git; do
  probe pr list --repo "$r" >/dev/null 2>&1
  probe pr list "--repo=$r" >/dev/null 2>&1
done
assert_eq "a github.com URL or www. host --repo is github.com's, so the cool-down stops it" "" "$(cat "$STUB/calls")"
for r in https://ghe.example.com/acme/app ssh://git@ghe.example.com:22/acme/app.git git@ghe.example.com:acme/app.git; do
  probe pr list -R "$r" >/dev/null 2>&1
done
assert_eq "github.com's cool-down stops no read to another host's URL" 3 "$(wc -l <"$STUB/calls" | tr -d ' ')"
printf ratelimit >"$STUB/mode"
RESET=$((now + 120)) probe api --hostname ghe.example.com repos/acme/app/pulls/9 >/dev/null 2>&1
if [[ -e "$ST/cooldown-core-ghe.example.com" ]]; then ok "a limit on another host: its own cool-down file"; else bad "a limit on another host: its own cool-down file: missing $ST/cooldown-core-ghe.example.com"; fi

fresh
now=$(date -u +%s)
printf secondary >"$STUB/mode"
RESET=$((now - 10)) RETRY=30 probe api repos/acme/app/pulls/7 >/dev/null 2>&1
read -r until _ <"$ST/cooldown-core"
within "retry-after: the cool-down lasts the Retry-After" "$ST/cooldown-core" $((now + 30)) $((now + 31))
assert_eq "secondary-cools-all: a secondary limit cools down every pool with one epoch" "$until $until $until $until" \
  "$(for p in core graphql search code_search; do read -r u _ <"$ST/cooldown-$p" && printf '%s ' "$u"; done | sed 's/ $//')"

fresh
now=$(date -u +%s)
printf secondary >"$STUB/mode"
DELAY=2 RESET=$((now - 10)) RETRY=30 probe api repos/acme/app/pulls/7 >/dev/null 2>&1
within "retry-after-slow: the Retry-After counts from the answer, not from the call" "$ST/cooldown-core" $((now + 32)) $(($(date -u +%s) + 30))

fresh
now=$(date -u +%s)
printf ratelimit >"$STUB/mode"
DELAY=3 RESET=$((now + 3)) probe api repos/acme/app/pulls/7 >/dev/null 2>"$TEST_TMPDIR/err"
assert_eq "reset-during-call: the refusal is logged as rate limited" 403-ratelimited "$(log_field 1 5)"
assert_absent "reset-during-call: no pause is announced" "$(cat "$TEST_TMPDIR/err")" pause
: >"$STUB/mode"
probe api repos/acme/app/pulls/8 >/dev/null 2>&1
assert_exit "reset-during-call: a window that reset before the answer stops no later read" 0 "$?"

reads() { XDG_STATE_HOME="$STATE_HOME" PATH="$STUB_PATH" "$BASH" "$READS" "$@"; }

fresh
now=$(date -u +%s)
printf bare >"$STUB/mode"
probe api repos/acme/app/pulls/7 >/dev/null 2>&1
within "default-900: a refusal with no rate-limit headers cools down 900 s" "$ST/cooldown-core" $((now + 900)) $((now + 901))
within "default-900: with no headers to name its pool, it cools down every pool" "$ST/cooldown-graphql" $((now + 900)) $((now + 901))

fresh
now=$(date -u +%s)
printf ratelimit >"$STUB/mode"
RESOURCE=search RESET=$((now - 10)) probe api 'search/issues?q=x' >/dev/null 2>&1
within "search-61: a search limit past its reset cools down 61 s" "$ST/cooldown-search" $((now + 61)) $((now + 62))
: >"$STUB/mode"
: >"$STUB/calls"
probe api repos/acme/app/pulls/7 >/dev/null 2>&1
assert_exit "pool-isolation: a search cool-down leaves core reads running" 0 "$?"
probe api 'search/issues?q=y' >/dev/null 2>&1
assert_exit "pool-isolation: the search cool-down stops search reads" 75 "$?"
assert_eq "pool-isolation: only the core read reached gh" "api -i repos/acme/app/pulls/7" "$(cat "$STUB/calls")"

fresh
now=$(date -u +%s)
mkdir -p "$ST"
printf '%s 300\n' $((now - 400)) >"$ST/secondary-last"
printf secondary >"$STUB/mode"
RESET=$((now - 10)) RETRY=30 probe api repos/acme/app/pulls/7 >/dev/null 2>&1
within "secondary-doubling: a repeat after the last 300 s cool-down ended cools down 600 s" "$ST/cooldown-core" $((now + 600)) $((now + 601))
within "secondary-doubling: the repeat is stored as the last cool-down" "$ST/secondary-last" "$now" $((now + 1))

fresh
now=$(date -u +%s)
mkdir -p "$ST"
printf '%s 300\n' $((now - 400)) >"$ST/secondary-last"
printf secondary >"$STUB/mode"
DELAY=3 RESET=$((now + 3)) probe api repos/acme/app/pulls/7 >/dev/null 2>&1
within "secondary-doubling: a primary reset that passes during the call keeps the 600 s" "$ST/cooldown-core" $((now + 603)) $((now + 605))

fresh
now=$(date -u +%s)
mkdir -p "$ST"
printf '%s 300\n' $((now - 10)) >"$ST/secondary-last"
printf secondary >"$STUB/mode"
RESET=$((now - 10)) RETRY=30 probe api repos/acme/app/pulls/7 >/dev/null 2>&1
within "secondary-concurrent: a refusal during the last cool-down does not double it" "$ST/cooldown-core" $((now + 30)) $((now + 31))
assert_eq "secondary-concurrent: the last cool-down stays as stored" "$((now - 10)) 300" "$(cat "$ST/secondary-last")"

fresh
now=$(date -u +%s)
printf server >"$STUB/mode"
REMAINING=3000 RETRY=20 probe api repos/acme/app/pulls/7 >/dev/null 2>&1
within "server-error: a first hold lasts the 60 s floor over a shorter Retry-After" "$ST/cooldown-core" $((now + 60)) $((now + 61))
assert_contains "server-error: the cool-down's tag says server error" "$(cat "$ST/cooldown-core")" probe.sh_server-error
assert_eq "server-error: logged as a server error" 503-server-error "$(log_field 1 5)"
read -r se_start se_chain _ <"$ST/server-error-last"
assert_eq "server-error: the chain records its start and length" "60" "$se_chain"
printf server >"$STUB/mode"
REMAINING=3000 RETRY=20 GHX_SE_PASS=1 probe api repos/acme/app/pulls/7 >/dev/null 2>&1
within "server-error: a sighting during the hold does not double it" "$ST/cooldown-core" $((now + 60)) $((now + 61))
REMAINING=3000 RETRY=300 GHX_SE_PASS=1 probe api repos/acme/app/pulls/7 >/dev/null 2>&1
within "server-error: a later named time during the hold extends it" "$ST/cooldown-core" $((now + 300)) $((now + 301))
assert_eq "server-error: an extension keeps the chain length" "$se_start 60" "$(cut -d' ' -f1,2 "$ST/server-error-last")"

fresh
now=$(date -u +%s)
mkdir -p "$ST"
printf '%s 60 %s\n' $((now - 100)) $((now - 40)) >"$ST/server-error-last"
printf server >"$STUB/mode"
REMAINING=3000 RETRY=20 probe api repos/acme/app/pulls/7 >/dev/null 2>&1
within "server-error-doubles: a new hold within an hour of the last one doubles it" "$ST/cooldown-core" $((now + 120)) $((now + 121))
printf '%s 600 %s\n' $((now - 1000)) $((now - 400)) >"$ST/server-error-last"
rm -f "$ST"/cooldown*
REMAINING=3000 RETRY=20 probe api repos/acme/app/pulls/7 >/dev/null 2>&1
within "server-error-cap: doubling stops at 900 s" "$ST/cooldown-core" $((now + 900)) $((now + 901))
printf '%s 600 %s\n' $((now - 4000)) $((now - 3400)) >"$ST/server-error-last"
rm -f "$ST"/cooldown*
REMAINING=3000 RETRY=20 probe api repos/acme/app/pulls/7 >/dev/null 2>&1
within "server-error-restart: a hold over an hour after the last one starts at the floor" "$ST/cooldown-core" $((now + 60)) $((now + 61))

fresh
mkdir -p "$ST"
printf '%s probe.sh_server-error\n' $(($(date -u +%s) + 600)) >"$ST/cooldown-core"
probe api repos/acme/app/pulls/7 >/dev/null 2>&1
assert_exit "se-pass: a server-error hold stops a call" 75 "$?"
GHX_SE_PASS=1 probe api repos/acme/app/pulls/7 >/dev/null 2>&1
assert_exit "se-pass: GHX_SE_PASS=1 passes a server-error hold" 0 "$?"
printf '%s probe.sh\n' $(($(date -u +%s) + 600)) >"$ST/cooldown-core"
GHX_SE_PASS=1 probe api repos/acme/app/pulls/7 >/dev/null 2>&1
assert_exit "se-pass: GHX_SE_PASS=1 never passes a rate-limit hold" 75 "$?"

fresh
now=$(date -u +%s)
printf server >"$STUB/mode"
REMAINING=3000 RETRY=300 probe api repos/acme/app/pulls/7 >/dev/null 2>&1
printf ratelimit >"$STUB/mode"
RESET=$((now + 100)) GHX_SE_PASS=1 probe api repos/acme/app/pulls/7 >/dev/null 2>&1
assert_eq "se-pass-retag: a rate limit inside a longer server-error hold keeps the later epoch, tagged rate limit" \
  "$(head -c 10 "$ST/cooldown-core") probe.sh" "$(cat "$ST/cooldown-core")"
GHX_SE_PASS=1 probe api repos/acme/app/pulls/7 >/dev/null 2>&1
assert_exit "se-pass-retag: GHX_SE_PASS=1 no longer passes it" 75 "$?"

fresh
now=$(date -u +%s)
mkdir -p "$ST"
printf '%s probe.sh\n' $((now + 100)) >"$ST/cooldown-core"
printf 'HTTP/2.0 503 Service Unavailable\r\nX-Ratelimit-Remaining: 3000\r\nX-Ratelimit-Resource: core\r\nRetry-After: 300\r\n\r\n' >"$TEST_TMPDIR/h"
printf 'gh: HTTP 503: Service Unavailable\n' >"$TEST_TMPDIR/e"
reads --record 1 "$TEST_TMPDIR/e" "$TEST_TMPDIR/h" -- api repos/acme/app/pulls/7 2>/dev/null
within "se-pass-keep: a later server error over a live rate-limit hold extends it" "$ST/cooldown-core" $((now + 300)) $((now + 301))
assert_eq "se-pass-keep: the live rate-limit hold keeps its tag" probe.sh "$(cut -d' ' -f2 "$ST/cooldown-core")"
fresh
printf server >"$STUB/mode"
REMAINING=3000 probe api repos/acme/app/pulls/7 >/dev/null 2>&1
assert_file_absent "server-error: a 503 without Retry-After sets no cool-down" "$ST/cooldown-core"

VECTORS="$SCRIPT_DIR/../.shared-files/ci-workflows/.github/actions/setup-api-budget/rate-guard.vectors.json"
vector_body() { jq -j --arg n "$1" '.vectors[] | select(.name == $n) | .input.body | if type == "string" then . else tojson end' "$VECTORS"; }
GQL_REFUSAL=$(vector_body 'graphql RATE_LIMITED with no headers: graphql pool from the url, for an hour')

fresh
now=$(date -u +%s)
printf gqlbody >"$STUB/mode"
BODYTEXT=$GQL_REFUSAL \
  probe api graphql -f 'query=query Q { viewer { login } }' >/dev/null 2>&1
within "graphql-body: a 200 whose body says RATE_LIMITED cools down the graphql pool" "$ST/cooldown-graphql" $((now + 900)) $((now + 901))
assert_file_absent "graphql-body: core keeps running" "$ST/cooldown-core"
fresh
printf gqlbody >"$STUB/mode"
BODYTEXT='{"data":{"repository":{"issue":{"title":"API rate limit exceeded: abuse detection"}}}}' \
  probe api graphql -f 'query=query Q { viewer { login } }' >/dev/null 2>&1
assert_file_absent "graphql-body: rate-limit words in the data set no cool-down" "$ST/cooldown-graphql"
fresh
printf gqlbody >"$STUB/mode"
BODYTEXT='# a script that greps for RATE_LIMITED and "API rate limit exceeded"' \
  probe api -H 'Accept: application/vnd.github.raw' repos/acme/app/contents/x.sh >/dev/null 2>&1
assert_file_absent "raw-body: a body that is not JSON sets no cool-down, whatever words it carries" "$ST/cooldown-core"

fresh
mkdir -p "$ST"
printf 'not-an-epoch tag\n' >"$ST/cooldown-core"
probe api repos/acme/app/pulls/7 >/dev/null 2>"$TEST_TMPDIR/err"
assert_exit "malformed-75: a cool-down file that does not parse refuses the read" 75 "$?"
assert_eq "malformed-75: gh is not called" "" "$(cat "$STUB/calls")"
assert_contains "malformed-75: the message names a rate limit for grep-based callers" "$(cat "$TEST_TMPDIR/err")" "rate limit"
: >"$ST/cooldown-core"
probe api repos/acme/app/pulls/7 >/dev/null 2>&1
assert_exit "malformed-75: an empty cool-down file refuses the read" 75 "$?"
touch -d '2 hours ago' "$ST/cooldown-core"
probe api repos/acme/app/pulls/7 >/dev/null 2>&1
assert_exit "malformed-stale: a malformed file older than the cap counts as expired" 0 "$?"

fresh
now=$(date -u +%s)
mkdir -p "$ST"
printf '%s tag\r\n' $((now + 100)) >"$ST/cooldown-core"
probe api repos/acme/app/pulls/7 >/dev/null 2>"$TEST_TMPDIR/err"
assert_exit "malformed-crlf: a CRLF cool-down still stops reads" 75 "$?"
assert_contains "malformed-crlf: read as a cool-down, not as malformed" "$(cat "$TEST_TMPDIR/err")" "cool-down for"
printf '%s tag\r\n' $((now - 100)) >"$ST/cooldown-core"
probe api repos/acme/app/pulls/7 >/dev/null 2>&1
assert_exit "malformed-crlf: a CRLF cool-down that has ended lets reads through" 0 "$?"

fresh
now=$(date -u +%s)
mkdir -p "$ST"
printf '%s old-copy\n' $((now + 100)) >"$ST/cooldown"
probe api repos/acme/app/pulls/7 >/dev/null 2>&1
assert_exit "one-format: a file outside the pool-file format stops nothing" 0 "$?"

fresh
now=$(date -u +%s)
mkdir -p "$ST"
printf '%s seed\n' $((now - 100)) >"$ST/shared"
for p in core graphql search code_search; do ln -s "$ST/shared" "$ST/cooldown-$p"; done
printf secondary >"$STUB/mode"
RESET=$((now - 10)) RETRY=30 probe api repos/acme/app/pulls/7 >/dev/null 2>&1
assert_eq "one-epoch-per-event: every pool pointing at one file sees one cool-down line" 1 "$(wc -l <"$ST/shared" | tr -d ' ')"
within "one-epoch-per-event: that line is the event's epoch" "$ST/shared" $((now + 30)) $((now + 31))
assert_eq "one-epoch-per-event: the pool files stay links" 4 "$(find "$ST" -maxdepth 1 -type l -name 'cooldown-*' | wc -l | tr -d ' ')"

fresh
now=$(date -u +%s)
reads --gate -- api repos/acme/app/pulls/7
assert_exit "gate: no cool-down, exit 0" 0 "$?"
mkdir -p "$ST"
printf '%s gate.sh\n' $((now + 100)) >"$ST/cooldown-core"
reads --gate -- api repos/acme/app/pulls/7 2>/dev/null
assert_exit "gate: a core cool-down stops a core read" 75 "$?"
reads --gate -- issue edit 7 --add-label x 2>/dev/null
assert_exit "gate: a cool-down also stops a write a caller asks about" 75 "$?"
reads --gate -- api graphql -f 'query=query Q { viewer { login } }' 2>/dev/null
assert_exit "gate: a core cool-down leaves graphql running" 0 "$?"
assert_eq "gate: gh is never called" "" "$(cat "$STUB/calls")"
reads --gate api x 2>/dev/null
assert_exit "gate: argv without -- is a usage error" 2 "$?"

fresh
now=$(date -u +%s)
printf 'HTTP/2.0 403 Forbidden\r\nX-Ratelimit-Remaining: 0\r\nX-Ratelimit-Reset: %s\r\nX-Ratelimit-Resource: search\r\n\r\n' $((now + 50)) >"$TEST_TMPDIR/h"
printf 'gh: API rate limit exceeded (HTTP 403)\n' >"$TEST_TMPDIR/e"
GHX_TAG=gate.sh reads --record 1 "$TEST_TMPDIR/e" "$TEST_TMPDIR/h" -- api --hostname ghe.example.com 'search/issues?q=x' 2>/dev/null
assert_exit "record-argv: recording exits 0" 0 "$?"
within "record-argv: the cool-down is the argv's host and the headers' pool" "$ST/cooldown-search-ghe.example.com" $((now + 50)) $((now + 50))
assert_eq "record-argv: gh is not called" "" "$(cat "$STUB/calls")"
assert_eq "record-argv: logged under the caller's tag" "gate.sh 403-ratelimited" "$(log_field 1 2) $(log_field 1 5)"

fresh
now=$(date -u +%s)
printf 'HTTP/2.0 200 OK\r\n\r\n' >"$TEST_TMPDIR/h"
printf '%s' "$GQL_REFUSAL" >"$TEST_TMPDIR/b"
reads --record 0 /dev/null "$TEST_TMPDIR/h" "$TEST_TMPDIR/b" -- api graphql -f 'query=query Q { viewer { login } }' 2>/dev/null
within "record-body: a GraphQL body refusal cools down the graphql pool" "$ST/cooldown-graphql" $((now + 900)) $((now + 901))
fresh
reads --record 0 /dev/null -- pr view 7 2>/dev/null
assert_exit "record-argv: a success recorded with no headers exits 0" 0 "$?"
assert_eq "record-argv: and logs it as ok" ok "$(log_field 1 5)"

if [[ -r $VECTORS ]] && command -v jq >/dev/null; then
  out=$("$BASH" -c '
    source "$1" || exit 1
    vf=$2 d=$3 failed=0
    now=$(jq .vector_now "$vf")
    n=$(jq ".vectors | length" "$vf")
    tf() { (($1)) && echo true || echo false; }
    for ((i = 0; i < n; i++)); do
      jq -r ".vectors[$i].input | \"HTTP/2.0 \(.status)\", (.headers | to_entries[] | \"\(.key): \(.value)\")" "$vf" >"$d/vh"
      jq -j ".vectors[$i].input.body | if type == \"string\" then . else tojson end" "$vf" >"$d/vb"
      hdrs <"$d/vh"
      decide "$(jq -r ".vectors[$i].input.url" "$vf")" "$d/vb" "" "$now" 60 3600
      got="[$(tf "$latched"),$(tf "$low"),${src:+\"$src\"},${until:-null},${pool:+\"$pool\"}]"
      got=${got//,,/,null,}
      got=${got//,]/,null]}
      want=$(jq -c ".vectors[$i].expect | [.latched, .low, .reset_source, .reset, .pool]" "$vf")
      if [[ $(jq ".vectors[$i] | has(\"server_error\")" "$vf") == true ]]; then
        got+=" $(tf "$server")" want+=" $(jq ".vectors[$i].server_error" "$vf")"
      fi
      [[ $got == "$want" ]] || { failed=$((failed + 1)) && echo "vector failed: $(jq -r ".vectors[$i].name" "$vf"): got $got, want $want"; }
    done
    echo "vectors=$n failed=$failed"' _ "$READS" "$VECTORS" "$TEST_TMPDIR")
  printf '%s\n' "$out"
  assert_eq "vectors: gh-reads.sh passes every rate-guard vector" "vectors=$(jq '.vectors | length' "$VECTORS") failed=0" "$(tail -1 <<<"$out")"
else
  bad "vectors: $VECTORS or jq is missing"
fi

fresh
probe api repos/acme/app/pulls/7 >/dev/null 2>&1
assert_eq "log-v1-name: the first line names the format" "#gh-calls v1" "$(head -1 "$LOG")"
assert_eq "log-columns: a v1 line has thirteen columns" 13 "$(awk -F'\t' '!/^#/ {print NF; exit}' "$LOG")"
assert_eq "log-columns: caller, kind, path, status, cache, resource, remaining, reset, used, host, tokenkey" \
  "probe.sh rest repos/acme/app/pulls/7 200 store core 3278 1795975242 1722 github.com -" \
  "$(awk -F'\t' '!/^#/ {print $2, $3, $4, $5, $6, $7, $8, $9, $10, $12, $13; exit}' "$LOG")"
if [[ $(log_field 1 11) =~ ^[0-9]+$ ]]; then ok "log-columns: ms is a number"; else bad "log-columns: ms is a number: got '$(log_field 1 11)'"; fi
assert_file_absent "one-log: no v0 call log" "$ST/gh-calls.log"

fresh
now=$(date -u +%s)
probe api repos/acme/app/pulls/7 >/dev/null 2>&1
: >"$STUB/calls"
RESET=$((now + 600)) probe api repos/acme/app/pulls/8 >/dev/null 2>&1
: >"$STUB/calls"
out=$(reads --budget 2>&1)
assert_exit "budget-no-call: --budget exits 0" 0 "$?"
assert_eq "budget-no-call: gh is not called" "" "$(cat "$STUB/calls")"
assert_eq "budget-no-call: the last logged answer for this host and token" \
  "core remaining=3278 reset=$((now + 600)) at=$(log_field 2 1)" "$out"
assert_contains "budget-per-token: another token has no logged answer" \
  "$(GH_TOKEN=other-token reads --budget 2>&1)" "remaining=unknown"
assert_contains "budget-per-token: another host has no logged answer" \
  "$(reads --budget core --host ghe.example.com 2>&1)" "remaining=unknown (no logged answer for ghe.example.com -)"
RESET=$((now - 5)) probe api repos/acme/app/pulls/9 >/dev/null 2>&1
assert_contains "budget-per-token: a window already reset is unknown" \
  "$(reads --budget 2>&1)" "window reset at $((now - 5))"
RESET=$((now + 600)) GH_ENTERPRISE_TOKEN=ent-a probe api --hostname ghe.example.com repos/acme/app/pulls/7 >/dev/null 2>&1
assert_contains "budget-per-token: an enterprise host keys on GH_ENTERPRISE_TOKEN" \
  "$(GH_ENTERPRISE_TOKEN=ent-b reads --budget core --host ghe.example.com 2>&1)" "remaining=unknown"
assert_contains "budget-per-token: the same enterprise token finds its answer" \
  "$(GH_ENTERPRISE_TOKEN=ent-a reads --budget core --host ghe.example.com 2>&1)" "core remaining=3278"
assert_eq "budget-no-call: no writable state folder still answers" "core remaining=unknown (no writable state folder)" \
  "$(HOME='' XDG_STATE_HOME='' "$BASH" "$READS" --budget 2>&1)"
reads --budget core extra >/dev/null 2>&1
assert_exit "budget-no-call: a stray argument is a usage error" 2 "$?"

fresh
mkdir -p "$TEST_TMPDIR/old"
printf '#!/usr/bin/env bash\nreads_version=1\n' >"$TEST_TMPDIR/old/gh-reads.sh"
mkdir -p "$ST"
printf '%s\n' "$TEST_TMPDIR/old/gh-reads.sh" >"$ST/gh-reads.path"
probe api repos/acme/app/pulls/7 >/dev/null 2>&1
assert_eq "path-pointer-newest: a newer copy replaces an older one in the pointer" "$READS" "$(cat "$ST/gh-reads.path")"
printf '#!/usr/bin/env bash\nreads_version=99\n' >"$TEST_TMPDIR/old/gh-reads.sh"
printf '%s\n' "$TEST_TMPDIR/old/gh-reads.sh" >"$ST/gh-reads.path"
rm -f "$ST/.upkeep"
probe api repos/acme/app/pulls/7 >/dev/null 2>&1
assert_eq "path-pointer-newest: an older copy leaves a newer one in the pointer" "$TEST_TMPDIR/old/gh-reads.sh" "$(cat "$ST/gh-reads.path")"
rm -f "$TEST_TMPDIR/old/gh-reads.sh" "$ST/.upkeep"
probe api repos/acme/app/pulls/7 >/dev/null 2>&1
assert_eq "path-pointer-newest: a recorded copy that is gone is replaced" "$READS" "$(cat "$ST/gh-reads.path")"

fresh
mkdir -p "$ST/gh-etag"
: >"$ST/gh-etag/stale"
touch -d '2 days ago' "$ST/gh-etag/stale"
: >"$ST/gh-etag/recent"
seq 20001 >"$LOG"
probe api repos/acme/app/pulls/7 >/dev/null 2>&1
assert_file_absent "upkeep: a cached answer unused for 24 h is removed" "$ST/gh-etag/stale"
if [[ -e "$ST/gh-etag/recent" ]]; then ok "upkeep: a recent cached answer stays"; else bad "upkeep: a recent cached answer stays: missing $ST/gh-etag/recent"; fi
assert_eq "upkeep: a log past 20000 lines keeps the format line, its newest 10000, then this call's line" 10002 "$(wc -l <"$LOG" | tr -d ' ')"
assert_eq "upkeep: the kept lines are the newest" 10002 "$(sed -n 2p "$LOG")"
rm -f "$ST/.upkeep"
seq 150 >"$LOG"
GHX_LOG_MAX_LINES=100 GHX_LOG_KEEP_LINES=500 probe api repos/acme/app/pulls/7 >/dev/null 2>&1
assert_eq "upkeep-keep-clamp: log_keep_lines above log_max_lines keeps the format line, log_max_lines, then this call's line" 102 "$(wc -l <"$LOG" | tr -d ' ')"

REST_URL='repos/octocat/Hello-World/branches?per_page=2'
REST_P2='https://api.github.com/repositories/1296269/branches?per_page=2&page=2'
GQL_Q='query($endCursor:String){repository(owner:"octocat",name:"Hello-World"){refs(refPrefix:"refs/heads/",first:2,after:$endCursor){nodes{name} pageInfo{hasNextPage endCursor}}}}'
pages() { fresh && echo pages >"$STUB/mode"; }

pages
out=$(probe api "$REST_URL" --paginate)
assert_eq "paginate-link: page 2 follows the Link header, one guarded call per page" \
  "$(printf 'api -i %s\napi -i %s' "$REST_URL" "$REST_P2")" "$(cat "$STUB/calls")"
assert_eq "paginate-link: one log line per page" "200 store $REST_URL|200 store $REST_P2" \
  "$(awk -F'\t' '!/^#/ {printf "%s%s %s %s", (n++ ? "|" : ""), $5, $6, $4}' "$LOG")"
assert_eq "paginate-rest-shape: the output equals real gh's --paginate output" "$(cat "$FIXTURES/paginate-rest.out")" "$out"

: >"$STUB/calls"
out=$(probe api "$REST_URL" --paginate)
assert_eq "per-page conditional GET: each page sends its own stored ETag" 2 "$(grep -c 'If-None-Match: W/' "$STUB/calls")"
assert_eq "per-page conditional GET: two 304s replay both pages and their link" "$(cat "$FIXTURES/paginate-rest.out")" "$out"

pages
out=$(probe api "$REST_URL" --paginate --slurp)
assert_eq "paginate-slurp-shape: REST --slurp equals real gh's output" "$(cat "$FIXTURES/paginate-rest-slurp.out")" "$out"
pages
out=$(probe api graphql --paginate --slurp -f "query=$GQL_Q")
assert_eq "paginate-slurp-shape: GraphQL --slurp equals real gh's output" "$(cat "$FIXTURES/paginate-gql-slurp.out")" "$out"

pages
out=$(probe api graphql --paginate -f "query=$GQL_Q")
assert_eq "paginate-cursor: page 2 sends the endCursor of page 1" \
  "$(printf 'api -i graphql -f query=%s\napi -i graphql -f query=%s -f endCursor=Mg' "$GQL_Q" "$GQL_Q")" "$(cat "$STUB/calls")"
assert_eq "paginate-graphql-shape: the output equals real gh's --paginate output" "$(cat "$FIXTURES/paginate-gql.out")" "$out"

pages
out=$(probe api graphql --paginate -f "query=$GQL_Q" -F endCursor=null)
assert_eq "paginate-cursor: a caller's starting cursor goes on page 1 and is replaced on page 2" \
  "$(printf 'api -i graphql -f query=%s -F endCursor=null\napi -i graphql -f query=%s -f endCursor=Mg' "$GQL_Q" "$GQL_Q")" "$(cat "$STUB/calls")"

pages
NOJQ="$TEST_TMPDIR/nojq"
mkdir -p "$NOJQ"
declare -A seen=([jq]=1)
links=()
for f in /usr/bin/* /bin/*; do
  [[ -z ${seen[${f##*/}]-} ]] || continue
  seen[${f##*/}]=1
  links+=("$f")
done
ln -s "${links[@]}" "$NOJQ/"
out=$(XDG_STATE_HOME="$STATE_HOME" PATH="$STUB/bin:$NOJQ" "$BASH" "$PROBE" "$SEAM" api graphql --paginate -f "query=$GQL_Q")
assert_eq "paginate-cursor without jq: GraphQL keeps gh's own --paginate rather than stop after page 1" \
  "api graphql --paginate -f query=$GQL_Q" "$(cat "$STUB/calls")"

fresh
out=$(XDG_STATE_HOME="$STATE_HOME" PATH="$STUB/bin:$NOJQ" "$BASH" "$PROBE" "$SEAM" api repos/acme/app/pulls/7 2>&1)
assert_exit "no-jq REST read: the read succeeds" 0 "$?"
assert_eq "no-jq REST read: the caller gets the body" "$BODY" "$out"
assert_eq "no-jq REST read: a JSON reply that cannot be checked is not stored" "- " "$(log_field 1 6) $(find "$ST/gh-etag" -type f 2>/dev/null)"

pages
probe api repos/octocat/Hello-World/branches --paginate >/dev/null
assert_eq "paginate-per-page: a REST read without per_page asks for 100, as gh's own pager does" \
  "api -i repos/octocat/Hello-World/branches?per_page=100" "$(head -1 "$STUB/calls")"

pages
out=$(GHX_PAGE_CAP=1 probe api "$REST_URL" --paginate 2>"$TEST_TMPDIR/err")
assert_exit "page-cap-fails: more pages than the cap fails" 1 "$?"
assert_eq "page-cap-fails: nothing printed rather than part of the answer" "" "$out"
assert_eq "page-cap-fails: the cap is named" 1 "$(grep -c 'page cap' "$TEST_TMPDIR/err")"
assert_eq "page-cap-fails: no page past the cap is fetched" 1 "$(wc -l <"$STUB/calls" | tr -d ' ')"

pages
mkdir -p "$ST"
out=$(HOLD_AFTER_P1="$ST/cooldown-core" probe api "$REST_URL" --paginate 2>"$TEST_TMPDIR/err")
assert_exit "between-pages-cooldown: a cool-down set after page 1 stops page 2 with 75" 75 "$?"
assert_eq "between-pages-cooldown: page 2 is not fetched" 1 "$(wc -l <"$STUB/calls" | tr -d ' ')"
assert_eq "between-pages-cooldown: nothing printed" "" "$out"

pages
out=$(probe api "$REST_URL" --paginate --jq '.[].name')
assert_eq "paginate-jq-passthrough: gh's own --paginate gets the arguments unchanged" \
  "api $REST_URL --paginate --jq .[].name" "$(cat "$STUB/calls")"
assert_eq "paginate-jq-passthrough: the output equals real gh's" "$(cat "$FIXTURES/paginate-rest-jq.out")" "$out"
assert_eq "paginate-jq-passthrough: the call is recorded" "ok $REST_URL" \
  "$(awk -F'\t' '!/^#/ {print $5, $4}' "$LOG")"

fresh
: >"$STATE_HOME"
out=$(probe api repos/acme/app/pulls/7 2>&1)
assert_exit "fallback, state folder cannot be made: the call still succeeds" 0 "$?"
assert_eq "fallback, state folder cannot be made: plain gh with the arguments unchanged" "api repos/acme/app/pulls/7" "$(cat "$STUB/calls")"
rm -f "$STATE_HOME"

fresh
if dash_bin=$(type -P dash); then
  XDG_STATE_HOME="$STATE_HOME" PATH="$STUB_PATH" "$dash_bin" "$READS" api repos/acme/app/pulls/7 >/dev/null 2>&1
  assert_eq "fallback, a shell older than bash 4: plain gh with the arguments unchanged" "api repos/acme/app/pulls/7" "$(cat "$STUB/calls")"
  assert_file_absent "fallback, a shell older than bash 4: no call log" "$LOG"
else
  echo "skip: fallback, a shell older than bash 4 (dash is not installed)"
fi

PROJ="$TEST_TMPDIR/cfg-project"
CONV="$PROJ/docs/conventions"
mkdir -p "$CONV"
git -C "$PROJ" init -q
cfg() { XDG_STATE_HOME="$STATE_HOME" CLAUDE_PROJECT_DIR="$PROJ" "$BASH" "$READS" --config "$@"; }
cfg_reset() {
  rm -rf "${STATE_HOME:?}" "${CONV:?}"/github-access.*
}

cfg_reset
printf 'page_cap: 7\nbin: %s\nstate_dir: /tmp/team-state\n' "$BASH" >"$CONV/github-access.yaml"
out=$(cfg page_cap 2>"$TEST_TMPDIR/err")
err=$(cat "$TEST_TMPDIR/err")
assert_eq "config-team-layer: the team file sets page_cap" "page_cap	7	team	$CONV/github-access.yaml" "$out"
assert_eq "config-team-layer: a committed file never picks an executable or the state folder" \
  "gh default|$STATE_HOME/source-control default" \
  "$(cfg bin state_dir 2>/dev/null | awk -F'\t' '{printf "%s%s %s", s, $2, $3; s = "|"}')"
assert_contains "config-team-layer: each ignored file key is named" "$err" "bin names a path or command"
assert_contains "config-team-layer: each ignored file key is named (state_dir)" "$err" "state_dir names a path or command"
assert_contains "config-cached: a cached run names the ignored key again" "$(cfg page_cap 2>&1 >/dev/null)" "bin names a path or command"

cfg_reset
printf 'bin: %s\ncooldown_file: %s/.bashrc\n' "$BASH" "$TEST_TMPDIR" >"$CONV/github-access.local.yaml"
assert_eq "config-env-only-paths: no file in the checkout, personal one included, picks a command or a path" \
  "gh default| default" \
  "$(cfg bin cooldown_file 2>/dev/null | awk -F'\t' '{printf "%s%s %s", s, $2, $3; s = "|"}')"
assert_eq "config-env-only-paths: GHX_COOLDOWN_FILE sets it" "$TEST_TMPDIR/cdf env GHX_COOLDOWN_FILE" \
  "$(GHX_COOLDOWN_FILE="$TEST_TMPDIR/cdf" cfg cooldown_file 2>/dev/null | cut -f2-4 | tr '\t' ' ')"

cfg_reset
printf 'cooldown_default_s: 1\ncooldown_search_s: 5\ncooldown_cap_s: 60\npage_cap: 9999999\n' >"$CONV/github-access.yaml"
assert_eq "config-safety-floors: a settings file can lengthen cool-downs, never shorten them, and keeps page_cap to 6 digits" \
  "900 default|61 default|3600 default|100 default" \
  "$(cfg cooldown_default_s cooldown_search_s cooldown_cap_s page_cap 2>/dev/null | awk -F'\t' '{printf "%s%s %s", s, $2, $3; s = "|"}')"
assert_eq "config-safety-floors: the environment may still shorten one" "30 env" \
  "$(GHX_COOLDOWN_DEFAULT_S=30 cfg cooldown_default_s 2>/dev/null | cut -f2,3 | tr '\t' ' ')"

cfg_reset
assert_eq "config-invalid-dropped: a bin that cannot run drops to gh" "gh default" "$(GHX_BIN=/no/such/gh cfg bin 2>/dev/null | cut -f2,3 | tr '\t' ' ')"

cfg_reset
printf 'page_cap: 7\n' >"$CONV/github-access.yaml"
printf '# x\n\n<!-- BEGIN GENERATED: convention-home -->\ndeclined\n<!-- END GENERATED: convention-home -->\n' >"$PROJ/AGENTS.md"
assert_eq "config-declined: a repository that declined a convention home reads no layer file" "100 default" \
  "$(cfg page_cap 2>/dev/null | cut -f2,3 | tr '\t' ' ')"
rm -f "$PROJ/AGENTS.md"

cfg_reset
printf 'page_cap: 7\ncooldown_default_s: 1200\n' >"$CONV/github-access.yaml"
printf 'page_cap: 9\ncooldown_search_s: 120\n' >"$CONV/github-access.local.yaml"
assert_eq "config-personal-wins: personal over team, key by key" \
  "page_cap 9 personal
cooldown_default_s 1200 team
cooldown_search_s 120 personal" "$(cfg page_cap cooldown_default_s cooldown_search_s | cut -f1-3 | tr '\t' ' ')"
assert_eq "config-personal-wins: the environment beats both" "page_cap 3 env GHX_PAGE_CAP" \
  "$(GHX_PAGE_CAP=3 cfg page_cap | tr '\t' ' ')"

cfg_reset
printf 'page_cap: 7\n' >"$CONV/github-access.yaml"
printf 'page_cap: lots\n' >"$CONV/github-access.local.yaml"
err=$(cfg page_cap 2>&1 >/dev/null)
assert_eq "config-invalid-dropped: an invalid personal value drops to the default, never the team value" \
  "page_cap 100 default" "$(cfg page_cap 2>/dev/null | cut -f1-3 | tr '\t' ' ')"
assert_contains "config-invalid-dropped: the file, key and value are named" "$err" \
  "$CONV/github-access.local.yaml: page_cap: lots is not valid"
err=$(GHX_COOLDOWN_CAP_S=-1 cfg cooldown_cap_s 2>&1 >/dev/null)
assert_contains "config-invalid-dropped: an invalid environment value is named too" "$err" "GHX_COOLDOWN_CAP_S=-1 is not a valid cooldown_cap_s"

cfg_reset
printf 'cooldown_search_s: 120\n' >"$CONV/github-access.local.yaml"
out=$(GHX_COOLDOWN_FILE="$TEST_TMPDIR/hub-stop" cfg)
assert_eq "config-provenance: every key is listed" 13 "$(wc -l <<<"$out" | tr -d ' ')"
assert_eq "config-provenance: each line names its layer" \
  "cooldown_file env GHX_COOLDOWN_FILE|cooldown_search_s personal $CONV/github-access.local.yaml" \
  "$(awk -F'\t' '$1 == "cooldown_file" || $1 == "cooldown_search_s" {printf "%s%s %s %s", s, $1, $3, $4; s = "|"}' <<<"$out")"
assert_exit "config-provenance: an unknown key is a usage error" 2 "$(
  cfg no_such_key >/dev/null 2>&1
  echo $?
)"

cfg_reset
printf 'page_cap: 7\n' >"$CONV/github-access.yaml"
cfg page_cap >/dev/null
printf 'page_cap: 8\n' >"$CONV/github-access.yaml"
touch -d '1 hour ago' "$CONV/github-access.yaml"
assert_eq "config-cached: an unchanged mtime answers from the cache" 7 "$(cfg page_cap | cut -f2)"
touch -d "@$(($(date +%s) + 60))" "$CONV/github-access.yaml"
assert_eq "config-cached: a newer layer file is read again" 8 "$(cfg page_cap | cut -f2)"
printf 'page_cap: 9\n' >"$CONV/github-access.local.yaml"
touch -d '1 hour ago' "$CONV/github-access.local.yaml"
assert_eq "config-cached: a layer file that appears is read, whatever its mtime" 9 "$(cfg page_cap | cut -f2)"

mkdir -p "$TEST_TMPDIR/partial" "$PROJ/docs/agents"
cp "$READS" "$TEST_TMPDIR/partial/gh-reads.sh"
printf 'page_cap: 7\n' >"$PROJ/docs/agents/github-access.yaml"
printf '# x\n\n<!-- BEGIN GENERATED: convention-home -->\nHome: `docs/agents`\n<!-- END GENERATED: convention-home -->\n' >"$PROJ/AGENTS.md"
for has in "no settings helper" yaml-subset.awk; do
  cfg_reset
  [[ ! -e "$SCRIPT_DIR/$has" ]] || cp "$SCRIPT_DIR/$has" "$TEST_TMPDIR/partial/"
  XDG_STATE_HOME="$STATE_HOME" CLAUDE_PROJECT_DIR="$PROJ" "$BASH" "$TEST_TMPDIR/partial/gh-reads.sh" --config page_cap >/dev/null 2>&1
  assert_eq "config-cached: a copy with $has beside it never caches its answer for the other copies" "7 team" \
    "$(cfg page_cap | cut -f2,3 | tr '\t' ' ')"
done
rm -f "$PROJ/AGENTS.md"

HUB_CAPTURED_LINE='1795951520 token-headroom'
HUB="$TEST_TMPDIR/owner-token-stop"
hubq() { XDG_STATE_HOME="$STATE_HOME" GHX_COOLDOWN_FILE="$HUB" PATH="$STUB_PATH" "$BASH" "$PROBE" "$SEAM" "$@"; }

fresh
now=$(date -u +%s)
printf '%s\n' "$HUB_CAPTURED_LINE" >"$HUB"
hubq api repos/acme/app/pulls/7 >/dev/null 2>"$TEST_TMPDIR/err"
assert_eq "hub-line-cools-down: the captured hub line parses as an epoch, not a malformed file" 0 "$(grep -c 'does not read' "$TEST_TMPDIR/err")"
printf '%s %s\n' $((now + 300)) "${HUB_CAPTURED_LINE#* }" >"$HUB"
: >"$STUB/calls"
hubq api repos/acme/app/pulls/7 >/dev/null 2>"$TEST_TMPDIR/err"
assert_exit "hub-line-cools-down: the hub's line format with a later epoch cools down every pool" 75 "$?"
assert_eq "hub-line-cools-down: no call during the cool-down" "" "$(cat "$STUB/calls")"

fresh
rm -f "$HUB"
printf ratelimit >"$STUB/mode"
RESET=$((now + 500)) hubq api repos/acme/app/pulls/7 >/dev/null 2>&1
assert_eq "hub-line-no-pool: a cool-down writes '<epoch> <tag>' with no pool name in field 2" \
  "$((now + 500)) probe.sh" "$(cat "$HUB")"
assert_file_absent "hub-line-no-pool: no per-pool file beside the hub file" "$ST/cooldown-core"

fresh
printf '%s token-headroom\n' $((now + 300)) >"$HUB"
GH_TOKEN=lane-token hubq api repos/acme/app/pulls/7 >/dev/null 2>&1
assert_exit "hub-line-own-token: a call under another token is not stopped by the hub file" 0 "$?"

fresh
printf '%s token-headroom\n' $((now + 3000)) >"$HUB"
printf 'HTTP/2.0 403 Forbidden\r\nX-Ratelimit-Remaining: 0\r\nX-Ratelimit-Reset: %s\r\nX-Ratelimit-Resource: core\r\n\r\n' $((now + 500)) >"$TEST_TMPDIR/rl-headers"
GHX_COOLDOWN_FILE="$HUB" reads --record 1 /dev/null "$TEST_TMPDIR/rl-headers" -- api repos/acme/app/pulls/7 >/dev/null 2>&1
assert_eq "hub-line-keeps-later: a write never shortens a later epoch already there" \
  "$((now + 3000)) token-headroom" "$(cat "$HUB")"

[[ $FAIL -eq 0 ]] || exit 1
