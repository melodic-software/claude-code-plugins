#!/usr/bin/env node
import { readFileSync, writeFileSync } from "node:fs";
import { basename, dirname, isAbsolute, join, resolve } from "node:path";
import process from "node:process";
import { pathToFileURL } from "node:url";

import { lastMessage } from "./last-messages.mjs";

const PASS = "PASS";
const FAIL = "FAIL";
const NOT_COMPARABLE = "NOT COMPARABLE";

const list = (value) => (Array.isArray(value) ? value : []);
const num = (value) => (typeof value === "number" && Number.isFinite(value) ? value : null);
const fixed = (value) => (num(value) === null ? "–" : value.toFixed(2));
const signed = (value) => (num(value) === null ? "–" : `${value >= 0 ? "+" : ""}${value.toFixed(2)}`);
const cell = (text) => String(text).replaceAll(/[\r\n]+/g, " ").replaceAll("|", "\\|").replaceAll("@", "@\u200b");

const readTrace = (path) => {
  try {
    return readFileSync(path, "utf8")
      .split("\n")
      .flatMap((line) => {
        try {
          const value = JSON.parse(line);
          return value && typeof value === "object" ? [value] : [];
        } catch {
          return [];
        }
      });
  } catch {
    return null;
  }
};

const ownSkill = (plugin) => (name) => typeof name === "string" && (plugin ? name.startsWith(`${plugin}:`) : true);

export const slashSkill = (prompt) => (typeof prompt === "string" ? (/^\s*\/([A-Za-z0-9][\w.-]*:[A-Za-z0-9][\w.-]*)/.exec(prompt)?.[1] ?? null) : null);

export const LOAD_COMMAND_FAILED = /Shell command (?:permission check )?failed for pattern/;

/**
 * Whether the run's trace shows a skill's load aborted by its pre-computed command, as
 * run-validity.py's load_failure reads it: a tool_result answering any call but a Skill call
 * only quotes the text, and so does the last message of a run that took a turn.
 */
function hasUserLoadFailure(line, content, blocks) {
  if (line.type !== "user") return false;
  const texts = typeof content === "string" ? [content] : blocks.filter((part) => part?.type === "text" && typeof part.text === "string").map((part) => part.text);
  return texts.some((text) => text.includes("local-command-stderr") && LOAD_COMMAND_FAILED.test(text));
}

function hasSkillLoadFailure(blocks, skillCalls) {
  for (const part of blocks) {
    if (part?.type === "tool_use" && part.name === "Skill") skillCalls.add(part.id);
    else if (part?.type === "tool_result" && skillCalls.has(part.tool_use_id) && LOAD_COMMAND_FAILED.test(JSON.stringify(part.content))) return true;
  }
  return false;
}

export function loadFailed(trace, turns) {
  const skillCalls = new Set();
  for (const line of trace) {
    const content = line.message?.content;
    const blocks = list(content);
    if (hasUserLoadFailure(line, content, blocks) || hasSkillLoadFailure(blocks, skillCalls)) return true;
  }
  return turns === 0 && (lastMessage(trace) ?? "").trimStart().search(LOAD_COMMAND_FAILED) === 0;
}

function traceFiredOwnSkill(trace, skills, own, invoked) {
  const slashed = invoked !== null && own(invoked) && Array.isArray(skills) && skills.includes(invoked);
  if (slashed) return true;
  const calls = trace
    .filter((line) => line.type === "assistant")
    .flatMap((line) => list(line.message?.content))
    .filter((part) => part?.type === "tool_use");
  return calls.some((part) => (part.name === "Skill" ? own(part.input?.skill) : part.name === "Agent" && own(part.input?.subagent_type)));
}

function resolveRunTrace(run, base) {
  if (typeof run?.tracePath !== "string" || !run.tracePath) return null;
  return readTrace(isAbsolute(run.tracePath) ? run.tracePath : resolve(base, run.tracePath));
}

export function health(runs, { plugin, base, invoked = null }) {
  const own = ownSkill(plugin);
  let kept = 0;
  let fired = 0;
  let failed = 0;
  let loaded = null;
  for (const run of runs) {
    const trace = resolveRunTrace(run, base);
    if (!trace) continue;
    kept += 1;
    if (loadFailed(trace, run.turns)) failed += 1;
    const skills = trace.find((line) => line.type === "system" && line.subtype === "init")?.skills;
    if (Array.isArray(skills)) loaded = Boolean(loaded) || skills.some(own);
    if (traceFiredOwnSkill(trace, skills, own, invoked)) fired += 1;
  }
  return { kept, loaded, fired, failed };
}

