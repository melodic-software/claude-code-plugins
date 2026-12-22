#!/usr/bin/env bash
# test-scope: scripts/check-affected.sh scripts/check-affected-gates.txt scripts/lib/standards-cache.sh
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh" || exit 2
# shellcheck source=test-git-helpers.sh
. "$SELF_DIR/test-git-helpers.sh" || exit 2

unset CI STANDARDS_DIR
tmp="$(mktemp -d)" || exit 2
trap 'rm -rf "$tmp"' EXIT

repo="$tmp/repo"
mkdir -p "$repo/scripts/lib" "$repo/plugins/code-metrics/skills/audit/scripts" "$repo/plugins/guardrails/lib/path-detection" "$repo/.github/workflows"
git_init_test_repo "$repo" || exit 2
cp "$SELF_DIR/check-affected.sh" "$SELF_DIR/check-affected-gates.txt" "$repo/scripts/"
cp "$SELF_DIR/lib/standards-cache.sh" "$SELF_DIR/lib/read-list.sh" "$SELF_DIR/lib/test-git-env.sh" "$repo/scripts/lib/"
cp "$SELF_DIR/../plugins/guardrails/lib/path-detection/machine-path-patterns.sh" "$repo/plugins/guardrails/lib/path-detection/"

for s in check-shell-portability check-changelog-fragments check-stale-base-overlap affected-tests \
  check-spoke-plugin-root check-as-of-recheck check-cost-figures check-cross-plugin-source-drift \
  check-org-repo-tokens check-plugin-imports check-token-literals check-changelog-parity \
  check-changed-skills check-comment-hygiene setup-env check-cant-fail-scan check-pipefail-grep-q \
  check-dead-code-diff; do
  var="STUB_$(printf '%s' "$s" | tr 'a-z-' 'A-Z_')"
  # shellcheck disable=SC2016
  printf '#!/usr/bin/env bash\necho "%s ran: $*" >&2\nexit "${%s:-0}"\n' "$s" "$var" >"$repo/scripts/$s.sh"
  chmod +x "$repo/scripts/$s.sh"
