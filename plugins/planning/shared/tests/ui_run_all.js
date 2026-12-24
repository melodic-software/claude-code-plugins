#!/usr/bin/env node
"use strict";
const { loadPlaywright, suite, recorder, until, joinAs } = require("./browser_harness");

const REFUSAL = "None of these requests is still waiting.";
const q = (id, text) => ({
  id,
  text,
  alternatives: [],
  dependsOn: [],
  purpose: "decide",
  format: { kind: "text" },
});

function helpers() {
  window.__showsBeforeAnswer = (act, done, hold = 0) =>
    new Promise((res) => {
      const check = () => {
        try {
          return !!done();
        } catch {
          return false;
        }
      };
      const giveUp = performance.now() + 8000;
      act();
      const tick = () => {
        if (!check())
          return performance.now() > giveUp
            ? res({ shown: false, steady: false })
            : requestAnimationFrame(tick);
        window.__answer();
        const heldUntil = performance.now() + hold;
        const watch = () =>
          performance.now() > heldUntil
            ? res({ shown: true, steady: true })
            : check()
              ? requestAnimationFrame(watch)
              : res({ shown: true, steady: false });
        return hold ? requestAnimationFrame(watch) : res({ shown: true, steady: true });
      };
      tick();
    });
  window.__rows = (texts) =>
    [...document.querySelectorAll(".vf-ibneeds .vf-ritem")]
      .filter((li) => texts.some((t) => li.textContent.includes(t)))
      .map((li) => {
        const run = [...li.querySelectorAll(".vf-acts button")].find(
            (b) => b.textContent === "Run",
          ),
          stat = li.querySelector(".vf-rstat");
        return {
          status: stat && !stat.hidden ? stat.textContent : "",
          runEnabled: !!run && !run.hidden && !run.disabled,
        };
      });
  window.__runAll = () =>
    [...document.querySelectorAll("button")].find((b) => b.textContent.startsWith("Run all shown"));
  window.__started = (texts) =>
    texts.every(
      (t) => window.Core.state.requests.find((r) => r.text === t)?.status === "running",
    ) &&
    window.__rows(texts).every((r) => !r.runEnabled) &&
    Object.is(window.__runAll()?.hidden, true);
  window.__waiting = (texts) => {
    const rows = window.__rows(texts);
    return (
      rows.length === texts.length &&
      rows.every((r) => !r.status && r.runEnabled) &&
      Object.is(window.__runAll()?.hidden, false)
    );
  };
}

