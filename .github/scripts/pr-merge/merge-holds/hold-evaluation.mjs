import { liftersOf } from "./approval-lifters.mjs";
import { APPROVAL_LIFTS } from "./approving-reviews.mjs";
import { escapeAnnotation, isRepo } from "./github-syntax.mjs";
import { holds, pathHold, pathHoldKind } from "./hold-paths.mjs";
import { switchOn } from "./hold-switches.mjs";
import { linkHold } from "./issue-links.mjs";
import { pinHold, pinOffNote, withPinEdit } from "./pin-holds.mjs";
import { readJsonFile, readLines } from "./policy-files.mjs";
import { baselineNote, baselineOnly } from "./pull-request-authors.mjs";
import {
  evidenceHold,
  passRefusalOf,
  STALE,
  VERIFIER_TITLE,
  verdictHold,
} from "./verifier-verdicts.mjs";

function linkOf(file, body, repo) {
  const parsed = readJsonFile(file);
  if (!parsed || typeof parsed !== "object") {
    return "its issue link could not be checked against its verifier pass";
  }
  return linkHold(parsed.record, body, parsed.closing, repo);
}

const pullAuthor = (path) => readJsonFile(path)?.user ?? null;

function resolveUnverifiedReason(records, evidence, head, repo) {
  const unverified = verdictHold(records, repo);
  const refused = passRefusalOf(evidence, head);
  if (refused === STALE) {
    return `pr-verify's pass on this head is stale (${STALE}): its linked issue changed after pr-verify judged it`;
  }
  if (unverified && records.length === 0 && refused) {
    return `pr-verify's reader refuses this head's pass (${refused})`;
  }
  return unverified;
}

function recordVerifierPassOutcome({
  log,
  number,
  unverified,
  relinked,
  verifyLifters,
  lift,
  unlifted,
  verifier,
}) {
  if (!unverified && !relinked) {
    log(`#${number}: no verifier hold: pr-verify passed this head.`);
  } else if (!unverified && verifyLifters.length === 0) {
    unlifted(relinked);
    verifier.push(
      `${relinked}; pr-verify does not judge this head again, so push a new head for it to judge and re-enable auto-merge${lift}, then re-queue`,
    );
  } else if (verifyLifters.length) {
    log(
      `#${number}: no verifier hold: ${verifyLifters.join(", ")} approved this head, which lifts '${unverified}'.`,
    );
  } else {
    unlifted(unverified);
    verifier.push(
      `${unverified}; wait for pr-verify to pass it and re-enable auto-merge${lift}, then re-queue`,
    );
  }
}

function recordVerifierFailOutcome({
  log,
  number,
  evidence,
  head,
  verifyLifters,
  lift,
  unlifted,
  verifier,
}) {
  const failed = evidenceHold(evidence, head);
  if (!failed) {
    const { refusal } = evidence;
    log(
      `#${number}: no pr-verify FAIL hold: ${refusal ? `the reader refuses this head only on its pass (${refusal})` : "the reader allows this head"}.`,
    );
  } else if (verifyLifters.length) {
    log(
      `#${number}: no pr-verify FAIL hold: ${verifyLifters.join(", ")} approved this head, which lifts '${escapeAnnotation(failed)}'.`,
    );
  } else {
    unlifted(failed);
    verifier.push(
      `${failed}; push a new head for pr-verify to judge and re-enable auto-merge${lift}, then re-queue`,
    );
  }
}

export function evaluateVerifierHolds({
  log,
  number,
  head,
  body,
  repo,
  env,
  verdictsFile,
  linkFile,
  evidenceFile,
  files,
  verifyLifters,
  unlifted,
}) {
  const verifier = [];
  if (!verdictsFile) return verifier;
  if (
    baselineOnly(pullAuthor(env.BABYSIT_VERIFY_PULL), files, env.LANES_APP_ID, env.BASELINE_FILE)
  ) {
    log(`#${number}: no verifier hold: ${baselineNote(env.BASELINE_FILE)}.`);
    log(`#${number}: no pr-verify FAIL hold: ${baselineNote(env.BASELINE_FILE)}.`);
    return verifier;
  }
  const records = readLines(verdictsFile).map((line) => JSON.parse(line));
  const evidence = readJsonFile(evidenceFile);
  const unverified = resolveUnverifiedReason(records, evidence, head, env.GITHUB_REPOSITORY);
  const lift = switchOn(env.VERIFY_APPROVAL_LIFT) ? `, or ${APPROVAL_LIFTS}` : "";
  const relinked =
    unverified || verifyLifters.length
      ? null
      : linkFile
        ? linkOf(linkFile, body, repo)
        : "its issue link could not be checked against its verifier pass";
  recordVerifierPassOutcome({
    log,
    number,
    unverified,
    relinked,
    verifyLifters,
    lift,
    unlifted,
    verifier,
  });
  recordVerifierFailOutcome({
    log,
    number,
    evidence,
    head,
    verifyLifters,
    lift,
    unlifted,
    verifier,
  });
  return verifier;
}

export async function evaluatePinHold({
  log,
  github,
  items,
  head,
  approved,
  pinHolds,
  number,
  verdictsFile,
}) {
  const unpinned = verdictsFile ? pinHold(await withPinEdit(github, items), head) : null;
  if (unpinned === null) return null;
  if (approved.length) {
    log(
      `#${number}: no pin hold: ${approved.join(", ")} approved this head, which lifts '${escapeAnnotation(unpinned)}'.`,
    );
    return null;
  }
  if (!pinHolds) {
    log(pinOffNote(number, unpinned));
    return null;
  }
  return unpinned;
}

export async function evaluatePathHolds({
  log,
  github,
  repo,
  number,
  head,
  files,
  holdPaths,
  carryRefuses,
  approved,
  humans,
  decision,
  missing,
  pathHolds,
}) {
  const skipped = pathHolds ? null : pathHoldKind(files, holdPaths);
  if (skipped)
    log(
      `#${number}: path holds are off (merge.diff-check.path-holds), so nothing holds it for this: ${escapeAnnotation(skipped.reason)}.`,
    );
  const held = pathHold(files, holdPaths, pathHolds);
  const lifted =
    !approved.length && held && Array.isArray(holdPaths) && isRepo(repo)
      ? await liftersOf(github, repo, Number(number), head, { humans, holdPaths, carryRefuses })
      : { lifters: [] };
  const lifters = approved.length ? approved : lifted.lifters;
  const reasons = holds(files, holdPaths, { lifters, decision, pathHolds, missing });
  const how = approved.length
    ? "approved this head"
    : "approved an earlier head whose every change since is a base merge";
  if (held && lifters.length && Array.isArray(holdPaths)) {
    log(
      `#${number}: ${lifters.join(", ")} ${how}, which lifts its hold path (${escapeAnnotation(held)}).`,
    );
  }
  return reasons;
}

export function logHoldResults({ log, number, reasons, verifier, pinHeld }) {
  for (const reason of reasons) log(`::error::#${number}: ${escapeAnnotation(reason)}.`);
  if (pinHeld) log(`::error::#${number}: ${escapeAnnotation(pinHeld)}.`);
  for (const reason of verifier)
    log(`::error title=${VERIFIER_TITLE}::#${number}: ${escapeAnnotation(reason)}.`);
  if (!reasons.length) log(`#${number}: no member veto and no hold path.`);
}
