#!/usr/bin/env bash
# test-scope: plugins/harness-ops/skills/*/SKILL.md
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
# shellcheck source=lib/skill-budget-test.sh
. "$SELF_DIR/lib/skill-budget-test.sh" || exit 2

check_budget "plugins/harness-ops/skills/audit-performance/SKILL.md" 16500
check_budget "plugins/harness-ops/skills/audit-skill-visibility/SKILL.md" 15600
check_budget "plugins/harness-ops/skills/audit-native-overlap/SKILL.md" 14500
check_budget "plugins/harness-ops/skills/inventory/SKILL.md" 12200
check_budget "plugins/harness-ops/skills/observability/SKILL.md" 14500

# shellcheck disable=SC2016
check_contains "plugins/harness-ops/skills/audit-performance/SKILL.md" 'one `--note` per fact' "repeated --note rule"
check_contains "plugins/harness-ops/skills/audit-performance/SKILL.md" '--subprocess-timeout <seconds>' "timeout flag spelling"
check_contains "plugins/harness-ops/skills/audit-performance/SKILL.md" 'Withheld suggestion (unattended): /doctor' "unattended marker"

check_contains "plugins/harness-ops/skills/audit-skill-visibility/SKILL.md" 'not even a note that it was skipped or why.' "silent skip rule"
check_contains "plugins/harness-ops/skills/audit-skill-visibility/SKILL.md" 'Withheld suggestion (unattended): /skill-doctor' "unattended marker"

check_contains "plugins/harness-ops/skills/audit-native-overlap/SKILL.md" 'starting a sweep is a separate human go/no-go' "sweep go/no-go gate"
check_contains "plugins/harness-ops/skills/audit-native-overlap/SKILL.md" 'never records one' "human verdict gate"

check_contains "plugins/harness-ops/skills/inventory/SKILL.md" 'withheld (lane broken:' "broken lane withhold rule"
check_contains "plugins/harness-ops/skills/inventory/SKILL.md" 'do NOT re-run' "saved JSON reuse rule"

check_contains "plugins/harness-ops/skills/observability/SKILL.md" 'Do not hand-write the HTML' "dashboard builder rule"
check_contains "plugins/harness-ops/skills/observability/SKILL.md" 'suspicious-content finding' "untrusted hook label rule"
check_contains "plugins/harness-ops/skills/observability/SKILL.md" 'not a bill' "list-price estimate rule"

test_harness::report
