import type {
  ContextCategory,
  RenderSurface,
  SessionContextBreakdown,
  UsageUnit,
} from "claude-code";
import { expect, type Mounted, type TestBody, test } from "claude-code/testing";

import { SKILLS_FIX, tokens } from "./parts";

const PANE = "context-budget-live";
const HEADER = "◆ context 90k of 1M · compacts at 955k 9%";

const CATEGORIES: ContextCategory[] = [
  { name: "System prompt", tokens: 10_000, color: "promptBorder", isDeferred: false, kind: "used" },
  { name: "Messages", tokens: 80_000, color: "permission", isDeferred: false, kind: "used" },
  {
    name: "Autocompact buffer",
    tokens: 45_000,
    color: "warning",
    isDeferred: false,
    kind: "buffer",
  },
  { name: "Free space", tokens: 865_000, color: "inactive", isDeferred: false, kind: "free" },
  { name: "MCP tools", tokens: 5_000, color: "subtle", isDeferred: true, kind: "deferred" },
];

type Usage =
  | "breakdown"
  | "no-threshold"
  | "no-breakdown"
  | "rejected"
  | "breakdown-rejected"
  | "empty"
  | "skills-over"
  | "skills-under";

const withSkills = (skills: number): ContextCategory[] =>
  CATEGORIES.flatMap((c) =>
    c.kind === "free"
      ? [{ ...c, tokens: c.tokens - skills }]
      : c.name === "System prompt"
        ? [
            c,
            {
              name: "Skills",
              tokens: skills,
              color: "suggestion",
              isDeferred: false,
              kind: "used",
            },
          ]
        : [c],
  );

const SKILLS: Partial<Record<Usage, number>> = { "skills-over": 10_000, "skills-under": 9_000 };

const breakdown = (threshold: boolean, skills?: number): SessionContextBreakdown => ({
  categories: skills === undefined ? CATEGORIES : withSkills(skills),
  totalTokens: 90_000,
  maxTokens: 1_000_000,
  rawMaxTokens: 1_000_000,
  autocompactSource: "model-default",
  percentage: 9,
  gridRows: [],
  model: "Opus 5.5",
  memoryFiles: [],
  mcpTools: [],
  agents: [],
  ...(threshold ? { autoCompactThreshold: 955_000 } : {}),
  isAutoCompactEnabled: threshold,
  apiUsage: null,
});

type Kit = Parameters<TestBody>[0];
type Stub = Parameters<TestBody>[1];

const world = (
  on: Stub,
  usage: Usage = "breakdown",
  held?: { call: number; until: Promise<void>; reached?: () => void },
) => {
  const w = {
    open: [] as string[],
    registered: [] as unknown[],
    usageCalls: 0,
    toasts: [] as string[],
    surfaces: ["terminal"] as RenderSurface[],
  };
  on("session.surfaces", () => ({ value: w.surfaces }));
  on("session.usage", async ($: unknown, e: { breakdown?: string }) => {
    w.usageCalls += 1;
    const older = held?.call === w.usageCalls;
    if (older) {
      held?.reached?.();
      await held?.until;
    }
    if (usage === "rejected" || (usage === "breakdown-rejected" && e.breakdown !== undefined))
      return { deny: "usage unavailable" };
    const context =
      usage === "empty" ? { window: 1_000_000 } : { window: 1_000_000, tokens: 88_000, percent: 9 };
    const plain = usage === "no-breakdown" || e.breakdown === undefined;
    const b = {
      ...breakdown(usage !== "no-threshold", SKILLS[usage]),
      ...(older ? { totalTokens: 50_000 } : {}),
    };
    return {
      value: {
        startedAt: 0,
        rateLimits: [],
        context: plain ? context : { ...context, breakdown: b },
      },
    };
  });
  on("ui.open", ($: unknown, e: { id: string }) => {
    if (!w.open.includes(e.id)) w.open.push(e.id);
    return { value: { isPlaced: true } };
  });
  on("ui.close", ($: unknown, e: { id: string }) => {
    w.open = w.open.filter((id) => id !== e.id);
    return { value: undefined };
  });
  on("ui.panes", () => ({
    value: w.open.map((id) => ({ id, title: id, isShown: true, isFocused: false, isPlaced: true })),
  }));
  on("ui.toast", ($: unknown, e: { text: string }) => {
    w.toasts.push(e.text);
    return { value: undefined };
  });
  on("command.register", ($: unknown, e: { name: string }) => {
    w.registered.push(e);
    return { value: { command: e.name } };
  });
  on("session.start", () => ({ cwd: "/work" }));
  on("session.end", ($: unknown, e: { sessionId: string }) => ({ sessionId: e.sessionId }));
  on("session.measure", ($: unknown, e: { changed: readonly UsageUnit[] }) => ({
    changed: [...e.changed],
  }));
  on("prompt.submit", ($: unknown, e: { text: string }) => ({ text: e.text }));
  on("ui.render", { component: "AbovePrompt" }, () => ({
    type: "Text",
    children: ["other plugin row"],
  }));
  return w;
};

