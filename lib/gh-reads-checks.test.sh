#!/usr/bin/env bash
# test-scope: lib/gh-reads-checks.sh lib/check-rollup.jq lib/gh.sh lib/fixtures/gh-reads-checks/* lib/fixtures/gh-reads-checks/*/*

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CHECKS="$SCRIPT_DIR/gh-reads-checks.sh"
TEST_TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TEST_TMPDIR"' EXIT

# shellcheck source=hook-test-helpers.sh
source "$SCRIPT_DIR/hook-test-helpers.sh"
for v in $(compgen -e GHX_); do unset "$v"; done
export FIXTURES="$SCRIPT_DIR/fixtures/gh-reads-checks"
export RUNNER_TEMP="$TEST_TMPDIR"
export GHX_BIN="$TEST_TMPDIR/gh"
export STUB_CALLS="$TEST_TMPDIR/calls"
REPO=melodic-software/claude-code-plugins

cat >"$GHX_BIN" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$STUB_CALLS"
if [[ ${STUB_MODE:-} == cooldown ]]; then
  echo 'gh-reads: GitHub rate limit cool-down for 600s more (until epoch 1796262804, cooldown-core); not called' >&2
  exit 75
fi
[[ $1 == api && $2 == --paginate && $# == 3 ]] || { echo "stub gh: unexpected arguments: $*" >&2 && exit 2; }
case $3 in
  */actions/runs\?head_sha=*) kind=runs ;;
  */check-runs\?*) kind=check-runs ;;
  */status\?*) kind=status ;;
  *) echo "stub gh: unexpected URL: $3" >&2 && exit 2 ;;
esac
p=1
while [[ -f $FIXTURES/$CASE/$kind-$p.json ]]; do
  if [[ ${STUB_MODE:-} == fail-page-2 && $p == 2 && $kind == "$STUB_FAIL_KIND" ]]; then
    echo 'gh: Server Error (HTTP 502)' >&2
    exit 1
  fi
  f=$FIXTURES/$CASE/$kind-$p.json
  [[ -n ${EDIT:-} && -f $FIXTURES/$CASE/$kind-$p.edit-$EDIT.json ]] && f=$FIXTURES/$CASE/$kind-$p.edit-$EDIT.json
  case ${STUB_MODE:-} in
    no-checks) jq -c 'with_entries(if .key | IN("workflow_runs", "check_runs", "statuses") then .value = [] else . end)' "$f" ;;
    truncated) head -c 200 "$f" ;;
    *) cat "$f" ;;
  esac
  p=$((p + 1))
done
EOF
chmod +x "$GHX_BIN"

sha_of() { jq -r .sha "$FIXTURES/$1/status-1.json"; }
gh_pr_checks_fields() { jq -c '{name, workflow, event, bucket}' | LC_ALL=C sort; }
line_for() { jq -c --arg n "$1" 'select(.name == $n)' <<<"$out"; }
assert_eq_diff() {
  if [[ "$3" == "$2" ]]; then ok "$1"; else bad "$1:"$'\n'"$(diff <(printf '%s\n' "$2") <(printf '%s\n' "$3"))"; fi
}

run() {
  bash "$CHECKS" "$@" >"$TEST_TMPDIR/out" 2>"$TEST_TMPDIR/err"
  rc=$?
  out=$(<"$TEST_TMPDIR/out")
  err=$(<"$TEST_TMPDIR/err")
}

run
assert_exit "no arguments is a usage error" 2 "$rc"
assert_contains "the usage text names the read" "$err" "commit-checks OWNER/REPO SHA"
run commit-checks "$REPO"
assert_exit "a missing SHA is a usage error" 2 "$rc"
run commit-checks "$REPO" 7ae5944
assert_exit "a short SHA is a usage error: actions/runs?head_sha= matches only the full SHA" 2 "$rc"
run commit-checks not-a-repo 7ae59442206a17fe78ecbb52135196766e287e5c
assert_exit "a repository without an owner is a usage error" 2 "$rc"
run annotations "$REPO" 1
assert_exit "an unknown read is a usage error" 2 "$rc"

export CASE=rerun
sha=$(sha_of rerun)
: >"$STUB_CALLS"
run commit-checks "$REPO" "$sha"
assert_exit "rerun: the read succeeds" 0 "$rc"
assert_eq "rerun: reads the commit's runs, check runs and statuses, each paged in full" \
  "api --paginate repos/$REPO/actions/runs?head_sha=$sha&per_page=100
