#!/usr/bin/env node
"use strict";
const fs = require("node:fs");
const path = require("node:path");
const { loadPlaywright, suite, recorder, until, settled, joinAs } = require("./browser_harness");

const web = path.resolve(__dirname, "..", "web");
const DEVICES = [
  ["iPhone 13", 460, "webkit"],
  ["iPhone 15", 470, "webkit"],
  ["Pixel 7", 520, "chromium"],
];
const TEXT = {
  answer: "What should the new checkout keep?",
  choice: "Which payment method by default?",
  locked: "Which currency do we show?",
  answered: "What worries you about checkout?",
};
const q = (id, text, format) => ({
  id,
  text,
  alternatives: [],
  dependsOn: [],
  purpose: "decide",
  format,
});
const LONG = "Dictated text keeps going and going with no stop in sight ".repeat(40).slice(0, 2000);
const WORD = "x".repeat(300);

async function main() {
  const pw = loadPlaywright();
  if (!pw) {
    console.log("SKIP: ui_inputs.js needs playwright-core (npm ci, or playwright-cli on PATH)");
    return 0;
  }
  let chromium;
  try {
    chromium = await pw.chromium.launch();
  } catch (e) {
    console.log(`SKIP: no Chromium to launch (${String(e.message).split("\n")[0]})`);
    return 0;
  }
  let webkit = null;
  try {
    webkit = await pw.webkit.launch();
  } catch {
    console.log(
      "NOTE: WebKit cannot launch on this machine; the iPhone profiles run in Chromium with the same device profile",
    );
  }
  const s = suite("ui_inputs"),
    { ok } = s;
  const recs = [recorder(chromium), ...(webkit ? [recorder(webkit)] : [])];
  try {
    const A = await s.start("inputs");
    s.apply(A.dir, [
      { op: "set-title", title: "Input checks" },
      {
        op: "open-round",
        questions: [
          q("Q1", TEXT.answer, { kind: "text" }),
          q("Q2", TEXT.choice, {
            kind: "choice",
            options: [
              { id: "opt-1", label: "Card" },
              { id: "opt-2", label: "Saved method" },
            ],
          }),
          q("Q3", TEXT.locked, {
            kind: "choice",
            options: [
              { id: "opt-1", label: "Euro" },
              { id: "opt-2", label: "Dollar" },
            ],
          }),
          q("Q4", TEXT.answered, { kind: "text" }),
        ],
      },
    ]);
    const owner = await recs[0].open(A.ownerUrl);
    await until(owner, () => window.Core.snapshot()?.me?.role === "owner");
    await owner.evaluate(() => window.Core.lock("Q3", "opt-1"));
    const served = await owner.evaluate(() => fetch("/harness.html").then((r) => r.status));
    ok(
      "the server does not serve web/harness.html (it is not on the allowlist)",
      served === 404,
      served,
    );

    const files = {
      "/harness.html": [path.join(web, "harness.html"), "text/html"],
      "/harness-open.js": [path.join(__dirname, "harness-open.js"), "text/javascript"],
    };
    const csp =
      "default-src 'self'; img-src 'self' data:; frame-src 'self'; connect-src 'self'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'";
    const serveHarness = (ctx) =>
      ctx.route(
        (u) => u.pathname in files,
        (route) => {
          const [f, type] = files[new URL(route.request().url()).pathname];
          return route.fulfill({
            status: 200,
            contentType: type,
            headers: { "Content-Security-Policy": csp },
            body: fs.readFileSync(f),
          });
        },
      );

    const runs = [
      ...DEVICES.map(([d, h, engine]) => ({
        label: d,
        engine,
        ctx: { ...pw.devices[d], viewport: { width: pw.devices[d].viewport.width, height: h } },
      })),
      {
        label: "desktop 1440x900",
        engine: "chromium",
        ctx: { viewport: { width: 1440, height: 900 } },
      },
    ];
    for (const run of runs) {
      const rec = run.engine === "webkit" && webkit ? recs[1] : recs[0];
      const { defaultBrowserType: _, ...ctx } = run.ctx;
      const joined = await rec.open(A.localUrl, { context: ctx });
      await serveHarness(joined.context());
      await joinAs(joined, `Ina ${run.label}`);
      await joined.evaluate(() => window.Core.answerCiting("Q4", "My first answer", []));
      const page = await rec.openIn(joined.context(), new URL("/harness.html", A.localUrl).href);
      await joined.close();
      if (
        !(await until(page, () => !!window.Harness && !!window.Core?.snapshot()?.me, null, 10000))
      ) {
        ok(`${run.label}: the harness loads`, false, "no Harness");
        continue;
      }
      const names = await page.evaluate(() => window.Harness.surfaces);
      for (const name of names) {
        let sel;
        try {
          sel = await page.evaluate(([n, t]) => window.Harness.open(n, t), [name, TEXT]);
        } catch (e) {
          ok(`${run.label}, ${name}: the surface opens`, false, String(e.message).split("\n")[0]);
          continue;
        }
        for (const [what, text] of [
          ["2000 typed characters", LONG],
          ["a pasted 300-character word", WORD],
        ]) {
          await page.evaluate((f) => {
            const el = document.querySelector(f);
            el.focus();
            el.value = "";
            el.dispatchEvent(new Event("input", { bubbles: true }));
          }, sel.field);
          await page.keyboard.insertText(text);
          const still = await settled(page, { rects: true });
          const bad = (still ? [] : ["the page did not hold still"]).concat(
            await page.evaluate(
              ([f, sendSel]) => {
                const out = [],
                  el = document.querySelector(f),
                  vv = window.visualViewport,
                  T = 0.5;
                const se = document.scrollingElement,
                  app = document.getElementById("app");
                if (se.scrollWidth > innerWidth + 1 || app.scrollWidth > app.clientWidth + 1)
                  out.push(
                    `page overflows sideways (${se.scrollWidth}/${app.scrollWidth} > ${innerWidth})`,
                  );
                if (el.tagName === "TEXTAREA" && el.scrollWidth > el.clientWidth + 1)
                  out.push(`field content ${el.scrollWidth} wider than ${el.clientWidth}`);
                if (document.activeElement !== el) out.push("field lost focus");
                if (el.selectionEnd !== el.value.length) out.push("caret not at the end");
                const cs = getComputedStyle(el),
                  padB = parseFloat(cs.paddingBottom),
                  padR = parseFloat(cs.paddingRight);
                const left =
                  el.tagName === "TEXTAREA"
                    ? el.scrollHeight - el.scrollTop - el.clientHeight - padB
                    : el.scrollWidth - el.scrollLeft - el.clientWidth - padR;
                if (left > 2) out.push(`caret scrolled out of view (${left.toFixed(0)} px below)`);
                const r = el.getBoundingClientRect(),
                  top = vv.offsetTop,
                  bottom = vv.offsetTop + vv.height;
                if (
                  r.top < top - T ||
                  r.bottom > bottom + T ||
                  r.left < -T ||
                  r.right > vv.width + T
                )
                  out.push(
                    `field ${r.left.toFixed(1)},${r.top.toFixed(1)}..${r.right.toFixed(1)},${r.bottom.toFixed(1)} not inside the visual viewport 0,${top}..${vv.width},${bottom}`,
                  );
                for (const [x, y] of [
                  [r.left + 3, r.top + 3],
                  [r.right - 3, r.top + 3],
                  [r.left + 3, r.bottom - 3],
                  [r.right - 3, r.bottom - 3],
                ]) {
                  const hit = document.elementFromPoint(x, y);
                  if (hit && hit !== el && !el.contains(hit))
                    out.push(
                      `corner ${x.toFixed(0)},${y.toFixed(0)} is covered by ${hit.tagName.toLowerCase()}.${String(hit.className).split(" ")[0]}`,
                    );
                }
                const b = document.querySelector(sendSel);
                if (!b || !b.getClientRects().length)
                  out.push(`no visible send control ${sendSel}`);
                else {
                  const br = b.getBoundingClientRect(),
                    svg = [...b.querySelectorAll("svg")].find((x) => x.getClientRects().length);
                  let cr;
                  if (svg) cr = svg.getBoundingClientRect();
                  else {
                    const rg = document.createRange();
                    rg.selectNodeContents(b);
                    cr = [...rg.getClientRects()].find((x) => x.width > 0);
                  }
                  if (cr) {
                    const dx = (cr.left + cr.right) / 2 - (br.left + br.right) / 2,
                      dy = (cr.top + cr.bottom) / 2 - (br.top + br.bottom) / 2;
                    if (Math.abs(dx) > T || (svg && Math.abs(dy) > T))
                      out.push(
                        `send control's ${svg ? "icon" : "label"} off center by ${dx.toFixed(2)}, ${dy.toFixed(2)}`,
                      );
                  }
                }
                return out;
              },
              [sel.field, sel.send],
            ),
          );
          ok(`${run.label}, ${name}, ${what}`, bad.length === 0, bad.join("; "));
          if (bad.length && process.env.UI_INPUTS_SHOTS)
            await page.screenshot({
              path: path.join(
                process.env.UI_INPUTS_SHOTS,
                `${run.label}-${name}-${what.length}.png`.replace(/\s+/g, "_"),
              ),
            });
        }
        await page.evaluate((f) => {
          const el = document.querySelector(f);
          el.value = "";
          el.dispatchEvent(new Event("input", { bubbles: true }));
        }, sel.field);
      }
    }
    ok(
      "no page broke the server's CSP",
      (await Promise.all(recs.map((r) => r.cspViolations()))).flat().length === 0,
    );
    const errs = recs.flatMap((r) => r.errors).filter((m) => !/Failed to load resource/.test(m));
    ok("no page error or console error", !errs.length, errs.slice(0, 3).join(" | "));
    const too = recs.flatMap((r) => r.too);
    ok("no request was answered 429 (slow down)", !too.length, too.slice(0, 5).join(", "));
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
    if (webkit) await webkit.close();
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
