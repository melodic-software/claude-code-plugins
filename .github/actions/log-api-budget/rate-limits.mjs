import { readFileSync } from "node:fs";
import process from "node:process";

export const API_POOLS = Object.freeze([
  "github-token",
  "lanes-app",
  "graphql",
  "owner-token",
  "content-creation",
]);

const DEFAULTS = new URL("./rate-limits.json", import.meta.url);

const SHARES = {
  plan: 0.7,
  "writer-pause": 0.4,
  breaker: 0.2,
  "read-floor": 0.1,
  "stop-floor": 0.02,
};
export const BUILT_IN_LIMITS = Object.freeze({
  "github-token": {
    ...SHARES,
    pace: 0.2,
    "pace-pr-merge": 0.3,
    "start-gate": 0.1,
    "start-project": 0.3,
    "start-run-minutes": 21,
    "defer-project": 0.3,
    "defer-run-minutes": 15,
    "defer-run-minutes-pr-merge": 6,
    "defer-run-minutes-review": 8,
    "sweep-hold": 0.2,
    "sweep-hold-minutes": 15,
  },
  "lanes-app": SHARES,
  graphql: SHARES,
  "owner-token": SHARES,
  "content-creation": { ...SHARES, "per-minute": 80, "per-hour": 500 },
});

const SHARE = (value) => typeof value === "number" && value >= 0 && value <= 1;
const COUNT = (value) => Number.isInteger(value) && value >= 1;
const FIELDS = {
  plan: (value) => SHARE(value) && value > 0,
  "writer-pause": SHARE,
  breaker: SHARE,
  "read-floor": SHARE,
  "stop-floor": SHARE,
  pace: SHARE,
  "pace-pr-merge": SHARE,
  "start-gate": SHARE,
  "start-project": SHARE,
  "start-run-minutes": COUNT,
  "defer-project": SHARE,
  "defer-run-minutes": COUNT,
  "defer-run-minutes-pr-merge": COUNT,
  "defer-run-minutes-review": COUNT,
  "sweep-hold": SHARE,
  "sweep-hold-minutes": COUNT,
};
const CONTENT_FIELDS = { ...FIELDS, "per-minute": COUNT, "per-hour": COUNT };
export const FILE_ONLY_FIELDS = Object.freeze([
  "pace-pr-merge",
  "start-gate",
  "start-project",
  "start-run-minutes",
  "sweep-hold",
  "sweep-hold-minutes",
]);
const REQUIRED = ["plan", "writer-pause", "breaker", "read-floor"];

function readDefaults(path) {
  const defaults = JSON.parse(readFileSync(path, "utf8"));
  const pools = Object.keys(defaults ?? {});
  if (
    Array.isArray(defaults) ||
    pools.length !== API_POOLS.length ||
    !API_POOLS.every((name) => pools.includes(name))
  ) {
    throw new Error(`${path}: the pools must be ${API_POOLS.join(", ")}`);
  }
  for (const name of API_POOLS) {
    const fields = name === "content-creation" ? CONTENT_FIELDS : FIELDS;
    const entry = defaults[name];
    const bad = [
      ...REQUIRED.filter((field) => !(field in (entry ?? {}))),
      ...Object.entries(entry ?? {})
        .filter(([field, value]) => !fields[field]?.(value))
        .map(([field]) => field),
    ];
    if (typeof entry !== "object" || entry === null || Array.isArray(entry) || bad.length) {
      throw new Error(`${path}: ${name} has a missing or invalid ${bad.join(", ") || "entry"}`);
    }
  }
  return defaults;
}

export function apiLimitsOrBuiltIn({
  resolvedPath = process.env.RESOLVED_CONFIG,
  defaultsPath = DEFAULTS,
  log = (line) => process.stdout.write(`${line}\n`),
} = {}) {
  try {
    return apiLimits({ resolvedPath, defaultsPath });
  } catch (error) {
    log(
      `::warning::rate-limits.json could not be read (${error?.code ?? error?.message}); planning to the built-in defaults, the values that file ships`,
    );
    return apiLimits({ resolvedPath, defaultsPath: null });
  }
}

export function apiLimits({
  resolvedPath = process.env.RESOLVED_CONFIG,
  defaultsPath = DEFAULTS,
} = {}) {
  const defaults = defaultsPath === null ? BUILT_IN_LIMITS : readDefaults(defaultsPath);
  let set = {};
  if (resolvedPath) {
    try {
      set = JSON.parse(readFileSync(resolvedPath, "utf8"))?.limits?.api ?? {};
    } catch {
      set = {};
    }
  }
  return Object.fromEntries(
    API_POOLS.map((name) => [name, { ...defaults[name], ...(set[name] ?? {}) }]),
  );
}

export function poolOf(url) {
  const path = String(url).replace(/^[a-z]+:\/\/[^/]+/i, "");
  if (path.endsWith("/graphql") || path.includes("/graphql?")) {
    return "graphql";
  }
  if (/^(\/api\/v3)?\/search\/code([/?]|$)/.test(path)) {
    return "code_search";
  }
  return /^(\/api\/v3)?\/search\//.test(path) ? "search" : "core";
}

const CONTENT_PATH =
  /\/repos\/[^/]+\/[^/]+\/(issues|pulls)(\/\d+(\/(comments|labels|reviews|assignees|requested_reviewers))?|\/\d+\/comments\/\d+\/replies|\/comments\/\d+)?\/?(\?|$)/;
