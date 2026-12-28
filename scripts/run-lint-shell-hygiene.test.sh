#!/usr/bin/env bash
# test-scope: scripts/run-lint-shell-hygiene.sh scripts/lib/hygiene-runner.sh scripts/lib/merge-group-diff.sh scripts/aggregate-hygiene-results.sh scripts/lib/ci-gh-read.sh
set -uo pipefail

unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$ROOT/scripts/run-lint-shell-hygiene.sh"

# shellcheck source=lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP_ROOT="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP_ROOT"' EXIT

gates="$(bash "$SCRIPT" --list-gates)"
if grep -qx 'killswitch-hoist' <<<"$gates" && grep -qx 'fixture-git-isolation' <<<"$gates" && grep -qx 'test-tmp-cleanup' <<<"$gates"; then
  ok "--list-gates includes expected shell hygiene gates"
else
  bad "--list-gates includes expected shell hygiene gates" "$gates"
fi

out_dir="$TMP_ROOT/hygiene"
out="$(HYGIENE_OUTPUT_DIR="$out_dir" GITHUB_STEP_SUMMARY="$TMP_ROOT/summary.md" \
  DIFF_BASE="HEAD" LINT_SHELL_HYGIENE_ONLY="fixture-git-isolation" bash "$SCRIPT" 2>&1)" && rc=0 || rc=$?
if [[ "$rc" -eq 0 && -f "$out_dir/fixture-git-isolation.log" ]]; then
  ok "running a single passing gate succeeds and captures its log"
else
  bad "running a single passing gate succeeds and captures its log" "rc=$rc out=$out"
fi

: >"$TMP_ROOT/summary.md"
out="$(HYGIENE_OUTPUT_DIR="$out_dir" GITHUB_STEP_SUMMARY="$TMP_ROOT/summary.md" \
  LINT_SHELL_HYGIENE_ONLY="nonexistent-gate" bash "$SCRIPT" 2>&1)" && rc=0 || rc=$?
if [[ "$rc" -ne 0 && "$out" == *"::error title=nonexistent-gate failed::"* ]] && grep -q '### `nonexistent-gate` failed' "$TMP_ROOT/summary.md"; then
  ok "a failing gate exits non-zero and emits per-gate annotation and job summary"
else
  bad "a failing gate exits non-zero and emits per-gate annotation and job summary" "rc=$rc out=$out"
fi

out="$(bash "$SCRIPT" --bogus 2>&1)" && rc=0 || rc=$?
if [[ "$rc" -eq 2 ]]; then
  ok "unknown CLI flag exits 2"
else
  bad "unknown CLI flag exits 2" "rc=$rc out=$out"
fi

mg_repo="$TMP_ROOT/mg-repo"
mkdir -p "$mg_repo/scripts/lib"
cp "$SCRIPT" "$ROOT/scripts/aggregate-hygiene-results.sh" "$mg_repo/scripts/"
cp "$ROOT"/scripts/lib/{hygiene-runner.sh,hygiene-output-tail.awk,merge-group-diff.sh} "$mg_repo/scripts/lib/"
cat >"$mg_repo/scripts/check-fixture-git-isolation.sh" <<'EOF'
#!/usr/bin/env bash
printf 'scanned\n' >>"${GATE_LOG:?}"
EOF
chmod +x "$mg_repo/scripts/check-fixture-git-isolation.sh"
git -C "$mg_repo" init -q -b main
mg_commit() {
  git -C "$mg_repo" add -A
  git -C "$mg_repo" -c user.name=test -c user.email=test@example.com -c commit.gpgsign=false commit -q -m "$1"
}
mg_commit base
mg_scans_after_adding() {
  local base
  base="$(git -C "$mg_repo" rev-parse HEAD)"
  printf 'x\n' >"$mg_repo/$1"
  mg_commit "add $1"
  : >"$TMP_ROOT/mg-gate.log"
  GATE_LOG="$TMP_ROOT/mg-gate.log" HYGIENE_OUTPUT_DIR="$TMP_ROOT/mg-out" GITHUB_STEP_SUMMARY="$TMP_ROOT/mg-summary.md" \
    GITHUB_EVENT_NAME=merge_group DIFF_BASE="$base" LINT_SHELL_HYGIENE_ONLY="fixture-git-isolation" \
    bash "$mg_repo/scripts/run-lint-shell-hygiene.sh" >/dev/null 2>&1 || return 2
  grep -qx scanned "$TMP_ROOT/mg-gate.log"
}
mg_scans_after_adding notes.md && rc=0 || rc=$?
if [[ "$rc" -eq 1 ]]; then
  ok "merge_group skips fixture-git-isolation when no test file changed"
else
  bad "merge_group skips fixture-git-isolation when no test file changed" "rc=$rc"
fi
for mg_file in added.test.sh test_added.py added.test.mjs added.test.js added.test.cjs added.test.ts; do
  if mg_scans_after_adding "$mg_file"; then
    ok "merge_group runs fixture-git-isolation when $mg_file changes"
  else
    bad "merge_group runs fixture-git-isolation when $mg_file changes"
  fi
done

test_harness::report
