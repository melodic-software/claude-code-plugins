import {
  AV,
  BROWSER_NAME,
  COMFORT,
  canCancelSend,
  ctxBadge,
  ctxLines,
  isSentStatus,
  KIND_REQ,
  REPORT_ASK,
  sendLabel,
  sync,
} from "./dom.js";
import { GEN_LABEL } from "./inbox.js";

const QT = {
  request: "Request",
  proposal: "Proposal",
  suggestion: "Suggestion",
  merge: "Merge",
  upload: "Upload",
  ready: "Ready to send",
  join: "Join",
  report: "Problem",
  people: "Claude suggests",
  reopen: "Possibly reopened",
};
const WHY_WORD = {
  "same-name": "the same name",
  "was-offline": "the earlier one was offline when this one joined",
  "same-device": "the same kind of device",
  expected: "you told Claude to expect them",
};
const proposalText = (c) => {
  const why = `Why: ${c.reasons.map((r) => WHY_WORD[r] || r).join("; ")}.${c.note ? ` ${c.note}` : ""}`;
  return c.kind === "admit"
    ? `Let ${c.name} in? ${why}`
    : `${c.name} may be ${c.toName}, back on another device or browser. ${why} Merge moves ${c.name}'s answers, votes and chat to ${c.toName} in one tap, and this browser carries on as ${c.toName}; it cannot be undone. Next time, send ${c.toName} their own link (Use on another device), so they come back as themselves.`;
};
const ordinal = (n) =>
  n + (n % 100 >= 11 && n % 100 <= 13 ? "th" : ["th", "st", "n" + "d", "rd"][n % 10] || "th");
const joinHint = (j) => {
  const hint = [j.device, BROWSER_NAME[j.browser]].filter(Boolean).join(" · ");
  return j.n ? ` (${ordinal(j.n)} waiting${hint ? `; ${hint}` : ""})` : "";
};

