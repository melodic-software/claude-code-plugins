import { icon } from "./icons.js";

export const VIEW_NAME = {
  focus: "Focus",
  compare: "Compare",
  tree: "Tree",
  host: "Host",
  prototype: "Prototype",
};
export const BROWSER_NAME = {
  chrome: "Chrome",
  safari: "Safari",
  firefox: "Firefox",
  edge: "Edge",
  samsung: "Samsung Internet",
  "in-app": "an in-app browser",
};
export const AV = { s: 20, m: 22, l: 26, xl: 34 };
export const PURPOSE = {
  decide: ["Decide", "Vote, then a moderator locks the answer"],
  gather: ["Gather", "Every answer stands; react to the ones you like"],
  poll: ["Poll", "Pick one; results show once you pick, and the host closes it"],
};
export const CONFIRM_OTHER = "Not exactly";
export const RESULTS_HINT = "Everyone's votes show once you vote.";
export const WORKING_SHOWN_AFTER = 120;
export const MAX_ROUND = 8;
export const REP_WORD = { open: "Sent", seen: "Seen by the host", resolved: "Fixed" };
export const MAX_REPORT_IMAGES = 4;
export const COMFORT = { low: "Not very", ok: "Fine", high: "Very" };
export const COLOR_NAMES = [
  "Pink",
  "Blue",
  "Green",
  "Amber",
  "Violet",
  "Red",
  "Cyan",
  "Orange",
  "Lime",
  "Magenta",
];
export const REPORT_ASK = {
  title: "Ask Claude about this report?",
  body: "Claude reads the report and its screenshots as the reporter's words, works out what likely went wrong and proposes a fix to you in the terminal. It never acts on the report itself.",
  ok: "Ask Claude",
};
export const PARK_ASK = {
  title: "Park this proposal?",
  ok: "Park",
  body: "It stays out of the round, so Claude does not see it when the round is sent. You can restore it from Parked.",
};
export const LATER_ASK = {
  title: "Move this proposal to Later?",
  ok: "Move to Later",
  body: "It leaves this round and becomes a tracker item when the session ends. You can restore it before then.",
};
export const FILTERS = [
  ["all", "All"],
  ["open", "Open"],
  ["locked", "Locked"],
  ["review", "Needs review"],
  ["mine", "Mine"],
  ["research", "Has research"],
  ["proto", "Prototypes"],
];
export const FILTER_LABEL = Object.fromEntries(FILTERS);
export const TIERS = [
  ["screenshot", "Screenshots", "Picture variants of a prototype question"],
  ["snapshot", "HTML snapshots", "Self-contained HTML variants, run in a sandbox"],
  ["live", "Live prototypes", "A linked prototype server guests click around in; off by default"],
];
export const OFF_NAME = {
  screenshot: "screenshots off",
  snapshot: "HTML snapshots off",
  live: "live prototypes off",
};
export const KIND_LABEL = {
  ask: "Answer",
  research: "Research",
  explore: "Explore",
  design: "Design",
  prototype: "Prototype",
  suggest: "Suggestion",
  review: "Review",
};
export const KIND_REQ = { ...KIND_LABEL, ask: "Ask" };
export const RSTAT = {
  pending: "Waiting for the host",
  running: "Running",
  declined: "Declined",
  done: "Done",
  failed: "Failed",
};
export const RSTAT_SELF = { pending: "Waiting for your Claude", running: "Your Claude is on it" };

export const smooth = () =>
  matchMedia("(prefers-reduced-motion: reduce)").matches ? "auto" : "smooth";
export const isSentStatus = (s) => s === "sent" || s === "working";
export const sendLabel = (owner, ready) =>
  owner ? "Send round to Claude" : ready ? "Marked ready: undo" : "Mark round ready";
export const canCancelSend = (R, owner) =>
  owner && (R.status === "sent" || R.status === "preparing");
export const newTab = (a, href) => {
  a.href = href;
  a.target = "_blank";
  a.rel = "noopener noreferrer";
  return a;
};
export const domainOf = (u) => {
  try {
    return new URL(u).hostname.replace(/^www\./, "");
  } catch {
    return "";
  }
};
export const assetUrl = (id) => "/assets/" + encodeURIComponent(id);
export const clipWords = (t, n) => (t.length > n ? t.slice(0, n).replace(/\s+\S*$/, "") + "…" : t);
export const plural = (n, word) => `${n} ${word}${n === 1 ? "" : "s"}`;
export const answerLine = (a) => a?.text || (a?.att?.length ? plural(a.att.length, "file") : "");
export const mark = (m) => (m ? { id: m.id, ts: m.ts } : { id: "", ts: 0 });
export function after(msgs, at) {
  if (!at) return [];
  const i = at.id ? msgs.findIndex((m) => m.id === at.id) : -1;
  return i >= 0 ? msgs.slice(i + 1) : msgs.filter((m) => m.ts > at.ts);
}

export function ring(el) {
  el.classList.remove("vf-hl");
  void el.offsetWidth;
  el.classList.add("vf-hl");
  clearTimeout(el._hlT);
  el._hlT = setTimeout(() => el.classList.remove("vf-hl"), 1200);
}

