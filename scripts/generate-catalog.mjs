#!/usr/bin/env node

import { readFileSync } from "node:fs";
import { dirname, join, relative, sep } from "node:path";
import process from "node:process";

import { findMarkerBlock, markerForms, syncMarkerBlock, wrapMarkerBlock } from "./lib/marker-block.mjs";

function toPosix(path) {
  return path.split(sep).join("/");
}

const root = process.env.CHECK_DATA_ROOT || join(import.meta.dirname, "..");
const outputPath = join(root, "docs", "catalog.md");
const outputLabel = toPosix(relative(root, outputPath));
const marketplacePath = join(root, ".claude-plugin", "marketplace.json");
const taxonomyPath = join(root, "docs", "catalog-taxonomy.md");
const taxonomyLabel = toPosix(relative(root, taxonomyPath));

const FORMS = markerForms("catalog", "Run node scripts/generate-catalog.mjs");

const CATEGORY_ORDER = [
  "discovery",
  "design",
  "development",
  "testing",
  "verification",
  "quality",
  "maintenance",
  "deployment",
  "claude-code",
  "autonomy",
  "security",
  "workflow",
  "presentation",
  "project-management",
  "operations",
  "learning",
  "visual-arts",
  "audio",
  "personal",
];

function taxonomyCategories() {
  const text = readFileSync(taxonomyPath, "utf8");
  const section = text.match(/^## Vocabulary$([\s\S]*?)(?=^## )/m);
  if (!section) {
    throw new Error(
      `${taxonomyLabel}: no "## Vocabulary" section followed by another "## " heading; ` +
        "the taxonomy parity check cannot read the vocabulary it asserts against.",
    );
  }
  const values = [...section[1].matchAll(/^\| `([a-z][a-z0-9-]*)` \|/gm)].map((m) => m[1]);
  if (values.length === 0) {
    throw new Error(
      `${taxonomyLabel}: the "## Vocabulary" section yields no \`category\` table rows; ` +
        "the taxonomy parity check cannot read the vocabulary it asserts against.",
    );
  }
  return values;
}

{
  const documented = taxonomyCategories();
  if (JSON.stringify(documented) !== JSON.stringify(CATEGORY_ORDER)) {
    throw new Error(
      `CATEGORY_ORDER disagrees with ${taxonomyLabel}'s vocabulary tables.\n` +
        `  document:  ${documented.join(", ")}\n` +
        `  generator: ${CATEGORY_ORDER.join(", ")}\n` +
        `${taxonomyLabel} owns the vocabulary; update CATEGORY_ORDER to match it ` +
        "(or land the taxonomy change there first).",
    );
  }
}

function heading(category) {
  return category
    .split("-")
    .map((word) => word.charAt(0).toUpperCase() + word.slice(1))
    .join(" ");
}

// A `<name>` placeholder and the non-space text joined to it; an autolink such
// as <https://example.com> and an HTML comment are left alone.
const NAME = String.raw`<(?![A-Za-z][A-Za-z0-9+.-]{1,31}:[^\s<>]*>)[^\s<>!][^<>]*>`;
const PLACEHOLDER = new RegExp(String.raw`(?:[^\s<]|${NAME})*${NAME}(?:[^\s<]|${NAME})*`, "g");
const PAIRS = { "(": ")", "[": "]" };
const count = (text, ch) => text.split(ch).length - 1;

// A bare <name> is raw HTML to markdown: https://spec.commonmark.org/0.31.2/#raw-html
function codeSpanPlaceholders(text) {
  return text
    .split(/(`[^`]*`)/)
    .map((part, i) =>
      i % 2
        ? part
        : part.replace(PLACEHOLDER, (match) => {
            let token = match;
            let head = "";
            let tail = "";
            for (;;) {
              const last = token.at(-1);
              const first = token[0];
              const opener = Object.keys(PAIRS).find((o) => PAIRS[o] === last);
              if (".,;:".includes(last) || (opener && count(token, last) > count(token, opener))) {
                tail = last + tail;
                token = token.slice(0, -1);
              } else if (first in PAIRS && (last === PAIRS[first] || count(token, first) > count(token, PAIRS[first]))) {
                if (last === PAIRS[first]) {
                  tail = last + tail;
                  token = token.slice(0, -1);
                }
                head += first;
                token = token.slice(1);
              } else {
                return `${head}\`${token}\`${tail}`;
              }
            }
          }),
    )
    .join("");
}

function buildBody() {
  const marketplace = JSON.parse(readFileSync(marketplacePath, "utf8"));

  const byCategory = new Map(CATEGORY_ORDER.map((category) => [category, []]));
  for (const plugin of marketplace.plugins) {
    if (!byCategory.has(plugin.category)) {
      throw new Error(
        `${plugin.name}: category "${plugin.category}" (plugin.json metadata.category) is not in ` +
          "the taxonomy vocabulary (docs/catalog-taxonomy.md). Add it there and to CATEGORY_ORDER first.",
      );
    }
    const path = plugin.source.replace(/^\.\//, "");
    const manifest = join(root, path, ".claude-plugin", "plugin.json");
    const { description } = JSON.parse(readFileSync(manifest, "utf8"));
    if (!description) throw new Error(`${plugin.name}: plugin.json has no description`);
    const link = toPosix(relative(dirname(outputPath), join(root, path)));
    byCategory
      .get(plugin.category)
      .push(`- [\`${plugin.name}\`](${link}): ${codeSpanPlaceholders(description)}`);
  }

  const sections = [];
  for (const category of CATEGORY_ORDER) {
    const items = byCategory.get(category);
    if (items.length === 0) continue;
    sections.push(`## ${heading(category)}\n\n${items.join("\n")}`);
  }

  return sections.join("\n\n");
}

const check = process.argv.includes("--check");
const content = readFileSync(outputPath, "utf8");
const found = findMarkerBlock(content, FORMS);
if (found.error === "missing") {
  throw new Error(
    `${outputLabel} is missing the catalog markers (${FORMS.map((f) => `${f.start} … ${f.end}`).join(" or ")}); add one pair once.`,
  );
}
if (found.error) throw new Error(`${outputLabel} ${found.error}.`);
const existing = found.block;
const wrapped = wrapMarkerBlock(found.form, buildBody(), FORMS);
if (wrapped.error) throw new Error(`${outputLabel} ${wrapped.error}.`);
const expected = wrapped.block;

syncMarkerBlock({
  path: outputPath,
  content,
  existing,
  expected,
  check,
  messages: {
    inSync: "Catalog is in sync with the manifests.",
    drift: `Catalog drift: ${outputLabel} catalog block is stale.`,
    rerun: `Run \`node scripts/generate-catalog.mjs\` and commit ${outputLabel}.`,
    unchanged: `Catalog already in sync; ${outputLabel} unchanged.`,
    regenerated: `Catalog regenerated in ${outputLabel}.`,
  },
});
