#!/usr/bin/env bash
# test-scope: scripts/pre-pr-check.sh scripts/shellcheck-scripts.sh scripts/plugin-bundles/shellcheck-sources.ts scripts/plugin-bundles/package.json scripts/lib/generated-checks.sh scripts/lib/pre-pr-parity.sh scripts/lib/pre-push-extra-checks.sh scripts/lib/standards-cache.sh scripts/lib/standards-cache-*.awk
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_CONFIG STANDARDS_DIR

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
SCRIPT="$SELF_DIR/pre-pr-check.sh"

# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh" || exit 2
# shellcheck source=test-git-helpers.sh
. "$SELF_DIR/test-git-helpers.sh" || exit 2
# shellcheck source=../lib/real-tool.sh
. "$SELF_DIR/../lib/real-tool.sh"

TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT

make_repo() {
  local dir="$1"
  mkdir -p "$dir"
  git_test_config "$dir" init -q -b main
  printf 'seed\n' >"$dir/README.md"
  jq '{ scripts: { biome: .scripts.biome } }' "$SELF_DIR/../package.json" >"$dir/package.json"
  git_test_config "$dir" add README.md package.json
  git_test_config "$dir" commit -q -m "chore: seed"
  git_test_config "$dir" update-ref refs/remotes/origin/main HEAD
  git_test_config "$dir" checkout -q -b feat/test
  make_shared_biome "$dir/.git/info/lefthook-remotes/standards-main"
}

make_shared_biome() {
  mkdir -p "$1/components/biome" "$1/.lefthook/pre-commit"
  printf '#!/bin/sh\nexec biome "$@"\n' >"$1/components/biome/biome.sh"
  printf '#!/bin/sh\nexit 0\n' >"$1/.lefthook/pre-commit/standards-lint-js.sh"
}

