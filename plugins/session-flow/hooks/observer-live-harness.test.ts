import type { SessionRateLimit } from "claude-code";
import { type Engine, expect } from "claude-code/testing";

import { snapshotPath } from "./context-zone-reader.js";
import SAMPLE from "./observer-harness.transcript.js";
import { CONTEXT_NOTE, CONTEXT_REASSURANCE, ruleKey } from "./observer-live.js";
import {
  answer,
  BAND,
  complete,
  DATA,
  FINDING,
  heldReply,
  ledgerFiles,
  ledgerOf,
  live,
  peerRecord,
  SHARED,
  SID,
  settle,
  start,
  startAndStep,
  steps,
  test,
  turn,
  type World,
  world,
} from "./observer-live-test-helpers.js";

const HARNESS = { options: { observer_harness_check: true, observer_step_check: false } };
const HOOK_TRANSCRIPT = "/transcripts/hooks.jsonl";
const hookLines = (label: string, ms: number[]) =>
  ms
    .map((d) =>
      JSON.stringify({
        isSidechain: false,
        type: "attachment",
        attachment: {
          type: "hook_success",
          hookEvent: "PreToolUse",
          command: label,
          durationMs: d,
        },
      }),
    )
    .join("\n") + "\n";
const measure = ($: Engine, tokens: number, percent = 10, rateLimits: SessionRateLimit[] = []) =>
  $.session
    .measure({ context: { tokens, window: 1_000_000, percent }, rateLimits, changed: ["context"] })
    .then(settle);
const measuredTurn = async ($: Engine, turnId: string, cacheWritten: number, tokens: number) => {
  await turn($, turnId);
  await complete($, turnId, {
    usage: {
      input_tokens: 1,
      output_tokens: 1,
      cache_read_input_tokens: 1000,
      cache_creation_input_tokens: cacheWritten,
    },
  });
  await measure($, tokens);
};
const HOME = "/srv/u";
const publish = (
  w: World,
  zone: string,
  used_percentage: number,
  bands?: object,
  basis_source = "auto_compact",
) => {
  w.files[snapshotPath(HOME, SID)] = JSON.stringify({
    session_id: SID,
    valid_until: "2100-01-01T00:00:00Z",
    zone,
    context_window: { used_percentage, basis_source },
    ...(bands ? { bands } : {}),
  });
};

test(
  "harness checks read hook timing from the transcript at turn end and context from session.measure, call no model, and reach the ledger and band with a command in the repository root",
  HARNESS,
  async ($, on) => {
    const w = world(on, { HOME });
    on("session.measure", (_, e) => ({ changed: e.changed }));
    on("session.info", () => ({ value: { platform: "wsl", transcriptPath: HOOK_TRANSCRIPT } }));
    w.toplevel = "/repo";
    w.files[HOOK_TRANSCRIPT] = hookLines("merge-guard", [100, 200, 300, 9000, 9400]);
    await start($);
    await turn($, "t1");
    await complete($, "t1");
    expect(w.forks).toEqual([]);
    expect(live(w)).toContainEqual(expect.objectContaining({ harness: "hook-latency" }));
    const ledger = ledgerOf(w);
    expect(w.files[ledger]).toContain("(harness)");
    expect(w.files[ledger]).toContain(
      "Fix (dedicated session): profile and speed up the hook in a dedicated session: cd '/repo' && claude -n hook-pretooluse-merge-guard",
    );
    const ui = await $.ui.mount({ ...BAND, surface: "terminal" });
    expect(
      await ui.find({
        type: "Text",
        text: /observer · harness \(hook-latency\) · Hook PreToolUse: merge-guard is slow/,
      }),
    ).toBeDefined();
    const category = (await ui.findAll({ type: "Text", text: "harness" })).find(
      (t) => t.text === "harness",
    );
    expect(category?.props).toMatchObject({ dimColor: true });
    expect(category?.props.color).toBeUndefined();
    await ui.unmount();
    await measure($, 600_000, 60);
    expect(live(w).filter((r) => r.harness === "context")).toEqual([]);
    publish(w, "moderate", 60);
    await measure($, 600_000, 60);
    expect(live(w)).toContainEqual(expect.objectContaining({ harness: "context" }));
    expect(w.forks).toEqual([]);
  },
);

