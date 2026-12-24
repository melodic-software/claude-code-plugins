// test-scope: plugins/themes/hooks/bedroom/*.ts plugins/themes/hooks/context-zone-reader.ts
import assert from "node:assert/strict";
import { existsSync, readFileSync } from "node:fs";
import { dirname, join, relative } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

const BEDROOM = fileURLToPath(new URL("../hooks/bedroom/", import.meta.url));
const INDEX = join(BEDROOM, "pieces/index.ts");
const RUNTIME_IMPORT =
  /^(?:import|export)\s+(?!type\b)(?:[^'";]*?\sfrom\s+)?(["'])(\.[^"']+?)(?:\.js)?\1/gm;

function importsOf(file) {
  return [...readFileSync(file, "utf8").matchAll(RUNTIME_IMPORT)]
    .map(([, , path]) => join(dirname(file), path))
    .flatMap((path) => [`${path}.ts`, `${path}.tsx`].filter(existsSync));
}

function pathToIndex(file, seen = new Set()) {
  if (file === INDEX) return [file];
  if (seen.has(file)) return undefined;
  seen.add(file);
  for (const next of importsOf(file)) {
    const rest = pathToIndex(next, seen);
    if (rest) return [file, ...rest];
  }
  return undefined;
}

test("no piece reaches pieces/index.ts through its imports", () => {
  const pieces = importsOf(INDEX).filter((file) => dirname(file) === dirname(INDEX));
  assert.ok(pieces.length > 0, "pieces/index.ts imports the pieces");
  const cycles = pieces.map((piece) => pathToIndex(piece)).filter(Boolean);
  assert.deepEqual(
    cycles.map((files) => files.map((file) => relative(BEDROOM, file)).join(" -> ")),
    [],
    "A piece in plugins/themes/hooks/bedroom/pieces/ imports pieces/index.ts, directly or through the files listed. " +
      "pieces/index.ts imports every piece, so this is an import cycle: a piece loaded first can break the PIECES list. " +
      "Fix: remove one import on that path. Take BUILT and WITHOUT from core/signals.gen.js, and move other shared code " +
      "to a file that does not import pieces/index.ts. Skipping the piece in this test, or loading it with import(), is not a fix.",
  );
});
