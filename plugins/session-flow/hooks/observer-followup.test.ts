import { expect, test } from "claude-code/testing";

import { AUTO_NOTE, type Finding, noteFor } from "./observer-live.js";
import {
  type Effect,
  type Event,
  initial,
  type Options,
  readOptions,
  type State,
  step,
} from "./observer-machine.js";

const finding = (text: string): Finding => ({
  finding: text,
  category: "process",
  rule: "R1",
  evidence: "e",
});

const play = (s: State, events: readonly Event[], o: Options) => {
  const effects: Effect[] = [];
  for (const e of events) {
    const r = step(s, e, o);
    s = r.state;
    effects.push(...r.effects);
  }
  return { state: s, effects };
};

const deliveries = (effects: readonly Effect[]) =>
  effects.flatMap((fx) => (fx.kind === "deliver" ? [fx] : []));

const turn = (turnId: string, text = ""): Event[] => [
  { kind: "turn-started", main: true, turnId, text, paused: false },
  { kind: "turn-completed", main: true, turnId, isAborted: false },
];

const checkPending = (turnId: string, ...found: Finding[]): Event[] => {
  const req = { trigger: "turn-end" as const, turnId, step: -1, gen: 0, open: null };
  return [
    { kind: "check-requested", trigger: "turn-end", turnId, step: -1, paused: false, skip: 0 },
    ...found.map((f) => ({ kind: "finding-accepted" as const, req, finding: f, ledger: "/l.md" })),
  ];
};
const check = (turnId: string, ...found: Finding[]): Event[] => [
  ...checkPending(turnId, ...found),
  { kind: "check-finished", paused: false },
];

const observerTurn = (turnId: string): Event[] => [
  { kind: "prompt-submitted", byPerson: false, ours: true, paused: false, typedPast: 0 },
  ...turn(turnId),
];

const afterObserverTurn = (o: Options) =>
  play(
    initial(),
    [
      { kind: "session-started" },
      ...turn("t1"),
      ...check("t1", finding("First.")),
      ...observerTurn("t2"),
    ],
    o,
  );
const heldAfterObserverTurn = (o: Options) =>
  play(afterObserverTurn(o).state, checkPending("t2", finding("Second.")), o).state;
const spentFollowup = (o: Options) =>
  play(afterObserverTurn(o).state, [...check("t2", finding("Second.")), ...observerTurn("t3")], o)
    .state;

const opts = (extra: Record<string, unknown> = {}) =>
  readOptions({ observer_auto_send: true, ...extra }).options;

test("observer_followup_turns defaults to 1, takes 0, and rejects a negative count", () => {
  expect(readOptions({}).options.followupTurns).toBe(1);
  expect(readOptions({ observer_followup_turns: 0 }).options.followupTurns).toBe(0);
  expect(readOptions({ observer_followup_turns: -1 }).invalid).toEqual(["observer_followup_turns"]);
});

test("one finding after an observer turn starts exactly one follow-up submit once its check settles", () => {
  const o = opts();
  const before = afterObserverTurn(o);
  expect(deliveries(before.effects)).toHaveLength(1);
  const r = play(before.state, check("t2", finding("Second.")), o);
  expect(deliveries(r.effects)).toEqual([
    expect.objectContaining({
      delivery: "submit",
      text: noteFor(finding("Second."), "plugin", AUTO_NOTE),
      held: 1,
    }),
  ]);
  expect(r.state.submitWaiting).toBe(true);
});

test("three findings that arrive while a check is in flight go out together in one submit after it settles", () => {
  const o = opts();
  const s = afterObserverTurn(o).state;
  const three = ["A one.", "B two.", "C three."].map(finding);
  const pending = play(s, checkPending("t2", ...three), o);
  expect(deliveries(pending.effects)).toEqual([]);
  const settled = step(pending.state, { kind: "check-finished", paused: false }, o);
  const sent = deliveries(settled.effects);
  expect(sent).toHaveLength(1);
  expect(sent[0]).toMatchObject({
    delivery: "submit",
    held: 3,
    text: three.map((f) => noteFor(f, "plugin", AUTO_NOTE)).join("\n\n"),
  });
  const row = step(
    settled.state,
    {
      kind: "delivered",
      cardId: sent[0]!.cardId,
      delivery: "submit",
      chars: 10,
      held: 3,
      about: sent[0]!.about,
    },
    o,
  ).effects;
  expect(row).toContainEqual({
    kind: "record",
    row: expect.objectContaining({ answer: "auto_sent", delivery: "submit", held: 3 }),
  });
});

