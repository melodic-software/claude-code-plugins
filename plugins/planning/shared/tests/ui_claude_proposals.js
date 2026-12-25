#!/usr/bin/env node
"use strict";
const fs = require("node:fs");
const path = require("node:path");
const { loadPlaywright, suite, recorder, until, snap, joinAs } = require("./browser_harness");

const q = (id, text) => ({
  id,
  text,
  alternatives: [],
  dependsOn: [],
  purpose: "decide",
  format: { kind: "text" },
});
const HELD = "Withheld: the team calendar would settle it.";
const BASIS = "Checked against: the venue list. Basis: Verified: the venue list.";

async function post(base, route, body, headers = {}) {
  const r = await fetch(new URL(route, base), {
    method: "POST",
    headers: { "Content-Type": "application/json", ...headers },
    body: JSON.stringify(body),
  });
  return { status: r.status, body: await r.json() };
}

async function main() {
  const pw = loadPlaywright();
  if (!pw) {
    console.log(
      "SKIP: ui_claude_proposals.js needs playwright-core (npm ci, or playwright-cli on PATH)",
    );
    return 0;
  }
  let browser;
  try {
    browser = await pw.chromium.launch();
  } catch (e) {
    console.log(`SKIP: no Chromium to launch (${String(e.message).split("\n")[0]})`);
    return 0;
  }
  const s = suite("ui_claude_proposals"),
    { ok } = s,
    rec = recorder(browser);
  try {
    const A = await s.start("proposals");
    s.apply(A.dir, [
      { op: "set-title", title: "Offsite" },
      {
        op: "open-round",
        questions: [
          q("Q1", "Where should we go?"),
          {
            ...q("Q2", "Which week suits?"),
            recommendation: HELD,
            alternatives: [
              { key: "a", text: "The first week" },
              { key: "b", text: "The last week" },
            ],
          },
          {
            ...q("Q3", "Which venue should we book?"),
            recommendation: "The lake house.",
            basis: BASIS,
            alternatives: [
              { key: "a", text: "The city hotel.", tradeoff: "Closer to the station, costs more." },
              { key: "b", text: "The mountain lodge." },
            ],
          },
        ],
      },
    ]);
    const owner = await rec.open(A.ownerUrl);
    await until(owner, () => window.Core.snapshot()?.me?.role === "owner");

    const first = await post(A.localUrl, "/api/join", { name: "Ann", key: A.guestKey });
    ok("the first Ann joins", first.status === 200, JSON.stringify(first.body));
    const annPid = first.body.pid,
      annHdr = { "X-Session-Secret": first.body.secret };
    ok(
      "  and says hello in chat",
      (await post(A.localUrl, "/api/chat", { text: "Hello from my laptop" }, annHdr)).status ===
        200,
    );

    const twin = await rec.open(A.localUrl);
    await twin.waitForSelector("dialog.core-name[open]");
    await twin.fill("#core-n", "Ann");
    await twin.click("dialog.core-name button");
    await twin.locator("dialog.core-name button", { hasText: "No, I am new" }).click();
    await until(
      twin,
      () => !document.querySelector("dialog.core-name") && !!window.Core.snapshot()?.me,
    );
    const twinPid = (await snap(twin)).me.pid;
    ok("the second Ann is a person of her own", twinPid && twinPid !== annPid, twinPid);
    await twin.evaluate(() => window.Core.chat("Hi from my phone"));

    const state = () => JSON.parse(fs.readFileSync(path.join(A.dir, "state.json"), "utf8"));
    const ev = state().log.events.filter((e) => e.kind === "person-joined");
    ok(
      "the server tells Claude the second Ann's name is someone's who is not here",
      ev.length === 1 &&
        ev[0].person === twinPid &&
        ev[0].sameName.map((m) => m.pid).join() === annPid,
      JSON.stringify(ev),
    );

    const out = s.apply(A.dir, [
      {
        op: "propose-merge",
        from: twinPid,
        to: annPid,
        reasons: ["same-name", "was-offline"],
        note: "Joined a minute after Ann left.",
      },
    ]);
    const kid = out.results[0].id;
    ok("Claude's proposal is accepted", !!kid, JSON.stringify(out));

    await owner.locator(".vf-seg .vf-seg-btn", { hasText: "Host" }).click();
    const row = '.vf-queue .vf-qitem[data-t="people"]';
    ok(
      "the Host view lists Claude's proposal with its reasons and the fix for next time",
      await until(
        owner,
        (sel) => {
          const t = document.querySelector(sel)?.textContent || "";
          return (
            t.includes("Claude suggests") &&
            t.includes("Why: the same name; the earlier one was offline when this one joined.") &&
            t.includes("Joined a minute after Ann left.") &&
            t.includes("their own link (Use on another device)")
          );
        },
        row,
      ),
      await owner.evaluate((sel) => document.querySelector(sel)?.textContent, row),
    );
    ok(
      "  with Not the same person and Merge",
      await owner.evaluate(
        (sel) =>
          [...document.querySelectorAll(`${sel} .vf-acts button`)]
            .map((b) => b.textContent)
            .join() === "Not the same person,Merge",
        row,
      ),
      await owner.evaluate(
        (sel) =>
          [...document.querySelectorAll(`${sel} .vf-acts button`)].map((b) => b.textContent).join(),
        row,
      ),
    );
    ok(
      "a guest's snapshot holds no proposal",
      await twin.evaluate(
        () =>
          (window.Core.state.claudeProposals || []).length === 0 &&
          !("claudeProposals" in window.Core.snapshot()),
      ),
    );
    const guestApprove = await post(
      A.localUrl,
      "/api/claude-proposal/act",
      { id: kid, action: "approve" },
      annHdr,
    );
    ok(
      "a guest's approve is refused as owner-only",
      guestApprove.status === 403 && guestApprove.body.error === "owner-only",
      JSON.stringify(guestApprove),
    );
    ok(
      "  and nothing merged without the owner's tap",
      state().people[twinPid] !== undefined && state().people[annPid] !== undefined,
    );

    await owner.click(".vf-bell");
    ok(
      "the owner's Inbox lists it under Needs you, as From Claude",
      await until(
        owner,
        () =>
          [...document.querySelectorAll(".vf-rev-chip")].some((b) =>
            b.textContent.startsWith("From Claude · 1"),
          ) && !!document.querySelector('.vf-ibq .vf-qitem[data-t="people"]'),
      ),
      await owner.evaluate(() =>
        [...document.querySelectorAll(".vf-rev-chip")].map((b) => b.textContent).join(" | "),
      ),
    );
    await owner
      .locator('.vf-ibq .vf-qitem[data-t="people"] .vf-acts button', { hasText: /^Merge$/ })
      .click();
    ok(
      "one tap on Merge merges, with no dialog",
      await until(
        owner,
        () =>
          document.querySelector(".vf-toast")?.textContent === "Merged into Ann." &&
          !document.querySelector(".vf-cdlg[open]"),
      ),
      await owner.evaluate(() => document.querySelector(".vf-toast")?.textContent),
    );
    ok(
      "the second Ann leaves the people list and the proposal leaves the queue",
      await until(
        owner,
        (p) =>
          !window.Core.snapshot().people.some((x) => x.pid === p) &&
          !document.querySelector('.vf-qitem[data-t="people"]'),
        twinPid,
      ),
    );
    ok(
      "the phone carries on as the earlier Ann",
      await until(twin, (p) => window.Core.snapshot()?.me?.pid === p, annPid, 10000),
      await twin.evaluate(() => window.Core.snapshot()?.me?.pid),
    );
    ok(
      "  and the phone's chat is the earlier Ann's now",
      await until(
        twin,
        (p) =>
          window.Core.snapshot().chat.some((m) => m.pid === p && m.text === "Hi from my phone"),
        annPid,
      ),
    );

    const held = await rec.open(A.ownerUrl);
    await until(held, () => window.Core.snapshot()?.me?.role === "owner");
    ok(
      "a withheld question gets its alternative cards and no recommendation card",
      await until(
        held,
        () => (window.Core.snapshot().cards.Q2 || []).map((c) => c.ref).join() === "c:a,c:b",
      ),
      await held.evaluate(() =>
        JSON.stringify((window.Core.snapshot().cards.Q2 || []).map((c) => c.ref)),
      ),
    );
    await held.locator(".vf-q", { hasText: "Which week suits?" }).first().click();
    ok(
      "  and its Withheld text shows as the question's open note",
      await until(
        held,
        (t) => {
          const n = document.querySelector(".vf-qopen");
          return !!n && !n.hidden && n.textContent === t;
        },
        HELD,
      ),
      await held.evaluate(() => document.querySelector(".vf-qopen")?.textContent),
    );
    const guest = await rec.open(A.localUrl);
    await joinAs(guest, "Gil");
    await guest.locator(".vf-q", { hasText: "Which week suits?" }).first().click();
    ok(
      "  and a guest sees the same open note",
      await until(
        guest,
        (t) => {
          const n = document.querySelector(".vf-qopen");
          return !!n && !n.hidden && n.textContent === t;
        },
        HELD,
      ),
      await guest.evaluate(() => document.querySelector(".vf-qopen")?.textContent),
    );

    await held.locator(".vf-q", { hasText: "Which venue should we book?" }).first().click();
    await until(
      held,
      () =>
        !!document.querySelector(".vf-claudebar")?.offsetParent ||
        [...document.querySelectorAll(".vf-alist .vf-card.vf-bot")].some((c) => c.offsetParent),
    );
    if (await held.evaluate(() => !!document.querySelector(".vf-claudebar")?.offsetParent))
      await held.click(".vf-claudebar");
    const recBasis = () =>
      held.evaluate(() => {
        const card = [...document.querySelectorAll(".vf-alist .vf-card.vf-bot")].find(
          (c) => c.offsetParent && c.querySelector(".vf-tag")?.textContent === "Claude recommends",
        );
        const b = card?.querySelector(".vf-basis");
        return b
          ? {
              tag: b.tagName,
              hidden: b.hidden,
              open: b.open,
              sum: b.querySelector("summary")?.textContent,
              body: b.querySelector(".vf-basis-body")?.textContent,
              card: card.textContent,
            }
          : null;
      });
    ok(
      "the recommendation card folds its basis behind Why",
      await until(held, () => {
        const b = [...document.querySelectorAll(".vf-alist .vf-card.vf-bot .vf-basis")].find(
          (x) => x.closest(".vf-card").offsetParent && !x.hidden,
        );
        return (
          !!b &&
          b.tagName === "DETAILS" &&
          !b.open &&
          b.querySelector("summary")?.textContent === "Why"
        );
      }),
      JSON.stringify(await recBasis()),
    );
    const shown = await recBasis();
    ok(
      "  and its basis reads as written, through the markdown renderer",
      shown?.body === BASIS,
      JSON.stringify(shown),
    );
    ok(
      "  with no doubled Basis: label",
      !!shown &&
        !/Basis:\s*Checked against:/.test(shown.card) &&
        shown.card.split("Basis:").length === 2,
      shown?.card,
    );
    ok(
      "an alternative's card shows its trade-off, and one without a trade-off shows no line for it",
      await held.evaluate(() => {
        const line = (t) =>
          [...document.querySelectorAll(".vf-alist .vf-card.vf-bot")]
            .find((c) => c.textContent.includes(t))
            ?.querySelector(".vf-tradeoff");
        return (
          line("The city hotel.")?.textContent === "Closer to the station, costs more." &&
          line("The city hotel.").getClientRects().length > 0 &&
          line("The mountain lodge.")?.hidden
        );
      }),
    );

    ok("no page broke the server's CSP", (await rec.cspViolations()).length === 0);
    const errs = rec.errors.filter((m) => !/Failed to load resource/.test(m));
    ok("no page error", errs.length === 0, errs.slice(0, 3).join(" | "));
    ok(
      "no request was answered 429 (slow down)",
      rec.too.length === 0,
      rec.too.slice(0, 5).join(", "),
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
    await browser.close();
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
