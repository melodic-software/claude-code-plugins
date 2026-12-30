#!/usr/bin/env bash
# test-scope: scripts/check-git-hook-time-budget.sh scripts/git-hook-time-budget-test-fixtures.sh
set -uo pipefail
unset GITHUB_ACTIONS GIT_DIR GIT_WORK_TREE GIT_CONFIG

# shellcheck source=git-hook-time-budget-test-fixtures.sh
. "$(dirname "${BASH_SOURCE[0]}")/git-hook-time-budget-test-fixtures.sh" || exit 2

r="$TMP/standards-remote"
std_dir="$TMP/std-cache"
make_standards_root "$r" "$std_dir"
printf '%s\n' '#!/bin/sh' 'case "$0" in */info/lefthook-remotes/*) ;; *) exit 0 ;; esac' 'sleep 5' >"$std_dir/.lefthook/pre-commit/standards-format-js.sh"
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
STANDARDS_DIR="" ci_gate --root "$r" --force
if ((rc == 2)) && [[ "$out" == *"FAIL: lefthook.yml: there is no standards checkout"*"format-grouped.yaml components/lefthook/guardrails.yaml,"*"Fix: "*"Not a fix: "* ]]; then
  ok "in CI a missing standards checkout stops the gate"
else
  fail "a missing standards checkout should exit 2 in CI (rc=$rc): $out"
fi
mkdir -p "$TMP/failing-cygpath" "$TMP/gate-tmp" "$TMP/caller-clone"
printf '%s\n' '#!/bin/sh' 'echo MINGW64_NT-10.0' >"$TMP/failing-cygpath/uname"
printf '%s\n' '#!/bin/sh' ': >"$0.called"' 'exit 1' >"$TMP/failing-cygpath/cygpath"
chmod +x "$TMP/failing-cygpath/"*
g "$TMP/caller-clone" init -q
cp "$TMP/caller-clone/.git/config" "$TMP/caller-config"
out="$(cd "$TMP/caller-clone" && PATH="$TMP/failing-cygpath:$PATH" TMPDIR="$TMP/gate-tmp" STANDARDS_DIR="$std_dir" gate --root "$r" --force --runs 1 --budget-ms $((800 * x)) 2>&1)"
rc=$?
if ((rc == 2)) && [[ -e "$TMP/failing-cygpath/cygpath.called" ]] && cmp -s "$TMP/caller-config" "$TMP/caller-clone/.git/config" && [[ -z "$(ls -A "$TMP/gate-tmp")" ]]; then
  ok "a failed Windows path conversion stops the gate before it writes to the caller's clone, and leaves no temporary directory"
else
  fail "a failed cygpath should exit 2 with the caller's git config unchanged (rc=$rc, left: $(ls -A "$TMP/gate-tmp"), config: $(cat "$TMP/caller-clone/.git/config")): $out"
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
printf '%s\n' 'pre-commit: {jobs: [{name: one, script: one.sh}]}' >"$std_dir/components/lefthook/default.yaml"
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

cp "$std_dir/components/lefthook/format-grouped.yaml" "$TMP/format-grouped.yaml"
cat >>"$std_dir/components/lefthook/format-grouped.yaml" <<'YAML'
          - name: standards-dockerfile
            script: standards-dockerfile.sh
            runner: sh
            args: "{staged_files}"
            glob:
              - "*Dockerfile*"
              - "**/*Dockerfile*"
          - name: standards-jq
            script: standards-jq.sh
            runner: sh
            args: "{staged_files}"
            glob:
              - "*.jq"
              - "**/*.jq"
          - name: standards-settings
            script: standards-settings.sh
            runner: sh
YAML
cat >"$std_dir/.lefthook/pre-commit/standards-dockerfile.sh" <<'SH'
#!/bin/sh
grep -q "^FROM " "$1"
SH
cat >"$std_dir/.lefthook/pre-commit/standards-jq.sh" <<'SH'
#!/bin/sh
jq -n --arg item "" -f "$1"
SH
cat >"$std_dir/.lefthook/pre-commit/standards-settings.sh" <<'SH'
#!/bin/sh
git show HEAD:automation.json | grep -q "$(cat .git/info/lefthook-remotes/standards/settings)"
SH
LARGE_FIXTURE_LINES=10000
language_hooks=()
add_language_hooks() {
  local extension=$1 entry
  shift
  cat >"$std_dir/.lefthook/pre-commit/check-$extension.sh"
  for entry in "$@"; do
    language_hooks+=("$entry")
    cat >>"$std_dir/components/lefthook/format-grouped.yaml" <<YAML
          - name: $entry
            script: check-$extension.sh
            runner: sh
            args: "{staged_files}"
            glob:
              - "*.$extension"
              - "**/*.$extension"
YAML
  done
}
add_language_hooks toml standards-format-toml standards-lint-toml <<SH
[ "\$1" = config/thirteen.toml ] && [ "\$(tail -n 1 "\$1")" = 'key_$LARGE_FIXTURE_LINES = "item-$LARGE_FIXTURE_LINES"' ]
SH
add_language_hooks gd standards-format-gdscript standards-lint-gdscript <<SH
[ "\$1" = src/fourteen.gd ] && [ "\$(head -n 1 "\$1")" = 'extends Node' ] &&
  [ "\$(tail -n 1 "\$1")" = 'var value_$LARGE_FIXTURE_LINES := "item-$LARGE_FIXTURE_LINES"' ]