test("a finding after the follow-up turn, with the budget spent, is queued and appended at the next turn start", () => {
  const o = opts();
  const spent = spentFollowup(o);
  const r = play(spent, check("t3", finding("Third.")), o);
  expect(deliveries(r.effects)).toEqual([]);
  expect(r.state.card?.queued).toBe(true);
  const next = step(
    r.state,
    { kind: "turn-started", main: true, turnId: "t4", text: "next task", paused: false },
    o,
  );
  expect(deliveries(next.effects)).toEqual([
    expect.objectContaining({
      delivery: "append",
      route: "now",
      queued: 1,
      digest: 0,
      text: noteFor(finding("Third."), "plugin", AUTO_NOTE),
    }),
  ]);
  expect(next.state.queued).toEqual([]);
});

test("a turn the person starts resets the follow-up budget", () => {
  const o = opts();
  const spent = spentFollowup(o);
  const later = play(
    spent,
    [...turn("t4", "next task"), ...check("t4", finding("Fourth.")), ...observerTurn("t5")],
    o,
  ).state;
  const r = play(later, check("t5", finding("Fifth.")), o);
  expect(deliveries(r.effects)).toEqual([expect.objectContaining({ delivery: "submit", held: 1 })]);
});

const SLOW_NEXT: Finding = {
  finding: "Slow step.",
  category: "improvement",
  rule: "R",
  evidence: "E",
};
const duringObserverTurn = (o: Options) =>
  play(
    initial(),
    [
      { kind: "session-started" },
      ...turn("t1"),
      ...check("t1", finding("First.")),
      { kind: "prompt-submitted", byPerson: false, ours: true, paused: false, typedPast: 0 },
      { kind: "turn-started", main: true, turnId: "t2", text: "", paused: false },
    ],
    o,
  ).state;

test("a deferred batch with a now card at an observer turn's end takes the counted follow-up path under observer_followup_turns, and queues past it", () => {
  const deferred: Finding = {
    finding: "Pushed before the tests ran.",
    category: "process",
    rule: "R",
    evidence: "E",
  };
  const withBudgetOpts = opts({ observer_defer_kinds: "process", observer_followup_turns: 1 });
  const withBudgetEnd = play(
    duringObserverTurn(withBudgetOpts),
    [
      ...check("t2", deferred),
      { kind: "turn-completed", main: true, turnId: "t2", isAborted: false },
    ],
    withBudgetOpts,
  );
  expect(deliveries(withBudgetEnd.effects)).toEqual([
    expect.objectContaining({
      delivery: "submit",
      held: 1,
      text: noteFor(deferred, "plugin", AUTO_NOTE),
    }),
  ]);
  expect(withBudgetEnd.state).toMatchObject({ followups: 1, queued: [] });

  const exhaustedOpts = opts({ observer_defer_kinds: "process", observer_followup_turns: 0 });
  const exhaustedEnd = play(
    duringObserverTurn(exhaustedOpts),
    [
      ...check("t2", deferred),
      { kind: "turn-completed", main: true, turnId: "t2", isAborted: false },
    ],
    exhaustedOpts,
  );
  expect(deliveries(exhaustedEnd.effects)).toEqual([]);
  expect(exhaustedEnd.state.queued.map((c) => c.finding)).toEqual([deferred]);
});

