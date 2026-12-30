import type { On } from "claude-code";
import type { Engine, MockClock } from "claude-code/testing";
import { expect, mock, test } from "claude-code/testing";

import { EVENT_BUTTONS, TIME_ORDER } from "./card.js";
import { PHASES } from "./core/settings.js";
import { CHANGE_MS } from "./register.js";
import { DEFAULT_STATE, type State } from "./scene/lib.js";
import { bedroomSvg } from "./scene.js";

const SWITCHES = ["tv", "tape", "console", "pc", "light", "lamp", "lava"] as const;
const SETTLE_MS = 7000;
const STATUS = "on: tv, pc. off: tape, console, light, lamp, lava. posters: plain. dim: 0";

function engine(
  on: On,
  surfaces: readonly ("terminal" | "desktop")[],
  placed: string[],
  themeCalls: string[] = [],
  registered: string[] = [],
): MockClock {
  on("command.register", (_, e) => {
    registered.push(e.name);

    return { value: { command: "bedroom" } };
  });
  on("store.get", () => ({ value: undefined }));
  on("store.set", () => ({ value: undefined }));
  on("theme.set", () => {
    themeCalls.push("set");

    return { value: { isDrawn: true, requestId: "backdrop" } };
  });
  on("theme.clear", () => {
    themeCalls.push("clear");

    return { value: { isDrawn: true, requestId: "theme" } };
  });
  on("session.surfaces", () => ({ value: surfaces }));
  on("ui.place", (_, e) => {
    placed.push(e.id);

    return { value: { isPlaced: true, requestId: e.id } };
  });
  on("ui.log", () => ({ value: undefined }));
  on("ui.toast", () => ({ value: undefined }));
  on("session.start", (_, e) => ({ cwd: e.cwd }));
  on("session.attach", (_, e) => ({ clientId: e.clientId }));
  on("session.detach", (_, e) => ({ clientId: e.clientId }));

  return mock.clock(on);
}

async function bedroom($: Engine, args: string): Promise<string> {
  const answer = await $.command.run({
    command: "bedroom",
    args,
    origin: { kind: "composer" },
    presentation: { isFullscreen: false, columns: 100 },
  });

  return "text" in answer ? String(answer.text) : "";
}

function cardOf(id: string) {
  return {
    plugin: "themes",
    surface: "desktop",
    component: "Placed",
    requestId: id,
    props: { id, plugin: "themes" },
  } as const;
}

const BACKDROP = {
  plugin: "themes",
  surface: "desktop",
  component: "Backdrop",
  requestId: "backdrop",
  props: { plugin: "themes", scene: "bedroom", glass: { blur: 0, opacity: 0 } },
} as const;

function wholeRoom(state: Partial<State>, dim: number, titles: State["titles"] = {}): string {
  return bedroomSvg({ ...DEFAULT_STATE, ...state, titles }, dim);
}

function shaderRoom(dim: number, titles: State["titles"] = {}): string {
  return bedroomSvg(
    {
      ...DEFAULT_STATE,
      tv: true,
      lava: false,
      pc: true,
      lamp: false,
      tape: false,
      console: false,
      light: true,
      titles,
      underShader: true,
    },
    dim,
  );
}

async function placeCard(
  $: Engine,
  on: On,
  commands: readonly string[],
  themeCalls: string[] = [],
) {
  const placed: string[] = [];
  const clock = engine(on, ["desktop"], placed, themeCalls);
  await $.session.start({ cwd: "/", surface: "desktop", isInteractive: true });
  for (const command of commands) await bedroom($, command);
  await bedroom($, "");
  return { clock, card: cardOf(placed[0]!) };
}

type Card = Awaited<ReturnType<Engine["ui"]["mount"]>>;

const labelOf = async (ui: Pick<Card, "find">, key: string): Promise<unknown> =>
  (await ui.find({ key }))?.props.label;

async function expectText(ui: Pick<Card, "find">, text: string): Promise<void> {
  expect((await ui.find({ type: "Text", text }))?.text).toBe(text);
}

