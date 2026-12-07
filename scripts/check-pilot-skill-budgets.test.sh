#!/usr/bin/env bash
# test-scope: plugins/implementation/skills/*/SKILL.md plugins/verification/skills/*/SKILL.md
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
ROOT="$(cd "$SELF_DIR/.." && pwd)" || exit 2
# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh" || exit 2

check_budget() {
  local rel="$1" max_bytes="$2"
  local path="$ROOT/$rel"
  if [[ ! -f "$path" ]]; then
    bad "$rel exists" "missing $path"
    return
  fi
  local bytes
  bytes="$(wc -c <"$path" | tr -d '[:space:]')"
  if ((bytes <= max_bytes)); then
    ok "$rel (${bytes} B <= ${max_bytes} B)"
  else
    bad "$rel ceiling" "${bytes} B > ${max_bytes} B"
  fi
}

check_budget "plugins/implementation/skills/implement-dispatch/SKILL.md" 26000
check_budget "plugins/implementation/skills/implement/SKILL.md" 16500
check_budget "plugins/verification/skills/confirm/SKILL.md" 20000
check_budget "plugins/verification/skills/measure/SKILL.md" 5000
check_budget "plugins/verification/skills/setup/SKILL.md" 4500

test_harness::report
