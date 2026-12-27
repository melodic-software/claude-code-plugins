import { readFileSync } from "node:fs";
import process from "node:process";

import { fromRest, humansOf, pathLifters } from "./approving-reviews.mjs";
import { costDecision } from "./cost-decision.mjs";
import { evalCli } from "./eval-protocol.mjs";
import { escapeAnnotation, isRepo, isSha } from "./github-syntax.mjs";
import { fetchGitHub } from "./github-transport.mjs";
import {
  evaluatePathHolds,
  evaluatePinHold,
  evaluateVerifierHolds,
  logHoldResults,
} from "./hold-evaluation.mjs";
import { changeOf, costHold, holdPathsOf } from "./hold-paths.mjs";
import { readHoldSwitches, switchOn } from "./hold-switches.mjs";
import { writeLine } from "./line-output.mjs";
import { readCarryRefuses, readLines } from "./policy-files.mjs";
import { verifyState } from "./verifier-verdicts.mjs";

export function switchesCli([configFile] = []) {
  if (!configFile) {
    console.error("usage: merge-holds.mjs switches <pr-pipeline-json-file>");
    return 2;
  }
  writeLine(JSON.stringify(readHoldSwitches(configFile)));
  return 0;
}

function actorsOf(file) {
  const actors = JSON.parse(readFileSync(file, "utf8"))?.actors;
  if (!Array.isArray(actors)) {
    throw new Error("the trusted-actor list has no actors");
  }
  return actors;
}

export function liftersCli([reviewsFile, actorsFile, head] = []) {
  try {
    if (!reviewsFile || !actorsFile || !isSha(head)) {
      throw new Error(
        "usage: merge-holds.mjs lifters <reviews-file> <trusted-actors-file> <head-sha>",
      );
    }
    writeLine(
      pathLifters(
        readLines(reviewsFile).map((line) => fromRest(JSON.parse(line))),
        humansOf(actorsOf(actorsFile)),
        head,
      ).join(", "),
    );
    return 0;
  } catch (error) {
    console.error(`merge-holds lifters: ${String(error?.message ?? error)}`);
    return 2;
  }
}

export function verifyStateCli([number, statusFile] = []) {
  try {
    if (!/^[1-9][0-9]{0,9}$/.test(String(number)) || !statusFile) {
      throw new Error(
        "usage: merge-holds.mjs verify-state <pull-request-number> <combined-status-file>",
      );
    }
    writeLine(verifyState(JSON.parse(readFileSync(statusFile, "utf8")), number));
    return 0;
  } catch (error) {
    console.error(`merge-holds verify-state: ${String(error?.message ?? error)}`);
    return 2;
  }
}

function parseMainArgs(argv) {
  const [
    number,
    bodyFile,
    discussionFile,
    filesFile,
    deniedFile,
    actorsFile,
    head,
    verdictsFile,
    linkFile,
    evidenceFile,
  ] = argv;
  if (
    !/^[1-9][0-9]*$/.test(String(number)) ||
    !bodyFile ||
    !discussionFile ||
    !filesFile ||
    !deniedFile ||
    !actorsFile ||
    !isSha(head)
  ) {
    throw new Error(
      "usage: merge-holds.mjs <number> <body-file> <discussion-file> <files-file> <denied-paths-file> <trusted-actors-file> <head-sha> [<verdicts-file> <link-file> [<evidence-file>]]",
    );
  }
  return {
    number,
    bodyFile,
    discussionFile,
    filesFile,
    deniedFile,
    actorsFile,
    head,
    verdictsFile,
    linkFile,
    evidenceFile,
  };
}

function dispatchSubcommand(argv) {
  if (argv[0] === "lifters") return liftersCli(argv.slice(1));
  if (argv[0] === "verify-state") return verifyStateCli(argv.slice(1));
  if (argv[0] === "switches") return switchesCli(argv.slice(1));
  if (argv[0] === "eval") return evalCli(argv.slice(1));
  return undefined;
}

export async function main(
  argv = process.argv.slice(2),
  { env = process.env, github = fetchGitHub(env), log = writeLine } = {},
) {
  const sub = dispatchSubcommand(argv);
  if (sub !== undefined) return sub;
  try {
    const {
      number,
      bodyFile,
      discussionFile,
      filesFile,
      deniedFile,
      actorsFile,
      head,
      verdictsFile,
      linkFile,
      evidenceFile,
    } = parseMainArgs(argv);
    const items = readLines(discussionFile).map((line) => fromRest(JSON.parse(line)));
    const changes = readLines(filesFile).map((line) => changeOf(JSON.parse(line)));
    const files = changes.flatMap(({ path, previous }) => [
      path,
      ...(previous === null ? [] : [previous]),
    ]);
    const holdPaths = holdPathsOf(JSON.parse(readFileSync(deniedFile, "utf8")));
    const humans = humansOf(actorsOf(actorsFile));
    const approved = pathLifters(items, humans, head);
    const body = readFileSync(bodyFile, "utf8");
    const repo = String(env.GITHUB_REPOSITORY);
    const missing = [];
    const decision =
      costHold(files, null) && isRepo(repo)
        ? await costDecision(github, repo, Number(number), body, {
            humans,
            head,
            actions: github,
            missing,
          })
        : null;
    if (decision)
      log(`#${number}: ${decision} records the owner's cost decision, which lifts its cost hold.`);
    const pathHolds = switchOn(env.PATH_HOLDS);
    const pinHolds = switchOn(env.PIN_HOLDS);
    const verifyLifters = switchOn(env.VERIFY_APPROVAL_LIFT) ? approved : [];
    const unlifted = (reason) => {
      if (approved.length && !verifyLifters.length) {
        log(
          `#${number}: approval lifts are off (merge.verify-approval-lift), so ${approved.join(", ")}'s approval of this head lifts nothing: ${escapeAnnotation(reason)}.`,
        );
      }
    };
    const reasons = await evaluatePathHolds({
      log,
      github,
      repo,
      number,
      head,
      files,
      holdPaths,
      carryRefuses: readCarryRefuses(env),
      approved,
      humans,
      decision,
      missing,
      pathHolds,
    });
    const verifier = evaluateVerifierHolds({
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
    });
    const pinHeld = await evaluatePinHold({
      log,
      github,
      items,
      head,
      approved,
      pinHolds,
      number,
      verdictsFile,
    });
    logHoldResults({ log, number, reasons, verifier, pinHeld });
    return reasons.length || verifier.length || pinHeld ? 1 : 0;
  } catch (error) {
    log(`::error::merge-holds: ${String(error?.message ?? error).replaceAll(/[\r\n%]/g, " ")}`);
    return 2;
  }
}
