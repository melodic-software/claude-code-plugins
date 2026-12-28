import { readFileSync } from "node:fs";
import { join, posix } from "node:path";

export function* runtimeImports(source) {
  // Why: scanning each run up to its first quote or semicolon once keeps consecutive exports linear.
  const declaration = /^(?:import|export)\s(?!type\b)[^"';]*["']?/gm;
  const relative = /(\.{1,2}\/[^"']+)["']/y;
  for (let header = declaration.exec(source); header; header = declaration.exec(source)) {
    if (!/(?:\bfrom|^(?:import|export))\s+["']/m.test(header[0])) continue;
    relative.lastIndex = declaration.lastIndex;
    const match = relative.exec(source);
    if (!match) continue;
    yield match[1];
    declaration.lastIndex = relative.lastIndex;
  }
}

export function* jsImportsAndUrls(source) {
  const references = /(?:from\s+|new\s+URL\(\s*)["'](\.[^"']+\.m?js)["']/gu;
  for (const [, specifier] of source.matchAll(references)) yield specifier;
}

export function* fromImports(source) {
  for (const [, specifier] of source.matchAll(/from\s+["'](\.[^"']+)["']/gu)) yield specifier;
}

export function collectLocalImportClosure(root, entry, imports) {
  const files = new Set([posix.normalize(entry)]);
  for (const file of files) {
    const source = readFileSync(join(root, file), "utf8");
    const base = posix.dirname(file);
    for (const specifier of imports(source)) files.add(posix.join(base, specifier));
  }
  return files;
}