test(
  "a zone rise context-usage publishes during a measure is reported on that same measure",
  HARNESS,
  async ($, on) => {
    const w = world(on, { HOME });
    let next: [string, number] | undefined;
    on("session.measure", async (_, e) => {
      await Promise.resolve();
      if (next) publish(w, ...next);
      return { changed: e.changed };
    });
    await start($);
    next = ["light", 10];
    await measure($, 100_000, 10);
    expect(live(w).filter((r) => r.harness === "context")).toEqual([]);
    next = ["moderate", 60];
    await measure($, 600_000, 60);
    expect(
      live(w)
        .filter((r) => r.harness === "context")
        .map((r) => r.subject),
    ).toEqual(["600000 tokens, 60% of the auto-compact window, moderate zone"]);
  },
);

const SENDS = {
  options: { ...HARNESS.options, observer_auto_send: true, observer_turn_end_check: true },
};
const SENDS_COLLISION = { options: { ...SENDS.options, observer_collision_check: true } };
const SENDS_CUSTOM_NOTE = {
  options: { ...SENDS.options, observer_auto_note: "Stop now and fix it." },
};
const SENDS_CTX_50 = { options: { ...SENDS.options, observer_context_percents: "50" } };
const COLLISION_CUSTOM_LEAD = {
  options: {
    observer_collision_check: true,
    observer_step_check: false,
    observer_auto_send: true,
    observer_auto_note: "Custom lead.",
  },
};
const HARNESS_ONLY = { options: { observer_harness_check: true } };

test(
  "an idle collision finding waits for the turn-end check in flight, then goes with its finding in one observer turn",
  SENDS_COLLISION,
  async ($, on) => {
    const w = world(on);
    peerRecord(w);
    const release = heldReply(w);
    await start($);
    await turn($, "t1");
    await $.tool.call({ tool: "Bash", command: "true" });
    await complete($, "t1");
    await $.tool.call({ tool: "Write", file_path: SHARED, content: "x" }).then(settle);
    expect(w.submits).toEqual([]);
    release(FINDING);
    await settle();
    expect(w.submits).toHaveLength(1);
    expect(w.submits[0]).toContain("> harness: Another live session (sess-2");
    expect(w.submits[0]).toContain("> verification: Merged without reading the pr-verify verdict.");
    expect(live(w).find((r) => r.answer === "auto_sent")).toMatchObject({
      delivery: "submit",
      held: 2,
      route: "now",
    });
  },
);

test(
  "band-only harness findings reach the ledger and band in plain words, start no observer turn and deliver nothing, mid-turn or idle",
  SENDS,
  async ($, on) => {
    const w = world(on, { HOME });
    on("session.measure", (_, e) => ({ changed: e.changed }));
    const resetsAt = "2026-12-18T00:00:00Z";
    await start($);
    await turn($, "t1");
    publish(w, "moderate", 60);
    await measure($, 600_000, 60);
    await complete($, "t1");
    await measure($, 600_000, 60, [{ kind: "seven_day", percentUsed: 92, resetsAt }]);
    expect(
      live(w)
        .filter((r) => r.harness !== undefined)
        .map((r) => r.harness),
    ).toEqual(["context", "rate-limit"]);
    expect(w.files[ledgerOf(w)]).toContain("Seven-day usage limit 92% used; resets ");
    expect(w.submits).toEqual([]);
    expect(w.appends).toEqual([]);
    expect(live(w).some((r) => r.answer === "auto_sent")).toBe(false);
    const ui = await $.ui.mount({ ...BAND, surface: "terminal" });
    expect(
      await ui.find({
        type: "Text",
        text: /observer · harness \(rate-limit\) · Seven-day usage limit 92% used; resets \w{3}/,
      }),
    ).toBeDefined();
    await ui.unmount();
    await turn($, "t2");
    expect(w.appends).toEqual([]);
  },
);

