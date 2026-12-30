import {
  AV,
  clipWords,
  domainOf,
  KIND_LABEL,
  KIND_REQ,
  plural,
  resetFor,
  setKids,
  smooth,
  sync,
} from "./dom.js";
import { icon } from "./icons.js";

const kindLabel = (kind) => KIND_LABEL[kind] || "Research";

export function initThreadDiscussion(ctx) {
  const {
    Core,
    E,
    ui,
    btn,
    ibtn,
    lbtn,
    claudeAv,
    Kit,
    dictBtn,
    flash,
    fail,
    disp,
    isMe,
    youOr,
    since,
    av,
    whoLine,
    paintWho,
    notes,
    inbox,
    notOpenYet,
    closedToMe,
    swRow,
    genReq,
    setRich,
    clampBox,
    fillClamp,
    attRowEl,
    fillAtts,
    paintSlot,
    attWaits,
    attExtra,
    webChip,
    audPick,
    guestKind,
    askPh,
    askNoteText,
    makeSelfActs,
    fillSelfActs,
    reqActs,
    resActs,
    paintResActs,
    paintReqActs,
    rstat,
    GEN_Q,
  } = ctx;

  const tools = E("div", "vf-qtools");
  const askBtn = lbtn("vf-btn vf-btn-ghost vf-btn-sm vf-askbtn", "sparkle", "Ask Claude");
  askBtn.setAttribute("aria-expanded", "false");
  const reqChip = E("span", "vf-meta vf-reqchip");
  tools.append(askBtn);

  const askForm = E("form", "vf-askform");
  askForm.hidden = true;
  askForm.id = "vf-askform";
  askBtn.setAttribute("aria-controls", askForm.id);
  const askHead = E("div", "vf-askhead");
  const askSeg = E("div", "vf-seg vf-seg-sm");
  askSeg.setAttribute("role", "group");
  askSeg.setAttribute("aria-label", "Kind of request");
  const askKinds = {};
  for (const [k, label] of [
    ["ask", "Ask"],
    ["research", "Research"],
  ]) {
    const b = btn("vf-seg-btn", label);
    b.onclick = () => {
      ui.askKind = k;
      renderAsk();
    };
    askSeg.append(b);
    askKinds[k] = b;
  }
  const askWeb = webChip();
  askWeb.onclick = () => {
    ui.askWeb = !ui.askWeb;
    renderAsk();
  };
  const askAud = audPick((k) => {
    ui.askAud = k;
    renderAsk();
  });
  const askLabel = E("label", "vf-asklabel", "What should Claude find out?");
  askHead.append(askLabel, askSeg, askWeb);
  const askTa = E("textarea", "vf-ta");
  askTa.rows = 2;
  askTa.id = "vf-ask-ta";
  askLabel.htmlFor = askTa.id;
  askTa.maxLength = 2000;
  const askRow = E("div", "vf-crow");
  const askCancel = btn("vf-btn vf-btn-ghost", "Cancel");
  const askSend = E("button", "vf-btn vf-btn-primary", "Send request");
  askSend.type = "submit";
  const askK = Kit.composer(askTa, {
    send: () => askForm.requestSubmit(),
    escape: () => askCancel.click(),
    mentions: true,
    draftKey: () => "ask:" + ui.cur,
  });
  askRow.append(askK.count, askK.hint, askCancel, askSend);
  const askSelfSw = swRow("Run it on my own Claude");
  askSelfSw.classList.add("vf-askself");
  askSelfSw.onclick = () => {
    ui.askSelf = !ui.askSelf;
    ctx.fn.render();
  };
  const askNote = E(
    "p",
    "vf-pop-note vf-asknote",
    "The host runs it; the result lands on this question. Your request text shows on the result for everyone.",
  );
  askForm.append(askHead, askTa, askSelfSw, askAud, askNote, askRow);
  const thList = E("ul", "vf-thlist");
  thList.setAttribute("role", "list");
  thList.setAttribute("aria-label", "Claude thread");
  const thEmpty = E(
    "p",
    "vf-empty vf-empty-sm",
    "Nothing asked yet. Ask Claude about this question, or have it research something.",
  );

  const clSec = E("section", "vf-clsec");
  clSec.setAttribute("aria-label", "Claude on this question");
  const clHead = E("div", "vf-clhead");
  const clH = E("h2", "vf-h2 vf-clh");
  const clToggle = btn("vf-cltoggle");
  clToggle.setAttribute("aria-controls", "vf-clbody");
  const clNew = E("span", "vf-chip vf-chip-new vf-clnew");
  const clCounts = E("span", "vf-meta vf-clcounts");
  clToggle.append(
    claudeAv(20),
    E("span", "vf-cltitle", "Claude on this question"),
    clNew,
    clCounts,
    icon("chevD", "vf-i vf-chev"),
  );
  clH.append(clToggle);
  clHead.append(clH, reqChip, tools);
  const clBody = E("div", "vf-clbody");
  clBody.id = "vf-clbody";
  clBody.append(thList, thEmpty, askForm);
  clSec.append(clHead, clBody);
  const clIsOpen = () => !!ui.cur && Boolean(ui.clOpen.get(ui.cur));
  function paintCl() {
    const open = clIsOpen();
    clSec.dataset.open = String(open);
    clBody.hidden = !open;
    clToggle.setAttribute("aria-expanded", String(open));
  }
  const keepClInView = () =>
    requestAnimationFrame(() => clSec.scrollIntoView({ block: "start", behavior: smooth() }));
  clToggle.onclick = () => {
    const open = !clIsOpen();
    ui.clOpen.set(ui.cur, open);
    if (!open) ui.askOpen = false;
    ctx.fn.render();
    if (open) keepClInView();
  };

  const askOwn = () => !Core.me.isOwner && !!ui.askSelf;
  function renderAsk() {
    if (ui.askOpen && ui.cur && !clIsOpen()) {
      ui.clOpen.set(ui.cur, true);
      paintCl();
    }
    askForm.hidden = !ui.askOpen;
    askBtn.setAttribute("aria-expanded", String(ui.askOpen));
    for (const [k, b] of Object.entries(askKinds))
      b.setAttribute("aria-pressed", String(k === ui.askKind));
    const kind = guestKind(ui.askKind, ui.askWeb);
    askSeg.hidden = !Core.me.isOwner;
    askWeb.hidden = Core.me.isOwner;
    askWeb.setAttribute("aria-pressed", String(!!ui.askWeb));
    askTa.placeholder = askPh(kind, false);
    const ownIn = askOwn();
    askSelfSw.hidden = Core.me.isOwner;
    askSelfSw.setAttribute("aria-checked", String(ownIn));
    askAud.hidden = ownIn;
    askLabel.textContent =
      kind === "ask" ? "What should Claude answer?" : "What should Claude find out?";
    askAud._paint(ui.askAud || "everyone");
    askNote.textContent = ownIn
      ? "Only you see this request. Your own Claude runs it; the host reviews its answer before anyone else sees it."
      : askNoteText(ui.askAud || "everyone", "on this question", ui.askWeb);
    if (ui.askOpen) Kit.grow(askTa);
  }
  askBtn.onclick = () => {
    ui.askOpen = !ui.askOpen;
    renderAsk();
    if (ui.askOpen) askTa.focus();
  };
  askCancel.onclick = () => {
    ui.askOpen = false;
    ui.askAud = null;
    renderAsk();
    askBtn.focus();
  };
  askForm.onsubmit = (e) => {
    e.preventDefault();
    const text = askTa.value.trim();
    const qid = ui.cur;
    if (!text) return askTa.focus();
    const own = askOwn();
    const askSlot = ctx.slots.askSlot;
    if (!own && attWaits(askSlot)) return;
    askSend.disabled = true;
    const aud = ui.askAud || "everyone";
    const ex = own ? undefined : attExtra(askSlot);
    Core.request(
      qid,
      guestKind(ui.askKind, ui.askWeb),
      text,
      ex,
      own ? "self" : "host",
      own ? undefined : aud,
    )
      .then(() => {
        Kit.sent(askTa, "ask:" + qid);
        if (ex) askSlot.sent(ex);
        ui.askOpen = false;
        ui.askWeb = false;
        ui.askAud = null;
        renderAsk();
        flash(
          own
            ? "Added to your requests. Run it on your own Claude from Ask Claude."
            : Core.me.isOwner
              ? `Sent to Claude. The answer shows on the question${aud === "me" ? ", for you alone," : ""} and in your Inbox.`
              : "Sent to the host. It runs once they press Run.",
        );
      })
      .catch(fail)
      .finally(() => {
        askSend.disabled = false;
      });
  };

  function threadItems(S, q) {
    const res = (S.research?.[q.id] || []).map((x) => ({ t: "res", id: "x:" + x.id, ts: x.ts, x }));
    const reqs = new Map();
    if (Core.me.isOwner) for (const r of S.requests || []) if (r.qid === q.id) reqs.set(r.id, r);
    for (const r of S.myRequests || [])
      if (r.qid === q.id && !reqs.has(r.id))
        reqs.set(r.id, { ...r, cid: Core.me.cid, name: Core.me.name });
    const answered = new Set(res.map((i) => i.x.requestId).filter(Boolean));
    const rq = [...reqs.values()]
      .filter((r) => !answered.has(r.id))
      .map((r) => ({ t: "req", id: "r:" + r.id, ts: r.ts, r }));
    const aNotes = (S.annotations || [])
      .filter((a) => a.qid === q.id)
      .map((a) => ({ t: "note", id: "a:" + a.id, ts: a.ts, a }));
    return [...rq, ...res, ...aNotes].sort((a, b) => a.ts - b.ts);
  }
  const doneUnread = (qid) =>
    notes().some(
      (n) => !n.read && n.kind === "request" && n.qid === qid && / is done\.$/.test(n.title || ""),
    );
  const ixUnread = (rid) =>
    inbox().some(
      (i) =>
        i.group === "mine" &&
        i.unread &&
        i.id === rid &&
        (i.status === "answered" || i.status === "shared"),
    );
  const resNew = (x, q) =>
    isMe(x.byCid)
      ? x.requestId
        ? ixUnread(x.requestId)
        : doneUnread(q.id)
      : ui.seenAt != null && x.ts > ui.seenAt;

  function makeThNote() {
    const li = E("li", "vf-thnote");
    const head = E("div", "vf-thnote-head");
    const text = E("p", "vf-thnote-text");
    const go = E("a", "vf-thnote-go", "Show it on the prototype");
    go.target = "_blank";
    go.rel = "noopener noreferrer";
    li.append(head, text, go);
    li._k = { head, text, go };
    return li;
  }
  function fillThNote(li, a, q) {
    const k = li._k;
    const v = (q.variants || []).find((x) => x.id === a.variant);
    const who = youOr(a.cid, a.name);
    const [na, nn, nt] = whoLine(a.cid, a.name, a.ts);
    nn.textContent = `${who} on ${v ? v.label : "a variant"}`;
    setKids(k.head, [E("span", "vf-chip vf-chip-quiet", "Note"), na, nn, nt]);
    k.text.textContent = a.text;
    k.go.href = Core.pageLink(`/proto/${q.id}`, { v: a.variant, n: a.id });
    k.go.setAttribute(
      "aria-label",
      `Show ${who === "You" ? "your" : `${who}'s`} note on the prototype, in a new tab`,
    );
  }
  function makeRes() {
    const li = E("li", "vf-res");
    const head = btn("vf-res-head");
    const ttl = E("span", "vf-res-title");
    const via = E("span", "vf-via");
    const tm = E("span", "vf-card-time");
    const isNew = E("span", "vf-chip vf-chip-new vf-res-new", "New");
    head.append(icon("search"), ttl, via, isNew, tm, icon("chevD", "vf-i vf-chev"));
    const bodyR = E("div", "vf-res-body");
    const fromDisc = btn("vf-lbtn vf-fromdisc", "from Discussion");
    const ask = E("div", "vf-res-ask vf-qa-ask");
    const ans = E("div", "vf-qa-ans");
    const ansLbl = E("div", "vf-qa-lbl");
    ansLbl.append(claudeAv(18), E("span", null, "Claude"));
    const sum = clampBox("vf-qa-txt");
    const srcs = E("ul", "vf-sources");
    srcs.setAttribute("aria-label", "Sources");
    const full = lbtn("vf-btn vf-btn-ghost vf-btn-sm", "doc", "Full report");
    const citedBy = E("div", "vf-citedby");
    const useRow = E("div", "vf-acts vf-res-use");
    const use = lbtn("vf-btn vf-btn-ghost vf-btn-sm", "reply", "Use as my answer");
    useRow.append(use);
    use.onclick = () => ctx.fn.useClaude(li._x, li._q);
    const reply = btn("vf-btn vf-btn-ghost vf-btn-sm vf-res-reply", "Reply");
    const ansActs = E("div", "vf-acts vf-res-acts");
    ansActs.append(useRow, reply);
    reply.onclick = () =>
      ctx.fn.openAskPanel(
        "ask",
        li._q === GEN_Q ? Core.GENERAL : li._q.id,
        `About Claude's answer: "${clipWords(li._x.summary, 300)}"\n\n`,
      );
    const share = E("div", "vf-acts vf-res-share");
    const shareNote = E("span", "vf-meta", "Only you see this until you share it.");
    const { discard, publish, takeDown } = resActs(
      () => li._x,
      () => li._q,
    );
    share.append(shareNote, E("span", "vf-spacer"), discard, publish, takeDown);
    ans.append(ansLbl, sum, srcs, full, citedBy, ansActs);
    bodyR.append(share, ask, ans);
    ask.after(fromDisc);
    li.append(head, bodyR);
    head.onclick = () => {
      const id = li._x.id;
      ui.resClosed.has(id) ? ui.resClosed.delete(id) : ui.resClosed.add(id);
      ctx.fn.render();
    };
    full.onclick = () =>
      ctx.fn.openReader(
        `${kindLabel(li._x.kind)} report`,
        `${li._x.skill ? li._x.skill + ", " : ""}${li._q.id}: ${li._q.text}`,
        li._x.report,
        full,
      );
    li._k = {
      head,
      ttl,
      via,
      isNew,
      tm,
      bodyR,
      ask,
      sum,
      srcs,
      full,
      citedBy,
      share,
      shareNote,
      discard,
      publish,
      takeDown,
      fromDisc,
      useRow,
      reply,
      ansActs,
    };
    return li;
  }
  function shareNoteText(x, { owner, draft, asker, who }) {
    if (!owner) {
      if (x.own) return "Only you and the host see this until the host shares it.";
      if (x.takenDown) return "The host took this down. Only you and the host see it.";
      return "Just me: only you and the host see this. Share it if it helps everyone.";
    }
    if (!draft)
      return x.own ? `From ${who}'s own Claude. Everyone sees it.` : "Everyone sees this.";
    const alone = asker || !x.byCid;
    if (x.takenDown)
      return alone
        ? "You took this down. Only you see it."
        : `You took this down. Only you and ${who} see it.`;
    if (x.private)
      return alone
        ? "Just you: only you see this until you share it."
        : `Just me: only you and ${who} see it.`;
    if (x.own) return `Only you and ${who} see this until you share it.`;
    return x.justMe
      ? `Asked Just me: once you review it, it goes to ${who} alone.`
      : "Only you see this until you share it.";
  }
  function fillRes(li, x, q) {
    const k = li._k;
    const open = !ui.resClosed.has(x.id);
    li._x = x;
    li._q = q;
    if (!k.bodyR.id) {
      k.bodyR.id = "vf-res-" + x.id;
      k.head.setAttribute("aria-controls", k.bodyR.id);
    }
    k.ttl.textContent = x.own
      ? `${KIND_LABEL[x.kind] || "Answer"} from ${isMe(x.byCid) ? "your" : `${disp(x.by || "someone")}'s`} own Claude`
      : x.kind === "ask"
        ? "Claude's answer"
        : kindLabel(x.kind);
    li.classList.toggle("vf-res-own", !!x.own);
    k.via.textContent = x.skill ? `via ${x.skill}` : "";
    k.via.hidden = !x.skill;
    k.via.title = x.why || "";
    const draft = !(x.published ?? true);
    const owner = Core.me.isOwner;
    const asker = isMe(x.byCid);
    const who = disp(x.by || "the person who asked");
    k.share.hidden = !(owner || (draft && asker));
    k.shareNote.textContent = shareNoteText(x, { owner, draft, asker, who });
    paintResActs(k, x);
    li.classList.toggle("vf-res-draft", draft);
    k.tm.textContent = since(x.ts);
    k.isNew.hidden = !resNew(x, q);
    k.head.setAttribute("aria-expanded", String(open));
    k.bodyR.hidden = !open;
    const askKey = [x.ask, x.by, x.byCid].join("|");
    if (k.ask._key !== askKey) {
      k.ask._key = askKey;
      k.ask.replaceChildren();
      if (x.ask) {
        const whoRow = E("div", "vf-res-who vf-qa-lbl");
        if (x.byCid) whoRow.append(av(x.byCid, x.by || "Someone", AV.s, true));
        whoRow.append(E("span", null, x.by ? `${youOr(x.byCid, x.by)} asked` : "Asked"));
        const t = clampBox("vf-res-asktxt vf-qa-txt");
        fillClamp(
          t,
          "xa:" + x.id,
          x.ask,
          `What ${x.by ? disp(x.by) : "someone"} asked`,
          `${q.id}: ${q.text}`,
        );
        k.ask.append(whoRow, t);
      }
    }
    k.ask.hidden = !x.ask;
    fillFromDisc(k.fromDisc, Core.state, q, x.requestId);
    li.classList.toggle("vf-qa-noask", !x.ask);
    fillClamp(
      k.sum,
      "x:" + x.id,
      x.summary,
      k.ttl.textContent,
      `${x.skill ? x.skill + ", " : ""}${q.id}: ${q.text}`,
    );
    const sk = JSON.stringify(x.sources);
    if (k.srcs._sk !== sk) {
      k.srcs._sk = sk;
      k.srcs.replaceChildren(
        ...(x.sources || [])
          .filter((s2) => /^https?:\/\//i.test(s2.url))
          .map((s2) => {
            const a = E("a", "vf-src");
            a.href = s2.url;
            a.target = "_blank";
            a.rel = "noopener noreferrer";
            a.append(
              icon("link"),
              E("span", "vf-src-t", s2.title || s2.url),
              E("span", "vf-src-h", domainOf(s2.url)),
            );
            const sli = E("li");
            sli.append(a);
            return sli;
          }),
      );
    }
    k.srcs.hidden = !x.sources?.length;
    k.full.hidden = !x.report;
    const by = Core.answersFor(q.id).filter((a) => (a.cites || []).includes(x.id));
    const ck = by.map((a) => a.cid + ":" + disp(a.name)).join(",");
    if (k.citedBy._ck !== ck) {
      k.citedBy._ck = ck;
      k.citedBy.replaceChildren();
      if (by.length) {
        k.citedBy.append(E("span", "vf-meta", "Cited by"));
        for (const a of by) {
          const b = btn("vf-citechip");
          b.append(...whoLine(a.cid, a.name, 0, AV.s, true));
          b.setAttribute(
            "aria-label",
            `Cited by ${isMe(a.cid) ? "you" : disp(a.name)}: show the answer`,
          );
          b.onclick = () => ctx.fn.focusAnswer(q.id, a.ref || a.cid);
          k.citedBy.append(b);
        }
      }
    }
    k.citedBy.hidden = !by.length;
    k.useRow.hidden = !ctx.fn.canUseClaude(x, q);
    k.reply.hidden = ctx.dom.askTop.hidden;
    k.ansActs.hidden = k.useRow.hidden && k.reply.hidden;
  }
  function makeThReq() {
    const li = E("li", "vf-threq");
    const head = E("div", "vf-rhead2");
    const kind = E("span", "vf-chip");
    const who = E("span", "vf-pfrom");
    const status = E("span", "vf-thstat");
    head.append(kind, E("span", "vf-spacer"), status);
    const text = clampBox("vf-qa-txt");
    const ans = E("div", "vf-qa-ans");
    const ansLbl = E("div", "vf-qa-lbl");
    const prog = E("div", "vf-runline");
    ansLbl.append(claudeAv(18), E("span", null, "Claude"));
    const progTxt = E("span", "vf-runline-t");
    prog.append(E("span", "vf-runbar"), progTxt);
    ans.append(ansLbl, prog);
    const acts = E("div", "vf-acts");
    const { decline, run, failB, rerun, move } = reqActs(() => li._r);
    acts.append(move, decline, run, failB, rerun);
    li._self = makeSelfActs();
    who.classList.add("vf-qa-lbl");
    const fromDisc = btn("vf-lbtn vf-fromdisc", "from Discussion");
    const askPart = E("div", "vf-qa-ask");
    askPart.append(who, text, fromDisc);
    li.append(head, askPart, ans, acts, li._self);
    li._att = attRowEl();
    text.after(li._att);
    li._k = {
      kind,
      who,
      status,
      text,
      ans,
      prog,
      progTxt,
      acts,
      run,
      decline,
      failB,
      rerun,
      move,
      fromDisc,
    };
    return li;
  }
  function fillThReq(li, r, q) {
    const k = li._k;
    li._r = r;
    k.kind.textContent = KIND_REQ[r.kind] || r.kind;
    k.kind.className = "vf-chip " + (r.kind === "research" ? "vf-chip-accent" : "vf-chip-quiet");
    paintWho(k.who, r.cid, r.name, r.ts, " asked");
    k.status.textContent = `${rstat(r)}${r.edited ? ", edited by host" : ""}${r.reason ? `: ${r.reason}` : ""}`;
    li.dataset.stat = r.status;
    k.ans.hidden = r.status !== "running" && r.status !== "pending";
    k.progTxt.textContent = rstat(r);
    k.prog.dataset.run = String(r.status === "running");
    if (r.runner === "self" && isMe(r.cid)) fillSelfActs(li._self, r, q);
    else li._self.hidden = true;
    fillFromDisc(k.fromDisc, Core.state, q, r.id);
    const from = isMe(r.cid) ? "you" : disp(r.name);
    fillClamp(
      k.text,
      "tr:" + r.id,
      r.text,
      `${KIND_REQ[r.kind] || "Request"} from ${from}`,
      `${q.id}: ${q.text}`,
    );
    fillAtts(
      li._att,
      r.att || (Core.state.myRequests || []).find((x) => x.id === r.id)?.att,
      `Request from ${from}`,
    );
    k.acts.hidden = paintReqActs(k, r);
  }
  function renderThread(S, q) {
    const items = threadItems(S, q);
    resetFor(thList, q.id);
    sync(
      thList,
      items,
      (i) => i.id,
      (i) => (i.t === "res" ? makeRes() : i.t === "note" ? makeThNote() : makeThReq()),
      (li, i) =>
        i.t === "res"
          ? fillRes(li, i.x, q)
          : i.t === "note"
            ? fillThNote(li, i.a, q)
            : fillThReq(li, i.r, q),
    );
    const openHere = (r) => r.qid === q.id && (r.status === "pending" || r.status === "running");
    const mineOpen = (S.myRequests || []).filter((r) => openHere(r) && r.runner !== "self").length;
    const others = Math.max(
      0,
      (S.requestCounts?.byQ?.[q.id] || 0) -
        (Core.me.isOwner ? (S.requests || []).filter(openHere).length : mineOpen),
    );
    reqChip.textContent = others ? `${others} more open with the host` : "";
    reqChip.hidden = !others;
    thEmpty.hidden = items.length > 0;
    thEmpty.textContent = others
      ? "Others asked Claude about this question. Answers show here once the host runs them."
      : "Nothing asked yet. Ask Claude about this question, or have it research something.";
    const res = items.filter((i) => i.t === "res");
    const reqs = items.filter((i) => i.t === "req");
    const nNotes = items.length - res.length - reqs.length;
    const nNew = res.filter((i) => resNew(i.x, q)).length;
    const nRun = reqs.filter((i) => i.r.status === "running").length;
    const nWait = reqs.filter((i) => i.r.status === "pending").length;
    clNew.textContent = nNew ? `${nNew} new` : "";
    clNew.hidden = !nNew;
    clCounts.textContent =
      [
        res.length && plural(res.length, "answer"),
        nRun && `${nRun} running`,
        nWait && `${nWait} waiting`,
        nNotes && plural(nNotes, "note"),
      ]
        .filter(Boolean)
        .join(" · ") || (others ? "" : "Nothing asked yet");
    return nNew;
  }
  function showResult(qid, xid) {
    ui.resClosed.delete(xid);
    ui.clOpen.set(qid, true);
    if (ui.cur !== qid) ctx.fn.select(qid, { manual: true });
    ctx.fn.render();
    ctx.fn.ringRow(thList, "x:" + xid, (li) => li._k.head.focus({ preventScroll: true }));
  }

  const { discBox, discTa } = ctx.chrome;
  const discSec = E("section", "vf-disc");
  discSec.setAttribute("aria-label", "Discussion");
  const discToggle = btn("vf-disc-head");
  discToggle.setAttribute("aria-controls", "vf-discbody");
  const discCount = E("span", "vf-meta vf-disc-count");
  const discNew = E("span", "vf-chip vf-chip-new vf-disc-new");
  discToggle.append(
    icon("chat"),
    E("span", "vf-disc-title", "Discussion"),
    discCount,
    discNew,
    icon("chevD", "vf-i vf-chev"),
  );
  const discH = E("h2", "vf-h2 vf-disc-h");
  discH.append(discToggle);
  const discBody = E("div", "vf-disc-body");
  discBody.id = "vf-discbody";
  const discList = E("ul", "vf-disc-list");
  discList.setAttribute("role", "list");
  const discEmpty = E("p", "vf-empty", "No comments yet.");
  const discForm = E("form", "vf-disc-form");
  const discHint = E("span", "vf-hint vf-disc-hint", "Type @Claude to send it to Claude.");
  discHint.id = "vf-disc-hint";
  discTa.setAttribute("aria-describedby", discHint.id);
  const discPost = E("button", "vf-btn vf-btn-primary vf-btn-sm vf-disc-post", "Post");
  discPost.type = "submit";
  const discK = Kit.composer(discTa, {
    send: () => discForm.requestSubmit(),
    mentions: "claude",
    draftKey: () => "disc:" + ui.cur,
    verb: "post",
  });
  const discRow = E("div", "vf-crow");
  discRow.append(discK.count, dictBtn(discTa, "Dictate a comment"), discHint, discK.hint, discPost);
  discForm.append(discBox, discRow);
  discBody.append(discList, discEmpty, discForm);
  discSec.append(discH, discBody);
  ui.discOpen = new Map();
  ui.discFrom = new Map();
  ui.discEdit = "";
  const discIsOpen = () => !!ui.cur && Boolean(ui.discOpen.get(ui.cur));
  function setDisc(qid, open) {
    if (open && !ui.discOpen.get(qid)) ui.discFrom.set(qid, Core.state.discussionSeen?.[qid] || 0);
    ui.discOpen.set(qid, open);
  }
  discToggle.onclick = () => {
    const open = !discIsOpen();
    setDisc(ui.cur, open);
    ctx.fn.render();
    if (open)
      requestAnimationFrame(() => discSec.scrollIntoView({ block: "nearest", behavior: smooth() }));
  };
  discForm.onsubmit = (e) => {
    e.preventDefault();
    const qid = ui.cur;
    const text = discTa.value.trim();
    const discSlot = ctx.slots.discSlot;
    if (!qid || !text || discPost.disabled || attWaits(discSlot)) return;
    discPost.disabled = true;
    const ex = attExtra(discSlot);
    Core.comment(qid, text, ex)
      .then((j) => {
        Kit.sent(discTa, "disc:" + qid);
        discSlot.sent(ex);
        if (j.request) flash("Posted, and sent to Claude.");
        else if (j.requestRefused) flash(j.message);
      })
      .catch(fail)
      .finally(() => {
        discPost.disabled = false;
      });
  };

  function openComment(qid, id) {
    setDisc(qid, true);
    if (ui.cur !== qid) ctx.fn.select(qid, { manual: true });
    ctx.fn.showMode("focus");
    ctx.fn.render();
    ctx.fn.ringRow(discList, id);
  }
  function makeComment() {
    const li = E("li", "vf-cm");
    const col = E("div", "vf-cm-col");
    const head = E("div", "vf-cm-head");
    const name = E("b", "vf-cm-name");
    const tm = E("span", "vf-card-time");
    const edited = E("span", "vf-meta vf-cm-edited", "edited");
    const hid = E("span", "vf-chip vf-chip-quiet vf-cm-hidden", "Hidden");
    const dot = E("span", "vf-ndot vf-cm-new");
    dot.setAttribute("aria-label", "New");
    head.append(name, tm, edited, hid, dot);
    const text = E("div", "vf-rich vf-cm-txt");
    const ed = E("form", "vf-cm-edit");
    ed.hidden = true;
    const edTa = E("textarea", "vf-ta");
    edTa.rows = 2;
    edTa.maxLength = 2000;
    edTa.setAttribute("aria-label", "Edit your comment");
    const edSave = E("button", "vf-btn vf-btn-primary vf-btn-sm", "Save");
    edSave.type = "submit";
    const edCancel = btn("vf-btn vf-btn-ghost vf-btn-sm", "Cancel");
    const edK = Kit.composer(edTa, {
      send: () => ed.requestSubmit(),
      escape: () => edCancel.click(),
      mentions: true,
      verb: "save",
    });
    const edRow = E("div", "vf-crow");
    edRow.append(edK.count, edK.hint, edCancel, edSave);
    ed.append(edTa, edRow);
    const became = E("div", "vf-cm-became");
    const becameTxt = E("span", "vf-cm-became-t");
    const view = btn("vf-lbtn vf-cm-view", "View");
    became.append(claudeAv(16), becameTxt, view);
    const reactRow = E("div", "vf-mreacts");
    reactRow.setAttribute("role", "group");
    reactRow.setAttribute("aria-label", "Reactions");
    const reactAdd = btn("vf-mreact-add vf-cm-react");
    reactAdd.append(E("span", "vf-mreact-plus", "+"), E("span", "vf-mreact-face", "🙂"));
    reactAdd.setAttribute("aria-haspopup", "dialog");
    reactAdd.setAttribute("aria-label", "Add a reaction");
    reactAdd.title = "Add a reaction";
    const acts = E("div", "vf-cm-acts");
    const more = ibtn("vf-msgmore vf-cm-more", "more", "Comment actions");
    more.setAttribute("aria-haspopup", "menu");
    more.setAttribute("aria-expanded", "false");
    acts.append(reactAdd, more);
    const att = attRowEl();
    col.append(head, text, att, ed, became, reactRow, acts);
    li.append(E("span", "vf-cm-av"), col);
    const react = (id, e, v) => Core.reactComment(li._q, id, e, v);
    reactAdd.onclick = () =>
      ui.pop === ctx.dom.reactPop && ui.reactMsg?.id === li._c?.id
        ? ctx.fn.closePop()
        : ctx.fn.openReactPop(li._c, reactAdd, react);
    ctx.fn.msgMenuOpeners(text, more, () => [li._c, more, { qid: li._q, li }]);
    edCancel.onclick = () => {
      ui.discEdit = "";
      ctx.fn.render();
      more.focus();
    };
    ed.onsubmit = (e) => {
      e.preventDefault();
      const t = edTa.value.trim();
      if (!t || edSave.disabled) return;
      edSave.disabled = true;
      Core.editComment(li._q, li._c.id, t)
        .then(() => {
          ui.discEdit = "";
          ctx.fn.render();
        })
        .catch(fail)
        .finally(() => {
          edSave.disabled = false;
        });
    };
    view.onclick = () => {
      const req = li._req;
      if (req?.x) showResult(li._q, req.x.id);
      else {
        ui.clOpen.set(li._q, true);
        ctx.fn.render();
        keepClInView();
      }
    };
    li._k = {
      name,
      tm,
      edited,
      hid,
      dot,
      text,
      att,
      ed,
      edTa,
      became,
      becameTxt,
      reactRow,
      reactAdd,
      acts,
      more,
    };
    return li;
  }
  function fillComment(li, c, q, S, from) {
    const k = li._k;
    const mine = isMe(c.cid);
    const ro = closedToMe();
    li._c = c;
    li._q = q.id;
    const key = c.cid + "|" + disp(c.name);
    if (li._av !== key) {
      li.firstChild.replaceChildren(av(c.cid, c.name, AV.m, true));
      li._av = key;
    }
    k.name.textContent = mine ? "You" : disp(c.name);
    k.tm.textContent = since(c.ts);
    k.edited.hidden = !c.edited;
    k.hid.hidden = !c.hidden;
    li.classList.toggle("vf-cm-ishidden", c.hidden);
    k.dot.hidden = mine || c.ts <= from;
    setRich(k.text, c.text);
    fillAtts(k.att, c.att, `Comment from ${mine ? "you" : disp(c.name)}`);
    const editing = ui.discEdit === c.id && mine && !ro;
    k.text.hidden = editing;
    k.ed.hidden = !editing;
    li._req = c.request ? genReq(S, c.request, q.id) : null;
    k.became.hidden = !li._req;
    if (li._req)
      k.becameTxt.textContent = li._req.label
        ? `Sent to Claude · ${li._req.label}`
        : "Sent to Claude";
    ctx.fn.fillReactChips(k, c, (id, e, v) => Core.reactComment(q.id, id, e, v));
    k.reactAdd.hidden = ro || c.hidden;
    k.more.hidden = editing;
  }
  function renderDisc(S, q) {
    const list = S.discussions?.[q.id] || [];
    const seen = S.discussionSeen?.[q.id] || 0;
    const open = discIsOpen();
    const fresh = list.filter((c) => !isMe(c.cid) && c.ts > seen).length;
    discCount.textContent = list.length ? plural(list.length, "comment") : "No comments yet";
    discNew.textContent = fresh ? `${fresh} new` : "";
    discNew.hidden = !fresh;
    discSec.dataset.open = String(open);
    discBody.hidden = !open;
    discToggle.setAttribute("aria-expanded", String(open));
    discToggle.setAttribute(
      "aria-label",
      `Discussion, ${discCount.textContent}${fresh ? `, ${fresh} new` : ""}`,
    );
    if (!open) return;
    const newest = list.reduce((m, c) => Math.max(m, c.ts), 0);
    if (newest > seen && ui.discSent?.[q.id] !== newest && !S.youRemoved) {
      ui.discSent ||= {};
      ui.discSent[q.id] = newest;
      Core.readDiscussion(q.id, newest).catch(() => {
        delete ui.discSent[q.id];
      });
    }
    resetFor(discList, q.id);
    const from = ui.discFrom.get(q.id) ?? seen;
    sync(
      discList,
      list,
      (c) => c.id,
      makeComment,
      (li, c) => fillComment(li, c, q, S, from),
    );
    discEmpty.hidden = list.length > 0;
    discForm.hidden = closedToMe() || notOpenYet(q);
    paintSlot(ctx.slots.discSlot, discForm.hidden);
  }
  function fillFromDisc(b, S, q, rid) {
    const c = rid && (S.discussions?.[q.id] || []).find((x) => x.request === rid);
    b.hidden = !c;
    if (c) b.onclick = () => openComment(q.id, c.id);
  }

  Object.assign(ctx, { kindLabel, askOwn });
  Object.assign(ctx.dom, {
    clSec,
    discSec,
    discToggle,
    discForm,
    discRow,
    discTa,
    thList,
    askForm,
    askRow,
    askTa,
    askBtn,
    tools,
  });
  Object.assign(ctx.fn, {
    paintCl,
    showResult,
    openComment,
    makeRes,
    fillRes,
    renderAsk,
    renderThread,
    renderDisc,
  });
}
