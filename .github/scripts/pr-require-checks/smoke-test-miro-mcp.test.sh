#!/usr/bin/env bash
# test-scope: .github/scripts/pr-require-checks/smoke-test-miro-mcp.sh
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SELF_DIR/../../.." && pwd)"
SCRIPT="$SELF_DIR/smoke-test-miro-mcp.sh"

# shellcheck source=../../../scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

mkdir -p "$TMP/bin" "$TMP/server/src" "$TMP/rt"
cat >"$TMP/bin/node" <<EOF
#!/usr/bin/env bash
printf 'called\n' >>"$TMP/node-calls.log"
cat >/dev/null
dir="\$CLAUDE_PLUGIN_DATA/mcp-server/v1/node_modules"
if [[ "\${STUB_REINSTALL:-0}" == "1" && -d "\$dir" ]]; then
  mv "\$dir" "\$CLAUDE_PLUGIN_DATA/reinstalled-\$\$"
fi
mkdir -p "\$dir"
printf '%s\n' "\${STUB_RESPONSE:-{\"tools\":[\"miro_create_board\"]}}"
EOF
chmod +x "$TMP/bin/node"

: >"$TMP/node-calls.log"
PATH="$TMP/bin:$PATH" PACKAGES="plugins/other/server" RUNNER_TEMP="$TMP/rt" bash "$SCRIPT" "$TMP/server"
rc=$?
if [[ "$rc" -eq 0 && ! -s "$TMP/node-calls.log" ]]; then
  ok "exits 0 without running node when plugins/miro/server is not in PACKAGES"
else
  bad "exits 0 without running node when plugins/miro/server is not in PACKAGES" "rc=$rc"
fi

: >"$TMP/node-calls.log"
PATH="$TMP/bin:$PATH" PACKAGES="plugins/miro/server" RUNNER_TEMP="$TMP/rt" bash "$SCRIPT" "$TMP/server"
rc=$?
if [[ "$rc" -eq 0 && "$(wc -l <"$TMP/node-calls.log")" -eq 2 ]] &&
  [[ ! -e "$TMP/server/smoke-first.json" && ! -e "$TMP/server/install-first.txt" ]]; then
  ok "runs two launches, verifies stable install directory, and cleans temporary files"
else
  bad "runs two launches, verifies stable install directory, and cleans temporary files" "rc=$rc calls=$(wc -l <"$TMP/node-calls.log")"
fi

PATH="$TMP/bin:$PATH" PACKAGES="plugins/miro/server" RUNNER_TEMP="$TMP/rt" STUB_RESPONSE='{"tools":[]}' \
  bash "$SCRIPT" "$TMP/server" >/dev/null 2>&1
rc=$?
if [[ "$rc" -ne 0 ]]; then
  ok "fails when miro_create_board is absent from tools output"
else
  bad "fails when miro_create_board is absent from tools output" "rc=$rc"
fi

PATH="$TMP/bin:$PATH" PACKAGES="plugins/miro/server" RUNNER_TEMP="$TMP/rt" STUB_REINSTALL=1 \
  bash "$SCRIPT" "$TMP/server" >/dev/null 2>&1
rc=$?
if [[ "$rc" -ne 0 ]]; then
  ok "fails when the second launch replaces node_modules instead of reusing it"
else
  bad "fails when the second launch replaces node_modules instead of reusing it" "rc=$rc"
fi

test_harness::report