const submit = ($: Kit) =>
  $.prompt.submit({ text: "hello", wait: false, origin: { kind: "composer" } });
const run = ($: Kit, args: string) =>
  $.command.run({
    command: "context-budget",
    args,
    origin: { kind: "composer" },
    presentation: { isFullscreen: false, columns: 120 },
  });
const live = ($: Kit) => run($, "live");
const start = ($: Kit) =>
  $.session.start({ cwd: "/work", surface: "terminal", isInteractive: true });
const measure = ($: Kit, changed: UsageUnit[] = ["context"]) =>
  $.session.measure({
    context: { window: 1_000_000, tokens: 88_000, percent: 9 },
    rateLimits: [],
    changed,
  });
const showBand = async ($: Kit) => {
  await run($, "live band");
  await measure($);
};

type Drawing = Pick<Mounted, "findAll" | "unmount">;
type Found = { type: string; text: string; props: Record<string, unknown>; children: unknown[] };

const mountPane = ($: Kit, surface: "terminal" | "desktop" = "terminal") =>
  $.ui.mount({
    plugin: "context-budget",
    surface,
    component: "Pane",
    requestId: PANE,
    props: {
      title: "Context",
      isFocused: false,
      bodyColumns: 60,
      placement: "dock",
      scroll: { offset: 0, bodyRows: 20 },
      view: {},
    },
  });

const mountBand = (
  $: Kit,
  {
    bodyColumns = 60,
    hasSurvey = false,
    surface = "terminal",
  }: { bodyColumns?: number; hasSurvey?: boolean; surface?: RenderSurface } = {},
) =>
  $.ui.mount({
    plugin: "context-budget",
    surface,
    component: "AbovePrompt",
    props: {
      hasSurvey,
      isCollapsed: false,
      isWorking: false,
      maxRows: 12,
      bodyColumns,
      scroll: { offset: 0, bodyRows: 12 },
      view: {},
    },
  });

const textNodes = async (ui: Drawing): Promise<Found[]> => {
  const found: Found[] = await ui.findAll({ type: "Text" });
  await ui.unmount();
  return found;
};
const texts = async (ui: Drawing): Promise<string[]> => (await textNodes(ui)).map((t) => t.text);

const segments = (found: Found[]) => found.filter((t) => /^[█░]+$/.test(t.text));

for (const surface of ["terminal", "desktop"] as const) {
  test(`pane: /context-budget live opens a pane headed with used, window, threshold and percent (${surface})`, async ($, on) => {
    const w = world(on);
    await live($);
    expect(w.open).toEqual([PANE]);
    expect(await texts(await mountPane($, surface))).toContain(HEADER);
  });
}

test("pane: the legend lists every category with tokens and percent, each swatch in its row theme key", async ($, on) => {
  world(on);
  await live($);
  const found = await textNodes(await mountPane($));
  const shown = found.map((t) => t.text);
  expect(shown).toContain("System prompt 10k 1%");
  expect(shown).toContain("Messages 80k 8%");
  expect(shown).toContain("Autocompact buffer 45k 5%");
  expect(shown).toContain("Free space 865k 87%");
  expect(shown).toContain("MCP tools 5k deferred");
  const swatches = found.filter((t) => t.text === "■ ").map((t) => t.props.color);
  expect(swatches).toEqual(["promptBorder", "permission", "warning", "inactive", "subtle"]);
});

