import { choose, type Four, f, hexToRgb, rgbToHex, type State } from "../lib.js";
import type { Stop } from "../sky.js";

export type Pt = readonly [number, number];

const st = (s: readonly Stop[]): string =>
  s
    .map(
      ([o, c, a]) =>
        `<stop offset="${o}" stop-color="${c}"${a === undefined ? "" : ` stop-opacity="${a}"`}/>`,
    )
    .join("");
export const lg = (id: string, [x1, y1, x2, y2]: Four, s: readonly Stop[], extra = ""): string =>
  `<linearGradient id="tv-${id}" x1="${x1}" y1="${y1}" x2="${x2}" y2="${y2}"${extra}>${st(s)}</linearGradient>`;
export const US = ' gradientUnits="userSpaceOnUse"';
export const rg = (id: string, s: readonly Stop[], extra = ""): string =>
  `<radialGradient id="tv-${id}"${extra}>${st(s)}</radialGradient>`;
export const u = (id: string): string => `url(#tv-${id})`;
export const o = (v: number): string => ` opacity="${Math.round(v * 1000) / 1000}"`;
export const fall = (c: string, a0: number, p: number): Stop[] =>
  [0, 0.25, 0.5, 0.75, 1].map((t) => [t, c, Math.round(a0 * (1 - t) ** p * 1000) / 1000] as const);
export const CS = ' color-interpolation-filters="sRGB"';

export const GX = 1137;
export const GY = 432;
export const GW = 141;
export const GH = 106;

export const add = (base: string, light: string, t: number): string => {
  const [dr, dg, db] = hexToRgb(light);
  const [r, g, b] = hexToRgb(base);
  return rgbToHex([r + dr * t, g + dg * t, b + db * t]);
};

export const HM = "matrix(1.12 0 0 1.12 -158 -44)";
export const C_BODY =
  "M1184 425C1180 410 1184 392 1198 386C1212 381 1228 380 1240 382L1270 396C1279 402 1282 413 1281 425Z";
export const C_HEAD =
  "M1240.6 390C1240.4 381.5 1248.6 376.6 1259 376.6C1269.4 376.6 1277.6 381.5 1277.4 390C1278.6 394.5 1277.4 399.5 1273.4 403.2C1268.6 407.6 1249.4 407.6 1244.6 403.2C1240.6 399.5 1239.4 394.5 1240.6 390Z";
export const LV_GLASS =
  "M1368.6 555C1366 549 1364 543 1364.2 537C1365 523 1368.5 507 1370.6 494L1381.4 494C1383.5 507 1387 523 1387.8 537C1388 543 1386 549 1383.4 555Z";

const SCREENS = {
  off: { light: "#3c4ca8", gain: 0, glass: u("gl"), bloomFill: "none" },
  blue: { light: "#2a48e8", gain: 1, glass: u("gl"), bloomFill: "#3354f2" },
  tape: { light: "#6a5c8e", gain: 0.6, glass: "#1c2030", bloomFill: "#a88aa0" },
  game: { light: "#3c4ca8", gain: 0.35, glass: u("gb"), bloomFill: "#5a68d0" },
} as const;

export const paint = (state: State) => {
  const L = state.light;
  const k = choose(L);
  const scr = state.tv ? (state.tape ? "tape" : state.console ? "game" : "blue") : "off";
  const on = scr !== "off";
  const { light: lc, gain: ga, glass, bloomFill } = SCREENS[scr];
  const la = k(ga, 0);
  const PC = "#a050f0";
  const pa = state.lava ? k(1, 0.45) : 0;
  const fur = ([c0, c1, c2]: readonly [string, string, string], r: number): Stop[] => [
    [0, add(c0, lc, r * la * 0.03)],
    [0.5, add(c1, lc, r * la * 0.08)],
    [1, add(c2, lc, r * la * 0.26)],
  ];

  const tabD = k("#08080b", "#2a2119");
  const tail = (d: string, w: number, e = d): string =>
    `<path d="${d}" stroke="${add(k("#0d0d11", "#5a4a3b"), lc, 0.1 * la)}" stroke-width="${w}" stroke-linecap="round" fill="none"/>` +
    k(
      "",
      `<path d="${e}" stroke="${tabD}" stroke-width="${w + 0.1}" stroke-dasharray="2.6 3.4" fill="none" opacity=".22"/>` +
        `<path d="${e}" stroke="#a89c88" stroke-width="${f(w * 0.3)}" fill="none" opacity=".22" transform="translate(-1 -.6)"/>`,
    ) +
    (la
      ? `<path d="${e}" stroke="${lc}" stroke-width="${f(w * 0.3)}" fill="none"${o(0.22 * la)} transform="translate(1.8 .4)"/>`
      : "");
  return { L, PC, bloomFill, fur, ga, glass, k, la, lc, on, pa, scr, state, tabD, tail };
};

export type Paint = ReturnType<typeof paint>;
