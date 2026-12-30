import { AV, resetFor, sync } from "./dom.js";
import { icon } from "./icons.js";

export function initAnswersPane(ctx) {
  const {
    Core,
    E,
    ui,
    on,
    btn,
    claudeAv,
    Kit,
    showMore,
    isMe,
    isChoice,
    openSugs,
    ordered,
    leadOf,
    claudeHidden,
    claudeChosen,
    resultsWait,
    byVotes,
    votesOf,
    agreeing,
    disp,
    youOr,
    since,
    av,
    clampBox,
    fillClamp,
    attRowEl,
    fillAtts,
    attWaits,
    attExtra,
    flash,
    fail,
    guarded,
  } = ctx;

  const lockBox = E("section", "vf-lock");
  lockBox.setAttribute("aria-label", "Locked answer");
  const lockTop = E("div", "vf-lock-top");
  const lockBadge = E("span", "vf-lock-badge");
  lockBadge.append(icon("lock"), E("span", null, "Locked"));
  const lockBy = E("span", "vf-meta");
  const unlockBtn = btn("vf-btn vf-btn-ghost vf-btn-sm", "Unlock");
  const editBtn = btn("vf-btn vf-btn-ghost vf-btn-sm", "Edit");
  lockTop.append(lockBadge, lockBy, E("span", "vf-spacer"), editBtn, unlockBtn);
  const lockText = clampBox("vf-lock-text");
  const lockAtts = E("ul", "vf-reflist vf-attlist");
  lockAtts.setAttribute("aria-label", "Attachments");
  lockAtts.hidden = true;
  const lockFrom = E("div", "vf-lock-from");
  const editForm = E("form", "vf-edit");
  editForm.hidden = true;
  const editTa = E("textarea", "vf-ta");
  editTa.rows = 3;
  editTa.setAttribute("aria-label", "Locked answer text");
  editTa.maxLength = 2000;
  const editRow = E("div", "vf-crow");
  const editCancel = btn("vf-btn vf-btn-ghost", "Cancel");
  const editSave = E("button", "vf-btn vf-btn-primary", "Save locked answer");
  editSave.type = "submit";
  const editK = Kit.composer(editTa, {
    send: () => editForm.requestSubmit(),
    escape: () => editCancel.click(),
    mentions: true,
    verb: "save",
  });
  editRow.append(
    editK.count,
    E("span", "vf-hint", "The question stays locked"),
    editK.hint,
    editCancel,
    editSave,
  );
  editForm.append(editTa, editRow);

  const sugHead = E("div", "vf-subhead");
  const sugTitle = E("h2", "vf-h2");
  const sugBtn = btn("vf-btn vf-btn-ghost vf-btn-sm", "Suggest a change");
  sugHead.append(sugTitle, sugBtn);
  const sugForm = E("form", "vf-sugform");
  sugForm.hidden = true;
  const sugTa = E("textarea", "vf-ta");
  sugTa.rows = 3;
  sugTa.placeholder = "Your suggested answer";
  sugTa.setAttribute("aria-label", "Suggested answer");
  sugTa.maxLength = 2000;
  const sugNote = E("input", "vf-input");
  sugNote.maxLength = 200;
  sugNote.placeholder = "Why? (optional)";
  sugNote.setAttribute("aria-label", "Note for the host");
  const sugRow = E("div", "vf-crow");
  const sugCancel = btn("vf-btn vf-btn-ghost", "Cancel");
  const sugSend = E("button", "vf-btn vf-btn-primary", "Send suggestion");
  sugSend.type = "submit";
  const sugK = Kit.composer(sugTa, {
    send: () => sugForm.requestSubmit(),
    escape: () => sugCancel.click(),
    mentions: true,
    draftKey: () => "sug:" + ui.cur,
  });
  const sugNoteK = Kit.composer(sugNote, {
    escape: () => sugCancel.click(),
    mentions: true,
    draftKey: () => "sugn:" + ui.cur,
  });
  sugRow.append(
    sugK.count,
    sugNoteK.count,
    E("span", "vf-hint", "The host or a leader decides"),
    sugK.hint,
    sugCancel,
    sugSend,
  );
  sugForm.append(sugTa, sugNote, sugRow);
  const sList = E("ul", "vf-slist");
  sList.setAttribute("role", "list");
  const sugMore = showMore("sugs", 10);
  lockBox.append(
    lockTop,
    lockText,
    lockAtts,
    lockFrom,
    editForm,
    sugHead,
    sugForm,
    sList,
    sugMore.foot,
  );

  const ansHead = E("div", "vf-anshead");
  const ansTitle = E("h2", "vf-h2", "Answers");
  const ansCount = E("span", "vf-meta");
  const agreeTxt = E("span", "vf-agree");
  const lockBtn = btn("vf-btn vf-btn-brass vf-btn-sm", "Lock top answer");
  ansHead.append(ansTitle, ansCount, E("span", "vf-spacer"), agreeTxt, lockBtn);
  const claudeBar = btn("vf-claudebar");
  claudeBar.append(claudeAv(20), E("span", "vf-claudebar-t"), E("span", "vf-claudebar-n"));
  claudeBar.onclick = () => {
    ui.revealed.add(ui.cur);
    ctx.fn.render();
  };
  const aList = E("ul", "vf-alist");
  aList.setAttribute("role", "list");
  const aEmpty = E("p", "vf-empty", "No answers yet. Yours can be the first.");
  const closedBox = E("section", "vf-closed");
  closedBox.setAttribute("aria-label", "Suggestions closed by unlock");
  const closedList = E("ul", "vf-slist");
  closedList.setAttribute("role", "list");
  closedBox.append(E("h2", "vf-h2", "Suggestions closed by unlock"), closedList);
  const ansPane = E("section", "vf-anspane");
  ansPane.setAttribute("aria-label", "Answers");
  ansPane.id = "vf-anspane";
  const ansMore = showMore("ans", 12, { all: true });
  ansPane.append(lockBox, ansHead, claudeBar, aList, ansMore.foot, aEmpty, closedBox);

  lockBtn.onclick = () => {
    if (lockBtn.getAttribute("aria-disabled") === "true") return flash(lockBtn.title);
    ctx.fn.lockTopAnswer();
  };
  unlockBtn.onclick = guarded(
    () => {
      const n = openSugs(ui.cur).length;
      return {
        title: `Unlock ${ui.cur}?`,
        ok: "Unlock",
        body: `The decided answer opens up again and people can vote and answer.${n ? ` ${n} open suggestion${n > 1 ? "s" : ""} will be closed: kept and shown, but no longer open.` : ""} Questions that build on this one are flagged for review.`,
      };
    },
    () =>
      Core.unlock(ui.cur)
        .then((r) => {
          const bits = [
            r.closed ? `${r.closed} open suggestion${r.closed > 1 ? "s" : ""} kept as closed` : "",
            r.flagged?.length ? `${r.flagged.join(", ")} flagged for review` : "",
          ].filter(Boolean);
          flash(`Unlocked.${bits.length ? " " + bits.join("; ") + "." : ""}`);
        })
        .catch(fail),
  );
  const openEdit = (from, text) => {
    ui.editFrom = from;
    editTa.value = text;
    editForm.hidden = false;
    Kit.grow(editTa);
    editTa.focus();
  };
  const closeEdit = () => {
    editForm.hidden = true;
    ui.editFrom = null;
  };
  const closeSug = () => {
    ui.suggestOpen = false;
    sugForm.hidden = true;
  };
  editBtn.onclick = () => openEdit(null, Core.lockOf(ui.cur)?.text || "");
  editCancel.onclick = closeEdit;
  editForm.onsubmit = (e) => {
    e.preventDefault();
    const text = editTa.value.trim();
    if (!text) return;
    editSave.disabled = true;
    Core.lockEdit(ui.cur, text, ui.editFrom || undefined)
      .then(closeEdit)
      .catch(fail)
      .finally(() => {
        editSave.disabled = false;
      });
  };
  on(editTa, "input", () => Core.setTyping());
  sugBtn.onclick = () => {
    ui.suggestOpen = true;
    sugForm.hidden = false;
    sugTa.value ||= Core.lockOf(ui.cur)?.text || "";
    Kit.grow(sugTa);
    sugTa.focus();
  };
  sugCancel.onclick = closeSug;
  on(sugTa, "input", () => Core.setTyping());
  sugForm.onsubmit = (e) => {
    e.preventDefault();
    const { sugSlot } = ctx.slots;
    const text = sugTa.value.trim();
    const qid = ui.cur;
    if (!text || attWaits(sugSlot)) return;
    sugSend.disabled = true;
    const ex = attExtra(sugSlot);
    Core.suggest(qid, text, sugNote.value.trim(), ex)
      .then(() => {
        Kit.sent(sugTa, "sug:" + qid);
        Kit.sent(sugNote, "sugn:" + qid);
        sugSlot.sent(ex);
        closeSug();
        flash("Suggestion sent.");
      })
      .catch(fail)
      .finally(() => {
        sugSend.disabled = false;
      });
  };

  function renderAnswersPane(S, q, { mod, here, hereTxt, gone }) {
    if (!q) {
      ansCount.textContent = "";
      aEmpty.hidden = true;
      lockBox.hidden = true;
      lockBtn.hidden = true;
      closedBox.hidden = true;
      ansPane.hidden = true;
      claudeBar.hidden = true;
      return;
    }
    const me = Core.me;
    const s = S.settings;
    const lk = Core.lockOf(q.id);
    ansPane.hidden = false;
    lockBox.hidden = !lk;
    if (lk) {
      lockBy.textContent = `by ${disp(lk.by)}, ${since(lk.ts)}${lk.edited ? ", edited" : ""}`;
      const lname =
        lk.name === "Claude" && String(lk.answerCid).startsWith("claude")
          ? "Claude"
          : disp(lk.name);
      fillClamp(
        lockText,
        "l:" + q.id,
        lk.poll ? "The poll is closed. The counts are final." : lk.text,
        lk.poll ? "Closed poll" : "Locked answer",
        `${q.id}: ${q.text}`,
      );
      lockText.hidden = !lk.poll && !lk.text && !!lk.att;
      fillAtts(lockAtts, lk.poll ? [] : lk.att, `Locked answer on ${q.id}`);
      const lkey = lk.poll ? "poll" : lk.answerCid + "|" + lname + "|" + lk.hostEdited;
      if (lockFrom._k !== lkey) {
        lockFrom._k = lkey;
        lockFrom.replaceChildren(
          ...(lk.poll
            ? []
            : [
                lname === "Claude" ? claudeAv(AV.s) : av(lk.answerCid, lk.name, AV.s, true),
                E(
                  "span",
                  null,
                  `Answer from ${lname}${lk.hostEdited ? ", edited by the host" : ""}`,
                ),
              ]),
        );
      }
      lockFrom.hidden = !!lk.poll;
      unlockBtn.hidden = !mod;
      editBtn.hidden = !mod || !!lk.poll;
      if (!mod) editForm.hidden = true;
      const sugs = openSugs(q.id).sort((a, b) => b.votes.length - a.votes.length || a.ts - b.ts);
      sugTitle.textContent = sugs.length ? `Suggestions (${sugs.length})` : "Suggestions";
      sugBtn.hidden = mod || ui.suggestOpen || (!!S.ended && !me.isOwner) || !!S.youRemoved;
      sync(
        sList,
        sugMore.page(sugs, sList, "sugs:" + q.id),
        (x) => x.id,
        (x) => {
          const li = E("li", "vf-sug");
          const head = E("div", "vf-card-head");
          head.append(
            E("span", "vf-card-av"),
            E("span", "vf-card-name"),
            E("span", "vf-card-time"),
          );
          const text = clampBox();
          const note = E("p", "vf-sug-note");
          const foot = E("div", "vf-card-foot");
          const vote = btn("vf-vote");
          vote.append(icon("thumb"), E("span", "vf-vote-n"));
          const use = btn("vf-btn vf-btn-brass vf-btn-sm", "Use this");
          const edit = btn("vf-btn vf-btn-ghost vf-btn-sm", "Edit in");
          const dismiss = btn("vf-btn vf-btn-ghost vf-btn-sm", "Dismiss");
          foot.append(vote, E("span", "vf-spacer"), use, edit, dismiss);
          const att = attRowEl();
          li.append(head, text, note, att, foot);
          li._k = { head, text, note, att, vote, use, edit, dismiss };
          vote.onclick = () => Core.vote(ui.cur, x.id, !li._mine).catch(fail);
          use.onclick = () =>
            Core.useSuggestion(ui.cur, x.id)
              .then(() => flash("Locked answer replaced."))
              .catch(fail);
          dismiss.onclick = () => Core.dismissSuggestion(ui.cur, x.id).catch(fail);
          edit.onclick = () => {
            openEdit(x.id, `${Core.lockOf(ui.cur)?.text || ""}\n\n${li._text}`);
            editTa.setSelectionRange(editTa.value.length, editTa.value.length);
          };
          return li;
        },
        (li, x) => {
          const k = li._k;
          const [avBox, nm, tm] = k.head.children;
          const key = x.cid + "|" + disp(x.name);
          if (li._av !== key) {
            avBox.replaceChildren(av(x.cid, x.name, AV.m, true));
            li._av = key;
          }
          nm.textContent = youOr(x.cid, x.name);
          tm.textContent = since(x.ts);
          fillClamp(
            k.text,
            "s:" + x.id,
            x.text,
            `Suggestion from ${disp(x.name)}`,
            `${q.id}: ${q.text}`,
          );
          li._text = x.text;
          k.note.textContent = x.note ? `“${x.note}”` : "";
          k.note.hidden = !x.note;
          fillAtts(k.att, x.att, `Suggestion from ${disp(x.name)}`);
          li._mine = x.votes.includes(me.cid);
          k.vote.hidden = !s.voting;
          k.vote.lastChild.textContent = String(x.votes.length);
          k.vote.setAttribute("aria-pressed", String(li._mine));
          k.vote.disabled = isMe(x.cid);
          k.vote.title = isMe(x.cid) ? "Your suggestion" : "Vote for this suggestion";
          k.use.hidden = k.edit.hidden = !mod || !!lk.poll;
          k.dismiss.hidden = !mod;
        },
      );
      sList.hidden = sugs.length === 0;
      sugHead.hidden = mod && sugs.length === 0;
    }

    const lead = leadOf(q.id);
    const all = ordered(q.id);
    const hideOn = claudeHidden(q.id);
    const pw = resultsWait(q);
    const waitingC = all.filter(
      (a) =>
        (a.claude && (pw || (hideOn && !claudeChosen(a, q.id, lead)))) ||
        (pw && !a.claude && !isMe(a.cid)),
    );
    const ans = all.filter((a) => !waitingC.includes(a));
    const nC = waitingC.filter((a) => a.claude).length;
    const nP = waitingC.length - nC;
    claudeBar.hidden = !waitingC.length || (pw && q.purpose === "poll");
    claudeBar.children[1].textContent = nP
      ? `Show answers (${waitingC.length})`
      : `Show Claude's take (${nC})`;
    claudeBar.children[2].textContent = "Answer or vote first to see them without asking";
    claudeBar.setAttribute(
      "aria-label",
      nP
        ? `Show the answers so far: ${waitingC.length}. They show by themselves once you answer or vote.`
        : `Show Claude's take: ${nC} card${nC === 1 ? "" : "s"}. They show by themselves once you answer or vote.`,
    );
    ansTitle.textContent = lk ? "All answers" : "Answers";
    const joinedN = Math.max(
      Object.keys(S.people || {}).filter((p) => !gone.includes(p)).length,
      here.length,
    );
    const answeredN = all.filter((a) => !a.claude).length;
    ansCount.textContent = `${answeredN} of ${joinedN} answered, ${hereTxt}`;
    const closed = lk ? [] : Core.suggestionsFor(q.id).filter((x) => x.status === "closed");
    closedBox.hidden = !closed.length;
    resetFor(closedList, q.id);
    sync(
      closedList,
      closed,
      (x) => x.id,
      () => {
        const li = E("li", "vf-sug vf-sug-closed");
        li.append(E("div", "vf-card-head"), E("p", "vf-closed-txt"));
        li.firstChild.append(
          E("span", "vf-card-name"),
          E("span", "vf-tag", "Closed by unlock"),
          E("span", "vf-card-time"),
        );
        return li;
      },
      (li, x) => {
        const [nm, , tm] = li.firstChild.children;
        nm.textContent = disp(x.name);
        tm.textContent = since(x.ts);
        li.lastChild.textContent = x.text;
      },
    );
    resetFor(aList, q.id);
    sync(
      aList,
      ansMore.page(ans, aList, "ans:" + q.id),
      (a) => a.ref || a.cid,
      () => ctx.fn.buildCard(false),
      (li, a) => ctx.fn.fillCard(li, a, q.id, a.cid === lead, false),
    );
    aList.classList.toggle("vf-alist-locked", !!lk);
    aEmpty.hidden = ans.length > 0 || (waitingC.length > 0 && !claudeBar.hidden);
    aEmpty.textContent = waitingC.length
      ? "Pick one to see what others said."
      : isChoice(q)
        ? "No comments yet."
        : "No answers yet. Yours can be the first.";
    const lockable = Core.answersFor(q.id).filter((a) => !waitingC.includes(a));
    const poll = q.purpose === "poll";
    lockBtn.hidden =
      !mod ||
      !!lk ||
      (!lockable.length && !poll) ||
      q.purpose === "gather" ||
      (poll && !me.isOwner);
    lockBtn.textContent = poll ? "Close poll" : isChoice(q) ? "Lock top pick" : "Lock top answer";
    const topA = byVotes(lockable)[0];
    const anyVotes = lockable.some((a) => votesOf(a) > 0);
    const agreeN = topA ? agreeing(topA) : 0;
    const blocked = s.signoff && topA && agreeN < here.length;
    lockBtn.setAttribute("aria-disabled", String(!poll && (!anyVotes || !!blocked)));
    lockBtn.title = poll
      ? "Freeze the counts; no answer is chosen"
      : anyVotes
        ? blocked
          ? "Everyone here has to vote for it first"
          : "Freeze the most voted answer"
        : "No answer has a vote yet. Vote first, or use Lock this one on a card to pick one yourself.";
    agreeTxt.textContent =
      s.signoff && !lk && topA && !poll ? `${agreeN} of ${here.length} agree` : "";
    agreeTxt.classList.toggle("vf-agree-all", !!topA && agreeN === here.length);
  }

  Object.assign(ctx.dom, { ansPane, lockBtn, aList, editForm, sugForm, sugTa, sugRow });
  Object.assign(ctx.fn, { renderAnswersPane });
}
