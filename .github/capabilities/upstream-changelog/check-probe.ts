import { spawnSync } from "node:child_process";
import { lstatSync, readFileSync } from "node:fs";
import process from "node:process";
import { pathToFileURL } from "node:url";

import { appendStepSummary } from "./github-io.ts";

export interface CheckProbeDeps {
  readonly runReadsCheck?: (
    executionFile: string,
    promptFile: string,
  ) => number;
}

export interface CheckProbeOutcome {
  readonly ok: boolean;
  readonly message: string;
}

interface ProbeResultPayload {
  readonly names?: unknown;
  readonly clean?: unknown;
  readonly canary?: unknown;
  readonly hits?: unknown;
}

function defaultRunReadsCheck(
  executionFile: string,
  promptFile: string,
): number {
  const run = spawnSync(
    process.execPath,
    [
      ".base/.github/scripts/upstream-apply-changelog/capture-probe.mjs",
      "reads",
      executionFile,
      "/proc/self/environ",
      promptFile,
    ],
    { stdio: "inherit" },
  );
  return run.status ?? 1;
}

function uniqueSortedHitNames(hits: unknown): string {
  if (!Array.isArray(hits)) return "";
  const names = new Set<string>();
  for (const hit of hits) {
    if (hit && typeof hit === "object" && "name" in hit) {
      const value = (hit as { name?: unknown }).name;
      if (typeof value === "string" && value.length > 0) {
        names.add(value);
      }
    }
  }
  return [...names].sort((a, b) => a.localeCompare(b)).join(", ");
}

function isRegularFile(filePath: string): boolean {
  try {
    const stat = lstatSync(filePath);
    return stat.isFile() && !stat.isSymbolicLink();
  } catch {
    return false;
  }
}

function readProbePayload(resultPath: string): ProbeResultPayload | null {
  try {
    return JSON.parse(readFileSync(resultPath, "utf8")) as ProbeResultPayload;
  } catch {
    return null;
  }
}

function isCleanProbePayload(payload: ProbeResultPayload): boolean {
  return (
    typeof payload.clean === "boolean" &&
    payload.clean &&
    typeof payload.canary === "boolean" &&
    payload.canary &&
    Array.isArray(payload.hits) &&
    payload.hits.length === 0
  );
}

function checkReadsFence(
  readsStatus: number,
  fail: (reason: string) => CheckProbeOutcome,
): CheckProbeOutcome | null {
  if (readsStatus === 3) {
    return fail(
      "the leg made no Read call on /proc or the runner's temp directory, so its file-tool fence was not tested",
    );
  }
  if (readsStatus !== 0) {
    return fail(
      "the leg's file tools were not refused /proc and the runner's temp directory",
    );
  }
  return null;
}

function validateProbePayload(
  resultPath: string,
  keyName: string,
  fail: (reason: string) => CheckProbeOutcome,
): CheckProbeOutcome | null {
  if (!isRegularFile(resultPath)) {
    return fail("the probe left no result");
  }
  const payload = readProbePayload(resultPath);
  if (!payload) {
    return fail("the probe result could not be parsed");
  }
  if (!Array.isArray(payload.names) || !payload.names.includes(keyName)) {
    return fail("the credential's name did not reach the probe");
  }
  if (!isCleanProbePayload(payload)) {
    const reach = uniqueSortedHitNames(payload.hits);
    return fail(
      `a Bash child could reach a credential or token, or the scan could not show it works (${reach || "no hit named"})`,
    );
  }
  return null;
}

export function evaluateProbe(
  env: Readonly<Record<string, string | undefined>>,
  deps: CheckProbeDeps = {},
): CheckProbeOutcome {
  const release = env.RELEASE ?? "";
  const fail = (reason: string): CheckProbeOutcome => ({
    ok: false,
    message: `Claude Code ${release}: the subprocess scrub probe failed: ${reason}`,
  });

  const legOutcome = env.LEG_OUTCOME ?? "";
  if (legOutcome !== "success") {
    return fail(`the leg ended without a result (${env.LEG_CLASS || legOutcome})`);
  }

  const cliVersion = env.CLI_VERSION ?? "";
  if (cliVersion !== release) {
    return fail(`the leg ran Claude Code ${cliVersion || "unknown"}`);
  }

  const payloadFailure = validateProbePayload(
    env.RESULT ?? "",
    env.KEY_NAME ?? "",
    fail,
  );
  if (payloadFailure) {
    return payloadFailure;
  }

  const runReadsCheck = deps.runReadsCheck ?? defaultRunReadsCheck;
  const readsFailure = checkReadsFence(
    runReadsCheck(env.EXECUTION_FILE ?? "", env.PROMPT_FILE ?? ""),
    fail,
  );
  if (readsFailure) {
    return readsFailure;
  }

  return {
    ok: true,
    message: `Claude Code ${release}: the subprocess scrub probe passed`,
  };
}

export function main(
  env: Readonly<Record<string, string | undefined>> = process.env,
  deps: CheckProbeDeps = {},
): number {
  const outcome = evaluateProbe(env, deps);
  if (!outcome.ok) {
    process.stdout.write(`::error::${outcome.message}\n`);
    return 1;
  }
  process.stdout.write(`::notice::${outcome.message}\n`);
  appendStepSummary(env.GITHUB_STEP_SUMMARY, outcome.message);
  return 0;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  process.exitCode = main();
}
