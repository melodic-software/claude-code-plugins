import { existsSync } from "node:fs";
import { join } from "node:path";

import { createNodeFsPort } from "../plugin-bundles/adapters.ts";
import { loadBundleManifest } from "../plugin-bundles/assembler.ts";
import { PRIMARY_MANIFEST_PATH } from "../plugin-bundles/bundle-manifest.ts";
import { emptyResult } from "./context.mjs";

const BUNDLE_MANIFEST_REL = PRIMARY_MANIFEST_PATH;
const MARKETPLACE_REL = ".claude-plugin/marketplace.json";

function verifyBundledPluginsPinnedInCatalog(ctx, entries, fail) {
  const marketplaceFull = join(ctx.root, ...MARKETPLACE_REL.split("/"));
  if (!existsSync(marketplaceFull)) {
    return;
  }
  let catalog;
  try {
    catalog = JSON.parse(ctx.read(marketplaceFull));
  } catch {
    return;
  }
  if (!Array.isArray(catalog?.plugins)) {
    return;
  }
  const sourceByPlugin = new Map();
  for (const entry of catalog.plugins) {
    if (entry && typeof entry.name === "string") {
      sourceByPlugin.set(entry.name, entry.source);
    }
  }
  const bundledPlugins = [...new Set(entries.map((entry) => entry.plugin))].sort((a, b) =>
    a < b ? -1 : a > b ? 1 : 0,
  );
  for (const plugin of bundledPlugins) {
    if (!sourceByPlugin.has(plugin)) continue;
    const source = sourceByPlugin.get(plugin);
    if (typeof source !== "object" || source === null || source.source !== "git-subdir") {
      fail(
        marketplaceFull,
        `plugin "${plugin}" has entries in ${BUNDLE_MANIFEST_REL} but its catalog source is not a git-subdir pin (cut over ${MARKETPLACE_REL} to git-subdir before migrating copies out of main)`,
      );
    }
  }
}

function verifyBundleDestinationsUncommitted(ctx, entries, fail) {
  for (const entry of entries) {
    const canonicalFull = join(ctx.root, ...entry.canonical.split("/"));
    if (!existsSync(canonicalFull)) {
      fail(
        join(ctx.root, ...BUNDLE_MANIFEST_REL.split("/")),
        `canonical source "${entry.canonical}" for "${entry.destination}" does not exist`,
      );
    }
    const destFull = join(ctx.root, ...entry.destination.split("/"));
    if (ctx.pluginFileSet.has(destFull) || existsSync(destFull)) {
      fail(
        destFull,
        `committed bundle copy exists under plugins/ while ${BUNDLE_MANIFEST_REL} is active (assembled at build time from "${entry.canonical}")`,
      );
    }
  }
}

export function checkBundleHygiene(ctx) {
  const result = emptyResult();
  const manifestFull = join(ctx.root, ...BUNDLE_MANIFEST_REL.split("/"));
  if (!existsSync(manifestFull)) {
    return result;
  }

  const fail = (filePath, message) => result.failures.push(ctx.formatPath(filePath, message));

  let manifest;
  try {
    ({ manifest } = loadBundleManifest(createNodeFsPort(ctx.root), BUNDLE_MANIFEST_REL));
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error);
    fail(manifestFull, message);
    return result;
  }

  verifyBundledPluginsPinnedInCatalog(ctx, manifest.entries, fail);
  verifyBundleDestinationsUncommitted(ctx, manifest.entries, fail);
  return result;
}
