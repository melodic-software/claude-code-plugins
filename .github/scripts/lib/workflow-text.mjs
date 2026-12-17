import assert from "node:assert/strict";

const fields = (block, indent) => {
  const map = {};
  for (const [, name, value] of (block ?? "").matchAll(new RegExp(`^ {${indent}}([\\w-]+): (.*)$`, "gm"))) map[name] = value;
  return map;
};

export const ifOf = (block, indent) => {
  const match = new RegExp(`^ {${indent}}if: (?:>-\\n((?: {${indent + 2}}.*(?:\\n|$))+)|(.*)$)`, "m").exec(block);
  return match?.[1]?.replace(/\s+/g, " ").trim() ?? match?.[2] ?? "";
};

export const stepsOf = (jobBlock) =>
  jobBlock
    .split(/\n(?= {6}- name: )/)
    .slice(1)
    .map((text) => ({ name: /^ {6}- name: (.*)$/m.exec(text)[1], text: text.replace(/\s*(?:\n {6}#.*)*\s*$/, "\n") }));

const parseFormatArgs = (raw) => {
  const args = [];
  let i = 0;
  while (i < raw.length) {
    while (i < raw.length && /[\s,]/.test(raw[i])) i += 1;
    if (!raw.startsWith("toJSON(", i)) return null;
    i += "toJSON(".length;
    const start = i;
    let depth = 1;
    let inQuote = false;
    while (i < raw.length && depth > 0) {
      const ch = raw[i];
      if (inQuote) {
        if (ch === "'" && raw[i + 1] === "'") i += 1;
        else if (ch === "'") inQuote = false;
      } else if (ch === "'") inQuote = true;
      else if (ch === "(") depth += 1;
      else if (ch === ")") depth -= 1;
      i += 1;
    }
    if (depth !== 0) return null;
    args.push(raw.slice(start, i - 1).trim());
  }
  return args;
};

const expandOptionsJson = (map) => {
  const raw = map["options-json"];
  if (!raw) return map;
  const trimmed = raw.trim();
  const single = /^'([\s\S]*)'$/.exec(trimmed);
  if (single) {
    try {
      const parsed = JSON.parse(single[1].replace(/''/g, "'"));
      if (parsed && typeof parsed === "object" && !Array.isArray(parsed)) {
        for (const [k, v] of Object.entries(parsed)) if (!(k in map)) map[k] = String(v);
      }
    } catch {}
    return map;
  }
  const fmt = /^\$\{\{\s*format\('((?:[^']|'')*)',\s*([\s\S]+)\)\s*\}\}$/.exec(trimmed);
  if (!fmt) return map;
  const args = parseFormatArgs(fmt[2]);
  if (!args) return map;
  const template = fmt[1].replace(/''/g, "'").replace(/\{\{/g, "{").replace(/\}\}/g, "}");
  const materialized = template.replace(/\{(\d+)\}/g, (_, idx) => JSON.stringify(`__EXPR_${idx}__`));
  try {
    const parsed = JSON.parse(materialized);
    if (parsed && typeof parsed === "object" && !Array.isArray(parsed)) {
      for (const [k, v] of Object.entries(parsed)) {
        if (k in map) continue;
        const placeholder = typeof v === "string" && /^__EXPR_(\d+)__$/.exec(v);
        map[k] = placeholder ? `\${{ ${args[Number(placeholder[1])]} }}` : String(v);
      }
    }
  } catch {}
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
  const outputs = (id) => fields(/^ {4}outputs:\n((?: {6}.*\n)+)/m.exec(job(id))?.[1], 6);
  const steps = (jobId) => stepsOf(job(jobId));
  const only = (found, what) => {
    assert.equal(found.length, 1, what);
    return stepFields(found[0]);
  };
  const step = (jobId, stepId) => only(steps(jobId).filter((s) => new RegExp(`^ {8}id: ${stepId}$`, "m").test(s.text)), `${jobId} step ${stepId}`);
  const stepNamed = (jobId, name) => only(steps(jobId).filter((s) => s.name === name), `${jobId} step ${name}`);
  return { ids, job, jobIf, outputs, steps, step, stepNamed };
}
