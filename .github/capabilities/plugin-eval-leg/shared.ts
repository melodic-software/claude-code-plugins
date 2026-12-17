import crypto from "node:crypto";
import fs from "node:fs";
import path from "node:path";
import process from "node:process";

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

export function formatGithubOutput(
  entries: Readonly<Record<string, string>>,
): string {
  const lines: string[] = [];
  for (const [key, value] of Object.entries(entries)) {
    if (value.includes("\n") || value.includes("\r")) {
      const delimiter = `EOF_${crypto.randomBytes(8).toString("hex")}`;
      lines.push(`${key}<<${delimiter}\n${value}\n${delimiter}`);
    } else {
      lines.push(`${key}=${value}`);
    }
  }
  return `${lines.join("\n")}\n`;
}

export function writeGithubOutputs(
  entries: Readonly<Record<string, string>>,
  githubOutputPath: string | undefined = process.env.GITHUB_OUTPUT,
): string {
  const payload = formatGithubOutput(entries);
  if (githubOutputPath) {
    fs.appendFileSync(githubOutputPath, payload, "utf8");
  } else {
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
