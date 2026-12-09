import { appendFileSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import path from "node:path";
import process from "node:process";
import { fileURLToPath } from "node:url";

import { planFiling } from "../../../plugins/improvement/scripts/filing-plan.mjs";
import { budgetedClient, pages } from "../lib/github-rest.mjs";
import { countOpen } from "../../actions/check-kill-switch/lane-gate.mjs";
import { LANE, readScans } from "./lane.mjs";

const MAX_ITEMS = 10;
const MAX_TITLE = 120;
const MAX_BODY = 6000;
const MAX_LABEL = 100;
const MAX_GAPS = 10;
const MAX_GAP = 300;
export const ISSUE_TYPE = "Task";

export function readItems(text) {
  const doc = JSON.parse(text);
  const items = doc?.items;
  if (!Array.isArray(items) || items.length > MAX_ITEMS) throw new Error(`the findings hold no items list of at most ${MAX_ITEMS}`);
  for (const [index, item] of items.entries()) {
    const keys = Object.keys(item ?? {}).sort().join(",");
    if (keys !== "body,label,title") throw new Error(`item ${index + 1} holds keys ${keys || "none"}, not exactly title, body and label`);
    if (typeof item.title !== "string" || item.title.trim() === "" || item.title.length > MAX_TITLE || /[\r\n]/.test(item.title)) {
      throw new Error(`item ${index + 1} has no one-line title of at most ${MAX_TITLE} characters`);
    }
    if (typeof item.body !== "string" || item.body.trim() === "" || item.body.length > MAX_BODY) {
      throw new Error(`item ${index + 1} has no body of at most ${MAX_BODY} characters`);
    }
    if (typeof item.label !== "string" || item.label === "" || item.label.length > MAX_LABEL || /[\r\n]/.test(item.label)) {
      throw new Error(`item ${index + 1} has no one-line label of at most ${MAX_LABEL} characters`);
    }
  }
  return items.map(({ title, body, label }) => ({ title: title.trim(), body, label }));
}

export const SECURITY_DEFECT = /\bsecurity[-\s]defects?\b|\bvulnerab|\bCWE-\d+|\bCVE-\d{4}-\d+|\bexploit|\binjection\b|\bbypass|\bexfiltrat|\bcredentials?\b|\bsecrets?\b|\btokens?\b|\bprivilege[-\s]escalation\b|\bauth(?:entication|orization)?\b|\btravers|\bXSS\b|\bSSRF\b|\bRCE\b|\bescape|\bleak|\bunsaniti|\bTOCTOU\b/i;

export function withoutSecurityDefects(items) {
  const kept = items.filter((item) => !SECURITY_DEFECT.test(item.title) && !SECURITY_DEFECT.test(item.body));
  return { kept, dropped: items.length - kept.length };
}

export const trustedShape = (item) => item.body.includes("<!--");

export function withoutTrustedShapes(items) {
  const kept = items.filter((item) => !trustedShape(item));
  return { kept, dropped: items.length - kept.length };
}

export function readGaps(text) {
  const gaps = JSON.parse(text)?.gaps;
  if (!Array.isArray(gaps)) return [];
  const lines = gaps.filter((gap) => typeof gap === "string").map((gap) => gap.replace(/\s+/g, " ").trim().slice(0, MAX_GAP));
  return [...new Set(lines.filter(Boolean))].slice(0, MAX_GAPS);
}

async function fileScan({ scan, items, call, repository }) {
  const labelExists = Boolean(await call("GET", `/repos/${repository}/labels/${encodeURIComponent(scan.label)}`));
  const open = labelExists ? await countOpen(call, repository, scan.label, scan.cap) : 0;
  const existingTitles = labelExists ? (await pages(call, `/repos/${repository}/issues?state=all&labels=${encodeURIComponent(scan.label)}`, { max: 10 })).map((issue) => issue.title) : [];
  const plan = planFiling({ label: scan.label, labelExists, cap: scan.cap, open, existingTitles, candidates: items.map((item) => item.title) });
  const filed = [];
  for (const item of plan.file.map((index) => items[index])) {
    const issue = await call("POST", `/repos/${repository}/issues`, { title: item.title, body: item.body, labels: [scan.label], type: ISSUE_TYPE });
    filed.push({ number: issue.number, title: item.title, label: scan.label });
  }
  return { filed, skipped: plan.skipped, missing: plan.stop === "label-missing" };
}

export async function fileFindings({ items, scans, call, repository }) {
  const result = { filed: [], skipped: [], missing: [] };
  const known = new Set(scans.map((scan) => scan.label));
  for (const item of items.filter((entry) => !known.has(entry.label))) {
    result.skipped.push({ title: item.title, why: `label \`${item.label}\` is no scan entry in lanes.${LANE}.scans` });
  }
  for (const scan of scans) {
    const mine = items.filter((item) => item.label === scan.label);
    if (mine.length === 0) continue;
    if (scan.room === 0) {
      result.skipped.push(...mine.map((item) => ({ title: item.title, why: `the gate left \`${scan.label}\` no room this run` })));
      continue;
    }
    const { filed, skipped, missing } = await fileScan({ scan, items: mine, call, repository });
    result.filed.push(...filed);
    result.skipped.push(...skipped);
    if (missing) result.missing.push(scan.label);
  }
  return result;
}

const MAX_BULLETS = 5;

export function summary({ filed, skipped, gaps = [] }) {
  const lines = [...filed.map((issue) => `- filed #${issue.number} under \`${issue.label}\``), ...skipped.map((item) => `- skipped one item: ${item.why}`)];
  const shown = lines.slice(0, MAX_BULLETS);
  const verdict = filed.length > 0 ? `Filed: ${filed.length} issue(s), skipped ${skipped.length}.` : `Filed nothing: skipped ${skipped.length}.`;
  return [
    "### maintenance-scan-architecture / file-findings",
    "",
    verdict,
    "",
    ...shown,
    ...(lines.length > shown.length ? ["", "<details><summary>Every item</summary>", "", ...lines, "", "</details>"] : []),
    ...(gaps.length > 0 ? ["", "The run reported these gaps:", "", ...gaps.map((gap) => `- \`${gap.replaceAll("`", "'")}\``)] : []),
    "",
  ].join("\n");
}

export async function main(command, env, { call = budgetedClient(env, { budget: Number(env.CALL_BUDGET ?? 40) }) } = {}) {
  if (command === "check" && !env.CHECKED_FILE) throw new Error("check needs CHECKED_FILE, a path apart from the read-only opened findings");
  const text = readFileSync(env.FINDINGS_FILE, "utf8");
  const { kept: clean, dropped } = withoutSecurityDefects(readItems(text));
  if (dropped > 0) console.log(`::warning::dropped ${dropped} item(s) that name a security defect; run /improvement:find with a person present to review them privately`);
  const { kept: items, dropped: shaped } = withoutTrustedShapes(clean);
  if (shaped > 0) console.log(`::warning::dropped ${shaped} item(s) shaped like an issue another script trusts (an HTML comment marker in the body)`);
  const allGaps = readGaps(text);
  const gaps = allGaps.filter((gap) => !SECURITY_DEFECT.test(gap));
  if (allGaps.length > gaps.length) console.log(`::warning::dropped ${allGaps.length - gaps.length} gap line(s) that name a security term`);
  if (command === "check") {
    mkdirSync(path.dirname(env.CHECKED_FILE), { recursive: true });
    writeFileSync(env.CHECKED_FILE, `${JSON.stringify({ items, gaps })}\n`, { flag: "wx" });
    console.log(`::notice::the findings hold ${items.length} well-formed item(s)`);
    if (gaps.length > 0) console.log(`::notice::the run reported ${gaps.length} gap line(s); File Findings lists them in its summary`);
    return;
  }
  if (command !== "file") throw new Error("usage: file-findings.mjs check | file");
  const scans = readScans(env.SCANS);
  const result = await fileFindings({ items, scans, call, repository: env.REPOSITORY });
  for (const scan of scans) {
    const filed = result.filed.filter((issue) => issue.label === scan.label).length;
    console.log(`::notice::the scan filed ${filed} of ${items.filter((item) => item.label === scan.label).length} item(s) under ${scan.label} (cap ${scan.cap} from lanes.${LANE}.scans)`);
  }
  if (env.GITHUB_STEP_SUMMARY) appendFileSync(env.GITHUB_STEP_SUMMARY, summary({ ...result, gaps }));
  if (result.missing.length > 0) {
    throw new Error(`label ${result.missing.join(", ")} does not exist; the lane never creates a label, so it filed nothing under it`);
  }
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  main(process.argv[2], process.env).catch((error) => {
    console.log(`::error::scan filing: ${String(error.message).split("\n")[0]}`);
    process.exitCode = 1;
  });
}
