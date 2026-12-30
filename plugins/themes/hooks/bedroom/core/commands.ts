import type { EngineInterface } from "claude-code";

import { commandPieces } from "../pieces/index.js";
import type { Titles } from "../scene/lib.js";
import { BUILD } from "./build.js";
import { calibrateNext } from "./clicks.js";
import { readNow } from "./clock.js";
import { builtPieces, ctxOf } from "./context.js";
import { type Ctx, NOT_BUILT, SWITCHES, type Switch } from "./piece.js";
import {
  clearLook,
  coveringPlugin,
  holdShader,
  isShaderRunning,
  noteAsked,
  setLook,
} from "./render.js";
import { defaults, TITLE_KEYS } from "./saved.js";
import { flipped, OVERRIDES, type Override } from "./settings.js";
import { ACCEPT } from "./signals.gen.js";
import { switched } from "./switched.js";
import { busiestMinute, failed, messageOf, note, stats } from "./telemetry.js";
import { ask, commandScreen, commandSwitch, isDirection, SECOND_STEP_MS } from "./values.js";

export const TITLE_CAPS = {
  console: 24,
  tape: 24,
  pennant: 12,
  "pennant-top": 16,
} as const satisfies Record<(typeof TITLE_KEYS)[number], number>;
export type TitleKey = keyof typeof TITLE_CAPS;
export const MOST = { dim: 80, glass: 95, blur: 40 } as const;

export function withTitle(titles: Titles, key: TitleKey, text: string): Titles {
  const next = { ...titles };
  const trimmed = text.trim();

  if (trimmed === "") {
    delete next[key];
  } else {
    next[key] = (key.startsWith("pennant") ? trimmed.toUpperCase() : trimmed).slice(
      0,
      TITLE_CAPS[key],
    );
  }

  return next;
}

const PIECE_WORDS = ["time", "date", "weather", "signal", "hall", "sound"];
const WORDS = `The switches are ${SWITCHES.join(", ")}; also status, posters, dim, glass, blur, title (console, tape, pennant, pennant-top), shader, instant, sync, stats, calibrate, reset, on, off, ${PIECE_WORDS.join(", ")}, and <setting> default`;

export function describe(ctx: Ctx): string {
  const state = ctx.saved.state;
  const on = SWITCHES.filter((name) => state[name]);
  const off = SWITCHES.filter((name) => !state[name]);

  return `on: ${on.join(", ") || "nothing"}. off: ${off.join(", ") || "nothing"}. posters: ${state.posters}. dim: ${Math.round(ctx.saved.dim * 100)}`;
}

const extra: Partial<Record<Switch, number>> = {};
export function extraMsOf(key: Switch): number {
  return extra[key] ?? 0;
}

async function sync($: EngineInterface, why: string): Promise<void> {
  holdShader($, why);
  await ask($, why);
}

async function redraw($: EngineInterface, why: string): Promise<void> {
  noteAsked();
  await ask($, why);
}

type Call = { ctx: Ctx; word: string; value: string; rest: string };

function statusCommand(ctx: Ctx): string {
  const covering = coveringPlugin();
  return covering === undefined
    ? describe(ctx)
    : `the room is covered by the ${covering} theme; /bedroom on puts it back. ${describe(ctx)}`;
}

async function offCommand($: EngineInterface): Promise<string> {
  const cleared = await clearLook($);
  return cleared.isDrawn ? "the theme is cleared" : "cleared";
}

async function onCommand($: EngineInterface, ctx: Ctx): Promise<string> {
  const wasCovered = coveringPlugin() !== undefined;
  const set = await setLook($, ctx);
  if (!set.isDrawn) return `not drawn: ${set.reason}`;
  if (!wasCovered) return "the room is on";
  await sync($, "the room set again");
  return "the room is back";
}

async function followSetting({ ctx, word }: Call): Promise<string> {
  await ctx.save({ [word]: undefined });
  await ctx.send(`/bedroom ${word} default`, { hurry: true });
  return `${word} follows its setting again (now ${String(ctx.setting(word as Override))})`;
}

