import { AV, smooth, sync } from "./dom.js";
import { icon } from "./icons.js";

export function initCompareView(ctx) {
  const {
    Core,
    E,
    ui,
    on,
    btn,
    ibtn,
    claudeAv,
    dots,
    showMore,
    clampBox,
    fillClamp,
    ordered,
    leadOf,
    claudeHidden,
    claudeChosen,
    resultsWait,
    isChoice,
    isMe,
    hasAnswered,
    disp,
    avStack,
  } = ctx;

  const cmp = E("div", "vf-cmp");
  const board = E("div", "vf-board");
  board.setAttribute("aria-label", "All questions side by side");
  const fadeL = E("div", "vf-fade vf-fade-l");
  const fadeR = E("div", "vf-fade vf-fade-r");
  const arrL = ibtn("vf-edge vf-edge-l", "chevL", "Scroll to earlier questions");
  const arrR = btn("vf-edge vf-edge-r");
  arrR.setAttribute("aria-label", "Scroll to more questions");
  const arrRTxt = E("span");
  arrR.append(arrRTxt, icon("chevR"));
  cmp.append(board, fadeL, fadeR, arrL, arrR);

  const colStep = () => (board.firstChild?.offsetWidth || 300) + 12;
  on(board, "scroll", () => ctx.fn.edges(), { passive: true });
  arrL.onclick = () => board.scrollBy({ left: -colStep(), behavior: smooth() });
  arrR.onclick = () => board.scrollBy({ left: colStep(), behavior: smooth() });

  function renderCompare(cmpQs) {
    if (ui.mode !== "compare") return;
    sync(
      board,
      cmpQs,
      (x) => x.id,
      (x) => {
        const col = E("section", "vf-col");
        const head = E("header", "vf-col-head");
        const title2 = btn("vf-col-q");
        const meta = E("div", "vf-col-meta");
        const badge = E("span", "vf-lock-badge vf-lock-badge-sm");
        badge.append(icon("lock"), E("span", null, "Locked"));
        meta.append(
          E("span", "vf-meta"),
          badge,
          E("span", "vf-review vf-review-sm"),
          E("span", "vf-avrow"),
          dots(),
        );
        meta.children[2].append(icon("alert"), E("span"));
        head.append(title2, meta);
        const pin = E("div", "vf-col-pin");
        const pinText = clampBox("vf-lock-text vf-lock-text-sm");
        const pinFrom = E("div", "vf-lock-from");
        pin.append(pinText, pinFrom);
        const cards = E("ul", "vf-col-cards");
        cards.setAttribute("role", "list");
        const empty = E("p", "vf-empty vf-empty-sm", "No answers yet.");
        const opts = E("div", "vf-col-fmt");
        const cbar = btn("vf-claudebar vf-claudebar-sm");
        cbar.append(claudeAv(16), E("span", "vf-claudebar-t"));
        cbar.onclick = () => {
          ui.revealed.add(x.id);
          ctx.fn.render();
        };
        const foot = E("div", "vf-col-foot");
        const open = btn("vf-btn vf-btn-ghost vf-btn-sm", "Open in Focus");
        foot.append(open);
        const more = showMore("ans", 12, { all: true });
        const sc = E("div", "vf-col-scroll");
        sc.append(pin, opts, cbar, cards, more.foot, empty);
        col.append(head, sc, foot);
        col._k = { title2, meta, pin, pinText, pinFrom, cards, empty, open, opts, cbar, more };
        const go = () => ctx.fn.focusQuestion(x.id);
        title2.onclick = go;
        open.onclick = go;
        return col;
      },
      (col, x) => {
        const k = col._k;
        const [cnt, badge, rv, avs, dts] = k.meta.children;
        const all = ordered(x.id);
        const xl = Core.lockOf(x.id);
        const lead = leadOf(x.id);
        const hideOn = claudeHidden(x.id);
        const pw = resultsWait(x);
        const waitingC = all.filter(
          (a) =>
            (a.claude && (pw || (hideOn && !claudeChosen(a, x.id, lead)))) ||
            (pw && !a.claude && !isMe(a.cid)),
        );
        const ans = all.filter((a) => !waitingC.includes(a));
        k.cbar.hidden = !waitingC.length || (pw && x.purpose === "poll");
        k.cbar.lastChild.textContent = waitingC.some((a) => !a.claude)
          ? `Show answers (${waitingC.length})`
          : `Show Claude's take (${waitingC.length})`;
        ctx.fn.fillColFormat(k.opts, x);
        const others = Core.others(x.id);
        k.title2.textContent = x.text;
        col.classList.toggle("vf-col-cur", x.id === ui.cur);
        col.classList.toggle("vf-col-locked", !!xl);
        const nPeople = all.filter((a) => !a.claude).length;
        cnt.textContent = isChoice(x)
          ? `${nPeople} answered`
          : `${nPeople} answer${nPeople === 1 ? "" : "s"}`;
        badge.hidden = !xl;
        rv.lastChild.textContent = ctx.fn.reviewText(x);
        rv.hidden = !x.needsReview;
        avStack(avs, others, 3, AV.s);
        dts.classList.toggle(
          "vf-on",
          others.some((p) => p.typing),
        );
        k.pin.hidden = !xl;
        if (xl) {
          fillClamp(k.pinText, "cl:" + x.id, xl.text, "Locked answer", `${x.id}: ${x.text}`);
          k.pinFrom.textContent = `Locked, from ${xl.name === "Claude" ? "Claude" : disp(xl.name)}`;
        }
        sync(
          k.cards,
          k.more.page(
            ans.filter((a) => !xl || a.cid !== xl.answerCid),
            k.cards,
            "ans:" + x.id,
          ),
          (a) => a.ref || a.cid,
          () => ctx.fn.buildCard(true),
          (li, a) => ctx.fn.fillCard(li, a, x.id, a.cid === lead, true),
        );
        k.empty.hidden = ans.length > 0 || waitingC.length > 0 || isChoice(x);
        k.open.textContent = xl
          ? "Open in Focus"
          : hasAnswered(x.id)
            ? "Edit my answer"
            : "Answer in Focus";
      },
    );
    requestAnimationFrame(() => ctx.fn.edges());
  }

  Object.assign(ctx.dom, { cmp, board, fadeL, fadeR, arrL, arrR, arrRTxt });
  Object.assign(ctx.fn, { renderCompare });
}
