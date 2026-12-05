#!/usr/bin/env bash
# test-scope: scripts/pre-pr-check.sh
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_CONFIG

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
SCRIPT="$SELF_DIR/pre-pr-check.sh"

# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh" || exit 2
# shellcheck source=test-git-helpers.sh
. "$SELF_DIR/test-git-helpers.sh" || exit 2

TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT

make_repo() {
  local dir="$1"
  mkdir -p "$dir"
  git_test_config "$dir" init -q -b main
  printf 'seed\n' >"$dir/README.md"
  git_test_config "$dir" add README.md
  git_test_config "$dir" commit -q -m "chore: seed"
  git_test_config "$dir" update-ref refs/remotes/origin/main HEAD
  git_test_config "$dir" checkout -q -b feat/test
}

make_stub_bin() {
  local dir="$1" tool
  mkdir -p "$dir"
  for tool in shfmt shellcheck ruff biome markdownlint-cli2 goimports actionlint typos; do
    printf '#!/bin/sh\nexit 0\n' >"$dir/$tool"
    chmod +x "$dir/$tool"
  done
}

rc=0
out="$(bash "$SCRIPT" --help 2>&1)" || rc=$?
if ((rc == 0)) && [[ "$out" == *"scripts/pre-pr-check.sh"* ]]; then
  ok "--help exits 0 and prints usage"
else
  fail "--help failed (rc=$rc): $out"
fi

rc=0
out="$(bash "$SCRIPT" --bogus 2>&1)" || rc=$?
if ((rc == 2)) && [[ "$out" == *"unknown option"* ]]; then
  ok "unknown option exits 2"
else
  fail "unknown option should exit 2 (rc=$rc): $out"
fi

rc=0
out="$(bash "$SCRIPT" --jobs 0 2>&1)" || rc=$?
if ((rc == 2)); then
  ok "--jobs 0 exits 2"
else
  fail "--jobs 0 should exit 2 (rc=$rc): $out"
fi

nongit="$TMP/nongit"
mkdir -p "$nongit"
rc=0
out="$(cd "$nongit" && bash "$SCRIPT" 2>&1)" || rc=$?
if ((rc == 2)) && [[ "$out" == *"not inside a git work tree"* ]]; then
  ok "running outside a git work tree exits 2"
else
  fail "outside git work tree should exit 2 (rc=$rc): $out"
fi

repo="$TMP/clean"
make_repo "$repo"
rc=0
out="$(cd "$repo" && bash "$SCRIPT" --base no-such-ref 2>&1)" || rc=$?
if ((rc == 2)) && [[ "$out" == *"does not resolve to a commit"* ]]; then
  ok "explicit unknown --base exits 2"
else
  fail "unknown --base should exit 2 (rc=$rc): $out"
fi

rc=0
out="$(cd "$repo" && bash "$SCRIPT" --base origin/main 2>&1)" || rc=$?
if ((rc == 0)) && [[ "$out" == *"no changed files"* ]]; then
  ok "clean branch exits 0 with 0 checks run"
else
  fail "clean branch failed (rc=$rc): $out"
fi

repo="$TMP/select"
make_repo "$repo"
printf '#!/usr/bin/env bash\necho hi\n' >"$repo/hello.sh"
out="$(cd "$repo" && bash "$SCRIPT" --base origin/main --list 2>&1)"
if [[ "$out" == *"shfmt"* && "$out" == *"shellcheck"* && "$out" == *"typos"* && "$out" != *"ruff-lint"* && "$out" != *"biome"* && "$out" != *"markdownlint"* ]]; then
  ok "--list selects only shell + typos checks for a .sh change"
else
  fail "--list for .sh unexpected: $out"
fi

printf 'x = 1\n' >"$repo/app.py"
printf 'export const a = 1;\n' >"$repo/app.ts"
printf '# Doc\n' >"$repo/note.md"
mkdir -p "$repo/.github/workflows"
printf 'name: ci\n' >"$repo/.github/workflows/ci.yml"
printf 'package p\n' >"$repo/main.go"
out="$(cd "$repo" && bash "$SCRIPT" --base origin/main --list 2>&1)"
if [[ "$out" == *"shfmt"* && "$out" == *"ruff-format"* && "$out" == *"ruff-lint"* && "$out" == *"biome"* && "$out" == *"markdownlint"* && "$out" == *"actionlint"* && "$out" == *"goimports"* ]]; then
  ok "--list selects all matching language checks across mixed changed files"
