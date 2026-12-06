import { retryFetch } from "./retry-fetch.mjs";

export const CREDENTIAL_SHAPES = Object.freeze([
  ["GitHub token", /\b(?:ghs_[A-Za-z0-9._-]{36,}|gh[pousr]_[0-9A-Za-z]{36,}|github_pat_[0-9A-Za-z_]{22,})/],
  ["Anthropic key", /sk-ant-[A-Za-z0-9_-]{20,}/],
]);

const MAX_ANSWER = 500;

function stripControlRuns(text) {
  let out = "";
  let inControl = false;
  for (const ch of text) {
    const code = ch.charCodeAt(0);
    if (code < 0x20 || code === 0x7f) {
      if (!inControl) {
        out += " ";
        inControl = true;
      }
    } else {
      out += ch;
      inControl = false;
    }
  }
  return out;
}

export async function failedAnswer(response, token) {
  let text = await response.text().catch(() => "");
  try {
    const body = JSON.parse(text);
    if (body !== null && typeof body === "object") {
      text = JSON.stringify({ message: body.message, errors: body.errors });
    }
  } catch {
    // Keep raw text when the response body is not JSON.
  }
  if (token) {
    text = text.split(token).join("[redacted]");
  }
  for (const [, pattern] of CREDENTIAL_SHAPES) {
    text = text.replace(new RegExp(pattern.source, "g"), "[redacted]");
  }
  return stripControlRuns(text).trim().slice(0, MAX_ANSWER);
}

export function createGitHubApi({ token, repository, apiUrl, fetch: rawFetch, sleep }) {
  if (typeof rawFetch !== "function") {
    throw new TypeError("createGitHubApi needs a fetch: an importer run from a checkout passes the rate guard's");
  }
  const fetch = retryFetch(rawFetch, { sleep });
  const repo = `${apiUrl}/repos/${repository}`;
  const headers = { Accept: "application/vnd.github+json", Authorization: `Bearer ${token}`, "X-GitHub-Api-Version": "2022-11-28" };
  async function request(path, method = "GET", body, safeToResend = false) {
    const response = await fetch(`${repo}/${path}`, {
      method,
      safeToResend,
      headers: body === undefined ? headers : { ...headers, "Content-Type": "application/json" },
      body: body === undefined ? undefined : JSON.stringify(body),
    });
    if (!response.ok) {
      const answer = await failedAnswer(response, token);
      throw Object.assign(new Error(`${method} ${path} returned ${response.status}${answer ? `: ${answer}` : ""}`), { status: response.status });
    }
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
    createBlob: async (content) => (await request("git/blobs", "POST", { content, encoding: "base64" }, true)).data.sha,
    createTree: async (baseTree, tree) => (await request("git/trees", "POST", { base_tree: baseTree, tree }, true)).data.sha,
    createCommit: async (message, tree, parents) => (await request("git/commits", "POST", { message, tree, parents }, true)).data.sha,
    async updateRef(ref, sha, force) {
      await request(`git/refs/${refPath(ref)}`, "PATCH", { sha, force }, true);
    },
    async createRef(ref, sha) {
      await request("git/refs", "POST", { ref, sha });
    },
  };
}
