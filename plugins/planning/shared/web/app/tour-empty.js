import { AV, plural, smooth } from "./dom.js";

export function initTourEmpty(ctx) {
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
    pref,
    setPrefs,
    closedToMe,
    avStack,
    names,
    disp,
    isMe,
    qById,
    catchUpEl,
    flash,
    fail,
    announce,
    copyOut,
    paintSlot,
  } = ctx;

  const GOAL_HIDDEN = "vf-goal-hidden";
  const goalHidden = () => {
    try {
      return sessionStorage.getItem(GOAL_HIDDEN);
    } catch {
      return ui.goalHidden;
    }
  };
  const WELCOME_SEEN = () => "vf-welcome-seen:" + (Core.me.cid || "anon");
  const INTRO_SEEN = () => "vf-intro-seen:" + (Core.me.cid || "anon");
  const welcomeDone = () => {
    store.put(WELCOME_SEEN(), true);
    ui.welcomeAgain = false;
    ui.orientHidden = true;
  };
  const introOpen = () => !!ui.introOpen;
  const renamedLine = () =>
    Core.renamedFrom && Core.me.name
      ? `You joined as ${Core.me.name}: the name ${Core.renamedFrom} was taken. `
      : "";

  const orient = E("section", "vf-orient");
  orient.setAttribute("aria-labelledby", "vf-orient-h");
  const orH = E("h2", "vf-orient-h");
  orH.id = "vf-orient-h";
  const orGoal = E("p", "vf-orient-goal");
  const orAsk = E("p", "vf-orient-ask");
  const orRow = E("div", "vf-orient-row");
  const orStart = btn("vf-btn vf-btn-primary vf-orient-start");
  const orTour = btn("vf-btn vf-btn-ghost vf-orient-tour", "Show me around");
  const orWhyBtn = btn("vf-btn vf-btn-ghost vf-orient-whybtn", "Why you're here");
  orWhyBtn.setAttribute("aria-expanded", "false");
  const orWhy = E("div", "vf-orient-why");
  orWhy.id = "vf-orient-why";
  orWhyBtn.setAttribute("aria-controls", orWhy.id);
  const orIntro = E("p", "vf-orient-intro");
  const orHow = E("p", "vf-orient-how");
  orWhy.append(orIntro, orHow);
  orRow.append(orStart, orWhyBtn, orTour);
  const orLead = E("p", "vf-orient-lead", "You're in. Answer this round's questions.");
  const orHide = btn("vf-btn vf-btn-ghost vf-btn-sm vf-orient-x", "Skip");
  orHide.setAttribute("aria-label", "Skip the welcome and the tour");
  const orCatch = catchUpEl(() => {
    ui.orientHidden = true;
  });
  orient.append(orHide, orLead, orH, orGoal, orAsk, orCatch, orRow, orWhy);

  const goalBack = E("div", "vf-goalback");
  const goalBackTxt = E("span", "vf-goalback-t");
  const goalBackX = ibtn("vf-tbtn vf-tbtn-quiet vf-goalback-x", "x", "Hide the goal");
  goalBack.append(goalBackTxt, goalBackX);
  goalBackX.onclick = () => {
    ui.goalHidden = Core.state.goal;
    try {
      sessionStorage.setItem(GOAL_HIDDEN, Core.state.goal);
    } catch {}
    ctx.fn.render();
    ctx.dom.qText.focus({ preventScroll: true });
  };
  orWhyBtn.onclick = () => {
    ui.introOpen = !introOpen();
    ctx.fn.render();
  };
  orHide.onclick = () => {
    welcomeDone();
    if (!pref("tour", "")) setPrefs({ tour: "skipped" });
    ctx.fn.render();
    ctx.dom.qText.focus({ preventScroll: true });
  };
  orTour.onclick = () => startTour(orTour);
  orStart.onclick = () => {
    const id = orStart._q;
    welcomeDone();
    if (id) ctx.fn.focusQuestion(id);
    else ctx.fn.render();
    requestAnimationFrame(() => {
      const q = qById(ui.cur);
      const sel = {
        choice: ".vf-optchoose:not(:disabled)",
        confirm: ".vf-pickbtn:not(:disabled)",
        multi: ".vf-check-box:not(:disabled)",
        scale: ".vf-scale-btn[tabindex='0']",
        rank: "button:not(:disabled)",
      }[q?.format];
      const { fmtBox, ta, qText } = ctx.dom;
      const first = (sel && fmtBox.querySelector(sel)) || (ta.disabled ? qText : ta);
      first.scrollIntoView({ block: "center", behavior: smooth() });
      first.focus({ preventScroll: true });
    });
  };

  const emptyV = E("div", "vf-emptyv");
  const ev = E("div", "vf-ev");
  const evTitle = E("h1", "vf-ev-title");
  const evNote = E("p", "vf-ev-note");
  const evGoal = E("form", "vf-ev-goal");
  const evGoalIn = E("input", "vf-input");
  evGoalIn.maxLength = 200;
  evGoalIn.id = "vf-ev-goal";
  evGoalIn.placeholder = "Settle the co-op loot rules for the first playable";
  const evGoalLbl = E("label", "vf-asklabel", "What should this session settle?");
  evGoalLbl.htmlFor = evGoalIn.id;
  const evGoalSave = E("button", "vf-btn vf-btn-primary", "Save goal");
  evGoalSave.type = "submit";
  const evGoalRow = E("div", "vf-ev-row");
  evGoalRow.append(evGoalIn, evGoalSave);
  evGoal.append(evGoalLbl, evGoalRow);
  const evGoalNow = E("p", "vf-ev-goalnow");
  const evShare = E("div", "vf-ev-share");
  const evShareIn = E("input", "vf-input vf-share-url");
  evShareIn.readOnly = true;
  evShareIn.id = "vf-ev-share";
  const evShareLbl = E("label", "vf-asklabel", "Invite people with this link");
  evShareLbl.htmlFor = evShareIn.id;
  const evCopy = btn("vf-btn vf-btn-primary", "Copy link");
  const evShareRow = E("div", "vf-ev-row");
  evShareRow.append(evShareIn, evCopy);
  evShare.append(evShareLbl, evShareRow);
  const evHere = E("div", "vf-ev-here");
  const evHereAv = E("span", "vf-avrow");
  const evHereTxt = E("span");
  evHere.append(evHereAv, evHereTxt);
  const evNext = E("p", "vf-ev-next");
  const evPropose = lbtn("vf-btn vf-btn-ghost", "plus", "Propose a question");
  evPropose.setAttribute("aria-haspopup", "dialog");
  const evIntro = E("section", "vf-ev-intro");
  evIntro.hidden = true;
  const evIntroT = E("p", "vf-intropop-t");
  evIntro.append(E("h2", "vf-pop-sub", "Why you're here"), evIntroT);
  ev.append(evTitle, evIntro, evNote, evGoalNow, evGoal, evShare, evHere, evNext, evPropose);
  emptyV.append(ev);

  evGoal.onsubmit = (e) => {
    e.preventDefault();
    const v = evGoalIn.value.trim();
    if (!v) return evGoalIn.focus();
    evGoalSave.disabled = true;
    Core.setGoal(v)
      .then(() => {
        evGoalIn.value = "";
        ui.evGoalEdit = false;
        flash("Goal saved. Everyone sees it under the title.");
      })
      .catch(fail)
      .finally(() => {
        evGoalSave.disabled = false;
      });
  };
  evCopy.onclick = async () => {
    store.put("vf-share-ack", evShareIn.value);
    await copyOut(
      evShareIn.value,
      "Link copied. Send it to the people you want to ask.",
      "Invite link",
      evCopy,
      evShareIn,
    );
    ctx.fn.render();
  };
  evPropose.onclick = () => ctx.fn.openPropose();

  function renderEmpty(S) {
    const owner = Core.me.isOwner;
    const mod = Core.canModerate();
    const goal = S.goal || "";
    const here = S.presence.filter((p) => !isMe(p.cid));
    emptyV.dataset.who = owner ? "host" : "guest";
    evTitle.textContent = owner
      ? goal
        ? "Invite people, then open round 1"
        : "Start with a goal"
      : "Waiting for the host to start the first round";
    evNote.textContent = owner
      ? goal
        ? "Your goal is set. Share the link; round 1 opens when Claude publishes its first questions."
        : "One line on what this session should settle. Everyone sees it under the title, and Claude reads it with every round."
      : "Questions show here as soon as round 1 opens. Nothing to do until then, unless you have a question to propose.";
    evGoal.hidden = !owner || (!!goal && !ui.evGoalEdit);
    evGoalNow.hidden = !goal;
    evGoalNow.textContent = goal ? `Goal: ${goal}` : "";
    evShare.hidden = !mod;
    const url = Core.guestLink();
    if (evShareIn.value !== url) evShareIn.value = url;
    avStack(evHereAv, here, 6, AV.m, true);
    evHereTxt.textContent = here.length
      ? `${names(here)} ${here.length > 1 ? "are" : "is"} here`
      : owner
        ? "Nobody else here yet"
        : "";
    evHere.hidden = !here.length && !owner;
    evNext.hidden = owner;
    evNext.textContent = Core.owner()
      ? `${disp(Core.owner().name)} is here and setting up.`
      : "The host is not here right now.";
    evPropose.hidden = closedToMe();
    if (ctx.slots.propSlot) paintSlot(ctx.slots.propSlot);
    evIntro.hidden = !S.youWaiting || !S.intro;
    if (S.youWaiting) {
      evTitle.textContent = S.title || "Interview";
      evIntroT.textContent = S.intro || "";
      evNote.textContent = `${renamedLine()}Waiting for the host to let you in. This page opens by itself; keep it open.`;
      evNext.hidden = evPropose.hidden = evHere.hidden = evShare.hidden = evGoalNow.hidden = true;
    }
  }

  const tour = E("div", "vf-tour");
  tour.hidden = true;
  const tourRing = E("div", "vf-tour-ring");
  tourRing.setAttribute("aria-hidden", "true");
  const tourCard = E("div", "vf-tour-card");
  tourCard.setAttribute("role", "dialog");
  tourCard.setAttribute("aria-modal", "true");
  tourCard.setAttribute("aria-labelledby", "vf-tour-h");
  tourCard.setAttribute("aria-describedby", "vf-tour-t");
  const tourN = E("p", "vf-tour-n");
  const tourH = E("h2", "vf-tour-h");
  const tourT = E("p", "vf-tour-t");
  tourH.id = "vf-tour-h";
  tourT.id = "vf-tour-t";
  const tourRow = E("div", "vf-crow vf-tour-row");
  const tourSkip = btn("vf-btn vf-btn-ghost vf-btn-sm", "Skip tour");
  const tourBack = btn("vf-btn vf-btn-ghost vf-btn-sm", "Back");
  const tourNext = btn("vf-btn vf-btn-primary vf-btn-sm");
  tourRow.append(tourSkip, E("span", "vf-spacer"), tourBack, tourNext);
  tourCard.append(tourN, tourH, tourT, tourRow);
  tour.append(tourRing, tourCard);
  const shown = (el) =>
    !!el && el.isConnected && !el.closest("[hidden]") && el.getClientRects().length > 0;
  const TOUR = [
    {
      h: "The questions",
      t: "Every question in this round is listed here. A tick marks each one you answered.",
      at: () => (phone.matches ? ctx.tabBtns.questions : ctx.dom.rail),
    },
    {
      h: "Answer here",
      t: "Read the question, then pick an option. Where a question has no options, type your answer instead.",
      who: "guest",
      at: () => (ctx.dom.fmtBox.hidden ? ctx.dom.qText : ctx.dom.fmtBox),
    },
    {
      h: "Your answer box",
      t: "Type your answer, or a comment on your pick, right under the question, then send it. You can change it until the host locks the question.",
      at: () => ctx.dom.cForm,
    },
    {
      h: "Attach a file",
      t: "Add a picture or a file to your answer. The host accepts it before anyone sees it.",
      who: "guest",
      at: () => ctx.dom.attachBtn,
    },
    {
      h: "Everyone's answers",
      t: "Once you have answered, other people's answers show here, and you can vote for the ones you agree with.",
      who: "guest",
      at: () => ctx.dom.ansPane,
    },
    {
      h: "Discussion",
      t: "Talk a question through with the others here. Type @Claude in a comment to send it to Claude.",
      who: "guest",
      at: () => ctx.dom.discToggle,
    },
    {
      h: "Ask Claude",
      t: "Ask Claude about a question or the whole session. @Claude in chat or a Discussion asks too.",
      at: () => ctx.dom.askTop,
    },
    {
      h: "Chat with people",
      t: "The chat is for talking with the others here, and does not count as an answer. Start a message with @Claude to ask Claude.",
      who: "guest",
      at: () => ctx.dom.fab,
    },
    {
      h: "Your Inbox",
      t: "Claude's answers to your requests, mentions and replies wait here, with what needs you first.",
      who: "guest",
      at: () => ctx.dom.bellBtn,
    },
    {
      h: "Share the link",
      get t() {
        return `Invite people with the guest link. ${ctx.fn.linkKeeps() ? "It stays the same when the tunnel restarts." : "It can change after the tunnel restarts."}`;
      },
      who: "host",
      at: () => ctx.dom.shareBtn,
    },
    {
      h: "Needs you",
      t: "The Inbox lists what waits on you: requests to Claude to Run, and joins, files and merges to Approve.",
      who: "host",
      at: () => ctx.dom.bellBtn,
    },
    {
      h: "Send the round",
      t: "When the round is answered, send it to Claude. It writes the next round from the answers.",
      who: "host",
      at: () => ctx.dom.rounds.querySelector(".vf-round-cur .vf-send"),
    },
    {
      h: "Help is here",
      t: "Open Help to take this tour again or see the keyboard shortcuts.",
      at: () => (phone.matches ? ctx.tabBtns.more : ctx.dom.keysBtn),
    },
  ];
  const TT = { i: 0, from: null, steps: [] };
  const tourInert = (v) => {
    for (const el of [ctx.dom.top, ctx.dom.body, ctx.dom.tabs, ctx.dom.fab, ctx.dom.chat])
      el.inert = v;
  };
  function startTour(from) {
    ctx.fn.closePop();
    ctx.fn.hideCard?.();
    if (ui.chatOpen) ctx.fn.setChat(false);
    ctx.fn.showMode("focus");
    TT.from = from || null;
    const who = Core.me.isOwner ? "host" : "guest";
    TT.steps = TOUR.filter((s) => (!s.who || s.who === who) && shown(s.at()));
    if (!TT.steps.length) return;
    TT.i = 0;
    tour.hidden = false;
    root.dataset.tour = "";
    tourInert(true);
    paintTour();
  }
  function endTour(how) {
    if (tour.hidden) return;
    tour.hidden = true;
    delete root.dataset.tour;
    tourInert(false);
    ctx.fn.syncModal();
    setPrefs({ tour: how });
    const back = TT.from && shown(TT.from) ? TT.from : ctx.dom.qText;
    back.focus({ preventScroll: true });
    announce(
      how === "done"
        ? "Tour finished. Help has it again any time."
        : "Tour skipped. Help has it any time.",
    );
    ctx.fn.render();
  }
  function paintTour() {
    const s = TT.steps[TT.i];
    const el = s.at();
    const last = TT.i === TT.steps.length - 1;
    tourN.textContent = `${TT.i + 1} of ${TT.steps.length}`;
    tourH.textContent = s.h;
    tourT.textContent = s.t;
    tourBack.hidden = TT.i === 0;
    tourNext.textContent = last ? "Done" : "Next";
    placeTour(el);
    tourNext.focus({ preventScroll: true });
  }
  function placeTour(el = TT.steps[TT.i]?.at()) {
    if (!shown(el)) return;
    el.scrollIntoView({ block: "nearest", behavior: "auto" });
    const R = root.getBoundingClientRect();
    const r = el.getBoundingClientRect();
    const box = {
      l: Math.max(R.left + 4, r.left - 4),
      t: Math.max(R.top + 4, r.top - 4),
      r: Math.min(R.right - 4, r.right + 4),
      b: Math.min(R.bottom - 4, r.bottom + 4),
    };
    Object.assign(tourRing.style, {
      translate: `${box.l - R.left}px ${box.t - R.top}px`,
      inlineSize: box.r - box.l + "px",
      blockSize: box.b - box.t + "px",
    });
    const cs = tourCard.style;
    cs.insetBlockStart = cs.insetBlockEnd = cs.insetInlineStart = "";
    const w = Math.min(360, R.width - 24);
    const h = tourCard.offsetHeight || 180;
    cs.inlineSize = w + "px";
    cs.insetInlineStart =
      Math.min(Math.max(12, (box.l + box.r) / 2 - R.left - w / 2), R.width - w - 12) + "px";
    if (box.b + 12 + h <= R.bottom - 12) cs.insetBlockStart = box.b - R.top + 12 + "px";
    else if (box.t - 12 - h >= R.top + 12) cs.insetBlockStart = box.t - R.top - 12 - h + "px";
    else cs.insetBlockEnd = "12px";
  }
  tourNext.onclick = () => {
    if (TT.i >= TT.steps.length - 1) return endTour("done");
    TT.i++;
    paintTour();
  };
  tourBack.onclick = () => {
    if (TT.i > 0) {
      TT.i--;
      paintTour();
    }
  };
  tourSkip.onclick = () => endTour("skipped");
  on(tourCard, "keydown", (e) => {
    if (e.key === "Escape") {
      e.preventDefault();
      e.stopPropagation();
      endTour("skipped");
      return;
    }
    if (e.key === "Tab") {
      e.stopPropagation();
      ctx.fn.trapTab(e, tourCard);
    }
  });
  on(tour, "pointerdown", (e) => {
    if (!tourCard.contains(e.target)) e.preventDefault();
  });
  const tourMove = () => {
    if (!tour.hidden) placeTour();
  };
  on(window, "resize", tourMove);

  function renderOrient(S, q, cur) {
    const me = Core.me;
    const beenHere = () =>
      !!store.get(WELCOME_SEEN(), false) ||
      S.questions.some((x) => ["answered", "took"].includes(ctx.myState(x.id)));
    orient.hidden =
      !q ||
      me.isOwner ||
      !S.me ||
      !!S.ended ||
      !!S.youRemoved ||
      !!ui.orientHidden ||
      (!ui.welcomeAgain && beenHere());
    ctx.dom.introBtn.hidden = !S.intro && !me.isOwner;
    ctx.menuShow("intro", !ctx.dom.introBtn.hidden);
    if (ui.returning == null && S.me) ui.returning = beenHere();
    goalBack.hidden =
      !q ||
      me.isOwner ||
      !!S.youWaiting ||
      !!S.youRemoved ||
      !S.goal ||
      !ui.returning ||
      !orient.hidden ||
      !!S.ended ||
      goalHidden() === S.goal;
    if (!goalBack.hidden) goalBackTxt.textContent = `Goal: ${S.goal}`;
    if (orient.hidden) return;
    const inCur = S.questions.filter((x) => ctx.roundOf(x) === cur);
    const target = inCur.find((x) => ctx.isOpenForMe(x.id)) || inCur[0] || S.questions[0];
    const nQ = inCur.filter(
      (x) => ctx.myState(x.id) === "open" && !Core.lockOf(x.id) && !ctx.readOnly(x),
    ).length;
    const hostName = disp(ctx.nameOf(S.ownerPid, "The host"));
    orH.textContent = me.name ? `Welcome, ${me.name}` : "Welcome";
    orGoal.textContent = S.goal ? `Goal: ${S.goal}` : "";
    orGoal.hidden = !S.goal;
    const how =
      "On each one, pick an option, or type your answer in the box under the question. Chat is for people; start a message with @Claude to ask Claude.";
    orAsk.textContent = `${nQ ? `${hostName} asks you to answer ${plural(nQ, "question")}.` : `${hostName} has no questions waiting for you right now.`}${phone.matches ? "" : " " + how}`;
    const tRound = target ? ctx.roundOf(target) : cur;
    const tPos = Math.max(
      1,
      S.questions.filter((x) => ctx.roundOf(x) === tRound).indexOf(target) + 1,
    );
    orStart.textContent =
      tRound > 1 ? `Start here: round ${tRound}, question ${tPos}` : `Start here: question ${tPos}`;
    orStart._q = target?.id;
    orStart.hidden = !nQ;
    orCatch._paint(ctx.catchUp());
    if (ui.introOpen == null) {
      ui.introOpen = !phone.matches && !store.get(INTRO_SEEN(), false);
      store.put(INTRO_SEEN(), true);
    }
    const hasWhy = !!S.intro || phone.matches;
    orIntro.textContent = S.intro;
    orIntro.hidden = !S.intro;
    orHow.textContent = how;
    orHow.hidden = !phone.matches;
    orWhyBtn.hidden = !hasWhy;
    orWhyBtn.textContent = S.intro ? "Why you're here" : "How it works";
    orWhyBtn.setAttribute("aria-expanded", String(introOpen()));
    orWhy.hidden = !hasWhy || !introOpen();
    orient.classList.toggle("vf-orient-open", !orWhy.hidden);
    orTour.hidden = !!pref("tour", "") || (phone.matches && !introOpen());
    if (phone.matches && !orTour.hidden) orWhy.append(orTour);
    else if (orTour.parentNode !== orRow) orRow.append(orTour);
    if (phone.matches) {
      if (orHide.parentNode !== orRow) orRow.append(orHide);
    } else if (orHide.parentNode !== orient) orient.prepend(orHide);
  }

  Object.assign(ctx, {
    WELCOME_SEEN,
    renamedLine,
    renderEmpty,
    renderOrient,
    tourMove,
  });
  Object.assign(ctx.dom, {
    orient,
    orStart,
    goalBack,
    emptyV,
    tour,
  });
  Object.assign(ctx.fn, { startTour });
}
