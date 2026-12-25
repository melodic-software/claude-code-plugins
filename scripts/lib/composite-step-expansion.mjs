import fs from "node:fs";
import path from "node:path";

import {
  isJobProperty,
  isTopLevelKey,
  passInputs,
  readLines,
  sectionLines,
} from "./workflow-lines.mjs";

const isStepStart = (line) => /^ {6}- /.test(line);
const isStepProperty = (line) => /^ {8}[^ \t]/.test(line);

const USES =
  /^ {6}(?:- | {2})uses:[ \t]*(?:\$\/|\.\/)(\.github\/actions\/pr-require-checks\/[A-Za-z0-9_.-]+)[ \t]*$/;
const STEP_ID = /^ {6}(?:- | {2})id:[ \t]*([A-Za-z0-9_-]+)[ \t]*$/;
const FLOW_INPUT = /([A-Za-z0-9_-]+):[ \t]*['"]?\$\{\{[ \t]*([^}]+?)[ \t]*\}\}['"]?/g;
const BLOCK_INPUT = /^ {10}([A-Za-z0-9_-]+):[ \t]*['"]?\$\{\{[ \t]*([^}]+?)[ \t]*\}\}['"]?[ \t]*$/;
const FLOW_OUTPUT = /([A-Za-z0-9_-]+):[ \t]*['"]?(\$\{\{[^}]+\}\})['"]?/g;
const STEP_OUTPUT = /^\$\{\{[ \t]*steps\.([A-Za-z0-9_-]+)\.outputs\.([A-Za-z0-9_-]+)[ \t]*\}\}$/;
const BLOCK_OUTPUT =
  /^( {6}[A-Za-z0-9_-]+:[ \t]*)\$\{\{[ \t]*steps\.([A-Za-z0-9_-]+)\.outputs\.([A-Za-z0-9_-]+)[ \t]*\}\}[ \t]*$/;

function stepBlockAt(jobLines, start) {
  const length = jobLines
    .slice(start + 1)
    .findIndex((line) => isStepStart(line) || /^ {4}[A-Za-z_][A-Za-z0-9_-]*:/.test(line));
  return length === -1 ? jobLines.slice(start) : jobLines.slice(start, start + 1 + length);
}

const lastMatch = (lines, pattern) =>
  lines.map((line) => pattern.exec(line)?.[1]).findLast(Boolean);

function localActionPath(block, repoRoot) {
  const action = lastMatch(block, USES);
  const actionPath = action && path.join(repoRoot, action, "action.yml");
  return actionPath && fs.existsSync(actionPath) ? actionPath : null;
}

function readActionOutputs(actionPath) {
  const outputs = new Map();
  let name = null;
  for (const line of sectionLines(readLines(actionPath), /^outputs:[ \t]*$/, isTopLevelKey)) {
    name = /^ {2}([A-Za-z0-9_-]+):[ \t]*$/.exec(line)?.[1] ?? name;
    const value = /^ {4}value:[ \t]*(.+)$/.exec(line);
    if (value && name) outputs.set(name, value[1].trim());
  }
  return outputs;
}

function collectActionOutputs(jobLines, repoRoot) {
  const outputs = new Map();
  for (const [start, line] of jobLines.entries()) {
    const block = isStepStart(line) ? stepBlockAt(jobLines, start) : [];
    const stepId = lastMatch(block, STEP_ID);
    const actionPath = stepId ? localActionPath(block, repoRoot) : null;
    if (actionPath)
      for (const [name, value] of readActionOutputs(actionPath))
        outputs.set(`${stepId}:${name}`, value);
  }
  return outputs;
}

function resolveJobOutputs(jobLines, actionOutputs) {
  const resolve = (expression) => {
    const step = STEP_OUTPUT.exec(expression);
    return (step && actionOutputs.get(`${step[1]}:${step[2]}`)) ?? expression;
  };
  const resolveBlockOutput = (line) => {
    const output = BLOCK_OUTPUT.exec(line);
    const value = output && actionOutputs.get(`${output[2]}:${output[3]}`);
    return value === null || value === undefined ? line : `${output[1]}${value}`;
  };
  let inOutputs = false;
  return jobLines.flatMap((line) => {
    const flow = /^ {4}outputs:[ \t]*\{(.*)\}[ \t]*$/.exec(line);
    if (flow) {
      const entries = [...flow[1].matchAll(FLOW_OUTPUT)];
      return [
        "    outputs:",
        ...entries.map(([, name, expression]) => `      ${name}: ${resolve(expression)}`),
      ];
    }
    if (isJobProperty(line)) inOutputs = /^ {4}outputs:[ \t]*$/.test(line);
    return [inOutputs ? resolveBlockOutput(line) : line];
  });
}

function readStepInputs(block) {
  const flow = block.flatMap((line) => {
    const inputs = /^ {8}with:[ \t]*\{(.*)\}[ \t]*$/.exec(line);
    return inputs ? [...inputs[1].matchAll(FLOW_INPUT)] : [];
  });
  const nested = sectionLines(block, /^ {8}with:[ \t]*$/, isStepProperty).map((line) =>
    BLOCK_INPUT.exec(line),
  );
  return new Map(
    [...flow, ...nested.filter(Boolean)].map(([, name, expression]) => [name, expression]),
  );
}

function readActionSteps(actionPath, inputs) {
  const steps = sectionLines(readLines(actionPath), /^ {2}steps:[ \t]*$/, isTopLevelKey);
  return steps.map((line) => (line === "" ? "" : passInputs(`    ${line}`, inputs)));
}

function inlineActionSteps(jobLines, repoRoot) {
  const expanded = [];
  let next = 0;
  for (const [index, line] of jobLines.entries()) {
    if (index < next) continue;
    const block = isStepStart(line) ? stepBlockAt(jobLines, index) : [];
    const actionPath = localActionPath(block, repoRoot);
    expanded.push(...(actionPath ? readActionSteps(actionPath, readStepInputs(block)) : [line]));
    next = index + (actionPath ? block.length : 1);
  }
  return expanded;
}

export const expandCompositeSteps = (jobLines, repoRoot) =>
  inlineActionSteps(
    resolveJobOutputs(jobLines, collectActionOutputs(jobLines, repoRoot)),
    repoRoot,
  );
