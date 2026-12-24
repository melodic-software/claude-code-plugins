#!/usr/bin/env bash
set -uo pipefail
unset CHECK_DATA_ROOT SHELL_PORTABILITY_MD_BASELINE

TMP_ROOT="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP_ROOT"' EXIT

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$SELF_DIR/test-git-helpers.sh"
# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh"
# shellcheck source=lib/fixture-tree.sh
. "$SELF_DIR/lib/fixture-tree.sh"

fx=""
fixture_tree::build fx --git --sut "$SELF_DIR/check-shell-portability.sh"
git_test_config "$fx" commit -q --allow-empty -m base
base="$(git -C "$fx" rev-parse HEAD)"
printf 'stat[[:space:]]+-c\n' >"$TMP_ROOT/tokens"

add_command() {
  mkdir -p "$fx/$(dirname "$1")"
  printf '%s\nstat -c %%Y f\n' "$2" >"$fx/$1"
}

scanned=(bin/env-bash bin/env-split bin/posix bin/dash bin/crlf bin/library.bash plugins/a/scripts/report.awk plugins/a/scripts/report.jq)
add_command bin/env-bash '#!/usr/bin/env bash'
add_command bin/env-split '#!/usr/bin/env -S bash -eu'
add_command bin/posix '#!/bin/sh'
add_command bin/dash '#! /bin/dash -e'
add_command bin/crlf $'#!/bin/sh\r'
add_command bin/library.bash '# shellcheck shell=bash'
add_command plugins/a/scripts/report.awk 'BEGIN { exit }'
add_command plugins/a/scripts/report.jq '.'

skipped=(bin/node-tool bin/no-shebang bin/template.tmpl third-party/vendor/upstream third-party/vendor/upstream.bash plugins/a/evals/stub plugins/a/evals/grade.awk)
add_command bin/node-tool '#!/usr/bin/env node'
add_command bin/no-shebang 'plain text'
add_command bin/template.tmpl '#!/bin/sh'
add_command third-party/vendor/upstream '#!/bin/sh'
add_command third-party/vendor/upstream.bash '# shellcheck shell=bash'
add_command plugins/a/evals/stub '#!/bin/sh'
add_command plugins/a/evals/grade.awk 'BEGIN { exit }'

git_test_config "$fx" add -A
git_test_config "$fx" commit -q -m commands

for mode in --all "$base"; do
  label="${mode/$base/diff mode}"
  out="$(cd "$fx" && SHELL_PORTABILITY_TOKENS="$TMP_ROOT/tokens" bash scripts/check-shell-portability.sh "$mode" 2>&1)"
  rc=$?
  if ((rc == 1)); then ok "$label fails on the commands"; else fail "$label exited $rc: $out"; fi
  for path in "${scanned[@]}"; do
    if [[ "$out" == *"PORTABILITY: $path:2:"* ]]; then ok "$label scans $path"; else fail "$label did not scan $path: $out"; fi
  done
  for path in "${skipped[@]}"; do
    if [[ "$out" != *"$path"* ]]; then ok "$label skips $path"; else fail "$label scanned $path: $out"; fi
  done
done

test_harness::report
