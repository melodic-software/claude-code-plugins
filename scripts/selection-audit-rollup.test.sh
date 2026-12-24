#!/usr/bin/env bash
# test-scope: scripts/selection-audit-ci.sh scripts/selection-audit-rollup.sh scripts/selection-audit.sh scripts/lib/pytest-python.sh scripts/lib/suite-shards.sh scripts/fixtures/selection-audit-rollup-issues.json
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1
unset RUNNER_TEMP

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CI_SCRIPT="$SELF_DIR/selection-audit-ci.sh"
ROLLUP_SCRIPT="$SELF_DIR/selection-audit-rollup.sh"
AUDIT_SCRIPT="$SELF_DIR/selection-audit.sh"
ISSUES_FIXTURE="$SELF_DIR/fixtures/selection-audit-rollup-issues.json"
# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh"

TMP_ROOT="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP_ROOT"' EXIT

repo="$TMP_ROOT/repo"
mkdir -p "$repo/.github/workflows" "$repo/scripts/lib" "$repo/suites" "$repo/files" "$TMP_ROOT/bin"
cp "$AUDIT_SCRIPT" "$repo/scripts/selection-audit.sh"
cp "$SELF_DIR/lib/pytest-python.sh" "$repo/scripts/lib/pytest-python.sh"
cp "$SELF_DIR/lib/suite-shards.sh" "$repo/scripts/lib/suite-shards.sh"
chmod +x "$repo/scripts/selection-audit.sh"
printf '%s\n' 'scripts/plan-test-lanes.sh' >"$repo/.github/workflows/pr-require-checks.yml"
printf 'ok\n' >"$repo/files/ok.json"
printf 'f1\n' >"$repo/files/f1.json"
printf 'f2\n' >"$repo/files/f2.json"
printf 'f3\n' >"$repo/files/f3.json"
printf 'broken\n' >"$repo/files/broken.json"
cat >"$repo/suites/s1.test.sh" <<'EOF'
#!/usr/bin/env bash
IFS=',' read -ra items <<<"${STUB_READS_S1:-}"
for f in "${items[@]}"; do
  [[ -n "$f" ]] && cat "$f" >/dev/null
done
exit "${STUB_RC_S1:-0}"
EOF
cat >"$repo/suites/s2.test.sh" <<'EOF'
#!/usr/bin/env bash
IFS=',' read -ra items <<<"${STUB_READS_S2:-}"
for f in "${items[@]}"; do
  [[ -n "$f" ]] && cat "$f" >/dev/null
done
exit "${STUB_RC_S2:-0}"
EOF
cat >"$repo/suites/s3.test.sh" <<'EOF'
#!/usr/bin/env bash
IFS=',' read -ra items <<<"${STUB_READS_S3:-}"
for f in "${items[@]}"; do
  [[ -n "$f" ]] && cat "$f" >/dev/null
done
exit "${STUB_RC_S3:-0}"
EOF

git -C "$repo" init -q
git -C "$repo" config user.email t@example.invalid
git -C "$repo" config user.name t
git -C "$repo" config commit.gpgsign false
git -C "$repo" add -A
git -C "$repo" commit -qm seed

if ! strace -qq -o /dev/null -e trace=openat true >/dev/null 2>&1; then
  fail "strace is missing or cannot trace here; the rollup producer tests cannot run"
  test_harness::report
  exit 1
fi

cat >"$TMP_ROOT/selector.sh" <<'EOF'
#!/usr/bin/env bash
answer() {
  case "$1" in
    files/ok.json) printf '%s\n' suites/s1.test.sh suites/s2.test.sh suites/s3.test.sh ;;
    files/broken.json) exit 3 ;;
    files/f1.json)
      [[ "${STUB_SELECT_F1:-0}" == "1" ]] && echo suites/s1.test.sh
      ;;
    files/f2.json)
      [[ "${STUB_SELECT_F2:-0}" == "1" ]] && echo suites/s2.test.sh
      ;;
    files/f3.json)
      [[ "${STUB_SELECT_F3:-0}" == "1" ]] && echo suites/s3.test.sh
      ;;
  esac
}
f="${!#}" from="" into=""
while (($# > 0)); do
  case "$1" in
    --each-from) from="$2" && shift ;;
    --each-out) into="$2" && shift ;;
  esac
  shift
