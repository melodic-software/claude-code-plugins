import { writeStdout } from "./terminal.js";

const defaultProgressLogger = { info: (...args) => writeStdout(...args) };

function formatDuration(ms) {
  const sec = Math.round(ms / 1000);
  if (sec < 60) return `${sec}s`;
  const min = Math.floor(sec / 60);
  const rem = sec % 60;
  if (min < 60) return `${min}m ${rem}s`;
  const hr = Math.floor(min / 60);
  return `${hr}h ${min % 60}m`;
}

export function createTracker(totalItems, { logger } = {}) {
  const out = logger ?? defaultProgressLogger;
  let startTime = 0;
  const items = [];
  const recentDurations = [];
  const ETA_WINDOW = 10;
  let finishedReport = null;

  return {
    start() {
      startTime = performance.now();
    },

    item(index, label, result) {
      const elapsed = performance.now() - startTime;
      const status = result.success ? "OK" : "FAIL";
      let detail = "";
      if (!result.success) {
        detail = result.error || "error";
      } else if (result.chars) {
        detail = `${result.chars} chars`;
      }

      recentDurations.push(result.durationMs);
      if (recentDurations.length > ETA_WINDOW) recentDurations.shift();

      const avgMs = recentDurations.reduce((a, b) => a + b, 0) / recentDurations.length;
      const remaining = totalItems - index;
      const etaMs = avgMs * remaining;

      const parts = [`  [${index}/${totalItems}]`, `"${label.substring(0, 40)}"`, `— ${status}`];
      if (detail) parts.push(`(${detail}, ${formatDuration(result.durationMs)})`);
      else parts.push(`(${formatDuration(result.durationMs)})`);
      parts.push(`| Elapsed: ${formatDuration(elapsed)}`);
      if (remaining > 0 && items.length >= 2) {
        parts.push(`| ETA: ~${formatDuration(etaMs)}`);
      }

      out.info(parts.join(" "));

      items.push({
        index,
        label,
        status: result.success ? "success" : "failed",
        durationMs: Math.round(result.durationMs),
        chars: result.chars ?? null,
        error: result.error ?? null,
      });
    },

    finish(options = {}) {
      const totalDurationMs = performance.now() - startTime;
      const succeeded = items.filter((i) => i.status === "success").length;
      const failed = items.filter((i) => i.status === "failed").length;

      const errorCategories = {};
      for (const item of items) {
        if (item.error) {
          errorCategories[item.error] = (errorCategories[item.error] || 0) + 1;
        }
      }

      const totalItemMs = items.reduce((sum, i) => sum + i.durationMs, 0);
      const averageItemMs = items.length > 0 ? Math.round(totalItemMs / items.length) : 0;

      finishedReport = {
        timestamp: new Date().toISOString(),
        totalItems,
        processed: items.length,
        succeeded,
        failed,
        skipped: totalItems - items.length,
        totalDurationMs: Math.round(totalDurationMs),
        averageItemMs,
        ...(options.environment && { environment: options.environment }),
        ...(options.phases && { phases: options.phases }),
        ...(Object.keys(errorCategories).length > 0 && { errorCategories }),
        items,
      };

      return finishedReport;
    },

    report() {
      return finishedReport;
    },
  };
}