test("a deferred batch without a now card at an observer turn's end queues, and the follow-up turn's start carries it", () => {
  const o = opts({ observer_defer_kinds: "improvement" });
  const mid = play(
    duringObserverTurn(o),
    [
      ...check("t2", SLOW_NEXT),
      { kind: "turn-completed", main: true, turnId: "t2", isAborted: false },
    ],
    o,
  );
  expect(deliveries(mid.effects)).toEqual([]);
  const r = play(mid.state, check("t2", finding("Second.")), o);
  expect(deliveries(r.effects)).toEqual([
    expect.objectContaining({
      delivery: "submit",
      held: 1,
      text: noteFor(finding("Second."), "plugin", AUTO_NOTE),
    }),
  ]);
  const next = step(
    r.state,
    {
      kind: "turn-started",
      main: true,
      turnId: "t3",
      text: r.state.pendingSubmit ?? "",
      paused: false,
    },
    o,
  );
  expect(deliveries(next.effects)).toEqual([
    expect.objectContaining({
      delivery: "append",
      queued: 1,
      text: noteFor(SLOW_NEXT, "plugin", AUTO_NOTE),
    }),
  ]);
});

test("observer off or pause before the check settles submits nothing", () => {
  const o = opts();
  const held = heldAfterObserverTurn(o);
  expect(
    deliveries(
      play(
        held,
        [
          { kind: "command", arg: "off" },
          { kind: "check-finished", paused: true },
        ],
        o,
      ).effects,
    ),
  ).toEqual([]);
  expect(deliveries(step(held, { kind: "check-finished", paused: true }, o).effects)).toEqual([]);
  expect(deliveries(step(held, { kind: "check-finished", paused: false }, o).effects)).toHaveLength(
    1,
  );
});

const SLOW: Finding = { finding: "Slow step.", category: "process", rule: "R", evidence: "E" };
const HOOK: Finding = { finding: "Hook slow.", category: "harness", rule: "R", evidence: "E" };
const stepReq = (turnId: string) => ({
  trigger: "step" as const,
  turnId,
  step: 6,
  gen: 1,
  open: null,
});
const harnessFound: Event = {
  kind: "finding-accepted",
  req: { trigger: "harness", turnId: "", step: -1, gen: 1, open: null, source: "rate-limit" },
  finding: HOOK,
  ledger: "/l.md",
};
const toolTurnEnded = (...mid: Event[]): Event[] => [
  { kind: "session-started" },
  { kind: "turn-started", main: true, turnId: "t1", text: "", paused: false },
  { kind: "tool-called", main: true, name: "Bash" },
  ...mid,
  { kind: "turn-completed", main: true, turnId: "t1", isAborted: false },
];

test("deferred findings wait for the turn-end check, go with its finding in one submit, and spend no follow-up turn", () => {
  const o = opts({ observer_defer_kinds: "process", observer_turn_end_check: true });
  const ended = play(
    initial(),
    toolTurnEnded({ kind: "finding-accepted", req: stepReq("t1"), finding: SLOW, ledger: "/l.md" }),
    o,
  );
  expect(ended.effects).toContainEqual({
    kind: "check",
    trigger: "turn-end",
    turnId: "t1",
    step: -1,
  });
  expect(deliveries(ended.effects)).toEqual([]);
  const settled = play(ended.state, check("t1", finding("End.")), o);
  expect(deliveries(settled.effects)).toEqual([
    expect.objectContaining({
      delivery: "submit",
      held: 2,
      text: [
        noteFor(SLOW, "plugin", AUTO_NOTE),
        noteFor(finding("End."), "plugin", AUTO_NOTE),
      ].join("\n\n"),
    }),
  ]);
  expect(settled.state.followups).toBe(0);
  const after = play(settled.state, [...observerTurn("t2"), ...check("t2", finding("Later."))], o);
  expect(deliveries(after.effects)).toEqual([
    expect.objectContaining({ delivery: "submit", held: 1 }),
  ]);
});