async function expectKeys(ui: Pick<Card, "find">, row: string, keys: string[]): Promise<void> {
  const drawn = JSON.stringify(await ui.find({ key: row }));
  for (const key of keys) expect(drawn).toContain(`"key":"${key}"`);
}

async function showTitles(ui: {
  find: (q: { key: string }) => Promise<unknown>;
  press: (q: { key: string }) => Promise<unknown>;
}): Promise<void> {
  if ((await ui.find({ key: "title-console" })) === undefined) await ui.press({ key: "titles" });
}

async function roomSends($: Engine): Promise<number> {
  return Number(/room sent: (\d+)/.exec(await bedroom($, "stats"))?.[1]);
}

const CARD_START_MS = 20_000;
const CARD_OPTS = { timeoutMs: CARD_START_MS };

test(
  "/bedroom alone keeps its answer and shows a card listing every switch with its state",
  CARD_OPTS,
  async ($, on) => {
    const placed: string[] = [];

    engine(on, ["desktop"], placed);
    await $.session.start({ cwd: "/", surface: "desktop", isInteractive: true });
    await bedroom($, "reset");

    const status = await bedroom($, "status");

    expect(status).toBe(STATUS);
    expect(await bedroom($, "")).toBe(status);
    expect(placed).toHaveLength(1);

    const ui = await $.ui.mount(cardOf(placed[0]!));

    for (const name of SWITCHES) {
      const state = name === "tv" || name === "pc" ? "on" : "off";

      expect(await labelOf(ui, `switch-${name}`)).toBe(`${name}: ${state}`);
    }
    expect(await labelOf(ui, "dim-up")).toBe("+10");
    expect(await labelOf(ui, "theme")).toBe("theme: on");
    await ui.unmount();
  },
);

type Drawn = {
  type?: string;
  props?: {
    label?: string;
    placeholder?: string;
    submitLabel?: string;
    children?: unknown;
    columnGap?: unknown;
  };
  text?: unknown;
  children?: unknown;
};

function fieldWidth({ label, placeholder, submitLabel }: NonNullable<Drawn["props"]>): number {
  return fieldPx(
    String(label ?? "").length,
    Number(/up to (\d+)/.exec(String(placeholder ?? ""))?.[1] ?? 0),
    String(submitLabel ?? "").length,
  );
}

// Invariant: undefined stands for a node that holds others, an empty list for a text without words of its own.
function leafWidths({ type, props = {}, text }: Drawn): number[] | undefined {
  if (type === "Button") return [30 + 8.5 * String(props.label ?? "").length];
  if (type === "Input") return [fieldWidth(props)];
  if (type !== "Text") return undefined;
  const { children } = props;
  if (children !== undefined && typeof children !== "string") return [];
  return [8.5 * String(text ?? children ?? "").length];
}

function widthOf(row: unknown): number {
  const leaves: number[] = [];
  let groups = 0;
  const walk = (node: unknown): void => {
    if (Array.isArray(node)) {
      node.forEach(walk);
      return;
    }
    if (typeof node !== "object" || node === null) return;
    const drawn = node as Drawn;
    const widths = leafWidths(drawn);
    if (widths !== undefined) {
      leaves.push(...widths);
      return;
    }
    if (drawn.type === "Box" && drawn.props?.columnGap === "lg") groups += 1;
    walk(drawn.props?.children);
    walk(drawn.children);
  };
  walk(row);
  const px = leaves.reduce((sum, width) => sum + width, 0);
  return px + 14 * Math.max(0, leaves.length - 1) + 26 * groups;
}
const INSIDE_PX = 1105;
const fieldPx = (label: number, longest: number, submit: number): number =>
  8.5 * label + 14 + (24 + 8.5 * longest) + 14 + (30 + 8.5 * submit);

