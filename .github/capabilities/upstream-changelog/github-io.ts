import { appendFileSync } from "node:fs";

const SINGLE_LINE_KEY = /^[A-Za-z0-9_-]+$/;

function assertSingleLineEntry(key: string, value: string): void {
  if (!SINGLE_LINE_KEY.test(key)) {
    throw new Error(`Invalid GitHub key name: ${JSON.stringify(key)}`);
  }
  if (value.includes("\n") || value.includes("\r")) {
    throw new Error(`Multiline value not permitted for GitHub key ${key}`);
  }
}

export function appendGithubKeyValues(
  filePath: string | undefined,
  entries: Readonly<Record<string, string>>,
): void {
  if (!filePath) return;
  const lines = Object.entries(entries)
    .map(([key, value]) => {
      assertSingleLineEntry(key, value);
      return `${key}=${value}\n`;
    })
    .join("");
  if (lines.length > 0) {
    appendFileSync(filePath, lines, "utf8");
  }
}

export function appendStepSummary(
  filePath: string | undefined,
  line: string,
): void {
  if (!filePath) return;
  appendFileSync(filePath, `${line}\n`, "utf8");
}