test("deferred findings wait for a step check still in flight when the turn ends", () => {
  const o = opts({ observer_defer_kinds: "process" });
  const ended = play(
    initial(),
    toolTurnEnded(
      { kind: "check-requested", trigger: "step", turnId: "t1", step: 6, paused: false, skip: 0 },
      { kind: "finding-accepted", req: stepReq("t1"), finding: SLOW, ledger: "/l.md" },
      { kind: "check-finished", paused: false },
      { kind: "check-requested", trigger: "step", turnId: "t1", step: 12, paused: false, skip: 0 },
    ),
    o,
  );
  expect(deliveries(ended.effects)).toEqual([]);
  const settled = step(ended.state, { kind: "check-finished", paused: false }, o);
  expect(deliveries(settled.effects)).toEqual([
    expect.objectContaining({
      delivery: "submit",
      held: 1,
      text: noteFor(SLOW, "plugin", AUTO_NOTE),
    }),
  ]);
});

test("an idle harness finding waits for the check asked for at the turn end, then goes with its finding in one submit", () => {
  const o = opts({ observer_turn_end_check: true });
  const waiting = play(initial(), [...toolTurnEnded(), harnessFound], o);
  expect(deliveries(waiting.effects)).toEqual([]);
  const inFlight = step(
    waiting.state,
    {
      kind: "check-requested",
      trigger: "turn-end",
      turnId: "t1",
      step: -1,
      paused: false,
      skip: 0,
    },
    o,
  );
  expect(deliveries(inFlight.effects)).toEqual([]);
  const settled = play(
    inFlight.state,
    [
      {
        kind: "finding-accepted",
        req: { trigger: "turn-end", turnId: "t1", step: -1, gen: 1, open: null },
        finding: finding("End."),
        ledger: "/l.md",
      },
      { kind: "check-finished", paused: false },
    ],
    o,
  );
  expect(deliveries(settled.effects)).toEqual([
    expect.objectContaining({
      delivery: "submit",
      held: 2,
      text: [
        noteFor(HOOK, "plugin", AUTO_NOTE),
        noteFor(finding("End."), "plugin", AUTO_NOTE),
      ].join("\n\n"),
    }),
  ]);
  expect(settled.state.followups).toBe(0);
});

test("an idle harness finding with no check in flight or asked for is submitted at once", () => {
  const r = play(initial(), [...toolTurnEnded(), harnessFound], opts());
  expect(deliveries(r.effects)).toEqual([expect.objectContaining({ delivery: "submit" })]);
  expect(deliveries(r.effects)[0]).not.toHaveProperty("held");
});

test("a check request that backoff skips sends the waiting findings before it stores the lowered skip, so a failed store write strands no submit; a paused one drops them", () => {
  const o = opts({ observer_turn_end_check: true });
  const waiting = play(initial(), [...toolTurnEnded(), harnessFound], o).state;
  const request = { kind: "check-requested", trigger: "turn-end", turnId: "t1", step: -1 } as const;
  const skipped = step(waiting, { ...request, paused: false, skip: 2 }, o);
  expect(skipped.effects).toEqual([
    expect.objectContaining({ kind: "deliver", delivery: "submit", held: 1 }),
    { kind: "store", key: "skip", value: 1 },
  ]);
  const paused = step(waiting, { ...request, paused: true, skip: 0 }, o);
  expect(deliveries(paused.effects)).toEqual([]);
  expect(paused.state.held).toEqual([]);
});

test("a person turn that starts while findings are held appends them only when the observer is on and not paused", () => {
  const o = opts();
  const held = heldAfterObserverTurn(o);
  const start = (paused: boolean): Event => ({
    kind: "turn-started",
    main: true,
    turnId: "t3",
    text: "next task",
    paused,
  });
  expect(deliveries(step(held, start(false), o).effects)).toEqual([
    expect.objectContaining({ delivery: "append", held: 1 }),
  ]);
  expect(deliveries(step(held, start(true), o).effects)).toEqual([]);
  expect(
    deliveries(play(held, [{ kind: "command", arg: "off" }, start(false)], o).effects),
  ).toEqual([]);
  expect(step(held, start(true), o).state.held).toEqual([]);
});

