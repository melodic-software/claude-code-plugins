#!/usr/bin/env bash
# test-scope: scripts/pre-pr-check.sh scripts/lib/pre-pr-parity.sh scripts/lib/pre-push-extra-checks.sh scripts/check-vocabulary.py scripts/vocabulary-senses.json scripts/check-silent-revert.sh scripts/lib/changed-files.sh scripts/lib/changelog-fragments.sh scripts/lib/silent-revert-*.awk scripts/selection-audit.sh scripts/check-fixture-git-isolation.sh scripts/plan-test-lanes.sh
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_CONFIG STANDARDS_DIR CI_WORKFLOWS_DIR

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
  git_test_config "$dir" checkout -q -b feat/parity
}

make_stub_bin() {
  local dir="$1" tool
  mkdir -p "$dir"
  for tool in shfmt shellcheck ruff biome markdownlint-cli2 lychee goimports actionlint typos; do
    printf '#!/bin/sh\nexit 0\n' >"$dir/$tool"
    chmod +x "$dir/$tool"
  done
}

stub="$TMP/stub"
make_stub_bin "$stub"

repo="$TMP/vocab"
make_repo "$repo"
mkdir -p "$repo/scripts"
cp "$SELF_DIR/check-vocabulary.py" "$SELF_DIR/vocabulary-senses.json" "$repo/scripts/"
git_test_config "$repo" add scripts
git_test_config "$repo" commit -q -m "chore: seed vocab"
git_test_config "$repo" update-ref refs/remotes/origin/main HEAD

retired="$(printf 'Pick the diagram %s first.' "ru""ng")"
printf '%s\n' "$retired" >"$repo/notes.txt"
rc=0
out="$(cd "$repo" && PATH="$stub:$PATH" bash "$SCRIPT" --base origin/main 2>&1)" || rc=$?
if ((rc == 1)) && [[ "$out" == *"FAIL  vocabulary"* && "$out" == *"notes.txt:1: rung:"* ]]; then
  ok "pre-pr-check runs check-vocabulary.py on changed files and fails on retired sense"
else
  fail "vocabulary failure unexpected (rc=$rc): $out"
fi

printf 'Pick the diagram form first.\n' >"$repo/notes.txt"
rc=0
out="$(cd "$repo" && PATH="$stub:$PATH" bash "$SCRIPT" --base origin/main 2>&1)" || rc=$?
if ((rc == 0)) && [[ "$out" == *"PASS  vocabulary"* ]]; then
  ok "pre-pr-check passes check-vocabulary.py when changed files are clean"
else
  fail "vocabulary pass unexpected (rc=$rc): $out"
fi

repo="$TMP/graphql"
make_repo "$repo"
ciw="$TMP/ci-workflows"
mkdir -p "$repo/.github/scripts/graphql-operations" "$repo/lib" "$repo/node_modules/graphql" \
  "$ciw/.github/actions/check-graphql-operations" "$ciw/schemas/github"
: >"$repo/.github/scripts/graphql-operations/unextractable.txt"
: >"$ciw/schemas/github/schema.docs.graphql.gz"
cat >"$ciw/.github/actions/check-graphql-operations/check.cjs" <<'JS'
const args = process.argv.slice(2);
console.log("GQL_ARGS=" + args.join(" "));
if (process.env.STUB_GQL_FAIL === "1") {
  console.error("invalid GraphQL field");
  process.exit(1);
}
process.exit(0);
JS
git_test_config "$repo" add .github
git_test_config "$repo" commit -q -m "chore: seed graphql allowlist"
git_test_config "$repo" update-ref refs/remotes/origin/main HEAD

printf '#!/usr/bin/env bash\necho ok\n' >"$repo/lib/query.sh"
chmod +x "$repo/lib/query.sh"
rc=0
out="$(cd "$repo" && CI_WORKFLOWS_DIR="$ciw" STUB_GQL_FAIL=1 PATH="$stub:$PATH" bash "$SCRIPT" --base origin/main 2>&1)" || rc=$?
if ((rc == 1)) && [[ "$out" == *"FAIL  graphql-operations"* && "$out" == *"invalid GraphQL field"* ]]; then
  ok "pre-pr-check runs graphql-operations when lib/plugins/.github source changes and fails on invalid op"
