#!/usr/bin/env bash
# test-scope: scripts/check-org-repo-tokens.sh scripts/org-repo-tokens-allow/*
# shellcheck disable=SC2015  # false-positive: pass only prints and counts, so `A && pass || bad` cannot run both
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/test-harness.sh
. "$SCRIPT_DIR/lib/test-harness.sh" || exit 2
# shellcheck source=test-git-helpers.sh
. "$SCRIPT_DIR/test-git-helpers.sh" || exit 2

SUT="$SCRIPT_DIR/check-org-repo-tokens.sh"
TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT

R="$TMP/repo"
mkdir -p "$R/plugins/p/skills/s" "$R/plugins/p/evals/e" "$R/plugins/p/.claude-plugin"
git_init_test_repo "$R" || exit 2
ALLOW="$TMP/allow.tsv"
: >"$ALLOW"

put() {
  mkdir -p "$(dirname "$R/$1")"
  printf '%s\n' "$2" >"$R/$1"
  git_test_config "$R" add "$1"
}
run() {
  OUT=$(ORG_REPO_TOKENS_ROOT="$R" ORG_REPO_TOKENS_ALLOW="$ALLOW" bash "$SUT" 2>"$TMP/err")
  RC=$?
  ERR=$(cat "$TMP/err")
  if [[ "$RC" == "$1" ]]; then pass "$2 (exit $RC)"; else bad "$2" "want exit $1, got $RC; stdout: $OUT; stderr: $ERR"; fi
}

put plugins/p/skills/s/SKILL.md 'Nothing organization-specific here.'
run 0 "a clean tree"
[[ "$OUT" == *"no unexcused"* && -z "$ERR" ]] && pass "clean: statement on stdout only" || bad "clean output" "$OUT / $ERR"

put plugins/p/skills/s/SKILL.md 'Read [the doc](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/x.md) and file at https://github.com/melodic-software/claude-code-plugins/issues/1.
/plugin marketplace add melodic-software/claude-code-plugins
Pointer: melodic-software/standards owns the rule.
Basis: melodic-software/ci-workflows reviewed.
As of 2026-11-19 melodic-software/dotfiles holds it.'
put plugins/p/CHANGELOG.md 'melodic-software/standards'
put plugins/p/.claude-plugin/plugin.json '"repository": "https://github.com/melodic-software/claude-code-plugins"'
put plugins/p/evals/e/case.md 'gh issue create -R melodic-software/other'
put plugins/p/skills/s/x.test.sh 'melodic-software/other'
put plugins/p/skills/s/test_x.py 'melodic-software/other'
run 0 "citation shapes and excluded files pass"

put plugins/p/vendor/kernel/package.json '  "name": "@melodic-software/kernel",'
put plugins/p/skills/s/use.js 'import { a } from "@melodic-software/kernel/a";'
run 0 "a package that a plugin ships passes"
put plugins/p/skills/s/use.js 'import { a } from "@melodic-software/other/a"; // melodic-software/kernel'
run 1 "a package that no plugin ships fails, and so does a repository called like a shipped package"
[[ "$ERR" == *"melodic-software/other (allowed 0)"* && "$ERR" == *"melodic-software/kernel (allowed 0)"* ]] && pass "both tokens are named" || bad "scoped tokens" "$ERR"
git_test_config "$R" rm -q --cached plugins/p/skills/s/use.js

put plugins/p/skills/s/run.md 'gh issue create -R melodic-software/standards'
run 1 "a repository the skill acts on fails"
[[ "$ERR" == *"plugins/p/skills/s/run.md: 1 occurrence(s) of melodic-software/standards (allowed 0), line(s) 1"* ]] && pass "finding names path, token and line" || bad "finding text" "$ERR"
[[ -z "$OUT" ]] && pass "findings stay off stdout" || bad "stdout on findings" "$OUT"

put plugins/p/skills/s/raw.md 'curl https://raw.githubusercontent.com/melodic-software/claude-code-plugins/main/docs/x.md'
put plugins/p/skills/s/pages.md 'see https://melodic-software.github.io/claude-code-plugins/x'
run 1 "an organization pages URL fails"
[[ "$ERR" == *"pages.md: 1 occurrence(s) of melodic-software.github.io/claude-code-plugins"* ]] && pass "the pages token is named" || bad "pages token" "$ERR"
git_test_config "$R" rm -q --cached plugins/p/skills/s/pages.md
printf 'plugins/p/skills/s/run.md\tmelodic-software/standards\t1\tissue target\n' >"$ALLOW"
run 1 "a raw fetch of the own repository is not a citation"
[[ "$ERR" == *"raw.md: 1 occurrence(s) of melodic-software/claude-code-plugins"* && "$ERR" != *"run.md"* ]] && pass "the allowed entry covers run.md only" || bad "allow scoping" "$ERR"

