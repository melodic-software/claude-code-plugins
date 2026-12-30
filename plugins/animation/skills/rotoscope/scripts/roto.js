import { capsule, paperGrain } from "./ink.js";

const SAFE_REL_PATH = /^[A-Za-z0-9._-]+(?:\/[A-Za-z0-9._-]+)*$/;
function safeRelPath(raw, label) {
  if (!SAFE_REL_PATH.test(raw) || raw.split("/").some((seg) => seg === "." || seg === "..")) {
    throw new Error(`Invalid ${label} path`);
  }
  return raw;
}

const q = new URLSearchParams(location.search);
const MODE = q.get("mode") || "b";
const DIR = safeRelPath(q.get("dir") || "d", "dir");
const brushesParam = q.get("brushes");
const BRUSHES = brushesParam ? safeRelPath(brushesParam, "brushes") : null;
const cv = document.getElementById("c");
const ctx = cv.getContext("2d");
const ix = await (await fetch(`./${DIR}/index.json`)).json();
const PER = BRUSHES ? await (await fetch(`./${BRUSHES}`)).json() : {};
cv.width = ix.w;
cv.height = ix.h;
let held = {};
const load = (k) => {
  if (held.k !== k)
    held = {
      k,
      trace: fetch(`./${DIR}/d${String(k).padStart(3, "0")}.json`).then((r) => r.json()),
    };
  return held.trace;
};

export const BRUSH = {
  ...(await (await fetch("brush.json")).json()),
  ...JSON.parse(q.get("brush") || "{}"),
};

function rings(d) {
  return d.paths.flatMap((p) => [p.d, ...p.holes]);
}

function fillPaths(c, d, color) {
  const path = new Path2D();
  for (const r of rings(d)) {
    path.moveTo(r[0], r[1]);
    for (let i = 2; i < r.length; i += 2) path.lineTo(r[i], r[i + 1]);
    path.closePath();
  }
  c.fillStyle = color;
  c.fill(path, "evenodd");
}

function edgeRing(c, L, bias, col) {
  const w = 2 * Math.abs(bias);
  for (const r of rings(L)) {
    const n = r.length / 2;
    for (let i = 0; i < n; i++) {
      const j = (i + 1) % n;
      capsule(c, [r[2 * i], r[2 * i + 1]], [r[2 * j], r[2 * j + 1]], w, col);
    }
  }
}

function layersOf(d, b) {
  const tones = b.tones === 0 ? [] : d.tones || [];
  const ink = { lv: d.T, color: b.tones === 0 ? d.ink : d.t_color || d.ink, paths: d.paths };
  return [...tones, ink].sort((p, q) => q.lv - p.lv);
}

function draw(d) {
  const b = { ...BRUSH, ...(d.brush || {}), ...(PER[d.k] || {}) };
  ctx.setTransform(1, 0, 0, 1, 0, 0);
  ctx.filter = "none";
  ctx.fillStyle = d.paper;
  ctx.fillRect(0, 0, cv.width, cv.height);
  if (MODE === "a") return fillPaths(ctx, d, d.ink);
  const off = new OffscreenCanvas(cv.width, cv.height);
  const o = off.getContext("2d");
  o.fillStyle = d.paper;
  o.fillRect(0, 0, cv.width, cv.height);
  let above = d.paper;
  for (const L of layersOf(d, b)) {
    const isT = L.paths === d.paths;
    if (isT && b.bias > 0) edgeRing(o, L, b.bias, L.color);
    fillPaths(o, L, L.color);
    if (isT && b.bias < 0) edgeRing(o, L, b.bias, above);
    above = L.color;
  }
  if (b.grain) {
    o.globalAlpha = b.grain;
    paperGrain(o, cv.width, cv.height, { step: d.k });
    o.globalAlpha = 1;
  }
  ctx.drawImage(off, 0, 0);
  if (b.blur) gauss(ctx, b.blur);
}

function clampedOffsets(n, R, stride) {
  return Int32Array.from(
    { length: n + 2 * R },
    (_, i) => Math.min(n - 1, Math.max(0, i - R)) * stride,
  );
}

function weightedSum(weights, source, base, offsets, from) {
  let s = 0;
  for (let i = 0; i < weights.length; i++) s += weights[i] * source[base + offsets[from + i]];
  return s;
}

function gauss(c, sigma) {
  const w = cv.width;
  const h = cv.height;
  const im = c.getImageData(0, 0, w, h);
  const p = im.data;
  const R = Math.ceil(sigma * 3);
  const k = Array.from({ length: 2 * R + 1 }, (_, i) =>
    Math.exp(-((i - R) ** 2) / (2 * sigma * sigma)),
  );
  const sum = k.reduce((a, b) => a + b);
  for (let i = 0; i < k.length; i++) k[i] /= sum;
  const tmp = new Float32Array(w * h * 3);
  const xs = clampedOffsets(w, R, 4);
  const ys = clampedOffsets(h, R, w * 3);
  for (let y = 0; y < h; y++)
    for (let x = 0; x < w; x++)
      for (let ch = 0; ch < 3; ch++)
        tmp[(y * w + x) * 3 + ch] = weightedSum(k, p, y * w * 4 + ch, xs, x);
  for (let y = 0; y < h; y++)
    for (let x = 0; x < w; x++)
      for (let ch = 0; ch < 3; ch++)
        p[(y * w + x) * 4 + ch] = weightedSum(k, tmp, x * 3 + ch, ys, y);
  c.putImageData(im, 0, 0);
}

window.renderDrawing = async (k) => draw(await load(k));
window.renderFrame = async (t) => {
  let k = ix.drawings[0][0];
  for (const [kk, p] of ix.drawings) {
    if (p <= t + 1e-6) k = kk;
    else break;
  }
  return window.renderDrawing(k);
};
window.DURATION = ix.duration;
