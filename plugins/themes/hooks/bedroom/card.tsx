import type { ElementTable, EngineInterface } from "claude-code";
import { atom, read, update } from "claude-code";

import type { BedroomCard } from "../../types";
import {
  describe,
  extraMsOf,
  MOST,
  runCommand,
  TITLE_CAPS,
  type TitleKey,
} from "./core/commands.js";
import { ctxOf } from "./core/context.js";
import { type Ctx, SWITCHES, type Switch } from "./core/piece.js";
import { coveringPlugin, isThemeOn } from "./core/render.js";
import { objectsOn, volumeOf } from "./core/saved.js";
import { WEATHERS } from "./core/settings.js";
import { messageOf } from "./core/telemetry.js";
import { hallLightOn } from "./pieces/hallway.js";
import { bedName } from "./pieces/sound.js";
import { chosenName, type Kind, namesOf } from "./pieces/sound-bank.js";
import { DEFAULT_STATE } from "./scene/lib.js";

export const CARD_ROW = "bedroom-card";
const card = atom(
  { plugin: "themes", key: "bedroom-card" } as const,
  {},
  { shape: "bedroom-card-1" },
);
let isCardOpen = false;
const drafts: Partial<Record<TitleKey, string>> = {};

const STEPS = {
  dim: { by: 10, most: MOST.dim },
  glass: { by: 10, most: MOST.glass },
  blur: { by: 4, most: MOST.blur },
  volume: { by: 10, most: 100 },
} as const;
type Stepped = keyof typeof STEPS;
const LOOK: readonly Stepped[] = ["dim", "glass", "blur"];
const TOGGLES = ["signal", "hall"] as const;
export const TIME_ORDER = [
  "predawn",
  "dawn",
  "morning",
  "noon",
  "golden",
  "dusk",
  "evening",
  "night",
] as const;
export const TITLE_ROWS: readonly (readonly TitleKey[])[] = [
  ["console", "tape"],
  ["pennant", "pennant-top"],
];
export const BANK_ROWS: readonly (readonly Kind[])[] = [
  ["cicadas", "night", "rain"],
  ["thunder", "tv"],
];

export const CHANGE_MS: Record<Switch, readonly [number, number]> = {
  tv: [900, 1000],
  tape: [900, 900],
  console: [900, 2900],
  pc: [900, 1000],
  light: [1000, 800],
  lamp: [900, 1000],
  lava: [1100, 1100],
};
export const EVENT_BUTTONS: readonly {
  key: string;
  label: string;
  words: string;
  isReady: (ctx: Ctx) => boolean;
  isOn?: (ctx: Ctx) => boolean;
}[] = [
  { key: "event-pass", label: "pass", words: "hall pass", isReady: (ctx) => ctx.setting("hall") },
  {
    key: "event-door",
    label: "door",
    words: "hall light",
    isReady: (ctx) => ctx.setting("hall"),
    isOn: (ctx) => hallLightOn(ctx.nowMs),
  },
  {
    key: "event-bolt",
    label: "bolt",
    words: "weather strike",
    isReady: (ctx) => ctx.setting("weather") === "storm",
  },
];
const changing = new Map<Switch, { cancel: () => void }>();

export function forgetDraft(key: string): void {
  delete drafts[key as TitleKey];
}

function amountOf($: EngineInterface, name: Stepped): number {
  const saved = ctxOf($).saved;
  if (name === "volume") return volumeOf(saved);
  return name === "dim"
    ? Math.round(saved.dim * 100)
    : name === "glass"
      ? Math.round(saved.glass * 100)
      : saved.blur;
}

const wordsOf = (name: Stepped, amount: number): string =>
  name === "volume" ? `sound volume ${amount}` : `${name} ${amount}`;

export async function refreshCard(
  $: EngineInterface,
  said?: string,
  status?: string,
): Promise<void> {
  if (!isCardOpen) return;
  await update($, card, (was) => ({
    ...was,
    seen: (was.seen ?? 0) + 1,
    said: said === undefined || said === status ? undefined : said,
  }));
}

async function press($: EngineInterface, words: string): Promise<void> {
  let said: string;

  try {
    said = await runCommand($, words);
  } catch (error) {
    said = `/bedroom ${words} failed: ${messageOf(error)}`;
  }
  if (words.startsWith("title ")) forgetDraft(words.split(" ")[1] ?? "");
  await refreshCard($, said, describe(ctxOf($)));
}

async function step($: EngineInterface, name: Stepped, way: 1 | -1): Promise<void> {
  const now = amountOf($, name);
  const next = Math.min(STEPS[name].most, Math.max(0, now + way * STEPS[name].by));

  if (next !== now) {
    await press($, wordsOf(name, next));
  }
}

