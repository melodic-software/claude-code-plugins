#!/usr/bin/env bash
# test-scope: scripts/check-excluded-hook-jobs.sh scripts/plugin-hook-ci-jobs.txt scripts/lib/plugin-hook-assets.sh
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$SELF_DIR/test-git-helpers.sh"
SCRIPT="$SELF_DIR/check-excluded-hook-jobs.sh"
# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh"

TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT
g() { git -C "$1" -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false "${@:2}"; }

shim() {
  # shellcheck disable=SC2016 # the shim's own text
  printf '%s\n' '#!/bin/sh' 'src=$(printf '"'%s\\n'"' "$0" | tr '"'\\134'"' /)' \
    "exec sh \"\${src%/*}/../remote-entry.sh\" pre-commit $1 \"\${src%/*}/../../plugins/demo/git-hooks/$2\"" >"$r/.lefthook/pre-commit/demo-$2"
}

make_repo() {
  r=$1
  mkdir -p "$r/plugins/demo/git-hooks" "$r/.lefthook/pre-commit" "$r/scripts"
  printf '%s\n' 'skip_lfs: true' >"$r/lefthook.yml"
  printf '%s\n' 'demo-remote-format every-change  # until run-checks does' 'demo-remote-lint' >"$r/scripts/plugin-hook-ci-jobs.txt"
  printf '%s\n' 'pre-commit:' '  jobs:' \
    '    - name: demo-remote-format' '      script: demo-format.sh' '      runner: sh' \
    '      glob:' '        - "*.{py,pyi}"' '        - "**/*.{py,pyi}"' \
    '    - name: demo-remote-lint' '      script: demo-lint.sh' '      runner: sh' \
    '    - name: demo-remote-kept' '      script: demo-kept.sh' '      runner: sh' >"$r/plugins/demo/git-hooks/lefthook-remote.yml"
  shim demo-remote-format format.sh
  shim demo-remote-lint lint.sh
  shim demo-remote-kept kept.sh
  # shellcheck disable=SC2016 # the fixture scripts' own text
  printf '%s\n' 'for f in $(git -c core.quotePath=false diff --cached --name-only); do' '  grep -q UNFORMATTED "$f" && printf formatted >"$f" && git add "$f"' 'done' 'exit 0' >"$r/plugins/demo/git-hooks/format.sh"
  # shellcheck disable=SC2016
  printf '%s\n' '! git diff --cached | grep -q LINTFAIL' >"$r/plugins/demo/git-hooks/lint.sh"
  printf '%s\n' 'touch kept-ran' >"$r/plugins/demo/git-hooks/kept.sh"
  printf 'base\n' >"$r/README.md"
  g "$r" init -q -b main && g "$r" add -A && g "$r" commit -q -m base
}

change() {
  mkdir -p "$r/$(dirname "$1")"
  printf '%s\n' "$2" >"$r/$1"
  g "$r" add -A && g "$r" commit -q -m "change $1"
}
change_hook_code() { change plugins/demo/git-hooks/README.md "hook code"; }
check() {
  out="$(cd "$r" && bash "$SCRIPT" "$@" 2>&1)"
  rc=$?
}
expect() {
  local what=$1 want=$2 text
  shift 2
  for text in "$@"; do
    [[ "$out" == *"$text"* ]] || {
      fail "$what: no '$text' in (exit $rc): $out"
      return
    }
  done
  if ((rc == want)); then ok "$what"; else fail "$what: want exit $want, got $rc: $out"; fi
}

make_repo "$TMP/hook-code"
g "$r" branch base
change_hook_code
change change.txt "a clean line"
check HEAD base
expect "a change to hook code runs every listed plugin job" 0 "== demo-remote-format" "== demo-remote-lint" "2 job(s) pass on the change (0 skipped)"
if [[ ! -e "$r/kept-ran" && "$out" != *demo-remote-kept* ]]; then
  ok "a plugin job the list does not name is not run"
else
  fail "the unlisted job should not run: $out"
fi

change nested/bad.py "UNFORMATTED line"
check HEAD base
expect "a formatter that rewrites a staged file fails, naming the file, the job and its script" 1 \
  "FAIL: nested/bad.py: demo-remote-format (plugins/demo/git-hooks/format.sh) rewrote it" "Fix: make the change below" "Not a fix:" \
  "-UNFORMATTED line"$'\n'"+formatted"

change nested/bad.py formatted
change change.txt "LINTFAIL line"
check HEAD base
expect "a listed job that exits non-zero fails the check" 1 "FAIL: demo-remote-lint (plugins/demo/git-hooks/lint.sh) exited 1" "Not a fix:"

make_repo "$TMP/other-change"
g "$r" branch base
change config.yaml "UNFORMATTED LINTFAIL"
check HEAD base
expect "a change to only a .yaml file runs no plugin hook" 0 "demo-remote-format (skipped: no matching changed files)" \
  "demo-remote-lint (skipped: the change touches no plugin hook code)" "0 job(s) pass on the change (2 skipped)"
