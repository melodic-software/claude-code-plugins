#!/usr/bin/env node
import { readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import process from "node:process";
import { pathToFileURL } from "node:url";
import { parseArgs } from "node:util";

import { print } from "../lib/step-runtime.mjs";

const byText = (a, b) => (a < b ? -1 : a > b ? 1 : 0);

export const lossFloor = (beforeRuns, afterRuns) => 2 / Math.min(beforeRuns, afterRuns);
const MIN_RUNS = 3;
const SHA = /^[0-9a-f]{40}$/;
const CASE_NAME = /^[A-Za-z0-9][A-Za-z0-9._-]{0,80}$/;
const ADVISORY = /grader ["'`]([^"'`\n]+)["'`] cannot pass with the granted tools/g;

const advised = (entry, found = new Set()) => {
  const texts = Array.isArray(entry?.advisories)
    ? entry.advisories.filter((item) => typeof item === "string")
    : [];
  for (const text of texts) for (const match of text.matchAll(ADVISORY)) found.add(match[1]);
  return found;
};

const weight = (grader) => (Number(grader?.weight) > 0 ? Number(grader.weight) : 1);

const rescore = (graders, voided) => {
  const kept = graders.filter((grader) => !voided.includes(grader?.name));
  const scored = kept.filter((grader) => !Object.is(grader?.scored, false));
  const counted = scored.length > 0 ? scored : kept;
  const total = counted.reduce((sum, grader) => sum + weight(grader), 0);
  return total > 0
    ? counted.reduce(
        (sum, grader) => sum + (Object.is(grader?.passed, true) ? weight(grader) : 0),
        0,
      ) / total
    : 0;
};

export const recordLines = (head, runId) => [
  `<!-- eval-pair verdict=no-loss validity=VALID head=${head} -->`,
  `<!-- eval-pair-run id=${runId} -->`,
];

export const gradedLine = (cases) =>
  `<!-- eval-pair-cases names=${cases
    .filter((c) => c.verdict === "PASS" && CASE_NAME.test(c.name))
    .map((c) => c.name)
    .join(" ")} -->`;

const verdictOf = (validity) =>
  String(validity ?? "")
    .trimEnd()
    .split("\n")
    .at(-1) ?? "";
const valid = (validity) => /^verdict: VALID(?: |$)/.test(verdictOf(validity));
const SCOPED =
  /^verdict: INVALID \(.*\) case-scoped: ([A-Za-z0-9][A-Za-z0-9._-]{0,80}(?: [A-Za-z0-9][A-Za-z0-9._-]{0,80})*)$/;

export const scopedCases = (validity) => {
  const match = SCOPED.exec(verdictOf(validity));
  return match ? new Set(match[1].split(" ")) : null;
};

function countGraderPasses(rows) {
  const passes = new Map();
  for (const row of rows) {
    for (const grader of row?.graders ?? []) {
      passes.set(
        grader.name,
        (passes.get(grader.name) ?? 0) + (Object.is(grader.passed, true) ? 1 : 0),
      );
    }
  }
  return passes;
}

export function readArm(results) {
  const cases = new Map();
  const duplicates = new Set();
  for (const entry of results?.cases ?? []) {
    const key = String(entry?.name);
    if (cases.has(key)) duplicates.add(key);
    const rows = Array.isArray(entry?.arms?.with) ? entry.arms.with : [];
    cases.set(key, {
      runs: rows.length,
      scores: rows.map((row) => Number(row?.score) || 0),
      graders: rows.map((row) => (Array.isArray(row?.graders) ? row.graders : [])),
      passes: countGraderPasses(rows),
      voided: advised(entry),
      cost: rows.reduce((sum, row) => sum + (Number(row?.costUsd) || 0), 0),
    });
  }
  return Object.assign(cases, { duplicates });
}

const mean = (xs) => xs.reduce((a, b) => a + b, 0) / xs.length;

function collectValidityDenials(beforeValidity, afterValidity, reasons) {
  const denied = new Set();
  for (const [arm, validity] of [
    ["before", beforeValidity],
    ["after", afterValidity],
  ]) {
    if (valid(validity)) continue;
    const scoped = scopedCases(validity);
    if (scoped) for (const name of scoped) denied.add(name);
    else reasons.push(`the ${arm} arm did not read VALID`);
  }
  return denied;
}

function judgeCasePair(name, sides, denied, reasons) {
  if (denied.has(name))
    return { entry: { name, verdict: "VOID", lost: [], denied: true }, blind: 0 };
  if (!sides.before?.runs || !sides.after?.runs) {
    reasons.push("a case ran on one arm only");
    return { entry: { name, verdict: "VOID", lost: [] }, blind: 0 };
  }
  if (Math.min(sides.before.runs, sides.after.runs) < MIN_RUNS) {
    reasons.push(
      `a case ran fewer than ${MIN_RUNS} times on an arm, too few for the loss floor to show a loss`,
    );
    return { entry: { name, verdict: "VOID", lost: [] }, blind: 0 };
  }
  const graders = [...new Set([...sides.before.passes.keys(), ...sides.after.passes.keys()])];
  const voided = graders
    .filter((g) => sides.before.voided.has(g) || sides.after.voided.has(g))
    .sort(byText);
  const counted = graders.filter((g) => !voided.includes(g));
  if (voided.length > 0 && counted.length === 0) {
    reasons.push("every grader of a case cannot pass with the granted tools");
    return { entry: { name, verdict: "VOID", lost: [], voided }, blind: 0 };
  }
  const floor = lossFloor(sides.before.runs, sides.after.runs) - 1e-9;
  const rate = (side, g) => (side.passes.get(g) ?? 0) / side.runs;
  const blind = counted.filter((g) => rate(sides.before, g) < floor).length;
  const lost = counted.filter((g) => rate(sides.before, g) - rate(sides.after, g) >= floor);
  const score = (side) =>
    voided.length > 0 ? mean(side.graders.map((row) => rescore(row, voided))) : mean(side.scores);
  const before = score(sides.before);
  const after = score(sides.after);
  const loss = before - after >= floor || lost.length > 0;
  return {
    entry: {
      name,
      before,
      after,
      runs: [sides.before.runs, sides.after.runs],
      verdict: loss ? "LOSS" : "PASS",
      lost,
      voided,
    },
    blind,
  };
}

export const sameModel = (first, second) => {
  const [a, b] = [first, second].map((name) =>
    /^(.*?)(?:-(20\d{6}))?(?:\[1m\])?$/s.exec(typeof name === "string" ? name : ""),
  );
  return a[1] !== "" && a[1] === b[1] && (a[2] === b[2] || !a[2] || !b[2]);
};

const ranOn = (results) => ({
  model: results?.suite?.modelOverride,
  judge: results?.suite?.judgeModel,
  "Claude Code version": results?.claudeVersion,
});

const setupReasons = (before, after) =>
  Object.keys(before)
    .filter((part) =>
      part === "Claude Code version"
        ? !before[part] || before[part] !== after[part]
        : !sameModel(before[part], after[part]),
    )
    .map(
      (part) =>
        `the arms did not record one ${part} (${before[part] ?? "none"}, ${after[part] ?? "none"}), so a score difference says nothing about the text`,
    );

export function judge({ before, after, beforeValidity, afterValidity }) {
  const ran = ranOn(before);
  const reasons = setupReasons(ran, ranOn(after));
  const denied = collectValidityDenials(beforeValidity, afterValidity, reasons);
  const b = readArm(before);
  const a = readArm(after);
  const names = [...new Set([...b.keys(), ...a.keys()])].sort(byText);
  if (names.length === 0) reasons.push("no case ran");
  if (b.duplicates.size > 0 || a.duplicates.size > 0)
    reasons.push("two cases share a name, so their results cannot be told apart");
  const cases = [];
  let blind = 0;
  let cost = 0;
  for (const name of names) {
    const sides = { before: b.get(name), after: a.get(name) };
    cost += (sides.before?.cost ?? 0) + (sides.after?.cost ?? 0);
    const judged = judgeCasePair(name, sides, denied, reasons);
    blind += judged.blind;
    cases.push(judged.entry);
  }
  if (cases.length > 0 && cases.every((c) => c.denied))
    reasons.push("a permission denial in its own runs voided every case");
  const verdict =
    reasons.length > 0 ? "VOID" : cases.some((c) => c.verdict === "LOSS") ? "LOSS" : "PASS";
  return { verdict, reasons, cases, blind, cost, ran };
}

const JUDGED = new Set(["llm", "baseline"]);
const decidable = (entry) =>
  (entry?.graders ?? []).every((grader) => !JUDGED.has(grader?.type)) &&
  (entry?.arms?.with ?? []).every((row) => Array.isArray(row?.graders) && row.graders.length > 0);

export function judgeAfterAlone({ after, afterValidity }) {
  if (!valid(afterValidity) || !(after?.cases ?? []).every(decidable)) return null;
  const best = {
    claudeVersion: after?.claudeVersion,
    suite: after?.suite,
    cases: (after?.cases ?? []).map((entry) => ({
      name: entry?.name,
      arms: {
        with: (entry?.arms?.with ?? []).map((row) => ({
          score: 1,
          graders: row.graders.map((grader) => ({ ...grader, passed: true })),
        })),
      },
    })),
  };
  const result = judge({ before: best, after, beforeValidity: afterValidity, afterValidity });
  return result.verdict === "PASS" ? { ...result, blind: null, afterOnly: true } : null;
}

export const MARKER = "<!-- pr-run-plugin-evals:compare -->";

const ranText = (result) =>
  Object.entries(result.ran)
    .map(([part, value]) => `${part} \`${value ?? "none"}\``)
    .join(", ");

const verdictLine = (result) => {
  const count = (verdict) => result.cases.filter((c) => c.verdict === verdict).length;
  if (result.verdict === "VOID") return `Voided: ${[...new Set(result.reasons)].join("; ")}.`;
  if (result.verdict === "LOSS")
    return `Failed: ${count("LOSS")} of ${result.cases.length} case(s) lose two runs' worth of mean score or grader pass rate.`;
  if (result.afterOnly)
    return `Passed: in each of ${result.cases.length} case(s) every counted grader fails at most one after run, so no before arm could show a loss and none ran.`;
  const denied = count("VOID");
  if (denied > 0)
    return `Passed: none of the ${result.cases.length - denied} graded case(s) loses two runs' worth of mean score or grader pass rate; ${denied} case(s) a permission denial in their own runs voided are not covered, so dispatch them again.`;
  return `Passed: none of ${result.cases.length} case(s) loses two runs' worth of mean score or grader pass rate.`;
};

export function comment(result, { base, head, runId, runUrl, record = true }) {
  const label = (name, i) => (CASE_NAME.test(name) ? `\`${name}\`` : `case ${i + 1}`);
  const rows = result.cases.map((c, i) =>
    c.verdict === "VOID"
      ? `| ${label(c.name, i)} | - | - | VOID${c.denied ? ": a permission denial in its own runs" : ""} |`
      : `| ${label(c.name, i)} | ${result.afterOnly ? "not run" : `${c.before.toFixed(3)} (${c.runs[0]} runs)`} | ${c.after.toFixed(3)} (${c.runs[1]} runs) | ${c.verdict}${c.lost.length ? `: ${c.lost.length} grader(s) lose two runs' worth of pass rate` : ""} |`,
  );
  const voided = result.cases.flatMap((c, i) =>
    (c.voided ?? []).map(
      (g, j) =>
        `- VOID grader: ${label(c.name, i)}, ${CASE_NAME.test(g) ? `\`${g}\`` : `grader ${j + 1}`}: an arm reports it cannot pass with the granted tools, so the verdict leaves it out.`,
    ),
  );
  return [
    MARKER,
    "### pr-run-plugin-evals / compare",
    "",
    verdictLine(result),
    "",
    result.afterOnly
      ? `- After: head \`${head}\`, run as plugin text on the default branch's harness, on ${ranText(result)}; before: merge base \`${base}\`, not run.`
      : `- Before: merge base \`${base}\`; after: head \`${head}\`; each ran as plugin text on the default branch's harness, on ${ranText(result)}.`,
    `- Graders voided (an arm reports they cannot pass with the granted tools): ${voided.length}.`,
    result.afterOnly
      ? "- This run gives no before score and no count of graders that cannot show a loss, because the before arm did not run."
      : `- Graders that cannot show a loss (their before pass rate is under the loss floor): ${result.blind}.`,
    `- Cost: ${result.cost.toFixed(2)} USD (the runs' costUsd).`,
    `- Run: ${runUrl}`,
    ...(record && result.verdict === "PASS"
      ? ["", ...recordLines(head, runId), gradedLine(result.cases)]
      : []),
    "",
    "<details><summary>Cases</summary>",
    "",
    "Loss: a case's mean score, or a grader's pass rate, falls by two runs' worth or more (2 divided by the run count, the smaller arm's when they differ), so one unlucky run is never a loss. A grader either arm reports cannot pass with the granted tools is VOID: both checks leave it out.",
    "",
    "| Case | Before mean | After mean | Verdict |",
    "|---|---|---|---|",
    ...rows,
    ...(voided.length > 0 ? ["", ...voided] : []),
    "",
    "</details>",
    "",
  ].join("\n");
}

export function main(
  argv = process.argv.slice(2),
  { log = print, error: report = console.error } = {},
) {
  let values;
  try {
    ({ values } = parseArgs({
      args: argv,
      options: {
        ...Object.fromEntries(
          ["before", "after", "base", "head", "run-id", "run-url", "out"].map((k) => [
            k,
            { type: "string" },
          ]),
        ),
        advisory: { type: "boolean", default: false },
        "no-record": { type: "boolean", default: false },
        "after-only": { type: "boolean", default: false },
      },
    }));
  } catch (error) {
    report(`compare-verdict: ${error.message}`);
    return 2;
  }
  if (
    !SHA.test(values.base ?? "") ||
    !SHA.test(values.head ?? "") ||
    !/^[1-9][0-9]{0,19}$/.test(values["run-id"] ?? "") ||
    !/^https:\/\/\S+$/.test(values["run-url"] ?? "") ||
    (!values.before && !values["after-only"]) ||
    !values.after ||
    !values.out
  ) {
    report(
      "compare-verdict: --before (or --after-only), --after, --out, a 40-hex --base and --head, a numeric --run-id and an https --run-url are required",
    );
    return 2;
  }
  let arms;
  try {
    const read = (dir) => ({
      results: JSON.parse(readFileSync(join(dir, "results.json"), "utf8")),
      validity: readFileSync(join(dir, "validity.txt"), "utf8"),
    });
    arms = { before: values["after-only"] ? null : read(values.before), after: read(values.after) };
  } catch (error) {
    report(`compare-verdict: an arm did not read: ${error.message}`);
    return 2;
  }
  const after = { after: arms.after.results, afterValidity: arms.after.validity };
  const result = arms.before
    ? judge({ before: arms.before.results, beforeValidity: arms.before.validity, ...after })
    : judgeAfterAlone(after);
  if (!result) {
    log("compare-verdict: UNDECIDED the after arm alone does not rule out a loss");
    return 1;
  }
  writeFileSync(
    values.out,
    comment(result, {
      base: values.base,
      head: values.head,
      runId: values["run-id"],
      runUrl: values["run-url"],
      record: !values["no-record"],
    }),
  );
  log(
    `compare-verdict: ${result.verdict} cases=${result.cases.length} blind=${result.blind} cost=${result.cost.toFixed(2)}`,
  );
  if (result.verdict !== "PASS" && values.advisory) {
    log(`::warning title=Compare Verdict (advisory)::${verdictLine(result)}`);
    return 0;
  }
  return result.verdict === "PASS" ? 0 : 1;
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? "").href) {
  process.exitCode = main();
}
