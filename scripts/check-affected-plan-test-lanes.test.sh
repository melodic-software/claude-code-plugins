#!/usr/bin/env bash
# test-scope: scripts/check-affected.sh scripts/plan-test-lanes.sh
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh" || exit 2
# shellcheck source=test-git-helpers.sh
. "$SELF_DIR/test-git-helpers.sh" || exit 2
# shellcheck source=lib/fixture-tree.sh
. "$SELF_DIR/lib/fixture-tree.sh" || exit 2

unset CI STANDARDS_DIR CHECK_DATA_ROOT
tmp="$(mktemp -d)" || exit 2
trap 'rm -rf "$tmp"' EXIT

install_noop_stubs() {
  local dir="$1" s
  mkdir -p "$dir/scripts/lib" "$dir/plugins/code-metrics/skills/audit/scripts"
  cp "$SELF_DIR/lib/run-checks-excludes.sh" "$dir/scripts/lib/"
  echo '{}' >"$dir/automation.json"
  for s in check-shell-portability check-changelog-fragments check-stale-base-overlap \
    check-spoke-plugin-root check-as-of-recheck check-cost-figures check-cross-plugin-source-drift \
    check-org-repo-tokens check-plugin-imports check-token-literals check-changelog-parity \
    check-changed-skills check-comment-hygiene setup-env; do
    printf '#!/usr/bin/env bash\nexit 0\n' >"$dir/scripts/$s.sh"
  done
  printf '#!/usr/bin/env bash\nexit 0\n' >"$dir/plugins/code-metrics/skills/audit/scripts/audit-size.sh"
  chmod +x "$dir"/scripts/*.sh "$dir/plugins/code-metrics/skills/audit/scripts/audit-size.sh"
}

repo="$tmp/repo"
mkdir -p "$repo/scripts"
git_init_test_repo "$repo" || exit 2
install_noop_stubs "$repo"
cp "$SELF_DIR/check-affected.sh" "$SELF_DIR/check-affected-gates.txt" "$repo/scripts/"
printf '#!/usr/bin/env bash\nexit 0\n' >"$repo/scripts/affected-tests.sh"
cat >"$repo/scripts/plan-test-lanes.sh" <<'STUB'
#!/usr/bin/env bash
[[ -z "${STUB_PLAN_ARGS_LOG:-}" ]] || printf '%s\n' "$*" >"$STUB_PLAN_ARGS_LOG"
[[ -z "${STUB_PLAN_MSG:-}" ]] || echo "$STUB_PLAN_MSG" >&2
exit "${STUB_PLAN_RC:-0}"
STUB
chmod +x "$repo/scripts/affected-tests.sh" "$repo/scripts/plan-test-lanes.sh"

git_test_config "$repo" add -A
git_test_config "$repo" commit -q -m base
git_test_config "$repo" branch -q base
printf 'change\n' >"$repo/notes.txt"
git_test_config "$repo" add notes.txt
git_test_config "$repo" commit -q -m change

run_stub() {
  local -a envs=()
  while [[ "$1" != -- ]]; do
    envs+=("$1")
    shift
  done
  shift
  RC=0
  (cd "$repo" && env ${envs[@]+"${envs[@]}"} bash scripts/check-affected.sh --no-fetch --base base "$@" >/dev/null 2>"$tmp/err") || RC=$?
  ERR="$(cat "$tmp/err")"
}

run_stub STUB_PLAN_ARGS_LOG="$tmp/plan.args" --
if [[ "$RC" -eq 0 ]] && [[ "$(cat "$tmp/plan.args")" == "-- notes.txt" ]]; then
  ok "check-affected invokes plan-test-lanes.sh -- <committed paths> and passes on rc=0"
else
  fail "plan-test-lanes pass case failed (rc=$RC, args=$(cat "$tmp/plan.args" 2>/dev/null), err=$ERR)"
fi

run_stub STUB_PLAN_RC=2 STUB_PLAN_MSG="plan-test-lanes: scripts/unwrapped.test.mjs is a selected Node suite that no lane runs: it has no sibling .test.sh and no Node package in the test-node lane holds it" --
if [[ "$RC" -eq 1 && "$ERR" == *"FAIL plan-test-lanes"* && "$ERR" == *"is a selected Node suite that no lane runs"* ]]; then
  ok "check-affected fails plan-test-lanes when plan-test-lanes.sh rejects an unwrapped Node suite"
else
  fail "expected FAIL plan-test-lanes on unwrapped suite (rc=$RC, err=$ERR)"
fi

run_stub STUB_PLAN_RC=2 STUB_PLAN_MSG="plan-test-lanes: listing the Python suites failed" --
if [[ "$RC" -eq 0 && "$ERR" == *"SKIP plan-test-lanes (could not run"* ]]; then
  ok "check-affected skips plan-test-lanes on non-policy exit 2 errors"
else
  fail "expected SKIP plan-test-lanes on infra exit 2 (rc=$RC, err=$ERR)"
fi

real_repo=""
fixture_tree::build real_repo --sut plan-test-lanes.sh --sut affected-tests.sh --sut run-plugin-tests.sh \
  --git --label plan-lanes-e2e || {
  fail "fixture_tree::build failed"
  test_harness::report
  exit 1
}
install_noop_stubs "$real_repo"
cp "$SELF_DIR/check-affected.sh" "$SELF_DIR/check-affected-gates.txt" "$real_repo/scripts/"
printf 'README.md\n' >"$real_repo/scripts/affected-tests-no-suite.txt"
printf 'plugins/miro/server plugins/miro/\n' >"$real_repo/scripts/node-subprojects.txt"
printf '.github/scripts/lib\n' >"$real_repo/scripts/outside-node-packages.txt"
printf 'plugins/fx/evals/fixtures/\n' >"$real_repo/scripts/outside-node-exclusions.txt"
printf '# seconds\nscripts/seed.test.sh 5\n' >"$real_repo/scripts/suite-seconds.txt"
printf '# job key\nwin-a scripts/seed.test.sh\n' >"$real_repo/scripts/test-windows-plan.txt"
: >"$real_repo/scripts/test-windows-inert-paths.txt"
: >"$real_repo/scripts/run-python-tests-serial.txt"
: >"$real_repo/scripts/python-in-bash-wrappers.txt"
: >"$real_repo/scripts/run-plugin-tests-serial.txt"
mkdir -p "$real_repo/lib"
printf 'widget() { :; }\n' >"$real_repo/lib/widget.sh"
cat >"$real_repo/scripts/sync-widget.sh" <<'EOF'
#!/usr/bin/env bash
[ "$1" = --print-manifest ] && printf 'src\tlib/widget.sh\n'
EOF
printf '#!/usr/bin/env bash\necho ok\n' >"$real_repo/scripts/seed.test.sh"
chmod +x "$real_repo/scripts/seed.test.sh" "$real_repo/scripts/sync-widget.sh"
git_test_config "$real_repo" add -A
git_test_config "$real_repo" commit -q -m base
git_test_config "$real_repo" branch -q base
git_test_config "$real_repo" checkout -q -b topic

cat >"$real_repo/scripts/e2e-unwrapped.test.mjs" <<'EOF'
import assert from "node:assert/strict";
import { test } from "node:test";

test("passes", () => {
  assert.equal(1, 1);
});
EOF
git_test_config "$real_repo" add scripts/e2e-unwrapped.test.mjs
git_test_config "$real_repo" commit -q -m "add unwrapped node suite"

RC=0
(cd "$real_repo" && bash scripts/check-affected.sh --no-fetch --base base >/dev/null 2>"$tmp/e2e.err") || RC=$?
ERR="$(cat "$tmp/e2e.err")"
if [[ "$RC" -eq 1 && "$ERR" == *"FAIL plan-test-lanes"* && "$ERR" == *"scripts/e2e-unwrapped.test.mjs is a selected Node suite that no lane runs"* ]]; then
  ok "end-to-end check-affected.sh + real plan-test-lanes.sh catches an unwrapped .test.mjs locally"
else
  fail "e2e unwrapped .test.mjs was not caught by plan-test-lanes (rc=$RC, err=$ERR)"
fi

cat >"$real_repo/scripts/e2e-unwrapped.test.sh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
node scripts/node-test.mjs scripts/e2e-unwrapped.test.mjs
EOF
chmod +x "$real_repo/scripts/e2e-unwrapped.test.sh"

RC=0
(cd "$real_repo" && bash scripts/check-affected.sh --no-fetch --base base >/dev/null 2>"$tmp/e2e-uncommitted.err") || RC=$?
ERR="$(cat "$tmp/e2e-uncommitted.err")"
if [[ "$RC" -eq 0 && "$ERR" == *"SKIP plan-test-lanes (uncommitted planner inputs"* ]]; then
  ok "end-to-end check-affected.sh skips plan-test-lanes when a sibling .test.sh wrapper is uncommitted"
else
  fail "expected SKIP plan-test-lanes for uncommitted sibling wrapper (rc=$RC, err=$ERR)"
fi

git_test_config "$real_repo" add scripts/e2e-unwrapped.test.sh
git_test_config "$real_repo" commit -q -m "add sibling .test.sh wrapper"

cat >"$real_repo/scripts/untracked-scratch.test.mjs" <<'EOF'
export const scratch = 1;
EOF
RC=0
(cd "$real_repo" && bash scripts/check-affected.sh --no-fetch --base base >/dev/null 2>"$tmp/e2e-pass.err") || RC=$?
ERR="$(cat "$tmp/e2e-pass.err")"
if [[ "$RC" -eq 0 && "$ERR" != *"FAIL plan-test-lanes"* && "$ERR" != *"SKIP plan-test-lanes"* ]]; then
  ok "end-to-end check-affected.sh + real plan-test-lanes.sh passes once the sibling .test.sh wrapper is added and ignores untracked .test.mjs"
else
  fail "e2e wrapped .test.mjs failed or skipped plan-test-lanes (rc=$RC, err=$ERR)"
fi

test_harness::report
