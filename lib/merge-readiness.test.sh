#!/usr/bin/env bash
# test-scope: plugins/guardrails/hooks/merge-guard-fixtures.sh plugins/guardrails/hooks/guardrails-test-helpers.sh lib/merge-hold-labels.json lib/merge-guard-option.mjs lib/plugin-options.mjs plugins/guardrails/hooks/merge-guard.sh plugins/guardrails/.claude-plugin/plugin.json plugins/source-control/skills/pull-request/scripts/merge-readiness.sh plugins/guardrails/hooks/fixtures/check-runs-ci-status.json plugins/guardrails/hooks/fixtures/reviews-page1.json plugins/guardrails/hooks/fixtures/reviews-page2.json plugins/guardrails/hooks/fixtures/pr-verify-index-sha-artifacts.json plugins/guardrails/hooks/fixtures/pr-verify-fail-run-artifacts.json plugins/guardrails/hooks/fixtures/pr-verify-fail-run.json plugins/guardrails/hooks/fixtures/pr-require-checks-runs.json plugins/guardrails/hooks/fixtures/pr-require-checks-jobs.json .github/scripts/pr-merge/merge-holds.mjs .github/scripts/pr-merge/merge-holds/*.mjs .github/scripts/pr-merge/hold-path-classes.json .github/scripts/pr-merge/fixtures/status-api.json plugins/guardrails/hooks/fixtures/annotations-ci-status-held.json plugins/guardrails/hooks/fixtures/pull-open.json scripts/plugin-bundles.d/contracts.txt

set -uo pipefail

TEST_TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TEST_TMPDIR"' EXIT
LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
_MG_FIXTURES="$LIB_DIR/../plugins/guardrails/hooks/merge-guard-fixtures.sh"
if [[ -f "$LIB_DIR/../scripts/ensure-assembled-plugins.sh" ]] &&
  bash "$LIB_DIR/../scripts/ensure-assembled-plugins.sh" --should-use 2>/dev/null; then
  _MG_FIXTURES="$(bash "$LIB_DIR/../scripts/ensure-assembled-plugins.sh" --resolve plugins/guardrails/hooks/merge-guard-fixtures.sh)" || exit 2
fi
# shellcheck source=../plugins/guardrails/hooks/merge-guard-fixtures.sh source-path=SCRIPTDIR
source "$_MG_FIXTURES"
CLI="$LIB_DIR/merge-readiness.sh"

check() {
  OUT=$(env PATH="$BIN:$PATH" FAKE_GH_DIR="$FIX" "${ENVS[@]}" bash "$CLI" "$@" 2>&1)
  RC=$?
}
ENVS=()

assert_verdict() { assert_eq "$1" "$2" "$(head -n 1 <<<"$OUT")"; }
run_order() { grep -E '^def (at|order): ' "$LIB_DIR/$1" || echo "$1 defines no run order"; }
assert_eq "the policy orders check runs as the rollup rule does" "$(run_order check-rollup.jq)" "$(run_order merge-readiness-checks.jq)"

pr_json() {
  jq -n --argjson labels "${1:-[]}" '{state: "open", head: {sha: "abc123"}, base: {repo: {full_name: "acme/widgets"}},
    labels: ($labels | map({name: .}))}' >"$FIX/pr.json"
}

jq_in_place() {
  local file="$1"
  shift
  jq "$@" "$file" >"$file.next" && mv "$file.next" "$file"
}

scenario none none green green
check acme/widgets 42
assert_exit "clean PR -> READY" 0 "$RC"
assert_verdict "clean PR -> first line READY" READY

scenario none none green green
pr_json '["PR-Verify-Failed"]'
check acme/widgets 42
assert_exit "a hold label in another case -> held" 1 "$RC"
assert_verdict "hold label -> BLOCKED hold-label" "BLOCKED hold-label"
assert_contains "hold label -> named as GitHub shows it" "$OUT" "Hold labels: PR-Verify-Failed"

scenario none none green green
pr_json '["Security: Outside-Actor"]'
check acme/widgets 42
assert_verdict "outside-actor label in another case -> BLOCKED hold-label" "BLOCKED hold-label"

scenario none none green green
pr_json '["On Hold"]'
check acme/widgets 42
assert_exit "a label no binding lists -> READY" 0 "$RC"
printf 'tracker:\n  config:\n    merge_hold_labels:\n      - do-not-merge\n      - " on hold "\n' >"$FIX/contents_work-items.yaml"
check acme/widgets 42
assert_verdict "a label the tracker binding lists -> BLOCKED hold-label" "BLOCKED hold-label"
assert_contains "binding hold label -> named as GitHub shows it" "$OUT" "Hold labels: On Hold"
run "a label the tracker binding lists -> the guardrails hook refuses the merge" 'gh pr merge 42' 2
pr_json '["DO-NOT-MERGE"]'
check acme/widgets 42
assert_verdict "a binding still holds the built-in labels" "BLOCKED hold-label"
pr_json '[]'
list_key='tracker:\n  config:\n    merge_hold_labels:'
for shape in \
  "a scalar|$list_key on hold\n" \
  "a blank|$list_key \"\"\n" \
  "a mapping|$list_key\n      a: on hold\n" \
  "a mapping with number keys|$list_key\n      5: on hold\n" \
  "a list of mappings|$list_key\n      - a: on hold\n" \
  "a blank entry|$list_key\n      - on hold\n      - \"\"\n" \
  "an empty entry|$list_key\n      - on hold\n      -\n      - other\n" \
  "a whitespace entry|$list_key\n      - \" \"\n" \
  "a null entry|$list_key [null]\n" \
  "a quoted null entry|$list_key\n      - \" ~ \"\n" \
  "a control-character entry|$list_key\n      - \"on\\\\thold\"\n" \
  "a config that is a list|tracker:\n  config:\n    - on hold\n" \
  "a config that is a scalar|tracker:\n  config: on hold\n" \
  "a tracker that is a list|tracker:\n  - config:\n      merge_hold_labels: [on hold]\n" \
  "a tracker that is a scalar|tracker: on hold\n"; do
  printf '%b' "${shape#*|}" >"$FIX/contents_work-items.yaml"
  check acme/widgets 42
  assert_eq "${shape%%|*} for merge_hold_labels -> BLOCKED hold-label" "1 BLOCKED hold-label" "$RC $(head -n 1 <<<"$OUT")"
  assert_contains "${shape%%|*} for merge_hold_labels -> names the setting" "$OUT" "Correct tracker.config.merge_hold_labels in config/work-items.yaml"