test(
  "a heavy-zone context reading appends CONTEXT_NOTE mid-turn, even with a custom observer_auto_note, and its row carries heavy: true",
  SENDS_CUSTOM_NOTE,
  async ($, on) => {
    const w = world(on, { HOME });
    on("session.measure", (_, e) => ({ changed: e.changed }));
    await start($);
    await turn($, "t1");
    publish(w, "heavy", 80);
    await measure($, 800_000, 80);
    expect(w.appends).toHaveLength(1);
    expect(w.appends[0]!.split("\n").slice(0, 3)).toEqual([
      CONTEXT_NOTE,
      CONTEXT_REASSURANCE,
      "> harness: Context reached the heavy zone: 80% of the auto-compact window.",
    ]);
    expect(w.appends[0]).not.toContain("Stop now");
    expect(w.submits).toEqual([]);
    expect(live(w).find((r) => r.harness === "context")).toMatchObject({ heavy: true });
    expect(live(w).find((r) => r.answer === "auto_sent")).toMatchObject({
      delivery: "append",
      route: "next",
    });
    publish(w, "heavy", 85);
    await measure($, 850_000, 85);
    expect(w.appends).toHaveLength(1);
  },
);

test(
  "Dismiss on a sent heavy-edge receipt clears it without the not-relevant list, and only a new crossing of the edge shows it again",
  SENDS_CTX_50,
  async ($, on) => {
    const w = world(on, { HOME });
    on("session.measure", (_, e) => ({ changed: e.changed }));
    const bands = { moderate_max_used_percentage: 75 };
    const rows = async () => {
      const ui = await $.ui.mount({ ...BAND, surface: "terminal" });
      const texts = (await ui.findAll({ type: "Text", text: /^◆ observer · / })).map((t) => t.text);
      await ui.unmount();
      return texts;
    };
    await start($);
    publish(w, "moderate", 60, bands);
    await measure($, 240_000, 60);
    await turn($, "t0");
    await complete($, "t0");
    await turn($, "t1");
    publish(w, "moderate", 90, bands);
    await measure($, 360_000, 90);
    const ui = await $.ui.mount({ ...BAND, surface: "terminal" });
    expect(
      await ui.find({
        type: "Text",
        text: "◆ observer · sent · harness · Context use reached 75%: it is at 90% of the auto-compact window.",
      }),
    ).toBeDefined();
    await ui.press({ key: "dismiss" });
    await ui.unmount();
    expect(await rows()).toEqual([]);
    expect(
      live(w)
        .filter((r) => r.answer !== undefined && r.answer !== "auto_sent")
        .map((r) => r.answer),
    ).toEqual(["dismissed"]);
    expect(w.store.notRelevant ?? []).toEqual([]);
    expect(w.files[ledgerOf(w)]).toContain("- Dismissed ");
    publish(w, "moderate", 92, bands);
    await measure($, 368_000, 92);
    await complete($, "t1");
    await turn($, "t2");
    expect(await rows()).toEqual([]);
    publish(w, "moderate", 60, bands);
    await measure($, 240_000, 60);
    publish(w, "moderate", 90, bands);
    await measure($, 360_000, 90);
    expect(await rows()).toEqual([
      "◆ observer · sent · harness · Context use reached 75%: it is at 90% of the auto-compact window.",
    ]);
  },
);

for (const basis of ["full_window", "fallback"]) {
  test(
    `with a ${basis} basis (auto-compaction off or unknown), the heavy-zone context note carries no reassurance line`,
    SENDS,
    async ($, on) => {
      const w = world(on, { HOME });
      on("session.measure", (_, e) => ({ changed: e.changed }));
      await start($);
      await turn($, "t1");
      publish(w, "heavy", 80, undefined, basis);
      await measure($, 800_000, 80);
      expect(w.appends).toHaveLength(1);
      expect(w.appends[0]!.split("\n").slice(0, 2)).toEqual([
        CONTEXT_NOTE,
        "> harness: Context reached the heavy zone: 80% of the full window.",
      ]);
      expect(w.appends[0]).not.toContain(CONTEXT_REASSURANCE);
    },
  );
}

