// GENERATED from lib/git-hooks/machine.mjs by scripts/sync-shared-copies.sh. Do not edit this copy:
// edit the canonical source, then rerun the script.
import { lstatSync, readdirSync, rmSync } from "node:fs";
import path from "node:path";
import process from "node:process";
import {
  assetName,
  copyMode,
  EVENTS,
  expandHome,
  git,
  LIB_NAME,
  lf,
  MACHINE_PRIOR_FILE,
  MACHINE_SENTINEL,
  MACHINE_STATE_FILE,
  machineHooksDir,
  markerText,
  NAME_RE,
  posix,
  readText,
  realOr,
  symlinkOnPath,
  writeIfChanged,
} from "./common.mjs";
import { copyState, renderCopy, sourceAssets, sourceHash, sourceScript } from "./manifest.mjs";

export const MACHINE_HOOK_WRAPPER = `#!/bin/sh
${MACHINE_SENTINEL}
# Cross-OS machine-wide git hook chaining wrapper for pre-commit, pre-push, commit-msg.
# Chains .git/hooks/<event> and any saved prior global core.hooksPath first,
# then runs machine-installed plugin entries from <dir>/<event>.d/.
# Work-tree lefthook/husky hooks run only with explicit local repo opt-in.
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
should_skip() {
  [ "\${CHECKS_NO_BYPASS:-0}" != 1 ] || return 1
  _sk="\${SKIP_PLUGIN_GIT_HOOKS:-}"
  [ -n "$_sk" ] || return 1
  case "$_sk" in
  1 | all) return 0 ;;
  esac
  _sk_rest="$_sk,"
  while [ -n "$_sk_rest" ]; do
    _sk_tok=\${_sk_rest%%,*}
    _sk_rest=\${_sk_rest#*,}
    while [ "\${_sk_tok# }" != "$_sk_tok" ]; do _sk_tok=\${_sk_tok# }; done
    while [ "\${_sk_tok% }" != "$_sk_tok" ]; do _sk_tok=\${_sk_tok% }; done
    if [ -n "$_sk_tok" ] && { [ "$_sk_tok" = "$1" ] || { [ -n "\${2:-}" ] && [ "$_sk_tok" = "$2" ]; }; }; then
      return 0
    fi
  done
  return 1
}
run_script() {
  _rs_file=$1
  shift
  _rs_first=""
  IFS= read -r _rs_first <"$_rs_file" || true
  case "$_rs_first" in
  '#!/bin/sh'*) feed sh "$_rs_file" "$@" ;;
  *) feed "$_rs_file" "$@" ;;
  esac
}
status=0
self_dir=$(cd "$dir" 2>/dev/null && pwd -P) || self_dir="$dir"
repo_top=$(git rev-parse --show-toplevel 2>/dev/null) || repo_top=""
git_common=$(git rev-parse --git-common-dir 2>/dev/null) || git_common=""
case "$git_common" in
"") ;;
/* | [A-Za-z]:/* | [A-Za-z]:\\\\*) ;;
*) git_common="\${PWD%/}/$git_common" ;;
esac
ran_lefthook=0
if [ -n "$git_common" ]; then
  repo_hooks_dir=$(cd "$git_common/hooks" 2>/dev/null && pwd -P) || repo_hooks_dir=""
  repo_hook="$git_common/hooks/$event"
  if [ -n "$repo_hooks_dir" ] && [ "$repo_hooks_dir" != "$self_dir" ] && [ -f "$repo_hook" ] && [ -x "$repo_hook" ]; then
    if grep -q 'lefthook' "$repo_hook" 2>/dev/null; then
      ran_lefthook=1
    fi
    run_script "$repo_hook" "$@" || status=1
  fi
fi
if [ -n "$repo_top" ]; then
  chain_repo=$(git config --local --type=bool --get checks.machine.chain-repo-hooks 2>/dev/null) || chain_repo=""
  if [ "$chain_repo" = true ]; then
    has_lh=0
    if [ "$ran_lefthook" -eq 0 ]; then
      for _lh in \\
        lefthook.yml lefthook.yaml lefthook.toml lefthook.json lefthook.jsonc \\
        .lefthook.yml .lefthook.yaml .lefthook.toml .lefthook.json .lefthook.jsonc \\
        .config/lefthook.yml .config/lefthook.yaml .config/lefthook.toml .config/lefthook.json .config/lefthook.jsonc; do
        if [ -f "$repo_top/$_lh" ]; then
          has_lh=1
          break
        fi
      done
    fi
    if [ "$has_lh" -eq 1 ] && command -v lefthook >/dev/null 2>&1; then
      feed lefthook run --no-auto-install "$event" "$@" || status=1
    elif [ -f "$repo_top/.husky/$event" ] && [ -x "$repo_top/.husky/$event" ]; then
      run_script "$repo_top/.husky/$event" "$@" || status=1
    fi
  else
    local_hp=$(git config --local --get core.hooksPath 2>/dev/null) || local_hp=""
    case "$local_hp" in
    .husky | .husky/ | .husky/_ | .husky/_/)
      if [ -f "$repo_top/.husky/$event" ] && [ -x "$repo_top/.husky/$event" ]; then
        run_script "$repo_top/.husky/$event" "$@" || status=1
      fi
      ;;
    *) ;;
    esac
  fi
fi
if [ -f "$dir/${MACHINE_PRIOR_FILE}" ]; then
  prior_dir=""
  IFS= read -r prior_dir <"$dir/${MACHINE_PRIOR_FILE}" || true
  if [ -n "$prior_dir" ]; then
    prior_real=$(cd "$prior_dir" 2>/dev/null && pwd -P) || prior_real="$prior_dir"
    if [ "$prior_real" != "$self_dir" ] && [ -f "$prior_dir/$event" ] && [ -x "$prior_dir/$event" ]; then
      run_script "$prior_dir/$event" "$@" || status=1
    fi
  fi
fi
for marker in "$dir/$event.d"/*; do
  [ -f "$marker" ] || continue
  rel=""
  meta=""
  { IFS= read -r rel || [ -n "$rel" ]; IFS= read -r meta || true; } <"$marker"
  [ -n "$rel" ] || continue
  mname=$(basename "$marker")
  p_name=\${mname%%.*}
  e_name=\${mname#*.}
  entry_id="\${p_name}-\${e_name}"
  declined=$(git config --type=bool --get "checks.\${p_name}.\${e_name}.declined" 2>/dev/null)
  drc=$?
  if [ "$drc" -eq 1 ]; then
    declined=$(git config --type=bool --get checks.git-hooks.declined 2>/dev/null) || declined=""
  fi
  [ "$declined" = true ] && continue
  if [ ! -f "$dir/$rel" ]; then
    echo "checks: $dir/$rel is registered but missing" >&2
    status=1
    continue
  fi
  is_unskippable=0
  case "$meta" in
  '# unskippable'*) is_unskippable=1 ;;
  esac
  if [ "$is_unskippable" -eq 0 ] && should_skip "$entry_id" "$e_name"; then
    printf 'SKIPPED: %s (SKIP_PLUGIN_GIT_HOOKS=%s)\\n' "$entry_id" "$SKIP_PLUGIN_GIT_HOOKS" >&2
    continue
  fi
  if [ "$is_unskippable" -eq 1 ]; then
    (CHECKS_NO_BYPASS=1; export CHECKS_NO_BYPASS; run_script "$dir/$rel" "$@") || status=1
  else
    run_script "$dir/$rel" "$@" || status=1
  fi
done
exit $status
`;

