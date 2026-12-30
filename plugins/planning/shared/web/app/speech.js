export function initSpeech(ctx) {
  const { root, ui, on, pref, ibtn, flash } = ctx;
  const TTS =
    "speechSynthesis" in window && typeof window.SpeechSynthesisUtterance === "function"
      ? window.speechSynthesis
      : null;
  const SR = window.SpeechRecognition || window.webkitSpeechRecognition || null;
  const SPEECH = { reading: false, qid: null, rec: null, btn: null, dq: null, local: null };
  const speechLang = () => document.documentElement.lang || navigator.language || "en";
  const readOn = () => !!TTS && !!pref("readAloud", false);
  const dictOn = () => !!SR && !!pref("dictate", false);
  const readBtn = ibtn(
    "vf-tbtn vf-tbtn-quiet vf-icon-btn vf-readbtn",
    "speaker",
    "Read the question aloud",
  );
  readBtn.setAttribute("aria-pressed", "false");
  readBtn.hidden = true;

  function paintRead() {
    const label = SPEECH.reading ? "Stop reading aloud" : "Read the question aloud";
    readBtn.setAttribute("aria-pressed", String(SPEECH.reading));
    readBtn.setAttribute("aria-label", label);
    readBtn.title = label;
  }
  function spokenParts() {
    const shown = (el) => el.getClientRects().length > 0;
    const { fmtBox, qText } = ctx.dom;
    const opts = [
      ...fmtBox.querySelectorAll(
        ".vf-optlabel, .vf-check-l, .vf-rank-l, .vf-pickbtn .vf-pick-l, .vf-scale-end",
      ),
    ];
    return [qText, ...opts]
      .filter(shown)
      .map((el) => el.textContent.trim())
      .filter(Boolean);
  }
  function stopReading() {
    if (!SPEECH.reading) return;
    SPEECH.reading = false;
    SPEECH.qid = null;
    TTS.cancel();
    paintRead();
  }
  function readAloud() {
    if (SPEECH.reading) return stopReading();
    const parts = spokenParts();
    if (!parts.length) return;
    TTS.cancel();
    const lang = speechLang().toLowerCase().split("-")[0];
    const voice =
      TTS.getVoices().find((v) => v.localService && v.lang.toLowerCase().startsWith(lang)) || null;
    SPEECH.reading = true;
    SPEECH.qid = ui.cur;
    parts.forEach((t, i) => {
      const u = new SpeechSynthesisUtterance(t);
      if (voice) u.voice = voice;
      if (i === parts.length - 1)
        u.onend = () => {
          if (SPEECH.reading) {
            SPEECH.reading = false;
            SPEECH.qid = null;
            paintRead();
          }
        };
      u.onerror = () => stopReading();
      TTS.speak(u);
    });
    paintRead();
  }
  readBtn.onclick = readAloud;
  on(
    window,
    "keydown",
    (e) => {
      if (e.key !== "Escape" || (!SPEECH.reading && !SPEECH.rec)) return;
      e.preventDefault();
      e.stopPropagation();
      stopReading();
      stopDictation();
    },
    true,
  );

  const CAN_LOCAL = !!SR && "processLocally" in SR.prototype;
  const DICT_ERR = {
    "not-allowed":
      "Dictation needs the microphone. Allow it for this page in the browser, then try again.",
    "service-not-allowed": "This browser will not run dictation here.",
    "language-not-supported": "This browser cannot dictate in this language.",
    "audio-capture": "No microphone found.",
    network: "Dictation could not reach the browser's speech service.",
  };
  function stopDictation() {
    const r = SPEECH.rec;
    if (r) {
      SPEECH.rec = null;
      r.abort();
      paintDict();
    }
  }
  function paintDict() {
    for (const b of root.querySelectorAll(".vf-dictate")) {
      const active = SPEECH.btn === b && !!SPEECH.rec;
      const label = active ? "Stop dictating" : b._label;
      b.setAttribute("aria-pressed", String(active));
      b.setAttribute("aria-label", label);
      b.title = label;
    }
  }
  function dictInto(f, words) {
    const start = f.selectionStart ?? f.value.length;
    const end = f.selectionEnd ?? start;
    const before = f.value.slice(0, start);
    const sep = before && !/\s$/.test(before) ? " " : "";
    const room =
      (f.maxLength > 0 ? f.maxLength : Number.POSITIVE_INFINITY) - (f.value.length - (end - start));
    const text = (sep + words).slice(0, Math.max(0, room));
    if (!text.trim()) return;
    f.focus({ preventScroll: true });
    f.setRangeText(text, start, end, "end");
    f.dispatchEvent(new Event("input", { bubbles: true }));
  }
  function dictBtn(f, label) {
    const b = ibtn("vf-btn vf-btn-ghost vf-btn-sm vf-dictate", "mic", label);
    b._label = label;
    b.hidden = true;
    b.setAttribute("aria-pressed", "false");
    b.onpointerdown = (e) => e.preventDefault();
    b.onclick = () => {
      const was = SPEECH.btn === b && !!SPEECH.rec;
      stopDictation();
      if (!was && dictOn()) listen(f, b, CAN_LOCAL && (SPEECH.local ?? true));
    };
    return b;
  }
  function listen(f, b, local) {
    const r = new SR();
    r.lang = speechLang();
    r.interimResults = false;
    r.continuous = false;
    r.maxAlternatives = 1;
    if (local) r.processLocally = true;
    let heard = false;
    let fallback = false;
    r.onresult = (e) => {
      const res = e.results[e.results.length - 1];
      if (SPEECH.rec !== r || SPEECH.dq !== ui.cur || !(res?.isFinal ?? true) || !res?.[0]) return;
      heard = true;
      if (local && !SPEECH.local) {
        SPEECH.local = true;
        ctx.fn.fillPcard?.();
      }
      dictInto(f, res[0].transcript.trim());
    };
    r.onerror = (e) => {
      if (
        local &&
        !heard &&
        (e.error === "language-not-supported" || e.error === "service-not-allowed")
      ) {
        SPEECH.local = false;
        fallback = true;
        return;
      }
      if (e.error !== "aborted" && e.error !== "no-speech")
        flash(DICT_ERR[e.error] || "Dictation stopped.");
    };
    r.onend = () => {
      if (SPEECH.rec !== r) return;
      if (fallback) return listen(f, b, false);
      SPEECH.rec = null;
      paintDict();
    };
    SPEECH.rec = r;
    SPEECH.btn = b;
    SPEECH.dq = ui.cur;
    try {
      r.start();
    } catch {
      SPEECH.rec = null;
      flash("Dictation could not start.");
    }
    paintDict();
  }
  function paintSpeech(hasQ) {
    readBtn.hidden = !readOn() || !hasQ;
    if (SPEECH.reading && (readBtn.hidden || SPEECH.qid !== ui.cur)) stopReading();
    const d = dictOn();
    for (const b of root.querySelectorAll(".vf-dictate")) b.hidden = !d;
    if (!d || SPEECH.dq !== ui.cur) stopDictation();
  }

  Object.assign(ctx, { TTS, SR, SPEECH, readBtn, dictBtn, paintSpeech });
  ctx.dom.readBtn = readBtn;
}
