#!/usr/bin/env bash
# test-scope: scripts/ci-prepare-base-config.sh .github/workflows/pr-require-checks.yml .github/scripts/pr-merge/fixtures/rule-bundle-manifests.json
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

commit_rules() {
  git_test_config "$RULES_REPO" commit -q --allow-empty -m "rules"
  git_test_config "$RULES_REPO" rev-parse HEAD
}

commit_manifest() {
  printf '%s' "$1" >"$RULES_REPO/$RULE_DIR/rule-bundle.json"
  git_test_config "$RULES_REPO" add -A
  commit_rules
}

prepare_rules() {
  rm -rf "${TARGET_RULES:?}"
  out="$(BASE_DIR="$RULES_REPO" BASE_SHA="$1" TARGET_DIR="$TARGET_RULES" bash "$SUT" 2>&1)" && rc=0 || rc=$?
  copied="$(cd "$TARGET_RULES/$RULE_DIR" 2>/dev/null && find . -type f | LC_ALL=C sort | paste -sd' ')"
}

expect_refusal() {
  if [[ "$rc" -eq 1 && "$out" == *"$2"* ]]; then
    ok "fails when the base commit's $1"
  else
    fail "$1: rc=$rc copied='$copied' out='$out'"
  fi
}

manifest_sha="$(commit_manifest '["merge-holds.mjs","rules/deep.mjs"]')"
printf '["hold-path-classes.json"]\n' >"$RULES_REPO/$RULE_DIR/rule-bundle.json"
TARGET_RULES="$TMP_ROOT/base-config-rules"
prepare_rules "$manifest_sha"
if [[ "$rc" -eq 0 && "$copied" == "./merge-holds.mjs ./rules/deep.mjs" ]]; then
  ok "copies exactly the rule files the manifest at BASE_SHA lists, whatever the checkout's manifest says"
else
  fail "manifest copy: rc=$rc copied='$copied' out='$out'"
fi

NOT_A_LIST='does not list the merge-hold rule files'
MANIFEST_CASES="$ROOT/$RULE_DIR/fixtures/rule-bundle-manifests.json"
cases=0
while IFS=$'\t' read -r label files manifest64; do
  cases=$((cases + 1))
  base64 -d <<<"$manifest64" >"$RULES_REPO/$RULE_DIR/rule-bundle.json"
  git_test_config "$RULES_REPO" add -A
  prepare_rules "$(commit_rules)"
  if [[ "$files" == refused ]]; then
    expect_refusal "manifest $label" "$NOT_A_LIST"
  elif [[ "$rc" -eq 0 && "$copied" == "$files" ]]; then
    ok "copies the listed files when the base commit's manifest $label"
  else
    fail "manifest $label: rc=$rc copied='$copied' out='$out'"
  fi
done < <(jq -r '.[] | [.name, (if .files then (.files | sort | map("./" + .) | join(" ")) else "refused" end), (.manifest | @base64)] | @tsv' "$MANIFEST_CASES")
if [[ "$cases" -gt 0 && "$cases" -eq "$(jq length "$MANIFEST_CASES")" ]]; then
  ok "runs every shared manifest case"
else
  fail "ran $cases shared manifest cases"
fi

prepare_rules "$(commit_manifest '["merge-holds.mjs","absent.mjs"]')"
expect_refusal "manifest names a file it lacks" "'$RULE_DIR/absent.mjs' is missing at"

set_mode() {
  local object
  object="$(git_test_config "$RULES_REPO" rev-parse ":$2")"
  [[ "$1" != 160000 ]] || object="$(git_test_config "$RULES_REPO" rev-parse HEAD)"
  git_test_config "$RULES_REPO" update-index --add --cacheinfo "$1,$object,$2"
}

LISTS_DEEP='["merge-holds.mjs","rules/deep.mjs"]'
for path in rule-bundle.json rules/deep.mjs; do
  for mode in 120000 160000; do
    commit_manifest "$LISTS_DEEP" >/dev/null
    set_mode "$mode" "$RULE_DIR/$path"
    prepare_rules "$(commit_rules)"
    expect_refusal "$path has mode $mode" "'$RULE_DIR/$path' at"
  done
