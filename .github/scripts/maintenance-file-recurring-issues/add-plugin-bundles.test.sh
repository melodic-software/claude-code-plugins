#!/usr/bin/env bash
# test-scope: .github/scripts/maintenance-file-recurring-issues/add-plugin-bundles.sh scripts/assemble-plugins.sh scripts/plugin-bundles/*
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
SCRIPT=.github/scripts/maintenance-file-recurring-issues/add-plugin-bundles.sh

# shellcheck source=scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP_ROOT="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP_ROOT"' EXIT

REPO="$TMP_ROOT/repo"
TREE="$TMP_ROOT/tree"
mkdir -p "$REPO/${SCRIPT%/*}" "$REPO/scripts" "$REPO/lib" "$REPO/plugins/demo/.claude-plugin" "$TREE"
cp "$ROOT/$SCRIPT" "$REPO/$SCRIPT"
cp -R "$ROOT/scripts/assemble-plugins.sh" "$ROOT/scripts/plugin-bundles" "$REPO/scripts/"
printf '{"name":"demo","version":"1.0.0"}\n' >"$REPO/plugins/demo/.claude-plugin/plugin.json"
printf 'helper\n' >"$REPO/lib/helper.sh"
printf 'lib/helper.sh plugins/demo/lib/helper.sh\n' >"$REPO/scripts/plugin-bundles.txt"
git init -q -b main "$REPO"
git -C "$REPO" add -A
git -C "$REPO" checkout-index --all --prefix="$TREE/"

out="$(bash "$REPO/$SCRIPT" "$TREE" 2>&1)"
rc=$?
added="$(diff -rq "$REPO" "$TREE" | grep -v ': \.git$\|: \.dist$')"
if [[ $rc -eq 0 && "$added" == "Only in $TREE/plugins/demo: lib" && "$(cat "$TREE/plugins/demo/lib/helper.sh")" == helper ]]; then
  ok "adds the bundled files to the copy and changes nothing else"
else
  fail "bundled files: rc=$rc out='$out' added='$added'"
fi

rm "$REPO/lib/helper.sh"
out="$(bash "$REPO/$SCRIPT" "$TREE" 2>&1)"
rc=$?
if [[ $rc -ne 0 && "$out" == *lib/helper.sh* ]]; then
  ok "fails and names a bundled file that is missing"
else
  fail "missing bundled file: rc=$rc out='$out'"
fi

test_harness::report
