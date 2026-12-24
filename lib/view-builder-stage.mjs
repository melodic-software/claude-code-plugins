import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { pathToFileURL } from "node:url";

const VIEW_BUILDER_DEPS = new Set([
  "lib/view-builder.mjs",
  "lib/view-registry.mjs",
  "lib/view-runtime.js",
  "lib/html-escape.mjs",
]);

export async function stageAndVerifyViewBuilderCopies(root, stageRoot) {
  const rows = readFileSync(join(root, "scripts", "plugin-bundles.txt"), "utf8")
    .split(/\r?\n/u)
    .map((line) => line.replace(/#.*/u, "").trim().split(/\s+/u))
    .filter((parts) => parts.length === 2);
  const copies = rows.filter(([src]) => src === "lib/view-builder.mjs").map(([, dest]) => dest);
  const carrierDirs = new Set(copies.map((copy) => dirname(copy)));
  for (const [src, dest] of rows) {
    if (!VIEW_BUILDER_DEPS.has(src) || !carrierDirs.has(dirname(dest))) {
      continue;
    }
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
