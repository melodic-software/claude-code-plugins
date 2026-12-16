#!/usr/bin/env bash
# test-scope: .github/scripts/pr-require-checks/select-changed-suites.sh
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SELF_DIR/../../.." && pwd)"
SCRIPT="$SELF_DIR/select-changed-suites.sh"

# shellcheck source=../../../scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

mkdir -p "$TMP/repo/scripts" "$TMP/rt"
cat >"$TMP/repo/scripts/selection-audit.sh" <<'EOF'
#!/usr/bin/env bash
if [[ "${FAIL_AUDIT:-0}" == "1" ]]; then
  exit 1
fi
printf '%s' "${STUB_SUITES:-}"
EOF
chmod +x "$TMP/repo/scripts/selection-audit.sh"

run_case() {
  : >"$TMP/out"
  (
    cd "$TMP/repo" || exit 1
    RUNNER_TEMP="$TMP/rt" GITHUB_OUTPUT="$TMP/out" bash "$SCRIPT"
  )
}

STUB_SUITES=$'a.test.sh\nb.test.sh\n' DIFF_BASE="abc" DOCS_ONLY="false" run_case >"$TMP/stdout"
rc=$?
if [[ "$rc" -eq 0 ]] &&
  grep -qxF 'any=true' "$TMP/out" &&
  grep -qxF 'list=["a.test.sh","b.test.sh"]' "$TMP/out" &&
  grep -qxF 'a.test.sh' "$TMP/stdout"; then
  ok "records any=true and JSON list when suites changed"
else
  bad "records any=true and JSON list when suites changed" "rc=$rc out=$(cat "$TMP/out")"
fi

STUB_SUITES="" DIFF_BASE="abc" DOCS_ONLY="true" run_case >/dev/null
rc=$?
if [[ "$rc" -eq 0 ]] &&
  grep -qxF 'any=false' "$TMP/out" &&
  grep -qxF 'list=[]' "$TMP/out"; then
  ok "records any=false and empty list when no suites changed on docs-only diff"
else
  bad "records any=false and empty list when no suites changed on docs-only diff" "rc=$rc out=$(cat "$TMP/out")"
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
