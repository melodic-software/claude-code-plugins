#!/usr/bin/env node
// GENERATED from lib/git-hooks/install.mjs by scripts/sync-shared-copies.sh. Do not edit this copy:
// edit the canonical source, then rerun the script.
import { spawnSync } from "node:child_process";
import { existsSync, lstatSync, mkdtempSync, readdirSync, realpathSync, rmSync, statSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import process from "node:process";
import { fileURLToPath } from "node:url";
import {
  ATTRIBUTES_LINE,
  assetName,
  CONFIG_HOOK_EVENTS,
  CONFIG_HOOK_FLOOR,
  configBool,
  configHookDir,
  configPath,
  copyMode,
  declineKey,
  dirNames,
  EVENTS,
  git,
  gitAtLeast,
  hasConfigHooks,
  hookCommand,
  hookName,
  HUSKY_NET_TASKS,
  INCLUDE_FILE,
  INCLUDE_IF_RE,
  installHint,
  isDeclined,
  LEFTHOOK_NAMES,
  LIB_NAME,
  layout,
  lefthookFile,
  lefthookHook,
  lf,
  MANAGERS,
  markerText,
  posix,
  readText,
  realOr,
  repoInfo,
  resolvedTools,
  runLine,
  SHARED_DIR,
  scopesFor,
  symlinkOnPath,
  UsageError,
  WORKTREE_INCLUDE_FLOOR,
  writeIfChanged,
} from "./common.mjs";
import { copyState, loadPlugin, marketplaceClone, readStamp, renderCopy, sourceAssets, sourceHash, sourceScript, stampHash, validateEntries } from "./manifest.mjs";
import { dropRetiredConfigHookCopies, leftoverDetail, leftovers, ownDeclines, removeRetired, retiredConfigHookCopies, retiredDetail, retiredLeftovers, supersededDecisions } from "./retirement.mjs";

export { EVENTS, loadPlugin, MANAGERS, readStamp, renderCopy, repoInfo, stampHash, validateEntries };
const SENTINEL = "# checks-dispatcher v1";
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

export const DISPATCHER = `#!/bin/sh
${SENTINEL}
# Runs every check registered for this git hook event: <event>.d/ (this
# directory) and local/<event>.d/ (this clone only). Written by a plugin's
# git-hooks installer; a pre-existing hook kept as <event>.pre-checks runs first.
dir=$(dirname "$0")
event=$(basename "$0")
input=""
if [ "$event" = pre-push ]; then
  input=$(mktemp) || exit 1
  trap 'rm -f "$input"' EXIT
  cat >"$input"
fi
feed() {
  if [ -n "$input" ]; then "$@" <"$input"; else "$@"; fi
}
status=0
if [ -f "$dir/$event.pre-checks" ]; then
  feed "$dir/$event.pre-checks" "$@" || status=1
fi
for base in "$dir" "$dir/local"; do
  for marker in "$base/$event.d"/*; do
    [ -f "$marker" ] || continue
    rel=""
    IFS= read -r rel <"$marker" || [ -n "$rel" ] || continue
    if [ ! -f "$base/$rel" ]; then
      echo "checks: $base/$rel is registered but missing" >&2
      status=1
      continue
    fi
    first=""
    IFS= read -r first <"$base/$rel"
    case "$first" in
    '#!/bin/sh'*) feed sh "$base/$rel" "$@" || status=1 ;;
    *) feed "$base/$rel" "$@" || status=1 ;;
    esac
  done
done
exit $status
`;

export const PRIOR_DISPATCHERS = [
  `#!/bin/sh
${SENTINEL}
# Runs every check registered for this git hook event: <event>.d/ (this
# directory) and local/<event>.d/ (this clone only). Written by a plugin's
# git-hooks installer; a pre-existing hook kept as <event>.pre-checks runs first.
dir=$(dirname "$0")
event=$(basename "$0")
input=""
if [ "$event" = pre-push ]; then
  input=$(mktemp) || exit 1
  trap 'rm -f "$input"' EXIT
  cat >"$input"
fi
feed() {
  if [ -n "$input" ]; then "$@" <"$input"; else "$@"; fi
}
status=0
if [ -f "$dir/$event.pre-checks" ]; then
  feed "$dir/$event.pre-checks" "$@" || status=1
fi
for base in "$dir" "$dir/local"; do
  for marker in "$base/$event.d"/*; do
    [ -f "$marker" ] || continue
    rel=""
    IFS= read -r rel <"$marker" || [ -n "$rel" ] || continue
    if [ ! -f "$base/$rel" ]; then
      echo "checks: $base/$rel is registered but missing" >&2
      status=1
      continue
    fi
    feed bash "$base/$rel" "$@" || status=1
  done
done
exit $status
`,
];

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

const isHuskyPath = (p) => /^\.husky(\/_)?\/?$/.test(p);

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

function entryPaths(info, plugin, entry, scope, manager) {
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

function lefthookSnippet(info, plugin, entry, file) {
  const lines = [`${entry.event}:`, "  jobs:", `    - name: ${plugin.name}-${entry.name}`];
  const args = entry.event === "pre-commit" ? "" : " {0}";
  lines.push(`      run: ${runLine(info, file)}${args}`);
  if (entry.event === "pre-push") lines.push("      use_stdin: true");
  return lines.join("\n");
}

const FORMAT_PAIR = ["format", "lint"];
const pairEntries = (plugin) =>
  FORMAT_PAIR.map((name) => plugin.entries.find((e) => e.name === name && e.event === "pre-commit"));
const isPaired = (info, plugin, entry) =>
  FORMAT_PAIR.includes(entry.name) && pairEntries(plugin).every((e) => e && !isDeclined(info, plugin, e));

function lefthookGroupSnippet(info, plugin, files) {
  const lines = ["pre-commit:", "  jobs:", `    - name: ${plugin.name}`, "      group:", "        piped: true", "        jobs:"];
  for (let i = 0; i < FORMAT_PAIR.length; i++) {
    lines.push(`          - name: ${plugin.name}-${FORMAT_PAIR[i]}`, `            run: ${runLine(info, files[i])}`);
  }
  return lines.join("\n");
}

function wiring(info, plugin, entry, scope, manager) {
  const p = entryPaths(info, plugin, entry, scope, manager);
  if (manager === "plain") {
    const wired = isDispatcher(readText(p.dispatcher)) && lf(readText(p.marker) ?? "") === markerText(plugin, entry);
    return { wired: wired && (scope === "local" || info.hooksPath === SHARED_DIR) };
  }
  const file = manager === "lefthook" ? lefthookFile(info, scope) : `.husky/${entry.event}`;
  const text = readText(path.join(info.top, file));
  const wiredAt = (script) => Boolean(text?.includes(configPath(info, script)));
  const wired = wiredAt(p.script);
  if (wired) return { wired };
  if (manager === "lefthook" && isPaired(info, plugin, entry)) {
    const scripts = pairEntries(plugin).map((e) => entryPaths(info, plugin, e, scope, manager).script);
    if (!scripts.some(wiredAt)) {
      if (entry.name !== FORMAT_PAIR[0]) return { wired };
      const snippet = lefthookGroupSnippet(info, plugin, scripts);
      return { wired, decision: { kind: "lefthook-config", entry: entry.name, entries: FORMAT_PAIR, file, snippet } };
    }
  }
  const snippet =
    manager === "lefthook" ? lefthookSnippet(info, plugin, entry, p.script) : `${runLine(info, p.script)}${entry.event === "pre-commit" ? "" : ' "$@"'}`;
  const kind = manager === "lefthook" ? "lefthook-config" : "husky-config";
  return { wired, decision: { kind, entry: entry.name, file, snippet } };
}

function ciMentions(top, tool) {
  const files = [".gitlab-ci.yml", "azure-pipelines.yml", ".circleci/config.yml"].map((f) => path.join(top, f));
  const wf = path.join(top, ".github", "workflows");
  if (existsSync(wf)) files.push(...readdirSync(wf).map((f) => path.join(wf, f)));
  return files.some((f) => readText(f)?.includes(tool));
}

function toolDecisions(info, plugin, entry) {
  return resolvedTools(info, plugin, entry).flatMap(({ tool, found }) => {
    const out = [];
    if (!found) {
      out.push({ kind: "missing-tool", entry: entry.name, tool, install: installHint(plugin.root, tool) });
    }
    if (!ciMentions(info.top, tool)) out.push({ kind: "no-ci-rerun", entry: entry.name, tool });
    return out;
  });
}

function entryPlan(info, plugin, entry, scope, manager) {
  const decisions = [];
  if (manager === "husky" && scope === "local") {
    decisions.push({ kind: "husky-shared-only", entry: entry.name, detail: "husky has no per-clone hooks; use scope shared" });
    return { actions: [], decisions };
  }
  if (isDeclined(info, plugin, entry)) decisions.push({ kind: "declined", entry: entry.name });
  const p = entryPaths(info, plugin, entry, scope, manager);
  const unsafe = unsafeTarget(info, plugin, entry, scope, manager);
  if (unsafe) decisions.push({ kind: "unsafe-path", entry: entry.name, file: unsafe });
  const state = copyState(p.script, entry, sourceHash(plugin, entry));
  if (state === "modified") decisions.push({ kind: "modified", entry: entry.name, file: p.script });
  if (manager === "plain" && dispatcherState(p.dispatcher) === "modified") {
    decisions.push({ kind: "modified", entry: entry.name, file: p.dispatcher });
  }
  const assets = (entry.assets ?? []).map((a) => path.join(path.dirname(p.script), assetName(a)));
  const action = { op: "copy", entry: entry.name, scope, manager, state, files: [p.script, p.lib, ...assets] };
  if (manager === "plain") action.files.push(p.marker);
  const wire = wiring(info, plugin, entry, scope, manager);
  if (wire.decision) decisions.push(wire.decision);
  decisions.push(...toolDecisions(info, plugin, entry));
  return { actions: [action], decisions };
}

function attributesStep(info) {
  const file = path.join(info.top, ".gitattributes");
  const text = readText(file);
  if (text === null) return { action: { op: "gitattributes", file, line: ATTRIBUTES_LINE } };
  if (text.split(/\r?\n/).includes(ATTRIBUTES_LINE)) return {};
  return { decision: { kind: "gitattributes", file, line: ATTRIBUTES_LINE } };
}

const ignored = (info, rel) => git(info.top, ["check-ignore", "-q", "--no-index", rel]).ok;

function excludeDecision(info, rel) {
  if (ignored(info, rel)) return [];
  return [{ kind: "exclude", file: info.excludeFile, line: `/${rel}` }];
}

function sharedEntries(info, plugin) {
  const dir = path.join(info.top, SHARED_DIR);
  const own = new Map(plugin.entries.map((e) => [`${e.event}.d/${plugin.name}.${e.name}`, e]));
  const isOwn = (rel, file) => own.has(rel) && lf(readText(file) ?? "") === markerText(plugin, own.get(rel));
  const scriptRel = (e) => `${plugin.name}/${e.script}`;
  const genuine = (e) => ["missing", "ok"].includes(copyState(path.join(dir, scriptRel(e)), e, sourceHash(plugin, e)));
  const found = [];
  for (const d of dirNames(dir)) {
    const lower = d.name.toLowerCase();
    if (d.isDir && lower.endsWith(".d")) {
      for (const m of dirNames(path.join(dir, d.name))) {
        const rel = `${d.name}/${m.name}`;
        if (m.isDir) continue;
        if (!isOwn(rel, path.join(dir, rel))) found.push(`${SHARED_DIR}/${rel}`);
        else if (!genuine(own.get(rel))) found.push(`${SHARED_DIR}/${rel}`, `${SHARED_DIR}/${scriptRel(own.get(rel))}`);
      }
      continue;
    }
    if (d.isDir) continue;
    const file = path.join(dir, d.name);
    const dispatcher = ["ours", "prior"].includes(dispatcherState(file));
    if (lower.endsWith(".pre-checks") || (!lower.includes(".") && !dispatcher)) found.push(`${SHARED_DIR}/${d.name}`);
  }
  const local = git(info.top, ["ls-files", "-z", "--", `:(icase)${SHARED_DIR}/local`]).out;
  found.push(...local.split("\0").filter(Boolean));
  return [...new Set(found)].sort();
}

function plainDecisions(info, plugin, scope) {
  const out = [];
  const { dispatchDir } = layout(info, scope, "plain");
  for (const event of new Set(plugin.entries.map((e) => e.event))) {
    const file = path.join(dispatchDir, event);
    if (dispatcherState(file) === "foreign") {
      out.push({ kind: "foreign-hook", file, chainAs: `${file}.pre-checks` });
    }
  }
  if (scope === "shared" && info.hooksPath !== SHARED_DIR) {
    const files = sharedEntries(info, plugin);
    if (files.length) out.push({ kind: "shared-entries", files });
    out.push({ kind: "hooks-path", command: `git config core.hooksPath ${SHARED_DIR}`, perClone: true });
  }
  if (scope === "local" && info.hooksPath === SHARED_DIR) out.push(...excludeDecision(info, `${SHARED_DIR}/local/`));
  return out;
}

function managerDecisions(info, plugin, scope, manager) {
  if (manager === "plain") return plainDecisions(info, plugin, scope);
  if (manager === "husky") {
    return isHuskyPath(info.hooksPath)
      ? []
      : [{ kind: "husky-install", detail: "core.hooksPath is not .husky/_ in this clone; run the project's husky install" }];
  }
  const out = [];
  if (!plugin.entries.some((e) => lefthookHook(info, e.event))) out.push({ kind: "lefthook-install", command: "lefthook install" });
  if (scope === "local") out.push(...excludeDecision(info, lefthookFile(info, "local")));
  return out;
}

function migrateDecision(info, plugin, scope, manager) {
  if (scope !== "shared") return [];
  const files = plugin.entries
    .map((e) => entryPaths(info, plugin, e, "local", manager).script)
    .filter((f) => existsSync(f));
  return files.length ? [{ kind: "migrate", from: "local", files }] : [];
}

const repoName = (url) => path.posix.basename(url.slice(0, url.length - path.posix.extname(url).length));

function remoteSnippet(remote) {
  const lines = ["remotes:", `  - git_url: ${remote.git_url}`, `    ref: ${remote.ref}`, "    refetch_frequency: 1h"];
  return [...lines, "    configs:", `      - ${remote.aggregate ?? remote.config}`].join("\n");
}

function lefthookRemotes(file, text) {
  const unquote = (s) => s.replace(/[ \t]+#.*$/, "").trim().replace(/^(["'])(.*)\1$/, "$2");
  if (/\.jsonc?$/.test(file)) {
    try {
      const remotes = JSON.parse(text.replace(/^[ \t]*\/\/.*$/gm, "")).remotes;
      return Array.isArray(remotes) ? remotes : [];
    } catch {
      return [];
    }
  }
  if (file.endsWith(".toml")) {
    return text
      .split(/^[ \t]*\[\[remotes\]\][ \t]*$/m)
      .slice(1)
      .map((table) => {
        const body = table.split(/^[ \t]*\[/m)[0];
        const val = (key) => new RegExp(`^[ \\t]*${key}[ \\t]*=(.*)$`, "m").exec(body)?.[1];
        const list = /^[ \t]*configs[ \t]*=[ \t]*\[([^\]]*)\]/m.exec(body)?.[1] ?? "";
        const ref = val("ref");
        return { git_url: unquote(val("git_url") ?? ""), ref: ref && unquote(ref), configs: [...list.matchAll(/["']([^"']+)["']/g)].map((m) => m[1]) };
      });
  }
  const block = /^remotes:[ \t]*(?:#.*)?\n((?:[ \t#-].*(?:\n|$)|\n)*)/m.exec(text)?.[1] ?? "";
  const indent = /^([ \t]*)-/m.exec(block)?.[1] ?? "";
  return block
    .split(new RegExp(`^${indent}-[ \\t]+`, "m"))
    .slice(1)
    .map((raw) => {
      const item = raw.replace(/^[ \t]*#.*$/gm, "").replace(/[ \t]+#.*$/gm, "");
      const val = (key) => {
        const v = new RegExp(`(?:^|[\\s{,])${key}:[ \\t]*([^\\n,}]*)`).exec(item)?.[1];
        return v === undefined ? undefined : unquote(v);
      };
      const flow = /(?:^|[\s{,])configs:[ \t]*\[([^\]]*)\]/.exec(item)?.[1].split(",") ?? [];
      const listed = item.split("\n").map((l) => /^[ \t]*-[ \t]+(.*)$/.exec(l)?.[1]).filter((v) => v !== undefined);
      return { git_url: val("git_url"), ref: val("ref"), configs: [...flow, ...listed].map(unquote).filter(Boolean) };
    });
}

function remoteEntry(info, plugin) {
  const { git_url: url, config, aggregate } = plugin.remote;
  const file = lefthookFile(info, "shared");
  return lefthookRemotes(file, readText(path.join(info.top, file)) ?? "").find(
    (r) => r?.git_url === url && Array.isArray(r.configs) && (r.configs.includes(config) || (aggregate !== undefined && r.configs.includes(aggregate))),
  );
}

function remoteRef(info, plugin) {
  const entry = remoteEntry(info, plugin);
  return entry ? String(entry.ref ?? "") : null;
}

function remoteCaches(info, plugin) {
  const { git_url: url, ref } = plugin.remote;
  const names = [ref.replaceAll("-", "--").replaceAll("/", "-"), ref];
  const root = path.join(path.dirname(info.excludeFile), "lefthook-remotes");
  const prefixes = names.map((name) => `${repoName(url)}-${name}`);
  const dirs = existsSync(root) ? readdirSync(root).filter((d) => prefixes.some((p) => d === p || d.startsWith(`${p}-`))) : [];
  return dirs.map((d) => path.join(root, d));
}

function remoteFetched(info, plugin) {
  const { config, aggregate } = plugin.remote;
  const named = remoteEntry(info, plugin)?.configs ?? [];
  const needed = aggregate !== undefined && named.includes(aggregate) ? [aggregate, config] : [config];
  return remoteCaches(info, plugin).some((d) => needed.every((f) => readText(path.join(d, f)) !== null));
}

function globRegex(glob) {
  const escaped = glob.replace(/[.+^${}()|[\]\\]/g, "\\$&");
  return new RegExp(`^${escaped.replace(/\*\*/g, "\0").replace(/\*/g, "[^/]*").replace(/\?/g, "[^/]").replace(/\0/g, ".*")}$`);
}

function aggregatePlugins(info, plugin, consumerNamesAggregate) {
  const { git_url: url, aggregate } = plugin.remote;
  if (aggregate === undefined || !consumerNamesAggregate) return [plugin];
  const tops = [...remoteCaches(info, plugin), path.resolve(plugin.root, "..", ".."), ...marketplaceClone(plugin)];
  const top = tops.find((t) => readText(path.join(t, aggregate)) !== null);
  if (top === undefined) return [plugin];
  const block = /^extends:[ \t]*\n((?:[ \t]+-.*(?:\n|$))*)/m.exec(readText(path.join(top, aggregate)))?.[1] ?? "";
  const globs = [...block.matchAll(/^[ \t]+-[ \t]+["']?([^"'\s#]+)/gm)].map((m) => globRegex(m[1]));
  const dir = path.join(top, "plugins");
  const others = [];
  for (const name of existsSync(dir) ? readdirSync(dir).sort() : []) {
    let other;
    try {
      other = loadPlugin(path.join(dir, name));
    } catch {
      continue;
    }
    const r = other.remote;
    if (other.name === plugin.name || ![url, plugin.remoteDefault].includes(r?.git_url) || r.aggregate !== aggregate) continue;
    if (globs.some((g) => g.test(r.config)) && readText(path.join(top, r.config)) !== null) others.push(other);
  }
  return [plugin, ...others];
}

function sharedLeftovers(info, plugin) {
  const files = plugin.entries.map((e) => entryPaths(info, plugin, e, "shared", "lefthook").script).filter((f) => existsSync(f));
  const config = readText(path.join(info.top, lefthookFile(info, "shared"))) ?? "";
  const jobs = plugin.entries
    .map((e) => `${plugin.name}-${e.name}`)
    .filter((job) => new RegExp(`(name:\\s*(["']?)${job}\\2|^\\s+${job}:)\\s*$`, "m").test(config));
  if (!files.length && !jobs.length) return [];
  return [{ kind: "migrate", from: "shared", dir: `${SHARED_DIR}/${plugin.name}`, files, jobs }];
}

function remotePlan(info, plugin, override) {
  if (!plugin.remote) throw new UsageError(`${plugin.name} names no lefthook remote; use --scope local or shared`);
  const found = detect(info);
  const manager = override ?? (found.evidence.length ? found.manager : "lefthook");
  if (manager === "conflict") {
    return { manager, actions: [], decisions: [{ kind: "manager-conflict", evidence: found.evidence }] };
  }
  if (manager !== "lefthook") {
    return { manager, actions: [], decisions: [{ kind: "remote-needs-lefthook", evidence: found.evidence }] };
  }
  const file = lefthookFile(info, "shared");
  const text = readText(path.join(info.top, file)) ?? "";
  const sourceDir = /\.jsonc?$/.test(file)
    ? /"source_dir"\s*:\s*"([^"]+)"/.exec(text)?.[1]
    : /^source_dir[ \t]*[:=][ \t]*["']?([^"'\s#]+)/m.exec(text)?.[1];
  if (sourceDir && sourceDir.replace(/^\.\//, "").replace(/\/+$/, "") !== ".lefthook") {
    return { manager, actions: [], decisions: [{ kind: "remote-source-dir", file, sourceDir }] };
  }
  const decisions = [];
  const ref = remoteRef(info, plugin);
  if (ref === null) decisions.push({ kind: "lefthook-config", file, snippet: remoteSnippet(plugin.remote) });
  else if (ref !== plugin.remote.ref) {
    decisions.push({ kind: "lefthook-config", file, snippet: remoteSnippet(plugin.remote), foundRef: ref });
  }
  if (!plugin.entries.every((e) => lefthookHook(info, e.event)) || !remoteFetched(info, plugin)) {
    decisions.push({ kind: "lefthook-install", command: "lefthook install" });
  }
  decisions.push(...sharedLeftovers(info, plugin), ...migrateDecision(info, plugin, "shared", manager), ...supersededDecisions(info, plugin, carrierStateFor(info, plugin)));
  const named = ref === null || (remoteEntry(info, plugin)?.configs ?? []).includes(plugin.remote.aggregate);
  const enabled = aggregatePlugins(info, plugin, named);
  for (const p of enabled) {
    const tag = (d) => (p === plugin ? d : { plugin: p.name, ...d });
    if (p !== plugin) decisions.push(...[...sharedLeftovers(info, p), ...migrateDecision(info, p, "shared", manager)].map(tag));
    for (const entry of p.entries) {
      if (isDeclined(info, p, entry)) decisions.push(tag({ kind: "declined", entry: entry.name }));
      decisions.push(...toolDecisions(info, p, entry).map(tag));
    }
  }
  const aggregate = plugin.remote.aggregate !== undefined && named ? { aggregate: { config: plugin.remote.aggregate, plugins: enabled.map((p) => p.name) } } : {};
  return { manager, actions: [], decisions, ...aggregate };
}

function hooksDirOwned(info, scope, manager) {
  if (scope !== "local" || manager === "husky" || !info.hooksPath) return null;
  if (manager === "plain" && info.hooksPath === SHARED_DIR) return null;
  return { kind: "hooks-path-owned", hooksPath: info.hooksPath, dir: info.hooksDir };
}

export function plan(info, plugin, scope, override) {
  if (scope === "remote") return remotePlan(info, plugin, override);
  const found = detect(info);
  const manager = override ?? found.manager;
  if (manager === "conflict") {
    return { manager, actions: [], decisions: [{ kind: "manager-conflict", evidence: found.evidence }] };
  }
  const owned = hooksDirOwned(info, scope, manager);
  if (owned) return { manager, actions: [], decisions: [owned] };
  const actions = [];
  const decisions = [
    ...managerDecisions(info, plugin, scope, manager),
    ...migrateDecision(info, plugin, scope, manager),
    ...supersededDecisions(info, plugin, carrierStateFor(info, plugin)),
  ];
  for (const entry of plugin.entries) {
    const step = entryPlan(info, plugin, entry, scope, manager);
    actions.push(...step.actions);
    decisions.push(...step.decisions);
  }
  if (scope === "shared" && actions.length) {
    const step = attributesStep(info);
    if (step.action) actions.push(step.action);
    if (step.decision) decisions.push(step.decision);
  }
  return { manager, actions, decisions };
}

function copyTargets(info, plugin, entry, scope, manager) {
  const p = entryPaths(info, plugin, entry, scope, manager);
  const dir = path.dirname(p.script);
  const files = [p.lib, ...(entry.assets ?? []).map((a) => path.join(dir, assetName(a))), p.script];
  if (manager === "plain") files.push(p.marker, p.dispatcher);
  if (scope === "shared") files.push(path.join(info.top, ".gitattributes"));
  return { anchor: p.anchor, files };
}

function unsafeTarget(info, plugin, entry, scope, manager) {
  const { anchor, files } = copyTargets(info, plugin, entry, scope, manager);
  for (const file of files) {
    const link = symlinkOnPath(anchor, file);
    if (link) return link;
  }
  return null;
}

const isDispatcher = (text) => text !== null && lf(text) === DISPATCHER;

function dispatcherState(file) {
  const text = readText(file);
  if (isDispatcher(text)) return "ours";
  if (text !== null && PRIOR_DISPATCHERS.includes(lf(text))) return "prior";
  if (text?.includes(SENTINEL)) return "modified";
  try {
    lstatSync(file);
    return "foreign";
  } catch {
    return "absent";
  }
}

function stage(info, files, executable) {
  if (!files.length) return true;
  const rel = files.map((f) => path.relative(info.top, f));
  return git(info.top, ["add", `--chmod=${executable ? "+x" : "-x"}`, "--", ...rel]).ok;
}

export function copy(info, plugin, entry, ...rest) {
  let scope;
  let manager;
  let force = false;
  let judged = null;
  if (rest.length === 1 && rest[0] && typeof rest[0] === "object") {
    ({ scope, manager, force = false, judged = null } = rest[0]);
  } else {
    [scope, manager, force = false, judged = null] = rest;
  }
  if (manager === "husky" && scope === "local") throw new UsageError("husky has no local scope; use --scope shared");
  if (hooksDirOwned(info, scope, manager)) return "blocked";
  if (unsafeTarget(info, plugin, entry, scope, manager)) return "unsafe-path";
  const p = entryPaths(info, plugin, entry, scope, manager);
  const source = sourceScript(plugin, entry);
  const before = judged ?? copyState(p.script, entry, sourceHash(plugin, entry));
  const hook = manager === "plain" ? dispatcherState(p.dispatcher) : null;
  if ((before === "modified" || hook === "modified") && !force) return "refused";
  const exec = [];
  const plainFiles = [];
  const support = [
    { file: p.lib, text: plugin.libText },
    ...sourceAssets(plugin, entry).map((a) => ({ file: path.join(path.dirname(p.script), a.name), text: a.text })),
  ];
  let changed = false;
  for (const { file, text } of support) {
    const mode = copyMode(text);
    changed = writeIfChanged(file, text, mode) || changed;
    (mode & 0o100 ? exec : plainFiles).push(file);
  }
  changed = writeIfChanged(p.script, renderCopy(plugin, entry, source), 0o755) || changed;
  exec.push(p.script);
  if (manager === "plain") {
    changed = writeIfChanged(p.marker, markerText(plugin, entry)) || changed;
    if (hook !== "foreign" && writeIfChanged(p.dispatcher, DISPATCHER, 0o755)) exec.push(p.dispatcher);
    plainFiles.push(p.marker);
  }
  if (scope === "shared") {
    const attributes = attributesStep(info).action;
    if (attributes) writeIfChanged(attributes.file, `${ATTRIBUTES_LINE}\n`);
    const staged = stage(info, exec, true) && stage(info, [...plainFiles, ...(attributes ? [attributes.file] : [])], false);
    if (!staged) return "stage-failed";
  }
  git(info.top, ["config", "--local", "--unset", declineKey(plugin, entry)]);
  if (isDeclined(info, plugin, entry) || isDeclined(info, plugin, entry, false)) {
    git(info.top, ["config", "--local", declineKey(plugin, entry), "false"]);
  }
  if (before === "missing") return "installed";
  return changed ? "refreshed" : "unchanged";
}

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

function configHookEvents(info, plugin, entry) {
  const out = git(info.top, ["config", "--null", "--get-all", `hook.${hookName(plugin, entry)}.event`]).out;
  const values = out.split("\0").slice(0, -1);
  return values.slice(values.lastIndexOf("") + 1);
}

function includeText(plugin, entries, dir) {
  const lines = [
    `# ${plugin.name} git-hook entries as git config hooks, for git 2.54 or later.`,
    "# Written by install.mjs config-hook, which rewrites this file on every run.",
  ];
  for (const entry of entries) {
    const command = hookCommand(path.join(dir, entry.script)).replaceAll('"', '\\"');
    lines.push(`[hook "${hookName(plugin, entry)}"]`, `\tevent = ${entry.event}`, `\tcommand = "${command}"`);
  }
  return `${lines.join("\n")}\n`;
}

export function configHook(info, plugin, condition, force = false) {
  const entries = plugin.entries.filter((e) => CONFIG_HOOK_EVENTS.includes(e.event));
  const dir = configHookDir(plugin);
  const include = path.join(dir, INCLUDE_FILE);
  const retired = retiredConfigHookCopies(plugin, dir, force);
  if (!entries.length) {
    const hasInclude = readText(include) !== null;
    if (!hasInclude && !retired.drop.length && !retired.installed.length) {
      throw new UsageError(`${plugin.name} has no ${CONFIG_HOOK_EVENTS.join(" or ")} entry`);
    }
    if (hasInclude) writeIfChanged(include, includeText(plugin, [], dir));
    const installed = [...retired.installed, ...dropRetiredConfigHookCopies(info, plugin, retired.drop)];
    return { dir, include, installed, decisions: retired.decisions };
  }
  if (/^worktree(?:\/i)?:/.test(condition) && !gitAtLeast(info, WORKTREE_INCLUDE_FLOOR)) {
    throw new UsageError(`this git does not support the ${condition.split(":")[0]} includeIf keyword; use gitdir`);
  }
  if (/["$`\\\n]/.test(posix(dir))) throw new UsageError(`${dir} holds a character a hook command cannot quote`);
  const decisions = [];
  const judged = entries.map((entry) => copyState(path.join(dir, entry.script), entry, sourceHash(plugin, entry)));
  const installed = entries.map((entry, i) => {
    const row = { entry: entry.name, name: hookName(plugin, entry) };
    const script = path.join(dir, entry.script);
    const before = judged[i];
    if (before === "modified" && !force) {
      decisions.push({ kind: "modified", entry: entry.name, file: script });
      return { ...row, status: "refused" };
    }
    let changed = writeIfChanged(path.join(dir, LIB_NAME), plugin.libText, copyMode(plugin.libText));
    for (const asset of sourceAssets(plugin, entry)) {
      changed = writeIfChanged(path.join(dir, asset.name), asset.text, copyMode(asset.text)) || changed;
    }
    changed = writeIfChanged(script, renderCopy(plugin, entry, sourceScript(plugin, entry)), 0o755) || changed;
    return { ...row, status: before === "missing" ? "installed" : changed ? "refreshed" : "unchanged" };
  });
  writeIfChanged(include, includeText(plugin, entries, dir));
  installed.push(...retired.installed, ...dropRetiredConfigHookCopies(info, plugin, retired.drop));
  decisions.push(...retired.decisions);
  const key = `includeIf.${condition}.path`;
  const value = posix(include);
  if (!git(info.top, ["config", "--global", "--get-all", key]).out.split("\n").includes(value)) {
    decisions.push({ kind: "include-if", key, value });
  } else if (!entries.every((e) => configHookEvents(info, plugin, e).includes(e.event))) {
    decisions.push({ kind: "include-if-unmatched", condition, repo: info.top });
  }
  if (!hasConfigHooks(info)) {
    decisions.push({ kind: "git-too-old", version: git(info.top, ["--version"]).out, floor: CONFIG_HOOK_FLOOR.join(".") });
  }
  return { dir, include, installed, decisions };
}

function configHookVerdict(info, plugin, entry) {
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

function entryVerdict(info, plugin, entry, manager) {
  if (isDeclined(info, plugin, entry)) return { state: "declined" };
  const ref = plugin.remote ? remoteRef(info, plugin) : null;
  if (ref !== null) {
    if (ref !== plugin.remote.ref) {
      return { state: "missing", detail: `lefthook remote ref is "${ref}", not ${plugin.remote.ref}; set ref: ${plugin.remote.ref}` };
    }
    if (lefthookHook(info, entry.event) && remoteFetched(info, plugin)) return { state: "ok" };
    return { state: "missing", detail: "lefthook remote not fetched or hook not installed; run lefthook install" };
  }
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

const carrierStateFor = (info, plugin) => (carrier) => {
  const verdict = entryVerdict(info, plugin, carrier, detect(info).manager);
  return verdict.unwired ? "missing" : verdict.state;
};

export function verify(info, plugin, { tools = true } = {}) {
  const { manager } = detect(info);
  const rows = plugin.entries.map((entry) => ({
    entry: entry.name,
    ...entryVerdict(info, plugin, entry, manager),
    missingTools: tools
      ? resolvedTools(info, plugin, entry)
          .filter((t) => !t.found)
          .map((t) => t.tool)
      : [],
  }));
  const superseded = [];
  for (const l of leftovers(info, plugin)) {
    const row = rows.find((r) => r.entry === l.entry);
    const onlyDeclines = !l.dirs.length && !l.files?.length && !l.markers.length && !l.jobs.length && !l.config.length;
    if (onlyDeclines && !l.carry && !ownDeclines(l).length) continue;
    if (onlyDeclines && row.state === "declined") {
      row.detail = [row.detail, leftoverDetail(plugin, l)].filter(Boolean).join("; ");
    } else {
      superseded.push({ entry: l.entry, state: "superseded", detail: leftoverDetail(plugin, l), renamedEntry: Boolean(l.fromEntry), missingTools: [] });
    }
  }
  for (const l of retiredLeftovers(info, plugin, carrierStateFor(info, plugin))) {
    const state = l.modified.length || l.configHookModified.length ? "modified" : "superseded";
    superseded.push({ entry: l.entry, state, detail: retiredDetail(l), retired: true, missingTools: [] });
  }
  return [...rows, ...superseded];
}

export const DRIFT = ["stale", "modified", "missing", "superseded"];

export function driftLine(plugin, row) {
  if (row.retired) {
    return `${plugin.name}: git hook ${row.entry} is retired and still installed (${row.detail}); run /${plugin.name}:setup apply install-git-hooks`;
  }
  if (row.state === "superseded") {
    const name = row.renamedEntry ? "entry" : "plugin";
    return `${plugin.name}: git hook ${row.entry} left under an earlier ${name} name (${row.detail}); run /${plugin.name}:setup apply install-git-hooks`;
  }
  return `${plugin.name}: git hook ${row.entry} ${row.state}; run /${plugin.name}:setup apply install-git-hooks`;
}

// https://git-scm.com/docs/githooks
const GIT_HOOKS = [
  "applypatch-msg",
  "pre-applypatch",
  "post-applypatch",
  "pre-commit",
  "pre-merge-commit",
  "prepare-commit-msg",
  "commit-msg",
  "post-commit",
  "pre-rebase",
  "post-checkout",
  "post-merge",
  "pre-push",
  "pre-auto-gc",
  "post-rewrite",
  "sendemail-validate",
  "fsmonitor-watchman",
  "post-index-change",
  "reference-transaction",
];
const RUN_TIMEOUT_MS = 120_000;
const SCRIPT_TOKEN_RE = /[^\s"'`;|&()<>]+\.sh\b/g;
const MAY_CHANGE = "running it could change files, the index or a remote";
const NOT_RUN = {
  hook: `a repository hook: ${MAY_CHANGE}`,
  chained: `a pre-existing hook the dispatcher runs first: ${MAY_CHANGE}`,
  job: `a lefthook job: ${MAY_CHANGE}`,
  task: `a Husky.Net task: ${MAY_CHANGE}`,
  config: `a git config hook: ${MAY_CHANGE}`,
};

function executable(file) {
  try {
    const st = statSync(file);
    return st.isFile() && (process.platform === "win32" || (st.mode & 0o111) !== 0);
  } catch {
    return false;
  }
}

const within = (dir, file) => {
  const rel = path.relative(realOr(dir), realOr(file));
  return Boolean(rel) && rel !== ".." && !rel.startsWith(`..${path.sep}`) && !path.isAbsolute(rel);
};

function stampOf(info, file) {
  if (!within(info.top, file) && !within(info.hooksDir, file)) return null;
  const text = readText(file);
  const stamp = text === null ? null : readStamp(text);
  return stamp ? { file, plugin: stamp.plugin, entry: stamp.name } : null;
}

function entryInCommand(info, command) {
  for (const token of command.match(SCRIPT_TOKEN_RE) ?? []) {
    const found = stampOf(info, path.resolve(info.top, token));
    if (found) return found;
  }
  return null;
}

const median = (sorted) => {
  const mid = Math.floor(sorted.length / 2);
  return sorted.length % 2 ? sorted[mid] : (sorted[mid - 1] + sorted[mid]) / 2;
};

function timingInput(info, event) {
  if (event === "pre-commit") {
    const staged = git(info.top, ["diff", "--cached", "--name-only", "-z", "--diff-filter=ACMR"]).out.split("\0").filter(Boolean).length;
    if (!staged) return { skip: "nothing staged: stage the files to time it on, then rerun" };
    return { args: [], label: `${staged} staged file${staged === 1 ? "" : "s"}` };
  }
  if (event === "commit-msg") {
    const dir = mkdtempSync(path.join(tmpdir(), "git-hooks-inspect-"));
    const file = path.join(dir, "COMMIT_EDITMSG");
    writeFileSync(file, "chore: time the commit-msg hook\n");
    return { args: [file], label: "a one-line message", cleanup: () => rmSync(dir, { recursive: true, force: true }) };
  }
  if (event === "pre-push") {
    const up = git(info.top, ["rev-parse", "--abbrev-ref", "--symbolic-full-name", "@{upstream}"]);
    if (!up.ok || !up.out) return { skip: "no upstream: with no refs on stdin the entry checks nothing" };
    return { args: [], label: `no refs on stdin, so HEAD against ${up.out}` };
  }
  return { skip: `${event} is not an event entries run on` };
}

function timing(info, plugin, event, found, opts) {
  if (found.plugin !== plugin.name) return { notMeasured: `an entry of ${found.plugin}: time it with /${found.plugin}:setup check inspect` };
  const entry = plugin.entries.find((e) => e.name === found.entry);
  if (!entry) return { notMeasured: `${plugin.name} ships no entry named ${found.entry}` };
  if (entry.event !== event) return { notMeasured: `${entry.name} is a ${entry.event} entry, not ${event}` };
  const state = copyState(found.file, entry, sourceHash(plugin, entry));
  if (state === "stale") {
    return { notMeasured: `an older installed copy: refresh it with /${plugin.name}:setup apply install-git-hooks, then time it` };
  }
  if (state !== "ok") return { notMeasured: `not what ${plugin.name} ships (edited, or not its copy), so not run` };
  if (entry.rewrites) return { notMeasured: "rewrites staged files" };
  const missing = resolvedTools(info, plugin, entry)
    .filter((t) => !t.found)
    .map((t) => t.tool);
  if (missing.length) return { notMeasured: `tool missing: ${missing.join(", ")}` };
  const input = timingInput(info, event);
  if (input.skip) return { notMeasured: input.skip };
  const runs = opts.runs ?? (event === "pre-push" ? 1 : 3);
  const ms = [];
  const exitCodes = [];
  try {
    for (let i = 0; i < runs; i++) {
      const start = process.hrtime.bigint();
      const r = spawnSync("sh", [found.file, ...input.args], {
        cwd: info.top,
        input: "",
        stdio: ["pipe", "ignore", "ignore"],
        timeout: RUN_TIMEOUT_MS,
      });
      if (r.error) {
        const timedOut = r.error.code === "ETIMEDOUT";
        return { notMeasured: timedOut ? `timed out after ${RUN_TIMEOUT_MS / 1000} s` : `could not run: ${r.error.message}` };
      }
      ms.push(Number(process.hrtime.bigint() - start) / 1e6);
      exitCodes.push(r.status);
    }
  } finally {
    input.cleanup?.();
  }
  const sorted = ms.sort((a, b) => a - b);
  const round = (n) => Math.round(n);
  return {
    measured: { medianMs: round(median(sorted)), minMs: round(sorted[0]), maxMs: round(sorted.at(-1)), runs, input: input.label, exitCodes },
  };
}

function entryItem(ctx, event, found, extra = {}) {
  const { info, plugin, opts } = ctx;
  return {
    kind: "entry",
    name: `${found.plugin}/${found.entry}`,
    source: configPath(info, found.file),
    plugin: found.plugin,
    entry: found.entry,
    ...extra,
    ...timing(info, plugin, event, found, opts),
  };
}

function dispatcherItems(ctx, event) {
  const { info } = ctx;
  const items = [];
  const pre = path.join(info.hooksDir, `${event}.pre-checks`);
  if (readText(pre) !== null) items.push({ kind: "chained", name: `${event}.pre-checks`, source: configPath(info, pre), notMeasured: NOT_RUN.chained });
  for (const base of [info.hooksDir, path.join(info.hooksDir, "local")]) {
    const dir = path.join(base, `${event}.d`);
    for (const { name, isDir } of dirNames(dir).sort((a, b) => (a.name < b.name ? -1 : 1))) {
      if (isDir) continue;
      const marker = path.join(dir, name);
      const rel = lf(readText(marker) ?? "").split("\n")[0];
      const file = path.join(base, rel);
      if (!rel || readText(file) === null) {
        items.push({ kind: "hook", name, source: configPath(info, marker), notMeasured: "registered, but the script it names is missing" });
        continue;
      }
      const found = stampOf(info, file);
      items.push(found ? entryItem(ctx, event, found) : { kind: "hook", name, source: configPath(info, file), notMeasured: NOT_RUN.hook });
    }
  }
  return items;
}

// Reads already-fetched remotes, fetches none and runs no job:
// https://github.com/evilmartians/lefthook/blob/v2.2.2/internal/config/loader.go
function lefthookDump(info) {
  const r = spawnSync("lefthook", ["dump", "--format", "json"], {
    cwd: info.top,
    encoding: "utf8",
    stdio: ["ignore", "pipe", "pipe"],
    timeout: 30_000,
  });
  if (r.error) return { error: r.error.code === "ENOENT" ? "lefthook not on PATH" : `lefthook dump failed: ${r.error.message}` };
  if (r.status !== 0) return { error: `lefthook dump exited ${r.status}` };
  try {
    return { config: JSON.parse(r.stdout) };
  } catch {
    return { error: "lefthook dump printed no JSON" };
  }
}

function lefthookJobs(hook) {
  const out = [];
  const walk = (jobs) => {
    for (const job of Array.isArray(jobs) ? jobs : []) {
      if (job?.group) walk(job.group.jobs);
      else if (job && typeof job === "object") out.push({ name: job.name, run: job.run, script: job.script, runner: job.runner });
    }
  };
  walk(hook?.jobs);
  for (const [name, c] of Object.entries(hook?.commands ?? {})) out.push({ name, run: c?.run });
  for (const [script, s] of Object.entries(hook?.scripts ?? {})) out.push({ name: script, script, runner: s?.runner });
  return out;
}

function lefthookItems(ctx, event, dump) {
  const { info } = ctx;
  if (dump.error) return [{ kind: "hook", name: "lefthook", source: configPath(info, path.join(info.hooksDir, event)), notMeasured: `${dump.error}: its jobs are not listed` }];
  const remotes = Array.isArray(dump.config?.remotes) && dump.config.remotes.length > 0;
  return lefthookJobs(dump.config?.[event]).map((job) => {
    const run = typeof job.run === "string" ? job.run : "";
    const command = (run || [job.runner, job.script].filter(Boolean).join(" ")).split("\n")[0];
    const name = String(job.name || command);
    const base = { kind: "job", name, source: "lefthook config", command };
    let found = run ? entryInCommand(info, run) : null;
    if (!found && typeof job.script === "string") {
      const local = [".lefthook", ".lefthook-local"].map((d) => path.join(info.top, d, event, job.script));
      const file = local.find((f) => readText(f) !== null);
      if (!file) return { ...base, notMeasured: remotes ? "runs from lefthook's fetched remote copy, not a file in this clone" : NOT_RUN.job };
      found = stampOf(info, file);
    }
    return found ? entryItem(ctx, event, found, { via: "lefthook", job: name }) : { ...base, notMeasured: NOT_RUN.job };
  });
}

// https://alirezanet.github.io/Husky.Net/guide/task-runner.html
function huskyNetTasks(info, line) {
  const flag = (f) => new RegExp(`--${f}(?:=|\\s+)("?)([^\\s"]+)\\1`).exec(line)?.[2];
  const [group, name] = [flag("group"), flag("name")];
  if (!group && !name) return null;
  let tasks;
  try {
    tasks = JSON.parse(readText(path.join(info.top, HUSKY_NET_TASKS)) ?? "").tasks;
  } catch {
    return null;
  }
  if (!Array.isArray(tasks)) return null;
  return tasks
    .filter((t) => (!group || t?.group === group) && (!name || t?.name === name))
    .map((t) => ({
      kind: "task",
      name: String(t.name ?? ""),
      source: HUSKY_NET_TASKS,
      command: [t.command, ...(Array.isArray(t.args) ? t.args : [])].join(" "),
      notMeasured: NOT_RUN.task,
    }));
}

function huskyItems(ctx, event, variant) {
  const { info } = ctx;
  const source = `.husky/${event}`;
  const text = readText(path.join(info.top, source));
  if (text === null) return [];
  const lines = lf(text)
    .split("\n")
    .map((l) => l.trim())
    .filter((l) => l && !l.startsWith("#") && !/^\.\s.*_\/husky\.sh/.test(l));
  return lines.flatMap((line) => {
    const found = entryInCommand(info, line);
    if (found) return [entryItem(ctx, event, found, { via: "husky" })];
    const tasks = variant === "husky.net" && /\bhusky\s+run\b/.test(line) ? huskyNetTasks(info, line) : null;
    if (tasks) return tasks;
    return [{ kind: "hook", name: line, source, notMeasured: NOT_RUN.hook }];
  });
}

function configHookItems(info) {
  const r = git(info.top, ["config", "--null", "--name-only", "--get-regexp", "^hook\\..*\\.event$"]);
  if (!r.ok) return [];
  const runs = hasConfigHooks(info);
  const names = new Set(r.out.split("\0").filter(Boolean).map((key) => key.slice("hook.".length, -".event".length)));
  return [...names].flatMap((name) => {
    const values = git(info.top, ["config", "--null", "--get-all", `hook.${name}.event`]).out.split("\0").slice(0, -1);
    const events = new Set(values.slice(values.lastIndexOf("") + 1));
    const command = git(info.top, ["config", "--get", `hook.${name}.command`]).out;
    const notMeasured =
      configBool(info, `hook.${name}.enabled`) === "false"
        ? `disabled (hook.${name}.enabled=false)`
        : runs
          ? NOT_RUN.config
          : "git before 2.54 ignores config hooks, so it does not run here";
    return [...events].map((event) => ({ event, item: { kind: "config-hook", name, source: "git config", command, notMeasured } }));
  });
}

export function inspect(info, plugin, opts = {}) {
  const found = detect(info);
  const ctx = { info, plugin, opts };
  const hasLefthook = LEFTHOOK_NAMES.some((n) => existsSync(path.join(info.top, n)));
  const dump = hasLefthook ? (opts.lefthookDump ?? lefthookDump)(info) : null;
  const config = configHookItems(info);
  const stages = [];
  for (const event of GIT_HOOKS) {
    const hookFile = path.join(info.hooksDir, event);
    const text = readText(hookFile);
    const items = [];
    if (["ours", "prior"].includes(dispatcherState(hookFile))) items.push(...dispatcherItems(ctx, event));
    else if (dump && (text?.includes("lefthook") || (text === null && dump.config?.[event]))) items.push(...lefthookItems(ctx, event, dump));
    else if (found.evidence.some((e) => e.manager === "husky") && readText(path.join(info.top, ".husky", event)) !== null) {
      items.push(...huskyItems(ctx, event, found.variant));
    } else if (text !== null) items.push({ kind: "hook", name: event, source: configPath(info, hookFile), notMeasured: NOT_RUN.hook });
    items.push(...config.filter((c) => c.event === event).map((c) => c.item));
    const installed = executable(hookFile);
    if (items.length || installed) stages.push({ event, installed, hookFile: configPath(info, hookFile), items });
  }
  return {
    manager: found.manager,
    ...(found.variant ? { variant: found.variant } : {}),
    evidence: found.evidence,
    hooksDir: configPath(info, info.hooksDir),
    stages,
  };
}

const USAGE = [
  "usage: install.mjs detect|list [--repo <dir>] [--plugin-root <dir>]",
  "       install.mjs inspect [--runs <1-20>]",
  "       install.mjs plan --scope local|shared|remote [--manager lefthook|husky|plain]",
  "       install.mjs copy --scope local|shared [--entry <name>]... [--manager <m>] [--force]",
  "       install.mjs decline --entry <name> [--undo|--opt-in] [--global]",
  "       install.mjs verify [--quiet]",
  "       install.mjs config-hook --include-if <condition> [--force]",
].join("\n");

const VALUE_FLAGS = {
  "--repo": "repo",
  "--plugin-root": "pluginRoot",
  "--scope": "scope",
  "--manager": "manager",
  "--include-if": "includeIf",
  "--runs": "runs",
};
const BOOL_FLAGS = { "--force": "force", "--quiet": "quiet", "--undo": "undo", "--global": "global", "--opt-in": "optIn" };
const ACTIONS = ["detect", "list", "inspect", "plan", "copy", "decline", "verify", "config-hook"];

function parseArgs(argv, defaults) {
  const [action, ...rest] = argv;
  if (!ACTIONS.includes(action)) throw new UsageError(action ? `unknown action: ${action}` : "no action given");
  const opts = { action, entries: [], ...defaults };
  for (let i = 0; i < rest.length; i++) {
    const arg = rest[i];
    if (BOOL_FLAGS[arg]) opts[BOOL_FLAGS[arg]] = true;
    else if (VALUE_FLAGS[arg] && rest[i + 1]) opts[VALUE_FLAGS[arg]] = rest[++i];
    else if (arg === "--entry" && rest[i + 1]) opts.entries.push(rest[++i]);
    else throw new UsageError(`unexpected argument: ${arg}`);
  }
  if (action === "plan" && !["local", "shared", "remote"].includes(opts.scope)) {
    throw new UsageError("plan needs --scope local, shared or remote");
  }
  if (action === "copy" && !["local", "shared"].includes(opts.scope)) {
    throw new UsageError("copy needs --scope local or --scope shared; a remote install writes nothing, so apply plan's decisions");
  }
  if (opts.manager && !MANAGERS.includes(opts.manager)) throw new UsageError(`unknown manager: ${opts.manager}`);
  if (opts.runs !== undefined) {
    if (action !== "inspect" || !/^([1-9]|1[0-9]|20)$/.test(opts.runs)) throw new UsageError("--runs takes 1 to 20, with inspect");
    opts.runs = Number(opts.runs);
  }
  if (action === "decline" && opts.entries.length !== 1) throw new UsageError("decline needs one --entry");
  if (action === "config-hook" && !INCLUDE_IF_RE.test(opts.includeIf ?? "")) {
    throw new UsageError("config-hook needs --include-if <condition>, such as gitdir:~/work/");
  }
  return opts;
}

function pickEntries(plugin, names) {
  if (names.length === 0) return plugin.entries;
  return names.map((n) => {
    const found = plugin.entries.find((e) => e.name === n);
    if (!found) throw new UsageError(`${plugin.name} has no entry named ${n}`);
    return found;
  });
}

function aggregateMissingTools(info, plugin) {
  if (!plugin.remote?.aggregate || !(remoteEntry(info, plugin)?.configs ?? []).includes(plugin.remote.aggregate)) return [];
  return aggregatePlugins(info, plugin, true)
    .slice(1)
    .flatMap((p) =>
      p.entries
        .filter((entry) => !isDeclined(info, p, entry))
        .flatMap((entry) =>
          resolvedTools(info, p, entry)
            .filter((t) => !t.found)
            .map((t) => `tool\t${t.tool}\tmissing\t${p.name}-${entry.name}`),
        ),
    );
}

function runVerify(info, plugin, opts, io) {
  const rows = verify(info, plugin, { tools: !opts.quiet });
  const drift = rows.filter((r) => DRIFT.includes(r.state));
  if (opts.quiet) {
    for (const row of drift) io.stdout(driftLine(plugin, row));
    return 0;
  }
  for (const row of rows) {
    io.stdout([row.state, row.entry, row.detail ?? ""].join("\t").trimEnd());
    for (const tool of row.state === "declined" ? [] : row.missingTools) io.stdout(`tool\t${tool}\tmissing`);
  }
  for (const line of aggregateMissingTools(info, plugin)) io.stdout(line);
  return drift.length ? 1 : 0;
}

function runCopy(info, plugin, opts, io) {
  const manager = opts.manager ?? detect(info).manager;
  if (manager === "conflict") throw new UsageError("hook managers conflict; run plan and pass --manager");
  const owned = hooksDirOwned(info, opts.scope, manager);
  if (owned) {
    io.stdout(JSON.stringify({ installed: [], decisions: [owned] }));
    return 1;
  }
  const retired = removeRetired(info, plugin, opts.force);
  const entries = pickEntries(plugin, opts.entries);
  const judged = entries.map((entry) =>
    unsafeTarget(info, plugin, entry, opts.scope, manager)
      ? null
      : copyState(entryPaths(info, plugin, entry, opts.scope, manager).script, entry, sourceHash(plugin, entry)),
  );
  const results = entries.map((entry, i) => ({
    entry: entry.name,
    status: copy(info, plugin, entry, opts.scope, manager, opts.force, judged[i]),
  }));
  results.push(...retired);
  io.stdout(JSON.stringify(results));
  return results.some((r) => ["refused", "unsafe-path", "stage-failed"].includes(r.status)) ? 1 : 0;
}

function dispatch(info, plugin, opts, io) {
  switch (opts.action) {
    case "detect":
      io.stdout(JSON.stringify(detect(info)));
      return 0;
    case "list":
      io.stdout(JSON.stringify(list(info, plugin)));
      return 0;
    case "inspect":
      io.stdout(JSON.stringify(inspect(info, plugin, { runs: opts.runs, lefthookDump: opts.lefthookDump })));
      return 0;
    case "plan":
      io.stdout(JSON.stringify(plan(info, plugin, opts.scope, opts.manager)));
      return 0;
    case "copy":
      return runCopy(info, plugin, opts, io);
    case "decline":
      return decline(info, plugin, pickEntries(plugin, opts.entries)[0], opts.undo, opts.global, opts.optIn) ? 0 : 2;
    case "config-hook": {
      const result = configHook(info, plugin, opts.includeIf, opts.force);
      io.stdout(JSON.stringify(result));
      return result.installed.some((r) => r.status === "refused") ? 1 : 0;
    }
    default:
      return runVerify(info, plugin, opts, io);
  }
}

export function main(argv, ctx = {}, out = {}) {
  const here = path.dirname(fileURLToPath(import.meta.url));
  const io = { stdout: out.stdout ?? ((s) => console.log(s)), stderr: out.stderr ?? ((s) => console.error(s)) };
  let opts;
  try {
    opts = parseArgs(argv, { repo: ctx.cwd ?? process.cwd(), pluginRoot: path.resolve(here, "..", "..") });
    opts.lefthookDump = ctx.lefthookDump;
    const info = repoInfo(opts.repo);
    if (!info) {
      if (opts.quiet) return 0;
      throw new UsageError(`not inside a git work tree: ${opts.repo}`);
    }
    return dispatch(info, loadPlugin(opts.pluginRoot), opts, io);
  } catch (err) {
    if (!(err instanceof UsageError)) throw err;
    if (opts?.quiet) return 0;
    io.stderr(`install.mjs: ${err.message}\n${USAGE}`);
    return 2;
  }
}

function realPath(p) {
  try {
    return realpathSync(p);
  } catch {
    return path.resolve(p);
  }
}

if (process.argv[1] && realPath(process.argv[1]) === realPath(fileURLToPath(import.meta.url))) {
  process.exitCode = main(process.argv.slice(2));
}
