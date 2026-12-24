#!/usr/bin/env bash
# test-scope: plugins/harness-config/skills/*/SKILL.md
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
# shellcheck source=lib/skill-budget-test.sh
. "$SELF_DIR/lib/skill-budget-test.sh" || exit 2

check_budget "plugins/harness-config/skills/audit-instructions/SKILL.md" 20300
check_budget "plugins/harness-config/skills/audit-pass/SKILL.md" 19800
check_budget "plugins/harness-config/skills/audit-prompting-postures/SKILL.md" 10900

check_contains "plugins/harness-config/skills/audit-instructions/SKILL.md" 'Withheld suggestion (unattended): /doctor' "unattended /doctor withheld line"
check_contains "plugins/harness-config/skills/audit-instructions/SKILL.md" 'not even a note that it was skipped or why' "silent native_suggestions off rule"
check_contains "plugins/harness-config/skills/audit-instructions/SKILL.md" 'resolve-convention-home.sh' "convention home resolver"
check_contains "plugins/harness-config/skills/audit-instructions/SKILL.md" 'instruction-scan.sh' "instruction pre-scan script"
check_contains "plugins/harness-config/skills/audit-instructions/SKILL.md" 'restatement-scan.py' "restatement pre-scan script"
check_contains "plugins/harness-config/skills/audit-instructions/SKILL.md" 'conflict-scan.sh' "conflict pre-scan script"
check_contains "plugins/harness-config/skills/audit-instructions/SKILL.md" '--window-tokens <lane model window> --fraction 0.25 --bytes-per-token 2.7' "lane sizing partition command"
check_contains "plugins/harness-config/skills/audit-instructions/SKILL.md" 'RESIDENCY-UNRESOLVED' "unresolved residency token"
check_contains "plugins/harness-config/skills/audit-instructions/SKILL.md" 'verification: skipped (<level>)' "verification skip marker"

check_contains "plugins/harness-config/skills/audit-pass/SKILL.md" 'If it fails, the run ends there: take no lease, dispatch no lane, write nothing.' "non-git stop in Phase 0"
check_contains "plugins/harness-config/skills/audit-pass/SKILL.md" 'scripts/run-state.sh' "run-state script"
check_contains "plugins/harness-config/skills/audit-pass/SKILL.md" 'scripts/state-digest.sh' "state-digest script"
check_contains "plugins/harness-config/skills/audit-pass/SKILL.md" 'scripts/finding-identity.sh' "finding-identity script"
check_contains "plugins/harness-config/skills/audit-pass/SKILL.md" 'scripts/assemble.sh' "assemble script"
check_contains "plugins/harness-config/skills/audit-pass/SKILL.md" 'guarded-append' "guarded-append enforcement"
check_contains "plugins/harness-config/skills/audit-pass/SKILL.md" 'personal-only, not applied' "team-layer-only suppression marker"
check_contains "plugins/harness-config/skills/audit-pass/SKILL.md" 'fresh-eyes-exempt: deterministic-gate' "self-check exemption marker"

check_contains "plugins/harness-config/skills/audit-prompting-postures/SKILL.md" 'agents-md-liveness.md' "AGENTS.md liveness pointer"
check_contains "plugins/harness-config/skills/audit-prompting-postures/SKILL.md" 'wording-unverified' "lazy subpage degradation marker"
check_contains "plugins/harness-config/skills/audit-prompting-postures/SKILL.md" '/corrections:codify "<the rule>"' "P7 codify proposal rule"
check_contains "plugins/harness-config/skills/audit-prompting-postures/SKILL.md" 'persist-report.sh' "atomic report persister"

test_harness::report
