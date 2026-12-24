#!/usr/bin/env bash
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SELF_DIR/check-silent-skips.sh"

# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh"
# shellcheck source=lib/fixture-tree.sh
. "$SELF_DIR/lib/fixture-tree.sh"

f=""

new_fixture() {
  local -n _nf_out="$1"
  fixture_tree::build "$1" --sut "$SCRIPT" --plugins
  : >"$_nf_out/scripts/silent-skip-exemptions.txt"
}

exempt() {
  printf '%s\n' "$2" >>"$1/scripts/silent-skip-exemptions.txt"
}

hook_file() {
  local fixture="$1" plugin="$2" name="$3" content="$4"
  mkdir -p "$fixture/plugins/$plugin/hooks"
  printf '%s\n' "$content" >"$fixture/plugins/$plugin/hooks/$name"
}

script_test_file() {
  local fixture="$1" name="$2" content="$3"
  mkdir -p "$fixture/scripts"
  printf '%s\n' "$content" >"$fixture/scripts/$name"
}

run_check() (
  cd "$1" && bash scripts/check-silent-skips.sh
)

expect_pass() {
  local out
  if out="$(run_check "$f" 2>&1)"; then ok "$1"; else fail "$1: $out"; fi
}

expect_fail() {
  local label="$1" out rc want
  shift
  out="$(run_check "$f" 2>&1)"
  rc=$?
  if ((rc != 1)); then
    fail "$label: want exit 1, got $rc: $out"
    return
  fi
  for want in "$@"; do
    case "$want" in
      !*) [[ "$out" != *"${want#!}"* ]] ;;
      *) [[ "$out" == *"$want"* ]] ;;
    esac || {
      fail "$label: output breaks '$want': $out"
      return
    }
  done
  ok "$label"
}

new_fixture f
hook_file "$f" alpha check.sh 'command -v jq >/dev/null 2>&1 || exit 0'
expect_fail "same-line silent skip fails with file:line" 'SILENT SKIP: plugins/alpha/hooks/check.sh:1'
rm -rf "$f"

new_fixture f
hook_file "$f" alpha check.sh 'command -v pwsh >/dev/null 2>&1 || emit_skipped'
expect_fail "skip-named-helper guard (|| emit_skipped) fails"
rm -rf "$f"

new_fixture f
hook_file "$f" alpha check.sh '# silent-skip-ok: output discarded by design
command -v jq >/dev/null 2>&1 || exit 0'
expect_fail "a silent-skip-ok comment above a guard does not exempt it" 'SILENT SKIP: plugins/alpha/hooks/check.sh:2'
rm -rf "$f"

new_fixture f
hook_file "$f" alpha check.sh '# silent-skip-ok: fire-and-forget sink — output discarded by the producer,
# so no notice channel exists here.
command -v jq >/dev/null 2>&1 || exit 0'
expect_fail "a silent-skip-ok comment block does not exempt the guard below it"
rm -rf "$f"

new_fixture f
hook_file "$f" alpha check.sh '# silent-skip-ok: covers only the next guard
command -v jq >/dev/null 2>&1 || exit 0
INPUT=$(cat)
command -v gh >/dev/null 2>&1 || exit 0'
exempt "$f" 'plugins/alpha/hooks/check.sh jq  output discarded by design'
expect_fail "an entry exempts only the guard on its own tool" 'check.sh:4' '!check.sh:2'
rm -rf "$f"

new_fixture f
hook_file "$f" alpha check.sh 'command -v jq >/dev/null 2>&1 || exit 0 # silent-skip-ok: sink is fire-and-forget'
expect_fail "a same-line silent-skip-ok comment does not exempt the guard"
rm -rf "$f"

new_fixture f
hook_file "$f" alpha check.sh 'INPUT=$(cat)
command -v jq >/dev/null 2>&1 || exit 0'
exempt "$f" 'plugins/alpha/hooks/check.sh jq  output discarded by design'
expect_pass "a same-line guard listed in the exemption file passes"
rm -rf "$f"