done
if [[ -n "$from" ]]; then
  while IFS= read -r line; do
    [[ "${line#*:}" != files/broken.json ]] || continue
    answer "${line#*:}" >"$into/${line%%:*}.out" 2>"$into/${line%%:*}.err"
  done <"$from"
  exit 0
fi
answer "$f"
EOF
chmod +x "$TMP_ROOT/selector.sh"

run_real_audit() {
  local dir="$1" shard="$2" run_id="$3" suites_input="${4:-}" extra_path="${5:-}" budget="${6:-0}"
  mkdir -p "$dir"
  (
    cd "$repo" &&
      PATH="${extra_path:+$extra_path:}$PATH" \
        SELECTION_AUDIT_SELECTOR="$TMP_ROOT/selector.sh" \
        SELECTION_AUDIT_BIN="$repo/scripts/selection-audit.sh" \
        SELECTION_AUDIT_JOBS=1 SELECTION_AUDIT_BUDGET="$budget" \
        RUNNER_TEMP="$dir" GITHUB_OUTPUT="$dir/gh.out" \
        GITHUB_REPOSITORY="o/r" GITHUB_RUN_ID="$run_id" \
        SHARD_INPUT="$shard" SUITES_INPUT="$suites_input" \
        bash "$CI_SCRIPT"
  )
}

out="$(STUB_READS_S1="files/ok.json" run_real_audit "$TMP_ROOT/ci-clean" "0/3" "101" "" 2>&1)"
rc=$?
if [[ "$rc" -eq 0 ]] && grep -qx 'outcome=clean' "$TMP_ROOT/ci-clean/gh.out" &&
  grep -qx 'gaps-count=0' "$TMP_ROOT/ci-clean/gh.out" && grep -qx 'explicit-suites=false' "$TMP_ROOT/ci-clean/gh.out" &&
  [[ "$(jq -r '.shard' "$TMP_ROOT/ci-clean/selection-audit/meta.json")" == "0/3" ]]; then
  ok "ci: clean real selection-audit trace exits 0 and writes meta.json + outputs"
else
  fail "ci clean: rc=$rc out=$out outputs=$(cat "$TMP_ROOT/ci-clean/gh.out" 2>/dev/null)"
fi

out="$(STUB_READS_S1="files/f1.json,files/f2.json" run_real_audit "$TMP_ROOT/ci-gaps" "0/3" "102" "" 2>&1)"
rc=$?
if [[ "$rc" -eq 0 ]] && grep -qx 'outcome=gaps' "$TMP_ROOT/ci-gaps/gh.out" &&
  grep -qx 'gaps-count=2' "$TMP_ROOT/ci-gaps/gh.out" &&
  [[ "$out" == *"::warning file=suites/s1.test.sh,title=Test-selection gap::suites/s1.test.sh reads 2 file(s)"* ]]; then
  ok "ci: gaps-only real trace exits 0 with warning annotation and gaps-count=2"
else
  fail "ci gaps: rc=$rc out=$out outputs=$(cat "$TMP_ROOT/ci-gaps/gh.out" 2>/dev/null)"
fi

out="$(STUB_READS_S1="files/broken.json" run_real_audit "$TMP_ROOT/ci-err" "0/3" "103" "" 2>&1)"
rc=$?
if [[ "$rc" -eq 2 ]] && grep -qx 'outcome=error' "$TMP_ROOT/ci-err/gh.out" &&
  [[ "$out" == *"::error title=Selection audit trace error::"* ]]; then
  ok "ci: selector error in real trace exits 2 with error annotation"
else
  fail "ci error: rc=$rc out=$out"
fi

out="$(STUB_READS_S1="files/ok.json" run_real_audit "$TMP_ROOT/ci-explicit" "" "104" "suites/s1.test.sh" 2>&1)"
rc=$?
if [[ "$rc" -eq 0 ]] && grep -qx 'explicit-suites=true' "$TMP_ROOT/ci-explicit/gh.out" &&
  grep -qx 'shard=0/1' "$TMP_ROOT/ci-explicit/gh.out"; then
  ok "ci: explicit SUITES_INPUT sets explicit-suites=true and shard=0/1"
