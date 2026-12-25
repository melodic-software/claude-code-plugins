// test-scope: plugins/evals/skills/plugin-eval/scripts/fixtures/model-pairs.json
import assert from "node:assert/strict";
import { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { after, test } from "node:test";
import { fileURLToPath } from "node:url";

import { repoPath } from "../lib/github-repo-root.mjs";
import {
  comment,
  gradedLine,
  judge,
  judgeAfterAlone,
  lossFloor,
  MARKER,
  main,
  recordLines,
  sameModel,
} from "./compare-verdict.mjs";

const BASE = "a".repeat(40);
const HEAD = "b".repeat(40);
const VALID = "bash ran: n/a\nverdict: VALID\n";
const suite = { modelOverride: "claude-sonnet-5-6", judgeModel: "claude-sonnet-5-6" };
const claudeVersion = "2.1.357";

const arm = (passing, { runs = 3, name = "p1-rules" } = {}) => ({
  claudeVersion,
  suite,
  cases: [
    {
      name,
      arms: {
        with: Array.from({ length: runs }, (_, i) => {
          const graders = Object.entries(passing).map(([g, k]) => ({ name: g, passed: i < k }));
          return {
            score: graders.filter((g) => g.passed).length / graders.length,
            costUsd: 0.1,
            graders,
          };
        }),
        without: [],
      },
    },
  ],
});

test("equal arms pass", () => {
  const result = judge({
    before: arm({ g1: 3, g2: 3 }),
    after: arm({ g1: 3, g2: 3 }),
    beforeValidity: VALID,
    afterValidity: VALID,
  });
  assert.equal(result.verdict, "PASS");
});

const verdictOf = (before, after) =>
  judge({ before, after, beforeValidity: VALID, afterValidity: VALID }).verdict;

test("the loss floor is two runs' worth, set by the arm with fewer runs", () => {
  assert.equal(lossFloor(3, 3), 2 / 3);
  assert.equal(lossFloor(5, 5), 2 / 5);
  assert.equal(lossFloor(3, 5), 2 / 3);
  assert.equal(lossFloor(5, 3), 2 / 3);
});

test("at runs: 3 a one-run drop passes and a two-run drop is a loss", () => {
  assert.equal(verdictOf(arm({ g1: 1 }), arm({ g1: 0 })), "PASS");
  assert.equal(verdictOf(arm({ g1: 3 }), arm({ g1: 2 })), "PASS");
  assert.equal(verdictOf(arm({ g1: 2 }), arm({ g1: 0 })), "LOSS");
  assert.equal(verdictOf(arm({ g1: 3 }), arm({ g1: 1 })), "LOSS");
});

test("a compare whose smaller arm ran under 3 times is VOID, never PASS", () => {
  const one = judge({
    before: arm({ g1: 1 }, { runs: 1 }),
    after: arm({ g1: 0 }, { runs: 1 }),
    beforeValidity: VALID,
    afterValidity: VALID,
  });
  assert.equal(one.verdict, "VOID", "runs: 1, 1/1 to 0/1");
  assert.equal(one.cases[0].verdict, "VOID", "runs: 1 case");
  assert.equal(
    verdictOf(arm({ g1: 1 }, { runs: 1 }), arm({ g1: 1 }, { runs: 1 })),
    "VOID",
    "runs: 1, no drop",
  );
  assert.equal(
    verdictOf(arm({ g1: 2 }, { runs: 2 }), arm({ g1: 1 }, { runs: 2 })),
    "VOID",
    "runs: 2, 2/2 to 1/2",
  );
  assert.equal(
    verdictOf(arm({ g1: 2 }, { runs: 2 }), arm({ g1: 2 }, { runs: 2 })),
    "VOID",
    "runs: 2, no drop",
  );
  assert.equal(
    verdictOf(arm({ g1: 5 }, { runs: 5 }), arm({ g1: 2 }, { runs: 2 })),
    "VOID",
    "runs: 5 before, 2 after",
  );
  assert.equal(
    verdictOf(arm({ g1: 3 }, { runs: 3 }), arm({ g1: 3 }, { runs: 3 })),
    "PASS",
    "runs: 3, no drop",
  );
  assert.equal(
    verdictOf(arm({ g1: 3 }, { runs: 3 }), arm({ g1: 1 }, { runs: 3 })),
    "LOSS",
    "runs: 3, 3/3 to 1/3",
  );
});

test("a mean drop under two runs' worth spread across graders passes", () => {
  assert.equal(verdictOf(arm({ g1: 3, g2: 3 }), arm({ g1: 2, g2: 2 })), "PASS");
  assert.equal(verdictOf(arm({ g1: 3, g2: 3 }), arm({ g1: 1, g2: 1 })), "LOSS");
});

test("unequal run counts are judged on pass rates against the smaller arm's floor", () => {
  assert.equal(verdictOf(arm({ g1: 2 }, { runs: 3 }), arm({ g1: 1 }, { runs: 5 })), "PASS");
  assert.equal(verdictOf(arm({ g1: 2 }, { runs: 3 }), arm({ g1: 0 }, { runs: 5 })), "LOSS");
  assert.equal(verdictOf(arm({ g1: 5 }, { runs: 5 }), arm({ g1: 2 }, { runs: 3 })), "PASS");
  assert.equal(verdictOf(arm({ g1: 5 }, { runs: 5 }), arm({ g1: 1 }, { runs: 3 })), "LOSS");
  assert.equal(verdictOf(arm({ g1: 5 }, { runs: 5 }), arm({ g1: 3 }, { runs: 5 })), "LOSS");
});

test("the measured one-run drop, 1/3 to 0/3, is no loss", () => {
  const result = judge({
    before: arm({ recall: 1 }, { name: "recall-node-notice-bash-version" }),
    after: arm({ recall: 0 }, { name: "recall-node-notice-bash-version" }),
    beforeValidity: VALID,
    afterValidity: VALID,
  });
  assert.equal(result.verdict, "PASS");
  assert.deepEqual(result.cases[0].lost, []);
});

test("a grader passing in two or more fewer after runs is a loss even when the mean holds", () => {
  const graders = Object.fromEntries(Array.from({ length: 20 }, (_, i) => [`g${i}`, 3]));
  const result = judge({
    before: arm(graders),
    after: arm({ ...graders, g0: 1 }),
    beforeValidity: VALID,
    afterValidity: VALID,
  });
  assert.equal(result.cases[0].before - result.cases[0].after < lossFloor(3, 3), true);
  assert.equal(result.verdict, "LOSS");
  assert.deepEqual(result.cases[0].lost, ["g0"]);
});

test("one fewer passing run is no loss", () => {
  const graders = Object.fromEntries(Array.from({ length: 20 }, (_, i) => [`g${i}`, 3]));
  assert.equal(
    judge({
      before: arm(graders),
      after: arm({ ...graders, g0: 2 }),
      beforeValidity: VALID,
      afterValidity: VALID,
    }).verdict,
    "PASS",
  );
});

test("an arm that does not read VALID, a case on one arm only, or no case is void", () => {
  const ok = arm({ g1: 3 });
  assert.equal(
    judge({ before: ok, after: ok, beforeValidity: "verdict: INVALID (x)", afterValidity: VALID })
      .verdict,
    "VOID",
  );
  assert.equal(
    judge({ before: ok, after: ok, beforeValidity: VALID, afterValidity: "" }).verdict,
    "VOID",
  );
  assert.equal(
    judge({
      before: ok,
      after: arm({ g1: 3 }, { name: "other" }),
      beforeValidity: VALID,
      afterValidity: VALID,
    }).verdict,
    "VOID",
  );
  assert.equal(
    judge({
      before: { claudeVersion, suite, cases: [] },
      after: { claudeVersion, suite, cases: [] },
      beforeValidity: VALID,
      afterValidity: VALID,
    }).verdict,
    "VOID",
  );
});

test("two cases with one name are void, so a lost case cannot hide behind its namesake", () => {
  const twice = (first, second) => ({
    claudeVersion,
    suite,
    cases: [...arm(first).cases, ...arm(second).cases],
  });
  const result = judge({
    before: twice({ g1: 3 }, { g1: 3 }),
    after: twice({ g1: 0 }, { g1: 3 }),
    beforeValidity: VALID,
    afterValidity: VALID,
  });
  assert.equal(result.verdict, "VOID");
});

const two = (a, b) => ({
  claudeVersion,
  suite,
  cases: [...arm(a, { name: "measurable-criterion" }).cases, ...arm(b).cases],
});
const SCOPED = readFileSync(
  join(dirname(fileURLToPath(import.meta.url)), "fixtures", "scoped-validity.txt"),
  "utf8",
);

test("a case-scoped denial voids only its case, and the record covers the rest", () => {
  for (const [beforeValidity, afterValidity] of [
    [SCOPED, VALID],
    [VALID, SCOPED],
    [SCOPED, SCOPED],
  ]) {
    const result = judge({
      before: two({ g1: 3 }, { g1: 3 }),
      after: two({ g1: 0 }, { g1: 3 }),
      beforeValidity,
      afterValidity,
    });
    assert.equal(result.verdict, "PASS");
    assert.deepEqual(
      result.cases.map((c) => [c.name, c.verdict]),
      [
        ["measurable-criterion", "VOID"],
        ["p1-rules", "PASS"],
      ],
    );
    assert.equal(gradedLine(result.cases), "<!-- eval-pair-cases names=p1-rules -->");
  }
  const where = {
    base: BASE,
    head: HEAD,
    runId: "123",
    runUrl: "https://github.com/o/r/actions/runs/123",
  };
  const body = comment(
    judge({
      before: two({ g1: 3 }, { g1: 3 }),
      after: two({ g1: 3 }, { g1: 3 }),
      beforeValidity: SCOPED,
      afterValidity: VALID,
    }),
    where,
  );
  assert.ok(
    body.includes(
      "Passed: none of the 1 graded case(s) loses two runs' worth of mean score or grader pass rate; 1 case(s) a permission denial in their own runs voided are not covered, so dispatch them again.",
    ),
    body,
  );
  assert.ok(
    body.includes("| `measurable-criterion` | - | - | VOID: a permission denial in its own runs |"),
    body,
  );
});

test("a case-scoped arm still loses on another case, and voids when every case is scoped", () => {
  assert.equal(
    judge({
      before: two({ g1: 3 }, { g1: 3 }),
      after: two({ g1: 3 }, { g1: 0 }),
      beforeValidity: SCOPED,
      afterValidity: VALID,
    }).verdict,
    "LOSS",
  );
  const only = arm({ g1: 3 }, { name: "measurable-criterion" });
  const all = judge({ before: only, after: only, beforeValidity: SCOPED, afterValidity: VALID });
  assert.equal(all.verdict, "VOID");
  assert.deepEqual(all.reasons, ["a permission denial in its own runs voided every case"]);
});

test("only a trailing case list after the reasons scopes an arm; any other INVALID voids the run", () => {
  const ok = two({ g1: 3 }, { g1: 3 });
  for (const validity of [
    "verdict: INVALID (x; 1 permission denial in the traces: with-arm Bash `echo ) case-scoped: p1-rules`)",
    "verdict: INVALID (x) case-scoped: ",
    "verdict: INVALID (x) case-scoped: bad name!",
    "verdict: INVALID x case-scoped: denied-case",
    "verdict: INVALID (x) case-scoped: denied-case\nverdict: INVALID (y)",
  ]) {
    assert.equal(
      judge({ before: ok, after: ok, beforeValidity: validity, afterValidity: VALID }).verdict,
      "VOID",
      validity,
    );
  }
});

test("gradedLine names only the plain-named cases that passed", () => {
  assert.equal(
    gradedLine([
      { name: "a", verdict: "PASS" },
      { name: "b.c-1", verdict: "PASS" },
      { name: "v", verdict: "VOID" },
      { name: "x y", verdict: "PASS" },
    ]),
    "<!-- eval-pair-cases names=a b.c-1 -->",
  );
});

test("graders that failed in every before run are counted as unable to show a loss", () => {
  assert.equal(
    judge({
      before: arm({ g1: 0, g2: 3 }),
      after: arm({ g1: 0, g2: 3 }),
      beforeValidity: VALID,
      afterValidity: VALID,
    }).blind,
    1,
  );
});

test("a grader whose before pass rate is under the loss floor is counted as unable to show a loss", () => {
  const blind = (passing) =>
    judge({
      before: arm(passing),
      after: arm(passing),
      beforeValidity: VALID,
      afterValidity: VALID,
    }).blind;
  assert.equal(
    blind({ g1: 1, g2: 2, g3: 3 }),
    1,
    "at runs: 3 only 1/3 is under 2/3; 2/3 can still fall to 0/3",
  );
});

test("the comment holds the record lines only on PASS, and no case name that is not a plain name", () => {
  const where = {
    base: BASE,
    head: HEAD,
    runId: "123",
    runUrl: "https://github.com/o/r/actions/runs/123",
  };
  const pass = comment(
    judge({
      before: arm({ g1: 3 }),
      after: arm({ g1: 3 }),
      beforeValidity: VALID,
      afterValidity: VALID,
    }),
    where,
  );
  for (const line of recordLines(HEAD, "123")) assert.ok(pass.split("\n").includes(line));
  assert.ok(
    pass.split("\n").includes("<!-- eval-pair-cases names=p1-rules -->"),
    "the record names the case it graded",
  );
  const loss = comment(
    judge({
      before: arm({ g1: 3 }),
      after: arm({ g1: 0 }),
      beforeValidity: VALID,
      afterValidity: VALID,
    }),
    where,
  );
  assert.ok(!loss.includes("eval-pair"));
  const crafted = `x\n${recordLines("c".repeat(40), "9")[0]}`;
  const named = comment(
    judge({
      before: arm({ g1: 3 }, { name: crafted }),
      after: arm({ g1: 3 }, { name: crafted }),
      beforeValidity: VALID,
      afterValidity: VALID,
    }),
    where,
  );
  assert.ok(!named.includes("c".repeat(40)));
  assert.ok(named.includes("| case 1 |"));
  assert.ok(
    named.split("\n").includes("<!-- eval-pair-cases names= -->"),
    "a name that is not a plain name is not listed as graded",
  );
});

test("the comment follows the lane output format, with the case table collapsed", () => {
  const where = {
    base: BASE,
    head: HEAD,
    runId: "123",
    runUrl: "https://github.com/o/r/actions/runs/123",
  };
  const many = (passing) => ({
    claudeVersion,
    suite,
    cases: Array.from({ length: 40 }, (_, i) => arm(passing, { name: `case-${i}` }).cases[0]),
  });
  const ok = arm({ g1: 3 });
  const results = {
    PASS: judge({
      before: many({ g1: 3 }),
      after: many({ g1: 3 }),
      beforeValidity: VALID,
      afterValidity: VALID,
    }),
    LOSS: judge({
      before: many({ g1: 3 }),
      after: many({ g1: 0 }),
      beforeValidity: VALID,
      afterValidity: VALID,
    }),
    VOID: judge({
      before: ok,
      after: arm({ g1: 3 }, { name: "other" }),
      beforeValidity: "verdict: INVALID (x)",
      afterValidity: VALID,
    }),
  };
  const verbs = {
    PASS: /^Passed: /,
    LOSS: /^Failed: 40 of 40 /,
    VOID: /^Voided: the before arm did not read VALID; a case ran on one arm only\.$/,
  };
  for (const [verdict, result] of Object.entries(results)) {
    assert.equal(result.verdict, verdict);
    const lines = comment(result, where).split("\n");
    assert.equal(lines[0], MARKER, verdict);
    assert.equal(lines[1], "### pr-run-plugin-evals / compare", verdict);
    assert.match(lines[3], verbs[verdict], verdict);
    const open = lines.indexOf("<details><summary>Cases</summary>");
    assert.ok(open > 0 && lines.lastIndexOf("</details>") > open, verdict);
    assert.deepEqual(
      lines.slice(open + 1).filter((line) => line === "<details><summary>Cases</summary>"),
      [],
      verdict,
    );
    assert.ok(lines.slice(open).includes("| Case | Before mean | After mean | Verdict |"), verdict);
    const visible = lines.slice(0, open).filter((line) => line !== "" && !/^<!--.*-->$/.test(line));
    assert.ok(visible.filter((line) => line.startsWith("- ")).length <= 5, verdict);
    assert.ok(visible.length <= 15, verdict);
    assert.ok(visible.join("\n").length <= 1500, verdict);
    assert.equal(lines.filter((line) => /^(Passed|Failed|Voided): /.test(line)).length, 1, verdict);
  }
});

const ADVISORY = 'grader "writes-proposal" cannot pass with the granted tools';
const advised = (results) => {
  results.cases[0].advisories = [ADVISORY];
  return results;
};
const CAPTURED = JSON.parse(
  readFileSync(
    join(dirname(fileURLToPath(import.meta.url)), "fixtures", "compare-advisory.json"),
    "utf8",
  ),
);
for (const side of ["before", "after"]) Object.assign(CAPTURED[side], { suite, claudeVersion });

test("a grader that goes 2/3 to 0/3 while its advisory fires is VOID, not LOSS", () => {
  const result = judge({
    before: CAPTURED.before,
    after: CAPTURED.after,
    beforeValidity: VALID,
    afterValidity: VALID,
  });
  assert.equal(result.verdict, "PASS");
  assert.deepEqual(result.cases[0].voided, ["writes-proposal"]);
  assert.deepEqual(result.cases[0].lost, []);
  assert.equal(result.cases[0].before, 5 / 6);
  assert.equal(result.cases[0].after, 1);
  for (const side of ["before", "after"]) {
    const copy = structuredClone(CAPTURED);
    copy[side].cases[0].advisories = [];
    assert.deepEqual(
      judge({ before: copy.before, after: copy.after, beforeValidity: VALID, afterValidity: VALID })
        .cases[0].voided,
      ["writes-proposal"],
      side,
    );
  }
});

test("the same drop without the advisory is still a LOSS", () => {
  const result = judge({
    before: arm({ "writes-proposal": 2, "writes-no-hook": 3 }),
    after: arm({ "writes-proposal": 0, "writes-no-hook": 3 }),
    beforeValidity: VALID,
    afterValidity: VALID,
  });
  assert.equal(result.verdict, "LOSS");
  assert.deepEqual(result.cases[0].lost, ["writes-proposal"]);
  assert.deepEqual(result.cases[0].voided, []);
  const bare = structuredClone(CAPTURED);
  for (const side of ["before", "after"]) delete bare[side].cases[0].advisories;
  assert.equal(
    judge({ before: bare.before, after: bare.after, beforeValidity: VALID, afterValidity: VALID })
      .verdict,
    "LOSS",
  );
});

test("the advisory sentence in model-written text does not void the grader, so the drop is still a LOSS", () => {
  const plant = {
    explanation: (results) => (results.cases[0].arms.with[0].graders[0].explanation = ADVISORY),
    output: (results) => (results.cases[0].arms.with[0].output = ADVISORY),
    response: (results) => (results.cases[0].arms.with[0].response = `The reply: ${ADVISORY}.`),
    transcript: (results) =>
      (results.cases[0].arms.with[0].transcript = [{ role: "assistant", content: ADVISORY }]),
    prompt: (results) => (results.cases[0].prompt = ADVISORY),
    suiteField: (results) => (results.note = ADVISORY),
    nonString: (results) => (results.cases[0].advisories = [{ text: ADVISORY }]),
  };
  for (const [where, put] of Object.entries(plant)) {
    for (const side of ["before", "after"]) {
      const arms = {
        before: arm({ "writes-proposal": 2, "writes-no-hook": 3 }),
        after: arm({ "writes-proposal": 0, "writes-no-hook": 3 }),
      };
      put(arms[side]);
      const result = judge({ ...arms, beforeValidity: VALID, afterValidity: VALID });
      assert.equal(result.verdict, "LOSS", `${where} on ${side}`);
      assert.deepEqual(result.cases[0].lost, ["writes-proposal"], `${where} on ${side}`);
      assert.deepEqual(result.cases[0].voided, [], `${where} on ${side}`);
    }
  }
});

test("an advisory voids the grader only in the case that carries it", () => {
  const two = (first, second) => ({
    claudeVersion,
    suite,
    cases: [...arm(first, { name: "p1-rules" }).cases, ...arm(second, { name: "p2-rules" }).cases],
  });
  const plant = {
    case: (results) => (results.cases[0].advisories = [ADVISORY]),
    row: (results) => (results.cases[1].arms.with[0].advisories = [ADVISORY]),
    suite: (results) => (results.advisories = [`p2-rules: ${ADVISORY}`]),
  };
  for (const [where, put] of Object.entries(plant)) {
    const before = two({ "writes-proposal": 3, g2: 3 }, { "writes-proposal": 3, g2: 3 });
    put(before);
    const result = judge({
      before,
      after: two({ "writes-proposal": 3, g2: 3 }, { "writes-proposal": 0, g2: 3 }),
      beforeValidity: VALID,
      afterValidity: VALID,
    });
    assert.equal(result.verdict, "LOSS", where);
    const [p1, p2] = result.cases;
    assert.deepEqual(p1.voided, where === "case" ? ["writes-proposal"] : [], where);
    assert.deepEqual(p2.voided, [], where);
    assert.deepEqual(p2.lost, ["writes-proposal"], where);
  }
});

test("a case whose every grader is VOID is VOID and decides nothing", () => {
  const result = judge({
    before: arm({ "writes-proposal": 2 }),
    after: advised(arm({ "writes-proposal": 0 })),
    beforeValidity: VALID,
    afterValidity: VALID,
  });
  assert.equal(result.verdict, "VOID");
  assert.equal(result.cases[0].verdict, "VOID");
});

test("the comment lists each VOID grader by case and grader name", () => {
  const where = {
    base: BASE,
    head: HEAD,
    runId: "123",
    runUrl: "https://github.com/o/r/actions/runs/123",
  };
  const text = comment(
    judge({
      before: advised(arm({ "writes-proposal": 2, g2: 3 })),
      after: arm({ "writes-proposal": 0, g2: 3 }),
      beforeValidity: VALID,
      afterValidity: VALID,
    }),
    where,
  );
  assert.ok(text.includes("- VOID grader: `p1-rules`, `writes-proposal`:"));
});

const alone = (results, validity = VALID) =>
  judgeAfterAlone({ after: results, afterValidity: validity });

const upTo = (n) => Array.from({ length: n + 1 }, (_, i) => i);
const everyArm = [3, 5].flatMap((runs) =>
  upTo(runs).flatMap((g1) => upTo(runs).map((g2) => ({ runs, g1, g2 }))),
);
const armOf = ({ runs, g1, g2 }, extra) => arm({ g1, g2, ...extra }, { runs });

test("an after arm decides alone exactly when each grader fails at most one run", () => {
  for (const after of everyArm) {
    const want = Math.min(after.g1, after.g2) >= after.runs - 1 ? "PASS" : null;
    assert.equal(alone(armOf(after))?.verdict ?? null, want, JSON.stringify(after));
  }
});

test("no before arm shows a loss against an after arm that decides alone", () => {
  const decided = everyArm.filter((after) => alone(armOf(after)));
  assert.ok(decided.length > 0);
  for (const after of decided) {
    const measured = armOf(after, { "writes-proposal": after.runs });
    for (const before of everyArm) {
      const plain = armOf(before, { "writes-proposal": before.runs });
      const verdicts = [
        verdictOf(plain, measured),
        verdictOf(advised(armOf(before, { "writes-proposal": 0 })), measured),
      ];
      assert.deepEqual(verdicts, ["PASS", "PASS"], JSON.stringify({ before, after }));
    }
  }
});

test("an after arm proves nothing alone when it is not VALID, judged, ungraded, empty or short", () => {
  const good = () => arm({ g1: 3 });
  assert.equal(alone(good()).verdict, "PASS");
  assert.equal(alone(good(), "verdict: INVALID (denied) case-scoped: p1-rules\n"), null);
  assert.equal(alone(good(), ""), null);
  assert.equal(alone({ ...good(), cases: [] }), null);
  assert.equal(alone(null), null);
  assert.equal(alone(arm({ g1: 2 }, { runs: 2 })), null);
  for (const type of ["llm", "baseline"]) {
    const judged = good();
    judged.cases[0].graders = [{ name: "g1", type }];
    assert.equal(alone(judged), null, type);
  }
  const ungraded = good();
  ungraded.cases[0].arms.with[1].graders = [];
  assert.equal(alone(ungraded), null);
  const low = good();
  for (const row of low.cases[0].arms.with) row.score = 0;
  assert.equal(alone(low), null, "the mean score counts too");
  assert.equal(
    alone({ ...good(), cases: [...good().cases, ...good().cases] }),
    null,
    "two cases share a name",
  );
});

test("a PASS from the after arm alone records the head and says the before arm did not run", () => {
  const result = alone(arm({ g1: 2 }));
  assert.equal(result.blind, null);
  const text = comment(result, {
    base: BASE,
    head: HEAD,
    runId: "7",
    runUrl: "https://github.com/o/r/actions/runs/7",
  });
  assert.match(text, /^Passed: .*no before arm could show a loss and none ran\.$/m);
  assert.match(text, /\| `p1-rules` \| not run \| 0\.667 \(3 runs\) \| PASS \|/);
  assert.ok(text.includes(recordLines(HEAD, "7")[0]));
  assert.ok(text.includes("- Cost: 0.30 USD"));
  assert.ok(text.includes(`before: merge base \`${BASE}\`, not run.`));
  assert.ok(
    text.includes(
      "- This run gives no before score and no count of graders that cannot show a loss, because the before arm did not run.",
    ),
  );
  assert.doesNotMatch(text, /before pass rate is under the loss floor\): /);
});

