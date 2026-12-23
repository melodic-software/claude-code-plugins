#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC="$SCRIPT_DIR/../skills/pull-request/scripts/monitor-poll.sh"

FAILED=0
CASE_NUM=0
# shellcheck source=test-helpers.sh
source "$SCRIPT_DIR/test-helpers.sh"

command -v jq >/dev/null 2>&1 || skip_suite "jq not available"

TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT
export TMPDIR="$TEST_TMPDIR"

BIN="$TEST_TMPDIR/bin"
mkdir -p "$BIN"

CHECKOUT="$TEST_TMPDIR/checkout"
git init -q "$CHECKOUT"
git -C "$CHECKOUT" remote add origin https://github.com/owner/repo.git
unset GH_REPO

PLUGIN="$TEST_TMPDIR/plugin"
mkdir -p "$PLUGIN/skills/pull-request/scripts" "$PLUGIN/scripts" "$PLUGIN/lib"
cp -p "$SRC" "$SCRIPT_DIR/../skills/pull-request/scripts/target-repo.sh" \
  "$SCRIPT_DIR/../skills/pull-request/scripts/pr-verify-run.jq" "$PLUGIN/skills/pull-request/scripts/"
export MP_FIXTURES="$SCRIPT_DIR/fixtures/monitor-poll"
cp -p "$SCRIPT_DIR/../lib/github-remote.sh" "$SCRIPT_DIR/../lib/gh.sh" \
  "$SCRIPT_DIR/../lib/gh-reads-checks.sh" "$SCRIPT_DIR/../lib/check-rollup.jq" "$PLUGIN/lib/"
POLL="$PLUGIN/skills/pull-request/scripts/monitor-poll.sh"
S7=7777777777777777777777777777777777777777
S8=8888888888888888888888888888888888888888

cat >"$BIN/gh" <<'STUB'
#!/usr/bin/env bash
# Stub gh. $FX holds poll (the counter), checks.<n> (JSON, or FAIL) per poll,
# merged_at (the poll number at which the PR reports MERGED), and optionally
# statuses.<n> (JSON) and comment_at (the poll from which one issue comment exists).
# Each conditional (-i) answer is logged to $FX/calls as "<poll> <status> <path>"; the check
# reads of lib/gh-reads-checks.sh are --paginate reads, answered in full and not logged.
set -u
args="$*"
inm="" prev=""
for a in "$@"; do
  [[ "$prev" == -H && "$a" == "If-None-Match: "* ]] && inm=${a#If-None-Match: }
  prev=$a
done
# reply <json>: what `gh api -i` prints for <json>. The ETag is a hash of the body, so an
# unchanged body answers a request naming it with 304 Not Modified, as GitHub does; gh then
# prints the headers only, says "gh: HTTP 304" on stderr and exits 1.
reply() {
  local tag
  tag="\"$(printf '%s' "$1" | cksum | cut -d' ' -f1)\""
  if [[ "$inm" == "$tag" ]]; then
    echo "$(cat "$FX/poll") 304 ${args##* }" >>"$FX/calls"
    printf 'HTTP/2.0 304 Not Modified\r\nEtag: %s\r\n\r\n' "$tag"
    echo "gh: HTTP 304" >&2
    exit 1
  fi
  echo "$(cat "$FX/poll") 200 ${args##* }" >>"$FX/calls"
  printf 'HTTP/2.0 200 OK\r\nEtag: %s\r\n' "$tag"
  [[ -n "${2:-}" ]] && printf 'Link: <%s>; rel="next", <%s>; rel="last"\r\n' "$2" "$2"
  printf '\r\n%s\n' "$1"
  exit 0
}
case "$args" in
  "repo set-default --view"*) echo "No default remote repository has been set." >&2 ;;
  "api --paginate "*)
    # gh api --paginate prints every page's body, one after another.
    n=$(cat "$FX/poll")
    case "$args" in
      *"/actions/runs?head_sha="*)
        [ "$(cat "$FX/fault.$n" 2>/dev/null)" = actions ] && { echo "boom: transient" >&2; exit 1; }
        # wfruns.<n>: the head's workflow runs, read from that poll on (the newest such file at or below n).
        wf='{"workflow_runs":[]}'
        for f in "$FX"/wfruns.*; do [ -e "$f" ] && [ "${f##*.}" -le "$n" ] && wf=$(cat "$f"); done
        echo "$wf" ;;
      *"/check-runs?"*)
        [ "$(cat "$FX/fault.$n" 2>/dev/null)" = ratelimit ] && { echo "API rate limit exceeded" >&2; exit 1; }
        # checks8.<n>: PR 8's check runs, read at its head.
        case "$args" in */commits/8888888888888888888888888888888888888888/*) cat "$FX/checks8.$n"; exit 0 ;; *) ;; esac
        if [ "$(cat "$FX/checks.$n")" = FAIL ]; then echo "boom: transient" >&2; exit 1; fi
        # checks.<n>.p2, when present, is a second page.
        cat "$FX/checks.$n"
        if [ -e "$FX/checks.$n.p2" ]; then cat "$FX/checks.$n.p2"; fi ;;
      *"/status?"*)
        [ "$(cat "$FX/fault.$n" 2>/dev/null)" = status ] && { echo "boom: transient" >&2; exit 1; }
        cat "$FX/statuses.$n" 2>/dev/null || echo '{"statuses":[]}' ;;
      *) exit 1 ;;
    esac ;;
  *"/pulls/7")
    n=$(($(cat "$FX/poll" 2>/dev/null || echo 0) + 1))
    echo "$n" >"$FX/poll"
    if [ "$n" -ge "$(cat "$FX/merged_at")" ]; then state=closed merged=true; else state=open merged=false; fi
    # head.<n>: the head SHA from that poll on (the newest such file at or below n); 7777... (S7) without one.
    sha=7777777777777777777777777777777777777777
    for f in "$FX"/head.*; do [ -e "$f" ] && [ "${f##*.}" -le "$n" ] && sha=$(cat "$f"); done
    reply "{\"state\":\"$state\",\"merged\":$merged,\"head\":{\"sha\":\"$sha\",\"ref\":\"feature\"},\"base\":{\"ref\":\"main\",\"repo\":{\"default_branch\":\"main\",\"full_name\":\"owner/repo\"}}}" ;;
  *"/pulls/8")
    # A second PR, read after PR 7 in each poll, so it shares the poll counter; head 8888... (S8).
    # closed8_at: the poll number at which it reports CLOSED (never without the file).
    state=open
    [ -e "$FX/closed8_at" ] && [ "$(cat "$FX/poll")" -ge "$(cat "$FX/closed8_at")" ] && state=closed
    reply "{\"state\":\"$state\",\"merged\":false,\"head\":{\"sha\":\"8888888888888888888888888888888888888888\",\"ref\":\"other\"},\"base\":{\"ref\":\"main\",\"repo\":{\"default_branch\":\"main\",\"full_name\":\"owner/repo\"}}}" ;;
  *"/contents/.github/workflows/pr-verify.yml"*)
    # no-verify: the base branch has no pr-verify workflow.
    if [ -e "$FX/no-verify" ]; then
      echo "$(cat "$FX/poll") 404 ${args##* }" >>"$FX/calls"
      printf 'HTTP/2.0 404 Not Found\r\n\r\n{"message":"Not Found"}\n'
      echo "gh: Not Found (HTTP 404)" >&2
      exit 1
    fi
    reply '{"path":".github/workflows/pr-verify.yml"}' ;;
  *"/actions/artifacts?name="*)
    # art/<name>: "<from poll> [<run id>]", the artifact by that exact name from that poll on,
    # shaped from the captured listing fixtures/monitor-poll/artifacts-pass-notes.json.
    name=${args##*name=} name=${name%%&*}
    live=0 run=5
    if [ -e "$FX/art/$name" ]; then
      read -r from run <"$FX/art/$name"
      run=${run:-5}
      [ "$(cat "$FX/poll")" -ge "$from" ] && live=1
    fi
    reply "$(jq -c --arg n "$name" --argjson r "$run" --argjson live "$live" \
      'if $live == 1 then .artifacts[0] |= (.name = $n | .workflow_run.id = $r) else .total_count = 0 | .artifacts = [] end' \
      "$MP_FIXTURES/artifacts-pass-notes.json")" ;;
  *"/actions/runs?head_sha="*)
    n=$(cat "$FX/poll")
    wf='{"workflow_runs":[]}'
    for f in "$FX"/wfruns.*; do [ -e "$f" ] && [ "${f##*.}" -le "$n" ] && wf=$(cat "$f"); done
    reply "$wf" ;;
  *"/check-runs/"[0-9]*)
    # One check run by id, as the poll's checks.<n> holds it.
    reply "$(jq -c --argjson id "${args##*/}" '.check_runs[] | select(.id == $id)' "$FX/checks.$(cat "$FX/poll")")" ;;
  *"/actions/runs/"[0-9]*)
    # The captured pr-verify run fixtures/monitor-poll/run-pr-verify.json, moved to this repository;
    # run.<id>, when present, is a jq edit that forges one field.
    id=${args##*/}
    reply "$(jq -c --argjson id "$id" "(.id = \$id | .repository.full_name = \"owner/repo\" | .head_repository.full_name = \"owner/repo\") | $(cat "$FX/run.$id" 2>/dev/null || echo .)" \
      "$MP_FIXTURES/run-pr-verify.json")" ;;
  *"/issues/7/comments"*)
    n=$(cat "$FX/poll")
    [ "$(cat "$FX/fault.$n" 2>/dev/null)" = comments-ratelimit ] && { echo "API rate limit exceeded" >&2; exit 1; }
    # A comment is stamped with the time it is first read, the way a comment posted between
    # two polls carries a time no later than the read that finds it.
    # comment_at: from that poll, page 1 holds comment 1 ("hello", or comment_body's text). comments.p1: page 1's older comments.
    # paged: page 1 names a page 2. comment2_at: from that poll, page 2 holds "page two".
    stamp() {
      [ -e "$FX/$1.json" ] ||
        printf '{"id":%s,"user":{"login":"bot"},"updated_at":"%s","body":"%s"}' "$3" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$2" >"$FX/$1.json"
      cat "$FX/$1.json"
    }
    case "$args" in
      *"&page=2")
        [ "$(cat "$FX/fault.$n" 2>/dev/null)" = comments-p2 ] && { echo "boom: transient" >&2; exit 1; }
        if [ -e "$FX/comment2_at" ] && [ "$n" -ge "$(cat "$FX/comment2_at")" ]; then
          reply "[$(stamp comment2 "page two" 2)]"
        fi
        reply '[]' ;;
      *)
        items=$(cat "$FX/comments.p1" 2>/dev/null)
        if [ -e "$FX/comment_at" ] && [ "$n" -ge "$(cat "$FX/comment_at")" ]; then
          items="${items:+$items,}$(stamp comment "$(cat "$FX/comment_body" 2>/dev/null || echo hello)" 1)"
        fi
        link=""
        [ -e "$FX/paged" ] && link="https://api.github.com/repos/owner/repo/issues/7/comments?per_page=100&page=2"
        reply "[$items]" "$link" ;;
    esac ;;
  "api "*) reply '[]' ;;
  *) ;;
