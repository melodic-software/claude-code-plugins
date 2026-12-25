import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import process from "node:process";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import { tallyBreaker } from "./dismissal-breaker.mjs";

const SCRIPT = fileURLToPath(new URL("./dismissal-breaker.mjs", import.meta.url));
const marker = (producer, dimension) =>
  `Evidence...\n<!-- improvement-signal: producer=${producer} dimension=${dimension} -->\n`;
const closed = (
  n,
  { producer = "hotspots", dimension = "code-health", dismissed = 0, start = 1 } = {},
) =>
  Array.from({ length: n }, (_, i) => ({
    ref: `#${start + i}`,
    body: marker(producer, dimension),
    dismissed: i < dismissed,
  }));
const only = (result) => {
  assert.equal(result.signals.length, 1, "one signal expected");
  return result.signals[0];
};

test("10 decisions with 2 dismissed is 20%, above a 15% threshold, so the signal is demoted with the report's breaker line", () => {
  const row = only(
    tallyBreaker({ percent: 15, closedItems: closed(10, { dismissed: 2 }), dismissedEntries: [] }),
  );
  assert.deepEqual([row.dismissed, row.total, row.rate, row.demoted], [2, 10, 20, true]);
  assert.equal(
    row.notice,
    "breaker: hotspots (code-health): 20% dismissed (2/10 decisions, threshold 15%); demoted to report-only until reset or tuned",
  );
});

test("9 decisions all dismissed stay below the 10-decision minimum sample, so the breaker does not apply", () => {
  const row = only(
    tallyBreaker({ percent: 15, closedItems: closed(9, { dismissed: 9 }), dismissedEntries: [] }),
  );
  assert.deepEqual([row.dismissed, row.total, row.demoted], [9, 9, false]);
});

test("a rate equal to the threshold does not strictly exceed it: 3 of 20 is 15% and stays filing, 4 of 20 is 20% and is demoted", () => {
  assert.equal(
    only(
      tallyBreaker({
        percent: 15,
        closedItems: closed(20, { dismissed: 3 }),
        dismissedEntries: [],
      }),
    ).demoted,
    false,
  );
  assert.equal(
    only(
      tallyBreaker({
        percent: 15,
        closedItems: closed(20, { dismissed: 4 }),
        dismissedEntries: [],
      }),
    ).demoted,
    true,
  );
  assert.equal(
    only(
      tallyBreaker({
        percent: 25,
        closedItems: closed(20, { dismissed: 4 }),
        dismissedEntries: [],
      }),
    ).demoted,
    false,
    "a configured 25% threshold keeps 20% filing",
  );
  for (const [dismissed, total, percent] of [
    [7, 100, 7],
    [14, 100, 14],
    [11, 20, 55],
    [7, 25, 28],
  ]) {
    assert.equal(
      only(
        tallyBreaker({ percent, closedItems: closed(total, { dismissed }), dismissedEntries: [] }),
      ).demoted,
      false,
      `${dismissed}/${total} is exactly ${percent}%`,
    );
  }
});

test("a dismissed.jsonl entry whose issue_ref names a counted closed item is counted once, and interactive entries count in both numerator and denominator", () => {
  const items = closed(9, { dismissed: 1 });
  const dismissedEntries = [
    {
      candidate: "x",
      producer: "hotspots",
      dimension: "code-health",
      issue_ref: "#1",
      source: "triage",
    },
    { candidate: "y", producer: "hotspots", dimension: "code-health", source: "operator" },
  ];
  const row = only(tallyBreaker({ percent: 15, closedItems: items, dismissedEntries }));
  assert.deepEqual(
    [row.dismissed, row.total, row.demoted],
    [2, 10, true],
    "1 closed dismissal + 1 interactive = 2 of 9 + 1 = 10 decisions, 20%",
  );
});

test("a dismissed.jsonl entry with an issue_ref takes its outcome from the closed item: an unmatched ref is warned once and never counted, while an entry without one counts", () => {
  const entry = { producer: "hotspots", dimension: "code-health", issue_ref: "acme/app#1" };
  const result = tallyBreaker({
    percent: 15,
    closedItems: closed(1),
    dismissedEntries: [
      entry,
      { ...entry },
      { producer: "hotspots", dimension: "code-health", source: "operator" },
    ],
  });
  assert.deepEqual(
    [only(result).dismissed, only(result).total],
    [1, 2],
    "closed #1 accepted plus one interactive dismissal; the acme/app#1 lines add nothing",
  );
  assert.deepEqual(result.warnings, [
    'dismissed.jsonl issue_ref "acme/app#1" matches no closed item\'s ref, so it is not counted',
  ]);
});