async function togglePanel($: EngineInterface, panel: "titles" | "sounds"): Promise<void> {
  await update($, card, (was) => ({
    ...was,
    titles: panel === "titles" && !was.titles,
    sounds: panel === "sounds" && !was.sounds,
    seen: (was.seen ?? 0) + 1,
  }));
}

async function pressChanging(
  $: EngineInterface,
  words: string,
  keys: readonly Switch[],
): Promise<void> {
  for (const key of keys) {
    changing.get(key)?.cancel();
    changing.set(key, { cancel: () => undefined });
  }
  await press($, words);
  for (const key of keys) {
    const timer = $.clock.after(
      CHANGE_MS[key][ctxOf($).saved.state[key] ? 1 : 0] + extraMsOf(key),
      () => {
        changing.delete(key);
        void refreshCard($).catch(() => undefined);
      },
    );

    changing.set(key, timer);
  }
}

export async function openCard($: EngineInterface): Promise<void> {
  const count = ((await read($, card)).placed ?? 0) + 1;
  const row = `${CARD_ROW}-${count}`;

  await update($, card, (was) => ({
    ...was,
    row,
    placed: count,
    inBand: false,
    isAway: false,
    said: undefined,
  }));
  isCardOpen = true;
  const placed = await $.ui.place({ id: row });

  if (!placed.isPlaced) {
    await update($, card, (was) => ({ ...was, inBand: true }));
  }
}

async function closeCard($: EngineInterface): Promise<void> {
  isCardOpen = false;
  await update($, card, (was) => ({ ...was, inBand: false, isAway: true }));
}

export async function readCard($: EngineInterface): Promise<void> {
  const shown = await read($, card);
  isCardOpen = shown.row !== undefined && !shown.isAway;
}

export async function shownIn(
  $: EngineInterface,
  id: string | undefined,
  isBand: boolean,
): Promise<BedroomCard | undefined> {
  const now = await read($, card);
  if (now.isAway) return undefined;
  if (isBand ? !now.inBand : now.row !== id) return undefined;
  return now;
}

type CardElements = Pick<ElementTable<"desktop">, "Box" | "Text" | "Button" | "Input">;