const CONTEXT_BLOCK = /^context:\s*(?:#.*)?$/;
const CONTEXT_FLOW = /^context:\s*\{(.*)\}\s*(?:#.*)?$/;
const scalar = (text) => {
  const value = text.trim().replace(/^['"]+|['"]+$/g, "");
  return ["", "null", "~"].includes(value) ? null : value;
};
const indent = (line) => line.length - line.trimStart().length;
const continues = (lines, index) => {
  const next = lines.slice(index + 1).find((line) => line.trim() && !line.trimStart().startsWith("#"));
  return next !== undefined && indent(next) > indent(lines[index]);
};

function matchContextBlockLine(line, lines, index, blockKey) {
  const found = blockKey.exec(line);
  if (!found) return undefined;
  const value = scalar(found[1]);
  return value === null && continues(lines, index) ? null : value;
}

function stepContextLine({ line, lines, index, inContext, blockKey, flowKey }) {
  const flow = CONTEXT_FLOW.exec(line);
  if (flow) {
    const found = flowKey.exec(flow[1]);
    return found ? { done: true, value: scalar(found[1]) } : { done: false, inContext: false };
  }
  if (CONTEXT_BLOCK.test(line)) return { done: false, inContext: true };
  if (!["", " ", "\t", "#"].includes(line.slice(0, 1))) return { done: false, inContext: false };
  if (!inContext) return { done: false, inContext: false };
  const matched = matchContextBlockLine(line, lines, index, blockKey);
  return matched === undefined ? { done: false, inContext: true } : { done: true, value: matched };
}

export function contextValue(text, key) {
  if (typeof text !== "string" || !new RegExp(`^[^#\\n]*${key}`, "m").test(text)) return null;
  const blockKey = new RegExp(`^\\s+${key}:\\s*(.*?)\\s*(?:#.*)?$`);
  const flowKey = new RegExp(`\\b${key}:\\s*([^,}]*)`);
  const lines = text.split(/\r\n|\r|\n/);
  let inContext = false;
  for (const [index, line] of lines.entries()) {
    const step = stepContextLine({ line, lines, index, inContext, blockKey, flowKey });
    if (step.done) return step.value;
    inContext = step.inContext;
  }
  return null;
}

const caseFileReader = (file) => (result, base) => (dir) => {
  const root = result?.suite?.root;
  if (typeof root !== "string" || !root || typeof dir !== "string" || !dir || (!isAbsolute(root) && !base)) {
    return null;
  }
  try {
    return readFileSync(join(isAbsolute(root) ? root : resolve(base, root), dir, file), "utf8");
  } catch {
    return null;
  }
};
export const caseYamlReader = caseFileReader("case.yaml");
const promptReader = caseFileReader("prompt.md");

/** The description line `measure-invocation.sh emit-plugin-eval` writes into each probe case. */
const PROBE = /^description: invocation probe ([A-Za-z0-9:_-]+) \S+ \((train|validation), expect_trigger=(true|false)\)$/m;
const RUN_CAP = /^(?:exit \d+: )?(?:Reached maximum number of turns \(\d+\)|timed out after \d+s)\.?$/;

/** Whether the run fired the probed skill, or null when an error other than its turn or time cap, or a missing grader result, leaves that unknown. */
function probeFired(run, expected) {
  const cut = run?.error !== null && run?.error !== undefined && !RUN_CAP.test(String(run.error).trim());
  const passed = list(run?.graders).find((g) => g?.name === (expected ? "skill-fired" : "skill-quiet"))?.passed;
  return cut || typeof passed !== "boolean" ? null : passed === expected;
}

const rate = (runs) => {
  const fired = runs.filter(Boolean).length;
  return runs.length === 0 ? "–" : `${fired}/${runs.length} (${((100 * fired) / runs.length).toFixed(0)}%)`;
};

/** Markdown lines with how often each probed skill fired, per split, over the with-arm runs; [] when no case is a probe. */
function probeRates(result, { base, redact }) {
  const promptOf = promptReader(result, base);
  const rows = new Map();
  for (const c of redact ? [] : list(result.cases)) {
    const [, skill, split, expect] = PROBE.exec(promptOf(c?.dir) ?? "") ?? [];
    if (skill) {
      const label = `${cell(skill)} | ${split}`;
      const row = rows.get(label) ?? { should: [], shouldNot: [], unread: 0 };
      const fired = list(c?.arms?.with).map((run) => probeFired(run, expect === "true"));
      const read = fired.filter((value) => value !== null);
      row[expect === "true" ? "should" : "shouldNot"].push(...read);
      row.unread += fired.length - read.length;
      rows.set(label, row);
    }
  }
  if (rows.size === 0) {
    return [];
  }
  return [
    "Invocation probe fire rates, with-arm runs:",
    "",
    "| Skill | Split | Fired when it should | Fired when it should not | Unread runs |",
    "|---|---|---|---|---|",
    ...[...rows].sort(([x], [y]) => x.localeCompare(y)).map(([label, r]) => `| ${label} | ${rate(r.should)} | ${rate(r.shouldNot)} | ${r.unread} |`),
    "",
    ...(result.partial ? ["The suite did not finish, so these rates leave out the cases that did not run.", ""] : []),
  ];
}

function caseNotComparableReason({ result, c, row, runs, twoArm, singleArm, said }) {
  if (result.partial) return `the suite did not finish (partial: ${said(result.partialReason ?? "no reason given")})`;
  const errored = runs.find(({ run }) => run?.error !== null && run?.error !== undefined);
  if (errored) return `${errored.arm}-arm run ${errored.n} errored: ${said(errored.run.error)}`;
  const skipped = runs.find(({ run }) => run?.skippedPaidGraders);
  if (skipped) return `${skipped.arm}-arm run ${skipped.n} skipped its paid graders`;
  if (runs.length === 0) return "the case holds no runs";
  if (twoArm && !singleArm && row.delta === null) return "the arms are not comparable: the case carries no delta";
  if (row.score === null) return "the case carries no score";
  return null;
}

function verdictForCase({ c, index, result, twoArm, threshold, redact, caseYaml, said }) {
  const name = redact ? `case ${index + 1}` : (c?.name ?? c?.dir ?? `case ${index + 1}`);
  const aggregates = c?.aggregates ?? {};
  const row = { name, score: num(aggregates.score), without: num(aggregates.scoreWithout), delta: num(aggregates.delta) };
  const runs = Object.entries(c?.arms ?? {}).flatMap(([arm, rows]) => list(rows).map((run, i) => ({ arm, n: i + 1, run })));
  const singleArm = twoArm && !Object.hasOwn(c?.arms ?? {}, "without") && contextValue(caseYaml(c?.dir), "history_file") !== null;
  const nonComparable = caseNotComparableReason({ result, c, row, runs, twoArm, singleArm, said });
  if (nonComparable !== null) return { ...row, verdict: NOT_COMPARABLE, reason: nonComparable, score: null, without: null, delta: null };
  const scored = `score ${fixed(row.score)} against threshold ${fixed(threshold)}`;
  const indicators = list(c?.arms?.with).flatMap((run) => list(run?.graders).filter((g) => Object.is(g?.scored, false)));
  const shown = indicators.length ? indicators.filter((g) => Object.is(g?.passed, true)).length / indicators.length : 1;
  if (row.score >= threshold && shown < threshold) {
    const missed = [...new Set(indicators.filter((g) => !Object.is(g?.passed, true)).map((g) => String(g?.name)))].join(", ");
    return { ...row, verdict: FAIL, reason: `${scored}, but its unscored with-arm graders passed ${fixed(shown)} (${said(missed)})` };
  }
  return { ...row, verdict: row.score >= threshold ? PASS : FAIL, reason: singleArm ? `ran single-arm by design (context.history_file), so no delta: ${scored}` : scored };
}

export function verdicts(result, { redact = false, caseYaml = () => null } = {}) {
  const said = (text) => (redact ? "(redacted)" : text);
  const twoArm = result.suite?.ablation !== "none";
  const threshold = num(result.suite?.threshold) ?? 1;
  return list(result.cases).map((c, index) => verdictForCase({ c, index, result, twoArm, threshold, redact, caseYaml, said }));
}

function formatHealthBullet({ c, rowName, owner, base, redact }) {
  const runs = list(c?.arms?.with);
  const invoked = slashSkill(c?.promptMarkdown);
  const h = health(runs, { plugin: owner, base, invoked });
  const loaded = h.loaded === null ? "unknown (no kept trace lists skills)" : !h.loaded ? "no" : h.failed ? "failed" : "yes";
  const aborted = h.failed ? `; its pre-computed command failed in ${h.failed} of ${h.kept} runs with a kept trace` : "";
  const how = invoked && ownSkill(owner)(invoked) ? `; the prompt slash-invokes ${redact ? "a plugin skill" : cell(invoked)}` : "";
  const fired = h.kept === 0 ? `no kept trace of ${runs.length} runs` : `fired in ${h.fired} of ${h.kept} runs with a kept trace (${runs.length} runs${how})`;
  return `- ${cell(rowName)}: skill loaded: ${loaded}${aborted}; ${fired}`;
}

const EFFORT_TOKEN = /^(?:low|medium|high|xhigh|max|unset|default)$/;

function validEffort(raw) {
  if (typeof raw !== "string") return null;
  const trimmed = raw.trim();
  return EFFORT_TOKEN.test(trimmed) ? trimmed : null;
}

function readRecordedEffort(base) {
  if (typeof base !== "string" || !base) return null;
  try {
    return validEffort(readFileSync(join(base, "effort"), "utf8"));
  } catch {
    return null;
  }
}

function resolveEffort(result, effort, base) {
  for (const candidate of [effort, readRecordedEffort(base), result.effort, result.suite?.effort]) {
    const clean = validEffort(candidate);
    if (clean) return clean;
  }
  return null;
}

function formatSummaryMeta(result, effort, base) {
  const costText = num(result.costUsd) === null ? "unknown" : `${result.costUsd.toFixed(2)} USD (list-price estimate)`;
  const resolvedEffort = resolveEffort(result, effort, base);
  const effortText = resolvedEffort ? `, effort ${cell(resolvedEffort)}` : "";
  return `Claude Code ${cell(result.claudeVersion ?? "unknown")}, model ${cell(result.suite?.modelOverride ?? "unknown")}, judge ${cell(result.suite?.judgeModel ?? "unknown")}, ablation ${cell(result.suite?.ablation ?? "with-without")}, threshold ${fixed(num(result.suite?.threshold) ?? 1)}${effortText}, cost ${costText}.`;
}

function resolveOverallVerdict(rows) {
  if (rows.length === 0 || rows.some((r) => r.verdict === NOT_COMPARABLE)) return NOT_COMPARABLE;
  return rows.some((r) => r.verdict === FAIL) ? FAIL : PASS;
}

export function summarize(result, { plugin, base, effort, redact = false, caseYaml = caseYamlReader(result, base) }) {
  const rows = verdicts(result, { redact, caseYaml });
  const owner = plugin || (typeof result.suite?.root === "string" ? basename(result.suite.root) : "");
  const lines = [
    `### Plugin eval: ${cell(owner || "unknown plugin")}`,
    "",
    formatSummaryMeta(result, effort, base),
    "",
    "| Case | With | Without | Delta | Verdict |",
    "|---|---|---|---|---|",
    ...rows.map((r) => `| ${cell(r.name)} | ${fixed(r.score)} | ${fixed(r.without)} | ${signed(r.delta)} | ${r.verdict}: ${cell(r.reason)} |`),
    "",
    "Health, with-arm runs:",
    "",
    ...list(result.cases).map((c, index) => formatHealthBullet({ c, rowName: rows[index].name, owner, base, redact })),
    "",
    ...probeRates(result, { base, redact }),
  ];
  const overall = resolveOverallVerdict(rows);
  if (rows.length === 0) lines.push("The result holds no case.", "");
  lines.push(`Result: ${overall}`);
  const failing = rows.filter((r) => r.verdict !== PASS).map((r) => `${r.verdict}: ${r.name} (${r.reason})`);
  const message = rows.length === 0 ? "the result holds no case" : failing.join("; ");
  const annotation = overall === PASS ? "" : `::error title=${property(`Plugin eval verdict: ${owner || "unknown plugin"}`)}::${data(`${overall}. ${message}`)}`;
  return { text: lines.join("\n"), result: overall, annotation };
}

const data = (text) => String(text).replace(/%/g, "%25").replace(/\r/g, "%0D").replace(/\n/g, "%0A");
const property = (text) => data(text).replace(/:/g, "%3A").replace(/,/g, "%2C");

function parseSummarizeArgs(args) {
  const redact = args.includes("--redact");
  let argv = args.filter((arg) => arg !== "--redact");
  const at = argv.indexOf("--annotation");
  const annotationFile = at === -1 ? null : argv[at + 1];
  if (at !== -1) argv = [...argv.slice(0, at), ...argv.slice(at + 2)];
  const [file, flag, plugin] = argv;
  if (!file || (flag !== undefined && (flag !== "--plugin" || !plugin)) || argv.length > 3 || (at !== -1 && !annotationFile)) {
    return null;
  }
  return { file, plugin, redact, annotationFile };
}

export function main(args = process.argv.slice(2)) {
  const parsed = parseSummarizeArgs(args);
  if (!parsed) {
    console.error("usage: summarize.mjs <results.json> [--plugin <name>] [--redact] [--annotation <file>]");
    return 2;
  }
  const { file, plugin, redact, annotationFile } = parsed;
  let result;
  try {
    result = JSON.parse(readFileSync(file, "utf8"));
  } catch (error) {
    console.error(`summarize: cannot read ${file}: ${error.message}`);
    return 2;
  }
  if (!result || typeof result !== "object") {
    console.error(`summarize: ${file} is not a result document`);
    return 2;
  }
  const { text, result: verdict, annotation } = summarize(result, { plugin, base: dirname(resolve(file)), redact });
  console.log(text);
  if (annotationFile) writeFileSync(annotationFile, annotation ? `${annotation}\n` : "");
  return verdict === PASS ? 0 : 1;
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? "").href) {
  process.exitCode = main();
}
