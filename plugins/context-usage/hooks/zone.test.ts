import { expect, test } from "claude-code/testing";

import cases from "../scripts/context-zone.fixtures.mjs";
import { readZone } from "./context-zone-reader.js";
import {
  basisFrom,
  compactWindowOf,
  effectiveEdges,
  readBands,
  tokenShape,
  usedPercent,
  type Zone,
  zoneOfWindow,
} from "./zone.js";
import { TOKEN_SEMANTICS_MIN_VERSION, ZONE_DEFAULTS } from "./zone-defaults.js";

const HOME = "/srv/u";
const fakeEngine = (files: Record<string, string>) =>
  ({
    env: { get: async (name: string) => (name === "HOME" ? HOME : undefined) },
    fs: {
      read: async (path: string) => {
        if (!(path in files)) throw new Error(`ENOENT: ${path}`);
        return files[path];
      },
    },
  }) as never;

test("fixture: the shared file holds reader cases", () => {
  expect(cases.length).toBeGreaterThanOrEqual(20);
});

for (const c of cases) {
  test(`fixture: ${c.name}`, async () => {
    const files: Record<string, string> = {};
    if (c.snapshot !== null) {
      const raw = c.snapshot as { raw?: string };
      files[`${HOME}/.claude/context-usage/context/${c.sid}.json`] =
        typeof raw.raw === "string" ? raw.raw : JSON.stringify(c.snapshot);
    }
    for (const [rel, planted] of Object.entries(c.plant ?? {}))
      files[`${HOME}/.claude/${rel}`] = JSON.stringify(planted);
    const got = await readZone(fakeEngine(files), c.sid, c.now * 1000);
    expect(got?.zone ?? "unknown").toBe(c.expect);
  });
}

const D = ZONE_DEFAULTS;
const rows = Object.entries(D.token_bands).map(([k, v]) => ({ window: Number(k), ...v }));
const rowAt = (index: number) => {
  const row = rows.at(index);
  if (row === undefined) throw new Error(`zone-defaults ships no token_bands row at ${index}`);
  return row;
};
const SMALL = rowAt(0);
const LARGE = rowAt(-1);
const pct = (p: number, basis: number) => Math.floor((p * basis) / 100);
const shipped = readBands(null).bands;
const expected = (size: number, basis = size) => {
  const row = rows.filter((r) => r.window <= size).at(-1);
  return {
    light: Math.min(
      row?.light_max_tokens ?? Number.POSITIVE_INFINITY,
      pct(D.light_max_used_percentage, basis),
    ),
    moderate: Math.min(
      row?.moderate_max_tokens ?? Number.POSITIVE_INFINITY,
      pct(D.moderate_max_used_percentage, basis),
    ),
    clampedToThreshold: false,
  };
};
const VERSION = TOKEN_SEMANTICS_MIN_VERSION;

test("defaults: readBands(null) carries the shipped defaults", () => {
  expect([shipped.light, shipped.moderate, shipped.tokens]).toEqual([
    D.light_max_used_percentage,
    D.moderate_max_used_percentage,
    rows.map((r) => [r.window, r.light_max_tokens, r.moderate_max_tokens]),
  ]);
});

const lowered = LARGE.window * 0.4;
const matrix = [
  { name: "small window, full basis", size: SMALL.window, basis: SMALL.window },
  { name: "large window, full basis", size: LARGE.window, basis: LARGE.window },
  { name: "large window, lowered auto-compact basis", size: LARGE.window, basis: lowered },
];

test("edges: each edge is the lesser of the class row and the percent of the basis", () => {
  expect(matrix.map((m) => effectiveEdges(shipped, m.size, m.basis))).toEqual(
    matrix.map((m) => expected(m.size, m.basis)),
  );
});

