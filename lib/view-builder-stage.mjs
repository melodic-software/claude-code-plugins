import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { dirname, join, posix } from "node:path";
import { pathToFileURL } from "node:url";

import { listAllBundleManifestFiles } from "../scripts/plugin-bundles/manifest-files.ts";

function collectLocalImportClosure(root, entryRel) {
  const seen = new Set();
  const queue = [entryRel];
  while (queue.length > 0) {
    const rel = queue.shift();
    if (seen.has(rel)) continue;
    seen.add(rel);
    const text = readFileSync(join(root, ...rel.split("/")), "utf8");
    const baseDir = posix.dirname(rel);
    for (const match of text.matchAll(/(?:from\s+|new\s+URL\(\s*)["'](\.[^"']+\.m?js)["']/gu)) {
      const target = posix.normalize(posix.join(baseDir, match[1]));
      if (!seen.has(target)) queue.push(target);
    }
  }
  return seen;
}

export async function stageAndVerifyViewBuilderCopies(root, stageRoot) {
  const rows = listAllBundleManifestFiles(root).flatMap((rel) =>
    readFileSync(join(root, ...rel.split("/")), "utf8")
      .split(/\r?\n/)
      .map((line) => line.replace(/#.*/, "").trim().split(/\s+/))
      .filter((parts) => parts.length >= 2),
  );
  const needed = collectLocalImportClosure(root, "lib/view-builder.mjs");
  const copies = rows.filter(([src]) => src === "lib/view-builder.mjs").map(([, dest]) => dest);
  const carrierDirs = new Set(copies.map((copy) => dirname(copy)));
  for (const [src, dest] of rows) {
    if (!carrierDirs.has(dirname(dest)) || !needed.has(src)) continue;
    const outFile = join(stageRoot, dest);
    mkdirSync(dirname(outFile), { recursive: true });
    writeFileSync(outFile, readFileSync(join(root, src)));
  }
  const failedImports = [];
  for (const copy of copies) {
    try {
      await import(pathToFileURL(join(stageRoot, copy)).href);
    } catch (err) {
      failedImports.push(`${copy}: ${err.message}`);
    }
  }
  return failedImports;
}
