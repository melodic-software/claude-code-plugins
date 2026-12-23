#!/usr/bin/env bash
# test-scope: .github/scripts/pr-require-checks/trace-changed-suites.sh scripts/selection-audit.sh scripts/lib/pytest-python.sh scripts/lib/suite-shards.sh
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL=/dev/null
export GIT_CONFIG_NOSYSTEM=1

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SELF_DIR/../../.." && pwd)"
SCRIPT="$SELF_DIR/trace-changed-suites.sh"

# shellcheck source=scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT

repo="$TMP/repo"
mkdir -p "$repo/.github/workflows" "$repo/scripts/lib" "$TMP/bin" "$TMP/rt"
cp "$ROOT/scripts/selection-audit.sh" "$repo/scripts/selection-audit.sh"
cp "$ROOT/scripts/lib/pytest-python.sh" "$repo/scripts/lib/pytest-python.sh"
cp "$ROOT/scripts/lib/suite-shards.sh" "$repo/scripts/lib/suite-shards.sh"
chmod +x "$repo/scripts/selection-audit.sh"
printf '%s\n' 'scripts/plan-test-lanes.sh' >"$repo/.github/workflows/pr-require-checks.yml"
printf '%s\n' '#!/usr/bin/env bash' 'true' >"$repo/a.test.sh"
printf '%s\n' '#!/usr/bin/env bash' 'true' >"$repo/b.test.sh"
printf 'ok\n' >"$repo/ok.sh"
printf 'foo\n' >"$repo/foo.sh"
printf 'bar\n' >"$repo/bar.sh"
printf 'broken\n' >"$repo/broken.sh"

git -C "$repo" init -q
git -C "$repo" config user.email test@example.invalid
git -C "$repo" config user.name Test
git -C "$repo" config commit.gpgsign false
git -C "$repo" add -A
git -C "$repo" commit -q -m "seed"
real_repo="$(cd "$repo" && pwd -P)"

cat >"$TMP/bin/strace" <<'EOF'
#!/usr/bin/env bash
out=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    -o) out="$2" && shift 2 ;;
    *) shift ;;
  esac
done
: >"$out"
IFS=',' read -ra files <<<"${STUB_OPEN_FILES:-}"
for f in "${files[@]}"; do
  [[ -n "$f" ]] || continue
  printf '100 openat(AT_FDCWD<%s>, "%s", O_RDONLY) = 3<%s/%s>\n' "$STUB_REPO" "$f" "$STUB_REPO" "$f" >>"$out"
done
EOF
chmod +x "$TMP/bin/strace"

cat >"$TMP/stub-selector.sh" <<'EOF'
#!/usr/bin/env bash
answer() {
  case "$1" in
    ok.sh) echo a.test.sh ;;
    broken.sh) exit 3 ;;
  esac
}
f="${!#}" from="" into=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --each-from) from="$2" && shift ;;
    --each-out) into="$2" && shift ;;
  esac
  shift
done
if [[ -n "$from" ]]; then
  while IFS= read -r line; do
    [[ "${line#*:}" != broken.sh ]] || continue
    answer "${line#*:}" >"$into/${line%%:*}.out" 2>"$into/${line%%:*}.err"
  done <"$from"
  exit 0
fi
answer "$f"
EOF
chmod +x "$TMP/stub-selector.sh"

out="$(cd "$repo" && TRACE_PARTITIONS='[]' SUITES='["a.test.sh"]' SHARD_INDEX=0 RUNNER_TEMP="$TMP/rt" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ "$rc" -eq 1 && "$out" == *"::error::select-tests lists suites to trace but gave no trace partition."* ]]; then
  ok "empty TRACE_PARTITIONS fails with explicit error"
else
  bad "empty TRACE_PARTITIONS fails with explicit error" "rc=$rc out=$out"
fi

out="$(cd "$repo" && TRACE_PARTITIONS='["scope-1"]' SUITES='[]' SHARD_INDEX=0 RUNNER_TEMP="$TMP/rt" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ "$rc" -eq 1 && "$out" == *"::error::select-tests gave this job no suites"* ]]; then
  ok "empty SUITES fails with explicit error"