done
run "a merge_hold_labels that is no list -> the guardrails hook refuses the merge" 'gh pr merge 42' 2
assert_contains "a merge_hold_labels that is no list -> the hook names the setting" "$ERR" "tracker.config.merge_hold_labels"
mkdir -p "$TEST_TMPDIR/crlf"
printf '#!/usr/bin/env bash\n%q "$@" | sed "s/\$/\\r/"\n' "$(command -v jq)" >"$TEST_TMPDIR/crlf/jq"
chmod +x "$TEST_TMPDIR/crlf/jq"
ENVS=(PATH="$TEST_TMPDIR/crlf:$BIN:$PATH")
check acme/widgets 42
ENVS=()
assert_verdict "a merge_hold_labels that is no list, read by a jq that writes CRLF -> BLOCKED hold-label" "BLOCKED hold-label"
for value in '' ' null' ' []' ' [7, true]' '\n      - other # why'; do
  printf '%b' "$list_key$value\n" >"$FIX/contents_work-items.yaml"
  check acme/widgets 42
  assert_exit "merge_hold_labels:${value//\\n/ } -> READY" 0 "$RC"
done
touch "$FIX/contents_binding_error"
check acme/widgets 42
assert_exit "an unreadable tracker binding -> UNCHECKED" 3 "$RC"
assert_contains "unreadable binding -> says which" "$OUT" "merge_hold_labels could not be read"
rm -f "$FIX/contents_binding_error"
printf 'tracker:\n  config: [\n' >"$FIX/contents_work-items.yaml"
check acme/widgets 42
assert_eq "a binding outside the YAML subset -> BLOCKED hold-label" "1 BLOCKED hold-label" "$RC $(head -n 1 <<<"$OUT")"
assert_contains "a binding outside the YAML subset -> names the line and the file" "$OUT" "line 2 of the tracker binding, config/work-items.yaml"
assert_contains "a binding outside the YAML subset -> says who merges the correction" "$OUT" "a person merges that one on GitHub"
printf '%b' "$list_key {a: on hold}\n" >"$FIX/contents_work-items.yaml"
pr_json '["do-not-merge"]'
run "a flow mapping for merge_hold_labels -> the guardrails hook refuses the merge" 'gh pr merge 42' 2
assert_contains "a flow mapping for merge_hold_labels -> the hook names the line" "$ERR" "line 3 of the tracker binding"
pr_json '[]'
mkdir -p "$TEST_TMPDIR/no-awk"
printf '#!/usr/bin/env bash\nexit 2\n' >"$TEST_TMPDIR/no-awk/awk"
chmod +x "$TEST_TMPDIR/no-awk/awk"
ENVS=(PATH="$TEST_TMPDIR/no-awk:$BIN:$PATH")
check acme/widgets 42
ENVS=()
assert_exit "a parser that does not run -> UNCHECKED" 3 "$RC"
rm -f "$FIX/contents_work-items.yaml"

scenario none requested green green
check acme/widgets 42
assert_exit "a changes-requested review -> held" 1 "$RC"
assert_contains "changes requested -> names the reviewer" "$OUT" "Changes requested by: bob"

scenario none requested-then-approved green green
check acme/widgets 42
assert_exit "changes requested, then approved -> READY" 0 "$RC"

for conclusion in timed_out cancelled action_required startup_failure stale failure; do
  scenario none none green green
  jq -n --arg c "$conclusion" '{total_count: 1, check_runs: [{id: 901, name: "build", app: {id: 1, slug: "ci"},
    status: "completed", conclusion: $c}]}' >"$FIX/checks.json"
  check acme/widgets 42
  assert_exit "a $conclusion check -> held" 1 "$RC"
  if [[ "$conclusion" == cancelled ]]; then
    assert_contains "cancelled -> named as cancelled" "$OUT" "a cancelled check holds until a run of it passes): build"
  else
    assert_contains "$conclusion -> named as failing" "$OUT" "Failing checks: build"
  fi
done

scenario none none green green
jq -n '{total_count: 1, check_runs: [{id: 901, name: "flaky-lint", app: {id: 1, slug: "ci"}, status: "completed", conclusion: "failure"}]}' >"$FIX/checks.json"
check acme/widgets 42
assert_exit "a failure no setting names -> held, never informational" 1 "$RC"
ENVS=(CLAUDE_PLUGIN_OPTION_MERGE_GUARD_IGNORED_CHECKS=ci:flaky-lint)
check acme/widgets 42
assert_exit "an inherited CLAUDE_PLUGIN_OPTION_ value is not the guardrails setting -> held" 1 "$RC"
ENVS=()

CFG="$TEST_TMPDIR/config"
SKILL_COPY="$CFG/plugins/cache/m/source-control/1.0.0/skills/pull-request/scripts"
mkdir -p "$SKILL_COPY"
SC_SCRIPTS="$LIB_DIR/../plugins/source-control/skills/pull-request/scripts"
if [[ -f "$LIB_DIR/../scripts/ensure-assembled-plugins.sh" ]] &&
  bash "$LIB_DIR/../scripts/ensure-assembled-plugins.sh" --should-use 2>/dev/null; then
  _SC_MR="$(bash "$LIB_DIR/../scripts/ensure-assembled-plugins.sh" --resolve plugins/source-control/skills/pull-request/scripts/merge-readiness.sh)" || exit 2
  SC_SCRIPTS="${_SC_MR%/merge-readiness.sh}"
fi
READINESS_PARTS=(merge-guard-option.mjs plugin-options.mjs merge-hold-labels.json yaml-subset.awk check-rollup.jq
  merge-readiness-checks.jq gh.sh gh-reads.sh merge-readiness-target.sh merge-readiness-threads.sh merge-readiness-binding.sh)
