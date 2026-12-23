#!/usr/bin/env bash
# test-scope: scripts/check-git-hook-time-budget.sh scripts/git-hook-time-budget-test-fixtures.sh
set -uo pipefail
unset GITHUB_ACTIONS GIT_DIR GIT_WORK_TREE GIT_CONFIG

# shellcheck source=git-hook-time-budget-test-fixtures.sh
. "$(dirname "${BASH_SOURCE[0]}")/git-hook-time-budget-test-fixtures.sh" || exit 2

RECORD_COMMIT="git diff --cached --name-only | wc -l | tr -d ' ' >'$TMP/REC/staged'"
RECORD_PUSH="printf '%s %s\n' \"\$1\" \"\$2\" >'$TMP/REC/args'; cat >'$TMP/REC/stdin'; git rev-parse HEAD HEAD~1 >'$TMP/REC/heads'"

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
if [[ "$(cat "$r/rec/staged" 2>/dev/null)" == 11 ]]; then
  ok "the pre-commit entry sees the fixture's 11 files staged"
else
  fail "the pre-commit entry should see 11 staged files, saw: $(cat "$r/rec/staged" 2>/dev/null)"
fi
if [[ "$(cat "$r/rec/args" 2>/dev/null)" == "origin https://example.invalid/repo.git" ]]; then
  ok "the pre-push entry gets the remote name and URL"
else
  fail "the pre-push entry args were: $(cat "$r/rec/args" 2>/dev/null)"
fi
mapfile -t heads <"$r/rec/heads" 2>/dev/null
if [[ "${heads[1]:-}" == "$(g "$r" rev-parse HEAD)" && "$(cat "$r/rec/stdin" 2>/dev/null)" == "refs/heads/hook-budget-check ${heads[0]:-none} refs/heads/hook-budget-check 0000000000000000000000000000000000000000" ]]; then
  ok "the pre-push entry reads one commit past HEAD of the real tree, pushed as a new non-default branch"
else
  fail "the pre-push entry stdin lines were: $(cat "$r/rec/stdin" 2>/dev/null); heads: ${heads[*]:-none}"
fi

# shellcheck disable=SC2016
RECORD_RANGE='git diff --name-only "$(git symbolic-ref --short refs/remotes/origin/HEAD)...HEAD" | wc -l | tr -d " " >'"'$TMP/wide/rec/range'"
r="$TMP/linked"
# shellcheck disable=SC2016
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
if [[ "$(cat "$r/rec/range" 2>/dev/null)" == 11 ]]; then
  ok "a 1500-file change past origin/main still gives the pre-push entry only the fixture commit's 11 files"
else
  fail "the pre-push range should hold the one fixture file whatever the change's size, held: $(cat "$r/rec/range" 2>/dev/null)"
fi

r="$TMP/branchchecks"
make_root "$r" ':' "${RECORD_RANGE//wide/branchchecks}
printf '%s\\n' \"\$PRE_PUSH_BRANCH_CHECKS_DEADLINE_MS\" >'$r/rec/deadline'"
mkdir -p "$r/scripts"
printf '%s\n' '#!/usr/bin/env bash' 'default_deadline_ms=1200' 'exit 0' >"$r/scripts/pre-push-branch-checks.sh"
g "$r" add -A
g "$r" commit -q -m "a root with the branch checks script"
gate --root "$r" --force --runs 1 >/dev/null 2>&1
if [[ "$(cat "$r/rec/range" 2>/dev/null)" == 12 ]] && [[ "$(g "$r" diff --name-only)" == "" ]]; then
  ok "where the root has the branch checks script, the fixture commit also changes it, so the push runs every whole-branch check"
else
  fail "the fixture commit should add scripts/pre-push-branch-checks.sh to the 11 fixture files and leave the root untouched, held: $(cat "$r/rec/range" 2>/dev/null)"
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
# shellcheck disable=SC2016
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
if [[ "$(cat "$r/rec/range" 2>/dev/null)" == 11 ]]; then
  ok "a run: entry whose script checks its own tree runs from the push clone, so it sees only the fixture commit's 11 files"
else
  fail "the run: entry should check the push clone's 11-file fixture range, not the real checkout's change, held: $(cat "$r/rec/range" 2>/dev/null)"
fi

r="$TMP/standards-remote"
std_dir="$TMP/std-cache"
mkdir -p "$std_dir/components/lefthook" "$std_dir/.lefthook/pre-commit" "$std_dir/.lefthook/pre-push"
cat >"$std_dir/components/lefthook/format-grouped.yaml" <<'YAML'
pre-commit:
  jobs:
    - name: standards-format
      tags:
        - format
      group:
        parallel: true
        jobs:
          - name: standards-format-shell
            script: standards-format-shell.sh
            runner: sh
            args: "{staged_files}"
            glob:
              - "*.sh"
              - "**/*.sh"
          - name: standards-format-js
            script: standards-format-js.sh
            runner: sh
            args: "{staged_files}"
            glob:
              - "*.js"
              - "**/*.js"
