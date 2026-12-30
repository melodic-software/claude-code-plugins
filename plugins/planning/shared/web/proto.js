(() => {
  const Core = window.Core;
  const qid = (location.pathname.match(/^\/proto\/(Q[1-9][0-9]{0,5})$/) || [])[1] || "";
  const E = Core.el;
  const btn = (cls, text) => {
    const b = E("button", cls, text);
    b.type = "button";
    return b;
  };
  const STEP = "[a-z][a-z0-9]{0,15}(?:-[a-z0-9]{1,15}){0,3}(?::nth-of-type\\([1-9][0-9]{0,3}\\))?";
  const SELECTOR = new RegExp(`^${STEP}(?: > ${STEP}){0,31}$`);
  const okRect = (r) =>
    !!r &&
    typeof r === "object" &&
    ["x", "y", "w", "h"].every(
      (k) => typeof r[k] === "number" && Number.isFinite(r[k]) && r[k] >= 0,
    ) &&
    r.w > 0 &&
    r.h > 0 &&
    r.x + r.w <= 100 &&
    r.y + r.h <= 100;
  const WHOLE = { x: 0, y: 0, w: 100, h: 100 };
  const views = Core.viewsOf;
  const hashParams = () => new URLSearchParams(location.hash.slice(1));
  const params = hashParams();
  const ui = {
    variant: params.get("v") || "",
    view: "",
    with: params.get("with") || "",
    annotate: false,
    draft: null,
    active: params.get("n") || "",
    ready: false,
    pinsKey: "",
    liveErr: "",
  };
  Core.context = () => ({ view: "prototype" });

  const root = document.getElementById("app");
  const top = E("header", "vp-top");
  const brandNode = document.querySelector("#rv-brand-slot > .rv-brand");
  const back = E("a", "vf-btn vf-btn-ghost vf-btn-sm vp-back", "Back to the questions");
  const title = E("h1", "vp-title");
  const live = E("span", "vp-live");
  live.setAttribute("role", "status");
  if (brandNode) top.append(brandNode);
  top.append(back, title, live);
  const bar = E("div", "vp-bar");
  const tabs = E("div", "vp-tabs");
  tabs.setAttribute("role", "tablist");
  tabs.setAttribute("aria-label", "Variants");
  const annotateBtn = btn("vf-btn vf-btn-ghost vp-annotate", "Annotate");
  annotateBtn.setAttribute("aria-pressed", "false");
  const chooseBtn = btn("vf-btn vf-btn-primary vp-choose");
  const look = E("p", "vp-look");
  const lookQ = E("span", "vp-look-q");
  const lookV = E("span", "vp-look-v");
  look.append(lookQ, lookV);
  const viewSeg = E("div", "vp-viewseg");
  viewSeg.setAttribute("role", "group");
  viewSeg.setAttribute("aria-label", "Views of this variant");
  const snapBtn = btn("vf-seg-btn vp-viewbtn", "HTML snapshot");
  const shotsBtn = btn("vf-seg-btn vp-viewbtn", "Screenshots");
  snapBtn.dataset.view = "snapshot";
  shotsBtn.dataset.view = "shots";
  viewSeg.append(snapBtn, shotsBtn);
  const liveBox = E("div", "vp-livebox");
  liveBox.setAttribute("role", "group");
  liveBox.setAttribute("aria-label", "Live prototype");
  liveBox.hidden = true;
  bar.append(look, liveBox, tabs, viewSeg, E("span", "vf-spacer"), annotateBtn, chooseBtn);
  const hint = E("p", "vp-hint");
  hint.id = "vp-hint";
  const body = E("div", "vp-body");
  const stage = E("section", "vp-stage");
  stage.id = "vp-stage";
  stage.setAttribute("role", "tabpanel");
  const capText = () => E("span", "vp-pane-cap-t");
  const cmpPane = E("figure", "vp-pane vp-pane-cmp");
  const cmpCap = E("figcaption", "vp-pane-cap");
  const cmpView = E("div", "vp-view");
  const cmpClose = btn("vf-btn vf-btn-ghost vf-btn-sm vp-cmp-close", "Close side by side");
  cmpCap.append(capText(), cmpClose);
  cmpPane.append(cmpCap, cmpView);
  cmpPane.hidden = true;
  const mainPane = E("div", "vp-pane vp-pane-main");
  const mainCap = E("p", "vp-pane-cap");
  const mainView = E("div", "vp-view");
  mainCap.append(capText());
  mainCap.hidden = true;
  mainPane.append(mainCap, mainView);
  stage.append(cmpPane, mainPane);
  const side = E("aside", "vp-side");
  side.setAttribute("aria-label", "Notes");
  const qText = E("p", "vp-qtext");
  const offNote = E("p", "vp-offnote");
  offNote.hidden = true;
  const versNav = E("nav", "vp-versions");
  const versH = E("h2", "vf-h2 vp-versions-h");
  const versList = E("ol", "vp-vers");
  versNav.append(versH, versList);
  versNav.hidden = true;
  const composer = E("form", "vp-composer");
  composer.hidden = true;
  composer.setAttribute("aria-label", "New note");
  const where = E("p", "vp-where");
  const ta = E("textarea", "vf-ta vp-ta");
  ta.id = "vp-note";
  ta.rows = 3;
  ta.maxLength = 2000;
  ta.setAttribute("aria-label", "Your note");
  ta.placeholder = "What do you think of this part?";
  const err = E("p", "vp-err");
  err.setAttribute("role", "alert");
  const cRow = E("div", "vf-crow");
  const cancel = btn("vf-btn vf-btn-ghost vf-btn-sm", "Cancel");
  const save = E("button", "vf-btn vf-btn-primary vf-btn-sm vp-save", "Pin note");
  save.type = "submit";
  cRow.append(E("span", "vf-spacer"), cancel, save);
  composer.append(where, ta, err, cRow);
  const wholeBtn = btn("vf-btn vf-btn-ghost vf-btn-sm vp-whole", "Note on the whole variant");
  const notesH = E("h2", "vf-h2 vp-notes-h");
  const notes = E("ol", "vp-notes");
  notes.setAttribute("aria-label", "Notes on this variant");
  const empty = E("p", "vf-empty vp-empty");
  side.append(qText, offNote, versNav, wholeBtn, composer, notesH, notes, empty);
  body.append(stage, side);
  const missing = E("p", "vf-empty vp-missing");
  missing.hidden = true;
  root.append(top, bar, hint, body, missing);

  let frame = null;
  let layers = [];
  let shownVariant = "";
  const OFF_TEXT = "This view is off in this session. You can still choose this variant.";
  const OFF_NAME = {
    screenshot: "screenshots are off",
    snapshot: "HTML snapshots are off",
    live: "live prototypes are off",
  };
  const LIVE_ONLY_TEXT =
    "This variant is a live prototype. It opens in its own tab, from Open live prototype above.";
  const send = (m) => frame?.contentWindow?.postMessage(m, "*");
  const sandboxFrame = (cls, title, src, onLeft) => {
    const f = E("iframe", cls);
    f.setAttribute("sandbox", "allow-scripts");
    f.setAttribute("referrerpolicy", "no-referrer");
    f.title = title;
    let loads = 0;
    f.addEventListener("load", () => {
      if (++loads > 1) onLeft(f);
    });
    f.src = src;
    return f;
  };

  const S = () => Core.state;
  const question = () =>
    (S().questions || []).find((q) => q.id === qid && q.formatKind === "prototype") || null;
  const variants = (q) => q?.variants || [];
  const shownView = (v) => {
    const { shots, snapshot, live } = views(v);
    if (snapshot && !(ui.view === "shots" && shots.length)) return "snapshot";
    return shots.length ? "shots" : live ? "live" : "off";
  };
  const shotOf = (v, selector) => {
    const { shots, snapshot } = views(v);
    const k =
      selector === "img"
        ? 1
        : +((selector.match(/^img:nth-of-type\(([1-9][0-9]*)\)$/) || [])[1] || 0);
    if (k) return k <= shots.length ? k - 1 : null;
    return snapshot ? -1 : v.asset && shots.length ? 0 : null;
  };
  const shotSelector = (k) => (k ? `img:nth-of-type(${k + 1})` : "img");
  const current = (q) => variants(q).find((v) => v.id === ui.variant) || variants(q)[0] || null;
  const notesOn = (vid) =>
    (S().annotations || []).filter((a) => a.qid === qid && a.variant === vid);
  const say = (text) => {
    live.textContent = "";
    requestAnimationFrame(() => {
      live.textContent = text;
    });
  };
  function readOnly(q) {
    const r = (S().rounds || []).find((x) => x.n === q.round);
    if (S().youRemoved) return "The host removed you from this session.";
    if (S().ended && !Core.me.isOwner) return "This session has ended.";
    if (Core.lockOf(qid)) return "Locked. The choice is decided.";
    if (!r) return "This question's round has not opened yet.";
    if (r.status === "sent" || r.status === "working")
      return "This round went to Claude, so picks wait for the next one.";
    return "";
  }

  function applyTheme() {
    const p = Core.snapshot()?.me?.prefs || {};
    const mode = p.theme === "light" || p.theme === "dark" ? p.theme : "system";
    root.dataset.theme =
      mode === "system"
        ? matchMedia("(prefers-color-scheme: light)").matches
          ? "light"
          : "dark"
        : mode;
    if (mode === "system") delete document.documentElement.dataset.theme;
    else document.documentElement.dataset.theme = mode;
  }

  function selectVariant(vid, { focus = false } = {}) {
    if (vid === ui.variant) return;
    closeComposer();
    ui.variant = vid;
    ui.view = "";
    ui.active = "";
    ui.with = "";
    const h = hashParams();
    h.set("v", vid);
    h.delete("n");
    h.delete("with");
    history.replaceState(null, "", Core.pageLink(location.pathname, h));
    render();
    if (focus) tabs.querySelector(`[data-v="${CSS.escape(vid)}"]`)?.focus();
  }
  tabs.addEventListener("keydown", (e) => {
    const list = [...tabs.querySelectorAll("[role=tab]")];
    const i = list.indexOf(document.activeElement);
    if (i < 0) return;
    const to =
      e.key === "ArrowRight"
        ? i + 1
        : e.key === "ArrowLeft"
          ? i - 1
          : e.key === "Home"
            ? 0
            : e.key === "End"
              ? list.length - 1
              : null;
    if (to == null) return;
    e.preventDefault();
    selectVariant(list[(to + list.length) % list.length].dataset.v, { focus: true });
  });
  function renderTabs(q, v) {
    const key =
      variants(q)
        .map((x) => `${x.id}:${x.label}:${notesOn(x.id).length}`)
        .join("|") +
      "@" +
      v.id;
    if (tabs._key === key) return;
    tabs._key = key;
    tabs.replaceChildren(
      ...variants(q).map((x) => {
        const b = btn("vf-seg-btn vp-tab");
        const n = notesOn(x.id).length;
        b.append(E("span", null, x.label), ...(n ? [E("span", "vp-tab-n", String(n))] : []));
        b.dataset.v = x.id;
        b.setAttribute("role", "tab");
        b.setAttribute("aria-selected", String(x.id === v.id));
        b.setAttribute("aria-controls", stage.id);
        b.setAttribute("aria-label", `${x.label}${n ? `, ${n} note${n === 1 ? "" : "s"}` : ""}`);
        b.tabIndex = x.id === v.id ? 0 : -1;
        b.onclick = () => selectVariant(x.id);
        return b;
      }),
    );
  }

  for (const b of [snapBtn, shotsBtn])
    b.onclick = () => {
      if (shownView(current(question())) !== b.dataset.view) {
        ui.view = b.dataset.view;
        closeComposer();
        render();
      }
    };
  function mountStage(v) {
    const { shots, snapshot } = views(v);
    const kind = shownView(v);
    const key = `${v.id}|${kind}|${snapshot}|${shots.join(",")}`;
    if (shownVariant === key) return;
    shownVariant = key;
    ui.ready = false;
    ui.pinsKey = "";
    frame = null;
    layers = [];
    stage.setAttribute("aria-label", `Variant ${v.label}`);
    if (kind === "off") {
      mainView.replaceChildren(E("p", "vp-left vp-off", OFF_TEXT));
    } else if (kind === "live") {
      mainView.replaceChildren(E("p", "vp-left vp-live-only", LIVE_ONLY_TEXT));
    } else if (kind === "snapshot") {
      frame = sandboxFrame(
        "vp-frame",
        `Prototype variant ${v.label}`,
        `/assets/${snapshot}?pin=1`,
        (f) => {
          if (frame === f) leftPage(v);
        },
      );
      mainView.replaceChildren(frame);
    } else {
      mainView.replaceChildren(
        ...shots.map((asset, k) => {
          const wrap = E("div", "vp-imgwrap");
          const img = E("img", "vp-img");
          img.src = `/assets/${asset}`;
          img.alt =
            shots.length > 1
              ? `Prototype variant ${v.label}, screenshot ${k + 1} of ${shots.length}`
              : `Prototype variant ${v.label}`;
          const layer = E("div", "vp-layer");
          layer.setAttribute("aria-hidden", "true");
          wrap.append(img, layer);
          layers.push(layer);
          wrap.addEventListener("click", (e) => {
            if (!ui.annotate || ui.draft) return;
            const b = img.getBoundingClientRect();
            if (!b.width || !b.height) return;
            const px = ((e.clientX - b.left) / b.width) * 100;
            const py = ((e.clientY - b.top) / b.height) * 100;
            const x = Math.min(94, Math.max(0, Math.round((px - 3) * 100) / 100));
            const y = Math.min(94, Math.max(0, Math.round((py - 3) * 100) / 100));
            openComposer(
              { selector: shotSelector(k), rect: { x, y, w: 6, h: 6 } },
              shots.length > 1 ? `this spot on screenshot ${k + 1}` : "this spot on the picture",
            );
          });
          if (shots.length < 2) return wrap;
          const fig = E("figure", "vp-shot");
          const cap = E("figcaption", "vp-shot-cap", `Screenshot ${k + 1} of ${shots.length}`);
          fig.append(cap, wrap);
          return fig;
        }),
      );
    }
  }
  function leftPage(v) {
    frame = null;
    ui.ready = false;
    ui.pinsKey = "";
    const note = E("div", "vp-left");
    note.setAttribute("role", "alert");
    const again = btn("vf-btn vf-btn-ghost vf-btn-sm", "Load it again");
    again.onclick = () => {
      shownVariant = "";
      render();
    };
    note.append(E("p", null, "This variant tried to leave its page, so it is not shown."), again);
    mainView.replaceChildren(note);
  }

  const vname = (x) => `v${x.n} · ${x.qid} · ${x.label}`;
  const vcaption = (x) => vname(x) + (x.current ? " · Current" : "");
  const versionLink = (a, to, params) => {
    a.href = Core.pageLink(`/proto/${to}`, params);
    if (to !== qid) {
      a.target = "_blank";
      a.rel = "noopener noreferrer";
    }
    return a;
  };
  function renderVersions(v, line, me) {
    versNav.hidden = !me;
    if (!me) return;
    versH.textContent = `Version ${me.n} of ${line.length}`;
    versNav.setAttribute("aria-label", `Versions of ${v.label}`);
    const key = JSON.stringify([line, me.n]);
    if (versList._key === key) return;
    versList._key = key;
    versList.replaceChildren(
      ...line.map((x) => {
        const li = E("li", "vp-ver-row");
        const a = versionLink(E("a", "vp-ver", vname(x)), x.qid, { v: x.variant });
        li.append(a);
        if (x === me) a.setAttribute("aria-current", "page");
        if (x.current) li.append(E("span", "vp-ver-cur", "Current"));
        if (x !== me) {
          const [newer, older] = x.n > me.n ? [x, me] : [me, x];
          const c = E("a", "vf-btn vf-btn-ghost vf-btn-sm vp-ver-cmp", "Side by side");
          versionLink(c, newer.qid, { v: newer.variant, with: `${older.qid}.${older.variant}` });
          c.setAttribute("aria-label", `Show version ${x.n} beside version ${me.n}`);
          li.append(c);
        }
        return li;
      }),
    );
  }
  let cmpShown = "";
  function mountCompare(other) {
    const { shots = [], snapshot = "" } = other?.views || {};
    const key = other ? `${other.qid}.${other.variant}.${snapshot}.${shots.join(",")}` : "";
    if (other) cmpCap.firstChild.textContent = vcaption(other);
    if (cmpShown === key) return;
    cmpShown = key;
    stage.dataset.split = String(!!other);
    cmpPane.hidden = mainCap.hidden = !other;
    if (!other) {
      cmpView.replaceChildren();
      return;
    }
    if (!snapshot && !shots.length) {
      cmpView.replaceChildren(
        E(
          "p",
          "vp-left vp-off",
          other.views?.live
            ? "This version is a live prototype, which opens in its own tab."
            : "This view is off in this session.",
        ),
      );
    } else if (snapshot) {
      cmpView.replaceChildren(
        sandboxFrame(
          "vp-cmp-frame",
          `Version ${other.n}: ${other.label}`,
          `/assets/${snapshot}`,
          (f) => {
            if (f.isConnected)
              cmpView.replaceChildren(
                E("p", "vp-left", "This version tried to leave its page, so it is not shown."),
              );
          },
        ),
      );
    } else {
      cmpView.replaceChildren(
        ...shots.map((asset, k) => {
          const im = E("img", "vp-cmp-img");
          im.src = `/assets/${asset}`;
          im.alt =
            `Version ${other.n}: ${other.label}` +
            (shots.length > 1 ? `, screenshot ${k + 1} of ${shots.length}` : "");
          return im;
        }),
      );
    }
  }
  cmpClose.onclick = () => {
    ui.with = "";
    const h = hashParams();
    h.delete("with");
    history.replaceState(null, "", Core.pageLink(location.pathname, h));
    render();
    say("Side by side is closed.");
  };
  addEventListener("hashchange", () => {
    const h = hashParams();
    const nv = h.get("v") || ui.variant;
    if (nv !== ui.variant) closeComposer();
    ui.variant = nv;
    ui.with = h.get("with") || "";
    ui.active = h.get("n") || "";
    render();
  });
  function pinsFor(v) {
    const list = notesOn(v.id).map((a, i) => ({
      n: i + 1,
      selector: a.selector,
      rect: a.rect || WHOLE,
      active: a.id === ui.active,
    }));
    if (ui.draft)
      list.push({
        n: list.length + 1,
        selector: ui.draft.selector,
        rect: ui.draft.rect,
        active: true,
      });
    return list.map((p) => ({ ...p, shot: shotOf(v, p.selector) }));
  }
  function drawPins(v) {
    const pins = pinsFor(v);
    const key = JSON.stringify([pins, ui.annotate, ui.ready, shownVariant]);
    if (key === ui.pinsKey) return;
    ui.pinsKey = key;
    if (frame) {
      if (!ui.ready) return;
      send({ type: "mode", on: ui.annotate });
      send({
        type: "pins",
        pins: pins
          .filter((p) => p.shot < 0)
          .map((p) => ({ n: p.n, selector: p.selector, rect: p.rect, active: p.active })),
      });
    } else {
      for (const [k, layer] of layers.entries())
        layer.replaceChildren(
          ...pins
            .filter((p) => p.shot === k)
            .map((p) => {
              const b = E("span", "vp-pin" + (p.active ? " vp-pin-on" : ""), String(p.n));
              b.style.left = `${p.rect.x + p.rect.w / 2}%`;
              b.style.top = `${p.rect.y + p.rect.h / 2}%`;
              return b;
            }),
        );
    }
  }
  window.addEventListener("message", (e) => {
    if (!frame || e.source !== frame.contentWindow) return;
    const m = e.data;
    if (!m || typeof m !== "object") return;
    if (m.type === "ready") {
      if (ui.ready) return;
      ui.ready = true;
      ui.pinsKey = "";
      render();
    } else if (m.type === "escape") setAnnotate(false);
    else if (m.type === "pinned" && ui.annotate && !ui.draft) {
      if (
        typeof m.selector !== "string" ||
        m.selector.length > 1000 ||
        !SELECTOR.test(m.selector) ||
        !okRect(m.rect)
      )
        return;
      const label =
        typeof m.label === "string" ? m.label.replace(/\s+/g, " ").trim().slice(0, 60) : "";
      const r = m.rect;
      openComposer(
        { selector: m.selector, rect: { x: r.x, y: r.y, w: r.w, h: r.h } },
        label ? `“${label}”` : "the part you picked",
      );
    }
  });

  function setAnnotate(on) {
    ui.annotate = !!on;
    if (!on) closeComposer();
    render();
    say(
      on
        ? "Annotate is on. Click a part of the prototype to pin a note to it."
        : "Annotate is off.",
    );
  }
  annotateBtn.onclick = () => setAnnotate(!ui.annotate);
  function openComposer(anchor, what) {
    ui.draft = anchor;
    where.textContent = `Note on ${what}`;
    err.textContent = "";
    composer.hidden = false;
    render();
    ta.focus();
  }
  function closeComposer() {
    ui.draft = null;
    composer.hidden = true;
    err.textContent = "";
    ta.value = "";
  }
  wholeBtn.onclick = () => {
    const v = current(question());
    if (v)
      openComposer(
        {
          selector: ["snapshot", "live"].includes(shownView(v)) ? "html" : "img",
          rect: { ...WHOLE },
        },
        "the whole variant",
      );
  };
  cancel.onclick = () => {
    closeComposer();
    render();
    annotateBtn.focus();
  };
  composer.addEventListener("submit", (e) => {
    e.preventDefault();
    const v = current(question());
    const text = ta.value.trim();
    if (!v || !ui.draft) return;
    if (!text) {
      err.textContent = "Write the note first.";
      ta.focus();
      return;
    }
    save.disabled = true;
    Core.annotate(qid, v.id, ui.draft, text)
      .then((r) => {
        closeComposer();
        ui.active = r.id || "";
        render();
        say(
          "Note pinned. It is in the question's Claude thread, and Claude reads it with the round.",
        );
        annotateBtn.focus();
      })
      .catch((x) => {
        err.textContent = Core.errorText(x);
      })
      .finally(() => {
        save.disabled = false;
      });
  });
  document.addEventListener("keydown", (e) => {
    if (e.key !== "Escape") return;
    if (!composer.hidden) {
      closeComposer();
      render();
      annotateBtn.focus();
    } else if (ui.annotate) setAnnotate(false);
  });

  const liveFailed = (x) => {
    ui.liveErr = Core.errorText(x);
    liveBox._key = "";
    render();
  };
  const newTabLink = (cls, text, href) => {
    const a = E("a", cls, text);
    a.href = href;
    a.target = "_blank";
    a.rel = "noopener noreferrer";
    a.referrerPolicy = "no-referrer";
    return a;
  };
  function renderLive(v) {
    const w = views(v);
    const e = Core.liveOf(v);
    const owner = Core.me.isOwner;
    const link = Core.liveLink(v);
    const kind = e?.status.kind || "";
    liveBox.hidden = !w.live;
    if (!w.live) return;
    const key = JSON.stringify([v.id, v.label, w.live, e, owner, link, ui.liveErr]);
    if (liveBox._key === key) return;
    liveBox._key = key;
    const parts = [];
    if (link) {
      const a = newTabLink(
        "vf-btn vf-btn-primary vf-btn-sm vp-live-open",
        "Open live prototype",
        link,
      );
      a.setAttribute("aria-label", `Open the live prototype of ${v.label} in a new tab`);
      parts.push(a);
    } else if (kind === "ended") {
      parts.push(E("p", "vp-live-state vp-live-ended", "Live prototype ended"));
    } else {
      parts.push(
        E(
          "p",
          "vp-live-state vp-live-wait",
          owner
            ? kind === "starting"
              ? "Starting the live prototype."
              : "Live version waiting for your Approve."
            : "Live version waiting for the host",
        ),
      );
    }
    if (owner && e && kind !== "ended") {
      if (kind === "pending") {
        let attest = null;
        if (e.target?.kind === "port") {
          if (/^http:\/\/127\.0\.0\.1:[0-9]{1,5}$/.test(e.url || "")) {
            parts.push(
              newTabLink(
                "vf-btn vf-btn-ghost vf-btn-sm vp-live-local",
                "Look at it on this machine",
                e.url,
              ),
            );
          }
          const lab = E("label", "vp-live-attest");
          attest = E("input");
          attest.type = "checkbox";
          lab.append(
            attest,
            E(
              "span",
              null,
              "It runs on sample data only, with writes stubbed and no credentials in its environment.",
            ),
          );
          parts.push(lab);
        }
        const ok = btn("vf-btn vf-btn-primary vf-btn-sm vp-live-approve", "Approve");
        ok.setAttribute(
          "aria-label",
          `Approve the live prototype ${e.label}, so guests can open it`,
        );
        if (attest) {
          ok.disabled = true;
          attest.onchange = () => {
            ok.disabled = !attest.checked;
          };
        }
        ok.onclick = () => {
          ok.disabled = true;
          ui.liveErr = "";
          Core.approveLive(e.id, !!attest?.checked)
            .then(() => say("The live prototype is running. Guests can open it now."))
            .catch(liveFailed);
        };
        parts.push(ok);
      }
      const stop = btn("vf-btn vf-btn-ghost vf-btn-sm vp-live-stop", "Stop");
      stop.setAttribute("aria-label", `Stop the live prototype ${e.label}`);
      stop.onclick = () => {
        stop.disabled = true;
        ui.liveErr = "";
        Core.stopLive(e.id)
          .then(() => say("The live prototype has stopped."))
          .catch(liveFailed);
      };
      parts.push(stop);
    }
    if (owner && ui.liveErr) {
      const er = E("p", "vp-live-err", ui.liveErr);
      er.setAttribute("role", "alert");
      parts.push(er);
    }
    liveBox.replaceChildren(...parts);
  }

  function renderNotes(v) {
    const list = notesOn(v.id);
    const key = JSON.stringify([
      v.id,
      ui.active,
      list.map((a) => [a.id, a.text, a.name, a.cid, Core.since(a.ts)]),
    ]);
    notesH.textContent = `Notes on ${v.label} (${list.length})`;
    empty.textContent =
      "No notes on this variant yet. Turn on Annotate, then click the part you want to comment on.";
    empty.hidden = list.length > 0;
    if (notes._key === key) return;
    notes._key = key;
    notes.replaceChildren(
      ...list.map((a, i) => {
        const li = E("li", "vp-note" + (a.id === ui.active ? " vp-note-on" : ""));
        const b = btn("vp-note-btn");
        const head = E("span", "vp-note-head");
        head.append(
          E("span", "vp-pin vp-pin-static", String(i + 1)),
          Core.avatar(a.cid, a.name, 22),
          E("span", "vp-note-who", a.cid === Core.me.cid ? "You" : a.name),
          E("span", "vf-card-time", Core.since(a.ts)),
        );
        b.append(head, E("span", "vp-note-text", a.text));
        b.setAttribute(
          "aria-label",
          `Note ${i + 1} from ${a.cid === Core.me.cid ? "you" : a.name}: ${a.text}. Show it on the prototype.`,
        );
        b.onclick = () => {
          ui.active = a.id;
          render();
          send({ type: "focus", n: i + 1 });
        };
        li.append(b);
        return li;
      }),
    );
  }

  function render() {
    applyTheme();
    const q = question();
    const known = (S().questions || []).length > 0;
    body.hidden = bar.hidden = hint.hidden = !q;
    missing.hidden = !!q || !known;
    back.href = Core.pageLink("/");
    if (!q) {
      title.textContent = "Prototype";
      missing.textContent =
        "This prototype is not in the session, or its round has not opened yet.";
      return;
    }
    const v = current(q);
    if (!v) return;
    ui.variant = v.id;
    const w = views(v);
    const kind = shownView(v);
    if (kind === "off" && ui.annotate) {
      ui.annotate = false;
      closeComposer();
    }
    document.title = title.textContent = `${q.id}: ${q.short || q.text}`;
    qText.textContent = q.text;
    look.hidden = !q.lookAt && !v.lookAt;
    lookQ.replaceChildren(
      ...(q.lookAt ? [E("span", "vp-look-h", "Where to look: "), q.lookAt] : []),
    );
    lookV.replaceChildren(...(v.lookAt ? [E("span", "vp-look-h", `${v.label}: `), v.lookAt] : []));
    renderTabs(q, v);
    renderLive(v);
    viewSeg.hidden = !(w.snapshot && w.shots.length);
    snapBtn.setAttribute("aria-pressed", String(kind === "snapshot"));
    shotsBtn.setAttribute("aria-pressed", String(kind !== "snapshot"));
    shotsBtn.textContent = `Screenshots (${w.shots.length})`;
    mountStage(v);
    const line = Core.versionsOf(qid, v.id);
    const me = line.length > 1 ? line.find((x) => x.qid === qid && x.variant === v.id) : null;
    const [wq, wv] = ui.with.split(".");
    const other = me
      ? line.find((x) => x !== me && x.qid === wq && x.variant === wv) || null
      : null;
    renderVersions(v, line, me);
    mountCompare(other);
    if (me) mainCap.firstChild.textContent = vcaption(me);
    annotateBtn.setAttribute("aria-pressed", String(ui.annotate));
    annotateBtn.textContent = ui.annotate ? "Annotate: on" : "Annotate";
    root.dataset.annotate = String(ui.annotate);
    hint.textContent =
      kind === "off"
        ? OFF_TEXT
        : kind === "live"
          ? ui.annotate
            ? "A live prototype opens in its own tab, so a note on it is on the whole variant."
            : "Open the live prototype, then come back here to choose it or leave a note."
          : ui.annotate
            ? `${matchMedia("(pointer: coarse)").matches ? "Tap" : "Click"} the part of ${v.label} your note is about. Esc turns Annotate off.`
            : "Try each variant. Turn on Annotate to pin a note to any part of it.";
    wholeBtn.hidden = !ui.annotate || !!ui.draft;
    annotateBtn.hidden = kind === "off";
    const hidden = Core.me.isOwner ? variants(q).filter((x) => Core.viewsOff(x).length) : [];
    offNote.hidden = !hidden.length;
    offNote.textContent = hidden.length
      ? `Hidden from guests: ${hidden
          .map(
            (x) =>
              `${x.label} (${Core.viewsOff(x)
                .map((t) => OFF_NAME[t])
                .join(", ")})`,
          )
          .join(", ")}.`
      : "";
    const ro = readOnly(q);
    const rec = Core.myRecord(qid);
    const chosen = rec?.pick === v.id;
    chooseBtn.textContent = chosen ? `You chose ${v.label}` : `Choose ${v.label}`;
    chooseBtn.setAttribute("aria-pressed", String(chosen));
    chooseBtn.disabled = !!ro;
    chooseBtn.title = ro;
    chooseBtn.onclick = () =>
      Core.pick(qid, chosen ? "" : v.id, rec?.text || "")
        .then(() => say(chosen ? "Your choice is cleared." : `You chose ${v.label}.`))
        .catch((x) => say(Core.errorText(x)));
    renderNotes(v);
    drawPins(v);
  }

  if (!qid) {
    missing.hidden = false;
    missing.textContent = "No prototype is named in this address.";
    return;
  }
  Core.setFocus(qid);
  Core.subscribe(render);
  matchMedia("(prefers-color-scheme: light)").addEventListener("change", applyTheme);
})();
