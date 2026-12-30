import { local } from "../core/clock.js";
import type { Ctx } from "../core/piece.js";
import type { Saved } from "../core/saved.js";
import { ACCEPT, HURRY, WORLD } from "../core/signals.gen.js";
import type { worldMove } from "../core/values.js";
import { chosen } from "./sound-bank.js";
import { rowStarts, sunTimes } from "./time.js";

export const START_FADE_MS = 1500;

export const PICTURE_LAG_MS = 500 + ACCEPT.world * 1000;
export const HURRIED_MS = Math.round(1000 / HURRY.pace);
export const WEATHER_EASE_MS = 90_000;
export const SUN_FADE_MS = 30_000;

export type Sky = { sun: number; weather: number };

export const DUSK = 0;
export const EVENING = 1;
const NIGHT = 2;
const PREDAWN = 3;
export const NOON = 6;
const GOLDEN = 7;

export function bedOf(saved: Saved, sky: Sky, afternoon?: number): string | undefined {
  if (sky.weather >= 2) {
    const rain = chosen(saved, "rain");
    return sky.weather === 2 ? rain.rain : sky.weather === 3 ? rain.downpour : rain.storm;
  }
  if (sky.sun === NOON) return afternoon === undefined ? undefined : chosen(saved, "cicadas").bed;
  if (sky.sun === GOLDEN || sky.sun === DUSK) return chosen(saved, "cicadas").bed;
  if (sky.sun === EVENING) return chosen(saved, "night").evening;
  if (sky.sun === NIGHT || sky.sun === PREDAWN) return chosen(saved, "night").late;
  return undefined;
}

export const BUILD_LEVEL = 0.25;
export const EVENING_LEVEL = 0.5;
export const NIGHT_LEVEL = 0.4;
export const PREDAWN_LEVEL = 0.3;
export function levelOf(sky: Sky, afternoon = 0, continuous = false): number {
  if (sky.weather >= 2) return 1;
  const share = Math.min(1, Math.max(0, afternoon));
  if (sky.sun === NOON)
    return (
      BUILD_LEVEL +
      (1 - BUILD_LEVEL) *
        (continuous ? share : Math.floor(share * AFTERNOON_STEPS) / AFTERNOON_STEPS)
    );
  if (sky.sun === EVENING) return EVENING_LEVEL;
  if (sky.sun === NIGHT) return NIGHT_LEVEL;
  if (sky.sun === PREDAWN) return PREDAWN_LEVEL;
  return 1;
}
export const BUILD_FROM_MIN = 270;
export const AFTERNOON_STEPS = 12;
export const EVENING_FADE_MS = 75 * 60_000;

const minuteOfDay = (now: number): number => {
  const { hours, minutes } = local(now);
  return hours * 60 + minutes + (now % 60_000) / 60_000;
};

export function eveningOf(ctx: Ctx, now: number): { share: number; leftMs: number } | undefined {
  if (ctx.setting("time") !== "auto") return undefined;
  const span = EVENING_FADE_MS / 60_000;
  const gone = Math.min(
    span,
    (minuteOfDay(now) - rowStarts(...sunTimes(ctx))[EVENING]! + 1440) % 1440,
  );
  return { share: gone / span, leftMs: (span - gone) * 60_000 };
}

export function afternoonOf(ctx: Ctx, now: number): { share: number; leftMs: number } | undefined {
  if (ctx.setting("time") !== "auto") return undefined;
  const [sunrise, sunset] = sunTimes(ctx);
  const golden = rowStarts(sunrise, sunset)[GOLDEN]!;
  const from = sunset - BUILD_FROM_MIN;
  const minute = minuteOfDay(now);
  if (minute < from) return undefined;
  const span = golden - from;
  return {
    share: Math.min(1, (minute - from) / span),
    leftMs: Math.max(0, golden - minute) * 60_000,
  };
}

export function shownOf(
  move: ReturnType<typeof worldMove>,
  fields: Sky,
  was: Sky | undefined,
  now: number,
): { sky: Sky; at: number; fadeMs: number } | undefined {
  if (move.at === Number.NEGATIVE_INFINITY)
    return { sky: { sun: fields.sun, weather: fields.weather }, at: now, fadeMs: START_FADE_MS };
  if (move.code > WORLD.top) return undefined;
  const sky = {
    sun: move.code % WORLD.sun,
    weather: Math.floor(move.code / WORLD.sun) % WORLD.weather,
  };
  const hurried =
    move.hurryWaits || move.hurryAt >= move.at || move.at - move.hurryAt < HURRY.seconds * 1000;
  const weatherMoved = was === undefined || was.weather !== sky.weather;
  return {
    sky,
    at: move.at + PICTURE_LAG_MS,
    fadeMs: hurried ? HURRIED_MS : weatherMoved ? WEATHER_EASE_MS : SUN_FADE_MS,
  };
}
