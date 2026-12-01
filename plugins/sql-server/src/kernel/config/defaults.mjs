export const DEFAULT_LIMITS = Object.freeze({ requestTimeoutMs: 30_000, lockTimeoutMs: 5_000, rowCap: 1_000 });
export const POOL_MAX = 2;
export const IDLE_TIMEOUT_MS = 30_000;
export const ISOLATION_LEVEL = 'READ COMMITTED';

export const withDefaultLimits = (limits) => ({ ...DEFAULT_LIMITS, ...limits });
