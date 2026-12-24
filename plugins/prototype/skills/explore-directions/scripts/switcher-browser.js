async (page) => {
  const R = [],
    ok = (name, pass, detail) =>
      R.push(
        (pass ? "PASS " : "FAIL ") +
          name +
          (detail !== undefined ? "  [" + JSON.stringify(detail) + "]" : ""),
      );
  const lines = () =>
    page.evaluate(() =>
      [...document.querySelectorAll(".vs .vs-item")]
        .filter((b) => b.offsetParent !== null)
        .map((b) => {
          const r = document.createRange();
          r.selectNodeContents(b);
          const tops = new Set([...r.getClientRects()].map((x) => Math.round(x.top)));
          return { label: b.textContent, lines: tops.size };
        }),
    );
  const tip = (sel) =>
    page.evaluate((s) => {
      const st = getComputedStyle(document.querySelector(s), "::after");
      return {
        content: st.content,
        shown:
          st.content !== "none" &&
          st.display !== "none" &&
          st.visibility !== "hidden" &&
          Number(st.opacity) > 0,
      };
    }, sel);
  const highlightOffset = () =>
    page.evaluate(() => {
      const h = document.querySelector(".vs-highlight").getBoundingClientRect();
      const c = document.querySelector(".vs-item[aria-current='true']").getBoundingClientRect();
      return {
        dx: Math.round(h.left - c.left),
        dy: Math.round(h.top - c.top),
        dw: Math.round(h.width - c.width),
      };
    });
  const aligned = (m) => Math.abs(m.dx) <= 1 && Math.abs(m.dy) <= 1 && Math.abs(m.dw) <= 1;
  try {
    await page.goto("__FILE__");
    await page.locator(".vs .vs-replay").waitFor({ state: "visible", timeout: 5000 });
    for (const width of [1024, 1440]) {
      await page.setViewportSize({ width, height: 800 });
      const all = await lines();
      const wrapped = all.filter((x) => x.lines !== 1);
      ok(
        `at ${width}px every switcher item, motion controls shown, sits on one line`,
        all.length === 10 && wrapped.length === 0,
        wrapped.length ? wrapped : all.length,
      );
      const bar = await page.evaluate(() => {
        const n = document.querySelector(".vs"),
          b = n.getBoundingClientRect();
        return {
          overflow: n.scrollWidth - n.clientWidth,
          center: Math.round(b.left + b.width / 2),
          right: Math.round(b.right),
          height: Math.round(b.height),
        };
      });
      ok(
        `at ${width}px the bar is one row holding its items without overflow, centered`,
        bar.overflow <= 0 &&
          bar.height <= 40 &&
          Math.abs(bar.center - width / 2) <= 1 &&
          bar.right <= width,
        bar,
      );
    }

    for (const [sel, label] of [
      [".vs-speed", "Motion speed (S)"],
      [".vs-replay", "Replay the variant (R)"],
    ]) {
      ok(`the ${label} tooltip is hidden at rest`, !(await tip(sel)).shown);
      for (
        let i = 0;
        i < 20 &&
        !(await page.evaluate((s) => document.activeElement === document.querySelector(s), sel));
        i++
      )
        await page.keyboard.press("Tab");
      const focused = await tip(sel);
      ok(
        `keyboard focus on the ${label} button shows "${label}"`,
        focused.shown && focused.content === `"${label}"`,
        focused,
      );
      await page.evaluate(() => document.activeElement.blur());
      await page.locator(sel).hover();
      const hovered = await tip(sel);
      ok(
        `hovering the ${label} button shows "${label}"`,
        hovered.shown && hovered.content === `"${label}"`,
        hovered,
      );
      await page.mouse.move(0, 0);
    }

    await page.keyboard.press("s");
    ok(
      "S still steps the motion speed to 0.5×",
      (await page.locator(".vs-speed").textContent()) === "0.5×",
    );
    await page.keyboard.press("2");
    ok(
      "2 still switches to the second variant",
      (await page.locator(".vs-item[aria-current='true']").textContent()) === "B Split board",
    );

    await page.keyboard.press("1");
    await page.setViewportSize({ width: 390, height: 800 });
    const narrow = await lines();
    ok(
      "at 390px every switcher item still sits on one line",
      narrow.length === 10 && narrow.every((x) => x.lines === 1),
      narrow,
    );
    const outside = await page.evaluate(() =>
      [...document.querySelectorAll(".vs .vs-item")]
        .filter((b) => b.offsetParent !== null)
        .map((b) => ({ label: b.textContent, r: b.getBoundingClientRect() }))
        .filter(
          ({ r }) => r.left < 0 || r.right > innerWidth || r.top < 0 || r.bottom > innerHeight,
        )
        .map(({ label, r }) => ({ label, left: Math.round(r.left), right: Math.round(r.right) })),
    );
    const rows = await page.evaluate(() =>
      Math.round(document.querySelector(".vs").getBoundingClientRect().height),
    );
    ok(
      "at 390px the bar wraps onto more rows and every switcher control is inside the viewport",
      rows > 40 && outside.length === 0,
      { rows, outside },
    );
    await page.keyboard.press("4");
    await page.waitForTimeout(400);
    const mark = await highlightOffset();
    ok("at 390px the highlight sits on the current variant", aligned(mark), mark);
    for (const [variant, keys] of [
      ["1", ["ArrowDown", "w", "s"]],
      ["4", ["w", "s"]],
    ]) {
      await page.keyboard.press(variant);
      await page.waitForTimeout(400);
      for (const key of keys) await page.keyboard.press(key);
      await page.waitForTimeout(400);
      const after = await highlightOffset();
      ok(
        `at 390px the highlight stays on variant ${variant} after ${keys.join(", ")} change control labels`,
        aligned(after),
        after,
      );
    }

    await page.setViewportSize({ width: 1440, height: 800 });
    const arrow = (handled) =>
      page.evaluate((h) => {
        const take = (e) => e.preventDefault();
        if (h) document.body.addEventListener("keydown", take);
        document.body.dispatchEvent(
          new KeyboardEvent("keydown", { key: "ArrowRight", bubbles: true, cancelable: true }),
        );
        document.body.removeEventListener("keydown", take);
        return document.querySelector(".vs-item[aria-current='true']").textContent;
      }, handled);
    await page.keyboard.press("1");
    ok(
      "an arrow key the page already handled leaves the variant alone",
      (await arrow(true)) === "A Editorial column",
    );
    await page.keyboard.press("1");
    ok(
      "the same arrow key unhandled steps to the next variant",
      (await arrow(false)) === "B Split board",
    );

    for (const [label, index] of [
      ["a step button", 0],
      ["a variant button", 3],
      ["the current variant's button", 2],
    ]) {
      const button = page.locator(".vs .vs-item").nth(index);
      const look = async () => {
        await page.waitForTimeout(250);
        return button.evaluate((b) => {
          const s = getComputedStyle(b);
          return {
            color: s.color,
            background: s.backgroundColor,
            transform: s.transform,
            scale: s.scale,
          };
        });
      };
      await button.hover();
      const hovered = await look();
      await page.mouse.down();
      const pressed = await look();
      await page.mouse.move(0, 0);
      await page.mouse.up();
      ok(
        `pressing ${label} shifts its color`,
        pressed.color !== hovered.color || pressed.background !== hovered.background,
        { hovered, pressed },
      );
      ok(
        `pressing ${label} does not scale it`,
        pressed.transform === "none" && pressed.scale === "none",
        pressed,
      );
    }

    const view = () =>
      page.evaluate(() => ({
        variants: [...document.querySelectorAll("[data-variant]")]
          .filter((v) => !v.hidden)
          .map((v) => v.dataset.variant)
          .join(),
        current: document.querySelector(".vs-item[aria-current='true']").textContent,
        state: document.querySelector('[data-variant="A"] [data-screen-state]:not([hidden])')
          .dataset.screenState,
        hash: location.hash,
      }));
    const reload = async () => {
      await page.reload();
      await page.locator(".vs .vs-replay").waitFor({ state: "visible", timeout: 5000 });
      return view();
    };
    const reopen = async (hash) => {
      await page.evaluate((h) => history.replaceState(null, "", h || location.pathname), hash);
      return reload();
    };
    let seen = await reopen("");
    ok(
      "with no fragment the first variant and its first state show",
      seen.variants === "A" && seen.state === "full",
      seen,
    );
    await page.keyboard.press("ArrowDown");
    await page.keyboard.press("2");
    seen = await view();
    ok(
      "the fragment names the current variant and state",
      seen.hash === "#vs-variant=B&vs-state=empty",
      seen,
    );
    seen = await reload();
    ok(
      "a reload opens on the variant last shown",
      seen.variants === "B" && seen.current === "B Split board",
      seen,
    );
    await page.keyboard.press("1");
    seen = await view();
    ok(
      "a reload keeps the state last shown",
      seen.variants === "A" && seen.state === "empty",
      seen,
    );
    seen = await reload();
    ok(
      "a reload opens on the variant and state shown together",
      seen.variants === "A" && seen.state === "empty",
      seen,
    );
    seen = await reopen("#vs-variant=Z&vs-state=nope");
    ok(
      "unknown keys in the fragment show the first variant and state",
      seen.variants === "A" && seen.state === "full",
      seen,
    );
    await reopen("#parcels&vs-variant=B");
    await page.keyboard.press("3");
    seen = await view();
    ok(
      "stepping leaves the rest of the fragment alone",
      seen.variants === "C" && seen.hash === "#parcels&vs-variant=C",
      seen,
    );
    await page.evaluate(() => {
      const a = document.createElement("a");
      a.href = "#";
      document.body.append(a);
      a.click();
    });
    await page.waitForTimeout(100);
    seen = await reload();
    ok("a reload after an in-page link keeps the variant", seen.variants === "C", seen);
    await page.evaluate(() => {
      location.hash = "#vs-variant=B";
    });
    await page.waitForTimeout(100);
    seen = await view();
    ok(
      "an address that names another variant shows it",
      seen.variants === "B" && seen.hash === "#vs-variant=B",
      seen,
    );
  } catch (e) {
    R.push("ERROR " + String(e).split("\n")[0]);
  }
  return R.join("\n");
};
