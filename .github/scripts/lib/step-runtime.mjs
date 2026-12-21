import { spawnSync } from "node:child_process";
import { randomBytes } from "node:crypto";
import { appendFileSync } from "node:fs";
import process from "node:process";

const OUTPUT_KEY_PATTERN = /^[A-Za-z0-9_-]+$/u;
const DEFAULT_MAX_BUFFER = 32 * 1024 * 1024;

function uniqueDelimiter(value) {
  let delimiter = `EOF_${randomBytes(8).toString("hex")}`;
  while (value.includes(delimiter)) {
    delimiter = `EOF_${randomBytes(8).toString("hex")}`;
  }
  return delimiter;
}

export function formatOutputs(entries) {
  const lines = [];
  for (const [key, rawValue] of Object.entries(entries)) {
    if (rawValue === undefined || rawValue === null) continue;
    if (!OUTPUT_KEY_PATTERN.test(key)) {
      throw new Error(`Invalid GitHub output key: ${JSON.stringify(key)}`);
    }
    const value = String(rawValue);
    if (value.includes("\n") || value.includes("\r")) {
      const delimiter = uniqueDelimiter(value);
      lines.push(`${key}<<${delimiter}\n${value}\n${delimiter}`);
    } else {
      lines.push(`${key}=${value}`);
    }
  }
  return lines.length > 0 ? `${lines.join("\n")}\n` : "";
}

export function setOutputs(entries, outputPath = process.env.GITHUB_OUTPUT) {
  const payload = formatOutputs(entries);
  if (payload && outputPath) {
    appendFileSync(outputPath, payload, "utf8");
  }
  return payload;
}

export function appendSummary(markdown, summaryPath = process.env.GITHUB_STEP_SUMMARY) {
  if (!summaryPath || !markdown) return;
  const text = markdown.endsWith("\n") ? markdown : `${markdown}\n`;
  appendFileSync(summaryPath, text, "utf8");
}

export function runScript(scriptPath, args = [], options = {}) {
  const {
    cwd,
    env,
    stdio = "pipe",
    maxBuffer = DEFAULT_MAX_BUFFER,
    fallbackStatus = 1,
  } = options;
  const result = spawnSync("bash", [scriptPath, ...args], {
    encoding: "utf8",
    maxBuffer,
    stdio,
    ...(cwd !== undefined ? { cwd } : {}),
    ...(env !== undefined ? { env } : {}),
  });
  return {
    status: result.status ?? fallbackStatus,
    stdout: result.stdout ?? "",
    stderr: result.stderr ?? "",
    signal: result.signal ?? null,
    error: result.error ?? null,
  };
}
