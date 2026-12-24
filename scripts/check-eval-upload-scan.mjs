import { execFileSync } from "node:child_process";
import { once } from "node:events";
import { readFileSync } from "node:fs";
import { availableParallelism } from "node:os";
import path from "node:path";
import process from "node:process";
import { isMainThread, parentPort, Worker, workerData } from "node:worker_threads";

import { scanLeak } from "../lib/publish-gate.mjs";

const EVAL_FILES = [":(glob)plugins/*/evals/**", ":(glob)plugins/*/skills/*/evals/**"];
const MAX_WORKERS = 4;
const LINES_PER_WORKER = 5000;
const HOW = `One such line makes CI withhold the whole batch's report, whatever the line is for, so there is no exemption.
  An assignment: make the value shorter than 8 characters. When the name only ends in the key word (api_token, testApiKey), a value of letters, dots, dashes and underscores only (FAKE-test-value) also passes.
  Any other rule: change the sample so it no longer has that credential's format. If the value is real, revoke it.
`;

function environmentError(message) {
  process.stderr.write(`check-eval-upload-scan: ${message}\n`);
  process.exit(2);
}

const escapeLikeReportHtml = (text) =>
  text
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;")
    .replace(/'/g, "&apos;");

const BLOCK_MARKER = /^\s*(?:[-*+]|\d+[.)]|#{1,6}|>)\s+/;
const markdownRendering = (line) => {
  let text = line;
  while (BLOCK_MARKER.test(text)) text = text.replace(BLOCK_MARKER, "");
  text = text.replace(/[*`]+/g, "").replace(/(?<!\w)_+|_+(?!\w)/g, "");
  return `<p>${text.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;")}</p>`;
};

const reportPositions = (line) => {
  const escaped = escapeLikeReportHtml(line);
  const evidence = [
    `<pre class="evidence">${line}`,
    `<pre class="evidence">${escaped}`,
    escaped,
    `${escaped}</pre>`,
  ];
  return new Set([...evidence, markdownRendering(line)]);
};

const blockingRule = (line) =>
  [...reportPositions(line)].map((text) => scanLeak(Buffer.from(text)).block).find(Boolean);

async function scanInWorkers(lines) {
  const count = Math.min(
    availableParallelism(),
    MAX_WORKERS,
    Math.ceil(lines.length / LINES_PER_WORKER),
  );
  const size = Math.ceil(lines.length / count);
  const parts = Array.from({ length: count }, (_, i) => lines.slice(i * size, (i + 1) * size));
  const answers = await Promise.all(
    parts.map((part) =>
      once(new Worker(new URL(import.meta.url), { workerData: part }), "message"),
    ),
  );
  return new Map(answers.flatMap(([hits]) => hits));
}

async function main(root) {
  let files;
  try {
    files = execFileSync("git", ["-C", root, "ls-files", "-z", "--", ...EVAL_FILES], {
      encoding: "utf8",
      maxBuffer: 1 << 28,
      stdio: ["ignore", "pipe", "pipe"],
    })
      .split("\0")
      .filter(Boolean);
  } catch (error) {
    environmentError(`cannot list the tracked files of ${root}: ${error.message}`);
  }
  if (files.length === 0) environmentError(`no tracked eval file under ${root}/plugins`);

  const texts = [];
  for (const file of files) {
    try {
      texts.push(readFileSync(path.join(root, file), "utf8").split("\n"));
    } catch (error) {
      environmentError(`cannot read ${file}: ${error.message}`);
    }
  }
  const ruleByLine = await scanInWorkers([...new Set(texts.flat())]);
  const findings = files.flatMap((file, i) =>
    texts[i].flatMap((line, index) =>
      ruleByLine.has(line)
        ? [
            `${file}:${index + 1}: the eval upload scan blocks a report that quotes this line (rule: ${ruleByLine.get(line)})\n`,
          ]
        : [],
    ),
  );

  if (findings.length > 0) {
    process.stderr.write(
      `${findings.join("")}check-eval-upload-scan: ${findings.length} finding(s). ${HOW}`,
    );
    process.exitCode = 1;
  } else {
    process.stdout.write(`check-eval-upload-scan: ${files.length} eval file(s) clean.\n`);
  }
}

if (isMainThread) await main(process.argv[2]);
else
  parentPort.postMessage(
    workerData.map((line) => [line, blockingRule(line)]).filter(([, rule]) => rule),
  );