else
  bad "empty SUITES fails with explicit error" "rc=$rc out=$out"
fi

rm -rf "$TMP/rt/selection-audit"
out="$(cd "$repo" && PATH="$TMP/bin:$PATH" STUB_REPO="$real_repo" STUB_OPEN_FILES="ok.sh" \
  SELECTION_AUDIT_SELECTOR="$TMP/stub-selector.sh" \
  TRACE_PARTITIONS='["scope-1","scope-2"]' SUITES='["b.test.sh","a.test.sh"]' SHARD_INDEX=1 RUNNER_TEMP="$TMP/rt" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ "$rc" -eq 0 && "$out" == *"shard 1/2, 1 suite(s): 1 traced"* && "$out" == *"No gap: every file a traced suite read selects that suite."* ]]; then
  ok "runs real selection-audit.sh on the requested partition shard and succeeds when all reads are selected"
else
  bad "runs real selection-audit.sh on the requested partition shard and succeeds when all reads are selected" "rc=$rc out=$out"
fi

rm -rf "$TMP/rt/selection-audit"
out="$(cd "$repo" && PATH="$TMP/bin:$PATH" STUB_REPO="$real_repo" STUB_OPEN_FILES="foo.sh,bar.sh,broken.sh" \
  SELECTION_AUDIT_SELECTOR="$TMP/stub-selector.sh" \
  TRACE_PARTITIONS='["scope-1"]' SUITES='["a.test.sh"]' SHARD_INDEX=0 RUNNER_TEMP="$TMP/rt" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ "$rc" -eq 1 ]] &&
  [[ "$out" == *"::error file=a.test.sh,title=Undeclared suite reads::a.test.sh reads 2 file(s) whose change does not select it: bar.sh (selects no suite), foo.sh (selects no suite)."* ]] &&
  [[ "$out" == *"::error::some files the suites read were not checked against the selector; see the job summary."* ]]; then
  ok "emits gap and not-checked annotations from real selection-audit.sh report outputs"
else
  bad "emits gap and not-checked annotations from real selection-audit.sh report outputs" "rc=$rc out=$out"
fi

mkdir -p "$TMP/date-bin"
ln -sf "$TMP/bin/strace" "$TMP/date-bin/strace"
cat >"$TMP/date-bin/date" <<'EOF'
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
chmod +x "$TMP/date-bin/date"

rm -rf "$TMP/rt/selection-audit" "$TMP/date-count"
out="$(cd "$repo" && PATH="$TMP/date-bin:$PATH" STUB_DATE_STATE="$TMP/date-count" STUB_REPO="$real_repo" \
  SELECTION_AUDIT_SELECTOR="$TMP/stub-selector.sh" \
  TRACE_PARTITIONS='["scope-1"]' SUITES='["b.test.sh"]' SHARD_INDEX=0 RUNNER_TEMP="$TMP/rt" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ "$rc" -eq 1 ]] &&
  [[ "$out" == *"::error file=b.test.sh,title=Suite not traced::b.test.sh was not traced inside the budget, so it is not checked."* ]]; then
  ok "emits suite-not-traced annotation from real selection-audit.sh budget-expiry output"
else
  bad "emits suite-not-traced annotation from real selection-audit.sh budget-expiry output" "rc=$rc out=$out"
fi

rm -rf "$TMP/rt/selection-audit"
out="$(cd "$repo" && PATH="$TMP/bin:$PATH" STUB_REPO="$real_repo" \
  SELECTION_AUDIT_SELECTOR="$TMP/stub-selector.sh" \
  TRACE_PARTITIONS='["scope-1"]' SUITES='["a.test.sh"]' SHARD_INDEX=9 RUNNER_TEMP="$TMP/rt" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ "$rc" -eq 2 && "$out" == *"::error::scripts/selection-audit.sh could not run the trace (exit 2); see the log above."* ]]; then
  ok "propagates non-1 selection-audit.sh errors with diagnostic"
else
  bad "propagates non-1 selection-audit.sh errors with diagnostic" "rc=$rc out=$out"
fi

test_harness::report
