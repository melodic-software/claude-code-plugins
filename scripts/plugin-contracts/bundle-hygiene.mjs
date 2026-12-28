import { existsSync } from "node:fs";
import { join } from "node:path";

import { createNodeFsPort } from "../plugin-bundles/adapters.ts";
import { loadBundleManifest } from "../plugin-bundles/assembler.ts";
import { PRIMARY_MANIFEST_DIR } from "../plugin-bundles/bundle-manifest.ts";
import { listAllBundleManifestFiles } from "../plugin-bundles/manifest-files.ts";
import { sharedSources } from "../plugin-bundles/shared-sources.ts";
import { emptyResult, escapeRegExp } from "./context.mjs";

const MARKETPLACE_REL = ".claude-plugin/marketplace.json";
const EMBEDDED_PROGRAM_RE = /[A-Za-z0-9_.-]+\.(?:awk|jq)/gu;

function posixDirname(relPath) {
  const slash = relPath.lastIndexOf("/");
  return slash === -1 ? "" : relPath.slice(0, slash);
}

function joinPosix(dir, file) {
  return dir.length > 0 ? `${dir}/${file}` : file;
}

function verifyBundledPluginsPinnedInCatalog(ctx, entries, manifestLabel, fail) {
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
        `plugin "${plugin}" has entries in ${manifestLabel} but its catalog source is not a git-subdir pin (cut over ${MARKETPLACE_REL} to git-subdir before migrating copies out of main)`,
      );
    }
  }
}

function findReferencedSiblingPrograms(ctx, canonical, aliases) {
  const canonicalFull = join(ctx.root, ...canonical.split("/"));
  if (!existsSync(canonicalFull)) {
    return [];
  }
  const canonicalText = ctx.read(canonicalFull);
  const aliasOf = new Map([...aliases].map(([alias, source]) => [source, alias]));
  const folders = [canonical, aliasOf.get(canonical)].filter(Boolean).map(posixDirname);
  const matches = canonicalText.match(EMBEDDED_PROGRAM_RE) ?? [];
  const siblings = new Map();
  for (const programName of matches) {
    const siblingRel = folders
      .map((folder) => joinPosix(folder, programName))
      .find((sibling) =>
        existsSync(join(ctx.root, ...(aliases.get(sibling) ?? sibling).split("/"))),
      );
    if (siblingRel === undefined) {
      continue;
    }
    const source = aliases.get(siblingRel) ?? siblingRel;
    const viaLibRe = new RegExp(
      `(?<![A-Za-z0-9_.-])lib/${escapeRegExp(programName)}(?![A-Za-z0-9_.-])`,
      "u",
    );
    siblings.set(siblingRel, { source, allowsLib: viaLibRe.test(canonicalText) });
  }
  return [...siblings.entries()].sort(([a], [b]) => (a < b ? -1 : a > b ? 1 : 0));
}

function entryManifestPath(ctx, entry, fallbackManifestFull) {
  return entry.sourceFile ? join(ctx.root, ...entry.sourceFile.split("/")) : fallbackManifestFull;
}

function verifyProgramRegistered({
  ctx,
  entry,
  programRel,
  source,
  allowsLib,
  combinedDestinations,
  manifestFull,
  fail,
}) {
  const programName = programRel.slice(programRel.lastIndexOf("/") + 1);
  const beside = joinPosix(posixDirname(entry.destination), programName);
  const inLib = `plugins/${entry.plugin}/lib/${programName}`;
  const matchedBeside = combinedDestinations.get(beside) === source;
  const matchedLib = allowsLib && combinedDestinations.get(inLib) === source;
  if (!matchedBeside && !matchedLib) {
    const expected = allowsLib ? `${beside} or ${inLib}` : beside;
    fail(
      entryManifestPath(ctx, entry, manifestFull),
      `${entry.destination} reads ${programRel}, but no copy is registered as ${expected} in ${PRIMARY_MANIFEST_DIR}/*.txt or scripts/shared-copies.txt`,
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
  const aliases = sharedSources(createNodeFsPort(ctx.root));
  const referencedByCanonical = new Map();
  for (const entry of entries) {
    if (!entry.canonical.endsWith(".sh")) continue;
    let referenced = referencedByCanonical.get(entry.canonical);
    if (referenced === undefined) {
      referenced = findReferencedSiblingPrograms(ctx, entry.canonical, aliases);
      referencedByCanonical.set(entry.canonical, referenced);
    }
    for (const [programRel, program] of referenced) {
      verifyProgramRegistered({
        ctx,
        entry,
        programRel,
        ...program,
        combinedDestinations,
        manifestFull,
        fail,
      });
    }
  }
}

function verifyBundleDestinationsUncommitted(ctx, entries, manifestFull, manifestLabel, fail) {
  for (const entry of entries) {
    const canonicalFull = join(ctx.root, ...entry.canonical.split("/"));
    if (!existsSync(canonicalFull)) {
      fail(
        entryManifestPath(ctx, entry, manifestFull),
        `canonical source "${entry.canonical}" for "${entry.destination}" does not exist`,
      );
    }
    const destFull = join(ctx.root, ...entry.destination.split("/"));
    if (ctx.pluginFileSet.has(destFull) || existsSync(destFull)) {
      fail(
        destFull,
        `committed bundle copy exists under plugins/ while ${manifestLabel} is active (assembled at build time from "${entry.canonical}")`,
      );
    }
  }
}

export function checkBundleHygiene(ctx) {
  const result = emptyResult();
  const primaryFiles = listAllBundleManifestFiles(ctx.root, { includeLegacy: false });
  if (primaryFiles.length === 0) {
    return result;
  }

  const manifestLabel =
    primaryFiles.length === 1 ? primaryFiles[0] : `${PRIMARY_MANIFEST_DIR}/*.txt`;
  const manifestFull = join(ctx.root, ...primaryFiles[0].split("/"));
  const fail = (filePath, message) => result.failures.push(ctx.formatPath(filePath, message));
  const fsPort = createNodeFsPort(ctx.root);

  let manifest;
  let combined;
  try {
    ({ manifest } = loadBundleManifest(fsPort, primaryFiles));
    ({ manifest: combined } = loadBundleManifest(fsPort));
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error);
    fail(manifestFull, message);
    return result;
  }

  verifyBundledPluginsPinnedInCatalog(ctx, manifest.entries, manifestLabel, fail);
  verifyBundledShellProgramsRegistered({
    ctx,
    entries: manifest.entries,
    combinedDestinations: combined.canonicalByDestination,
    manifestFull,
    fail,
  });
  verifyBundleDestinationsUncommitted(ctx, manifest.entries, manifestFull, manifestLabel, fail);
  return result;
}