test("a result as claude plugin eval writes it decides alone, and never without its model, judge or version name", () => {
  const captured = () =>
    JSON.parse(
      readFileSync(
        join(dirname(fileURLToPath(import.meta.url)), "fixtures", "captured-compare-after.json"),
        "utf8",
      ),
    );
  const result = alone(captured());
  assert.equal(result.verdict, "PASS");
  assert.deepEqual(result.ran, {
    model: "sonnet",
    judge: "opus",
    "Claude Code version": captured().claudeVersion,
  });
  const failing = (runs) => {
    const results = captured();
    for (const row of results.cases[0].arms.with.slice(0, runs)) row.graders[0].passed = false;
    return results;
  };
  assert.equal(alone(failing(1)).verdict, "PASS");
  assert.equal(alone(failing(2)), null);
  for (const unname of [
    (r) => delete r.claudeVersion,
    (r) => delete r.suite.modelOverride,
    (r) => delete r.suite.judgeModel,
    (r) => delete r.suite,
  ]) {
    const results = captured();
    unname(results);
    assert.equal(alone(results), null, unname.toString());
  }
});

const DIR = mkdtempSync(join(tmpdir(), "compare-verdict-"));
after(() => rmSync(DIR, { recursive: true, force: true }));
const writeArm = (name, results, validity = VALID) => {
  const dir = join(DIR, name);
  mkdirSync(dir, { recursive: true });
  writeFileSync(join(dir, "results.json"), JSON.stringify(results));
  writeFileSync(join(dir, "validity.txt"), validity);
  return dir;
};
const args = (before, afterDir, out) => [
  "--before",
  before,
  "--after",
  afterDir,
  "--base",
  BASE,
  "--head",
  HEAD,
  "--run-id",
  "77",
  "--run-url",
  "https://github.com/o/r/actions/runs/77",
  "--out",
  out,
];

