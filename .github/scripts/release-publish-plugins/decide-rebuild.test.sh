#!/usr/bin/env bash
# test-scope: .github/scripts/release-publish-plugins/release-breaker.bash docs/conventions/work-items.yaml docs/conventions/pr-pipeline.yaml .github/capabilities/package.json .github/capabilities/plugin-release/run-circuit-breaker.ts .github/capabilities/plugin-release/circuit-breaker.ts .github/capabilities/merge-queue/config.ts .github/capabilities/merge-queue/blocker-issue-publisher.ts .github/capabilities/merge-queue/github-queue-reader.ts .github/capabilities/merge-queue/fixtures/commit-4c46c12-check-runs.json .github/scripts/lib/github-client.mjs .github/scripts/lib/github-request-core.mjs .github/scripts/lib/retry-core.mjs .github/actions/log-api-budget/rate-guard.mjs .github/actions/log-api-budget/rate-limits.json lib/yaml-subset.mjs .github/scripts/lib/step-runtime.mjs
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DECIDE="$SCRIPT_DIR/decide-rebuild.sh"

unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1

TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT
FAILED=0

ok() { printf 'ok - %s\n' "$1"; }
not_ok() {
  printf 'not ok - %s\n' "$1"
  FAILED=1
}
check() {
  if [[ $2 == "$3" ]]; then ok "$1"; else not_ok "$1: expected [$2], got [$3]"; fi
}

mkdir -p "$TMP/bin"
cat >"$TMP/bin/gh" <<'EOF'
#!/usr/bin/env bash
echo "$*" >>"$GH_LOG"
jq_expr=. prev= paginate=
for a in "$@"; do
  [ "$prev" = --jq ] && jq_expr=$a
  [ "$a" = --paginate ] && paginate=yes
  prev=$a
done
case "$1 $2" in
'pr list') json="$FAKE_PRS" ;;
'api graphql')
  if [[ $* == *'mergeQueue(branch'* ]]; then
    if [[ $FAKE_QUEUE == fail ]]; then exit 1; fi
    json=$FAKE_QUEUE
    jq -r "$jq_expr" <<<"$json"
    exit 0
  fi
  if [[ $FAKE_QUEUED == fail ]]; then exit 1; fi
  if [[ -n "${FAKE_NODE_JSON:-}" ]]; then
    json="$FAKE_NODE_JSON"
  else
    json="{\"data\":{\"node\":{\"isInMergeQueue\":$FAKE_QUEUED}}}"
  fi ;;
api\ repos/*)
  # Only the release head has checks, so a read of any other commit fails.
  if [[ $2 != */commits/$HEAD_SHA/* ]]; then exit 8; fi
  if [[ $2 == */statuses\?* ]]; then
    if [[ ${FAKE_STATUSES:-} == fail ]]; then exit 1; fi
    jq -r "$jq_expr" <<<"${FAKE_STATUSES:-[]}"
    exit 0
  fi
  if [[ ${FAKE_RUNS:-} == fail ]]; then exit 1; fi
  if [[ ${FAKE_UNFINISHED:-} == fail && $2 != *check_name=* ]]; then exit 1; fi
  runs=${FAKE_RUNS:-"[{\"started_at\":\"2026-10-18T01:00:00Z\",\"status\":\"completed\",\"conclusion\":\"$FAKE_CI\",\"app\":{\"id\":15368}}]"}
  # Filter on app_id and check_name as the API does, when the query asks for them.
  app=$(sed -n 's/.*[?&]app_id=\([0-9]*\).*/\1/p' <<<"$2")
  name=$(sed -n 's/.*[?&]check_name=\([^&]*\).*/\1/p' <<<"$2" | sed 's/%20/ /g')
  all=$(jq -c --arg app "$app" --arg name "$name" '[.[] | select(($app == "" or (.app.id | tostring) == $app) and ($name == "" or (.name // "ci-status") == $name))]' <<<"$runs")
  size=${FAKE_PAGE_SIZE:-100} page=0
  while
    jq -c --argjson from "$((page * size))" --argjson to "$(((page + 1) * size))" '{check_runs: .[$from:$to]}' <<<"$all" | jq -r "$jq_expr"
    page=$((page + 1))
    [[ $paginate == yes ]] && (($(jq length <<<"$all") > page * size))
  do :; done
  exit 0 ;;
*) exit 9 ;;
esac
jq -r "$jq_expr" <<<"$json"
EOF
chmod +x "$TMP/bin/gh"

tg() { git -C "$R" -c user.name=t -c user.email=t@t.t -c commit.gpgsign=false "$@"; }
commit() { tg commit -q --allow-empty -m "$1"; }

new_fixture() {
  local origin="$TMP/origin.$RANDOM$RANDOM"
  git init -q --bare -b main "$origin"
  R="$(mktemp -d "$TMP/clone.XXXXXX")" || exit 2
  git clone -q "$origin" "$R" 2>/dev/null
  tg checkout -q -b main
  mkdir -p "$R/scripts"
  # shellcheck disable=SC2016  # the stub expands GATE_RC when it runs
  printf '#!/usr/bin/env bash\nexit "${GATE_RC:-0}"\n' >"$R/scripts/check-changelog-fragments.sh"
  chmod +x "$R/scripts/check-changelog-fragments.sh"
  tg add -A
  commit base
  tg checkout -q -b release
  GIT_COMMITTER_DATE="${2:-2026-10-18T00:00:00Z}" commit release
  HEAD_SHA=$(tg rev-parse HEAD)
  tg checkout -q main
  if [[ $1 == yes ]]; then commit 'main moves on'; fi
  tg push -q origin main release:release/plugins
  MAIN_SHA=$(tg rev-parse main)
}