test("pane: the bar leaves out the deferred row, fills the body width and dims the free space", async ($, on) => {
  world(on);
  await live($);
  const bar = segments(await textNodes(await mountPane($)));
  expect(bar.map((s) => s.props.color)).toEqual([
    "promptBorder",
    "permission",
    "warning",
    "inactive",
  ]);
  expect(bar.map((s) => s.text).join("")).toHaveLength(60);
  expect(bar[3]?.props.dimColor).toBe(true);
  expect(bar[0]?.props.dimColor).not.toBe(true);
});

test('pane: no "compacts at" clause when auto-compaction has no threshold', async ($, on) => {
  world(on, "no-threshold");
  await live($);
  const shown = await texts(await mountPane($));
  expect(shown).toContain("◆ context 90k of 1M 9%");
  expect(shown.join("\n")).not.toContain("compacts at");
});

test("pane: /context-budget live before any response says it is waiting for the next response", async ($, on) => {
  world(on, "empty");
  await live($);
  const shown = await texts(await mountPane($));
  expect(shown).toContain("waiting for next response");
  expect(shown.join("\n")).not.toContain("◆ context");
  expect(shown.join("\n")).not.toContain("usage unavailable");
});

test("pane: a failed breakdown shows the header from the plain usage figures and a one-line error", async ($, on) => {
  world(on, "breakdown-rejected");
  await live($);
  const shown = await texts(await mountPane($));
  expect(shown).toContain("◆ context 88k of 1M 9%");
  expect(shown.filter((t) => t.startsWith("usage unavailable:"))).toHaveLength(1);
});

const BAND_OPT = { options: { live_display: "band" } };
const OFF_OPT = { options: { live_display: "off" } };
const PANE_OPT = { options: { live_display: "pane" } };

test("pane: a refresh that resolves after a newer one is dropped", BAND_OPT, async ($, on) => {
  let release = () => {};
  const w = world(on, "breakdown", {
    call: 1,
    until: new Promise<void>((resolve) => (release = resolve)),
  });
  const older = measure($);
  await measure($);
  release();
  await older;
  expect(w.usageCalls).toBe(2);
  expect(await texts(await mountBand($))).toContain(HEADER);
});

test("pane: usage with no breakdown shows a one-line error under the window figures", async ($, on) => {
  world(on, "no-breakdown");
  await live($);
  const shown = await texts(await mountPane($));
  expect(shown).toContain("◆ context 88k of 1M 9%");
  expect(shown.filter((t) => t.startsWith("usage unavailable:"))).toHaveLength(1);
});

test("pane: a rejected usage call shows a one-line error", async ($, on) => {
  world(on, "rejected");
  await live($);
  const shown = await texts(await mountPane($));
  expect(shown.filter((t) => t.startsWith("usage unavailable:"))).toHaveLength(1);
  expect(shown.join("\n")).not.toContain("waiting for next response");
});

test("band: bare /context-budget live toggles the detail pane and leaves the band on", async ($, on) => {
  const w = world(on);
  await showBand($);
  await live($);
  expect(w.open).toEqual([PANE]);
  expect(await texts(await mountBand($))).toContain(HEADER);
  await live($);
  expect(w.open).toEqual([]);
  expect(await texts(await mountBand($))).toContain(HEADER);
});

for (const args of ["live", "live pane"]) {
  test(`pane (desktop): /context-budget ${args} points to the app's Context panel and opens no pane`, async ($, on) => {
    const w = world(on);
    w.surfaces = ["desktop"];
    await run($, args);
    expect(w.open).toEqual([]);
    expect(w.toasts).toEqual([
      "The Desktop app shows this breakdown under Context in the session details panel; /context-budget live band keeps it above the prompt",
    ]);
  });
}

test("pane: a session drawn in a terminal and the Desktop app still opens the pane", async ($, on) => {
  const w = world(on);
  w.surfaces = ["terminal", "desktop"];
  await live($);
  expect(w.open).toEqual([PANE]);
  expect(w.toasts).toEqual([]);
});