SH
add_language_hooks sql standards-lint-sql <<SH
[ "\$1" = src/fifteen.sql ] && [ "\$(tail -n 1 "\$1")" = "INSERT INTO items (id, name) VALUES ($LARGE_FIXTURE_LINES, 'item-$LARGE_FIXTURE_LINES');" ]
SH
add_language_hooks service standards-lint-systemd <<SH
[ "\$1" = src/sixteen.service ] && [ "\$(head -n 1 "\$1")" = '[Unit]' ] &&
  [ "\$(tail -n 1 "\$1")" = 'Environment=ITEM_$LARGE_FIXTURE_LINES=item-$LARGE_FIXTURE_LINES' ]
SH
timed_new_entries() {
  local what=$1 entry
  STANDARDS_DIR="$std_dir" ci_gate --root "$r" --force --sizes "$LARGE_FIXTURE_LINES" --budget-ms $((9000 * x))
  for entry in standards-dockerfile standards-jq standards-settings "${language_hooks[@]}"; do
    if ((rc == 0)) && grep -qE "^  $entry +[0-9.]+ s .* exit 0$" <<<"$out"; then
      ok "$entry is timed on the largest fixture, $what"
    else
      fail "$entry should be timed and exit 0, $what (rc=$rc): $out"
    fi
  done
}
echo '"checks"' >"$std_dir/settings"
timed_new_entries "with no automation.json in the root"
echo '"from-the-root"' >"$std_dir/settings"
echo '{ "checks": { "from-the-root": true } }' >"$r/automation.json"
timed_new_entries "with the root's automation.json"
rm "$r/automation.json" "$std_dir/settings"
mv "$TMP/format-grouped.yaml" "$std_dir/components/lefthook/format-grouped.yaml"

for missing_line in \
  'standards-format-shell: some-checker (or sc / sc-windows-amd64) is not on PATH. Install it: https://example.invalid' \
  'FAIL: some-checker missing. Install: https://example.invalid'; do
  printf '%s\n' '#!/bin/sh' "echo '$missing_line' >&2" 'exit 1' >"$std_dir/.lefthook/pre-commit/standards-format-shell.sh"
  STANDARDS_DIR="$std_dir" ci_gate --root "$r" --force
  if ((rc == 1)) && [[ "$out" == *"standards-format-shell"*"FAIL: some-checker is not installed on this runner"* ]]; then
    ok "in CI a standards entry that exits non-zero with '${missing_line%%. Install*}' fails with the tool's name"
  else
    fail "the missing tool in '$missing_line' should fail the gate in CI (rc=$rc): $out"
  fi
done
out="$(STANDARDS_DIR="$std_dir" gate --root "$r" --force --runs 1 --budget-ms $((800 * x)) 2>&1)"
rc=$?
if ((rc == 0)) && [[ "$out" == *"skipped: some-checker is not installed"* ]]; then
  ok "locally the same missing tool is reported as skipped"
else
  fail "a missing tool should only be reported locally (rc=$rc): $out"
fi

printf '%s\n' '#!/bin/sh' "sleep $((1 * x))" >"$std_dir/.lefthook/pre-commit/standards-format-shell.sh"
out="$(STANDARDS_DIR="$std_dir" gate --root "$r" --force --runs 1 --sizes 120 --budget-ms $((500 * x)) --ref-ms 1000 --pre-commit-mode report 2>&1)"
rc=$?
if ((rc == 0)) && [[ "$out" == *"NOTICE: pre-commit took "*"report mode"* && "$out" == *"enforced hooks are within budget; pre-commit exceeded its budget (report mode)"* && "$out" != *"every hook is within its budget"* ]]; then
  ok "--pre-commit-mode report prints a notice and closing summary without claiming every hook is within budget"
else
  fail "--pre-commit-mode report should exit 0 with notice and accurate summary on over-budget pre-commit (rc=$rc): $out"
fi

starts="$TMP/report-only-starts"
printf '%s\n' '#!/bin/sh' "echo start >>'$starts'" "sleep $((1 * x))" >"$std_dir/.lefthook/pre-commit/standards-format-shell.sh"
sed -i.bak '/exclude_tags/,$d' "$r/lefthook.yml"
out="$(STANDARDS_DIR="$std_dir" gate --root "$r" --force --runs 3 --sizes 120 --budget-ms $((500 * x)) --ref-ms 1000 --pre-commit-mode report 2>&1)"
rc=$?
mv "$r/lefthook.yml.bak" "$r/lefthook.yml"
if ((rc == 0)) && [[ "$(grep -c start "$starts")" == 1 && "$out" == *"NOTICE: pre-commit took "* && "$out" != *"timed again"* ]]; then
  ok "--pre-commit-mode report runs an over-budget entry once and does not time the total again"
else
  fail "a report-only entry should run once with no second timing (rc=$rc, starts=$(grep -c start "$starts")): $out"
fi

out="$(STANDARDS_DIR="$std_dir" gate --root "$r" --force --runs 1 --sizes 120 --budget-ms 1 --ref-ms 1000 --pre-commit-mode report 2>&1)"
rc=$?
if ((rc == 1)) && [[ "$out" == *"FAIL: pre-push took "* ]]; then
  ok "--pre-commit-mode report still enforces pre-push budget"
else
  fail "--pre-commit-mode report should still fail when pre-push is over budget (rc=$rc): $out"
fi

out="$(STANDARDS_DIR="$std_dir" gate --root "$r" --force --runs 1 --sizes 120 --budget-ms 1 --ref-ms 1000 --pre-commit-mode bogus 2>&1)"
rc=$?
if ((rc == 2)); then
  ok "invalid --pre-commit-mode value exits 2"
else
  fail "invalid --pre-commit-mode should exit 2 (rc=$rc): $out"
fi

test_harness::report