run_decide() {
  : >"$TMP/ghout"
  : >"$TMP/gh.log"
  RC=0
  OUT=$(cd "$R" && env PATH="$TMP/bin:$PATH" GH_LOG="$TMP/gh.log" GH_TOKEN=t HEAD_SHA="$HEAD_SHA" \
    GITHUB_REPOSITORY=o/r GITHUB_OUTPUT="$TMP/ghout" GITHUB_EVENT_NAME=schedule \
    FAKE_PRS="${FAKE_PRS-}" FAKE_QUEUED=false FAKE_CI=success "$@" \
    bash "$DECIDE" "$MAIN_SHA" 2>"$TMP/err") || RC=$?
  GHOUT=$(cat "$TMP/ghout")
}
val() { sed -n "s/^$1=//p" <<<"$GHOUT"; }
pr_json() { printf '[{"id":"PR_n","number":7,"headRefOid":"%s","mergeable":"%s","isCrossRepository":false,"labels":[%s]}]' "$HEAD_SHA" "$1" "${2:+{\"name\":\"$2\"\}}"; }

echo '# no open release pull request'
new_fixture no
FAKE_PRS='[]' run_decide
check 'none: exit 0' 0 "$RC"
check 'none: rebuild' true "$(val rebuild)"
check 'none: found=false' false "$(val found)"

echo '# queued release pull request that main went stale under'
new_fixture no
FAKE_PRS="$(pr_json MERGEABLE)" run_decide FAKE_QUEUED=true GATE_RC=1
check 'queued: exit 0' 0 "$RC"
check 'queued: no rebuild' false "$(val rebuild)"
check 'queued: notice names the pull request and its queued head' 1 "$(grep -c "^::notice::.*#7 .*merge queue at $HEAD_SHA" <<<"$OUT" || true)"
check 'queued: pull request outputs still written' "PR_n 7 $HEAD_SHA" "$(val id) $(val number) $(val head)"

echo '# queued release pull request with a merge conflict'
new_fixture no
FAKE_PRS="$(pr_json CONFLICTING)" run_decide FAKE_QUEUED=true
check 'queued conflict: no rebuild' false "$(val rebuild)"

echo '# queue lookup fails'
new_fixture no
FAKE_PRS="$(pr_json MERGEABLE)" run_decide FAKE_QUEUED=fail GATE_RC=1
check 'lookup failure: non-zero exit' 1 "$((RC != 0))"
check 'lookup failure: no rebuild written' '' "$(val rebuild)"

echo '# not queued, main changed a file it changes'
new_fixture no
FAKE_PRS="$(pr_json MERGEABLE)" run_decide GATE_RC=1
check 'stale: exit 0' 0 "$RC"
check 'stale: rebuild' true "$(val rebuild)"
check 'stale: tree back on main' "$MAIN_SHA" "$(tg rev-parse HEAD)"

echo '# not queued, merge conflict'
new_fixture no
FAKE_PRS="$(pr_json CONFLICTING)" run_decide
check 'conflict: rebuild' true "$(val rebuild)"

echo '# not queued, the circuit breaker fails to run'
new_fixture no
FAKE_PRS="$(pr_json CONFLICTING)" run_decide CIRCUIT_BREAKER_CLI="$TMP/absent-breaker.ts"
check 'breaker failure: non-zero exit' 1 "$((RC != 0))"
check 'breaker failure: no rebuild written' '' "$(val rebuild)"

echo '# not queued, current'
new_fixture no
FAKE_PRS="$(pr_json MERGEABLE)" run_decide GATE_RC=0 FAKE_CI=failure
check 'current: exit 0' 0 "$RC"
check 'current: no rebuild (a failure on a current base is not rebuilt)' false "$(val rebuild)"

echo '# not queued, base behind main, ci-status failed'
new_fixture yes
FAKE_PRS="$(pr_json MERGEABLE)" run_decide GATE_RC=0 FAKE_CI=failure
check 'behind+failed: rebuild' true "$(val rebuild)"

echo '# not queued, base behind main, the check read fails'
new_fixture yes
FAKE_PRS="$(pr_json MERGEABLE)" run_decide GATE_RC=0 FAKE_RUNS=fail
check 'behind read failure: non-zero exit' 1 "$((RC != 0))"
check 'behind read failure: no rebuild written' '' "$(val rebuild)"

echo '# not queued, base behind main, ci-status failed, hold labels'
new_fixture yes
FAKE_PRS="$(pr_json MERGEABLE do-not-merge)" run_decide GATE_RC=0 FAKE_CI=failure
check 'do-not-merge: no rebuild' 'false ' "$(val rebuild) $(val deferred)"
check 'do-not-merge: held' 1 "$(grep -cx 'held=true' <<<"$GHOUT")"
FAKE_PRS="$(pr_json MERGEABLE needs-human)" run_decide GATE_RC=0 FAKE_CI=failure
check 'needs-human: no rebuild' 'false ' "$(val rebuild) $(val deferred)"
FAKE_PRS="$(pr_json MERGEABLE 'security: outside-actor')" run_decide GATE_RC=0 FAKE_CI=failure
check 'outside-actor hold alone: no rebuild' 'false ' "$(val rebuild) $(val deferred)"
check 'outside-actor hold alone: the notice names it' 1 "$(grep -c '^::notice::.*security: outside-actor' <<<"$OUT")"
FAKE_PRS="$(pr_json MERGEABLE | jq -c '.[0].labels = [{"name":"pr-verify-failed"},{"name":"do-not-merge"}]')" run_decide GATE_RC=0 FAKE_CI=failure
check 'pr-verify-failed beside a hold: no rebuild' false "$(val rebuild)"
check 'pr-verify-failed beside a hold: only the hold is named' '1 0' "$(grep -c '^::notice::.*do-not-merge' <<<"$OUT") $(grep -c 'pr-verify-failed' <<<"$OUT" || true)"
FAKE_PRS="$(pr_json MERGEABLE | jq -c '.[0].labels = [{"name":"needs-human"},{"name":"do-not-merge"}]')" run_decide GATE_RC=0 FAKE_CI=failure
check 'two holds: both on one notice line' '1 1' "$(grep -c '^::notice::.*do-not-merge.*needs-human' <<<"$OUT") $(wc -l <<<"$OUT")"
FAKE_PRS="$(pr_json MERGEABLE pr-verify-failed)" run_decide GATE_RC=0 FAKE_CI=failure
check 'pr-verify-failed: rebuild (a new head can clear it)' true "$(val rebuild)"
check 'pr-verify-failed: not held' 0 "$(grep -c '^held=' <<<"$GHOUT" || true)"
FAKE_PRS="$(pr_json MERGEABLE | jq -c '.[0].labels = null')" run_decide GATE_RC=0 FAKE_CI=failure
check 'hold read failure: non-zero exit' 1 "$((RC != 0))"
check 'hold read failure: no rebuild written' '' "$(val rebuild)"
FAKE_PRS="$(pr_json MERGEABLE do-not-merge)" run_decide GITHUB_EVENT_NAME=push GATE_RC=0 FAKE_CI=failure
check 'push do-not-merge: no rebuild, not deferred' 'false ' "$(val rebuild) $(val deferred)"
FAKE_PRS="$(pr_json MERGEABLE do-not-merge)" run_decide GITHUB_EVENT_NAME=workflow_dispatch GATE_RC=0 FAKE_CI=failure
check 'dispatch do-not-merge: no rebuild' 'false ' "$(val rebuild) $(val deferred)"
FAKE_PRS="$(pr_json MERGEABLE some-other-label)" run_decide GATE_RC=0 FAKE_CI=failure
check 'other label: rebuild' true "$(val rebuild)"

