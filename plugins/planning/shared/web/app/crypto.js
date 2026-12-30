export const SHOWN_MAX = 512 * 1024;
export const AVATAR_MAX = 256 * 1024;
export const AVATAR_EDGE = 256;

export function dataBytes(url) {
  return Uint8Array.from(atob(url.slice(url.indexOf(",") + 1)), (c) => c.charCodeAt(0));
}

export const sizeTxt = (n) =>
  n >= 1073741824
    ? (n / 1073741824).toFixed(1) + " GB"
    : n >= 1048576
      ? (n / 1048576).toFixed(n >= 104857600 ? 0 : 1) + " MB"
      : n >= 1024
        ? Math.round(n / 1024) + " KB"
        : n + " B";

export function stem(name) {
  return name.replace(/\.[^.]*$/, "");
}

const LOOP_ID = [..."NETSCAPE2.0"].map((c) => c.charCodeAt(0));

export function gifWalk(b) {
  if (!/^GIF8[79]a$/.test(String.fromCharCode(...b.subarray(0, 6)))) return null;
  const table = (flags) => (flags & 0x80 ? 3 << ((flags & 7) + 1) : 0);
  const subs = (j) => {
    while (j < b.length && b[j]) j += b[j] + 1;
    return j + 1;
  };
  let i = 13 + table(b[10]);
  let frames = 0;
  const parts = [b.subarray(0, i)];
  while (i < b.length) {
    const at = i;
    if (b[i] === 0x3b) return { frames, whole: true, parts: [...parts, b.subarray(i, i + 1)] };
    if (b[i] === 0x2c) {
      frames++;
      i = subs(i + 11 + table(b[i + 9]));
    } else if (b[i] === 0x21) {
      i = subs(i + 2);
      const [label, size] = [b[at + 1], b[at + 2]];
      if (label === 0xf9 && size === 4)
        parts.push(Uint8Array.of(0x21, 0xf9, 4, ...b.subarray(at + 3, at + 7), 0));
      else if (
        label === 0xff &&
        size === 11 &&
        /^(NETSCAPE2\.0|ANIMEXTS1\.0)$/.test(String.fromCharCode(...b.subarray(at + 3, at + 14))) &&
        b[at + 14] === 3 &&
        b[at + 15] === 1
      )
        parts.push(Uint8Array.of(0x21, 0xff, 11, ...LOOP_ID, 3, 1, b[at + 16], b[at + 17], 0));
      continue;
    } else break;
    parts.push(b.subarray(at, Math.min(i, b.length)));
  }
  return { frames, whole: false, parts };
}

export function gifToggle(b, img, src, still) {
  const set = (on) => {
    img.src = on ? src : still;
    b.textContent = on ? "Stop GIF" : "Play GIF";
    b._on = on;
  };
  b.onclick = (e) => {
    e.stopPropagation();
    set(!b._on);
  };
  set(false);
  return b;
}

export function sha256() {
  const K = [];
  const H = [];
  const isC = {};
  for (let c = 2, n = 0; n < 64; c++)
    if (!isC[c]) {
      for (let i = 0; i < 313; i += c) isC[i] = c;
      if (n < 8) H[n] = (Math.pow(c, 0.5) * 4294967296) | 0;
      K[n++] = (Math.pow(c, 1 / 3) * 4294967296) | 0;
    }
  const h = Int32Array.from(H);
  const w = new Int32Array(64);
  const buf = new Uint8Array(64);
  let fill = 0;
  let total = 0;
  const rot = (x, n) => (x >>> n) | (x << (32 - n));
  const block = (b, o) => {
    for (let j = 0; j < 16; j++)
      w[j] =
        (b[o + 4 * j] << 24) |
        (b[o + 4 * j + 1] << 16) |
        (b[o + 4 * j + 2] << 8) |
        b[o + 4 * j + 3];
    for (let j = 16; j < 64; j++) {
      const a = w[j - 15];
      const c = w[j - 2];
      w[j] =
        (w[j - 16] +
          (rot(a, 7) ^ rot(a, 18) ^ (a >>> 3)) +
          w[j - 7] +
          (rot(c, 17) ^ rot(c, 19) ^ (c >>> 10))) |
        0;
    }
    let [a, b2, c, d, e, f, g, hh] = h;
    for (let j = 0; j < 64; j++) {
      const t1 =
        (hh + (rot(e, 6) ^ rot(e, 11) ^ rot(e, 25)) + ((e & f) ^ (~e & g)) + K[j] + w[j]) | 0;
      const t2 = ((rot(a, 2) ^ rot(a, 13) ^ rot(a, 22)) + ((a & b2) ^ (a & c) ^ (b2 & c))) | 0;
      hh = g;
      g = f;
      f = e;
      e = (d + t1) | 0;
      d = c;
      c = b2;
      b2 = a;
      a = (t1 + t2) | 0;
    }
    h[0] += a;
    h[1] += b2;
    h[2] += c;
    h[3] += d;
    h[4] += e;
    h[5] += f;
    h[6] += g;
    h[7] += hh;
  };
  return {
    update(d) {
      total += d.length;
      let i = 0;
      if (fill) {
        const n = Math.min(64 - fill, d.length);
        buf.set(d.subarray(0, n), fill);
        fill += n;
        i = n;
        if (fill === 64) {
          block(buf, 0);
          fill = 0;
        }
      }
      for (; i + 64 <= d.length; i += 64) block(d, i);
      if (i < d.length) {
        buf.set(d.subarray(i), 0);
        fill = d.length - i;
      }
    },
    hex() {
      const bitsHi = Math.floor(total / 0x20000000);
      const bitsLo = (total * 8) >>> 0;
      const pad = new Uint8Array((fill < 56 ? 56 : 120) - fill + 8);
      pad[0] = 0x80;
      const dv = new DataView(pad.buffer);
      dv.setUint32(pad.length - 8, bitsHi);
      dv.setUint32(pad.length - 4, bitsLo);
      this.update(pad);
      return [...h].map((x) => (x >>> 0).toString(16).padStart(8, "0")).join("");
    },
  };
}

