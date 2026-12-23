#!/usr/bin/env bash
# test-scope: plugins/implementation/skills/*/SKILL.md plugins/verification/skills/*/SKILL.md
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
# shellcheck source=lib/skill-budget-test.sh
. "$SELF_DIR/lib/skill-budget-test.sh" || exit 2

check_budget "plugins/implementation/skills/implement-dispatch/SKILL.md" 31700
check_budget "plugins/implementation/skills/implement/SKILL.md" 17500
check_budget "plugins/verification/skills/confirm/SKILL.md" 20000
check_budget "plugins/verification/skills/measure/SKILL.md" 5000
check_budget "plugins/verification/skills/setup/SKILL.md" 4500

test_harness::report
