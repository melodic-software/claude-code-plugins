#!/usr/bin/env bash
# test-scope: lib/fixtures/gh-reads/*

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SEAM="$SCRIPT_DIR/gh.sh"
READS="$SCRIPT_DIR/gh-reads.sh"
TEST_TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TEST_TMPDIR"' EXIT

# shellcheck source=hook-test-helpers.sh
source "$SCRIPT_DIR/hook-test-helpers.sh"
unset GHX_TAG GHX_ETAG GH_TOKEN GITHUB_TOKEN GH_HOST
export SOURCE_CONTROL_GH=reads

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
for a; do [[ $a == -i ]] && inc=1; done
# A captured answer with gh's own line endings: \n after the status line, \r\n after each header and the blank line,
# no newline after the body. A status argument makes a rate-limit answer from the same headers, with no body.
replay() {
  awk -v inc="$inc" -v status="${2:-}" -v reset="${RESET:-}" -v retry="${RETRY:-}" '
    NR == 1 { if (status != "") $0 = "HTTP/2.0 " status; if (inc) print; next }
    !body && $0 == "" { if (inc) { if (retry != "") printf "Retry-After: %s\r\n", retry; printf "\r\n" } body = 1; next }
    !body { if (reset != "" && $1 == "X-Ratelimit-Reset:") $0 = "X-Ratelimit-Reset: " reset
            if (status != "" && $1 == "X-Ratelimit-Remaining:") $0 = "X-Ratelimit-Remaining: 0"
            if (inc) printf "%s\r\n", $0; next }
    status == "" { printf "%s%s", (n++ ? "\n" : ""), $0 }' "$FIXTURES/$1.txt"
}
case $mode in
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
LOG="$ST/gh-calls.log"

fresh() {
  rm -rf "${STATE_HOME:?}"
  : >"$STUB/calls"
  : >"$STUB/mode"
}
probe() { XDG_STATE_HOME="$STATE_HOME" PATH="$STUB_PATH" "$BASH" "$PROBE" "$SEAM" "$@"; }
log_field() { awk -F'\t' -v n="$1" -v c="$2" 'NR == n {print $c}' "$LOG"; }

fresh
out=$(probe api repos/acme/app/pulls/7 2>&1)
assert_exit "reads: a REST read succeeds" 0 "$?"
assert_eq "reads: the read goes out with -i" "api -i repos/acme/app/pulls/7" "$(cat "$STUB/calls")"
assert_eq "reads: the caller gets the body without the headers" "$BODY" "$out"
assert_eq "reads: one log line with tag, kind, endpoint, status, cache, resource, used and reset" \
  "probe.sh rest repos/acme/app/pulls/7 200 store core 1722 1795975242" \
  "$(awk -F'\t' '{print $2, $3, $4, $5, $6, $7, $8, $9}' "$LOG")"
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
probe pr merge 7 --squash >/dev/null 2>&1
assert_eq "writes: plain gh with the arguments unchanged" \
  "api -X POST repos/acme/app/issues/7/comments -f body=hi
api graphql -f query=mutation { addStar(input: {}) { clientMutationId } }
api graphql --input $TEST_TMPDIR/m.json
pr merge 7 --squash" "$(cat "$STUB/calls")"
assert_file_absent "writes: no call log" "$LOG"

fresh
for form in -XPOST -fbody=hi -Fbody=hi --raw-field=body=hi --field=title=x "--input=$TEST_TMPDIR/m.json"; do
  probe api repos/acme/app/issues/7/comments "$form" >/dev/null 2>&1
done
probe api graphql '-fquery=mutation { addStar(input: {}) { clientMutationId } }' >/dev/null 2>&1
assert_eq "writes with the value attached to the flag: plain gh, no -i" \
  "api repos/acme/app/issues/7/comments -XPOST
api repos/acme/app/issues/7/comments -fbody=hi
api repos/acme/app/issues/7/comments -Fbody=hi
api repos/acme/app/issues/7/comments --raw-field=body=hi
api repos/acme/app/issues/7/comments --field=title=x
api repos/acme/app/issues/7/comments --input=$TEST_TMPDIR/m.json
api graphql -fquery=mutation { addStar(input: {}) { clientMutationId } }" "$(cat "$STUB/calls")"
assert_file_absent "writes with the value attached to the flag: no call log" "$LOG"
: >"$STUB/calls"
probe api -XGET repos/acme/app/pulls/7 >/dev/null 2>&1
probe api graphql '-fquery=query Q { viewer { login } }' >/dev/null 2>&1
assert_eq "reads with the value attached to the flag: read with -i" "api -i -XGET repos/acme/app/pulls/7
api -i graphql -fquery=query Q { viewer { login } }" "$(cat "$STUB/calls")"

fresh
probe pr view 7 --json state >/dev/null 2>&1
assert_eq "a view subcommand: arguments unchanged" "pr view 7 --json state" "$(cat "$STUB/calls")"
assert_eq "a view subcommand: logged as a read with no rate-limit headers" "pr view ok -" \
  "$(awk -F'\t' '{print $4, $5, $7}' "$LOG")"

fresh
out=$(SOURCE_CONTROL_GH='' probe api repos/acme/app/pulls/7 2>&1)
assert_eq "unset SOURCE_CONTROL_GH: plain gh with the arguments unchanged" "api repos/acme/app/pulls/7" "$(cat "$STUB/calls")"
assert_file_absent "unset SOURCE_CONTROL_GH: no call log" "$LOG"