change nested/bad.py "UNFORMATTED LINTFAIL"
check HEAD base
expect "an every-change job runs on a file its glob matches, and a hook-code job still does not" 1 \
  "FAIL: nested/bad.py: demo-remote-format" "demo-remote-lint (skipped:"

g "$r" reset -q --hard base
change nested/café.py "UNFORMATTED line"
check HEAD base
expect "a job's glob matches a file name Git normally quotes" 1 "FAIL: nested/café.py: demo-remote-format"

make_repo "$TMP/yaml-forms"
g "$r" branch base
change plugins/demo/git-hooks/lefthook-remote.yml "pre-commit:
  jobs:
    - script: demo-format.sh
      name: \"demo-remote-format\"  # a note
    - name: 'demo-remote-lint'
      script: 'demo-lint.sh'"
check HEAD base
expect "a job with a quoted name, a trailing comment or its script first still runs" 0 "== demo-remote-format" "== demo-remote-lint" "2 job(s) pass"

make_repo "$TMP/no-list"
g "$r" branch base
g "$r" rm -q scripts/plugin-hook-ci-jobs.txt && g "$r" commit -q -m "drop the list"
check HEAD base
expect "a missing list is a setup error where plugins ship git hooks" 2 "scripts/plugin-hook-ci-jobs.txt is missing" "Fix: restore the file" "Not a fix:"

if grep -qE '^python-format-remote[[:space:]]+every-change([[:space:]]|$)' "$SELF_DIR/plugin-hook-ci-jobs.txt"; then
  ok "the Python formatter runs on every change"
else
  fail "scripts/plugin-hook-ci-jobs.txt has no row 'python-format-remote every-change', so no CI check covers Python formatting. Fix: restore the row. It may go, with this case, when ci-workflows check-static-analysis runs ruff format --check. Not a fix: deleting this case before that."
fi

make_repo "$TMP/unknown-row"
g "$r" branch base
change scripts/plugin-hook-ci-jobs.txt "retired-remote-lint"
check HEAD base
expect "a list row that names no plugin job fails" 1 "FAIL: scripts/plugin-hook-ci-jobs.txt names retired-remote-lint" "Fix:" "Not a fix:"
change scripts/plugin-hook-ci-jobs.txt "demo-remote-lint sometimes"
check HEAD base
expect "a list row with an unknown condition is a setup error that shows the row" 2 "got: demo-remote-lint sometimes" "Fix:" "Not a fix:"

make_repo "$TMP/no-shim"
g "$r" branch base
g "$r" rm -q .lefthook/pre-commit/demo-lint.sh && g "$r" commit -q -m "drop a shim"
check HEAD base
expect "a listed job whose shim is gone is a setup error with its fix" 2 \
  "plugins/demo/git-hooks/lefthook-remote.yml gives demo-remote-lint the script demo-lint.sh" "Fix: add that shim" "Not a fix:"

make_repo "$TMP/scope"
g "$r" branch base
change docs.md "text"
check --scope-only HEAD base
expect "--scope-only prints plugin_hooks=false for a change outside hook code" 0 plugin_hooks=false
for f in plugins/demo/git-hooks/x.sh plugins/demo/git-hooks/é.sh plugins/demo/lib/git-hooks/x.sh lib/git-hooks/x.sh .lefthook/pre-commit/x.sh scripts/plugin-hook-ci-jobs.txt scripts/check-excluded-hook-jobs.sh; do
  g "$r" reset -q --hard base
  change "$f" "demo-remote-lint"
  check --scope-only HEAD base
  expect "--scope-only prints plugin_hooks=true for a change to $f" 0 plugin_hooks=true
done

g "$r" reset -q --hard base
printf '%s\n' '{"entries": [{"name": "lint", "assets": ["scripts/engine.py"]}]}' >"$r/plugins/demo/git-hooks/entries.json"
g "$r" add -A && g "$r" commit -q -m "declare an asset"
g "$r" branch -q -f declared
change plugins/demo/scripts/other.py "not hook code"
check --scope-only HEAD declared
expect "--scope-only prints plugin_hooks=false for a plugin script no entry lists" 0 plugin_hooks=false
change plugins/demo/scripts/engine.py "hook code"
check --scope-only HEAD declared
expect "--scope-only prints plugin_hooks=true for an asset git-hooks/entries.json lists" 0 plugin_hooks=true
change plugins/demo/git-hooks/entries.json '{"entries": [{"assets": ["../outside"]}]}'
check --scope-only HEAD declared
expect "an unreadable asset list is a setup error, not a skipped replay" 2 "cannot read the assets in plugins/demo/git-hooks/entries.json" "Not a fix:"

check HEAD
expect "a missing argument is a usage error" 2 "scripts/check-excluded-hook-jobs.sh <head> <base>"