test("the heavy edge comes from the bands in the published snapshot", SENDS, async ($, on) => {
  const w = world(on, { HOME });
  on("session.measure", (_, e) => ({ changed: e.changed }));
  await start($);
  await turn($, "t1");
  publish(w, "moderate", 72, { light_max_used_percentage: 40, moderate_max_used_percentage: 70 });
  await measure($, 720_000, 72);
  expect(w.appends).toHaveLength(1);
  expect(live(w).find((r) => r.harness === "context")).toMatchObject({ heavy: true });
});

test(
  "an idle heavy-zone context reading queues and rides the next main turn start, never submitting",
  SENDS,
  async ($, on) => {
    const w = world(on, { HOME });
    on("session.measure", (_, e) => ({ changed: e.changed }));
    await start($);
    publish(w, "heavy", 80);
    await measure($, 800_000, 80);
    expect(w.submits).toEqual([]);
    expect(w.appends).toEqual([]);
    await turn($, "t1");
    expect(w.appends).toHaveLength(1);
    expect(w.appends[0]!.split("\n")[0]).toBe(CONTEXT_NOTE);
    expect(w.submits).toEqual([]);
  },
);

test(
  "a collision finding still routes now with the configured lead",
  COLLISION_CUSTOM_LEAD,
  async ($, on) => {
    const w = world(on);
    peerRecord(w);
    await start($);
    await turn($, "t1");
    await $.tool.call({ tool: "Write", file_path: SHARED, content: "x" }).then(settle);
    expect(w.appends).toHaveLength(1);
    expect(w.appends[0]!.split("\n")[0]).toBe("Custom lead.");
    expect(live(w).find((r) => r.answer === "auto_sent")).toMatchObject({
      delivery: "append",
      route: "now",
    });
  },
);

test("with harness checks off no harness hook reads the transcript or records a row", async ($, on) => {
  const w = world(on);
  on("session.info", () => ({ value: { platform: "wsl", transcriptPath: HOOK_TRANSCRIPT } }));
  w.files[HOOK_TRANSCRIPT] = hookLines("slow", [9000, 9000, 9000, 9000, 9000]);
  await start($);
  await turn($, "t1");
  await complete($, "t1");
  expect(live(w).some((r) => "harness" in r)).toBe(false);
});

test(
  "a rule found across sessions past the threshold suggests one codify session, at no model cost",
  HARNESS_ONLY,
  async ($, on) => {
    const w = world(on);
    const rule = "R6 merge only after the verdict (handoff Current rules)";
    w.files[`${DATA}/session-flow-observer/live-a.jsonl`] =
      `${JSON.stringify({ outcome: "shown", rule })}\n`;
    w.files[`${DATA}/session-flow-observer/live-b.jsonl`] =
      `${JSON.stringify({ outcome: "shown", rule: `${rule}.` })}\n`;
    w.replies.push(
      answer(FINDING),
      answer(FINDING.replace("Merged without reading", "Merged again without reading")),
    );
    await startAndStep($, 6);
    const forks = w.forks.length;
    const ledger = ledgerOf(w);
    expect(w.files[ledger]).toContain("A rule was broken in 3 observer findings across 3 sessions");
    expect(w.files[ledger]).toContain(
      'claude -n codify-r6-merge-only-after-the-verdict "/corrections:codify R6 merge only after the verdict (handoff Current rules)"',
    );
    expect(w.store.codified).toEqual([ruleKey({ rule })]);
    expect(live(w).find((r) => r.outcome === "shown")).toMatchObject({ rule });
    expect(w.forks.length).toBe(forks);
    await steps($, "t1", 12);
    expect((w.files[ledger]?.match(/A rule was broken/g) ?? []).length).toBe(1);
  },
);

