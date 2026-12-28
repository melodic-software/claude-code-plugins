#!/usr/bin/env bash
# test-scope: scripts/check-affected.sh scripts/check-affected-gates.txt scripts/lib/standards-cache.sh scripts/lib/standards-cache-*.awk scripts/plugin-bundles.d/contracts.txt
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh" || exit 2
# shellcheck source=test-git-helpers.sh
. "$SELF_DIR/test-git-helpers.sh" || exit 2
# shellcheck source=lib/check-affected-harness.sh
. "$SELF_DIR/lib/check-affected-harness.sh" || exit 2

unset CI STANDARDS_DIR
tmp="$(mktemp -d)" || exit 2
trap 'rm -rf "$tmp"' EXIT

repo="$tmp/repo"
mkdir -p "$repo/scripts/lib" "$repo/plugins/guardrails/lib/path-detection" "$repo/.github"
git_init_test_repo "$repo" || exit 2
cp "$SELF_DIR/check-affected.sh" "$SELF_DIR/shellcheck-scripts.sh" "$SELF_DIR/check-affected-gates.txt" "$repo/scripts/"
cp "$SELF_DIR/lib/standards-cache.sh" "$SELF_DIR"/lib/standards-cache-*.awk "$SELF_DIR/lib/read-list.sh" "$SELF_DIR/lib/run-checks-excludes.sh" "$SELF_DIR/lib/test-git-env.sh" "$repo/scripts/lib/"
patterns_lib=plugins/guardrails/lib/path-detection/machine-path-patterns.sh
pattern_source="$(bash "$SELF_DIR/ensure-assembled-plugins.sh" --resolve "$patterns_lib")" || exit 2
cp "$pattern_source" "$repo/$patterns_lib"

write_check_stubs "$repo/scripts" setup-env check-cant-fail-scan check-pipefail-grep-q check-dead-code-diff check-skill-size-ratchets
printf 'import sys\nsys.exit(0)\n' >"$repo/scripts/sync-plugin-options-docs.py"
: >"$repo/_typos.toml"
: >"$repo/.shellcheckrc"
mkdir -p "$repo/lib"
printf '#!/usr/bin/env bash\necho "%s"\n' "$tmp/std" >"$repo/lib/org-standards.sh"
chmod +x "$repo/lib/org-standards.sh"
printf '{"checks": {"runChecks": {"typosExclude": "vendor/**", "machineSpecificPathsExclude": ":(exclude)vendor/**"}}}\n' >"$repo/automation.json"

std="$tmp/std"
mkdir -p "$std/components/policy-ratchets" "$std/components/max-file-lines"
: >"$std/_typos.toml"
: >"$std/.shellcheckrc"
cat >"$std/components/policy-ratchets/check-policy-ratchets.mjs" <<'EOF'
import process from "node:process";
if (process.env.STUB_POLICY_RATCHETS_FAIL === "1") {
  process.stderr.write("[error] sample.test.ts:1: [cant-fail-test] stub\n");
  process.exit(1);
}
process.stdout.write("policy-ratchets (enforcing): 0 blocking\n");
EOF
cat >"$std/components/max-file-lines/check-max-file-lines.mjs" <<'EOF'
import fs from "node:fs";
import process from "node:process";
if (process.env.STUB_MFL_ARGS_FILE) {
  fs.writeFileSync(process.env.STUB_MFL_ARGS_FILE, `${process.argv.slice(2).join("\n")}\n`, "utf8");
}
if (process.env.STUB_MAX_LINES_FAIL === "1") {
  process.stderr.write("big.txt: max-file-lines: 1005 > 1000\n");
  process.exit(1);
}
process.stdout.write("max-file-lines: 0 findings\n");
EOF

mkdir -p "$tmp/bin"
printf '#!/usr/bin/env bash\nexit 0\n' >"$tmp/bin/typos"
chmod +x "$tmp/bin/typos"
export PATH="$tmp/bin:$PATH"

commit_all "$repo" base
git_test_config "$repo" branch -q base