YAML
cat >"$std_dir/components/lefthook/guardrails.yaml" <<'YAML'
pre-push:
  jobs:
    - name: standards-pre-push-content
      script: standards-pre-push-content.sh
      runner: sh
      use_stdin: true
YAML
# shellcheck disable=SC2016
printf '%s\n' '#!/bin/sh' 'case "$0" in */info/lefthook-remotes/*) ;; *) exit 0 ;; esac' '[ "$#" -gt 0 ] || exit 1' 'exit 0' >"$std_dir/.lefthook/pre-commit/standards-format-shell.sh"
# shellcheck disable=SC2016
printf '%s\n' '#!/bin/sh' 'case "$0" in */info/lefthook-remotes/*) ;; *) exit 0 ;; esac' 'sleep 5' >"$std_dir/.lefthook/pre-commit/standards-format-js.sh"
# shellcheck disable=SC2016
printf '%s\n' '#!/bin/sh' 'case "$0" in */info/lefthook-remotes/*) ;; *) exit 0 ;; esac' 'exit 0' >"$std_dir/.lefthook/pre-push/standards-pre-push-content.sh"
chmod +x "$std_dir/.lefthook/pre-commit/"*.sh "$std_dir/.lefthook/pre-push/"*.sh
make_root "$r" 'sleep 0.1' ':'
cat >"$r/lefthook.yml" <<'YAML'
skip_lfs: true
remotes:
  - git_url: https://github.com/melodic-software/standards
    ref: main
    configs:
      - components/lefthook/format-grouped.yaml
      - components/lefthook/guardrails.yaml
pre-commit:
  piped: true
  exclude_tags:
    - standards-format-js
YAML
g "$r" add -A && g "$r" commit -q -m "use standards remote"
out="$(STANDARDS_DIR="$std_dir" gate --root "$r" --force --runs 1 --budget-ms $((800 * x)) 2>&1)"
rc=$?
if ((rc == 0)) && [[ "$out" == *"group standards-format (parallel):"* && "$out" == *"standards-format-shell"* && "$out" == *"standards-format-js"*"outside the total: lefthook.yml exclude_tags skips it here"* && "$out" == *"standards-pre-push-content"* && "$out" == *"outside the total: shipped plugin hook (not loaded by root lefthook.yml)"* ]]; then
  ok "cached standards remote hooks are timed with parallel groups, {staged_files} globs, and exclude_tags while shipped plugin hooks stay outside root total"
else
  fail "cached standards remote timing unexpected (rc=$rc): $out"
fi
sed -i.bak 's/- standards-format-js$/- standards-format/' "$r/lefthook.yml"
out="$(STANDARDS_DIR="$std_dir" gate --root "$r" --force --runs 1 --budget-ms $((800 * x)) 2>&1)"
mv "$r/lefthook.yml.bak" "$r/lefthook.yml"
if [[ "$out" == *"standards-format-shell"*"outside the total: lefthook.yml exclude_tags skips it here"*"standards-format-js"* ]]; then
  ok "a standards remote's group named under exclude_tags stays outside the total"
else
  fail "the excluded standards group should stay outside the total: $out"
fi

out="$(STANDARDS_DIR="" gate --root "$r" --force --runs 1 --budget-ms $((800 * x)) 2>&1)"
rc=$?
if ((rc == 0)) && [[ "$out" == *"WARNING: lefthook.yml: there is no standards checkout"*"format-grouped.yaml components/lefthook/guardrails.yaml"* && "$out" == *"commit-entry"* && "$out" != *"shipped plugin hook (not loaded by root lefthook.yml)"* && "$out" != *"no entry ran"* ]]; then
  ok "when standards cache is absent locally, the gate warns and shipped plugin hooks stay in the budget total instead of timing zero entries"
else
  fail "absent standards cache should keep shipped plugin hooks in total (rc=$rc): $out"
fi
mkdir -p "$r/scripts"
printf '%s\n' '# run in CI' 'commit-entry' >"$r/scripts/plugin-hook-ci-jobs.txt"
out="$(STANDARDS_DIR="" gate --root "$r" --force --runs 1 --budget-ms $((800 * x)) 2>&1)"
if [[ "$out" == *"commit-entry"*"outside the total: shipped plugin hook (not loaded by root lefthook.yml)"* ]]; then
  ok "with no standards cache, a plugin entry scripts/plugin-hook-ci-jobs.txt names stays outside the total"
else
  fail "the listed plugin entry should stay outside the total: $out"
fi
rm -r "$r/scripts"