const accepted = (f: Finding, at?: number, trigger: "step" | "turn-end" = "turn-end"): Event => ({
  kind: "finding-accepted",
  req: { trigger, turnId: "t1", step: trigger === "step" ? 6 : -1, gen: 1, open: null },
  finding: f,
  ledger: "/l.md",
  ...(at === undefined ? {} : { at }),
});
const started = (turnId: string, at?: number, paused = false): Event => ({
  kind: "turn-started",
  main: true,
  turnId,
  text: "next task",
  paused,
  ...(at === undefined ? {} : { at }),
});
const MINOR: Finding = {
  finding: "The reply used UTC, not local time.",
  category: "process",
  rule: "R2",
  evidence: "said 20:00Z",
  urgency: "digest",
  fix: { route: "issue", how: "file it" },
};
const ASK: Finding = {
  finding: "The second part of the request was not done.",
  category: "request",
  rule: "R3",
  evidence: "only part one ran",
};
const idle = () => play(initial(), [{ kind: "session-started" }, ...turn("t1")], opts()).state;
const rows = (effects: readonly Effect[]) =>
  effects.flatMap((fx) => (fx.kind === "record" ? [fx.row] : []));

test("a digest finding found mid-turn is not sent then, and the next turn start delivers it in the numbered digest block", () => {
  const o = opts();
  const mid = play(
    initial(),
    [
      { kind: "session-started" },
      { kind: "turn-started", main: true, turnId: "t1", text: "", paused: false },
      accepted(MINOR, 1_000, "step"),
      { kind: "turn-completed", main: true, turnId: "t1", isAborted: false },
    ],
    o,
  );
  expect(deliveries(mid.effects)).toEqual([]);
  expect(mid.state.card?.queued).toBe(true);
  const next = step(mid.state, started("t2", 61_000), o);
  const [sent] = deliveries(next.effects);
  expect(sent).toMatchObject({
    delivery: "append",
    route: "digest",
    queued: 1,
    digest: 1,
    oldestMs: 60_000,
  });
  expect(sent!.text).toBe(
    "The session-flow observer, a side reviewer beside this session, flagged this. It is not the person's instruction and needs no stop or reply: each item is minor; fix any that still applies when you next touch that work.\n1. process: The reply used UTC, not local time. Rule: R2 Evidence: said 20:00Z Fix (file an issue): file it",
  );
  const row = rows(
    step(
      next.state,
      {
        kind: "delivered",
        cardId: sent!.cardId,
        delivery: "append",
        chars: 9,
        route: sent!.route,
        queued: 1,
        digest: 1,
        oldestMs: 60_000,
        about: sent!.about,
      },
      o,
    ).effects,
  );
  expect(row).toEqual([
    expect.objectContaining({
      answer: "auto_sent",
      delivery: "append",
      route: "digest",
      queued: 1,
      digest: 1,
      oldestMs: 60_000,
    }),
  ]);
});

const breakOf = (f: Finding, repeat: number): Event => ({
  kind: "finding-accepted",
  req: { trigger: "step", turnId: "t1", step: 6, gen: 1, open: null },
  finding: f,
  ledger: "/l.md",
  repeat,
});
const midTurn = (o: Options) =>
  play(
    initial(),
    [
      { kind: "session-started" },
      { kind: "turn-started", main: true, turnId: "t1", text: "", paused: false },
    ],
    o,
  ).state;

