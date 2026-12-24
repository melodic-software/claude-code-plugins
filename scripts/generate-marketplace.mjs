#!/usr/bin/env node

import { readFileSync } from "node:fs";
import { join, relative, sep } from "node:path";
import process from "node:process";

import {
  projectMarketplaceCatalog,
  projectMarketplaceEntry,
} from "../.github/capabilities/plugin-release/marketplace-projector.ts";
import { syncMarkerBlock } from "./lib/marker-block.mjs";

const SHA_40_HEX_RE = /^[0-9a-f]{40}$/u;

function parseModeFlag(value) {
  if (value !== "auto" && value !== "git-subdir") {
    throw new Error(`--mode must be "auto" or "git-subdir", got "${value ?? ""}"`);
  }
  return value;
}

function parseDistShaFlag(value) {
  const candidate = value ?? "";
  if (!SHA_40_HEX_RE.test(candidate)) {
    throw new Error(`--dist-sha must be 40 lowercase hex characters, got "${candidate}"`);
  }
  return candidate;
}

function parseArgs(argv) {
  let check = false;
  let mode = "auto";
  let distSha = null;

  for (let i = 0; i < argv.length; i += 1) {
    const arg = argv[i];
    switch (arg) {
      case "--check":
        check = true;
        break;
      case "--mode":
        mode = parseModeFlag(argv[i + 1]);
        i += 1;
        break;
      case "--dist-sha":
        distSha = parseDistShaFlag(argv[i + 1]);
        i += 1;
        break;
      default:
        throw new Error(`unknown argument: ${arg}`);
    }
  }

  if (mode === "git-subdir" && distSha === null) {
    throw new Error("--mode git-subdir requires --dist-sha <40-hex>");
  }
  if (distSha !== null && mode !== "git-subdir") {
    throw new Error("--dist-sha can only be used with --mode git-subdir");
  }
  return { check, mode, distSha };
}

function readPluginManifest(root, entry) {
  const sourceLabel = typeof entry.source === "string" ? entry.source : `plugins/${entry.name}`;
  const manifestPath = join(root, sourceLabel, ".claude-plugin", "plugin.json");
  const manifest = JSON.parse(readFileSync(manifestPath, "utf8"));
  if (manifest.name !== entry.name) {
    throw new Error(`${entry.name}: plugin.json at ${sourceLabel} names "${manifest.name}"`);
  }
  return manifest;
}

function buildAutoEntry(root, entry) {
  const manifest = readPluginManifest(root, entry);
  if (
    typeof entry.source === "object" &&
    entry.source !== null &&
    entry.source.source === "git-subdir"
  ) {
    return projectMarketplaceEntry(manifest, {
      sha: entry.source.sha,
      existingEntry: entry,
    });
  }
  const category = manifest.metadata?.category;
  if (typeof category !== "string" || category === "") {
    throw new Error(`${entry.name}: plugin.json has no metadata.category`);
  }
  const { keywords } = manifest;
  if (!Array.isArray(keywords) || keywords.length === 0) {
    throw new Error(`${entry.name}: plugin.json has no keywords`);
  }
  return { ...entry, category, tags: keywords };
}

function generateCatalog(root, marketplace, options) {
  if (options.mode === "git-subdir") {
    const manifests = new Map();
    const pluginShas = new Map();
    for (const entry of marketplace.plugins) {
      manifests.set(entry.name, readPluginManifest(root, entry));
      pluginShas.set(entry.name, options.distSha);
    }
    return projectMarketplaceCatalog(marketplace, manifests, pluginShas);
  }
  return {
    ...marketplace,
    plugins: marketplace.plugins.map((entry) => buildAutoEntry(root, entry)),
  };
}

const options = parseArgs(process.argv.slice(2));
const root = process.env.CHECK_DATA_ROOT || join(import.meta.dirname, "..");
const outputPath = join(root, ".claude-plugin", "marketplace.json");
const outputLabel = relative(root, outputPath).split(sep).join("/");

const content = readFileSync(outputPath, "utf8");
const marketplace = JSON.parse(content);
const expected = `${JSON.stringify(generateCatalog(root, marketplace, options), null, 2)}\n`;

syncMarkerBlock({
  path: outputPath,
  content,
  existing: content,
  expected,
  check: options.check,
  messages: {
    inSync: "Marketplace entries are in sync with the plugin manifests.",
    drift: `Marketplace drift: ${outputLabel} differs from what the plugin manifests produce.`,
    rerun: `Run \`node scripts/generate-marketplace.mjs\` and commit ${outputLabel}.`,
    unchanged: `Marketplace already in sync; ${outputLabel} unchanged.`,
    regenerated: `Marketplace entries regenerated in ${outputLabel}.`,
  },
});
