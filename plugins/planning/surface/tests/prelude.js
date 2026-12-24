page => {
  const R = [];
  const ok = (name, pass, detail) => R.push((pass ? "PASS " : "FAIL ") + name + (detail === undefined ? "" : "  [" + detail + "]"));
  const errors = [];
  page.on("console", m => { if (m.type() === "error") errors.push(m.text() + (m.location().url ? " at " + m.location().url : "")); });
  page.on("pageerror", e => errors.push(String(e)));
  const base = "http://127.0.0.1:__PORT__/";
  const state = async () => (await page.request.get(base + "api/state")).json();
  const events = async () => (await state()).responses.events;
  const sel = async () => page.evaluate(() => (document.querySelector('.qbtn[aria-current="true"]') || {}).dataset?.q || (document.querySelector('.sumbtn[aria-current="true"]') ? "summary" : null));
  const token = async () => page.$eval('meta[name="interview-token"]', m => m.content);
  const post = async body => page.request.post(base + "api/answer", {headers: {"Content-Type": "application/json", "X-Interview-Token": await token()}, data: body});
  const until = (fn, arg, timeout = 8000) => page.waitForFunction(fn, arg, {timeout, polling: 50}).then(() => true).catch(() => false);
  const trackIo = () => {
    const io = {pending: 0, done: 0, applied: null, fetch: window.fetch.bind(window),
      sig: s => JSON.stringify([s.questions, s.responses, s.theme, s.settings, s.watchSeq, s.instance, s.listener && [s.listener.state, s.listener.waiters > 0, !!s.listener.lease, s.listener.lastDeliverAt]])};
    window.__io = io;
    window.fetch = function () { io.pending++; const end = () => setTimeout(() => { io.pending--; io.done = performance.now(); }, 0); const p = io.fetch.apply(null, arguments); p.then(r => r.clone().text()).then(end, end); return p; };
    const ES = window.EventSource;
    if (ES) window.EventSource = class extends ES { constructor(...a) { super(...a); io.es = this; this.addEventListener("state", e => setTimeout(() => { try { io.applied = io.sig(JSON.parse(e.data)); } catch { io.applied = null; } }, 0)); } };
  };
  const settle = async (ms = 6000) => {
    const end = Date.now() + ms;
    const left = () => Math.max(1, end - Date.now());
    await page.evaluate(t => new Promise(r => { requestAnimationFrame(() => requestAnimationFrame(r)); setTimeout(r, t); }), Math.min(ms, 100)).catch(() => {});
    if (!(await until(() => { const io = window.__io; return !!io && io.pending === 0 && performance.now() - io.done > 150; }, null, left()))) return;
    const want = await page.evaluate(() => window.__io.fetch("/api/state?probe=1", {cache: "no-store"}).then(r => r.json()).then(window.__io.sig)).catch(() => null);
    if (want === null) { await page.waitForTimeout(left()); return; }
    await until(w => window.__io.applied === w && window.__io.pending === 0, want, left());
  };
  const waitSaved = () => until(() => { const t = document.getElementById("toast")?.textContent || ""; return !!t && t !== "Saving." && (!window.__io || window.__io.pending === 0); }, null, 10000);
  const untilCurrent = id => until(want => (document.querySelector('.qbtn[aria-current="true"]') || {}).dataset?.q === want, id, 4000);
  const untilPicked = async id => {
    await untilCurrent(id);
    await until(() => !(document.getElementById("dscroll")?.getAnimations?.() || []).some(a => a.playState === "running"), null, 1500);
  };
  const pickWith = settled => async id => {
    const q = '.qbtn[data-q="' + id + '"]';
    const b = ".rail-list " + q;
    await until(s => !!document.querySelector(s), b, 8000);
    for (let i = 0; i < 4; i++) {
      if (!(await page.isVisible(b))) await page.click('.sec[data-collapsed="true"]:has(' + q + ") .sec-h", {timeout: 2000}).catch(() => {});
      if (await page.click(b, {timeout: 2000}).then(() => true, () => false)) return settled(id);
    }
    await page.click(b);
    await settled(id);
  };
  return {R, ok, errors, base, state, events, sel, token, post, until, trackIo, settle, waitSaved, untilCurrent, untilPicked, pickWith};
}
