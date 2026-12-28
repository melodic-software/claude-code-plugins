#!/usr/bin/env bash
# test-scope: scripts/check-git-hook-time-budget.sh scripts/git-hook-time-budget-test-fixtures.sh
set -uo pipefail
unset GITHUB_ACTIONS GIT_DIR GIT_WORK_TREE GIT_CONFIG

# shellcheck source=git-hook-time-budget-test-fixtures.sh
. "$(dirname "${BASH_SOURCE[0]}")/git-hook-time-budget-test-fixtures.sh" || exit 2

FIXTURE_FILE_COUNT=17
RECORD_COMMIT="git diff --cached --name-only | wc -l | tr -d ' ' >'$TMP/REC/staged'"
RECORD_PUSH="printf '%s %s\n' \"\$1\" \"\$2\" >'$TMP/REC/args'; cat >'$TMP/REC/stdin'; git rev-parse HEAD HEAD~1 >'$TMP/REC/heads'; git remote get-url origin >'$TMP/REC/fetch-url'"

r="$TMP/fast"
make_root "$r" "${RECORD_COMMIT//REC/fast/rec}" "${RECORD_PUSH//REC/fast/rec}"
if out="$(gate --root "$r" --force --runs 1 --budget-ms $((400 * x)) 2>&1)"; then
  ok "fast entries pass, with the entry whose tool is missing left out of the total"
else
  fail "fast entries should pass: $out"
fi
if [[ "$out" == *commit-entry*push-entry*"every hook is within its budget"* ]]; then
  ok "the report names each entry"
else
  fail "the report should name each entry: $out"
fi
if [[ "$out" == *"skip-entry"*"skipped: no-such-tool is not installed"* ]]; then
  ok "an entry whose tool is missing is reported as skipped with the tool"
else
  fail "the skipped entry should be named with its tool: $out"
fi
if [[ "$(cat "$r/rec/staged" 2>/dev/null)" == "$FIXTURE_FILE_COUNT" ]]; then
  ok "the pre-commit entry sees the fixture's $FIXTURE_FILE_COUNT files staged"
else
  fail "the pre-commit entry should see $FIXTURE_FILE_COUNT staged files, saw: $(cat "$r/rec/staged" 2>/dev/null)"
fi
if [[ "$(cat "$r/rec/args" 2>/dev/null)" == "origin https://example.invalid/repo.git" ]]; then
  ok "the pre-push entry gets the remote name and URL"
else
  fail "the pre-push entry args were: $(cat "$r/rec/args" 2>/dev/null)"
fi
if [[ "$(cat "$r/rec/fetch-url" 2>/dev/null)" == "https://example.invalid/repo.git" ]]; then
  ok "the push clone fetches from the URL that the pre-push entry gets, so a hook can trust its tracking refs"
else
  fail "the fetch URL of origin in the push clone was: $(cat "$r/rec/fetch-url" 2>/dev/null)"
fi
mapfile -t heads <"$r/rec/heads" 2>/dev/null
if [[ "${heads[1]:-}" == "$(g "$r" rev-parse HEAD)" && "$(cat "$r/rec/stdin" 2>/dev/null)" == "refs/heads/hook-budget-check ${heads[0]:-none} refs/heads/hook-budget-check 0000000000000000000000000000000000000000" ]]; then
  ok "the pre-push entry reads one commit past HEAD of the real tree, pushed as a new non-default branch"
else
  fail "the pre-push entry stdin lines were: $(cat "$r/rec/stdin" 2>/dev/null); heads: ${heads[*]:-none}"
fi

r="$TMP/shared-ruff"
make_root "$r" 'grep -q "^line-length" .ruff-standards.toml' ':'
echo 'extend = ".ruff-standards.toml"' >"$r/ruff.toml"
echo 'line-length = 88' >"$r/.ruff-standards.toml"
if out="$(gate --root "$r" --force --runs 1 2>&1)" && grep -qE '^  commit-entry +[0-9.]+ s .* exit 0$' <<<"$out"; then
  ok "the fixture has the shared Ruff file that ruff.toml extends"
else
  fail "commit-entry should find .ruff-standards.toml in the fixture: $out"
fi

shared_biome=.github/standards/biome/biome.json
r="$TMP/shared-biome"
make_root "$r" "grep -q linter $shared_biome" ':'
mkdir -p "$r/${shared_biome%/*}"
echo '{ "linter": {} }' >"$r/$shared_biome"
if out="$(gate --root "$r" --force --runs 1 2>&1)" && grep -qE '^  commit-entry +[0-9.]+ s .* exit 0$' <<<"$out"; then
  ok "the fixture has the shared Biome file that biome.json extends"
