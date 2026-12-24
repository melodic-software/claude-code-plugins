#!/usr/bin/env bash
# test-scope: .github/scripts/pr-require-checks/select-changed-suites.sh scripts/lib/merge-group-diff.sh
set -uo pipefail

unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SELF_DIR/../../.." && pwd)"
SCRIPT="$SELF_DIR/select-changed-suites.sh"

# shellcheck source=scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT

mkdir -p "$TMP/repo/scripts/lib" "$TMP/rt"
cp "$ROOT/scripts/lib/merge-group-diff.sh" "$TMP/repo/scripts/lib/"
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

mg_repo="$TMP/mg-repo"
mkdir -p "$mg_repo/scripts/lib" "$mg_repo/plugins/demo" "$mg_repo/.github/workflows"
cp "$TMP/repo/scripts/selection-audit.sh" "$mg_repo/scripts/selection-audit.sh"
cp "$ROOT/scripts/lib/merge-group-diff.sh" "$mg_repo/scripts/lib/"
printf 'v1\n' >"$mg_repo/plugins/demo/code.sh"
printf 'sel\n' >"$mg_repo/scripts/affected-tests.sh"
printf 'plan\n' >"$mg_repo/scripts/plan-test-lanes.sh"
git -C "$mg_repo" init -q -b main
git -C "$mg_repo" add -A
git -C "$mg_repo" -c user.name=test -c user.email=test@example.com -c commit.gpgsign=false commit -q -m "base"
mg_base="$(git -C "$mg_repo" rev-parse HEAD)"

printf 'v2\n' >"$mg_repo/plugins/demo/code.sh"
git -C "$mg_repo" add plugins/demo/code.sh
git -C "$mg_repo" -c user.name=test -c user.email=test@example.com -c commit.gpgsign=false commit -q -m "plugin change"

run_mg_case() {
  : >"$TMP/out"
  : >"$TMP/args"
  (
    cd "$mg_repo" || exit 1
    ARGS_LOG="$TMP/args" RUNNER_TEMP="$TMP/rt" GITHUB_OUTPUT="$TMP/out" bash "$SCRIPT"
  )
}

out="$(GITHUB_EVENT_NAME=merge_group STUB_SUITES=$'a.test.sh\n' DIFF_BASE="$mg_base" DOCS_ONLY="false" run_mg_case 2>&1)"
rc=$?
if [[ "$rc" -eq 0 && ! -s "$TMP/args" ]] &&
  grep -qxF 'any=false' "$TMP/out" &&
  grep -qxF 'list=[]' "$TMP/out"; then
  ok "merge_group skips Verify Test Scope when only non-infra plugin files changed"
else
  bad "merge_group skips Verify Test Scope when only non-infra plugin files changed" "rc=$rc args=$(cat "$TMP/args") out=$(cat "$TMP/out") stdout=$out"
fi

out="$(GITHUB_EVENT_NAME=pull_request STUB_SUITES=$'a.test.sh\n' DIFF_BASE="$mg_base" DOCS_ONLY="false" run_mg_case 2>&1)"
rc=$?
if [[ "$rc" -eq 0 ]] &&
  grep -qxF "changed --base $mg_base" "$TMP/args" &&
  grep -qxF 'any=true' "$TMP/out" &&
  grep -qxF 'list=["a.test.sh"]' "$TMP/out"; then
  ok "pull_request keeps full Verify Test Scope on the same plugin diff"
else
  bad "pull_request keeps full Verify Test Scope on the same plugin diff" "rc=$rc args=$(cat "$TMP/args") out=$(cat "$TMP/out") stdout=$out"
fi

out="$(GITHUB_EVENT_NAME=merge_group STUB_SUITES=$'a.test.sh\n' DIFF_BASE="0000000000000000000000000000000000000000" DOCS_ONLY="false" run_mg_case 2>&1)"
rc=$?
if [[ "$rc" -eq 0 ]] &&
  grep -qxF 'changed --base 0000000000000000000000000000000000000000' "$TMP/args" &&
  grep -qxF 'any=true' "$TMP/out"; then
  ok "merge_group fails closed and runs Verify Test Scope when git diff cannot resolve DIFF_BASE"
else
  bad "merge_group fails closed and runs Verify Test Scope when git diff cannot resolve DIFF_BASE" "rc=$rc args=$(cat "$TMP/args") out=$(cat "$TMP/out") stdout=$out"
fi