async function main() {
  const pw = loadPlaywright();
  if (!pw) {
    console.log("SKIP: ui_run_all.js needs playwright-core (npm ci, or playwright-cli on PATH)");
    return 0;
  }
  let browser;
  try {
    browser = await pw.chromium.launch();
  } catch (e) {
    console.log(`SKIP: no Chromium to launch (${String(e.message).split("\n")[0]})`);
    return 0;
  }
  const s = suite("ui_run_all"),
    { ok } = s,
    rec = recorder(browser);
  try {
    const A = await s.start("runall");
    s.apply(A.dir, [
      { op: "set-title", title: "Run all checks" },
      {
        op: "open-round",
        questions: [q("Q1", "Where should we go?"), q("Q2", "When should we go?")],
      },
    ]);
    const owner = await rec.open(A.ownerUrl, { init: { fn: helpers } });
    await until(owner, () => window.Core.snapshot()?.me?.role === "owner");
    const ask = async (name, qid, text) => {
      const p = await rec.open(A.localUrl);
      await joinAs(p, name);
      await p.evaluate(([qq, t]) => window.Core.request(qq, "ask", t), [qid, text]);
    };
    const BO = "Bo asks about places",
      CY = "Cy asks about dates",
      DI = "Di asks again",
      EV = "Ev asks once more";
    await ask("Bo", "Q1", BO);
    await ask("Cy", "Q2", CY);
    await ask("Di", "Q1", DI);
    await ask("Ev", "Q2", EV);
    await until(
      owner,
      () => (window.Core.state.requests || []).filter((r) => r.status === "pending").length === 4,
    );
    await owner.click(".vf-bell");
    await owner.click(".vf-ixtabs [data-k=needs]");
    const shown = (texts) => until(owner, (t) => window.__waiting(t), texts);
    ok(
      "the queue lists the waiting requests, each with Run, and Run all shown",
      await shown([BO, CY, DI, EV]),
      await owner.evaluate((t) => JSON.stringify(window.__rows(t)), [BO, CY, DI, EV]),
    );
    let answer, answered;
    await owner.exposeFunction("__answer", () => answer());
    await owner.route("**/api/request/act", async (route) => {
      await answered;
      await route.continue().catch(() => {});
    });
    const showsBeforeAnswer = async (what, act, arg) => {
      answered = new Promise((r) => {
        answer = r;
      });
      const r = await owner.evaluate(act, arg);
      answer();
      ok(`${what} before the server answers, and stays so`, r.shown && r.steady, JSON.stringify(r));
    };

    await owner.route(
      "**/api/request/act",
      async (route) => {
        await answered;
        await route
          .fulfill({
            status: 409,
            contentType: "application/json",
            body: JSON.stringify({
              ok: false,
              error: "wrong-status",
              message: REFUSAL,
              status: "not-pending",
            }),
          })
          .catch(() => {});
      },
      { times: 1 },
    );
    await showsBeforeAnswer(
      "a refused Run all still shows every request running and hides Run all",
      (t) =>
        window.__showsBeforeAnswer(
          () => window.__runAll().click(),
          () => window.__started(t),
        ),
      [BO, CY, DI, EV],
    );
    ok(
      "then the rows roll back to waiting, Run all comes back, and the refusal shows",
      await until(
        owner,
        ([t, msg]) =>
          window.__waiting(t) &&
          (document.querySelector(".vf-toast")?.textContent || "").includes(msg),
        [[BO, CY, DI, EV], REFUSAL],
      ),
      await owner.evaluate(
        (t) =>
          `${JSON.stringify(window.__rows(t))} | ${document.querySelector(".vf-toast")?.textContent}`,
        [BO, CY, DI, EV],
      ),
    );
    ok(
      "  and nothing ran on the server",
      await owner.evaluate(() =>
        window.Core.snapshot().requests.every((r) => r.status.kind === "pending"),
      ),
    );

    await showsBeforeAnswer(
      "one row's Run shows that request running, its row gone from Needs you",
      (t) =>
        window.__showsBeforeAnswer(
          () =>
            [...document.querySelectorAll(".vf-ibneeds .vf-ritem")]
              .find((li) => li.textContent.includes(t))
              .querySelector(".vf-acts button.vf-btn-primary")
              .click(),
          () =>
            window.__started([t]) ||
            (window.Core.state.requests.find((r) => r.text === t)?.status === "running" &&
              !window.__rows([t]).length),
          2000,
        ),
      DI,
    );
    ok(
      "  and the server has it running",
      await until(
        owner,
        (t) => window.Core.snapshot().requests.find((r) => r.text === t)?.status.kind === "running",
        DI,
      ),
    );

    await until(owner, (t) => window.__waiting(t), [BO, CY, EV]);
    await showsBeforeAnswer(
      "Run all shows every started request running and hides Run all",
      (t) =>
        window.__showsBeforeAnswer(
          () => window.__runAll().click(),
          () => window.__started(t),
          3000,
        ),
      [BO, CY, EV],
    );
    ok(
      "  and the server has all of them running",
      await until(owner, () =>
        window.Core.snapshot().requests.every((r) => r.status.kind === "running"),
      ),
      await owner.evaluate(() =>
        window.Core.snapshot()
          .requests.map((r) => r.status.kind)
          .join(),
      ),
    );
    ok(
      "  and Run all stays hidden with nothing waiting",
      await owner.evaluate(() => Object.is(window.__runAll()?.hidden, true)),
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
