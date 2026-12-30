import { smooth } from "./dom.js";
import { icon } from "./icons.js";

export function initSurfaces(ctx) {
  const {
    Core,
    E,
    root,
    ui,
    phone,
    coarse,
    docked,
    lightOS,
    store,
    on,
    btn,
    pref,
    setPrefs,
    following,
    curRound,
    roundOf,
    shownQuestions,
    isOpenForMe,
    qById,
    myRec,
    disp,
    flash,
    fail,
    confirmAct,
    announce,
    clampBox,
    fillClamp,
    placeToast,
    Kit,
  } = ctx;

  const ADV = { timer: 0, qid: "" };
  const THEME_NEXT = { system: "light", light: "dark", dark: "system" };
  const THEME_LABEL = Object.fromEntries(ctx.MODES);

  function applyTheme() {
    const mode = ctx.myMode();
    root.dataset.theme = mode === "system" ? (lightOS.matches ? "light" : "dark") : mode;
    if (mode === "system") delete document.documentElement.dataset.theme;
    else document.documentElement.dataset.theme = mode;
  }
  function setTheme(mode) {
    setPrefs({ theme: mode });
    applyTheme();
    ctx.fn.render();
  }
  function cycleTheme() {
    const next = THEME_NEXT[ctx.myMode()] || "system";
    setTheme(next);
    announce(`Theme: ${THEME_LABEL[next]}${next === "system" ? ", following this device" : ""}.`);
  }
  function paintTheme() {
    const m = ctx.myMode();
    const { themeBtn } = ctx.dom;
    if (themeBtn._m !== m) {
      themeBtn._m = m;
      themeBtn.replaceChildren(icon(m === "light" ? "sun" : m === "dark" ? "moon" : "system"));
    }
    const label = `Theme: ${THEME_LABEL[m]}. Switch to ${THEME_LABEL[THEME_NEXT[m]]}`;
    themeBtn.setAttribute("aria-label", label);
    themeBtn.title = label;
    ctx.menu.more.theme._d.textContent = `${THEME_LABEL[m]}, tap for ${THEME_LABEL[THEME_NEXT[m]]}`;
  }

  const paintTabs = () => {
    for (const [t, b] of Object.entries(ctx.tabBtns))
      b.setAttribute(
        "aria-current",
        t === (ui.tab === "host" ? "more" : ui.tab) ? "page" : "false",
      );
  };
  function setTab(k) {
    ui.tab = k;
    ctx.dom.body.dataset.tab = k;
    paintTabs();
    if (k === "answer") setMode("focus");
    else if (k === "compare" || k === "tree" || k === "host") setMode(k);
  }
  function setMode(m) {
    if (m === "host" && !Core.canModerate()) m = "focus";
    ui.mode = m;
    ctx.dom.center.dataset.mode = m;
    for (const [k, b] of Object.entries(ctx.dom.segBtns))
      b.setAttribute("aria-pressed", String(k === m));
    if (phone.matches && ui.tab !== "questions") {
      ui.tab = m === "focus" ? "answer" : m;
      ctx.dom.body.dataset.tab = ui.tab;
      paintTabs();
    }
    ctx.fn.render();
    if (m === "compare")
      requestAnimationFrame(() => {
        revealCol(ui.cur);
        edges();
      });
  }
  function showMode(m) {
    setMode(m);
    if (phone.matches) setTab(m === "focus" ? "answer" : m);
  }

  function markSeen(qid) {
    if (!qid) return;
    ui.seen[qid] = Core.state.serverTime || Date.now() / 1000;
    store.put("vf-seen", ui.seen);
  }
  function select(qid, { manual = false } = {}) {
    if (manual && following() && Core.owner() && Core.owner().q !== qid) {
      setFollow(false);
      flash(`Stopped following ${disp(Core.owner().name)}.`);
    }
    if (qid === ui.cur) return;
    stopAdvance();
    ctx.fn.closeSheet();
    const { ta, sugForm, editForm, scroll } = ctx.dom;
    if (ui.cur) {
      ui.drafts[ui.cur] = ta.value;
      markSeen(ui.cur);
    }
    ui.cur = qid;
    Kit.swap();
    ui.seenAt = ui.seen[qid] ?? null;
    ta.value = ui.drafts[qid] ?? Core.myAnswer(qid);
    ui.dirty = qid in ui.drafts && ui.drafts[qid] !== Core.myAnswer(qid);
    ui.suggestOpen = false;
    ui.editFrom = null;
    ui.askOpen = false;
    sugForm.hidden = true;
    editForm.hidden = true;
    if (!(qid in ui.cites)) ui.cites[qid] = [...(myRec(qid)?.cites || [])];
    scroll.scrollTop = 0;
    Core.setFocus(qid);
    ctx.fn.render();
    Kit.grow(ta);
    if (ui.mode === "compare") revealCol(qid);
  }
  function openAfter(ids, i) {
    for (let j = 1; j < ids.length; j++) {
      const id = ids[(i + j) % ids.length];
      if (isOpenForMe(id)) return id;
    }
    return "";
  }
  function step(d) {
    const shown = shownQuestions().map((q) => q.id);
    const ids = shown.length
      ? shown.includes(ui.cur)
        ? shown
        : [ui.cur, ...shown]
      : Core.state.questions.map((q) => q.id);
    const i = ids.indexOf(ui.cur);
    if (!ids.length) return;
    if (d > 0) {
      const id = openAfter(ids, i);
      if (id) return select(id, { manual: true });
    }
    select(ids[(i + d + ids.length) % ids.length], { manual: true });
  }
  function stopAdvance() {
    clearTimeout(ADV.timer);
    ADV.timer = 0;
    ADV.qid = "";
    if (ctx.dom.advBar) ctx.dom.advBar.hidden = true;
  }
  function advanceWanted(qid) {
    const q = qById(qid);
    const rec = myRec(qid);
    const f = document.activeElement;
    const { ta, scroll } = ctx.dom;
    return (
      !!pref("autoAdvance", false) &&
      !following() &&
      ui.cur === qid &&
      ["choice", "confirm", "prototype", "scale"].includes(q?.format) &&
      (q.format === "scale" ? rec?.value != null : !!rec?.pick) &&
      !ta.value.trim() &&
      !ui.askOpen &&
      !ui.passOpen &&
      !(
        scroll.contains(f) &&
        f.matches("textarea, input:not([type=radio], [type=checkbox], [type=button], [type=file])")
      )
    );
  }
  function nextOpen(qid) {
    const shown = shownQuestions().map((q) => q.id);
    const ids = shown.includes(qid) ? shown : [qid, ...shown];
    return openAfter(ids, ids.indexOf(qid));
  }
  function armAdvance(qid) {
    if (!advanceWanted(qid) || !nextOpen(qid)) return;
    stopAdvance();
    ADV.qid = qid;
    ctx.dom.advBar.hidden = false;
    ADV.timer = setTimeout(() => {
      const to = advanceWanted(ADV.qid) && nextOpen(ADV.qid);
      stopAdvance();
      if (to) select(to, { manual: true });
    }, 2000);
  }
  function focusQuestion(qid) {
    select(qid, { manual: true });
    showMode("focus");
  }
  function setFollow(v) {
    setPrefs({ follow: v });
    ctx.dom.follow.setAttribute("aria-pressed", String(v));
    ctx.fn.render();
  }

  function revealCol(qid) {
    const { board } = ctx.dom;
    const col = board._map?.get(qid);
    if (!col) return;
    const fits = col.offsetLeft + col.offsetWidth <= board.clientWidth - 12;
    board.scrollTo({ left: fits ? 0 : Math.max(0, col.offsetLeft - 64), behavior: smooth() });
  }
  function edges() {
    const { board, fadeL, fadeR, arrL, arrR, arrRTxt } = ctx.dom;
    const max = board.scrollWidth - board.clientWidth;
    const l = board.scrollLeft > 2;
    const r = board.scrollLeft < max - 2;
    fadeL.classList.toggle("vf-on", l);
    arrL.hidden = !l;
    fadeR.classList.toggle("vf-on", r);
    arrR.hidden = !r;
    const hiddenCount = [...board.children].filter(
      (c) => c.offsetLeft >= board.scrollLeft + board.clientWidth - 8,
    ).length;
    arrRTxt.textContent = hiddenCount ? `${hiddenCount} more` : "";
  }

  function placeNear(pop, anchor) {
    const r = anchor.getBoundingClientRect();
    const R = root.getBoundingClientRect();
    const ps = pop.style;
    ps.insetBlockEnd = ps.maxBlockSize = ps.overflowY = "";
    ps.insetInlineStart = "0px";
    ps.insetBlockStart = "0px";
    const w = pop.offsetWidth;
    const h = pop.offsetHeight;
    const left = Math.min(Math.max(8, r.left - R.left + r.width / 2 - w / 2), R.width - w - 8);
    const below = R.height - (r.bottom - R.top) - 16;
    const above = r.top - R.top - 16;
    let topY = r.bottom - R.top + 8;
    if (h > below && h <= above) topY = r.top - R.top - h - 8;
    else if (h > below) {
      ps.maxBlockSize = Math.max(below, above) + "px";
      ps.overflowY = "auto";
      topY = below >= above ? topY : 8;
    }
    ps.insetInlineStart = left + "px";
    ps.insetBlockStart = topY + "px";
  }
  function placePanel(pop) {
    const ps = pop.style;
    ps.insetInlineStart = ps.insetBlockStart = ps.insetBlockEnd = ps.inlineSize = ps.blockSize = "";
    pop.dataset.place = "sheet";
    if (phone.matches) return;
    const R = root.getBoundingClientRect();
    const rr = ctx.dom.rail.getBoundingClientRect();
    const cr = ctx.dom.center.getBoundingClientRect();
    const avail = R.right - rr.right - 24;
    if (avail >= 560) {
      pop.dataset.place = "side";
      ps.insetInlineStart = rr.right - R.left + 8 + "px";
      ps.insetBlockEnd = Math.max(8, R.bottom - pop._anchor.getBoundingClientRect().bottom) + "px";
      ps.inlineSize = Math.min(720, avail) + "px";
    } else {
      pop.dataset.place = "center";
      ps.insetInlineStart = cr.left - R.left + "px";
      ps.insetBlockStart = cr.top - R.top + "px";
      ps.inlineSize = cr.width + "px";
      ps.blockSize = cr.height + "px";
    }
  }
  function openSurface(pop, anchor, focus) {
    closePop();
    ctx.fn.hideCard?.();
    ui.pop = pop;
    pop.hidden = false;
    pop._return = null;
    pop._anchor = anchor;
    anchor?.setAttribute("aria-expanded", "true");
    const kind = pop.dataset.kind;
    if (kind === "panel") placePanel(pop);
    else if (kind === "pop") {
      if (phone.matches && pop.dataset.phone === "sheet") pop.removeAttribute("style");
      else placeNear(pop, anchor);
    }
    ctx.fn.render();
    syncModal();
    const first = (sel) =>
      [...pop.querySelectorAll(sel)].find((x) => !x.disabled && x.getClientRects().length);
    (
      focus ||
      first(kind === "panel" ? "button" : "textarea, input, button:not(.vf-popx)") ||
      first(".vf-popx") ||
      pop
    ).focus({ preventScroll: true });
  }
  function closeSurface() {
    const p = ui.pop;
    if (!p) return;
    const r = p._return;
    const a = r?.isConnected && r !== document.body ? r : p._anchor;
    closePop();
    if (a?.isConnected && a.offsetParent) a.focus({ preventScroll: true });
  }
  function trapTab(e, box) {
    const f = [
      ...box.querySelectorAll(
        "button, textarea, input, select, a[href], [tabindex]:not([tabindex='-1'])",
      ),
    ].filter((x) => !x.disabled && x.offsetParent && !x.closest("[inert]"));
    if (!f.length) return false;
    const i = f.indexOf(document.activeElement);
    const last = f.length - 1;
    if (e.shiftKey ? i > 0 : i >= 0 && i < last) return false;
    e.preventDefault();
    e.stopPropagation();
    f[e.shiftKey ? last : 0].focus();
    return true;
  }
  function closePop() {
    if (!ui.pop) return;
    ui.pop._onClose?.();
    ui.pop.hidden = true;
    ui.pop._anchor?.setAttribute?.("aria-expanded", "false");
    ui.pop._kbRead = false;
    ui.pop = null;
    syncModal();
  }
  const activeSheet = () =>
    ui.chatOpen && !docked.matches
      ? ctx.dom.chat
      : phone.matches && ui.pop?.dataset.phone === "sheet"
        ? ui.pop
        : null;
  function syncModal() {
    const { top, body, tabs, fab, chat, bellPop, toast } = ctx.dom;
    const sheet = activeSheet();
    const page = ui.pop === bellPop;
    for (const el of [top, body, tabs, fab]) if (el) el.inert = !!sheet || (page && el !== top);
    if (chat) chat.inert = page;
    if (sheet === chat && chat) {
      chat.setAttribute("role", "dialog");
      chat.setAttribute("aria-modal", "true");
    } else if (chat) {
      chat.removeAttribute("role");
      chat.removeAttribute("aria-modal");
    }
    if (toast?.classList.contains("vf-on")) placeToast();
  }
  function setChat(open) {
    const { chat, fab, mScroll, chatClose, mInput } = ctx.dom;
    ui.chatOpen = open;
    chat.hidden = !open;
    fab.setAttribute("aria-expanded", String(open));
    fab.setAttribute("aria-label", open ? "Close chat" : "Open chat");
    if (open) {
      ui.bumped = false;
      closePop();
      ctx.fn.render();
      mScroll.scrollTop = mScroll.scrollHeight;
      (coarse.matches ? chatClose : mInput).focus({ preventScroll: true });
    } else ctx.fn.render();
    syncModal();
  }

  async function sendRound() {
    const n = curRound().current;
    const open = Core.state.questions.filter((q) => roundOf(q) === n && !Core.lockOf(q.id)).length;
    const props = Core.state.ideas.filter((i) => i.status === "new").length;
    if (
      open &&
      !(await confirmAct({
        title: `Send round ${n} to Claude?`,
        ok: "Send anyway",
        safe: "Keep answering",
        danger: false,
        body: `${open} question${open > 1 ? "s are" : " is"} still open in round ${n}.${props ? ` ${props} pending proposal${props > 1 ? "s go" : " goes"} along.` : ""}`,
      }))
    )
      return;
    if (curRound().current === n && curRound().status === "open") Core.sendRound().catch(fail);
  }
  function roundAction() {
    if (!Core.me.isOwner) {
      const active = !curRound().ready;
      return Core.markReady(active)
        .then(() =>
          flash(active ? "Marked ready. The host sends it to Claude." : "No longer marked ready."),
        )
        .catch(fail);
    }
    return sendRound();
  }
  function lockTopAnswer() {
    const { tieList, tiePop, lockBtn } = ctx.dom;
    Core.lock(ui.cur).catch((e) => {
      if (e?.error !== "tie") return fail(e);
      const by = Object.fromEntries(Core.answersFor(ui.cur).map((a) => [a.cid, a]));
      tieList.replaceChildren(
        ...e.tied
          .filter((c) => by[c])
          .map((c) => {
            const a = by[c];
            const li = E("li", "vf-tieitem");
            const who = a.claude ? (a.rec ? "Claude, recommended" : "Claude") : disp(a.name);
            const pickB = btn("vf-btn vf-btn-brass vf-btn-sm", "Lock this one");
            pickB.setAttribute("aria-label", `Lock the answer from ${who}`);
            pickB.onclick = () => {
              closePop();
              Core.lock(ui.cur, c)
                .then(() => flash("Locked."))
                .catch(fail);
            };
            const text = clampBox("vf-tietxt");
            fillClamp(text, "tie:" + c, a.text, `Answer from ${who}`, "");
            li.append(E("span", "vf-card-name", who), text, pickB);
            return li;
          }),
      );
      openSurface(tiePop, lockBtn);
    });
  }
  on(root, "click", (e) => {
    if (e.target.closest?.(".vf-popx") && ui.pop?.contains(e.target)) closeSurface();
  });

  Object.assign(ctx.fn, {
    applyTheme,
    setTheme,
    cycleTheme,
    paintTheme,
    setTab,
    setMode,
    showMode,
    markSeen,
    select,
    step,
    stopAdvance,
    armAdvance,
    focusQuestion,
    setFollow,
    edges,
    placeNear,
    placePanel,
    openSurface,
    closeSurface,
    trapTab,
    closePop,
    activeSheet,
    syncModal,
    setChat,
    roundAction,
    lockTopAnswer,
  });
}
