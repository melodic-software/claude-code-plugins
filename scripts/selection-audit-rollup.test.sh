#!/usr/bin/env bash
# test-scope: scripts/selection-audit-ci.sh scripts/selection-audit-rollup.sh scripts/selection-audit.sh scripts/fixtures/selection-audit-rollup-issues.json
set -uo pipefail
unset RUNNER_TEMP

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CI_SCRIPT="$SELF_DIR/selection-audit-ci.sh"
ROLLUP_SCRIPT="$SELF_DIR/selection-audit-rollup.sh"
ISSUES_FIXTURE="$SELF_DIR/fixtures/selection-audit-rollup-issues.json"
# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh"

TMP_ROOT="$(mktemp -d)"
trap 'rm -rf "$TMP_ROOT"' EXIT

# Produce real trace artifacts via selection-audit-ci.sh backed by a deterministic audit producer.
cat >"$TMP_ROOT/stub-audit.sh" <<'EOF'
#!/usr/bin/env bash
out=""
while (($# > 0)); do
  case "$1" in
    --out) out="$2" && shift 2 ;;
    *) shift ;;
  esac
done
mkdir -p "$out"
printf '%s' "${STUB_SUITES:-}" >"$out/suites.tsv"
printf '%s' "${STUB_VERDICTS:-}" >"$out/verdicts.tsv"
printf '%s' "${STUB_GAPS:-}" >"$out/gaps.tsv"
exit "${STUB_RC:-0}"
EOF
chmod +x "$TMP_ROOT/stub-audit.sh"

run_ci_producer() {
  local dir="$1" shard="$2" run_id="$3" rc_mode="$4" suites_tsv="$5" verdicts_tsv="$6" gaps_tsv="$7" suites_input="${8:-}"
  RUNNER_TEMP="$dir" GITHUB_OUTPUT="$dir/gh.out" \
    GITHUB_REPOSITORY="o/r" GITHUB_RUN_ID="$run_id" SHARD_INPUT="$shard" SUITES_INPUT="$suites_input" \
    SELECTION_AUDIT_BIN="$TMP_ROOT/stub-audit.sh" \
    STUB_RC="$rc_mode" STUB_SUITES="$suites_tsv" STUB_VERDICTS="$verdicts_tsv" STUB_GAPS="$gaps_tsv" \
    bash "$CI_SCRIPT"
}

mkdir -p "$TMP_ROOT/ci-clean" "$TMP_ROOT/ci-gaps" "$TMP_ROOT/ci-err" "$TMP_ROOT/ci-explicit"

out="$(run_ci_producer "$TMP_ROOT/ci-clean" "1/7" "101" 0 $'suites/a.test.sh\t0\t1\t1\n' $'data/ok.json\tselects 1 other suite(s)\n' "" 2>&1)"
rc=$?
if [[ "$rc" -eq 0 ]] && grep -qx 'outcome=clean' "$TMP_ROOT/ci-clean/gh.out" &&
  grep -qx 'gaps-count=0' "$TMP_ROOT/ci-clean/gh.out" && grep -qx 'explicit-suites=false' "$TMP_ROOT/ci-clean/gh.out" &&
  [[ "$(jq -r '.shard' "$TMP_ROOT/ci-clean/selection-audit/meta.json")" == "1/7" ]]; then
  ok "ci: clean run exits 0 and writes meta.json + outputs"
else
  fail "ci clean: rc=$rc out=$out outputs=$(cat "$TMP_ROOT/ci-clean/gh.out" 2>/dev/null)"
fi

gaps_two=$'suites/a.test.sh\tdata/x.json\tselects 3 other suite(s)\nsuites/a.test.sh\tdata/y.json\tselects no suite\n'
out="$(run_ci_producer "$TMP_ROOT/ci-gaps" "2/7" "102" 1 $'suites/a.test.sh\t0\t1\t2\n' $'data/x.json\tselects 3 other suite(s)\ndata/y.json\tselects no suite\n' "$gaps_two" 2>&1)"
rc=$?
if [[ "$rc" -eq 0 ]] && grep -qx 'outcome=gaps' "$TMP_ROOT/ci-gaps/gh.out" &&
  grep -qx 'gaps-count=2' "$TMP_ROOT/ci-gaps/gh.out" &&
  [[ "$out" == *"::warning file=suites/a.test.sh,title=Test-selection gap::suites/a.test.sh reads 2 file(s)"* ]]; then
  ok "ci: gaps-only run exits 0 with warning annotation and gaps-count=2"