test("main exits 0 with the record on PASS, 1 without it on LOSS, and 2 on bad input", () => {
  const log = console.log;
  const error = console.error;
  console.log = () => {};
  console.error = () => {};
  try {
    const out = join(DIR, "pass.md");
    assert.equal(
      main(args(writeArm("b1", arm({ g1: 3 })), writeArm("a1", arm({ g1: 3 })), out)),
      0,
    );
    assert.ok(readFileSync(out, "utf8").includes(recordLines(HEAD, "77")[1]));
    const probesOut = join(DIR, "probes.md");
    assert.equal(
      main([
        ...args(writeArm("b4", arm({ g1: 3 })), writeArm("a4", arm({ g1: 3 })), probesOut),
        "--no-record",
      ]),
      0,
    );
    assert.match(readFileSync(probesOut, "utf8"), /^Passed: /m);
    assert.ok(
      !readFileSync(probesOut, "utf8").includes("eval-pair"),
      "--no-record leaves the record lines out of a PASS",
    );
    const lossOut = join(DIR, "loss.md");
    assert.equal(
      main(args(writeArm("b2", arm({ g1: 3 })), writeArm("a2", arm({ g1: 0 })), lossOut)),
      1,
    );
    assert.ok(!readFileSync(lossOut, "utf8").includes("eval-pair"));
    const advisoryOut = join(DIR, "advisory-loss.md");
    const warnings = [];
    console.log = (line) => warnings.push(line);
    assert.equal(
      main([
        ...args(writeArm("b3", arm({ g1: 3 })), writeArm("a3", arm({ g1: 0 })), advisoryOut),
        "--advisory",
      ]),
      0,
    );
    assert.ok(!readFileSync(advisoryOut, "utf8").includes("eval-pair"));
    assert.ok(
      warnings.some((line) => line.startsWith("::warning title=Compare Verdict (advisory)::")),
      warnings.join("\n"),
    );
    console.log = () => {};
    const onlyOut = join(DIR, "after-only.md");
    const only = (dir) => [...args("", dir, onlyOut).slice(2), "--after-only"];
    assert.equal(main(only(writeArm("a5", arm({ g1: 0 })))), 1);
    assert.ok(!existsSync(onlyOut), "an undecided after arm writes no comment");
    assert.equal(main(only(writeArm("a6", arm({ g1: 2 })))), 0);
    assert.ok(readFileSync(onlyOut, "utf8").includes(recordLines(HEAD, "77")[1]));
    assert.equal(main(["--before", DIR]), 2);
    assert.equal(main(args(join(DIR, "missing"), join(DIR, "missing"), join(DIR, "x.md"))), 2);
  } finally {
    console.log = log;
    console.error = error;
  }
});