else
  fail "graphql-operations failure unexpected (rc=$rc): $out"
fi

rc=0
out="$(cd "$repo" && CI_WORKFLOWS_DIR="$ciw" PATH="$stub:$PATH" bash "$SCRIPT" --base origin/main 2>&1)" || rc=$?
if ((rc == 0)) && [[ "$out" == *"PASS  graphql-operations"* ]]; then
  ok "pre-pr-check passes graphql-operations when check.cjs succeeds"
else
  fail "graphql-operations pass unexpected (rc=$rc): $out"
fi

repo="$TMP/silent-revert"
make_repo "$repo"
mkdir -p "$repo/scripts"
cat >"$repo/scripts/check-silent-revert.sh" <<'SH'
#!/usr/bin/env bash
echo "SILENT_REVERT_ARGS=$*"
if [[ "${STUB_SR_FAIL:-0}" == "1" ]]; then
  echo "SILENT REVERT SUSPECTED"
  exit 1
fi
exit 0
SH
chmod +x "$repo/scripts/check-silent-revert.sh"
git_test_config "$repo" add scripts
git_test_config "$repo" commit -q -m "chore: seed silent revert stub"
git_test_config "$repo" update-ref refs/remotes/origin/main HEAD

printf 'change\n' >"$repo/notes.txt"
git_test_config "$repo" add notes.txt
git_test_config "$repo" commit -q -m "docs: update notes"
rc=0
out="$(cd "$repo" && STUB_SR_FAIL=1 PATH="$stub:$PATH" bash "$SCRIPT" --base origin/main 2>&1)" || rc=$?
if ((rc == 1)) && [[ "$out" == *"FAIL  silent-revert"* && "$out" == *"SILENT_REVERT_ARGS=--commit "* ]]; then
  ok "pre-pr-check runs check-silent-revert.sh on synthetic squash commit against merge-base and surfaces failures"
else
  fail "silent-revert failure unexpected (rc=$rc): $out"
fi

rc=0
out="$(cd "$repo" && PATH="$stub:$PATH" bash "$SCRIPT" --base origin/main 2>&1)" || rc=$?
if ((rc == 0)) && [[ "$out" == *"PASS  silent-revert"* ]]; then
  ok "pre-pr-check passes silent-revert when clean"
else
  fail "silent-revert pass unexpected (rc=$rc): $out"
fi

repo_sr_real="$TMP/silent-revert-real"
make_repo "$repo_sr_real"
mkdir -p "$repo_sr_real/scripts/lib"
cp "$SELF_DIR/check-silent-revert.sh" "$repo_sr_real/scripts/"
cp "$SELF_DIR/lib/changed-files.sh" \
  "$SELF_DIR/lib/changelog-fragments.sh" \
  "$SELF_DIR/lib/silent-revert-attributed-lines.awk" \
  "$SELF_DIR/lib/silent-revert-block-units.awk" \
  "$SELF_DIR/lib/silent-revert-moved-lines.awk" \
  "$repo_sr_real/scripts/lib/"
git_test_config "$repo_sr_real" add scripts
git_test_config "$repo_sr_real" commit -q -m "chore: seed real silent-revert"
git_test_config "$repo_sr_real" update-ref refs/remotes/origin/main HEAD
awk 'BEGIN { for (i = 1; i <= 220; i++) printf "line-%03d unique branch payload content here\n", i }' >"$repo_sr_real/draft.txt"
git_test_config "$repo_sr_real" add draft.txt
git_test_config "$repo_sr_real" commit -q -m "feat: add 220-line draft"
printf 'rewritten concise final text\n' >"$repo_sr_real/draft.txt"
git_test_config "$repo_sr_real" add draft.txt
git_test_config "$repo_sr_real" commit -q -m "refactor: rewrite own draft"
rc=0
out="$(cd "$repo_sr_real" && PATH="$stub:$PATH" bash "$SCRIPT" --base origin/main 2>&1)" || rc=$?
if ((rc == 0)) && [[ "$out" == *"PASS  silent-revert"* ]]; then
  ok "silent-revert does not false-positive when a branch rewrites its own 200+ line addition"
