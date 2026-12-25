import { strict as assert } from "node:assert";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { describe, test } from "node:test";
import { fileURLToPath } from "node:url";

const SKILL = join(dirname(fileURLToPath(import.meta.url)), "../skills/merge-risk");
const skill = readFileSync(join(SKILL, "SKILL.md"), "utf8");
const rubric = readFileSync(join(SKILL, "reference/rubric.md"), "utf8");
const brief = /## 3\. Check blind[\s\S]*?```text\n([\s\S]*?)```/.exec(skill)[1];

describe("merge-risk", () => {
  test("the checker is the read-only brief-reviewer agent", () => {
    assert.match(skill, /## 3\. Check blind[\s\S]*?read-only\s+`review:brief-reviewer` agent/);
  });
  test("the checker's brief carries only the pull request, repository, rubric, door definition and saved reads", () => {
    assert.deepEqual([...new Set(brief.match(/<[^>]+>/g))].sort(), [
      "<dir>",
      "<doors path>",
      "<n>",
      "<owner/repo>",
      "<rubric path>",
      "<the part not read>",
    ]);
  });
  test("a diff too large for one Read is read to its last line, and a part left unread is rated as unread", () => {
    assert.match(brief, /<dir>\/pr\.diff to its last line/);
    assert.match(
      brief,
      /\{"area": "Diff coverage", "level": "HIGH", "why": "<the part not read>"\} for any part you could not read/,
    );
    const rate = /## 2\. Rate([\s\S]*?)## 3\./.exec(skill)[1].replace(/\s+/g, " ");
    assert.match(
      rate,
      /Read every diff part to its last line \(in a single-chunk run the part is `<dir>\/pr\.diff`\): one Read with no offset or limit when it returns the part whole, else offset and limit until its end/,
    );
    assert.match(
      rate,
      /your own read of the diff stopped short, add a `Diff coverage` row at `HIGH`/,
    );
  });
  test("the rubric holds the five required areas", () => {
    for (const area of [
      "Alignment",
      "Impact",
      "Verification",
      "Reversibility",
      "Error detection",
    ]) {
      assert.match(rubric, new RegExp(`^## ${area}$`, "m"), area);
    }
  });
  test("the skill points at the rubric instead of restating an area", () => {
    assert.ok(!/^## (Alignment|Impact|Verification|Reversibility|Error detection)$/m.test(skill));
  });
  test("the skill grants no shell", () => {
    const tools = /^allowed-tools: (.*)$/m.exec(skill)[1];
    assert.ok(!tools.includes("Bash"), tools);
  });
});