const lexSort = (a, b) => (a < b ? -1 : a > b ? 1 : 0);

function globalHooksPath(cwd = process.cwd()) {
  const rawRes = git(cwd, ["config", "--global", "--get", "core.hooksPath"]);
  const raw = rawRes.ok ? rawRes.out : "";
  if (!raw) return { raw: "", effective: "" };
  const expRes = git(cwd, ["config", "--global", "--type=path", "--get", "core.hooksPath"]);
  const effective = expRes.ok && expRes.out ? expRes.out : expandHome(raw);
  return { raw, effective };
}

function sameDir(a, b) {
  if (!a || !b) return false;
  return realOr(path.resolve(a)) === realOr(path.resolve(b));
}

export const PRIOR_MACHINE_WRAPPERS = [];

export function isMachineWrapper(text) {
  return text !== null && lf(text) === MACHINE_HOOK_WRAPPER;
}

export function machineWrapperState(file) {
  const text = readText(file);
  if (isMachineWrapper(text)) return "ours";
  if (text !== null && PRIOR_MACHINE_WRAPPERS.includes(lf(text))) return "prior";
  if (text?.includes(MACHINE_SENTINEL)) return "modified";
  try {
    lstatSync(file);
    return "foreign";
  } catch {
    return "absent";
  }
}

