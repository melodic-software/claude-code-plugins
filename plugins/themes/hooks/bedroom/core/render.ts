import type { EngineInterface, ThemeSetArgs } from "claude-code";

import { makeColors } from "../../make-colors.js";
import { bedroomSvg } from "../scene.js";
import { minuteOfHalfDay, nowMs } from "./clock.js";
import { builtPieces } from "./context.js";
import type { Ctx, Piece } from "./piece.js";
import { noteShaderStart } from "./schedule.js";
import { countValueOnly, failedOnce, flush, note, stats } from "./telemetry.js";
import { ask, lastCause, nextValues, REASK_MS, startShader } from "./values.js";

export const SCENE = "bedroom";
export const SETTLE_MS = 7000;

const { theme, problems } = makeColors({
  label: "Bedroom",
  only: "dark",
  roles: {
    accent: "#5b8cff",
    danger: "#e0564a",
    success: "#6fbf6a",
    warning: "#e8a23c",
    pro: "#b48be0",
  },
  dark: {
    gray: {
      anchors: {
        "surface-0": "#0f1120",
        "surface-1": "#15182a",
        "surface-2": "#1a1e33",
        "surface-3": "#1e223a",
        "text-primary": "#efe9db",
        "text-secondary": "#c9c3b6",
        "text-muted": "#a39fa8",
      },
    },
  },
});
export const colorProblems = problems;

export function lookOf(ctx: Ctx): ThemeSetArgs {
  return {
    colors: theme,
    backdrop: {
      scene: SCENE,
      glass: { blur: ctx.saved.blur, tint: "#0b0d18", opacity: ctx.saved.glass },
    },
  };
}

let isThemeSet = false;
let coveredBy: string | undefined;
export function isThemeOn(): boolean {
  return isThemeSet;
}

export function coveringPlugin(): string | undefined {
  return isThemeSet ? coveredBy : undefined;
}

export function markCovered(plugin: string): void {
  coveredBy = plugin;
}

export async function setLook(
  $: EngineInterface,
  ctx: Ctx,
): Promise<Awaited<ReturnType<EngineInterface["theme"]["set"]>>> {
  const set = await $.theme.set(lookOf(ctx));
  isThemeSet = true;
  coveredBy = undefined;
  return set;
}

export async function clearLook(
  $: EngineInterface,
): Promise<Awaited<ReturnType<EngineInterface["theme"]["clear"]>>> {
  const cleared = await $.theme.clear();
  isThemeSet = false;
  coveredBy = undefined;
  return cleared;
}

let shaderSource = "";
let lastSource = "";
let holdUntil = 0;
let holdTimer: { cancel: () => void } | undefined;
let isShaderShown = false;
let isReasking = false;
let askedAt: number | undefined;

let isStarted = false;
export function markStarted(): void {
  isStarted = true;
}

export function hasStarted(): boolean {
  return isStarted;
}

export function isShaderRunning(): boolean {
  return isShaderShown;
}

export function noteAsked(): void {
  askedAt = performance.now();
}

export function holdShader($: EngineInterface, why: string): void {
  holdUntil = nowMs() + SETTLE_MS;
  isShaderShown = false;
  noteShaderStart(holdUntil);
  note(`${why}: drawing the room alone for ${SETTLE_MS} ms`);
  holdTimer?.cancel();
  holdTimer = $.clock.after(SETTLE_MS, () => {
    holdTimer = undefined;
    void ask($, "the room settling");
  });
}

export function isHolding(): boolean {
  return nowMs() < holdUntil || shaderSource === "";
}

function roomOfPiece(piece: Piece, ctx: Ctx): { sun: number; weather: number } | undefined {
  try {
    return piece.room?.(ctx);
  } catch (error) {
    failedOnce(piece.name, "room", error);
    return undefined;
  }
}

export function shaderRoom(ctx: Ctx): string {
  const saved = ctx.saved;
  return bedroomSvg(
    {
      ...saved.state,
      tv: true,
      lava: false,
      pc: true,
      lamp: false,
      tape: false,
      console: false,
      light: true,
      titles: saved.titles,
      underShader: true,
    },
    saved.dim,
  );
}

export function wholeRoom(ctx: Ctx): string {
  const saved = ctx.saved;
  const look = ctx.setting("shader")
    ? undefined
    : builtPieces()
        .map((piece) => roomOfPiece(piece, ctx))
        .find((given) => given !== undefined);
  return bedroomSvg(
    { ...saved.state, titles: saved.titles, ...(look === undefined ? {} : { look }) },
    saved.dim,
  );
}

function counted(source: string, startedAt: number): void {
  const buildMs = performance.now() - startedAt;
  stats.renders += 1;
  stats.buildMs = buildMs;
  stats.maxBuildMs = Math.max(stats.maxBuildMs, buildMs);
  stats.chars = source.length;
  if (askedAt !== undefined) {
    stats.askMs = startedAt - askedAt;
    askedAt = undefined;
  }
  if (source !== lastSource) {
    stats.roomSends += 1;
    lastSource = source;
  }
}

function drawAlone(
  $: EngineInterface,
  ctx: Ctx,
  startedAt: number,
  how: string,
): { source: string } {
  isShaderShown = false;
  const source = wholeRoom(ctx);
  counted(source, startedAt);
  note(`render ${stats.renders} after ${lastCause()}: ${how}`);
  flush($);
  return { source };
}

export function draw(
  $: EngineInterface,
  ctx: Ctx,
): { source: string; values?: Readonly<Record<string, number>> } {
  const startedAt = performance.now();
  const now = nowMs();
  if (!ctx.setting("shader")) {
    shaderSource = "";
    noteShaderStart(undefined);
    return drawAlone($, ctx, startedAt, "shader off");
  }
  if (!isStarted) return { source: wholeRoom(ctx) };
  const lit = shaderRoom(ctx);
  if (lit !== shaderSource) {
    shaderSource = lit;
    holdShader($, "the room changed");
  }
  if (now < holdUntil) return drawAlone($, ctx, startedAt, "the room alone");
  const isNewRoom = lit !== lastSource;
  counted(lit, startedAt);
  if (!isShaderShown) {
    isShaderShown = true;
    startShader(ctx.saved.state, ctx.fields(), minuteOfHalfDay(now), now);
    noteShaderStart(now);
    note("the shader starts, every value at its target");
  } else if (!isNewRoom) {
    countValueOnly(now);
  }
  const { values, moved, waits } = nextValues(now);
  note(
    `render ${stats.renders} after ${lastCause()}: ${moved.length > 0 ? `values moved: ${moved.join(", ")}` : "numbers only"}`,
  );
  flush($);
  if (waits && !isReasking) {
    isReasking = true;
    $.clock.after(REASK_MS, () => {
      isReasking = false;
      void ask($, "values still waiting");
    });
  }
  return { source: lit, values };
}
