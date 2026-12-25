import { CREDENTIAL_SHAPES, failedAnswer, requestGitHub } from "./github-request-core.mjs";
import { retryFetch } from "./retry-fetch.mjs";

export { CREDENTIAL_SHAPES, failedAnswer };

export function createGitHubApi({ token, repository, apiUrl, fetch: rawFetch, sleep }) {
  if (typeof rawFetch !== "function") {
    throw new TypeError(
      "createGitHubApi needs a fetch: an importer run from a checkout passes the rate guard's",
    );
  }
  const send = retryFetch(rawFetch, { sleep });
  const repo = `${apiUrl}/repos/${repository}`;
  async function request(path, method = "GET", body, safeToResend = false) {
    const response = await requestGitHub({
      send,
      url: `${repo}/${path}`,
      method,
      token,
      body,
      initExtra: { safeToResend },
      errorLabel: `${method} ${path}`,
      formatErrorMessage: async (res, { what }) => {
        const answer = await failedAnswer(res, token);
        return `${what} returned ${res.status}${answer ? `: ${answer}` : ""}`;
      },
    });
    return { data: await response.json(), link: response.headers.get("link") ?? "" };
  }
  const refPath = (ref) => ref.split("/").map(encodeURIComponent).join("/");
  return {
    getPull: async (pr) => (await request(`pulls/${pr}`)).data,
    compare: async (base, head) => (await request(`compare/${base}...${head}`)).data,
    getTree: async (sha) => (await request(`git/trees/${sha}`)).data,
    getCommit: async (sha) => (await request(`git/commits/${sha}`)).data,
    getBlob: async (sha) => (await request(`git/blobs/${sha}`)).data,
    async listLabels(pr) {
      const { data, link } = await request(`issues/${pr}/labels?per_page=100`);
      if (/rel="next"/.test(link)) {
        throw new Error("the pull request has more labels than one page holds");
      }
      return data;
    },
    readBranch: async (ref) => (await request(`git/ref/heads/${refPath(ref)}`)).data.object.sha,
    createBlob: async (content) =>
      (await request("git/blobs", "POST", { content, encoding: "base64" }, true)).data.sha,
    createTree: async (baseTree, tree) =>
      (await request("git/trees", "POST", { base_tree: baseTree, tree }, true)).data.sha,
    createCommit: async (message, tree, parents) =>
      (await request("git/commits", "POST", { message, tree, parents }, true)).data.sha,
    async updateRef(ref, sha, force) {
      await request(`git/refs/${refPath(ref)}`, "PATCH", { sha, force }, true);
    },
    async createRef(ref, sha) {
      await request("git/refs", "POST", { ref, sha });
    },
  };
}
