#!/usr/bin/env bash
# test-scope: scripts/run-lint-repo-hygiene.sh scripts/run-lint-shell-hygiene.sh scripts/run-check-plugins-hygiene.sh scripts/run-check-skills-hygiene.sh .github/workflows/pr-require-checks.yml .github/actions/pr-require-checks/*/action.yml .github/workflows/_pr-run-checks.yml .github/workflows/actions.lock .github/scripts/lib/run-checks-gates.mjs automation.json
# The fixture gate rows hold literal `${{ steps.<id>.outcome }}` text, never shell expansions.
# shellcheck disable=SC2016
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh" || exit 2

WORKFLOW="$SELF_DIR/../.github/workflows/pr-require-checks.yml"
GATES="$SELF_DIR/check-affected-gates.txt"
RUNNER="$SELF_DIR/check-affected.sh"

run_checks_gates="$(node "$SELF_DIR/../.github/scripts/lib/run-checks-gates.mjs")" || exit 2

workflow_gates() {
  local wf="$1"
  local -a wfs=("$wf")
  if [[ "$wf" == "$WORKFLOW" ]]; then
    local wf_dir="${wf%/*}" child
    [[ -f "$wf_dir/_pr-run-checks.yml" ]] && wfs+=("$wf_dir/_pr-run-checks.yml")
    for child in "$wf_dir"/../actions/pr-require-checks/*/action.yml; do
      [[ -f "$child" ]] && wfs+=("$child")
    done
  fi
  {
    awk -v jobs='lint-repo lint-shell check-plugins check-skills' '
      BEGIN { n = split(jobs, a, " "); for (i = 1; i <= n; i++) want[a[i]] = 1 }
      FNR == 1 { injobs = 0; on = (FILENAME ~ /\/(lint-repo|lint-shell|check-plugins|check-skills)\/action\.yml$/) }
      /^[^ #]/ { if (FILENAME !~ /\/action\.yml$/) { injobs = ($0 ~ /^jobs:/); } next }
      injobs && /^  [A-Za-z0-9_-]+:[ \t]*$/ { name = $1; sub(/:$/, "", name); on = (name in want); next }
      on && /^ +[a-z0-9-]+=\$\{\{/ { g = $1; sub(/=.*/, "", g); print g }
      on && /^ +HYGIENE_OUTCOME_[A-Z0-9_]+:[ \t]*\$\{\{/ {
        g = $1; sub(/^HYGIENE_OUTCOME_/, "", g); sub(/:$/, "", g); gsub(/_/, "-", g); print tolower(g)
      }
    ' "${wfs[@]}"
    awk '
      FNR == 1 { injobs = 0; inrun = 0; inwith = 0 }
      /^[^ #]/ { injobs = ($0 ~ /^jobs:/); inrun = 0; inwith = 0; next }
      injobs && /^  pr-run-checks:[ \t]*$/ { inrun = 1; next }
      injobs && /^  [A-Za-z0-9_-]+:[ \t]*$/ { inrun = 0; inwith = 0; next }
      inrun && /^    with:[ \t]*$/ { inwith = 1; next }
      inrun && /^    [A-Za-z0-9_-]+:/ { inwith = 0; next }
      inwith && /^      [a-z0-9-]+: true[ \t]*$/ {
        k = $1; sub(/:$/, "", k)
        if (k == "check-jsonschema") { has_js = 1 } else { print k }
      }
      inwith && /^      check-jsonschema-builtin-schema: vendor\.dependabot[ \t]*$/ { has_dep = 1 }
      END { if (has_js && has_dep) print "dependabot-schema" }
    ' "${wfs[@]}"
    if grep -qF "ci-workflows/.github/workflows/run-checks.yml" "${wfs[@]}"; then
      printf '%s\n' "$run_checks_gates"
    fi
    local runner
    for runner in \
      run-lint-repo-hygiene.sh \
      run-lint-shell-hygiene.sh \
      run-check-plugins-hygiene.sh \
      run-check-skills-hygiene.sh; do
      if grep -qF "scripts/$runner" "${wfs[@]}"; then
        bash "$SELF_DIR/$runner" --list-gates
      fi
    done
  } | grep -vxE 'repo-hygiene|workflow-hygiene|shell-hygiene|plugins-hygiene|skills-hygiene' | LC_ALL=C sort -u
}

listed_gates() {
  awk '!/^[ \t]*(#|$)/ { print $1 }' "$1" | LC_ALL=C sort -u
}

unlisted() {
  LC_ALL=C comm -23 <(printf '%s\n' "$1") <(listed_gates "$2")
}

stale() {
  LC_ALL=C comm -13 <(printf '%s\n' "$1") <(listed_gates "$2")
}

tmp="$(mktemp -d)" || exit 2
trap 'rm -rf "$tmp"' EXIT

gates_in_workflow="$(workflow_gates "$WORKFLOW")"
if [[ -n "$gates_in_workflow" ]]; then
  ok "the hygiene jobs' gates are found in the workflow"
else
  bad "the hygiene jobs' gates are found in the workflow" "no <gate>=\${{ ... }} rows parsed from $WORKFLOW"
fi

missing="$(unlisted "$gates_in_workflow" "$GATES")"
if [[ -z "$missing" ]]; then
  ok "every hygiene gate is run by the runner or listed CI only"
else
  bad "every hygiene gate is run by the runner or listed CI only" "scripts/check-affected-gates.txt has no row for: ${missing//$'\n'/ }. Fix: add one for each, 'run' if check-affected.sh runs it, else 'ci-only' and where it comes from. Not a fix: turning the check off in automation.json."
fi

gone="$(stale "$gates_in_workflow" "$GATES")"
if [[ -z "$gone" ]]; then
  ok "no row names a gate the workflow stopped feeding"
else
  bad "no row names a gate the workflow stopped feeding" "scripts/check-affected-gates.txt has a row that no CI job feeds: ${gone//$'\n'/ }. Fix: remove the row, or turn the check on again if it was turned off by mistake. Not a fix: a new reason on the row."
fi

rows_ok=1
while read -r gate kind rest; do
  case "$kind" in
    run)
      check="${rest%% *}"
      if ! grep -q "^ *run_check $check " "$RUNNER"; then
        bad "row $gate names a check the runner has" "check-affected.sh has no run_check $check"
        rows_ok=0
      fi
      ;;
    ci-only)
      if [[ -z "$rest" ]]; then
        bad "row $gate gives a reason it is CI only" "no reason after ci-only"
        rows_ok=0
      fi
      ;;
    *)
      bad "row $gate is run or ci-only" "kind is '$kind'"
      rows_ok=0
      ;;
  esac
