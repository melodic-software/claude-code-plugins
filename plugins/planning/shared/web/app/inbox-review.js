import { setKids } from "./dom.js";

const REV_WORD = {
  waiting: "Waiting",
  running: "Running",
  failed: "Failed",
  unshared: "Not shared",
  shared: "Shared",
  declined: "Declined",
};

export function initInboxReview(ctx) {
  const {
    Core,
    E,
    ui,
    store,
    btn,
    claudeAv,
    pref,
    disp,
    isMe,
    since,
    whoLine,
    qById,
    notes,
    clampBox,
    fillClamp,
    flash,
    hideToast,
    placeToast,
    toastTxt,
    toastAct,
    toastState,
    inbox,
    popsUp,
    alertable,
    revNeeds,
    needItems,
    ixOffOf,
    histKey,
    ixWhere,
    GEN_LABEL,
    GEN_Q,
  } = ctx;

  function revRows(S) {
    const res = [];
    for (const [qid, lst] of Object.entries(S.research || {}))
      for (const x of lst) res.push({ qid: qid === Core.GENERAL ? "" : qid, x });
    const byReq = new Map(res.filter((e) => e.x.requestId).map((e) => [e.x.requestId, e]));
    const reqs = S.requests || [];
    const asked = new Set(reqs.map((r) => r.id));
    const st2 = (r, x) =>
      r && r.status !== "done"
        ? { pending: "waiting", running: "running", failed: "failed", declined: "declined" }[
            r.status
          ]
        : x?.published
          ? "shared"
          : x?.private
            ? "private"
            : "unshared";
    const rows = reqs.map((r) => {
      const e = byReq.get(r.id);
      return { key: "r:" + r.id, r, x: e?.x, qid: r.qid, ts: r.ts, st: st2(r, e?.x) };
    });
    for (const e of res)
      if (!e.x.requestId || !asked.has(e.x.requestId))
        rows.push({ key: "x:" + e.x.id, x: e.x, qid: e.qid, ts: e.x.ts, st: st2(null, e.x) });
    return rows.sort((a, b) => b.ts - a.ts);
  }
  function openReview(key) {
    const S = Core.state;
    const row = revRows(S).find((r) => r.key === key);
    const q = needItems(S).q.find((i) => i.id === key);
    const tab = (row ? revNeeds(row) : !!q) ? "needs" : "history";
    const ck = row ? row.st : q?.ck;
    ui.ixTab = tab;
    const off = ixOffOf(tab);
    if (ck && off.includes(ck)) {
      ui.ixOff[tab] = off.filter((x) => x !== ck);
      store.put("vf-ix-off", ui.ixOff);
    }
    if (tab === "history") ui.more[histKey()] = Number.POSITIVE_INFINITY;
    const { bellPop, bellBtn, revList, histRev, needQ, histQ } = ctx.dom;
    if (ui.pop !== bellPop) ctx.fn.openBell(bellBtn.offsetParent ? bellBtn : ctx.tabBtns.more);
    ctx.fn.render();
    ctx.fn.ringRow(row ? [revList, histRev] : [needQ, histQ], key);
  }
  function makeRev() {
    const li = ctx.fn.makeReq();
    const k = li._k;
    li.classList.add("vf-revrow");
    k.tarea.rows = 3;
    const stat = E("span", "vf-chip vf-ixchip vf-revstat");
    const dot = E("span", "vf-ndot");
    k.kind.after(stat);
    k.status.after(dot);
    const res = E("div", "vf-rev-res");
    const lbl = E("div", "vf-qa-lbl");
    const rwho = E("span", "vf-meta vf-rev-who");
    lbl.append(claudeAv(16), E("span", null, "Claude"), rwho);
    const sum = clampBox("vf-qa-txt");
    const ra = E("div", "vf-acts");
    const open = btn("vf-btn vf-btn-ghost vf-btn-sm vf-rev-open", "Open");
    const seen = () => {
      const keys = li._unread || [];
      if (keys.length)
        Core.readInbox(keys, Object.fromEntries(keys.map((kk) => [kk, "open"]))).catch(() => {});
    };
    const {
      discard,
      publish: share,
      takeDown,
    } = ctx.fn.resActs(
      () => li._row.x,
      () => qById(li._row.qid),
      () => seen(),
    );
    ra.append(open, discard, share, takeDown);
    res.append(lbl, sum, ra);
    li.append(res);
    open.onclick = () => k.qref.onclick();
    k.rerun.addEventListener("click", seen);
    k.qref.onclick = () => {
      seen();
      ctx.fn.closePop();
      const r = li._row;
      if (!r.qid) return ctx.fn.openGeneral(r.x ? "x:" + r.x.id : "r:" + r.r.id);
      if (!r.x) return ctx.fn.showRequest(r.qid, r.r.id);
      ctx.fn.showMode("focus");
      ctx.fn.showResult(r.qid, r.x.id);
    };
    Object.assign(k, { stat, dot, res, rwho, sum, publish: share, discard, takeDown });
    return li;
  }
  function fillRev(li, row) {
    const k = li._k;
    const x = row.x;
    const q = qById(row.qid);
    const qLine = q ? `${q.id}: ${q.text}` : "";
    li._row = row;
    if (row.r) {
      ctx.fn.fillReq(li, row.r);
      if (row.r.status === "done" || row.r.status === "declined") {
        for (const b of [k.edit, k.save, k.cancel, k.decline, k.run, k.failB, k.rerun])
          b.hidden = true;
        k.fresh.hidden = true;
        li.classList.remove("vf-ritem-fresh");
      }
    } else {
      li._r = null;
      k.kind.textContent = x.own ? "Their own Claude" : "Claude";
      k.kind.className = "vf-chip vf-chip-quiet";
      k.qref.textContent = qLine || `${GEN_LABEL}: ${GEN_Q.text}`;
      setKids(
        k.who,
        x.byCid ? whoLine(x.byCid, x.by, x.ts) : [E("span", "vf-card-time", since(x.ts))],
      );
      k.status.hidden = true;
      k.fresh.hidden = true;
      k.tarea.hidden = true;
      k.text.hidden = !x.ask;
      if (x.ask)
        fillClamp(k.text, "rx:" + x.id, x.ask, `What ${disp(x.by || "someone")} asked`, qLine);
      for (const b of [k.edit, k.save, k.cancel, k.decline, k.run, k.failB, k.rerun, k.move])
        b.hidden = true;
    }
    k.stat.textContent =
      row.st === "private" ? (x.takenDown ? "Taken down" : "Just me") : REV_WORD[row.st];
    k.stat.dataset.stat = row.st;
    if (row.st !== "private" && (row.r?.justMe || x?.justMe)) k.stat.textContent += ", just me";
    li.dataset.stat = row.st;
    li._unread = inbox()
      .filter(
        (i) =>
          i.unread &&
          (i.key === "run:" + row.r?.id ||
            i.key === "fail:" + row.r?.id ||
            (x && i.key === "share:" + x.id)),
      )
      .map((i) => i.key);
    k.dot.hidden = !li._unread.length;
    k.res.hidden = !x;
    if (!x) return;
    k.rwho.textContent = x.published
      ? "Everyone sees it"
      : x.takenDown
        ? "Taken down: only you and the asker see it"
        : x.private
          ? "Just me: only you and the asker see it"
          : "Only you see it until you share it";
    fillClamp(k.sum, "rv:" + x.id, x.summary, "Claude's answer", qLine || GEN_LABEL);
    ctx.fn.paintResActs(k, x);
  }

  const ALERT_ONE = {
    join: (i) => `${disp(i.by)} asks to join.`,
    run: (i) => `${disp(i.by)} asked Claude ${ixWhere(i)}. Run it from the Inbox.`,
    report: (i) => `${disp(i.by)} reported a problem.`,
    share: (i) => `Claude answered ${ixWhere(i)}. Share it from the Inbox.`,
    merge: (i) => `${disp(i.by)} asks to be joined with an earlier name.`,
    fail: (i) => `Claude could not answer ${disp(i.by)}'s request ${ixWhere(i)}.`,
  };
  const ALERT_MANY = {
    join: (n) => `${n} people ask to join`,
    run: (n) => `${n} requests wait on you`,
    report: (n) => `${n} problem reports wait on you`,
    share: (n) => `${n} answers wait for Share`,
    merge: (n) => `${n} merge requests wait on you`,
    fail: (n) => `${n} requests failed`,
  };
  function alertToast() {
    const live = new Map(
      inbox()
        .filter(alertable)
        .map((i) => [i.key, i]),
    );
    ui.alertKeys = (ui.alertKeys || []).filter((k) => live.has(k));
    const items = ui.alertKeys.map((k) => live.get(k));
    if (!items.length) return null;
    if (items.length === 1)
      return [
        ALERT_ONE[items[0].kind](items[0]),
        { label: "Open", run: () => ctx.fn.openInboxItem(items[0]) },
      ];
    const kinds = new Set(items.map((i) => i.kind));
    const n = items.length;
    return [
      kinds.size === 1 ? ALERT_MANY[items[0].kind](n) : `${n} things wait on you`,
      {
        label: "Open Inbox",
        run: () => {
          ui.ixTab = "needs";
          if (ui.pop === ctx.dom.bellPop) ctx.fn.render();
          else ctx.fn.openBell(ctx.dom.bellBtn.offsetParent ? ctx.dom.bellBtn : ctx.tabBtns.more);
        },
      },
    ];
  }
  function hostAlerts(fresh) {
    const { showing, queued } = toastState();
    if (fresh.length)
      ui.alertKeys = [...(showing || queued || ui.alertOpen ? ui.alertKeys || [] : []), ...fresh];
    if (showing) {
      const r = alertToast();
      if (!r) {
        ui.alertOpen = false;
        hideToast();
        return;
      }
      toastAct.onclick = () => {
        ui.alertOpen = false;
        hideToast();
        r[1].run();
      };
      if (toastAct.textContent !== r[1].label) toastAct.textContent = r[1].label;
      if (toastTxt.textContent !== r[0]) {
        toastTxt.textContent = r[0];
        placeToast();
      }
    } else if (ui.alertOpen && !queued && !alertToast()) ui.alertOpen = false;
    else if (fresh.length && !queued && !ui.alertOpen) flash(alertToast, null, "alert");
  }
  function notices(S) {
    if (!Core.live || !Core.me.cid) return;
    const seen = ui.notified;
    const first = !seen._primed;
    const owner = Core.me.isOwner;
    const muted = new Set(pref("mute", []));
    const note = (key, val, msg, action, kind) => {
      if (seen[key] === val) return;
      const had = key in seen;
      seen[key] = val;
      if (!owner && !first && (had || action?.isNew) && msg && !muted.has(kind))
        flash(msg, action?.run ? action : null);
    };
    for (const u of S.myUploads || []) {
      note(
        "u:" + u.id,
        u.status,
        u.status === "declined"
          ? `Not accepted: ${u.file}. It was deleted from this device.`
          : u.status === "done"
            ? `Sent: ${u.file}.`
            : u.status === "accepted"
              ? `The host accepted ${u.file}. Sending it now.`
              : "",
      );
    }
    for (const m of S.myMergeRequests || []) {
      note(
        "g:" + m.id,
        m.status,
        m.status === "approved"
          ? `The host joined you with ${m.toName}. Your earlier answers are yours again.`
          : m.status === "declined"
            ? "The host kept you as a new person."
            : "",
        null,
        "merge",
      );
    }
    const PL = {
      placed: "became a question",
      merged: "was merged into",
      suggested: "became a suggested change on",
      later: "was parked for later",
      notplaced: "was not placed",
      question: "became a question",
    };
    for (const i of S.ideas || [])
      if (isMe(i.cid))
        note(
          "i:" + i.id,
          i.status,
          PL[i.status]
            ? `Your proposal ${PL[i.status]}${i.qid && i.status !== "later" && i.status !== "notplaced" ? " " + i.qid : ""}${i.reason ? `: ${i.reason}` : "."}`
            : "",
          null,
          "proposal",
        );
    if (Core.me.isOwner) {
      for (const u of S.uploads || [])
        if (u.status === "offered" && !isMe(u.cid) && !("uo:" + u.id in seen)) {
          seen["uo:" + u.id] = "seen";
          if (!first && popsUp("upload"))
            flash(`${disp(u.by)} offered a file: ${u.file}.`, {
              label: "Open Host",
              run: () => ctx.fn.showMode("host"),
            });
        }
      const fresh = [];
      for (const i of S.inbox || [])
        if (alertable(i) && !("iw:" + i.key in seen)) {
          seen["iw:" + i.key] = "seen";
          if (!first) fresh.push(i.key);
        }
      const waits = new Set(
        (S.inbox || []).filter((i) => i.group === "waiting").map((i) => "iw:" + i.key),
      );
      for (const k of Object.keys(seen)) if (k.startsWith("iw:") && !waits.has(k)) delete seen[k];
      hostAlerts(fresh);
    }
    for (const i of S.inbox || []) {
      if (i.group !== "mine") continue;
      const open = (i.status === "answered" || i.status === "shared") && popsUp("request");
      note(
        "ix:" + i.key,
        i.status,
        open ? `Claude answered your request ${ixWhere(i)}` : "",
        open ? { label: "Open", run: () => ctx.fn.openInboxItem(i) } : null,
        "request",
      );
    }
    for (const n of notes())
      if (n.kind === "mention" && !n.read) {
        const msg = popsUp("mention") ? `${n.by ? disp(n.by) + " " : ""}${n.title}` : "";
        note(
          "n:" + n.id,
          "seen",
          msg,
          msg ? { label: "Open", run: () => ctx.fn.goNote(n), isNew: true } : null,
          "mention",
        );
      }
    if (Core.adopted && !seen._adopted) {
      seen._adopted = true;
      flash(`Signed in as ${Core.adopted} on this device.`);
    }
    if (Core.mergeAsked && !seen._asked) {
      seen._asked = true;
      flash(
        `Asked the host to join you with ${Core.mergeAsked.name}. You continue as ${Core.me.name} until they do.`,
      );
    }
    seen._primed = true;
  }

  Object.assign(ctx.fn, { revRows, openReview, makeRev, fillRev, alertToast, notices });
}
