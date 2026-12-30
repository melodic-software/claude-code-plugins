import { answerLine, KIND_REQ, plural } from "./dom.js";

export function initPersonView(ctx) {
  const { Core, E, ui, btn, ibtn, dialogEl, disp, isMe, since, nameOf, pickedText, fail } = ctx;

  const personPop = dialogEl("vf-pop vf-panel vf-personpop", { labelledby: "vf-personpop-h" });
  personPop.dataset.kind = "panel";
  personPop.dataset.phone = "sheet";
  const ppvHead = E("div", "vf-pp-head");
  const ppvH = E("h2", "vf-pop-title");
  ppvH.id = "vf-personpop-h";
  const ppvClose = ibtn("vf-tbtn vf-icon-btn vf-popx", "x", "Close the person view");
  ppvHead.append(ppvH, ppvClose);
  const ppvActs = ctx.fn.personActs(() => ui.personView);
  const ppvRow = E("div", "vf-acts vf-ppv-acts");
  ppvRow.append(ppvActs.lead, ppvActs.trust, ppvActs.remove);
  const ppvBody = E("div", "vf-pscroll vf-ppv-body");
  personPop.append(ppvHead, ppvRow, ppvBody);

  function openPersonView(pid, anchor) {
    ui.personView = pid;
    ppvBody._sig = "";
    fillPersonView();
    ctx.fn.openSurface(personPop, anchor);
  }

  function fillPersonView() {
    const S = Core.state;
    const pid = ui.personView;
    if (!pid) return;
    const name = nameOf(pid);
    const gone = (S.removed || []).includes(pid);
    ppvH.textContent = `${disp(name)}: everything they did`;
    ctx.fn.paintPersonActs(ppvActs, pid, "view");
    ppvRow.hidden = pid === "host" || isMe(pid);
    const answers = [];
    const votes = [];
    for (const q of S.questions) {
      for (const a of Core.answersFor(q.id)) {
        if (a.cid === pid && !a.claude && !a.option) answers.push([q, a]);
        else if ((a.votes || []).includes(pid)) votes.push([q, a]);
      }
    }
    const reqs = (S.requests || []).filter((r) => r.cid === pid);
    const msgs = S.chat.filter((m) => m.cid === pid);
    const cleared = (S.cleared || []).filter((t) => t.cid === pid);
    const sig = JSON.stringify([
      name,
      gone,
      answers.map(([q, a]) => [
        q.id,
        a.ref,
        answerLine(a),
        a.pick,
        a.picks,
        a.value,
        a.order,
        !!a.hidden,
        !!a.hostEdited,
        a.versions || 0,
      ]),
      votes.map(([q, a]) => [q.id, a.ref, answerLine(a)]),
      reqs.map((r) => [r.id, r.status, r.text]),
      msgs.map((m) => [m.id, m.text]),
      cleared.map((t) => [t.qid, t.ref, t.ts]),
    ]);
    if (ppvBody._sig === sig) return;
    ppvBody._sig = sig;
    const section = (title, rows, empty) => {
      const s = E("section", "vf-ppv-sec");
      const ul = E("ul", "vf-ppv-list");
      s.append(E("h3", "vf-pop-sub", `${title} (${rows.length})`));
      if (rows.length) {
        ul.append(...rows);
        s.append(ul);
      } else s.append(E("p", "vf-empty vf-empty-sm", empty));
      return s;
    };
    const row = (head, text, ...acts) => {
      const li = E("li", "vf-ppv-item");
      const top2 = E("div", "vf-ppv-head");
      top2.append(E("span", "vf-ppv-q", head));
      li.append(top2, E("p", "vf-ppv-t", text));
      if (acts.length) {
        const r = E("div", "vf-acts");
        r.append(...acts);
        li.append(r);
      }
      return li;
    };
    const ansRows = answers.map(([q, a]) => {
      const said = [answerLine(a), pickedText(q, a)].filter(Boolean).join(" | ") || "(no text)";
      const marks = [
        a.hidden ? "hidden" : "",
        a.hostEdited ? "edited by you" : "",
        a.versions ? plural(a.versions, "earlier version") : "",
      ].filter(Boolean);
      const hide = btn("vf-btn vf-btn-ghost vf-btn-sm", a.hidden ? "Show" : "Hide");
      hide.setAttribute(
        "aria-label",
        `${a.hidden ? "Show" : "Hide"} ${disp(name)}'s answer on ${q.id}`,
      );
      hide.onclick = () => ctx.fn.toggleHidden(q.id, a);
      const edit = btn("vf-btn vf-btn-ghost vf-btn-sm", "Edit");
      edit.setAttribute("aria-label", `Edit ${disp(name)}'s answer on ${q.id}`);
      edit.onclick = () => ctx.fn.openEdit(q.id, a, edit);
      return row(`${q.id}${marks.length ? ` (${marks.join(", ")})` : ""}`, said, hide, edit);
    });
    const voteRows = votes.map(([q, a]) =>
      row(
        q.id,
        a.option
          ? `Picked: ${a.text}`
          : a.claude
            ? `Voted for Claude's card: ${a.text}`
            : `Voted for ${disp(a.name)}'s answer: ${answerLine(a)}`,
      ),
    );
    const reqRows = reqs.map((r) =>
      row(`${r.qid}, ${r.status}`, `${KIND_REQ[r.kind] || "Request"}: ${r.text}`),
    );
    const chatRows = msgs.map((m) => row(since(m.ts), m.text));
    const clearedRows = cleared.map((t) => {
      const show = btn("vf-btn vf-btn-ghost vf-btn-sm", "Show what it said");
      show.setAttribute("aria-label", `Show what ${disp(name)}'s cleared answer on ${t.qid} said`);
      const li = row(`${t.qid}, cleared ${since(t.ts)}${t.hidden ? " (hidden)" : ""}`, "", show);
      const out = li.querySelector(".vf-ppv-t");
      const ol = E("ol", "vf-history");
      li.append(ol);
      show.onclick = () =>
        Core.cardHistory(t.qid, t.ref)
          .then((h) => {
            out.textContent = h.text || "(no text)";
            ctx.fn.fillHistory(ol, h.history);
            show.hidden = true;
          })
          .catch(fail);
      return li;
    });
    ppvBody.replaceChildren(
      section("Answers and picks", ansRows, "No answers."),
      section("Votes", voteRows, "No votes."),
      section("Requests to Claude", reqRows, "No requests."),
      section("Chat", chatRows, "No chat messages."),
      ...(clearedRows.length
        ? [section("Cleared after you hid or edited them", clearedRows, "")]
        : []),
    );
  }

  ctx.dom.personPop = personPop;
  Object.assign(ctx.fn, { openPersonView, fillPersonView });
}
