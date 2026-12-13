#!/usr/bin/env bash
# test-scope: .github/scripts/pr-require-checks/report-skill-links.sh
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SELF_DIR/../../.." && pwd)"
SCRIPT="$SELF_DIR/report-skill-links.sh"

# shellcheck source=../../../scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

mkdir -p "$TMP/repo/scripts"
cat >"$TMP/repo/scripts/check-skill-links.sh" <<'EOF'
#!/usr/bin/env bash
echo "links checked"
exit "${FAIL_LINKS:-0}"
EOF
chmod +x "$TMP/repo/scripts/check-skill-links.sh"

: >"$TMP/summary.md"
(
  cd "$TMP/repo" || exit 1
  GITHUB_STEP_SUMMARY="$TMP/summary.md" bash "$SCRIPT" >/dev/null
)
rc=$?
if [[ "$rc" -eq 0 ]] && grep -qxF 'links checked' "$TMP/summary.md"; then
  ok "appends check-skill-links output to GITHUB_STEP_SUMMARY"
else
  bad "appends check-skill-links output to GITHUB_STEP_SUMMARY" "rc=$rc summary=$(cat "$TMP/summary.md")"
fi

: >"$TMP/summary.md"
(
  cd "$TMP/repo" || exit 1
  FAIL_LINKS=7 GITHUB_STEP_SUMMARY="$TMP/summary.md" bash "$SCRIPT" >/dev/null
)
rc=$?
if [[ "$rc" -eq 0 ]] && grep -qxF '::warning::check-skill-links could not run (exit 7)' "$TMP/summary.md"; then
  ok "records warning and exits 0 when check-skill-links fails"
else
  bad "records warning and exits 0 when check-skill-links fails" "rc=$rc summary=$(cat "$TMP/summary.md")"
fi

test_harness::report
