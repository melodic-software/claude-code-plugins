#!/usr/bin/env bash
# test-scope: .github/scripts/pr-require-checks/trace-changed-suites.sh
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SELF_DIR/../../.." && pwd)"
SCRIPT="$SELF_DIR/trace-changed-suites.sh"

# shellcheck source=../../../scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

mkdir -p "$TMP/repo/scripts" "$TMP/rt"
cat >"$TMP/repo/scripts/selection-audit.sh" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >"$STUB_ARGS"
mkdir -p "$RUNNER_TEMP/selection-audit"
printf '%s' "${STUB_GAPS:-}" >"$RUNNER_TEMP/selection-audit/gaps.tsv"
printf '%s' "${STUB_SUITES:-}" >"$RUNNER_TEMP/selection-audit/suites.tsv"
printf '%s' "${STUB_VERDICTS:-}" >"$RUNNER_TEMP/selection-audit/verdicts.tsv"
exit "${STUB_RC:-0}"
EOF
chmod +x "$TMP/repo/scripts/selection-audit.sh"

out="$(cd "$TMP/repo" && TRACE_SHARDS='[]' SUITES='["a.test.sh"]' SHARD=0 RUNNER_TEMP="$TMP/rt" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ "$rc" -eq 1 && "$out" == *"::error::select-tests lists suites to trace but gave no trace shard."* ]]; then
  ok "empty TRACE_SHARDS fails with explicit error"
else
  bad "empty TRACE_SHARDS fails with explicit error" "rc=$rc out=$out"
fi

out="$(cd "$TMP/repo" && TRACE_SHARDS='[0]' SUITES='[]' SHARD=0 RUNNER_TEMP="$TMP/rt" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ "$rc" -eq 1 && "$out" == *"::error::select-tests gave this job no suites"* ]]; then
  ok "empty SUITES fails with explicit error"
else
  bad "empty SUITES fails with explicit error" "rc=$rc out=$out"
fi

out="$(cd "$TMP/repo" && STUB_ARGS="$TMP/args.txt" STUB_RC=0 TRACE_SHARDS='[0,1]' SUITES='["a.test.sh","b.test.sh"]' SHARD=1 RUNNER_TEMP="$TMP/rt" bash "$SCRIPT" 2>&1)"
rc=$?
args="$(cat "$TMP/args.txt")"
if [[ "$rc" -eq 0 && "$args" == "trace --strict --shard 1/2 --jobs 3 --budget 720 --out $TMP/rt/selection-audit a.test.sh b.test.sh" ]]; then
  ok "passes shard, strict, jobs, budget, output dir, and suites on success"
else
  bad "passes shard, strict, jobs, budget, output dir, and suites on success" "rc=$rc args=$args out=$out"
fi

gaps=$'a.test.sh\tfoo.sh\tread\na.test.sh\tbar.sh\tread\n'
suites_tsv=$'b.test.sh\tnot-traced\n'
verdicts_tsv=$'a.test.sh\tnot checked\n'
out="$(cd "$TMP/repo" && STUB_ARGS="$TMP/args.txt" STUB_RC=1 STUB_GAPS="$gaps" STUB_SUITES="$suites_tsv" STUB_VERDICTS="$verdicts_tsv" \
  TRACE_SHARDS='[0]' SUITES='["a.test.sh","b.test.sh"]' SHARD=0 RUNNER_TEMP="$TMP/rt" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ "$rc" -eq 1 ]] &&
  [[ "$out" == *"::error file=a.test.sh,title=Undeclared suite reads::a.test.sh reads 2 file(s) whose change does not select it: foo.sh (read), bar.sh (read)."* ]] &&
  [[ "$out" == *"::error file=b.test.sh,title=Suite not traced::b.test.sh was not traced inside the budget, so it is not checked."* ]] &&
  [[ "$out" == *"::error::some files the suites read were not checked against the selector; see the job summary."* ]]; then
  ok "emits gap, not-traced, and not-checked annotations on exit 1"
else
  bad "emits gap, not-traced, and not-checked annotations on exit 1" "rc=$rc out=$out"
fi

out="$(cd "$TMP/repo" && STUB_ARGS="$TMP/args.txt" STUB_RC=2 TRACE_SHARDS='[0]' SUITES='["a.test.sh"]' SHARD=0 RUNNER_TEMP="$TMP/rt" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ "$rc" -eq 2 && "$out" == *"::error::scripts/selection-audit.sh could not run the trace (exit 2); see the log above."* ]]; then
  ok "propagates non-1 trace errors with diagnostic"
else
  bad "propagates non-1 trace errors with diagnostic" "rc=$rc out=$out"
fi

test_harness::report
