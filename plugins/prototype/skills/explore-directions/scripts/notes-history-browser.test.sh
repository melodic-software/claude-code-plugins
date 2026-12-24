#!/usr/bin/env bash
# test-scope: plugins/prototype/notes-bridge/* plugins/prototype/skills/explore-directions/assets/variant-switcher.html plugins/prototype/.claude-plugin/plugin.json
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
skill=$(cd "$here/.." && pwd)
bridge=$(cd "$skill/../../notes-bridge" && pwd)
# shellcheck source=plugins/prototype/lib/browser-test-helpers.sh
source "${here%/*/*/*}/lib/browser-test-helpers.sh"
browser_setup ed-notes-history edh playwright-cli python3 curl

browser_inline_switcher "$skill/evals/fixtures/shipments-mockup.html"

browser_serve

pw open >/dev/null 2>&1
sed "s/__PORT__/$port/" "$here/notes-history-browser-take.js" >"$tmp/take.js"
browser_results take

browser_report notes-history-browser
