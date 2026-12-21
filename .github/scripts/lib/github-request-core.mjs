import { networkFailure } from "./retry-core.mjs";

export const GITHUB_API_URL = "https://api.github.com";
const GITHUB_API_VERSION = "2022-11-28";
const GITHUB_ACCEPT_JSON = "application/vnd.github+json";

export const CREDENTIAL_SHAPES = Object.freeze([
  ["GitHub token", /\b(?:ghs_[A-Za-z0-9._-]{36,}|gh[pousr]_[0-9A-Za-z]{36,}|github_pat_[0-9A-Za-z_]{22,})/],
  ["Anthropic key", /sk-ant-[A-Za-z0-9_-]{20,}/],
]);

const MAX_ANSWER = 500;
const MAX_DETAIL_BODY = 200;

/** A call GitHub answered non-2xx: `status`, and `detail`, a redacted responseDetail line, apart from the message. */
export class GitHubError extends Error {
  constructor(status, what, detail = "", { message } = {}) {
    super(message ?? `${what} failed with status ${status}`);
    this.name = "GitHubError";
    this.status = status;
    this.detail = detail;
  }
}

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

function redactText(text, token = "") {
  let out = String(text ?? "");
  if (token) {
    out = out.split(token).join("[redacted]");
  }
  for (const [, pattern] of CREDENTIAL_SHAPES) {
    out = out.replace(new RegExp(pattern.source, "g"), "[redacted]");
  }
  return out;
}

async function readResponseText(response) {
  try {
    return typeof response.clone === "function" ? await response.clone().text() : await response.text();
  } catch {
    return "";
  }
}

export async function failedAnswer(response, token) {
  let text = await readResponseText(response);
  try {
    const body = JSON.parse(text);
    if (body !== null && typeof body === "object") {
      text = JSON.stringify({ message: body.message, errors: body.errors });
    }
  } catch {}
  return stripControlRuns(redactText(text, token)).trim().slice(0, MAX_ANSWER);
}

export async function responseDetail(response, { token = "" } = {}) {
  const header = (name) => response.headers?.get?.(name) ?? null;
  const text = redactText(await readResponseText(response), token);
  const fields = [
    `status=${response.status}`,
    ...["remaining", "reset", "resource"].map((key) => `x-ratelimit-${key}=${header(`x-ratelimit-${key}`) ?? "none"}`),
    ...(header("retry-after") === null ? [] : [`retry-after=${header("retry-after")}`]),
    `body=${JSON.stringify(text.slice(0, MAX_DETAIL_BODY))}`,
  ];
  return fields.join(" ").replaceAll("%", "%25");
}

/** The annotation suffix for a thrown error's responseDetail, or "". */
export const detailSuffix = (error) => (typeof error?.detail === "string" && error.detail ? ` [${error.detail}]` : "");

/**
 * A GitHub fault: a 5xx or 429, a call the rate guard refused (RateLimitStop),
 * or a request that got no answer. What the call did is unknown, not wrong, so
 * a lane holds on it. Any other 4xx is not one.
 */
export const isFault = (error) =>
  (error?.name === "GitHubError" && (error.status >= 500 || error.status === 429)) ||
  error?.name === "RateLimitStop" ||
  networkFailure(error);

export function githubHeaders(token, { hasBody = false, extra = {}, apiVersion = GITHUB_API_VERSION, lowercase = false } = {}) {
  const base = {
    Accept: GITHUB_ACCEPT_JSON,
    Authorization: `Bearer ${token}`,
    "X-GitHub-Api-Version": apiVersion,
    ...(hasBody ? { "Content-Type": "application/json" } : {}),
    ...extra,
  };
  if (!lowercase) return base;
  return Object.fromEntries(Object.entries(base).map(([key, value]) => [key.toLowerCase(), value]));
}

export async function requestGitHub({
  send,
  url,
  method = "GET",
  token = "",
  body,
  headers,
  lowercaseHeaders = false,
  initExtra,
  onResponse,
  allow404 = false,
  errorLabel,
  formatErrorMessage,
}) {
  const hasBody = body !== undefined;
  const response = await send(url, {
    ...initExtra,
    method,
    headers: githubHeaders(token, { hasBody, extra: headers, lowercase: lowercaseHeaders }),
    ...(hasBody ? { body: JSON.stringify(body) } : {}),
  });
  onResponse?.(response);
  if (allow404 && response.status === 404 && method === "GET") {
    return null;
  }
  if (!response.ok) {
    const what = errorLabel ?? `${method} ${url}`;
    const detail = await responseDetail(response, { token });
    const message = formatErrorMessage ? await formatErrorMessage(response, { what, detail, token }) : undefined;
    throw new GitHubError(response.status, what, detail, { message });
  }
  return response;
}

/** Every item of a list endpoint, 100 a page; more than `max` pages throws. */
export async function paginate(call, apiPath, options = 50) {
  const { key, max = 50 } = typeof options === "number" ? { max: options } : options;
  const items = [];
  const separator = apiPath.includes("?") ? "&" : "?";
  for (let page = 1; page <= max; page += 1) {
    const answer = await call("GET", `${apiPath}${separator}per_page=100&page=${page}`);
    const batch = (key ? answer?.[key] : answer) ?? [];
    items.push(...batch);
    if (batch.length < 100) return items;
  }
  throw new Error(`${apiPath.split("?")[0]}: more than ${max} pages`);
}