printf 'plugins/p/skills/s/raw.md\tmelodic-software/claude-code-plugins\t1\traw doc\n' >>"$ALLOW"
run 0 "counted entries pass"

put plugins/p/skills/s/run.md 'gh issue create -R melodic-software/standards
gh issue list -R melodic-software/standards.git'
run 1 "a second occurrence above the count fails"

printf 'plugins/p/skills/s/run.md\tmelodic-software/standards\t3\tissue target\nplugins/p/skills/s/raw.md\tmelodic-software/claude-code-plugins\t1\traw doc\n' >"$ALLOW"
run 0 "an entry above the count passes"
[[ "$OUT" == *"notice: plugins/p/skills/s/run.md allows 3 of melodic-software/standards, now 2"* ]] && pass "and asks to lower it" || bad "lower notice" "$OUT"

printf 'plugins/p/skills/s/run.md\tmelodic-software/standards\tmany\n' >"$ALLOW"
run 2 "a malformed allow entry is a usage error"
ORG_REPO_TOKENS_ROOT="$R" ORG_REPO_TOKENS_ALLOW="$TMP/missing.tsv" bash "$SUT" >/dev/null 2>&1
[[ $? == 2 ]] && pass "a missing allow file exits 2" || bad "missing allow file"
ORG_REPO_TOKENS_ROOT="$TMP" ORG_REPO_TOKENS_ALLOW="$ALLOW" bash "$SUT" >/dev/null 2>&1
[[ $? == 2 ]] && pass "a root outside a work tree exits 2" || bad "non-repo root"
: >"$ALLOW"
ERR=$(cd "$TMP" && CHECK_DATA_ROOT="$R" ORG_REPO_TOKENS_ALLOW="$ALLOW" bash "$SUT" 2>&1 >/dev/null)
RC=$?
[[ $RC == 1 && "$ERR" == *"plugins/p/skills/s/run.md: 2 occurrence(s)"* ]] && pass "CHECK_DATA_ROOT names the tree it scans" || bad "CHECK_DATA_ROOT root" "$RC $ERR"
ERR=$(CHECK_DATA_ROOT="$TMP" ORG_REPO_TOKENS_ROOT="$R" ORG_REPO_TOKENS_ALLOW="$ALLOW" bash "$SUT" 2>&1 >/dev/null)
RC=$?
[[ $RC == 1 && "$ERR" == *"plugins/p/skills/s/run.md: 2 occurrence(s)"* ]] && pass "ORG_REPO_TOKENS_ROOT wins over CHECK_DATA_ROOT" || bad "root precedence" "$RC $ERR"

SD="$TMP/sharded"
mkdir -p "$SD/plugins/alpha/skills/a" "$SD/plugins/beta/skills/b" "$SD/scripts/org-repo-tokens-allow"
git_init_test_repo "$SD" || exit 2
printf 'gh issue create -R melodic-software/standards\n' >"$SD/plugins/alpha/skills/a/run.md"
printf 'gh issue create -R melodic-software/dotfiles\n' >"$SD/plugins/beta/skills/b/run.md"
git_test_config "$SD" add plugins
printf 'plugins/alpha/skills/a/run.md\tmelodic-software/standards\t2\talpha reason\n' \
  >"$SD/scripts/org-repo-tokens-allow/alpha.tsv"
printf 'plugins/beta/skills/b/run.md\tmelodic-software/dotfiles\t1\tbeta reason\n' \
  >"$SD/scripts/org-repo-tokens-allow/beta.tsv"
git_test_config "$SD" add scripts
git_test_config "$SD" commit -qm "seed sharded allow"

run_sharded() {
  OUT=$(ORG_REPO_TOKENS_ROOT="$SD" bash "$SUT" "$@" 2>"$TMP/serr")
  RC=$?
  ERR=$(cat "$TMP/serr")
}

run_sharded --check
[[ $RC == 0 && "$OUT" == *"notice: plugins/alpha/skills/a/run.md allows 2 of melodic-software/standards, now 1"* ]] &&
  pass "sharded directory mode passes when actual <= allowed and notices stale row" ||
  bad "sharded default pass" "rc=$RC out=$OUT err=$ERR"

