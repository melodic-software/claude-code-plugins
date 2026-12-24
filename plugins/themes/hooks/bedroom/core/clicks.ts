import type { EngineInterface } from "claude-code";

import { purr } from "../pieces/sound.js";
import { HITS } from "../scene/lib.js";
import { readNow } from "./clock.js";
import { ctxOf } from "./context.js";
import type { Switch } from "./piece.js";
import { isHolding } from "./render.js";
import { switched } from "./switched.js";
import { note } from "./telemetry.js";
import { ask, clickScreen, isDirection } from "./values.js";

const CALIBRATION_POINT = { x: 1110, y: 906 };
let isCalibrating = false;

export function calibrateNext(): void {
  isCalibrating = true;
}

export function toViewBox(x: number, y: number, aspect: number): { x: number; y: number } {
  const width = Math.min(1600, 1000 * aspect);
  const height = Math.min(1000, 1600 / aspect);

  return { x: 800 + (x - 0.5) * width, y: 500 + (y - 0.5) * height };
}

export function hitsAt(x: number, y: number): string[] {
  return Object.entries(HITS)
    .filter(
      ([, [left, top, width, height]]) =>
        x >= left && x <= left + width && y >= top && y <= top + height,
    )
    .map(([name]) => name);
}

export function hitAt(x: number, y: number): string | undefined {
  return hitsAt(x, y)[0];
}

export function switchesAt(x: number, y: number): string[] {
  return [
    ...new Set(
      hitsAt(x, y)
        .filter((name) => name !== "cat")
        .map((name) => (name === "spine" ? "tape" : name)),
    ),
  ];
}

export function aspectFrom(x: number, y: number): number {
  const across = x - 0.5;
  const down = y - 0.5;
  const width = across > 0.02 ? (CALIBRATION_POINT.x - 800) / across : 1600;
  const height = down > 0.02 ? (CALIBRATION_POINT.y - 500) / down : 1000;
  const aspect = width < 1590 ? width / 1000 : height < 990 ? 1600 / height : 1.6;

  return Math.min(4, Math.max(0.5, aspect));
}

export async function handleClick(
  $: EngineInterface,
  point: { readonly x: number; readonly y: number },
): Promise<string | undefined> {
  await readNow($);
  const ctx = ctxOf($);
  if (isCalibrating) {
    isCalibrating = false;
    await ctx.save({ aspect: aspectFrom(point.x, point.y) });
    $.ui.toast(`bedroom: clicks calibrated (window shape ${ctx.saved.aspect.toFixed(2)})`);
    return "calibrated";
  }
  const at = toViewBox(point.x, point.y, ctx.saved.aspect);
  const struck = hitsAt(at.x, at.y);
  const keys = switchesAt(at.x, at.y) as Switch[];
  note(
    `click at ${point.x.toFixed(3)},${point.y.toFixed(3)} (room ${at.x.toFixed(0)},${at.y.toFixed(0)}) on ${struck.length === 0 ? "nothing" : struck.join(" and ")}`,
  );
  if (keys.length === 0) {
    if (!struck.includes("cat")) return undefined;
    $.ui.toast("the cat purrs");
    purr($);
    return "cat";
  }
  const state = { ...ctx.saved.state };
  for (const key of keys) state[key] = !state[key];
  const saving = ctx.save({ state });
  for (const key of keys) {
    const isOn = state[key];
    note(`${key} is now ${isOn ? "on" : "off"}`);
    switched($, ctx, key, isOn, "click");
    if (ctx.setting("shader") && !isDirection(key)) clickScreen($, key, isOn, ctx.nowMs);
  }
  if (!ctx.setting("shader") || isHolding()) void ask($, `a click on ${keys.join(" and ")}`);
  void saving.catch(() => undefined);
  return keys[0];
}
