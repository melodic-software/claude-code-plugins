#!/usr/bin/env bash
# test-scope: plugins/explainer-video/hooks/hooks.json plugins/explainer-video/hooks/install-python-deps.sh plugins/explainer-video/hooks/install-python-deps.conf
set -uo pipefail

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf -- "${TMP:?}"' EXIT

PASS=0
FAIL=0
ok() {
  PASS=$((PASS + 1))
  echo "PASS: $1"
}
fail() {
  FAIL=$((FAIL + 1))
  echo "FAIL: $1" >&2
}

if jq -e '.hooks.SessionStart[0].hooks[0].async == true' "$HOOK_DIR/hooks.json" >/dev/null 2>&1; then
  ok "hooks.json registers SessionStart install-python-deps with async: true"
else
  fail "hooks.json SessionStart row must set async: true"
fi

EMPTY_BIN="$TMP/bin"
mkdir -p "$EMPTY_BIN"
BASH_BIN="$(command -v bash)"
JQ_BIN="$(command -v jq)"
ln -s "$JQ_BIN" "$EMPTY_BIN/jq"

OUT="$(env -i PATH="$EMPTY_BIN" CLAUDE_PLUGIN_OPTION_INSTALL_PYTHON_DEPS_ENABLED=true CLAUDE_PLUGIN_DATA="$TMP/data" "$BASH_BIN" "$HOOK_DIR/install-python-deps.sh" <<<'{}')"
RC=$?
if [[ "$RC" -eq 0 && -n "$OUT" && "$OUT" != *$'\n'* ]] && printf '%s' "$OUT" | "$JQ_BIN" -e 'type == "object" and (.systemMessage | type == "string") and (.systemMessage | contains("explainer-video"))' >/dev/null 2>&1; then
  ok "missing-Python notice emits a single-line JSON object for async SessionStart"
else
  fail "missing-Python notice: rc=$RC output=[$OUT]"
fi

echo "passed: $PASS, failed: $FAIL"
[[ "$FAIL" -eq 0 ]]
