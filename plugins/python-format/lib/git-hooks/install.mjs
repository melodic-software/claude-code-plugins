#!/usr/bin/env node
// GENERATED from lib/git-hooks/install.mjs by scripts/sync-shared-copies.sh. Do not edit this copy:
// edit the canonical source, then rerun the script.
import { spawnSync } from "node:child_process";
import { createHash } from "node:crypto";
import {
  chmodSync,
  closeSync,
  constants,
  existsSync,
  fstatSync,
  lstatSync,
  mkdirSync,
  mkdtempSync,
  openSync,
  readdirSync,
  readFileSync,
  realpathSync,
  renameSync,
  rmSync,
  statSync,
  writeFileSync,
} from "node:fs";
import { homedir, tmpdir } from "node:os";
import path from "node:path";
import process from "node:process";
import { fileURLToPath } from "node:url";

export const EVENTS = ["pre-commit", "pre-push", "commit-msg"];
export const MANAGERS = ["lefthook", "husky", "plain"];
const NAME_PART = "[a-z0-9][a-z0-9-]*";
const NAME_RE = new RegExp(`^${NAME_PART}$`);
const SCRIPT_RE = /^[A-Za-z0-9._-]+\.sh$/;
const STAMP_RE = /^# (\S+) (\S+) sha256:([0-9a-f]{64})$/;
const SENTINEL = "# checks-dispatcher v1";
const SHARED_DIR = ".githooks";
const ATTRIBUTES_LINE = ".githooks/** text eol=lf";
const LIB_NAME = "check-lib.sh";
const HUSKY_NET_TASKS = ".husky/task-runner.json";

const LEFTHOOK_NAMES = ["yml", "yaml", "toml", "json", "jsonc"].flatMap((ext) => [
  `lefthook.${ext}`,
  `.lefthook.${ext}`,
  `.config/lefthook.${ext}`,
]);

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

class UsageError extends Error {}

const lf = (text) => text.replace(/\r\n/g, "\n");
const posix = (p) => p.split(path.sep).join("/");

function git(cwd, args) {
  const r = spawnSync("git", args, { cwd, encoding: "utf8", stdio: ["ignore", "pipe", "pipe"] });
  return { ok: !r.error && r.status === 0, status: r.status, out: (r.stdout ?? "").trim() };
}

const MAX_READ = 1024 * 1024;
const READ_FLAGS = constants.O_RDONLY | (constants.O_NOFOLLOW ?? 0) | (constants.O_NONBLOCK ?? 0);

function readText(file) {
  let fd;
  try {
    fd = openSync(file, READ_FLAGS);
    const st = fstatSync(fd);
    return st.isFile() && st.size <= MAX_READ ? readFileSync(fd, "utf8") : null;
  } catch {
    return null;
  } finally {
    if (fd !== undefined) closeSync(fd);
  }
}

const realOr = (p) => {
  try {
    return realpathSync.native(p);
  } catch {
    return p;
  }
};

export function repoInfo(dir) {
  const paths = ["hooks", "info/exclude", "config", "config.worktree"].flatMap((p) => ["--git-path", p]);
  const r = git(dir, ["rev-parse", "--show-toplevel", ...paths]);
  const [root, hooks, exclude, config, worktreeConfig] = r.out.split("\n");
  if (!r.ok || !root || worktreeConfig === undefined) return null;
  const abs = (p) => path.resolve(dir, p);
  return {
    top: root,
    hooksDir: abs(hooks),
    excludeFile: abs(exclude),
    ownConfig: [abs(config), abs(worktreeConfig)].map(realOr),
    hooksPath: git(root, ["config", "--get", "core.hooksPath"]).out,
  };
}

function entryErrors(entry, i) {
  const where = `entries[${i}]`;
  const errors = [];
  if (!NAME_RE.test(entry?.name ?? "")) errors.push(`${where}.name must match ${NAME_RE.source}`);
  if (!EVENTS.includes(entry?.event)) errors.push(`${where}.event must be one of ${EVENTS.join(", ")}`);
  if (!SCRIPT_RE.test(entry?.script ?? "")) errors.push(`${where}.script must be a .sh file name`);
  if (!Array.isArray(entry?.tools) || !entry.tools.every((t) => NAME_RE.test(t))) {
    errors.push(`${where}.tools must be a list of tool names`);
  }
  if (typeof entry?.rewrites !== "boolean") errors.push(`${where}.rewrites must be true or false`);
  if (entry?.rewrites === true && entry.event === "pre-push") errors.push(`${where}: a pre-push entry cannot rewrite`);
  if (entry?.resolved !== undefined && typeof entry.resolved !== "boolean") errors.push(`${where}.resolved must be true or false`);
  return [...errors, ...assetErrors(entry?.assets, where)];
}

function assetErrors(assets, where) {
  if (assets === undefined) return [];
  if (!Array.isArray(assets)) return [`${where}.assets must be a list of paths`];
  const bad = assets.filter((a) => typeof a !== "string" || !a || path.isAbsolute(a) || a.split(/[\\/]/).includes(".."));
  if (bad.length) return [`${where}.assets must be relative paths inside the plugin`];
  const names = assets.map((a) => path.posix.basename(a.replace(/\\/g, "/")));
  if (new Set(names).size !== names.length || names.includes(LIB_NAME)) {
    return [`${where}.assets need distinct base names other than ${LIB_NAME}`];
  }
  return [];
}

