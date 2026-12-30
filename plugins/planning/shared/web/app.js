import { initAnswersPane } from "./app/answers-pane.js";
import { initAskPanel } from "./app/ask-panel.js";
import { initAttachments } from "./app/attachments.js";
import { initCardsComposer } from "./app/cards-composer.js";
import { initChat } from "./app/chat.js";
import { initCompareView } from "./app/compare-view.js";
import { isSentStatus } from "./app/dom.js";
import { initEvents } from "./app/events.js";
import { initFeedback } from "./app/feedback.js";
import { initFocusView } from "./app/focus-view.js";
import { initFormatPicks } from "./app/format-picks.js";
import { initFormats } from "./app/formats.js";
import { initHeaderRail } from "./app/header-rail.js";
import { initHostView } from "./app/host-view.js";
import { createDomHelpers } from "./app/icons.js";
import { initInbox } from "./app/inbox.js";
import { initInboxReview } from "./app/inbox-review.js";
import { initLightbox } from "./app/lightbox.js";
import { initPeopleCard } from "./app/people-card.js";
import { initPersonView } from "./app/person-view.js";
import { initProposalsReports } from "./app/proposals-reports.js";
import { initRichText } from "./app/rich-text.js";
import { initSettingsPopups } from "./app/settings-popups.js";
import { initSpeech } from "./app/speech.js";
import { createState } from "./app/state.js";
import { initSurfaces } from "./app/surfaces.js";
import { initThreadDiscussion } from "./app/thread-discussion.js";
import { initTourEmpty } from "./app/tour-empty.js";
import { initTreeView } from "./app/tree-view.js";
import { initUploads } from "./app/uploads.js";

