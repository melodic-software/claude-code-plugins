async (page) => {
  const R = [],
    ok = (name, pass, detail) =>
      R.push(
        (pass ? "PASS " : "FAIL ") + name + (detail !== undefined ? "  [" + detail + "]" : ""),
      );
  const errors = [];
  page.on("console", (m) => {
    if (m.type() === "error") errors.push(m.text());
  });
  page.on("pageerror", (e) => errors.push(String(e)));
  const base = "http://127.0.0.1:__PORT__/";
  const events = async () =>
    (await (await page.request.get(base + "api/state")).json()).responses.events;
  const sel = async () =>
    page.evaluate(
      () =>
        (document.querySelector('.qbtn[aria-current="true"]') || {}).dataset?.q ||
        (document.querySelector('.sumbtn[aria-current="true"]') ? "summary" : null),
    );
  const until = (fn, arg, timeout = 8000) =>
    page
      .waitForFunction(fn, arg, { timeout, polling: 50 })
      .then(() => true)
      .catch(() => false);
  const waitEvents = async (minLen, ms = 10000) => {
    const end = Date.now() + ms;
    while (Date.now() < end) {
      const ev = await events();
      if (ev.length >= minLen) return ev;
      await page.waitForTimeout(80);
    }
    return events();
  };
  const waitSaved = () =>
    until(
      () => {
        const t = document.getElementById("toast")?.textContent || "";
        return !!t && t !== "Saving." && (!window.__io || window.__io.pending === 0);
      },
      null,
      10000,
    );
  const pick = async (id) => {
    const q = '.qbtn[data-q="' + id + '"]',
      b = ".rail-list " + q;
    await until((s) => !!document.querySelector(s), b, 8000);
    for (let i = 0; i < 4; i++) {
      if (!(await page.isVisible(b)))
        await page
          .click('.sec[data-collapsed="true"]:has(' + q + ") .sec-h", { timeout: 2000 })
          .catch(() => {});
      if (
        await page.click(b, { timeout: 2000 }).then(
          () => true,
          () => false,
        )
      ) {
        await until(
          (want) =>
            (document.querySelector('.qbtn[aria-current="true"]') || {}).dataset?.q === want,
          id,
          4000,
        );
        return;
      }
    }
    await page.click(b);
    await until(
      (want) => (document.querySelector('.qbtn[aria-current="true"]') || {}).dataset?.q === want,
      id,
      4000,
    );
  };
  try {
    await until(
      () =>
        /Changed by Claude/.test(document.querySelector("#choices .choice.rec")?.textContent || ""),
      null,
      8000,
    );
    ok(
      "revised text is on screen",
      /Changed by Claude/.test(await page.textContent("#choices .choice.rec")),
    );
    const n0 = (await events()).length;
    await page.keyboard.press("Control+Enter");
    await until(() => !document.getElementById("conflict").hidden, null, 8000);
    ok(
      "stale contentRev gets a 409 and nothing is saved",
      (await events()).length === n0 && !(await page.$eval("#conflict", (el) => el.hidden)),
    );
    ok(
      "diff shows del and ins",
      !!(await page.$("#conflict del")) && !!(await page.$("#conflict ins")),
      await page.$eval("#conflict", (el) => el.innerText.replace(/\s+/g, " ").slice(0, 160)),
    );
    ok("note kept during conflict", (await page.inputValue("#note")) === "Keep this note");
    await page.waitForSelector('[data-conflict="mine"]', { state: "visible", timeout: 5000 });
    await page.click('[data-conflict="mine"]');
    await waitSaved();
    const ev = await waitEvents(n0 + 1);
    ok(
      "Keep mine saves with the new contentRev",
      ev.length === n0 + 1 &&
        ev[ev.length - 1].id === "N2" &&
        ev[ev.length - 1].text === "Keep this note",
    );
    ok(
      "AC15: an Accept with a new note stays on N2",
      (await sel()) === "N2" && /Accept with note/.test(await page.textContent("#toast")),
      (await sel()) + " " + (await page.textContent("#toast")),
    );
    ok(
      "group unlocks when its prerequisite group is answered",
      !(await page.$('.sec[data-key="g:g10"] .lock')),
    );

    const token = await page.$eval('meta[name="interview-token"]', (m) => m.content);
    await page.request.get(base + "api/wait?after=" + (ev[ev.length - 1].seq - 1) + "&timeout=2", {
      headers: { "X-Interview-Token": token },
    });
    await until(
      () => /^Claude is working on /.test(document.getElementById("workLine")?.textContent || ""),
      null,
      8000,
    );
    ok(
      "Claude working line reads 'Claude is working on ...'",
      /^Claude is working on /.test(await page.textContent("#workLine")),
      await page.textContent("#workLine"),
    );
    await page.setViewportSize({ width: 1280, height: 720 });
    await page.waitForTimeout(150);
    const dh = await page.evaluate(() => {
      const c = document.getElementById("choices");
      return {
        detail: document.getElementById("dscroll").clientHeight,
        main: document.querySelector("main.detail").clientHeight,
        choicesScroll: c.scrollHeight > c.clientHeight + 1,
      };
    });
    ok(
      "at 1280x720 the question keeps at least 40% of the pane",
      dh.detail >= dh.main * 0.4,
      JSON.stringify(dh),
    );
    await page.setViewportSize({ width: 390, height: 844 });
    await page.waitForTimeout(150);
    const ph = await page.evaluate(() => {
      const c = document.getElementById("workLine");
      return {
        hs: document.documentElement.scrollWidth - innerWidth,
        cut: c.scrollWidth > c.clientWidth + 1 || c.scrollHeight > c.clientHeight + 1,
        shown: !c.hidden,
      };
    });
    ok(
      "at 390x844 there is no horizontal page scroll and the status line is not truncated",
      ph.hs <= 0 && ph.shown && !ph.cut,
      JSON.stringify(ph),
    );
    await page.setViewportSize({ width: 1400, height: 860 });
    await page.waitForTimeout(150);
    await pick("N2");
    ok(
      "receipt shows Saved and Delivered with times",
      /Saved \d.*Delivered \d/.test(await page.textContent("#cur")),
      await page.textContent("#cur"),
    );
    await pick("N3");

    const btn = await page.$('[data-acceptall="g10"]');
    ok("Accept all offered for opened questions", !!btn, btn ? await btn.textContent() : "");
    await page.locator('[data-acceptall="g10"]').click();
    await page.waitForSelector("#dlg[open]", { timeout: 5000 });
    ok(
      "confirm dialog lists the questions",
      await page.evaluate(
        () =>
          document.getElementById("dlg").open &&
          /N3/.test(document.getElementById("dlgBody").innerText),
      ),
    );
    const nAcc = (await events()).length;
    await page.click("#dlgOk");
    await waitEvents(nAcc + 1);
    await until(
      () =>
        !document.getElementById("dlg").open &&
        /Accepted/.test(document.getElementById("toast")?.textContent || ""),
      null,
      8000,
    );
    const ev2 = await events();
    ok(
      "Accept all saved an accept for N3",
      ev2[ev2.length - 1].id === "N3" && ev2[ev2.length - 1].kind === "accept",
    );

    await page.click('.seg [data-view="rounds"]');
    await until(() => document.querySelectorAll('.sec[data-key^="r:"]').length > 0, null, 4000);
    const secCount = (await page.$$('.sec[data-key^="r:"]')).length;
    const auditBtns = await page.$$("[data-auditround]");
    ok(
      "audit button only on rounds with opened recommended questions",
      auditBtns.length < secCount,
      auditBtns.length + " of " + secCount,
    );
    ok("no audit button while no round has an open recommended question", auditBtns.length === 0);
    await page.evaluate(() => document.querySelector('.qbtn[data-q="N3"]').click());
    await until(() => !!document.querySelector('[data-act="reopen"]'), null, 4000);
    await page.click('[data-act="reopen"]');
    await waitSaved();
    await until(() => !!document.querySelector("[data-auditround]"), null, 8000);
    const ab = await page.$("[data-auditround]");
    const auditRound = ab ? await ab.getAttribute("data-auditround") : "";
    ok(
      "audit button appears for a round with an opened recommended question",
      !!ab && /agents check/.test(ab ? await ab.textContent() : ""),
    );
    if (ab) {
      await page.fill("#note", "before we lock it in");
      await page.waitForTimeout(100);
      await page.locator("[data-auditround]").first().click();
      await page.waitForSelector("#dlg[open]", { timeout: 5000 });
      ok(
        "audit dialog leaves out a question with a typed note and never shows the note",
        await page.evaluate(() => {
          const b = document.getElementById("dlgBody");
          const lo = b.querySelector(".left-out");
          return (
            document.getElementById("dlg").open &&
            !!lo &&
            /they carry a note/.test(lo.innerText) &&
            /N3/.test(lo.innerText) &&
            ![...b.querySelectorAll("li b")].some((x) => x.textContent === "N3") &&
            !/before we lock it in/.test(b.innerText)
          );
        }),
      );
      await page.click("#dlgCancel");
      await until(() => !document.getElementById("dlg").open, null, 4000);
      await page.fill("#note", "");
      await page.waitForTimeout(100);
      await page.locator("[data-auditround]").first().click();
      await page.waitForSelector("#dlg[open]", { timeout: 5000 });
      ok(
        "audit dialog says agents check and commitments stay unconfirmed",
        await page.evaluate(
          () =>
            document.getElementById("dlg").open &&
            /Agents will then check/.test(document.getElementById("dlgBody").innerText) &&
            /Commitments stay unconfirmed/.test(document.getElementById("dlgBody").innerText) &&
            document.getElementById("dlgBody").querySelectorAll("li").length > 0,
        ),
      );
      const na = (await events()).filter((e) => e.kind === "accept-audit").length;
      const nAud = (await events()).length;
      await page.click("#dlgOk");
      await waitEvents(nAud + 1);
      await until(
        () => /Accepted \d/.test(document.getElementById("toast")?.textContent || ""),
        null,
        8000,
      );
      const aud = (await events()).filter((e) => e.kind === "accept-audit");
      ok(
        "audit posts exactly one accept-audit event with the round and items",
        aud.length === na + 1 &&
          aud[aud.length - 1].alt === auditRound &&
          aud[aud.length - 1].items.length > 0 &&
          aud[aud.length - 1].items.every((i) => i.id && typeof i.contentRev === "number"),
        JSON.stringify(aud[aud.length - 1]),
      );
      ok(
        "audit toasts the accepted result",
        /Accepted \d/.test(await page.textContent("#toast")),
        await page.textContent("#toast"),
      );
    }
    await page.click('.seg [data-view="groups"]');
    await until(() => document.querySelectorAll('.sec[data-key^="g:"]').length > 0, null, 4000);

    await page.keyboard.press("w");
    await until(
      () => /All answered/.test(document.querySelector(".done-h")?.textContent || ""),
      null,
      4000,
    );
    ok(
      "completion screen when all are answered",
      /All answered/.test(await page.textContent(".done-h")),
      await page.textContent(".done-h"),
    );
    ok("answer pane hidden on the summary", await page.$eval("#answer", (el) => el.hidden));
    const loose = await page.$$eval("ul.loose li", (els) =>
      els.map((e) => e.innerText.replace(/\s+/g, " ")),
    );
    ok(
      "loose ends listed (mid-sentence notes, unanswered replies)",
      loose.some((t) => /mid-sentence/.test(t)),
      loose.slice(0, 4).join(" | "),
    );
    ok("decision summary table", (await page.$$("table.sum tbody tr")).length >= 18);
    ok("what Claude does next", /What Claude does next/.test(await page.textContent("#dscroll")));
    const n3 = (await events()).length;
    await page.click("[data-wrapup]");
    await until(
      () =>
        !!document.querySelector("dialog#dlg[open]") ||
        /Wrap/i.test(document.getElementById("toast")?.textContent || ""),
      null,
      2000,
    );
    if (await page.$("dialog#dlg[open]")) await page.click("#dlgOk");
    const ev3 = await waitEvents(n3 + 1);
    ok(
      "Wrap up posts one wrapup event",
      ev3.length === n3 + 1 && ev3[ev3.length - 1].kind === "wrapup",
      ev3.length +
        " vs " +
        n3 +
        " " +
        ev3[ev3.length - 1].kind +
        " dlg:" +
        (await page.$eval("#dlg", (d) => d.open + ":" + d.textContent.slice(0, 120))),
    );
    const real = errors.filter((e) => !/status of 409 \(Conflict\)/.test(e));
    ok(
      "zero console errors (besides the browser's network line for the intended 409)",
      real.length === 0,
      errors.join(" | "),
    );
  } catch (e) {
    R.push("ERROR " + e.message.split("\n").slice(0, 3).join(" | ").replace(/\s+/g, " "));
  }
  return R.join("\n");
};
