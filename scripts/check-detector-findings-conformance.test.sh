#!/usr/bin/env bash
# test-scope: scripts/plugin-bundles.d/contracts.txt scripts/check-detector-findings-conformance.test.mjs scripts/lib/detector-findings-conformance.mjs scripts/check-detector-findings-crosswalk.sh lib/references/detector-findings.md lib/review-findings-emit.awk lib/suppression_lex.py plugins/review/skills/fanout/scripts/fix-pass-merge-set.mjs plugins/ai-slop/skills/audit/scripts/emit-findings.sh plugins/ai-slop/skills/audit/scripts/emit-findings.awk plugins/attribution/skills/audit/scripts/emit-findings.sh plugins/attribution/skills/audit/scripts/findings-file.awk plugins/attribution/skills/audit/scripts/finding-records.jq plugins/attribution/skills/audit/scripts/declared-tier.jq plugins/attribution/skills/audit/scripts/unsearched-findings.jq plugins/attribution/skills/audit/scripts/lib.sh plugins/code-metrics/skills/audit-suppressions/scripts/suppression_findings.py plugins/docs-hygiene/skills/audit-noise/scripts/emit-findings.sh plugins/docs-hygiene/skills/audit-noise/scripts/emit-findings.awk plugins/harness-config/skills/audit-instructions/scripts/emit-findings.sh plugins/harness-config/skills/audit-instructions/scripts/emit-findings.awk plugins/harness-config/skills/audit-instructions/scripts/finding-ids.sh plugins/harness-config/skills/audit-instructions/scripts/finding-rules.awk plugins/harness-config/skills/audit-instructions/scripts/instruction-source.awk plugins/harness-config/skills/audit-instructions/scripts/repo-paths.awk plugins/testing/skills/audit/scripts/cant-fail-scan.sh plugins/testing/skills/audit/adapters/bash-bats.yaml plugins/testing/skills/audit/adapters/bash-harness.yaml plugins/testing/skills/audit/adapters/cs-mstest.yaml plugins/testing/skills/audit/adapters/cs-nunit.yaml plugins/testing/skills/audit/adapters/cs-xunit.yaml plugins/testing/skills/audit/adapters/go-testing.yaml plugins/testing/skills/audit/adapters/js-jest.yaml plugins/testing/skills/audit/adapters/js-node-test.yaml plugins/testing/skills/audit/adapters/js-playwright.yaml plugins/testing/skills/audit/adapters/js-vitest.yaml plugins/testing/skills/audit/adapters/pwsh-pester.yaml plugins/testing/skills/audit/adapters/py-pytest.yaml plugins/testing/skills/audit/adapters/py-unittest.yaml scripts/fixtures/detector-findings/ai-slop.txt scripts/fixtures/detector-findings/attribution.json scripts/fixtures/detector-findings/code-metrics.json scripts/fixtures/detector-findings/code-metrics-src.py.fixture scripts/fixtures/detector-findings/docs-hygiene.txt scripts/fixtures/detector-findings/harness-config-scan.txt scripts/fixtures/detector-findings/harness-config-lane.txt scripts/fixtures/detector-findings/harness-config-skill.md scripts/fixtures/detector-findings/harness-config-claude.md scripts/fixtures/detector-findings/testing-sample.test.js.fixture
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SELF_DIR/.." && pwd)"
SUITE="$SELF_DIR/check-detector-findings-conformance.test.mjs"

if ! command -v node >/dev/null 2>&1; then
  echo "SKIP: node not installed" >&2
  exit 0
fi

if [[ ! -f "$SUITE" ]]; then
  echo "FAIL: missing suite $SUITE" >&2
  exit 1
fi

assembled_root="$(cd "$REPO_ROOT" && bash scripts/ensure-assembled-plugins.sh --print-root)" || exit 1
(cd "$REPO_ROOT" && bash scripts/ensure-assembled-plugins.sh --from-args \
  plugins/ai-slop plugins/attribution plugins/code-metrics plugins/docs-hygiene plugins/harness-config plugins/testing >/dev/null) || exit 1

PLUGIN_TEST_ASSEMBLED_ROOT="$assembled_root" exec node --test "$SUITE"
