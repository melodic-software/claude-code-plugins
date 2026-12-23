#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/test-helpers.sh
source "$SCRIPT_DIR/lib/test-helpers.sh"

BUILD="$SCRIPT_DIR/clean-build.sh"
TEST_TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TEST_TMPDIR"' EXIT
export TMPDIR="$TEST_TMPDIR"
FAILED=0

git init "$TEST_TMPDIR/repo" >/dev/null 2>&1
git -C "$TEST_TMPDIR/repo" config user.email "t@example.com"
git -C "$TEST_TMPDIR/repo" config user.name "Test"
mkdir -p "$TEST_TMPDIR/repo/apps/foo/bin"
echo dll >"$TEST_TMPDIR/repo/apps/foo/bin/x.dll"

run_build() {
  GIT_DIR="$TEST_TMPDIR/repo/.git" GIT_WORK_TREE="$TEST_TMPDIR/repo" \
    bash -c "cd '$TEST_TMPDIR/repo' && bash '$BUILD' $*"
}

out="$(run_build)"
assert_contains "dry-run plans bin" "$out" "Planned remove:"
assert_file_exists "dry-run keeps bin" "$TEST_TMPDIR/repo/apps/foo/bin/x.dll"

out="$(run_build --apply)"
assert_contains "apply removes bin" "$out" "Removed:"
assert_file_absent "bin removed" "$TEST_TMPDIR/repo/apps/foo/bin/x.dll"

mkdir -p "$TEST_TMPDIR/repo/dist"
echo secret >"$TEST_TMPDIR/repo/dist/.env"
echo art >"$TEST_TMPDIR/repo/dist/bundle.js"
out="$(run_build --apply)"
assert_contains "protected-descendant dir skipped" "$out" "Skip (protected descendant):"
assert_file_exists "nested .env preserved" "$TEST_TMPDIR/repo/dist/.env"

printf '[submodule "sub"]\n\tpath = deps/sub\n\turl = ./sub\n' >"$TEST_TMPDIR/repo/.gitmodules"
mkdir -p "$TEST_TMPDIR/repo/deps/sub/build"
echo compiled >"$TEST_TMPDIR/repo/deps/sub/build/app.js"
out="$(run_build --apply)"
assert_contains "submodule build dir skipped" "$out" "Skip (submodule):"
assert_file_exists "submodule tracked file preserved" "$TEST_TMPDIR/repo/deps/sub/build/app.js"

git init "$TEST_TMPDIR/b2" >/dev/null 2>&1
git -C "$TEST_TMPDIR/b2" config user.email "t@example.com"
git -C "$TEST_TMPDIR/b2" config user.name "Test"
mkdir -p "$TEST_TMPDIR/b2/bin/obj"
echo a >"$TEST_TMPDIR/b2/bin/x.dll"
echo b >"$TEST_TMPDIR/b2/bin/obj/y.dll"
mkdir -p "$TEST_TMPDIR/b2/.pytest_cache"
echo c >"$TEST_TMPDIR/b2/.pytest_cache/c"
MANI="$TEST_TMPDIR/b2.manifest"

run_b2() {
  bash -c "cd '$TEST_TMPDIR/b2' && bash '$BUILD' $*"
}

out="$(run_b2 --dry-run --include-caches --manifest "$MANI")"
assert_contains "dry-run prints manifest path" "$out" "Manifest: $MANI"
assert_contains "nested dir deduped, caches folded in" "$out" "Summary: planned=2 bytes="
mani_body="$(cat "$MANI")"
if grep -qE "^build"$'\t'"[0-9]+"$'\t'"bin$" "$MANI"; then
  pass "build line is class<TAB>bytes<TAB>path"
else
  fail "build manifest line format" "build<TAB><int><TAB>bin" "$mani_body"
fi
if grep -qE "^caches"$'\t'"[0-9]+"$'\t'"\.pytest_cache$" "$MANI"; then
  pass "caches line folded into build manifest"
else
  fail "folded caches manifest line" "caches<TAB><int><TAB>.pytest_cache" "$mani_body"
fi
assert_not_contains "nested obj not a separate entry" "$mani_body" "bin/obj"
assert_file_exists "dry-run does not mutate" "$TEST_TMPDIR/b2/bin/obj/y.dll"

out="$(run_b2 --apply --include-caches --manifest "$MANI")"
rc=$?
assert_contains "apply-from-manifest removes bin" "$out" "Removed: bin"
assert_contains "apply summary shape" "$out" "Summary: removed=2 failed=0 bytes="
assert_exit "apply exit 0" 0 "$rc"
assert_file_absent "bin gone after apply" "$TEST_TMPDIR/b2/bin/x.dll"
assert_file_absent "folded cache gone after apply" "$TEST_TMPDIR/b2/.pytest_cache/c"

out="$(run_b2 --apply --include-caches --manifest "$MANI")"
rc=$?
assert_contains "resume removes nothing" "$out" "Summary: removed=0 failed=0 bytes=0"
assert_exit "resume exit 0" 0 "$rc"