esac
exit 0
STUB
cat >"$PLUGIN/scripts/source-control-review-threads" <<'STUB'
touch "$FX/threads-read"
echo "THREADS_OK unresolved=0"
STUB
chmod +x "$BIN/gh"
cat >"$BIN/curl" <<'STUB'
#!/usr/bin/env bash
# Stub curl: logs each call to $FX/curl-calls and answers githubstatus.com from $FX/incidents.json.
echo "$*" >>"$FX/curl-calls"
[ -e "$FX/incidents.json" ] || { echo "curl: (6) Could not resolve host" >&2; exit 6; }
cat "$FX/incidents.json"
STUB
chmod +x "$BIN/curl"

runs_json() {
  local out="" n
  for n in "$@"; do
    out+="${out:+,}{\"name\":\"$n\",\"check_suite\":{\"id\":1},\"started_at\":\"t\",\"status\":\"completed\",\"conclusion\":\"success\"}"
  done
  printf '{"check_runs":[%s]}' "$out"
}

POLL_TMP="$TEST_TMPDIR/poll-tmp"
mkdir -p "$POLL_TMP"
run_poll() {
  (cd "$TEST_TMPDIR" && FX="$1" TMPDIR="$POLL_TMP" PATH="$BIN:$PATH" \
    timeout 60 bash "$POLL" --pr 7 --interval 0 --checkout "$CHECKOUT" "${@:2}" 2>/dev/null)
}

FX1="$TEST_TMPDIR/fx1"
mkdir -p "$FX1"
echo FAIL >"$FX1/checks.1"
runs_json a b >"$FX1/checks.2"
runs_json a b c >"$FX1/checks.3"
echo 4 >"$FX1/merged_at"
out1="$(run_poll "$FX1")"
assert_not_contains "failed first read: check a not emitted" "$out1" "a: pass"
assert_not_contains "failed first read: check b not emitted" "$out1" "b: pass"
assert_eq "failed first read: only c is emitted, once" "1" "$(grep -c '^c: pass$' <<<"$out1")"
assert_contains "failed first read: watch completes" "$out1" "PR #7 MERGED — watch complete"

FX2="$TEST_TMPDIR/fx2"
mkdir -p "$FX2"
runs_json a >"$FX2/checks.1"
echo FAIL >"$FX2/checks.2"
runs_json a b >"$FX2/checks.3"
echo 4 >"$FX2/merged_at"
out2="$(run_poll "$FX2")"
assert_not_contains "failed middle read: baseline check a not emitted" "$out2" "a: pass"
assert_eq "failed middle read: b is emitted exactly once" "1" "$(grep -c '^b: pass$' <<<"$out2")"