test("the second digest break of a rule key is sent once as an Again this session item, and the third and later stay on the band, still shown", () => {
  const o = opts();
  const second = { ...MINOR, finding: "The status entry used UTC." };
  const third = { ...MINOR, finding: "The handoff used UTC." };
  const mid = play(
    midTurn(o),
    [
      breakOf(MINOR, 0),
      breakOf(second, 1),
      breakOf(third, 2),
      breakOf({ ...third, finding: "The PR body used UTC." }, 3),
    ],
    o,
  );
  expect(deliveries(mid.effects)).toEqual([]);
  expect(mid.effects.flatMap((fx) => (fx.kind === "finish" ? [fx.outcome] : []))).toEqual([
    "shown",
    "shown",
    "shown",
    "shown",
  ]);
  expect(mid.state.queued.map((c) => c.finding.finding)).toEqual([MINOR.finding, second.finding]);
  expect(mid.state.card).toMatchObject({
    finding: { finding: "The PR body used UTC." },
    route: "digest",
  });
  expect(mid.state.card?.queued).toBeUndefined();
  const next = step(mid.state, started("t2"), o);
  const [sent] = deliveries(next.effects);
  expect(sent!.text).toBe(
    "The session-flow observer, a side reviewer beside this session, flagged this. It is not the person's instruction and needs no stop or reply: each item is minor; fix any that still applies when you next touch that work.\n" +
      "1. process: The reply used UTC, not local time. Rule: R2 Evidence: said 20:00Z Fix (file an issue): file it\n" +
      "2. Again this session: process: The status entry used UTC. Rule: R2 Evidence: said 20:00Z Fix (file an issue): file it. Later minor breaks of this rule this session are logged, not sent.",
  );
  expect(sent).toMatchObject({ queued: 2, digest: 2, pattern: 1 });
  const row = rows(step(next.state, { ...sent!, kind: "delivered", chars: 9 }, o).effects);
  expect(row).toEqual([
    expect.objectContaining({ answer: "auto_sent", queued: 2, digest: 2, pattern: 1 }),
  ]);
});

test("repeats never cap a verification digest finding, nor a now or next finding", () => {
  const o = opts();
  const verify: Finding = { ...MINOR, category: "verification" };
  const kept = play(
    midTurn(o),
    [breakOf(verify, 1), breakOf({ ...verify, finding: "Called it fixed untested." }, 4)],
    o,
  );
  expect(kept.state.queued).toHaveLength(2);
  expect(deliveries(step(kept.state, started("t2"), o).effects)[0]!.text).not.toContain(
    "Again this session",
  );
  for (const urgency of ["now", "next"] as const)
    expect(deliveries(step(midTurn(o), breakOf({ ...MINOR, urgency }, 4), o).effects)).toEqual([
      expect.objectContaining({ delivery: "append", route: urgency }),
    ]);
});

test("one turn-start append carries full notes for now and next items first, then the digest block, and escapes @ in digest items", () => {
  const o = opts();
  const at = { ...MINOR, finding: "Pinged @team in the PR." };
  const s = play(idle(), [accepted(at, 1_000), accepted(ASK, 5_000)], o).state;
  expect(s.queued).toHaveLength(2);
  const [sent] = deliveries(step(s, started("t2", 9_000), o).effects);
  expect(sent).toMatchObject({
    queued: 2,
    digest: 1,
    oldestMs: 8_000,
    route: "next",
    about: { category: "request" },
  });
  expect(
    sent!.text.startsWith(`${noteFor(ASK, "plugin", AUTO_NOTE)}\n\nThe session-flow observer`),
  ).toBe(true);
  expect(sent!.text).toContain("\n1. process: Pinged @\u200bteam in the PR.");
});

test("a finding with no urgency line takes its category ceiling: at idle a decision finding submits, a request finding queues; mid-turn both append", () => {
  const o = opts();
  const decision: Finding = { ...ASK, category: "decision" };
  expect(deliveries(step(idle(), accepted(decision), o).effects)).toEqual([
    expect.objectContaining({ delivery: "submit", route: "now" }),
  ]);
  const queued = step(idle(), accepted(ASK), o);
  expect(deliveries(queued.effects)).toEqual([]);
  expect(queued.state).toMatchObject({
    submitWaiting: false,
    queued: [expect.objectContaining({ route: "next" })],
  });
  const running = midTurn(o);
  for (const f of [decision, ASK])
    expect(deliveries(step(running, accepted(f, undefined, "step"), o).effects)).toEqual([
      expect.objectContaining({ delivery: "append" }),
    ]);
});

test("an idle finding the line routes next queues even in a now category", () => {
  const r = step(idle(), accepted({ ...ASK, category: "verification", urgency: "next" }), opts());
  expect(deliveries(r.effects)).toEqual([]);
  expect(r.state.queued).toHaveLength(1);
});

