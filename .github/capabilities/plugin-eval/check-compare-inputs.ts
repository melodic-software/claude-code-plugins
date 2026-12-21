import crypto from "node:crypto";
import process from "node:process";
import { pathToFileURL } from "node:url";

import { writeGithubOutputs } from "../plugin-eval-leg/shared.ts";

export interface CompareInputsEnv {
  readonly PR?: string | undefined;
  readonly HEAD_SHA?: string | undefined;
  readonly TARGET?: string | undefined;
  readonly COST_CAP?: string | undefined;
  readonly MAX_COST_USD?: string | undefined;
  readonly CASE?: string | undefined;
  readonly CASES?: string | undefined;
  readonly TAGS?: string | undefined;
  readonly PROBES?: string | undefined;
  readonly GITHUB_OUTPUT?: string | undefined;
}

export interface CompareInputsResult {
  readonly ok: boolean;
  readonly message?: string;
  readonly plugin?: string;
  readonly costCapUsd?: string;
  readonly concurrencyGroup?: string;
}

const PR_NUMBER_RE = /^[1-9][0-9]{0,9}$/u;
const SHA40_RE = /^[0-9a-f]{40}$/u;
const TARGET_DIR_RE = /^plugins\/[A-Za-z0-9][A-Za-z0-9._-]*$/u;
const POSITIVE_INT_RE = /^[1-9][0-9]*$/u;

function splitWhitespace(raw: string): readonly string[] {
  const trimmed = raw.trim();
  if (!trimmed) return [];
  return trimmed.split(/\s+/u);
}

function validateSelection(
  caseGlob: string,
  casesRaw: string,
  tagsRaw: string,
  probesRaw: string,
): string | null {
  const tags = splitWhitespace(tagsRaw);
  const cases = splitWhitespace(casesRaw);
  if (!caseGlob && cases.length === 0 && tags.length === 0) {
    return "::error::compare mode runs the registered cases: set case, cases or tag, so the whole suite never runs twice";
  }
  const strippedCase = caseGlob.replace(/[*?\s]/gu, "");
  if (probesRaw === "true" && !strippedCase && cases.length === 0 && tags.length === 0) {
    return "::error::a probes compare needs cases, tag, or a case that is more than wildcards; nothing ran";
  }
  if (caseGlob && cases.length > 0) {
    return "::error::case and cases cannot both be set";
  }
  const allValues = [...tags, ...cases, caseGlob];
  if (allValues.some((value) => value.startsWith("-"))) {
    return "::error::a case, cases name or tag must not start with -";
  }
  return null;
}

function resolveCostCap(env: CompareInputsEnv): string | null {
  const explicitCostCap = (env.COST_CAP ?? "").trim();
  const candidate = explicitCostCap !== "" ? explicitCostCap : (env.MAX_COST_USD ?? "").trim();
  if (!POSITIVE_INT_RE.test(candidate) || Number(candidate) > 12) {
    return null;
  }
  return candidate;
}

export function validateCompareInputs(env: CompareInputsEnv): CompareInputsResult {
  const pr = env.PR ?? "";
  if (!PR_NUMBER_RE.test(pr)) {
    return { ok: false, message: "::error::pr must be a pull request number" };
  }
  const headSha = env.HEAD_SHA ?? "";
  if (!SHA40_RE.test(headSha)) {
    return { ok: false, message: "::error::head-sha must be a full 40-character SHA" };
  }
  const rawTarget = env.TARGET ?? "";
  const target = rawTarget.endsWith("/") ? rawTarget.slice(0, -1) : rawTarget;
  if (!TARGET_DIR_RE.test(target)) {
    return { ok: false, message: "::error::target must be a plugin directory, plugins/<name>" };
  }
  const costCap = resolveCostCap(env);
  if (costCap === null) {
    return {
      ok: false,
      message:
        "::error::cost-cap-usd or max-cost-usd is required in compare mode, a whole number of US dollars from 1 to 12; nothing ran",
    };
  }
  const caseGlob = env.CASE ?? "";
  const casesRaw = env.CASES ?? "";
  const tagsRaw = env.TAGS ?? "";
  const probesRaw = env.PROBES ?? "";
  const selectionError = validateSelection(caseGlob, casesRaw, tagsRaw, probesRaw);
  if (selectionError) {
    return { ok: false, message: selectionError };
  }
  const digest = crypto
    .createHash("sha256")
    .update(`${target}\0${caseGlob}\0${casesRaw}\0${tagsRaw}\0${probesRaw}\0`, "utf8")
    .digest("hex");
  return {
    ok: true,
    plugin: target.slice("plugins/".length),
    costCapUsd: costCap,
    concurrencyGroup: `eval-compare-${pr}-${digest}`,
  };
}

export function runCheckCompareInputs(env: CompareInputsEnv = process.env): CompareInputsResult {
  const result = validateCompareInputs(env);
  if (result.ok && result.plugin && result.costCapUsd && result.concurrencyGroup && env.GITHUB_OUTPUT) {
    writeGithubOutputs(
      {
        plugin: result.plugin,
        "cost-cap-usd": result.costCapUsd,
        "concurrency-group": result.concurrencyGroup,
      },
      env.GITHUB_OUTPUT,
    );
  }
  return result;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const result = runCheckCompareInputs();
  if (!result.ok) {
    process.stdout.write(`${result.message}\n`);
    process.exitCode = 1;
  }
}