new_fixture f
hook_file "$f" alpha check.sh 'command -v jq >/dev/null 2>&1 || exit 0
INPUT=$(cat)
command -v jq >/dev/null 2>&1 || exit 0'
exempt "$f" 'plugins/alpha/hooks/check.sh jq  output discarded by design'
expect_fail "an entry exempts one guard; a second guard on its tool fails" 'SILENT SKIP: plugins/alpha/hooks/check.sh:3' '!check.sh:1:'
rm -rf "$f"

new_fixture f
hook_file "$f" alpha check.sh 'if ! command -v jq >/dev/null 2>&1; then
  exit 0
fi'
exempt "$f" 'plugins/alpha/hooks/check.sh jq  not-applicable classification, CI is the gate'
expect_pass "a block guard listed in the exemption file passes"
rm -rf "$f"

new_fixture f
hook_file "$f" alpha check.sh 'command -v jq >/dev/null 2>&1 || exit 0'
hook_file "$f" beta check.sh 'command -v jq >/dev/null 2>&1 || exit 0'
exempt "$f" 'plugins/alpha/hooks/check.sh jq  output discarded by design'
expect_fail "an unlisted guard fails while the listed one passes" 'SILENT SKIP: plugins/beta/hooks/check.sh:1' '!plugins/alpha'
rm -rf "$f"

new_fixture f
hook_file "$f" alpha check.sh 'INPUT=$(cat)'
exempt "$f" 'plugins/alpha/hooks/check.sh jq  output discarded by design'
expect_fail "a stale entry whose guard is gone fails" "STALE BASELINE: scripts/silent-skip-exemptions.txt: 'plugins/alpha/hooks/check.sh jq"
rm -rf "$f"

new_fixture f
hook_file "$f" alpha check.sh 'if ! command -v jq >/dev/null 2>&1; then
  hook::emit_skip_notice PostToolUse "alpha: jq missing"
  exit 0
fi'
exempt "$f" 'plugins/alpha/hooks/check.sh jq  output discarded by design'
expect_fail "an entry for a guard that is visible fails as stale" 'STALE BASELINE' '!SILENT SKIP'
rm -rf "$f"

new_fixture f
hook_file "$f" alpha check.sh 'command -v jq >/dev/null 2>&1 || exit 0'
exempt "$f" 'plugins/alpha/hooks/check.sh jq'
expect_fail "an entry with no reason fails" 'no reason'
rm -rf "$f"

new_fixture f
rm -f "$f/scripts/silent-skip-exemptions.txt"
out="$(run_check "$f" 2>&1)"
rc=$?
if ((rc == 2)); then
  ok "a missing exemption file fails closed with exit 2"
else
  fail "a missing exemption file should exit 2, got $rc: $out"
fi
rm -rf "$f"

new_fixture f
hook_file "$f" alpha check.sh 'if ! command -v jq >/dev/null 2>&1; then
  exit 0
fi'
expect_fail "silent block skip fails" 'silent block skip'
rm -rf "$f"

new_fixture f
hook_file "$f" alpha check.sh 'if ! command -v jq >/dev/null 2>&1; then
  echo "alpha: jq not found — advisory disabled" >&2
  exit 0
fi'
expect_fail "block skip with bare stderr notice fails" 'silent block skip'
rm -rf "$f"

new_fixture f
hook_file "$f" alpha check.sh 'if ! command -v actionlint >/dev/null 2>&1; then
  hook::emit_skip_notice PostToolUse "alpha: actionlint not found — lint skipped"
  exit 0
fi'
expect_pass "block skip with hook::emit_skip_notice passes"
rm -rf "$f"

new_fixture f
hook_file "$f" alpha check.sh 'if ! command -v jq >/dev/null 2>&1; then
  # silent-skip-ok: not-applicable classification, CI is the gate
  exit 0
fi'
expect_fail "an in-block silent-skip-ok comment does not exempt the block"
rm -rf "$f"

new_fixture f
hook_file "$f" alpha check.sh 'if ! command -v jq >/dev/null 2>&1; then
  if [[ -n "${VERBOSE:-}" ]]; then
    true
  fi
  exit 0
fi'
expect_fail "nested-if silent block still fails (fi matching is depth-aware)"
rm -rf "$f"