else
  fail "ci explicit: rc=$rc outputs=$(cat "$TMP_ROOT/ci-explicit/gh.out" 2>/dev/null)"
fi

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
input_payload=""
while (($# > 0)); do
  case "$1" in
    api) shift ;;
    --paginate) shift ;;
    -X) method="$2" && shift 2 ;;
    -H) shift 2 ;;
    --input)
      input_payload="$(cat)"
      shift 2
      ;;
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

if [[ -n "$input_payload" ]]; then
  body="$(jq -r '.body // ""' <<<"$input_payload")"
  state_arg="$(jq -r '.state // ""' <<<"$input_payload")"
  state_reason="$(jq -r '.state_reason // ""' <<<"$input_payload")"
fi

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
    printf '%s' "$body" >"$state_dir/body.tmp"
    printf '%s\n' "$input_payload" >"$state_dir/create-payload.json"
    jq --rawfile body "$state_dir/body.tmp" '.[0] | .number = 99 | .state = "open" | .state_reason = null | .body = $body | del(.pull_request)' "$fixture" >"$state_dir/issue.json"
    rm -f "$state_dir/body.tmp"
    if [[ -n "$jq_expr" ]]; then
      jq -r "$jq_expr" "$state_dir/issue.json"
    else
      cat "$state_dir/issue.json"
    fi
    ;;
  POST:repos/*/issues/*/labels)
    printf '%s\n' "$input_payload" >"$state_dir/last-labels.json"
    echo '[{"name":"recurring"}]'
    ;;
  POST:repos/*/issues/*/issue-field-values)
    echo '[{"issue_field_id":48484079}]'
    ;;
  POST:repos/*/issues/*/comments)
    printf '%s\n' "$body" >"$state_dir/last-comment.txt"
    echo '{}'
    ;;
  PATCH:repos/*/issues/*)
    printf '%s' "$body" >"$state_dir/body.tmp"
    jq \
      --rawfile body "$state_dir/body.tmp" \
      --arg st "$state_arg" \
      --arg sr "$state_reason" '
      (if ($body | length) > 0 then .body = $body else . end)
      | (if $st != "" then .state = $st else . end)
      | (if $sr != "" then .state_reason = $sr else . end)
    ' "$state_dir/issue.json" >"$state_dir/issue.json.tmp"
    rm -f "$state_dir/body.tmp"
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

mkdir -p "$TMP_ROOT/budget-bin"
cat >"$TMP_ROOT/budget-bin/date" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == "+%s" ]]; then
  n=0
  [[ -f "$STUB_DATE_STATE" ]] && read -r n <"$STUB_DATE_STATE"
  n=$((n + 1))
  printf '%s\n' "$n" >"$STUB_DATE_STATE"
  if ((n == 1)); then
    echo 1000
  else
    echo 2000
  fi
  exit 0
fi
exec /usr/bin/date "$@"
EOF
chmod +x "$TMP_ROOT/budget-bin/date"

GH_STATE="$TMP_ROOT/gh-state"
mkdir -p "$GH_STATE"

run_rollup() {
  local audit_dir="$1" cap="${2:-60000}"
  PATH="$TMP_ROOT/bin:$PATH" STUB_GH_DIR="$GH_STATE" STUB_GH_FIXTURE="$ISSUES_FIXTURE" \
    GITHUB_REPOSITORY="o/r" GITHUB_STEP_SUMMARY="$TMP_ROOT/rollup-sum.md" \
    SELECTION_AUDIT_ROLLUP_CAP="$cap" bash "$ROLLUP_SCRIPT" "$audit_dir" 2>&1
}

STUB_READS_S1="files/f1.json" run_real_audit "$TMP_ROOT/r1" "0/3" "201" >/dev/null
out="$(run_rollup "$TMP_ROOT/r1/selection-audit")"
rc=$?
body1="$(jq -r '.body' "$GH_STATE/issue.json")"
if [[ "$rc" -eq 0 && "$out" == *"Opened selection-audit rollup #99 (1 gap(s) across 1 suite(s))"* ]] &&
  grep -q 'issue-field-values' "$GH_STATE/calls.log" &&
  [[ "$(jq -r '.title' "$GH_STATE/create-payload.json")" == "Resolve test-selection audit gaps" ]] &&
  [[ "$(jq -c '.labels' "$GH_STATE/create-payload.json")" == '["recurring"]' ]] &&
  [[ "$body1" == *'## Context'* && "$body1" == *'## Proposed work'* && "$body1" == *'## Acceptance criteria'* && "$body1" == *'## References'* ]] &&
  [[ "$body1" == *'suites/s1.test.sh'* && "$body1" == *'files/f1.json'* ]]; then
  ok "rollup: opens recurring Task issue with contract headings and Work status needs-triage from real audit output"
else
  fail "rollup open: rc=$rc out=$out"
fi

STUB_READS_S2="files/f2.json" run_real_audit "$TMP_ROOT/r2" "1/3" "202" >/dev/null
out="$(run_rollup "$TMP_ROOT/r2/selection-audit")"
rc=$?
body2="$(jq -r '.body' "$GH_STATE/issue.json")"
if [[ "$rc" -eq 0 && "$out" == *"Updated selection-audit rollup #99 (2 gap(s) across 2 suite(s))"* ]] &&
  [[ "$body2" == *'suites/s1.test.sh'* && "$body2" == *'suites/s2.test.sh'* ]]; then
  ok "rollup: second shard merges alongside first suite without clobbering it"
else
  fail "rollup merge: rc=$rc out=$out"
fi

STUB_DATE_STATE="$TMP_ROOT/date-count" STUB_READS_S1="files/ok.json" \
  run_real_audit "$TMP_ROOT/r-budget" "0/3" "203" "" "$TMP_ROOT/budget-bin" 10 >/dev/null
out="$(run_rollup "$TMP_ROOT/r-budget/selection-audit")"
rc=$?
body_budget="$(jq -r '.body' "$GH_STATE/issue.json")"
if [[ "$rc" -eq 0 && "$(jq -r '.state' "$GH_STATE/issue.json")" == "open" ]] &&
  grep -q $'\tnot-traced\t' "$TMP_ROOT/r-budget/selection-audit/suites.tsv" &&
  [[ "$body_budget" == *'suites/s1.test.sh'* && "$body_budget" == *'suites/s2.test.sh'* ]]; then
  ok "rollup: budget-exhausted real trace (not-traced) preserves prior gaps"
else
  fail "rollup budget preserve: rc=$rc out=$out"
fi

STUB_RC_S1=124 STUB_READS_S1="files/ok.json" run_real_audit "$TMP_ROOT/r-fail-suite" "0/3" "204" >/dev/null
out="$(run_rollup "$TMP_ROOT/r-fail-suite/selection-audit")"
rc=$?
body_fail_suite="$(jq -r '.body' "$GH_STATE/issue.json")"
if [[ "$rc" -eq 0 && "$(jq -r '.state' "$GH_STATE/issue.json")" == "open" ]] &&
  grep -q $'^suites/s1\.test\.sh\t124\t' "$TMP_ROOT/r-fail-suite/selection-audit/suites.tsv" &&
  [[ "$body_fail_suite" == *'suites/s1.test.sh'* && "$body_fail_suite" == *'suites/s2.test.sh'* ]]; then
  ok "rollup: failing or timed-out suite trace (exit 124) preserves prior gaps"
else
  fail "rollup failed-suite preserve: rc=$rc out=$out"
fi

STUB_READS_S1="files/f1.json" STUB_SELECT_F1=1 run_real_audit "$TMP_ROOT/r4" "0/3" "205" >/dev/null
out="$(run_rollup "$TMP_ROOT/r4/selection-audit")"
rc=$?
body4="$(jq -r '.body' "$GH_STATE/issue.json")"
if [[ "$rc" -eq 0 && "$(jq -r '.state' "$GH_STATE/issue.json")" == "open" ]] &&
  [[ "$body4" != *'suites/s1.test.sh'* && "$body4" == *'suites/s2.test.sh'* ]]; then
  ok "rollup: clean shard removes only verified-clean suites while keeping other suites open"
else
  fail "rollup partial clear: rc=$rc out=$out"
fi

STUB_READS_S2="files/f2.json" STUB_SELECT_F2=1 run_real_audit "$TMP_ROOT/r5" "1/3" "206" >/dev/null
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

STUB_READS_S1="files/f1.json" STUB_READS_S2="files/f2.json" STUB_READS_S3="files/ok.json" \
  run_real_audit "$TMP_ROOT/r6" "0/1" "207" >/dev/null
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

STUB_READS_S1="files/f1.json" STUB_READS_S2="files/f2.json" STUB_READS_S3="files/f3.json" \
  run_real_audit "$TMP_ROOT/r7" "0/1" "208" >/dev/null
out="$(run_rollup "$TMP_ROOT/r7/selection-audit" 2000)"
rc=$?
body8="$(jq -r '.body' "$GH_STATE/issue.json")"
if [[ "$rc" -eq 0 && "$body8" == *'omitted from the table above'* ]] &&
  [[ "$body8" != *'"overflow":true'* ]] &&
  [[ "$body8" == *'"suites/s1.test.sh"'* && "$body8" == *'"suites/s2.test.sh"'* && "$body8" == *'"suites/s3.test.sh"'* ]]; then
  ok "rollup: table truncation preserves complete persisted state independently"
else
  fail "rollup display truncation: rc=$rc len=${#body8} body=$body8"
fi

run_rollup "$TMP_ROOT/r7/selection-audit" 1600 >/dev/null
body8_ov="$(jq -r '.body' "$GH_STATE/issue.json")"
STUB_READS_S1="files/ok.json" STUB_READS_S2="files/ok.json" STUB_READS_S3="files/ok.json" \
  STUB_RC_S3=1 run_real_audit "$TMP_ROOT/r8-fail" "0/1" "209" >/dev/null
run_rollup "$TMP_ROOT/r8-fail/selection-audit" 60000 >/dev/null
state_after_fail_full="$(jq -r '.state' "$GH_STATE/issue.json")"
STUB_READS_S1="files/ok.json" STUB_READS_S2="files/ok.json" STUB_READS_S3="files/ok.json" \
  run_real_audit "$TMP_ROOT/r9-clean" "0/1" "210" >/dev/null
run_rollup "$TMP_ROOT/r9-clean/selection-audit" 60000 >/dev/null
state_after_full="$(jq -r '.state' "$GH_STATE/issue.json")"
if [[ "$body8_ov" == *'"overflow":true'* && "$state_after_fail_full" == "open" && "$state_after_full" == "closed" ]]; then
  ok "rollup: state overflow blocks close on failing 0/1 run and clears on complete passing 0/1 run"
else
  fail "rollup overflow: ov=$(grep -o '"overflow":[^}]*' <<<"$body8_ov") fail_full=$state_after_fail_full full=$state_after_full"
fi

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

mkdir -p "$TMP_ROOT/r-large"
cp "$TMP_ROOT/r1/selection-audit/meta.json" "$TMP_ROOT/r-large/meta.json"
cp "$TMP_ROOT/r1/selection-audit/suites.tsv" "$TMP_ROOT/r-large/suites.tsv"
cp "$TMP_ROOT/r1/selection-audit/verdicts.tsv" "$TMP_ROOT/r-large/verdicts.tsv"
awk -F'\t' '{ for (i = 1; i <= 1600; i++) printf "suites/s%04d.test.sh\tplugins/example/shared/schema/dependency_%04d.schema.json\t%s\n", (i % 50) + 1, i, $3 }' "$TMP_ROOT/r1/selection-audit/gaps.tsv" >"$TMP_ROOT/r-large/gaps.tsv"
large_out="$(bash "$ROLLUP_SCRIPT" --dry-run "$TMP_ROOT/r-large" 2>&1)"
rc=$?
if [[ "$rc" -eq 0 && "${#large_out}" -le 60000 && "$large_out" == *'"overflow":true'* ]]; then
  ok "rollup: 1600-gap payload (>150 KiB) merges via files without exceeding ARG_MAX and caps under 60 KiB"
else
  fail "rollup large payload: rc=$rc len=${#large_out} tail=${large_out: -200}"
fi

test_harness::report