const ctxText = (c) =>
  `${{ phone: "On a phone", tablet: "On a tablet", computer: "On a computer" }[c.device] || "Device unknown"}${c.browser ? `, ${BROWSER_NAME[c.browser] || "another browser"}` : ""}${c.vw ? `, ${c.vw}×${c.vh}` : ""}${c.view ? `, in ${VIEW_NAME[c.view] || c.view}` : ""}`;

export function ctxLines(c) {
  const v = c.visualViewport;
  const x = (n) => Math.round(n);
  return [
    `View: ${VIEW_NAME[c.view] || c.view}${c.tab ? `, ${c.tab} tab` : ""}`,
    ...(c.qid ? [`Question: ${c.qid}${c.round == null ? "" : `, round ${c.round}`}`] : []),
    `Device: ${c.device}, ${BROWSER_NAME[c.browser] || "other browser"}`,
    `Screen: ${c.viewport.w} × ${c.viewport.h}${v ? `; visible ${x(v.w)} × ${x(v.h)} at ${v.scale}×` : ""}`,
    ...(c.build ? [`Page version: ${c.build}`] : []),
  ];
}

export function ctxBadge(el, c) {
  el.hidden = !c;
  if (!c) return;
  const key = JSON.stringify(c);
  if (el._k === key) return;
  el._k = key;
  el.replaceChildren(icon(c.device === "computer" ? "monitor" : "device"));
  el.title = ctxText(c);
  el.setAttribute("aria-label", el.title);
  el.setAttribute("role", "img");
}

export function sync(list, items, key, create, update) {
  list._map ||= new Map();
  const map = list._map;
  const keep = new Set();
  let prev = null;
  for (const it of items) {
    const k = key(it);
    keep.add(k);
    let node = map.get(k);
    if (!node) {
      node = create(it);
      map.set(k, node);
      if (list._primed) {
        node.classList.add("vf-in");
        const done = (e) => {
          if (e.target === node) {
            node.classList.remove("vf-in");
            node.removeEventListener("animationend", done);
          }
        };
        node.addEventListener("animationend", done);
      }
    }
    update(node, it);
    const want = prev ? prev.nextSibling : list.firstChild;
    if (want !== node) list.insertBefore(node, want);
    prev = node;
  }
  for (const [k, node] of map)
    if (!keep.has(k)) {
      node.remove();
      map.delete(k);
    }
  list._primed = true;
}

const samePerson = (old, kid) =>
  !!kid.dataset.pid && old.dataset.pid === kid.dataset.pid && old.dataset.name === kid.dataset.name;

export function setKids(el, kids) {
  kids.forEach((kid, i) => {
    const old = el.childNodes[i];
    if (!old) el.append(kid);
    else if (samePerson(old, kid)) old.setAttribute("aria-label", kid.getAttribute("aria-label"));
    else if (!old.isEqualNode(kid)) old.replaceWith(kid);
  });
  while (el.childNodes.length > kids.length) el.lastChild.remove();
}

export function resetFor(list, qid) {
  if (list._q === qid) return;
  list.replaceChildren();
  list._map = null;
  list._primed = false;
  list._q = qid;
}

export function scroller(el, root) {
  let sc = el.parentElement;
  while (
    sc &&
    sc !== root &&
    !(/auto|scroll/.test(getComputedStyle(sc).overflowY) && sc.scrollHeight > sc.clientHeight)
  )
    sc = sc.parentElement;
  return sc && sc !== root ? sc : null;
}

export function seenBand(sc, keep) {
  const S = sc.getBoundingClientRect();
  const K = keep.getBoundingClientRect();
  const vv = window.visualViewport;
  let top = Math.max(S.top, vv ? vv.offsetTop : 0);
  let bottom = Math.min(S.bottom, vv ? vv.offsetTop + vv.height : innerHeight);
  for (const s of sc.querySelectorAll("*")) {
    const cs = getComputedStyle(s);
    if (
      (cs.position !== "sticky" && cs.position !== "fixed") ||
      keep.contains(s) ||
      s.contains(keep)
    )
      continue;
    const r = s.getBoundingClientRect();
    const h = r.height;
    if (!h || r.right <= K.left || r.left >= K.right) continue;
    if (cs.insetBlockEnd === "auto") top += h;
    else bottom -= h;
  }
  return { top, bottom };
}

export function scrollInto(sc, top, bottom, band) {
  if (top < band.top) sc.scrollTop -= band.top - top + 4;
  else if (bottom > band.bottom) sc.scrollTop += Math.min(bottom - band.bottom + 4, top - band.top);
}

export function revealIn(root, el, must = el) {
  const sc = scroller(must, root);
  if (!sc) return;
  let band = seenBand(sc, el);
  const fits = el.getBoundingClientRect().height <= band.bottom - band.top;
  if (!fits && must !== el) band = seenBand(sc, must);
  const r = (fits ? el : must).getBoundingClientRect();
  scrollInto(sc, r.top, r.bottom, band);
}

export function markRect(el, r) {
  el.hidden = !r;
  if (!r) return null;
  const n = (v) => Math.max(0, Number(v) || 0);
  const w = Math.min(n(r.w), 100);
  const h = Math.min(n(r.h), 100);
  const c = { x: Math.min(n(r.x), 100 - w), y: Math.min(n(r.y), 100 - h), w, h };
  el.style.cssText = `inset-inline-start:${c.x}%;inset-block-start:${c.y}%;inline-size:${c.w}%;block-size:${c.h}%`;
  return c;
}