test("edges: hand-worked values for fixed bands, independent of the formula", () => {
  const bands = {
    light: 50,
    moderate: 75,
    tokens: [
      [200_000, 100_000, 150_000],
      [1_000_000, 128_000, 500_000],
    ] as [number, number, number][],
  };
  expect(effectiveEdges(bands, 200_000, 200_000)).toEqual({
    light: 100_000,
    moderate: 150_000,
    clampedToThreshold: false,
  });
  expect(effectiveEdges(bands, 1_000_000, 1_000_000)).toEqual({
    light: 128_000,
    moderate: 500_000,
    clampedToThreshold: false,
  });
  expect(effectiveEdges(bands, 1_000_000, 400_000)).toEqual({
    light: 128_000,
    moderate: 300_000,
    clampedToThreshold: false,
  });
  expect(effectiveEdges(bands, 1_000_000, 333_333)).toEqual({
    light: 128_000,
    moderate: 249_999,
    clampedToThreshold: false,
  });
  expect(effectiveEdges(bands, 1_000_000, 400_000, 280_000)).toEqual({
    light: 128_000,
    moderate: 279_999,
    clampedToThreshold: true,
  });
});

const win = (size: number, basis: number, input: number, extra: Record<string, unknown> = {}) => ({
  total_input_tokens: input,
  total_output_tokens: 0,
  context_window_size: size,
  auto_compact_window: basis,
  used_percentage: usedPercent(input, size, basis),
  current_usage: {},
  ...extra,
});

test("zones: a 1M window with a 400K auto-compact window is heavy one token past the moderate edge", () => {
  const edge = effectiveEdges(shipped, LARGE.window, lowered)?.moderate as number;
  expect([
    zoneOfWindow(win(LARGE.window, lowered, edge), VERSION, shipped),
    zoneOfWindow(win(LARGE.window, lowered, edge + 1), VERSION, shipped),
  ]).toEqual(["moderate", "heavy"]);
});

test("zones: the token shape only makes a zone arrive earlier than the percent shape alone", () => {
  const rank: Record<Zone, number> = { light: 0, moderate: 1, heavy: 2 };
  for (const m of matrix) {
    for (let input = 0; input <= m.basis; input += m.basis / 400) {
      const w = win(m.size, m.basis, input);
      const both = zoneOfWindow(w, VERSION, shipped) as Zone;
      const percentOnly = zoneOfWindow(w, "0", shipped) as Zone;
      expect(rank[both] >= rank[percentOnly]).toBe(true);
    }
  }
});

test("threshold: an auto-compaction threshold below an edge clamps it one token under the threshold", () => {
  const moderate = effectiveEdges(shipped, SMALL.window, SMALL.window)?.moderate as number;
  const threshold = moderate - 1000;
  expect(effectiveEdges(shipped, SMALL.window, SMALL.window, threshold)).toEqual({
    light: Math.min(expected(SMALL.window).light, threshold - 1),
    moderate: threshold - 1,
    clampedToThreshold: true,
  });
  expect(
    effectiveEdges(shipped, SMALL.window, SMALL.window, moderate + 1)?.clampedToThreshold,
  ).toBe(false);
  expect(
    tokenShape(win(SMALL.window, SMALL.window, 0), VERSION, shipped, SMALL.window, threshold)
      ?.moderate,
  ).toBe(threshold - 1);
  expect(
    zoneOfWindow(
      win(SMALL.window, SMALL.window, threshold, { auto_compact_threshold: threshold }),
      VERSION,
      shipped,
    ),
  ).toBe("heavy");
});

test("threshold: a threshold that is not a positive count within the window is ignored", () => {
  for (const t of [0, -5, Number.NaN, SMALL.window + 1, "1000", null]) {
    expect(effectiveEdges(shipped, SMALL.window, SMALL.window, t)?.clampedToThreshold).toBe(false);
  }
});

test("edges: defined whenever the basis is known, even with no class row", () => {
  const tiny = SMALL.window / 2;
  expect(effectiveEdges(shipped, tiny, tiny)).toEqual({
    light: pct(D.light_max_used_percentage, tiny),
    moderate: pct(D.moderate_max_used_percentage, tiny),
    clampedToThreshold: false,
  });
  expect(tokenShape(win(tiny, tiny, 10), VERSION, shipped, tiny)).toEqual({
    used: 10,
    size: tiny,
    light: pct(D.light_max_used_percentage, tiny),
    moderate: pct(D.moderate_max_used_percentage, tiny),
  });
  expect([
    effectiveEdges(shipped, SMALL.window, 0),
    effectiveEdges(shipped, SMALL.window, undefined),
  ]).toEqual([undefined, undefined]);
});

