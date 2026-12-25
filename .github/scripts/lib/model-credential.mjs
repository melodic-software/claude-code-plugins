import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdtempSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";

import { contractAtPin } from "./ci-workflows-at-pin.mjs";
import { evaluate, truthy } from "./gate-expression.mjs";

export function selectPin(...workflowTexts) {
  const pins = new Set(
    workflowTexts.flatMap((text) =>
      [
        ...text.matchAll(
          /uses: melodic-software\/ci-workflows\/\.github\/actions\/select-model-credential@(main)/g,
        ),
      ].map((m) => m[1]),
    ),
  );
  assert.equal(pins.size, 1, `one select-model-credential pin, found ${[...pins].join(", ")}`);
  return [...pins][0];
}

export async function loadSelect(pin) {
  const { HANDOFF_REASONS, handoffReason, leg, next, start } = await contractAtPin(pin);
  return { HANDOFF_REASONS, handoffReason, leg, next, start };
}

const status = (context) => (Object.is(context["cancelled()"], true) ? "cancelled" : "success");
export const runs = (condition, context) =>
  truthy(evaluate(condition, context, { status: status(context) }));

export const value = (input, context) => {
  if (!/^\s*\$\{\{[\s\S]*\}\}\s*$/.test(input)) return input.trim().replace(/^"(.*)"$/, "$1");
  const v = evaluate(input, context, { status: status(context) });
  return typeof v === "boolean" ? String(v) : v;
};

export function keySwitch(step, set) {
  const script = /\n {8}run: \|\n((?: {10}.*\n?)+)/.exec(step.text)[1].replace(/^ {10}/gm, "");
  const dir = mkdtempSync(path.join(tmpdir(), "key-switch-"));
  try {
    const output = path.join(dir, "output");
    const r = spawnSync("bash", ["-e", "-c", script], {
      env: { PATH: process.env.PATH, GITHUB_OUTPUT: output, METERED_ON: set },
      encoding: "utf8",
    });
    assert.equal(r.status, 0, r.stderr);
    return /^key-off=(.*)$/m.exec(readFileSync(output, "utf8"))[1];
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

export function launcherOutcomes(handoffReason, leg, fallbackReady) {
  const seen = new Map();
  for (const failureClass of ["", "credit-stop", "auth", "rate-limit", "other", "timeout"]) {
    for (const status of [undefined, 401, 402, 403, 429, 500]) {
      for (const limitStop of [false, true]) {
        for (const creditStop of [false, true]) {
          const reason = handoffReason({ leg }, failureClass, status, {
            fallbackReady,
            limitStop,
            creditStop,
          });
          seen.set(reason, { handoff: String(reason !== ""), reason });
        }
      }
    }
  }
  return [...seen.values()];
}
