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

check_contains "plugins/docs-hygiene/skills/compress/SKILL.md" 'docs-hygiene:compare-labeler' "compare-labeler agent"

check_contains "plugins/docs-hygiene/skills/extract-ssot/SKILL.md" 'Rule of Three' "Rule of Three boundary"
check_contains "plugins/docs-hygiene/skills/extract-ssot/SKILL.md" 'status: closed' "closed roster marker"
check_contains "plugins/docs-hygiene/skills/extract-ssot/SKILL.md" '/docs-hygiene:audit-encapsulation detect' "audit-encapsulation handoff"
check_contains "plugins/docs-hygiene/skills/extract-ssot/SKILL.md" 'WARN-borderline' "WARN-borderline verification scope"

# shellcheck disable=SC2016
# portability-ok: literal fixed-string needle passed to grep -Fq (not a GNU grep regex)
check_contains "plugins/docs-hygiene/skills/rename-references/SKILL.md" '\B/<old>([^\w-]|$)' "slash-token regex"
check_contains "plugins/docs-hygiene/skills/rename-references/SKILL.md" 'context/patterns.md' "pattern library pointer"
check_contains "plugins/docs-hygiene/skills/rename-references/SKILL.md" '--include-historical' "historical override flag"
check_contains "plugins/docs-hygiene/skills/rename-references/SKILL.md" 'keep ADR file names, numbers, and links to them unchanged' "ADR filename stability rule"

check_contains "plugins/docs-hygiene/skills/audit-encapsulation/SKILL.md" 'scripts/detect.sh' "detect.sh invocation"
check_contains "plugins/docs-hygiene/skills/audit-encapsulation/SKILL.md" '--apply-filters' "detect.sh --apply-filters flag"
check_contains "plugins/docs-hygiene/skills/audit-encapsulation/SKILL.md" 'audit-encapsulation-allowlist.tsv' "allowlist path"
check_contains "plugins/docs-hygiene/skills/audit-encapsulation/SKILL.md" '# TODO(audit-encapsulation):' "missing public action TODO marker"

test_harness::report
