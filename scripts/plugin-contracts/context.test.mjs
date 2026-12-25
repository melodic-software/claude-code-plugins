import assert from "node:assert/strict";
import { describe, it } from "node:test";

import { compareShrinkOnlyBaseline, resolveBaseCommit } from "./context.mjs";

describe("resolveBaseCommit", () => {
  it("skips cleanly when VALIDATE_CONTRACTS_BASE_REF is unset", () => {
    const base = resolveBaseCommit({ root: "/nonexistent", requestedBaseRef: "" });
    assert.equal(base.baseSha, null);
    assert.equal(base.baseRefLabel, null);
    assert.deepEqual(base.failures, []);
    assert.equal(base.notices.length, 1);
    assert.match(base.notices[0], /VALIDATE_CONTRACTS_BASE_REF unset/);
    assert.equal(base.readBaseFile("any.txt"), null);
    assert.deepEqual(base.diffNameOnly("plugins/*/retirements.yaml"), []);
  });

  it("reports a failure when requestedBaseRef does not resolve to a commit", () => {
    const base = resolveBaseCommit({
      root: "/nonexistent",
      requestedBaseRef: "origin/missing",
      gitText: () => {
        throw new Error("not a commit");
      },
    });
    assert.equal(base.baseSha, null);
    assert.equal(base.baseRefLabel, "origin/missing");
    assert.equal(base.failures.length, 1);
    assert.match(base.failures[0], /does not resolve to a commit/);
  });

  it("resolves merge-base when base ref differs from merge-base", () => {
    const calls = [];
    const base = resolveBaseCommit({
      root: "/nonexistent",
      requestedBaseRef: "origin/main",
      gitText: (args) => {
        calls.push(args);
        if (args[0] === "rev-parse") return "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\n";
        if (args[0] === "merge-base") return "1234567890abcdef1234567890abcdef12345678\n";
        if (args[0] === "show") return "base-file-content\n";
        if (args[0] === "diff") return "plugins/foo/retirements.yaml\n";
        throw new Error(`unexpected git call: ${args.join(" ")}`);
      },
    });
    assert.equal(base.baseSha, "1234567890abcdef1234567890abcdef12345678");
    assert.equal(base.baseRefLabel, "the merge-base of origin/main and HEAD (1234567890ab)");
    assert.deepEqual(base.failures, []);
    assert.deepEqual(base.notices, []);
    assert.equal(base.readBaseFile("scripts/foo.txt"), "base-file-content\n");
    assert.deepEqual(base.diffNameOnly("plugins/*/retirements.yaml"), [
      "plugins/foo/retirements.yaml",
    ]);
    assert.ok(calls.some((args) => args[0] === "show" && args[1].startsWith("1234567890ab")));
  });

  it("falls back to requestedBaseRef with a notice when merge-base fails", () => {
    const base = resolveBaseCommit({
      root: "/nonexistent",
      requestedBaseRef: "HEAD~1",
      gitText: (args) => {
        if (args[0] === "rev-parse") return "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb\n";
        if (args[0] === "merge-base") throw new Error("shallow");
        return "";
      },
    });
    assert.equal(base.baseSha, "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb");
    assert.equal(base.baseRefLabel, "HEAD~1");
    assert.deepEqual(base.failures, []);
    assert.equal(base.notices.length, 1);
    assert.match(base.notices[0], /no merge-base of HEAD~1 and HEAD/);
  });
});

describe("compareShrinkOnlyBaseline", () => {
  it("returns empty when currentEntries is empty", () => {
    const res = compareShrinkOnlyBaseline({
      baselinePath: "scripts/sample.txt",
      currentEntries: new Map(),
      base: { baseSha: null, baseRefLabel: null, readBaseFile: () => null },
      parseBase: () => new Set(),
      compareEntry: () => "should not run",
    });
    assert.deepEqual(res, { failures: [], notices: [] });
  });

  it("emits skip notice when baseSha is null", () => {
    const res = compareShrinkOnlyBaseline({
      baselinePath: "scripts/sample.txt",
      currentEntries: new Map([["a", 1]]),
      base: { baseSha: null, baseRefLabel: null, readBaseFile: () => null },
      parseBase: () => new Map(),
      compareEntry: () => null,
    });
    assert.deepEqual(res.failures, []);
    assert.equal(res.notices.length, 1);
    assert.match(
      res.notices[0],
      /no base commit to read; scripts\/sample\.txt's shrink-only check/,
    );
  });

  it("emits skip notice when base has no copy of the baseline", () => {
    const res = compareShrinkOnlyBaseline({
      baselinePath: "scripts/sample.txt",
      currentEntries: new Map([["a", 1]]),
      base: { baseSha: "abc123", baseRefLabel: "origin/main", readBaseFile: () => null },
      parseBase: () => new Map(),
      compareEntry: () => null,
    });
    assert.deepEqual(res.failures, []);
    assert.equal(res.notices.length, 1);
    assert.match(res.notices[0], /has no copy at origin\/main/);
  });

  it("delegates per-entry comparison and collects failures", () => {
    const res = compareShrinkOnlyBaseline({
      baselinePath: "scripts/sample.txt",
      currentEntries: new Map([
        ["kept", 400],
        ["raised", 500],
        ["added", 350],
      ]),
      base: {
        baseSha: "abc123",
        baseRefLabel: "HEAD",
        readBaseFile: () => "kept 400\nraised 450\n",
      },
      parseBase: (text) =>
        new Map(
          text
            .trim()
            .split("\n")
            .map((line) => {
              const [k, v] = line.split(" ");
              return [k, Number(v)];
            }),
        ),
      compareEntry: (key, val, baseMap, label) => {
        const prev = baseMap.get(key);
        if (prev === undefined) return `${key} added vs ${label}`;
        if (val > prev) return `${key} raised ${prev}->${val} vs ${label}`;
        return null;
      },
    });
    assert.deepEqual(res.notices, []);
    assert.deepEqual(res.failures, ["raised raised 450->500 vs HEAD", "added added vs HEAD"]);
  });
});