printf '%s\n' '#!/bin/sh' 'exit 0' >"$std_dir/.lefthook/pre-commit/standards-format-js.sh"
ci_gate() {
  out="$(env GITHUB_ACTIONS=true bash "$SCRIPT" --sizes 120 --ref-ms 1000 --ref-host-ms 1000 --runs 1 --budget-ms $((800 * x)) "$@" 2>&1)"
  rc=$?
}
STANDARDS_DIR="$std_dir" ci_gate --root "$r" --force
if ((rc == 0)) && [[ "$out" == *"standards-format-shell"*"every hook is within its budget"* && "$out" != *FAIL* ]]; then
  ok "in CI the gate passes when every remote config is found and every tool is there"
else
  fail "the CI run with a standards checkout should pass (rc=$rc): $out"
fi
mv "$std_dir/components/lefthook/guardrails.yaml" "$TMP/moved-guardrails.yaml"
STANDARDS_DIR="$std_dir" ci_gate --root "$r" --force
if ((rc == 2)) && [[ "$out" == *"FAIL: lefthook.yml: $std_dir does not have the standards files it loads: components/lefthook/guardrails.yaml,"*"Fix: "*"Not a fix: "* ]]; then
  ok "in CI a remote config the standards checkout does not have stops the gate"
else
  fail "a remote config missing from the checkout should exit 2 in CI (rc=$rc): $out"
fi
out="$(STANDARDS_DIR="$std_dir" GITHUB_ACTIONS=true gate --root "$r" --force --scope-only 2>/dev/null)"
if [[ "$out" == applies=true ]]; then
  ok "--scope-only does not need the remote configs"
else
  fail "--scope-only should print applies=true with a remote config missing, got: $out"
fi
out="$(STANDARDS_DIR="$std_dir" gate --root "$r" --force --runs 1 --budget-ms $((800 * x)) 2>&1)"
rc=$?
if ((rc == 0)) && [[ "$out" == *"WARNING: lefthook.yml: $std_dir does not have the standards files it loads: components/lefthook/guardrails.yaml"* ]]; then
  ok "locally the same missing config is a warning"
else
  fail "a remote config missing locally should only warn (rc=$rc): $out"
fi
mv "$TMP/moved-guardrails.yaml" "$std_dir/components/lefthook/guardrails.yaml"

cp "$r/lefthook.yml" "$TMP/readable-lefthook.yml"
unread_remote() {
  local what=$1 named=$2
  STANDARDS_DIR="$std_dir" ci_gate --root "$r" --force
  if ((rc == 2)) && [[ "$out" == *"FAIL: lefthook.yml: "*"$named"*"Fix: "*"Not a fix: "* ]]; then
    ok "in CI $what stops the gate"
  else
    fail "in CI $what should exit 2 naming $named (rc=$rc): $out"
  fi
  out="$(gate --root "$r" --standards "$std_dir" --runs 1 2>&1)"
  rc=$?
  if ((rc == 2)) && [[ "$out" == *"FAIL: lefthook.yml: "*"$named"* ]]; then
    ok "with --standards $what stops the gate outside CI too"
  else
    fail "with --standards $what should exit 2 naming $named (rc=$rc): $out"
  fi
  cp "$TMP/readable-lefthook.yml" "$r/lefthook.yml"
}
printf '%s\n' 'remotes:' '  - git_url: https://github.com/melodic-software/standards' \
  '    configs: [components/lefthook/format-grouped.yaml]' >"$r/lefthook.yml"
unread_remote "a standards remote with a flow-style configs list" "no hook entry in https://github.com/melodic-software/standards"
printf '%s\n' 'remotes:' '  - git_url: https://example.invalid/hooks' '    configs:' '      - one.yaml' >"$r/lefthook.yml"
unread_remote "a remote that is not standards" "https://example.invalid/hooks"
printf '%s\n' 'extends:' '  - format-grouped.yaml' >"$std_dir/components/lefthook/default.yaml"
printf '%s\n' 'remotes:' '  - git_url: https://github.com/melodic-software/standards' '    configs:' \
  '      - components/lefthook/default.yaml' >"$r/lefthook.yml"
unread_remote "a standards file that holds no entry the gate reads" "no hook entry in components/lefthook/default.yaml"

mv "$std_dir/components/lefthook/format-grouped.yaml" "$TMP/format-grouped.yaml"
sed 's/[*][.]js$/*.lua/; s/[*][.]js"/*.lua"/' "$TMP/format-grouped.yaml" >"$std_dir/components/lefthook/format-grouped.yaml"
sed -i.bak '/exclude_tags/,$d' "$r/lefthook.yml"
STANDARDS_DIR="$std_dir" ci_gate --root "$r" --force
if ((rc == 1)) && [[ "$out" == *"standards-format-js"*"FAIL: no fixture file matches its glob"*"Fix: "*"write_fixture"*"Not a fix: "* ]]; then
  ok "in CI an entry whose glob matches no fixture file fails instead of passing untimed"