else
  fail "commit-entry should find $shared_biome in the fixture: $out"
fi

RECORD_RANGE='git diff --name-only "$(git symbolic-ref --short refs/remotes/origin/HEAD)...HEAD" | wc -l | tr -d " " >'"'$TMP/wide/rec/range'"
r="$TMP/linked"
make_root "$r" 'touch "${0%/*}/seen-through-link"' ':'
env -u MSYS bash "$SCRIPT" --sizes 120 --ref-ms 1000 --ref-host-ms 1000 --root "$r" --force --runs 1 >/dev/null 2>&1
if [[ -e "$r/.lefthook/pre-commit/seen-through-link" ]]; then
  ok "a remote entry runs from a link to the real root, not a copy of it, with MSYS unset as on an Actions runner"
else
  fail "the remote entry should run through a link to $r; its write did not land there, so the root was copied"
fi
rm -f "$r/.lefthook/pre-commit/seen-through-link"
env MSYS_NO_PATHCONV=1 MSYS2_ARG_CONV_EXCL='*' timeout 120 bash "$SCRIPT" --sizes 120 --ref-ms 1000 --ref-host-ms 1000 --root "$r" --force --runs 1 </dev/null >/dev/null 2>&1
if [[ -e "$r/.lefthook/pre-commit/seen-through-link" ]]; then
  ok "the remote root is still linked when MSYS argument conversion is off (MSYS_NO_PATHCONV=1, MSYS2_ARG_CONV_EXCL='*')"
else
  fail "with MSYS argument conversion off the remote root was not linked, so the entry never ran through it"
fi

r="$TMP/wide"
make_root "$r" ':' "$RECORD_RANGE"
g "$r" update-ref refs/remotes/origin/main HEAD
g "$r" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main
mkdir -p "$r/plugins/wide"
for i in $(seq 1 1500); do printf 'file %d\n' "$i" >"$r/plugins/wide/f$i.txt"; done
g "$r" add -A
g "$r" commit -q -m "a 1500-file change past origin/main"
gate --root "$r" --force --runs 1 >/dev/null 2>&1
if [[ "$(cat "$r/rec/range" 2>/dev/null)" == "$FIXTURE_FILE_COUNT" ]]; then
  ok "a 1500-file change past origin/main still gives the pre-push entry only the fixture commit's $FIXTURE_FILE_COUNT files"
else
  fail "the pre-push range should hold $FIXTURE_FILE_COUNT fixture files whatever the change's size, held: $(cat "$r/rec/range" 2>/dev/null)"
fi

r="$TMP/branchchecks"
make_root "$r" ':' "${RECORD_RANGE//wide/branchchecks}
printf '%s\\n' \"\$PRE_PUSH_BRANCH_CHECKS_DEADLINE_MS\" >'$r/rec/deadline'"
mkdir -p "$r/scripts"
printf '%s\n' '#!/usr/bin/env bash' 'default_deadline_ms=1200' 'exit 0' >"$r/scripts/pre-push-branch-checks.sh"
g "$r" add -A
g "$r" commit -q -m "a root with the branch checks script"
gate --root "$r" --force --runs 1 >/dev/null 2>&1
if [[ "$(cat "$r/rec/range" 2>/dev/null)" == "$((FIXTURE_FILE_COUNT + 1))" ]] && [[ "$(g "$r" diff --name-only)" == "" ]]; then
  ok "where the root has the branch checks script, the fixture commit also changes it, so the push runs every whole-branch check"
else
  fail "the fixture commit should add scripts/pre-push-branch-checks.sh to the $FIXTURE_FILE_COUNT fixture files and leave the root untouched, held: $(cat "$r/rec/range" 2>/dev/null)"
fi
if [[ "$(cat "$r/rec/deadline" 2>/dev/null)" == 1200 ]]; then
  ok "the gate gives the branch checks that script's own default deadline, scaled by the push ratio"
else
  fail "at ratio 1 the deadline should be the script's default_deadline_ms of 1200, held: $(cat "$r/rec/deadline" 2>/dev/null)"
fi
printf '%s\n' '#!/usr/bin/env bash' 'exit 0' >"$r/scripts/pre-push-branch-checks.sh"
g "$r" commit -q -am "the branch checks script without its deadline line"
out="$(gate --root "$r" --force --runs 1 2>&1)"
rc=$?
if ((rc == 2)) && [[ "$out" == *"has no default_deadline_ms=<ms> line"* ]]; then
  ok "a branch checks script with no default deadline line stops the gate instead of judging against the budget"