FX3="$TEST_TMPDIR/fx3"
mkdir -p "$FX3"
runs_json a >"$FX3/checks.1"
runs_json a b >"$FX3/checks.2"
echo 3 >"$FX3/merged_at"
out3="$(run_poll "$FX3")"
assert_not_contains "clean polls: baseline check a not emitted" "$out3" "a: pass"
assert_eq "clean polls: b is emitted once" "1" "$(grep -c '^b: pass$' <<<"$out3")"

FXS="$TEST_TMPDIR/fx-skip"
mkdir -p "$FXS"
runs_json a >"$FXS/checks.1"
runs_json a b s | sed 's/"name":"s","check_suite":{"id":1},"started_at":"t","status":"completed","conclusion":"success"/"name":"s","check_suite":{"id":1},"started_at":"t","status":"completed","conclusion":"skipped"/' >"$FXS/checks.2"
echo 3 >"$FXS/merged_at"
outs="$(run_poll "$FXS")"
assert_eq "skipped check: b is emitted once" "1" "$(grep -c '^b: pass$' <<<"$outs")"
assert_not_contains "skipped check: no line for a skipped check by default" "$outs" "s: skipping"
rm -f "$FXS/poll"
outs="$(run_poll "$FXS" --include-skipped)"
assert_eq "skipped check: --include-skipped emits it once" "1" "$(grep -c '^s: skipping$' <<<"$outs")"

FXSUP="$TEST_TMPDIR/fx-superseded"
mkdir -p "$FXSUP"
cr() { printf '{"id":%s,"name":"%s","check_suite":{"id":%s},"started_at":"t","status":"%s","conclusion":%s}' "$@"; }
wr() { printf '{"id":%s,"name":"PR Require Checks","event":"pull_request","check_suite_id":%s,"status":"%s"}' "$@"; }
printf '{"check_runs":[%s]}' "$(cr 11 Lint 1 in_progress null)" >"$FXSUP/checks.1"
for n in 2 3; do
  printf '{"check_runs":[%s,%s]}' "$(cr 11 Lint 1 completed '"failure"')" "$(cr 20 'CI Status' 2 completed '"failure"')" >"$FXSUP/checks.$n"
done
printf '{"check_runs":[%s,%s,%s]}' "$(cr 11 Lint 1 completed '"failure"')" "$(cr 20 'CI Status' 2 completed '"failure"')" \
  "$(cr 30 'CI Status' 1 completed '"failure"')" >"$FXSUP/checks.4"
printf '{"workflow_runs":[%s,%s]}' "$(wr 100 1 in_progress)" "$(wr 200 2 completed)" >"$FXSUP/wfruns.1"
printf '{"workflow_runs":[%s,%s]}' "$(wr 100 1 completed)" "$(wr 200 2 completed)" >"$FXSUP/wfruns.4"
echo 5 >"$FXSUP/merged_at"
outsup="$(run_poll "$FXSUP")"
assert_eq "superseded status-only fail: labeled once while the full run is in flight" "1" \
  "$(grep -c '^CI Status: fail (superseded). PR Require Checks run 100 on this head is still in progress' <<<"$outsup")"
assert_eq "superseded status-only fail: the full run's own fail is emitted plainly, once" "1" \
  "$(grep -c '^CI Status: fail$' <<<"$outsup")"
assert_eq "superseded status-only fail: a fail from the in-flight run itself is not labeled" "1" \
  "$(grep -c '^Lint: fail$' <<<"$outsup")"

FXSUP2="$TEST_TMPDIR/fx-superseded-two"
mkdir -p "$FXSUP2"
cp "$FXSUP/checks.1" "$FXSUP/wfruns.1" "$FXSUP2/"
printf '{"check_runs":[%s,%s]}' "$(cr 20 'CI Status' 2 completed '"failure"')" "$(cr 21 'Docs Status' 2 completed '"failure"')" >"$FXSUP2/checks.2"
echo 3 >"$FXSUP2/merged_at"
outsup2="$(run_poll "$FXSUP2")"
assert_eq "two superseded fails in one poll: each is labeled with the in-flight run" "2" \
  "$(grep -cE '^(CI|Docs) Status: fail \(superseded\). PR Require Checks run 100 ' <<<"$outsup2")"

FXOUT="$TEST_TMPDIR/fx-outage"
mkdir -p "$FXOUT"
for n in 1 2 3; do echo '{"check_runs":[]}' >"$FXOUT/checks.$n"; done
cat >"$FXOUT/incidents.json" <<'JSON'
{"incidents":[{"id":"121bhnw0ptrb","name":"Incident with Webhooks and Actions","status":"investigating","shortlink":"https://stspg.io/x","components":[{"name":"Webhooks"},{"name":"Actions"}]},
{"id":"zzz","name":"Disruption with Codespaces","status":"investigating","shortlink":"https://stspg.io/y","components":[{"name":"Codespaces"}]}]}
JSON
echo 4 >"$FXOUT/merged_at"
outo="$(MONITOR_POLL_OUTAGE_AFTER=0 run_poll "$FXOUT")"
assert_eq "no check run: one outage line" "1" "$(grep -c '^NO-CHECK-RUNS ' <<<"$outo")"
assert_contains "no check run: the line names the open Actions incident" "$outo" \
  '121bhnw0ptrb "Incident with Webhooks and Actions" (investigating) https://stspg.io/x'
assert_not_contains "no check run: an incident outside Actions and Webhooks is not named" "$outo" "Codespaces"
assert_eq "no check run: githubstatus.com is read once" "1" "$(grep -c githubstatus.com "$FXOUT/curl-calls")"
rm -f "$FXOUT/poll" "$FXOUT/curl-calls"
echo '{"incidents":[]}' >"$FXOUT/incidents.json"
outo="$(MONITOR_POLL_OUTAGE_AFTER=0 run_poll "$FXOUT")"
assert_contains "no check run, no incident: the line says so" "$outo" "githubstatus.com lists no open Actions or Webhooks incident"
rm -f "$FXOUT/poll" "$FXOUT/incidents.json"
outo="$(MONITOR_POLL_OUTAGE_AFTER=0 run_poll "$FXOUT")"
assert_contains "no check run, githubstatus.com unreachable: the line says so" "$outo" "githubstatus.com unread: curl: (6)"
rm -f "$FXOUT/poll" "$FXOUT/curl-calls"
outo="$(run_poll "$FXOUT")"
assert_not_contains "no check run: nothing before the default delay" "$outo" "NO-CHECK-RUNS"
assert_eq "no check run: githubstatus.com is not read before the default delay" "absent" \
  "$([[ -e "$FXOUT/curl-calls" ]] && echo present || echo absent)"
