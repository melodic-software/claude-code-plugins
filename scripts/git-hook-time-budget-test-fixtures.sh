# shellcheck shell=bash
# Shared setup for the check-git-hook-time-budget test suites; sourced, never run.
# shellcheck disable=SC2034 # x is read by the suites
SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SELF_DIR/check-git-hook-time-budget.sh"

# shellcheck source=test-git-helpers.sh
. "$SELF_DIR/test-git-helpers.sh" || exit 2
# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh"

TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT

gate() { bash "$SCRIPT" --sizes 120 --ref-ms 1000 --ref-host-ms 1000 "$@"; }

x=1
case "$(uname -s)" in MINGW* | MSYS* | CYGWIN*) x=10 ;; *) ;; esac

g() { git_test_config "$@"; }

make_root() {
  local r=$1 cfg=plugins/dummy/git-hooks
  mkdir -p "$r/$cfg" "$r/plugins/absent/git-hooks" "$r/.lefthook/pre-commit" "$r/.lefthook/pre-push" "$r/rec"
  printf '%s\n' 'skip_lfs: true' >"$r/lefthook.yml"
  printf '%s\n' 'pre-commit:' '  jobs:' '    - name: commit-entry' '      script: commit-entry.sh' '      runner: sh' \
    'pre-push:' '  jobs:' '    - name: push-entry' '      script: push-entry.sh' '      runner: sh' '      use_stdin: true' >"$r/$cfg/lefthook-remote.yml"
  printf '%s\n' 'pre-commit:' '  jobs:' '    - name: skip-entry' '      script: skip-entry.sh' '      runner: sh' >"$r/plugins/absent/git-hooks/lefthook-remote.yml"
  printf '%s\n' '{"entries": [{"name": "skip", "event": "pre-commit", "tools": ["no-such-tool"]}]}' >"$r/plugins/absent/git-hooks/entries.json"
  printf '%s\n' "$2" >"$r/.lefthook/pre-commit/commit-entry.sh"
  printf '%s\n' "$3" >"$r/.lefthook/pre-push/push-entry.sh"
  # shellcheck disable=SC2016
  printf '%s\n' 'case ",$(git config --get checks.skipmissing)," in' \
    '*,no-such-tool,*) echo "SKIPPED: no-such-tool (missing)" >&2 && exit 0 ;;' 'esac' 'sleep 5' >"$r/.lefthook/pre-commit/skip-entry.sh"
  echo rec >"$r/.gitignore"
  printf 'root\n' >"$r/README.md"
  g "$r" init -q -b main && g "$r" add -A && g "$r" commit -q -m base
}

excluded_case() {
  local r="$TMP/excluded-$1" what=$2 slow=$3
  shift 3
  make_root "$r" "${slow_commit:-:}" ':'
  mkdir -p "$r/plugins/grouped/git-hooks"
  printf '%s\n' 'pre-commit:' '  jobs:' '    - name: grouped' '      group:' '        piped: true' '        jobs:' \
    '          - name: grouped-fast' '            script: grouped-fast.sh' '            runner: sh' \
    '          - name: grouped-slow' '            script: grouped-slow.sh' '            runner: sh' >"$r/plugins/grouped/git-hooks/lefthook-remote.yml"
  printf '%s\n' ':' >"$r/.lefthook/pre-commit/grouped-fast.sh"
  printf '%s\n' "${slow_group:-:}" >"$r/.lefthook/pre-commit/grouped-slow.sh"
  printf '%s\n' 'pre-commit:' "$@" >>"$r/lefthook.yml"
  mkdir -p "$r/scripts"
  printf '%s\n' '# known' "$slow linux 120" "$slow windows 120" >"$r/scripts/git-hook-over-budget.txt"
  g "$r" add -A && g "$r" commit -q -m "exclude the slow entry"
  if out="$(gate --root "$r" --force --runs 1 --budget-ms $((400 * x)) 2>&1)" &&
    [[ "$out" == *"$slow"*"outside the total: lefthook.yml exclude_tags skips it here"* ]]; then
    ok "$what"
  else
    fail "$what: $out"
  fi
}

make_standards_root() {
  local r=$1 std_dir=$2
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
  printf '%s\n' '#!/bin/sh' 'exit 0' >"$std_dir/.lefthook/pre-commit/standards-format-js.sh"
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
}