else
  fail "the gate should exit 2 when HEAD's branch checks script has no default_deadline_ms line (exit $rc): $out"
fi

r="$TMP/overline"
printf '%s\n' 'self=pre-push-branch-checks.sh checks_ran=1 started=1 budget_ms=1500 budget_text="the 1500 ms deadline" parallel_started=""' \
  "$(sed -n '/^since_ms() /p; /^report_time() {$/,/^}$/p' "$SELF_DIR/pre-push-branch-checks.sh")" report_time >"$TMP/overline.sh"
overline="$(bash "$TMP/overline.sh" 2>&1)"
for code in 1 127; do
  make_root "$r-$code" ':' "echo \"$overline\" >&2
echo 'push-entry: the real failure' >&2
exit $code"
  out="$(gate --root "$r-$code" --force --runs 1 2>&1)"
  if [[ "$overline" == "pre-push-branch-checks.sh: "*" ms, over the 1500 ms deadline"* && "$out" == *"push-entry: the real failure"* && "$out" != *"pre-push-branch-checks.sh: "* ]]; then
    ok "the log excerpt of an entry that exits $code leaves out the branch checks' own over-time line, which the gate's lower deadline sets off"
  else
    fail "the excerpt of an entry that exits $code should show its failure without the branch checks' over-time line ($overline): $out"
  fi
done

r="$TMP/ownroot"
make_root "$r" ':' ':'
mkdir -p "$r/scripts"
printf '%s\n' 'pre-push:' '  jobs:' '    - name: own-root' '      run: scripts/pp.sh {1}' >>"$r/lefthook.yml"
printf '%s\n' '#!/usr/bin/env bash' 'cd "$(dirname "$0")/.." || exit 2' "${RECORD_RANGE//wide/ownroot}" >"$r/scripts/pp.sh"
chmod +x "$r/scripts/pp.sh"
g "$r" add -A
g "$r" commit -q -m "a run: entry that checks the tree holding its script"
g "$r" update-ref refs/remotes/origin/main HEAD
g "$r" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main
mkdir -p "$r/plugins/wide"
for i in $(seq 1 1500); do printf 'file %d\n' "$i" >"$r/plugins/wide/f$i.txt"; done
g "$r" add -A
g "$r" commit -q -m "a 1500-file change past origin/main"
gate --root "$r" --force --runs 1 >/dev/null 2>&1
if [[ "$(cat "$r/rec/range" 2>/dev/null)" == "$FIXTURE_FILE_COUNT" ]]; then
  ok "a run: entry whose script checks its own tree runs from the push clone, so it sees only the fixture commit's $FIXTURE_FILE_COUNT files"
else
  fail "the run: entry should see $FIXTURE_FILE_COUNT files in the push clone's fixture range, saw: $(cat "$r/rec/range" 2>/dev/null)"
fi

r="$TMP/extends"
make_root "$r" ':' ':'
mkdir -p "$r/hooks" "$r/scripts"
printf '%s\n' 'pre-commit:' '  jobs:' '    - name: slow-extended' '      run: scripts/slow.sh' >"$r/hooks/a.yml"
printf '%s\n' '#!/bin/sh' 'sleep 3' >"$r/scripts/slow.sh"
chmod +x "$r/scripts/slow.sh"
extending() {
  printf '%s\n' 'skip_lfs: true' "extends: [\"$1\"]" >"$r/lefthook.yml"
  g "$r" add -A && g "$r" commit -q -m "extend $1"
  out="$(GITHUB_ACTIONS=true gate --root "$r" --force --runs 1 --budget-ms 500 2>&1)"
  rc=$?
}
extending 'hooks/*.yml'
if ((rc == 1)) && [[ "$out" == *"slow-extended"*"over its scaled budget"* ]]; then
  ok "a slow job of a file that a glob in extends matches fails the gate"
else
  fail "the job of the extended file should be over the budget (rc=$rc): $out"
fi
extending 'hooks/gone.yml'
if ((rc == 2)) && [[ "$out" == *"extends names hooks/gone.yml"*"lefthook.yml: its hook jobs cannot be listed"*"Fix: "*"Not a fix: "* && "$out" != *"not applicable"* ]]; then
  ok "a root config whose jobs cannot be listed stops the gate"
else
  fail "an unreadable extends entry should exit 2 (rc=$rc): $out"
fi

test_harness::report
