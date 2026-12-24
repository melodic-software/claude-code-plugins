#!/usr/bin/env node
"use strict";
const { loadPlaywright, suite, recorder, until, joinAs } = require("./browser_harness");

const HIDDEN_FOR = 180;
const OFFLINE_AFTER = 90;
const text = (id, t) => ({
  id,
  text: t,
  alternatives: [],
  dependsOn: [],
  purpose: "decide",
  format: { kind: "text" },
});

function hideable() {
  let hidden = false;
  Object.defineProperty(Document.prototype, "visibilityState", {
    configurable: true,
    get: () => (hidden ? "hidden" : "visible"),
  });
  Object.defineProperty(Document.prototype, "hidden", { configurable: true, get: () => hidden });
  const realTimeout = window.setTimeout.bind(window),
    realInterval = window.setInterval.bind(window);
  const queued = new Map();
  let n = 0;
  const gate = (key, fn) => (hidden ? queued.set(key, fn) : fn());
  const flush = () => {
    const run = [...queued.values()];
    queued.clear();
    for (const f of run) {
      try {
        f();
      } catch (e) {
        console.error(e);
      }
    }
  };
  window.setTimeout = (fn, ms, ...a) => {
    const key = "t" + ++n;
    return realTimeout(() => gate(key, () => fn(...a)), ms);
  };
  window.setInterval = (fn, ms, ...a) => {
    const key = "i" + ++n;
    return realInterval(() => gate(key, () => fn(...a)), ms);
  };
  realInterval(() => {
    if (hidden) flush();
  }, 60000);
  window.__setHidden = (h) => {
    hidden = h;
    if (!h) flush();
    document.dispatchEvent(new Event("visibilitychange"));
  };
}

function hideOnly() {
  let hidden = false;
  Object.defineProperty(Document.prototype, "visibilityState", {
    configurable: true,
    get: () => (hidden ? "hidden" : "visible"),
  });
  Object.defineProperty(Document.prototype, "hidden", { configurable: true, get: () => hidden });
  window.__setHidden = (h) => {
    hidden = h;
    document.dispatchEvent(new Event("visibilitychange"));
  };
}

