import { existsSync } from "node:fs";
import { join } from "node:path";

import { main as checkSharedOptions, TITLE_LIMIT } from "../sync-shared-plugin-options.mjs";
import { compareShrinkOnlyBaseline, emptyResult } from "./context.mjs";

const OPTION_NAMING_DOC = "docs/contracts/plugin-option-naming/README.md";
const DESCRIPTION_BUDGET = 300;
const TITLE_BASELINE = "scripts/plugin-option-title-baseline.txt";

const TITLE_PROPER_NOUNS = new Set(["Windows", "Linux", "Claude", "Python", "Playwright", "Go"]);
const SINGLE_ASTERISK_EMPHASIS = /(?:^|[\s(])\*(?=\S)[^*\n]*\S\*(?=$|[\s.,;:!?)])/;

const spacedLower = (text) =>
  text
    .toLowerCase()
    .replace(/[-\s]+/g, " ")
    .trim();

export function optionTitleProblems(plugin, option) {
  const { title, type } = option;
  const problems = [];
  const words = title
    .split(/[\s-]+/)
    .map((word) => word.replace(/^[^A-Za-z0-9]+|[^A-Za-z0-9]+$/g, ""));
  const shouting = words.some((word) => /^[A-Z]{6,}$/.test(word));
  const titleCased = words
    .slice(1)
    .some((word) => /^[A-Z][a-z]+$/.test(word) && !TITLE_PROPER_NOUNS.has(word));
  if (!/^[A-Z0-9]/.test(title) || shouting || titleCased) problems.push("not sentence case");
  const name = spacedLower(plugin);
  const lowered = spacedLower(title);
  if (lowered === name || lowered.startsWith(`${name} `))
    problems.push("opens with the plugin name");
  if (type === "boolean" && /\b(?:enable|enabled|toggle|kill switch|master)\b/i.test(title)) {
    problems.push("boolean title uses enable, enabled, toggle, kill switch, or master");
  }
  return problems;
}

export function optionDescriptionProblems(description) {
  const problems = [];
  const length = [...description].length;
  if (length > DESCRIPTION_BUDGET) {
    problems.push(`is ${length} characters, over the ${DESCRIPTION_BUDGET}-character budget`);
  }
  if (description.includes("`")) problems.push("contains a backtick");
  if (description.includes("**")) problems.push("contains **");
  else if (SINGLE_ASTERISK_EMPHASIS.test(description)) problems.push("contains *emphasis*");
  if (/\[[^\]]*\]\([^)]*\)/.test(description)) problems.push("contains a markdown link");
  if (description.includes(String.fromCodePoint(0x2014))) problems.push("contains an em dash");
  return problems;
}

function failUnrenderedOptions(ctx, plugin, userConfig, fail) {
  const skills = join(ctx.pluginRoot, plugin, "skills");
  for (const filePath of ctx.filesIn(skills)) {
    const [skill, ...rest] = ctx.pluginPathParts(filePath).slice(2);
    if (!filePath.endsWith(".md") || rest[0] === "SKILL.md" || rest[0] === "evals") continue;
    const body = join(skills, skill, "SKILL.md");
    if (!existsSync(body)) continue;
    const named = new Set(
      [...ctx.read(filePath).matchAll(/\$\{user_config\.(\w+)\}/g)].map(([, key]) => key),
    );
    for (const key of named) {
      if (Object.hasOwn(userConfig, key) && !ctx.read(body).includes(`\${user_config.${key}}`)) {
        fail(
          filePath,
          `names option "${key}", whose value reaches the model only where SKILL.md renders it; render it there`,
        );
      }
    }
  }
}

function loadTitleBaseline(ctx, failures) {
  const titleBaseline = new Map();
  const titleBaselinePath = join(ctx.root, TITLE_BASELINE);
  if (!existsSync(titleBaselinePath)) return titleBaseline;
  for (const raw of ctx.read(titleBaselinePath).split(/\r?\n/)) {
    if (!raw.trim() || raw.startsWith("#")) continue;
    const match = /^([^\s/]+\/\S+) (\S.*)$/.exec(raw);
    if (match) {
      titleBaseline.set(match[1], match[2]);
    } else {
      failures.push(`${TITLE_BASELINE}: malformed row, want \`<plugin>/<key> <title>\`: ${raw}`);
    }
  }
  return titleBaseline;
}

