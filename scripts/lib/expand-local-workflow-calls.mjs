import fs from "node:fs";
import path from "node:path";

import { expandCompositeSteps } from "./composite-step-expansion.mjs";
import {
  isJobProperty,
  isTopLevelKey,
  passInputs,
  readLines,
  sectionLines,
} from "./workflow-lines.mjs";

const [workflowPath, expandedPath] = process.argv.slice(2);
const workflowDir = path.dirname(workflowPath);
const repoRoot = path.resolve(workflowDir, "..", "..");

const JOBS = /^jobs:[ \t]*$/;
const WITH = /^ {4}with:[ \t]*$/;
const LOCAL_CALL =
  /^ {4}uses:[ \t]*(?:\$\/|\.\/)\.github\/workflows\/(_[A-Za-z0-9_.-]+\.ya?ml)[ \t]*$/;
const CALL_INPUT = /^ {6}([A-Za-z0-9_-]+):[ \t]*\$\{\{[ \t]*([^}]+?)[ \t]*\}\}[ \t]*$/;
const CALLED_JOB_KEY = /^ {2}[A-Za-z_][A-Za-z0-9_-]*:[ \t]*$/;
const CALLER_OWNED =
  /^(?: {4}(?:name|permissions)| {6}(?:contents|checks|pull-requests|statuses|actions)):/;

const isJobKey = (line) => /^ {2}[A-Za-z_][A-Za-z0-9_-]*:[ \t]*(#.*)?$/.test(line);
const isJobEnd = (line) => /^ {2}[A-Za-z_][A-Za-z0-9_-]*:/.test(line) || isTopLevelKey(line);

function localCallPath(jobLines) {
  const calls = jobLines.map((line) => LOCAL_CALL.exec(line)?.[1]).filter(Boolean);
  return calls.map((name) => path.join(workflowDir, name)).findLast((file) => fs.existsSync(file));
}

function readCallInputs(jobLines) {
  const entries = sectionLines(jobLines, WITH, isJobProperty).map((line) => CALL_INPUT.exec(line));
  return new Map(entries.filter(Boolean).map(([, name, expression]) => [name, expression]));
}

function callerLines(jobLines) {
  const inputs = new Set();
  let inWith = false;
  for (const [index, line] of jobLines.entries()) {
    if (isJobProperty(line) || line === "") inWith = WITH.test(line);
    if (inWith) inputs.add(index);
  }
  return jobLines.filter((line, index) => !inputs.has(index) && !/^ {4}uses:/.test(line));
}

function calledJobLines(file, inputs) {
  const jobs = sectionLines(readLines(file), JOBS, isTopLevelKey);
  const [first, second = jobs.length] = [...jobs.keys()].filter((index) =>
    CALLED_JOB_KEY.test(jobs[index]),
  );
  if (first === undefined) return [];
  return jobs
    .slice(first + 1, second)
    .filter((line) => !CALLER_OWNED.test(line))
    .map((line) => passInputs(line, inputs));
}

function expandJob(jobLines) {
  const called = localCallPath(jobLines);
  if (!called) return expandCompositeSteps(jobLines, repoRoot);
  return [...callerLines(jobLines), ...calledJobLines(called, readCallInputs(jobLines))];
}

function expandWorkflow(lines) {
  const expanded = [];
  let inJobs = false;
  let next = 0;
  for (const [index, line] of lines.entries()) {
    if (index < next) continue;
    if (isTopLevelKey(line)) inJobs = JOBS.test(line);
    if (inJobs && isJobKey(line)) {
      const length = lines.slice(index + 1).findIndex(isJobEnd);
      next = length === -1 ? lines.length : index + 1 + length;
      expanded.push(...expandJob(lines.slice(index, next)));
    } else {
      expanded.push(line);
    }
  }
  return expanded;
}

fs.writeFileSync(expandedPath, `${expandWorkflow(readLines(workflowPath)).join("\n")}\n`);