cp "$SC_SCRIPTS/merge-readiness.sh" "${READINESS_PARTS[@]/#/$SC_SCRIPTS/}" "$SKILL_COPY/"
guardrails_setting() {
  jq -n --arg v "$1" '{pluginConfigs: {"guardrails@m": {options: {merge_guard_ignored_checks: $v}}}}' >"$CFG/settings.json"
}
skill_check() {
  OUT=$(env PATH="$BIN:$PATH" FAKE_GH_DIR="$FIX" "$@" bash "$SKILL_COPY/merge-readiness.sh" acme/widgets 42 2>&1)
  RC=$?
}
guard_check() {
  run "$1" 'gh pr merge 42' "$2" CLAUDE_PLUGIN_OPTION_MERGE_GUARD_IGNORED_CHECKS="$(jq -r '.pluginConfigs["guardrails@m"].options.merge_guard_ignored_checks' "$CFG/settings.json")"
}
scenario none none green green
jq -n '{total_count: 1, check_runs: [{id: 901, name: "flaky-lint", app: {id: 1, slug: "ci"}, status: "completed", conclusion: "failure"}]}' >"$FIX/checks.json"
guardrails_setting "github-actions:Merge, ci:flaky-lint"
skill_check
assert_exit "custom guardrails setting names the failure -> the skill reads READY" 0 "$RC"
guard_check "custom guardrails setting names the failure -> the guard lets the merge run" 0
guardrails_setting "github-actions:Merge"
skill_check
assert_exit "custom guardrails setting without the failure -> the skill holds" 1 "$RC"
guard_check "custom guardrails setting without the failure -> the guard refuses" 2
rm -f "$CFG/settings.json"
skill_check
assert_exit "no guardrails setting -> the skill applies the default and holds" 1 "$RC"
echo '{"pluginConfigs": []}' >"$CFG/settings.json"
skill_check
assert_exit "an unreadable guardrails setting -> UNCHECKED" 3 "$RC"
assert_contains "unreadable setting -> says which" "$OUT" "merge_guard_ignored_checks setting could not be read"
assert_contains "unreadable setting -> prints option reader stderr" "$OUT" "settings.json"
guardrails_setting "github-actions:Merge, ci:flaky-lint"
skill_check TMPDIR="$TEST_TMPDIR/no-such-tmp"
assert_exit "unusable TMPDIR still reads custom guardrails setting -> READY" 0 "$RC"
scoped_pr() {
  scenario none none green green
  jq --arg repo "$1" --arg base "$2" \
    '.head.repo.full_name = $repo | .base.ref = $base | .base.repo.full_name = $repo' \
    "$HOOK_DIR/fixtures/pull-open.json" >"$FIX/pr.json"
  jq --arg n "${3:-flaky-lint}" \
    '.check_runs[0].name = $n | .check_runs[0].app.slug = "ci" | .check_runs[0].conclusion = "failure"' \
    "$HOOK_DIR/fixtures/check-runs-ci-status.json" >"$FIX/checks.json"
}
guardrails_setting "github-actions:Merge, ci:flaky-lint@acme/widgets:integration"
scoped_pr acme/widgets integration
skill_check
assert_exit "a scoped entry names the failure and this base -> the skill reads READY" 0 "$RC"
guard_check "a scoped entry names the failure and this base -> the guard lets the merge run" 0
scoped_pr acme/widgets main
skill_check
assert_exit "a scoped entry for another base -> the skill holds" 1 "$RC"
assert_contains "a scoped entry for another base -> the failure is named" "$OUT" "Failing checks: flaky-lint"
guard_check "a scoped entry for another base -> the guard refuses" 2
scoped_pr acme/gadgets integration
skill_check
assert_exit "a scoped entry for another repository, same base name -> the skill holds" 1 "$RC"
guard_check "a scoped entry for another repository, same base name -> the guard refuses" 2
guardrails_setting "ci:flaky-lint@Acme/Widgets:integration"
scoped_pr acme/widgets integration
skill_check
assert_exit "a scoped entry's repository compares without case, as GitHub's does -> READY" 0 "$RC"
guardrails_setting "ci:flaky-lint@acme/widgets:Integration"
skill_check
assert_exit "a scoped entry's base branch compares with case, as git's does -> held" 1 "$RC"
guardrails_setting "ci:flaky-lint@acme/widgets:release/v2@rc"
scoped_pr acme/widgets release/v2@rc
skill_check
assert_exit "a scoped entry whose base holds a slash and an @ -> READY" 0 "$RC"
guardrails_setting "ci:other@acme/widgets:integration"
scoped_pr acme/widgets integration
skill_check
assert_exit "a scoped entry for another check on this base -> held" 1 "$RC"
guardrails_setting "ci:test (node@20)"
scoped_pr acme/widgets integration "test (node@20)"
skill_check
assert_exit "an unscoped entry whose check name holds an @ -> still ignored everywhere" 0 "$RC"
guardrails_setting "ci:flaky-lint@acme/widgets:integration"
scoped_pr acme/widgets integration "flaky-lint@acme/widgets:integration"
skill_check
assert_exit "an entry is still matched whole, as an unscoped one is today" 0 "$RC"
guardrails_setting "github-actions:Merge, ci:flaky-lint"
assert_eq "the built-in default is the guardrails option's declared default" \
  "$(jq -r '.userConfig.merge_guard_ignored_checks.default' "$LIB_DIR/../plugins/guardrails/.claude-plugin/plugin.json")" \
  "$(grep -o 'MERGE_GUARD_IGNORED_CHECKS-[^}]*' "$LIB_DIR/merge-readiness.sh" | cut -d- -f2-)"

scenario none none pending green
check acme/widgets 42
assert_exit "a pending check, immediate merge -> held" 1 "$RC"
check acme/widgets 42 --auto
assert_exit "a pending check, --auto -> READY" 0 "$RC"

scenario unresolved none green green
check acme/widgets 42
assert_verdict "an unresolved thread -> BLOCKED not-ready" "BLOCKED not-ready"
assert_contains "the thread is listed" "$OUT" "src/app.py:12"

scenario unresolved none green green
touch "$FIX/graphql_refused"
check acme/widgets 42
assert_exit "GraphQL refused -> threads read from the cloud route, held" 1 "$RC"
assert_contains "cloud route -> the thread is listed" "$OUT" "src/app.py:12"

scenario none none green green
touch "$FIX/graphql_refused"
check acme/widgets 42
assert_exit "GraphQL refused, cloud route clean -> READY" 0 "$RC"