function recordOptionTitle({
  filePath,
  plugin,
  key,
  option,
  titleBaseline,
  declaredTitles,
  titlesByKey,
  fail,
  optionWarn,
}) {
  const length = [...option.title].length;
  declaredTitles.set(`${plugin}/${key}`, option.title);
  if (length > TITLE_LIMIT && titleBaseline.get(`${plugin}/${key}`) !== option.title) {
    fail(
      filePath,
      `userConfig "${key}" title "${option.title}" is ${length} characters, over the ${TITLE_LIMIT}-character limit (${OPTION_NAMING_DOC})`,
    );
  }
  for (const problem of optionTitleProblems(plugin, option)) {
    optionWarn(filePath, `userConfig "${key}" title "${option.title}": ${problem}`);
  }
  let titles = titlesByKey.get(key);
  if (!titles) {
    titles = new Map();
    titlesByKey.set(key, titles);
  }
  let plugins = titles.get(option.title);
  if (!plugins) {
    plugins = [];
    titles.set(option.title, plugins);
  }
  plugins.push(plugin);
}

function checkManifestOptions({
  ctx,
  filePath,
  titleBaseline,
  declaredTitles,
  titlesByKey,
  fail,
  optionWarn,
}) {
  const manifest = JSON.parse(ctx.read(filePath));
  const plugin = manifest.name ?? ctx.pluginPathParts(filePath)[0];
  if ("displayName" in manifest) {
    fail(filePath, `plugins must not set displayName (${OPTION_NAMING_DOC})`);
  }
  const userConfig = manifest.userConfig;
  if (typeof userConfig !== "object" || userConfig === null) return;
  failUnrenderedOptions(ctx, ctx.pluginPathParts(filePath)[0], userConfig, fail);
  for (const [key, option] of Object.entries(userConfig)) {
    if (!option || typeof option !== "object") continue;
    if (typeof option.title === "string") {
      recordOptionTitle({
        filePath,
        plugin,
        key,
        option,
        titleBaseline,
        declaredTitles,
        titlesByKey,
        fail,
        optionWarn,
      });
    }
    if (typeof option.description === "string") {
      for (const problem of optionDescriptionProblems(option.description)) {
        optionWarn(filePath, `userConfig "${key}" description ${problem}`);
      }
    }
  }
}

function checkStaleTitleBaseline(titleBaseline, declaredTitles, failures) {
  for (const [id, held] of titleBaseline) {
    const title = declaredTitles.get(id);
    const stale = `${TITLE_BASELINE}: stale row for ${id}:`;
    if (title === undefined) {
      failures.push(`${stale} no plugin declares that key now; remove the row`);
    } else if ([...title].length <= TITLE_LIMIT) {
      failures.push(`${stale} its title is ${TITLE_LIMIT} characters or fewer now; remove the row`);
    } else if (title !== held) {
      failures.push(
        `${stale} the title is now "${title}"; a changed title must fit ${TITLE_LIMIT} characters, so remove the row and shorten it`,
      );
    }
  }
}

export function checkOptionNaming(ctx) {
  const result = emptyResult();
  const fail = (filePath, message) => result.failures.push(ctx.formatPath(filePath, message));
  const optionWarn = (filePath, message) =>
    result.warnings.push(ctx.formatPath(filePath, `${message} (${OPTION_NAMING_DOC})`));

  const titleBaseline = loadTitleBaseline(ctx, result.failures);
  const shrinkCheck = compareShrinkOnlyBaseline({
    baselinePath: TITLE_BASELINE,
    currentEntries: titleBaseline,
    base: ctx.base,
    parseBase: (baseText) => new Set(baseText.split(/\r?\n/)),
    compareEntry: (id, title, baseRows, baseRefLabel) => {
      const row = `${id} ${title}`;
      if (baseRows.has(row)) return null;
      return `${TITLE_BASELINE}: row ${row} is not in the base copy at ${baseRefLabel}; the baseline only shrinks, so shorten the title instead`;
    },
  });
  result.notices.push(...shrinkCheck.notices);
  result.failures.push(...shrinkCheck.failures);

  const declaredTitles = new Map();
  const titlesByKey = new Map();
  for (const filePath of ctx.pluginManifests) {
    checkManifestOptions({
      ctx,
      filePath,
      titleBaseline,
      declaredTitles,
      titlesByKey,
      fail,
      optionWarn,
    });
  }

  checkStaleTitleBaseline(titleBaseline, declaredTitles, result.failures);
  checkSharedOptions(["--check"], ctx.root, (line) => result.failures.push(line));

  for (const [key, titles] of titlesByKey) {
    if (titles.size < 2) continue;
    const spread = [...titles]
      .map(([title, plugins]) => `"${title}" (${plugins.join(", ")})`)
      .join("; ");
    result.warnings.push(
      `userConfig "${key}" has different titles across plugins: ${spread} (${OPTION_NAMING_DOC})`,
    );
  }

  for (const entry of ctx.catalogEntries ?? []) {
    if (entry && typeof entry === "object" && "displayName" in entry) {
      fail(
        ctx.marketplacePath,
        `plugin entry "${entry.name ?? "(unnamed)"}" must not set displayName (${OPTION_NAMING_DOC})`,
      );
    }
  }

  return result;
}
