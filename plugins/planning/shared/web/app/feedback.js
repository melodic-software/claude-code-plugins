import { scrollInto, seenBand } from "./dom.js";

export function initFeedback(ctx) {
  const { Core, E, root, ui, phone, coarse, on, btn, ibtn, setRich } = ctx;

  const cdlg = E("dialog", "vf-dlg vf-cdlg");
  cdlg.setAttribute("role", "alertdialog");
  const cdTitle = E("h2", "vf-dlg-title");
  const cdBody = E("p", "vf-dlg-body");
  cdTitle.id = "vf-cd-title";
  cdBody.id = "vf-cd-body";
  cdlg.setAttribute("aria-labelledby", cdTitle.id);
  cdlg.setAttribute("aria-describedby", cdBody.id);
  const cdRow = E("div", "vf-crow vf-dlg-row");
  const cdNo = btn("vf-btn vf-btn-ghost", "Cancel");
  const cdYes = btn("vf-btn vf-btn-danger-solid");
  cdRow.append(E("span", "vf-spacer"), cdNo, cdYes);
  cdlg.append(cdTitle, cdBody, cdRow);
  root.append(cdlg);

  let cdDone = null;
  function confirmAct({ title, body, ok, safe = "Cancel", danger = true }) {
    if (cdlg.open) return Promise.resolve(false);
    const from = document.activeElement;
    cdTitle.textContent = title;
    cdBody.textContent = body;
    cdYes.textContent = ok;
    cdNo.textContent = safe;
    cdYes.className = `vf-btn ${danger ? "vf-btn-danger-solid" : "vf-btn-primary"}`;
    cdlg.showModal();
    cdNo.focus();
    return new Promise((res) => {
      cdDone = (v) => {
        cdDone = null;
        if (cdlg.open) cdlg.close();
        if (from?.isConnected) from.focus({ preventScroll: true });
        res(v);
      };
    });
  }
  cdYes.onclick = () => cdDone?.(true);
  cdNo.onclick = () => cdDone?.(false);
  cdlg.addEventListener("close", () => cdDone?.(false));
  const guarded = (opts, run) => async (e) => {
    const o = typeof opts === "function" ? opts() : opts;
    if (o && !(await confirmAct(o))) return;
    run(e);
  };

  const toast = E("div", "vf-toast");
  toast.setAttribute("role", "status");
  const toastTxt = E("span");
  const toastAct = btn("vf-toast-act");
  const toastX = ibtn("vf-toast-x", "x", "Close this pop-up");
  toastAct.hidden = true;
  toastX.hidden = true;
  toast.append(toastTxt, toastAct, toastX);
  toastX.onclick = () => {
    ui.alertOpen = false;
    hideToast();
  };
  const srLive = E("div", "vf-sr");
  srLive.setAttribute("aria-live", "polite");
  let toastT = 0;
  let clearT = 0;
  let toastPaint = 0;
  const toastQ = [];
  const flashNow = (...a) => flash(...a);
  function flash(msg, action, tag) {
    if (toastPaint) {
      toastQ.push([msg, action, tag]);
      return;
    }
    if (typeof msg === "function") {
      const r = msg();
      if (!r) {
        if (tag === "alert") ui.alertOpen = false;
        if (toastQ.length) flash(...toastQ.shift());
        return;
      }
      [msg, action] = r;
    }
    clearTimeout(toastT);
    clearTimeout(clearT);
    toastTxt.textContent = "";
    toastAct.hidden = true;
    toastX.hidden = true;
    toastPaint = requestAnimationFrame(() => {
      toastPaint = 0;
      toast._tag = tag || "";
      toastX.hidden = tag !== "alert";
      toastTxt.textContent = msg;
      toastAct.hidden = !action;
      if (action) {
        toastAct.textContent = action.label;
        toastAct.onclick = () => {
          if (tag === "alert") ui.alertOpen = false;
          hideToast();
          action.run();
        };
      }
      placeToast();
      toast.classList.add("vf-on");
    });
    if (tag === "alert") ui.alertOpen = true;
    else
      toastT = setTimeout(
        () => (toastQ.length ? flash(...toastQ.shift()) : hideToast()),
        action ? 9000 : 3200,
      );
  }
  function placeToast() {
    const { center, chat, askPanel, mTyping, top } = ctx.dom;
    if (!center || !chat) return;
    const R = root.getBoundingClientRect();
    const C = center.getBoundingClientRect();
    const side = chat.hidden
      ? askPanel?.isConnected && !askPanel.hidden && !phone.matches
        ? askPanel
        : null
      : chat;
    const ch = side ? side.getBoundingClientRect() : null;
    let L = C.width ? C.left : R.left;
    let Rt = C.width ? C.right : R.right;
    const fit = () => {
      toast.style.insetInlineStart = (L + Rt) / 2 - R.left + "px";
      toast.style.setProperty("--toast-room", Rt - L - 32 + "px");
      return toast.offsetWidth;
    };
    if (ctx.fn.activeSheet() === chat) {
      L = R.right - chat.offsetWidth;
      Rt = R.right;
      fit();
      const h = toast.offsetHeight;
      chat.style.setProperty("--toast-slot", h ? h + 16 + "px" : "0px");
      toast.style.insetBlockStart = "auto";
      toast.style.insetBlockEnd = R.bottom - mTyping.getBoundingClientRect().top + 8 + "px";
      return;
    }
    chat.style.removeProperty("--toast-slot");
    if (!chat.hidden) Rt = Math.min(Rt, R.right - chat.offsetWidth - 8);
    let w = fit();
    if (ch && ch.left > L + 200 && ch.left < (L + Rt) / 2 + w / 2) {
      Rt = ch.left - 8;
      w = fit();
    }
    const l = (L + Rt) / 2 - w / 2;
    const r = l + w;
    let bottom = R.bottom - 16;
    for (const el of root.querySelectorAll(
      ".vf-tabs, .vf-fab, .vf-chat, .vf-panel, .vf-drawer, .vf-composer-sheet",
    )) {
      const b = el.getBoundingClientRect();
      if (
        !b.height ||
        el.closest("[hidden]") ||
        getComputedStyle(el).visibility === "hidden" ||
        b.right <= l ||
        b.left >= r ||
        b.bottom < R.bottom - 160
      )
        continue;
      bottom = Math.min(bottom, b.top - 12);
    }
    const high = bottom < R.top + R.height / 2;
    toast.style.insetBlockEnd = high ? "auto" : Math.max(8, R.bottom - bottom) + "px";
    toast.style.insetBlockStart = high ? top.getBoundingClientRect().bottom - R.top + 8 + "px" : "";
  }
  function hideToast() {
    const was = toast._tag;
    toast.classList.remove("vf-on");
    toast._tag = "";
    ctx.dom.chat?.style.removeProperty("--toast-slot");
    if (was !== "alert" && ui.alertOpen) {
      flash(ctx.fn.alertToast, null, "alert");
      return;
    }
    clearT = setTimeout(() => {
      toastTxt.textContent = "";
      toastAct.hidden = true;
    }, 250);
  }
  function announce(msg) {
    srLive.textContent = "";
    requestAnimationFrame(() => {
      srLive.textContent = msg;
    });
  }
  const fail = (e) => {
    if (e?.agree != null)
      return flash(`Not everyone agrees yet: ${e.agree} of ${e.total} have voted for it.`);
    flash(`Not saved: ${Core.errorText(e)}`, {
      label: "Report this",
      run: () => ctx.fn.openReport(),
    });
  };

  const reader = E("div", "vf-reader");
  reader.setAttribute("role", "dialog");
  reader.setAttribute("aria-modal", "true");
  reader.hidden = true;
  const rdHead = E("header", "vf-rd-head");
  const rdTitles = E("div", "vf-rd-titles");
  const rdTitle = E("h2", "vf-rd-title");
  const rdMeta = E("p", "vf-rd-meta");
  rdTitles.append(rdTitle, rdMeta);
  const rdClose = ibtn("vf-tbtn vf-icon-btn", "x", "Close reader");
  rdHead.append(rdTitles, rdClose);
  const rdBody = E("div", "vf-rd-body");
  const rdText = E("div", "vf-rich vf-rd-text");
  rdBody.append(rdText);
  reader.append(rdHead, rdBody);
  rdTitle.id = "vf-rd-title";
  reader.setAttribute("aria-labelledby", rdTitle.id);
  function openReader(title, meta, text, from) {
    rdTitle.textContent = title || "Full text";
    rdMeta.textContent = meta || "";
    rdMeta.hidden = !meta;
    rdText._t = null;
    setRich(rdText, text);
    reader._from = from;
    reader.hidden = false;
    rdBody.scrollTop = 0;
    rdClose.focus({ preventScroll: true });
  }
  function closeReader() {
    reader.hidden = true;
    reader._from?.focus({ preventScroll: true });
  }
  rdClose.onclick = closeReader;
  reader.onclick = (e) => {
    if (e.target === reader) closeReader();
  };

  function panel(title, label) {
    const pop = E("div", "vf-pop vf-panel");
    pop.setAttribute("role", "dialog");
    pop.setAttribute("aria-label", label);
    pop.hidden = true;
    const head = E("div", "vf-pp-head");
    const close = ibtn("vf-tbtn vf-icon-btn", "x", `Close ${label.toLowerCase()}`);
    const tools = E("div", "vf-pp-tools");
    head.append(E("h2", "vf-pop-title", title), tools, close);
    const note = E("p", "vf-pop-note");
    const list = E("ul", "vf-plist");
    list.setAttribute("role", "list");
    const empty = E("p", "vf-empty vf-empty-sm");
    const sc = E("div", "vf-pscroll");
    sc.append(list, empty);
    pop.append(head, note, sc);
    close.classList.add("vf-popx");
    pop.dataset.kind = "panel";
    pop.dataset.phone = "sheet";
    return { pop, tools, note, list, empty };
  }

  function swRow(label, desc) {
    const b = btn("vf-sw-row");
    b.setAttribute("role", "switch");
    const txt = desc == null ? E("span", "vf-sw-txt vf-sw-label", label) : E("span", "vf-sw-txt");
    if (desc != null) txt.append(E("span", "vf-sw-label", label), E("span", "vf-sw-desc", desc));
    b.append(txt, E("span", "vf-switch"));
    return b;
  }

  function toggledKeys(rows, onList, k) {
    const s = new Set(onList);
    s.has(k) ? s.delete(k) : s.add(k);
    return rows.map(([kk]) => kk).filter((kk) => s.has(kk));
  }

  function countChips(holder, entries, field) {
    const by = {};
    for (const [k, label] of entries) {
      const b = btn("vf-fchip");
      b.append(E("span", null, label), E("span", "vf-fchip-n"));
      b.onclick = () => {
        ui[field] = k;
        ctx.fn.render();
      };
      holder.append(b);
      by[k] = b;
    }
    return by;
  }

  function selWrap(label, opts) {
    const w = E("label", "vf-selwrap");
    const s = E("select", "vf-select");
    w.append(E("span", "vf-sel-l", label), s);
    for (const [v, t] of opts) {
      const o = E("option", null, t);
      o.value = v;
      s.append(o);
    }
    return { w, s };
  }

  function kbReadout(sheet) {
    const vv = window.visualViewport;
    const de = document.documentElement;
    const dcs = getComputedStyle(de);
    const cs = getComputedStyle(sheet);
    const r = sheet.getBoundingClientRect();
    const probe = E("div");
    probe.style.cssText =
      "position:fixed;visibility:hidden;padding-bottom:env(safe-area-inset-bottom,0px)";
    document.body.append(probe);
    const safe = getComputedStyle(probe).paddingBottom;
    probe.remove();
    const n = (v) => Math.round(v * 100) / 100;
    Core.reportLayout({
      sheet: [...sheet.classList].find((c) => c !== "vf-pop") || "pop",
      innerWidth,
      innerHeight,
      vvWidth: n(vv?.width),
      vvHeight: n(vv?.height),
      vvOffsetTop: n(vv?.offsetTop),
      vvPageTop: n(vv?.pageTop),
      vvScale: n(vv?.scale),
      clientHeight: de.clientHeight,
      kb: dcs.getPropertyValue("--kb").trim(),
      vvTop: dcs.getPropertyValue("--vv-top").trim(),
      vvH: dcs.getPropertyValue("--vv-h").trim(),
      dataKb: "kb" in de.dataset,
      sheetTop: n(r.top),
      sheetBottom: n(r.bottom),
      sheetHeight: n(r.height),
      paddingBottom: cs.paddingBottom,
      marginBottom: cs.marginBottom,
      bottom: cs.bottom,
      transform: cs.transform,
      safeBottom: safe,
      screenHeight: screen.height,
    });
  }

  const revealSpan = (sc, f, topPos, bottom) => {
    const band = seenBand(sc, f);
    const fTop = f.getBoundingClientRect().top;
    const room = band.bottom - band.top;
    if (bottom - topPos <= room) scrollInto(sc, topPos, bottom, band);
    else scrollInto(sc, fTop, fTop + room, band);
  };
  const revealAskField = (toTop) => {
    const { apForm, apScroll, apLabel } = ctx.dom;
    const f = document.activeElement;
    if (!apForm || !f?.matches?.("textarea") || !apForm.contains(f)) return;
    if (toTop) apScroll.scrollTop = 0;
    const cs = getComputedStyle(f);
    const fr = f.getBoundingClientRect();
    const lr = apLabel.getBoundingClientRect();
    const lines =
      Number.parseFloat(cs.paddingTop) +
      Number.parseFloat(cs.borderTopWidth) +
      3 * (Number.parseFloat(cs.lineHeight) || 1.5 * Number.parseFloat(cs.fontSize));
    revealSpan(apScroll, f, Math.min(lr.top, fr.top), Math.min(fr.bottom, fr.top + lines));
  };
  const revealInboxField = () => {
    const { bellPop, bpScroll } = ctx.dom;
    const f = document.activeElement;
    if (ui.pop !== bellPop || !f?.matches?.("textarea") || !bpScroll.contains(f)) return;
    const li = f.closest("li");
    const head = li?.querySelector(".vf-rhead2") || f;
    const save = li?.querySelector(".vf-acts button:not([hidden])") || f;
    revealSpan(bpScroll, f, head.getBoundingClientRect().top, save.getBoundingClientRect().bottom);
  };

  const kbSync = () => {
    const was = root.hasAttribute("data-kb");
    const now = "kb" in document.documentElement.dataset;
    root.toggleAttribute("data-kb", now);
    if (was !== now) {
      ctx.fn.syncModal();
      if (ui.mention) ctx.paintMention();
    }
    const h = window.visualViewport?.height ?? innerHeight;
    const resized = h !== kbSync.h;
    kbSync.h = h;
    if (was === now && !resized && !ctx.Kit.typing(document.activeElement)) return;
    revealAskField(now && !was);
    revealInboxField();
    if (now && !was && ui.pop && !ui.pop._kbRead && coarse.matches) {
      ui.pop._kbRead = true;
      kbReadout(ui.pop);
    }
  };
  on(window, "core-viewport", kbSync);

  const toastState = () => ({
    showing: !toastPaint && toast._tag === "alert" && toast.classList.contains("vf-on"),
    queued: toastQ.some((e) => e[2] === "alert"),
  });

  Object.assign(ctx, {
    confirmAct,
    guarded,
    toast,
    toastTxt,
    toastAct,
    toastState,
    srLive,
    flash,
    flashNow,
    placeToast,
    hideToast,
    announce,
    fail,
    reader,
    closeReader,
    panel,
    swRow,
    toggledKeys,
    countChips,
    selWrap,
    revealAskField,
    revealInboxField,
  });
  Object.assign(ctx.dom, { toast });
  Object.assign(ctx.fn, { openReader });
}
