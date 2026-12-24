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
  const text = async (s) => (await page.textContent(s).catch(() => "")) || "";
  const until = (fn, timeout, arg = null) =>
    page.waitForFunction(fn, arg, { timeout }).then(
      () => true,
      () => false,
    );
  const focused = () =>
    page.evaluate(() => {
      const a = document.activeElement;
      return a.name === "choice" ? "radio " + a.value : a.id || a.tagName;
    });
  const labels = () => page.$$eval("#choices .choice b", (els) => els.map((e) => e.textContent));
  const pick = async (id) => {
    const q = '.qbtn[data-q="' + id + '"]',
      b = ".rail-list " + q;
    const selected = () =>
      until(
        (want) => (document.querySelector('.qbtn[aria-current="true"]') || {}).dataset?.q === want,
        4000,
        id,
      );
    await until((s) => !!document.querySelector(s), 8000, b);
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
        await selected();
        return;
      }
    }
    await page.click(b);
    await selected();
  };
  const nudgeVisible = () =>
    page.evaluate(() => {
      Object.defineProperty(document, "visibilityState", {
        configurable: true,
        get: () => "visible",
      });
      document.dispatchEvent(new Event("visibilitychange"));
    });
  const patched = (change) => async (route) => {
    const res = await route.fetch(),
      body = await res.json();
    change(body);
    await route.fulfill({ response: res, json: body });
  };
  const setMeta = (body, fields) => {
    body.questions.meta = { ...body.questions.meta, ...fields };
  };
  const setE1 = (body, fields) =>
    Object.assign(
      body.questions.questions.find((q) => q.id === "E1"),
      fields,
    );
  try {
    await page.setViewportSize({ width: 1400, height: 860 });
    await page.goto(base);
    await page.waitForSelector(".qbtn", { state: "attached" });
    await page.evaluate(() => localStorage.clear());
    await page.reload();
    await page.waitForSelector(".qbtn", { state: "attached" });
    await page.waitForTimeout(400);

    await page.selectOption("#filter", "pending");
    await page.waitForTimeout(200);
    const pendingEmpty = await text("#railList");
    ok(
      "the Pending filter's empty state says what Pending means",
      /No questions match this filter\. Pending means waiting on research/.test(pendingEmpty),
      pendingEmpty.replace(/\s+/g, " ").slice(0, 200),
    );
    await page.selectOption("#filter", "all");
    await page.waitForTimeout(200);

    ok(
      "a data dir without meta.emojiMarkers leads the question title with the question anchor",
      (await text("#qhead")).startsWith("❓ "),
      await text("#qhead"),
    );

    ok(
      "a data dir without meta.ledgerSync shows no ledger line",
      await page.evaluate(() => document.getElementById("ledgerLine").hidden),
    );
    const withLedger = (sync) =>
      patched((body) => {
        setMeta(body, { ledgerSync: sync });
        setE1(body, { commits: ["Cache the lockfile", "Prune weekly"] });
        body.responses.responses = Object.assign({}, body.responses.responses, {
          E1: { decision: "accept", updatedAt: "2026-01-01T00:00:00Z", seq: 1 },
        });
      });
    await page.route("**/api/state", withLedger({ rev: 7, rows: ["Q2"] }));
    await nudgeVisible();
    const drifted = await until(
      () => /^Ledger: 1 row out of sync$/.test(document.getElementById("ledgerLine").textContent),
      8000,
    );
    ok(
      "a ledger that disagrees on one row reads Ledger: 1 row out of sync in the header",
      drifted && !(await page.evaluate(() => document.getElementById("ledgerLine").hidden)),
      await text("#ledgerLine"),
    );
    const chip = await text('.rail-list .qbtn[data-q="E1"] .chip.s-accept');
    ok(
      "an accepted row with two unticked commitments reads Accepted, 2 to confirm on the rail",
      chip === "Accepted, 2 to confirm",
      chip,
    );
    const meterTitle = await page.getAttribute("#assumeCount", "title");
    ok(
      "the meter's to-confirm count names the accepted row and its unticked commitments",
      /E1 accepted, 2 to confirm/.test(meterTitle || ""),
      meterTitle,
    );
    await page.unroute("**/api/state");
    await page.route("**/api/state", withLedger({ rev: 8, rows: [] }));
    await nudgeVisible();
    const matched = await until(
      () => /^Ledger in sync, rev 8$/.test(document.getElementById("ledgerLine").textContent),
      8000,
    );
    ok("a ledger that matches reads Ledger in sync, rev 8", matched, await text("#ledgerLine"));
    await page.unroute("**/api/state");
    await nudgeVisible();
    await page.waitForTimeout(400);

    const SHA = "0123456789abcdef0123456789abcdef01234567",
      BLOB = (p) => "https://github.com/o/r/blob/" + SHA + "/" + p;
    const withPaths = (commit) =>
      patched((body) => {
        setMeta(body, { repo: "o/r", ...(commit ? { commit } : {}) });
        setE1(body, {
          recommendation: "Yes, per plugins/rec.py:12.",
          commits: ["Keep docs/commit.md current"],
          alternatives: [
            { key: "a", text: "No, see lib/alt.js" },
            { key: "b", text: "Only on main" },
          ],
        });
      });
    const pathLinks = () =>
      page.evaluate(() => {
        const hrefs = (e) =>
          e ? [...e.querySelectorAll("a")].map((a) => a.getAttribute("href")) : null;
        return {
          rec: hrefs(
            [...document.querySelectorAll("#choices .choice .t")].find((t) =>
              /plugins\/rec\.py/.test(t.textContent),
            ),
          ),
          commit: hrefs(document.querySelector(".crow label")),
          alt: hrefs(
            [...document.querySelectorAll(".alts .alt")].find((a) =>
              /lib\/alt\.js/.test(a.textContent),
            ),
          ),
        };
      });
    await page.route("**/api/state", withPaths(SHA));
    await nudgeVisible();
    await pick("E1");
    await until(() => !!document.querySelector('.alts .alt a[href*="/blob/"]'), 8000);
    const pinned = await pathLinks();
    ok(
      "with meta.commit, a path in the recommendation, a commitment and an alternative links to the file at that commit",
      JSON.stringify(pinned) ===
        JSON.stringify({
          rec: [BLOB("plugins/rec.py") + "#L12"],
          commit: [BLOB("docs/commit.md")],
          alt: [BLOB("lib/alt.js")],
        }),
      JSON.stringify(pinned),
    );
    await page.unroute("**/api/state");
    await page.route("**/api/state", withPaths(""));
    await nudgeVisible();
    await until(
      () =>
        !document.querySelector('a[href*="/blob/"]') &&
        /docs\/commit\.md/.test(document.body.textContent),
      8000,
    );
    const unpinned = await pathLinks();
    ok(
      "  with no meta.commit, the same paths stay plain text",
      JSON.stringify(unpinned) === JSON.stringify({ rec: [], commit: [], alt: [] }),
      JSON.stringify(unpinned),
    );
    await page.unroute("**/api/state");
    await nudgeVisible();
    await page.waitForTimeout(400);

    const lightning = patched((body) => {
      setMeta(body, { style: "lightning" });
      setE1(body, {
        major: true,
        commits: ["Cache the lockfile", "Prune weekly"],
        basis:
          "Every run downloads the same 2 GB today.\nFlips if: the cache misses more than half the time.",
      });
    });
    const liteCard = () =>
      page.evaluate(() => ({
        lite: document.querySelector("#lite .lite-rec")?.textContent ?? null,
        lines: [...document.querySelectorAll("#lite .lite-line")].map((p) => p.textContent),
        toggle: document.getElementById("liteToggle")?.textContent ?? null,
        rec: !!document.querySelector(".recbox"),
        discl: !!document.getElementById("discl"),
        commits: document.querySelectorAll(".crow").length,
        choices: document.querySelectorAll("#choices .choice").length,
      }));
    await page.route("**/api/state", lightning);
    await nudgeVisible();
    await pick("E1");
    await until(() => !!document.querySelector("#lite"), 8000);
    let lc = await liteCard();
    ok(
      "lightning: a major question's short card reads (major), the bold answer, its basis after a dash and the other options' letters",
      lc.lite ===
        "(major) Yes - Every run downloads the same 2 GB today (or: a No, b Only on main)",
      JSON.stringify(lc),
    );
    ok(
      "  its Flips if line stands on its own and each commitment keeps its own row",
      JSON.stringify(lc.lines) ===
        JSON.stringify(["Flips if: the cache misses more than half the time."]) && lc.commits === 2,
      JSON.stringify(lc),
    );
    ok(
      "  the recommendation block and the Why and Details tabs fold away while the answer choices stay",
      !lc.rec && !lc.discl && lc.choices > 0 && lc.toggle === "Show all of E1",
      JSON.stringify(lc),
    );
    await page.click("#liteToggle");
    await page.waitForTimeout(200);
    lc = await liteCard();
    ok(
      "Show all of E1 expands it to the full card",
      lc.lite === null && lc.rec && lc.discl && lc.toggle === "Show the short card",
      JSON.stringify(lc),
    );
    await page.click("#liteToggle");
    await page.waitForTimeout(200);
    ok("  and Show the short card folds it again", (await liteCard()).lite !== null);
    await pick("E2");
    lc = await liteCard();
    ok(
      "a withheld question's short card says Withheld and why, with no options",
      lc.lite === "Withheld - a load test on the shared build pool would settle it.",
      JSON.stringify(lc),
    );
    await page.unroute("**/api/state");
    await nudgeVisible();
    await page.waitForTimeout(400);
    ok(
      "without meta.style the page shows the full card and no short-card control",
      await until(
        () =>
          !document.getElementById("liteToggle") && !!document.querySelector(".recbox, .blk h4"),
        8000,
      ),
    );

    await pick("E1");
    await page.focus('#choices input[value="1"]');
    await page.keyboard.press("ArrowDown");
    await page.waitForTimeout(150);
    const f2 = await focused(),
      a2 = await text(".choice.armed b");
    ok(
      "ArrowDown onto Accept with note keeps focus on that radio, not the note box",
      f2 === "radio 2" && a2 === "Accept with note",
      f2 + " / " + a2,
    );
    await page.keyboard.press("ArrowDown");
    await page.waitForTimeout(150);
    const f3 = await focused(),
      a3 = await text(".choice.armed b");
    ok(
      "a second ArrowDown arms the next row and keeps focus on its radio",
      f3 === "radio 3" && a3 === "(a)",
      f3 + " / " + a3,
    );
    await page.click('#choices .choice:has(input[value="5"])');
    await page.waitForTimeout(150);
    ok(
      "a pointer pick of Own answer still focuses the note box",
      (await focused()) === "note",
      await focused(),
    );

    await page.keyboard.press("Escape");
    await page.focus('.seg [data-view="rounds"]');
    const ring = await page.evaluate(() => {
      const b = document.querySelector('.seg [data-view="rounds"]'),
        s = getComputedStyle(b);
      return {
        visible: b.matches(":focus-visible"),
        offset: parseFloat(s.outlineOffset),
        width: parseFloat(s.outlineWidth),
        overflow: getComputedStyle(b.parentElement).overflow,
      };
    });
    ok(
      "a focused View button draws its whole ring inside the clipped frame",
      ring.visible &&
        ring.width > 0 &&
        (ring.overflow !== "hidden" || ring.offset + ring.width <= 0),
      JSON.stringify(ring),
    );

    await pick("E2");
    const l2 = await labels();
    ok(
      "a withheld question shows no Rec, Accept with note or Hedged row, and keeps Someone else decides",
      !l2.some((l) => /^(Rec|Accept with note|Hedged)$/.test(l)) &&
        l2.includes("Own answer") &&
        l2.includes("Defer") &&
        l2.includes("Someone else decides"),
      l2.join(", "),
    );
    ok(
      "its recommendation block reads Recommendation withheld",
      /^Recommendation withheld$/.test((await text(".blk h4")).trim()),
      await text(".blk h4"),
    );
    await page.click("#qhead");
    await page.keyboard.press("a");
    await page.waitForTimeout(150);
    ok("key a arms nothing on a withheld question", !(await page.$(".choice.armed")));
    const all = await text('.sec[data-key="g:base"] [data-acceptall]');
    ok(
      "Accept all counts the recommended question and leaves the withheld one out",
      all === "Accept all (1)",
      all,
    );

    await pick("E1");
    await page.click('#choices .choice:has(input[value="3"])');
    await page.waitForTimeout(150);
    await page.evaluate(() => {
      const dt = new DataTransfer();
      dt.setData("text/plain", "dictated words");
      document.activeElement.dispatchEvent(
        new ClipboardEvent("paste", { clipboardData: dt, bubbles: true, cancelable: true }),
      );
    });
    await page.waitForTimeout(150);
    ok(
      "text pasted with a radio focused goes into the note box, which takes focus",
      (await page.inputValue("#note")) === "dictated words" && (await focused()) === "note",
      (await page.inputValue("#note")) + " / " + (await focused()),
    );
    await page.keyboard.press("Escape");

    await page.context().setOffline(true);
    await nudgeVisible();
    const off = await until(
      () => /^Connection lost/.test(document.getElementById("pill").textContent),
      8000,
    );
    await page.waitForTimeout(200);
    const shut = await page.evaluate(() => ({
      radios: [...document.querySelectorAll("#choices input")].every((r) => r.disabled),
      save: document.querySelector("[data-save]").disabled,
      talk: [
        ...document.querySelectorAll('#talkRow [data-act="rephrase"], #talkRow [data-research]'),
      ].every((b) => b.disabled),
      hint: document.getElementById("saveHint").textContent,
    }));
    ok(
      "offline, the radios, Save, Rephrase and Research are disabled and the dock says why",
      off &&
        shut.radios &&
        shut.save &&
        shut.talk &&
        /^Not connected\. Your draft is kept/.test(shut.hint),
      JSON.stringify(shut),
    );
    ok(
      "offline, the pasted draft stays in the note box",
      (await page.inputValue("#note")) === "dictated words",
    );
    await page.context().setOffline(false);
    await nudgeVisible();
    const back = await until(
      () => !/^Connection lost/.test(document.getElementById("pill").textContent),
      10000,
    );
    await page.waitForTimeout(200);
    const open = await page.evaluate(() => ({
      radios: [...document.querySelectorAll("#choices input")].every((r) => !r.disabled),
      hint: document.getElementById("saveHint").textContent,
    }));
    ok(
      "back online, the radios are enabled again",
      back && open.radios && !/Not connected/.test(open.hint),
      JSON.stringify(open),
    );

    await page.route(
      "**/api/state",
      patched((body) => {
        body.instance = "restarted-" + body.instance;
      }),
    );
    await nudgeVisible();
    const restarted = await until(
      () => /^Server restarted/.test(document.getElementById("pill").textContent),
      8000,
    );
    await page.waitForTimeout(200);
    const gone = await page.evaluate(() => ({
      radios: [...document.querySelectorAll("#choices input")].every((r) => r.disabled),
      save: document.querySelector("[data-save]").disabled,
      hint: document.getElementById("saveHint").textContent,
    }));
    ok(
      "after a server restart, the radios and Save are disabled and the dock says to reload",
      restarted && gone.radios && gone.save && /^The server restarted\. Reload/.test(gone.hint),
      JSON.stringify(gone),
    );
    await page.unroute("**/api/state");
  } catch (e) {
    R.push("ERROR " + e.message.split("\n").slice(0, 3).join(" | "));
  }
  await page.context().setOffline(false);
  const real = errors.filter(
    (e) => !/ERR_INTERNET_DISCONNECTED|ERR_CONNECTION_(REFUSED|RESET)/.test(e),
  );
  ok(
    "zero console errors (besides the network lines for the offline step)",
    real.length === 0,
    errors.join(" | "),
  );
  return R.join("\n");
};
