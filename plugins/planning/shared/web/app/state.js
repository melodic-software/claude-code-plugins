import { AV, CONFIRM_OTHER, isSentStatus, plural, setKids } from "./dom.js";

export function createState(ctx) {
  const { Core, E, OTHER, btn, root } = ctx;
  const phone = matchMedia("(max-width: 720px)");
  const coarse = matchMedia("(pointer: coarse)");
  const docked = matchMedia("(min-width: 1100px)");
  const tapW = () => (coarse.matches ? "Tap" : "Click");
  const lightOS = matchMedia("(prefers-color-scheme: light)");
  const store = {
    get(k, d) {
      try {
        const v = localStorage.getItem(k);
        return v == null ? d : JSON.parse(v);
      } catch {
        return d;
      }
    },
    put(k, v) {
      try {
        localStorage.setItem(k, JSON.stringify(v));
      } catch {}
    },
  };
  const ui = {
    cur: "",
    mode: "focus",
    tab: "answer",
    drafts: {},
    kd: {},
    dirty: false,
    chatOpen: false,
    seenChat: null,
    pop: null,
    suggestOpen: false,
    editFrom: null,
    round: null,
    rstat: null,
    freshRound: 0,
    cmpRound: null,
    lastUnread: 0,
    order: store.get("vf-order", "new"),
    seen: store.get("vf-seen", {}),
    seenAt: null,
    propFilter: "new",
    reqSeen: new Set(),
    reqEditing: new Set(),
    resClosed: new Set(),
    askOpen: false,
    askKind: "ask",
    exp: new Set(),
    pcard: null,
    mergeFrom: "",
    mergeTo: "",
    bumped: false,
    heard: {},
    renaming: false,
    renameFor: null,
    tie: null,
    revealed: new Set(),
    clOpen: new Map(),
    liteOpen: new Set(),
    cites: {},
    hostFilter: "all",
    treeClosed: new Set(),
    askPanel: false,
    askMode: "ask",
    askQ: "",
    askSelf: false,
    apAud: null,
    askAud: null,
    picks: {},
    goalEditing: false,
    notified: {},
    msgMenu: null,
    more: {},
    peopleFilter: "all",
    peopleFind: "",
    unreadOnly: false,
    ixTab: store.get("vf-ixtab", "needs"),
    ixOff: store.get("vf-ix-off", {}),
    attDraft: {},
  };
  if (!ui.ixOff || typeof ui.ixOff !== "object" || Array.isArray(ui.ixOff)) ui.ixOff = {};

  const UNSENT = "vf-unsent";
  let unsent = (() => {
    try {
      const v = JSON.parse(sessionStorage.getItem(UNSENT) || "null");
      sessionStorage.removeItem(UNSENT);
      return v;
    } catch {
      return null;
    }
  })();
  const whoAmI = () => (Core.me.isOwner ? "owner" : Core.me.cid);
  function restoreUnsent() {
    if (!unsent || !Core.snapshot()?.me) return;
    const v = unsent;
    unsent = null;
    if (!v.who || v.who !== whoAmI()) return;
    Object.assign(ui.drafts, v.drafts || {});
    ui.restoreCur = v.cur || "";
    if (v.kit && typeof v.kit === "object") Object.assign(ui.kd, v.kit);
    for (const k of ctx.Kit.fields) if (k.draftKey && !k.f.value) k.key = null;
  }
  const hasUnsentDrafts = () => !!unsent;
  const saveUnsent = () => {
    if (Core.switching || (!unsent && !Core.snapshot()?.me)) return;
    const ta = ctx.dom.ta;
    if (ui.cur && ta) ui.drafts[ui.cur] = ta.value;
    const drafts = Object.fromEntries(
      Object.entries(ui.drafts).filter(([q, t]) => t && t !== Core.myAnswer(q)),
    );
    try {
      sessionStorage.setItem(
        UNSENT,
        JSON.stringify(
          unsent || { who: whoAmI(), drafts, kit: (ctx.Kit.store(), ui.kd), cur: ui.cur },
        ),
      );
    } catch {}
  };

  const roundOf = (q) => q.round || 1;
  const curRound = () => Core.state.round || { current: 1, status: "open" };
  const roundStatus = (n) =>
    (Core.state.rounds || []).find((r) => r.n === n)?.status ||
    (n < curRound().current ? "closed" : curRound().status);

  const PK = { pending: {}, out: {}, timer: 0, migrated: false };
  const localKey = () => "vf-prefs:" + (Core.me.cid || "anon");
  function localPrefs() {
    const who = Core.me.cid || "anon";
    const th = store.get("vf-theme", {});
    const t = store.get("vf-tb:" + who, {});
    const c = store.get("vf-claude:" + who, "");
    const old = {
      theme: th.mode,
      sort: t.sort,
      filter: t.filter,
      round: t.round,
      claudeTake: c === "session" ? undefined : c || undefined,
    };
    return {
      ...Object.fromEntries(Object.entries(old).filter(([, v]) => v !== undefined)),
      ...store.get(localKey(), {}),
    };
  }
  const basePrefs = () => Core.state.me?.prefs || localPrefs();
  function dropAcked() {
    const now = Core.state.serverTime || 0;
    for (const [k, p] of Object.entries(PK.pending)) if (p.ack && now > p.ack) delete PK.pending[k];
  }
  function prefs() {
    dropAcked();
    const out = { ...basePrefs() };
    for (const [k, p] of Object.entries(PK.pending)) out[k] = p.value;
    return out;
  }
  function pref(k, d) {
    dropAcked();
    const p = PK.pending[k];
    return (p ? p.value : basePrefs()[k]) ?? d;
  }
  function setPrefs(patch) {
    for (const [k, v] of Object.entries(patch)) {
      PK.pending[k] = { value: v };
      PK.out[k] = v;
    }
    store.put(localKey(), { ...store.get(localKey(), {}), ...patch });
    clearTimeout(PK.timer);
    PK.timer = setTimeout(flushPrefs, 500);
  }
  function flushPrefs() {
    if (!Object.keys(PK.out).length) return;
    if (!Core.state.me) {
      PK.timer = setTimeout(flushPrefs, 1500);
      return;
    }
    const set = PK.out;
    PK.out = {};
    Core.savePrefs(set)
      .then((j) => {
        for (const [k, v] of Object.entries(set))
          if (PK.pending[k] && JSON.stringify(PK.pending[k].value) === JSON.stringify(v))
            PK.pending[k].ack = j.ts;
      })
      .catch((x) => {
        if (x?.status === 400) {
          for (const k of Object.keys(set)) if (!(k in PK.out)) delete PK.pending[k];
          ctx.fn.render();
          return;
        }
        PK.out = { ...set, ...PK.out };
        clearTimeout(PK.timer);
        PK.timer = setTimeout(flushPrefs, 3000);
      });
  }
  function migratePrefs() {
    const me = Core.state.me;
    if (PK.migrated || !me) return;
    PK.migrated = true;
    if (Object.keys(me.prefs || {}).length) return;
    const local = localPrefs();
    if (Object.keys(local).length) setPrefs(local);
  }
  const sendPrefsNow = () => {
    clearTimeout(PK.timer);
    flushPrefs();
  };
  function tb() {
    const p = prefs();
    const t = { sort: p.sort || "new", filter: p.filter || "all", round: p.round || "all" };
    ui.order = t.sort === "votes" ? "votes" : "new";
    return t;
  }
  function setTb(patch) {
    setPrefs(patch);
    ctx.fn.render();
  }
  const claudePref = () => pref("claudeTake", "session");
  const openRounds = () => new Set(pref("expandedRounds", []));
  const setOpenRounds = (set) => {
    setPrefs({ expandedRounds: [...set].sort((a, b) => a - b) });
    ctx.fn.render();
  };
  const following = () => !!pref("follow", false) && Boolean(Core.state.settings.follow ?? true);

  const on = (t, ev, fn, opt) => t.addEventListener(ev, fn, opt);

  Core.context = () => ({
    view: ui.mode,
    tab: phone.matches ? ui.tab : "",
    qid: ui.cur || "",
    round: Core.state.questions.length ? curRound().current : null,
  });

  const st = () => Core.state.settings;
  const disp = (name) => (st().showNames ? name : Core.initials(name));
  const isMe = (c) => c === Core.me.cid;
  const youOr = (cid, name) => (isMe(cid) ? "You" : disp(name || "Someone"));
  const since = (ts) => Core.since(ts);
  const awayFor = (p) => {
    const a = p?.awaySince ? Core.span(p.awaySince) : "";
    return a ? ` ${a}` : "";
  };
  const nameOf = (pid, fallback = "") =>
    Core.state.people?.[pid]?.name ||
    Core.state.presence.find((p) => p.cid === pid)?.name ||
    fallback ||
    "Someone";
  const removeAsk = (name) => ({
    title: `Remove ${disp(name)}?`,
    ok: "Remove",
    body: `${disp(name)}'s link stops working and their answers, votes, chat and suggestions are hidden from everyone. You can restore them from Settings.`,
  });
  const av = (cid, name, size, focusable = false) => {
    const a = Core.avatar(cid, name, size);
    a.title = "";
    a.dataset.pid = cid;
    a.dataset.name = name;
    if (focusable) {
      a.tabIndex = 0;
      a.setAttribute("role", "button");
      a.setAttribute("aria-label", `${disp(name)}, show details`);
    }
    return a;
  };
  const whoLine = (cid, name, ts, size = AV.s, inBtn = false) => [
    ...(cid ? [av(cid, name, size, !inBtn)] : []),
    E("span", null, youOr(cid, name)),
    ...(ts ? [E("span", "vf-card-time", since(ts))] : []),
  ];
  const paintWho = (el, cid, name, ts, tail = "") => {
    const key = [cid, name, since(ts), st().showNames, tail].join("|");
    if (el._k === key) return;
    el._k = key;
    const parts = whoLine(cid, name, ts);
    if (tail) parts[cid ? 1 : 0].append(tail);
    setKids(el, parts);
  };
  function names(list) {
    const n = list.map((p) => disp(p.name));
    return n.length <= 2 ? n.join(" and ") : `${n[0]} and ${n.length - 1} others`;
  }
  const dialogEl = (cls, { tag = "div", label, labelledby }) => {
    const pop = E(tag, cls);
    pop.setAttribute("role", "dialog");
    if (labelledby) pop.setAttribute("aria-labelledby", labelledby);
    else pop.setAttribute("aria-label", label);
    pop.hidden = true;
    return pop;
  };
  const presState = (h) => (h ? (h.away ? "away" : "active") : "offline");
  const presWord = (h) => (h ? (h.away ? `away${awayFor(h)}` : "active") : "offline");
  function presDot(a, h) {
    a.dataset.presence = presState(h);
    if (!a.querySelector(".vf-pres")) {
      const d = E("span", "vf-pres");
      d.setAttribute("aria-hidden", "true");
      a.append(d);
    }
    return a;
  }
  function avStack(holder, people, max, size = AV.m, presence = false) {
    const one = (p) => {
      const a = av(p.cid, p.name, size);
      if (presence) {
        presDot(a, p);
        a.setAttribute("role", "img");
        a.setAttribute("aria-label", `${disp(p.name)}, ${presWord(p)}`);
      }
      return a;
    };
    holder.replaceChildren(...people.slice(0, max).map(one));
    if (people.length > max) holder.append(E("span", "vf-more", "+" + (people.length - max)));
  }

  function showMore(listKey, def, { all = false } = {}) {
    const foot = E("div", "vf-more-foot");
    const note = E("span", "vf-meta");
    const b = btn("vf-btn vf-btn-ghost vf-btn-sm");
    foot.append(note, b);
    foot.hidden = true;
    let list = null;
    let key = listKey;
    let n = def;
    b.onclick = () => {
      const from = n;
      ui.more[key] = all ? Number.POSITIVE_INFINITY : n + def;
      ctx.fn.render();
      const li = list?.children[from];
      const f = li && (li.querySelector("button:not([hidden]), [tabindex='0']") || li);
      if (f === li) li.tabIndex = -1;
      f?.focus();
    };
    return {
      foot,
      page(items, el, k = listKey) {
        list = el;
        key = k;
        n = Math.min(items.length, ui.more[k] ?? def);
        foot.hidden = items.length <= n;
        note.textContent = `Showing ${n} of ${items.length}`;
        b.textContent = all ? `Show all (${items.length})` : "Show more";
        return items.slice(0, n);
      },
    };
  }

  const votesOf = (a) => a.votes?.length || 0;
  const byVotes = (list) =>
    list.slice().sort((a, b) => votesOf(b) - votesOf(a) || !!b.rec - !!a.rec || a.ts - b.ts);
  const leadOf = (qid) => {
    const [top, next] = byVotes(Core.answersFor(qid));
    return top && votesOf(top) && (!next || votesOf(next) < votesOf(top)) ? top.cid : "";
  };
  function ordered(qid) {
    const lk = Core.lockOf(qid);
    tb();
    const all = Core.answersFor(qid).filter((a) => !a.option);
    const list = ui.order === "votes" ? byVotes(all) : all.slice().sort((a, b) => b.ts - a.ts);
    const i = lk ? list.findIndex((a) => a.cid === lk.answerCid) : -1;
    if (i > 0) list.unshift(...list.splice(i, 1));
    return list;
  }
  const agreeing = (a) =>
    Core.state.presence.filter((p) => p.cid === a.cid || (a.votes || []).includes(p.cid)).length;
  const openSugs = (qid) => Core.suggestionsFor(qid).filter((s) => s.status === "open");
  const qById = (id) => Core.state.questions.find((q) => q.id === id);
  const isSent = (q) => isSentStatus(roundStatus(roundOf(q)));
  const notOpenYet = (q) => roundOf(q) > curRound().current;
  const closedToMe = () => (!!Core.state.ended && !Core.me.isOwner) || !!Core.state.youRemoved;
  const readOnly = (q) => !!q && (isSent(q) || notOpenYet(q) || closedToMe());
  const myRec = (qid) => Core.myRecord(qid);
  const hasAnswered = (qid) => !!myRec(qid);
  const askedOfMe = (qid) => Core.askedOf(qid).includes(Core.me.cid);
  const otherAnswer = (qid) =>
    Core.answersFor(qid).find((a) => !a.claude && !a.option && a.cid !== Core.me.cid);
  function myState(qid) {
    if (hasAnswered(qid)) return "answered";
    if (Core.tookPart(qid)) return "took";
    return !askedOfMe(qid) && otherAnswer(qid) ? "soft" : "open";
  }
  const isOpenForMe = (id) => {
    const q = qById(id);
    return !!q && ["open", "soft"].includes(myState(id)) && !Core.lockOf(id) && !readOnly(q);
  };
  function catchUp() {
    const S = Core.state;
    if (Core.me.isOwner || !S.me || S.ended || S.youRemoved) return null;
    const behind = S.questions.filter(
      (q) =>
        roundStatus(roundOf(q)) === "closed" &&
        !Core.lockOf(q.id) &&
        ["open", "soft"].includes(myState(q.id)),
    );
    if (!behind.length) return null;
    const n = Math.min(...behind.map(roundOf));
    const qs = behind.filter((q) => roundOf(q) === n);
    return {
      n,
      qs,
      text: `Round ${n} has ${plural(qs.length, "question")} you haven't answered. Answers there still go to Claude, marked late.`,
    };
  }
  function catchUpEl(onGo) {
    const p = E("p", "vf-catchup");
    const t = E("span", "vf-catchup-t");
    const go = btn("vf-lbtn");
    p.append(t, " ", go);
    go.onclick = () => {
      const id = p._q;
      if (!id) return;
      onGo?.();
      ctx.fn.focusQuestion(id);
    };
    p._paint = (cu) => {
      p.hidden = !cu;
      if (!cu) return;
      t.textContent = cu.text;
      go.textContent = `Catch up on round ${cu.n}`;
      p._q = cu.qs[0].id;
    };
    return p;
  }

  const optionsOf = (q) => q?.options || [];
  const isChoice = (q) => ["choice", "confirm", "multi", "scale", "rank"].includes(q?.format);
  const isFormat = (q) => ["multi", "scale", "rank"].includes(q?.format);
  const otherOf = (q) => optionsOf(q).find((o) => o.other) || null;
  const realOptions = (q) => optionsOf(q).filter((o) => !o.other);
  function savedPick(q, rec) {
    if (!q || !rec) return null;
    if (q.format === "multi") return rec.picks?.length ? { options: rec.picks } : null;
    if (q.format === "scale") return rec.value == null ? null : { value: rec.value };
    if (q.format === "rank") return rec.order?.length ? { order: rec.order } : null;
    return rec.pick ? { option: rec.pick } : null;
  }
  const commentFirst = (q) =>
    q?.purpose === "poll" || isFormat(q) || (q?.format === "choice" && !!otherOf(q));
  const pickLabel = (q, id) => optionsOf(q).find((o) => o.id === id)?.label || id;
  function pickedText(q, a) {
    if (!q || a.claude || a.option) return "";
    const own = `${isMe(a.cid) ? "your" : "their"} own option`;
    if (a.picks?.length)
      return `Picked: ${a.picks
        .filter((o) => o !== OTHER)
        .map((o) => pickLabel(q, o))
        .join(", ")}${a.other ? `${a.picks.length > 1 ? ", and " : ""}${own}` : ""}`;
    if (a.value != null) {
      const end = a.value === q.min ? q.labels?.min : a.value === q.max ? q.labels?.max : "";
      return `Chose ${a.value} of ${q.max}${end ? ` (${end})` : ""}`;
    }
    if (a.order?.length)
      return `Ranked: ${a.order.map((o) => (o === OTHER ? own : pickLabel(q, o))).join(" > ")}`;
    if (a.pick === OTHER) return own[0].toUpperCase() + own.slice(1);
    const opt = a.pick && optionsOf(q).find((o) => o.id === a.pick);
    if (opt) return `Picked: ${opt.label}`;
    return q.format === "confirm" ? CONFIRM_OTHER : "";
  }
  const peopleAnswers = (qid) => Core.answersFor(qid).filter((a) => !a.option);
  const iVoted = (qid) => Core.answersFor(qid).some((a) => (a.votes || []).includes(Core.me.cid));
  const answerFirst = () => {
    const p = claudePref();
    return p === "session" ? st().hideClaude : p === "answerFirst";
  };
  const claudeHidden = (qid) =>
    answerFirst() && !ui.revealed.has(qid) && !hasAnswered(qid) && !iVoted(qid);
  function resultsWait(q) {
    if (!q || Core.me.isOwner || Core.lockOf(q.id)) return false;
    if (q.purpose === "poll") return !savedPick(q, myRec(q.id));
    return (
      answerFirst() &&
      isChoice(q) &&
      !Core.canModerate() &&
      !ui.revealed.has(q.id) &&
      !hasAnswered(q.id) &&
      !iVoted(q.id)
    );
  }
  function claudeChosen(a, qid, lead) {
    const lk = Core.lockOf(qid);
    if (lk && lk.answerCid === a.cid) return "locked";
    if (lead === a.cid) return "leading";
    if (votesOf(a)) return "voted";
    return "";
  }
  const simpleView = () => !Core.canModerate() && pref("toolbar", "simple") !== "full";
  function passes(q, t) {
    if (t.round !== "all" && String(roundOf(q)) !== t.round) return false;
    const lk = Core.lockOf(q.id);
    switch (t.filter) {
      case "open":
        return !lk;
      case "locked":
        return !!lk;
      case "review":
        return !!q.needsReview;
      case "mine":
        return hasAnswered(q.id) || Core.state.ideas.some((i) => isMe(i.cid) && i.qid === q.id);
      case "research":
        return !!(Core.state.research?.[q.id] || []).length;
      case "proto":
        return q.formatKind === "prototype";
      default:
        return true;
    }
  }
  const totalVotes = (qid) => Core.answersFor(qid).reduce((n, a) => n + votesOf(a), 0);
  function shownQuestions() {
    const t = tb();
    const simple = simpleView();
    const all = Core.state.questions;
    const pos = new Map(all.map((q, i) => [q.id, i]));
    const qs = all.filter((q) => simple || passes(q, t));
    const rank = (q) =>
      simple
        ? 0
        : t.sort === "votes"
          ? -totalVotes(q.id)
          : t.sort === "unanswered"
            ? +(myState(q.id) !== "open")
            : 0;
    const key = new Map(qs.map((q) => [q.id, rank(q)]));
    return qs.sort(
      (a, b) =>
        roundOf(a) - roundOf(b) || key.get(a.id) - key.get(b.id) || pos.get(a.id) - pos.get(b.id),
    );
  }
  const notes = () => Core.state.me?.notifications || [];
  const laterItems = () => Core.state.ideas.filter((i) => i.status === "later");
  const dlgOpen = () => !!root.querySelector("dialog.vf-dlg[open]");
  const httpUrl = (u) => {
    try {
      return ["http:", "https:"].includes(new URL(u).protocol) ? u : "";
    } catch {
      return "";
    }
  };
  const optCard = (qid, id) => Core.answersFor(qid).find((a) => a.option && a.cid === id);
  const chose = (n) => (n ? `${n} ${n === 1 ? "person" : "people"} chose this` : "No picks yet");

  Object.assign(ctx, {
    phone,
    coarse,
    docked,
    tapW,
    lightOS,
    store,
    ui,
    restoreUnsent,
    hasUnsentDrafts,
    saveUnsent,
    roundOf,
    curRound,
    roundStatus,
    prefs,
    pref,
    setPrefs,
    migratePrefs,
    sendPrefsNow,
    tb,
    setTb,
    claudePref,
    openRounds,
    setOpenRounds,
    following,
    on,
    st,
    disp,
    isMe,
    youOr,
    since,
    awayFor,
    nameOf,
    removeAsk,
    av,
    whoLine,
    paintWho,
    names,
    dialogEl,
    presState,
    presWord,
    presDot,
    avStack,
    showMore,
    votesOf,
    byVotes,
    leadOf,
    ordered,
    agreeing,
    openSugs,
    qById,
    notOpenYet,
    closedToMe,
    readOnly,
    myRec,
    hasAnswered,
    askedOfMe,
    otherAnswer,
    myState,
    isOpenForMe,
    catchUp,
    catchUpEl,
    optionsOf,
    isChoice,
    isFormat,
    otherOf,
    realOptions,
    savedPick,
    commentFirst,
    pickedText,
    peopleAnswers,
    claudeHidden,
    resultsWait,
    claudeChosen,
    simpleView,
    shownQuestions,
    notes,
    laterItems,
    dlgOpen,
    httpUrl,
    optCard,
    chose,
  });
}
