import { AV, clipWords, ring, smooth, sync } from "./dom.js";
import { icon } from "./icons.js";

export const NOTE_KINDS = [
  ["mention", "Mentions of me", "at"],
  ["reply", "Replies to my messages", "reply"],
  ["request", "My requests to Claude", "sparkle"],
  ["proposal", "My proposals placed or not", "forward"],
  ["round", "New rounds", "list"],
  ["merge", "Merges I asked for", "merge"],
  ["role", "Made leader or trusted", "host"],
  ["votes", "Agreement with my answers, once an hour", "thumb"],
  ["reaction", "Reactions to my chat messages", "chat"],
  ["discussion", "New comments in Discussions I am in", "chat"],
  ["queue", "New items in the host queue", "host"],
  ["ready", "A round marked ready", "check"],
  ["report", "The host read my problem reports", "help"],
];
const KIND_ICON = Object.fromEntries(NOTE_KINDS.map(([k, , i]) => [k, i]));
const IX_TABS = [
  ["needs", "Needs you"],
  ["mine", "My requests"],
  ["notes", "Notifications"],
  ["history", "History"],
];
const NO_NOTES =
  "Nothing new. You hear here when someone mentions you or replies to you, when your requests and proposals move, and when a round opens.";
const HOST_URGENT = ["join", "run", "report"];
const POPUP_KINDS = [
  ["join", "Someone asks to join"],
  ["run", "A request waits for Run"],
  ["report", "Someone reports a problem"],
  ["share", "An answer waits for Share"],
  ["merge", "Someone asks to be joined with an earlier name"],
  ["fail", "Claude could not answer a request"],
  ["upload", "Someone offers a file"],
];
const GUEST_POPUPS = [
  ["request", "Claude answered my request"],
  ["mention", "Someone names or mentions me"],
  ["round", "A new round, or the round moves on"],
];
const IX_STAT = {
  waiting: "Waiting",
  running: "Running",
  answered: "Answered",
  unshared: "Answered",
  shared: "Shared",
  declined: "Declined",
  failed: "Failed",
};
export const GEN_LABEL = "General";
export const GEN_Q = { id: GEN_LABEL, text: "about the whole session" };
const CHIP_WORD = {
  waiting: "Waiting",
  running: "Running",
  failed: "Failed",
  unshared: "Not shared",
  private: "Just me",
  shared: "Shared",
  answered: "Answered",
  declined: "Declined",
  picture: "Pictures",
  file: "Files",
  report: "Problems",
  join: "Joins",
  merge: "Merges",
  people: "From Claude",
  reopen: "Possibly reopened",
  proposal: "Proposals",
  suggestion: "Suggestions",
  ready: "Rounds",
  answer: "Answers",
  question: "Questions for you",
  mention: "Mentions",
  reply: "Replies",
  request: "Requests",
  round: "New rounds",
  role: "Roles",
  votes: "Agreement",
  reaction: "Reactions",
  discussion: "Discussions",
  queue: "Queue",
};
const NEED_EMPTY = "Nothing needs you now. What you handled is in History.";
const CHIPS_EMPTY = "Nothing with these chips on. Turn on another chip above.";

