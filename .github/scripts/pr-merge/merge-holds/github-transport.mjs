export const LINK = Symbol.for("github.link");

export const DIFF = "application/vnd.github.diff";

export async function pages(github, path, key = null) {
  const rows = [];
  for (let page = 1; ; page += 1) {
    const answer = await github(
      "GET",
      `${path}${path.includes("?") ? "&" : "?"}per_page=100&page=${page}`,
    );
    const items = key === null ? answer : answer?.[key];
    if (!Array.isArray(items)) {
      throw new Error(key === null ? `${path} is not a list` : `${path} has no ${key} list`);
    }
    rows.push(...items);
    if (items.length < 100) {
      return rows;
    }
  }
}

export const fetchGitHub =
  (env) =>
  async (method, path, body, headers = {}) => {
    const response = await fetch(`${env.GITHUB_API_URL || "https://api.github.com"}${path}`, {
      method,
      headers: {
        Accept: "application/vnd.github+json",
        Authorization: `Bearer ${env.GH_TOKEN}`,
        "X-GitHub-Api-Version": "2022-11-28",
        ...headers,
      },
      body: body === undefined ? undefined : JSON.stringify(body),
    });
    if (headers.Accept === DIFF) {
      if (!response.ok) throw new Error(`${method} ${path} failed with status ${response.status}`);
      return response.text();
    }
    const json = response.ok ? await response.json() : null;
    if (json === null || json.errors?.length) {
      throw new Error(`${method} ${path} failed with status ${response.status}`);
    }
    if (Array.isArray(json)) {
      Object.defineProperty(json, LINK, { value: response.headers.get("link") });
    }
    return json;
  };