done < <(grep -v '^[[:space:]]*\(#\|$\)' "$GATES")
((rows_ok)) && ok "every row is a runner check or a CI-only gate with a reason"

default_gate="${run_checks_gates%%$'\n'*}"
grep -v "^$default_gate " "$GATES" >"$tmp/deleted-row.txt"
if unlisted "$gates_in_workflow" "$tmp/deleted-row.txt" | grep -xF "$default_gate" >/dev/null; then
  ok "a deleted row for a check that run-checks runs is reported"
else
  bad "a deleted row for a check that run-checks runs is reported" "$default_gate is not in: $(unlisted "$gates_in_workflow" "$tmp/deleted-row.txt")"
fi

cat >"$tmp/workflow.yml" <<'YAML'
name: fixture
on:
  pull_request:
jobs:
  lint-repo:
    steps:
      - name: Aggregate
        env:
          CHECK_RESULTS: |
            known-gate=${{ steps.known.outcome }}
            new-gate=${{ steps.new_gate.outcome }}
        run: scripts/aggregate-hygiene-results.sh
  test-bash:
    steps:
      - name: Aggregate
        env:
          CHECK_RESULTS: |
            other-job-gate=${{ steps.other.outcome }}
        run: true
YAML
printf '# gate kind detail\nknown-gate run markdown\nremoved-gate ci-only was removed\n' >"$tmp/gates.txt"
fixture_gates="$(workflow_gates "$tmp/workflow.yml")"
if [[ "$(unlisted "$fixture_gates" "$tmp/gates.txt")" == new-gate ]]; then
  ok "a gate added to a hygiene job without a row is reported"
else
  bad "a gate added to a hygiene job without a row is reported" "got: $(unlisted "$fixture_gates" "$tmp/gates.txt")"
fi
if [[ "$(stale "$fixture_gates" "$tmp/gates.txt")" == removed-gate ]]; then
  ok "a row for a gate the workflow dropped is reported"
else
  bad "a row for a gate the workflow dropped is reported" "got: $(stale "$fixture_gates" "$tmp/gates.txt")"
fi

test_harness::report
