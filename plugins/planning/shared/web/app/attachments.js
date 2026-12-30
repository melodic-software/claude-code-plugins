import { gifToggle, sizeTxt } from "./crypto.js";
import { assetUrl, domainOf, markRect, newTab, resetFor, sync } from "./dom.js";
import { icon } from "./icons.js";

const ATT_STAT = {
  offered: "Waiting for the host to accept",
  accepted: "Accepted, sending",
  uploading: "Sending",
  done: "Received by the host",
  declined: "Not accepted",
  withdrawn: "Withdrawn",
  failed: "Failed",
  removed: "Removed",
};
const LIVE_UPLOAD = ["offered", "accepted", "uploading", "done"];

export function initAttachments(ctx) {
  const {
    Core,
    E,
    root,
    ui,
    on,
    btn,
    ibtn,
    zoomTag,
    st,
    qById,
    myRec,
    httpUrl,
    flash,
    fail,
    guarded,
    fileOf,
    attAsset,
    upPic,
    localPics,
    gifStill,
    picWaits,
    isPic,
    attTitle,
    picItems,
    attKey,
    isMyUpload,
    upShown,
    offerFile,
    forget,
    GUEST_EXT,
  } = ctx;

  function removeBtn(id, file) {
    const x = ibtn("vf-tbtn vf-icon-btn vf-ref-x vf-upremove", "x", `Remove ${file}`);
    x.onclick = guarded(
      {
        title: `Remove ${file}?`,
        ok: "Remove picture",
        body: "It disappears from everything that carries it, for everyone, and is deleted from the host's computer.",
      },
      () =>
        Core.uploadAct(id, "remove")
          .then(() => flash("Removed."))
          .catch(fail),
    );
    return x;
  }
  function approveBtn(id) {
    const b = btn("vf-btn vf-btn-primary vf-btn-sm vf-upapprove", "Approve picture");
    b.onclick = () =>
      Core.uploadAct(id, "approve")
        .then(() => flash("Approved. Everyone who sees this question sees the picture now."))
        .catch(fail);
    return b;
  }
  const attRowEl = () => {
    const ul = E("ul", "vf-reflist vf-attlist");
    ul.setAttribute("aria-label", "Attachments");
    ul.hidden = true;
    return ul;
  };

  function attNode(a, open, { removable = false, approvable = false } = {}) {
    const li = E("li", "vf-ref");
    const asset = attAsset(a);
    const diagram = a.kind === "diagram";
    li.dataset.kind = asset
      ? diagram
        ? "diagram"
        : "image"
      : a.kind === "image"
        ? "file"
        : a.kind;
    const viewBtn = (cls, thumb, label) => {
      const b = btn(cls);
      b.append(thumb, E("span", "vf-ref-cap", attTitle(a)));
      b.setAttribute("aria-label", label);
      b.onclick = () => open(b);
      li.append(b);
    };
    if (asset) {
      const thumb = E("span", "vf-ref-thumb");
      const img = E("img");
      const mark = E("span", "vf-confirm-mark");
      img.src = assetUrl(asset);
      img.alt = diagram ? a.alt || "" : "";
      img.loading = "lazy";
      mark.setAttribute("aria-hidden", "true");
      markRect(mark, a.rect);
      thumb.append(img, mark, zoomTag());
      viewBtn(
        "vf-ref-img",
        thumb,
        diagram
          ? `View larger: ${attTitle(a)}. ${a.alt || ""}`.trim()
          : `View larger: ${attTitle(a)}${a.rect ? ", with a marked area" : ""}`,
      );
    } else if (a.kind === "file" && (fileOf(a)?.image || picWaits(a))) {
      const f = fileOf(a);
      const thumb = E("span", "vf-ref-thumb");
      const img = E("img");
      img.alt = "";
      thumb.append(img);
      li.dataset.kind = "image";
      if (f.image) {
        img.hidden = true;
        upPic(a.upload)
          .then(async (u) => {
            const still = await gifStill(a.upload, u);
            if (still) li.append(gifToggle(btn("vf-btn vf-btn-sm vf-gifplay"), img, u, still));
            else img.src = u;
            img.hidden = false;
          })
          .catch(() => {});
        thumb.append(zoomTag());
        viewBtn("vf-ref-img vf-uppic", thumb, `View larger: ${attTitle(a)}`);
        if (approvable && Core.me.isOwner && !upShown(a)) li.append(approveBtn(a.upload));
        if (removable && (Core.me.isOwner || isMyUpload(a.upload)))
          li.append(removeBtn(a.upload, f.file));
      } else {
        const box = E("div", "vf-ref-img vf-uppic vf-uppic-wait");
        const local = localPics.get(a.upload) || "";
        if (local) img.src = local;
        else img.hidden = true;
        thumb.append(
          E(
            "span",
            "vf-uppic-stat",
            f.status === "offered" || f.awaitsHost ? "Waiting for the host" : ATT_STAT[f.status],
          ),
        );
        box.append(thumb, E("span", "vf-ref-cap", attTitle(a)));
        li.append(box);
      }
    } else if (a.kind === "file" || a.kind === "image") {
      const f = fileOf(a);
      const box = E("div", "vf-ref-file");
      const t = E("span", "vf-ref-lt");
      t.append(
        icon(a.kind === "image" ? "image" : "file"),
        E("span", "vf-ref-title", f?.file || (a.kind === "image" ? "A picture" : "A file")),
      );
      box.append(
        t,
        E(
          "span",
          "vf-ref-dom",
          [
            f?.size ? sizeTxt(f.size) : "",
            ATT_STAT[f?.status] || "No longer offered",
            a.kind === "image" && f?.status !== "done" ? "shows once accepted" : "",
          ]
            .filter(Boolean)
            .join(" · "),
        ),
      );
      box.dataset.stat = f?.status || "gone";
      li.append(box);
    } else if (a.kind === "quote") {
      const box = E("div", "vf-ref-quote");
      const bq = E("blockquote", "vf-ref-qt", a.text);
      const foot = E("div", "vf-ref-foot");
      const url = httpUrl(a.url || "");
      const src = url ? E("a", "vf-ref-src vf-link", a.source) : E("span", "vf-ref-src", a.source);
      if (url) newTab(src, url);
      const read = btn("vf-lbtn", "Read");
      read.setAttribute("aria-label", `Read the quote from ${a.source}`);
      read.onclick = () => ctx.fn.openReader("Quote", a.source, a.text, read);
      foot.append(icon("cite"), src, read);
      box.append(bq, foot);
      li.append(box);
    } else {
      const url = httpUrl(a.url);
      const link = E(url ? "a" : "span", "vf-ref-link");
      if (url) newTab(link, url);
      const t = E("span", "vf-ref-lt");
      t.append(icon("link"), E("span", "vf-ref-title", a.title || domainOf(a.url) || a.url));
      link.append(t, E("span", "vf-ref-dom", domainOf(a.url)));
      li.append(link);
    }
    return li;
  }

  const picOpener = (pics, a, meta) => (from) =>
    picItems(pics)
      .then((items) => ctx.fn.openLb("att", null, pics.indexOf(a), from, { items, meta }))
      .catch(fail);
  function fillAtts(ul, atts, meta, approvable = false) {
    atts = atts || [];
    ul.hidden = !atts.length;
    const key = attKey(atts);
    if (ul._key === key) return;
    ul._key = key;
    const pics = atts.filter(isPic);
    ul.replaceChildren(
      ...atts.map((a) => attNode(a, picOpener(pics, a, meta), { removable: true, approvable })),
    );
  }

  function makeRef(r) {
    const li = attNode(r, (from) =>
      ctx.fn.openLb(
        "ref",
        ui.cur,
        (qById(ui.cur)?.references || []).slice(0, li._i).filter(attAsset).length,
        from,
      ),
    );
    if (Core.me.isOwner) {
      const x = ibtn("vf-tbtn vf-icon-btn vf-ref-x", "x", "Remove this reference");
      x.onclick = guarded(
        {
          title: "Remove this reference?",
          body: "It disappears from this question for everyone. You can add it again later.",
          ok: "Remove reference",
        },
        () =>
          Core.removeReference(ui.cur, li._i)
            .then(() => flash("Reference removed."))
            .catch(fail),
      );
      li.append(x);
    }
    return li;
  }
  function renderRefs(q) {
    const { refBox, refAdd, refList, refHead } = ctx.dom;
    const refs = q.references || [];
    const owner = Core.me.isOwner;
    refBox.hidden = !refs.length && !owner;
    refAdd.hidden = !owner || refs.length >= 8;
    refList.hidden = !refs.length;
    refHead.firstChild.hidden = !refs.length;
    resetFor(refList, q.id);
    sync(
      refList,
      refs.map((r, i) => ({ r, i })),
      (x) => x.i + ":" + attKey([x.r]),
      (x) => makeRef(x.r),
      (li, x) => {
        li._i = x.i;
      },
    );
  }
  function renderQPics(q) {
    const { qPicBox, qPicList } = ctx.dom;
    const atts = ((Core.state.questionPics || {})[q.id] || []).map((upload) => ({
      kind: "file",
      upload,
    }));
    qPicBox.hidden = !atts.length;
    fillAtts(qPicList, atts, `Pictures on ${q.id}`, true);
  }

  const attDlg = E("dialog", "vf-dlg vf-attdlg");
  const adForm = E("form", "vf-attform");
  adForm.noValidate = true;
  const adTitle = E("h2", "vf-dlg-title");
  adTitle.id = "vf-att-title";
  attDlg.setAttribute("aria-labelledby", adTitle.id);
  const adSeg = E("div", "vf-seg vf-seg-sm vf-attseg");
  adSeg.setAttribute("role", "group");
  adSeg.setAttribute("aria-label", "What to attach");
  const adKinds = {};
  for (const [k, l] of [
    ["file", "Upload a file"],
    ["link", "Link"],
    ["quote", "Quote"],
  ]) {
    const b = btn("vf-seg-btn", l);
    b.onclick = () => {
      AD.kind = k;
      adErr.textContent = "";
      paintAttach();
    };
    adSeg.append(b);
    adKinds[k] = b;
  }
  const adFile = E("input", "vf-input vf-filein");
  adFile.type = "file";
  const adUrl = E("input", "vf-input");
  adUrl.type = "url";
  adUrl.maxLength = 2000;
  adUrl.placeholder = "https://";
  const adLTitle = E("input", "vf-input");
  adLTitle.maxLength = 200;
  const adQText = E("textarea", "vf-ta");
  adQText.rows = 3;
  adQText.maxLength = 1000;
  const adQSrc = E("input", "vf-input");
  adQSrc.maxLength = 200;
  adQSrc.placeholder = "PRD v2, section 3";
  const adQUrl = E("input", "vf-input");
  adQUrl.type = "url";
  adQUrl.maxLength = 2000;
  adQUrl.placeholder = "https://";
  const adField = (label, el) => {
    const w = E("label", "vf-rpfield");
    w.append(E("span", "vf-sel-l", label), el);
    return w;
  };
  const adF = {
    file: adField("File", adFile),
    url: adField("Link", adUrl),
    ltitle: adField("Title (optional)", adLTitle),
    qtext: adField("Quoted text", adQText),
    qsrc: adField("Source", adQSrc),
    qurl: adField("Link to the source (optional)", adQUrl),
  };
  const adMine = E("ul", "vf-reflist vf-attmine");
  adMine.setAttribute("aria-label", "Your files the host accepted");
  const adMineHead = E("p", "vf-sel-l", "Or attach a file the host accepted");
  const adNote = E("p", "vf-pop-note vf-att-note");
  const adErr = E("p", "vf-att-err");
  adErr.setAttribute("role", "alert");
  const adRow = E("div", "vf-crow vf-dlg-row");
  const adCancel = btn("vf-btn vf-btn-ghost", "Cancel");
  const adOk = E("button", "vf-btn vf-btn-primary");
  adOk.type = "submit";
  adRow.append(E("span", "vf-spacer"), adCancel, adOk);
  adForm.append(adTitle, adSeg, ...Object.values(adF), adNote, adMineHead, adMine, adErr, adRow);
  attDlg.append(adForm);
  root.append(attDlg);

  const AD = { kind: "link", qid: "", ref: false, taken: [], onAdd: null, from: null, title: "" };
  const attKinds = (ref) =>
    ref
      ? { file: false, link: true, quote: true }
      : { file: !!st().uploads, link: false, quote: false };
  const acceptedMine = (taken) =>
    (Core.state.myUploads || [])
      .filter((u) => ["accepted", "uploading", "done"].includes(u.status) && !taken.includes(u.id))
      .sort((a, b) => b.ts - a.ts);
  const adFirst = () => ({ file: adFile, link: adUrl, quote: adQText })[AD.kind];

  function openAttach(o) {
    Object.assign(AD, { qid: "", ref: false, taken: [], onAdd: null, from: null, title: "" }, o);
    const ok = attKinds(AD.ref);
    if (!ok[AD.kind]) AD.kind = Object.keys(ok).find((k) => ok[k]) || "link";
    for (const x of [adFile, adUrl, adLTitle, adQText, adQSrc, adQUrl]) x.value = "";
    adErr.textContent = "";
    paintAttach();
    attDlg.showModal();
    adFirst()?.focus();
  }
  function paintAttach() {
    const ok = attKinds(AD.ref);
    const k = AD.kind;
    const owner = Core.me.isOwner;
    const trusted = owner || Core.me.isTrusted;
    adTitle.textContent = AD.ref ? "Add a reference" : AD.title || "Attach a file";
    for (const [kk, b] of Object.entries(adKinds)) {
      b.hidden = !ok[kk];
      b.setAttribute("aria-pressed", String(kk === k));
    }
    adSeg.hidden = Object.values(ok).filter(Boolean).length < 2;
    adF.file.hidden = k !== "file";
    adF.url.hidden = adF.ltitle.hidden = k !== "link";
    adF.qtext.hidden = adF.qsrc.hidden = adF.qurl.hidden = k !== "quote";
    adFile.accept = trusted ? "" : [...GUEST_EXT].map((x) => "." + x).join(",");
    adNote.textContent = {
      file: owner
        ? "Any kind of file. It is saved on your computer, for Claude."
        : (trusted
            ? "Any kind of file, zip included, up to 100 MB in all."
            : "Pictures, PDF, text, CSV and Office files, up to 100 MB in all.") +
          " The host accepts it first; until then it stays on this device, and Send waits for it.",
      link: "Shows as a titled link that opens in a new tab.",
      quote: "Shows the quoted words and where they come from.",
    }[k];
    const mine = k === "file" && !AD.ref ? acceptedMine(AD.taken) : [];
    adMineHead.hidden = adMine.hidden = !mine.length;
    adMine.replaceChildren(
      ...mine.map((u) => {
        const li = E("li", "vf-ref");
        const b = btn("vf-btn vf-btn-ghost vf-btn-sm vf-attpick");
        b.append(
          icon("file"),
          E("span", "vf-ref-title", u.file),
          E("span", "vf-ref-dom", sizeTxt(u.size)),
        );
        b.setAttribute("aria-label", `Attach ${u.file}`);
        b.onclick = async () => {
          try {
            await AD.onAdd?.({ kind: "file", upload: u.id });
            attDlg.close();
          } catch (x) {
            adErr.textContent = `Not added: ${Core.errorText(x)}`;
          }
        };
        li.append(b);
        return li;
      }),
    );
    adOk.textContent = AD.ref ? "Add reference" : k === "file" ? "Offer file" : "Attach";
  }
  adForm.onsubmit = async (e) => {
    e.preventDefault();
    const k = AD.kind;
    const bad = (error, field) => ({ error, field });
    adErr.textContent = "";
    adOk.disabled = true;
    try {
      let att;
      if (k === "link") {
        const url = httpUrl(adUrl.value.trim());
        const title = adLTitle.value.trim();
        if (!url) throw bad("Enter a link that starts with http:// or https://.", adUrl);
        att = { kind: "link", url, ...(title ? { title } : {}) };
      } else if (k === "quote") {
        const text = adQText.value.trim();
        const source = adQSrc.value.trim();
        const u = adQUrl.value.trim();
        if (!text) throw bad("Enter the quoted words.", adQText);
        if (!source) throw bad("Say where the quote comes from.", adQSrc);
        if (u && !httpUrl(u))
          throw bad("The source link must start with http:// or https://.", adQUrl);
        att = { kind: "quote", text, source, ...(u ? { url: u } : {}) };
      } else {
        const f = adFile.files?.[0];
        if (!f) throw bad("Choose a file first.", adFile);
        const r = await offerFile(f, AD.qid).catch((x) => {
          throw x?.status ? x : bad(x.error, adFile);
        });
        att = { kind: "file", upload: r.id, pasted: true };
      }
      await AD.onAdd?.(att);
      attDlg.close();
    } catch (x) {
      adErr.textContent = x?.field ? x.error : `Not added: ${Core.errorText(x)}`;
      x?.field?.focus();
    } finally {
      adOk.disabled = false;
    }
  };
  adCancel.onclick = () => attDlg.close();
  attDlg.addEventListener("close", () => {
    if (AD.from?.isConnected) AD.from.focus({ preventScroll: true });
  });

  const ownStore = () => {
    let own = [];
    return {
      getFor: () => own,
      setFor: (_, l) => {
        own = l;
      },
    };
  };
  function attSlot(getQid, btnEl, storeObj, field, enabled = () => true) {
    const store = storeObj || ownStore();
    const b = btnEl || ibtn("vf-btn vf-btn-ghost vf-btn-sm vf-attach", "clip", "Attach");
    b.setAttribute("aria-label", "Attach a file");
    b.title = "Attach";
    b.setAttribute("aria-haspopup", "dialog");
    const chips = E("ul", "vf-reflist vf-attlist vf-attdraft");
    chips.setAttribute("aria-label", "Attached, not sent yet");
    chips.hidden = true;
    const slot = { btn: b, chips, qid: getQid, get: () => store.getFor(ui.cur) };
    const putFor = (q, l) => {
      store.setFor(q, l);
      paintSlot(slot);
      ctx.fn.render();
    };
    slot.put = (l) => putFor(ui.cur, l);
    slot.sent = (ex) => {
      const ids = ex?.attachments || [];
      const q = ex?.from?.qid;
      store.setFor(
        q,
        store.getFor(q).filter((a) => !ids.includes(a.upload)),
      );
      paintSlot(slot);
    };
    slot.here = () => {
      const q = ui.cur;
      return { get: () => store.getFor(q), put: (l) => putFor(q, l) };
    };
    b.onclick = () => {
      if (slot.get().length >= 4) return flash("Four files at most go with one post.");
      const here = slot.here();
      openAttach({
        qid: getQid(),
        taken: slot.get().map((a) => a.upload),
        from: b,
        title: slot.title,
        onAdd: (att) => here.put([...here.get(), att]),
      });
    };
    if (field)
      on(field, "paste", (e) => {
        const pics = [...(e.clipboardData?.files || [])].filter((f) =>
          /^image\/(png|jpeg|webp|gif)$/.test(f.type),
        );
        if (!pics.length || !st().uploads || field.disabled || field.readOnly || !enabled()) return;
        e.preventDefault();
        void (async () => {
          for (const f of pics) await pastePic(slot, f);
        })();
      });
    return slot;
  }
  async function pastePic(slot, file) {
    if (slot.get().length >= 4) return flash("Four files at most go with one post.");
    const here = slot.here();
    const qid = slot.qid();
    try {
      const named = new File(
        [file],
        `pasted-${new Date().toISOString().slice(0, 19).replace(/[-:T]/g, "")}.png`,
        { type: file.type },
      );
      const r = await offerFile(named, qid);
      here.put([...here.get(), { kind: "file", upload: r.id, pasted: true }]);
    } catch (x) {
      flash(x?.error || `Not attached: ${Core.errorText(x)}`);
    }
  }
  function attWaits(slot) {
    const list = slot.get();
    const stat = (a) => fileOf(a)?.status;
    const name = (a) => fileOf(a)?.file || "A file";
    const gone = list.filter((a) => a.upload && !LIVE_UPLOAD.includes(stat(a)));
    if (gone.length) {
      slot.put(list.filter((a) => !gone.includes(a)));
      flash(
        `${gone.map(name).join(", ")} ${gone.length === 1 ? "is" : "are"} no longer available, so ${gone.length === 1 ? "it was" : "they were"} taken off. Send again.`,
      );
      return true;
    }
    const waiting = list.find((a) => a.upload && stat(a) === "offered");
    if (waiting)
      flash(`${name(waiting)} is waiting for the host. Send once they accept it, or remove it.`);
    return !!waiting;
  }
  function paintSlot(slot, ro = false) {
    const list = slot.get();
    const full = list.length >= 4;
    slot.btn.hidden = ro || !Object.values(attKinds(false)).some(Boolean);
    slot.btn.setAttribute("aria-disabled", String(full));
    slot.btn.title = full ? "Four attachments at most" : "Attach";
    slot.chips.hidden = ro || !list.length;
    const key = attKey(list);
    if (slot.chips._key === key) return;
    slot.chips._key = key;
    const pics = list.filter(isPic);
    slot.chips.replaceChildren(
      ...list.map((a, i) => {
        const li = attNode(a, picOpener(pics, a, "Not sent yet"));
        const x = ibtn("vf-tbtn vf-icon-btn vf-ref-x", "x", "Remove this attachment");
        x.onclick = () => {
          const l = slot.get().slice();
          l.splice(i, 1);
          slot.put(l);
          (slot.chips.querySelector(".vf-ref-x") || slot.btn).focus();
          const mine = (Core.state.myUploads || []).find((u) => u.id === a.upload);
          const st2 = mine?.status;
          if (a.pasted && mine && !mine.carried && LIVE_UPLOAD.includes(st2)) {
            Core.uploadAct(a.upload, st2 === "done" ? "remove" : "withdraw", true)
              .then(() => forget(a.upload))
              .catch((e) => {
                if (e?.status !== "carried") fail(e);
              });
          }
        };
        li.append(x);
        return li;
      }),
    );
  }
  const attExtra = (slot) =>
    Object.defineProperty(
      {
        attachments: slot
          .get()
          .map((a) => a.upload)
          .filter(Boolean),
      },
      "from",
      { value: { qid: slot.qid() } },
    );
  const perQuestion = () => {
    const by = {};
    return {
      getFor: (q) => by[q] || [],
      setFor: (q, l) => {
        by[q] = l;
      },
    };
  };
  const sameAtt = (qid) =>
    attKey(ui.attDraft[qid] ?? (myRec(qid)?.att || [])) === attKey(myRec(qid)?.att || []);

  function wireSlots() {
    const {
      cForm,
      attachBtn,
      ta,
      apForm,
      apQWrap,
      apAttach,
      apNote,
      apTa,
      askForm,
      askRow,
      askTa,
      sugForm,
      sugRow,
      sugTa,
      mForm,
      mInput,
      chat,
      discForm,
      discRow,
      discTa,
      propRowB,
      proposePop,
      propTa,
    } = ctx.dom;
    const cSlot = attSlot(
      () => ui.cur,
      attachBtn,
      {
        getFor: (q) => ui.attDraft[q] ?? (myRec(q)?.att || []),
        setFor: (q, l) => {
          ui.attDraft[q] = l;
        },
      },
      ta,
    );
    cForm.insertBefore(cSlot.chips, ta);
    const apSlot = attSlot(
      () => (ctx.fn.askGeneral() ? "" : apQWrap.s.value || ui.cur),
      apAttach,
      null,
      apTa,
      () => !ctx.fn.selfAsk(),
    );
    apForm.insertBefore(apSlot.chips, apNote);
    const askOwn = () => !Core.me.isOwner && !!ui.askSelf;
    const askSlot = attSlot(
      () => ui.cur,
      null,
      perQuestion(),
      askTa,
      () => !askOwn(),
    );
    askRow.prepend(askSlot.btn);
    askForm.insertBefore(askSlot.chips, askForm.querySelector(".vf-asknote"));
    const sugSlot = attSlot(() => ui.cur, null, perQuestion(), sugTa);
    sugRow.prepend(sugSlot.btn);
    sugForm.insertBefore(sugSlot.chips, sugRow);
    const chatSlot = attSlot(() => "", null, null, mInput);
    for (const [sl, t] of [
      [cSlot, "Attach to your answer"],
      [apSlot, "Attach to your request"],
      [askSlot, "Attach to your request"],
      [sugSlot, "Attach to your suggestion"],
      [chatSlot, "Attach to your message"],
    ])
      sl.title = t;
    mForm.prepend(chatSlot.btn);
    chat.insertBefore(chatSlot.chips, mForm);
    const discSlot = attSlot(() => ui.cur, null, perQuestion(), discTa);
    discRow.prepend(discSlot.btn);
    discForm.insertBefore(discSlot.chips, discRow);
    const propSlot = attSlot(() => "", null, null, propTa);
    discSlot.title = "Attach to your comment";
    propSlot.title = "Attach to your proposal";
    propRowB.prepend(propSlot.btn);
    proposePop.insertBefore(propSlot.chips, propRowB);
    Object.assign(ctx.slots, { cSlot, apSlot, askSlot, sugSlot, chatSlot, discSlot, propSlot });
  }

  Object.assign(ctx, {
    fillAtts,
    attRowEl,
    renderRefs,
    renderQPics,
    openAttach,
    attWaits,
    paintSlot,
    attExtra,
    sameAtt,
    wireSlots,
  });
  ctx.dom.attDlg = attDlg;
}
