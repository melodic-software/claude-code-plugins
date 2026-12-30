#!/usr/bin/env node
"use strict";
const { launchBrowser, suite, recorder, until, joinAs } = require("./browser_harness");

const NAME = "Quillon Fernsby";
const CHAT = "chat-line-telemetry-never-holds";
const COMMENT = "comment-telemetry-never-holds";
const TYPED = "typed-words-telemetry-never-holds";
const THROWN = "injected-telemetry-error";
const PHONE = { viewport: { width: 320, height: 640 }, hasTouch: true, isMobile: true };

async function watch(page) {
  const out = { bodies: [], foreign: [] };
  await page.context().route("**/*", (r) => {
    const u = new URL(r.request().url());
    if (u.hostname !== "127.0.0.1" && u.hostname !== "localhost") {
      out.foreign.push(u.href);
      return r.abort();
    }
    return r.fallback();
  });
  page.on("request", (r) => {
    if (new URL(r.url()).pathname === "/api/client-log") out.bodies.push(r.postData() || "");
  });
  return out;
}
const setVisibility = (page, state) =>
  page.evaluate((st) => {
    Object.defineProperty(document, "visibilityState", { configurable: true, get: () => st });
    Object.defineProperty(document, "hidden", { configurable: true, get: () => st === "hidden" });
    document.dispatchEvent(new Event("visibilitychange", { bubbles: true }));
  }, state);
const parsed = (bodies) =>
  bodies.map((b) => {
    try {
      return JSON.parse(b);
    } catch {
      return {};
    }
  });
const tokens = (m) =>
  Object.fromEntries(
    (m || "").split(" ").map((t) => [t.slice(0, t.indexOf("=")), t.slice(t.indexOf("=") + 1)]),
  );
const summaries = async (page, out, n) => {
  let got = [];
  for (let i = 0; i < 40 && got.length < n; i++) {
    got = parsed(out.bodies).filter((b) => b.kind === "summary");
    if (got.length < n) await page.waitForTimeout(100);
  }
  return got;
};

