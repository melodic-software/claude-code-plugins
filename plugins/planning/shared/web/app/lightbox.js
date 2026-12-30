import { gifToggle } from "./crypto.js";
import { assetUrl, markRect } from "./dom.js";

export function initLightbox(ctx) {
  const {
    Core,
    E,
    ui,
    coarse,
    on,
    btn,
    ibtn,
    lbtn,
    radioDot,
    qById,
    optionsOf,
    myRec,
    readOnly,
    resultsWait,
    st,
    avStack,
    nameOf,
    optCard,
    chose,
  } = ctx;

  const lb = E("div", "vf-lb");
  lb.setAttribute("role", "dialog");
  lb.setAttribute("aria-modal", "true");
  lb.hidden = true;
  lb.tabIndex = -1;
  const lbHead = E("header", "vf-lb-head");
  const lbTitles = E("div", "vf-lb-titles");
  const lbTitle = E("h2", "vf-lb-title");
  const lbMeta = E("p", "vf-lb-meta");
  lbTitles.append(lbTitle, lbMeta);
  const lbClose = lbtn("vf-btn vf-btn-ghost vf-lb-close", "x", "Close");
  lbClose.setAttribute("aria-label", "Close the picture");
  lbHead.append(lbTitles, lbClose);
  const lbStage = E("div", "vf-lb-stage");
  const lbFrame = E("div", "vf-lb-frame");
  const lbImg = E("img", "vf-lb-img");
  const lbMark = E("span", "vf-confirm-mark");
  lbImg.draggable = false;
  lbMark.setAttribute("aria-hidden", "true");
  lbFrame.append(lbImg, lbMark);
  lbImg.onload = () => {
    if (lbImg.naturalWidth && lbImg.naturalHeight)
      lbFrame.style.setProperty("--ar", String(lbImg.naturalWidth / lbImg.naturalHeight));
  };
  const lbPrev = ibtn("vf-lb-nav vf-lb-prev", "chevL", "Previous picture");
  const lbNext = ibtn("vf-lb-nav vf-lb-next", "chevR", "Next picture");
  lbStage.append(lbFrame, lbPrev, lbNext);
  const lbFoot = E("footer", "vf-lb-foot");
  const lbInfo = E("div", "vf-lb-info");
  const lbCount = E("span", "vf-lb-count");
  const lbVoters = E("span", "vf-avrow vf-voters");
  const lbPicks = E("span", "vf-lb-picks");
  lbInfo.append(lbCount, lbVoters, lbPicks);
  const lbActs = E("div", "vf-lb-acts");
  const lbChoose = btn("vf-btn vf-lb-choose");
  const lbYes = btn("vf-btn vf-lb-yn", "Yes");
  const lbNo = btn("vf-btn vf-lb-yn", "No");
  const lbUndo = btn("vf-btn vf-btn-ghost vf-btn-sm vf-optundo vf-lb-undo", "Undo");
  const lbGif = btn("vf-btn vf-lb-gif");
  lbGif.hidden = true;
  const lbZoom = E("p", "vf-lb-zoomhint");
  lbActs.append(lbGif, lbChoose, lbYes, lbNo, lbUndo);
  lbFoot.append(lbInfo, lbActs, lbZoom);
  lb.append(lbHead, lbStage, lbFoot);
  lbTitle.id = "vf-lb-title";
  lb.setAttribute("aria-labelledby", lbTitle.id);

  const LB = {
    kind: null,
    qid: null,
    i: 0,
    s: 1,
    x: 0,
    y: 0,
    from: null,
    vKey: null,
    cur: null,
    items: null,
    meta: "",
  };

  function lbItems() {
    if (LB.kind === "att") return LB.items || [];
    const q = qById(LB.qid);
    if (!q) return [];
    if (LB.kind === "choice")
      return optionsOf(q)
        .filter((o) => o.image)
        .map((o) => ({ asset: o.image, title: o.label, opt: o.id }));
    if (LB.kind === "confirm")
      return q.image ? [{ asset: q.image, title: "Did you mean this?", rect: q.rect || null }] : [];
    return (q.references || [])
      .map(
        (r) =>
          ctx.attAsset(r) && {
            asset: ctx.attAsset(r),
            title:
              r.caption ||
              (r.upload ? Core.state.files?.[r.upload]?.file : "") ||
              (r.kind === "diagram" ? "Diagram" : "Screenshot"),
            rect: r.rect,
            ...(r.kind === "diagram" ? { alt: r.alt } : {}),
          },
      )
      .filter(Boolean);
  }
  function openLb(kind, qid, i, from, { items = null, meta = "" } = {}) {
    Object.assign(LB, { kind, qid, i: Math.max(0, i), from, vKey: null, cur: ui.cur, items, meta });
    lbImg._src = null;
    lb.hidden = false;
    lbZoomTo(1);
    paintLb();
    lbClose.focus({ preventScroll: true });
  }
  function closeLb() {
    if (lb.hidden) return;
    lb.hidden = true;
    LB.kind = null;
    if (LB.from?.isConnected) LB.from.focus({ preventScroll: true });
  }
  function lbGo(d) {
    const n = lbItems().length;
    if (n < 2) return;
    LB.i = (LB.i + d + n) % n;
    LB.vKey = null;
    lbZoomTo(1);
    paintLb();
  }
  function paintLb() {
    const items = lbItems();
    const q = qById(LB.qid);
    if (!items.length || LB.cur !== ui.cur || (LB.kind !== "att" && !q)) return closeLb();
    LB.i = Math.min(LB.i, items.length - 1);
    const it = items[LB.i];
    const many = items.length > 1;
    const src = it.src || it.asset;
    if (lbImg._src !== src) {
      lbImg._src = src;
      lbGif.hidden = true;
      if (it.id) {
        lbImg.removeAttribute("src");
        ctx.gifStill(it.id, src).then((still) => {
          if (lbImg._src !== src) return;
          if (still) {
            gifToggle(lbGif, lbImg, src, still);
            lbGif.hidden = false;
          } else lbImg.src = src;
        });
      } else lbImg.src = it.src || assetUrl(it.asset);
    }
    lbImg.alt = it.alt || (it.rect ? `${it.title}, with the area in question marked` : it.title);
    lbFrame.classList.toggle("vf-lb-diagram", !!it.alt);
    markRect(lbMark, it.rect);
    lbTitle.textContent = it.title;
    lbMeta.textContent = LB.kind === "att" ? LB.meta : `${q.id}: ${q.text}`;
    lbMeta.hidden = !lbMeta.textContent;
    lbPrev.hidden = lbNext.hidden = !many;
    lbCount.textContent = many ? `Picture ${LB.i + 1} of ${items.length}` : "";
    lbCount.hidden = !many;
    const rec = q && myRec(q.id);
    const ro = !q || readOnly(q) || !!Core.lockOf(q.id);
    lbChoose.hidden = LB.kind !== "choice";
    lbYes.hidden = lbNo.hidden = LB.kind !== "confirm";
    lbUndo.hidden = true;
    let voters = [];
    let picks = "";
    if (LB.kind === "choice") {
      const mine = rec?.pick === it.opt;
      const votes = optCard(q.id, it.opt)?.votes || [];
      const label = mine ? "Your choice" : rec?.pick ? "Choose this instead" : "Choose this";
      if (lbChoose._mine !== mine) {
        lbChoose._mine = mine;
        lbChoose.replaceChildren(radioDot(), E("span"));
      }
      lbChoose.lastChild.textContent = label;
      lbChoose.setAttribute("aria-pressed", String(mine));
      lbChoose.setAttribute(
        "aria-label",
        mine ? `Your choice: ${it.title}` : `${label}: ${it.title}`,
      );
      lbChoose.disabled = ro;
      lbUndo.hidden = !mine || ro;
      if (!resultsWait(q)) {
        voters = votes;
        picks = chose(votes.length);
      }
    } else if (LB.kind === "confirm") {
      const n = (id) => optCard(q.id, id)?.votes?.length || 0;
      for (const [b, id] of [
        [lbYes, "opt-yes"],
        [lbNo, "opt-no"],
      ]) {
        b.setAttribute("aria-pressed", String(rec?.pick === id));
        b.disabled = ro;
      }
      lbUndo.hidden = !rec?.pick || ro;
      if (!resultsWait(q)) picks = `Yes ${n("opt-yes")}, No ${n("opt-no")}`;
    }
    const ids = st().showNames ? voters.filter(Boolean) : [];
    const vk = ids.join(",");
    if (LB.vKey !== vk) {
      LB.vKey = vk;
      avStack(
        lbVoters,
        ids.map((c) => ({ cid: c, name: nameOf(c) })),
        4,
      );
    }
    lbPicks.textContent = picks;
    lbPicks.hidden = !picks;
    lbInfo.hidden = !many && !picks;
    lbZoom.textContent = coarse.matches
      ? `Pinch or double-tap to zoom.${many ? " Swipe for the next picture." : ""}`
      : `Double-click to zoom.${many ? " Use ← and → for the next picture." : ""} Esc closes.`;
  }
  function lbApply() {
    const fw = lbFrame.offsetWidth * LB.s;
    const fh = lbFrame.offsetHeight * LB.s;
    const mx = Math.max(0, (fw - lbStage.clientWidth) / 2);
    const my = Math.max(0, (fh - lbStage.clientHeight) / 2);
    LB.x = Math.min(mx, Math.max(-mx, LB.x));
    LB.y = Math.min(my, Math.max(-my, LB.y));
    lbFrame.style.transform = LB.s === 1 ? "" : `translate(${LB.x}px, ${LB.y}px) scale(${LB.s})`;
    lb.classList.toggle("vf-lb-zoomed", LB.s > 1);
  }
  function lbZoomTo(s, cx = 0, cy = 0) {
    s = Math.min(5, Math.max(1, s));
    if (s === 1) LB.x = LB.y = 0;
    else {
      LB.x = cx - ((cx - LB.x) * s) / LB.s;
      LB.y = cy - ((cy - LB.y) * s) / LB.s;
    }
    LB.s = s;
    lbApply();
  }
  const fromCenter = (x, y) => {
    const r = lbStage.getBoundingClientRect();
    return [x - r.left - r.width / 2, y - r.top - r.height / 2];
  };
  const ptrs = new Map();
  let pinch = null;
  let drag = null;
  let lastTap = 0;
  on(lbStage, "pointerdown", (e) => {
    if (e.target.closest(".vf-lb-nav") || (e.pointerType === "mouse" && e.button !== 0)) return;
    try {
      lbStage.setPointerCapture(e.pointerId);
    } catch {}
    ptrs.set(e.pointerId, { x: e.clientX, y: e.clientY });
    if (ptrs.size === 2) {
      const [a, b] = [...ptrs.values()];
      pinch = { d: Math.hypot(a.x - b.x, a.y - b.y) || 1, s: LB.s };
      drag = null;
    } else if (ptrs.size === 1)
      drag = { x: e.clientX, y: e.clientY, tx: LB.x, ty: LB.y, t: Date.now() };
  });
  on(lbStage, "pointermove", (e) => {
    if (!ptrs.has(e.pointerId)) return;
    ptrs.set(e.pointerId, { x: e.clientX, y: e.clientY });
    if (pinch && ptrs.size === 2) {
      const [a, b] = [...ptrs.values()];
      lbZoomTo(
        (pinch.s * Math.hypot(a.x - b.x, a.y - b.y)) / pinch.d,
        ...fromCenter((a.x + b.x) / 2, (a.y + b.y) / 2),
      );
    } else if (drag && LB.s > 1) {
      LB.x = drag.tx + e.clientX - drag.x;
      LB.y = drag.ty + e.clientY - drag.y;
      lbApply();
    }
  });
  const lbUp = (e) => {
    if (!ptrs.delete(e.pointerId)) return;
    if (ptrs.size < 2) pinch = null;
    if (!drag || ptrs.size) return;
    const dx = e.clientX - drag.x;
    const dy = e.clientY - drag.y;
    if (
      e.type === "pointerup" &&
      LB.s === 1 &&
      Math.abs(dx) > 50 &&
      Math.abs(dx) > Math.abs(dy) * 1.5
    )
      lbGo(dx < 0 ? 1 : -1);
    else if (e.type === "pointerup" && Date.now() - drag.t < 300 && Math.hypot(dx, dy) < 10) {
      if (Date.now() - lastTap < 350) {
        lastTap = 0;
        LB.s > 1 ? lbZoomTo(1) : lbZoomTo(2.5, ...fromCenter(e.clientX, e.clientY));
      } else lastTap = Date.now();
    }
    drag = null;
  };
  on(lbStage, "pointerup", lbUp);
  on(lbStage, "pointercancel", lbUp);
  on(
    lbStage,
    "wheel",
    (e) => {
      if (e.ctrlKey)
        lbZoomTo(LB.s * Math.exp(-e.deltaY / 100), ...fromCenter(e.clientX, e.clientY));
      else if (LB.s > 1) {
        LB.x -= e.deltaX;
        LB.y -= e.deltaY;
        lbApply();
      } else return;
      e.preventDefault();
    },
    { passive: false },
  );
  on(lb, "keydown", (e) => {
    if (e.key === "Escape") closeLb();
    else if (e.key === "ArrowLeft" || e.key === "ArrowRight") lbGo(e.key === "ArrowLeft" ? -1 : 1);
    else if (e.key === "+" || e.key === "=") lbZoomTo(LB.s * 1.5);
    else if (e.key === "-") lbZoomTo(LB.s / 1.5);
    else if (e.key === "0") lbZoomTo(1);
    else if (e.key === "Tab") {
      e.stopPropagation();
      ctx.fn.trapTab(e, lb);
      return;
    } else return;
    e.preventDefault();
    e.stopPropagation();
  });
  lbClose.onclick = closeLb;
  lbPrev.onclick = () => lbGo(-1);
  lbNext.onclick = () => lbGo(1);
  lbChoose.onclick = () => {
    const it = lbItems()[LB.i];
    if (it?.opt) ctx.fn.pickOpt(it.opt, LB.qid);
  };
  lbYes.onclick = () => ctx.fn.pickOpt("opt-yes", LB.qid);
  lbNo.onclick = () => ctx.fn.pickOpt("opt-no", LB.qid);
  lbUndo.onclick = () => {
    (LB.kind === "choice" ? lbChoose : lbYes).focus({ preventScroll: true });
    ctx.fn.clearPick(LB.qid);
  };
  on(window, "resize", () => {
    if (!lb.hidden) lbApply();
  });

  Object.assign(ctx, { lb, LB, openLb, closeLb, paintLb });
  ctx.dom.lb = lb;
  Object.assign(ctx.fn, { openLb, closeLb, paintLb });
}
