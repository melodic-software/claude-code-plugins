import { existsSync } from "node:fs";
import { join } from "node:path";

import { createNodeFsPort } from "../plugin-bundles/adapters.ts";
import { loadBundleManifest } from "../plugin-bundles/assembler.ts";
import { PRIMARY_MANIFEST_PATH } from "../plugin-bundles/bundle-manifest.ts";
import { emptyResult, escapeRegExp } from "./context.mjs";

const BUNDLE_MANIFEST_REL = PRIMARY_MANIFEST_PATH;
const MARKETPLACE_REL = ".claude-plugin/marketplace.json";
const EMBEDDED_PROGRAM_RE = /[A-Za-z0-9_.-]+\.(?:awk|jq)/gu;

function posixDirname(relPath) {
  const slash = relPath.lastIndexOf("/");
  return slash === -1 ? "" : relPath.slice(0, slash);
}

function joinPosix(dir, file) {
  return dir.length > 0 ? `${dir}/${file}` : file;
}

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

function findReferencedSiblingPrograms(ctx, canonical) {
  const canonicalFull = join(ctx.root, ...canonical.split("/"));
  if (!existsSync(canonicalFull)) {
    return [];
  }
  const canonicalText = ctx.read(canonicalFull);
  const canonicalDir = posixDirname(canonical);
  const matches = canonicalText.match(EMBEDDED_PROGRAM_RE) ?? [];
  const siblings = new Map();
  for (const programName of matches) {
    const siblingRel = joinPosix(canonicalDir, programName);
    if (!existsSync(join(ctx.root, ...siblingRel.split("/")))) {
      continue;
    }
    const viaLibRe = new RegExp(`(?<![A-Za-z0-9_.-])lib/${escapeRegExp(programName)}(?![A-Za-z0-9_.-])`, "u");
    siblings.set(siblingRel, viaLibRe.test(canonicalText));
  }
  return [...siblings.entries()].sort(([a], [b]) => (a < b ? -1 : a > b ? 1 : 0));
}

function verifyProgramRegistered({ entry, programRel, allowsLib, combinedDestinations, manifestFull, fail }) {
  const programName = programRel.slice(programRel.lastIndexOf("/") + 1);
  const beside = joinPosix(posixDirname(entry.destination), programName);
  const inLib = `plugins/${entry.plugin}/lib/${programName}`;
  const matchedBeside = combinedDestinations.get(beside) === programRel;
  const matchedLib = allowsLib && combinedDestinations.get(inLib) === programRel;
  if (!matchedBeside && !matchedLib) {
    const expected = allowsLib ? `${beside} or ${inLib}` : beside;
    fail(
      manifestFull,
      `${entry.destination} reads ${programRel}, but no copy is registered as ${expected} in scripts/plugin-bundles.txt or scripts/shared-copies.txt`,
    );
  }
}

function verifyBundledShellProgramsRegistered({
  ctx,
  entries,
  combinedDestinations,
  manifestFull,
  fail,
}) {
  const referencedByCanonical = new Map();
  for (const entry of entries) {
    if (!entry.canonical.endsWith(".sh")) continue;
    let referenced = referencedByCanonical.get(entry.canonical);
    if (referenced === undefined) {
      referenced = findReferencedSiblingPrograms(ctx, entry.canonical);
      referencedByCanonical.set(entry.canonical, referenced);
    }
    for (const [programRel, allowsLib] of referenced) {
      verifyProgramRegistered({ entry, programRel, allowsLib, combinedDestinations, manifestFull, fail });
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
  const fsPort = createNodeFsPort(ctx.root);

  let manifest;
  let combined;
  try {
    ({ manifest } = loadBundleManifest(fsPort, BUNDLE_MANIFEST_REL));
    ({ manifest: combined } = loadBundleManifest(fsPort));
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error);
    fail(manifestFull, message);
    return result;
  }

  verifyBundledPluginsPinnedInCatalog(ctx, manifest.entries, fail);
  verifyBundledShellProgramsRegistered({
    ctx,
    entries: manifest.entries,
    combinedDestinations: combined.canonicalByDestination,
    manifestFull,
    fail,
  });
  verifyBundleDestinationsUncommitted(ctx, manifest.entries, fail);
  return result;
}