const assetName = (asset) => path.posix.basename(asset.replace(/\\/g, "/"));

const remotePathOk = (p) => /\.ya?ml$/.test(p) && !path.isAbsolute(p) && !p.split(/[\\/]/).includes("..");
function remoteErrors(remote) {
  if (remote === undefined) return [];
  const errors = [];
  if (!/^(https:\/\/|git@)\S+$/.test(remote?.git_url ?? "")) errors.push("remote.git_url must be an https or ssh git URL");
  if (!/^[A-Za-z0-9][A-Za-z0-9._/-]*$/.test(remote?.ref ?? "")) errors.push("remote.ref must be a branch or tag name");
  if (!remotePathOk(remote?.config ?? "")) errors.push("remote.config must be a relative .yml path inside the remote repository");
  if (remote?.aggregate !== undefined && !remotePathOk(String(remote.aggregate))) {
    errors.push("remote.aggregate must be a relative .yml path inside the remote repository");
  }
  return errors;
}

function earlierErrors(names) {
  if (names === undefined) return [];
  if (!Array.isArray(names) || !names.every((n) => typeof n === "string" && NAME_RE.test(n))) {
    return [`entries.json earlierNames must be a list of plugin names matching ${NAME_RE.source}`];
  }
  return new Set(names).size === names.length ? [] : ["entries.json names an earlier name twice"];
}

function earlierEntryErrors(rules, entries) {
  if (rules === undefined) return [];
  const names = new Set(entries.map((e) => e?.name));
  const shape = (r) => NAME_RE.test(r?.from ?? "") && Array.isArray(r.to) && r.to.length > 0 && r.to.every((t) => names.has(t));
  if (!Array.isArray(rules) || !rules.every(shape)) {
    return ["entries.json earlierEntries must be a list of { from: <entry name>, to: [<entry names this manifest lists>] }"];
  }
  if (rules.some((r) => names.has(r.from))) return ["entries.json earlierEntries names a current entry as from"];
  return new Set(rules.map((r) => r.from)).size === rules.length ? [] : ["entries.json earlierEntries names an old entry twice"];
}

function retiredErrors(retired, manifest) {
  if (retired === undefined) return [];
  const taken = new Set([...manifest.entries.map((e) => e?.name), ...(manifest.earlierEntries ?? []).map((r) => r?.from)]);
  const carries = (r) => r.carriedBy === undefined || manifest.entries.some((e) => e?.name === r.carriedBy && e.event === r.event);
  const shape = (r) =>
    NAME_RE.test(r?.name ?? "") && EVENTS.includes(r.event) && SCRIPT_RE.test(r.script ?? "") && !taken.has(r.name) && carries(r);
  if (!Array.isArray(retired) || !retired.every(shape) || new Set(retired.map((r) => r.name)).size !== retired.length) {
    return [
      "entries.json retiredEntries must be a list of { name, event, script, assets?, carriedBy? } for entries this manifest no longer lists or renames, carriedBy naming a current entry on the same event",
    ];
  }
  return retired.flatMap((r, i) => assetErrors(r.assets, `retiredEntries[${i}]`));
}

function ecosystemsErrors(ids) {
  if (ids === undefined) return [];
  if (!Array.isArray(ids) || ids.length === 0 || !ids.every((id) => typeof id === "string" && NAME_RE.test(id)) || new Set(ids).size !== ids.length) {
    return [`entries.json ecosystems must be a list of ecosystem ids matching ${NAME_RE.source}`];
  }
  return [];
}

export function validateEntries(manifest) {
  if (!Array.isArray(manifest?.entries) || manifest.entries.length === 0) {
    return ["entries.json needs a non-empty entries list"];
  }
  const errors = [
    ...manifest.entries.flatMap(entryErrors),
    ...remoteErrors(manifest.remote),
    ...earlierErrors(manifest.earlierNames),
    ...earlierEntryErrors(manifest.earlierEntries, manifest.entries),
    ...retiredErrors(manifest.retiredEntries, manifest),
    ...ecosystemsErrors(manifest.ecosystems),
  ];
  const names = manifest.entries.map((e) => e?.name);
  if (new Set(names).size !== names.length) errors.push("entries.json names an entry twice");
  return errors;
}

function installHint(root, tool) {
  try {
    const req = JSON.parse(readFileSync(path.join(root, "prerequisites.json"), "utf8")).requires ?? [];
    const found = req.find((r) => r.id === tool);
    return found ? Object.values(found.install).join("; ") : null;
  } catch {
    return null;
  }
}

export function loadPlugin(root) {
  let name = path.basename(path.resolve(root));
  try {
    name = JSON.parse(readFileSync(path.join(root, ".claude-plugin", "plugin.json"), "utf8")).name || name;
  } catch {
  }
  if (!NAME_RE.test(name)) throw new UsageError(`plugin name "${name}" must match ${NAME_RE.source}`);
  const file = path.join(root, "git-hooks", "entries.json");
  const text = readText(file);
  if (text === null) throw new UsageError(`${name}: no git-hooks/entries.json`);
  let manifest;
  try {
    manifest = JSON.parse(text);
  } catch (err) {
    throw new UsageError(`${name}: entries.json is not valid JSON: ${err.message}`);
  }
  const errors = validateEntries(manifest);
  if (manifest.earlierNames?.includes?.(name)) errors.push("entries.json earlierNames lists the plugin's own name");
  if (errors.length) throw new UsageError(`${name}: ${errors.join("; ")}`);
  const libText = readText(path.join(root, "lib", "git-hooks", LIB_NAME));
  if (libText === null) throw new UsageError(`${name}: lib/git-hooks/${LIB_NAME} is missing`);
  const gitUrl = manifest.remote && marketplaceGitUrl(root, manifest.remote.git_url);
  return {
    name,
    root,
    entries: manifest.entries,
    remote: gitUrl ? { ...manifest.remote, git_url: gitUrl } : manifest.remote,
    remoteDefault: manifest.remote?.git_url,
    earlierNames: manifest.earlierNames ?? [],
    earlierEntries: manifest.earlierEntries ?? [],
    retiredEntries: manifest.retiredEntries ?? [],
    libText,
  };
}

