import fs from "node:fs";
import os from "node:os";
import path from "node:path";

import { describe, expect, it, onTestFinished, vi } from "vitest";

import { finalizeVision, finalizeVisionSteps } from "./finalize-vision.js";

describe("finalize-vision orchestrator", () => {
  it("wraps the mechanical sub-chains in order, rendering an audit only when the slice has one", () => {
    const slice = fs.mkdtempSync(path.join(os.tmpdir(), "finalize-vision-"));
    onTestFinished(() => fs.rmSync(slice, { recursive: true, force: true }));
    const triage = ["merge-triage-json", "validate-triage-json", "render-triage-log"];
    const names = () => finalizeVisionSteps(slice).map((s) => s.name);
    expect(names()).toEqual([...triage, "render-key-frames-manifest"]);
    fs.mkdirSync(path.join(slice, "key-frames"));
    fs.writeFileSync(path.join(slice, "key-frames", "key-frame-quality-audit.json"), "{}");
    expect(names()).toEqual([...triage, "render-quality-audit", "render-key-frames-manifest"]);
  });

  it("runs the sub-chains sequentially in order", () => {
    const order = [];
    const steps = ["a", "b", "c"].map((name) => ({ name, run: () => order.push(name) }));
    const code = finalizeVision("/tmp/slice", { steps });
    expect(code).toBe(0);
    expect(order).toEqual(["a", "b", "c"]);
  });

  it("lists sub-chains on --dry-run without running them", () => {
    const run = vi.fn();
    const steps = ["a", "b"].map((name) => ({ name, run }));
    const code = finalizeVision("/tmp/slice", { dryRun: true, steps });
    expect(code).toBe(0);
    expect(run).not.toHaveBeenCalled();
  });

  it("short-circuits on the first failing sub-chain", () => {
    const order = [];
    const steps = [
      { name: "a", run: () => order.push("a") },
      {
        name: "b",
        run: () => {
          throw new Error("boom");
        },
      },
      { name: "c", run: () => order.push("c") },
    ];
    const code = finalizeVision("/tmp/slice", { steps });
    expect(code).toBe(1);
    expect(order).toEqual(["a"]);
  });
});