printf '// test-scope: scripts/check-affected.sh\nexport const x: number = 1;\n' >"$repo/scripts/sample.test.ts"
git_test_config "$repo" add scripts/sample.test.ts
git_test_config "$repo" commit -q -m "test: add scoped ts test"

run STANDARDS_DIR="$std" STUB_POLICY_RATCHETS_FAIL=1 -- --base base
if ((RC == 1)) && [[ "$ERR" == *"FAIL policy-ratchets"* && "$ERR" == *"[cant-fail-test] stub"* ]]; then
  ok "policy-ratchets runs cached standards CLI and fails on blocking findings"
else
  fail "policy-ratchets failure unexpected (rc=$RC): $ERR"
fi

run STANDARDS_DIR="$std" STUB_CHECK_CANT_FAIL_SCAN=1 -- --base base
if ((RC == 1)) && [[ "$ERR" == *"FAIL cant-fail-scan"* ]]; then
  ok "cant-fail-scan runs on changed test files and fails when scanner exits 1"
else
  fail "cant-fail-scan failure unexpected (rc=$RC): $ERR"
fi

cat >"$repo/scripts/affected-tests.sh" <<'EOF'
#!/usr/bin/env bash
echo "error: scripts/sample.test.ts declares test-scope globs that match no file of the tree:" >&2
exit 2
EOF
chmod +x "$repo/scripts/affected-tests.sh"
run STANDARDS_DIR="$std" -- --base base --tests
if ((RC == 1)) && [[ "$ERR" == *"FAIL test-scope-globs"* ]]; then
  ok "test-scope-globs checks *.test.ts suites and still fails under --tests"
else
  fail "test-scope-globs for *.test.ts under --tests unexpected (rc=$RC): $ERR"
fi

printf '#!/usr/bin/env bash\nexit 0\n' >"$repo/scripts/affected-tests.sh"
chmod +x "$repo/scripts/affected-tests.sh"
git_test_config "$repo" add scripts/affected-tests.sh
git_test_config "$repo" commit -q -m "chore: restore the passing stub"

run STANDARDS_DIR="$std" STUB_MAX_LINES_FAIL=1 -- --base base
if ((RC == 1)) && [[ "$ERR" == *"FAIL max-file-lines"* && "$ERR" == *"1005 > 1000"* ]]; then
  ok "max-file-lines runs the cached standards CLI on any change and fails on its findings"
else
  fail "max-file-lines failure unexpected (rc=$RC): $ERR"
fi

mfl_args_file="$tmp/mfl-args.txt"
run STANDARDS_DIR="$std" STUB_MFL_ARGS_FILE="$mfl_args_file" -- --base base
mfl_args="$(tr '\n' ' ' <"$mfl_args_file")"
if ((RC == 0)) && [[ "$OUT" == *"passed"* && "$ERR" != *"CI only: policy-ratchets"* && "$ERR" != *"CI only: cant-fail-scan"* && "$ERR" != *"CI only: max-file-lines"* && "$mfl_args" == "--root $repo --mode enforcing --base-ref $(git_test_config "$repo" rev-parse base) " ]]; then
  ok "clean parity run passes, enforcing max-file-lines against the merge base"
else
  fail "clean parity run unexpected (rc=$RC) args=$mfl_args out=$OUT err=$ERR"
fi

printf 'import os, sys\nprint("ABOVE  pyright: stub", *sys.argv[1:])\nsys.exit(int(os.environ.get("STUB_PYRIGHT", "0")))\n' >"$repo/scripts/lint-ratchet.py"
git_test_config "$repo" add scripts/lint-ratchet.py
git_test_config "$repo" commit -q -m "feat: add the pyright comparison"
pyright_base="$(git -C "$repo" rev-parse HEAD)"
pyright_on_change() {
  local file="$1"
  git_test_config "$repo" checkout -q --detach "$pyright_base"
  mkdir -p "$repo/$(dirname "$file")"
  printf '{}\n' >"$repo/$file"
  git_test_config "$repo" add "$file"
  git_test_config "$repo" commit -q -m "feat: change $file"
  rc=0
  err="$(cd "$repo" && STANDARDS_DIR="$std" STUB_PYRIGHT="$2" bash scripts/check-affected.sh --base "$pyright_base" 2>&1)" || rc=$?
}

