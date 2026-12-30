import {
  answerLine,
  assetUrl,
  CONFIRM_OTHER,
  markRect,
  newTab,
  OFF_NAME,
  RESULTS_HINT,
  resetFor,
  sync,
} from "./dom.js";
import { icon } from "./icons.js";

export function initFormats(ctx) {
  const {
    Core,
    E,
    ui,
    phone,
    tapW,
    btn,
    radioDot,
    zoomTag,
    Kit,
    st,
    qById,
    myRec,
    readOnly,
    isChoice,
    isFormat,
    optionsOf,
    realOptions,
    peopleAnswers,
    optCard,
    leadOf,
    resultsWait,
    nameOf,
    chose,
    avStack,
    announce,
    fail,
  } = ctx;

  const fmtBox = E("section", "vf-fmt");
  fmtBox.setAttribute("aria-label", "Options");
  const fmtHint = E("p", "vf-fmt-hint");
  const optGrid = E("ul", "vf-opts");
  optGrid.setAttribute("role", "list");
  const confirmFig = E("figure", "vf-confirm-fig");
  const confirmImg = E("img", "vf-confirm-img");
  confirmImg.alt = "Screenshot";
  const confirmMark = E("span", "vf-confirm-mark");
  confirmMark.setAttribute("aria-hidden", "true");
  const confirmCanvas = E("span", "vf-confirm-canvas");
  confirmCanvas.append(confirmImg, confirmMark);
  const confirmImgBox = E("span", "vf-confirm-box");
  confirmImgBox.append(confirmCanvas, zoomTag());
  const confirmView = btn("vf-imgbtn");
  confirmView.append(confirmImgBox);
  confirmFig.append(confirmView);
  confirmImg.onload = () => {
    if (confirmImg.naturalWidth && confirmImg.naturalHeight) {
      confirmView.style.setProperty(
        "--ar",
        String(confirmImg.naturalWidth / confirmImg.naturalHeight),
      );
    }
  };
  const cfRow = E("div", "vf-confirm-row");
  cfRow.setAttribute("role", "group");
  cfRow.setAttribute("aria-label", "Your answer");
  const yesBtn = btn("vf-pickbtn");
  const noBtn = btn("vf-pickbtn");
  const elseBtn = btn("vf-pickbtn");
  for (const [b, label] of [
    [yesBtn, "Yes"],
    [noBtn, "No"],
    [elseBtn, CONFIRM_OTHER],
  ]) {
    b.append(E("span", "vf-pick-l", label), E("span", "vf-pick-n"));
  }
  const cfUndo = btn("vf-btn vf-btn-ghost vf-btn-sm vf-optundo", "Undo");
  cfRow.append(yesBtn, noBtn, elseBtn, cfUndo);
  const fmtNote = E("p", "vf-fmt-note");
  const multiList = E("ul", "vf-multilist");
  multiList.setAttribute("role", "list");
  const scaleBox = E("div", "vf-scale");
  const scaleRow = E("div", "vf-scale-row");
  scaleRow.setAttribute("role", "radiogroup");
  const scaleEnds = E("div", "vf-scale-ends");
  const scaleMin = E("span", "vf-scale-end");
  const scaleMid = E("span", "vf-scale-end vf-scale-mid");
  const scaleMax = E("span", "vf-scale-end vf-scale-max");
  scaleEnds.append(scaleMin, scaleMid, scaleMax);
  scaleBox.append(scaleRow, scaleEnds);
  const rankList = E("ol", "vf-rank");
  rankList.setAttribute("aria-label", "Your ranking, best first");
  const otherBox = E("div", "vf-otherbox");
  const otherLbl = E("label", "vf-otherlbl", "Your own option");
  otherLbl.htmlFor = "vf-other";
  const otherTa = E("textarea", "vf-ta vf-other-ta");
  otherTa.id = "vf-other";
  otherTa.rows = 2;
  otherTa.placeholder = "Say what you would pick instead";
  const otherRow = E("div", "vf-crow");
  const otherCancel = btn("vf-btn vf-btn-ghost vf-btn-sm", "Cancel");
  const otherSave = btn("vf-btn vf-btn-primary vf-btn-sm vf-other-save", "Add my option");
  const otherK = Kit.composer(otherTa, {
    send: () => (otherSave.hidden ? fmtSave : otherSave).click(),
    escape: () => otherCancel.click(),
    mentions: true,
    verb: "save",
    cut: false,
  });
  otherRow.append(otherK.count, otherK.hint, otherCancel, otherSave);
  otherBox.append(otherLbl, otherTa, otherRow);
  const fmtActs = E("div", "vf-fmtacts");
  const fmtSave = btn("vf-btn vf-btn-primary vf-btn-sm vf-fmt-save");
  const fmtClear = btn("vf-btn vf-btn-ghost vf-btn-sm vf-fmt-clear");
  const fmtOwn = btn("vf-btn vf-btn-ghost vf-btn-sm vf-fmt-own", "Write your own");
  fmtActs.append(fmtClear, fmtOwn, E("span", "vf-spacer"), fmtSave);
  const fmtRes = E("section", "vf-fmtres");
  fmtRes.setAttribute("aria-label", "Results");
  const fmtResHead = E("h3", "vf-fmtres-h");
  const fmtResSum = E("p", "vf-fmtres-sum");
  const fmtResList = E("ol", "vf-fmtres-list");
  fmtRes.append(fmtResHead, fmtResSum, fmtResList);
  const protoBox = E("section", "vf-proto");
  protoBox.setAttribute("aria-label", "Prototype");
  const protoTile = E("a", "vf-proto-tile");
  const protoInfo = E("div", "vf-proto-info");
  protoTile.target = "_blank";
  protoTile.rel = "noopener noreferrer";
  protoTile.tabIndex = -1;
  protoTile.setAttribute("aria-hidden", "true");
  const protoMeta = E("p", "vf-proto-meta");
  const protoOpen = E("a", "vf-btn vf-btn-primary vf-btn-sm vf-proto-open", "Open prototype");
  protoOpen.target = "_blank";
  protoOpen.rel = "noopener noreferrer";
  const protoVers = E("div", "vf-proto-versions");
  protoVers.hidden = true;
  const protoGo = E("div", "vf-proto-go");
  const protoLook = E("p", "vf-proto-look");
  const protoLookText = E("span");
  protoLook.append(E("span", "vf-proto-look-h", "Where to look: "), protoLookText);
  protoGo.append(protoOpen, protoLook);
  protoInfo.append(protoMeta, protoVers, protoGo);
  protoBox.append(protoTile, protoInfo);
  fmtBox.append(
    fmtHint,
    protoBox,
    optGrid,
    multiList,
    scaleBox,
    rankList,
    confirmFig,
    cfRow,
    otherBox,
    fmtActs,
    fmtNote,
    fmtRes,
  );

  const pickOpt = (optId, qid = ui.cur) => {
    const rec = myRec(qid);
    const q = qById(qid);
    if (!q || readOnly(q) || Core.lockOf(qid) || rec?.pick === optId) return;
    const opt = optionsOf(q).find((x) => x.id === optId);
    if (opt?.other) return ctx.fn.openOther(qid);
    const label = opt?.label || "it";
    const early = ctx.fn.earlyOf(q, rec);
    if (ctx.fn.earlyWaits(qid, early)) return;
    Core.pickWith(qid, { option: optId }, early || { comment: ctx.fn.keptComment(q, rec) })
      .then(() => {
        if (early) ctx.fn.sentEarly(qid, early);
        announce(rec?.pick ? `Your choice moved to ${label}.` : `You picked ${label}.`);
        ctx.fn.armAdvance(qid);
      })
      .catch(fail);
  };
  const clearPick = (qid = ui.cur) => {
    ctx.fn.stopAdvance();
    const rec = myRec(qid);
    const q = qById(qid);
    if (!q || !rec?.pick || readOnly(q) || Core.lockOf(qid)) return;
    Core.pick(qid, "", ctx.fn.keptComment(q, rec))
      .then(() => announce("Your choice is cleared."))
      .catch(fail);
  };
  confirmView.onclick = () => ctx.openLb("confirm", ui.cur, 0, confirmView);
  yesBtn.onclick = () => pickOpt("opt-yes");
  noBtn.onclick = () => pickOpt("opt-no");
  cfUndo.onclick = () => {
    (myRec(ui.cur)?.pick === "opt-no" ? noBtn : yesBtn).focus({ preventScroll: true });
    clearPick();
  };
  elseBtn.onclick = () => {
    const { ta } = ctx.dom;
    if (ta.disabled) return;
    if (phone.matches) ctx.fn.setTab("answer");
    ta.focus();
  };

  function renderProtoTile(q) {
    protoBox.hidden = q.formatKind !== "prototype";
    if (protoBox.hidden) return;
    const vs = q.variants || [];
    const views = vs.map((v) => Core.viewsOf(v));
    const pic = views.map((w) => w.shots[0]).find(Boolean) || "";
    const off = !views.some((w) => w.shots.length || w.snapshot || w.live);
    const hidden = Core.me.isOwner ? vs.filter((v) => Core.viewsOff(v).length) : [];
    protoTile.hidden = protoGo.hidden = off;
    protoLook.hidden = !q.lookAt;
    protoLookText.textContent = q.lookAt || "";
    const key = `${q.id}|${pic}`;
    if (protoTile._key !== key) {
      protoTile._key = key;
      if (pic) {
        const im = E("img");
        im.alt = "";
        im.loading = "lazy";
        im.src = assetUrl(pic);
        protoTile.replaceChildren(im);
      } else
        protoTile.replaceChildren(
          icon("open", "vf-i vf-proto-ico"),
          E("span", null, `${vs.length} interactive variant${vs.length === 1 ? "" : "s"}`),
        );
    }
    const n = (Core.state.annotations || []).filter((a) => a.qid === q.id).length;
    protoMeta.textContent =
      `${vs.length} variants: ${vs.map((v) => v.label).join(", ")}. ` +
      (off
        ? "Prototype views are off in this session."
        : `${n ? `${n} note${n === 1 ? "" : "s"} pinned so far.` : "Try them and pin notes on any part."}` +
          (hidden.length
            ? ` Hidden from guests: ${hidden
                .map(
                  (v) =>
                    `${v.label} (${Core.viewsOff(v)
                      .map((t) => OFF_NAME[t])
                      .join(", ")})`,
                )
                .join(", ")}.`
            : ""));
    protoOpen.href = protoTile.href = Core.pageLink(`/proto/${q.id}`);
    protoOpen.setAttribute("aria-label", `Open prototype for ${q.id} in a new tab`);
    renderProtoVersions(q, vs);
  }
  function renderProtoVersions(q, vs) {
    const lines = vs.map((v) => Core.versionsOf(q.id, v.id)).filter((l) => l.length > 1);
    const key = JSON.stringify(lines);
    if (protoVers._key === key) return;
    protoVers._key = key;
    protoVers.hidden = !lines.length;
    protoVers.replaceChildren(
      ...lines.map((line) => {
        const here = line.find((x) => x.qid === q.id);
        const cur = line.at(-1);
        const other = here.current ? line.at(-2) : here;
        const ol = E("ol", "vf-proto-line");
        ol.setAttribute("aria-label", `Versions of ${here.label}`);
        ol.append(
          ...line.map((x) => {
            const li = E("li");
            const a = newTab(
              E("a", "vf-proto-ver", `v${x.n} · ${x.qid} · ${x.label}`),
              Core.pageLink(`/proto/${x.qid}`, { v: x.variant }),
            );
            a.setAttribute(
              "aria-label",
              `Open version ${x.n} of ${line.length}, ${x.label}, on ${x.qid}${x.current ? ", the current version" : ""}, in a new tab`,
            );
            li.append(a, ...(x.current ? [E("span", "vf-proto-cur", "Current")] : []));
            return li;
          }),
        );
        const cmp = newTab(
          E("a", "vf-proto-cmp", `Compare v${other.n} and v${cur.n} side by side`),
          Core.pageLink(`/proto/${cur.qid}`, {
            v: cur.variant,
            with: `${other.qid}.${other.variant}`,
          }),
        );
        cmp.setAttribute(
          "aria-label",
          `Compare version ${other.n} and version ${cur.n} of ${here.label} side by side, in a new tab`,
        );
        const box = E("div", "vf-proto-vline");
        box.append(ol, cmp);
        return box;
      }),
    );
  }

  const cardsById = (qid) =>
    Object.fromEntries(
      Core.answersFor(qid)
        .filter((a) => a.option)
        .map((a) => [a.cid, a]),
    );
  const elseCount = (qid) =>
    peopleAnswers(qid).filter((a) => !a.claude && !a.pick && answerLine(a)).length;
  const rectOf = (q) => q.rect || { x: 0, y: 0, w: 100, h: 100 };

  function renderFormat(S, q) {
    const show = isChoice(q);
    fmtBox.hidden = !show;
    if (!show) return;
    const fmt = q.format;
    const rec = myRec(q.id);
    const lk = Core.lockOf(q.id);
    const ro = readOnly(q) || !!lk;
    const hideResults = resultsWait(q);
    const lead = hideResults ? "" : leadOf(q.id);
    const byId = hideResults ? {} : cardsById(q.id);
    const owns = hideResults ? [] : peopleAnswers(q.id).filter((a) => a.other);
    fmtBox.dataset.fmt = fmt;
    optGrid.hidden = fmt !== "choice";
    confirmFig.hidden = cfRow.hidden = fmt !== "confirm";
    multiList.hidden = fmt !== "multi";
    scaleBox.hidden = fmt !== "scale";
    rankList.hidden = fmt !== "rank";
    fmtActs.hidden = true;
    renderProtoTile(q);
    ctx.fn.renderOther(q, rec, ro);
    renderResults(q, hideResults);
    if (isFormat(q)) return ctx.fn.renderPicks(q, rec, ro, hideResults);
    const voterKey = (a) => (st().showNames ? (a?.votes || []).filter(Boolean) : []).join(",");
    if (fmt === "choice") {
      resetFor(optGrid, q.id);
      sync(
        optGrid,
        optionsOf(q),
        (o) => o.id,
        () => {
          const li = E("li", "vf-opt");
          const view = btn("vf-imgbtn vf-optview");
          const media = E("span", "vf-optmedia");
          const img = E("img", "vf-optimg");
          img.alt = "";
          img.loading = "lazy";
          img.decoding = "async";
          media.append(img, zoomTag());
          view.append(media);
          view.onclick = () =>
            ctx.openLb(
              "choice",
              ui.cur,
              optionsOf(qById(ui.cur))
                .filter((x) => x.image)
                .findIndex((x) => x.id === li._o.id),
              view,
            );
          const lab = E("span", "vf-optlabel");
          const foot = E("span", "vf-optfoot");
          const tag = E("span", "vf-tag");
          const voters = E("span", "vf-avrow vf-voters");
          const n = E("span", "vf-optn");
          foot.append(voters, n, E("span", "vf-spacer"), tag);
          const acts = E("div", "vf-optacts");
          const choose = btn("vf-btn vf-optchoose");
          const undo = btn("vf-btn vf-btn-ghost vf-btn-sm vf-optundo", "Undo");
          choose.onclick = () => (li._o.other ? ctx.fn.openOther(ui.cur) : pickOpt(li._o.id));
          lab.onclick = () => {
            if (!choose.disabled && choose.getAttribute("aria-pressed") !== "true") choose.click();
          };
          undo.onclick = () => {
            choose.focus({ preventScroll: true });
            clearPick();
          };
          acts.append(choose, undo);
          const lockB = btn(
            "vf-btn vf-btn-ghost vf-btn-sm vf-btn-brass-ghost vf-optlock",
            "Lock this one",
          );
          lockB.onclick = () => Core.lock(ui.cur, li._o.id).catch(fail);
          li.append(view, lab, foot, acts, lockB);
          li._k = {
            view,
            img,
            lab,
            foot,
            tag,
            voters,
            n,
            choose,
            undo,
            lockB,
            vKey: null,
            mine: null,
          };
          return li;
        },
        (li, o) => {
          const k = li._k;
          const a = byId[o.id];
          const votes = a?.votes || [];
          const mine = rec?.pick === o.id;
          li._o = o;
          k.view.hidden = !o.image;
          if (o.image && k.img._src !== o.image) {
            k.img._src = o.image;
            k.img.src = assetUrl(o.image);
          }
          k.view.setAttribute("aria-label", `View larger: ${o.label}`);
          k.lab.textContent = o.label;
          const isLocked = lk && lk.answerCid === o.id;
          k.tag.textContent = isLocked ? "Locked" : lead === o.id && st().voting ? "Leading" : "";
          k.n.textContent = o.other
            ? owns.length
              ? `${owns.length} wrote their own, in Answers`
              : "Write your own option"
            : hideResults
              ? ""
              : chose(votes.length);
          const vk = o.other ? "" : voterKey(a);
          if (k.vKey !== vk) {
            k.vKey = vk;
            avStack(
              k.voters,
              (vk ? vk.split(",") : []).map((c) => ({ cid: c, name: nameOf(c) })),
              3,
            );
          }
          k.foot.dataset.empty = String(!k.n.textContent && !k.tag.textContent && !vk);
          const label = o.other
            ? mine
              ? "Your own option: edit it"
              : rec?.pick
                ? "Write your own instead"
                : "Write your own"
            : mine
              ? "Your choice"
              : rec?.pick
                ? "Choose this instead"
                : "Choose this";
          if (k.mine === mine) k.choose.lastChild.textContent = label;
          else {
            k.mine = mine;
            k.choose.replaceChildren(radioDot(), E("span", null, label));
          }
          k.choose.setAttribute("aria-pressed", String(mine));
          k.choose.setAttribute(
            "aria-label",
            o.other
              ? mine
                ? "Your choice is your own option: edit it"
                : `Something else: write your own option${rec?.pick ? " instead" : ""}`
              : mine
                ? `Your choice: ${o.label}`
                : `Choose ${o.label}${rec?.pick ? " instead" : ""}`,
          );
          if (o.other) k.choose.setAttribute("aria-expanded", String(!otherBox.hidden));
          else k.choose.removeAttribute("aria-expanded");
          k.choose.disabled = ro;
          k.undo.hidden = !mine || ro;
          k.undo.setAttribute(
            "aria-label",
            o.other ? "Undo: take back your own option" : `Undo: clear your choice of ${o.label}`,
          );
          li.dataset.state = mine ? "mine" : votes.length ? "picked" : "none";
          li.classList.toggle("vf-opt-other", !!o.other);
          li.classList.toggle("vf-opt-lead", lead === o.id && !lk);
          li.classList.toggle("vf-opt-locked", !!isLocked);
          k.lockB.hidden =
            !!o.other ||
            !!lk ||
            !Core.canModerate() ||
            q.purpose === "gather" ||
            q.purpose === "poll";
        },
      );
      const picked = optionsOf(q).find((o) => o.id === rec?.pick);
      fmtHint.textContent =
        (optionsOf(q).some((o) => o.image) ? `${tapW()} a picture to see it bigger. ` : "") +
        "Pick one option. You can change your pick later.";
      fmtHint.hidden = ro;
      fmtNote.textContent = lk
        ? q.purpose === "poll"
          ? "The poll is closed."
          : "Locked. The choice is decided."
        : ro
          ? "Read-only now."
          : picked?.other
            ? "You wrote your own option. It shows in Answers, where others can back it."
            : picked
              ? `You chose ${picked.label}. Add a comment below if you like.`
              : hideResults
                ? RESULTS_HINT
                : "Your choice is your vote. You can add a comment below.";
    } else {
      fmtHint.textContent = `${tapW()} the picture to see it bigger.`;
      fmtHint.hidden = false;
      if (confirmImg._src !== q.image) {
        confirmImg._src = q.image;
        confirmImg.src = assetUrl(q.image);
      }
      const r = markRect(confirmMark, rectOf(q));
      confirmImgBox.style.setProperty("--my", String((r.y + r.h / 2) / 100));
      confirmImg.alt = `Screenshot with the area in question marked: ${q.text}`;
      confirmView.setAttribute("aria-label", "View the screenshot larger");
      const n = (id) => byId[id]?.votes?.length || 0;
      const els = elseCount(q.id);
      const somethingElse = !!rec && !rec.pick && !!answerLine(rec);
      for (const [b, id, cnt] of [
        [yesBtn, "opt-yes", n("opt-yes")],
        [noBtn, "opt-no", n("opt-no")],
        [elseBtn, "", els],
      ]) {
        const mine = id ? rec?.pick === id : somethingElse;
        b.setAttribute("aria-pressed", String(mine));
        b.disabled = ro;
        b.lastChild.textContent = hideResults ? "" : String(cnt);
        b.lastChild.hidden = hideResults;
        b.hidden = !id && q.purpose === "poll";
        b.dataset.lead = String(!!id && lead === id);
        b.dataset.locked = String(!!id && lk?.answerCid === id);
      }
      cfUndo.hidden = !rec?.pick || ro;
      fmtNote.textContent = lk
        ? "Locked."
        : somethingElse
          ? "Your answer is below. Edit it there."
          : "Yes or No counts as your vote. Not exactly: write what you meant below.";
    }
  }

  function renderResults(q, hide) {
    const show = isFormat(q) && !hide;
    fmtRes.hidden = !show;
    if (!show) return;
    const people = peopleAnswers(q.id).filter((a) => !a.claude);
    const count = (id) => (optCard(q.id, id)?.votes || []).length;
    let rows;
    let total;
    let sum;
    if (q.format === "multi") {
      total = people.filter((a) => a.picks?.length).length;
      rows = realOptions(q).map((o) => {
        const n = count(o.id);
        return { id: o.id, label: o.label, n, text: `${n} picked` };
      });
      fmtResHead.textContent = "Picks so far";
      sum = `${total} ${total === 1 ? "person" : "people"} picked.`;
    } else if (q.format === "scale") {
      const vals = people
        .filter((a) => a.value != null)
        .map((a) => a.value)
        .sort((a, b) => a - b);
      const m = vals.length;
      const mean = m ? vals.reduce((s, x) => s + x, 0) / m : null;
      const median = m ? (m % 2 ? vals[(m - 1) / 2] : (vals[m / 2 - 1] + vals[m / 2]) / 2) : null;
      total = m;
      const end = (n) => (n === q.min ? q.labels?.min : n === q.max ? q.labels?.max : "");
      rows = optionsOf(q).map((o) => {
        const n = count(o.id);
        const e = end(+o.id);
        return {
          id: o.id,
          label: e ? `${o.id}, ${e}` : o.id,
          n,
          text: `${n} ${n === 1 ? "person" : "people"}`,
        };
      });
      fmtResHead.textContent = "Ratings so far";
      const num = (x) => String(Math.round(x * 100) / 100);
      sum = m
        ? `Mean ${num(mean)}, median ${num(median)}, from ${m} ${m === 1 ? "person" : "people"}.`
        : "No one has rated it yet.";
    } else {
      const opts = realOptions(q);
      total = people.filter((a) => a.order?.length).length;
      rows = opts
        .map((o) => {
          const n = optCard(q.id, o.id)?.points || 0;
          return { id: o.id, label: o.label, n, text: `${n} point${n === 1 ? "" : "s"}` };
        })
        .sort((a, b) => b.n - a.n);
      fmtResHead.textContent = "Ranking so far";
      sum = `Borda points from ${total} ranking${total === 1 ? "" : "s"}: first place gets ${opts.length - 1}, last gets 0.`;
    }
    fmtResSum.textContent = sum;
    const top = Math.max(1, ...rows.map((r) => r.n));
    resetFor(fmtResList, q.id);
    sync(
      fmtResList,
      rows,
      (r) => r.id,
      () => {
        const li = E("li", "vf-fmtres-row");
        const bar = E("span", "vf-fmtres-bar");
        bar.setAttribute("aria-hidden", "true");
        bar.append(E("span"));
        li.append(E("span", "vf-fmtres-l"), E("span", "vf-fmtres-n"), bar);
        return li;
      },
      (li, r) => {
        li.dataset.k = r.id;
        li.children[0].textContent = r.label;
        li.children[1].textContent = r.text;
        li.children[2].firstChild.style.inlineSize = `${Math.round((r.n / top) * 100)}%`;
      },
    );
  }

  function fillColFormat(holder, q) {
    holder.hidden = !isChoice(q);
    if (!isChoice(q)) return;
    const wait = resultsWait(q);
    const byId = wait ? {} : cardsById(q.id);
    const lk = Core.lockOf(q.id);
    const rows =
      q.format === "confirm"
        ? [
            { id: "opt-yes", label: "Yes" },
            { id: "opt-no", label: "No" },
            { id: "", label: CONFIRM_OTHER, n: elseCount(q.id) },
          ]
        : optionsOf(q).map((o) =>
            o.other
              ? { ...o, id: "", n: peopleAnswers(q.id).filter((a) => a.other).length }
              : q.format === "rank"
                ? { ...o, n: byId[o.id]?.points || 0 }
                : o,
          );
    const sig = JSON.stringify([
      q.format,
      q.image,
      wait,
      rows.map((o) => [
        o.id,
        o.label,
        o.image,
        o.n ?? byId[o.id]?.votes?.length,
        lk?.answerCid === o.id,
      ]),
    ]);
    if (holder._sig === sig) return;
    holder._sig = sig;
    holder.replaceChildren();
    if (q.format === "confirm") {
      const box = E("div", "vf-confirm-box vf-confirm-box-sm");
      const img = E("img", "vf-confirm-img");
      const mark = E("span", "vf-confirm-mark");
      img.src = assetUrl(q.image);
      img.alt = "Screenshot with the area in question marked";
      mark.setAttribute("aria-hidden", "true");
      markRect(mark, rectOf(q));
      box.append(img, mark, zoomTag());
      const b = btn("vf-imgbtn vf-colconfirm-view");
      b.append(box);
      b.setAttribute("aria-label", "View the screenshot larger");
      b.onclick = () => ctx.openLb("confirm", q.id, 0, b);
      holder.append(b);
    }
    const ul = E("ul", "vf-colopts");
    ul.setAttribute("role", "list");
    const withImg = rows.filter((r) => r.image);
    for (const o of rows) {
      const li = E("li", "vf-colopt" + (lk?.answerCid === o.id && o.id ? " vf-colopt-locked" : ""));
      if (o.image) {
        const b = btn("vf-imgbtn vf-colopt-view");
        const im = E("img", "vf-colopt-img");
        im.src = assetUrl(o.image);
        im.alt = "";
        b.append(im);
        b.setAttribute("aria-label", `View larger: ${o.label}`);
        b.onclick = () => ctx.openLb("choice", q.id, withImg.indexOf(o), b);
        li.append(b);
      } else if (withImg.length) li.append(E("span", "vf-colopt-img vf-colopt-noimg"));
      const n = o.n ?? byId[o.id]?.votes?.length ?? 0;
      li.append(E("span", "vf-colopt-l", o.label), E("span", "vf-colopt-n", wait ? "" : String(n)));
      ul.append(li);
    }
    holder.append(ul);
  }

  Object.assign(ctx.dom, {
    fmtBox,
    fmtHint,
    fmtNote,
    multiList,
    scaleRow,
    scaleMin,
    scaleMid,
    scaleMax,
    rankList,
    otherBox,
    otherLbl,
    otherTa,
    otherCancel,
    otherSave,
    fmtActs,
    fmtSave,
    fmtClear,
    fmtOwn,
  });
  Object.assign(ctx.fn, { pickOpt, clearPick, renderFormat, fillColFormat });
}