done

commit_manifest "$LISTS_DEEP" >/dev/null
set_mode 100755 "$RULE_DIR/rule-bundle.json"
set_mode 100755 "$RULE_DIR/rules/deep.mjs"
prepare_rules "$(commit_rules)"
if [[ "$rc" -eq 0 && "$copied" == "./merge-holds.mjs ./rules/deep.mjs" ]]; then
  ok "copies an executable manifest's executable rule file"
else
  fail "executable files: rc=$rc copied='$copied' out='$out'"
fi

prepare_rules "$(commit_manifest '["merge-holds.mjs","rules"]')"
expect_refusal "listed rule file is a directory" "'$RULE_DIR/rules' at"

remove_manifest() {
  rm -rf "${RULES_REPO:?}/${RULE_DIR:?}/rule-bundle.json"
}

remove_manifest
mkdir "$RULES_REPO/$RULE_DIR/rule-bundle.json"
printf '[]' >"$RULES_REPO/$RULE_DIR/rule-bundle.json/a.json"
git_test_config "$RULES_REPO" add -A
prepare_rules "$(commit_rules)"
expect_refusal "manifest is a directory" "'$RULE_DIR/rule-bundle.json' at"

remove_manifest
mkdir "$RULES_REPO/$RULE_DIR/merge-holds"
printf 'export const cli = true;\n' >"$RULES_REPO/$RULE_DIR/merge-holds/cli.mjs"
git_test_config "$RULES_REPO" add -A
prepare_rules "$(commit_rules)"
expect_refusal "split modules have no manifest" "exists at"

prepare_without_object() {
  local sha="$1" path="$2" object file
  object="$(git_test_config "$RULES_REPO" rev-parse "$sha:$path")"
  file="$RULES_REPO/.git/objects/${object:0:2}/${object:2}"
  mv "$file" "$TMP_ROOT/intact-object"
  prepare_rules "$sha"
  mv "$TMP_ROOT/intact-object" "$file"
}

intact_sha="$(commit_manifest '["merge-holds.mjs","merge-holds/cli.mjs"]')"
prepare_without_object "$intact_sha" "$RULE_DIR/rule-bundle.json"
expect_refusal "manifest is unreadable" "'$RULE_DIR/rule-bundle.json' could not be read at"
prepare_without_object "$intact_sha" "$RULE_DIR"
expect_refusal "rule folder is unreadable" "'$RULE_DIR/rule-bundle.json' could not be inspected at"
prepare_without_object "$intact_sha" "$RULE_DIR/merge-holds/cli.mjs"
expect_refusal "listed rule file is unreadable" "'$RULE_DIR/merge-holds/cli.mjs' could not be read at"

printf 'import "./merge-holds/cli.mjs";\n' >"$RULES_REPO/$RULE_DIR/merge-holds.mjs"
printf 'import { readFileSync } from "node:fs";\nreadFileSync(new URL("../hold-path-classes.json", import.meta.url));\n' >"$RULES_REPO/$RULE_DIR/merge-holds/cli.mjs"
prepare_rules "$(commit_manifest '["merge-holds.mjs"]')"
expect_refusal "manifest omits a module merge-holds.mjs imports" "do not load"
prepare_rules "$(commit_manifest '["merge-holds.mjs","merge-holds/cli.mjs"]')"
expect_refusal "manifest omits the hold path classes a module reads" "do not load"
prepare_rules "$(commit_manifest '["merge-holds.mjs","merge-holds/cli.mjs","hold-path-classes.json"]')"
if [[ "$rc" -eq 0 && "$copied" == "./hold-path-classes.json ./merge-holds.mjs ./merge-holds/cli.mjs" ]]; then
  ok "copies a split entrypoint whose manifest lists every file it loads"
else
  fail "complete split manifest: rc=$rc copied='$copied' out='$out'"
fi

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