fresh
out=$(SOURCE_CONTROL_GH=gh probe api repos/acme/app/pulls/7 2>&1)
assert_eq "opt-out SOURCE_CONTROL_GH=gh: plain gh with the arguments unchanged" "api repos/acme/app/pulls/7" "$(cat "$STUB/calls")"
assert_silent "opt-out SOURCE_CONTROL_GH=gh: no warning" "$(printf '%s\n' "$out" | grep -vxF "$BODY")"
assert_file_absent "opt-out SOURCE_CONTROL_GH=gh: no call log" "$LOG"

fresh
cat >"$TEST_TMPDIR/named-gh" <<EOF
#!$BASH
printf '%s\n' "named \$*" >>"\$STUB/calls"
EOF
chmod +x "$TEST_TMPDIR/named-gh"
SOURCE_CONTROL_GH="$TEST_TMPDIR/named-gh" probe api repos/acme/app/pulls/7 >/dev/null 2>&1
assert_eq "override SOURCE_CONTROL_GH=<path>: that command gets the arguments unchanged" "named api repos/acme/app/pulls/7" "$(cat "$STUB/calls")"
assert_file_absent "override SOURCE_CONTROL_GH=<path>: no call log" "$LOG"

fresh
now=$(date -u +%s)
printf ratelimit >"$STUB/mode"
RESET=$((now + 120)) probe api repos/acme/app/pulls/7 >/dev/null 2>"$TEST_TMPDIR/err"
assert_exit "primary rate limit: the caller sees gh's failure" 1 "$?"
read -r until _ <"$ST/cooldown"
if ((until >= now + 121 && until <= now + 123)); then ok "primary rate limit: the cool-down runs to the answer's reset"; else
  bad "primary rate limit: the cool-down runs to the answer's reset: expected $((now + 121)), got $until"
fi
assert_eq "primary rate limit: logged as rate limited" 403-ratelimited "$(log_field 1 5)"
: >"$STUB/calls"
: >"$STUB/mode"
probe api repos/acme/app/pulls/8 >/dev/null 2>"$TEST_TMPDIR/err"
assert_exit "during the cool-down: a read exits 75" 75 "$?"
assert_eq "during the cool-down: gh is not called" "" "$(cat "$STUB/calls")"
assert_eq "during the cool-down: the skip is logged" cooldown-skip "$(log_field 2 5)"
GH_TOKEN=other-token probe api repos/acme/app/pulls/8 >/dev/null 2>&1
assert_eq "another token's read is not held by this token's cool-down" "api -i repos/acme/app/pulls/8" "$(cat "$STUB/calls")"
: >"$STUB/calls"
probe api -X POST repos/acme/app/issues/7/comments -f body=hi >/dev/null 2>&1
assert_exit "during the cool-down: a write still runs" 0 "$?"
assert_eq "during the cool-down: the write reaches gh" "api -X POST repos/acme/app/issues/7/comments -f body=hi" "$(cat "$STUB/calls")"
: >"$STUB/calls"
probe api --hostname ghe.example.com repos/acme/app/pulls/8 >/dev/null 2>&1
probe auth status --hostname=GHE.example.com >/dev/null 2>&1
probe pr view 8 -R ghe.example.com/acme/app >/dev/null 2>&1
GH_HOST=ghe.example.com probe api repos/acme/app/pulls/8 >/dev/null 2>&1
assert_eq "github.com's cool-down holds no read to another host" "api -i --hostname ghe.example.com repos/acme/app/pulls/8
auth status --hostname=GHE.example.com
pr view 8 -R ghe.example.com/acme/app
api -i repos/acme/app/pulls/8" "$(cat "$STUB/calls")"
: >"$STUB/calls"
probe pr view 8 -R acme/app >/dev/null 2>&1
assert_eq "an OWNER/REPO -R is github.com's, so the cool-down holds it" "" "$(cat "$STUB/calls")"
printf ratelimit >"$STUB/mode"
RESET=$((now + 120)) probe api --hostname ghe.example.com repos/acme/app/pulls/9 >/dev/null 2>&1
if [[ -e "$ST/cooldown-ghe.example.com" ]]; then ok "a limit on another host: its own cool-down file"; else bad "a limit on another host: its own cool-down file: missing $ST/cooldown-ghe.example.com"; fi

fresh
now=$(date -u +%s)
printf secondary >"$STUB/mode"
RETRY=30 probe api repos/acme/app/pulls/7 >/dev/null 2>&1
read -r until _ <"$ST/cooldown"
if ((until >= now + 30 && until <= now + 32)); then ok "secondary limit with Retry-After: the cool-down lasts the Retry-After"; else
  bad "secondary limit with Retry-After: the cool-down lasts the Retry-After: expected $((now + 30)), got $until"
fi

fresh
mkdir -p "$ST/gh-etag"
: >"$ST/gh-etag/stale"
touch -d '2 days ago' "$ST/gh-etag/stale"
: >"$ST/gh-etag/recent"
seq 20001 >"$LOG"
probe api repos/acme/app/pulls/7 >/dev/null 2>&1
assert_file_absent "upkeep: a cached answer unused for 24 h is removed" "$ST/gh-etag/stale"
if [[ -e "$ST/gh-etag/recent" ]]; then ok "upkeep: a recent cached answer stays"; else bad "upkeep: a recent cached answer stays: missing $ST/gh-etag/recent"; fi
assert_eq "upkeep: a log past 20000 lines keeps its newest 10000, then this call's line" 10001 "$(wc -l <"$LOG" | tr -d ' ')"
assert_eq "upkeep: the kept lines are the newest" 10002 "$(head -1 "$LOG")"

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

[[ $FAIL -eq 0 ]] || exit 1
