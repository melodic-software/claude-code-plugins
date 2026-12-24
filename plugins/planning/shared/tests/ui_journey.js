#!/usr/bin/env node
"use strict";
const { loadPlaywright, suite, until, snap } = require("./browser_harness");

const textQ = (id, text, extra = {}) => ({
  id,
  text,
  alternatives: [],
  dependsOn: [],
  purpose: "decide",
  format: { kind: "text" },
  ...extra,
});

async function main() {
  const pw = loadPlaywright();
  if (!pw) {
    console.log("SKIP: ui_journey.js needs playwright-core (npm ci, or playwright-cli on PATH)");
    return 0;
  }
  let browser;
  try {
    browser = await pw.chromium.launch();
  } catch (e) {
    console.log(`SKIP: no Chromium to launch (${String(e.message).split("\n")[0]})`);
    return 0;
  }
  const s = suite("ui_journey"),
    { ok, share, apply, results } = s;
  const errors = [],
    csp = [],
    stateUrls = [],
    tooFast = [];
  async function openPage(url, init, before) {
    const ctx = await browser.newContext({ viewport: { width: 1400, height: 900 } });
    await ctx.addInitScript(() =>
      document.addEventListener("securitypolicyviolation", (e) => {
        (window.__csp ||= []).push(`${e.violatedDirective} ${e.blockedURI}`);
      }),
    );
    if (init) await ctx.addInitScript(init.fn, init.arg);
    if (before) await before(ctx);
    const page = await ctx.newPage();
    page.on("pageerror", (e) => errors.push(String(e)));
    page.on("console", (m) => {
      if (m.type() === "error" && !/Failed to load resource/.test(m.text())) errors.push(m.text());
    });
    page.on("request", (r) => {
      const u = new URL(r.url());
      if (u.pathname === "/api/state") stateUrls.push(u.search);
    });
    page.on("response", (r) => {
      if (r.status() === 429 && !r.headers()["x-test-refusal"])
        tooFast.push(new URL(r.url()).pathname);
    });
    await page.goto(url);
    return page;
  }
  const railQ = (page, qid) =>
    page
      .locator(".vf-q", {
        hasText: qid === "Q1" ? "Where should" : qid === "Q2" ? "Which default" : "What worries",
      })
      .first();

  try {
    const A = await s.start("po");
    ok(
      "ensure-running answers a local URL",
      /^http:\/\/127\.0\.0\.1:\d+\/$/.test(A.localUrl),
      A.localUrl,
    );
    apply(A.dir, [
      { op: "set-title", title: "Checkout" },
      {
        op: "open-round",
        questions: [
          textQ("Q1", "Where should the order summary sit?", {
            recommendation: "In a right-hand column.",
            alternatives: [
              { key: "a", text: "Below the form." },
              { key: "b", text: "In a header bar." },
            ],
          }),
          textQ("Q2", "Which default payment method?", {
            format: {
              kind: "choice",
              options: [
                { id: "opt-1", label: "Card" },
                { id: "opt-2", label: "Saved method" },
              ],
            },
          }),
          textQ("Q3", "What worries you about the new checkout?", { purpose: "gather" }),
        ],
      },
    ]);

    const owner = await openPage(A.ownerUrl);
    ok(
      "the owner's page lists the round's three questions",
      await until(owner, () => document.querySelectorAll(".vf-q").length === 3),
    );
    ok("the owner is not asked to join", !(await owner.$("dialog.core-name[open]")));
    ok(
      "the title shows",
      (await owner.textContent(".vf-title")) === "Checkout",
      await owner.textContent(".vf-title"),
    );

    const guest = await openPage(`${A.localUrl}#join=${A.guestKey}`);
    ok(
      "a new guest gets the join dialog",
      await until(guest, () => !!document.querySelector("dialog.core-name[open]")),
    );
    await guest.fill("#core-n", "Gus");
    await guest.click("dialog.core-name button");
    ok(
      "the guest joins and sees the questions",
      await until(
        guest,
        () =>
          !document.querySelector("dialog.core-name") &&
          document.querySelectorAll(".vf-q").length === 3,
      ),
    );
    const gusPid = (await snap(guest))?.me?.pid;
    ok(
      "the guest's pid is stored under the prototype's key with its secret",
      await guest.evaluate(
        (p) =>
          localStorage.getItem("pid") === p && (localStorage.getItem("secret") || "").length >= 32,
        gusPid,
      ),
    );

    await railQ(guest, "Q1").click();
    await guest.fill("#vf-answer", "Pin it on the right, sticky.");
    await guest.press("#vf-answer", "Control+Enter");
    ok(
      "the guest's answer reaches the server as a person card",
      await until(
        owner,
        (p) =>
          (window.Core.snapshot()?.cards?.Q1 || []).some(
            (c) => c.pid === p && c.text === "Pin it on the right, sticky.",
          ),
        gusPid,
      ),
    );
    const details = (await snap(owner)).cardDetails?.Q1?.[`p:${gusPid}`];
    ok(
      "the answer carries its view and device (Q99)",
      details?.view === "focus" &&
        details?.deviceInfo?.kind === "computer" &&
        Number.isInteger(details?.deviceInfo?.screen?.w),
      JSON.stringify(details),
    );

    await railQ(owner, "Q1").click();
    await owner.fill("#vf-answer", "Below the total, collapsed.");
    await owner.press("#vf-answer", "Control+Enter");
    ok(
      "the owner's answer shows on the guest's page",
      await until(guest, () =>
        [...document.querySelectorAll(".vf-alist .vf-card")].some((c) =>
          /Below the total/.test(c.textContent),
        ),
      ),
    );

    const ownerCard = guest.locator(".vf-alist .vf-card", { hasText: "Below the total" });
    await ownerCard.locator(".vf-vote").click();
    ok(
      "the guest's vote lands on the owner's card",
      await until(
        owner,
        (p) =>
          window.Core.snapshot()?.me &&
          (window.Core.snapshot().cards.Q1.find((c) => c.ref === "p:host")?.votes || []).includes(
            p,
          ),
        gusPid,
      ),
    );
    ok(
      "the vote button shows it is pressed",
      await until(
        guest,
        () =>
          document
            .querySelector(".vf-alist .vf-card:not(.vf-mine):not(.vf-bot) .vf-vote")
            ?.getAttribute("aria-pressed") === "true",
      ),
    );

    ok(
      "the owner sees Lock top answer",
      await until(owner, () => {
        const b = document.querySelector(".vf-anshead .vf-btn-brass");
        return !!b && !b.hidden && b.getAttribute("aria-disabled") === "false";
      }),
    );
    await owner.click(".vf-anshead .vf-btn-brass");
    ok(
      "Lock top answer locks the most voted card",
      await until(owner, () => window.Core.snapshot()?.locks?.Q1?.source?.card === "p:host"),
    );
    ok(
      "the guest's page shows the lock",
      await until(
        guest,
        () =>
          !document.querySelector(".vf-lock").hidden &&
          /Below the total/.test(document.querySelector(".vf-lock").textContent),
      ),
    );

    await railQ(guest, "Q2").click();
    await guest.locator(".vf-opt", { hasText: "Card" }).locator(".vf-optchoose").click();
    ok(
      "a pick is the guest's vote on the option",
      await until(
        owner,
        (p) =>
          window.Core.snapshot()?.me &&
          (window.Core.snapshot().cards.Q2.find((c) => c.ref === "o:opt-1")?.votes || []).includes(
            p,
          ),
        gusPid,
      ),
    );
    await railQ(owner, "Q2").click();
    ok(
      "the choice question offers Something else…, with no Lock this one on it",
      await until(owner, () => {
        const o = document.querySelector(".vf-opt.vf-opt-other");
        return (
          !!o &&
          /Something else…/.test(o.textContent) &&
          o.querySelector(".vf-optlock").hidden &&
          !document.querySelector(".vf-opt:not(.vf-opt-other) .vf-optlock").hidden
        );
      }),
    );

    await railQ(owner, "Q3").click();
    await owner.fill("#vf-answer", "Losing the saved card.");
    await owner.press("#vf-answer", "Control+Enter");
    await railQ(guest, "Q3").click();
    const gatherCard = guest.locator(".vf-alist .vf-card", { hasText: "Losing the saved card" });
    ok(
      "a gather answer shows reactions and no vote",
      await until(guest, () => {
        const c = [...document.querySelectorAll(".vf-alist .vf-card")].find((x) =>
          /Losing the saved card/.test(x.textContent),
        );
        return !!c && !c.querySelector(".vf-reacts").hidden && c.querySelector(".vf-vote").hidden;
      }),
    );
    await gatherCard.locator('.vf-react[data-r="thumbs"]').click();
    ok(
      "a reaction reaches the server",
      await until(
        owner,
        () =>
          window.Core.snapshot()?.cards?.Q3?.find((c) => c.ref === "p:host")?.reactions?.thumbs ===
          1,
      ),
    );

    await owner.locator(".vf-round-cur .vf-send").click();
    const confirm = owner.locator("dialog.vf-cdlg[open] button", { hasText: "Send anyway" });
    if (await confirm.isVisible().catch(() => false)) await confirm.click();
    const sent = await until(owner, () => window.Core.snapshot()?.round?.status === "sent");
    ok(
      "the owner sends the round to Claude",
      sent && share(A.dir, "status").round?.status === "sent",
      JSON.stringify(share(A.dir, "status").round),
    );
    ok(
      "the guest's page shows the round went to Claude",
      await until(guest, () => {
        const s = document.querySelector(".vf-next .vf-steps");
        return !!s && !s.hidden;
      }),
    );
    ok(
      "the guest's composer is read-only once the round is sent",
      await until(guest, () => document.getElementById("vf-answer").disabled),
    );

    const seed = {
      fn: (s) => {
        if (!localStorage.getItem("seeded")) {
          localStorage.setItem("seeded", "1");
          for (const [k, v] of Object.entries(s)) localStorage.setItem(k, v);
        }
      },
    };
    const ANN = await guest.evaluate(() => localStorage.getItem("secret"));
    for (const [what, refuse] of [
      [
        "answered 429",
        (route) =>
          route.fulfill({
            status: 429,
            contentType: "application/json",
            headers: { "x-test-refusal": "1" },
            body: '{"error":"slow-down","message":"Wait a moment."}',
          }),
      ],
      ["lost to the network", (route) => route.abort("failed")],
    ]) {
      let beats = 0;
      const hit = async (ctx) =>
        ctx.route("**/api/heartbeat", (route) =>
          (++beats <= 2 ? refuse(route) : route.continue()).catch(() => {}),
        );
      const p = await openPage(A.localUrl, { ...seed, arg: { secret: ANN } }, hit);
      for (let i = 0; i < 60 && beats < 3; i++) await p.waitForTimeout(250);
      ok(
        `a first heartbeat ${what} twice: the guest keeps the stored secret and comes back as their pid`,
        (await until(
          p,
          (g) => window.Core.me.cid === g && window.Core.me.name === "Gus",
          gusPid,
          15000,
        )) &&
          (await p.evaluate(
            (s) =>
              localStorage.getItem("secret") === s && !document.querySelector("dialog.core-name"),
            ANN,
          )) &&
          beats >= 3,
        `beats ${beats}, secret kept ${await p.evaluate((s) => localStorage.getItem("secret") === s, ANN)}, join dialog ${!!(await p.$("dialog.core-name"))}`,
      );
      await p.context().close();
    }

    ok(
      "every /api/state request the page made carries a query string",
      stateUrls.length > 10 && stateUrls.every((s) => /^\?since=\d+$/.test(s)),
      `${stateUrls.length} polls, ${stateUrls
        .filter((s) => !/^\?since=\d+$/.test(s))
        .slice(0, 3)
        .join(",")}`,
    );
    for (const p of [owner, guest]) csp.push(...(await p.evaluate(() => window.__csp || [])));
    ok("no page broke the server's CSP", csp.length === 0, csp.slice(0, 3).join(" | "));
    ok("no page error or console error", errors.length === 0, errors.slice(0, 3).join(" | "));
    ok(
      "no request was answered 429 (slow down)",
      tooFast.length === 0,
      tooFast.slice(0, 5).join(", "),
    );
  } catch (e) {
    results.push(`ERROR ${e?.stack || e}`);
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
