import { appendFileSync } from "node:fs";
import process from "node:process";
import { pathToFileURL } from "node:url";

export interface LaneEntry {
  readonly result?: string;
  readonly outputs?: Readonly<Record<string, string | undefined>>;
}

export interface OrderedSkipsEvaluation {
  readonly results: string;
  readonly lines: readonly string[];
}

export interface EvaluateOrderedSkipsOptions {
  readonly eventName?: string | undefined;
}

const SKIP_LANE_RE = /^(test-[a-z]+|lint-shell|check-tests)$/u;

export function scopeRowForLane(lane: string): string | null {
  if (lane === "pr-audit-workflows") {
    return "workflows";
  }
  if (lane === "verify-test-scope") {
    return "selection";
  }
  if (lane === "check-hook-budget-windows") {
    return "hook_budget_windows";
  }
  if (SKIP_LANE_RE.test(lane)) {
    return lane.replace(/^(?:test|lint)-/u, "").replaceAll("-", "_");
  }
  return null;
}

export function isEventSanctionedSkip(lane: string, eventName: string): boolean {
  return eventName === "merge_group" && lane === "mark-lanes";
}

export function evaluateOrderedSkips(
  lanesJson: string,
  options: EvaluateOrderedSkipsOptions = {},
): OrderedSkipsEvaluation {
  let parsed: unknown;
  try {
    parsed = JSON.parse(lanesJson);
  } catch {
    throw new Error("no lane results could be read.");
  }
  if (parsed === null || typeof parsed !== "object" || Array.isArray(parsed)) {
    throw new Error("no lane results could be read.");
  }
  const map = parsed as Record<string, LaneEntry | undefined>;
  const entries = Object.entries(map);
  if (entries.length === 0) {
    throw new Error("no lane results could be read.");
  }

  const selectTests = map["select-tests"];
  const selectSucceeded = selectTests?.result === "success";
  const selectOutputs = selectTests?.outputs ?? {};

  const eventName = options.eventName ?? "";
  const checked: string[] = [];
  const lines: string[] = [];
  for (const [lane, entry] of entries) {
    const result = entry?.result ?? "";
    lines.push(`${lane}: ${result}`);
    const row = scopeRowForLane(lane);
    const scopeSanctioned =
      selectSucceeded && row !== null && selectOutputs[`run_${row}`] === "false";
    if (result === "skipped" && (scopeSanctioned || isEventSanctionedSkip(lane, eventName))) {
      checked.push("success");
    } else {
      checked.push(result);
    }
  }

  const results = checked.join(" ");
  if (results.trim().length === 0) {
    throw new Error("no lane results could be read.");
  }
  return { results, lines };
}

export function main(): number {
  const lanesJson = process.env.LANES ?? "";
  const githubOutput = process.env.GITHUB_OUTPUT ?? "";
  const eventName = process.env.GITHUB_EVENT_NAME ?? "";
  try {
    const { results, lines } = evaluateOrderedSkips(lanesJson, { eventName });
    for (const line of lines) {
      console.log(line);
    }
    console.log(`Results after the ordered-skip check: ${results}`);
    if (githubOutput) {
      appendFileSync(githubOutput, `results=${results}\n`);
    }
    return 0;
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error);
    console.log(`::error::${message}`);
    return 1;
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  process.exit(main());
}