else
  fail "--list for mixed files unexpected: $out"
fi

git_test_config "$repo" add hello.sh
out="$(cd "$repo" && bash "$SCRIPT" --staged --list 2>&1)"
if [[ "$out" == *"shfmt"* && "$out" == *"shellcheck"* && "$out" != *"ruff-lint"* && "$out" != *"biome"* ]]; then
  ok "--staged inspects only staged files and ignores unstaged files"
else
  fail "--staged selection unexpected: $out"
fi

repo="$TMP/run-pass"
make_repo "$repo"
stub="$TMP/stub-pass"
make_stub_bin "$stub"
printf '#!/usr/bin/env bash\necho ok\n' >"$repo/a.sh"
printf 'x = 1\n' >"$repo/b.py"
printf 'export const x = 1;\n' >"$repo/c.mjs"
rc=0
out="$(cd "$repo" && PATH="$stub:$PATH" bash "$SCRIPT" --base origin/main --jobs 4 2>&1)" || rc=$?
if ((rc == 0)) && [[ "$out" == *"PASS  shfmt"* && "$out" == *"PASS  shellcheck"* && "$out" == *"PASS  ruff-format"* && "$out" == *"PASS  biome"* && "$out" == *"0 failed"* ]]; then
  ok "parallel run with passing tools exits 0 and reports PASS + timings"
else
  fail "parallel passing run failed (rc=$rc): $out"
fi

repo="$TMP/run-fail"
make_repo "$repo"
stub_fail="$TMP/stub-fail"
make_stub_bin "$stub_fail"
printf '#!/bin/sh\necho "bad format in a.sh"\nexit 1\n' >"$stub_fail/shfmt"
chmod +x "$stub_fail/shfmt"
printf '#!/bin/sh\necho "main.go"\nexit 0\n' >"$stub_fail/goimports"
chmod +x "$stub_fail/goimports"
printf '#!/usr/bin/env bash\necho ok\n' >"$repo/a.sh"
printf 'package p\n' >"$repo/main.go"
rc=0
out="$(cd "$repo" && PATH="$stub_fail:$PATH" bash "$SCRIPT" --base origin/main --jobs 2 2>&1)" || rc=$?
if ((rc == 1)) && [[ "$out" == *"FAIL  shfmt"* && "$out" == *"bad format in a.sh"* && "$out" == *"fix: shfmt -w"* && "$out" == *"FAIL  goimports"* && "$out" == *"2 failed"* ]]; then
  ok "failing shfmt and non-empty goimports output both fail with output and fix hint"
else
  fail "failing tools run unexpected (rc=$rc): $out"
fi

repo="$TMP/run-skip"
make_repo "$repo"
thin="$TMP/thin-bin"
mkdir -p "$thin"
for needed in bash sh git rm mktemp sed head cat nproc env; do
  p="$(command -v "$needed" 2>/dev/null || true)"
  [[ -n "$p" ]] && ln -sf "$p" "$thin/$needed"
done
printf 'x = 1\n' >"$repo/b.py"
rc=0
out="$(cd "$repo" && PATH="$thin" bash "$SCRIPT" --base origin/main 2>&1)" || rc=$?
if ((rc == 0)) && [[ "$out" == *"SKIP  ruff-format"* && "$out" == *"SKIP  ruff-lint"* && "$out" == *"SKIP  typos"* ]]; then
  ok "missing tools on PATH are reported as SKIP without failing"
else
  fail "missing tools run unexpected (rc=$rc): $out"
fi

repo="$TMP/contracts"
make_repo "$repo"
mkdir -p "$repo/scripts" "$repo/plugins/demo" "$repo/prompts/loops"
for s in check-changelog-fragments.sh check-changelog-parity.sh check-loop-lane-floor-drift.sh check-docs-naming.sh; do
  printf '#!/usr/bin/env bash\nexit 0\n' >"$repo/scripts/$s"
  chmod +x "$repo/scripts/$s"
