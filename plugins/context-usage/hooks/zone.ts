import { TOKEN_SEMANTICS_MIN_VERSION, ZONE_DEFAULTS } from "./zone-defaults.js";

export type Word = "light" | "moderate" | "heavy" | "unknown";
export type Zone = Exclude<Word, "unknown">;
export type Bands = { light: number; moderate: number; tokens: [number, number, number][] };

const defaultBands = (): Bands => ({
  light: ZONE_DEFAULTS.light_max_used_percentage,
  moderate: ZONE_DEFAULTS.moderate_max_used_percentage,
  tokens: Object.entries(ZONE_DEFAULTS.token_bands)
    .map(
      ([key, row]) =>
        [Number(key), row.light_max_tokens, row.moderate_max_tokens] as [number, number, number],
    )
    .sort((x, y) => x[0] - y[0]),
});
export const RANK: Record<Zone, number> = { light: 0, moderate: 1, heavy: 2 };
export const ZONES = ["light", "moderate", "heavy"] as const;

type Json = Record<string, unknown>;
export const isObject = (v: unknown): v is Json =>
  typeof v === "object" && v !== null && !Array.isArray(v);
const isNumber = (v: unknown): v is number => typeof v === "number" && Number.isFinite(v);
const orNull = (v: unknown) => (v === undefined || v === null || Object.is(v, false) ? null : v);

const parse = (text: string): { ok: true; value: unknown } | { ok: false } => {
  try {
    return { ok: true, value: JSON.parse(text) };
  } catch {
    return { ok: false };
  }
};

const KNOWN_KEYS = ["token_bands", "actions", "approach_margin", "thresholds", "staleness_seconds"];

export const alias = (o: Json, next: string, old: string): Json => {
  const { [old]: was, ...rest } = o;
  return orNull(rest[next]) === null && orNull(was) !== null ? { ...rest, [next]: was } : rest;
};

const normalize = (z: unknown): unknown => {
  if (!isObject(z)) return z;
  const o = alias(
    alias(z, "light_max_used_percentage", "smart_max_used_percentage"),
    "moderate_max_used_percentage",
    "acceptable_max_used_percentage",
  );
  const tb = orNull(o.token_bands);
  if (!isObject(tb)) return o;
  const rows = Object.entries(tb).map(([k, v]) => [
    k,
    isObject(v)
      ? alias(
          alias(v, "light_max_tokens", "smart_max_tokens"),
          "moderate_max_tokens",
          "acceptable_max_tokens",
        )
      : v,
  ]);
  return { ...o, token_bands: Object.fromEntries(rows) };
};

type Percents = Pick<Bands, "light" | "moderate">;

// Invariant: in both readers undefined means not given, and null means given and not valid.
const readPercents = (z: unknown): Percents | null | undefined => {
  if (!isObject(z)) return null;
  const light = orNull(z.light_max_used_percentage);
  const moderate = orNull(z.moderate_max_used_percentage);
  if (isNumber(light) && isNumber(moderate) && light > 0 && light < moderate && moderate <= 100)
    return { light, moderate };
  const isAbsent =
    light === null && moderate === null && Object.keys(z).every((k) => KNOWN_KEYS.includes(k));
  return isAbsent ? undefined : null;
};

const readTokenRow = ([key, v]: [string, unknown]): [number, number, number] | undefined => {
  if (!/^[0-9]+$/.test(key) || !isObject(v)) return undefined;
  const light = orNull(v.light_max_tokens);
  const moderate = orNull(v.moderate_max_tokens);
  const isValid =
    isNumber(light) &&
    isNumber(moderate) &&
    light > 0 &&
    light < moderate &&
    moderate <= Number(key);
  return isValid ? [Number(key), light, moderate] : undefined;
};

const readTokenRows = (z: unknown): Bands["tokens"] | null | undefined => {
  const given = isObject(z) ? orNull(z.token_bands) : null;
  if (given === null) return undefined;
  const entries = isObject(given) ? Object.entries(given) : [];
  const rows = entries.map(readTokenRow).filter((row) => row !== undefined);
  const isValid = entries.length > 0 && rows.length === entries.length;
  return isValid ? rows.sort((x, y) => x[0] - y[0]) : null;
};

export const readBands = (
  zones: string | null,
): { bands: Bands; notices: string[]; root: Json } => {
  if (zones === null) return { bands: defaultBands(), notices: [], root: {} };
  const parsed = parse(zones);
  if (!parsed.ok) return { bands: defaultBands(), notices: ["percent", "token_bands"], root: {} };
  const z = normalize(parsed.value);
  const percents = readPercents(z);
  const tokens = readTokenRows(z);
  const notices: string[] = [];
  if (percents === null) notices.push("percent");
  if (tokens === null) notices.push("token_bands");
  const bands = { ...defaultBands(), ...percents };
  return { bands: tokens ? { ...bands, tokens } : bands, notices, root: isObject(z) ? z : {} };
};

