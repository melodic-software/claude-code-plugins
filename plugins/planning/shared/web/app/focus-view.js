import { FILTERS, PURPOSE, sync } from "./dom.js";
import { icon } from "./icons.js";

export function initFocusView(ctx) {
  const {
    Core,
    E,
    root,
    ui,
    phone,
    btn,
    ibtn,
    lbtn,
    dots,
    Kit,
    selWrap,
    pref,
    setPrefs,
    tb,
    setTb,
    openRounds,
    setOpenRounds,
    simpleView,
    st,
    curRound,
    roundOf,
    qById,
    myRec,
    myState,
    closedToMe,
    readOnly,
    isMe,
    otherAnswer,
    askedOfMe,
    openSugs,
    claudeHidden,
    disp,
    nameOf,
    youOr,
    names,
    avStack,
    clampBox,
    fillClamp,
    makeUpRow,
    fillUpRow,
    picWaits,
    paintSlot,
    flash,
    fail,
  } = ctx;

  const center = E("section", "vf-center");
  const banner = E("div", "vf-banner");
  banner.setAttribute("role", "status");
  banner.hidden = true;
  const bannerTxt = E("span", "vf-banner-txt");
  const bannerAct = btn("vf-btn vf-btn-ghost vf-btn-sm");
  banner.append(icon("alert"), bannerTxt, bannerAct);

  const bar = E("div", "vf-bar");
  const seg = E("div", "vf-seg");
  seg.setAttribute("role", "group");
  seg.setAttribute("aria-label", "View");
  const segBtns = {};
  for (const [k, label] of [
    ["focus", "Focus"],
    ["compare", "Compare"],
    ["tree", "Tree"],
    ["host", "Host"],
  ]) {
    const b = btn("vf-seg-btn", label);
    b.onclick = () => ctx.fn.setMode(k);
    seg.append(b);
    segBtns[k] = b;
  }
  const toolbar = E("div", "vf-toolbar");
  toolbar.setAttribute("role", "toolbar");
  toolbar.setAttribute("aria-label", "Sort and filter questions");
  const sortSel = selWrap("Sort", [
    ["new", "Newest"],
    ["votes", "Most votes"],
    ["unanswered", "Unanswered first"],
  ]);
  sortSel.s.onchange = () => setTb({ sort: sortSel.s.value });
  const chips = E("div", "vf-chips");
  chips.setAttribute("role", "group");
  chips.setAttribute("aria-label", "Show questions");
  const chipBtns = {};
  for (const [k, label] of FILTERS) {
    const b = btn("vf-fchip", label);
    chips.append(b);
    chipBtns[k] = b;
    b.onclick = () => setTb(k === "proto" ? { filter: k, round: "all" } : { filter: k });
  }
  const roundSel = selWrap("Round", [["all", "All rounds"]]);
  roundSel.s.onchange = () => {
    setTb({ round: roundSel.s.value });
    ctx.dom.board.scrollLeft = 0;
  };
  const expandBtn = btn("vf-btn vf-btn-ghost vf-btn-sm vf-expand");
  expandBtn.onclick = () => {
    const nums = [...new Set([...Core.state.questions.map(roundOf), curRound().current])];
    if (expandBtn._open) {
      ui.treeClosed = new Set(nums);
      setOpenRounds([]);
    } else {
      ui.treeClosed.clear();
      setOpenRounds(nums);
    }
    ctx.fn.render();
  };
  toolbar.append(sortSel.w, chips, roundSel.w, expandBtn);

  const barInfo = E("span", "vf-meta");
  const barNav = E("div", "vf-barnav");
  const prevQ = ibtn("vf-tbtn vf-icon-btn", "chevL", "Previous question");
  const nextQ = ibtn("vf-tbtn vf-icon-btn", "chevR", "Next question");
  prevQ.onclick = () => ctx.fn.step(-1);
  nextQ.onclick = () => ctx.fn.step(1);
  barNav.append(prevQ, nextQ);
  const viewOpts = btn("vf-btn vf-btn-ghost vf-btn-sm vf-viewopts");
  viewOpts.setAttribute("aria-expanded", "false");
  viewOpts.onclick = () => {
    const full = pref("toolbar", "simple") !== "full";
    setPrefs({ toolbar: full ? "full" : "simple" });
    if (!full) ctx.fn.setMode("focus");
    ctx.fn.render();
  };
  bar.append(seg, viewOpts, barInfo, barNav);

  const focusV = E("div", "vf-focus");
  const scroll = E("div", "vf-scroll");
  const qMeta = E("div", "vf-qmeta");
  const qPos = E("span");
  const qFrom = E("span", "vf-qfrom");
  const qSug = E("span", "vf-chip vf-chip-brass");
  const qDeps = E("span", "vf-chip vf-chip-quiet");
  const qHost = E("span", "vf-chip vf-chip-quiet");
  const qPurpose = E("span", "vf-chip vf-chip-quiet vf-purpose");
  const purposeSel = selWrap(
    "Purpose",
    Object.entries(PURPOSE).map(([k, [l]]) => [k, l]),
  );
  purposeSel.w.classList.add("vf-purposesel");
  purposeSel.s.onchange = () =>
    Core.setPurpose(ui.cur, purposeSel.s.value)
      .then(() =>
        flash(`${qById(ui.cur)?.id} is now a ${PURPOSE[purposeSel.s.value][0]} question.`),
      )
      .catch((e) => {
        fail(e);
        ctx.fn.render();
      });
  const qFor = E("span", "vf-chip vf-chip-brass vf-forchip");
  const forBtn = btn("vf-btn vf-btn-ghost vf-btn-sm vf-forbtn");
  forBtn.setAttribute("aria-expanded", "false");
  const forBox = E("fieldset", "vf-forbox");
  forBox.hidden = true;
  forBox.id = "vf-forbox";
  forBtn.setAttribute("aria-controls", forBox.id);
  const forLegend = E("legend", null, "Who must answer (no one ticked asks everyone)");
  const forList = E("div", "vf-forlist");
  forBox.append(forLegend, forList);
  forBtn.onclick = () => {
    ui.forOpen = ui.forOpen === ui.cur ? "" : ui.cur;
    ctx.fn.render();
  };
  const qTools = E("span", "vf-qgroup");
  qTools.append(qPurpose, purposeSel.w, qFor, forBtn);
  const qNav = E("span", "vf-qnav");
  const qPrev = ibtn("vf-tbtn vf-icon-btn vf-qnav-btn", "chevL", "Previous question");
  const qNext = ibtn("vf-tbtn vf-icon-btn vf-qnav-btn", "chevR", "Next question");
  qPrev.onclick = () => ctx.fn.step(-1);
  qNext.onclick = () => ctx.fn.step(1);
  qNav.append(qPrev, qNext);
  const qOnIt = E("span", "vf-qonit");
  const qOnItAv = E("span", "vf-avrow");
  qOnIt.setAttribute("role", "img");
  qOnIt.append(qOnItAv);
  qMeta.append(qPos, qTools, qFrom, qDeps, qSug, qHost, qOnIt, ctx.readBtn, qNav);

  const qText = E("h1", "vf-qtext");
  qText.tabIndex = -1;
  const qCtx = clampBox("vf-qctx");
  qCtx.hidden = true;
  const qOpen = E("p", "vf-qctx vf-qopen");
  qOpen.hidden = true;
  const qLite = E("section", "vf-lite");
  qLite.setAttribute("aria-label", "Short card");
  qLite.hidden = true;
  function fillLite(q, open) {
    qLite.hidden = !st().lightning;
    if (qLite.hidden) return;
    const L = QuestionShape.lightning(q);
    const hide = L.status === "rec" && claudeHidden(q.id);
    const sig = JSON.stringify([q.id, open, hide, L]);
    if (qLite._sig === sig) return;
    qLite._sig = sig;
    qLite.replaceChildren();
    if (!open) {
      const line = E("p", "vf-lite-rec");
      if (L.major) line.append(E("span", "vf-lite-major", "(major)"), " ");
      if (hide)
        line.append(
          E("strong", null, "Answer first"),
          " - Claude's take shows once you answer or vote",
        );
      else {
        line.append(
          E(
            "strong",
            null,
            L.status === "rec" ? L.rec : L.status === "withheld" ? "Withheld" : "No recommendation",
          ),
        );
        if (L.basis) line.append(` - ${L.basis}`);
        if (L.alts.length)
          line.append(
            " ",
            E(
              "span",
              "vf-lite-alts",
              `(or: ${L.alts.map((a) => `${a.key} ${a.label}`).join(", ")})`,
            ),
          );
      }
      qLite.append(line);
      if (!hide) {
        for (const [label, text] of L.lines) {
          const p = E("p", "vf-lite-line");
          p.append(E("b", null, `${label}:`), ` ${text}`);
          qLite.append(p);
        }
        if (L.commits.length) {
          const ul = E("ul", "vf-lite-commits");
          for (const c of L.commits) ul.append(E("li", null, c));
          qLite.append(ul);
        }
      }
    }
    const b = btn(
      "vf-btn vf-btn-ghost vf-btn-sm vf-lite-toggle",
      open ? "Show the short card" : `Show all of ${q.id}`,
    );
    b.setAttribute("aria-expanded", String(open));
    b.onclick = () => {
      if (open) ui.liteOpen.delete(q.id);
      else ui.liteOpen.add(q.id);
      ctx.fn.render();
      qLite.querySelector(".vf-lite-toggle")?.focus();
    };
    qLite.append(b);
  }

  const reviewRow = E("div", "vf-reviewrow");
  const reviewTag = E("span", "vf-review");
  const reviewTxt = E("span");
  reviewTag.append(icon("alert"), reviewTxt);
  const reviewClear = btn("vf-btn vf-btn-ghost vf-btn-sm", "Mark reviewed");
  reviewClear.onclick = () =>
    Core.clearReview(ui.cur)
      .then(() => flash("Marked reviewed."))
      .catch(fail);
  reviewRow.append(reviewTag, reviewClear);

  const refBox = E("section", "vf-refs");
  refBox.setAttribute("aria-label", "References");
  const refHead = E("div", "vf-refs-head");
  const refAdd = lbtn("vf-lbtn vf-refadd", "plus", "Add reference");
  refAdd.setAttribute("aria-haspopup", "dialog");
  refAdd.setAttribute("aria-expanded", "false");
  refHead.append(E("h2", "vf-h2", "References"), refAdd);
  const refList = E("ul", "vf-reflist");
  refList.setAttribute("role", "list");
  refBox.append(refHead, refList);
  refAdd.onclick = () => {
    const qid = ui.cur;
    ctx.openAttach({
      qid,
      ref: true,
      from: refAdd,
      onAdd: (att) => Core.addReference(qid, att).then(() => flash("Reference added.")),
    });
  };
  const qPicBox = E("section", "vf-refs vf-qpics");
  qPicBox.setAttribute("aria-label", "Pictures on this question");
  qPicBox.hidden = true;
  const qPicHead = E("div", "vf-refs-head");
  const qPicList = E("ul", "vf-reflist vf-attlist");
  qPicHead.append(E("h2", "vf-h2", "Pictures"));
  qPicBox.append(qPicHead, qPicList);

  const qHist = E("details", "vf-qhist");
  const qHistList = E("ol", "vf-history");
  qHistList.setAttribute("aria-label", "Decision history");
  qHist.append(E("summary", "vf-qhist-sum", "History"), qHistList);
  qHist.hidden = true;
  const onIt = E("div", "vf-onit");
  const onItAv = E("span", "vf-avrow");
  const onItTxt = E("span");
  const onItDots = dots();
  onIt.append(onItAv, onItTxt, onItDots);

  const advBar = E("p", "vf-advance");
  advBar.setAttribute("role", "status");
  advBar.hidden = true;
  const advStay = btn("vf-btn vf-btn-ghost vf-btn-sm vf-advance-stay", "Stay");
  advBar.append(E("span", null, "Next question in 2 s"), E("span", "vf-advance-sep", "·"), advStay);
  advStay.onclick = () => {
    ctx.fn.stopAdvance();
    (ctx.dom.ta.disabled ? qText : ctx.dom.ta).focus({ preventScroll: true });
  };
  const devNote = E("p", "vf-devnote");
  devNote.hidden = true;

  const passBox = E("div", "vf-passbox");
  const passNote = E("p", "vf-passnote");
  const passWho = E("p", "vf-passwho");
  const passBtn = btn("vf-btn vf-btn-ghost vf-btn-sm vf-passbtn", "Pass");
  passBtn.setAttribute("aria-expanded", "false");
  const passUndo = btn("vf-btn vf-btn-ghost vf-btn-sm vf-passundo", "Undo pass");
  const passForm = E("form", "vf-passform");
  passForm.hidden = true;
  passForm.id = "vf-passform";
  passBtn.setAttribute("aria-controls", passForm.id);
  const passLbl = E("label", "vf-passlbl");
  const passIn = E("input", "vf-input vf-pass-input");
  passIn.id = "vf-pass-reason";
  passIn.maxLength = 200;
  passLbl.htmlFor = passIn.id;
  Kit.composer(passIn, { escape: () => passCancel.click(), draftKey: () => "pass:" + ui.cur });
  const passSave = E("button", "vf-btn vf-btn-ghost vf-btn-sm", "Pass");
  passSave.type = "submit";
  const passCancel = btn("vf-btn vf-btn-ghost vf-btn-sm", "Cancel");
  const passErr = E("p", "vf-passerr");
  passErr.setAttribute("role", "alert");
  const passRow = E("div", "vf-passrow");
  passRow.append(passIn, passSave, passCancel);
  passForm.append(passLbl, passRow, passErr);
  const passLine = E("div", "vf-passline");
  passLine.append(passNote, passBtn, passUndo);
  passBox.append(passLine, passForm, passWho);
  passBtn.onclick = () => {
    ui.passOpen = ui.cur;
    passErr.textContent = "";
    ctx.fn.render();
    passIn.focus();
  };
  passCancel.onclick = () => {
    ui.passOpen = "";
    ctx.fn.render();
    if (!passBtn.hidden) passBtn.focus();
  };
  passForm.onsubmit = (e) => {
    e.preventDefault();
    const qid = ui.cur;
    const reason = passIn.value.trim();
    if (!reason && askedOfMe(qid)) {
      passErr.textContent = "This question is asked of you: say why you pass.";
      passIn.focus();
      return;
    }
    passSave.disabled = true;
    Core.pass(qid, reason)
      .then(() => {
        ui.passOpen = "";
        Kit.sent(passIn, "pass:" + qid);
        flash("You passed. Undo it while the round is open.");
      })
      .catch((x) => {
        passErr.textContent = `Not passed: ${Core.errorText(x)}`;
      })
      .finally(() => {
        passSave.disabled = false;
        ctx.fn.render();
      });
  };
  passUndo.onclick = () =>
    Core.pass(ui.cur, "", false)
      .then(() => flash("Pass taken back."))
      .catch(fail);

  const skip = E("a", "vf-skip", "Skip to your answer");
  skip.href = "#vf-answer";

  function renderBanner(S, reshare) {
    const me = Core.me;
    const inApp = Core.inApp();
    root.toggleAttribute("data-waiting", !!S.youWaiting);
    if (S.youWaiting && (ui.mode !== "focus" || (phone.matches && ui.tab !== "answer"))) {
      if (phone.matches) ctx.fn.setTab("answer");
      else ctx.fn.setMode("focus");
      return true;
    }
    const bn = Core.movedTo
      ? [
          "This session moved to a new address. Send or copy what you are writing first: unsent text does not move with you, and this address stops working in about 10 minutes.",
          ["Go to the new address", () => Core.moveNow()],
        ]
      : S.youMerged
        ? ["This browser was merged into the owner. Open your owner link here.", null]
        : S.youWaiting
          ? null
          : S.youRemoved
            ? ["The host removed you from this session. You can still read it.", null]
            : S.ended
              ? [
                  me.isOwner
                    ? "You ended this session. Guests see it read-only, with the final tree."
                    : "This session has ended. Here is what it decided.",
                  me.isOwner
                    ? ["Reopen", () => Core.endSession(false).catch(fail)]
                    : ["Show the tree", () => ctx.fn.setMode("tree")],
                ]
              : reshare
                ? [
                    "New guest link, share again: the old link no longer works.",
                    [
                      "Share",
                      () =>
                        ctx.fn.openSurface(
                          ctx.dom.sharePop,
                          ctx.dom.shareBtn.offsetParent ? ctx.dom.shareBtn : bannerAct,
                        ),
                    ],
                  ]
                : inApp && !me.isOwner && !ui.inAppDone
                  ? [
                      `You are in ${inApp.app}'s browser. For pictures, pop-ups and staying signed in, open this page in ${inApp.open}: copy your link, then paste it there.`,
                      [
                        "Get your link",
                        () => {
                          ui.inAppDone = true;
                          ctx.fn.render();
                          ctx.fn.openDevice();
                        },
                      ],
                    ]
                  : null;
    banner.hidden = !bn;
    if (bn) {
      bannerTxt.textContent = bn[0];
      bannerAct.hidden = !bn[1];
      if (bn[1]) {
        bannerAct.textContent = bn[1][0];
        bannerAct.onclick = bn[1][1];
      }
    }
    if (S.ended && !me.isOwner && !ui.endedShown) {
      ui.endedShown = true;
      ctx.fn.setMode("tree");
      if (phone.matches) ctx.fn.setTab("tree");
      return true;
    }
    if (!S.ended) ui.endedShown = false;
    return false;
  }

  function renderToolbar(mod, cmpQs, roundNums, cur) {
    if (!mod && ui.mode === "host") ctx.fn.setMode("focus");
    segBtns.host.hidden = !mod;
    for (const [k, b] of Object.entries(segBtns))
      b.setAttribute("aria-pressed", String(k === ui.mode));
    barInfo.textContent =
      ui.mode === "compare"
        ? `${cmpQs.length} question${cmpQs.length === 1 ? "" : "s"} side by side`
        : ui.mode === "tree"
          ? "Every round and what it decided"
          : ui.mode === "host"
            ? "Run the session"
            : "";
    barNav.hidden = ui.mode !== "focus";
    center.classList.toggle("vf-multi", roundNums.length > 1);
    const T = tb();
    const simple = simpleView();
    seg.hidden = simple;
    viewOpts.hidden = mod;
    viewOpts.textContent = simple ? "View options" : "Fewer options";
    viewOpts.setAttribute("aria-expanded", String(!simple));
    chipBtns.review.hidden = chipBtns.research.hidden = !mod;
    toolbar.hidden = ui.mode === "host" || simple;
    if (sortSel.s.value !== T.sort) sortSel.s.value = T.sort;
    for (const [k, b] of Object.entries(chipBtns))
      b.setAttribute("aria-pressed", String(T.filter === k));
    const rk = roundNums.join(",");
    if (roundSel.s._k !== rk) {
      roundSel.s._k = rk;
      roundSel.s.replaceChildren(
        ...[["all", "All rounds"], ...roundNums.map((n) => [String(n), `Round ${n}`])].map(
          ([v, t]) => {
            const o = E("option", null, t);
            o.value = v;
            return o;
          },
        ),
      );
    }
    if (T.round !== "all" && !roundNums.includes(+T.round)) T.round = "all";
    if (roundSel.s.value !== T.round) roundSel.s.value = T.round;
    roundSel.w.hidden = roundNums.length < 2;
    const allOpen = roundNums.every((n) => n === cur || openRounds().has(n)) && !ui.treeClosed.size;
    expandBtn._open = allOpen;
    expandBtn.textContent = allOpen ? "Collapse all rounds" : "Expand all rounds";
    expandBtn.hidden = roundNums.length < 2 || ui.mode === "compare";
  }

  function renderFocusQuestion(S, q, { mod, here, hereTxt, gone }) {
    const me = Core.me;
    const lk = q && Core.lockOf(q.id);
    const { fmtBox, clSec, discSec, askBtn, tools, upStrip, ta } = ctx.dom;
    center.classList.toggle("vf-noq", !q);
    if (q) {
      const lite = !!st().lightning && !ui.liteOpen.has(q.id);
      ctx.renderRefs(q);
      ctx.renderQPics(q);
      fillLite(q, !lite);
      if (lite) refBox.hidden = qPicBox.hidden = true;
      const devOthers = me.isOwner ? [] : Core.myOtherDevices(q.id);
      devNote.hidden = !devOthers.length || !!Core.myRecord(q.id);
      if (!devNote.hidden)
        devNote.textContent = `You answered this on your ${devOthers.join(" and ")}. It asks for one answer per device: answer for this ${Core.thisDevice()} too.`;
      const inRound = S.questions.filter((x) => roundOf(x) === roundOf(q));
      qPos.textContent = `${q.id}, round ${roundOf(q)}, question ${inRound.indexOf(q) + 1} of ${inRound.length}`;
      qFrom.textContent = q.from ? `Suggested by ${disp(q.from)}` : "";
      const noRec = q.addedBy && !Core.answersFor(q.id).some((a) => a.claude);
      qHost.textContent = noRec
        ? `Added by ${q.byHost ? "the host" : disp(q.addedBy)}, no recommendation yet`
        : "";
      qHost.hidden = !noRec;
      const pur = PURPOSE[q.purpose] || PURPOSE.decide;
      qPurpose.textContent = pur[0];
      qPurpose.title = pur[1];
      qPurpose.hidden = me.isOwner;
      purposeSel.w.hidden = !me.isOwner;
      if (purposeSel.s.value !== q.purpose && document.activeElement !== purposeSel.s)
        purposeSel.s.value = q.purpose || "decide";
      purposeSel.s.title = pur[1];
      const asked = Core.askedOf(q.id).filter((p) => S.people[p] && !gone.includes(p));
      const askedNames = asked.map((p) => (isMe(p) ? "you" : disp(nameOf(p))));
      qFor.textContent = asked.length ? `Asked of ${askedNames.join(", ")}` : "";
      qFor.hidden = !asked.length;
      forBtn.hidden = !me.isOwner || readOnly(q);
      forBtn.textContent = asked.length ? "Change who" : "Ask someone";
      forBtn.setAttribute("aria-expanded", String(ui.forOpen === q.id));
      forBox.hidden = forBtn.hidden || ui.forOpen !== q.id;
      qTools.hidden = qPurpose.hidden && purposeSel.w.hidden && qFor.hidden && forBtn.hidden;
      if (!forBox.hidden) {
        const people = Object.keys(S.people).filter((p) => !gone.includes(p));
        sync(
          forList,
          people,
          (p) => p,
          (p) => {
            const l = E("label");
            const cb = E("input");
            cb.type = "checkbox";
            cb.onchange = () => {
              const now = Core.askedOf(ui.cur).filter((x) => x !== p);
              Core.setFor(ui.cur, cb.checked ? [...now, p] : now).catch((e) => {
                fail(e);
                ctx.fn.render();
              });
            };
            l.append(cb, E("span"));
            l._cb = cb;
            return l;
          },
          (l, p) => {
            l._cb.checked = asked.includes(p);
            l.lastChild.textContent = youOr(p, nameOf(p));
          },
        );
      }
      const mineNow = myState(q.id);
      const myPass = Core.myPass(q.id);
      const canPass = !readOnly(q) && !lk;
      const other = otherAnswer(q.id);
      passNote.textContent = myPass
        ? `You passed${myPass.reason ? `: ${myPass.reason}` : "."}`
        : canPass
          ? mineNow === "soft"
            ? q.purpose === "poll"
              ? `${disp(other.name)} answered. Pick if you have a view, or Pass.`
              : `${disp(other.name)} answered. 👍 if you agree, or Pass.`
            : mineNow === "open" && askedOfMe(q.id)
              ? "This question is asked of you."
              : ""
          : "";
      const passable = canPass && !myPass && mineNow !== "answered" && mineNow !== "took";
      passUndo.hidden = !canPass || !myPass;
      passForm.hidden = !passable || ui.passOpen !== q.id;
      passBtn.hidden = !passable || !passForm.hidden;
      passBtn.setAttribute("aria-expanded", String(!passForm.hidden));
      passLbl.textContent = askedOfMe(q.id)
        ? "Your reason for passing (needed: this is asked of you)"
        : "Your reason for passing (optional)";
      const passed = me.isOwner ? Object.entries(S.passes[q.id] || {}) : [];
      passWho.textContent = passed.length
        ? `Passed: ${passed.map(([p, r]) => disp(nameOf(p)) + (r.reason ? ` (${r.reason})` : "")).join(", ")}`
        : "";
      passWho.hidden = !passed.length;
      passBox.hidden =
        !passNote.textContent &&
        passBtn.hidden &&
        passForm.hidden &&
        passUndo.hidden &&
        passWho.hidden;
      qDeps.textContent = q.dependsOn?.length ? `Depends on ${q.dependsOn.join(", ")}` : "";
      qDeps.hidden = !qDeps.textContent;
      const nSug = openSugs(q.id).length;
      qSug.textContent = mod && lk && nSug ? `${nSug} suggestion${nSug > 1 ? "s" : ""}` : "";
      qSug.hidden = !qSug.textContent;
      if (qText.textContent !== q.text) qText.textContent = q.text;
      qCtx.hidden = lite || !q.context;
      if (q.context && !lite)
        fillClamp(qCtx, "qc:" + q.id, q.context, `Background to ${q.id}`, q.text);
      qOpen.hidden = lite || !q.withheld;
      qOpen.textContent = q.withheld ? q.recommendation || "" : "";
      reviewTxt.textContent = ctx.fn.reviewText(q);
      reviewRow.hidden = !q.needsReview;
      reviewClear.hidden = !mod;
      const hist = me.isOwner ? S.decisions.filter((e) => e.qid === q.id) : [];
      qHist.hidden = !hist.length;
      ctx.fn.fillDecisions(qHistList, hist, false);
      const others = Core.others(q.id);
      const typers = others.filter((p) => p.typing);
      avStack(onItAv, others, 5);
      onItTxt.textContent = typers.length
        ? `${names(typers)} ${typers.length > 1 ? "are" : "is"} typing`
        : others.length
          ? `${names(others)} ${others.length > 1 ? "are" : "is"} on this question`
          : "";
      onIt.hidden = !others.length;
      onItDots.classList.toggle("vf-on", typers.length > 0);
      avStack(qOnItAv, others, 3);
      qOnIt.setAttribute("aria-label", onItTxt.textContent);
      if (others.length) qOnIt.removeAttribute("aria-hidden");
      else qOnIt.setAttribute("aria-hidden", "true");

      ctx.fn.renderFormat(S, q);
      if (!ctx.lb.hidden) ctx.paintLb();
      askBtn.hidden = closedToMe();
      ctx.fn.renderAsk();
      if (ctx.fn.renderThread(S, q) && !ui.clOpen.has(q.id)) ui.clOpen.set(q.id, true);
      ctx.fn.paintCl();
      ctx.fn.renderDisc(S, q);
      ctx.fn.renderCite(S, q);
      clSec.hidden = false;
      discSec.hidden = false;
      const { cSlot, askSlot, sugSlot } = ctx.slots;
      const tiled = new Set(
        [...(cSlot.get() || []), ...(myRec(q.id)?.att || [])]
          .filter((a) => a.kind === "file" && a.upload && picWaits(a))
          .map((a) => a.upload),
      );
      const myUps = (S.myUploads || [])
        .filter((u) => u.qid === q.id && !["withdrawn"].includes(u.status) && !tiled.has(u.id))
        .sort((a, b) => a.ts - b.ts);
      sync(
        upStrip,
        myUps,
        (u) => u.id,
        () => makeUpRow(false),
        fillUpRow,
      );
      upStrip.hidden = !myUps.length;
      paintSlot(cSlot, readOnly(q) || !!Core.lockOf(q.id));
      paintSlot(askSlot, readOnly(q) || ctx.askOwn());
      paintSlot(sugSlot);
    } else {
      qPos.textContent = qFrom.textContent = "";
      qSug.hidden =
        qDeps.hidden =
        qHost.hidden =
        qPurpose.hidden =
        purposeSel.w.hidden =
        qCtx.hidden =
        qOpen.hidden =
        qLite.hidden =
          true;
      qText.textContent = "No questions yet";
      qTools.hidden = qFor.hidden = forBtn.hidden = forBox.hidden = passBox.hidden = true;
      onItTxt.textContent = "";
      reviewRow.hidden = qHist.hidden = true;
      fmtBox.hidden = true;
      clSec.hidden = discSec.hidden = true;
      refBox.hidden = qPicBox.hidden = true;
    }
    ctx.fn.renderAnswersPane(S, q, { mod, here, hereTxt, gone });
    tools.hidden = !q;
    ctx.paintSpeech(!!q);
    if (!ui.dirty && document.activeElement !== ta && q && ta.value !== Core.myAnswer(q.id)) {
      ta.value = Core.myAnswer(q.id);
      Kit.grow(ta);
    }
    ctx.fn.renderComposer();
  }

  Object.assign(ctx.dom, {
    center,
    banner,
    bar,
    segBtns,
    toolbar,
    focusV,
    scroll,
    qMeta,
    forBox,
    qText,
    qLite,
    qCtx,
    qOpen,
    refBox,
    refHead,
    refAdd,
    refList,
    qPicBox,
    qPicList,
    reviewRow,
    qHist,
    onIt,
    devNote,
    advBar,
    passBox,
    skip,
  });
  Object.assign(ctx.fn, { renderBanner, renderToolbar, renderFocusQuestion });
}
