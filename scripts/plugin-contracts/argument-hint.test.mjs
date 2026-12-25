import assert from "node:assert/strict";
import { describe, it } from "node:test";

import {
  admitsArguments,
  argumentHintProblems,
  argumentsLineSpan,
  checkArgumentHints,
  firstUnescaped,
} from "./argument-hint.mjs";

function makeContext(skillFiles) {
  const map = new Map(Object.entries(skillFiles));
  const paths = [...map.keys()];
  return {
    argumentSkills: paths,
    read: (p) => map.get(p),
    formatPath: (p, message) => `${p}: ${message}`,
  };
}

describe("argument-hint helpers", () => {
  it("detects unescaped positional variables while allowing single-backslash escapes", () => {
    assert.equal(firstUnescaped("run with \\$1 safely", "\\$[0-9]+"), null);
    assert.equal(firstUnescaped("run with $2 directly", "\\$[0-9]+"), "$2");
    assert.equal(firstUnescaped("double escape \\\\$3 is unescaped", "\\$[0-9]+"), "$3");
  });

  it("determines whether a skill admits arguments", () => {
    assert.equal(admitsArguments("arguments:\n  - foo", "body"), true);
    assert.equal(admitsArguments('argument-hint: "[check|apply]"', "body"), true);
    assert.equal(admitsArguments('argument-hint: ""', "body"), false);
    assert.equal(admitsArguments("", "uses $ARGUMENTS here"), true);
    assert.equal(admitsArguments("", "uses \\$ARGUMENTS literally"), false);
  });

  it("reports grammar problems for malformed hints and accepts clean grammar", () => {
    assert.deepEqual(argumentHintProblems("[check|apply] [--strict]"), []);
    assert.ok(argumentHintProblems("[check | apply]").includes("spaced pipe"));
    assert.ok(argumentHintProblems("check|apply").includes("alternatives outside [] or <>"));
    assert.ok(
      argumentHintProblems("[action]").includes("placeholder slot instead of the written-out set"),
    );
    assert.ok(argumentHintProblems("[check] — check status").includes("em dash"));
    assert.ok(argumentHintProblems("[check] Default: check").includes("Default: prose"));
    assert.ok(argumentHintProblems("[check] or [apply]").includes("prose outside the grammar"));
    assert.ok(argumentHintProblems("[check|apply").includes("unbalanced brackets"));
    assert.ok(argumentHintProblems("[check>").includes("unbalanced brackets"));
    assert.ok(argumentHintProblems("check]").includes("unbalanced brackets"));
  });

  it("extracts the **Arguments.** code span while skipping fenced code blocks", () => {
    const body = [
      "```markdown",
      "**Arguments.** `ignored`",
      "```",
      "**Arguments.** `[check|apply]` — run check or apply.",
    ].join("\n");
    assert.equal(argumentsLineSpan(body), "[check|apply]");
  });
});

describe("checkArgumentHints", () => {
  it("fails empty argument-hint and unescaped positional args, warns on budget/grammar/mismatch", () => {
    const longHint = `[${"a".repeat(105)}]`;
    const ctx = makeContext({
      "plugins/demo/skills/empty/SKILL.md": '---\nargument-hint: ""\n---\nNo args.\n',
      "plugins/demo/skills/pos/SKILL.md":
        '---\nargument-hint: "[check]"\n---\nUses $1 without escape.\n',
      "plugins/demo/skills/safe/SKILL.md": "---\n---\nLiteral $1 in no-arg skill.\n",
      "plugins/demo/skills/warn/SKILL.md": `---\nargument-hint: "${longHint}"\n---\n**Arguments.** \`[other]\`\n`,
      "plugins/demo/skills/bad-grammar/SKILL.md":
        '---\nargument-hint: "[check | apply]"\n---\n**Arguments.** `[check | apply]`\n',
      "plugins/demo/skills/named/SKILL.md": "---\narguments:\n  - target\n---\nBody.\n",
    });

    const res = checkArgumentHints(ctx);
    assert.equal(res.failures.length, 3);
    assert.ok(
      res.failures.some((m) => m.includes("empty/SKILL.md") && m.includes("must be omitted")),
    );
    assert.ok(res.failures.some((m) => m.includes("pos/SKILL.md") && m.includes("unescaped $1")));
    assert.ok(
      res.failures.some(
        (m) => m.includes("named/SKILL.md") && m.includes("arguments: frontmatter key is declined"),
      ),
    );
    assert.ok(!res.failures.some((m) => m.includes("safe/SKILL.md")));

    assert.ok(
      res.warnings.some(
        (m) => m.includes("warn/SKILL.md") && m.includes("over the 100-character budget"),
      ),
    );
    assert.ok(
      res.warnings.some(
        (m) => m.includes("warn/SKILL.md") && m.includes("does not lead with the argument-hint"),
      ),
    );
    assert.ok(
      res.warnings.some((m) => m.includes("bad-grammar/SKILL.md") && m.includes("spaced pipe")),
    );
  });
});
