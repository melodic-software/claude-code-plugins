#!/usr/bin/env node
import { readFileSync, writeFileSync } from "node:fs";
import { basename, dirname, resolve } from "node:path";
import process from "node:process";
import { pathToFileURL } from "node:url";
import { repoPath } from "../lib/github-repo-root.mjs";

const { scanLeak } = await import(pathToFileURL(repoPath("lib/publish-gate.mjs")).href);

const objects = (text) =>
  text.split("\n").flatMap((line) => {
    try {
      const value = JSON.parse(line);
      return value && typeof value === "object" ? [value] : [];
    } catch {
      return [];
    }
  });

/** The content blocks of one parsed trace line, when an assistant said it. */
export const blocks = (line) => (line.type === "assistant" && Array.isArray(line.message?.content) ? line.message.content : []);

/** The final reply in a trace's parsed lines, or null, as run-validity.py's last_message reads it. */
export function lastMessage(lines) {
  const result = lines.findLast((line) => line.type === "result" && typeof line.result === "string");
  if (result) return result.result;
  for (const line of lines.toReversed()) {
    const texts = blocks(line).filter((part) => part?.type === "text" && typeof part.text === "string").map((part) => part.text);
    if (texts.length) return texts.join("\n");
  }
  return null;
}

/** How many times a trace's parsed lines call each tool: names and counts, never an input. A name that is not shaped like one counts as `other`. */
export function toolCalls(lines) {
  const counts = new Map();
  for (const part of lines.flatMap(blocks)) {
    if (part?.type !== "tool_use") continue;
    const name = typeof part.name === "string" && /^[A-Za-z0-9_-]{1,128}$/.test(part.name) ? part.name : "other";
    counts.set(name, (counts.get(name) ?? 0) + 1);
  }
  return Object.fromEntries(counts);
}

/** A run's parsed trace lines, or null when it names no trace or the trace cannot be read. */
export function traceLines(run, base) {
  if (typeof run?.tracePath !== "string" || !run.tracePath) return null;
  try {
    return objects(readFileSync(resolve(base, run.tracePath), "utf8"));
  } catch {
    return null;
  }
}

/** One record per run of every case and arm; a tracePath resolves against `base`. */
export function replies(result, base) {
  const records = [];
  for (const c of Array.isArray(result?.cases) ? result.cases : []) {
    for (const [arm, runs] of Object.entries(c?.arms ?? {})) {
      (Array.isArray(runs) ? runs : []).forEach((run, index) => {
        const lines = traceLines(run, base);
        records.push({ case: c.name ?? c.dir ?? "case", arm, run: index + 1, last_message: lines && lastMessage(lines), tool_calls: lines && toolCalls(lines) });
      });
    }
  }
  return records;
}

/**
 * `last-messages.mjs <results.json> <out.jsonl>`: one JSON line per run, written only when
 * lib/publish-gate.mjs scanLeak blocks nothing in the file; a block writes nothing and prints
 * a warning naming the rule. No reply is printed. Exit 0 written or withheld, 2 on a usage error
 * or an unreadable result.
 */
export function main(args = process.argv.slice(2)) {
  const [file, out] = args;
  if (!file || !out || args.length !== 2) {
    console.error("usage: last-messages.mjs <results.json> <out.jsonl>");
    return 2;
  }
  let result;
  try {
    result = JSON.parse(readFileSync(file, "utf8"));
  } catch (error) {
    console.error(`last-messages: cannot read ${file}: ${error.name}`);
    return 2;
  }
  const records = replies(result, dirname(resolve(file)));
  const bytes = Buffer.from(records.map((record) => `${JSON.stringify(record)}\n`).join(""), "utf8");
  const { block } = scanLeak(bytes);
  const suite = basename(dirname(resolve(out)));
  if (block) {
    console.log(`::warning title=Eval replies withheld::The leak scan matched ${block} in the ${suite} replies, so the artifact carries no ${basename(out)}.`);
    return 0;
  }
  writeFileSync(out, bytes);
  console.log(`last-messages: ${records.length} replies kept for ${suite}`);
  return 0;
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? "").href) {
  process.exitCode = main();
}