async function shaderCommand($: EngineInterface, { ctx, word, value }: Call): Promise<string> {
  const isOn = flipped(value, ctx.setting("shader"));
  if (isOn === undefined) return `say on or off, as in /bedroom ${word} off`;
  await ctx.save({ shader: isOn });
  await redraw($, `/bedroom ${word}`);
  if (word === "instant") {
    return isOn
      ? "instant switching is on: the television changes without sending the room again"
      : "instant switching is off: every change sends the room again";
  }
  return isOn
    ? "the shader is on: the switches change without sending the room again"
    : "the shader is off for this session, for diagnosis: the hand-drawn room shows alone, with no fades, clock or lamp light, and every change sends it again";
}

async function panelCommand(
  $: EngineInterface,
  { ctx, value }: Call,
  word: "glass" | "blur",
): Promise<string> {
  const amount = Number(value);
  const most = MOST[word];
  if (value === "" || !Number.isFinite(amount) || amount < 0 || amount > most) {
    return `give a number from 0 to ${most}, as in /bedroom ${word} ${word === "glass" ? 30 : 4}. glass is how solid the panels over the room are (now ${Math.round(ctx.saved.glass * 100)}); blur is how much they blur it (now ${ctx.saved.blur})`;
  }
  await ctx.save(word === "glass" ? { glass: amount / 100 } : { blur: amount });
  const set = await setLook($, ctx);
  return set.isDrawn
    ? `glass ${Math.round(ctx.saved.glass * 100)}, blur ${ctx.saved.blur}`
    : `not drawn: ${set.reason}`;
}

async function titleCommand($: EngineInterface, { ctx, value, rest }: Call): Promise<string> {
  if (!(TITLE_KEYS as readonly string[]).includes(value)) {
    return `say which: /bedroom title console|tape|pennant|pennant-top <text>; with no text it goes back to the default. Now: ${TITLE_KEYS.map((key) => `${key} "${ctx.saved.titles[key] ?? "default"}"`).join(", ")}`;
  }
  const key = value as TitleKey;
  const titles = withTitle(ctx.saved.titles, key, rest);
  await ctx.save({ titles });
  await redraw($, `/bedroom title ${key}`);
  return `the ${key} title is ${titles[key] === undefined ? "the default" : `"${titles[key]}"`}; this sends the room once`;
}

function statsCommand(ctx: Ctx): string {
  return `renders: ${stats.renders}. room sent: ${stats.roomSends}. changed by numbers only: ${stats.valueOnly} (most in one minute this hour: ${busiestMinute(ctx.nowMs)}). last render asked ${stats.askMs.toFixed(1)} ms after the change, built in ${stats.buildMs.toFixed(1)} ms (slowest ${stats.maxBuildMs.toFixed(1)} ms). room size: ${stats.chars} of 131072 characters. shader: ${ctx.setting("shader") ? "on" : "off"}. build: ${BUILD}`;
}

function calibrateCommand(): string {
  calibrateNext();
  return "click the bottom-left corner of the front of the dresser";
}

async function syncCommand($: EngineInterface): Promise<string> {
  await sync($, "/bedroom sync");
  return "the room shows alone for 7 seconds, then the shader comes back with every switch as saved";
}

async function resetCommand($: EngineInterface, ctx: Ctx): Promise<string> {
  const keep = { aspect: ctx.saved.aspect, titles: ctx.saved.titles };
  for (const key of SWITCHES) extra[key] = 0;
  await ctx.save({
    ...defaults(),
    ...keep,
    ...Object.fromEntries(OVERRIDES.map((key) => [key, undefined])),
  });
  await setLook($, ctx);
  noteAsked();
  await sync($, "/bedroom reset");
  return describe(ctx);
}

async function dimCommand($: EngineInterface, { ctx, value }: Call): Promise<string> {
  const percent = Number(value);
  if (!Number.isFinite(percent) || percent < 0 || percent > MOST.dim)
    return `give a number from 0 to ${MOST.dim}, as in /bedroom dim 30`;
  await ctx.save({ dim: percent / 100 });
  await redraw($, "/bedroom dim");
  return describe(ctx);
}

async function postersCommand($: EngineInterface, { ctx, value }: Call): Promise<string> {
  if (value !== "plain") return "posters is plain";
  await ctx.save({ state: { ...ctx.saved.state, posters: value } });
  await redraw($, "/bedroom posters");
  return describe(ctx);
}

