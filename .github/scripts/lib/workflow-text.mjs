import assert from "node:assert/strict";

const fields = (block, indent) => {
  const map = {};
  for (const [, name, value] of (block ?? "").matchAll(
    new RegExp(`^ {${indent}}([\\w-]+): (.*)$`, "gm"),
  ))
    map[name] = value;
  return map;
};

export const ifOf = (block, indent) => {
  const match = new RegExp(
    `^ {${indent}}if: (?:>-\\n((?: {${indent + 2}}.*(?:\\n|$))+)|(.*)$)`,
    "m",
  ).exec(block);
  return match?.[1]?.replace(/\s+/g, " ").trim() ?? match?.[2] ?? "";
};

export const stepsOf = (jobBlock) =>
  jobBlock
    .split(/\n(?= {6}- name: )/)
    .slice(1)
    .map((text) => ({
      name: /^ {6}- name: (.*)$/m.exec(text)[1],
      text: text.replace(/\s*(?:\n {6}#.*)*\s*$/, "\n"),
    }));

const readToJsonArg = (raw, startIndex) => {
  let i = startIndex;
  let depth = 1;
  let inQuote = false;
  while (i < raw.length && depth > 0) {
    const ch = raw[i];
    if (inQuote && ch === "'" && raw[i + 1] === "'") {
      i += 2;
      continue;
    }
    if (ch === "'") inQuote = !inQuote;
    else if (!inQuote && ch === "(") depth += 1;
    else if (!inQuote && ch === ")") depth -= 1;
    i += 1;
  }
  return depth === 0 ? { arg: raw.slice(startIndex, i - 1).trim(), nextIndex: i } : null;
};

const parseFormatArgs = (raw) => {
  const args = [];
  let i = 0;
  while (i < raw.length) {
    while (i < raw.length && /[\s,]/.test(raw[i])) i += 1;
    if (!raw.startsWith("toJSON(", i)) return null;
    const read = readToJsonArg(raw, i + "toJSON(".length);
    if (!read) return null;
    args.push(read.arg);
    i = read.nextIndex;
  }
  return args;
};

const parseJsonObject = (text) => {
  try {
    const parsed = JSON.parse(text);
    return parsed && typeof parsed === "object" && !Array.isArray(parsed) ? parsed : null;
  } catch {
    return null;
  }
};

const mergeParsedEntries = (map, parsed, resolveValue) => {
  if (!parsed) return;
  for (const [k, v] of Object.entries(parsed)) {
    if (!(k in map)) map[k] = resolveValue(v);
  }
};

const expandOptionsField = (map, raw) => {
  const trimmed = raw.trim();
  const single = /^'([\s\S]*)'$/.exec(trimmed);
  if (single) {
    mergeParsedEntries(map, parseJsonObject(single[1].replace(/''/g, "'")), String);
    return;
  }
  if (trimmed.startsWith("{")) {
    mergeParsedEntries(map, parseJsonObject(trimmed), String);
    return;
  }
  const fmt = /^\$\{\{\s*format\('((?:[^']|'')*)',\s*([\s\S]+)\)\s*\}\}$/.exec(trimmed);
  if (!fmt) return;
  const args = parseFormatArgs(fmt[2]);
  if (!args) return;
  const template = fmt[1].replace(/''/g, "'").replace(/\{\{/g, "{").replace(/\}\}/g, "}");
  const materialized = template.replace(/\{(\d+)\}/g, (_, idx) =>
    JSON.stringify(`__EXPR_${idx}__`),
  );
  mergeParsedEntries(map, parseJsonObject(materialized), (v) => {
    const placeholder = typeof v === "string" && /^__EXPR_(\d+)__$/.exec(v);
    return placeholder ? `\${{ ${args[Number(placeholder[1])]} }}` : String(v);
  });
};

export const expandOptionsJson = (map) => {
  for (const field of ["leg-options-json", "options-json"]) {
    const raw = map[field];
    if (raw) expandOptionsField(map, raw);
  }
  return map;
};

const stepFields = ({ name, text }) => ({
  name,
  text,
  if: ifOf(text, 8),
  inputs: expandOptionsJson(fields(/^ {8}with:\n((?: {10}.*\n?)+)/m.exec(text)?.[1], 10)),
  env: fields(/^ {8}env:\n((?: {10}.*\n?)+)/m.exec(text)?.[1], 10),
});

export function workflowText(text) {
  const jobs = text.slice(Math.max(0, text.indexOf("\njobs:\n")));
  const ids = [...jobs.matchAll(/^ {2}([\w-]+):$/gm)].map((match) => match[1]);
  const job = (id) => {
    const match = new RegExp(`^ {2}${id}:\\n[\\s\\S]*?(?=^ {2}\\S|(?![\\s\\S]))`, "m").exec(jobs);
    assert.ok(match, `job ${id}`);
    return match[0];
  };
  const jobIf = (id) => ifOf(job(id), 4) || "true";
  const jobInputs = (id) =>
    expandOptionsJson(fields(/^ {4}with:\n((?: {6}.*\n?)+)/m.exec(job(id))?.[1], 6));
  const outputs = (id) => fields(/^ {4}outputs:\n((?: {6}.*\n)+)/m.exec(job(id))?.[1], 6);
  const steps = (jobId) => stepsOf(job(jobId));
  const only = (found, what) => {
    assert.equal(found.length, 1, what);
    return stepFields(found[0]);
  };
  const step = (jobId, stepId) =>
    only(
      steps(jobId).filter((s) => new RegExp(`^ {8}id: ${stepId}$`, "m").test(s.text)),
      `${jobId} step ${stepId}`,
    );
  const stepNamed = (jobId, name) =>
    only(
      steps(jobId).filter((s) => s.name === name),
      `${jobId} step ${name}`,
    );
  return { ids, job, jobIf, jobInputs, outputs, steps, step, stepNamed };
}
