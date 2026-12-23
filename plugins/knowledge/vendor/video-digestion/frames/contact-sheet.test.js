import assert from "node:assert/strict";
import { mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { describe, it } from "node:test";

import { contactSheetPagePaths, createContactSheet } from "./contact-sheet.js";

const silentLog = { info() {}, warn() {} };

/** Fake magick that writes the output path (last arg) and records each call's frames. */
function fakeMagick(calls) {
  return (_command, args) => {
    const outputPath = args.at(-1);
    calls.push({ frames: args.slice(1, args.indexOf("-tile")), outputPath });
    writeFileSync(outputPath, "x".repeat(2048));
    return { status: 0 };
  };
}

describe("contactSheetPagePaths", () => {
  it("keeps the output path when the frames fit one tile grid", () => {
    assert.deepEqual(contactSheetPagePaths("/out/lesson.jpg", 16), ["/out/lesson.jpg"]);
  });

  it("names one numbered sheet per tile grid when the frames overflow it", () => {
    assert.deepEqual(contactSheetPagePaths("/out/lesson.jpg", 22), [
      "/out/lesson-0.jpg",
      "/out/lesson-1.jpg",
    ]);
  });
});

describe("createContactSheet", () => {
  it("writes and reports one sheet per 4x4 grid when a lesson has more than 16 frames", async () => {
    const dir = mkdtempSync(join(tmpdir(), "contact-sheet-"));
    try {
      const frames = Array.from({ length: 22 }, (_, i) => join(dir, `frame_${i}.png`));
      const calls = [];

      const sheet = await createContactSheet(
        frames,
        join(dir, "lesson.jpg"),
        {},
        { spawnSync: fakeMagick(calls), log: silentLog },
      );

      const pages = [join(dir, "lesson-0.jpg"), join(dir, "lesson-1.jpg")];
      assert.deepEqual(
        calls.map(({ outputPath }) => outputPath),
        pages,
      );
      assert.ok(calls.every(({ frames: batch }) => batch.length <= 16));
      assert.deepEqual(
        calls.flatMap(({ frames: batch }) => batch),
        frames,
      );
      assert.deepEqual(sheet?.pagePaths, pages);
      assert.equal(sheet?.outputPath, pages[0]);
      assert.equal(sheet?.frameCount, 22);
    } finally {
      rmSync(dir, { recursive: true, force: true });
    }
  });
});