mkdir -p "$TMP/percent"
printf '#!/usr/bin/env bash\necho "held by 100%%0Adone"\n' >"$TMP/percent/node"
chmod +x "$TMP/percent/node"
for ci in failure success; do
  FAKE_PRS="$(
    set -e
    pr_json MERGEABLE do-not-merge
  )" run_decide GATE_RC=0 FAKE_CI=$ci PATH="$TMP/percent:$TMP/bin:$PATH"
  check "ci-status $ci: a percent sign in a hold reason is escaped" 1 "$(grep -c '^::notice::.*100%250Adone' <<<"$OUT" || true)"
done

echo '# not queued, main changed a file it changes, hold label'
new_fixture no
FAKE_PRS="$(pr_json MERGEABLE do-not-merge)" run_decide GATE_RC=1
check 'stale do-not-merge: rebuild (only the failure branch skips)' true "$(val rebuild)"

echo '# not queued, merge conflict, hold label'
new_fixture no
FAKE_PRS="$(pr_json CONFLICTING do-not-merge)" run_decide
check 'conflict do-not-merge: rebuild (only the failure branch skips)' true "$(val rebuild)"
FAKE_PRS="$(pr_json CONFLICTING do-not-merge)" run_decide GITHUB_EVENT_NAME=push FAKE_RUNS='[]'
check 'push conflict do-not-merge: rebuild' true "$(val rebuild)"

echo '# not queued, base behind main, ci-status passed'
new_fixture yes
FAKE_PRS="$(pr_json MERGEABLE)" run_decide GATE_RC=0 FAKE_CI=success
check 'behind+passed: no rebuild' false "$(val rebuild)"
FAKE_PRS="$(pr_json MERGEABLE do-not-merge)" run_decide GATE_RC=0 FAKE_CI=success
check 'behind+passed, held: no failure notice' '0 false' "$(grep -c 'ci-status failed' <<<"$OUT" || true) $(val rebuild)"
check 'behind+passed, held: not queued' true "$(val held)"
FAKE_PRS="$(pr_json MERGEABLE pr-verify-failed)" run_decide GATE_RC=0 FAKE_CI=success
check 'behind+passed, pr-verify-failed: not queued, not rebuilt' 'true false' "$(val held) $(val rebuild)"
FAKE_PRS="$(pr_json MERGEABLE | jq -c '.[0].labels = null')" run_decide GATE_RC=0 FAKE_CI=success
check 'behind+passed, hold read failure: non-zero exit (never queued)' 1 "$((RC != 0))"
check 'behind+passed, hold read failure: no rebuild or held written' ' ' "$(val rebuild) $(val held)"

echo '# not queued, current, hold labels keep it out of the merge queue'
new_fixture no
for label in pr-verify-failed do-not-merge needs-human; do
  FAKE_PRS="$(pr_json MERGEABLE "$label")" run_decide GATE_RC=0
  check "current $label: exit 0" 0 "$RC"
  check "current $label: held, no rebuild" 'true false' "$(val held) $(val rebuild)"
  check "current $label: the notice names it" 1 "$(grep -c "^::notice::.*not queuing.*'$label'" <<<"$OUT" || true)"
done
FAKE_PRS="$(pr_json MERGEABLE)" run_decide GATE_RC=0
check 'current, no label: not held' '' "$(val held)"
FAKE_PRS="$(pr_json MERGEABLE needs-issue-linkage)" run_decide GATE_RC=0
check 'current, other label: not held' '' "$(val held)"

run() { printf '{"started_at":%s,"status":"completed","conclusion":"%s","app":{"id":%s}}' "$1" "$2" "${3:-15368}"; }
t1='"2026-10-18T01:00:00Z"' t2='"2026-10-18T02:00:00Z"'

echo '# base behind main: another app posts a later ci-status success'
new_fixture yes
FAKE_PRS="$(pr_json MERGEABLE)" run_decide GATE_RC=0 FAKE_RUNS="[$(run "$t1" failure),$(run "$t2" success 99)]"
check 'other app: its later success does not decide (rebuild)' true "$(val rebuild)"
check 'other app: reads only GitHub Actions runs' 1 "$(grep -c 'check_name=ci-status&app_id=15368' "$TMP/gh.log" || true)"

echo '# base behind main: two runs start at the same time, one failed'
new_fixture yes
FAKE_PRS="$(pr_json MERGEABLE)" run_decide GATE_RC=0 FAKE_RUNS="[$(run "$t1" failure),$(run "$t1" success)]"
check 'tie: the failure decides (rebuild)' true "$(val rebuild)"

echo '# base behind main: a failed run with no start time beside a later success'
new_fixture yes
FAKE_PRS="$(pr_json MERGEABLE)" run_decide GATE_RC=0 FAKE_RUNS="[$(run "$t2" success),$(run null failure)]"
check 'no start time: the failure decides (rebuild)' true "$(val rebuild)"

