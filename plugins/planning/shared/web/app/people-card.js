import { AV, COLOR_NAMES, COMFORT } from "./dom.js";

export function initPeopleCard(ctx) {
  const {
    Core,
    E,
    root,
    ui,
    store,
    on,
    btn,
    ibtn,
    lbtn,
    swRow,
    dialogEl,
    guarded,
    flash,
    fail,
    st,
    disp,
    isMe,
    youOr,
    since,
    awayFor,
    nameOf,
    removeAsk,
    whoLine,
    qById,
    prefs,
    setPrefs,
    claudePref,
    TTS,
    SR,
    SPEECH,
    offerFile,
    WELCOME_SEEN,
  } = ctx;

  const pcard = dialogEl("vf-pop vf-pcard", { label: "Person" });
  pcard._onClose = () => {
    ui.pcard = null;
    ui.renaming = false;
    ui.renameFor = null;
    ui.renameDraft = null;
  };

  function personActs(getPid, menu, onRename) {
    const c = menu ? "vf-menu-item" : "vf-btn vf-btn-ghost vf-btn-sm";
    const rename = btn(`${c} vf-pa-rename`, "Rename");
    rename._on = !!onRename;
    rename.onclick = () => onRename(getPid(), rename);
    const view = btn(`${c} vf-hp-view`, "View all");
    const lead = btn(`${c} vf-toggle vf-pa-lead`, "Leader");
    const trust = btn(`${c} vf-toggle vf-pa-trust`, "Trusted");
    const merge = btn(`${c} vf-pa-merge`, "Merge…");
    const remove = btn(`${c} ${menu ? "vf-menu-danger" : "vf-btn-danger"} vf-pa-remove`, "Remove");
    const gone = () => (Core.state.removed || []).includes(getPid());
    view.onclick = () => ctx.fn.openPersonView(getPid(), view);
    lead.onclick = () => {
      const p = getPid();
      const was = Core.state.leaders.includes(p);
      Core.setLeader(p, !was)
        .then(() => flash(was ? "Leader removed." : "Leader added."))
        .catch(fail);
    };
    trust.onclick = () => {
      const p = getPid();
      const was = Core.state.trusted.includes(p);
      Core.setTrusted(p, !was)
        .then(() => flash(was ? "Trust removed." : "Trusted."))
        .catch(fail);
    };
    merge.onclick = () => {
      const p = getPid();
      if (ui.pop === pcard && ui.pcard?.pid === p) {
        ui.mergeFrom = ui.mergeFrom === p ? "" : p;
        ui.mergeTo = "";
        fillPcard();
        return;
      }
      showCard(merge, true, { pid: p, name: nameOf(p) });
      ui.mergeFrom = p;
      ui.mergeTo = "";
      fillPcard();
    };
    remove.onclick = guarded(
      () => !gone() && removeAsk(nameOf(getPid())),
      () => {
        const p = getPid();
        const out = gone();
        Core.removePerson(p, !out)
          .then(() =>
            flash(
              out
                ? "Restored. Their content shows again."
                : `${disp(nameOf(p))} was removed. Their content is hidden; restore them from Settings.`,
            ),
          )
          .catch(fail);
      },
    );
    return { rename, view, lead, trust, merge, remove };
  }
  function paintPersonActs(k, pid, here) {
    const S = Core.state;
    const name = disp(nameOf(pid));
    const out = (S.removed || []).includes(pid);
    const known = !!S.people && pid in S.people;
    k.lead.setAttribute("aria-pressed", String(S.leaders.includes(pid)));
    k.trust.setAttribute("aria-pressed", String(S.trusted.includes(pid)));
    k.lead.setAttribute("aria-label", `Leader: ${name}`);
    k.trust.setAttribute("aria-label", `Trusted: ${name}`);
    k.lead.hidden = k.trust.hidden = out || !known;
    k.merge.hidden = out || here === "view";
    k.merge.setAttribute("aria-label", `Merge ${name} into someone`);
    k.merge.setAttribute("aria-expanded", String(ui.mergeFrom === pid));
    k.remove.textContent = out ? "Restore" : "Remove";
    k.remove.hidden = !known;
    k.remove.setAttribute("aria-label", `${k.remove.textContent} ${name}`);
    k.view.hidden = here === "view";
    k.view.setAttribute("aria-label", `View everything ${name} did`);
    k.rename.hidden = !k.rename._on || out || !known;
    k.rename.setAttribute("aria-label", `Rename ${name}`);
  }

  let hoverT = 0;
  let hideT = 0;
  const pidEl = (t) => t?.closest?.("[data-pid]");
  function showCard(el, pinned, who = el.dataset) {
    clearTimeout(hoverT);
    clearTimeout(hideT);
    if (pinned) ctx.fn.closePop();
    ui.pcard = { pid: who.pid, name: who.name || "", anchor: el, pinned, sig: "" };
    ui.mergeFrom = "";
    ui.mergeTo = "";
    ui.renaming = false;
    ui.renameFor = null;
    ui.renameDraft = null;
    pcard.hidden = false;
    fillPcard();
    ctx.fn.placeNear(pcard, el);
    if (pinned) {
      ui.pop = pcard;
      pcard._anchor = el;
      pcard.querySelector("button")?.focus({ preventScroll: true });
    }
  }
  function hideCard() {
    clearTimeout(hoverT);
    if (!ui.pcard) return;
    if (ui.pop === pcard) ctx.fn.closePop();
    else {
      pcard.hidden = true;
      ui.pcard = null;
    }
  }
  on(root, "pointerover", (e) => {
    if (e.pointerType !== "mouse" || (ui.pop && ui.pop !== pcard) || ui.pcard?.pinned) return;
    if (e.target.closest(".vf-pcard")) {
      clearTimeout(hideT);
      return;
    }
    const el = pidEl(e.target);
    if (!el) return;
    clearTimeout(hideT);
    if (ui.pcard?.anchor === el) return;
    clearTimeout(hoverT);
    hoverT = setTimeout(() => showCard(el, false), 280);
  });
  on(root, "pointerout", (e) => {
    if (e.pointerType !== "mouse") return;
    const from = pidEl(e.target) || e.target.closest(".vf-pcard");
    if (!from) return;
    const to = e.relatedTarget;
    if (to && (from.contains(to) || pcard.contains(to) || ui.pcard?.anchor?.contains(to))) return;
    clearTimeout(hoverT);
    if (ui.pcard && !ui.pcard.pinned) hideT = setTimeout(hideCard, 160);
  });
  on(root, "focusin", (e) => {
    const el = e.target;
    if (el.dataset?.pid && !ui.pop && !el.closest(".vf-pcard") && el.matches(":focus-visible"))
      showCard(el, false);
  });
  on(root, "focusout", (e) => {
    if (ui.pcard && !ui.pcard.pinned && e.target.dataset?.pid) hideCard();
  });
  on(root, "click", (e) => {
    const el = pidEl(e.target);
    if (!el || el.closest(".vf-pcard")) return;
    const host = el.closest("button");
    if (host && !host.classList.contains("vf-person")) return;
    e.preventDefault();
    if (ui.pop === pcard && ui.pcard?.pid === el.dataset.pid) return ctx.fn.closePop();
    showCard(el, true);
  });
  on(root, "keydown", (e) => {
    if (
      (e.key === "Enter" || e.key === " ") &&
      e.target.dataset?.pid &&
      e.target.getAttribute("role") === "button"
    ) {
      e.preventDefault();
      showCard(e.target, true);
    }
  });

  function roleOf(pid) {
    const S = Core.state;
    if ((S.ownerPid && pid === S.ownerPid) || S.presence.some((p) => p.cid === pid && p.owner))
      return "Host";
    if (S.leaders.includes(pid)) return "Leader";
    if (S.trusted.includes(pid)) return "Trusted";
    return "Guest";
  }
  function showWelcomeAgain() {
    store.put(WELCOME_SEEN(), false);
    setPrefs({ tour: null });
    hideCard();
    if (Core.me.isOwner) {
      ctx.fn.render();
      return ctx.fn.startTour(null);
    }
    ui.orientHidden = false;
    ui.welcomeAgain = true;
    ctx.fn.showMode("focus");
    ctx.fn.render();
    ctx.dom.scroll.scrollTop = 0;
    ctx.dom.orStart.focus({ preventScroll: true });
  }
  function avatarUps(pid, mine) {
    const list = (mine ? Core.state.myUploads : Core.state.uploads) || [];
    return {
      done: list.find((u) => u.avatar && u.cid === pid && u.status === "done"),
      going:
        mine &&
        list.find((u) => u.avatar && ["offered", "accepted", "uploading"].includes(u.status)),
    };
  }
  const avatarSig = (pid) => {
    const a = avatarUps(pid, isMe(pid));
    return [a.done?.id, a.done?.shown, a.going?.status, st().uploads, st().showNames];
  };
  function avatarControls(pid, mine, k) {
    const box = E("div", "vf-pavatar");
    const { done, going } = avatarUps(pid, mine);
    const owner = Core.me.isOwner;
    const say = (t) => box.append(E("p", "vf-pop-note", t));
    if (!mine && done) {
      const prev = E("img", "vf-pavatar-prev");
      prev.alt = `${disp(nameOf(pid, ""))}'s picture`;
      Core.uploadImage(done.id).then(
        (u) => {
          prev.src = u;
        },
        () => prev.remove(),
      );
      box.append(prev);
    }
    if (!st().showNames) say("Pictures are hidden while names are.");
    if (mine && going)
      say(
        going.status === "offered"
          ? "Your new picture waits for the host to accept it."
          : "Sending your new picture.",
      );
    if (done && !done.shown && pid !== "host")
      say(
        mine
          ? "Only you and the host see it until the host approves it."
          : "Waiting for your approval before others see it.",
      );
    const row = E("div", "vf-crow");
    if (mine) {
      if (st().uploads || owner) {
        const input = E("input");
        input.type = "file";
        input.accept = "image/png,image/jpeg,image/webp";
        input.hidden = true;
        const pick = k(
          btn("vf-btn vf-btn-ghost vf-btn-sm", done ? "Replace picture" : "Choose a picture"),
          "avPick",
        );
        pick.onclick = () => input.click();
        input.onchange = () => {
          const f = input.files?.[0];
          input.value = "";
          if (f) offerFile(f, "", true).catch((e) => flash(e?.error || Core.errorText(e)));
        };
        row.append(input, pick);
      } else say("The host has pictures off in this session.");
    }
    if (!mine && owner && done && !done.shown) {
      const ok = k(btn("vf-btn vf-btn-primary vf-btn-sm vf-upapprove", "Approve picture"), "avOk");
      ok.onclick = () =>
        Core.uploadAct(done.id, "approve")
          .then(() => flash("Approved. Everyone sees the picture now."))
          .catch(fail);
      row.append(ok);
    }
    if (done && (mine || owner)) {
      const x = k(btn("vf-btn vf-btn-ghost vf-btn-sm", "Remove picture"), "avX");
      x.onclick = guarded(
        {
          title: "Remove the picture?",
          ok: "Remove picture",
          body: "Initials on the color show in its place, and it is deleted from the host's computer.",
        },
        () =>
          Core.uploadAct(done.id, "remove")
            .then(() => flash("Picture removed."))
            .catch(fail),
      );
      row.append(x);
    }
    if (row.childElementCount) box.append(row);
    return box;
  }

  function fillPcard() {
    const c = ui.pcard;
    if (!c) return;
    const S = Core.state;
    const pid = c.pid;
    const name = nameOf(pid, c.name);
    const here = S.presence.find((p) => p.cid === pid);
    const role = roleOf(pid);
    const joined = S.people?.[pid]?.ts;
    const me = isMe(pid);
    const owner = Core.me.isOwner;
    const q = here?.q && qById(here.q);
    const ab = owner && !me && S.aboutYou?.[pid];
    const sig = JSON.stringify([
      pid,
      name,
      role,
      ab,
      here?.q,
      q?.text,
      here?.away,
      here && awayFor(here),
      me && Core.isAway(),
      joined,
      c.pinned,
      ui.mergeFrom,
      ui.mergeTo,
      ui.renameFor === pid,
      me && [
        ctx.myMode(),
        ui.renaming,
        claudePref(),
        st().hideClaude,
        !!prefs().autoAdvance,
        !!prefs().readAloud,
        !!prefs().dictate,
        SPEECH.local,
        S.myAbout,
      ],
      Core.colorIdOf(pid),
      Core.avatarOf(pid),
      avatarSig(pid),
      owner,
      S.leaders,
      S.trusted,
      owner && ui.mergeFrom && Object.keys(S.people || {}),
    ]);
    if (c.sig === sig) return;
    const refocus = pcard.contains(document.activeElement)
      ? document.activeElement.dataset.k
      : null;
    c.sig = sig;
    const head = E("div", "vf-pc-head");
    const who = E("div", "vf-pc-who");
    who.append(
      E("span", "vf-pc-name", youOr(pid, name)),
      E("span", `vf-role vf-role-${role.toLowerCase()}`, role),
    );
    head.append(Core.avatar(pid, name, AV.xl), who);
    const facts = E("dl", "vf-pc-facts");
    const fact = (k, v) => facts.append(E("dt", null, k), E("dd", null, v));
    fact(
      "Now",
      here
        ? `${here.away ? `Away${awayFor(here)}. ` : ""}${q ? `${q.id}: ${q.text}` : "Here, between questions"}`
        : "Offline: not here right now",
    );
    if (joined) fact("Joined", since(joined));
    if (ab) fact("Tech comfort", COMFORT[ab.techComfort]);
    if (ab?.note) {
      fact("Their note", ab.note);
      facts.lastChild.className = "vf-pc-note";
    }
    const parts = [head, facts];
    const k = (b, key) => {
      b.dataset.k = key;
      return b;
    };
    const focusField = (key) => {
      const i = pcard.querySelector(`[data-k="${key}"]`);
      i?.focus();
      i?.select();
    };
    const renameForm = ({ keys: [kIn, kCancel, kSave], value, label, end, back, send, said }) => {
      const f = E("form", "vf-rename");
      const inp = E("input", "vf-input");
      inp.maxLength = 40;
      inp.value = ui.renameDraft ?? value;
      inp.setAttribute("aria-label", label);
      k(inp, kIn);
      inp.oninput = () => {
        ui.renameDraft = inp.value;
      };
      const row = E("div", "vf-crow");
      const cancel = k(btn("vf-btn vf-btn-ghost vf-btn-sm", "Cancel"), kCancel);
      const save = k(E("button", "vf-btn vf-btn-primary vf-btn-sm", "Save name"), kSave);
      save.type = "submit";
      row.append(cancel, save);
      f.append(inp, row);
      cancel.onclick = () => {
        end();
        ui.renameDraft = null;
        fillPcard();
        pcard.querySelector(`[data-k="${back}"]`)?.focus();
      };
      f.onsubmit = (e) => {
        e.preventDefault();
        const v = inp.value.trim();
        if (!v) return inp.focus();
        save.disabled = true;
        send(v)
          .then((j) => {
            end();
            ui.renameDraft = null;
            flash(said(j.name, v));
            fillPcard();
          })
          .catch(fail)
          .finally(() => {
            save.disabled = false;
          });
      };
      return f;
    };
    if (c.pinned)
      parts.unshift(
        k(
          ibtn(
            "vf-tbtn vf-icon-btn vf-popx",
            "x",
            `Close ${me ? "your card" : `${disp(name)}'s card`}`,
          ),
          "x",
        ),
      );
    if (me) {
      const t = ctx.themeToggle(fillPcard);
      for (const [i, b] of t.querySelectorAll("button").entries()) k(b, "t" + i);
      parts.push(E("h3", "vf-pop-sub", "Theme, just for you"), t);
      const mine = Core.colorIdOf(pid);
      const colors = E("div", "vf-pcolors");
      colors.setAttribute("role", "group");
      colors.setAttribute("aria-label", "Your color");
      Core.COLORS.forEach((id, i) => {
        const nm = COLOR_NAMES[i];
        const b = k(btn("vf-pcolor"), "pc" + id);
        b.style.setProperty("--av", `var(--pc-${id})`);
        b.title = nm;
        b.setAttribute("aria-label", nm);
        b.setAttribute("aria-pressed", String(mine === id));
        b.onclick = () =>
          Core.setColor(id)
            .then(() => flash(`Your color is now ${nm.toLowerCase()}.`))
            .catch(fail);
        colors.append(b);
      });
      parts.push(E("h3", "vf-pop-sub", "Your color"), colors);
      parts.push(E("h3", "vf-pop-sub", "Your picture"), avatarControls(pid, true, k));
      const prefVal = claudePref();
      const sessWant = st().hideClaude ? "answerFirst" : "always";
      const eff = prefVal === "session" ? sessWant : prefVal;
      const cseg = E("div", "vf-seg vf-seg-sm");
      cseg.setAttribute("role", "group");
      cseg.setAttribute("aria-label", "Claude's take");
      for (const [v, l] of [
        ["answerFirst", "Answer first"],
        ["always", "Always show"],
      ]) {
        const b = k(btn("vf-seg-btn", l), "cp" + v);
        b.setAttribute("aria-pressed", String(eff === v));
        b.onclick = () => {
          setPrefs({ claudeTake: v });
          fillPcard();
          ctx.fn.render();
        };
        cseg.append(b);
      }
      parts.push(E("h3", "vf-pop-sub", "Claude's take"), cseg);
      const advOn = !!prefs().autoAdvance;
      const adv = k(swRow("Go to the next question after I answer"), "adv");
      adv.classList.add("vf-advsw");
      adv.setAttribute("aria-checked", String(advOn));
      adv.onclick = () => {
        setPrefs({ autoAdvance: !advOn });
        if (advOn) ctx.fn.stopAdvance();
        fillPcard();
      };
      const again = k(
        lbtn("vf-menu-item vf-menu-plain vf-tour-again", "help", "Show the tour again"),
        "tourAgain",
      );
      again.onclick = showWelcomeAgain;
      parts.push(adv);
      const sw = (key, cls, isOn, text, flip) => {
        const b = k(swRow(text), key);
        b.classList.add(cls);
        b.setAttribute("aria-checked", String(isOn));
        b.onclick = () => {
          setPrefs(flip);
          fillPcard();
          ctx.fn.render();
        };
        return b;
      };
      if (TTS) {
        const isOn = !!prefs().readAloud;
        parts.push(sw("read", "vf-readsw", isOn, "Read questions aloud", { readAloud: !isOn }));
      }
      if (SR) {
        const isOn = !!prefs().dictate;
        const d = sw("dict", "vf-dictsw", isOn, "Dictate answers and comments", { dictate: !isOn });
        parts.push(d);
        if (isOn && !SPEECH.local) {
          const note = E(
            "p",
            "vf-pop-note vf-dictnote",
            "Your browser may send what you say to its maker's speech service to turn it into text.",
          );
          note.id = "vf-dictnote";
          d.setAttribute("aria-describedby", note.id);
          parts.push(note);
        }
      }
      parts.push(again);
      if (c.pinned && !owner) {
        const a = S.myAbout || {};
        const aseg = E("div", "vf-seg vf-seg-sm vf-about");
        aseg.setAttribute("role", "group");
        aseg.setAttribute("aria-label", "How comfortable are you with tech?");
        const note = k(E("input", "vf-input vf-about-note"), "an");
        note.maxLength = 200;
        note.placeholder = "Anything else the host should know (optional)";
        note.setAttribute("aria-label", "A note for the host");
        note.value = ui.aboutDraft ?? a.note ?? "";
        note.oninput = () => {
          ui.aboutDraft = note.value;
        };
        const save = (comfort) =>
          Core.setAboutYou(comfort, note.value.trim())
            .then(() => {
              ui.aboutDraft = null;
              flash("Saved. Only the host sees it.");
            })
            .catch(fail);
        for (const [v, l] of Object.entries(COMFORT)) {
          const b = k(btn("vf-seg-btn", l), "ab" + v);
          b.setAttribute("aria-pressed", String(a.techComfort === v));
          b.onclick = () => save(v);
          aseg.append(b);
        }
        const saveNote = k(btn("vf-btn vf-btn-ghost vf-btn-sm", "Save note"), "as");
        saveNote.hidden = !a.techComfort;
        saveNote.onclick = () => save(a.techComfort);
        parts.push(
          E("h3", "vf-pop-sub", "About you (optional, only the host sees it)"),
          E("p", "vf-pop-note", "How comfortable are you with tech?"),
          aseg,
          note,
          saveNote,
        );
      }
      if (c.pinned) {
        const awayB = k(
          lbtn(
            "vf-menu-item vf-menu-plain vf-away-btn",
            "moon",
            Core.isAway() ? "You show as Away. Any key or tap ends it" : "Show me as Away",
          ),
          "away",
        );
        awayB.setAttribute("aria-pressed", String(Core.isAway()));
        awayB.onclick = () => {
          if (awayB.getAttribute("aria-pressed") === "true" || Core.isAway()) return;
          Core.setAway(true);
          flash("You show as Away until you next type, click or tap.");
          fillPcard();
        };
        const dev = k(
          lbtn(
            "vf-menu-item vf-menu-plain",
            "device",
            owner ? "Sign in on another device" : "Use on another device",
          ),
          owner ? "pair" : "device",
        );
        dev.onclick = owner ? ctx.fn.openPair : ctx.fn.openDevice;
        parts.push(awayB, dev);
      }
      if (ui.renaming) {
        parts.push(
          renameForm({
            keys: ["rn", "rc", "rs"],
            value: Core.me.name,
            label: "Your name",
            end: () => {
              ui.renaming = false;
            },
            back: "rename",
            send: (v) => Core.rename(v),
            said: (got, v) =>
              got === v
                ? `You are now ${got}.`
                : `Someone already uses that name, so you are ${got}.`,
          }),
        );
      } else if (c.pinned) {
        const rn = k(lbtn("vf-menu-item vf-menu-plain", "pencil", "Change my name"), "rename");
        rn.onclick = () => {
          ui.renaming = true;
          fillPcard();
          focusField("rn");
        };
        parts.push(rn);
      }
    }
    if (owner && c.pinned && !me && avatarUps(pid, false).done)
      parts.push(E("h3", "vf-pop-sub", "Their picture"), avatarControls(pid, false, k));
    if (owner && c.pinned && !me && role !== "Host" && S.people) {
      const acts = E("div", "vf-pc-acts");
      const pa = personActs(
        () => pid,
        true,
        (p) => {
          ui.renameFor = p;
          ui.renameDraft = null;
          fillPcard();
          focusField("rnp");
        },
      );
      for (const [kk, b] of Object.entries(pa)) k(b, "pa-" + kk);
      paintPersonActs(pa, pid, "card");
      acts.append(pa.rename, pa.view, pa.lead, pa.trust, pa.merge, pa.remove);
      parts.push(acts);
      if (ui.renameFor === pid) {
        parts.push(
          renameForm({
            keys: ["rnp", "rpc", "rps"],
            value: nameOf(pid),
            label: `New name for ${disp(nameOf(pid))}`,
            end: () => {
              ui.renameFor = null;
            },
            back: "pa-rename",
            send: (v) => Core.renamePerson(pid, v),
            said: (got, v) =>
              got === v
                ? `Renamed to ${got}.`
                : `Someone already uses that name, so they are ${got}.`,
          }),
        );
      }
      if (ui.mergeFrom === pid) {
        const box = E("div", "vf-merge");
        if (ui.mergeTo) {
          const toMe = isMe(ui.mergeTo);
          const toName = toMe ? "me (owner)" : disp(nameOf(ui.mergeTo));
          const toWhom = toMe ? "you" : toName;
          const row = E("div", "vf-crow");
          const cancel = k(btn("vf-btn vf-btn-ghost vf-btn-sm", "Cancel"), "mc");
          const go = k(btn("vf-btn vf-btn-primary vf-btn-sm", `Merge into ${toName}`), "mg");
          const moves = `${disp(name)}'s answers, votes, chat and suggestions move to ${toWhom}, and ${disp(name)} goes away. This cannot be undone.`;
          cancel.onclick = () => {
            ui.mergeTo = "";
            fillPcard();
          };
          go.onclick = guarded(
            { title: `Merge ${disp(name)} into ${toName}?`, ok: "Merge", body: moves },
            () => {
              go.disabled = true;
              Core.merge(pid, ui.mergeTo)
                .then(() => {
                  flash(`Merged ${disp(name)} into ${toName}.`);
                  ctx.fn.closePop();
                })
                .catch((e) => {
                  go.disabled = false;
                  flash(`Not merged: ${e?.message || Core.errorText(e)}`);
                });
            },
          );
          row.append(cancel, go);
          box.append(E("p", "vf-pop-note", moves), row);
        } else {
          const others = Object.entries(S.people || {})
            .filter(([p]) => p !== pid)
            .sort((a, b) => isMe(b[0]) - isMe(a[0]) || a[1].name.localeCompare(b[1].name));
          const ul = E("ul", "vf-merge-list");
          ul.setAttribute("aria-label", `Merge ${disp(name)} into`);
          for (const [p, v] of others) {
            const b = k(btn("vf-merge-item"), "m:" + p);
            b.append(...whoLine(p, v.name, v.ts, AV.m, true));
            b.onclick = () => {
              ui.mergeTo = p;
              fillPcard();
            };
            const li = E("li");
            li.append(b);
            ul.append(li);
          }
          box.append(
            E("p", "vf-pop-note", `Pick who ${disp(name)} really is.`),
            others.length ? ul : E("p", "vf-empty vf-empty-sm", "No one else to merge into."),
          );
        }
        parts.push(box);
      }
    }
    pcard.replaceChildren(...parts);
    pcard.setAttribute("aria-label", disp(name));
    if (refocus)
      pcard.querySelector(`[data-k="${CSS.escape(refocus)}"]`)?.focus({ preventScroll: true });
  }

  ctx.dom.pcard = pcard;
  Object.assign(ctx.fn, { personActs, paintPersonActs, showCard, hideCard, fillPcard, roleOf });
}