api --paginate repos/$REPO/commits/$sha/check-runs?per_page=100
api --paginate repos/$REPO/commits/$sha/status?per_page=100" "$(<"$STUB_CALLS")"
: >"$STUB_CALLS"
run commit-checks "$REPO" "$(printf '%s' "$sha" | tr 'a-f' 'A-F')"
assert_eq "an uppercase SHA is read as the lowercase SHA actions/runs?head_sha= matches" \
  "api --paginate repos/$REPO/actions/runs?head_sha=$sha&per_page=100
api --paginate repos/$REPO/commits/$sha/check-runs?per_page=100
api --paginate repos/$REPO/commits/$sha/status?per_page=100" "$(<"$STUB_CALLS")"
run commit-checks "$REPO" "$sha"
assert_eq_diff "rerun: every check gets the bucket gh pr checks gave it on the same commit" \
  "$(jq -c '.[]' "$FIXTURES/rerun/gh-pr-checks.json" | gh_pr_checks_fields)" "$(gh_pr_checks_fields <<<"$out")"
assert_eq "rerun: a status line names its kind, context and id" \
  '{"kind":"status","name":"pr-verify","workflow":"","event":"","app":"","id":"60504523908","bucket":"pass"}' "$(line_for pr-verify)"
assert_eq "rerun: one job name in two workflows stays two checks" \
  '{"kind":"run","name":"Check Kill Switch","workflow":"PR Review Hosted","event":"pull_request","app":"github-actions","id":"143902537171","bucket":"pass"}
{"kind":"run","name":"Check Kill Switch","workflow":"PR Review Security Hosted","event":"pull_request","app":"github-actions","id":"143903548222","bucket":"pass"}' \
  "$(line_for 'Check Kill Switch')"
assert_eq_diff "rerun: lines are sorted by kind, then name" \
  "$(jq -r '"\(.kind)\t\(.name)"' <<<"$out" | LC_ALL=C sort)" "$(jq -r '"\(.kind)\t\(.name)"' <<<"$out")"

export CASE=pr-head
run commit-checks "$REPO" "$(sha_of pr-head)"
assert_exit "pr-head: the read succeeds" 0 "$rc"
assert_eq_diff "pr-head: re-runs across check suites collapse to the checks gh pr checks lists, with its buckets" \
  "$(jq -c '.[]' "$FIXTURES/pr-head/gh-pr-checks.json" | gh_pr_checks_fields)" "$(gh_pr_checks_fields <<<"$out")"

export CASE=startup-failure
sf_sha=$(sha_of startup-failure)
run commit-checks "$REPO" "$sf_sha"
assert_exit "startup-failure: the read succeeds" 0 "$rc"
assert_eq "startup-failure: of four CI Status runs from re-pushes, the last created (highest id) stands" \
  '{"kind":"run","name":"CI Status","workflow":"PR Require Checks","event":"pull_request","app":"github-actions","id":"143588516759","bucket":"fail"}' \
  "$(line_for 'CI Status')"
assert_eq "startup-failure: the newest run's skip stands over an older run's cancellation that completed later (D35: by id)" \
  '{"kind":"run","name":"Mark Lanes","workflow":"PR Require Checks","event":"pull_request","app":"github-actions","id":"143585414231","bucket":"skipping"}' \
  "$(line_for 'Mark Lanes')"
assert_eq "startup-failure: a check run outside Actions has no workflow and keeps its failure" \
  '{"kind":"run","name":"GitGuardian Security Checks","workflow":"","event":"","app":"gitguardian","id":"143583567549","bucket":"fail"}' \
  "$(line_for 'GitGuardian Security Checks')"
assert_eq "startup-failure: a workflow that never started has no check run to report" "" \
  "$(jq -c 'select(.workflow == "PR Test Platforms")' <<<"$out")"

EDIT=app-gitguardian run commit-checks "$REPO" "$sf_sha"
assert_eq "edit app-gitguardian: two apps posting one check name stay two checks" \
  '{"kind":"run","name":"CI Status","workflow":"PR Require Checks","event":"pull_request","app":"gitguardian","id":"143588516759","bucket":"fail"}
{"kind":"run","name":"CI Status","workflow":"PR Require Checks","event":"pull_request","app":"github-actions","id":"143587769908","bucket":"cancel"}' \
  "$(line_for 'CI Status')"
EDIT=status-in_progress-conclusion-completed_at-null run commit-checks "$REPO" "$sf_sha"
assert_eq "edit status-in_progress-conclusion-completed_at-null: a re-run in progress stands over older completed failures" \
  '{"kind":"run","name":"CI Status","workflow":"PR Require Checks","event":"pull_request","app":"github-actions","id":"143588516759","bucket":"pending"}' \
  "$(line_for 'CI Status')"

