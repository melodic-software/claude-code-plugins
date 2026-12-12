export function initEvents(ctx) {
  const {
    Core, root, ui, phone, coarse, docked, lightOS, offs, on,
    dlgOpen, toast, hideToast, placeToast, reader, closeReader, lb, closeLb,
    measureAll, Kit, revealAskField, revealInboxField,
  } = ctx;

  on(root, "click", e => {
    if (e.target.closest?.(".vf-popx") && ui.pop?.contains(e.target)) ctx.fn.closeSurface();
  });
  on(root, "input", e => { if (e.target.matches?.("textarea.vf-ta")) Kit.grow(e.target); });

  const SW = { x: 0, y: 0, t: 0, ok: false };
  on(ctx.dom.scroll, "touchstart", e => {
    const t = e.touches[0], el = e.target;
    SW.ok = e.touches.length === 1 && !el.closest("input, textarea, select, .vf-rank, .vf-reflist, .vf-scale-row, [data-noswipe]");
    for (let p = el; SW.ok && p && p !== ctx.dom.scroll; p = p.parentElement) {
      if (p.scrollWidth > p.clientWidth + 1 && /auto|scroll/.test(getComputedStyle(p).overflowX)) SW.ok = false;
    }
    Object.assign(SW, { x: t.clientX, y: t.clientY, t: Date.now() });
  }, { passive: true });
  on(ctx.dom.scroll, "touchend", e => {
    if (!SW.ok || ui.mode !== "focus") return;
    const t = e.changedTouches[0], dx = t.clientX - SW.x, dy = t.clientY - SW.y;
    if (Math.abs(dx) > 70 && Math.abs(dx) > 2 * Math.abs(dy) && Date.now() - SW.t < 700) ctx.fn.step(dx < 0 ? 1 : -1);
  }, { passive: true });

  on(document, "pointerdown", e => {
    if (ui.pop && !dlgOpen() && !ui.pop.contains(e.target) && !ui.pop._anchor?.contains(e.target) && !toast.contains(e.target) && !e.target.closest?.("[data-pid]")) {
      ctx.fn.closePop();
    }
  });
  const vis = () => { if (document.visibilityState === "hidden") ctx.fn.markSeen(ui.cur); };
  on(document, "visibilitychange", vis);

  on(ctx.dom.askPanel, "focusin", e => { if (e.target === ctx.dom.apTa) revealAskField(true); });
  on(ctx.dom.bellPop, "focusin", e => { if (e.target.matches?.("textarea")) requestAnimationFrame(revealInboxField); });

  const sysTheme = () => ctx.fn.applyTheme();
  lightOS.addEventListener("change", sysTheme); offs.push(() => lightOS.removeEventListener("change", sysTheme));

  on(window, "resize", () => {
    ctx.fn.edges();
    if (toast.classList.contains("vf-on")) placeToast();
    if (ui.pop === ctx.PP.pop) ctx.fn.placePanel(ui.pop);
    measureAll();
  });
  const toastPane = new ResizeObserver(() => { if (toast.classList.contains("vf-on")) placeToast(); });
  toastPane.observe(ctx.dom.center); offs.push(() => toastPane.disconnect());
  const toastChat = new ResizeObserver(() => { if (toast.classList.contains("vf-on") && ctx.fn.activeSheet() === ctx.dom.chat) placeToast(); });
  for (const el of [ctx.dom.mTyping, ctx.dom.mCount, ctx.dom.mReply, ctx.slots.chatSlot.chips, ctx.dom.mForm]) {
    if (el) toastChat.observe(el);
  }
  offs.push(() => toastChat.disconnect());

  on(document, "keydown", e => {
    if (dlgOpen() || !ctx.dom.tour.hidden) return;
    const inside = el => !!el && !el.hidden && el.contains(document.activeElement) && el;
    const sheet = e.key === "Tab" && (inside(ui.pop) || ctx.fn.activeSheet());
    if (sheet) { ctx.fn.trapTab(e, sheet); return; }
    if (e.key === "Escape") {
      if (toast._tag === "alert" && toast.classList.contains("vf-on")) { ui.alertOpen = false; hideToast(); return; }
      if (!lb.hidden) { closeLb(); return; }
      if (!reader.hidden) { closeReader(); return; }
      if (ui.pop) { ctx.fn.closeSurface(); return; }
      if (ui.pcard) { ctx.fn.hideCard(); return; }
      if (ui.chatOpen && (!docked.matches || ctx.dom.chat.contains(document.activeElement))) { ctx.fn.setChat(false); ctx.dom.fab.focus(); }
      return;
    }
    if (e.defaultPrevented || e.altKey || e.ctrlKey || e.metaKey || e.isComposing) return;
    const t = e.target;
    if (t.closest?.("input, textarea, select, [contenteditable]") || !reader.hidden || !lb.hidden) return;
    if (e.key === "?") {
      if (Core.state.youWaiting) return;
      e.preventDefault();
      const { keysPop, keysBtn, gear, top } = ctx.dom;
      if (ui.pop === keysPop) return ctx.fn.closePop();
      const from = document.activeElement;
      ctx.fn.openSurface(keysPop, keysBtn.offsetParent ? keysBtn : gear.offsetParent ? gear : top); keysPop._return = from;
      return;
    }
    if (ui.pop) return;
    if (e.key === "ArrowLeft" || e.key === "ArrowRight") { e.preventDefault(); ctx.fn.step(e.key === "ArrowLeft" ? -1 : 1); return; }
    if ((e.key === "ArrowDown" || e.key === "ArrowUp") && ui.mode === "focus" && ctx.dom.center.offsetParent) {
      const cards = [...ctx.dom.aList.children];
      if (!cards.length) return;
      e.preventDefault();
      const i = cards.indexOf(t.closest?.(".vf-card"));
      const n = i < 0 ? (e.key === "ArrowDown" ? 0 : cards.length - 1) : Math.min(cards.length - 1, Math.max(0, i + (e.key === "ArrowDown" ? 1 : -1)));
      cards[n].focus(); cards[n].scrollIntoView({ block: "nearest" });
      return;
    }
    if (e.key === "v" || e.key === "V") {
      const c = t.closest?.(".vf-card, .vf-mini");
      if (c && !c._k.vote.hidden && !c._k.vote.disabled) { e.preventDefault(); c._k.vote.click(); }
      return;
    }
    if (e.key === "Enter" && (t === document.body || t === root || t.matches?.(".vf-card, .vf-mini, .vf-qtext")) && ui.mode === "focus" && !ctx.dom.ta.disabled) {
      e.preventDefault(); ctx.dom.ta.focus();
    }
  });

  on(ctx.dom.rounds, "keydown", e => {
    if (e.key !== "ArrowDown" && e.key !== "ArrowUp") return;
    const items = [...ctx.dom.rounds.querySelectorAll(".vf-q")].filter(b => b.offsetParent);
    const i = items.indexOf(document.activeElement); if (i < 0) return;
    e.preventDefault();
    items[(i + (e.key === "ArrowDown" ? 1 : -1) + items.length) % items.length].focus();
  });

  const mqOff = () => { ctx.fn.closePop(); ctx.fn.closeSheet(); ctx.fn.render(); ctx.fn.syncModal(); };
  phone.addEventListener("change", mqOff); offs.push(() => phone.removeEventListener("change", mqOff));
  const onDock = () => {
    ctx.fn.syncModal();
    if (ctx.fn.activeSheet() === ctx.dom.chat && !ctx.dom.chat.contains(document.activeElement)) {
      (coarse.matches ? ctx.dom.chatClose : ctx.dom.mInput).focus({ preventScroll: true });
    }
  };
  docked.addEventListener("change", onDock); offs.push(() => docked.removeEventListener("change", onDock));

  const sendPrefsNow = () => ctx.sendPrefsNow();
  on(window, "pagehide", sendPrefsNow);
  const saveUnsent = () => ctx.saveUnsent();
  on(window, "pagehide", saveUnsent);
  Core.onReload(() => { saveUnsent(); ctx.fn.markSeen(ui.cur); sendPrefsNow(); });
  Core.keepUnsent(() => ctx.hasUnsentDrafts()
    || (!!ui.cur && !!ctx.dom.ta.value && ctx.dom.ta.value !== Core.myAnswer(ui.cur))
    || Object.entries(ui.drafts).some(([q, t]) => q !== ui.cur && t && t !== Core.myAnswer(q))
    || Object.values((Kit.store(), ui.kd)).some(Boolean));
}
