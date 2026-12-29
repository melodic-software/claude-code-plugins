#!/usr/bin/env node

import fs from "node:fs";
import path from "node:path";

import { buildVerdicts, parseBoardPage } from "./lib/board-parser.mjs";
import { DATE_RE, ID_RE, READ_STATES, WORK_TYPES } from "./lib/route-domain.mjs";

function die(msg) {
  process.stderr.write(`parse-board: ${msg}\n`);
  process.exit(2);
}

function usage() {
  process.stdout.write(`parse-board: deterministically parse HTML/Markdown benchmark leaderboard tables.

Usage:
  parse-board --file <page-file> [--source-id <id>] [--out <json-file>]
              [--models <models.json> --workload <coding|web-ui|knowledge|image>
               [--page-date <YYYY-MM-DD>] [--read <live|cached-stale|unread>]]

Modes:
  Table mode (default): emits structured board-table/1 JSON with status "parsed" or "miss".
  Verdict mode (--models + --workload + --source-id): emits closed-schema VerdictRecord wrapper
  { "records": [...], "findings": [...] } ready for vendor-decide.

Exit: 0 JSON emitted (including parse miss); 2 invalid arguments or unreadable input.
`);
}

function serialize(payload) {
  const fields = Object.entries(payload)
    .filter(([, value]) => value !== undefined)
    .map(([key, value]) => {
      const name = JSON.stringify(key);
      if (Array.isArray(value) && value.some((item) => item !== null && typeof item === "object")) {
        return `  ${name}: [\n${value.map((item) => `    ${JSON.stringify(item)}`).join(",\n")}\n  ]`;
      }
      return `  ${name}: ${JSON.stringify(value)}`;
    });
  return `{\n${fields.join(",\n")}\n}\n`;
}

const OPTION_NAMES = {
  "--file": "file",
  "--source-id": "sourceId",
  "--out": "out",
  "--models": "models",
  "--workload": "workload",
  "--page-date": "pageDate",
  "--read": "read",
};

function readOptions(argv) {
  const opts = {
    file: null,
    sourceId: null,
    out: null,
    models: null,
    workload: null,
    pageDate: null,
    read: "live",
  };
  for (let i = 0; i < argv.length; i += 2) {
    const arg = argv[i];
    if (arg === "-h" || arg === "--help") {
      usage();
      process.exit(0);
    }
    if (!Object.hasOwn(OPTION_NAMES, arg)) die(`unknown argument: ${arg}`);
    if (i + 1 >= argv.length) die(`${arg} requires a value`);
    opts[OPTION_NAMES[arg]] = argv[i + 1];
  }
  return opts;
}

function parseCliArgs(argv) {
  const opts = readOptions(argv);
  if (!opts.file) die("--file is required");
  if (opts.sourceId && !ID_RE.test(opts.sourceId)) die(`invalid --source-id '${opts.sourceId}'`);
  if (opts.workload && !WORK_TYPES.has(opts.workload)) die(`invalid --workload '${opts.workload}'`);
  if (opts.pageDate && !DATE_RE.test(opts.pageDate)) die(`invalid --page-date '${opts.pageDate}'`);
  if (!READ_STATES.has(opts.read)) die(`invalid --read '${opts.read}'`);
  if (Boolean(opts.models) !== Boolean(opts.workload)) {
    die("--models and --workload must be passed together");
  }
  if (opts.models && !opts.sourceId) die("--source-id is required with --models");
  return opts;
}

function main() {
  const opts = parseCliArgs(process.argv.slice(2));
  let text;
  try {
    text = fs.readFileSync(opts.file, "utf8");
  } catch (err) {
    die(`cannot read --file (${opts.file}): ${err.message}`);
  }

  const parsed = parseBoardPage(text, { sourceId: opts.sourceId });
  let payload = parsed;

  if (opts.models) {
    let modelsDoc;
    try {
      modelsDoc = JSON.parse(fs.readFileSync(opts.models, "utf8"));
    } catch (err) {
      die(`cannot read --models (${opts.models}): ${err.message}`);
    }
    payload = buildVerdicts(parsed, {
      sourceId: opts.sourceId,
      workload: opts.workload,
      models: modelsDoc,
      pageDate: opts.pageDate,
      read: opts.read,
    });
  }

  const serialized = serialize(payload);
  if (opts.out) {
    fs.mkdirSync(path.dirname(opts.out), { recursive: true });
    const tmp = `${opts.out}.tmp.${process.pid}`;
    fs.writeFileSync(tmp, serialized, "utf8");
    fs.renameSync(tmp, opts.out);
  }
  process.stdout.write(serialized);
}

main();