export function stampHash(scriptText, libText, assetTexts = []) {
  const h = createHash("sha256").update(lf(scriptText)).update("\0").update(lf(libText));
  for (const text of assetTexts) h.update("\0").update(lf(text));
  return h.digest("hex");
}

function sourceScript(plugin, entry) {
  const text = readText(path.join(plugin.root, "git-hooks", entry.script));
  if (text === null) throw new UsageError(`${plugin.name}: git-hooks/${entry.script} is missing`);
  return text;
}

function sourceAssets(plugin, entry) {
  return (entry.assets ?? []).map((asset) => {
    const text = readText(path.join(plugin.root, asset));
    if (text === null) throw new UsageError(`${plugin.name}: asset ${asset} is missing`);
    return { name: assetName(asset), text };
  });
}

const sourceHash = (plugin, entry) =>
  stampHash(
    sourceScript(plugin, entry),
    plugin.libText,
    sourceAssets(plugin, entry).map((a) => a.text),
  );

export function renderCopy(plugin, entry, scriptText) {
  const lines = lf(scriptText).split("\n");
  const stamp = `# ${plugin.name} ${entry.name} sha256:${sourceHash(plugin, entry)}`;
  return [lines[0], stamp, ...lines.slice(1)].join("\n");
}

export function readStamp(copyText) {
  const lines = lf(copyText).split("\n");
  const m = STAMP_RE.exec(lines[1] ?? "");
  if (!m) return null;
  return { plugin: m[1], name: m[2], hash: m[3], body: [lines[0], ...lines.slice(2)].join("\n") };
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

function layout(info, scope, manager) {
  const shared = path.join(info.top, SHARED_DIR);
  if (scope === "shared") return { root: shared, dispatchDir: shared };
  if (manager === "plain" && info.hooksPath === SHARED_DIR) {
    return { root: path.join(shared, "local"), dispatchDir: shared };
  }
  return { root: info.hooksDir, dispatchDir: info.hooksDir };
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

const configPath = (info, file) => {
  const rel = posix(path.relative(info.top, file));
  return rel.startsWith("..") ? posix(file) : rel;
};
const runLine = (info, file) => {
  const p = configPath(info, file);
  return p === posix(file) ? `sh "${p}"` : `sh ${p}`;
};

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
  FORMAT_PAIR.forEach((name, i) => lines.push(`          - name: ${plugin.name}-${name}`, `            run: ${runLine(info, files[i])}`));
  return lines.join("\n");
}

function lefthookFile(info, scope) {
  const main = LEFTHOOK_NAMES.find((n) => existsSync(path.join(info.top, n))) ?? "lefthook.yml";
  if (scope === "shared") return main;
  const dir = path.posix.dirname(main);
  const base = path.posix.basename(main).replace(/^(\.?)lefthook\./, "$1lefthook-local.");
  return dir === "." ? base : `${dir}/${base}`;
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

const MASTER_DECLINE_KEY = "checks.git-hooks.declined";
const declineKey = (plugin, entry) => `checks.${plugin.name}.${entry.name}.declined`;
function configBool(info, key) {
  const r = git(info.top, ["config", "--type=bool", "--get", key]);
  return r.ok ? r.out : r.status === 1 ? "" : "invalid";
}
const escapeRe = (s) => s.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
function configEntries(info, re, args = []) {
  const tokens = git(info.top, ["config", ...args, "--show-origin", "--show-scope", "--null", "--get-regexp", re]).out.split("\0");
  const out = [];
  for (let i = 0; i + 2 < tokens.length; i += 3) {
    const [key, ...value] = tokens[i + 2].split("\n");
    const origin = tokens[i + 1];
    const file = origin.startsWith("file:") ? path.resolve(info.top, origin.slice("file:".length)) : null;
    out.push({ scope: tokens[i], origin, file, key, value: value.length ? value.join("\n") : null });
  }
  return out;
}
function fileLines(info, file, re) {
  const all = git(info.top, ["config", "--file", file, "--no-includes", "--type=bool", "--null", "--get-regexp", re]);
  if (all.ok || all.status === 1) {
    return all.out
      .split("\0")
      .filter(Boolean)
      .map((t) => {
        const [key, value] = t.split("\n");
        return { file, key, value: value === "true" };
      });
  }
  const lines = configEntries(info, re, ["--file", file, "--no-includes"]);
  const bools = new Map();
  for (const key of new Set(lines.map((l) => l.key))) {
    const r = git(info.top, ["config", "--file", file, "--no-includes", "--type=bool", "--null", "--get-all", key]);
    bools.set(key, r.ok ? r.out.split("\0").map((v) => v === "true") : []);
  }
  const seen = new Map();
  return lines.map((l) => {
    const i = seen.get(l.key) ?? 0;
    seen.set(l.key, i + 1);
    return { file, key: l.key, value: bools.get(l.key)[i] ?? null };
  });
}
function declineSources(plugin, entry) {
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
const isDeclined = (info, plugin, entry, prior = true) =>
  (configBool(info, declineKey(plugin, entry)) ||
    (prior ? priorDecline(info, plugin, entry) : "") ||
    configBool(info, MASTER_DECLINE_KEY)) === "true";

const SUBSET_ASSET_CAP = 8;

function mtimeMs(file) {
  try {
    return statSync(file).mtimeMs;
  } catch {
    return Number.NaN;
  }
}

function stampedOverFewerAssets(file, stamp, lib, assets) {
  if (assets.length > SUBSET_ASSET_CAP) return false;
  const scriptTime = mtimeMs(file);
  const kept = (mask) => assets.filter((_, i) => mask & (1 << i));
  for (let mask = 0; mask < (1 << assets.length) - 1; mask++) {
    if (stampHash(stamp.body, lib, kept(mask).map((a) => a.text)) !== stamp.hash) continue;
    if (assets.every((a, i) => mask & (1 << i) || mtimeMs(a.file) <= scriptTime)) return true;
  }
  return false;
}

function copyState(file, entry, currentHash) {
  const text = readText(file);
  if (text === null) return "missing";
  const stamp = readStamp(text);
  const dir = path.dirname(file);
  const lib = readText(path.join(dir, LIB_NAME));
  const assets = (entry.assets ?? [])
    .map((a) => path.join(dir, assetName(a)))
    .map((f) => ({ file: f, text: readText(f) }))
    .filter((a) => a.text !== null);
  if (!stamp || lib === null) return "modified";
  if (stampHash(stamp.body, lib, assets.map((a) => a.text)) !== stamp.hash) {
    return stampedOverFewerAssets(file, stamp, lib, assets) ? "stale" : "modified";
  }
  return stamp.hash === currentHash ? "ok" : "stale";
}

function whichTool(tool) {
  const exts = process.platform === "win32" ? ["", ".exe", ".cmd", ".bat"] : [""];
  for (const dir of (process.env.PATH ?? "").split(path.delimiter)) {
    if (dir && exts.some((ext) => existsSync(path.join(dir, tool + ext)))) return true;
  }
  return false;
}

function ciMentions(top, tool) {
  const files = [".gitlab-ci.yml", "azure-pipelines.yml", ".circleci/config.yml"].map((f) => path.join(top, f));
  const wf = path.join(top, ".github", "workflows");
  if (existsSync(wf)) files.push(...readdirSync(wf).map((f) => path.join(wf, f)));
  return files.some((f) => readText(f)?.includes(tool));
}

const RESOLVE_TIMEOUT_MS = 20_000;
function resolvedTools(info, plugin, entry) {
  const fallback = () => entry.tools.map((tool) => ({ tool, found: whichTool(tool) }));
  if (!entry.resolved) return fallback();
  const r = spawnSync("sh", [path.join(plugin.root, "git-hooks", entry.script), "--resolve"], {
    cwd: info.top,
    encoding: "utf8",
    timeout: RESOLVE_TIMEOUT_MS,
    stdio: ["ignore", "pipe", "ignore"],
  });
  if (r.error || r.status !== 0) return fallback();
  return r.stdout
    .split(/\r?\n/)
    .map((line) => line.split("\t"))
    .filter((c) => /^adapter:/.test(c[2] ?? "") && c[3])
    .map((c) => ({ tool: c[3], found: c[4] === "yes" }));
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

function dirNames(dir) {
  try {
    return readdirSync(dir).map((name) => {
      try {
        return { name, isDir: statSync(path.join(dir, name)).isDirectory() };
      } catch {
        return { name, isDir: false };
      }
    });
  } catch {
    return [];
  }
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

function marketplaceRecord(root) {
  const market = path.resolve(root, "..", "..");
  const cache = path.dirname(market);
  if (path.basename(cache) !== "cache") return null;
  try {
    return JSON.parse(readText(path.join(path.dirname(cache), "known_marketplaces.json")) ?? "{}")?.[path.basename(market)] ?? null;
  } catch {
    return null;
  }
}

function marketplaceClone(plugin) {
  const location = marketplaceRecord(plugin.root)?.installLocation;
  return typeof location === "string" ? [location] : [];
}

function marketplaceGitUrl(root, shipped) {
  const source = marketplaceRecord(root)?.source;
  let url;
  if (source?.source === "github" && /^[\w.-]+\/[\w.-]+$/.test(source.repo ?? "")) url = `https://github.com/${source.repo}`;
  else if (source?.source === "git" && typeof source.url === "string") url = source.url.replace(/\.git$/, "");
  if (!/^(https:\/\/|git@)\S+$/.test(url ?? "")) return undefined;
  const same = (u) => u.replace(/^git@([^:]+):/, "https://$1/").replace(/\/+$/, "").toLowerCase();
  return same(url) === same(shipped) ? shipped : url;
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

const lefthookHook = (info, event) => Boolean(readText(path.join(info.hooksDir, event))?.includes("lefthook"));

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
  decisions.push(...sharedLeftovers(info, plugin), ...migrateDecision(info, plugin, "shared", manager), ...supersededDecisions(info, plugin));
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
    ...supersededDecisions(info, plugin),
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

function symlinkOnPath(anchor, file) {
  const rel = path.relative(anchor, file);
  if (!rel || rel.startsWith("..") || path.isAbsolute(rel)) return file;
  let at = anchor;
  for (const part of rel.split(path.sep)) {
    at = path.join(at, part);
    try {
      if (lstatSync(at).isSymbolicLink()) return at;
    } catch {
      return null;
    }
  }
  return null;
}

function unsafeTarget(info, plugin, entry, scope, manager) {
  const { anchor, files } = copyTargets(info, plugin, entry, scope, manager);
  for (const file of files) {
    const link = symlinkOnPath(anchor, file);
    if (link) return link;
  }
  return null;
}

const copyMode = (text) => (text.startsWith("#!") ? 0o755 : 0o644);

function execBitMatches(file, mode) {
  if (process.platform === "win32") return true;
  try {
    const st = lstatSync(file);
    return st.isFile() && Boolean(st.mode & 0o100) === Boolean(mode & 0o100);
  } catch {
    return false;
  }
}

function writeIfChanged(file, text, mode) {
  if (readText(file) === text && (!mode || execBitMatches(file, mode))) return false;
  mkdirSync(path.dirname(file), { recursive: true });
  const tmp = `${file}.${process.pid}.tmp`;
  try {
    writeFileSync(tmp, text, { flag: "wx" });
    if (mode) chmodSync(tmp, mode);
    renameSync(tmp, file);
  } finally {
    rmSync(tmp, { force: true });
  }
  return true;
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

const markerText = (plugin, entry) => `${plugin.name}/${entry.script}\n`;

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

const CONFIG_HOOK_EVENTS = ["commit-msg"];
const CONFIG_HOOK_FLOOR = [2, 54];
const WORKTREE_INCLUDE_FLOOR = [2, 56];
const INCLUDE_IF_RE = /^(?:gitdir|gitdir\/i|onbranch|worktree|worktree\/i|hasconfig:remote\.\*\.url):[^\n\0]+$/;
const INCLUDE_FILE = "hooks.gitconfig";

const hookName = (plugin, entry) => `${plugin.name}-${entry.name}`;

function configHookDir(plugin) {
  const xdg = process.env.XDG_CONFIG_HOME;
  const home = xdg && path.isAbsolute(xdg) ? xdg : path.join(homedir(), ".config");
  return path.join(home, "git", "checks", plugin.name);
}

function gitAtLeast(info, [floorMajor, floorMinor]) {
  const m = /(\d+)\.(\d+)/.exec(git(info.top, ["--version"]).out);
  if (!m) return false;
  const [major, minor] = [Number(m[1]), Number(m[2])];
  return major > floorMajor || (major === floorMajor && minor >= floorMinor);
}

const hasConfigHooks = (info) => gitAtLeast(info, CONFIG_HOOK_FLOOR);

function configHookEvents(info, plugin, entry) {
  const out = git(info.top, ["config", "--null", "--get-all", `hook.${hookName(plugin, entry)}.event`]).out;
  const values = out.split("\0").slice(0, -1);
  return values.slice(values.lastIndexOf("") + 1);
}

const hookCommand = (script) => `sh "${posix(script)}"`;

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

function scopesFor(info) {
  const scopes = [{ scope: "shared", manager: "lefthook" }, { scope: "local", manager: "lefthook" }];
  if (info.hooksPath === SHARED_DIR) scopes.push({ scope: "local", manager: "plain" });
  return scopes;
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

function leftoverSources(plugin) {
  const out = [];
  for (const entry of plugin.entries) {
    for (const from of plugin.earlierNames) out.push({ entry, from, fromEntry: entry.name, artifacts: true });
  }
  for (const rule of plugin.earlierEntries) {
    rule.to.forEach((name, i) => {
      const entry = plugin.entries.find((e) => e.name === name);
      for (const from of [plugin.name, ...plugin.earlierNames]) out.push({ entry, from, fromEntry: rule.from, artifacts: i === 0 });
    });
  }
  return out;
}

function leftoverRoots(info, plugin) {
  const shared = path.join(info.top, SHARED_DIR);
  return new Set([
    ...scopesFor(info).map(({ scope, manager }) => layout(info, scope, manager).root),
    shared,
    path.join(shared, "local"),
    path.join(path.dirname(path.dirname(info.excludeFile)), "hooks"),
    path.dirname(configHookDir(plugin)),
  ]);
}

const retiredStub = (plugin, r) => `#!/bin/sh\n# ${plugin.name} ${r.name} retired\nexit 0\n`;
const isRetiredStub = (text, plugin, r) => text !== null && lf(text) === retiredStub(plugin, r);
const indentOf = (line) => line.length - line.trimStart().length;

function retiredCopyIntact(script, stamp, r) {
  const dir = path.dirname(script);
  const lib = readText(path.join(dir, LIB_NAME));
  const assets = (r.assets ?? []).map((a) => readText(path.join(dir, assetName(a)))).filter((t) => t !== null);
  return lib !== null && stampHash(stamp.body, lib, assets) === stamp.hash;
}

function lefthookJobBlocks(text, name) {
  const lines = text.split(/\r?\n/);
  const named = new RegExp(`^([ \\t]*)(?:- )?name:[ \\t]*(["']?)${escapeRe(name)}\\2[ \\t]*$`);
  const keyed = new RegExp(`^([ \\t]+)${escapeRe(name)}:[ \\t]*$`);
  const blocks = [];
  let hook = null;
  for (let i = 0; i < lines.length; i++) {
    if (/^[^\s#-]/.test(lines[i])) hook = /^(["']?)(\.?[A-Za-z0-9_-]+)\1[ \t]*:/.exec(lines[i])?.[2] ?? null;
    let first = -1;
    let floor = -1;
    if (keyed.test(lines[i])) {
      first = i;
      floor = indentOf(lines[i]);
    } else if (named.test(lines[i])) {
      first = i;
      if (lines[i].trimStart().startsWith("- ")) floor = indentOf(lines[i]);
      else {
        while (first > 0 && !(lines[first].trimStart().startsWith("- ") && indentOf(lines[first]) < indentOf(lines[i]))) first--;
        floor = indentOf(lines[first]);
      }
    }
    if (first < 0) continue;
    let last = i + 1;
    while (last < lines.length && (!lines[last].trim() || indentOf(lines[last]) > floor)) last++;
    blocks.push({ hook, text: lines.slice(first, last).join("\n") });
  }
  return blocks;
}

function retiredLeftovers(info, plugin) {
  const out = [];
  const checksRoot = path.dirname(configHookDir(plugin));
  const under = (file, dir) => posix(file).startsWith(`${posix(dir)}/`);
  for (const r of plugin.retiredEntries) {
    const l = { entry: r.name, retired: true, jobs: [], lines: [], config: [], files: [], stubs: [], modified: [], configHook: [], configHookModified: [], markers: [] };
    const scripts = [];
    for (const root of leftoverRoots(info, plugin)) {
      const script = path.join(root, plugin.name, r.script);
      scripts.push(script);
      const text = readText(script);
      const stamp = readStamp(text ?? "");
      const stub = isRetiredStub(text, plugin, r);
      if (stub || (stamp && stamp.plugin === plugin.name && stamp.name === r.name)) {
        const intact = stub || retiredCopyIntact(script, stamp, r);
        const at = configPath(info, script);
        if (root === checksRoot) (intact ? l.configHook : l.configHookModified).push(at);
        else (stub ? l.stubs : intact ? l.files : l.modified).push(at);
      }
      const marker = path.join(root, `${r.event}.d`, `${plugin.name}.${r.name}`);
      if (root !== checksRoot && existsSync(marker)) l.markers.push(configPath(info, marker));
    }
    const jobName = `${plugin.name}-${r.name}`;
    for (const file of new Set([lefthookFile(info, "shared"), lefthookFile(info, "local")])) {
      for (const b of lefthookJobBlocks(readText(path.join(info.top, file)) ?? "", jobName)) {
        if (b.text.includes(`${plugin.name}/${r.script}`) && !l.jobs.some((j) => j.file === file && j.hook === b.hook)) {
          l.jobs.push({ name: jobName, hook: b.hook, file });
        }
      }
    }
    const carrier = plugin.entries.find((e) => e.name === r.carriedBy);
    if (carrier) {
      const verdict = entryVerdict(info, plugin, carrier, detect(info).manager);
      const carrierState = verdict.unwired ? "missing" : verdict.state;
      Object.assign(l, { carriedBy: carrier.name, carrierDeclined: isDeclined(info, plugin, carrier), carrierState });
    }
    const husky = `.husky/${r.event}`;
    const huskyText = readText(path.join(info.top, husky)) ?? "";
    for (const script of scripts) {
      if (huskyText.includes(configPath(info, script))) l.lines.push({ file: husky, runs: configPath(info, script) });
    }
    if (CONFIG_HOOK_EVENTS.includes(r.event)) {
      for (const c of configEntries(info, `^hook\\.${escapeRe(jobName)}\\.`)) {
        if (c.file && under(c.file, checksRoot)) continue;
        l.config.push({ key: c.key, scope: c.scope, file: c.file });
      }
    }
    if ([l.jobs, l.lines, l.config, l.files, l.stubs, l.modified, l.configHook, l.configHookModified, l.markers].some((list) => list.length)) out.push(l);
  }
  return out;
}

const retiredWired = (l) => Boolean(l.jobs.length || l.lines.length || l.config.length);

function retiredDetail(l) {
  const parts = [];
  for (const j of l.jobs) parts.push(`remove the lefthook job ${j.name} under ${j.hook} from ${j.file}`);
  for (const h of l.lines) parts.push(`remove the line that runs ${h.runs} from ${h.file}`);
  for (const c of l.config) parts.push(`unset git config ${c.key} (${c.scope})`);
  const remove = [...l.files, ...l.markers, ...l.stubs];
  if (remove.length) parts.push(`remove ${remove.join(" and ")}`);
  for (const f of l.modified) parts.push(`${f} was edited after it was installed: remove it by hand, or rerun copy with --force`);
  for (const f of l.configHook) parts.push(`rerun install.mjs config-hook, which drops ${f} from the global config hook`);
  for (const f of l.configHookModified) parts.push(`${f} was edited after it was installed: remove it by hand, or rerun install.mjs config-hook with --force`);
  if (l.carriedBy && l.carrierDeclined) parts.push(`the ${l.carriedBy} entry is declined, so the ${l.entry} check no longer runs at commit`);
  else if (l.carrierState === "ok") parts.push(`the ${l.entry} check now runs only through the ${l.carriedBy} entry`);
  else if (["modified", "stale"].includes(l.carrierState)) {
    parts.push(`the ${l.entry} check now runs only through the ${l.carriedBy} entry, whose installed copy is ${l.carrierState}`);
  } else if (l.carriedBy) parts.push(`the ${l.entry} check does not run until the ${l.carriedBy} entry is installed`);
  return parts.join("; ");
}

function removeRetired(info, plugin, force = false) {
  const results = [];
  for (const l of retiredLeftovers(info, plugin)) {
    const r = plugin.retiredEntries.find((e) => e.name === l.entry);
    const assetNames = new Set(plugin.entries.flatMap((e) => (e.assets ?? []).map(assetName)));
    const wired = retiredWired(l) && !assetNames.has(r.script);
    const copies = [...l.files, ...(force ? l.modified : []), ...(wired ? [] : l.stubs)];
    const toAbs = (f) => (path.isAbsolute(f) ? f : path.join(info.top, f));
    const inRepo = (rel) => !rel.startsWith("..") && !path.isAbsolute(rel);
    const unsafe = (file) => symlinkOnPath(inRepo(path.relative(info.top, file)) ? info.top : path.dirname(path.dirname(file)), file);
    const blocked = [...copies, ...l.markers].map(toAbs).filter(unsafe);
    if (blocked.length) {
      results.push({ entry: l.entry, status: "unsafe-path", file: blocked[0] });
      continue;
    }
    const staged = [];
    const dropped = [...l.markers.map(toAbs)];
    for (const file of copies.map(toAbs)) {
      if (wired) {
        writeIfChanged(file, retiredStub(plugin, r), 0o755);
        staged.push(file);
      } else dropped.push(file);
    }
    for (const file of dropped) rmSync(file, { force: true });
    const rel = (files) => files.map((f) => path.relative(info.top, f)).filter(inRepo);
    if (rel(dropped).length) git(info.top, ["rm", "-q", "--cached", "--ignore-unmatch", "--", ...rel(dropped)]);
    const tracked = rel(staged).filter((f) => git(info.top, ["ls-files", "--error-unmatch", "--", f]).ok);
    if (tracked.length) git(info.top, ["add", "--chmod=+x", "--", ...tracked]);
    const status = l.modified.length && !force ? "refused" : wired && copies.length ? "stubbed" : "retired";
    if (copies.length || l.markers.length || status !== "retired") results.push({ entry: l.entry, status });
  }
  return results;
}

function retiredCopyAt(file, plugin, r) {
  const text = readText(file);
  if (text === null) return null;
  if (isRetiredStub(text, plugin, r)) return { stamp: null };
  const stamp = readStamp(text);
  return stamp && stamp.plugin === plugin.name && stamp.name === r.name ? { stamp } : null;
}

function retiredConfigHookCopies(plugin, dir, force) {
  const found = { drop: [], installed: [], decisions: [] };
  for (const r of plugin.retiredEntries) {
    const file = path.join(dir, r.script);
    const copy = retiredCopyAt(file, plugin, r);
    if (!copy) continue;
    if (copy.stamp && !force && !retiredCopyIntact(file, copy.stamp, r)) {
      found.installed.push({ entry: r.name, name: hookName(plugin, r), status: "refused" });
      found.decisions.push({ kind: "modified", entry: r.name, file });
      continue;
    }
    found.drop.push({ file, r });
  }
  return found;
}

function dropRetiredConfigHookCopies(info, plugin, drop) {
  const checksRoot = path.dirname(configHookDir(plugin));
  const installed = [];
  for (const { file, r } of drop) {
    if (!retiredCopyAt(file, plugin, r)) continue;
    const wired = configEntries(info, `^hook\\.${escapeRe(hookName(plugin, r))}\\.`).some(
      (c) => !c.file || !posix(c.file).startsWith(`${posix(checksRoot)}/`),
    );
    if (!wired) {
      rmSync(file, { force: true });
      continue;
    }
    writeIfChanged(file, retiredStub(plugin, r), 0o755);
    installed.push({ entry: r.name, name: hookName(plugin, r), status: "stubbed" });
  }
  return installed;
}

function leftovers(info, plugin) {
  const sources = leftoverSources(plugin);
  if (!sources.length) return [];
  const found = new Map();
  const at = (s) => {
    const k = `${s.entry.name}\0${s.from}\0${s.fromEntry}`;
    if (!found.has(k)) {
      const l = { entry: s.entry.name, from: s.from };
      if (s.fromEntry !== s.entry.name) Object.assign(l, { fromEntry: s.fromEntry, files: [] });
      found.set(k, Object.assign(l, { dirs: [], markers: [], scripts: [], jobs: [], declines: [], config: [] }));
    }
    return found.get(k);
  };
  const checksRoot = path.dirname(configHookDir(plugin));
  const roots = leftoverRoots(info, plugin);
  const ownConfig = new Set(info.ownConfig);
  for (const entry of plugin.entries) {
    const mine = sources.filter((s) => s.entry === entry);
    if (!mine.length) continue;
    for (const s of mine.filter((m) => m.artifacts)) {
      const renamed = s.fromEntry !== entry.name;
      for (const root of roots) {
        if (dirNames(root).some((d) => d.isDir && d.name === s.from)) {
          const dir = path.join(root, s.from);
          const candidates = renamed ? dirNames(dir).filter((f) => !f.isDir && SCRIPT_RE.test(f.name)).map((f) => f.name) : [entry.script];
          let hit = false;
          for (const name of candidates) {
            const script = path.join(dir, name);
            const stamp = readStamp(readText(script) ?? "");
            if (!stamp || stamp.name !== s.fromEntry || stamp.plugin !== s.from) continue;
            const l = at(s);
            hit = true;
            l.scripts.push(configPath(info, script));
            if (renamed && s.from === plugin.name) l.files.push(configPath(info, script));
            else if (!l.dirs.includes(configPath(info, dir))) l.dirs.push(configPath(info, dir));
          }
          if (hit && root === checksRoot) {
            const include = posix(path.join(dir, INCLUDE_FILE));
            const l = at(s);
            for (const c of configEntries(info, "^includeif\\..*\\.path$", ["--global"])) {
              if (c.value === include) l.config.push({ key: c.key, scope: c.scope, file: c.file, value: c.value });
            }
          }
        }
        const marker = `${s.from}.${s.fromEntry}`;
        if (dirNames(path.join(root, `${entry.event}.d`)).some((m) => !m.isDir && m.name === marker)) {
          at(s).markers.push(configPath(info, path.join(root, `${entry.event}.d`, marker)));
        }
      }
      const jobName = escapeRe(`${s.from}-${s.fromEntry}`);
      const job = new RegExp(`(?:name:[ \\t]*(["']?)${jobName}\\1|^[ \\t]+${jobName}:)[ \\t]*$`, "gm");
      for (const file of new Set([lefthookFile(info, "shared"), lefthookFile(info, "local")])) {
        const text = readText(path.join(info.top, file)) ?? "";
        const named = renamed ? text.includes(`${s.from}/`) : text.includes(`${s.from}/${entry.script}`);
        if (named && text.match(job)) at(s).jobs.push({ name: `${s.from}-${s.fromEntry}`, file });
      }
      if (!CONFIG_HOOK_EVENTS.includes(entry.event)) continue;
      for (const c of configEntries(info, `^hook\\.${escapeRe(`${s.from}-${s.fromEntry}`)}\\.`)) {
        if (c.file && posix(c.file).startsWith(`${posix(checksRoot)}/`)) continue;
        const l = at(s);
        if (!l.config.some((k) => k.key === c.key && k.file === c.file)) l.config.push({ key: c.key, scope: c.scope, file: c.file });
      }
    }
    const declineRe = `^checks\\.(${mine.map((s) => `${escapeRe(s.from)}\\.${escapeRe(s.fromEntry)}`).join("|")})\\.declined$`;
    const lines = configEntries(info, declineRe).map((d) => {
      const [, from, fromEntry] = d.key.split(".");
      return { ...d, source: mine.find((s) => s.from === from && s.fromEntry === fromEntry) };
    });
    const resolved = [...new Set(lines.map((d) => d.key))].map((k) => configBool(info, k));
    const values = new Set(resolved.filter((v) => v !== "invalid"));
    const ownUnset = configBool(info, declineKey(plugin, entry)) === "";
    const unclear = ownUnset && (values.size > 1 || resolved.includes("invalid"));
    const carry = ownUnset && !unclear && values.size === 1 ? ([...values][0] === "true" ? "decline" : "opt-in") : null;
    const fileValues = new Map();
    const valueOf = (d) => {
      if (!d.file) return null;
      if (!fileValues.has(d.file)) fileValues.set(d.file, fileLines(info, d.file, declineRe));
      const next = fileValues.get(d.file).findIndex((l) => l.key === d.key);
      return next < 0 ? null : fileValues.get(d.file).splice(next, 1)[0].value;
    };
    for (const d of lines) {
      if (!d.source) continue;
      const where = !d.file ? {} : ["system", "global"].includes(d.scope) ? { shared: true } : ownConfig.has(realOr(d.file)) ? null : { included: true };
      const l = at(d.source);
      l.declines.push({ key: d.key, scope: d.scope, file: d.file, value: valueOf(d), ...(where || unclear ? { keep: true, ...where } : {}) });
      if (carry) l.carry = carry;
    }
  }
  return [...found.values()];
}

const ownDeclines = (l) => l.declines.filter((d) => d.file && !d.shared && !d.included);
function leftoverDetail(plugin, l) {
  const parts = [];
  const remove = [...l.dirs, ...(l.files ?? []), ...l.markers, ...l.scripts.map((s) => `any hook-manager line that runs ${s}`)];
  if (remove.length) parts.push(`remove ${remove.join(" and ")}`);
  for (const j of l.jobs) parts.push(`remove the lefthook job ${j.name} from ${j.file}`);
  for (const c of l.config) parts.push(`unset git config ${c.key} (${c.scope})`);
  if (l.carry) parts.push(`set checks.${plugin.name}.${l.entry}.declined ${l.carry === "decline"} in this clone's local config`);
  for (const d of ownDeclines(l)) {
    parts.push(d.keep ? `keep ${d.key} (${d.scope}): earlier names disagree, so resolve it by hand` : `unset git config ${d.key} (${d.scope})`);
  }
  return parts.join("; ");
}

const supersededDecisions = (info, plugin) => [
  ...leftovers(info, plugin).map((l) => ({ kind: "superseded", ...l })),
  ...retiredLeftovers(info, plugin).map((l) => ({ kind: "superseded", ...l })),
];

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
  for (const l of retiredLeftovers(info, plugin)) {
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
