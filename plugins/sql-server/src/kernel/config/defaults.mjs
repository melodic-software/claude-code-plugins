export const DEFAULT_LIMITS = Object.freeze({ requestTimeoutMs: 30_000, lockTimeoutMs: 5_000, rowCap: 1_000 });
export const POOL_MAX = 2;
export const IDLE_TIMEOUT_MS = 120_000;
export const MAX_LIFETIME_MS = 300_000;
export const CONNECT_TIMEOUT_MS = 15_000;
export const ENCRYPT = 'mandatory';
export const ISOLATION_LEVEL = 'READ COMMITTED';
export const DEADLOCK_PRIORITY = 'LOW';
export const MAX_RESULT_CHARS = 50_000;
export const RETRY_MAX_RETRIES = 1;
export const RETRY_BASE_DELAY_MS = 5_000;
export const RETRY_MAX_DELAY_MS = 60_000;
export const BREAKER_FAILURE_THRESHOLD = 5;
export const BREAKER_BREAK_MS = 30_000;
export const BREAKER_MAX_BREAK_MS = 300_000;
export const SECRET_COMMAND_TIMEOUT_MS = 8_000;
export const SECRET_COMMAND_MAX_STDOUT_BYTES = 65_536;
export const SECRET_CACHE_ACL_TIMEOUT_MS = 20_000;
export const PREVIEW_TOKEN_LIFETIME_MS = 600_000;
export const SCRIPT_MAX_BYTES = 262_144;
export const SCRIPT_TOKEN_LIFETIME_MS = 600_000;
export const SCRIPT_BATCH_TIMEOUT_MS = 15_000;
export const SCRIPT_TOTAL_MS = 60_000;
export const SCRIPT_LOCK_TIMEOUT_MS = 3_000;
export const BEFORE_IMAGE_RETENTION_DAYS = 30;

/** An unset lockTimeoutMs stays below a short requestTimeoutMs (half of it), so a lock wait can still end as lock-timeout. */
export const withDefaultLimits = (limits) => {
  const merged = { ...DEFAULT_LIMITS, ...limits };
  if (limits?.lockTimeoutMs === undefined) {
    merged.lockTimeoutMs = Math.min(DEFAULT_LIMITS.lockTimeoutMs, Math.floor(merged.requestTimeoutMs / 2));
  }
  return merged;
};

/**
 * A bound environment's script settings, its own values over the server defaults; mode is off
 * when the environment sets no scripts block.
 *
 * @param {import('./registration.mjs').BoundEnvironment} binding
 */
export function scriptSettings(binding) {
  const scripts = binding.scripts ?? {};
  return Object.freeze({
    mode: scripts.mode ?? 'off',
    maxBytes: scripts.maxBytes ?? SCRIPT_MAX_BYTES,
    limits: Object.freeze({
      batchTimeoutMs: SCRIPT_BATCH_TIMEOUT_MS,
      totalMs: SCRIPT_TOTAL_MS,
      lockTimeoutMs: SCRIPT_LOCK_TIMEOUT_MS,
      ...scripts.limits,
    }),
  });
}

/**
 * The per-call settings of a bound environment's write tier: write.limits over its read limits,
 * the server defaults filling the rest, so an unset write limit is the read one.
 *
 * @param {import('./registration.mjs').BoundEnvironment} binding
 */
export const writeSettings = (binding) => effectiveSettings({ ...binding, limits: { ...binding.limits, ...binding.write?.limits } });

/**
 * Every per-call setting of a bound environment, its own values over the server defaults.
 * Filled at use, never written into the binding.
 *
 * @param {import('./registration.mjs').BoundEnvironment} binding
 */
export function effectiveSettings(binding) {
  const connection = {
    encrypt: ENCRYPT,
    trustServerCertificate: false,
    connectTimeoutMs: CONNECT_TIMEOUT_MS,
    poolMax: POOL_MAX,
    idleTimeoutMs: IDLE_TIMEOUT_MS,
    maxLifetimeMs: MAX_LIFETIME_MS,
    ...binding.connection,
  };
  const limits = { deadlockPriority: DEADLOCK_PRIORITY, maxResultChars: MAX_RESULT_CHARS, ...withDefaultLimits(binding.limits) };
  limits.wallClockMs ??= limits.requestTimeoutMs + connection.connectTimeoutMs;
  return Object.freeze({
    connection: Object.freeze(connection),
    limits: Object.freeze(limits),
    retry: Object.freeze({ maxRetries: RETRY_MAX_RETRIES, baseDelayMs: RETRY_BASE_DELAY_MS, maxDelayMs: RETRY_MAX_DELAY_MS, ...binding.retry }),
    breaker: Object.freeze({
      failureThreshold: BREAKER_FAILURE_THRESHOLD,
      breakMs: BREAKER_BREAK_MS,
      maxBreakMs: BREAKER_MAX_BREAK_MS,
      ...binding.breaker,
    }),
  });
}
