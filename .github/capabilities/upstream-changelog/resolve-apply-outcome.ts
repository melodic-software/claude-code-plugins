import process from "node:process";
import { pathToFileURL } from "node:url";

import { setOutputs } from "../../scripts/lib/step-runtime.mjs";

const TRANSIENT_CLASSES = new Set([
  "rate-limit",
  "overloaded",
  "credit-stop",
  "auth",
  "install-failed",
]);

export interface ApplyOutcome {
  readonly anyRan: boolean;
  readonly stagedManifest: string;
  readonly stagedArtifact: string;
  readonly laneClass: string;
  readonly recordFailure: boolean;
  readonly failureSuffix: string;
}

interface LegSnapshot {
  readonly ran: boolean;
  readonly manifest: string;
  readonly laneClass: string;
}

function readLeg(
  env: Readonly<Record<string, string | undefined>>,
  prefix: "KEY" | "SUB" | "FB",
): LegSnapshot {
  return {
    ran: (env[`${prefix}_RESULT`] ?? "skipped") !== "skipped",
    manifest: env[`${prefix}_MANIFEST`] ?? "",
    laneClass: env[`${prefix}_CLASS`] ?? "",
  };
}

export function resolveApplyOutcome(
  env: Readonly<Record<string, string | undefined>>,
): ApplyOutcome {
  const keyLeg = readLeg(env, "KEY");
  const legs = [readLeg(env, "FB"), readLeg(env, "SUB"), keyLeg];
  const anyRan = legs.some((leg) => leg.ran);
  const stagedManifest = (legs.find((leg) => leg.ran) ?? keyLeg).manifest;
  const laneClass = (legs.find((leg) => leg.ran && leg.laneClass !== "") ?? keyLeg).laneClass;
  const pipeIdx = stagedManifest.indexOf("|");
  const stagedArtifact = pipeIdx >= 0 ? stagedManifest.slice(0, pipeIdx) : stagedManifest;

  return {
    anyRan,
    stagedManifest,
    stagedArtifact,
    laneClass,
    recordFailure: anyRan && !TRANSIENT_CLASSES.has(laneClass),
    failureSuffix: laneClass === "max-turns" ? "-max-turns" : "",
  };
}

export function main(env: Readonly<Record<string, string | undefined>> = process.env): number {
  const outcome = resolveApplyOutcome(env);
  setOutputs(
    {
      "any-ran": outcome.anyRan ? "true" : "false",
      "staged-manifest": outcome.stagedManifest,
      "staged-artifact": outcome.stagedArtifact,
      "lane-class": outcome.laneClass,
      "record-failure": outcome.recordFailure ? "true" : "false",
      "failure-suffix": outcome.failureSuffix,
    },
    env.GITHUB_OUTPUT,
    { singleLine: true },
  );
  return 0;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  process.exitCode = main();
}