echo '# base behind main: an earlier failure, then a later success'
new_fixture yes
FAKE_PRS="$(pr_json MERGEABLE)" run_decide GATE_RC=0 FAKE_RUNS="[$(run "$t1" failure),$(run "$t2" success)]"
check 'later success: no rebuild' false "$(val rebuild)"

ci_status() { env PATH="$TMP/bin:$PATH" GH_LOG=/dev/null HEAD_SHA="$HEAD_SHA" GITHUB_REPOSITORY=o/r FAKE_RUNS="$1" bash "$SCRIPT_DIR/ci-status.sh" "$HEAD_SHA"; }
echo '# ci-status.sh'
check 'ci-status: no run is pending' pending "$(ci_status '[]')"
check 'ci-status: only another app ran, pending' pending "$(ci_status "[$(run "$t2" success 99)]")"
check 'ci-status: a running run is pending' pending "$(ci_status "[$(run "$t1" success),{\"started_at\":$t2,\"status\":\"in_progress\",\"conclusion\":null,\"app\":{\"id\":15368}}]")"
check 'ci-status: a later success passes' success "$(ci_status "[$(run "$t1" failure),$(run "$t2" success)]")"
check 'ci-status: a tied cancel and failure is failure' failure "$(ci_status "[$(run "$t1" cancelled),$(run "$t1" failure)]")"
check 'ci-status: a tied failure and cancel is failure' failure "$(ci_status "[$(run "$t1" failure),$(run "$t1" cancelled)]")"
check 'ci-status: a lone cancel is cancelled' cancelled "$(ci_status "[$(run "$t1" cancelled)]")"

named() { printf '{"name":"%s","started_at":%s,"status":"completed","conclusion":"%s","app":{"id":15368}}' "$1" "$2" "$3"; }
check 'ci-status: CI Status decides, not an older ci-status' success "$(ci_status "[$(named 'CI Status' "$t1" success),$(named ci-status "$t2" failure)]")"
check 'ci-status: a red CI Status is failure' failure "$(ci_status "[$(named 'CI Status' "$t1" failure),$(named ci-status "$t1" failure)]")"
check 'ci-status: ci-status decides a SHA with no CI Status run' failure "$(ci_status "[$(named ci-status "$t1" failure)]")"
CI_LOG="$TMP/ci-status.log"
: >"$CI_LOG"
env PATH="$TMP/bin:$PATH" GH_LOG="$CI_LOG" HEAD_SHA="$HEAD_SHA" GITHUB_REPOSITORY=o/r FAKE_RUNS="[$(named 'CI Status' "$t1" success)]" bash "$SCRIPT_DIR/ci-status.sh" "$HEAD_SHA" >/dev/null
check 'ci-status: a SHA with a CI Status run reads it alone' '1 0' "$(grep -c 'check_name=CI%20Status&app_id=15368' "$CI_LOG") $(grep -c 'check_name=ci-status' "$CI_LOG")"

pr_verify() { env PATH="$TMP/bin:$PATH" GH_LOG=/dev/null HEAD_SHA="$HEAD_SHA" GITHUB_REPOSITORY=o/r FAKE_STATUSES="$1" bash "$SCRIPT_DIR/ci-status.sh" --verify "$HEAD_SHA"; }
status() { printf '{"context":"%s","state":"%s","creator":{"id":%s}}' "$1" "$2" "${3:-41898282}"; }
echo '# ci-status.sh --verify'
check 'verify: no status is empty' '' "$(pr_verify '[]')"
check 'verify: only another context is empty' '' "$(pr_verify "[$(status ci-status success)]")"
check 'verify: pending' pending "$(pr_verify "[$(status pr-verify pending)]")"
check 'verify: success' success "$(pr_verify "[$(status pr-verify success)]")"
check 'verify: failure' failure "$(pr_verify "[$(status pr-verify failure)]")"
check 'verify: the newest status decides' failure "$(pr_verify "[$(status pr-verify failure),$(status pr-verify success)]")"
check 'verify: another creator is ignored' failure "$(pr_verify "[$(status pr-verify success 12345),$(status pr-verify failure)]")"
check 'verify: only another creator is empty' '' "$(pr_verify "[$(status pr-verify success 583231)]")"
RC=$(
  pr_verify fail >/dev/null 2>&1
  echo $?
)
check 'verify: a failed read exits non-zero' 1 "$RC"

echo '# gate error'
new_fixture no
FAKE_PRS="$(pr_json MERGEABLE)" run_decide GATE_RC=2
check 'gate error: exit 2' 2 "$RC"
check 'gate error: no rebuild written' '' "$(val rebuild)"

echo '# push: no open release pull request'
new_fixture no
FAKE_PRS='[]' run_decide GITHUB_EVENT_NAME=push
check 'push none: exit 0' 0 "$RC"
check 'push none: builds one (no checks to cancel)' 'true ' "$(val rebuild) $(val deferred)"

echo '# push: main changed a file it changes, no checks running'
new_fixture no
FAKE_PRS="$(pr_json MERGEABLE)" run_decide GITHUB_EVENT_NAME=push GATE_RC=1
check 'push stale: exit 0' 0 "$RC"
check 'push stale: rebuild, not deferred' 'true ' "$(val rebuild) $(val deferred)"
check 'push stale: tree back on main' "$MAIN_SHA" "$(tg rev-parse HEAD)"

echo '# push: main changed a file it changes, checks running'
new_fixture no
FAKE_PRS="$(pr_json MERGEABLE)" run_decide GITHUB_EVENT_NAME=push GATE_RC=1 FAKE_RUNS="[{\"started_at\":\"2026-10-18T01:00:00Z\",\"status\":\"in_progress\",\"conclusion\":null,\"app\":{\"id\":15368}}]"
check 'push stale+running: no rebuild, deferred' 'false true' "$(val rebuild) $(val deferred)"

echo '# push: main changed a file it changes, no check has started'
new_fixture no
FAKE_PRS="$(pr_json MERGEABLE)" run_decide GITHUB_EVENT_NAME=push GATE_RC=1 FAKE_RUNS='[]'
check 'push stale+no run: no rebuild, deferred' 'false true' "$(val rebuild) $(val deferred)"

echo '# push: the check read fails'
new_fixture no
FAKE_PRS="$(pr_json MERGEABLE)" run_decide GITHUB_EVENT_NAME=push GATE_RC=1 FAKE_RUNS=fail
check 'push read failure: non-zero exit' 1 "$((RC != 0))"
check 'push read failure: no rebuild written' '' "$(val rebuild)"

echo '# push: merge conflict, no checks running'
new_fixture no
FAKE_PRS="$(pr_json CONFLICTING)" run_decide GITHUB_EVENT_NAME=push
check 'push conflict: rebuild, not deferred' 'true ' "$(val rebuild) $(val deferred)"

echo '# push: merge conflict, checks running'
new_fixture no
FAKE_PRS="$(pr_json CONFLICTING)" run_decide GITHUB_EVENT_NAME=push FAKE_RUNS="[{\"started_at\":\"2026-10-18T01:00:00Z\",\"status\":\"in_progress\",\"conclusion\":null,\"app\":{\"id\":15368}}]"
check 'push conflict+running: no rebuild, deferred' 'false true' "$(val rebuild) $(val deferred)"

echo '# push: merge conflict, no run on the head'
new_fixture no
FAKE_PRS="$(pr_json CONFLICTING)" run_decide GITHUB_EVENT_NAME=push FAKE_RUNS='[]'
check 'push conflict+no run: rebuild, not deferred' 'true ' "$(val rebuild) $(val deferred)"

echo '# push: merge conflict, the check-run list read fails'
new_fixture no
FAKE_PRS="$(pr_json CONFLICTING)" run_decide GITHUB_EVENT_NAME=push FAKE_RUNS='[]' FAKE_UNFINISHED=fail
check 'push conflict list read failure: non-zero exit' 1 "$((RC != 0))"
check 'push conflict list read failure: no rebuild written' '' "$(val rebuild)"

echo '# push: base behind main, ci-status failed'
new_fixture yes
FAKE_PRS="$(pr_json MERGEABLE)" run_decide GITHUB_EVENT_NAME=push GATE_RC=0 FAKE_CI=failure
check 'push behind+failed: rebuild, not deferred' 'true ' "$(val rebuild) $(val deferred)"

echo '# push: base behind main, the check read fails'
new_fixture yes
FAKE_PRS="$(pr_json MERGEABLE)" run_decide GITHUB_EVENT_NAME=push GATE_RC=0 FAKE_RUNS=fail
check 'push behind read failure: non-zero exit' 1 "$((RC != 0))"
check 'push behind read failure: no rebuild written' '' "$(val rebuild)"

echo '# push: current'
new_fixture no
FAKE_PRS="$(pr_json MERGEABLE)" run_decide GITHUB_EVENT_NAME=push GATE_RC=0
check 'push current: no rebuild, not deferred' 'false ' "$(val rebuild) $(val deferred)"

lane() { printf '{"name":"test-bash","started_at":"2026-10-18T01:00:00Z","status":"%s","conclusion":%s,"app":{"id":%s}}' "$1" "$([[ $1 == completed ]] && echo '"success"' || echo null)" "${2:-15368}"; }
red="$(run "$t1" failure)"

echo '# push: ci-status completed red while a lane runs'
new_fixture yes
FAKE_PRS="$(pr_json MERGEABLE)" run_decide GITHUB_EVENT_NAME=push GATE_RC=0 FAKE_RUNS="[$red,$(lane in_progress)]"
check 'push red+lane running: no rebuild, deferred' 'false true' "$(val rebuild) $(val deferred)"
check 'push red+lane running: reads only GitHub Actions runs' 1 "$(grep -c 'check-runs?app_id=15368&filter=all' "$TMP/gh.log" || true)"

echo '# push: ci-status completed red while a lane waits for a runner'
new_fixture yes
FAKE_PRS="$(pr_json MERGEABLE)" run_decide GITHUB_EVENT_NAME=push GATE_RC=0 FAKE_RUNS="[$red,$(lane queued)]"
check 'push red+lane queued: no rebuild, deferred' 'false true' "$(val rebuild) $(val deferred)"

echo '# push: main changed a file it changes while a lane runs'
new_fixture no
FAKE_PRS="$(pr_json MERGEABLE)" run_decide GITHUB_EVENT_NAME=push GATE_RC=1 FAKE_RUNS="[$(run "$t1" success),$(lane in_progress)]"
check 'push stale+lane running: no rebuild, deferred' 'false true' "$(val rebuild) $(val deferred)"

echo '# push: only another app has a run in progress'
new_fixture yes
FAKE_PRS="$(pr_json MERGEABLE)" run_decide GITHUB_EVENT_NAME=push GATE_RC=0 FAKE_RUNS="[$red,$(lane in_progress 99)]"
check 'push other app running: rebuild, not deferred' 'true ' "$(val rebuild) $(val deferred)"

echo '# push: every run completed'
new_fixture yes
FAKE_PRS="$(pr_json MERGEABLE)" run_decide GITHUB_EVENT_NAME=push GATE_RC=0 FAKE_RUNS="[$red,$(lane completed)]"
check 'push all completed: rebuild, not deferred' 'true ' "$(val rebuild) $(val deferred)"

echo '# push: the run in progress is on a later page'
new_fixture yes
FAKE_PRS="$(pr_json MERGEABLE)" run_decide GITHUB_EVENT_NAME=push GATE_RC=0 FAKE_PAGE_SIZE=2 FAKE_RUNS="[$red,$(lane completed),$(lane completed),$(lane in_progress)]"
check 'push page crossed, lane running: no rebuild, deferred' 'false true' "$(val rebuild) $(val deferred)"

echo '# push: every run completed, across pages'
new_fixture yes
FAKE_PRS="$(pr_json MERGEABLE)" run_decide GITHUB_EVENT_NAME=push GATE_RC=0 FAKE_PAGE_SIZE=2 FAKE_RUNS="[$red,$(lane completed),$(lane completed),$(lane completed)]"
check 'push page crossed, all completed: rebuild, not deferred' 'true ' "$(val rebuild) $(val deferred)"

echo '# push: the check-run list read fails'
new_fixture yes
FAKE_PRS="$(pr_json MERGEABLE)" run_decide GITHUB_EVENT_NAME=push GATE_RC=0 FAKE_RUNS="[$red]" FAKE_UNFINISHED=fail
check 'push list read failure: non-zero exit' 1 "$((RC != 0))"
check 'push list read failure: no rebuild written' '' "$(val rebuild)"

echo '# schedule: main changed a file it changes while a lane runs'
new_fixture no
FAKE_PRS="$(pr_json MERGEABLE)" run_decide GATE_RC=1 FAKE_RUNS="[$(run "$t1" success),$(lane in_progress)]"
check 'schedule stale+lane running: rebuild, not deferred' 'true ' "$(val rebuild) $(val deferred)"

echo '# workflow_dispatch: main changed a file it changes'
new_fixture no
FAKE_PRS="$(pr_json MERGEABLE)" run_decide GITHUB_EVENT_NAME=workflow_dispatch GATE_RC=1
check 'dispatch stale: rebuild' true "$(val rebuild)"
FAKE_PRS="$(pr_json MERGEABLE)" run_decide GITHUB_EVENT_NAME=workflow_dispatch GATE_RC=1 FAKE_RUNS="[$(run "$t1" success),$(lane in_progress)]"
check 'dispatch stale+lane running: rebuild, not deferred' 'true ' "$(val rebuild) $(val deferred)"

built_ago() { printf '@%s +0000' "$(($(date +%s) - $1 * 60))"; }

echo '# settle window: main changed a file it changes, built 30 min ago'
new_fixture no "$(built_ago 30)"
FAKE_PRS="$(pr_json MERGEABLE)" run_decide GATE_RC=1
check 'settle schedule: exit 0' 0 "$RC"
check 'settle schedule: no rebuild, deferred' 'false true' "$(val rebuild) $(val deferred)"
check 'settle schedule: notice names the window' 1 "$(grep -c '^::notice::.*#7 .*built 30 min ago.*120 min settle window' <<<"$OUT" || true)"
check 'settle schedule: tree back on main' "$MAIN_SHA" "$(tg rev-parse HEAD)"
FAKE_PRS="$(pr_json MERGEABLE)" run_decide GITHUB_EVENT_NAME=workflow_run GATE_RC=1
check 'settle workflow_run: no rebuild, deferred' 'false true' "$(val rebuild) $(val deferred)"
FAKE_PRS="$(pr_json MERGEABLE)" run_decide GITHUB_EVENT_NAME=push GATE_RC=1
check 'settle push, no checks running: no rebuild, deferred' 'false true' "$(val rebuild) $(val deferred)"

echo '# settle window: built 119 min ago, still inside'
new_fixture no "$(built_ago 119)"
FAKE_PRS="$(pr_json MERGEABLE)" run_decide GATE_RC=1
check 'settle 119 min: no rebuild, deferred' 'false true' "$(val rebuild) $(val deferred)"

echo '# settle window: built 121 min ago, past it'
new_fixture no "$(built_ago 121)"
FAKE_PRS="$(pr_json MERGEABLE)" run_decide GATE_RC=1
check 'settle 121 min: rebuild, not deferred' 'true ' "$(val rebuild) $(val deferred)"

echo '# settle window: a dispatch rebuilds inside it'
new_fixture no "$(built_ago 30)"
FAKE_PRS="$(pr_json MERGEABLE)" run_decide GITHUB_EVENT_NAME=workflow_dispatch GATE_RC=1
check 'settle dispatch: rebuild, not deferred' 'true ' "$(val rebuild) $(val deferred)"

echo '# settle window: a merge conflict rebuilds inside it'
new_fixture no "$(built_ago 30)"
FAKE_PRS="$(pr_json CONFLICTING)" run_decide
check 'settle conflict: rebuild, not deferred' 'true ' "$(val rebuild) $(val deferred)"

echo '# settle window: ci-status failed on a base behind main rebuilds inside it'
new_fixture yes "$(built_ago 30)"
FAKE_PRS="$(pr_json MERGEABLE)" run_decide GATE_RC=0 FAKE_CI=failure
check 'settle behind+failed: rebuild, not deferred' 'true ' "$(val rebuild) $(val deferred)"

echo '# settle window: a current release is not deferred'
new_fixture no "$(built_ago 30)"
FAKE_PRS="$(pr_json MERGEABLE)" run_decide GATE_RC=0
check 'settle current: no rebuild, not deferred' 'false ' "$(val rebuild) $(val deferred)"

new_fixture no
tg checkout -q -b release-files
mkdir -p "$R/plugins/a/.claude-plugin"
echo '{}' >"$R/plugins/a/.claude-plugin/plugin.json"
echo '# a' >"$R/plugins/a/CHANGELOG.md"
tg add -A
commit 'release a'
REL_SHA=$(tg rev-parse HEAD)
tg checkout -q main
entry() {
  local n=$1 total=$2
  shift 2
  jq -nc --argjson n "$n" --argjson total "$total" '{pullRequest: {number: $n, files: {totalCount: $total, nodes: ($ARGS.positional | map({path: .}))}}}' --args "$@"
}
queue() {
  local total=$1
  shift
  jq -nc --argjson total "$total" '{data: {repository: {mergeQueue: {id: "MQ_1", entries: {totalCount: $total, nodes: ($ARGS.positional | map(fromjson))}}}}}' --args "$@"
}
run_ahead() {
  : >"$TMP/gh.log"
  RC=0
  OUT=$(cd "$R" && env PATH="$TMP/bin:$PATH" GH_LOG="$TMP/gh.log" GH_TOKEN=t GITHUB_REPOSITORY=o/r \
    FAKE_QUEUE="$1" bash "$SCRIPT_DIR/queue-ahead.sh" "$MAIN_SHA" "$REL_SHA" 2>"$TMP/err") || RC=$?
}
ahead() { sed -n 's/^ahead=//p' <<<"$OUT"; }

echo '# queue-ahead: an empty queue'
run_ahead "$(queue 0)"
check 'empty queue: exit 0' 0 "$RC"
check 'empty queue: its id, nothing ahead' 'queue=MQ_1' "$OUT"
check 'empty queue: one API call' 1 "$(wc -l <"$TMP/gh.log")"

echo '# queue-ahead: main has no merge queue'
run_ahead '{"data":{"repository":{"mergeQueue":null}}}'
check 'no queue: exit 0, empty id' '0 queue=' "$RC $OUT"

echo '# queue-ahead: an entry ahead changes a file the release changes'
run_ahead "$(queue 2 "$(entry 5 2 plugins/b/x.md plugins/a/.claude-plugin/plugin.json)" "$(entry 6 1 plugins/c/y.md)")"
check 'overlap: exit 0' 0 "$RC"
check 'overlap: names that entry and the file' '#5 changes plugins/a/.claude-plugin/plugin.json' "$(ahead)"

echo '# queue-ahead: the entries ahead change other files'
run_ahead "$(queue 2 "$(entry 5 1 plugins/b/x.md)" "$(entry 6 1 plugins/a/README.md)")"
check 'no overlap: nothing ahead' '' "$(ahead)"
check 'no overlap: the queue id' MQ_1 "$(sed -n 's/^queue=//p' <<<"$OUT")"

echo '# queue-ahead: reads it cannot list in full count as an overlap'
run_ahead "$(queue 1 "$(entry 5 101 plugins/b/x.md)")"
check 'files past the page: counted' '#5 changes more than 1 files' "$(ahead)"
run_ahead "$(queue 101 "$(entry 5 1 plugins/b/x.md)")"
check 'entries past the page: counted' 'more than 1 pull requests are queued' "$(ahead)"
run_ahead "$(queue 1 '{"pullRequest":null}')"
check 'an entry with no pull request: skipped' '0 ' "$RC $(ahead)"

echo '# queue-ahead: the read fails'
run_ahead fail
check 'lookup failure: non-zero exit' 1 "$((RC != 0))"
run_ahead '{"errors":[{"message":"boom"}]}'
check 'no repository in the response: non-zero exit' 1 "$((RC != 0))"
check 'no repository in the response: no queue line' '' "$(grep '^queue=' <<<"$OUT" || true)"

echo '# circuit breaker: trips on 2 actionable merge-queue ejections at current tip'
new_fixture no
EJECT_NODE="$(jq -cn --arg sha "$HEAD_SHA" '{data:{node:{isInMergeQueue:false,timelineItems:{nodes:[
  {__typename:"RemovedFromMergeQueueEvent",reason:"failed_checks",createdAt:"2026-12-17T01:00:00Z",beforeCommit:{oid:$sha}},
  {__typename:"RemovedFromMergeQueueEvent",reason:"failed_checks",createdAt:"2026-12-17T02:00:00Z",beforeCommit:{oid:$sha}}
]}}}}')"
FAKE_PRS="$(pr_json MERGEABLE)" run_decide GATE_RC=0 FAKE_CI=success FAKE_NODE_JSON="$EJECT_NODE"
check 'circuit breaker 2 ejections: exit 0' 0 "$RC"
check 'circuit breaker 2 ejections: no rebuild, tripped' 'false true trip-blocker' "$(val rebuild) $(val tripped) $(val circuit-action)"
check 'circuit breaker 2 ejections: trip-json names reason' 'ejection-threshold-reached' "$(val trip-json | jq -r '.reason')"