scenario none none green green
touch "$FIX/fail"
check acme/widgets 42
assert_exit "an unreadable PR -> UNCHECKED, which the skill holds on" 3 "$RC"
assert_contains "unreadable -> says so" "$OUT" "UNCHECKED:"

scenario none none green green
check acme/widgets 42 --head 0123456789abcdef0123456789abcdef01234567
assert_verdict "a moved head -> BLOCKED head-moved" "BLOCKED head-moved"

scenario none none green green
echo '{"state":"closed","head":{"sha":"abc123"},"base":{"repo":{"full_name":"acme/widgets"}}}' >"$FIX/pr.json"
check acme/widgets 42
assert_verdict "a closed PR -> BLOCKED closed" "BLOCKED closed"

check 'acme/widgets;x' 42
assert_exit "a repository that is not owner/repo -> usage" 2 "$RC"
check acme/widgets 42 --head HEAD
assert_exit "a head that is not a full sha -> usage" 2 "$RC"

pv_judged() {
  scenario "${2:-none}" "${3:-none}" green green
  echo '{"state":"open","head":{"sha":"abc123","ref":"feat/x","repo":{"full_name":"acme/widgets"}},"base":{"ref":"main","repo":{"full_name":"acme/widgets","default_branch":"main"}},"user":{"id":9,"login":"kyle","type":"User"},"labels":[]}' >"$FIX/pr.json"
  printf '{"data":{"repository":{"w":{"oid":"f00"},"c":{"text":"merge:\\n  verify-authors: any\\n"},"t":{"text":""}}}}\n' >"$FIX/graphql_scope.json"
  jq --arg finished "$1" '.check_runs[0].completed_at = $finished' "$HOOK_DIR/fixtures/check-runs-ci-status.json" >"$FIX/checks.json"
}
pv_judged 2099-01-01T00:00:00Z
check acme/widgets 42
assert_verdict "no pr-verify verdict inside the wait -> BLOCKED no-verify-pass" "BLOCKED no-verify-pass"
pv_judged 2026-01-01T00:00:00Z
check acme/widgets 42
assert_exit "no pr-verify verdict past the wait -> READY" 0 "$RC"
assert_contains "past the wait -> a notice says no verdict was read" "$OUT" "NOTICE: pr-verify has no verdict at abc123"
pv_judged 2026-01-01T00:00:00Z
jq '.check_runs += [.check_runs[0] | .id += 1 | .name = "integration" | .status = "in_progress" | .conclusion = null | .completed_at = null]
  | .total_count = 2 | .check_runs[0].completed_at = "2026-01-01T00:00:00Z"' \
  "$HOOK_DIR/fixtures/check-runs-ci-status.json" >"$FIX/checks.json"
check acme/widgets 42 --auto
assert_verdict "no verdict, a check still running, --auto -> the wait has not started, BLOCKED no-verify-pass" "BLOCKED no-verify-pass"
merge_holds() {
  node --input-type=module -e 'const value = (await import(process.argv[2]))[process.argv[3]];
    console.log(typeof value === "function" ? value(...process.argv.slice(4)) : [value].flat().join(" "));' merge-holds "$LIB_DIR/../.github/scripts/pr-merge/merge-holds.mjs" "$@"
}
HELD_CAP="$HOOK_DIR/fixtures/annotations-ci-status-held.json"
CI_ID="$(jq -r '.check_runs[0].id' "$HOOK_DIR/fixtures/check-runs-ci-status.json")"
MISSING="$(merge_holds verifyMissingLine 42 abc123)"
DNM="$(jq -r '.annotations[] | select(.message | startswith("check-contract: ")) | .message' "$HELD_CAP")"
ci_failed() { jq_in_place "$FIX/checks.json" '.check_runs[0].conclusion = "failure"'; }
held_notes() {
  jq -n --slurpfile cap "$HELD_CAP" '$cap[0].annotations
    | (map(select(.message | startswith("Process completed with exit code "))) | first) as $exit
    | map(select(.annotation_level != "failure")) + [$exit] + [$ARGS.positional[] as $line | $exit | .message = $line]' \
    --args "$@" >"$FIX/annotations_$CI_ID.json"
}
pv_held() {
  pv_judged "$1"
  ci_failed
  held_notes "${2-$MISSING}"
}
pv_held 2099-01-01T00:00:00Z
check acme/widgets 42
assert_verdict "CI Status failing only on its pr-verify hold for this head, inside the wait -> BLOCKED no-verify-pass" "BLOCKED no-verify-pass"
pv_status() {
  jq --arg s "$1" '.combined_status | .state = $s | .statuses += [.statuses[0] + {context: "pr-verify", state: $s}] | .total_count += 1' \
    "$LIB_DIR/../.github/scripts/pr-merge/fixtures/status-api.json" >"$FIX/status.json"
}
for state in $(merge_holds VERIFY_STATES); do
  pv_held 2099-01-01T00:00:00Z "$(merge_holds verifyNotPassedLine 42 abc123 "$state")"
  pv_status "$state"
  check acme/widgets 42
  if [[ "$state" == pending ]]; then
    assert_verdict "CI Status held on a pending pr-verify status, immediate merge -> BLOCKED not-ready, a pending check" "BLOCKED not-ready"
    assert_contains "a pending pr-verify status -> named as pending" "$OUT" "Pending checks (use --auto to merge once they pass): pr-verify"
    check acme/widgets 42 --auto
  fi
  assert_verdict "CI Status held on a pr-verify $state status, no verdict artifact, inside the wait -> BLOCKED no-verify-pass" "BLOCKED no-verify-pass"
done
for blocker in "unresolved none|src/app.py:12" "none requested|Changes requested by: bob"; do
  read -r threads reviews <<<"${blocker%|*}"
  pv_judged 2099-01-01T00:00:00Z "$threads" "$reviews"
  ci_failed
  held_notes "$MISSING"
  check acme/widgets 42
  assert_verdict "CI Status held on pr-verify beside threads '$threads' and reviews '$reviews' -> BLOCKED not-ready, never the verdict wait" "BLOCKED not-ready"
  assert_contains "the pr-verify hold hides no other blocker: '${blocker#*|}'" "$OUT" "${blocker#*|}"
