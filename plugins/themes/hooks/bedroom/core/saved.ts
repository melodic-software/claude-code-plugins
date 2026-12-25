import type { EngineInterface } from "claude-code";

import { DEFAULT_STATE, type State, type Titles } from "../scene/lib.js";

export const STORE_KEY = "bedroom:saved";

export type Saved = {
  state: State;
  dim: number;
  aspect: number;
  glass: number;
  blur: number;
  titles: Titles;
  time?: string;
  date?: string;
  weather?: string;
  lightning?: string;
  sound?: boolean;
  signal?: boolean;
  hall?: boolean;
  shader?: boolean;
  volume?: number;
  bank?: Partial<Record<string, string>>;
  objects?: boolean;
};

export const DEFAULT_VOLUME = 70;
export const volumeOf = (kept: Saved): number => kept.volume ?? DEFAULT_VOLUME;
export const objectsOn = (kept: Saved): boolean => kept.objects ?? true;

export const DEFAULT_ASPECT = 2000 / 1062;
export const defaults = (): Saved => ({
  state: { ...DEFAULT_STATE },
  dim: 0,
  aspect: DEFAULT_ASPECT,
  glass: 0,
  blur: 0,
  titles: {},
});

let saved: Saved = defaults();

export function current(): Saved {
  return saved;
}

const number = (value: unknown, fallback: number): number =>
  typeof value === "number" && Number.isFinite(value) ? value : fallback;
export const TITLE_KEYS = ["console", "tape", "pennant", "pennant-top"] as const;

function titlesOf(value: unknown): Titles {
  if (typeof value !== "object" || value === null) return {};
  const given = value as Record<string, unknown>;
  return Object.fromEntries(
    TITLE_KEYS.filter((key) => typeof given[key] === "string").map((key) => [key, given[key]]),
  );
}

function bankOf(value: unknown, picks: unknown): Saved["bank"] {
  const named =
    typeof value === "object" && value !== null
      ? Object.entries(value).filter(
          ([, name]) => typeof name === "string" && /^[a-z-]+$/.test(name),
        )
      : [];
  if (named.length > 0) return Object.fromEntries(named);
  if (typeof picks !== "object" || picks === null) return undefined;
  return (picks as Record<string, unknown>).cicadas === 2 ? { cicadas: "river" } : undefined;
}

export function savedOf(stored: unknown): Saved {
  const base = defaults();
  if (typeof stored !== "object" || stored === null) return base;
  const {
    shader: _session,
    volume,
    bank,
    objects,
    picks,
    ...given
  } = stored as Partial<Saved> & { picks?: unknown };
  const state = typeof given.state === "object" && given.state !== null ? given.state : {};
  const loaded: Saved = {
    ...given,
    state: { ...base.state, ...state, posters: "plain" },
    dim: number(given.dim, 0),
    aspect: number(given.aspect, DEFAULT_ASPECT),
    glass: number(given.glass, 0),
    blur: number(given.blur, 0),
    titles: titlesOf(given.titles),
  };
  if (typeof volume === "number" && Number.isInteger(volume) && volume >= 0 && volume <= 100)
    loaded.volume = volume;
  const chosen = bankOf(bank, picks);
  if (chosen !== undefined) loaded.bank = chosen;
  if (typeof objects === "boolean") loaded.objects = objects;
  return loaded;
}

export async function load($: EngineInterface): Promise<Saved> {
  saved = savedOf(await $.store.get(STORE_KEY));
  return saved;
}

export function save($: EngineInterface, patch: Partial<Saved>): Promise<void> {
  const next: Saved = { ...saved, ...patch };
  for (const key of Object.keys(patch) as (keyof Saved)[])
    if (patch[key] === undefined) delete next[key];
  saved = next;
  const { shader: _session, ...kept } = saved;
  return $.store.set(STORE_KEY, kept).then(() => undefined);
}
