export type Look = { sun: number; weather: number };
export type Stop = readonly [number, string, number?];

export type Part = {
  style?: string;
  defs?: string;
  under?: string;
  body?: string;
  over?: string;
};

export function joinParts(parts: readonly Part[]): Required<Part> {
  const join = (field: keyof Part): string => parts.map((part) => part[field] ?? "").join("");
  return {
    style: join("style"),
    defs: join("defs"),
    under: join("under"),
    body: join("body"),
    over: join("over"),
  };
}

export type Choose = <X>(dark: X, light: X) => X;

export const choose =
  (isLight: boolean): Choose =>
  (dark, light) =>
    isLight ? light : dark;

export const VP = { x: 800, y: 500 };
export const U = 7.8;
export const FLOOR_Y = 850;
export const CEILING_Y = 101;

export function proj(x: number, y: number, s: number): [number, number] {
  return [VP.x + (x - VP.x) * s, VP.y + (y - VP.y) * s];
}

export function toWall(x: number, y: number, s: number): [number, number] {
  return [VP.x + (x - VP.x) / s, VP.y + (y - VP.y) / s];
}

export function unit(n: number, salt: number): number {
  const x = Math.sin(n * 127.1 + salt * 311.7) * 43758.5453;
  return x - Math.floor(x);
}

export function f(v: number): string {
  return String(Math.round(v * 10) / 10);
}

export function pts(points: readonly (readonly [number, number])[]): string {
  return points.map(([x, y]) => `${f(x)},${f(y)}`).join(" ");
}

export const fShort = (v: number): string => f(v).replace(/^(-?)0\./, "$1.");

export const num2 = (v: number): string => String(Math.round(v * 100) / 100).replace(/^0\./, ".");

export const stops = (list: readonly Stop[]): string =>
  list
    .map(
      ([o, c, a]) =>
        `<stop offset="${num2(o)}" stop-color="${c}"${a === undefined ? "" : ` stop-opacity="${num2(a)}"`}/>`,
    )
    .join("");

export type Four = readonly [number, number, number, number];
export type Three = readonly [number, number, number];

export const rect = ([x, y, w, h]: Four, fill: string, extra = ""): string =>
  `<rect x="${f(x)}" y="${f(y)}" width="${f(w)}" height="${f(h)}" fill="${fill}"${extra}/>`;
export const ell = ([cx, cy, rx, ry]: Four, fill: string, extra = ""): string =>
  `<ellipse cx="${f(cx)}" cy="${f(cy)}" rx="${f(rx)}" ry="${f(ry)}" fill="${fill}"${extra}/>`;
export const poly = (p: readonly (readonly [number, number])[], fill: string, extra = ""): string =>
  `<polygon points="${pts(p)}" fill="${fill}"${extra}/>`;
export const path = (d: string, fill: string, extra = ""): string =>
  `<path d="${d}" fill="${fill}"${extra}/>`;

type Rgb = readonly [number, number, number];
export function hexToRgb(c: string): Rgb {
  const byte = (i: number): number => Number.parseInt(c.slice(i, i + 2), 16);
  return [byte(1), byte(3), byte(5)];
}
export const rgbToHex = (v: Rgb): string =>
  "#" +
  v
    .map((x) =>
      Math.max(0, Math.min(255, Math.round(x)))
        .toString(16)
        .padStart(2, "0"),
    )
    .join("");

export type State = {
  tv: boolean;
  tape: boolean;
  console: boolean;
  pc: boolean;
  light: boolean;
  lamp: boolean;
  lava: boolean;
  posters: "plain";
  titles?: Titles;
  underShader?: true;
  look?: Look;
};

export type Titles = { console?: string; tape?: string; pennant?: string; "pennant-top"?: string };

export function esc(text: string): string {
  return text
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;");
}

export const DEFAULT_STATE: State = {
  tv: true,
  tape: false,
  console: false,
  pc: true,
  light: false,
  lamp: false,
  lava: false,
  posters: "plain",
};

export const HITS: Record<string, Four> = {
  tv: [1125, 425, 166, 122],
  tape: [1125, 562, 166, 46],
  console: [1298, 490, 38, 118],
  pc: [195, 500, 150, 145],
  light: [1398, 468, 34, 50],
  lamp: [498, 530, 58, 70],
  spine: [1337, 533, 20, 69],
  lava: [1358, 470, 39, 136],
  cat: [1135, 360, 155, 62],
};
