#!/usr/bin/env bash
# test-scope: scripts/ci-prepare-formal-skills.sh scripts/ci-check-formal-skills.sh .github/workflows/pr-require-checks.yml plugins/formal-verification/scripts/check.mjs plugins/formal-verification/scripts/settings.mjs plugins/formal-verification/lib/config-cascade.mjs plugins/formal-verification/lib/yaml-subset.mjs plugins/formal-verification/defaults.json plugins/formal-verification/schemas/formal-verification.schema.json scripts/plugin-bundles.d/contracts.txt
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SUT="$ROOT/scripts/ci-prepare-formal-skills.sh"

# shellcheck source=lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"
# shellcheck source=test-git-helpers.sh
. "$ROOT/scripts/test-git-helpers.sh"

TMP_ROOT="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP_ROOT"' EXIT

SEED="$TMP_ROOT/seed"
ORIGIN="$TMP_ROOT/origin.git"
BASE="$TMP_ROOT/base"
TARGET="$TMP_ROOT/formal-skills"

mkdir -p "$SEED/scripts/skills/formal-demo" "$SEED/other"
git_init_test_repo "$SEED" || {
  fail "fixture: init seed"
  test_harness::report
  exit 1
}
printf 'base\n' >"$SEED/other/file.txt"
printf -- '---\nname: formal-demo\ndescription: demo\n---\n' >"$SEED/scripts/skills/formal-demo/SKILL.md"
git_test_config "$SEED" add -A
git_test_config "$SEED" commit -qm "c1"
git_test_config "$SEED" branch -qM main
C1="$(git_test_config "$SEED" rev-parse HEAD)"

printf 'base2\n' >"$SEED/other/file.txt"
git_test_config "$SEED" commit -qam "c2"
MAIN_TIP="$(git_test_config "$SEED" rev-parse HEAD)"

git_test_config "$SEED" checkout -qb feat/pr
printf 'updated\n' >>"$SEED/scripts/skills/formal-demo/SKILL.md"
git_test_config "$SEED" commit -qam "pr-commit"
PR_SHA="$(git_test_config "$SEED" rev-parse HEAD)"
git_test_config "$SEED" checkout -q main

git_test_config "$TMP_ROOT" clone -q --mirror "$SEED" "$ORIGIN"
git_test_config "$ORIGIN" config uploadpack.allowFilter true
git_test_config "$ORIGIN" config uploadpack.allowAnySHA1InWant true

git_test_config "$TMP_ROOT" clone -q --depth=1 --branch main "file://$ORIGIN" "$BASE"
git_test_config "$BASE" checkout -q --detach "$MAIN_TIP"

out="$(BASE_DIR="$BASE" TARGET_DIR="$TARGET" TARGET_SHA="$PR_SHA" DEFAULT_BRANCH=main bash "$SUT" 2>&1)" && rc=0 || rc=$?
if [[ "$rc" -eq 0 ]]; then
  ok "materializes sparse formal-skills worktree from shallow .base checkout"
else
  fail "expected rc=0, got rc=$rc out='$out'"
fi

if [[ -f "$TARGET/scripts/skills/formal-demo/SKILL.md" ]] && grep -qxF "updated" "$TARGET/scripts/skills/formal-demo/SKILL.md"; then
  ok "checks out scripts/skills from target commit"
else
  fail "missing or stale scripts/skills/formal-demo/SKILL.md in $TARGET"
fi

if [[ -e "$TARGET/other/file.txt" ]]; then
  fail "unexpected non-skill file checked out in $TARGET"
else
  ok "sparse-checkout excludes paths outside /scripts/skills/"
fi

if GIT_NO_LAZY_FETCH=1 git_test_config "$TARGET" merge-base --is-ancestor "$C1" "refs/remotes/origin/main" &&
  GIT_NO_LAZY_FETCH=1 git_test_config "$TARGET" merge-base --is-ancestor "$C1" HEAD; then
  ok "unshallowed history resolves ancestors and refs/remotes/origin/main without lazy fetch"
else
  fail "ancestor or origin/main resolution failed under GIT_NO_LAZY_FETCH=1"
fi

check_out="$(BASE_DIR="$ROOT" TARGET_DIR="$TARGET" DEFAULT_BRANCH=main bash "$ROOT/scripts/ci-check-formal-skills.sh" 2>&1 || true)"
if [[ "$check_out" != *"not a git work tree"* && "$check_out" != *"does not resolve to a commit here"* && "$check_out" != *"ERR_MODULE_NOT_FOUND"* && "$check_out" != *"Cannot find module"* ]]; then
  ok "ci-check-formal-skills.sh accepts the materialized worktree and default-ref"
else
  fail "ci-check-formal-skills.sh rejected materialized worktree: $check_out"
fi

out="$(BASE_DIR="$BASE" TARGET_DIR="$TARGET" TARGET_SHA="not-a-sha" DEFAULT_BRANCH=main bash "$SUT" 2>&1)" && rc=0 || rc=$?
if [[ "$rc" -ne 0 && "$out" == *"is not a 40-hex SHA"* ]]; then
  ok "rejects non-40-hex target SHA"
else
  fail "expected rejection for non-40-hex SHA, got rc=$rc out='$out'"
fi

out="$(BASE_DIR="$TMP_ROOT/missing" TARGET_DIR="$TARGET" TARGET_SHA="$PR_SHA" DEFAULT_BRANCH=main bash "$SUT" 2>&1)" && rc=0 || rc=$?
if [[ "$rc" -ne 0 && "$out" == *"requires an existing git checkout"* ]]; then
  ok "fails closed when .base checkout is missing"
else
  fail "expected fail-closed on missing .base, got rc=$rc out='$out'"
fi

test_harness::report
