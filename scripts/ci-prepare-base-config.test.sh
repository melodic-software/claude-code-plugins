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

RULE_DIR=.github/scripts/pr-merge
RULES_REPO="$TMP_ROOT/rules-repo"
mkdir -p "$RULES_REPO/$RULE_DIR/rules"
git_init_test_repo "$RULES_REPO" || {
  fail "fixture: init rules repo"
  test_harness::report
  exit 1
}
printf 'export const ok = true;\n' >"$RULES_REPO/$RULE_DIR/merge-holds.mjs"
printf 'export const deep = true;\n' >"$RULES_REPO/$RULE_DIR/rules/deep.mjs"
printf '[]\n' >"$RULES_REPO/$RULE_DIR/hold-path-classes.json"

commit_manifest() {
  printf '%s\n' "$1" >"$RULES_REPO/$RULE_DIR/rule-bundle.json"
  git_test_config "$RULES_REPO" add -A
  git_test_config "$RULES_REPO" commit -qm "manifest"
  git_test_config "$RULES_REPO" rev-parse HEAD
}

manifest_sha="$(commit_manifest '["merge-holds.mjs","rules/deep.mjs"]')"
printf '["hold-path-classes.json"]\n' >"$RULES_REPO/$RULE_DIR/rule-bundle.json"
TARGET_RULES="$TMP_ROOT/base-config-rules"
out="$(BASE_DIR="$RULES_REPO" BASE_SHA="$manifest_sha" TARGET_DIR="$TARGET_RULES" bash "$SUT" 2>&1)" && rc=0 || rc=$?
copied="$(cd "$TARGET_RULES/$RULE_DIR" 2>/dev/null && find . -type f | LC_ALL=C sort | paste -sd' ')"
if [[ "$rc" -eq 0 && "$copied" == "./merge-holds.mjs ./rules/deep.mjs" ]]; then
  ok "copies exactly the rule files the manifest at BASE_SHA lists, whatever the checkout's manifest says"
else
  fail "manifest copy: rc=$rc copied='$copied' out='$out'"
fi

while IFS=$'\t' read -r label manifest want; do
  bad_sha="$(commit_manifest "$manifest")"
  out="$(BASE_DIR="$RULES_REPO" BASE_SHA="$bad_sha" TARGET_DIR="$TMP_ROOT/base-config-bad" bash "$SUT" 2>&1)" && rc=0 || rc=$?
  if [[ "$rc" -eq 1 && "$out" == *"$want"* ]]; then
    ok "fails when the base commit's manifest $label"
  else
    fail "manifest $label: rc=$rc out='$out'"
  fi
done <<'EOF'
is not JSON	merge-holds.mjs	does not list the merge-hold rule files
is empty	[]	does not list the merge-hold rule files
leaves the rule folder	["merge-holds.mjs","../lib/x.mjs"]	does not list the merge-hold rule files
names a file the base lacks	["merge-holds.mjs","absent.mjs"]	'.github/scripts/pr-merge/absent.mjs' is missing at
EOF

if grep -q 'stub-token' "$BASE/.git/config"; then
  fail "GH_TOKEN leaked into .base/.git/config"
else
  ok "does not persist GH_TOKEN in .base/.git/config"
fi

out="$(BASE_DIR="$BASE" BASE_SHA="main" TARGET_DIR="$TARGET" bash "$SUT" 2>&1)" && rc=0 || rc=$?
if [[ "$rc" -ne 0 && "$out" == *"is not a 40-hex SHA"* ]]; then
  ok "rejects non-SHA BASE_SHA"
else
  fail "expected rejection for non-SHA BASE_SHA, got rc=$rc out='$out'"
fi

test_harness::report
