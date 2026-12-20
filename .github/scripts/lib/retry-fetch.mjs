import { recordFailure } from "../../actions/log-api-budget/rate-guard.mjs";
import { errorLabel, isGraphQLRead, networkFailure, retryRequest } from "./retry-core.mjs";

const RETRY_CAPS_MS = [4000, 8000];
const RATE_WAIT_BUDGET_MS = 60_000;

export { errorLabel, isGraphQLRead, networkFailure as networkError, recordFailure };

/**
 * Wraps a fetch with the shared retry core using retryFetch's policy:
 * up to 2 retries (caps 4 s, 8 s), inline rate-limit waiting up to 60 s when
 * the underlying fetch is not already counted by rate-guard, and final failure
 * recording to lane-run-report/api-failures.jsonl.
 */
export function retryFetch(fetchImpl, options = {}) {
  const { sleep, random, log, now, failureDir } = options;
  return retryRequest(fetchImpl, {
    delaysMs: RETRY_CAPS_MS,
    rateWaitBudgetMs: RATE_WAIT_BUDGET_MS,
    recordFinalFailure: true,
    failureDir,
    sleep,
    random,
    log,
    now,
  });
}