async function main() {
  const pw = loadPlaywright();
  if (!pw) {
    console.log("SKIP: ui_presence.js needs playwright-core (npm ci, or playwright-cli on PATH)");
    return 0;
  }
  let browser;
  try {
    browser = await pw.chromium.launch();
  } catch (e) {
    console.log(`SKIP: no Chromium to launch (${String(e.message).split("\n")[0]})`);
    return 0;
  }
  const s = suite("ui_presence"),
    { ok } = s,
    rec = recorder(browser);
  try {
    const A = await s.start("presence");
    s.apply(A.dir, [
      {
        op: "open-round",
        questions: [
          text("Q1", "Where should the order summary sit?"),
          text("Q2", "Which default payment method?"),
          text("Q3", "What worries you?"),
        ],
      },
    ]);
    const owner = await rec.open(A.ownerUrl);
    await owner.locator(".vf-seg .vf-seg-btn", { hasText: "Host" }).click();

    const hid = await rec.open(A.localUrl, { init: { fn: hideable } });
    const hidPid = await joinAs(hid, "Hana");
    const gone = await rec.open(A.localUrl);
    const gonePid = await joinAs(gone, "Bo");
    const snooze = await rec.open(A.localUrl);
    const snoozePid = await joinAs(snooze, "Cai");
    const busy = await rec.open(A.localUrl);
    const busyPid = await joinAs(busy, "Dee");
    const tabA = await rec.open(A.localUrl, { init: { fn: hideOnly } });
    const twoPid = await joinAs(tabA, "Tess");
    const tabB = await rec.openIn(tabA.context(), A.localUrl);
    ok(
      "a second tab of the same browser is the same person",
      await until(tabB, (p) => window.Core.snapshot()?.me?.pid === p, twoPid),
    );
    const twoTabs429 = [];
    for (const p of [tabA, tabB])
      p.on("response", (r) => {
        if (r.status() === 429) twoTabs429.push(new URL(r.url()).pathname);
      });
    const view = () =>
      owner.evaluate(() =>
        Object.fromEntries(
          window.Core.state.presence.map((p) => [p.cid, p.away ? "away" : "active"]),
        ),
      );
    const shownAs = (pid) =>
      owner.evaluate(
        (p) => document.querySelector(`.vf-hperson:has([data-pid="${p}"])`)?.dataset.presence || "",
        pid,
      );
    ok(
      "everyone shows Active on the owner's page",
      await until(
        owner,
        (ps) => ps.every((p) => window.Core.state.presence.some((x) => x.cid === p && !x.away)),
        [hidPid, gonePid, snoozePid, busyPid, twoPid],
        10000,
      ),
    );

    await hid.waitForResponse((r) => new URL(r.url()).pathname === "/api/heartbeat");
    const t0 = Date.now(),
      samples = [],
      hiddenBeats = [];
    hid.on("request", (r) => {
      if (new URL(r.url()).pathname === "/api/heartbeat")
        hiddenBeats.push((Date.now() - t0) / 1000);
    });
    await hid.evaluate(() => {
      window.dispatchEvent(new Event("focus"));
      window.__setHidden(true);
    });
    const watch = (async () => {
      for (let k = 1; (Date.now() - t0) / 1000 < HIDDEN_FOR; k++) {
        const v = await view();
        samples.push({
          t: (Date.now() - t0) / 1000,
          hid: v[hidPid] || "absent",
          gone: v[gonePid] || "absent",
          row: await shownAs(hidPid),
          goneRow: await shownAs(gonePid),
        });
        await owner.waitForTimeout(Math.max(0, t0 + k * 1000 - Date.now()));
      }
    })();
    await gone.context().close();

    const meanwhile = (async () => {
      await snooze.locator(`.vf-people .vf-person[data-pid="${snoozePid}"]`).click();
      await snooze.locator(".vf-away-btn").click();
      ok(
        "Away by hand shows on the owner's page",
        await until(
          owner,
          (p) => Object.is(window.Core.state.presence.find((x) => x.cid === p)?.away, true),
          snoozePid,
          10000,
        ),
      );
      ok(
        "  and in the owner's people list",
        await until(
          owner,
          (p) =>
            document.querySelector(`.vf-hperson:has([data-pid="${p}"])`)?.dataset.presence ===
            "away",
          snoozePid,
          10000,
        ),
      );
      ok(
        "  and the snoozed person's own menu says so",
        await until(
          snooze,
          () => document.querySelector(".vf-away-btn")?.getAttribute("aria-pressed") === "true",
        ),
      );
      await snooze.keyboard.press("Escape");
      ok(
        "the next key press ends Away by hand",
        await until(
          owner,
          (p) => Object.is(window.Core.state.presence.find((x) => x.cid === p)?.away, false),
          snoozePid,
          10000,
        ),
      );

      for (let i = 0; i < 6; i++) {
        for (const label of ["Where should", "Which default", "What worries"]) {
          await busy.locator(".vf-q", { hasText: label }).first().click();
          await busy.locator("#vf-answer").pressSequentially("ok", { delay: 30 });
        }
      }
      await busy.locator("#vf-answer").fill("Below the total.");
      await busy.press("#vf-answer", "Control+Enter");
      for (const label of ["Where should", "Which default", "Where should"])
        await busy.locator(".vf-q", { hasText: label }).first().click();
      ok(
        "the busy guest's answer lands",
        await until(
          owner,
          (p) =>
            (window.Core.snapshot().cards.Q3 || []).some(
              (c) => c.ref === "p:" + p && c.text === "Below the total.",
            ),
          busyPid,
        ),
      );
      const eve = await rec.open(A.localUrl);
      await joinAs(eve, "Eve");
      const secret = await eve.evaluate(() => localStorage.getItem("secret"));
      await eve.context().close();
      const eve2 = await rec.open(`${A.localUrl}#me=${secret}`);
      ok(
        "a personal link signs the person in on another device",
        await until(eve2, () => window.Core.me.name === "Eve" && !!window.Core.snapshot()?.me),
      );
      for (const label of ["Which default", "Where should"]) {
        await eve2.locator(".vf-q", { hasText: label }).first().click();
        await eve2.locator("#vf-answer").pressSequentially("hi", { delay: 30 });
      }
      await eve2.waitForTimeout(3000);
    })();

    const twoTabs = (async () => {
      await tabB.evaluate(() => window.__setHidden(true));
      const seen = [],
        start = Date.now();
      for (let i = 0; Date.now() - start < 30000; i++) {
        if (i % 4 === 0) {
          await tabA
            .locator(".vf-q", {
              hasText: ["Where should", "Which default", "What worries"][(i / 4) % 3],
            })
            .first()
            .click();
          await tabA.locator("#vf-answer").pressSequentially("ok", { delay: 30 });
        }
        seen.push(
          await owner.evaluate((p) => {
            const x = window.Core.state.presence.find((y) => y.cid === p);
            return x ? (x.away ? "away" : "active") : "absent";
          }, twoPid),
        );
        await owner.waitForTimeout(Math.max(0, start + (i + 1) * 500 - Date.now()));
      }
      const flips = seen.slice(1).filter((x, j) => x !== seen[j]).length;
      ok(
        "two tabs, one hidden, the other in use for 30 s: the owner sees the person Active throughout, no flip",
        seen.length >= 40 && flips === 0 && seen.every((x) => x === "active"),
        `${flips} flips: ${seen.join(" ")}`,
      );
      ok(
        "  and neither tab was answered 429",
        twoTabs429.length === 0,
        `${twoTabs429.length}: ${twoTabs429.slice(0, 5).join(", ")}`,
      );
      await tabA.context().close();
    })();
    await Promise.all([watch, meanwhile, twoTabs]);

    const firstAway = samples.find((x) => x.hid === "away")?.t ?? Infinity;
    ok(
      "the hidden tab shows Away within seconds of hiding",
      firstAway <= 5,
      `first Away at ${firstAway}s`,
    );
    const after = samples.filter((x) => x.t > firstAway);
    ok(
      `the hidden tab stays present and Away for ${HIDDEN_FOR} s: it never drops out and back`,
      samples.length > 150 &&
        samples.every((x) => x.hid !== "absent") &&
        after.every((x) => x.hid === "away"),
      JSON.stringify(samples.filter((x) => x.hid !== "away").slice(0, 5)),
    );
    ok(
      "  and the people list shows it Away, never offline",
      after.every((x) => x.row === "away"),
      JSON.stringify(after.filter((x) => x.row !== "away").slice(0, 3)),
    );
    const gaps = hiddenBeats.slice(1).map((t, i) => t - hiddenBeats[i]);
    ok(
      "  while hidden the page beat at each one-minute wake",
      hiddenBeats.length >= 3 && gaps.every((g) => g <= 75),
      `beats at ${hiddenBeats.map((t) => t.toFixed(0)).join(", ")} s`,
    );
    const lastSeen = Math.max(0, ...samples.filter((x) => x.gone !== "absent").map((x) => x.t));
    const offAt = samples.find((x) => x.t > lastSeen)?.t ?? Infinity;
    ok(
      `the closed tab goes offline about ${OFFLINE_AFTER} s after it closed`,
      offAt >= OFFLINE_AFTER - 5 &&
        offAt <= OFFLINE_AFTER + 10 &&
        samples.filter((x) => x.t > offAt).every((x) => x.gone === "absent"),
      `offline at ${offAt}s`,
    );
    const offRows = samples.filter((x) => x.t > offAt + 2);
    ok(
      "  and the people list shows it offline",
      offRows.length >= 30 && offRows.every((x) => x.goneRow === "offline"),
      `${offRows.length} samples after going offline; ${JSON.stringify(offRows.filter((x) => x.goneRow !== "offline").slice(0, 3))}`,
    );

    await hid.evaluate(() => window.__setHidden(false));
    ok(
      "shown again, the tab is Active",
      await until(
        owner,
        (p) => Object.is(window.Core.state.presence.find((x) => x.cid === p)?.away, false),
        hidPid,
        10000,
      ),
    );

    ok(
      "no request was answered 429 (slow down)",
      rec.too.length === 0,
      rec.too.slice(0, 5).join(", "),
    );
    const csp = await rec.cspViolations();
    ok("no page broke the server's CSP", csp.length === 0, csp.slice(0, 3).join(" | "));
    ok(
      "no page error or console error",
      rec.errors.length === 0,
      rec.errors.slice(0, 3).join(" | "),
    );
  } catch (e) {
    s.results.push(`ERROR ${e?.stack || e}`);
  } finally {
    await browser.close().catch(() => {});
  }
  return s.finish();
}

main().then(
  (code) => process.exit(code),
  (e) => {
    console.error(e);
    process.exit(1);
  },
);