git init "$TEST_TMPDIR/b3" >/dev/null 2>&1
git -C "$TEST_TMPDIR/b3" config user.email "t@example.com"
git -C "$TEST_TMPDIR/b3" config user.name "Test"
mkdir -p "$TEST_TMPDIR/b3/.pytest_cache"
echo c >"$TEST_TMPDIR/b3/.pytest_cache/c"
MANI3="$TEST_TMPDIR/b3.manifest"
printf 'caches\t1\t.pytest_cache\n' >"$MANI3"

run_b3() {
  bash -c "cd '$TEST_TMPDIR/b3' && bash '$BUILD' $*"
}

out="$(run_b3 --apply --manifest "$MANI3" 2>&1)"
rc=$?
assert_contains "build-only apply rejects caches-tier manifest line" "$out" "Rejected (wrong tier): .pytest_cache"
assert_contains "wrong-tier rejection counted as failed" "$out" "Summary: removed=0 failed=1 bytes=0"
assert_exit "wrong-tier rejection is a failing apply" 1 "$rc"
assert_file_exists "cache target left in place" "$TEST_TMPDIR/b3/.pytest_cache/c"

out="$(run_b3 --apply --include-caches --manifest "$MANI3")"
assert_contains "caches line accepted with --include-caches" "$out" "Removed: .pytest_cache"
assert_file_absent "cache target removed with --include-caches" "$TEST_TMPDIR/b3/.pytest_cache/c"

git init "$TEST_TMPDIR/b4" >/dev/null 2>&1
mkdir -p "$TEST_TMPDIR/b4/bin/deep/er" "$TEST_TMPDIR/b4/target/deep/er"
echo tracked >"$TEST_TMPDIR/b4/bin/deep/er/kept.txt"
echo art >"$TEST_TMPDIR/b4/bin/loose.dll"
echo secret >"$TEST_TMPDIR/b4/target/deep/er/.env.local"
git -C "$TEST_TMPDIR/b4" add bin/deep/er/kept.txt
out="$(bash -c "cd '$TEST_TMPDIR/b4' && bash '$BUILD' --dry-run")"
assert_contains "a tracked file deep in a build dir protects the dir" "$out" "Skip (protected): bin"
assert_contains "an untracked secret deep in a build dir protects the dir" "$out" "Skip (protected descendant): target"
assert_contains "protected dirs are not planned" "$out" "Summary: planned=0 bytes=0"
for var in GIT_GLOB_PATHSPECS GIT_ICASE_PATHSPECS; do
  out="$(cd "$TEST_TMPDIR/b4" && env "$var=1" bash "$BUILD" --dry-run)"
  assert_contains "$var keeps a dir with a tracked file protected" "$out" "Skip (protected): bin"
done

git init "$TEST_TMPDIR/b5" >/dev/null 2>&1
mkdir -p "$TEST_TMPDIR/b5/app/i/out" "$TEST_TMPDIR/b5/app/[id]/out" "$TEST_TMPDIR/b5/app/[slug]/out"
echo tracked >"$TEST_TMPDIR/b5/app/i/out/data.json"
echo art >"$TEST_TMPDIR/b5/app/[id]/out/data.json"
echo tracked >"$TEST_TMPDIR/b5/app/[slug]/out/data.json"
git -C "$TEST_TMPDIR/b5" --literal-pathspecs add app/i/out/data.json "app/[slug]/out/data.json"
out="$(bash -c "cd '$TEST_TMPDIR/b5' && bash '$BUILD' --apply")"
assert_contains "an untracked glob-character dir is removed though its name matches a tracked path" "$out" "Removed: app/[id]/out"
assert_contains "a tracked glob-character dir is protected" "$out" "Skip (protected): app/[slug]/out"
assert_file_exists "the tracked file in the glob-character dir is kept" "$TEST_TMPDIR/b5/app/[slug]/out/data.json"

# shellcheck source=lib/clean-common.sh
source "$SCRIPT_DIR/lib/clean-common.sh"
B4="$TEST_TMPDIR/b4"
for rel in .env conf.d/.env.d/x a/b.local.json a/b.local.jsonc a/b.local.md x.csproj.user x.sln.docstates.suo \
  x.suo a/.vscode/s .idea/w .azure-cli/t .aws/c .gcloud/c .codex/config.toml .codex/hooks.json .codex/rules/r \
  .claude/skills/s/data/d node_modules/m .venv/v a/vendor/v; do
  rc=0
  clean_path_is_protected "$B4" "$B4/$rel" || rc=$?
  assert_exit "protected: $rel" 0 "$rc"
done
for rel in a/env b.local.txt vendored/v .codex/logs/l .claude/skills/s/x suo a/myvendor/v; do
  rc=0
  clean_path_is_protected "$B4" "$B4/$rel" || rc=$?
  assert_exit "not protected: $rel" 1 "$rc"
done

for case in 0=0_B 1023=1023_B 1024=1.0_KB 1536=1.5_KB 1047552=1023.0_KB 1048576=1.0_MB 1073741823=1024.0_MB 1610612736=1.5_GB; do
  got="$(clean_human_size "${case%%=*}")"
  assert_exit "size of ${case%%=*} bytes" "${case#*=}" "${got/ /_}"
done

if [[ $FAILED -ne 0 ]]; then
  echo "FAILED: $FAILED test(s)"
  exit 1
fi
echo "OK: clean-build.sh tests passed"