done
pv_held 2099-01-01T00:00:00Z
jq_in_place "$FIX/checks.json" '.check_runs += [.check_runs[0] | .id += 1 | .name = "integration" | .status = "in_progress" | .conclusion = null | .completed_at = null] | .total_count = 2'
check acme/widgets 42
assert_verdict "CI Status held on pr-verify beside a running check, immediate merge -> BLOCKED not-ready" "BLOCKED not-ready"
assert_contains "the running check is named as pending" "$OUT" "Pending checks (use --auto to merge once they pass): integration"
EXIT_LINE="$(jq -r '[.annotations[].message | select(startswith("Process completed with exit code "))] | first' "$HELD_CAP")"
pv_held 2099-01-01T00:00:00Z
held_notes "$MISSING" "$EXIT_LINE"
check acme/widgets 42
assert_verdict "the pr-verify hold beside a second step's bare exit -> BLOCKED not-ready" "BLOCKED not-ready"
assert_contains "a second failed step -> CI Status is named as failing" "$OUT" "Failing checks: CI Status"
pv_held 2026-01-01T00:00:00Z
check acme/widgets 42
assert_verdict "CI Status held on pr-verify past the wait -> BLOCKED not-ready, a failing check" "BLOCKED not-ready"
assert_contains "past the wait -> CI Status is named as failing" "$OUT" "Failing checks: CI Status"
pv_judged 2099-01-01T00:00:00Z
ci_failed
jq .annotations "$HELD_CAP" >"$FIX/annotations_$CI_ID.json"
check acme/widgets 42
assert_verdict "CI Status failing on the captured do-not-merge and contract lines -> BLOCKED not-ready, never the verdict wait" "BLOCKED not-ready"
assert_contains "a real CI Status failure -> named as failing" "$OUT" "Failing checks: CI Status"
for line in "$(merge_holds verifyMissingLine 42 0123456789abcdef0123456789abcdef01234567)" "$(merge_holds verifyMissingLine 7 abc123)"; do
  pv_held 2099-01-01T00:00:00Z "$line"
  check acme/widgets 42
  assert_verdict "a pr-verify hold line for another head or pull request -> BLOCKED not-ready" "BLOCKED not-ready"
done
pv_judged 2099-01-01T00:00:00Z
ci_failed
held_notes "$MISSING" "$DNM"
check acme/widgets 42
assert_verdict "the pr-verify hold beside a second failure -> BLOCKED not-ready" "BLOCKED not-ready"
pv_judged 2099-01-01T00:00:00Z
ci_failed
check acme/widgets 42
assert_verdict "CI Status failing with unreadable annotations -> BLOCKED not-ready" "BLOCKED not-ready"
pv_held 2099-01-01T00:00:00Z
jq_in_place "$FIX/checks.json" '.check_runs += [.check_runs[0] | .id += 1 | .name = "build"] | .total_count = 2'
check acme/widgets 42
assert_verdict "CI Status held on pr-verify and another failing check -> BLOCKED not-ready, not the verdict wait" "BLOCKED not-ready"
pv_held 2099-01-01T00:00:00Z
jq_in_place "$FIX/graphql_scope.json" '.data.repository |= map_values(null)'
check acme/widgets 42
assert_verdict "CI Status held on pr-verify in a repository pr-verify does not run in -> BLOCKED not-ready" "BLOCKED not-ready"

CAP="$HOOK_DIR/fixtures"
REAL_REPO=melodic-software/claude-code-plugins
REAL_SHA="$(jq -r '.artifacts[0].name | ltrimstr("pr-verify-index-sha-")' "$CAP/pr-verify-index-sha-artifacts.json")"
REAL_FAIL="$(jq -r '[.artifacts[].name | select(test("^pr-verify-[0-9]+-[0-9a-f]{40}-fail"))] | first' "$CAP/pr-verify-fail-run-artifacts.json")"
REAL_PR="$(cut -d- -f3 <<<"$REAL_FAIL")"
FAIL_RUN="$(jq -r .id "$CAP/pr-verify-fail-run.json")"
FAIL_AT="$(jq -r .created_at "$CAP/pr-verify-fail-run.json")"
OTHER_SHA="$(jq -r .artifacts[0].workflow_run.head_sha "$CAP/pr-verify-index-sha-artifacts.json")"
REAL_PASS="${REAL_FAIL%-fail-*}-pass"
REAL_NOT_PASSED="$(merge_holds verifyNotPassedLine "$REAL_PR" "$REAL_SHA" failure)"
REAL_MISSING="$(merge_holds verifyMissingLine "$REAL_PR" "$REAL_SHA")"
OTHER_PR_FAIL="${REAL_FAIL/pr-verify-$REAL_PR-/pr-verify-7-}"
OTHER_HEAD_FAIL="${REAL_FAIL/$REAL_SHA/$OTHER_SHA}"
assert_eq "the captured head is a full SHA" 40 "${#REAL_SHA}"
assert_eq "the captured FAIL is #19599's" 19599 "$REAL_PR"
assert_eq "every verdict name the scenarios use matches the verdict grammar" ok "$(node --input-type=module -e '
  const NAME = /^pr-verify-[1-9][0-9]{0,9}-[0-9a-f]{40}-(?:pass|pass-notes|fail(?:-i[1-9][0-9]{0,9}(?:\.[1-9][0-9]{0,9}){0,9})?)(?:-[0-9a-f]{16})?$/;
  console.log(process.argv.slice(2).every((n) => n.length <= 194 && NAME.test(n)) ? "ok" : "refused");' \
  names "$REAL_FAIL" "$REAL_PASS" "$OTHER_PR_FAIL" "$OTHER_HEAD_FAIL")"
