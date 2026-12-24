import type { EngineInterface, Timer } from "claude-code";

import { readZone } from "../../context-zone-reader.js";
import { ctxOf } from "../core/context.js";
import type { Ctx, On, Piece } from "../core/piece.js";
import { hasStarted } from "../core/render.js";
import { flipped, isModEnabled } from "../core/settings.js";
import { failed } from "../core/telemetry.js";

export const HOLD_MS = 4000;

export async function publishedRank($: EngineInterface): Promise<number> {
  const [sid, now] = await Promise.all([$.session.id(), $.clock.now()]);
  return (await readZone($, sid, now))?.rank ?? 0;
}

let working = false;
let turn: string | undefined;
let hold: Timer | undefined;
let zone = 0;
let reads = 0;

function resend($: EngineInterface, why: string): Promise<void> {
  if (!hasStarted()) return Promise.resolve();
  return ctxOf($)
    .send(why)
    .catch((error) => failed("claude-tv", why, error));
}

function turnStarted($: EngineInterface, id: string): void {
  hold?.cancel();
  hold = undefined;
  turn = id;
  if (working) return;
  working = true;
  void resend($, "a turn starting");
}

function turnEnded($: EngineInterface, id: string): void {
  if (id !== turn) return;
  turn = undefined;
  hold?.cancel();
  hold = $.clock.after(HOLD_MS, () => {
    hold = undefined;
    if (turn !== undefined || !working) return;
    working = false;
    void resend($, "a turn ended");
  });
}

function stopped($: EngineInterface): void {
  hold?.cancel();
  hold = undefined;
  turn = undefined;
  if (!working) return;
  working = false;
  void resend($, "a Stop");
}

async function measured($: EngineInterface): Promise<void> {
  const seq = ++reads;
  const next = await publishedRank($);
  if (seq !== reads || next === zone) return;
  zone = next;
  await resend($, "the context zone changing");
}

export function hooks(on: On): void {
  on("turn.start", ($, e, next) => {
    if (!isModEnabled()) return next(e);
    if (e.agentId === undefined) turnStarted($, e.turnId);
    return next(e);
  });
  on("turn.complete", ($, e, next) => {
    if (!isModEnabled()) return next(e);
    if (e.agentId === undefined) turnEnded($, e.turnId);
    return next(e);
  });
  on("session.stop", ($, e, next) => {
    if (!isModEnabled()) return next(e);
    stopped($);
    return next(e);
  });
  on("session.measure", ($, e, next) => {
    if (!isModEnabled() || !hasStarted()) return next(e);
    measured($).catch((error) => failed("claude-tv", "reading the context zone", error));
    return next(e);
  });
}

export async function engineStart($: EngineInterface, ctx: Ctx): Promise<void> {
  const seq = ++reads;
  const rank = await publishedRank($);
  if (seq === reads) zone = rank;
  ctx.note(`claude-tv: the context zone rank ${zone}`);
}

async function signal(ctx: Ctx, args: readonly string[]): Promise<string> {
  const isOn = flipped((args[0] ?? "").toLowerCase(), ctx.setting("signal"));
  if (isOn === undefined) return "say on or off, as in /bedroom signal off; with neither, it flips";
  await ctx.save({ signal: isOn });
  await ctx.send(`/bedroom signal ${isOn ? "on" : "off"}`);
  return isOn
    ? "the television reacts to Claude: a soft flicker while a turn runs. It shows 3 to 5 seconds after a change"
    : "the television no longer reacts to Claude";
}

export const piece: Piece = {
  name: "claude-tv",
  fields: (ctx) => (ctx.setting("signal") ? { work: working ? 1 : 0, zone } : { work: 0, zone: 0 }),
  commands: { signal },
};
