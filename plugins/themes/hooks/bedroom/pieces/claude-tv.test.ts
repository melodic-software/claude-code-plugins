import type { EngineInterface, On } from "claude-code";
import { type Engine, expect, test } from "claude-code/testing";

import { snapshotPath } from "../../context-zone-reader.js";
import { ctxOf } from "../core/context.js";
import { EVENING, fixturePath, QUIET, type Room, startRoom } from "../core/testing.js";
import { engineStart, HOLD_MS, hooks, piece } from "./claude-tv.js";
import { BUILT } from "./index.js";

const workOf = (world: number) => Math.floor(world / 40) % 2;
const zoneIn = (world: number) => Math.floor(world / 80);

async function watch(
  room: Room,
  ms: number,
  changes: { at: number; world: number }[],
): Promise<void> {
  for (let gone = 0; gone <= ms; gone += 100) {
    if (gone > 0) await room.clock.advance(100);
    const world = (await room.values())?.world;
    if (world !== undefined && world !== changes.at(-1)?.world)
      changes.push({ at: room.clock.now(), world });
  }
}

const HOME = "/srv/tester";
const SID = "session-1";
const iso = (ms: number) => new Date(ms).toISOString().replace(/\.\d{3}Z$/, "Z");
const snapshotText = (word: string, until: number) =>
  JSON.stringify({ session_id: SID, valid_until: iso(until), zone: word, context_window: {} });
const measure = ($: Engine) =>
  $.session.measure({
    context: { window: 100, tokens: 99, percent: 99 },
    rateLimits: [],
    changed: ["context"],
  });

type Snapshot = { word: string; until: number } | undefined;

function publish(on: On): { set: (snap: Snapshot) => void } {
  let snap: Snapshot;
  const path = snapshotPath(HOME, SID);
  on("session.id", () => ({ value: SID }));
  on("env.get", (_, e) => ({ value: e.name === "HOME" ? HOME : undefined }));
  on("fs.read", (_, e) => {
    if (fixturePath(e.path) !== path || snap === undefined) return { deny: `ENOENT: ${e.path}` };
    return { value: snapshotText(snap.word, snap.until) };
  });
  return { set: (next) => (snap = next) };
}

const SIGNAL_OPTS = { options: { ...QUIET, signal: true } };
const SIGNAL_LONG_OPTS = { timeoutMs: 60000, options: { ...QUIET, signal: true } };
const SIGNAL_MID_OPTS = { timeoutMs: 30000, options: { ...QUIET, signal: true } };