echo '# circuit breaker: trips on PR CI failure at tip'
new_fixture no
FAKE_PRS="$(pr_json MERGEABLE)" run_decide GATE_RC=0 FAKE_CI=failure
check 'circuit breaker ci failure at tip: tripped' 'false true pr-ci-failure-at-tip' "$(val rebuild) $(val tripped) $(val trip-json | jq -r '.reason')"

echo '# circuit breaker: trips on rebuild-budget-exhausted when already force-pushed onto main'
new_fixture no
FORCE_NODE="$(jq -cn --arg main "$MAIN_SHA" '{data:{node:{isInMergeQueue:false,timelineItems:{nodes:[
  {__typename:"HeadRefForcePushedEvent",afterCommit:{parents:{nodes:[{oid:$main}]}}}
]}}}}')"
FAKE_PRS="$(pr_json CONFLICTING)" run_decide FAKE_NODE_JSON="$FORCE_NODE"
check 'circuit breaker budget exhausted: no rebuild, tripped' 'false true rebuild-budget-exhausted' "$(val rebuild) $(val tripped) $(val trip-json | jq -r '.reason')"

echo '# circuit breaker: holds when active blocker matches current main, resumes when main advances'
new_fixture no
ACTIVE_SAME="$(jq -cn --arg base "$MAIN_SHA" --arg head "$HEAD_SHA" '{issueNumber:888,trippedBaseSha:$base,trippedHeadSha:$head}')"
FAKE_PRS="$(pr_json MERGEABLE)" run_decide GATE_RC=0 FAKE_CI=success ACTIVE_BLOCKER_JSON="$ACTIVE_SAME"
check 'circuit breaker active blocker same base: held, no rebuild' 'false true hold-waiting-for-main' "$(val rebuild) $(val held) $(val circuit-action)"

