import { plural, sync, TIERS } from "./dom.js";
import { icon } from "./icons.js";
import { qrSvg } from "./qr.js";

const DECIDED = {
  lock: (e) => `Locked: ${e.text}`,
  "lock-change": (e) => `Changed the locked answer: ${e.text}`,
  unlock: () => "Unlocked",
  "poll-close": () => "Closed the poll",
  "poll-reopen": () => "Reopened the poll",
  "late-disagree": (e) => `Disagreed after the round closed, so it may be reopened: ${e.reason}`,
  withdrawn: () => "Took back the last late Disagree, so it is no longer reopened",
  kept: () => "Kept the decision",
};

export function initSettingsPopups(ctx) {
  const {
    Core,
    E,
    ui,
    phone,
    store,
    btn,
    ibtn,
    swRow,
    dialogEl,
    toggledKeys,
    Kit,
    guarded,
    flash,
    fail,
    st,
    disp,
    since,
    nameOf,
    laterItems,
    copyOut,
  } = ctx;

  const settingsPop = dialogEl("vf-pop vf-settings", { label: "Session settings" });
  settingsPop.append(
    E("h2", "vf-pop-title", "Session settings"),
    E("p", "vf-pop-note", "Changes apply to everyone right away."),
  );
  const switches = {};
  for (const [k, label, desc] of [
    ["voting", "Voting", "Votes on answers; the most voted leads"],
    ["signoff", "Sign-off to lock", "Everyone here must vote for the answer"],
    ["chat", "Chat", "Side chat for everyone"],
    ["follow", "Follow host", "Guests can follow your question"],
    ["showNames", "Show names", "Off shows initials and vote counts only"],
    [
      "digestNames",
      "Names to Claude",
      "Send who answered along with the round, except people a question is aimed at, who are always named",
    ],
    ["uploads", "Uploads", "Let people offer files; you accept each one"],
    [
      "hideClaude",
      "Answer first",
      "Claude's cards show once a person answered or voted; each person can change it",
    ],
    [
      "approveJoins",
      "Approve new joins",
      "New people wait in the queue until you let them in; while they wait they see the title and Why you're here. People already here are not affected",
    ],
    [
      "lightning",
      "Lightning cards",
      "Each question shows as a short card: the recommendation, its basis and the other options; anyone can open the full question. A round holds up to 8 questions",
    ],
    [
      "reviewAnswers",
      "Review Claude's answers before they are shared",
      "Each answer to a guest's request waits for your Share; off, an answer asked for everyone is shared when it arrives",
    ],
  ]) {
    const b = swRow(label, desc);
    b.onclick = () => Core.saveSettings({ [k]: !st()[k] }).catch(fail);
    settingsPop.append(b);
    switches[k] = b;
  }
  const tierRows = {};
  settingsPop.append(E("h3", "vf-pop-sub", "Prototypes"));
  for (const [k, label, desc] of TIERS) {
    const b = swRow(label, desc);
    b.dataset.tier = k;
    b.onclick = () =>
      Core.saveSettings({ prototypeTiers: toggledKeys(TIERS, st().prototypeTiers, k) }).catch(fail);
    settingsPop.append(b);
    tierRows[k] = b;
  }
  const newGuestBtn = btn("vf-menu-item vf-menu-plain", "New guest link");
  const newOwnerBtn = btn("vf-menu-item vf-menu-plain", "New owner link");
  const endBtn = btn("vf-menu-item", "End session");
  const endNote = E("p", "vf-pop-note vf-sub-note");
  const removedHead = E("h3", "vf-pop-sub", "Removed people");
  const removedList = E("ul", "vf-removed");
  removedList.setAttribute("aria-label", "Removed people");
  settingsPop.append(
    E("h3", "vf-pop-sub", "Links and session"),
    E(
      "p",
      "vf-pop-note vf-sub-note",
      "A new guest link stops the old one letting new people in; people already here stay. A new owner link reloads this page on it.",
    ),
    newGuestBtn,
    newOwnerBtn,
    endBtn,
    endNote,
    removedHead,
    removedList,
  );

  const sharePop = dialogEl("vf-pop vf-share", { label: "Invite people" });
  const shareField = E("input", "vf-input vf-share-url");
  shareField.readOnly = true;
  shareField.setAttribute("aria-label", "Guest link");
  const shareRow = E("div", "vf-crow");
  const copyBtn = btn("vf-btn vf-btn-primary", "Copy link");
  const nativeShare = btn("vf-btn vf-btn-ghost", "Share…");
  shareRow.append(nativeShare, copyBtn);
  const shareNew = E("p", "vf-share-new");
  shareNew.hidden = true;
  const linkKeeps = () => Core.state.shareTunnel === "named";
  const linkNote = E("p", "vf-pop-note");
  sharePop.append(
    E("h2", "vf-pop-title", "Invite people"),
    shareNew,
    shareField,
    shareRow,
    linkNote,
  );

  const keysPop = dialogEl("vf-pop vf-keys", { label: "Help" });
  keysPop.tabIndex = -1;
  const keyList = E("dl", "vf-keylist");
  for (const [k, d] of [
    ["← →", "Previous or next question"],
    ["↑ ↓", "Move between answers"],
    ["V", "Vote for the selected answer"],
    ["Enter", "Write your answer"],
    ["?", "Show this help"],
    ["Esc", "Close a panel or the reader"],
  ]) {
    const dt = E("dt");
    for (const part of k.split(" ")) dt.append(E("kbd", null, part));
    keyList.append(dt, E("dd", null, d));
  }
  keysPop.append(
    E("h2", "vf-pop-title", "Help"),
    E(
      "p",
      "vf-pop-note",
      "A one-minute tour of the questions, your answer, other people's answers and the chat.",
    ),
    ctx.dom.helpList,
    Core.telemetry.notice("core-rec vf-help-rec"),
    E("h3", "vf-pop-sub", "Keyboard shortcuts"),
    keyList,
    E("p", "vf-pop-note", "They work when you are not typing in a field."),
  );

  const introPop = dialogEl("vf-pop vf-intropop", { labelledby: "vf-intropop-h" });
  const ipH = E("h2", "vf-pop-title", "Why you're here");
  ipH.id = "vf-intropop-h";
  const ipText = E("p", "vf-intropop-t");
  const ipGoal = E("p", "vf-pop-note vf-intropop-goal");
  const ipEdit = btn("vf-btn vf-btn-ghost vf-btn-sm", "Edit in Host view");
  introPop.append(ipH, ipText, ipGoal, ipEdit);
  const introBtn = ibtn("vf-tbtn vf-icon-btn vf-introbtn", "doc", "Why you're here");
  introBtn.setAttribute("aria-haspopup", "dialog");
  function openIntro(anchor) {
    const S = Core.state;
    ipText.textContent = S.intro || "The host has not written an introduction yet.";
    ipGoal.textContent = S.goal ? `Goal: ${S.goal}` : "";
    ipGoal.hidden = !S.goal;
    ipEdit.hidden = !Core.me.isOwner;
    ctx.fn.openSurface(introPop, anchor);
  }
  introBtn.onclick = () => (ui.pop === introPop ? ctx.fn.closePop() : openIntro(introBtn));
  ipEdit.onclick = () => {
    ctx.fn.closePop();
    ctx.fn.showMode("host");
    requestAnimationFrame(() => ctx.dom.hIntroIn.focus());
  };

  const decPop = dialogEl("vf-pop vf-decpop", { labelledby: "vf-decpop-h" });
  const dpH = E("h2", "vf-pop-title", "Decisions");
  dpH.id = "vf-decpop-h";
  const dpList = E("ol", "vf-history");
  dpList.setAttribute("aria-label", "Decisions, oldest first");
  const dpEmpty = E("p", "vf-pop-note", "No decision yet.");
  decPop.append(dpH, E("p", "vf-pop-note", "Only you see this, oldest first."), dpList, dpEmpty);
  function fillDecisions(ol, list, withQ) {
    const sig = JSON.stringify([
      list.map((e) => [e.ts, e.kind, e.by, e.text, e.reason]),
      withQ,
      Math.floor(Date.now() / 60000),
    ]);
    if (ol._sig === sig) return;
    ol._sig = sig;
    ol.replaceChildren(
      ...list.map((e) => {
        const li = E("li", "vf-hist");
        li.title = new Date(e.ts * 1000).toLocaleString();
        li.append(
          E(
            "span",
            "vf-hist-who",
            `${withQ ? `${e.qid} · ` : ""}${e.cid === "host" ? "The host" : disp(e.by)}, ${since(e.ts)}`,
          ),
          E("span", "vf-hist-t", DECIDED[e.kind]?.(e) || e.kind),
        );
        return li;
      }),
    );
  }
  function openDecisions(anchor) {
    fillDecisions(dpList, Core.state.decisions, true);
    dpEmpty.hidden = Core.state.decisions.length > 0;
    ctx.fn.openSurface(decPop, anchor);
  }

  const healthPop = dialogEl("vf-pop vf-healthpop", { labelledby: "vf-healthpop-h" });
  const hpH = E("h2", "vf-pop-title", "Host Health");
  hpH.id = "vf-healthpop-h";
  const hpRefresh = btn("vf-btn vf-btn-ghost vf-btn-sm vf-health-refresh", "Refresh");
  const hpStatus = E("p", "vf-pop-note vf-health-status");
  hpStatus.setAttribute("role", "status");
  const hpBody = E("div", "vf-health");
  healthPop.append(
    hpH,
    E(
      "p",
      "vf-pop-note",
      "Only you see this: errors, slow or failed actions, layout problems and taps from this session's log. Usage counts arrive every 10 minutes; your own page views stay out of the timings.",
    ),
    hpRefresh,
    hpStatus,
    hpBody,
  );
  function loadHealth() {
    if (healthPop._reading) return;
    healthPop._reading = true;
    hpStatus.textContent = "Reading the log…";
    Core.health()
      .then(
        (h) => {
          hpBody.replaceChildren(
            ...(h.sections || []).map((x) => {
              const sec = E("section", "vf-health-sec");
              const ul = E("ul", "vf-health-list");
              for (const line of x.lines) ul.append(E("li", null, line));
              if (x.title) sec.append(E("h3", "vf-pop-sub", x.title.replace(/:$/, "")));
              sec.append(ul);
              return sec;
            }),
          );
          hpStatus.textContent = "";
          if (ui.pop === healthPop && !phone.matches && healthPop._anchor)
            ctx.fn.placeNear(healthPop, healthPop._anchor);
        },
        (e) => {
          hpStatus.textContent = `Could not read the log: ${Core.errorText(e)}`;
        },
      )
      .finally(() => {
        healthPop._reading = false;
      });
  }
  function openHealth(anchor) {
    ctx.fn.openSurface(healthPop, anchor);
    loadHealth();
  }
  hpRefresh.onclick = loadHealth;

  const editPop = dialogEl("vf-pop vf-editpop", { labelledby: "vf-editpop-h" });
  const epH = E("h2", "vf-pop-title", "Edit this answer");
  epH.id = "vf-editpop-h";
  const epNote = E(
    "p",
    "vf-pop-note",
    'Everyone sees "Edited by the host" on it. Earlier versions stay here, for you only.',
  );
  const epTa = E("textarea", "vf-ta vf-edit-ta");
  epTa.maxLength = 2000;
  epTa.rows = 4;
  epTa.setAttribute("aria-label", "Answer text");
  const epRow = E("div", "vf-crow");
  const epCancel = btn("vf-btn vf-btn-ghost vf-btn-sm", "Cancel");
  const epSave = btn("vf-btn vf-btn-primary vf-btn-sm", "Save edit");
  const epK = Kit.composer(epTa, { send: () => epSave.click(), mentions: true, verb: "save" });
  epRow.append(epK.count, epK.hint, epCancel, epSave);
  const epHistH = E("h3", "vf-pop-sub", "Earlier versions");
  const epHist = E("ol", "vf-history");
  epHist.setAttribute("aria-label", "Earlier versions");
  editPop.append(epH, epNote, epTa, epRow, epHistH, epHist);
  function fillHistory(ol, history) {
    ol.replaceChildren(
      ...(history || []).map((v) => {
        const li = E("li", "vf-hist");
        li.append(
          E(
            "span",
            "vf-hist-who",
            `${v.cid === "host" ? "The host" : disp(v.name)}, ${since(v.ts)}`,
          ),
          E("span", "vf-hist-t", v.text),
        );
        return li;
      }),
    );
  }
  function openEdit(qid, a, anchor) {
    ui.editing = { qid, ref: a.ref, cid: a.cid };
    epTa.value = a.text || "";
    epHist.replaceChildren();
    epHistH.hidden = epHist.hidden = !a.versions;
    if (a.versions)
      Core.cardHistory(qid, a.ref)
        .then((h) => {
          if (ui.editing?.ref === a.ref) fillHistory(epHist, h.history);
        })
        .catch(fail);
    ctx.fn.openSurface(editPop, anchor);
    requestAnimationFrame(() => epTa.focus());
  }
  epCancel.onclick = () => ctx.fn.closePop();
  epSave.onclick = () => {
    const e = ui.editing;
    const text = epTa.value.trim();
    if (!e) return;
    if (!text) {
      epTa.focus();
      return flash("An edit needs text. To take an answer away from everyone, hide it instead.");
    }
    epSave.disabled = true;
    Core.editCard(e.qid, e.ref, text)
      .then(() => {
        ctx.fn.closePop();
        flash('Edited. Everyone sees "Edited by the host" on it.');
      })
      .catch(fail)
      .finally(() => {
        epSave.disabled = false;
      });
  };
  const toggleHidden = (qid, a) =>
    Core.hideCard(qid, a.ref, !a.hidden)
      .then(() =>
        flash(
          a.hidden
            ? "Shown again to everyone."
            : "Hidden from everyone else and from Claude's digest. Its author still sees it, marked.",
        ),
      )
      .catch(fail);

  const devicePop = dialogEl("vf-pop vf-devicepop", { label: "Use on another device" });
  const qrBox = E("div", "vf-qr");
  const devField = E("input", "vf-input vf-share-url");
  devField.readOnly = true;
  devField.setAttribute("aria-label", "Your personal link");
  const devRow = E("div", "vf-crow");
  const devCopy = btn("vf-btn vf-btn-primary", "Copy link");
  devRow.append(E("span", "vf-spacer"), devCopy);
  const devWarn = E("p", "vf-devwarn");
  devicePop.append(
    E("h2", "vf-pop-title", "Use on another device"),
    E(
      "p",
      "vf-pop-note",
      "Scan this on your phone, or open the link in another browser. You stay the same person there, with your answers and votes.",
    ),
    qrBox,
    devField,
    devRow,
    devWarn,
  );

  const pairPop = dialogEl("vf-pop vf-devicepop vf-pairpop", {
    label: "Sign in on another device",
  });
  const pairNote = E("p", "vf-pop-note");
  const pairQr = E("div", "vf-qr");
  const pairCode = E("p", "vf-pair-code");
  const pairWhen = E("p", "vf-pop-note");
  const pairRow = E("div", "vf-crow");
  const pairNew = btn("vf-btn vf-btn-ghost vf-btn-sm", "New code");
  pairRow.append(E("span", "vf-spacer"), pairNew);
  const pairList = E("ul", "vf-pairlist");
  pairList.setAttribute("aria-label", "Signed-in devices");
  pairPop.append(
    E("h2", "vf-pop-title", "Sign in on another device"),
    pairNote,
    pairQr,
    pairCode,
    pairWhen,
    pairRow,
    E("h3", "vf-pop-sub", "Signed-in devices"),
    pairList,
  );

  const myCardAnchor = () =>
    ctx.dom.people.querySelector(".vf-person-me") ||
    (ctx.dom.gear.offsetParent ? ctx.dom.gear : ctx.dom.askTop);
  function openDevice() {
    const link = Core.personalLink();
    if (!link) return flash("Join first, then you can take this to another device.");
    devField.value = link;
    qrBox.replaceChildren(qrSvg(E, link));
    devWarn.replaceChildren(
      icon("alert"),
      E("span", null, "Keep this private: anyone with this link can answer, vote and chat as you."),
    );
    ctx.fn.openSurface(devicePop, myCardAnchor());
    devCopy.focus({ preventScroll: true });
  }
  devCopy.onclick = () =>
    copyOut(
      devField.value,
      "Link copied. Open it on your other device.",
      "Your link",
      devCopy,
      devField,
    );
  let pairT = 0;
  function newPairCode() {
    clearTimeout(pairT);
    pairQr.replaceChildren();
    pairCode.textContent = "";
    pairWhen.textContent = "Making a code…";
    pairNew.disabled = true;
    return Core.pairDevice()
      .then((j) => {
        const link = `${Core.guestLink()}${Core.state.guestKey ? "&" : "#"}pair=${j.code}`;
        pairQr.replaceChildren(
          Core.state.shareUrl
            ? qrSvg(E, link, "QR code that signs a device in as the host")
            : E(
                "p",
                "vf-pop-note",
                "Share the session first: the other device opens its link, which this one does not have yet.",
              ),
        );
        pairCode.textContent = `${j.code.slice(0, 4)}-${j.code.slice(4)}`;
        pairWhen.textContent = `Scan it with the other device's camera, or open the session's link there and choose Sign in with a code. It works once, for ${Math.round(j.expiresIn / 60)} minutes.`;
        pairT = setTimeout(() => {
          pairQr.replaceChildren();
          pairCode.textContent = "";
          pairWhen.textContent = "That code expired. Make a new one.";
        }, j.expiresIn * 1000);
      })
      .catch((e) => {
        pairWhen.textContent = Core.errorText(e);
      })
      .finally(() => {
        pairNew.disabled = false;
      });
  }
  pairNew.onclick = newPairCode;
  function fillPairList() {
    const mine = Core.ownerDevice();
    const devs = Core.state.ownerDevices || [];
    const sig = JSON.stringify(devs);
    if (pairList.dataset.sig === sig) return;
    pairList.dataset.sig = sig;
    pairList.replaceChildren(
      ...devs.map((d) => {
        const name = `${d.device ? d.device[0].toUpperCase() + d.device.slice(1) : "Device"}${d.browser ? ` (${d.browser})` : ""}${d.id === mine ? ", this one" : ""}`;
        const li = E("li", "vf-pair-dev");
        const out = btn("vf-btn vf-btn-ghost vf-btn-sm", "Sign out");
        out.setAttribute("aria-label", `Sign out ${name}`);
        out.onclick = () => {
          out.disabled = true;
          Core.revokeDevice(d.id)
            .then(() => flash(`${name} is signed out.`))
            .catch((e) => {
              out.disabled = false;
              fail(e);
            });
        };
        li.append(E("span", null, `${name}, signed in ${since(d.at)}`), out);
        return li;
      }),
    );
    if (!devs.length) pairList.append(E("li", "vf-pop-note", "None yet."));
  }
  function openPair() {
    const dev = Core.ownerDevice() != null;
    pairNote.textContent = dev
      ? "This device is signed in as the host. Make codes on the device where you opened your owner link."
      : "Be the host on your phone or another computer too. Each device gets its own sign-in, which you can sign out here; a new owner link signs out all of them.";
    for (const el of [pairQr, pairCode, pairWhen, pairRow]) el.hidden = dev;
    delete pairList.dataset.sig;
    fillPairList();
    ctx.fn.openSurface(pairPop, myCardAnchor());
    if (!dev) newPairCode();
  }

  const laterLine = (n) =>
    `${plural(n, "Later item")} will become tracker item${n === 1 ? "" : "s"}`;
  const laterTail = () => {
    const n = laterItems().length;
    return n ? ` ${laterLine(n)}.` : "";
  };
  newGuestBtn.onclick = guarded(
    {
      title: "Make a new guest link?",
      body: "The guest link you shared stops working: nobody new can join with it. People already here stay. You share the new link again.",
      ok: "Make new guest link",
    },
    () =>
      Core.newGuestLink()
        .then(() => {
          ctx.fn.openSurface(
            sharePop,
            ctx.dom.shareBtn.offsetParent ? ctx.dom.shareBtn : ctx.dom.gear,
          );
          flash("New guest link made. Share it again.");
        })
        .catch(fail),
  );
  newOwnerBtn.onclick = guarded(
    {
      title: "Make a new owner link?",
      body: "Your current owner link stops working everywhere, including other tabs that use it, and every device you signed in with a code is signed out. This page reloads with the new one: save it, or you lose host access.",
      ok: "Make new owner link",
    },
    () => Core.newOwnerLink().catch(fail),
  );
  endBtn.onclick = guarded(
    () =>
      !Core.state.ended && {
        title: "End the session?",
        ok: "End session",
        body: `Guests can no longer answer, vote, chat or post; they see the final tree. You can reopen it later.${laterTail()}`,
      },
    () => {
      const ending = !Core.state.ended;
      const tail = laterTail();
      Core.endSession(ending)
        .then(() => {
          ctx.fn.closePop();
          flash(
            ending ? `Session ended. Guests now see the final tree.${tail}` : "Session reopened.",
          );
        })
        .catch(fail);
    },
  );
  copyBtn.onclick = async () => {
    store.put("vf-share-ack", shareField.value);
    await copyOut(
      shareField.value,
      "Link copied. Send it to the people you want to ask.",
      "Invite link",
      copyBtn,
      shareField,
    );
    ctx.fn.render();
  };
  nativeShare.onclick = () =>
    navigator.share?.({ title: "Join the interview", url: shareField.value }).catch(() => {});

  function renderSettingsPopups(S, s, url, reshare) {
    for (const [k, b] of Object.entries(switches)) b.setAttribute("aria-checked", String(!!s[k]));
    for (const [k, b] of Object.entries(tierRows))
      b.setAttribute("aria-checked", String(s.prototypeTiers.includes(k)));
    switches.signoff.disabled = !s.voting;
    const nLater = laterItems().length;
    endNote.textContent = !S.ended && nLater ? `${laterLine(nLater)}.` : "";
    endNote.hidden = !endNote.textContent;
    if (shareField.value !== url) shareField.value = url;
    linkNote.textContent = `Anyone with this link can join. ${linkKeeps() ? "The link stays the same when the tunnel restarts." : "The link can change after the tunnel restarts."}`;
    nativeShare.hidden = !(navigator.share && phone.matches);
    shareNew.hidden = !reshare;
    shareNew.textContent =
      "New guest link, share again: the link people have from before no longer works.";
    endBtn.textContent = S.ended ? "Reopen session" : "End session";
    const gone = S.removed || [];
    removedHead.hidden = removedList.hidden = !gone.length;
    sync(
      removedList,
      gone,
      (p) => p,
      () => {
        const li = E("li", "vf-removed-item");
        const pa = ctx.fn.personActs(() => li._p);
        li.append(E("span", "vf-removed-name"), pa.view, pa.remove);
        li._k = pa;
        return li;
      },
      (li, p) => {
        li._p = p;
        li.firstChild.textContent = disp(nameOf(p));
        ctx.fn.paintPersonActs(li._k, p, "removed");
      },
    );
  }

  Object.assign(ctx, { laterLine, renderSettingsPopups });
  Object.assign(ctx.dom, {
    settingsPop,
    sharePop,
    keysPop,
    introPop,
    introBtn,
    decPop,
    dpList,
    dpEmpty,
    healthPop,
    editPop,
    devicePop,
    pairPop,
    newGuestBtn,
    newOwnerBtn,
    endBtn,
  });
  Object.assign(ctx.fn, {
    linkKeeps,
    fillDecisions,
    openDecisions,
    openHealth,
    fillHistory,
    openEdit,
    toggleHidden,
    openDevice,
    openPair,
    openIntro,
    fillPairList,
  });
}