test("arms on another model, judge or Claude Code version, or with one missing, are voided", () => {
  const on = ({ version = claudeVersion, ...ids }) => ({
    ...arm({ g1: 3 }),
    claudeVersion: version,
    suite: { ...suite, ...ids },
  });
  assert.equal(verdictOf(on({}), on({})), "PASS");
  for (const ids of [
    { modelOverride: "claude-sonnet-5-5" },
    { judgeModel: "claude-opus-5-6" },
    { modelOverride: undefined },
    { version: "2.1.353" },
  ]) {
    assert.equal(verdictOf(on({}), on(ids)), "VOID", JSON.stringify(ids));
  }
  const byFamily = { modelOverride: "sonnet", judgeModel: "sonnet" };
  assert.equal(
    verdictOf(on(byFamily), on({ ...byFamily, version: "2.1.353" })),
    "VOID",
    "one family name, two models",
  );
});

test("the shared pairs of model names get their expected answer", () => {
  const pairs = JSON.parse(
    readFileSync(
      repoPath("plugins/evals/skills/plugin-eval/scripts/fixtures/model-pairs.json"),
      "utf8",
    ),
  );
  assert.ok(pairs.length > 0);
  for (const [first, second, same] of pairs) {
    assert.equal(sameModel(first, second), same, `${first} and ${second}`);
    assert.equal(sameModel(second, first), same, `${second} and ${first}`);
  }
});

test("arms compare by that rule, and a part that both leave out is void", () => {
  const on = ({ version = claudeVersion, ...ids }) => ({
    ...arm({ g1: 3 }),
    claudeVersion: version,
    suite: { ...suite, ...ids },
  });
  const early = "claude-haiku-5-5-20261001";
  assert.equal(
    verdictOf(on({ modelOverride: early }), on({ modelOverride: "claude-haiku-5-5" })),
    "PASS",
  );
  assert.equal(
    verdictOf(on({ modelOverride: early }), on({ modelOverride: "claude-haiku-5-5-20261215" })),
    "VOID",
  );
  for (const [part, ids] of [
    ["model", { modelOverride: undefined }],
    ["judge", { judgeModel: undefined }],
    ["Claude Code version", { version: null }],
  ]) {
    const result = judge({
      before: on(ids),
      after: on(ids),
      beforeValidity: VALID,
      afterValidity: VALID,
    });
    assert.deepEqual(result.reasons, [
      `the arms did not record one ${part} (none, none), so a score difference says nothing about the text`,
    ]);
  }
});
