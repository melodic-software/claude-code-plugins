import { AV, after, mark, ring, smooth, sync } from "./dom.js";
import { icon } from "./icons.js";

const EARLIER_PX = 300;

export function initChat(ctx) {
  const {
    Core,
    E,
    root,
    ui,
    on,
    btn,
    ibtn,
    lbtn,
    dots,
    claudeAv,
    Kit,
    guarded,
    flash,
    fail,
    announce,
    st,
    closedToMe,
    disp,
    isMe,
    youOr,
    since,
    nameOf,
    av,
    names,
    notes,
    clampBox,
    fillClamp,
    attRowEl,
    fillAtts,
    paintSlot,
    attWaits,
    attExtra,
    copyOut,
    genReq,
    CHAT_EMOJI,
    QUICK_EMOJI,
  } = ctx;

  const fab = btn("vf-fab");
  fab.setAttribute("aria-label", "Open chat");
  fab.setAttribute("aria-expanded", "false");
  const fabBadge = E("span", "vf-fab-badge");
  const chatIco = icon("chat", "vf-ico vf-ico-chat");
  chatIco.lastChild.setAttribute("class", "vf-ico-dots");
  fab.append(chatIco, icon("x", "vf-ico vf-ico-x"), fabBadge);
  on(fab, "animationend", (e) => {
    if (e.target === fab || e.target === fabBadge)
      fab.classList.remove(e.target === fab ? "vf-bump" : "vf-badge-pop");
  });

  const chat = E("section", "vf-chat");
  chat.setAttribute("aria-label", "Chat");
  chat.hidden = true;
  const chatHead = E("div", "vf-chat-head");
  const chatMeta = E("span", "vf-meta");
  const chatClose = ibtn("vf-tbtn vf-icon-btn", "x", "Close chat");
  const chatTitle = E("div", "vf-chat-title");
  chatTitle.append(E("h2", "vf-h2", "Chat"), chatMeta);
  chatHead.append(chatTitle, chatClose);
  const mScroll = E("div", "vf-mscroll");
  const mList = E("ul", "vf-mlist");
  mList.setAttribute("role", "log");
  const mEmpty = E("p", "vf-empty vf-empty-sm", "No messages yet. Say hi, or float an idea.");
  mScroll.append(mList, mEmpty);
  const mNew = btn("vf-mnew");
  mNew.hidden = true;
  mNew.onclick = () => {
    mScroll.scrollTo({ top: mScroll.scrollHeight, behavior: smooth() });
    mNew.hidden = true;
    ui.mNewFrom = null;
  };
  const mGap = () => mScroll.scrollHeight - mScroll.scrollTop - mScroll.clientHeight;
  let mStick = true;
  let mTop = 0;
  on(mScroll, "scroll", () => {
    const topPos = mScroll.scrollTop;
    mStick = mGap() < 40 || (mStick && topPos >= mTop);
    mTop = topPos;
    if (mStick) {
      mNew.hidden = true;
      ui.mNewFrom = null;
    }
    if (topPos < EARLIER_PX) loadTop();
  });

  function loadTop() {
    const first = mList.firstElementChild;
    if (
      ui.chatOpen &&
      mScroll.scrollTop < EARLIER_PX &&
      first?.classList.contains("vf-mgap") &&
      Date.now() > (ui.mRetry || 0)
    )
      void loadEarlier(first._below, first._b);
  }
  async function loadEarlier(id, button) {
    if (ui.mLoading || !id) return;
    ui.mLoading = true;
    const hadFocus = document.activeElement === button;
    const anchor = [...mList.querySelectorAll(":scope > .vf-msg")].find(
      (li) => li.getBoundingClientRect().bottom > mScroll.getBoundingClientRect().top,
    );
    const was = anchor?.getBoundingClientRect().top;
    try {
      const n = await Core.chatEarlier(id);
      for (let f = 0, still = 0; f < 12 && still < 3 && anchor?.isConnected; f++) {
        const d = anchor.getBoundingClientRect().top - was;
        still = Math.abs(d) < 0.5 ? still + 1 : 0;
        mScroll.scrollTop += d;
        await new Promise((r) => requestAnimationFrame(r));
      }
      announce(
        n ? `${n} earlier message${n === 1 ? "" : "s"} loaded.` : "This is the start of the chat.",
      );
      if (hadFocus && !button.isConnected)
        mList.querySelector(".vf-msgmore")?.focus({ preventScroll: true });
    } catch (e) {
      ui.mRetry = Date.now() + 10000;
      fail(e);
    } finally {
      ui.mLoading = false;
    }
  }
  async function goMsg(id, gone) {
    if (!mList._map?.has(id) && !(await Core.chatAround(id).catch(() => false)))
      return gone ? gone() : flash("That message is no longer in the chat.");
    requestAnimationFrame(() => {
      const li = mList._map?.get(id);
      if (li) {
        li.scrollIntoView({ block: "center" });
        mStick = false;
        ring(li);
      }
    });
  }
  const mPin = new ResizeObserver(() => {
    if (ui.chatOpen && mStick && mGap() > 0) mScroll.scrollTop = mScroll.scrollHeight;
  });
  mPin.observe(mScroll);
  mPin.observe(mList);

  const mTyping = E("div", "vf-mtyping");
  const mTypingTxt = E("span");
  mTyping.append(dots(), mTypingTxt);
  const mForm = E("form", "vf-mform");
  const mInput = E("textarea", "vf-ta vf-minput");
  mInput.rows = 1;
  mInput.placeholder = "Message everyone";
  mInput.setAttribute("aria-label", "Chat message");
  mInput.maxLength = 2000;
  const mSend = E("button", "vf-btn vf-btn-primary", "Send");
  mSend.type = "submit";
  const mCount = Kit.composer(mInput, {
    send: () => sendChat(),
    mentions: "claude",
    draftKey: () => "chat",
  }).count;
  mCount.classList.add("vf-mcount");
  mForm.append(mInput, mSend);
  const mHint = E("p", "vf-mhint", "Type @Claude to send it to Claude.");
  mHint.id = "vf-mhint";
  mInput.setAttribute("aria-describedby", mHint.id);
  const mReply = E("div", "vf-mreply");
  mReply.hidden = true;
  const mReplyTxt = E("span", "vf-mreply-txt");
  const mReplyX = ibtn("vf-tbtn vf-icon-btn vf-mreply-x", "x", "Cancel the reply");
  mReply.append(icon("reply"), mReplyTxt, mReplyX);
  chat.append(chatHead, mScroll, mNew, mTyping, mCount, mReply, mHint, mForm);

  const msgMenu = E("div", "vf-pop vf-menu vf-msgmenu");
  msgMenu.setAttribute("role", "menu");
  msgMenu.setAttribute("aria-label", "Message actions");
  msgMenu.hidden = true;
  msgMenu.dataset.kind = "pop";
  msgMenu.dataset.phone = "sheet";
  msgMenu._onClose = () => {
    ui.menuHeld = false;
  };
  for (const ev of ["pointerdown", "keydown"])
    msgMenu.addEventListener(
      ev,
      () => {
        ui.menuHeld = false;
      },
      true,
    );
  msgMenu.addEventListener(
    "click",
    (e) => {
      if (ui.menuHeld) {
        ui.menuHeld = false;
        e.preventDefault();
        e.stopPropagation();
      }
    },
    true,
  );
  const mmPropose = lbtn("vf-menu-item vf-menu-plain", "forward", "Propose as question");
  const mmAsk = lbtn("vf-menu-item vf-menu-plain", "sparkle", "Ask Claude about this");
  const mmCopy = lbtn("vf-menu-item vf-menu-plain", "copy", "Copy");
  const mmReply = lbtn("vf-menu-item vf-menu-plain", "reply", "Reply");
  const mmReact = btn("vf-menu-item vf-menu-plain");
  mmReact.append(E("span", "vf-mm-face", "🙂"), E("span", null, "React"));
  const mmEdit = lbtn("vf-menu-item vf-menu-plain", "pencil", "Edit");
  const mmHide = btn("vf-menu-item vf-menu-plain vf-mm-hide", "Hide");
  const mmDelete = btn("vf-menu-item vf-menu-danger", "Delete");
  for (const b of [mmReply, mmReact, mmPropose, mmAsk, mmCopy, mmEdit, mmHide, mmDelete]) {
    b.setAttribute("role", "menuitem");
    msgMenu.append(b);
  }

  const reactPop = E("div", "vf-pop vf-reactpop");
  reactPop.setAttribute("role", "dialog");
  reactPop.setAttribute("aria-label", "Add a reaction");
  reactPop.hidden = true;
  reactPop.dataset.kind = "pop";
  reactPop.dataset.phone = "sheet";
  const rpQuick = E("div", "vf-rp-quick");
  rpQuick.setAttribute("role", "group");
  rpQuick.setAttribute("aria-label", "Quick reactions");
  const rpMore = btn("vf-btn vf-btn-ghost vf-btn-sm vf-rp-more", "More");
  rpMore.setAttribute("aria-expanded", "false");
  const rpGrid = E("div", "vf-rp-grid");
  rpGrid.setAttribute("role", "group");
  rpGrid.setAttribute("aria-label", "More reactions");
  rpGrid.hidden = true;
  const emojiBtn = (e) => {
    const b = btn("vf-rp-e", e);
    b.dataset.e = e;
    b.setAttribute("aria-label", `React with ${e}`);
    b.onclick = () => {
      const m = ui.reactMsg;
      if (!m) return;
      const mine = (m.reactions?.[e] || []).includes(Core.me.cid);
      ctx.fn.closePop();
      (ui.reactFn || Core.chatReact)(m.id, e, !mine).catch(fail);
    };
    return b;
  };
  rpQuick.append(...QUICK_EMOJI.map(emojiBtn), rpMore);
  rpGrid.append(...CHAT_EMOJI.slice(QUICK_EMOJI.length).map(emojiBtn));
  rpMore.onclick = () => {
    rpGrid.hidden = !rpGrid.hidden;
    rpMore.setAttribute("aria-expanded", String(!rpGrid.hidden));
    if (!rpGrid.hidden) rpGrid.firstChild.focus();
  };
  reactPop.append(rpQuick, rpGrid);
  root.append(reactPop);

  function openReactPop(m, anchor, react = null) {
    if (!m) return;
    ui.reactMsg = m;
    ui.reactFn = react;
    rpGrid.hidden = true;
    rpMore.setAttribute("aria-expanded", "false");
    for (const b of reactPop.querySelectorAll(".vf-rp-e"))
      b.setAttribute(
        "aria-pressed",
        String((m.reactions?.[b.dataset.e] || []).includes(Core.me.cid)),
      );
    ctx.fn.openSurface(reactPop, anchor);
  }
  function fillReactChips(k, m, react = Core.chatReact) {
    const entries = Object.entries(m.reactions || {});
    const sig = JSON.stringify(entries) + Core.me.cid + st().showNames;
    k.reactAdd.hidden = closedToMe();
    k.reactRow.hidden = !entries.length;
    if (k.reactRow._sig === sig) return;
    k.reactRow._sig = sig;
    k.reactRow.replaceChildren(
      ...entries.map(([e, pids]) => {
        const mine = pids.includes(Core.me.cid);
        const b = btn("vf-mreact");
        b.append(E("span", "vf-mreact-e", e), E("span", "vf-mreact-n", String(pids.length)));
        const who = pids.map((p) => (isMe(p) ? "you" : p ? disp(nameOf(p)) : "someone"));
        b.setAttribute("aria-pressed", String(mine));
        b.setAttribute("aria-label", `${e}: ${pids.length}, from ${who.join(", ")}`);
        b.title = who.join(", ");
        b.onclick = () => react(m.id, e, !mine).catch(fail);
        return b;
      }),
    );
  }
  function openMsgMenu(m, anchor, cmt) {
    if (!m) return;
    ui.msgMenu = m;
    ui.msgCmt = cmt || null;
    const ro = closedToMe();
    const mine = isMe(m.cid);
    mmPropose.hidden = !!m.forwarded || !!m.claude || ro;
    mmReact.hidden = ro || !!m.hidden;
    mmReply.hidden = mmAsk.hidden = ro;
    mmEdit.hidden = !cmt || !mine || ro || !!m.request;
    mmDelete.hidden = !cmt || !mine || ro;
    mmHide.hidden = !cmt || !Core.me.isOwner || ro;
    mmHide.textContent = m.hidden ? "Show" : "Hide";
    ctx.fn.openSurface(msgMenu, anchor);
  }
  function msgMenuOpeners(bubble, more, get) {
    more.onclick = () => openMsgMenu(...get());
    let pressT = 0;
    bubble.addEventListener("pointerdown", (e) => {
      if (e.pointerType === "mouse") return;
      clearTimeout(pressT);
      pressT = setTimeout(() => {
        pressT = -1;
        ui.menuHeld = true;
        openMsgMenu(...get());
      }, 500);
    });
    for (const ev of ["pointerup", "pointercancel", "pointerleave"])
      bubble.addEventListener(ev, () => {
        if (pressT !== -1) clearTimeout(pressT);
      });
    bubble.addEventListener("contextmenu", (e) => {
      if (pressT === -1) {
        e.preventDefault();
        pressT = 0;
      }
    });
  }
  const mmWho = (m) => (isMe(m.cid) ? "me" : disp(m.name));
  const mmRun =
    (run, needCmt = false) =>
    () => {
      const m = ui.msgMenu;
      const c = ui.msgCmt;
      ctx.fn.closePop();
      if (m && (c || !needCmt)) run(m, c);
    };
  mmReact.onclick = mmRun((m, c) => {
    const at = msgMenu._anchor;
    if (at) openReactPop(m, at, c ? (id, e, v) => Core.reactComment(c.qid, id, e, v) : null);
  });
  mmPropose.onclick = mmRun((m, c) => {
    if (c || !Core.canModerate()) return ctx.fn.openPropose(m.text);
    Core.forward(m.id)
      .then(() => flash("Added to Proposed."))
      .catch(fail);
  });
  mmAsk.onclick = mmRun((m, c) =>
    ctx.fn.openAskPanel(
      "ask",
      c ? c.qid : ui.cur,
      `About this ${c ? "comment" : "chat message"} from ${mmWho(m)}: "${m.text}"\n\n`,
    ),
  );
  mmCopy.onclick = mmRun((m, c) =>
    copyOut(m.text, "Copied.", c ? "Comment" : "Message", c ? ctx.dom.discTa : mInput),
  );
  mmReply.onclick = mmRun((m, c) => {
    if (!c) {
      ui.replyTo = m;
      paintReply();
      mInput.focus();
      return;
    }
    const { discTa } = ctx.dom;
    const at = isMe(m.cid) ? "" : `@${m.name} `;
    if (at && !discTa.value.includes(at)) discTa.value = at + discTa.value;
    discTa.focus();
    discTa.setSelectionRange(discTa.value.length, discTa.value.length);
  });
  mmEdit.onclick = mmRun((m, c) => {
    ui.discEdit = m.id;
    c.li._k.edTa.value = m.text;
    ctx.fn.render();
    requestAnimationFrame(() => {
      Kit.grow(c.li._k.edTa);
      c.li._k.edTa.focus();
    });
  }, true);
  mmDelete.onclick = guarded(
    {
      title: "Delete your comment?",
      ok: "Delete",
      body: "It leaves the Discussion for everyone. A request it sent to Claude stays as it is.",
    },
    mmRun((m, c) => {
      Core.deleteComment(c.qid, m.id)
        .then(() => flash("Comment deleted."))
        .catch(fail);
    }, true),
  );
  mmHide.onclick = mmRun((m, c) => {
    const hide = !m.hidden;
    Core.hideComment(c.qid, m.id, hide)
      .then(() =>
        flash(hide ? "Hidden. Only you and its author see it." : "Shown to everyone again."),
      )
      .catch(fail);
  }, true);
  function paintReply() {
    const m = ui.replyTo;
    mReply.hidden = !m;
    if (m)
      mReplyTxt.textContent = `Replying to ${isMe(m.cid) ? "yourself" : disp(m.name)}: ${m.text.replace(/\s+/g, " ").slice(0, 120)}`;
  }
  mReplyX.onclick = () => {
    ui.replyTo = null;
    paintReply();
    mInput.focus();
  };

  function bumpFab() {
    const cls = ui.bumped ? "vf-badge-pop" : "vf-bump";
    ui.bumped = true;
    fab.classList.remove("vf-bump", "vf-badge-pop");
    void fab.offsetWidth;
    fab.classList.add(cls);
  }
  async function sendChat() {
    const chatSlot = ctx.slots.chatSlot;
    const text = mInput.value.trim();
    if (!text || attWaits(chatSlot)) return;
    const reply = ui.replyTo;
    const ex = attExtra(chatSlot);
    const sent = Core.chat(text, reply?.id, ex);
    mInput.value = "";
    mCount.textContent = "";
    Kit.grow(mInput);
    mScroll.scrollTop = mScroll.scrollHeight;
    ui.replyTo = null;
    paintReply();
    try {
      const j = await sent;
      chatSlot.sent(ex);
      if (j?.request)
        flash(
          Core.me.isOwner
            ? "Sent, and sent to Claude. Its answer replies here."
            : "Sent, and sent to Claude. It runs once the host presses Run.",
        );
      else if (j?.requestRefused) flash(j.message);
    } catch (e) {
      if (!mInput.value) {
        mInput.value = text;
        Kit.grow(mInput);
        if (reply && e?.status !== 404 && !ui.replyTo) {
          ui.replyTo = reply;
          paintReply();
        }
      }
      fail(e);
    }
  }
  fab.onclick = () => ctx.fn.setChat(!ui.chatOpen);
  chatClose.onclick = () => {
    ctx.fn.setChat(false);
    fab.focus();
  };
  mForm.onsubmit = (e) => {
    e.preventDefault();
    void sendChat();
  };
  on(mInput, "input", () => Core.setChatTyping());

  function renderChat(S, me, s, here, title) {
    chat.classList.toggle("vf-off", !s.chat);
    fab.hidden = !s.chat;
    if (!s.chat && ui.chatOpen) {
      ui.chatOpen = false;
      chat.hidden = true;
      fab.setAttribute("aria-expanded", "false");
      ctx.fn.syncModal();
    }
    const msgs = S.chat;
    const newest = mark(msgs.at(-1));
    if (ui.seenChat === null && Core.live) ui.seenChat = newest;
    if (ui.chatOpen) ui.seenChat = newest;
    const belled = new Set(
      notes()
        .filter((n) => n.msg && !n.read)
        .map((n) => n.msg),
    );
    const unread = after(msgs, ui.seenChat).filter((m) => !isMe(m.cid) && !belled.has(m.id)).length;
    document.title = unread && !ui.chatOpen ? `(${unread}) ${title}` : title;
    fabBadge.textContent = unread ? String(unread > 9 ? "9+" : unread) : "";
    if (!ui.chatOpen && unread > ui.lastUnread) bumpFab();
    ui.lastUnread = unread;
    fab.setAttribute(
      "aria-label",
      ui.chatOpen ? "Close chat" : unread ? `Open chat, ${unread} unread` : "Open chat",
    );
    chatMeta.textContent = `${here.length} here`;
    mForm.hidden = closedToMe();
    mHint.hidden = mForm.hidden;
    paintSlot(ctx.slots.chatSlot, mForm.hidden);
    if (!ui.chatOpen) return;
    const atBottom = mStick || mGap() < 40;
    const rows = msgs.flatMap((m, i) =>
      m.gapAbove ? [{ id: i ? "gap:" + m.id : "gap-top", gap: m.id }, m] : [m],
    );
    const added = rows.filter((r) => !mList._map?.has(r.id)).length;
    if (added > 1) {
      mList.setAttribute("aria-busy", "true");
      requestAnimationFrame(() => mList.removeAttribute("aria-busy"));
    }
    let prev = null;
    sync(
      mList,
      rows,
      (m) => m.id,
      (m) => {
        if (m.gap) {
          const li = E("li", "vf-mgap");
          const b = btn("vf-btn vf-btn-ghost vf-btn-sm", "Load earlier messages");
          b.onclick = () => loadEarlier(li._below, b);
          li.append(b);
          li._b = b;
          return li;
        }
        const li = E("li", "vf-msg");
        const col = E("div", "vf-msg-col");
        const meta = E("div", "vf-msg-meta");
        meta.append(E("span", "vf-msg-name"), E("span", "vf-card-time"));
        const bubble = E("div", "vf-bubble");
        const btext = clampBox();
        const quote = btn("vf-mquote");
        const qName = E("span", "vf-mquote-n");
        const qTxt = E("span", "vf-mquote-t");
        quote.append(qName, qTxt);
        quote.onclick = () => {
          if (li._m?.replyTo) void goMsg(li._m.replyTo.id);
        };
        const batt = attRowEl();
        bubble.append(btext, batt);
        const tools2 = E("div", "vf-msg-tools");
        const more = ibtn("vf-msgmore", "more", "Message actions");
        more.setAttribute("aria-haspopup", "menu");
        more.setAttribute("aria-expanded", "false");
        msgMenuOpeners(bubble, more, () => [li._m, more]);
        const done = E("span", "vf-fwd-done");
        done.append(icon("check"), E("span", null, "Proposed"));
        tools2.append(done);
        const sent = btn("vf-lbtn vf-msent");
        const sentT = E("span");
        sent.append(claudeAv(14), sentT);
        sent.onclick = () => {
          const x = li._gq?.x;
          if (li._m?.claude || !x?.msg || !(x.published ?? true))
            ctx.fn.openGeneral(x ? "x:" + x.id : "r:" + li._m?.request);
          else void goMsg(x.msg, () => ctx.fn.openGeneral("x:" + x.id));
        };
        const reactAdd = btn("vf-mreact-add");
        reactAdd.append(E("span", "vf-mreact-plus", "+"), E("span", "vf-mreact-face", "🙂"));
        reactAdd.setAttribute("aria-haspopup", "dialog");
        reactAdd.setAttribute("aria-label", "Add a reaction");
        reactAdd.title = "Add a reaction";
        reactAdd.onclick = () =>
          ui.pop === reactPop && ui.reactMsg?.id === li._m?.id
            ? ctx.fn.closePop()
            : openReactPop(li._m, reactAdd);
        const bubRow = E("div", "vf-bubrow");
        bubRow.append(bubble, reactAdd, more);
        const reactRow = E("div", "vf-mreacts");
        reactRow.setAttribute("role", "group");
        reactRow.setAttribute("aria-label", "Reactions");
        col.append(meta, quote, bubRow, sent, reactRow, tools2);
        li.append(E("span", "vf-msg-av"), col);
        li._k = {
          meta,
          btext,
          batt,
          tools2,
          done,
          more,
          quote,
          qName,
          qTxt,
          reactRow,
          reactAdd,
          sent,
          sentT,
        };
        return li;
      },
      (li, m) => {
        if (m.gap) {
          li._below = m.gap;
          return;
        }
        const k = li._k;
        const cont =
          prev && !m.gapAbove && prev.cid === m.cid && m.ts - prev.ts < 120 && !m.replyTo;
        li.classList.toggle("vf-msg-mine", isMe(m.cid));
        li.classList.toggle("vf-msg-cont", !!cont);
        const avBox = li.firstChild;
        const key = m.cid + "|" + disp(m.name);
        if (li._av !== key) {
          avBox.replaceChildren(m.claude ? claudeAv(AV.l) : av(m.cid, m.name, AV.l, true));
          li._av = key;
        }
        li.classList.toggle("vf-msg-claude", !!m.claude);
        k.meta.firstChild.textContent = m.claude ? "Claude" : youOr(m.cid, m.name);
        li._gq = m.request
          ? genReq(S, m.request)
          : m.claude
            ? { x: (S.research?.[Core.GENERAL] || []).find((x) => x.id === m.result) }
            : null;
        k.sent.hidden = !li._gq || (m.claude && !li._gq.x);
        if (li._gq)
          k.sentT.textContent = m.claude
            ? "Full answer"
            : li._gq.label
              ? `Sent to Claude · ${li._gq.label}`
              : "Sent to Claude";
        k.meta.lastChild.textContent = since(m.ts);
        fillClamp(k.btext, "m:" + m.id, m.text, `Message from ${disp(m.name)}`, "");
        k.btext.hidden = !m.text;
        fillAtts(k.batt, m.att, `Message from ${isMe(m.cid) ? "you" : disp(m.name)}`);
        li._m = m;
        const rt = m.replyTo;
        k.quote.hidden = !rt;
        if (rt) {
          k.qName.textContent = youOr(rt.cid, rt.name);
          k.qTxt.textContent = rt.text;
          k.quote.setAttribute(
            "aria-label",
            `In reply to ${isMe(rt.cid) ? "you" : disp(rt.name)}: ${rt.text}. Go to that message`,
          );
        }
        k.done.hidden = !m.forwarded;
        k.tools2.hidden = k.done.hidden;
        fillReactChips(k, m);
        k.more.setAttribute(
          "aria-label",
          `Actions for the message from ${isMe(m.cid) ? "you" : disp(m.name)}`,
        );
        prev = m;
      },
    );
    mEmpty.hidden = msgs.length > 0;
    if (atBottom) {
      mScroll.scrollTop = mScroll.scrollHeight;
      ui.mNewFrom = null;
    } else ui.mNewFrom ??= ui.mSeenN ?? newest;
    const nNew = after(msgs, ui.mNewFrom).filter((m) => !isMe(m.cid)).length;
    mNew.hidden = !nNew;
    mNew.textContent = `${nNew} new message${nNew === 1 ? "" : "s"} ↓`;
    ui.mSeenN = newest;
    if (mScroll.scrollTop < EARLIER_PX) requestAnimationFrame(loadTop);
    const typers = here.filter((p) => p.chatTyping && !isMe(p.cid));
    mTyping.classList.toggle("vf-on", typers.length > 0);
    mTypingTxt.textContent = typers.length
      ? `${names(typers)} ${typers.length > 1 ? "are" : "is"} typing`
      : "";
  }

  Object.assign(ctx.dom, {
    fab,
    chat,
    chatClose,
    mScroll,
    mTyping,
    mCount,
    mReply,
    mForm,
    mInput,
    msgMenu,
    reactPop,
  });
  Object.assign(ctx.fn, { goMsg, openReactPop, fillReactChips, msgMenuOpeners, renderChat });
}
