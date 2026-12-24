#!/usr/bin/env node
import { createHash } from "node:crypto";
import { readFileSync } from "node:fs";
import { pathToFileURL } from "node:url";

import { parse } from "../lib/yaml-subset.mjs";

const USAGE = `Mechanical steps of the findings artifact (context/findings-artifact.md). Reads only; prints to stdout.
Usage:
  findings-artifact.mjs id                      read findings on stdin, print each one's id and anchors
  findings-artifact.mjs suppressions <yaml>     check that each suppression entry hashes to its key
  findings-artifact.mjs spine <file>            print the spine in the contract's order
  findings-artifact.mjs diff <baseline> <file>  print what moved between two spines
id takes one JSON object per line: {"check": "...", "claim": "...", "sites": [{"surface": "...", "locator": ["...", "..."]}]}.
A locator is the ordered path within the surface, the artifact itself first. A file is a findings
artifact or a spine baseline.
Exit: 0 done; 1 an entry or a spine row breaks the contract, named on stderr; 2 usage or unreadable input.
`;
const US = "\u001f";
const LAYERS = [
  "agent-hooks",
  "agent-instructions",
  "repo-hooks",
  "vcs-hooks",
  "ci-lanes",
  "gate-scripts",
  "satellite-workflows",
  "branch-protection",
  "forge-apps",
  "external-integrations",
  "decision-records",
  "documents",
  "components",
  "dependencies",
  "source",
];
const VERDICTS = ["KEEP", "RETIRE", "DOWNGRADE", "CONSOLIDATE", "UNPROVEN", "FLAG-FOR-HUMAN"];
const STATUS = /^(?:OPEN|ACCEPTED|REJECTED|REALIGNED|DELEGATED-EXTERNAL|ABLATION-[A-Z-]+)$/;
const FIELDS = ["Layer", "Artifact", "Verdict", "Status"];

const sha = (parts, length) =>
  createHash("sha256").update(parts.join(US), "utf8").digest("hex").slice(0, length);
const bytes = (a, b) => Buffer.compare(Buffer.from(a), Buffer.from(b));
const text = (value) => typeof value === "string" && value !== "";

export const anchor = (locator) => sha(locator, 8);

export function findingId(check, claim, sites) {
  const sorted = [...sites].sort(
    (a, b) => bytes(a.surface, b.surface) || bytes(a.anchor, b.anchor),
  );
  return sha([check, claim, ...sorted.flatMap((site) => [site.surface, site.anchor])], 16);
}

export function deriveFinding(finding) {
  const { check, claim, sites } = finding ?? {};
  if (!text(check) || !text(claim) || !Array.isArray(sites) || sites.length === 0) {
    throw new Error("a finding needs check, claim and at least one site");
  }
  if (
    !/^overengineering\/(?:audit|justify)\/rule-[a-z0-9-]+$/.test(check) ||
    !LAYERS.includes(check.split("/rule-")[1])
  ) {
    throw new Error(
      `check ${JSON.stringify(check)} is not overengineering/<audit|justify>/rule-<layer>`,
    );
  }
  const derived = sites.map((site) => {
    if (
      !text(site?.surface) ||
      !Array.isArray(site.locator) ||
      site.locator.length === 0 ||
      !site.locator.every(text)
    ) {
      throw new Error("a site needs a surface and a non-empty locator list");
    }
    return { surface: site.surface, anchor: anchor(site.locator) };
  });
  return {
    id: findingId(check, claim, derived),
    sites: derived.map((site) => ({ surface: site.surface, "anchor/v1": site.anchor })),
  };
}

export function checkSuppressions(config) {
  return Object.entries(config?.suppressions ?? {}).map(([key, entry]) => {
    const missing = ["check", "claim", "reason", "date"].filter(
      (name) => !text(String(entry?.[name] ?? "")),
    );
    const sites = Array.isArray(entry?.sites) ? entry.sites : [];
    if (
      sites.length === 0 ||
      !sites.every((site) => text(site?.surface) && text(site?.["anchor/v1"]))
    )
      missing.push("sites");
    if (missing.length > 0) return { key, problem: `missing or empty: ${missing.join(", ")}` };
    const id = findingId(
      entry.check,
      entry.claim,
      sites.map((site) => ({ surface: site.surface, anchor: site["anchor/v1"] })),
    );
    return { key, problem: id === key ? "" : `its constituents hash to ${id}` };
  });
}

