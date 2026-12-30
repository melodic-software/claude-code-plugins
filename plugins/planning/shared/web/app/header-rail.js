import {
  AV,
  canCancelSend,
  FILTER_LABEL,
  isSentStatus,
  sendLabel,
  sync,
  WORKING_SHOWN_AFTER,
} from "./dom.js";
import { icon } from "./icons.js";

const MENU = [
  ["ask", "sparkle", "Ask Claude", "", "more"],
  ["bell", "host", "Inbox", "", "more"],
  ["theme", "system", "Theme", "", "more"],
  ["follow", "forward", "Follow host", "", "more"],
  ["share", "link", "Share", "", "more"],
  ["settings", "gear", "Settings", "", "more help"],
  ["host", "host", "Host view", "", "more"],
  ["tour", "help", "Show me around", "A one-minute tour", "more help"],
  ["intro", "doc", "Why you're here", "", "more help"],
  ["report", "alert", "Report a problem", "Tell the host something is broken", "more help"],
  ["myreps", "doc", "Your reports", "What you reported and where it stands", "more help"],
  ["records", "doc", "What this page records", "", "more"],
  ["decisions", "doc", "Decisions", "Every decision and what moved it, for you only", "more help"],
  [
    "health",
    "doc",
    "Host Health",
    "Errors, slow actions and taps on this page, for you only",
    "more help",
  ],
];

