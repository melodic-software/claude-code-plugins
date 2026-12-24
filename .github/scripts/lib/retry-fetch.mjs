import { recordFailure } from "../../actions/log-api-budget/rate-guard.mjs";
import { isGraphQLRead, networkFailure, retryRequest } from "./retry-core.mjs";

const RETRY_CAPS_MS = [4000, 8000];

export { isGraphQLRead, networkFailure as networkError, recordFailure };

export function retryFetch(fetchImpl, options = {}) {
  const { sleep, random, log, now, failureDir } = options;
  return retryRequest(fetchImpl, {
    delaysMs: RETRY_CAPS_MS,
    recordFinalFailure: true,
    failureDir,
    sleep,
    random,
    log,
    now,
  });
}
