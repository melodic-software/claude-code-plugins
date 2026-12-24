import { GitHubError } from "./github-client.mjs";

const SHA = /^[0-9a-f]{40}$/;

const isPlainObject = (value) =>
  value !== null && typeof value === "object" && !Array.isArray(value);

const isReadFault = (error) =>
  !(error instanceof GitHubError) ||
  error.status === 0 ||
  error.status >= 500 ||
  error.status === 429;

class Stop extends Error {
  constructor(reason, fault = false) {
    super(reason);
    this.reason = reason;
    this.fault = fault;
  }
}

async function readOrRefuse(github, apiPath, reason) {
  let body;
  try {
    body = await github("GET", apiPath);
  } catch (error) {
    throw new Stop(reason, isReadFault(error));
  }
  if (!isPlainObject(body)) {
    throw new Stop(reason);
  }
  return body;
}

export async function readDefaultBranchTip(github, repository, defaultBranch, reason) {
  let tagAbsent = false;
  let fault = false;
  try {
    await github("GET", `/repos/${repository}/git/ref/tags/${defaultBranch}`);
  } catch (error) {
    tagAbsent = error instanceof GitHubError && error.status === 404;
    fault = isReadFault(error);
  }
  if (!tagAbsent) {
    throw new Stop(reason, fault);
  }
  const tip = await readOrRefuse(
    github,
    `/repos/${repository}/git/ref/heads/${defaultBranch}`,
    reason,
  );
  if (tip.ref !== `refs/heads/${defaultBranch}` || !SHA.test(tip.object?.sha ?? "")) {
    throw new Stop(reason);
  }
  return tip.object.sha;
}

export async function requireBehindTip(github, repository, headSha, tipSha, reason) {
  const comparison = await readOrRefuse(
    github,
    `/repos/${repository}/compare/${headSha}...${tipSha}`,
    reason,
  );
  if (comparison.status !== "ahead" && comparison.status !== "identical") {
    throw new Stop(reason);
  }
}
