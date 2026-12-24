import { ACCEPT, EVENTS, HURRY, STRIKE } from "./signals.gen.js";

export function strike(minute: number): number | undefined {
  if ((minute * STRIKE.every + STRIKE.shift) % STRIKE.modulo >= STRIKE.below) return undefined;
  return STRIKE.beatBase + ((minute * STRIKE.beatEvery + STRIKE.beatShift) % STRIKE.beatModulo);
}

export const STRIKE_SHOWS_MS = 4500;
export const STRIKE_GAP_MS = 20_000;

let forced: number | undefined;
export function noteForcedStrike(now: number, delay: number): number {
  forced = now + delay + STRIKE_SHOWS_MS;
  return forced;
}
export function forcedStrikeAt(): number | undefined {
  return forced;
}

let shaderFrom: number | undefined;
export function noteShaderStart(at: number | undefined): void {
  shaderFrom = at;
}

export function shaderStartedAt(): number | undefined {
  return shaderFrom;
}

export const APP_EASE_MS = 510;
export const SCREEN_TAKEN_MS = APP_EASE_MS + ACCEPT.screen * 1000;
export const TAKEN_MS = APP_EASE_MS + 400;

export function scheduledEventShows(at: number, hurrySentAt: number): boolean {
  if (shaderFrom === undefined || at < shaderFrom + EVENTS.after * 1000) return false;
  return at >= hurrySentAt + SCREEN_TAKEN_MS + HURRY.seconds * 1000;
}

export const CUE_START_SLACK_MS = 5000;

export function cueRefusal(now: number): string | undefined {
  if (shaderFrom === undefined)
    return "the shader is not running, and only the shader draws it: say /bedroom shader on";
  const ready = shaderFrom + EVENTS.after * 1000 + CUE_START_SLACK_MS;
  if (now >= ready) return undefined;
  return `the shader takes nothing in its first ${EVENTS.after} s after it starts, and it ${now < shaderFrom ? "has not started again yet" : "started just now"}: try again in ${Math.ceil((ready - now) / 1000)} s`;
}