test(
  "the card is six rows with titles or the sound bank open: no row or field wider than the card, the time from earliest to latest, no shader button",
  CARD_OPTS,
  async ($, on) => {
    const { card } = await placeCard($, on, ["sound volume 100"]);
    const ui = await $.ui.mount(card);
    const rowsOf = async (): Promise<unknown[]> => {
      const drawn = await ui.drawn();
      return "children" in drawn ? ((drawn.children ?? []) as unknown[]) : [];
    };
    const keysOf = async (): Promise<string[]> =>
      (await rowsOf()).map((row) => /"key":"([^"]+)"/.exec(JSON.stringify(row))?.[1] ?? "");

    expect(await keysOf()).toEqual(["head", "switches", "time", "weather", "look", "sound"]);
    expect(await ui.find({ type: "Text", text: STATUS })).toBeUndefined();
    expect(await ui.find({ key: "toggle-shader" })).toBeUndefined();
    expect(JSON.stringify(await rowsOf())).not.toContain("shader");

    await expectKeys(ui, "head", ["theme", "reset", "calibrate", "titles", "close"]);
    await expectKeys(ui, "look", [
      "dim-down",
      "dim-up",
      "glass-down",
      "glass-up",
      "blur-down",
      "blur-up",
      "toggle-signal",
      "toggle-hall",
    ]);
    await expectKeys(ui, "sound", [
      "toggle-sound",
      "volume-down",
      "volume-up",
      "sounds",
      "said-box",
    ]);
    await expectText(ui, "bed: off");
    expect(widthOf(await ui.find({ key: "sound-controls" })) <= INSIDE_PX - 300).toBe(true);

    const time = JSON.stringify(await ui.find({ key: "time" }));
    const order = [
      "auto",
      "predawn",
      "dawn",
      "morning",
      "noon",
      "golden",
      "dusk",
      "evening",
      "night",
    ];
    const at = order.map((word) => time.indexOf(`"key":"time-${word}"`));
    expect(at).toEqual([...at].sort((a, b) => a - b));
    for (const word of order)
      expect(await labelOf(ui, `time-${word}`)).toBe(word === "auto" ? "auto ✓" : word);
    for (const word of ["auto", "clear", "overcast", "rain", "downpour", "storm"]) {
      expect(await labelOf(ui, `weather-${word}`)).toBe(word === "auto" ? "auto ✓" : word);
    }
    expect(await labelOf(ui, "toggle-sound")).toBe("sound: off");
    await expectText(ui, "volume 100");

    const rows = await rowsOf();
    for (const [i, key] of ["head", "switches", "time", "weather", "look"].entries())
      expect([key, Math.round(widthOf(rows[i])) <= INSIDE_PX]).toEqual([key, true]);
    const switches = JSON.stringify(await ui.find({ key: "switches" }));
    for (const { key, label } of EVENT_BUTTONS) {
      expect(switches).toContain(`"key":"${key}"`);
      expect(label.length <= 5).toBe(true);
    }

    await ui.press({ key: "calibrate" });
    await ui.press({ key: "titles" });
    expect(await keysOf()).toEqual([
      "head",
      "switches",
      "title-row-1",
      "title-row-2",
      "look",
      "sound",
    ]);
    expect(await labelOf(ui, "titles")).toBe("titles: hide");
    const caps = { console: 24, tape: 24, pennant: 12, "pennant-top": 16 } as const;
    for (const [row, keys] of [
      ["title-row-1", ["console", "tape"]],
      ["title-row-2", ["pennant", "pennant-top"]],
    ] as const) {
      const drawn = await ui.find({ key: row });
      const text = JSON.stringify(drawn);
      for (const key of keys) expect(text).toContain(`"key":"title-${key}"`);
      expect(widthOf(drawn) <= INSIDE_PX).toBe(true);
      for (const key of keys) {
        const field = await ui.find({ key: `title-${key}` });
        expect(field?.props.placeholder).toBe(`up to ${caps[key]}`);
        expect([key, fieldPx(key.length, caps[key], "set".length) <= (INSIDE_PX - 14) / 2]).toEqual(
          [key, true],
        );
      }
    }
    expect(fieldPx("console".length, 24, 3) > INSIDE_PX / 4).toBe(true);
    const said = JSON.stringify(await ui.find({ key: "said-box" }));
    expect(said).toContain("click the bottom-left corner of the front of the dresser");
    expect(said).toContain('"maxLines":1');

    await ui.press({ key: "sounds" });
    expect(await keysOf()).toEqual([
      "head",
      "switches",
      "bank-row-1",
      "bank-row-2",
      "look",
      "sound",
    ]);
    expect(await labelOf(ui, "titles")).toBe("titles: show");
    expect(await labelOf(ui, "sounds")).toBe("sounds: hide");
    for (const row of ["bank-row-1", "bank-row-2"])
      expect(widthOf(await ui.find({ key: row })) <= INSIDE_PX).toBe(true);
    expect(await labelOf(ui, "pick-cicadas-auto")).toBe("auto ✓");
    expect(await labelOf(ui, "pick-night-auto")).toBe("auto ✓");
    expect(await labelOf(ui, "pick-cicadas-chorus")).toBe("chorus");
    await ui.press({ key: "pick-cicadas-river" });
    expect(await labelOf(ui, "pick-cicadas-river")).toBe("river ✓");
    expect(await bedroom($, "sound")).toMatch(
      /bank: cicadas river, night auto, rain roof, thunder storm, tv tube/,
    );
    await ui.press({ key: "toggle-objects" });
    expect(await labelOf(ui, "toggle-objects")).toBe("objects: off");
    await bedroom($, "sound pick cicadas chorus");
    await bedroom($, "sound objects on");
    await ui.press({ key: "sounds" });
    expect(await keysOf()).toEqual(["head", "switches", "time", "weather", "look", "sound"]);
    await ui.unmount();
  },
);

