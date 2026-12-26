// test-scope: lib/hook-stdin-bounded.mjs
import assert from "node:assert/strict";
import { PassThrough } from "node:stream";
import { describe, test } from "node:test";

import { readStdinBounded } from "./hook-stdin-bounded.mjs";

describe("readStdinBounded option validation", () => {
  test("requires explicit timeoutKind, timeoutMs, and maxBytes", () => {
    assert.throws(() => readStdinBounded(), RangeError);
    assert.throws(
      () => readStdinBounded({ timeoutKind: "fixed", timeoutMs: 50, maxBytes: 64 }),
      RangeError,
    );
    assert.throws(
      () => readStdinBounded({ timeoutKind: "idle", timeoutMs: 0, maxBytes: 64 }),
      RangeError,
    );
    assert.throws(
      () => readStdinBounded({ timeoutKind: "idle", timeoutMs: Number.NaN, maxBytes: 64 }),
      RangeError,
    );
    assert.throws(
      () => readStdinBounded({ timeoutKind: "idle", timeoutMs: 50, maxBytes: 0 }),
      RangeError,
    );
    assert.throws(
      () => readStdinBounded({ timeoutKind: "idle", timeoutMs: 50, maxBytes: 1.5 }),
      RangeError,
    );
    assert.throws(
      () => readStdinBounded({ timeoutKind: "idle", timeoutMs: 50, maxBytes: 64, stopWhen: "no" }),
      TypeError,
    );
  });
});

describe("readStdinBounded stream handling", () => {
  test("assembles split chunks into one complete payload", async () => {
    const stream = new PassThrough();
    const pending = readStdinBounded({
      stream,
      timeoutKind: "idle",
      timeoutMs: 500,
      maxBytes: 1024,
    });
    stream.write('{"tool":');
    await new Promise((r) => setTimeout(r, 15));
    stream.write('"Bash",');
    await new Promise((r) => setTimeout(r, 15));
    stream.end('"ok":true}');
    const res = await pending;
    assert.deepEqual(res, {
      status: "complete",
      text: '{"tool":"Bash","ok":true}',
      bytes: 25,
    });
  });

  test("decodes multi-byte UTF-8 characters split across chunk boundaries", async () => {
    const stream = new PassThrough();
    const payload = '{"note":"café — 日本語 🚀"}';
    const raw = Buffer.from(payload, "utf8");
    const pending = readStdinBounded({
      stream,
      timeoutKind: "idle",
      timeoutMs: 500,
      maxBytes: raw.length,
    });
    for (let i = 0; i < raw.length; i += 1) {
      stream.write(raw.subarray(i, i + 1));
    }
    stream.end();
    const res = await pending;
    assert.deepEqual(res, {
      status: "complete",
      text: payload,
      bytes: raw.length,
    });
  });

  test("idle timeout resets on each chunk and stalls after silence", async () => {
    const stream = new PassThrough();
    const pending = readStdinBounded({
      stream,
      timeoutKind: "idle",
      timeoutMs: 80,
      maxBytes: 1024,
    });
    stream.write("part1-");
    await new Promise((r) => setTimeout(r, 45));
    stream.write("part2-");
    await new Promise((r) => setTimeout(r, 45));
    stream.write("part3");
    const res = await pending;
    assert.equal(res.status, "stalled");
    assert.equal(res.text, "part1-part2-part3");
    assert.equal(res.bytes, 17);
  });

  test("deadline timeout fires on total elapsed time even while chunks keep arriving", async () => {
    const stream = new PassThrough();
    const pending = readStdinBounded({
      stream,
      timeoutKind: "deadline",
      timeoutMs: 90,
      maxBytes: 1024,
    });
    const drip = setInterval(() => {
      if (!stream.destroyed) stream.write("a");
    }, 25);
    try {
      const res = await pending;
      assert.equal(res.status, "stalled");
      assert.ok(res.bytes > 0);
    } finally {
      clearInterval(drip);
      stream.destroy();
    }
  });

  test("oversized payload settles immediately as oversized with empty text", async () => {
    const stream = new PassThrough();
    const pending = readStdinBounded({
      stream,
      timeoutKind: "idle",
      timeoutMs: 500,
      maxBytes: 10,
    });
    stream.write("12345");
    stream.write("678901");
    const res = await pending;
    assert.deepEqual(res, {
      status: "oversized",
      text: "",
      bytes: 11,
    });
  });

  test("byte cap counts UTF-8 bytes rather than UTF-16 code units", async () => {
    const stream = new PassThrough();
    const emoji = "🚀";
    const pending = readStdinBounded({
      stream,
      timeoutKind: "idle",
      timeoutMs: 500,
      maxBytes: 3,
    });
    stream.end(emoji);
    const res = await pending;
    assert.deepEqual(res, {
      status: "oversized",
      text: "",
      bytes: 4,
    });
  });

  test("stream error settles as error and clears timers", async () => {
    const stream = new PassThrough();
    const pending = readStdinBounded({
      stream,
      timeoutKind: "deadline",
      timeoutMs: 5000,
      maxBytes: 1024,
    });
    const boom = new Error("broken pipe");
    stream.emit("error", boom);
    const res = await pending;
    assert.equal(res.status, "error");
    assert.equal(res.text, "");
    assert.equal(res.bytes, 0);
    assert.equal(res.error, boom);
  });

  test("stopWhen settles early without waiting for EOF", async () => {
    const stream = new PassThrough();
    const pending = readStdinBounded({
      stream,
      timeoutKind: "deadline",
      timeoutMs: 5000,
      maxBytes: 1024,
      stopWhen: (text) => {
        try {
          JSON.parse(text);
          return true;
        } catch {
          return false;
        }
      },
    });
    stream.write('{"session_id":"s1",');
    await new Promise((r) => setTimeout(r, 15));
    stream.write('"source":"resume"}');
    const res = await pending;
    assert.deepEqual(res, {
      status: "complete",
      text: '{"session_id":"s1","source":"resume"}',
      bytes: 37,
    });
  });
});
