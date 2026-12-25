#!/usr/bin/env bash
# test-scope: scripts/pre-push-branch-checks.sh scripts/lib/pre-push-extra-checks.sh scripts/check-fixture-git-isolation.sh scripts/check-vocabulary.py scripts/vocabulary-senses.json scripts/check-skill-size-ratchets.sh scripts/check-skill-size-ratchets.py scripts/check-shell-portability.sh scripts/lib/shell-portability-scope.sh
set -uo pipefail

unset GITHUB_EVENT_NAME MERGE_GROUP_BASE_SHA CHANGELOG_PR_HEAD CHANGELOG_HEAD_REF \
  CHANGELOG_PR_AUTHOR GITHUB_REPOSITORY VALIDATE_CONTRACTS_BASE_REF CHECK_DATA_ROOT CHANGELOG_PARITY_ROOT \
  STANDARDS_DIR STANDARDS_SYNC_GUARD_EXEMPT

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2

# shellcheck source=test-git-helpers.sh
. "$SELF_DIR/test-git-helpers.sh" || exit 2
# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh" || exit 2
# shellcheck source=lib/fixture-tree.sh
. "$SELF_DIR/lib/fixture-tree.sh" || exit 2

case "$(uname -s 2>/dev/null)" in
  MINGW* | MSYS* | CYGWIN*)
    printf 'SKIP: on Windows pre-push-branch-checks.sh leaves checks to CI; Linux CI covers them\n'
    test_harness::report
    exit 0
    ;;
  *) ;;
esac

ZERO=0000000000000000000000000000000000000000
TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT

repo="$TMP/repo"
std="$TMP/standards"
mkdir -p "$repo/scripts/lib" "$repo/plugins/demo/skills/alpha" "$std/distribution"

cat >"$std/distribution/dest-paths.json" <<'JSON'
{
  "targets": {
    "melodic-software/claude-code-plugins": [
      "plugins/guardrails/lib/path-detection/hardcoded-path-patterns.sh"
    ]
  }
}
JSON

cp "$SELF_DIR/pre-push-branch-checks.sh" \
  "$SELF_DIR/check-vocabulary.py" \
  "$SELF_DIR/vocabulary-senses.json" \
  "$SELF_DIR/check-shell-portability.sh" \
  "$SELF_DIR/shell-portability-tokens.txt" \
  "$SELF_DIR/check-fixture-git-isolation.sh" \
  "$SELF_DIR/check-pipefail-grep-q.sh" \
  "$repo/scripts/"
cp "$SELF_DIR/lib/changed-files.sh" \
  "$SELF_DIR/lib/generated-checks.sh" \
  "$SELF_DIR/lib/shell-portability-scope.sh" \
  "$SELF_DIR/lib/pre-push-extra-checks.sh" \
  "$SELF_DIR/lib/gate-entry.sh" \
  "$SELF_DIR/lib/token-scan.sh" \
  "$SELF_DIR/lib/read-list.sh" \
  "$SELF_DIR/lib/awk-probe.sh" \
  "$SELF_DIR/lib/shell-portability-scan.awk" \
  "$SELF_DIR/lib/fixture-git-isolation-scan.awk" \
  "$SELF_DIR/lib/pipefail-grep-q-lexer.awk" \
  "$repo/scripts/lib/"

for noop in check-changelog-fragments.sh check-changelog-parity.sh; do
  printf '#!/usr/bin/env bash\nexit 0\n' >"$repo/scripts/$noop"
  chmod +x "$repo/scripts/$noop"
done
printf 'process.exit(0);\n' >"$repo/scripts/generate-cheatsheet.mjs"
printf '#!/usr/bin/env bash\n[[ "${STUB_SKILL_SIZE_FAIL:-0}" == "1" ]] && { echo "OVERSIZED SKILL"; exit 1; }\nexit 0\n' >"$repo/scripts/check-skill-size-ratchets.sh"
chmod +x "$repo/scripts/check-skill-size-ratchets.sh"
: >"$repo/scripts/node-subprojects.txt"
: >"$repo/scripts/outside-node-packages.txt"
: >"$repo/scripts/outside-node-exclusions.txt"
printf 'clean seed\n' >"$repo/README.md"

git_init_test_repo "$repo" || exit 2
git_test_config "$repo" branch -M main
git_test_config "$repo" add -A
git_test_config "$repo" commit -qm "chore: seed"
git_test_config "$repo" update-ref refs/remotes/origin/main HEAD

commit() { git_test_config "$repo" add -A && git_test_config "$repo" commit -qm "$1"; }
topic() { git_test_config "$repo" checkout -q -f -B "${1:-topic}" main && git_test_config "$repo" clean -qfdx; }

run_hook() {
  local sha
  sha="$(git -C "$repo" rev-parse HEAD)"
  out="$(cd "$repo" && printf 'refs/heads/topic %s refs/heads/topic %s\n' "$sha" "$ZERO" |
    STANDARDS_DIR="$std" PRE_PUSH_BRANCH_CHECKS_DEADLINE_MS=30000 \
      env "$@" bash scripts/pre-push-branch-checks.sh origin 2>&1)"
  rc=$?
}

topic
retired="$(printf 'Pick the diagram %s first.' "ru""ng")"
printf '%s\n' "$retired" >"$repo/notes.txt"
commit "docs: retired vocab"
run_hook
if ((rc == 1)) && [[ "$out" == *"notes.txt:1: rung:"* && "$out" == *"vocabulary failed"* ]]; then
  ok "vocabulary catches retired sense in changed file"
else
  fail "vocabulary should fail (rc=$rc): $out"
fi

