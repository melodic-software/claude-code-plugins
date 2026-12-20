// GENERATED from lib/git-hooks/detection.mjs by scripts/sync-shared-copies.sh. Do not edit this copy:
// edit the canonical source, then rerun the script.
import { existsSync } from "node:fs";
import path from "node:path";
import {
  assetName,
  CONFIG_HOOK_EVENTS,
  configBool,
  configHookDir,
  configPath,
  git,
  hasConfigHooks,
  hookCommand,
  hookName,
  HUSKY_NET_TASKS,
  LEFTHOOK_NAMES,
  LIB_NAME,
  lefthookFile,
  lefthookHook,
  lf,
  MANAGERS,
  markerText,
  posix,
  readText,
  runLine,
  SHARED_DIR,
  symlinkOnPath,
} from "./common.mjs";
import { isDispatcher } from "./dispatcher.mjs";
import { copyState, readStamp, sourceHash } from "./manifest.mjs";

const FOREIGN = [
  { manager: "pre-commit", files: [".pre-commit-config.yaml", ".pre-commit-config.yml"] },
  {
    manager: "simple-git-hooks",
    files: [".simple-git-hooks.json", ".simple-git-hooks.js", ".simple-git-hooks.cjs", "simple-git-hooks.json"],
    packageKey: "simple-git-hooks",
  },
  { manager: "overcommit", files: [".overcommit.yml"] },
  { manager: "husky-v4", files: [".huskyrc", ".huskyrc.json", ".huskyrc.js", "husky.config.js"], packageKey: "husky" },
];

export const MASTER_DECLINE_KEY = "checks.git-hooks.declined";
export const declineKey = (plugin, entry) => `checks.${plugin.name}.${entry.name}.declined`;
export const isHuskyPath = (p) => /^\.husky(\/_)?\/?$/.test(p);

let remoteVerdictFn = null;
export function setRemoteVerdict(fn) {
  remoteVerdictFn = fn;
}

function packageKeys(top) {
  try {
    return Object.keys(JSON.parse(readText(path.join(top, "package.json"))) ?? {});
  } catch {
    return [];
  }
}

function foreignEvidence(top) {
  const keys = packageKeys(top);
  return FOREIGN.flatMap((f) => {
    const hits = f.files.filter((file) => existsSync(path.join(top, file)));
    if (f.packageKey && keys.includes(f.packageKey)) hits.push(`package.json "${f.packageKey}"`);
    return hits.map((hit) => ({ manager: f.manager, evidence: hit }));
  });
}

function managerEvidence(info) {
  const found = [];
  const config = LEFTHOOK_NAMES.find((n) => existsSync(path.join(info.top, n)));
  if (config) found.push({ manager: "lefthook", evidence: config });
  if (isHuskyPath(info.hooksPath)) found.push({ manager: "husky", evidence: `core.hooksPath=${info.hooksPath}` });
  else if (existsSync(path.join(info.top, ".husky"))) found.push({ manager: "husky", evidence: ".husky/" });
  // Husky.Net runs .husky/<event> as husky does: https://alirezanet.github.io/Husky.Net/guide/getting-started.html
  if (existsSync(path.join(info.top, HUSKY_NET_TASKS))) found.push({ manager: "husky", evidence: HUSKY_NET_TASKS });
  if (info.hooksPath === SHARED_DIR) found.push({ manager: "plain", evidence: `core.hooksPath=${SHARED_DIR}` });
  else if (info.hooksPath && !isHuskyPath(info.hooksPath)) {
    found.push({ manager: "unknown", evidence: `core.hooksPath=${info.hooksPath}` });
  }
  return found;
}

export function detect(info) {
  const evidence = [...managerEvidence(info), ...foreignEvidence(info.top)];
  if (evidence.length === 0) return { manager: "plain", evidence };
  const managers = new Set(evidence.map((e) => e.manager));
  const only = [...managers][0];
  const variant = evidence.some((e) => e.evidence === HUSKY_NET_TASKS) ? { variant: "husky.net" } : {};
  if (managers.size === 1 && MANAGERS.includes(only)) return { manager: only, evidence, ...variant };
  return { manager: "conflict", evidence, ...variant };
}

export function layout(info, scope, manager) {
  const shared = path.join(info.top, SHARED_DIR);
  if (scope === "shared") return { root: shared, dispatchDir: shared };
  if (manager === "plain" && info.hooksPath === SHARED_DIR) {
    return { root: path.join(shared, "local"), dispatchDir: shared };
  }
  return { root: info.hooksDir, dispatchDir: info.hooksDir };
}

