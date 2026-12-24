import { existsSync } from "node:fs";
import { join } from "node:path";

import { parseBundleManifest } from "../plugin-bundles/bundle-manifest.ts";
import { emptyResult } from "./context.mjs";

const BUNDLE_MANIFEST_REL = "scripts/plugin-bundles.txt";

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
    manifest = parseBundleManifest(ctx.read(manifestFull), BUNDLE_MANIFEST_REL);
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error);
    fail(manifestFull, message);
    return result;
  }

  verifyBundleDestinationsUncommitted(ctx, manifest.entries, fail);
  return result;
}