rm -f "$FXOUT/poll"
for n in 1 2 3; do runs_json a >"$FXOUT/checks.$n"; done
outo="$(MONITOR_POLL_OUTAGE_AFTER=0 run_poll "$FXOUT")"
assert_not_contains "a check run on the head: no outage read" "$outo" "NO-CHECK-RUNS"

FX8="$TEST_TMPDIR/fx8"
mkdir -p "$FX8"
for n in 1 2 3 4; do runs_json a >"$FX8/checks.$n"; done
for n in 2 3 4; do echo '{"statuses":[{"context":"ci/x","state":"success"}]}' >"$FX8/statuses.$n"; done
echo 2 >"$FX8/comment_at"
echo 5 >"$FX8/merged_at"
out8="$(run_poll "$FX8")"
assert_eq "304 replay: a status finishing beside unchanged check runs is emitted once" "1" "$(grep -c '^ci/x: pass$' <<<"$out8")"
assert_not_contains "304 replay: the unchanged baseline check a is not emitted" "$out8" "a: pass"
assert_eq "304 replay: the new comment is emitted once, not again from the replayed body" "1" \
  "$(grep -c '^COMMENT bot #1$' <<<"$out8")"
assert_eq "304 replay: no conditional read in the unchanged poll 3 got a full answer" "" "$(awk '$1 == 3 && $2 != 304' "$FX8/calls")"
assert_contains "304 replay: poll 3 conditional reads were answered 304" "$(awk '$1 == 3 { print $2 }' "$FX8/calls")" "304"
assert_contains "304 replay: the watch completes" "$out8" "PR #7 MERGED — watch complete"

FX9="$TEST_TMPDIR/fx9"
mkdir -p "$FX9"
for n in 1 2 3; do runs_json a >"$FX9/checks.$n"; done
runs_json b | sed 's/"completed","conclusion":"success"/"in_progress","conclusion":null/' >"$FX9/checks.1.p2"
runs_json b >"$FX9/checks.2.p2"
runs_json b >"$FX9/checks.3.p2"
echo 4 >"$FX9/merged_at"
out9="$(run_poll "$FX9")"
assert_eq "paged checks: a check finishing on the second page is emitted once" "1" "$(grep -c '^b: pass$' <<<"$out9")"
assert_not_contains "paged checks: the first page's unchanged check is not emitted" "$out9" "a: pass"

FX10="$TEST_TMPDIR/fx10"
mkdir -p "$FX10"
for n in 1 2 3; do runs_json a >"$FX10/checks.$n"; done
seq 100 | awk '{ printf "%s{\"id\":%s,\"user\":{\"login\":\"old\"},\"updated_at\":\"2000-01-01T00:00:00Z\",\"body\":\"c%s\"}", (NR > 1 ? "," : ""), $1 + 100, $1 }' >"$FX10/comments.p1"
echo 2 >"$FX10/comment2_at"
echo 4 >"$FX10/merged_at"
out10="$(run_poll "$FX10")"
assert_eq "list grows from 100 to 101 comments: the 101st, on a new page 2, is emitted once" "1" \
  "$(grep -c '^COMMENT bot #2$' <<<"$out10")"
assert_not_contains "list grows from 100 to 101 comments: the older comments are not emitted" "$out10" "COMMENT old "

FX11="$TEST_TMPDIR/fx11"
mkdir -p "$FX11"
for n in 1 2 3 4; do runs_json a >"$FX11/checks.$n"; done
touch "$FX11/paged"
echo 2 >"$FX11/comment_at"
echo comments-p2 >"$FX11/fault.2"
echo 5 >"$FX11/merged_at"
out11="$(run_poll "$FX11")"
assert_eq "page 2 fails in the poll page 1 changes: the new comment is emitted on a later poll, once" "1" \
  "$(grep -c '^COMMENT bot #1$' <<<"$out11")"

FX12="$TEST_TMPDIR/fx12"
mkdir -p "$FX12"
for n in 1 2 3; do runs_json a >"$FX12/checks.$n"; done
echo 2 >"$FX12/comment_at"
printf '%s' 'hello\nforged: pass' >"$FX12/comment_body"
echo 4 >"$FX12/merged_at"
out12="$(run_poll "$FX12")"
assert_eq "a comment line carries its author and id, never its body" "1" "$(grep -c '^COMMENT bot #1$' <<<"$out12")"
assert_not_contains "a newline in a comment body never forges a watch line" "$out12" "forged: pass"

FX7="$TEST_TMPDIR/fx7"
mkdir -p "$FX7"
runs_json a >"$FX7/checks.1"
runs_json a b >"$FX7/checks.2"
echo 9 >"$FX7/merged_at"
out7="$(run_poll "$FX7" --once)"
assert_exit "--once: exits 0 after the poll that printed" 0 "$?"
assert_eq "--once: b is emitted once" "1" "$(grep -c '^b: pass$' <<<"$out7")"
assert_not_contains "--once: the watch does not run on to the merge" "$out7" "watch complete"
assert_eq "--once: it stopped after poll 2" "2" "$(cat "$FX7/poll")"

FXM="$TEST_TMPDIR/fx-multi"
mkdir -p "$FXM"
for n in 1 2 3 4 5; do runs_json a >"$FXM/checks.$n"; done
runs_json x >"$FXM/checks8.1"
for n in 2 3 4; do runs_json x y >"$FXM/checks8.$n"; done
echo 4 >"$FXM/closed8_at"
echo 5 >"$FXM/merged_at"
outm="$(run_poll "$FXM" --pr 8)"
assert_exit "two PRs: the watch runs until both are done and exits 0" 0 "$?"
assert_eq "two PRs: a check finishing on one PR is emitted once, under its number" "1" \
  "$(grep -c '^PR #8 y: pass$' <<<"$outm")"
assert_not_contains "two PRs: the other PR's unchanged check is not emitted" "$outm" "a: pass"
assert_not_contains "two PRs: a baseline check is not emitted" "$outm" "x: pass"
assert_eq "two PRs: every line names its PR" "" "$(grep -v '^PR #[78] ' <<<"$outm")"
assert_contains "two PRs: the closed PR drops out" "$outm" "PR #8 CLOSED — watch complete"
assert_contains "two PRs: the open PR is still watched after the other closes" "$outm" "PR #7 MERGED — watch complete"
assert_eq "two PRs: the closed PR is not read again" "" "$(awk '$1 == 5 && /pulls\/8$/' "$FXM/calls")"
assert_contains "two PRs: both PRs are read in one poll" "$(awk '$1 == 3 { print $3 }' "$FXM/calls")" "pulls/8"
assert_eq "two PRs: no read in poll 3, where neither PR changed, got a full answer" "" \
  "$(awk '$1 == 3 && $2 != 304' "$FXM/calls")"

