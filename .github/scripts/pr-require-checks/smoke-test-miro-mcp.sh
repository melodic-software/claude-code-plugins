#!/usr/bin/env bash
set -euo pipefail

[[ " ${PACKAGES:-} " == *" plugins/miro/server "* ]] || exit 0

RUNNER_TEMP="${RUNNER_TEMP:?RUNNER_TEMP is required}"
server_dir="${1:-plugins/miro/server}"
cd "$server_dir"

export CLAUDE_PLUGIN_DATA="$RUNNER_TEMP/miro-plugin-data"
rm -rf "${CLAUDE_PLUGIN_DATA:?}"
for run in first second; do
  printf '%s\n%s\n' \
    '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2024-11-05","capabilities":{},"clientInfo":{"name":"ci","version":"0.0.0"}}}' \
    '{"jsonrpc":"2.0","id":2,"method":"tools/list","params":{}}' |
    MIRO_API_TOKEN=ci-smoke-token timeout 120 node src/launch.ts >"smoke-$run.json"
  grep -q '"miro_create_board"' "smoke-$run.json"
  ls -id "$CLAUDE_PLUGIN_DATA"/mcp-server/*/node_modules >"install-$run.txt"
done
[[ "$(wc -l <install-first.txt)" -eq 1 ]]
cmp install-first.txt install-second.txt
rm -f smoke-*.json install-*.txt
