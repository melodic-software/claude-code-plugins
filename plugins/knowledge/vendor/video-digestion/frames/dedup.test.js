import assert from "node:assert/strict";
import { execFileSync, spawnSync } from "node:child_process";
import fs from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import { describe, it } from "node:test";

import {
  computeDHashFromGray9x8,
  deduplicateFrames,
  hammingDistanceHex,
  hashImageFile,
} from "./dedup.js";

const silentLog = { info() {}, warn() {} };
const hasFfmpeg = spawnSync("ffmpeg", ["-version"], { stdio: "ignore" }).status === 0;

describe("computeDHashFromGray9x8", () => {
  it("packs 64 horizontal pixel comparisons into 16 hex chars", () => {
    const increasing = Buffer.alloc(72);
    const decreasing = Buffer.alloc(72);
    for (let row = 0; row < 8; row++) {
      for (let col = 0; col < 9; col++) {
        increasing[row * 9 + col] = col * 20;
        decreasing[row * 9 + col] = (8 - col) * 20;
      }
    }
    assert.equal(computeDHashFromGray9x8(increasing), "0000000000000000");
    assert.equal(computeDHashFromGray9x8(decreasing), "ffffffffffffffff");
    assert.equal(
      hammingDistanceHex(computeDHashFromGray9x8(increasing), computeDHashFromGray9x8(decreasing)),
      64,
    );
  });

  it("rejects buffers whose byte count is not 72", () => {
    assert.throws(() => computeDHashFromGray9x8(Buffer.alloc(10)), /72 grayscale bytes/);
  });
});

describe("hashImageFile (ffmpeg 9x8 grayscale dHash)", () => {
  it("hashes identical frames identically and separates distinct frames", {
    skip: !hasFfmpeg,
  }, async () => {
    const dir = await fs.mkdtemp(path.join(os.tmpdir(), "dhash-ffmpeg-"));
    try {
      const a = path.join(dir, "scene_0001.png");
      const b = path.join(dir, "scene_0002.png");
      const c = path.join(dir, "scene_0003.png");
      execFileSync("ffmpeg", [
        "-v",
        "error",
        "-y",
        "-f",
        "lavfi",
        "-i",
        "testsrc=size=160x90:duration=1",
        "-frames:v",
        "1",
        a,
      ]);
      await fs.copyFile(a, b);
      execFileSync("ffmpeg", [
        "-v",
        "error",
        "-y",
        "-f",
        "lavfi",
        "-i",
        "mandelbrot=size=160x90",
        "-frames:v",
        "1",
        c,
      ]);

      const hashA = await hashImageFile(a);
      const hashB = await hashImageFile(b);
      const hashC = await hashImageFile(c);

      assert.match(hashA, /^[0-9a-f]{16}$/);
      assert.equal(hashA, hashB);
      assert.equal(hammingDistanceHex(hashA, hashB), 0);
      assert.ok(
        hammingDistanceHex(hashA, hashC) > 8,
        `expected distinct images to exceed threshold 8, got ${hammingDistanceHex(hashA, hashC)}`,
      );

      const deduped = await deduplicateFrames([a, b, c], {}, { log: silentLog });
      assert.equal(deduped.duplicates, 1);
      assert.equal(deduped.unique.length, 2);
    } finally {
      await fs.rm(dir, { recursive: true, force: true });
    }
  });

  it("rejects missing input files cleanly", { skip: !hasFfmpeg }, async () => {
    await assert.rejects(
      () => hashImageFile("/nonexistent-dhash-input-frame.png"),
      /ffmpeg dHash failed/,
    );
  });

  it("rejects when the configured ffmpeg binary cannot be spawned", async () => {
    await assert.rejects(
      () => hashImageFile("frame.png", { ffmpegBin: "nonexistent-ffmpeg-binary-xyz" }),
      /ffmpeg dHash spawn failed/,
    );
  });
});

describe("deduplicateFrames", () => {
  it("keeps each frame's time fields through deduplication", async () => {
    const frames = [
      {
        path: "/frames/scene_0001.png",
        file: "scene_0001.png",
        timestampSec: 12.5,
        timestampSource: "scene-detection",
      },
      {
        path: "/frames/interval_0003.png",
        file: "interval_0003.png",
        timestampSec: 60,
        timestampSource: "estimated",
        timestampMethod: "interval-index",
        timestampErrorSec: 15,
      },
      { path: "/frames/scene_0002.png", file: "scene_0002.png", timestampSec: null },
    ];
    const hashes = {
      "scene_0001.png": "0000",
      "interval_0003.png": "ffff",
      "scene_0002.png": "f0f0",
    };

    const result = await deduplicateFrames(
      frames,
      {},
      { hashImage: async (p) => hashes[p.split("/").pop()], log: silentLog },
    );

    assert.deepEqual(
      result.unique.map(
        ({ timestampSec, timestampSource, timestampMethod, timestampErrorSec }) => ({
          timestampSec,
          timestampSource,
          timestampMethod,
          timestampErrorSec,
        }),
      ),
      [
        {
          timestampSec: 12.5,
          timestampSource: "scene-detection",
          timestampMethod: undefined,
          timestampErrorSec: undefined,
        },
        {
          timestampSec: 60,
          timestampSource: "estimated",
          timestampMethod: "interval-index",
          timestampErrorSec: 15,
        },
        {
          timestampSec: null,
          timestampSource: undefined,
          timestampMethod: undefined,
          timestampErrorSec: undefined,
        },
      ],
    );
  });

  it("still accepts bare paths, which carry no time", async () => {
    const result = await deduplicateFrames(
      ["/frames/scene_0001.png", "/frames/scene_0002.png"],
      {},
      { hashImage: async () => "00ff", log: silentLog },
    );

    assert.equal(result.duplicates, 1);
    assert.deepEqual(
      result.frames.map((frame) => [frame.file, frame.timestampSec]),
      [
        ["scene_0001.png", null],
        ["scene_0002.png", null],
      ],
    );
  });
});