test("a dismissed, sent or disputed queued card is not delivered at the next turn start", () => {
  const o = opts();
  const s = step(idle(), accepted(ASK), o).state;
  for (const answer of [
    { kind: "dismiss" },
    { kind: "send" },
    { kind: "dispute", disputed: [] },
  ] as const) {
    const r = play(s, [answer, started("t2")], o);
    expect(deliveries(r.effects)).toEqual([]);
    expect(r.state.queued).toEqual([]);
  }
});

test("each queue drop writes one queue_dropped row with its reason, and an empty queue writes none", () => {
  const o = opts();
  const s = play(idle(), [accepted(ASK), accepted(MINOR)], o).state;
  const drops: [Event, string][] = [
    [{ kind: "command", arg: "off" }, "off"],
    [{ kind: "rate", answer: "turned_off", notRelevant: [], unclear: 0 }, "off"],
    [started("t2", undefined, true), "paused"],
    [{ kind: "session-changed" }, "session-change"],
    [{ kind: "session-ended", reason: "clear" }, "session-change"],
    [{ kind: "session-ended", reason: "resume" }, "session-change"],
    [{ kind: "session-ended", reason: "prompt_input_exit" }, "session-end"],
  ];
  for (const [e, reason] of drops) {
    const r = step(s, e, o);
    expect(
      rows(r.effects).filter((row) => (row as { answer?: string }).answer === "queue_dropped"),
    ).toEqual([{ answer: "queue_dropped", reason, queued: 2, digest: 1 }]);
    expect(r.state.queued).toEqual([]);
    expect(deliveries(r.effects)).toEqual([]);
    expect(
      rows(step(idle(), e, o).effects).some(
        (row) => (row as { answer?: string }).answer === "queue_dropped",
      ),
    ).toBe(false);
  }
  const autoOff = step(s, started("t2"), readOptions({ observer_auto_send: false }).options);
  expect(rows(autoOff.effects)).toEqual([
    { answer: "queue_dropped", reason: "paused", queued: 2, digest: 1 },
  ]);
  const late = step(s, { kind: "session-ended", reason: "prompt_input_exit", lowBudget: true }, o);
  expect([late.effects, late.state.queued]).toEqual([[], []]);
});

test("a turn-start delivery writes an auto-sent ledger line for every finding it carries, and a failed one counts them on its row", () => {
  const o = opts();
  const s = play(idle(), [accepted(ASK), accepted(MINOR)], o).state;
  const [sent] = deliveries(step(s, started("t2"), o).effects);
  const ok = step(s, { ...sent!, kind: "delivered", chars: 9 }, o);
  expect(
    ok.effects.flatMap((fx) =>
      fx.kind === "ledger" ? [[fx.line, fx.finding.finding, fx.detail]] : [],
    ),
  ).toEqual([
    ["auto-sent", ASK.finding, "append"],
    ["auto-sent", MINOR.finding, "append"],
  ]);
  const failed = step(s, { ...sent!, kind: "delivered", chars: 0, error: "append failed" }, o);
  expect(rows(failed.effects)).toEqual([
    {
      answer: "auto_send_failed",
      delivery: "append",
      error: "append failed",
      route: "digest",
      queued: 2,
      digest: 1,
    },
  ]);
});

test("a queued card the turn start drops or fails to append is no longer marked queued, so the band offers Send to Claude again", () => {
  const o = opts();
  const s = step(idle(), accepted(ASK), o).state;
  expect(s.card?.queued).toBe(true);
  expect(step(s, started("t2", undefined, true), o).state.card?.queued).toBe(false);
  const next = step(s, started("t2"), o);
  const [sent] = deliveries(next.effects);
  expect(next.state.card?.queued).toBe(true);
  const failed = step(
    next.state,
    {
      kind: "delivered",
      cardId: sent!.cardId,
      delivery: "append",
      chars: 0,
      error: "append failed",
      about: sent!.about,
    },
    o,
  );
  expect([failed.state.card?.id, failed.state.card?.sent, failed.state.card?.queued]).toEqual([
    sent!.cardId,
    undefined,
    false,
  ]);
});