// Why: the engine follows $ only into functions that are called by name, so this is no table of functions.
async function ownCommand($: EngineInterface, call: Call): Promise<string | undefined> {
  const { ctx } = call;
  switch (call.word) {
    case "":
    case "status":
      return statusCommand(ctx);
    case "off":
      return offCommand($);
    case "on":
      return onCommand($, ctx);
    case "shader":
    case "instant":
      return shaderCommand($, call);
    case "glass":
    case "blur":
      return panelCommand($, call, call.word);
    case "title":
      return titleCommand($, call);
    case "stats":
      return statsCommand(ctx);
    case "calibrate":
      return calibrateCommand();
    case "sync":
      return syncCommand($);
    case "reset":
      return resetCommand($, ctx);
    case "dim":
      return dimCommand($, call);
    case "posters":
      return postersCommand($, call);
    default:
      return undefined;
  }
}

// Invariant: false means that the switch already stands there and nothing was saved or sent.
async function turnSwitch(
  $: EngineInterface,
  ctx: Ctx,
  key: Switch,
  isOn: boolean,
): Promise<boolean> {
  const belief = ctx.saved.state[key];
  const save = (): Promise<void> => ctx.save({ state: { ...ctx.saved.state, [key]: isOn } });

  if (isShaderRunning() && isDirection(key)) {
    const order = commandSwitch(key, isOn ? 1 : 0, belief);
    if (order === "already") return false;
    extra[key] = order === "turned" ? SECOND_STEP_MS : 0;
    await save();
    await redraw($, `/bedroom ${key}`);
    return true;
  }
  if (belief === isOn) return false;
  if (isShaderRunning() && !isDirection(key)) {
    await save();
    noteAsked();
    extra[key] =
      (await commandScreen($, key, isOn ? 1 : 0, `/bedroom ${key}`)) + ACCEPT.screen * 1000;
    return true;
  }
  extra[key] = 0;
  await save();
  await redraw($, `/bedroom ${key}`);
  return true;
}

async function switchCommand($: EngineInterface, call: Call, key: Switch): Promise<string> {
  const { ctx, value } = call;
  const isOn = flipped(value, ctx.saved.state[key]);
  if (isOn === undefined) return `say on or off, as in /bedroom ${key} off; with neither, it flips`;
  const isShaded = isShaderRunning();

  if (!(await turnSwitch($, ctx, key, isOn))) {
    const already = `the ${key} is already ${isOn ? "on" : "off"}`;
    return isShaded
      ? `${already}. If the room shows it otherwise, /bedroom sync draws every switch from what is saved`
      : already;
  }
  switched($, ctx, key, isOn, "command");
  return describe(ctx);
}

async function pieceCommand(
  $: EngineInterface,
  { ctx, word }: Call,
  args: string[],
): Promise<string> {
  const answer = await commandPieces($, ctx, word, args);
  if (answer !== undefined) return answer;
  for (const piece of builtPieces()) {
    const handler = piece.commands?.[word];
    if (handler === undefined) continue;
    try {
      return await handler(ctx, args);
    } catch (error) {
      failed(piece.name, `${word} command`, error);
      return `the ${piece.name} piece could not answer: ${messageOf(error)}`;
    }
  }
  if (PIECE_WORDS.includes(word)) return NOT_BUILT;
  return `no such setting. ${WORDS}`;
}

export async function runCommand($: EngineInterface, args: string): Promise<string> {
  await readNow($);
  const ctx = ctxOf($);
  const words = args.trim().split(/ +/);
  const word = (words[0] ?? "").toLowerCase();
  const value = (words[1] ?? "").toLowerCase();
  const call: Call = { ctx, word, value, rest: words.slice(2).join(" ") };
  note(`/bedroom ${word}`);

  if ((OVERRIDES as readonly string[]).includes(word) && value === "default") {
    return followSetting(call);
  }
  const answer = await ownCommand($, call);
  if (answer !== undefined) return answer;
  const key = SWITCHES.find((name) => name === word);
  if (key !== undefined) return switchCommand($, call, key);
  return pieceCommand($, call, words.slice(1));
}
