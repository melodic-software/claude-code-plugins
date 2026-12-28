import { spawnSync } from "node:child_process";
import { existsSync, mkdtempSync, readFileSync, realpathSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join, posix, resolve } from "node:path";
import { fileURLToPath } from "node:url";

import { approvalFor, isRecord, isStringList } from "./mod-policy.mjs";
import {
  effectivePlugins,
  MARKETPLACE_MANIFEST,
  PLUGIN_MANIFEST,
  pluginFiles,
} from "./plugin-files.mjs";

const DEFAULT_HOOKS_FILE = "hooks/hooks.json";
const PLUGIN_ROOT_PREFIX = /^\$\{CLAUDE_PLUGIN_ROOT\}\//;
const REPOSITORY_URL = "https://github.com/melodic-software/claude-code-plugins.git";
const VALIDATOR_ROOT = fileURLToPath(new URL("../..", import.meta.url));
const RELEASE_REF = "dist";
const RELEASE_BRANCH = `refs/heads/${RELEASE_REF}`;
const RELEASE_TRACKING_REF = `refs/remotes/origin/${RELEASE_REF}`;
const RELEASE_REFSPEC = `${RELEASE_REF}:${RELEASE_TRACKING_REF}`;
const FETCH_RELEASE = `\`git fetch origin ${RELEASE_REFSPEC}\``;
const UNSHALLOW_RELEASE = `\`git fetch --unshallow origin ${RELEASE_REFSPEC}\``;
const COMMIT_SHA = /^[0-9a-f]{40}$/;
const OFFLINE_VARIABLE = "MOD_GATE_OFFLINE";
const GIT_TIMEOUT_MS = 20_000;
const FETCH_RETRY_MIN_DELAY_MS = 150;
const FETCH_RETRY_JITTER_MS = 200;
const GIT_MAX_OUTPUT_BYTES = 64 * 1024 * 1024;
const GIT_SAFE_CONFIG = ["core.hooksPath=/dev/null", "core.fsmonitor=false"];
const FETCH_SAFE_CONFIG = ["protocol.ext.allow=never", "protocol.file.allow=never"];
const REPOSITORY_VARIABLES = new Set([
  "GIT_ALTERNATE_OBJECT_DIRECTORIES",
  "GIT_COMMON_DIR",
  "GIT_DIR",
  "GIT_GRAFT_FILE",
  "GIT_INDEX_FILE",
  "GIT_NAMESPACE",
  "GIT_OBJECT_DIRECTORY",
  "GIT_SHALLOW_FILE",
  "GIT_WORK_TREE",
]);
const PLUGIN_NAME = /^[a-z0-9]+(?:-[a-z0-9]+)*$/;
const HANDLER_FIELDS = Object.freeze({
  command: ["command"],
  http: ["url"],
  prompt: ["prompt"],
  agent: ["prompt"],
  mcp_tool: ["server", "tool"],
});

const DIRECT = Object.freeze(["command", "http", "mcp_tool"]);
const DIRECT_OR_MODEL = Object.freeze([...DIRECT, "prompt", "agent"]);
const GUARD_HANDLERS = Object.freeze({
  ConfigChange: DIRECT,
  Elicitation: DIRECT,
  ElicitationResult: DIRECT,
  PermissionRequest: DIRECT,
  PostToolBatch: DIRECT_OR_MODEL,
  PreCompact: DIRECT,
  PreModelSwitch: DIRECT,
  PreSkillShellCommand: DIRECT,
  PreToolUse: DIRECT_OR_MODEL,
  Stop: DIRECT_OR_MODEL,
  SubagentStop: DIRECT_OR_MODEL,
  TaskCompleted: DIRECT_OR_MODEL,
  TaskCreated: DIRECT_OR_MODEL,
  TeammateIdle: DIRECT_OR_MODEL,
  UserPromptExpansion: DIRECT_OR_MODEL,
  UserPromptSubmit: DIRECT_OR_MODEL,
  WorktreeCreate: DIRECT,
  WorktreeRemove: DIRECT,
});

const isText = (value) => typeof value === "string" && value.trim() !== "";

