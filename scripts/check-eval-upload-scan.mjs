import { execFileSync } from "node:child_process";
import { readFileSync } from "node:fs";
import path from "node:path";
import process from "node:process";
import { scanLeak } from "../lib/publish-gate.mjs";

const EVAL_FILES = [":(glob)plugins/*/evals/**", ":(glob)plugins/*/skills/*/evals/**"];
const HOW = `One such line makes CI withhold the whole batch's report, whatever the line is for, so there is no exemption.
  An assignment: make the value shorter than 8 characters. When the name only ends in the key word (api_token, testApiKey), a value of letters, dots, dashes and underscores only (FAKE-test-value) also passes.
  Any other rule: change the sample so it no longer has that credential's format. If the value is real, revoke it.
`;

function environmentError(message) {
  process.stderr.write(`check-eval-upload-scan: ${message}\n`);
  process.exit(2);
}

const escapeLikeReportHtml = (text) =>
  text.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;").replace(/'/g, "&apos;");

const evidenceBlockPositions = (line) => {
  const escaped = escapeLikeReportHtml(line);
  const opening = [line, escaped].map((text) => `<pre class="evidence">${text}`);
  const middle = escaped;
  const closing = `${escaped}</pre>`;
  return new Set([...opening, middle, closing]);
};

const BLOCK_MARKER = /^\s*(?:[-*+]|\d+[.)]|#{1,6}|>)\s+/;
const markdownRendering = (line) => {
  let text = line;
  while (BLOCK_MARKER.test(text)) text = text.replace(BLOCK_MARKER, "");
  text = text.replace(/[*`]+/g, "").replace(/(?<!\w)_+|_+(?!\w)/g, "");
  return `<p>${text.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;")}</p>`;
};

const reportPositions = (line) => new Set([...evidenceBlockPositions(line), markdownRendering(line)]);

const ruleByLine = new Map();
function blockingRule(line) {
  if (!ruleByLine.has(line)) {
    ruleByLine.set(line, [...reportPositions(line)].map((text) => scanLeak(Buffer.from(text)).block).find(Boolean));
  }
  return ruleByLine.get(line);
}

const root = process.argv[2];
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

const findings = [];
for (const file of files) {
  let text;
  try {
    text = readFileSync(path.join(root, file), "utf8");
  } catch (error) {
    environmentError(`cannot read ${file}: ${error.message}`);
  }
  text.split("\n").forEach((line, index) => {
    const rule = blockingRule(line);
    if (rule) findings.push(`${file}:${index + 1}: the eval upload scan blocks a report that quotes this line (rule: ${rule})\n`);
  });
}

if (findings.length > 0) {
  process.stderr.write(`${findings.join("")}check-eval-upload-scan: ${findings.length} finding(s). ${HOW}`);
  process.exitCode = 1;
} else {
  process.stdout.write(`check-eval-upload-scan: ${files.length} eval file(s) clean.\n`);
}
