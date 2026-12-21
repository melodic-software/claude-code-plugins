import { rateLimitLatch } from "../../actions/log-api-budget/rate-guard.mjs";
import { GITHUB_API_URL, paginate, requestGitHub } from "./github-request-core.mjs";

const guardedFetch = (url, init) => rateLimitLatch.guard(globalThis.fetch)(url, init);

export class BudgetSpent extends Error {}

/**
 * Budgeted GitHub REST client.
 *
 * Each call spends one unit of `budget`, waits for `pace`, and sends a single
 * request through `rateLimitLatch.guard(globalThis.fetch)` without retrying
 * 5xx responses or network failures. Keeping retries off keeps each call 1:1
 * with its budget unit; callers needing automatic retries should use
 * `createGitHub`, `createGitHubApi`, or `retryFetch`.
 */
export function budgetedClient(env, { budget = Number.POSITIVE_INFINITY, pace = async () => {} } = {}) {
  let used = 0;
  const call = async (method, path, body) => {
    if (used >= budget) throw new BudgetSpent(`call budget of ${budget} spent`);
    used += 1;
    await pace();
    const cleanPath = path.split("?")[0];
    const response = await requestGitHub({
      send: guardedFetch,
      url: `${env.GITHUB_API_URL ?? GITHUB_API_URL}${path}`,
      method,
      token: env.GITHUB_TOKEN,
      body,
      lowercaseHeaders: true,
      allow404: true,
      errorLabel: `${method} ${cleanPath}`,
      formatErrorMessage: (res, { what }) => `${what}: HTTP ${res.status}`,
    });
    if (response === null || response.status === 204) return null;
    return path.endsWith("/zip") ? Buffer.from(await response.arrayBuffer()) : response.json();
  };
  call.used = () => used;
  call.remaining = () => budget - used;
  return call;
}

export function pages(call, path, { key, max = 20 } = {}) {
  return paginate(call, path, { key, max });
}