const SOURCE = "handoff > Current rules";
const shownRow = (rule: string) =>
  `${JSON.stringify({ outcome: "shown", rule, ruleKey: ruleKey({ rule, source: SOURCE }) })}\n`;

test(
  "codify counts findings by their rule source across wordings and sessions, names the source in its prompt, and stores the key",
  HARNESS_ONLY,
  async ($, on) => {
    const w = world(on);
    w.files[`${DATA}/session-flow-observer/live-a.jsonl`] =
      shownRow("merge waits for the verdict") + shownRow("no merge before pr-verify says so");
    w.replies.push(answer(`${FINDING}\nsource: ${SOURCE}`));
    await startAndStep($, 6);
    const ledger = w.files[ledgerOf(w)];
    expect(ledger).toContain(
      "A rule was broken in 3 observer findings across 2 sessions: R6 merge only after the verdict (handoff Current rules)",
    );
    expect(ledger).toContain(
      'claude -n codify-handoff-current-rules "/corrections:codify R6 merge only after the verdict (handoff Current rules) (written in handoff > Current rules)"',
    );
    expect(w.store.codified).toEqual([ruleKey({ rule: "any", source: SOURCE })]);
  },
);

test(
  "a rule already in the codified list as text does not fire codify again under its new source key",
  HARNESS_ONLY,
  async ($, on) => {
    const w = world(on);
    const rule = "R6 merge only after the verdict (handoff Current rules)";
    w.files[`${DATA}/session-flow-observer/live-a.jsonl`] =
      shownRow("merge waits for the verdict") + shownRow("no merge before pr-verify says so");
    w.store.codified = [`${rule}.`];
    w.replies.push(answer(`${FINDING}\nsource: ${SOURCE}`));
    await startAndStep($, 6);
    expect(live(w).find((r) => r.outcome === "shown")).toMatchObject({
      ruleKey: ruleKey({ rule, source: SOURCE }),
    });
    expect(w.files[ledgerOf(w)]).not.toContain("A rule was broken");
    expect(w.store.codified).toEqual([`${rule}.`]);
  },
);

test(
  "after /clear the codify count reads the ended session as another session",
  HARNESS_ONLY,
  async ($, on) => {
    const w = world(on);
    const rule = "R6 merge only after the verdict (handoff Current rules)";
    w.files[`${DATA}/session-flow-observer/live-a.jsonl`] =
      `${JSON.stringify({ outcome: "shown", rule })}\n`;
    await start($);
    await turn($, "t1");
    w.replies.push(answer(FINDING));
    await steps($, "t1", 6);
    w.sid = "sess-2";
    await turn($, "t2");
    w.replies.push(
      answer(FINDING.replace("Merged without reading", "Merged again without reading")),
    );
    await steps($, "t2", 6);
    const ledgers = ledgerFiles(w)
      .map((f) => w.files[f] ?? "")
      .join("\n");
    expect(ledgers).toContain("A rule was broken in 3 observer findings across 3 sessions");
  },
);

test(
  "after /clear the first turn of the new session is not scored as a cache miss, and later harness rows go to the new session's file",
  HARNESS,
  async ($, on) => {
    const w = world(on);
    on("session.measure", (_, e) => ({ changed: e.changed }));
    await start($);
    for (const [sid, turnId, cacheWritten, tokens] of [
      [SID, "t1", 20_000, 100_000],
      ["sess-2", "t2", 160_000, 110_000],
      ["sess-2", "t3", 160_000, 120_000],
    ] as const) {
      w.sid = sid;
      await measuredTurn($, turnId, cacheWritten, tokens);
    }
    expect(live(w).some((r) => r.harness === "cache-miss")).toBe(false);
    expect(live(w, "sess-2").filter((r) => r.harness === "cache-miss")).toEqual([
      expect.objectContaining({ cause: "prefix-change", rewritten: 150_000 }),
    ]);
  },
);

