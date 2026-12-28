#!/usr/bin/env bash
# test-scope: plugins/docs-hygiene/skills/*/SKILL.md
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
# shellcheck source=lib/skill-budget-test.sh
. "$SELF_DIR/lib/skill-budget-test.sh" || exit 2

check_budget "plugins/docs-hygiene/skills/compress/SKILL.md" 2400
check_budget "plugins/docs-hygiene/skills/extract-ssot/SKILL.md" 11400
check_budget "plugins/docs-hygiene/skills/rename-references/SKILL.md" 11200
check_budget "plugins/docs-hygiene/skills/audit-encapsulation/SKILL.md" 9600

test_harness::report
