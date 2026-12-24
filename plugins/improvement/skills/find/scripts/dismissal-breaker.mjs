#!/usr/bin/env node
import { readFileSync } from "node:fs";
import process from "node:process";

import { isMainModule } from "./stage1-lib.mjs";

export const MIN_DECISIONS = 10;

const MARKER = /<!--\s*improvement-signal:\s*producer=([\w:.-]+)\s+dimension=([^<>\r\n]+?)\s*-->/;

export function signalMarker(body) {
  const match = typeof body === "string" ? MARKER.exec(body) : null;
  return match ? { producer: match[1], dimension: canonical(match[2]) } : null;
}

const canonical = (text) => text.trim().replace(/\s+/g, " ");
const isText = (value) => typeof value === "string" && value.trim() !== "";
const signalKey = (producer, dimension) => JSON.stringify([producer, dimension]);

export function breakerNotice({ producer, dimension, dismissed, total, rate, percent }) {
  return `breaker: ${producer} (${dimension}): ${Number(rate.toFixed(1))}% dismissed (${dismissed}/${total} decisions, threshold ${percent}%); demoted to report-only until reset or tuned`;
}

export function tallyBreaker({ percent, closedItems, dismissedEntries }) {
  if (!Number.isSafeInteger(percent) || percent < 1)
    throw new Error(
      "percent must be the resolved find_dismissal_breaker_percent, a positive integer",
    );
  if (!Array.isArray(closedItems) || !Array.isArray(dismissedEntries))
    throw new Error("closedItems and dismissedEntries must be lists");
  const signals = new Map();
  const signal = (producer, dimension) => {
    const key = signalKey(producer, dimension);
    if (!signals.has(key)) signals.set(key, { producer, dimension, dismissed: 0, total: 0 });
    return signals.get(key);
  };
  const countedRefs = new Set();
  const warnings = [];
  const warnedRefs = new Set();
  for (const item of closedItems) {
    if (!item || !isText(item.ref) || typeof item.dismissed !== "boolean")
      throw new Error("each closed item needs a ref and a dismissed true or false");
    const marker = signalMarker(item.body);
    if (!marker) continue;
    const ref = item.ref.trim();
    if (countedRefs.has(ref)) continue;
    countedRefs.add(ref);
    const entry = signal(marker.producer, marker.dimension);
    entry.total += 1;
    if (item.dismissed) entry.dismissed += 1;
  }
  for (const line of dismissedEntries) {
    if (!line || !isText(line.producer) || !isText(line.dimension)) continue;
    if (isText(line.issue_ref)) {
      const ref = line.issue_ref.trim();
      if (!countedRefs.has(ref) && !warnedRefs.has(ref)) {
        warnedRefs.add(ref);
        warnings.push(
          `dismissed.jsonl issue_ref ${JSON.stringify(ref)} matches no closed item's ref, so it is not counted`,
        );
      }
      continue;
    }
    const entry = signal(line.producer.trim(), canonical(line.dimension));
    entry.total += 1;
    entry.dismissed += 1;
  }
  const rows = [...signals.values()]
    .sort((a, b) => a.producer.localeCompare(b.producer) || a.dimension.localeCompare(b.dimension))
    .map((row) => {
      const rate = (row.dismissed / row.total) * 100;
      const demoted = row.total >= MIN_DECISIONS && row.dismissed * 100 > percent * row.total;
      return {
        ...row,
        rate,
        demoted,
        ...(demoted ? { notice: breakerNotice({ ...row, rate, percent }) } : {}),
      };
    });
  return {
    percent,
    minDecisions: MIN_DECISIONS,
    signals: rows,
    demoted: rows
      .filter((row) => row.demoted)
      .map(({ producer, dimension, notice }) => ({ producer, dimension, notice })),
    warnings,
  };
}

export function parseDismissedJsonl(text) {
  const entries = [];
  const warnings = [];
  for (const [index, line] of text
    .replace(/^\uFEFF/, "")
    .split(/\r?\n/)
    .entries()) {
    if (line.trim() === "") continue;
    try {
      entries.push(JSON.parse(line));
    } catch {
      warnings.push(`dismissed.jsonl line ${index + 1} is not JSON and is not counted`);
    }
  }
  return { entries, warnings };
}

if (isMainModule(import.meta.url)) {
  try {
    const request = JSON.parse(readFileSync(0, "utf8"));
    if (request.dismissedJsonl !== undefined && typeof request.dismissedJsonl !== "string")
      throw new Error("dismissedJsonl must be the text of dismissed.jsonl when given");
    const parsed = parseDismissedJsonl(request.dismissedJsonl ?? "");
    const result = tallyBreaker({
      percent: request.percent,
      closedItems: request.closedItems,
      dismissedEntries: parsed.entries,
    });
    process.stdout.write(
      `${JSON.stringify({ ...result, warnings: [...parsed.warnings, ...result.warnings] })}\n`,
    );
  } catch (error) {
    process.stderr.write(`dismissal-breaker: ${error.message}\n`);
    process.exitCode = 2;
  }
}