test("pane: a second /context-budget live closes the open pane", async ($, on) => {
  const w = world(on);
  await live($);
  await live($);
  expect(w.open).toEqual([]);
});

test("pane: after the person closes the pane, /context-budget live opens it again", async ($, on) => {
  const w = world(on);
  await live($);
  w.open = [];
  await live($);
  expect(w.open).toEqual([PANE]);
});

test("pane: a measurement refreshes only while the pane is open and only when the context moved", async ($, on) => {
  const w = world(on);
  await measure($);
  expect(w.usageCalls).toBe(0);
  await live($);
  const opened = w.usageCalls;
  await measure($, ["cost"]);
  expect(w.usageCalls).toBe(opened);
  await measure($);
  expect(w.usageCalls).toBe(opened + 1);
});

test("band: a bordered band of header, bar and legend, five rows, above other plugins' rows", async ($, on) => {
  world(on);
  await showBand($);
  const ui = await mountBand($);
  const boxes: Found[] = await ui.findAll({ type: "Box" });
  const found: Found[] = await ui.findAll({ type: "Text" });
  await ui.unmount();
  const framed = boxes.filter((b) => b.props.borderStyle !== undefined);
  expect(framed).toHaveLength(1);
  expect(framed[0]?.children).toHaveLength(3);
  const shown = found.map((t) => t.text);
  expect(shown).toContain(HEADER);
  expect(shown).toContain("other plugin row");
  const bar = segments(found);
  expect(bar.map((s) => s.props.color)).toEqual([
    "promptBorder",
    "permission",
    "warning",
    "inactive",
  ]);
  expect(bar.map((s) => s.text).join("")).toHaveLength(58);
  const legend = shown.find((t) => t.startsWith("System prompt"));
  expect(legend).toBe(
    "System prompt 10k 1%  Messages 80k 8%  Autocompact buffer 45k 5%  Free space 865k 87%",
  );
});

const desktopBand = async ($: Kit) => {
  await showBand($);
  const ui = await mountBand($, { surface: "desktop" });
  const boxes: Found[] = await ui.findAll({ type: "Box" });
  const found: Found[] = await ui.findAll({ type: "Text" });
  const drawn = await ui.drawn();
  await ui.unmount();
  return { boxes, found, drawn, shown: found.map((t) => t.text) };
};

const hovers = (node: unknown): [string, unknown][] => {
  if (typeof node !== "object" || node === null) return [];
  const {
    props,
    hover,
    children = [],
  } = node as { props?: { key?: unknown }; hover?: unknown; children?: unknown[] };
  const own: [string, unknown][] =
    hover !== undefined && typeof props?.key === "string" ? [[props.key, hover]] : [];
  return [...own, ...children.flatMap(hovers)];
};

const figures = (found: Found[]) =>
  found.filter((t) => t.text === "90k" || t.text === "9%").map((t) => [t.text, t.props.color]);

test("band (desktop): one line of figures, a proportional bar and hover labels, above other plugins' rows", async ($, on) => {
  world(on);
  const { boxes, drawn, shown } = await desktopBand($);
  expect(boxes.filter((b) => b.props.borderStyle !== undefined)).toHaveLength(0);
  expect(shown.join(" | ")).toContain("Context 90k / 1M · 9%");
  expect(shown.join(" | ")).toContain("Messages 80k · 8%");
  expect(shown.at(-1)).toBe("other plugin row");
  const names = ["System prompt", "Messages", "Autocompact buffer", "Free space"];
  expect(hovers(drawn)).toEqual([
    ["seg-System prompt", { scope: "seg-System prompt", backgroundColor: "inactive" }],
    ["seg-Messages", { scope: "seg-Messages", backgroundColor: "inactive" }],
    ["seg-Autocompact buffer", { scope: "seg-Autocompact buffer", backgroundColor: "inactive" }],
    ["seg-Free space", { scope: "seg-Free space", backgroundColor: "subtle" }],
    ...names.map((n): [string, unknown] => [`tip-${n}`, { scope: `seg-${n}`, display: "flex" }]),
  ]);
  const keyed = (prefix: string) =>
    boxes.filter((b) => String(b.props.key ?? "").startsWith(prefix));
  const bar = keyed("seg-");
  expect(bar.map((b) => [b.props.key, b.props.backgroundColor, b.props.flexGrow])).toEqual([
    ["seg-System prompt", "promptBorder", 10],
    ["seg-Messages", "permission", 80],
    ["seg-Autocompact buffer", "warning", 45],
    ["seg-Free space", undefined, 865],
  ]);
  expect(keyed("tip-").map((b) => [b.props.position, b.props.display])).toEqual(
    Array(4).fill(["absolute", "none"]),
  );
  expect(boxes.find((b) => b.props.position === "relative")?.props.width).toBe(30);
});