FXMO="$TEST_TMPDIR/fx-multi-once"
mkdir -p "$FXMO"
for n in 1 2 3; do runs_json a >"$FXMO/checks.$n" && runs_json x >"$FXMO/checks8.$n"; done
echo 2 >"$FXMO/closed8_at"
echo 9 >"$FXMO/merged_at"
outmo="$(run_poll "$FXMO" --pr 8 --once)"
assert_exit "two PRs, --once: exits 0 after the poll where one PR closed" 0 "$?"
assert_contains "two PRs, --once: the closed PR's line is printed" "$outmo" "PR #8 CLOSED — watch complete"
assert_eq "two PRs, --once: it stopped after poll 2" "2" "$(cat "$FXMO/poll")"

FXMS="$TEST_TMPDIR/fx-multi-snap"
mkdir -p "$FXMS"
runs_json a >"$FXMS/checks.1"
runs_json x >"$FXMS/checks8.1"
echo 9 >"$FXMS/merged_at"
run_poll "$FXMS" --pr 7,8 --snapshot "$FXMS/snap" >/dev/null
assert_exit "two PRs, --snapshot: exits 0" 0 "$?"
assert_contains "two PRs, --snapshot: PR 7's file holds its check" "$(cat "$FXMS/snap.7" 2>/dev/null)" "a: pass"
assert_contains "two PRs, --snapshot: PR 8's file holds its check" "$(cat "$FXMS/snap.8" 2>/dev/null)" "x: pass"
assert_file_absent "two PRs, --snapshot: no unsuffixed file" "$FXMS/snap"

FXMS2="$TEST_TMPDIR/fx-multi-rearm"
mkdir -p "$FXMS2"
runs_json a b >"$FXMS2/checks.1"
runs_json x y >"$FXMS2/checks8.1"
echo 2 >"$FXMS2/closed8_at"
echo 2 >"$FXMS2/merged_at"
outms2="$(run_poll "$FXMS2" --pr 8 --baseline "$FXMS/snap")"
assert_exit "two PRs, --baseline: the re-armed watch exits 0" 0 "$?"
assert_not_contains "two PRs, --baseline: each PR's file is read" "$outms2" "BASELINE-UNREADABLE"
assert_not_contains "two PRs, --baseline: PR 7's baselined check is not emitted" "$outms2" "a: pass"
assert_not_contains "two PRs, --baseline: PR 8's baselined check is not emitted" "$outms2" "x: pass"
assert_eq "two PRs, --baseline: PR 7's new check is emitted once on the first poll" "1" \
  "$(grep -c '^PR #7 b: pass$' <<<"$outms2")"
assert_eq "two PRs, --baseline: PR 8's new check is emitted once on the first poll" "1" \
  "$(grep -c '^PR #8 y: pass$' <<<"$outms2")"

FXMV="$TEST_TMPDIR/fx-multi-verdict"
mkdir -p "$FXMV"
runs_json a >"$FXMV/checks.1"
runs_json x >"$FXMV/checks8.1"
echo 9 >"$FXMV/merged_at"
assert_eq "two PRs, --verdict: one line per PR, each under its number" \
  "PR #7 PR-VERIFY none $S7"$'\n'"PR #8 PR-VERIFY none $S8" "$(run_poll "$FXMV" --pr 8 --verdict)"

for fault in actions status; do
  FXF="$TEST_TMPDIR/fx-$fault"
  mkdir -p "$FXF"
  runs_json a b >"$FXF/checks.1"
  echo "$fault" >"$FXF/fault.1"
  runs_json a b >"$FXF/checks.2"
  runs_json a b c >"$FXF/checks.3"
  echo 4 >"$FXF/merged_at"
  outf="$(run_poll "$FXF")"
  assert_not_contains "faulted $fault read: check a not emitted" "$outf" "a: pass"
  assert_eq "faulted $fault read: only c is emitted, once" "1" "$(grep -c '^c: pass$' <<<"$outf")"
  assert_contains "faulted $fault read: watch completes" "$outf" "PR #7 MERGED — watch complete"
done

FX4="$TEST_TMPDIR/fx4"
mkdir -p "$FX4"
runs_json a >"$FX4/checks.1"
echo ratelimit >"$FX4/fault.1"
echo 9 >"$FX4/merged_at"
out4="$(run_poll "$FX4")"
rc4=$?
assert_eq "rate limit: exit status" "2" "$rc4"
assert_contains "rate limit: RATE-LIMITED line" "$out4" "RATE-LIMITED"
assert_eq "rate limit: no comment or review read after the refused checks read" "" "$(grep -E 'comments|reviews' "$FX4/calls")"

FX6="$TEST_TMPDIR/fx6"
mkdir -p "$FX6"
runs_json a >"$FX6/checks.1"
echo comments-ratelimit >"$FX6/fault.1"
echo 9 >"$FX6/merged_at"
out6="$(run_poll "$FX6")"
rc6=$?
assert_eq "comment-read rate limit: exit status" "2" "$rc6"
assert_contains "comment-read rate limit: names the error" "$out6" "RATE-LIMITED — watch stopped: API rate limit exceeded"

H1=$(printf 'a%.0s' $(seq 40))
H2=$(printf 'b%.0s' $(seq 40))
DIGEST=$(printf '%s' feature | { sha256sum 2>/dev/null || shasum -a 256; } | cut -c1-16)
verdict_fx() {
  local fx="$TEST_TMPDIR/$1" n
  mkdir -p "$fx/art"
  for n in 1 2 3 4 5; do runs_json a >"$fx/checks.$n"; done
  echo "$H1" >"$fx/head.1"
  echo 5 >"$fx/merged_at"
  printf '%s' "$fx"
}

FXV=$(verdict_fx fxv-pass)
echo 2 >"$FXV/art/pr-verify-7-$H1-pass"
outv="$(run_poll "$FXV")"
assert_eq "verdict at the head: the pass is printed once" "1" "$(grep -c "^PR-VERIFY pass $H1\$" <<<"$outv")"
assert_contains "verdict at the head: the watch completes" "$outv" "PR #7 MERGED — watch complete"

FXV=$(verdict_fx fxv-digest)
echo 2 >"$FXV/art/pr-verify-7-$H1-pass-notes-$DIGEST"
outv="$(run_poll "$FXV")"
assert_eq "verdict named with the head-ref digest: the pass-notes is printed once" "1" \
  "$(grep -c "^PR-VERIFY pass-notes $H1\$" <<<"$outv")"

FXV=$(verdict_fx fxv-fail)
echo 2 >"$FXV/art/pr-verify-index-pr-7"
echo 2 >"$FXV/art/pr-verify-index-sha-$H1"
outv="$(run_poll "$FXV")"
assert_eq "FAIL at the head: printed once, from its index artifacts" "1" "$(grep -c "^PR-VERIFY fail $H1 — " <<<"$outv")"
assert_contains "FAIL at the head: the line points at the label and the fail-note threads" "$outv" \
  "label pr-verify-failed; its notes are the review threads that open with <!-- pr-verify:fail-note -->"

