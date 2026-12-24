import { writeStderr, writeStdout } from "./terminal.js";

export const SEVERITY = {
  debug: 5,
  info: 9,
  warn: 13,
  error: 17,
};

export function createLogger(minLevel = "info") {
  const minSeverity = SEVERITY[minLevel] ?? SEVERITY.info;

  function shouldLog(level) {
    return (SEVERITY[level] ?? SEVERITY.info) >= minSeverity;
  }

  return {
    debug(...args) {
      if (shouldLog("debug")) writeStdout(...args);
    },
    info(...args) {
      if (shouldLog("info")) writeStdout(...args);
    },
    warn(...args) {
      if (shouldLog("warn")) writeStdout(...args);
    },
    error(...args) {
      if (shouldLog("error")) writeStderr(...args);
    },

    logResult(result) {
      const level = result.success ? "info" : "warn";
      if (!shouldLog(level)) return;

      const ts = new Date().toISOString();
      const status = result.success ? "OK" : "FAIL";
      const ctx = result.context?.label ? ` ${result.context.label}` : "";
      const ms = `${Math.round(result.durationMs)}ms`;
      let detail = `(${ms})`;
      if (!result.success) {
        detail = `${result.error} (${ms})`;
      } else if (typeof result.data === "string") {
        detail = `(${result.data.length} chars, ${ms})`;
      }
      writeStdout(`  [${ts}] [${result.operation}]${ctx} — ${status}: ${detail}`);
    },

    shouldLog,
    level: minLevel,
    severity: minSeverity,
  };
}
