window.SnapshotView = (() => {
  const { OTHER } = window.QuestionShape;
  const DEFAULTS = {
    questions: [],
    answers: {},
    ideas: [],
    presence: [],
    locks: {},
    disagreements: {},
    suggestions: {},
    chat: [],
    leaders: [],
    trusted: [],
    round: { current: 1, status: "open" },
    rounds: [],
    title: "",
    people: {},
    research: {},
    requestCounts: { open: 0, byQ: {} },
    requests: [],
    myRequests: [],
    ended: false,
    youRemoved: false,
    youWaiting: false,
    removed: [],
    joinRequests: [],
    cleared: [],
    guestKey: "",
    shareChanged: false,
    shareUrl: "",
    shareTunnel: "",
    goal: "",
    intro: "",
    repo: "",
    commit: "",
    annotations: [],
    lives: [],
    uploads: [],
    reports: [],
    myReports: [],
    passes: {},
    myUploads: [],
    files: {},
    questionPics: {},
    mergeRequests: [],
    claudeProposals: [],
    myMergeRequests: [],
    inbox: [],
    discussions: {},
    discussionSeen: {},
    me: null,
    joinNeedsKey: false,
    settings: {
      voting: true,
      signoff: false,
      chat: true,
      follow: true,
      showNames: true,
      digestNames: false,
      uploads: false,
      hideClaude: true,
      prototypeTiers: ["screenshot", "snapshot"],
    },
  };

  const attOf = (x) =>
    x.attachments ? { att: x.attachments.map((id) => ({ kind: "file", upload: id })) } : {};
  const optIn = (o) => (o === "yes" || o === "no" ? "opt-" + o : o);
  const optOut = (o) => (o === "opt-yes" || o === "opt-no" ? o.slice(4) : o);
  const CLAUDE_CID = { rec: "claude", a: "claude-a", b: "claude-b", c: "claude-c" };
  const CLAUDE_KEY = Object.fromEntries(Object.entries(CLAUDE_CID).map(([k, v]) => [v, k]));
  function cidOf(ref) {
    const [kind, id] = ref.split(":");
    return kind === "p" ? id : kind === "c" ? CLAUDE_CID[id] : optIn(id);
  }
  const qOf = (qs, id) => qs.find((q) => q.id === id);
  const isOther = (c) =>
    c.pick === OTHER || (c.picks || []).includes(OTHER) || (c.order || []).includes(OTHER);

  const TOKEN = /<@([A-Za-z0-9_-]{1,32})>/g;
  const initialsOf = (name) =>
    ((name || "").match(/[\p{L}\p{N}]+/gu) || ["?"])
      .map((w) => [...w][0])
      .join("")
      .slice(0, 2)
      .toUpperCase();
  const labelRe = (labels) =>
    labels.length
      ? new RegExp(
          `(^|[^\\p{L}\\p{N}])@(${labels.map(([l]) => l.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")).join("|")})(?![\\p{L}\\p{N}_])`,
          "giu",
        )
      : null;
  let MENTIONS = { live: [], all: [], label: () => "someone" };
  const plain = (t) =>
    typeof t === "string" ? t.replace(TOKEN, (_, p) => "@" + MENTIONS.label(p)) : t;
  const mentionLabel = (pid) => MENTIONS.label(pid);
  const mentionLabels = () => MENTIONS.all;
  const tokenize = (t) => {
    const re =
      typeof t === "string" && t.includes("@") ? labelRe(MENTIONS.live.filter(([, p]) => p)) : null;
    if (!re) return t;
    const by = new Map(MENTIONS.live.map(([l, p]) => [l.toLowerCase(), p]));
    return t
      .split(/(<@[A-Za-z0-9_-]{1,32}>)/)
      .map((part, i) =>
        i % 2
          ? part
          : part.replace(re, (m, pre, l) =>
              by.get(l.toLowerCase()) ? `${pre}<@${by.get(l.toLowerCase())}>` : m,
            ),
      )
      .join("");
  };

  const list = (items) => items || [];
  const entries = (map) => Object.entries(map || {});
  const when = (value, make) => (value ? make(value) : {});
  const given = (source, ...keys) =>
    Object.fromEntries(keys.filter((key) => source[key]).map((key) => [key, source[key]]));

  function peopleIn(s) {
    const people = {};
    for (const p of [...list(s.people), ...list(s.removed)])
      people[p.pid] = {
        name: p.name,
        ts: p.joinedAt,
        color: p.color,
        ...given(p, "avatar"),
        ...when(s.lastSeen?.[p.pid], (seen) => ({ seen })),
      };
    return people;
  }

  function mentionsIn(s, people, fullNames) {
    const shown = (name) => {
      if (fullNames) return name;
      return name === "Someone" ? "someone" : initialsOf(name);
    };
    const label = (pid) => {
      if (people[pid]) return shown(people[pid].name);
      const name = s.mentions?.[pid];
      return name ? shown(name) : "someone";
    };
    const labels = (pids) => {
      const by = new Map();
      for (const pid of pids) {
        const text = label(pid);
        const key = text.toLowerCase();
        const shared = by.has(key) && by.get(key)[1] !== pid;
        by.set(key, shared ? [text, ""] : [text, pid]);
      }
      return [...by.values()].sort((a, b) => b[0].length - a[0].length);
    };
    return {
      live: labels(list(s.people).map((p) => p.pid)),
      all: labels([...Object.keys(people), ...Object.keys(s.mentions || {})]),
      label,
    };
  }

  function currentRound(rounds, nameOf) {
    const last = rounds.at(-1);
    if (!last) return { current: 1, status: "open" };
    const { kind, sentAt, ackAt, ready } = last.status;
    return {
      current: last.n,
      status: kind,
      sentAt,
      ackAt,
      ...when(ready, ({ by, at }) => ({ ready: { by: nameOf(by), cid: by, ts: at } })),
    };
  }

  const settingsView = (settings) => ({
    ...settings,
    showNames: settings.names === "full",
    hideClaude: settings.claudeTake !== "always",
    lightning: settings.style === "lightning",
    reviewAnswers: !Object.is(settings.reviewAnswers, false),
    prototypeTiers: settings.prototypeTiers || DEFAULTS.settings.prototypeTiers,
  });

  const shareView = (share) => ({
    shareUrl: share.url || "",
    shareChanged: !!share.changedAt,
    shareTunnel: share.tunnel || "",
  });

  function sessionView(s, nameOf) {
    const live = list(s.people);
    const rounds = list(s.rounds);
    const texts = ["title", "goal", "intro", "repo", "commit", "guestKey"];
    return {
      ...Object.fromEntries(texts.map((key) => [key, s[key] || ""])),
      rev: s.rev,
      ended: !!s.ended,
      serverTime: s.serverTime,
      settings: settingsView(s.settings || {}),
      ownerPid: "host",
      leaders: live.filter((p) => p.role === "leader").map((p) => p.pid),
      trusted: live.filter((p) => p.trusted && p.pid !== "host").map((p) => p.pid),
      removed: list(s.removed).map((p) => p.pid),
      rounds: rounds.map((r) => ({ n: r.n, status: r.status.kind })),
      round: currentRound(rounds, nameOf),
      requestCounts: s.requestCounts || DEFAULTS.requestCounts,
      behind: s.behind || {},
      aboutYou: s.aboutYou || {},
      myAbout: s.me?.aboutYou || null,
      ...shareView(s.share || {}),
      ownerDevices: list(s.ownerDevices),
      lives: list(s.lives),
      questionPics: s.questionPics || {},
      passes: s.passes || {},
      discussionSeen: s.me?.discussionSeen || {},
    };
  }

  const listed = (f) => ({ format: f.kind, options: f.options });
  const FORMATS = {
    choice: listed,
    multi: listed,
    rank: listed,
    prototype: (f) => ({
      format: "choice",
      options: f.variants.map((v) => ({ id: v.id, label: v.label })),
      variants: f.variants,
      ...given(f, "lookAt"),
    }),
    confirm: (f) => ({
      format: "confirm",
      image: f.image,
      rect: f.rect,
      options: [
        { id: "opt-yes", label: "Yes" },
        { id: "opt-no", label: "No" },
      ],
    }),
    scale: (f) => ({
      format: "scale",
      min: f.min,
      max: f.max,
      labels: f.labels || {},
      options: Array.from({ length: f.max - f.min + 1 }, (_, i) => ({
        id: String(f.min + i),
        label: String(f.min + i),
      })),
    }),
  };

  const REOPENED = "possibly-reopened";
  function reviewFlag(flags) {
    const last = flags.at(-1);
    if (last?.why?.kind !== REOPENED) return last;
    return flags.findLast((x) => x.because === last.because && x.why?.kind !== REOPENED) || last;
  }

  function originOf(origin, proposals, nameOf) {
    if (origin?.kind === "proposal") {
      const from = proposals.find((x) => x.id === origin.proposal);
      return { proposal: origin.proposal, ...when(from, (p) => ({ from: nameOf(p.pid) })) };
    }
    if (origin?.kind === "host")
      return {
        proposal: origin.proposal,
        addedBy: nameOf(origin.by),
        byHost: origin.by === "host",
      };
    return {};
  }

  function questionView(q, proposals, nameOf) {
    const { format, needsReview, ...rest } = q;
    const f = format || { kind: "text" };
    return {
      ...rest,
      text: plain(q.text),
      purpose: q.purpose || "decide",
      ...FORMATS[f.kind]?.(f),
      ...when(q.context, (context) => ({ context: plain(context) })),
      formatKind: f.kind,
      ...when(reviewFlag(list(needsReview)), (flag) => ({
        needsReview: {
          because: flag.because,
          ts: flag.at,
          why: flag.why?.kind,
          ...given(flag.why || {}, "suggestion"),
        },
      })),
      ...originOf(q.origin, proposals, nameOf),
    };
  }

  function backedOptions(q, card, ranked) {
    if (q.format === "multi") return list(card.picks);
    if (q.format === "scale") return "value" in card ? [String(card.value)] : [];
    return ranked.slice(0, 1);
  }

  function backers(q, cards, shownPid) {
    const by = {};
    const points = {};
    for (const card of cards) {
      if (card.kind !== "person") continue;
      const ranked = list(card.order).filter((o) => o !== OTHER);
      for (const o of backedOptions(q, card, ranked)) {
        by[o] ||= [];
        by[o].push(shownPid(card.pid));
      }
      for (const [i, o] of ranked.entries()) points[o] = (points[o] || 0) + ranked.length - 1 - i;
    }
    return { by, points };
  }

  function claudeCard(c, q) {
    const own = { claude: true, name: "Claude", ts: c.at || 0 };
    if (c.key === "rec")
      return { ...own, rec: true, text: q.recommendation || "", ...given(q, "basis") };
    const alt = list(q.alternatives).find((a) => a.key === c.key);
    return { ...own, rec: false, text: alt?.text || "", ...given(alt || {}, "tradeoff") };
  }

  function optionCard(c, q, backed) {
    const option = list(q.options).find((x) => x.id === optIn(c.option));
    return {
      option: true,
      claude: false,
      name: "Option",
      text: option?.label || "",
      ts: 0,
      ...when(backed, ({ by, points }) => ({
        votes: list(by[c.option]),
        ...(q.format === "rank" ? { points: points[c.option] || 0 } : {}),
      })),
    };
  }

  const deviceView = (info) => ({
    device: info.kind,
    browser: info.browser,
    vw: info.screen?.w,
    vh: info.screen?.h,
  });

  const personCard = (c, detail, nameOf) => ({
    name: nameOf(c.pid),
    text: plain(c.text || ""),
    ts: c.at,
    cites: list(c.cites),
    device: c.device,
    ...attOf(c),
    ...when(c.pick, (pick) => ({ pick: optIn(pick) })),
    ...given(c, "picks", "order", "late", "versions"),
    ...("value" in c ? { value: c.value } : {}),
    ...when(isOther(c), () => ({ other: true })),
    ...when(c.editedAfterVotes, (editedAfter) => ({ editedAfter })),
    ...when(c.hidden, ({ at, reason }) => ({ hidden: { ts: at, reason: reason || "" } })),
    ...when(c.edited, ({ at }) => ({ hostEdited: { ts: at } })),
    ...when(detail, (d) => ({ ctx: { view: d.view, ...when(d.deviceInfo, deviceView) } })),
  });

  function answersTo(q, cards, details, { shownPid, nameOf }) {
    const backed = ["multi", "scale", "rank"].includes(q.format)
      ? backers(q, cards, shownPid)
      : null;
    const detailOf = (c) => {
      if (c.kind === "claude") return claudeCard(c, q);
      if (c.kind === "option") return optionCard(c, q, backed);
      return personCard(c, details?.[c.ref], nameOf);
    };
    return cards.map((c) => ({
      cid: cidOf(c.ref),
      ref: c.ref,
      votes: list(c.votes),
      reactions: c.reactions || {},
      ...detailOf(c),
    }));
  }

  function lockedCard(source, suggestions) {
    if (source.kind === "card") return source.card;
    if (source.kind === "edited" && /^[pco]:/.test(source.from || "")) return source.from;
    if (source.kind !== "suggestion") return "";
    const used = suggestions.find((x) => x.id === source.suggestion);
    return used ? "p:" + used.pid : "";
  }

  function lockView(lock, suggestions, nameOf) {
    const source = lock.source || {};
    const ref = lockedCard(source, suggestions);
    const [kind, pid] = ref.split(":");
    const names = { c: () => "Claude", o: () => "Option", p: () => nameOf(pid) };
    return {
      text: plain(source.text || ""),
      answerCid: ref ? cidOf(ref) : "",
      by: nameOf(lock.by),
      ts: lock.at,
      edited: source.kind === "edited",
      hostEdited: !!source.editedBy,
      ...attOf(source),
      name: names[kind]?.() ?? "",
      poll: source.kind === "poll",
    };
  }

  const suggestionView = (x, nameOf) => ({
    id: x.id,
    cid: x.pid,
    name: nameOf(x.pid),
    text: plain(x.text),
    note: plain(x.note || ""),
    ts: x.at,
    status: x.status.kind,
    votes: list(x.votes),
    ...attOf(x),
  });

  const ideaView = (p, nameOf) => ({
    id: p.id,
    cid: p.pid,
    name: nameOf(p.pid),
    text: plain(p.text),
    ts: p.at,
    status: p.status.kind === "not-placed" ? "notplaced" : p.status.kind,
    qid: p.status.question || "",
    reason: p.status.reason || "",
    ...when(p.via?.kind === "chat", () => ({ via: nameOf(p.via.by) })),
    ...attOf(p),
  });

  function chatView(chat, nameOf) {
    const byClaude = new Set(chat.filter((m) => m.claude).map((m) => m.id));
    const who = (pid, claude) =>
      claude ? { cid: "claude", name: "Claude" } : { cid: pid, name: nameOf(pid) };
    const quoted = (to) => ({
      replyTo: {
        id: to.id,
        ...who(to.pid, to.claude || byClaude.has(to.id)),
        text: plain(to.excerpt),
      },
    });
    return chat.map((m) => ({
      id: m.id,
      ...who(m.pid, m.claude),
      text: plain(m.text),
      ts: m.at,
      ...when(m.gapAbove, () => ({ gapAbove: true })),
      ...when(m.replyTo, quoted),
      ...when(m.proposed, (forwarded) => ({ forwarded })),
      ...when(m.claude, ({ result }) => ({ claude: true, result })),
      ...given(m, "request"),
      reactions: m.reactions || {},
      ...attOf(m),
    }));
  }

  const commentView = (c, nameOf) => ({
    id: c.id,
    cid: c.pid,
    name: nameOf(c.pid),
    text: plain(c.text),
    ts: c.at,
    edited: !!c.edited,
    hidden: !!c.hidden,
    request: c.request || "",
    reactions: c.reactions || {},
    ...attOf(c),
  });

  const annotationView = (a, nameOf) => ({
    id: a.id,
    cid: a.pid,
    name: nameOf(a.pid),
    qid: a.qid,
    variant: a.variant,
    text: plain(a.text),
    ts: a.at,
    selector: a.anchor?.selector || "",
    rect: a.anchor?.rect || null,
  });

  function resultView(x, request, nameOf) {
    const own = x.by?.kind === "guest-claude";
    const by = own ? x.by.pid : request?.pid;
    return {
      id: x.id,
      kind: x.kind,
      summary: x.summary,
      msg: x.msg || "",
      sources: list(x.sources),
      report: x.report || "",
      ts: x.at,
      requestId: x.request || "",
      skill: own
        ? "their own Claude"
        : list(x.used)
            .map((u) => u.name)
            .join(", "),
      why: x.why || "",
      published: !Object.is(x.published, false),
      own,
      private: !!x.private,
      takenDown: !!x.takenDown,
      ...when(request, (r) => ({
        ...when(r.audience === "me", () => ({ justMe: true })),
        ask: plain(r.text),
      })),
      ...when(by, (pid) => ({ byCid: pid, by: nameOf(pid) })),
    };
  }

  const requestView = (r, nameOf) => ({
    id: r.id,
    qid: r.qid || "",
    kind: r.kind,
    text: plain(r.text),
    edited: r.edited,
    cid: r.pid,
    name: nameOf(r.pid),
    ts: r.at,
    status: r.status.kind,
    runner: r.runner,
    ...when(r.audience === "me", () => ({ justMe: true })),
    ...given(r.status, "reason"),
    ...attOf(r),
  });

  function inboxView(s, people, nameOf) {
    const joinName = (pid) => list(s.joinRequests).find((j) => j.pid === pid)?.name;
    const senderOf = (pid) => (people[pid] ? nameOf(pid) : joinName(pid) || nameOf(pid));
    return list(s.inbox).map((i) => ({
      ...i,
      ts: i.at,
      changedTs: i.changed,
      ...when(i.by, (pid) => ({ byCid: pid, by: senderOf(pid) })),
    }));
  }

  const mergeView = (m, nameOf) => ({
    id: m.id,
    from: m.from,
    to: m.to,
    fromName: nameOf(m.from),
    toName: nameOf(m.to),
    ts: m.at,
    status: m.status.kind,
  });

  const claudeProposalView = (p) => ({
    id: p.id,
    kind: p.kind,
    cid: p.from || p.pid,
    name: p.names[p.from || p.pid],
    ...when(p.to, (to) => ({ to, toName: p.names[to] })),
    reasons: p.reasons,
    note: p.note || "",
    ts: p.at,
  });

  const uploadView = (u, nameOf) => ({
    id: u.id,
    cid: u.pid,
    by: nameOf(u.pid),
    qid: u.qid || "",
    file: u.file,
    ext: u.ext,
    size: u.size,
    ts: u.at,
    total: u.chunks,
    chunkSize: u.chunkSize,
    status: u.status.kind,
    received: u.status.received || 0,
    bytes: u.status.bytes || 0,
    ...given(u.status, "reason"),
    ...given(u, "thumb"),
    ...when(u.image, () => ({ image: true })),
    ...when(u.shown, () => ({ shown: true })),
    ...when(u.carried, () => ({ carried: true })),
    ...when(u.avatar, () => ({ avatar: true })),
  });

  const ownReportView = (r) => ({
    id: r.id,
    text: r.text,
    image: r.image,
    images: r.images || 0,
    status: r.status,
    ts: r.ts,
    adds: list(r.adds),
  });

  const reportView = (r, nameOf) => ({
    ...ownReportView(r),
    cid: r.by,
    name: nameOf(r.by),
    ctx: r.ctx,
    asked: !!r.asked,
  });

  const presenceView = (p, role, nameOf) => ({
    cid: p.pid,
    name: nameOf(p.pid),
    q: p.q,
    typing: p.typing,
    chatTyping: p.chatTyping,
    away: p.state === "away",
    ...when(p.state === "away", () => ({ awaySince: p.since })),
    owner: p.pid === "host",
    leader: role?.role === "leader",
    trusted: !!role?.trusted,
  });

  const meView = (me, nameOf) => ({
    me: {
      ...me,
      notifications: list(me.notifications).map((n) => ({
        ...n,
        ...when(n.body, (body) => ({ body: plain(body) })),
        ts: n.at,
        ...when(n.by, (pid) => ({ byCid: pid, by: nameOf(pid) })),
      })),
    },
    myReactions: me.reactions || {},
  });

  function questionsView(s, nameOf) {
    const proposals = list(s.proposals);
    const questions = list(s.questions).map((q) => questionView(q, proposals, nameOf));
    const masked = s.settings?.names !== "full" && !["owner", "leader"].includes(s.me?.role);
    const shownPid = (pid) => (masked && pid !== s.me?.pid ? "" : pid);
    const requests = new Map([...list(s.requests), ...list(s.myRequests)].map((r) => [r.id, r]));
    const perQuestion = (map, make) =>
      Object.fromEntries(entries(map).map(([qid, value]) => [qid, make(value, qid)]));
    return {
      questions,
      answers: perQuestion(s.cards, (cards, qid) =>
        answersTo(qOf(questions, qid) || {}, cards, s.cardDetails?.[qid], { shownPid, nameOf }),
      ),
      locks: perQuestion(s.locks, (lock, qid) =>
        lockView(lock, list(s.suggestions?.[qid]), nameOf),
      ),
      suggestions: perQuestion(s.suggestions, (items) =>
        items.map((x) => suggestionView(x, nameOf)),
      ),
      ideas: proposals.map((p) => ideaView(p, nameOf)),
      discussions: perQuestion(s.discussions, (items) => items.map((c) => commentView(c, nameOf))),
      research: perQuestion(s.results, (items) =>
        items.map((x) => resultView(x, x.request ? requests.get(x.request) : null, nameOf)),
      ),
      disagreements: perQuestion(s.disagreements, (items) =>
        items.map((d) => ({
          cid: d.pid,
          card: d.card,
          reason: d.reason,
          ts: d.at,
          name: d.pid ? nameOf(d.pid) : "Someone",
        })),
      ),
      cleared: entries(s.cleared).flatMap(([qid, items]) =>
        items.map((t) => ({
          qid,
          ref: t.ref,
          cid: t.pid,
          name: nameOf(t.pid),
          ts: t.clearedAt,
          hidden: t.hidden,
        })),
      ),
    };
  }

  function toView(s, heldFiles = {}) {
    const people = peopleIn(s);
    const roles = Object.fromEntries(
      [...list(s.people), ...list(s.removed)].map((p) => [p.pid, p]),
    );
    const nameOf = (pid) =>
      pid === "host" && !people.host ? "Host" : people[pid]?.name || "Someone";
    MENTIONS = mentionsIn(s, people, s.settings?.names === "full");
    const each = (items, make) => list(items).map((item) => make(item, nameOf));
    return {
      ...structuredClone(DEFAULTS),
      ...sessionView(s, nameOf),
      people,
      ...questionsView(s, nameOf),
      chat: chatView(list(s.chat), nameOf),
      annotations: each(s.annotations, annotationView),
      joinRequests: list(s.joinRequests).map((j) => ({
        pid: j.pid,
        name: j.name,
        ts: j.at,
        n: j.n,
        device: j.device || "",
        browser: j.browser || "",
      })),
      requests: each(s.requests, requestView),
      myRequests: each(s.myRequests, requestView),
      inbox: inboxView(s, people, nameOf),
      mergeRequests: each(s.mergeRequests, mergeView),
      claudeProposals: list(s.claudeProposals).map(claudeProposalView),
      myMergeRequests: list(s.myMergeRequests).map((m) => ({
        id: m.id,
        status: m.status.kind,
        toName: nameOf(m.to),
      })),
      myUploads: each(s.myUploads, uploadView),
      uploads: each(s.uploads, uploadView),
      reports: each(s.reports, reportView),
      myReports: list(s.myReports).map(ownReportView),
      files: { ...heldFiles, ...s.files },
      decisions: list(s.decisions).map((e) => ({
        ...e,
        ts: e.at,
        cid: e.by,
        by: nameOf(e.by),
        ...when(e.text, (text) => ({ text: plain(text) })),
      })),
      presence: list(s.presence).map((p) => presenceView(p, roles[p.pid], nameOf)),
      ...when(s.me, (me) => meView(me, nameOf)),
    };
  }

  return {
    CLAUDE_KEY,
    DEFAULTS,
    cidOf,
    initialsOf,
    isOther,
    labelRe,
    mentionLabel,
    mentionLabels,
    optOut,
    plain,
    qOf,
    toView,
    tokenize,
  };
})();