std_remote="$TMP/std-remote"
mkdir -p "$std_remote/components/lefthook" "$std_remote/.lefthook/pre-commit"
cat >"$std_remote/components/lefthook/format-grouped.yaml" <<'YAML'
pre-commit:
  jobs:
    - name: standards-format
      group:
        parallel: true
        jobs:
          - name: standards-format-js
            script: standards-format-js.sh
            runner: sh
            args: "{staged_files}"
            glob:
              - "*.js"
              - "**/*.js"
YAML
cat >"$std_remote/components/lefthook/comment-lint.yaml" <<'YAML'
pre-commit:
  jobs:
    - name: standards-comment-lint
      script: standards-comment-lint.sh
      runner: sh
YAML
# shellcheck disable=SC2016
cat >"$std_remote/.lefthook/pre-commit/standards-format-js.sh" <<'SH'
#!/bin/sh
case "$0" in */info/lefthook-remotes/*) ;; *) exit 0 ;; esac
for f in "$@"; do
  grep -q BAD_JS "$f" && { echo "bad js in $f" >&2; exit 1; }
  ! grep -q REWRITE_JS "$f" || echo rewritten >"$f"
done
exit 0
SH
# shellcheck disable=SC2016
cat >"$std_remote/.lefthook/pre-commit/standards-comment-lint.sh" <<'SH'
#!/bin/sh
case "$0" in */info/lefthook-remotes/*) ;; *) exit 0 ;; esac
! git diff --cached | grep -q BAD_COMMENT
SH
chmod +x "$std_remote/.lefthook/pre-commit/standards-format-js.sh" "$std_remote/.lefthook/pre-commit/standards-comment-lint.sh"

r="$TMP/remote-repo"
mkdir -p "$r"
cat >"$r/lefthook.yml" <<'YAML'
remotes:
  - git_url: https://github.com/melodic-software/standards
    ref: main
    configs:
      - components/lefthook/format-grouped.yaml
      - components/lefthook/comment-lint.yaml
pre-commit:
  piped: true
  exclude_tags:
    - standards-format-js
    - standards-comment-lint
YAML
printf 'base\n' >"$r/README.md"
g "$r" init -q -b main && g "$r" add -A && g "$r" commit -q -m base
g "$r" branch base
std() {
  out="$(cd "$r" && STANDARDS_DIR="$std_remote" bash "$SCRIPT" HEAD base 2>&1)"
  rc=$?
}
printf 'const ok = 1; // BAD_COMMENT\n' >"$r/app.js"
g "$r" add -A && g "$r" commit -q -m clean-js
std
expect "an excluded standards job runs from the info/lefthook-remotes path; the comment lint is left to run-checks" 0 \
  "== standards-format-js" "1 job(s) pass on the change"
if [[ "$out" != *standards-comment-lint* ]]; then
  ok "standards-comment-lint is not run a second time"
else
  fail "standards-comment-lint should be left to run-checks: $out"
fi

change app.js 'const x = "BAD_JS";'
std
expect "an excluded standards job that exits non-zero fails" 1 "FAIL: standards-format-js (standards .lefthook/pre-commit/standards-format-js.sh) exited 1"

change app.js REWRITE_JS
std
expect "a standards formatter that rewrites a file without staging it fails" 1 "FAIL: app.js: standards-format-js"

change notes.md "no javascript"
g "$r" rm -q app.js && g "$r" commit -q -m "drop js"
std
expect "an excluded standards job with no matching file is skipped" 0 "standards-format-js (skipped: no matching changed files)"

out="$(cd "$r" && STANDARDS_DIR="" bash "$SCRIPT" HEAD base 2>&1)"
rc=$?
expect "an excluded job with no standards checkout is a setup error, not a pass" 2 "no standards checkout" "Fix: run lefthook install" "Not a fix:"

mv "$std_remote/.lefthook/pre-commit/standards-format-js.sh" "$TMP/format-js.sh"
std
expect "an excluded standards job whose script is gone is a setup error with its fix" 2 \
  "components/lefthook/format-grouped.yaml gives standards-format-js the script standards-format-js.sh" "Fix:" "Not a fix:"
mv "$TMP/format-js.sh" "$std_remote/.lefthook/pre-commit/standards-format-js.sh"

sed -i.bak 's/standards-format-js$/retired-remote-lint/' "$r/lefthook.yml"
std
expect "an exclude_tags name that no loaded config defines fails" 1 "FAIL: lefthook.yml: pre-commit exclude_tags names retired-remote-lint" "Fix:" "Not a fix:"

sed -i.bak 's#components/lefthook/comment-lint.yaml#components/lefthook/gone.yaml#' "$r/lefthook.yml"
std
expect "a remote config the standards checkout does not have is a setup error" 2 "loads components/lefthook/gone.yaml" "Fix:" "Not a fix:"

test_harness::report