if (BUILT.includes("claude-tv")) {
  test("the zone at load is the published word's rank", SIGNAL_OPTS, async ($, on) => {
    const zone = publish(on);
    zone.set({ word: "heavy", until: EVENING + 3_600_000 });
    const room = await startRoom($, on);
    expect(zoneIn((await room.values())?.world ?? -1)).toBe(2);
    await room.unmount();
  });

  test("a measure before the room starts is passed on, and the start reads the word published by then", async () => {
    const handlers = new Map<
      string,
      ($: EngineInterface, e: unknown, next: (e: unknown) => unknown) => unknown
    >();
    hooks(((name: string, fn: never) => void handlers.set(name, fn)) as never);
    let word = "heavy";
    const $ = {
      session: { id: async () => SID },
      clock: { now: async () => EVENING },
      env: { get: async (name: string) => (name === "HOME" ? HOME : undefined) },
      fs: {
        read: async (path: string) => {
          if (fixturePath(path) !== snapshotPath(HOME, SID)) throw new Error(`ENOENT: ${path}`);
          return snapshotText(word, EVENING + 3_600_000);
        },
      },
    } as unknown as EngineInterface;
    const measured = { changed: ["context"] };
    expect(handlers.get("session.measure")!($, measured, (e) => e)).toBe(measured);
    word = "moderate";
    const ctx = ctxOf($);
    await engineStart($, ctx);
    expect(piece.fields?.(ctx).zone).toBe(1);
  });

  test("with no snapshot at load the zone is 0", SIGNAL_OPTS, async ($, on) => {
    publish(on);
    const room = await startRoom($, on);
    expect(zoneIn((await room.values())?.world ?? -1)).toBe(0);
    await room.unmount();
  });

  test(
    "the main turn sets work, a subagent turn does not, work holds 4 s, zone follows the published word, world goes at most once in 6 s, signal off sends 0",
    SIGNAL_LONG_OPTS,
    async ($, on) => {
      on("turn.start", (_, e) => ({ turnId: e.turnId }));
      on("turn.complete", (_, e) => ({ text: e.answer }));
      on("session.measure", (_, e) => ({ changed: e.changed }));
      on("session.stop", (_, e) => ({ isTurnRunning: e.isTurnRunning }));
      const published = publish(on);
      const room = await startRoom($, on);
      const start = (turnId: string, agentId?: string) =>
        $.turn.start({ text: "", turnId, ...(agentId === undefined ? {} : { agentId }) });
      const complete = (turnId: string, agentId?: string) =>
        $.turn.complete({
          answer: "",
          durationMs: 1000,
          isAborted: false,
          turnId,
          reason: "answer",
          ...(agentId === undefined ? {} : { agentId }),
        });
      const now = async (): Promise<number> => (await room.values())?.world ?? -1;
      const changes: { at: number; world: number }[] = [];
      await watch(room, 7000, changes);
      expect(workOf(await now())).toBe(0);

      await start("s1", "a1");
      await watch(room, 7000, changes);
      await complete("s1", "a1");
      expect(workOf(await now())).toBe(0);
      const quiet = changes.length;

      await start("m1");
      await watch(room, 1000, changes);
      expect(changes.length).toBe(quiet + 1);
      expect(workOf(changes.at(-1)!.world)).toBe(1);
      await complete("m1");
      await watch(room, 1000, changes);
      await start("m2");
      await watch(room, 2000, changes);
      await complete("m2");
      const ended = room.clock.now();
      await watch(room, HOLD_MS - 300, changes);
      expect(changes.length).toBe(quiet + 1);
      await watch(room, 700, changes);
      expect(changes.length).toBe(quiet + 2);
      expect(workOf(changes.at(-1)!.world)).toBe(0);
      expect(changes.at(-1)!.at - ended).toBeGreaterThanOrEqual(HOLD_MS);
      expect(changes.at(-1)!.at - ended).toBeLessThanOrEqual(HOLD_MS + 300);

      await watch(room, 7000, changes);
      await start("m3");
      await watch(room, 300, changes);
      const sent = changes.at(-1)!;
      expect(workOf(sent.world)).toBe(1);
      await watch(room, 200, changes);
      await complete("m3");
      await watch(room, 8000, changes);
      expect(workOf(changes.at(-1)!.world)).toBe(0);
      expect(changes.at(-1)!.at - sent.at).toBeGreaterThanOrEqual(6000);
      expect(changes.at(-1)!.at - sent.at).toBeLessThanOrEqual(6400);

      const later = () => room.clock.now() + 600_000;
      const steps: [Snapshot, number][] = [
        [{ word: "light", until: later() }, 0],
        [{ word: "moderate", until: later() }, 1],
        [{ word: "heavy", until: later() }, 2],
        [{ word: "heavy", until: room.clock.now() - 1000 }, 0],
        [{ word: "dumb", until: later() }, 2],
        [undefined, 0],
        [{ word: "acceptable", until: later() }, 1],
        [{ word: "smart", until: later() }, 0],
        [{ word: "heavy", until: later() }, 2],
      ];
      for (const [snap, zone] of steps) {
        published.set(snap);
        await measure($);
        await watch(room, 7000, changes);
        expect(zoneIn(await now()), JSON.stringify(snap ?? "no snapshot")).toBe(zone);
      }

      await start("m4");
      await watch(room, 7000, changes);
      expect([workOf(await now()), zoneIn(await now())]).toEqual([1, 2]);
      expect(await room.run("signal off")).toMatch(/no longer reacts/);
      await watch(room, 7000, changes);
      expect([workOf(await now()), zoneIn(await now())]).toEqual([0, 0]);
      expect(await room.run("signal on")).toMatch(/^the television reacts/);
      await watch(room, 7000, changes);
      expect([workOf(await now()), zoneIn(await now())]).toEqual([1, 2]);
      await $.session.stop({ isTurnRunning: true });
      await watch(room, 7000, changes);
      expect([workOf(await now()), zoneIn(await now())]).toEqual([0, 2]);
      await complete("m4");

      for (let i = 1; i < changes.length; i++)
        expect(changes[i]!.at - changes[i - 1]!.at, `change ${i}`).toBeGreaterThanOrEqual(6000);
      await room.unmount();
    },
  );

  test(
    "a context read that finishes after a newer one does not set the zone",
    SIGNAL_MID_OPTS,
    async ($, on) => {
      on("session.measure", (_, e) => ({ changed: e.changed }));
      const path = snapshotPath(HOME, SID);
      const snapshot = (word: string) => snapshotText(word, EVENING + 3_600_000);
      let held: { word: string; release?: () => void } | undefined;
      on("session.id", () => ({ value: SID }));
      on("env.get", (_, e) => ({ value: e.name === "HOME" ? HOME : undefined }));
      on("fs.read", async (_, e) => {
        if (fixturePath(e.path) !== path) return { deny: `ENOENT: ${e.path}` };
        const hold = held;
        if (hold === undefined || hold.release !== undefined)
          return { value: snapshot("moderate") };
        await new Promise<void>((resolve) => (hold.release = resolve));
        return { value: snapshot(hold.word) };
      });
      const room = await startRoom($, on);
      const changes: { at: number; world: number }[] = [];

      held = { word: "heavy" };
      await measure($);
      for (let i = 0; i < 50 && held.release === undefined; i++) await room.clock.advance(10);
      expect(held.release).toBeDefined();
      await measure($);
      await watch(room, 7000, changes);
      expect(zoneIn((await room.values())?.world ?? -1)).toBe(1);
      held.release?.();
      await watch(room, 7000, changes);
      expect(zoneIn((await room.values())?.world ?? -1)).toBe(1);
      await room.unmount();
    },
  );
}