export CASE=rerun
EDIT=conclusion-null run commit-checks "$REPO" "$sha"
assert_eq "edit conclusion-null: a completed run with no conclusion is pending" \
  '{"kind":"run","name":"CI Status","workflow":"PR Require Checks","event":"pull_request","app":"github-actions","id":"143910097588","bucket":"pending"}' \
  "$(line_for 'CI Status')"
EDIT=context-pr-verify-state-failure run commit-checks "$REPO" "$sha"
assert_eq "edit context-pr-verify-state-failure: of two statuses for one context, the later created stands (D10)" \
  '{"kind":"status","name":"pr-verify","workflow":"","event":"","app":"","id":"60504712911","bucket":"fail"}' \
  "$(jq -c 'select(.kind == "status")' <<<"$out")"

export CASE=main-push-events
run commit-checks "$REPO" "$(sha_of main-push-events)"
assert_exit "main-push-events: the read succeeds" 0 "$rc"
assert_eq "main-push-events: one workflow's push and workflow_run runs stay two checks" \
  '{"kind":"run","name":"Build","workflow":"Release Publish Plugins","event":"push","app":"github-actions","id":"143915131675","bucket":"skipping"}
{"kind":"run","name":"Build","workflow":"Release Publish Plugins","event":"workflow_run","app":"github-actions","id":"143917168447","bucket":"pass"}' \
  "$(line_for Build | jq -c 'select(.workflow == "Release Publish Plugins")')"
assert_eq "main-push-events: a check run on page 7 takes its workflow from runs page 2" \
  '{"kind":"run","name":"Report Review Counts","workflow":"PR Review Main #20779 e23f600f01ffbd5709917043f42fe64253e2dd6a","event":"workflow_run","app":"github-actions","id":"143915134391","bucket":"skipping"}' \
  "$(line_for 'Report Review Counts' | jq -c 'select(.workflow | startswith("PR Review Main #20779 "))')"
assert_eq "main-push-events: six runs of one check across pages collapse to the last started" \
  '{"kind":"run","name":"Check Intent","workflow":"PR Verify","event":"workflow_run","app":"github-actions","id":"143916651921","bucket":"skipping"}' \
  "$(line_for 'Check Intent')"
assert_eq "main-push-events: the newer dispatch's failure stands over an older dispatch that completed later (D35: by id)" \
  '{"kind":"run","name":"Run Eval Subscription / Run Eval","workflow":"PR Run Plugin Evals","event":"workflow_dispatch","app":"github-actions","id":"143917323516","bucket":"fail"}' \
  "$(line_for 'Run Eval Subscription / Run Eval')"

: >"$STUB_CALLS"
STUB_MODE=cooldown run commit-checks "$REPO" "$sha"
assert_exit "cool-down: the seam's 75 passes through" 75 "$rc"
assert_contains "cool-down: the seam's stderr passes through" "$err" "rate limit cool-down for 600s more"
assert_silent "cool-down: nothing on stdout" "$out"
assert_eq "cool-down: no read after the refused one" 1 "$(wc -l <"$STUB_CALLS" | tr -d ' ')"
for kind in runs check-runs; do
  STUB_MODE=fail-page-2 STUB_FAIL_KIND=$kind run commit-checks "$REPO" "$(sha_of main-push-events)"
  assert_exit "failed second $kind page: exit 1" 1 "$rc"
  assert_silent "failed second $kind page: nothing on stdout, not page 1's checks" "$out"
  assert_contains "failed second $kind page: gh's error passes through" "$err" "HTTP 502"
done
STUB_MODE=truncated run commit-checks "$REPO" "$sha"
assert_exit "an answer that is not JSON: exit 1" 1 "$rc"
assert_silent "an answer that is not JSON: nothing on stdout" "$out"
assert_contains "an answer that is not JSON: stderr names the read" "$err" "commit-checks $REPO $sha: the answers did not parse"
STUB_MODE=no-checks run commit-checks "$REPO" "$sha"
assert_exit "a commit with no checks: the read succeeds" 0 "$rc"
assert_eq "a commit with no checks: no lines, not one blank line" 0 "$(wc -c <"$TEST_TMPDIR/out" | tr -d ' ')"

bucket_of_lone_row() {
  jq -nc --arg k "$1" --arg s "$2" --arg c "$3" --arg t "$4" \
    '[{kind: $k, name: "x", workflow: "", event: "", app: "", id: "1", status: $s, conclusion: $c, state: $t,
       started_at: "", completed_at: "", created_at: ""}]' | jq -r -f "$SCRIPT_DIR/check-rollup.jq" | jq -r '.[0].bucket'
}
while read -r kind status conclusion state want; do
  [[ $status == - ]] && status=''
  [[ $conclusion == - ]] && conclusion=''
  [[ $state == - ]] && state=''
  assert_eq "bucket: $kind status=${status:-''} conclusion=${conclusion:-''} state=${state:-''}" "$want" \
    "$(bucket_of_lone_row "$kind" "$status" "$conclusion" "$state")"