export function initHeaderRail(ctx) {
  const {
    Core,
    E,
    root,
    ui,
    phone,
    store,
    on,
    btn,
    ibtn,
    lbtn,
    dots,
    guarded,
    flash,
    fail,
    curRound,
    roundOf,
    setTb,
    tb,
    simpleView,
    shownQuestions,
    catchUp,
    catchUpEl,
    openRounds,
    setOpenRounds,
    myState,
    closedToMe,
    openSugs,
    av,
    avStack,
    presDot,
    presState,
    presWord,
    disp,
    youOr,
    isMe,
    since,
    awayFor,
    names,
    following,
  } = ctx;

  const top = E("header", "vf-top");
  const brand = E("div", "vf-brand");
  const titleTxt = E("span", "vf-title");
  const titleEdit = ibtn("vf-tbtn vf-tbtn-quiet vf-pencil", "pencil", "Rename this session");
  const titleInput = E("input", "vf-input vf-title-input");
  titleInput.maxLength = 80;
  titleInput.hidden = true;
  titleInput.setAttribute("aria-label", "Session title");
  const titles = E("div", "vf-titles");
  const titleRow = E("div", "vf-titlerow");
  const goalRow = E("div", "vf-goalrow");
  const goalTxt = E("span", "vf-goal");
  const goalEdit = ibtn(
    "vf-tbtn vf-tbtn-quiet vf-pencil vf-goal-pencil",
    "pencil",
    "Set the session goal",
  );
  const goalAdd = btn("vf-goal-add", "Add a goal");
  const goalInput = E("input", "vf-input vf-goal-input");
  goalInput.maxLength = 200;
  goalInput.hidden = true;
  goalInput.setAttribute("aria-label", "Session goal");
  goalInput.placeholder = "What this session should settle";
  const live = E("span", "vf-live");
  live.setAttribute("role", "status");
  const liveTxt = E("span", "vf-live-txt");
  live.append(E("span", "vf-live-dot"), liveTxt);
  titleRow.append(titleTxt, titleInput, titleEdit, live);
  goalRow.append(goalTxt, goalAdd, goalInput, goalEdit);
  titles.append(titleRow, goalRow);
  const brandSlot = document.querySelector("#rv-brand-slot > .rv-brand");
  brand.append(...(brandSlot ? [brandSlot] : []), E("span", "vf-mark"), titles);
  const people = E("div", "vf-people");
  people.setAttribute("aria-label", "People here");
  const hereCount = E("span", "vf-here");
  const shareBtn = lbtn("vf-tbtn vf-sharebtn", "link", "Share");
  shareBtn.setAttribute("aria-haspopup", "dialog");
  const shareTxt = shareBtn.lastChild;
  const follow = btn("vf-follow");
  follow.setAttribute("aria-pressed", "false");
  const followTxt = E("span", "vf-follow-txt");
  follow.append(E("span", "vf-switch"), followTxt);
  const keysBtn = ibtn(
    "vf-tbtn vf-icon-btn vf-keysbtn",
    "help",
    "Help: the tour and keyboard shortcuts (?)",
  );
  keysBtn.setAttribute("aria-haspopup", "dialog");
  const gear = ibtn("vf-tbtn vf-icon-btn vf-gear", "gear", "Session settings");
  gear.setAttribute("aria-haspopup", "dialog");
  const askTop = lbtn("vf-tbtn vf-asktop", "sparkle", "Ask Claude");
  askTop.setAttribute("aria-haspopup", "dialog");
  askTop.setAttribute("aria-expanded", "false");
  askTop.setAttribute("aria-label", "Ask Claude");
  const themeBtn = btn("vf-tbtn vf-icon-btn vf-themebtn");
  const bellBtn = btn("vf-tbtn vf-bell vf-inboxbtn");
  bellBtn.setAttribute("aria-haspopup", "dialog");
  bellBtn.setAttribute("aria-expanded", "false");
  const bellBadge = E("span", "vf-bell-n");
  bellBtn.append(icon("host"), E("span", "vf-inbox-l", "Inbox"), bellBadge);
  top.append(
    brand,
    E("div", "vf-spacer"),
    people,
    hereCount,
    askTop,
    shareBtn,
    follow,
    keysBtn,
    themeBtn,
    bellBtn,
    gear,
  );

  const body = E("main", "vf-body");
  const rail = E("aside", "vf-rail");
  const railHead = E("div", "vf-head");
  const railMeta = E("span", "vf-meta");
  railHead.append(E("h2", "vf-h2", "Questions"), railMeta);
  const rounds = E("div", "vf-rounds");
  const groups = E("div", "vf-groups");
  const nextBox = E("div", "vf-next");
  nextBox.setAttribute("role", "status");
  const nextTxt = E("span", "vf-next-txt");
  const cancelSend = btn("vf-btn vf-btn-ghost vf-btn-sm vf-cancel-send", "Cancel sending");
  cancelSend.hidden = true;
  cancelSend.onclick = guarded(
    () => ({
      title: `Cancel sending round ${curRound().current}?`,
      body: "Claude will not pick this round up. It goes back to open, so people can answer and vote again until you send it.",
      ok: "Cancel sending",
      safe: "Keep it sent",
    }),
    () =>
      Core.cancelRound()
        .then(() => flash("Round reopened. Send it again when it is ready."))
        .catch(fail),
  );

  function makeStepper() {
    const ol = E("ol", "vf-steps");
    ol._items = ["sent", "working", "here"].map((k) => {
      const li = E("li", "vf-step");
      li.dataset.k = k;
      li.append(E("span", "vf-step-dot"), E("span", "vf-step-txt"));
      ol.append(li);
      return li;
    });
    return ol;
  }
  const longFor = (ts) =>
    ts && (Core.state.serverTime || Date.now() / 1000) - ts >= WORKING_SHOWN_AFTER
      ? Core.span(ts)
      : "";
  const workingFor = (R) => (R.status === "working" ? longFor(R.ackAt) : "");
  const waitingFor = (R) => (R.status === "sent" ? longFor(R.sentAt) : "");
  function fillStepper(ol, R) {
    const st2 = R.status === "working" ? 1 : 0;
    const n = R.current + 1;
    const took = workingFor(R);
    const waited = waitingFor(R);
    const labels = [
      waited ? `Waiting for Claude · ${waited}` : "Waiting for Claude",
      took ? `Claude is working · ${took}` : "Claude is working",
      `Round ${n} is here`,
    ];
    ol._items.forEach((li, i) => {
      li.lastChild.textContent = labels[i];
      li.dataset.state = i < st2 ? "done" : i === st2 ? "now" : "todo";
      if (i === st2) li.setAttribute("aria-current", "step");
      else li.removeAttribute("aria-current");
    });
    ol.setAttribute("aria-label", `Round ${R.current} went to Claude: ${labels[st2]}`);
  }
  const railSteps = makeStepper();
  const stepNote = E("p", "vf-step-note");
  nextBox.append(nextTxt, railSteps, stepNote, cancelSend);
  const railEmpty = E(
    "p",
    "vf-empty vf-empty-sm vf-rail-empty",
    "No questions yet. Round 1 lists here as soon as it opens.",
  );
  const railFilter = E("p", "vf-railfilter");
  const railFilterTxt = E("span");
  const railFilterAll = btn("vf-lbtn", "Show all");
  railFilter.append(railFilterTxt, railFilterAll);
  railFilter.hidden = true;
  railFilterAll.onclick = () => setTb({ filter: "all", round: "all" });
  rounds.append(railEmpty, railFilter, groups, nextBox);
  const railFoot = E("div", "vf-railfoot");
  function railRow(label) {
    const b = btn("vf-proprow");
    b.setAttribute("aria-haspopup", "dialog");
    b.setAttribute("aria-expanded", "false");
    const count = E("span", "vf-count");
    b.append(E("span", "vf-proprow-label", label), count, icon("chevR", "vf-i vf-chev"));
    b._count = count;
    return b;
  }
  const propRow = railRow("Proposed");
  const myProp = E("ul", "vf-myprops");
  myProp.setAttribute("aria-label", "Your proposals");
  const proposeBtn = lbtn("vf-btn vf-propose", "plus", "Propose a question");
  proposeBtn.setAttribute("aria-haspopup", "dialog");
  proposeBtn.setAttribute("aria-expanded", "false");
  railFoot.append(propRow, myProp, proposeBtn);
  rail.append(railHead, rounds, railFoot);

  const tabs = E("nav", "vf-tabs");
  tabs.setAttribute("aria-label", "Sections");
  const tabBtns = {};
  for (const [k, label] of [
    ["questions", "Questions"],
    ["answer", "Answer"],
    ["compare", "Compare"],
    ["tree", "Tree"],
    ["more", "More"],
  ]) {
    const b = btn("vf-tab");
    const ico = E("span", "vf-tab-ico");
    const l = E("span", "vf-tab-l", label);
    b._badge = E("span", "vf-badge");
    ico.append(
      icon(
        { questions: "list", answer: "pencil", compare: "columns", tree: "tree", more: "more" }[k],
      ),
      b._badge,
    );
    b.append(ico, l);
    b.onclick = () => (k === "more" ? toggleMore() : ctx.fn.setTab(k));
    tabs.append(b);
    tabBtns[k] = b;
  }
  tabBtns.more.setAttribute("aria-haspopup", "dialog");
  tabBtns.more.setAttribute("aria-expanded", "false");

  const msList = E("div", "vf-mslist");
  const helpList = E("div", "vf-mslist vf-helplist");
  const menu = { more: {}, help: {} };
  for (const [k, ico, label, desc, onWhere] of MENU)
    for (const where of onWhere.split(" ")) {
      const b = btn(where === "help" ? `vf-hitem vf-help-${k}` : `vf-msitem vf-ms-${k}`);
      const t = E("span", "vf-ms-l", label);
      const d = E("span", "vf-ms-d", desc);
      b.append(icon(ico), t, d);
      b._d = d;
      b._l = t;
      (where === "help" ? helpList : msList).append(b);
      menu[where][k] = b;
    }
  const menuShow = (k, visible) => {
    for (const m of Object.values(menu)) if (m[k]) m[k].hidden = !visible;
  };

  const moreSheet = E("div", "vf-pop vf-panel vf-moresheet");
  moreSheet.setAttribute("role", "dialog");
  moreSheet.setAttribute("aria-label", "More");
  moreSheet.hidden = true;
  moreSheet.dataset.kind = "panel";
  moreSheet.dataset.phone = "sheet";
  const msHead = E("div", "vf-pp-head");
  const msClose = ibtn("vf-tbtn vf-icon-btn vf-popx", "x", "Close More");
  msHead.append(E("h2", "vf-pop-title", "More"), msClose);
  moreSheet.append(msHead, msList);
  const togglePop = (pop, from) =>
    ui.pop === pop ? ctx.fn.closePop() : ctx.fn.openSurface(pop, from);
  const toggleMore = () => togglePop(moreSheet, tabBtns.more);

  const MENU_RUN = {
    ask: () => {
      ctx.fn.closePop();
      ctx.fn.openAskPanel(null, Core.GENERAL);
    },
    bell: (from) => {
      ctx.fn.closePop();
      ctx.fn.openBell(from);
    },
    theme: () => ctx.fn.cycleTheme(),
    follow: () => ctx.fn.setFollow(!following()),
    share: (from) => ctx.fn.openSurface(ctx.dom.sharePop, from),
    host: () => {
      ctx.fn.closePop();
      ctx.fn.setTab("host");
    },
    settings: (from) => {
      ctx.fn.closePop();
      if (Core.me.isOwner) return ctx.fn.openSurface(ctx.dom.settingsPop, from);
      const mine = people.querySelector(".vf-person-me");
      if (mine?.offsetParent) ctx.fn.showCard(mine, true);
      else ctx.fn.showCard(from, true, { pid: Core.me.cid, name: Core.me.name });
    },
    tour: (from) => ctx.fn.startTour(from),
    intro: (from) => {
      ctx.fn.closePop();
      ctx.fn.openIntro(from);
    },
    report: (from) => ctx.fn.openReport(from),
    myreps: (from) => ctx.fn.openSurface(ctx.dom.myRepPop, from),
    records: () => {
      ctx.fn.closePop();
      Core.telemetry.openRecords();
    },
    decisions: (from) => {
      ctx.fn.closePop();
      ctx.fn.openDecisions(from);
    },
    health: (from) => {
      ctx.fn.closePop();
      ctx.fn.openHealth(from);
    },
  };
  for (const [where, m] of Object.entries(menu))
    for (const [k, b] of Object.entries(m)) {
      b.onclick = () => {
        const from =
          where === "more"
            ? tabBtns.more
            : keysBtn.offsetParent
              ? keysBtn
              : gear.offsetParent
                ? gear
                : top;
        MENU_RUN[k](from);
      };
    }

  function startTitleEdit() {
    titleInput.value = Core.state.title || "Interview";
    titleInput.hidden = false;
    titleTxt.hidden = true;
    titleEdit.hidden = true;
    titleInput.focus();
    titleInput.select();
  }
  function endTitleEdit(save) {
    if (titleInput.hidden) return;
    const v = titleInput.value.trim();
    titleInput.hidden = true;
    titleTxt.hidden = false;
    titleEdit.hidden = false;
    if (save && v && v !== (Core.state.title || "Interview"))
      Core.setTitle(v)
        .then(() => flash("Title saved."))
        .catch(fail);
    ctx.fn.render();
  }
  function startGoalEdit() {
    goalInput.value = Core.state.goal || "";
    ui.goalEditing = true;
    ctx.fn.render();
    goalInput.focus();
    goalInput.select();
  }
  function endGoalEdit(save) {
    if (!ui.goalEditing) return;
    ui.goalEditing = false;
    const v = goalInput.value.trim();
    if (save && v !== (Core.state.goal || ""))
      Core.setGoal(v)
        .then(() => flash(v ? "Goal saved." : "Goal cleared."))
        .catch(fail);
    ctx.fn.render();
  }

  function inlineEdit(input, end, back) {
    on(input, "keydown", (e) => {
      if (e.key === "Enter") {
        e.preventDefault();
        end(true);
      }
      if (e.key === "Escape") {
        e.stopPropagation();
        end(false);
        back.focus();
      }
    });
    on(input, "blur", () => end(true));
  }
  titleEdit.onclick = startTitleEdit;
  inlineEdit(titleInput, endTitleEdit, titleEdit);
  goalEdit.onclick = startGoalEdit;
  goalAdd.onclick = startGoalEdit;
  inlineEdit(goalInput, endGoalEdit, goalEdit);
  follow.onclick = () => ctx.fn.setFollow(!following());
  themeBtn.onclick = () => ctx.fn.cycleTheme();
  askTop.onclick = () =>
    ui.pop === ctx.dom.askPanel ? ctx.fn.closePop() : ctx.fn.openAskPanel(null, Core.GENERAL);
  bellBtn.onclick = () => ctx.fn.openBell(bellBtn);
  gear.onclick = () => togglePop(ctx.dom.settingsPop, gear);
  shareBtn.onclick = () => togglePop(ctx.dom.sharePop, shareBtn);
  keysBtn.onclick = () => togglePop(ctx.dom.keysPop, keysBtn);
  propRow.onclick = () => togglePop(ctx.PP.pop, propRow);
  proposeBtn.onclick = () =>
    ui.pop === ctx.dom.proposePop ? ctx.fn.closePop() : ctx.fn.openPropose();

  function makeQ(q) {
    const li = E("li");
    const b = btn("vf-q");
    b.dataset.qid = q.id;
    const stat = E("span", "vf-qstat");
    const num = E("span", "vf-qnum", q.id.slice(1));
    const badge = E("span", "vf-qlock");
    stat.setAttribute("aria-hidden", "true");
    stat.dataset.long = String(num.textContent.length > 2);
    badge.append(icon("lock"));
    stat.append(num, badge);
    const mid = E("span", "vf-qmid");
    mid.append(
      E("span", "vf-qtxt"),
      E("span", "vf-chip vf-chip-brass"),
      E("span", "vf-review vf-review-sm"),
    );
    mid.lastChild.append(icon("alert"), E("span"));
    const side = E("span", "vf-qside");
    side.append(E("span", "vf-avrow"), dots(), E("span", "vf-ndot"));
    b.append(stat, mid, side);
    b.onclick = () => {
      ctx.fn.select(q.id, { manual: true });
      if (phone.matches) ctx.fn.setTab(ui.mode === "compare" ? "compare" : "answer");
    };
    li.append(b);
    return li;
  }
  function fillQ(li, q, mod) {
    const b = li.firstChild;
    const [, mid, side] = b.children;
    const mine = myState(q.id);
    const lk = Core.lockOf(q.id);
    const others = Core.others(q.id);
    const typing = others.some((p) => p.typing);
    const nSug = openSugs(q.id).length;
    b.classList.toggle("vf-q-cur", q.id === ui.cur);
    b.setAttribute("aria-current", q.id === ui.cur ? "true" : "false");
    b.dataset.stat = lk ? "locked" : { answered: "done", took: "took", soft: "soft" }[mine] || "";
    b.title = lk
      ? "Locked"
      : { answered: "Answered", took: "Took part", soft: "Optional: someone answered" }[mine] ||
        "Open";
    mid.children[0].textContent = q.text;
    mid.children[1].textContent =
      mod && lk && nSug ? `${nSug} suggestion${nSug > 1 ? "s" : ""}` : "";
    mid.children[1].hidden = !mid.children[1].textContent;
    const rv = ctx.fn.reviewText(q);
    mid.children[2].lastChild.textContent = rv;
    mid.children[2].hidden = !rv;
    avStack(side.firstChild, others, 3, AV.s);
    side.children[1].classList.toggle("vf-on", typing);
    const seenTs = ui.seen[q.id];
    const fresh =
      q.id !== ui.cur &&
      seenTs != null &&
      Core.answersFor(q.id).some((a) => a.ts > seenTs && !isMe(a.cid));
    side.lastChild.hidden = !fresh;
    const qt = q.text.trim();
    const qEnd = /[.?!]$/.test(qt) ? "" : ".";
    b.setAttribute(
      "aria-label",
      `Question ${q.id.slice(1)}: ${qt}${qEnd} ${lk ? "Locked." : { answered: "You answered.", took: "You took part.", soft: "Optional: someone answered." }[mine] || "Not answered."}${rv ? " " + rv + "." : ""}${fresh ? " New answers." : ""}${others.length ? " " + names(others) + " here." : ""}${typing ? " Someone is typing." : ""}`,
    );
  }

  function renderHeaderAndRail(S, { me, s, mod, qs, owner, here, R, cur }) {
    const hereN = here.length + (here.some((p) => isMe(p.cid)) ? 0 : 1);
    const hereTxt = hereN === 1 ? "only you here" : `${hereN} here`;
    const title = S.title || "Interview";
    if (titleTxt.textContent !== title) titleTxt.textContent = title;
    titleEdit.hidden = !me.isOwner || !titleInput.hidden;
    const goal = S.goal || "";
    if (goalTxt.textContent !== goal) goalTxt.textContent = goal;
    goalTxt.title = goal;
    goalInput.hidden = !ui.goalEditing;
    goalTxt.hidden = ui.goalEditing || !goal;
    goalAdd.hidden = ui.goalEditing || !!goal || !me.isOwner;
    goalEdit.hidden = ui.goalEditing || !goal || !me.isOwner;
    goalRow.hidden = !ui.goalEditing && !goal && goalAdd.hidden;
    askTop.hidden = closedToMe();
    if (askTop.hidden && ui.pop === ctx.dom.askPanel) ctx.fn.closePop();
    root.dataset.live = Core.live ? "on" : "off";
    liveTxt.textContent = Core.live ? "Live" : "Reconnecting…";
    const ppl = [...here].sort((a, b) => isMe(b.cid) - isMe(a.cid) || !!a.away - !!b.away);
    sync(
      people,
      ppl.slice(0, 7),
      (p) => p.cid,
      (p) => {
        const b = btn("vf-person vf-person-act");
        b.append(av(p.cid, p.name, AV.l));
        return b;
      },
      (b, p) => {
        const role = p.owner ? "host" : p.leader ? "leader" : "";
        const label = `${youOr(p.cid, p.name)}${role ? ", " + role : ""}, ${presWord(p)}. Show details`;
        b.setAttribute("aria-label", label);
        b.dataset.role = role;
        b.dataset.presence = presState(p);
        b.title = p.away ? `${disp(p.name)}: away${awayFor(p)}` : "";
        b.dataset.pid = p.cid;
        b.dataset.name = p.name;
        b.classList.toggle("vf-person-me", isMe(p.cid));
        const a = b.firstChild;
        if (a.textContent !== Core.initials(p.name) || a.dataset.name !== p.name)
          b.replaceChildren(av(p.cid, p.name, AV.l));
        presDot(b.firstChild, p);
      },
    );
    hereCount.textContent =
      here.length > 7 ? `+${here.length - 7}` : hereTxt[0].toUpperCase() + hereTxt.slice(1);
    follow.hidden = me.isOwner || !s.follow;
    followTxt.textContent = owner ? `Follow ${disp(owner.name)}` : "Follow host";
    follow.classList.toggle("vf-dim", !owner);
    gear.hidden = !me.isOwner;
    shareBtn.hidden = !mod;
    if (!mod && ui.pop === ctx.dom.sharePop) ctx.fn.closePop();
    if (!me.isOwner && ui.pop === ctx.dom.settingsPop) ctx.fn.closePop();

    const url = Core.guestLink();
    const reshare = mod && !!S.shareChanged && store.get("vf-share-ack", "") !== url;
    shareBtn.classList.toggle("vf-tbtn-alert", reshare);
    shareTxt.textContent = reshare ? "Share again" : "Share";
    shareBtn.setAttribute(
      "aria-label",
      reshare ? "New guest link, share again" : "Share the guest link",
    );

    const answered = S.questions.filter(
      (q) => myState(q.id) !== "open" || Core.lockOf(q.id),
    ).length;
    const mineDone = (x) => ["answered", "took"].includes(myState(x.id)) || !!Core.lockOf(x.id);
    railMeta.textContent = `${S.questions.filter(mineDone).length} of ${S.questions.length} answered`;
    const byRound = new Map();
    const shownQs = shownQuestions();
    const cuNow = catchUp();
    const tf = tb();
    const openNow = openRounds();
    for (const x of shownQs) {
      const r = roundOf(x);
      if (!byRound.has(r)) byRound.set(r, []);
      byRound.get(r).push(x);
    }
    const roundNums = [...new Set([...qs.map(roundOf), cur])].sort((a, b) => a - b);
    const railNums = roundNums.filter(
      (n) => byRound.has(n) || (n === cur && (tf.round === "all" || tf.round === String(n))),
    );
    const hidQ = qs.length - shownQs.length;
    const hidR = roundNums.filter(
      (n) => qs.some((x) => roundOf(x) === n) && !byRound.has(n),
    ).length;
    railFilter.hidden = !hidQ || simpleView();
    if (!railFilter.hidden) {
      const what = [
        tf.filter === "all" ? "" : `${FILTER_LABEL[tf.filter]} only`,
        tf.round === "all" ? "" : `round ${tf.round}`,
      ]
        .filter(Boolean)
        .join(", ");
      railFilterTxt.textContent = `Showing ${what} · ${hidR ? `${hidR} round${hidR === 1 ? "" : "s"}` : `${hidQ} question${hidQ === 1 ? "" : "s"}`} hidden · `;
    }
    sync(
      groups,
      railNums,
      (n) => n,
      (n) => {
        const g = E("section", "vf-round");
        const head = E("div", "vf-rhead");
        const toggle = btn("vf-rtoggle");
        const tLabel = E("span", "vf-rlabel");
        const check = E("span", "vf-rcheck");
        check.setAttribute("aria-hidden", "true");
        check.append(icon("check"));
        toggle.append(check, tLabel, icon("chevR", "vf-i vf-chev"));
        toggle.onclick = () => {
          const o = openRounds();
          o.has(n) ? o.delete(n) : o.add(n);
          setOpenRounds(o);
        };
        const curHead = E("div", "vf-rcur");
        const title2 = E("div", "vf-rtitle");
        const name = E("h2", "vf-rname");
        const meta = E("span", "vf-meta");
        title2.append(name, meta);
        const prog = E("div", "vf-rprog");
        prog.append(E("span"));
        const send = btn("vf-btn vf-btn-sm vf-send", "Send round to Claude");
        send.onclick = () => ctx.fn.roundAction(send);
        const readyNote = E("p", "vf-ready");
        curHead.append(title2, prog, send, readyNote);
        head.append(toggle, curHead);
        const ul = E("ul", "vf-qlist");
        ul.setAttribute("role", "list");
        if (ui.freshRound === n) ul._primed = true;
        const cu = catchUpEl();
        g.dataset.round = String(n);
        g.append(head, cu, ul);
        g._k = { toggle, tLabel, check, curHead, name, meta, prog, send, readyNote, ul, cu };
        return g;
      },
      (g, n) => {
        const k = g._k;
        const list = byRound.get(n) || [];
        const isCur = n === cur;
        const inRound = qs.filter((x) => roundOf(x) === n);
        const decided = inRound.filter((x) => Core.lockOf(x.id)).length;
        const all = inRound.length > 0 && decided === inRound.length;
        const expanded = isCur || tf.filter === "proto" || openNow.has(n);
        g.classList.toggle("vf-round-cur", isCur);
        k.cu._paint(cuNow?.n === n ? cuNow : null);
        k.toggle.hidden = isCur || tf.filter === "proto";
        k.curHead.hidden = !isCur;
        k.toggle.setAttribute("aria-expanded", String(expanded));
        const done = mod ? decided : inRound.filter(mineDone).length;
        const word = mod ? "decided" : "answered";
        k.tLabel.textContent =
          n > cur
            ? `Round ${n}, opens after round ${cur}`
            : `Round ${n}, ${done} of ${inRound.length} ${word}`;
        k.check.classList.toggle("vf-rcheck-none", !done);
        k.name.textContent = `Round ${n}`;
        k.meta.textContent =
          list.length < inRound.length
            ? `${list.length} of ${inRound.length} shown`
            : `${done} of ${inRound.length} ${word}`;
        k.prog.firstChild.style.transform = `scaleX(${inRound.length ? done / inRound.length : 0})`;
        k.prog.classList.toggle("vf-full", all);
        const ready = R.ready;
        const owner1 = me.isOwner;
        k.send.hidden = !mod || R.status !== "open" || !!S.ended || !inRound.length;
        k.send.textContent = sendLabel(owner1, ready);
        k.send.classList.toggle("vf-btn-primary", owner1 ? all || !!ready : !ready);
        k.send.classList.toggle("vf-btn-ghost", !k.send.classList.contains("vf-btn-primary"));
        k.send.title = owner1
          ? all
            ? "Every question is decided. Hand the round to Claude."
            : "Some questions are still open"
          : "Only the host sends a round to Claude. Mark it ready to tell them.";
        k.readyNote.hidden = !(isCur && ready && R.status === "open");
        k.readyNote.textContent = ready
          ? `${youOr(ready.cid, ready.by)} marked this round ready ${since(ready.ts)}.`
          : "";
        k.ul.hidden = !expanded;
        sync(
          k.ul,
          list,
          (x) => x.id,
          makeQ,
          (li, x) => {
            fillQ(li, x, mod);
            if (li.classList.contains("vf-in") && !li._delayed) {
              li.style.animationDelay = `${Math.min(list.indexOf(x), 6) * 40}ms`;
              li._delayed = true;
            }
          },
        );
      },
    );

    const nextN = cur + 1;
    const preparing = isSentStatus(R.status);
    nextBox.classList.toggle("vf-preparing", preparing);
    const sentAgo = R.sentAt ? since(R.sentAt) : "just now";
    nextTxt.hidden = preparing;
    nextTxt.textContent = `Round ${nextN}: Claude prepares it when the host sends this round`;
    railSteps.hidden = !preparing;
    if (preparing) fillStepper(railSteps, R);
    stepNote.hidden = !preparing;
    stepNote.textContent =
      R.status === "working"
        ? me.isOwner
          ? "If Claude stopped responding, reset the round from the Host view."
          : "The host can message Claude in the terminal."
        : `Sent ${sentAgo}.${me.isOwner ? " Claude may already be reading it; you can still cancel." : ""}`;
    cancelSend.hidden = !canCancelSend(R, me.isOwner);
    railEmpty.hidden = qs.length > 0;
    return { answered, shownQs, roundNums, reshare, preparing, nextN, url };
  }

  function renderMore(S, mod) {
    const { follow: msFollow, settings: msSettings, host: msHost } = menu.more;
    menuShow("ask", !askTop.hidden);
    menuShow("share", mod);
    menuShow("host", mod);
    menuShow("decisions", Core.me.isOwner);
    menuShow("health", Core.me.isOwner);
    if (ui.pop === ctx.dom.decPop) {
      ctx.fn.fillDecisions(ctx.dom.dpList, S.decisions, true);
      ctx.dom.dpEmpty.hidden = S.decisions.length > 0;
    }
    msFollow.hidden = Core.me.isOwner || !S.settings.follow;
    menu.help.settings.hidden = Core.me.isOwner;
    msFollow._l.textContent = Core.owner() ? `Follow ${disp(Core.owner().name)}` : "Follow host";
    msFollow._d.textContent = following() ? "On" : "Off";
    msFollow.setAttribute("aria-pressed", String(following()));
    msSettings._d.textContent = menu.help.settings._d.textContent = Core.me.isOwner
      ? "Session settings for everyone"
      : "Your name, theme and devices";
    const waitingQ = mod ? ctx.fn.queueItems(S).length : 0;
    msHost._d.textContent = waitingQ ? `${waitingQ} waiting in the queue` : "Run the session";
    tabBtns.more.setAttribute("aria-expanded", String(ui.pop === moreSheet));
  }

  Object.assign(ctx, {
    tabBtns,
    menu,
    menuShow,
    workingFor,
    renderHeaderAndRail,
    renderMore,
  });
  Object.assign(ctx.fn, { makeStepper, fillStepper, startGoalEdit });
  Object.assign(ctx.dom, {
    top,
    titles,
    people,
    shareBtn,
    follow,
    keysBtn,
    gear,
    askTop,
    themeBtn,
    bellBtn,
    bellBadge,
    body,
    rail,
    rounds,
    railFoot,
    cancelSend,
    propRow,
    myProp,
    proposeBtn,
    tabs,
    moreSheet,
    helpList,
  });
}
