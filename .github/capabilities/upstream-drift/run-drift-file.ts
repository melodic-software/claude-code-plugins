import fs from "node:fs";
import path from "node:path";
import process from "node:process";
import { pathToFileURL } from "node:url";

import { appendSummary, runScript } from "../../scripts/lib/step-runtime.mjs";
import { driftDirectory } from "./run-drift-report.ts";

export type DriftOutputMode = "digest" | "issue";

export const DEFAULT_DRIFT_OUTPUT_MODE: DriftOutputMode = "digest";

export interface DriftFileEnv {
  readonly RUNNER_TEMP?: string | undefined;
  readonly DRIFT_OUTPUT_MODE?: string | undefined;
  readonly GITHUB_STEP_SUMMARY?: string | undefined;
}

export interface DriftRow {
  readonly repo: string;
  readonly status: string;
  readonly path: string;
}

export function parseDriftOutputMode(raw: string | undefined): DriftOutputMode {
  const normalized = (raw ?? "").trim();
  if (!normalized) {
    return DEFAULT_DRIFT_OUTPUT_MODE;
  }
  if (normalized === "digest" || normalized === "issue") {
    return normalized;
  }
  throw new Error(
    `Invalid DRIFT_OUTPUT_MODE '${normalized}' (expected 'digest' or 'issue')`,
  );
}

const VENDORED_LINE_RE =
  /^page repo=([A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+) pin=unknown head=unknown status=(untracked|clean|drift) path=(.+)$/u;

export function parseVendoredReport(content: string): readonly DriftRow[] {
  const rows: DriftRow[] = [];
  for (const [index, rawLine] of content.split(/\r?\n/u).entries()) {
    if (rawLine.length === 0) {
      continue;
    }
    const match = VENDORED_LINE_RE.exec(rawLine);
    if (!match) {
      throw new Error(
        `Malformed vendored drift report line ${index + 1}: ${rawLine}`,
      );
    }
    const [, repo, status, scriptPath] = match;
    if (!repo || !status || !scriptPath) {
      throw new Error(
        `Malformed vendored drift report line ${index + 1}: ${rawLine}`,
      );
    }
    rows.push({ repo, status, path: scriptPath });
  }
  if (rows.length === 0) {
    throw new Error("Vendored drift report contains no rows");
  }
  return rows;
}

function escapeTableCell(value: string): string {
  return value.replaceAll("|", "\\|").replaceAll("`", "\\`");
}

export function formatDriftDigest(rows: readonly DriftRow[]): {
  readonly markdown: string;
  readonly payload: {
    readonly outputMode: "digest";
    readonly counts: {
      readonly drift: number;
      readonly untracked: number;
      readonly clean: number;
    };
    readonly items: readonly DriftRow[];
  };
} {
  const counts = {
    drift: rows.filter((row) => row.status === "drift").length,
    untracked: rows.filter((row) => row.status === "untracked").length,
    clean: rows.filter((row) => row.status === "clean").length,
  };
  const payload = {
    outputMode: "digest" as const,
    counts,
    items: rows,
  };
  const lines = [
    "### Upstream drift async digest",
    "",
    `Mode: \`digest\` (no persistent GitHub issues opened). Drift: **${counts.drift}**, unverifiable: **${counts.untracked}**, clean: **${counts.clean}**.`,
    "",
    "| Upstream | Status | Check script |",
    "| --- | --- | --- |",
    ...rows.map(
      (row) =>
        `| \`${escapeTableCell(row.repo)}\` | \`${escapeTableCell(row.status)}\` | \`${escapeTableCell(row.path)}\` |`,
    ),
    "",
    "```json",
    JSON.stringify(payload, null, 2),
    "```",
    "",
  ];
  return { markdown: lines.join("\n"), payload };
}

export function fileDriftIssues(
  env: DriftFileEnv = process.env,
  runCommand: (reportPath: string) => number = (reportPath) =>
    runScript("scripts/upstream-drift-issues.sh", [reportPath], {
      stdio: "inherit",
    }).status,
  writeStdout: (chunk: string) => void = (chunk) => {
    process.stdout.write(chunk);
  },
): number {
  const mode = parseDriftOutputMode(env.DRIFT_OUTPUT_MODE);
  const reportPath = path.join(driftDirectory(env), "vendored.txt");
  if (mode === "issue") {
    return runCommand(reportPath);
  }
  if (!fs.existsSync(reportPath)) {
    writeStdout(
      "::error title=Vendored drift report missing::The report artifact holds no vendored.txt.\n",
    );
    return 2;
  }
  let rows: readonly DriftRow[];
  try {
    rows = parseVendoredReport(fs.readFileSync(reportPath, "utf8"));
  } catch (err) {
    const detail = err instanceof Error ? err.message : String(err);
    writeStdout(`::error title=Malformed vendored drift report::${detail}\n`);
    return 2;
  }
  const { markdown, payload } = formatDriftDigest(rows);
  appendSummary(markdown, env.GITHUB_STEP_SUMMARY);
  writeStdout(`${JSON.stringify(payload)}\n`);
  return 0;
}

export function checkBrokenContracts(env: DriftFileEnv = process.env): {
  readonly ok: boolean;
  readonly message?: string;
} {
  const brokenPath = path.join(driftDirectory(env), "broken-contract.txt");
  if (!fs.existsSync(brokenPath)) {
    return {
      ok: false,
      message:
        "::error title=Broken-contract list missing::The report artifact holds no broken-contract.txt.",
    };
  }
  const content = fs.readFileSync(brokenPath, "utf8").trim();
  if (content.length > 0) {
    const joined = content.split(/\r?\n/u).join(" ");
    return {
      ok: false,
      message: `::error title=Drift check broke its contract::These check scripts exited outside 0/1/2; their rows were filed as untracked: ${joined}`,
    };
  }
  return { ok: true };
}

function reportCheck(result: { readonly ok: boolean; readonly message?: string }): void {
  if (!result.ok) {
    process.stdout.write(`${result.message}\n`);
    process.exitCode = 1;
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const mode = process.argv[2];
  if (mode === "file") {
    process.exitCode = fileDriftIssues();
  } else if (mode === "check-contracts") {
    reportCheck(checkBrokenContracts());
  } else {
    throw new Error(`Unknown drift-file mode '${mode ?? ""}'`);
  }
}