new_fixture yes
OLD_BASE="$(git -C "$R" merge-base "$MAIN_SHA" "$HEAD_SHA")"
ACTIVE_OLD="$(jq -cn --arg base "$OLD_BASE" --arg head "$HEAD_SHA" '{issueNumber:888,trippedBaseSha:$base,trippedHeadSha:$head}')"
FAKE_PRS="$(pr_json MERGEABLE)" run_decide GATE_RC=0 FAKE_CI=success ACTIVE_BLOCKER_JSON="$ACTIVE_OLD"
check 'circuit breaker main advanced past blocker: resumes with rebuild=true' 'true ' "$(val rebuild) $(val tripped)"

echo '# circuit breaker: CONFLICTING after main advances with prior ejections rebuilds instead of falsely re-tripping'
new_fixture yes
OLD_BASE="$(git -C "$R" merge-base "$MAIN_SHA" "$HEAD_SHA")"
EJECT_CONFLICT_NODE="$(jq -cn --arg sha "$HEAD_SHA" '{data:{node:{isInMergeQueue:false,timelineItems:{nodes:[
  {__typename:"RemovedFromMergeQueueEvent",reason:"failed_checks",createdAt:"2026-12-17T01:00:00Z",beforeCommit:{oid:$sha}},
  {__typename:"RemovedFromMergeQueueEvent",reason:"failed_checks",createdAt:"2026-12-17T02:00:00Z",beforeCommit:{oid:$sha}}
]}}}}')"
FAKE_PRS="$(pr_json CONFLICTING)" run_decide FAKE_NODE_JSON="$EJECT_CONFLICT_NODE"
check 'circuit breaker conflicting behind main with 2 ejections: rebuilds instead of tripping' 'true ' "$(val rebuild) $(val tripped)"

