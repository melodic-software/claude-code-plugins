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
let _PLUGIN_ROOT;
const _pluginPath = (rel) => _join((_PLUGIN_ROOT ??= _findPluginRoot(import.meta.url)), rel);
const _pluginUrl = (rel) => _pathToFileURL(_pluginPath(rel));

import { existsSync, readFileSync, statSync } from "node:fs";

let globSync, check, checkFile, parseYaml;

const USAGE = "Usage: node review.mjs [--config FILE|JSON] <path|glob> [<path|glob> …]";

const JUDGMENT = [
  "Everything pressable has an `:active` state.",
  "Sizes that scale with the viewport sit in one `clamp()` token.",
  "An `overflow: hidden` is not on something a script scrolls.",
  "The rest of the write-css rules and the project's own conventions need a read.",
];

class UsageError extends Error {}

function parseArgs(argv) {
  let config = "{}";
  const patterns = [];
  for (let index = 0; index < argv.length; index++) {
    if (argv[index] === "--config") {
      if (index + 1 >= argv.length) throw new UsageError("--config needs a file or a JSON string.");
      config = argv[++index];
    } else patterns.push(argv[index]);
  }
  if (!patterns.length) throw new UsageError("No path given.");
  return { config, patterns };
}

function configValues(arg) {
  let parsed;
  try {
    parsed = JSON.parse(arg.trimStart().startsWith("{") ? arg : readFileSync(arg, "utf8"));
  } catch (error) {
    throw new UsageError(`--config is neither JSON nor a readable JSON file: ${error.message}`);
  }
  return parsed?.values ?? parsed;
}

function disabledRules(values) {
  const disable = values?.css?.rules?.disable ?? [];
  if (!Array.isArray(disable)) throw new UsageError("--config css.rules.disable must be a list.");
  return new Set(disable);
}

function durationCeiling(values) {
  const passed = values?.animation?.duration_ms?.large;
  const ceiling =
    passed ??
    parseYaml(readFileSync(_pluginUrl("reference/defaults.yaml"), "utf8"))?.animation?.duration_ms
      ?.large;
  if (typeof ceiling !== "number" || !(ceiling > 0))
    throw new UsageError(`animation.duration_ms.large must be a number above 0, got ${ceiling}.`);
  return ceiling;
}

const blank = (text) => text.replace(/[^\n]/g, " ");
const isCss = (path) => /\.css$/i.test(path);
function cssOf(path, text) {
  const css = isCss(path)
    ? text
    : text.replace(/(<style\b[^>]*>)([\s\S]*?)(<\/style>)|[^\n]/gi, (_, open, body, close) =>
        body === undefined ? " " : blank(open) + body + blank(close),
      );
  return css.replace(/\/\*[\s\S]*?\*\/|"(?:\\.|[^"\\\n])*"|'(?:\\.|[^'\\\n])*'/g, blank);
}

const items = (value) => value.split(/,(?![^(]*\))/).map((item) => item.trim());
const milliseconds = (word) => {
  const time = word.match(/^(\d*\.?\d+)(ms|s)$/i);
  return time ? Number(time[1]) * (time[2].toLowerCase() === "s" ? 1000 : 1) : null;
};

function checkDurations(path, ceiling) {
  const found = [];
  let line = 1;
  for (const chunk of cssOf(path, readFileSync(path, "utf8")).split(/[{};]/)) {
    const declaration = chunk.match(/^(\s*)(transition|transition-duration)\s*:([\s\S]*)$/i);
    if (declaration) {
      const at = line + (declaration[1].match(/\n/g)?.length ?? 0);
      const shorthand = declaration[2].toLowerCase() === "transition";
      const times = items(declaration[3]).map((item) =>
        shorthand
          ? (item
              .split(/\s+/)
              .map(milliseconds)
              .find((time) => time !== null) ?? null)
          : milliseconds(item),
      );
      const slow = times.find((time) => time !== null && time > ceiling);
      if (slow !== undefined)
        found.push({
          line: at,
          rule: "duration",
          message: `${slow}ms is over animation.duration_ms.large (${ceiling}ms). Keep a transition within its role.`,
        });
    }
    line += chunk.match(/\n/g)?.length ?? 0;
  }
  return found;
}

function expand(patterns) {
  return patterns.flatMap((pattern) => {
    if (existsSync(pattern)) return [pattern];
    if (!/[*?[{]/.test(pattern)) throw new UsageError(`No such file: ${pattern}`);
    const matches = globSync(pattern)
      .filter((match) => statSync(match).isFile())
      .sort();
    if (!matches.length) throw new UsageError(`No file matches: ${pattern}`);
    return matches;
  });
}

const lint = (path) => (isCss(path) ? check(readFileSync(path, "utf8")) : checkFile(path));

function main(argv) {
  const { config, patterns } = parseArgs(argv);
  const values = configValues(config);
  const disabled = disabledRules(values);
  const ceiling = durationCeiling(values);
  const findings = [];
  const suppressed = [];
  const unchecked = [];

  for (const path of expand(patterns)) {
    const violations = lint(path);
    if (!violations) {
      unchecked.push(path);
      continue;
    }
    const own = [
      ...violations.filter(({ rule }) => rule !== "duration"),
      ...checkDurations(path, ceiling),
    ];
    for (const { line, rule, message } of own.sort((one, other) => one.line - other.line)) {
      const entry = `${path}:${line} [${rule}] ${message}`;
      if (disabled.has(rule)) suppressed.push(`${entry} — reason (config: rules.disable)`);
      else findings.push(entry);
    }
  }

  const judgment = [
    ...unchecked.map((path) => `${path}: not checked, it has no <style> block; read it by hand.`),
    ...JUDGMENT,
  ];
  const section = (title, lines) =>
    `## ${title}\n\n${lines.length ? lines.join("\n") : "(none)"}\n`;
  console.log(
    [
      section("Findings", findings),
      section("Suppressed", suppressed),
      section("Judgment", judgment),
    ].join("\n"),
  );
  return findings.length ? 1 : 0;
}

try {
  ({ globSync } = await import("node:fs"));
  if (typeof globSync !== "function")
    throw new Error("fs.globSync is missing; this Node is too old.");
  ({ check, checkFile } = await import("../vendor/check-css.mjs"));
  ({ parse: parseYaml } = await import(_pluginUrl("scripts/lib/yaml-subset.mjs").href));
  process.exitCode = main(process.argv.slice(2));
} catch (error) {
  console.error(
    error instanceof UsageError
      ? `${error.message}\n${USAGE}`
      : `review.mjs failed: ${error.stack ?? error}`,
  );
  process.exitCode = 2;
}
