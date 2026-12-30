export const INK = "#141211";

export function rng(seed, step = 0) {
  let a = (Math.imul(seed | 0, 0x9e3779b1) ^ Math.imul(step | 0, 0x85ebca77)) >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) | 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

export function capsule(ctx, [x1, y1], [x2, y2], w, color) {
  ctx.strokeStyle = color;
  ctx.lineWidth = w;
  ctx.lineCap = "round";
  ctx.beginPath();
  ctx.moveTo(x1, y1);
  ctx.lineTo(x2 + 0.01, y2);
  ctx.stroke();
}

export function principalAngle(pts) {
  let best = 0;
  let ang = 0;
  for (let i = 0; i < pts.length; i++) {
    const [x1, y1] = pts[i];
    const [x2, y2] = pts[(i + 1) % pts.length];
    const d = (x2 - x1) ** 2 + (y2 - y1) ** 2;
    if (d > best) {
      best = d;
      ang = Math.atan2(y2 - y1, x2 - x1);
    }
  }
  return ang;
}

function crossings(loc, y) {
  const xs = [];
  for (let i = 0; i < loc.length; i++) {
    const [ax, ay] = loc[i];
    const [bx, by] = loc[(i + 1) % loc.length];
    if (ay <= y !== by <= y) xs.push(ax + ((y - ay) / (by - ay)) * (bx - ax));
  }
  return xs.sort((p, q) => p - q);
}

function hatchSpan(ctx, [from, to], y, { r, w, over, dry, len: [l0, l1], c, s }) {
  let x = from + (r() - 0.65) * w * over * 2;
  const end = to + (r() - 0.35) * w * over * 2;
  while (x < end) {
    const x2 = Math.min(end, x + l0 + (l1 - l0) * r());
    const yy = y + (r() - 0.5) * w * 0.25;
    const lw = w * (0.75 + 0.4 * r());
    const tilt = (r() - 0.5) * w * 0.3;
    ctx.lineWidth = lw;
    ctx.beginPath();
    ctx.moveTo(x * c - yy * s, x * s + yy * c);
    ctx.lineTo(x2 * c - (yy + tilt) * s, x2 * s + (yy + tilt) * c);
    ctx.stroke();
    if (x2 >= end) break;
    x = x2 + (r() < dry ? w * (0.4 + 1.2 * r()) : -w * (0.3 + 0.4 * r()));
  }
}

export function inkFill(ctx, pts, o = {}) {
  const color = o.color || INK;
  const w = o.width || 12;
  const pitch = o.pitch || 0.78;
  const boil = o.boil ?? 1;
  const r = rng(o.seed || 1, boil ? o.step || 0 : 0);
  const a = o.angle ?? principalAngle(pts);
  const c = Math.cos(a);
  const s = Math.sin(a);
  const loc = pts.map(([x, y]) => [x * c + y * s, -x * s + y * c]);
  const brush = {
    r,
    w,
    over: o.overshoot ?? 0.6,
    dry: o.dryBrush ?? 0.12,
    len: o.len || [30, 120],
    c,
    s,
  };
  let y0 = Number.POSITIVE_INFINITY;
  let y1 = Number.NEGATIVE_INFINITY;
  for (const p of loc) {
    y0 = Math.min(y0, p[1]);
    y1 = Math.max(y1, p[1]);
  }
  ctx.strokeStyle = color;
  ctx.lineCap = "round";
  for (let y = y0 + w * (0.2 + 0.3 * r()); y < y1 - w * 0.1; y += w * pitch * (0.85 + 0.3 * r())) {
    const xs = crossings(loc, y);
    for (let k = 0; k + 1 < xs.length; k += 2) hatchSpan(ctx, [xs[k], xs[k + 1]], y, brush);
  }
}

function lengthsAlong(pts) {
  const cum = [0];
  for (let i = 1; i < pts.length; i++)
    cum.push(cum[i - 1] + Math.hypot(pts[i][0] - pts[i - 1][0], pts[i][1] - pts[i - 1][1]));
  return cum;
}

function pointAndNormalAt(pts, cum, d) {
  let i = 1;
  while (i < cum.length - 1 && cum[i] < d) i++;
  const u = (d - cum[i - 1]) / (cum[i] - cum[i - 1] || 1);
  const p = pts[i - 1];
  const q = pts[i];
  const L = Math.hypot(q[0] - p[0], q[1] - p[1]) || 1;
  return [
    p[0] + (q[0] - p[0]) * u,
    p[1] + (q[1] - p[1]) * u,
    -(q[1] - p[1]) / L,
    (q[0] - p[0]) / L,
  ];
}

function drawDab(ctx, [x1, y1, nx, ny], [x2, y2], wd, { r, n, off, wobble, color }) {
  const sw = n > 1 ? (wd / n) * 0.85 : wd;
  const j1 = (r() - 0.5) * wd * wobble * 2;
  const j2 = (r() - 0.5) * wd * wobble * 2;
  const o1 = off * wd * 0.9 + j1;
  const o2 = off * wd * 0.9 + j2;
  capsule(
    ctx,
    [x1 + nx * o1, y1 + ny * o1],
    [x2 + nx * o2, y2 + ny * o2],
    sw * (0.8 + 0.35 * r()),
    color,
  );
}

