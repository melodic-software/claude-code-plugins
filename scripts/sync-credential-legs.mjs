import { spawnSync } from "node:child_process";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";

import upstreamApplyChangelog from "./credential-legs/upstream-apply-changelog.mjs";

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
export const DECLARATIONS = [...upstreamApplyChangelog];

export function jobSpan(lines, id) {
  const start = lines.indexOf(`  ${id}:`);
  if (start === -1) throw new Error(`sync-credential-legs: no job ${id}`);
  let end = start + 1;
  while (end < lines.length && !/^ {0,2}\S/.test(lines[end])) end++;
  while (lines[end - 1] === "") end--;
  return [start, end];
}

const count = (text, from) => (typeof from === "string" ? text.split(from).length - 1 : [...text.matchAll(from)].length);

export function render(keyJob, leg) {
  let result = keyJob.join("\n");
  for (const [from, to, times] of leg.replace) {
    const found = count(result, from);
    if (found !== times) throw new Error(`sync-credential-legs: ${leg.job} expects ${times} of ${from}, found ${found}`);
    result = typeof from === "string" ? result.replaceAll(from, to) : result.replace(from, to);
  }
  return result;
}

export function checkFunding(funding, workflow, job, text) {
  const file = path.basename(workflow);
  const lane = funding.roles.flatMap((role) => role.lanes.map((l) => ({ ...l, keySecret: role.keySecret }))).find((l) => l.workflow === file && l.id === job);
  if (!lane) throw new Error(`sync-credential-legs: lane-funding.json funds no ${job} lane in ${file}, so it gets no derived job`);
  if (lane.currentSecrets.includes(lane.keySecret)) throw new Error(`sync-credential-legs: ${job} in ${file} is funded by the API key, not a subscription or fallback token`);
  const used = [...new Set([...text.matchAll(/secrets\.([A-Z0-9_]*CLAUDE[A-Z0-9_]*)/g)].map((m) => m[1]))];
  const unfunded = used.filter((secret) => !lane.currentSecrets.includes(secret));
  if (unfunded.length) throw new Error(`sync-credential-legs: ${job} in ${file} reads ${unfunded.join(", ")}, which lane-funding.json does not fund it with`);
}

export function generate(text, declaration, funding) {
  const lines = text.split("\n");
  const [ks, ke] = jobSpan(lines, declaration.key);
  const keyJob = lines.slice(ks, ke);
  for (const leg of declaration.legs) {
    const rendered = render(keyJob, leg);
    checkFunding(funding, declaration.workflow, leg.job, rendered);
    const [start, end] = jobSpan(lines, leg.job);
    lines.splice(start, end - start, ...rendered.split("\n"));
  }
  return lines.join("\n");
}

function diff(file, before, after) {
  const dir = mkdtempSync(path.join(tmpdir(), "credential-legs-"));
  try {
    writeFileSync(path.join(dir, "committed"), before);
    writeFileSync(path.join(dir, "rendered"), after);
    const out = spawnSync("git", ["diff", "--no-index", "--no-color", "--", "committed", "rendered"], { cwd: dir, encoding: "utf8" }).stdout;
    return `${file}\n${out}`;
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

export function main(argv, root = ROOT, declarations = DECLARATIONS) {
  const check = argv.length === 1 && argv[0] === "--check";
  if (argv.length && !check) {
    process.stderr.write("usage: node scripts/sync-credential-legs.mjs [--check]\n");
    return 2;
  }
  const funding = JSON.parse(readFileSync(path.join(root, ".github/lane-funding.json"), "utf8"));
  let stale = 0;
  for (const declaration of declarations) {
    const file = path.join(root, declaration.workflow);
    const text = readFileSync(file, "utf8");
    const want = generate(text, declaration, funding);
    if (want === text) continue;
    stale++;
    if (check) process.stdout.write(diff(declaration.workflow, text, want));
    else {
      writeFileSync(file, want);
      process.stdout.write(`sync-credential-legs: rewrote ${declaration.workflow}\n`);
    }
  }
  if (check && stale) {
    process.stdout.write(`sync-credential-legs: ${stale} workflow(s) stale; run node scripts/sync-credential-legs.mjs\n`);
    return 1;
  }
  return 0;
}

if (process.argv[1] === fileURLToPath(import.meta.url)) process.exitCode = main(process.argv.slice(2));
