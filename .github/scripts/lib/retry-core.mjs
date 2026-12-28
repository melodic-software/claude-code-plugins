import { rateGuard } from "../../actions/log-api-budget/rate-guard.mjs";
import { pipelineFile } from "./pipeline-libraries.mjs";

const {
  ATTEMPT_TIMEOUT_MS,
  brokenText,
  createRetryCore,
  errorLabel,
  isGraphQLRead,
  networkFailure,
  RESEND_ONCE,
} = await import(pipelineFile(".github/scripts/github-api-client/retry-core.mjs"));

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
