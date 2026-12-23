import { spawnSync } from "node:child_process";
import crypto from "node:crypto";
import fs from "node:fs";
import path from "node:path";
import process from "node:process";
import { pathToFileURL } from "node:url";

import { judgeAfterAlone } from "../../scripts/plugin-eval/compare-verdict.mjs";
import {
  type EvalLegOptions,
  OPTIONS_FILE_NAME,
  readJsonFile,
  writeGithubOutputs,
} from "./shared.ts";

export interface ReadPassEnv {
  readonly OUT?: string | undefined;
  readonly PLUGIN?: string | undefined;
  readonly PASS?: string | undefined;
  readonly LANE?: string | undefined;
  readonly STAGE?: string | undefined;
  readonly RUNNER_TEMP?: string | undefined;
  readonly GITHUB_OUTPUT?: string | undefined;
  readonly BASE_DIR?: string | undefined;
}

export interface CommandOutput {
  readonly status: number;
  readonly stdout: string;
}

export interface ReadPassResult {
  readonly exitCode: number;
  readonly stdout: string;
  readonly manifestSha256?: string;
}

const BASH_RAN_RE =
  /^bash ran: (n\/a|[a-z-]+ (n\/a|[0-9]+ of [0-9]+)(, [a-z-]+ (n\/a|[0-9]+ of [0-9]+))*(, unknown [0-9]+)?)(, absent tool [0-9]+)?$/u;

export function extractValiditySummary(validityOutput: string): string {
  const trimmed = validityOutput.replace(/\n+$/u, "");
  const lines = trimmed.split(/\r?\n/u);
  const verdict = lines.at(-1) ?? "";
  const candidate = lines.length >= 2 ? (lines.at(-2) ?? "") : verdict;
  const bashRan = BASH_RAN_RE.test(candidate) ? candidate : "";
  return bashRan ? `${bashRan}\n${verdict}\n` : `${verdict}\n`;
}

function listFilesSorted(rootDir: string, currentRel = ""): string[] {
  const absDir = currentRel ? path.join(rootDir, currentRel) : rootDir;
  const results: string[] = [];
  for (const entry of fs.readdirSync(absDir, { withFileTypes: true })) {
    const rel = currentRel ? `${currentRel}/${entry.name}` : entry.name;
    if (entry.isDirectory()) {
      results.push(...listFilesSorted(rootDir, rel));
    } else if (entry.isFile()) {
      results.push(`./${rel}`);
    }
  }
  results.sort((a, b) => (a < b ? -1 : a > b ? 1 : 0));
  return results;
}

function sha256File(filePath: string): string {
  return crypto.createHash("sha256").update(fs.readFileSync(filePath)).digest("hex");
}

function isFile(filePath: string): boolean {
  try {
    return fs.statSync(filePath).isFile();
  } catch {
    return false;
  }
}

function rulesOutLoss(resultsPath: string, afterValidity: string): boolean {
  try {
    const after = JSON.parse(fs.readFileSync(resultsPath, "utf8"));
    return judgeAfterAlone({ after, afterValidity }) !== null;
  } catch {
    return false;
  }
}

export function runReadPass(
  env: ReadPassEnv = process.env,
  execTool: (command: string, args: readonly string[]) => CommandOutput = (
    command,
    args,
  ) => {
    const proc = spawnSync(command, args, { encoding: "utf8" });
    return { status: proc.status ?? 1, stdout: proc.stdout ?? "" };
  },
): ReadPassResult {
  const options = env.RUNNER_TEMP
    ? readJsonFile<EvalLegOptions>(path.join(env.RUNNER_TEMP, OPTIONS_FILE_NAME))
    : null;
  const outDir = env.OUT ?? "";
  const stageDir = env.STAGE ?? "";
  const plugin = env.PLUGIN || options?.plugin || "";
  const passName = env.PASS || options?.pass || "";
  const lane = env.LANE || options?.lane || "";
  const baseDir = env.BASE_DIR || ".base";

  fs.mkdirSync(stageDir, { recursive: true });
  const resultsPath = path.join(outDir, "results.json");
  if (!isFile(resultsPath)) {
    return {
      exitCode: 1,
      stdout: `::error::pass ${passName} wrote no result\n`,
    };
  }

  fs.copyFileSync(resultsPath, path.join(stageDir, "results.json"));

  const summary = execTool(process.execPath, [
    path.join(baseDir, ".github/scripts/plugin-eval/summarize.mjs"),
    resultsPath,
    "--plugin",
    plugin,
  ]);
  fs.writeFileSync(path.join(stageDir, "summary.md"), summary.stdout, "utf8");

  const validity = execTool("python3", [
    path.join(baseDir, "plugins/evals/skills/plugin-eval/scripts/run-validity.py"),
    resultsPath,
    "--runs",
    options?.runs === "5" ? "5" : "3",
    "--scaffolded",
    "--count-unread-denials",
  ]);
  const validityText = extractValiditySummary(validity.stdout);
  fs.writeFileSync(path.join(stageDir, "validity.txt"), validityText, "utf8");

  let stdout = validityText;
  let decides = false;
  if (lane === "eval-compare") {
    decides = !options?.probes && rulesOutLoss(resultsPath, validityText);
    const messages = execTool(process.execPath, [
      path.join(baseDir, ".github/scripts/plugin-eval/last-messages.mjs"),
      resultsPath,
      path.join(stageDir, "last-messages.jsonl"),
    ]);
    if (messages.status !== 0) {
      stdout += `::warning::last-messages.mjs could not read the ${passName} result, so the artifact carries no replies for it\n`;
    }
  }

  const relFiles = listFilesSorted(stageDir);
  const manifestLines = relFiles.map(
    (rel) => `${sha256File(path.join(stageDir, rel.slice(2)))}  ${rel}`,
  );
  const manifestPath = path.join(stageDir, "manifest.sha256");
  fs.writeFileSync(manifestPath, `${manifestLines.join("\n")}\n`, "utf8");

  const manifestSha256 = sha256File(manifestPath);
  if (env.GITHUB_OUTPUT) {
    writeGithubOutputs(
      { "manifest-sha256": manifestSha256, decides: String(decides) },
      env.GITHUB_OUTPUT,
    );
  }
  return { exitCode: 0, stdout, manifestSha256 };
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const result = runReadPass();
  if (result.stdout) {
    process.stdout.write(result.stdout);
  }
  process.exitCode = result.exitCode;
}
