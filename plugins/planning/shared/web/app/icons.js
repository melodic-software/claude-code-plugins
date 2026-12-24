export const SVG = "http://www.w3.org/2000/svg";

export const PATHS = {
  gear: [
    "M12 15.2a3.2 3.2 0 1 0 0-6.4 3.2 3.2 0 0 0 0 6.4z",
    "M19.4 15a1.7 1.7 0 0 0 .3 1.8l.1.1a2 2 0 1 1-2.8 2.8l-.1-.1a1.7 1.7 0 0 0-1.8-.3 1.7 1.7 0 0 0-1 1.5V21a2 2 0 1 1-4 0v-.1a1.7 1.7 0 0 0-1.1-1.5 1.7 1.7 0 0 0-1.8.3l-.1.1a2 2 0 1 1-2.8-2.8l.1-.1a1.7 1.7 0 0 0 .3-1.8 1.7 1.7 0 0 0-1.5-1H3a2 2 0 1 1 0-4h.1a1.7 1.7 0 0 0 1.5-1.1 1.7 1.7 0 0 0-.3-1.8l-.1-.1a2 2 0 1 1 2.8-2.8l.1.1a1.7 1.7 0 0 0 1.8.3H9a1.7 1.7 0 0 0 1-1.5V3a2 2 0 1 1 4 0v.1a1.7 1.7 0 0 0 1 1.5 1.7 1.7 0 0 0 1.8-.3l.1-.1a2 2 0 1 1 2.8 2.8l-.1.1a1.7 1.7 0 0 0-.3 1.8V9a1.7 1.7 0 0 0 1.5 1H21a2 2 0 1 1 0 4h-.1a1.7 1.7 0 0 0-1.5 1z",
  ],
  thumb: [
    "M7.5 10.5 11 3.5a2.5 2.5 0 0 1 2.5 2.5v3.5h5a2 2 0 0 1 2 2.3l-1.2 7a2 2 0 0 1-2 1.7H7.5z",
    "M7.5 10.5h-3a1 1 0 0 0-1 1v8a1 1 0 0 0 1 1h3",
  ],
  lock: [
    "M6 11h12a1 1 0 0 1 1 1v7.5a1 1 0 0 1-1 1H6a1 1 0 0 1-1-1V12a1 1 0 0 1 1-1z",
    "M8 11V7.5a4 4 0 0 1 8 0V11",
  ],
  x: ["M7 7l10 10M17 7 7 17"],
  check: ["M5 12.5 9.5 17 19 7.5"],
  chevL: ["M14.5 6 8.5 12l6 6"],
  chevR: ["M9.5 6l6 6-6 6"],
  chevD: ["M6 9.5l6 6 6-6"],
  chevU: ["M6 14.5l6-6 6 6"],
  grip: ["M9 6h.01M15 6h.01M9 12h.01M15 12h.01M9 18h.01M15 18h.01"],
  pencil: ["M4 20h4L19 9a2.8 2.8 0 0 0-4-4L4 16z", "M13.5 6.5l4 4"],
  sparkle: [
    "M12 3.5l1.8 5.2 5.2 1.8-5.2 1.8L12 17.5l-1.8-5.2L5 10.5l5.2-1.8z",
    "M18.5 15.5l.8 2.2 2.2.8-2.2.8-.8 2.2-.8-2.2-2.2-.8 2.2-.8z",
  ],
  search: ["M10.5 17.5a7 7 0 1 0 0-14 7 7 0 0 0 0 14z", "M20 20l-4.5-4.5"],
  open: ["M14 4h6v6", "M20 4l-8 8", "M10 5H6a1 1 0 0 0-1 1v12a1 1 0 0 0 1 1h12a1 1 0 0 0 1-1v-4"],
  alert: [
    "M10.3 4.3 2.8 17.5A2 2 0 0 0 4.5 20.5h15a2 2 0 0 0 1.7-3L13.7 4.3a2 2 0 0 0-3.4 0z",
    "M12 9.5v4M12 17h.01",
  ],
  forward: ["M5 12h13", "M13 6.5l5.5 5.5-5.5 5.5"],
  restore: ["M4.5 12a7.5 7.5 0 1 0 2.2-5.3L4.5 9", "M4.5 4.5V9H9"],
  play: ["M8 5.5v13l10.5-6.5z"],
  doc: [
    "M7 3h7l5 5v12a1 1 0 0 1-1 1H7a1 1 0 0 1-1-1V4a1 1 0 0 1 1-1z",
    "M14 3v5h5",
    "M9 13h6M9 17h6",
  ],
  link: [
    "M10 14a4 4 0 0 0 5.7 0l3-3a4 4 0 0 0-5.7-5.7l-1 1",
    "M14 10a4 4 0 0 0-5.7 0l-3 3a4 4 0 0 0 5.7 5.7l1-1",
  ],
  keys: [
    "M4 6.5h16a1 1 0 0 1 1 1v9a1 1 0 0 1-1 1H4a1 1 0 0 1-1-1v-9a1 1 0 0 1 1-1z",
    "M7 10h.01M10 10h.01M13 10h.01M16 10h.01M8 14h8",
  ],
  merge: ["M6 4v4a6 6 0 0 0 6 6h0a6 6 0 0 1 6 6", "M18 4v4a6 6 0 0 1-3 5.2", "M15 17l3 3 3-3"],
  chat: [
    "M6 4.5h12A2.5 2.5 0 0 1 20.5 7v7.5A2.5 2.5 0 0 1 18 17h-6.2l-4.3 3.4c-.5.4-1.2 0-1.2-.6V17H6a2.5 2.5 0 0 1-2.5-2.5V7A2.5 2.5 0 0 1 6 4.5z",
    "M8.5 10.8h.01M12 10.8h.01M15.5 10.8h.01",
  ],
  more: ["M6.5 12h.01M12 12h.01M17.5 12h.01"],
  list: ["M9 6.5h11M9 12h11M9 17.5h11", "M4.5 6.5h.01M4.5 12h.01M4.5 17.5h.01"],
  columns: ["M4.5 4.5h6v15h-6z", "M13.5 4.5h6v15h-6z"],
  tree: ["M5 4.5h6v4H5z", "M13 10h6v4h-6z", "M13 16h6v4h-6z", "M8 8.5V18h5M8 12h5"],
  clip: [
    "M19.5 11.2l-7.6 7.6a4.8 4.8 0 0 1-6.8-6.8l8-8a3.2 3.2 0 0 1 4.5 4.5l-8 8a1.6 1.6 0 0 1-2.3-2.3l7.3-7.3",
  ],
  copy: [
    "M9 9h10a1 1 0 0 1 1 1v10a1 1 0 0 1-1 1H9a1 1 0 0 1-1-1V10a1 1 0 0 1 1-1z",
    "M5 15H4a1 1 0 0 1-1-1V4a1 1 0 0 1 1-1h10a1 1 0 0 1 1 1v1",
  ],
  monitor: [
    "M3.5 5h17a1 1 0 0 1 1 1v10a1 1 0 0 1-1 1h-17a1 1 0 0 1-1-1V6a1 1 0 0 1 1-1z",
    "M9 20.5h6",
    "M12 17v3.5",
  ],
  device: ["M8 3h8a1 1 0 0 1 1 1v16a1 1 0 0 1-1 1H8a1 1 0 0 1-1-1V4a1 1 0 0 1 1-1z", "M11 18h2"],
  code: ["M8.5 8 4.5 12l4 4", "M15.5 8l4 4-4 4", "M13.5 5.5l-3 13"],
  host: [
    "M4 13.5l2.6-7.2A1.5 1.5 0 0 1 8 5.3h8a1.5 1.5 0 0 1 1.4 1l2.6 7.2V18a1.5 1.5 0 0 1-1.5 1.5h-13A1.5 1.5 0 0 1 4 18z",
    "M4 13.5h4.5l1 2h5l1-2H20",
  ],
  cite: [
    "M6 17.5h4.5V13H7.2c0-2.3.8-3.6 3-4.2L9.6 7C7 7.8 6 9.8 6 13z",
    "M13.5 17.5H18V13h-3.3c0-2.3.8-3.6 3-4.2L17.1 7c-2.6.8-3.6 2.8-3.6 6z",
  ],
  file: ["M7 3h7l5 5v12a1 1 0 0 1-1 1H7a1 1 0 0 1-1-1V4a1 1 0 0 1 1-1z", "M14 3v5h5"],
  bell: ["M6 16.5V11a6 6 0 0 1 12 0v5.5l1.5 2H4.5z", "M10 20.5a2.2 2.2 0 0 0 4 0"],
  sun: [
    "M12 16.5a4.5 4.5 0 1 0 0-9 4.5 4.5 0 0 0 0 9z",
    "M12 2.5v2M12 19.5v2M4.6 4.6l1.4 1.4M18 18l1.4 1.4M2.5 12h2M19.5 12h2M4.6 19.4 6 18M18 6l1.4-1.4",
  ],
  moon: ["M19.5 14.5A8 8 0 0 1 9.5 4.5a8 8 0 1 0 10 10z"],
  system: [
    "M4 5h16a1 1 0 0 1 1 1v10a1 1 0 0 1-1 1H4a1 1 0 0 1-1-1V6a1 1 0 0 1 1-1z",
    "M9 20.5h6M12 17v3.5",
    "M12 5v12",
  ],
  send: ["M12 19V5.5", "M6 11.5l6-6 6 6"],
  reply: ["M9.5 7 4.5 12l5 5", "M4.5 12H14a5.5 5.5 0 0 1 5.5 5.5V19"],
  image: [
    "M4.5 4.5h15a1 1 0 0 1 1 1v13a1 1 0 0 1-1 1h-15a1 1 0 0 1-1-1v-13a1 1 0 0 1 1-1z",
    "M3.5 16l5-5 4 4 2.5-2.5 5.5 5.5",
    "M15.5 9.5h.01",
  ],
  plus: ["M12 5v14M5 12h14"],
  at: ["M16 12a4 4 0 1 1-8 0 4 4 0 0 1 8 0z", "M16 12v1.5a2.5 2.5 0 0 0 5 0V12a9 9 0 1 0-3.6 7.2"],
  help: [
    "M12 21a9 9 0 1 0 0-18 9 9 0 0 0 0 18z",
    "M9.5 9.3a2.6 2.6 0 0 1 5 .9c0 1.7-2.5 2.3-2.5 3.8",
    "M12 17h.01",
  ],
  speaker: [
    "M4.5 9.5h3l4.5-4v13l-4.5-4h-3a1 1 0 0 1-1-1v-3a1 1 0 0 1 1-1z",
    "M15.5 9a4 4 0 0 1 0 6",
    "M18 6.5a7.5 7.5 0 0 1 0 11",
  ],
  mic: [
    "M12 3.5a3 3 0 0 1 3 3V12a3 3 0 0 1-6 0V6.5a3 3 0 0 1 3-3z",
    "M5.5 11.5a6.5 6.5 0 0 0 13 0",
    "M12 18v3",
  ],
};