test("the time row reorders only the buttons: each phase keeps its own number for the shader", async () => {
  const byText = (a: string, b: string) => (a < b ? -1 : a > b ? 1 : 0);
  expect([...TIME_ORDER].sort(byText)).toEqual([...PHASES].sort(byText));
  expect(PHASES.indexOf("dusk")).toBe(0);
  expect(PHASES.indexOf("night")).toBe(2);
});

test("the volume steps by ten from 0 to 100 through /bedroom sound volume, saved with the settings", async ($, on) => {
  const { card } = await placeCard($, on, ["sound volume 90"]);
  const ui = await $.ui.mount(card);

  await ui.press({ key: "volume-up" });
  await expectText(ui, "volume 100");
  await ui.press({ key: "volume-up" });
  expect(await bedroom($, "sound")).toMatch(/^sound is off, volume 100,/);
  for (let i = 0; i < 11; i++) await ui.press({ key: "volume-down" });
  expect(await bedroom($, "sound")).toMatch(/^sound is off, volume 0,/);
  await expectText(ui, "volume 0");
  await bedroom($, "sound volume 70");
  await ui.unmount();
});

test("a pressed switch is inactive until its change has had time to finish, then answers again", async ($, on) => {
  const { clock, card } = await placeCard($, on, ["reset"]);
  const ui = await $.ui.mount(card);

  await ui.press({ key: "switch-tv" });
  expect(await bedroom($, "status")).toBe(
    "on: pc. off: tv, tape, console, light, lamp, lava. posters: plain. dim: 0",
  );
  expect(await labelOf(ui, "switch-tv")).toBe("tv: off…");
  expect((await ui.find({ key: "switch-tv" }))?.props.dimColor).toBe(true);

  await ui.press({ key: "switch-tv" });
  expect(await bedroom($, "status")).toContain("off: tv,");

  await clock.advance(CHANGE_MS.tv[0] - 1);
  expect(await labelOf(ui, "switch-tv")).toBe("tv: off…");
  await clock.advance(1);
  expect(await labelOf(ui, "switch-tv")).toBe("tv: off");
  expect((await ui.find({ key: "switch-tv" }))?.props.dimColor).toBe(false);

  await ui.press({ key: "switch-console" });
  await clock.advance(CHANGE_MS.console[1] - 1);
  expect(await labelOf(ui, "switch-console")).toBe("console: on…");
  await clock.advance(1);
  expect(await labelOf(ui, "switch-console")).toBe("console: on");

  await ui.press({ key: "switch-tv" });
  expect(await bedroom($, "status")).toContain("on: tv,");
  await ui.unmount();
});

