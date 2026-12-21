#!/usr/bin/env bash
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
  mkdir -p "$r/plugins/demo/git-hooks" "$r/.lefthook/pre-commit"
  printf '%s\n' 'pre-commit:' '  exclude_tags:' '    - demo-remote-format  # CI only' '    - demo-remote-lint' >"$r/lefthook.yml"
  printf '%s\n' 'pre-commit:' '  jobs:' \
    '    - name: demo-remote-format' '      script: demo-format.sh' '      runner: sh' \
    '    - name: demo-remote-lint' '      script: demo-lint.sh' '      runner: sh' \
    '    - name: demo-remote-kept' '      script: demo-kept.sh' '      runner: sh' >"$r/plugins/demo/git-hooks/lefthook-remote.yml"
  shim demo-remote-format format.sh
  shim demo-remote-lint lint.sh
  shim demo-remote-kept kept.sh
  # shellcheck disable=SC2016 # the fixture scripts' own text
  printf '%s\n' 'for f in $(git diff --cached --name-only); do' '  grep -q UNFORMATTED "$f" && printf formatted >"$f" && git add "$f"' 'done' 'exit 0' >"$r/plugins/demo/git-hooks/format.sh"
  # shellcheck disable=SC2016
  printf '%s\n' '! git diff --cached | grep -q LINTFAIL' >"$r/plugins/demo/git-hooks/lint.sh"
  printf '%s\n' 'touch kept-ran' >"$r/plugins/demo/git-hooks/kept.sh"
  printf 'base\n' >"$r/README.md"
  g "$r" init -q -b main && g "$r" add -A && g "$r" commit -q -m base
}

change() {
  printf '%s\n' "$2" >"$r/change.txt"
  g "$r" add -A && g "$r" commit -q -m "$1"
}

make_repo "$TMP/clean"
g "$r" branch base
change clean "a clean line"
if out="$(cd "$r" && bash "$SCRIPT" HEAD base 2>&1)" && [[ "$out" == *"2 job(s) pass on the change"* ]]; then
  ok "a clean change passes both excluded jobs"
else
  fail "a clean change should pass: $out"
fi

make_repo "$TMP/rewrite"
g "$r" branch base
change rewrite "UNFORMATTED line"
out="$(cd "$r" && bash "$SCRIPT" HEAD base 2>&1)"
rc=$?
if ((rc == 1)) && [[ "$out" == *"not formatted"*"change.txt"* ]]; then
  ok "a formatter rewrite of a staged file fails and names the file"
else
  fail "the rewrite should fail with the file named (exit $rc): $out"
fi

make_repo "$TMP/lint"
g "$r" branch base
change lint "LINTFAIL line"
out="$(cd "$r" && bash "$SCRIPT" HEAD base 2>&1)"
rc=$?
if ((rc == 1)) && [[ "$out" == *"FAIL: demo-remote-lint exited non-zero"* ]]; then
  ok "an excluded job that exits non-zero fails the check"
else
  fail "the failing lint should fail the check (exit $rc): $out"
fi
if [[ ! -e "$r/kept-ran" && "$out" != *demo-remote-kept* ]]; then
  ok "a job lefthook.yml does not exclude is not run"
else
  fail "the kept job should not run in CI: $out"
fi

if (cd "$TMP/lint" && bash "$SCRIPT" HEAD) >/dev/null 2>&1; then
  fail "one argument should be a usage error"
else
  ok "a missing argument is a usage error"
fi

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
printf 'const ok = 1;\n' >"$r/app.js"
g "$r" add -A && g "$r" commit -q -m clean-js
if out="$(cd "$r" && STANDARDS_DIR="$std_remote" bash "$SCRIPT" HEAD base 2>&1)" &&
  [[ "$out" == *"2 job(s) pass on the change"* ]]; then
  ok "standards remote excluded jobs run through info/lefthook-remotes path and pass when clean"
else
  fail "standards remote clean run should pass: $out"
fi

printf 'const x = "BAD_JS";\n' >"$r/app.js"
g "$r" add -A && g "$r" commit -q -m bad-js
out="$(cd "$r" && STANDARDS_DIR="$std_remote" bash "$SCRIPT" HEAD base 2>&1)"
rc=$?
if ((rc == 1)) && [[ "$out" == *"FAIL: standards-format-js exited non-zero"* ]]; then
  ok "standards remote excluded job with {staged_files} glob catches failure"
else
  fail "standards remote failing job should exit 1 (rc=$rc): $out"
fi

make_repo "$TMP/glob"
printf '%s\n' 'pre-commit:' '  jobs:' \
  '    - name: demo-remote-format' '      script: demo-format.sh' '      runner: sh' \
  '      glob:' '        - "*.{py,pyi}"' '        - "**/*.{py,pyi}"' \
  '    - name: demo-remote-lint' '      script: demo-lint.sh' '      runner: sh' >"$r/plugins/demo/git-hooks/lefthook-remote.yml"
g "$r" add -A && g "$r" commit -q -m "add glob"
g "$r" branch base
change txt-only "UNFORMATTED line"
if out="$(cd "$r" && bash "$SCRIPT" HEAD base 2>&1)" &&
  [[ "$out" == *"demo-remote-format (skipped: no matching changed files)"* ]] &&
  [[ "$out" == *"1 job(s) pass on the change (1 skipped by glob)"* ]]; then
  ok "glob-gated job skips when changed files do not match its extensions"
else
  fail "glob-gated job should skip on non-matching extension: $out"
fi
printf 'UNFORMATTED\n' >"$r/demo.py"
g "$r" add -A && g "$r" commit -q -m "add py"
out="$(cd "$r" && bash "$SCRIPT" HEAD base 2>&1)"
rc=$?
if ((rc == 1)) && [[ "$out" == *"not formatted"*"demo.py"* ]]; then
  ok "glob-gated job runs when a matching extension changes"
else
  fail "glob-gated job should run on matching .py file (exit $rc): $out"
fi

test_harness::report