FXV=$(verdict_fx fxv-fail-other-run)
echo "2 5" >"$FXV/art/pr-verify-index-pr-7"
echo "2 6" >"$FXV/art/pr-verify-index-sha-$H1"
outv="$(run_poll "$FXV")"
assert_not_contains "index artifacts from two different runs: no FAIL is printed" "$outv" "PR-VERIFY"

FXV=$(verdict_fx fxv-older-head)
echo "$H2" >"$FXV/head.2"
echo 2 >"$FXV/art/pr-verify-7-$H1-pass"
echo 2 >"$FXV/art/pr-verify-index-pr-7"
echo 2 >"$FXV/art/pr-verify-index-sha-$H1"
outv="$(run_poll "$FXV")"
assert_not_contains "verdicts at an older head: nothing is printed" "$outv" "PR-VERIFY"
assert_contains "verdicts at an older head: the watch completes" "$outv" "PR #7 MERGED — watch complete"

FXV=$(verdict_fx fxv-none)
outv="$(run_poll "$FXV")"
assert_not_contains "no verdict artifact: nothing is printed" "$outv" "PR-VERIFY"
assert_contains "no verdict artifact: verdict reads ran by exact name" "$(cat "$FXV/calls")" \
  "actions/artifacts?name=pr-verify-7-$H1-pass&per_page=100"

FXV=$(verdict_fx fxv-first-poll)
echo 1 >"$FXV/art/pr-verify-7-$H1-pass"
outv="$(run_poll "$FXV")"
assert_not_contains "a verdict already there at the first poll is recorded, not printed" "$outv" "PR-VERIFY"

FXV=$(verdict_fx fxv-off)
touch "$FXV/no-verify"
echo 2 >"$FXV/art/pr-verify-7-$H1-pass"
outv="$(run_poll "$FXV")"
assert_not_contains "base branch without the pr-verify workflow: no verdict is printed" "$outv" "PR-VERIFY"
assert_eq "base branch without the pr-verify workflow: its file is read once" "1" \
  "$(grep -c 'pr-verify.yml' "$FXV/calls")"
assert_not_contains "base branch without the pr-verify workflow: no artifact is read" "$(cat "$FXV/calls")" "actions/artifacts"

FXV=$(verdict_fx fxv-pending)
for n in 1 2; do runs_json a | sed 's/"completed","conclusion":"success"/"in_progress","conclusion":null/' >"$FXV/checks.$n"; done
echo 4 >"$FXV/art/pr-verify-7-$H1-pass"
outv="$(run_poll "$FXV")"
assert_contains "first poll: the record-only verdict read runs though a check run is pending" \
  "$(awk '$1 == 1' "$FXV/calls")" "actions/artifacts"
assert_eq "a check run still pending after the first poll: no verdict read" "" "$(awk '$1 == 2 && /actions\/artifacts/' "$FXV/calls")"
assert_contains "every check run finished: the verdict reads start" "$(awk '$1 == 3' "$FXV/calls")" "actions/artifacts"
assert_eq "every check run finished: a verdict landing later is printed once" "1" "$(grep -c "^PR-VERIFY pass $H1\$" <<<"$outv")"

FXV=$(verdict_fx fxv-pending-at-arming)
echo 6 >"$FXV/merged_at"
for n in 1 2 3; do runs_json a | sed 's/"completed","conclusion":"success"/"in_progress","conclusion":null/' >"$FXV/checks.$n"; done
echo 2 >"$FXV/art/pr-verify-7-$H1-pass"
outv="$(run_poll "$FXV")"
assert_eq "no baseline, a check run pending through poll 3, a verdict at poll 2: printed exactly once" "1" \
  "$(grep -c "^PR-VERIFY pass $H1\$" <<<"$outv")"

FXV=$(verdict_fx fxv-pass-then-fail)
echo 6 >"$FXV/merged_at"
echo 2 >"$FXV/art/pr-verify-7-$H1-pass"
echo 4 >"$FXV/art/pr-verify-index-pr-7"
echo 4 >"$FXV/art/pr-verify-index-sha-$H1"
outv="$(run_poll "$FXV")"
assert_contains "a pass recorded for the head: its reads go on" "$(awk '$1 == 3' "$FXV/calls")" "actions/artifacts"
assert_eq "a pass then a fail at one head: the pass is printed once" "1" "$(grep -c "^PR-VERIFY pass $H1\$" <<<"$outv")"
assert_eq "a pass then a fail at one head: the fail is printed once" "1" "$(grep -c "^PR-VERIFY fail $H1 — " <<<"$outv")"

FXV=$(verdict_fx fxv-new-head)
echo 2 >"$FXV/art/pr-verify-7-$H1-pass"
echo "$H2" >"$FXV/head.4"
outv="$(run_poll "$FXV")"
assert_contains "a new head: the verdict reads name it" "$(awk '$1 == 4' "$FXV/calls")" "pr-verify-7-$H2-pass"

for forge in '.status = "in_progress"' '.conclusion = "failure"' '.path = ".github/workflows/forged.yml"' \
  '.event = "pull_request"' '.repository.full_name = "fork/repo"' '.head_repository.full_name = "fork/repo"' \
  '.head_branch = "feature"'; do
  FXV=$(verdict_fx "fxv-forged-$(cksum <<<"$forge" | cut -d' ' -f1)")
  echo "2 9" >"$FXV/art/pr-verify-7-$H1-pass"
  echo "2 9" >"$FXV/art/pr-verify-index-pr-7"
  echo "2 9" >"$FXV/art/pr-verify-index-sha-$H1"
  echo "$forge" >"$FXV/run.9"
  outv="$(run_poll "$FXV")"
  assert_not_contains "artifacts from a run with $forge: nothing is printed" "$outv" "PR-VERIFY"
  assert_contains "artifacts from a run with $forge: the run was read" "$(cat "$FXV/calls")" "actions/runs/9"
done

FXV=$(verdict_fx fxv-fail-then-pass)
echo 6 >"$FXV/merged_at"
echo 2 >"$FXV/art/pr-verify-index-pr-7"
echo 2 >"$FXV/art/pr-verify-index-sha-$H1"
echo 4 >"$FXV/art/pr-verify-7-$H1-pass"
outv="$(run_poll "$FXV")"
assert_contains "a fail recorded for the head: its reads go on" "$(awk '$1 == 3' "$FXV/calls")" "actions/artifacts"
assert_eq "a fail then a pass at one head: the fail is printed once" "1" "$(grep -c "^PR-VERIFY fail $H1 — " <<<"$outv")"
assert_eq "a fail then a pass at one head: the pass is printed once" "1" "$(grep -c "^PR-VERIFY pass $H1\$" <<<"$outv")"

