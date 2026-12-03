// test-scope: .github/workflows/pr-review-hosted.yml .github/workflows/pr-review-security-hosted.yml
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";

const read = (name) => readFileSync(new URL(`../../workflows/${name}`, import.meta.url), "utf8");
const FILES = { code: "pr-review-hosted.yml", security: "pr-review-security-hosted.yml" };

const TRIGGER_COMMENT =
  "    # No pull_request workflow runs while a PR has a merge conflict, so synchronize must re-review.\n" +
  "    # https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows\n";

const PER_LANE_DIFFERENCES = [
  { what: "workflow name", code: "name: PR Review Hosted\n", security: "name: PR Review Security Hosted\n" },
  { what: "trigger comment", code: TRIGGER_COMMENT, security: "" },
  { what: "disable variable", code: "CLAUDE_REVIEW_DISABLED", security: "CLAUDE_SECURITY_REVIEW_DISABLED" },
  { what: "kill-switch lane id", code: "          lane: pr-review-hosted\n", security: "          lane: pr-review-security-hosted\n" },
  { what: "notice wording", code: "stops this review (", security: "stops this security review (" },
  { what: "review job id and name", code: "\n  pr-review:\n    name: PR Review\n", security: "\n  pr-review-security:\n    name: PR Review Security\n" },
  { what: "reusable-workflow lane", code: "\n      lane: code\n", security: "\n      lane: security\n" },
  { what: "review engine", code: "      engine: native\n", security: "" },
  { what: "author allowlist", code: "      allowed-author-ids: '153232337'\n", security: "" },
];

const normalize = (text, lane) =>
  PER_LANE_DIFFERENCES.reduce((out, difference) => {
    const own = difference[lane];
    if (own === "") return out;
    assert.ok(out.includes(own), `${FILES[lane]} no longer has its ${difference.what} ${JSON.stringify(own)}: update PER_LANE_DIFFERENCES`);
    const placeholder = difference.code && difference.security ? `<${difference.what}>` : "";
    return out.replaceAll(own, placeholder);
  }, text);

test("the two hosted review workflows differ only in their declared per-lane differences", () => {
  assert.equal(
    normalize(read(FILES.code), "code"),
    normalize(read(FILES.security), "security"),
    `${FILES.code} and ${FILES.security} change in lockstep: make the edit in both files, or declare a per-lane difference`,
  );
});

test("a step changed in only one hosted review workflow fails the parity check", () => {
  const texts = { code: read(FILES.code), security: read(FILES.security) };
  assert.equal(normalize(texts.code, "code"), normalize(texts.security, "security"), "the unedited files match");
  const oneSidedEdits = [
    ["code", "        timeout-minutes: 3\n", "        timeout-minutes: 4\n"],
    ["security", "        continue-on-error: true\n        timeout-minutes: 2\n", "        timeout-minutes: 2\n"],
    ["code", "      - name: Set up Node\n", "      - name: Set up Node.js\n"],
  ];
  for (const [lane, from, to] of oneSidedEdits) {
    const edited = { ...texts, [lane]: texts[lane].replace(from, to) };
    assert.notEqual(edited[lane], texts[lane], `the ${lane} edit ${JSON.stringify(from)} applies`);
    assert.notEqual(normalize(edited.code, "code"), normalize(edited.security, "security"), `an edit to ${FILES[lane]} alone is caught`);
  }
});