done
printf '#!/usr/bin/env bash\nexit 0\n' >"$repo/plugins/code-metrics/skills/audit/scripts/audit-size.sh"
chmod +x "$repo/plugins/code-metrics/skills/audit/scripts/audit-size.sh"
printf 'import sys\nsys.exit(0)\n' >"$repo/scripts/sync-plugin-options-docs.py"
: >"$repo/_typos.toml"
: >"$repo/.shellcheckrc"
mkdir -p "$repo/lib"
printf '#!/usr/bin/env bash\necho "%s"\n' "$tmp/std" >"$repo/lib/org-standards.sh"
chmod +x "$repo/lib/org-standards.sh"
cat >"$repo/.github/workflows/pr-require-checks.yml" <<'YAML'
jobs:
  lint-repo:
    steps:
      - name: Spell-check
        id: typos
        with:
          config: _typos.toml
          exclude: vendor/**
      - name: Machine paths
        id: machine_paths
        with:
          exclude: >-
            :(exclude)vendor/**
YAML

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

git_test_config "$repo" add -A
git_test_config "$repo" commit -q -m base
git_test_config "$repo" branch -q base

printf '// test-scope: scripts/check-affected.sh\nexport const x: number = 1;\n' >"$repo/scripts/sample.test.ts"
git_test_config "$repo" add scripts/sample.test.ts
git_test_config "$repo" commit -q -m "test: add scoped ts test"

rc=0
err="$(cd "$repo" && STANDARDS_DIR="$std" STUB_POLICY_RATCHETS_FAIL=1 bash scripts/check-affected.sh --base base 2>&1 >/dev/null)" || rc=$?
if ((rc == 1)) && [[ "$err" == *"FAIL policy-ratchets"* && "$err" == *"[cant-fail-test] stub"* ]]; then
  ok "policy-ratchets runs cached standards CLI and fails on blocking findings"
else
  fail "policy-ratchets failure unexpected (rc=$rc): $err"
fi

rc=0
err="$(cd "$repo" && STANDARDS_DIR="$std" STUB_CHECK_CANT_FAIL_SCAN=1 bash scripts/check-affected.sh --base base 2>&1 >/dev/null)" || rc=$?
if ((rc == 1)) && [[ "$err" == *"FAIL cant-fail-scan"* ]]; then
  ok "cant-fail-scan runs on changed test files and fails when scanner exits 1"
else
  fail "cant-fail-scan failure unexpected (rc=$rc): $err"
fi

cat >"$repo/scripts/affected-tests.sh" <<'EOF'
#!/usr/bin/env bash
echo "error: scripts/sample.test.ts declares test-scope globs that match no file of the tree:" >&2
exit 2
EOF
chmod +x "$repo/scripts/affected-tests.sh"
rc=0
err="$(cd "$repo" && STANDARDS_DIR="$std" bash scripts/check-affected.sh --base base --tests 2>&1 >/dev/null)" || rc=$?
if ((rc == 1)) && [[ "$err" == *"FAIL test-scope-globs"* ]]; then
  ok "test-scope-globs checks *.test.ts suites and still fails under --tests"
else
  fail "test-scope-globs for *.test.ts under --tests unexpected (rc=$rc): $err"
fi

printf '#!/usr/bin/env bash\nexit 0\n' >"$repo/scripts/affected-tests.sh"
chmod +x "$repo/scripts/affected-tests.sh"
awk 'BEGIN { for (i = 1; i <= 1005; i++) print "line " i }' >"$repo/big.txt"
git_test_config "$repo" add big.txt scripts/affected-tests.sh
git_test_config "$repo" commit -q -m "feat: add 1005-line file"

rc=0
err="$(cd "$repo" && STANDARDS_DIR="$std" STUB_MAX_LINES_FAIL=1 bash scripts/check-affected.sh --base base 2>&1 >/dev/null)" || rc=$?
if ((rc == 1)) && [[ "$err" == *"FAIL max-file-lines"* && "$err" == *"1005 > 1000"* ]]; then
  ok "max-file-lines triggers when a changed file reaches 1000 physical lines and fails on violations"
else
  fail "max-file-lines failure unexpected (rc=$rc): $err"
fi

rc=0
mfl_args_file="$tmp/mfl-args.txt"
out="$(cd "$repo" && STANDARDS_DIR="$std" STUB_MFL_ARGS_FILE="$mfl_args_file" bash scripts/check-affected.sh --base base 2>"$tmp/clean.err")" || rc=$?
err="$(cat "$tmp/clean.err")"
mfl_args="$(tr '\n' ' ' <"$mfl_args_file")"
if ((rc == 0)) && [[ "$out" == *"passed"* && "$err" != *"CI only: policy-ratchets"* && "$err" != *"CI only: cant-fail-scan"* && "$err" != *"CI only: max-file-lines"* && "$mfl_args" == *"--mode advisory"* && "$mfl_args" != *"--config"* ]]; then
  ok "clean parity run passes in advisory mode without --config when max-file-lines.json is absent"
else
  fail "clean parity run unexpected (rc=$rc) args=$mfl_args out=$out err=$err"
fi

printf '{"schemaVersion":1,"ratchets":{}}\n' >"$repo/.github/max-file-lines.json"
git_test_config "$repo" add .github/max-file-lines.json
git_test_config "$repo" commit -q -m "chore: add max-file-lines config"
rc=0
out="$(cd "$repo" && STANDARDS_DIR="$std" STUB_MFL_ARGS_FILE="$mfl_args_file" bash scripts/check-affected.sh --base base 2>"$tmp/enforcing.err")" || rc=$?
mfl_args="$(tr '\n' ' ' <"$mfl_args_file")"
if ((rc == 0)) && [[ "$mfl_args" == *"--mode enforcing"* && "$mfl_args" == *"--config $repo/.github/max-file-lines.json"* ]]; then
  ok "check-affected passes --mode enforcing and --config when .github/max-file-lines.json exists"
else
  fail "check-affected enforcing args unexpected (rc=$rc) args=$mfl_args out=$out err=$(cat "$tmp/enforcing.err")"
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