export function isContentWrite(url, method = "GET", body) {
  if (!["POST", "PATCH", "PUT"].includes(String(method).toUpperCase())) {
    return false;
  }
  if (poolOf(url) === "graphql") {
    let query = "";
    try {
      query = String(JSON.parse(String(body ?? "")).query ?? "");
    } catch {
      query = "";
    }
    return /^\s*mutation\b/.test(query);
  }
  return CONTENT_PATH.test(String(url).replace(/^[a-z]+:\/\/[^/]+/i, ""));
}

export const entryOf = (pool, token = process.env.API_BUDGET_TOKEN) =>
  pool === "graphql" ? "graphql" : API_POOLS.includes(token) ? token : "github-token";

const READING = {
  limit: /^\d+$/,
  remaining: /^\d+$/,
  used: /^\d+$/,
  reset: /^\d+$/,
  resource: /^[a-z_]+$/,
};

export function readingLine(status, headers, route = "other") {
  const values = Object.entries(READING).map(([key, re]) => {
    const value = String(headers?.get?.(`x-ratelimit-${key}`) ?? "");
    return re.test(value) ? value : "na";
  });
  return `${status} ${values.join(" ")} ${routeOk(route) ? route : "other"}\n`;
}

export const REST_PATH_WORDS = new Set(
  "api v3 repos orgs users user installation app graphql pulls issues comments reviews requested_reviewers git refs ref heads tags trees blobs commits compare merges merge check-runs check-suites statuses status labels assignees milestones events timeline actions runs jobs attempts artifacts logs rerun rerun-failed-jobs workflows dispatches variables secrets contents branches protection rules rulesets collaborators permission teams members hooks deployments environments releases search code reactions files rate_limit annotations repositories installations access_tokens pending_deployments cancel update-branch dismissals readme matching-refs languages notifications".split(
    " ",
  ),
);
const routeTag = (name) => `\x7b${name}\x7d`;
const TAG_NUMBER = routeTag("n");
const TAG_SHA = routeTag("sha");
const TAG_REPO = routeTag("repo");
const TAG_OTHER = routeTag("x");
export const PLACEHOLDERS = new Set([TAG_NUMBER, TAG_SHA, TAG_REPO, TAG_OTHER]);
const WORKFLOW_FILE = /^[a-z0-9][a-z0-9_-]*\.ya?ml$/;
export const routeOk = (route) =>
  typeof route === "string" &&
  route.length <= 80 &&
  (route === "graphql" ||
    route === "other" ||
    route
      .split("/")
      .every(
        (seg, i, all) =>
          REST_PATH_WORDS.has(seg) ||
          PLACEHOLDERS.has(seg) ||
          (all[i - 1] === "workflows" && WORKFLOW_FILE.test(seg)),
      ));

const ROUTE_TAIL = /^(contents|ref|refs|matching-refs|readme|compare|trees)$/;
const ROUTE_NAME =
  /^(labels|branches|tags|users|orgs|teams|members|collaborators|assignees|environments|secrets|variables|workflows|commits|blobs|statuses|releases)$/;
const IGNORED_REST_WORDS = new Set(["api", "v3", "graphql"]);

function normalizeGitHubApiPath(url) {
  const text = String(url?.url ?? url ?? "");
  const host = /^[a-z][a-z0-9+.-]*:\/\/([^/?#]*)([^?#]*)/i.exec(text);
  if (host && !/^(api|uploads)\.github\.com$/i.test(host[1]) && !/^\/api\//.test(host[2])) {
    return null;
  }
  return text
    .replace(/^[a-z][a-z0-9+.-]*:\/\/[^/?#]*/i, "")
    .replace(/[?#][\s\S]*$/, "")
    .replace(/^\/+/, "")
    .replace(/^api\/(v3\/)?/, "")
    .replace(/\/+$/, "");
}

function segmentPlaceholder(seg) {
  if (/^[0-9]+$/.test(seg)) {
    return TAG_NUMBER;
  }
  return /^[0-9a-f]{7,}$/i.test(seg) ? TAG_SHA : null;
}

function appendRouteSegment(state, segments, index) {
  const seg = segments[index];
  const placeholder = segmentPlaceholder(seg);
  if (state.name && !state.tail && segments[index - 1] === "workflows" && WORKFLOW_FILE.test(seg)) {
    state.file = state.out.push(seg) - 1;
    state.name = false;
    return index;
  }
  if (state.tail || state.name) {
    state.out.push(placeholder ?? TAG_OTHER);
    state.name = false;
    return index;
  }
  if (index === 1 && segments[0] === "repos" && segments.length >= 3) {
    state.out.push(TAG_REPO);
    return index + 1;
  }
  if (placeholder) {
    state.out.push(placeholder);
    return index;
  }
  if (REST_PATH_WORDS.has(seg) && !IGNORED_REST_WORDS.has(seg)) {
    state.out.push(seg);
    state.tail = ROUTE_TAIL.test(seg);
    state.name = ROUTE_NAME.test(seg);
    return index;
  }
  state.out.push(TAG_OTHER);
  return index;
}

export function routeOf(url) {
  const path = normalizeGitHubApiPath(url);
  if (path === null || path === "") {
    return "other";
  }
  if (path === "graphql") {
    return "graphql";
  }
  const segments = path.split("/");
  const state = { out: [], tail: false, name: false, file: -1 };
  for (let i = 0; i < segments.length; i++) {
    i = appendRouteSegment(state, segments, i);
  }
  if (state.file >= 0 && state.out.join("/").length > 80) {
    state.out[state.file] = TAG_OTHER;
  }
  const route = state.out.join("/");
  return route.length > 80 ? "other" : route;
}