test("band (desktop): the figures are uncolored and no other plugin's file is read", async ($, on) => {
  world(on);
  const reads: string[] = [];
  on("fs.read", ($: unknown, e: { path: string }) => {
    reads.push(e.path);
    throw new Error(`ENOENT: ${e.path}`);
  });
  expect(figures((await desktopBand($)).found)).toEqual([
    ["90k", undefined],
    ["9%", undefined],
  ]);
  expect(reads).toEqual([]);
});

test("band (desktop): a Skills row at 1% names itself in the warning color on hover", async ($, on) => {
  world(on, "skills-over");
  const { found } = await desktopBand($);
  expect(found.find((t) => t.text === "Skills")?.props.color).toBe("warning");
  expect(found.find((t) => t.text === "Messages")?.props.color).toBeUndefined();
});

test("band: a narrow band shrinks the bar to the body and truncates header and legend", async ($, on) => {
  world(on);
  await showBand($);
  const found = await textNodes(await mountBand($, { bodyColumns: 20 }));
  expect(
    segments(found)
      .map((s) => s.text)
      .join(""),
  ).toHaveLength(18);
  const header = found.find((t) => t.text === HEADER);
  const legend = found.find((t) => t.text.startsWith("System prompt"));
  expect(header?.props.wrap).toBe("truncate");
  expect(legend?.props.wrap).toBe("truncate");
});

test("band: yields to a survey, leaving the other rows", async ($, on) => {
  world(on);
  await showBand($);
  const shown = await texts(await mountBand($, { hasSurvey: true }));
  expect(shown).toEqual(["other plugin row"]);
});

test("band: draws nothing before any measurement", BAND_OPT, async ($, on) => {
  world(on);
  expect(await texts(await mountBand($))).toEqual(["other plugin row"]);
});

test("band: draws nothing when the usage call is rejected", async ($, on) => {
  world(on, "rejected");
  await showBand($);
  expect(await texts(await mountBand($))).toEqual(["other plugin row"]);
});

test("band: draws nothing when usage carries no breakdown", async ($, on) => {
  world(on, "no-breakdown");
  await showBand($);
  expect(await texts(await mountBand($))).toEqual(["other plugin row"]);
});

test(
  "band: the live_display option band draws the band from the first measurement",
  BAND_OPT,
  async ($, on) => {
    world(on);
    await measure($);
    expect(await texts(await mountBand($))).toContain(HEADER);
  },
);

test(
  "off: the live_display option off draws nothing and makes no usage call",
  OFF_OPT,
  async ($, on) => {
    const w = world(on);
    await start($);
    await measure($);
    expect(w.usageCalls).toBe(0);
    expect(await texts(await mountBand($))).toEqual(["other plugin row"]);
  },
);

test("off: /context-budget live off closes the pane and stops refreshing", async ($, on) => {
  const w = world(on);
  await live($);
  await run($, "live off");
  expect(w.open).toEqual([]);
  const calls = w.usageCalls;
  await measure($);
  expect(w.usageCalls).toBe(calls);
});

test(
  "mode: a later session.start does not reset a mode chosen with /context-budget live",
  PANE_OPT,
  async ($, on) => {
    world(on);
    await start($);
    await run($, "live band");
    await start($);
    await measure($);
    expect(await texts(await mountBand($))).toContain(HEADER);
  },
);

