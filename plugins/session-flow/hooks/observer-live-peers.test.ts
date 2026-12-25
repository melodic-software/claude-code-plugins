import { type Engine, expect } from "claude-code/testing";

import {
  bash,
  endSession,
  ledgerFiles,
  ledgerOf,
  observerCommand,
  PEER,
  PROJECT,
  peerRecord,
  SHARED,
  SID,
  settle,
  start,
  test,
  type World,
  world,
} from "./observer-live-test-helpers.js";
import { collisions, type Peer, peerKey } from "./observer-peers.js";

const COLLIDE = { options: { observer_collision_check: true, observer_step_check: false } };
const write = ($: Engine, path: string) =>
  $.tool.call({ tool: "Write", file_path: path, content: "x" }).then(settle);
const collisionFindings = (w: World) =>
  ledgerFiles(w).flatMap((f) => w.files[f]!.match(/Another live session \(sess-\d\b/g) ?? []);

test(
  "two sessions writing the same file over one store each get one finding naming the other, at no model or process cost",
  COLLIDE,
  async ($, on) => {
    const w = world(on);
    peerRecord(w);
    await start($);
    const runs = w.runs.length;
    await write($, SHARED);
    expect(collisionFindings(w)).toEqual(["Another live session (sess-2"]);
    const ledger = w.files[ledgerOf(w)]!;
    expect(ledger).toContain("/wt-2");
    expect(ledger).toContain("$.session.send({ to: { sessionId: 'sess-2' }, text })");
    expect(w.forks).toEqual([]);
    expect(w.runs.length).toBe(runs);
    expect(w.submits).toEqual([]);
    expect(w.appends).toEqual([]);
    const mine = w.store[peerKey(SID)] as { files: string[]; cwd: string };
    expect(mine.files).toEqual([SHARED]);
    const forPeer = collisions(
      w.store[peerKey(PEER)] as Peer,
      Object.entries(w.store).map(([key, value]) => ({ key, value })),
      w.clock.now(),
      [],
    );
    expect(forPeer.findings.map((f) => f.finding)).toEqual([
      expect.stringContaining(`(${SID}, in ${PROJECT})`),
    ]);
  },
);

test("the same peer and file is reported once per session", COLLIDE, async ($, on) => {
  const w = world(on);
  peerRecord(w);
  await start($);
  await write($, SHARED);
  await write($, SHARED);
  await bash($).then(settle);
  expect(collisionFindings(w).length).toBe(1);
});

test(
  "a collision first met while paused is reported after /observer on",
  COLLIDE,
  async ($, on) => {
    const w = world(on);
    peerRecord(w);
    await start($);
    await observerCommand($, "off");
    await write($, SHARED);
    expect(collisionFindings(w)).toEqual([]);
    await observerCommand($, "on");
    await write($, SHARED);
    expect(collisionFindings(w)).toEqual(["Another live session (sess-2"]);
  },
);

test("sessions writing disjoint files get no finding", COLLIDE, async ($, on) => {
  const w = world(on);
  peerRecord(w, `${PROJECT}/src/other.ts`);
  await start($);
  await write($, SHARED);
  expect(collisionFindings(w)).toEqual([]);
  expect(w.store[peerKey(SID)]).toMatchObject({ files: [SHARED] });
});

test(
  "session end deletes its own record, and a stale peer record is pruned",
  COLLIDE,
  async ($, on) => {
    const w = world(on);
    peerRecord(w);
    (w.store[peerKey(PEER)] as { updatedAt: number }).updatedAt = 0;
    await start($);
    await write($, SHARED);
    expect(collisionFindings(w)).toEqual([]);
    expect(peerKey(PEER) in w.store).toBe(false);
    await endSession($, "prompt_input_exit");
    expect(peerKey(SID) in w.store).toBe(false);
  },
);

test(
  "a /clear session end deletes the old peer record and the session re-joins the roster under its new id",
  COLLIDE,
  async ($, on) => {
    const w = world(on);
    await start($);
    await write($, SHARED);
    await endSession($, "clear");
    expect(peerKey(SID) in w.store).toBe(false);
    w.sid = "sess-3";
    await write($, SHARED);
    expect(w.store[peerKey("sess-3")]).toMatchObject({ files: [SHARED] });
  },
);

test(
  "a tool call after a /clear end that still reads the old session id writes no peer record under that id",
  COLLIDE,
  async ($, on) => {
    const w = world(on);
    await start($);
    await write($, SHARED);
    await endSession($, "clear");
    await write($, SHARED);
    expect(peerKey(SID) in w.store).toBe(false);
    w.sid = "sess-3";
    await write($, SHARED);
    expect(w.store[peerKey("sess-3")]).toMatchObject({ files: [SHARED] });
  },
);

test("with the collision check off nothing is written to peer keys and no finding appears", async ($, on) => {
  const w = world(on);
  peerRecord(w);
  await start($);
  await write($, SHARED);
  expect(Object.keys(w.store).filter((k) => k.startsWith("peer:"))).toEqual([peerKey(PEER)]);
  expect(collisionFindings(w)).toEqual([]);
});