new_fixture f
hook_file "$f" alpha check.sh 'command -v cygpath >/dev/null 2>&1 || return 1
command -v "$bin" >/dev/null 2>&1 || continue
if command -v perl >/dev/null 2>&1; then
  true
fi'
expect_pass "return 1 / continue / positive-form guards never flagged"
rm -rf "$f"

new_fixture f
hook_file "$f" alpha hook-utils.sh 'command -v jq >/dev/null 2>&1 || return 0'
hook_file "$f" alpha hook-telemetry.sh 'command -v jq >/dev/null 2>&1 || return 0'
hook_file "$f" alpha hook-path.sh 'command -v realpath >/dev/null 2>&1 || return 1'
hook_file "$f" alpha check.test.sh 'command -v jq >/dev/null 2>&1 || exit 0'
expect_pass "hook-utils.sh, focused hook-*.sh modules, and *.test.sh are excluded from the scan"
rm -rf "$f"

new_fixture f
script_test_file "$f" demo.test.sh 'ok "skip historical proof (deadbeef not in this clone)"'
expect_fail "scripts/*.test.sh ok \"skip ...\" fails with file:line" 'SILENT SKIP: scripts/demo.test.sh:1' 'skip scored as PASS'
rm -rf "$f"

new_fixture f
script_test_file "$f" demo.test.sh 'if anchor_missing; then ok "skip historical proof"; fi'
expect_fail "inline then ok \"skip ...\" fails with file:line" 'SILENT SKIP: scripts/demo.test.sh:1' 'skip scored as PASS'
rm -rf "$f"

new_fixture f
script_test_file "$f" demo.test.sh "$(printf '%s\n' \
  '# silent-skip-ok: shallow clone lacks the historical anchor' \
  'ok "skip historical proof (deadbeef not in this clone)"')"
expect_fail "a silent-skip-ok comment does not exempt scripts/*.test.sh ok \"skip ...\""
rm -rf "$f"

new_fixture f
script_test_file "$f" demo.test.sh 'ok "skip historical proof" # silent-skip-ok: declared soft path'
expect_fail "a same-line silent-skip-ok comment does not exempt ok \"skip ...\""
rm -rf "$f"

new_fixture f
script_test_file "$f" demo.test.sh "$(printf '%s\n' \
  'anchor_missing || return' \
  'ok "skip historical proof (deadbeef not in this clone)"')"
exempt "$f" 'scripts/demo.test.sh "skip historical proof (deadbeef not in this clone)"  shallow clone lacks the historical anchor'
expect_pass "a listed scripts/*.test.sh ok \"skip ...\" passes"
rm -rf "$f"

new_fixture f
script_test_file "$f" demo.test.sh 'ok "skip other proof"'
exempt "$f" 'scripts/demo.test.sh "skip historical proof"  shallow clone lacks the historical anchor'
expect_fail "an ok \"skip ...\" entry matches its message exactly, and an unmatched one is stale" 'SILENT SKIP: scripts/demo.test.sh:1' 'STALE BASELINE'
rm -rf "$f"

new_fixture f
script_test_file "$f" demo.test.sh "$(printf '%s\n' \
  'ok "skip-named-helper guard (|| emit_skipped) fails"' \
  'ok "same-line silent skip fails with file:line"' \
  'ok "repository baseline passes --check"')"
expect_pass "ok messages that mention skip without scoring a skip pass"
rm -rf "$f"

new_fixture f
expect_pass "empty tree passes"
rm -rf "$f"

for program in silent-hook-skips.awk skip-scored-as-pass.awk; do
  new_fixture f
  hook_file "$f" alpha check.sh 'exit 0'
  script_test_file "$f" demo.test.sh 'exit 0'
  rm "$f/scripts/lib/$program"
  out="$(run_check "$f" 2>&1)" && rc=0 || rc=$?
  if [[ "$rc" -eq 2 && "$out" == *"scripts/lib/$program failed; nothing was checked"* ]]; then
    ok "a scan that cannot read $program exits 2"
  else
    fail "a scan that cannot read $program must exit 2, got rc=$rc: $out"
  fi
  rm -rf "$f"
done

test_harness::report
