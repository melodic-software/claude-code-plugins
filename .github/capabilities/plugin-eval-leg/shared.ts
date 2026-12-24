import fs from "node:fs";
import path from "node:path";
import process from "node:process";

import { setOutputs } from "../../scripts/lib/step-runtime.mjs";

export interface EvalLegOptions {
  readonly mode: string;
  readonly leg: string;
  readonly jobId: string;
  readonly lane: string;
  readonly laneBlock: string;
  readonly eventName: string;
  readonly prBaseSha: string;
  readonly prHeadSha: string;
  readonly creditNextLeg: string;
  readonly creditNextReason: string;
  readonly creditMarker: string;
  readonly prevReason: string;
  readonly allowSubscription: boolean;
  readonly target: string;
  readonly plugin: string;
  readonly pass: string;
  readonly caseGlob: string;
  readonly cases: string;
  readonly tags: string;
  readonly runs: string;
  readonly maxCostUsd: string;
  readonly deterministicOnly: boolean;
  readonly allowTools: string;
  readonly allowRealServers: boolean;
  readonly debugErrors: boolean;
  readonly debugCommands: boolean;
  readonly envScrub: boolean;
  readonly model: string;
  readonly effort: string;
  readonly judgeModel: string;
  readonly calibrate: boolean;
  readonly advisory: boolean;
  readonly ablation: string;
  readonly probes: boolean;
  readonly editArtifactId: string;
  readonly editSha256: string;
}

export interface EvalLegVerdict {
  readonly handoff: boolean;
  readonly handoffReason: string;
  readonly laneClass: string;
  readonly outcome: string;
  readonly suites: string;
}

export const OPTIONS_FILE_NAME = "eval-leg-options.json";
export const VERDICT_FILE_NAME = "eval-leg-verdict.json";

export function writeGithubOutputs(
  entries: Readonly<Record<string, string | boolean>>,
  githubOutputPath: string | undefined = process.env.GITHUB_OUTPUT,
): string {
  const payload = setOutputs(entries, githubOutputPath);
  if (!githubOutputPath && payload) {
    process.stdout.write(payload);
  }
  return payload;
}

export function readJsonFile<T>(filePath: string): T | null {
  try {
    const raw = fs.readFileSync(filePath, "utf8");
    const parsed: unknown = JSON.parse(raw);
    if (parsed && typeof parsed === "object" && !Array.isArray(parsed)) {
      return parsed as T;
    }
    return null;
  } catch {
    return null;
  }
}

export function readLegOptions(runnerTemp: string | undefined): EvalLegOptions | null {
  return runnerTemp
    ? readJsonFile<EvalLegOptions>(path.join(runnerTemp, OPTIONS_FILE_NAME))
    : null;
}

export interface TrustedActorsDoc {
  readonly version?: unknown;
  readonly actors?: unknown;
}

export function isListedHuman(doc: TrustedActorsDoc | null, numericId: number): boolean {
  if (doc?.version !== 1 || !Array.isArray(doc.actors)) {
    return false;
  }
  return doc.actors.some(
    (entry: unknown) =>
      Boolean(entry) &&
      typeof entry === "object" &&
      (entry as { id?: unknown; kind?: unknown }).id === numericId &&
      (entry as { id?: unknown; kind?: unknown }).kind === "human",
  );
}

export function writeJsonFile(filePath: string, value: unknown): void {
  fs.mkdirSync(path.dirname(filePath), { recursive: true });
  fs.writeFileSync(filePath, `${JSON.stringify(value, null, 2)}\n`, "utf8");
}

export function splitWhitespaceTokens(raw: string | undefined): readonly string[] {
  const trimmed = (raw ?? "").trim();
  if (!trimmed) return [];
  return trimmed.split(/\s+/u);
}

export function hasEffectiveCaseFilter(params: {
  readonly caseGlob?: string | undefined;
  readonly cases?: string | undefined;
  readonly tags?: string | undefined;
}): boolean {
  const strippedCase = (params.caseGlob ?? "").replace(/[*?\s]/gu, "");
  const caseTokens = splitWhitespaceTokens(params.cases);
  const tagTokens = splitWhitespaceTokens(params.tags);
  return strippedCase.length > 0 || caseTokens.length > 0 || tagTokens.length > 0;
}

export function parseBoolFlag(value: unknown, fallback: boolean): boolean {
  if (typeof value === "boolean") {
    return value;
  }
  if (typeof value === "string") {
    const normalized = value.trim().toLowerCase();
    if (normalized === "true") return true;
    if (normalized === "false") return false;
  }
  return fallback;
}