shifted() { jq -rn --arg t "$FAIL_AT" --argjson s "$1" '$t | fromdateiso8601 + $s | todate'; }
pv_real() {
  pv_judged "$1"
  jq_in_place "$FIX/pr.json" --arg sha "$REAL_SHA" --arg repo "$REAL_REPO" '.head.sha = $sha | .head.repo.full_name = $repo | .base.repo.full_name = $repo'
}
pv_fail() {
  cp "$CAP/pr-verify-index-sha-artifacts.json" "$FIX/artifacts.json"
  cp "$CAP/pr-verify-fail-run.json" "$FIX/run_$FAIL_RUN.json"
  jq --arg from "$REAL_FAIL" --arg to "${1-$REAL_FAIL}" \
    '.artifacts = [.artifacts[] | if .name == $from then (if $to == "" then empty else .name = $to end) else . end] | .total_count = (.artifacts | length)' \
    "$CAP/pr-verify-fail-run-artifacts.json" >"$FIX/run_artifacts_$FAIL_RUN.json"
}
pv_pass() {
  jq --argjson id "$1" --arg at "$(shifted "$2")" '.id = $id | .created_at = $at' "$CAP/pr-verify-fail-run.json" >"$FIX/run_$1.json"
  jq_in_place "$FIX/artifacts.json" --arg n "$REAL_PASS" --argjson id "$1" '.artifacts += [.artifacts[0] | .name = $n | .workflow_run.id = $id] | .total_count += 1'
}
VERIFY_FAIL_FIX="push a new head, then re-queue."
pv_real 2026-01-01T00:00:00Z
pv_fail
check "$REAL_REPO" "$REAL_PR"
assert_verdict "a FAIL at the head and no pass, past the wait -> BLOCKED verify-fail at once" "BLOCKED verify-fail"
assert_contains "FAIL at the head -> names the FAIL and its head" "$OUT" "pr-verify FAIL at its head $REAL_SHA"
assert_contains "FAIL at the head -> says how to clear it" "$OUT" "$VERIFY_FAIL_FIX"
pv_real 2099-01-01T00:00:00Z
pv_fail "$OTHER_PR_FAIL"
check "$REAL_REPO" "$REAL_PR"
assert_verdict "a FAIL at the head under another number, inside the wait -> BLOCKED verify-fail" "BLOCKED verify-fail"
pv_real 2026-01-01T00:00:00Z
pv_fail
pv_pass $((FAIL_RUN + 1)) 600
check "$REAL_REPO" "$REAL_PR"
assert_exit "a FAIL, then a PASS judged after it at the head -> READY" 0 "$RC"
assert_absent "a later PASS -> no no-verdict notice" "$OUT" "NOTICE"
pv_real 2026-01-01T00:00:00Z
pv_fail
pv_pass $((FAIL_RUN - 1)) -600
check "$REAL_REPO" "$REAL_PR"
assert_verdict "a PASS, then a FAIL judged after it at the head -> BLOCKED verify-fail" "BLOCKED verify-fail"
pv_real 2026-01-01T00:00:00Z
pv_fail ""
check "$REAL_REPO" "$REAL_PR"
assert_exit "an index whose run holds no FAIL (its upload failed) -> the no-verdict path, READY past the wait" 0 "$RC"
assert_contains "no FAIL uploaded -> the no-verdict notice" "$OUT" "NOTICE: pr-verify has no verdict at $REAL_SHA"
pv_real 2026-01-01T00:00:00Z
pv_fail "$OTHER_HEAD_FAIL"
check "$REAL_REPO" "$REAL_PR"
assert_exit "a FAIL at another head in an index run -> not this head's, READY past the wait" 0 "$RC"
pv_real 2026-01-01T00:00:00Z
pv_fail
jq_in_place "$FIX/run_$FAIL_RUN.json" '.path = ".github/workflows/other.yml"'
check "$REAL_REPO" "$REAL_PR"
assert_exit "a FAIL from a run that is not pr-verify -> ignored, READY past the wait" 0 "$RC"
pv_real 2026-01-01T00:00:00Z
pv_fail
ci_failed
held_notes "$REAL_NOT_PASSED"
check "$REAL_REPO" "$REAL_PR"
assert_verdict "CI Status held on a pr-verify failure with a FAIL at the head -> BLOCKED verify-fail" "BLOCKED verify-fail"
pv_trusted_review() {
  printf '{"data":{"repository":{"w":{"oid":"f00"},"c":{"text":"merge:\\n  verify-authors: any\\n%s"},"t":{"text":"{\\"actors\\":[{\\"id\\":5,\\"kind\\":\\"human\\"},{\\"id\\":6,\\"kind\\":\\"bot\\"}]}"}}}}\n' "${PV_LIFT-  verify-approval-lift: true\\n}" >"$FIX/graphql_scope.json"
  jq -n --arg s "$1" --argjson id "${2:-5}" --arg c "${3:-$REAL_SHA}" \
    '[{user: {login: "amy", id: $id, type: "User"}, state: $s, commit_id: $c, submitted_at: "2026-11-28T11:00:00Z"}]' >"$FIX/reviews.json"
}
pv_real 2026-01-01T00:00:00Z
pv_fail
pv_trusted_review APPROVED
check "$REAL_REPO" "$REAL_PR"
assert_exit "a FAIL at the head, approved at the head by a trusted person -> READY, as the merge queue lifts it" 0 "$RC"
assert_contains "approval lift -> a notice names who approved" "$OUT" "NOTICE: pr-verify failed $REAL_SHA; amy approved this head"
for lift in "" "  verify-approval-lift: false\\n"; do
  pv_real 2026-01-01T00:00:00Z
  pv_fail
  PV_LIFT="$lift" pv_trusted_review APPROVED
  check "$REAL_REPO" "$REAL_PR"
  assert_verdict "a FAIL at the head, approved by a trusted person, merge.verify-approval-lift '${lift}' -> BLOCKED verify-fail" "BLOCKED verify-fail"
  assert_contains "the approval lifts nothing while the switch is off -> says so" "$OUT" "amy approved this head from the trusted-actor list, which lifts nothing while merge.verify-approval-lift is off."