else
  fail "silent-revert self-rewrite should pass (rc=$rc): $out"
fi

repo="$TMP/audit-timeout"
make_repo "$repo"
mkdir -p "$repo/scripts"
cat >"$repo/scripts/selection-audit.sh" <<'SH'
#!/usr/bin/env bash
if [[ "${STUB_AUDIT_SLEEP:-0}" == "1" ]]; then
  sleep 10
fi
if [[ "${STUB_AUDIT_READ_STDIN:-0}" == "1" ]]; then
  cat >/dev/null
fi
if [[ -n "${STUB_AUDIT_REPORT:-}" ]]; then
  printf '%s\n' "$STUB_AUDIT_REPORT"
fi
echo "AUDIT_ARGS=$*"
exit "${STUB_AUDIT_RC:-0}"
SH
chmod +x "$repo/scripts/selection-audit.sh"
git_test_config "$repo" add scripts
git_test_config "$repo" commit -q -m "chore: seed selection-audit stub"
git_test_config "$repo" update-ref refs/remotes/origin/main HEAD

printf 'notes\n' >"$repo/doc.txt"
list_out="$(cd "$repo" && bash "$SCRIPT" --base origin/main --list 2>&1)"
if [[ "$list_out" == *"selection-audit"* ]]; then
  fail "selection-audit should not run without changed test files: $list_out"
else
  ok "selection-audit is NOT selected when no test file changed"
fi

printf '#!/usr/bin/env bash\necho ok\n' >"$repo/scripts/demo.test.sh"
chmod +x "$repo/scripts/demo.test.sh"
if [[ "$(uname -s 2>/dev/null)" == "Linux" ]] && command -v strace >/dev/null 2>&1; then
  rc=0
  out="$(cd "$repo" && STUB_AUDIT_READ_STDIN=1 PATH="$stub:$PATH" bash "$SCRIPT" --base origin/main 2>&1)" || rc=$?
  if ((rc == 0)) && [[ "$out" == *"PASS  selection-audit"* ]]; then
    ok "selection-audit redirects </dev/null so stdin-reading child never hangs"
  else
    fail "selection-audit stdin test failed (rc=$rc): $out"
  fi

  rc=0
  out="$(cd "$repo" && PRE_PR_SELECTION_AUDIT_TIMEOUT_SEC=1 STUB_AUDIT_SLEEP=1 PATH="$stub:$PATH" bash "$SCRIPT" --base origin/main 2>&1)" || rc=$?
  if ((rc == 0)) && [[ "$out" == *"SKIP  selection-audit"* && "$out" == *"budget exhausted locally"* ]]; then
    ok "selection-audit skips cleanly to CI when local timeout budget is exhausted"
  else
    fail "selection-audit timeout bound unexpected (rc=$rc): $out"
  fi

  rc=0
  out="$(cd "$repo" && STUB_AUDIT_RC=1 STUB_AUDIT_REPORT=$'Commit abc, shard 0/1, 1 suite(s): 1 traced, 0 not traced (budget).\n**Trace error**\nNo gap: every file a traced suite read selects that suite.' PATH="$stub:$PATH" bash "$SCRIPT" --base origin/main 2>&1)" || rc=$?
  if ((rc == 1)) && [[ "$out" == *"FAIL  selection-audit"* && "$out" == *"**Trace error**"* ]]; then
    ok "selection-audit fails on Trace error even when report prints 0 not traced (budget) and No gap"
  else
    fail "selection-audit trace error should fail (rc=$rc): $out"
  fi

  rc=0
  out="$(cd "$repo" && STUB_AUDIT_RC=1 STUB_AUDIT_REPORT=$'Commit abc, shard 0/1, 2 suite(s): 1 traced, 1 not traced (budget).\n**Not traced, so not checked**\nNo gap: every file a traced suite read selects that suite.' PATH="$stub:$PATH" bash "$SCRIPT" --base origin/main 2>&1)" || rc=$?
  if ((rc == 0)) && [[ "$out" == *"SKIP  selection-audit"* && "$out" == *"budget exhausted locally"* ]]; then
    ok "selection-audit skips cleanly when nonzero suites are untraced for budget with no gaps or trace errors"
  else
    fail "selection-audit nonzero budget skip unexpected (rc=$rc): $out"
  fi

  rc=0
  out="$(cd "$repo" && STUB_AUDIT_RC=1 STUB_AUDIT_REPORT=$'Commit abc, shard 0/1, 1 suite(s): 1 traced, 0 not traced (budget).\n**Gaps**: 1' PATH="$stub:$PATH" bash "$SCRIPT" --base origin/main 2>&1)" || rc=$?
  if ((rc == 1)) && [[ "$out" == *"FAIL  selection-audit"* ]]; then
    ok "selection-audit still fails on real selection gaps"
  else
    fail "selection-audit real failure unexpected (rc=$rc): $out"
  fi
