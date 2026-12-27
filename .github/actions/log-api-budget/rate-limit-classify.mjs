import { poolOf } from "./rate-limits.mjs";

export const SIGNALS = Object.freeze({
  statuses: Object.freeze([403, 429]),
  message: /rate limit|abuse detection/i,
  secondary: /secondary rate limit|abuse detection/i,
  graphqlErrorType: "RATE_LIMITED",
  fallbackSeconds: 60,
  primaryFallbackSeconds: 3600,
});

export const MAX_RESET = 999_999_999_999;

export const headerReader = (headers) =>
  typeof headers?.get === "function" ? (name) => headers.get(name) : (name) => headers?.[name];

export const intHeader = (get, name) => {
  const value = String(get(name) ?? "");
  return /^\d{1,12}$/.test(value) ? Number(value) : null;
};

export const parseBody = (body) => {
  if (typeof body !== "string") {
    return body;
  }
  try {
    return JSON.parse(body);
  } catch {
    return null;
  }
};

function readSignals({ url, status, body }, remaining, secondaryOn429) {
  const graphqlPool = poolOf(url) === "graphql";
  const parsed = parseBody(body);
  const errors = Array.isArray(parsed?.errors) ? parsed.errors : [];
  const texts = [parsed, ...(graphqlPool ? errors : [])].map((source) =>
    String(source?.message ?? ""),
  );
  const flagged = SIGNALS.statuses.includes(status) || graphqlPool;
  const says = (pattern) => flagged && texts.some((text) => pattern.test(text));
  const tooMany = status === 429;
  return {
    message: says(SIGNALS.message),
    graphql: errors.some((error) => error?.type === SIGNALS.graphqlErrorType),
    tooMany,
    secondary: says(SIGNALS.secondary) || (secondaryOn429 && tooMany && remaining !== 0),
  };
}

function resetAt({ retryAfter, reset, secondary, now }) {
  const nowSeconds = Math.floor(now / 1000);
  const retryAt = retryAfter > 0 ? Math.ceil(now / 1000) + retryAfter : nowSeconds;
  const [best] = [
    [retryAfter === null ? null : retryAt, "retry-after"],
    [reset, "x-ratelimit-reset"],
  ]
    .filter(([at]) => at !== null)
    .sort(([a], [b]) => b - a);
  if (best?.[0] > nowSeconds) return best;
  const hold = best || secondary ? SIGNALS.fallbackSeconds : SIGNALS.primaryFallbackSeconds;
  return [nowSeconds + hold, "fallback"];
}

export function classify(
  { url, status, headers, body },
  {
    now = Date.now(),
    readFloor = null,
    stopFloor = null,
    floorGraceMs = 0,
    secondaryOn429 = false,
  } = {},
) {
  const get = headerReader(headers);
  const [remaining, limit, reset] = ["remaining", "limit", "reset"].map((name) =>
    intHeader(get, `x-ratelimit-${name}`),
  );
  const retryAfter = intHeader(get, "retry-after");
  const { message, graphql, tooMany, secondary } = readSignals(
    { url, status, body },
    remaining,
    secondaryOn429,
  );
  const measured = limit > 0 && remaining !== null;
  const floored =
    stopFloor !== null &&
    measured &&
    reset !== null &&
    reset * 1000 > now + floorGraceMs &&
    remaining <= stopFloor * limit;
  const spent = remaining === 0 || floored;
  const latched = spent || retryAfter !== null || message || graphql || tooMany;
  const low = readFloor !== null && measured && remaining < readFloor * limit;
  if (!latched) {
    return { latched, low, reset_source: null, reset: null, pool: null };
  }
  const [at, source] = resetAt({
    retryAfter,
    reset: spent ? reset : null,
    secondary,
    now,
  });
  const resource = String(get("x-ratelimit-resource") ?? "");
  const every = retryAfter !== null || secondary || ((message || tooMany) && remaining !== 0);
  const named = /^[a-z_]+$/.test(resource) ? resource : poolOf(url);
  return {
    latched,
    low,
    reset_source: source,
    reset: Math.min(at, MAX_RESET),
    pool: every ? "*" : named,
  };
}

export const resetLabel = (seconds) => new Date(seconds * 1000).toISOString().replace(".000Z", "Z");

export const RESEND = Symbol.for("rate-guard.resend");

export async function refusedForLimit(response) {
  if (SIGNALS.statuses.includes(response.status)) {
    return true;
  }
  try {
    const errors = JSON.parse(await response.clone().text())?.errors;
    return (
      Array.isArray(errors) && errors.some((error) => error?.type === SIGNALS.graphqlErrorType)
    );
  } catch {
    return false;
  }
}
