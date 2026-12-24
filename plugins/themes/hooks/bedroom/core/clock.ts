import type { EngineInterface } from "claude-code";

import type { Local } from "./piece.js";

let cached = 0;

export async function readNow($: EngineInterface): Promise<number> {
  cached = await $.clock.now();
  return cached;
}

export function nowMs(): number {
  return cached;
}

export function local(ms: number): Local {
  const date = new Date(ms);
  const start = new Date(date.getFullYear(), 0, 1);
  const day =
    Math.floor(
      (new Date(date.getFullYear(), date.getMonth(), date.getDate()).getTime() - start.getTime()) /
        86_400_000,
    ) + 1;
  return { hours: date.getHours(), minutes: date.getMinutes(), day, year: date.getFullYear() };
}

export function minuteOfHalfDay(ms: number): number {
  const { hours, minutes } = local(ms);
  return (hours % 12) * 60 + minutes;
}

export async function heldGeneration($: EngineInterface): Promise<number | undefined> {
  return (await $.state.get({ plugin: "themes", key: "bedroom-chain" })).value;
}

export async function startMinuteChain(
  $: EngineInterface,
  onMinute: (gapMs: number) => void | Promise<void>,
): Promise<number> {
  const value = await heldGeneration($);
  let last = await readNow($);
  const generation = Math.max(last, (value ?? 0) + 1);
  await $.state.set({ plugin: "themes", key: "bedroom-chain" }, generation);
  const arm = (from: number): void => {
    $.clock.after(60_050 - (from % 60_000), async () => {
      const held = await heldGeneration($);
      if (held !== undefined && held > generation) return;
      if (held !== generation)
        await $.state.set({ plugin: "themes", key: "bedroom-chain" }, generation);
      const now = await readNow($);
      const gap = now - last;
      last = now;
      arm(now);
      await onMinute(gap);
    });
  };
  arm(last);
  return generation;
}