export function icon(name, cls = "vf-i") {
  const s = document.createElementNS(SVG, "svg");
  s.setAttribute("viewBox", "0 0 24 24");
  s.setAttribute("class", cls);
  s.setAttribute("aria-hidden", "true");
  for (const d of PATHS[name]) {
    const p = document.createElementNS(SVG, "path");
    p.setAttribute("d", d);
    s.append(p);
  }
  return s;
}

export function createDomHelpers(E) {
  const btn = (cls, text) => {
    const b = E("button", cls, text);
    b.type = "button";
    return b;
  };
  const ibtn = (cls, name, label) => {
    const b = btn(cls);
    b.append(icon(name));
    b.setAttribute("aria-label", label);
    b.title = label;
    return b;
  };
  const lbtn = (cls, name, text) => {
    const b = btn(cls);
    b.append(icon(name), E("span", null, text));
    return b;
  };
  const radioDot = () => {
    const s = E("span", "vf-radio");
    s.setAttribute("aria-hidden", "true");
    return s;
  };
  const zoomTag = () => {
    const t = E("span", "vf-zoomtag");
    t.setAttribute("aria-hidden", "true");
    t.append(icon("search"), E("span", null, "View larger"));
    return t;
  };
  const claudeAv = (size) => {
    const a = E("span", "core-avatar vf-claude-av");
    a.style.cssText = `width:${size}px;height:${size}px`;
    a.append(icon("sparkle"));
    a.title = "Claude";
    return a;
  };
  const dots = () => {
    const d = E("span", "vf-dots");
    d.setAttribute("aria-hidden", "true");
    d.append(E("i"), E("i"), E("i"));
    return d;
  };
  return { btn, ibtn, lbtn, radioDot, zoomTag, claudeAv, dots };
}