run_hook PRE_PUSH_VOCABULARY_MAX_LINES=0
if ((rc == 1)) && [[ "$out" == *"vocabulary failed"* ]]; then
  ok "PRE_PUSH_VOCABULARY_MAX_LINES=0 disables the cap"
else
  fail "PRE_PUSH_VOCABULARY_MAX_LINES=0 should still fail (rc=$rc): $out"
fi

printf 'line1\nline2\n' >>"$repo/notes.txt"
commit "docs: multi-line vocab file"
run_hook PRE_PUSH_VOCABULARY_MAX_LINES=1
if ((rc == 0)) && [[ "$out" != *"left to CI"* ]]; then
  ok "vocabulary cleanly defers bulk diffs above PRE_PUSH_VOCABULARY_MAX_LINES without tripping watchdog"
else
  fail "vocabulary line cap should cleanly defer bulk diff (rc=$rc): $out"
fi

topic
mkdir -p "$repo/plugins/demo/skills/alpha"
printf '# Skill\n' >"$repo/plugins/demo/skills/alpha/SKILL.md"
commit "docs: skill edit"
run_hook STUB_SKILL_SIZE_FAIL=1
if ((rc == 1)) && [[ "$out" == *"OVERSIZED SKILL"* && "$out" == *"skill-size-ratchets failed"* ]]; then
  ok "skill-size-ratchets runs when plugins/*/skills/* changes and blocks on failure"
else
  fail "skill-size-ratchets should fail on skill edit (rc=$rc): $out"
fi

topic
printf 'notes\n' >"$repo/docs-note.txt"
commit "docs: non-skill edit"
run_hook STUB_SKILL_SIZE_FAIL=1
if ((rc == 0)); then
  ok "skill-size-ratchets is path-gated and skipped for non-skill edits"
else
  fail "skill-size-ratchets should not run on non-skill edit (rc=$rc): $out"
fi

topic
gnu_sed_tool="se""d"
{
  printf '#!/usr/bin/env bash\nset -euo pipefail\n'
  printf '%s -i '\''s/a/b/'\'' file.txt\n' "$gnu_sed_tool"
} >"$repo/scripts/non-portable.sh"
chmod +x "$repo/scripts/non-portable.sh"
commit "feat: non-portable in-place edit"
run_hook
if ((rc == 1)) && [[ "$out" == *"PORTABILITY:"* && "$out" == *"shell-portability failed"* ]]; then
  ok "shell-portability catches GNU-only construct in changed .sh file"
else
  fail "shell-portability should fail on GNU-only in-place edit (rc=$rc): $out"
fi

run_hook PRE_PUSH_SHELL_PORTABILITY_MAX_LINES=1
if ((rc == 0)) && [[ "$out" != *"left to CI"* ]]; then
  ok "shell-portability cleanly defers files above PRE_PUSH_SHELL_PORTABILITY_MAX_LINES without tripping watchdog"
else
  fail "shell-portability line cap should cleanly defer oversized file (rc=$rc): $out"
fi

topic
corrupt_std="$TMP/corrupt-standards"
mkdir -p "$corrupt_std/distribution"
printf '{not valid json\n' >"$corrupt_std/distribution/dest-paths.json"
printf 'clean note\n' >"$repo/clean-note.txt"
commit "docs: clean note with corrupt standards index"
out="$(cd "$repo" && printf 'refs/heads/topic %s refs/heads/topic %s\n' "$(git -C "$repo" rev-parse HEAD)" "$ZERO" |
  STANDARDS_DIR="$corrupt_std" PRE_PUSH_BRANCH_CHECKS_DEADLINE_MS=30000 \
    bash scripts/pre-push-branch-checks.sh origin 2>&1)"
rc=$?
if ((rc == 0)) && [[ "$out" == *"sync-manifest-guard could not run (exit 2); left to CI."* ]]; then
  ok "sync-manifest-guard fails closed (exit 2, reported to CI) on corrupt dest-paths.json"
else
  fail "corrupt dest-paths.json should report exit 2 left to CI (rc=$rc): $out"
fi

topic
cat >"$repo/scripts/leaky-fixture.test.sh" <<'SH'
#!/usr/bin/env bash
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
d="$(mktemp -d)" || exit 2
git -C "$d" init -q
SH
chmod +x "$repo/scripts/leaky-fixture.test.sh"
commit "test: leaky fixture"
run_hook
if ((rc == 1)) && [[ "$out" == *"FIXTURE GIT ISOLATION"* && "$out" == *"fixture-git-isolation failed"* ]]; then
  ok "fixture-git-isolation --paths catches unisolated git fixture in changed test file"
else
  fail "fixture-git-isolation should block push on leaky test (rc=$rc): $out"
fi

topic
mkdir -p "$repo/plugins/guardrails/lib/path-detection"
printf '# edited locally\n' >"$repo/plugins/guardrails/lib/path-detection/hardcoded-path-patterns.sh"
commit "fix: edit standards-managed file"
run_hook
if ((rc == 1)) && [[ "$out" == *"SYNC-MANAGED FILE: plugins/guardrails/lib/path-detection/hardcoded-path-patterns.sh"* && "$out" == *"sync-manifest-guard failed"* ]]; then
  ok "sync-manifest-guard blocks consumer edits to standards-managed files"
else
  fail "sync-manifest-guard should block managed-file edit (rc=$rc): $out"
fi

topic chore/standards-sync
mkdir -p "$repo/plugins/guardrails/lib/path-detection"
printf '# synced\n' >"$repo/plugins/guardrails/lib/path-detection/hardcoded-path-patterns.sh"
commit "chore: sync standards"
run_hook
if ((rc == 0)); then
  ok "sync-manifest-guard exempts chore/standards-sync branch"
else
  fail "sync-manifest-guard should exempt chore/standards-sync (rc=$rc): $out"
fi

test_harness::report
