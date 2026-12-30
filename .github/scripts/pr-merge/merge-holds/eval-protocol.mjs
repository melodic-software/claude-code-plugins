import process from "node:process";

import {
  approvalCarry,
  baseMergeCarry,
  baseMergesOnly,
  exactBaseCarry,
  mergedParents,
  ungatedSince,
} from "./approval-carry.mjs";
import { autoDismissed, fromRest, liftsOf, pathLifters } from "./approving-reviews.mjs";
import { diffCovers, needsDiff, sameNetChange } from "./compare.mjs";
import {
  extractDecisionLinks,
  isDecisionCommentShape,
  namesPull,
  pickNewestDecision,
  recordsDecision,
} from "./cost-decision.mjs";
import { refsNumbers } from "./issue-links.mjs";
import { writeLine } from "./line-output.mjs";
import { baselineOnly, baselineOnlyFor, syncedCopy } from "./pull-request-authors.mjs";
import {
  costNotices,
  decidedHead,
  laneChange,
  laneChangeListed,
  REVIEW_LANES,
  unranHead,
} from "./review-lanes.mjs";
import { diffFiles } from "./unified-diff.mjs";

const asArray = (value) => (Array.isArray(value) ? value : []);

const EVAL_OPS = Object.freeze({
  "path-lifters": ({ reviews, humans, head }) =>
    pathLifters(asArray(reviews).map(fromRest), new Set(asArray(humans)), head),
  "auto-dismissed": ({ events }) => Object.fromEntries(autoDismissed(events)),
  "lifts-of": ({ reviews, humans, dismissed }) =>
    liftsOf(
      asArray(reviews).map(fromRest),
      new Set(asArray(humans)),
      new Map(Object.entries(dismissed ?? {})),
    ).map(({ login, sha, dismissal }) => [login, sha, dismissal]),
  "diff-files": ({ text }) => diffFiles(text),
  "diff-covers": ({ compare, files }) => diffCovers(compare, files),
  "needs-diff": ({ compare }) => needsDiff(compare),
  "same-net-change": ({ decided, current, diffs = null }) => sameNetChange(decided, current, diffs),
  "merged-parents": ({ then, now }) => mergedParents(then, now),
  "base-merges-only": ({ then, now, start, inBase = [] }) =>
    baseMergesOnly(then, now, start, new Set(asArray(inBase))),
  "base-merge-carry": ({ then, now, start, inBase = [], diffs = null, changed }) =>
    baseMergeCarry(then, now, start, {
      inBase: asArray(inBase),
      diffs,
      changed: changed === null ? undefined : changed,
    }),
  "exact-base-carry": ({ merges, based, trees = null, diffs = null }) =>
    exactBaseCarry(merges, based, trees, diffs),
  "ungated-since": ({ merges, holdPaths, diff = null, floor = null, carryRefuses }) =>
    ungatedSince(merges, holdPaths, diff, floor, carryRefuses),
  "approval-carry": ({
    then,
    now,
    start,
    inBase = [],
    merges,
    based,
    dismissal = null,
    trees = null,
    holdPaths,
    diffs = null,
    mergeDiffs = null,
    floor = null,
    carryRefuses,
  }) =>
    approvalCarry(then, now, start, asArray(inBase), {
      merges,
      based,
      dismissal,
      trees,
      holdPaths: holdPaths === null ? undefined : holdPaths,
      diffs,
      mergeDiffs,
      floor,
      carryRefuses,
    }),
  "names-pull": ({ text, number }) => namesPull(text, number),
  "records-decision": ({ body }) => recordsDecision(body),
  "decision-links": ({ body, repo }) => extractDecisionLinks(body, repo),
  "decision-comment-shape": ({ comment, target, number, opened }) =>
    isDecisionCommentShape(comment, { target, number, opened: Date.parse(opened) }),
  "pick-decision": ({ decisions }) => pickNewestDecision(asArray(decisions)) ?? null,
  "lane-change": ({ compare }) => laneChange(compare),
  "lane-change-listed": ({ compare, from, to }) => laneChangeListed(compare, from, to),
  "cost-notices": ({ annotations, head, at }) => costNotices(annotations, head, at),
  "decided-head": ({ notices, at }) => decidedHead(asArray(notices), at),
  "unran-head": ({ activity, ran, decided, at }) => unranHead(activity, ran, decided, at),
  "synced-copy": ({ pull, config }) => syncedCopy(pull, config),
  "baseline-only": ({ author, files, login, appId, baselineFile }) =>
    appId === undefined
      ? baselineOnlyFor(author, files, login, baselineFile)
      : baselineOnly(author, files, appId, baselineFile),
  "refs-numbers": ({ body }) => {
    const numbers = refsNumbers(body);
    return numbers === null ? null : [...numbers];
  },
  "review-lanes": () => REVIEW_LANES,
});

function runEvalOp(op, args) {
  if (!Object.hasOwn(EVAL_OPS, op)) {
    throw new Error(`unknown eval operation: ${String(op)}`);
  }
  return EVAL_OPS[op](args ?? {});
}

function evalStreamLine(line) {
  try {
    const { op, args } = JSON.parse(line);
    return JSON.stringify({ ok: true, result: runEvalOp(op, args) });
  } catch (error) {
    return JSON.stringify({ ok: false, error: String(error?.message ?? error) });
  }
}

async function evalStreamCli() {
  let buffer = "";
  process.stdin.setEncoding("utf8");
  for await (const chunk of process.stdin) {
    buffer += chunk;
    let idx = buffer.indexOf("\n");
    while (idx !== -1) {
      const line = buffer.slice(0, idx).trim();
      buffer = buffer.slice(idx + 1);
      if (line) writeLine(evalStreamLine(line));
      idx = buffer.indexOf("\n");
    }
  }
  if (buffer.trim()) writeLine(evalStreamLine(buffer.trim()));
  return 0;
}

export async function evalCli([op] = []) {
  try {
    if (!op) {
      throw new Error("usage: merge-holds.mjs eval (<op> | --stream)");
    }
    if (op === "--stream") {
      return await evalStreamCli();
    }
    let text = "";
    process.stdin.setEncoding("utf8");
    for await (const chunk of process.stdin) {
      text += chunk;
    }
    const args = text.trim() ? JSON.parse(text) : {};
    writeLine(JSON.stringify(runEvalOp(op, args)));
    return 0;
  } catch (error) {
    console.error(`merge-holds eval: ${String(error?.message ?? error)}`);
    return 2;
  }
}
