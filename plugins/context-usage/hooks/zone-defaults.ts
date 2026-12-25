export type TokenBandRow = { light_max_tokens: number; moderate_max_tokens: number };

export type ZoneDefaults = {
  light_max_used_percentage: number;
  moderate_max_used_percentage: number;
  token_bands: Readonly<Record<string, Readonly<TokenBandRow>>>;
  staleness_seconds: number;
  staleness_max_seconds: number;
  approach_margin: number;
};

export const ZONE_DEFAULTS: Readonly<ZoneDefaults> = Object.freeze({
  light_max_used_percentage: 50,
  moderate_max_used_percentage: 75,
  token_bands: Object.freeze({
    "200000": Object.freeze({ light_max_tokens: 100_000, moderate_max_tokens: 150_000 }),
    "1000000": Object.freeze({ light_max_tokens: 128_000, moderate_max_tokens: 500_000 }),
  }),
  staleness_seconds: 600,
  staleness_max_seconds: 86_400,
  approach_margin: 5,
});

export const TOKEN_SEMANTICS_MIN_VERSION = "2.1.132";
