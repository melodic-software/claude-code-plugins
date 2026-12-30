import { AV, revealIn } from "./dom.js";

const MQ = /(?:^|[^\p{L}\p{N}])@([^\s@][^@\n]{0,39}|)$/u;

export function initRichText(ctx) {
  const { Core, E, root, ui, on, isMe, disp, btn, lbtn, claudeAv } = ctx;
  const MN = { labels: null, re: null, by: null };
  function mentionRe() {
    const labels = Core.mentionLabels();
    if (labels !== MN.labels)
      Object.assign(MN, {
        labels,
        re: Core.labelRe([...labels, ["someone", ""]]),
        by: new Map(labels.map(([l, p]) => [l.toLowerCase(), p])),
      });
    return MN.re;
  }
  function withMentions(parent, s) {
    const re = s.includes("@") ? mentionRe() : null;
    if (!re) {
      parent.append(s);
      return;
    }
    let i = 0;
    for (const m of s.matchAll(re)) {
      const at = m.index + m[1].length;
      const pid = MN.by.get(m[2].toLowerCase()) || "";
      if (at > i) parent.append(s.slice(i, at));
      parent.append(
        E("span", "vf-mention" + (pid && isMe(pid) ? " vf-mention-me" : ""), "@" + m[2]),
      );
      i = at + 1 + m[2].length;
    }
    if (i < s.length) parent.append(s.slice(i));
  }
  const MD = { repo: () => Core.state, text: withMentions };
  function setRich(el, text) {
    const k = `${Core.state.repo} ${Core.state.commit}`;
    if (el._t !== text || el._rk !== k) {
      el._t = text;
      el._rk = k;
      el.replaceChildren(QuestionShape.markdown(text, MD));
    }
  }

  function clampBox(cls = "") {
    const box = E("div", ("vf-cbox " + cls).trim());
    const body = E("div", "vf-rich vf-clamp");
    const ctl = E("div", "vf-cctl");
    ctl.hidden = true;
    const more = btn("vf-lbtn");
    const open = lbtn("vf-lbtn", "open", "Open");
    ctl.append(more, open);
    box.append(body, ctl);
    more.onclick = () => {
      ui.exp.has(box._key) ? ui.exp.delete(box._key) : ui.exp.add(box._key);
      paintClamp(box);
      measure(box);
    };
    open.onclick = () => ctx.fn.openReader(box._title, box._meta, body._t, open);
    Object.assign(box, { _body: body, _more: more, _ctl: ctl });
    return box;
  }
  function fillClamp(box, key, text, title, meta) {
    Object.assign(box, { _key: key, _title: title, _meta: meta });
    setRich(box._body, text);
    paintClamp(box);
  }
  function paintClamp(box) {
    const x = ui.exp.has(box._key);
    box._body.classList.toggle("vf-exp", x);
    box._more.textContent = x ? "Show less" : "Show more";
    box._more.setAttribute("aria-expanded", String(x));
  }
  function measure(box) {
    if (!box.offsetParent) return;
    const b = box._body;
    if (ui.exp.has(box._key)) {
      box._ctl.hidden = false;
      b.classList.remove("vf-over");
      return;
    }
    const over = b.scrollHeight > b.clientHeight + 1;
    b.classList.toggle("vf-over", over);
    box._ctl.hidden = !over;
  }
  const measureAll = () => root.querySelectorAll(".vf-cbox").forEach(measure);

  const mentionBox = E("ul", "vf-pop vf-mentions");
  mentionBox.setAttribute("role", "listbox");
  mentionBox.id = "vf-mentions";
  mentionBox.hidden = true;
  mentionBox.setAttribute("aria-label", "People to mention");

  function closeMention() {
    const M = ui.mention;
    if (!M) return;
    ui.mention = null;
    mentionBox.hidden = true;
    M.field.setAttribute("aria-expanded", "false");
    M.field.removeAttribute("aria-activedescendant");
    M.field.removeAttribute("aria-controls");
  }
  const readOnlyField = (f) => f.disabled || f.readOnly;
  function mentionCheck(f) {
    const pos = f.selectionStart;
    if (pos !== f.selectionEnd || readOnlyField(f)) return closeMention();
    const m = f.value.slice(0, pos).match(MQ);
    if (!m) return closeMention();
    const q = m[1].toLowerCase();
    const gone = new Set(Core.state.removed || []);
    const hereNow = new Set(Core.state.presence.map((p) => p.cid));
    const people = Object.entries(Core.state.people || {})
      .filter(([p]) => !isMe(p) && !gone.has(p) && Core.mentionLabel(p).toLowerCase().startsWith(q))
      .map(([pid, v]) => ({
        pid,
        name: v.name,
        label: Core.mentionLabel(pid),
        here: hereNow.has(pid),
      }))
      .sort((a, b) => b.here - a.here || a.name.localeCompare(b.name));
    const claude =
      Kit.get(f)?.mentions === "claude" &&
      "claude".startsWith(q) &&
      !Core.mentionLabels().some(([l]) => l.toLowerCase() === "claude");
    const items = [
      ...(claude ? [{ claude: true, name: "Claude", label: "Claude" }] : []),
      ...people,
    ].slice(0, 6);
    if (!items.length) return closeMention();
    const prev = ui.mention;
    ui.mention = {
      field: f,
      start: pos - m[1].length - 1,
      end: pos,
      items,
      sel: prev?.field === f ? Math.min(prev.sel, items.length - 1) : 0,
    };
    paintMention();
  }
  function paintMention() {
    const M = ui.mention;
    const f = M.field;
    mentionBox.replaceChildren(
      ...M.items.map((p, i) => {
        const li = E("li", "vf-mopt");
        li.id = "vf-mopt-" + i;
        li.setAttribute("role", "option");
        li.setAttribute("aria-selected", String(i === M.sel));
        li.append(
          p.claude ? claudeAv(AV.m) : Core.avatar(p.pid, p.name, AV.m),
          E("span", "vf-mopt-n", p.claude ? "Claude" : disp(p.name)),
          E("span", "vf-meta", p.claude ? "sends it to Claude" : p.here ? "here" : ""),
        );
        li.addEventListener("pointerdown", (e) => {
          e.preventDefault();
          e.stopPropagation();
          pickMention(i);
        });
        return li;
      }),
    );
    mentionBox.hidden = false;
    f.setAttribute("aria-expanded", "true");
    f.setAttribute("aria-controls", mentionBox.id);
    f.setAttribute("aria-activedescendant", "vf-mopt-" + M.sel);
    const R = root.getBoundingClientRect();
    const r = f.getBoundingClientRect();
    const ps = mentionBox.style;
    ps.inlineSize = Math.min(300, Math.max(220, r.width)) + "px";
    ps.insetInlineStart =
      Math.max(8, Math.min(r.left - R.left, R.width - mentionBox.offsetWidth - 8)) + "px";
    if (r.top - R.top - 14 < 88 && R.bottom - r.bottom - 14 < 88) {
      ps.insetBlockStart = "";
      ps.insetBlockEnd = R.bottom - r.bottom + 8 + "px";
      ps.maxBlockSize = Math.max(88, r.height / 2) + "px";
      return;
    }
    const above = r.top - R.top > R.height / 2;
    ps.maxBlockSize = Math.max(88, above ? r.top - R.top - 14 : R.bottom - r.bottom - 14) + "px";
    ps.insetBlockStart = above ? "" : r.bottom - R.top + 6 + "px";
    ps.insetBlockEnd = above ? R.bottom - r.top + 6 + "px" : "";
  }
  function pickMention(i) {
    const M = ui.mention;
    if (!M) return;
    const f = M.field;
    const ins = "@" + M.items[i].label + " ";
    f.value = f.value.slice(0, M.start) + ins + f.value.slice(M.end);
    const at = M.start + ins.length;
    closeMention();
    f.focus({ preventScroll: true });
    f.setSelectionRange(at, at);
    f.dispatchEvent(new Event("input", { bubbles: true }));
  }

  const reveal = (el, must = el) => revealIn(root, el, must);
  const Kit = QuestionShape.kit({
    on,
    pane: (t) => t.closest(".vf-center, .vf-chat, .vf-pop, .vf-rail") || root,
    grew: (t) => {
      if (document.activeElement === t && Kit.typing(t) && !t.closest(".vf-composer-sheet"))
        reveal(t.closest("form") || t, t);
    },
    drafts: {
      get: (k) => ui.kd[k],
      set: (k, v) => {
        if (v) ui.kd[k] = v;
        else delete ui.kd[k];
      },
    },
    mentionOn: (f) => ui.mention?.field === f,
    closeMention: () => closeMention(),
  });

  on(root, "input", (e) => {
    if (Kit.get(e.target)?.mentions && !e.isComposing) mentionCheck(e.target);
  });
  on(document, "selectionchange", () => {
    const M = ui.mention;
    if (M && document.activeElement === M.field) mentionCheck(M.field);
  });
  on(root, "focusout", (e) => {
    if (ui.mention?.field === e.target) closeMention();
  });
  on(
    root,
    "keydown",
    (e) => {
      const M = ui.mention;
      if (!M || e.target !== M.field || e.isComposing) return;
      const n = M.items.length;
      if (e.key === "ArrowDown" || e.key === "ArrowUp") {
        M.sel = (M.sel + (e.key === "ArrowDown" ? 1 : -1) + n) % n;
        paintMention();
      } else if ((e.key === "Enter" && !e.shiftKey && !e.ctrlKey && !e.metaKey) || e.key === "Tab")
        pickMention(M.sel);
      else if (e.key === "Escape") closeMention();
      else return;
      e.preventDefault();
      e.stopPropagation();
    },
    true,
  );

  async function copyOut(text, done, title, from, field) {
    try {
      await navigator.clipboard.writeText(text);
      ctx.flash(done);
    } catch {
      if (field) {
        field.focus();
        field.select();
        ctx.flash("Press Ctrl+C to copy the selected text.");
      } else ctx.fn.openReader(title, "Select it and copy it.", text, from);
    }
  }

  Object.assign(ctx, {
    setRich,
    clampBox,
    fillClamp,
    measureAll,
    mentionBox,
    paintMention,
    Kit,
    copyOut,
  });
  ctx.dom.mentionBox = mentionBox;
}