const isModifiedWrapper = (state) => state === "modified" || state === "foreign";

export function isMachineHooksPath(info, env = process.env) {
  if (!info.hooksPath) return false;
  const dir = machineHooksDir(env);
  if (!sameDir(path.resolve(info.top, expandHome(info.hooksPath)), dir)) return false;
  return EVENTS.some((ev) => readText(path.join(dir, ev))?.includes(MACHINE_SENTINEL));
}

function readState(dir) {
  const text = readText(path.join(dir, MACHINE_STATE_FILE));
  if (text === null) return null;
  try {
    const parsed = JSON.parse(text);
    if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) return null;
    const plugins = Array.isArray(parsed.plugins)
      ? [...new Set(parsed.plugins.filter((p) => typeof p === "string" && NAME_RE.test(p)))].sort(lexSort)
      : [];
    const priorHooksPath = typeof parsed.priorHooksPath === "string" ? parsed.priorHooksPath : null;
    const priorHooksPathRaw = typeof parsed.priorHooksPathRaw === "string" ? parsed.priorHooksPathRaw : priorHooksPath;
    return { priorHooksPath, priorHooksPathRaw, plugins };
  } catch {
    return null;
  }
}

function readPriorFile(dir) {
  const text = readText(path.join(dir, MACHINE_PRIOR_FILE));
  if (text === null) return null;
  const line = lf(text).split("\n")[0].trim();
  return line || null;
}

function isNonSymlinkDir(file) {
  try {
    const st = lstatSync(file);
    return st.isDirectory() && !st.isSymbolicLink();
  } catch {
    return false;
  }
}

function discoverMarkerPlugins(dir) {
  const found = new Set();
  for (const ev of EVENTS) {
    const evDir = path.join(dir, `${ev}.d`);
    if (!isNonSymlinkDir(evDir)) continue;
    for (const file of readdirSync(evDir)) {
      const dot = file.indexOf(".");
      if (dot <= 0) continue;
      const pName = file.slice(0, dot);
      if (NAME_RE.test(pName)) found.add(pName);
    }
  }
  return [...found].sort(lexSort);
}

function discoverInstalledPlugins(dir) {
  const found = new Set(discoverMarkerPlugins(dir));
  if (isNonSymlinkDir(dir)) {
    for (const entry of readdirSync(dir)) {
      if (!NAME_RE.test(entry) || EVENTS.includes(entry)) continue;
      if (isNonSymlinkDir(path.join(dir, entry))) found.add(entry);
    }
  }
  return [...found].sort(lexSort);
}

function resolvePriorPaths(current, dir, existing) {
  if (sameDir(current.effective, dir)) {
    const priorHooksPath = existing?.priorHooksPath ?? readPriorFile(dir);
    return { priorHooksPath, priorHooksPathRaw: existing?.priorHooksPathRaw ?? priorHooksPath };
  }
  return { priorHooksPath: current.effective || null, priorHooksPathRaw: current.raw || null };
}

export function machineEntryVerdict(info, plugin, entry, env = process.env) {
  if (!isMachineHooksPath(info, env)) return null;
  const dir = machineHooksDir(env);
  const script = path.join(dir, plugin.name, entry.script);
  const marker = path.join(dir, `${entry.event}.d`, `${plugin.name}.${entry.name}`);
  const wrapper = path.join(dir, entry.event);
  if (readText(script) === null) return null;
  const state = copyState(script, entry, sourceHash(plugin, entry));
  if (state === "modified" || state === "stale") return { state, detail: script };
  const wrapperState = machineWrapperState(wrapper);
  if (isModifiedWrapper(wrapperState)) return { state: "modified", detail: wrapper };
  const wired = wrapperState === "ours" && lf(readText(marker) ?? "") === markerText(plugin, entry);
  return wired ? { state: "ok" } : { state: "missing", detail: "machine copy installed but wrapper or marker is missing" };
}