run_sharded --check --strict-stale
[[ $RC == 1 && "$ERR" == *"plugins/alpha/skills/a/run.md allows 2 of melodic-software/standards, now 1"* ]] &&
  pass "--strict-stale fails on stale sharded row" ||
  bad "sharded strict stale" "rc=$RC out=$OUT err=$ERR"

run_sharded --tighten-baseline
diff_files="$(git -C "$SD" status --porcelain scripts/org-repo-tokens-allow)"
if [[ $RC == 0 ]] &&
  grep -qxF $'plugins/alpha/skills/a/run.md\tmelodic-software/standards\t1\talpha reason' "$SD/scripts/org-repo-tokens-allow/alpha.tsv" &&
  [[ "$diff_files" == *"alpha.tsv"* && "$diff_files" != *"beta.tsv"* ]]; then
  pass "--tighten-baseline lowers alpha count preserving reason without touching beta.tsv"
else
  bad "sharded tighten" "rc=$RC out=$OUT err=$ERR diff=$diff_files"
fi

printf 'clean now\n' >"$SD/plugins/alpha/skills/a/run.md"
git_test_config "$SD" add plugins/alpha/skills/a/run.md
run_sharded --check
[[ $RC == 0 && "$OUT" == *"now 0"* ]] && pass "cleared occurrence passes default --check" || bad "cleared default" "rc=$RC out=$OUT"

run_sharded --tighten-baseline
[[ $RC == 0 && ! -e "$SD/scripts/org-repo-tokens-allow/alpha.tsv" && -f "$SD/scripts/org-repo-tokens-allow/beta.tsv" ]] &&
  pass "--tighten-baseline deletes cleared plugin allow file without touching sibling" ||
  bad "sharded delete cleared" "rc=$RC out=$OUT"

printf 'gh issue create -R melodic-software/dotfiles\ngh issue list -R melodic-software/dotfiles\n' >"$SD/plugins/beta/skills/b/run.md"
printf 'gh issue create -R melodic-software/standards\n' >"$SD/plugins/alpha/skills/a/run.md"
git_test_config "$SD" add plugins
run_sharded --tighten-baseline
if [[ $RC == 0 && ! -e "$SD/scripts/org-repo-tokens-allow/alpha.tsv" ]] &&
  grep -qxF $'plugins/beta/skills/b/run.md\tmelodic-software/dotfiles\t1\tbeta reason' "$SD/scripts/org-repo-tokens-allow/beta.tsv"; then
  pass "--tighten-baseline never adds new rows or raises counts"
else
  bad "tighten no-add no-raise" "rc=$RC out=$OUT"
fi
run_sharded --check
[[ $RC == 1 && "$ERR" == *"alpha/skills/a/run.md"* && "$ERR" == *"beta/skills/b/run.md: 2 occurrence(s)"* ]] &&
  pass "--check still strictly fails on new regression and count increase" ||
  bad "strict regression after tighten" "rc=$RC err=$ERR"

printf 'plugins/alpha/skills/a/run.md\tmelodic-software/standards\t1\twrong shard\n' \
  >"$SD/scripts/org-repo-tokens-allow/beta.tsv"
run_sharded --check
[[ $RC == 2 && "$ERR" == *"alpha.tsv"* ]] && pass "misplaced plugin row in wrong shard exits 2" || bad "misplaced shard" "rc=$RC err=$ERR"

printf 'plugins/beta/skills/b/run.md\tmelodic-software/dotfiles\t2\tbeta reason\n' \
  >"$SD/scripts/org-repo-tokens-allow/beta.tsv"
: >"$SD/scripts/org-repo-tokens-allow.tsv"
run_sharded --check
[[ $RC == 2 && "$ERR" == *"org-repo-tokens-allow.tsv"* ]] && pass "coexisting legacy flat allow file exits 2" || bad "legacy coexist" "rc=$RC err=$ERR"
rm -f "$SD/scripts/org-repo-tokens-allow.tsv"

printf '# empty\n' >"$SD/scripts/org-repo-tokens-allow/empty.tsv"
printf 'clean\n' >"$SD/plugins/alpha/skills/a/run.md"
git_test_config "$SD" add plugins/alpha/skills/a/run.md
run_sharded --check
[[ $RC == 0 && "$OUT" == *"empty allow file"* ]] && pass "empty shard notices and passes default --check" || bad "empty shard default" "rc=$RC out=$OUT"
run_sharded --check --strict-stale
[[ $RC == 1 && "$ERR" == *"empty allow file"* ]] && pass "empty shard fails --strict-stale" || bad "empty shard strict" "rc=$RC err=$ERR"

test_harness::report