test("the documented architecture signal, dimension code / architecture, is tallied from its marker and from dismissed.jsonl", () => {
  const result = tallyBreaker({
    percent: 15,
    closedItems: closed(9, {
      producer: "architecture:improve",
      dimension: "code / architecture",
      dismissed: 9,
    }),
    dismissedEntries: [
      { producer: "architecture:improve", dimension: "code / architecture", source: "operator" },
    ],
  });
  const row = only(result);
  assert.deepEqual(
    [row.producer, row.dimension, row.dismissed, row.total, row.demoted],
    ["architecture:improve", "code / architecture", 10, 10, true],
  );
});

test("entries missing producer or dimension, and closed items without the marker, are never attributed to a signal", () => {
  const result = tallyBreaker({
    percent: 15,
    closedItems: [
      { ref: "#7", body: "no marker here", dismissed: true },
      ...closed(1, { start: 8 }),
    ],
    dismissedEntries: [
      { candidate: "old", dismissed_at: "2026-01-01T00:00:00Z" },
      { producer: "hotspots" },
    ],
  });
  const row = only(result);
  assert.deepEqual(
    [row.producer, row.dimension, row.dismissed, row.total],
    ["hotspots", "code-health", 0, 1],
  );
});

test("signals group by producer and dimension together: the same dimension from two producers is two signals", () => {
  const result = tallyBreaker({
    percent: 15,
    closedItems: [
      ...closed(10, { producer: "hotspots", dismissed: 5 }),
      ...closed(10, { producer: "audit-duplication", start: 100 }),
    ],
    dismissedEntries: [],
  });
  assert.deepEqual(
    result.signals.map((row) => [row.producer, row.dismissed, row.total, row.demoted]),
    [
      ["audit-duplication", 0, 10, false],
      ["hotspots", 5, 10, true],
    ],
  );
  assert.deepEqual(
    result.demoted.map(({ producer, dimension }) => [producer, dimension]),
    [["hotspots", "code-health"]],
  );
  const byDimension = tallyBreaker({
    percent: 15,
    closedItems: [
      ...closed(10, { dimension: "code-health" }),
      ...closed(10, { dimension: "performance", start: 100 }),
    ],
    dismissedEntries: [],
  });
  assert.deepEqual(
    byDimension.signals.map((row) => [row.producer, row.dimension, row.total]),
    [
      ["hotspots", "code-health", 10],
      ["hotspots", "performance", 10],
    ],
    "one producer with two dimensions is two signals",
  );
});

test("a percent that is not a positive integer, a closed item without a boolean dismissed, or a non-text dismissedJsonl is refused, and the command exits 2", () => {
  assert.throws(
    () =>
      tallyBreaker({
        percent: 15,
        closedItems: [{ ref: "#1", body: "", dismissed: "yes" }],
        dismissedEntries: [],
      }),
    Error,
  );
  assert.throws(
    () =>
      execFileSync(process.execPath, [SCRIPT], {
        input: JSON.stringify({ percent: 15, closedItems: [], dismissedJsonl: [] }),
        stdio: "pipe",
      }),
    (error) => error.status === 2,
  );
  assert.throws(
    () =>
      execFileSync(process.execPath, [SCRIPT], {
        input: JSON.stringify({ closedItems: [] }),
        stdio: "pipe",
      }),
    (error) => error.status === 2,
    "a request without percent is refused",
  );
  for (const percent of [0, -1, 15.5, "15", undefined]) {
    assert.throws(
      () => tallyBreaker({ percent, closedItems: [], dismissedEntries: [] }),
      Error,
      String(percent),
    );
  }
  assert.throws(
    () =>
      execFileSync(process.execPath, [SCRIPT], {
        input: JSON.stringify({ percent: 0, closedItems: [] }),
        stdio: "pipe",
      }),
    (error) => error.status === 2,
  );
  assert.throws(
    () =>
      execFileSync(process.execPath, [SCRIPT], {
        input: JSON.stringify({ percent: 15 }),
        stdio: "pipe",
      }),
    (error) => error.status === 2,
    "no closedItems tallies nothing",
  );
});

test("the command reads closed items and the dismissed.jsonl text on stdin, skips a byte-order mark, and warns on a malformed line by number", () => {
  const entry = JSON.stringify({
    producer: "hotspots",
    dimension: "code-health",
    source: "operator",
  });
  const jsonl = `\uFEFF${entry}\r\nnot json\r\n${entry}\r\n\r\n`;
  const out = JSON.parse(
    execFileSync(process.execPath, [SCRIPT], {
      input: JSON.stringify({ percent: 15, closedItems: closed(8), dismissedJsonl: jsonl }),
      encoding: "utf8",
    }),
  );
  assert.deepEqual(
    [out.signals[0].dismissed, out.signals[0].total, out.signals[0].demoted],
    [2, 10, true],
    "2 of 10 is 20%, above 15%",
  );
  assert.deepEqual(out.warnings, ["dismissed.jsonl line 2 is not JSON and is not counted"]);
  assert.match(
    out.demoted[0].notice,
    /^breaker: hotspots \(code-health\): 20% dismissed \(2\/10 decisions, threshold 15%\)/,
  );
});
