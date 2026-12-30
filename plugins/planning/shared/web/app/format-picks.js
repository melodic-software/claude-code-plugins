import { RESULTS_HINT, resetFor, sync } from "./dom.js";
import { icon } from "./icons.js";

export function initFormatPicks(ctx) {
  const {
    Core,
    E,
    OTHER,
    ui,
    phone,
    on,
    tapW,
    btn,
    ibtn,
    Kit,
    qById,
    myRec,
    readOnly,
    isMe,
    isFormat,
    optionsOf,
    realOptions,
    otherOf,
    savedPick,
    flash,
    fail,
    announce,
    confirmAct,
  } = ctx;
  const {
    fmtHint,
    fmtNote,
    multiList,
    scaleRow,
    scaleMin,
    scaleMid,
    scaleMax,
    rankList,
    otherBox,
    otherLbl,
    otherTa,
    otherCancel,
    otherSave,
    fmtActs,
    fmtSave,
    fmtClear,
    fmtOwn,
  } = ctx.dom;

  Object.assign(ui, { fdraft: {}, otherOpen: {}, otherText: {} });
  const FMT = { timer: 0, drag: null };
  const byText = (a, b) => (a < b ? -1 : a > b ? 1 : 0);
  const sameList = (a, b) => JSON.stringify(a || []) === JSON.stringify(b || []);
  function draftOf(q, rec = myRec(q.id)) {
    const d = ui.fdraft[q.id];
    if (q.format === "multi") return d?.options ?? rec?.picks ?? [];
    if (q.format === "rank") return d?.order ?? rec?.order ?? realOptions(q).map((o) => o.id);
    if (q.format === "scale") return d?.value ?? rec?.value ?? null;
    return null;
  }
  const MAX_OWN = 2000;
  function ownTooLong(text) {
    if (text.length <= MAX_OWN) return false;
    flash(`Shorten your own option to ${MAX_OWN} characters; it has ${text.length}.`);
    otherTa.focus();
    return true;
  }
  const useBefore = {};
  const ownText = (q, rec = myRec(q.id)) => ui.otherText[q.id] ?? (rec?.other ? rec.text : "");
  const ownChanged = (q, rec) =>
    (ui.otherText[q.id] ?? null) !== null &&
    ui.otherText[q.id].trim() !== (rec?.other ? rec.text : "");
  const rankDirty = (q, rec) => !sameList(draftOf(q, rec), rec?.order) || ownChanged(q, rec);
  function openOther(qid) {
    const q = qById(qid);
    if (!q || readOnly(q) || Core.lockOf(qid) || !otherOf(q)) return;
    ui.otherOpen[qid] = true;
    ui.otherText[qid] =
      ownText(q) || (q.format === "choice" && ctx.fn.earlyOf(q, myRec(qid))?.comment) || "";
    if (q.format === "multi" && !draftOf(q).includes(OTHER))
      ui.fdraft[qid] = { options: [...draftOf(q).filter((o) => o !== "none"), OTHER] };
    otherBox._q = null;
    ctx.fn.render();
    if (phone.matches) ctx.fn.setTab("answer");
    otherTa.focus({ preventScroll: true });
    otherTa.scrollIntoView?.({ block: "nearest" });
  }
  function renderOther(q, rec, ro) {
    const open =
      !!otherOf(q) &&
      !ro &&
      (!!ui.otherOpen[q.id] || (q.format === "multi" && draftOf(q, rec).includes(OTHER)));
    otherBox.hidden = !open;
    if (!open) return;
    if (otherBox._q !== q.id) {
      otherBox._q = q.id;
      otherTa.value = ownText(q, rec);
      Kit.grow(otherTa);
    }
    otherLbl.textContent =
      q.format === "multi" ? "Your own option, saved with your picks" : "Your own option";
    otherSave.hidden = q.format === "multi";
    otherSave.textContent =
      q.format === "rank"
        ? draftOf(q, rec).includes(OTHER)
          ? "Update in my ranking"
          : "Add to my ranking"
        : rec?.other
          ? "Save my option"
          : "Add my option";
  }
  otherSave.onclick = () => {
    const qid = ui.cur;
    const q = qById(qid);
    const text = otherTa.value.trim();
    if (!q) return;
    if (!text) {
      otherTa.focus();
      return flash("Write your own option first.");
    }
    if (ownTooLong(text)) return;
    const early = q.format === "rank" ? null : ctx.fn.earlyOf(q, myRec(qid));
    if (ctx.fn.earlyWaits(qid, early)) return;
    delete useBefore[qid];
    if (q.format === "rank") {
      ui.otherText[qid] = text;
      const cur = draftOf(q);
      ui.fdraft[qid] = { order: cur.includes(OTHER) ? cur : [...cur, OTHER] };
      ui.otherOpen[qid] = false;
      ctx.fn.render();
      announce(
        "Your own option is in your ranking. Move it where it belongs, then save your ranking.",
      );
      return fmtSave.focus({ preventScroll: true });
    }
    delete ui.otherText[qid];
    ui.otherOpen[qid] = false;
    Core.pickWith(qid, { option: OTHER }, { other: text, attachments: early?.attachments })
      .then(() => {
        if (early) ctx.fn.sentEarly(qid, early);
        flash("Your own option is in Answers, where others can back it.");
      })
      .catch((e) => {
        if (ui.otherText[qid] == null) {
          ui.otherText[qid] = text;
          ui.otherOpen[qid] = true;
        }
        fail(e);
        ctx.fn.render();
      });
  };
  const canUseClaude = (x, q) =>
    !!q &&
    x.kind === "ask" &&
    isMe(x.byCid) &&
    !!x.summary &&
    ["choice", "multi", "rank"].includes(q.format) &&
    !x.takenDown &&
    !(x.own && !x.published) &&
    !!otherOf(q) &&
    !readOnly(q) &&
    !Core.lockOf(q.id) &&
    !Core.state.ended &&
    !Core.state.youRemoved;
  async function useClaude(x, q) {
    if (!canUseClaude(x, q)) return;
    const rec = myRec(q.id);
    const had = savedPick(q, rec);
    if (
      had &&
      !(await confirmAct({
        title: "Replace your pick?",
        ok: "Replace",
        danger: false,
        body:
          q.format === "rank"
            ? "Claude's answer goes to the top of your ranking as your own option. You can edit its text, then save your ranking."
            : `Claude's answer becomes your ${q.format === "multi" ? "only pick" : "pick"}, as your own option. You can edit its text before you save it.`,
      }))
    )
      return;
    if (ui.cur !== q.id) ctx.fn.select(q.id, { manual: true });
    ctx.fn.setMode("focus");
    useBefore[q.id] = { fdraft: ui.fdraft[q.id], otherText: ui.otherText[q.id] };
    ui.otherText[q.id] = x.summary;
    if (q.format === "multi") ui.fdraft[q.id] = { options: [OTHER] };
    if (q.format === "rank")
      ui.fdraft[q.id] = { order: [OTHER, ...draftOf(q).filter((o) => o !== OTHER)] };
    openOther(q.id);
    otherTa.setSelectionRange(otherTa.value.length, otherTa.value.length);
    announce(
      x.summary.length > MAX_OWN
        ? `Claude's answer is in your own option. Shorten it to ${MAX_OWN} characters (it has ${x.summary.length}), then save it.`
        : "Claude's answer is in your own option. Edit it if you like, then save it.",
    );
  }
  const closeOther = (qid) => {
    ui.otherOpen[qid] = false;
    otherBox._q = null;
  };
  otherCancel.onclick = () => {
    const qid = ui.cur;
    const q = qById(qid);
    if (!q) return;
    const before = useBefore[qid];
    delete useBefore[qid];
    if (before) {
      if (before.fdraft === undefined) delete ui.fdraft[qid];
      else ui.fdraft[qid] = before.fdraft;
      if (before.otherText === undefined) delete ui.otherText[qid];
      else ui.otherText[qid] = before.otherText;
      closeOther(qid);
      return ctx.fn.render();
    }
    if (q.format === "multi") ui.fdraft[qid] = { options: draftOf(q).filter((o) => o !== OTHER) };
    delete ui.otherText[qid];
    closeOther(qid);
    ctx.fn.render();
  };
  on(otherTa, "input", () => {
    ui.otherText[ui.cur] = otherTa.value;
    Core.setTyping();
    const q = qById(ui.cur);
    if (q) paintFmtActs(q, myRec(q.id), readOnly(q) || !!Core.lockOf(q.id));
  });

  function renderPicks(q, rec, ro, hideResults) {
    const lk = Core.lockOf(q.id);
    const held = (what) =>
      lk
        ? q.purpose === "poll"
          ? "The poll is closed."
          : `Locked. The ${what} is decided.`
        : ro
          ? "Read-only now."
          : "";
    if (q.format === "multi") {
      const cur = draftOf(q, rec);
      resetFor(multiList, q.id);
      sync(
        multiList,
        optionsOf(q),
        (o) => o.id,
        () => {
          const li = E("li", "vf-check-row");
          const lab = E("label", "vf-check");
          const box = E("input", "vf-check-box");
          box.type = "checkbox";
          lab.append(box, E("span", "vf-check-l"));
          li.append(lab);
          box.onchange = () => toggleMulti(li._o, box.checked);
          li._box = box;
          return li;
        },
        (li, o) => {
          li._o = o;
          li._box.checked = cur.includes(o.id);
          li._box.disabled = ro;
          li.firstChild.lastChild.textContent = o.label;
          li.classList.toggle("vf-check-other", !!(o.other || o.none));
          li.dataset.on = String(li._box.checked);
        },
      );
      fmtHint.textContent = "Pick every option that fits, then save. Your picks are your vote.";
      fmtNote.textContent =
        held("choice") ||
        (rec?.picks?.length
          ? `You picked ${rec.picks.length}. Add a comment below if you like.`
          : hideResults
            ? RESULTS_HINT
            : "");
    } else if (q.format === "scale") {
      const v = draftOf(q, rec);
      const labels = q.labels || {};
      const mid = (q.min + q.max) % 2 === 0 ? (q.min + q.max) / 2 : null;
      const named = (n) =>
        (n === q.min ? labels.min : n === q.max ? labels.max : n === mid ? labels.mid : "") || "";
      scaleRow.setAttribute(
        "aria-label",
        `Your rating, ${q.min} (${labels.min}) to ${q.max} (${labels.max})`,
      );
      resetFor(scaleRow, q.id);
      sync(
        scaleRow,
        optionsOf(q),
        (o) => o.id,
        () => {
          const b = btn("vf-scale-btn");
          b.setAttribute("role", "radio");
          b.onclick = () => pickScale(+b._o.id, true);
          return b;
        },
        (b, o) => {
          const n = +o.id;
          const mine = v === n;
          b._o = o;
          b.textContent = o.id;
          b.setAttribute("aria-checked", String(mine));
          b.tabIndex = mine || (v == null && n === q.min) ? 0 : -1;
          b.disabled = ro;
          b.setAttribute("aria-label", named(n) ? `${n}, ${named(n)}` : String(n));
        },
      );
      scaleMin.textContent = `${q.min}: ${labels.min}`;
      scaleMax.textContent = `${q.max}: ${labels.max}`;
      scaleMid.textContent = labels.mid ? (mid == null ? labels.mid : `${mid}: ${labels.mid}`) : "";
      fmtHint.textContent = `${tapW()} a number from ${q.min} to ${q.max}, or use the arrow keys. It saves by itself.`;
      fmtNote.textContent =
        held("choice") ||
        (rec?.value == null
          ? hideResults
            ? RESULTS_HINT
            : ""
          : `You chose ${rec.value}. Add a comment below if you like.`);
    } else {
      const order = draftOf(q, rec);
      const n = order.length;
      resetFor(rankList, q.id);
      sync(
        rankList,
        order,
        (id) => id,
        buildRankItem,
        (li, id) => {
          const k = li._k;
          const i = order.indexOf(id);
          const own = id === OTHER;
          const label = own
            ? ownText(q, rec) || "Your own option"
            : optionsOf(q).find((o) => o.id === id)?.label || id;
          li._id = id;
          k.pos.textContent = String(i + 1);
          k.lab.textContent = own ? `Your own: ${label}` : label;
          k.grip.setAttribute(
            "aria-label",
            `${label}, position ${i + 1} of ${n}. Press up or down arrow to move it.`,
          );
          k.up.setAttribute("aria-label", `Move ${label} up`);
          k.down.setAttribute("aria-label", `Move ${label} down`);
          k.up.disabled = ro || i === 0;
          k.down.disabled = ro || i === n - 1;
          k.grip.disabled = ro;
          k.edit.hidden = k.rm.hidden = !own || ro;
          li.classList.toggle("vf-rank-own", own);
        },
      );
      rankList.classList.toggle("vf-rank-ro", ro);
      fmtHint.textContent =
        "Put every option in order, best first: drag the handle, or use the arrows. Then save your ranking.";
      const saved = !!rec?.order?.length;
      const dirty = rankDirty(q, rec);
      fmtNote.textContent =
        held("order") ||
        (saved && !dirty
          ? "Your ranking is saved. Add a comment below if you like."
          : saved
            ? "Not saved yet: save to update your ranking."
            : hideResults
              ? RESULTS_HINT
              : "Not saved yet.");
    }
    fmtHint.hidden = ro;
    paintFmtActs(q, rec, ro);
  }
  function paintFmtActs(q, rec, ro) {
    const saved = !!savedPick(q, rec);
    fmtActs.hidden = !isFormat(q) || ro;
    if (fmtActs.hidden) return;
    fmtSave.hidden = q.format === "scale";
    fmtOwn.hidden =
      q.format !== "rank" || !otherOf(q) || draftOf(q, rec).includes(OTHER) || !!ui.otherOpen[q.id];
    if (q.format === "multi") {
      const cur = draftOf(q, rec);
      const dirty =
        !sameList([...cur].sort(byText), [...(rec?.picks || [])].sort(byText)) ||
        (cur.includes(OTHER) && ownChanged(q, rec));
      fmtSave.textContent = saved ? "Update my picks" : "Save my picks";
      fmtSave.setAttribute("aria-disabled", String(!cur.length || !dirty));
      fmtClear.textContent = "Clear my picks";
    } else if (q.format === "rank") {
      fmtSave.textContent = saved ? "Update my ranking" : "Save my ranking";
      fmtSave.setAttribute("aria-disabled", String(saved && !rankDirty(q, rec)));
      fmtClear.textContent = "Clear my ranking";
    } else fmtClear.textContent = "Clear my choice";
    fmtClear.hidden = !saved;
  }
  fmtOwn.onclick = () => openOther(ui.cur);
  function toggleMulti(o, checked) {
    const q = qById(ui.cur);
    if (!q) return;
    if (o.other) {
      if (checked) return openOther(q.id);
      return otherCancel.click();
    }
    if (o.none && checked) {
      closeOther(q.id);
      ui.fdraft[q.id] = { options: ["none"] };
      return ctx.fn.render();
    }
    const cur = new Set(draftOf(q));
    checked ? cur.add(o.id) : cur.delete(o.id);
    if (checked) cur.delete("none");
    ui.fdraft[q.id] = {
      options: optionsOf(q)
        .map((x) => x.id)
        .filter((id) => cur.has(id)),
    };
    ctx.fn.render();
  }
  const commentOf = (rec) => (rec?.other ? "" : rec?.text || "");
  fmtSave.onclick = () => {
    const qid = ui.cur;
    const q = qById(qid);
    const rec = myRec(qid);
    if (!q || fmtSave.getAttribute("aria-disabled") === "true") {
      if (q?.format === "multi" && !draftOf(q, rec).length)
        flash("Pick at least one option first.");
      return;
    }
    const list = draftOf(q, rec);
    const own = list.includes(OTHER) ? ownText(q, rec).trim() : null;
    if (own === "") {
      openOther(qid);
      return flash("Write your own option first.");
    }
    if (own != null && ownTooLong(own)) return;
    const fields = q.format === "multi" ? { options: list } : { order: list };
    const early = ctx.fn.earlyOf(q, rec);
    if (ctx.fn.earlyWaits(qid, early)) return;
    const draft = ui.fdraft[qid];
    const ownDraft = ui.otherText[qid];
    delete useBefore[qid];
    delete ui.fdraft[qid];
    delete ui.otherText[qid];
    closeOther(qid);
    const sent = own == null ? early : early?.attachments && { attachments: early.attachments };
    Core.pickWith(
      qid,
      fields,
      own == null
        ? early || { comment: commentOf(rec) }
        : { other: own, attachments: sent?.attachments },
    )
      .then(() => {
        if (sent) ctx.fn.sentEarly(qid, sent);
        flash(
          q.format === "multi"
            ? `Your picks are saved${sent?.comment ? " with your comment" : ""}.`
            : `Your ranking is saved${sent?.comment ? " with your comment" : ""}.`,
        );
      })
      .catch((e) => {
        if (draft && !ui.fdraft[qid]) ui.fdraft[qid] = draft;
        if (ownDraft != null && ui.otherText[qid] == null) ui.otherText[qid] = ownDraft;
        fail(e);
        ctx.fn.render();
      });
  };
  fmtClear.onclick = () => {
    const qid = ui.cur;
    const q = qById(qid);
    const rec = myRec(qid);
    if (!q || !savedPick(q, rec)) return;
    const fields =
      q.format === "multi"
        ? { options: [] }
        : q.format === "rank"
          ? { order: [] }
          : { value: null };
    clearTimeout(FMT.timer);
    Core.pickWith(qid, fields, { comment: commentOf(rec) })
      .then(() => {
        delete ui.fdraft[qid];
        delete ui.otherText[qid];
        closeOther(qid);
        flash(q.format === "rank" ? "Your ranking is cleared." : "Your pick is cleared.");
      })
      .catch(fail)
      .finally(() => ctx.fn.render());
  };
  function pickScale(n, now) {
    const qid = ui.cur;
    const q = qById(qid);
    if (!q || readOnly(q) || Core.lockOf(qid) || n < q.min || n > q.max) return;
    ui.fdraft[qid] = { value: n };
    ctx.fn.render();
    scaleRow._map?.get(String(n))?.focus({ preventScroll: true });
    clearTimeout(FMT.timer);
    const save = () => {
      const rec = myRec(qid);
      if (rec?.value === n) {
        delete ui.fdraft[qid];
        return ctx.fn.render();
      }
      const early = ctx.fn.earlyOf(q, rec);
      if (ctx.fn.earlyWaits(qid, early)) return ctx.fn.render();
      delete ui.fdraft[qid];
      Core.pickWith(qid, { value: n }, early || { comment: commentOf(rec) })
        .then(() => {
          if (early) ctx.fn.sentEarly(qid, early);
          announce(`You chose ${n}.`);
          ctx.fn.armAdvance(qid);
        })
        .catch(fail)
        .finally(() => ctx.fn.render());
    };
    if (now) save();
    else FMT.timer = setTimeout(save, 450);
  }
  on(scaleRow, "keydown", (e) => {
    const q = qById(ui.cur);
    if (!q || q.format !== "scale") return;
    const o = e.target.closest?.(".vf-scale-btn")?._o;
    const v = o ? +o.id : (draftOf(q) ?? q.min);
    const to = {
      ArrowRight: v + 1,
      ArrowUp: v + 1,
      ArrowLeft: v - 1,
      ArrowDown: v - 1,
      Home: q.min,
      End: q.max,
    }[e.key];
    if (to == null) return;
    e.preventDefault();
    e.stopPropagation();
    pickScale(Math.min(q.max, Math.max(q.min, to)));
  });
  function buildRankItem() {
    const li = E("li", "vf-rank-item");
    const grip = btn("vf-rank-grip");
    grip.append(icon("grip"));
    const pos = E("span", "vf-rank-pos");
    const lab = E("span", "vf-rank-l");
    const edit = btn("vf-lbtn vf-rank-edit", "Edit");
    const rm = ibtn("vf-tbtn vf-icon-btn vf-rank-rm", "x", "Take your own option out");
    const up = ibtn("vf-tbtn vf-icon-btn vf-rank-up", "chevU", "Move up");
    const down = ibtn("vf-tbtn vf-icon-btn vf-rank-down", "chevD", "Move down");
    li.append(grip, pos, lab, edit, rm, up, down);
    li._k = { grip, pos, lab, edit, rm, up, down };
    up.onclick = () => moveRank(li._id, -1, "up");
    down.onclick = () => moveRank(li._id, 1, "down");
    grip.onkeydown = (e) => {
      if (e.key !== "ArrowUp" && e.key !== "ArrowDown") return;
      e.preventDefault();
      e.stopPropagation();
      moveRank(li._id, e.key === "ArrowUp" ? -1 : 1, "grip");
    };
    edit.onclick = () => openOther(ui.cur);
    rm.onclick = () => {
      const q = qById(ui.cur);
      if (!q) return;
      ui.fdraft[q.id] = { order: draftOf(q).filter((o) => o !== OTHER) };
      ctx.fn.render();
      fmtSave.focus({ preventScroll: true });
    };
    grip.onpointerdown = (e) => {
      if ((e.pointerType === "mouse" && e.button !== 0) || grip.disabled) return;
      e.preventDefault();
      FMT.drag = { id: li._id, pointer: e.pointerId, moved: false };
      try {
        rankList.setPointerCapture(e.pointerId);
      } catch {}
      li.classList.add("vf-dragging");
    };
    return li;
  }
  function moveRank(id, d, refocus) {
    const q = qById(ui.cur);
    if (!q || readOnly(q) || Core.lockOf(q.id)) return;
    const order = [...draftOf(q)];
    const i = order.indexOf(id);
    const j = i + d;
    if (i < 0 || j < 0 || j >= order.length) return;
    order.splice(j, 0, ...order.splice(i, 1));
    ui.fdraft[q.id] = { order };
    ctx.fn.render();
    const k = rankList._map?.get(id)?._k;
    const to =
      refocus === "up" && j === 0
        ? k?.down
        : refocus === "down" && j === order.length - 1
          ? k?.up
          : k?.[refocus];
    to?.focus({ preventScroll: true });
    announce(`Moved to position ${j + 1} of ${order.length}.`);
  }
  on(rankList, "pointermove", (e) => {
    const dr = FMT.drag;
    if (!dr || e.pointerId !== dr.pointer) return;
    const q = qById(ui.cur);
    if (!q) return;
    const order = [...draftOf(q)];
    const from = order.indexOf(dr.id);
    let to = 0;
    for (const li of rankList.children) {
      if (li._id === dr.id) continue;
      const r = li.getBoundingClientRect();
      if (e.clientY > r.top + r.height / 2) to++;
    }
    if (from < 0 || to === from) return;
    order.splice(to, 0, ...order.splice(from, 1));
    ui.fdraft[q.id] = { order };
    dr.moved = true;
    ctx.fn.render();
  });
  const endDrag = (e) => {
    const dr = FMT.drag;
    if (!dr || e.pointerId !== dr.pointer) return;
    FMT.drag = null;
    try {
      rankList.releasePointerCapture(e.pointerId);
    } catch {}
    const li = rankList._map?.get(dr.id);
    li?.classList.remove("vf-dragging");
    if (dr.moved) {
      const q = qById(ui.cur);
      announce(
        `Moved to position ${draftOf(q).indexOf(dr.id) + 1}. Save your ranking when it is right.`,
      );
    }
  };
  on(rankList, "pointerup", endDrag);
  on(rankList, "pointercancel", endDrag);

  Object.assign(ctx.fn, {
    draftOf,
    ownText,
    ownChanged,
    openOther,
    renderOther,
    canUseClaude,
    useClaude,
    renderPicks,
    paintFmtActs,
  });
}