else
  fail "ci gaps: rc=$rc out=$out outputs=$(cat "$TMP_ROOT/ci-gaps/gh.out" 2>/dev/null)"
fi

out="$(run_ci_producer "$TMP_ROOT/ci-err" "3/7" "103" 2 $'suites/a.test.sh\t0\t1\t1\n' $'data/broken.json\tnot checked: selector exit 3\n' "" 2>&1)"
rc=$?
if [[ "$rc" -eq 2 ]] && grep -qx 'outcome=error' "$TMP_ROOT/ci-err/gh.out" &&
  [[ "$out" == *"::error title=Selection audit trace error::"* ]]; then
  ok "ci: trace error exits 2 with error annotation"
else
  fail "ci error: rc=$rc out=$out"
fi

out="$(run_ci_producer "$TMP_ROOT/ci-explicit" "" "104" 0 $'suites/a.test.sh\t0\t1\t0\n' "" "" "suites/a.test.sh" 2>&1)"
rc=$?
if [[ "$rc" -eq 0 ]] && grep -qx 'explicit-suites=true' "$TMP_ROOT/ci-explicit/gh.out" &&
  grep -qx 'shard=0/1' "$TMP_ROOT/ci-explicit/gh.out"; then
  ok "ci: explicit SUITES_INPUT sets explicit-suites=true and shard=0/1"
else
  fail "ci explicit: rc=$rc outputs=$(cat "$TMP_ROOT/ci-explicit/gh.out" 2>/dev/null)"
fi

# Stub gh grounded in the captured GitHub REST API issues response fixture.
mkdir -p "$TMP_ROOT/bin"
cat >"$TMP_ROOT/bin/gh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
state_dir="${STUB_GH_DIR:?}"
fixture="${STUB_GH_FIXTURE:?}"
log_file="$state_dir/calls.log"
printf '%s\n' "$*" >>"$log_file"

method="GET"
path=""
body=""
state_arg=""
state_reason=""
jq_expr=""
while (($# > 0)); do
  case "$1" in
    api) shift ;;
    --paginate) shift ;;
    -X) method="$2" && shift 2 ;;
    -H) shift 2 ;;
    --input) cat >/dev/null && shift 2 ;;
    --jq) jq_expr="$2" && shift 2 ;;
    -f)
      kv="$2"
      shift 2
      case "$kv" in
        body=*) body="${kv#body=}" ;;
        state=*) state_arg="${kv#state=}" ;;
        state_reason=*) state_reason="${kv#state_reason=}" ;;
      esac
      ;;
    *)
      [[ -z "$path" ]] && path="$1"
      shift
      ;;
  esac
done

