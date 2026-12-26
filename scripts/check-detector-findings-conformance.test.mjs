// test-scope: scripts/lib/detector-findings-conformance.mjs scripts/check-detector-findings-crosswalk.sh lib/references/detector-findings.md lib/review-findings-emit.awk lib/suppression_lex.py plugins/review/skills/fanout/scripts/fix-pass-merge-set.mjs plugins/ai-slop/skills/audit/scripts/emit-findings.sh plugins/ai-slop/skills/audit/scripts/emit-findings.awk plugins/attribution/skills/audit/scripts/emit-findings.sh plugins/attribution/skills/audit/scripts/findings-file.awk plugins/attribution/skills/audit/scripts/finding-records.jq plugins/attribution/skills/audit/scripts/declared-tier.jq plugins/attribution/skills/audit/scripts/unsearched-findings.jq plugins/attribution/skills/audit/scripts/lib.sh plugins/code-metrics/skills/audit-suppressions/scripts/suppression_findings.py plugins/docs-hygiene/skills/audit-noise/scripts/emit-findings.sh plugins/docs-hygiene/skills/audit-noise/scripts/emit-findings.awk plugins/harness-config/skills/audit-instructions/scripts/emit-findings.sh plugins/harness-config/skills/audit-instructions/scripts/emit-findings.awk plugins/harness-config/skills/audit-instructions/scripts/finding-ids.sh plugins/harness-config/skills/audit-instructions/scripts/finding-rules.awk plugins/harness-config/skills/audit-instructions/scripts/instruction-source.awk plugins/harness-config/skills/audit-instructions/scripts/repo-paths.awk plugins/testing/skills/audit/scripts/cant-fail-scan.sh plugins/testing/skills/audit/adapters/bash-bats.yaml plugins/testing/skills/audit/adapters/bash-harness.yaml plugins/testing/skills/audit/adapters/cs-mstest.yaml plugins/testing/skills/audit/adapters/cs-nunit.yaml plugins/testing/skills/audit/adapters/cs-xunit.yaml plugins/testing/skills/audit/adapters/go-testing.yaml plugins/testing/skills/audit/adapters/js-jest.yaml plugins/testing/skills/audit/adapters/js-node-test.yaml plugins/testing/skills/audit/adapters/js-playwright.yaml plugins/testing/skills/audit/adapters/js-vitest.yaml plugins/testing/skills/audit/adapters/pwsh-pester.yaml plugins/testing/skills/audit/adapters/py-pytest.yaml plugins/testing/skills/audit/adapters/py-unittest.yaml scripts/fixtures/detector-findings/ai-slop.txt scripts/fixtures/detector-findings/attribution.json scripts/fixtures/detector-findings/code-metrics.json scripts/fixtures/detector-findings/code-metrics-src.py.fixture scripts/fixtures/detector-findings/docs-hygiene.txt scripts/fixtures/detector-findings/harness-config-scan.txt scripts/fixtures/detector-findings/harness-config-lane.txt scripts/fixtures/detector-findings/harness-config-skill.md scripts/fixtures/detector-findings/harness-config-claude.md scripts/fixtures/detector-findings/testing-sample.test.js.fixture
import assert from "node:assert/strict";
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { after, describe, test } from "node:test";

import {
  DEFAULT_CROSSWALK_DOC,
  DEFAULT_REPO_ROOT,
  discoverScriptedProducers,
  PRODUCER_FIXTURES,
  parseCrosswalk,
  QUOTE_BRANCH,
  runConformanceGate,
  validateFindingsFile,
} from "./lib/detector-findings-conformance.mjs";

const TMP = mkdtempSync(join(tmpdir(), "df-conformance-test-"));
after(() => rmSync(TMP, { recursive: true, force: true }));

const crosswalk = parseCrosswalk(readFileSync(DEFAULT_CROSSWALK_DOC, "utf8"));