FXV=$(verdict_fx fxv-rearm)
echo 1 >"$FXV/art/pr-verify-7-$H1-pass"
run_poll "$FXV" --snapshot "$FXV/snap" >/dev/null
assert_contains "snapshot: holds the verdict at the head" "$(cat "$FXV/snap")" "PR-VERIFY pass $H1"
echo "$H2" >"$FXV/head.3"
echo 3 >"$FXV/art/pr-verify-index-pr-7"
echo 3 >"$FXV/art/pr-verify-index-sha-$H2"
outv="$(run_poll "$FXV" --baseline "$FXV/snap")"
assert_not_contains "re-armed from the snapshot: the verdict it holds is not printed again" "$outv" "PR-VERIFY pass"
assert_eq "re-armed from the snapshot: a verdict at a new head is printed once" "1" "$(grep -c "^PR-VERIFY fail $H2 — " <<<"$outv")"
assert_not_contains "re-armed from the snapshot: the verdict line is not taken for a check" "$outv" "BASELINE-UNREADABLE"

FXV=$(verdict_fx fxv-once)
echo 9 >"$FXV/merged_at"
echo 2 >"$FXV/art/pr-verify-7-$H1-pass"
outv="$(run_poll "$FXV" --once)"
assert_eq "--once: a new verdict ends the poll" "2" "$(cat "$FXV/poll")"

FXV=$(verdict_fx fxv-verdict-mode)
echo 1 >"$FXV/art/pr-verify-7-$H1-pass"
assert_eq "--verdict: prints the verdict at the head" "PR-VERIFY pass $H1" "$(run_poll "$FXV" --verdict)"
FXV=$(verdict_fx fxv-verdict-none)
assert_eq "--verdict: names no verdict at the head" "PR-VERIFY none $H1" "$(run_poll "$FXV" --verdict)"
FXV=$(verdict_fx fxv-verdict-off)
touch "$FXV/no-verify"
assert_contains "--verdict: says the base branch runs no pr-verify" "$(run_poll "$FXV" --verdict)" "PR-VERIFY off"

assert_eq "poll script runs no rm" "" "$(grep -nE '(^|[^[:alnum:]_-])rm([^[:alnum:]_-]|$)' "$SRC")"
assert_eq "poll script makes no temp file" "" "$(grep -n 'mktemp' "$SRC")"

SEAM="$TEST_TMPDIR/seam"
mkdir -p "$SEAM/path" "$SEAM/fx"
cp -p "$BIN/gh" "$SEAM/gh-on-seam"
printf '#!/usr/bin/env bash\nexit 97\n' >"$SEAM/path/gh"
chmod +x "$SEAM/path/gh"
runs_json a >"$SEAM/fx/checks.1"
echo 9 >"$SEAM/fx/merged_at"
(cd "$TEST_TMPDIR" && FX="$SEAM/fx" TMPDIR="$POLL_TMP" PATH="$SEAM/path:$PATH" GHX_BIN="$SEAM/gh-on-seam" \
  timeout 60 bash "$POLL" --pr 7 --repo owner/repo --snapshot "$SEAM/snap" >/dev/null 2>&1)
assert_exit "GHX_BIN: the snapshot is read while the gh on PATH fails" 0 "$?"
assert_contains "GHX_BIN: the named gh answered the PR read" "$(cat "$SEAM/fx/calls" 2>/dev/null)" "repos/owner/repo/pulls/7"
assert_contains "GHX_BIN: the snapshot holds the named gh's check" "$(cat "$SEAM/snap" 2>/dev/null)" "a: pass"

FX5="$TEST_TMPDIR/fx5"
mkdir -p "$FX5"
runs_json a >"$FX5/checks.1"
echo 9 >"$FX5/merged_at"
FX="$FX5" TMPDIR="$POLL_TMP" PATH="$BIN:$PATH" bash "$POLL" --pr 7 --interval 30 --checkout "$CHECKOUT" >"$TEST_TMPDIR/out5" 2>&1 &
pid5=$!
for _ in $(seq 100); do
  [[ -e "$FX5/threads-read" ]] && break
  sleep 0.1
done
sleep 0.5
assert_eq "running watch: poll 1 reached its threads read" "yes" "$([[ -e "$FX5/threads-read" ]] && echo yes || echo no)"
assert_eq "running watch: poll 1 ran clean" "" "$(grep -v '^target repository: ' "$TEST_TMPDIR/out5")"
kill -TERM "$pid5" 2>/dev/null
pkill -TERM -P "$pid5" 2>/dev/null
for _ in $(seq 50); do
  kill -0 "$pid5" 2>/dev/null || break
  sleep 0.1
done
assert_eq "stopped watch: it exits within 5s of TERM" "gone" "$(kill -0 "$pid5" 2>/dev/null && echo running || echo gone)"
kill -0 "$pid5" 2>/dev/null && kill -KILL "$pid5" 2>/dev/null
wait "$pid5" 2>/dev/null

CACHE="$TEST_TMPDIR/etag-cache"
PR_CACHE="$CACHE/owner+repo+7"
FXC="$TEST_TMPDIR/fx-cache"
mkdir -p "$FXC"
for n in 1 2 3 4 5; do runs_json a >"$FXC/checks.$n"; done
echo 9 >"$FXC/merged_at"
mkdir -p "$CACHE/other+repo+3"
touch "$CACHE/other+repo+3/pulls_3"
touch -t 202001010000 "$CACHE/other+repo+3/pulls_old"
run_poll "$FXC" --snapshot "$TEST_TMPDIR/snap-c1" --cache-dir "$CACHE" >/dev/null
assert_contains "cache, cold start: the PR read is answered in full" "$(awk '$1 == 1 { print $2, $3 }' "$FXC/calls")" "200 repos/owner/repo/pulls/7"
assert_eq "cache, prune at start: a file older than 7 days is deleted" "absent" \
  "$([[ -e "$CACHE/other+repo+3/pulls_old" ]] && echo present || echo absent)"
assert_eq "cache, prune at start: a recent file of another PR is kept" "present" \
  "$([[ -e "$CACHE/other+repo+3/pulls_3" ]] && echo present || echo absent)"
run_poll "$FXC" --snapshot "$TEST_TMPDIR/snap-c2" --cache-dir "$CACHE" >/dev/null
assert_eq "cache, restart: no read of the second process is answered in full" "" "$(awk '$1 == 2 && $2 != 304' "$FXC/calls")"
assert_contains "cache, restart: the PR read is answered 304" "$(awk '$1 == 2 { print $2, $3 }' "$FXC/calls")" "304 repos/owner/repo/pulls/7"
assert_eq "cache, restart: the snapshot replayed from the cache matches the one read in full" \
  "$(cat "$TEST_TMPDIR/snap-c1")" "$(cat "$TEST_TMPDIR/snap-c2" 2>/dev/null)"

printf 'tampered' >>"$PR_CACHE/pulls_7"
assert_eq "cache, truncated file: the pr-verify workflow read has an entry to truncate" "present" \
  "$([[ -s "$PR_CACHE/contents_.github_workflows_pr-verify.yml_ref_main" ]] && echo present || echo absent)"