ACTIVE_CONFLICT_OLD="$(jq -cn --arg base "$OLD_BASE" --arg head "$HEAD_SHA" '{issueNumber:888,trippedBaseSha:$base,trippedHeadSha:$head}')"
FAKE_PRS="$(pr_json CONFLICTING)" run_decide FAKE_NODE_JSON="$EJECT_CONFLICT_NODE" ACTIVE_BLOCKER_JSON="$ACTIVE_CONFLICT_OLD"
check 'circuit breaker conflicting after main advances past blocker: resumes with rebuild=true' 'true ' "$(val rebuild) $(val tripped)"

echo '# circuit breaker: enriches beforeCommitOid check runs and trips same-check-failure-threshold-reached below trip-after-ejections'
new_fixture no
SAME_CHECK_CFG="$TMP/same-check-pipeline.yaml"
cat >"$SAME_CHECK_CFG" <<'YAML'
version: 2
merge-queue:
  release-circuit-breaker:
    trip-after-ejections: 5
    trip-after-same-check-failures: 2
YAML
CHECK_FIXTURE="$SCRIPT_DIR/../../capabilities/merge-queue/fixtures/commit-4c46c12-check-runs.json"
PRELOAD_JS="$TMP/mock-check-runs.mjs"
cat >"$PRELOAD_JS" <<'EOF'
import { readFileSync } from "node:fs";
import process from "node:process";
const fixture = JSON.parse(readFileSync(process.env.CHECK_FIXTURE ?? "", "utf8"));
globalThis.fetch = async (input) => {
  const url = typeof input === "string" ? input : input.url;
  const headers = { "content-type": "application/json" };
  if (url.includes("/issues?")) {
    return new Response("[]", { status: 200, headers });
  }
  if (url.includes("/check-runs")) {
    return new Response(JSON.stringify(fixture), { status: 200, headers });
  }
  return new Response("{}", { status: 404, headers });
};
EOF
PRELOAD_URL="$(node -e 'process.stdout.write(require("node:url").pathToFileURL(process.argv[1]).href)' "$PRELOAD_JS")"
SAME_CHECK_NODE="$(jq -cn '{data:{node:{isInMergeQueue:false,timelineItems:{nodes:[
  {__typename:"RemovedFromMergeQueueEvent",reason:"failed_checks",createdAt:"2026-12-17T17:31:46Z",beforeCommit:{oid:"392afb0b5572a99f08994676857b7c978dc0cc30"}},
  {__typename:"RemovedFromMergeQueueEvent",reason:"failed_checks",createdAt:"2026-12-17T18:35:17Z",beforeCommit:{oid:"4c46c12fcc0afde795976b7305b1f520a7ae2d23"}}
]}}}}')"
FAKE_PRS="$(pr_json MERGEABLE)" run_decide \
  GATE_RC=0 \
  FAKE_CI=success \
  FAKE_NODE_JSON="$SAME_CHECK_NODE" \
  PIPELINE_CONFIG_FILE="$SAME_CHECK_CFG" \
  BLOCKER_READ_TOKEN=t \
  CHECK_FIXTURE="$CHECK_FIXTURE" \
  NODE_OPTIONS="--import $PRELOAD_URL"