else
  ok "selection-audit Linux strace checks skipped on non-Linux host"
fi

repo="$TMP/fgi-paths"
make_repo "$repo"
mkdir -p "$repo/scripts"
cat >"$repo/scripts/check-fixture-git-isolation.sh" <<'SH'
#!/usr/bin/env bash
echo "FGI_ARGS=$*"
exit "${STUB_FGI_RC:-0}"
SH
chmod +x "$repo/scripts/check-fixture-git-isolation.sh"
git_test_config "$repo" add scripts
git_test_config "$repo" commit -q -m "chore: seed fgi stub"
git_test_config "$repo" update-ref refs/remotes/origin/main HEAD

printf '#!/usr/bin/env bash\necho ok\n' >"$repo/scripts/one.test.sh"
chmod +x "$repo/scripts/one.test.sh"
rc=0
out="$(cd "$repo" && STUB_FGI_RC=1 PATH="$stub:$PATH" bash "$SCRIPT" --base origin/main 2>&1)" || rc=$?
if ((rc == 1)) && [[ "$out" == *"FAIL  fixture-git-isolation"* && "$out" == *"FGI_ARGS=--paths scripts/one.test.sh"* ]]; then
  ok "pre-pr-check runs fixture-git-isolation in incremental --paths mode for changed test files"
else
  fail "fixture-git-isolation incremental invocation unexpected (rc=$rc): $out"
fi

repo="$TMP/plan-lanes"
make_repo "$repo"
mkdir -p "$repo/scripts"
cat >"$repo/scripts/plan-test-lanes.sh" <<'SH'
#!/usr/bin/env bash
echo "PLAN_ARGS=$*"
if [[ "${STUB_PLAN_FAIL:-0}" == "1" ]]; then
  echo "plan-test-lanes: scripts/orphan.test.mjs is a selected Node suite that no lane runs"
  exit 2
fi
exit 0
SH
chmod +x "$repo/scripts/plan-test-lanes.sh"
git_test_config "$repo" add scripts
git_test_config "$repo" commit -q -m "chore: seed plan-test-lanes stub"
git_test_config "$repo" update-ref refs/remotes/origin/main HEAD

printf 'export const x = 1;\n' >"$repo/scripts/orphan.test.mjs"
rc=0
out="$(cd "$repo" && STUB_PLAN_FAIL=1 PATH="$stub:$PATH" bash "$SCRIPT" --base origin/main 2>&1)" || rc=$?
if ((rc == 1)) && [[ "$out" == *"FAIL  plan-test-lanes"* && "$out" == *"is a selected Node suite that no lane runs"* ]]; then
  ok "pre-pr-check runs plan-test-lanes on changed test files and fails on domain exit 2"
else
  fail "plan-test-lanes failure unexpected (rc=$rc): $out"
fi