test("edges: with no class row for the window the zone applies the threshold-clamped edges it publishes", () => {
  const bands = { ...shipped, tokens: shipped.tokens.filter(([cls]) => cls > SMALL.window) };
  const threshold = pct(D.moderate_max_used_percentage, SMALL.window) - 1000;
  const edges = effectiveEdges(bands, SMALL.window, SMALL.window, threshold);
  expect(edges).toEqual({
    light: Math.min(pct(D.light_max_used_percentage, SMALL.window), threshold - 1),
    moderate: threshold - 1,
    clampedToThreshold: true,
  });
  const at = (input: number) =>
    zoneOfWindow(
      win(SMALL.window, SMALL.window, input, { auto_compact_threshold: threshold }),
      VERSION,
      bands,
    );
  expect([at(threshold - 1) === "heavy", at(threshold)]).toEqual([false, "heavy"]);
});

test("zones.json: staleness_seconds is a known key, not a malformed percent", () => {
  expect(
    readBands(JSON.stringify({ staleness_seconds: D.staleness_seconds + 60 })).notices,
  ).toEqual([]);
});

test("zones.json: token_bands and percents still override the defaults", () => {
  const { bands, notices } = readBands(
    JSON.stringify({
      light_max_used_percentage: 30,
      moderate_max_used_percentage: 60,
      token_bands: { "1000000": { light_max_tokens: 210_000, moderate_max_tokens: 410_000 } },
    }),
  );
  expect(notices).toEqual([]);
  expect(effectiveEdges(bands, LARGE.window, LARGE.window)).toEqual({
    light: 210_000,
    moderate: 410_000,
    clampedToThreshold: false,
  });
  expect(effectiveEdges(bands, LARGE.window, lowered)).toEqual({
    light: 120_000,
    moderate: 240_000,
    clampedToThreshold: false,
  });
});

test("basis: auto-compact window, then the full window when auto-compaction is off, else the fallback", () => {
  expect([
    basisFrom(LARGE.window, { rawMaxTokens: lowered, isAutoCompactEnabled: true }),
    basisFrom(LARGE.window, { rawMaxTokens: lowered, isAutoCompactEnabled: false }),
    basisFrom(LARGE.window, undefined),
    basisFrom(LARGE.window, { rawMaxTokens: LARGE.window * 2, isAutoCompactEnabled: true }),
  ]).toEqual([
    { compactWindow: lowered, basis_source: "auto_compact" },
    { compactWindow: LARGE.window, basis_source: "full_window" },
    { compactWindow: undefined, basis_source: "fallback" },
    { compactWindow: undefined, basis_source: "fallback" },
  ]);
});

test("used percent: input tokens over the auto-compact window, rounded to a whole percentage", () => {
  expect([
    usedPercent(81_287, 1_000_000, 400_000),
    usedPercent(15_500, 200_000, undefined),
    usedPercent(15_500, 200_000, 200_000),
    usedPercent(81_287, 1_000_000, 0),
    usedPercent(81_287, 1_000_000, 2_000_000),
  ]).toEqual([20, 8, 8, 8, 8]);
});

test("used percent: unknown without input tokens or a window, and capped at 100 past the window", () => {
  expect([
    usedPercent(undefined, 200_000, 100_000),
    usedPercent(5, 0, undefined),
    usedPercent(450_000, 1_000_000, 400_000),
  ]).toEqual([undefined, undefined, 100]);
});

test("compact window: only a positive window no larger than the model window counts", () => {
  expect([
    compactWindowOf(1_000_000, 400_000),
    compactWindowOf(1_000_000, 1_000_000),
    compactWindowOf(1_000_000, 0),
    compactWindowOf(1_000_000, 2_000_000),
    compactWindowOf(1_000_000, undefined),
  ]).toEqual([400_000, 1_000_000, undefined, undefined, undefined]);
});
