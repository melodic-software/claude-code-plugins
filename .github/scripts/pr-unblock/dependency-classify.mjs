export const DEPENDABOT_LOGIN = "dependabot[bot]";
export const DEPENDABOT_ID = 49699333; // magic-id: allow GitHub platform dependabot[bot] user ID (https://github.com/melodic-software/standards/blob/main/components/no-magic-ids/check-no-magic-ids.mjs)
export const DEPENDABOT_AUTHOR = Object.freeze(["dependabot[bot]", `${DEPENDABOT_ID}+dependabot[bot]@users.noreply.github.com`]);
export const ACTIONS_PUBLISHERS = Object.freeze(["actions", "github", "anthropics"]);
export const GITHUB_COMMITTER_EMAIL = "noreply@github.com";
export const RED = new Set(["failure", "cancelled", "timed_out", "action_required", "startup_failure"]);

const PREFIX = /^[a-z]+(\([^)]*\))?!?:\s*/i;
const SINGLE = /\bbump (\S+) from (\S+) to (\S+?)(?:\s+in\s.*)?$/i;
const GROUP = /\bbump the \S+ group\b.*\bwith (\d+) updates?\s*$/i;
const UPDATE_LINE = /^Updates `([^`\s]+)` from (\S+) to (\S+?)\.?$/gm;
const VERSION = /^v?(\d+)(?:\.(\d+))?(?:\.\d+)*(?:[-+.][0-9A-Za-z.+-]*)?$/;
const ECOSYSTEM = /^dependabot\/([^/]+)\//;
const ENTRY = /^-\s+dependency-name:\s*(["']?)([^"'\s]+)\1\s*$/;
const FIELD = /^\s+(dependency-version|update-type):\s*(["']?)([^"'\s]+)\2\s*$/;

function versionParts(version) {
  const found = VERSION.exec(String(version));
  if (!found) {
    return null;
  }
  return [Number(found[1]), found[2] === undefined ? null : Number(found[2])];
}

export function isMajor(from, to) {
  const a = versionParts(from);
  const b = versionParts(to);
  if (a === null || b === null) {
    return null;
  }
  return a[0] !== b[0] || (a[0] === 0 && a[1] !== b[1]);
}

export function isFirstMajor(from, to) {
  const a = versionParts(from);
  const b = versionParts(to);
  return a === null || b === null ? null : a[0] !== b[0];
}

export function parseMetadata(message) {
  const lines = String(message ?? "").replace(/\r\n/g, "\n").split("\n");
  const start = lines.findIndex((line) => line.trim() === "updated-dependencies:");
  if (start < 0) {
    return null;
  }
  const entries = [];
  for (const line of lines.slice(start + 1)) {
    if (["...", "---"].includes(line.trim()) || (line && !/^[- ]/.test(line))) {
      break;
    }
    const entry = ENTRY.exec(line);
    const field = FIELD.exec(line);
    if (entry) {
      entries.push({ name: entry[2] });
    } else if (field && entries.length > 0) {
      entries.at(-1)[field[1]] = field[3];
    }
  }
  return entries.map((entry) => {
    const kind = String(entry["update-type"] ?? "").replace(/^version-update:/, "");
    const version = versionParts(entry["dependency-version"] ?? "");
    let major = null;
    let firstMajor = null;
    if (kind === "semver-major") {
      major = firstMajor = true;
    } else if (kind === "semver-patch") {
      major = firstMajor = false;
    } else if (kind === "semver-minor" && version !== null) {
      major = version[0] === 0;
      firstMajor = false;
    }
    return { name: entry.name, major, firstMajor, version: entry["dependency-version"] ?? null };
  });
}

export function subjectJump(message, update) {
  const subject = String(message ?? "").split("\n", 1)[0].replace(PREFIX, "");
  if (update.version == null || GROUP.test(subject)) {
    return null;
  }
  const single = SINGLE.exec(subject);
  if (!single || single.index !== 0 || single[1] !== update.name || single[3] !== update.version) {
    return null;
  }
  return [single[2], single[3]];
}

export function subjectMajor(message, update) {
  const jump = subjectJump(message, update);
  return jump === null ? null : isMajor(...jump);
}

export function parseTitle(title, body) {
  const subject = String(title ?? "").replace(PREFIX, "");
  const group = GROUP.exec(subject);
  if (group) {
    const found = [...String(body ?? "").matchAll(UPDATE_LINE)].map((m) => ({
      name: m[1],
      major: isMajor(m[2], m[3]),
      firstMajor: isFirstMajor(m[2], m[3]),
      version: m[3],
    }));
    return found.length === Number(group[1]) ? found : null;
  }
  const single = SINGLE.exec(subject);
  return single ? [{ name: single[1], major: isMajor(single[2], single[3]), firstMajor: isFirstMajor(single[2], single[3]), version: single[3] }] : null;
}

export function ownGlobs(policy) {
  const own = policy?.fastTrack?.own;
  return Array.isArray(own) && own.every((g) => typeof g === "string" && g.length > 0) ? own : [];
}

const ownRegExp = (glob) => new RegExp(`^${glob.split("*").map((part) => part.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")).join(".*")}$`);

export function allOwn(updates, globs) {
  const patterns = globs.map(ownRegExp);
  return updates.length > 0 && patterns.length > 0 && updates.every((u) => patterns.some((p) => p.test(u.name)));
}

export const isDependabotCommit = (item) => item?.commit?.author?.name === DEPENDABOT_AUTHOR[0] && item?.commit?.author?.email === DEPENDABOT_AUTHOR[1];

export function commitRefusal(item) {
  const commit = item?.commit ?? {};
  const sha = String(item?.sha || "?").slice(0, 12);
  if (!Object.is(commit.verification?.verified, true)) {
    return `commit-unverified:${sha}`;
  }
  if (commit.committer?.email !== GITHUB_COMMITTER_EMAIL) {
    return `commit-not-committed-by-github:${sha}`;
  }
  return isDependabotCommit(item) ? null : `commit-not-dependabot:${sha}`;
}

export function commitsRefusal(commits) {
  if (!commits.length) {
    return "commits-missing";
  }
  for (const item of commits) {
    const refusal = commitRefusal(item);
    if (refusal) return refusal;
  }
  return null;
}

export const MANIFESTS = Object.freeze({
  npm: /^(package\.json|package-lock\.json|npm-shrinkwrap\.json|yarn\.lock|pnpm-lock\.yaml)$/,
  pip: /^(requirements[^/]*\.(txt|in)|pyproject\.toml|uv\.lock|setup\.cfg|setup\.py|Pipfile|Pipfile\.lock|poetry\.lock|pdm\.lock)$/,
});
const WORKFLOW = /^\.github\/workflows\/[^/]+\.ya?ml$/;
const ACTION = /^(.+\/)?action\.ya?ml$/;
const USES_LINE = /^[+-]\s*(-\s+)?uses:\s*[^\s#]+(\s+#.*)?\s*$/;
const PINNED_USES = /^[+-](\s*(?:-\s+)?uses:\s*)([^\s#@]+)@([0-9a-f]{40})(?:\s+#.*)?\s*$/;
const TAGGED_USES = /^[+-](\s*(?:-\s+)?uses:\s*)([^\s#@]+)@(v\d+(?:\.\d+){0,2})(?:\s+#.*)?\s*$/;
// https://github.com/melodic-software/architecture/blob/main/docs/owner-decisions.md?plain=1#L351
export const VENDOR_ACTION_OWNERS = Object.freeze(["actions", "github", "dependabot", "microsoft", "azure", "anthropics", "openai"]);
const isVendorAction = (path) => VENDOR_ACTION_OWNERS.includes(path.split("/")[0].toLowerCase());

function appendPatchLine(line, current, where) {
  const block = current ?? { removed: [], added: [] };
  if (line[0] === "-" && block.added.length) return { error: `${where}:interleaved` };
  (line[0] === "-" ? block.removed : block.added).push(line);
  return { block };
}

function extractPatchBlocks(patch, where) {
  const blocks = [];
  let block = null;
  for (const line of patch.split("\n")) {
    if (/^[+-]/.test(line)) {
      const next = appendPatchLine(line, block, where);
      if (next.error) return next;
      block = next.block;
    } else if (!line.startsWith("\\") && block) {
      blocks.push(block);
      block = null;
    }
  }
  if (block) blocks.push(block);
  return { blocks };
}

function pinSwapPairRefusal(before, after, where) {
  if (!USES_LINE.test(before) || !USES_LINE.test(after)) return `${where}:not-a-uses-line`;
  const pinned = [PINNED_USES.exec(before), PINNED_USES.exec(after)];
  const tagged = [TAGGED_USES.exec(before), TAGGED_USES.exec(after)];
  const pair = pinned.every(Boolean) ? pinned : tagged.every((m) => m && isVendorAction(m[2])) ? tagged : null;
  if (!pair) return `${where}:not-a-full-sha-or-vendor-tag`;
  const [[, oldKey, oldPath], [, newKey, newPath]] = pair;
  return oldKey !== newKey || oldPath !== newPath ? `${where}:action-changed` : null;
}

function pinSwapBlockRefusal({ removed, added }, where) {
  if (removed.length !== added.length) return `${where}:lines-added-or-removed`;
  for (const [i, before] of removed.entries()) {
    const why = pinSwapPairRefusal(before, added[i], where);
    if (why) return why;
  }
  return null;
}

export function pinSwapRefusal(files) {
  const isWorkflow = (path) => /^\.github\/workflows\//i.test(path) || ACTION.test(path);
  for (const file of files) {
    const where = [file.filename, file.previous_filename].filter(Boolean).map(String).find(isWorkflow);
    if (!where) continue;
    if (!["modified", "renamed"].includes(file.status) || typeof file.patch !== "string") return `${where}:not-a-modification`;
    const parsed = extractPatchBlocks(file.patch, where);
    if (parsed.error) return parsed.error;
    if (parsed.blocks.length === 0) return `${where}:no-pin-change`;
    for (const block of parsed.blocks) {
      const why = pinSwapBlockRefusal(block, where);
      if (why) return why;
    }
  }
  return null;
}
const CONFIG_ENTRY = /^\s*-\s+package-ecosystem:\s*["']?([A-Za-z0-9_-]+)/;
const CONFIG_DIR = /^\s+directory:\s*["']?([^"'#\s]+)/;
const CONFIG_DIRS = /^\s+directories:\s*$/;
const CONFIG_ITEM = /^\s+-\s+["']?([^"'#\s]+)/;
export const COMMIT_FILES_LIMIT = 300;

function applyConfigLine(state, line, pairs) {
  const entry = CONFIG_ENTRY.exec(line);
  if (entry) {
    state.ecosystem = entry[1];
    state.inDirs = false;
    return;
  }
  const dir = state.ecosystem ? CONFIG_DIR.exec(line) : null;
  if (dir) {
    pairs.push([state.ecosystem, dir[1]]);
    state.inDirs = false;
    return;
  }
  if (state.ecosystem && CONFIG_DIRS.test(line)) {
    state.inDirs = true;
    return;
  }
  const item = state.inDirs ? CONFIG_ITEM.exec(line) : null;
  if (item) {
    pairs.push([state.ecosystem, item[1]]);
  } else if (line.trim() && !line.trimStart().startsWith("#")) {
    state.inDirs = false;
  }
}

export function parseConfig(text) {
  const pairs = [];
  const state = { ecosystem: null, inDirs: false };
  for (const line of String(text ?? "").replace(/\r\n/g, "\n").split("\n")) {
    applyConfigLine(state, line, pairs);
  }
  return pairs.length > 0 ? pairs : null;
}

const dirname = (path) => (path.includes("/") ? path.slice(0, path.lastIndexOf("/")) : "");

export function globRegex(pattern) {
  let out = "";
  for (let i = 0; i < pattern.length; i += 1) {
    if (pattern.startsWith("**/", i)) {
      out += "(?:[^/]*/)*";
      i += 2;
    } else if (pattern.startsWith("**", i)) {
      out += ".*";
      i += 1;
    } else if (pattern[i] === "*") {
      out += "[^/]*";
    } else if (pattern[i] === "?") {
      out += "[^/]";
    } else {
      out += pattern[i].replace(/[.+^${}()|[\]\\]/g, "\\$&");
    }
  }
  return new RegExp(`^${out}$`);
}

function inDirectory(path, directory) {
  const want = directory.replace(/^\/+|\/+$/g, "");
  return /[*?]/.test(want) ? globRegex(want).test(dirname(path)) : dirname(path) === want;
}

const FIX_MANIFESTS = Object.freeze({
  npm: /^(package\.json|package-lock\.json|npm-shrinkwrap\.json)$/,
  pip: /^requirements[^/]*\.(txt|in)$/,
});

export function inFixScope(path, config) {
  const text = String(path ?? "");
  const name = text.slice(text.lastIndexOf("/") + 1);
  return (
    !/^\.github(\/|$)/i.test(text) &&
    Array.isArray(config) &&
    config.some((pair) => Array.isArray(pair) && FIX_MANIFESTS[pair[0]]?.test(name) && typeof pair[1] === "string" && inDirectory(text, pair[1]))
  );
}

export const WEB_FLOW_ID = 19864447; // magic-id: allow GitHub platform web-flow committer user ID (https://github.com/melodic-software/standards/blob/main/components/no-magic-ids/check-no-magic-ids.mjs)

export const isDependabotSigned = (item) =>
  isDependabotCommit(item) &&
  item?.author?.id === DEPENDABOT_ID &&
  item?.committer?.id === WEB_FLOW_ID &&
  Object.is(item?.commit?.verification?.verified, true) &&
  item.commit.verification.reason === "valid";

const PUSH_TYPES = Object.freeze(["push", "force_push", "branch_creation"]);

function ancestry(sha, bySha) {
  const found = new Set();
  const todo = [String(sha)];
  while (todo.length) {
    const current = todo.pop();
    if (found.has(current) || !bySha.has(current)) continue;
    found.add(current);
    const parents = bySha.get(current)?.parents;
    if (Array.isArray(parents)) todo.push(...parents.map((parent) => String(parent?.sha)));
  }
  return found;
}

const commitPusher = (item, appId) => (isDependabotCommit(item) ? "dependabot" : Number.isInteger(appId) && item?.author?.id === appId ? "lane" : null);

function pushActorKind(actor, appId) {
  const login = String(actor?.login ?? "").toLowerCase();
  if (login === DEPENDABOT_LOGIN && actor?.type === "Bot") return "dependabot";
  if (Number.isInteger(appId) && actor?.id === appId) return "lane";
  return null;
}

function evaluatePushEntry(push, bySha, unattributed, appId) {
  const after = String(push.after);
  const before = ancestry(push.before, bySha);
  const brought = [...ancestry(after, bySha)].filter((sha) => !before.has(sha));
  for (const sha of brought) unattributed.delete(sha);
  const pusher = pushActorKind(push.actor, appId);
  if (pusher === null || (pusher !== "dependabot" && !bySha.has(after)) || brought.some((sha) => commitPusher(bySha.get(sha), appId) !== pusher)) {
    return { done: true, value: `pushed-by:${String(push.actor?.login ?? "").toLowerCase() || "unknown"}` };
  }
  if (pusher === "dependabot" && ["force_push", "branch_creation"].includes(push.activity_type)) {
    return { done: true, value: unattributed.size ? "push-history-incomplete" : null };
  }
  return { done: false, value: null };
}

export function pushRefusal(activities, head, commits, appId) {
  const pushes = (Array.isArray(activities) ? activities : []).filter((activity) => PUSH_TYPES.includes(activity?.activity_type));
  if (pushes.length === 0 || pushes[0].after !== head) return "push-history-incomplete";
  const bySha = new Map((Array.isArray(commits) ? commits : []).map((item) => [String(item?.sha), item]));
  const unattributed = new Set(bySha.keys());
  for (const push of pushes) {
    const result = evaluatePushEntry(push, bySha, unattributed, appId);
    if (result.done) return result.value;
  }
  return "push-history-incomplete";
}

export const FIX_MODE = 0o100644;
export const isFixFile = (entry) => entry?.type === "blob" && entry.mode === FIX_MODE;

export const SKIP_MARKER = "[dependabot skip]";

export const CDN_SYNC_TRAILER = "Lane-Activity: pr-unblock/review-dependency";
export const cdnSyncSubject = (ref) => `Sync the CDN pins to the bumped manifest on ${ref} ${SKIP_MARKER}`;
const REF_SAFE = /^(?!.*[~^:?*[\\])[!-~]+$/;

export function cdnSyncMessageRefusal(message, headRef) {
  const lines = String(message ?? "").replace(/\n+$/, "").split("\n");
  if (typeof headRef !== "string" || !REF_SAFE.test(headRef) || lines[0] !== cdnSyncSubject(headRef)) return "cdn-sync-message";
  return lines.length === 3 && lines[1] === "" && lines[2] === CDN_SYNC_TRAILER ? null : "cdn-sync-trailer";
}

function cdnSyncCommitHeaderRefusal(detail, appId, headRef) {
  const verification = detail?.commit?.verification;
  if (
    !Number.isInteger(appId) ||
    detail?.author?.id !== appId ||
    detail?.committer?.id !== WEB_FLOW_ID ||
    !Object.is(verification?.verified, true) ||
    verification.reason !== "valid"
  ) {
    return "cdn-sync-author";
  }
  if (!Array.isArray(detail.parents) || detail.parents.length !== 1) return "cdn-sync-parents";
  return cdnSyncMessageRefusal(detail.commit?.message, headRef);
}

export async function cdnSyncRefusal(detail, appId, paths, entry, headRef) {
  const headerWhy = cdnSyncCommitHeaderRefusal(detail, appId, headRef);
  if (headerWhy) return headerWhy;
  if (!Array.isArray(detail.files) || detail.files.length === 0) return "cdn-sync-files";
  const scope = await paths();
  if (!(scope instanceof Set) || scope.size === 0) return "cdn-sync-base-unreadable";
  for (const file of detail.files) {
    const path = String(file?.filename ?? "");
    if (file?.status !== "modified" || file.previous_filename) return `cdn-sync-status:${path}`;
    if (!scope.has(path)) return `cdn-sync-scope:${path}`;
    if (!isFixFile(await entry("before", path)) || !isFixFile(await entry("after", path))) return `cdn-sync-mode:${path}`;
  }
  return null;
}

const DEPENDENCY_SECTIONS = Object.freeze(["dependencies", "devDependencies", "optionalDependencies", "peerDependencies"]);
const RANGE_VERSION = /^v?([0-9]+|[xX*])(\.([0-9]+|[xX*])){0,2}(-[0-9A-Za-z.-]+)?(\+[0-9A-Za-z.-]+)?$/;
const COMPARATOR = /^(\^|~|[<>]=?|=)?v?([0-9]+|[xX*])(\.([0-9]+|[xX*])){0,2}(-[0-9A-Za-z.-]+)?(\+[0-9A-Za-z.-]+)?$/;
export const NPM_REGISTRY_TARBALL = "https://registry.npmjs.org/";
const REQUIREMENT = /^[A-Za-z0-9]([A-Za-z0-9._-]*[A-Za-z0-9])?(\[[A-Za-z0-9._,-]+\])?==[0-9][0-9A-Za-z.+!-]*([ \t]*;[ \t]*[A-Za-z0-9_.'"<>=!~ ()]+?)?([ \t]+\\)?$/;
const HASH_LINE = /^[ \t]+--hash=sha256:[0-9a-f]{64}([ \t]+\\)?$/;
const BLANK_OR_COMMENT = /^[ \t]*(#.*)?$/;

const WILD_MAJOR = /^(\^|~|[<>]=?|=)?v?[xX*]/;
export function isSemverRange(value) {
  if (typeof value !== "string" || value.length === 0 || value.length > 200) return false;
  return value.split("||").every((part) => {
    const set = part.trim();
    const hyphen = /^(\S+) - (\S+)$/.exec(set);
    if (hyphen) return [hyphen[1], hyphen[2]].every((v) => RANGE_VERSION.test(v) && !WILD_MAJOR.test(v));
    const comparators = set.split(/\s+/);
    return (
      set !== "" &&
      comparators.every((comparator) => COMPARATOR.test(comparator) && !WILD_MAJOR.test(comparator)) &&
      !comparators.every((comparator) => /^>/.test(comparator))
    );
  });
}

const isObject = (value) => value !== null && typeof value === "object" && !Array.isArray(value);
const allKeys = (a, b) => [...new Set([...Object.keys(a), ...Object.keys(b)])].sort();
const parseJson = (text) => {
  try {
    const value = JSON.parse(String(text));
    return isObject(value) ? value : null;
  } catch {
    return null;
  }
};
const canonical = (value) =>
  Array.isArray(value)
    ? `[${value.map(canonical).join(",")}]`
    : isObject(value)
      ? `{${Object.keys(value)
          .sort()
          .map((key) => `${JSON.stringify(key)}:${canonical(value[key])}`)
          .join(",")}}`
      : JSON.stringify(value);

export const INSTALL_SCRIPT_PINS = Object.freeze(["@anthropic-ai/claude-code"]);
const EXACT_VERSION = /^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?$/;

export function pinnedVersion(manifest, name) {
  const specs = new Set(DEPENDENCY_SECTIONS.map((key) => manifest?.[key]).filter(isObject).filter((section) => Object.hasOwn(section, name)).map((section) => section[name]));
  const [spec] = specs;
  return specs.size === 1 && typeof spec === "string" && EXACT_VERSION.test(spec) ? spec : null;
}

export function allowScriptsRefusal(old, now) {
  const was = old?.allowScripts;
  const is = now?.allowScripts;
  if (!isObject(was) || !isObject(is)) return "allow-scripts-shape";
  const gone = Object.keys(was).filter((key) => !Object.hasOwn(is, key));
  const added = Object.keys(is).filter((key) => !Object.hasOwn(was, key));
  if (gone.length !== 1 || added.length !== 1) return "allow-scripts-not-one-pin";
  const kept = Object.keys(was).filter((key) => key !== gone[0]);
  if (kept.some((key) => canonical(was[key]) !== canonical(is[key]))) return "allow-scripts-other-key";
  const name = INSTALL_SCRIPT_PINS.find((pin) => gone[0].startsWith(`${pin}@`) && added[0].startsWith(`${pin}@`));
  if (!name) return "allow-scripts-package";
  if (canonical(was[gone[0]]) !== canonical(is[added[0]])) return "allow-scripts-value";
  const version = pinnedVersion(old, name);
  if (version === null || pinnedVersion(now, name) !== version || added[0] !== `${name}@${version}`) return "allow-scripts-version";
  return null;
}

export function installScriptPinRefusal(before, after) {
  const old = parseJson(before);
  const now = parseJson(after);
  if (!old || !now) return "package-json-unreadable";
  const other = allKeys(old, now).find((key) => key !== "allowScripts" && canonical(old[key]) !== canonical(now[key]));
  return other ? `package-json-key:${other}` : allowScriptsRefusal(old, now);
}

function dependencySectionRefusal(key, was, is) {
  if (!isObject(was) || !isObject(is)) return `package-json-key:${key}`;
  const names = Object.keys(was).sort();
  if (canonical(names) !== canonical(Object.keys(is).sort())) return `package-json-entries:${key}`;
  for (const name of names) {
    if (canonical(was[name]) !== canonical(is[name]) && !isSemverRange(is[name])) return `package-json-range:${key}:${name}`;
  }
  return null;
}

export function packageJsonRefusal(before, after) {
  const old = parseJson(before);
  const now = parseJson(after);
  if (!old || !now) return "package-json-unreadable";
  for (const key of allKeys(old, now)) {
    if (!DEPENDENCY_SECTIONS.includes(key)) {
      if (canonical(old[key]) !== canonical(now[key]) && (key !== "allowScripts" || allowScriptsRefusal(old, now))) return `package-json-key:${key}`;
      continue;
    }
    const why = dependencySectionRefusal(key, old[key], now[key]);
    if (why) return why;
  }
  return null;
}

const LOCK_KEY = /^(?:node_modules\/(?:@[^/]+\/)?[^/@][^/]*\/)*node_modules\/((?:@[^/]+\/)?[^/@][^/]*)$/;
const PACKAGE_NAME = /^(@[a-z0-9][a-z0-9._-]*\/)?[a-z0-9][a-z0-9._-]*$/;
const LOCK_VERSION = /^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?$/;
const INTEGRITY = /^sha512-[A-Za-z0-9+/]+={0,2}$/;

function lockEntryRefusal(key, entry, was) {
  const at = LOCK_KEY.exec(key);
  if (!at || !isObject(entry)) return `lock-key:${key}`;
  if (canonical(isObject(was) ? was.name : undefined) !== canonical(entry.name)) return `lock-name:${key}`;
  const name = entry.name ?? at[1];
  if (typeof name !== "string" || !PACKAGE_NAME.test(name) || typeof entry.version !== "string" || !LOCK_VERSION.test(entry.version)) {
    return `lock-entry:${key}`;
  }
  const tarball = `${NPM_REGISTRY_TARBALL}${name}/-/${name.slice(name.lastIndexOf("/") + 1)}-${entry.version}.tgz`;
  if (entry.link !== undefined || entry.resolved !== tarball) return `lock-resolved:${key}`;
  if (typeof entry.integrity !== "string" || !INTEGRITY.test(entry.integrity)) return `lock-integrity:${key}`;
  return null;
}

function hasForeignResolvedUrl(root) {
  const stack = [root];
  while (stack.length) {
    const node = stack.pop();
    for (const [key, value] of Object.entries(node)) {
      if (key === "resolved" && !(typeof value === "string" && value.startsWith(NPM_REGISTRY_TARBALL))) return true;
      if (value !== null && typeof value === "object") stack.push(value);
    }
  }
  return false;
}

export function lockRefusal(before, after) {
  const old = parseJson(before);
  const now = parseJson(after);
  if (!old || !now) return "lock-unreadable";
  if (!isObject(old.packages) || !isObject(now.packages)) return "lock-packages";
  const keys = Object.keys(now.packages).sort();
  if (canonical(keys) !== canonical(Object.keys(old.packages).sort())) return "lock-packages-changed";
  for (const key of keys) {
    const why = key === "" ? null : lockEntryRefusal(key, now.packages[key], old.packages[key]);
    if (why) return why;
  }
  if (hasForeignResolvedUrl(now)) return "lock-resolved";
  for (const name of keys) {
    if (Object.is(old.packages[name]?.hasInstallScript, true) !== Object.is(now.packages[name]?.hasInstallScript, true)) return `lock-install-script:${name}`;
  }
  return null;
}

const PROJECT = /^([A-Za-z0-9](?:[A-Za-z0-9._-]*[A-Za-z0-9])?)(?![^ \t[(=<>!~;@])/;
const projectOf = (line) => {
  const name = /^[A-Za-z0-9]/.test(line) ? PROJECT.exec(line)?.[1] : null;
  return name ? name.toLowerCase().replace(/[-_.]+/g, "-") : null;
};

const LINE_ENDS = [..."\v\f\x1c\x1d\x1e\x85\u2028\u2029"];
const PLAIN_ENCODINGS = ["utf-8", "utf8", "ascii", "us-ascii"];

function encodingComment(text) {
  if (text.startsWith("\ufeff")) return null;
  const comments = text.split("\n", 2).filter((line) => line.startsWith("#"));
  return comments.map((line) => /coding[:=][ \t]*([-\w.]+)/.exec(line)?.[1]).find(Boolean) ?? null;
}

function formatChanged(before, after) {
  const encoding = encodingComment(after);
  const plain = (encoding ?? "utf-8").toLowerCase().replaceAll("_", "-");
  if (encoding !== encodingComment(before) || !PLAIN_ENCODINGS.includes(plain)) return true;
  return LINE_ENDS.some((end) => after.includes(end)) || /\r(?!\n)/.test(after);
}

const UNNAMED = "<unnamed>";
const requirementName = (code) => projectOf(code) ?? (/^[^-]/.test(code) ? UNNAMED : null);

function requirementHashes(text) {
  const found = new Map();
  let last = [];
  let continued = false;
  for (const raw of text.replace(/^\ufeff/, "").split("\n")) {
    const line = raw.replace(/\r$/, "");
    const code = line.split(/(?:^|[ \t])#/, 1)[0];
    if (!continued) {
      const name = requirementName(code.replace(/^[ \t]+/, ""));
      last = (name && found.get(name)) ?? [];
      if (name) found.set(name, last);
      if (name) last.push(false);
    }
    if (last.length && /(?:^|[ \t])--hash=/.test(code)) last[last.length - 1] = true;
    continued = code === line && line.endsWith("\\");
  }
  return found;
}

function requirementChange(old, now) {
  for (const [name, lines] of now) {
    const had = old.get(name)?.length ?? 0;
    if (!had || (name === UNNAMED && lines.length > had)) return `requirements-new-package:${name}`;
  }
  const bare = (hashed) => hashed.filter((has) => !has).length;
  for (const [name, was] of old) {
    const hashed = now.get(name) ?? [];
    if (hashed.length < was.length) return `requirements-package-removed:${name}`;
    if (was.includes(true) && bare(hashed) > bare(was)) return `requirements-hash-removed:${name}`;
  }
  return null;
}

export function requirementsRefusal(before, after) {
  if (typeof before !== "string" || typeof after !== "string") return "requirements-unreadable";
  if (formatChanged(before, after)) return "requirements-format";
  const kept = new Map();
  for (const line of before.split("\n")) kept.set(line, (kept.get(line) ?? 0) + 1);
  const added = [];
  for (const line of after.split("\n")) {
    if (kept.get(line)) {
      kept.set(line, kept.get(line) - 1);
      continue;
    }
    const text = line.replace(/\r$/, "");
    if (!BLANK_OR_COMMENT.test(text) && !REQUIREMENT.test(text) && !HASH_LINE.test(text)) return "requirements-line";
    if (REQUIREMENT.test(text)) added.push(projectOf(text));
  }
  const removed = new Set([...kept].filter(([, count]) => count > 0).map(([line]) => projectOf(line.replace(/\r$/, ""))));
  const fresh = added.find((name) => !removed.has(name));
  if (fresh !== undefined) return `requirements-new-package:${fresh}`;
  return requirementChange(requirementHashes(before), requirementHashes(after));
}

export function fixContentRefusal(path, before, after) {
  const text = String(path ?? "");
  const name = text.slice(text.lastIndexOf("/") + 1);
  if (name === "package.json") return packageJsonRefusal(before, after);
  if (name === "package-lock.json" || name === "npm-shrinkwrap.json") return lockRefusal(before, after);
  if (/^requirements[^/]*\.(txt|in)$/.test(name)) return requirementsRefusal(before, after);
  return "content-unchecked";
}

export async function fixRefusal(files, config, { entry, text }) {
  for (const file of files) {
    const path = String(file?.filename ?? "");
    if (file?.status !== "modified" || file.previous_filename) return `fix-status:${path}`;
    if (!inFixScope(path, config)) return `fix-scope:${path}`;
    if (!isFixFile(await entry(path))) return `fix-mode:${path}`;
    const why = fixContentRefusal(path, await text("before", path), await text("after", path));
    if (why) return `fix-content:${path}:${why}`;
  }
  return null;
}

function actionsFile(path, config) {
  return config.some(([eco, folder]) => {
    if (eco !== "github-actions") return false;
    if (folder.replace(/^\/+|\/+$/g, "") === "") {
      return WORKFLOW.test(path) || (path.startsWith(".github/actions/") && ACTION.test(path));
    }
    return ACTION.test(path) && inDirectory(path, folder);
  });
}

export function usesOnly(patch) {
  const changed = String(patch ?? "")
    .split("\n")
    .filter((line) => /^[+-]/.test(line) && !/^(\+\+\+|---)/.test(line));
  return changed.length > 0 && changed.every((line) => USES_LINE.test(line));
}

export function contentReason(files, config, extra = new Set()) {
  const pairs = config ?? [];
  for (const file of files) {
    const paths = [...new Set([file.filename, file.previous_filename].filter(Boolean).map(String))].sort();
    for (const path of paths) {
      if (extra.has(path)) {
        continue;
      }
      const name = path.slice(path.lastIndexOf("/") + 1);
      const manifest = pairs.some(([eco, folder]) => MANIFESTS[eco]?.test(name) && inDirectory(path, folder));
      if (!manifest && !(actionsFile(path, pairs) && usesOnly(file.patch))) {
        return `dependabot-content:${path}`;
      }
    }
  }
  return null;
}

export function contentStep({ commits = [], commitFiles = () => null, files, config, changedFiles }) {
  const extra = new Set();
  for (const item of commits) {
    if (isDependabotCommit(item)) {
      continue;
    }
    const sha = String(item?.sha ?? "");
    const touched = commitFiles(sha);
    if (!Array.isArray(touched)) {
      return `dependabot-commit-files-unreadable:${sha.slice(0, 12)}`;
    }
    const gated = touched.find((p) => p === ".github" || p.startsWith(".github/"));
    if (gated) {
      return `dependabot-fix-content:${gated}`;
    }
    for (const path of touched) extra.add(path);
  }
  if (config == null) {
    return "dependabot-config-unreadable";
  }
  if (!Number.isInteger(changedFiles) || changedFiles !== files.length) {
    return "dependabot-content:files-incomplete";
  }
  return contentReason(files, config, extra);
}

export const STANDARDS_POLICY_PATH = "components/dependabot-policy/policy.json";
export const policyPath = (env, fallback) => (env.STANDARDS_DIR ? `${env.STANDARDS_DIR}/${STANDARDS_POLICY_PATH}` : fallback);
export const POLICY_UNREADABLE = "dependabot-policy-unreadable";
const BRANCH_ECOSYSTEMS = Object.freeze({ npm_and_yarn: "npm", github_actions: "github-actions" });
const REVIEW_ONLY_KEYS = ["repository", "ecosystem", "directory", "dependency", "control"];

function entryCovers(entry, path) {
  return inDirectory(path, entry.directory) || (entry.ecosystem === "github-actions" && actionsFile(path, [[entry.ecosystem, entry.directory]]));
}

export function reviewOnly(policy, repository, headRef, updates, paths) {
  const entries = policy?.autoMerge?.reviewOnly;
  if (!Array.isArray(entries) || !entries.every((e) => e !== null && typeof e === "object" && REVIEW_ONLY_KEYS.every((k) => typeof e[k] === "string"))) {
    return { reasons: [POLICY_UNREADABLE], entries: [] };
  }
  const segment = ECOSYSTEM.exec(String(headRef ?? ""))?.[1] ?? "";
  const ecosystem = Object.hasOwn(BRANCH_ECOSYSTEMS, segment) ? BRANCH_ECOSYSTEMS[segment] : segment;
  const names = new Set(updates.map((u) => u.name));
  const reasons = [];
  const matched = [];
  for (const entry of entries) {
    const reason = `review-only:${entry.dependency}`;
    if (
      entry.repository.toLowerCase() === String(repository).toLowerCase() &&
      entry.ecosystem === ecosystem &&
      names.has(entry.dependency) &&
      (paths === null || paths.some((path) => entryCovers(entry, path))) &&
      !reasons.includes(reason)
    ) {
      reasons.push(reason);
      matched.push(entry);
    }
  }
  return { reasons, entries: matched };
}

export function isSecurityUpdate({ labels = [], body = "" }) {
  return (
    labels.some((label) => String(label).toLowerCase() === "security") ||
    /\bsecurity advisory\b|\bGHSA(-[0-9a-z]{4}){3}\b|\bCVE-\d{4}-\d{4,}\b/i.test(String(body))
  );
}

function collectCommitMetadata(commits) {
  let metadata = null;
  for (const item of commits ?? []) {
    if (!isDependabotCommit(item)) continue;
    const message = String(item.commit?.message ?? "");
    const entries = parseMetadata(message);
    if (entries === null) continue;
    const resolveMajor = (u) => {
      const jump = subjectJump(message, u);
      return { ...u, major: jump && isMajor(...jump), firstMajor: jump && isFirstMajor(...jump) };
    };
    metadata = [...(metadata ?? []), ...entries.map((u) => (u.major === null ? resolveMajor(u) : u))];
  }
  return metadata;
}

function resolveUpdates(metadata, titled, reasons) {
  const updates = metadata?.length ? metadata : titled;
  if (!updates?.length) {
    reasons.push("unparsed-updates");
    return [];
  }
  if (metadata?.length && titled?.length) {
    const byName = new Map(titled.map((u) => [u.name, u.major]));
    const names = new Set(metadata.map((u) => u.name));
    if (names.size !== byName.size || [...names].some((name) => !byName.has(name)) || metadata.some((u) => byName.get(u.name) !== u.major)) {
      reasons.push("sources-disagree");
    }
  }
  return updates;
}

function appendUpdateReasons(updates, ecosystem, own, reasons) {
  for (const update of updates) {
    if (update.major === null) reasons.push(`unparsed-version:${update.name}`);
    else if (update.major) reasons.push(`major:${update.name}`);
    if (ecosystem === "github_actions" && !own && !ACTIONS_PUBLISHERS.includes(update.name.split("/")[0])) {
      reasons.push(`publisher:${update.name}`);
    }
  }
}

function appendFileReasons(pr, reasons) {
  if (!Array.isArray(pr.files)) return;
  const listed = (pr.commits ?? []).length;
  if (!Number.isInteger(pr.totalCommits) || pr.totalCommits !== listed) {
    reasons.push(`commits-listed:${listed}-of:${pr.totalCommits}`);
  }
  const refusal = commitsRefusal(pr.commits ?? []);
  if (refusal) reasons.push(refusal);
  const content = contentStep(pr);
  if (content) reasons.push(content);
}

export function classify(pr) {
  if (pr.author !== DEPENDABOT_LOGIN) {
    return null;
  }
  const ecosystem = ECOSYSTEM.exec(String(pr.headRef ?? ""))?.[1] ?? "";
  const metadata = collectCommitMetadata(pr.commits);
  const titled = parseTitle(pr.title, pr.body);
  const reasons = [];
  let updates = resolveUpdates(metadata, titled, reasons);
  const own = allOwn(updates, ownGlobs(pr.policy));
  if (own) {
    updates = updates.map((u) => (u.major && Object.is(u.firstMajor, false) ? { ...u, major: false } : u));
  }
  appendUpdateReasons(updates, ecosystem, own, reasons);
  if (RED.has(pr.ciStatus)) reasons.push("ci-status-red");
  appendFileReasons(pr, reasons);
  const whole = Array.isArray(pr.files) && pr.config != null && pr.changedFiles === pr.files.length;
  const paths = whole ? pr.files.flatMap((f) => [f.filename, f.previous_filename].filter(Boolean).map(String)) : null;
  const listed = reviewOnly(pr.policy ?? null, pr.repository ?? "", pr.headRef, updates, paths);
  reasons.push(...listed.reasons);
  return {
    tier: reasons.length === 0 ? "auto" : "review",
    reasons,
    ecosystem,
    updates,
    security: isSecurityUpdate(pr),
    reviewOnly: listed.entries,
  };
}

export const PROVENANCE_TIMEOUT_MS = 10_000;
export const PROVENANCE_CALL_CAP = 20;
const PROVENANCE_ECOSYSTEMS = Object.freeze({ npm_and_yarn: "npm", pip: "pip" });
const NPM_REGISTRY = "https://registry.npmjs.org";
const PYPI = "https://pypi.org";
const SIMPLE_JSON = "application/vnd.pypi.simple.v1+json";
const INTEGRITY_JSON = "application/vnd.pypi.integrity.v1+json";
const SLSA = /^https:\/\/slsa\.dev\/provenance\/v/;
const NPM_STABLE = /^\d+\.\d+\.\d+$/;
const PIP_STABLE = /^\d+(\.\d+)*(\.post\d+)?$/;

class Unreadable extends Error {}

export async function registryFetch(url, accept) {
  const response = await fetch(url, { headers: { accept }, signal: AbortSignal.timeout(PROVENANCE_TIMEOUT_MS) });
  if (!response.ok) {
    throw new Unreadable(`HTTP ${response.status}`);
  }
  return response.json();
}

const repoName = (url) =>
  String(url)
    .replace(/^git\+/, "")
    .replace(/^https:\/\/github\.com\//i, "")
    .replace(/\.git$/, "")
    .toLowerCase();
const npmPath = (name) => (name.startsWith("@") ? `@${encodeURIComponent(name.slice(1))}` : encodeURIComponent(name));
const changed = (name, before, now) => (now === null ? `provenance-missing:${name}` : now === before ? null : `provenance-changed:${name}`);

async function npmIdentity(name, version, manifest, get) {
  if (manifest?.dist?.attestations?.url) {
    const body = await get(`${NPM_REGISTRY}/-/npm/v1/attestations/${npmPath(name)}@${encodeURIComponent(version)}`, "application/json");
    const slsa = (body?.attestations ?? []).find((item) => SLSA.test(String(item?.predicateType)));
    const payload = slsa?.bundle?.dsseEnvelope?.payload;
    if (typeof payload !== "string") {
      throw new Unreadable("no SLSA provenance");
    }
    const predicate = JSON.parse(Buffer.from(payload, "base64").toString("utf8"))?.predicate;
    const workflow = predicate?.buildDefinition?.externalParameters?.workflow;
    if (typeof workflow?.repository === "string" && typeof workflow?.path === "string") {
      return `workflow:${repoName(workflow.repository)}:${workflow.path}`;
    }
    const source = predicate?.invocation?.configSource;
    if (typeof source?.uri === "string" && typeof source?.entryPoint === "string") {
      return `workflow:${repoName(source.uri.replace(/@[^@]*$/, ""))}:${source.entryPoint}`;
    }
    throw new Unreadable("no workflow in the provenance");
  }
  const trusted = manifest?._npmUser?.trustedPublisher;
  return typeof trusted?.oidcConfigId === "string" ? `trusted-publisher:${trusted.id ?? ""}:${trusted.oidcConfigId.replace(/^oidc:/, "")}` : null;
}

async function npmReason({ name, version }, get) {
  const doc = await get(`${NPM_REGISTRY}/${npmPath(name)}`, "application/json");
  const versions = doc?.versions;
  const time = doc?.time;
  const at = Date.parse(time?.[version]);
  if (!versions?.[version] || Number.isNaN(at)) {
    throw new Unreadable("the new version is not in the packument");
  }
  const now = await npmIdentity(name, version, versions[version], get);
  const earlier = Object.keys(versions)
    .filter((v) => NPM_STABLE.test(v) && Date.parse(time[v]) < at)
    .sort((a, b) => Date.parse(time[b]) - Date.parse(time[a]));
  for (const v of earlier) {
    const before = await npmIdentity(name, v, versions[v], get);
    if (before !== null) {
      return changed(name, before, now);
    }
  }
  return null;
}

function pipVersion(filename) {
  const wheel = /^[^-]+-([^-]+)-.+\.whl$/.exec(filename);
  const sdist = /^.+-([^-]+)\.(tar\.gz|zip)$/.exec(filename);
  return (wheel?.[1] ?? sdist?.[1])?.toLowerCase() ?? null;
}

async function pipIdentity(entry, get) {
  const url = entry.provenance.sort((a, b) => (a[0] < b[0] ? -1 : a[0] > b[0] ? 1 : 0))[0]?.[1];
  if (url === undefined) {
    return null;
  }
  if (!url.startsWith(`${PYPI}/integrity/`)) {
    throw new Unreadable("a provenance URL off PyPI");
  }
  const publisher = (await get(url, INTEGRITY_JSON))?.attestation_bundles?.[0]?.publisher;
  if (![publisher?.kind, publisher?.repository, publisher?.workflow].every((field) => typeof field === "string")) {
    throw new Unreadable("no publisher in the provenance");
  }
  return `${publisher.kind}:${publisher.repository.toLowerCase()}:${publisher.workflow}`;
}

async function pipReason({ name, version }, get) {
  const doc = await get(`${PYPI}/simple/${name.toLowerCase().replace(/[-_.]+/g, "-")}/`, SIMPLE_JSON);
  if (!Array.isArray(doc?.files)) {
    throw new Unreadable("no files in the simple index");
  }
  const byVersion = new Map();
  for (const file of doc.files) {
    const v = pipVersion(String(file?.filename ?? ""));
    if (v === null || file.yanked) {
      continue;
    }
    const entry = byVersion.get(v) ?? { at: Number.POSITIVE_INFINITY, provenance: [] };
    entry.at = Math.min(entry.at, Date.parse(file["upload-time"]));
    if (typeof file.provenance === "string") {
      entry.provenance.push([String(file.filename), file.provenance]);
    }
    byVersion.set(v, entry);
  }
  const current = byVersion.get(String(version).toLowerCase());
  if (!current || !Number.isFinite(current.at)) {
    throw new Unreadable("the new version is not in the simple index");
  }
  const now = await pipIdentity(current, get);
  const earlier = [...byVersion]
    .filter(([v, entry]) => PIP_STABLE.test(v) && entry.at < current.at)
    .sort((a, b) => b[1].at - a[1].at);
  for (const [, entry] of earlier) {
    const before = await pipIdentity(entry, get);
    if (before !== null) {
      return changed(name, before, now);
    }
  }
  return null;
}

export async function provenanceReasons(updates, segment, get = registryFetch, cap = PROVENANCE_CALL_CAP) {
  if (!Object.hasOwn(PROVENANCE_ECOSYSTEMS, segment)) {
    return [];
  }
  const reason = PROVENANCE_ECOSYSTEMS[segment] === "npm" ? npmReason : pipReason;
  let calls = 0;
  const counted = (url, accept) => {
    calls += 1;
    if (calls > cap) {
      throw new Unreadable("past the call cap");
    }
    return get(url, accept);
  };
  const reasons = [];
  for (const update of updates) {
    try {
      if (typeof update.version !== "string" || update.version === "") {
        throw new Unreadable("no version");
      }
      const found = await reason(update, counted);
      if (found) reasons.push(found);
    } catch {
      reasons.push(`provenance-unreadable:${update.name}`);
    }
  }
  return reasons;
}

export async function withProvenance(classification, reasonsOf = provenanceReasons) {
  if (classification?.tier !== "auto") {
    return classification;
  }
  const reasons = await reasonsOf(classification.updates, classification.ecosystem);
  return reasons.length ? { ...classification, tier: "review", reasons } : classification;
}

export const CLASSIFIER_GAPS = Object.freeze(["unparsed-updates", "sources-disagree", "dependabot-config-unreadable", POLICY_UNREADABLE]);
export function classifierGaps(reasons) {
  const gap = (r) => CLASSIFIER_GAPS.includes(r) || r.startsWith("provenance-unreadable:");
  return reasons.length > 0 && reasons.every(gap) ? [...reasons] : [];
}
