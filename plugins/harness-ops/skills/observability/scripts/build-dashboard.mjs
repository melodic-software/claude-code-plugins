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
import { readFileSync, realpathSync } from "node:fs";
import { resolve } from "node:path";
import { fileURLToPath } from "node:url";

const {
  escapeHtml,
  stampPage,
  validateRenderedPage,
} = await import(_pluginUrl("lib/html-escape.mjs").href);
const { managedSettingsFiles, OptionsError, readOperatorOptions, resolveInstall } = await import(_pluginUrl("lib/plugin-options.mjs").href);
const { findRoot, resolveBranding } = await import(_pluginUrl("lib/view-settings.mjs").href);

const PLUGIN_ROOT = resolve(fileURLToPath(new URL("../../..", import.meta.url)));
const TOKENS_URL = _pluginUrl("reference/html-tokens.css");
const REPORT_BRAND_CSS = [
  ".rv-bar { display: flex; flex-wrap: wrap; align-items: center; gap: 0.5rem; margin-bottom: 1rem; }",
  ".rv-brand-mark { margin: 0; display: inline-block; width: 1.5rem; height: 1.5rem; background-size: contain; background-repeat: no-repeat; background-position: center; }",
  ".rv-brand-label { margin: 0; font-family: var(--sans); font-weight: 600; font-size: 0.95rem; color: var(--fg); }",
].join("\n");