(() => {
  const Core = window.Core;
  const root = document.getElementById("app");
  const E = Core.el;
  const { OTHER } = QuestionShape;
  const CHAT_EMOJI = [
    "👍",
    "👎",
    "😂",
    "❤\ufe0f",
    "🎉",
    "😮",
    "😀",
    "😃",
    "😄",
    "😁",
    "😆",
    "😅",
    "🤣",
    "🙂",
    "🙃",
    "😉",
    "😊",
    "😇",
    "🥰",
    "😍",
    "🤩",
    "😘",
    "😋",
    "😛",
    "😜",
    "🤪",
    "🤗",
    "🤭",
    "🤫",
    "🤔",
    "🤐",
    "🤨",
    "😐",
    "😑",
    "😶",
    "😏",
    "😒",
    "🙄",
    "😬",
    "😌",
    "😔",
    "😪",
    "😴",
    "😷",
    "🤒",
    "🤯",
    "🥳",
    "😎",
    "🤓",
    "🧐",
    "😕",
    "😟",
    "🙁",
    "😯",
    "😲",
    "😳",
    "🥺",
    "😢",
    "😭",
    "😱",
    "😤",
    "😡",
    "👏",
    "🙌",
    "👀",
    "🙏",
    "💪",
    "👋",
    "🤝",
    "✅",
    "❌",
    "💯",
    "🔥",
    "✨",
    "⭐",
    "💡",
    "🚀",
    "🎯",
    "📌",
    "⚠\ufe0f",
  ];
  const QUICK_EMOJI = CHAT_EMOJI.slice(0, 6);
  const MODES = [
    ["system", "System"],
    ["light", "Light"],
    ["dark", "Dark"],
  ];

  const ctx = {
    Core,
    root,
    E,
    OTHER,
    CHAT_EMOJI,
    QUICK_EMOJI,
    MODES,
    dom: {},
    fn: {},
    slots: {},
    chrome: {},
  };
  Object.assign(ctx, createDomHelpers(E));
  createState(ctx);
  const { btn, ibtn, pref } = ctx;
  const myMode = () => {
    const m = pref("theme", "system");
    return m === "light" || m === "dark" ? m : "system";
  };
  function themeToggle(onPick) {
    const g = E("div", "rv-theme");
    g.setAttribute("role", "group");
    g.setAttribute("aria-label", "Theme");
    for (const [k, l] of MODES) {
      const b = btn(null, l);
      b.dataset.rvTheme = k;
      b.setAttribute("aria-pressed", String(myMode() === k));
      b.onclick = () => {
        ctx.fn.setTheme(k);
        onPick?.();
      };
      g.append(b);
    }
    return g;
  }
  const discBox = E("section", "rv-comment");
  discBox.setAttribute("aria-labelledby", "rv-comment-h");
  const discBoxH = E("h2", null, "Comment");
  discBoxH.id = "rv-comment-h";
  const discLabel = E("label", null, "Your comment for the session");
  discLabel.htmlFor = "rv-comment-text";
  const discTa = E("textarea", "vf-ta vf-disc-ta");
  discTa.rows = 2;
  discTa.maxLength = 2000;
  discTa.id = "rv-comment-text";
  discTa.dataset.rvNote = "comment";
  discTa.placeholder = "Say what should change, or ask a question";
  discBox.append(discBoxH, discLabel, discTa);
  Object.assign(ctx, { myMode, themeToggle });
  Object.assign(ctx.chrome, { discBox, discTa });

  initRichText(ctx);
  initFeedback(ctx);
  initSpeech(ctx);
  initLightbox(ctx);
  initUploads(ctx);
  initAttachments(ctx);
  initSurfaces(ctx);
  initHeaderRail(ctx);
  initTourEmpty(ctx);
  initProposalsReports(ctx);
  initSettingsPopups(ctx);
  initPeopleCard(ctx);
  initPersonView(ctx);
  initInbox(ctx);
  initInboxReview(ctx);
  initAskPanel(ctx);
  initChat(ctx);
  initThreadDiscussion(ctx);
  initCardsComposer(ctx);
  initFormats(ctx);
  initFormatPicks(ctx);
  initTreeView(ctx);
  initHostView(ctx);
  initFocusView(ctx);
  initAnswersPane(ctx);
  initCompareView(ctx);
  ctx.wireSlots();
  initEvents(ctx);

  const d = ctx.dom;
  d.newOwnerBtn.hidden = Core.ownerDevice() != null;
  d.scroll.append(
    d.orient,
    d.goalBack,
    d.qMeta,
    d.forBox,
    d.qText,
    d.qLite,
    d.qCtx,
    d.qOpen,
    d.refBox,
    d.qPicBox,
    d.reviewRow,
    d.qHist,
    d.onIt,
    d.devNote,
    d.fmtBox,
    d.advBar,
    d.cForm,
    d.passBox,
    d.ansPane,
    d.clSec,
    d.discSec,
  );
  d.focusV.append(d.scroll);
  d.center.append(d.banner, d.bar, d.toolbar, d.focusV, d.cmp, d.treeV, d.hostV, d.emptyV);
  d.body.append(d.skip, d.rail, d.center);
  d.keysBtn.before(d.introBtn);
  root.append(
    d.top,
    d.body,
    d.tabs,
    d.fab,
    d.chat,
    d.pcard,
    d.settingsPop,
    d.sharePop,
    d.keysPop,
    d.introPop,
    d.decPop,
    d.healthPop,
    d.editPop,
    d.personPop,
    ctx.PP.pop,
    d.tiePop,
    d.proposePop,
    d.reportPop,
    d.myRepPop,
    d.citePop,
    d.msgMenu,
    d.askPanel,
    d.devicePop,
    d.pairPop,
    d.bellPop,
    d.moreSheet,
    ctx.mentionBox,
    ctx.reader,
    ctx.lb,
    ctx.toast,
    ctx.srLive,
    d.tour,
  );
  for (const [pop, name, ph] of [
    [d.settingsPop, "Session settings"],
    [d.sharePop, "Invite people"],
    [d.keysPop, "Help"],
    [d.introPop, "Why you're here"],
    [d.decPop, "Decisions"],
    [d.healthPop, "Host Health", "sheet"],
    [d.citePop, "Cite a result"],
    [d.tiePop, "Tied on votes"],
    [d.devicePop, "Use on another device"],
    [d.pairPop, "Sign in on another device"],
    [d.editPop, "Edit this answer"],
    [d.proposePop, "Propose a question", "sheet"],
    [d.reportPop, "Report a problem", "sheet"],
    [d.myRepPop, "Your reports", "sheet"],
  ]) {
    pop.dataset.kind = "pop";
    pop.dataset.phone = ph || "pop";
    pop.prepend(ibtn("vf-tbtn vf-icon-btn vf-popx", "x", `Close ${name}`));
  }

  function render() {
    ctx.restoreUnsent();
    ctx.Kit.swap();
    const { ui } = ctx;
    const S = Core.state;
    const me = Core.me;
    const s = S.settings;
    const mod = Core.canModerate();
    const qs = S.questions;
    const owner = Core.owner();
    const here = S.presence;
    const hereN = here.length + (here.some((p) => ctx.isMe(p.cid)) ? 0 : 1);
    const hereTxt = hereN === 1 ? "only you here" : `${hereN} here`;
    ctx.migratePrefs();
    d.follow.setAttribute("aria-pressed", String(ctx.following()));
    if (
      ctx.following() &&
      owner &&
      !ctx.isMe(owner.cid) &&
      owner.q &&
      owner.q !== ui.cur &&
      S.questions.some((q) => q.id === owner.q)
    ) {
      ctx.fn.select(owner.q);
      return;
    }
    const R = ctx.curRound();
    const cur = R.current;
    if (!S.questions.some((q) => q.id === ui.cur) && qs.length) {
      const inCur = S.questions.filter((q) => ctx.roundOf(q) === cur);
      const back = ctx.qById(ui.restoreCur);
      ui.restoreCur = "";
      ctx.fn.select(
        (back || inCur.find((q) => ctx.isOpenForMe(q.id)) || inCur[0] || S.questions[0]).id,
      );
      return;
    }
    ctx.fn.applyTheme();
    ctx.fn.paintTheme();

    if (Core.live) {
      const flash = me.isOwner || ctx.fn.popsUp("round") ? ctx.flashNow : () => {};
      const inNow = !!S.me && !S.youWaiting;
      if (ui.round == null || !ui.roundIn) {
        ui.round = cur;
        ui.rstat = R.status;
        if (inNow && !ui.roundIn && Core.renamedFrom) ctx.flashNow(ctx.renamedLine().trim());
        ui.roundIn = inNow;
      } else if (cur > ui.round) {
        ui.round = cur;
        ui.rstat = R.status;
        ui.freshRound = cur;
        ui.cmpRound = null;
        const first = S.questions.find((q) => ctx.roundOf(q) === cur);
        flash(
          `Round ${cur} is here.`,
          first && first.id !== ui.cur
            ? { label: `Go to round ${cur}`, run: () => ctx.fn.focusQuestion(first.id) }
            : null,
        );
      } else if (R.status !== ui.rstat) {
        const was = ui.rstat;
        ui.rstat = R.status;
        if (R.status === "sent" || R.status === "preparing")
          flash(
            `Round ${cur} went to Claude. It is read-only now; waiting for Claude to pick it up.`,
          );
        else if (R.status === "working") flash(`Claude is working on round ${cur + 1}.`);
        else if (was === "working" && R.status === "open")
          flash(`The host reset round ${cur}. It is open again.`);
        else if (isSentStatus(was) && R.status === "open")
          flash(`Sending round ${cur} was cancelled. It is open again.`);
      }
    }
    ctx.fn.notices(S);
    if (!d.pairPop.hidden) ctx.fn.fillPairList();
    ctx.pumpUploads();
    ctx.prunePics();
    const heardQ = ui.cur;
    const others0 = Core.answersFor(heardQ).filter((a) => !ctx.isMe(a.cid)).length;
    if (ui.heard.q === heardQ && others0 > ui.heard.n)
      ctx.announce(
        `${others0 - ui.heard.n} new answer${others0 - ui.heard.n > 1 ? "s" : ""} on ${heardQ}`,
      );
    ui.heard = { q: heardQ, n: others0 };

    const { answered, shownQs, roundNums, reshare, preparing, nextN, url } =
      ctx.renderHeaderAndRail(S, { me, s, mod, qs, owner, here, R, cur });
    if (ui.pcard) ctx.fn.fillPcard();
    ctx.renderSettingsPopups(S, s, url, reshare);
    if (ctx.fn.renderBanner(S, reshare)) return;
    ctx.fn.renderProposals(S, { me, mod, owner, cur, preparing, nextN });

    ctx.fn.renderToolbar(mod, shownQs, roundNums, cur);
    const q = S.questions.find((x) => x.id === ui.cur);
    if (!qs.length) ctx.renderEmpty(S);
    ctx.renderOrient(S, q, cur);
    ctx.fn.renderFocusQuestion(S, q, { mod, here, hereTxt, gone: S.removed || [] });
    ctx.fn.renderCompare(shownQs);
    if (ui.mode === "tree") ctx.fn.renderTree(S, mod, cur);
    if (ui.mode === "host" && mod) ctx.fn.renderHost(S);
    if (ui.pop === d.askPanel) ctx.fn.renderAskPanel(S);
    if (ui.pop === d.citePop && !d.citeList.children.length) ctx.fn.closePop();

    ctx.fn.renderChat(S, me, s, here, S.title || "Interview");
    const { tabBtns } = ctx;
    const left = S.questions.length - answered;
    tabBtns.questions.setAttribute(
      "aria-label",
      left ? `Questions, ${left} not answered yet` : "Questions",
    );
    const reviews = S.questions.filter((x) => x.needsReview).length;
    tabBtns.tree._badge.textContent = reviews ? String(reviews) : "";
    if (!mod && ui.tab === "host") ctx.fn.setTab("answer");
    d.tabs.style.setProperty("--tabs-n", "5");
    ctx.fn.renderBell(S, mod);
    ctx.renderMore(S, mod);
    ctx.fn.renderMyReps(S);

    for (const a of root.querySelectorAll(".core-avatar[data-who]")) {
      const c = Core.colorFor(a.dataset.who);
      if (a.style.getPropertyValue("--av") !== c) a.style.setProperty("--av", c);
      Core.paintAvatar(a);
    }
    ctx.tourMove();
    requestAnimationFrame(() => {
      ctx.measureAll();
      if (ctx.toast.classList.contains("vf-on")) ctx.placeToast();
      ctx.tourMove();
    });
  }
  ctx.fn.render = render;

  ctx.fn.applyTheme();
  ctx.fn.setTab("answer");
  ctx.fn.setMode("focus");
  ctx.Kit.boot();
  ctx.Kit.swap();
  Core.subscribe(() => render());
})();