for (const reason of ["clear", "resume"] as const) {
  test(`band: a session.end (${reason}) clears the old figures until the next measurement`, async ($, on) => {
    world(on);
    await showBand($);
    await $.session.end({ reason, sessionId: "s1", resume: { id: "s1" } });
    expect(await texts(await mountBand($))).toEqual(["other plugin row"]);
    await measure($);
    expect(await texts(await mountBand($))).toContain(HEADER);
  });
}

test("band: a refresh in flight when the session ends writes nothing", BAND_OPT, async ($, on) => {
  let release = () => {};
  let reached = () => {};
  const held = new Promise<void>((resolve) => (reached = resolve));
  world(on, "breakdown", {
    call: 1,
    until: new Promise<void>((resolve) => (release = resolve)),
    reached,
  });
  const inFlight = measure($);
  await held;
  await $.session.end({ reason: "clear", sessionId: "s1", resume: { id: "s1" } });
  release();
  await inFlight;
  expect(await texts(await mountBand($))).toEqual(["other plugin row"]);
});

const SKILLS_ROW = "Skills 10k 1%";
const FIX = `  ${SKILLS_FIX}`;

test("warning: a Skills row at 1% of the window is amber in the pane and names the fix under it", async ($, on) => {
  world(on, "skills-over");
  await live($);
  const found = await textNodes(await mountPane($));
  const shown = found.map((t) => t.text);
  expect(found.find((t) => t.text === SKILLS_ROW)?.props.color).toBe("warning");
  expect(shown.indexOf(FIX)).toBe(shown.indexOf(SKILLS_ROW) + 1);
  expect(FIX).toContain("/skill-doctor");
  expect(FIX).toContain("skillListingBudgetFraction");
  const rows = found.filter((t) => t.text !== "■ " && segments([t]).length === 0);
  expect(rows.filter((t) => t.props.color === "warning").map((t) => t.text)).toEqual([
    SKILLS_ROW,
    FIX,
  ]);
});

test("warning: a Skills row below 1% renders as any other row, with no color and no fix", async ($, on) => {
  world(on, "skills-under");
  await live($);
  const found = await textNodes(await mountPane($));
  expect(found.find((t) => t.text === "Skills 9k 1%")?.props.color).toBeUndefined();
  expect(found.map((t) => t.text).join("\n")).not.toContain("/skill-doctor");
});

test(
  "warning: the band legend draws a Skills entry at 1% in the warning color, the rest plain",
  BAND_OPT,
  async ($, on) => {
    world(on, "skills-over");
    await measure($);
    const found = await textNodes(await mountBand($));
    const legend = found.filter((t) => /^(System prompt|Skills|  Messages)/.test(t.text));
    expect(legend.map((t) => [t.text, t.props.color])).toEqual([
      ["System prompt 10k 1%  ", undefined],
      [SKILLS_ROW, "warning"],
      ["  Messages 80k 8%  Autocompact buffer 45k 5%  Free space 855k 86%", undefined],
    ]);
    expect(found.map((t) => t.text).join("\n")).not.toContain("/skill-doctor");
  },
);

test(
  "warning: the band legend stays one plain line when Skills is below 1%",
  BAND_OPT,
  async ($, on) => {
    world(on, "skills-under");
    await measure($);
    const shown = await texts(await mountBand($));
    expect(shown).toContain(
      "System prompt 10k 1%  Skills 9k 1%  Messages 80k 8%  Autocompact buffer 45k 5%  Free space 856k 86%",
    );
  },
);

test("tokens: a value that rounds up to the next unit reads in that unit", () => {
  expect([999, 999.6, 1_500, 999_499, 999_500, 999_999, 1_000_000, 1_500_000].map(tokens)).toEqual([
    "999",
    "1k",
    "2k",
    "999k",
    "1M",
    "1M",
    "1M",
    "1.5M",
  ]);
});

test("command: session.start registers /context-budget to run mid-turn", async ($, on) => {
  const w = world(on);
  await start($);
  expect(w.registered).toEqual([
    expect.objectContaining({ name: "context-budget", immediate: true }),
  ]);
});