function readSource(files, file, problems) {
  try {
    return files.readJson(file);
  } catch (error) {
    problems.push(
      `${JSON.stringify(file)} cannot be read, so its modules are unknown: ${error.message}; make it a JSON file inside the plugin`,
    );
    return null;
  }
}

function hooksFileSource(files, file, problems) {
  return { file, base: posix.dirname(file), config: readSource(files, file, problems) };
}

function manifestHookSources(files, problems) {
  if (!files.has(PLUGIN_MANIFEST)) return [];
  const hooks = readSource(files, PLUGIN_MANIFEST, problems)?.hooks;
  return [hooks].flat().flatMap((entry) => {
    if (entry === undefined || entry === null) return [];
    if (isRecord(entry)) return [{ file: PLUGIN_MANIFEST, base: ".", config: entry }];
    if (typeof entry === "string") {
      const file = posix.normalize(entry.replace(PLUGIN_ROOT_PREFIX, ""));
      return file === DEFAULT_HOOKS_FILE ? [] : [hooksFileSource(files, file, problems)];
    }
    problems.push(`${PLUGIN_MANIFEST} \`hooks\` holds neither a path nor an object`);
    return [];
  });
}

function modulesOf({ file, base, config }, problems) {
  const modules = config?.modules ?? [];
  if (!isStringList(modules)) {
    problems.push(`${file} \`modules\` is not a list of paths`);
    return [];
  }
  return modules.map((path) => ({ file, path: posix.normalize(posix.join(base, path)) }));
}

const runsInBackground = ({ type, async, asyncRewake }) =>
  type === "command" && (async === true || asyncRewake === true);

function canGuard(event, handler) {
  return (
    isRecord(handler) &&
    !runsInBackground(handler) &&
    GUARD_HANDLERS[event].includes(handler.type) &&
    HANDLER_FIELDS[handler.type].every((field) => isText(handler[field]))
  );
}

function guardedEvents({ config }) {
  const events = isRecord(config?.hooks) ? config.hooks : (config ?? {});
  return Object.keys(GUARD_HANDLERS).filter(
    (event) =>
      Array.isArray(events[event]) &&
      events[event].some(
        (group) =>
          Array.isArray(group?.hooks) && group.hooks.some((handler) => canGuard(event, handler)),
      ),
  );
}

export function readDeclarations(files) {
  const problems = [];
  const sources = manifestHookSources(files, problems);
  if (files.has(DEFAULT_HOOKS_FILE))
    sources.unshift(hooksFileSource(files, DEFAULT_HOOKS_FILE, problems));
  return {
    modules: sources.flatMap((source) => modulesOf(source, problems)),
    settingsEvents: new Set(sources.flatMap(guardedEvents)),
    problems,
  };
}

export function readPluginTree(root) {
  return new Map(
    effectivePlugins(root).map(({ plugin, isLink, files }) => [
      plugin,
      isLink
        ? {
            modules: [],
            settingsEvents: new Set(),
            problems: [`plugins/${plugin} is a symbolic link; replace it with the plugin itself`],
          }
        : readDeclarations(files),
    ]),
  );
}

