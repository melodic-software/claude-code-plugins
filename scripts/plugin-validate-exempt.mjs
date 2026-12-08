#!/usr/bin/env node
// Decides whether a failed `claude plugin validate --json --strict` report fails only on
// recorded exemptions. Usage: plugin-validate-exempt.mjs <plugin> <exemptions.json> < report
// Exit 0: every failure is an exempt warning and every exemption for the plugin still matches.
// Exit 1: an error, an unexempted warning, or a stale exemption. Exit 2: unreadable input.
import { readFileSync } from "node:fs";

const [plugin, exemptionsFile] = process.argv.slice(2);
if (!plugin || !exemptionsFile) {
  process.stderr.write("usage: plugin-validate-exempt.mjs <plugin> <exemptions.json>\n");
  process.exit(2);
}

let report;
let exemptions;
try {
  report = JSON.parse(readFileSync(0, "utf8"));
  exemptions = JSON.parse(readFileSync(exemptionsFile, "utf8")).exemptions;
} catch (err) {
  process.stderr.write(`plugin-validate-exempt: ${err.message}\n`);
  process.exit(2);
}
if (!report || typeof report !== "object" || !Array.isArray(exemptions)) process.exit(2);

const mine = exemptions.filter((e) => e.plugin === plugin);
const used = new Set();
const failures = [];

const buckets = [report.manifest, ...(Array.isArray(report.contents) ? report.contents : [])];
for (const bucket of buckets) {
  if (!bucket || typeof bucket !== "object") continue;
  for (const item of bucket.errors ?? []) failures.push(`error: ${item?.path ?? ""}: ${item?.message ?? ""}`);
  for (const item of bucket.warnings ?? []) {
    const hit = mine.findIndex(
      (e) => item?.path === e.path && typeof item?.message === "string" && item.message.startsWith(e.message_prefix),
    );
    if (hit === -1) failures.push(`warning: ${item?.path ?? ""}: ${item?.message ?? ""}`);
    else used.add(hit);
  }
}

mine.forEach((e, i) => {
  if (!used.has(i)) {
    failures.push(`stale exemption: ${plugin} ${e.path} no longer draws its warning; remove it and revisit ${e.record}`);
  }
});

if (failures.length) {
  for (const line of failures) process.stderr.write(`${plugin}: ${line}\n`);
  process.exit(1);
}
for (const e of mine) process.stdout.write(`${plugin}: exempt warning ${e.path} (${e.record})\n`);