const TRANSCRIPT = "/transcripts/sess-1.jsonl";
const [ORG_A, SIDECHAIN, ORG_B] = SAMPLE.split("\n").map((l) => `${l}\n`) as [
  string,
  string,
  string,
];
const twoTurns = async ($: Engine, between: () => void = () => {}) => {
  for (const [turnId, cacheWritten, tokens] of [
    ["t1", 20_000, 100_000],
    ["t2", 160_000, 110_000],
  ] as const) {
    if (turnId === "t2") between();
    await measuredTurn($, turnId, cacheWritten, tokens);
  }
};

test(
  "a rewrite after the transcript names another organization is recorded as an account switch, shown nowhere, and reads only the new tail",
  HARNESS,
  async ($, on) => {
    const w = world(on);
    on("session.measure", (_, e) => ({ changed: e.changed }));
    on("session.info", () => ({ value: { platform: "wsl", transcriptPath: TRANSCRIPT } }));
    const first = `{"type":"user","text":"café 漢字"}\n${ORG_A}`;
    w.files[TRANSCRIPT] = first;
    await start($);
    await twoTurns(
      $,
      () =>
        (w.files[TRANSCRIPT] +=
          `{"type":"user","text":"naïve"}\n${SIDECHAIN}${ORG_B}{"type":"partial`),
    );
    expect(live(w).filter((r) => r.harness === "cache-miss")).toEqual([
      expect.objectContaining({ cause: "account-switch", rewritten: 150_000 }),
    ]);
    expect(live(w).find((r) => r.harness === "cache-miss")).not.toHaveProperty("finding");
    expect(ledgerFiles(w)).toEqual([]);
    expect(w.offsets).toEqual([0, new TextEncoder().encode(first).length]);
    expect(Object.values(w.files).join("\n").replace(w.files[TRANSCRIPT]!, "")).not.toContain(
      "org-",
    );
  },
);

for (const [name, info, setup] of [
  ["a denied session.info", { deny: "privacy" }, () => {}],
  ["a missing transcript", { value: { platform: "wsl", transcriptPath: TRANSCRIPT } }, () => {}],
  [
    "a transcript read error",
    { value: { platform: "wsl", transcriptPath: TRANSCRIPT } },
    (w: World) => ((w.files[TRANSCRIPT] = ORG_A), (w.readError = TRANSCRIPT)),
  ],
] as const) {
  test(
    `with ${name} the account signal is unknown: the observer keeps working and the rewrite stays a prefix change`,
    HARNESS,
    async ($, on) => {
      const w = world(on);
      on("session.measure", (_, e) => ({ changed: e.changed }));
      on("session.info", () => info);
      setup(w);
      await start($);
      await twoTurns($);
      expect(live(w).filter((r) => r.harness === "cache-miss")).toEqual([
        expect.objectContaining({ cause: "prefix-change", finding: true }),
      ]);
    },
  );
}

test(
  "a resumed session does not show its context crossing or rate-limit window again",
  HARNESS,
  async ($, on) => {
    const w = world(on, { HOME });
    on("session.measure", (_, e) => ({ changed: e.changed }));
    const window = (resetsAt: string): SessionRateLimit[] => [
      { kind: "five_hour", percentUsed: 85, resetsAt },
    ];
    await start($);
    publish(w, "moderate", 60);
    await measure($, 600_000, 60, window("r1"));
    await start($);
    publish(w, "moderate", 61);
    await measure($, 610_000, 61, window("r1"));
    publish(w, "heavy", 80);
    await measure($, 800_000, 80, window("r2"));
    expect(
      live(w)
        .filter((r) => r.harness === "context" || r.harness === "rate-limit")
        .map((r) => r.subject),
    ).toEqual([
      "600000 tokens, 60% of the auto-compact window, moderate zone",
      "five_hour: 85% used, resets r1",
      "800000 tokens, 80% of the auto-compact window, heavy zone",
      "five_hour: 85% used, resets r2",
    ]);
  },
);