else
  fail "an entry with no fixture file should fail the gate in CI (rc=$rc): $out"
fi
out="$(STANDARDS_DIR="$std_dir" gate --root "$r" --force --runs 1 --budget-ms $((800 * x)) 2>&1)"
rc=$?
if ((rc == 0)) && [[ "$out" == *"standards-format-js"*"not timed: no fixture file matches its glob"* ]]; then
  ok "locally the same entry is reported as not timed"
else
  fail "an entry with no fixture file should only be reported locally (rc=$rc): $out"
fi
mv "$TMP/format-grouped.yaml" "$std_dir/components/lefthook/format-grouped.yaml"
cp "$TMP/readable-lefthook.yml" "$r/lefthook.yml"

cat >"$std_dir/.lefthook/pre-commit/standards-format-shell.sh" <<'SH'
#!/bin/sh
echo 'standards-format-shell: some-checker (or sc / sc-windows-amd64) is not on PATH. Install it: https://example.invalid' >&2
exit 1
SH
STANDARDS_DIR="$std_dir" ci_gate --root "$r" --force
if ((rc == 1)) && [[ "$out" == *"standards-format-shell"*"FAIL: some-checker is not installed on this runner"* ]]; then
  ok "in CI a standards entry that exits non-zero because its tool is not on PATH fails with the tool's name"
else
  fail "the missing tool should fail the gate in CI (rc=$rc): $out"
fi
out="$(STANDARDS_DIR="$std_dir" gate --root "$r" --force --runs 1 --budget-ms $((800 * x)) 2>&1)"
rc=$?
if ((rc == 0)) && [[ "$out" == *"skipped: some-checker is not installed"* ]]; then
  ok "locally the same missing tool is reported as skipped"
else
  fail "a missing tool should only be reported locally (rc=$rc): $out"
fi

printf '%s\n' '#!/bin/sh' 'exit 0' >"$std_dir/.lefthook/pre-commit/standards-format-shell.sh"
git clone -q --depth 1 "file://$r" "$TMP/shallow" || exit 2
in_other_repo() {
  mkdir -p "$TMP/other-repo"
  out="$(cd "$TMP/other-repo" && unset STANDARDS_DIR && env GITHUB_ACTIONS=true bash "$SCRIPT" --root "$TMP/shallow" --standards ../std-cache --sizes 120 --ref-ms 1000 --ref-host-ms 1000 --runs 1 --budget-ms $((800 * x)) 2>&1)"
  rc=$?
}
in_other_repo
if ((rc == 0)) && [[ "$out" == *"standards-format-shell"*"standards-pre-push-content"* && "$out" != *"commit-entry"* ]]; then
  ok "--standards times what lefthook.yml loads from the given tree, and no plugin entry, from another directory and a shallow clone"
else
  fail "--standards should pass and time only the loaded entries (rc=$rc): $out"
fi
for entry in standards-format-shell standards-format-js; do
  printf '%s\n' '#!/bin/sh' "sleep $x" >"$std_dir/.lefthook/pre-commit/$entry.sh"
  in_other_repo
  if ((rc == 1)) && [[ "$out" == *"FAIL: "*"$entry"*"Not a fix: "* ]]; then
    ok "--standards fails on a slow $entry, which this root $([[ "$entry" == *-js ]] && echo excludes || echo runs)"
  else
    fail "--standards should fail naming $entry (rc=$rc): $out"
  fi
  printf '%s\n' '#!/bin/sh' 'exit 0' >"$std_dir/.lefthook/pre-commit/$entry.sh"
done
cp "$std_dir/.lefthook/pre-commit/standards-format-js.sh" "$TMP/format-js.sh"
printf '%s\n' '#!/bin/sh' "echo 'standards-format-js: some-checker is not on PATH.' >&2" 'exit 1' >"$std_dir/.lefthook/pre-commit/standards-format-js.sh"
in_other_repo
if ((rc == 1)) && [[ "$out" == *"standards-format-js"*"FAIL: some-checker is not installed on this runner"* ]]; then
  ok "--standards fails when the tool of an entry this root excludes is missing"
else
  fail "--standards should fail naming the excluded entry's missing tool (rc=$rc): $out"
fi
mv "$TMP/format-js.sh" "$std_dir/.lefthook/pre-commit/standards-format-js.sh"
out="$(gate --root "$r" --standards "$TMP/no-such-dir" 2>&1)"
rc=$?
if ((rc == 2)) && [[ "$out" == *"--standards $TMP/no-such-dir: no such directory"* ]]; then
  ok "--standards with a missing directory is a usage error"
else
  fail "--standards with a missing directory should exit 2 (rc=$rc): $out"
fi

test_harness::report