done
pv_real 2026-01-01T00:00:00Z
pv_fail
pv_trusted_review APPROVED 9
check "$REAL_REPO" "$REAL_PR"
assert_verdict "a FAIL at the head, approved by someone off the trusted list -> BLOCKED verify-fail" "BLOCKED verify-fail"
pv_real 2026-01-01T00:00:00Z
pv_fail
pv_trusted_review APPROVED 5 "$OTHER_SHA"
check "$REAL_REPO" "$REAL_PR"
assert_verdict "a FAIL at the head, a trusted approval of an older head -> BLOCKED verify-fail" "BLOCKED verify-fail"
pv_real 2026-01-01T00:00:00Z
pv_fail
touch "$FIX/artifacts_error"
check "$REAL_REPO" "$REAL_PR"
assert_exit "a failed FAIL-index read -> UNCHECKED" 3 "$RC"
pv_real 2099-01-01T00:00:00Z
pv_fail
ci_failed
held_notes "$REAL_NOT_PASSED"
touch "$FIX/artifacts_error"
check "$REAL_REPO" "$REAL_PR"
assert_verdict "CI Status held on pr-verify and a failed artifact read -> BLOCKED not-ready, never UNCHECKED" "BLOCKED not-ready"
assert_contains "a failed artifact read on the held path -> CI Status is named as failing" "$OUT" "Failing checks: CI Status"
RERUN_WAIT="CI Status still fails on its hold for a pr-verify pass at its head $REAL_SHA"
for at in 2099-01-01T00:00:00Z 2026-01-01T00:00:00Z; do
  pv_real "$at"
  pv_fail
  pv_pass $((FAIL_RUN + 1)) 600
  ci_failed
  held_notes "$REAL_MISSING"
  check "$REAL_REPO" "$REAL_PR"
  if [[ "$at" == 2099-* ]]; then
    assert_verdict "CI Status held on pr-verify after a PASS at the head, inside the wait -> BLOCKED no-verify-pass, CI Status's re-run" "BLOCKED no-verify-pass"
    assert_contains "a PASS awaiting CI Status's re-run -> says so" "$OUT" "$RERUN_WAIT"
    assert_contains "a PASS awaiting CI Status's re-run -> names the pass" "$OUT" "pr-verify passed $REAL_SHA; that re-runs CI Status"
  else
    assert_verdict "CI Status held on pr-verify after a PASS, past the wait -> BLOCKED not-ready" "BLOCKED not-ready"
    assert_contains "a PASS past the wait -> CI Status is named as failing" "$OUT" "Failing checks: CI Status"
  fi
done
pv_real 2099-01-01T00:00:00Z
pv_fail
pv_trusted_review APPROVED
ci_failed
held_notes "$REAL_NOT_PASSED"
check "$REAL_REPO" "$REAL_PR"
assert_verdict "CI Status held on a pr-verify FAIL a trusted approval lifted, inside the wait -> BLOCKED no-verify-pass" "BLOCKED no-verify-pass"
assert_contains "a lifted FAIL awaiting CI Status's re-run -> names who approved" "$OUT" "amy approved this head from the trusted-actor list, which lifts the FAIL; that re-runs CI Status"

EARLY_RUN="$(jq -r --arg at "$FAIL_AT" '[.workflow_runs[] | select(.created_at < $at) | .id] | first' "$CAP/pr-require-checks-runs.json")"
LATE_RUN="$(jq -r --arg at "$FAIL_AT" '[.workflow_runs[] | select(.created_at > $at) | .id] | first' "$CAP/pr-require-checks-runs.json")"
assert_eq "the captured checks run before the FAIL's run judged a ready pull request" success \
  "$(jq -r '.jobs[] | select(.name == "CI Status") | .conclusion' "$CAP/pr-require-checks-jobs.json")"
pv_checks() {
  cp "$CAP/pr-require-checks-runs.json" "$FIX/checks_runs.json"
  jq --arg c "$2" 'if $c == "skipped" then .jobs[].conclusion = $c else . end' \
    "$CAP/pr-require-checks-jobs.json" >"$FIX/run_jobs_$1.json"
}
pv_real 2026-01-01T00:00:00Z
pv_fail
pv_checks "$EARLY_RUN" success
check "$REAL_REPO" "$REAL_PR"
assert_verdict "the captured FAIL judged a ready PR's checks run -> BLOCKED verify-fail" "BLOCKED verify-fail"
pv_real 2026-01-01T00:00:00Z
pv_fail
pv_checks "$EARLY_RUN" skipped
check "$REAL_REPO" "$REAL_PR"
assert_exit "a FAIL that judged only a draft's checks run -> no FAIL, READY past the wait" 0 "$RC"
assert_contains "draft-judged FAIL -> the no-verdict notice" "$OUT" "NOTICE: pr-verify has no verdict at $REAL_SHA"
assert_absent "draft-judged FAIL -> the run after the verifier run is not read" "$(cat "$FIX/calls")" "actions/runs/$LATE_RUN/jobs"
pv_real 2099-01-01T00:00:00Z
pv_fail
pv_checks "$EARLY_RUN" skipped
check "$REAL_REPO" "$REAL_PR"
assert_verdict "a draft-judged FAIL inside the wait -> BLOCKED no-verify-pass" "BLOCKED no-verify-pass"
pv_real 2026-01-01T00:00:00Z
pv_fail
pv_checks "$EARLY_RUN" skipped
jq_in_place "$FIX/checks_runs.json" '.total_count += 1'
check "$REAL_REPO" "$REAL_PR"
assert_verdict "a checks-run list cut short -> the FAIL counts" "BLOCKED verify-fail"
pv_real 2026-01-01T00:00:00Z
pv_fail
pv_checks "$EARLY_RUN" skipped
jq_in_place "$FIX/checks_runs.json" --arg at "$(shifted 3600)" '.workflow_runs[].created_at = $at'
check "$REAL_REPO" "$REAL_PR"
assert_verdict "no checks run created before the verifier run -> the FAIL counts" "BLOCKED verify-fail"
pv_real 2026-01-01T00:00:00Z
pv_fail
pv_checks "$EARLY_RUN" skipped
pv_checks "$LATE_RUN" success
jq --arg id "$LATE_RUN" --arg at "$(shifted -60)" '(.workflow_runs[] | select(.id == ($id | tonumber)) | .created_at) = $at' \
  "$CAP/pr-require-checks-runs.json" >"$FIX/checks_runs.json"
check "$REAL_REPO" "$REAL_PR"
assert_verdict "one draft and one ready checks run before the verifier run -> the FAIL counts" "BLOCKED verify-fail"
pv_real 2026-01-01T00:00:00Z
pv_fail
pv_checks "$EARLY_RUN" success
jq_in_place "$FIX/run_jobs_$EARLY_RUN.json" '(.jobs[] | select(.name == "CI Status") | .conclusion) = "skipped"'
check "$REAL_REPO" "$REAL_PR"
assert_verdict "a cancelled checks run that skipped only CI Status -> the FAIL counts" "BLOCKED verify-fail"
pv_real 2026-01-01T00:00:00Z
pv_fail
pv_checks "$EARLY_RUN" skipped
rm "$FIX/run_jobs_$EARLY_RUN.json"
check "$REAL_REPO" "$REAL_PR"
assert_verdict "a checks run's jobs that do not read -> the FAIL counts" "BLOCKED verify-fail"