function drawStrand(ctx, pts, cum, strand) {
  const { r, dab, dry, width, taper } = strand;
  const [t0, t1] = taper;
  const total = cum[cum.length - 1];
  let d = r() * dab * 0.3;
  while (d < total) {
    const d2 = Math.min(total, d + dab * (0.6 + 0.8 * r()));
    const wd = width * (t0 + (t1 - t0) * (d / total));
    if (r() >= dry || d === 0)
      drawDab(ctx, pointAndNormalAt(pts, cum, d), pointAndNormalAt(pts, cum, d2), wd, strand);
    if (d2 >= total) break;
    d = d2 - dab * 0.15 * r();
  }
}

export function inkStroke(ctx, pts, o = {}) {
  const width = o.width || 10;
  const n = o.strands || 1;
  const cum = lengthsAlong(pts);
  if (cum[cum.length - 1] < 0.5) return;
  const strand = {
    r: rng(o.seed || 1, o.boil === 0 ? 0 : o.step || 0),
    n,
    width,
    color: o.color || INK,
    taper: o.taper || [1, 0.25],
    dry: o.dryBrush ?? 0.08,
    wobble: o.wobble ?? 0.15,
    dab: o.dab || Math.min(45, Math.max(14, width * 1.5)),
  };
  for (let i = 0; i < n; i++)
    drawStrand(ctx, pts, cum, { ...strand, off: n > 1 ? i / (n - 1) - 0.5 : 0 });
}

export function splatter(ctx, cx, cy, R, o = {}) {
  const color = o.color || INK;
  const fixed = rng(o.seed || 1, 0);
  const live = rng(o.seed || 1, (o.step || 0) + 1);
  const sz = o.size || 3;
  for (let i = 0; i < (o.dots ?? 10); i++) {
    const a = fixed() * 6.283;
    const d = Math.sqrt(fixed()) * R;
    const rad = sz * (0.4 + fixed());
    const show = live() >= (o.flicker ?? 0.3);
    if (show) {
      const x = cx + Math.cos(a) * d + (live() - 0.5) * sz;
      const y = cy + Math.sin(a) * d + (live() - 0.5) * sz;
      capsule(ctx, [x, y], [x + 0.5, y], rad * 2, color);
    }
  }
  for (let i = 0; i < (o.dashes ?? 6); i++) {
    const a = live() * 6.283;
    const d = R * (0.3 + live());
    const l = sz * (2 + 6 * live());
    const c = Math.cos(a);
    const s = Math.sin(a);
    capsule(
      ctx,
      [cx + c * d, cy + s * d],
      [cx + c * (d + l), cy + s * (d + l)],
      sz * (0.6 + live()),
      color,
    );
  }
}

export function dashedLine(ctx, [x1, y1], [x2, y2], o = {}) {
  const color = o.color || INK;
  const dash = o.dash || 9;
  const gap = o.gap || 6;
  const w = o.width || 2.5;
  const r = rng(o.seed || 1, o.step || 0);
  const L = Math.hypot(x2 - x1, y2 - y1);
  if (L < 1) return;
  const ux = (x2 - x1) / L;
  const uy = (y2 - y1) / L;
  for (const off of o.double ? [-o.double / 2, o.double / 2] : [0]) {
    for (let d = r() * (dash + gap); d < L; d += dash + gap + (r() - 0.5) * gap) {
      const l = dash * (0.6 + 0.8 * r());
      const j = (r() - 0.5) * w * 0.6 + off;
      const e = Math.min(L, d + l);
      capsule(
        ctx,
        [x1 + ux * d - uy * j, y1 + uy * d + ux * j],
        [x1 + ux * e - uy * j, y1 + uy * e + ux * j],
        w * (0.8 + 0.4 * r()),
        color,
      );
    }
  }
}

const grains = new Map();
export function paperGrain(ctx, w, h, o = {}) {
  const seed = o.seed || 999;
  const key = `${seed}:${w}x${h}`;
  const step = o.step || 0;
  if (!grains.has(key)) {
    const g = document.createElement("canvas");
    g.width = w + 64;
    g.height = h + 64;
    const gc = g.getContext("2d");
    const r = rng(seed);
    for (let i = 0; i < (w * h) / 66; i++) {
      gc.fillStyle = r() < 0.5 ? "rgba(20,18,17,0.10)" : "rgba(240,235,225,0.07)";
      gc.fillRect(r() * g.width, r() * g.height, 1 + r() * 2, 1 + r() * 2);
    }
    grains.set(key, g);
  }
  ctx.drawImage(grains.get(key), -((step * 37) % 64), -((step * 23) % 64));
}
