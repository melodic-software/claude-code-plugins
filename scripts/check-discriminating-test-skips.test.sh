#!/usr/bin/env bash
set -uo pipefail

TMP_ROOT="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP_ROOT"' EXIT

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SELF_DIR/.." && pwd)"
SCRIPT="$SELF_DIR/check-discriminating-test-skips.sh"
HELPERS="$REPO_ROOT/plugins/source-control/scripts/test-helpers.sh"

# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh"
# shellcheck source=lib/fixture-tree.sh
. "$SELF_DIR/lib/fixture-tree.sh"

f=""

new_fixture() {
  fixture_tree::build "$1" --sut "$SCRIPT" --plugins || return 1
  mkdir -p "${!1}/plugins/alpha/skills/demo/scripts"
}

test_file() {
  local fixture="$1" rel="$2" content="$3"
  mkdir -p "$fixture/plugins/$(dirname "$rel")"
  printf '%s\n' "$content" >"$fixture/plugins/$rel"
}

run_check() (
  cd "$1" && bash scripts/check-discriminating-test-skips.sh
)

gate_case() {
  local label="$1" needle="$2" content="$3" out rc want=0
  [[ -z "$needle" ]] || want=1
  new_fixture f
  test_file "$f" alpha/skills/demo/scripts/demo.test.sh "$content"
  out="$(run_check "$f" 2>&1)"
  rc=$?
  if [[ $rc -eq $want && "$out" == *"$needle"* ]]; then
    ok "$label"
  else
    fail "$label: expected rc=$want naming '$needle', got rc=$rc: $out"
  fi
  rm -rf "$f"
}

write_runtime_suite() {
  cat >"$1" <<EOF
#!/usr/bin/env bash
set -uo pipefail
FAILED=0
CASE_NUM=0
SKIP_CASES=0
DISCRIMINATING_SKIP_CASES=0
unset _TESTS_LIB_LOADED
# shellcheck source=/dev/null
source "$HELPERS"
$2
printf '\n%d case(s), %d failure(s), %d optional skip(s), %d discriminating skip(s)\n' \\
  "\$CASE_NUM" "\$FAILED" "\$SKIP_CASES" "\$DISCRIMINATING_SKIP_CASES"
[[ \$FAILED -eq 0 ]] || exit 1
EOF
  chmod +x "$1"
}

gate_case "copy-pairing skip_case fails the static gate with file:line" \
  "DISCRIMINATING TEST SKIP: plugins/alpha/skills/demo/scripts/demo.test.sh:" \
  'if [[ "$x" == "1" ]]; then :; else skip_case "this git did not pair the fixture as a copy"; fi'

gate_case "fail_discriminating_skip passes the static gate" \
  '' \
  'if [[ "$x" == "1" ]]; then :; else fail_discriminating_skip "unpaired"; fi'

gate_case "annotated discriminating skip_case passes" \
  '' \
  '# discriminating-skip-ok: synthetic exemption fixture
skip_case "this git did not pair the fixture as a copy"'

tmp_test="$(mktemp --suffix=.test.sh "$TMP_ROOT/f.XXXXXX")"
write_runtime_suite "$tmp_test" \
  'fail_discriminating_skip "synthetic: git diff --cached --name-status has 0 C record(s), expected 1"'
if out="$(bash "$tmp_test" 2>&1)"; then
  fail "fail_discriminating_skip should fail the suite, got success: $out"
elif grep -q '^DISCRIMINATING SKIP:' <<<"$out"; then
  ok "fail_discriminating_skip fails the suite with DISCRIMINATING SKIP marker"
else
  fail "expected DISCRIMINATING SKIP marker, got: $out"
fi
rm -f "$tmp_test"

gate_case "discriminating-skip-required rejects skip_case regardless of reason" \
  "discriminating-skip-required branch uses skip_case" \
  '# discriminating-skip-required: load-bearing branch
if [[ "$x" == "1" ]]; then :; else skip_case "feature unavailable"; fi'

gate_case "one-line if/fi does not suppress a later multi-line discriminating skip" \
  "DISCRIMINATING TEST SKIP: plugins/alpha/skills/demo/scripts/demo.test.sh:2:" \
  'if [[ "$x" == "1" ]]; then ok "passed"; else fail "failed"; fi
if [[ "$x" == "1" ]]; then :; else skip_case "this git did not pair the fixture as a copy"; fi'

tmp_test="$(mktemp --suffix=.test.sh "$TMP_ROOT/f.XXXXXX")"
write_runtime_suite "$tmp_test" 'skip_case "symlinks unsupported on this platform"'
if out="$(bash "$tmp_test" 2>&1)"; then
  if grep -q '^SKIP:' <<<"$out" && ! grep -q '^DISCRIMINATING SKIP:' <<<"$out"; then
    ok "optional skip_case still passes the suite"
  else
    fail "optional skip_case output unexpected: $out"
  fi
else
  fail "optional skip_case should pass, got: $out"
fi
rm -f "$tmp_test"

test_harness::report