repo="$TMP/root-claude-and-spokes"
make_repo "$repo"
mkdir -p "$repo/scripts" "$repo/plugins/demo/reference" "$TMP/std-bidi/components/bidi-unicode"
printf '#!/usr/bin/env bash\nexit 0\n' >"$repo/scripts/check-skill-size-ratchets.sh"
chmod +x "$repo/scripts/check-skill-size-ratchets.sh"
: >"$TMP/std-bidi/components/bidi-unicode/check-bidi-unicode.mjs"
git_test_config "$repo" add scripts
git_test_config "$repo" commit -q -m "chore: seed skill-size stub"
git_test_config "$repo" update-ref refs/remotes/origin/main HEAD

printf '# Root CLAUDE\n' >"$repo/CLAUDE.md"
list_out="$(cd "$repo" && STANDARDS_DIR="$TMP/std-bidi" bash "$SCRIPT" --base origin/main --list 2>&1)"
if [[ "$list_out" == *"bidi-unicode"* ]]; then
  ok "--list selects bidi-unicode when root CLAUDE.md changes"
else
  fail "root CLAUDE.md should select bidi-unicode: $list_out"
fi
rm -f "$repo/CLAUDE.md"

for spoke_trigger in plugins/demo/reference/guide.md scripts/spoke-size-exemptions.txt; do
  printf 'edit\n' >"$repo/$spoke_trigger"
  list_out="$(cd "$repo" && bash "$SCRIPT" --base origin/main --list 2>&1)"
  if [[ "$list_out" == *"skill-size-ratchets"* ]]; then
    ok "--list selects skill-size-ratchets when $spoke_trigger changes"
  else
    fail "$spoke_trigger should select skill-size-ratchets: $list_out"
  fi
  rm -f "$repo/$spoke_trigger"
done

repo="$TMP/glossary-and-suffixes"
make_repo "$repo"
mkdir -p "$repo/scripts" "$TMP/std-glossary/components/glossary-policy"
cp "$SELF_DIR/check-banned-suffixes.mjs" "$repo/scripts/"
: >"$repo/scripts/banned-suffix-baseline.txt"
cat >"$TMP/std-glossary/components/glossary-policy/check-glossaries.mjs" <<'JS'
process.exit(process.env.STUB_GLOSSARY_FAIL === "1" ? 1 : 0);
JS
git_test_config "$repo" add scripts
git_test_config "$repo" commit -q -m "chore: seed suffix and glossary checks"
git_test_config "$repo" update-ref refs/remotes/origin/main HEAD

printf '# Glossary\n' >"$repo/GLOSSARY.md"
list_out="$(cd "$repo" && STANDARDS_DIR="$TMP/std-glossary" bash "$SCRIPT" --base origin/main --list 2>&1)"
if [[ "$list_out" == *"glossary-policy"* ]]; then
  ok "--list selects glossary-policy when GLOSSARY.md changes"
else
  fail "GLOSSARY.md should select glossary-policy: $list_out"
fi
rc=0
out="$(cd "$repo" && STANDARDS_DIR="$TMP/std-glossary" STUB_GLOSSARY_FAIL=1 PATH="$stub:$PATH" bash "$SCRIPT" --base origin/main 2>&1)" || rc=$?
if ((rc == 1)) && [[ "$out" == *"FAIL  glossary-policy"* ]]; then
  ok "pre-pr-check runs glossary-policy and fails when check-glossaries.mjs exits 1"
else
  fail "glossary-policy failure unexpected (rc=$rc): $out"
fi
rm -f "$repo/GLOSSARY.md"

printf 'export const x = 1;\n' >"$repo/scripts/bad-helper.mjs"
rc=0
out="$(cd "$repo" && PATH="$stub:$PATH" bash "$SCRIPT" --base origin/main 2>&1)" || rc=$?
if ((rc == 1)) && [[ "$out" == *"FAIL  banned-suffixes"* && "$out" == *"bad-helper.mjs"* ]]; then
  ok "pre-pr-check runs banned-suffixes and blocks new banned noise-word files"
else
  fail "banned-suffixes failure unexpected (rc=$rc): $out"
fi
rm -f "$repo/scripts/bad-helper.mjs"

test_harness::report
