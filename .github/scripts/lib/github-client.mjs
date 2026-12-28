import { rateGuard } from "../../actions/log-api-budget/rate-guard.mjs";
import {
  detailSuffix,
  GitHubError,
  isFault,
  paginate,
  responseDetail,
} from "./github-request-core.mjs";
import { pipelineFile } from "./pipeline-libraries.mjs";
import {
  errorLabel,
  isGraphQLRead as graphqlQuery,
  networkFailure,
  RESEND_ONCE,
} from "./retry-core.mjs";

const { commitPullsFromGraphQL, createGitHubClientFactory, ETAG, graphQLReader } = await import(
  pipelineFile(".github/scripts/github-api-client/github-client-core.mjs")
);

const { commitPulls, createGitHub, retryServerErrors } = createGitHubClientFactory({
  rateGuard,
  defaultLatch: rateGuard.rateLimitLatch,
});

export {
  commitPulls,
  commitPullsFromGraphQL,
  createGitHub,
  detailSuffix,
  ETAG,
  errorLabel,
  GitHubError,
  graphQLReader,
  graphqlQuery,
  isFault,
  networkFailure,
  paginate,
  RESEND_ONCE,
  responseDetail,
  retryServerErrors,
};