function sourcePath(source) {
  if (typeof source === "string") return source.replace(/^\.\//, "");
  const isOwnSubdir =
    isRecord(source) &&
    source.source === "git-subdir" &&
    source.url === REPOSITORY_URL &&
    source.ref === RELEASE_REF;
  return isOwnSubdir ? source.path : undefined;
}

const resolvesToOwnPlugin = ({ name, source }) =>
  typeof name === "string" && PLUGIN_NAME.test(name) && sourcePath(source) === `plugins/${name}`;

const isPin = (entry) => isRecord(entry.source) && resolvesToOwnPlugin(entry);
const hasCommitSha = ({ source: { sha } }) => typeof sha === "string" && COMMIT_SHA.test(sha);
const whereOf = (nameOrIndex) => `${MARKETPLACE_MANIFEST}: entry ${JSON.stringify(nameOrIndex)}`;

function runGit({ dir, flags }, args, { config = [], input = "" } = {}) {
  const inherited = Object.entries(process.env).filter(([name]) => !REPOSITORY_VARIABLES.has(name));
  const settings = [...GIT_SAFE_CONFIG, ...config].flatMap((setting) => ["-c", setting]);
  const result = spawnSync("git", [...settings, ...flags, ...args], {
    cwd: dir,
    encoding: "utf8",
    input,
    timeout: GIT_TIMEOUT_MS,
    maxBuffer: GIT_MAX_OUTPUT_BYTES,
    env: {
      ...Object.fromEntries(inherited),
      GIT_CEILING_DIRECTORIES: dirname(dir),
      GIT_NO_LAZY_FETCH: "1",
      GIT_TERMINAL_PROMPT: "0",
    },
  });
  const { status, signal, error } = result;
  return {
    ok: status === 0 && !error,
    status,
    signal,
    stdout: result.stdout?.trimEnd() ?? "",
    stderr: result.stderr?.trim() ?? "",
    error,
  };
}

function failureCause({ status, signal, stderr, error }) {
  if (error) return error.code;
  if (signal) return `git terminated by signal ${signal}`;
  const [diagnostic] = stderr.split(/\p{Cc}/u);
  return (diagnostic || `git ended with status ${status}`)
    .replace(/'?[a-z][a-z0-9+.-]*:\/\/\S+/gi, "<url>")
    .replace(/\b(?:gh[a-z]|github_pat)_\w+/g, "<token>");
}

function checkoutAt(root) {
  const dir = realpathSync(root);
  const checkout = { dir, flags: ["-c", "safe.bareRepository=explicit"] };
  const facts = runGit(checkout, ["rev-parse", "--show-toplevel", "--is-shallow-repository"]);
  if (facts.error || facts.signal || facts.status === null)
    return {
      problem: `git could not inspect the checked directory: ${failureCause(facts)}; make git runnable there and rerun the check`,
    };
  const [top, shallow] = facts.ok ? facts.stdout.split("\n") : [];
  if (top && resolve(top) === dir)
    return { checkout: { ...checkout, isShallow: shallow === "true" } };
  const cause = facts.ok ? "" : ` (${failureCause(facts)})`;
  return {
    problem: `the checked directory is not the top of a readable git repository${cause}; run the check in a clone of ${REPOSITORY_URL} after ${FETCH_RELEASE}`,
  };
}

function releaseTip(repository) {
  for (const ref of [RELEASE_TRACKING_REF, RELEASE_BRANCH]) {
    const tip = runGit(repository, ["rev-parse", "--verify", "--quiet", `${ref}^{commit}`]);
    if (tip.ok) return tip.stdout;
  }
  return null;
}

const originUrl = (checkout) => runGit(checkout, ["remote", "get-url", "origin"]).stdout;

function objectsDirectory(checkout) {
  const args = ["rev-parse", "--path-format=absolute", "--git-path", "objects"];
  return realpathSync(runGit(checkout, args).stdout);
}

function borrowsObjectsOf(lender, borrower) {
  try {
    const [lent, own] = [lender, borrower].map(objectsDirectory);
    return readFileSync(join(own, "info/alternates"), "utf8")
      .split("\n")
      .map((line) => resolve(own, line))
      .some((path) => existsSync(path) && realpathSync(path) === lent);
  } catch {
    return false;
  }
}

function releaseCheckout(checkout) {
  if (releaseTip(checkout) || originUrl(checkout)) return checkout;
  const { checkout: validator } = checkoutAt(VALIDATOR_ROOT);
  return validator && borrowsObjectsOf(validator, checkout) ? validator : checkout;
}

function objectTypes(repository, pins) {
  if (!pins.length) return [];
  const input = pins.map(({ source }) => `${source.sha}:${source.path}\n`).join("");
  const args = ["cat-file", "--batch-check=%(objecttype)"];
  const { ok, stdout } = runGit(repository, args, { input });
  return ok ? stdout.split("\n") : null;
}

function unpublishedPins(repository, pins, hint = "") {
  const tip = releaseTip(repository);
  const history = tip && runGit(repository, ["rev-list", tip]);
  if (!history?.ok) return null;
  const published = new Set(history.stdout.split("\n"));
  const reachable = pins.filter(({ source }) => published.has(source.sha));
  const types = objectTypes(repository, reachable);
  if (!types) return null;
  const typeOf = new Map(reachable.map((pin, index) => [pin, types[index]]));
  return pins
    .filter((pin) => typeOf.get(pin) !== "tree")
    .map((pin) => {
      const { sha, path } = pin.source;
      const fault = typeOf.has(pin)
        ? `has no directory ${path}`
        : `is not reachable from ${RELEASE_REF}`;
      return `${whereOf(pin.name)} pins \`sha\` ${sha}, which ${fault}; pin a commit on ${RELEASE_REF} that holds ${path}${hint}`;
    });
}

function mayFetchRelease(checkout, allowRemoteFetch) {
  if (!allowRemoteFetch || process.env[OFFLINE_VARIABLE] === "1") return false;
  const withoutSuffix = (url) => url.replace(/(?:\.git)?\/?$/, "");
  return withoutSuffix(originUrl(checkout)) === withoutSuffix(REPOSITORY_URL);
}

function fetchRelease(repository) {
  const init = runGit(repository, ["init", "--quiet", "--bare", "--template="]);
  if (!init.ok) return init;
  const options = ["--quiet", "--no-tags", "--no-auto-maintenance", "--filter=blob:none"];
  const args = ["fetch", ...options, REPOSITORY_URL, `${RELEASE_BRANCH}:${RELEASE_BRANCH}`];
  const attempt = () => runGit(repository, args, { config: FETCH_SAFE_CONFIG });
  const first = attempt();
  if (first.ok) return first;
  const delay = FETCH_RETRY_MIN_DELAY_MS + Math.floor(Math.random() * FETCH_RETRY_JITTER_MS);
  Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, delay);
  return attempt();
}

function unpublishedOnRemote(pins) {
  const dir = mkdtempSync(join(tmpdir(), "mod-gate-dist-"));
  const repository = { dir, flags: [`--git-dir=${dir}`] };
  try {
    const fetched = fetchRelease(repository);
    if (!fetched.ok) return { cause: failureCause(fetched) };
    const failures = unpublishedPins(repository, pins);
    return failures ? { failures } : { cause: `its ${RELEASE_REF} history is unreadable` };
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

function pinFailures(root, pins, { allowRemoteFetch = true } = {}) {
  if (!pins.length) return [];
  const unresolved = `${MARKETPLACE_MANIFEST}: the git-subdir \`sha\` pins cannot be checked against ${RELEASE_REF}:`;
  const { checkout: checked, problem } = checkoutAt(root);
  if (problem) return [`${unresolved} ${problem}`];
  const checkout = releaseCheckout(checked);
  const hint = checkout.isShallow
    ? `; the local ${RELEASE_REF} history is shallow, so ${UNSHALLOW_RELEASE} may supply the commit`
    : `, or run ${FETCH_RELEASE} if the local ${RELEASE_REF} is behind`;
  const local = unpublishedPins(checkout, pins, hint);
  if (local?.length === 0) return [];
  const unverified = local ?? [
    `${unresolved} the checkout has no ${RELEASE_REF} ref and none was fetched from ${REPOSITORY_URL}; run ${FETCH_RELEASE}`,
  ];
  if (!mayFetchRelease(checkout, allowRemoteFetch)) return unverified;
  const { failures, cause } = unpublishedOnRemote(pins);
  return (
    failures ?? unverified.map((line) => `${line}; fetching ${REPOSITORY_URL} failed: ${cause}`)
  );
}

function entryFailures(entry, index) {
  const where = whereOf(entry.name ?? index);
  const failures = [];
  if (!resolvesToOwnPlugin(entry))
    failures.push(
      `${where} has a \`source\` that does not resolve to plugins/<its name>, the only place the plugin checks read; use "./plugins/<name>", or a git-subdir of ${REPOSITORY_URL} at ref ${RELEASE_REF} with path "plugins/<name>"`,
    );
  if (isPin(entry) && !hasCommitSha(entry))
    failures.push(
      `${where} has no valid \`sha\`, so its content is not pinned; set it to the 40-character lowercase hex SHA of a commit on ${RELEASE_REF}`,
    );
  if (Object.hasOwn(entry, "hooks"))
    failures.push(
      `${where} has a \`hooks\` field, which the plugin checks do not read; move it to the plugin's ${DEFAULT_HOOKS_FILE}`,
    );
  return failures;
}

export function marketplaceFailures(root, options) {
  const files = pluginFiles(root);
  if (!files.has(MARKETPLACE_MANIFEST)) return [];
  let plugins;
  try {
    plugins = files.readJson(MARKETPLACE_MANIFEST)?.plugins;
  } catch (error) {
    return [
      `${MARKETPLACE_MANIFEST} cannot be read, so the hooks of its entries are unknown: ${error.message}; make it a regular JSON file inside the repository`,
    ];
  }
  if (!Array.isArray(plugins) || !plugins.every(isRecord))
    return [
      `${MARKETPLACE_MANIFEST}: \`plugins\` is not a list of objects, so the hooks of its entries are unknown; make each entry an object in that list`,
    ];
  const pins = plugins.filter((entry) => isPin(entry) && hasCommitSha(entry));
  return [...plugins.flatMap(entryFailures), ...pinFailures(root, pins, options)];
}

export function modPlugins(tree) {
  return [...tree].filter(([, { modules }]) => modules.length).map(([plugin]) => plugin);
}

function guardEvents(policy, { settingsEvents }) {
  return policy.settingsGuardEvents.filter((event) => settingsEvents.has(event));
}

function modFailures(policy, plugin, declared) {
  const present = guardEvents(policy, declared);
  const approved = approvalFor(policy, plugin).settingsGuards;
  return [
    ...present
      .filter((event) => !approved.includes(event))
      .map(
        (event) =>
          `${plugin}: declares \`modules\` beside a ${event} settings hook; keep guards in a plugin without a mod, or have a reviewer add "${event}" to mods.${plugin}.settingsGuards`,
      ),
    ...approved
      .filter((event) => !present.includes(event))
      .map(
        (event) =>
          `${plugin}: stale approval: no ${event} settings hook is left; restore the guard, or remove it from mods.${plugin}.settingsGuards`,
      ),
  ];
}

function guardPluginFailures(policy, plugin, declared) {
  const failures = [];
  if (declared.modules.length) {
    const sources = [...new Set(declared.modules.map(({ file }) => file))].join(", ");
    failures.push(
      `${plugin}: a guard plugin may not declare \`modules\` (${sources}); remove the entry and keep the guard a settings hook, so it also runs where mods are off`,
    );
  }
  if (!guardEvents(policy, declared).length)
    failures.push(
      `${plugin}: no settings hook on a guard event is left; restore the guard, or have a reviewer remove ${plugin} from guardPlugins`,
    );
  return failures;
}

function unlistedGuardFailures(policy, plugin, declared) {
  const events = guardEvents(policy, declared).join(", ");
  return events
    ? [
        `${plugin}: has a settings hook that can refuse an action (${events}) but is not protected; add ${plugin} to guardPlugins`,
      ]
    : [];
}

function pluginFailures(policy, plugin, declared) {
  if (policy.guardPlugins.includes(plugin)) return guardPluginFailures(policy, plugin, declared);
  if (declared.modules.length) return modFailures(policy, plugin, declared);
  return unlistedGuardFailures(policy, plugin, declared);
}

export function declarationFailures(tree, policy) {
  const failures = [...tree].flatMap(([plugin, declared]) => [
    ...declared.problems.map((problem) => `${plugin}: ${problem}`),
    ...pluginFailures(policy, plugin, declared),
  ]);
  for (const plugin of policy.guardPlugins) {
    if (!tree.has(plugin))
      failures.push(`${plugin}: stale guardPlugins entry: no such plugin; rename or remove it`);
  }
  for (const plugin of Object.keys(policy.mods)) {
    if (!tree.get(plugin)?.modules.length)
      failures.push(`${plugin}: stale approval: the plugin declares no mod; remove mods.${plugin}`);
  }
  return failures;
}