test("pass, door and bolt run the hallway's and the storm's commands, each dim while its command would only say why not", async ($, on) => {
  const { card } = await placeCard($, on, ["hall on", "weather clear"]);
  const ui = await $.ui.mount(card);
  const said = async (): Promise<string> => JSON.stringify(await ui.find({ key: "said-box" }));

  expect(EVENT_BUTTONS.map(({ words }) => words)).toEqual([
    "hall pass",
    "hall light",
    "weather strike",
  ]);
  expect((await ui.find({ key: "event-pass" }))?.props.dimColor).toBe(false);
  expect((await ui.find({ key: "event-door" }))?.props.dimColor).toBe(false);
  expect((await ui.find({ key: "event-bolt" }))?.props.dimColor).toBe(true);
  await ui.press({ key: "event-bolt" });
  expect(await said()).toContain("lightning comes only in a storm, and the weather is clear");
  await ui.press({ key: "event-pass" });
  expect(await said()).toMatch(/someone passes the door|not now: the shader/);

  await bedroom($, "weather storm");
  expect((await ui.find({ key: "event-bolt" }))?.props.dimColor).toBe(false);
  await bedroom($, "hall off");
  expect((await ui.find({ key: "event-door" }))?.props.dimColor).toBe(true);
  await ui.press({ key: "event-door" });
  expect(await said()).toContain("the hallway is off");
  await bedroom($, "weather clear");
  await bedroom($, "hall on");
  await ui.unmount();
});

test(
  "door is the hall light's switch: checked while the light is on, and the next press turns it off; pass and bolt stay plain",
  CARD_OPTS,
  async ($, on) => {
    const { clock, card } = await placeCard($, on, ["hall on", "weather storm"]);
    const room = await $.ui.mount(BACKDROP);
    const ui = await $.ui.mount(card);
    await clock.advance(60_000);

    expect(await labelOf(ui, "event-door")).toBe("door");
    await ui.press({ key: "event-door" });
    expect(await labelOf(ui, "event-door")).toBe("door ✓");
    await ui.press({ key: "event-pass" });
    await ui.press({ key: "event-bolt" });
    expect([await labelOf(ui, "event-pass"), await labelOf(ui, "event-bolt")]).toEqual([
      "pass",
      "bolt",
    ]);
    await clock.advance(30_000);
    expect(await labelOf(ui, "event-door")).toBe("door ✓");
    await ui.press({ key: "event-door" });
    expect(await labelOf(ui, "event-door")).toBe("door");
    await ui.press({ key: "event-door" });
    expect(await labelOf(ui, "event-door")).toBe("door ✓");
    await clock.advance(4 * 60_000);
    await bedroom($, "status");
    expect(await labelOf(ui, "event-door")).toBe("door");
    await bedroom($, "weather clear");
    await ui.unmount();
    await room.unmount();
  },
);

test("a pressed switch moves the shader's number once, straight to the end, and a typed order to the state it is in sends nothing", async ($, on) => {
  const { clock, card } = await placeCard($, on, ["reset"]);
  const room = await $.ui.mount(BACKDROP);
  const ui = await $.ui.mount(card);
  const tv = async (): Promise<unknown> =>
    ((await room.find({ type: "Shader" }))?.props.values as Record<string, number> | undefined)?.tv;

  await clock.advance(SETTLE_MS);
  expect(await tv()).toBe(1);

  await ui.press({ key: "switch-tv" });
  expect(await tv()).toBe(0);
  await clock.advance(1000);
  expect(await tv()).toBe(0);

  expect(await bedroom($, "tv off")).toContain("the tv is already off");
  expect(await tv()).toBe(0);
  await clock.advance(1500);
  expect(await tv()).toBe(0);
  await ui.unmount();
  await room.unmount();
});