export function initHostView(ctx) {
  const {
    Core,
    E,
    ui,
    on,
    btn,
    ibtn,
    lbtn,
    Kit,
    countChips,
    showMore,
    clampBox,
    fillClamp,
    attRowEl,
    fillAtts,
    makeUpRow,
    fillUpRow,
    curRound,
    roundOf,
    qById,
    isMe,
    disp,
    youOr,
    since,
    av,
    paintWho,
    presState,
    presWord,
    presDot,
    awayFor,
    workingFor,
    inbox,
    failWaits,
    laterItems,
    laterLine,
    flash,
    fail,
    guarded,
  } = ctx;

  const hostV = E("div", "vf-hostv");
  const hostGrid = E("div", "vf-hostgrid");
  const hsec = (title, cls) => {
    const s = E("section", "vf-hsec " + (cls || ""));
    const h = E("div", "vf-hsec-head");
    const t = E("h2", "vf-hsec-title", title);
    const m = E("span", "vf-meta");
    h.append(t, m);
    s.append(h);
    s._h = h;
    s._t = t;
    s._m = m;
    return s;
  };
  const hRound = hsec("Round", "vf-hs-round");
  const hQueue = hsec("Queue", "vf-hs-queue");
  const hPeople = hsec("People", "vf-hs-people");
  const hLinks = hsec("Links and settings", "vf-hs-links");
  const hLater = hsec("Later", "vf-hs-later");
  const hRoundName = E("p", "vf-hround-name");
  const hSteps = ctx.fn.makeStepper();
  const hRoundNote = E("p", "vf-pop-note vf-hround-note");
  const hRoundRow = E("div", "vf-crow vf-hround-row");
  const hSend = btn("vf-btn vf-btn-primary vf-btn-sm", "Send round to Claude");
  const hCancel = btn("vf-btn vf-btn-ghost vf-btn-sm", "Cancel sending");
  const hReset = btn("vf-btn vf-btn-ghost vf-btn-sm vf-reset-round", "Reset round");
  hRoundRow.append(hCancel, hReset, hSend);
  const hGoalLabel = E("h3", "vf-pop-sub", "Goal");
  const hGoal = E("p", "vf-hgoal");
  const hGoalEdit = btn("vf-btn vf-btn-ghost vf-btn-sm", "Edit goal");
  const hGoalRow = E("div", "vf-hgoal-row");
  hGoalRow.append(hGoal, hGoalEdit);
  const hIntroLabel = E("label", "vf-pop-sub vf-hintro-l", "Why you're here");
  hIntroLabel.htmlFor = "vf-hintro";
  const hIntroIn = E("textarea", "vf-ta vf-hintro");
  hIntroIn.id = "vf-hintro";
  hIntroIn.maxLength = 600;
  hIntroIn.rows = 3;
  hIntroIn.placeholder =
    "Who is asking, why, about how long it takes, and what happens to the answers";
  const hIntroRow = E("div", "vf-crow");
  const hIntroCount = Kit.composer(hIntroIn, { counterFrom: 500 }).count;
  const hIntroSave = btn("vf-btn vf-btn-primary vf-btn-sm", "Save introduction");
  hIntroRow.append(hIntroCount, E("span", "vf-spacer"), hIntroSave);
  const hIntroShown = E("p", "vf-hgoal vf-hintro-shown");
  hRound.append(
    hRoundName,
    hSteps,
    hRoundNote,
    hRoundRow,
    hGoalLabel,
    hGoalRow,
    hIntroLabel,
    hIntroShown,
    hIntroIn,
    hIntroRow,
  );

  const qFilters = E("div", "vf-chips vf-qfilters");
  qFilters.setAttribute("role", "group");
  qFilters.setAttribute("aria-label", "Show in the queue");
  const qfBtns = countChips(
    qFilters,
    [
      ["all", "All"],
      ["request", "Requests"],
      ["proposal", "Proposals"],
      ["suggestion", "Suggestions"],
      ["merge", "Merges"],
      ["upload", "Uploads"],
      ["report", "Problems"],
      ["ready", "Ready"],
    ],
    "hostFilter",
  );
  const queueList = E("ul", "vf-queue");
  queueList.setAttribute("role", "list");
  const queueEmpty = E("p", "vf-empty vf-empty-sm");
  const queueMore = showMore("queue", 20);
  hQueue.append(qFilters, queueList, queueMore.foot, queueEmpty);

  const pFilters = E("div", "vf-chips vf-pfilters");
  pFilters.setAttribute("role", "group");
  pFilters.setAttribute("aria-label", "Show people");
  const pfBtns = countChips(
    pFilters,
    [
      ["all", "All"],
      ["active", "Active"],
      ["away", "Away"],
      ["offline", "Offline"],
      ["behind", "Behind"],
      ["removed", "Removed"],
    ],
    "peopleFilter",
  );
  const pFind = E("input", "vf-input vf-pfind");
  pFind.type = "search";
  pFind.placeholder = "Find a person";
  pFind.setAttribute("aria-label", "Find a person by name");
  on(pFind, "input", () => {
    ui.peopleFind = pFind.value;
    ctx.fn.render();
  });
  const peopleList = E("ul", "vf-hpeople");
  peopleList.setAttribute("role", "list");
  const peopleEmpty = E("p", "vf-empty vf-empty-sm");
  const peopleMore = showMore("people", 25);
  hPeople.append(pFilters, pFind, peopleList, peopleMore.foot, peopleEmpty);

  const hShare = lbtn("vf-btn vf-btn-ghost vf-btn-sm", "link", "Share the guest link");
  const hNewGuest = btn("vf-btn vf-btn-ghost vf-btn-sm", "New guest link");
  const hNewOwner = btn("vf-btn vf-btn-ghost vf-btn-sm", "New owner link");
  const hSettings = lbtn("vf-btn vf-btn-ghost vf-btn-sm", "gear", "Session settings");
  const hLinkRow = E("div", "vf-hlinks");
  hLinkRow.append(hShare, hNewGuest, hNewOwner, hSettings);
  const hEnd = btn("vf-btn vf-btn-ghost vf-btn-sm vf-btn-danger");
  const hEndNote = E("p", "vf-pop-note");
  hLinks.append(hLinkRow, hEndNote, hEnd);

  const laterNote = E("p", "vf-pop-note");
  const laterList = E("ul", "vf-plist vf-laterlist");
  laterList.setAttribute("role", "list");
  const laterEmpty = E(
    "p",
    "vf-empty vf-empty-sm",
    "Nothing parked for later. Proposals that are off the goal land here.",
  );
  const laterMore = showMore("later", 10);
  hLater.append(laterNote, laterList, laterMore.foot, laterEmpty);

  const hColA = E("div", "vf-hcol");
  const hColB = E("div", "vf-hcol");
  hColA.append(hRound, hPeople, hLinks);
  hColB.append(hQueue, hLater);
  hostGrid.append(hColA, hColB);
  hostV.append(hostGrid);

  on(hIntroIn, "input", () => {
    ui.introDirty = hIntroIn.value.trim() !== (Core.state.intro || "");
    hIntroSave.disabled = !ui.introDirty;
  });
  hIntroSave.onclick = () => {
    hIntroSave.disabled = true;
    Core.setIntro(hIntroIn.value.trim())
      .then(() => {
        ui.introDirty = false;
        flash("Introduction saved. Guests see it before question 1.");
        ctx.fn.render();
      })
      .catch((e) => {
        hIntroSave.disabled = false;
        fail(e);
      });
  };
  hGoalEdit.onclick = () => {
    if (!ctx.dom.titles.offsetParent) return;
    ctx.fn.startGoalEdit();
  };
  hSend.onclick = () => ctx.fn.roundAction(hSend);
  hCancel.onclick = () => ctx.dom.cancelSend.click();
  hReset.onclick = guarded(
    () => ({
      title: `Reset round ${curRound().current}?`,
      body: "Use this only if Claude stopped responding. The round reopens for answers and votes, and whatever Claude is still preparing for it will be refused. Send it again when it is ready.",
      ok: "Reset round",
      safe: "Keep waiting",
    }),
    () =>
      Core.resetRound()
        .then(() => flash("Round reopened. Send it again when it is ready."))
        .catch(fail),
  );
  hShare.onclick = () => ctx.fn.openSurface(ctx.dom.sharePop, hShare);
  hSettings.onclick = () => ctx.fn.openSurface(ctx.dom.settingsPop, hSettings);
  hNewGuest.onclick = () => ctx.dom.newGuestBtn.click();
  hNewOwner.onclick = () => ctx.dom.newOwnerBtn.click();
  hEnd.onclick = () => ctx.dom.endBtn.click();

  function queueItems(S) {
    const R = curRound();
    const out = [];
    const owner = Core.me.isOwner;
    if (owner)
      for (const r of S.requests || [])
        if (
          r.status === "pending" ||
          r.status === "running" ||
          (r.status === "failed" && failWaits(r))
        )
          out.push({ t: "request", id: "r:" + r.id, ts: r.ts, r });
    for (const i of S.ideas)
      if (i.status === "new") out.push({ t: "proposal", id: "p:" + i.id, ts: i.ts, i });
    for (const [qid, lst] of Object.entries(S.suggestions || {}))
      if (Core.lockOf(qid))
        for (const x of lst)
          if (x.status === "open") out.push({ t: "suggestion", id: "s:" + x.id, ts: x.ts, x, qid });
    if (owner)
      for (const m of S.mergeRequests || []) out.push({ t: "merge", id: "m:" + m.id, ts: m.ts, m });
    if (owner)
      for (const j of S.joinRequests || []) out.push({ t: "join", id: "j:" + j.pid, ts: j.ts, j });
    if (owner)
      for (const c of S.claudeProposals || [])
        out.push({ t: "people", id: "c:" + c.id, ts: c.ts, c });
    if (owner)
      for (const u of S.uploads || [])
        if (
          ["offered", "accepted", "uploading"].includes(u.status) ||
          (u.status === "done" && u.image && !u.shown && !isMe(u.cid))
        )
          out.push({ t: "upload", id: "u:" + u.id, ts: u.ts, u });
    if (owner)
      for (const f of S.reports || []) out.push({ t: "report", id: "f:" + f.id, ts: f.ts, f });
    if (owner)
      for (const i of inbox())
        if (i.kind === "reopen")
          out.push({ t: "reopen", id: "o:" + i.qid, ts: i.ts, qid: i.qid, o: i });
    if (R.ready && R.status === "open")
      out.push({ t: "ready", id: "ready:" + R.current, ts: R.ready.ts, ready: R.ready });
    return out.sort((a, b) => a.ts - b.ts);
  }
  function reopenText(qid, n, card) {
    const who = new Set();
    for (const e of Core.state.decisions)
      if (e.qid === qid) {
        if (e.kind === "late-disagree") who.add(e.cid);
        else who.clear();
      }
    const said = new Map(Core.answersFor(qid).map((a) => [a.ref, a.text]));
    return (
      `${n} late Disagree${n === 1 ? "" : "s"}. Locked: ${Core.lockOf(qid)?.text || ""}\nThe decision stands until you keep it or unlock it.` +
      (Core.state.disagreements[qid] || [])
        .filter((d) => who.has(d.cid) && d.card === card)
        .map(
          (d) =>
            `\n${disp(d.name)} disagrees with "${said.get(d.card) ?? "an answer"}": ${d.reason}`,
        )
        .join("")
    );
  }
  const ITEM = {
    request: {
      from: (it) => [it.r.cid, it.r.name],
      text: (it) => `${KIND_REQ[it.r.kind] || "Request"}: ${it.r.text}`,
    },
    proposal: { from: (it) => [it.i.cid, it.i.name], text: (it) => it.i.text },
    suggestion: {
      from: (it) => [it.x.cid, it.x.name],
      text: (it) => it.x.text + (it.x.note ? `\n\nWhy: ${it.x.note}` : ""),
    },
    merge: {
      from: (it) => [it.m.from, it.m.fromName],
      text: (it) =>
        `${it.m.fromName} says they were ${it.m.toName} before. Approve to join them: ${it.m.fromName}'s answers and votes move to ${it.m.toName}.`,
    },
    upload: { from: (it) => [it.u.cid, it.u.by], text: () => "" },
    report: {
      from: (it) => [it.f.cid, it.f.name],
      text: (it) =>
        `${it.f.status === "seen" ? "Seen. " : ""}${it.f.asked ? "Asked Claude. " : ""}${it.f.text}`,
    },
    join: {
      from: (it) => [it.j.pid, it.j.name],
      text: (it) => `Wants to join: ${it.j.name}${joinHint(it.j)}`,
    },
    people: { from: (it) => [it.c.cid, it.c.name], text: (it) => proposalText(it.c) },
    reopen: {
      from: (it) => [it.o.byCid, it.o.by],
      text: (it) => reopenText(it.qid, it.o.n, it.o.card),
    },
    ready: {
      from: (it) => [it.ready.cid, it.ready.by],
      text: (it) =>
        `${youOr(it.ready.cid, it.ready.by)} marked round ${curRound().current} ready to send.`,
    },
  };
  function shotReveal(show, alt, load) {
    const img = E("img", "vf-rep-shot");
    img.alt = alt;
    img.hidden = true;
    show.onclick = () => {
      show.disabled = true;
      load()
        .then((src) => {
          img.src = src;
          img.hidden = false;
          show.hidden = true;
        })
        .catch((e) => {
          show.disabled = false;
          fail(e);
        });
    };
    return img;
  }
  function makeQItem(it) {
    const li = E("li", "vf-qitem");
    li.dataset.t = it.t;
    const head = E("div", "vf-rhead2");
    const chip = E("span", "vf-chip");
    const who = E("span", "vf-pfrom");
    const qref = btn("vf-qref");
    head.append(chip, E("span", "vf-spacer"), qref);
    const text = clampBox();
    const extra = E("div", "vf-qextra");
    const acts = E("div", "vf-acts");
    const att = attRowEl();
    li.append(head, who, text, att, extra, acts);
    qref.onclick = () => {
      if (li._it.qid || li._it.r?.qid) ctx.fn.focusQuestion(li._it.qid || li._it.r.qid);
      else if (li._it.r) ctx.fn.openGeneral("r:" + li._it.r.id);
    };
    li._k = { chip, who, qref, text, att, extra, acts, sig: "" };
    if (it.t === "upload") {
      const row = makeUpRow(true);
      row.classList.add("vf-uprow-q");
      extra.append(row);
      li._k.up = row;
    }
    if (it.t === "report") {
      const rctx = E("ul", "vf-rep-sent");
      const pics = E("div", "vf-rep-pics");
      const adds = E("ul", "vf-myrep-adds vf-rep-adds");
      adds.setAttribute("aria-label", "Added by the reporter");
      extra.append(rctx, pics, adds);
      li._k.rep = { ctx: rctx, pics, adds };
    }
    return li;
  }
  function qAct(label, cls, run) {
    const b = btn(`vf-btn vf-btn-sm ${cls}`, label);
    b.onclick = run;
    return b;
  }
  function fillQItem(li, it) {
    const k = li._k;
    const owner = Core.me.isOwner;
    li._it = it;
    k.chip.textContent = QT[it.t];
    k.chip.className =
      "vf-chip " + ({ request: "vf-chip-accent", ready: "vf-chip-brass" }[it.t] || "vf-chip-quiet");
    const person = ITEM[it.t].from(it);
    paintWho(k.who, person[0], person[1], it.ts);
    const qid = it.qid || it.r?.qid || it.u?.qid || it.f?.ctx.qid || "";
    const q = qid && qById(qid);
    const general = !!it.r && !it.r.qid;
    k.qref.hidden = !q && !general;
    if (!k.qref.hidden) {
      k.qref.textContent = q ? q.id : GEN_LABEL;
      k.qref.setAttribute(
        "aria-label",
        q ? `Open ${q.id}: ${q.text}` : "General: about the whole session",
      );
    }
    const txt = ITEM[it.t].text(it);
    k.text.hidden = !txt;
    if (txt)
      fillClamp(
        k.text,
        "q:" + it.id,
        txt,
        `${QT[it.t]} from ${disp(person[1] || "someone")}`,
        q ? `${q.id}: ${q.text}` : "",
      );
    if (k.up) fillUpRow(k.up, it.u);
    if (k.rep) {
      const c = it.f.ctx;
      const ctxRows = [...ctxLines(c), ...c.errors.map((e) => `Error: ${e}`)];
      const ctxSig = JSON.stringify(ctxRows);
      if (k.rep.ctx._sig !== ctxSig) {
        k.rep.ctx._sig = ctxSig;
        k.rep.ctx.replaceChildren(...ctxRows.map((t) => E("li", null, t)));
      }
      const nPics = it.f.images || (it.f.image ? 1 : 0);
      if (k.rep.pics._n !== nPics) {
        k.rep.pics._n = nPics;
        k.rep.pics.replaceChildren(
          ...Array.from({ length: nPics }, (_, i) => {
            const of = nPics > 1 ? ` ${i + 1} of ${nPics}` : "";
            const w = E("div", "vf-rep-pic");
            const show = btn("vf-btn vf-btn-ghost vf-btn-sm", `Show screenshot${of}`);
            w.append(
              show,
              shotReveal(show, `The reporter's screenshot${of}`, () =>
                Core.reportImage(li._it.f.id, null, i ? i + 1 : null),
              ),
            );
            return w;
          }),
        );
      }
      k.rep.pics.hidden = !nPics;
      const sig = JSON.stringify(it.f.adds);
      if (k.rep.adds._sig !== sig) {
        k.rep.adds._sig = sig;
        k.rep.adds.replaceChildren(
          ...it.f.adds.map((a, i) => {
            const row = E("li", null, `Added: ${a.text || "a screenshot"}`);
            if (a.image) {
              const b = btn("vf-lbtn", "Show screenshot");
              row.append(
                " ",
                b,
                shotReveal(b, "The reporter's added screenshot", () =>
                  Core.reportImage(li._it.f.id, i + 1),
                ),
              );
            }
            return row;
          }),
        );
      }
      k.rep.adds.hidden = !it.f.adds.length;
    }
    fillAtts(
      k.att,
      (it.r || it.i || it.x)?.att,
      `${QT[it.t]} from ${disp(person[1] || "someone")}`,
    );
    const sig = [
      it.t,
      it.r?.status,
      it.u?.status,
      it.f?.status,
      it.f?.asked,
      owner,
      Core.canModerate(),
    ].join("|");
    if (k.sig === sig) return;
    k.sig = sig;
    const a = [];
    if (it.t === "request" && owner) {
      const ra = ctx.fn.reqActs(() => li._it.r);
      ctx.fn.paintReqActs(ra, it.r);
      a.push(...[ra.decline, ra.run, ra.failB, ra.rerun].filter((b) => !b.hidden));
      a.push(qAct("Review in Inbox", "vf-btn-ghost", () => ctx.fn.openReview(li._it.id)));
    }
    if (it.t === "proposal" && Core.canModerate()) {
      const pa = ctx.fn.proposalActs(() => li._it.i);
      ctx.fn.paintPropActs(pa, it.i);
      a.push(...[pa.park, pa.later, pa.restore, pa.question].filter((b) => !b.hidden));
    }
    if (it.t === "suggestion" && Core.canModerate())
      a.push(
        qAct("Dismiss", "vf-btn-ghost", () =>
          Core.dismissSuggestion(li._it.qid, li._it.x.id).catch(fail),
        ),
        qAct("Use this", "vf-btn-brass", () =>
          Core.useSuggestion(li._it.qid, li._it.x.id)
            .then(() => flash("Locked answer replaced."))
            .catch(fail),
        ),
      );
    if (it.t === "merge" && owner)
      a.push(
        qAct(
          "Decline",
          "vf-btn-ghost",
          guarded(
            () => ({
              title: `Keep ${li._it.m.fromName} and ${li._it.m.toName} apart?`,
              ok: "Decline",
              body: `${li._it.m.fromName} stays a separate person and hears the host declined. They can ask again.`,
            }),
            () =>
              Core.mergeAct(li._it.m.id, "decline")
                .then(() => flash("Kept apart."))
                .catch(fail),
          ),
        ),
        qAct(
          "Approve",
          "vf-btn-primary",
          guarded(
            () => ({
              title: `Join ${li._it.m.fromName} and ${li._it.m.toName}?`,
              ok: "Join them",
              body: `${li._it.m.fromName}'s answers, votes, chat and suggestions move to ${li._it.m.toName}. This cannot be undone.`,
            }),
            () =>
              Core.mergeAct(li._it.m.id, "approve")
                .then(() => flash("Joined."))
                .catch(fail),
          ),
        ),
      );
    if (it.t === "report" && owner)
      a.push(
        ...(it.f.asked
          ? []
          : [
              qAct(
                "Ask Claude about this report",
                "vf-btn-ghost vf-rep-ask",
                guarded(REPORT_ASK, () =>
                  Core.reportAct(li._it.f.id, "ask")
                    .then(() => flash("Asked. Claude proposes a fix in the terminal."))
                    .catch(fail),
                ),
              ),
            ]),
        ...(it.f.status === "open"
          ? [
              qAct("Seen", "vf-btn-ghost", () =>
                Core.reportAct(li._it.f.id, "seen")
                  .then(() => flash("Marked seen. The reporter is told."))
                  .catch(fail),
              ),
            ]
          : []),
        qAct("Resolved", "vf-btn-primary", () =>
          Core.reportAct(li._it.f.id, "resolved")
            .then(() => flash("Resolved. The reporter is told."))
            .catch(fail),
        ),
      );
    if (it.t === "reopen" && owner)
      a.push(
        qAct("Unlock", "vf-btn-ghost", () =>
          Core.unlock(li._it.qid)
            .then(() =>
              flash(
                `${li._it.qid} is unlocked. Questions that depend on it are marked for review.`,
              ),
            )
            .catch(fail),
        ),
        qAct("Keep decision", "vf-btn-primary", () =>
          Core.keepDecision(li._it.qid)
            .then(() => flash("Decision kept."))
            .catch(fail),
        ),
      );
    if (it.t === "ready" && owner)
      a.push(
        qAct("Send round to Claude", "vf-btn-primary", (e) => ctx.fn.roundAction(e.currentTarget)),
      );
    if (it.t === "join" && owner)
      a.push(
        qAct(
          "Decline",
          "vf-btn-ghost",
          guarded(
            () => ({
              title: `Turn ${li._it.j.name} away?`,
              ok: "Decline",
              body: `${li._it.j.name} is not let in. You can restore them from Settings.`,
            }),
            () =>
              Core.joinAct(li._it.j.pid, "decline")
                .then(() =>
                  flash(
                    `${li._it.j.name} was not let in. Restore them from Settings if that was a mistake.`,
                  ),
                )
                .catch(fail),
          ),
        ),
        qAct("Let in", "vf-btn-primary", () =>
          Core.joinAct(li._it.j.pid, "admit")
            .then(() => flash(`${li._it.j.name} is in.`))
            .catch(fail),
        ),
      );
    if (it.t === "people" && owner) {
      const c = () => li._it.c;
      const act = (a2) => Core.claudeProposalAct(c().id, a2);
      a.push(
        qAct(it.c.kind === "merge" ? "Not the same person" : "Dismiss", "vf-btn-ghost", () =>
          act("dismiss")
            .then(() => flash("Dismissed."))
            .catch(fail),
        ),
      );
      a.push(
        it.c.kind === "admit"
          ? qAct("Let in", "vf-btn-primary", () =>
              act("approve")
                .then(() => flash(`${c().name} is in.`))
                .catch(fail),
            )
          : qAct("Merge", "vf-btn-primary", () =>
              act("approve")
                .then(() => flash(`Merged into ${c().toName}.`))
                .catch(fail),
            ),
      );
    }
    k.acts.replaceChildren(...a);
    k.acts.hidden = !a.length;
  }

  function renderHost(S) {
    const R = curRound();
    const owner = Core.me.isOwner;
    const mod = Core.canModerate();
    const n = R.current;
    const rq = S.questions.filter((q) => roundOf(q) === n);
    const decided = rq.filter((q) => Core.lockOf(q.id)).length;
    const sent = isSentStatus(R.status);
    hRoundName.textContent = `Round ${n}: ${sent ? (R.status === "working" ? `Claude is working on it${workingFor(R) ? ` · ${workingFor(R)}` : ""}` : "waiting for Claude") : `${decided} of ${rq.length} decided`}`;
    hSteps.hidden = !sent;
    if (sent) ctx.fn.fillStepper(hSteps, R);
    const props = S.ideas.filter((i) => i.status === "new").length;
    hRoundNote.textContent = sent
      ? R.status === "working"
        ? "If Claude stopped responding, you can reset the round. Otherwise message Claude in the terminal."
        : "Claude may already be reading it. You can still cancel."
      : `${props} proposal${props === 1 ? "" : "s"} go${props === 1 ? "es" : ""} with it. ${R.ready ? `${youOr(R.ready.cid, R.ready.by)} marked it ready.` : ""}`.trim();
    hSend.hidden = !mod || sent || !!S.ended;
    hSend.textContent = sendLabel(owner, R.ready);
    hCancel.hidden = !canCancelSend(R, owner);
    hReset.hidden = !(owner && R.status === "working");
    hRoundRow.hidden = hSend.hidden && hCancel.hidden && hReset.hidden;
    hGoal.textContent =
      S.goal || "No goal yet. One goal keeps the session small: one ticket or one slice.";
    hGoal.classList.toggle("vf-hgoal-empty", !S.goal);
    hGoalEdit.hidden = !owner;
    hGoalEdit.textContent = S.goal ? "Edit goal" : "Set a goal";
    hIntroIn.hidden = hIntroRow.hidden = !owner;
    hIntroShown.hidden = owner;
    hIntroShown.textContent = S.intro || "No introduction yet.";
    if (
      owner &&
      document.activeElement !== hIntroIn &&
      !ui.introDirty &&
      hIntroIn.value !== S.intro
    )
      hIntroIn.value = S.intro;
    hIntroSave.disabled = !ui.introDirty;
    const items = queueItems(S);
    const counts = {};
    for (const it of items) counts[it.t] = (counts[it.t] || 0) + 1;
    for (const [k, b] of Object.entries(qfBtns)) {
      const c = k === "all" ? items.length : counts[k] || 0;
      b.setAttribute("aria-pressed", String(ui.hostFilter === k));
      b.lastChild.textContent = c ? String(c) : "";
      b.hidden = !owner && ["request", "merge", "upload", "report"].includes(k);
    }
    const shown = ui.hostFilter === "all" ? items : items.filter((i) => i.t === ui.hostFilter);
    sync(
      queueList,
      queueMore.page(shown, queueList, "queue:" + ui.hostFilter),
      (i) => i.id,
      makeQItem,
      fillQItem,
    );
    queueEmpty.hidden = shown.length > 0;
    queueEmpty.textContent =
      ui.hostFilter === "all"
        ? "All clear. New requests, proposals, suggestions, merges and files show up here."
        : `No ${QT[ui.hostFilter]?.toLowerCase() || "items"} waiting.`;
    hQueue._m.textContent = `${items.length} waiting`;
    const here = new Map(S.presence.map((p) => [p.cid, p]));
    const gone = new Set(S.removed || []);
    const rank = (p) => ["active", "away", "offline"].indexOf(presState(here.get(p.pid)));
    const ppl = Object.entries(S.people || {})
      .map(([pid, v]) => ({ pid, ...v }))
      .filter((p) => owner || !gone.has(p.pid))
      .sort(
        (a, b) =>
          isMe(b.pid) - isMe(a.pid) ||
          rank(a) - rank(b) ||
          (rank(a) === 2 && (b.seen || 0) - (a.seen || 0)) ||
          (b.pid === S.ownerPid) - (a.pid === S.ownerPid) ||
          a.name.localeCompare(b.name),
      );
    const answeredBy = {};
    for (const lst of Object.values(S.answers))
      for (const a of lst)
        if (!a.claude && !a.option) answeredBy[a.cid] = (answeredBy[a.cid] || 0) + 1;
    const lastCtx = {};
    const lastTs = {};
    for (const r of [
      ...Object.values(S.answers).flat(),
      ...Object.values(S.suggestions || {}).flat(),
    ])
      if (r.ctx && !(lastTs[r.cid] > r.ts)) {
        lastCtx[r.cid] = r.ctx;
        lastTs[r.cid] = r.ts;
      }
    const pres = (p) => (gone.has(p.pid) ? "removed" : presState(here.get(p.pid)));
    const behind = S.behind || {};
    const owes = (p) => (gone.has(p.pid) ? 0 : behind[p.pid] || 0);
    const inFilter = (k, p) => k === "all" || (k === "behind" ? owes(p) > 0 : pres(p) === k);
    const noRemoved = !owner || !ppl.some((p) => inFilter("removed", p));
    const noBehind = !ppl.some((p) => inFilter("behind", p));
    if ((noRemoved && ui.peopleFilter === "removed") || (noBehind && ui.peopleFilter === "behind"))
      ui.peopleFilter = "all";
    for (const [k, b] of Object.entries(pfBtns)) {
      b.setAttribute("aria-pressed", String(ui.peopleFilter === k));
      b.lastChild.textContent = String(ppl.filter((p) => inFilter(k, p)).length);
      b.hidden = (k === "removed" && noRemoved) || (k === "behind" && noBehind);
    }
    pFind.hidden = ppl.length <= 12;
    peopleList.classList.toggle("vf-hpeople-compact", !pFind.hidden);
    const find = pFind.hidden ? "" : ui.peopleFind.trim().toLowerCase();
    const pShown = ppl.filter(
      (p) => inFilter(ui.peopleFilter, p) && (!find || disp(p.name).toLowerCase().includes(find)),
    );
    peopleEmpty.hidden = pShown.length > 0;
    peopleEmpty.textContent = find
      ? `No one named “${ui.peopleFind.trim()}” here.`
      : "No one to show.";
    const nth = {};
    const byName = {};
    for (const p of [...ppl].sort((a, b) => a.ts - b.ts)) {
      const name = p.name.toLowerCase();
      byName[name] ||= [];
      byName[name].push(p.pid);
    }
    for (const pids of Object.values(byName))
      if (pids.length > 1)
        pids.forEach((pid, i) => {
          nth[pid] = i + 1;
        });
    sync(
      peopleList,
      peopleMore.page(pShown, peopleList, "people:" + ui.peopleFilter),
      (p) => p.pid,
      () => {
        const li = E("li", "vf-hperson");
        const avBox = E("span", "vf-hp-av");
        const mid = E("div", "vf-hp-mid");
        const nm = E("span", "vf-hp-name");
        const meta = E("span", "vf-hp-meta");
        const role = E("span", "vf-role");
        const ctxB = E("span", "vf-ctx");
        ctxB.hidden = true;
        const state = E("span", "vf-hp-state");
        const nameRow = E("span", "vf-hp-namerow");
        nameRow.append(nm, role, ctxB, state);
        const more = ibtn("vf-tbtn vf-icon-btn vf-tbtn-quiet vf-hp-more", "more", "Actions");
        more.setAttribute("aria-haspopup", "dialog");
        more.onclick = () => {
          ctx.fn.showCard(more, true, { pid: li._p.pid, name: li._p.name });
        };
        mid.append(nameRow, meta);
        const acts = E("div", "vf-hp-acts");
        const pa = ctx.fn.personActs(
          () => li._p.pid,
          false,
          () => {
            rform.hidden = false;
            nameIn.value = li._p.name;
            nameIn.focus();
            nameIn.select();
          },
        );
        const rform = E("form", "vf-rename vf-hp-rename");
        rform.hidden = true;
        const nameIn = E("input", "vf-input");
        nameIn.maxLength = 40;
        const rrow = E("div", "vf-crow");
        const rcancel = btn("vf-btn vf-btn-ghost vf-btn-sm", "Cancel");
        const rsave = E("button", "vf-btn vf-btn-primary vf-btn-sm", "Save name");
        rsave.type = "submit";
        rrow.append(rcancel, rsave);
        rform.append(nameIn, rrow);
        mid.append(rform);
        rcancel.onclick = () => {
          rform.hidden = true;
          pa.rename.focus();
        };
        rform.onsubmit = (e) => {
          e.preventDefault();
          const v = nameIn.value.trim();
          if (!v) return nameIn.focus();
          rsave.disabled = true;
          Core.renamePerson(li._p.pid, v)
            .then((j) => {
              rform.hidden = true;
              flash(
                j.name === v
                  ? `Renamed to ${j.name}.`
                  : `Someone already uses that name, so they are ${j.name}.`,
              );
              pa.rename.focus();
            })
            .catch(fail)
            .finally(() => {
              rsave.disabled = false;
            });
        };
        acts.append(pa.rename, pa.view, pa.lead, pa.trust, pa.merge, pa.remove);
        li.append(avBox, mid, more, acts);
        li._k = { avBox, nm, meta, role, ctxB, state, more, ...pa, rform, nameIn, acts, avKey: "" };
        return li;
      },
      (li, p) => {
        const k = li._k;
        const h = here.get(p.pid);
        const rl = ctx.fn.roleOf(p.pid);
        const isGone = gone.has(p.pid);
        const me2 = isMe(p.pid);
        li._p = p;
        const key = p.pid + "|" + p.name;
        if (k.avKey !== key) {
          k.avKey = key;
          k.avBox.replaceChildren(av(p.pid, p.name, AV.l, true));
        }
        presDot(k.avBox.firstChild, h).setAttribute(
          "aria-label",
          `${disp(p.name)}, ${presWord(h)}, show details`,
        );
        k.nm.textContent = me2
          ? "You"
          : disp(p.name) + (nth[p.pid] && Core.canModerate() ? ` (${nth[p.pid]})` : "");
        k.role.textContent = isGone ? "Removed" : rl;
        k.role.className = `vf-role vf-role-${isGone ? "removed" : rl.toLowerCase()}`;
        const hq = h?.q && qById(h.q);
        const last = h
          ? h.away
            ? `Away${awayFor(h)}`
            : hq
              ? `Active, on ${hq.id}`
              : "Active"
          : p.seen
            ? `Offline, last active ${since(p.seen)}`
            : `Offline, joined ${since(p.ts)}`;
        const na = answeredBy[p.pid] || 0;
        const nb = owes(p);
        const ab = owner && S.aboutYou[p.pid];
        k.meta.textContent = `${last}. ${na} answered${nb ? `, ${nb} to answer this round` : ""}${h?.typing ? ", typing" : ""}${ab ? `. Tech comfort: ${COMFORT[ab.techComfort]}${ab.note ? `, “${ab.note}”` : ""}` : ""}`;
        ctxBadge(k.ctxB, owner ? lastCtx[p.pid] : null);
        li.dataset.here = String(!!h);
        li.dataset.presence = presState(h);
        li.classList.toggle("vf-hperson-gone", isGone);
        const can = owner && !me2 && rl !== "Host";
        k.acts.hidden = k.more.hidden = !can;
        k.state.textContent = isGone
          ? ""
          : { active: "Active", away: "Away", offline: "Offline" }[presState(h)];
        k.more.setAttribute("aria-label", `Actions for ${disp(p.name)}`);
        ctx.fn.paintPersonActs(k, p.pid, "row");
        k.nameIn.setAttribute("aria-label", `New name for ${disp(p.name)}`);
        if (!can || isGone) k.rform.hidden = true;
      },
    );
    if (ui.pop === ctx.dom.personPop) ctx.fn.fillPersonView();
    const nAway = S.presence.filter((p) => p.away).length;
    hPeople._m.textContent = `${S.presence.length} here${nAway ? ` (${nAway} away)` : ""}, ${ppl.filter((p) => !gone.has(p.pid)).length} joined`;
    hNewGuest.hidden = hNewOwner.hidden = hSettings.hidden = hEnd.hidden = !owner;
    hNewOwner.hidden ||= Core.ownerDevice() != null;
    const later = laterItems().sort((a, b) => a.ts - b.ts);
    const nl = later.length;
    hEnd.textContent = S.ended ? "Reopen session" : "End session";
    hEndNote.textContent =
      owner && !S.ended
        ? nl
          ? `Ending makes the page read-only for guests. ${laterLine(nl)}.`
          : "Ending makes the page read-only for guests, with the final tree."
        : "";
    hEndNote.hidden = !hEndNote.textContent;
    hLinks._t.textContent = owner ? "Links and settings" : "Links";
    hLater._m.textContent = later.length ? String(later.length) : "";
    laterNote.textContent = later.length ? `${laterLine(later.length)} when the session ends.` : "";
    laterNote.hidden = !later.length;
    sync(
      laterList,
      laterMore.page(later, laterList),
      (i) => i.id,
      () => {
        const li = E("li", "vf-pitem");
        const t = clampBox();
        const why = E("p", "vf-why");
        const from = E("div", "vf-pfrom");
        const acts = E("div", "vf-acts");
        const pa = ctx.fn.proposalActs(() => li._i);
        pa.question.className = "vf-btn vf-btn-ghost vf-btn-sm vf-prop-q";
        acts.append(pa.restore, pa.question);
        li.append(t, why, from, acts);
        li._k = { t, why, from, acts };
        return li;
      },
      (li, i) => {
        const k = li._k;
        li._i = i;
        fillClamp(k.t, "lt:" + i.id, i.text, `Later, from ${disp(i.name)}`, "");
        k.why.textContent = i.reason ? `Why later: ${i.reason}` : "";
        k.why.hidden = !i.reason;
        paintWho(k.from, i.cid, i.name, i.ts);
        k.acts.hidden = !mod;
      },
    );
    laterEmpty.hidden = later.length > 0;
  }

  Object.assign(ctx.dom, { hostV, hIntroIn, queueList });
  Object.assign(ctx.fn, { queueItems, makeQItem, fillQItem, renderHost });
}
