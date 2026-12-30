import { AV, answerLine, assetUrl, ctxBadge, plural, ring, smooth, sync } from "./dom.js";
import { icon } from "./icons.js";

export function initCardsComposer(ctx) {
  const {
    Core,
    E,
    root,
    ui,
    phone,
    on,
    btn,
    ibtn,
    lbtn,
    claudeAv,
    Kit,
    dictBtn,
    flash,
    fail,
    announce,
    st,
    disp,
    isMe,
    since,
    nameOf,
    av,
    avStack,
    names,
    qById,
    myRec,
    optionsOf,
    pickedText,
    readOnly,
    notOpenYet,
    curRound,
    roundOf,
    roundStatus,
    isChoice,
    isFormat,
    commentFirst,
    savedPick,
    claudeHidden,
    claudeChosen,
    agreeing,
    setRich,
    clampBox,
    fillClamp,
    attRowEl,
    fillAtts,
    attWaits,
    attExtra,
    sameAtt,
    kindLabel,
  } = ctx;

  const cForm = E("form", "vf-composer");
  const ta = E("textarea", "vf-ta");
  ta.rows = 3;
  ta.setAttribute("aria-label", "Your answer");
  ta.maxLength = 2000;
  ta.id = "vf-answer";
  const cRow = E("div", "vf-crow");
  const cK = Kit.composer(ta, { send: () => submit(), mentions: true });
  const cHint = cK.hint;
  const cCount = cK.count;
  cRow.append(cCount);
  const clearBtn = btn("vf-btn vf-btn-ghost", "Clear");
  const sendBtn = E("button", "vf-btn vf-btn-primary vf-sendbtn");
  sendBtn.type = "submit";
  const sendLbl = E("span", "vf-send-l", "Answer");
  sendBtn.append(icon("send", "vf-i vf-send-i"), sendLbl);
  const citeBtn = lbtn("vf-btn vf-btn-ghost vf-btn-sm vf-citebtn", "cite", "Cite");
  citeBtn.setAttribute("aria-haspopup", "dialog");
  citeBtn.setAttribute("aria-expanded", "false");
  const attachBtn = ibtn("vf-btn vf-btn-ghost vf-btn-sm vf-attach", "clip", "Attach a file");
  const citeChips = E("ul", "vf-citechips");
  citeChips.setAttribute("aria-label", "Cited results");
  const upStrip = E("ul", "vf-upstrip");
  upStrip.setAttribute("aria-label", "Your files on this question");
  cRow.append(attachBtn, dictBtn(ta, "Dictate your answer"), citeBtn, cHint, clearBtn, sendBtn);
  const sheetHead = E("div", "vf-sheethead");
  const sheetCancel = btn("vf-btn vf-btn-ghost vf-btn-sm", "Cancel");
  const sheetTitle = E("span", "vf-sheettitle");
  const sheetSave = E("button", "vf-btn vf-btn-primary vf-btn-sm vf-sheetsave", "Save");
  sheetSave.type = "submit";
  sheetHead.append(sheetCancel, sheetTitle);
  cRow.append(sheetSave);
  cForm.append(sheetHead, upStrip, citeChips, ta, cRow);

  function closeSheet() {
    if (!cForm.classList.contains("vf-composer-sheet")) return;
    cForm.classList.remove("vf-composer-sheet");
    delete root.dataset.sheet;
    ui.sheetFrom = null;
    Kit.grow(ta);
  }
  const citePop = E("div", "vf-pop vf-citepop");
  citePop.setAttribute("role", "dialog");
  citePop.setAttribute("aria-label", "Cite a result");
  citePop.hidden = true;
  const citeList = E("ul", "vf-citelist");
  citeList.setAttribute("role", "list");
  citePop.append(
    E("h2", "vf-pop-title", "Cite a result"),
    E("p", "vf-pop-note", "Your answer links to it, and the result shows who cited it."),
    citeList,
  );
  citeBtn.onclick = () =>
    ui.pop === citePop ? ctx.fn.closePop() : ctx.fn.openSurface(citePop, citeBtn);

  const sameCites = (qid) =>
    JSON.stringify(ui.cites[qid] || []) === JSON.stringify(myRec(qid)?.cites || []);
  const keptComment = (q, rec) => (q.format === "choice" && !rec?.other ? rec?.text || "" : "");
  const answerDraft = (qid) => (qid === ui.cur ? ta.value : ui.drafts[qid] || "");
  function earlyOf(q, rec) {
    if (!commentFirst(q) || savedPick(q, rec) || rec?.other) return null;
    const comment = answerDraft(q.id).trim();
    const att = ui.attDraft[q.id];
    if (!comment && !att?.length) return null;
    return {
      comment,
      ...(att?.length ? { attachments: att.map((a) => a.upload).filter(Boolean) } : {}),
    };
  }
  function sentEarly(qid, sent) {
    if (sent.attachments) delete ui.attDraft[qid];
    if (answerDraft(qid).trim() === sent.comment) {
      delete ui.drafts[qid];
      if (ui.cur === qid) {
        ui.dirty = false;
        ta.value = Core.myAnswer(qid);
        Kit.grow(ta);
      }
    }
    ctx.fn.render();
  }
  const earlyWaits = (qid, early) =>
    !!early?.attachments && qid === ui.cur && attWaits(ctx.slots.cSlot);

  const takesPick = (q) => q?.format === "choice" || isFormat(q) || q?.purpose === "poll";
  async function submit() {
    const text = ta.value.trim();
    const qid = ui.cur;
    const q = qById(qid);
    const rec = myRec(qid);
    const cSlot = ctx.slots.cSlot;
    if (
      !qid ||
      Core.lockOf(qid) ||
      readOnly(q) ||
      (text === Core.myAnswer(qid) && sameCites(qid) && sameAtt(qid)) ||
      attWaits(cSlot)
    )
      return;
    sendBtn.disabled = true;
    const extra = attExtra(cSlot);
    try {
      const fields = savedPick(q, rec);
      const picks = takesPick(q);
      if (!fields && commentFirst(q) && picks) {
        ui.drafts[qid] = ta.value;
        closeSheet();
        if (phone.matches) ta.blur();
        if (q.format === "multi" && ctx.dom.fmtSave.getAttribute("aria-disabled") !== "true")
          ctx.dom.fmtSave.click();
        else flash("Pick first. Your comment goes in with your pick.");
        return;
      }
      if (fields && picks) await Core.pickWith(qid, fields, { comment: text, ...extra });
      else await Core.answerCiting(qid, text, ui.cites[qid] || [], extra);
      delete ui.drafts[qid];
      delete ui.attDraft[qid];
      ui.dirty = false;
      ta.value = Core.myAnswer(qid);
      Kit.grow(ta);
      closeSheet();
      announce(fields && picks ? "Your comment is saved." : "Your answer is saved.");
      if (phone.matches) ta.blur();
    } catch (e) {
      if (e?.status) fail(e);
      else flash("Not saved: the session is out of reach. Your draft is kept; try again.");
    } finally {
      sendBtn.disabled = false;
      ctx.fn.render();
    }
  }

  cForm.onsubmit = (e) => {
    e.preventDefault();
    void submit();
  };
  clearBtn.onclick = () => {
    ta.value = "";
    ui.dirty = true;
    ui.drafts[ui.cur] = "";
    Core.setTyping();
    Kit.grow(ta);
    ctx.fn.render();
    ta.focus();
  };
  on(ta, "input", () => {
    ui.dirty = true;
    ui.drafts[ui.cur] = ta.value;
    Core.setTyping();
    renderComposer();
    ctx.fn.stopAdvance();
    if (cForm.classList.contains("vf-composer-sheet") && ta.selectionEnd === ta.value.length)
      ta.scrollTop = ta.scrollHeight;
  });
  let tabbedIn = false;
  on(
    document,
    "keydown",
    (e) => {
      if (e.key === "Tab") tabbedIn = true;
    },
    true,
  );
  on(
    document,
    "pointerdown",
    () => {
      tabbedIn = false;
    },
    true,
  );
  on(ta, "focus", () => {
    if (!phone.matches || ta.disabled || tabbedIn || cForm.classList.contains("vf-composer-sheet"))
      return;
    ui.sheetFrom = ta.value;
    sheetTitle.textContent = answerLine(myRec(ui.cur))
      ? "Edit your answer"
      : qById(ui.cur)?.text || "Your answer";
    cForm.classList.add("vf-composer-sheet");
    root.dataset.sheet = "";
    renderComposer();
    requestAnimationFrame(() => ta.setSelectionRange(ta.value.length, ta.value.length));
  });
  sheetCancel.onclick = () => {
    ta.value = ui.sheetFrom ?? ta.value;
    ui.drafts[ui.cur] = ta.value;
    ui.dirty = ta.value !== Core.myAnswer(ui.cur);
    closeSheet();
    ta.blur();
    ctx.fn.render();
  };
  on(cForm, "keydown", (e) => {
    if (!cForm.classList.contains("vf-composer-sheet")) return;
    if (e.key === "Escape") {
      e.preventDefault();
      e.stopPropagation();
      sheetCancel.click();
      return;
    }
    if (e.key === "Tab") {
      e.stopPropagation();
      ctx.fn.trapTab(e, cForm);
    }
  });

  function composerHint(q, { picked, early, lockedQ, ro, ownOpt }) {
    const S = Core.state;
    const say = (short, long) => (phone.matches ? short : long);
    const comment = "Add a comment (optional)…";
    if (S.youRemoved) return say("The host removed you", "The host removed you from this session.");
    if (S.ended && !Core.me.isOwner) return "This session has ended.";
    if (q && notOpenYet(q))
      return say(
        `Opens after round ${curRound().current}`,
        `Round ${roundOf(q)} opens after round ${curRound().current}. You can answer then.`,
      );
    if (ro)
      return say(
        "Read-only: sent to Claude",
        `Round ${roundOf(q)} went to Claude, so this question is read-only.${lockedQ && !Core.canModerate() ? " Use Suggest a change." : ""}`,
      );
    if (lockedQ)
      return say(
        "Locked",
        Core.canModerate()
          ? "This question is locked. Use Edit or Unlock."
          : "This question is locked. Use Suggest a change.",
      );
    if (ownOpt)
      return say(
        "Your own option is your answer",
        "Your own option is your answer here. Change it above.",
      );
    if (early) return say(comment, `${comment} It goes in with your pick.`);
    if (q?.format === "choice")
      return picked
        ? comment
        : say("Or answer in your own words…", "Pick an option, or answer in your own words…");
    if (isFormat(q)) return comment;
    if (q?.format !== "confirm") return "Write your answer…";
    return picked && q.purpose === "poll"
      ? comment
      : say("Not exactly? What did you mean…", "Not exactly? Say what you meant…");
  }
  function renderComposer() {
    const qid = ui.cur;
    const q = qById(qid);
    const mine = Core.myAnswer(qid);
    const rec = myRec(qid);
    const picked = !!savedPick(q, rec);
    const lockedQ = !!Core.lockOf(qid);
    const ro = readOnly(q);
    const ownOpt = !!rec?.other;
    const early = commentFirst(q) && !picked;
    const locked = lockedQ || ro || ownOpt;
    ta.disabled = !qid || locked;
    if (ta.disabled) closeSheet();
    ta.placeholder = composerHint(q, { picked, early, lockedQ, ro, ownOpt });
    cForm.classList.toggle("vf-composer-locked", locked);
    const commenting = takesPick(q) && (picked || early);
    if (!sendBtn.disabled) {
      sendLbl.textContent = commenting
        ? mine
          ? "Update comment"
          : "Comment"
        : answerLine(rec)
          ? "Update"
          : "Answer";
      sendBtn.setAttribute("aria-label", sendLbl.textContent);
    }
    ta.setAttribute(
      "aria-label",
      commenting
        ? "Comment on your pick"
        : q?.format === "confirm"
          ? "Not exactly: what you meant"
          : "Your answer",
    );
    sendBtn.setAttribute(
      "aria-disabled",
      String(locked || (ta.value.trim() === mine && sameCites(qid) && sameAtt(qid)) || !qid),
    );
    clearBtn.hidden = !ta.value || locked;
    sendBtn.hidden = early && ["multi", "rank"].includes(q?.format);
    cRow.hidden = locked;
  }

  function focusAnswer(qid, cid) {
    if (claudeHidden(qid)) ui.revealed.add(qid);
    ctx.fn.render();
    requestAnimationFrame(() => {
      const li = ctx.dom.aList._map?.get(cid);
      if (!li) return;
      li.scrollIntoView({ block: "nearest", behavior: smooth() });
      ring(li);
      li.focus({ preventScroll: true });
    });
  }
  function renderCite(S, q) {
    const res = (S.research?.[q.id] || []).filter((x) => x.published ?? true);
    const picked = ui.cites[q.id] || [];
    const ro = readOnly(q) || !!Core.lockOf(q.id);
    citeBtn.hidden = !res.length || ro;
    if (citeBtn.hidden && ui.pop === citePop) ctx.fn.closePop();
    citeBtn.lastChild.textContent = picked.length ? `Cite (${picked.length})` : "Cite";
    sync(
      citeList,
      res,
      (x) => x.id,
      () => {
        const li = E("li");
        const b = btn("vf-citeopt");
        b.append(E("span", "vf-citeopt-t"), E("span", "vf-citeopt-s"));
        b.onclick = () => {
          ui.cites[ui.cur] ||= [];
          const cur = ui.cites[ui.cur];
          const i = cur.indexOf(li._x.id);
          if (i >= 0) cur.splice(i, 1);
          else cur.push(li._x.id);
          ui.dirty = true;
          ctx.fn.render();
        };
        li.append(b);
        return li;
      },
      (li, x) => {
        li._x = x;
        const b = li.firstChild;
        const on2 = (ui.cites[q.id] || []).includes(x.id);
        b.setAttribute("aria-pressed", String(on2));
        b.firstChild.textContent = `${kindLabel(x.kind)} ${x.id}${x.by ? `, asked by ${isMe(x.byCid) ? "you" : disp(x.by)}` : ""}`;
        b.lastChild.textContent = x.skill ? `via ${x.skill}, ${since(x.ts)}` : since(x.ts);
      },
    );
    const shown = picked.filter((id) => res.some((x) => x.id === id));
    sync(
      citeChips,
      ro ? [] : shown,
      (id) => id,
      (id) => {
        const li = E("li");
        const b = btn("vf-citechip vf-citechip-x");
        b.append(icon("cite"), E("span"), icon("x"));
        b.onclick = () => {
          const cur = ui.cites[ui.cur] || [];
          ui.cites[ui.cur] = cur.filter((c) => c !== id);
          ui.dirty = true;
          ctx.fn.render();
        };
        li.append(b);
        return li;
      },
      (li, id) => {
        const x = res.find((r) => r.id === id);
        const b = li.firstChild;
        const name = `${kindLabel(x.kind)} ${id}`;
        b.children[1].textContent = name;
        b.setAttribute("aria-label", `Remove the citation of ${name}`);
      },
    );
    citeChips.hidden = !citeChips.children.length;
  }

  function buildCard(compact) {
    const li = E("li", compact ? "vf-mini" : "vf-card");
    li.tabIndex = -1;
    const head = E("div", "vf-card-head");
    head.append(
      E("span", "vf-card-av"),
      E("span", "vf-card-name"),
      E("span", "vf-tag"),
      E("span", "vf-ndot"),
      E("span", "vf-card-time"),
    );
    const ctxB = E("span", "vf-ctx");
    ctxB.hidden = true;
    head.insertBefore(ctxB, head.lastChild);
    const text = clampBox();
    const pickChip = E("div", "vf-pickchip");
    const pickThumb = btn("vf-imgbtn vf-pickthumb");
    const pickImg = E("img");
    const pickTxt = E("span", "vf-pickchip-t");
    pickImg.alt = "";
    pickImg.loading = "lazy";
    pickThumb.append(pickImg);
    pickChip.append(pickThumb, pickTxt);
    pickThumb.onclick = () => {
      const q = qById(k.qid);
      ctx.fn.openLb(
        "choice",
        k.qid,
        optionsOf(q)
          .filter((o) => o.image)
          .findIndex((o) => o.id === k.pick),
        pickThumb,
      );
    };
    const tradeoff = E("p", "vf-tradeoff");
    const why = E("p", "vf-why vf-shownwhy");
    const basis = E("details", "vf-basis");
    const basisBody = E("div", "vf-rich vf-basis-body");
    basis.append(E("summary", "vf-basis-sum", "Why"), basisBody);
    const edited = E("p", "vf-edited");
    const citeRow = E("ul", "vf-citechips vf-card-cites");
    citeRow.setAttribute("aria-label", "Cites");
    const foot = E("div", "vf-card-foot");
    const voters = E("span", "vf-avrow vf-voters");
    voters.setAttribute("aria-hidden", "true");
    const vote = btn("vf-vote");
    vote.append(icon("thumb"), E("span", "vf-vote-n"), voters);
    const reacts = E("span", "vf-reacts");
    reacts.setAttribute("role", "group");
    reacts.setAttribute("aria-label", "React");
    const reactBtns = Core.REACTIONS.map(([r, glyph, label]) => {
      const b = btn("vf-react");
      b.dataset.r = r;
      b.append(E("span", "vf-react-g", glyph), E("span", "vf-react-n"));
      b._label = label;
      b.onclick = () =>
        Core.react(k.qid, k.ref, r, !Core.myReactions(k.qid, k.ref).includes(r)).catch(fail);
      reacts.append(b);
      return b;
    });
    foot.append(vote, reacts);
    const modNote = E("p", "vf-modnote");
    li.append(head, pickChip, text, tradeoff, why, basis, edited, modNote, citeRow, foot);
    const attRow = attRowEl();
    li.insertBefore(attRow, citeRow);
    const k = {
      li,
      head,
      ctxB,
      text,
      tradeoff,
      basis,
      basisBody,
      edited,
      modNote,
      voters,
      vote,
      reacts,
      reactBtns,
      pickChip,
      pickThumb,
      pickImg,
      pickTxt,
      why,
      citeRow,
      attRow,
      avKey: "",
      vKey: "",
      cKey: "",
    };
    if (!compact) {
      k.modHide = btn("vf-btn vf-btn-ghost vf-btn-sm vf-mod-hide");
      k.modEdit = btn("vf-btn vf-btn-ghost vf-btn-sm vf-mod-edit", "Edit");
      k.modHide.onclick = () => ctx.fn.toggleHidden(k.qid, k.a);
      k.modEdit.onclick = () => ctx.fn.openEdit(k.qid, k.a, k.modEdit);
      k.agree = E("span", "vf-agree");
      k.goWith = btn("vf-btn vf-btn-ghost vf-btn-sm", "Go with this");
      k.lockThis = btn("vf-btn vf-btn-ghost vf-btn-sm vf-btn-brass-ghost", "Lock this one");
      k.disBtn = btn("vf-btn vf-btn-ghost vf-btn-sm vf-disagree-btn", "Disagree");
      k.disBtn.setAttribute("aria-expanded", "false");
      foot.append(
        k.agree,
        E("span", "vf-spacer"),
        k.disBtn,
        k.goWith,
        k.lockThis,
        k.modHide,
        k.modEdit,
      );
      k.goWith.onclick = () =>
        Core.goWith(k.qid, k.ref)
          .then(() => {
            delete ui.drafts[k.qid];
            ui.dirty = false;
            ta.value = "";
            Kit.grow(ta);
            flash("Your answer was withdrawn and your vote moved.");
          })
          .catch(fail);
      k.lockThis.onclick = () => Core.lock(k.qid, k.ref).catch(fail);
      const disForm = E("form", "vf-disform");
      disForm.hidden = true;
      const disIn = E("input", "vf-input vf-dis-in");
      disIn.maxLength = 200;
      disIn.placeholder = "Why do you disagree? (up to 200 characters)";
      disIn.setAttribute("aria-label", "Why you disagree");
      const disCancel = btn("vf-btn vf-btn-ghost vf-btn-sm", "Cancel");
      const disSend = E("button", "vf-btn vf-btn-primary vf-btn-sm vf-dis-send", "Send");
      disSend.type = "submit";
      const closeDis = () => {
        disForm.hidden = true;
        k.disBtn.setAttribute("aria-expanded", "false");
      };
      const disK = Kit.composer(disIn, {
        escape: () => {
          closeDis();
          k.disBtn.focus();
        },
      });
      disK.count.classList.add("vf-dis-count");
      const disRow = E("div", "vf-crow");
      disRow.append(disK.count, E("span", "vf-spacer"), disCancel, disSend);
      disForm.append(disIn, disRow);
      const disList = E("ul", "vf-dislist");
      disList.setAttribute("aria-label", "Disagreements");
      li.append(disForm, disList);
      Object.assign(k, { disForm, disIn, disList });
      k.disBtn.onclick = () => {
        const open = disForm.hidden;
        disForm.hidden = !open;
        k.disBtn.setAttribute("aria-expanded", String(open));
        if (open) {
          disIn.value = k.myDis?.reason || "";
          disIn.focus();
        }
      };
      disCancel.onclick = () => {
        closeDis();
        k.disBtn.focus();
      };
      disForm.onsubmit = (e) => {
        e.preventDefault();
        const reason = disIn.value.trim();
        if (!reason) {
          disIn.focus();
          return flash("Say why you disagree first.");
        }
        closeDis();
        Core.disagree(k.qid, k.ref, reason)
          .then(() => flash("Your disagreement is noted with your reason. Votes stay as they are."))
          .catch((err) => {
            if (disForm.hidden && !k.disBtn.hidden) {
              disForm.hidden = false;
              k.disBtn.setAttribute("aria-expanded", "true");
              disIn.value = reason;
            }
            fail(err);
          });
      };
    }
    vote.onclick = () => {
      const was = k.mine;
      return Core.vote(k.qid, k.ref, !was)
        .then((r) => {
          const q = qById(k.qid);
          if (k.other && q?.format === "choice" && !was)
            flash("You back this option now. It is your pick.");
          else if (r?.moved) flash("Your vote moved here. One vote per question.");
        })
        .catch(fail);
    };
    li._k = k;
    return li;
  }

  function fillCard(li, a, qid, lead, compact) {
    const k = li._k;
    const me = Core.me;
    const s = st();
    const lk = Core.lockOf(qid);
    const locked = !!lk;
    const bot = !!a.claude;
    k.qid = qid;
    k.cid = a.cid;
    k.ref = a.ref || a.cid;
    k.a = a;
    const person = !bot && !a.option;
    const uncounted =
      a.hidden && (a.other || ["multi", "scale", "rank"].includes(qById(qid)?.format));
    const modTxt = a.hidden
      ? isMe(a.cid)
        ? `Hidden by the host${a.hidden.reason ? `: ${a.hidden.reason}` : ""}. Only you and the host see it.${uncounted ? " Your pick is not counted while it is hidden." : ""}`
        : `Hidden by ${me.isOwner ? "you" : "the host"}${a.hidden.reason ? `: ${a.hidden.reason}` : ""}. Only you and its author see it.${uncounted ? " Its pick is not counted while it is hidden." : ""}`
      : a.hostEdited
        ? "Edited by the host"
        : "";
    k.modNote.textContent = modTxt;
    k.modNote.hidden = !modTxt;
    li.classList.toggle("vf-hiddencard", !!a.hidden);
    if (k.modHide) {
      k.modHide.hidden = k.modEdit.hidden = !me.isOwner || !person || isMe(a.cid);
      k.modHide.textContent = a.hidden ? "Show" : "Hide";
      k.modHide.setAttribute(
        "aria-label",
        `${a.hidden ? "Show" : "Hide"} ${disp(a.name)}'s answer`,
      );
      k.modEdit.setAttribute(
        "aria-label",
        `Edit ${disp(a.name)}'s answer${a.versions ? `, ${a.versions} earlier version${a.versions === 1 ? "" : "s"}` : ""}`,
      );
      k.modEdit.hidden ||= !a.text;
    }
    const [avBox, nm, tag, dot, , tm] = k.head.children;
    ctxBadge(k.ctxB, Core.me.isOwner ? a.ctx : null);
    const who = bot ? "Claude" : disp(a.name);
    const key = a.cid + "|" + who;
    if (k.avKey !== key) {
      avBox.replaceChildren(bot ? claudeAv(AV.m) : av(a.cid, a.name, AV.m, true));
      k.avKey = key;
    }
    nm.textContent = (isMe(a.cid) ? "You" : who) + (a.device && !bot ? `, ${a.device}` : "");
    const isLocked = locked && lk.answerCid === a.cid;
    const tagTxt = isLocked
      ? "Locked"
      : a.rec
        ? "Claude recommends"
        : lead && s.voting
          ? "Leading"
          : a.late
            ? "Late"
            : "";
    tag.textContent = tagTxt;
    tag.hidden = !tagTxt;
    tag.className = "vf-tag" + (a.rec && !isLocked ? " vf-tag-rec" : "");
    const fresh = ui.seenAt != null && qid === ui.cur && a.ts > ui.seenAt && !isMe(a.cid);
    dot.hidden = !fresh;
    dot.title = fresh ? "New since you last looked" : "";
    tm.textContent = since(a.ts);
    const q = qById(qid);
    fillClamp(
      k.text,
      (compact ? "c:" : "a:") + qid + ":" + a.cid,
      a.text,
      `Answer from ${who}`,
      q ? `${q.id}: ${q.text}` : "",
    );
    k.tradeoff.textContent = a.tradeoff || "";
    k.tradeoff.hidden = !a.tradeoff || compact;
    k.basis.hidden = !a.basis || compact;
    if (!k.basis.hidden) setRich(k.basisBody, a.basis);
    k.edited.textContent = a.editedAfter
      ? `Edited after ${a.editedAfter} vote${a.editedAfter > 1 ? "s" : ""}`
      : "";
    k.edited.hidden = !a.editedAfter;
    const opt = a.pick && optionsOf(q).find((o) => o.id === a.pick && !o.other);
    k.pick = a.pick;
    k.pickTxt.textContent = pickedText(q, a);
    k.pickChip.hidden = !k.pickTxt.textContent;
    k.pickThumb.hidden = !opt?.image;
    if (opt?.image && k.pickImg._src !== opt.image) {
      k.pickImg._src = opt.image;
      k.pickImg.src = assetUrl(opt.image);
    }
    if (opt?.image) k.pickThumb.setAttribute("aria-label", `View larger: ${opt.label}`);
    fillAtts(k.attRow, a.att, `${who}'s answer${q ? ` on ${q.id}` : ""}`);
    k.text.hidden = !a.text;
    const chosen = bot && claudeHidden(qid) ? claudeChosen(a, qid, lead ? a.cid : "") : "";
    k.why.textContent = chosen ? `Shown because it is ${chosen}` : "";
    k.why.hidden = !chosen;
    const cites = (a.cites || []).filter((id) =>
      (Core.state.research?.[qid] || []).some((x) => x.id === id),
    );
    const cKey = cites.join(",") + (compact ? "c" : "");
    if (k.cKey !== cKey) {
      k.cKey = cKey;
      k.citeRow.replaceChildren(
        ...cites.map((id) => {
          const x = (Core.state.research[qid] || []).find((r) => r.id === id);
          const li2 = E("li");
          const b = btn("vf-citechip");
          const name = `${kindLabel(x.kind)} ${id}`;
          b.append(icon("cite"), E("span", null, name));
          b.setAttribute("aria-label", `Cites ${name}: show it in the Claude thread`);
          b.onclick = () => ctx.fn.showResult(qid, id);
          li2.append(b);
          return li2;
        }),
      );
    }
    k.citeRow.hidden = !cites.length;
    li.classList.toggle("vf-mine", isMe(a.cid));
    li.classList.toggle("vf-bot", bot);
    li.classList.toggle("vf-lead", !!lead && s.voting && !isLocked);
    li.classList.toggle("vf-pinned", isLocked);
    const votes = a.votes || [];
    const ro = readOnly(q);
    const gather = q?.purpose === "gather";
    k.mine = votes.includes(me.cid);
    k.other = !!a.other;
    k.vote.hidden = !s.voting || (isChoice(q) && !k.other) || gather;
    k.vote.classList.toggle("vf-vote-back", k.other);
    k.reacts.hidden = !gather || !!a.option;
    if (gather) {
      const mineR = Core.myReactions(qid, k.ref);
      for (const b of k.reactBtns) {
        const r = b.dataset.r;
        const n = a.reactions?.[r] || 0;
        b.lastChild.textContent = n ? String(n) : "";
        b.setAttribute("aria-pressed", String(mineR.includes(r)));
        b.disabled = isMe(a.cid) || ro;
        b.setAttribute("aria-label", `${b._label}: ${n}`);
        b.title = isMe(a.cid) ? "Your answer" : b._label;
      }
    }
    k.vote.children[1].textContent = String(votes.length);
    const named = s.showNames ? votes.filter(Boolean) : [];
    const vKey = named.join(",");
    if (k.vKey !== vKey) {
      k.vKey = vKey;
      avStack(
        k.voters,
        named.map((c) => ({ cid: c, name: nameOf(c) })),
        3,
        AV.s,
      );
    }
    k.vote.setAttribute("aria-pressed", String(k.mine));
    k.vote.disabled = isMe(a.cid) || locked || ro;
    k.vote.title = isMe(a.cid)
      ? "Your answer"
      : ro
        ? "This round went to Claude"
        : k.other
          ? k.mine
            ? "Stop backing this option"
            : q?.format === "choice"
              ? "Back this option: it becomes your pick"
              : "Back this option"
          : k.mine
            ? "Remove your vote"
            : "Vote for this answer";
    const voterNames = named.length ? `: ${names(named.map((c) => ({ name: nameOf(c) })))}` : "";
    const noun = k.other ? "backer" : "vote";
    k.vote.setAttribute(
      "aria-label",
      `${k.other && !isMe(a.cid) ? (k.mine ? "Backing this option. " : "Back this option. ") : ""}${plural(votes.length, noun)}${k.mine ? ", including you" : ""}${voterNames}`,
    );
    li.setAttribute(
      "aria-label",
      `${who}${tagTxt ? ", " + tagTxt.toLowerCase() : ""}, ${plural(votes.length, noun)}`,
    );
    if (k.goWith) {
      k.goWith.hidden =
        !s.voting ||
        locked ||
        ro ||
        isMe(a.cid) ||
        !answerLine(myRec(qid)) ||
        isChoice(q) ||
        gather;
      k.lockThis.hidden =
        locked ||
        !Core.canModerate() ||
        (isChoice(q) && q.format !== "confirm" && !k.other) ||
        gather ||
        q?.purpose === "poll";
      const dis = Core.disagreementsOn(qid, k.ref);
      const shut = locked && !(q && roundStatus(roundOf(q)) === "closed");
      k.myDis = dis.find((d) => d.cid && isMe(d.cid)) || null;
      k.disBtn.hidden =
        q?.purpose !== "decide" || isMe(a.cid) || shut || ro || !!Core.state.youRemoved;
      k.disBtn.textContent = k.myDis ? "Change why I disagree" : "Disagree";
      if (k.disBtn.hidden) k.disForm.hidden = true;
      const dKey = JSON.stringify(dis.map((d) => [d.cid, d.name, d.reason]));
      if (k.disList._k !== dKey) {
        k.disList._k = dKey;
        k.disList.replaceChildren(
          ...dis.map((d) => {
            const li2 = E("li", "vf-dis");
            const mineD = !!d.cid && isMe(d.cid);
            li2.append(
              E(
                "span",
                "vf-dis-who",
                mineD ? "You disagree:" : `${d.cid ? disp(d.name) : "Someone"} disagrees:`,
              ),
              E("span", "vf-dis-why", d.reason),
            );
            if (mineD && !ro && !shut) {
              const back = btn("vf-lbtn vf-dis-back", "Take back");
              back.setAttribute("aria-label", "Take back your disagreement");
              back.onclick = () =>
                Core.disagree(qid, k.ref, "", false)
                  .then(() => flash("Disagreement taken back."))
                  .catch(fail);
              li2.append(back);
            }
            return li2;
          }),
        );
      }
      k.disList.hidden = !dis.length;
      const n = agreeing(a);
      const total = Core.state.presence.length;
      k.agree.textContent = s.signoff && !locked ? `${n} of ${total} agree` : "";
      k.agree.classList.toggle("vf-agree-all", n === total);
    }
  }

  Object.assign(ctx.dom, { cForm, ta, attachBtn, upStrip, citePop, citeList });
  Object.assign(ctx.fn, {
    closeSheet,
    focusAnswer,
    renderComposer,
    renderCite,
    buildCard,
    fillCard,
    keptComment,
    earlyOf,
    sentEarly,
    earlyWaits,
  });
}