done <<'EOF'
run completed success - pass
run completed skipped - skipping
run completed neutral - skipping
run completed cancelled - cancel
run completed failure - fail
run completed timed_out - fail
run completed action_required - fail
run completed stale - fail
run completed startup_failure - fail
run completed - - pending
run COMPLETED SUCCESS - pass
run queued - - pending
run in_progress - - pending
run waiting - - pending
run in_progress failure - pending
status - - success pass
status - - failure fail
status - - error fail
status - - pending pending
status - - EXPECTED pending
EOF

winner_of() {
  jq -c 'map({kind: "run", name: "x", workflow: "", event: "", app: "1", id: "", status: "completed", conclusion: "",
      state: "", started_at: "", completed_at: "", created_at: ""} + .)' <<<"$1" |
    jq -c -f "$SCRIPT_DIR/check-rollup.jq" | jq -r --argjson r "$1" '.[] | "\($r[.i].id) \(.bucket)"'
}
assert_eq "winner: a run not started yet beats an older completed run" "902 pending" \
  "$(winner_of '[{"id":"902","status":"queued"},{"id":"901","conclusion":"success","started_at":"2026-10-14T10:00:00Z"}]')"
assert_eq "winner: a run not started yet wins from either input position" "902 pending" \
  "$(winner_of '[{"id":"901","conclusion":"success","started_at":"2026-10-14T10:00:00Z"},{"id":"902","status":"queued"}]')"
assert_eq "winner: of two runs not started, the higher id" "902 pending" \
  "$(winner_of '[{"id":"902","status":"queued"},{"id":"901","status":"waiting"}]')"
assert_eq "winner: a tie on start time goes to the higher id" "902 fail" \
  "$(winner_of '[{"id":"902","conclusion":"failure","started_at":"2026-10-14T10:00:00Z"},{"id":"901","conclusion":"success","started_at":"2026-10-14T10:00:00Z"}]')"
assert_eq "winner: a tie on start time goes to the higher id from either position" "902 fail" \
  "$(winner_of '[{"id":"901","conclusion":"success","started_at":"2026-10-14T10:00:00Z"},{"id":"902","conclusion":"failure","started_at":"2026-10-14T10:00:00Z"}]')"
assert_eq "winner: a higher id beats a later start" "902 fail" \
  "$(winner_of '[{"id":"902","conclusion":"failure","started_at":"2026-10-14T10:00:00Z"},{"id":"901","conclusion":"success","started_at":"2026-10-14T10:05:00Z"}]')"
assert_eq "winner: rows with no id fall back to start time" "fail" \
  "$(winner_of '[{"id":"","conclusion":"failure","started_at":"2026-10-14T10:05:00Z"},{"id":"","conclusion":"success","started_at":"2026-10-14T10:00:00Z"}]' | cut -d' ' -f2)"
assert_eq "winner: a lower-id run queued after a failure does not hide it" "101 fail" \
  "$(winner_of '[{"id":"101","conclusion":"failure","started_at":"2026-10-14T10:00:00Z"},{"id":"100","status":"queued"}]')"
assert_eq "winner: a lower-id queued run does not hide a failure from either position" "101 fail" \
  "$(winner_of '[{"id":"100","status":"queued"},{"id":"101","conclusion":"failure","started_at":"2026-10-14T10:00:00Z"}]')"

rows_prog="$(sed -n "/^rows_prog='/,/^ *created_at: (.created_at | s)})]'/p" "$CHECKS" | sed "1s/^rows_prog='//; \$s/'\$//")"
forged="$(jq -c "$rows_prog" <<<'[{"check_runs":[{"name":"x\nCI Status: pass","check_suite":{"id":1},"id":2}],"statuses":[{"context":"y\r\nCI Status: pass","id":3}]}]')"
assert_eq "a newline in a check-run name or status context never reaches a row, so it cannot forge a watch line" \
  '["x CI Status: pass","y  CI Status: pass"]' "$(jq -c '[.[].name]' <<<"$forged")"

assert_eq "no case-modifying expansion, which bash 3.2 lacks (lib/config-root.sh supports 3.2)" "" \
  "$(grep -n -e ',,}' -e '\^\^}' "$CHECKS" "${BASH_SOURCE[0]}" | grep -v 'grep -n -e')"

report
