import process from "node:process";
import { pathToFileURL } from "node:url";

import { appendGithubKeyValues } from "./github-io.ts";

const TRANSIENT_CLASSES = new Set([
  "rate-limit",
  "overloaded",
  "credit-stop",
  "auth",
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

function selectActiveLeg(legs: readonly LegSnapshot[]): LegSnapshot {
  return legs.find((leg) => leg.ran) ?? legs[legs.length - 1];
}

function selectLaneClass(legs: readonly LegSnapshot[]): string {
  for (const leg of legs) {
    if (leg.ran && leg.laneClass) return leg.laneClass;
  }
  return legs[legs.length - 1].laneClass;
}

export function resolveApplyOutcome(
  env: Readonly<Record<string, string | undefined>>,
): ApplyOutcome {
  const legs = [readLeg(env, "FB"), readLeg(env, "SUB"), readLeg(env, "KEY")];
  const anyRan = legs.some((leg) => leg.ran);
  const stagedManifest = selectActiveLeg(legs).manifest;
  const laneClass = selectLaneClass(legs);
  const pipeIdx = stagedManifest.indexOf("|");
  const stagedArtifact =
    pipeIdx >= 0 ? stagedManifest.slice(0, pipeIdx) : stagedManifest;

  return {
    anyRan,
    stagedManifest,
    stagedArtifact,
    laneClass,
    recordFailure: anyRan && !TRANSIENT_CLASSES.has(laneClass),
    failureSuffix: laneClass === "max-turns" ? "-max-turns" : "",
  };
}

export function main(
  env: Readonly<Record<string, string | undefined>> = process.env,
): number {
  const outcome = resolveApplyOutcome(env);
  appendGithubKeyValues(env.GITHUB_OUTPUT, {
    "any-ran": outcome.anyRan ? "true" : "false",
    "staged-manifest": outcome.stagedManifest,
    "staged-artifact": outcome.stagedArtifact,
    "lane-class": outcome.laneClass,
    "record-failure": outcome.recordFailure ? "true" : "false",
    "failure-suffix": outcome.failureSuffix,
  });
  return 0;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  process.exitCode = main();
}
