import { plural } from "./dom.js";
import { icon } from "./icons.js";

export function initTreeView(ctx) {
  const {
    Core,
    E,
    ui,
    btn,
    st,
    tb,
    roundOf,
    shownQuestions,
    peopleAnswers,
    notOpenYet,
    laterItems,
    disp,
  } = ctx;

  const treeV = E("div", "vf-treev");
  const tree = E("div", "vf-tree");
  tree.setAttribute("aria-label", "Decision tree");
  treeV.append(tree);

  function reviewText(q) {
    const r = q.needsReview;
    return r
      ? `Needs review: ${r.because} ${r.why === "possibly-reopened" ? "may be reopened" : "changed"}`
      : "";
  }

  function renderTree(S, mod, cur) {
    const parked = mod ? S.ideas.filter((i) => i.status === "parked") : [];
    const later = laterItems();
    const shownT = shownQuestions();
    const T = tb();
    const sig = JSON.stringify([
      S.questions.map((q) => [
        q.id,
        q.text,
        roundOf(q),
        q.needsReview?.because,
        q.needsReview?.why,
        Core.lockOf(q.id)?.text,
        Core.answersFor(q.id).length,
      ]),
      parked.map((i) => [i.id, i.text]),
      later.map((i) => [i.id, i.text, i.reason]),
      ui.cur,
      cur,
      st().showNames,
      shownT.map((q) => q.id),
      [...ui.treeClosed],
      T.round,
    ]);
    if (tree._sig === sig) return;
    tree._sig = sig;
    const focusKey = tree.contains(document.activeElement)
      ? document.activeElement.dataset.tkey
      : null;
    const node = (tag, cls, key) => {
      const n = tag === "button" ? btn(cls) : E(tag, cls);
      if (key) n.dataset.tkey = key;
      return n;
    };
    const rootUl = E("ul", "vf-tree-ul");
    rootUl.setAttribute("role", "list");
    const nums = [...new Set([...S.questions.map(roundOf), cur])]
      .sort((a, b) => a - b)
      .filter((n) => T.round === "all" || String(n) === T.round);
    for (const n of nums) {
      const all = S.questions.filter((q) => roundOf(q) === n);
      const qs = shownT.filter((q) => roundOf(q) === n);
      if (!qs.length && all.length) continue;
      const decided = all.filter((q) => Core.lockOf(q.id)).length;
      const closed = ui.treeClosed.has(n);
      const rLi = E("li", "vf-tn");
      const rNode = node(all.length ? "button" : "div", "vf-tnode vf-tround", "r:" + n);
      rNode.append(
        E("span", "vf-tlabel", `Round ${n}`),
        E(
          "span",
          "vf-meta",
          all.length
            ? qs.length < all.length
              ? `${qs.length} of ${all.length} shown`
              : `${decided} of ${all.length} decided`
            : "Not opened yet",
        ),
      );
      if (all.length) {
        rNode.append(icon("chevD", "vf-i vf-chev vf-tchev"));
        rNode.setAttribute("aria-expanded", String(!closed));
        rNode.onclick = () => {
          closed ? ui.treeClosed.delete(n) : ui.treeClosed.add(n);
          ctx.fn.render();
        };
      }
      rLi.append(rNode);
      const qUl = E("ul", "vf-tree-ul");
      for (const q of closed ? [] : qs) {
        const lk = Core.lockOf(q.id);
        const qLi = E("li", "vf-tn");
        const qNode = node("button", "vf-tnode vf-tq", "q:" + q.id);
        qNode.classList.toggle("vf-tcur", q.id === ui.cur);
        const stat = E("span", "vf-tstat");
        stat.dataset.stat = lk ? "locked" : "open";
        stat.append(icon(lk ? "lock" : "chevR"));
        const lbl = E("span", "vf-tlabel");
        lbl.append(E("span", "vf-tid", q.id), E("span", "vf-ttxt", q.text));
        qNode.append(stat, lbl);
        if (q.needsReview) {
          const r = E("span", "vf-review vf-review-sm");
          r.append(icon("alert"), E("span", null, reviewText(q)));
          qNode.append(r);
        }
        qNode.onclick = () => ctx.fn.focusQuestion(q.id);
        qNode.setAttribute("aria-current", q.id === ui.cur ? "true" : "false");
        qLi.append(qNode);
        const aUl = E("ul", "vf-tree-ul");
        const aLi = E("li", "vf-tn");
        const aNode = node(
          "button",
          "vf-tnode vf-tleaf " + (lk ? "vf-tlocked" : "vf-topen"),
          "a:" + q.id,
        );
        const n2 = peopleAnswers(q.id).filter((a) => !a.claude).length;
        const from = lk
          ? lk.poll
            ? "counts final"
            : lk.name === "Claude"
              ? "from Claude"
              : lk.name === "Option"
                ? "the group's pick"
                : `from ${disp(lk.name)}`
          : "";
        if (lk)
          aNode.append(
            E("span", "vf-ttxt", lk.poll ? "Poll closed" : lk.text),
            E("span", "vf-meta", from),
          );
        else
          aNode.append(
            E("span", "vf-ttxt", notOpenYet(q) ? "Not open yet" : "Open"),
            E("span", "vf-meta", n2 ? plural(n2, "answer") : "no answers yet"),
          );
        aNode.onclick = () => ctx.fn.focusQuestion(q.id);
        aLi.append(aNode);
        aUl.append(aLi);
        qLi.append(aUl);
        qUl.append(qLi);
      }
      if (qs.length && !closed) rLi.append(qUl);
      rootUl.append(rLi);
    }
    const ideaGroup = (cls, title, count, ideas, leaf) => {
      if (!ideas.length) return;
      const gLi = E("li", cls);
      const gNode = node("div", "vf-tnode vf-tround");
      const gUl = E("ul", "vf-tree-ul");
      gNode.append(E("span", "vf-tlabel", title), E("span", "vf-meta", count));
      for (const i of ideas) {
        const li = E("li", "vf-tn");
        li.append(leaf(i));
        gUl.append(li);
      }
      gLi.append(gNode, gUl);
      rootUl.append(gLi);
    };
    ideaGroup("vf-tn vf-tparked", "Parked", plural(parked.length, "proposal"), parked, (i) => {
      const b = node("button", "vf-tnode vf-tleaf vf-tgrey", "p:" + i.id);
      b.append(E("span", "vf-ttxt", i.text), E("span", "vf-meta", `from ${disp(i.name)}`));
      b.onclick = () => {
        ui.propFilter = "parked";
        const { propRow } = ctx.dom;
        ctx.fn.openSurface(ctx.PP.pop, propRow.offsetParent ? propRow : b);
      };
      return b;
    });
    ideaGroup(
      "vf-tn vf-tparked vf-tlater",
      "Later",
      `${plural(later.length, "item")}, for the tracker`,
      later,
      (i) => {
        const b = node(mod ? "button" : "div", "vf-tnode vf-tleaf vf-tgrey", "l:" + i.id);
        b.append(
          E("span", "vf-ttxt", i.text),
          E("span", "vf-meta", i.reason ? i.reason : `from ${disp(i.name)}`),
        );
        if (mod) b.onclick = () => ctx.fn.showMode("host");
        return b;
      },
    );
    tree.replaceChildren(rootUl);
    if (S.questions.length && !shownT.length)
      tree.append(
        E("p", "vf-empty", "No questions match these filters. Choose All to see every question."),
      );
    if (!S.questions.length)
      tree.append(E("p", "vf-empty", "No questions yet. The tree grows as rounds open."));
    if (focusKey)
      tree.querySelector(`[data-tkey="${CSS.escape(focusKey)}"]`)?.focus({ preventScroll: true });
  }

  Object.assign(ctx.dom, { treeV, tree });
  Object.assign(ctx.fn, { reviewText, renderTree });
}
