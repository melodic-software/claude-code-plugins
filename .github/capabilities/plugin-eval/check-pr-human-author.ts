import { spawnSync } from "node:child_process";
import path from "node:path";
import process from "node:process";
import { pathToFileURL } from "node:url";

import { readJsonFile } from "../plugin-eval-leg/shared.ts";

export interface PrHumanAuthorEnv {
  readonly GITHUB_REPOSITORY?: string | undefined;
  readonly PR?: string | undefined;
  readonly LIST?: string | undefined;
  readonly BASE_DIR?: string | undefined;
}

export interface PrHumanAuthorResult {
  readonly ok: boolean;
  readonly message?: string;
}

interface TrustedActorsDoc {
  readonly version?: unknown;
  readonly actors?: unknown;
}

const POSITIVE_INT_RE = /^[1-9][0-9]*$/u;

function defaultFetchAuthorId(repository: string, pr: string, baseDir: string): string {
  const apiBudgetPath = path.join(baseDir, ".github/actions/log-api-budget/api-budget.bash");
  const endpoint = `repos/${repository}/pulls/${pr}`;
  const proc = spawnSync(
    "bash",
    [
      "-c",
      '. "$1" && api_budget_wrap_gh github-token && gh api "$2" --jq .user.id',
      "bash",
      apiBudgetPath,
      endpoint,
    ],
    { encoding: "utf8" },
  );
  if (proc.status !== 0) return "";
  return (proc.stdout ?? "").trim();
}

function isListedHuman(doc: TrustedActorsDoc | null, numericId: number): boolean {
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

export function evaluatePrHumanAuthor(
  env: PrHumanAuthorEnv = process.env,
  fetchAuthorId: (repository: string, pr: string, baseDir: string) => string = defaultFetchAuthorId,
  readDoc: (filePath: string) => TrustedActorsDoc | null = (filePath) =>
    readJsonFile<TrustedActorsDoc>(filePath),
): PrHumanAuthorResult {
  const repository = env.GITHUB_REPOSITORY ?? "";
  const pr = env.PR ?? "";
  const baseDir = env.BASE_DIR || ".base";
  const authorRaw = fetchAuthorId(repository, pr, baseDir).trim();
  if (!POSITIVE_INT_RE.test(authorRaw)) {
    return {
      ok: false,
      message:
        "::notice::read-fault: the pull request's author could not be read, so the arms run on the API key alone",
    };
  }
  const doc = env.LIST ? readDoc(env.LIST) : null;
  if (!isListedHuman(doc, Number(authorRaw))) {
    return {
      ok: false,
      message:
        "::notice::bot-author: the subscription token runs only for a pull request a listed human wrote, so the arms run on the API key alone",
    };
  }
  return { ok: true };
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const result = evaluatePrHumanAuthor();
  if (!result.ok) {
    process.stdout.write(`${result.message}\n`);
    process.exitCode = 1;
  }
}