export function entryPaths(info, plugin, entry, scope, manager) {
  const { root, dispatchDir } = layout(info, scope, manager);
  const dir = path.join(root, plugin.name);
  return {
    root,
    anchor: root === info.hooksDir ? root : info.top,
    script: path.join(dir, entry.script),
    lib: path.join(dir, LIB_NAME),
    marker: path.join(root, `${entry.event}.d`, `${plugin.name}.${entry.name}`),
    dispatcher: path.join(dispatchDir, entry.event),
  };
}

export function scopesFor(info) {
  const scopes = [{ scope: "shared", manager: "lefthook" }, { scope: "local", manager: "lefthook" }];
  if (info.hooksPath === SHARED_DIR) scopes.push({ scope: "local", manager: "plain" });
  return scopes;
}

export function copyTargets(info, plugin, entry, scope, manager) {
  const p = entryPaths(info, plugin, entry, scope, manager);
  const dir = path.dirname(p.script);
  const files = [p.lib, ...(entry.assets ?? []).map((a) => path.join(dir, assetName(a))), p.script];
  if (manager === "plain") files.push(p.marker, p.dispatcher);
  if (scope === "shared") files.push(path.join(info.top, ".gitattributes"));
  return { anchor: p.anchor, files };
}

export function unsafeTarget(info, plugin, entry, scope, manager) {
  const { anchor, files } = copyTargets(info, plugin, entry, scope, manager);
  for (const file of files) {
    const link = symlinkOnPath(anchor, file);
    if (link) return link;
  }
  return null;
}

export function hooksDirOwned(info, scope, manager) {
  if (scope !== "local" || manager === "husky" || !info.hooksPath) return null;
  if (manager === "plain" && info.hooksPath === SHARED_DIR) return null;
  return { kind: "hooks-path-owned", hooksPath: info.hooksPath, dir: info.hooksDir };
}

export function declineSources(plugin, entry) {
  const out = plugin.earlierNames.map((from) => ({ from, fromEntry: entry.name }));
  for (const rule of plugin.earlierEntries) {
    if (!rule.to.includes(entry.name)) continue;
    for (const from of [plugin.name, ...plugin.earlierNames]) out.push({ from, fromEntry: rule.from });
  }
  return out;
}

function priorDecline(info, plugin, entry) {
  const values = declineSources(plugin, entry).map((s) => configBool(info, `checks.${s.from}.${s.fromEntry}.declined`));
  return values.includes("true") ? "true" : values.includes("false") ? "false" : "";
}

export const isDeclined = (info, plugin, entry, prior = true) =>
  (configBool(info, declineKey(plugin, entry)) ||
    (prior ? priorDecline(info, plugin, entry) : "") ||
    configBool(info, MASTER_DECLINE_KEY)) === "true";

export function decline(info, plugin, entry, ...rest) {
  let undo = false;
  let global = false;
  let optIn = false;
  if (rest.length === 1 && rest[0] && typeof rest[0] === "object") {
    ({ undo = false, global = false, optIn = false } = rest[0]);
  } else {
    [undo = false, global = false, optIn = false] = rest;
  }
  const scope = [global ? "--global" : "--local"];
  const key = declineKey(plugin, entry);
  const args = undo ? ["config", ...scope, "--unset", key] : ["config", ...scope, key, optIn ? "false" : "true"];
  const r = git(info.top, args);
  return r.ok || (undo && r.status === 5);
}

const FORMAT_PAIR = ["format", "lint"];
const pairEntries = (plugin) =>
  FORMAT_PAIR.map((name) => plugin.entries.find((e) => e.name === name && e.event === "pre-commit"));
const isPaired = (info, plugin, entry) =>
  FORMAT_PAIR.includes(entry.name) && pairEntries(plugin).every((e) => e && !isDeclined(info, plugin, e));

function lefthookSnippet(info, plugin, entry, file) {
  const lines = [`${entry.event}:`, "  jobs:", `    - name: ${plugin.name}-${entry.name}`];
  const args = entry.event === "pre-commit" ? "" : " {0}";
  lines.push(`      run: ${runLine(info, file)}${args}`);
  if (entry.event === "pre-push") lines.push("      use_stdin: true");
  return lines.join("\n");
}

function lefthookGroupSnippet(info, plugin, files) {
  const lines = ["pre-commit:", "  jobs:", `    - name: ${plugin.name}`, "      group:", "        piped: true", "        jobs:"];
  for (let i = 0; i < FORMAT_PAIR.length; i++) {
    lines.push(`          - name: ${plugin.name}-${FORMAT_PAIR[i]}`, `            run: ${runLine(info, files[i])}`);
  }
  return lines.join("\n");
}