done
printf 'import sys\nsys.exit(0)\n' >"$repo/scripts/sync-plugin-options-docs.py"
printf 'console.log("warning: bad skill hint");\n' >"$repo/scripts/validate-plugin-contracts.mjs"
git_test_config "$repo" add scripts
git_test_config "$repo" commit -q -m "chore: stub contract scripts"
git_test_config "$repo" update-ref refs/remotes/origin/main HEAD
printf '# Demo\n' >"$repo/plugins/demo/README.md"
printf '# Loop\n' >"$repo/prompts/loops/demo.md"
list_out="$(cd "$repo" && bash "$SCRIPT" --base origin/main --list 2>&1)"
if [[ "$list_out" == *"changelog-fragments"* && "$list_out" == *"changelog-parity"* && "$list_out" == *"plugin-options-docs"* && "$list_out" == *"plugin-contracts"* && "$list_out" == *"loop-lane-floor-drift"* && "$list_out" == *"docs-naming"* ]]; then
  ok "plugin and prompt changes select all matching repo contract checks"
else
  fail "contract check selection unexpected: $list_out"
fi

rc=0
out="$(cd "$repo" && PATH="$stub:$PATH" bash "$SCRIPT" --base origin/main 2>&1)" || rc=$?
if ((rc == 1)) && [[ "$out" == *"FAIL  plugin-contracts"* && "$out" == *"a contract warning fails like an error"* ]]; then
  ok "plugin-contracts warning fails pre-pr-check like an error"
else
  fail "plugin-contracts warning should fail (rc=$rc): $out"
fi
if [[ "$out" == *"FAIL  changelog-fragments"* && "$out" == *"uncommitted changes under plugins/ or .changes/"* ]]; then
  ok "uncommitted plugin edits fail changelog-fragments instead of silently passing on HEAD"
else
  fail "uncommitted plugin edits should fail changelog-fragments: $out"
fi

printf 'process.exit(0);\n' >"$repo/scripts/validate-plugin-contracts.mjs"
git_test_config "$repo" add plugins/demo/README.md scripts/validate-plugin-contracts.mjs
git_test_config "$repo" commit -q -m "docs(demo): commit plugin change"
rc=0
out="$(cd "$repo" && PATH="$stub:$PATH" bash "$SCRIPT" --base origin/main 2>&1)" || rc=$?
if ((rc == 0)) && [[ "$out" == *"PASS  changelog-fragments"* ]]; then
  ok "committed plugin edits run and pass changelog-fragments"
else
  fail "committed plugin edits should pass changelog-fragments (rc=$rc): $out"
fi

repo="$TMP/staged-guard"
make_repo "$repo"
printf '#!/usr/bin/env bash\necho v1\n' >"$repo/part.sh"
git_test_config "$repo" add part.sh
printf '#!/usr/bin/env bash\necho v2\n' >"$repo/part.sh"
rc=0
out="$(cd "$repo" && PATH="$stub:$PATH" bash "$SCRIPT" --staged 2>&1)" || rc=$?
if ((rc == 1)) && [[ "$out" == *"part.sh (partially staged)"* ]]; then
  ok "--staged rejects partially staged files"
else
  fail "--staged should reject partially staged file (rc=$rc): $out"
fi

git_test_config "$repo" add part.sh
rm -f "$repo/part.sh"
rc=0
out="$(cd "$repo" && PATH="$stub:$PATH" bash "$SCRIPT" --staged 2>&1)" || rc=$?
if ((rc == 1)) && [[ "$out" == *"part.sh (missing from working tree)"* ]]; then
  ok "--staged rejects staged files missing from the working tree"
else
  fail "--staged should reject working-tree-missing staged file (rc=$rc): $out"
fi

git_test_config "$repo" checkout -- part.sh
printf 'dirty\n' >"$repo/unstaged.py"
rc=0
out="$(cd "$repo" && PATH="$stub:$PATH" bash "$SCRIPT" --staged 2>&1)" || rc=$?
if ((rc == 0)) && [[ "$out" == *"PASS  shfmt"* && "$out" != *"ruff-lint"* ]]; then
  ok "--staged passes when staged files match the working tree even with unrelated dirty files"
else
  fail "--staged clean staged file failed (rc=$rc): $out"
fi

test_harness::report