export function settingsCard(
  $: EngineInterface,
  { Box, Text, Button, Input }: CardElements,
  now: BedroomCard,
) {
  const ctx = ctxOf($);
  const saved = ctx.saved;
  const themeLabel =
    coveringPlugin() === undefined ? (isThemeOn() ? "theme: on" : "theme: off") : "theme: covered";
  const titlesLabel = now.titles ? "titles: hide" : "titles: show";
  const soundLabel = `sound: ${ctx.setting("sound") ? "on" : "off"}`;
  const soundsLabel = now.sounds ? "sounds: hide" : "sounds: show";
  const hasObjects = objectsOn(saved);
  const time = ctx.setting("time");
  const weather = ctx.setting("weather");
  const button = (
    key: string,
    label: string,
    onPress: () => unknown,
    extra: { dimColor?: boolean; role?: "dismiss" } = {},
  ) => (
    <Button key={key} label={label} onPress={onPress} {...extra}>
      {label}
    </Button>
  );
  const checked = (word: string, isChosen: boolean): string => (isChosen ? `${word} ✓` : word);
  const choice = (row: "time" | "weather", word: string, chosen: string) =>
    button(`${row}-${word}`, checked(word, word === chosen), () => press($, `${row} ${word}`));
  const stepper = (name: Stepped) => (
    <Box key={`step-${name}`} flexDirection="row" alignItems="center" columnGap="xs">
      <Text>{`${name} ${amountOf($, name)}`}</Text>
      {button(`${name}-down`, `-${STEPS[name].by}`, () => step($, name, -1))}
      {button(`${name}-up`, `+${STEPS[name].by}`, () => step($, name, 1))}
    </Box>
  );

  return (
    <Box flexDirection="column" borderStyle="round" paddingX={1} gap="sm">
      <Box
        key="head"
        flexDirection="row"
        flexWrap="wrap"
        justifyContent="space-between"
        alignItems="center"
        columnGap="sm"
        rowGap="xs"
      >
        <Text bold>Bedroom settings</Text>
        <Box flexDirection="row" flexWrap="wrap" columnGap="xs" rowGap="xs">
          {button("theme", themeLabel, () =>
            press($, isThemeOn() && coveringPlugin() === undefined ? "off" : "on"),
          )}
          {button("reset", "reset", () =>
            pressChanging(
              $,
              "reset",
              SWITCHES.filter((name) => ctxOf($).saved.state[name] !== DEFAULT_STATE[name]),
            ),
          )}
          {button("calibrate", "calibrate", () => press($, "calibrate"))}
          {button("titles", titlesLabel, () => togglePanel($, "titles"))}
          {button("close", "Close", () => closeCard($), { role: "dismiss" })}
        </Box>
      </Box>
      <Box key="switches" flexDirection="row" flexWrap="wrap" columnGap="xs" rowGap="xs">
        {SWITCHES.map((name) => {
          const isChanging = changing.has(name);
          const label = `${name}: ${saved.state[name] ? "on" : "off"}${isChanging ? "…" : ""}`;

          return button(
            `switch-${name}`,
            label,
            () => (changing.has(name) ? undefined : pressChanging($, name, [name])),
            { dimColor: isChanging },
          );
        })}
        {EVENT_BUTTONS.map(({ key, label, words, isReady, isOn }) =>
          button(key, checked(label, isOn?.(ctx) ?? false), () => press($, words), {
            dimColor: !isReady(ctx),
          }),
        )}
      </Box>
      {now.titles
        ? TITLE_ROWS.map((keys, row) => (
            <Box key={`title-row-${row + 1}`} flexDirection="row" columnGap="sm">
              {keys.map((key) => (
                <Box key={`field-${key}`} flexGrow={1} flexShrink={1} width="50%">
                  <Input
                    key={`title-${key}`}
                    label={key}
                    placeholder={`up to ${TITLE_CAPS[key]}`}
                    value={drafts[key] ?? saved.titles[key] ?? ""}
                    submitLabel="set"
                    onInput={(text) => {
                      drafts[key] = text;
                    }}
                    onSubmit={(text) => void press($, `title ${key} ${text}`)}
                  />
                </Box>
              ))}
            </Box>
          ))
        : now.sounds
          ? BANK_ROWS.map((kinds, row) => (
              <Box
                key={`bank-row-${row + 1}`}
                flexDirection="row"
                flexWrap="wrap"
                alignItems="center"
                columnGap="lg"
                rowGap="xs"
              >
                {kinds.map((kind) => (
                  <Box key={`bank-${kind}`} flexDirection="row" alignItems="center" columnGap="xs">
                    <Text>{kind}</Text>
                    {namesOf(kind).map((name) =>
                      button(
                        `pick-${kind}-${name}`,
                        checked(name, name === chosenName(saved, kind)),
                        () => press($, `sound pick ${kind} ${name}`),
                      ),
                    )}
                  </Box>
                ))}
                {row === BANK_ROWS.length - 1
                  ? [
                      button("toggle-objects", `objects: ${hasObjects ? "on" : "off"}`, () =>
                        press($, `sound objects ${hasObjects ? "off" : "on"}`),
                      ),
                    ]
                  : []}
              </Box>
            ))
          : [
              <Box
                key="time"
                flexDirection="row"
                flexWrap="wrap"
                alignItems="center"
                columnGap="xs"
                rowGap="xs"
              >
                <Text>time</Text>
                {["auto", ...TIME_ORDER].map((word) => choice("time", word, time))}
              </Box>,
              <Box
                key="weather"
                flexDirection="row"
                flexWrap="wrap"
                alignItems="center"
                columnGap="xs"
                rowGap="xs"
              >
                <Text>weather</Text>
                {["auto", ...WEATHERS].map((word) => choice("weather", word, weather))}
              </Box>,
            ]}
      <Box
        key="look"
        flexDirection="row"
        flexWrap="wrap"
        alignItems="center"
        columnGap="lg"
        rowGap="xs"
      >
        {LOOK.map(stepper)}
        <Box key="toggles" flexDirection="row" flexWrap="wrap" columnGap="xs" rowGap="xs">
          {TOGGLES.map((name) => {
            const isOn = ctx.setting(name);

            return button(`toggle-${name}`, `${name}: ${isOn ? "on" : "off"}`, () =>
              press($, `${name} ${isOn ? "off" : "on"}`),
            );
          })}
        </Box>
      </Box>
      <Box key="sound" flexDirection="row" alignItems="center" columnGap="lg">
        <Box
          key="sound-controls"
          flexDirection="row"
          alignItems="center"
          columnGap="xs"
          flexShrink={0}
        >
          {button("toggle-sound", soundLabel, () =>
            press($, `sound ${ctx.setting("sound") ? "off" : "on"}`),
          )}
          {stepper("volume")}
          <Text key="bed">{`bed: ${ctx.setting("sound") ? bedName() : "off"}`}</Text>
          {button("sounds", soundsLabel, () => togglePanel($, "sounds"))}
        </Box>
        <Box key="said-box" flexGrow={1} flexShrink={1}>
          {now.said === undefined
            ? []
            : [
                <Text key="said" dimColor maxLines={1}>
                  {now.said}
                </Text>,
              ]}
        </Box>
      </Box>
    </Box>
  );
}