function readBrandingOption(explicitOption) {
  if (typeof explicitOption === "string" && explicitOption !== "" && !/^\$\{user_config\./.test(explicitOption)) {
    return explicitOption;
  }
  if (process.env.CLAUDE_PLUGIN_OPTION_BRANDING) {
    return process.env.CLAUDE_PLUGIN_OPTION_BRANDING;
  }
  try {
    return readOperatorOptions(resolveInstall(PLUGIN_ROOT), managedSettingsFiles(), ["branding"]).branding?.value ?? null;
  } catch (err) {
    if (err instanceof OptionsError) {
      process.stderr.write(`notice: branding userConfig: ${err.message}\n`);
      return null;
    }
    throw err;
  }
}

function reportBranding({ brandingOption = null } = {}) {
  const tokens = readFileSync(TOKENS_URL, "utf8").replace(/\r\n?/g, "\n").replace(/^(?:\s*\/\*[\s\S]*?\*\/\s*)+/, "").trim();
  const branding = resolveBranding({ userConfig: readBrandingOption(brandingOption), projectRoot: findRoot() });
  for (const notice of branding.notices) {
    process.stderr.write(`notice: ${notice.text}\n`);
  }
  const logo = branding?.logo;
  const parts = [];
  if (logo?.kind === "image") {
    parts.push(`<p class="rv-brand-mark rv-logo" title="${escapeHtml(logo.label || "Brand logo")}"></p>`);
  } else if (logo?.kind === "svg") {
    process.stderr.write("notice: branding logo: static report pages embed PNG or JPEG logos only; SVG logo omitted\n");
  }
  if (logo?.label) {
    parts.push(`<p class="rv-brand-label">${escapeHtml(logo.label)}</p>`);
  }
  const barHtml = parts.length ? `<section class="rv-bar">${parts.join("")}</section>\n` : "";
  const extraCss = [barHtml ? REPORT_BRAND_CSS : "", branding?.css ?? ""].filter(Boolean).join("\n");
  return { styleBlock: [tokens, CSS, extraCss].filter(Boolean).join("\n"), barHtml };
}

const CSS = `
@media (prefers-reduced-motion: reduce) {
  * { animation: none !important; transition: none !important; }
}
body {
  margin: 0 auto;
  max-width: 960px;
  padding: 2rem 1.25rem 4rem;
  background: var(--bg);
  color: var(--fg);
  font-family: var(--sans);
  line-height: 1.55;
}
h1, h2, h3 { font-family: var(--serif); font-weight: 600; }
table { border-collapse: collapse; width: 100%; }
th, td { text-align: left; border-bottom: 1px solid var(--gray-300); padding: 0.45rem 0.5rem; vertical-align: top; }
code { font-family: var(--mono); }
.muted { color: var(--muted); }
summary:focus-visible { outline: 3px solid var(--focus); outline-offset: 2px; border-radius: 2px; }
`.trim();

function asText(value) {
  if (typeof value === "string") return value;
  if (typeof value === "number" || typeof value === "boolean") return String(value);
  return "";
}

function asList(value) {
  return Array.isArray(value) ? value : [];
}

function e(value) {
  return escapeHtml(asText(value));
}

function texts(value) {
  return asList(value)
    .map(asText)
    .filter((item) => item !== "");
}

function objects(value) {
  return asList(value).filter((row) => row && typeof row === "object" && !Array.isArray(row));
}

function numbered(value) {
  const items = texts(value);
  if (items.length === 0) return "<p>None.</p>";
  return `<ol>${items.map((item) => `<li>${e(item)}</li>`).join("")}</ol>`;
}

function metricRows(metrics) {
  const rows = objects(metrics);
  if (rows.length === 0) return "<tr><td>None.</td><td></td><td></td></tr>";
  return rows
    .map((row) => `<tr><td>${e(row.name)}</td><td>${e(row.value)}</td><td>${e(row.note)}</td></tr>`)
    .join("\n");
}

function tableSection(table) {
  const columns = texts(table.columns);
  const body = asList(table.rows)
    .filter((row) => Array.isArray(row))
    .map((row) => `<tr>${row.map((cell) => `<td>${e(cell)}</td>`).join("")}</tr>`)
    .join("\n");
  return `<section>
<h2>${e(table.title)}</h2>
<table>
<thead><tr>${columns.map((name) => `<th>${e(name)}</th>`).join("")}</tr></thead>
<tbody>
${body}
</tbody>
</table>
</section>`;
}

/**
 * @param {Record<string, unknown>} model
 * @returns {string}
 */
export function buildDashboardPage(model, { brandingOption = null } = {}) {
  const source = model && typeof model === "object" ? model : {};
  const title = asText(source.title) || "Observability report";
  const { styleBlock, barHtml } = reportBranding({ brandingOption });
  const html = `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>${e(title)}</title>
<style>
${styleBlock}
</style>
</head>
<body>
${barHtml}<p class="muted">Observability dashboard</p>
<h1>${e(title)}</h1>
<p class="muted">${e(source.scope)}</p>
<section id="metrics">
<h2>Metrics</h2>
<table>
<thead><tr><th>Metric</th><th>Value</th><th>Note</th></tr></thead>
<tbody>
${metricRows(source.metrics)}
</tbody>
</table>
</section>
${objects(source.tables).map(tableSection).join("\n")}
<section id="findings">
<h2>Findings</h2>
${numbered(source.findings)}
</section>
</body>
</html>
`;
  return stampPage(html);
}

function fail(message, code) {
  process.stderr.write(`build-dashboard: ${message}\n`);
  process.exit(code);
}

function messageOf(error) {
  return error instanceof Error ? error.message : String(error);
}

function runCheck(path) {
  let html;
  try {
    html = readFileSync(path, "utf8");
  } catch (error) {
    fail(messageOf(error), 2);
  }
  const verdict = validateRenderedPage(html);
  if (!verdict.ok) fail(verdict.failures.join(","), 1);
}

function runBuild(brandingOption = null) {
  let model;
  try {
    model = JSON.parse(readFileSync(0, "utf8"));
  } catch (error) {
    fail(`invalid JSON (${messageOf(error)})`, 2);
  }
  if (!model || typeof model !== "object" || Array.isArray(model)) {
    fail("JSON root must be an object", 2);
  }
  const page = buildDashboardPage(model, { brandingOption });
  const verdict = validateRenderedPage(page);
  if (!verdict.ok) fail(`refused to emit (${verdict.failures.join(",")})`, 1);
  process.stdout.write(page);
}

function main() {
  const args = process.argv.slice(2);
  if (args[0] === "--check") {
    if (!args[1]) fail("usage: build-dashboard.mjs --check <file>", 2);
    runCheck(args[1]);
    return;
  }
  let brandingOption = null;
  if (args.length === 2 && args[0] === "--branding-option") {
    brandingOption = args[1];
  } else if (args.length > 0) {
    fail("usage: build-dashboard.mjs [--branding-option <value>] [< model.json] | --check <file>", 2);
  }
  runBuild(brandingOption);
}

function invokedDirectly() {
  const arg = process.argv[1];
  if (!arg) return false;
  try {
    return realpathSync(arg) === realpathSync(fileURLToPath(import.meta.url));
  } catch {
    return false;
  }
}

if (invokedDirectly()) {
  main();
}
