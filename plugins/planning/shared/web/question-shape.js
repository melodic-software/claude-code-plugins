(() => {
  const OTHER = "other";
  const MOD_KEY = /Mac|iPhone|iPad/.test(navigator.platform) ? "Cmd" : "Ctrl";
  const keyHint = (verb) => `${MOD_KEY} + Enter to ${verb}`;
  const el = (tag, cls, text) => {
    const e = document.createElement(tag);
    if (cls) e.className = cls;
    if (text != null) e.textContent = text;
    return e;
  };
  const listen = (t, ev, fn, opt) => t.addEventListener(ev, fn, opt);
  const memory = () => {
    const m = {};
    return {
      get: (k) => m[k],
      set: (k, v) => {
        if (v) m[k] = v;
        else delete m[k];
      },
    };
  };

  const REPO = /^[A-Za-z0-9][A-Za-z0-9-]{0,38}\/(?!\.\.?$)[A-Za-z0-9._-]{1,100}$/;
  const SHA = /^[0-9a-f]{40}$/;
  const SPAN = /(`[^`\n]+`|\*\*[^*\n]+?\*\*|(?<![^\s(\["'])\*[^*\s](?:[^*\n]*?[^*\s])?\*(?![*\w]))/;
  const LINK = /\[([^\]\n]+)\]\((https?:\/\/[^\s)]+)\)|\bhttps?:\/\/[^\s<>"']+/g;
  const REF =
    /(?<![\w./:@~\\#-])([\w.-]+\/[\w.-]+)#([1-9]\d{0,6})(?![\w-])|(?<![\w&#/])#([1-9]\d{0,6})(?![\w-])|(?<![\w./:@~\\-])(\.?[\w-]{2,}(?:\/\.?[\w-][\w.-]*)*\/\.?[\w-][\w.-]*\.[a-z][a-z0-9]{0,9})(?::([1-9]\d{0,6})(?:-([1-9]\d{0,6}))?)?(?![\w/-]|\.\w)/g;
  function link(text, url) {
    const a = el("a", "vf-link", text);
    a.href = url;
    a.target = "_blank";
    a.rel = "noopener noreferrer";
    return a;
  }
  const web = (url) => {
    try {
      return ["http:", "https:"].includes(new URL(url).protocol);
    } catch {
      return false;
    }
  };
  function inline(parent, line, o = {}) {
    String(line ?? "")
      .split(SPAN)
      .forEach((part, i) => {
        if (!part) return;
        if (!(i % 2)) links(parent, part, o);
        else if (part[0] === "`") parent.append(el("code", "vf-code", part.slice(1, -1)));
        else {
          const bold = part[1] === "*";
          const e = el(bold ? "strong" : "em");
          inline(e, bold ? part.slice(2, -2) : part.slice(1, -1), o);
          parent.append(e);
        }
      });
  }
  function links(parent, s, o) {
    let i = 0;
    for (const m of s.matchAll(LINK)) {
      const url = m[1] ? m[2] : m[0].replace(/[).,;:!?]+$/, "");
      if (m.index > i) refs(parent, s.slice(i, m.index), o);
      parent.append(web(url) ? link(m[1] ?? url, url) : m[1] ? m[0] : url);
      i = m.index + (m[1] ? m[0].length : url.length);
    }
    if (i < s.length) refs(parent, s.slice(i), o);
  }
  function refs(parent, s, o) {
    const plain = o.text || ((p, t) => p.append(t));
    if (!s.includes("#") && !s.includes("/")) {
      plain(parent, s);
      return;
    }
    const at = o.repo?.();
    const repo = at && REPO.test(at.repo) ? at.repo : "";
    const commit = repo && SHA.test(at.commit) ? at.commit : "";
    let i = 0;
    for (const m of s.matchAll(REF)) {
      const url = m[1]
        ? `https://github.com/${m[1]}/issues/${m[2]}`
        : m[3]
          ? repo && `https://github.com/${repo}/issues/${m[3]}`
          : commit &&
            `https://github.com/${repo}/blob/${commit}/${m[4]}${m[5] ? `#L${m[5]}${m[6] ? `-L${m[6]}` : ""}` : ""}`;
      if (!url) continue;
      if (m.index > i) plain(parent, s.slice(i, m.index));
      parent.append(link(m[0], url));
      i = m.index + m[0].length;
    }
    if (i < s.length) plain(parent, s.slice(i));
  }
  function markdown(text, o = {}) {
    const f = document.createDocumentFragment();
    for (const block of String(text ?? "")
      .replace(/\r/g, "")
      .split(/\n\s*\n/)) {
      let p = null;
      let list = null;
      let quote = null;
      let qp = null;
      for (const raw of block.split("\n")) {
        const h = raw.match(/^\s{0,3}(#{1,6})\s+(.*?)\s*#*\s*$/);
        const q = raw.match(/^\s{0,3}>\s?(.*)$/);
        const m = raw.match(/^\s*(?:[-*•]|(\d{1,9})[.)])\s+(.*)$/);
        if (h) {
          p = list = quote = null;
          const hd = o.heading
            ? el("h" + Math.min(6, o.heading + h[1].length - 1))
            : el("p", "vf-mdh");
          inline(hd, h[2], o);
          f.append(hd);
        } else if (q) {
          p = list = null;
          if (!quote) {
            quote = el("blockquote");
            f.append(quote);
            qp = null;
          }
          if (q[1].trim()) {
            if (qp) qp.append(el("br"));
            else {
              qp = el("p");
              quote.append(qp);
            }
            inline(qp, q[1].trim(), o);
          } else qp = null;
        } else if (m) {
          p = quote = null;
          const tag = m[1] ? "ol" : "ul";
          if (list?.tagName.toLowerCase() !== tag) {
            list = el(tag, "vf-" + tag);
            f.append(list);
          }
          const li = el("li");
          inline(li, m[2], o);
          list.append(li);
        } else if (raw.trim()) {
          list = quote = null;
          if (p) p.append(el("br"));
          else {
            p = el("p");
            f.append(p);
          }
          inline(p, raw.trim(), o);
        }
      }
    }
    return f;
  }

  const LABELED = /^[ \t>*-]*(?:\*\*)?(Flips if|Departs from):(?:\*\*)?[ \t]*(.*)$/gim;
  const plain = (s) =>
    String(s ?? "")
      .replace(/[*`#]/g, "")
      .replace(/\s+/g, " ")
      .trim();
  const firstSentence = (s) => {
    const t = plain(s);
    return (t.match(/^.*?[.!?](?=\s|$)/) || [t])[0].replace(/\.$/, "");
  };
  const clip = (s, n) => {
    const w = plain(s).split(" ").filter(Boolean);
    return w.length > n ? w.slice(0, n).join(" ") + "…" : w.join(" ");
  };
  function lightning(q) {
    const basis = String(q.basis ?? "");
    const rec = String(q.recommendation ?? "");
    const lines = [];
    for (const m of basis.matchAll(LABELED))
      if (plain(m[2]))
        lines.push([m[1][0].toUpperCase() + m[1].slice(1).toLowerCase(), plain(m[2])]);
    const reason = basis
      .replace(LABELED, "")
      .replace(/^[ \t>*-]*(?:\*\*)?Checked against:.*$/gim, "");
    const held = Object.is(q.withheld, true) || /^\s*Withheld:/.test(rec);
    const status = held ? "withheld" : plain(rec) ? "rec" : "none";
    return {
      status,
      major: Object.is(q.major, true),
      rec: status === "rec" ? clip(firstSentence(rec), 10) : "",
      basis:
        status === "rec"
          ? clip(firstSentence(reason), 16)
          : status === "withheld"
            ? clip(rec.replace(/^\s*Withheld:\s*/, ""), 16)
            : "",
      alts:
        status === "rec"
          ? (q.alternatives || [])
              .filter((a) => !a.restates && a.key !== "was")
              .map((a) => ({ key: a.key, label: clip(firstSentence(a.text), 5) }))
          : [],
      lines,
      commits: (q.commits || []).map(plain).filter(Boolean),
    };
  }

  function kit({
    pane,
    grew = () => {},
    drafts = memory(),
    mentionOn = () => false,
    closeMention = () => {},
    on = listen,
  }) {
    const KIT = new WeakMap();
    const KITS = new Set();
    let booted = false;
    const TYPED = { el: null, at: 0 };
    const typing = (f) => !!f && TYPED.el === f && performance.now() - TYPED.at < 1000;

    function grow(t) {
      const max = Math.max(80, pane(t).clientHeight * 0.4);
      t.style.blockSize = "auto";
      const h = t.scrollHeight + 2;
      t.style.blockSize = Math.min(h, max) + "px";
      t.style.overflowY = h > max ? "auto" : "hidden";
      grew(t);
    }
    function composer(
      f,
      { send, counterFrom, escape: onEscape, mentions, draftKey, verb = "send", cut = true } = {},
    ) {
      if (cut && !(f.maxLength > 0)) f.maxLength = 2000;
      const oneLine = f.tagName === "INPUT" || f.rows === 1;
      const k = {
        f,
        send,
        escape: onEscape,
        mentions,
        draftKey,
        oneLine,
        from: cut ? (counterFrom ?? Math.ceil(f.maxLength * 0.75)) : Number.POSITIVE_INFINITY,
        key: null,
      };
      k.count = el("span", "vf-count-txt");
      k.count.setAttribute("aria-live", "polite");
      k.hint = send && !oneLine ? el("span", "vf-hint vf-keyhint", keyHint(verb)) : null;
      if (mentions)
        for (const [a, v] of [
          ["aria-autocomplete", "list"],
          ["aria-haspopup", "listbox"],
          ["aria-expanded", "false"],
        ])
          f.setAttribute(a, v);
      KIT.set(f, k);
      if (!booted) KITS.add(k);
      return k;
    }
    function paint(k) {
      const n = k.f.value.length;
      const t = n >= k.from ? `${n} / ${k.f.maxLength}` : "";
      if (k.count.textContent !== t) k.count.textContent = t;
    }
    function swap() {
      for (const k of KITS) {
        if (!k.draftKey) {
          if (k.f.isConnected) {
            k.seen = true;
            paint(k);
          } else if (k.seen) KITS.delete(k);
          continue;
        }
        const key = k.draftKey();
        if (key !== k.key) {
          if (k.key !== null) drafts.set(k.key, k.f.value);
          k.key = key;
          k.f.value = drafts.get(key) ?? "";
          if (k.f.tagName === "TEXTAREA") grow(k.f);
        }
        paint(k);
      }
    }
    function store() {
      for (const k of KITS) if (k.key !== null) drafts.set(k.key, k.f.value);
    }
    function sent(f, key) {
      const k = KIT.get(f);
      drafts.set(key, "");
      if (k && k.key === key) {
        f.value = "";
        if (f.tagName === "TEXTAREA") grow(f);
        paint(k);
      }
    }
    on(
      document,
      "input",
      (e) => {
        TYPED.el = e.target;
        TYPED.at = performance.now();
        const k = KIT.get(e.target);
        if (k) paint(k);
      },
      true,
    );
    on(
      document,
      "keydown",
      (e) => {
        const k = KIT.get(e.target);
        if (!k || e.isComposing || e.keyCode === 229) return;
        const send = e.key === "Enter" && k.send && !e.shiftKey && !e.altKey;
        if (mentionOn(e.target)) {
          if (send && (e.ctrlKey || e.metaKey)) {
            e.preventDefault();
            closeMention();
            k.send();
          }
          return;
        }
        if (send && (k.oneLine || e.ctrlKey || e.metaKey)) {
          e.preventDefault();
          k.send();
        } else if (e.key === "Escape" && k.escape) {
          e.preventDefault();
          e.stopPropagation();
          k.escape();
        }
      },
      true,
    );
    return {
      composer,
      grow,
      typing,
      paint,
      swap,
      store,
      sent,
      get: (f) => KIT.get(f),
      fields: KITS,
      boot: () => {
        booted = true;
      },
    };
  }

  const vv = window.visualViewport;
  const docEl = document.documentElement;
  function fitViewport() {
    if (!vv || !window.innerWidth) return;
    const kb = Math.max(
      0,
      Math.round(vv.scale * ((vv.width * window.innerHeight) / window.innerWidth - vv.height)),
    );
    docEl.style.setProperty("--vv-top", vv.offsetTop + "px");
    docEl.style.setProperty("--vv-h", vv.height + "px");
    docEl.style.setProperty("--kb", kb + "px");
    if (kb > 80) docEl.dataset.kb = "";
    else delete docEl.dataset.kb;
    if (window.scrollY || window.scrollX) window.scrollTo(0, 0);
    window.dispatchEvent(new Event("core-viewport"));
  }
  // iOS offsetTop reads 0 at first: https://bugs.webkit.org/show_bug.cgi?id=237851
  const refit = () => {
    fitViewport();
    requestAnimationFrame(() => requestAnimationFrame(fitViewport));
  };
  vv?.addEventListener("resize", refit);
  vv?.addEventListener("scroll", refit);
  fitViewport();

  window.QuestionShape = { OTHER, MOD_KEY, keyHint, markdown, inline, kit, fitViewport, lightning };
})();