export async function pieceSha(buf) {
  if (crypto?.subtle) {
    try {
      return [...new Uint8Array(await crypto.subtle.digest("SHA-256", buf))]
        .map((b) => b.toString(16).padStart(2, "0"))
        .join("");
    } catch {}
  }
  const s = sha256();
  s.update(buf);
  return s.hex();
}

async function scaledCanvas(file, edge, square = false) {
  const bmp = await createImageBitmap(file);
  const side = Math.min(bmp.width, bmp.height);
  const [sw, sh] = square ? [side, side] : [bmp.width, bmp.height];
  const k = Math.min(1, edge / Math.max(sw, sh));
  const c = document.createElement("canvas");
  c.width = Math.max(1, Math.round(sw * k));
  c.height = Math.max(1, Math.round(sh * k));
  c.getContext("2d").drawImage(
    bmp,
    (bmp.width - sw) / 2,
    (bmp.height - sh) / 2,
    sw,
    sh,
    0,
    0,
    c.width,
    c.height,
  );
  bmp.close?.();
  return c;
}

export async function makeThumb(file) {
  try {
    const c = await scaledCanvas(file, 240);
    for (const q of [0.8, 0.6, 0.4, 0.25]) {
      const u = c.toDataURL("image/jpeg", q);
      if (u.length <= 60000) return u;
    }
  } catch {}
  return "";
}

export async function shrinkShot(file, edge = 1600, max = SHOWN_MAX, square = false) {
  const c = await scaledCanvas(file, edge, square);
  for (const [type, q] of [
    ["image/webp", 0.85],
    ["image/webp", 0.6],
    ["image/jpeg", 0.7],
    ["image/jpeg", 0.45],
    ["image/jpeg", 0.3],
  ]) {
    const url = c.toDataURL(type, q);
    const head = `data:${type};base64,`;
    if (url.startsWith(head) && ((url.length - head.length) * 3) / 4 <= max)
      return { url, w: c.width, h: c.height };
  }
  throw new Error("too large");
}

export const failObj = (msg) => Object.assign(new Error(msg), { error: msg });

export async function redrawn(file, avatar = false) {
  const shot = await (avatar
    ? shrinkShot(file, AVATAR_EDGE, AVATAR_MAX, true)
    : shrinkShot(file)
  ).catch(() => {
    throw failObj(`${file.name} could not be read as a picture.`);
  });
  const type = shot.url.slice(5, shot.url.indexOf(";"));
  return new File(
    [dataBytes(shot.url)],
    `${stem(file.name)}.${type === "image/webp" ? "webp" : "jpg"}`,
    { type },
  );
}

export async function bareGif(file) {
  const g = gifWalk(new Uint8Array(await file.arrayBuffer()));
  if (!g?.whole) throw failObj(`${file.name} could not be read as a GIF.`);
  const out = new File(g.parts, `${stem(file.name)}.gif`, { type: "image/gif" });
  if (out.size > SHOWN_MAX)
    throw failObj(`${file.name} is ${sizeTxt(out.size)}. A GIF shows in place up to 512 KB.`);
  return out;
}
