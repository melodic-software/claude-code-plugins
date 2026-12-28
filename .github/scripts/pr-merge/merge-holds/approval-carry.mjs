import { COMPARE_FILES, diffCovers, listedCommits, sameNetChange } from "./compare.mjs";
import { isSha } from "./github-syntax.mjs";
import { matchesFolded, matchesHoldPath, pathHold, REVIEW_FLOOR, undot } from "./hold-paths.mjs";
import { unpackOptions } from "./named-options.mjs";
import { diffFiles } from "./unified-diff.mjs";

function newCommits(then, now) {
  const [before, after] = [listedCommits(then), listedCommits(now)];
  if (before === null || after === null) return null;
  const old = new Set(before.map((c) => c?.sha));
  return after.filter((c) => !old.has(c?.sha));
}

export function mergedParents(then, now) {
  const parents = (newCommits(then, now) ?? []).flatMap((c) =>
    Array.isArray(c?.parents) ? c.parents.slice(1).map((p) => p?.sha) : [],
  );
  return [...new Set(parents.filter(isSha))];
}

export function baseMergesOnly(then, now, from, inBase = new Set()) {
  const added = newCommits(then, now);
  return (
    added !== null &&
    now.commits.some((c) => c?.sha === from) &&
    added.every(
      (c) =>
        Array.isArray(c?.parents) &&
        c.parents.length >= 2 &&
        c.parents.slice(1).every((p) => inBase.has(p?.sha)),
    )
  );
}

export function baseMergeCarry(then, now, from, ...rest) {
  const {
    inBase = [],
    diffs = null,
    changed,
  } = unpackOptions(rest, ["inBase", "diffs", "changed"], ["inBase", "diffs", "changed"]);
  const whole =
    diffs === null ||
    (Array.isArray(diffs) && Number.isInteger(changed) && diffFiles(diffs[1])?.length === changed);
  return (
    whole && baseMergesOnly(then, now, from, new Set(inBase)) && sameNetChange(then, now, diffs)
  );
}

export function exactBaseCarry(merges, based, trees = null, diffs = null) {
  const forward = (compare, statuses) =>
    statuses.includes(compare?.status) &&
    compare.behind_by === 0 &&
    listedCommits(compare) !== null;
  return (
    forward(merges, ["ahead"]) &&
    forward(based, ["ahead", "identical"]) &&
    sameNetChange(merges, based, diffs) &&
    sameModes(diffs === null ? merges : { files: diffFiles(diffs[0]) }, trees)
  );
}

function sameModes(merges, trees) {
  const modes = (tree) => {
    if (!Object.is(tree?.truncated, false) || !Array.isArray(tree.tree)) return null;
    const byPath = new Map();
    for (const entry of tree.tree) {
      if (
        typeof entry?.path === "string" &&
        typeof entry.mode === "string" &&
        entry.type !== "tree"
      )
        byPath.set(entry.path, entry.mode);
    }
    return byPath;
  };
  if (!Array.isArray(trees) || trees.length !== 2 || !Array.isArray(merges?.files)) return false;
  const [head, base] = trees.map(modes);
  if (head === null || base === null) return false;
  return merges.files.every((f) => {
    const gone = [
      ...(f.status === "removed" ? [f.filename] : []),
      ...(typeof f.previous_filename === "string" ? [f.previous_filename] : []),
    ];
    const kept = f.status === "removed" ? [] : [f.filename];
    return (
      gone.every((path) => !head.has(path) && !base.has(path)) &&
      kept.every((path) => head.has(path) && head.get(path) === base.get(path))
    );
  });
}

export function approvalCarry(then, now, from, inBase, ...rest) {
  const opts = unpackOptions(
    rest,
    [
      "merges",
      "based",
      "dismissal",
      "trees",
      "holdPaths",
      "diffs",
      "mergeDiffs",
      "floor",
      "carryRefuses",
    ],
    ["merges", "based", "holdPaths", "diffs", "floor", "carryRefuses"],
  );
  const {
    merges,
    based,
    dismissal = null,
    trees = null,
    holdPaths,
    diffs = null,
    mergeDiffs = null,
    floor = null,
    carryRefuses,
  } = opts;
  const pushed = (commits) =>
    dismissal === null || (commits ?? []).some((c) => c?.sha === dismissal);
  const merged =
    baseMergesOnly(then, now, from, new Set(inBase)) &&
    pushed(newCommits(then, now)) &&
    (sameNetChange(then, now, diffs) || exactBaseCarry(merges, based, trees, mergeDiffs));
  return (
    merged ||
    (holdPaths !== undefined &&
      ungatedSince(merges, holdPaths, mergeDiffs?.[0] ?? null, floor, carryRefuses) &&
      pushed(listedCommits(merges)))
  );
}

// BEGIN carry-refuses CARRY_REFUSES: https://github.com/melodic-software/claude-code-plugins/blob/main/lib/carry-refuses.json
export const CARRY_REFUSES = Object.freeze([
  ".github/workflows/**",
  ".github/actions/**",
  ".github/scripts/**",
  ".github/standards/**",
  "config/pr-pipeline.yaml",
  "docs/conventions/pr-pipeline/**",
  "schemas/pr-pipeline/**",
  "scripts/**",
  "lib/**",
  "plugins/source-control/skills/babysit-prs/scripts/**",
  "plugins/source-control/lib/merge-holds.mjs",
  "plugins/source-control/lib/merge-holds/**",
  "plugins/source-control/lib/hold-path-classes.json",
  "plugins/source-control/scripts/**",
]);
// END carry-refuses CARRY_REFUSES: https://github.com/melodic-software/claude-code-plugins/blob/main/scripts/sync-hold-floor.py

const matchesHoldGlob = (path, glob) => {
  const trimmed = String(glob).endsWith("/") ? String(glob).slice(0, -1) : String(glob);
  const candidates = [
    trimmed,
    `${trimmed}/**`,
    ...(trimmed.endsWith("/**") ? [trimmed.slice(0, -3)] : []),
  ];
  return candidates.some((each) => matchesHoldPath(path, each));
};

export function ungatedSince(
  merges,
  holdPaths,
  diff = null,
  floor = null,
  carryRefuses = undefined,
) {
  const listed = merges?.files;
  if (
    merges?.status !== "ahead" ||
    merges.behind_by !== 0 ||
    listedCommits(merges) === null ||
    !Array.isArray(listed)
  )
    return false;
  const files = listed.length >= COMPARE_FILES ? diffFiles(diff) : listed;
  if (files !== listed && !diffCovers(merges, files)) return false;
  if (
    !files.every((f) => typeof f?.filename === "string") ||
    (carryRefuses !== undefined &&
      (!Array.isArray(carryRefuses) ||
        !carryRefuses.every((g) => typeof g === "string" && g !== "")))
  )
    return false;
  const paths = files.flatMap((f) => [
    f.filename,
    ...(typeof f.previous_filename === "string" ? [f.previous_filename] : []),
  ]);
  const refuses = carryRefuses === undefined ? CARRY_REFUSES : [...CARRY_REFUSES, ...carryRefuses];
  if (Array.isArray(floor)) {
    return (
      Array.isArray(holdPaths) &&
      !paths.some((path) =>
        [...floor, ...holdPaths, ...refuses].some((glob) => matchesHoldGlob(path, glob)),
      )
    );
  }
  const loaded = [...REVIEW_FLOOR, ...refuses].map(undot);
  return (
    Array.isArray(holdPaths) &&
    pathHold(paths, holdPaths) === null &&
    !paths.some((path) => matchesFolded(undot(path), loaded))
  );
}
