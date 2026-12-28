import { pipelineFile } from "./pipeline-libraries.mjs";

export const {
  detailSuffix,
  failedAnswer,
  GITHUB_API_URL,
  GitHubError,
  githubHeaders,
  isFault,
  paginate,
  requestGitHub,
  responseDetail,
} = await import(pipelineFile(".github/scripts/github-api-client/github-request-core.mjs"));
