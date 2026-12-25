import type { On } from "claude-code";

import type { Saved } from "./saved.js";
import type { SettingKey, SettingValue } from "./settings.js";

export type { On };
export const SWITCHES = ["tv", "tape", "console", "pc", "light", "lamp", "lava"] as const;
export type Switch = (typeof SWITCHES)[number];

export type Fields = { sun: number; weather: number; work: number; zone: number; hall: number };

export type Local = { hours: number; minutes: number; day: number; year: number };

export type Ctx = {
  readonly nowMs: number;
  local: () => Local;
  setting: <K extends SettingKey>(key: K) => SettingValue<K>;
  readonly saved: Saved;
  save: (patch: Partial<Saved>) => Promise<void>;
  fields: () => Fields;
  send: (cause: string, options?: { hurry?: boolean; stalled?: boolean }) => Promise<void>;
  cue: (id: number, cause: string) => Promise<number>;
  note: (line: string) => void;
};

export type Piece = {
  name: string;
  fields?: (ctx: Ctx) => Partial<Fields>;
  commands?: Record<string, (ctx: Ctx, args: readonly string[]) => string | Promise<string>>;
  tick?: (ctx: Ctx) => void | Promise<void>;
  switched?: (ctx: Ctx, name: Switch, isOn: boolean, by: "click" | "command") => void;
  room?: (ctx: Ctx) => { sun: number; weather: number } | undefined;
};

export const NOT_BUILT = "not in this build";
