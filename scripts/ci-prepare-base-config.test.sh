#!/usr/bin/env bash
# test-scope: scripts/ci-prepare-base-config.sh .github/workflows/pr-require-checks.yml
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SUT="$ROOT/scripts/ci-prepare-base-config.sh"

# shellcheck source=lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"
# shellcheck source=test-git-helpers.sh
. "$ROOT/scripts/test-git-helpers.sh"

TMP_ROOT="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP_ROOT"' EXIT

SEED="$TMP_ROOT/seed"
ORIGIN="$TMP_ROOT/origin.git"
BASE="$TMP_ROOT/base"
TARGET="$TMP_ROOT/base-config"

mkdir -p "$SEED/docs/conventions" "$SEED/.github/scripts/pr-merge"
git_init_test_repo "$SEED" || {
  fail "fixture: init seed"
  test_harness::report
  exit 1
}
printf 'tracker: {}\n' >"$SEED/docs/conventions/work-items.yaml"
printf 'export const ok = true;\n' >"$SEED/.github/scripts/pr-merge/merge-holds.mjs"
printf '[["**/CODEOWNERS", "trust"]]\n' >"$SEED/.github/scripts/pr-merge/hold-path-classes.json"
printf 'merge:\n  lane-prs: native\n' >"$SEED/docs/conventions/pr-pipeline.yaml"
printf 'ignored\n' >"$SEED/unrelated.txt"
git_test_config "$SEED" add -A
git_test_config "$SEED" commit -qm "base"
git_test_config "$SEED" branch -qM main
BASE_SHA="$(git_test_config "$SEED" rev-parse HEAD)"

printf 'next\n' >"$SEED/docs/conventions/source-control.yaml"
git_test_config "$SEED" add -A
git_test_config "$SEED" commit -qm "tip"

git_test_config "$TMP_ROOT" clone -q --mirror "$SEED" "$ORIGIN"
git_test_config "$ORIGIN" config uploadpack.allowAnySHA1InWant true
git_test_config "$TMP_ROOT" clone -q --depth=1 --branch main "file://$ORIGIN" "$BASE"

out="$(BASE_DIR="$BASE" BASE_SHA="$BASE_SHA" TARGET_DIR="$TARGET" bash "$SUT" 2>&1)" && rc=0 || rc=$?
if [[ "$rc" -eq 0 ]]; then
  ok "materializes hold-config files at BASE_SHA reusing .base checkout"
else
  fail "expected rc=0, got rc=$rc out='$out'"
fi

if [[ -f "$TARGET/docs/conventions/work-items.yaml" && -f "$TARGET/.github/scripts/pr-merge/merge-holds.mjs" && -f "$TARGET/.github/scripts/pr-merge/hold-path-classes.json" && -f "$TARGET/docs/conventions/pr-pipeline.yaml" && ! -e "$TARGET/docs/conventions/source-control.yaml" && ! -e "$TARGET/unrelated.txt" ]]; then
  ok "extracts present hold-config files at BASE_SHA and skips absent or unrelated paths"
else
  fail "unexpected file set in $TARGET"
fi

TARGET_FALLBACK="$TMP_ROOT/base-config-fallback"
out="$(BASE_DIR="$TMP_ROOT/no-base" REPO_URL="file://$ORIGIN" GH_TOKEN="stub-token" BASE_SHA="$BASE_SHA" TARGET_DIR="$TARGET_FALLBACK" bash "$SUT" 2>&1)" && rc=0 || rc=$?
if [[ "$rc" -eq 0 && -f "$TARGET_FALLBACK/.github/scripts/pr-merge/merge-holds.mjs" && -f "$TARGET_FALLBACK/.github/scripts/pr-merge/hold-path-classes.json" ]]; then
  ok "falls back to bare fetch via REPO_URL when .base is absent and accepts GH_TOKEN"
else
  fail "fallback failed: rc=$rc out='$out'"
fi

if ! grep -q 'stub-token' "$BASE/.git/config"; then
  ok "does not persist GH_TOKEN in .base/.git/config"
else
  fail "GH_TOKEN leaked into .base/.git/config"
fi

out="$(BASE_DIR="$BASE" BASE_SHA="main" TARGET_DIR="$TARGET" bash "$SUT" 2>&1)" && rc=0 || rc=$?
if [[ "$rc" -ne 0 && "$out" == *"is not a 40-hex SHA"* ]]; then
  ok "rejects non-SHA BASE_SHA"
else
  fail "expected rejection for non-SHA BASE_SHA, got rc=$rc out='$out'"
fi

test_harness::report
