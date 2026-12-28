import { budgetFile } from "../../scripts/lib/pipeline-libraries.mjs";

export const RATE_LIMITS = budgetFile("rate-limits.json");
export const rateGuard = await import(budgetFile("rate-guard.mjs"));
export const {
  apiLimits,
  apiLimitsOrBuiltIn,
  countRequests,
  createRateLimitLatch,
  FILE_ONLY_FIELDS,
  rateLimitLatch,
  RateLimitStop,
  recordFailure,
  SERVER_RETRY_BUDGET_MS,
  WAIT_BUDGET_SECONDS,
  waitBudgetMs,
} = rateGuard;