function machineEntryPaths(dir, plugin, entry) {
  const pluginDir = path.join(dir, plugin.name);
  return {
    script: path.join(pluginDir, entry.script),
    lib: path.join(pluginDir, LIB_NAME),
    marker: path.join(dir, `${entry.event}.d`, `${plugin.name}.${entry.name}`),
    wrapper: path.join(dir, entry.event),
  };
}

export function machinePlan(plugin, opts = {}) {
  const env = opts.env ?? process.env;
  const cwd = opts.cwd ?? process.cwd();
  const dir = machineHooksDir(env);
  const current = globalHooksPath(cwd);
  const state = readState(dir);
  const { priorHooksPath } = resolvePriorPaths(current, dir, state);
  const actions = [];
  const decisions = [];
  const wrapperStates = new Map();
  for (const ev of EVENTS) {
    const wrapper = path.join(dir, ev);
    const link = symlinkOnPath(dir, wrapper);
    if (link) {
      wrapperStates.set(ev, "unsafe-path");
      decisions.push({ kind: "unsafe-path", event: ev, file: link });
      continue;
    }
    const wState = machineWrapperState(wrapper);
    wrapperStates.set(ev, wState);
    if (isModifiedWrapper(wState)) {
      decisions.push({
        kind: "modified",
        event: ev,
        file: wrapper,
        wrapperState: wState,
        overwriteWithForce: true,
      });
    }
  }
  for (const entry of plugin.entries) {
    const p = machineEntryPaths(dir, plugin, entry);
    const assets = (entry.assets ?? []).map((a) => path.join(path.dirname(p.script), assetName(a)));
    const unsafe = unsafeMachineTarget(dir, [p.lib, ...assets, p.script, p.marker]);
    if (unsafe) decisions.push({ kind: "unsafe-path", entry: entry.name, file: unsafe });
    const copy = copyState(p.script, entry, sourceHash(plugin, entry));
    if (copy === "modified") decisions.push({ kind: "modified", entry: entry.name, file: p.script });
    const wrapperState = wrapperStates.get(entry.event) ?? machineWrapperState(p.wrapper);
    actions.push({
      op: "copy",
      entry: entry.name,
      scope: "machine",
      state: copy,
      wrapperState,
      files: [p.script, p.lib, ...assets, p.marker, p.wrapper],
    });
  }
  if (!sameDir(current.effective, dir)) {
    decisions.push({
      kind: "machine-hooks-path",
      command: `git config --global core.hooksPath "${posix(dir)}"`,
      priorHooksPath,
    });
  }
  return { scope: "machine", dir, priorHooksPath, actions, decisions };
}

function unsafeMachineTarget(dir, files) {
  for (const file of files) {
    const link = symlinkOnPath(dir, file);
    if (link) return link;
  }
  return null;
}

function installMachineEntry(dir, plugin, entry, opts) {
  const { before, force } = opts;
  const p = machineEntryPaths(dir, plugin, entry);
  const assetFiles = (entry.assets ?? []).map((a) => path.join(path.dirname(p.script), assetName(a)));
  if (unsafeMachineTarget(dir, [p.lib, ...assetFiles, p.script, p.marker, p.wrapper])) {
    return { entry: entry.name, event: entry.event, status: "unsafe-path", installed: false };
  }
  const wrapperState = machineWrapperState(p.wrapper);
  if ((before === "modified" || isModifiedWrapper(wrapperState)) && !force) {
    return { entry: entry.name, event: entry.event, status: "refused", installed: false };
  }
  let changed = writeIfChanged(p.lib, plugin.libText, copyMode(plugin.libText));
  for (const asset of sourceAssets(plugin, entry)) {
    changed = writeIfChanged(path.join(path.dirname(p.script), asset.name), asset.text, copyMode(asset.text)) || changed;
  }
  changed = writeIfChanged(p.script, renderCopy(plugin, entry, sourceScript(plugin, entry)), 0o755) || changed;
  changed = writeIfChanged(p.marker, markerText(plugin, entry), 0o644) || changed;
  const status = before === "missing" ? "installed" : changed ? "refreshed" : "unchanged";
  return { entry: entry.name, event: entry.event, status, installed: true };
}