check 'circuit breaker same-check failure: exit 0' 0 "$RC"
check 'circuit breaker same-check failure: tripped with same-check reason' 'false true same-check-failure-threshold-reached' "$(val rebuild) $(val tripped) $(val trip-json | jq -r '.reason')"
check 'circuit breaker same-check failure: prefers concrete check over CI Status' '["Verify Test Scope / Verify Test Scope (1)"]' "$(val trip-json | jq -c '.repeatedFailingChecks')"

echo '# circuit breaker: removals before latest HeadRefForcePushedEvent are excluded from current head'
new_fixture no
FORCE_THEN_ONE_NODE="$(jq -cn --arg sha "$HEAD_SHA" '{data:{node:{isInMergeQueue:false,timelineItems:{nodes:[
  {__typename:"RemovedFromMergeQueueEvent",reason:"failed_checks",createdAt:"2026-12-17T01:00:00Z",beforeCommit:{oid:"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"}},
  {__typename:"RemovedFromMergeQueueEvent",reason:"failed_checks",createdAt:"2026-12-17T02:00:00Z",beforeCommit:{oid:"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"}},
  {__typename:"HeadRefForcePushedEvent",afterCommit:{parents:{nodes:[{oid:"cccccccccccccccccccccccccccccccccccccccc"}]}}},
  {__typename:"RemovedFromMergeQueueEvent",reason:"failed_checks",createdAt:"2026-12-17T03:00:00Z",beforeCommit:{oid:$sha}}
]}}}}')"
FAKE_PRS="$(pr_json MERGEABLE)" run_decide GATE_RC=0 FAKE_CI=success FAKE_NODE_JSON="$FORCE_THEN_ONE_NODE"
check 'circuit breaker pre-force-push removals excluded: not tripped, enqueue' 'false  enqueue' "$(val rebuild) $(val tripped) $(val circuit-action)"

exit "$FAILED"
