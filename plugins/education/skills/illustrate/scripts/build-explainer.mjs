#!/usr/bin/env node
import { existsSync as _existsSync } from "node:fs";
import { dirname as _dirname, join as _join } from "node:path";
import { fileURLToPath as _fileURLToPath, pathToFileURL as _pathToFileURL } from "node:url";

function _findPluginRoot(fromUrl) {
  let dir = _dirname(_fileURLToPath(fromUrl));
  while (!_existsSync(_join(dir, ".claude-plugin", "plugin.json"))) {
    const parent = _dirname(dir);
    if (parent === dir) throw new Error(`Could not locate plugin root from ${fromUrl}`);
    dir = parent;
  }
  return dir;
}
const _PLUGIN_ROOT = _findPluginRoot(import.meta.url);
const _pluginPath = (rel) => _join(_PLUGIN_ROOT, rel);
const _pluginUrl = (rel) => _pathToFileURL(_pluginPath(rel));

import { mkdirSync, readFileSync, realpathSync, rmSync, writeFileSync } from "node:fs";
import { basename, dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const { escapeHtml } = await import(_pluginUrl("lib/html-escape.mjs").href);
const { asText, readBrandingOption, readTokensCss, rows, textList } = await import(_pluginUrl("lib/page-kit.mjs").href);
const { buildView, pruneViews, validateView, ViewBuildError } = await import(_pluginUrl("lib/view-builder.mjs").href);
const { findRoot, resolveBranding } = await import(_pluginUrl("lib/view-settings.mjs").href);

const TEMPLATE = new URL("../templates/explainer.html", import.meta.url);
const BRAND_CSS = [
  ".rv-brand { display: inline-flex; align-items: center; gap: 0.5rem; margin-right: auto; }",
  ".rv-brand svg { height: 1.5rem; width: auto; display: block; }",
  ".rv-brand-mark { display: inline-block; width: 1.5rem; height: 1.5rem; background-size: contain; background-repeat: no-repeat; background-position: center; }",
  ".rv-brand-label { font-family: var(--sans); font-weight: 600; font-size: 0.95rem; color: var(--fg); }",
].join("\n");

function applyBranding(template, brandingOption = null) {
  const tokens = readTokensCss();
  const branding = resolveBranding({ userConfig: readBrandingOption(brandingOption), projectRoot: findRoot() });
  for (const notice of branding.notices) {
    process.stderr.write(`notice: ${notice.text}\n`);
  }
  const logo = branding?.logo;
  const parts = [];
  if (logo?.kind === "svg" && logo.svg) {
    parts.push(logo.svg);
  } else if (logo?.kind === "image") {
    parts.push(`<span class="rv-brand-mark rv-logo" role="img" aria-label="${escapeHtml(logo.label || "Brand logo")}"></span>`);
  }
  if (logo?.label) {
    parts.push(`<span class="rv-brand-label">${escapeHtml(logo.label)}</span>`);
  }
  const slot = parts.length ? `<div class="rv-brand">${parts.join("")}</div>` : "";
  const extraCss = [slot ? BRAND_CSS : "", branding?.css ?? ""].filter(Boolean).join("\n");
  let out = template.replace(/<style>\s*/i, (open) => `${open}${tokens}\n`);
  if (extraCss) out = out.replace(/<\/style>/i, (close) => `\n${extraCss}\n${close}`);
  if (slot) out = out.replace(/<div class="rv-bar">/i, (bar) => `${bar}${slot}`);
  return out;
}

const FLOW_ROW_MAX = 4;
const LABEL_MAX = 40;
const KINDS = ["flow", "stack", "hub", "timeline", "compare", "before-after"];
const SLUG = /^[a-z0-9-]+$/;
const COMPARE_MIN = 2;
const COMPARE_MAX = 4;

function capLabel(label) {
  const chars = [...label];
  if (chars.length <= LABEL_MAX) return label;
  const head = chars.slice(0, LABEL_MAX);
  const space = head.findLastIndex((char) => /\s/.test(char));
  const kept = space > 0 ? head.slice(0, space) : head.slice(0, LABEL_MAX - 1);
  return `${kept.join("").trimEnd()}…`;
}

const EMPTY = { flow: [], flowcol: [], stack: [], center: "", branches: [], points: [], columns: [], before: [], after: [] };

function shape(diagram, d, warnings) {
  const name = `diagram ${d + 1}`;
  const kind = [undefined, null, ""].includes(diagram.kind) ? "flow" : diagram.kind;
  if (!KINDS.includes(kind)) {
    throw new Error(`${name}: unknown kind ${JSON.stringify(kind)}; use one of ${KINDS.join(", ")}`);
  }
  const cut = (text, where) => {
    const label = capLabel(text);
    if (label !== text) {
      warnings.push(
        `${name} ${where}: label of ${[...text].length} characters cut to ${LABEL_MAX}; put the detail in the diagram's text lines`,
      );
    }
    return label;
  };
  const labels = (value, where) => textList(value).map((text, n) => cut(text, `${where} ${n + 1}`));
  if (kind === "flow" || kind === "stack") {
    const steps = labels(diagram.steps, "step");
    if (kind === "stack") return { ...EMPTY, stack: steps };
    return steps.length > FLOW_ROW_MAX ? { ...EMPTY, flowcol: steps } : { ...EMPTY, flow: steps };
  }
  if (kind === "hub") {
    const center = asText(diagram.center);
    return { ...EMPTY, center: cut(center, "center"), branches: labels(diagram.branches, "branch") };
  }
  if (kind === "timeline") {
    const points = rows(diagram.points)
      .map((point) => ({ when: asText(point.when), label: asText(point.label) }))
      .filter((point) => point.when !== "" || point.label !== "")
      .map((point, n) => ({ when: point.when, label: cut(point.label, `point ${n + 1}`) }));
    return { ...EMPTY, points };
  }
  if (kind === "compare") {
    const columns = rows(diagram.columns)
      .map((column) => ({ heading: asText(column.heading), items: textList(column.items) }))
      .filter((column) => column.heading !== "" || column.items.length > 0)
      .map((column, c) => ({
        heading: column.heading,
        items: column.items.map((item, n) => cut(item, `column ${c + 1} item ${n + 1}`)),
      }));
    if (columns.length < COMPARE_MIN || columns.length > COMPARE_MAX) {
      throw new Error(`${name}: compare needs ${COMPARE_MIN} to ${COMPARE_MAX} columns, got ${columns.length}`);
    }
    return { ...EMPTY, columns };
  }
  return { ...EMPTY, before: labels(diagram.before, "before"), after: labels(diagram.after, "after") };
}

function normalize(model, warnings = []) {
  const source = model && typeof model === "object" ? model : {};
  return {
    title: asText(source.title) || "Explainer",
    summary: textList(source.summary),
    diagrams: rows(source.diagrams).map((diagram, d) => ({
      heading: asText(diagram.heading),
      ...shape(diagram, d, warnings),
      caption: asText(diagram.caption),
      text: textList(diagram.text),
    })),
    terms: rows(source.terms)
      .filter((row) => asText(row.term) !== "")
      .map((row) => ({ term: asText(row.term), plain: asText(row.plain) })),
    sources: textList(source.sources),
  };
}

function explainerPage(data, { brandingOption = null } = {}) {
  return buildView({
    profile: "interactive",
    template: applyBranding(readFileSync(TEMPLATE, "utf8"), brandingOption),
    data,
    title: data.title,
  });
}

/**
 * @param {Record<string, unknown>} model
 * @returns {string} the validated interactive page
 */
export function buildExplainerPage(model, opts = {}) {
  return explainerPage(normalize(model), opts);
}

const md = (value) =>
  asText(value)
    .replace(/\s+/g, " ")
    .trim()
    .replaceAll("\\", "\\\\")
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll("[", "\\[")
    .replaceAll("]", "\\]");

const cell = (value) => md(value).replaceAll("|", "\\|");

const bullets = (items) => items.map((item) => `- ${md(item)}`);

function table(columns) {
  const depth = Math.max(0, ...columns.map((column) => column.items.length));
  const line = (cells) => `| ${cells.join(" | ")} |`;
  return [
    line(columns.map((column) => cell(column.heading))),
    line(columns.map(() => "---")),
    ...Array.from({ length: depth }, (_, n) => line(columns.map((column) => cell(column.items[n] ?? "")))),
  ];
}

const MERMAID_ENTITIES = { "#": "#35;", '"': "#quot;", "%": "#37;", "&": "#amp;", "<": "#lt;", ">": "#gt;" };
const mermaidLabel = (value) =>
  asText(value)
    .replace(/\s+/g, " ")
    .replace(/[`\p{C}]/gu, "")
    .replace(/ {2,}/g, " ")
    .trim()
    .replace(/[#"%&<>]/g, (char) => MERMAID_ENTITIES[char]) || " ";

function mermaid(diagram) {
  let count = 0;
  const lines = [];
  const node = (label, indent = "    ") => {
    count += 1;
    lines.push(`${indent}n${count}["${mermaidLabel(label)}"]`);
    return `n${count}`;
  };
  const chain = (labels, link) => {
    const ids = labels.map((label) => node(label));
    if (ids.length > 1) lines.push(`    ${ids.join(` ${link} `)}`);
  };
  const group = (id, title, items) => {
    lines.push(`    subgraph ${id}["${mermaidLabel(title)}"]`);
    for (const item of items) node(item, "        ");
    lines.push("    end");
  };
  let direction = "LR";
  if (diagram.flow.length) chain(diagram.flow, "-->");
  if (diagram.flowcol.length) {
    direction = "TB";
    chain(diagram.flowcol, "-->");
  }
  if (diagram.stack.length) {
    direction = "TB";
    chain(diagram.stack, "---");
  }
  if (diagram.center || diagram.branches.length) {
    const center = diagram.center ? node(diagram.center) : null;
    const branches = diagram.branches.map((branch) => node(branch));
    if (center) for (const branch of branches) lines.push(`    ${center} --> ${branch}`);
  }
  if (diagram.points.length) {
    direction = "TB";
    chain(
      diagram.points.map((point) => [point.when, point.label].filter(Boolean).join(": ")),
      "-->",
    );
  }
  for (const [c, column] of diagram.columns.entries()) group(`s${c + 1}`, column.heading, column.items);
  if (diagram.before.length) group("s1", "Before", diagram.before);
  if (diagram.after.length) group("s2", "After", diagram.after);
  if (diagram.before.length && diagram.after.length) lines.push("    s1 --> s2");
  return lines.length ? ["```mermaid", `flowchart ${direction}`, ...lines, "```"] : null;
}

function explainerRecord(view) {
  const out = [`# ${md(view.title)}`, ""];
  for (const line of view.summary) out.push(md(line), "");
  for (const diagram of view.diagrams) {
    out.push(`## ${md(diagram.heading) || "Diagram"}`, "");
    const flow = [...diagram.flow, ...diagram.flowcol];
    if (flow.length) out.push(flow.map(md).join(" → "), "");
    if (diagram.stack.length) out.push(...bullets(diagram.stack), "");
    if (diagram.center) out.push(md(diagram.center), "");
    if (diagram.branches.length) out.push(...bullets(diagram.branches), "");
    if (diagram.points.length) {
      out.push(...diagram.points.map((point) => `- ${[point.when, point.label].filter(Boolean).map(md).join(": ")}`), "");
    }
    if (diagram.columns.length) out.push(...table(diagram.columns), "");
    if (diagram.before.length) out.push("Before:", "", ...bullets(diagram.before), "");
    if (diagram.after.length) out.push("After:", "", ...bullets(diagram.after), "");
    const drawing = mermaid(diagram);
    if (drawing) out.push(...drawing, "");
    if (diagram.caption) out.push(`**${md(diagram.caption)}**`, "");
    for (const line of diagram.text) out.push(md(line), "");
  }
  if (view.terms.length) {
    out.push("## Words used here", "", ...view.terms.map((row) => `- **${md(row.term)}**: ${md(row.plain)}`), "");
  }
  if (view.sources.length) {
    out.push("## Where this came from", "", ...bullets(view.sources), "");
  }
  return `${out.join("\n").trimEnd()}\n`;
}

/**
 * @param {Record<string, unknown>} model
 * @returns {string} the markdown record
 */
export function buildExplainerRecord(model) {
  return explainerRecord(normalize(model));
}

function invokedDirectly() {
  try {
    return Boolean(process.argv[1]) && realpathSync(process.argv[1]) === realpathSync(fileURLToPath(import.meta.url));
  } catch {
    return false;
  }
}

function realTarget(path) {
  const parts = [];
  let dir = resolve(path);
  for (;;) {
    try {
      return join(realpathSync(dir), ...parts);
    } catch {
      if (dirname(dir) === dir) return resolve(path);
      parts.unshift(basename(dir));
      dir = dirname(dir);
    }
  }
}

function write(path, text) {
  mkdirSync(dirname(path), { recursive: true });
  writeFileSync(path, text);
  return `wrote ${path}\n`;
}

function main(args) {
  const usage =
    "usage: build-explainer.mjs --out-dir <dir> [--format page|markdown] [--branding-option <value>] --model <model.json> | --record <out.md> [--page <out.html>] [--branding-option <value>] [--model <model.json> | < model.json] | --check <page.html>";
  const opts = {};
  for (let i = 0; i < args.length; i += 2) {
    const flag = args[i];
    const value = args[i + 1];
    if (!["--record", "--page", "--check", "--model", "--out-dir", "--format", "--branding-option"].includes(flag) || value === undefined || (value === "" && flag !== "--branding-option")) return [2, "", usage];
    opts[flag.slice(2)] = value;
  }
  if (opts.check) {
    if (args.length > 2) return [2, "", usage];
    let html;
    try {
      html = readFileSync(opts.check, "utf8");
    } catch (error) {
      return [2, "", error.message];
    }
    const verdict = validateView(html);
    return verdict.ok ? [0, "ok\n", ""] : [1, "", verdict.failures.join(",")];
  }
  if (opts["out-dir"] ? opts.record || opts.page : opts.format) return [2, "", usage];
  if (opts.format && !["page", "markdown"].includes(opts.format)) return [2, "", usage];
  if (!opts.record && !opts["out-dir"]) return [2, "", usage];
  let model;
  try {
    model = JSON.parse(readFileSync(opts.model ?? 0, "utf8"));
  } catch (error) {
    return [2, "", error.code ? `cannot read the model (${error.message})` : `invalid JSON (${error.message})`];
  }
  if (!model || typeof model !== "object" || Array.isArray(model)) {
    return [2, "", "JSON root must be an object"];
  }
  let managedViewDir = null;
  if (opts["out-dir"]) {
    const slug = model.slug;
    if (typeof slug !== "string" || !SLUG.test(slug)) {
      return [2, "", "the model's slug must match ^[a-z0-9-]+$ (lowercase letters, digits and hyphens)"];
    }
    opts.record = join(opts["out-dir"], "records", `${slug}.md`);
    if (opts.format !== "markdown") {
      managedViewDir = join(opts["out-dir"], "views");
      opts.page = join(managedViewDir, `${slug}.html`);
    }
  }
  if (opts.page && dirname(realTarget(opts.record)) === dirname(realTarget(opts.page))) {
    return [2, "", "--page and --record must not share a directory; keep HTML views away from the markdown record"];
  }
  try {
    const warnings = [];
    const view = normalize(model, warnings);
    const page = opts.page ? explainerPage(view, { brandingOption: opts["branding-option"] ?? null }) : null;
    let out = write(opts.record, explainerRecord(view));
    if (page !== null) {
      try {
        out += write(opts.page, page);
        if (managedViewDir !== null) {
          pruneViews(managedViewDir, { keepPaths: [opts.page] });
        }
      } catch (error) {
        rmSync(opts.record, { force: true });
        throw error;
      }
    }
    return [0, out, warnings.join("\n")];
  } catch (error) {
    return [error instanceof ViewBuildError ? 1 : 2, "", error.message];
  }
}

if (invokedDirectly()) {
  const [code, out, err] = main(process.argv.slice(2));
  if (out) process.stdout.write(out);
  for (const line of err ? err.split("\n") : []) process.stderr.write(`build-explainer: ${line}\n`);
  process.exitCode = code;
}