export function initInbox(ctx) {
  const {
    Core,
    E,
    root,
    ui,
    store,
    on,
    btn,
    lbtn,
    swRow,
    dialogEl,
    toggledKeys,
    showMore,
    pref,
    setPrefs,
    fail,
    st,
    disp,
    isMe,
    since,
    notes,
    qById,
    curRound,
    roundOf,
    isOpenForMe,
    hasAnswered,
  } = ctx;

  const bellPop = dialogEl("vf-inboxpage", { tag: "section", labelledby: "vf-inbox-h" });
  bellPop._onClose = () => root.classList.remove("vf-inboxon");
  const bpHead = E("div", "vf-ibhead");
  const bpBack = lbtn("vf-btn vf-btn-ghost vf-btn-sm vf-ibback", "chevL", "Back to the session");
  const bpAll = btn("vf-btn vf-btn-ghost vf-btn-sm vf-iball", "Mark all read");
  const ixTitle = E("h2", "vf-ibtitle", "Inbox");
  ixTitle.id = "vf-inbox-h";
  const ixCount = E("span", "vf-chip vf-chip-new vf-ixcount");
  bpHead.append(bpBack, ixTitle, ixCount, E("span", "vf-spacer"), bpAll);
  const ixTabs = E("div", "vf-seg vf-ixtabs");
  ixTabs.setAttribute("role", "group");
  ixTabs.setAttribute("aria-label", "Show in the Inbox");
  const ixTabBtn = {};
  for (const [k, label] of IX_TABS) {
    const b = btn("vf-seg-btn", label);
    b.dataset.k = k;
    b._l = label;
    b.onclick = () => {
      ui.ixTab = k;
      store.put("vf-ixtab", k);
      ctx.fn.render();
      bpScroll.scrollTop = 0;
    };
    ixTabs.append(b);
    ixTabBtn[k] = b;
  }
  const ixChips = E("div", "vf-rev-chips vf-ibchips");
  ixChips.setAttribute("role", "group");
  ixChips.setAttribute("aria-label", "Show items that are");
  const bpUnread = btn("vf-btn vf-btn-ghost vf-btn-sm vf-toggle", "Unread only");
  bpUnread.onclick = () => {
    ui.unreadOnly = !ui.unreadOnly;
    ctx.fn.render();
  };
  const bpTools = E("div", "vf-bptools");
  bpTools.append(bpUnread);
  const ibTop = E("div", "vf-ibtop");
  ibTop.append(bpHead, ixTabs, ixChips);
  const ixGroup = (cls, list) => {
    const g = E("section", "vf-ixgroup " + cls);
    const h = E("h3", "vf-ixgh");
    list.setAttribute("role", "list");
    g.append(h, list);
    g._h = h;
    return g;
  };
  const revList = E("ul", "vf-plist vf-revlist");
  revList.setAttribute("aria-label", "Requests to Claude");
  const revBox = ixGroup("vf-ibrev", revList);
  const revHead = E("div", "vf-rev-head");
  const runAllBtn = lbtn("vf-btn vf-btn-primary vf-btn-sm", "play", "Run all shown");
  revHead.append(revBox._h, E("span", "vf-spacer"), runAllBtn);
  revBox.prepend(revHead);
  const needQ = E("ul", "vf-plist vf-ibq");
  const needQBox = ixGroup("vf-ibneedq", needQ);
  const needIx = E("ul", "vf-ixlist");
  const needIxBox = ixGroup("vf-ibneedix", needIx);
  const needEmpty = E("p", "vf-empty vf-empty-sm vf-ibempty");
  const ixNeeds = E("div", "vf-ibtab vf-ibneeds");
  ixNeeds.append(revBox, needQBox, needIxBox, needEmpty);
  const ixMineList = E("ul", "vf-ixlist");
  ixMineList.setAttribute("role", "list");
  ixMineList.setAttribute("aria-label", "My requests");
  const ixMineEmpty = E("p", "vf-empty vf-empty-sm vf-ibempty");
  const ixMine = E("div", "vf-ibtab vf-ixmine");
  ixMine.append(ixMineList, ixMineEmpty);
  const nList = E("ul", "vf-nlist");
  nList.setAttribute("role", "list");
  nList.setAttribute("aria-label", "Notifications");
  const nEmpty = E("p", "vf-empty vf-empty-sm vf-ibempty", NO_NOTES);
  const muteBtn = btn("vf-lbtn vf-mutebtn");
  muteBtn.setAttribute("aria-expanded", "false");
  const muteBox = E("div", "vf-mutebox");
  const muteRows = {};
  for (const [k, label] of NOTE_KINDS) {
    const b = swRow(label);
    b.onclick = () => {
      const m = new Set(pref("mute", []));
      m.has(k) ? m.delete(k) : m.add(k);
      setPrefs({ mute: [...m] });
      ctx.fn.render();
    };
    muteBox.append(b);
    muteRows[k] = b;
  }
  const popBox = E("section", "vf-ixgroup vf-ibpops");
  const popRows = {};
  const popNote = E("p", "vf-pop-note");
  popBox.append(E("h3", "vf-ixgh", "Pop-ups"), popNote);
  const popList = E("div", "vf-mutebox");
  popBox.append(popList);
  const gPopBox = E("section", "vf-ixgroup vf-ibgpops");
  const gPopRows = {};
  gPopBox.append(
    E("h3", "vf-ixgh", "Guests start with"),
    E("p", "vf-pop-note", "The pop-ups a guest has on until they change their own."),
  );
  const gPopList = E("div", "vf-mutebox");
  gPopBox.append(gPopList);
  const noteMore = showMore("notes", 20);
  const muteHead = E("h3", "vf-ixgh vf-ibmuteh", "Notify me about");
  const ibSide = E("div", "vf-ibside");
  ibSide.dataset.open = "false";
  ibSide.append(muteBtn, popBox, gPopBox, muteHead, muteBox);
  const ixNotes = E("div", "vf-ibtab vf-ixnotes");
  ixNotes.append(bpTools, nList, noteMore.foot, nEmpty, ibSide);
  const histRev = E("ul", "vf-plist vf-revlist vf-ibhistrev");
  histRev.setAttribute("aria-label", "Requests to Claude, handled");
  const histRevBox = ixGroup("vf-ibhistreq", histRev);
  const histQ = E("ul", "vf-plist vf-ibq");
  const histQBox = ixGroup("vf-ibhistq", histQ);
  const histIx = E("ul", "vf-ixlist");
  const histIxBox = ixGroup("vf-ibhistix", histIx);
  const histMore = showMore("history", 30);
  const histEmpty = E("p", "vf-empty vf-empty-sm vf-ibempty");
  const ixHist = E("div", "vf-ibtab vf-ibhist");
  ixHist.append(histRevBox, histQBox, histIxBox, histMore.foot, histEmpty);
  const ixTab = { needs: ixNeeds, mine: ixMine, notes: ixNotes, history: ixHist };
  const bpScroll = E("div", "vf-pscroll vf-bpscroll vf-ibscroll");
  bpScroll.append(ixNeeds, ixMine, ixNotes, ixHist);
  bellPop.append(ibTop, bpScroll);

  const inbox = () => Core.state.inbox || [];
  const popKinds = () => (Core.me.isOwner ? POPUP_KINDS : GUEST_POPUPS);
  const guestDefault = () => Core.state.settings?.guestPopups ?? GUEST_POPUPS.map(([k]) => k);
  const urgent = () => {
    const v = pref("popups", null);
    return Array.isArray(v) ? v : Core.me.isOwner ? HOST_URGENT : guestDefault();
  };
  const popsUp = (kind) => urgent().includes(kind) && !pref("mute", []).includes(kind);
  const alertable = (i) =>
    i.group === "waiting" &&
    urgent().includes(i.kind) &&
    !isMe(i.byCid) &&
    (i.kind !== "fail" || i.unread);
  for (const [k, label] of [...POPUP_KINDS, ...GUEST_POPUPS]) {
    const b = swRow(label);
    b.dataset.k = k;
    b.onclick = () => {
      setPrefs({ popups: toggledKeys(popKinds(), urgent(), k) });
      ctx.fn.render();
    };
    popList.append(b);
    popRows[k] = b;
  }
  for (const [k, label] of GUEST_POPUPS) {
    const b = swRow(label);
    b.dataset.k = k;
    b.onclick = () =>
      Core.saveSettings({ guestPopups: toggledKeys(GUEST_POPUPS, guestDefault(), k) }).catch(fail);
    gPopList.append(b);
    gPopRows[k] = b;
  }

  const inboxUnread = () =>
    inbox().filter((i) => i.unread).length +
    notes().filter((n) => !n.read && n.kind !== "request").length;
  const qLabel = (qid) => {
    const q = qById(qid);
    return q ? `${q.id} · ${q.text}` : qid || "";
  };
  const placeOpt = (q) => {
    const o = E(
      "option",
      null,
      q ? `${q.id}: ${clipWords(q.text, 70)}` : "About the whole session",
    );
    o.value = q ? q.id : Core.GENERAL;
    return o;
  };
  const ixWhere = (i) => (i.qid ? `on ${i.qid}` : "about the session");
  const genWhere = () =>
    Core.state.settings?.chat ? "in chat" : "in Ask Claude, About the whole session";
  const ansLabel = (x) =>
    x.takenDown
      ? "Taken down by the host"
      : x.private
        ? isMe(x.byCid)
          ? "Answered, just for you"
          : "Answered, just for the asker"
        : (x.published ?? true)
          ? "Answered"
          : Core.me.isOwner
            ? "Answered, waiting for you to share"
            : "Answered, waiting for the host to share";
  function genReq(S, rid, qid = Core.GENERAL) {
    const x = (S.research?.[qid] || []).find((r) => r.requestId === rid);
    const r = (Core.me.isOwner ? S.requests || [] : [])
      .concat(S.myRequests || [])
      .find((r2) => r2.id === rid);
    return { x, r, label: x ? ansLabel(x) : r ? ctx.rstat(r) : "" };
  }
  function ringRow(lists, key, then) {
    requestAnimationFrame(() => {
      const li = [lists]
        .flat()
        .map((l) => l._map?.get(key))
        .find(Boolean);
      if (!li) return;
      li.scrollIntoView({ block: "nearest", behavior: smooth() });
      ring(li);
      then?.(li);
    });
  }
  function openGeneral(key) {
    if (key?.startsWith("x:")) ui.resClosed.delete(key.slice(2));
    ctx.fn.openAskPanel(null, Core.GENERAL);
    const answer = key.startsWith("x:");
    ringRow(answer ? ctx.dom.apGen : ctx.dom.apReqs, answer ? key : key.slice(2));
  }
  function showRequest(qid, rid) {
    ui.clOpen.set(qid, true);
    if (ui.cur !== qid) ctx.fn.select(qid, { manual: true });
    ctx.fn.showMode("focus");
    ctx.fn.render();
    ringRow(ctx.dom.thList, "r:" + rid);
  }
  function showHostRow(id) {
    ctx.fn.closePop();
    ui.hostFilter = "all";
    ui.more["queue:all"] = Number.POSITIVE_INFINITY;
    ctx.fn.showMode("host");
    ringRow(ctx.dom.queueList, id);
  }
  function openBell(anchor) {
    if (ui.pop === bellPop) {
      ctx.fn.closePop();
      anchor?.focus?.({ preventScroll: true });
      return;
    }
    if (ui.chatOpen) ctx.fn.setChat(false);
    ui.muteOpen = false;
    ui.reqSeen = new Set(
      (Core.state.requests || []).filter((r) => r.status === "pending").map((r) => r.id),
    );
    root.classList.add("vf-inboxon");
    ctx.fn.openSurface(bellPop, anchor, ixTabBtn[ui.ixTab] || ixTabBtn.needs);
    bpScroll.scrollTop = 0;
  }
  function goNote(n) {
    ctx.fn.closePop();
    if (!n.read) Core.readNotifications([n.id]).catch(() => {});
    if (n.comment && n.qid && qById(n.qid)) return ctx.fn.openComment(n.qid, n.comment);
    if (n.msg && st().chat) {
      ctx.fn.setChat(true);
      ctx.fn.goMsg(n.msg);
      return;
    }
    if (n.qid && qById(n.qid)) return ctx.fn.focusQuestion(n.qid);
    if ((n.kind === "queue" || n.kind === "ready") && Core.canModerate()) ctx.fn.showMode("host");
  }
  function openInboxItem(i) {
    if (i.group === "waiting") {
      const S = Core.state;
      if (i.kind === "run" || i.kind === "fail") return ctx.fn.openReview("r:" + i.id);
      if (i.kind === "share") {
        const row = ctx.fn.revRows(S).find((r) => r.x?.id === i.id);
        return ctx.fn.openReview(row?.key || "x:" + i.id);
      }
      return ctx.fn.openReview(
        { report: "f:", merge: "m:", join: "j:", people: "c:", reopen: "o:" }[i.kind] + i.id,
      );
    }
    ctx.fn.closePop();
    if (i.unread) Core.readInbox([i.key], { [i.key]: i.status }).catch(() => {});
    if (i.kind === "ask") return ctx.fn.focusQuestion(i.qid);
    if (i.kind === "markready") return ctx.fn.showMode("host");
    if (!i.qid && i.scope) {
      const xid = i.result;
      const x = xid && (Core.state.research?.[Core.GENERAL] || []).find((y) => y.id === xid);
      if (x?.msg && (x.published ?? true) && st().chat) {
        ctx.fn.setChat(true);
        return ctx.fn.goMsg(x.msg, () => openGeneral("x:" + xid));
      }
      return openGeneral(xid ? "x:" + xid : "r:" + i.id);
    }
    if (!qById(i.qid)) return;
    if (i.result) {
      ctx.fn.showMode("focus");
      return ctx.fn.showResult(i.qid, i.result);
    }
    showRequest(i.qid, i.id);
  }

  function makeIx() {
    const li = E("li");
    const b = btn("vf-ixitem");
    const q = E("span", "vf-ixq");
    const chip = E("span", "vf-chip vf-ixchip");
    const what = E("span", "vf-ixwhat");
    const sub = E("span", "vf-ixsub");
    const tm = E("span", "vf-card-time vf-ixtime");
    const dot = E("span", "vf-ndot");
    b.append(q, chip, what, tm, sub, dot);
    li.append(b);
    b.onclick = () => openInboxItem(li._i);
    li._k = { b, q, chip, what, sub, tm, dot };
    return li;
  }
  function ixText(i, S) {
    if (i.kind === "request") return (S.myRequests || []).find((r) => r.id === i.id)?.text || "";
    if (i.kind === "ask") return "You are asked to answer this question.";
    if (i.kind === "markready")
      return `Every question of round ${i.round} is decided. Mark the round ready for the host in the Host view.`;
    return "";
  }
  function fillIx(li, i, S) {
    const k = li._k;
    li._i = i;
    const mine = i.group === "mine";
    k.q.textContent = i.qid ? qLabel(i.qid) : i.scope ? GEN_LABEL : "";
    k.q.hidden = !i.qid && !i.scope;
    k.q.classList.toggle("vf-ixgen", !i.qid && !!i.scope);
    k.chip.hidden = !mine;
    if (mine) {
      k.chip.textContent = IX_STAT[i.status] || i.status;
      k.chip.dataset.stat = i.status;
    }
    k.what.textContent = ixText(i, S);
    const x = i.result
      ? (S.research?.[i.qid || Core.GENERAL] || []).find((y) => y.id === i.result)
      : null;
    const sub =
      i.status === "unshared"
        ? Core.me.isOwner
          ? "Waiting for you to share"
          : "Waiting for the host to share"
        : i.status === "failed"
          ? i.reason || ""
          : i.status === "answered" && !Core.me.isOwner
            ? x?.own
              ? "Only you see it until the host shares it"
              : x?.takenDown
                ? "The host took it down; only you and the host see it"
                : "Just me: only you and the host see it"
            : "";
    k.sub.textContent = sub;
    k.sub.hidden = !sub;
    k.tm.textContent = since(mine ? i.changedTs : i.ts);
    k.tm.hidden = !i.ts;
    k.dot.hidden = !i.unread;
    k.b.classList.toggle("vf-nunread", !!i.unread);
    li.dataset.key = i.key;
    li.dataset.stat = i.status || i.kind;
    const where = i.qid ? `${i.qid}. ` : i.scope ? `${GEN_LABEL}. ` : "";
    const when = i.ts ? ` ${k.tm.textContent.replace(/^j/, "J")}.` : "";
    k.b.setAttribute(
      "aria-label",
      `${i.unread ? "Unread. " : ""}${where}${k.what.textContent}${mine ? ` ${i.status === "unshared" ? (Core.me.isOwner ? "Answered, waiting for you to share" : "Answered, waiting for the host to share") : IX_STAT[i.status]}${sub && i.status !== "unshared" ? `: ${sub}` : ""}.` : ""}${when}`,
    );
  }

  const failWaits = (r) => inbox().some((i) => i.key === "fail:" + r.id && i.unread);
  const revNeeds = (row) =>
    row.st === "waiting" || row.st === "unshared" || (row.st === "failed" && failWaits(row.r));
  function needItems(S) {
    const owner = Core.me.isOwner;
    const mod = Core.canModerate();
    const R = curRound();
    const q = [];
    const ix = [];
    for (const it of ctx.fn.queueItems(S)) {
      if (
        it.t === "request" ||
        (it.t === "report" && (it.f.status !== "open" || it.f.asked)) ||
        (it.t === "upload" && !["offered", "done"].includes(it.u.status)) ||
        (it.t === "ready" && !owner) ||
        ((it.t === "proposal" || it.t === "suggestion") && !mod)
      )
        continue;
      q.push({
        ...it,
        ck: it.t === "upload" ? (it.u.status === "offered" ? "file" : "picture") : it.t,
      });
    }
    for (const i of inbox())
      if (i.group === "mine" && i.unread && (i.status === "answered" || i.status === "shared"))
        ix.push({ ...i, ck: "answer" });
    for (const qq of S.questions) {
      if (Core.askedOf(qq.id).includes(Core.me.cid) && isOpenForMe(qq.id) && !hasAnswered(qq.id))
        ix.push({
          key: "ask:" + qq.id,
          kind: "ask",
          qid: qq.id,
          group: "you",
          ts: 0,
          ck: "question",
        });
    }
    if (mod && !owner && R.status === "open" && !R.ready && !S.ended) {
      const rq = S.questions.filter((x) => roundOf(x) === R.current);
      if (rq.length && rq.every((x) => Core.lockOf(x.id)))
        ix.push({
          key: "markready:" + R.current,
          kind: "markready",
          round: R.current,
          group: "you",
          ts: 0,
          ck: "ready",
        });
    }
    return { q: q.sort((a, b) => b.ts - a.ts), ix };
  }
  function historyItems(S) {
    const owner = Core.me.isOwner;
    const q = [];
    if (owner) {
      for (const f of S.reports || [])
        if (f.status !== "open" || f.asked)
          q.push({ t: "report", id: "f:" + f.id, ts: f.ts, f, ck: "report" });
      for (const u of S.uploads || [])
        if (
          !isMe(u.cid) &&
          ((u.status === "done" && (!u.image || u.shown)) || u.status === "declined")
        )
          q.push({ t: "upload", id: "u:" + u.id, ts: u.ts, u, ck: "picture" });
    }
    const ix = inbox()
      .filter((i) => i.group === "mine" && !i.unread && !["waiting", "running"].includes(i.status))
      .map((i) => ({ ...i, ck: i.status }));
    return { q, ix };
  }
  const ixOffOf = (tab) => [].concat(ui.ixOff[tab] || []);
  const histKey = () => "history:" + ixOffOf("history").join();
  function ixFilter(tab, list) {
    const off = new Set(ixOffOf(tab));
    const keys = [...new Set(list.map((x) => x.ck))];
    sync(
      ixChips,
      keys,
      (k) => tab + ":" + k,
      () => {
        const b = btn("vf-btn vf-btn-ghost vf-btn-sm vf-toggle vf-rev-chip");
        b.onclick = () => {
          const o = new Set(ixOffOf(b._tab));
          o.has(b.dataset.stat) ? o.delete(b.dataset.stat) : o.add(b.dataset.stat);
          ui.ixOff[b._tab] = [...o];
          store.put("vf-ix-off", ui.ixOff);
          ctx.fn.render();
        };
        return b;
      },
      (b, k) => {
        b._tab = tab;
        b.dataset.stat = k;
        b.textContent = `${CHIP_WORD[k] || k} · ${list.filter((x) => x.ck === k).length}`;
        b.setAttribute("aria-pressed", String(!off.has(k)));
      },
    );
    ixChips.hidden = keys.length < 2 && !keys.some((k) => off.has(k));
    return list.filter((x) => !off.has(x.ck));
  }
  function makeIbQ(it) {
    const li = ctx.fn.makeQItem(it);
    const k = li._k;
    const go = k.qref.onclick;
    k.qref.onclick = () => {
      ctx.fn.closePop();
      go();
    };
    const show = btn("vf-btn vf-btn-ghost vf-btn-sm vf-ibgo", "Show in Host view");
    show.onclick = () => showHostRow(li._it.id);
    k.show = show;
    return li;
  }
  const fillIbQ = (li, it) => {
    ctx.fn.fillQItem(li, it);
    const k = li._k;
    k.show.hidden = !Core.canModerate();
    if (k.acts.firstChild !== k.show) k.acts.prepend(k.show);
    k.acts.hidden = !k.acts.querySelector(":scope > :not([hidden])");
  };

  bpBack.onclick = () => {
    const a = bellPop._anchor;
    ctx.fn.closePop();
    a?.focus?.({ preventScroll: true });
  };
  bpAll.onclick = () => {
    const items = inbox().filter((i) => i.unread && !i.key.startsWith("fail:"));
    for (let n = 0; n < items.length; n += 100) {
      const part = items.slice(n, n + 100);
      Core.readInbox(
        part.map((i) => i.key),
        Object.fromEntries(part.map((i) => [i.key, i.status])),
      ).catch(fail);
    }
    if (notes().some((n) => !n.read)) Core.readNotifications("all").catch(fail);
  };
  muteBtn.onclick = () => {
    ui.muteOpen = !ui.muteOpen;
    ctx.fn.render();
    if (ui.muteOpen) popBox.scrollIntoView({ block: "start", behavior: smooth() });
  };
  on(bellPop, "focusin", (e) => {
    if (e.target.matches?.("textarea")) requestAnimationFrame(ctx.revealInboxField);
  });

  function makeNoteRow() {
    const li = E("li");
    const b = btn("vf-nitem");
    const lead = E("span", "vf-nlead");
    const txt = E("span", "vf-ntxt");
    const title = E("span", "vf-ntitle");
    const bodyT = E("span", "vf-nbody");
    const tm = E("span", "vf-card-time");
    const dot = E("span", "vf-ndot");
    txt.append(title, bodyT);
    b.append(lead, txt, tm, dot);
    li.append(b);
    b.onclick = () => goNote(li._n);
    li._k = { b, lead, title, bodyT, tm, dot };
    return li;
  }
  function fillNoteRow(li, n) {
    const k = li._k;
    li._n = n;
    const key = n.byCid ? "p:" + n.byCid + (n.by || "") : "k:" + n.kind;
    if (k.lead._key !== key) {
      k.lead._key = key;
      k.lead.replaceChildren(
        n.byCid ? Core.avatar(n.byCid, n.by || "?", AV.m) : icon(KIND_ICON[n.kind] || "bell"),
      );
    }
    k.title.textContent = n.by ? `${disp(n.by)} ${n.title}` : n.title;
    k.bodyT.textContent = n.body || "";
    k.bodyT.hidden = !n.body;
    k.tm.textContent = since(n.ts);
    k.dot.hidden = n.read;
    k.b.classList.toggle("vf-nunread", !n.read);
    k.b.setAttribute(
      "aria-label",
      `${n.read ? "" : "Unread. "}${k.title.textContent}${n.body ? ": " + n.body : ""}. ${since(n.ts).replace(/^j/, "J")}.`,
    );
  }

  function renderBell(S, mod) {
    const { bellBtn, bellBadge } = ctx.dom;
    const list = notes().slice().reverse();
    const unread = inboxUnread();
    bellBadge.textContent = unread ? String(unread > 99 ? "99+" : unread) : "";
    if (unread > (ui.lastBell ?? unread)) {
      bellBadge.classList.remove("vf-badge-pop");
      void bellBadge.offsetWidth;
      bellBadge.classList.add("vf-badge-pop");
    }
    ui.lastBell = unread;
    bellBtn.setAttribute("aria-label", unread ? `Inbox, ${unread} unread` : "Inbox");
    bellBtn.title = bellBtn.getAttribute("aria-label");
    bellBtn.hidden = !S.me;
    ctx.tabBtns.more._badge.textContent = "";
    ctx.menu.more.bell._d.textContent = unread ? `${unread} unread` : "All read";
    if (ui.pop !== bellPop) return;
    bpAll.hidden = !unread;
    ixCount.textContent = unread ? String(unread) : "";
    ixCount.hidden = !unread;
    const owner = Core.me.isOwner;
    const tab = ixTab[ui.ixTab] ? ui.ixTab : "needs";
    const rows = owner ? ctx.fn.revRows(S) : [];
    const need = needItems(S);
    const needRev = rows.filter(revNeeds).map((r) => ({ ...r, ck: r.st }));
    const mineNow = inbox()
      .filter((i) => i.group === "mine" && (i.unread || ["waiting", "running"].includes(i.status)))
      .sort((a, b) => b.changedTs - a.changedTs)
      .map((i) => ({ ...i, ck: i.status }));
    const unreadNotes = list.filter((n) => !n.read).length;
    const counts = {
      needs: needRev.length + need.q.length + need.ix.length,
      mine: mineNow.length,
      notes: unreadNotes,
    };
    for (const [k, b] of Object.entries(ixTabBtn)) {
      b.textContent = k in counts ? `${b._l} · ${counts[k]}` : b._l;
      b.setAttribute("aria-pressed", String(k === tab));
    }
    for (const [k, el] of Object.entries(ixTab)) el.hidden = k !== tab;
    if (tab === "needs") {
      const shown = ixFilter("needs", [...needRev, ...need.q, ...need.ix]);
      const sRev = shown.filter((x) => x.st);
      const sQ = shown.filter((x) => x.t);
      const sIx = shown.filter((x) => x.kind);
      revBox.hidden = !sRev.length;
      revBox._h.textContent = `Requests to Claude · ${sRev.length}`;
      sync(revList, sRev, (r) => r.key, ctx.fn.makeRev, ctx.fn.fillRev);
      const pending = sRev.filter((r) => r.r?.status === "pending");
      const runnable = pending.filter((r) => ui.reqSeen.has(r.r.id)).length;
      runAllBtn.lastChild.textContent = `Run all shown (${runnable})`;
      runAllBtn.setAttribute("aria-disabled", String(!runnable));
      runAllBtn.disabled = !runnable;
      runAllBtn.hidden = !pending.length;
      needQBox.hidden = !sQ.length;
      needQBox._h.textContent = `${owner ? "Waiting on you" : "To place"} · ${sQ.length}`;
      sync(needQ, sQ, (i) => i.id, makeIbQ, fillIbQ);
      needIxBox.hidden = !sIx.length;
      needIxBox._h.textContent = `For you · ${sIx.length}`;
      sync(
        needIx,
        sIx,
        (i) => i.key,
        makeIx,
        (li, i) => fillIx(li, i, S),
      );
      needEmpty.hidden = shown.length > 0;
      needEmpty.textContent = counts.needs ? CHIPS_EMPTY : NEED_EMPTY;
    } else if (tab === "mine") {
      const shown = ixFilter("mine", mineNow);
      sync(
        ixMineList,
        shown,
        (i) => i.key,
        makeIx,
        (li, i) => fillIx(li, i, S),
      );
      ixMineEmpty.hidden = shown.length > 0;
      ixMineEmpty.textContent = mineNow.length
        ? CHIPS_EMPTY
        : "Nothing waiting or new on your requests. Ask Claude on a question and it shows here until you open the answer; opened ones are in History.";
    } else if (tab === "notes") {
      const u = urgent();
      const mine = new Set(popKinds().map(([k]) => k));
      for (const [k, b] of Object.entries(popRows)) {
        b.hidden = !mine.has(k);
        b.setAttribute("aria-checked", String(u.includes(k)));
      }
      gPopBox.hidden = !Core.me.isOwner;
      if (Core.me.isOwner) {
        const g = guestDefault();
        for (const [k, b] of Object.entries(gPopRows))
          b.setAttribute("aria-checked", String(g.includes(k)));
      }
      popNote.textContent = owner
        ? "On: it pops up the moment it happens. Off: it waits in Needs you."
        : "On: it pops up the moment it happens. Off: it waits here.";
      bpUnread.setAttribute("aria-pressed", String(ui.unreadOnly));
      const kept = ixFilter(
        "notes",
        (ui.unreadOnly ? list.filter((n) => !n.read) : list).map((n) => ({ ...n, ck: n.kind })),
      );
      sync(
        nList,
        noteMore.page(kept, nList, `notes:${ui.unreadOnly}:${ixOffOf("notes").join()}`),
        (n) => n.id,
        makeNoteRow,
        fillNoteRow,
      );
      nEmpty.hidden = kept.length > 0;
      nEmpty.textContent = list.length
        ? ui.unreadOnly && !list.some((n) => !n.read)
          ? "No unread notifications."
          : CHIPS_EMPTY
        : NO_NOTES;
      const muted = new Set(pref("mute", []));
      const kinds = NOTE_KINDS.map(([kk]) => kk).filter(
        (kk) => mod || !["queue", "ready"].includes(kk),
      );
      const on = kinds.filter((kk) => !muted.has(kk)).length;
      muteBtn.textContent =
        on < kinds.length
          ? `Pop-ups and notifications · ${on} of ${kinds.length} kinds notify you`
          : "Pop-ups and notifications";
      muteBtn.setAttribute("aria-expanded", String(!!ui.muteOpen));
      ibSide.dataset.open = String(!!ui.muteOpen);
      for (const [kk, b] of Object.entries(muteRows)) {
        b.hidden = !mod && (kk === "queue" || kk === "ready");
        b.setAttribute("aria-checked", String(!muted.has(kk)));
      }
    } else {
      const h = historyItems(S);
      const all = [
        ...rows.filter((r) => !revNeeds(r)).map((r) => ({ ...r, ck: r.st })),
        ...h.q,
        ...h.ix,
      ];
      const shown = histMore.page(
        ixFilter("history", all).sort((a, b) => (b.changedTs ?? b.ts) - (a.changedTs ?? a.ts)),
        histRev,
        histKey(),
      );
      const sRev = shown.filter((x) => x.st);
      const sQ = shown.filter((x) => x.t);
      const sIx = shown.filter((x) => x.group === "mine");
      histRevBox.hidden = !sRev.length;
      histRevBox._h.textContent = "Requests to Claude";
      sync(histRev, sRev, (r) => r.key, ctx.fn.makeRev, ctx.fn.fillRev);
      histQBox.hidden = !sQ.length;
      histQBox._h.textContent = "Reports and pictures";
      sync(histQ, sQ, (i) => i.id, makeIbQ, fillIbQ);
      histIxBox.hidden = !sIx.length;
      histIxBox._h.textContent = "Your requests";
      sync(
        histIx,
        sIx,
        (i) => i.key,
        makeIx,
        (li, i) => fillIx(li, i, S),
      );
      histEmpty.hidden = shown.length > 0;
      histEmpty.textContent = all.length
        ? CHIPS_EMPTY
        : "Nothing here yet. What needed you and was handled shows here.";
    }
  }

  Object.assign(ctx, {
    inbox,
    popsUp,
    alertable,
    failWaits,
    revNeeds,
    needItems,
    ixOffOf,
    histKey,
    placeOpt,
    ixWhere,
    genWhere,
    ansLabel,
    genReq,
    GEN_LABEL,
    GEN_Q,
  });
  Object.assign(ctx.dom, { bellPop, bpScroll, revList, histRev, needQ, histQ, runAllBtn });
  Object.assign(ctx.fn, {
    openBell,
    goNote,
    openInboxItem,
    openGeneral,
    showRequest,
    ringRow,
    popsUp,
    renderBell,
  });
}
