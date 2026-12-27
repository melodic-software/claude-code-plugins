import * as rateGuard from "../../actions/log-api-budget/rate-guard.mjs";
import {
  ATTEMPT_TIMEOUT_MS,
  brokenText,
  createRetryCore,
  errorLabel,
  isGraphQLRead,
  networkFailure,
  RESEND_ONCE,
} from "./standards-github-api-client/retry-core.mjs";

const { retryRequest } = createRetryCore(rateGuard);

export {
  ATTEMPT_TIMEOUT_MS,
  brokenText,
  errorLabel,
  isGraphQLRead,
  networkFailure,
  RESEND_ONCE,
  retryRequest,
};