head -n 2 "$PR_CACHE/contents_.github_workflows_pr-verify.yml_ref_main" >"$TEST_TMPDIR/truncated"
mv "$TEST_TMPDIR/truncated" "$PR_CACHE/contents_.github_workflows_pr-verify.yml_ref_main"
err_c=$( (cd "$TEST_TMPDIR" && FX="$FXC" TMPDIR="$POLL_TMP" PATH="$BIN:$PATH" timeout 60 bash "$POLL" --pr 7 --interval 0 \
  --checkout "$CHECKOUT" --snapshot "$TEST_TMPDIR/snap-c3" --cache-dir "$CACHE" 2>&1 >/dev/null))
assert_contains "cache, corrupt body: the PR read falls back to a full answer" "$(awk '$1 == 3 { print $2, $3 }' "$FXC/calls")" "200 repos/owner/repo/pulls/7"
assert_contains "cache, truncated file: the pr-verify workflow read falls back to a full answer" "$(awk '$1 == 3 { print $2, $3 }' "$FXC/calls")" \
  "200 repos/owner/repo/contents/.github/workflows/pr-verify.yml?ref=main"
assert_contains "cache, corrupt entry: stderr names the file read unconditionally" "$err_c" "$PR_CACHE/pulls_7"
assert_eq "cache, corrupt entry: the snapshot still matches the one read in full" \
  "$(cat "$TEST_TMPDIR/snap-c1")" "$(cat "$TEST_TMPDIR/snap-c3" 2>/dev/null)"
run_poll "$FXC" --snapshot "$TEST_TMPDIR/snap-c4" --cache-dir "$CACHE" >/dev/null
assert_eq "cache, after a fallback: the rewritten entries answer 304 again" "" "$(awk '$1 == 4 && $2 != 304' "$FXC/calls")"

echo 5 >"$FXC/merged_at"
assert_eq "cache, before the merge: the PR's cache directory exists" "present" "$([[ -d "$PR_CACHE" ]] && echo present || echo absent)"
outc=$(run_poll "$FXC" --cache-dir "$CACHE")
assert_contains "cache, merged PR: the watch completes" "$outc" "PR #7 MERGED — watch complete"
assert_eq "cache, merged PR: its cache directory is deleted" "absent" "$([[ -e "$PR_CACHE" ]] && echo present || echo absent)"
assert_eq "cache, merged PR: another PR's cache is kept" "present" \
  "$([[ -e "$CACHE/other+repo+3/pulls_3" ]] && echo present || echo absent)"

FXR="$TEST_TMPDIR/fx-cache-comments"
mkdir -p "$FXR"
for n in 1 2 3 4 5 6; do runs_json a >"$FXR/checks.$n"; done
touch "$FXR/paged"
echo 2 >"$FXR/comment_at"
echo 3 >"$FXR/comment2_at"
echo 6 >"$FXR/merged_at"
outr1=$(run_poll "$FXR" --once --cache-dir "$CACHE")
assert_eq "cache, comments, run 1: the comment that lands is printed once" "1" "$(grep -c '^COMMENT bot #1$' <<<"$outr1")"
sleep 1
outr2=$(run_poll "$FXR" --cache-dir "$CACHE")
assert_eq "cache, comments, run 2: on its first poll, the unchanged page holding run 1's comment is answered 304" "304" \
  "$(awk '$1 == 3 && $3 ~ /issues\/7\/comments/ && $3 !~ /page=2/ { print $2 }' "$FXR/calls")"
assert_eq "cache, comments, run 2: on its first poll, the unchanged inline-comment read is answered 304" "304" \
  "$(awk '$1 == 3 && $3 ~ /pulls\/7\/comments/ { print $2 }' "$FXR/calls")"
assert_eq "cache, comments, run 2: a comment landing on its first poll is printed once" "1" \
  "$(grep -c '^COMMENT bot #2$' <<<"$outr2")"
assert_not_contains "cache, comments, run 2: run 1's comment, replayed from the cache, is not printed again" "$outr2" "COMMENT bot #1"

SKILL_DOC="$SCRIPT_DIR/../skills/pull-request/reference/monitor-auto-watch.md"
PROVIDER_DOC="$SCRIPT_DIR/../reference/providers/github/pull-request/monitor.md"
skill_cmd=$(sed -n 's/^[[:space:]]*command: //p' "$SKILL_DOC")
provider_cmd=$(awk '/^## Poll checks over REST$/ { s = 1; next } s && /^## / { exit } s && /^```bash$/ { f = 1; next } f && /^```$/ { exit } f { print }' "$PROVIDER_DOC")
doc_prefix='bash "<skill-dir>/scripts/monitor-poll.sh" '
for doc in skill provider; do
  if [[ "$doc" == skill ]]; then
    cmd=$skill_cmd docf=$SKILL_DOC
  else
    cmd=$provider_cmd docf=$PROVIDER_DOC
  fi
  assert_eq "$doc doc: one documented poll command" "1" "$(grep -c . <<<"$cmd")"
  assert_eq "$doc doc: the command runs the script with bash, by path" "$doc_prefix" "${cmd:0:${#doc_prefix}}"
  assert_eq "$doc doc: no inline poll body" "" "$(grep -nE 'read_into\(\)|while true; do' "$docf")"
  [[ "${cmd:0:${#doc_prefix}}" == "$doc_prefix" ]] || continue
  cmd=${cmd//<skill-dir>/$PLUGIN/skills/pull-request}
  cmd=${cmd//<checkout>/$CHECKOUT}
  cmd=${cmd//<N>/7}
  cmd=${cmd//<plugin-data>/$TEST_TMPDIR/plugin-data-$doc}
  read -ra argv <<<"${cmd//\"/}"
  FXD="$TEST_TMPDIR/fx-doc-$doc"
  mkdir -p "$FXD"
  runs_json a >"$FXD/checks.1"
  runs_json a b >"$FXD/checks.2"
  echo 3 >"$FXD/merged_at"
  outd="$(cd "$TEST_TMPDIR" && FX="$FXD" TMPDIR="$POLL_TMP" PATH="$BIN:$PATH" \
    timeout 60 "${argv[@]}" --interval 0 2>/dev/null)"
  assert_eq "$doc doc: the documented watch emits b once" "1" "$(grep -c '^b: pass$' <<<"$outd")"
  assert_contains "$doc doc: the documented watch completes" "$outd" "PR #7 MERGED — watch complete"
  assert_eq "$doc doc: the documented watch keeps its ETag cache under the plugin data directory" "present" \
    "$([[ -d "$TEST_TMPDIR/plugin-data-$doc/state/monitor-poll" ]] && echo present || echo absent)"
done

assert_eq "poll script leaves no temp file behind" "" "$(find "$POLL_TMP" -mindepth 1)"

[[ $FAILED -eq 0 ]] || exit 1