async function main() {
  const chromium = await launchBrowser("ui_telemetry.js");
  if (!chromium) return 0;
  const s = suite("ui_telemetry");
  const { ok } = s;
  const rec = recorder(chromium);
  try {
    const A = await s.start("telemetry");
    const choice = (id) => ({
      id,
      text: `Which option for ${id}?`,
      alternatives: [],
      dependsOn: [],
      purpose: "decide",
      format: {
        kind: "choice",
        options: [
          { id: "opt-1", label: "Card" },
          { id: "opt-2", label: "Saved method" },
        ],
      },
    });
    s.apply(A.dir, [{ op: "open-round", questions: [choice("Q1"), choice("Q2")] }]);
    const owner = await rec.open(A.ownerUrl);
    await until(owner, () => window.Core.snapshot()?.me?.role === "owner");
    await owner.evaluate(() => window.Core.lock("Q1", "opt-1"));

    const guest = await rec.open(A.localUrl);
    const w = await watch(guest);
    await guest.reload();
    await guest.waitForSelector("dialog.core-name[open]");
    const dlg = await guest.evaluate(() => {
      const d = document.querySelector("dialog.core-name");
      return {
        notice: /records errors|What this page records|Record problems/.test(d.textContent),
        controls: d.querySelectorAll("a:not(.core-host-code), input[type=checkbox], [role=switch]")
          .length,
      };
    });
    ok(
      "the join dialog carries no recording notice, link or switch beyond the host's sign-in link",
      !dlg.notice && dlg.controls === 0,
      JSON.stringify(dlg),
    );
    const pid = await joinAs(guest, NAME);

    ok(
      "the vendored web-vitals loads from this origin",
      await until(guest, () => !!window.webVitals?.onINP),
    );
    await guest.evaluate((t) => {
      for (let i = 0; i < 3; i++)
        setTimeout(() => {
          throw new Error(t);
        }, 10 * i);
    }, THROWN);
    const refused = await guest.evaluate(
      (c) =>
        window.Core.pick("Q1", "opt-2", c).then(
          () => 200,
          (e) => e.status,
        ),
      COMMENT,
    );
    ok("a pick on the locked question is refused 409", refused === 409, refused);
    await guest.evaluate((c) => window.Core.pick("Q2", "opt-2", c), COMMENT);
    await guest.evaluate((t) => window.Core.chat(t), CHAT);
    await guest.locator(".vf-propose").click();
    await guest.locator("#vf-prop-ta").fill(TYPED);
    await guest.keyboard.press("Escape");
    await guest.locator(".vf-keysbtn").click();
    await guest.keyboard.press("Escape");
    await guest.evaluate(() => {
      for (const [cls, tag, live, top] of [
        ["vf-telemetry-rage", "RAGE", true, 0],
        ["vf-telemetry-dead", "DEAD", false, 60],
        ["vf-telemetry-dead-poll", "POLL", false, 120],
      ]) {
        const b = document.createElement("button");
        b.style.cssText = `position:fixed;inset-inline-start:0;inset-block-start:${top}px;z-index:2147483647`;
        b.type = "button";
        b.className = `vf-btn vf-btn-sm ${cls}`;
        b.id = `${tag}-secret-id`;
        b.title = `${tag}-SECRET-TITLE`;
        b.textContent = `${tag}-SECRET-TEXT`;
        b.setAttribute("aria-label", `${tag}-SECRET-LABEL`);
        if (live)
          b.onclick = () => {
            b.dataset.n = String(Number(b.dataset.n || 0) + 1);
          };
        document.body.append(b);
      }
      for (let i = 0; i < 3; i++) {
        const b = document.createElement("button");
        b.style.cssText = `position:fixed;inset-inline-start:${200 + 60 * i}px;inset-block-start:0;z-index:2147483647`;
        b.type = "button";
        b.className = "vf-btn vf-telemetry-trio";
        b.textContent = String(i);
        b.onclick = () => {
          b.dataset.n = "1";
        };
        document.body.append(b);
      }
    });
    await guest.locator(".vf-telemetry-rage").click({ clickCount: 3 });
    const held = [];
    const HELD = /\/api\/(?:state|heartbeat)(?:\?|$)/;
    await guest.route(HELD, (r) => {
      held.push(r);
    });
    for (let i = 0; i < 100 && !held.some((r) => r.request().url().includes("/api/state")); i++)
      await guest.waitForTimeout(100);
    const still = await guest.evaluate(
      () =>
        new Promise((res) => {
          const opts = { subtree: true, childList: true, attributes: true, characterData: true };
          let quiet;
          const done = (ok) => {
            o.disconnect();
            clearTimeout(quiet);
            clearTimeout(cap);
            res(ok);
          };
          const o = new MutationObserver(() => {
            clearTimeout(quiet);
            quiet = setTimeout(done, 1200, true);
          });
          o.observe(document.documentElement, opts);
          quiet = setTimeout(done, 1200, true);
          const cap = setTimeout(done, 15000, false);
        }),
    );
    ok(
      "the page holds still before the dead tap, its polls held",
      still && held.some((r) => r.request().url().includes("/api/state")),
      held.map((r) => r.request().url()).join(" "),
    );
    await guest.locator(".vf-telemetry-dead").click();
    await guest.evaluate(() => new Promise((res) => setTimeout(res, 1100)));
    await guest.locator(".vf-propose").click();
    await guest.evaluate(() => new Promise((res) => setTimeout(res, 1100)));
    await guest.keyboard.press("Escape");
    s.apply(A.dir, [{ op: "set-title", title: "Telemetry title after the tap" }]);
    await guest.evaluate(() => {
      const w = { at: 0, n: 0 };
      window.pollWindow = w;
      document.querySelector(".vf-telemetry-dead-poll").addEventListener(
        "click",
        () => {
          w.at = performance.now();
        },
        { once: true },
      );
      new MutationObserver((r) => {
        if (w.at && performance.now() - w.at < 1000) w.n += r.length;
      }).observe(document.documentElement, {
        subtree: true,
        childList: true,
        attributes: true,
        characterData: true,
      });
    });
    await guest.locator(".vf-telemetry-dead-poll").click();
    await guest.waitForTimeout(150);
    await guest.unroute(HELD);
    for (const r of held.splice(0)) await r.fallback().catch(() => {});
    const inWindow = await guest.evaluate(
      () =>
        new Promise((res) =>
          setTimeout(
            () => res(window.pollWindow.n),
            Math.max(0, window.pollWindow.at + 1100 - performance.now()),
          ),
        ),
    );
    ok(
      "the held poll's render changes the page inside the second after a dead tap",
      inWindow > 0 &&
        (await guest.evaluate(
          () =>
            document.title.includes("Telemetry title after the tap") ||
            document.body.textContent.includes("Telemetry title after the tap"),
        )),
      inWindow,
    );
    for (const b of await guest.locator(".vf-telemetry-trio").all()) await b.click({ delay: 0 });

    const errorsSent = () =>
      parsed(w.bodies).filter((b) => b.kind === "error" && b.message?.includes(THROWN));
    ok(
      "the error thrown three times is sent once, with its fingerprint",
      errorsSent().length === 1 && /^[0-9a-f]{8}$/.test(errorsSent()[0].fp),
      JSON.stringify(errorsSent()),
    );
    ok(
      "no refusal is sent as a client copy",
      !parsed(w.bodies).some((b) => b.kind === "api"),
      w.bodies.join(" | "),
    );
    await guest.evaluate(() => {
      void Promise.reject({
        status: 409,
        error: "unknown-name",
        message: "No one called ZZTYPEDZZ is in this session.",
      });
      void Promise.reject(new Error("boom"));
    });
    const rejections = () => parsed(w.bodies).filter((b) => b.kind === "rejection");
    for (let i = 0; i < 40 && rejections().length < 2; i++) await guest.waitForTimeout(100);
    const refusal = rejections().filter((b) => /unknown-name/.test(JSON.stringify(b)));
    ok(
      "an unhandled refusal sends its code and not its message",
      refusal.length === 1 && !w.bodies.some((b) => b.includes("ZZTYPEDZZ")),
      JSON.stringify(rejections()),
    );
    ok(
      "  and an unhandled Error still sends its message",
      rejections().some((b) => b.message === "boom"),
      JSON.stringify(rejections()),
    );
    await guest.evaluate(() => {
      void window.Core.setTitle("ZZTITLEZZ");
    });
    const refusedActions = () =>
      rejections().filter((b) => /^(owner|moderator)-only 403$/.test(b.message));
    for (let i = 0; i < 40 && !refusedActions().length; i++) await guest.waitForTimeout(100);
    ok(
      "  and a refused action that no caller handles sends its code",
      refusedActions().length === 1 && !w.bodies.some((b) => b.includes("ZZTITLEZZ")),
      JSON.stringify(rejections()),
    );

    await setVisibility(guest, "hidden");
    let sums = await summaries(guest, w, 1);
    const t1 = tokens(sums[0]?.message);
    const lat = (t1["lat:/api/pick"] || "").split(",").reduce((a, n) => a + Number(n), 0);
    ok(
      "hiding sends one summary: both picks timed, one rollback, no repeat count",
      sums.length === 1 &&
        lat === 2 &&
        t1["rb:/api/pick"] === "1" &&
        !Object.keys(t1).some((k) => k.startsWith("rep:")),
      sums[0]?.message,
    );
    ok(
      "  with INP and LCP named by component, never text",
      /^\d+:(pointer|keyboard):(?:[a-z][\w-]*|-)$/.test(t1.inp || "") &&
        /^\d+:(?:[a-z][\w-]*|-)$/.test(t1.lcp || ""),
      `${t1.inp} ${t1.lcp}`,
    );
    ok(
      "  with taps counted by control: Help once, three on the answering control as one rage tap, one dead tap",
      t1["use:vf-keysbtn"] === "1" &&
        t1["use:vf-telemetry-rage"] === "3" &&
        t1["rage:vf-telemetry-rage"] === "1" &&
        !("dead:vf-telemetry-rage" in t1) &&
        t1["use:vf-telemetry-dead"] === "1" &&
        t1["dead:vf-telemetry-dead"] === "1" &&
        !("rage:vf-telemetry-dead" in t1),
      sums[0]?.message,
    );
    ok(
      "  and a dead tap the page's own poll rendered after is still one dead tap",
      t1["use:vf-telemetry-dead-poll"] === "1" && t1["dead:vf-telemetry-dead-poll"] === "1",
      sums[0]?.message,
    );
    ok(
      "  and taps that open a sheet or Help are no dead taps",
      t1["use:vf-propose"] === "2" && !("dead:vf-propose" in t1) && !("dead:vf-keysbtn" in t1),
      sums[0]?.message,
    );
    ok(
      "  and one quick tap on each of three controls of one kind is no rage tap",
      t1["use:vf-telemetry-trio"] === "3" && !("rage:vf-telemetry-trio" in t1),
      sums[0]?.message,
    );
    ok(
      "  and no body holds a tapped control's text, label, title or id",
      !w.bodies.some((b) => /SECRET|secret-id/.test(b)),
      w.bodies.filter((b) => /SECRET|secret-id/.test(b)).join(" | "),
    );
    ok(
      "  and no pid or name in its body",
      !!sums[0] &&
        !("pid" in sums[0]) &&
        !JSON.stringify(sums[0]).includes(pid) &&
        !/owner=/.test(sums[0]?.message || ""),
      JSON.stringify(sums[0]),
    );

    await setVisibility(guest, "visible");
    await guest.waitForTimeout(2500);
    await setVisibility(guest, "hidden");
    sums = await summaries(guest, w, 2);
    const gap = Number(tokens(sums[1]?.message).gap);
    ok(
      "showing the page again gives a reconnect gap in the next summary",
      sums.length === 2 && gap >= 0 && gap < 2500,
      sums[1]?.message,
    );
    await setVisibility(guest, "visible");

    const leaked = w.bodies.filter((b) =>
      [NAME, CHAT, COMMENT, TYPED, "Quillon"].some((x) => b.includes(x)),
    );
    ok(
      "no client-log body holds the name, typed text, the comment or the chat",
      w.bodies.length >= 3 && leaked.length === 0,
      leaked.join(" | "),
    );

    await guest.locator(".vf-keysbtn").click();
    const help = await guest.evaluate(() => {
      const h = document.querySelector(".vf-keys .vf-help-rec");
      return {
        line: h?.querySelector(".core-rec-line")?.textContent || "",
        controls: document.querySelectorAll(".vf-keys input[type=checkbox], .vf-keys [role=switch]")
          .length,
      };
    });
    ok(
      "Help says what the page records, with no switch",
      /records errors, slow or failed actions, layout problems and how often its controls are tapped/.test(
        help.line,
      ) &&
        /never records what you type/.test(help.line) &&
        help.controls === 0,
      JSON.stringify(help),
    );
    await guest.locator(".vf-keys .vf-help-rec a.core-rec-link").click();
    const note =
      (await until(guest, () => !!document.querySelector("dialog.core-records[open]"))) &&
      (await guest.evaluate(() => {
        const d = document.querySelector("dialog.core-records");
        return {
          heads: [...d.querySelectorAll("h3")].map((h) => h.textContent),
          items: d.querySelectorAll("li").length,
          never: d.textContent.includes("What you type"),
          taps: [...d.querySelectorAll("li")].some(
            (li) =>
              /tapped/.test(li.textContent) &&
              /added up for everyone/.test(li.textContent) &&
              /when you are the only guest, for your session once it ends, which the host can tell is yours/.test(
                li.textContent,
              ),
          ),
          ids: d.querySelector(".core-note")?.textContent || "",
          controls: d.querySelectorAll("input[type=checkbox], [role=switch]").length,
        };
      }));
    ok(
      "  its link opens the plain list of what is and is not recorded, with no switch",
      !!note &&
        note.heads.join("|") === "Recorded|Never recorded" &&
        note.items >= 8 &&
        note.taps &&
        /when you are the only guest the host can tell your session's counts are yours/.test(
          note.ids,
        ) &&
        note.never &&
        note.controls === 0,
      JSON.stringify(note),
    );
    await guest.locator("dialog.core-records button").click();
    ok("  which closes", await until(guest, () => !document.querySelector("dialog.core-records")));
    await guest.keyboard.press("Escape");
    await guest.evaluate(() => localStorage.setItem("telemetry", "off"));
    await guest.reload();
    await until(guest, () => !!window.Core.snapshot()?.me);
    const before = w.bodies.length;
    await guest.evaluate(
      (t) =>
        setTimeout(() => {
          throw new Error(t + "-reloaded");
        }),
      THROWN,
    );
    await guest.evaluate(() => window.Core.pick("Q2", "opt-1", ""));
    await guest.waitForTimeout(300);
    await setVisibility(guest, "hidden");
    let after = [];
    for (let i = 0; i < 40 && !after.some((b) => b.kind === "summary"); i++) {
      after = parsed(w.bodies.slice(before));
      if (!after.some((b) => b.kind === "summary")) await guest.waitForTimeout(100);
    }
    ok(
      "an old telemetry=off flag turns nothing off: the error and a summary still send after a reload",
      after.some((b) => b.kind === "error" && b.message?.includes(THROWN + "-reloaded")) &&
        after.some((b) => b.kind === "summary"),
      w.bodies.slice(before).join(" | "),
    );
    await setVisibility(guest, "visible");

    const phone = await rec.open(A.localUrl, { context: PHONE });
    const pw320 = await watch(phone);
    await joinAs(phone, "Pia");
    await phone.waitForTimeout(3000);
    const anomalies = () =>
      parsed(pw320.bodies).filter((b) => b.kind === "layout" && /^anomaly=/.test(b.message || ""));
    ok(
      "the page itself fits 320 px: no layout anomaly",
      anomalies().length === 0,
      anomalies()
        .map((b) => b.message)
        .join(" | "),
    );
    const mid = await phone.evaluate(async () => {
      const fab = document.querySelector(".vf-fab");
      const app = document.getElementById("app");
      document.dispatchEvent(new Event("click", { bubbles: true }));
      let widest = 0;
      for (const end = performance.now() + 3000; performance.now() < end; ) {
        fab.classList.remove("vf-bump");
        void fab.offsetWidth;
        fab.classList.add("vf-bump");
        await new Promise((r) => setTimeout(r, 45));
        widest = Math.max(widest, app.scrollWidth);
        await new Promise((r) => setTimeout(r, 45));
      }
      return widest;
    });
    await phone.waitForTimeout(3000);
    ok(
      "the chat button's bump, which reaches past 320 px mid-way, logs no layout anomaly",
      mid > 320 && anomalies().length === 0,
      `widest ${mid}; ${anomalies()
        .map((b) => b.message)
        .join(" | ")}`,
    );
    const pane = await phone.evaluate(() => {
      const c = [...document.querySelectorAll("#app *")].find(
        (e) =>
          e.offsetParent &&
          /auto|scroll/.test(getComputedStyle(e).overflowY) &&
          e.clientWidth > 200,
      );
      if (!c) return "";
      const wide = document.createElement("div");
      wide.className = "vf-telemetry-probe";
      wide.style.cssText = "inline-size:900px;block-size:4px";
      c.append(wide);
      return [...c.classList].find((x) => x.startsWith("vf-")) || c.tagName.toLowerCase();
    });
    await phone.locator("#app").tap({ position: { x: 5, y: 300 } });
    let found = [];
    for (let i = 0; i < 40 && !found.length; i++) {
      found = anomalies();
      if (!found.length) await phone.waitForTimeout(150);
    }
    const t = tokens(found[0]?.message);
    ok(
      "a pane wider than the 320 px screen is logged once as an overflow, naming components",
      !!pane &&
        found.length === 1 &&
        t.anomaly === "overflow" &&
        t.el === "vf-telemetry-probe" &&
        t.vw === "320" &&
        Number(t.sw) > Number(t.w) &&
        found[0].ua === "chrome phone" &&
        /^[0-9a-f]{8}$/.test(found[0].fp),
      `${pane} ${found.map((b) => b.message).join(" | ")}`,
    );

    const bare = await rec.open(A.localUrl);
    const wm = await watch(bare);
    await bare
      .context()
      .route("**/web-vitals.attribution.iife.js", (r) =>
        r.fulfill({ status: 404, contentType: "application/json", body: "{}" }),
      );
    await bare.reload();
    await joinAs(bare, "Bo");
    const picked = await bare.evaluate(() =>
      window.Core.pick("Q2", "opt-1", "").then(
        () => "ok",
        (e) => String(e.status),
      ),
    );
    await setVisibility(bare, "hidden");
    const bs = await summaries(bare, wm, 1);
    ok(
      "without the web-vitals file the page works and its summary says vitals=missing",
      picked === "ok" &&
        !(await bare.evaluate(() => !!window.webVitals)) &&
        tokens(bs[0]?.message).vitals === "missing",
      `${picked} ${bs[0]?.message}`,
    );

    const stub = await rec.open(A.localUrl);
    const ws = await watch(stub);
    await stub.context().route("**/web-vitals.attribution.iife.js", (r) =>
      r.fulfill({
        status: 200,
        contentType: "text/javascript",
        body: "window.webVitals = { onINP(cb, o) { window.stubInp = [cb, o]; }, onLCP(cb, o) { window.stubLcp = [cb, o]; } };",
      }),
    );
    await stub.reload();
    await joinAs(stub, "Cy");
    ok(
      "the stub web-vitals is loaded",
      await until(stub, () => !!window.stubInp && !!window.stubLcp),
    );
    await stub.evaluate(() => {
      window.stubInp[0]({
        value: 120,
        attribution: {
          interactionType: "pointer",
          interactionTarget: "div#cy-secret-inp>button.answer",
          targetSelector: "div#cy-secret-inp>button.answer",
        },
      });
      window.stubLcp[0]({
        value: 900,
        attribution: { target: "#cy-secret-lcp", lcpEntry: { id: "cy-secret-lcp", element: null } },
      });
    });
    const stubSummary = async (n) => {
      await setVisibility(stub, "hidden");
      return tokens((await summaries(stub, ws, n))[n - 1]?.message);
    };
    const fallback = await stubSummary(1);
    ok(
      'a selector or an id from web-vitals is sent as "-"',
      fallback.inp === "120:pointer:-" && fallback.lcp === "900:-",
      JSON.stringify(fallback),
    );
    await stub.evaluate(() => {
      const host = document.createElement("div");
      const inner = document.createElement("span");
      host.className = "vf-stub-probe";
      host.id = "cy-secret-host";
      host.append(inner);
      document.getElementById("app").append(host);
      const t = window.stubInp[1].generateTarget(inner);
      window.stubInp[0]({
        value: 160,
        attribution: { interactionType: "keyboard", interactionTarget: t },
      });
      window.stubLcp[0]({
        value: 950,
        attribution: {
          target: window.stubLcp[1].generateTarget(host),
          lcpEntry: { id: "cy-secret-host", element: host },
        },
      });
    });
    const named = await stubSummary(2);
    ok(
      "  and an element web-vitals measured is named by its component",
      named.inp === "160:keyboard:vf-stub-probe" && named.lcp === "950:vf-stub-probe",
      JSON.stringify(named),
    );
    const foreign = [w, pw320, wm, ws].flatMap((x) => x.foreign);
    ok(
      "no request left this origin on any of the four guest pages",
      foreign.length === 0,
      foreign.join(" | "),
    );
    ok(
      "  no body from that page holds the selector or an id",
      ws.bodies.length >= 2 && !ws.bodies.some((b) => /cy-secret|#|>/.test(b)),
      ws.bodies.join(" | "),
    );

    ok(
      "a guest's Help and More have no Host Health",
      await guest.evaluate(() => {
        const b = [...document.querySelectorAll(".vf-help-health, .vf-ms-health")];
        return b.length > 0 && b.every((x) => x.hidden);
      }),
    );
    await owner.evaluate(() => document.querySelector(".vf-help-health").click());
    const health =
      (await until(
        owner,
        (t) =>
          [...document.querySelectorAll(".vf-healthpop .vf-health-sec")].some(
            (x) => x.querySelector("h3")?.textContent === "Top errors" && x.textContent.includes(t),
          ),
        THROWN,
      )) &&
      (await owner.evaluate(() =>
        [...document.querySelectorAll(".vf-healthpop .vf-health-sec h3")].map((h) => h.textContent),
      ));
    ok(
      "the owner's Host Health shows the log's summary by section, the thrown error among the top errors",
      !!health &&
        health[0] === "Top errors" &&
        health.at(-1) === "Dead taps (a tap that changed nothing on the page) by component",
      JSON.stringify(health),
    );
    await owner.keyboard.press("Escape");

    const pageErrs = rec.errors.filter(
      (m) =>
        !/Failed to load resource/.test(m) &&
        !m.includes(THROWN) &&
        m !== "Object" &&
        m !== "Refusal: Only the owner can do that." &&
        m !== "Error: boom",
    );
    ok("no other page error", pageErrs.length === 0, pageErrs.slice(0, 3).join(" | "));
    ok("no CSP violation", (await rec.cspViolations()).length === 0);

    const lines = () => s.share(A.dir, "logs").lines;
    const posts = lines().filter((l) =>
      / request method=POST route=\/api\/client-log status=200 /.test(l),
    );
    ok(
      "each fault is logged under the guest's pid, and no summary has a line or a request entry of its own",
      posts.length >= 1 &&
        posts.every((l) => / pid=\S/.test(l)) &&
        lines().some((l) => l.includes(` client pid=${pid} kind=error `) && l.includes(THROWN)) &&
        !lines().some((l) => / summary-batch |kind=summary/.test(l)),
      posts.join(" | "),
    );
    s.share(A.dir, "stop");
    const batches = lines().filter((l) => / summary-batch /.test(l));
    ok(
      "  stopping the server writes them in one batch with no pid",
      batches.length === 1 && !batches[0].includes("pid="),
      batches.join(" | "),
    );
    const sum = s.share(A.dir, "logs", "--summary", "--json");
    const comp = (k, c) => sum.features?.[k]?.find((x) => x.component === c)?.count;
    ok(
      "logs --summary counts the taps by control: three, one rage tap, two dead taps",
      comp("use", "vf-telemetry-rage") === 3 &&
        comp("rage", "vf-telemetry-rage") === 1 &&
        comp("dead", "vf-telemetry-dead") === 1 &&
        comp("dead", "vf-telemetry-dead-poll") === 1 &&
        !comp("dead", "vf-telemetry-rage") &&
        !comp("dead", "vf-propose"),
      JSON.stringify(sum.features),
    );
    ok(
      "logs --summary counts the error, the latency and the rollback",
      sum.summaries.count === 7 &&
        sum.errors.some((g) => g.message.includes(THROWN) && g.count === 1) &&
        sum.latency["/api/pick"]?.actions === 4 &&
        sum.latency["/api/pick"]?.rollbacks === 1 &&
        sum.reconnect.count === 2 &&
        sum.inp.pages === 2,
      JSON.stringify(sum),
    );
  } catch (e) {
    ok(
      "the suite ran to the end",
      false,
      String(e.stack || e)
        .split("\n")
        .slice(0, 3)
        .join(" "),
    );
  } finally {
    await chromium.close();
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