PAGED="$TEST_TMPDIR/per-page-4"
mkdir -p "$PAGED"
cp "${READINESS_PARTS[@]/#/$SC_SCRIPTS/}" "$PAGED/"
sed 's/^MG_PER_PAGE=100$/MG_PER_PAGE=4/' "$CLI" >"$PAGED/merge-readiness.sh"
assert_eq "the 4-per-page copy rewrote the page size" 1 "$(grep -c '^MG_PER_PAGE=4$' "$PAGED/merge-readiness.sh")"
CLI_REAL="$CLI"
CLI="$PAGED/merge-readiness.sh"
scenario none none green green
cp "$CAP/reviews-page1.json" "$FIX/reviews.json"
jq '.[-1].state = "CHANGES_REQUESTED"' "$CAP/reviews-page2.json" >"$FIX/reviews_page2.json"
check acme/widgets 42
assert_exit "a change request on the second page of reviews -> held" 1 "$RC"
assert_contains "second page -> names the reviewer" "$OUT" "Changes requested by: kyle-sexton"
rm "$FIX/reviews_page2.json"
check acme/widgets 42
assert_exit "a review list longer than the page cap -> UNCHECKED, which the skill holds on" 3 "$RC"
assert_contains "past the cap -> says why" "$OUT" "more than 80 items at repos/acme/widgets/pulls/42/reviews"
CLI="$CLI_REAL"

LIVE_OUT=$(bash -c 'source "$1"
  _mg_api_pages() { MG_RATE_LIMITED=1 MG_ERR="GitHub rate limit, retry after the cool-down: x"; return 75; }
  MG_RATE_LIMITED=0 MG_ERR="earlier" MG_REPO=acme/widgets _mg_sha=abc123
  _mg_checks_raw='\''[{"status":"completed","conclusion":"cancelled","app":{"slug":"github-actions"},"details_url":"https://github.com/acme/widgets/actions/runs/7/job/1"}]'\''
  _mg_live_runs
  echo "$MG_RATE_LIMITED|$MG_ERR|$_mg_live"' _ "$CLI")
assert_eq "a rate-limited optional runs read -> leaves no rate-limit mark or error" "0|earlier|[]" "$LIVE_OUT"

BG_OUT=$(bash -c 'trap '\''echo "prior trap: $?"'\'' EXIT
  source "$1"
  _mg_spawn slow sleep 30
  _mg_spawn quick true
  echo "dir: $_mg_bg_dir"
  echo "pid: $_mg_pid_slow"
  exit 3' _ "$CLI")
BG_RC=$?
BG_DIR="$(sed -n 's/^dir: //p' <<<"$BG_OUT")"
BG_PID="$(sed -n 's/^pid: //p' <<<"$BG_OUT")"
assert_exit "under an existing EXIT trap -> the exit status is kept" 3 "$BG_RC"
assert_contains "under an existing EXIT trap -> that trap still runs, with the exit status" "$BG_OUT" "prior trap: 3"
assert_eq "background reads -> their directory is removed at exit" "gone" "$([[ -n "$BG_DIR" && ! -e "$BG_DIR" ]] && echo gone || echo "left: $BG_DIR")"
assert_eq "an unjoined background read -> killed at exit" "gone" "$(kill -0 "$BG_PID" 2>/dev/null && echo running || echo gone)"

SEAM_STATE="$TEST_TMPDIR/seam-state"
REC="$TEST_TMPDIR/rec"
mkdir -p "$REC"
printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" >>"%s/args"\nexec "%s/gh" "$@"\n' "$REC" "$BIN" >"$REC/gh"
chmod +x "$REC/gh"
ENVS=(RUNNER_TEMP= XDG_STATE_HOME="$SEAM_STATE" PATH="$REC:$BIN:$PATH")
scenario none none green green
check acme/widgets 42
assert_exit "outside CI -> the reads still give READY" 0 "$RC"
assert_contains "outside CI -> each read goes through gh-reads, which adds -i" "$(cat "$REC/args")" "api -i repos/acme/widgets/pulls/42"
assert_contains "outside CI -> the call log names merge-readiness" "$(cut -f2 "$SEAM_STATE/source-control/gh-calls.v1.log")" merge-readiness

for p in core graphql search code_search; do printf '%s test\n' "$(($(date -u +%s) + 600))" >"$SEAM_STATE/source-control/cooldown-$p"; done
: >"$REC/args"
scenario none none green green
check acme/widgets 42
assert_exit "a live cool-down -> UNCHECKED, never READY" 3 "$RC"
assert_contains "a live cool-down -> reads as a rate limit to retry later" "$OUT" "GitHub rate limit, retry after the cool-down"
assert_eq "a live cool-down -> gh is not called" "" "$(cat "$REC/args")"
ENVS=()

scenario none none green green
touch "$FIX/contents_legacy_only"
printf 'tracker:\n  config:\n    merge_hold_labels:\n      - release-freeze\n' >"$FIX/contents_work-items.yaml"
jq '.labels += [{"name":"release-freeze"}]' "$FIX/pr.json" >"$FIX/pr.tmp" && mv "$FIX/pr.tmp" "$FIX/pr.json"
check acme/widgets 42
assert_exit "legacy docs/conventions/work-items.yaml hold label -> BLOCKED" 1 "$RC"
assert_contains "legacy docs/conventions/work-items.yaml -> BLOCKED hold-label" "$OUT" "BLOCKED hold-label"
printf 'tracker:\n  config:\n    merge_hold_labels: [unclosed\n' >"$FIX/contents_work-items.yaml"
check acme/widgets 42
assert_exit "legacy docs/conventions/work-items.yaml parse error -> BLOCKED" 1 "$RC"
assert_contains "legacy parse error names docs/conventions/work-items.yaml" "$OUT" "docs/conventions/work-items.yaml"
rm -f "$FIX/contents_legacy_only" "$FIX/contents_work-items.yaml"

echo
# shellcheck disable=SC2154 # false-positive: PASS and FAIL are the guardrails test helpers' counters
echo "merge-readiness: $PASS passed, $FAIL failed"
((FAIL == 0))