case "$method:$path" in
  GET:repos/*/issues\?*)
    if [[ -f "$state_dir/issue.json" ]]; then
      resp="$(jq -s '.[0] + [.[1]]' "$fixture" "$state_dir/issue.json")"
    else
      resp="$(cat "$fixture")"
    fi
    if [[ -n "$jq_expr" ]]; then
      jq -r "$jq_expr" <<<"$resp"
    else
      printf '%s\n' "$resp"
    fi
    ;;
  GET:repos/*/issues/[0-9]*)
    if [[ -n "$jq_expr" ]]; then
      jq -r "$jq_expr" "$state_dir/issue.json"
    else
      cat "$state_dir/issue.json"
    fi
    ;;
  POST:repos/*/issues)
    jq --arg body "$body" '.[0] | .number = 99 | .state = "open" | .state_reason = null | .body = $body | del(.pull_request)' "$fixture" >"$state_dir/issue.json"
    if [[ -n "$jq_expr" ]]; then
      jq -r "$jq_expr" "$state_dir/issue.json"
    else
      cat "$state_dir/issue.json"
    fi
    ;;
  POST:repos/*/issues/*/issue-field-values)
    echo '[{"issue_field_id":48484079}]'
    ;;
  POST:repos/*/issues/*/comments)
    printf '%s\n' "$body" >"$state_dir/last-comment.txt"
    echo '{}'
    ;;
  PATCH:repos/*/issues/*)
    jq \
      --arg body "$body" \
      --arg st "$state_arg" \
      --arg sr "$state_reason" '
      (if $body != "" then .body = $body else . end)
      | (if $st != "" then .state = $st else . end)
      | (if $sr != "" then .state_reason = $sr else . end)
    ' "$state_dir/issue.json" >"$state_dir/issue.json.tmp"
    mv "$state_dir/issue.json.tmp" "$state_dir/issue.json"
    cat "$state_dir/issue.json"
    ;;
  *)
    echo "unexpected gh call: $method $path" >&2
    exit 1
    ;;
esac
EOF
chmod +x "$TMP_ROOT/bin/gh"

GH_STATE="$TMP_ROOT/gh-state"
mkdir -p "$GH_STATE" "$TMP_ROOT/r1" "$TMP_ROOT/r2" "$TMP_ROOT/r3" "$TMP_ROOT/r4" "$TMP_ROOT/r5" "$TMP_ROOT/r6" "$TMP_ROOT/r7" "$TMP_ROOT/r8" "$TMP_ROOT/r9"

run_rollup() {
  local audit_dir="$1" cap="${2:-60000}"
  PATH="$TMP_ROOT/bin:$PATH" STUB_GH_DIR="$GH_STATE" STUB_GH_FIXTURE="$ISSUES_FIXTURE" \
    GITHUB_REPOSITORY="o/r" GITHUB_STEP_SUMMARY="$TMP_ROOT/rollup-sum.md" \
    SELECTION_AUDIT_ROLLUP_CAP="$cap" bash "$ROLLUP_SCRIPT" "$audit_dir" 2>&1
}

# 1. Open rollup from real selection-audit-ci.sh output (shard 1/7).
run_ci_producer "$TMP_ROOT/r1" "1/7" "201" 1 $'suites/s1.test.sh\t0\t1\t1\n' $'files/f1.json\tselects 2 other suite(s)\n' $'suites/s1.test.sh\tfiles/f1.json\tselects 2 other suite(s)\n' >/dev/null
out="$(run_rollup "$TMP_ROOT/r1/selection-audit")"
rc=$?
body1="$(jq -r '.body' "$GH_STATE/issue.json")"
if [[ "$rc" -eq 0 && "$out" == *"Opened selection-audit rollup #99 (1 gap(s) across 1 suite(s))"* ]] &&
  grep -q 'issue-field-values' "$GH_STATE/calls.log" &&
  [[ "$body1" == *'suites/s1.test.sh'* && "$body1" == *'files/f1.json'* ]]; then
  ok "rollup: opens Task issue with Work status needs-triage against captured GitHub API fixture"
else
  fail "rollup open: rc=$rc out=$out"
fi

# 2. Second shard merges alongside first suite without clobbering it.
run_ci_producer "$TMP_ROOT/r2" "2/7" "202" 1 $'suites/s2.test.sh\t0\t1\t1\n' $'files/f2.json\tselects no suite\n' $'suites/s2.test.sh\tfiles/f2.json\tselects no suite\n' >/dev/null
out="$(run_rollup "$TMP_ROOT/r2/selection-audit")"
rc=$?
body2="$(jq -r '.body' "$GH_STATE/issue.json")"
if [[ "$rc" -eq 0 && "$out" == *"Updated selection-audit rollup #99 (2 gap(s) across 2 suite(s))"* ]] &&
  [[ "$body2" == *'suites/s1.test.sh'* && "$body2" == *'suites/s2.test.sh'* ]]; then
  ok "rollup: second shard merges alongside first suite without clobbering it"
else
  fail "rollup merge: rc=$rc out=$out"
fi

# 3. Budget exhaustion (not-traced suite + not-checked file) preserves prior gaps and does not close.
run_ci_producer "$TMP_ROOT/r3" "1/7" "203" 0 $'suites/s1.test.sh\tnot-traced\t0\t0\nsuites/s2.test.sh\t0\t1\t1\n' $'files/f2.json\tnot checked: audit budget spent\n' "" >/dev/null
out="$(run_rollup "$TMP_ROOT/r3/selection-audit")"
rc=$?
body3="$(jq -r '.body' "$GH_STATE/issue.json")"
if [[ "$rc" -eq 0 && "$(jq -r '.state' "$GH_STATE/issue.json")" == "open" ]] &&
  [[ "$body3" == *'suites/s1.test.sh'* && "$body3" == *'suites/s2.test.sh'* ]]; then
  ok "rollup: budget-exhausted run (not-traced and not-checked) preserves prior gaps"
else
  fail "rollup budget preserve: rc=$rc out=$out body=$body3"
fi

# 4. Clean shard 1/7 clears s1 while keeping s2 open.
run_ci_producer "$TMP_ROOT/r4" "1/7" "204" 0 $'suites/s1.test.sh\t0\t1\t1\n' $'files/f1.json\tselects 2 other suite(s)\n' "" >/dev/null
out="$(run_rollup "$TMP_ROOT/r4/selection-audit")"
rc=$?
body4="$(jq -r '.body' "$GH_STATE/issue.json")"
if [[ "$rc" -eq 0 && "$(jq -r '.state' "$GH_STATE/issue.json")" == "open" ]] &&
  [[ "$body4" != *'suites/s1.test.sh'* && "$body4" == *'suites/s2.test.sh'* ]]; then
  ok "rollup: clean shard removes only verified-clean suites while keeping other suites open"
else
  fail "rollup partial clear: rc=$rc out=$out"
fi

# 5. Clean shard 2/7 persists empty state and closes rollup as completed.
run_ci_producer "$TMP_ROOT/r5" "2/7" "205" 0 $'suites/s2.test.sh\t0\t1\t1\n' $'files/f2.json\tselects 1 other suite(s)\n' "" >/dev/null
out="$(run_rollup "$TMP_ROOT/r5/selection-audit")"
rc=$?
body5="$(jq -r '.body' "$GH_STATE/issue.json")"
if [[ "$rc" -eq 0 && "$(jq -r '.state' "$GH_STATE/issue.json")" == "closed" ]] &&
  [[ "$(jq -r '.state_reason' "$GH_STATE/issue.json")" == "completed" ]] &&
  [[ "$body5" == *'<!-- selection-audit-state {"suites":{},"overflow":false} -->'* ]]; then
  ok "rollup: persists empty state when closing completed rollup"
else
  fail "rollup close: rc=$rc out=$out body=$body5"
fi

# 6. Reopening with only s1 does NOT resurrect previously cleared s2.
out="$(run_rollup "$TMP_ROOT/r1/selection-audit")"
rc=$?
body6="$(jq -r '.body' "$GH_STATE/issue.json")"
if [[ "$rc" -eq 0 && "$(jq -r '.state' "$GH_STATE/issue.json")" == "open" ]] &&
  [[ "$out" == *"Reopened selection-audit rollup #99 (1 gap(s) across 1 suite(s))"* ]] &&
  [[ "$body6" == *'suites/s1.test.sh'* && "$body6" != *'suites/s2.test.sh'* ]]; then
  ok "rollup: reopening after close reports only new findings without resurrecting cleared suites"
else
  fail "rollup reopen: rc=$rc out=$out body=$body6"
fi

# 7. Full-corpus 0/1 findings survive a subsequent 1/7 run that only rechecks s1.
run_ci_producer "$TMP_ROOT/r6" "0/1" "206" 1 $'suites/s1.test.sh\t0\t1\t1\nsuites/s2.test.sh\t0\t1\t1\n' $'files/f1.json\tselects no suite\nfiles/f2.json\tselects no suite\n' $'suites/s1.test.sh\tfiles/f1.json\tselects no suite\nsuites/s2.test.sh\tfiles/f2.json\tselects no suite\n' >/dev/null
run_rollup "$TMP_ROOT/r6/selection-audit" >/dev/null
out="$(run_rollup "$TMP_ROOT/r4/selection-audit")"
rc=$?
body7="$(jq -r '.body' "$GH_STATE/issue.json")"
if [[ "$rc" -eq 0 && "$(jq -r '.state' "$GH_STATE/issue.json")" == "open" ]] &&
  [[ "$body7" != *'suites/s1.test.sh'* && "$body7" == *'suites/s2.test.sh'* ]]; then
  ok "rollup: full-corpus 0/1 findings stay tracked until their own suites are rechecked clean"
else
  fail "rollup full-corpus retain: rc=$rc out=$out body=$body7"
fi

# 8. Display truncation preserves full tracked state independently; overflow pauses auto-close until clean 0/1.
run_ci_producer "$TMP_ROOT/r7" "0/1" "207" 1 \
  $'suites/s1.test.sh\t0\t1\t1\nsuites/s2.test.sh\t0\t1\t1\nsuites/s3.test.sh\t0\t1\t1\n' \
  $'files/f1.json\tselects no suite\nfiles/f2.json\tselects no suite\nfiles/f3.json\tselects no suite\n' \
  $'suites/s1.test.sh\tfiles/f1.json\tselects no suite\nsuites/s2.test.sh\tfiles/f2.json\tselects no suite\nsuites/s3.test.sh\tfiles/f3.json\tselects no suite\n' >/dev/null
# Tight cap forces table truncation while keeping persisted JSON state intact.
out="$(run_rollup "$TMP_ROOT/r7/selection-audit" 1600)"
rc=$?
body8="$(jq -r '.body' "$GH_STATE/issue.json")"
if [[ "$rc" -eq 0 && "$body8" == *'omitted from the table above'* ]] &&
  [[ "$body8" != *'"overflow":true'* ]] &&
  [[ "$body8" == *'"suites/s1.test.sh"'* && "$body8" == *'"suites/s2.test.sh"'* && "$body8" == *'"suites/s3.test.sh"'* ]]; then
  ok "rollup: table truncation preserves complete persisted state independently"
else
  fail "rollup display truncation: rc=$rc len=${#body8} body=$body8"
fi
# Extreme cap forces state overflow=true; subsequent partial clean run cannot auto-close until complete 0/1 clean run.
out="$(run_rollup "$TMP_ROOT/r7/selection-audit" 1200)"
body8_ov="$(jq -r '.body' "$GH_STATE/issue.json")"
run_ci_producer "$TMP_ROOT/r8" "1/7" "208" 0 $'suites/s1.test.sh\t0\t1\t0\nsuites/s2.test.sh\t0\t1\t0\nsuites/s3.test.sh\t0\t1\t0\n' "" "" >/dev/null
run_rollup "$TMP_ROOT/r8/selection-audit" 60000 >/dev/null
state_after_partial="$(jq -r '.state' "$GH_STATE/issue.json")"
run_ci_producer "$TMP_ROOT/r9" "0/1" "209" 0 $'suites/s1.test.sh\t0\t1\t0\nsuites/s2.test.sh\t0\t1\t0\nsuites/s3.test.sh\t0\t1\t0\n' "" "" >/dev/null
run_rollup "$TMP_ROOT/r9/selection-audit" 60000 >/dev/null
state_after_full="$(jq -r '.state' "$GH_STATE/issue.json")"
if [[ "$body8_ov" == *'"overflow":true'* && "$state_after_partial" == "open" && "$state_after_full" == "closed" ]]; then
  ok "rollup: state overflow sets overflow=true, blocks partial auto-close, and clears on complete 0/1 clean run"
else
  fail "rollup overflow: ov=$(grep -o '"overflow":[^}]*' <<<"$body8_ov") partial=$state_after_partial full=$state_after_full"
fi

# 9. not_planned closure is respected and explicit suite trace skips rollup.
jq '.state = "closed" | .state_reason = "not_planned"' "$GH_STATE/issue.json" >"$GH_STATE/issue.json.tmp"
mv "$GH_STATE/issue.json.tmp" "$GH_STATE/issue.json"
out="$(run_rollup "$TMP_ROOT/r1/selection-audit")"
rc=$?
if [[ "$rc" -eq 0 && "$(jq -r '.state' "$GH_STATE/issue.json")" == "closed" ]] &&
  [[ "$out" == *"closed as not planned: left alone"* ]]; then
  ok "rollup: respects not_planned closure and leaves issue closed"
else
  fail "rollup not_planned: rc=$rc out=$out"
fi

out="$(run_rollup "$TMP_ROOT/ci-explicit/selection-audit")"
rc=$?
if [[ "$rc" -eq 0 && "$out" == *"Explicit suite trace"* ]]; then
  ok "rollup: explicit suite trace skips modifying rollup"
else
  fail "rollup explicit: rc=$rc out=$out"
fi

test_harness::report
