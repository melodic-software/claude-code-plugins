import { shrinkShot } from "./crypto.js";
import {
  ctxLines,
  LATER_ASK,
  MAX_REPORT_IMAGES,
  MAX_ROUND,
  PARK_ASK,
  plural,
  REP_WORD,
  setKids,
  sync,
} from "./dom.js";

export function initProposalsReports(ctx) {
  const {
    Core,
    E,
    ui,
    on,
    btn,
    ibtn,
    lbtn,
    zoomTag,
    Kit,
    dialogEl,
    panel,
    showMore,
    guarded,
    flash,
    fail,
    curRound,
    closedToMe,
    disp,
    isMe,
    whoLine,
    since,
    clampBox,
    fillClamp,
    attRowEl,
    fillAtts,
    paintSlot,
    attWaits,
    attExtra,
    menuShow,
  } = ctx;

  function proposalActs(getI) {
    const question = btn("vf-btn vf-btn-primary vf-btn-sm vf-prop-q", "Make it a question");
    const park = btn("vf-btn vf-btn-ghost vf-btn-sm vf-prop-park", "Park");
    const later = btn("vf-btn vf-btn-ghost vf-btn-sm vf-prop-later", "Later");
    const restore = lbtn(
      "vf-btn vf-btn-ghost vf-btn-sm vf-prop-restore",
      "restore",
      "Back to Proposed",
    );
    question.onclick = () =>
      Core.proposal(getI().id, "question")
        .then((r) => flash(`Added to round ${r.round ?? curRound().current + 1}.`))
        .catch(fail);
    park.onclick = guarded(PARK_ASK, () =>
      Core.proposal(getI().id, "park")
        .then(() => flash("Parked."))
        .catch(fail),
    );
    later.onclick = guarded(LATER_ASK, () =>
      Core.later(getI().id, "Off this session's goal")
        .then(() => flash("Moved to Later. It becomes a tracker item when the session ends."))
        .catch(fail),
    );
    restore.onclick = () =>
      Core.proposal(getI().id, "restore")
        .then(() => flash("Back in Proposed."))
        .catch(fail);
    return { question, park, later, restore };
  }
  function paintPropActs(k, i) {
    k.park.hidden = i.status === "parked" || i.status === "later";
    k.later.hidden = i.status !== "new";
    k.restore.hidden = i.status === "new";
  }

  const proposePop = dialogEl("vf-pop vf-proposepop", { tag: "form", label: "Propose a question" });
  const propTa = E("textarea", "vf-ta");
  propTa.rows = 3;
  propTa.maxLength = 2000;
  propTa.id = "vf-prop-ta";
  const propLabel = E("label", "vf-asklabel", "What should the group be asked?");
  propLabel.htmlFor = propTa.id;
  const propRowB = E("div", "vf-crow");
  const propCancel = btn("vf-btn vf-btn-ghost", "Cancel");
  const propSend = E("button", "vf-btn vf-btn-primary", "Propose");
  propSend.type = "submit";
  const propK = Kit.composer(propTa, {
    send: () => proposePop.requestSubmit(),
    mentions: true,
    verb: "propose",
  });
  propRowB.append(propK.count, propK.hint, propCancel, propSend);
  proposePop.append(
    E("h2", "vf-pop-title", "Propose a question"),
    propLabel,
    propTa,
    E(
      "p",
      "vf-pop-note",
      "It goes to Proposed. Claude places it in the next round or says why not.",
    ),
    propRowB,
  );

  const PP = panel("Proposed questions", "Proposed questions");
  const propSeg = E("div", "vf-seg vf-seg-sm");
  propSeg.setAttribute("role", "group");
  propSeg.setAttribute("aria-label", "Show");
  const propNewBtn = btn("vf-seg-btn");
  const propNotBtn = btn("vf-seg-btn");
  const propParkBtn = btn("vf-seg-btn");
  propSeg.append(propNewBtn, propNotBtn, propParkBtn);
  PP.tools.append(propSeg);
  const propMore = showMore("proposals", 20);
  PP.list.after(propMore.foot);
  const nextRoom = () => {
    const n = Core.state.rounds.length + 1;
    const cap = Math.min(MAX_ROUND, Core.state.settings.roundCap || MAX_ROUND);
    return Math.max(0, cap - Core.state.questions.filter((q) => q.round === n).length);
  };
  const propAllRow = E("div", "vf-pp-actions");
  const propAll = btn("vf-btn vf-btn-primary vf-btn-sm vf-prop-all");
  const propAllWhy = E("p", "vf-pop-note vf-prop-all-why");
  propAllRow.append(propAll, propAllWhy);
  PP.note.after(propAllRow);
  let propAllIds = [];
  propAll.onclick = guarded(
    () => {
      propAllIds = Core.state.ideas.filter((i) => i.status === "new").map((i) => i.id);
      const n = propAllIds.length;
      if (n > nextRoom()) {
        propAllIds = [];
        ctx.fn.render();
        return null;
      }
      return (
        n && {
          title: `Approve all ${plural(n, "proposal")}?`,
          ok: `Approve ${n}`,
          body: "Each becomes a question in the next round, as Make it a question does, and its author hears so. Claude does not place them.",
          danger: false,
        }
      );
    },
    () => {
      if (!propAllIds.length) return;
      propAll.disabled = true;
      Core.approveProposals(propAllIds)
        .then((r) => flash(`Added ${plural(r.questions.length, "question")} to round ${r.round}.`))
        .catch(fail)
        .finally(() => {
          propAll.disabled = false;
        });
    },
  );
  const PROP_TABS = [
    [propNewBtn, "new"],
    [propNotBtn, "notplaced"],
    [propParkBtn, "parked"],
  ];
  for (const [b, f] of PROP_TABS)
    b.onclick = () => {
      ui.propFilter = f;
      ctx.fn.render();
    };

  const tiePop = dialogEl("vf-pop vf-tiepop", { label: "Pick the answer to lock" });
  const tieList = E("ul", "vf-tielist");
  tieList.setAttribute("role", "list");
  tiePop.append(
    E("h2", "vf-pop-title", "Tied on votes"),
    E("p", "vf-pop-note", "Pick the one to lock. Claude's recommendation is listed first."),
    tieList,
  );

  function openPropose(text) {
    const from = document.activeElement;
    if (ui.chatOpen) ctx.fn.setChat(false);
    if (text != null) propTa.value = text;
    paintSlot(ctx.slots.propSlot);
    ctx.fn.openSurface(proposePop, ctx.dom.proposeBtn);
    proposePop._return = from;
  }
  const propBack = () => {
    const r = proposePop._return;
    ctx.fn.closePop();
    (r?.isConnected && r.offsetParent ? r : ctx.dom.proposeBtn).focus({ preventScroll: true });
  };
  propCancel.onclick = propBack;
  proposePop.onsubmit = (e) => {
    e.preventDefault();
    const text = propTa.value.trim();
    if (!text) return propTa.focus();
    const propSlot = ctx.slots.propSlot;
    if (attWaits(propSlot)) return;
    propSend.disabled = true;
    const ex = attExtra(propSlot);
    Core.idea(text, ex)
      .then(() => {
        propTa.value = "";
        propSlot.sent(ex);
        propBack();
        flash("Proposed. You can see it under Your proposals.");
      })
      .catch(fail)
      .finally(() => {
        propSend.disabled = false;
      });
  };

  const reportPop = dialogEl("vf-pop vf-reportpop", { tag: "form", label: "Report a problem" });
  const repTa = E("textarea", "vf-ta");
  repTa.rows = 3;
  repTa.maxLength = 2000;
  repTa.id = "vf-rep-ta";
  repTa.required = true;
  const repLabel = E("label", "vf-asklabel", "What went wrong?");
  repLabel.htmlFor = repTa.id;
  const repK = Kit.composer(repTa, { send: () => reportPop.requestSubmit() });
  const repCount = repK.count;
  const repSent = E("ul", "vf-rep-sent");
  repSent.setAttribute("aria-label", "Sent with this report");
  const repErr = E("p", "vf-rep-err");
  repErr.setAttribute("role", "alert");
  const repRow = E("div", "vf-crow");
  const repCancel = btn("vf-btn vf-btn-ghost", "Cancel");
  const repSend = E("button", "vf-btn vf-btn-primary", "Send report");
  repSend.type = "submit";
  repRow.append(repCount, repK.hint, repCancel, repSend);
  reportPop.append(
    E("h2", "vf-pop-title", "Report a problem"),
    repLabel,
    repTa,
    E(
      "p",
      "vf-pop-note",
      "Take a screenshot first, then add or paste it here. Only the host and Claude see your report.",
    ),
    E("h3", "vf-pop-sub", "Sent with this report"),
    repSent,
    repErr,
    repRow,
  );

  const myRepPop = dialogEl("vf-pop vf-reportpop vf-myreps", { label: "Your reports" });
  const myRepList = E("ul", "vf-plist vf-myrep-list");
  myRepList.setAttribute("role", "list");
  myRepPop.append(
    E("h2", "vf-pop-title", "Your reports"),
    E("p", "vf-pop-note", "Only you and the host see these."),
    myRepList,
  );

  const REP = { ctx: null };
  function shotSlot(field, changed, max = 1) {
    const input = E("input", "vf-rep-file");
    input.type = "file";
    input.accept = "image/png,image/jpeg,image/webp";
    input.hidden = true;
    input.multiple = max > 1;
    const b = lbtn(
      "vf-btn vf-btn-ghost vf-btn-sm vf-rep-attach",
      "clip",
      max > 1 ? "Add screenshots" : "Add a screenshot",
    );
    const chips = E("ul", "vf-reflist vf-attlist vf-attdraft");
    chips.setAttribute(
      "aria-label",
      max > 1 ? "Screenshots, not sent yet" : "Screenshot, not sent yet",
    );
    chips.hidden = true;
    const sl = {
      btn: b,
      chips,
      input,
      shots: [],
      gen: 0,
      get image() {
        return sl.shots[0]?.url || "";
      },
    };
    const paint = () => {
      chips.hidden = !sl.shots.length;
      b.hidden = sl.shots.length >= max;
      const all = sl.shots.map((x) => ({ src: x.url, title: "" }));
      chips.replaceChildren(
        ...sl.shots.map((x, i) => {
          const li = E("li", "vf-ref");
          const v = btn("vf-ref-img vf-uppic");
          const thumb = E("span", "vf-ref-thumb");
          const img = E("img");
          const cap = `Screenshot${sl.shots.length > 1 ? ` ${i + 1}` : ""}, ${x.w} × ${x.h}`;
          all[i].title = cap;
          li.dataset.kind = "image";
          img.src = x.url;
          img.alt = "";
          thumb.append(img, zoomTag());
          v.append(thumb, E("span", "vf-ref-cap", cap));
          v.setAttribute("aria-label", `View larger: ${cap}`);
          v.onclick = () => ctx.fn.openLb("att", null, i, v, { items: all, meta: "Not sent yet" });
          const rm = ibtn(
            "vf-tbtn vf-icon-btn vf-ref-x",
            "x",
            sl.shots.length > 1 ? `Remove screenshot ${i + 1}` : "Remove the screenshot",
          );
          rm.onclick = () => {
            sl.shots.splice(i, 1);
            paint();
            changed();
            (b.hidden ? chips.querySelectorAll(".vf-ref-img")[Math.max(0, i - 1)] : b)?.focus();
          };
          li.append(v, rm);
          return li;
        }),
      );
    };
    sl.clear = () => {
      sl.gen++;
      sl.shots = [];
      input.value = "";
      paint();
    };
    let line = Promise.resolve();
    const take = (files) => {
      const gen = sl.gen;
      line = line.then(async () => {
        if (gen !== sl.gen) return;
        const moved = document.activeElement === b;
        let err = "";
        for (const f of files) {
          if (max > 1 && sl.shots.length >= max) {
            err = `A report takes at most ${max} screenshots.`;
            break;
          }
          try {
            if (!["image/png", "image/jpeg", "image/webp"].includes(f.type))
              throw new Error("type");
            const x = await shrinkShot(f);
            if (gen !== sl.gen) return;
            sl.shots =
              max > 1
                ? [...sl.shots, { url: x.url, w: x.w, h: x.h }]
                : [{ url: x.url, w: x.w, h: x.h }];
          } catch {
            if (gen !== sl.gen) return;
            err = "That picture could not be added. Use a PNG, JPEG or WebP screenshot.";
          }
        }
        input.value = "";
        paint();
        changed(err);
        if (moved && b.hidden) chips.querySelector(".vf-ref:last-child .vf-ref-img")?.focus();
      });
      return line;
    };
    b.onclick = () => input.click();
    on(input, "change", () => {
      if (input.files?.length) take([...input.files]);
    });
    on(field, "paste", (e) => {
      const fs = [...(e.clipboardData?.files || [])].filter((x) => /^image\//.test(x.type));
      if (fs.length) {
        e.preventDefault();
        take(fs);
      }
    });
    return sl;
  }
  const repShot = shotSlot(
    repTa,
    (err) => {
      repErr.textContent = err || "";
      paintSent();
    },
    MAX_REPORT_IMAGES,
  );
  const repShotRow = E("div", "vf-crow vf-rep-shotrow");
  repShotRow.append(repShot.btn);
  repTa.after(repShot.chips, repShotRow);
  reportPop.append(repShot.input);
  function paintSent() {
    const c = REP.ctx;
    if (!c) return;
    const rows = [
      ...ctxLines(c),
      c.errors.length ? `Recent errors: ${c.errors.join("; ")}` : "Recent errors: none",
      ...repShot.shots.map(
        (x, i, all) =>
          `Your screenshot${all.length > 1 ? ` ${i + 1} of ${all.length}` : ""}, ${x.w} × ${x.h}`,
      ),
      "Not sent: your answers, the chat, this page's address or your sign-in",
    ];
    repSent.replaceChildren(...rows.map((t) => E("li", null, t)));
  }
  function openReport(anchor) {
    REP.ctx = Core.reportContext();
    repErr.textContent = "";
    paintSent();
    const { keysBtn, top } = ctx.dom;
    ctx.fn.openSurface(
      reportPop,
      anchor ||
        (keysBtn.offsetParent ? keysBtn : ctx.tabBtns.more.offsetParent ? ctx.tabBtns.more : top),
    );
  }
  const dropShot = () => {
    repShot.clear();
    paintSent();
  };
  const repBack = () => {
    const r = reportPop._return || reportPop._anchor;
    ctx.fn.closePop();
    if (r?.isConnected && r.offsetParent) r.focus({ preventScroll: true });
  };
  repCancel.onclick = repBack;
  reportPop.onsubmit = (e) => {
    e.preventDefault();
    const text = repTa.value.trim();
    if (!text) return repTa.focus();
    repSend.disabled = true;
    repErr.textContent = "";
    Core.report(
      text,
      REP.ctx,
      repShot.shots.map((x) => x.url),
    )
      .then(() => {
        repTa.value = "";
        Kit.paint(repK);
        dropShot();
        repBack();
        flash("Report sent. The host and Claude will look at it.");
      })
      .catch((x) => {
        repErr.textContent = `Not sent: ${x?.message || Core.errorText(x)}`;
      })
      .finally(() => {
        repSend.disabled = false;
      });
  };

  function makeMyRep() {
    const li = E("li", "vf-pitem vf-myrep");
    const head = E("div", "vf-rhead2");
    const status = E("span", "vf-chip vf-myrep-status");
    const when = E("span", "vf-meta");
    head.append(status, E("span", "vf-spacer"), when);
    const text = E("p", "vf-myrep-text");
    const adds = E("ul", "vf-myrep-adds");
    adds.setAttribute("role", "list");
    const form = E("form", "vf-myrep-add");
    const ta = E("textarea", "vf-ta");
    ta.rows = 2;
    ta.maxLength = 2000;
    ta.setAttribute("aria-label", "Add a line to this report");
    ta.placeholder = "Add a line";
    const send = E("button", "vf-btn vf-btn-primary vf-btn-sm", "Add");
    send.type = "submit";
    const err = E("p", "vf-rep-err");
    err.setAttribute("role", "alert");
    const aK = Kit.composer(ta, { send: () => form.requestSubmit(), verb: "add" });
    const shot = shotSlot(ta, (e) => {
      err.textContent = e || "";
    });
    const row = E("div", "vf-crow");
    row.append(aK.count, shot.btn, aK.hint, send);
    form.append(ta, shot.chips, row, shot.input, err);
    li.append(head, text, adds, form);
    li._k = { status, when, text, adds, form, ta, shot, send, err };
    form.onsubmit = (e) => {
      e.preventDefault();
      const t = ta.value.trim();
      if (!t && !shot.image) return ta.focus();
      send.disabled = true;
      err.textContent = "";
      Core.addToReport(li._r.id, t, shot.image)
        .then(() => {
          ta.value = "";
          Kit.paint(aK);
          shot.clear();
          flash("Added to your report. The host sees it.");
        })
        .catch((x) => {
          err.textContent = `Not added: ${x?.message || Core.errorText(x)}`;
        })
        .finally(() => {
          send.disabled = false;
        });
    };
    return li;
  }
  function fillMyRep(li, r) {
    const k = li._k;
    li._r = r;
    li.dataset.status = r.status;
    k.status.textContent = REP_WORD[r.status] || r.status;
    k.when.textContent = since(r.ts);
    k.text.textContent = r.text;
    const lines = r.adds.map((a) =>
      E("li", null, [a.text, a.image ? "Screenshot added" : ""].filter(Boolean).join(" · ")),
    );
    if (
      k.adds.childElementCount !== lines.length ||
      [...k.adds.children].some((c, i) => c.textContent !== lines[i].textContent)
    )
      k.adds.replaceChildren(...lines);
    k.adds.hidden = !lines.length;
    k.form.hidden = r.status === "resolved";
  }
  function renderMyReps(S) {
    const mine = (S.myReports || []).slice().sort((a, b) => b.ts - a.ts);
    menuShow("myreps", !!mine.length);
    if (myRepPop.hidden) return;
    sync(myRepList, mine, (r) => r.id, makeMyRep, fillMyRep);
  }

  function renderProposals(S, { me, mod, owner, cur, preparing, nextN }) {
    const { propRow, myProp, proposeBtn, railFoot } = ctx.dom;
    const withStatus = (s) => S.ideas.filter((i) => i.status === s).sort((a, b) => b.ts - a.ts);
    const props = withStatus("new");
    const notPlaced = withStatus("notplaced");
    const parked = withStatus("parked");
    propRow.hidden = !mod;
    propRow._count.textContent = String(props.length);
    propRow.classList.toggle("vf-has", props.length > 0);
    propRow.setAttribute("aria-label", `Proposed questions, ${props.length} waiting`);
    if (!mod && ui.pop === PP.pop) ctx.fn.closePop();
    propNewBtn.textContent = `New ${props.length}`;
    propNotBtn.textContent = `Not placed ${notPlaced.length}`;
    propParkBtn.textContent = `Parked ${parked.length}`;
    for (const [b, f] of PROP_TABS) b.setAttribute("aria-pressed", String(ui.propFilter === f));
    propAllRow.hidden = !me.isOwner || ui.propFilter !== "new" || !props.length;
    propAll.textContent = `Approve all ${props.length}`;
    const room = nextRoom();
    propAll.disabled = props.length > room;
    propAllWhy.hidden = !propAll.disabled;
    propAllWhy.textContent = room
      ? `Round ${S.rounds.length + 1} has room for ${room} more, not all ${props.length}. Park some or make them questions one by one.`
      : `Round ${S.rounds.length + 1} is full.`;
    PP.note.textContent =
      ui.propFilter === "new"
        ? `These go to Claude with round ${cur}${preparing ? " (already sent; they wait for the next send)" : ""}. Claude places each one. A question you make now joins round ${nextN}.`
        : ui.propFilter === "notplaced"
          ? "Claude did not place these and said why. Restore one to send it again."
          : "Parked proposals stay out of the round. Restore one to put it back in New.";
    const shown = mod
      ? ui.propFilter === "new"
        ? props
        : ui.propFilter === "notplaced"
          ? notPlaced
          : parked
      : [];
    sync(
      PP.list,
      propMore.page(shown, PP.list, "proposals:" + ui.propFilter),
      (i) => i.id,
      () => {
        const li = E("li", "vf-pitem");
        const t = clampBox();
        const from = E("div", "vf-pfrom");
        const acts = E("div", "vf-acts");
        const pa = proposalActs(() => li._i);
        const why = E("p", "vf-why");
        acts.append(pa.park, pa.later, pa.restore, pa.question);
        const att = attRowEl();
        li.append(t, why, from, att, acts);
        li._k = { t, att, why, from, ...pa };
        return li;
      },
      (li, i) => {
        const k = li._k;
        li._i = i;
        fillClamp(k.t, "p:" + i.id, i.text, `Proposal from ${disp(i.name)}`, "");
        fillAtts(k.att, i.att, `Proposal from ${disp(i.name)}`);
        k.why.textContent = i.reason ? `Claude: ${i.reason}` : "";
        k.why.hidden = !i.reason;
        const w = whoLine(i.cid, i.name, i.ts);
        if (i.via) w[1].textContent += ", from chat";
        setKids(k.from, w);
        paintPropActs(k, i);
        li.classList.toggle("vf-pitem-parked", i.status === "parked");
      },
    );
    PP.empty.hidden = shown.length > 0;
    PP.empty.textContent =
      ui.propFilter === "new"
        ? "Nothing proposed yet. Anyone can use Propose a question; a moderator can also propose a chat message."
        : ui.propFilter === "notplaced"
          ? "Claude placed everything so far."
          : "Nothing parked.";
    const host = owner ? disp(owner.name) : "the host";
    const mine = S.ideas
      .filter((i) => isMe(i.cid))
      .sort((a, b) => b.ts - a.ts)
      .slice(0, 4);
    const PSTAT = {
      new: `Waiting: goes to Claude with round ${preparing ? nextN : cur}`,
      notplaced: "Not placed",
      parked: `Parked by ${host}`,
      question: "Became a question",
      placed: "Placed by Claude",
      merged: "Merged into",
      suggested: "A suggested change on",
      later: "Later",
    };
    myProp.hidden = !mine.length;
    sync(
      myProp,
      mine,
      (i) => i.id,
      () => {
        const li = E("li", "vf-mp");
        li._att = attRowEl();
        li.append(clampBox("vf-mp-txt"), li._att, E("span", "vf-mp-stat"));
        return li;
      },
      (li, i) => {
        fillClamp(li.firstChild, "mp:" + i.id, i.text, "Your proposal", "");
        fillAtts(li._att, i.att, "Your proposal");
        const asQ =
          i.qid && !["merged", "suggested"].includes(i.status)
            ? ` as ${i.qid}`
            : i.qid
              ? ` ${i.qid}`
              : "";
        li.lastChild.textContent = PSTAT[i.status]
          ? `${PSTAT[i.status]}${asQ}${i.reason ? `: ${i.reason}` : ""}`
          : i.status;
        li.dataset.stat = i.status;
      },
    );
    proposeBtn.hidden = closedToMe();
    if (proposeBtn.hidden && ui.pop === proposePop) ctx.fn.closePop();
    railFoot.hidden = propRow.hidden && myProp.hidden && proposeBtn.hidden;
  }

  ctx.PP = PP;
  Object.assign(ctx.dom, { proposePop, propTa, propRowB, tiePop, tieList, reportPop, myRepPop });
  Object.assign(ctx.fn, {
    openPropose,
    openReport,
    proposalActs,
    paintPropActs,
    renderMyReps,
    renderProposals,
  });
}