printf 'plan v2\n' >"$mg_repo/scripts/plan-test-lanes.sh"
git -C "$mg_repo" add scripts/plan-test-lanes.sh
git -C "$mg_repo" -c user.name=test -c user.email=test@example.com -c commit.gpgsign=false commit -q -m "plan-only change"

out="$(GITHUB_EVENT_NAME=merge_group STUB_SUITES=$'a.test.sh\n' DIFF_BASE="$mg_base" DOCS_ONLY="false" run_mg_case 2>&1)"
rc=$?
if [[ "$rc" -eq 0 && ! -s "$TMP/args" ]] &&
  grep -qxF 'any=false' "$TMP/out" &&
  grep -qxF 'list=[]' "$TMP/out"; then
  ok "merge_group skips Verify Test Scope when only scripts/plan-test-lanes.sh changes"
else
  bad "merge_group skips Verify Test Scope when only scripts/plan-test-lanes.sh changes" "rc=$rc args=$(cat "$TMP/args") out=$(cat "$TMP/out") stdout=$out"
fi

printf 'sel v2\n' >"$mg_repo/scripts/affected-tests.sh"
git -C "$mg_repo" add scripts/affected-tests.sh
git -C "$mg_repo" -c user.name=test -c user.email=test@example.com -c commit.gpgsign=false commit -q -m "affected-tests change"

out="$(GITHUB_EVENT_NAME=merge_group STUB_SUITES=$'a.test.sh\n' DIFF_BASE="$mg_base" DOCS_ONLY="false" run_mg_case 2>&1)"
rc=$?
if [[ "$rc" -eq 0 ]] &&
  grep -qxF "changed --base $mg_base" "$TMP/args" &&
  grep -qxF 'any=true' "$TMP/out" &&
  grep -qxF 'list=["a.test.sh"]' "$TMP/out"; then
  ok "merge_group runs Verify Test Scope when scripts/affected-tests.sh changes"
else
  bad "merge_group runs Verify Test Scope when scripts/affected-tests.sh changes" "rc=$rc args=$(cat "$TMP/args") out=$(cat "$TMP/out") stdout=$out"
fi

mg_base2="$(git -C "$mg_repo" rev-parse HEAD)"
printf 'lib v1\n' >"$mg_repo/scripts/lib/changed-files.sh"
git -C "$mg_repo" add scripts/lib/changed-files.sh
git -C "$mg_repo" -c user.name=test -c user.email=test@example.com -c commit.gpgsign=false commit -q -m "changed-files lib change"
out="$(GITHUB_EVENT_NAME=merge_group STUB_SUITES=$'a.test.sh\n' DIFF_BASE="$mg_base2" DOCS_ONLY="false" run_mg_case 2>&1)"
rc=$?
if [[ "$rc" -eq 0 ]] &&
  grep -qxF "changed --base $mg_base2" "$TMP/args" &&
  grep -qxF 'any=true' "$TMP/out" &&
  grep -qxF 'list=["a.test.sh"]' "$TMP/out"; then
  ok "merge_group runs Verify Test Scope when sourced scripts/lib/changed-files.sh changes"
else
  bad "merge_group runs Verify Test Scope when sourced scripts/lib/changed-files.sh changes" "rc=$rc args=$(cat "$TMP/args") out=$(cat "$TMP/out") stdout=$out"
fi

printf 'awk -f lib/importers.awk\n' >"$mg_repo/scripts/affected-tests.sh"
printf 'v1\n' >"$mg_repo/scripts/lib/importers.awk"
git -C "$mg_repo" add scripts
git -C "$mg_repo" -c user.name=test -c user.email=test@example.com -c commit.gpgsign=false commit -q -m "selector program"
mg_base4="$(git -C "$mg_repo" rev-parse HEAD)"
printf 'v2\n' >"$mg_repo/scripts/lib/importers.awk"
git -C "$mg_repo" add scripts
git -C "$mg_repo" -c user.name=test -c user.email=test@example.com -c commit.gpgsign=false commit -q -m "selector program only"
GITHUB_EVENT_NAME=merge_group STUB_SUITES=$'a.test.sh\n' DIFF_BASE="$mg_base4" DOCS_ONLY="false" run_mg_case >/dev/null 2>&1
rc=$?
if [[ "$rc" -eq 0 ]] && grep -qxF 'any=true' "$TMP/out"; then
  ok "merge_group runs Verify Test Scope when only a program that affected-tests.sh reads changes"
else
  bad "merge_group runs Verify Test Scope when only a program that affected-tests.sh reads changes" "rc=$rc out=$(cat "$TMP/out")"
fi

test_harness::report
