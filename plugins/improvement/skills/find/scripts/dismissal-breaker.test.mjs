import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import process from "node:process";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import { tallyBreaker } from "./dismissal-breaker.mjs";

const SCRIPT = fileURLToPath(new URL("./dismissal-breaker.mjs", import.meta.url));
const marker = (producer, dimension) => `Evidence...\n<!-- improvement-signal: producer=${producer} dimension=${dimension} -->\n`;
const closed = (n, { producer = "hotspots", dimension = "code-health", dismissed = 0, start = 1 } = {}) =>
  Array.from({ length: n }, (_, i) => ({ ref: `#${start + i}`, body: marker(producer, dimension), dismissed: i < dismissed }));
const only = (result) => {
  assert.equal(result.signals.length, 1, "one signal expected");
  return result.signals[0];
};

test("10 decisions with 2 dismissed is 20%, above the default 15%, so the signal is demoted with the report's breaker line", () => {
  const row = only(tallyBreaker({ closedItems: closed(10, { dismissed: 2 }), dismissedEntries: [] }));
  assert.deepEqual([row.dismissed, row.total, row.rate, row.demoted], [2, 10, 20, true]);
  assert.equal(row.notice, "breaker: hotspots (code-health): 20% dismissed (2/10 decisions, threshold 15%); demoted to report-only until reset or tuned");
});

test("9 decisions all dismissed stay below the 10-decision minimum sample, so the breaker does not apply", () => {
  const row = only(tallyBreaker({ closedItems: closed(9, { dismissed: 9 }), dismissedEntries: [] }));
  assert.deepEqual([row.dismissed, row.total, row.demoted], [9, 9, false]);
});

test("a rate equal to the threshold does not strictly exceed it: 3 of 20 is 15% and stays filing, 4 of 20 is 20% and is demoted", () => {
  assert.equal(only(tallyBreaker({ closedItems: closed(20, { dismissed: 3 }), dismissedEntries: [] })).demoted, false);
  assert.equal(only(tallyBreaker({ closedItems: closed(20, { dismissed: 4 }), dismissedEntries: [] })).demoted, true);
  assert.equal(only(tallyBreaker({ percent: 25, closedItems: closed(20, { dismissed: 4 }), dismissedEntries: [] })).demoted, false, "a configured 25% threshold keeps 20% filing");
});

test("a dismissed.jsonl entry whose issue_ref names a counted closed item is counted once, and interactive entries count in both numerator and denominator", () => {
  const items = closed(9, { dismissed: 1 });
  const dismissedEntries = [
    { candidate: "x", producer: "hotspots", dimension: "code-health", issue_ref: "#1", source: "triage" },
    { candidate: "y", producer: "hotspots", dimension: "code-health", source: "operator" },
  ];
  const row = only(tallyBreaker({ closedItems: items, dismissedEntries }));
  assert.deepEqual([row.dismissed, row.total, row.demoted], [2, 10, true], "1 closed dismissal + 1 interactive = 2 of 9 + 1 = 10 decisions, 20%");
});

test("two dismissed.jsonl lines carrying the same issue_ref count as one dismissal", () => {
  const entry = { producer: "ci-health", dimension: "ci", issue_ref: "#40" };
  const row = only(tallyBreaker({ closedItems: [], dismissedEntries: [entry, { ...entry }] }));
  assert.deepEqual([row.dismissed, row.total], [1, 1]);
});

test("entries missing producer or dimension, and closed items without the marker, are never attributed to a signal", () => {
  const result = tallyBreaker({
    closedItems: [{ ref: "#7", body: "no marker here", dismissed: true }, ...closed(1, { start: 8 })],
    dismissedEntries: [{ candidate: "old", dismissed_at: "2026-01-01T00:00:00Z" }, { producer: "hotspots" }],
  });
  const row = only(result);
  assert.deepEqual([row.producer, row.dimension, row.dismissed, row.total], ["hotspots", "code-health", 0, 1]);
});

test("signals group by producer and dimension together: the same dimension from two producers is two signals", () => {
  const result = tallyBreaker({
    closedItems: [...closed(10, { producer: "hotspots", dismissed: 5 }), ...closed(10, { producer: "audit-duplication", start: 100 })],
    dismissedEntries: [],
  });
  assert.deepEqual(result.signals.map((row) => [row.producer, row.dismissed, row.total, row.demoted]), [
    ["audit-duplication", 0, 10, false],
    ["hotspots", 5, 10, true],
  ]);
  assert.deepEqual(result.demoted, [{ producer: "hotspots", dimension: "code-health" }]);
});

test("a percent outside 5 to 100 or not an integer is refused, and the command exits 2", () => {
  for (const percent of [4, 101, 15.5, "15"]) {
    assert.throws(() => tallyBreaker({ percent, closedItems: [], dismissedEntries: [] }), Error, String(percent));
  }
  assert.throws(() => execFileSync(process.execPath, [SCRIPT], { input: JSON.stringify({ percent: 4, closedItems: [] }), stdio: "pipe" }), (error) => error.status === 2);
  assert.throws(() => execFileSync(process.execPath, [SCRIPT], { input: JSON.stringify({}), stdio: "pipe" }), (error) => error.status === 2, "no closedItems tallies nothing");
});

test("the command reads closed items and the dismissed.jsonl text on stdin, defaults the threshold to 15, and warns on a malformed line", () => {
  const jsonl = `${JSON.stringify({ producer: "hotspots", dimension: "code-health", source: "operator" })}\r\nnot json\n\n`;
  const out = JSON.parse(execFileSync(process.execPath, [SCRIPT], { input: JSON.stringify({ closedItems: closed(9), dismissedJsonl: jsonl }), encoding: "utf8" }));
  assert.equal(out.percent, 15);
  assert.deepEqual([out.signals[0].dismissed, out.signals[0].total, out.signals[0].demoted], [1, 10, false], "1 of 10 is 10%, below 15%");
  assert.equal(out.warnings.length, 1);
});
