import {
  bareGif,
  dataBytes,
  failObj,
  gifWalk,
  makeThumb,
  pieceSha,
  redrawn,
  sha256,
  sizeTxt,
} from "./crypto.js";
import { icon } from "./icons.js";

export const CHUNK_MAX = 8 * 1024 * 1024;
export const GUEST_MAX = 100 * 1024 * 1024;
export const PIC_EXT = new Set(["png", "jpg", "jpeg", "gif", "webp"]);
export const GUEST_EXT = new Set(
  "png jpg jpeg gif webp pdf txt md csv tsv log rtf doc docx xls xlsx ppt pptx odt ods odp".split(
    " ",
  ),
);
export const UPSTAT = {
  offered: "Waiting for the host. The file stays on this device.",
  accepted: "Accepted, starting",
  uploading: "Sending",
  done: "Sent",
  declined: "Not accepted",
  withdrawn: "Withdrawn",
  failed: "Failed",
  removed: "Removed",
};

export function initUploads(ctx) {
  const { Core, E, btn, isMe, disp, qById, flash, fail, guarded } = ctx;

  const isMyUpload = (id) => (Core.state.myUploads || []).some((u) => u.id === id);
  const fileOf = (a) => {
    if (!a?.upload) return null;
    const has = (u) => u.id === a.upload;
    const f = Core.state.files?.[a.upload];
    const own = (Core.state.myUploads || []).find(has) || (Core.state.uploads || []).find(has);
    return f ? (own?.image ? { ...f, image: true } : f) : own || null;
  };
  const attAsset = (a) =>
    a?.kind === "image"
      ? a.asset || fileOf(a)?.asset || ""
      : a?.kind === "diagram"
        ? a.asset || ""
        : "";
  const upPics = new Map();
  const UP_PICS = 24;
  const upPic = (id) => {
    const p =
      upPics.get(id) ||
      Core.uploadImage(id).catch((e) => {
        upPics.delete(id);
        throw e;
      });
    upPics.delete(id);
    upPics.set(id, p);
    while (upPics.size > UP_PICS) upPics.delete(upPics.keys().next().value);
    return p;
  };
  const localPics = new Map();
  const gifStills = new Map();
  function prunePics() {
    for (const id of [...upPics.keys()]) if (!fileOf({ upload: id })?.image) upPics.delete(id);
    for (const id of [...gifStills.keys()]) if (!upPics.has(id)) gifStills.delete(id);
  }
  const gifStill = (id, src) => {
    if (!src.startsWith("data:image/gif;")) return Promise.resolve(null);
    if (!gifStills.has(id))
      gifStills.set(
        id,
        (async () => {
          if ((gifWalk(dataBytes(src))?.frames || 0) < 2) return null;
          const im = new Image();
          im.src = src;
          await im.decode();
          const c = document.createElement("canvas");
          c.width = im.naturalWidth;
          c.height = im.naturalHeight;
          c.getContext("2d").drawImage(im, 0, 0);
          return c.toDataURL("image/png");
        })().catch(() => null),
      );
    return gifStills.get(id);
  };
  const picWaits = (a) => {
    const f = fileOf(a);
    return (
      !!f &&
      !f.image &&
      (!!f.awaitsHost ||
        (PIC_EXT.has(f.ext) &&
          ["offered", "accepted", "uploading"].includes(f.status) &&
          (Core.me.isOwner || isMyUpload(a.upload))))
    );
  };
  const isPic = (a) => !!attAsset(a) || !!fileOf(a)?.image;
  const attTitle = (a) =>
    a.caption || fileOf(a)?.file || (a.kind === "diagram" ? "Diagram" : "Picture");
  const picItems = (pics) =>
    Promise.all(
      pics.map(async (p) =>
        attAsset(p)
          ? { asset: attAsset(p), title: attTitle(p), rect: p.rect || null }
          : { src: await upPic(p.upload), id: p.upload, title: attTitle(p) },
      ),
    );
  const upShown = (a) => !!(Core.state.uploads || []).find((u) => u.id === a.upload)?.shown;
  const attKey = (list) =>
    JSON.stringify(
      (list || []).map((a) => {
        const f = fileOf(a);
        return [
          a,
          f?.status || "",
          attAsset(a),
          !!f?.image,
          !!f?.awaitsHost,
          localPics.has(a.upload),
          upShown(a),
        ];
      }),
    );

  const up = {
    files: new Map(),
    running: new Set(),
    sent: {},
    retryAt: {},
    memOnly: new Set(),
    loaded: false,
    noIdb: false,
  };
  const idb = (() => {
    let dbp = null;
    const open = () =>
      (dbp ||= new Promise((res, rej) => {
        try {
          const r = indexedDB.open("vf-uploads", 1);
          r.onupgradeneeded = () => r.result.createObjectStore("files");
          r.onsuccess = () => res(r.result);
          r.onerror = () => rej(r.error);
        } catch (e) {
          rej(e);
        }
      }));
    const tx = (mode, fn) =>
      open().then(
        (db) =>
          new Promise((res, rej) => {
            const t = db.transaction("files", mode);
            const req = fn(t.objectStore("files"));
            t.oncomplete = () => res(req?.result);
            t.onerror = () => rej(t.error);
            t.onabort = () => rej(t.error);
          }),
      );
    return {
      put: (k, v) => tx("readwrite", (s) => s.put(v, k)),
      get: (k) => tx("readonly", (s) => s.get(k)),
      del: (k) => tx("readwrite", (s) => s.delete(k)),
      keys: () => tx("readonly", (s) => s.getAllKeys()),
    };
  })();
  void (async () => {
    try {
      for (const k of await idb.keys()) {
        const f = await idb.get(k);
        if (f) up.files.set(k, f);
      }
    } catch {
      up.noIdb = true;
    }
    up.loaded = true;
    ctx.fn.render?.();
  })();

  async function offerFile(file, qid, avatar = false) {
    const ext = (file.name.split(".").pop() || "").toLowerCase();
    const owner = Core.me.isOwner;
    const trusted = owner || Core.me.isTrusted;
    if (!trusted && !GUEST_EXT.has(ext))
      throw failObj(
        "Guests can send pictures, PDF, text, CSV and Office files. Ask the host to trust you for other kinds.",
      );
    if (!owner && file.size > GUEST_MAX)
      throw failObj(`That file is ${sizeTxt(file.size)}. Guests can send up to 100 MB in all.`);
    if (!file.size) throw failObj("That file is empty.");
    const gif = !avatar && !!gifWalk(new Uint8Array(await file.slice(0, 6).arrayBuffer()));
    const pic = gif || /^image\/(png|jpeg|webp|gif)$/.test(file.type);
    if (avatar && !/^image\/(png|jpeg|webp)$/.test(file.type))
      throw failObj("A profile picture must be a PNG, JPEG or WebP picture.");
    if (gif) file = await bareGif(file);
    else if (pic) file = await redrawn(file, avatar);
    const thumb = pic ? await makeThumb(file) : "";
    const r = await Core.uploadOffer({
      file: file.name,
      size: file.size,
      type: file.type.slice(0, 200),
      ...(qid ? { qid } : {}),
      ...(thumb ? { thumb } : {}),
      ...(avatar ? { avatar: true } : {}),
    });
    up.files.set(r.id, file);
    if (thumb) localPics.set(r.id, thumb);
    try {
      await idb.put(r.id, file);
      flash(
        avatar
          ? "Your picture is on its way."
          : owner
            ? "Sending the file to your computer."
            : "Offered to the host. The file stays on this device until they accept.",
      );
    } catch {
      up.memOnly.add(r.id);
      flash(
        "Offered. This browser cannot keep files (private mode?), so keep this tab open until it is sent.",
      );
    }
    ctx.fn.render();
    return r;
  }
  function forget(id) {
    up.files.delete(id);
    up.memOnly.delete(id);
    idb.del(id).catch(() => {});
  }
  function pumpUploads() {
    for (const u of Core.state.myUploads || []) {
      if (["declined", "withdrawn", "failed", "done"].includes(u.status)) {
        if (up.files.has(u.id)) forget(u.id);
        continue;
      }
      const f = up.files.get(u.id);
      if (
        (u.status === "accepted" || u.status === "uploading") &&
        f &&
        !up.running.has(u.id) &&
        Date.now() >= (up.retryAt[u.id] || 0)
      )
        void runUpload(u, f);
    }
  }
  async function runUpload(u, file) {
    up.running.add(u.id);
    const hasher = u.total > 1 ? sha256() : null;
    const CHUNK = u.chunkSize || CHUNK_MAX;
    try {
      for (let i = 0; i < u.total; i++) {
        const buf = new Uint8Array(
          await file.slice(i * CHUNK, Math.min(file.size, (i + 1) * CHUNK)).arrayBuffer(),
        );
        hasher?.update(buf);
        if (i < u.received) continue;
        const sha = await pieceSha(buf);
        const last = i === u.total - 1;
        const whole = last ? (hasher ? hasher.hex() : sha) : "";
        for (let attempt = 0; ; attempt++) {
          try {
            await Core.uploadChunk(u.id, { index: i, total: u.total, bytes: buf, sha, whole });
            break;
          } catch (e) {
            if (e?.status || attempt >= 4) throw e;
            await new Promise((r) => setTimeout(r, 800 * (attempt + 1)));
          }
        }
        up.sent[u.id] = Math.min(file.size, (i + 1) * CHUNK);
        paintUploads();
      }
    } catch (e) {
      up.retryAt[u.id] = Date.now() + 4000;
      if ((e?.status === 409 && e.received != null) || e?.status === 429)
        up.retryAt[u.id] = Date.now() + 1600;
      else if (e?.status && e.status !== 409) flash(`Upload stopped: ${Core.errorText(e)}`);
    } finally {
      up.running.delete(u.id);
    }
  }

  function makeUpRow(host) {
    const li = E("li", "vf-uprow");
    const thumbImg = E("img");
    thumbImg.alt = "";
    const thumb = btn("vf-imgbtn vf-upthumb");
    thumb.append(thumbImg);
    thumb.hidden = true;
    thumb.onclick = () =>
      ctx.fn.openLb("att", null, 0, thumb, {
        items: [{ src: thumbImg.src, title: li._u.file }],
        meta: isMe(li._u.cid)
          ? "Your file"
          : li._u.status === "done"
            ? `Sent by ${disp(li._u.by)}, not approved yet`
            : `Offered by ${disp(li._u.by)}, not accepted yet`,
      });
    const ico = E("span", "vf-upico");
    ico.append(icon("file"));
    const mid = E("div", "vf-upmid");
    const name = E("span", "vf-upname");
    const stat = E("span", "vf-upstat");
    const bar2 = E("div", "vf-upbar");
    bar2.append(E("span"));
    bar2.setAttribute("role", "progressbar");
    bar2.setAttribute("aria-valuemin", "0");
    bar2.setAttribute("aria-valuemax", "100");
    mid.append(name, stat, bar2);
    const acts = E("div", "vf-upacts");
    const accept = btn("vf-btn vf-btn-primary vf-btn-sm", "Accept");
    const decline = btn("vf-btn vf-btn-ghost vf-btn-sm", "Decline");
    const withdraw = btn("vf-btn vf-btn-ghost vf-btn-sm", "Withdraw");
    const remove = btn("vf-btn vf-btn-ghost vf-btn-sm vf-upremove", "Remove");
    const approve = btn("vf-btn vf-btn-primary vf-btn-sm vf-upapprove", "Approve picture");
    acts.append(withdraw, remove, decline, accept, approve);
    li.append(thumb, ico, mid, acts);
    accept.onclick = () =>
      Core.uploadAct(li._u.id, "accept")
        .then(() => flash("Accepted. Their browser sends it now."))
        .catch(fail);
    decline.onclick = guarded(
      () => ({
        title: `Decline ${li._u.file}?`,
        ok: "Decline file",
        body: `The file is not sent, and ${isMe(li._u.cid) ? "your" : disp(li._u.by) + "'s"} browser deletes its copy. ${li._u.status === "offered" ? "" : "What arrived so far is deleted. "}They can offer it again.`,
      }),
      () =>
        Core.uploadAct(li._u.id, "decline")
          .then(() => flash("Declined. Their browser deletes it."))
          .catch(fail),
    );
    withdraw.onclick = () =>
      Core.uploadAct(li._u.id, "withdraw")
        .then(() => {
          forget(li._u.id);
          flash("Withdrawn.");
        })
        .catch(fail);
    remove.onclick = guarded(
      () => ({
        title: `Remove ${li._u.file}?`,
        ok: "Remove file",
        body: "It disappears from everything that carries it, for everyone, and is deleted from the host's computer.",
      }),
      () =>
        Core.uploadAct(li._u.id, "remove")
          .then(() => flash("Removed."))
          .catch(fail),
    );
    approve.onclick = () =>
      Core.uploadAct(li._u.id, "approve")
        .then(() => flash("Approved. Everyone who sees what carries it sees the picture now."))
        .catch(fail);
    li._k = {
      thumb,
      thumbImg,
      ico,
      name,
      stat,
      bar2,
      accept,
      decline,
      withdraw,
      remove,
      approve,
      host,
    };
    return li;
  }
  function fillUpRow(li, u) {
    const k = li._k;
    const host = k.host;
    const mine = isMe(u.cid);
    li._u = u;
    const bytes = Math.max(u.bytes || 0, mine ? up.sent[u.id] || 0 : 0);
    const pct = u.size ? Math.floor((bytes / u.size) * 100) : 0;
    k.name.textContent = `${u.file} · ${host ? (u.ext ? u.ext.toUpperCase() : "no extension") + " · " : ""}${sizeTxt(u.size)}`;
    const pre = host ? u.thumb : mine ? localPics.get(u.id) : "";
    if ((host || mine) && u.image && !k.thumb._real) {
      k.thumb._real = true;
      upPic(u.id)
        .then((src) => {
          k.thumbImg.src = src;
        })
        .catch(() => {});
    }
    if (pre || k.thumb._real) {
      if (pre && k.thumbImg.src !== pre && !k.thumb._real) k.thumbImg.src = pre;
      k.thumb.hidden = false;
      k.ico.hidden = true;
      k.thumb.setAttribute("aria-label", `View larger: ${u.file}`);
    } else {
      k.thumb.hidden = true;
      k.ico.hidden = false;
    }
    const q = u.qid && qById(u.qid);
    const where = q ? ` · ${q.id}` : u.avatar ? " · Profile picture" : "";
    const offered = u.status === "offered";
    const moving = u.status === "uploading" || u.status === "accepted";
    const lost = mine && up.loaded && !up.files.has(u.id);
    let s = UPSTAT[u.status] || u.status;
    if (u.status === "uploading" || (u.status === "accepted" && bytes)) s = `Sending, ${pct}%`;
    if (u.status === "failed" && u.reason) s = `Failed: ${u.reason}`;
    if (lost && offered) s = "This browser no longer has the file. Withdraw it and offer it again.";
    if (lost && moving) s = "Open this session in the browser that offered it to send it.";
    if (mine && up.memOnly.has(u.id) && offered)
      s = "Waiting for the host. Keep this tab open: this browser cannot store it.";
    if (host && !mine)
      s = `${disp(u.by)}${where} · ${u.status === "done" ? "Saved on the host's computer" : s}`;
    else if (where) s += where;
    k.stat.textContent = s;
    k.bar2.hidden = !(moving || u.status === "done");
    k.bar2.firstChild.style.transform = `scaleX(${u.status === "done" ? 1 : pct / 100})`;
    k.bar2.setAttribute("aria-valuenow", String(u.status === "done" ? 100 : pct));
    k.bar2.setAttribute("aria-label", `${u.file} sent`);
    li.dataset.stat = u.status;
    const decides = host && Core.me.isOwner;
    k.accept.hidden = !(decides && offered);
    k.decline.hidden = !(decides && (offered || moving));
    k.withdraw.hidden = !(mine && (offered || moving));
    k.remove.hidden = !((mine || Core.me.isOwner) && u.status === "done");
    k.approve.hidden = !(decides && !mine && u.status === "done" && u.image && !u.shown);
    if (!k.approve.hidden)
      k.stat.textContent = `${disp(u.by)}${u.avatar ? " · Profile picture" : ""} · Received. Approve the picture before others see it.`;
  }
  function paintUploads() {
    for (const list of [ctx.dom.upStrip, ctx.dom.apFiles, ctx.dom.queueList]) {
      if (!list) continue;
      for (const li of list.children) if (li._u) fillUpRow(li, li._u);
    }
  }

  Object.assign(ctx, {
    GUEST_EXT,
    isMyUpload,
    fileOf,
    attAsset,
    upPic,
    localPics,
    prunePics,
    gifStill,
    picWaits,
    isPic,
    attTitle,
    picItems,
    upShown,
    attKey,
    offerFile,
    forget,
    pumpUploads,
    makeUpRow,
    fillUpRow,
  });
}
