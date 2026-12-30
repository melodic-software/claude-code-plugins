(() => {
  const { OTHER } = window.QuestionShape;
  const { errorText } = window.ErrorMessages;
  const { CLAUDE_KEY, DEFAULTS, cidOf, initialsOf, isOther, labelRe, mentionLabel, mentionLabels, optOut, plain, qOf, toView, tokenize } = window.SnapshotView;
  const memory = new Map();
  const local = (() => { try { const s = window.localStorage; s.setItem("_t", "1"); s.removeItem("_t"); return s; } catch { return null; } })();
  const store = local || { getItem: k => memory.get(k) ?? null, setItem: (k, v) => memory.set(k, v), removeItem: k => memory.delete(k) };
  const get = k => { try { return store.getItem(k); } catch { return memory.get(k) ?? null; } };
  const put = (k, v) => { try { store.setItem(k, v); } catch { memory.set(k, v); } };
  const drop = k => { try { store.removeItem(k); } catch {} memory.delete(k); };
  const withAtt = extra => (extra?.attachments?.length ? { attachments: extra.attachments } : {});
  const hex = n => [...crypto.getRandomValues(new Uint8Array(n))].map(b => b.toString(16).padStart(2, "0")).join("");

  let secret = get("secret") || "";
  const hashParams = new URLSearchParams(location.hash.slice(1));
  const unhash = key => {
    hashParams.delete(key);
    history.replaceState(null, "", location.pathname + location.search + (hashParams.toString() ? "#" + hashParams : ""));
  };
  const joinKey = hashParams.get("join") || "";
  const pairCode = hashParams.get("pair") || "";
  if (pairCode) unhash("pair");
  let adopt = hashParams.get("me") || "";
  const ownerToken = (() => {
    const tab = (() => { try { return window.sessionStorage; } catch { return null; } })();
    const fromHash = hashParams.get("owner") || "";
    if (fromHash) {
      try { tab.setItem("owner", fromHash); if (tab.getItem("owner") === fromHash) unhash("owner"); } catch {}
      return fromHash;
    }
    if (adopt) return "";
    const nav = performance.getEntriesByType?.("navigation")?.[0]?.type;
    let kept = "";
    if (nav === "reload" || nav === "back_forward") try { kept = tab.getItem("owner") || ""; } catch {}
    return kept || get("ownerDevice") || "";
  })();
  const switchTo = adopt && !ownerToken && secret && secret !== adopt ? adopt : "";
  if (adopt && !ownerToken) {
    if (switchTo) adopt = "";
    else { secret = adopt; put("secret", adopt); drop("pid"); drop("name"); }
    unhash("me");
  }
  if (ownerToken) secret = "";
  const ownerDevice = !!ownerToken && ownerToken === get("ownerDevice");

  const listeners = new Set();
  const reloadHooks = new Set();
  const AVATARS = new Map();
  let focusQ = "";
  let typingUntil = 0;
  let chatTypingUntil = 0;
  let lastOk = 0;
  let shownAt = null;
  let joining = null;
  let snap = null;
  let rev = 0;
  let etag = "";
  let build = "";
  const COLORS = ["c1", "c2", "c3", "c4", "c5", "c6", "c7", "c8", "c9", "c10"];
  const hash = s => [...s].reduce((h, c) => (h * 31 + c.charCodeAt(0)) >>> 0, 7);

  function refOf(qid, target) {
    if (/^[pco]:/.test(target)) return target;
    if (CLAUDE_KEY[target]) return "c:" + CLAUDE_KEY[target];
    const opts = (qOf(Core.state.questions, qid)?.options || []).map(o => o.id);
    return opts.includes(target) ? "o:" + optOut(target) : "p:" + target;
  }
  const contractPick = f => ("option" in f ? { option: f.option ? optOut(f.option) : "" } : f);
  const OPPOSITE = { thumbs: "down", down: "thumbs" };
  const ownRecord = a => a.cid === Core.me.cid && !a.claude && !a.option;
  const afterTyping = p => p.then(r => { typingUntil = 0; return r; });
  const shareBase = () => (Core.state.shareUrl || location.origin).replace(/\/$/, "");
  const Core = {
    GENERAL: "session",
    me: { cid: secret ? get("pid") || "" : ownerToken ? "host" : "", name: get("name") || "", isOwner: !!ownerToken, isLeader: false, isTrusted: false },
    state: structuredClone(DEFAULTS),
    live: false,
    errorText,
    span(ts) {
      const s = Math.max(0, Math.round((Core.state.serverTime || Date.now() / 1000) - ts));
      return s < 60 ? "" : s < 3600 ? `${Math.floor(s / 60)} min` : s < 86400 ? `${Math.floor(s / 3600)} h` : `${Math.floor(s / 86400)} d`;
    },
    since(ts) { const d = Core.span(ts); return d ? `${d} ago` : "just now"; },

    subscribe(fn) { listeners.add(fn); fn(Core.state, Core); return () => listeners.delete(fn); },
    onReload(fn) { reloadHooks.add(fn); return () => reloadHooks.delete(fn); },

    COLORS,
    colorIdOf: id => (COLORS.includes(Core.state.people?.[id]?.color) ? Core.state.people[id].color : COLORS[hash(id || "") % COLORS.length]),
    colorFor: id => `var(--pc-${Core.colorIdOf(id)})`,
    initials: initialsOf,
    plain,
    mentionLabel,
    mentionLabels,
    tokenize,
    labelRe,
    el(tag, cls, text) { const e = document.createElement(tag); if (cls) e.className = cls; if (text != null) e.textContent = text; return e; },
    avatar(personCid, name, size = 28) {
      const a = Core.el("span", "core-avatar", Core.initials(name));
      a.style.setProperty("--av", Core.colorFor(personCid));
      a.dataset.who = personCid || "";
      a.style.width = a.style.height = size + "px";
      a.style.fontSize = Math.max(9, Math.round(size * 0.4)) + "px";
      a.title = name;
      Core.paintAvatar(a);
      return a;
    },
    avatarOf(id) {
      const s = Core.state;
      if (!id || !s.settings?.showNames) return "";
      if (id === Core.me?.cid) return (s.myUploads || []).find(u => u.avatar && u.status === "done")?.id || "";
      return s.people?.[id]?.avatar || "";
    },
    paintAvatar(a) {
      const id = Core.avatarOf(a.dataset.who);
      const img = a.querySelector(":scope > img.core-avatar-img");
      if (a.dataset.avatar === id && !!img === !!id) return;
      a.dataset.avatar = id;
      img?.remove();
      const url = AVATARS.get(id);
      if (!id || (typeof url === "number" && Date.now() < url)) return;
      if (typeof url === "string") {
        const i = document.createElement("img");
        i.className = "core-avatar-img"; i.alt = ""; i.decoding = "async"; i.src = url;
        i.onerror = () => i.remove();
        a.append(i);
        return;
      }
      if (url instanceof Promise) return;
      AVATARS.set(id, Core.uploadImage(id).then(u => AVATARS.set(id, u), () => AVATARS.set(id, Date.now() + 30000)).then(() => {
        for (const el of document.querySelectorAll(`.core-avatar[data-avatar="${id}"]`)) { el.dataset.avatar = ""; Core.paintAvatar(el); }
      }));
    },

    answersFor: qid => Core.state.answers[qid] || [],
    myRecord: qid => { const d = scopeOf(qid).device; return Core.answersFor(qid).find(a => ownRecord(a) && (!d || a.device === d)); },
    myAnswer: qid => Core.myRecord(qid)?.text || "",
    myOtherDevices: qid => { const d = scopeOf(qid).device; return d ? [...new Set(Core.answersFor(qid).filter(a => ownRecord(a) && a.device && a.device !== d).map(a => a.device))] : []; },
    thisDevice: () => deviceKind(),
    others: qid => Core.state.presence.filter(p => p.cid !== Core.me.cid && (qid == null || p.q === qid)),
    owner: () => Core.state.presence.find(p => p.owner),

    setFocus(qid) { focusQ = qid || ""; beat(); },
    setTyping() { const was = Date.now() < typingUntil; typingUntil = Date.now() + 3000; if (!was) beat(); },
    setChatTyping() { const was = Date.now() < chatTypingUntil; chatTypingUntil = Date.now() + 3000; if (!was) beat(); },

    canModerate: () => Core.me.isOwner || Core.me.isLeader,
    lockOf: qid => Core.state.locks[qid] || null,
    suggestionsFor: qid => Core.state.suggestions[qid] || [],
    viewsOf: v => (v?.asset ? (/\.html$/.test(v.asset) ? { shots: [], snapshot: v.asset, live: null } : { shots: [v.asset], snapshot: "", live: null })
      : { shots: v?.shots || [], snapshot: v?.snapshot || "", live: v?.live || null }),
    liveOf: v => (v?.live ? Core.state.lives.find(e => e.id === v.live.id) || null : null),
    liveLink(v) {
      const e = Core.liveOf(v);
      if (!e?.url || e.status.kind !== "running" || !/^https:\/\/[a-z0-9.-]+(:[0-9]{1,5})?$/.test(e.url)) return "";
      try { const u = new URL(v.live.path, e.url); return u.origin === e.url && !u.hash && !u.pathname.startsWith("//") ? u.href : ""; } catch { return ""; }
    },
    approveLive: (id, attest) => act("/api/live/approve", { id, ...(attest ? { attest: true } : {}) }),
    stopLive: id => act("/api/live/stop", { id }),
    viewsOff(v) {
      const { shots, snapshot, live } = Core.viewsOf(v);
      const on = Core.state.settings.prototypeTiers;
      if (!shots.length && !snapshot && !live) return ["off"];
      return [...(shots.length && !on.includes("screenshot") ? ["screenshot"] : []), ...(snapshot && !on.includes("snapshot") ? ["snapshot"] : []),
        ...(live && !on.includes("live") ? ["live"] : [])];
    },
    versionsOf(qid, vid) {
      const at = new Map();
      const next = new Map();
      const key = (q, v) => `${q}/${v}`;
      for (const q of Core.state.questions) for (const v of q.formatKind === "prototype" ? q.variants || [] : []) {
        at.set(key(q.id, v.id), { qid: q.id, variant: v.id, label: v.label, views: Core.viewsOf(v), round: q.round, previous: v.previous });
        if (v.previous) next.set(key(v.previous.qid, v.previous.variant), key(q.id, v.id));
      }
      if (!at.has(key(qid, vid))) return [];
      const line = [key(qid, vid)];
      const seen = new Set(line);
      for (let p = at.get(line[0]).previous; p && at.has(key(p.qid, p.variant)) && !seen.has(key(p.qid, p.variant)); p = at.get(line[0]).previous) {
        line.unshift(key(p.qid, p.variant)); seen.add(line[0]);
      }
      for (let k = next.get(line.at(-1)); k && at.has(k) && !seen.has(k); k = next.get(k)) { line.push(k); seen.add(k); }
      return line.map((k, i) => { const { previous: _, ...x } = at.get(k); return { ...x, n: i + 1, current: i === line.length - 1 }; });
    },

    answerCiting: (qid, text, cites, extra) => afterTyping(act("/api/answer", { qid, text, cites, ...(extra?.attachments ? { attachments: extra.attachments } : {}), ...where(), ...scopeOf(qid) })),
    pick: (qid, option, comment, opts) => Core.pickWith(qid, { option: option || "" }, { comment, other: opts?.other }),
    pickWith: (qid, fields, { comment, other, attachments } = {}) => {
      const body = { qid, ...contractPick(fields), ...(other == null ? { comment: comment || "" } : { other }), ...(attachments ? { attachments } : {}), ...where(), ...scopeOf(qid) };
      return afterTyping(act("/api/pick", body, { key: "pick:" + qid, patch: (s, pid) => patchPick(s, pid, qid, body) }));
    },
    idea: (text, extra) => afterTyping(act("/api/propose", { text, ...withAtt(extra) })),
    vote: (qid, target, on) => {
      if ((Core.state.suggestions[qid] || []).some(s => s.id === target)) {
        return act("/api/vote", { qid, suggestion: target, on }, { key: "svote:" + qid, patch: (s, pid) => {
          const list = s.suggestions?.[qid] || [];
          for (const x of list) if (on || x.id === target) x.votes = without(x.votes, pid);
          const x = on && list.find(y => y.id === target);
          if (x) x.votes = [...without(x.votes, pid), pid];
        } });
      }
      const card = refOf(qid, target);
      const multi = qOf(Core.state.questions, qid)?.format === "multi";
      return act("/api/vote", { qid, card, on }, { key: multi ? `vote:${qid}:${card}` : "vote:" + qid, patch: (s, pid) => patchVote(s, pid, qid, card, on) });
    },
    react: (qid, target, reaction, on = true) => {
      const card = refOf(qid, target);
      return act("/api/react", { qid, card, reaction, on }, { key: `react:${qid}:${card}:${reaction}`, patch: s => {
        s.me.reactions ||= {};
        s.me.reactions[qid] ||= {};
        const mine = s.me.reactions[qid];
        const was = mine[card] || [];
        const c = cardsOf(s, qid).find(x => x.ref === card);
        const now = Core.REACTIONS.map(([r]) => r).filter(r => (r === reaction ? on : was.includes(r) && !(on && r === OPPOSITE[reaction])));
        if (c) {
          c.reactions ||= {};
          for (const [r] of Core.REACTIONS) c.reactions[r] = Math.max(0, (c.reactions[r] || 0) - was.includes(r) + now.includes(r));
        }
        if (now.length) mine[card] = now; else delete mine[card];
      } });
    },
    REACTIONS: [["thumbs", "👍", "Agree"], ["down", "👎", "Disagree"], ["heart", "❤\ufe0f", "Love it"], ["idea", "💡", "Sparks an idea"]],
    myReactions: (qid, ref) => Core.state.myReactions?.[qid]?.[ref] || [],
    disagree: (qid, target, reason, on = true) => {
      const card = refOf(qid, target);
      return act("/api/disagree", { qid, card, on, ...(on ? { reason } : {}) }, { key: `disagree:${qid}:${card}`, patch: (s, pid) => {
        s.disagreements ||= {};
        const kept = (s.disagreements[qid] || []).filter(d => !(d.pid === pid && d.card === card));
        if (on) kept.push({ pid, card, reason, at: s.serverTime });
        s.disagreements[qid] = kept;
      } });
    },
    disagreementsOn: (qid, ref) => (Core.state.disagreements[qid] || []).filter(d => d.card === ref),
    pass: (qid, reason, on = true) => act("/api/pass", { qid, on, ...(on && reason ? { reason } : {}) }, { key: "pass:" + qid, patch: s => {
      s.me.passes ||= {};
      if (on) s.me.passes[qid] = { ...(reason ? { reason } : {}), ts: s.serverTime }; else delete s.me.passes[qid];
    } }),
    myPass: qid => Core.state.me?.passes?.[qid] || null,
    askedOf: qid => qOf(Core.state.questions, qid)?.for || [],
    tookPart: qid => {
      const me = Core.state.me;
      const pid = Core.me.cid;
      if (!me || !pid) return false;
      const answers = Core.answersFor(qid);
      const mine = Core.myRecord(qid);
      if ((mine && !mine.hidden) || answers.some(a => (a.votes || []).includes(pid))) return true;
      if (qid in (me.votes || {}) || qid in (me.backs || {}) || qid in (me.passes || {})) return true;
      if (Core.askedOf(qid).includes(pid)) return false;
      return Object.keys(me.reactions?.[qid] || {}).length > 0 || (Core.state.disagreements[qid] || []).some(d => d.cid === pid);
    },
    setFor: (qid, pids) => act("/api/question/for", { qid, for: pids }),
    goWith: (qid, target) => act("/api/go-with", { qid, card: refOf(qid, target) }),
    lock: (qid, target) => act("/api/lock", { qid, ...(target ? { card: refOf(qid, target) } : {}) }).catch(e => {
      if (e?.error === "tie") e.tied = (e.tied || []).map(cidOf);
      throw e;
    }),
    unlock: qid => act("/api/unlock", { qid }),
    suggest: (qid, text, note, extra) => act("/api/suggest", { qid, text, note: note || "", ...withAtt(extra) }),
    useSuggestion: (qid, id) => act("/api/suggestion/act", { qid, id, action: "use" }),
    dismissSuggestion: (qid, id) => act("/api/suggestion/act", { qid, id, action: "dismiss" }),
    lockEdit: (qid, text, from) => act("/api/lock/edit", { qid, text, ...(from ? { from } : {}) }),
    chat: (text, replyTo, extra) => {
      const before = new Set((withChat(snap)?.chat || []).map(m => m.id));
      const id = `sending-${++sends}`;
      const body = { text, ...(replyTo ? { replyTo } : {}), ...withAtt(extra) };
      return act("/api/chat", body, { key: "chat:" + id, patch: (s, pid) => {
        s.chat ||= [];
        const chat = s.chat;
        const text = body.text;
        if (chat.some(m => m.pid === pid && m.text === text && !before.has(m.id))) return;
        const to = replyTo && chat.find(m => m.id === replyTo);
        chat.push({ id, pid, text, at: s.serverTime, ...(to ? { replyTo: { id: to.id, pid: to.pid, excerpt: to.text } } : {}), ...withAtt(extra) });
      } }).then(r => { chatTypingUntil = 0; return r; });
    },
    readInbox: (keys, saw) => act("/api/inbox/read", { keys, ...(saw ? { saw } : {}) }, { key: "inbox:" + keys.join(","),
      patch: s => { for (const i of s.inbox || []) if (keys.includes(i.key) && (!saw || saw[i.key] === i.status)) i.unread = false; } }),
    readNotifications: ids => act("/api/notifications/read", ids === "all" ? { all: true } : { ids }),
    addReference: (qid, reference) => act("/api/question/reference", { qid, reference }),
    removeReference: (qid, index) => act("/api/question/reference", { qid, remove: index }),
    forward: id => act("/api/chat/propose", { id }, { ok: j => patchKept(id, m => { m.proposed = j.proposal; }) }),
    comment: (qid, text, extra) => act("/api/discussion", { qid, text, ...withAtt(extra) }),
    editComment: (qid, id, text) => act("/api/discussion/edit", { qid, id, text }),
    deleteComment: (qid, id) => act("/api/discussion/delete", { qid, id }, { key: "disc-del:" + id, patch: s => {
      if (s.discussions?.[qid]) s.discussions[qid] = s.discussions[qid].filter(c => c.id !== id);
    } }),
    hideComment: (qid, id, on) => act("/api/discussion/hide", { qid, id, on }),
    reactComment: (qid, id, emoji, on) => act("/api/discussion/react", { qid, id, emoji, on }, { key: `discreact:${id}:${emoji}`, patch: (s, pid) => {
      const c = (s.discussions?.[qid] || []).find(x => x.id === id);
      if (c) toggleEmoji(c, emoji, pid, on);
    } }),
    readDiscussion: (qid, at) => act("/api/discussion/read", { qid, at }, { key: "discread:" + qid, patch: s => {
      if (s.me) s.me.discussionSeen = { ...s.me.discussionSeen, [qid]: Math.max(at, s.me.discussionSeen?.[qid] || 0) };
    } }),
    chatReact: (id, emoji, on) => act("/api/chat/react", { id, emoji, on }, { key: `chatreact:${id}:${emoji}`, patch: (s, pid) => {
      const m = (s.chat || []).find(x => x.id === id);
      if (m) toggleEmoji(m, emoji, pid, on);
    }, ok: () => patchKept(id, m => toggleEmoji(m, emoji, Core.me.cid, on)) }),
    hideCard: (qid, target, on, reason) => act("/api/card/hide", { qid, card: refOf(qid, target), on, ...(reason ? { reason } : {}) }),
    editCard: (qid, target, text) => act("/api/card/edit", { qid, card: refOf(qid, target), text }),
    cardHistory: async (qid, target) => {
      const j = await getJson(`/api/card/history?${new URLSearchParams({ qid, card: refOf(qid, target) })}`);
      const nameOf = pid => (pid === "host" ? "Host" : Core.state.people[pid]?.name || "Someone");
      return { ...j, ...(j.text ? { text: Core.plain(j.text) } : {}), history: (j.history || []).map(v => ({ text: Core.plain(v.text), cid: v.by, name: nameOf(v.by), ts: v.at })) };
    },
    health: () => getJson("/api/owner/health"),
    report: (text, ctx, images) => act("/api/report", { text, ctx, ...(images?.length ? { images } : {}) }),
    reportAct: (id, action) => act("/api/report/act", { id, action }),
    addToReport: (id, text, image) => act("/api/report/add", { id, ...(text ? { text } : {}), ...(image ? { image } : {}) }),
    uploadImage: async id => (await getJson(`/api/upload/image?${new URLSearchParams({ id })}`)).image,
    reportImage: async (id, add, pic) => (await getJson(`/api/report/image?${new URLSearchParams({ id, ...(add ? { add } : {}), ...(pic ? { pic } : {}) })}`)).image,
    joinAct: (pid, action) => act("/api/join/act", { pid, action }),
    setIntro: intro => act("/api/session/intro", { intro }),
    setColor: color => act("/api/color", { color }),
    setAboutYou: (techComfort, note) => act("/api/about-you", { techComfort, ...(note ? { note } : {}) }),
    setLeader: (pid, on) => act("/api/person/role", { pid, role: on ? "leader" : "guest" }),
    setTrusted: (pid, on) => act("/api/person/trust", { pid, on }),
    saveSettings: patch => {
      const out = { ...patch };
      if ("showNames" in out) { out.names = out.showNames ? "full" : "initials"; delete out.showNames; }
      if ("hideClaude" in out) { out.claudeTake = out.hideClaude ? "answerFirst" : "always"; delete out.hideClaude; }
      if ("lightning" in out) { out.style = out.lightning ? "lightning" : "standard"; delete out.lightning; }
      return act("/api/session/settings", out);
    },
    setPurpose: (qid, purpose) => act("/api/question/purpose", { qid, purpose }),
    sendRound: () => act("/api/round/send", {}),
    request: (qid, kind, text, extra, { runner, audience } = {}) => act("/api/request", { ...(qid === Core.GENERAL ? { scope: qid } : { qid }), kind, text,
      ...(runner === "self" ? { runner } : {}), ...(audience === "me" ? { audience } : {}), ...withAtt(extra) }),
    shareResult: id => act("/api/result/share", { id }),
    myClaim: id => act("/api/mine/requests/claim", { id }),
    myResult: (id, body) => act("/api/mine/requests/result", { id, ...body }),
    myFail: (id, reason) => act("/api/mine/requests/fail", { id, reason }),
    newWatcherKey: () => act("/api/watcher", {}).then(j => j.token),
    revokeWatcher: () => act("/api/watcher/revoke", {}),
    later: (id, reason) => act("/api/proposal/act", { id, action: "later", reason }),
    requestAct: (id, action, text) => (action === "run" ? Core.runRequests([id])
      : act("/api/request/act", { id, action, ...(text == null ? {} : { text }) })),
    moveRequest: (id, to) => act("/api/request/act", { id, action: "move", ...(to === Core.GENERAL ? { scope: to } : { qid: to }) }),
    runRequests: ids => act("/api/request/act", { action: "run", ids }, { key: "run:" + ids.join(), patch: s => {
      for (const r of [...(s.requests || []), ...(s.myRequests || [])]) {
        if (ids.includes(r.id) && r.status.kind === "pending") r.status = { kind: "running", since: s.serverTime };
      }
    } }),
    proposal: (id, action) => act("/api/proposal/act", { id, action }),
    approveProposals: ids => act("/api/proposal/all", { ids }),
    setTitle: title => act("/api/session/title", { title }),
    merge: (from, to) => act("/api/person/merge", { from, to }),
    clearReview: qid => act("/api/review/clear", { qid }),
    keepDecision: qid => act("/api/decision/keep", { qid }),
    markReady: on => act("/api/round/ready", { on }),
    cancelRound: () => act("/api/round/cancel", {}),
    resetRound: () => act("/api/round/reset", {}),
    rename: name => act("/api/rename", { name }).then(j => { Core.me.name = j.name; put("name", j.name); emit(); return j; }),
    renamePerson: (pid, name) => act("/api/rename", { pid, name }),
    removePerson: (pid, on) => act("/api/person/remove", { pid, on }),
    newGuestLink: () => act("/api/link/guest", {}),
    newOwnerLink: () => act("/api/link/owner", {}).then(j => { location.hash = "owner=" + j.token; location.reload(); return j; }),
    pairDevice: () => act("/api/owner/pair", {}),
    revokeDevice: id => act("/api/owner/devices/revoke", { id }).then(j => { if (id === get("ownerDeviceId")) signedOut(); return j; }),
    ownerDevice: () => (ownerDevice ? get("ownerDeviceId") || "" : null),
    endSession: on => act("/api/session/end", { on }),
    setGoal: goal => act("/api/session/goal", { goal }),
    savePrefs: set => act("/api/prefs", { set }).then(j => ({ ...j, ts: j.at })),
    mergeRequest: to => act("/api/merge-request", { to }),
    mergeAct: (id, action) => act("/api/merge-request/act", { id, action }),
    claudeProposalAct: (id, action) => act("/api/claude-proposal/act", { id, action }),
    uploadOffer: body => act("/api/upload/offer", body),
    uploadAct: (id, action, draftOnly) => act("/api/upload/act", { id, action, ...(draftOnly ? { draftOnly: true } : {}) }),
    uploadChunk: (id, { index, total, bytes, sha, whole }) => spaced("/api/upload/chunk", async () => {
      const headers = { "Content-Type": "application/octet-stream", ...ident(), "X-Upload-Id": id, "X-Chunk-Index": String(index),
        "X-Chunk-Total": String(total), "X-Chunk-Sha256": sha, ...(whole ? { "X-File-Sha256": whole } : {}) };
      return answered(await fetch("/api/upload/chunk", { method: "POST", headers, body: bytes }));
    }).then(async j => { await poll(); return j; }),
    personalLink: () => (secret && !ownerToken ? `${shareBase()}/#me=${secret}` : ""),
    annotate: (qid, variant, anchor, text) => act("/api/annotate", { qid, variant, anchor, text }),
    pageLink: (path, params = {}) => {
      const h = new URLSearchParams(params);
      return path + (h.toString() ? "#" + h : "");
    },
    guestLink: () => `${shareBase()}/${Core.state.guestKey ? "#join=" + Core.state.guestKey : ""}`,
  };

  const BROWSERS = [[/SamsungBrowser\//, "samsung"], [/Edg\//, "edge"], [/(FBAN|FBAV|Instagram|Line\/|; wv\))/, "in-app"], [/Firefox\/|FxiOS\//, "firefox"], [/Chrome\/|CriOS\//, "chrome"], [/Safari\//, "safari"]];
  const deviceKind = () => (matchMedia("(pointer: coarse)").matches ? (Math.min(screen.width, screen.height) < 600 ? "phone" : "tablet") : "computer");
  const browserKind = () => BROWSERS.find(([re]) => re.test(navigator.userAgent))?.[1] || "other";
  const scopeOf = qid => (qOf(Core.state.questions, qid)?.answerScope === "device" ? { device: deviceKind() } : {});
  Core.inApp = () => {
    const ua = navigator.userAgent;
    const app = /Instagram/.test(ua) ? "Instagram" : /Messenger|FB_IAB\/MESSENGER|FB_IAB\/Orca-Android|FBAN\/MessengerForiOS/i.test(ua) ? "Messenger" : /FBAN|FBAV|FB_IAB/.test(ua) ? "Facebook" : "";
    return app ? { app, open: /iPhone|iPad|iPod/.test(ua) ? "Safari" : "Chrome" } : null;
  };
  function where() {
    const c = Core.context?.() || {};
    const view = ["focus", "compare", "tree", "host", "prototype"].includes(c.view) ? c.view : "focus";
    return { view, deviceInfo: { kind: deviceKind(), browser: browserKind(),
      screen: { w: Math.round(innerWidth), h: Math.round(innerHeight) } } };
  }

  const json = (body, headers) => ({ method: "POST", headers: { "Content-Type": "application/json", ...headers }, body: JSON.stringify(body) });
  const ident = () => (ownerToken ? { "X-Owner-Token": ownerToken } : secret ? { "X-Session-Secret": secret } : {});
  class Refusal extends Error {
    constructor(fields) { super(); Object.assign(this, fields); }
  }
  async function answered(r) {
    const j = await r.json().catch(() => ({}));
    if (!r.ok) throw new Refusal({ status: r.status, ...j });
    return j;
  }
  async function getJson(url) { return answered(await fetch(url, { headers: ident() })); }

  const SESSION_PAGE = /^\/(?:proto\/Q[1-9][0-9]{0,5})?$/;
  function followAsOwner(e) {
    if (!ownerToken || ownerDevice || e.defaultPrevented || e.button !== (e.type === "auxclick" ? 1 : 0)) return;
    const a = e.target.closest?.("a[href]");
    const u = a && new URL(a.href);
    if (!u || u.origin !== location.origin || !SESSION_PAGE.test(u.pathname) || (u.pathname === location.pathname && a.target !== "_blank" && e.type === "click" && !(e.ctrlKey || e.metaKey || e.shiftKey))) return;
    e.preventDefault();
    const h = new URLSearchParams(u.hash.slice(1));
    h.set("owner", ownerToken);
    const url = `${u.pathname}#${h}`;
    if (a.target === "_blank" || e.type === "auxclick" || e.ctrlKey || e.metaKey || e.shiftKey) window.open(url, "_blank", "noopener");
    else location.assign(url);
  }
  document.addEventListener("click", followAsOwner);
  document.addEventListener("auxclick", followAsOwner);

  function join(name = Core.me.name) {
    const req = json({ name: name || "", key: joinKey, device: deviceKind(), browser: browserKind() });
    joining ||= fetch("/api/join", req).then(answered).then(j => {
      secret = j.secret; Core.me.cid = j.pid;
      put("secret", secret); put("pid", j.pid);
      Core.renamedFrom = name && j.name && j.name !== name.trim() ? name.trim() : null;
      if (j.name) { Core.me.name = j.name; put("name", j.name); }
      Core.joinedAs = j.was || null;
      return j;
    }).finally(() => { joining = null; });
    return joining;
  }

  const SPACED = new Set(["/api/answer", "/api/pick", "/api/propose", "/api/chat", "/api/suggest", "/api/request", "/api/merge-request",
    "/api/annotate", "/api/rename", "/api/color", "/api/prefs", "/api/about-you", "/api/vote", "/api/react", "/api/disagree", "/api/pass",
    "/api/go-with", "/api/notifications/read", "/api/inbox/read", "/api/chat/react", "/api/mine/requests/claim", "/api/mine/requests/result", "/api/mine/requests/fail",
    "/api/upload/offer", "/api/upload/act", "/api/upload/chunk", "/api/discussion", "/api/discussion/edit", "/api/discussion/delete",
    "/api/discussion/hide", "/api/discussion/react", "/api/discussion/read", "/api/result/share"]);
  const GAP = 1050;
  const lanes = new Map();
  const wait = ms => new Promise(res => setTimeout(res, Math.max(0, ms)));
  function spaced(path, run) {
    if (!SPACED.has(path)) return run();
    const lane = lanes.get(path) || { tail: Promise.resolve(), done: Number.NEGATIVE_INFINITY };
    lanes.set(path, lane);
    const mine = lane.tail.then(() => wait(lane.done + GAP - Date.now())).then(run).finally(() => { lane.done = Date.now(); });
    lane.tail = mine.catch(() => {});
    return mine;
  }

  function send(path, body) {
    return spaced(path, async () => {
      if (!joined()) {
        if (merged) throw new Refusal({ status: 401, error: "merged-into-owner" });
        await join();
      }
      const go = () => fetch(path, json(body, ident()));
      let r;
      try {
        r = await go();
        if (r.status === 401 && !ownerToken) {
          if (await mergedIntoOwner(r)) return r;
          forget(); await join(); r = await go();
        }
        if (r.status === 429 && SPACED.has(path) && (await r.clone().json().catch(() => ({}))).error === "slow-down") { await wait(GAP); r = await go(); }
      } catch (e) {
        if (e instanceof TypeError) fault("api", e.message, { route: path, code: "network" });
        throw e;
      }
      if (!r.ok) r.clone().json().catch(() => ({})).then(j => {
        noteError("api", String(j.error || r.status), `HTTP ${r.status}: ${j.message || r.statusText}`);
        if (!r.headers.has("X-Shared-Build")) report("api", `HTTP ${r.status}`, { route: path, code: "no-answer" });
      });
      return r;
    });
  }
  function forget() { secret = ""; drop("secret"); drop("pid"); Core.me.cid = ""; }
  let redeeming = false;
  async function redeemPair(code) {
    if (!local) throw new Refusal({ error: "no-site-data" });
    redeeming = true;
    try {
      const j = await answered(await fetch("/api/owner/pair/redeem", json({ code, device: deviceKind(), browser: browserKind() })));
      put("ownerDevice", j.token); put("ownerDeviceId", j.id); drop("signedOut");
    } catch (x) { redeeming = false; throw x; }
    location.reload();
  }
  function signedOut() { if (redeeming) return; drop("ownerDevice"); drop("ownerDeviceId"); put("signedOut", "1"); location.reload(); }
  let merged = !ownerToken && get("merged") === "1";
  if (ownerToken) drop("merged");
  function markMerged() {
    forget(); merged = true; put("merged", "1");
    Core.state = { ...Core.state, youMerged: true };
    emit();
  }
  async function mergedIntoOwner(r) {
    const j = await r.clone().json().catch(() => ({}));
    if (j.error !== "merged-into-owner") return false;
    markMerged();
    return true;
  }

  const cut = (text, n) => Array.from(String(text)).slice(0, n).join("");
  const recentErrors = [];
  const LAT_EDGES = [100, 200, 300, 500, 750, 1000, 1500, 2000, 3000, 5000, 10000];
  const SUMMARY_MAX = 500;
  const tel = {
    seen: new Set(), lat: new Map(), rb: new Map(), gaps: [], layout: new Set(), use: new Map(), rage: new Map(), dead: new Map(),
    pv: hex(4),
    inp: "", lcp: "", sentInp: "", sentLcp: "", missing: "", sentMissing: false,
  };
  const joined = () => !!(ownerToken || secret);
  const ua = () => `${browserKind()} ${deviceKind()}`;
  const bump = (m, k, n = 1) => m.set(k, (m.get(k) || 0) + n);
  const fnv = text => { let h = 0x811c9dc5; for (const c of text) h = Math.imul(h ^ c.codePointAt(0), 0x01000193) >>> 0; return h.toString(16).padStart(8, "0"); };
  function post(body) {
    if (!joined()) return Promise.reject(new Error("not sent"));
    return fetch("/api/client-log", { ...json(body, ident()), keepalive: true })
      .then(r => { if (!r.ok) throw new Error(`HTTP ${r.status}`); });
  }
  function noteError(kind, code, message) {
    recentErrors.push(cut(`${kind}${code ? " " + code : ""}: ${message}`, 300));
    recentErrors.splice(0, recentErrors.length - 5);
  }
  function fault(kind, message, extra = {}) {
    noteError(kind, extra.code, message || kind);
    report(kind, message, extra);
  }
  function report(kind, message, extra = {}, key = "") {
    const body = { kind, message: cut(message || kind, 500), route: cut(location.pathname, 200), ua: ua(), ...extra };
    if (!joined()) return;
    const fp = fnv(key || [kind, body.message, body.source || "", kind === "api" ? body.route : ""].join("|"));
    if (tel.seen.has(fp)) return;
    tel.seen.add(fp);
    post({ ...body, fp }).catch(() => tel.seen.delete(fp));
  }
  function timed(route, ms) {
    const b = tel.lat.get(route) || Array(LAT_EDGES.length + 1).fill(0);
    const i = LAT_EDGES.findIndex(e => ms <= e);
    b[i < 0 ? LAT_EDGES.length : i]++;
    tel.lat.set(route, b);
  }
  function flush() {
    if (!joined()) return;
    const base = `pv=${tel.pv}${ownerToken ? " owner=1" : ""}`;
    const items = [];
    if (tel.missing && !tel.sentMissing) items.push([tel.missing, () => { tel.sentMissing = true; }]);
    if (tel.inp && tel.inp !== tel.sentInp) { const v = tel.inp; items.push([`inp=${v}`, () => { tel.sentInp = v; }]); }
    if (tel.lcp && tel.lcp !== tel.sentLcp) { const v = tel.lcp; items.push([`lcp=${v}`, () => { tel.sentLcp = v; }]); }
    if (tel.gaps.length) items.push([`gap=${tel.gaps.join(",")}`, () => { tel.gaps = []; }]);
    for (const [route, b] of tel.lat) { const n = b.findLastIndex(x => x > 0); items.push([`lat:${route}=${b.slice(0, n + 1).join(",")}`, () => tel.lat.delete(route)]); }
    for (const [route, n] of tel.rb) items.push([`rb:${route}=${n}`, () => tel.rb.delete(route)]);
    for (const k of ["use", "rage", "dead"]) for (const [c, n] of tel[k]) items.push([`${k}:${c}=${n}`, () => tel[k].delete(c)]);
    let message = base;
    for (const [t, sent] of items) {
      if (message.length + 1 + t.length <= SUMMARY_MAX) { message += " " + t; sent(); }
    }
    if (message !== base) post({ kind: "summary", message, ua: deviceKind() }).catch(() => {});
  }
  document.addEventListener("visibilitychange", () => { if (document.visibilityState === "hidden") flush(); });
  addEventListener("pagehide", flush);

  function componentOf(node) {
    for (let el = node?.nodeType === 1 ? node : node?.parentElement; el && el !== document.body; el = el.parentElement) {
      const c = [...el.classList].find(x => /^(?:vf|core)-[\w-]+$/.test(x));
      if (c) return c;
    }
    return node ? String(node.nodeName || "node").toLowerCase() : "none";
  }
  const TAPPABLE = "button, a[href], [role=button], summary, input[type=button], input[type=submit]";
  const STYLE = /^(?:vf|core)-(?:btn|tbtn|lbtn|icon-btn|toggle|chip)(?:-[a-z-]+)?$/;
  const RAGE_TAPS = 3;
  const RAGE_MS = 1000;
  const DEAD_MS = 1000;
  function tapName(el) {
    for (; el && el !== document.body; el = el.parentElement) {
      const c = [...el.classList].find(x => /^(?:vf|core)-[a-z-]+$/.test(x) && !STYLE.test(x));
      if (c) return c;
    }
    return null;
  }
  const rages = new Map();
  const waiting = new Set();
  let quiet = false;
  const changed = () => { waiting.clear(); seer.disconnect(); };
  const seer = new MutationObserver(() => quiet || changed());
  function unprompted(fn) {
    if (waiting.size && seer.takeRecords().length) changed();
    requestAnimationFrame(() => { quiet = true; });
    try { fn(); } finally { seer.takeRecords(); requestAnimationFrame(() => { quiet = false; }); }
  }
  addEventListener("scroll", () => waiting.size && changed(), { capture: true, passive: true });
  document.addEventListener("click", e => {
    const el = e.isTrusted && e.target?.closest?.(TAPPABLE);
    const name = el && tapName(el);
    if (!name) return;
    bump(tel.use, name);
    const key = `${name}#${[...document.getElementsByClassName(name)].indexOf(el.closest(`.${name}`))}`;
    const now = performance.now();
    const r = rages.get(key);
    if (r && now - r.at <= RAGE_MS) { if (++r.n === RAGE_TAPS) bump(tel.rage, name); } else rages.set(key, { at: now, n: 1 });
    if (el.matches("a[target], a[download]")) return;
    const tap = { name };
    if (!waiting.size) seer.observe(document.documentElement, { subtree: true, childList: true, attributes: true, characterData: true });
    waiting.add(tap);
    setTimeout(() => {
      if (waiting.delete(tap)) bump(tel.dead, name);
      if (!waiting.size) seer.disconnect();
    }, DEAD_MS);
  }, true);

  function loadVitals() {
    const s = document.createElement("script");
    s.src = "/web-vitals.attribution.iife.js";
    s.onload = () => {
      const wv = window.webVitals;
      if (!wv?.onINP) { tel.missing = "vitals=missing"; return; }
      const inp = window.PerformanceEventTiming && "interactionId" in PerformanceEventTiming.prototype;
      const lcp = window.PerformanceObserver?.supportedEntryTypes?.includes("largest-contentful-paint");
      tel.missing = [!inp && "inp=missing", !lcp && "lcp=missing"].filter(Boolean).join(" ");
      const named = new Set();
      const target = el => { const c = componentOf(el); named.add(c); return c; };
      const only = t => named.has(t) ? t : "-";
      const opts = { generateTarget: target };
      wv.onINP(m => { tel.inp = `${Math.round(m.value)}:${m.attribution?.interactionType || "-"}:${only(m.attribution?.interactionTarget)}`; }, opts);
      wv.onLCP(m => { tel.lcp = `${Math.round(m.value)}:${only(m.attribution?.target)}`; }, opts);
    };
    s.onerror = () => { tel.missing = "vitals=missing"; s.remove(); };
    document.head.append(s);
  }

  const FIELD = "input:not([type=checkbox]):not([type=radio]):not([type=button]):not([type=submit]), textarea, select, [contenteditable=true]";
  function layoutNow() {
    const out = new Map();
    const vv = window.visualViewport;
    const bandTop = vv ? vv.offsetTop : 0;
    const bandBottom = bandTop + (vv ? vv.height : innerHeight);
    const kb = getComputedStyle(document.documentElement).getPropertyValue("--kb").trim() || "0px";
    const app = document.getElementById("app");
    for (const c of app ? [app, ...app.querySelectorAll("*")] : []) {
      if (c.closest("pre, table, textarea") || c.scrollWidth <= c.clientWidth + 1) continue;
      const cs = getComputedStyle(c);
      if (c !== app && !(/auto|scroll/.test(cs.overflowY) && /hidden|clip|auto/.test(cs.overflowX))) continue;
      const right = c.getBoundingClientRect().right;
      let widest = null;
      let max = right + 1;
      for (const d of c.querySelectorAll("*")) { const r = d.getBoundingClientRect().right; if (r > max) { max = r; widest = d; } }
      const at = componentOf(c);
      const el = widest ? componentOf(widest) : "-";
      out.set(`overflow|${at}|${el}`, `anomaly=overflow at=${at} el=${el} w=${c.clientWidth} sw=${c.scrollWidth} vw=${innerWidth}`);
    }
    const f = document.activeElement;
    if (f?.matches?.(FIELD)) {
      const r = f.getBoundingClientRect();
      if (r.height && (r.top >= bandBottom - 4 || r.bottom <= bandTop + 4)) {
        const at = componentOf(f);
        out.set(`field-hidden|${at}`, `anomaly=field-hidden at=${at} top=${Math.round(r.top)} bottom=${Math.round(r.bottom)} vvTop=${Math.round(bandTop)} vvH=${Math.round(bandBottom - bandTop)} kb=${kb}`);
      }
    }
    const h = app?.querySelector("header");
    if (h?.offsetParent) {
      const r = h.getBoundingClientRect();
      if (r.top < bandTop - 2 || r.bottom <= bandTop) out.set(`header-off|${componentOf(h)}`, `anomaly=header-off at=${componentOf(h)} top=${Math.round(r.top)} bottom=${Math.round(r.bottom)} vvTop=${Math.round(bandTop)} kb=${kb}`);
    }
    return out;
  }
  let layoutTimer = 0;
  let layoutAt = Number.NEGATIVE_INFINITY;
  function checkLayout() {
    layoutTimer = 0;
    if (document.getAnimations().some(a => a.playState === "running" && a.effect?.getTiming().iterations !== Number.POSITIVE_INFINITY)) return layoutSoon();
    layoutAt = performance.now();
    if (!joined()) return;
    const now = layoutNow();
    for (const [key, message] of now) if (!tel.layout.has(key)) report("layout", message, {}, key);
    tel.layout = new Set(now.keys());
  }
  function layoutSoon() {
    if (!layoutTimer) layoutTimer = setTimeout(checkLayout, Math.max(800, layoutAt + 2000 - performance.now()));
  }
  for (const ev of ["resize", "orientationchange", "core-viewport"]) addEventListener(ev, layoutSoon);
  document.addEventListener("focusin", layoutSoon);
  document.addEventListener("click", layoutSoon, true);

  Core.reportContext = () => {
    const c = Core.context?.() || {};
    const w = where();
    const v = window.visualViewport;
    const n = x => Math.round(x * 100) / 100;
    return { view: w.view, ...(c.tab ? { tab: c.tab } : {}), ...(c.qid ? { qid: c.qid } : {}), ...(c.round == null ? {} : { round: c.round }),
      device: w.deviceInfo.kind, browser: w.deviceInfo.browser, viewport: w.deviceInfo.screen,
      ...(v ? { visualViewport: { w: n(v.width), h: n(v.height), scale: n(v.scale) } } : {}), ...(build ? { build } : {}), errors: [...recentErrors] };
  };
  Core.reportLayout = fields => post({ kind: "layout", message: cut(Object.entries(fields).map(([k, v]) => `${k}=${String(v).replace(/\s+/g, "")}`).join(" "), 500),
    route: cut(location.pathname, 200), ua: ua() }).catch(() => {});
  addEventListener("error", e => fault("error", e.message, e.filename ? { source: cut(`${new URL(e.filename, location.href).pathname}:${e.lineno}`, 200) } : {}));
  addEventListener("unhandledrejection", e => { const r = e.reason;
    fault("rejection", r?.error ? `${r.error} ${r.status ?? ""}`.trim() : r?.message || String(r)); });

  const REC_LINE = "This page records errors, slow or failed actions, layout problems and how often its controls are tapped on this device, so the host can fix them. It never records what you type.";
  const RECORDED = ["Script errors on this page, and actions that never reached the host", "How long each action takes to get an answer, and how often one is undone",
    "How long the page takes to catch up when you come back to it", "Layout problems: something too wide for the screen, a field the keyboard covers, the header pushed off screen",
    "How fast the page answers a tap and shows its main content", "Your device type and browser family, such as phone and Safari",
    "How often each control is tapped, tapped three times in a second, or tapped with nothing changing, by the control's name only, added up for everyone every 10 minutes, or, when you are the only guest, for your session once it ends, which the host can tell is yours"];
  const NEVER = ["What you type: your answers, chat and requests", "Your name, or this page's address", "Any text shown on the page"];
  const REC_IDS = "Errors are filed under your session id, so the host can match them to what happened; timings and counts carry no id, though when you are the only guest the host can tell your session's counts are yours. It all stays on the host's computer.";
  function openModal(dlg, focusOn) {
    dlg.addEventListener("close", () => dlg.remove());
    document.body.append(dlg);
    dlg.showModal();
    focusOn.focus();
  }
  function openRecords() {
    const dlg = Core.el("dialog", "core-records");
    const h = Core.el("h2", null, "What this page records");
    h.id = "core-records-h"; dlg.setAttribute("aria-labelledby", h.id);
    const list = (title, items) => { const ul = Core.el("ul"); for (const t of items) ul.append(Core.el("li", null, t)); return [Core.el("h3", null, title), ul]; };
    const close = Core.el("button", null, "Close"); close.type = "button";
    close.onclick = () => dlg.close();
    dlg.append(h, ...list("Recorded", RECORDED), ...list("Never recorded", NEVER), Core.el("p", "core-note", REC_IDS), close);
    openModal(dlg, close);
    return dlg;
  }
  function notice(cls = "core-rec") {
    const box = Core.el("div", cls);
    const p = Core.el("p", "core-rec-line", REC_LINE + " ");
    const a = Core.el("a", "core-rec-link", "What this page records");
    a.href = "#records";
    a.addEventListener("click", e => { e.preventDefault(); openRecords(); });
    p.append(a);
    box.append(p);
    return box;
  }
  Core.telemetry = { notice, openRecords };
  loadVitals();

  const pending = new Map();
  let polls = 0;
  function withPending(s) {
    if (!pending.size || !s?.me) return s;
    const out = structuredClone(s);
    for (const p of pending.values()) { try { p.patch(out, out.me.pid); } catch (e) { reportError(e); } }
    return out;
  }
  const view = () => toView(withPending(withChat(snap)), held.files);
  const repaint = () => { if (snap) { Core.state = view(); emit(); } };
  const MENTION_ROUTES = new Set(["/api/answer", "/api/pick", "/api/card/edit", "/api/suggest", "/api/lock/edit", "/api/propose", "/api/chat", "/api/annotate", "/api/request", "/api/request/act",
    "/api/discussion", "/api/discussion/edit"]);
  function act(path, body, opt) {
    if (MENTION_ROUTES.has(path)) for (const k of ["text", "comment", "other", "note"]) if (typeof body[k] === "string") body[k] = Core.tokenize(body[k]);
    const entry = opt?.patch && { patch: opt.patch, after: null };
    const t0 = performance.now();
    const mine = () => !!entry && pending.get(opt.key) === entry;
    const drop = () => { if (mine()) { pending.delete(opt.key); repaint(); bump(tel.rb, path); } };
    if (entry) { pending.delete(opt.key); pending.set(opt.key, entry); repaint(); }
    return send(path, body).then(async r => {
      if (r.headers.has("X-Shared-Build")) timed(path, performance.now() - t0);
      const j = await answered(r).catch(e => { drop(); throw e; });
      if (mine()) entry.after = polls;
      opt?.ok?.(j);
      await poll();
      return j;
    }, e => { drop(); throw e; });
  }
  function cardsOf(s, qid) {
    s.cards ||= {};
    s.cards[qid] ||= [];
    return s.cards[qid];
  }
  const without = (list, x) => (list || []).filter(v => v !== x);
  function toggleEmoji(m, emoji, pid, on) {
    m.reactions ||= {};
    const r = m.reactions;
    const pids = without(r[emoji], pid);
    if (on) pids.push(pid);
    if (pids.length) r[emoji] = pids; else delete r[emoji];
    if (!Object.keys(r).length) delete m.reactions;
  }
  const fmtOf = (s, qid) => qOf(s.questions || [], qid)?.format || {};
  function patchVote(s, pid, qid, ref, on) {
    const cards = cardsOf(s, qid);
    const multi = fmtOf(s, qid).kind === "multi";
    if (on && !multi) for (const c of cards) c.votes = without(c.votes, pid);
    const c = cards.find(x => x.ref === ref);
    if (c) c.votes = on ? [...without(c.votes, pid), pid] : without(c.votes, pid);
    if (on && fmtOf(s, qid).kind === "choice") {
      s.cards[qid] = cards.filter(x => !(x.kind === "person" && x.pid === pid && (x.pick === OTHER || !(x.text || x.attachments))));
      for (const x of s.cards[qid]) if (x.kind === "person" && x.pid === pid) delete x.pick;
    }
  }
  function patchPick(s, pid, qid, body) {
    const kind = fmtOf(s, qid).kind;
    const cards = cardsOf(s, qid);
    const device = body.device;
    const ids = (fmtOf(s, qid).options || []).map(o => o.id).filter(id => id !== OTHER);
    const fields = "option" in body ? (body.option ? { pick: body.option } : {})
      : "options" in body ? (body.options.length ? { picks: [...ids, OTHER].filter(id => body.options.includes(id)) } : {})
      : "value" in body ? (body.value == null ? {} : { value: body.value })
      : body.order?.length ? { order: body.order } : {};
    const i = cards.findIndex(c => c.kind === "person" && c.pid === pid && (c.device || "") === (device || ""));
    const mine = cards[i];
    const chose = isOther(fields);
    if ("option" in body) {
      for (const c of cards) if (kind !== "text" || c.kind === "option") c.votes = without(c.votes, pid);
      const o = fields.pick && !chose && cards.find(c => c.ref === "o:" + fields.pick);
      if (o) o.votes = [...without(o.votes, pid), pid];
    }
    const text = body.other ?? body.comment ?? "";
    if (!Object.keys(fields).length && !text) { if (mine) cards.splice(i, 1); return; }
    const card = { kind: "person", pid, ...(device ? { device } : {}), ref: `p:${pid}${device ? ":" + device : ""}`, text, at: mine?.at ?? s.serverTime,
      cites: mine?.cites || [], votes: mine && (chose || !isOther(mine)) ? mine.votes || [] : [], reactions: mine?.reactions || {},
      ...(body.attachments ? { attachments: body.attachments } : mine?.attachments ? { attachments: mine.attachments } : {}), ...fields };
    if (mine) cards[i] = card; else cards.push(card);
  }
  let sends = 0;

  const emit = () => { for (const fn of listeners) { try { fn(Core.state, Core); } catch (e) { reportError(e); } } };

  function reload(why) {
    for (const fn of reloadHooks) { try { fn(why); } catch (e) { reportError(e); } }
    location.reload();
  }

  const held = { chat: new Map(), linked: new Set(), key: "", touched: 0, files: {} };
  const seqOf = id => Number(String(id).replace(/\D+/g, "")) || 0;
  function keepChat(run, before, below) {
    run.forEach((m, i) => { held.chat.set(m.id, m); if (i || !before) held.linked.add(m.id); });
    if (below) held.linked.add(below);
  }
  async function chatPage(query) {
    const j = await getJson(`/api/chat?${new URLSearchParams(query)}`);
    Object.assign(held.files, j.files || {});
    return j;
  }
  function pruneFiles() {
    const carried = new Set([...held.chat.values()].flatMap(m => m.attachments || []));
    for (const id of Object.keys(held.files)) if (!carried.has(id)) delete held.files[id];
  }
  function keepWindow(s) {
    const key = `${s.settings?.names}|${s.me.role}`;
    if (key !== held.key) { held.chat.clear(); held.linked.clear(); held.files = {}; held.key = key; }
    const win = s.chat || [];
    const skipped = !!s.chatBefore && win.length > 0 && held.chat.size > 0 && !held.chat.has(win[0].id);
    const touched = (s.chatTouched || 0) !== held.touched && held.chat.size > win.length;
    held.touched = s.chatTouched || 0;
    keepChat(win, s.chatBefore);
    if (skipped) fillChat(win[0].id).catch(() => {});
    else if (touched && win.length) refreshChat(win[0].id).catch(() => {});
  }
  async function refreshChat(id) {
    const oldest = Math.min(...[...held.chat.keys()].map(seqOf));
    for (let n = 0; n < 20 && id; n++) {
      const j = await chatPage({ before: id, limit: 100 });
      for (const m of j.chat) if (held.chat.has(m.id)) held.chat.set(m.id, m);
      id = j.chat.length && seqOf(j.chat[0].id) > oldest ? j.before : "";
    }
    pruneFiles();
    repaint();
  }
  async function fillChat(id) {
    for (let n = 0; n < 20 && id; n++) {
      const j = await chatPage({ before: id, limit: 100 });
      const joined = j.chat.some(m => held.chat.has(m.id));
      keepChat(j.chat, j.before, id);
      id = joined ? "" : j.before;
    }
    repaint();
  }
  function withChat(s) {
    if (!s?.me || !held.chat.size) return s;
    const live = new Set((s.people || []).map(p => p.pid));
    const win = new Map((s.chat || []).map(m => [m.id, m]));
    const all = [...[...held.chat.values()].filter(m => !win.has(m.id) && live.has(m.pid)), ...win.values()];
    all.sort((a, b) => a.at - b.at || seqOf(a.id) - seqOf(b.id));
    return { ...s, chat: all.map(m => (held.chat.has(m.id) && !held.linked.has(m.id) ? { ...m, gapAbove: true } : m)) };
  }
  Core.chatEarlier = async id => {
    const j = await chatPage({ before: id });
    keepChat(j.chat, j.before, id);
    repaint();
    return j.chat.length;
  };
  Core.chatAround = async id => {
    if (!held.chat.has(id)) {
      const j = await chatPage({ around: id }).catch(e => { if (e?.status === 404) return { chat: [] }; throw e; });
      keepChat(j.chat, j.before);
      repaint();
    }
    return held.chat.has(id);
  };
  function patchKept(id, fn) {
    const m = held.chat.get(id);
    if (m && !(snap?.chat || []).some(x => x.id === id)) { const c = structuredClone(m); fn(c); held.chat.set(id, c); }
  }

  let polling = null;
  let pollNext = null;
  let nextTimed = true;
  let waitPolled = 0;
  function poll(timed = false) {
    if (Core.state.youWaiting && !polling) { if (Date.now() - waitPolled < 5000) return Promise.resolve(); waitPolled = Date.now(); }
    if (!polling) {
      polling = pollOnce(timed).finally(() => { polling = null; });
      return polling;
    }
    nextTimed &&= timed;
    pollNext ||= polling.then(() => { const t = nextTimed; pollNext = null; nextTimed = true; return poll(t); });
    return pollNext;
  }
  function settle(seq) {
    const n = pending.size;
    for (const [k, e] of pending) if (e.after != null && seq > e.after) pending.delete(k);
    return pending.size !== n;
  }
  function good() {
    lastOk = Date.now();
    if (shownAt != null) { tel.gaps.push(Math.round(performance.now() - shownAt)); tel.gaps.splice(0, tel.gaps.length - 20); shownAt = null; }
  }
  let moving = false;
  let holdsUnsent = () => false;
  Core.movedTo = "";
  Core.keepUnsent = fn => { holdsUnsent = fn; };
  Core.moveNow = () => moveTo(Core.movedTo, true);
  function moveTo(url, now) {
    let to;
    try { to = new URL(url); } catch { return; }
    if (moving || ownerToken || to.protocol !== "https:" || to.origin === location.origin) return;
    if (!now && holdsUnsent()) { Core.movedTo = to.origin; return; }
    moving = true;
    location.replace(`${to.origin}/${secret ? "#me=" + secret : joinKey ? "#join=" + joinKey : ""}`);
  }
  async function pollOnce(timed) {
    const seq = ++polls;
    try {
      const headers = { ...ident(), ...(etag ? { "If-None-Match": etag } : {}) };
      const r = await fetch(`/api/state?since=${rev}`, { headers });
      if (r.status === 304) { good(); if (settle(seq) && snap) Core.state = view(); return; }
      const s = await r.json().catch(() => ({}));
      if (r.ok && s.moved) { good(); moveTo(s.moved); return; }
      if (r.status === 403 && s.error === "removed") { Core.state = { ...Core.state, youRemoved: true, youWaiting: false }; good(); return; }
      if (r.status === 403 && s.error === "waiting") { Core.state = { ...structuredClone(DEFAULTS), title: s.title ?? Core.state.title, intro: s.intro || "", youWaiting: true }; good(); return; }
      if (r.status === 401 && !ownerToken && s.error === "merged-into-owner") { etag = ""; markMerged(); return; }
      if (r.status === 401 && !ownerToken) { forget(); etag = ""; askName(errorText(s)); return; }
      if (r.status === 401 && ownerDevice) return signedOut();
      if (!r.ok) return;
      if (s.build) { if (build && s.build !== build) return reload("build"); build = s.build; }
      etag = r.headers.get("ETag") || "";
      good();
      if (s.presenceOnly) {
        if (!snap) { etag = ""; return; }
        snap = { ...snap, serverTime: s.serverTime, presence: s.presence, lastSeen: s.lastSeen };
        settle(seq);
        Core.state = view();
        return;
      }
      if (!s.me) {
        Core.state = { ...structuredClone(DEFAULTS), title: s.title || "", ended: !!s.ended, joinNeedsKey: !!s.joinNeedsKey, youMerged: merged };
        return;
      }
      snap = s; rev = s.rev;
      layoutSoon();
      if (merged) { merged = false; drop("merged"); }
      keepWindow(s);
      settle(seq);
      Core.state = view();
      Core.me.cid = s.me.pid; Core.me.name = s.me.name;
      takeRole(s.me);
      if (!ownerToken) { put("pid", s.me.pid); put("name", s.me.name); }
    } catch {} finally {
      Core.live = Date.now() - lastOk < 5000;
      if (timed) unprompted(emit); else emit();
    }
  }
  Core.snapshot = () => snap;
  function takeRole({ role, trusted }) { Core.me.isOwner = role === "owner"; Core.me.isLeader = role === "leader"; Core.me.isTrusted = !!trusted; }

  const TAB = (() => {
    const fresh = hex(12);
    try { const t = sessionStorage.getItem("tab"); if (/^[0-9a-f]{24}$/.test(t || "")) return t; sessionStorage.setItem("tab", fresh); } catch {}
    return fresh;
  })();
  const HB = { busy: false, timer: 0, wanted: false, done: Number.NEGATIVE_INFINITY, changeDone: Number.NEGATIVE_INFINITY, visible: null, away: null };
  let away = false;
  let lastInputAt = Date.now();
  const visibleNow = () => document.visibilityState !== "hidden";
  let focusAt = visibleNow() ? Date.now() : null;
  function beat() { HB.wanted = true; pumpBeat(); }
  function pumpBeat() {
    if (HB.busy || !HB.wanted || !joined() || Core.state.youWaiting) return;
    const visible = visibleNow();
    const change = HB.visible !== null && (visible !== HB.visible || away !== HB.away);
    if (HB.timer && !change) return;
    clearTimeout(HB.timer); HB.timer = 0;
    const due = (change ? HB.changeDone : HB.done) + GAP - Date.now();
    if (due > 0) { HB.timer = setTimeout(() => { HB.timer = 0; pumpBeat(); }, due); return; }
    HB.wanted = false; HB.busy = true;
    const body = { q: focusQ, typing: Date.now() < typingUntil, chatTyping: Date.now() < chatTypingUntil,
      visible, lastInput: Math.max(0, Math.round((Date.now() - lastInputAt) / 1000)), away, tab: TAB };
    if (focusAt !== null) { body.lastFocus = Math.max(0, (Date.now() - focusAt) / 1000); body.focusId = focusAt; }
    send("/api/heartbeat", body).then(r => {
      if (r.ok) { HB.visible = visible; HB.away = away; }
      return r.ok ? r.json() : null;
    }).then(r => {
      if (!r) return;
      if (r.pid && r.pid !== Core.me.cid) { Core.me.cid = r.pid; emit(); }
      if (r.name && r.name !== Core.me.name) { Core.me.name = r.name; if (!ownerToken) put("name", r.name); emit(); }
      takeRole(r);
    }).catch(() => {}).finally(() => {
      HB.busy = false; HB.done = Date.now(); if (change) HB.changeDone = HB.done;
      pumpBeat();
    });
  }
  Core.setAway = on => { away = !!on; emit(); beat(); };
  Core.isAway = () => away;
  const input = () => {
    lastInputAt = Date.now();
    if (away) { away = false; emit(); beat(); }
  };
  for (const ev of ["keydown", "pointerdown", "touchstart"]) window.addEventListener(ev, input, { capture: true, passive: true });
  const focused = () => { if (visibleNow()) focusAt = Date.now(); beat(); };
  document.addEventListener("visibilitychange", focused);
  window.addEventListener("focus", focused);
  let hidden = !visibleNow();
  const catchUp = e => {
    if (!visibleNow()) { hidden = true; return; }
    if (hidden || e?.persisted) { shownAt ??= performance.now(); hidden = false; }
    void poll();
  };
  document.addEventListener("visibilitychange", catchUp);
  window.addEventListener("pageshow", catchUp);
  document.addEventListener("resume", catchUp); // Page Lifecycle resume event: https://developer.chrome.com/docs/web-platform/page-lifecycle-api
  window.addEventListener("focus", catchUp);

  function askSwitch(other) {
    const dlg = Core.el("dialog", "core-switch");
    const h = Core.el("h2", null, "This link signs you in as someone else on this device. Switch?");
    h.id = "core-switch-h"; dlg.setAttribute("aria-labelledby", h.id); dlg.setAttribute("role", "alertdialog");
    const row = Core.el("div", "core-row");
    const keep = Core.el("button", null, "Keep");
    const change = Core.el("button", "core-btn-quiet", "Switch");
    keep.type = change.type = "button";
    keep.onclick = () => dlg.close();
    change.onclick = () => { put("secret", other); drop("pid"); drop("name"); Core.switching = true; location.reload(); };
    row.append(change, keep);
    dlg.append(h, row);
    openModal(dlg, keep);
  }

  function askName(notice = "", codeErr = null) {
    if (document.querySelector("dialog.core-name")) return;
    const dlg = Core.el("dialog", "core-name");
    dlg.setAttribute("aria-labelledby", "core-name-h");
    const form = Core.el("form");
    const h = Core.el("h2", null, "Join the session"); h.id = "core-name-h";
    const sub = Core.el("p", "core-sub"); sub.id = "core-name-sub";
    const paintSub = () => { sub.textContent = Core.state.title ? `You are invited to answer a few questions: ${Core.state.title}` : ""; };
    paintSub();
    const unsub = Core.subscribe(paintSub);
    const label = Core.el("label", null, "What should everyone call you?"); label.htmlFor = "core-n";
    const input = Core.el("input"); Object.assign(input, { id: "core-n", name: "n", required: true, maxLength: 40, autocomplete: "nickname" });
    input.setAttribute("aria-describedby", "core-n-err");
    const err = Core.el("p", "core-err", notice); err.id = "core-n-err"; err.setAttribute("role", "alert");
    const go = Core.el("button", null, "Join");
    const host = Core.el("a", "core-host-code", "Are you the host? Sign in with a code"); host.href = "#";
    host.onclick = e => { e.preventDefault(); askCode(""); };
    form.append(h, sub, label, input, err, go, host); dlg.append(form);
    document.body.append(dlg);
    if (Core.state.joinNeedsKey && !joinKey) err.textContent = "This session needs the host's newest invite link. Ask them for it.";
    dlg.addEventListener("cancel", e => e.preventDefault());
    dlg.addEventListener("keydown", e => {
      if (e.key !== "Tab") return;
      const f = [...dlg.querySelectorAll("input, button, a[href]")].filter(x => !x.disabled);
      const i = f.indexOf(document.activeElement);
      if (!f.length) return;
      e.preventDefault();
      f[(i + (e.shiftKey ? -1 : 1) + f.length) % f.length].focus();
    });
    const done = () => { unsub(); dlg.close(); dlg.remove(); beat(); void poll(); };
    function askCode(msg) {
      const f = Core.el("form");
      const h2 = Core.el("h2", null, "Sign in as the host"); h2.id = "core-name-h";
      const p = Core.el("p", "core-note", "On the device where you opened your owner link, open your menu and choose Sign in on another device. Type the code it shows.");
      const l = Core.el("label", null, "Code"); l.htmlFor = "core-code";
      const code = Core.el("input"); Object.assign(code, { id: "core-code", required: true, maxLength: 12, autocomplete: "one-time-code", autocapitalize: "characters", spellcheck: false });
      const e2 = Core.el("p", "core-err", msg); e2.id = "core-code-err"; e2.setAttribute("role", "alert"); code.setAttribute("aria-describedby", e2.id);
      const row = Core.el("div", "core-row");
      const back = Core.el("button", "core-btn-quiet", "Back");
      const ok = Core.el("button", null, "Sign in");
      back.type = "button"; back.onclick = () => { f.replaceWith(form); input.focus(); };
      row.append(back, ok); f.append(h2, p, l, code, e2, row);
      f.addEventListener("submit", ev => {
        ev.preventDefault();
        ok.disabled = true; ok.textContent = "Signing in…"; e2.textContent = "";
        redeemPair(code.value.trim()).catch(x => { e2.textContent = errorText(x); ok.disabled = false; ok.textContent = "Sign in"; code.focus(); });
      });
      form.replaceWith(f);
      code.focus();
    }
    function askWas(was) {
      form.replaceChildren();
      const h2 = Core.el("h2", null, `Were you here before as ${was.name}?`); h2.id = "core-name-h";
      const p = Core.el("p", "core-note", `Someone called ${was.name} joined earlier and is not here now. If that was you, the host can join the two, so your earlier answers stay yours. You continue as ${Core.me.name} until they do.`);
      const row = Core.el("div", "core-row");
      const no = Core.el("button", "core-btn-quiet", "No, I am new"); no.type = "button";
      const yes = Core.el("button", null, "Yes, that was me"); yes.type = "button";
      const e2 = Core.el("p", "core-err"); e2.setAttribute("role", "alert");
      row.append(no, yes); form.append(h2, p, e2, row);
      no.onclick = done;
      yes.onclick = () => {
        yes.disabled = no.disabled = true; yes.textContent = "Asking…";
        Core.mergeRequest(was.pid).then(() => { Core.mergeAsked = was; done(); })
          .catch(x => { e2.textContent = `Could not ask: ${errorText(x)}`; yes.disabled = no.disabled = false; yes.textContent = "Try again"; });
      };
      yes.focus();
    }
    form.addEventListener("submit", async e => {
      e.preventDefault();
      const name = input.value.trim().slice(0, 40);
      if (!name) { err.textContent = "Enter a name to join."; input.focus(); return; }
      go.disabled = true; go.textContent = "Joining…"; err.textContent = "";
      try {
        if (!secret) await join(name);
        put("name", Core.me.name);
        if (Core.joinedAs) return askWas(Core.joinedAs);
        done();
      } catch (x) {
        err.textContent = errorText(x);
        go.disabled = false; go.textContent = "Try again"; input.focus();
      }
    });
    dlg.showModal();
    if (codeErr != null) askCode(codeErr);
  }

  window.Core = Core;
  async function adoptIdentity() {
    HB.busy = true;
    try {
      for (let tries = 0; ; tries++) {
        const visible = visibleNow();
        const r = await fetch("/api/heartbeat", json({ visible, tab: TAB }, { "X-Session-Secret": secret })).catch(() => null);
        HB.done = Date.now();
        if (r?.status === 401 && await mergedIntoOwner(r)) throw new Refusal({ error: "merged-into-owner" });
        if (r?.status === 401 || r?.status === 403) throw new Refusal({ status: r.status });
        const j = r?.ok ? await r.json().catch(() => ({})) : {};
        if (j.pid) {
          HB.visible = visible; HB.away = false;
          Core.me.cid = j.pid; Core.me.name = j.name; put("pid", j.pid); put("name", j.name);
          if (adopt) Core.adopted = j.name;
          emit();
          return;
        }
        await wait(Math.min(GAP * 2 ** tries, 15000) + Math.random() * 500);
      }
    } finally { HB.busy = false; }
  }
  window.addEventListener("DOMContentLoaded", () => {
    const wasSignedOut = get("signedOut") === "1";
    drop("signedOut");
    if (pairCode && (!ownerToken || ownerDevice)) {
      redeemPair(pairCode).catch(x => { askName("", errorText(x)); if (secret) beat(); });
    } else if (!ownerToken && secret && (adopt || !Core.me.name || !Core.me.cid)) {
      adoptIdentity().then(beat).catch(e => {
        if (e?.status !== 401) return;
        forget(); drop("name"); Core.me.name = "";
        askName(adopt ? "That personal link no longer works. Join with your name; the host can merge you with your earlier self." : "");
      });
    } else if (!joined() && !merged) askName(wasSignedOut ? "This device was signed out as the host. Join as a guest, or sign in again with a new code." : "");
    else beat();
    if (switchTo) askSwitch(switchTo);
    void poll();
    setInterval(poll, 1500, true); setInterval(beat, 2000);
  });
})();