const versionAtLeast = (candidate: string, min: string) => {
  if (!/^[0-9]+(\.[0-9]+)*$/.test(candidate)) return false;
  const c = candidate.split(".").map(Number);
  const m = min.split(".").map(Number);
  const n = Math.max(c.length, m.length);
  for (let i = 0; i < n; i += 1) {
    const x = c[i] ?? 0;
    const y = m[i] ?? 0;
    if (x !== y) return x > y;
  }
  return true;
};

const band = (value: number, light: number, moderate: number): Zone =>
  value <= light ? "light" : value <= moderate ? "moderate" : "heavy";
export const worse = (a: Zone, b: Zone): Zone => (RANK[a] >= RANK[b] ? a : b);

export type Edges = { light: number; moderate: number; clampedToThreshold: boolean };
export type TokenShape = { used: number; size: number; light: number; moderate: number };

const usableThreshold = (threshold: unknown, size: number): number | undefined =>
  isNumber(threshold) && threshold > 1 && threshold <= size ? threshold : undefined;

export const effectiveEdges = (
  bands: Bands,
  size: unknown,
  basis: unknown,
  threshold?: unknown,
): Edges | undefined => {
  if (!isNumber(basis) || basis <= 0) return undefined;
  const full = isNumber(size) && size > 0 ? size : basis;
  const row = bands.tokens.filter(([cls]) => cls <= full).at(-1);
  const edge = (pct: number, cap: number | undefined) =>
    Math.min(cap ?? Number.POSITIVE_INFINITY, Math.floor((pct * basis) / 100));
  const light = edge(bands.light, row?.[1]);
  const moderate = edge(bands.moderate, row?.[2]);
  const t = usableThreshold(threshold, full);
  if (t === undefined) return { light, moderate, clampedToThreshold: false };
  const cap = t - 1;
  return {
    light: Math.min(light, cap),
    moderate: Math.min(moderate, cap),
    clampedToThreshold: light > cap || moderate > cap,
  };
};

export const tokenShape = (
  w: Json,
  cliVersion: unknown,
  bands: Bands,
  basis: unknown,
  threshold?: unknown,
): TokenShape | undefined => {
  const input = orNull(w.total_input_tokens);
  const output = orNull(w.total_output_tokens);
  const size = orNull(w.context_window_size);
  if (
    !(
      isNumber(input) &&
      input >= 0 &&
      isNumber(output) &&
      output >= 0 &&
      isNumber(size) &&
      size > 0
    ) ||
    !versionAtLeast(typeof cliVersion === "string" ? cliVersion : "", TOKEN_SEMANTICS_MIN_VERSION)
  )
    return undefined;
  const used = input + output;
  const edges = effectiveEdges(bands, size, basis, threshold);
  return used <= size && edges !== undefined
    ? { used, size, light: edges.light, moderate: edges.moderate }
    : undefined;
};

export const basisOf = (w: Json): number | undefined => {
  const size = orNull(w.context_window_size);
  if (!isNumber(size) || size <= 0) return undefined;
  return compactWindowOf(size, orNull(w.auto_compact_window) as number | undefined) ?? size;
};

export const zoneOfWindow = (w: Json, cliVersion: unknown, bands: Bands): Zone | undefined => {
  const p = orNull(w.used_percentage);
  const pz = isNumber(p) && p >= 0 && p <= 100 ? band(p, bands.light, bands.moderate) : undefined;
  const t = tokenShape(w, cliVersion, bands, basisOf(w), orNull(w.auto_compact_threshold));
  const tz = t && band(t.used, t.light, t.moderate);
  return pz && tz ? worse(pz, tz) : (pz ?? tz);
};

export const compactWindowOf = (window: number, raw: number | undefined): number | undefined =>
  isNumber(raw) && raw > 0 && raw <= window ? raw : undefined;

export type BasisSource = "auto_compact" | "full_window" | "fallback";

export const basisFrom = (
  window: number,
  breakdown: { rawMaxTokens?: unknown; isAutoCompactEnabled?: unknown } | undefined,
): { compactWindow: number | undefined; basis_source: BasisSource } => {
  if (Object.is(breakdown?.isAutoCompactEnabled, false))
    return { compactWindow: compactWindowOf(window, window), basis_source: "full_window" };
  const raw = compactWindowOf(window, breakdown?.rawMaxTokens as number | undefined);
  return raw === undefined
    ? { compactWindow: undefined, basis_source: "fallback" }
    : { compactWindow: raw, basis_source: "auto_compact" };
};

export const usedPercent = (
  tokens: number | undefined,
  window: number,
  compactWindow: number | undefined,
): number | undefined => {
  const basis = compactWindowOf(window, compactWindow) ?? window;
  return isNumber(tokens) && tokens >= 0 && basis > 0
    ? Math.min(100, Math.round((tokens * 100) / basis))
    : undefined;
};