function syncMachineWrappers(dir, { write, force }) {
  const wrappers = [];
  for (const ev of EVENTS) {
    const file = path.join(dir, ev);
    if (symlinkOnPath(dir, file)) {
      wrappers.push({ event: ev, file, status: "unsafe-path" });
      continue;
    }
    const wState = machineWrapperState(file);
    if (isModifiedWrapper(wState) && !force) {
      wrappers.push({ event: ev, file, status: "refused" });
      continue;
    }
    if (!write) {
      wrappers.push({ event: ev, file, status: wState === "ours" ? "unchanged" : wState });
      continue;
    }
    const wrote = writeIfChanged(file, MACHINE_HOOK_WRAPPER, 0o755);
    const status = wState === "absent" ? "installed" : wrote ? "refreshed" : "unchanged";
    wrappers.push({ event: ev, file, status });
  }
  return wrappers;
}

function writeMachineRuntime(dir, cwd, ctx) {
  const { current, priorHooksPath, priorHooksPathRaw, pluginName, existing, force } = ctx;
  const wrappers = syncMachineWrappers(dir, { write: true, force });
  const known = existing ? existing.plugins : discoverInstalledPlugins(dir);
  const plugins = [...new Set([...known, pluginName])].filter((p) => NAME_RE.test(p)).sort(lexSort);
  const nextState = { priorHooksPath, priorHooksPathRaw, plugins };
  writeIfChanged(path.join(dir, MACHINE_STATE_FILE), `${JSON.stringify(nextState, null, 2)}\n`, 0o644);
  const priorFile = path.join(dir, MACHINE_PRIOR_FILE);
  if (priorHooksPath) writeIfChanged(priorFile, `${priorHooksPath}\n`, 0o644);
  else rmSync(priorFile, { force: true });
  if (!sameDir(current.effective, dir)) git(cwd, ["config", "--global", "core.hooksPath", posix(dir)]);
  return wrappers;
}

export function installMachine(plugin, entries, opts = {}) {
  const env = opts.env ?? process.env;
  const cwd = opts.cwd ?? process.cwd();
  const force = opts.force ?? false;
  const dir = machineHooksDir(env);
  const current = globalHooksPath(cwd);
  const existing = readState(dir);
  const { priorHooksPath, priorHooksPathRaw } = resolvePriorPaths(current, dir, existing);
  const judged = entries.map((entry) => copyState(machineEntryPaths(dir, plugin, entry).script, entry, sourceHash(plugin, entry)));
  const outcomes = entries.map((entry, i) => installMachineEntry(dir, plugin, entry, { before: judged[i], force }));
  const wrappers = outcomes.some((o) => o.installed)
    ? writeMachineRuntime(dir, cwd, { current, priorHooksPath, priorHooksPathRaw, pluginName: plugin.name, existing, force })
    : syncMachineWrappers(dir, { write: false, force });
  const wrapperByEvent = new Map(wrappers.map((w) => [w.event, w.status]));
  const installed = outcomes.map(({ entry, event, status }) => ({
    entry,
    status: status === "unchanged" && wrapperByEvent.get(event) === "refreshed" ? "refreshed" : status,
  }));
  return { scope: "machine", dir, priorHooksPath, installed, wrappers };
}

function isSafeDirectChild(dir, name) {
  if (typeof name !== "string" || !NAME_RE.test(name)) return false;
  const root = path.resolve(dir);
  const target = path.resolve(root, name);
  if (path.dirname(target) !== root || path.basename(target) !== name) return false;
  try {
    return !lstatSync(target).isSymbolicLink();
  } catch {
    return false;
  }
}