for (const reason of ["clear", "resume"] as const) {
  test(`command: the prompt after a session.end (${reason}) registers /context-budget again`, async ($, on) => {
    const w = world(on);
    await $.session.end({ reason, sessionId: "s1", resume: { id: "s1" } });
    expect(await submit($)).toEqual({ text: "hello" });
    expect(w.registered).toEqual([expect.objectContaining({ name: "context-budget" })]);
    await submit($);
    expect(w.registered).toHaveLength(1);
  });
}

test("command: a prompt with no session.end before it registers nothing and passes through unchanged", async ($, on) => {
  const w = world(on);
  expect(await submit($)).toEqual({ text: "hello" });
  expect(w.registered).toEqual([]);
});

const stubEnablementLayers = (
  on: Stub,
  { repoYaml, userConfig }: { repoYaml?: string; userConfig?: Record<string, unknown> } = {},
) => {
  const repoFile = "/work/docs/conventions/context-budget.yaml";
  const isRepoFile = (path: string) =>
    path.replace(/^[A-Za-z]:/, "").replaceAll("\\", "/") === repoFile;
  on("settings.read", ($: unknown, e: { source?: string }) => ({
    value:
      e.source === "user" && userConfig
        ? { pluginConfigs: { "context-budget@melodic-software": { options: userConfig } } }
        : {},
  }));
  on("fs.stat", ($: unknown, e: { path: string }) => {
    if (isRepoFile(e.path) && repoYaml !== undefined) {
      return { value: { kind: "file", size: repoYaml.length, mtimeMs: 0, isLink: false } };
    }
    return { deny: `ENOENT: ${e.path}` };
  });
  on("fs.read", ($: unknown, e: { path: string }) => {
    if (isRepoFile(e.path) && repoYaml !== undefined) return { value: repoYaml };
    return { deny: `ENOENT: ${e.path}` };
  });
};

const DISABLED_BAND_OPT = { options: { context_budget_enabled: false, live_display: "band" } };
const ENABLED_BAND_OPT = { options: { context_budget_enabled: true, live_display: "band" } };
const ENABLED_OFF_OPT = { options: { context_budget_enabled: true, live_display: "off" } };

test(
  "enablement: user false does nothing whatever docs/conventions/context-budget.yaml says",
  DISABLED_BAND_OPT,
  async ($, on) => {
    const w = world(on);
    stubEnablementLayers(on, { repoYaml: "context_budget_enabled: true\n" });
    await start($);
    await measure($);
    expect(w.registered).toEqual([]);
    expect(w.usageCalls).toBe(0);
    expect(await texts(await mountBand($))).toEqual(["other plugin row"]);
  },
);

test("enablement: user unset and repository false does nothing", BAND_OPT, async ($, on) => {
  const w = world(on);
  stubEnablementLayers(on, { repoYaml: "context_budget_enabled: false\n" });
  await start($);
  await measure($);
  expect(w.registered).toEqual([]);
  expect(w.usageCalls).toBe(0);
  expect(await texts(await mountBand($))).toEqual(["other plugin row"]);
});

test("enablement: user unset and repository true runs normally", BAND_OPT, async ($, on) => {
  const w = world(on);
  stubEnablementLayers(on, { repoYaml: "context_budget_enabled: true\n" });
  await start($);
  await measure($);
  expect(w.registered).toEqual([expect.objectContaining({ name: "context-budget" })]);
  expect(await texts(await mountBand($))).toContain(HEADER);
});

test(
  "enablement: explicit user true overrides repository false",
  ENABLED_BAND_OPT,
  async ($, on) => {
    const w = world(on);
    stubEnablementLayers(on, {
      repoYaml: "context_budget_enabled: false\n",
      userConfig: { context_budget_enabled: true },
    });
    await start($);
    await measure($);
    expect(w.registered).toEqual([expect.objectContaining({ name: "context-budget" })]);
    expect(await texts(await mountBand($))).toContain(HEADER);
  },
);

test(
  "enablement: live_display off keeps /context-budget registered while context_budget_enabled is true",
  ENABLED_OFF_OPT,
  async ($, on) => {
    const w = world(on);
    stubEnablementLayers(on);
    await start($);
    expect(w.registered).toEqual([expect.objectContaining({ name: "context-budget" })]);
    expect(w.usageCalls).toBe(0);
  },
);
