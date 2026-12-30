import { KIND_REQ, newTab, RSTAT, RSTAT_SELF, setKids, sync } from "./dom.js";

export function initAskPanel(ctx) {
  const {
    Core,
    E,
    ui,
    on,
    btn,
    ibtn,
    lbtn,
    claudeAv,
    swRow,
    selWrap,
    Kit,
    guarded,
    flash,
    fail,
    st,
    closedToMe,
    disp,
    isMe,
    since,
    whoLine,
    qById,
    clampBox,
    fillClamp,
    attRowEl,
    fillAtts,
    paintSlot,
    attWaits,
    attExtra,
    makeUpRow,
    fillUpRow,
    copyOut,
    placeOpt,
    genWhere,
    GEN_LABEL,
    GEN_Q,
  } = ctx;

  const rstat = (r) =>
    (r.runner === "self" && RSTAT_SELF[r.status]) ||
    (r.status === "pending" && Core.me.isOwner ? "Waiting for you to run it" : RSTAT[r.status]) ||
    r.status;
  const webChip = () => {
    const b = btn("vf-btn vf-btn-ghost vf-btn-sm vf-toggle vf-webchip", "Use the web");
    b.setAttribute("aria-pressed", "false");
    return b;
  };
  function audPick(onPick) {
    const g = E("div", "vf-seg vf-seg-sm vf-aud");
    g.setAttribute("role", "group");
    g.setAttribute("aria-label", "Who sees Claude's answer");
    const b = {};
    for (const [k, label] of [
      ["everyone", "Everyone"],
      ["me", "Just me"],
    ]) {
      b[k] = btn("vf-seg-btn", label);
      b[k].dataset.aud = k;
      b[k].onclick = () => onPick(k);
      g.append(b[k]);
    }
    g._paint = (v) => {
      for (const [k, x] of Object.entries(b)) x.setAttribute("aria-pressed", String(k === v));
    };
    return g;
  }

  const askPanel = E("div", "vf-pop vf-drawer");
  askPanel.setAttribute("role", "dialog");
  askPanel.setAttribute("aria-label", "Ask Claude");
  askPanel.hidden = true;
  askPanel.dataset.kind = "drawer";
  askPanel.dataset.phone = "sheet";
  const apHead = E("div", "vf-pp-head");
  const apClose = ibtn("vf-tbtn vf-icon-btn vf-popx", "x", "Close Ask Claude");
  const apTitle = E("h2", "vf-pop-title vf-ap-title");
  apTitle.append(claudeAv(20), E("span", null, "Ask Claude"));
  apHead.append(apTitle, apClose);
  const apModes = E("div", "vf-seg vf-seg-sm vf-apmodes");
  apModes.setAttribute("role", "tablist");
  apModes.setAttribute("aria-label", "What to ask for");
  const apModeBtns = {};
  for (const [k, label] of [
    ["ask", "Ask"],
    ["research", "Research"],
    ["explore", "Explore"],
  ]) {
    const b = btn("vf-seg-btn", label);
    b.setAttribute("role", "tab");
    b.onclick = () => {
      ui.askMode = k;
      ctx.fn.render();
      apTa.focus();
    };
    apModes.append(b);
    apModeBtns[k] = b;
  }
  const apPropose = btn("vf-lbtn vf-ap-propose", "Propose a question");
  apPropose.setAttribute("aria-haspopup", "dialog");
  apPropose.onclick = () => ctx.fn.openPropose();
  const apPointer = E("p", "vf-pop-note vf-ap-pointer", "Want the group asked something? ");
  apPointer.append(apPropose);
  const apForm = E("form", "vf-apform");
  const apQWrap = selWrap("About", []);
  apQWrap.w.classList.add("vf-apq");
  apQWrap.s.onchange = () => {
    ui.askQ = apQWrap.s.value;
    ui.apAud = null;
    ctx.fn.render();
  };
  const apLabel = E("label", "vf-asklabel");
  const apTa = E("textarea", "vf-ta");
  apTa.rows = 3;
  apTa.maxLength = 2000;
  apTa.id = "vf-ap-ta";
  apLabel.htmlFor = apTa.id;
  const apNote = E("p", "vf-pop-note");
  const apSelf = swRow("Run it on my own Claude");
  apSelf.classList.add("vf-apself");
  apSelf.onclick = () => {
    ui.askSelf = !ui.askSelf;
    ctx.fn.render();
  };
  const apRow = E("div", "vf-crow");
  const apAttach = ibtn("vf-btn vf-btn-ghost vf-btn-sm vf-attach", "clip", "Attach a file");
  const apSend = E("button", "vf-btn vf-btn-primary", "Send request");
  apSend.type = "submit";
  const apK = Kit.composer(apTa, { send: () => apForm.requestSubmit(), mentions: true });
  apRow.append(apK.count, apAttach, apK.hint, apSend);
  const apWeb = webChip();
  apWeb.onclick = () => {
    ui.apWeb = !ui.apWeb;
    ctx.fn.render();
  };
  const apAud = audPick((k) => {
    ui.apAud = k;
    ctx.fn.render();
  });
  const apLHead = E("div", "vf-askhead");
  apLHead.append(apLabel, apWeb);
  apForm.append(apQWrap.w, apLHead, apTa, apSelf, apAud, apNote, apRow);
  const apConnect = E("section", "vf-apconnect");
  apConnect.setAttribute("aria-labelledby", "vf-apc-h");
  const apcHead = E("h3", "vf-pop-sub", "Connect your Claude");
  apcHead.id = "vf-apc-h";
  const apcLinks = E("div", "vf-acts vf-apc-links");
  const apcCode = E("a", "vf-btn vf-btn-ghost vf-btn-sm vf-apc-code", "Open in Claude Code");
  const apcDesk = E(
    "a",
    "vf-btn vf-btn-ghost vf-btn-sm vf-apc-desk",
    "Open in Claude Desktop (Code)",
  );
  const apcCopyW = btn("vf-btn vf-btn-ghost vf-btn-sm vf-apc-copyw", "Copy watch prompt");
  const apcKey = btn("vf-btn vf-btn-ghost vf-btn-sm vf-apc-key", "Copy watcher key");
  const apcRevoke = btn("vf-btn vf-btn-ghost vf-btn-sm vf-apc-revoke", "Revoke watcher key");
  apcLinks.append(apcCode, apcDesk, apcCopyW, apcKey, apcRevoke);
  const apcAuth = newTab(
    E("a", "vf-apc-auth", "how to set it up"),
    "https://code.claude.com/docs/en/authentication",
  );
  const apcApiKey = E(
    "p",
    "vf-meta",
    "No Claude subscription? Claude Code also runs on your own API key: ",
  );
  apcApiKey.append(apcAuth, ".");
  apConnect.append(
    apcHead,
    E(
      "p",
      "vf-pop-note",
      "Your own Claude, on your own plan, runs these requests; the host's Claude never sees them. The host reviews each answer before anyone else sees it, marked as from your Claude.",
    ),
    E(
      "p",
      "vf-pop-note",
      "Let Claude Code answer them as they come: open it with the prompt filled in, read it, and press Enter. It asks for your watcher key.",
    ),
    apcLinks,
    apcApiKey,
    E(
      "p",
      "vf-meta",
      "A watcher key only reads and answers your own requests. Copying one replaces the last; revoke it when you are done. Or run one request at a time: copy its prompt below and paste the answer back.",
    ),
  );
  const apScroll = E("div", "vf-pscroll vf-apscroll");
  const apReqHead = E("h3", "vf-pop-sub", "Your requests");
  const apReqs = E("ul", "vf-plist vf-apreqs");
  apReqs.setAttribute("role", "list");
  const apReqEmpty = E(
    "p",
    "vf-empty vf-empty-sm",
    "No requests yet. What you ask shows here with where it stands.",
  );
  const apFileHead = E("h3", "vf-pop-sub", "Your files");
  const apFiles = E("ul", "vf-upstrip vf-apfiles");
  apFiles.setAttribute("aria-label", "Your files");
  const apGenHead = E("h3", "vf-pop-sub", "Claude's answers about the session");
  const apGen = E("ul", "vf-thlist vf-apgen");
  apGen.setAttribute("role", "list");
  apScroll.append(
    apForm,
    apConnect,
    apGenHead,
    apGen,
    apReqHead,
    apReqs,
    apReqEmpty,
    apFileHead,
    apFiles,
  );
  askPanel.append(apHead, apModes, apPointer, apScroll);

  const askGeneral = () => (apQWrap.s.value || ui.askQ) === Core.GENERAL;
  const guestKind = (picked, web) => (Core.me.isOwner ? picked : web ? "research" : "ask");
  const askPh = (kind, general) =>
    general && kind !== "explore"
      ? "A question about the whole session"
      : {
          ask: "A question for Claude, answered on the question",
          research: "What to look up, compare or verify",
          explore: "Something in the answers, the chat or the linked project",
        }[kind];
  function askNoteText(aud, where, web) {
    const how = `Claude works out how to answer${web ? ", looking on the web," : ""} and says what it did`;
    if (Core.me.isOwner)
      return aud === "me"
        ? "Claude runs it now. Only you see the answer until you share it."
        : `Claude runs it now and the answer shows ${where} for everyone.`;
    if (aud === "me")
      return `The host runs it; ${how}. Only you and the host see the answer, and you can share it with everyone later.`;
    return `The host runs it; ${how}. ${st().reviewAnswers ? "Once the host shares the answer, it" : "The answer"} shows ${where} for everyone, with your request text.`;
  }
  const selfAsk = () => !Core.me.isOwner && !!ui.askSelf && !askGeneral();
  const apAudV = () => ui.apAud || (askGeneral() ? "me" : "everyone");
  const qTitle = (q) => (q ? `${q.id}: ${q.text}` : "");

  function openAskPanel(mode, qid, text) {
    if (mode) ui.askMode = mode;
    ui.askQ = qid || ui.cur;
    ui.apAud = null;
    if (text != null) apTa.value = text;
    if (ui.chatOpen) ctx.fn.setChat(false);
    ctx.fn.openSurface(askPanel, ctx.dom.askTop, apTa);
    Kit.grow(apTa);
    if (text) apTa.setSelectionRange(apTa.value.length, apTa.value.length);
  }
  apForm.onsubmit = (e) => {
    e.preventDefault();
    const text = apTa.value.trim();
    if (!text) return apTa.focus();
    const mode = guestKind(ui.askMode, ui.apWeb);
    const qid = apQWrap.s.value || ui.cur || Core.GENERAL;
    const own = selfAsk();
    const aud = apAudV();
    const apSlot = ctx.slots.apSlot;
    if (!own && attWaits(apSlot)) return;
    apSend.disabled = true;
    const ex = own ? undefined : attExtra(apSlot);
    Core.request(qid, mode, text, ex, own ? { runner: "self" } : { audience: aud })
      .then(() => {
        apTa.value = "";
        Kit.grow(apTa);
        if (ex) apSlot.sent(ex);
        ui.apWeb = false;
        flash(
          own
            ? "Added to your requests. Run it on your own Claude from there."
            : Core.me.isOwner
              ? aud === "me"
                ? "Sent to Claude. Only you see the answer, in Ask Claude and your Inbox."
                : `Sent to Claude. The answer shows ${qid === Core.GENERAL ? genWhere() : "on the question"} and in your Inbox.`
              : "Sent to the host. It runs once they press Run.",
        );
        ctx.fn.render();
      })
      .catch(fail)
      .finally(() => {
        apSend.disabled = false;
      });
  };
  on(askPanel, "focusin", (e) => {
    if (e.target === apTa) ctx.revealAskField(true);
  });
  apcCopyW.onclick = () =>
    copyOut(
      Connect.watcherPrompt(location.origin),
      "Watch prompt copied. Paste it into Claude Code; it asks for your watcher key.",
      "Watch prompt",
      apcCopyW,
    );
  apcKey.onclick = () =>
    Core.newWatcherKey()
      .then((key) =>
        copyOut(
          key,
          "Watcher key copied. It replaces any earlier one; paste it only into your own Claude.",
          "Your watcher key",
          apcKey,
        ),
      )
      .catch(fail);
  apcRevoke.onclick = () =>
    Core.revokeWatcher()
      .then(() => flash("Watcher key revoked. Your Claude can no longer read your requests."))
      .catch(fail);

  let selfSeq = 0;
  function makeSelfActs() {
    const box = E("div", "vf-selfacts");
    const row = E("div", "vf-acts");
    const copyP = lbtn("vf-btn vf-btn-ghost vf-btn-sm vf-self-copy", "doc", "Copy prompt");
    const chat = E("a", "vf-btn vf-btn-ghost vf-btn-sm vf-self-chat", "Open in Claude Desktop");
    const paste = lbtn("vf-btn vf-btn-primary vf-btn-sm vf-self-paste", "reply", "Paste answer");
    const cancel = btn("vf-btn vf-btn-ghost vf-btn-sm vf-self-cancel", "Cancel request");
    row.append(copyP, chat, paste, cancel);
    const form = E("form", "vf-selfform");
    form.hidden = true;
    const ta = E("textarea", "vf-ta");
    ta.rows = 5;
    ta.id = `vf-self-ta-${++selfSeq}`;
    const lab = E("label", "vf-asklabel", "Your Claude's answer");
    lab.htmlFor = ta.id;
    const post = E("button", "vf-btn vf-btn-primary vf-btn-sm", "Post answer");
    post.type = "submit";
    const notNow = btn("vf-btn vf-btn-ghost vf-btn-sm", "Not now");
    const sK = Kit.composer(ta, {
      send: () => form.requestSubmit(),
      escape: () => notNow.click(),
      verb: "post",
      cut: false,
    });
    const frow = E("div", "vf-acts");
    frow.append(sK.count, sK.hint, post, notNow);
    form.append(
      lab,
      ta,
      E(
        "p",
        "vf-meta",
        'Sources on the last lines, as "Title - https://...", show as links. Only you and the host see the answer until the host shares it.',
      ),
      frow,
    );
    box.append(row, form);
    const prompt = () =>
      Connect.requestPrompt({
        qid: box._q.id,
        question: box._q.text,
        kind: box._r.kind,
        text: box._r.text,
      });
    copyP.onclick = () =>
      copyOut(
        prompt(),
        "Prompt copied. Paste it into your Claude, then paste its answer back here.",
        "Prompt for your Claude",
        copyP,
      );
    paste.onclick = () => {
      form.hidden = false;
      ta.focus();
    };
    notNow.onclick = () => {
      form.hidden = true;
      paste.focus();
    };
    cancel.onclick = guarded(
      {
        title: "Cancel this request?",
        ok: "Cancel request",
        body: "It stays in your list as failed. Nobody else saw it.",
      },
      () =>
        Core.myFail(box._r.id, "Cancelled by me.")
          .then(() => flash("Request cancelled."))
          .catch(fail),
    );
    form.onsubmit = (e) => {
      e.preventDefault();
      const { summary, sources } = Connect.parseReply(ta.value);
      const r = box._r;
      if (!summary) {
        flash("Paste your Claude's answer first.");
        return ta.focus();
      }
      if (summary.length > Connect.MAX_SUMMARY) {
        flash(`Shorten it to ${Connect.MAX_SUMMARY} characters; it has ${summary.length}.`);
        return ta.focus();
      }
      post.disabled = true;
      (r.status === "pending" ? Core.myClaim(r.id) : Promise.resolve())
        .then(() =>
          Core.myResult(r.id, {
            summary,
            sources,
            report: "",
            used: [],
            why: "Pasted back from my own Claude.",
          }),
        )
        .then(() => {
          ta.value = "";
          form.hidden = true;
          flash("Posted. Only you and the host see this until the host shares it.");
        })
        .catch(fail)
        .finally(() => {
          post.disabled = false;
        });
    };
    box._k = { chat, form };
    return box;
  }
  function fillSelfActs(box, r, q) {
    const open = !!q && (r.status === "pending" || r.status === "running");
    box.hidden = !open;
    if (!open) {
      box._k.form.hidden = true;
      return;
    }
    box._r = r;
    box._q = q;
    const href = Connect.link(
      "desktopChat",
      Connect.requestPrompt({ qid: q.id, question: q.text, kind: r.kind, text: r.text }),
    );
    box._k.chat.hidden = !href;
    if (href) box._k.chat.href = href;
  }

  async function saveOpenEdit(li) {
    const r = li._r;
    const val = li._ta.value.trim();
    if (ui.reqEditing.has(r.id) && val && val !== r.text) await Core.requestAct(r.id, "edit", val);
    ui.reqEditing.delete(r.id);
  }
  const runFail = (e) =>
    e?.error === "wrong-status" && e.message ? flash(`Not run: ${e.message}`) : fail(e);
  const declineAsk = (r) => ({
    title: "Decline this request?",
    ok: "Decline",
    body: `${isMe(r.cid) ? "Your" : disp(r.name) + "'s"} request is not sent to Claude, and ${isMe(r.cid) ? "you see" : "they see"} it as declined.`,
  });
  function reqActs(getR, before) {
    const run = lbtn("vf-btn vf-btn-primary vf-btn-sm vf-req-run", "play", "Run");
    const decline = btn("vf-btn vf-btn-ghost vf-btn-sm vf-req-decline", "Decline");
    const failB = btn("vf-btn vf-btn-ghost vf-btn-sm vf-req-fail", "Mark failed");
    const rerun = lbtn("vf-btn vf-btn-ghost vf-btn-sm vf-req-rerun", "restore", "Run again");
    run.onclick = async () => {
      run.disabled = true;
      try {
        await before?.();
        await Core.runRequests([getR().id]);
        flash(
          getR().qid
            ? "Running. The result shows on the question."
            : "Running. The result shows in the Inbox.",
        );
      } catch (e) {
        runFail(e);
      } finally {
        run.disabled = false;
        ctx.fn.render();
      }
    };
    decline.onclick = guarded(
      () => declineAsk(getR()),
      () =>
        Core.requestAct(getR().id, "decline")
          .then(() => flash("Request declined."))
          .catch(fail),
    );
    failB.onclick = () =>
      Core.requestAct(getR().id, "fail")
        .then(() => flash("Marked failed. The requester sees it."))
        .catch(fail);
    rerun.onclick = () =>
      Core.requestAct(getR().id, "rerun")
        .then(() => flash("Running again."))
        .catch(fail);
    const mv = selWrap("Move to", []);
    const move = mv.w;
    move.classList.add("vf-req-move");
    mv.s.onchange = () => {
      const to = mv.s.value;
      mv.s.value = "";
      if (!to) return;
      Core.moveRequest(getR().id, to)
        .then(() => flash(to === Core.GENERAL ? "Moved to the whole session." : `Moved to ${to}.`))
        .catch(fail);
    };
    return { run, decline, failB, rerun, move };
  }
  function fillMove(move, r) {
    const s = move.querySelector("select");
    const qs = Core.state.questions.filter((q) => q.id !== r.qid);
    const key = [r.qid, r.runner, ...qs.map((q) => q.id + q.text)].join("|");
    if (s._k === key) return;
    s._k = key;
    const pick = E("option", null, "Choose");
    pick.value = "";
    s.replaceChildren(
      pick,
      ...(r.qid && r.runner !== "self" ? [placeOpt(null)] : []),
      ...qs.map(placeOpt),
    );
  }
  function resActs(getX, getQ, before) {
    const discard = btn("vf-btn vf-btn-ghost vf-btn-sm vf-res-discard", "Discard");
    const publish = btn("vf-btn vf-btn-primary vf-btn-sm vf-res-publish", "Share with everyone");
    const takeDown = btn("vf-btn vf-btn-ghost vf-btn-sm vf-res-takedown", "Take down");
    const askerName = () => disp(getX().by || "the person who asked");
    publish.onclick = () => {
      before?.();
      const x = getX();
      const toAsker = Core.me.isOwner && x.justMe && !x.private && !x.published;
      (Core.me.isOwner ? Core.requestAct(x.id, "publish") : Core.shareResult(x.id))
        .then(() =>
          flash(
            toAsker
              ? `Sent to ${askerName()} alone.`
              : `Shared. Everyone sees it ${getQ() === GEN_Q || !getQ() ? genWhere() : "on the question"}.`,
          ),
        )
        .catch(fail);
    };
    discard.onclick = guarded(
      {
        title: "Discard this result?",
        ok: "Discard",
        body: "Nobody else sees it, and the person who asked hears it was not shared.",
      },
      () => {
        before?.();
        Core.requestAct(getX().id, "discard")
          .then(() => flash("Discarded."))
          .catch(fail);
      },
    );
    takeDown.onclick = guarded(
      () => ({
        title: "Take this answer down?",
        ok: "Take down",
        body: `Only you${getX().byCid && !isMe(getX().byCid) ? ` and ${askerName()}` : ""} see it after this, and only you can share it again.`,
      }),
      () =>
        Core.requestAct(getX().id, "takedown")
          .then(() => flash("Taken down."))
          .catch(fail),
    );
    return { discard, publish, takeDown };
  }
  function paintResActs(k, x) {
    const draft = !x.published;
    const owner = Core.me.isOwner;
    const held = draft && !x.private;
    const canShare = !owner && isMe(x.byCid) && x.private && !x.takenDown && !x.own;
    k.publish.textContent =
      owner && held && x.justMe
        ? `Send to ${disp(x.by || "the person who asked")}`
        : "Share with everyone";
    k.discard.hidden = !(owner && held);
    k.publish.hidden = !((owner && draft) || canShare);
    k.takeDown.hidden = !(owner && !draft);
  }
  const canMove = (r) =>
    Core.me.isOwner || (isMe(r.cid) && (r.runner === "self" || r.status === "pending"));
  function paintReqActs(k, r) {
    const owner = Core.me.isOwner;
    k.run.hidden = k.decline.hidden = !(owner && r.status === "pending");
    k.failB.hidden = !(owner && r.status === "running");
    k.rerun.hidden = !(owner && (r.status === "running" || r.status === "failed"));
    k.move.hidden = !canMove(r) || r.status === "running" || closedToMe();
    if (!k.move.hidden) fillMove(k.move, r);
    return k.run.hidden && k.failB.hidden && k.rerun.hidden && k.move.hidden;
  }
  async function runAllShown() {
    const { revList, runAllBtn } = ctx.dom;
    const items = [...revList.children].filter(
      (li) => li._r?.status === "pending" && ui.reqSeen.has(li._r.id),
    );
    if (!items.length) return;
    runAllBtn.disabled = true;
    try {
      for (const li of items) await saveOpenEdit(li);
      const ids = items.map((li) => li._r.id);
      const r = await Core.runRequests(ids);
      flash(`Running ${r.ran?.length ?? ids.length} request${ids.length > 1 ? "s" : ""}.`);
    } catch (e) {
      runFail(e);
    } finally {
      runAllBtn.disabled = false;
      ctx.fn.render();
    }
  }
  ctx.dom.runAllBtn.onclick = runAllShown;

  function makeReq() {
    const li = E("li", "vf-pitem vf-ritem");
    const head = E("div", "vf-rhead2");
    const kind = E("span", "vf-chip");
    const qref = btn("vf-qref vf-qref-wrap");
    const who = E("span", "vf-pfrom");
    const status = E("span", "vf-rstat");
    head.append(kind, qref, E("span", "vf-spacer"), status);
    const text = clampBox();
    const tarea = E("textarea", "vf-ta");
    tarea.rows = 2;
    tarea.maxLength = 2000;
    tarea.hidden = true;
    tarea.setAttribute("aria-label", "Request text");
    const fresh = E("div", "vf-fresh");
    const include = btn("vf-btn vf-btn-ghost vf-btn-sm", "Include in Run all");
    fresh.append(E("span", "vf-newmark", "New since you opened"), include);
    const acts = E("div", "vf-acts");
    const edit = btn("vf-btn vf-btn-ghost vf-btn-sm", "Edit");
    const save = btn("vf-btn vf-btn-ghost vf-btn-sm", "Save");
    const cancel = btn("vf-btn vf-btn-ghost vf-btn-sm", "Cancel");
    const { decline, run, failB, rerun, move } = reqActs(
      () => li._r,
      () => saveOpenEdit(li),
    );
    acts.append(move, edit, save, cancel, decline, run, failB, rerun);
    const tK = Kit.composer(tarea, {
      send: () => save.click(),
      escape: () => cancel.click(),
      mentions: true,
      verb: "save",
    });
    acts.prepend(tK.count, tK.hint);
    li.append(head, who, text, tarea, fresh, acts);
    li._att = attRowEl();
    text.after(li._att);
    Object.assign(li, {
      _ta: tarea,
      _k: {
        kind,
        qref,
        who,
        status,
        text,
        tarea,
        tK,
        fresh,
        edit,
        save,
        cancel,
        decline,
        run,
        failB,
        rerun,
        move,
        acts,
      },
    });
    qref.onclick = () => {
      if (!li._r.qid) return ctx.fn.openGeneral("r:" + li._r.id);
      ctx.fn.focusQuestion(li._r.qid);
      ctx.fn.closePop();
    };
    include.onclick = () => {
      ui.reqSeen.add(li._r.id);
      ctx.fn.render();
    };
    edit.onclick = () => {
      ui.reqEditing.add(li._r.id);
      tarea.value = li._r.text;
      ctx.fn.render();
      Kit.grow(tarea);
      tarea.focus();
    };
    cancel.onclick = () => {
      ui.reqEditing.delete(li._r.id);
      ctx.fn.render();
    };
    save.onclick = () => {
      saveOpenEdit(li)
        .then(() => flash("Request updated."))
        .catch(fail)
        .finally(() => ctx.fn.render());
    };
    return li;
  }
  function fillReq(li, r) {
    const k = li._k;
    const q = qById(r.qid);
    const failed = r.status === "failed";
    const running = r.status === "running" || failed;
    const editing = ui.reqEditing.has(r.id) && !running;
    li._r = r;
    const kindName = r.kind === "ask" ? "Ask Claude" : KIND_REQ[r.kind] || "Research";
    k.kind.textContent = kindName;
    k.kind.className = "vf-chip " + (r.kind === "ask" ? "vf-chip-quiet" : "vf-chip-accent");
    k.qref.textContent = qTitle(q) || r.qid || `${GEN_LABEL}: ${GEN_Q.text}`;
    setKids(k.who, whoLine(r.cid, r.name, r.ts));
    k.status.textContent = failed
      ? `Failed${r.reason ? `: ${r.reason}` : ""}`
      : running
        ? `Running, ${Core.span(r.ts) ? "asked " + since(r.ts) : "just started"}`
        : "";
    k.status.hidden = !running;
    k.status.classList.toggle("vf-rstat-fail", failed);
    fillClamp(k.text, "r:" + r.id, r.text, `${kindName} request from ${disp(r.name)}`, qTitle(q));
    fillAtts(li._att, r.att, `Request from ${disp(r.name)}`);
    k.text.hidden = editing;
    k.tarea.hidden = k.tK.hint.hidden = !editing;
    const fresh = !running && !ui.reqSeen.has(r.id);
    li.classList.toggle("vf-ritem-fresh", fresh);
    k.fresh.hidden = !fresh;
    k.edit.hidden = editing || running;
    k.save.hidden = k.cancel.hidden = !editing;
    paintReqActs(k, r);
    if (editing) k.move.hidden = true;
  }

  function renderAskPanel(S) {
    const mode = guestKind(ui.askMode, ui.apWeb);
    for (const [k, b] of Object.entries(apModeBtns)) {
      b.setAttribute("aria-selected", String(k === mode));
      b.setAttribute("aria-pressed", String(k === mode));
    }
    apModes.hidden = !Core.me.isOwner;
    apWeb.hidden = Core.me.isOwner;
    apWeb.setAttribute("aria-pressed", String(!!ui.apWeb));
    const qs = S.questions;
    const want =
      ui.askQ === Core.GENERAL || qs.some((q) => q.id === ui.askQ)
        ? ui.askQ
        : ui.cur || Core.GENERAL;
    const qk = qs.map((q) => q.id + q.text).join("|");
    if (apQWrap.s._k !== qk) {
      apQWrap.s._k = qk;
      apQWrap.s.replaceChildren(placeOpt(null), ...qs.map(placeOpt));
    }
    if (apQWrap.s.value !== want && document.activeElement !== apQWrap.s) apQWrap.s.value = want;
    const general = askGeneral();
    apLabel.textContent = {
      ask: "What should Claude answer?",
      research: "What should Claude find out?",
      explore: "What should Claude look for in this session?",
    }[mode];
    apTa.placeholder = askPh(mode, general);
    const own = selfAsk();
    apSelf.hidden = Core.me.isOwner || general;
    apSelf.setAttribute("aria-checked", String(!!ui.askSelf));
    apAud.hidden = own;
    apAud._paint(apAudV());
    apNote.textContent = own
      ? "Only you see this request. Your own Claude runs it; the host reviews its answer before anyone else sees it."
      : askNoteText(apAudV(), general ? genWhere() : "on the question's Claude thread", ui.apWeb);
    const selfOpen = (S.myRequests || []).some(
      (r) => r.runner === "self" && (r.status === "pending" || r.status === "running"),
    );
    apConnect.hidden = Core.me.isOwner || !(own || selfOpen);
    if (!apConnect.hidden) {
      const wp = Connect.watcherPrompt(location.origin);
      for (const [a, kind] of [
        [apcCode, "code"],
        [apcDesk, "desktopCode"],
      ]) {
        const href = Connect.link(kind, wp);
        a.hidden = !href;
        if (href) a.href = href;
      }
      apcRevoke.hidden = !S.me?.watcher;
    }
    const ro = closedToMe();
    apSend.disabled = ro;
    apTa.disabled = ro;
    apPointer.hidden = ro;
    paintSlot(ctx.slots.apSlot, ro || own);
    const mine = (S.myRequests || []).slice().sort((a, b) => b.ts - a.ts);
    sync(
      apReqs,
      mine,
      (r) => r.id,
      () => {
        const li = E("li", "vf-pitem vf-apreq");
        const head = E("div", "vf-rhead2");
        const kind = E("span", "vf-chip");
        const status = E("span", "vf-thstat");
        head.append(kind, E("span", "vf-spacer"), status);
        const qref = btn("vf-qref vf-qref-wrap");
        const text = clampBox();
        li._self = makeSelfActs();
        const ra = reqActs(() => li._r);
        const acts = E("div", "vf-acts");
        acts.append(ra.move, ra.decline, ra.run, ra.failB, ra.rerun);
        li.append(head, qref, text, acts, li._self);
        li._att = attRowEl();
        text.after(li._att);
        qref.onclick = () => {
          const r = li._r;
          if (!r.qid) return ctx.fn.openGeneral("r:" + r.id);
          ctx.fn.closePop();
          ui.clOpen.set(r.qid, true);
          ctx.fn.focusQuestion(r.qid);
        };
        li._k = { kind, status, qref, text, acts, ...ra };
        return li;
      },
      (li, r) => {
        const k = li._k;
        const q = qById(r.qid);
        li._r = r;
        k.kind.textContent = KIND_REQ[r.kind] || r.kind;
        k.kind.className =
          "vf-chip " + (r.kind === "research" ? "vf-chip-accent" : "vf-chip-quiet");
        k.status.textContent = `${rstat(r)}${r.edited ? ", edited by host" : ""}${r.reason ? `: ${r.reason}` : ""}`;
        li.dataset.stat = r.status;
        if (r.runner === "self") fillSelfActs(li._self, r, q);
        else li._self.hidden = true;
        k.acts.hidden = paintReqActs(k, r);
        k.qref.textContent = qTitle(q) || r.qid || GEN_LABEL;
        k.qref.setAttribute(
          "aria-label",
          r.qid
            ? `Open ${q ? q.id : r.qid} and its Claude thread`
            : "General: about the whole session",
        );
        fillClamp(k.text, "ar:" + r.id, r.text, `Your ${KIND_REQ[r.kind] || "request"}`, qTitle(q));
        fillAtts(li._att, r.att, "Your request");
      },
    );
    apReqEmpty.hidden = mine.length > 0;
    const gen = general
      ? (S.research?.[Core.GENERAL] || []).slice().sort((a, b) => b.ts - a.ts)
      : [];
    sync(
      apGen,
      gen,
      (x) => "x:" + x.id,
      ctx.fn.makeRes,
      (li, x) => ctx.fn.fillRes(li, x, GEN_Q),
    );
    apGenHead.hidden = apGen.hidden = !gen.length;
    const files = (S.myUploads || []).slice().sort((a, b) => b.ts - a.ts);
    sync(
      apFiles,
      files,
      (u) => u.id,
      () => makeUpRow(false),
      fillUpRow,
    );
    apFileHead.hidden = apFiles.hidden = !files.length;
  }

  Object.assign(ctx, {
    rstat,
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
  });
  Object.assign(ctx.dom, {
    askPanel,
    apForm,
    apQWrap,
    apAttach,
    apNote,
    apTa,
    apScroll,
    apLabel,
    apGen,
    apReqs,
    apFiles,
  });
  Object.assign(ctx.fn, {
    openAskPanel,
    askGeneral,
    selfAsk,
    makeReq,
    fillReq,
    resActs,
    paintResActs,
    reqActs,
    paintReqActs,
    renderAskPanel,
  });
}