test("with the ceiling light off, a dim step or a title never draws the lit room: the room shows as it stands, then the shader takes it over", async ($, on) => {
  const { clock, card } = await placeCard($, on, ["reset"]);
  const room = await $.ui.mount(BACKDROP);
  const ui = await $.ui.mount(card);
  const shown = async (): Promise<{ isShader: boolean; source: unknown }> => ({
    isShader: (await room.find({ type: "Shader" })) !== undefined,
    source: (await room.find({ type: "Svg" }))?.props.source,
  });

  expect(await shown()).toEqual({ isShader: false, source: wholeRoom({}, 0) });
  await clock.advance(SETTLE_MS);
  expect(await shown()).toEqual({ isShader: true, source: shaderRoom(0) });

  await ui.press({ key: "dim-up" });
  expect(await shown()).toEqual({ isShader: false, source: wholeRoom({}, 0.1) });
  expect((await shown()).source).not.toBe(shaderRoom(0.1));
  await clock.advance(SETTLE_MS - 1);
  expect((await shown()).isShader).toBe(false);
  await clock.advance(1);
  expect(await shown()).toEqual({ isShader: true, source: shaderRoom(0.1) });

  await showTitles(ui);
  await ui.input({ key: "title-console", text: "Moth Hour" });
  expect(await shown()).toEqual({
    isShader: false,
    source: wholeRoom({}, 0.1, { console: "Moth Hour" }),
  });
  await clock.advance(SETTLE_MS);
  expect(await shown()).toEqual({
    isShader: true,
    source: shaderRoom(0.1, { console: "Moth Hour" }),
  });

  await bedroom($, "dim 30");
  expect(await shown()).toEqual({
    isShader: false,
    source: wholeRoom({}, 0.3, { console: "Moth Hour" }),
  });
  await clock.advance(SETTLE_MS);
  expect((await shown()).isShader).toBe(true);

  await bedroom($, "title console");
  await ui.unmount();
  await room.unmount();
});

test("a switch sends no room while the shader runs; a title sends the room once", async ($, on) => {
  const { clock, card } = await placeCard($, on, ["reset"]);
  const room = await $.ui.mount(BACKDROP);
  const ui = await $.ui.mount(card);

  await clock.advance(SETTLE_MS);
  const before = await roomSends($);

  expect(before).toBeGreaterThan(0);
  await bedroom($, "lamp");
  await room.find({ type: "Svg" });
  expect(await roomSends($)).toBe(before);

  await ui.press({ key: "switch-lava" });
  await room.find({ type: "Svg" });
  expect(await roomSends($)).toBe(before);

  await showTitles(ui);
  await ui.input({ key: "title-tape", text: "Moth Hour Tape" });
  await room.find({ type: "Svg" });
  expect(await roomSends($)).toBe(before + 1);
  await ui.unmount();
  await room.unmount();
});

test("reset on the card puts the switches, dim, glass and blur back, keeps the titles, and holds the switches it changed", async ($, on) => {
  const { clock, card } = await placeCard($, on, [
    "reset",
    "lamp on",
    "tv off",
    "dim 40",
    "glass 30",
    "title tape Night Drive",
  ]);
  const ui = await $.ui.mount(card);

  await ui.press({ key: "reset" });
  expect(await bedroom($, "status")).toBe(STATUS);
  await expectText(ui, "dim 0");
  await expectText(ui, "glass 0");
  await showTitles(ui);
  expect((await ui.find({ key: "title-tape" }))?.props.value).toBe("Night Drive");
  expect(await labelOf(ui, "switch-lamp")).toBe("lamp: off…");
  expect(await labelOf(ui, "switch-tv")).toBe("tv: on…");
  expect(await labelOf(ui, "switch-pc")).toBe("pc: on");
  await clock.advance(Math.max(CHANGE_MS.lamp[0], CHANGE_MS.tv[1]));
  expect(await labelOf(ui, "switch-lamp")).toBe("lamp: off");
  await bedroom($, "title tape");
  await ui.unmount();
});