export function readSpine(markdown) {
  const lines = markdown.split(/\r?\n/);
  const start = lines.indexOf("## Findings");
  const rows = [];
  const problems = [];
  let row = null;
  for (const line of lines.slice(start + 1)) {
    if (start !== -1 && line.startsWith("## ")) break;
    const heading = /^### (.+)$/.exec(line);
    if (heading) {
      row = { id: heading[1].trim() };
      rows.push(row);
      continue;
    }
    const field = /^- \*\*(Layer|Artifact|Verdict|Status):\*\* (.+)$/.exec(line);
    if (row && field && row[field[1]] === undefined) row[field[1]] = field[2].trim();
  }
  const seen = new Set();
  for (const item of rows) {
    if (!/^[0-9a-f]{16}$/.test(item.id)) problems.push(`${item.id}: not a 16-hex finding id`);
    if (seen.has(item.id)) problems.push(`${item.id}: appears twice`);
    seen.add(item.id);
    for (const name of FIELDS)
      if (item[name] === undefined) problems.push(`${item.id}: no ${name} line`);
    if (item.Layer !== undefined && !LAYERS.includes(item.Layer))
      problems.push(`${item.id}: unknown layer ${item.Layer}`);
    if (item.Verdict !== undefined && !VERDICTS.includes(item.Verdict))
      problems.push(`${item.id}: unknown verdict ${item.Verdict}`);
    if (item.Status !== undefined && !STATUS.test(item.Status))
      problems.push(`${item.id}: unknown status ${item.Status}`);
  }
  if (problems.length > 0) return { rows, problems };
  const ordered = [...rows].sort(
    (a, b) =>
      LAYERS.indexOf(a.Layer) - LAYERS.indexOf(b.Layer) ||
      bytes(a.Artifact, b.Artifact) ||
      bytes(a.id, b.id),
  );
  const moved = ordered.findIndex((item, i) => item !== rows[i]);
  if (moved !== -1)
    problems.push(`${rows[moved].id}: out of order; ${ordered[moved].id} belongs in its place`);
  return { rows: ordered, problems };
}

export function diffSpines(before, after) {
  const old = new Map(before.map((row) => [row.id, row]));
  const now = new Set(after.map((row) => row.id));
  const cells = (kind, row, ...rest) => [kind, row.id, row.Layer, row.Artifact, ...rest];
  const moves = [];
  for (const row of after) {
    const prior = old.get(row.id);
    if (!prior) moves.push(cells("new", row, row.Verdict, row.Status));
    else {
      if (prior.Verdict !== row.Verdict)
        moves.push(cells("verdict", row, prior.Verdict, row.Verdict));
      if (prior.Status !== row.Status) moves.push(cells("status", row, prior.Status, row.Status));
    }
  }
  for (const row of before)
    if (!now.has(row.id)) moves.push(cells("closed", row, row.Verdict, row.Status));
  return moves;
}

function main(args) {
  const [command, ...files] = args;
  const wanted = { id: 0, suppressions: 1, spine: 1, diff: 2 }[command];
  if (command === "--help" || command === "-h") return void process.stdout.write(USAGE);
  if (wanted === undefined || files.length !== wanted) {
    process.stderr.write(USAGE);
    process.exitCode = 2;
    return;
  }
  const print = (cells) => process.stdout.write(`${cells.join("\t")}\n`);
  const fail = (message) => {
    process.stderr.write(`findings-artifact.mjs: ${message}\n`);
    process.exitCode = 1;
  };
  const load = (file) => {
    const { rows, problems } = readSpine(readFileSync(file, "utf8"));
    for (const problem of problems) fail(`${file}: ${problem}`);
    return rows;
  };
  if (command === "id") {
    for (const line of readFileSync(0, "utf8")
      .split("\n")
      .filter((item) => item.trim())) {
      process.stdout.write(`${JSON.stringify(deriveFinding(JSON.parse(line)))}\n`);
    }
  } else if (command === "suppressions") {
    for (const { key, problem } of checkSuppressions(parse(readFileSync(files[0], "utf8")))) {
      print([problem ? "malformed" : "ok", key]);
      if (problem) fail(`${key}: ${problem}`);
    }
  } else if (command === "spine") {
    for (const row of load(files[0])) print([row.id, ...FIELDS.map((name) => row[name] ?? "")]);
  } else {
    const [before, after] = files.map(load);
    if (process.exitCode !== 1) for (const move of diffSpines(before, after)) print(move);
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  try {
    main(process.argv.slice(2));
  } catch (error) {
    process.stderr.write(`findings-artifact.mjs: ${error.message}\n`);
    process.exitCode = 2;
  }
}