for file in lib/new.py lib/new.pyi pyrightconfig.json; do
  pyright_on_change "$file" 1
  if ((rc == 1)) && [[ "$err" == *"FAIL lint-ratchet-pyright"* && "$err" == *"ABOVE  pyright: stub pyright --base-ref $pyright_base"* ]]; then
    ok "a changed $file compares Pyright findings with the merge base and fails on a rise"
  else
    fail "a changed $file should fail on a Pyright rise (rc=$rc): $err"
  fi
done
pyright_on_change lib/new.py 0
if ((rc == 0)) && [[ "$err" != *"SKIP lint-ratchet-pyright"* ]]; then
  ok "a changed Python file without a Pyright rise passes"
else
  fail "a changed Python file without a Pyright rise should pass (rc=$rc): $err"
fi
pyright_on_change lib/notes.txt 1
if ((rc == 0)) && [[ "$err" == *"SKIP lint-ratchet-pyright (no Python file or pyrightconfig.json changed, or checker absent)"* ]]; then
  ok "a change without Python skips the Pyright comparison and says so"
else
  fail "a change without Python should skip the Pyright comparison (rc=$rc): $err"
fi

git_test_config "$repo" checkout -q --detach base
mkdir -p "$repo/plugins/demo/skills/s"
printf 'x\n' >"$repo/plugins/demo/skills/s/notes.txt"
git_test_config "$repo" add plugins/demo
git_test_config "$repo" commit -q -m "feat: change a skill"
run STANDARDS_DIR="$std" STUB_CHECK_SKILL_SIZE_RATCHETS=1 -- --base base
if ((RC == 1)) && [[ "$ERR" == *"FAIL skill-size-ratchets"* && "$ERR" == *"check-skill-size-ratchets ran: --check"* && "$ERR" != *"CI only: skill-size-ratchets"* ]]; then
  ok "a changed skill file runs the skill size check and fails on its findings"
else
  fail "a changed skill file should run the skill size check (rc=$RC): $ERR"
fi
git_test_config "$repo" checkout -q "$pyright_base"
run STANDARDS_DIR="$std" STUB_CHECK_SKILL_SIZE_RATCHETS=1 -- --base base
if [[ "$ERR" == *"SKIP skill-size-ratchets (no changed skill file or checker absent)"* ]]; then
  ok "a change without a skill file skips the skill size check and says so"
else
  fail "a change without a skill file should skip the skill size check (rc=$RC): $ERR"
fi

foreign_repo="$tmp/foreign-repo"
git_test_config "$tmp" clone -q "$repo" "$foreign_repo"
printf '#!/usr/bin/env bash\necho ok\n' >"$foreign_repo/scripts/extra.sh"
chmod +x "$foreign_repo/scripts/extra.sh"
git_test_config "$foreign_repo" add scripts/extra.sh
git_test_config "$foreign_repo" commit -q -m "feat: foreign shell change"
rc=0
err="$(CHECK_DATA_ROOT="$foreign_repo" STANDARDS_DIR="$std" STUB_CHECK_DEAD_CODE_DIFF=1 STUB_CHECK_PIPEFAIL_GREP_Q=1 bash "$repo/scripts/check-affected.sh" --base origin/base --no-fetch 2>&1 >/dev/null)" || rc=$?
if ((rc == 0)) && [[ "$err" == *"SKIP dead-code-diff (checker scans its own script tree; skipped in foreign mode)"* && "$err" == *"SKIP pipefail-grep-q (checker scans its own script tree; skipped in foreign mode)"* ]]; then
  ok "foreign mode skips script-tree-rooted parity gates instead of scanning the tools checkout"
else
  fail "foreign mode should skip dead-code-diff and pipefail-grep-q (rc=$rc): $err"
fi

test_harness::report