test("calibrate on the card asks for the click on the dresser and leaves the switches alone", async ($, on) => {
  const { card } = await placeCard($, on, ["reset"]);
  const ui = await $.ui.mount(card);
  const prompt = "click the bottom-left corner of the front of the dresser";

  await ui.press({ key: "calibrate" });
  await expectText(ui, prompt);
  expect(await bedroom($, "status")).toBe(STATUS);
  await ui.unmount();
});

test("the theme button clears the theme and sets it again, and says which on the card", async ($, on) => {
  const themeCalls: string[] = [];
  const { card } = await placeCard($, on, [], themeCalls);
  const ui = await $.ui.mount(card);

  themeCalls.length = 0;
  await ui.press({ key: "theme" });
  expect(themeCalls).toEqual(["clear"]);
  expect(await labelOf(ui, "theme")).toBe("theme: off");
  await expectText(ui, "the theme is cleared");

  await ui.press({ key: "theme" });
  expect(themeCalls).toEqual(["clear", "set"]);
  expect(await labelOf(ui, "theme")).toBe("theme: on");
  await expectText(ui, "the room is on");
  await ui.unmount();
});

test("a press flips the same state the command flips, and a typed command shows on the card", async ($, on) => {
  const { card } = await placeCard($, on, ["reset"]);
  const ui = await $.ui.mount(card);

  await ui.press({ key: "switch-lamp" });
  expect(await bedroom($, "status")).toBe(
    "on: tv, pc, lamp. off: tape, console, light, lava. posters: plain. dim: 0",
  );

  await bedroom($, "pc off");
  expect(await labelOf(ui, "switch-pc")).toBe("pc: off");

  await ui.press({ key: "dim-up" });
  expect(await bedroom($, "status")).toContain("dim: 10");
  await expectText(ui, "dim 10");
  await ui.unmount();
});

test("the titles row: a field a title, Enter setting it as /bedroom title does", async ($, on) => {
  const { card } = await placeCard($, on, []);
  const ui = await $.ui.mount(card);

  await showTitles(ui);
  for (const key of ["console", "tape", "pennant", "pennant-top"]) {
    expect((await ui.find({ key: `title-${key}` }))?.type).toBe("Input");
  }
  await ui.input({ key: "title-pennant", text: "silver foxes of the far north" });
  expect((await ui.find({ key: "title-pennant" }))?.props.value).toBe("SILVER FOXES");
  expect(await bedroom($, "title")).toContain('pennant "SILVER FOXES"');

  await ui.input({ key: "title-pennant", text: "" });
  expect(await bedroom($, "title")).toContain('pennant "default"');
  await ui.unmount();
});

test("a title typed and not yet set survives a redraw of the card, and a typed /bedroom title replaces it", async ($, on) => {
  const { card } = await placeCard($, on, []);
  const ui = await $.ui.mount(card);

  await showTitles(ui);
  await ui.input({ key: "title-console", text: "Half Typed", kind: "change" });
  await ui.press({ key: "switch-lamp" });
  expect((await ui.find({ key: "title-console" }))?.props.value).toBe("Half Typed");

  await bedroom($, "title console Set By Command");
  expect((await ui.find({ key: "title-console" }))?.props.value).toBe("Set By Command");

  await bedroom($, "title console");
  await ui.unmount();
});

test("a session no desktop window draws registers no /bedroom, sets no theme and draws no card", async ($, on) => {
  const placed: string[] = [];
  const themeCalls: string[] = [];
  const registered: string[] = [];

  engine(on, ["terminal"], placed, themeCalls, registered);
  await $.session.start({ cwd: "/", surface: "terminal", isInteractive: true });

  expect(registered).toEqual([]);
  expect(themeCalls).toEqual([]);
  expect(placed).toEqual([]);
});