function plainWiring(info, plugin, entry, scope, p) {
  const wired = isDispatcher(readText(p.dispatcher)) && lf(readText(p.marker) ?? "") === markerText(plugin, entry);
  return { wired: wired && (scope === "local" || info.hooksPath === SHARED_DIR), decision: null };
}

function pairedLefthookWiring(ctx, entry, file, wiredAt) {
  const { info, plugin, scope } = ctx;
  const scripts = pairEntries(plugin).map((e) => entryPaths(info, plugin, e, scope, "lefthook").script);
  if (scripts.some(wiredAt)) return null;
  if (entry.name !== FORMAT_PAIR[0]) return { wired: false, decision: null };
  const snippet = lefthookGroupSnippet(info, plugin, scripts);
  return { wired: false, decision: { kind: "lefthook-config", entry: entry.name, entries: FORMAT_PAIR, file, snippet } };
}

function unwiredDecision(info, plugin, entry, manager, script) {
  if (manager === "lefthook") {
    return { kind: "lefthook-config", snippet: lefthookSnippet(info, plugin, entry, script) };
  }
  const args = entry.event === "pre-commit" ? "" : ' "$@"';
  return { kind: "husky-config", snippet: `${runLine(info, script)}${args}` };
}

export function wiring(info, plugin, entry, scope, manager) {
  const p = entryPaths(info, plugin, entry, scope, manager);
  if (manager === "plain") return plainWiring(info, plugin, entry, scope, p);
  const file = manager === "lefthook" ? lefthookFile(info, scope) : `.husky/${entry.event}`;
  const text = readText(path.join(info.top, file));
  const wiredAt = (script) => Boolean(text?.includes(configPath(info, script)));
  if (wiredAt(p.script)) return { wired: true, decision: null };
  if (manager === "lefthook" && isPaired(info, plugin, entry)) {
    const paired = pairedLefthookWiring({ info, plugin, scope }, entry, file, wiredAt);
    if (paired) return paired;
  }
  const { kind, snippet } = unwiredDecision(info, plugin, entry, manager, p.script);
  return { wired: false, decision: { kind, entry: entry.name, file, snippet } };
}

export function configHookEvents(info, plugin, entry) {
  const out = git(info.top, ["config", "--null", "--get-all", `hook.${hookName(plugin, entry)}.event`]).out;
  const values = out.split("\0").slice(0, -1);
  return values.slice(values.lastIndexOf("") + 1);
}

export function configHookVerdict(info, plugin, entry) {
  if (!CONFIG_HOOK_EVENTS.includes(entry.event) || !configHookEvents(info, plugin, entry).includes(entry.event)) {
    return null;
  }
  if (!hasConfigHooks(info)) return null;
  const name = hookName(plugin, entry);
  const script = path.join(configHookDir(plugin), entry.script);
  const command = git(info.top, ["config", "--get", `hook.${name}.command`]).out;
  if (command !== hookCommand(script) || configBool(info, `hook.${name}.enabled`) === "false") {
    return { state: "missing", detail: `hook.${name} does not run ${posix(script)} in this repository` };
  }
  const state = copyState(script, entry, sourceHash(plugin, entry));
  return state === "ok" ? { state } : { state, detail: script };
}

export function list(info, plugin) {
  const out = [];
  for (const entry of plugin.entries) {
    const seen = new Set();
    for (const { scope, manager } of scopesFor(info)) {
      const file = entryPaths(info, plugin, entry, scope, manager).script;
      const text = seen.has(file) ? null : readText(file);
      seen.add(file);
      if (text === null) continue;
      out.push({ entryId: entry.name, event: entry.event, scope, file, stamp: readStamp(text)?.hash ?? null });
    }
  }
  return out;
}

export function entryVerdict(info, plugin, entry, manager) {
  if (isDeclined(info, plugin, entry)) return { state: "declined" };
  const remote = plugin.remote && remoteVerdictFn ? remoteVerdictFn(info, plugin, entry) : null;
  if (remote) return remote;
  const hooked = configHookVerdict(info, plugin, entry);
  if (hooked) return hooked;
  const current = sourceHash(plugin, entry);
  const copies = list(info, plugin).filter((c) => c.entryId === entry.name);
  if (copies.length === 0) return { state: "missing", detail: "not installed" };
  const states = copies.map((c) => copyState(c.file, entry, current));
  const wired = () => copies.some((c) => manager !== "conflict" && wiring(info, plugin, entry, c.scope, manager).wired);
  for (const state of ["modified", "stale"]) {
    if (states.includes(state)) return { state, detail: copies[states.indexOf(state)].file, unwired: !wired() };
  }
  return wired() ? { state: "ok" } : { state: "missing", detail: "installed but not wired into the hook manager" };
}
