#!/usr/bin/env bash
# test-scope: .github/scripts/pr-require-checks/select-changed-suites.sh
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SELF_DIR/../../.." && pwd)"
SCRIPT="$SELF_DIR/select-changed-suites.sh"

# shellcheck source=scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

mkdir -p "$TMP/repo/scripts" "$TMP/rt"
cat >"$TMP/repo/scripts/selection-audit.sh" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >"${ARGS_LOG:-/dev/null}"
if [[ "${FAIL_AUDIT:-0}" == "1" ]]; then
  exit 1
fi
printf '%s' "${STUB_SUITES:-}"
EOF
chmod +x "$TMP/repo/scripts/selection-audit.sh"

run_case() {
  : >"$TMP/out"
  : >"$TMP/args"
  (
    cd "$TMP/repo" || exit 1
    ARGS_LOG="$TMP/args" RUNNER_TEMP="$TMP/rt" GITHUB_OUTPUT="$TMP/out" bash "$SCRIPT"
  )
}

STUB_SUITES=$'a.test.sh\nb.test.sh\n' DIFF_BASE="abc" DOCS_ONLY="false" run_case >"$TMP/stdout"
rc=$?
if [[ "$rc" -eq 0 ]] &&
  grep -qxF 'changed --base abc' "$TMP/args" &&
  grep -qxF 'any=true' "$TMP/out" &&
  grep -qxF 'list=["a.test.sh","b.test.sh"]' "$TMP/out" &&
  grep -qxF 'a.test.sh' "$TMP/stdout"; then
  ok "traces directly changed suites on non-docs diffs without --include-selected and records any=true and JSON list"
else
  bad "traces directly changed suites on non-docs diffs without --include-selected and records any=true and JSON list" "rc=$rc args=$(cat "$TMP/args") out=$(cat "$TMP/out")"
fi

STUB_SUITES="" DIFF_BASE="abc" DOCS_ONLY="true" run_case >/dev/null
rc=$?
if [[ "$rc" -eq 0 ]] &&
  grep -qxF 'changed --base abc' "$TMP/args" &&
  grep -qxF 'any=false' "$TMP/out" &&
  grep -qxF 'list=[]' "$TMP/out"; then
  ok "omits --include-selected and records any=false on docs-only diff"
else
  bad "omits --include-selected and records any=false on docs-only diff" "rc=$rc args=$(cat "$TMP/args") out=$(cat "$TMP/out")"
fi

out="$(STUB_SUITES=$'a.test.sh\n' DIFF_BASE="abc" DOCS_ONLY="true" run_case 2>&1)"
rc=$?
if [[ "$rc" -ne 0 && "$out" == *"a docs-only diff changes suites"* ]]; then
  ok "fails when changed suites appear on a docs-only diff"
else
  bad "fails when changed suites appear on a docs-only diff" "rc=$rc out=$out"
fi

out="$(FAIL_AUDIT=1 DIFF_BASE="abc" run_case 2>&1)"
rc=$?
if [[ "$rc" -ne 0 && "$out" == *"scripts/selection-audit.sh changed failed"* ]]; then
  ok "fails when selection-audit.sh exits non-zero"
else
  bad "fails when selection-audit.sh exits non-zero" "rc=$rc out=$out"
fi

test_harness::report