test("a desktop window attaching after the session starts starts the room once", async ($, on) => {
  const placed: string[] = [];
  const themeCalls: string[] = [];
  const registered: string[] = [];

  engine(on, ["terminal"], placed, themeCalls, registered);
  await $.session.start({ cwd: "/", surface: "terminal", isInteractive: true });
  await $.session.attach({ surface: "desktop", clientId: "desktop:default" });
  await $.session.attach({ surface: "desktop", clientId: "desktop:second" });

  expect(registered).toEqual(["bedroom"]);
  expect(themeCalls).toEqual(["set"]);
});

test("a card row placed for the desktop draws no card on a terminal showing the same session", async ($, on) => {
  const placed: string[] = [];

  engine(on, ["terminal", "desktop"], placed);
  await $.session.start({ cwd: "/", surface: "terminal", isInteractive: true });
  await bedroom($, "");

  const ui = await $.ui.mount({ ...cardOf(placed[0]!), surface: "terminal" });

  expect(await ui.find({ type: "Button" })).toBeUndefined();
  await ui.unmount();
});

test("/bedroom says no desktop window shows the session only once the last one detaches", async ($, on) => {
  const surfaces: ("terminal" | "desktop")[] = ["desktop"];

  engine(on, surfaces, []);
  await $.session.start({ cwd: "/", surface: "desktop", isInteractive: true });
  await $.session.attach({ surface: "desktop", clientId: "desktop:second" });
  await $.session.detach({ surface: "desktop", clientId: "desktop:second", reason: "detach" });
  expect(await bedroom($, "status")).toBe(STATUS);

  surfaces.length = 0;
  await $.session.detach({ surface: "desktop", clientId: "desktop:default", reason: "detach" });
  expect(await bedroom($, "status")).toBe(`no desktop window shows this session; ${STATUS}`);
});

const ABOVE_PROMPT = {
  plugin: "themes",
  surface: "desktop",
  component: "AbovePrompt",
  requestId: "above",
  props: {
    hasSurvey: false,
    isCollapsed: false,
    isWorking: false,
    maxRows: 20,
    bodyColumns: 95,
    scroll: { offset: 0, bodyRows: 20 },
    view: {},
    rows: [],
  },
} as const;

test("a desktop drawing above the prompt with no attach seen starts the room once", async ($, on) => {
  const placed: string[] = [];
  const themeCalls: string[] = [];
  const registered: string[] = [];

  const clock = engine(on, [], placed, themeCalls, registered);
  await $.session.start({ cwd: "/", surface: null, isInteractive: true });
  const ui = await $.ui.mount(ABOVE_PROMPT);
  await clock.advance(10);
  await ui.unmount();
  const again = await $.ui.mount(ABOVE_PROMPT);
  await clock.advance(10);
  await again.unmount();

  expect(registered).toEqual(["bedroom"]);
  expect(themeCalls).toEqual(["set"]);
});

test("/bedroom answers are for the person alone: none reaches the model", async ($, on) => {
  const placed: string[] = [];

  engine(on, ["desktop"], placed);
  await $.session.start({ cwd: "/", surface: "desktop", isInteractive: true });
  const answer = await $.command.run({
    command: "bedroom",
    args: "status",
    origin: { kind: "composer" },
    presentation: { isFullscreen: false, columns: 100 },
  });

  expect(answer).toMatchObject({ text: STATUS, isTextDisplayOnly: true });
});

test("the desktop draws the card whatever the session says of its surfaces", async ($, on) => {
  const placed: string[] = [];

  engine(on, [], placed);
  await $.session.start({ cwd: "/", surface: "desktop", isInteractive: true });
  await bedroom($, "");

  const ui = await $.ui.mount(cardOf(placed[0]!));

  expect((await ui.find({ key: "switch-tv" }))?.type).toBe("Button");
  await ui.unmount();
});