function removePluginArtifacts(dir, pluginName) {
  if (typeof pluginName !== "string" || !NAME_RE.test(pluginName)) return;
  if (isSafeDirectChild(dir, pluginName)) {
    rmSync(path.resolve(dir, pluginName), { recursive: true, force: true });
  }
  for (const ev of EVENTS) {
    const evDir = path.join(dir, `${ev}.d`);
    if (!isNonSymlinkDir(evDir)) continue;
    for (const name of readdirSync(evDir)) {
      if (name.startsWith(`${pluginName}.`)) rmSync(path.join(evDir, name), { force: true });
    }
  }
}

function clearMachineDir(dir, force) {
  const preservedWrappers = [];
  for (const ev of EVENTS) {
    const wrapper = path.join(dir, ev);
    const link = symlinkOnPath(dir, wrapper);
    const wState = link ? "unsafe-path" : machineWrapperState(wrapper);
    if (wState === "ours" || wState === "prior" || (force && isModifiedWrapper(wState))) {
      rmSync(wrapper, { force: true });
    } else if (isModifiedWrapper(wState) || wState === "unsafe-path") {
      preservedWrappers.push({ event: ev, file: wrapper, state: wState });
    }
    const evDir = path.join(dir, `${ev}.d`);
    if (isNonSymlinkDir(evDir)) rmSync(evDir, { recursive: true, force: true });
  }
  rmSync(path.join(dir, MACHINE_PRIOR_FILE), { force: true });
  rmSync(path.join(dir, MACHINE_STATE_FILE), { force: true });
  return preservedWrappers;
}

function restoreGlobalHooksPath(cwd, dir, priorHooksPathRaw, force) {
  if (!sameDir(globalHooksPath(cwd).effective, dir) && !force) return false;
  if (priorHooksPathRaw) git(cwd, ["config", "--global", "core.hooksPath", priorHooksPathRaw]);
  else git(cwd, ["config", "--global", "--unset-all", "core.hooksPath"]);
  return true;
}

function uninstallTargets(plugin, knownPlugins, all) {
  const validKnown = knownPlugins.filter((p) => typeof p === "string" && NAME_RE.test(p));
  if (all) {
    if (validKnown.length) return validKnown;
    return plugin && NAME_RE.test(plugin.name) ? [plugin.name] : [];
  }
  return plugin && NAME_RE.test(plugin.name) ? [plugin.name] : [];
}

export function uninstallMachine(plugin, opts = {}) {
  const env = opts.env ?? process.env;
  const cwd = opts.cwd ?? process.cwd();
  const all = opts.all ?? false;
  const force = opts.force ?? false;
  const dir = machineHooksDir(env);
  const state = readState(dir);
  const priorHooksPath = state?.priorHooksPath ?? readPriorFile(dir);
  const priorHooksPathRaw = state?.priorHooksPathRaw ?? priorHooksPath;
  const discovered = discoverInstalledPlugins(dir);
  const knownPlugins = all ? [...new Set([...(state?.plugins ?? []), ...discovered])].sort(lexSort) : state ? state.plugins : discovered;
  const targets = uninstallTargets(plugin, knownPlugins, all);
  for (const name of targets) removePluginArtifacts(dir, name);
  const remaining = all
    ? []
    : [...new Set([...knownPlugins, ...discoverMarkerPlugins(dir)])].filter((p) => !targets.includes(p)).sort(lexSort);
  if (remaining.length > 0) {
    const nextState = { priorHooksPath, priorHooksPathRaw, plugins: remaining };
    writeIfChanged(path.join(dir, MACHINE_STATE_FILE), `${JSON.stringify(nextState, null, 2)}\n`, 0o644);
    return { scope: "machine", dir, removed: targets, remaining, hooksPathRestored: false };
  }
  const preservedWrappers = clearMachineDir(dir, force);
  const hooksPathRestored = restoreGlobalHooksPath(cwd, dir, priorHooksPathRaw, force);
  return { scope: "machine", dir, removed: targets, remaining: [], priorHooksPath, hooksPathRestored, preservedWrappers };
}
