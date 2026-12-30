import { spawnSync } from "node:child_process";
import { randomBytes } from "node:crypto";
import { appendFileSync, realpathSync } from "node:fs";
import path from "node:path";
import process from "node:process";
import { fileURLToPath } from "node:url";

const OUTPUT_KEY_PATTERN = /^[A-Za-z0-9_-]+$/u;
const DEFAULT_MAX_BUFFER = 32 * 1024 * 1024;

function uniqueDelimiter(value) {
  let delimiter = `EOF_${randomBytes(8).toString("hex")}`;
  while (value.includes(delimiter)) {
    delimiter = `EOF_${randomBytes(8).toString("hex")}`;
  }
  return delimiter;
}

function formatOutputs(entries, options = {}) {
  const { singleLine = false } = options ?? {};
  const lines = [];
  for (const [key, rawValue] of Object.entries(entries)) {
    if (rawValue === undefined || rawValue === null) continue;
    if (!OUTPUT_KEY_PATTERN.test(key)) {
      throw new Error(`Invalid GitHub output key: ${JSON.stringify(key)}`);
    }
    const value = String(rawValue);
    if (value.includes("\n") || value.includes("\r")) {
      if (singleLine) {
        throw new Error(`Multiline value not permitted for GitHub output key ${key}`);
      }
      const delimiter = uniqueDelimiter(value);
      lines.push(`${key}<<${delimiter}\n${value}\n${delimiter}`);
    } else {
      lines.push(`${key}=${value}`);
    }
  }
  return lines.length > 0 ? `${lines.join("\n")}\n` : "";
}

function canonicalPath(filePath) {
  try {
    return realpathSync(filePath);
  } catch {
    return path.resolve(filePath);
  }
}

export function isMainModule(metaUrl, argv1 = process.argv[1]) {
  if (!argv1) return false;
  return canonicalPath(fileURLToPath(metaUrl)) === canonicalPath(argv1);
}

export function errorMessage(error) {
  return error instanceof Error ? error.message : String(error);
}

/** Orders strings by code unit, as sort() without a function does. */
export const byText = (a, b) => (a < b ? -1 : a > b ? 1 : 0);

export function print(line) {
  process.stdout.write(`${line}\n`);
}

export function runCli(metaUrl, label, run) {
  if (!isMainModule(metaUrl)) return;
  run().catch((error) => {
    process.stderr.write(`${label}: ${errorMessage(error)}\n`);
    process.exitCode = 1;
  });
}

export function parseKeyValueLines(text) {
  const entries = {};
  for (const line of String(text ?? "").split(/\r?\n/u)) {
    const idx = line.indexOf("=");
    if (idx > 0) {
      entries[line.slice(0, idx)] = line.slice(idx + 1);
    }
  }
  return entries;
}

export function setOutputs(entries, ...rest) {
  const outputPath = rest.length > 0 ? rest[0] : process.env.GITHUB_OUTPUT;
  const options = rest.length > 1 ? rest[1] : undefined;
  const payload = formatOutputs(entries, options);
  if (payload && outputPath) {
    appendFileSync(outputPath, payload, "utf8");
  }
  return payload;
}

export function appendSummary(markdown, ...rest) {
  const summaryPath = rest.length > 0 ? rest[0] : process.env.GITHUB_STEP_SUMMARY;
  if (!summaryPath || !markdown) return;
  const text = markdown.endsWith("\n") ? markdown : `${markdown}\n`;
  appendFileSync(summaryPath, text, "utf8");
}

export function runScript(scriptPath, args = [], options = {}) {
  const { cwd, env, stdio = "pipe", maxBuffer = DEFAULT_MAX_BUFFER, fallbackStatus = 1 } = options;
  const result = spawnSync("bash", [scriptPath, ...args], {
    encoding: "utf8",
    maxBuffer,
    stdio,
    ...(cwd === undefined ? {} : { cwd }),
    ...(env === undefined ? {} : { env }),
  });
  return {
    status: result.status ?? fallbackStatus,
    stdout: result.stdout ?? "",
    stderr: result.stderr ?? "",
    signal: result.signal ?? null,
    error: result.error ?? null,
  };
}