const sampleDoc = ({
  branch = '"\\"quoted/branch"',
  rows = [
    "| 1 | IMPORTANT | high | docs/a.md:1 | ai-slop:audit | ai-slop/audit/rule-chatbot-artifacts: a\\|b and a\\\\\\|b | fix |",
  ],
} = {}) =>
  `---\ntype: review-findings\ndate: 2026-12-25T00:00:00Z\nbranch: ${branch}\n---\n\n## Findings\n\n` +
  "| Rank | Tier | Confidence | Location | Surface(s) | Finding | Action |\n" +
  "|------|------|------------|----------|------------|---------|--------|\n" +
  `${rows.join("\n")}\n`;

describe("detector-findings conformance gate", () => {
  test("every real scripted producer conforms against fix-pass-merge-set.mjs and the crosswalk", () => {
    const result = runConformanceGate({
      repoRoot: DEFAULT_REPO_ROOT,
      crosswalkPath: DEFAULT_CROSSWALK_DOC,
      assembledRoot:
        process.env.PLUGIN_TEST_ASSEMBLED_ROOT || join(DEFAULT_REPO_ROOT, ".dist/test-root"),
      discover: false,
    });
    assert.deepEqual(result.errors, []);
    assert.equal(result.ok, true);
    const cmp = (a, b) => (a < b ? -1 : a > b ? 1 : 0);
    assert.deepEqual(result.checked.sort(cmp), Object.keys(PRODUCER_FIXTURES).sort(cmp));
  });

  test("rejects a row whose rule id has no crosswalk row", () => {
    const errors = validateFindingsFile({
      text: sampleDoc({
        rows: [
          "| 1 | IMPORTANT | high | docs/a.md:1 | s | demo/audit/rule-not-in-crosswalk: x | fix |",
        ],
      }),
      expectedBranch: QUOTE_BRANCH,
      crosswalk,
      producerId: "test-producer",
    });
    assert.ok(
      errors.some((e) => e.includes("has no crosswalk row")),
      errors.join("\n"),
    );
  });

  test("rejects a row whose tier disagrees with its crosswalk row", () => {
    const errors = validateFindingsFile({
      text: sampleDoc({
        rows: [
          "| 1 | SUGGESTION | high | docs/a.md:1 | ai-slop:audit | ai-slop/audit/rule-chatbot-artifacts: x | fix |",
        ],
      }),
      expectedBranch: QUOTE_BRANCH,
      crosswalk,
      producerId: "test-producer",
    });
    assert.ok(
      errors.some((e) => e.includes('crosswalk requires "IMPORTANT"')),
      errors.join("\n"),
    );
  });

  test("enforces path-dependent I32 tier on both marketplace and user/project arms", () => {
    const okBoth = validateFindingsFile({
      text: sampleDoc({
        rows: [
          '| 1 | CRITICAL |  | plugins/demo/skills/s/SKILL.md:6 | harness-config:audit-instructions | harness-config/audit-instructions/rule-route-to-absent-skill target="/x:y" | fix |',
          '| 2 | IMPORTANT |  | CLAUDE.md:3 | harness-config:audit-instructions | harness-config/audit-instructions/rule-route-to-absent-skill target="/x:y" | fix |',
        ],
      }),
      expectedBranch: QUOTE_BRANCH,
      crosswalk,
      producerId: "test-i32-ok",
    });
    assert.deepEqual(okBoth, []);

    const wrongMarket = validateFindingsFile({
      text: sampleDoc({
        rows: [
          '| 1 | IMPORTANT |  | plugins/demo/skills/s/SKILL.md:6 | harness-config:audit-instructions | harness-config/audit-instructions/rule-route-to-absent-skill target="/x:y" | fix |',
        ],
      }),
      expectedBranch: QUOTE_BRANCH,
      crosswalk,
      producerId: "test-i32-market",
    });
    assert.ok(
      wrongMarket.some((e) => e.includes('crosswalk requires "CRITICAL"')),
      wrongMarket.join("\n"),
    );

    const wrongProject = validateFindingsFile({
      text: sampleDoc({
        rows: [
          '| 1 | CRITICAL |  | CLAUDE.md:3 | harness-config:audit-instructions | harness-config/audit-instructions/rule-route-to-absent-skill target="/x:y" | fix |',
        ],
      }),
      expectedBranch: QUOTE_BRANCH,
      crosswalk,
      producerId: "test-i32-project",
    });
    assert.ok(
      wrongProject.some((e) => e.includes('crosswalk requires "IMPORTANT"')),
      wrongProject.join("\n"),
    );
  });

  test("rejects Confidence values other than high or empty", () => {
    for (const bad of ["low", "medium"]) {
      const errors = validateFindingsFile({
        text: sampleDoc({
          rows: [
            `| 1 | IMPORTANT | ${bad} | docs/a.md:1 | ai-slop:audit | ai-slop/audit/rule-chatbot-artifacts: x | fix |`,
          ],
        }),
        expectedBranch: QUOTE_BRANCH,
        crosswalk,
        producerId: `test-conf-${bad}`,
      });
      assert.ok(
        errors.some((e) => e.includes("invalid Confidence")),
        errors.join("\n"),
      );
    }
  });

  test("rejects a frontmatter branch that does not round-trip exactly", () => {
    const errors = validateFindingsFile({
      text: sampleDoc({ branch: '"other/branch"' }),
      expectedBranch: QUOTE_BRANCH,
      crosswalk,
      producerId: "test-branch",
    });
    assert.ok(
      errors.some((e) => e.includes("branch round-trip mismatch")),
      errors.join("\n"),
    );
  });

  test("preserves pipes preceded by one and by two backslashes without shifting columns", () => {
    const errors = validateFindingsFile({
      text: sampleDoc(),
      expectedBranch: QUOTE_BRANCH,
      crosswalk,
      producerId: "test-pipes",
      expectedCellSubstrings: ["a|b", "a\\\\|b"],
    });
    assert.deepEqual(errors, []);
  });

  test("rejects renamed Findings table headers even when column count is 7", () => {
    const renamed = sampleDoc().replace("| Confidence |", "| Certainty |");
    const errors = validateFindingsFile({
      text: renamed,
      expectedBranch: QUOTE_BRANCH,
      crosswalk,
      producerId: "test-header",
    });
    assert.ok(
      errors.some((e) => e.includes("Findings table header")),
      errors.join("\n"),
    );
  });

  test("rejects an invalid duplicate row even when a later row at the same location is valid", () => {
    const errors = validateFindingsFile({
      text: sampleDoc({
        rows: [
          "| 1 | SUGGESTION | low | docs/a.md:1 | ai-slop:audit | ai-slop/audit/rule-chatbot-artifacts: dup | fix |",
          "| 2 | IMPORTANT | high | docs/a.md:1 | ai-slop:audit | ai-slop/audit/rule-chatbot-artifacts: dup | fix |",
        ],
      }),
      expectedBranch: QUOTE_BRANCH,
      crosswalk,
      producerId: "test-dup",
    });
    assert.ok(
      errors.some((e) => e.includes("invalid Confidence")),
      errors.join("\n"),
    );
    assert.ok(
      errors.some((e) => e.includes('crosswalk requires "IMPORTANT"')),
      errors.join("\n"),
    );
  });

  test("reports a newly added scripted producer that lacks a conformance fixture", () => {
    const fakeRepo = join(TMP, "fake-repo");
    mkdirSync(join(fakeRepo, "plugins/new-detector/skills/audit/scripts"), { recursive: true });
    writeFileSync(
      join(fakeRepo, "plugins/new-detector/skills/audit/scripts/emit-findings.sh"),
      '#!/usr/bin/env bash\necho "type: review-findings"\n',
      "utf8",
    );
    const discovered = discoverScriptedProducers(fakeRepo);
    assert.deepEqual(discovered, ["plugins/new-detector/skills/audit/scripts/emit-findings.sh"]);
    const result = runConformanceGate({
      repoRoot: fakeRepo,
      crosswalkPath: DEFAULT_CROSSWALK_DOC,
      fixtures: {},
    });
    assert.equal(result.ok, false);
    assert.ok(
      result.errors.some(
        (e) =>
          e.includes("UNREGISTERED PRODUCER") &&
          e.includes("plugins/new-detector/skills/audit/scripts/emit-findings.sh"),
      ),
      result.errors.join("\n"),
    );
  });
});
