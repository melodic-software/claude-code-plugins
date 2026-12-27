import * as rateGuard from "../../actions/log-api-budget/rate-guard.mjs";
import {
  COMMIT_PULLS_QUERY,
  commitPullsFromGraphQL,
  createGitHubClientFactory,
  ETAG,
  graphQLReader,
} from "./standards-github-api-client/github-client-core.mjs";
import {
  detailSuffix,
  GitHubError,
  isFault,
  paginate,
  responseDetail,
} from "./standards-github-api-client/github-request-core.mjs";
import {
  errorLabel,
  isGraphQLRead as graphqlQuery,
  networkFailure,
  RESEND_ONCE,
} from "./standards-github-api-client/retry-core.mjs";

const { commitPulls, createGitHub, retryServerErrors } = createGitHubClientFactory({
  rateGuard,
  defaultLatch: rateGuard.rateLimitLatch,
});

export {
  COMMIT_PULLS_QUERY,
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