make_stub_bin() {
  local dir="$1" tool
  mkdir -p "$dir"
  for tool in shfmt shellcheck ruff biome markdownlint-cli2 lychee goimports actionlint typos; do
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
if [[ "$out" == *"shfmt"* && "$out" == *"ruff-format"* && "$out" == *"ruff-lint"* && "$out" == *"biome"* && "$out" == *"markdownlint"* && "$out" == *"lychee-offline"* && "$out" == *"actionlint"* && "$out" == *"goimports"* && "$out" == *"exec-bit"* ]]; then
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

repo_ratchet="$TMP/ratchet-cfg"
make_repo "$repo_ratchet"
mkdir -p "$repo_ratchet/scripts"
printf '#!/usr/bin/env python3\n' >"$repo_ratchet/scripts/lint-ratchet.py"
git_test_config "$repo_ratchet" add scripts/lint-ratchet.py
git_test_config "$repo_ratchet" commit -q -m "chore: seed the pyright comparison"
git_test_config "$repo_ratchet" update-ref refs/remotes/origin/main HEAD
printf '{}\n' >"$repo_ratchet/pyrightconfig.json"
out="$(cd "$repo_ratchet" && bash "$SCRIPT" --base origin/main --list 2>&1)"
if [[ "$out" == *"lint-ratchets"* ]]; then
  ok "--list selects lint-ratchets when pyrightconfig.json changes"
else
  fail "--list for pyrightconfig.json should include lint-ratchets: $out"
fi

repo="$TMP/run-pass"
make_repo "$repo"
stub="$TMP/stub-pass"
make_stub_bin "$stub"
printf '#!/usr/bin/env bash\necho ok\n' >"$repo/a.sh"
chmod +x "$repo/a.sh"
printf 'x = 1\n' >"$repo/b.py"
printf 'export const x = 1;\n' >"$repo/c.mjs"
std_shell="$TMP/std-shell"
mkdir -p "$std_shell"
printf 'enable=require-double-brackets\n' >"$std_shell/.shellcheckrc"
make_shared_biome "$std_shell"
rc=0
out="$(cd "$repo" && STANDARDS_DIR="$std_shell" PATH="$stub:$PATH" bash "$SCRIPT" --base origin/main --jobs 4 2>&1)" || rc=$?
if ((rc == 0)) && [[ "$out" == *"PASS  exec-bit"* && "$out" == *"PASS  shfmt"* && "$out" == *"PASS  shellcheck"* && "$out" == *"PASS  ruff-format"* && "$out" == *"PASS  biome"* && "$out" == *"0 failed"* ]]; then
  ok "parallel run with passing tools exits 0 and reports PASS + timings"
else
  fail "parallel passing run failed (rc=$rc): $out"
fi

stub_shellcheck="$TMP/stub-shellcheck"
make_stub_bin "$stub_shellcheck"
printf '#!/bin/sh\necho "SHELLCHECK_ARGS=$*"\nexit 1\n' >"$stub_shellcheck/shellcheck"
rc=0
out="$(cd "$repo" && STANDARDS_DIR="$std_shell" PATH="$stub_shellcheck:$PATH" bash "$SCRIPT" --base origin/main 2>&1)" || rc=$?
if ((rc == 1)) && [[ "$out" == *"FAIL  shellcheck"* && "$out" == *"SHELLCHECK_ARGS="*"--rcfile $std_shell/.shellcheckrc "*" a.sh"* ]]; then
  ok "shellcheck reads the standards .shellcheckrc when the repository has none"
else
  fail "shellcheck should read the standards .shellcheckrc (rc=$rc): $out"
fi

repo_extensionless="$TMP/extensionless"
make_repo "$repo_extensionless"
printf '#!/usr/bin/env bash\necho ok\n' >"$repo_extensionless/launch"
printf '#!/usr/bin/env node\n' >"$repo_extensionless/launch-node"
out="$(cd "$repo_extensionless" && STANDARDS_DIR="$std_shell" PATH="$stub_shellcheck:$PATH" bash "$SCRIPT" --base origin/main 2>&1)"
if [[ "$out" == *"SHELLCHECK_ARGS="*" launch"* && "$out" != *"SHELLCHECK_ARGS="*" launch-node"* ]]; then
  ok "shellcheck reads a shell script without an extension, and no other file without one"
else
  fail "shellcheck should read launch and not launch-node: $out"
fi

make_shared_biome "$TMP/no-standards"
rc=0
out="$(cd "$repo" && STANDARDS_DIR="$TMP/no-standards" PATH="$stub_shellcheck:$PATH" bash "$SCRIPT" --base origin/main 2>&1)" || rc=$?
if ((rc == 0)) && [[ "$out" == *"SKIP  shellcheck"*"no .shellcheckrc here"* ]]; then
  ok "shellcheck is skipped, not passed with default rules, when no .shellcheckrc is found"
else
  fail "shellcheck without a .shellcheckrc should be skipped (rc=$rc): $out"
fi

repo="$TMP/bundled-source"
make_repo "$repo"
mkdir -p "$repo/scripts" "$repo/lib" "$repo/plugins/demo/hooks"
printf 'lib/a.sh plugins/demo/lib/a.sh\n' >"$repo/scripts/plugin-bundles.txt"
printf 'echo a\n' >"$repo/lib/a.sh"
git_test_config "$repo" add scripts lib
git_test_config "$repo" commit -q -m "chore: seed a bundle"
git_test_config "$repo" update-ref refs/remotes/origin/main HEAD
printf '#!/usr/bin/env bash\n. ../lib/a.sh\n' >"$repo/plugins/demo/hooks/run.sh"
stub_sources="$TMP/stub-sources"
make_stub_bin "$stub_sources"
cat >"$stub_sources/shellcheck" <<'EOF'
#!/bin/sh
for arg; do
  [ ! -f "$arg/../lib/a.sh" ] || exit 0
done
echo "SC1091: ../lib/a.sh"
exit 1
EOF
out="$(cd "$repo" && STANDARDS_DIR="$std_shell" PATH="$stub_sources:$PATH" bash "$SCRIPT" --base origin/main 2>&1)"
if [[ "$out" == *"PASS  shellcheck"* ]]; then
  ok "shellcheck finds the bundled file that a plugin lacks in the checkout"
else
  fail "shellcheck should find the bundled file: $out"
fi

rm "$repo/scripts/plugin-bundles.txt"
out="$(cd "$repo" && STANDARDS_DIR="$std_shell" PATH="$stub_sources:$PATH" bash "$SCRIPT" --base origin/main 2>&1)"
if [[ "$out" == *"FAIL  shellcheck"*"no script was checked. Fix: "* ]]; then
  ok "shellcheck fails, not skips, when the bundled files cannot be written"
else
  fail "shellcheck without a bundle manifest should fail: $out"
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
chmod +x "$repo/a.sh"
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
for needed in bash sh git rm mktemp sed head cat nproc env grep; do
  p="$(real_tool::path "$needed" 2>/dev/null || true)"
  [[ -n "$p" ]] && ln -sf "$p" "$thin/$needed"
done
printf 'x = 1\n' >"$repo/b.py"
printf '# Doc\n' >"$repo/doc.md"
rc=0
out="$(cd "$repo" && PATH="$thin" bash "$SCRIPT" --base origin/main 2>&1)" || rc=$?
if ((rc == 0)) && [[ "$out" == *"SKIP  ruff-format"* && "$out" == *"SKIP  ruff-lint"* && "$out" == *"SKIP  typos"* && "$out" == *"SKIP  lychee-offline"* ]]; then
  ok "missing tools on PATH are reported as SKIP without failing"
else
  fail "missing tools run unexpected (rc=$rc): $out"
fi

repo="$TMP/portability"
make_repo "$repo"
mkdir -p "$repo/scripts" "$repo/plugins/demo/bin" "$repo/plugins/demo/evals"
cat >"$repo/scripts/check-shell-portability.sh" <<'EOF'
#!/usr/bin/env bash
if [[ "$1" == --paths ]]; then
  printf 'gate got: %s\n' "${@:2}"
else
  printf 'gate got base: %s\n' "$1"
fi
exit 1
EOF
git_test_config "$repo" add scripts
git_test_config "$repo" commit -q -m "chore: stub portability gate"
git_test_config "$repo" update-ref refs/remotes/origin/main HEAD
printf '#!/bin/sh\n' >"$repo/plugins/demo/bin/run-demo"
printf '#!/usr/bin/env node\n' >"$repo/plugins/demo/bin/node-demo"
printf '#!/bin/sh\n' >"$repo/plugins/demo/evals/stub"
for mode in --base=origin/main --staged; do
  [[ "$mode" != --staged ]] || git_test_config "$repo" add plugins
  out="$(cd "$repo" && PATH="$stub:$PATH" bash "$SCRIPT" "$mode" 2>&1)"
  if [[ "$out" == *"FAIL  shell-portability"* && "$out" == *"gate got: plugins/demo/bin/run-demo"* && "$out" != *"gate got: plugins/demo/bin/node-demo"* && "$out" != *"gate got: plugins/demo/evals/stub"* ]]; then
    ok "$mode passes an extensionless shell command to the portability gate, and nothing the gate skips"
  else
    fail "$mode portability selection unexpected: $out"
  fi
done

git_test_config "$repo" commit -q -m "feat: add commands"
printf '#!/bin/sh\n' >"$repo/plugins/demo/bin/new-demo"
base_sha="$(git -C "$repo" rev-parse origin/main)"
out="$(cd "$repo" && PATH="$stub:$PATH" bash "$SCRIPT" --base=origin/main 2>&1)"
if [[ "$out" == *"gate got base: $base_sha"* && "$out" == *"gate got: plugins/demo/bin/new-demo"* && "$out" != *"gate got: plugins/demo/bin/run-demo"* && "$out" == *"fix: bash scripts/check-shell-portability.sh $base_sha && bash scripts/check-shell-portability.sh --paths plugins/demo/bin/new-demo"* ]]; then
  ok "a base run reads the portability baseline as CI does and adds only the untracked files, in the fix hint too"
else
  fail "base portability run unexpected: $out"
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
chmod +x "$repo/part.sh"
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

repo="$TMP/exec-bit"
make_repo "$repo"
noexec=$'it\'s $(touch ran) "noexec".sh'
run_stated_command() {
  local stated_command="${out#*'Fix: run "'}"
  (cd "$repo" && bash -c "${stated_command%%"$1"*}")
}
printf '#!/usr/bin/env bash\necho hi\n' >"$repo/$noexec"
rc=0
out="$(cd "$repo" && PATH="$stub:$PATH" bash "$SCRIPT" --base origin/main 2>&1)" || rc=$?
if ((rc == 1)) && [[ "$out" == *"FAIL  exec-bit"* && "$out" == *"$noexec has a shebang but is not executable."* ]]; then
  ok "exec-bit fails on an untracked shebang file missing +x"
else
  fail "exec-bit should fail on untracked non-executable shebang (rc=$rc): $out"
fi

run_stated_command $'".\n'
rc=0
out="$(cd "$repo" && PATH="$stub:$PATH" bash "$SCRIPT" --base origin/main 2>&1)" || rc=$?
if ((rc == 0)) && [[ "$out" == *"PASS  exec-bit"* && ! -e "$repo/ran" ]]; then
  ok "the stated command clears an untracked file whose name holds quotes and a command"
else
  fail "the stated command should clear the untracked file (rc=$rc): $out"
fi

chmod -x "$repo/$noexec"
git_test_config "$repo" add -- "$noexec"
git_test_config "$repo" commit -q -m "feat: add non-exec script"
rc=0
out="$(cd "$repo" && PATH="$stub:$PATH" bash "$SCRIPT" --base origin/main 2>&1)" || rc=$?
if ((rc == 1)) && [[ "$out" == *"FAIL  exec-bit"* && "$out" == *"$noexec has a shebang but git index mode is 100644."* ]]; then
  ok "exec-bit fails on a tracked shebang file with git index mode 100644"
else
  fail "exec-bit should fail on tracked 100644 shebang (rc=$rc): $out"
fi

run_stated_command '", then commit'
git_test_config "$repo" commit -q -a -m "fix: make the script executable"
rc=0
out="$(cd "$repo" && PATH="$stub:$PATH" bash "$SCRIPT" --base origin/main 2>&1)" || rc=$?
if ((rc == 0)) && [[ "$out" == *"PASS  exec-bit"* && ! -e "$repo/ran" ]]; then
  ok "the stated command clears a tracked file, and a commit of everything keeps the mode"
else
  fail "the stated command should clear the tracked file (rc=$rc): $out"
fi

repo="$TMP/test-gates"
make_repo "$repo"
mkdir -p "$repo/scripts"
printf '#!/usr/bin/env bash\necho "cant-fail finding in sample.test.sh"\nexit 1\n' >"$repo/scripts/check-cant-fail-scan.sh"
cat >"$repo/scripts/selection-audit.sh" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$*" >"$TMP/trace-args.txt"
read -t 0.1 -r _stdin_probe || true
[[ -z "\${_stdin_probe:-}" ]] || { echo "UNEXPECTED STDIN"; exit 1; }
exit "\${STUB_AUDIT_RC:-0}"
EOF
chmod +x "$repo/scripts/check-cant-fail-scan.sh" "$repo/scripts/selection-audit.sh"
git_test_config "$repo" add scripts
git_test_config "$repo" commit -q -m "chore: stub test gates"
git_test_config "$repo" update-ref refs/remotes/origin/main HEAD
printf '#!/usr/bin/env bash\necho pass\n' >"$repo/sample.test.sh"
chmod +x "$repo/sample.test.sh"
git_test_config "$repo" add sample.test.sh
git_test_config "$repo" commit -q -m "test: add sample test"
rc=0
out="$(cd "$repo" && PATH="$stub:$PATH" bash "$SCRIPT" --base origin/main 2>&1)" || rc=$?
if ((rc == 1)) && [[ "$out" == *"FAIL  cant-fail-scan"* && "$out" == *"cant-fail finding in sample.test.sh"* ]]; then
  ok "changed test file runs cant-fail-scan and surfaces its failures"
else
  fail "test-gate selection/execution unexpected (rc=$rc): $out"
fi

printf '#!/usr/bin/env bash\nexit 0\n' >"$repo/scripts/check-cant-fail-scan.sh"
chmod +x "$repo/scripts/check-cant-fail-scan.sh"
git_test_config "$repo" add scripts/check-cant-fail-scan.sh
git_test_config "$repo" commit -q -m "test: green cant-fail stub"
rc=0
out="$(cd "$repo" && PATH="$stub:$PATH" bash "$SCRIPT" --base origin/main 2>&1)" || rc=$?
if ((rc == 0)) && [[ "$out" == *"PASS  cant-fail-scan"* ]]; then
  ok "changed test file passes cant-fail-scan when clean"
else
  fail "clean test-gate run should pass (rc=$rc): $out"
fi

if [[ "$(uname -s 2>/dev/null)" == "Linux" ]] && command -v strace >/dev/null 2>&1; then
  trace_args="$(cat "$TMP/trace-args.txt" 2>/dev/null || true)"
  if [[ "$out" == *"PASS  selection-audit"* && "$trace_args" == *"trace --strict"* && "$trace_args" == *"sample.test.sh"* ]]; then
    ok "a changed test file runs selection-audit trace --strict only on modified test files with closed stdin"
  else
    fail "selection-audit run unexpected (args=$trace_args): $out"
  fi
else
  ok "selection-audit skipped cleanly without Linux strace"
fi

skill_repo="$TMP/skill-sizes"
make_repo "$skill_repo"
mkdir -p "$skill_repo/scripts" "$skill_repo/plugins/demo/skills/s/cases/hooks"
printf '#!/usr/bin/env bash\necho "sizes got: $*"\nexit "${STUB_SIZES:-0}"\n' >"$skill_repo/scripts/check-skill-size-ratchets.sh"
git_test_config "$skill_repo" add scripts
git_test_config "$skill_repo" commit -q -m "chore: stub the skill size check"
git_test_config "$skill_repo" update-ref refs/remotes/origin/main HEAD
for skill_file in SKILL.md cases/hooks/prompt.md; do
  printf '# Skill\n' >"$skill_repo/plugins/demo/skills/s/$skill_file"
  rc=0
  out="$(cd "$skill_repo" && STUB_SIZES=1 PATH="$stub:$PATH" bash "$SCRIPT" --base origin/main 2>&1)" || rc=$?
  if ((rc == 1)) && [[ "$out" == *"FAIL  skill-size-ratchets"* && "$out" == *"sizes got: --check"* && "$out" == *"fix: bash scripts/check-skill-size-ratchets.sh --check"* ]]; then
    ok "a changed skill file ($skill_file) runs the skill size check and fails on its findings"
  else
    fail "a changed skill file ($skill_file) should run the skill size check (rc=$rc): $out"
  fi
  rm "$skill_repo/plugins/demo/skills/s/$skill_file"
done
printf '# Doc\n' >"$skill_repo/guide.md"
out="$(cd "$skill_repo" && bash "$SCRIPT" --base origin/main --list 2>&1)"
if [[ "$out" == *"markdownlint"* && "$out" != *"skill-size-ratchets"* ]]; then
  ok "--list leaves out the skill size check when no skill file changed"
else
  fail "--list should leave out the skill size check: $out"
fi

std_pr="$TMP/std-policy-ratchets"
mkdir -p "$std_pr/components/policy-ratchets"
cat >"$std_pr/components/policy-ratchets/check-policy-ratchets.mjs" <<'EOF'
import process from "node:process";
const args = process.argv.slice(2);
if (process.env.STUB_RATCHET_FAIL === "1") {
  process.stderr.write("[error] sample.test.sh:1: [cant-fail-test] stub failure\n");
  process.exit(1);
}
process.stdout.write(`policy-ratchets (enforcing): 0 blocking (${args.join(" ")})\n`);
EOF
rc=0
out="$(cd "$repo" && STANDARDS_DIR="$std_pr" STUB_RATCHET_FAIL=1 PATH="$stub:$PATH" bash "$SCRIPT" --base origin/main 2>&1)" || rc=$?
if ((rc == 1)) && [[ "$out" == *"FAIL  policy-ratchets"* && "$out" == *"[cant-fail-test] stub failure"* ]]; then
  ok "policy-ratchets runs cached standards CLI and fails on blocking findings"
else
  fail "policy-ratchets failure unexpected (rc=$rc): $out"
fi
rc=0
out="$(cd "$repo" && STANDARDS_DIR="$std_pr" PATH="$stub:$PATH" bash "$SCRIPT" --base origin/main 2>&1)" || rc=$?
if ((rc == 0)) && [[ "$out" == *"PASS  policy-ratchets"* ]]; then
  ok "policy-ratchets passes when cached standards CLI reports 0 blocking findings"
else
  fail "policy-ratchets pass unexpected (rc=$rc): $out"
fi

mkdir -p "$std_pr/components/max-file-lines"
cat >"$std_pr/components/max-file-lines/check-max-file-lines.mjs" <<'EOF'
import fs from "node:fs";
import process from "node:process";
const args = process.argv.slice(2);
if (process.env.STUB_MFL_ARGS_FILE) {
  fs.writeFileSync(process.env.STUB_MFL_ARGS_FILE, `${args.join("\n")}\n`, "utf8");
}
if (process.env.STUB_MFL_PASS === "1") {
  process.stdout.write(`max-file-lines: 0 findings (${args.join(" ")})\n`);
  process.exit(0);
}
process.stderr.write("big-doc.txt: max-file-lines: 1005 > 1000\n");
process.exit(1);
EOF
mfl_args_file="$TMP/mfl-args.txt"
rc=0
out="$(cd "$repo" && STANDARDS_DIR="$std_pr" STUB_MFL_ARGS_FILE="$mfl_args_file" PATH="$stub:$PATH" bash "$SCRIPT" --base origin/main 2>&1)" || rc=$?
if ((rc == 1)) && [[ "$out" == *"FAIL  max-file-lines"* && "$out" == *"big-doc.txt: max-file-lines: 1005 > 1000"* ]]; then
  ok "max-file-lines runs the cached standards CLI on any change and fails on its findings"
else
  fail "max-file-lines failure unexpected (rc=$rc): $out"
fi
rc=0
out="$(cd "$repo" && STANDARDS_DIR="$std_pr" STUB_MFL_PASS=1 STUB_MFL_ARGS_FILE="$mfl_args_file" PATH="$stub:$PATH" bash "$SCRIPT" --base origin/main 2>&1)" || rc=$?
mfl_args="$(tr '\n' ' ' <"$mfl_args_file")"
if ((rc == 0)) && [[ "$out" == *"PASS  max-file-lines"* && "$mfl_args" == "--root $repo --mode enforcing --base-ref $(git_test_config "$repo" merge-base HEAD origin/main) " ]]; then
  ok "max-file-lines enforces against the merge base"
else
  fail "max-file-lines enforcing args unexpected (rc=$rc, args=$mfl_args): $out"
fi
rm -f "$mfl_args_file"

repo="$TMP/shared-copies-bump"
make_repo "$repo"
mkdir -p "$repo/scripts" "$repo/lib" "$repo/plugins/carrier/lib"
printf 'lib/shared.sh plugins/carrier/lib/shared.sh\n' >"$repo/scripts/shared-copies.txt"
printf '#!/usr/bin/env bash\necho "STALE VERSION: carrier missing bump: patch fragment"\nexit 1\n' >"$repo/scripts/sync-shared-copies.sh"
chmod +x "$repo/scripts/sync-shared-copies.sh"
printf '#!/usr/bin/env bash\necho v1\n' >"$repo/lib/shared.sh"
printf '#!/usr/bin/env bash\necho v1\n' >"$repo/plugins/carrier/lib/shared.sh"
chmod +x "$repo/lib/shared.sh" "$repo/plugins/carrier/lib/shared.sh"
git_test_config "$repo" add scripts lib plugins
git_test_config "$repo" commit -q -m "chore: seed shared copy registry"
git_test_config "$repo" update-ref refs/remotes/origin/main HEAD

printf 'unrelated\n' >"$repo/notes.txt"
list_out="$(cd "$repo" && bash "$SCRIPT" --base origin/main --list 2>&1)"
if [[ "$list_out" == *"shared-copies-bump"* ]]; then
  fail "--list should not select shared-copies-bump for unrelated changes: $list_out"
else
  ok "--list skips shared-copies-bump for unrelated changes"
fi
rm -f "$repo/notes.txt"

printf '#!/usr/bin/env bash\necho v2\n' >"$repo/lib/shared.sh"
list_out="$(cd "$repo" && bash "$SCRIPT" --base origin/main --list 2>&1)"
if [[ "$list_out" == *"shared-copies-bump"* ]]; then
  ok "--list selects shared-copies-bump when a canonical shared source changes"
else
  fail "--list should select shared-copies-bump for canonical change: $list_out"
fi

rc=0
out="$(cd "$repo" && PATH="$stub:$PATH" bash "$SCRIPT" --base origin/main 2>&1)" || rc=$?
if ((rc == 1)) && [[ "$out" == *"FAIL  shared-copies-bump"* && "$out" == *"STALE VERSION: carrier missing bump: patch fragment"* ]]; then
  ok "shared-copies-bump fails locally when carrier bump is missing"
else
  fail "shared-copies-bump failure unexpected (rc=$rc): $out"
fi

printf '#!/usr/bin/env bash\nexit 0\n' >"$repo/scripts/sync-shared-copies.sh"
chmod +x "$repo/scripts/sync-shared-copies.sh"
git_test_config "$repo" checkout -- lib/shared.sh
printf '#!/usr/bin/env bash\necho v2\n' >"$repo/plugins/carrier/lib/shared.sh"
rc=0
out="$(cd "$repo" && PATH="$stub:$PATH" bash "$SCRIPT" --base origin/main 2>&1)" || rc=$?
if ((rc == 0)) && [[ "$out" == *"PASS  shared-copies-bump"* ]]; then
  ok "shared-copies-bump selects registered copy changes and passes when carrier bumps exist"
else
  fail "shared-copies-bump copy pass unexpected (rc=$rc): $out"
fi

repo="$TMP/typos-layering"
make_repo "$repo"
mkdir -p "$TMP/std-typos"
printf '# repo typos\n' >"$repo/_typos.toml"
printf '# org typos\n' >"$TMP/std-typos/_typos.toml"
git_test_config "$repo" add _typos.toml
git_test_config "$repo" commit -q -m "chore: seed repo _typos.toml"
git_test_config "$repo" update-ref refs/remotes/origin/main HEAD
stub_typos="$TMP/stub-typos"
make_stub_bin "$stub_typos"
printf '#!/bin/sh\necho "TYPOS_ARGS=$*" >"%s/typos-args.txt"\nexit 0\n' "$TMP" >"$stub_typos/typos"
chmod +x "$stub_typos/typos"
printf 'hello\n' >"$repo/sample.txt"
rc=0
out="$(cd "$repo" && STANDARDS_DIR="$TMP/std-typos" PATH="$stub_typos:$PATH" bash "$SCRIPT" --base origin/main 2>&1)" || rc=$?
typos_args="$(cat "$TMP/typos-args.txt" 2>/dev/null || true)"
if ((rc == 0)) && [[ "$typos_args" == *"--config $TMP/std-typos/_typos.toml"* ]]; then
  ok "typos prefers STANDARDS_DIR/_typos.toml so org and repo configs layer like CI"
else
  fail "typos should prefer org _typos.toml when STANDARDS_DIR is set (rc=$rc args=$typos_args): $out"
fi

repo="$TMP/js-lint-parity"
make_repo "$repo"
mkdir -p "$repo/plugins/javascript-format/git-hooks"
printf '{}\n' >"$repo/biome.json"
cat >"$repo/plugins/javascript-format/git-hooks/lint.sh" <<'EOF'
#!/bin/sh
echo "JS_LINT_MODE=${1:-staged} PWD=$PWD"
if [ ! -f biome.json ]; then
  echo "MISSING biome.json in $PWD" >&2
  exit 1
fi
if [ "${1:-}" != "--worktree" ]; then
  if ! git diff --cached --name-only --diff-filter=ACMR | grep -qx 'app.mjs'; then
    echo "MISSING staged app.mjs against merge-base" >&2
    exit 1
  fi
fi
if grep -q 'USE_TEMPLATE_WARN' app.mjs 2>/dev/null; then
  echo "app.mjs:1:1: lint/style/useTemplate" >&2
  exit 1
fi
exit 0
EOF
chmod +x "$repo/plugins/javascript-format/git-hooks/lint.sh"
git_test_config "$repo" add biome.json plugins/javascript-format/git-hooks/lint.sh
git_test_config "$repo" commit -q -m "chore: seed js lint hook stub"
git_test_config "$repo" update-ref refs/remotes/origin/main HEAD

printf 'export const msg = "USE_TEMPLATE_WARN";\n' >"$repo/app.mjs"
list_out="$(cd "$repo" && bash "$SCRIPT" --base origin/main --list 2>&1)"
if [[ "$list_out" == *"js-lint"* ]]; then
  ok "--list selects js-lint when JS files change and javascript-format lint hook exists"
else
  fail "--list should select js-lint for JS change: $list_out"
fi

rc=0
out="$(cd "$repo" && PATH="$stub:$PATH" bash "$SCRIPT" --base origin/main 2>&1)" || rc=$?
if ((rc == 1)) && [[ "$out" == *"FAIL  js-lint"* && "$out" == *"lint/style/useTemplate"* ]]; then
  ok "js-lint catches uncommitted JS lint warning in worktree"
else
  fail "js-lint should fail on uncommitted JS warning (rc=$rc): $out"
fi

git_test_config "$repo" add app.mjs
git_test_config "$repo" commit -q -m "feat: add app with warning"
rc=0
out="$(cd "$repo" && PATH="$stub:$PATH" bash "$SCRIPT" --base origin/main 2>&1)" || rc=$?
if ((rc == 1)) && [[ "$out" == *"FAIL  js-lint"* && "$out" == *"lint/style/useTemplate"* ]]; then
  ok "js-lint catches committed JS lint warning across base..HEAD"
else
  fail "js-lint should fail on committed JS warning (rc=$rc): $out"
fi

printf 'export const msg = "clean";\n' >"$repo/app.mjs"
rc=0
out="$(cd "$repo" && PATH="$stub:$PATH" bash "$SCRIPT" --base origin/main 2>&1)" || rc=$?
if ((rc == 0)) && [[ "$out" == *"PASS  js-lint"* ]]; then
  ok "js-lint passes when a committed JS warning is fixed by an uncommitted working-tree edit"
else
  fail "js-lint should pass when uncommitted edit fixes committed JS warning (rc=$rc): $out"
fi

git_test_config "$repo" add app.mjs
git_test_config "$repo" commit -q -m "fix: clean app"
rc=0
out="$(cd "$repo" && PATH="$stub:$PATH" bash "$SCRIPT" --base origin/main 2>&1)" || rc=$?
if ((rc == 0)) && [[ "$out" == *"PASS  js-lint"* ]]; then
  ok "js-lint passes once committed JS warning is fixed"
else
  fail "js-lint should pass when clean (rc=$rc): $out"
fi

shared_lint="$repo/.git/info/lefthook-remotes/standards-main/.lefthook/pre-commit/standards-lint-js.sh"
printf '#!/bin/sh\necho "shared finding in $*"\nexit 1\n' >"$shared_lint"
rc=0
out="$(cd "$repo" && PATH="$stub:$PATH" bash "$SCRIPT" --base origin/main 2>&1)" || rc=$?
if ((rc == 1)) && [[ "$out" == *"FAIL  js-lint"* && "$out" == *"shared finding in app.mjs"* ]]; then
  ok "js-lint fails on a finding of the shared lint hook in the changed file"
else
  fail "js-lint should fail on a shared finding (rc=$rc): $out"
fi

rm "$shared_lint"
rc=0
out="$(cd "$repo" && PATH="$stub:$PATH" bash "$SCRIPT" --base origin/main 2>&1)" || rc=$?
if ((rc == 1)) && [[ "$out" == *"FAIL  js-lint"* && "$out" == *"the shared rules were not checked. Fix: run 'lefthook install'"* ]]; then
  ok "js-lint fails without the shared lint hook and names the fix"
else
  fail "js-lint should fail without the shared lint hook (rc=$rc): $out"
fi
make_shared_biome "$repo/.git/info/lefthook-remotes/standards-main"

stub_old_findings="$TMP/stub-old-findings"
make_stub_bin "$stub_old_findings"
printf '#!/bin/sh\ncase " $* " in *" --linter-enabled=false "* | " --version ") exit 0 ;; esac\necho "a finding that main already has"\nexit 1\n' >"$stub_old_findings/biome"
rc=0
out="$(cd "$repo" && PATH="$stub_old_findings:$PATH" bash "$SCRIPT" --base origin/main 2>&1)" || rc=$?
if ((rc == 0)) && [[ "$out" == *"PASS  biome"* && "$out" == *"PASS  js-lint"* ]]; then
  ok "biome leaves lint findings to js-lint, which reports only those on changed lines"
else
  fail "a lint finding that main already has should not fail biome (rc=$rc): $out"
fi

main_wt="$TMP/main-node-bins"
linked_wt="$TMP/linked-node-bins"
make_repo "$main_wt"
mkdir -p "$main_wt/node_modules/.bin"
printf '#!/bin/sh\necho "MAIN_BIOME_USED" >"%s/main-biome.txt"\nexit 0\n' "$TMP" >"$main_wt/node_modules/.bin/biome"
printf '#!/bin/sh\necho "MAIN_MDL_USED" >"%s/main-mdl.txt"\nexit 0\n' "$TMP" >"$main_wt/node_modules/.bin/markdownlint-cli2"
chmod +x "$main_wt/node_modules/.bin/biome" "$main_wt/node_modules/.bin/markdownlint-cli2"
git_test_config "$main_wt" worktree add -q -b feat/wt-fallback "$linked_wt" HEAD

stub_linked="$TMP/stub-linked"
mkdir -p "$stub_linked"
ln -s "$(command -v node)" "$stub_linked/node"
for tool in shfmt shellcheck ruff lychee goimports actionlint typos; do
  printf '#!/bin/sh\nexit 0\n' >"$stub_linked/$tool"
  chmod +x "$stub_linked/$tool"
done
printf 'export const x = 1;\n' >"$linked_wt/sample.mjs"
printf '# Heading\n' >"$linked_wt/doc.md"
rc=0
out="$(cd "$linked_wt" && PATH="$stub_linked:/usr/bin:/bin" bash "$SCRIPT" --base origin/main 2>&1)" || rc=$?
if ((rc == 0)) && [[ -f "$TMP/main-biome.txt" && -f "$TMP/main-mdl.txt" && "$out" == *"PASS  biome"* && "$out" == *"PASS  markdownlint"* ]]; then
  ok "linked worktree resolves node_modules/.bin/{biome,markdownlint-cli2} from main checkout"
else
  fail "linked worktree main-checkout node_modules fallback failed (rc=$rc): $out"
fi
git_test_config "$main_wt" worktree remove --force "$linked_wt"

lychee_repo="$TMP/lychee-layered"
lychee_std="$TMP/lychee-std"
make_repo "$lychee_repo"
mkdir -p "$lychee_std"
printf 'remap = []\n' >"$lychee_std/lychee.toml"
printf 'remap = []\n' >"$lychee_repo/lychee.toml"
git_test_config "$lychee_repo" add lychee.toml
git_test_config "$lychee_repo" commit -q -m "chore: seed repo lychee.toml"
git_test_config "$lychee_repo" update-ref refs/remotes/origin/main HEAD
printf '# Doc\n' >"$lychee_repo/guide.md"
lychee_stub="$TMP/lychee-stub-bin"
make_stub_bin "$lychee_stub"
cat >"$lychee_stub/lychee" <<EOF
#!/bin/sh
printf '%s\n' "\$@" >"$TMP/lychee-args.txt"
exit 0
EOF
chmod +x "$lychee_stub/lychee"
rc=0
out="$(cd "$lychee_repo" && PATH="$lychee_stub:$PATH" STANDARDS_DIR="$lychee_std" bash "$SCRIPT" --base origin/main 2>&1)" || rc=$?
if ((rc == 0)) && [[ "$out" == *"PASS  lychee-offline"* ]] &&
  grep -qxF "$lychee_std/lychee.toml" "$TMP/lychee-args.txt" &&
  grep -qxF "$lychee_repo/lychee.toml" "$TMP/lychee-args.txt"; then
  ok "lychee-offline layers repo-root lychee.toml after standards lychee.toml"
else
  fail "lychee-offline should pass both standards and repo-root lychee.toml (rc=$rc): $out args=$(cat "$TMP/lychee-args.txt" 2>/dev/null)"
fi

assembled_repo="$TMP/js-lint-assembled"
make_repo "$assembled_repo"
mkdir -p "$assembled_repo/plugins/javascript-format/git-hooks" \
  "$assembled_repo/.dist/test-root/plugins/javascript-format/git-hooks" \
  "$assembled_repo/scripts"
printf '{}\n' >"$assembled_repo/biome.json"
printf '#!/bin/sh\necho "RAW_LINT_MISSING_BUNDLE" >&2\nexit 1\n' >"$assembled_repo/plugins/javascript-format/git-hooks/lint.sh"
printf '#!/bin/sh\necho "ASSEMBLED_LINT_OK" >"%s/assembled-lint.txt"\nexit 0\n' "$TMP" >"$assembled_repo/.dist/test-root/plugins/javascript-format/git-hooks/lint.sh"
cat >"$assembled_repo/scripts/ensure-assembled-plugins.sh" <<'EOF'
#!/usr/bin/env bash
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
case "${1:-}" in
  --should-use) exit 0 ;;
  --resolve) printf '%s/.dist/test-root/%s\n' "$root" "$2" ;;
  *) exit 2 ;;
esac
EOF
chmod +x "$assembled_repo/plugins/javascript-format/git-hooks/lint.sh" \
  "$assembled_repo/.dist/test-root/plugins/javascript-format/git-hooks/lint.sh" \
  "$assembled_repo/scripts/ensure-assembled-plugins.sh"
git_test_config "$assembled_repo" add biome.json plugins/javascript-format/git-hooks/lint.sh scripts/ensure-assembled-plugins.sh
git_test_config "$assembled_repo" commit -q -m "chore: seed assembled js-lint fixture"
git_test_config "$assembled_repo" update-ref refs/remotes/origin/main HEAD
printf 'export const ok = 1;\n' >"$assembled_repo/app.mjs"
rc=0
out="$(cd "$assembled_repo" && PATH="$stub:$PATH" bash "$SCRIPT" --base origin/main 2>&1)" || rc=$?
if ((rc == 0)) && [[ "$out" == *"PASS  js-lint"* && -f "$TMP/assembled-lint.txt" ]]; then
  ok "js-lint runs assembled javascript-format lint hook via ensure-assembled-plugins.sh --resolve"
else
  fail "js-lint should resolve assembled lint hook when bundled copies are absent (rc=$rc): $out"
fi

test_harness::report
